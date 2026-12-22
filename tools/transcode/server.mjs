#!/usr/bin/env node
/**
 * YTM Transcode Companion
 * -----------------------
 * Local ffmpeg helper for youtube-music-to-rblx.
 *
 * Roblox `Sound` decodes MP3 / OGG-Vorbis / WAV only. YouTube serves AAC (m4a)
 * or Opus (webm), neither of which the engine plays. This process pulls the
 * audio stream through the project's own InnerTube extractor (the Worker),
 * transcodes it to MP3 with ffmpeg and caches the result on disk.
 *
 * Run:   node tools/transcode/server.mjs
 * Env:   PORT=8788  WORKER_URL=...  FFMPEG=ffmpeg  OUT_BR=128  CACHE_DIR=...
 *
 * Routes:
 *   GET /health              -> { ok, ffmpeg, worker, cached }
 *   GET /audio?id=<videoId>  -> audio/mpeg (transcodes on first request)
 *   GET /meta?id=<videoId>   -> { cached, bytes, durationMs }
 *   GET /clear?id=<videoId>  -> { removed }
 */

import http from "node:http";
import fs from "node:fs";
import path from "node:path";
import { spawn, spawnSync } from "node:child_process";
import { fileURLToPath } from "node:url";

const HERE = path.dirname(fileURLToPath(import.meta.url));
const PORT = Number(process.env.PORT || 8788);
const HOST = process.env.HOST || "0.0.0.0";
const WORKER_URL = (process.env.WORKER_URL || "https://youtube-music-to-rblx.jpjgho.workers.dev").replace(/\/+$/, "");
const FFMPEG = process.env.FFMPEG || "ffmpeg";
const YTDLP = process.env.YTDLP || "yt-dlp";
const OUT_BR = Number(process.env.OUT_BR || 128);
// Render's filesystem is ephemeral; /tmp is the only writable place.
const CACHE_DIR = process.env.CACHE_DIR || path.join("/tmp", "cache");
const CACHE_MAX_MB = Number(process.env.CACHE_MAX_MB || 512);
const SAMPLE_RATE = Number(process.env.SAMPLE_RATE || 44100);
const CHANNELS = Number(process.env.CHANNELS || 2);
// Optional shared secret. When set, every non-health route requires it so a
// public Render URL cannot be used as a free ffmpeg farm.
const TRANSCODE_KEY = (process.env.TRANSCODE_KEY || "").trim();

fs.mkdirSync(CACHE_DIR, { recursive: true });

const jobs = new Map(); // id -> Promise<void>

function toolVersion(bin, arg = "-version") {
  const r = spawnSync(bin, [arg], { encoding: "utf8" });
  if (r.error || r.status !== 0) return null;
  return (r.stdout || "").split("\n")[0].trim();
}

const FF_VER = toolVersion(FFMPEG, "-version");
const YTDLP_VER = toolVersion(YTDLP, "--version");

function cachePath(id, br) {
  return path.join(CACHE_DIR, `${id}.${br}k.mp3`);
}

function isValidId(id) {
  return typeof id === "string" && /^[A-Za-z0-9_-]{6,20}$/.test(id);
}

async function fetchBytes(url, headers) {
  const res = await fetch(url, { headers, signal: AbortSignal.timeout(12000) });
  if (!res.ok) throw new Error(`fetch ${res.status} for ${url.slice(0, 80)}`);
  return Buffer.from(await res.arrayBuffer());
}

const IOS_UA = "com.google.ios.youtube/20.10.4 (iPhone16,2; U; CPU iOS 18_3_1 like Mac OS X;)";
const VISIONOS_UA = "Mozilla/5.0 (Macintosh; Intel Mac OS X 15_7_3) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/26.0 Safari/605.1.15";
const DESKTOP_UA = "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/157.0.0.0 Safari/537.36";

