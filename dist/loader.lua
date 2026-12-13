-- YouTube Music for Roblox (youtube-music-to-rblx)
-- Auto-generated self-contained bundle. Do not edit dist/loader.lua directly.

local __YTM_MODULES = {}
local __YTM_CACHE = {}
local function require(name)
  if __YTM_CACHE[name] ~= nil then return __YTM_CACHE[name] end
  local fn = __YTM_MODULES[name]
  assert(fn, "Missing bundled module: " .. tostring(name))
  local res = fn()
  __YTM_CACHE[name] = res
  return res
end

__YTM_MODULES["core/config"] = function()
local Config = {}

Config.APP_NAME = "YouTubeMusicRBLX"
Config.VERSION = "1.0.0"

-- Replaced automatically by scripts/build-loader.mjs after worker deploy
Config.WORKER_URL = "https://youtube-music-to-rblx.jpjgho.workers.dev"

-- Dev-only escape hatch. Production leaves this empty so every audio byte goes
-- through the Cloudflare Worker -> free Render transcoder. Set to
-- "http://127.0.0.1:8788" only while running tools/transcode/server.mjs locally.
Config.TRANSCODE_URL = ""

Config.ROOT_DIR = "YouTubeMusicRBLX"
Config.CACHE_DIR = Config.ROOT_DIR .. "/Cache"
Config.ICONS_DIR = Config.CACHE_DIR .. "/icons"
Config.THUMBS_DIR = Config.CACHE_DIR .. "/thumbs"
Config.MEDIA_DIR = Config.CACHE_DIR .. "/media"
Config.MUSICS_DIR = Config.ROOT_DIR .. "/Musics"
Config.DATA_FILE = Config.ROOT_DIR .. "/Data.json"

Config.TOGGLE_KEY = Enum.KeyCode.RightShift

return Config

end

__YTM_MODULES["core/http"] = function()
local HttpService = game:GetService("HttpService")

local Http = {}

local function getRequestFn()
	if type(request) == "function" then
		return request
	end
	if type(http_request) == "function" then
		return http_request
	end
	if type(syn) == "table" and type(syn.request) == "function" then
		return syn.request
	end
	if type(http) == "table" and type(http.request) == "function" then
		return http.request
	end
	if type(fluxus) == "table" and type(fluxus.request) == "function" then
		return fluxus.request
	end
	return nil
end

function Http.urlEncode(str)
	return HttpService:UrlEncode(tostring(str or ""))
end

function Http.jsonDecode(str)
	if type(str) ~= "string" or str == "" then
		return nil, "Empty response body"
	end
	local trimmed = str:match("^%s*(.-)%s*$") or ""
	if trimmed:sub(1, 1) == "<" then
		return nil, "Unexpected HTML response instead of JSON"
	end
	local ok, data = pcall(function()
		return HttpService:JSONDecode(trimmed)
	end)
	if not ok then
		return nil, "JSON decode failed: " .. tostring(data)
	end
	return data, nil
end

function Http.jsonEncode(tbl)
	return HttpService:JSONEncode(tbl)
end

function Http.requestAsync(options)
	local reqFn = getRequestFn()
	if not reqFn then
		return nil, "No HTTP request function available in this executor"
	end

	local ok, res = pcall(reqFn, {
		Url = options.Url,
		Method = options.Method or "GET",
		Headers = options.Headers or {},
		Body = options.Body,
	})

	if not ok or type(res) ~= "table" then
		return nil, "Request failed: " .. tostring(res)
	end

	local status = tonumber(res.StatusCode or res.status_code or 0) or 0
	if status < 200 or status >= 300 then
		return nil, string.format("HTTP %d", status), res
	end

	local body = res.Body or res.body
	if type(body) ~= "string" or #body == 0 then
		return nil, "Empty response body", res
	end

	return res, nil
end

function Http.getJson(url)
	local res, err = Http.requestAsync({
		Url = url,
		Method = "GET",
		Headers = {
			["Accept"] = "application/json",
		},
	})
	if not res then
		return nil, err
	end
	return Http.jsonDecode(res.Body or res.body)
end

function Http.getBytes(url)
	local res, err = Http.requestAsync({
		Url = url,
		Method = "GET",
	})
	if not res then
		return nil, err
	end
	local body = res.Body or res.body
	local head = body:sub(1, 32):lower()
	if head:find("<html", 1, true) or head:find("<!doctype", 1, true) then
		return nil, "Received HTML instead of binary asset"
	end
	return body, nil, res.Headers or res.headers or {}
end

return Http

end

__YTM_MODULES["core/player"] = function()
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

end

__YTM_MODULES["core/storage"] = function()
local Config = require("core/config")
local Http = require("core/http")

local Storage = {}

local function hasFn(name)
	local env = (type(getgenv) == "function" and getgenv()) or _G
	return type(env[name]) == "function" or type(_G[name]) == "function"
end

function Storage.ensureFolders()
	if not hasFn("isfolder") or not hasFn("makefolder") then
		return
	end
	local dirs = {
		Config.ROOT_DIR,
		Config.CACHE_DIR,
		Config.ICONS_DIR,
		Config.THUMBS_DIR,
		Config.MEDIA_DIR,
		Config.MUSICS_DIR,
	}
	for _, dir in ipairs(dirs) do
		if not isfolder(dir) then
			pcall(makefolder, dir)
		end
	end
end

function Storage.fileExists(path)
	if type(isfile) ~= "function" then
		return false
	end
	local ok, exists = pcall(isfile, path)
	return ok and exists == true
end

function Storage.readFile(path)
	if not Storage.fileExists(path) or type(readfile) ~= "function" then
		return nil
	end
	local ok, data = pcall(readfile, path)
	return ok and data or nil
end

function Storage.writeFile(path, content)
	if type(writefile) ~= "function" then
		return false
	end
	Storage.ensureFolders()
	local ok = pcall(writefile, path, content)
	return ok
end

function Storage.getAsset(path)
	local fn = (type(getcustomasset) == "function" and getcustomasset)
		or (type(getsynasset) == "function" and getsynasset)
	if not fn or not Storage.fileExists(path) then
		return nil
	end
	local ok, asset = pcall(fn, path)
	return ok and asset or nil
end

local DEFAULT_DATA = {
	liked = {},
	disliked = {},
	history = {},
	playlists = {},
	settings = {
		volume = 0.75,
		muted = false,
		repeatMode = "off", -- "off" | "all" | "one"
		shuffle = false,
		sidebarExpanded = true,
	},
}

local function deepCopy(t)
	local out = {}
	for k, v in pairs(t) do
		out[k] = type(v) == "table" and deepCopy(v) or v
	end
	return out
end

function Storage.loadData()
	Storage.ensureFolders()
	local raw = Storage.readFile(Config.DATA_FILE)
	if not raw then
		return deepCopy(DEFAULT_DATA)
	end
	local decoded = Http.jsonDecode(raw)
	if type(decoded) ~= "table" then
		return deepCopy(DEFAULT_DATA)
	end
	for k, v in pairs(DEFAULT_DATA) do
		if decoded[k] == nil then
			decoded[k] = type(v) == "table" and deepCopy(v) or v
		elseif type(v) == "table" and k == "settings" then
			for sk, sv in pairs(v) do
				if decoded.settings[sk] == nil then
					decoded.settings[sk] = sv
				end
			end
		end
	end
	return decoded
end

function Storage.saveData(data)
	local ok, encoded = pcall(Http.jsonEncode, data)
	if ok and encoded then
		Storage.writeFile(Config.DATA_FILE, encoded)
	end
end

return Storage

end

__YTM_MODULES["ui/components"] = function()
local TweenService = game:GetService("TweenService")
local RunService = game:GetService("RunService")

local Theme = require("ui/theme")
local Icons = require("ui/icons")

local Components = {}

function Components.corner(parent, radius)
	local c = Instance.new("UICorner")
	c.CornerRadius = radius or Theme.Radii.Card
	c.Parent = parent
	return c
end

function Components.stroke(parent, color, transparency, thickness)
	local s = Instance.new("UIStroke")
	s.Color = color or Theme.Colors.Divider
	s.Transparency = transparency or 0.88
	s.Thickness = thickness or 1
	s.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	s.Parent = parent
	return s
end

function Components.padding(parent, top, right, bottom, left)
	local p = Instance.new("UIPadding")
	p.PaddingTop = UDim.new(0, top or 0)
	p.PaddingRight = UDim.new(0, right or top or 0)
	p.PaddingBottom = UDim.new(0, bottom or top or 0)
	p.PaddingLeft = UDim.new(0, left or right or top or 0)
	p.Parent = parent
	return p
end

function Components.listLayout(parent, direction, paddingPx, hAlign, vAlign)
	local l = Instance.new("UIListLayout")
	l.FillDirection = direction or Enum.FillDirection.Vertical
	l.SortOrder = Enum.SortOrder.LayoutOrder
	l.Padding = UDim.new(0, paddingPx or 0)
	if hAlign then
		l.HorizontalAlignment = hAlign
	end
	if vAlign then
		l.VerticalAlignment = vAlign
	end
	l.Parent = parent
	return l
end

function Components.label(parent, text, sizePx, weightName, color)
	local l = Instance.new("TextLabel")
	l.BackgroundTransparency = 1
	l.Text = text or ""
	l.TextSize = sizePx or 14
	l.TextColor3 = color or Theme.Colors.TextPrimary
	l.TextXAlignment = Enum.TextXAlignment.Left
	l.TextTruncate = Enum.TextTruncate.AtEnd
	l.TextScaled = false
	Theme.applyFont(l, weightName or "Regular")
	l.Parent = parent
	return l
end

function Components.iconButton(parent, iconName, sizePx, iconSizePx, onClick)
	local btn = Instance.new("TextButton")
	btn.Size = UDim2.fromOffset(sizePx or 36, sizePx or 36)
	btn.BackgroundColor3 = Theme.Colors.SurfaceHover
	btn.BackgroundTransparency = 1
	btn.Text = ""
	btn.AutoButtonColor = false
	btn.Parent = parent
	Components.corner(btn, Theme.Radii.Pill)

	local img = Instance.new("ImageLabel")
	img.Name = "Icon"
	img.AnchorPoint = Vector2.new(0.5, 0.5)
	img.Position = UDim2.fromScale(0.5, 0.5)
	img.Size = UDim2.fromOffset(iconSizePx or 20, iconSizePx or 20)
	img.BackgroundTransparency = 1
	img.Parent = btn
	Icons.apply(img, iconName, Theme.Colors.TextPrimary)

	btn.MouseEnter:Connect(function()
		TweenService:Create(btn, Theme.Tweens.Fast, { BackgroundTransparency = 0.88 }):Play()
	end)
	btn.MouseLeave:Connect(function()
		TweenService:Create(btn, Theme.Tweens.Fast, { BackgroundTransparency = 1 }):Play()
	end)
	if onClick then
		btn.MouseButton1Click:Connect(onClick)
	end
	return btn, img
end

function Components.pillChip(parent, text, selected, onClick)
	local btn = Instance.new("TextButton")
	btn.AutomaticSize = Enum.AutomaticSize.X
	btn.Size = UDim2.fromOffset(0, Theme.Layout.ChipHeight)
	btn.BackgroundColor3 = selected and Theme.Colors.PillActiveBg or Theme.Colors.SurfaceHover
	btn.BackgroundTransparency = selected and 0 or 0.9
	btn.TextSize = 14
	btn.TextColor3 = selected and Theme.Colors.PillActiveText or Theme.Colors.TextPrimary
	btn.Text = text
	btn.AutoButtonColor = false
	Theme.applyFont(btn, "Medium")
	btn.Parent = parent
	Components.corner(btn, Theme.Radii.Chip)
	Components.padding(btn, 0, 14, 0, 14)

	btn.MouseEnter:Connect(function()
		if btn.BackgroundColor3 ~= Theme.Colors.PillActiveBg then
			TweenService:Create(btn, Theme.Tweens.Fast, { BackgroundTransparency = 0.8 }):Play()
		end
	end)
	btn.MouseLeave:Connect(function()
		if btn.BackgroundColor3 ~= Theme.Colors.PillActiveBg then
			TweenService:Create(btn, Theme.Tweens.Fast, { BackgroundTransparency = 0.9 }):Play()
		end
	end)
	if onClick then
		btn.MouseButton1Click:Connect(function()
			onClick(btn)
		end)
	end
	return btn
end

-- Smooth Shimmer Skeleton Loader
function Components.skeleton(parent, size, radius)
	local f = Instance.new("Frame")
	f.Size = size
	f.BackgroundColor3 = Color3.new(1, 1, 1)
	f.BorderSizePixel = 0
	f.Parent = parent
	Components.corner(f, radius or Theme.Radii.Card)

	local grad = Instance.new("UIGradient")
	grad.Rotation = 25
	grad.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, Theme.Colors.BgSkeleton),
		ColorSequenceKeypoint.new(0.5, Theme.Colors.BgSkeletonHighlight),
		ColorSequenceKeypoint.new(1, Theme.Colors.BgSkeleton),
	})
	grad.Offset = Vector2.new(-1, 0)
	grad.Parent = f

	local tw = TweenService:Create(
		grad,
		TweenInfo.new(1.15, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, false),
		{ Offset = Vector2.new(1, 0) }
	)
	tw:Play()

	f.AncestryChanged:Connect(function(_, newParent)
		if not newParent then
			tw:Cancel()
		end
	end)
	return f
end

function Components.equalizer(parent)
	local holder = Instance.new("Frame")
	holder.Name = "Equalizer"
	holder.Size = UDim2.fromOffset(18, 16)
	holder.BackgroundTransparency = 1
	holder.Parent = parent

	local bars = {}
	for i = 1, 3 do
		local b = Instance.new("Frame")
		b.AnchorPoint = Vector2.new(0, 1)
		b.Position = UDim2.new(0, (i - 1) * 6, 1, 0)
		b.Size = UDim2.fromOffset(3, 6 + i * 3)
		b.BackgroundColor3 = Theme.Colors.TextPrimary
		b.BorderSizePixel = 0
		b.Parent = holder
		Components.corner(b, Theme.Radii.Pill)
		table.insert(bars, b)
	end

	local conn
	local t = 0
	conn = RunService.RenderStepped:Connect(function(dt)
		if not holder.Parent or not holder.Visible then
			if not holder.Parent and conn then
				conn:Disconnect()
			end
			return
		end
		t = t + dt * 7.5
		for i, b in ipairs(bars) do
			local h = 4 + math.abs(math.sin(t + i * 1.4)) * 12
			b.Size = UDim2.fromOffset(3, math.floor(h))
		end
	end)

	return holder
end

function Components.mediaCard(parent, item, loadThumbFn, onPlay, isVideo)
	local cardW = isVideo and 248 or 172
	local thumbH = isVideo and 140 or 172
	local card = Instance.new("TextButton")
	card.Size = UDim2.fromOffset(cardW, thumbH + 52)
	card.BackgroundTransparency = 1
	card.Text = ""
	card.AutoButtonColor = false
	card.Parent = parent

	local thumbWrap = Instance.new("Frame")
	thumbWrap.Size = UDim2.fromOffset(cardW, thumbH)
	thumbWrap.BackgroundColor3 = Theme.Colors.BgSkeleton
	thumbWrap.ClipsDescendants = true
	thumbWrap.Parent = card
	Components.corner(thumbWrap, Theme.Radii.Card)

	local img = Instance.new("ImageLabel")
	img.Size = UDim2.fromScale(1, 1)
	img.BackgroundTransparency = 1
	img.ScaleType = Enum.ScaleType.Crop
	img.Parent = thumbWrap
	loadThumbFn(item.id, item.thumbnail, img)

	local dim = Instance.new("Frame")
	dim.Size = UDim2.fromScale(1, 1)
	dim.BackgroundColor3 = Color3.new(0, 0, 0)
	dim.BackgroundTransparency = 1
	dim.Parent = thumbWrap

	local playCircle = Instance.new("Frame")
	playCircle.AnchorPoint = Vector2.new(0.5, 0.5)
	playCircle.Position = UDim2.fromScale(0.5, 0.5)
	playCircle.Size = UDim2.fromOffset(44, 44)
	playCircle.BackgroundColor3 = Color3.new(0, 0, 0)
	playCircle.BackgroundTransparency = 1
	playCircle.Parent = thumbWrap
	Components.corner(playCircle, Theme.Radii.Pill)

	local circleScale = Instance.new("UIScale")
	circleScale.Scale = 0.85
	circleScale.Parent = playCircle

	local playIcon = Instance.new("ImageLabel")
	playIcon.AnchorPoint = Vector2.new(0.5, 0.5)
	playIcon.Position = UDim2.fromScale(0.52, 0.5)
	playIcon.Size = UDim2.fromOffset(22, 22)
	playIcon.BackgroundTransparency = 1
	playIcon.ImageTransparency = 1
	playIcon.Parent = playCircle
	Icons.apply(playIcon, "play_arrow", Theme.Colors.TextPrimary)

	local title = Components.label(card, item.title or "Unknown", 14, "SemiBold", Theme.Colors.TextPrimary)
	title.Position = UDim2.fromOffset(0, thumbH + 8)
	title.Size = UDim2.new(1, 0, 0, 20)

	local sub = Components.label(card, item.artist or "", 13, "Regular", Theme.Colors.TextSecondary)
	sub.Position = UDim2.fromOffset(0, thumbH + 29)
	sub.Size = UDim2.new(1, 0, 0, 18)

	card.MouseEnter:Connect(function()
		TweenService:Create(dim, Theme.Tweens.Fast, { BackgroundTransparency = 0.52 }):Play()
		TweenService:Create(playCircle, Theme.Tweens.Fast, { BackgroundTransparency = 0.2 }):Play()
		TweenService:Create(circleScale, Theme.Tweens.Fast, { Scale = 1 }):Play()
		TweenService:Create(playIcon, Theme.Tweens.Fast, { ImageTransparency = 0 }):Play()
	end)
	card.MouseLeave:Connect(function()
		TweenService:Create(dim, Theme.Tweens.Fast, { BackgroundTransparency = 1 }):Play()
		TweenService:Create(playCircle, Theme.Tweens.Fast, { BackgroundTransparency = 1 }):Play()
		TweenService:Create(circleScale, Theme.Tweens.Fast, { Scale = 0.85 }):Play()
		TweenService:Create(playIcon, Theme.Tweens.Fast, { ImageTransparency = 1 }):Play()
	end)
	card.MouseButton1Click:Connect(function()
		if onPlay then
			onPlay(item)
		end
	end)

	return card
end

function Components.trackRow(parent, item, isActive, loadThumbFn, onPlay, onMore)
	local row = Instance.new("TextButton")
	row.Size = UDim2.new(1, 0, 0, 56)
	row.BackgroundColor3 = Theme.Colors.SurfaceHover
	row.BackgroundTransparency = isActive and 0.9 or 1
	row.Text = ""
	row.AutoButtonColor = false
	row.Parent = parent
	Components.corner(row, Theme.Radii.Card)
	Components.padding(row, 6, 10, 6, 10)

	local thumb = Instance.new("ImageLabel")
	thumb.Size = UDim2.fromOffset(44, 44)
	thumb.BackgroundColor3 = Theme.Colors.BgSkeleton
	thumb.ScaleType = Enum.ScaleType.Crop
	thumb.ClipsDescendants = true
	thumb.Parent = row
	Components.corner(thumb, Theme.Radii.MiniThumb)
	loadThumbFn(item.id, item.thumbnail, thumb)

	local overlay = Instance.new("Frame")
	overlay.Size = UDim2.fromScale(1, 1)
	overlay.BackgroundColor3 = Color3.new(0, 0, 0)
	overlay.BackgroundTransparency = isActive and 0.45 or 1
	overlay.Parent = thumb
	Components.corner(overlay, Theme.Radii.MiniThumb)

	local playHover = Instance.new("ImageLabel")
	playHover.AnchorPoint = Vector2.new(0.5, 0.5)
	playHover.Position = UDim2.fromScale(0.5, 0.5)
	playHover.Size = UDim2.fromOffset(22, 22)
	playHover.BackgroundTransparency = 1
	playHover.Visible = false
	playHover.Parent = overlay
	Icons.apply(playHover, "play_arrow", Theme.Colors.TextPrimary)

	local eq = Components.equalizer(overlay)
	eq.AnchorPoint = Vector2.new(0.5, 0.5)
	eq.Position = UDim2.fromScale(0.5, 0.5)
	eq.Visible = isActive

	local info = Instance.new("Frame")
	info.Position = UDim2.fromOffset(56, 0)
	info.Size = UDim2.new(1, -136, 1, 0)
	info.BackgroundTransparency = 1
	info.Parent = row

	local title = Components.label(info, item.title or "Unknown", 14, "Medium", Theme.Colors.TextPrimary)
	title.Position = UDim2.fromOffset(0, 4)
	title.Size = UDim2.new(1, 0, 0, 18)

	local artist = Components.label(info, item.artist or "", 13, "Regular", Theme.Colors.TextSecondary)
	artist.Position = UDim2.fromOffset(0, 23)
	artist.Size = UDim2.new(1, 0, 0, 16)

	local dur = Components.label(row, item.duration or "", 12, "Regular", Theme.Colors.TextMuted)
	dur.AnchorPoint = Vector2.new(1, 0.5)
	dur.Position = UDim2.new(1, -36, 0.5, 0)
	dur.Size = UDim2.fromOffset(44, 18)
	dur.TextXAlignment = Enum.TextXAlignment.Right

	local moreBtn = Components.iconButton(row, "more_vert", 30, 18, function()
		if onMore then
			onMore(item, row)
		end
	end)
	moreBtn.AnchorPoint = Vector2.new(1, 0.5)
	moreBtn.Position = UDim2.new(1, 0, 0.5, 0)

	row.MouseEnter:Connect(function()
		TweenService:Create(row, Theme.Tweens.Fast, { BackgroundTransparency = 0.88 }):Play()
		TweenService:Create(overlay, Theme.Tweens.Fast, { BackgroundTransparency = 0.45 }):Play()
		eq.Visible = false
		playHover.Visible = true
	end)
	row.MouseLeave:Connect(function()
		TweenService:Create(row, Theme.Tweens.Fast, { BackgroundTransparency = isActive and 0.9 or 1 }):Play()
		TweenService:Create(overlay, Theme.Tweens.Fast, { BackgroundTransparency = isActive and 0.45 or 1 }):Play()
		playHover.Visible = false
		eq.Visible = isActive
	end)
	row.MouseButton1Click:Connect(function()
		if onPlay then
			onPlay(item)
		end
	end)

	return row
end

function Components.showToast(toastContainer, message)
	for _, c in ipairs(toastContainer:GetChildren()) do
		if c:IsA("Frame") then
			c:Destroy()
		end
	end

	local toast = Instance.new("Frame")
	toast.AutomaticSize = Enum.AutomaticSize.X
	toast.Size = UDim2.fromOffset(0, 40)
	toast.BackgroundColor3 = Theme.Colors.BgPopup
	toast.BackgroundTransparency = 1
	toast.Parent = toastContainer
	Components.corner(toast, Theme.Radii.Card)
	Components.stroke(toast, Theme.Colors.Divider, 0.85, 1)
	Components.padding(toast, 0, 16, 0, 16)

	local lbl = Components.label(toast, message, 13, "Medium", Theme.Colors.TextPrimary)
	lbl.AutomaticSize = Enum.AutomaticSize.X
	lbl.Size = UDim2.new(0, 0, 1, 0)
	lbl.TextTransparency = 1

	TweenService:Create(toast, Theme.Tweens.Fast, { BackgroundTransparency = 0.05 }):Play()
	TweenService:Create(lbl, Theme.Tweens.Fast, { TextTransparency = 0 }):Play()

	task.delay(2.8, function()
		if not toast.Parent then
			return
		end
		local t = TweenService:Create(toast, Theme.Tweens.Fast, { BackgroundTransparency = 1 })
		TweenService:Create(lbl, Theme.Tweens.Fast, { TextTransparency = 1 }):Play()
		t:Play()
		t.Completed:Wait()
		if toast.Parent then
			toast:Destroy()
		end
	end)
end

return Components

end

__YTM_MODULES["ui/icons"] = function()
local Config = require("core/config")
local Http = require("core/http")
local Storage = require("core/storage")
local Theme = require("ui/theme")
local IconData = require("ui/icon_data")

local Icons = {}

local ASSET_BASE = "https://raw.githubusercontent.com/JustASocial/youtube-music-to-rblx/main/assets/icons"

