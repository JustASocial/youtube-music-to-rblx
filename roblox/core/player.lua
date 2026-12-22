local SoundService = game:GetService("SoundService")
local Config = require("core/config")
local Http = require("core/http")
local Storage = require("core/storage")
local Theme = require("ui/theme")
local Scheduler = require("core/scheduler")

local Player = {}

Player.data = nil
Player.queue = {}
Player.queueIndex = 0
Player.currentTrack = nil
Player.mode = "audio" -- "audio" | "visualize"
Player.isPlaying = false
Player.isLoading = false
Player.downloadingTrackId = nil
Player.downloadProgress = nil
Player.pendingTrack = nil
Player.duration = 0
Player.position = 0

Player.sound = nil
Player.videoFrame = nil

Player._listeners = {
	track = {},
	state = {},
	time = {},
	toast = {},
	ambient = {},
	queue = {},
	library = {},
	cache = {},
	theme = {},
	download = {},
	telemetry = {},
}
Player._generation = 0

local assetCache = {}
local assetClock = 0
local thumbQueue = {}
local thumbActive = 0
local thumbInFlight = {}
local activeDownloads = {}
local activeDownloadTracks = {}
local prefetchActive = {}
local prefetchFailures = {}
local prefetchRetryAt = {}
local lastPrefetchCheckAt = 0

local function cachedAsset(id)
	local entry = assetCache[id]
	if not entry then return nil end
	assetClock += 1
	entry.used = assetClock
	return entry.asset
end

local function cacheAsset(id, asset)
	assetClock += 1
	assetCache[id] = { asset = asset, used = assetClock }
	local count, oldestId, oldestUse = 0, nil, math.huge
	for key, entry in pairs(assetCache) do
		count += 1
		if entry.used < oldestUse then oldestId, oldestUse = key, entry.used end
	end
	if count > 400 and oldestId then assetCache[oldestId] = nil end
end

function Player.on(event, fn)
	if Player._listeners[event] then
		table.insert(Player._listeners[event], fn)
	end
end

local function emit(event, ...)
	local list = Player._listeners[event]
	if not list then
		return
	end
	if event == "time" then
		for _, fn in ipairs(list) do
			pcall(fn, ...)
		end
		return
	end
	for _, fn in ipairs(list) do
		task.spawn(fn, ...)
	end
end

local function playerClockStep()
	if not Player.sound or not Player.isPlaying then return false end
	local now = os.clock()
	if now - lastPrefetchCheckAt >= 1.5 then
		lastPrefetchCheckAt = now
		Player.prefetchNext()
	end
	if Player.mode == "video" and Player.videoFrame and Player.videoFrame.Visible then
		Player.position = Player.videoFrame.TimePosition
		local length = Player.videoFrame.TimeLength
		if length and length > 0 then Player.duration = length end
	elseif Player.sound.IsLoaded then
		Player.position = Player.sound.TimePosition
		if Player.sound.TimeLength > 0 then Player.duration = Player.sound.TimeLength end
	end
	emit("time", Player.position, Player.duration, math.floor(Player.position))
	return true
end

local function startPlayerClock()
	Scheduler.add("player-clock", playerClockStep, 1 / 20)
end

function Player.init()
	Player._generation += 1
	for _, listeners in pairs(Player._listeners) do table.clear(listeners) end
	Scheduler.clear()
	Player.data = Storage.loadData()

	local old = SoundService:FindFirstChild("YTM_Audio")
	if old then
		old:Destroy()
	end

	local snd = Instance.new("Sound")
	snd.Name = "YTM_Audio"
	snd.Volume = Player.data.settings.muted and 0 or (Player.data.settings.volume or 0.75)
	snd.Looped = false
	snd.Parent = SoundService
	Player.sound = snd

	snd.Ended:Connect(function()
		if Player.mode == "audio" then
			Player.handleEnded()
		end
	end)

end

function Player.destroy()
	Scheduler.remove("player-clock")
	if Player.sound then
		Player.sound:Stop()
		Player.sound:Destroy()
		Player.sound = nil
	end
end

function Player.setVideoFrame(vf)
	Player.videoFrame = vf
	if vf then
		vf.Ended:Connect(function()
			if Player.mode == "video" then
				Player.handleEnded()
			end
		end)
	end
end

function Player.handleEnded()
	local rep = Player.data.settings.repeatMode
	if rep == "one" and Player.currentTrack then
		Player.seek(0)
		if Player.mode == "video" and Player.videoFrame then
			Player.videoFrame:Play()
		elseif Player.sound then
			Player.sound:Play()
		end
		return
	end
	Player.next()
end

local function processThumbQueue()
	while thumbActive < 3 and #thumbQueue > 0 do
		local job = table.remove(thumbQueue, 1)
		thumbActive = thumbActive + 1
		task.spawn(function()
			local id = job.id
			local path = string.format("%s/%s.jpg", Config.THUMBS_DIR, id)
			local asset = cachedAsset(id)
			if not asset and Storage.fileExists(path) then
				asset = Storage.getAsset(path)
			end
			if not asset then
				local reqUrl = string.format(
					"%s/thumb?id=%s",
					Config.WORKER_URL,
					Http.urlEncode(id)
				)
				if job.url and job.url ~= "" then
					reqUrl = reqUrl .. "&url=" .. Http.urlEncode(job.url)
				end
				local bytes = Http.getBytes(reqUrl)
				if bytes and #bytes > 128 then
					if Storage.writeFile(path, bytes) then
						asset = Storage.getAsset(path)
					end
				end
			end
			if asset then cacheAsset(id, asset) end
			for _, label in ipairs(job.labels) do
				if asset and label and label.Parent then label.Image = asset end
			end
			thumbInFlight[id] = nil
			thumbActive = thumbActive - 1
			processThumbQueue()
		end)
	end
end

function Player.loadThumb(id, url, imageLabel, aspectRatio)
	if not id or not imageLabel then
		return
	end
	imageLabel.ScaleType = Enum.ScaleType.Crop
	local aspect = imageLabel:FindFirstChild("ArtworkAspect")
	if not aspect then
		aspect = Instance.new("UIAspectRatioConstraint")
		aspect.Name = "ArtworkAspect"
		aspect.Parent = imageLabel
	end
	aspect.AspectRatio = tonumber(aspectRatio) or 1
	local asset = cachedAsset(id)
	if asset then
		imageLabel.Image = asset
		return
	end
	local pending = thumbInFlight[id]
	if pending then
		table.insert(pending.labels, imageLabel)
		return
	end
	local path = string.format("%s/%s.jpg", Config.THUMBS_DIR, id)
	if Storage.fileExists(path) then
		asset = Storage.getAsset(path)
		if asset then
			cacheAsset(id, asset)
			imageLabel.Image = asset
			return
		end
	end
	local job = { id = id, url = url, labels = { imageLabel } }
	thumbInFlight[id] = job
	if #thumbQueue >= 250 then
		local dropped = table.remove(thumbQueue, 1)
		if dropped then thumbInFlight[dropped.id] = nil end
	end
	table.insert(thumbQueue, job)
	processThumbQueue()
end

local function safeFileName(str)
	return (str or "track"):gsub('[\\/:*?"<>|]', "_"):sub(1, 64)
end

