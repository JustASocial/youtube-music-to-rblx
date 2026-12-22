import os, re, asyncio, time, subprocess, stat
from pathlib import Path
from fastapi import Request
from fastapi.responses import JSONResponse, FileResponse
from fastapi.routing import APIRoute
import gradio as gr
import httpx
import spaces

CACHE_DIR = Path("/tmp/cache")
CACHE_DIR.mkdir(parents=True, exist_ok=True)
POT_BIN = Path("/tmp/bgutil-pot")
TRANSCODE_KEY = os.environ.get("TRANSCODE_KEY", "").strip()
locks: dict[str, asyncio.Lock] = {}
pot_proc = None

def start_pot_provider():
    global pot_proc
    if pot_proc and pot_proc.poll() is None:
        return
    try:
        if not POT_BIN.exists():
            r = httpx.get(
                "https://api.github.com/repos/Brainicism/bgutil-pot/releases/latest",
                timeout=10.0,
                follow_redirects=True,
            )
            if r.status_code == 200:
                assets = r.json().get("assets", [])
                dl_url = next(
                    (a["browser_download_url"] for a in assets
                     if "linux" in a["name"].lower() and ("x86_64" in a["name"].lower() or "amd64" in a["name"].lower()) and not a["name"].endswith(".sha256")),
                    None
                )
                if dl_url:
                    bin_res = httpx.get(dl_url, timeout=30.0, follow_redirects=True)
                    if bin_res.status_code == 200 and len(bin_res.content) > 100_000:
                        POT_BIN.write_bytes(bin_res.content)
                        POT_BIN.chmod(POT_BIN.stat().st_mode | stat.S_IEXEC)
        if POT_BIN.exists():
            pot_proc = subprocess.Popen(
                [str(POT_BIN), "server", "--port", "4416"],
                stdout=subprocess.DEVNULL,
                stderr=subprocess.DEVNULL,
            )
    except Exception:
        pass

start_pot_provider()

def valid_id(vid: str) -> bool:
    return bool(re.fullmatch(r"[A-Za-z0-9_-]{6,20}", vid or ""))

def check_key(req: Request) -> bool:
    if not TRANSCODE_KEY:
        return True
    return req.headers.get("x-transcode-key", "").strip() == TRANSCODE_KEY

@spaces.GPU
def _gpu_hook():
    return "OK"

async def health():
    return {
        "ok": True,
        "service": "ytm-hf-gradio",
        "cached": len(list(CACHE_DIR.glob("*.mp3"))),
        "pot": bool(pot_proc and pot_proc.poll() is None),
    }

async def transcode_file(in_path: Path, out_path: Path, br: int):
    cmd = [
        "ffmpeg", "-hide_banner", "-loglevel", "error", "-y",
        "-threads", "0", "-i", str(in_path), "-vn", "-map", "0:a:0",
        "-ac", "2", "-ar", "44100", "-c:a", "libmp3lame",
        "-compression_level", "9", "-b:a", f"{br}k", "-f", "mp3", str(out_path)
    ]
    proc = await asyncio.create_subprocess_exec(*cmd, stdout=asyncio.subprocess.PIPE, stderr=asyncio.subprocess.PIPE)
    _, err = await proc.communicate()
    if proc.returncode != 0 or not out_path.exists():
        raise RuntimeError(err.decode(errors="ignore")[:300])

async def download_with_ytdlp(vid: str, tmp_in: Path):
    cmd = [
        "yt-dlp", "--no-playlist", "--no-warnings",
        "--js-runtimes", "node",
        "--extractor-args", "youtube:player_client=android_vr,tv_simply,web,web_embedded,ios",
        "-f", "bestaudio[ext=m4a]/bestaudio/best",
        "-o", str(tmp_in), f"https://www.youtube.com/watch?v={vid}",
    ]
    proc = await asyncio.create_subprocess_exec(*cmd, stdout=asyncio.subprocess.PIPE, stderr=asyncio.subprocess.PIPE)
    _, err = await proc.communicate()
    if proc.returncode != 0 or not tmp_in.exists():
        raise RuntimeError(err.decode(errors="ignore")[:300])

async def acquire_and_transcode(vid: str, br: int, src: str | None, upload_bytes: bytes | None) -> Path:
    out_path = CACHE_DIR / f"{vid}.{br}k.mp3"
    if out_path.exists() and out_path.stat().st_size > 1024:
        return out_path
    lock = locks.setdefault(f"{vid}.{br}", asyncio.Lock())
    async with lock:
        if out_path.exists() and out_path.stat().st_size > 1024:
            return out_path
        tmp_in = CACHE_DIR / f"{vid}.{os.getpid()}.in"
        tmp_out = CACHE_DIR / f"{vid}.{br}k.tmp.mp3"
        try:
            downloaded = False
            if upload_bytes and len(upload_bytes) >= 4096:
                tmp_in.write_bytes(upload_bytes)
                downloaded = True
            elif src and src.startswith("https://") and "googlevideo.com" in src:
                try:
                    ua = "com.google.android.apps.youtube.vr.oculus/1.60.19" if "ANDROID_VR" in src else "com.google.ios.youtube/20.10.4"
                    async with httpx.AsyncClient(timeout=12.0) as client:
                        r = await client.get(src, headers={"User-Agent": ua})
                        r.raise_for_status()
                        if len(r.content) >= 4096:
                            tmp_in.write_bytes(r.content)
                            downloaded = True
                except Exception:
                    downloaded = False
            if not downloaded:
                await download_with_ytdlp(vid, tmp_in)
            await transcode_file(tmp_in, tmp_out, br)
            tmp_out.replace(out_path)
            return out_path
        finally:
            tmp_in.unlink(missing_ok=True)
            tmp_out.unlink(missing_ok=True)

async def audio(request: Request, id: str = "", br: int = 96, fast: str = "", src: str = ""):
    if not check_key(request):
        return JSONResponse({"error": "unauthorized"}, status_code=403)
    if not valid_id(id):
        return JSONResponse({"error": "invalid id"}, status_code=400)
    br = max(64, min(320, br))
    out_path = CACHE_DIR / f"{id}.{br}k.mp3"
    if out_path.exists() and out_path.stat().st_size > 1024:
        return FileResponse(out_path, media_type="audio/mpeg", headers={"X-Transcode": "cache-hit"})
    if fast == "1":
        return JSONResponse({"error": "cache-miss"}, status_code=404)
    upload = await request.body() if request.method == "POST" else None
    try:
        final_path = await acquire_and_transcode(id, br, src or None, upload)
        return FileResponse(final_path, media_type="audio/mpeg", headers={"X-Transcode": "transcoded"})
    except Exception as e:
        return JSONResponse({"error": "transcode_failed", "detail": str(e)}, status_code=502)

with gr.Blocks(title="YTM Audio Transcoder") as demo:
    gr.Markdown("## YTM Audio Transcoder\nEndpoints active: `/health` and `/audio?id=<videoId>&br=96`")
    btn = gr.Button("Check")
    out = gr.Textbox(label="Status")
    btn.click(_gpu_hook, outputs=out)

demo.launch(server_name="0.0.0.0", server_port=7860, prevent_thread_lock=True, ssr_mode=False)
demo.app.router.routes.insert(0, APIRoute("/health", health, methods=["GET"]))
demo.app.router.routes.insert(0, APIRoute("/audio", audio, methods=["GET", "POST"]))

while True:
    time.sleep(3600)