local ALIASES = {
	library = "library_music",
	play = "play_arrow",
	skip_prev = "skip_previous",
	volume_high = "volume_up",
	volume_mute = "volume_off",
	check = "download_done",
	chevron_down = "keyboard_arrow_down",
	chevron_up = "keyboard_arrow_up",
	plus = "add",
	pin = "push_pin",
	video = "smart_display",
	music = "music_note",
	minimize = "remove",
	expand = "keyboard_arrow_up",
	collapse = "keyboard_arrow_down",
	logo = "ytm_logo",
}

local B64_ALPHABET = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/"
local B64_LOOKUP = {}
for i = 1, #B64_ALPHABET do
	B64_LOOKUP[string.sub(B64_ALPHABET, i, i)] = i - 1
end

local function base64Decode(input)
	local out = {}
	local acc, bits = 0, 0
	for i = 1, #input do
		local ch = string.sub(input, i, i)
		local value = B64_LOOKUP[ch]
		if value then
			acc = acc * 64 + value
			bits = bits + 6
			if bits >= 8 then
				bits = bits - 8
				local byte = math.floor(acc / 2 ^ bits) % 256
				out[#out + 1] = string.char(byte)
				acc = acc % 2 ^ bits
			end
		end
	end
	return table.concat(out)
end

local memoryCache = {}
local pendingCallbacks = {}

local function resolveName(name)
	return ALIASES[name] or name
end

-- Writes the embedded PNG to disk when the cached copy is missing or truncated.
-- A half-written file is exactly what makes a single icon disappear after a
-- flaky download, so the size is compared on every cold start.
local function ensureLocalFile(iconName)
	local path = string.format("%s/%s_v2.png", Config.ICONS_DIR, iconName)
	local encoded = IconData[iconName]
	if not encoded then
		return nil
	end
	local bytes = base64Decode(encoded)
	if #bytes < 64 then
		return nil
	end
	local existing = Storage.readFile(path)
	if existing and #existing == #bytes then
		return path, bytes
	end
	if Storage.writeFile(path, bytes) then
		return path, bytes
	end
	return nil
end

function Icons.getAssetAsync(name, callback)
	local iconName = resolveName(name)
	if memoryCache[iconName] then
		callback(memoryCache[iconName], true)
		return
	end

	local filePath = ensureLocalFile(iconName)
	if filePath then
		local asset = Storage.getAsset(filePath)
		if asset then
			memoryCache[iconName] = asset
			callback(asset, true)
			return
		end
	end

	if pendingCallbacks[iconName] then
		table.insert(pendingCallbacks[iconName], callback)
		return
	end
	pendingCallbacks[iconName] = { callback }

	task.spawn(function()
		local url = string.format("%s/%s.png", ASSET_BASE, iconName)
		local bytes = Http.getBytes(url)
		local asset = nil
		local path = string.format("%s/%s_v2.png", Config.ICONS_DIR, iconName)
		if bytes and #bytes > 64 then
			if Storage.writeFile(path, bytes) then
				asset = Storage.getAsset(path)
			end
		end
		if asset then
			memoryCache[iconName] = asset
		end
		local list = pendingCallbacks[iconName] or {}
		pendingCallbacks[iconName] = nil
		for _, cb in ipairs(list) do
			cb(asset, asset ~= nil)
		end
	end)
end

function Icons.getAsset(name)
	local asset = memoryCache[resolveName(name)]
	if asset then
		return asset
	end
	local path = ensureLocalFile(resolveName(name))
	return path and Storage.getAsset(path) or nil
end

function Icons.apply(imageLabel, name, color, preserveColor)
	imageLabel.ScaleType = Enum.ScaleType.Fit
	imageLabel.ResampleMode = Enum.ResamplerMode.Default
	if not preserveColor then
		imageLabel.ImageColor3 = color or Theme.Colors.TextPrimary
	else
		imageLabel.ImageColor3 = Color3.new(1, 1, 1)
	end

	-- Local first: the PNG is already on disk, so the icon paints on this frame.
	local immediate = Icons.getAsset(name)
	if immediate then
		imageLabel.Image = immediate
		imageLabel.ImageTransparency = 0
		return
	end

	Icons.getAssetAsync(name, function(asset, ok)
		if not imageLabel.Parent then
			return
		end
		if ok and asset then
			imageLabel.Image = asset
			imageLabel.ImageTransparency = 0
		end
	end)
end

return Icons

end

__YTM_MODULES["ui/icon_data"] = function()
-- Auto-generated by scripts/generate-icon-data.mjs. Do not edit.
-- Base64 PNGs for every Material Symbol shipped with the project.
return {
	["add"] = "iVBORw0KGgoAAAANSUhEUgAAAIAAAACACAYAAADDPmHLAAADVUlEQVR4nO3cQW1VURhF4XMVUBzgABxQHBQlPBzUAdQBDloHvEpAAUgoCh5rh5D+g74w4oZ07S+5OeO/ewWY0G2VWgOQawByDUCuAcg1ALkGINcA5BqAXAOQawByDUCuAcg1ALkGINcA5BqAXAOQawByDUCuAcg1ALkGINcA5BqAXAOQ0wZwOp0ueF7zxbdt2x54dZQBMP4Hnuu11gVfPPBdE8ENr4ouAMa/4rnle8p7Irjj1TAGcFxrveV7yv22bZdLxBjAiecsAlD9TFTHBvs3gEF1bLB/AxhUxwb7N4BBdWywfwMYVMcG+zeAQXVssH8DGFTHBvs3gEF1bLB/AxhUxwb7N4BBdWywfwMYVMcG+zeAQXVssH8DGFTHBvs3gEF1bLB/AxhUxwb7N4BBdWywfwMYVMcG+zeAQXVssH8DGFTHBvs3gEF1bLB/AxhUxwb7N4BBdWywfwMYVMcG+zeAQXVssH8DGFTHBvs3gEF1bLB/AxhUxwb7N4BBdWywfwMYVMcG+zeAYfdj+flf8Xzgu1w1HddaN/R3x7ubXQNg/APPJ7467yMRfObdxW4BMP4Fz3e+vHXeAwG85N3FngFcrrW+8tXfvdu27bh20AD+T++2ZxhA/uj/sdZ6wVfn/eR7RQAPvP/cbgEEERx4PvHVec/zH4F/EMEVz4HvLV89uuf7zPh3vLvZ+FQI8MRzFgOofiaqY4P9G8CgOjbYvwEMqmOD/RvAoDo22L8BDKpjg/0bwKA6Nti/AQyqY4P9G8CgOjbYvwEMqmOD/RvAoDo22L8BDKpjg/0bwKA6Nti/AQyqY4P9G8CgOjbYvwEMqmOD/RvAoDo22L8BDKpjg/0bwKA6Nti/AQyqY4P9G8CgOjbYvwEMqmOD/RvAoDo22L8BDKpjg/0bwKA6Nti/AQyqY4P9G8CgOjbYvwEMqmOD/RvAoDo22L8BDKpjg/0bwKA6Ntj/uM7/1/T7bdsul4gxgCueW76nvCeAO14NXQBBBAee6/X462rya1kOjP9lySgDCCK44HnDl7/3j0tKG0D91gDkGoBcA5BrAHINQK4ByDUAuQYg1wDkGoBcA5BrAHINQK4ByDUAuQYg1wDkGoBcA5BrAHINQK4ByDUAuQYg1wDkfgHVA0SQejN44gAAAABJRU5ErkJggg==",
	["chevron_left"] = "iVBORw0KGgoAAAANSUhEUgAAAIAAAACACAYAAADDPmHLAAAC00lEQVR4nO3dbVFbYRCG4V0HSEBCHZQoqISCgoKC1kGpgiIBByUOggMkgAK6O8DwlZy8J8mf3ee+ZnZeAc89+Zc5bpBGAOIIQBwBiCMAcQQgjgDEEYA4AhBHAOIIQBwBiCMAcQQgjgDEEYA4AhBHAOIIQBwBiCMAcQQgjgDEEYA4AhBHAOIIQBwBiCMAcQQgjgDEEYA4AhBHAAMeHx9/xHNsZvdxt+5+HW8LHocNYvijeP7FfYl76yoiOIu3PI/DGhPjv7iICC7jLY0A1hgYPy3d/cSKI4APBsdPDxHAUbylEcAbM8ZPS+cXoI+Z46eFu99YcQQQdhj/zN2vrAH5AJTHT9IBqI+fZANg/CeSATD+K7kAGP89qQAY/zOZABh/PYkAGH+z9gEw/rTWATD+dm0DYPwxLQNg/HHtAmD8eVoFwPjztQmA8XfTIgDG3135ABh/P6UDYPz9lQ2A8Q+jZACMfzjlAmD8w6oYwHk8v+NGnDnjT6oYwI2ZfY3b5iLGv4wXEyoGcB3Pt7htVnELd7+PFxtUDODUzP7GjVjFLZwINioXQIoIrszse9yIVdzCiWCtkgEkIjiMsgEkIthf6QASEeynfACJCHbXIoBEBLtpE0AigvlaBZCIYJ52ASQiGNcygEQEY9oGkIhgu9YBJCKY1j6ARASbSQSQiGA9mQASEXwmFUAigvfkAkhE8EoygEQET2QDSEQgHkBSj0A+gKQcAQE8mxnBTQSwiLc8j8OzmRG0+OMJAXwwI4Kl88mYngYjWDoB9DUQwZ8I4Dze0ghgwkQED3HHEcB9vKURwBYRwS8z+xn34jbuNMZfxVseAQyKEE7M7C6Gv7NGCEAcAYgjAHEEII4AxBGAOAIQRwDiCEAcAYgjAHEEII4AxBGAOAIQRwDiCEAcAYgjAHEEII4AxBGAOAIQRwDiCEAcAYgjAHEEII4AxBGAOAIQRwDiCEDcf+YYUJD4L8YtAAAAAElFTkSuQmCC",
	["chevron_right"] = "iVBORw0KGgoAAAANSUhEUgAAAIAAAACACAYAAADDPmHLAAAC3ElEQVR4nO3ScXETURSF8XcVtBLAQRzAKmBQwEQBwQFVUCRUQlEADroOQEJQEM6dhmlCdrO7Sf9573y/mTtXwPmiwBoBmCMAcwRgjgDMEYA5AjBHAOYIwBwBmCMAcwRgjgDMEYA5AjBHAOYIwBwBmCMAcwRgjgDMEYA5AjBHAOYIwBwBmCMAcwRgjgDMEYA5AjBHAOYIwFz1Aex2u5XeO92t7ntE9PqYqeoANP693kZ36KGU8kUhbPUxodoANP5GLwMY0uu6IIJJNQfwpLfSjel1XRDBWTUHsNOb0uu6IIJRNQeQo97opvS6LohgUM0BbPTudXP0ui6I4ES1ASRF8FBK+aSbo9d1QQRHqg4gEcF1qg8gEcHlmgggEcFlmgkgEcFyTQWQiGCZ5gJIRDBfkwEkIpin2QASEUxrOoBEBOc1H0AignEWASQiGGYTQCKCU1YBJCI4ZhdAIoIXlgEkInhmG0AiAvMAknsE9gEk5wgIYM81AgI44BgBAfxnYQSPCuCjfrUIYMDCCLqI+FkqRQAjFkRwFxFfS6UIYIDGv9X7oVvpptwFAbRj4fjpbUT8LpUigAMXjL+OiIdSMQLYcxw/EYC4jp/sA3AeP1kH4D5+sg2A8Z9ZBsD4L+wCYPxjVgEw/imbABh/mEUAjD+u+QAY/7ymA2D8ac0GwPjzNBkA48/XXACMv0xTATD+cs0EwPiXaSIAxr9c9QEw/nWqDoDxr1dtAIz/OmoO4JveZ90c62D8QTUH8EvvTZm2DsYfFboqKYCt3o3unHUw/lk1B/Co90E3Zh2MP6nmAFZ6T7oh62D8WaoNICmC96WUR92NLv3RbRh/vqoD+GcfQuo1/lYfMzURAC5HAOYIwBwBmCMAcwRgjgDMEYA5AjBHAOYIwBwBmCMAcwRgjgDMEYA5AjBHAOYIwBwBmCMAcwRgjgDMEYA5AjBHAOYIwBwBmCMAcwRgjgDMEYA5AjD3F82dUpBwjMhrAAAAAElFTkSuQmCC",
	["close"] = "iVBORw0KGgoAAAANSUhEUgAAAIAAAACACAYAAADDPmHLAAAFWklEQVR4nO2d3W0bVxCF51YQdmCXsKkgYgWmK7BTQZIKonSQVBC5AtMVaFxBVILdwaYC+Qx0LmADkkhR1N6dnw84mCfv7sz5HswnNSlSUwIkpwRITgmQnBIgOSVAckqA5JQAySkBklMCJKcESE4JkJwSIDklQHJKgOSUAMkpAZJTAiSnBEhOCZCcEiA5JUBySoDklADJKQGSUwIkpwRITgmQnBIgOUMFuL293WG8QzaIisg/rbUZMyzYeYPxG3IhIjPyobW2xxzCMAFwiH8x3suPfBGRtzjIDWY4sPOE8RF5LT9yhZ1/xVychiwODrHDsEPcx4xsWzAJsPOEcY1skPsw8feYizJKAFv0DfIQM7JtQSTAvhPGY+Ubn7DvDnNRRgmgIvIL8hgzsm3OJcCuE8Y1skEe43Nr7UIWZpQAlyLyJ3KIGdk2pxJgzwnjGtkgh/gDe/6NuSijBNhg3CCvkEPMyLY5kwA7ThjXyAY5xFdkwo4z5qI0ZAg8kIrIT8ghZmTbnEjA3Y4t/3/kYtRuwwQweCiVQBJwJxflG0MFMHgwlQAScBc35RvDBTB4OBXHEnAHV+UbqxDA4AFVHErAb3dXvrEaAQweUsWRBPxml+UbqxLA4EFVHEjAb3VbvrE6AQweVmXFEvAbXZdvrFIAgwdWWaEE/Db35RurFcDgoVVWJAG/KUT5xqoFMHhwlRVIwG8JU76xegEMHl5loAT8hlDlGy4EMFiAygAJ+O5w5RtuBDBYhMqCEvCdIcs3XAlgsBCVBSTgu8KWb7gTwGAxKi8oAd8RunzDpQAGC1J5AQn47PDlG24FMFiUyhkl4DNTlG+4FsBgYSpnkIDPSlO+4V4Ag8WpPEMCPiNV+UYIAQwWqHKCBPy36co3wghgsEiVJ0iAGCnLNxoSihMkMDbIIcKVb4QTwHiiBMcQsnwjpADGGSUIW74RVgDjDBKELt8ILYDxDAnCl2+EF8A4QYIU5RuZBDj2p54xI9tWAvjnhPI7M7JtwSUILcAzyu/MyLYFliCsAGcovzMj2xZUgpACnLH8zoxsW0AJwgnwxPLtf/vGMb8OZmTbgkkQSoATyr+QO1SSShBGgFPK70Xy36oklCCEACzwpPI7fIZKMgncC8DinlV+h89SSSSBawFY2FnK7/CZKkkkcCsAizpr+R0+WyWBBC4FYEEvUn6H71AJLoE7AVjMi5bf4btUAkvgSgAWskj5Hb5TJagEbgRgEYuW3+G7VQJK4EIAFjCk/A6/QSWYBKsXgIcfWn6H36ISSIJVC8CDr6L8Dr9JJYgEqxWAh15V+R1+m0oACVYpAA+8yvI7/EYV5xKsTgAedtXld/itKo4lWJUAPKiL8jv8ZhWnEqxGAB7SVfkdfruKQwlWIQAP6LL8DndQcSbBcAF4ONfld7iLiiMJhgrAg4Uov8OdVJxIMEwAHipU+R3upuJAgiEC4EAbjP+Q13IYV+V3sOOEoXKcBF9E5GfsOGMuSkMWB8e5lOP+dKzL8jvYc8JQOU6Cv1prl7IwowRQOfzHo12X38GuE4bKYQk+t0R/PHqP8QZ5iBDld7DvhKHyuASfsO8Oc1FGCWCLfkTuI1T5Hew8Yag8LMFb7LzHXJQhAhg4yJWIvEO+5yuywyFuMMOBnSeMPfIK+Z4PrbX3MoCGDAMH2WG8l7ufgnvkCoeYMcOCnTcYvyMXcvcT0HbeYw5hqADFeEqA5JQAySkBklMCJKcESE4JkJwSIDklQHJKgOSUAMkpAZJTAiSnBEhOCZCcEiA5JUBySoDklADJKQGSUwIkpwRITgmQnBIgOSVAckqA5JQAySkBklMCJOcbXUPwny3/d0cAAAAASUVORK5CYII=",
	["download"] = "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",
	["download_done"] = "iVBORw0KGgoAAAANSUhEUgAAAIAAAACACAYAAADDPmHLAAAEaUlEQVR4nO3c4W0bRxCG4dkKsh1EriCbDpgKopTACuJ0kBLcgd1BlAp0HUQdhKogdAXMOyENKLLJO1LcvT3O9wCD8R9Rh5sXkH9YTiahKYDgFEBwCiA4BRCcAghOAQSnAIJTAMEpgOAUQHAKIDgFEJwCCE4BBKcAglMAwSmA4BRAcAogOAUQnAIITgEEpwA6sdvtMusjszKzLTOY2W8pJf9zNQqgAxy/sB6ZzLy0Zd6lihEogJmdOP4XfxLAPbsKBTCjCcf/DwFUu1O1D5bTph7fcf9qd6r2wXLcOceHfgTckjOP/5kpBLCxShRAQxccf8Xxn9jVKIBGejy+UwAN9Hp8pwAq6/n4TgFU1PvxnQKoZAnHdwqggqUc3ymAK1vS8Z0CuKKlHd8pgCtZ4vGdAriCpR7fKYA3WvLxnQJ4g6Uf3ymAC93C8Z0CuMCtHN8pgDPd0vGdAjjDrR3fKYCJbvH4TgFMcKvHd80COLxEW8qL+eLw3Dd5fFc9AF7gyva/8nRne1tmnVJ6YHeNZy+sRyYzYxZ3fJeYakZe4Dql9Mk6NfLsry3y+K52AA+sn5lj1qnDCHjuwrr547vaAfzDyswp69RRBDxzYYU4vqsdwMbMvmfGrFMHEfC8hfXIZGbM4o/vagfwgfUrM8U6zRgBz1pYoY7vageQWYOZ/cBMsU4zRMBzFla447uqAThebmYN1mkEPF9hhTy+qx6A4yVn1mCdRcBzFVbY47smAThedmYN1kkEPE9hhT6+axaA46Vn1mAzR8BzFFb447umAThefmYNNlMEfP/C0vEPmgfgOEJmDdY4Ar5vYen4L8wSgOMYmTVYowj4foWl478yWwCOo2TWYJUj4PsUlo7/DbMG4DhOZg1WKQI+v7B0/CNmD8BxpMwa7MoR8LmFpeOf0EUAjmNl1mBXioDPKywdf0Q3ATiOllmDvTECPqewdPwJugrAcbzMGuzCCPj6wtLxJ+ouAMcRM2uwMyPg6wp/1vHP0GUAjmNm1mDTI/jdzN4zmRmj4x90G4C7IIIpdPwXug7AXTkCHf+V7gNwV4pAx/+GRQTg3hiBjn/EYgJwF0ag45+wqADcmRHo+CMWF4CbGIGOP8EiA3AjEej4Ey02AHeI4JP9//cPn5l7HX+axCweIazMrDBPPhx/y5YJbiIAuZwCCE4BBKcAglMAwSmA4BRAcAogOAUQnAIITgEEpwCCUwDBKYDgFEBwCiC4WQLY7XZ3Nu3/EI7kOaW0scaaBsDhM+sjc8/I1x6YdWr4L5paB/AH656R4x4I4Bd2E80C4Ph3ZvY3I+PepUY/DloGsLL97+7LuJ9SSoM10DKAwvqLkXE/EsATu7pmATgi2Jj+9j/mOaV0Z40kphkCKKzBzL5j5GufmRUBPLGbaBqAI4LMes/c2X7EbGP7+cDxt+xmEiOBKYDgFEBwCiA4BRCcAghOAQSnAIJTAMEpgOAUQHAKIDgFEJwCCE4BBKcAglMAwSmA4BRAcAogOAUQ3L8b1f2Qco1B6gAAAABJRU5ErkJggg==",
	["explore"] = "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" .. "paHUAX3+hY3Fj6k2fM//TusBMDCcTPxDsJTyCnLHkHY2CPRm+hqLSCh+TLXlzTco6gQGlUp5Zp8gHwo0QTsTBHoJsCuUikgo/lzTywRvHUWdweAiLBO/h8OvZMJHR4b3iLcO9V9gyYcC5MsrSqh/gXeCok5hiAE2QebSuSkFmn3omYEupQE+av2JYinPdvP3TTGhTam1wDuj8wB8wnATLBP/W8LvWEr5CWLxoRWDNu4M9YRS/rYhQqGUm27+vC0rNKKeTHYARTsDQw+wsZT30yZYSikboZRqgjs0ZvMLfCdQtHMQhAiboJ/oEJgjc9Yv8J1C0c5CEGLhjJH9DcIcmTM+lx1F0c6zh0GYo53e+E8U7Q0EIcJGKEEnaJdYoRmasPELfC/YqwB8hTAkWCp+3y00wSOasemZ7CF7G4BPCEKAxfKvfqAmeUa5fIiNL/C9Ze8D8J2PQEQolvJFTfShE+TDCi3QUkrlwt/3fcO/c3ABsPElHDYObpNtHFUAen6lD8CR0wfgyOkDcOT0AThy+gAcOX0Ajpw+AEdOH4Ajpw/AkfM/eihlzGawbogAAAAASUVORK5CYII=",
	["home"] = "iVBORw0KGgoAAAANSUhEUgAAAIAAAACACAYAAADDPmHLAAAFJElEQVR4nO2d23HdRhBEeyIQMjAdgaAIBGSgDAxEYCoCkxGIisAIQRkYG4GgCHydARQB3VugSn+6S3IXr+lT1dV/rJqdgwV/QBqEaySAcySAcySAcySAcySAcySAcySAcySAcySAcySAcySAcySAcySAcySAcySAcySAcySAc9wJ8Pj4eAPgL+YGQM1EJuYC4N7MLnCEMS7g4itWXPwt8yvuAHymCDP79LgQgMuvWX8zsVOYmN7MYp+a0wvA5XcAPjEV8xxm5iMlGHBiTisAF1+x4uI7vI4Biwgz+3ScUgAuv2Y958q/xsT0dsJXwukE4PI7LE9+xeRkZuJNMOBEnEYALr5ixcV3KMuARYSZfXhOIQCXX7NyXvnXmJjeTvBKOLwAXH6H5cmvmDWZmXgTDDgwhxWAi69YcfEdtmXAIsLMPhyHFIDLr1lrXvnXmJjeDvhKOJwAXH6H5cmvmD0xM/EmGHAgDiMAF1+x4uI77JsBiwgze/ccQgAuv2bt6cq/xsT0doBXwu4F4PI7LE9+xRyJmYk3wYAds1sBuPiKFRff4dgMWESY2btjlwJw+TXrSFf+NSamtx2+EnYnAJffYXnyK+ZMzEy8CQbsiN0IwMVXrLj4DudmwCLCzN6cXQjA5desM13515iY3nbwSthcAC6/w/LkV4wnZibeBAM2ZDMBuPiKFRffwTcDFhFm9upsIgCXX7M8XfnXmJjeNnglrC4Al99hefIrRvxkZuJNMGBFVhOAi69YcfEdxK8YsIgws4uzigBcfs3SlZ/OxPS2wiuhuABcfoflya8Ykc7MxJtgQEGKCvC0/Pjki5fTW0EJignA5TcA/mHE62nNbEQBSgrwL+sGIgcXCvA7OzvGZIfLr1lfGZGPd5RgYmellAB3WD7FFvm4N7M7ZKaUAAOAPxiRj88U4JadlVICjADeMyIfwcwaZEYCHIdgEsA1wSSAa4JJANcEkwCuCSYBXBNMArgmmARwTTAJ4JpgEsA1wSSAa4JJANcEkwCuCSYBXBNMArgmmARwTTAJ4JpgEsA1wSSAa4JJANcEkwCuCSYBXsQ3ZmZeQsW8ZfZAMAnwLOLiOx7axH4xnKVmDdhehGASIJnvzA0PbGa/Gs5TsS4A3jBbEUwCJHNvmT+j4kx32PZzt2ASIJneMn9Tz5k6bPu3DoJJgGRay/w9PWdqsO3fOwgmAZJpTQIkIQES4UwNJEAaPKwREiA3wSRAMq1JgCQkQCKcqYEESIOHNUIC5CaYBEimNQmQhARIhDM1kABp8LBGSIDcBJMAybQmAZKQAIlwpgYSIA0e1ggJkJtgEiCZ1iRAEhIgEc7UQAKkwcMaIQFyE0wCJNOaBEhCAiTCmRpIgDR4WCMkQG6CSYBkWpMASUiARDhTAwmQBg9rhATITTAJkExrEiAJCZAIZ2ogAdLgYY2QALkJdiABHlh/MlvR2vkEONQ/jeqw7WdUrZ1PgN4yf+4WKSVAzfrKbEVr5xPgHWea2FkpIkCEBzZiu98DWjuXAMEKvP8jJQW4wfJ/8N8wa9PaeQSIf+ug5jwXFKCYABEeWof1fxf4zsOq2FnhLPFnXrC+0L0VePf/oKgAER5czfrC/MaswUce2AM7O5zllvWJWYP/mA+cZWIXw5ji8OAqVgdeZU95y+QmMA88sC/sYnCWD6xb5j2Tm2/M9JSBs8zsohgjHCMBnCMBnCMBnCMBnCMBnCMBnCMBnCMBnCMBnCMBnCMBnCMBnCMBnCMBnCMBnPM/PAu2n31Br5EAAAAASUVORK5CYII=",
	["keyboard_arrow_down"] = "iVBORw0KGgoAAAANSUhEUgAAAIAAAACACAYAAADDPmHLAAAD60lEQVR4nO3Y8W0eRRCG8Z0OtgToYOkgXwfpAFqgAqADSrjtIB1sSrgOoAPcgXlGFhJCIV47Tr7de9+fNJq/Yt/dPFKURDFpDkCcAxDnAMQ5AHEOQJwDEOcAxDkAcQ5AnAMQ5wDEOQBxDkCcAxDnAMQ5AHEOQJwDEOcAxDkAcQ5AnAMQ5wDEOQBxDkCcAxDnAMQ5AHEOQJwDEOcAxDkAcQ5AnAMQ5wDEOQBxDkCcAxDnAMQ5AHEOQJwDEOcAxDkAcQ5A3FIBPD4+NtYvzLtSygPzgfktIh7YW+Kd8n3eM5X5WJ7e58+yiGUC4EO9K6UM5r9O5habRcD7VFa+T2P+7YG5RcTJvruVAviLVZlPOZlbbBIB71JZnzr+P07e5Qf23S0RAB/sXXn6YJ9zMrdYPALepbLyXRrzOd/HAn8V7BRAOplbLBoB71FZ+R6Nec4tIj6WO1slgO9KKX8wM07mFotFwDtU1mAa8yyef4lvv8RDJD7gr+XpXwAzTuYWi0TAs1fWYBoz42ee/Xf23S0TQOJDHqWUH5kZJ3OLO0fAM1fWYBozo0fET2URSwWQ+KBH2SQCnrWyBtOYGT0WOn5aLoDEhz3K4hHwjJU1mMbM6LHY8dOSASQ+8FEWjYBnq6zBNGZGjwWPn5YNIPGhj7JYBDxTZQ2mMTN6LHr8tHQAiQ9+lEUi4FkqazCNmdFj4eOn5QNIfPij3DkCnqGyBtOYGT0WP37aIoDEAY5ypwj43ZU1mMbM6LHB8dM2ASQOcZRvHAG/s7IG05gZPTY5ftoqgMRBjvKNIuB3VdZgGjOjx0bHT9sFkDjMUb5yBPyOyhpMY2b02Oz4acsAEgc6yleKgJ9dWYNpzIweGx4/bRtA4lBHeeMI+JmVNZjGzOix6fHT1gEkDnaUN4qAn1VZg2nMjB4bHz9tH0DicEf5wgj4GZU1mMbM6LH58dMlAkgc8CivjIA/W1mDacyMHhc4frpMAIlDHuWFETBpMI2Z0eMix0/BXMorIkiNmdHjQsdPlwsgvTCCWT0udvx0yQDSG0fQ44LHT5cNIL1RBD0uevx06QDSF0bQ48LHT5cPIL0ygh4XP36SCCC9MIIeAsdPMgGkyQh6iBw/SQWQnomgh9Dxk1wA6X8i6CF2/CQZQCKC/N+/90z6wPFPthzZAOyJAxDnAMQ5AHEOQJwDEOcAxDkAcQ5AnAMQ5wDEOQBxDkCcAxDnAMQ5AHEOQJwDEOcAxDkAcQ5AnAMQ5wDEOQBxDkCcAxDnAMQ5AHEOQJwDEOcAxDkAcQ5AnAMQ5wDEOQBxDkCcAxDnAMQ5AHEOQJwDEOcAxDkAcQ5AnAMQ5wDE/Q2n8z6QqD+BxAAAAABJRU5ErkJggg==",
	["keyboard_arrow_up"] = "iVBORw0KGgoAAAANSUhEUgAAAIAAAACACAYAAADDPmHLAAAD4UlEQVR4nO2c0W0dNxRE7+2AJaSDbCqItgOrAruDlJCUkBLICqIOViVsOkgqsDqQjyETsA0bomVJb5czBxjMl94jOQeCvpRhpLEA4lgAcSyAOBZAHAsgjgUQxwKIYwHEsQDiWABxLIA4FkAcCyCOBRDHAohjAcSxAOJYAHEsgDgWQBwLII4FEMcCiGMBxLEA4lgAcSyAOBZAHAsgjgUQxwKIYwHEsQDiWABxLIA4FkAcCyCOBRDHAohjAcSxAOJYAHEsgDiyAtzf37+lruKB28xstBxJpGD4Qv1DruJLbiPiGhHuaBmkBPg0/kYW8i12sqaQBDICDIzf2cmaIhJICPAD43d2sqaABNML8ITxOztZc3IJphbgJ8bv7GTNiSWYVoBnGL+zkzUnlWBKAZ5x/M5O1pxQgukEeIHxOztZczIJphLgCeM38pG3ZISdrDmRBEmm4CnjZ+a7AH62hqgEUwjAgIXayEJGaPlp/A6fUUNQgtMLwHCF2shCRmj51fgdPquGmASnFoDBCrWRhYzQ8jvjd/jMGkISnFYAhirURhYyQstHxu/w2TVEJDilAAxUqI0sZISWg+N3+I4aAhKcTgCGKdRGFjJCyx8cv8N31ZhcglMJwCCF2shCRmj5xPE7fGeNiSU4jQAMUaiNLGSElj85fofvrjGpBKcQgAEKtZGFjNDymcbvcIYaE0pweAF4+EJtZCEjtHzm8TucpcZkEhxaAB68UBtZyAgtX2j8DmeqMZEEhxWAhy7URhYyQssXHr/D2WpMIsEhBeCBC7WRhYzQ8pXG73DGGhNIcDgBeNhCbWQhI7R85fE7nLXGySU4lAA8aKE2spARWl5o/A5nrnFiCQ4jAA9ZqI0sZISWFx6/w9lrnFSCIwnwN/UHGaHlQcbvcP4a4xLccP5r+uIcQgAer1DvyQgtDzZ+h3vUGJfgN+6x0xflKAJcxcOv/8doedDxO9ylxpgE19zlhr4oRxGgUI/9Bmh58PE73KfG4xKsmXkbF+YQAnyER7uNiN/Jt2h5kvE73KfG9yX4l/ss9MU5kgC/BH8ckV/J57Q82fgd7vRXRPxJPud/8oY77fTFSXIYeLBCvYuHf95wR254qBv6tHCnhXpDCvkvIip3uqMPwaEEMK+PBRDHAohjAcSxAOJYAHEsgDgWQBwLII4FEMcCiGMBxLEA4lgAcSyAOBZAHAsgjgUQxwKIYwHEsQDiWABxLIA4FkAcCyCOBRDHAohjAcSxAOJYAHEsgDgWQBwLII4FEMcCiGMBxLEA4lgAcSyAOBZAHAsgjgUQxwKIYwHEsQDiWABxLIA4FkAcCyDOB3aORpD1Y8bUAAAAAElFTkSuQmCC",
	["library_music"] = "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",
	["menu"] = "iVBORw0KGgoAAAANSUhEUgAAAIAAAACACAYAAADDPmHLAAAClElEQVR4nO3bUc3iUBRF4YMCigMkgAMcgJQZJSAFHOBgRgIOKAqY3QQF7eX+maz1JTtHQNdj76qEZgBwBgBnAHAGAGcAcAYAZwBwBgBnAHAGAGcAcAYAZwBwBgBnAHAGAGcAcAYAZwBwBgBnAHAGAGcAcAYAZwBwBgBnAHAGAGcAcAYAZwBwTQJ4v9/bqjpnh6oaMn3PmN2r6vdqtXrUQosD+Hz8P9mQqZ8x2y+NoEUA15xjpv5uCeCUO1uLAJ45Q6b+xgSwyZ2tRQBjzjpTf68EMOTO1iKAa84xU3+3BHDKna1FANuq+putM/XzynYJ4FELLA5g8ongkh3KEL5t+vD3qvq19ONPmgSg/5cBwBkAnAHAGQCcAcAZAJwBwBkAnAHAGQCcAcAZAJwBwBkAnAHAGQCcAcAZAJwBwDUJ4PNT6Dk7lI9Evm3M7uXbQLwx2y+NoEUA15xjpv5uCeCUO1uLAJ45Q6b+xgSwyZ2tRQBjzjpTf68EMOTO1iKAa84xU3+3BHDKna1FANvybeBPeGW7BPCoBRYHMPlEcMkOZQjfNn34e/k2UC0YAJwBwBkAnAHAGQCcAcAZAJwBwBkAnAHAGQCcAcAZAJwBwBkAnAHAGQCcAcAZAFyTAD4/hZ6zQ/lI5NvG7F6+DcQbs/3SCFoEcM05ZurvlgBOubO1COCZM2Tqb0wAm9zZWgQw5qwz9fdKAEPubC0CuOYcM/V3SwCn3NlaBLAt3wb+hFe2SwCPWmBxAJNPBJfsUIbwbdOHv5dvA9WCAcAZAJwBwBkAnAHAGQCcAcAZAJwBwBkAnAHAGQCcAcAZAJwBwBkAnAHAGQCcAcAZAJwBwBkAnAHAGQCcAcAZAJwBwBkAnAHAGQCcAcD9A0fRioHicvUzAAAAAElFTkSuQmCC",
	["more_vert"] = "iVBORw0KGgoAAAANSUhEUgAAAIAAAACACAYAAADDPmHLAAADeElEQVR4nO3dbVEjQRSF4XsVEBTsoGCDAiYOwAE4IAoICoiDxQFxQFBAVsEOCggKsqdr9oslpGb+9nueqltXQL9FwlRNJ8PQHACcA4BzAHAOAM4BwDkAOAcA5wDgHACcA4BzAHAOAM4BwDkAOAcA5wDgHACcA4BzAHAOAA4ZwG63ayLiTDPVFBvNU2Z2AYMLQId/o7WI/RaK4FYbIzUYOvxHrTYOWyuCmTZCahB0+Ndad5oh5opgqV09UgCvWhPNEFsFcKxdPUQAOvyp1rNmjFNFsNGuGiWAc60HzRizzFxH5SgBtBFRvgCOMUsHUAcFMNF61YxxrAC22lVDBFAognX0D3+GeMrMNgBIATTRP/E70hzypmkUwFa7epgACkUw1Vppvmj2edGc6/A32gipQVEEE62lZqr5qim+a9bRPwreamPgArD3HACcA4BzAHAOAM4BwDkAOAcA5wDgHACcA4BzAHAOAM4BwDkAOAcA5wDgHACcA4BzAHAOAM4BwDkAOGwAu/5NoT/vBSTwfqACF4AOvo2Ib5om3usi4ioBbwT/KzUYOvxFRNxoDpkrgqU2AiYAHX4bw+8ImCXkLwEpgB9aTQzTKYAT7eqlpno6/CYiSgBjnCTgiyElgHOtB80YswR8DDiAz10ogJV21SgBNOGPgL0QARSKoIvPbwb530tmNgGQGgQF0Ib/DfwAE0ChCK617jSHXGXmfUCgAigUQRsR9/Hx4+BFc6nDXwdIapAUQhP9RVFbTaeD7wIIG4D1HACcA4BzAHAOAM4BwDkAOAcA5wDgHACcA4BzAHAOAM4BwDkAOAcA5wDgHACcA4BzAHAOAM4BwDkAOFwAu/7Ho8vbQdNfU3TR/3j0PP3j0fXS4U+1HjRN7NdF/1r4RhshNQg6/CYinjUTzSFbzUlC/hKQAnjUamOYlQK40K4eIgAd/kTrVTPGsSLYaleNEkAbw+8G+G2WgDeFKQFcRn876BgXCmClXTVKAFOtZ80Ypwpgo101RACFIthqHWmGeNPhT7SrRwrgWutOM8RcASy1q4cJoFAE64g40xzylJltQKACKBTBIj6/Mfw2MxcBggugUARN9A+Fpppio1nr8LuAQQZgfzkAOAcA5wDgHACcA4BzAHAOAM4BwDkAOAcA5wDgHACcA4BzAHAOAM4BwDkAOAcA5wDgHADcT5jR1YF5Y+ziAAAAAElFTkSuQmCC",
	["music_note"] = "iVBORw0KGgoAAAANSUhEUgAAAIAAAACACAYAAADDPmHLAAAD1klEQVR4nO3d4VETURTF8XsrMFbgdmA6YFOBsQK2A7QC9nWQDowVECogVJBQgdhBqCCeR2TUGTUzwNt3s+f8Zu5cPzGj9x8mBCFuQk0BkFMA5BQAOQVATgGQUwDkFAA5BUBOAZBTAOQUADkFQE4BkFMA5BQAOQXw036/v8SaY6aYkraYlbsn7OocQw/Hv8FqbVhrRDDDrsox1HD8OdYVpoaZu6+tIgWw3/dmdompIbl7bxUpAAXATQGQUwDkFAA5BUBOAZBTAOQUADkFQE4BkFMA5CoHMHN9M6iuigFc4/j5O5FVKYDhA7jD5P8Q0lsACuB4AMmDHKsEBaAAuCkAcgqAnAIgpwDIKQByCoCcAiCnAMgpAHIKgJwCIKcAyCkAcgqAnAIgpwDIKQByCoCcAiCnAMgpAHIKgJwCIKcAyCkAcgqAnAIgpwDIKQByCoCcAiCnAMgpAHIKgJwCIKcAThQO15jZGSb/rr0JJmvtl7Ud3Nvhz/n38u2w/4CP05sCOA041gTrHNPZ897gcW1mCxz0GvsRPmZvCiA+HOocqzezxl7u3sw+47ArfNzeFEBcOFB+pOc3dmzs9S0wjrnA/EtyBVAHjj/H+oKZYGpJrgCGh+N3djh+bckVwLACHT9LrgCGg+NPsTaYKJIrgGHg+I0djj/BRJFcAQwDAVxhzTGRJFcA5eH4rZndYKJJrgDKQwD5+K3Fk1wBlIXjT7E2mIiSK4CyEMAC6wITUXIFUBYC2GBNMRElVwDl4PiNmX3DRJVcAZSDAFqL+ez/SXIFUA4C6CzOy75/k1wBlIMAevv/9+NrS64AylEAdSmA4z4igBX2KCmA42Ze+R2+S4oQQGexnwTOXAGUgwBaC/xlII5f/d+opOp/OQTQWNwXgr67e2Mj5pjqEMEW6z0mmq/u3tmIRQlggXWBiWbUXwFkUQKYYm0w0bxFADvs0QoRQIYI1nb4Wb8oko/4BaAnkQJoLc5XAw+YBgGM+tGfhQkgQwQrrA+Y2pITPPqzaAE0ZrbFvMHUcodpEcAOe/RCBZAhginWBlPDA6ZhOX4WLoAMEXQ2/MvD+fgtjr/FphEygGzgCPLxOxx/hU0lbAAZIphjLa3sc4I7TD7+FptO6AAyRDDFWlqZl4pvMXMcf4dNyTEnASF0dvgVMe8wL5Uf9Z9w+LWRO5kAMkQwwersMM/5jHCLWeLwS5NHjjlJiKExPGs3fArHTDDZGSZ7wGwx2b2ZrTBrHH6HLb852QDkdSgAcgqAnAIgpwDIKQByCoCcAiCnAMgpAHIKgJwCIKcAyCkAcgqAnAIg9wPbJwOflviV6QAAAABJRU5ErkJggg==",
	["notch"] = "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" .. "E28BQF8FLJUSzV3aJlhfBZw9e1YeAQAwO8nJycHS/4V2vx/Lo2MSACxf+g+JqwCgJAQky7S0srLyCXkN8PgXX3zBbwUAAGZFe/3rL/1J+f+3O3fu3CWPdPOPqxNl3AUAJSEgVaassrKyXw8NDd3X2dnJR4EAgBnRj/7y8vKMRYsWfdjQ0PAreRQ37/0ni8sAoCQEZAUCgV88//zzr3399dfZ8md5CgDAXybv+o0FCxZ0v/TSS0/Jn+Pqvf9kcRsA1OQQ0N/fn93b2ytPAQD4KT35L168WEfcb/4qrgOAkhBQ6PP5ihobG1/QSgCvAwAAU+nmr2V/PfmXlpa+WF5e3iqbf5v8VdyyQwDQmwEFUgn4a60EEAIAAJNN3vwvnPz/Tx5rt7+43ijiPgCoCyEgU0JA8HXA2NhYdk9PD1cEAcDm9KpfVlaWMX/+/NDmH9dl/8lsEQBCJAgEvwnYunXrxpMnT67p7+83aBYEAPakTX7kfb+Rmpr6+5qamu122vyVrQKAkhCQLlNmdXV1SWtr68Zvvvlm7tDQkMEPCAGAPTgcDr3iZ9x4441nioqKttfW1u6Vx30JCQnDMtuG7QKAkhCQLFOO3+9fUl9fv3F0dPS+U6dOGRoEaBoEAPFJm/voxr9w4UL9db8PKyoqthcXF58wDOO4bP5nZbYVWwYAJSFAvwtIk5Hh9XqXHzx4cOO3336bffr0aUPDwNjYGB8KAoDF6Qd+8n4/uOnPmzfPuOGGG7ofeOCB7R6Pp1n+ekDGiGz+tvyfvW0DQIgEgSSZlhiGkeLz+XL2799fpt8HyNqQQBB8NXD+/PlgZeD777+XpwAAs7ruuuuCJ/05c+YES/2y4RvXXHPNmZtuuunDVatWNZSXlx+Xf+2kjAHZ+G1d8k2QAXEhCKTLSJUxR6sCHR0dyyUMLJe18d1336X/8MMPWjEAAJjUtddeO3L99dcPy8n/tJT5u/Pz85svnPYnZIzKGLb7xh9CAJiGhAGHTJMHAMB6xkNDNn2dMQkBYIYkFCTLNEcGAMC8zstmf1Zm/AwCAAAANkQAAADAhggAAADYEAEAAAAbIgAAAGBDBAAAAGyIAAAAgA0RAAAAsCECAAAANkQAAADAhggAAADYEAEAAAAbIgAAAGBDBAAAAGzo/wFtgcNET/5csAAAAABJRU5ErkJggg==",
	["pause"] = "iVBORw0KGgoAAAANSUhEUgAAAIAAAACACAYAAADDPmHLAAAFSElEQVR4nO2d0Y2bZRBFv6kAU0G8lWSnArwVJKkgSyVsKmBTQUwFbEqgApYKcCoYjhVF4gWyCXfyG8090qf7eufq2PKbY5nRWIDhWIDhWIDhWIDhWIDhWIDhWIDhWIDhWIDhWIDhWIDhWIDhWIDhWIDhWIDhWIDhWIDhWIDhWIDhWIDhWIDhWIDhWIDhWIDhWIDhXKQAVbVfaz3j/SsR8Z7YHPo+Jz7HHxHxuC6M4F0EjLgjfuIdeDveU3lca90x7hvym0Hf18Qtb7+ezol35P1I3xO5OcHbHMY8ED/zdryv5WGt9SqaP2V03a+PXa/X13PivYqII7kpmwvAoAfiHU/BiXcVTZ8uuu6I33nnVHBD1yO5GZsK0DDomSOj3pBy6HsW9cBTceJdRZOwT2FrAe7XWi94auSfLLoeiLMAat5GxMu1EVsL8Cex46l5w6i3pAy63hGveWpOdP2e3ITNBGDQ/fr49d/B+4i4XkLo+7DWes7r4Cqaf7z+E1sKcL3W+pXXAoNKb6NvEV1kRDysDZCO9CWw5/WyAJ/IsABaGFR6G32L6CLDAmhhUOlt9C2iiwwLoIVBpbfRt4guMiyAFgaV3kbfIrrIsABaGFR6G32L6CLDAmhhUOlt9C2iiwwLoIVBpbfRt4guMiyAFgaV3kbfIrrIsABaGFR6G32L6CLDAmhhUOlt9C2iiwwLoIVBpbfRt4guMiyAFgaV3kbfIrrIsABaGFR6G32L6CLDAmhhUOlt9C2iiwwLoIVBpbfRt4guMiyAFgaV3kbfIrrIsABaGFR6G32L6CLDAmhhUOlt9C2iiwwLoIVBpbfRt4guMiyAFgaV3kbfIrrIsABaGFR6G32L6CLDAmhhUOlt9C2iiwwLoIVBpbfRt4guMiyAFgaV3kbfIrrIsABaGFR6G32L6CLDAmhhUOlt9C2iiwwLoIVBpbfRt4guMiyAFgaV3kbfIrrIsABaGFR6G32L6CLDAmhhUOlt9C2iiwwLoIVBpbfRt4guMiyAFgaV3kbfIrrIsABaGFR6G32L6CLDAmhhUOlt9C2iiwwLoIVBpbfRt4guMiyAFgaV3kbfIrrIsABaGFR6G32L6CLDAmhhUOlt9C2iiwwLoIVBpbfRt4guMiyAFgaV3kbfIrrIsABaGFR6G32L6CLDAmhhUOlt9C2iiwwLoIVBpbfRt4guMiyAFgaV3kbfIrrIsABaGFR6G32L6CLDAmhhUOlt9C2iiwwLoIVBpbfRt4guMiyAFgaV3kbfIrrIsABaGFR6G32L6CLDAmhhUOlt9C2iiwwLoIVBpbfRt4guMiyAFgaV3kbfIrrIsABaGFR6G32L6CLDAmhhUOlt9C2iiwwLoIVBpbfRt4guMiyAFgaV3kbfIrrIsABaGFR6G32L6CLDAmhhUOlt9C2ii4yBAuyX/zz6E1cx7c+jzzDqifiOp+b/9PfxH+i6IzdhawHu11oveGpuGPVIyqDrgXjHU/M2Il6ujdhagB3xuLTfAr8w6IGUQ98j8QNPxQfenr4nchM2FeAMox6IdzwFrYPSdUc8Lp2wN3Q9kpuxuQBnGPZA3K//Nux73ksGfVyN0HW/PnZ9zvtazqKeux7JTQneRcCwO+KOd+B9iQi/8e4Z8478ZtD3lji/Z7yn8oF35N3S90RuzsUI8HcYd7/W2q/PwIgP6wKg7/X6PI/0fVwXRvDMYCzAcCzAcCzAcCzAcCzAcCzAcCzAcCzAcCzAcCzAcCzAcCzAcCzAcCzAcCzAcCzAcCzAcCzAcCzAcCzAcCzAcCzAcCzAcCzAcCzAcP4Cn1LInzZRNtMAAAAASUVORK5CYII=",
	["play_arrow"] = "iVBORw0KGgoAAAANSUhEUgAAAIAAAACACAYAAADDPmHLAAAD8klEQVR4nO3aAVXbYBTF8fcczMHmAOYACcxB64A5SBy0DkDBigJSBQsKljpIFbD7TtYBW4G20CYv9/7OuecT8P0TWsBNqCkAcgqAnAIgpwDIKQByCoCcAiCnAMgpAHIKgJwCIKcAyCkAcgqAnAIgpwDIKQByCoCcAiCnAMgpAHIKgJwCIKcAyCkAcgqAnAIgpwDIpQzg4eHhHMcZ1mJLd49TDpAqAFz8Jxw/sAt71GIFIpjjlD1lC+AOx4VtV5nZd4RQ45QdpQkAl//FzH5hb4m3QYlTduBYCgjgwszusF00ZjZ198rkVWMNYGOGla4PiS8aewChse6zwQKn/IMhgI0IYOp6GzzDFECIy48PifrK+AdbABuVdW+DxsixBrARb4MSJy3HUjhSAKHGpk76CyQF8GiGlU72IVEBPNdY9zaojIQC2G6BTZ3gbaAAXhaXf4UIbnCOlmMp9BDARmXd26CxEVIAu4m3wQwRlDhHxbEUeg5go8amPqKvjArgMIWZzRFCizM1BXC4xrq3QWWJKYD3u7buz80p3wYK4GPE5U894f8cKICPVVkXQmNJKICP12LxV8YU/3OgAI6nxqY+8K+MCuD44m1Q4hwkx1JIHEBorHsbVDYwCuC0ZljpA/rKqABOLy5/6gP5yqgA+hMBxC+QGuuRAuhXi0UE19YTBTAMXxFBjfPkFMAw3CKAS5wnpwCGYenuF9YDBTAMS1cArxt5AN8QwALnySmA/pXuXlhPFEB/VtgEl19ZjxxLYWQBlFj8l3GLs1eOpTCSAO6xeOprnIOgAE5jjRW4+BnOQVEAx7fEJrj8xgbIsRQSBhBPfVz8AudgKYDjuMGucPktzkFzLIUkAayweOorS8KxFBIEMMcKXP7gn/qnFMD73WMTXHyNMx0FcLg1NsPFF5aYAjjMEounvrHkHEthIAHEU3+Fi7+2kVAAu7vF4qlvcY6GAnjbCouLr2yEHEuhpwDmWIHLH9VT/5QC2O4ei5/1lY2cAvhf6cm/2u1DATxaYhNcfmNEHEvhiAGssQIXP8NJhz2AW2yCy29xUmINYIXFh7wFTmqOpfCBAcyxApff4qTHFMAKm+DiK5O/HEvhnQGUTvTVbh9jD2CJxc/6Gqds4VgKewawxgpc/AynvCJTAOc4fmJvucXiqW9M3pQmgIAIahxn2DZrbIKLX+CUHWUL4BzHAvuMPXWDxVPf4pQ9OJYKIviE4xL7Yp0FLr7GKQdwTIgpAHIKgJwCIKcAyCkAcgqAnAIgpwDIKQByCoCcAiCnAMgpAHIKgJwCIKcAyCkAcgqAnAIgpwDIKQByCoCcAiCnAMgpAHIKgJwCIKcAyCkAcr8BTiuSkCDFoisAAAAASUVORK5CYII=",
	["push_pin"] = "iVBORw0KGgoAAAANSUhEUgAAAIAAAACACAYAAADDPmHLAAAECUlEQVR4nO3c0VGTURDF8d0KiB1ABVJCUgFagVqBWIHcCoAKxArECkgHxg7ogFBBPDuQ8Y6DPO2db7+c85vZuY+Zzf5f8hI3oaYAyCkAcgqAnAIgpwDIKQByCoCcAiCnAMgpAHIKgJwCIKcAyCkAcgqAXMkAdrvdsZldYpZmtsDM2drMmruvraByATwf/xdm7of/18oLRlAxgFs8Z5hDc48ATvCW4phSEMADngXmEJ24+70VUjGALZ4jzCE6cQXwOgRwi+cMc2gecfwF3lIqBnBsZhvMEeaQvEcAt3hLKRdAeI7gCrO0eYfwiNlgLnD8tRVUMoCXIIqlmd1hqmvufmEzoQDyNVcA+RTAGAogX3MFkE8BjKEA8jVXAPkUwBgKIF9zBZBPAYyhAPI1VwD5FMAYCiBfcwWQTwGMoQDyNVcA+RTAGAogX3MFkE8BjKEA8jVXAPkUwBgKIF9zBZBPAYyhAPI1VwD5FMAYCiBfcwWQTwGMoQDyNVcA+RTAGAogX3MFkE8BjKEA8jVXAPkUwBgKIF9zBZBPAYyhAPI1VwD5FMAYCiBfcwWQTwGMoQDyNVcA+RTAGAogX3MFkE8BjKEA8jVXAPkUwBgKIF9zBZAPAXzD89Hqiz+HXrn7Fm95swhgRsff22BWPoMIygcww+PvxfFX7r7BW1bpAGZ8/L0tZuWFIygZAA6/wPMDs7TD8Mndb6ygcgE8H/8Oc4o5JOeI4BpvKaUCOODj790ggk94y3BMCQTH37sxsy8IYYt3ciUCIDr+3gaz8gIRTB4A4fH3NpiVTxxBhQBuzOwDhtF3d/9oE6oQwAOeBYbRFgG8wTuZCgHs8NBCAJPeYNIPD7i/ApjQpB8ecH8FMKFJPzzg/hs8bzGMfuP+p3gnUyGAczyXGEZfEMAV3slMHkBABPElfMYwucbxz/FOqkQAARGc4lna+J+EXzGvaZiRtpg1jr/BOznHUEFoOzz/hcNQfSdUywbcXwF0qJYNuL8C6FAtG3B/BdChWjbg/gqgQ7VswP0VQIdq2YD7K4AO1bIB91cAHaplA+6vADpUywbcXwF0qJYNuL8C6FAtG3B/BdChWjbg/gqgQ7VswP0VQIdq2YD7K4AO1bIB91cAHaplA+6vADpUywbcXwF0qJYNuL8C6FAtG3B/BdChWjbg/gqgQ7VswP0VQIdq2YD7K4AO1bIB91cAHaplA+6vADpUywbcXwF0qJYNuL8C6FAtG3B/BdChWjbg/gqgQ7VswP0VQIdq2YD7K4AO1bIB99/iOcK85BH3X+ClwRjALZ4zzEt+IoB3eGkwBnBsT3/TeoTpPWJOEcC9EaELIDxHcIVZ2pO1Pf2f/72RoQxA/lIA5BQAOQVATgGQUwDk/gDEQf6QVytLDwAAAABJRU5ErkJggg==",
	["remove"] = "iVBORw0KGgoAAAANSUhEUgAAAIAAAACACAYAAADDPmHLAAAB10lEQVR4nO3WwW0UQRRF0eoIgAzIBDsDZ8IQiU0mzgATCYRgIhj+LBBsRqxcsnzPkb5eAHXV6mORJoA4AcQJIE4AcQKIE0CcAOIEECeAOAHECSBOAHECiBNAnADiBBAngDgBxAkgTgBxAogTQJwA4gQQJ4A4AcQJIE4AcQKIE0CcAOIEECeAOAHECSBOAHECiBNAnADiBBAngDgBxAkgTgBxAogTQJwA4gQQJ4A4AcQJIE4AcQKIE0CcAOIEECeAOAHECSBuewDn8/lu5vPczeJfT2utr8dxPM5uszWAefzTzP0c132ZCB5mt9gWwDz++5kfc5fluucJ4MPsFjsDuFlrfZvj/26P43haGwjgdbo93mAAl0//z7XWuzmu+zX3cQJ4nn1x2wK4mAhOM/dzXPc2fwL/mAjuZk5zn+b46/vcwzz+4+w2xxxhAogTQJwA4gQQJ4A4AcQJIE4AcQKIE0CcAOIEECeAOAHECSBOAHECiBNAnADiBBAngDgBxAkgTgBxAogTQJwA4gQQJ4A4AcQJIE4AcQKIE0CcAOIEECeAOAHECSBOAHECiBNAnADiBBAngDgBxAkgTgBxAogTQJwA4gQQJ4A4AcQJIE4AcQKIE0CcAOJ+A2cmK4FbeDyHAAAAAElFTkSuQmCC",
	["repeat"] = "iVBORw0KGgoAAAANSUhEUgAAAIAAAACACAYAAADDPmHLAAAFcElEQVR4nO2c4XUTVxCFZyrI0oFcQdQBcgUxFWS3gkAFkApwKlhTAXIFrCsIVACpAFOB800EJ4Fg+wnte2+td79z7rk/YWa+Y8nHK7mJppEAjSMBGkcCNI4EaBwJ0DgSoHEkQONIgMaRAI0jARpHAjSOBCjAzc3NY2pjZtfk0t0/2EKQABnh8B01kjPyX14gwe90dZyITCDAOfUb+R4XSDDQVXEiMsDxO+ojuYvqEjgRGUCAjZm9IfdRVQInIgMIsDKz9ySFahI4EZlAgi31C0mhigRORCYQoKMmM/uZpFBcAiciI0uXwInIzJIlcCIKsFQJnIhCLFECJ6IgS5PAiSjMkiRwIiqwFAmciEosQQIn1WABZ9RjsiYbEynMKoGT4nD4jhrJGRH78wwJzumDKS4Ax1+Z2Z+kI+LHOfEZniyqIcAbamPiUJ4gwJY+iKICcPyn1EsiDudBCvCeWpmYgxN/aC8BCHBDicMZ3P3CZqCYANx+Y2mPSIm7GXym4wdLEuDK3TfWEOyko2Ina5LC4DMeP5AAlWAfHRX7WJMUBp/5+IEEqAC76KjYxZqkMHiG4wcSoDDsoaNiD2uSwuCZjh9IgIKwg46KHaxJCoNnPH4gAQrB/B0V869JCoNnPn4gAQrA7B0Vs69JCoMXOH4gATLD3B0Vc69JCoMXOn4gATLCzB0VM69JCoMXPH4gATLCzK+pM5LC4IWPH0iATDDvytI/HDp4heMHEiATCfN+YfBKxw8kQCaYt6M+krsYvOLxAwmQEWa+MLNfyfcYvPLxAwmQEWaOnwIX9v/vCBh8AccPJEABPs++sd3XxG2Z84MtBAnQOEsS4JW79yaKUlKAld39e/EzBDinRUGKCRAgwZb69g1R8ImsEOCaFgUpLUBHXdjXErwjPcd/S4vCFBXgC4iwMrOV8a5Yh6+LE9EwEqBxJEDjSIDGkQCNIwEaRwI0jgRoHAnQOBKgcSRA40iAxpEAleEPY2vqJ/KXV3hUTAJU4vPhRxL9hS0ZvOBzERKgAhy/o96T6G/ZIsATuggSoAII8MLMnpPbOPFCLwcSoAIIcGG3f2AkOHX3yQogASqAAJPtvib/Nk69RQFYzMp2zwvGa+PEEq7oo4M5J5MAX8NSnlMv7Gu2ZPCC74pLwKyTSYB/YSEj1dv3eeVH9oER5p1MAuxgGSPV2908YiFH81OAmSeTAP8sYqR6u59TL7SQEjD3ZK0LwBJGqrc0TrzQ78UlYPbJWhaABYxUb2lcsowz+mhg/slaFYDhR6q3NN6RDcu4po8GdjBZiwIw+Ej1lsZRHj9gD5O1JgBDj1RvaRzt8QN2MVlLAjDwSPWWxlEfP2Afk7UiAMOOVG9pHP3xA3YyWQsCMOhI9ZZGE8cP2Mtkxy4AQ45Ub2k0c/yA3Ux2zAIw4Ej1lkZTxw/Yz2THKgDDjVRvaTR3/IAdTXaMAjDYSPUmDuXUH5oAHP8p9ZKIA+H4s93lPmb5hzj+ynZPuYrDecf913QR5hLgjHpNxOE8Q4BzuggSYFlceeHvS55LgJXpJeBQPpE1AnywgswiQIAEve0+6iT255L0HP+aLspsAgSSYC+uyFsycfgtXQUns7KnBG/JqVcwX+yYXYBAEjwcsggQSIKHQTYBAkmwfLIKEEiCZZNdgEASLJciAgSSYJkUEyCQBMujqACBJFgWxQUI9pRgiwBPaJGBKgIEe0rwCAn0UyAD1QQI9pDg1As9ItUaVQUIUiTg+NX/n8fKIhZ7jwR/cP+ntMjAIgQIbpHgkvQIcE2LDCxGgAAJVmZ2RjoycfjJRFYWJYAojwRoHAnQOBKgcSRA40iAxpEAjSMBGkcCNI4EaBwJ0DgSoHH+Btymh5+WoXFMAAAAAElFTkSuQmCC",
	["repeat_one"] = "iVBORw0KGgoAAAANSUhEUgAAAIAAAACACAYAAADDPmHLAAAGQElEQVR4nO2d/3HUSBBGuyNARHByBKcM2I3glghOiuBMBJgIMBHIRMA6AqQIMBHARYCJwPf6dK6DXf+YZTUjWdOv6qvvz9F0P1hTtTIqTta4AJnjAmSOC5A5LkDmuACZ4wJkjguQOS5A5rgAmeMCZI4LkDkuQAJubm5eUCsRuSaXqvpVZoILEBEWX1At2ZAfOUOCN/TkKHEigQDn1F/kLi6QoKEnRYkTAZZfUN/IQ0wugRInAgiwEpGP5DEmlUCJEwEEKEXkCwlhMgmUOJFAgi31BwlhEgmUOJFAgILqROR3EkJyCZQ4EZm7BEqcyMxZAiVOAuYqgRInEXOUQImTkLlJoMRJzJwkUOJMwFwkUOJMxBwkUDIZDGBDvSAVWYkTwqgSKEkOiy+olmyIczivkOCcPprkArD8UkQ+kYI4v86JjvDNoikE+EitxDmWlwiwpY8iqQAs/5R6S5zjeZICfKFKccbgRJ/aRwAC3FDO8TSqeiEjkEwAdr+SsK9IOQ/T6EjLN+YkQK+qK8kIZlJQNpOKhNDoiMs3XICJYB4FZfOoSAiNjrx8wwWYAGZRUDaLioTQaITlGy5AYphDQdkcKhJCo5GWb7gACWEGBWUzqEgIjUZcvuECJIL7F5TdvyIhNBp5+YYLkADuXlB294qE0GiC5RsuQGS4d0HZvSsSQqOJlm+4ABHhzgVld65ICI0mXL7hAkSEO3+gNiSERhMv33ABIsF9Swl/ObTRCZZvuACRCLjvLY1OtHxj0QJwZikir4n9NVyQ+7giW85/Q48CZxfUN/IQjU64fENJEhjIStIL8ImqSCgdz7CmR4HzL0TkT3IXjU68fENJEhjGShIKEHDefTQ60mJ4hoK6kP3fEdDoSGcciwuwzzue45Qejf+eZSXDr4mzj5qvMhOWLEAp4T+F/0ivIz7H3JmTAO9VtZYR4cxahvcPDqFXF2B8WEYpD/+JfMXgz+lR4dyK2pBdahH5jezSqwsQB5axpXZ/IDK+k5LBX9NJ4Fk6GV5L26VXFyAODL2gLuRnCT6TmqFf0cngWTpxAdIKcAvDL0WkFH4qZthJF38Lz9CJCyBKssQFGHAB9unVBVg+LsCAC7BPry7A8nEBBlyAfXp1AZaPCzDgAuzTqwuwfFyAARdgn15dgOXjAgy4APv06gIsn7kIwHNU1DPyt07wVTEXYJ9eEwjA+bb4lljfsiWNJvxehAuwT6+RBeDsgvpCrHfZcv5LOgkuwD69xhfgTIYXVu7jRBN9HLgA+/QaX4ALuf+FEWOtqp0kwAXYp9f4AnRy99m3rDVHARhMKcP3Be2zsWMIPR0Fzurk7iVccu6GjsYDZ9+y1twEYCivqTP5mS1pNMJPxZy3pUy2Xd6o6plEhLM7cQH+h4G0VC13815HfmHE4MxShreCn5FbvpOS867paHB2Jy7AAMNoqVoe5jkDGX0pnF3KcPZK+MgRkfMY5+zCuZ24AP8OoqVqeZy1JhpICrh3J7kLwBBaqpYwTjTRv4tTwN07yVkABtBStYRxyTA29GLg/p3kKgCXb6lawvhMVgzjml4MzKCTHAXg4i1VSxiLXL7BHDrJTQAu3VK1hLHY5RvMopOcBODCLVVLGItevsE8OslFAC7bUrWEsfjlG8ykkxwE4KItVUsYWSzfYC6dLF0ALtlStYSRzfINZtPJkgXggi1VSxhZLd9gPp0sVQAu11K1hJHd8g1m1MkSBeBiLVWLcyxrfWoCsPxT6i1xjoTlj7aXxxjlIJZfyvAtV+d4PrP/ik7CWAJsqA/EOZ5XCHBOJ8EFmBe9Rv5C6i5jCVCKfwQcy3dSIcBXScgoAhhIUMvwqpNzOJekZvnXdFJGE8BwCQ6iJ1ekY/FbehKUjMqBElyRtU5gvjMwugCGS/B0iCKA4RI8DaIJYLgE8yeqAIZLMG+iC2C4BPMliQCGSzBPkglguATzI6kAhkswL5ILYBwowRYBXtJOBCYRwDhQgudI4H8LRGAyAYwDJFhroq9I5cakAhghErD8yZ9zqcxisI9I8I79n9JOBGYhgHGPBJekRoBr2onAbAQwkKCU4T96LkjH4jtxojIrAZz0uACZ4wJkjguQOS5A5rgAmeMCZI4LkDkuQOa4AJnjAmSOC5A5/wB1UiquOajB/gAAAABJRU5ErkJggg==",
	["search"] = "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",
	["shuffle"] = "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",
	["skip_next"] = "iVBORw0KGgoAAAANSUhEUgAAAIAAAACACAYAAADDPmHLAAAFeklEQVR4nO2d7W0bRxRF71QQdRC5gqQDTyqI3YFYQeQKQlZgsYK4BLoCjyoIVUHoDqgKnDN4ImwI/pLE/aDePcDD+33vnB1iF7BVZFJjAZJjAZJjAZJjAZJjAZJjAZJjAZJjAZJjAZJjAZJjAZJjAZJjAZJjAZJjAZJjAZJjAZJjAZJjAZJjAZJjAZJjAZJjAZJjAZJjAZJjAZJjAZJjAZJjAZJjAZJjAZJjAUbm06dPr1h/MVXSTtKGWZVS9uzRsQAjwuFfst4y92kI8Ad7dApjRoDDP2P9x/T9NRallHcamUkFuCvlN+Zc0g0FbNnPErJWSR+Yb7Em/yV7VAozCXeF/MOc6zMbZlEm+j0ckru8H5hvcV1KqRqZwowOZZxL+pc5Y+6zZ15TRtMzgsxVFiCgjKWkv5nvccWsyjO5DchcZQECytiw/mR+xE5xG2zZJw2ZqyxAQBlN0kvmZ1lSzop9spC5ygIElNH0MAE6/RZYlBO9DchcZQECymh6uACdPdNvgzX7pCBzlQUIKKPpcQIcaIrbYKcTgcxVFiCgjKanCdDpt8GilLJhzx4yV1mAgDKani7AgS7Aosz8dZHMVRYgoIym4wnQ6YffXxebZgqZqyxAQBlNxxXgwBWzKjO8DchcZQECymgaRoDOTnEbbNmzgcxVFiCgjKbhBDjQXxdX7FlA5ioLEFBG0/ACdPotsCgzuA3IXGUBAspoGkeAA5eUO+nHIzJXWYCAMprGFaDTFLfBThNA5ioLEFBG0/gCdPbMG4p+p5Ehc5UFCCijaRoBDmyYRRnxdZHMVRYgoIymaQXo9MNflJE+JZO5ygIElNE0vQAHrphVGfg2IHOVBQgoo2k+AnR2itugaSDIXGUBAspompcABwb7eETmKgsQUEbTPAXobJlFOfLHIzJXWYCAMprmK8CBo348InOVBQgoo2n+AnTWHMol+8mQucoCBJTRdBoCdF6UI3w9JHOVBQgoo+l0BHjNwWzYT4LMVRYgoIwmC3Cf62IBZsmL4p+A40IZTachwKqUstQRIHOVBQgoo2n+ArzhQK7YR4HMVRYgoIym+Qpww1xwGFv20SBzlQUIKKNpngKsypGu/PuQucoCBJTRNC8BPjL9qW8aCDJXWYCAMprmI8CaWVL+nj0YZK6yAAFlNE0vwC1zQekb9uCQucoCBJTRNK0A75l++Hv2KJC5ygIElNE0jQC3TD/4DXtUyFxlAQLKaBpfgGumH/5OE0DmKgsQUEbTeAL0p35JuVfsySBzlQUIKKNpHAFumAuK3bInhcxVFiCgjKbhBViVgT7qPAYyV1mAgDKahhPgI/OKMid/6r+EzFUWIKCMpmEEWDNLityzZwWZqyxAQBlNxxXglulPfdNMIXOVBQgoo+l4ArxnLihvdk/9l5C5ygIElNH0dAFumX7wG/bsIXOVBQgoo+lpAlwz/fB3OhHIXGUBAspoepwA/alfUtQV+6Qgc5UFCCij6eEC3DAXlLRlnxxkrrIAAWU0PUyAVZnRR53HQOYqCxBQxob1M38w4iPTX++27JOGzFUWIKCMpX78J2PWzJJS9uyTh8xVFiCgjHPFP8P+hbnPLdOf+qZnBJmrLMBn7gp5J+lX5sB75oIi9uxnxV3eD8y3uC6ZBOhQyhnrd+aM2VHAlv0sIWvV9wVYk/+SPSqTCpAJBDhj7fT1n73Ookzw/xdagBFBgkvWW+Y+12WC679jAUYGCV6xLpmXzA3TNOHbjgVIjgVIjgVIjgVIjgVIjgVIjgVIjgVIjgVIjgVIjgVIjgVIjgVIjgVIjgVIjgVIjgVIjgVIjgVIjgVIjgVIjgVIjgVIjgVIjgVIjgVIjgVIjgVIjgVIjgVIjgVIjgVIzv8rro+fYnXgSwAAAABJRU5ErkJggg==",
	["skip_previous"] = "iVBORw0KGgoAAAANSUhEUgAAAIAAAACACAYAAADDPmHLAAAFEklEQVR4nO3d/20bRxDF8XkV+DoQU4GZCsKpICyBqUB0BTxXIKYC0hVYHUTbQVJBlA6UCpS3OHCBOPoRyXe3S877AIP583bFr2jkAtgwCU0BBKcAglMAwSmA4BRAcAogOAUQnAIITgEEpwCCUwDBKYDgFEBwCiA4BRCcAghOAQSnAIJTAMEpgOAUQHAKIDgFEJwCCE4BBKcAglMAwSmA4BRAcAogOAUQXLUAHh8fO64dZ81ZmNmdmf0K4JZbZgJOFQzgN66V/dcnRrDnlhlUCYAf/sbMDpynPHB+AJC3TKxWAHuua85zHMCdXSjef8n1kXNvZn/wrg/cVdQK4M7MfuI8x3GBAfDeHdeBs+ac3JvZL6h0XwUwE955ZWZfOR3nWw+cH3nne5uZApgY79px7Thbzks+A+htZgpgQrznyoav/IW97guAjc0MnNnxB3NnFx4A77jj6u3/SwBWNjMFMDLebcl14OT9FgkKoHCcYQC81zXXnvMeCQqgcJxRALzPwobf+pW9X4ICKBxnEgDvsjGzG07H+R4JCqBwNB4A75A/8ANnzRlDggIoHA0HwPPnD/3A6ThjSVAAhaPBAHju/IHvOFvO2BIUQOFoLACeeWXDb/3CppGgAApHQwHwvDuu3qaVoAAKRwMB8JxLrgMn76klKIDCUTkAnvGaa8+ZS4ICKByVAuDZFjb81q9sXgkKoHBUCIDn2tg4L3XeI0EBFI4ZA+B58gd+4Kw5tSQogMIxUwA8S/7QD5yOU1OCAigcEwfAM+QPfMfZclqQoAAKx4QB8PkrG37rF9aOBAVQOCYKgM/ecfXWngQFUDhGDoDPXHIdOHm3KEEBFI4RA+Dzrrn2nJYlKIDCMVIAfFb+4HMArUtQAIVjhAD4nIWZ/ck5BwkKoHCME8Ca6yvnHCQogMKhAGZx6QEsTH8EvOiiA8j4rN6GN36tS1AAhWOkADI+b8t1w2lZggIoHCMGkPGZS66jDX8xQ4sSFEDhGDmAEz67tzb/SEhQAIVjogAyPn9lw7fBFacVCQqgcEwYQMYzdFy9tfOWMEEBFI6JAzjhWdZcRzP7wKkpQQEUjpkCyHiejutoZj9zaklQAIVjxgBOeK6NDf/X8ANnbgkKoHBUCCDj2RY2fBu8dL4pJCiAwlEpgBOecct1w5lLggIoHJUDyHjOJdfR5nl5lKAACkcDAZzwvL1N//IoQQEUjoYCyHjmlQ3fBlecKSQogMLRWAAZz91x9TbNy6MEBVA4GgzghOdfcx1t3P9cTFAAhaPhADLeoeM62ngvjxIUQOFoPIAT3mVj47w8SlAAheNMAsh4n4UN3wYv3ek1CQqgcJxRACe815brhvMeCQqgcJxhABnvtuQ62ttfHiUogMJxpgGc8I69ve3lUYICKBxnHkDGe+Zvg1vOFec1X6B/MKJwXEAAGe/acfX2+sujz9A/GVM4LiSAE955ZcO3wQfOt/7mLHnne5uZApgR791xHe3fL4/+4mxq3Rec2fEHsee65jzHUekHMgfef8mV597MfuddH7irqBXAxoa/reMp+etwUfOHEkmVADJGcGdP/zHwiR/+nltmUDOAjqu34a9k/chJnD0//FtumQk4EpgCCE4BBKcAglMAwSmA4BRAcAogOAUQnAIITgEEpwCCUwDBKYDgFEBwCiA4BRCcAghOAQSnAIJTAMEpgOAUQHAKIDgFEJwCCE4BBKcAglMAwSmA4BRAcAoguH8A3WNsnwChWF8AAAAASUVORK5CYII=",
	["smart_display"] = "iVBORw0KGgoAAAANSUhEUgAAAIAAAACACAYAAADDPmHLAAAE+0lEQVR4nO2a4VEjRxCFX2dwGRhHYBHBaSK4y8AoAosITorgRATmMhAReIiAJYMlA4gAvymgjKsk1Cu0q1n1+6pe9R+qdp762wVtYRChkQDBkQDBkQDBkQDBkQDBkQDBkQDBkQDBkQDBkQDBkQDBkQDBkQDBkQDBkQDBkQDBkQDBkQDBkQDBkQDB+bQAz8/PXzkmrzmDGIIWQFNiZrece2PMXnDxUwB/M2cQx6QFMDOzjD0wpjNc/k+OOSPqYUUJLjk70VkALn8B4Acj6uOSEqw43XQSgMufcNwxol7OKUHD6aKrAGuOb4yolxsK8J3TRVcBnjlE5VAA917dP8jdTzjuGFE/53Sg4dxJFwGmAP5htnHPzBnRPyvmD2YbyZxfCw8pwK2ZTSF6h7vIAL4y20gmAU4X7iJDAsSFu8iQAHHhLjIkQFy4iwwJEBfuIkMCxIW7yJAAceEuMiRAXLiLDAkQF+4iQwLEhbvIkABx4S4yJMDH8LxnPE+LE4TdMiTAZnjOCUc55xdmzczM7JHzZGDHDAmwGZ7zGsCfzBtl+Que7YrzJGDHDAmwGZ4zY/OHk/HyNGgxcj7o+EYyCbCR8jQo/z695BwtOzoWkkmAD2mYmTn/bao2HB2TSQAX5W+DJeeocHRMJgHctHh5GmSMBEfHZM4+EuA/VszSRvCV0dExmQTYixYjeBo4OiZzdpAAm1kzM6v0aeDomEwCfJqy/JmZrTmrwtExmQQ4GEWAS3ZrUQmOjskkwEF5ZMpXxipeJzs6JpMAvZDx8muhxRFxdEwmAXqjPA2O+jrZ0TGZBOidhpnZEV4nOzomkwCDUf42WHIOhqNjMgkwKC1engYZA+DomMx5FglwWFbM0np+geTomEwCHI2Gn8M5Z284OiaTAEclmXMB++DomMx5fQnQD79bj+8KHB2TSYCj8MTM+Tlco0ccHZNJgMG5YcryW/SMo2MyCTAYT8wFu685B8HRMZkEGIRfTLnrHzkHw9ExmQTolQem3PUZR8DRMZnzbMa44EWnkACFK2bBroPe9e9xdEwmAQ7OPVMe9xlHxtExmfOcEsDH0swWqARHx2QS4CCUu/6CvRrOanB0TCYBPsUTs2CfFWd1ODomkwB7c8tcsEuLSnF0TCYBOlP1Xf8eR8dkEqATN8wFz//IWT2OjskkgIsnpix+zTkaHB2TSYCd/GLK9/pHzlHh6JhMAmzlgSl3fcZIcXRM5uxnjAtedIrxC3DFLHjO0d3179nRsZBMAvyPe6Y87jNOgC0d35PM2fUUBZhz/GTeWFpFr3EPATtmSIDt8KxFgi/MNc/U4sRgvwwJEBfuIkMCxIW7yJAAceEuMiRAXLiLDAkQF+4iQwLEhbvIkABx4S4yJEBcuIsMCRAX7iJDAsSFu8iQAHHhLjIkQFy4iwwJEBfuIqNCARpmzoj+WTETZhvJehCgXPCOEfVzTgEazp24BShQgmcOUTlcvnuv7h8scP9rjm+MqJcb7v87p4uuAkw47hhRL+cUoOF00UmAAiVYAPjBiPq45PJXnG46C1CgBOUifzGiHq64/DlnJ/YSoEAJpgCuAfzGiOPxwFxw+Rl7YMyneBVh8poziCFo8fLepdl38W8YIwIjAYIjAYIjAYIjAYIjAYIjAYIjAYIjAYIjAYIjAYIjAYIjAYIjAYIjAYIjAYIjAYIjAYIjAYIjAYIjAYLzL0p6Ar3ac3+oAAAAAElFTkSuQmCC",
	["thumb_down"] = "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",
	["thumb_up"] = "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",
	["volume_off"] = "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",
	["volume_up"] = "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",
	["ytm_logo"] = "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" .. "JhTYmurSc+joPauAx+vx4U0HKC3qhKb9gZLuOmx12gS0SL/eL5k6QtJq4Ll6fHjjDUqPHNsmCIoiBEL6OXM5lOr1Jdg8t4V053xx6Og1q4HnmvGpVwSPUae0GT1CAaN1c9+BkGVhX0Ntb4OCV23vhm+OxSW2Fp5vxptlRpmC3qD0aATpSyRNq4PHaONEXy9TndAlmt/1NS6dvw2q9nVt6Qu+Ek5o+44hYg3w/GIIgokR56gblE41Spr2CR4j5+v1Chx9kpYSbWBpw0YjXkHQBq3z9Z7ZzDrkzAW/NcJr2uGJXUxLj0RAnSuHqsOXQcGg9xUFCfBbuL8Oaoe+0qbRKyfq/jKoDQqWdduxHD9w7D52IbyuHZ4usK4KwsdMJuSez7YyCgSl3dIBui+UkvW4UMYpp5w8tzvkaD1e3l8F1Shqf/ccOq7UWsDr2uPDBwknqFuyLHRkm1XCEFCVr/Z2m/JLzhxnt5bw2uXwjBvMO9Q9GpH6avey00JXqP5Quu/H8WLqyFm2BLx+ObxZZiEI3qB+yHNifDKcQJDj1Z6isB5hTltc9T+H1y+PpxzCXKF+0WhTYaaAKOfwrlANIYer4NQKpH8+4kwasxy8ZzUIgnPMCRoGZSDIVv0gNQb6WZkcXjp+OFy4R9/zWwbetzqe2DdKMzQsVCuUwaBqvu1+wnO0ftfqQc6WZjMbIJc4cWwrwnvXwzMejNkYDZ8sCxIKEgWHkJPLJaGcLG0GU0eo2xrw/vXwdCOmMMYZ2tEdpKe7n3fPsSvD+9dnFwSdE8X5gmPEgSDIjJkS7YIgLdGcLzhOPAiCPUxhuyBIRVTnC44Vl/sguEYHaEc8pujIRXS+4Hhp8ENdIm4mlzhqbAnguOnwQ9ss2kxW3uRpA8dOC0FwhPlqbNaiHe35g8Y46BqbDI6fHoIgs3Ah79COxUzR2LElZYnhHN1BIJxjTtCOes5wysQ6gnN1C0GQWwiEd2jHAz/QKQ4prEM4Xz8QCBPjgtEb9Jr5g85xxMR6gPP2B0GQGRePPqDXyDd06jqY6+vg3P1DIOQWRsABeg1M0cR1nO6roA3DwW9/IEzRxA3A8SW0ZXj4EAinaFumhkv01Q3I8SW0abgQCJmFjaRT9BZtEr/QObp2Pc7xi6Btm4G3u1+6nKIj9AYNkT/oGp3TsbfYwUM7Nw+CIbcHHaA+maLCkEO2YdDmzcaHj59zC9q/V6oMoRF+e6/CEB04x24stH87ITByM8ssaB/toZLMXtYUv9DMHpijWzQz5HC2bSH/A0BwgpMiXu/gAAAAAElFTkSuQmCC",
}

end

__YTM_MODULES["ui/theme"] = function()
local Theme = {}

Theme.Colors = {
	BgPrimary = Color3.fromHex("#030303"),
	BgElevated = Color3.fromHex("#212121"),
	BgCard = Color3.fromHex("#121212"),
	BgSkeleton = Color3.fromHex("#181818"),
	BgSkeletonHighlight = Color3.fromHex("#2c2c2c"),
	BgPopup = Color3.fromHex("#282828"),
	SurfaceHover = Color3.fromRGB(255, 255, 255),
	SearchBg = Color3.fromRGB(255, 255, 255),
	SearchBgFocused = Color3.fromHex("#212121"),
	Divider = Color3.fromRGB(255, 255, 255),
	TextPrimary = Color3.fromHex("#ffffff"),
	TextSecondary = Color3.fromHex("#aaaaaa"),
	TextMuted = Color3.fromHex("#717171"),
	AccentRed = Color3.fromHex("#ff0000"),
	ProgressRed = Color3.fromHex("#ff0033"),
	PillActiveBg = Color3.fromHex("#ffffff"),
	PillActiveText = Color3.fromHex("#030303"),
}

Theme.Radii = {
	MiniThumb = UDim.new(0, 4),
	Card = UDim.new(0, 8),
	Chip = UDim.new(0, 8),
	Popup = UDim.new(0, 12),
	Pill = UDim.new(0, 9999),
}

Theme.Layout = {
	TopBarHeight = 64,
	SidebarExpanded = 240,
	SidebarCollapsed = 72,
	SidebarItemHeight = 48,
	PlayerBarHeight = 72,
	MiniThumbSize = 44,
	ChipHeight = 36,
}

local function makeFont(weight)
	local ok, f = pcall(function()
		return Font.fromName("Montserrat", weight)
	end)
	if ok and f then
		return f
	end
	return Font.fromEnum(weight == Enum.FontWeight.Bold and Enum.Font.BuilderSansBold or Enum.Font.BuilderSans)
end

Theme.FontFaces = {
	Regular = makeFont(Enum.FontWeight.Regular),
	Medium = makeFont(Enum.FontWeight.Medium),
	SemiBold = makeFont(Enum.FontWeight.SemiBold),
	Bold = makeFont(Enum.FontWeight.Bold),
}

Theme.Fonts = {
	Regular = Enum.Font.BuilderSans,
	Medium = Enum.Font.BuilderSansMedium,
	Bold = Enum.Font.BuilderSansBold,
}

Theme.Tweens = {
	Fast = TweenInfo.new(0.18, Enum.EasingStyle.Cubic, Enum.EasingDirection.Out),
	Smooth = TweenInfo.new(0.32, Enum.EasingStyle.Quint, Enum.EasingDirection.Out),
	Spring = TweenInfo.new(0.42, Enum.EasingStyle.Back, Enum.EasingDirection.Out),
	Slow = TweenInfo.new(0.5, Enum.EasingStyle.Sine, Enum.EasingDirection.Out),
}

function Theme.applyFont(label, weightName)
	local ff = Theme.FontFaces[weightName or "Regular"] or Theme.FontFaces.Regular
	local ok = pcall(function()
		label.FontFace = ff
	end)
	if not ok then
		label.Font = Theme.Fonts[weightName == "Bold" and "Bold" or (weightName == "Medium" and "Medium" or "Regular")]
	end
end

function Theme.hexToColor3(hex, fallback)
	if type(hex) ~= "string" then
		return fallback or Theme.Colors.BgElevated
	end
	local ok, col = pcall(Color3.fromHex, hex)
	if ok and col then
		return col
	end
	return fallback or Theme.Colors.BgElevated
end

return Theme

end

__YTM_MODULES["ui/views/explore_library"] = function()
local Config = require("core/config")
local Http = require("core/http")
local Player = require("core/player")
local Theme = require("ui/theme")
local Components = require("ui/components")

local ExploreLibrary = {}

function ExploreLibrary.createExplore(parent, onMore)
	local scroll = Instance.new("ScrollingFrame")
	scroll.Name = "ExploreView"
	scroll.Size = UDim2.fromScale(1, 1)
	scroll.BackgroundTransparency = 1
	scroll.BorderSizePixel = 0
	scroll.ScrollBarThickness = 4
	scroll.ScrollBarImageColor3 = Theme.Colors.TextMuted
	scroll.ScrollBarImageTransparency = 0.75
	scroll.CanvasSize = UDim2.new(0, 0, 0, 0)
	scroll.AutomaticCanvasSize = Enum.AutomaticSize.Y
	scroll.Visible = false
	scroll.Parent = parent
	Components.padding(scroll, 18, 28, 96, 28)
	Components.listLayout(scroll, Enum.FillDirection.Vertical, 20)

	local loaded = false
	local function load()
		if loaded then
			return
		end
		loaded = true
		for i = 1, 4 do
			Components.skeleton(scroll, UDim2.new(1, 0, 0, 56), Theme.Radii.Card).LayoutOrder = i
		end
		task.spawn(function()
			local data = Http.getJson(Config.WORKER_URL .. "/home?browseId=FEmusic_explore")
			for _, c in ipairs(scroll:GetChildren()) do
				if c:IsA("GuiObject") then
					c:Destroy()
				end
			end
			if not data or not data.sections then
				return
			end
			local order = 1
			for _, sec in ipairs(data.sections) do
				local h = Instance.new("TextLabel")
				h.LayoutOrder = order
				order = order + 1
				h.Size = UDim2.new(1, 0, 0, 28)
				h.BackgroundTransparency = 1
				Theme.applyFont(h, "Bold")
				h.TextSize = 20
				h.TextColor3 = Theme.Colors.TextPrimary
				h.TextXAlignment = Enum.TextXAlignment.Left
				h.Text = sec.title or "Explore"
				h.Parent = scroll

				local car = Instance.new("ScrollingFrame")
				car.LayoutOrder = order
				order = order + 1
				car.Size = UDim2.new(1, 0, 0, 232)
				car.BackgroundTransparency = 1
				car.BorderSizePixel = 0
				car.ScrollBarThickness = 0
				car.ScrollingDirection = Enum.ScrollingDirection.X
				car.CanvasSize = UDim2.new(0, 0, 0, 0)
				car.AutomaticCanvasSize = Enum.AutomaticSize.X
				car.Parent = scroll
				Components.listLayout(car, Enum.FillDirection.Horizontal, 16)

				for idx, item in ipairs(sec.items) do
					Components.mediaCard(car, item, Player.loadThumb, function(tr)
						Player.playTrack(tr, sec.items, idx)
					end).LayoutOrder = idx
				end
			end
		end)
	end

	return { frame = scroll, load = load }
end

function ExploreLibrary.createLibrary(parent, onMore)
	local scroll = Instance.new("ScrollingFrame")
	scroll.Name = "LibraryView"
	scroll.Size = UDim2.fromScale(1, 1)
	scroll.BackgroundTransparency = 1
	scroll.BorderSizePixel = 0
	scroll.ScrollBarThickness = 4
	scroll.ScrollBarImageColor3 = Theme.Colors.TextMuted
	scroll.ScrollBarImageTransparency = 0.75
	scroll.CanvasSize = UDim2.new(0, 0, 0, 0)
	scroll.AutomaticCanvasSize = Enum.AutomaticSize.Y
	scroll.Visible = false
	scroll.Parent = parent
	Components.padding(scroll, 18, 28, 96, 28)
	Components.listLayout(scroll, Enum.FillDirection.Vertical, 16)

	local tabs = Instance.new("Frame")
	tabs.LayoutOrder = 1
	tabs.Size = UDim2.new(1, 0, 0, 38)
	tabs.BackgroundTransparency = 1
	tabs.Parent = scroll
	Components.listLayout(tabs, Enum.FillDirection.Horizontal, 10)

	local listWrap = Instance.new("Frame")
	listWrap.LayoutOrder = 2
	listWrap.Size = UDim2.new(1, 0, 0, 0)
	listWrap.AutomaticSize = Enum.AutomaticSize.Y
	listWrap.BackgroundTransparency = 1
	listWrap.Parent = scroll
	Components.listLayout(listWrap, Enum.FillDirection.Vertical, 6)

	local activeTab = "liked" -- "liked" | "history" | "playlists"

	local function refresh()
		for _, c in ipairs(tabs:GetChildren()) do
			if c:IsA("TextButton") then
				c:Destroy()
			end
		end
		for _, c in ipairs(listWrap:GetChildren()) do
			if c:IsA("GuiObject") then
				c:Destroy()
			end
		end

		local tabDefs = {
			{ id = "liked", label = "Liked Music" },
			{ id = "history", label = "Recent History" },
			{ id = "playlists", label = "Playlists" },
		}
		for i, td in ipairs(tabDefs) do
			local chip = Components.pillChip(tabs, td.label, activeTab == td.id, function()
				activeTab = td.id
				refresh()
			end)
			chip.LayoutOrder = i
		end

		local tracks = {}
		if activeTab == "liked" then
			for _, t in pairs(Player.data.liked or {}) do
				table.insert(tracks, t)
			end
		elseif activeTab == "history" then
			tracks = Player.data.history or {}
		elseif activeTab == "playlists" then
			for idx, pl in ipairs(Player.data.playlists or {}) do
				local card = Instance.new("TextButton")
				card.LayoutOrder = idx
				card.Size = UDim2.new(1, 0, 0, 52)
				card.BackgroundColor3 = Theme.Colors.SurfaceHover
				card.BackgroundTransparency = 0.92
				card.Text = ""
				card.Parent = listWrap
				Components.corner(card, Theme.Radii.Card)
				Components.padding(card, 0, 16, 0, 16)

				local lbl = Instance.new("TextLabel")
				lbl.Size = UDim2.new(1, -80, 1, 0)
				lbl.BackgroundTransparency = 1
				Theme.applyFont(lbl, "Medium")
				lbl.TextSize = 15
				lbl.TextColor3 = Theme.Colors.TextPrimary
				lbl.TextXAlignment = Enum.TextXAlignment.Left
				lbl.Text = string.format("%s  (%d tracks)", pl.name, #(pl.tracks or {}))
				lbl.Parent = card

				card.MouseButton1Click:Connect(function()
					if pl.tracks and #pl.tracks > 0 then
						Player.playTrack(pl.tracks[1], pl.tracks, 1)
					end
				end)
			end
			return
		end

		if #tracks == 0 then
			local empty = Instance.new("TextLabel")
			empty.Size = UDim2.new(1, 0, 0, 60)
			empty.BackgroundTransparency = 1
			Theme.applyFont(empty, "Regular")
			empty.TextSize = 14
			empty.TextColor3 = Theme.Colors.TextSecondary
			empty.Text = "Nothing here yet."
			empty.Parent = listWrap
			return
		end

		for idx, item in ipairs(tracks) do
			local isAct = Player.currentTrack and Player.currentTrack.id == item.id
			local row = Components.trackRow(listWrap, item, isAct, Player.loadThumb, function(tr)
				Player.playTrack(tr, tracks, idx)
			end, onMore)
			row.LayoutOrder = idx
		end
	end

	return { frame = scroll, refresh = refresh }
end

return ExploreLibrary

end

__YTM_MODULES["ui/views/home"] = function()
local TweenService = game:GetService("TweenService")

local Config = require("core/config")
local Http = require("core/http")
local Player = require("core/player")
local Theme = require("ui/theme")
local Components = require("ui/components")

local HomeView = {}

local DEFAULT_CHIPS = {
	{ label = "All", browseId = "FEmusic_home" },
	{ label = "Energize", browseId = "FEmusic_moods_and_genres" },
	{ label = "Focus", browseId = "FEmusic_explore" },
	{ label = "Relax", browseId = "FEmusic_charts" },
	{ label = "Workout", browseId = "FEmusic_new_releases" },
}

function HomeView.create(parent, onMore)
	local scroll = Instance.new("ScrollingFrame")
	scroll.Name = "HomeView"
	scroll.Size = UDim2.fromScale(1, 1)
	scroll.BackgroundTransparency = 1
	scroll.BorderSizePixel = 0
	scroll.ScrollBarThickness = 4
	scroll.ScrollBarImageColor3 = Theme.Colors.TextMuted
	scroll.ScrollBarImageTransparency = 0.75
	scroll.CanvasSize = UDim2.new(0, 0, 0, 0)
	scroll.AutomaticCanvasSize = Enum.AutomaticSize.Y
	scroll.Parent = parent
	-- 96px bottom padding keeps the last carousel clear of the 72px player bar.
	Components.padding(scroll, 18, 28, 96, 28)
	Components.listLayout(scroll, Enum.FillDirection.Vertical, 22)

	-- Mood/Genre Chips Row
	local chipScroll = Instance.new("ScrollingFrame")
	chipScroll.LayoutOrder = 1
	chipScroll.Size = UDim2.new(1, 0, 0, 42)
	chipScroll.BackgroundTransparency = 1
	chipScroll.BorderSizePixel = 0
	chipScroll.ScrollBarThickness = 0
	chipScroll.ScrollingDirection = Enum.ScrollingDirection.X
	chipScroll.CanvasSize = UDim2.new(0, 0, 0, 0)
	chipScroll.AutomaticCanvasSize = Enum.AutomaticSize.X
	chipScroll.Parent = scroll
	Components.listLayout(chipScroll, Enum.FillDirection.Horizontal, 10, Enum.HorizontalAlignment.Left, Enum.VerticalAlignment.Center)

	local contentHolder = Instance.new("Frame")
	contentHolder.LayoutOrder = 2
	contentHolder.Size = UDim2.new(1, 0, 0, 0)
	contentHolder.AutomaticSize = Enum.AutomaticSize.Y
	contentHolder.BackgroundTransparency = 1
	contentHolder.Parent = scroll
	Components.listLayout(contentHolder, Enum.FillDirection.Vertical, 26)

	local activeChipLabel = "All"

	local function clearContent()
		for _, c in ipairs(contentHolder:GetChildren()) do
			if c:IsA("GuiObject") then
				c:Destroy()
			end
		end
	end

	local function showSkeletons()
		clearContent()
		for i = 1, 2 do
			local sec = Instance.new("Frame")
			sec.LayoutOrder = i
			sec.Size = UDim2.new(1, 0, 0, 240)
			sec.BackgroundTransparency = 1
			sec.Parent = contentHolder
			Components.skeleton(sec, UDim2.fromOffset(180, 24), Theme.Radii.Chip)

			local row = Instance.new("Frame")
			row.Position = UDim2.fromOffset(0, 40)
			row.Size = UDim2.new(1, 0, 0, 190)
			row.BackgroundTransparency = 1
			row.Parent = sec
			Components.listLayout(row, Enum.FillDirection.Horizontal, 16)
			for j = 1, 5 do
				local card = Components.skeleton(row, UDim2.fromOffset(172, 172), Theme.Radii.Card)
				card.LayoutOrder = j
			end
		end
	end

	local function renderSections(sections)
		clearContent()
		if not sections or #sections == 0 then
			local empty = Instance.new("TextLabel")
			empty.Size = UDim2.new(1, 0, 0, 80)
			empty.BackgroundTransparency = 1
			Theme.applyFont(empty, "Medium")
			empty.TextSize = 15
			empty.TextColor3 = Theme.Colors.TextSecondary
			empty.Text = "No recommendations available right now. Try searching above!"
			empty.Parent = contentHolder
			return
		end

		for sIdx, sec in ipairs(sections) do
			local lowerTitle = string.lower(sec.title or "")
			local isQuickPicks = string.find(lowerTitle, "quick pick", 1, true) ~= nil
			local isVideoShelf = string.find(lowerTitle, "video", 1, true) ~= nil

			local secFrame = Instance.new("Frame")
			secFrame.LayoutOrder = sIdx
			secFrame.Size = UDim2.new(1, 0, 0, 0)
			secFrame.AutomaticSize = Enum.AutomaticSize.Y
			secFrame.BackgroundTransparency = 1
			secFrame.Parent = contentHolder
			Components.listLayout(secFrame, Enum.FillDirection.Vertical, 12)

			-- Content goes in first so the header arrows can scroll it.
			local content
			if isQuickPicks then
				content = Instance.new("Frame")
				content.LayoutOrder = 2
				content.Size = UDim2.new(1, 0, 0, 0)
				content.AutomaticSize = Enum.AutomaticSize.Y
				content.BackgroundTransparency = 1
				content.Parent = secFrame

				local grid = Instance.new("UIGridLayout")
				grid.CellSize = UDim2.new(0.49, 0, 0, 56)
				grid.CellPadding = UDim2.fromOffset(16, 4)
				grid.SortOrder = Enum.SortOrder.LayoutOrder
				grid.Parent = content

				for idx, item in ipairs(sec.items) do
					if idx > 8 then
						break
					end
					local isAct = Player.currentTrack and Player.currentTrack.id == item.id
					local row = Components.trackRow(content, item, isAct, Player.loadThumb, function(t)
						Player.playTrack(t, sec.items, idx)
					end, onMore)
					row.LayoutOrder = idx
				end
			else
				local carScroll = Instance.new("ScrollingFrame")
				carScroll.LayoutOrder = 2
				carScroll.Size = UDim2.new(1, 0, 0, isVideoShelf and 196 or 232)
				carScroll.BackgroundTransparency = 1
				carScroll.BorderSizePixel = 0
				carScroll.ScrollBarThickness = 0
				carScroll.ScrollingDirection = Enum.ScrollingDirection.X
				carScroll.CanvasSize = UDim2.new(0, 0, 0, 0)
				carScroll.AutomaticCanvasSize = Enum.AutomaticSize.X
				carScroll.Parent = secFrame
				Components.listLayout(carScroll, Enum.FillDirection.Horizontal, 16)
				content = carScroll

				for idx, item in ipairs(sec.items) do
					local c = Components.mediaCard(carScroll, item, Player.loadThumb, function(t)
						Player.playTrack(t, sec.items, idx)
					end, isVideoShelf or item.isVideo)
					c.LayoutOrder = idx
				end
			end

			local header = Instance.new("Frame")
			header.LayoutOrder = 1
			header.Size = UDim2.new(1, 0, 0, isQuickPicks and 54 or 34)
			header.BackgroundTransparency = 1
			header.Parent = secFrame

			if isQuickPicks then
				local eyebrow = Components.label(header, "START RADIO FROM A SONG", 11, "SemiBold", Theme.Colors.TextSecondary)
				eyebrow.Position = UDim2.new(0, 0, 0, 0)
				eyebrow.Size = UDim2.new(1, -200, 0, 16)
				local title = Components.label(header, sec.title or "Quick picks", 22, "Bold", Theme.Colors.TextPrimary)
				title.Position = UDim2.new(0, 0, 0, 18)
				title.Size = UDim2.new(1, -200, 0, 30)
			else
				local title = Components.label(header, sec.title or "Recommended", 22, "Bold", Theme.Colors.TextPrimary)
				title.Size = UDim2.new(1, -260, 1, 0)
			end

			local actions = Instance.new("Frame")
			actions.AnchorPoint = Vector2.new(1, 0.5)
			actions.Position = UDim2.new(1, 0, 0.5, 0)
			actions.Size = UDim2.fromOffset(190, 32)
			actions.BackgroundTransparency = 1
			actions.Parent = header
			Components.listLayout(actions, Enum.FillDirection.Horizontal, 8, Enum.HorizontalAlignment.Right, Enum.VerticalAlignment.Center)

			local playAll = Instance.new("TextButton")
			playAll.Size = UDim2.fromOffset(92, 32)
			playAll.BackgroundColor3 = Theme.Colors.PillActiveBg
			playAll.BackgroundTransparency = 1
			playAll.Text = "Play all"
			playAll.TextColor3 = Theme.Colors.TextPrimary
			playAll.AutoButtonColor = false
			playAll.Parent = actions
			Theme.applyFont(playAll, "SemiBold")
			playAll.TextSize = 13
			Components.corner(playAll, Theme.Radii.Pill)
			Components.stroke(playAll, Theme.Colors.Divider, 0.82, 1)
			playAll.MouseEnter:Connect(function()
				TweenService:Create(playAll, Theme.Tweens.Fast, { BackgroundTransparency = 0.86 }):Play()
			end)
			playAll.MouseLeave:Connect(function()
				TweenService:Create(playAll, Theme.Tweens.Fast, { BackgroundTransparency = 1 }):Play()
			end)
			playAll.MouseButton1Click:Connect(function()
				if sec.items and #sec.items > 0 then
					Player.playTrack(sec.items[1], sec.items, 1)
				end
			end)

			if not isQuickPicks then
				local carScroll = content
				Components.iconButton(actions, "chevron_left", 32, 16, function()
					TweenService:Create(carScroll, Theme.Tweens.Smooth, {
						CanvasPosition = Vector2.new(math.max(0, carScroll.CanvasPosition.X - 400), 0),
					}):Play()
				end)
				Components.iconButton(actions, "chevron_right", 32, 16, function()
					TweenService:Create(carScroll, Theme.Tweens.Smooth, {
						CanvasPosition = Vector2.new(carScroll.CanvasPosition.X + 400, 0),
					}):Play()
				end)
			end
		end
	end

	local function loadHome(browseId, params)
		showSkeletons()
		task.spawn(function()
			local url = string.format("%s/home?browseId=%s", Config.WORKER_URL, Http.urlEncode(browseId or "FEmusic_home"))
			if params then
				url = url .. "&params=" .. Http.urlEncode(params)
			end
			local data = Http.getJson(url)
			if data and data.sections then
				renderSections(data.sections)
			else
				renderSections({})
			end
		end)
	end

	local function renderChips()
		for _, c in ipairs(chipScroll:GetChildren()) do
			if c:IsA("TextButton") then
				c:Destroy()
			end
		end
		for i, ch in ipairs(DEFAULT_CHIPS) do
			local btn = Components.pillChip(chipScroll, ch.label, ch.label == activeChipLabel, function()
				activeChipLabel = ch.label
				renderChips()
				loadHome(ch.browseId, ch.params)
			end)
			btn.LayoutOrder = i
		end
	end

	renderChips()
	loadHome("FEmusic_home")

	return {
		frame = scroll,
		reload = function()
			loadHome("FEmusic_home")
		end,
	}
end

return HomeView

end

__YTM_MODULES["ui/views/now_playing"] = function()
local TweenService = game:GetService("TweenService")

local Config = require("core/config")
local Http = require("core/http")
local Player = require("core/player")
local Theme = require("ui/theme")
local Components = require("ui/components")

local NowPlaying = {}

function NowPlaying.create(parent, onMore)
	local panel = Instance.new("Frame")
	panel.Name = "NowPlayingView"
	panel.Position = UDim2.fromScale(0, 1)
	panel.Size = UDim2.fromScale(1, 1)
	panel.BackgroundColor3 = Theme.Colors.BgPrimary
	panel.BorderSizePixel = 0
	panel.Visible = false
	panel.ZIndex = 20
	panel.Parent = parent

	local bgGrad = Instance.new("UIGradient")
	bgGrad.Rotation = 90
	bgGrad.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, Theme.Colors.BgElevated),
		ColorSequenceKeypoint.new(0.65, Theme.Colors.BgPrimary),
		ColorSequenceKeypoint.new(1, Theme.Colors.BgPrimary),
	})
	bgGrad.Parent = panel

	Components.padding(panel, 28, 36, 28, 36)

	-- Left Column: Song | Video pill toggle + Large Art / VideoFrame
	local leftCol = Instance.new("Frame")
	leftCol.Size = UDim2.new(0.52, -16, 1, 0)
	leftCol.BackgroundTransparency = 1
	leftCol.Parent = panel

	local togglePill = Instance.new("Frame")
	togglePill.AnchorPoint = Vector2.new(0.5, 0)
	togglePill.Position = UDim2.new(0.5, 0, 0, 4)
	togglePill.Size = UDim2.fromOffset(156, 34)
	togglePill.BackgroundColor3 = Theme.Colors.SurfaceHover
	togglePill.BackgroundTransparency = 0.9
	togglePill.Parent = leftCol
	Components.corner(togglePill, Theme.Radii.Pill)

	local songBtn = Instance.new("TextButton")
	songBtn.Size = UDim2.new(0.5, 0, 1, 0)
	songBtn.BackgroundColor3 = Theme.Colors.SurfaceHover
	songBtn.BackgroundTransparency = 0.82
	Theme.applyFont(songBtn, "Medium")
	songBtn.TextSize = 13
	songBtn.TextColor3 = Theme.Colors.TextPrimary
	songBtn.Text = "Song"
	songBtn.Parent = togglePill
	Components.corner(songBtn, Theme.Radii.Pill)

	local videoBtn = Instance.new("TextButton")
	videoBtn.Position = UDim2.fromScale(0.5, 0)
	videoBtn.Size = UDim2.new(0.5, 0, 1, 0)
	videoBtn.BackgroundColor3 = Theme.Colors.SurfaceHover
	videoBtn.BackgroundTransparency = 1
	Theme.applyFont(videoBtn, "Medium")
	videoBtn.TextSize = 13
	videoBtn.TextColor3 = Theme.Colors.TextSecondary
	videoBtn.Text = "Video"
	videoBtn.Parent = togglePill
	Components.corner(videoBtn, Theme.Radii.Pill)

	local mediaBox = Instance.new("Frame")
	mediaBox.AnchorPoint = Vector2.new(0.5, 0.5)
	mediaBox.Position = UDim2.new(0.5, 0, 0.52, 0)
	mediaBox.Size = UDim2.new(0.85, 0, 0.72, 0)
	mediaBox.BackgroundColor3 = Theme.Colors.BgCard
	mediaBox.ClipsDescendants = true
	mediaBox.Parent = leftCol
	Components.corner(mediaBox, Theme.Radii.Card)

	local aspect = Instance.new("UIAspectRatioConstraint")
	aspect.AspectRatio = 1
	aspect.Parent = mediaBox

	local art = Instance.new("ImageLabel")
	art.Size = UDim2.fromScale(1, 1)
	art.BackgroundTransparency = 1
	art.ScaleType = Enum.ScaleType.Crop
	art.Parent = mediaBox

	local videoFrame = Instance.new("VideoFrame")
	videoFrame.Size = UDim2.fromScale(1, 1)
	videoFrame.BackgroundTransparency = 1
	videoFrame.Visible = false
	videoFrame.Parent = mediaBox
	Player.setVideoFrame(videoFrame)

	local function updateModeToggle()
		local isVid = Player.mode == "video"
		songBtn.BackgroundTransparency = isVid and 1 or 0.82
		songBtn.TextColor3 = isVid and Theme.Colors.TextSecondary or Theme.Colors.TextPrimary
		videoBtn.BackgroundTransparency = isVid and 0.82 or 1
		videoBtn.TextColor3 = isVid and Theme.Colors.TextPrimary or Theme.Colors.TextSecondary
		-- Executor-local files never decode in VideoFrame (measured TimeLength 0
		-- for mp4 and webm), so the cover art stays and only its frame changes.
		art.Visible = true
		videoFrame.Visible = false
		aspect.AspectRatio = isVid and 1.777 or 1
	end

	songBtn.MouseButton1Click:Connect(function()
		Player.setMode("audio")
		updateModeToggle()
	end)
	videoBtn.MouseButton1Click:Connect(function()
		Player.setMode("video")
		updateModeToggle()
	end)

	-- Right Column: UP NEXT | LYRICS | RELATED
	local rightCol = Instance.new("Frame")
	rightCol.Position = UDim2.new(0.52, 16, 0, 0)
	rightCol.Size = UDim2.new(0.48, -16, 1, 0)
	rightCol.BackgroundTransparency = 1
	rightCol.Parent = panel

	local tabBar = Instance.new("Frame")
	tabBar.Size = UDim2.new(1, 0, 0, 44)
	tabBar.BackgroundTransparency = 1
	tabBar.Parent = rightCol

	local tabBorder = Instance.new("Frame")
	tabBorder.AnchorPoint = Vector2.new(0, 1)
	tabBorder.Position = UDim2.fromScale(0, 1)
	tabBorder.Size = UDim2.new(1, 0, 0, 1)
	tabBorder.BackgroundColor3 = Theme.Colors.Divider
	tabBorder.BackgroundTransparency = 0.88
	tabBorder.BorderSizePixel = 0
	tabBorder.Parent = tabBar

	local indicator = Instance.new("Frame")
	indicator.AnchorPoint = Vector2.new(0, 1)
	indicator.Position = UDim2.fromScale(0, 1)
	indicator.Size = UDim2.new(0.333, 0, 0, 2)
	indicator.BackgroundColor3 = Theme.Colors.TextPrimary
	indicator.BorderSizePixel = 0
	indicator.Parent = tabBar

	local tabNames = { "UP NEXT", "LYRICS", "RELATED" }
	local tabButtons = {}
	local activeTab = 1

	local bodyScroll = Instance.new("ScrollingFrame")
	bodyScroll.Position = UDim2.fromOffset(0, 54)
	bodyScroll.Size = UDim2.new(1, 0, 1, -54)
	bodyScroll.BackgroundTransparency = 1
	bodyScroll.BorderSizePixel = 0
	bodyScroll.ScrollBarThickness = 4
	bodyScroll.ScrollBarImageColor3 = Theme.Colors.TextMuted
	bodyScroll.ScrollBarImageTransparency = 0.75
	bodyScroll.CanvasSize = UDim2.new(0, 0, 0, 0)
	bodyScroll.AutomaticCanvasSize = Enum.AutomaticSize.Y
	bodyScroll.Parent = rightCol
	Components.listLayout(bodyScroll, Enum.FillDirection.Vertical, 6)

	local cachedLyricsId = nil
	local cachedLyricsText = nil
	local cachedRelatedId = nil
	local cachedRelatedList = nil

	local function clearBody()
		for _, c in ipairs(bodyScroll:GetChildren()) do
			if c:IsA("GuiObject") then
				c:Destroy()
			end
		end
	end

	local function renderBody()
		clearBody()
		local track = Player.currentTrack

		if activeTab == 1 then
			local q = Player.queue or {}
			if #q == 0 then
				local lbl = Instance.new("TextLabel")
				lbl.Size = UDim2.new(1, 0, 0, 50)
				lbl.BackgroundTransparency = 1
				Theme.applyFont(lbl, "Regular")
				lbl.TextSize = 14
				lbl.TextColor3 = Theme.Colors.TextSecondary
				lbl.Text = "Queue is empty."
				lbl.Parent = bodyScroll
				return
			end
			for idx, item in ipairs(q) do
				local isAct = track and track.id == item.id
				local row = Components.trackRow(bodyScroll, item, isAct, Player.loadThumb, function(tr)
					Player.playTrack(tr, q, idx)
				end, onMore)
				row.LayoutOrder = idx
			end
		elseif activeTab == 2 then
			if not track then
				return
			end
			local lbl = Instance.new("TextLabel")
			lbl.Size = UDim2.new(1, 0, 0, 0)
			lbl.AutomaticSize = Enum.AutomaticSize.Y
			lbl.BackgroundTransparency = 1
			Theme.applyFont(lbl, "Regular")
			lbl.TextSize = 15
			lbl.TextColor3 = Theme.Colors.TextPrimary
			lbl.TextXAlignment = Enum.TextXAlignment.Left
			lbl.TextYAlignment = Enum.TextYAlignment.Top
			lbl.TextWrapped = true
			lbl.Parent = bodyScroll

			if cachedLyricsId == track.id then
				lbl.Text = cachedLyricsText or "Lyrics not available for this track."
			else
				lbl.Text = "Loading lyrics..."
				task.spawn(function()
					local res = Http.getJson(
						string.format("%s/lyrics?id=%s", Config.WORKER_URL, Http.urlEncode(track.id))
					)
					cachedLyricsId = track.id
					cachedLyricsText = (res and res.available and res.lyrics)
						or "Lyrics not available for this track."
					if lbl.Parent and activeTab == 2 then
						lbl.Text = cachedLyricsText
					end
				end)
			end
		elseif activeTab == 3 then
			if not track then
				return
			end
			if cachedRelatedId == track.id and cachedRelatedList then
				for idx, item in ipairs(cachedRelatedList) do
					local row = Components.trackRow(bodyScroll, item, false, Player.loadThumb, function(tr)
						Player.playTrack(tr, cachedRelatedList, idx)
					end, onMore)
					row.LayoutOrder = idx
				end
			else
				local sk = Components.skeleton(bodyScroll, UDim2.new(1, 0, 0, 56), Theme.Radii.Card)
				task.spawn(function()
					local res = Http.getJson(
						string.format("%s/related?id=%s", Config.WORKER_URL, Http.urlEncode(track.id))
					)
					cachedRelatedId = track.id
					cachedRelatedList = (res and res.related) or {}
					if sk.Parent and activeTab == 3 then
						renderBody()
					end
				end)
			end
		end
	end

	for i, name in ipairs(tabNames) do
		local b = Instance.new("TextButton")
		b.Position = UDim2.fromScale((i - 1) / 3, 0)
		b.Size = UDim2.new(1 / 3, 0, 1, 0)
		b.BackgroundTransparency = 1
		Theme.applyFont(b, "Medium")
		b.TextSize = 13
		b.TextColor3 = i == 1 and Theme.Colors.TextPrimary or Theme.Colors.TextSecondary
		b.Text = name
		b.Parent = tabBar
		tabButtons[i] = b

		b.MouseButton1Click:Connect(function()
			activeTab = i
			for j, btn in ipairs(tabButtons) do
				btn.TextColor3 = j == i and Theme.Colors.TextPrimary or Theme.Colors.TextSecondary
			end
			TweenService:Create(indicator, Theme.Tweens.Fast, {
				Position = UDim2.new((i - 1) / 3, 0, 1, 0),
			}):Play()
			renderBody()
		end)
	end

	Player.on("track", function(track)
		if track then
			Player.loadThumb(track.id, track.thumbnail, art)
			if panel.Visible then
				renderBody()
			end
		end
	end)

	Player.on("ambient", function(col)
		bgGrad.Color = ColorSequence.new({
			ColorSequenceKeypoint.new(0, col),
			ColorSequenceKeypoint.new(0.65, Theme.Colors.BgPrimary),
			ColorSequenceKeypoint.new(1, Theme.Colors.BgPrimary),
		})
	end)

	Player.on("state", function()
		updateModeToggle()
	end)

	local isOpen = false
	local function setOpen(open)
		isOpen = open
		if open then
			panel.Visible = true
			renderBody()
			TweenService:Create(panel, Theme.Tweens.Smooth, {
				Position = UDim2.fromScale(0, 0),
			}):Play()
		else
			local tw = TweenService:Create(panel, Theme.Tweens.Smooth, {
				Position = UDim2.fromScale(0, 1),
			})
			tw:Play()
			tw.Completed:Connect(function()
				if not isOpen then
					panel.Visible = false
				end
			end)
		end
	end

	return {
		frame = panel,
		setOpen = setOpen,
		isOpen = function()
			return isOpen
		end,
	}