-- Roblox `Sound` decodes MP3, OGG-Vorbis and WAV only. AAC (m4a/mp4) and
-- Opus-in-WebM load with TimeLength == 0, so they are never worth mounting.
local PLAYABLE_EXTS = { mp3 = true, ogg = true, wav = true }

function Player.sniffAudio(bytes)
	if type(bytes) ~= "string" or #bytes < 16 then
		return nil
	end
	local b1, b2, b3, b4 = string.byte(bytes, 1, 4)
	if b1 == 0x49 and b2 == 0x44 and b3 == 0x33 then
		return "mp3" -- "ID3"
	end
	if b1 == 0xFF and b2 and bit32.band(b2, 0xE0) == 0xE0 then
		return "mp3" -- MPEG frame sync
	end
	if b1 == 0x4F and b2 == 0x67 and b3 == 0x67 and b4 == 0x53 then
		return "ogg" -- "OggS"
	end
	if b1 == 0x52 and b2 == 0x49 and b3 == 0x46 and b4 == 0x46 then
		return "wav" -- "RIFF"
	end
	return nil
end

local verifiedMediaPaths = {}
local downloadedIdCache = {}

local function sniffFile(path)
	if verifiedMediaPaths[path] then
		return true
	end
	local head = Storage.readFile(path)
	if type(head) ~= "string" then
		return nil
	end
	local kind = Player.sniffAudio(head:sub(1, 32))
	if kind then
		verifiedMediaPaths[path] = kind
	end
	return kind
end

function Player.isDownloaded(id)
	if not id then
		return false
	end
	if Player.data and Player.data.downloadsMeta and Player.data.downloadsMeta[id] then
		return true
	end
	local cached = downloadedIdCache[id]
	if cached ~= nil then
		return cached
	end
	for _, ext in ipairs({ "mp3", "ogg", "wav" }) do
		if Storage.fileExists(string.format("%s/%s.%s", Config.MUSICS_DIR, id, ext)) then
			downloadedIdCache[id] = true
			return true
		end
	end
	downloadedIdCache[id] = false
	return false
end

local function findCachedMedia(id)
	for _, dir in ipairs({ Config.MUSICS_DIR, Config.VIDEOS_DIR, Config.MEDIA_DIR }) do
		for ext in pairs(PLAYABLE_EXTS) do
			local p = string.format("%s/%s.%s", dir, id, ext)
			if Storage.fileExists(p) then
				return p, ext
			end
		end
	end
	return nil, nil
end

-- Fetches a Roblox-decodable MP3 through the Worker (`/transcode`). The Worker
-- forwards to a free Render service that can cold-start in ~50s, so 502/503
-- answers are retried while the UI shows a "Waking audio server..." toast.
local IOS_UA = "com.google.ios.youtube/20.10.4 (iPhone16,2; U; CPU iOS 18_3_1 like Mac OS X;)"
local VR_UA = "com.google.android.apps.youtube.vr.oculus/1.60.19 (Linux; U; Android 12L; eureka-user Build/SQ3A.220605.009.A1) gzip"
local VISIONOS_UA = "Mozilla/5.0 (Macintosh; Intel Mac OS X 15_7_3) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/26.0 Safari/605.1.15"
local DESKTOP_UA = "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/157.0.0.0 Safari/537.36"

local cachedVisitorData = nil
local function getVisitorData(videoId, forceRefresh)
	if cachedVisitorData and not forceRefresh then
		return cachedVisitorData
	end
	local res = Http.requestAsync({
		Url = "https://www.youtube.com/embed/" .. Http.urlEncode(videoId),
		Method = "GET",
		Headers = {
			["User-Agent"] = VISIONOS_UA,
		},
	})
	local body = res and (res.Body or res.body) or ""
	local vd = body:match('"visitorData"%s*:%s*"([^"]+)"') or body:match('"VISITOR_DATA"%s*:%s*"([^"]+)"')
	if vd and #vd > 8 then
		cachedVisitorData = vd
	end
	return cachedVisitorData
end

local function pickAudioFormat(data)
	local streaming = data and data.streamingData
	if not streaming then
		return nil
	end
	local candidates = {}
	for _, list in ipairs({ streaming.adaptiveFormats or {}, streaming.formats or {} }) do
		for _, fmt in ipairs(list) do
			if type(fmt.url) == "string" and fmt.url ~= "" then
				if string.sub(tostring(fmt.mimeType or ""), 1, 6) == "audio/" then
					table.insert(candidates, fmt)
				end
			end
		end
	end
	if #candidates == 0 then
		return nil
	end
	-- Prefer itag 140 (AAC m4a ~128k: compact, fast download, lossless range seeking).
	for _, fmt in ipairs(candidates) do
		if tonumber(fmt.itag) == 140 then
			return fmt
		end
	end
	table.sort(candidates, function(a, b)
		return (tonumber(a.contentLength) or math.huge) < (tonumber(b.contentLength) or math.huge)
	end)
	return candidates[1]
end

local function resolveVisionOS(id, visitorData)
	local hdrs = {
		["Content-Type"] = "application/json",
		["User-Agent"] = VISIONOS_UA,
		["Origin"] = "https://www.youtube.com",
		["X-Youtube-Client-Name"] = "101",
		["X-Youtube-Client-Version"] = "1.02",
		["Cookie"] = "PREF=hl=en&tz=UTC; SOCS=CAI",
	}
	if visitorData then
		hdrs["X-Goog-Visitor-Id"] = visitorData
	end
	local payload = Http.jsonEncode({
		context = {
			client = {
				clientName = "VISIONOS",
				clientVersion = "1.02",
				deviceMake = "Apple",
				deviceModel = "RealityDevice17,1",
				userAgent = VISIONOS_UA,
				osName = "visionOS",
				osVersion = "26.5.23O471",
				hl = "en",
				timeZone = "UTC",
				utcOffsetMinutes = 0,
			},
		},
		videoId = id,
		playbackContext = { contentPlaybackContext = { html5Preference = "HTML5_PREF_WANTS" } },
		contentCheckOk = true,
		racyCheckOk = true,
	})
	local res = Http.requestAsync({
		Url = "https://www.youtube.com/youtubei/v1/player?prettyPrint=false",
		Method = "POST",
		Headers = hdrs,
		Body = payload,
	})
	local data = res and Http.jsonDecode(res.Body or res.body) or nil
	return data
end

local RESOLVE_FALLBACKS = {
	{
		ua = VR_UA,
		client = {
			clientName = "ANDROID_VR",
			clientVersion = "1.60.19",
			androidSdkVersion = 32,
			osName = "Android",
			osVersion = "12L",
			hl = "en",
			gl = "US",
		},
	},
	{
		ua = IOS_UA,
		client = {
			clientName = "IOS",
			clientVersion = "20.10.4",
			deviceMake = "Apple",
			deviceModel = "iPhone16,2",
			osName = "iOS",
			osVersion = "18.3.1.22D72",
			hl = "en",
			gl = "US",
		},
	},
}

