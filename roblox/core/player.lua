local SoundService = game:GetService("SoundService")
local RunService = game:GetService("RunService")

local Config = require("core/config")
local Http = require("core/http")
local Storage = require("core/storage")
local Theme = require("ui/theme")

local Player = {}

Player.data = nil
Player.queue = {}
Player.queueIndex = 0
Player.currentTrack = nil
Player.mode = "audio" -- "audio" | "video"
Player.isPlaying = false
Player.isLoading = false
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
}

local thumbMemCache = {}
local thumbQueue = {}
local thumbActive = 0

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
	for _, fn in ipairs(list) do
		task.spawn(fn, ...)
	end
end

function Player.init()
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

	RunService.Heartbeat:Connect(function()
		if not Player.sound then
			return
		end
		if Player.mode == "video" and Player.videoFrame and Player.videoFrame.Visible then
			Player.position = Player.videoFrame.TimePosition
			local tl = Player.videoFrame.TimeLength
			if tl and tl > 0 then
				Player.duration = tl
			end
		elseif Player.sound.IsLoaded then
			Player.position = Player.sound.TimePosition
			if Player.sound.TimeLength > 0 then
				Player.duration = Player.sound.TimeLength
			end
		end
		emit("time", Player.position, Player.duration)
	end)
end

function Player.destroy()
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
	while thumbActive < 4 and #thumbQueue > 0 do
		local job = table.remove(thumbQueue, 1)
		thumbActive = thumbActive + 1
		task.spawn(function()
			local id = job.id
			local path = string.format("%s/%s.jpg", Config.THUMBS_DIR, id)
			local asset = thumbMemCache[id]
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
			if asset then
				thumbMemCache[id] = asset
				if job.label and job.label.Parent then
					job.label.Image = asset
				end
			end
			thumbActive = thumbActive - 1
			processThumbQueue()
		end)
	end
end

function Player.loadThumb(id, url, imageLabel)
	if not id or not imageLabel then
		return
	end
	if thumbMemCache[id] then
		imageLabel.Image = thumbMemCache[id]
		return
	end
	local path = string.format("%s/%s.jpg", Config.THUMBS_DIR, id)
	if Storage.fileExists(path) then
		local asset = Storage.getAsset(path)
		if asset then
			thumbMemCache[id] = asset
			imageLabel.Image = asset
			return
		end
	end
	table.insert(thumbQueue, { id = id, url = url, label = imageLabel })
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

local function sniffFile(path)
	local head = Storage.readFile(path)
	if type(head) ~= "string" then
		return nil
	end
	return Player.sniffAudio(head:sub(1, 32))
end

function Player.isDownloaded(id)
	if not id then
		return false
	end
	for _, ext in ipairs({ "mp3", "ogg", "wav" }) do
		if Storage.fileExists(string.format("%s/%s.%s", Config.MUSICS_DIR, id, ext)) then
			return true
		end
	end
	return false
end

local function findCachedMedia(id)
	for _, dir in ipairs({ Config.MUSICS_DIR, Config.MEDIA_DIR }) do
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
const IOS_UA = "com.google.ios.youtube/20.10.4 (iPhone16,2; U; CPU iOS 18_3_1 like Mac OS X;)";