end

return NowPlaying

end

__YTM_MODULES["ui/views/player_bar"] = function()
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local Theme = require("ui/theme")
local Icons = require("ui/icons")
local Components = require("ui/components")
local Player = require("core/player")

local PlayerBar = {}

function PlayerBar.create(parent, callbacks)
	local bar = Instance.new("Frame")
	bar.Name = "BottomPlayerBar"
	bar.AnchorPoint = Vector2.new(0, 1)
	bar.Position = UDim2.fromScale(0, 1)
	bar.Size = UDim2.new(1, 0, 0, Theme.Layout.PlayerBarHeight)
	bar.BackgroundColor3 = Theme.Colors.BgElevated
	bar.BorderSizePixel = 0
	bar.ZIndex = 30
	bar.Parent = parent

	-- Top-edge interactive Progress Bar
	local progHit = Instance.new("TextButton")
	progHit.Position = UDim2.fromOffset(0, -10)
	progHit.Size = UDim2.new(1, 0, 0, 20)
	progHit.BackgroundTransparency = 1
	progHit.Text = ""
	progHit.ZIndex = 35
	progHit.Parent = bar

	local progTrack = Instance.new("Frame")
	progTrack.AnchorPoint = Vector2.new(0, 0.5)
	progTrack.Position = UDim2.fromScale(0, 0.5)
	progTrack.Size = UDim2.new(1, 0, 0, 2)
	progTrack.BackgroundColor3 = Color3.new(1, 1, 1)
	progTrack.BackgroundTransparency = 0.85
	progTrack.BorderSizePixel = 0
	progTrack.Parent = progHit

	local progFill = Instance.new("Frame")
	progFill.Size = UDim2.new(0, 0, 1, 0)
	progFill.BackgroundColor3 = Theme.Colors.AccentRed
	progFill.BorderSizePixel = 0
	progFill.Parent = progTrack

	local knob = Instance.new("Frame")
	knob.AnchorPoint = Vector2.new(0.5, 0.5)
	knob.Position = UDim2.fromScale(1, 0.5)
	knob.Size = UDim2.fromOffset(12, 12)
	knob.BackgroundColor3 = Theme.Colors.ProgressRed
	knob.Visible = false
	knob.Parent = progFill
	Components.corner(knob, Theme.Radii.Pill)

	local timeTip = Instance.new("TextLabel")
	timeTip.AnchorPoint = Vector2.new(0.5, 1)
	timeTip.Position = UDim2.new(0.5, 0, 0, -6)
	timeTip.Size = UDim2.fromOffset(48, 20)
	timeTip.BackgroundColor3 = Theme.Colors.BgPrimary
	Theme.applyFont(timeTip, "Medium")
	timeTip.TextSize = 11
	timeTip.TextColor3 = Theme.Colors.TextPrimary
	timeTip.Visible = false
	timeTip.Parent = knob
	Components.corner(timeTip, Theme.Radii.MiniThumb)

	local scrubbing = false
	local function seekFromX(x)
		local absPos = progTrack.AbsolutePosition.X
		local absSize = math.max(1, progTrack.AbsoluteSize.X)
		local ratio = math.clamp((x - absPos) / absSize, 0, 1)
		progFill.Size = UDim2.new(ratio, 0, 1, 0)
		local targetSec = ratio * (Player.duration or 0)
		timeTip.Text = Player.formatTime(targetSec)
		return targetSec
	end

	progHit.MouseEnter:Connect(function()
		TweenService:Create(progTrack, Theme.Tweens.Fast, { Size = UDim2.new(1, 0, 0, 5) }):Play()
		knob.Visible = true
	end)
	progHit.MouseLeave:Connect(function()
		if not scrubbing then
			TweenService:Create(progTrack, Theme.Tweens.Fast, { Size = UDim2.new(1, 0, 0, 2) }):Play()
			knob.Visible = false
			timeTip.Visible = false
		end
	end)
	progHit.InputBegan:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton1 then
			scrubbing = true
			timeTip.Visible = true
			seekFromX(input.Position.X)
		end
	end)
	UserInputService.InputChanged:Connect(function(input)
		if scrubbing and input.UserInputType == Enum.UserInputType.MouseMovement then
			seekFromX(input.Position.X)
		end
	end)
	UserInputService.InputEnded:Connect(function(input)
		if scrubbing and input.UserInputType == Enum.UserInputType.MouseButton1 then
			scrubbing = false
			timeTip.Visible = false
			knob.Visible = false
			TweenService:Create(progTrack, Theme.Tweens.Fast, { Size = UDim2.new(1, 0, 0, 2) }):Play()
			Player.seek(seekFromX(input.Position.X))
		end
	end)

	-- Left Controls: Prev, Play/Pause, Next, Time
	local left = Instance.new("Frame")
	left.Size = UDim2.new(0.28, 0, 1, 0)
	left.BackgroundTransparency = 1
	left.Parent = bar
	Components.padding(left, 0, 0, 0, 14)
	Components.listLayout(left, Enum.FillDirection.Horizontal, 6, Enum.HorizontalAlignment.Left, Enum.VerticalAlignment.Center)

	Components.iconButton(left, "skip_prev", 36, 20, function()
		Player.prev()
	end)
	local playBtn, playIcon = Components.iconButton(left, "play", 42, 26, function()
		Player.togglePlay()
	end)
	Components.iconButton(left, "skip_next", 36, 20, function()
		Player.next()
	end)

	local timeLbl = Instance.new("TextLabel")
	timeLbl.Size = UDim2.fromOffset(92, 20)
	timeLbl.BackgroundTransparency = 1
	Theme.applyFont(timeLbl, "Regular")
	timeLbl.TextSize = 12
	timeLbl.TextColor3 = Theme.Colors.TextSecondary
	timeLbl.TextXAlignment = Enum.TextXAlignment.Left
	timeLbl.Text = "0:00 / 0:00"
	timeLbl.Parent = left

	-- Center: Mini-thumb + Title/Artist + Like/Dislike/More
	local center = Instance.new("Frame")
	center.AnchorPoint = Vector2.new(0.5, 0.5)
	center.Position = UDim2.fromScale(0.5, 0.5)
	center.Size = UDim2.new(0.42, 0, 1, 0)
	center.BackgroundTransparency = 1
	center.Parent = bar

	local miniThumb = Instance.new("ImageLabel")
	miniThumb.AnchorPoint = Vector2.new(0, 0.5)
	miniThumb.Position = UDim2.new(0, 0, 0.5, 0)
	miniThumb.Size = UDim2.fromOffset(Theme.Layout.MiniThumbSize, Theme.Layout.MiniThumbSize)
	miniThumb.BackgroundColor3 = Theme.Colors.BgSkeleton
	miniThumb.ScaleType = Enum.ScaleType.Crop
	miniThumb.Parent = center
	Components.corner(miniThumb, Theme.Radii.MiniThumb)

	local trackTitle = Instance.new("TextLabel")
	trackTitle.Position = UDim2.fromOffset(56, 16)
	trackTitle.Size = UDim2.new(1, -172, 0, 20)
	trackTitle.BackgroundTransparency = 1
	Theme.applyFont(trackTitle, "Medium")
	trackTitle.TextSize = 14
	trackTitle.TextColor3 = Theme.Colors.TextPrimary
	trackTitle.TextXAlignment = Enum.TextXAlignment.Left
	trackTitle.TextTruncate = Enum.TextTruncate.AtEnd
	trackTitle.Text = "Not playing"
	trackTitle.Parent = center

	local trackArtist = Instance.new("TextLabel")
	trackArtist.Position = UDim2.fromOffset(56, 36)
	trackArtist.Size = UDim2.new(1, -172, 0, 18)
	trackArtist.BackgroundTransparency = 1
	Theme.applyFont(trackArtist, "Regular")
	trackArtist.TextSize = 13
	trackArtist.TextColor3 = Theme.Colors.TextSecondary
	trackArtist.TextXAlignment = Enum.TextXAlignment.Left
	trackArtist.TextTruncate = Enum.TextTruncate.AtEnd
	trackArtist.Text = "Select a song to play"
	trackArtist.Parent = center

	local actions = Instance.new("Frame")
	actions.AnchorPoint = Vector2.new(1, 0.5)
	actions.Position = UDim2.new(1, 0, 0.5, 0)
	actions.Size = UDim2.fromOffset(108, 36)
	actions.BackgroundTransparency = 1
	actions.Parent = center
	Components.listLayout(actions, Enum.FillDirection.Horizontal, 2)

	local _, dislikeIcon = Components.iconButton(actions, "thumb_down", 34, 18, function()
		if Player.currentTrack then
			Player.toggleDislike(Player.currentTrack)
		end
	end)
	local _, likeIcon = Components.iconButton(actions, "thumb_up", 34, 18, function()
		if Player.currentTrack then
			Player.toggleLike(Player.currentTrack)
		end
	end)
	Components.iconButton(actions, "more_vert", 34, 18, function()
		if Player.currentTrack and callbacks.onMore then
			callbacks.onMore(Player.currentTrack, bar)
		end
	end)

	-- Right: Volume + Mute + Repeat + Shuffle + Cache badge + Expand chevron
	local right = Instance.new("Frame")
	right.AnchorPoint = Vector2.new(1, 0)
	right.Position = UDim2.fromScale(1, 0)
	right.Size = UDim2.new(0.28, 0, 1, 0)
	right.BackgroundTransparency = 1
	right.Parent = bar
	Components.padding(right, 0, 14, 0, 0)
	Components.listLayout(right, Enum.FillDirection.Horizontal, 4, Enum.HorizontalAlignment.Right, Enum.VerticalAlignment.Center)

	-- Volume slider
	local volWrap = Instance.new("TextButton")
	volWrap.Size = UDim2.fromOffset(64, 24)
	volWrap.BackgroundTransparency = 1
	volWrap.Text = ""
	volWrap.Parent = right

	local volTrack = Instance.new("Frame")
	volTrack.AnchorPoint = Vector2.new(0, 0.5)
	volTrack.Position = UDim2.fromScale(0, 0.5)
	volTrack.Size = UDim2.new(1, 0, 0, 3)
	volTrack.BackgroundColor3 = Theme.Colors.Divider
	volTrack.BackgroundTransparency = 0.75
	volTrack.Parent = volWrap
	Components.corner(volTrack, Theme.Radii.Pill)

	local volFill = Instance.new("Frame")
	volFill.Size = UDim2.new(Player.data.settings.volume or 0.75, 0, 1, 0)
	volFill.BackgroundColor3 = Theme.Colors.TextPrimary
	volFill.Parent = volTrack
	Components.corner(volFill, Theme.Radii.Pill)

	volWrap.MouseButton1Down:Connect(function(x)
		local ratio = math.clamp((x - volTrack.AbsolutePosition.X) / math.max(1, volTrack.AbsoluteSize.X), 0, 1)
		Player.setVolume(ratio)
	end)

	local _, muteIcon = Components.iconButton(right, "volume_high", 32, 18, function()
		Player.toggleMute()
	end)
	local _, repIcon = Components.iconButton(right, "repeat", 32, 18, function()
		Player.cycleRepeat()
	end)
	local _, shufIcon = Components.iconButton(right, "shuffle", 32, 18, function()
		Player.toggleShuffle()
	end)
	local _, cacheIcon = Components.iconButton(right, "download", 30, 16, function()
		if Player.currentTrack then
			Player.downloadTrack(Player.currentTrack)
		end
	end)
	local _, expandIcon = Components.iconButton(right, "keyboard_arrow_up", 34, 20, function()
		if callbacks.onToggleNowPlaying then
			callbacks.onToggleNowPlaying()
		end
	end)
	expandIcon.Rotation = 180

	Player.on("track", function(track)
		if track then
			trackTitle.Text = track.title or "Unknown"
			trackArtist.Text = track.artist or ""
			Player.loadThumb(track.id, track.thumbnail, miniThumb)
		end
	end)

	Player.on("time", function(pos, dur)
		if not scrubbing then
			local ratio = (dur and dur > 0) and math.clamp(pos / dur, 0, 1) or 0
			progFill.Size = UDim2.new(ratio, 0, 1, 0)
		end
		timeLbl.Text = string.format("%s / %s", Player.formatTime(pos), Player.formatTime(dur))
	end)

	Player.on("state", function()
		Icons.apply(playIcon, Player.isPlaying and "pause" or "play", Theme.Colors.TextPrimary)
		local muted = Player.data.settings.muted
		Icons.apply(muteIcon, muted and "volume_mute" or "volume_high", Theme.Colors.TextPrimary)
		volFill.Size = UDim2.new(muted and 0 or (Player.data.settings.volume or 0.75), 0, 1, 0)

		local rep = Player.data.settings.repeatMode
		Icons.apply(
			repIcon,
			rep == "one" and "repeat_one" or "repeat",
			rep == "off" and Theme.Colors.TextMuted or Theme.Colors.TextPrimary
		)
		shufIcon.ImageColor3 = Player.data.settings.shuffle and Theme.Colors.TextPrimary or Theme.Colors.TextMuted

		if Player.currentTrack then
			likeIcon.ImageColor3 = Player.isLiked(Player.currentTrack.id) and Theme.Colors.TextPrimary or Theme.Colors.TextMuted
			dislikeIcon.ImageColor3 = Player.isDisliked(Player.currentTrack.id) and Theme.Colors.TextPrimary or Theme.Colors.TextMuted
			local dl = Player.isDownloaded(Player.currentTrack.id)
			Icons.apply(cacheIcon, dl and "check" or "download", dl and Theme.Colors.AccentRed or Theme.Colors.TextMuted)
		end
	end)

	return {
		frame = bar,
		setExpanded = function(open)
			TweenService:Create(expandIcon, Theme.Tweens.Fast, {
				Rotation = open and 0 or 180,
			}):Play()
		end,
	}
