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
- Updated README. The later Real reload returned `applied`; the follow-up Output error query was empty.

## 2026-12-14 live playback and layout follow-up
- Added a floating active-download list that stays hidden while idle, shows per-track transfer/conversion progress, and removes completed rows. While the selected song is loading, playback and seeking are disabled until audio mounts.
- Corrected cache reporting so audio and video are grouped by their media directories and extensions, artwork is separate from icons/system cache, and each category has its own legend color.
- Bound Settings accent controls to the live theme, carried the accent through player progress/volume and active actions, and brightened muted icons. Replaced the two pulsing visualizer rings with 56 smoothed loudness-reactive bars.
- Measured the live Roblox `MainWindow` at 1200 × 785 px and made that the default. Added GUI-inset-aware centering; Real confirmed the local loader window is centered and both resize handles exist.
- Rebuilt and live-reloaded local `dist/loader.lua`. The loader returned `applied`; the Roblox Output error query was empty and the idle download panel was hidden.
- Probed Roblox `VideoFrame` with Creator Hub's 10-second sample asset: loaded, reported a 10-second duration, started, and advanced its playhead. This did not test a local `getcustomasset` video or YouTube extraction. No Video beta UI was added because the current Worker only serves audio and YouTube media is not a Roblox-hosted video asset.
- Settings clicks could not be exercised through Real because native input reported that the Roblox window was not focused. Worker source did not change in this follow-up, so no additional Worker deployment was needed.
- Follow-up polish: rounded the expanded Now Playing background layer and raised the PlayerBar seek hit-area above that overlay. Real verified a zero-gap overlay/player boundary, seek hit-area ZIndex 60, and a visible rounded-corner instance.

## 2026-12-14 minimize controls and queue prefetch
- Added minimize and Close controls to the expanded Now Playing header. Minimize now contracts and travels to the Notch with a short Quint easing; the Notch restores the saved window. Close hides the main window and Notch, and the window hotkey reopens it.
- Fixed Notch placement for Roblox's GUI inset. Real callback-driven live check confirmed minimize hid the 1200 × 785 window, showed the Notch at absolute Y=0, and restored the centered window.
- Added silent local prefetch for up to the next three unique queued tracks. It shares the active transfer budget: no prefetch while the chosen track is loading, one transfer while playing, two while idle. Prefetch rows use the existing active-download list and cache limit.
- Per the user's latest direction, did not implement or expose a Video beta switch.
- Rebuilt and live-reloaded local `dist/loader.lua`; Real returned `applied`, and the Roblox Output error query was empty.
- Notch correction follow-up: restored the top-edge GUI inset offset so the compact pill is flush with the visible Roblox viewport, widened its idle/play states to 220/292 px, and prevented accidental hover expansion while the main window is contracting. Real confirmed top-aligned compact state and successful restore.
- Verified why the one-argument `game:HttpGet(raw-main-url)` appeared old: this Roblox client returned a cached 306,943-byte response without Imports. Adding `?v=c5479b4` returned the current 475,035-byte bundle. Executed that cache-busted bundle in Roblox; Imports and the 220px Notch were present and Output had no errors. README quick start now includes the cache-busting query.
- Matched the confirmed ~50px compact Notch top spacing and changed the documented loader URL to use a fresh query key, avoiding Roblox's cached bare-URL response.
- Published the user-confirmed Notch alignment: top-edge position is fixed at Y=0, with a fresh loader URL cache key.

## 2026-12-14 seamless playlist prefetch
- Playback now joins an existing prefetch/manual download for the same track instead of starting a duplicate request. Once a song is playing, prefetch fills two parallel upcoming slots and advances through the next three queued tracks; when idle, it fills all three slots.
- Rebuilt dist/loader.lua and updated the README loader cache key so Roblox can fetch this bundle instead of a cached older response.

## 2026-12-14 prefetch reliability
- Removed the loading-state gate that stopped background preparation and added a 1.5-second check to the existing active playback scheduler, so missed queue/state events are recovered while a song plays.
- Kept a reserved request for the current song during foreground loading; while playing, prefetch can fill the next three queue slots. Failed tracks retry with bounded backoff instead of spinning.
- MCP test: ran the local rebuilt loader in Roblox with no startup errors. While playlist track 9 was playing, uncached track 12 appeared in Musics automatically within 18 seconds; playback remained active and the Roblox error console was empty.

## 2026-12-14 cache manager refresh
- Added a cache-change event after successful saves, deletes, and cache clears. Cache Manager refreshes when visible while preserving scroll position, and Settings refreshes again when opened after background downloads.
- Stored cachedAt metadata and used it for Recent sorting so prefetched files appear among the visible newest entries, including legacy entries without a play timestamp.
- MCP: rebuilt and ran local dist/loader.lua in Roblox with no startup errors. Confirmed the cache manager rendered the prefetched track Tous les Mêmes and reported 35 tracks. Updated loader URL cache key.