const PLAYER_CLIENTS = [
  {
    name: "VISIONOS",
    ua: VISIONOS_UA,
    headers: { "Origin": "https://www.youtube.com", "X-Youtube-Client-Name": "101", "X-Youtube-Client-Version": "1.02", "Cookie": "PREF=hl=en&tz=UTC; SOCS=CAI" },
    ctx: { client: { clientName: "VISIONOS", clientVersion: "1.02", deviceMake: "Apple", deviceModel: "RealityDevice17,1", userAgent: VISIONOS_UA, osName: "visionOS", osVersion: "26.5.23O471", hl: "en", timeZone: "UTC", utcOffsetMinutes: 0 } },
    playbackContext: { contentPlaybackContext: { html5Preference: "HTML5_PREF_WANTS" } },
  },
  {
    name: "IOS",
    ua: IOS_UA,
    ctx: { client: { clientName: "IOS", clientVersion: "20.10.4", deviceMake: "Apple", deviceModel: "iPhone16,2", osName: "iOS", osVersion: "18.3.1.22D72", hl: "en", gl: "US" } },
  },
  {
    name: "ANDROID_VR",
    ua: "com.google.android.apps.youtube.vr.oculus/1.60.19 (Linux; U; Android 12L; eureka-user Build/SQ3A.220605.009.A1) gzip",
    ctx: { client: { clientName: "ANDROID_VR", clientVersion: "1.60.19", androidSdkVersion: 32, osName: "Android", osVersion: "12L", hl: "en", gl: "US" } },
  },
  {
    name: "WEB_EMBEDDED_PLAYER",
    ua: DESKTOP_UA,
    ctx: { client: { clientName: "WEB_EMBEDDED_PLAYER", clientVersion: "1.20250101.01.00", hl: "en", gl: "US" }, thirdParty: { embedUrl: "https://www.youtube.com/" } },
  },
];

async function fetchVisitorData(id) {
  try {
    const res = await fetch(`https://www.youtube.com/watch?v=${encodeURIComponent(id)}&bpctr=9999999999&has_verified=1`, {
      headers: { "User-Agent": DESKTOP_UA, "Cookie": "PREF=hl=en&tz=UTC; SOCS=CAI" },
      signal: AbortSignal.timeout(6000),
    });
    if (!res.ok) return "";
    const html = await res.text();
    const m = /"VISITOR_DATA"\s*:\s*"([^"]+)"/.exec(html) || /"visitorData"\s*:\s*"([^"]+)"/.exec(html);
    return m ? m[1] : "";
  } catch {
    return "";
  }
}

/** Own extractor: resolve audio directly from this machine's IP (never a datacenter). */
async function resolveAudio(id) {
  const errors = [];
  const visitorData = await fetchVisitorData(id);
  for (const c of PLAYER_CLIENTS) {
    try {
      const hdrs = { "Content-Type": "application/json", "User-Agent": c.ua, ...(c.headers || {}) };
      if (visitorData) hdrs["X-Goog-Visitor-Id"] = visitorData;
      const body = { context: c.ctx, videoId: id, contentCheckOk: true, racyCheckOk: true };
      if (c.playbackContext) body.playbackContext = c.playbackContext;
      const res = await fetch("https://youtubei.googleapis.com/youtubei/v1/player?prettyPrint=false", {
        method: "POST",
        headers: hdrs,
        body: JSON.stringify(body),
        signal: AbortSignal.timeout(8000),
      });
      if (!res.ok) { errors.push(`${c.name}: HTTP ${res.status}`); continue; }
      const data = await res.json();
      const status = data?.playabilityStatus?.status;
      if (status !== "OK") { errors.push(`${c.name}: ${status}`); continue; }
      const formats = [
        ...(data?.streamingData?.adaptiveFormats || []),
        ...(data?.streamingData?.formats || []),
      ].filter((f) => typeof f?.url === "string" && f.url);
      const audio = formats
        .filter((f) => (f.mimeType || "").startsWith("audio/"))
        .sort((a, b) => Number(a.contentLength || 0) - Number(b.contentLength || 0));
      const chosen = audio.find((f) => f.itag === 140) || audio[0];
      if (!chosen) { errors.push(`${c.name}: no audio format`); continue; }
      return {
        url: chosen.url,
        headers: { "User-Agent": c.name === "VISIONOS" ? DESKTOP_UA : c.ua },
        itag: chosen.itag,
        mimeType: chosen.mimeType,
        contentLength: Number(chosen.contentLength || 0),
        durationMs: Number(chosen.approxDurationMs || 0) || Number(data?.videoDetails?.lengthSeconds || 0) * 1000,
        client: c.name,
      };
    } catch (err) {
      errors.push(`${c.name}: ${err.message}`);
    }
  }
  throw new Error(`resolve failed: ${errors.join(" | ")}`);
}

function isValidSource(value) {
  if (typeof value !== "string" || value.length < 20) return false;
  try {
    const u = new URL(value);
    return u.protocol === "https:" && /(^|\.)googlevideo\.com$/i.test(u.hostname);
  } catch {
    return false;
  }
}