end

return PlayerBar

end

__YTM_MODULES["ui/views/search"] = function()
local Config = require("core/config")
local Http = require("core/http")
local Player = require("core/player")
local Theme = require("ui/theme")
local Icons = require("ui/icons")
local Components = require("ui/components")

local SearchView = {}

function SearchView.create(parent, onMore)
	local scroll = Instance.new("ScrollingFrame")
	scroll.Name = "SearchView"
	scroll.Size = UDim2.fromScale(1, 1)
	scroll.BackgroundTransparency = 1
	scroll.BorderSizePixel = 0
	scroll.ScrollBarThickness = 4
	scroll.ScrollBarImageColor3 = Theme.Colors.TextMuted
	scroll.ScrollBarImageTransparency = 0.75
	scroll.CanvasSize = UDim2.new(0, 0, 0, 0)
	scroll.AutomaticCanvasSize = Enum.AutomaticSize.Y
	scroll.Visible = false
	scroll.Parent = parent
	Components.padding(scroll, 18, 28, 96, 28)
	Components.listLayout(scroll, Enum.FillDirection.Vertical, 18)

	local filterBar = Instance.new("Frame")
	filterBar.LayoutOrder = 1
	filterBar.Size = UDim2.new(1, 0, 0, 38)
	filterBar.BackgroundTransparency = 1
	filterBar.Parent = scroll
	Components.listLayout(filterBar, Enum.FillDirection.Horizontal, 10)

	local resultsWrap = Instance.new("Frame")
	resultsWrap.LayoutOrder = 2
	resultsWrap.Size = UDim2.new(1, 0, 0, 0)
	resultsWrap.AutomaticSize = Enum.AutomaticSize.Y
	resultsWrap.BackgroundTransparency = 1
	resultsWrap.Parent = scroll
	Components.listLayout(resultsWrap, Enum.FillDirection.Vertical, 14)

	local currentQuery = ""
	local currentType = "all"

	local function clearResults()
		for _, c in ipairs(resultsWrap:GetChildren()) do
			if c:IsA("GuiObject") then
				c:Destroy()
			end
		end
	end

	local function runSearch(q, filterType)
		currentQuery = q
		currentType = filterType or "all"
		clearResults()

		for i = 1, 5 do
			local sk = Components.skeleton(resultsWrap, UDim2.new(1, 0, 0, 56), Theme.Radii.Card)
			sk.LayoutOrder = i
		end

		task.spawn(function()
			local url = string.format(
				"%s/search?q=%s&type=%s",
				Config.WORKER_URL,
				Http.urlEncode(currentQuery),
				currentType
			)
			local data = Http.getJson(url)
			clearResults()
			if not data then
				return
			end

			local order = 1
			if data.topResult then
				local topHeader = Components.label(resultsWrap, "Top result", 20, "Bold", Theme.Colors.TextPrimary)
				topHeader.LayoutOrder = order
				order = order + 1
				topHeader.Size = UDim2.new(1, 0, 0, 26)

				local card = Instance.new("Frame")
				card.LayoutOrder = order
				order = order + 1
				card.Size = UDim2.new(1, 0, 0, 104)
				card.BackgroundColor3 = Theme.Colors.SurfaceHover
				card.BackgroundTransparency = 0.92
				card.Parent = resultsWrap
				Components.corner(card, Theme.Radii.Card)
				Components.padding(card, 14, 16, 14, 16)

				local art = Instance.new("ImageLabel")
				art.Size = UDim2.fromOffset(76, 76)
				art.BackgroundColor3 = Theme.Colors.BgSkeleton
				art.ScaleType = Enum.ScaleType.Crop
				art.ClipsDescendants = true
				art.Parent = card
				Components.corner(art, Theme.Radii.Card)
				Player.loadThumb(data.topResult.id, data.topResult.thumbnail, art)

				local t = Components.label(card, data.topResult.title, 18, "Bold", Theme.Colors.TextPrimary)
				t.Position = UDim2.fromOffset(94, 10)
				t.Size = UDim2.new(1, -170, 0, 24)

				local s = Components.label(card, data.topResult.artist, 14, "Regular", Theme.Colors.TextSecondary)
				s.Position = UDim2.fromOffset(94, 38)
				s.Size = UDim2.new(1, -170, 0, 20)

				local playBtn = Instance.new("TextButton")
				playBtn.AnchorPoint = Vector2.new(1, 0.5)
				playBtn.Position = UDim2.new(1, -8, 0.5, 0)
				playBtn.Size = UDim2.fromOffset(44, 44)
				playBtn.BackgroundColor3 = Theme.Colors.PillActiveBg
				playBtn.Text = ""
				playBtn.Parent = card
				Components.corner(playBtn, Theme.Radii.Pill)

				local pIcon = Instance.new("ImageLabel")
				pIcon.AnchorPoint = Vector2.new(0.5, 0.5)
				pIcon.Position = UDim2.fromScale(0.53, 0.5)
				pIcon.Size = UDim2.fromOffset(22, 22)
				pIcon.BackgroundTransparency = 1
				pIcon.Parent = playBtn
				Icons.apply(pIcon, "play_arrow", Theme.Colors.PillActiveText)

				playBtn.MouseButton1Click:Connect(function()
					Player.playTrack(data.topResult, data.items, 1)
				end)
			end

			local shelves = data.shelves
			if not shelves or #shelves == 0 then
				shelves = {
					{
						title = currentType == "videos" and "Videos" or "Songs",
						items = data.items or {},
					},
				}
			end

			for _, sh in ipairs(shelves) do
				if sh.items and #sh.items > 0 then
					local listHeader = Components.label(resultsWrap, sh.title or "Results", 18, "Bold", Theme.Colors.TextPrimary)
					listHeader.LayoutOrder = order
					order = order + 1
					listHeader.Size = UDim2.new(1, 0, 0, 28)

					for idx, item in ipairs(sh.items) do
						local isAct = Player.currentTrack and Player.currentTrack.id == item.id
						local row = Components.trackRow(resultsWrap, item, isAct, Player.loadThumb, function(tr)
							Player.playTrack(tr, sh.items, idx)
						end, onMore)
						row.LayoutOrder = order
						order = order + 1
					end
				end
			end
		end)
	end

	local function renderFilters()
		for _, c in ipairs(filterBar:GetChildren()) do
			if c:IsA("TextButton") then
				c:Destroy()
			end
		end
		local defs = {
			{ id = "all", label = "All" },
			{ id = "songs", label = "Songs" },
			{ id = "videos", label = "Videos" },
		}
		for i, d in ipairs(defs) do
			local chip = Components.pillChip(filterBar, d.label, currentType == d.id, function()
				currentType = d.id
				renderFilters()
				if currentQuery ~= "" then
					runSearch(currentQuery, currentType)
				end
			end)
			chip.LayoutOrder = i
		end
	end

	renderFilters()

	return {
		frame = scroll,
		search = function(q)
			renderFilters()
			runSearch(q, currentType)
		end,
	}
