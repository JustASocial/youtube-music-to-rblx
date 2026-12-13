import {
  fetchHome,
  fetchLyrics,
  fetchRelated,
  fetchSearch,
  resolveMediaFormat,
} from "./innertube";

export interface Env {
  WORKER_VERSION?: string;
  STREAM_SECRET?: string;
}

const CORS_HEADERS: Record<string, string> = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Methods": "GET, OPTIONS",
  "Access-Control-Allow-Headers": "Content-Type, Range",
  "Access-Control-Expose-Headers": "Content-Range, Content-Length, Accept-Ranges, X-Accent-Color",
};

function jsonResponse(data: unknown, status = 200, extraHeaders: Record<string, string> = {}) {
  return new Response(JSON.stringify(data), {
    status,
    headers: {
      "Content-Type": "application/json; charset=utf-8",
      ...CORS_HEADERS,
      ...extraHeaders,
    },
  });
}

function errorResponse(message: string, status = 500, detail?: string) {
  return jsonResponse({ error: message, status, detail }, status);
}

// Deterministic vibrant dark-saturated accent color per video ID
function computeAccentColor(id: string): string {
  let hash = 2166136261;
  for (let i = 0; i < id.length; i++) {
    hash ^= id.charCodeAt(i);
    hash = Math.imul(hash, 16777619);
  }
  const hue = Math.abs(hash) % 360;
  const sat = 55 + (Math.abs(hash >> 8) % 25); // 55-80%
  const light = 28 + (Math.abs(hash >> 16) % 14); // 28-42% (rich dark ambient)
  return hslToHex(hue, sat, light);
}

function hslToHex(h: number, s: number, l: number): string {
  s /= 100;
  l /= 100;
  const k = (n: number) => (n + h / 30) % 12;
  const a = s * Math.min(l, 1 - l);
  const f = (n: number) => l - a * Math.max(-1, Math.min(k(n) - 3, 9 - k(n), 1));
  const toHex = (x: number) =>
    Math.round(x * 255)
      .toString(16)
      .padStart(2, "0");
  return `#${toHex(f(0))}${toHex(f(8))}${toHex(f(4))}`;
}