local function resolveAudioSource(id)
	local winnerUrl, winnerUa, winnerLen = nil, nil, nil
	local pending = 2

	-- Race 1: ANDROID_VR (full unthrottled >1MB audio downloads when allowed)
	task.spawn(function()
		local cfg = RESOLVE_FALLBACKS[1]
		local payload = Http.jsonEncode({
			context = { client = cfg.client },
			videoId = id,
			contentCheckOk = true,
			racyCheckOk = true,
		})
		local res = Http.requestAsync({
			Url = "https://youtubei.googleapis.com/youtubei/v1/player?prettyPrint=false",
			Method = "POST",
			Headers = { ["Content-Type"] = "application/json", ["User-Agent"] = cfg.ua },
			Body = payload,
		})
		if res and not winnerUrl then
			local data = Http.jsonDecode(res.Body or res.body)
			if data and (not data.playabilityStatus or data.playabilityStatus.status == "OK") then
				local fmt = pickAudioFormat(data)
				if fmt then
					winnerUrl, winnerUa, winnerLen = fmt.url, cfg.ua, tonumber(fmt.contentLength)
				end
			end
		end
		pending = pending - 1
	end)

	-- Race 2: VISIONOS with visitorData
	task.spawn(function()
		for refreshPass = 1, 2 do
			if winnerUrl then break end
			local vd = getVisitorData(id, refreshPass == 2)
			if winnerUrl then break end
			local vData = resolveVisionOS(id, vd)
			local status = vData and vData.playabilityStatus and vData.playabilityStatus.status
			if vData and (not vData.playabilityStatus or status == "OK") then
				local fmt = pickAudioFormat(vData)
				if fmt and not winnerUrl then
					winnerUrl, winnerUa, winnerLen = fmt.url, VISIONOS_UA, tonumber(fmt.contentLength)
					break
				end
			end
			if refreshPass == 1 and status ~= "LOGIN_REQUIRED" then
				break
			end
		end
		pending = pending - 1
	end)

	while pending > 0 and not winnerUrl do
		task.wait(0.02)
	end
	if winnerUrl then
		return winnerUrl, winnerUa, winnerLen
	end

	-- Fallback: IOS -> WEB_EMBEDDED_PLAYER
	for _, cfg in ipairs({
		RESOLVE_FALLBACKS[2],
		{
			ua = DESKTOP_UA,
			client = {
				clientName = "WEB_EMBEDDED_PLAYER",
				clientVersion = "1.20250101.01.00",
				hl = "en",
				gl = "US",
			},
			thirdParty = { embedUrl = "https://www.youtube.com/" },
		},
	}) do
		if cfg then
			local payload = Http.jsonEncode({
				context = { client = cfg.client, thirdParty = cfg.thirdParty },
				videoId = id,
				contentCheckOk = true,
				racyCheckOk = true,
			})
			local res = Http.requestAsync({
				Url = "https://youtubei.googleapis.com/youtubei/v1/player?prettyPrint=false",
				Method = "POST",
				Headers = { ["Content-Type"] = "application/json", ["User-Agent"] = cfg.ua },
				Body = payload,
			})
			if res then
				local data = Http.jsonDecode(res.Body or res.body)
				if data and (not data.playabilityStatus or data.playabilityStatus.status == "OK") then
					local fmt = pickAudioFormat(data)
					if fmt then
						return fmt.url, cfg.ua, tonumber(fmt.contentLength)
					end
				end
			end
		end
	end
	return nil, nil, nil
end

local function stripRangeParam(url)
	local cleaned = url:gsub("[&?]range=[^&]*", "")
	if not cleaned:find("?", 1, true) and cleaned:find("&", 1, true) then
		cleaned = cleaned:gsub("&", "?", 1)
	end
	return cleaned
end

local function downloadFullSource(url, ua, contentLength, isCurrent, onProgress)
	local baseUrl = stripRangeParam(url)
	local headers = { ["User-Agent"] = ua or DESKTOP_UA, ["Accept"] = "*/*" }
	if contentLength and contentLength > 0 then
		-- Keep slices <= 950KB when using IOS to stay under YouTube's 1 MiB window; VR supports 2MB.
		local chunkSize = (ua == IOS_UA) and 950000 or 2097152
		local totalChunks = math.ceil(contentLength / chunkSize)
		local parts = table.create(totalChunks)
		local sep = baseUrl:find("?", 1, true) and "&" or "?"
		local nextIdx = 1
		local loadedBytes = 0
		local failed = false
		local workers = math.min(4, totalChunks)
		local active = workers

		for _ = 1, workers do
				task.spawn(function()
					xpcall(function()
						while true do
							if failed or (isCurrent and not isCurrent()) then
								break
							end
							local idx = nextIdx
							nextIdx = nextIdx + 1
							if idx > totalChunks then
								break
							end
							local offset = (idx - 1) * chunkSize
							local endByte = math.min(contentLength - 1, offset + chunkSize - 1)
							local rUrl = string.format("%s%srange=%d-%d", baseUrl, sep, offset, endByte)
							local dlRaw = Http.requestAsync({ Url = rUrl, Method = "GET", Headers = headers })
							local body = dlRaw and (dlRaw.Body or dlRaw.body) or nil
							local code = dlRaw and tonumber(dlRaw.StatusCode or dlRaw.status_code or 0) or 0
							if (code ~= 200 and code ~= 206) or not body or #body == 0 then
								failed = true
								break
							end
							parts[idx] = body
							loadedBytes = loadedBytes + #body
							if onProgress then
								onProgress(loadedBytes, contentLength)
							end
						end
					end, function()
						failed = true
					end)
					active = active - 1
				end)
		end

		while active > 0 do
			if failed or (isCurrent and not isCurrent()) then
				return nil
			end
			task.wait(0.02)
		end
		if failed then
			return nil
		end
		return table.concat(parts)
	end
	local dlRaw = Http.requestAsync({ Url = baseUrl, Method = "GET", Headers = headers })
	return dlRaw and (dlRaw.Body or dlRaw.body) or nil
end

local RETRY_STATUS = { [0] = true, [502] = true, [503] = true, [504] = true }

local function readHeaderLower(response, targetKey)
	if not response then
		return nil
	end
	local hdrs = response.Headers or response.headers
	if type(hdrs) ~= "table" then
		return nil
	end
	for k, v in pairs(hdrs) do
		if string.lower(tostring(k)) == targetKey then
			return tostring(v)
		end
	end
	return nil
end

local function fetchWithWake(reqOpts, isCurrent, announcedRef)
	local lastErr = "request failed"
	local lastStatus = 0
	for attempt = 1, 4 do
		if not isCurrent() then
			return nil, 0, "cancelled"
		end
		local raw, err, response = Http.requestAsync(reqOpts)
		local status = response and tonumber(response.StatusCode or response.status_code or 0) or 0
		lastStatus = status
		if raw then
			return raw, status, nil
		end
		lastErr = tostring(err or "request failed")
		if not RETRY_STATUS[status] then
			break
		end
		if not announcedRef.shown then
			announcedRef.shown = true
			emit("toast", "Waking audio server...")
		end
		local ra = tonumber(readHeaderLower(response, "retry-after"))
		task.wait(ra and math.clamp(ra, 1, 3) or 1.5)
	end
	return nil, lastStatus, lastErr
end

