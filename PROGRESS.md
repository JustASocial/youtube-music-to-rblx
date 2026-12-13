# Progress Tracker (`youtube-music-to-rblx` v2 Overhaul)

## Completed
- [x] **1. Worker Fixes (`worker/src/innertube.ts`, `worker/src/index.ts`)**:
  - [x] Fixed `/search?q=iris+out&type=all` returning empty `Songs` / `Videos`: unwrapped `itemSectionRenderer` and added parallel `Songs` (15) + `Videos` (10) shelf resolution -> verified `43` items (`Top result` + `Songs` + `Videos`).
  - [x] Fixed `/home` returning `Song mixes`, `Trending`, `New music videos` and upgraded GoogleUserContent thumbnails to `w544-h544-l90-rj`.
  - [x] Added detailed `playabilityStatus` error reporting on `/media` + client-side `IOS` InnerTube fallback in `roblox/core/player.lua` when Cloudflare datacenter IPs hit YouTube `LOGIN_REQUIRED`.
  - [x] Deployed Worker via `npx wrangler deploy` (`https://youtube-music-to-rblx.jpjgho.workers.dev`).
- [x] **2. High-Res Icons, Official Logo & Notch PNG (`assets/icons/*.png`, `roblox/ui/icons.lua`)**:
  - [x] Rendered 29 crisp `128x128` white PNGs from Google Material Symbols Rounded (`home`, `explore`, `library_music`, `menu`, `search`, `close`, `play_arrow`, `pause`, `skip_previous`, `skip_next`, `thumb_up`, `thumb_down`, `more_vert`, `volume_up`, `volume_off`, `repeat`, `repeat_one`, `shuffle`, `download`, `download_done`, `keyboard_arrow_down`, `keyboard_arrow_up`, `music_note`, `smart_display`, `add`, `push_pin`, `chevron_left`, `chevron_right`, `remove`) — removed all letter fallbacks (`L`, etc.).
  - [x] Rendered official `128x128` YouTube Music logo (`ytm_logo.png`).
  - [x] Rendered smooth `512x112` top-edge MacBook-style notch (`notch.png`) with curved shoulders and `1px` border.
- [x] **3. Roblox Luau UI/UX Overhaul (`roblox/`)**:
  - [x] Switched typography to `Montserrat` (`FontFace` Regular/Medium/SemiBold/Bold, no `TextScaled`, `TextTruncate.AtEnd`).
  - [x] Material You `Quint.Out` / `Cubic.Out` / `Back.Out` animations + Shimmer diagonal `UIGradient` skeletons + smooth `2px -> 5px` progress bar hover.
  - [x] Top-edge attached `Notch` minimize/restore with hover peek (`+5px`), equalizer, track title, and spring expand.
- [x] **4. Bundle & Push**:
  - [x] Rebuilt `dist/loader.lua` and pushed to `JustASocial/youtube-music-to-rblx`.

## Note on `real-mcp`
- `real-mcp` tools were not attached to this agent session's MCP tool list, so Roblox Studio live-execution (`real-mcp`) could not be invoked directly from here; all Worker endpoints and asset generation were verified via CLI (`Invoke-RestMethod` / `node`).

## v3 - Cloud audio pipeline (Render transcoder) + GUI polish

### Why
- Roblox `Sound` decodes **MP3 / OGG-Vorbis / WAV only**. Measured in-engine with Real:
  MP3 + OGG play (`TimeLength` 8.0-8.07s), while AAC/m4a, ADTS AAC, Opus/webm, FLAC and
  `VideoFrame` (mp4 + webm, local files) all stay at `TimeLength == 0`.
- Therefore server-side MP3 transcode is mandatory, and it now runs on a free Render
  Docker web service instead of the user's PC.

### Done
- [x] `tools/transcode/server.mjs`: `PORT || 8788`, `HOST || 0.0.0.0`, `/health` 200,
      `/tmp/cache` with `CACHE_MAX_MB` pruning after every transcode, optional `TRANSCODE_KEY`,
      own InnerTube resolver (IOS -> ANDROID_VR -> WEB_EMBEDDED_PLAYER).
- [x] `tools/transcode/Dockerfile` (`node:20-slim` + `ffmpeg`) and `.dockerignore`.
- [x] `render.yaml` blueprint: free docker web service, `rootDir: tools/transcode`,
      `healthCheckPath: /health`.
- [x] `worker/src/index.ts`: `/transcode` proxy to `env.TRANSCODER_URL` with 3 retries,
      20s per-attempt timeout, `X-Waking` + `Retry-After` on cold start, Cloudflare Cache API
      for whole-file MP3s, `TRANSCODE_KEY` passthrough.
- [x] `roblox/core/player.lua`: single cloud path (Worker `/transcode`), 6 retries with a
      "Waking audio server..." toast, MP3 magic-byte gate before mounting, stale-cache rejection.
- [x] `roblox/core/config.lua`: `TRANSCODE_URL = ""` (dev-only escape hatch, off by default).
- [x] Icons embedded as base64 (`roblox/ui/icon_data.lua`, 31 icons) - no raw.githubusercontent
      dependency, size-verified write to disk.
- [x] Notch pinned to `y = 0` via `GuiService:GetGuiInset()` compensation.
- [x] `Quick picks` grid, `Play all` pill, carousel chevrons, 16:9 video cards, 96px bottom padding.
- [x] Render service created: `ytm-transcoder` -> `https://ytm-transcoder.onrender.com`.

### Next
- [ ] `wrangler secret put TRANSCODER_URL` -> `https://ytm-transcoder.onrender.com`.
- [ ] `npx wrangler deploy` + rebuild `dist/loader.lua`.
- [ ] Verify in Roblox with the local server stopped.

### v3.1 - residential resolve -> Render transcode
- Render/Cloudflare egress is refused by YouTube (`LOGIN_REQUIRED` for IOS, ANDROID_VR, WEB_EMBEDDED).
- Fix: the Roblox client resolves the signed `googlevideo` audio URL on the user's residential IP
  (`player.lua: resolveAudioSource`) and passes it as `&src=` through the Worker to the transcoder.
- Worker validates `src` host (`*.googlevideo.com`, https only) and forwards it; the transcoder
  prefers `src` over its own resolver and still caches the MP3 by video id.
- Verified locally: IOS resolve OK -> `/audio?src=...` -> 305,153-byte MP3 (`ID3`).
