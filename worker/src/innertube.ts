/**
 * InnerTube extractor + YouTube Music metadata client.
 *
 * Two responsibilities live here:
 *  1. Metadata (home / search / related / lyrics) over WEB_REMIX.
 *  2. Playable-format extraction over a client chain, with a real `n`/`sig`
 *     solver that runs a purpose-built JS interpreter (Workers forbid
 *     `eval`/`new Function`, so we parse and walk the player function ourselves).
 *
 * No module-level mutable caches are required for correctness: every helper
 * that memoises does so through the Cache API and falls back to fresh work.
 */

/* ------------------------------------------------------------------ */
/* Metadata types                                                      */
/* ------------------------------------------------------------------ */

export interface TrackItem {
  id: string;
  title: string;
  artist: string;
  album?: string;
  duration?: string;
  thumbnail: string;
  isVideo: boolean;
  playlistId?: string;
  browseId?: string;
  itemType?: "playlist" | "album";
  author?: string;
  trackCount?: number;
}

export interface HomeSection {
  title: string;
  layout: "carousel" | "grid";
  items: TrackItem[];
}

export interface HomeChip {
  label: string;
  params?: string;
  browseId?: string;
  selected: boolean;
}

export interface MoodTile {
  label: string;
  color: string;
  browseId: string;
  params?: string;
}

export interface SearchShelf {
  title: string;
  items: TrackItem[];
}

const YTM_ENDPOINT = "https://music.youtube.com/youtubei/v1";
const YT_ENDPOINT = "https://youtubei.googleapis.com/youtubei/v1";
const WATCH_ORIGIN = "https://www.youtube.com";

const YTM_CLIENT_VERSION = "1.20250101.01.00";

const BROWSER_UA =
  "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/133.0.0.0 Safari/537.36";

/** Optional credential plumbing: cookies + PO token lift playability codes. */
export interface PlayerCreds {
  cookie?: string;
  poToken?: string;
}

export async function ytmPost(
  path: string,
  body: Record<string, unknown>,
  client: "WEB_REMIX" | "WEB" = "WEB_REMIX"
): Promise<unknown> {
  const musicClient = client === "WEB_REMIX";
  const endpoint = musicClient ? YTM_ENDPOINT : YT_ENDPOINT;
  const clientVersion = musicClient ? YTM_CLIENT_VERSION : "2.20250101.00.00";
  const context = {
    client: {
      clientName: client,
      clientVersion,
      hl: "en",
      gl: "US",
    },
  };
  const res = await fetch(`${endpoint}/${path}?prettyPrint=false`, {
    method: "POST",
    headers: {
      "Content-Type": "application/json",
      "User-Agent": BROWSER_UA,
      Origin: musicClient ? "https://music.youtube.com" : "https://www.youtube.com",
      Referer: musicClient ? "https://music.youtube.com/" : "https://www.youtube.com/",
      "X-YouTube-Client-Name": musicClient ? "67" : "1",
      "X-YouTube-Client-Version": clientVersion,
    },
    body: JSON.stringify({ context, ...body }),
  });
  if (!res.ok) {
    throw new Error(`InnerTube ${path} HTTP ${res.status}`);
  }
  return res.json();
}

/* ------------------------------------------------------------------ */
/* Small helpers over untyped InnerTube JSON                           */
/* ------------------------------------------------------------------ */

type Json = Record<string, unknown>;

function asObj(value: unknown): Json | null {
  return value && typeof value === "object" && !Array.isArray(value) ? (value as Json) : null;
}

function asArr(value: unknown): unknown[] {
  return Array.isArray(value) ? value : [];
}

function at(obj: unknown, ...path: string[]): unknown {
  let cur: unknown = obj;
  for (const key of path) {
    if (Array.isArray(cur)) {
      const idx = Number(key);
      cur = Number.isInteger(idx) ? cur[idx] : undefined;
      continue;
    }
    const o = asObj(cur);
    if (!o) return undefined;
    cur = o[key];
  }
  return cur;
}

function str(value: unknown): string {
  return typeof value === "string" ? value : "";
}

function num(value: unknown): number {
  const n = typeof value === "number" ? value : Number(value);
  return Number.isFinite(n) ? n : 0;
}

function runsText(node: unknown): string {
  const o = asObj(node);
  if (!o) return "";
  if (typeof o.simpleText === "string") return o.simpleText;
  const runs = asArr(o.runs);
  if (runs.length === 0) return "";
  let out = "";
  for (const r of runs) out += str(at(r, "text"));
  return out;
}

/** `i.ytimg.com` ignores the `=w544-h544-l90-rj` resize suffix (404 measured). */
function upgradeThumbUrl(url: string): string {
  if (!url) return "";
  if (url.includes("ytimg.com/vi/")) {
    const base = url.split("?")[0].replace(/\/(default|mqdefault|sddefault|hqdefault|maxresdefault)\.jpg$/, "/hq720.jpg");
    return base;
  }
  if (/=s\d+/.test(url) || /=w\d+-h\d+/.test(url)) {
    return url.replace(/=s\d+[^&\s]*|=w\d+-h\d+[^&\s]*/g, "=w544-h544-l90-rj");
  }
  return url;
}

function pickThumb(thumbnails: unknown, videoId?: string): string {
  const list = asArr(thumbnails);
  if (list.length > 0) {
    const best = asObj(list[list.length - 1]);
    const url = str(best?.url);
    if (url) return upgradeThumbUrl(url);
  }
  return videoId ? `https://i.ytimg.com/vi/${videoId}/hqdefault.jpg` : "";
}

function extractVideoId(item: unknown): string | undefined {
  const candidates = [
    at(item, "playlistItemData", "videoId"),
    at(
      item,
      "overlay",
      "musicItemThumbnailOverlayRenderer",
      "content",
      "musicPlayButtonRenderer",
      "playNavigationEndpoint",
      "watchEndpoint",
      "videoId"
    ),
    at(item, "navigationEndpoint", "watchEndpoint", "videoId"),
    at(item, "onTap", "watchEndpoint", "videoId"),
    at(
      item,
      "flexColumns",
      "0",
      "musicResponsiveListItemFlexColumnRenderer",
      "text",
      "runs",
      "0",
      "navigationEndpoint",
      "watchEndpoint",
      "videoId"
    ),
    at(
      item,
      "flexColumns",
      "1",
      "musicResponsiveListItemFlexColumnRenderer",
      "text",
      "runs",
      "0",
      "navigationEndpoint",
      "watchEndpoint",
      "videoId"
    ),
  ];
  for (const c of candidates) if (typeof c === "string" && c.length > 0) return c;
  return undefined;
}

function videoTypeOf(item: unknown): string {
  const direct = at(
    item,
    "overlay",
    "musicItemThumbnailOverlayRenderer",
    "content",
    "musicPlayButtonRenderer",
    "playNavigationEndpoint",
    "watchEndpoint",
    "watchEndpointMusicSupportedConfigs",
    "watchEndpointMusicConfig",
    "musicVideoType"
  );
  if (typeof direct === "string") return direct;
  const twoRow = at(
    item,
    "navigationEndpoint",
    "watchEndpoint",
    "watchEndpointMusicSupportedConfigs",
    "watchEndpointMusicConfig",
    "musicVideoType"
  );
  return typeof twoRow === "string" ? twoRow : "";
}

const DURATION_RE = /^\d{1,2}:\d{2}(?::\d{2})?$/;

function cleanSubParts(runs: unknown): string[] {
  const out: string[] = [];
  for (const r of asArr(runs)) {
    const text = str(at(r, "text")).trim();
    if (!text) continue;
    if (text === "•" || text === "Song" || text === "Video" || text === "Album") continue;
    out.push(text);
  }
  return out;
}

function parseTrackCount(text: string): number | undefined {
  const match = text.match(/([\d,]+(?:\.\d+)?)\s*(?:songs?|tracks?|videos?)/i);
  if (!match) return undefined;
  const count = Number(match[1].replace(/,/g, ""));
  return Number.isFinite(count) ? Math.floor(count) : undefined;
}

function parseCollectionResponsiveItem(item: unknown): TrackItem | null {
  const browseId =
    str(at(item, "navigationEndpoint", "browseEndpoint", "browseId")) ||
    str(at(item, "navigationEndpoint", "watchPlaylistEndpoint", "playlistId")) ||
    str(at(item, "onTap", "browseEndpoint", "browseId")) ||
    str(at(item, "playlistId"));
  const playPlaylistId =
    str(at(item, "overlay", "musicItemThumbnailOverlayRenderer", "content", "musicPlayButtonRenderer", "playNavigationEndpoint", "watchPlaylistEndpoint", "playlistId")) ||
    str(at(item, "thumbnailOverlay", "musicItemThumbnailOverlayRenderer", "content", "musicPlayButtonRenderer", "playNavigationEndpoint", "watchPlaylistEndpoint", "playlistId")) ||
    str(at(item, "menu", "menuRenderer", "items", "0", "menuNavigationItemRenderer", "navigationEndpoint", "watchPlaylistEndpoint", "playlistId"));
  const idCandidate = browseId || playPlaylistId;
  if (!idCandidate) return null;

  const col0 = at(item, "flexColumns", "0", "musicResponsiveListItemFlexColumnRenderer", "text");
  const col1Runs = at(item, "flexColumns", "1", "musicResponsiveListItemFlexColumnRenderer", "text", "runs");
  const title = runsText(col0) || runsText(at(item, "title")) || "Untitled playlist";
  const details = cleanSubParts(col1Runs);
  const detailText = `${runsText(col1Runs)} ${runsText(at(item, "subtitle"))}`;
  const declaredType = details.map((part) => part.toLowerCase());
  const isAlbum =
    idCandidate.startsWith("MPRE") ||
    declaredType.includes("album") ||
    declaredType.includes("single") ||
    declaredType.includes("ep");
  const itemType = isAlbum ? "album" : "playlist";
  const rawPlaylistId = playPlaylistId || (idCandidate.startsWith("VL") ? idCandidate.slice(2) : idCandidate);
  const normalizedBrowseId = idCandidate.startsWith("VL")
    ? idCandidate
    : idCandidate.startsWith("MPRE")
      ? idCandidate
      : `VL${rawPlaylistId}`;
  const author =
    details.find((part) => {
      const lower = part.toLowerCase();
      return !["playlist", "album", "single", "ep"].includes(lower) && !parseTrackCount(part);
    }) || "YouTube Music";
  const thumbnail =
    pickThumb(at(item, "thumbnail", "musicThumbnailRenderer", "thumbnail", "thumbnails")) ||
    pickThumb(at(item, "thumbnailRenderer", "musicThumbnailRenderer", "thumbnail", "thumbnails"));

  return {
    id: rawPlaylistId || normalizedBrowseId,
    title,
    artist: author,
    author,
    thumbnail,
    isVideo: false,
    itemType,
    playlistId: rawPlaylistId,
    browseId: normalizedBrowseId,
    trackCount: parseTrackCount(detailText),
  };
}

function parseResponsiveItem(item: unknown): TrackItem | null {
  const o = asObj(item);
  if (!o) return null;
  const videoId = extractVideoId(o);
  if (!videoId) return parseCollectionResponsiveItem(o);

  const col0 = at(o, "flexColumns", "0", "musicResponsiveListItemFlexColumnRenderer", "text");
  const col1 = asArr(at(o, "flexColumns", "1", "musicResponsiveListItemFlexColumnRenderer", "text", "runs"));
  const title = runsText(col0) || "Unknown";

  const parts = cleanSubParts(col1);
  const artist = parts[0] || "Unknown Artist";
  const album = parts.length > 1 && !DURATION_RE.test(parts[1]) ? parts[1] : undefined;

  let duration = "";
  for (let i = parts.length - 1; i >= 0; i--) {
    if (DURATION_RE.test(parts[i])) {
      duration = parts[i];
      break;
    }
  }
  if (!duration) {
    const fixed = runsText(
      at(o, "fixedColumns", "0", "musicResponsiveListItemFixedColumnRenderer", "text")
    );
    if (DURATION_RE.test(fixed)) duration = fixed;
  }

  const videoType = videoTypeOf(o);
  const isVideo =
    videoType === "MUSIC_VIDEO_TYPE_OMV" ||
    videoType === "MUSIC_VIDEO_TYPE_UGC" ||
    cleanSubParts(col1).includes("Video");

  return {
    id: videoId,
    title,
    artist,
    album,
    duration: duration || undefined,
    thumbnail: pickThumb(at(o, "thumbnail", "musicThumbnailRenderer", "thumbnail", "thumbnails"), videoId),
    isVideo,
  };
}