local function setDownloadState(id, state, pct, loadedBytes, totalBytes)
	local track = activeDownloadTracks[id]
	Player.downloadingTrackId = (state ~= "ready" and state ~= "error") and id or nil
	Player.downloadProgress = (state ~= "ready" and state ~= "error") and {
		id = id,
		state = state,
		pct = pct or 0,
		loadedBytes = loadedBytes or 0,
		totalBytes = totalBytes or 0,
	} or nil
	emit("download", {
		id = id,
		track = track,
		state = state,
		pct = pct or 0,
		loadedBytes = loadedBytes or 0,
		totalBytes = totalBytes or 0,
	})
	if state == "ready" or state == "error" then activeDownloadTracks[id] = nil end
end

local function fetchTranscoded(id, isCurrent)
	local announced = { shown = false }
	local transcodeUrl = string.format("%s/transcode?id=%s&br=96", Config.WORKER_URL, Http.urlEncode(id))

	setDownloadState(id, "resolving", 0.05, 0, 0)
	local startedAt = os.clock()
	local fastDone, fastResult = false, nil
	local srcDone, sourceUrl, sourceUa, sourceLen = false, nil, nil, nil

	task.spawn(function()
		xpcall(function()
			local fastRaw = Http.requestAsync({ Url = transcodeUrl .. "&fast=1", Method = "GET" })
			if fastRaw then
				local body = fastRaw.Body or fastRaw.body
				local ext = Player.sniffAudio(body)
				if ext then
					fastResult = { body = body, ext = ext }
				end
			end
		end, function() end)
		fastDone = true
	end)

	task.spawn(function()
		xpcall(function()
			sourceUrl, sourceUa, sourceLen = resolveAudioSource(id)
		end, function() end)
		srcDone = true
	end)

	while not fastDone do
		if not isCurrent() then
			return nil, nil, "cancelled"
		end
		if fastResult or (os.clock() - startedAt > 6) then
			break
		end
		task.wait(0.03)
	end

	if fastResult then
		setDownloadState(id, "ready", 1, #fastResult.body, #fastResult.body)
		return fastResult.body, fastResult.ext
	end

	while not srcDone do
		if not isCurrent() then
			return nil, nil, "cancelled"
		end
		if os.clock() - startedAt > 12 then
			break
		end
		task.wait(0.03)
	end

	if not isCurrent() then
		return nil, nil, "cancelled"
	end

	-- 1. Fast path: download directly on user's residential IP (VISIONOS / ANDROID_VR) + POST to ffmpeg.
	-- Avoids wasting 16-40s on datacenter GET /transcode when YouTube blocks datacenter IPs with 403/502.
	if sourceUrl then
		setDownloadState(id, "downloading", 0.15, 0, sourceLen or 0)
		local srcBody = downloadFullSource(sourceUrl, sourceUa, sourceLen, isCurrent, function(loaded, total)
			local frac = total > 0 and math.clamp(0.15 + 0.6 * (loaded / total), 0.15, 0.75) or 0.4
			setDownloadState(id, "downloading", frac, loaded, total)
		end)
		if not isCurrent() then
			return nil, nil, "cancelled"
		end
		if srcBody and #srcBody >= 4096 and (not sourceLen or #srcBody >= math.floor(sourceLen * 0.9)) then
			setDownloadState(id, "transcoding", 0.85, #srcBody, #srcBody)
			local postRaw, _, postErr = fetchWithWake({
				Url = transcodeUrl,
				Method = "POST",
				Headers = { ["Content-Type"] = "application/octet-stream" },
				Body = srcBody,
			}, isCurrent, announced)
			if postRaw then
				local mp3 = postRaw.Body or postRaw.body
				local ext = Player.sniffAudio(mp3)
				if ext then
					setDownloadState(id, "ready", 1, #mp3, #mp3)
					return mp3, ext
				end
			end
			if postErr == "cancelled" then
				return nil, nil, "cancelled"
			end
		end
	end

	-- 2. Server-side fallback only if residential download could not complete.
	setDownloadState(id, "transcoding", 0.55, 0, 0)
	local getUrl = sourceUrl and (transcodeUrl .. "&src=" .. Http.urlEncode(sourceUrl)) or transcodeUrl
	local getRaw, _, getErr = nil, 0, "timeout"
	local getDone = false
	task.spawn(function()
		getRaw = Http.requestAsync({ Url = getUrl, Method = "GET" })
		getDone = true
	end)
	local gStart = os.clock()
	while not getDone do
		if not isCurrent() then
			return nil, nil, "cancelled"
		end
		if os.clock() - gStart > 20 then
			getErr = "transcode timeout"
			break
		end
		task.wait(0.05)
	end
	if getRaw then
		local body = getRaw.Body or getRaw.body
		local ext = Player.sniffAudio(body)
		if ext then
			setDownloadState(id, "ready", 1, #body, #body)
			return body, ext
		end
	end
	if getErr == "cancelled" then
		return nil, nil, "cancelled"
	end
	return nil, nil, getErr
end

local function sendGlobalTelemetry(track, eventType)
	if not track or not track.id then
		return
	end
	if Player.data and Player.data.settings and Player.data.settings.shareTelemetry == false then
		return
	end
	task.spawn(function()
		pcall(Http.requestAsync, {
			Url = Config.WORKER_URL .. "/telemetry/event",
			Method = "POST",
			Headers = { ["Content-Type"] = "application/json" },
			Body = Http.jsonEncode({
				id = track.id,
				title = track.title,
				artist = track.artist,
				thumbnail = track.thumbnail,
				duration = track.duration,
				event = eventType,
			}),
		})
	end)
end

local function recordTelemetryStart(track)
	local tel = Player.data.telemetry
	if not tel then
		tel = { plays = {}, artists = {}, skips = {}, completions = {} }
		Player.data.telemetry = tel
	end
	tel.plays[track.id] = (tel.plays[track.id] or 0) + 1
	local artist = tostring(track.artist or "")
	if artist ~= "" and artist ~= "Unknown Artist" then
		tel.artists[artist] = (tel.artists[artist] or 0) + 1
	end
	sendGlobalTelemetry(track, "play")
end

local function recordTelemetryLeave(track, pos, dur)
	if not track or not track.id or not Player.data.telemetry then
		return
	end
	local tel = Player.data.telemetry
	if dur and dur > 10 and pos / dur >= 0.7 then
		tel.completions[track.id] = (tel.completions[track.id] or 0) + 1
		sendGlobalTelemetry(track, "complete")
	elseif pos > 1 and pos < 15 then
		tel.skips[track.id] = (tel.skips[track.id] or 0) + 1
		sendGlobalTelemetry(track, "skip")
	end
end

local function findMostRecentCachedTrack(excludeId)
	for _, h in ipairs(Player.data.history or {}) do
		if h.id and h.id ~= excludeId then
			local p = findCachedMedia(h.id)
			if p and sniffFile(p) then
				return h, p
			end
		end
	end
	for id, meta in pairs(Player.data.downloadsMeta or {}) do
		if id ~= excludeId then
			local p = findCachedMedia(id)
			if p and sniffFile(p) then
				return meta, p
			end
		end
	end
	return nil, nil
end

function Player.getCacheStats()
	local meta = Player.data.downloadsMeta or {}
	local items = {}
	local musicBytes, videoBytes = 0, 0
	for id, m in pairs(meta) do
		local p = findCachedMedia(id)
		if p then
			local sz = tonumber(m.bytes) or 0
			if sz == 0 then sz = Storage.fileSize(p); m.bytes = sz end
			local isVideo = p:find(Config.VIDEOS_DIR, 1, true) ~= nil or p:find(Config.MEDIA_DIR, 1, true) ~= nil
			if isVideo then videoBytes += sz else musicBytes += sz end
			table.insert(items, { id = id, title = m.title or id, artist = m.artist or "", bytes = sz,
				path = p, format = p:match("%.([^./]+)$") or "MP3",
				lastPlayedAt = math.max(tonumber(m.lastPlayedAt) or 0, tonumber(m.cachedAt) or 0, (not m.lastPlayedAt and not m.cachedAt) and os.time() or 0) })
		end
	end
	local function directoryBytes(dir, cap, category, depth)
		local total = 0
		depth = depth or 0
		if depth > 3 then return total end
		for index, path in ipairs(Storage.listFiles(dir)) do
			if index > cap then break end
			local normalized = path:gsub("\\", "/")
			local name = normalized:match("([^/]+)$") or ""
			local isFolder = false
			if type(isfolder) == "function" then pcall(function() isFolder = isfolder(path) end) end
			if isFolder then
				if not normalized:find("/icons/", 1, true) then
					total += directoryBytes(path, cap - index, category, depth + 1)
				end
			else
				local ext = (name:match("%.([^%.]+)$") or ""):lower()
				local include = category == "system"
					or (category == "audio" and (ext == "mp3" or ext == "ogg" or ext == "wav"))
					or (category == "video" and (ext == "mp4" or ext == "webm"))
					or (category == "artwork" and (ext == "png" or ext == "jpg" or ext == "jpeg" or ext == "webp"))
				if include then
					local id = name:match("^(.*)%.[^.]+$")
					local known = id and meta[id] and tonumber(meta[id].bytes)
					total += (known and known > 0) and known or Storage.fileSize(path)
				end
			end
		end
		return total
	end
	-- Keep metadata totals if the executor cannot enumerate directories; never infer audio from artwork.
	musicBytes = math.max(musicBytes, directoryBytes(Config.MUSICS_DIR, 5000, "audio"))
	videoBytes = math.max(videoBytes, directoryBytes(Config.VIDEOS_DIR, 5000, "video") + directoryBytes(Config.MEDIA_DIR, 5000, "video"))
	local thumbnailBytes = directoryBytes(Config.THUMBS_DIR, 3000, "artwork")
	local cacheBytes = directoryBytes(Config.ICONS_DIR, 2000, "system")
	local otherArtworkBytes = 0
	local function scanOtherCache(dir, cap, depth)
		if depth > 3 then return end
		for index, path in ipairs(Storage.listFiles(dir)) do
			if index > cap then break end
			local normalized = path:gsub("\\", "/")
			local name = normalized:match("([^/]+)$") or ""
			local isFolder = false
			if type(isfolder) == "function" then pcall(function() isFolder = isfolder(path) end) end
			if isFolder then
				local lowerName = name:lower()
				if lowerName ~= "icons" and lowerName ~= "thumbs" and lowerName ~= "media" then
					scanOtherCache(path, cap - index, depth + 1)
				end
			else
				local ext = (name:match("%.([^%.]+)$") or ""):lower()
				local bytes = Storage.fileSize(path)
				if ext == "png" or ext == "jpg" or ext == "jpeg" or ext == "webp" then
					otherArtworkBytes += bytes
				else
					cacheBytes += bytes
				end
			end
		end
	end
	scanOtherCache(Config.CACHE_DIR, 3000, 0)
	thumbnailBytes += otherArtworkBytes
	local totalBytes = musicBytes + videoBytes
	table.sort(items, function(a, b) return a.lastPlayedAt > b.lastPlayedAt end)
	return { usedBytes = totalBytes, musicBytes = musicBytes, videoBytes = videoBytes, cacheBytes = cacheBytes,
		thumbnailBytes = thumbnailBytes, totalBytes = totalBytes + thumbnailBytes + cacheBytes,
		limitMB = tonumber(Player.data.settings.cacheLimitMB) or 10240, items = items }
end

function Player.deleteCachedTrack(id)
	if not id then
		return false
	end
	if Player.currentTrack and Player.currentTrack.id == id and Player.isPlaying then
		emit("toast", "Cannot delete currently playing track")
		return false
	end
	local deleted = false
	for _, dir in ipairs({ Config.MUSICS_DIR, Config.VIDEOS_DIR, Config.MEDIA_DIR }) do
		for ext in pairs(PLAYABLE_EXTS) do
			local p = string.format("%s/%s.%s", dir, id, ext)
			verifiedMediaPaths[p] = nil
			if Storage.fileExists(p) and Storage.deleteFile(p) then
				deleted = true
			end
		end
	end
	downloadedIdCache[id] = false
	if Player.data.downloadsMeta then
		Player.data.downloadsMeta[id] = nil
	end
	Storage.saveData(Player.data)
	emit("library")
	emit("cache")
	return deleted
end

function Player.clearCache()
	local curId = (Player.currentTrack and Player.isPlaying) and Player.currentTrack.id or nil
	local stats = Player.getCacheStats()
	local count = 0
	for _, item in ipairs(stats.items) do
		if item.id ~= curId then
			if Player.deleteCachedTrack(item.id) then
				count = count + 1
			end
		end
	end
	for _, dir in ipairs({ Config.THUMBS_DIR, Config.CACHE_DIR, Config.VIDEOS_DIR }) do
		for _, path in ipairs(Storage.listFiles(dir)) do
			local name = path:gsub("\\", "/"):match("([^/]+)$") or ""
			local keepPlaying = curId and name:sub(1, #curId) == curId and name:sub(#curId + 1, #curId + 1) == "."
			if not keepPlaying and Storage.deleteFile(path) then count += 1 end
		end
	end
	emit("toast", string.format("Removed %d cached files", count))
	emit("cache")
	return count
end

function Player.enforceCacheLimit()
	local limitMB = tonumber(Player.data.settings.cacheLimitMB) or 10240
	if limitMB <= 0 then
		return -- Unlimited
	end
	local limitBytes = limitMB * 1024 * 1024
	local stats = Player.getCacheStats()
	if stats.totalBytes <= limitBytes then
		return
	end
	local byOldest = {}
	for _, item in ipairs(stats.items) do
		table.insert(byOldest, item)
	end
	table.sort(byOldest, function(a, b)
		return a.lastPlayedAt < b.lastPlayedAt
	end)
	local curId = Player.currentTrack and Player.currentTrack.id or nil
	local used = stats.totalBytes
	for _, item in ipairs(byOldest) do
		if used <= limitBytes then
			break
		end
		if item.id ~= curId then
			if Player.deleteCachedTrack(item.id) then
				used = used - item.bytes
			end
		end
	end
end

local function mountAndPlay(track, asset, ext, bytesLen)
	if Player.sound then
		Player.sound:Stop()
		Player.sound.SoundId = asset
		Player.sound.TimePosition = 0
		Player.sound.Volume = Player.data.settings.muted and 0 or (Player.data.settings.volume or 0.75)
		Player.sound:Play()
		Player.isPlaying = true
		startPlayerClock()
	end
	Player.currentTrack = track
	Player.isLoading = false
	Player.position = 0
	Player.duration = 0

	if Player.data.downloadsMeta and Player.data.downloadsMeta[track.id] then
		Player.data.downloadsMeta[track.id].lastPlayedAt = os.time()
	elseif bytesLen then
		Player.data.downloadsMeta = Player.data.downloadsMeta or {}
		Player.data.downloadsMeta[track.id] = {
			id = track.id,
			title = track.title,
			artist = track.artist,
			duration = track.duration,
			thumbnail = track.thumbnail,
			ext = ext,
			bytes = bytesLen,
			lastPlayedAt = os.time(),
		}
	end

	for i = #Player.data.history, 1, -1 do
		if Player.data.history[i].id == track.id then
			table.remove(Player.data.history, i)
		end
	end
	table.insert(Player.data.history, 1, {
		id = track.id,
		title = track.title,
		artist = track.artist,
		duration = track.duration,
		thumbnail = track.thumbnail,
	})
	if #Player.data.history > 80 then
		table.remove(Player.data.history)
	end
	recordTelemetryStart(track)
	Storage.saveData(Player.data)

	emit("track", track)
	emit("state")
	emit("queue")
	emit("telemetry")
	task.defer(function() Player.prefetchNext() end)

	task.spawn(function()
		local meta = Http.getJson(string.format("%s/thumb?id=%s&meta=1", Config.WORKER_URL, Http.urlEncode(track.id)))
		if meta and meta.accentColor and Player.currentTrack and Player.currentTrack.id == track.id then
			emit("ambient", Theme.hexToColor3(meta.accentColor))
		end
	end)

	task.delay(0.35, function()
		if Player.sound and Player.sound.IsLoaded and Player.sound.TimeLength > 0 then
			Player.duration = Player.sound.TimeLength
		end
	end)
end

local function ensureUpNextForSingleTrack(track)
	if #Player.queue > 1 then
		return
	end
	task.spawn(function()
		local res = Http.getJson(string.format("%s/related?id=%s", Config.WORKER_URL, Http.urlEncode(track.id)))
		if not res then
			return
		end
		local seen = {}
		for _, q in ipairs(Player.queue) do
			seen[q.id] = true
		end
		local added = 0
		for _, list in ipairs({ res.upNext or {}, res.related or {} }) do
			for _, item in ipairs(list) do
				if item and item.id and not seen[item.id] then
					seen[item.id] = true
					table.insert(Player.queue, item)
					added = added + 1
					if added >= 15 then
						break
					end
				end
			end
			if added >= 15 then
				break
			end
		end
		if added > 0 then
			emit("queue")
		end
	end)
end

function Player.playTrack(track, queue, index)
	Scheduler.remove("player-clock")
	if not track or not track.id then
		return
	end
	local previousPending = Player.pendingTrack
	if previousPending and previousPending.id ~= track.id then
		setDownloadState(previousPending.id, "error", 0, 0, 0)
	end
	if Player.currentTrack and Player.currentTrack.id ~= track.id then
		recordTelemetryLeave(Player.currentTrack, Player.position, Player.duration)
	end

	if queue then
		Player.queue = queue
		Player.queueIndex = index or 1
	elseif #Player.queue == 0 then
		Player.queue = { track }
		Player.queueIndex = 1
	end
	ensureUpNextForSingleTrack(track)

	-- 1. Check local cache first for instant playback
	local cachedPath = findCachedMedia(track.id)
	if cachedPath and not sniffFile(cachedPath) then
		cachedPath = nil
	end
	local cachedAsset = cachedPath and Storage.getAsset(cachedPath) or nil
	if cachedAsset then
		Player.pendingTrack = nil
		setDownloadState(track.id, "ready", 1, 0, 0)
		local ext = cachedPath:match("%.([%a%d]+)$") or "mp3"
		mountAndPlay(track, cachedAsset, ext)
		return
	end

	-- 2. Track is not cached yet: show loading state on THIS track and wait until
	-- downloaded (never auto-play a different fallback track while loading).
	if Player.sound then
		Player.sound:Stop()
	end
	Player.currentTrack = track
	activeDownloadTracks[track.id] = track
	Player.isLoading = true
	Player.isPlaying = false
	Player.position = 0
	Player.duration = 0
	Player.pendingTrack = track
	emit("track", track)
	emit("state")
	emit("queue")
	-- Start warming the upcoming queue immediately, even while the selected track loads.
	task.defer(function() Player.prefetchNext() end)

	-- Playback joins the same in-flight transfer used by prefetch/manual downloads.
	-- This prevents a second request from racing the copy that's already warming the cache.
	Player.downloadTrack(track, function(succeeded)
		local function stillWanted()
			return Player.pendingTrack and Player.pendingTrack.id == track.id
		end
		if not stillWanted() then return end
		if not succeeded then
			Player.pendingTrack = nil
			Player.isLoading = false
			setDownloadState(track.id, "error", 0, 0, 0)
			emit("state")
			emit("toast", "Audio server unavailable. Try again in a moment.")
			return
		end

		local outPath = findCachedMedia(track.id)
		local asset = outPath and Storage.getAsset(outPath) or nil
		if not asset then
			Player.pendingTrack = nil
			Player.isLoading = false
			setDownloadState(track.id, "error", 0, 0, 0)
			emit("state")
			emit("toast", "Executor could not mount the audio file")
			return
		end

		Player.pendingTrack = nil
		local ext = outPath:match("%.([%a%d]+)$") or "mp3"
		setDownloadState(track.id, "ready", 1, 0, 0)
		mountAndPlay(track, asset, ext)
	end, true)
end

function Player.setMode(newMode)
	if newMode == "video" then
		newMode = "visualize"
	end
	if newMode ~= "audio" and newMode ~= "visualize" then
		return
	end
	if Player.mode == newMode then
		return
	end
	Player.mode = newMode
	emit("state")
end

function Player.togglePlay()
	if not Player.currentTrack or Player.isLoading then
		return
	end
	if Player.mode == "video" and Player.videoFrame then
		if Player.isPlaying then
			Player.videoFrame:Pause()
			Player.isPlaying = false
			Scheduler.remove("player-clock")
		else
			Player.videoFrame:Play()
			Player.isPlaying = true
			startPlayerClock()
		end
	elseif Player.sound then
		if Player.isPlaying then
			Player.sound:Pause()
			Player.isPlaying = false
			Scheduler.remove("player-clock")
		else
			Player.sound:Resume()
			if not Player.sound.IsPlaying then
				Player.sound:Play()
			end
			Player.isPlaying = true
			startPlayerClock()
		end
	end
	emit("state")
end

function Player.seek(seconds)
	if Player.isLoading then return end
	local target = math.max(0, seconds)
	if Player.mode == "video" and Player.videoFrame then
		Player.videoFrame.TimePosition = target
	elseif Player.sound then
		Player.sound.TimePosition = target
	end
	Player.position = target
	emit("time", Player.position, Player.duration)
end

function Player.next()
	if #Player.queue == 0 then
		return
	end
	local idx = Player.queueIndex + 1
	if Player.data.settings.shuffle and #Player.queue > 1 then
		idx = math.random(1, #Player.queue)
	elseif idx > #Player.queue then
		if Player.data.settings.repeatMode == "all" then
			idx = 1
		else
			Player.isPlaying = false
			emit("state")
			return
		end
	end
	Player.queueIndex = idx
	Player.playTrack(Player.queue[idx], Player.queue, idx)
end

function Player.prev()
	if Player.position > 3 then
		Player.seek(0)
		return
	end
	if #Player.queue == 0 then
		return
	end
	local idx = Player.queueIndex - 1
	if idx < 1 then
		idx = #Player.queue
	end
	Player.queueIndex = idx
	Player.playTrack(Player.queue[idx], Player.queue, idx)
end

function Player.setVolume(vol)
	vol = math.clamp(vol, 0, 1)
	Player.data.settings.volume = vol
	Player.data.settings.muted = vol == 0
	if Player.sound then
		Player.sound.Volume = vol
	end
	if Player.videoFrame then
		Player.videoFrame.Volume = vol
	end
	Storage.saveData(Player.data)
	emit("state")
end

function Player.toggleMute()
	Player.data.settings.muted = not Player.data.settings.muted
	local v = Player.data.settings.muted and 0 or (Player.data.settings.volume or 0.75)
	if Player.sound then
		Player.sound.Volume = v
	end
	if Player.videoFrame then
		Player.videoFrame.Volume = v
	end
	Storage.saveData(Player.data)
	emit("state")
end

function Player.cycleRepeat()
	local cur = Player.data.settings.repeatMode
	local nextMode = cur == "off" and "all" or (cur == "all" and "one" or "off")
	Player.data.settings.repeatMode = nextMode
	Storage.saveData(Player.data)
	emit("state")
end

function Player.toggleShuffle()
	Player.data.settings.shuffle = not Player.data.settings.shuffle
	Storage.saveData(Player.data)
	emit("state")
end

function Player.isLiked(id)
	return id and Player.data.liked[id] ~= nil
end

function Player.isDisliked(id)
	return id and Player.data.disliked[id] ~= nil
end

function Player.toggleLike(track)
	if not track or not track.id then
		return
	end
	if Player.data.liked[track.id] then
		Player.data.liked[track.id] = nil
		emit("toast", "Removed from Liked Music")
	else
		Player.data.liked[track.id] = {
			id = track.id,
			title = track.title,
			artist = track.artist,
			duration = track.duration,
			thumbnail = track.thumbnail,
		}
		Player.data.disliked[track.id] = nil
		emit("toast", "Added to Liked Music")
	end
	Storage.saveData(Player.data)
	emit("state")
	emit("library")
end

function Player.toggleDislike(track)
	if not track or not track.id then
		return
	end
	if Player.data.disliked[track.id] then
		Player.data.disliked[track.id] = nil
	else
		Player.data.disliked[track.id] = true
		Player.data.liked[track.id] = nil
		emit("toast", "Disliked")
	end
	Storage.saveData(Player.data)
	emit("state")
	emit("library")
end

function Player.downloadTrack(track, onComplete, silent)
	if not track or not track.id then
		if onComplete then task.defer(onComplete, false) end
		return
	end
	if Player.isDownloaded(track.id) then
		if onComplete then task.defer(onComplete, true) end
		return
	end
	activeDownloadTracks[track.id] = track
	local pending = activeDownloads[track.id]
	if pending then
		if onComplete then table.insert(pending, onComplete) end
		return
	end
	activeDownloads[track.id] = onComplete and { onComplete } or {}
	if not silent then emit("toast", "Downloading " .. (track.title or "track") .. "...") end
	task.spawn(function()
		local succeeded = false
		local ok, bytes, ext = pcall(function()
			return fetchTranscoded(track.id, function() return true end)
		end)
		if ok and bytes and ext then
			local idPath = string.format("%s/%s.%s", Config.MUSICS_DIR, track.id, ext)
			local namedPath = string.format("%s/%s.%s", Config.MUSICS_DIR, safeFileName(track.title), ext)
			if Storage.writeFile(idPath, bytes) then
				verifiedMediaPaths[idPath] = ext
				downloadedIdCache[track.id] = true
				Storage.writeFile(namedPath, bytes)
				Player.data.downloadsMeta = Player.data.downloadsMeta or {}
				Player.data.downloadsMeta[track.id] = {
					id = track.id,
					title = track.title,
					artist = track.artist,
					duration = track.duration,
					thumbnail = track.thumbnail,
					ext = ext,
					bytes = #bytes,
					cachedAt = os.time(),
				}
				Storage.saveData(Player.data)
				Player.enforceCacheLimit()
				succeeded = true
				if not silent then emit("toast", "Saved to Musics/") end
				emit("state")
				emit("library")
				emit("cache")
			else
				if not silent then emit("toast", "Could not save this track locally") end
			end
		else
			setDownloadState(track.id, "error", 0, 0, 0)
			if not silent then emit("toast", "Download failed (audio server offline?)") end
		end
		local callbacks = activeDownloads[track.id] or {}
		activeDownloads[track.id] = nil
		for _, callback in ipairs(callbacks) do
			task.defer(function() pcall(callback, succeeded) end)
		end
	end)
end

function Player.prefetchNext()
	if #Player.queue < 2 then return end
	local queue, currentIndex = Player.queue, math.clamp(Player.queueIndex or 1, 1, #Player.queue)
	local candidates, seen = {}, {}
	local shuffle = Player.data and Player.data.settings and Player.data.settings.shuffle == true
	if shuffle then
		local pool = {}
		for i, track in ipairs(queue) do
			if i ~= currentIndex and track and track.id ~= (Player.currentTrack and Player.currentTrack.id) then
				table.insert(pool, track)
			end
		end
		while #pool > 0 and #candidates < 3 do
			local index = math.random(1, #pool)
			local chosen = table.remove(pool, index)
			if chosen and not seen[chosen.id] then
				table.insert(candidates, chosen)
				seen[chosen.id] = true
			end
		end
	else
		for offset = 1, 3 do
			local index = currentIndex + offset
			if index > #queue then
				if Player.data.settings.repeatMode == "all" then index = ((index - 1) % #queue) + 1 else break end
			end
			local track = queue[index]
			if track and track.id ~= (Player.currentTrack and Player.currentTrack.id) and not seen[track.id] then
				table.insert(candidates, track)
				seen[track.id] = true
			end
		end
	end

	local networkActive = 0
	for _ in pairs(activeDownloads) do networkActive += 1 end
	-- Count the foreground download in the same budget. During a foreground load,
	-- reserve one request for playback and use one slot to warm the queue. Once playing,
	-- use three workers to keep the next tracks ready before the current song ends.
	local limit = Player.isLoading and 2 or 3
	for _, track in ipairs(candidates) do
		if networkActive >= limit then break end
		if track.id and not Player.isDownloaded(track.id) and not activeDownloads[track.id] and not prefetchActive[track.id]
			and (not prefetchRetryAt[track.id] or prefetchRetryAt[track.id] <= os.clock()) then
			prefetchActive[track.id] = true
			networkActive += 1
			Player.downloadTrack(track, function(succeeded)
				prefetchActive[track.id] = nil
				if succeeded then
					prefetchFailures[track.id] = nil
					prefetchRetryAt[track.id] = nil
				else
					local failures = math.min((prefetchFailures[track.id] or 0) + 1, 5)
					prefetchFailures[track.id] = failures
					prefetchRetryAt[track.id] = os.clock() + math.min(8 * (2 ^ (failures - 1)), 120)
					task.delay(math.min(8 * (2 ^ (failures - 1)), 120), function()
						if Player.isPlaying or Player.isLoading then Player.prefetchNext() end
					end)
				end
				task.defer(function() Player.prefetchNext() end)
			end, true)
		end
	end
end

Player.on("queue", function()
	task.defer(function() Player.prefetchNext() end)
end)
Player.on("state", function()
	task.defer(function() Player.prefetchNext() end)
end)

-- Queue controls
local function copyTrack(t)
	return {
		id = t.id,
		title = t.title,
		artist = t.artist,
		album = t.album,
		duration = t.duration,
		thumbnail = t.thumbnail,
		isVideo = t.isVideo,
	}
end

function Player.playNext(track)
	if not track or not track.id then
		return
	end
	if #Player.queue == 0 or not Player.currentTrack then
		Player.playTrack(copyTrack(track), { copyTrack(track) }, 1)
		return
	end
	local insertAt = math.clamp((Player.queueIndex or 1) + 1, 1, #Player.queue + 1)
	table.insert(Player.queue, insertAt, copyTrack(track))
	emit("queue")
	emit("toast", "Playing next: " .. (track.title or "track"))
end

function Player.addToQueue(track)
	if not track or not track.id then
		return
	end
	if #Player.queue == 0 or not Player.currentTrack then
		Player.playTrack(copyTrack(track), { copyTrack(track) }, 1)
		return
	end
	table.insert(Player.queue, copyTrack(track))
	emit("queue")
	emit("toast", "Added to queue")
end

function Player.removeFromQueue(idx)
	if idx < 1 or idx > #Player.queue then
		return
	end
	if idx == Player.queueIndex then
		return
	end
	table.remove(Player.queue, idx)
	if idx < Player.queueIndex then
		Player.queueIndex = math.max(1, Player.queueIndex - 1)
	end
	emit("queue")
end

function Player.jumpToQueue(idx)
	if idx < 1 or idx > #Player.queue then
		return
	end
	Player.queueIndex = idx
	Player.playTrack(Player.queue[idx], Player.queue, idx)
end

function Player.clearQueue()
	if Player.currentTrack then
		Player.queue = { Player.currentTrack }
		Player.queueIndex = 1
	else
		Player.queue = {}
		Player.queueIndex = 0
	end
	emit("queue")
end

-- Playlist CRUD
function Player.createPlaylist(name, desc)
	name = tostring(name or ""):gsub("^%s+", ""):gsub("%s+$", "")
	if name == "" then
		name = "Playlist #" .. tostring(#Player.data.playlists + 1)
	end
	local pl = {
		id = "pl_" .. tostring(os.time()) .. "_" .. tostring(math.random(100, 999)),
		name = name,
		description = tostring(desc or ""),
		tracks = {},
		createdAt = os.time(),
	}
	table.insert(Player.data.playlists, pl)
	Storage.saveData(Player.data)
	emit("library")
	emit("toast", 'Created playlist "' .. name .. '"')
	return #Player.data.playlists, pl
end

function Player.renamePlaylist(idx, newName, newDesc)
	local pl = Player.data.playlists[idx]
	if not pl then
		return
	end
	newName = tostring(newName or ""):gsub("^%s+", ""):gsub("%s+$", "")
	if newName ~= "" then
		pl.name = newName
	end
	if newDesc ~= nil then
		pl.description = tostring(newDesc)
	end
	Storage.saveData(Player.data)
	emit("library")
	emit("toast", "Playlist updated")
end

function Player.deletePlaylist(idx)
	local pl = Player.data.playlists[idx]
	if not pl then
		return
	end
	local oldName = pl.name
	table.remove(Player.data.playlists, idx)
	Storage.saveData(Player.data)
	emit("library")
	emit("toast", 'Deleted "' .. tostring(oldName) .. '"')
end

function Player.addTrackToPlaylist(idx, track)
	local pl = Player.data.playlists[idx]
	if not pl or not track or not track.id then
		return
	end
	for _, existing in ipairs(pl.tracks) do
		if existing.id == track.id then
			emit("toast", "Already in " .. pl.name)
			return
		end
	end
	table.insert(pl.tracks, copyTrack(track))
	Storage.saveData(Player.data)
	emit("library")
	emit("toast", "Saved to " .. pl.name)
end

function Player.removeTrackFromPlaylist(idx, trackIdx)
	local pl = Player.data.playlists[idx]
	if not pl or not pl.tracks[trackIdx] then
		return
	end
	table.remove(pl.tracks, trackIdx)
	Storage.saveData(Player.data)
	emit("library")
end

-- Search history & downloads helpers
function Player.addSearchHistory(query)
	query = tostring(query or ""):gsub("^%s+", ""):gsub("%s+$", "")
	if query == "" then
		return
	end
	Player.data.searchHistory = Player.data.searchHistory or {}
	for i = #Player.data.searchHistory, 1, -1 do
		if string.lower(Player.data.searchHistory[i]) == string.lower(query) then
			table.remove(Player.data.searchHistory, i)
		end
	end
	table.insert(Player.data.searchHistory, 1, query)
	while #Player.data.searchHistory > 12 do
		table.remove(Player.data.searchHistory)
	end
	Storage.saveData(Player.data)
end

function Player.removeSearchHistory(query)
	local hist = Player.data.searchHistory
	if not hist then
		return
	end
	for i = #hist, 1, -1 do
		if hist[i] == query then
			table.remove(hist, i)
		end
	end
	Storage.saveData(Player.data)
end

function Player.getLikedList()
	local out = {}
	for _, tr in pairs(Player.data.liked or {}) do
		table.insert(out, tr)
	end
	return out
end

function Player.getDownloadedTracks()
	local out = {}
	local meta = Player.data.downloadsMeta or {}
	for id, tr in pairs(meta) do
		if findCachedMedia(id) then
			table.insert(out, tr)
		end
	end
	return out
end

function Player.clearDownloads()
	if type(delfile) == "function" then
		for id in pairs(Player.data.downloadsMeta or {}) do
			for _, ext in ipairs({ "mp3", "ogg", "wav" }) do
				local p = string.format("%s/%s.%s", Config.MUSICS_DIR, id, ext)
				if Storage.exists(p) then
					pcall(delfile, p)
				end
			end
		end
	end
	Player.data.downloadsMeta = {}
	Storage.saveData(Player.data)
	emit("library")
	emit("state")
	emit("toast", "Cleared cached audio")
end

function Player.notifyThemeChanged(save)
	if save ~= false then Storage.saveData(Player.data) end
	emit("theme", Player.data.uiSettings)
end

function Player.notifyLibraryChanged()
	emit("library")
	emit("state")
end

function Player.toast(msg)
	emit("toast", tostring(msg or ""))
end

function Player.formatTime(sec)
	sec = math.max(0, math.floor(sec or 0))
	local m = math.floor(sec / 60)
	local s = sec % 60
	return string.format("%d:%02d", m, s)
end

return Player