function downloadWithYtDlp(id, tmpIn) {
  return new Promise((resolve, reject) => {
    if (!YTDLP_VER) return reject(new Error("yt-dlp not installed"));
    const url = `https://www.youtube.com/watch?v=${id}`;
    const args = [
      "--no-playlist",
      "--no-warnings",
      "--no-progress",
      "--force-overwrites",
      "-f", "bestaudio[ext=m4a]/bestaudio/best",
      "--extractor-args", "youtube:player_client=visionos,ios,android_vr",
      "-o", tmpIn,
      url,
    ];
    const p = spawn(YTDLP, args, { stdio: ["ignore", "ignore", "pipe"] });
    let err = "";
    const timer = setTimeout(() => {
      try { p.kill("SIGKILL"); } catch { /* ignore */ }
      reject(new Error("yt-dlp timed out"));
    }, 35000);
    p.stderr.on("data", (d) => { err += d.toString(); });
    p.on("error", (e) => { clearTimeout(timer); reject(e); });
    p.on("close", (code) => {
      clearTimeout(timer);
      if (code === 0 && fs.existsSync(tmpIn) && fs.statSync(tmpIn).size >= 4096) {
        return resolve();
      }
      reject(new Error(`yt-dlp exited ${code}: ${err.slice(0, 260)}`));
    });
  });
}

async function fetchViaWorker(id) {
  const mediaRes = await fetch(`${WORKER_URL}/media?id=${encodeURIComponent(id)}&quality=low`, {
    headers: { "X-Client-Key": process.env.CLIENT_KEY || "ytm-rblx-v8-9f3a7c2e1d4b8056" },
    signal: AbortSignal.timeout(10000),
  });
  if (!mediaRes.ok) throw new Error(`worker /media ${mediaRes.status}`);
  const meta = await mediaRes.json();
  if (!meta?.streamUrl) throw new Error("worker /media returned no streamUrl");
  const streamRes = await fetch(meta.streamUrl, {
    signal: AbortSignal.timeout(20000),
  });
  if (!streamRes.ok && streamRes.status !== 206) throw new Error(`worker /stream ${streamRes.status}`);
  return Buffer.from(await streamRes.arrayBuffer());
}

async function acquireSourceFile(id, sourceUrl, tmpIn) {
  const attempts = [];

  // 1. Direct residential source passed from client (&src=), if not IP-blocked.
  if (isValidSource(sourceUrl)) {
    try {
      const buf = await fetchBytes(sourceUrl, { "User-Agent": IOS_UA });
      if (buf.length >= 4096) {
        fs.writeFileSync(tmpIn, buf);
        return "client-src";
      }
      attempts.push(`client-src too small (${buf.length}B)`);
    } catch (e) {
      attempts.push(`client-src: ${e.message}`);
    }
  }

  // 2. Direct InnerTube player resolution from container IP.
  try {
    const resolved = await resolveAudio(id);
    const buf = await fetchBytes(resolved.url, resolved.headers);
    if (buf.length >= 4096) {
      fs.writeFileSync(tmpIn, buf);
      return `innertube:${resolved.client}`;
    }
    attempts.push(`innertube too small (${buf.length}B)`);
  } catch (e) {
    attempts.push(`innertube: ${e.message}`);
  }

  // 3. yt-dlp extractor fallback.
  try {
    await downloadWithYtDlp(id, tmpIn);
    return "yt-dlp";
  } catch (e) {
    attempts.push(`yt-dlp: ${e.message}`);
  }

  // 4. Worker /media -> /stream (solved via Cloudflare edge).
  try {
    const buf = await fetchViaWorker(id);
    if (buf.length >= 4096) {
      fs.writeFileSync(tmpIn, buf);
      return "worker-stream";
    }
    attempts.push(`worker-stream too small (${buf.length}B)`);
  } catch (e) {
    attempts.push(`worker-stream: ${e.message}`);
  }

  throw new Error(`all audio extractors failed (${attempts.join(" | ")})`);
}

function readReqBody(req, maxBytes = 32 * 1024 * 1024) {
  return new Promise((resolve, reject) => {
    const chunks = [];
    let total = 0;
    req.on("data", (c) => {
      total += c.length;
      if (total > maxBytes) {
        req.destroy();
        return reject(new Error("upload too large"));
      }
      chunks.push(c);
    });
    req.on("end", () => resolve(Buffer.concat(chunks)));
    req.on("error", reject);
  });
}