-- Resolves the smallest audio-only stream on THIS machine (residential IP).
-- Datacenter egress (Render, Cloudflare) is refused with LOGIN_REQUIRED, so the
-- client hands the signed googlevideo URL to the transcoder instead.
local function resolveAudioSource(id)
	local payload = Http.jsonEncode({
		context = {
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
		videoId = id,
		contentCheckOk = true,
		racyCheckOk = true,
	})
	local res = Http.requestAsync({
		Url = "https://youtubei.googleapis.com/youtubei/v1/player?prettyPrint=false",
		Method = "POST",
		Headers = {
			["Content-Type"] = "application/json",
			["User-Agent"] = IOS_UA,
		},
		Body = payload,
	})
	if not res then
		return nil
	end
	local data = Http.jsonDecode(res.Body or res.body)
	if not data or (data.playabilityStatus and data.playabilityStatus.status ~= "OK") then
		return nil
	end
	local streaming = data.streamingData or {}
	local best
	for _, list in ipairs({ streaming.adaptiveFormats or {}, streaming.formats or {} }) do
		for _, fmt in ipairs(list) do
			if type(fmt.url) == "string" and fmt.url ~= "" then
				if string.sub(tostring(fmt.mimeType or ""), 1, 6) == "audio/" then
					local size = tonumber(fmt.contentLength) or math.huge
					if not best or size < (tonumber(best.contentLength) or math.huge) then
						best = fmt
					end
				end
			end
		end
	end
	if not best then
		return nil
	end
	return best.url
end

local RETRY_STATUS = { [0] = true, [502] = true, [503] = true, [504] = true }

local function fetchTranscoded(id, isCurrent)
	local sourceUrl = resolveAudioSource(id)
	local url = string.format("%s/transcode?id=%s&br=128", Config.WORKER_URL, Http.urlEncode(id))
	if sourceUrl then
		url = url .. "&src=" .. Http.urlEncode(sourceUrl)
	end

	local urls = { url }
	-- Dev-only escape hatch; empty in production so every byte comes via the Worker.
	if type(Config.TRANSCODE_URL) == "string" and Config.TRANSCODE_URL ~= "" then
		table.insert(urls, string.format(
			"%s/audio?id=%s",
			Config.TRANSCODE_URL,
			Http.urlEncode(id)
		))
	end

	local announced = false
	local lastErr = "no attempt"
	for attempt = 1, 6 do
		local retryable = false
		for _, url in ipairs(urls) do
			if not isCurrent() then
				return nil, nil, "cancelled"
			end
			local raw, err, response = Http.requestAsync({ Url = url, Method = "GET" })
			local status = response and tonumber(response.StatusCode or response.status_code or 0) or 0
			if raw then
				local body = raw.Body or raw.body
				local ext = Player.sniffAudio(body)
				if ext then
					return body, ext
				end
				lastErr = string.format("HTTP %d, undecodable container", status)
			else
				lastErr = tostring(err or "request failed")
				if RETRY_STATUS[status] then
					retryable = true
					if not announced then
						announced = true
						emit("toast", "Waking audio server...")
					end
				end
			end
		end
		if not retryable then
			break
		end
		task.wait(2)
	end
	return nil, nil, lastErr
end

function Player.playTrack(track, queue, index)
	if not track or not track.id then
		return
	end
	if queue then
		Player.queue = queue
		Player.queueIndex = index or 1
	end

	Player.currentTrack = track
	Player.isLoading = true
	Player.isPlaying = false
	Player.position = 0
	Player.duration = 0

	if Player.sound then
		Player.sound:Stop()
	end
	if Player.videoFrame then
		Player.videoFrame:Pause()
	end

	table.insert(Player.data.history, 1, {
		id = track.id,
		title = track.title,
		artist = track.artist,
		duration = track.duration,
		thumbnail = track.thumbnail,
		isVideo = track.isVideo,
	})
	if #Player.data.history > 50 then
		table.remove(Player.data.history)
	end
	Storage.saveData(Player.data)

	emit("track", track)
	emit("state")

	task.spawn(function()
		local meta = Http.getJson(string.format("%s/thumb?id=%s&meta=1", Config.WORKER_URL, Http.urlEncode(track.id)))
		if meta and meta.accentColor and Player.currentTrack and Player.currentTrack.id == track.id then
			emit("ambient", Theme.hexToColor3(meta.accentColor))
		end
	end)

	task.spawn(function()
		local function stillCurrent()
			return Player.currentTrack and Player.currentTrack.id == track.id
		end

		local function giveUp(message)
			if stillCurrent() then
				Player.isLoading = false
				emit("state")
				emit("toast", message)
			end
		end

		local cachedPath = findCachedMedia(track.id)
		if cachedPath and not sniffFile(cachedPath) then
			cachedPath = nil -- stale undecodable cache written by an older build
		end

		local asset = cachedPath and Storage.getAsset(cachedPath) or nil
		local ext = cachedPath and cachedPath:match("%.([%a%d]+)$") or nil

		if not asset then
			local bytes, pickedExt = fetchTranscoded(track.id, stillCurrent)
			if not bytes then
				giveUp("Audio server unavailable. Try again in a moment.")
				return
			end

			ext = pickedExt
			local outPath = string.format("%s/%s.%s", Config.MUSICS_DIR, track.id, ext)
			Storage.writeFile(outPath, bytes)
			asset = Storage.getAsset(outPath)
			if not asset then
				giveUp("Executor could not mount the audio file")
				return
			end
		end

		if not stillCurrent() then
			return
		end

		Player.isLoading = false
		if Player.sound then
			Player.sound.SoundId = asset
			Player.sound.TimePosition = 0
			Player.sound.Volume = Player.data.settings.muted and 0
				or (Player.data.settings.volume or 0.75)
			Player.sound:Play()
			Player.isPlaying = true
		end
		emit("state")
		task.delay(0.4, function()
			if Player.sound and Player.sound.IsLoaded and Player.sound.TimeLength > 0 then
				Player.duration = Player.sound.TimeLength
			end
		end)
	end)
end

function Player.setMode(newMode)
	if newMode ~= "audio" and newMode ~= "video" then
		return
	end
	if Player.mode == newMode then
		return
	end
	Player.mode = newMode
	if Player.videoFrame then
		Player.videoFrame:Pause()
		Player.videoFrame.Visible = false
	end
	if newMode == "video" and Player.currentTrack then
		-- VideoFrame refuses executor-local files (measured: TimeLength stays 0
		-- for mp4 and webm), so the track keeps playing as audio underneath.
		emit("toast", "Local video decoding unavailable - playing audio")
	end
	emit("state")
end

function Player.togglePlay()
	if not Player.currentTrack then
		return
	end
	if Player.mode == "video" and Player.videoFrame then
		if Player.isPlaying then
			Player.videoFrame:Pause()
			Player.isPlaying = false
		else
			Player.videoFrame:Play()
			Player.isPlaying = true
		end
	elseif Player.sound then
		if Player.isPlaying then
			Player.sound:Pause()
			Player.isPlaying = false
		else
			Player.sound:Resume()
			if not Player.sound.IsPlaying then
				Player.sound:Play()
			end
			Player.isPlaying = true
		end
	end
	emit("state")
end

function Player.seek(seconds)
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
end

function Player.downloadTrack(track)
	if not track or not track.id then
		return
	end
	emit("toast", "Downloading " .. (track.title or "track") .. "...")
	task.spawn(function()
		local bytes, ext = fetchTranscoded(track.id, function()
			return true
		end)
		if not bytes or not ext then
			emit("toast", "Download failed (audio server offline?)")
			return
		end
		local idPath = string.format("%s/%s.%s", Config.MUSICS_DIR, track.id, ext)
		local namedPath = string.format("%s/%s.%s", Config.MUSICS_DIR, safeFileName(track.title), ext)
		Storage.writeFile(idPath, bytes)
		Storage.writeFile(namedPath, bytes)
		emit("toast", "Saved to Musics/")
		emit("state")
	end)
end

function Player.formatTime(sec)
	sec = math.max(0, math.floor(sec or 0))
	local m = math.floor(sec / 60)
	local s = sec % 60
	return string.format("%d:%02d", m, s)
end

return Player