function parseTwoRowItem(item: unknown): TrackItem | null {
  const o = asObj(item);
  if (!o) return null;
  const videoId = extractVideoId(o);
  const playlistId =
    str(at(o, "navigationEndpoint", "watchPlaylistEndpoint", "playlistId")) ||
    str(
      at(
        o,
        "thumbnailOverlay",
        "musicItemThumbnailOverlayRenderer",
        "content",
        "musicPlayButtonRenderer",
        "playNavigationEndpoint",
        "watchPlaylistEndpoint",
        "playlistId"
      )
    );

  const browseId =
    str(at(o, "navigationEndpoint", "browseEndpoint", "browseId")) ||
    str(at(o, "onTap", "browseEndpoint", "browseId")) ||
    str(at(o, "navigationEndpoint", "watchPlaylistEndpoint", "playlistId"));

  if (!videoId && !playlistId && !browseId) return null;

  const title = runsText(o.title) || "Unknown";
  const subtitle = runsText(o.subtitle);
  const subtitleParts = subtitle
    .split("•")
    .map((s) => s.trim())
    .filter(Boolean);
  const artist = subtitleParts[0] || "YouTube Music";
  const videoType = videoTypeOf(o);

  if (!videoId) {
    const itemType = browseId.startsWith("MPRE") || subtitleParts.some((part) => /^album|^single|^ep$/i.test(part))
      ? "album"
      : "playlist";
    const collectionId = playlistId || (browseId.startsWith("VL") ? browseId.slice(2) : browseId);
    const normalizedBrowseId = browseId
      ? browseId.startsWith("VL") || browseId.startsWith("MPRE")
        ? browseId
        : `VL${browseId}`
      : `VL${collectionId}`;
    const author = subtitleParts.find((part) => !parseTrackCount(part) && !/^playlist|^album|^single|^ep$/i.test(part)) || "YouTube Music";
    return {
      id: collectionId,
      title,
      artist: author,
      author,
      thumbnail: pickThumb(at(o, "thumbnailRenderer", "musicThumbnailRenderer", "thumbnail", "thumbnails")),
      isVideo: false,
      itemType,
      playlistId: collectionId,
      browseId: normalizedBrowseId,
      trackCount: parseTrackCount(subtitle),
    };
  }

  return {
    id: videoId || playlistId,
    title,
    artist,
    duration: subtitleParts.find((p) => DURATION_RE.test(p)),
    thumbnail: pickThumb(at(o, "thumbnailRenderer", "musicThumbnailRenderer", "thumbnail", "thumbnails"), videoId),
    isVideo: videoType === "MUSIC_VIDEO_TYPE_OMV" || videoType === "MUSIC_VIDEO_TYPE_UGC",
    playlistId: videoId ? undefined : playlistId,
  };
}

/* ------------------------------------------------------------------ */
/* Home                                                                */
/* ------------------------------------------------------------------ */

function argbIntToHex(n: unknown): string {
  if (typeof n !== "number" || !Number.isFinite(n)) return "#FF0033";
  const rgb = (n >>> 0) & 0xffffff;
  return "#" + rgb.toString(16).padStart(6, "0").toUpperCase();
}

function parseBrowseSections(data: unknown): { sections: HomeSection[]; chips: HomeChip[]; moods: MoodTile[] } {
  const sectionList = at(
    data,
    "contents",
    "singleColumnBrowseResultsRenderer",
    "tabs",
    "0",
    "tabRenderer",
    "content",
    "sectionListRenderer"
  );

  const chips: HomeChip[] = [];
  for (const raw of asArr(at(sectionList, "header", "chipCloudRenderer", "chips"))) {
    const chip = asObj(at(raw, "chipCloudChipRenderer"));
    if (!chip) continue;
    const label = runsText(chip.text);
    if (!label) continue;
    chips.push({
      label,
      params: str(at(chip, "navigationEndpoint", "browseEndpoint", "params")) || undefined,
      browseId: str(at(chip, "navigationEndpoint", "browseEndpoint", "browseId")) || undefined,
      selected: Boolean(chip.isSelected),
    });
  }

  const sections: HomeSection[] = [];
  const moods: MoodTile[] = [];
  const seenMoods = new Set<string>();

  const pushMoodBtn = (raw: unknown) => {
    const btn = asObj(at(raw, "musicNavigationButtonRenderer"));
    if (!btn) return;
    const label = runsText(btn.buttonText);
    const browseId = str(at(btn, "clickCommand", "browseEndpoint", "browseId"));
    if (!label || !browseId || seenMoods.has(label)) return;
    seenMoods.add(label);
    moods.push({
      label,
      color: argbIntToHex(at(btn, "solid", "leftStripeColor")),
      browseId,
      params: str(at(btn, "clickCommand", "browseEndpoint", "params")) || undefined,
    });
  };

  for (const entry of asArr(at(sectionList, "contents"))) {
    const grid = asObj(at(entry, "gridRenderer"));
    if (grid) {
      for (const gi of asArr(grid.items)) pushMoodBtn(gi);
      continue;
    }

    const carousel = asObj(at(entry, "musicCarouselShelfRenderer"));
    if (carousel) {
      const title =
        runsText(at(carousel, "header", "musicCarouselShelfBasicHeaderRenderer", "title")) || "Recommended";
      const items: TrackItem[] = [];
      let responsive = false;
      for (const ci of asArr(carousel.contents)) {
        if (at(ci, "musicNavigationButtonRenderer")) {
          pushMoodBtn(ci);
          continue;
        }
        const row = asObj(at(ci, "musicResponsiveListItemRenderer"));
        if (row) {
          responsive = true;
          const parsed = parseResponsiveItem(row);
          if (parsed) items.push(parsed);
          continue;
        }
        const twoRow = asObj(at(ci, "musicTwoRowItemRenderer"));
        if (twoRow) {
          const parsed = parseTwoRowItem(twoRow);
          if (parsed) items.push(parsed);
        }
      }
      if (items.length >= 4) {
        sections.push({
          title,
          layout: responsive || /quick|mix/i.test(title) ? "grid" : "carousel",
          items,
        });
      }
      continue;
    }

    const shelf = asObj(at(entry, "musicShelfRenderer"));
    if (shelf) {
      const title = runsText(shelf.title) || "Tracks";
      const items: TrackItem[] = [];
      for (const row of asArr(shelf.contents)) {
        const parsed = parseResponsiveItem(at(row, "musicResponsiveListItemRenderer"));
        if (parsed) items.push(parsed);
      }
      if (items.length > 0) sections.push({ title, layout: "grid", items });
    }
  }

  return { sections, chips, moods };
}

function dedupeSections(sections: HomeSection[]): HomeSection[] {
  const seenTitles = new Set<string>();
  const out: HomeSection[] = [];
  for (const section of sections) {
    const key = section.title.trim().toLowerCase();
    if (!key || seenTitles.has(key)) continue;
    seenTitles.add(key);
    out.push(section);
  }
  return out;
}

/**
 * Anonymous YouTube Music home only yields 2-3 shelves, so home is composed
 * from three browse endpoints in parallel and merged deterministically.
 */
export async function fetchHome(browseId = "FEmusic_home", params?: string) {
  const primaryPayload: Record<string, unknown> = { browseId };
  if (params) primaryPayload.params = params;
  const primary = await ytmPost("browse", primaryPayload);
  const parsed = parseBrowseSections(primary);

  const sections: HomeSection[] = [...parsed.sections];
  const moods: MoodTile[] = [...parsed.moods];
  const chips = parsed.chips;

  if (!params && browseId === "FEmusic_home") {
    const extras = await Promise.allSettled([
      ytmPost("browse", { browseId: "FEmusic_explore" }),
      ytmPost("browse", { browseId: "FEmusic_new_releases" }),
      ytmPost("browse", { browseId: "FEmusic_charts" }),
    ]);
    for (const result of extras) {
      if (result.status !== "fulfilled") continue;
      const ex = parseBrowseSections(result.value);
      for (const section of ex.sections) sections.push(section);
      for (const m of ex.moods) moods.push(m);
    }
  } else if (!params && browseId === "FEmusic_explore") {
    const exExtras = await Promise.allSettled([
      ytmPost("browse", { browseId: "FEmusic_new_releases" }),
      ytmPost("browse", { browseId: "FEmusic_charts" }),
      moods.length === 0 ? ytmPost("browse", { browseId: "FEmusic_moods_and_genres" }) : Promise.resolve(null),
    ]);
    for (const result of exExtras) {
      if (result.status !== "fulfilled" || !result.value) continue;
      const ex = parseBrowseSections(result.value);
      for (const section of ex.sections) sections.push(section);
      for (const m of ex.moods) moods.push(m);
    }
  }

  return { browseId, chips, sections: dedupeSections(sections), moods };
}

/* ------------------------------------------------------------------ */
/* Search                                                              */
/* ------------------------------------------------------------------ */

type SearchType = "all" | "songs" | "videos" | "albums" | "playlists";

const SEARCH_PARAMS: Record<Exclude<SearchType, "all">, string> = {
  songs: "EgWKAQIIAWoKEAMQBBAJEAoQBQ==",
  videos: "EgWKAQIQAWoKEAMQBBAJEAoQBQ==",
  albums: "EgWKAQIYAWoKEAMQBBAJEAoQBQ==",
  playlists: "Eg-KAQwIABAAGAAgACgBMABqChAEEAMQCRAFEAo=",
};

function flattenSearchSections(data: unknown): unknown[] {
  const raw = asArr(
    at(
      data,
      "contents",
      "tabbedSearchResultsRenderer",
      "tabs",
      "0",
      "tabRenderer",
      "content",
      "sectionListRenderer",
      "contents"
    )
  );
  const flat: unknown[] = [];
  for (const section of raw) {
    const inner = asArr(at(section, "itemSectionRenderer", "contents"));
    if (inner.length > 0) {
      for (const c of inner) flat.push(c);
    } else {
      flat.push(section);
    }
  }
  return flat;
}

interface RawSearch {
  topResult: TrackItem | null;
  shelves: SearchShelf[];
  items: TrackItem[];
}

function parseSearchPayload(data: unknown, type: SearchType): RawSearch {
  const sections = flattenSearchSections(data);
  let topResult: TrackItem | null = null;
  const shelves: SearchShelf[] = [];
  const items: TrackItem[] = [];
  const seen = new Set<string>();
  const loose: TrackItem[] = [];

  const addItem = (item: TrackItem, target: TrackItem[]) => {
    const key = `${item.itemType || "track"}:${item.id}`;
    if (seen.has(key)) return;
    seen.add(key);
    target.push(item);
    items.push(item);
  };

  for (const section of sections) {
    const card = asObj(at(section, "musicCardShelfRenderer"));
    if (card && !topResult) {
      const vid = str(at(card, "onTap", "watchEndpoint", "videoId")) || extractVideoId(card) || "";
      if (vid) {
        const subtitle = runsText(card.subtitle);
        const subtitleParts = subtitle.split("•").map((s) => s.trim());
        topResult = {
          id: vid,
          title: runsText(card.title) || "Top result",
          artist: subtitleParts[1] || subtitleParts[0] || "YouTube Music",
          duration: subtitleParts.find((p) => DURATION_RE.test(p)),
          thumbnail: pickThumb(at(card, "thumbnail", "musicThumbnailRenderer", "thumbnail", "thumbnails"), vid),
          isVideo: subtitle.includes("Video"),
        };
      }
      for (const sub of asArr(card.contents)) {
        const parsed = parseResponsiveItem(at(sub, "musicResponsiveListItemRenderer"));
        if (parsed) addItem(parsed, loose);
      }
      continue;
    }

    const shelf = asObj(at(section, "musicShelfRenderer"));
    if (shelf) {
      const title = runsText(shelf.title) || "Results";
      const shelfItems: TrackItem[] = [];
      for (const row of asArr(shelf.contents)) {
        const parsed = parseResponsiveItem(at(row, "musicResponsiveListItemRenderer"));
        if (!parsed) continue;
        shelfItems.push(parsed);
        addItem(parsed, loose);
      }
      if (shelfItems.length > 0) shelves.push({ title, items: shelfItems });
      continue;
    }

    const row = asObj(at(section, "musicResponsiveListItemRenderer"));
    if (row) {
      const parsed = parseResponsiveItem(row);
      if (parsed) addItem(parsed, loose);
      continue;
    }

    const twoRow = asObj(at(section, "musicTwoRowItemRenderer"));
    if (twoRow) {
      const parsed = parseTwoRowItem(twoRow);
      if (parsed) addItem(parsed, loose);
    }
  }

  if (type === "all" && items.length > 0) {
    const groups: Array<[string, (item: TrackItem) => boolean, number]> = [
      ["Songs", (item) => !item.itemType && !item.isVideo, 20],
      ["Videos", (item) => !item.itemType && item.isVideo, 12],
      ["Albums", (item) => item.itemType === "album", 12],
      ["Playlists", (item) => item.itemType === "playlist", 12],
    ];
    for (const [title, matches, cap] of groups) {
      const grouped = items.filter(matches).slice(0, cap);
      if (grouped.length > 0) shelves.push({ title, items: grouped });
    }
  }

  return { topResult, shelves, items };
}