end

return SearchView

end

__YTM_MODULES["ui/views/sidebar"] = function()
local TweenService = game:GetService("TweenService")

local Theme = require("ui/theme")
local Icons = require("ui/icons")
local Components = require("ui/components")
local Player = require("core/player")
local Storage = require("core/storage")

local Sidebar = {}

function Sidebar.create(parent, callbacks)
	local expanded = Player.data.settings.sidebarExpanded ~= false

	local bar = Instance.new("Frame")
	bar.Name = "Sidebar"
	bar.Size = UDim2.new(0, expanded and Theme.Layout.SidebarExpanded or Theme.Layout.SidebarCollapsed, 1, 0)
	bar.BackgroundColor3 = Theme.Colors.BgPrimary
	bar.BackgroundTransparency = 0.15
	bar.BorderSizePixel = 0
	bar.ClipsDescendants = true
	bar.Parent = parent

	local rightBorder = Instance.new("Frame")
	rightBorder.AnchorPoint = Vector2.new(1, 0)
	rightBorder.Position = UDim2.fromScale(1, 0)
	rightBorder.Size = UDim2.new(0, 1, 1, 0)
	rightBorder.BackgroundColor3 = Theme.Colors.Divider
	rightBorder.BackgroundTransparency = 0.9
	rightBorder.BorderSizePixel = 0
	rightBorder.Parent = bar

	local scroll = Instance.new("ScrollingFrame")
	scroll.Size = UDim2.fromScale(1, 1)
	scroll.BackgroundTransparency = 1
	scroll.BorderSizePixel = 0
	scroll.ScrollBarThickness = 3
	scroll.ScrollBarImageColor3 = Theme.Colors.TextMuted
	scroll.ScrollBarImageTransparency = 0.75
	scroll.CanvasSize = UDim2.new(0, 0, 0, 0)
	scroll.AutomaticCanvasSize = Enum.AutomaticSize.Y
	scroll.Parent = bar
	Components.padding(scroll, 12, 10, 12, 10)
	Components.listLayout(scroll, Enum.FillDirection.Vertical, 4)

	local navButtons = {}
	local textLabels = {}
	local expandedOnlyNodes = {}

	local function createNavItem(id, label, iconName, order)
		local btn = Instance.new("TextButton")
		btn.LayoutOrder = order
		btn.Size = UDim2.new(1, 0, 0, Theme.Layout.SidebarItemHeight)
		btn.BackgroundColor3 = Theme.Colors.SurfaceHover
		btn.BackgroundTransparency = 1
		btn.Text = ""
		btn.AutoButtonColor = false
		btn.Parent = scroll
		Components.corner(btn, Theme.Radii.Card)

		local icon = Instance.new("ImageLabel")
		icon.AnchorPoint = Vector2.new(0, 0.5)
		icon.Position = UDim2.new(0, 14, 0.5, 0)
		icon.Size = UDim2.fromOffset(22, 22)
		icon.BackgroundTransparency = 1
		icon.Parent = btn
		Icons.apply(icon, iconName, Theme.Colors.TextPrimary)

		local txt = Instance.new("TextLabel")
		txt.Position = UDim2.fromOffset(52, 0)
		txt.Size = UDim2.new(1, -60, 1, 0)
		txt.BackgroundTransparency = 1
		Theme.applyFont(txt, "Medium")
		txt.TextSize = 15
		txt.TextColor3 = Theme.Colors.TextPrimary
		txt.TextXAlignment = Enum.TextXAlignment.Left
		txt.Text = label
		txt.Visible = expanded
		txt.Parent = btn
		table.insert(textLabels, txt)

		btn.MouseEnter:Connect(function()
			if navButtons[id].active then
				return
			end
			TweenService:Create(btn, Theme.Tweens.Fast, { BackgroundTransparency = 0.92 }):Play()
		end)
		btn.MouseLeave:Connect(function()
			if navButtons[id].active then
				return
			end
			TweenService:Create(btn, Theme.Tweens.Fast, { BackgroundTransparency = 1 }):Play()
		end)
		btn.MouseButton1Click:Connect(function()
			if callbacks.onNavigate then
				callbacks.onNavigate(id)
			end
		end)

		navButtons[id] = { btn = btn, active = false }
		return btn
	end

	createNavItem("home", "Home", "home", 1)
	createNavItem("explore", "Explore", "explore", 2)
	createNavItem("library", "Library", "library", 3)

	-- Divider
	local div = Instance.new("Frame")
	div.LayoutOrder = 4
	div.Size = UDim2.new(1, 0, 0, 1)
	div.BackgroundColor3 = Theme.Colors.Divider
	div.BackgroundTransparency = 0.88
	div.BorderSizePixel = 0
	div.Visible = expanded
	div.Parent = scroll
	table.insert(expandedOnlyNodes, div)

	-- New Playlist button
	local newPlBtn = Instance.new("TextButton")
	newPlBtn.LayoutOrder = 5
	newPlBtn.Size = UDim2.new(1, 0, 0, 38)
	newPlBtn.BackgroundColor3 = Theme.Colors.SurfaceHover
	newPlBtn.BackgroundTransparency = 0.9
	newPlBtn.Text = ""
	newPlBtn.AutoButtonColor = false
	newPlBtn.Visible = expanded
	newPlBtn.Parent = scroll
	Components.corner(newPlBtn, Theme.Radii.Pill)
	table.insert(expandedOnlyNodes, newPlBtn)

	local plusImg = Instance.new("ImageLabel")
	plusImg.AnchorPoint = Vector2.new(0, 0.5)
	plusImg.Position = UDim2.new(0, 16, 0.5, 0)
	plusImg.Size = UDim2.fromOffset(18, 18)
	plusImg.BackgroundTransparency = 1
	plusImg.Parent = newPlBtn
	Icons.apply(plusImg, "plus", Theme.Colors.TextPrimary)

	local plusLbl = Instance.new("TextLabel")
	plusLbl.Position = UDim2.fromOffset(42, 0)
	plusLbl.Size = UDim2.new(1, -50, 1, 0)
	plusLbl.BackgroundTransparency = 1
	Theme.applyFont(plusLbl, "Medium")
	plusLbl.TextSize = 14
	plusLbl.TextColor3 = Theme.Colors.TextPrimary
	plusLbl.TextXAlignment = Enum.TextXAlignment.Left
	plusLbl.Text = "New playlist"
	plusLbl.Parent = newPlBtn

	local playlistContainer = Instance.new("Frame")
	playlistContainer.LayoutOrder = 6
	playlistContainer.Size = UDim2.new(1, 0, 0, 0)
	playlistContainer.AutomaticSize = Enum.AutomaticSize.Y
	playlistContainer.BackgroundTransparency = 1
	playlistContainer.Visible = expanded
	playlistContainer.Parent = scroll
	Components.listLayout(playlistContainer, Enum.FillDirection.Vertical, 2)
	table.insert(expandedOnlyNodes, playlistContainer)

	local function refreshPlaylists()
		for _, c in ipairs(playlistContainer:GetChildren()) do
			if c:IsA("TextButton") then
				c:Destroy()
			end
		end

		-- Liked Music (pinned)
		local likedBtn = Instance.new("TextButton")
		likedBtn.Size = UDim2.new(1, 0, 0, 44)
		likedBtn.BackgroundColor3 = Theme.Colors.SurfaceHover
		likedBtn.BackgroundTransparency = 1
		likedBtn.Text = ""
		likedBtn.Parent = playlistContainer
		Components.corner(likedBtn, Theme.Radii.Card)

		local lt = Instance.new("TextLabel")
		lt.Position = UDim2.fromOffset(12, 4)
		lt.Size = UDim2.new(1, -36, 0, 18)
		lt.BackgroundTransparency = 1
		Theme.applyFont(lt, "Medium")
		lt.TextSize = 13
		lt.TextColor3 = Theme.Colors.TextPrimary
		lt.TextXAlignment = Enum.TextXAlignment.Left
		lt.Text = "Liked Music"
		lt.Parent = likedBtn

		local ls = Instance.new("TextLabel")
		ls.Position = UDim2.fromOffset(12, 22)
		ls.Size = UDim2.new(1, -36, 0, 16)
		ls.BackgroundTransparency = 1
		Theme.applyFont(ls, "Regular")
		ls.TextSize = 12
		ls.TextColor3 = Theme.Colors.TextSecondary
		ls.TextXAlignment = Enum.TextXAlignment.Left
		ls.Text = "Auto playlist"
		ls.Parent = likedBtn

		local pin = Instance.new("ImageLabel")
		pin.AnchorPoint = Vector2.new(1, 0.5)
		pin.Position = UDim2.new(1, -10, 0.5, 0)
		pin.Size = UDim2.fromOffset(14, 14)
		pin.BackgroundTransparency = 1
		pin.Parent = likedBtn
		Icons.apply(pin, "pin", Theme.Colors.TextSecondary)

		likedBtn.MouseButton1Click:Connect(function()
			if callbacks.onNavigate then
				callbacks.onNavigate("library")
			end
		end)

		for idx, pl in ipairs(Player.data.playlists or {}) do
			local pBtn = Instance.new("TextButton")
			pBtn.Size = UDim2.new(1, 0, 0, 40)
			pBtn.BackgroundColor3 = Theme.Colors.SurfaceHover
			pBtn.BackgroundTransparency = 1
			pBtn.Text = ""
			pBtn.Parent = playlistContainer
			Components.corner(pBtn, Theme.Radii.Card)

			local pt = Instance.new("TextLabel")
			pt.Position = UDim2.fromOffset(12, 0)
			pt.Size = UDim2.new(1, -24, 1, 0)
			pt.BackgroundTransparency = 1
			Theme.applyFont(pt, "Regular")
			pt.TextSize = 13
			pt.TextColor3 = Theme.Colors.TextPrimary
			pt.TextXAlignment = Enum.TextXAlignment.Left
			pt.TextTruncate = Enum.TextTruncate.AtEnd
			pt.Text = pl.name or ("Playlist #" .. idx)
			pt.Parent = pBtn

			pBtn.MouseButton1Click:Connect(function()
				if callbacks.onOpenPlaylist then
					callbacks.onOpenPlaylist(pl)
				end
			end)
		end
	end

	newPlBtn.MouseButton1Click:Connect(function()
		local count = #(Player.data.playlists or {}) + 1
		table.insert(Player.data.playlists, {
			name = "My Playlist #" .. count,
			tracks = {},
		})
		Storage.saveData(Player.data)
		refreshPlaylists()
		if callbacks.onToast then
			callbacks.onToast("Created My Playlist #" .. count)
		end
	end)

	refreshPlaylists()

	local function setActive(id)
		for k, item in pairs(navButtons) do
			local isAct = (k == id)
			item.active = isAct
			TweenService:Create(item.btn, Theme.Tweens.Fast, {
				BackgroundTransparency = isAct and 0.9 or 1,
			}):Play()
		end
	end

	local function toggle()
		expanded = not expanded
		Player.data.settings.sidebarExpanded = expanded
		Storage.saveData(Player.data)
		local targetW = expanded and Theme.Layout.SidebarExpanded or Theme.Layout.SidebarCollapsed
		TweenService:Create(bar, Theme.Tweens.Smooth, {
			Size = UDim2.new(0, targetW, 1, 0),
		}):Play()
		for _, lbl in ipairs(textLabels) do
			lbl.Visible = expanded
		end
		for _, node in ipairs(expandedOnlyNodes) do
			node.Visible = expanded
		end
	end

	return {
		frame = bar,
		setActive = setActive,
		toggle = toggle,
		refreshPlaylists = refreshPlaylists,
	}