function runFfmpeg(tmpIn, tmpOut, br) {
  return new Promise((resolve, reject) => {
    const args = [
      "-hide_banner",
      "-loglevel", "error",
      "-y",
      "-threads", "0",
      "-i", tmpIn,
      "-vn",
      "-map", "0:a:0",
      "-ac", String(CHANNELS),
      "-ar", String(SAMPLE_RATE),
      "-c:a", "libmp3lame",
      "-compression_level", "9",
      "-b:a", `${br}k`,
      "-f", "mp3",
      tmpOut,
    ];
    const p = spawn(FFMPEG, args, { stdio: ["ignore", "ignore", "pipe"] });
    let err = "";
    p.stderr.on("data", (d) => { err += d.toString(); });
    p.on("error", reject);
    p.on("close", (code) => {
      if (code !== 0) reject(new Error(`ffmpeg exited ${code}: ${err.slice(0, 300)}`));
      else resolve();
    });
  });
}

async function transcode(id, br, sourceUrl, uploadedBuf) {
  const out = cachePath(id, br);
  if (fs.existsSync(out) && fs.statSync(out).size > 2048) return;

  const tmpIn = path.join(CACHE_DIR, `${id}.${Date.now()}.src`);
  const tmpOut = `${out}.tmp`;

  try {
    if (uploadedBuf && uploadedBuf.length >= 4096) {
      fs.writeFileSync(tmpIn, uploadedBuf);
      console.log(`[transcode] received client upload ${id} (${uploadedBuf.length} bytes)`);
    } else {
      const via = await acquireSourceFile(id, sourceUrl, tmpIn);
      console.log(`[transcode] acquired ${id} via ${via} (${fs.statSync(tmpIn).size} bytes)`);
    }

    await runFfmpeg(tmpIn, tmpOut, br);

    if (!fs.existsSync(tmpOut) || fs.statSync(tmpOut).size < 2048) {
      throw new Error("ffmpeg generated empty MP3 output");
    }
    fs.renameSync(tmpOut, out);
    pruneCache();
  } finally {
    try { if (fs.existsSync(tmpIn)) fs.unlinkSync(tmpIn); } catch { /* ignore */ }
    try { if (fs.existsSync(tmpOut)) fs.unlinkSync(tmpOut); } catch { /* ignore */ }
  }
}

function ensure(id, br, sourceUrl, uploadedBuf) {
  if (!jobs.has(id)) {
    const job = transcode(id, br, sourceUrl, uploadedBuf).finally(() => jobs.delete(id));
    jobs.set(id, job);
  }
  return jobs.get(id);
}

/** Keeps the ephemeral cache under CACHE_MAX_MB by deleting the oldest files. */
function pruneCache() {
  let entries;
  try {
    entries = fs
      .readdirSync(CACHE_DIR)
      .filter((f) => f.endsWith(".mp3"))
      .map((f) => {
        const full = path.join(CACHE_DIR, f);
        const st = fs.statSync(full);
        return { full, size: st.size, mtime: st.mtimeMs };
      });
  } catch {
    return;
  }
  let total = entries.reduce((sum, e) => sum + e.size, 0);
  const limit = CACHE_MAX_MB * 1024 * 1024;
  if (total <= limit) return;
  entries.sort((a, b) => a.mtime - b.mtime);
  for (const entry of entries) {
    if (total <= limit) break;
    try {
      fs.unlinkSync(entry.full);
      total -= entry.size;
    } catch {
      /* ignore */
    }
  }
}

function serveFile(req, res, file, type) {
  const stat = fs.statSync(file);
  const range = req.headers.range;
  const isHead = req.method === "HEAD";
  if (range) {
    const m = /bytes=(\d*)-(\d*)/.exec(range);
    const start = m && m[1] ? Number(m[1]) : 0;
    const rawEnd = m && m[2] ? Number(m[2]) : stat.size - 1;
    const end = Math.min(stat.size - 1, Number.isFinite(rawEnd) ? rawEnd : stat.size - 1);
    if (start >= stat.size || end < start) {
      res.writeHead(416, { "Content-Range": `bytes */${stat.size}` });
      res.end();
      return;
    }
    res.writeHead(206, {
      "Content-Type": type,
      "Content-Length": end - start + 1,
      "Content-Range": `bytes ${start}-${end}/${stat.size}`,
      "Accept-Ranges": "bytes",
      "Cache-Control": "public, max-age=86400",
      "Access-Control-Allow-Origin": "*",
    });
    if (isHead) return res.end();
    fs.createReadStream(file, { start, end }).pipe(res);
    return;
  }
  res.writeHead(200, {
    "Content-Type": type,
    "Content-Length": stat.size,
    "Accept-Ranges": "bytes",
    "Cache-Control": "public, max-age=86400",
    "Access-Control-Allow-Origin": "*",
  });
  if (isHead) return res.end();
  fs.createReadStream(file).pipe(res);
}