export async function fetchSearch(query: string, type: SearchType = "all") {
  const run = async (t: SearchType): Promise<RawSearch | null> => {
    const body: Record<string, unknown> = { query };
    if (t !== "all") body.params = SEARCH_PARAMS[t];
    try {
      return parseSearchPayload(await ytmPost("search", body), t);
    } catch {
      return null;
    }
  };

  // Keep the default response for its top result, then request typed shelves so
  // albums and playlists are represented by their real browse/playlist IDs.
  const jobs: SearchType[] =
    type === "all" ? ["all", "songs", "videos", "albums", "playlists"] : [type];
  const results = await Promise.all(jobs.map(run));

  const base = results[0] ?? { topResult: null, shelves: [], items: [] };
  const shelves: SearchShelf[] = [];
  const items: TrackItem[] = [];
  const seen = new Set<string>();
  const addItems = (incoming: TrackItem[]) => {
    for (const item of incoming) {
      const key = `${item.itemType || "track"}:${item.id}`;
      if (seen.has(key)) continue;
      seen.add(key);
      items.push(item);
    }
  };
  const addShelf = (title: string, result: RawSearch | null | undefined, cap: number) => {
    if (!result) return;
    const source = result.shelves.flatMap((shelf) => shelf.items);
    const values = source.length > 0 ? source : result.items;
    const unique = values.filter((item, index) => {
      const key = `${item.itemType || "track"}:${item.id}`;
      return values.findIndex((other) => `${other.itemType || "track"}:${other.id}` === key) === index;
    });
    if (unique.length > 0) {
      const capped = unique.slice(0, cap);
      shelves.push({ title, items: capped });
      addItems(capped);
    }
  };

  if (type === "all") {
    const allItems = base.items;
    addItems(allItems);
    addShelf("Songs", results[1], 20);
    addShelf("Videos", results[2], 12);
    addShelf("Albums", results[3], 12);
    addShelf("Playlists", results[4], 20);
    // Keep collections found in the default result even if the filtered call
    // did not return that category for this query.
    for (const itemType of ["album", "playlist"] as const) {
      const found = allItems.filter((item) => item.itemType === itemType);
      if (found.length > 0 && !shelves.some((shelf) => shelf.items.some((item) => item.itemType === itemType))) {
        const title = itemType === "album" ? "Albums" : "Playlists";
        shelves.push({ title, items: found.slice(0, 12) });
      }
    }
  } else {
    addShelf(type === "songs" ? "Songs" : type === "videos" ? "Videos" : type === "albums" ? "Albums" : "Playlists", base, type === "songs" ? 20 : 30);
  }

  let topResult = base.topResult;
  if (!topResult) topResult = items.find((item) => !item.itemType) || null;

  return { query, type, topResult, shelves, items };
}

/* ------------------------------------------------------------------ */
/* Public playlist / album browse                                      */
/* ------------------------------------------------------------------ */

export interface PlaylistTrack {
  id: string;
  title: string;
  artist: string;
  duration: string;
  durationSec: number;
  thumbnail: string;
}

export interface PlaylistResult {
  id: string;
  title: string;
  author: string;
  thumbnail: string;
  description: string;
  trackCount: number;
  tracks: PlaylistTrack[];
}

export interface NormalizedPlaylistId {
  id: string;
  browseId: string;
}

export function normalizePlaylistId(input: string): NormalizedPlaylistId | null {
  let value = input.trim();
  if (!value) return null;

  if (/^https?:\/\//i.test(value)) {
    try {
      const url = new URL(value);
      value = url.searchParams.get("list") || "";
    } catch {
      return null;
    }
  } else if (value.includes("?") || value.includes("&")) {
    const query = value.includes("?") ? value.slice(value.indexOf("?") + 1) : value;
    const listPair = query.split("&").find((pair) => pair.split("=", 1)[0].toLowerCase() === "list");
    if (listPair) value = decodeURIComponent(listPair.slice(listPair.indexOf("=") + 1).replace(/\+/g, "%20"));
  }

  value = value.trim();
  if (!/^(?:VL)?[A-Za-z0-9_-]{6,128}$/.test(value)) return null;
  const isBrowseId = value.startsWith("VL") || value.startsWith("MPRE");
  const id = value.startsWith("VL") ? value.slice(2) : value;
  const browseId = isBrowseId
    ? value
    : value.startsWith("OLAK5uy_")
      ? `MPREb_${value}`
      : `VL${value}`;
  return { id, browseId };
}

function parseDurationSeconds(value: string): number {
  if (!DURATION_RE.test(value)) return 0;
  const fields = value.split(":").map(Number);
  return fields.length === 3 ? fields[0] * 3600 + fields[1] * 60 + fields[2] : fields[0] * 60 + fields[1];
}

function playlistTrackFromItem(raw: unknown): PlaylistTrack | null {
  const item = asObj(at(raw, "musicResponsiveListItemRenderer")) || asObj(at(raw, "playlistVideoRenderer")) || asObj(raw);
  if (!item) return null;

  const parsedResponsive = parseResponsiveItem(item);
  if (parsedResponsive && !parsedResponsive.itemType) {
    const duration = parsedResponsive.duration || "";
    return {
      id: parsedResponsive.id,
      title: parsedResponsive.title,
      artist: parsedResponsive.artist,
      duration,
      durationSec: parseDurationSeconds(duration),
      thumbnail: parsedResponsive.thumbnail,
    };
  }

  const videoId = str(at(item, "videoId")) || extractVideoId(item);
  if (!videoId) return null;
  const title = runsText(at(item, "title")) || runsText(at(item, "headline")) || "Unknown";
  const artist =
    runsText(at(item, "shortBylineText")) ||
    runsText(at(item, "longBylineText")) ||
    runsText(at(item, "subtitle")) ||
    "Unknown Artist";
  const duration =
    runsText(at(item, "lengthText")) ||
    runsText(at(item, "fixedColumns", "0", "musicResponsiveListItemFixedColumnRenderer", "text"));
  return {
    id: videoId,
    title,
    artist,
    duration: DURATION_RE.test(duration) ? duration : "",
    durationSec: parseDurationSeconds(duration),
    thumbnail: pickThumb(at(item, "thumbnail", "thumbnails"), videoId),
  };
}

function findRenderer(data: unknown, rendererNames: string[]): Json | null {
  for (const rendererName of rendererNames) {
    const visit = (value: unknown): Json | null => {
      if (Array.isArray(value)) {
        for (const child of value) {
          const found = visit(child);
          if (found) return found;
        }
        return null;
      }
      const object = asObj(value);
      if (!object) return null;
      const direct = asObj(object[rendererName]);
      if (direct) return direct;
      for (const child of Object.values(object)) {
        const found = visit(child);
        if (found) return found;
      }
      return null;
    };
    const found = visit(data);
    if (found) return found;
  }
  return null;
}

function findPlaylistShelf(data: unknown): Json | null {
  const direct =
    asObj(at(data, "continuationContents", "musicPlaylistShelfContinuation")) ||
    asObj(at(data, "continuationContents", "playlistVideoListContinuation")) ||
    asObj(at(data, "continuationContents", "musicShelfContinuation"));
  if (direct) return direct;
  return findRenderer(data, [
    "musicPlaylistShelfRenderer",
    "playlistVideoListRenderer",
    "musicPlaylistShelfContinuation",
    "musicShelfContinuation",
    "musicShelfRenderer",
  ]);
}

function playlistMetadata(data: unknown): Omit<PlaylistResult, "tracks"> {
  const header =
    asObj(at(data, "header", "musicDetailHeaderRenderer")) ||
    asObj(at(data, "header", "musicImmersiveHeaderRenderer")) ||
    asObj(at(data, "header", "musicResponsiveHeaderRenderer")) ||
    asObj(at(data, "header", "musicVisualHeaderRenderer")) ||
    findRenderer(data, [
      "musicResponsiveHeaderRenderer",
      "musicDetailHeaderRenderer",
      "musicImmersiveHeaderRenderer",
      "musicVisualHeaderRenderer",
    ]) ||
    {};
  const metadata = asObj(at(data, "metadata", "playlistMetadataRenderer")) ||
    findRenderer(data, ["playlistMetadataRenderer"]) || {};
  const title = runsText(header.title) || str(metadata.title) || "YouTube playlist";
  const subtitle = runsText(header.subtitle);
  const secondSubtitle = runsText(header.secondSubtitle);
  const subtitleRuns = asArr(at(header, "subtitle", "runs"));
  const linkedAuthor = subtitleRuns.find((run) =>
    str(at(run, "navigationEndpoint", "browseEndpoint", "browseId")) !== ""
  );
  const subtitleParts = subtitle
    .split("•")
    .map((part) => part.trim())
    .filter(Boolean);
  const author =
    runsText(linkedAuthor) ||
    subtitleParts.find((part) => !parseTrackCount(part) && !/^playlist|^album|^mix$/i.test(part)) ||
    runsText(at(header, "straplineText")) ||
    "YouTube Music";
  const thumbnail =
    pickThumb(at(header, "thumbnail", "croppedSquareThumbnailRenderer", "thumbnail", "thumbnails")) ||
    pickThumb(at(header, "thumbnail", "croppedThumbnailRenderer", "thumbnail", "thumbnails")) ||
    pickThumb(at(header, "thumbnail", "musicThumbnailRenderer", "thumbnail", "thumbnails")) ||
    pickThumb(at(header, "thumbnail", "croppedThumbnailRenderer", "thumbnail", "thumbnails")) ||
    pickThumb(at(header, "thumbnail", "thumbnails")) ||
    pickThumb(at(metadata, "thumbnail", "thumbnails"));
  const description =
    runsText(header.description) ||
    runsText(at(header, "description", "runs")) ||
    str(metadata.description) ||
    "";
  const trackCount =
    parseTrackCount(`${subtitle} ${secondSubtitle}`) ||
    num(at(header, "numSongsText", "runs", "0", "text")) ||
    num(at(header, "trackCount"));

  return { id: "", title, author, thumbnail, description, trackCount };
}

function playlistContinuation(shelf: Json | null): string {
  if (!shelf) return "";
  const continuations = asArr(shelf.continuations);
  for (const continuation of continuations) {
    const token =
      str(at(continuation, "nextContinuationData", "continuation")) ||
      str(at(continuation, "reloadContinuationData", "continuation")) ||
      str(at(continuation, "nextRadioContinuationData", "continuation"));
    if (token) return token;
  }
  return "";
}

function playlistItems(shelf: Json | null): unknown[] {
  if (!shelf) return [];
  return asArr(shelf.contents);
}

export async function fetchPlaylist(input: string, requestedLimit = 500): Promise<PlaylistResult | null> {
  const normalized = normalizePlaylistId(input);
  if (!normalized) return null;

  const limit = Math.max(1, Math.min(1000, Math.floor(requestedLimit || 500)));
  const browseIds = [normalized.browseId];
  if (normalized.id.startsWith("OLAK5uy_") && !browseIds.includes(`VL${normalized.id}`)) {
    browseIds.push(`VL${normalized.id}`);
  }
  let client: "WEB_REMIX" | "WEB" = "WEB_REMIX";
  let data: unknown = null;
  let shelf: Json | null = null;
  let initialTracks: PlaylistTrack[] = [];
  let firstError: unknown = null;
  let lastCandidate: { data: unknown; shelf: Json | null; tracks: PlaylistTrack[]; client: "WEB_REMIX" | "WEB" } | null = null;

  for (const candidateClient of ["WEB_REMIX", "WEB"] as const) {
    for (const browseId of browseIds) {
      try {
        const candidateData = await ytmPost("browse", { browseId }, candidateClient);
        const candidateShelf = findPlaylistShelf(candidateData);
        const candidateTracks = playlistItems(candidateShelf)
          .map(playlistTrackFromItem)
          .filter((track): track is PlaylistTrack => !!track);
        if (candidateShelf && (candidateTracks.length > 0 || playlistContinuation(candidateShelf))) {
          data = candidateData;
          shelf = candidateShelf;
          initialTracks = candidateTracks;
          client = candidateClient;
          break;
        }
        if (!lastCandidate && candidateData) {
          lastCandidate = { data: candidateData, shelf: candidateShelf, tracks: candidateTracks, client: candidateClient };
        }
      } catch (error) {
        if (!firstError) firstError = error;
      }
    }
    if (shelf && (initialTracks.length > 0 || playlistContinuation(shelf))) break;
  }

  if (!data && lastCandidate) {
    data = lastCandidate.data;
    shelf = lastCandidate.shelf;
    initialTracks = lastCandidate.tracks;
    client = lastCandidate.client;
  }
  if (!data && firstError) throw firstError;
  if (!data || !shelf || initialTracks.length === 0 && !playlistContinuation(shelf)) return null;

  const metadata = playlistMetadata(data);
  metadata.id = normalized.id;
  const tracks: PlaylistTrack[] = [];
  const seenTrackIds = new Set<string>();
  for (const track of initialTracks) {
    if (!seenTrackIds.has(track.id)) {
      seenTrackIds.add(track.id);
      tracks.push(track);
      if (tracks.length >= limit) break;
    }
  }
  const seenContinuations = new Set<string>();
  let continuation = playlistContinuation(shelf);
  let pages = 1;

  // Each response contains up to 100 entries. Bound both pages and rows so a
  // stale continuation token cannot keep an edge request alive indefinitely.
  while (continuation && tracks.length < limit && pages < 10 && !seenContinuations.has(continuation)) {
    seenContinuations.add(continuation);
    pages += 1;
    const next = await ytmPost("browse", { continuation }, client);
    shelf = findPlaylistShelf(next);
    if (!shelf) break;
    for (const raw of playlistItems(shelf)) {
      const track = playlistTrackFromItem(raw);
      if (track && !seenTrackIds.has(track.id)) {
        seenTrackIds.add(track.id);
        tracks.push(track);
      }
      if (tracks.length >= limit) break;
    }
    continuation = playlistContinuation(shelf);
  }

  if (!metadata.thumbnail && tracks[0]) metadata.thumbnail = tracks[0].thumbnail;
  if (tracks.length === 0) return null;
  return {
    ...metadata,
    trackCount: metadata.trackCount || tracks.length,
    tracks,
  };
}

