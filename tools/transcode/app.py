import os, re, asyncio, time
from pathlib import Path
from fastapi import Request
from fastapi.responses import JSONResponse, FileResponse
from fastapi.routing import APIRoute
import gradio as gr
import httpx
import spaces

CACHE_DIR = Path("/tmp/cache")
CACHE_DIR.mkdir(parents=True, exist_ok=True)
TRANSCODE_KEY = os.environ.get("TRANSCODE_KEY", "").strip()
locks: dict[str, asyncio.Lock] = {}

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
    return {"ok": True, "service": "ytm-hf-gradio", "cached": len(list(CACHE_DIR.glob("*.mp3")))}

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
            if upload_bytes and len(upload_bytes) >= 4096:
                tmp_in.write_bytes(upload_bytes)
            elif src and src.startswith("https://") and "googlevideo.com" in src:
                async with httpx.AsyncClient(timeout=15.0) as client:
                    r = await client.get(src, headers={"User-Agent": "com.google.ios.youtube/20.10.4"})
                    r.raise_for_status()
                    tmp_in.write_bytes(r.content)
            else:
                proc = await asyncio.create_subprocess_exec(
                    "yt-dlp", "--no-playlist", "--no-warnings",
                    "--extractor-args", "youtube:player_client=ios,android_vr,web_embedded",
                    "-f", "bestaudio[ext=m4a]/bestaudio/best",
                    "-o", str(tmp_in), f"https://www.youtube.com/watch?v={vid}",
                    stdout=asyncio.subprocess.PIPE, stderr=asyncio.subprocess.PIPE
                )
                _, err = await proc.communicate()
                if proc.returncode != 0 or not tmp_in.exists():
                    raise RuntimeError(err.decode(errors="ignore")[:300])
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
    gr.Markdown("## 🎵 YTM Audio Transcoder\nEndpoints active: `/health` and `/audio?id=<videoId>&br=96`")
    btn = gr.Button("Check")
    out = gr.Textbox(label="Status")
    btn.click(_gpu_hook, outputs=out)

demo.launch(server_name="0.0.0.0", server_port=7860, prevent_thread_lock=True, ssr_mode=False)
demo.app.router.routes.insert(0, APIRoute("/health", health, methods=["GET"]))
demo.app.router.routes.insert(0, APIRoute("/audio", audio, methods=["GET", "POST"]))

while True:
    time.sleep(3600)