end

return Sidebar

end

__YTM_MODULES["ui/views/topbar"] = function()
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local Theme = require("ui/theme")
local Icons = require("ui/icons")
local Components = require("ui/components")

local TopBar = {}

function TopBar.create(parent, rootFrame, callbacks)
	local bar = Instance.new("Frame")
	bar.Name = "TopBar"
	bar.Size = UDim2.new(1, 0, 0, Theme.Layout.TopBarHeight)
	bar.BackgroundColor3 = Theme.Colors.BgPrimary
	bar.BackgroundTransparency = 0.15
	bar.BorderSizePixel = 0
	bar.ZIndex = 10
	bar.Parent = parent

	local bottomLine = Instance.new("Frame")
	bottomLine.AnchorPoint = Vector2.new(0, 1)
	bottomLine.Position = UDim2.fromScale(0, 1)
	bottomLine.Size = UDim2.new(1, 0, 0, 1)
	bottomLine.BackgroundColor3 = Theme.Colors.Divider
	bottomLine.BackgroundTransparency = 0.88
	bottomLine.BorderSizePixel = 0
	bottomLine.Parent = bar

	-- Draggable TopBar
	local dragging = false
	local dragStart, startPos
	bar.InputBegan:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton1 then
			dragging = true
			dragStart = input.Position
			startPos = rootFrame.Position
		end
	end)
	UserInputService.InputChanged:Connect(function(input)
		if dragging and input.UserInputType == Enum.UserInputType.MouseMovement then
			local delta = input.Position - dragStart
			rootFrame.Position = UDim2.new(
				startPos.X.Scale,
				startPos.X.Offset + delta.X,
				startPos.Y.Scale,
				startPos.Y.Offset + delta.Y
			)
		end
	end)
	UserInputService.InputEnded:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton1 then
			dragging = false
		end
	end)

	-- Left: Hamburger + YTM Logo
	local left = Instance.new("Frame")
	left.Size = UDim2.fromOffset(220, Theme.Layout.TopBarHeight)
	left.BackgroundTransparency = 1
	left.Parent = bar
	Components.padding(left, 0, 0, 0, 16)
	Components.listLayout(left, Enum.FillDirection.Horizontal, 14, Enum.HorizontalAlignment.Left, Enum.VerticalAlignment.Center)

	Components.iconButton(left, "menu", 40, 22, function()
		if callbacks.onToggleSidebar then
			callbacks.onToggleSidebar()
		end
	end)

	local logoBtn = Instance.new("TextButton")
	logoBtn.Size = UDim2.fromOffset(122, 36)
	logoBtn.BackgroundTransparency = 1
	logoBtn.Text = ""
	logoBtn.Parent = left
	logoBtn.MouseButton1Click:Connect(function()
		if callbacks.onLogoClick then
			callbacks.onLogoClick()
		end
	end)

	local logoImg = Instance.new("ImageLabel")
	logoImg.AnchorPoint = Vector2.new(0, 0.5)
	logoImg.Position = UDim2.fromScale(0, 0.5)
	logoImg.Size = UDim2.fromOffset(28, 28)
	logoImg.BackgroundTransparency = 1
	logoImg.Parent = logoBtn
	Icons.apply(logoImg, "ytm_logo", nil, true)

	local logoText = Components.label(logoBtn, "Music", 20, "Bold", Theme.Colors.TextPrimary)
	logoText.Position = UDim2.fromOffset(36, 0)
	logoText.Size = UDim2.new(1, -36, 1, 0)

	-- Center: Search Box
	local searchWrap = Instance.new("Frame")
	searchWrap.AnchorPoint = Vector2.new(0.5, 0.5)
	searchWrap.Position = UDim2.fromScale(0.5, 0.5)
	searchWrap.Size = UDim2.new(0.42, 0, 0, 40)
	searchWrap.BackgroundColor3 = Theme.Colors.SearchBg
	searchWrap.BackgroundTransparency = 0.85
	searchWrap.Parent = bar
	Components.corner(searchWrap, Theme.Radii.Card)
	local searchStroke = Components.stroke(searchWrap, Theme.Colors.Divider, 0.85, 1)

	local sc = Instance.new("UISizeConstraint")
	sc.MinSize = Vector2.new(200, 40)
	sc.MaxSize = Vector2.new(480, 40)
	sc.Parent = searchWrap

	local searchIcon = Instance.new("ImageLabel")
	searchIcon.AnchorPoint = Vector2.new(0, 0.5)
	searchIcon.Position = UDim2.new(0, 14, 0.5, 0)
	searchIcon.Size = UDim2.fromOffset(18, 18)
	searchIcon.BackgroundTransparency = 1
	searchIcon.Parent = searchWrap
	Icons.apply(searchIcon, "search", Theme.Colors.TextSecondary)

	local input = Instance.new("TextBox")
	input.Position = UDim2.fromOffset(42, 0)
	input.Size = UDim2.new(1, -80, 1, 0)
	input.BackgroundTransparency = 1
	Theme.applyFont(input, "Regular")
	input.TextSize = 15
	input.TextColor3 = Theme.Colors.TextPrimary
	input.PlaceholderText = "Search songs, albums, artists..."
	input.PlaceholderColor3 = Theme.Colors.TextSecondary
	input.TextXAlignment = Enum.TextXAlignment.Left
	input.ClearTextOnFocus = false
	input.Text = ""
	input.Parent = searchWrap

	local clearBtn = Components.iconButton(searchWrap, "close", 32, 16, function()
		input.Text = ""
		if callbacks.onClearSearch then
			callbacks.onClearSearch()
		end
	end)
	clearBtn.AnchorPoint = Vector2.new(1, 0.5)
	clearBtn.Position = UDim2.new(1, -6, 0.5, 0)
	clearBtn.Visible = false

	input:GetPropertyChangedSignal("Text"):Connect(function()
		clearBtn.Visible = #input.Text > 0
	end)

	input.Focused:Connect(function()
		TweenService:Create(searchWrap, Theme.Tweens.Fast, {
			BackgroundColor3 = Theme.Colors.SearchBgFocused,
			BackgroundTransparency = 0,
		}):Play()
		TweenService:Create(searchStroke, Theme.Tweens.Fast, {
			Transparency = 0.5,
		}):Play()
	end)

	input.FocusLost:Connect(function(enterPressed)
		TweenService:Create(searchWrap, Theme.Tweens.Fast, {
			BackgroundColor3 = Theme.Colors.SearchBg,
			BackgroundTransparency = 0.85,
		}):Play()
		TweenService:Create(searchStroke, Theme.Tweens.Fast, {
			Transparency = 0.85,
		}):Play()
		if enterPressed and #input.Text > 0 and callbacks.onSearch then
			callbacks.onSearch(input.Text)
		end
	end)

	-- Right: Window controls
	local right = Instance.new("Frame")
	right.AnchorPoint = Vector2.new(1, 0.5)
	right.Position = UDim2.new(1, -12, 0.5, 0)
	right.Size = UDim2.fromOffset(84, 40)
	right.BackgroundTransparency = 1
	right.Parent = bar
	Components.listLayout(right, Enum.FillDirection.Horizontal, 6, Enum.HorizontalAlignment.Right, Enum.VerticalAlignment.Center)

	Components.iconButton(right, "minimize", 34, 18, function()
		if callbacks.onMinimize then
			callbacks.onMinimize()
		end
	end)
	Components.iconButton(right, "close", 34, 18, function()
		if callbacks.onClose then
			callbacks.onClose()
		end
	end)

	return {
		frame = bar,
		searchInput = input,
	}