/* ------------------------------------------------------------------ */
/* Related / lyrics                                                    */
/* ------------------------------------------------------------------ */

export async function fetchNextAndLyrics(videoId: string) {
  const data = await ytmPost("next", { videoId, isAudioOnly: true });
  const tabs = asArr(
    at(
      data,
      "contents",
      "singleColumnMusicWatchNextResultsRenderer",
      "tabbedRenderer",
      "watchNextTabbedResultsRenderer",
      "tabs"
    )
  );

  const upNext: TrackItem[] = [];
  let lyricsBrowseId: string | undefined;
  let relatedBrowseId: string | undefined;

  for (const tab of tabs) {
    const tabRenderer = asObj(at(tab, "tabRenderer"));
    if (!tabRenderer) continue;

    for (const q of asArr(at(tabRenderer, "content", "musicQueueRenderer", "content", "playlistPanelRenderer", "contents"))) {
      const v = asObj(at(q, "playlistPanelVideoRenderer"));
      if (!v) continue;
      const id = str(v.videoId);
      if (!id) continue;
      upNext.push({
        id,
        title: runsText(v.title) || "Unknown",
        artist: runsText(v.shortBylineText) || "Unknown Artist",
        duration: DURATION_RE.test(runsText(v.lengthText)) ? runsText(v.lengthText) : undefined,
        thumbnail: pickThumb(at(v, "thumbnail", "thumbnails"), id),
        isVideo: false,
      });
    }

    const browseId = str(at(tabRenderer, "endpoint", "browseEndpoint", "browseId"));
    if (browseId.startsWith("MPLYt")) lyricsBrowseId = browseId;
    else if (browseId.startsWith("MPTRt")) relatedBrowseId = browseId;
  }

  return { upNext, lyricsBrowseId, relatedBrowseId };
}

export interface SyncedLyricLine {
  time: number;
  text: string;
}

function parseLrc(lrc: string): SyncedLyricLine[] {
  const out: SyncedLyricLine[] = [];
  for (const rawLine of lrc.split(/\r?\n/)) {
    const m = rawLine.match(/^\[(\d+):(\d+(?:\.\d+)?)\]\s*(.*)$/);
    if (m) {
      const sec = Number(m[1]) * 60 + Number(m[2]);
      const text = (m[3] || "").trim();
      if (text) out.push({ time: sec, text });
    }
  }
  return out;
}

export async function fetchLyrics(videoId: string, title?: string, artist?: string) {
  const { lyricsBrowseId } = await fetchNextAndLyrics(videoId);
  let lyrics = "";
  let source = "";
  let synced: SyncedLyricLine[] = [];

  if (lyricsBrowseId) {
    try {
      const data = await ytmPost("browse", { browseId: lyricsBrowseId });
      const shelf = at(data, "contents", "sectionListRenderer", "contents", "0", "musicDescriptionShelfRenderer");
      lyrics = runsText(at(shelf, "description"));
      source = runsText(at(shelf, "footer"));

      const timed = asArr(
        at(data, "contents", "elementRenderer", "newElement", "type", "componentType", "model", "timedLyricsModel", "lyricsData", "timedLyricsData")
      );
      for (const cue of timed) {
        const ms = Number(at(cue, "cueRange", "startTimeMilliseconds") ?? -1);
        const line = String(at(cue, "lyricLine") ?? "").trim();
        if (ms >= 0 && line) {
          synced.push({ time: ms / 1000, text: line });
        }
      }
      if (!lyrics && synced.length > 0) {
        lyrics = synced.map((l) => l.text).join("\n");
      }
    } catch {
      // ignore YTM lyrics failure and try lrclib
    }
  }

  if (synced.length === 0 && title) {
    try {
      const q = artist
        ? `https://lrclib.net/api/get?artist_name=${encodeURIComponent(artist)}&track_name=${encodeURIComponent(title)}`
        : `https://lrclib.net/api/search?q=${encodeURIComponent(title)}`;
      const r = await fetch(q, { headers: { "User-Agent": "youtube-music-to-rblx/1.0" } });
      if (r.ok) {
        const j: any = await r.json();
        const item = Array.isArray(j) ? j[0] : j;
        if (item?.syncedLyrics) {
          synced = parseLrc(item.syncedLyrics);
          if (!lyrics && item.plainLyrics) lyrics = item.plainLyrics;
          if (!source) source = "LRCLIB";
        } else if (!lyrics && item?.plainLyrics) {
          lyrics = item.plainLyrics;
          if (!source) source = "LRCLIB";
        }
      }
    } catch {
      // ignore lrclib network errors
    }
  }

  return {
    id: videoId,
    available: lyrics.length > 0 || synced.length > 0,
    lyrics: lyrics || null,
    synced: synced.length > 0 ? synced : null,
    source: source || null,
  };
}

export async function fetchRelated(videoId: string) {
  const { upNext, relatedBrowseId } = await fetchNextAndLyrics(videoId);
  const related: TrackItem[] = [];

  if (relatedBrowseId) {
    try {
      const data = await ytmPost("browse", { browseId: relatedBrowseId });
      for (const c of asArr(at(data, "contents", "sectionListRenderer", "contents"))) {
        for (const item of asArr(at(c, "musicCarouselShelfRenderer", "contents"))) {
          const parsed =
            parseResponsiveItem(at(item, "musicResponsiveListItemRenderer")) ??
            parseTwoRowItem(at(item, "musicTwoRowItemRenderer"));
          if (parsed) related.push(parsed);
        }
      }
    } catch {
      // related is optional; upNext still stands on its own
    }
  }

  return { id: videoId, upNext, related };
}

/* ------------------------------------------------------------------ */
/* Player clients                                                      */
/* ------------------------------------------------------------------ */

export type ContainerKind = "mp4" | "webm" | "mpeg" | "ogg" | "wav" | "unknown";

interface PlayerClient {
  name: string;
  userAgent: string;
  /** YouTube web clients need a signature timestamp + visitor data. */
  needsWebContext?: boolean;
  build: (ctx: WebPlayerContext | null, creds: PlayerCreds) => Record<string, unknown>;
}

interface WebPlayerContext {
  apiKey: string;
  signatureTimestamp: number;
  visitorData: string;
  jsUrl: string;
  playerId: string;
}

const VR_UA =
  "com.google.android.apps.youtube.vr.oculus/1.60.19 (Linux; U; Android 12L; eureka-user Build/SQ3A.220605.009.A1) gzip";
const IOS_UA = "com.google.ios.youtube/20.10.4 (iPhone16,2; U; CPU iOS 18_3_1 like Mac OS X;)";
const EMBED_UA =
  "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/133.0.0.0 Safari/537.36";

export const PLAYER_CLIENTS: PlayerClient[] = [
  {
    name: "ANDROID_VR",
    userAgent: VR_UA,
    build: () => ({
      client: {
        clientName: "ANDROID_VR",
        clientVersion: "1.60.19",
        androidSdkVersion: 32,
        osName: "Android",
        osVersion: "12L",
        hl: "en",
        gl: "US",
      },
    }),
  },
  {
    name: "TVHTML5_SIMPLY_EMBEDDED_PLAYER",
    userAgent: EMBED_UA,
    build: () => ({
      client: {
        clientName: "TVHTML5_SIMPLY_EMBEDDED_PLAYER",
        clientVersion: "2.0",
        hl: "en",
        gl: "US",
      },
      thirdParty: { embedUrl: "https://www.youtube.com/" },
    }),
  },
  {
    name: "WEB_EMBEDDED_PLAYER",
    userAgent: EMBED_UA,
    build: () => ({
      client: {
        clientName: "WEB_EMBEDDED_PLAYER",
        clientVersion: "1.20250101.01.00",
        hl: "en",
        gl: "US",
      },
      thirdParty: { embedUrl: "https://www.youtube.com/" },
    }),
  },
  {
    name: "WEB",
    userAgent: BROWSER_UA,
    needsWebContext: true,
    build: (ctx) => ({
      client: {
        clientName: "WEB",
        clientVersion: "2.20250101.01.00",
        hl: "en",
        gl: "US",
        ...(ctx ? { visitorData: ctx.visitorData } : {}),
      },
      ...(ctx ? { playbackContext: { contentPlaybackContext: { signatureTimestamp: ctx.signatureTimestamp } } } : {}),
    }),
  },
  {
    name: "IOS",
    userAgent: IOS_UA,
    build: () => ({
      client: {
        clientName: "IOS",
        clientVersion: "20.10.4",
        deviceMake: "Apple",
        deviceModel: "iPhone16,2",
        osName: "iOS",
        osVersion: "18.3.1.22D72",
        hl: "en",
        gl: "US",
      },
    }),
  },
];

/* ------------------------------------------------------------------ */
/* Cache API helper (optimisation only, never required)                */
/* ------------------------------------------------------------------ */

function cacheStore(): Cache | null {
  try {
    if (typeof caches === "undefined") return null;
    return caches.default ?? null;
  } catch {
    return null;
  }
}

async function cacheGetText(key: string): Promise<string | null> {
  const store = cacheStore();
  if (!store) return null;
  try {
    const hit = await store.match(key);
    if (!hit) return null;
    return await hit.text();
  } catch {
    return null;
  }
}

async function cachePutText(key: string, body: string, ttlSeconds: number): Promise<void> {
  const store = cacheStore();
  if (!store) return;
  try {
    await store.put(
      key,
      new Response(body, {
        headers: { "Content-Type": "text/plain; charset=utf-8", "Cache-Control": `public, max-age=${ttlSeconds}` },
      })
    );
  } catch {
    // cache is best-effort
  }
}

/* ------------------------------------------------------------------ */
/* Web player context (watch page scrape)                              */
/* ------------------------------------------------------------------ */

export async function readWebPlayerContext(videoId: string): Promise<WebPlayerContext | null> {
  const cacheKey = `https://ytm-cache.internal/player-context/${videoId}`;
  const cached = await cacheGetText(cacheKey);
  if (cached) {
    try {
      const parsed = JSON.parse(cached) as WebPlayerContext;
      if (parsed.jsUrl && parsed.signatureTimestamp > 0) return parsed;
    } catch {
      // fall through to a fresh scrape
    }
  }

  try {
    const res = await fetch(`${WATCH_ORIGIN}/watch?v=${encodeURIComponent(videoId)}&hl=en`, {
      headers: { "User-Agent": BROWSER_UA, "Accept-Language": "en-US,en;q=0.9" },
    });
    if (!res.ok) return null;
    const html = await res.text();

    const sts = Number(/"signatureTimestamp":(\d+)/.exec(html)?.[1] ?? 0);
    const apiKey = /"INNERTUBE_API_KEY":"([^"]+)"/.exec(html)?.[1] ?? "";
    const visitorData = /"visitorData":"([^"]+)"/.exec(html)?.[1] ?? "";
    const jsUrlRaw = /"jsUrl":"([^"]+)"/.exec(html)?.[1] ?? "";
    const playerId = /\/s\/player\/([0-9a-f]{8})\//.exec(jsUrlRaw)?.[1] ?? "";
    if (!jsUrlRaw || sts === 0) return null;

    const ctx: WebPlayerContext = {
      apiKey,
      signatureTimestamp: sts,
      visitorData,
      jsUrl: jsUrlRaw.startsWith("http") ? jsUrlRaw : `${WATCH_ORIGIN}${jsUrlRaw}`,
      playerId,
    };
    await cachePutText(cacheKey, JSON.stringify(ctx), 1800);
    return ctx;
  } catch {
    return null;
  }
}

/* ------------------------------------------------------------------ */
/* Mini JS interpreter (no eval / new Function)                        */
/* ------------------------------------------------------------------ */

type JSV = string | number | boolean | null | undefined | JSV[] | JSObj | JSClosure;
interface JSObj {
  [key: string]: JSV;
}
interface JSClosure {
  kind: "fn";
  params: string[];
  body: Stmt[];
  scope: Scope;
}

