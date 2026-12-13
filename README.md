# YouTube Music for Roblox (`youtube-music-to-rblx`)

A pixel-accurate YouTube Music client for Roblox built with a custom **Cloudflare Worker** backend (YouTube Music InnerTube `WEB_REMIX` + `Range` media proxy) and a modular **Luau UI** bundled into a single `dist/loader.lua`.

## Quick Start (Roblox)

```lua
loadstring(game:HttpGet("https://raw.githubusercontent.com/JustASocial/youtube-music-to-rblx/main/dist/loader.lua"))()
```

Press **`RightShift`** to toggle the window at any time.

## Features

- **Authentic YouTube Music Design System**: `#030303` / `#212121` palette, `BuilderSans` typography, `UICorner` / `UIStroke` surfaces, and dynamic **ambient `UIGradient`** matched to each track's artwork.
- **Cached Vector PNG Icons**: Crisp white icons cached locally in `YouTubeMusicRBLX/Cache/icons/` via `writefile` + `getcustomasset` (with automatic text fallback).
- **TopBar & Collapsible Sidebar (`240px <-> 72px`)**: Smooth `TweenService` collapse, pill search bar with instant clear, `Home`, `Explore`, `Library`, `Liked Music`, and custom local playlists.
- **Home, Explore & Search**: Mood/genre chips, skeleton loaders, horizontal carousels with `< >` buttons, `Quick picks` grid, `All | Songs | Videos` search filters, `Top result` hero card, and animated 3-bar equalizer on the active track.
- **Watch / Now Playing Screen**: Slide-up panel with **`Song | Video` pill toggle** (syncs `TimePosition` between `Sound` and `VideoFrame`) and **`UP NEXT | LYRICS | RELATED`** tabs.
- **Bottom Player Bar (72px)**: Top-edge interactive red progress bar (`2px` -> `4px` on hover with scrub knob & time tooltip), volume slider + Mute, Repeat (`Off / All / One`), Shuffle, local download to `YouTubeMusicRBLX/Musics/`, and persistent state in `YouTubeMusicRBLX/Data.json`.

## Project Structure

- `worker/` — Self-hosted Cloudflare Worker (`src/index.ts`, `src/innertube.ts`, `wrangler.toml`)
- `roblox/` — Modular Luau client (`core/`, `ui/theme.lua`, `ui/icons.lua`, `ui/components.lua`, `ui/views/`, `main.lua`)
- `scripts/build-loader.mjs` — Bundles `roblox/` into `dist/loader.lua`
- `docs/ytm-design-spec.json` — Measured YouTube Music design tokens

## Self-Hosting the Cloudflare Worker

```bash
cd worker
npm install
npx wrangler login
npx wrangler deploy
```

Then rebuild `dist/loader.lua` with your Worker URL:

```bash
WORKER_URL="https://your-worker.your-subdomain.workers.dev" node scripts/build-loader.mjs
```
