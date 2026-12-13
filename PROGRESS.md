# youtube-music-to-rblx — Progress Log

## v4.0 — Full YouTube Music Client, Reliable Audio Pipeline & Visual Customizer
- **Backend Hybrid (`tools/transcode` + `worker/`):**
  - Added standalone `yt-dlp` binary alongside `ffmpeg` in `tools/transcode/Dockerfile` for resilient datacenter extraction.
  - Upgraded `tools/transcode/server.mjs` with a 4-tier audio acquisition chain: `&src=` hint -> Render InnerTube (`IOS`/`ANDROID_VR`/`WEB_EMBEDDED_PLAYER`) -> `yt-dlp` -> Worker `/media`+`/stream` fallback. Added `HEAD` range support, `ytdlp` status on `/health`, and clean temp-file cleanup.
  - Updated `worker/src/index.ts` to honor `TRANSCODE_URL || TRANSCODER_URL`, extend transcoder timeout for cold/first-hit transcodes, and preserve `X-Waking`/`Retry-After` cold-start handling.
  - Upgraded `worker/src/innertube.ts` to parse YouTube Music **Moods & genres** (`musicNavigationButtonRenderer`) tiles with accent stripe colors on `/home?browseId=FEmusic_explore`.
- **Roblox Core (`roblox/core/`):**
  - Fixed fatal syntax typo (`const IOS_UA` -> `local IOS_UA`) in `player.lua`.
  - Expanded cold-start retry loop (~50s total honoring `Retry-After`) + added `ANDROID_VR` client fallback in `resolveAudioSource`.
  - Throttled `Heartbeat` time emissions to ~10 Hz while keeping responsive seek/display, deduplicated recent history, and indexed offline MP3 downloads (`downloadsMeta`).
  - Added Queue (`playNext`, `addToQueue`, `removeFromQueue`, `jumpToQueue`, `clearQueue`), full Playlist CRUD (`createPlaylist`, `renamePlaylist`, `deletePlaylist`, `addTrackToPlaylist`, `removeTrackFromPlaylist`), Search History persistence, and `uiSettings` persistence in `storage.lua`.
- **Icons, UI Polish, Notch & Settings (`roblox/ui/`):**
  - Added new Material Symbols (`settings`, `queue_music`, `playlist_add`, `playlist_play`, `edit`, `delete`, `history`, `content_copy`, `lyrics`) and bumped local icon cache to `_v3.png` with strict validation so `library`, `skip_prev`, and `expand/collapse` always render reliably.
  - Fixed window top/bottom corner rounding seamlessly without `CanvasGroup` overhead; added `96px` bottom scroll padding across views so content never hides behind `BottomPlayerBar`.
  - Added `ui/modals.lua` (Context Menu, New/Edit Playlist modal, Save-to-Playlist picker), Search History dropdown in `TopBar`, dynamic track counter + Settings link in `Sidebar`, interactive Queue & copyable Lyrics in `NowPlaying`, loading spinner & wheel volume in `PlayerBar`, Moods & Genres sub-views + 2×2 Collage Playlists in `ExploreLibrary`, **Plasticine Top-Edge Notch Mini-Player** (`ui/views/notch.lua`), and **Visual Settings Panel** (`ui/views/settings.lua`).
  - Built and Luau syntax-checked `dist/loader.lua` (18 modules + `main.lua`).

---

## v3.1 — Cloud audio hotfix (2026-04-20)
- `worker/src/index.ts`: Added `TRANSCODE_URL` fallback, cold-start retries + `X-Waking: 1`.
- `tools/transcode/server.mjs`: Container `/tmp/cache` support and `/audio` MP3 transcoding.
- `roblox/ui/icon_data.lua`: Embedded Material Symbols PNGs as base64.