type Expr =
  | { k: "num"; v: number }
  | { k: "str"; v: string }
  | { k: "bool"; v: boolean }
  | { k: "null" }
  | { k: "undef" }
  | { k: "id"; name: string }
  | { k: "member"; obj: Expr; prop: Expr; computed: boolean }
  | { k: "call"; callee: Expr; args: Expr[] }
  | { k: "bin"; op: string; l: Expr; r: Expr }
  | { k: "un"; op: string; e: Expr }
  | { k: "upd"; op: string; e: Expr; prefix: boolean }
  | { k: "assign"; op: string; l: Expr; r: Expr }
  | { k: "cond"; c: Expr; a: Expr; b: Expr }
  | { k: "arr"; items: Expr[] }
  | { k: "obj"; props: { key: string; value: Expr }[] }
  | { k: "fn"; params: string[]; body: Stmt[] };

type Stmt =
  | { k: "var"; decls: { name: string; init?: Expr }[] }
  | { k: "expr"; e: Expr }
  | { k: "if"; c: Expr; a: Stmt; b?: Stmt }
  | { k: "while"; c: Expr; body: Stmt }
  | { k: "for"; init?: Expr; test?: Expr; step?: Expr; body: Stmt }
  | { k: "return"; e?: Expr }
  | { k: "break" }
  | { k: "continue" }
  | { k: "block"; body: Stmt[] }
  | { k: "empty" };

class Scope {
  private vars = new Map<string, JSV>();
  private parent: Scope | null;

  constructor(parent: Scope | null = null) {
    this.parent = parent;
  }

  get(name: string): JSV {
    if (this.vars.has(name)) return this.vars.get(name);
    return this.parent ? this.parent.get(name) : undefined;
  }
  has(name: string): boolean {
    if (this.vars.has(name)) return true;
    return this.parent ? this.parent.has(name) : false;
  }
  set(name: string, value: JSV): void {
    if (this.vars.has(name) || !this.parent) {
      this.vars.set(name, value);
      return;
    }
    if (this.parent.has(name)) {
      this.parent.set(name, value);
      return;
    }
    this.vars.set(name, value);
  }
  declare(name: string, value: JSV): void {
    this.vars.set(name, value);
  }
}

class ReturnSignal {
  readonly value: JSV;
  constructor(value: JSV) {
    this.value = value;
  }
}
class BreakSignal {}
class ContinueSignal {}

function isClosure(v: JSV): v is JSClosure {
  return typeof v === "object" && v !== null && !Array.isArray(v) && (v as JSObj).kind === "fn";
}

function isObj(v: JSV): v is JSObj {
  return typeof v === "object" && v !== null && !Array.isArray(v);
}

function truthy(v: JSV): boolean {
  if (v === null || v === undefined) return false;
  if (typeof v === "boolean") return v;
  if (typeof v === "number") return v !== 0 && !Number.isNaN(v);
  if (typeof v === "string") return v.length > 0;
  return true;
}

function toNum(v: JSV): number {
  if (typeof v === "number") return v;
  if (typeof v === "string") {
    const n = Number(v);
    return Number.isNaN(n) ? 0 : n;
  }
  if (typeof v === "boolean") return v ? 1 : 0;
  if (v === null) return 0;
  return Number.NaN;
}

function toStr(v: JSV): string {
  if (typeof v === "string") return v;
  if (typeof v === "number") return Number.isInteger(v) ? String(v) : String(v);
  if (typeof v === "boolean") return v ? "true" : "false";
  if (v === null) return "null";
  if (v === undefined) return "undefined";
  if (Array.isArray(v)) return v.map((x) => (x === null || x === undefined ? "" : toStr(x))).join(",");
  return "[object Object]";
}

class Interpreter {
  private src: string;
  private pos = 0;

  constructor(src: string) {
    this.src = src;
  }

  /* ---------------- lexer ---------------- */

  private static readonly PUNCT = [
    ">>>=",
    "===",
    "!==",
    "**=",
    ">>>",
    "<<=",
    ">>=",
    "...",
    "==",
    "!=",
    "<=",
    ">=",
    "&&",
    "||",
    "++",
    "--",
    "+=",
    "-=",
    "*=",
    "/=",
    "%=",
    "&=",
    "|=",
    "^=",
    "<<",
    ">>",
    "**",
  ];

  private skipSpace(): void {
    for (;;) {
      const ch = this.src[this.pos];
      if (ch === undefined) return;
      if (ch === " " || ch === "\t" || ch === "\n" || ch === "\r") {
        this.pos++;
        continue;
      }
      if (ch === "/" && this.src[this.pos + 1] === "/") {
        while (this.pos < this.src.length && this.src[this.pos] !== "\n") this.pos++;
        continue;
      }
      if (ch === "/" && this.src[this.pos + 1] === "*") {
        const end = this.src.indexOf("*/", this.pos + 2);
        this.pos = end === -1 ? this.src.length : end + 2;
        continue;
      }
      return;
    }
  }

  private peekWord(): string {
    const m = /^[A-Za-z_$][\w$]*/.exec(this.src.slice(this.pos));
    return m ? m[0] : "";
  }

  private eat(punct: string): boolean {
    this.skipSpace();
    if (this.src.startsWith(punct, this.pos)) {
      this.pos += punct.length;
      return true;
    }
    return false;
  }

  private expect(punct: string): void {
    if (!this.eat(punct)) throw new Error(`expected ${punct} at ${this.pos}`);
  }

  /* ---------------- parser ---------------- */

  parseProgram(): Stmt[] {
    const out: Stmt[] = [];
    while (this.pos < this.src.length) {
      this.skipSpace();
      if (this.pos >= this.src.length) break;
      out.push(this.parseStatement());
    }
    return out;
  }

  parseFunctionExpression(): { params: string[]; body: Stmt[] } {
    this.skipSpace();
    if (this.peekWord() === "function") this.pos += "function".length;
    this.skipSpace();
    if (this.src[this.pos] !== "(") throw new Error("expected ( for params");
    this.pos++;
    const params: string[] = [];
    for (;;) {
      this.skipSpace();
      if (this.eat(")")) break;
      const word = this.peekWord();
      if (word) {
        params.push(word);
        this.pos += word.length;
      }
      if (this.eat(",")) continue;
      if (this.eat(")")) break;
      throw new Error(`bad params at ${this.pos}`);
    }
    const body = this.parseBlockBody();
    return { params, body };
  }

  private parseBlockBody(): Stmt[] {
    this.expect("{");
    const body: Stmt[] = [];
    while (this.pos < this.src.length) {
      this.skipSpace();
      if (this.src[this.pos] === "}") {
        this.pos++;
        return body;
      }
      body.push(this.parseStatement());
    }
    throw new Error("unterminated block");
  }

  private parseStatement(): Stmt {
    this.skipSpace();
    const word = this.peekWord();
    if (word === "var" || word === "let" || word === "const") {
      this.pos += word.length;
      const decls: { name: string; init?: Expr }[] = [];
      for (;;) {
        this.skipSpace();
        const name = this.peekWord();
        if (!name) throw new Error(`bad var at ${this.pos}`);
        this.pos += name.length;
        let init: Expr | undefined;
        if (this.eat("=")) init = this.parseExpression();
        decls.push({ name, init });
        if (this.eat(",")) continue;
        break;
      }
      this.eat(";");
      return { k: "var", decls };
    }
    if (word === "return") {
      this.pos += word.length;
      this.skipSpace();
      if (this.src[this.pos] === "}" || this.src[this.pos] === ";") {
        this.eat(";");
        return { k: "return" };
      }
      const e = this.parseExpression();
      this.eat(";");
      return { k: "return", e };
    }
    if (word === "if") {
      this.pos += word.length;
      this.expect("(");
      const c = this.parseExpression();
      this.expect(")");
      const a = this.parseStatement();
      this.skipSpace();
      let b: Stmt | undefined;
      if (this.peekWord() === "else") {
        this.pos += "else".length;
        b = this.parseStatement();
      }
      return { k: "if", c, a, b };
    }
    if (word === "while") {
      this.pos += word.length;
      this.expect("(");
      const c = this.parseExpression();
      this.expect(")");
      return { k: "while", c, body: this.parseStatement() };
    }
    if (word === "for") {
      this.pos += word.length;
      this.expect("(");
      let init: Expr | undefined;
      if (!this.eat(";")) {
        if (this.peekWord() === "var" || this.peekWord() === "let") {
          this.pos += this.peekWord().length;
          const decls: { name: string; init?: Expr }[] = [];
          for (;;) {
            const name = this.peekWord();
            this.pos += name.length;
            let d: Expr | undefined;
            if (this.eat("=")) d = this.parseExpression();
            decls.push({ name, init: d });
            if (this.eat(",")) continue;
            break;
          }
          const e: Expr = {
            k: "call",
            callee: { k: "id", name: "__declare" },
            args: decls.flatMap((d) => [{ k: "str", v: d.name } as Expr, d.init ?? { k: "undef" }]),
          };
          init = e;
        } else {
          init = this.parseExpression();
        }
        this.expect(";");
      }
      let test: Expr | undefined;
      if (!this.eat(";")) {
        test = this.parseExpression();
        this.expect(";");
      }
      let step: Expr | undefined;
      if (!this.eat(")")) {
        step = this.parseExpression();
        this.expect(")");
      }
      return { k: "for", init, test, step, body: this.parseStatement() };
    }
    if (word === "break") {
      this.pos += word.length;
      this.eat(";");
      return { k: "break" };
    }
    if (word === "continue") {
      this.pos += word.length;
      this.eat(";");
      return { k: "continue" };
    }
    if (this.src[this.pos] === "{") {
      return { k: "block", body: this.parseBlockBody() };
    }
    if (this.eat(";")) return { k: "empty" };
    const e = this.parseExpression();
    this.eat(";");
    return { k: "expr", e };
  }

  parseExpression(): Expr {
    return this.parseAssign();
  }

  private parseAssign(): Expr {
    const left = this.parseConditional();
    this.skipSpace();
    for (const op of ["=", "+=", "-=", "*=", "/=", "%=", "&=", "|=", "^=", "<<=", ">>="]) {
      if (this.src.startsWith(op, this.pos)) {
        // avoid consuming "==" as "="
        if (op === "=" && this.src[this.pos + 1] === "=") continue;
        this.pos += op.length;
        const right = this.parseAssign();
        return { k: "assign", op, l: left, r: right };
      }
    }
    return left;
  }

  private parseConditional(): Expr {
    const c = this.parseBinary(0);
    this.skipSpace();
    if (this.eat("?")) {
      const a = this.parseAssign();
      this.expect(":");
      const b = this.parseAssign();
      return { k: "cond", c, a, b };
    }
    return c;
  }

  private static readonly PRECEDENCE: Record<string, number> = {
    "||": 1,
    "&&": 2,
    "|": 3,
    "^": 4,
    "&": 5,
    "==": 6,
    "!=": 6,
    "===": 6,
    "!==": 6,
    "<": 7,
    ">": 7,
    "<=": 7,
    ">=": 7,
    "<<": 8,
    ">>": 8,
    ">>>": 8,
    "+": 9,
    "-": 9,
    "*": 10,
    "/": 10,
    "%": 10,
  };

  private parseBinary(minPrec: number): Expr {
    let left = this.parseUnary();
    for (;;) {
      this.skipSpace();
      const op = this.peekOperator();
      if (!op) break;
      const prec = Interpreter.PRECEDENCE[op];
      if (prec === undefined || prec < minPrec) break;
      this.pos += op.length;
      const right = this.parseBinary(prec + 1);
      left = { k: "bin", op, l: left, r: right };
    }
    return left;
  }

  private peekOperator(): string | null {
    const rest = this.src.slice(this.pos);
    for (const op of ["||", "&&", "===", "!==", "==", "!=", "<=", ">=", ">>>", "<<", ">>", "+", "-", "*", "/", "%", "<", ">", "&", "|", "^"]) {
      if (rest.startsWith(op)) return op;
    }
    return null;
  }

  private parseUnary(): Expr {
    this.skipSpace();
    const rest = this.src.slice(this.pos);
    if (rest.startsWith("!") && !rest.startsWith("!=")) {
      this.pos++;
      return { k: "un", op: "!", e: this.parseUnary() };
    }
    if (rest.startsWith("-") && !rest.startsWith("-=")) {
      this.pos++;
      return { k: "un", op: "-", e: this.parseUnary() };
    }
    if (rest.startsWith("+") && !rest.startsWith("+=") && !rest.startsWith("++")) {
      this.pos++;
      return { k: "un", op: "+", e: this.parseUnary() };
    }
    if (rest.startsWith("++")) {
      this.pos += 2;
      return { k: "upd", op: "++", e: this.parseUnary(), prefix: true };
    }
    if (rest.startsWith("--")) {
      this.pos += 2;
      return { k: "upd", op: "--", e: this.parseUnary(), prefix: true };
    }
    return this.parsePostfix();
  }

