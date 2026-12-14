# youtube-music-to-rblx — Progress Log

## v6.0 — Synced Overhaul, Real-MCP Verified Live Audio & Complete GUI Rework
- **Git & Sync:**
  - Pulled latest `origin/main` (`2dd5944`) and cleaned stale nested directory.
- **Worker (`worker/src/innertube.ts`, `worker/src/index.ts`):**
  - Added synced LRC lyrics extraction (`timedLyricsModel` + `lrclib.net` fallback with `?title=&artist=`) to `/lyrics`, deployed via `npx wrangler deploy`.
- **Core Audio, Caching & Telemetry (`roblox/core/player.lua`, `roblox/core/storage.lua`):**
  - Added live download progress events (`Queued` -> `Downloading X%` -> `Preparing...` -> `Ready`) on track rows and `PlayerBar`.
  - Fixed silent/blocking playback on uncached tracks: keeps current track (or starts most recent cached track) playing while downloading the new track in background, switching smoothly once ready.
  - Added auto-next similar tracks (`ensureUpNextForSingleTrack` via `/related`), local user telemetry (`plays`, `artists`, `skips`, `completions`), and LRU `Cache Control` (`getCacheStats`, `deleteCachedTrack`, `clearCache`, `enforceCacheLimit` with 10 GB default / Unlimited / custom MB).
- **UI/UX Overhaul (`roblox/ui/`):**
  - **Context Menu (`modals.lua`)**: Smart clamping inside `MainWindow` above `PlayerBar`, flipping left/up near edges, supporting both `⋮` and right-click (`MouseButton2Click`).
  - **Home (`home.lua`)**: Removed repetitive `Song mixes`, `New music videos`, and top mood chips; added telemetry-driven `Listen again`, `Quick picks`, `Show more` button + optional `autoLoadHome` scroll loading, and horizontal mouse-wheel scrolling.
  - **Now Playing & Visualize (`now_playing.lua`)**: Replaced `Video` with real-time `Visualize` mode (`Sound.PlaybackLoudness` reactive bars + ring), synced LRC lyrics with active line highlight & auto-scroll, Google Translate API (`translate.googleapis.com`) with caching, and fixed repeated open/close state.
  - **Liked Music & Playlists (`explore_library.lua`)**: 2-column YouTube Music reference layout (gradient + solid `thumb_up_filled` cover, user meta, 3 circular Shuffle/Play/More buttons, horizontal tag chips, Sort, inline Like/Dislike/More).
  - **Notch & Settings (`notch.lua`, `settings.lua`, `main.lua`)**: Added working volume slider + `Next: Title — Artist` to expanded notch, `Top | Bottom | Left | Right` edge positioning, `FPS Mode` smart cursor unlocker (`Num9` / `KeypadNine` default), and `Cache Control` manager.
- **Live `real` MCP Verification:**
  - Executed `dist/loader.lua` on client `21764`: `0` startup/console errors, `94/94` icons loaded (`emptyIcons: 0`), all views verified, `YTM_Audio` (`GJvGf_ifiKw.mp3`) `TimeLength = 263.08s`, `IsPlaying = true`, `TimePosition` advancing (`10.347 -> 11.861`).

## 2026-12-14 implementation update
- Added playlist fetching/search support to the Worker and deployed the Worker.
- Added Roblox Imports and online playlist actions across Search, Home, and Explore.
- Improved Cache Manager, two-corner window resizing, responsive layouts, settings synchronization, loading transitions, and centralized UI scheduling/cleanup.
- Regenerated embedded icon data and rebuilt `dist/loader.lua` once.
- Removed the cached MP3 from the Git index; `.gitignore` covers the local journal and transcode cache.
- Updated README. The final Real local-loader reload was issued once; its returned transcript was truncated, so the live UI and Output status could not be independently confirmed from the available result.
