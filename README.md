# YouTube Music in Roblox

A small desktop style music player for Roblox with search, a personal library, playlist imports, and a local audio cache. The interface talks to a Cloudflare Worker; the Worker reads public YouTube Music catalog data through InnerTube and streams media through the project’s existing media pipeline.

[![GitHub branch](https://img.shields.io/github/v/release/JustASocial/youtube-music-to-rblx?display_name=tag&label=release)](https://github.com/JustASocial/youtube-music-to-rblx/releases)
[![Stars](https://img.shields.io/github/stars/JustASocial/youtube-music-to-rblx?style=flat)](https://github.com/JustASocial/youtube-music-to-rblx/stargazers)
[![Issues](https://img.shields.io/github/issues/JustASocial/youtube-music-to-rblx)](https://github.com/JustASocial/youtube-music-to-rblx/issues)
[![Worker](https://img.shields.io/badge/API-Cloudflare%20Worker-orange)](worker/)

> [!TIP]
> **Quick start:** run the current loader in an executor that supports the project’s filesystem and HTTP APIs:
>
> ```lua
> loadstring(game:HttpGet("https://raw.githubusercontent.com/JustASocial/youtube-music-to-rblx/main/dist/loader.lua?v=cache-manager-prefetch-v1"))()
> ```
>
> The version query avoids stale URL caching in some Roblox executors. Update its value when you need to force a fresh download.

> [!NOTE]
> The player stores playlists, settings, and cached audio in the executor’s local files. The music catalog and playback endpoints come from the Worker configured in `roblox/core/config.lua`.

> [!IMPORTANT]
> Keep API credentials in your local environment or Cloudflare secret store. Never put tokens in `wrangler.toml`, source files, screenshots, or commits.

## What you can do

| Area | Features |
| --- | --- |
| Listen | Search songs and videos, play, shuffle, repeat, seek, and manage the queue; the player locks seek and playback controls while its selected track is still loading |
| Collections | Browse playlists and albums in Search and Explore. Home stays focused on songs, a small mix shelf, trending picks, and videos |
| Imports | Paste a playlist URL or ID, preview tracks, filter and select a range, choose a destination, skip duplicates, or optionally cache MP3s |
| Library | Keep liked songs and personal playlists locally; rename, edit, and play them |
| Cache Manager | See audio, video, artwork, and system-cache usage separately; sort tracks, set a storage limit, and clear the cache with a second-click confirmation |
| Appearance | Choose a theme, apply an accent across the player and settings controls, and adjust type and visual options without restarting |
| Window | Start at the current 1200 × 785 reference size (clamped to the screen), resize from either diagonal corner, and reopen the saved size |
| Controls | Use the compact player bar, expanded Now Playing controls, the active-download panel, and the optional top Notch player. Minimize tucks the app into the Notch; Close hides it until the window hotkey reopens it |
| Visualizer | Watch a 56-bar, smoothed loudness visualizer that follows the selected theme accent |

## How it fits together

```mermaid
flowchart LR
    R[Roblox UI and local library] -->|HTTPS JSON and media requests| W[Cloudflare Worker]
    W -->|InnerTube browse, search, continuation| Y[YouTube Music]
    W -->|bounded media requests| M[Media and transcode pipeline]
    M --> W
    W --> R
    R -->|local Data.json and audio cache| F[Executor file storage]
```

The Roblox client keeps the interface, queue, preferences, liked songs, and personal playlists on the player’s machine. The Worker provides catalog lookups and media responses; it does not host a Roblox account library.

## Install or update

The quick-start command above always loads `main/dist/loader.lua`. To try a local build, execute the file at `dist/loader.lua` with your executor’s supported file runner.

The main window can be hidden or restored with **Right Shift** by default. Change the toggle key in Settings if another key suits you better. If FPS mode has locked the mouse, **Numpad 9** unlocks and restores it by default.

## Playlist imports

Open **Imports** from the sidebar and paste a raw playlist ID or a YouTube / YouTube Music playlist URL. Watch URLs containing `list=` are accepted too. After Fetch Playlist, the screen shows the source details and tracks. Use the filter, checkboxes, bulk selection buttons, or a range such as `1-20` to choose what comes across.

You can create a new local playlist, add tracks to an existing playlist or Liked Music, or play and queue the selection without saving it. **Skip duplicates** compares track IDs in the destination. **Auto-cache MP3** downloads selected tracks in the background and respects the configured cache limit.

Clicking a playlist or album found in Search, Home, or Explore opens its online track list over the current section, without switching the sidebar to Imports. From there you can play, shuffle, add all tracks to the queue, save the full collection, or choose **Open in Imports** for a selective import.

## Cache Manager

Settings → **Cache Manager** shows local audio, video, artwork, and cache usage against the configured limit. Cached tracks can be sorted by size or recent use, played from the row, or removed individually. Cache limits include common presets and a custom MB value; older, least-recently-used tracks are removed first when the limit is exceeded. The **Clear All Cache** action asks for a second click before deleting.

The cache is local to the executor. Removing cached audio does not remove a playlist or liked song from the local library.

## Loading and playback

An active transfer appears in a small floating list above the player bar and disappears when its transfers finish. The player also fetches up to three upcoming queue tracks ahead: it pauses prefetch during the selected song's load, uses one background transfer while playing, and two while idle. When the selected song is still downloading, playback and seeking stay disabled until it is ready; the player then starts it automatically. The Now Playing visualizer uses the sound's reported loudness and is drawn without the old pulsing background rings.

The current release does not expose a Video beta switch. The media pipeline serves audio, and Roblox [`VideoFrame`](https://create.roblox.com/docs/ui/video-frames) requires a Roblox video asset that the client can access; a dormant Video button would not play YouTube videos.

## Configure the Worker

The Roblox client reads its Worker URL from `roblox/core/config.lua`. Deploy the Worker from the `worker/` directory after configuring its Cloudflare account and any bindings required by `worker/wrangler.toml`:

```sh
cd worker
npx wrangler deploy
```

Useful public endpoints include:

| Endpoint | Purpose |
| --- | --- |
| `GET /health` | Worker status and route overview |
| `GET /search?q=...&type=all` | Songs, videos, playlists, and albums |
| `GET /playlist?list=...&limit=500` | Playlist metadata and paginated track list |
| `GET /home` | Home and Explore catalog sections |
| `GET /thumb?id=...` | Artwork lookup |
| `GET /media?id=...` | Media resolution used by the Roblox player |

Playlist IDs can be provided directly or inside a URL’s `list` parameter. `limit` is clamped by the Worker so a stale continuation token cannot trigger an unbounded request.

## Build from source

Use Node.js from the repository root:

```sh
node scripts/generate-icon-data.mjs
node scripts/build-loader.mjs
```

The first command embeds the vector icon data into `roblox/ui/icon_data.lua`. The second bundles the Roblox modules into `dist/loader.lua`. Keep source modules as the editable copy and regenerate the bundle after changing them.

## Keyboard shortcuts

| Key | Action | Default |
| --- | --- | --- |
| Window toggle | Hide or restore the player | Right Shift |
| FPS cursor toggle | Unlock or restore the mouse in FPS mode | Numpad 9 |
| Search | Focus the search field | Click the search box |

The two configurable bindings are in Settings. Other player actions are available from the visible controls and context menus.

<details>
<summary>Local files and privacy</summary>

`Data.json` contains the local library, player settings, and recent search/listening data. `Musics/`, `Videos/`, `Cache/`, and the artwork folder contain local cached files. These folders are not needed by Git and should stay out of commits. Worker secrets belong in Cloudflare’s secret store or the local environment, never in the repository.

</details>

<details>
<summary>Common fixes</summary>

- If the loader opens without catalog results, check the Worker URL in `roblox/core/config.lua` and visit its `/health` endpoint.
- If a playlist does not load, try its ID from the `list=` parameter and confirm that the playlist is public.
- If cached audio will not play, clear that cached file and download it again; the player validates the media signature before mounting it.
- If the interface is hidden, press the configured window-toggle key. The Notch appears only while the main window is minimized.

</details>

## Project layout

```text
roblox/       Luau modules and UI views
worker/       Cloudflare Worker and InnerTube parsers
assets/       Material Symbol vector sources and artwork
scripts/      Icon generation and loader bundling
tools/        Local transcode utilities
 dist/        Generated Roblox loader
```