  private parsePostfix(): Expr {
    let e = this.parseCallOrMember();
    this.skipSpace();
    const rest = this.src.slice(this.pos);
    if (rest.startsWith("++")) {
      this.pos += 2;
      return { k: "upd", op: "++", e, prefix: false };
    }
    if (rest.startsWith("--")) {
      this.pos += 2;
      return { k: "upd", op: "--", e, prefix: false };
    }
    return e;
  }

  private parseCallOrMember(): Expr {
    let e = this.parsePrimary();
    for (;;) {
      this.skipSpace();
      const ch = this.src[this.pos];
      if (ch === ".") {
        this.pos++;
        const name = this.peekWord();
        if (!name) throw new Error(`bad member at ${this.pos}`);
        this.pos += name.length;
        e = { k: "member", obj: e, prop: { k: "str", v: name }, computed: false };
        continue;
      }
      if (ch === "[") {
        this.pos++;
        const idx = this.parseExpression();
        this.expect("]");
        e = { k: "member", obj: e, prop: idx, computed: true };
        continue;
      }
      if (ch === "(") {
        this.pos++;
        const args: Expr[] = [];
        if (!this.eat(")")) {
          for (;;) {
            args.push(this.parseAssign());
            if (this.eat(",")) continue;
            this.expect(")");
            break;
          }
        }
        e = { k: "call", callee: e, args };
        continue;
      }
      return e;
    }
  }

  private parsePrimary(): Expr {
    this.skipSpace();
    const ch = this.src[this.pos];
    if (ch === undefined) throw new Error("unexpected end");

    if (ch === '"' || ch === "'") {
      const quote = ch;
      this.pos++;
      let out = "";
      while (this.pos < this.src.length) {
        const c = this.src[this.pos++];
        if (c === quote) break;
        if (c === "\\") {
          const esc = this.src[this.pos++];
          if (esc === "n") out += "\n";
          else if (esc === "t") out += "\t";
          else if (esc === "r") out += "\r";
          else if (esc === "u") {
            out += String.fromCharCode(parseInt(this.src.slice(this.pos, this.pos + 4), 16));
            this.pos += 4;
          } else if (esc === "x") {
            out += String.fromCharCode(parseInt(this.src.slice(this.pos, this.pos + 2), 16));
            this.pos += 2;
          } else out += esc ?? "";
          continue;
        }
        out += c;
      }
      return { k: "str", v: out };
    }

    if (/[0-9]/.test(ch) || (ch === "." && /[0-9]/.test(this.src[this.pos + 1] ?? ""))) {
      const m = /^(?:0[xX][0-9a-fA-F]+|\d*\.?\d+(?:[eE][+-]?\d+)?)/.exec(this.src.slice(this.pos));
      const text = m ? m[0] : "0";
      this.pos += text.length;
      return { k: "num", v: text.startsWith("0x") || text.startsWith("0X") ? parseInt(text, 16) : Number(text) };
    }

    if (ch === "(") {
      this.pos++;
      const e = this.parseExpression();
      this.expect(")");
      return e;
    }

    if (ch === "[") {
      this.pos++;
      const items: Expr[] = [];
      if (!this.eat("]")) {
        for (;;) {
          items.push(this.parseAssign());
          if (this.eat(",")) {
            if (this.eat("]")) break;
            continue;
          }
          this.expect("]");
          break;
        }
      }
      return { k: "arr", items };
    }

    if (ch === "{") {
      this.pos++;
      const props: { key: string; value: Expr }[] = [];
      if (!this.eat("}")) {
        for (;;) {
          this.skipSpace();
          const keyCh = this.src[this.pos];
          let key: string;
          if (keyCh === '"' || keyCh === "'") {
            const parsed = this.parsePrimary();
            key = parsed.k === "str" ? parsed.v : "";
          } else if (/[A-Za-z_$0-9]/.test(keyCh)) {
            const m = /^[A-Za-z_$][\w$]*|^\d+/.exec(this.src.slice(this.pos));
            key = m ? m[0] : "";
            this.pos += key.length;
          } else {
            throw new Error(`bad object key at ${this.pos}`);
          }
          let value: Expr = { k: "id", name: key };
          if (this.eat(":")) value = this.parseAssign();
          props.push({ key, value });
          if (this.eat(",")) {
            if (this.eat("}")) break;
            continue;
          }
          this.expect("}");
          break;
        }
      }
      return { k: "obj", props };
    }

    const word = this.peekWord();
    if (word) {
      if (word === "function") {
        const fn = this.parseFunctionExpression();
        return { k: "fn", params: fn.params, body: fn.body };
      }
      if (word === "true") {
        this.pos += 4;
        return { k: "bool", v: true };
      }
      if (word === "false") {
        this.pos += 5;
        return { k: "bool", v: false };
      }
      if (word === "null") {
        this.pos += 4;
        return { k: "null" };
      }
      if (word === "undefined") {
        this.pos += 9;
        return { k: "undef" };
      }
      if (word === "typeof") {
        this.pos += 6;
        const target = this.parseUnary();
        return { k: "call", callee: { k: "id", name: "__typeof" }, args: [target] };
      }
      this.pos += word.length;
      return { k: "id", name: word };
    }

    throw new Error(`unexpected token '${ch}' at ${this.pos}`);
  }

  /* ---------------- evaluator ---------------- */

  private resolveMember(obj: JSV, prop: JSV): JSV {
    const key = typeof prop === "number" ? prop : toStr(prop);
    if (Array.isArray(obj)) {
      if (key === "length") return obj.length;
      if (typeof key === "string" && /^\d+$/.test(key)) return obj[Number(key)];
      return undefined;
    }
    if (typeof obj === "string") {
      if (key === "length") return obj.length;
      if (typeof key === "string" && /^\d+$/.test(key)) return obj[Number(key)];
      return undefined;
    }
    if (isObj(obj)) return obj[String(key)];
    return undefined;
  }

  private setMember(obj: JSV, prop: JSV, value: JSV): void {
    const key = typeof prop === "number" ? prop : toStr(prop);
    if (Array.isArray(obj)) {
      if (key === "length") {
        const target = Math.max(0, Math.trunc(toNum(value)));
        obj.length = target;
        return;
      }
      obj[Number(key)] = value;
      return;
    }
    if (isObj(obj)) {
      obj[String(key)] = value;
    }
  }

  evalExpr(e: Expr, scope: Scope): JSV {
    switch (e.k) {
      case "num":
        return e.v;
      case "str":
        return e.v;
      case "bool":
        return e.v;
      case "null":
        return null;
      case "undef":
        return undefined;
      case "id":
        return scope.get(e.name);
      case "arr":
        return e.items.map((item) => this.evalExpr(item, scope));
      case "obj": {
        const out: JSObj = {};
        for (const prop of e.props) out[prop.key] = this.evalExpr(prop.value, scope);
        return out;
      }
      case "fn":
        return { kind: "fn", params: e.params, body: e.body, scope };
      case "member":
        return this.resolveMember(this.evalExpr(e.obj, scope), this.evalExpr(e.prop, scope));
      case "call": {
        if (e.callee.k === "id" && e.callee.name === "__declare") {
          for (let i = 0; i + 1 < e.args.length; i += 2) {
            const nameExpr = e.args[i];
            if (nameExpr.k !== "str") continue;
            scope.declare(nameExpr.v, this.evalExpr(e.args[i + 1], scope));
          }
          return undefined;
        }
        if (e.callee.k === "id" && e.callee.name === "__typeof") {
          return typeof this.evalExpr(e.args[0], scope);
        }
        if (e.callee.k === "member" && !e.callee.computed) {
          const recv = this.evalExpr(e.callee.obj, scope);
          const propExpr = e.callee.prop;
          const name = propExpr.k === "str" ? propExpr.v : toStr(this.evalExpr(propExpr, scope));
          const args = e.args.map((a) => this.evalExpr(a, scope));
          return this.callMethod(recv, name, args);
        }
        const fn = this.evalExpr(e.callee, scope);
        const args = e.args.map((a) => this.evalExpr(a, scope));
        return this.callValue(fn, args);
      }
      case "bin":
        return this.evalBinary(e.op, this.evalExpr(e.l, scope), this.evalExpr(e.r, scope));
      case "un": {
        const v = this.evalExpr(e.e, scope);
        if (e.op === "!") return !truthy(v);
        if (e.op === "-") return -toNum(v);
        return toNum(v);
      }
      case "cond":
        return truthy(this.evalExpr(e.c, scope)) ? this.evalExpr(e.a, scope) : this.evalExpr(e.b, scope);
      case "upd": {
        const current = this.evalExpr(e.e, scope);
        const next = toNum(current) + (e.op === "++" ? 1 : -1);
        this.assignTo(e.e, next, scope);
        return e.prefix ? next : current;
      }
      case "assign": {
        const value =
          e.op === "="
            ? this.evalExpr(e.r, scope)
            : this.evalBinary(e.op.slice(0, -1), this.evalExpr(e.l, scope), this.evalExpr(e.r, scope));
        this.assignTo(e.l, value, scope);
        return value;
      }
      default:
        return undefined;
    }
  }

  private assignTo(target: Expr, value: JSV, scope: Scope): void {
    if (target.k === "id") {
      scope.set(target.name, value);
      return;
    }
    if (target.k === "member") {
      this.setMember(this.evalExpr(target.obj, scope), this.evalExpr(target.prop, scope), value);
    }
  }

  private evalBinary(op: string, l: JSV, r: JSV): JSV {
    switch (op) {
      case "+":
        if (typeof l === "string" || typeof r === "string") return toStr(l) + toStr(r);
        return toNum(l) + toNum(r);
      case "-":
        return toNum(l) - toNum(r);
      case "*":
        return toNum(l) * toNum(r);
      case "/":
        return toNum(l) / toNum(r);
      case "%":
        return toNum(l) % toNum(r);
      case "==":
      case "===":
        return toStr(l) === toStr(r) || toNum(l) === toNum(r);
      case "!=":
      case "!==":
        return !(toStr(l) === toStr(r) || toNum(l) === toNum(r));
      case "<":
        return toNum(l) < toNum(r);
      case ">":
        return toNum(l) > toNum(r);
      case "<=":
        return toNum(l) <= toNum(r);
      case ">=":
        return toNum(l) >= toNum(r);
      case "&&":
        return truthy(l) ? r : l;
      case "||":
        return truthy(l) ? l : r;
      case "&":
        return toNum(l) & toNum(r);
      case "|":
        return toNum(l) | toNum(r);
      case "^":
        return toNum(l) ^ toNum(r);
      case "<<":
        return toNum(l) << toNum(r);
      case ">>":
        return toNum(l) >> toNum(r);
      case ">>>":
        return toNum(l) >>> toNum(r);
      default:
        return undefined;
    }
  }

  private callValue(fn: JSV, args: JSV[]): JSV {
    if (!isClosure(fn)) return undefined;
    const local = new Scope(fn.scope);
    fn.params.forEach((name, i) => local.declare(name, args[i]));
    try {
      this.execBlock(fn.body, local);
    } catch (err) {
      if (err instanceof ReturnSignal) return err.value;
      throw err;
    }
    return undefined;
  }

  private callMethod(recv: JSV, name: string, args: JSV[]): JSV {
    if (Array.isArray(recv)) {
      const arr = recv;
      switch (name) {
        case "reverse":
          arr.reverse();
          return arr;
        case "join":
          return arr.map((x) => (x === null || x === undefined ? "" : toStr(x))).join(args.length ? toStr(args[0]) : ",");
        case "splice": {
          const start = Math.trunc(toNum(args[0] ?? 0));
          const deleteCount = args.length > 1 ? Math.trunc(toNum(args[1])) : arr.length - start;
          const removed = arr.splice(start, deleteCount, ...args.slice(2));
          return removed;
        }
        case "slice":
          return arr.slice(
            args.length ? Math.trunc(toNum(args[0])) : 0,
            args.length > 1 && args[1] !== undefined ? Math.trunc(toNum(args[1])) : arr.length
          );
        case "push":
          return arr.push(...args);
        case "pop":
          return arr.pop();
        case "shift":
          return arr.shift();
        case "unshift":
          return arr.unshift(...args);
        case "indexOf":
          return arr.findIndex((x) => toStr(x) === toStr(args[0]));
        case "forEach": {
          for (let i = 0; i < arr.length; i++) this.callValue(args[0], [arr[i], i, arr]);
          return undefined;
        }
        case "map": {
          const out: JSV[] = [];
          for (let i = 0; i < arr.length; i++) out.push(this.callValue(args[0], [arr[i], i, arr]));
          return out;
        }
        case "filter": {
          const out: JSV[] = [];
          for (let i = 0; i < arr.length; i++) {
            if (truthy(this.callValue(args[0], [arr[i], i, arr]))) out.push(arr[i]);
          }
          return out;
        }
        default:
          return undefined;
      }
    }

    if (typeof recv === "string") {
      const s = recv;
      switch (name) {
        case "split":
          if (args.length === 0) return [s];
          return s.split(toStr(args[0]));
        case "charCodeAt":
          return s.charCodeAt(Math.trunc(toNum(args[0] ?? 0)));
        case "charAt":
          return s.charAt(Math.trunc(toNum(args[0] ?? 0)));
        case "indexOf":
          return s.indexOf(toStr(args[0]));
        case "slice":
          return s.slice(Math.trunc(toNum(args[0] ?? 0)), args.length > 1 ? Math.trunc(toNum(args[1])) : undefined);
        case "substring":
          return s.substring(Math.trunc(toNum(args[0] ?? 0)), args.length > 1 ? Math.trunc(toNum(args[1])) : undefined);
        case "substr":
          return s.substr(Math.trunc(toNum(args[0] ?? 0)), args.length > 1 ? Math.trunc(toNum(args[1])) : undefined);
        case "replace":
          return s.replace(toStr(args[0]), toStr(args[1]));
        case "toLowerCase":
          return s.toLowerCase();
        case "toUpperCase":
          return s.toUpperCase();
        case "concat":
          return s + args.map(toStr).join("");
        default:
          return undefined;
      }
    }

    if (isObj(recv)) {
      const member = recv[name];
      if (isClosure(member)) return this.callValue(member, args);
      if (name === "toString") return "[object Object]";
      return undefined;
    }

    if (name === "toString") return toStr(recv);
    return undefined;
  }

