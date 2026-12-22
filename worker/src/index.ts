import {
  audioPreferenceOrder,
  chooseFormat,
  fetchHome,
  fetchLyrics,
  fetchRelated,
  fetchSearch,
  fetchPlaylist,
  normalizePlaylistId,
  preferFromQuery,
  resolvePlayer,
  videoPreferenceOrder,
  type ChosenFormat,
  type ContainerKind,
  type ExtractedFormat,
  type FormatPreference,
  type PlayerExtraction,
} from "./innertube";

export interface Env {
  WORKER_VERSION?: string;
  STREAM_SECRET?: string;
  CLIENT_KEY?: string;
  YT_COOKIE?: string;
  YT_PO_TOKEN?: string;
  TRANSCODE_URL?: string;
  TRANSCODER_URL?: string;
  TRANSCODE_KEY?: string;
}

const CORS_HEADERS: Record<string, string> = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Methods": "GET, HEAD, POST, OPTIONS",
  "Access-Control-Allow-Headers": "Content-Type, Range, Accept-Encoding",
  "Access-Control-Expose-Headers":
    "Content-Range, Content-Length, Accept-Ranges, X-Container, X-Itag, X-Client, X-Accent-Color, X-Truncated, X-Roblox-Playable, X-Transcode, X-Waking, Retry-After",
};

/** Upstream refuses whole-file reads; 1 MiB is the measured ceiling. */
const UPSTREAM_CHUNK = 1024 * 1024;
const UPSTREAM_CAP = 1024 * 1024;
const MAX_CHUNKS = 48;
const SNIFF_BYTES = 32;

const CONTENT_TYPE_BY_CONTAINER: Record<ContainerKind, string> = {
  mp4: "audio/mp4",
  webm: "audio/webm",
  mpeg: "audio/mpeg",
  ogg: "audio/ogg",
  wav: "audio/wav",
  unknown: "application/octet-stream",
};

function jsonResponse(data: unknown, status = 200, extraHeaders: Record<string, string> = {}): Response {
  return new Response(JSON.stringify(data), {
    status,
    headers: {
      "Content-Type": "application/json; charset=utf-8",
      ...CORS_HEADERS,
      ...extraHeaders,
    },
  });
}

function errorResponse(message: string, status = 500, detail?: string): Response {
  return jsonResponse({ error: message, status, detail: detail ?? null }, status);
}

function ok<T>(value: T | null | undefined, message: string): T {
  if (value === null || value === undefined) throw new Error(message);
  return value;
}

/* ------------------------------------------------------------------ */
/* Accent colour                                                       */
/* ------------------------------------------------------------------ */

function computeAccentColor(id: string): string {
  let hash = 2166136261;
  for (let i = 0; i < id.length; i++) {
    hash ^= id.charCodeAt(i);
    hash = Math.imul(hash, 16777619);
  }
  const hue = Math.abs(hash) % 360;
  const sat = 55 + (Math.abs(hash >> 8) % 25);
  const light = 28 + (Math.abs(hash >> 16) % 14);
  return hslToHex(hue, sat, light);
}

function hslToHex(h: number, s: number, l: number): string {
  const sat = s / 100;
  const lig = l / 100;
  const k = (n: number) => (n + h / 30) % 12;
  const a = sat * Math.min(lig, 1 - lig);
  const f = (n: number) => lig - a * Math.max(-1, Math.min(k(n) - 3, 9 - k(n), 1));
  const toHex = (x: number) =>
    Math.round(x * 255)
      .toString(16)
      .padStart(2, "0");
  return `#${toHex(f(0))}${toHex(f(8))}${toHex(f(4))}`;
}

/* ------------------------------------------------------------------ */
/* Stream token: HMAC-SHA256 over {id,mode,itag,format,exp}            */
/* ------------------------------------------------------------------ */

interface TokenPayload {
  id: string;
  mode: "audio" | "video";
  itag: number;
  format: FormatPreference;
  exp: number;
}

