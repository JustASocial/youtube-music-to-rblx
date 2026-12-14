# Youtube Music Absolute — By Marvellous*

A full-featured, pixel-accurate **YouTube Music** client for Roblox with real MP3 audio playback, synchronized & translated lyrics, radial audio visualizer, local + global telemetry recommendations, and an edge-dockable mini-player.

## Loadstring

```lua
loadstring(game:HttpGet("https://raw.githubusercontent.com/JustASocial/youtube-music-to-rblx/main/dist/loader.lua"))()
```

---

## Features

- **Real Audio Playback & Smart Buffering**
  - Streams real YouTube Music audio via a secured Cloudflare Worker + transcoding pipeline with automatic `IOS` / `VISIONOS` / `ANDROID_VR` residential resolution.
  - Non-blocking loading with per-row blur, rotating circular spinner, percentage progress (`Queued` → `Downloading X%` → `Loading...`), and a strict wait-until-ready playback queue.
- **Authentic YouTube Music UI**
  - Clean `#030303` / `#212121` dark theme with adaptive ambient `UIGradient` matched to each track's cover art.
  - Collapsible Sidebar (`240px ↔ 72px`), TopBar with live Search History, horizontal mouse-wheel scrolling, and Shimmer skeleton loaders.
  - **2-Column Liked Music & Playlists**: Full playlist CRUD (`Create`, `Rename`, `Delete`, `Add/Remove tracks`), 2×2 cover collages, filter tags, and `Sort` options.
- **Now Playing, Radial Visualizer & Bilingual Lyrics**
  - **36-Bar Radial Audio Visualizer**: Reacts in real time to `Sound.PlaybackLoudness` with dual pulsing aura rings around the track artwork.
  - **Synced LRC Lyrics + Auto-Translate (133 Languages)**: Highlights and auto-scrolls the active lyric line; includes a searchable 2-column language picker with country flags and displays translations directly underneath each original line.
- **Smart Recommendations & Global Telemetry**
  - **Local + Community Telemetry**: Tracks plays, completions, likes, and skips to power `Listen again`, `Quick picks`, `Community Favorites (Global)`, and infinite `Show more` discovery.
  - **Explore**: Global Top Charts, Moods & Genres, Electronic & Phonk, and Indie & Chill with cross-section deduplication.
- **4-Edge Dockable Mini-Player (Notch)**
  - Smoothly docks to **Top**, **Bottom**, **Left**, or **Right** screen edges with hover-expand animation, interactive seekbar, volume slider with percentage, and a **`NEXT`** preview card showing the upcoming track's cover & artist.
- **Settings, FPS Mode & Cache Manager**
  - **Visual Customizer**: Theme presets, accent color picker, corner radii, UI scale, font family, density, animation speed, and custom hide/show keybind (`RightShift` default).
  - **FPS Mode**: Smart `RenderStepped` cursor unlocker (`Num9` default) so first-person/FPS games never trap your mouse while the player is open.
  - **Cache Manager**: Live storage usage bar, configurable cache limits (`50 MB`–`10 GB`, `Unlimited`, or custom MB) with automatic LRU cleanup, and per-track cache deletion.