end

return TopBar

end

-- Entry point: main.lua
local Players = game:GetService("Players")
local CoreGui = game:GetService("CoreGui")
local GuiService = game:GetService("GuiService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local Config = require("core/config")
local Storage = require("core/storage")
local Player = require("core/player")
local Theme = require("ui/theme")
local Icons = require("ui/icons")
local Components = require("ui/components")

local TopBar = require("ui/views/topbar")
local Sidebar = require("ui/views/sidebar")
local HomeView = require("ui/views/home")
local SearchView = require("ui/views/search")
local ExploreLibrary = require("ui/views/explore_library")
local NowPlaying = require("ui/views/now_playing")
local PlayerBar = require("ui/views/player_bar")

local function getGuiParent()
	local ok, cg = pcall(function()
		return (gethui and gethui()) or CoreGui
	end)
	if ok and cg then
		return cg
	end
	local lp = Players.LocalPlayer
	return lp and lp:WaitForChild("PlayerGui")
end

local guiParent = getGuiParent()
local existing = guiParent:FindFirstChild(Config.APP_NAME)
if existing then
	existing:Destroy()
end

Player.init()

local screenGui = Instance.new("ScreenGui")
screenGui.Name = Config.APP_NAME
screenGui.ResetOnSpawn = false
screenGui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
screenGui.Parent = guiParent

local root = Instance.new("Frame")
root.Name = "MainWindow"
root.AnchorPoint = Vector2.new(0.5, 0.5)
root.Position = UDim2.fromScale(0.5, 0.5)
root.Size = UDim2.fromOffset(980, 640)
root.BackgroundColor3 = Theme.Colors.BgPrimary
root.ClipsDescendants = true
root.Parent = screenGui
Components.corner(root, Theme.Radii.Popup)
Components.stroke(root, Theme.Colors.Divider, 0.85, 1)

local sizeConstraint = Instance.new("UISizeConstraint")
sizeConstraint.MinSize = Vector2.new(760, 480)
sizeConstraint.MaxSize = Vector2.new(1400, 900)
sizeConstraint.Parent = root

-- Ambient UIGradient Background
local ambientBg = Instance.new("Frame")
ambientBg.Name = "AmbientBackground"
ambientBg.Size = UDim2.new(1, 0, 0.55, 0)
ambientBg.BackgroundColor3 = Color3.new(1, 1, 1)
ambientBg.BackgroundTransparency = 0.65
ambientBg.BorderSizePixel = 0
ambientBg.ZIndex = 0
ambientBg.Parent = root

local ambientGrad = Instance.new("UIGradient")
ambientGrad.Rotation = 90
ambientGrad.Color = ColorSequence.new({
	ColorSequenceKeypoint.new(0, Theme.Colors.BgElevated),
	ColorSequenceKeypoint.new(1, Theme.Colors.BgPrimary),
})
ambientGrad.Transparency = NumberSequence.new({
	NumberSequenceKeypoint.new(0, 0.35),
	NumberSequenceKeypoint.new(1, 1),
})
ambientGrad.Parent = ambientBg

-- Toast Container (Bottom-Left above PlayerBar)
local toastContainer = Instance.new("Frame")
toastContainer.Name = "ToastContainer"
toastContainer.AnchorPoint = Vector2.new(0, 1)
toastContainer.Position = UDim2.new(0, 20, 1, -(Theme.Layout.PlayerBarHeight + 16))
toastContainer.Size = UDim2.fromOffset(360, 48)
toastContainer.BackgroundTransparency = 1
toastContainer.ZIndex = 60
toastContainer.Parent = root

Player.on("toast", function(msg)
	Components.showToast(toastContainer, msg)
end)

Player.on("ambient", function(col)
	ambientGrad.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, col),
		ColorSequenceKeypoint.new(1, Theme.Colors.BgPrimary),
	})
