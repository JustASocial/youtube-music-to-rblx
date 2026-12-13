<div align="center">

# YouTube Music for Roblox

**Native YouTube Music desktop client inside Roblox** — dark-mode UI, dynamic Plasticine top-edge Notch player, full playlist & queue management, offline MP3 caching, synchronized lyrics, and live visual theme customization.

[![Roblox Luau](https://img.shields.io/badge/Roblox-Luau-00A2FF?style=for-the-badge&logo=roblox&logoColor=white)](dist/loader.lua)
[![Cloudflare Worker](https://img.shields.io/badge/Cloudflare-Worker-F38020?style=for-the-badge&logo=cloudflare&logoColor=white)](https://youtube-music-to-rblx.jpjgho.workers.dev/health)
[![Render FFmpeg](https://img.shields.io/badge/Render-FFmpeg_%2B_yt--dlp-46E3B7?style=for-the-badge&logo=render&logoColor=black)](tools/transcode/server.mjs)
[![License: MIT](https://img.shields.io/badge/License-MIT-gray?style=for-the-badge)](LICENSE)

</div>

---

## Quick Start

Paste this single line into your Roblox executor (in any game) to load the full client:

```lua
loadstring(game:HttpGet("https://raw.githubusercontent.com/JustASocial/youtube-music-to-rblx/main/dist/loader.lua"))()
```

> [!TIP]
> On the very first track after a period of inactivity, the free-tier Render audio transcoder takes ~30–50 seconds to cold-start. You will see a **"Waking audio server..."** toast while it automatically retries and caches the MP3 at the edge.

---

## Architecture

```mermaid
flowchart LR
    RBLX["Roblox Client\n(dist/loader.lua)"] -->|"/home /search /lyrics /related"| CF["Cloudflare Worker\n(InnerTube + Cache API)"]
    RBLX -->|"/transcode?id=..."| CF
    CF -->|"Proxy + Cache Hit/Miss"| RN["Render Transcoder\n(Node + FFmpeg + yt-dlp)"]
    RN -->|"Direct / yt-dlp / Worker Fallback"| YT["YouTube Audio"]
    RN -->|"128 kbps MP3"| CF
    CF -->|"Cached MP3 Bytes"| RBLX
    RBLX -->|"getcustomasset"| SND["Roblox Sound Engine"]
```

---

## Key Features

- **1:1 YouTube Music UI** — Collapsible left sidebar (`240px <-> 72px`), TopBar with searchable history dropdown, Home Quick Picks + Carousels, Explore (**New releases**, **Charts**, **Moods & genres** colored tiles), Search (`All | Songs | Videos | Albums | Playlists`) with Hero Top Result card.
- **Plasticine Top-Edge Notch Mini-Player** — Smoothly fuses to the top bezel (`y = 0`), displays track progress & live equalizer bars at rest, and elastically stretches on hover to reveal cover art, transport controls, Like button, seekbar, timer, and one-click restore.
- **Playlists, Queue & Offline Cache** — Create, rename, and delete playlists with auto 2×2 artwork collages; `Play next`, `Add to queue`, interactive `UP NEXT` queue management; local `.mp3` storage in `YouTubeMusicRBLX/Musics/`.
- **Visual Settings Panel** — Built-in customizer (`YouTube Music Dark`, `AMOLED Pure Black`, `Midnight Slate`, `Crimson Velvet`, `Custom`), accent swatches & HEX picker, adaptive cover ambient gradients, corner/card radii, glass transparency, UI scale (`80%–120%`), font selector, list density, animation speed, Notch modes, and custom hide/show keybind.

---

## Controls & Keybinds

| Action | Control |
| :--- | :--- |
| Toggle Window (Hide / Minimize to Notch) | `RightShift` *(customizable in Settings)* |
| Seek Track | Drag / Click progress bar in PlayerBar or Expanded Notch |
| Adjust Volume | Click / Drag volume bar or **Mouse Wheel** over volume slider |
| Track Actions | Right-click any track row/card or click `⋮` |
| Expand Watch View | Click track title / cover in PlayerBar or `^` button |

---

<details>
<summary><strong>Project Structure & Self-Hosting</strong></summary>

```text
youtube-music-to-rblx/
├── dist/loader.lua              # Single-file bundled Luau client
├── roblox/
│   ├── main.lua                 # Window shell, drag/resize, routing, hotkeys
│   ├── core/                    # Config, HTTP bridge, Storage, Player & queue engine
│   └── ui/                      # Theme presets, Components, Modals, Views & Notch
├── worker/                      # Cloudflare Worker (InnerTube API + MP3 edge cache)
├── tools/transcode/             # Docker service (Node 20 + FFmpeg + yt-dlp)
└── scripts/                     # Icon generator & Luau module bundler
```

### Build Client Locally
```bash
node scripts/generate-assets.mjs
node scripts/generate-icon-data.mjs
node scripts/build-loader.mjs
```

### Deploy Backend
- **Cloudflare Worker:** `cd worker && npx wrangler deploy`
- **Render Transcoder:** Connects automatically to `tools/transcode/Dockerfile` (`srv-dcfadmavcj2c73citl7g` / `render.yaml`).

</details>

> [!IMPORTANT]
> **First-Time Audio Playback:** Cached tracks inside Cloudflare's edge and local `YouTubeMusicRBLX/Musics/` start instantaneously. Newly requested tracks are transcoded on demand from YouTube to 128 kbps MP3 (the audio codec natively supported by Roblox `Sound`).