function toBase64Url(str: string): string {
  const bytes = new TextEncoder().encode(str);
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

async function signPayload(payloadB64: string, secret: string): Promise<string> {
  const key = await crypto.subtle.importKey(
    "raw",
    new TextEncoder().encode(secret),
    { name: "HMAC", hash: "SHA-256" },
    false,
    ["sign"]
  );
  const sig = await crypto.subtle.sign("HMAC", key, new TextEncoder().encode(payloadB64));
  let bin = "";
  for (const b of new Uint8Array(sig)) bin += String.fromCharCode(b);
  return btoa(bin).replace(/\+/g, "-").replace(/\//g, "_").replace(/=+$/, "");
}

async function createStreamToken(
  data: { url: string; mimeType: string; exp: number },
  secret: string
): Promise<string> {
  const payloadB64 = toBase64Url(JSON.stringify(data));
  const sig = await signPayload(payloadB64, secret);
  return `${payloadB64}.${sig}`;
}

async function verifyStreamToken(
  token: string,
  secret: string
): Promise<{ url: string; mimeType: string; exp: number } | null> {
  const parts = token.split(".");
  if (parts.length !== 2) return null;
  const [payloadB64, sig] = parts;
  const expected = await signPayload(payloadB64, secret);
  if (sig !== expected) return null;
  try {
    const parsed = JSON.parse(fromBase64Url(payloadB64));
    if (!parsed?.url || !parsed?.exp || Date.now() > parsed.exp) return null;
    return parsed;
  } catch {
    return null;
  }
}

export default {
  async fetch(request: Request, env: Env): Promise<Response> {
    if (request.method === "OPTIONS") {
      return new Response(null, { status: 204, headers: CORS_HEADERS });
    }
    if (request.method !== "GET" && request.method !== "HEAD") {
      return errorResponse("Method not allowed", 405);
    }

    const url = new URL(request.url);
    const path = url.pathname.replace(/\/+$/, "") || "/";
    const secret = env.STREAM_SECRET || "ytm-rblx-default-signing-key-2026";

    try {
      if (path === "/" || path === "/health") {
        return jsonResponse({
          ok: true,
          service: "youtube-music-to-rblx",
          version: env.WORKER_VERSION || "1.0.0",
          timestamp: new Date().toISOString(),
        });
      }

      if (path === "/home") {
        const browseId = url.searchParams.get("browseId") || "FEmusic_home";
        const params = url.searchParams.get("params") || undefined;
        let data = await fetchHome(browseId, params);
        if (data.sections.length === 0 && browseId === "FEmusic_home") {
          data = await fetchHome("FEmusic_explore");
        }
        return jsonResponse(data, 200, {
          "Cache-Control": "public, max-age=120",
        });
      }

      if (path === "/search") {
        const q = (url.searchParams.get("q") || "").trim();
        if (!q) return errorResponse("Missing query parameter 'q'", 400);
        const typeParam = url.searchParams.get("type");
        const type =
          typeParam === "songs" || typeParam === "videos" ? typeParam : "all";
        const data = await fetchSearch(q, type);
        return jsonResponse(data, 200, {
          "Cache-Control": "public, max-age=60",
        });
      }

      if (path === "/related") {
        const id = (url.searchParams.get("id") || "").trim();
        if (!id) return errorResponse("Missing parameter 'id'", 400);
        const data = await fetchRelated(id);
        return jsonResponse(data, 200, {
          "Cache-Control": "public, max-age=180",
        });
      }

      if (path === "/lyrics") {
        const id = (url.searchParams.get("id") || "").trim();
        if (!id) return errorResponse("Missing parameter 'id'", 400);
        const data = await fetchLyrics(id);
        return jsonResponse(data, 200, {
          "Cache-Control": "public, max-age=600",
        });
      }

      if (path === "/thumb") {
        const id = (url.searchParams.get("id") || "").trim();
        const rawUrl = (url.searchParams.get("url") || "").trim();
        const metaOnly = url.searchParams.get("meta") === "1";

        if (!id && !rawUrl) {
          return errorResponse("Missing parameter 'id' or 'url'", 400);
        }

        const accentColor = computeAccentColor(id || rawUrl);
        if (metaOnly) {
          return jsonResponse({ id, accentColor });
        }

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
            `https://i.ytimg.com/vi/${id}/sddefault.jpg`,
            `https://i.ytimg.com/vi/${id}/hqdefault.jpg`,
            `https://i.ytimg.com/vi/${id}/mqdefault.jpg`
          );
        }

        for (const candidate of candidates) {
          const imgRes = await fetch(candidate, {
            headers: { "User-Agent": "Mozilla/5.0" },
          });
          if (imgRes.ok) {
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
          }
        }
        return errorResponse("Thumbnail not found", 404);
      }

      if (path === "/media") {
        const id = (url.searchParams.get("id") || "").trim();
        if (!id) return errorResponse("Missing parameter 'id'", 400);
        const mode = url.searchParams.get("mode") === "video" ? "video" : "audio";

        const { format: resolved, errors } = await resolveMediaFormat(id, mode);
        if (!resolved) {
          return errorResponse(
            "No playable stream found for video ID",
            404,
            errors.join(" | ")
          );
        }

        const token = await createStreamToken(
          {
            url: resolved.url,
            mimeType: resolved.mimeType,
            exp: Date.now() + 1000 * 60 * 60 * 3, // 3 hours
          },
          secret
        );

        const streamUrl = `${url.origin}/stream?token=${encodeURIComponent(token)}`;
        return jsonResponse({
          id,
          mode,
          itag: resolved.itag,
          ext: resolved.ext,
          mimeType: resolved.mimeType,
          bitrate: resolved.bitrate,
          durationMs: resolved.durationMs,
          hasAudio: resolved.hasAudio,
          hasVideo: resolved.hasVideo,
          client: resolved.client,
          accentColor: computeAccentColor(id),
          streamUrl,
        });
      }

      if (path === "/stream") {
        const token = (url.searchParams.get("token") || "").trim();
        if (!token) return errorResponse("Missing 'token' parameter", 400);

        const payload = await verifyStreamToken(token, secret);
        if (!payload) return errorResponse("Invalid or expired stream token", 403);

        const upstreamHeaders: Record<string, string> = {
          "User-Agent":
            "com.google.ios.youtube/20.10.4 (iPhone16,2; U; CPU iOS 18_3_1 like Mac OS X;)",
        };
        const range = request.headers.get("Range");
        if (range) upstreamHeaders["Range"] = range;

        const upstream = await fetch(payload.url, { headers: upstreamHeaders });
        if (!upstream.ok && upstream.status !== 206) {
          return errorResponse("Upstream stream error", upstream.status);
        }

        const respHeaders = new Headers(CORS_HEADERS);
        respHeaders.set(
          "Content-Type",
          upstream.headers.get("Content-Type") || payload.mimeType
        );
        respHeaders.set("Accept-Ranges", "bytes");
        const contentLength = upstream.headers.get("Content-Length");
        if (contentLength) respHeaders.set("Content-Length", contentLength);
        const contentRange = upstream.headers.get("Content-Range");
        if (contentRange) respHeaders.set("Content-Range", contentRange);
        respHeaders.set("Cache-Control", "no-store");

        return new Response(upstream.body, {
          status: upstream.status,
          headers: respHeaders,
        });
      }

      return errorResponse(`Route not found: ${path}`, 404);
    } catch (err: any) {
      return errorResponse("Internal worker error", 500, err?.message || String(err));
    }
  },
};