end)

-- Context Menu (3-dots)
local contextMenu = Instance.new("Frame")
contextMenu.Name = "ContextMenu"
contextMenu.Size = UDim2.fromOffset(200, 0)
contextMenu.AutomaticSize = Enum.AutomaticSize.Y
contextMenu.BackgroundColor3 = Theme.Colors.BgPopup
contextMenu.Visible = false
contextMenu.ZIndex = 70
contextMenu.Parent = root
Components.corner(contextMenu, Theme.Radii.Popup)
Components.stroke(contextMenu, Theme.Colors.Divider, 0.85, 1)
Components.padding(contextMenu, 6, 6, 6, 6)
Components.listLayout(contextMenu, Enum.FillDirection.Vertical, 2)

local sidebarRef
local function openContextMenu(track, anchorObj)
	for _, c in ipairs(contextMenu:GetChildren()) do
		if c:IsA("TextButton") then
			c:Destroy()
		end
	end

	local function addAction(label, fn)
		local b = Instance.new("TextButton")
		b.Size = UDim2.new(1, 0, 0, 34)
		b.BackgroundColor3 = Theme.Colors.SurfaceHover
		b.BackgroundTransparency = 1
		Theme.applyFont(b, "Medium")
		b.TextSize = 13
		b.TextColor3 = Theme.Colors.TextPrimary
		b.TextXAlignment = Enum.TextXAlignment.Left
		b.Text = label
		b.ZIndex = 71
		b.Parent = contextMenu
		Components.corner(b, Theme.Radii.Card)
		Components.padding(b, 0, 10, 0, 10)
		b.MouseEnter:Connect(function()
			b.BackgroundTransparency = 0.9
		end)
		b.MouseLeave:Connect(function()
			b.BackgroundTransparency = 1
		end)
		b.MouseButton1Click:Connect(function()
			contextMenu.Visible = false
			fn()
		end)
	end

	addAction("Download locally", function()
		Player.downloadTrack(track)
	end)
	addAction(Player.isLiked(track.id) and "Remove from Liked" or "Add to Liked", function()
		Player.toggleLike(track)
	end)
	if #(Player.data.playlists or {}) > 0 then
		local firstPl = Player.data.playlists[1]
		addAction("Add to " .. firstPl.name, function()
			table.insert(firstPl.tracks, {
				id = track.id,
				title = track.title,
				artist = track.artist,
				duration = track.duration,
				thumbnail = track.thumbnail,
			})
			Storage.saveData(Player.data)
			if sidebarRef then
				sidebarRef.refreshPlaylists()
			end
			Components.showToast(toastContainer, "Added to " .. firstPl.name)
		end)
	end
	addAction("Copy Video ID", function()
		if type(setclipboard) == "function" then
			pcall(setclipboard, track.id)
			Components.showToast(toastContainer, "Copied ID: " .. track.id)
		else
			Components.showToast(toastContainer, "ID: " .. track.id)
		end
	end)

	local ax = anchorObj.AbsolutePosition.X - root.AbsolutePosition.X
	local ay = anchorObj.AbsolutePosition.Y - root.AbsolutePosition.Y
	contextMenu.Position = UDim2.fromOffset(
		math.clamp(ax + anchorObj.AbsoluteSize.X - 200, 12, root.AbsoluteSize.X - 212),
		math.clamp(ay - 110, 72, root.AbsoluteSize.Y - 210)
	)
	contextMenu.Visible = true
end

-- Body Layout (between TopBar and BottomPlayerBar)
local body = Instance.new("Frame")
body.Name = "Body"
body.Position = UDim2.fromOffset(0, Theme.Layout.TopBarHeight)
body.Size = UDim2.new(1, 0, 1, -(Theme.Layout.TopBarHeight + Theme.Layout.PlayerBarHeight))
body.BackgroundTransparency = 1
body.ZIndex = 2
body.Parent = root

local contentArea = Instance.new("Frame")
contentArea.Name = "ContentArea"
contentArea.Position = UDim2.fromOffset(
	Player.data.settings.sidebarExpanded ~= false and Theme.Layout.SidebarExpanded or Theme.Layout.SidebarCollapsed,
	0
)
contentArea.Size = UDim2.new(
	1,
	-(Player.data.settings.sidebarExpanded ~= false and Theme.Layout.SidebarExpanded or Theme.Layout.SidebarCollapsed),
	1,
	0
)
contentArea.BackgroundTransparency = 1
contentArea.ClipsDescendants = true
contentArea.Parent = body

local homeView = HomeView.create(contentArea, openContextMenu)
local searchView = SearchView.create(contentArea, openContextMenu)
local exploreView = ExploreLibrary.createExplore(contentArea, openContextMenu)
local libraryView = ExploreLibrary.createLibrary(contentArea, openContextMenu)
local nowPlayingView = NowPlaying.create(body, openContextMenu)

local function showView(name)
	homeView.frame.Visible = name == "home"
	searchView.frame.Visible = name == "search"
	exploreView.frame.Visible = name == "explore"
	libraryView.frame.Visible = name == "library"
	if name == "explore" then
		exploreView.load()
	elseif name == "library" then
		libraryView.refresh()
	end
	if sidebarRef and (name == "home" or name == "explore" or name == "library") then
		sidebarRef.setActive(name)
	end
	if nowPlayingView.isOpen() then
		nowPlayingView.setOpen(false)
	end
end

sidebarRef = Sidebar.create(body, {
	onNavigate = showView,
	onToast = function(msg)
		Components.showToast(toastContainer, msg)
	end,
	onOpenPlaylist = function(pl)
		if pl.tracks and #pl.tracks > 0 then
			Player.playTrack(pl.tracks[1], pl.tracks, 1)
		else
			showView("library")
		end
	end,
})
sidebarRef.setActive("home")

-- Top-Edge Attached MacBook-Style Notch (Dynamic Island)
-- GuiService inset is subtracted so the notch hugs the physical top edge (y = 0
-- on screen), instead of floating ~36px lower inside the safe area.
local guiInsetY = 0
do
	local ok, inset = pcall(function()
		return GuiService:GetGuiInset()
	end)
	if ok and typeof(inset) == "Vector2" then
		guiInsetY = inset.Y
	end
end
local NOTCH_REST_Y = -guiInsetY

local notch = Instance.new("ImageButton")
notch.Name = "TopNotch"
notch.AnchorPoint = Vector2.new(0.5, 0)
notch.Position = UDim2.new(0.5, 0, 0, NOTCH_REST_Y)
notch.Size = UDim2.fromOffset(256, 56)
notch.BackgroundTransparency = 1
notch.ScaleType = Enum.ScaleType.Fit
notch.AutoButtonColor = false
notch.Visible = false
notch.ZIndex = 90
notch.Parent = screenGui
Icons.apply(notch, "notch", nil, true)

local notchContent = Instance.new("Frame")
notchContent.Position = UDim2.fromOffset(36, 4)
notchContent.Size = UDim2.new(1, -72, 1, -14)
notchContent.BackgroundTransparency = 1
notchContent.Parent = notch
Components.listLayout(notchContent, Enum.FillDirection.Horizontal, 8, Enum.HorizontalAlignment.Center, Enum.VerticalAlignment.Center)

local notchLogo = Instance.new("ImageLabel")
notchLogo.LayoutOrder = 1
notchLogo.Size = UDim2.fromOffset(20, 20)
notchLogo.BackgroundTransparency = 1
notchLogo.Parent = notchContent
Icons.apply(notchLogo, "ytm_logo", nil, true)

local notchEq = Components.equalizer(notchContent)
notchEq.LayoutOrder = 2
notchEq.Visible = false

local notchTitle = Components.label(notchContent, "YouTube Music", 13, "SemiBold", Theme.Colors.TextPrimary)
notchTitle.LayoutOrder = 3
notchTitle.Size = UDim2.new(1, -56, 0, 20)

Player.on("track", function(track)
	if track then
		notchTitle.Text = track.title or "YouTube Music"
	end
end)
Player.on("state", function()
	notchEq.Visible = Player.isPlaying
end)

local minimized = false
local function setMinimized(state)
	minimized = state
	if minimized then
		local twOut = TweenService:Create(root, Theme.Tweens.Smooth, {
			Position = UDim2.new(0.5, 0, 0, -340),
			Size = UDim2.fromOffset(320, 64),
		})
		twOut:Play()
		twOut.Completed:Connect(function()
			if minimized then
				root.Visible = false
			end
		end)
		notch.Visible = true
		notch.Position = UDim2.new(0.5, 0, 0, NOTCH_REST_Y - 60)
		TweenService:Create(notch, Theme.Tweens.Spring, {
			Position = UDim2.new(0.5, 0, 0, NOTCH_REST_Y),
		}):Play()
	else
		TweenService:Create(notch, Theme.Tweens.Fast, {
			Position = UDim2.new(0.5, 0, 0, NOTCH_REST_Y - 60),
		}):Play()
		task.delay(0.16, function()
			if not minimized then
				notch.Visible = false
			end
		end)
		root.Visible = true
		root.Position = UDim2.new(0.5, 0, 0, -240)
		root.Size = UDim2.fromOffset(320, 64)
		TweenService:Create(root, Theme.Tweens.Spring, {
			Position = UDim2.fromScale(0.5, 0.5),
			Size = UDim2.fromOffset(980, 640),
		}):Play()
	end
end

notch.MouseEnter:Connect(function()
	if minimized then
		TweenService:Create(notch, Theme.Tweens.Fast, {
			Position = UDim2.new(0.5, 0, 0, NOTCH_REST_Y + 5),
		}):Play()
	end
end)
notch.MouseLeave:Connect(function()
	if minimized then
		TweenService:Create(notch, Theme.Tweens.Fast, {
			Position = UDim2.new(0.5, 0, 0, NOTCH_REST_Y),
		}):Play()
	end
end)
notch.MouseButton1Click:Connect(function()
	setMinimized(false)
end)

TopBar.create(root, root, {
	onToggleSidebar = function()
		sidebarRef.toggle()
		local targetW = Player.data.settings.sidebarExpanded and Theme.Layout.SidebarExpanded or Theme.Layout.SidebarCollapsed
		TweenService:Create(contentArea, Theme.Tweens.Smooth, {
			Position = UDim2.fromOffset(targetW, 0),
			Size = UDim2.new(1, -targetW, 1, 0),
		}):Play()
	end,
	onLogoClick = function()
		showView("home")
	end,
	onSearch = function(q)
		showView("search")
		searchView.search(q)
	end,
	onClearSearch = function()
		showView("home")
	end,
	onMinimize = function()
		setMinimized(true)
	end,
	onClose = function()
		root.Visible = false
		Components.showToast(toastContainer, "Press RightShift to reopen")
	end,
})

local playerBarRef
playerBarRef = PlayerBar.create(root, {
	onMore = openContextMenu,
	onToggleNowPlaying = function()
		local nextOpen = not nowPlayingView.isOpen()
		nowPlayingView.setOpen(nextOpen)
		playerBarRef.setExpanded(nextOpen)
	end,
})

-- RightShift toggle
UserInputService.InputBegan:Connect(function(input, gp)
	if gp then
		return
	end
	if input.KeyCode == Config.TOGGLE_KEY then
		root.Visible = not root.Visible
	elseif input.UserInputType == Enum.UserInputType.MouseButton1 and contextMenu.Visible then
		contextMenu.Visible = false
	end
end)

screenGui.Destroying:Connect(function()
	Player.destroy()
end)