function json(res, code, body) {
  const text = JSON.stringify(body);
  res.writeHead(code, { "Content-Type": "application/json", "Access-Control-Allow-Origin": "*" });
  res.end(text);
}

const server = http.createServer(async (req, res) => {
  const url = new URL(req.url, `http://127.0.0.1:${PORT}`);
  const route = url.pathname.replace(/\/+$/, "") || "/";
  const id = (url.searchParams.get("id") || "").trim();
  const br = Math.max(64, Math.min(320, Number(url.searchParams.get("br") || OUT_BR)));

  try {
    if (route === "/") {
      return json(res, 200, { ok: true, ffmpeg: FF_VER || null, cached: fs.readdirSync(CACHE_DIR).filter((f) => f.endsWith(".mp3")).length });
    }

    if (route === "/health") {
      return json(res, 200, {
        ok: true,
        ffmpeg: FF_VER || null,
        ytdlp: YTDLP_VER || null,
        worker: WORKER_URL,
        cacheDir: CACHE_DIR,
        cached: fs.readdirSync(CACHE_DIR).filter((f) => f.endsWith(".mp3")).length,
        busy: jobs.size,
      });
    }

    if (TRANSCODE_KEY) {
      const provided = req.headers["x-transcode-key"] || url.searchParams.get("key") || "";
      if (provided !== TRANSCODE_KEY) return json(res, 401, { error: "missing or wrong transcode key" });
    }

    if (route === "/meta") {
      if (!isValidId(id)) return json(res, 400, { error: "bad id" });
      const file = cachePath(id, br);
      if (!fs.existsSync(file)) return json(res, 200, { id, cached: false });
      return json(res, 200, { id, cached: true, bytes: fs.statSync(file).size, file });
    }

    if (route === "/clear") {
      if (!isValidId(id)) return json(res, 400, { error: "bad id" });
      const file = cachePath(id, br);
      const had = fs.existsSync(file);
      if (had) fs.unlinkSync(file);
      return json(res, 200, { id, removed: had });
    }

    if (route === "/audio") {
      if (!FF_VER) return json(res, 503, { error: "ffmpeg not found", hint: "install ffmpeg or set FFMPEG" });
      if (!isValidId(id)) return json(res, 400, { error: "bad id" });
      const file = cachePath(id, br);
      if (fs.existsSync(file)) {
        if (req.method === "POST") req.resume();
        return serveFile(req, res, file, "audio/mpeg");
      }
      if (req.method === "POST") {
        const body = await readReqBody(req);
        if (body.length < 4096) return json(res, 400, { error: `uploaded audio too small (${body.length} bytes)` });
        await ensure(id, br, "", body);
        if (!fs.existsSync(file)) return json(res, 502, { error: "transcode produced no output" });
        return serveFile(req, res, file, "audio/mpeg");
      }
      if (url.searchParams.get("fast") === "1") {
        return json(res, 404, { id, cached: false });
      }
      const src = url.searchParams.get("src") || "";
      await ensure(id, br, src);
      if (!fs.existsSync(file)) return json(res, 502, { error: "transcode produced no output" });
      return serveFile(req, res, file, "audio/mpeg");
    }

    return json(res, 404, { error: `route not found: ${route}` });
  } catch (err) {
    const msg = String(err && err.message || err);
    const isExtractBlock = /all audio extractors failed|LOGIN_REQUIRED|resolve failed|yt-dlp/i.test(msg);
    return json(res, isExtractBlock ? 422 : 502, { error: msg });
  }
});

server.listen(PORT, HOST, () => {
  console.log(`[transcode] http://${HOST}:${PORT}  worker=${WORKER_URL}`);
  console.log(`[transcode] ffmpeg=${FF_VER || "NOT FOUND"}  cache=${CACHE_DIR} (max ${CACHE_MAX_MB} MB)`);
});