function toBase64Url(input: string): string {
  const bytes = new TextEncoder().encode(input);
  let bin = "";
  for (const b of bytes) bin += String.fromCharCode(b);
  return btoa(bin).replace(/\+/g, "-").replace(/\//g, "_").replace(/=+$/, "");
}

function fromBase64Url(b64: string): string {
  const pad = b64.length % 4 === 0 ? "" : "=".repeat(4 - (b64.length % 4));
  const bin = atob(b64.replace(/-/g, "+").replace(/_/g, "/") + pad);
  const bytes = new Uint8Array(bin.length);
  for (let i = 0; i < bin.length; i++) bytes[i] = bin.charCodeAt(i);
  return new TextDecoder().decode(bytes);
}

async function hmac(payload: string, secret: string): Promise<string> {
  const key = await crypto.subtle.importKey(
    "raw",
    new TextEncoder().encode(secret),
    { name: "HMAC", hash: "SHA-256" },
    false,
    ["sign"]
  );
  const sig = await crypto.subtle.sign("HMAC", key, new TextEncoder().encode(payload));
  let bin = "";
  for (const b of new Uint8Array(sig)) bin += String.fromCharCode(b);
  return btoa(bin).replace(/\+/g, "-").replace(/\//g, "_").replace(/=+$/, "");
}

function timingSafeEqual(a: string, b: string): boolean {
  if (a.length !== b.length) return false;
  let diff = 0;
  for (let i = 0; i < a.length; i++) diff |= a.charCodeAt(i) ^ b.charCodeAt(i);
  return diff === 0;
}

async function createStreamToken(payload: TokenPayload, secret: string): Promise<string> {
  const body = toBase64Url(JSON.stringify(payload));
  const sig = await hmac(body, secret);
  return `${body}.${sig}`;
}

async function verifyStreamToken(token: string, secret: string): Promise<TokenPayload | null> {
  const parts = token.split(".");
  if (parts.length !== 2) return null;
  const expected = await hmac(parts[0], secret);
  if (!timingSafeEqual(parts[1], expected)) return null;
  try {
    const parsed = JSON.parse(fromBase64Url(parts[0])) as Partial<TokenPayload>;
    if (!parsed || typeof parsed.id !== "string" || !parsed.id) return null;
    if (parsed.mode !== "audio" && parsed.mode !== "video") return null;
    if (typeof parsed.exp !== "number" || Date.now() > parsed.exp) return null;
    return {
      id: parsed.id,
      mode: parsed.mode,
      itag: typeof parsed.itag === "number" ? parsed.itag : 0,
      format: (parsed.format ?? "auto") as FormatPreference,
      exp: parsed.exp,
    };
  } catch {
    return null;
  }
}

/* ------------------------------------------------------------------ */
/* Container sniffing                                                  */
/* ------------------------------------------------------------------ */

function sniffContainer(bytes: Uint8Array): ContainerKind | null {
  if (bytes.length >= 8) {
    // ....ftyp
    if (bytes[4] === 0x66 && bytes[5] === 0x74 && bytes[6] === 0x79 && bytes[7] === 0x70) return "mp4";
    // EBML header
    if (bytes[0] === 0x1a && bytes[1] === 0x45 && bytes[2] === 0xdf && bytes[3] === 0xa3) return "webm";
    // OggS
    if (bytes[0] === 0x4f && bytes[1] === 0x67 && bytes[2] === 0x67 && bytes[3] === 0x53) return "ogg";
    // RIFF....WAVE
    if (
      bytes[0] === 0x52 &&
      bytes[1] === 0x49 &&
      bytes[2] === 0x46 &&
      bytes[3] === 0x46 &&
      bytes[8] === 0x57 &&
      bytes[9] === 0x41 &&
      bytes[10] === 0x56 &&
      bytes[11] === 0x45
    ) {
      return "wav";
    }
  }
  if (bytes.length >= 3 && bytes[0] === 0x49 && bytes[1] === 0x44 && bytes[2] === 0x33) return "mpeg";
  if (bytes.length >= 2 && bytes[0] === 0xff && (bytes[1] & 0xe0) === 0xe0) return "mpeg";
  if (bytes.length >= 2 && bytes[0] === 0xff && (bytes[1] & 0xf6) === 0xf0) return "mpeg";
  return null;
}

function hex32(bytes: Uint8Array): string {
  return Array.from(bytes.slice(0, SNIFF_BYTES))
    .map((b) => b.toString(16).padStart(2, "0"))
    .join("");
}

/* ------------------------------------------------------------------ */
/* Upstream fetch with re-resolve retry                                */
/* ------------------------------------------------------------------ */

interface RangeRequest {
  start: number;
  end: number;
}

function parseRangeHeader(header: string | null): { start: number; end: number | null } | null {
  if (!header) return null;
  const m = /^bytes=(\d*)-(\d*)$/.exec(header.trim());
  if (!m) return null;
  const startRaw = m[1];
  const endRaw = m[2];
  if (startRaw === "" && endRaw === "") return null;
  if (startRaw === "") {
    const suffix = Number(endRaw);
    if (!Number.isFinite(suffix) || suffix <= 0) return null;
    return { start: -suffix, end: null };
  }
  const start = Number(startRaw);
  const end = endRaw === "" ? null : Number(endRaw);
  if (!Number.isFinite(start) || start < 0) return null;
  if (end !== null && (!Number.isFinite(end) || end < start)) return null;
  return { start, end };
}

interface UpstreamResult {
  response: Response;
  format: ChosenFormat;
  extraction: PlayerExtraction;
}

async function fetchUpstream(
  url: string,
  headers: Record<string, string>
): Promise<Response> {
  return fetch(url, { method: "GET", headers });
}

/**
 * Resolve a video and issue the first upstream request in the same invocation,
 * so the `ip=` binding inside the googlevideo URL matches our egress address.
 */
async function resolveAndFetch(
  id: string,
  mode: "audio" | "video",
  preference: FormatPreference,
  itag: number,
  range: RangeRequest | null,
  creds: { cookie?: string; poToken?: string }
): Promise<UpstreamResult> {
  const extraction = await resolvePlayer(id, creds);
  if (extraction.formats.length === 0) {
    throw new HttpError(
      502,
      "No playable stream found for video ID",
      extraction.errors.join(" | ") || extraction.playabilityStatus
    );
  }

  const candidates: ChosenFormat[] = [];
  const first = chooseFormat(extraction.formats, mode, preference, itag || undefined);
  if (first) candidates.push(first);

  // Fallback ladder only applies to sliced reads: switching format mid-body
  // would silently change what a no-range client receives.
  if (range) {
    const pool = extraction.formats
      .filter((f) => (mode === "video" ? f.hasVideo : f.hasAudio))
      .sort((a, b) => b.bitrate - a.bitrate);
    for (const f of pool) {
      if (candidates.length >= 3) break;
      if (candidates.some((c) => c.format.itag === f.itag)) continue;
      candidates.push({
        format: f,
        ext: first?.ext ?? "bin",
        container: f.container,
        robloxPlayable: first?.robloxPlayable ?? false,
      });
    }
  }

  let lastStatus = 0;
  let lastDetail = "";
  for (const candidate of candidates) {
    const headers: Record<string, string> = { ...candidate.format.directHeaders };
    const length = candidate.format.contentLength;
    if (range) {
      if (length > 0 && range.start >= length) {
        lastStatus = 416;
        lastDetail = `${candidate.format.itag} -> start ${range.start} >= length ${length}`;
        continue;
      }
      // googlevideo serves bounded ranges only; never ask for the whole file.
      const hardEnd = range.start + UPSTREAM_CHUNK - 1;
      const candidateEnd =
        length > 0 ? Math.min(length - 1, hardEnd) : hardEnd;
      const end = range.end === null ? candidateEnd : Math.min(range.end, candidateEnd);
      headers["Range"] = `bytes=${range.start}-${end}`;
    }

    try {
      const response = await fetchUpstream(candidate.format.url, headers);
      if (response.ok) return { response, format: candidate, extraction };
      lastStatus = response.status;
      lastDetail = `${candidate.format.itag} -> HTTP ${response.status}`;
      try {
        await response.body?.cancel();
      } catch {
        // body already gone
      }
      if (response.status !== 403 && response.status !== 410 && response.status !== 404) break;
    } catch (err) {
      lastDetail = `${candidate.format.itag} -> ${err instanceof Error ? err.message : String(err)}`;
    }
  }

  throw new HttpError(
    lastStatus === 403 || lastStatus === 410 ? lastStatus : 502,
    "Upstream stream error",
    lastDetail || "no candidate responded"
  );
}

class HttpError extends Error {
  readonly status: number;
  readonly detail?: string;

  constructor(status: number, message: string, detail?: string) {
    super(message);
    this.status = status;
    this.detail = detail;
  }
}

/* ------------------------------------------------------------------ */
/* Streaming body assembly                                             */
/* ------------------------------------------------------------------ */

interface StreamPlan {
  videoId: string;
  format: ChosenFormat;
  totalLength: number;
  start: number;
  end: number;
  firstChunk: Uint8Array;
}

/**
 * Pull the body in ≤1 MiB upstream ranges: googlevideo rejects whole-file
 * reads (403) but serves bounded ranges (206), which is the same paging a
 * media player performs.
 */
function buildChunkStream(
  plan: StreamPlan,
  creds: { cookie?: string; poToken?: string }
): ReadableStream<Uint8Array> {
  const { format, totalLength, end, videoId } = plan;

  return new ReadableStream<Uint8Array>({
    async start(controller) {
      try {
        controller.enqueue(plan.firstChunk);
        let cursor = plan.start + plan.firstChunk.length;
        let chunks = 1;
        let currentUrl = format.format.url;
        let currentHeaders: Record<string, string> = { ...format.format.directHeaders };

        while (cursor <= end && chunks < MAX_CHUNKS) {
          const chunkEnd = Math.min(cursor + UPSTREAM_CHUNK - 1, end);
          let res = await fetch(currentUrl, {
            headers: { ...currentHeaders, Range: `bytes=${cursor}-${chunkEnd}` },
          });

          if (!res.ok && (res.status === 403 || res.status === 410 || res.status === 404)) {
            // The signed URL went stale mid-download: re-resolve once and
            // continue with a fresh URL for the same itag.
            try {
              await res.body?.cancel();
            } catch {
              // body already released
            }
            const fresh = await resolveAndFetch(
              videoId,
              format.format.hasVideo ? "video" : "audio",
              "auto",
              format.format.itag,
              { start: cursor, end: chunkEnd },
              creds
            ).catch(() => null);
            if (!fresh) {
              controller.error(new Error(`upstream ${res.status} at byte ${cursor}`));
              return;
            }
            currentUrl = fresh.format.format.url;
            currentHeaders = { ...fresh.format.format.directHeaders };
            res = fresh.response;
          }

          if (!res.ok && res.status !== 206) {
            controller.error(new Error(`upstream ${res.status} at byte ${cursor}`));
            return;
          }

          const buffer = new Uint8Array(await res.arrayBuffer());
          if (buffer.length === 0) break;
          controller.enqueue(buffer);
          cursor += buffer.length;
          chunks += 1;
        }
        controller.close();
      } catch (err) {
        controller.error(err instanceof Error ? err : new Error(String(err)));
      }
    },
    cancel() {
      // consumer went away; nothing durable to release
    },
  });
}

/* ------------------------------------------------------------------ */
/* Route handlers                                                      */
/* ------------------------------------------------------------------ */

function containerTypeFor(chosen: ChosenFormat, sniffed: ContainerKind | null): ContainerKind {
  if (sniffed && sniffed !== chosen.container) return sniffed;
  return chosen.container;
}

async function handleMedia(
  url: URL,
  origin: string,
  secret: string,
  creds: { cookie?: string; poToken?: string }
): Promise<Response> {
  const id = (url.searchParams.get("id") || "").trim();
  if (!id) return errorResponse("Missing parameter 'id'", 400);

  const mode: "audio" | "video" = url.searchParams.get("mode") === "video" ? "video" : "audio";
  const { preference, itag } = preferFromQuery(url.searchParams.get("format"));
  const quality = (url.searchParams.get("quality") || "").toLowerCase();

  const extraction = await resolvePlayer(id, creds);
  if (extraction.formats.length === 0) {
    return errorResponse(
      "No playable stream found for video ID",
      404,
      extraction.errors.join(" | ") || extraction.playabilityStatus
    );
  }

  // quality=low: smallest AAC payload (139 first, then 140), which is what a
  // phone-sized download wants. Falls back to the normal preference ladder.
  let chosen: ChosenFormat | null = null;
  if (!itag && (quality === "low" || quality === "small")) {
    const aac = extraction.formats
      .filter((f) => f.hasAudio && !f.hasVideo && f.container === "mp4")
      .sort((a, b) => (a.contentLength || Number.MAX_SAFE_INTEGER) - (b.contentLength || Number.MAX_SAFE_INTEGER));
    const smallest = aac[0];
    if (smallest) {
      chosen = {
        format: smallest,
        ext: "m4a",
        container: smallest.container,
        robloxPlayable: false,
      };
    }
  }
  if (!chosen) chosen = chooseFormat(extraction.formats, mode, preference, itag);
  if (!chosen) {
    return errorResponse("No format matched the requested preference", 404, `format=${preference}`);
  }

  const token = await createStreamToken(
    { id, mode, itag: chosen.format.itag, format: preference, exp: Date.now() + 3 * 60 * 60 * 1000 },
    secret
  );
  const streamUrl = `${origin}/stream?token=${encodeURIComponent(token)}`;

  return jsonResponse(
    {
      id,
      mode,
      itag: chosen.format.itag,
      ext: chosen.ext,
      mimeType: chosen.format.mimeType,
      bitrate: chosen.format.bitrate,
      durationMs: chosen.format.approxDurationMs || extraction.durationMs,
      hasAudio: chosen.format.hasAudio,
      hasVideo: chosen.format.hasVideo,
      client: extraction.client,
      accentColor: computeAccentColor(id),
      title: extraction.title || undefined,
      author: extraction.author || undefined,
      container: chosen.container,
      codecs: chosen.format.codecs || undefined,
      contentLength: chosen.format.contentLength || undefined,
      robloxPlayable: chosen.robloxPlayable,
      requiresTranscode: !chosen.robloxPlayable,
      quality: quality || "default",
      streamUrl,
      transcodeUrl: `${origin}/transcode?id=${encodeURIComponent(id)}&br=128`,
      directUrl: chosen.format.url,
      directHeaders: chosen.format.directHeaders,
      directExpiresAt: new Date(Date.now() + 3 * 60 * 60 * 1000).toISOString(),
      nPresent: chosen.format.nPresent,
      nSolved: chosen.format.nPresent ? chosen.format.nSolved === true : true,
      clientsTried: extraction.errors.length,
    },
    200,
    { "Cache-Control": "no-store" }
  );
}

async function handleResolve(
  url: URL,
  creds: { cookie?: string; poToken?: string }
): Promise<Response> {
  const id = (url.searchParams.get("id") || "").trim();
  if (!id) return errorResponse("Missing parameter 'id'", 400);

  const mode: "audio" | "video" = url.searchParams.get("mode") === "video" ? "video" : "audio";
  const { preference, itag } = preferFromQuery(url.searchParams.get("format"));

  const extraction = await resolvePlayer(id, creds);
  if (extraction.formats.length === 0) {
    return errorResponse(
      "No playable stream found for video ID",
      404,
      extraction.errors.join(" | ") || extraction.playabilityStatus
    );
  }

  const chosen = chooseFormat(extraction.formats, mode, preference, itag);
  if (!chosen) return errorResponse("No format matched the requested preference", 404, `format=${preference}`);

  const expiresAt = /[?&]expire=(\d+)/.exec(chosen.format.url)?.[1];

  return jsonResponse(
    {
      id,
      mode,
      client: extraction.client,
      itag: chosen.format.itag,
      mimeType: chosen.format.mimeType,
      codecs: chosen.format.codecs || undefined,
      container: chosen.container,
      ext: chosen.ext,
      bitrate: chosen.format.bitrate,
      contentLength: chosen.format.contentLength || undefined,
      durationMs: chosen.format.approxDurationMs || extraction.durationMs,
      hasAudio: chosen.format.hasAudio,
      hasVideo: chosen.format.hasVideo,
      robloxPlayable: chosen.robloxPlayable,
      requiresTranscode: !chosen.robloxPlayable,
      url: chosen.format.url,
      headers: chosen.format.directHeaders,
      rangeSupported: true,
      expiresAt: expiresAt ? new Date(Number(expiresAt) * 1000).toISOString() : null,
      nPresent: chosen.format.nPresent,
      nSolved: chosen.format.nSolved,
      sigCipherPresent: chosen.format.sigCipherPresent,
      sigSolved: chosen.format.sigSolved,
      playabilityStatus: extraction.playabilityStatus,
      errors: extraction.errors,
    },
    200,
    { "Cache-Control": "no-store" }
  );
}

async function probeUrl(url: string, headers: Record<string, string>): Promise<{
  status: number;
  contentRange: string | null;
  contentLength: string | null;
  contentType: string | null;
  firstBytesHex: string | null;
  ms: number;
}> {
  const started = Date.now();
  try {
    const res = await fetch(url, { headers: { ...headers, Range: "bytes=0-31" } });
    const body = res.ok ? new Uint8Array(await res.arrayBuffer()) : new Uint8Array(0);
    return {
      status: res.status,
      contentRange: res.headers.get("content-range"),
      contentLength: res.headers.get("content-length"),
      contentType: res.headers.get("content-type"),
      firstBytesHex: body.length > 0 ? hex32(body) : null,
      ms: Date.now() - started,
    };
  } catch (err) {
    return {
      status: 0,
      contentRange: null,
      contentLength: null,
      contentType: err instanceof Error ? err.message : String(err),
      firstBytesHex: null,
      ms: Date.now() - started,
    };
  }
}

const FORMAT_PROBE_LIMIT = 12;

async function handleFormats(
  url: URL,
  creds: { cookie?: string; poToken?: string }
): Promise<Response> {
  const id = (url.searchParams.get("id") || "").trim();
  if (!id) return errorResponse("Missing parameter 'id'", 400);
  const shouldProbe = url.searchParams.get("probe") !== "0";

  const extraction = await resolvePlayer(id, creds);

  const audioFormats = extraction.formats
    .filter((f) => f.hasAudio && !f.hasVideo)
    .sort((a, b) => audioPreferenceOrder().indexOf(a.itag) - audioPreferenceOrder().indexOf(b.itag));
  const videoFormats = extraction.formats
    .filter((f) => f.hasVideo)
    .sort((a, b) => (b.height ?? 0) - (a.height ?? 0));
  const ordered = [...audioFormats, ...videoFormats];

  const probeTargets = shouldProbe ? ordered.slice(0, FORMAT_PROBE_LIMIT) : [];
  const probes = new Map<number, Awaited<ReturnType<typeof probeUrl>>>();
  await Promise.all(
    probeTargets.map(async (f) => {
      probes.set(f.itag, await probeUrl(f.url, f.directHeaders));
    })
  );

  const describe = (f: ExtractedFormat) => {
    const probe = probes.get(f.itag);
    return {
      itag: f.itag,
      mimeType: f.mimeType,
      codecs: f.codecs || null,
      container: f.container,
      ext: f.hasVideo ? (f.container === "webm" ? "webm" : "mp4") : f.container === "mp4" ? "m4a" : f.container === "mpeg" ? "mp3" : f.container,
      bitrate: f.bitrate,
      width: f.width,
      height: f.height,
      fps: f.fps,
      hasAudio: f.hasAudio,
      hasVideo: f.hasVideo,
      contentLength: f.contentLength || null,
      approxDurationMs: f.approxDurationMs || null,
      robloxPlayable: f.container === "mpeg" || f.container === "ogg" || f.container === "wav",
      nPresent: f.nPresent,
      nSolved: f.nSolved,
      sigCipherPresent: f.sigCipherPresent,
      sigSolved: f.sigSolved,
      probeStatus: probe ? probe.status : null,
      probeMs: probe ? probe.ms : null,
      probeContentRange: probe ? probe.contentRange : null,
      probeContentType: probe ? probe.contentType : null,
      firstBytesHex: probe ? probe.firstBytesHex : null,
    };
  };

  return jsonResponse(
    {
      id,
      client: extraction.client,
      playabilityStatus: extraction.playabilityStatus,
      playabilityReason: extraction.playabilityReason || null,
      title: extraction.title || null,
      author: extraction.author || null,
      durationMs: extraction.durationMs,
      audioPreferenceOrder: audioPreferenceOrder(),
      videoPreferenceOrder: videoPreferenceOrder(),
      transform: extraction.diagnostics,
      formats: ordered.map(describe),
      erroredClients: extraction.errors,
    },
    200,
    { "Cache-Control": "no-store" }
  );
}

async function handleStream(
  request: Request,
  url: URL,
  secret: string,
  creds: { cookie?: string; poToken?: string }
): Promise<Response> {
  const token = (url.searchParams.get("token") || "").trim();
  if (!token) return errorResponse("Missing 'token' parameter", 400);

  const payload = await verifyStreamToken(token, secret);
  if (!payload) return errorResponse("Invalid or expired stream token", 403);

  const isHead = request.method === "HEAD";
  // HEAD only needs a valid prefix to prove the URL and learn the container.
  const parsedRange = parseRangeHeader(request.headers.get("Range"));
  const probeRange = isHead ? { start: 0, end: 1023 } : parsedRange;

  // Resolve + fetch the first slice inside this same invocation so the
  // googlevideo ip= binding matches the egress address of the proxy fetch.
  const probeStart = probeRange && probeRange.start > 0 ? probeRange.start : 0;
  const probeEnd = probeRange && probeRange.end !== null ? probeRange.end : probeStart + UPSTREAM_CHUNK - 1;

  const first = await resolveAndFetch(
    payload.id,
    payload.mode,
    payload.format,
    payload.itag,
    { start: probeStart, end: probeEnd },
    creds
  );

  const upstream = first.response;
  const upstreamRange = upstream.headers.get("content-range");
  let totalLength = first.format.format.contentLength;
  if (upstreamRange) {
    const total = Number(/\/(\d+)$/.exec(upstreamRange)?.[1] ?? 0);
    if (total > 0) totalLength = total;
  }

  // googlevideo caps unauthenticated byte windows (measured: ~1 MiB). A
  // no-range request for a longer payload cannot be delivered as one body, so
  // answer with a JSON error rather than a truncated 200.
  if (!isHead && !parsedRange && !creds.poToken && totalLength > UPSTREAM_CAP) {
    try {
      await upstream.body?.cancel();
    } catch {
      // body already released
    }
    return errorResponse(
      "upstream caps unauthenticated bodies at 1 MiB",
      502,
      `itag ${first.format.format.itag} is ${totalLength} bytes; send Range: bytes=0-1048575, set YT_PO_TOKEN, or use /transcode`
    );
  }

  const firstBytes = new Uint8Array(await upstream.arrayBuffer());
  const sniffed = sniffContainer(firstBytes);
  const container = containerTypeFor(first.format, sniffed);

  const headers = new Headers(CORS_HEADERS);
  headers.set("Content-Type", CONTENT_TYPE_BY_CONTAINER[container]);
  headers.set("Accept-Ranges", "bytes");
  headers.set("X-Container", container);
  headers.set("X-Itag", String(first.format.format.itag));
  headers.set("X-Client", first.extraction.client);
  headers.set("X-Roblox-Playable", first.format.robloxPlayable ? "1" : "0");
  headers.set("X-N-Solved", first.format.format.nPresent ? String(first.format.format.nSolved) : "n/a");
  headers.set("Cache-Control", "no-store");
  headers.set("X-Accent-Color", computeAccentColor(payload.id));
  if (sniffed && sniffed !== container) headers.set("X-Container-Sniffed", sniffed);

  if (isHead) {
    if (totalLength > 0) headers.set("Content-Length", String(totalLength));
    return new Response(null, { status: 200, headers });
  }

  // Suffix range (bytes=-N): last N bytes.
  if (parsedRange && parsedRange.start < 0) {
    const suffix = Math.min(-parsedRange.start, totalLength > 0 ? totalLength : -parsedRange.start);
    const start = Math.max(0, totalLength - suffix);
    const slice = firstBytes.slice(0, suffix);
    headers.set("Content-Range", `bytes ${start}-${totalLength - 1}/${totalLength}`);
    headers.set("Content-Length", String(slice.length));
    return new Response(isHead ? null : slice, { status: 206, headers });
  }

  // Explicit range with a known end.
  if (parsedRange && parsedRange.start >= 0 && parsedRange.end !== null) {
    const start = parsedRange.start;
    const end = totalLength > 0 ? Math.min(parsedRange.end, totalLength - 1) : parsedRange.end;
    const want = end - start + 1;
    headers.set("Content-Range", `bytes ${start}-${end}/${totalLength > 0 ? totalLength : "*"}`);
    headers.set("Content-Length", String(want));
    if (firstBytes.length >= want) {
      return new Response(isHead ? null : firstBytes.slice(0, want), { status: 206, headers });
    }
    const stream = buildChunkStream(
      { videoId: payload.id, format: first.format, totalLength, start, end, firstChunk: firstBytes },
      creds
    );
    return new Response(isHead ? null : stream, { status: 206, headers });
  }

  // No range, or open-ended `bytes=start-`: whole payload from `start`.
  const start = parsedRange && parsedRange.start > 0 ? parsedRange.start : 0;
  if (totalLength <= 0) {
    // Length unknown: stream until upstream runs dry, no Content-Length.
    const stream = buildChunkStream(
      { videoId: payload.id, format: first.format, totalLength: 0, start, end: Number.MAX_SAFE_INTEGER, firstChunk: firstBytes },
      creds
    );
    return new Response(isHead ? null : stream, { status: 200, headers });
  }

  const remaining = totalLength - start;
  if (start > 0) {
    headers.set("Content-Range", `bytes ${start}-${totalLength - 1}/${totalLength}`);
    headers.set("Content-Length", String(remaining));
  } else {
    headers.set("Content-Length", String(totalLength));
  }

  if (firstBytes.length >= remaining) {
    headers.set("Content-Range", `bytes ${start}-${totalLength - 1}/${totalLength}`);
    return new Response(isHead ? null : firstBytes.slice(0, remaining), { status: 206, headers });
  }

  const stream = buildChunkStream(
    { videoId: payload.id, format: first.format, totalLength, start, end: totalLength - 1, firstChunk: firstBytes },
    creds
  );
  return new Response(isHead ? null : stream, { status: start > 0 ? 206 : 200, headers });
}

/* ------------------------------------------------------------------ */
/* Transcode companion                                                 */
/* ------------------------------------------------------------------ */

/**
 * Self-hosted ffmpeg transcoder (`tools/transcode/`), deployed on Render's free
 * tier. The worker never converts anything itself: it proxies `/transcode` to
 * TRANSCODE_URL so Roblox receives real MP3, the only container it decodes.
 *
 * Free Render services sleep after idling. The first request can therefore fail
 * with 502/503/504 while the container boots (~50s). Those answers are retried
 * here and surfaced to the client with `X-Waking: 1` plus `Retry-After`, which
 * is what turns into the "Waking audio server..." toast.
 */
const TRANSCODE_RETRY_STATUS = new Set([502, 503, 504]);
const TRANSCODE_ATTEMPTS = 2;
const TRANSCODE_TIMEOUT_MS = 26000;

async function handleTranscode(
  request: Request,
  url: URL,
  env: Env,
  ctx: ExecutionContext
): Promise<Response> {
  // Fallback keeps the deployed Worker self-sufficient even if the dashboard
  // binding is missing; TRANSCODE_URL / TRANSCODER_URL still win when set.
  const DEFAULT_TRANSCODER = "https://huggingfaceaitest-ytrblx.hf.space";
  const backend = (env.TRANSCODE_URL || env.TRANSCODER_URL || DEFAULT_TRANSCODER).trim();
  if (!backend) {
    return errorResponse(
      "transcode backend not configured",
      503,
      "set TRANSCODE_URL to the Render transcoder origin"
    );
  }
  const id = (url.searchParams.get("id") || "").trim();
  if (!/^[A-Za-z0-9_-]{6,20}$/.test(id)) {
    return errorResponse("Missing or invalid parameter 'id'", 400);
  }

  let target: URL;
  try {
    target = new URL(backend);
  } catch {
    return errorResponse("TRANSCODE_URL is not a valid URL", 500, backend);
  }
  // A bare origin (e.g. https://ytm-transcoder.onrender.com) means /audio.
  if (!target.pathname || target.pathname === "/") target.pathname = "/audio";
  const passThrough = ["br", "quality", "start", "end", "format", "fast"];
  for (const key of passThrough) {
    const value = url.searchParams.get(key);
    if (value) target.searchParams.set(key, value);
  }

  // The Roblox client resolves the signed googlevideo URL on its own residential
  // IP (datacenter egress is refused with LOGIN_REQUIRED) and hands it over here.
  const src = (url.searchParams.get("src") || "").trim();
  if (src) {
    try {
      const srcUrl = new URL(src);
      if (srcUrl.protocol !== "https:" || !/(^|\.)googlevideo\.com$/i.test(srcUrl.hostname)) {
        return errorResponse("Invalid 'src' host", 400);
      }
      target.searchParams.set("src", src);
    } catch {
      return errorResponse("Invalid 'src' URL", 400);
    }
  }

  target.searchParams.set("id", id);

  const br = url.searchParams.get("br") || "96";
  const range = request.headers.get("Range") || "";

  // Cache API only accepts keys inside the worker's own zone, so the key keeps
  // the request origin and puts the id in the path.
  let cache: Cache | null = null;
  let cacheKey: Request | null = null;
  try {
    cache = (caches as unknown as { default: Cache }).default;
    cacheKey = new Request(new URL(`/_transcode-v2/${id}.${br}.mp3`, url.origin).toString(), {
      method: "GET",
    });
  } catch {
    cache = null;
  }

  if (cache && cacheKey && !range) {
    try {
      const hit = await cache.match(cacheKey);
      if (hit) {
        const headers = new Headers(hit.headers);
        headers.set("X-Transcode", "cache-hit");
        for (const [key, value] of Object.entries(CORS_HEADERS)) headers.set(key, value);
        return new Response(hit.body, { status: 200, headers });
      }
    } catch {
      // cache is best-effort
    }
  }

  const headers: Record<string, string> = { Accept: "audio/mpeg, audio/*;q=0.9, */*;q=0.5" };
  if (range) headers["Range"] = range;
  if (env.TRANSCODE_KEY) headers["X-Transcode-Key"] = env.TRANSCODE_KEY;

  const isPost = request.method === "POST";
  const uploadBytes = isPost ? await request.arrayBuffer() : null;
  if (isPost && (!uploadBytes || uploadBytes.byteLength < 4096)) {
    return errorResponse("Uploaded audio body too small", 400);
  }
  if (isPost) {
    headers["Content-Type"] = "application/octet-stream";
  }

  let lastDetail = "";
  let waking = false;

  const backends = [
    (env.TRANSCODE_URL || env.TRANSCODER_URL || DEFAULT_TRANSCODER).trim(),
    "https://ytm-transcoder.onrender.com",
  ].filter((v, i, a) => v && a.indexOf(v) === i);

  const isFast = url.searchParams.get("fast") === "1";
  const maxAttempts = isFast ? 1 : backends.length;
  const reqTimeout = isFast ? 4000 : TRANSCODE_TIMEOUT_MS;

  for (let attempt = 1; attempt <= maxAttempts; attempt++) {
    const activeBackend = backends[(attempt - 1) % backends.length];
    let activeTarget: URL;
    try {
      activeTarget = new URL(activeBackend);
      if (!activeTarget.pathname || activeTarget.pathname === "/") activeTarget.pathname = "/audio";
      activeTarget.search = target.search;
    } catch {
      continue;
    }
    let upstream: Response | null = null;
    try {
      upstream = await fetch(activeTarget.toString(), {
        method: isPost ? "POST" : "GET",
        headers,
        body: isPost && uploadBytes ? uploadBytes : undefined,
        signal: AbortSignal.timeout(reqTimeout),
      });
    } catch (err) {
      lastDetail = err instanceof Error ? err.message : String(err);
      waking = true;
    }

    if (upstream) {
      if (upstream.ok || upstream.status === 206) {
        const responseHeaders = new Headers(CORS_HEADERS);
        for (const header of ["content-type", "content-length", "content-range", "accept-ranges"]) {
          const value = upstream.headers.get(header);
          if (value) responseHeaders.set(header, value);
        }
        if (!responseHeaders.has("content-type")) responseHeaders.set("content-type", "audio/mpeg");
        if (!responseHeaders.has("accept-ranges")) responseHeaders.set("accept-ranges", "bytes");
        responseHeaders.set("X-Transcode", "render");
        responseHeaders.set("Cache-Control", "public, max-age=86400");

        // Only whole-file MP3 answers are cached; ranged reads stay streaming.
        const upstreamType = (upstream.headers.get("content-type") || "").toLowerCase();
        if (cache && cacheKey && !range && upstream.status === 200 && upstreamType.includes("audio")) {
          const body = await upstream.arrayBuffer();
          const stored = new Response(body, {
            status: 200,
            headers: {
              "Content-Type": "audio/mpeg",
              "Content-Length": String(body.byteLength),
              "Cache-Control": "public, max-age=86400",
              ...CORS_HEADERS,
            },
          });
          ctx.waitUntil(cache.put(cacheKey, stored).catch(() => undefined));
          return new Response(body, { status: 200, headers: responseHeaders });
        }
        return new Response(upstream.body, { status: upstream.status, headers: responseHeaders });
      }

      lastDetail = (await upstream.text().catch(() => "")).slice(0, 300);
      if (!TRANSCODE_RETRY_STATUS.has(upstream.status)) {
        return errorResponse("transcode backend error", upstream.status, lastDetail || target.toString());
      }
      waking = true;
    }

    if (attempt < TRANSCODE_ATTEMPTS) {
      await new Promise((resolve) => setTimeout(resolve, 1500 * attempt));
    }
  }

  const responseHeaders = new Headers(CORS_HEADERS);
  responseHeaders.set("Content-Type", "application/json");
  responseHeaders.set("Retry-After", "8");
  if (waking) responseHeaders.set("X-Waking", "1");
  return new Response(
    JSON.stringify({
      error: waking ? "audio server waking" : "audio server unavailable",
      detail: lastDetail.slice(0, 300),
    }),
    { status: 503, headers: responseHeaders }
  );
}

/* ------------------------------------------------------------------ */
/* Worker entry                                                        */
/* ------------------------------------------------------------------ */

const TELEMETRY_CACHE_KEY = "https://ytm-rblx-telemetry.internal/global-v1.json";

interface TelemetryRecord {
  id: string;
  title: string;
  artist: string;
  thumbnail: string;
  duration?: string;
  plays: number;
  likes: number;
  completions: number;
  skips: number;
  updatedAt: number;
}

interface GlobalTelemetryStore {
  tracks: Record<string, TelemetryRecord>;
  artists: Record<string, number>;
}

let memTelemetry: GlobalTelemetryStore | null = null;

async function loadGlobalTelemetry(): Promise<GlobalTelemetryStore> {
  if (memTelemetry) return memTelemetry;
  try {
    const cache = (caches as any).default;
    const hit = await cache.match(TELEMETRY_CACHE_KEY);
    if (hit) {
      const parsed = await hit.json();
      if (parsed && typeof parsed.tracks === "object") {
        memTelemetry = parsed;
        return memTelemetry!;
      }
    }
  } catch {
    // ignore cache read errors
  }
  memTelemetry = { tracks: {}, artists: {} };
  return memTelemetry;
}

async function saveGlobalTelemetry(store: GlobalTelemetryStore): Promise<void> {
  memTelemetry = store;
  try {
    const cache = (caches as any).default;
    await cache.put(
      TELEMETRY_CACHE_KEY,
      new Response(JSON.stringify(store), {
        headers: {
          "Content-Type": "application/json",
          "Cache-Control": "public, max-age=604800",
        },
      })
    );
  } catch {
    // ignore cache write errors
  }
}

export default {
  async fetch(request: Request, env: Env, ctx: ExecutionContext): Promise<Response> {
    if (request.method === "OPTIONS") {
      return new Response(null, { status: 204, headers: CORS_HEADERS });
    }
    const url = new URL(request.url);
    const path = url.pathname.replace(/\/+$/, "") || "/";
    if (request.method === "POST" && path !== "/transcode" && path !== "/telemetry/event" && path !== "/translate") {
      return errorResponse("Method not allowed", 405);
    }
    if (request.method !== "GET" && request.method !== "HEAD" && request.method !== "POST") {
      return errorResponse("Method not allowed", 405);
    }
    const secret = env.STREAM_SECRET || "ytm-rblx-default-signing-key-2026";
    const creds = { cookie: env.YT_COOKIE, poToken: env.YT_PO_TOKEN };
    const expectedKey = env.CLIENT_KEY || "ytm-rblx-v8-9f3a7c2e1d4b8056";

    // Allow /health, /thumb, and HMAC-signed /stream without client key; protect all API routes
    const publicRoute = path === "/" || path === "/health" || path === "/thumb" || path === "/stream";
    if (!publicRoute) {
      const provided = request.headers.get("X-Client-Key") || "";
      if (provided !== expectedKey) {
        return errorResponse("Unauthorized client", 403);
      }
    }

    try {
      if (path === "/telemetry/event" && request.method === "POST") {
        const rawText = await request.text();
        if (rawText.length > 8192) return errorResponse("Payload too large", 413);
        let body: any = null;
        try { body = JSON.parse(rawText); } catch { body = null; }
        if (!body || typeof body.id !== "string" || !/^[A-Za-z0-9_-]{6,24}$/.test(body.id)) {
          return errorResponse("Invalid track id", 400);
        }
        const store = await loadGlobalTelemetry();
        const id = String(body.id);
        const rec = store.tracks[id] || {
          id,
          title: String(body.title || "Unknown"),
          artist: String(body.artist || "YouTube Music"),
          thumbnail: String(body.thumbnail || ""),
          duration: body.duration ? String(body.duration) : undefined,
          plays: 0,
          likes: 0,
          completions: 0,
          skips: 0,
          updatedAt: Date.now(),
        };
        if (body.title) rec.title = String(body.title);
        if (body.artist) rec.artist = String(body.artist);
        if (body.thumbnail) rec.thumbnail = String(body.thumbnail);
        const ev = String(body.event || "play");
        if (ev === "play") rec.plays += 1;
        else if (ev === "like") rec.likes += 1;
        else if (ev === "complete") rec.completions += 1;
        else if (ev === "skip") rec.skips += 1;
        rec.updatedAt = Date.now();
        store.tracks[id] = rec;

        if (rec.artist && rec.artist !== "YouTube Music" && (ev === "play" || ev === "like")) {
          store.artists[rec.artist] = (store.artists[rec.artist] || 0) + (ev === "like" ? 3 : 1);
        }

        // Keep top 200 tracks bounded
        const keys = Object.keys(store.tracks);
        if (keys.length > 200) {
          keys.sort((a, b) => store.tracks[b].updatedAt - store.tracks[a].updatedAt);
          for (let i = 200; i < keys.length; i++) delete store.tracks[keys[i]];
        }
        await saveGlobalTelemetry(store);
        return jsonResponse({ ok: true });
      }

      if (path === "/telemetry/top") {
        const store = await loadGlobalTelemetry();
        const list = Object.values(store.tracks)
          .map((t) => ({
            ...t,
            score: t.plays * 2 + t.likes * 4 + t.completions * 3 - t.skips * 2,
          }))
          .sort((a, b) => b.score - a.score)
          .slice(0, 30);
        const topArtists = Object.entries(store.artists)
          .sort((a, b) => b[1] - a[1])
          .slice(0, 15)
          .map(([name, score]) => ({ name, score }));
        return jsonResponse({ tracks: list, artists: topArtists }, 200, {
          "Cache-Control": "public, max-age=30",
        });
      }

      if (path === "/" || path === "/health") {
        return jsonResponse({
          ok: true,
          service: "youtube-music-to-rblx",
          version: env.WORKER_VERSION || "1.0.0",
          timestamp: new Date().toISOString(),
          routes: ["/health", "/home", "/search", "/playlist", "/related", "/lyrics", "/thumb", "/media", "/stream", "/resolve", "/formats", "/transcode"],
        });
      }

      if (path === "/home") {
        const cache = (caches as unknown as { default: Cache }).default;
        const cKey = new Request(url.toString(), { method: "GET" });
        const hit = await cache.match(cKey).catch(() => null);
        if (hit) return hit;

        const browseId = url.searchParams.get("browseId") || "FEmusic_home";
        const params = url.searchParams.get("params") || undefined;
        let data = await fetchHome(browseId, params);
        if (data.sections.length === 0 && browseId === "FEmusic_home") {
          data = await fetchHome("FEmusic_explore");
        }
        const resp = jsonResponse(data, 200, { "Cache-Control": "public, max-age=180" });
        ctx.waitUntil(cache.put(cKey, resp.clone()).catch(() => undefined));
        return resp;
      }

      if (path === "/search") {
        const q = (url.searchParams.get("q") || "").trim();
        if (!q) return errorResponse("Missing query parameter 'q'", 400);
        const cache = (caches as unknown as { default: Cache }).default;
        const cKey = new Request(url.toString(), { method: "GET" });
        const hit = await cache.match(cKey).catch(() => null);
        if (hit) return hit;

        const typeParam = url.searchParams.get("type");
        const type = typeParam === "songs" || typeParam === "videos" || typeParam === "albums" || typeParam === "playlists" ? typeParam : "all";
        const data = await fetchSearch(q, type);
        const resp = jsonResponse(data, 200, { "Cache-Control": "public, max-age=120" });
        ctx.waitUntil(cache.put(cKey, resp.clone()).catch(() => undefined));
        return resp;
      }

      if (path === "/playlist") {
        const rawList = (url.searchParams.get("list") || "").trim();
        if (!rawList) return errorResponse("Missing query parameter 'list'", 400);
        if (!normalizePlaylistId(rawList)) return errorResponse("Invalid playlist ID or URL", 400);
        const requestedLimit = Number(url.searchParams.get("limit") || "500");
        if (url.searchParams.has("limit") && (!Number.isFinite(requestedLimit) || requestedLimit < 1)) {
          return errorResponse("Invalid 'limit'; expected a positive number", 400);
        }
        const data = await fetchPlaylist(rawList, requestedLimit);
        if (!data) return errorResponse("Playlist not found or unavailable", 404);
        return jsonResponse(data, 200, { "Cache-Control": "public, max-age=120" });
      }

      if (path === "/related") {
        const id = (url.searchParams.get("id") || "").trim();
        if (!id) return errorResponse("Missing parameter 'id'", 400);
        const data = await fetchRelated(id);
        return jsonResponse(data, 200, { "Cache-Control": "public, max-age=180" });
      }

      if (path === "/lyrics") {
        const id = (url.searchParams.get("id") || "").trim();
        if (!id) return errorResponse("Missing parameter 'id'", 400);
        const title = (url.searchParams.get("title") || "").trim() || undefined;
        const artist = (url.searchParams.get("artist") || "").trim() || undefined;
        const data = await fetchLyrics(id, title, artist);
        return jsonResponse(data, 200, { "Cache-Control": "public, max-age=600" });
      }

      if (path === "/thumb") {
        const id = (url.searchParams.get("id") || "").trim();
        const rawUrl = (url.searchParams.get("url") || "").trim();
        const metaOnly = url.searchParams.get("meta") === "1";

        if (!id && !rawUrl) return errorResponse("Missing parameter 'id' or 'url'", 400);

        const accentColor = computeAccentColor(id || rawUrl);
        if (metaOnly) return jsonResponse({ id, accentColor });

        const candidates: string[] = [];
        if (rawUrl) {
          let parsedUrl: URL;
          try {
            parsedUrl = new URL(rawUrl);
          } catch {
            return errorResponse("Invalid 'url' parameter", 400);
          }
          if (
            parsedUrl.hostname.endsWith("ytimg.com") ||
            parsedUrl.hostname.endsWith("googleusercontent.com")
          ) {
            candidates.push(rawUrl);
          } else {
            return errorResponse("Unsupported thumbnail host", 400);
          }
        }
        if (id) {
          candidates.push(
            `https://i.ytimg.com/vi/${id}/maxresdefault.jpg`,
            `https://i.ytimg.com/vi/${id}/hq720.jpg`,
            `https://i.ytimg.com/vi/${id}/sddefault.jpg`,
            `https://i.ytimg.com/vi/${id}/hqdefault.jpg`
          );
        }

        for (const candidate of candidates.slice(0, 4)) {
          try {
            const imgRes = await fetch(candidate, { headers: { "User-Agent": "Mozilla/5.0" } });
            if (!imgRes.ok) continue;
            const contentType = imgRes.headers.get("Content-Type") || "image/jpeg";
            if (!contentType.startsWith("image/")) continue;
            return new Response(imgRes.body, {
              status: 200,
              headers: {
                "Content-Type": contentType,
                "Cache-Control": "public, max-age=86400",
                "X-Accent-Color": accentColor,
                ...CORS_HEADERS,
              },
            });
          } catch {
            // next candidate
          }
        }
        return errorResponse("Thumbnail not found", 404);
      }

      if (path === "/translate") {
        let text = url.searchParams.get("q") || "";
        let tl = url.searchParams.get("tl") || "en";
        if (request.method === "POST") {
          const body = (await request.json().catch(() => null)) as { text?: string; tl?: string } | null;
          if (body?.text) text = String(body.text);
          if (body?.tl) tl = String(body.tl);
        }
        tl = tl.trim().toLowerCase().slice(0, 12);
        if (!text.trim() || !tl) return errorResponse("Missing text or tl", 400);

        const translateChunk = async (chunk: string): Promise<string | null> => {
          const qEnc = encodeURIComponent(chunk);
          const tlEnc = encodeURIComponent(tl);
          // 1. Google Translate gtx
          try {
            const r = await fetch(
              `https://translate.googleapis.com/translate_a/single?client=gtx&sl=auto&tl=${tlEnc}&dt=t&q=${qEnc}`,
              { headers: { "User-Agent": "Mozilla/5.0" }, signal: AbortSignal.timeout(7000) }
            );
            if (r.ok) {
              const d = (await r.json()) as unknown[];
              if (Array.isArray(d) && Array.isArray(d[0])) {
                const s = (d[0] as unknown[][]).map((seg) => (Array.isArray(seg) && seg[0] ? String(seg[0]) : "")).join("");
                if (s) return s;
              }
            }
          } catch {}
          // 2. Google Translate clients5
          try {
            const r = await fetch(
              `https://clients5.google.com/translate_a/t?client=dict-chrome-ex&sl=auto&tl=${tlEnc}&q=${qEnc}`,
              { headers: { "User-Agent": "Mozilla/5.0" }, signal: AbortSignal.timeout(7000) }
            );
            if (r.ok) {
              const d = (await r.json()) as unknown;
              if (Array.isArray(d)) {
                if (typeof d[0] === "string") return d[0];
                if (Array.isArray(d[0])) return (d[0] as unknown[]).map((x) => (Array.isArray(x) ? String(x[0] ?? "") : String(x ?? ""))).join("");
              }
            }
          } catch {}
          // 3. Lingva fallback
          try {
            const r = await fetch(`https://lingva.ml/api/v1/auto/${tlEnc}/${qEnc}`, { signal: AbortSignal.timeout(7000) });
            if (r.ok) {
              const d = (await r.json()) as { translation?: string };
              if (d?.translation) return d.translation;
            }
          } catch {}
          return null;
        };

        const lines = text.split("\n");
        const chunks: string[] = [];
        let cur = "";
        for (const line of lines) {
          if (cur.length + line.length + 1 > 1200 && cur.length > 0) {
            chunks.push(cur);
            cur = line;
          } else {
            cur = cur ? `${cur}\n${line}` : line;
          }
        }
        if (cur) chunks.push(cur);

        const translatedChunks = await Promise.all(chunks.map(translateChunk));
        if (translatedChunks.some((c) => c === null)) {
          return errorResponse("Translation upstream unavailable", 502);
        }
        return jsonResponse({ ok: true, tl, translated: translatedChunks.join("\n") }, 200, {
          "Cache-Control": "public, max-age=86400",
        });
      }

      if (path === "/media") {
        return await handleMedia(url, url.origin, secret, creds);
      }

      if (path === "/stream") {
        return await handleStream(request, url, secret, creds);
      }

      if (path === "/resolve") {
        return await handleResolve(url, creds);
      }

      if (path === "/formats") {
        return await handleFormats(url, creds);
      }

      if (path === "/transcode") {
        return await handleTranscode(request, url, env, ctx);
      }

      return errorResponse(`Route not found: ${path}`, 404);
    } catch (err) {
      if (err instanceof HttpError) return errorResponse(err.message, err.status, err.detail);
      return errorResponse("Internal worker error", 500, err instanceof Error ? err.message : String(err));
    }
  },
  async scheduled(_event: ScheduledEvent, env: Env, ctx: ExecutionContext): Promise<void> {
    const backend = (env.TRANSCODE_URL || env.TRANSCODER_URL || "https://huggingfaceaitest-ytrblx.hf.space").trim();
    if (!backend) return;
    ctx.waitUntil(
      fetch(`${backend.replace(/\/+$/, "")}/health`, {
        signal: AbortSignal.timeout(8000),
      }).catch(() => null)
    );
  },
};
