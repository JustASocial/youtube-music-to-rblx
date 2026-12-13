export interface TrackItem {
  id: string;
  title: string;
  artist: string;
  album?: string;
  duration?: string;
  thumbnail: string;
  isVideo: boolean;
  playlistId?: string;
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

export interface SearchShelf {
  title: string;
  items: TrackItem[];
}

const YTM_ENDPOINT = "https://music.youtube.com/youtubei/v1";
const YT_ENDPOINT = "https://youtubei.googleapis.com/youtubei/v1";

const WEB_REMIX_CONTEXT = {
  client: {
    clientName: "WEB_REMIX",
    clientVersion: "1.20250101.01.00",
    hl: "en",
    gl: "US",
  },
};

export async function ytmPost(path: string, body: Record<string, unknown>): Promise<any> {
  const res = await fetch(`${YTM_ENDPOINT}/${path}?prettyPrint=false`, {
    method: "POST",
    headers: {
      "Content-Type": "application/json",
      "User-Agent":
        "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/133.0.0.0 Safari/537.36",
      Origin: "https://music.youtube.com",
      Referer: "https://music.youtube.com/",
      "X-YouTube-Client-Name": "67",
      "X-YouTube-Client-Version": "1.20250101.01.00",
    },
    body: JSON.stringify({
      context: WEB_REMIX_CONTEXT,
      ...body,
    }),
  });
  if (!res.ok) {
    throw new Error(`InnerTube ${path} HTTP ${res.status}`);
  }
  return res.json();
}

function runsText(obj: any): string {
  if (!obj) return "";
  if (typeof obj.simpleText === "string") return obj.simpleText;
  if (Array.isArray(obj.runs)) {
    return obj.runs.map((r: any) => r?.text ?? "").join("");
  }
  return "";
}

function upgradeThumbUrl(url: string): string {
  if (!url) return "";
  // Upgrade low-res w60-h60 / w120-h120 GoogleUserContent URLs to crisp 544x544
  return url.replace(/=w\d+-h\d+[^&\s]*/g, "=w544-h544-l90-rj");
}

function pickThumb(thumbnails: any[] | undefined, videoId?: string): string {
  if (Array.isArray(thumbnails) && thumbnails.length > 0) {
    const best = thumbnails[thumbnails.length - 1];
    if (best?.url) return upgradeThumbUrl(best.url);
  }
  return videoId ? `https://i.ytimg.com/vi/${videoId}/hqdefault.jpg` : "";
}

function extractVideoId(item: any): string | undefined {
  return (
    item?.playlistItemData?.videoId ||
    item?.overlay?.musicItemThumbnailOverlayRenderer?.content?.musicPlayButtonRenderer
      ?.playNavigationEndpoint?.watchEndpoint?.videoId ||
    item?.navigationEndpoint?.watchEndpoint?.videoId ||
    item?.flexColumns?.[0]?.musicResponsiveListItemFlexColumnRenderer?.text?.runs?.[0]
      ?.navigationEndpoint?.watchEndpoint?.videoId
  );
}

function parseResponsiveItem(item: any): TrackItem | null {
  if (!item) return null;
  const videoId = extractVideoId(item);
  if (!videoId || typeof videoId !== "string") return null;

  const cols = item.flexColumns || [];
  const title = runsText(cols[0]?.musicResponsiveListItemFlexColumnRenderer?.text) || "Unknown";

  const subRuns = cols[1]?.musicResponsiveListItemFlexColumnRenderer?.text?.runs || [];
  const subParts: string[] = [];
  for (const r of subRuns) {
    const t = (r?.text || "").trim();
    if (t && t !== "•" && t !== "Song" && t !== "Video") {
      subParts.push(t);
    }
  }
  const artist = subParts[0] || "Unknown Artist";
  let duration = "";
  const lastPart = subParts[subParts.length - 1] || "";
  if (/^\d+:\d{2}(:\d{2})?$/.test(lastPart)) {
    duration = lastPart;
  } else if (item.fixedColumns?.[0]?.musicResponsiveListItemFixedColumnRenderer?.text) {
    duration = runsText(item.fixedColumns[0].musicResponsiveListItemFixedColumnRenderer.text);
  }

  const thumb = pickThumb(
    item?.thumbnail?.musicThumbnailRenderer?.thumbnail?.thumbnails,
    videoId
  );

  const rawSub = runsText(cols[1]?.musicResponsiveListItemFlexColumnRenderer?.text);
  const videoType =
    item?.overlay?.musicItemThumbnailOverlayRenderer?.content?.musicPlayButtonRenderer
      ?.playNavigationEndpoint?.watchEndpoint?.watchEndpointMusicSupportedConfigs
      ?.watchEndpointMusicConfig?.musicVideoType || "";
  const isVideo =
    rawSub.includes("Video") ||
    videoType === "MUSIC_VIDEO_TYPE_OMV" ||
    videoType === "MUSIC_VIDEO_TYPE_UGC";

  return {
    id: videoId,
    title,
    artist,
    duration: duration || undefined,
    thumbnail: thumb,
    isVideo,
  };
}

function parseTwoRowItem(item: any): TrackItem | null {
  if (!item) return null;
  const videoId =
    item?.navigationEndpoint?.watchEndpoint?.videoId ||
    item?.thumbnailOverlay?.musicItemThumbnailOverlayRenderer?.content?.musicPlayButtonRenderer
      ?.playNavigationEndpoint?.watchEndpoint?.videoId;

  const playlistId =
    item?.navigationEndpoint?.watchPlaylistEndpoint?.playlistId ||
    item?.thumbnailOverlay?.musicItemThumbnailOverlayRenderer?.content?.musicPlayButtonRenderer
      ?.playNavigationEndpoint?.watchPlaylistEndpoint?.playlistId;

  if ((!videoId || typeof videoId !== "string") && !playlistId) return null;

  const title = runsText(item.title) || "Unknown";
  const subtitle = runsText(item.subtitle);
  const artist =
    subtitle
      .split("•")
      .map((s) => s.trim())
      .filter(Boolean)[0] || "YouTube Music";
  const thumb = pickThumb(
    item?.thumbnailRenderer?.musicThumbnailRenderer?.thumbnail?.thumbnails,
    videoId
  );

  const videoType =
    item?.navigationEndpoint?.watchEndpoint?.watchEndpointMusicSupportedConfigs
      ?.watchEndpointMusicConfig?.musicVideoType || "";
  const isVideo = videoType === "MUSIC_VIDEO_TYPE_OMV" || videoType === "MUSIC_VIDEO_TYPE_UGC";

  return {
    id: videoId || playlistId,
    title,
    artist,
    thumbnail: thumb,
    isVideo,
    playlistId: videoId ? undefined : playlistId,
  };
}

export async function fetchHome(browseId = "FEmusic_home", params?: string) {
  const payload: Record<string, unknown> = { browseId };
  if (params) payload.params = params;
  const data = await ytmPost("browse", payload);

  const sectionList =
    data?.contents?.singleColumnBrowseResultsRenderer?.tabs?.[0]?.tabRenderer?.content
      ?.sectionListRenderer;

  const chips: HomeChip[] = [];
  const rawChips = sectionList?.header?.chipCloudRenderer?.chips || [];
  for (const c of rawChips) {
    const r = c?.chipCloudChipRenderer;
    if (!r) continue;
    const label = runsText(r.text);
    if (!label) continue;
    chips.push({
      label,
      params: r?.navigationEndpoint?.browseEndpoint?.params,
      browseId: r?.navigationEndpoint?.browseEndpoint?.browseId,
      selected: Boolean(r.isSelected),
    });
  }

  const sections: HomeSection[] = [];
  const rawContents = sectionList?.contents || [];
  for (const entry of rawContents) {
    const carousel = entry?.musicCarouselShelfRenderer;
    if (carousel) {
      const title =
        runsText(carousel?.header?.musicCarouselShelfBasicHeaderRenderer?.title) || "Recommended";
      const items: TrackItem[] = [];
      let hasResponsive = false;
      for (const ci of carousel.contents || []) {
        if (ci.musicResponsiveListItemRenderer) {
          hasResponsive = true;
          const parsed = parseResponsiveItem(ci.musicResponsiveListItemRenderer);
          if (parsed) items.push(parsed);
        } else if (ci.musicTwoRowItemRenderer) {
          const parsed = parseTwoRowItem(ci.musicTwoRowItemRenderer);
          if (parsed && !parsed.playlistId) items.push(parsed);
        }
      }
      if (items.length > 0) {
        sections.push({
          title,
          layout: hasResponsive || title.toLowerCase().includes("quick") ? "grid" : "carousel",
          items,
        });
      }
    }

    const shelf = entry?.musicShelfRenderer;
    if (shelf) {
      const title = runsText(shelf.title) || "Tracks";
      const items: TrackItem[] = [];
      for (const si of shelf.contents || []) {
        const parsed = parseResponsiveItem(si.musicResponsiveListItemRenderer);
        if (parsed) items.push(parsed);
      }
      if (items.length > 0) {
        sections.push({ title, layout: "grid", items });
      }
    }
  }

  // Enrich Home with Quick picks / Explore tracks if FEmusic_home returned mostly mixes
  if (browseId === "FEmusic_home" && !params && sections.length < 3) {
    try {
      const charts = await fetchHome("FEmusic_explore");
      for (const s of charts.sections) {
        sections.push(s);
      }
    } catch {
      // ignore fallback error
    }
  }

  return { browseId, chips, sections };
}

export async function fetchSearch(query: string, type: "all" | "songs" | "videos" = "all") {
  const paramsMap: Record<string, string | undefined> = {
    all: undefined,
    songs: "EgWKAQIIAWoKEAMQBBAJEAoQBQ==",
    videos: "EgWKAQIQAWoKEAMQBBAJEAoQBQ==",
  };
  const body: Record<string, unknown> = { query };
  if (paramsMap[type]) body.params = paramsMap[type];

  const data = await ytmPost("search", body);
  const rawSections =
    data?.contents?.tabbedSearchResultsRenderer?.tabs?.[0]?.tabRenderer?.content
      ?.sectionListRenderer?.contents || [];

  // Flatten itemSectionRenderer wrappers
  const sections: any[] = [];
  for (const sec of rawSections) {
    if (sec?.itemSectionRenderer?.contents) {
      for (const inner of sec.itemSectionRenderer.contents) {
        sections.push(inner);
      }
    } else {
      sections.push(sec);
    }
  }

  let topResult: TrackItem | null = null;
  const shelves: SearchShelf[] = [];
  const items: TrackItem[] = [];
  const seenIds = new Set<string>();

  for (const sec of sections) {
    const card = sec?.musicCardShelfRenderer;
    if (card && !topResult) {
      const vid =
        card?.onTap?.watchEndpoint?.videoId ||
        card?.title?.runs?.[0]?.navigationEndpoint?.watchEndpoint?.videoId;
      if (vid) {
        topResult = {
          id: vid,
          title: runsText(card.title) || query,
          artist:
            runsText(card.subtitle).split("•")[1]?.trim() ||
            runsText(card.subtitle) ||
            "YouTube Music",
          thumbnail: pickThumb(
            card?.thumbnail?.musicThumbnailRenderer?.thumbnail?.thumbnails,
            vid
          ),
          isVideo: runsText(card.subtitle).includes("Video"),
        };
      }
      for (const sub of card.contents || []) {
        const parsed = parseResponsiveItem(sub.musicResponsiveListItemRenderer);
        if (parsed && !seenIds.has(parsed.id)) {
          seenIds.add(parsed.id);
          items.push(parsed);
        }
      }
    }

    const shelf = sec?.musicShelfRenderer;
    if (shelf) {
      const shelfTitle = runsText(shelf.title) || "Results";
      const shelfItems: TrackItem[] = [];
      for (const row of shelf.contents || []) {
        const parsed = parseResponsiveItem(row.musicResponsiveListItemRenderer);
        if (parsed) {
          if (type === "songs" && parsed.isVideo) continue;
          if (type === "videos" && !parsed.isVideo) continue;
          shelfItems.push(parsed);
          if (!seenIds.has(parsed.id)) {
            seenIds.add(parsed.id);
            items.push(parsed);
          }
        }
      }
      if (shelfItems.length > 0) {
        shelves.push({ title: shelfTitle, items: shelfItems });
      }
    }
  }

  // If 'all' returned only Top result without Songs/Videos shelves, fetch Songs & Videos in parallel
  if (type === "all" && shelves.length === 0) {
    const [songsRes, videosRes] = await Promise.all([
      fetchSearch(query, "songs").catch(() => null),
      fetchSearch(query, "videos").catch(() => null),
    ]);
    if (songsRes && songsRes.items.length > 0) {
      shelves.push({ title: "Songs", items: songsRes.items.slice(0, 15) });
      for (const it of songsRes.items) {
        if (!seenIds.has(it.id)) {
          seenIds.add(it.id);
          items.push(it);
        }
      }
    }
    if (videosRes && videosRes.items.length > 0) {
      shelves.push({ title: "Videos", items: videosRes.items.slice(0, 10) });
      for (const it of videosRes.items) {
        if (!seenIds.has(it.id)) {
          seenIds.add(it.id);
          items.push(it);
        }
      }
    }
  }

  return { query, type, topResult, shelves, items };
}

export async function fetchNextAndLyrics(videoId: string) {
  const data = await ytmPost("next", { videoId, isAudioOnly: true });
  const tabs =
    data?.contents?.singleColumnMusicWatchNextResultsRenderer?.tabbedRenderer
      ?.watchNextTabbedResultsRenderer?.tabs || [];

  const upNext: TrackItem[] = [];
  let lyricsBrowseId: string | undefined;
  let relatedBrowseId: string | undefined;

  for (const t of tabs) {
    const tr = t?.tabRenderer;
    if (!tr) continue;
    const queue =
      tr?.content?.musicQueueRenderer?.content?.playlistPanelRenderer?.contents;
    if (Array.isArray(queue)) {
      for (const q of queue) {
        const v = q?.playlistPanelVideoRenderer;
        if (!v?.videoId) continue;
        upNext.push({
          id: v.videoId,
          title: runsText(v.title) || "Unknown",
          artist: runsText(v.shortBylineText) || "Unknown Artist",
          duration: runsText(v.lengthText) || undefined,
          thumbnail: pickThumb(v?.thumbnail?.thumbnails, v.videoId),
          isVideo: false,
        });
      }
    }

    const bid = tr?.endpoint?.browseEndpoint?.browseId;
    if (typeof bid === "string") {
      if (bid.startsWith("MPLYt")) lyricsBrowseId = bid;
      else if (bid.startsWith("MPTRt")) relatedBrowseId = bid;
    }
  }

  return { upNext, lyricsBrowseId, relatedBrowseId };
}

export async function fetchLyrics(videoId: string) {
  const { lyricsBrowseId } = await fetchNextAndLyrics(videoId);
  if (!lyricsBrowseId) {
    return { id: videoId, available: false, lyrics: null, source: null };
  }
  const data = await ytmPost("browse", { browseId: lyricsBrowseId });
  const shelf =
    data?.contents?.sectionListRenderer?.contents?.[0]?.musicDescriptionShelfRenderer;
  const lyrics = runsText(shelf?.description);
  const source = runsText(shelf?.footer) || null;
  return {
    id: videoId,
    available: Boolean(lyrics),
    lyrics: lyrics || null,
    source,
  };
}

export async function fetchRelated(videoId: string) {
  const { upNext, relatedBrowseId } = await fetchNextAndLyrics(videoId);
  const related: TrackItem[] = [];

  if (relatedBrowseId) {
    try {
      const data = await ytmPost("browse", { browseId: relatedBrowseId });
      const contents = data?.contents?.sectionListRenderer?.contents || [];
      for (const c of contents) {
        const carousel = c?.musicCarouselShelfRenderer;
        if (carousel) {
          for (const item of carousel.contents || []) {
            const p =
              parseResponsiveItem(item.musicResponsiveListItemRenderer) ||
              parseTwoRowItem(item.musicTwoRowItemRenderer);
            if (p) related.push(p);
          }
        }
      }
    } catch {
      // ignore optional related browse errors
    }
  }

  return { id: videoId, upNext, related };
}

interface PlayerClientConfig {
  name: string;
  userAgent: string;
  context: Record<string, unknown>;
}

const PLAYER_CLIENTS: PlayerClientConfig[] = [
  {
    name: "IOS",
    userAgent: "com.google.ios.youtube/20.10.4 (iPhone16,2; U; CPU iOS 18_3_1 like Mac OS X;)",
    context: {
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
    },
  },
  {
    name: "ANDROID_VR",
    userAgent:
      "com.google.android.apps.youtube.vr.oculus/1.60.19 (Linux; U; Android 12L; eureka-user Build/SQ3A.220605.009.A1) gzip",
    context: {
      client: {
        clientName: "ANDROID_VR",
        clientVersion: "1.60.19",
        androidSdkVersion: 32,
        osName: "Android",
        osVersion: "12L",
        hl: "en",
        gl: "US",
      },
    },
  },
  {
    name: "ANDROID_MUSIC",
    userAgent:
      "com.google.android.apps.youtube.music/7.29.52 (Linux; U; Android 14; en_US; Pixel 8 Pro Build/AP2A.240805.005) gzip",
    context: {
      client: {
        clientName: "ANDROID_MUSIC",
        clientVersion: "7.29.52",
        androidSdkVersion: 34,
        osName: "Android",
        osVersion: "14",
        hl: "en",
        gl: "US",
      },
    },
  },
  {
    name: "WEB_EMBEDDED_PLAYER",
    userAgent: "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36",
    context: {
      client: {
        clientName: "WEB_EMBEDDED_PLAYER",
        clientVersion: "1.20250101.01.00",
        hl: "en",
        gl: "US",
      },
      thirdParty: {
        embedUrl: "https://www.youtube.com/",
      },
    },
  },
];

export interface ResolvedFormat {
  url: string;
  mimeType: string;
  ext: string;
  itag: number;
  bitrate: number;
  durationMs: number;
  client: string;
  hasAudio: boolean;
  hasVideo: boolean;
}

export async function resolveMediaFormat(
  videoId: string,
  mode: "audio" | "video"
): Promise<{ format: ResolvedFormat | null; errors: string[] }> {
  const errors: string[] = [];

  for (const client of PLAYER_CLIENTS) {
    try {
      const res = await fetch(`${YT_ENDPOINT}/player?prettyPrint=false`, {
        method: "POST",
        headers: {
          "Content-Type": "application/json",
          "User-Agent": client.userAgent,
        },
        body: JSON.stringify({
          context: client.context,
          videoId,
          contentCheckOk: true,
          racyCheckOk: true,
        }),
      });
      if (!res.ok) {
        errors.push(`${client.name}: HTTP ${res.status}`);
        continue;
      }
      const data: any = await res.json();
      const status = data?.playabilityStatus?.status;
      if (status !== "OK" && status !== "LIVE_STREAM_OFFLINE") {
        errors.push(`${client.name}: ${status} (${data?.playabilityStatus?.reason || "no reason"})`);
        continue;
      }

      const streaming = data?.streamingData;
      if (!streaming) {
        errors.push(`${client.name}: no streamingData`);
        continue;
      }

      const allFormats: any[] = [
        ...(streaming.formats || []),
        ...(streaming.adaptiveFormats || []),
      ].filter((f) => typeof f?.url === "string" && f.url.length > 0);

      if (allFormats.length === 0) {
        errors.push(`${client.name}: 0 direct-url formats`);
        continue;
      }

      const durationMs = Number(data?.videoDetails?.lengthSeconds || 0) * 1000;

      if (mode === "video") {
        const muxedMp4 = allFormats
          .filter(
            (f) =>
              f.mimeType?.includes("video/mp4") &&
              f.audioQuality &&
              f.mimeType?.includes("avc1")
          )
          .sort((a, b) => (b.height || 0) - (a.height || 0));

        const webmVideo = allFormats
          .filter((f) => f.mimeType?.includes("video/webm") && f.audioQuality)
          .sort((a, b) => (b.height || 0) - (a.height || 0));

        const chosen =
          muxedMp4[0] ||
          webmVideo[0] ||
          allFormats.find((f) => f.mimeType?.includes("video/mp4"));
        if (chosen) {
          const isWebm = chosen.mimeType?.includes("webm");
          return {
            format: {
              url: chosen.url,
              mimeType: chosen.mimeType.split(";")[0],
              ext: isWebm ? "webm" : "mp4",
              itag: chosen.itag,
              bitrate: chosen.bitrate || 0,
              durationMs: Number(chosen.approxDurationMs || durationMs),
              client: client.name,
              hasAudio: true,
              hasVideo: true,
            },
            errors,
          };
        }
      }

      const audioMp4 = allFormats
        .filter((f) => f.mimeType?.startsWith("audio/mp4"))
        .sort((a, b) => (b.bitrate || 0) - (a.bitrate || 0));
      const audioWebm = allFormats
        .filter((f) => f.mimeType?.startsWith("audio/webm"))
        .sort((a, b) => (b.bitrate || 0) - (a.bitrate || 0));
      const muxedMp4 = allFormats
        .filter((f) => f.mimeType?.startsWith("video/mp4") && f.audioQuality)
        .sort((a, b) => (a.bitrate || 0) - (b.bitrate || 0));

      const chosen = audioMp4[0] || muxedMp4[0] || audioWebm[0];
      if (chosen) {
        const mime = chosen.mimeType.split(";")[0];
        const ext = mime.includes("webm")
          ? "webm"
          : mime.includes("audio/mp4")
          ? "m4a"
          : "mp4";
        return {
          format: {
            url: chosen.url,
            mimeType: mime,
            ext,
            itag: chosen.itag,
            bitrate: chosen.bitrate || 0,
            durationMs: Number(chosen.approxDurationMs || durationMs),
            client: client.name,
            hasAudio: true,
            hasVideo: mime.startsWith("video/"),
          },
          errors,
        };
      }
    } catch (e: any) {
      errors.push(`${client.name}: ${e?.message || "err"}`);
    }
  }
  return { format: null, errors };
}