  /** Public entry point for running a parsed closure from outside the parser. */
  callFunction(fn: JSClosure, args: JSV[]): JSV {
    return this.callValue(fn, args);
  }

  execBlock(body: Stmt[], scope: Scope): void {
    for (const stmt of body) this.execStmt(stmt, scope);
  }

  execStmt(stmt: Stmt, scope: Scope): void {
    switch (stmt.k) {
      case "var":
        for (const decl of stmt.decls) {
          scope.declare(decl.name, decl.init ? this.evalExpr(decl.init, scope) : undefined);
        }
        return;
      case "expr":
        this.evalExpr(stmt.e, scope);
        return;
      case "if":
        if (truthy(this.evalExpr(stmt.c, scope))) this.execStmt(stmt.a, scope);
        else if (stmt.b) this.execStmt(stmt.b, scope);
        return;
      case "while": {
        let guard = 0;
        while (truthy(this.evalExpr(stmt.c, scope))) {
          if (++guard > 100000) throw new Error("loop guard");
          try {
            this.execStmt(stmt.body, scope);
          } catch (err) {
            if (err instanceof BreakSignal) break;
            if (!(err instanceof ContinueSignal)) throw err;
          }
        }
        return;
      }
      case "for": {
        const local = new Scope(scope);
        if (stmt.init) this.evalExpr(stmt.init, local);
        let guard = 0;
        for (;;) {
          if (stmt.test && !truthy(this.evalExpr(stmt.test, local))) break;
          if (++guard > 100000) throw new Error("loop guard");
          try {
            this.execStmt(stmt.body, local);
          } catch (err) {
            if (err instanceof BreakSignal) break;
            if (!(err instanceof ContinueSignal)) throw err;
          }
          if (stmt.step) this.evalExpr(stmt.step, local);
        }
        return;
      }
      case "return":
        throw new ReturnSignal(stmt.e ? this.evalExpr(stmt.e, scope) : undefined);
      case "break":
        throw new BreakSignal();
      case "continue":
        throw new ContinueSignal();
      case "block":
        this.execBlock(stmt.body, new Scope(scope));
        return;
      case "empty":
        return;
      default:
        return;
    }
  }
}

/* ------------------------------------------------------------------ */
/* Player JS: extraction + safe evaluation                             */
/* ------------------------------------------------------------------ */

interface JsFunctionCandidate {
  name: string;
  params: string[];
  bodySource: string;
  /** Root identifiers used inside the body that are not params/locals. */
  roots: string[];
}

const META_NAMES = new Set([
  "var",
  "let",
  "const",
  "function",
  "if",
  "else",
  "return",
  "while",
  "for",
  "true",
  "false",
  "null",
  "undefined",
  "typeof",
  "this",
  "new",
  "Math",
  "String",
  "Number",
  "Array",
  "Object",
]);

/** Extract `name=function(a){...}` bodies that look like a URL transform. */
function extractFunctionCandidates(source: string): JsFunctionCandidate[] {
  const out: JsFunctionCandidate[] = [];
  const header = /(?:var\s+)?([A-Za-z_$][\w$]*)\s*=\s*function\s*\(\s*([A-Za-z_$][\w$]*)\s*\)\s*\{/g;
  let match: RegExpExecArray | null;
  while ((match = header.exec(source)) !== null) {
    const bodyStart = header.lastIndex;
    const bodyEnd = matchBrace(source, bodyStart - 1);
    if (bodyEnd === -1) continue;
    const bodySource = source.slice(bodyStart, bodyEnd);
    if (!bodySource.includes('.split("")')) continue;
    if (bodySource.length > 6000) continue;

    const param = match[2];
    const locals = new Set<string>([param]);
    const localDecl = /\b(?:var|let|const)\s+([A-Za-z_$][\w$]*)/g;
    let decl: RegExpExecArray | null;
    while ((decl = localDecl.exec(bodySource)) !== null) locals.add(decl[1]);

    const roots: string[] = [];
    const ident = /([A-Za-z_$][\w$]*)\s*\./g;
    let idm: RegExpExecArray | null;
    while ((idm = ident.exec(bodySource)) !== null) {
      const name = idm[1];
      if (locals.has(name) || META_NAMES.has(name)) continue;
      if (!roots.includes(name)) roots.push(name);
    }
    out.push({ name: match[1], params: [param], bodySource, roots });
  }
  return out;
}

function matchBrace(source: string, openIndex: number): number {
  let depth = 0;
  let quote: string | null = null;
  for (let i = openIndex; i < source.length; i++) {
    const ch = source[i];
    if (quote) {
      if (ch === "\\") i++;
      else if (ch === quote) quote = null;
      continue;
    }
    if (ch === '"' || ch === "'" || ch === "`") {
      quote = ch;
      continue;
    }
    if (ch === "{") depth++;
    else if (ch === "}") {
      depth--;
      if (depth === 0) return i;
    }
  }
  return -1;
}

/** Pull `var NAME=<expr>;` definitions for the roots a candidate needs. */
function extractDefinitions(source: string, roots: string[]): { name: string; source: string }[] {
  const out: { name: string; source: string }[] = [];
  for (const root of roots) {
    const re = new RegExp(`var\\s+${root.replace(/[$]/g, "\\$")}\\s*=\\s*`, "g");
    const m = re.exec(source);
    if (!m) continue;
    const start = m.index + m[0].length;
    const first = source[start];
    let end = start;
    if (first === "{") {
      const close = matchBrace(source, start);
      if (close === -1) continue;
      end = close + 1;
    } else if (first === "f" && source.startsWith("function", start)) {
      const open = source.indexOf("{", start);
      if (open === -1) continue;
      const close = matchBrace(source, open);
      if (close === -1) continue;
      end = close + 1;
    } else {
      const semi = source.indexOf(";", start);
      if (semi === -1) continue;
      end = semi;
    }
    out.push({ name: root, source: source.slice(start, end) });
  }
  return out;
}

/** Build the environment shared by a candidate and its helpers. */
function buildEnv(
  baseSource: string,
  candidate: JsFunctionCandidate,
  extraRoots: string[] = []
): { envScope: Scope; closure: JSClosure } {
  const envScope = new Scope();
  const definitions = extractDefinitions(baseSource, [...candidate.roots, ...extraRoots]);
  // Helpers can reference further helpers; two passes is enough for player JS.
  for (let pass = 0; pass < 2; pass++) {
    for (const def of definitions) {
      try {
        const interp = new Interpreter(`var ${def.name}=${def.source};`);
        const body = interp.parseProgram();
        interp.execBlock(body, envScope);
      } catch {
        // helper that uses syntax we do not model: skip it
      }
    }
  }
  const fnSource = `function(${candidate.params.join(",")}){${candidate.bodySource}}`;
  const interp = new Interpreter(fnSource);
  const fn = interp.parseFunctionExpression();
  return {
    envScope,
    closure: { kind: "fn", params: fn.params, body: fn.body, scope: envScope },
  };
}

export interface SolvedUrl {
  url: string;
  nApplied: boolean;
  nValue: string | null;
  sigApplied: boolean;
}

/** Runs a compiled transform on one input string. */
function interpreterStringResult(fn: JSClosure, input: string): string | null {
  try {
    const interp = new Interpreter("0");
    const out = interp.callFunction(fn, [input]);
    return typeof out === "string" ? out : null;
  } catch {
    return null;
  }
}

export interface PlayerJsBundle {
  url: string;
  source: string;
}

const PLAYER_JS_VARIANTS = ["player_ias.vflset/en_US/base.js", "player_es6.vflset/en_US/base.js", "player_es6_tcl.vflset/en_US/base.js"];

/**
 * Download a player JS bundle. `jsUrl` is the one the player response gave us;
 * the IAS variant is tried first because it still ships the classic
 * `a.split("")` transform functions on most builds.
 */
export async function loadPlayerJs(jsUrl: string, playerId: string): Promise<PlayerJsBundle | null> {
  const cacheKey = `https://ytm-cache.internal/player-js/${playerId || "unknown"}`;
  const cached = await cacheGetText(cacheKey);
  if (cached) return { url: cacheKey, source: cached };

  const candidates: string[] = [];
  if (playerId) {
    for (const variant of PLAYER_JS_VARIANTS) {
      candidates.push(`${WATCH_ORIGIN}/s/player/${playerId}/${variant}`);
    }
  }
  if (jsUrl) candidates.push(jsUrl);

  for (const url of candidates) {
    try {
      const res = await fetch(url, { headers: { "User-Agent": BROWSER_UA } });
      if (!res.ok) continue;
      const source = await res.text();
      if (source.length < 1000) continue;
      await cachePutText(cacheKey, source, 21600);
      return { url, source };
    } catch {
      // try next variant
    }
  }
  return null;
}

interface NsolverResult {
  solve: (input: string) => string | null;
  source: string;
}

/**
 * Locate and compile the `n` / signature transform from player JS.
 * Returns null when the build is obfuscated past recognition (measured on
 * player `b6fad11a`: zero `a.split("")` transform functions remain).
 */
export function compileUrlTransform(playerJs: string): NsolverResult | null {
  const candidates = extractFunctionCandidates(playerJs);
  if (candidates.length === 0) return null;

  for (const candidate of candidates) {
    let built: { closure: JSClosure } | null = null;
    try {
      built = buildEnv(playerJs, candidate);
    } catch {
      built = null;
    }
    if (!built) continue;
    const closure = built.closure;
    const probe = interpreterStringResult(closure, "abcdefghijklmnop");
    if (!probe || probe === "abcdefghijklmnop") continue;
    return {
      solve: (input: string) => interpreterStringResult(closure, input),
      source: `${candidate.name}(${candidate.params.join(",")})`,
    };
  }
  return null;
}

export interface TransformDiagnostics {
  nPresent: boolean;
  nSolved: boolean | null;
  sigCipherPresent: boolean;
  sigSolved: boolean | null;
  jsUrl: string | null;
  transformName: string | null;
  note: string;
}

/** Apply `n` and/or `signatureCipher` to a format URL. */
export async function finalizeFormatUrl(
  rawUrl: string | null,
  signatureCipher: string | null,
  jsUrl: string,
  playerId: string
): Promise<{ url: string | null; diag: TransformDiagnostics }> {
  const diag: TransformDiagnostics = {
    nPresent: false,
    nSolved: null,
    sigCipherPresent: Boolean(signatureCipher),
    sigSolved: null,
    jsUrl: jsUrl || null,
    transformName: null,
    note: "",
  };

  let url = rawUrl;
  if (!url && signatureCipher) {
    const params = new URLSearchParams(signatureCipher);
    const base = params.get("url");
    const sig = params.get("s");
    const sigParam = params.get("sp") || "signature";
    if (!base || !sig) {
      diag.note = "signatureCipher missing url/s";
      return { url: null, diag };
    }
    url = base;
    diag.sigSolved = false;

    const bundle = await loadPlayerJs(jsUrl, playerId);
    const transform = bundle ? compileUrlTransform(bundle.source) : null;
    if (transform) {
      diag.transformName = transform.source;
      const solved = transform.solve(sig);
      if (solved) {
        const u = new URL(url);
        u.searchParams.set(sigParam, solved);
        url = u.toString();
        diag.sigSolved = true;
      }
    }
  }

  if (!url) return { url: null, diag };

  let parsed: URL;
  try {
    parsed = new URL(url);
  } catch {
    diag.note = "unparsable url";
    return { url: null, diag };
  }

  const nValue = parsed.searchParams.get("n");
  if (!nValue) return { url, diag };

  diag.nPresent = true;
  diag.nSolved = false;
  const bundle = await loadPlayerJs(jsUrl, playerId);
  if (!bundle) {
    diag.note = "player js unavailable";
    return { url, diag };
  }
  const transform = compileUrlTransform(bundle.source);
  if (!transform) {
    diag.note = "no transform function in player js (obfuscated build)";
    return { url, diag };
  }
  diag.transformName = transform.source;
  const solvedN = transform.solve(nValue);
  if (!solvedN) {
    diag.note = "transform threw";
    return { url, diag };
  }
  parsed.searchParams.set("n", solvedN);
  diag.nSolved = true;
  return { url: parsed.toString(), diag };
}

/* ------------------------------------------------------------------ */
/* Format extraction                                                   */
/* ------------------------------------------------------------------ */

export interface ExtractedFormat {
  itag: number;
  mimeType: string;
  codecs: string;
  bitrate: number;
  width: number | null;
  height: number | null;
  fps: number | null;
  contentLength: number;
  approxDurationMs: number;
  hasAudio: boolean;
  hasVideo: boolean;
  container: ContainerKind;
  audioQuality: string;
  qualityLabel: string;
  url: string;
  directHeaders: Record<string, string>;
  nPresent: boolean;
  nSolved: boolean | null;
  sigCipherPresent: boolean;
  sigSolved: boolean | null;
  client: string;
}

export interface PlayerExtraction {
  formats: ExtractedFormat[];
  client: string;
  playabilityStatus: string;
  playabilityReason: string;
  title: string;
  author: string;
  durationMs: number;
  errors: string[];
  diagnostics: TransformDiagnostics | null;
}

export function containerOf(mimeType: string): ContainerKind {
  const mime = mimeType.toLowerCase();
  if (mime.startsWith("audio/mp4") || mime.startsWith("video/mp4")) return "mp4";
  if (mime.startsWith("audio/webm") || mime.startsWith("video/webm")) return "webm";
  if (mime.startsWith("audio/mpeg")) return "mpeg";
  if (mime.startsWith("audio/ogg")) return "ogg";
  if (mime.startsWith("audio/wav")) return "wav";
  return "unknown";
}

/** Roblox `Sound` decodes these containers; everything else is measured dead. */
export function isRobloxSoundContainer(container: ContainerKind): boolean {
  return container === "mpeg" || container === "ogg" || container === "wav";
}

interface RawFormat {
  itag: number;
  mimeType: string;
  bitrate: number;
  width?: number;
  height?: number;
  fps?: number;
  contentLength?: string;
  approxDurationMs?: string;
  audioQuality?: string;
  qualityLabel?: string;
  url?: string;
  signatureCipher?: string;
  cipher?: string;
}

const MAX_CLIENT_ATTEMPTS = 5;

function collectFormats(data: unknown): RawFormat[] {
  const streaming = asObj(at(data, "streamingData"));
  if (!streaming) return [];
  const out: RawFormat[] = [];
  for (const key of ["formats", "adaptiveFormats"]) {
    for (const raw of asArr(streaming[key])) {
      const f = asObj(raw);
      if (!f) continue;
      const itag = num(f.itag);
      const mimeType = str(f.mimeType);
      if (!itag || !mimeType) continue;
      if (!str(f.url) && !str(f.signatureCipher) && !str(f.cipher)) continue;
      out.push({
        itag,
        mimeType,
        bitrate: num(f.bitrate),
        width: f.width === undefined ? undefined : num(f.width),
        height: f.height === undefined ? undefined : num(f.height),
        fps: f.fps === undefined ? undefined : num(f.fps),
        contentLength: str(f.contentLength) || undefined,
        approxDurationMs: str(f.approxDurationMs) || undefined,
        audioQuality: str(f.audioQuality) || undefined,
        qualityLabel: str(f.qualityLabel) || undefined,
        url: str(f.url) || undefined,
        signatureCipher: str(f.signatureCipher) || undefined,
        cipher: str(f.cipher) || undefined,
      });
    }
  }
  return out;
}

function codecsOf(mimeType: string): string {
  const m = /codecs="([^"]+)"/.exec(mimeType);
  return m ? m[1] : "";
}

/**
 * Resolve every playable format through the client chain.
 * Clients are tried in order; the first one that yields at least one format wins.
 */
export async function resolvePlayer(
  videoId: string,
  creds: PlayerCreds = {},
  onAttempt?: (client: string, status: string, count: number) => void
): Promise<PlayerExtraction> {
  const errors: string[] = [];
  let webContext: WebPlayerContext | null = null;

  for (const client of PLAYER_CLIENTS.slice(0, MAX_CLIENT_ATTEMPTS)) {
    try {
      if (client.needsWebContext && !webContext) {
        webContext = await readWebPlayerContext(videoId);
      }
      const context = client.build(webContext, creds);
      const headers: Record<string, string> = {
        "Content-Type": "application/json",
        "User-Agent": client.userAgent,
        Origin: WATCH_ORIGIN,
      };
      if (creds.cookie) headers["Cookie"] = creds.cookie;
      if (creds.poToken) {
        headers["X-Goog-PageId"] = "dt";
        headers["X-Goog-Visitor-Id"] = creds.poToken;
      }

      const res = await fetch(`${YT_ENDPOINT}/player?prettyPrint=false`, {
        method: "POST",
        headers,
        body: JSON.stringify({ context, videoId, contentCheckOk: true, racyCheckOk: true }),
      });
      if (!res.ok) {
        errors.push(`${client.name}: HTTP ${res.status}`);
        onAttempt?.(client.name, `HTTP ${res.status}`, 0);
        continue;
      }
      const data = (await res.json()) as unknown;
      const status = str(at(data, "playabilityStatus", "status"));
      const reason = str(at(data, "playabilityStatus", "reason"));
      const raw = collectFormats(data);
      onAttempt?.(client.name, status || "NO_STATUS", raw.length);

      if (status !== "OK" || raw.length === 0) {
        errors.push(`${client.name}: ${status || "no status"}${reason ? ` (${reason})` : ""}, ${raw.length} formats`);
        continue;
      }

      const jsUrl = str(at(data, "assets", "js")) || webContext?.jsUrl || "";
      const playerId =
        /\/s\/player\/([0-9a-f]{8})\//.exec(jsUrl)?.[1] ?? (webContext ? webContext.playerId : "");

      const formats: ExtractedFormat[] = [];
      let diagnostics: TransformDiagnostics | null = null;
      for (const f of raw) {
        const cipher = f.signatureCipher || f.cipher || null;
        const finalized = await finalizeFormatUrl(f.url ?? null, cipher, jsUrl, playerId);
        if (!diagnostics) diagnostics = finalized.diag;
        if (!finalized.url) continue;
        const container = containerOf(f.mimeType);
        formats.push({
          itag: f.itag,
          mimeType: f.mimeType.split(";")[0].trim(),
          codecs: codecsOf(f.mimeType),
          bitrate: f.bitrate,
          width: f.width ?? null,
          height: f.height ?? null,
          fps: f.fps ?? null,
          contentLength: Number(f.contentLength ?? 0),
          approxDurationMs: Number(f.approxDurationMs ?? 0),
          hasAudio: f.mimeType.includes("audio/") || Boolean(f.audioQuality),
          hasVideo: f.mimeType.includes("video/"),
          container,
          audioQuality: f.audioQuality ?? "",
          qualityLabel: f.qualityLabel ?? "",
          url: finalized.url,
          directHeaders: { "User-Agent": client.userAgent, Referer: `${WATCH_ORIGIN}/` },
          nPresent: finalized.diag.nPresent,
          nSolved: finalized.diag.nSolved,
          sigCipherPresent: finalized.diag.sigCipherPresent,
          sigSolved: finalized.diag.sigSolved,
          client: client.name,
        });
      }

      if (formats.length === 0) {
        errors.push(`${client.name}: 0 usable urls after transform`);
        continue;
      }

      return {
        formats,
        client: client.name,
        playabilityStatus: status,
        playabilityReason: reason,
        title: str(at(data, "videoDetails", "title")),
        author: str(at(data, "videoDetails", "author")),
        durationMs: num(at(data, "videoDetails", "lengthSeconds")) * 1000,
        errors,
        diagnostics,
      };
    } catch (err) {
      errors.push(`${client.name}: ${err instanceof Error ? err.message : String(err)}`);
    }
  }

  return {
    formats: [],
    client: "",
    playabilityStatus: "UNAVAILABLE",
    playabilityReason: "",
    title: "",
    author: "",
    durationMs: 0,
    errors,
    diagnostics: null,
  };
}

/* ------------------------------------------------------------------ */
/* Format selection                                                    */
/* ------------------------------------------------------------------ */

export type FormatPreference = "auto" | "m4a" | "opus" | "mp3" | "webm" | "mp4";

export interface ChosenFormat {
  format: ExtractedFormat;
  ext: string;
  container: ContainerKind;
  /** True when Roblox `Sound` can decode this container unassisted. */
  robloxPlayable: boolean;
}

const AUDIO_ITAGS = [140, 139, 251, 250, 249, 141, 172, 171];
const VIDEO_ITAGS = [18, 22, 137, 136, 135, 299, 248, 247, 244];

function rankAudio(f: ExtractedFormat): number {
  const idx = AUDIO_ITAGS.indexOf(f.itag);
  if (idx >= 0) return idx;
  return 100 + (f.container === "mp4" ? 0 : 10);
}

export function extFor(f: ExtractedFormat): string {
  switch (f.container) {
    case "mp4":
      return f.hasVideo ? "mp4" : "m4a";
    case "webm":
      return f.hasVideo ? "webm" : "webm";
    case "mpeg":
      return "mp3";
    case "ogg":
      return "ogg";
    case "wav":
      return "wav";
    default:
      return "bin";
  }
}

/**
 * Deterministic choice. `format` may be an itag or a family name.
 * Audio order: m4a (140/139) -> opus (251/250/249) -> anything else, because
 * AAC-in-MP4 is the only YouTube audio container a remux path can build on.
 */
export function chooseFormat(
  formats: ExtractedFormat[],
  mode: "audio" | "video",
  preferred: FormatPreference = "auto",
  itag?: number
): ChosenFormat | null {
  if (formats.length === 0) return null;
  const wrap = (f: ExtractedFormat): ChosenFormat => {
    const ext = extFor(f);
    return { format: f, ext, container: f.container, robloxPlayable: isRobloxSoundContainer(f.container) };
  };

  if (itag) {
    const exact = formats.find((f) => f.itag === itag);
    if (exact) return wrap(exact);
  }

  const audioOnly = formats.filter((f) => f.hasAudio && !f.hasVideo);
  const muxed = formats.filter((f) => f.hasAudio && f.hasVideo);

  if (mode === "audio") {
    const byPreference = (pref: FormatPreference): ExtractedFormat[] => {
      switch (pref) {
        case "m4a":
        case "mp4":
          return formats.filter((f) => f.hasAudio && f.container === "mp4");
        case "opus":
        case "webm":
          return formats.filter((f) => f.hasAudio && f.container === "webm");
        case "mp3":
          return formats.filter((f) => f.container === "mpeg");
        default:
          return [];
      }
    };

    if (preferred !== "auto") {
      const pool = byPreference(preferred).sort((a, b) => rankAudio(a) - rankAudio(b) || b.bitrate - a.bitrate);
      if (pool.length > 0) return wrap(preferred === "m4a" || preferred === "mp4" ? (audioOnly.find((f) => f.itag === pool[0].itag) ?? pool[0]) : pool[0]);
    }

    const ranked = [...audioOnly].sort((a, b) => rankAudio(a) - rankAudio(b) || b.bitrate - a.bitrate);
    if (ranked.length > 0) return wrap(ranked[0]);
    const muxedRanked = [...muxed].sort((a, b) => (a.height ?? 0) - (b.height ?? 0));
    if (muxedRanked.length > 0) return wrap(muxedRanked[0]);
    return wrap(formats[0]);
  }

  const rankedVideo = [...muxed].sort((a, b) => (b.height ?? 0) - (a.height ?? 0));
  if (rankedVideo.length > 0) return wrap(rankedVideo[0]);
  const anyVideo = formats
    .filter((f) => f.hasVideo)
    .sort((a, b) => (b.height ?? 0) - (a.height ?? 0));
  if (anyVideo.length > 0) return wrap(anyVideo[0]);
  return wrap(formats[0]);
}

export function preferFromQuery(raw: string | null): { preference: FormatPreference; itag?: number } {
  if (!raw) return { preference: "auto" };
  const value = raw.trim().toLowerCase();
  if (/^\d+$/.test(value)) {
    const itag = Number(value);
    return { preference: "auto", itag: itag > 0 ? itag : undefined };
  }
  if (value === "m4a" || value === "aac") return { preference: "m4a" };
  if (value === "opus" || value === "webm") return { preference: "opus" };
  if (value === "mp3" || value === "mpeg") return { preference: "mp3" };
  if (value === "mp4" || value === "video") return { preference: "mp4" };
  return { preference: "auto" };
}

/** Rank of audio itags used by /formats output for client-side decisions. */
export function audioPreferenceOrder(): number[] {
  return [...AUDIO_ITAGS];
}

export function videoPreferenceOrder(): number[] {
  return [...VIDEO_ITAGS];
}
