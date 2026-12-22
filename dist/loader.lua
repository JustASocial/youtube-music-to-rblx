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

__YTM_MODULES["core/audio_monitor"] = function()
local SoundService = game:GetService("SoundService")
local Workspace = game:GetService("Workspace")
local Players = game:GetService("Players")

local Storage = require("core/storage")
local Player = require("core/player")

local AudioMonitor = {}

local DEFAULT_SFX_NAMES = {
	Climbing = true, Running = true, Jumping = true, Landing = true,
	FreeFalling = true, Swimming = true, GettingUp = true, Died = true,
	Splash = true, Footstep = true, Walk = true,
}

local originalVolumes = setmetatable({}, { __mode = "k" })
local userOverrides = setmetatable({}, { __mode = "k" })
local muteBackups = setmetatable({}, { __mode = "k" })
local trackedSounds = setmetatable({}, { __mode = "k" })
local soundConns = setmetatable({}, { __mode = "k" })
local applyingSet = setmetatable({}, { __mode = "k" })

local initialized = false
local workspaceScanned = false
local scanningWorkspace = false
local listeners = {}

local function emitChanged()
	for _, fn in ipairs(listeners) do
		pcall(fn)
	end
end

function AudioMonitor.onChange(fn)
	table.insert(listeners, fn)
	return function()
		for i, f in ipairs(listeners) do
			if f == fn then
				table.remove(listeners, i)
				break
			end
		end
	end
end

function AudioMonitor.isOurSound(s)
	if not s then return true end
	if Player.sound and s == Player.sound then return true end
	return s.Name == "YTM_Audio" or s.Name == "YTM_Sound"
end

function AudioMonitor.isPrimitiveSfx(s)
	if DEFAULT_SFX_NAMES[s.Name] then
		return true
	end
	local p = s.Parent
	if p and p.Name == "HumanoidRootPart" and p.Parent and p.Parent:FindFirstChildOfClass("Humanoid") then
		return true
	end
	return false
end

function AudioMonitor.getSettings()
	local settings = Player.data and Player.data.settings
	if not settings then
		return 1, true
	end
	if settings.gameMasterVol == nil then settings.gameMasterVol = 1 end
	if settings.muteCharacterSfx == nil then settings.muteCharacterSfx = true end
	return math.clamp(tonumber(settings.gameMasterVol) or 1, 0, 1), settings.muteCharacterSfx ~= false
end

local function computeTargetVolume(s)
	local masterScale, muteCharSfx = AudioMonitor.getSettings()
	if muteCharSfx and AudioMonitor.isPrimitiveSfx(s) then
		return 0
	end
	local base = userOverrides[s]
	if base == nil then
		base = originalVolumes[s]
	end
	if base == nil then
		base = s.Volume
	end
	return math.max(0, base * masterScale)
end

local function enforceVolume(s)
	if not s or not s.Parent or AudioMonitor.isOurSound(s) then return end
	if originalVolumes[s] == nil then
		originalVolumes[s] = s.Volume
	end
	local target = computeTargetVolume(s)
	if math.abs(s.Volume - target) > 0.002 then
		applyingSet[s] = true
		pcall(function()
			s.Volume = target
		end)
		applyingSet[s] = nil
	end
end

local function trackSound(s)
	if not s or not s:IsA("Sound") or AudioMonitor.isOurSound(s) then return end
	if trackedSounds[s] then
		enforceVolume(s)
		return
	end
	trackedSounds[s] = true
	if originalVolumes[s] == nil then
		originalVolumes[s] = s.Volume
	end

	-- Intercept game scripts that reset or tween Volume after creation / playback.
	local c1 = s:GetPropertyChangedSignal("Volume"):Connect(function()
		if applyingSet[s] then return end
		local current = s.Volume
		local target = computeTargetVolume(s)
		if math.abs(current - target) > 0.002 then
			-- Record the game's newly intended volume as baseline only if we aren't actively overriding it,
			-- then immediately re-apply masterScale / mute rules.
			if userOverrides[s] == nil then
				local masterScale = AudioMonitor.getSettings()
				if masterScale > 0.001 then
					originalVolumes[s] = current
				elseif current > 0.001 then
					originalVolumes[s] = current
				end
			end
			enforceVolume(s)
		end
	end)

	local c2 = s:GetPropertyChangedSignal("Playing"):Connect(function()
		enforceVolume(s)
	end)

	soundConns[s] = { c1, c2 }
	enforceVolume(s)
end

local function untrackSound(s)
	trackedSounds[s] = nil
	local conns = soundConns[s]
	if conns then
		for _, c in ipairs(conns) do
			pcall(function() c:Disconnect() end)
		end
		soundConns[s] = nil
	end
end

function AudioMonitor.applyAll()
	for s in pairs(trackedSounds) do
		if s and s.Parent then
			enforceVolume(s)
		else
			untrackSound(s)
		end
	end
end

function AudioMonitor.setMasterVolume(vol, save)
	local settings = Player.data and Player.data.settings
	if settings then
		settings.gameMasterVol = math.clamp(tonumber(vol) or 1, 0, 1)
		if save then
			Storage.saveData(Player.data)
		end
	end
	AudioMonitor.applyAll()
end

function AudioMonitor.setMuteCharacterSfx(mute, save)
	local settings = Player.data and Player.data.settings
	if settings then
		settings.muteCharacterSfx = mute == true
		if save ~= false then
			Storage.saveData(Player.data)
		end
	end
	AudioMonitor.applyAll()
end

function AudioMonitor.setSoundVolume(s, displayedVol)
	if not s or not s.Parent then return end
	local masterScale = AudioMonitor.getSettings()
	local raw = math.max(0, tonumber(displayedVol) or 0)
	userOverrides[s] = masterScale > 0.002 and (raw / masterScale) or raw
	applyingSet[s] = true
	pcall(function()
		s.Volume = raw
	end)
	applyingSet[s] = nil
end

function AudioMonitor.toggleSoundMute(s)
	if not s or not s.Parent then return end
	local masterScale = AudioMonitor.getSettings()
	if s.Volume > 0.001 then
		muteBackups[s] = s.Volume
		userOverrides[s] = 0
		applyingSet[s] = true
		pcall(function() s.Volume = 0 end)
		applyingSet[s] = nil
	else
		local restore = muteBackups[s] or originalVolumes[s] or 0.5
		muteBackups[s] = nil
		userOverrides[s] = masterScale > 0.002 and (restore / masterScale) or restore
		applyingSet[s] = true
		pcall(function() s.Volume = restore end)
		applyingSet[s] = nil
	end
end

function AudioMonitor.restoreDefaults()
	local settings = Player.data and Player.data.settings
	if settings then
		settings.gameMasterVol = 1
		Storage.saveData(Player.data)
	end
	for s in pairs(userOverrides) do userOverrides[s] = nil end
	for s in pairs(muteBackups) do muteBackups[s] = nil end
	AudioMonitor.applyAll()
	emitChanged()
end

function AudioMonitor.getOriginalVolume(s)
	return originalVolumes[s] or (s and s.Volume) or 1
end

-- Time-sliced background scanner: never blocks a frame (>1.5ms yields to next frame).
local function scanRootBudgeted(root)
	if not root then return end
	local queue = root:GetChildren()
	local idx = 1
	local sliceStart = os.clock()
	while idx <= #queue do
		local node = queue[idx]
		idx += 1
		if node then
			if node:IsA("Sound") then
				trackSound(node)
			end
			-- Only descend into containers that commonly hold sounds or children, in slices
			local children = node:GetChildren()
			for j = 1, #children do
				table.insert(queue, children[j])
			end
		end
		if (idx % 60 == 0) and (os.clock() - sliceStart > 0.0015) then
			task.wait()
			sliceStart = os.clock()
		end
	end
end

function AudioMonitor.ensureWorkspaceScan(onDone)
	if workspaceScanned or scanningWorkspace then
		if onDone then onDone() end
		return
	end
	scanningWorkspace = true
	task.spawn(function()
		scanRootBudgeted(Workspace)
		workspaceScanned = true
		scanningWorkspace = false
		emitChanged()
		if onDone then onDone() end
	end)
end

function AudioMonitor.getSnapshot(filterMode)
	local shown = {}
	local liveCount, hiddenSfx, totalCount = 0, 0, 0
	for s in pairs(trackedSounds) do
		if s and s.Parent and not AudioMonitor.isOurSound(s) then
			totalCount += 1
			local playing = s.IsPlaying or s.Playing
			local sfx = AudioMonitor.isPrimitiveSfx(s)
			if sfx then hiddenSfx += 1 end
			if playing and not sfx then liveCount += 1 end

			local include = false
			if filterMode == "playing" then
				include = not sfx and playing
			elseif filterMode == "game" then
				include = not sfx and (playing or s.TimeLength > 0 or userOverrides[s] ~= nil or s.SoundGroup ~= nil)
			else
				include = playing or s.TimeLength > 0 or userOverrides[s] ~= nil
			end
			if include then
				table.insert(shown, s)
			end
		end
	end

	table.sort(shown, function(a, b)
		local ap = (a.IsPlaying or a.Playing) and 1 or 0
		local bp = (b.IsPlaying or b.Playing) and 1 or 0
		if ap ~= bp then return ap > bp end
		if a.Volume ~= b.Volume then return a.Volume > b.Volume end
		return a.Name < b.Name
	end)

	return {
		items = shown,
		liveCount = liveCount,
		hiddenSfx = hiddenSfx,
		totalCount = totalCount,
		scanning = scanningWorkspace,
	}
end

function AudioMonitor.init()
	if initialized then return end
	initialized = true

	-- Fast initial pass on SoundService & LocalPlayer (< 5ms total).
	for _, root in ipairs({ SoundService, Players.LocalPlayer }) do
		if root then
			for _, d in ipairs(root:GetDescendants()) do
				if d.ClassName == "Sound" then
					trackSound(d)
				end
			end
			root.DescendantAdded:Connect(function(d)
				if d.ClassName == "Sound" then
					trackSound(d)
				end
			end)
			root.DescendantRemoving:Connect(function(d)
				if d.ClassName == "Sound" and trackedSounds[d] then
					untrackSound(d)
				end
			end)
		end
	end

	-- Watch Workspace without freezing: scan in tiny 1.5ms slices and watch DescendantAdded with O(1) ClassName check.
	Workspace.DescendantAdded:Connect(function(d)
		if d.ClassName == "Sound" then
			trackSound(d)
		end
	end)
	Workspace.DescendantRemoving:Connect(function(d)
		if d.ClassName == "Sound" and trackedSounds[d] then
			untrackSound(d)
		end
	end)

	task.delay(0.5, function()
		AudioMonitor.ensureWorkspaceScan()
	end)
end

return AudioMonitor

end

__YTM_MODULES["core/config"] = function()
local Config = {}

Config.APP_NAME = "YouTubeMusicRBLX"
Config.VERSION = "1.0.0"

-- Replaced automatically by scripts/build-loader.mjs after worker deploy
Config.WORKER_URL = "https://youtube-music-to-rblx.jpjgho.workers.dev"
Config.CLIENT_KEY = "ytm-rblx-v8-9f3a7c2e1d4b8056"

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
Config.VIDEOS_DIR = Config.ROOT_DIR .. "/Videos"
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

	local hdrs = {}
	if type(options.Headers) == "table" then
		for k, v in pairs(options.Headers) do
			hdrs[k] = v
		end
	end
	local Config = require("core/config")
	if type(options.Url) == "string" and Config.WORKER_URL ~= "" and options.Url:sub(1, #Config.WORKER_URL) == Config.WORKER_URL then
		hdrs["X-Client-Key"] = Config.CLIENT_KEY
	end

	local ok, res = pcall(reqFn, {
		Url = options.Url,
		Method = options.Method or "GET",
		Headers = hdrs,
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

function Http.postJson(url, payload)
	local ok, encoded = pcall(Http.jsonEncode, payload)
	if not ok or not encoded then
		return nil, "JSON encode failed"
	end
	local res, err = Http.requestAsync({
		Url = url,
		Method = "POST",
		Headers = {
			["Accept"] = "application/json",
			["Content-Type"] = "application/json",
		},
		Body = encoded,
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

__YTM_MODULES["core/janitor"] = function()
local Janitor = {}
Janitor.__index = Janitor

function Janitor.new()
	return setmetatable({ items = {}, closed = false }, Janitor)
end

function Janitor:add(item)
	if not item then return item end
	if self.closed then
		Janitor.cleanItem(item)
	else
		table.insert(self.items, item)
	end
	return item
end

function Janitor.cleanItem(item)
	if typeof(item) == "RBXScriptConnection" then
		pcall(function() item:Disconnect() end)
	elseif typeof(item) == "Instance" then
		pcall(function() item:Destroy() end)
	elseif type(item) == "function" then
		pcall(item)
	elseif type(item) == "table" then
		if type(item.Cancel) == "function" then pcall(function() item:Cancel() end)
		elseif type(item.Disconnect) == "function" then pcall(function() item:Disconnect() end)
		elseif type(item.Destroy) == "function" then pcall(function() item:Destroy() end) end
	end
end

function Janitor:cleanup()
	if self.closed then return end
	self.closed = true
	for i = #self.items, 1, -1 do Janitor.cleanItem(self.items[i]) end
	table.clear(self.items)
end

return Janitor

end

__YTM_MODULES["core/player"] = function()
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

end

__YTM_MODULES["core/scheduler"] = function()
local RunService = game:GetService("RunService")

local Scheduler = { jobs = {}, connection = nil }

local function stopIfIdle()
	if next(Scheduler.jobs) == nil and Scheduler.connection then
		Scheduler.connection:Disconnect()
		Scheduler.connection = nil
	end
end

local function start()
	if Scheduler.connection then return end
	Scheduler.connection = RunService.Heartbeat:Connect(function(dt)
		local remove = {}
		for key, job in pairs(Scheduler.jobs) do
			job.elapsed += dt
			if job.elapsed >= job.interval then
				local step = job.elapsed
				job.elapsed = 0
				local ok, keep = pcall(job.callback, step)
				if not ok or keep == false then table.insert(remove, key) end
			end
		end
		for _, key in ipairs(remove) do Scheduler.jobs[key] = nil end
		stopIfIdle()
	end)
end

function Scheduler.add(key, callback, interval)
	Scheduler.jobs[key] = { callback = callback, interval = math.max(1 / 144, interval or 1 / 20), elapsed = 0 }
	start()
	return function() Scheduler.remove(key) end
end

function Scheduler.remove(key)
	Scheduler.jobs[key] = nil
	stopIfIdle()
end

function Scheduler.clear()
	Scheduler.jobs = {}
	stopIfIdle()
end

return Scheduler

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
		Config.VIDEOS_DIR,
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

function Storage.deleteFile(path)
	if type(delfile) ~= "function" or not Storage.fileExists(path) then
		return false
	end
	local ok = pcall(delfile, path)
	return ok
end

function Storage.listFiles(dir)
	if type(listfiles) ~= "function" then
		return {}
	end
	local ok, list = pcall(listfiles, dir)
	if ok and type(list) == "table" then
		return list
	end
	return {}
end

function Storage.fileSize(path)
	local env = (type(getgenv) == "function" and getgenv()) or _G
	for _, name in ipairs({ "filesize", "getfilesize", "getFileSize" }) do
		local fn = env[name] or _G[name]
		if type(fn) == "function" then
			local ok, size = pcall(fn, path)
			if ok and tonumber(size) then return math.max(0, tonumber(size)) end
		end
	end
	local data = Storage.readFile(path)
	return data and #data or 0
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
	searchHistory = {},
	downloadsMeta = {},
	telemetry = {
		plays = {},
		artists = {},
		skips = {},
		completions = {},
	},
	settings = {
		volume = 0.75,
		muted = false,
		repeatMode = "off", -- "off" | "all" | "one"
		shuffle = false,
		sidebarExpanded = true,
		cacheLimitMB = 10240, -- 10 GB default (-1 = Unlimited)
		fpsMode = false,
		fpsUnlockKey = "KeypadNine", -- Num9
		notchPosition = "Top", -- "Top" | "Bottom" | "Left" | "Right"
		autoLoadHome = false,
	},
	uiSettings = {
		themePreset = "YouTube Music Dark", -- "YouTube Music Dark" | "AMOLED Pure Black" | "Midnight Slate" | "Crimson Velvet" | "Custom"
		accentHex = "#FF0000",
		adaptiveGradient = true,
		adaptiveIntensity = 0.55,
		windowRadius = 12,
		cardRadius = 8,
		bgTransparency = 0,
		strokeTransparency = 0.86,
		uiScale = 1.0,
		fontFamily = "Michroma", -- Any Enum.Font name (52 Roblox fonts)
		density = "Normal", -- "Compact" | "Normal" | "Comfortable"
		animSpeed = "Normal", -- "Fast" | "Normal" | "Slow" | "Instant"
		shimmerEnabled = true,
		equalizerEnabled = true,
		hoverZoomEnabled = true,
		notchMode = "HoverExpand", -- "HoverExpand" | "AlwaysCompact" | "AlwaysExpanded" | "Hidden"
		toggleKey = "RightShift",
	},
}

local function deepCopy(t)
	local out = {}
	for k, v in pairs(t) do
		out[k] = type(v) == "table" and deepCopy(v) or v
	end
	return out
end

local function mergeMissing(target, defaults)
	for k, v in pairs(defaults) do
		if target[k] == nil then
			target[k] = type(v) == "table" and deepCopy(v) or v
		elseif type(v) == "table" and type(target[k]) == "table" then
			mergeMissing(target[k], v)
		end
	end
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
	mergeMissing(decoded, DEFAULT_DATA)
	if not decoded._opaqueV2 then
		decoded._opaqueV2 = true
		if type(decoded.uiSettings) == "table" and math.abs((tonumber(decoded.uiSettings.bgTransparency) or 0) - 0.04) < 0.005 then
			decoded.uiSettings.bgTransparency = 0
		end
	end
	return decoded
end

function Storage.getDefaultUISettings()
	return deepCopy(DEFAULT_DATA.uiSettings)
end

local saveRevision = 0
local savePendingData = nil

function Storage.saveData(data)
	savePendingData = data
	saveRevision += 1
	local rev = saveRevision
	task.delay(0.5, function()
		if rev ~= saveRevision or not savePendingData then
			return
		end
		local payload = savePendingData
		savePendingData = nil
		local ok, encoded = pcall(Http.jsonEncode, payload)
		if ok and encoded then
			Storage.writeFile(Config.DATA_FILE, encoded)
		end
	end)
end

return Storage

end

__YTM_MODULES["ui/components"] = function()
local TweenService = game:GetService("TweenService")
local Theme = require("ui/theme")
local Icons = require("ui/icons")
local Scheduler = require("core/scheduler")
local Player = require("core/player")

local Components = {}
local SHIMMER_INFO = TweenInfo.new(1.5, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1)
local shimmerSyncers = setmetatable({}, { __mode = "k" })
local shimmerThemeGeneration = -1

-- Weak-keyed tween table cancels superseded animations before starting new ones.
local activeTweens = setmetatable({}, { __mode = "k" })

local INSTANT_TWEEN = {
	Completed = {
		Connect = function(_, fn)
			if fn then
				task.defer(fn)
			end
			return { Disconnect = function() end }
		end,
	},
	Cancel = function() end,
	Play = function() end,
}

function Components.tween(inst, info, props)
	if not inst or not props then
		return INSTANT_TWEEN
	end
	if not inst.Parent then
		for k, v in pairs(props) do
			pcall(function() inst[k] = v end)
		end
		return INSTANT_TWEEN
	end
	local hasChange = false
	for k, v in pairs(props) do
		if inst[k] ~= v then
			hasChange = true
			break
		end
	end
	if not hasChange then
		return INSTANT_TWEEN
	end
	local old = activeTweens[inst]
	if old then
		pcall(function() old:Cancel() end)
		activeTweens[inst] = nil
	end
	local tw = TweenService:Create(inst, info or Theme.Tweens.Fast, props)
	activeTweens[inst] = tw
	tw.Completed:Connect(function()
		if activeTweens[inst] == tw then
			activeTweens[inst] = nil
		end
	end)
	tw:Play()
	return tw
end

function Components.attachHoverLift()
end

function Components.attachPress()
end

function Components.staggerIn()
end

function Components.enableHorizontalWheel(scrollFrame)
	if not scrollFrame or not scrollFrame:IsA("ScrollingFrame") then
		return
	end
	scrollFrame.MouseWheelForward:Connect(function()
		local target = math.max(0, scrollFrame.CanvasPosition.X - 180)
		Components.tween(scrollFrame, Theme.Tweens.Fast, {
			CanvasPosition = Vector2.new(target, scrollFrame.CanvasPosition.Y),
		})
	end)
	scrollFrame.MouseWheelBackward:Connect(function()
		local maxX = math.max(0, scrollFrame.AbsoluteCanvasSize.X - scrollFrame.AbsoluteWindowSize.X)
		local target = math.min(maxX, scrollFrame.CanvasPosition.X + 180)
		Components.tween(scrollFrame, Theme.Tweens.Fast, {
			CanvasPosition = Vector2.new(target, scrollFrame.CanvasPosition.Y),
		})
	end)
end

function Components.corner(parent, radius)
	local c = Instance.new("UICorner")
	local value = radius or Theme.Radii.Card
	c.CornerRadius = value
	c.Parent = parent
	local key = Theme.radiusKey(value)
	if key then Theme.bind(c, "CornerRadius", function() return Theme.Radii[key] end) end
	return c
end

function Components.stroke(parent, color, transparency, thickness)
	local s = Instance.new("UIStroke")
	s.Color = color or Theme.Colors.Divider
	s.Transparency = transparency or 0.88
	s.Thickness = thickness or 1
	s.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	s.Parent = parent
	local key = Theme.colorKey(s.Color, "Color")
	if key then Theme.bind(s, "Color", function() return Theme.Colors[key] end) end
	Theme.bind(s, "Transparency", function()
		local configured = Theme.Settings and tonumber(Theme.Settings.strokeTransparency)
		return configured and math.clamp(configured, 0, 1) or transparency or 0.88
	end)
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
	local key = Theme.colorKey(l.TextColor3, "TextColor3")
	if key then Theme.bind(l, "TextColor3", function() return Theme.Colors[key] end) end
	return l
end

function Components.iconButton(parent, iconName, sizePx, iconSizePx, onClick, iconColor)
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
	Icons.apply(img, iconName, iconColor or Theme.Colors.TextPrimary)
	local colorKey = Theme.colorKey(iconColor or Theme.Colors.TextPrimary, "TextColor3")
	if colorKey then Theme.bind(img, "ImageColor3", function() return Theme.Colors[colorKey] end) end

	btn.MouseEnter:Connect(function()
		Components.tween(btn, Theme.Tweens.Fast, { BackgroundTransparency = 0.88 })
	end)
	btn.MouseLeave:Connect(function()
		Components.tween(btn, Theme.Tweens.Fast, { BackgroundTransparency = 1 })
	end)
	Components.attachPress(btn, 0.9)
	if onClick then
		btn.MouseButton1Click:Connect(onClick)
	end
	return btn, img
end

function Components.pillChip(parent, text, selected, onClick)
	local btn = Instance.new("TextButton")
	btn.AutomaticSize = Enum.AutomaticSize.X
	btn.Size = UDim2.fromOffset(0, Theme.Layout.ChipHeight)
	btn.BackgroundColor3 = selected and Theme.Colors.PillActiveBg or Theme.Colors.BgElevated
	btn.BackgroundTransparency = 0
	btn.Text = ""
	btn.AutoButtonColor = false
	btn:SetAttribute("ChipSelected", selected == true)
	btn.Parent = parent
	Components.corner(btn, Theme.Radii.Chip)
	Components.padding(btn, 0, 14, 0, 14)

	local lbl = Components.label(
		btn,
		text,
		14,
		"Medium",
		selected and Theme.Colors.PillActiveText or Theme.Colors.TextPrimary
	)
	lbl.AutomaticSize = Enum.AutomaticSize.X
	lbl.Size = UDim2.new(0, 0, 1, 0)
	lbl.TextXAlignment = Enum.TextXAlignment.Center

	Theme.bind(btn, "BackgroundColor3", function()
		return btn:GetAttribute("ChipSelected") and Theme.Colors.PillActiveBg or Theme.Colors.BgElevated
	end)
	Theme.bind(lbl, "TextColor3", function()
		return btn:GetAttribute("ChipSelected") and Theme.Colors.PillActiveText or Theme.Colors.TextPrimary
	end)

	btn.MouseEnter:Connect(function()
		if not btn:GetAttribute("ChipSelected") then
			Components.tween(btn, Theme.Tweens.Fast, { BackgroundColor3 = Theme.Colors.SurfaceActive })
		end
	end)
	btn.MouseLeave:Connect(function()
		if not btn:GetAttribute("ChipSelected") then
			Components.tween(btn, Theme.Tweens.Fast, { BackgroundColor3 = Theme.Colors.BgElevated })
		end
	end)
	if onClick then
		btn.MouseButton1Click:Connect(onClick)
	end
	return btn, lbl, nil
end

function Components.setChipSelected(button, selected)
	if not button then return end
	selected = selected == true
	button:SetAttribute("ChipSelected", selected)
	button.BackgroundColor3 = selected and Theme.Colors.PillActiveBg or Theme.Colors.BgElevated
	button.BackgroundTransparency = 0
	local label = button:FindFirstChildOfClass("TextLabel")
	if label then label.TextColor3 = selected and Theme.Colors.PillActiveText or Theme.Colors.TextPrimary end
	local stroke = button:FindFirstChildOfClass("UIStroke")
	if stroke then stroke.Transparency = selected and 1 or 0.85 end
end

-- Shared throttled equalizer loop (~22 FPS) so rows have zero idle CPU cost.
local eqEntries = {}
local eqOff = nil
local themeGeneration = -1

local function ensureEqLoop()
	if eqOff then
		return
	end
	eqOff = Scheduler.add("equalizer-bars", function(dt)
		local active = false
		local t = os.clock()
		local enabled = Theme.Settings.equalizerEnabled ~= false
		for i = #eqEntries, 1, -1 do
			local item = eqEntries[i]
			if not item.holder.Parent then
				table.remove(eqEntries, i)
			elseif item.holder.Visible and enabled then
				active = true
					for b = 1, 3 do
						local phase = t * (6 + b * 2.3) + item.seed + b * 1.4
						local h = 0.25 + 0.72 * (0.5 + 0.5 * math.sin(phase))
						item.bars[b].Size = UDim2.new(0, 3, h, 0)
					end
			end
		end
		if not active then eqOff = nil; return false end
		return true
	end, 1 / 18)
end

function Components.equalizer(parent, sizePx, color)
	if themeGeneration ~= Player._generation then
		themeGeneration = Player._generation
		eqOff = nil
		Player.on("theme", function()
			if Theme.Settings.equalizerEnabled ~= false and #eqEntries > 0 then ensureEqLoop() end
		end)
	end
	sizePx = sizePx or 18
	local holder = Instance.new("Frame")
	holder.Name = "Equalizer"
	holder.Size = UDim2.fromOffset(sizePx, sizePx)
	holder.BackgroundTransparency = 1
	holder.Visible = false
	holder.Parent = parent

	local bars = {}
	for b = 1, 3 do
		local bar = Instance.new("Frame")
		bar.AnchorPoint = Vector2.new(0, 1)
		bar.Position = UDim2.new(0, (b - 1) * 5 + 2, 1, -2)
		bar.Size = UDim2.new(0, 3, 0.5, 0)
		bar.BackgroundColor3 = color or Theme.Colors.TextPrimary
		bar.BorderSizePixel = 0
		bar.Parent = holder
		Components.corner(bar, Theme.Radii.Pill)
		bars[b] = bar
	end

	table.insert(eqEntries, {
		holder = holder,
		bars = bars,
		seed = math.random() * 6,
	})
	ensureEqLoop()
	holder:GetPropertyChangedSignal("Visible"):Connect(function()
		if holder.Visible and Theme.Settings.equalizerEnabled ~= false then ensureEqLoop() end
	end)
	return holder
end

function Components.skeletonCard(parent, sizePx)
	sizePx = sizePx or Theme.Layout.CardThumbSize
	local holder = Instance.new("Frame")
	holder.Size = UDim2.fromOffset(sizePx, sizePx + 50)
	holder.BackgroundTransparency = 1
	holder.Parent = parent

	local box = Instance.new("Frame")
	box.Size = UDim2.fromOffset(sizePx, sizePx)
	box.BackgroundColor3 = Theme.Colors.BgSkeleton
	box.BorderSizePixel = 0
	box.Parent = holder
	Components.corner(box, Theme.Radii.Card)

	local line1 = Instance.new("Frame")
	line1.Position = UDim2.fromOffset(0, sizePx + 10)
	line1.Size = UDim2.new(0.84, 0, 0, 12)
	line1.BackgroundColor3 = Theme.Colors.BgSkeleton
	line1.BorderSizePixel = 0
	line1.Parent = holder
	Components.corner(line1, Theme.Radii.MiniThumb)

	local line2 = Instance.new("Frame")
	line2.Position = UDim2.fromOffset(0, sizePx + 28)
	line2.Size = UDim2.new(0.56, 0, 0, 10)
	line2.BackgroundColor3 = Theme.Colors.BgSkeleton
	line2.BorderSizePixel = 0
	line2.Parent = holder
	Components.corner(line2, Theme.Radii.MiniThumb)

	if Theme.Settings.shimmerEnabled ~= false then
		local grad = Instance.new("UIGradient")
		grad.Color = ColorSequence.new({
			ColorSequenceKeypoint.new(0, Theme.Colors.BgSkeleton),
			ColorSequenceKeypoint.new(0.5, Color3.fromRGB(38, 38, 38)),
			ColorSequenceKeypoint.new(1, Theme.Colors.BgSkeleton),
		})
		grad.Offset = Vector2.new(-1, 0)
		grad.Parent = box

		local shimmer = TweenService:Create(grad, SHIMMER_INFO, { Offset = Vector2.new(1, 0) })
		local shimmerConnections = {}
		local function syncShimmer()
			local visible = Theme.Settings.shimmerEnabled ~= false
			local current = holder
			while visible and current do
				if current:IsA("GuiObject") and not current.Visible then visible = false end
				if current:IsA("ScreenGui") and not current.Enabled then visible = false end
				current = current.Parent
			end
			if visible then shimmer:Play() else shimmer:Pause() end
		end
		if shimmerThemeGeneration ~= Player._generation then
			shimmerThemeGeneration = Player._generation
			Player.on("theme", function()
				for instance, sync in pairs(shimmerSyncers) do
					if instance.Parent then sync() else shimmerSyncers[instance] = nil end
				end
			end)
		end
		shimmerSyncers[holder] = syncShimmer
		local current = holder
		while current do
			if current:IsA("GuiObject") then
				table.insert(shimmerConnections, current:GetPropertyChangedSignal("Visible"):Connect(syncShimmer))
			elseif current:IsA("ScreenGui") then
				table.insert(shimmerConnections, current:GetPropertyChangedSignal("Enabled"):Connect(syncShimmer))
			end
			current = current.Parent
		end
		holder.AncestryChanged:Connect(function(_, parentNow)
			if not parentNow then
				shimmerSyncers[holder] = nil
				shimmer:Cancel()
				for _, connection in ipairs(shimmerConnections) do connection:Disconnect() end
				table.clear(shimmerConnections)
			end
		end)
		syncShimmer()
	end

	return holder
end

function Components.card(parent, track, sizePx, onPlay, onMore, opts)
	opts = opts or {}
	sizePx = sizePx or Theme.Layout.CardThumbSize
	local cardW = opts.aspect16x9 and math.floor(sizePx * 1.44) or sizePx
	local cardH = opts.aspect16x9 and math.floor(cardW * 9 / 16) or sizePx

	local holder = Instance.new("Frame")
	holder.Size = UDim2.fromOffset(cardW, cardH + 54)
	holder.BackgroundTransparency = 1
	holder.Parent = parent

	local coverClip = Instance.new("TextButton")
	coverClip.Name = "CoverAction"
	coverClip.Size = UDim2.fromOffset(cardW, cardH)
	coverClip.BackgroundColor3 = Theme.Colors.BgCard
	coverClip.ClipsDescendants = true
	coverClip.BorderSizePixel = 0
	coverClip.Text = ""
	coverClip.AutoButtonColor = false
	coverClip.Parent = holder
	Components.corner(coverClip, Theme.Radii.Card)

	local thumb = Instance.new("ImageLabel")
	thumb.AnchorPoint = Vector2.new(0.5, 0.5)
	thumb.Position = UDim2.fromScale(0.5, 0.5)
	thumb.Size = UDim2.fromScale(1, 1)
	thumb.BackgroundTransparency = 1
	thumb.ScaleType = Enum.ScaleType.Crop
	thumb.Parent = coverClip

	local notePh = Instance.new("ImageLabel")
	notePh.AnchorPoint = Vector2.new(0.5, 0.5)
	notePh.Position = UDim2.fromScale(0.5, 0.5)
	notePh.Size = UDim2.fromOffset(36, 36)
	notePh.BackgroundTransparency = 1
	notePh.ImageTransparency = 0.65
	notePh.Parent = coverClip
	Icons.apply(notePh, "music_note", Theme.Colors.TextMuted)

	local dim = Instance.new("Frame")
	dim.Size = UDim2.fromScale(1, 1)
	dim.BackgroundColor3 = Color3.new(0, 0, 0)
	dim.BackgroundTransparency = 1
	dim.BorderSizePixel = 0
	dim.ZIndex = 2
	dim.Parent = coverClip

	-- Signature YouTube Music circular play badge
	local playCircle = Instance.new("Frame")
	playCircle.AnchorPoint = Vector2.new(0.5, 0.5)
	playCircle.Position = UDim2.fromScale(0.5, 0.5)
	playCircle.Size = UDim2.fromOffset(44, 44)
	playCircle.BackgroundColor3 = Color3.fromRGB(0, 0, 0)
	playCircle.BackgroundTransparency = 1
	playCircle.ZIndex = 4
	playCircle.Parent = coverClip
	Components.corner(playCircle, Theme.Radii.Pill)

	local playCircleScale = Instance.new("UIScale")
	playCircleScale.Scale = 0.72
	playCircleScale.Parent = playCircle

	local holderScale = Instance.new("UIScale")
	holderScale.Scale = 1
	holderScale.Parent = holder

	local playIcon = Instance.new("ImageLabel")
	playIcon.AnchorPoint = Vector2.new(0.5, 0.5)
	playIcon.Position = UDim2.fromScale(0.52, 0.5)
	playIcon.Size = UDim2.fromOffset(24, 24)
	playIcon.BackgroundTransparency = 1
	playIcon.ImageTransparency = 1
	playIcon.ZIndex = 5
	playIcon.Parent = playCircle
	Icons.apply(playIcon, "play", Color3.new(1, 1, 1))
	playIcon.ImageTransparency = 1

	local moreBtn, moreIcon
	if onMore then
		moreBtn, moreIcon = Components.iconButton(coverClip, "more_vert", 28, 16, function()
			onMore(track, moreBtn)
		end)
		moreBtn.AnchorPoint = Vector2.new(1, 0)
		moreBtn.Position = UDim2.new(1, -6, 0, 6)
		moreBtn.ZIndex = 6
		moreBtn.Visible = false
	end

	local titleHit = Instance.new("TextButton")
	titleHit.Name = "TitleAction"
	titleHit.Position = UDim2.fromOffset(0, cardH + 6)
	titleHit.Size = UDim2.new(1, 0, 0, 22)
	titleHit.BackgroundTransparency = 1
	titleHit.Text = ""
	titleHit.AutoButtonColor = false
	titleHit.Parent = holder

	local title = Components.label(titleHit, track.title or "Unknown", 14, "Medium", Theme.Colors.TextPrimary)
	title.Size = UDim2.fromScale(1, 1)

	local subText = track.artist or ""
	if track.duration then
		subText = subText .. " • " .. track.duration
	end
	local sub = Components.label(holder, subText, 13, "Regular", Theme.Colors.TextSecondary)
	sub.Position = UDim2.fromOffset(0, cardH + 28)
	sub.Size = UDim2.new(1, 0, 0, 18)

	holder.MouseEnter:Connect(function()
		Components.tween(dim, Theme.Tweens.Fast, { BackgroundTransparency = 0.45 })
		Components.tween(playCircle, Theme.Tweens.Fast, { BackgroundTransparency = 0.25 })
		Components.tween(playCircleScale, TweenInfo.new(0.25, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = 1 })
		Components.tween(holderScale, TweenInfo.new(0.22, Enum.EasingStyle.Quint, Enum.EasingDirection.Out), { Scale = 1.025 })
		Components.tween(playIcon, Theme.Tweens.Fast, { ImageTransparency = 0 })
		if Theme.Settings.hoverZoomEnabled ~= false then
			Components.tween(thumb, Theme.Tweens.Fast, { Size = UDim2.fromScale(1.07, 1.07) })
		end
		if moreBtn then
			moreBtn.Visible = true
		end
	end)
	holder.MouseLeave:Connect(function()
		Components.tween(dim, Theme.Tweens.Fast, { BackgroundTransparency = 1 })
		Components.tween(playCircle, Theme.Tweens.Fast, { BackgroundTransparency = 1 })
		Components.tween(playCircleScale, Theme.Tweens.Fast, { Scale = 0.72 })
		Components.tween(holderScale, Theme.Tweens.Fast, { Scale = 1 })
		Components.tween(playIcon, Theme.Tweens.Fast, { ImageTransparency = 1 })
		Components.tween(thumb, Theme.Tweens.Fast, { Size = UDim2.fromScale(1, 1) })
		if moreBtn then
			moreBtn.Visible = false
		end
	end)
	coverClip.MouseButton1Click:Connect(function()
		if onPlay then
			onPlay(track)
		end
	end)
	coverClip.MouseButton2Click:Connect(function()
		if onMore then
			onMore(track, holder)
		end
	end)
	titleHit.MouseButton1Click:Connect(function()
		if opts.onTitleClick then
			opts.onTitleClick(track, titleHit)
		elseif onPlay then
			onPlay(track)
		end
	end)

	return {
		frame = holder,
		thumb = thumb,
		notePlaceholder = notePh,
	}
end

local trackRowEntries = {}
local trackRowGen = -1

local function syncAllTrackRows(cur)
	local curId = cur and cur.id or nil
	for i = #trackRowEntries, 1, -1 do
		local entry = trackRowEntries[i]
		if not entry.row.Parent then
			table.remove(trackRowEntries, i)
		else
			local shouldActive = (curId ~= nil and entry.id == curId)
			if entry.active ~= shouldActive then
				entry.active = shouldActive
				entry.setActive(shouldActive)
			end
		end
	end
end

function Components.trackRow(parent, track, index, isCurrent, onPlay, onMore, opts)
	if trackRowGen ~= Player._generation then
		trackRowGen = Player._generation
		table.clear(trackRowEntries)
		Player.on("track", syncAllTrackRows)
	end
	opts = opts or {}
	local rowH = opts.height or Theme.Layout.RowHeight

	local row = Instance.new("TextButton")
	row.Size = UDim2.new(1, 0, 0, rowH)
	row.BackgroundColor3 = Theme.Colors.SurfaceHover
	row.BackgroundTransparency = isCurrent and 0.91 or 1
	row.Text = ""
	row.AutoButtonColor = false
	row.Parent = parent
	Components.corner(row, Theme.Radii.Card)

	local leftPad = 10
	if opts.showIndex then
		local idxLbl = Components.label(row, tostring(index or ""), 13, "Medium", Theme.Colors.TextMuted)
		idxLbl.AnchorPoint = Vector2.new(0, 0.5)
		idxLbl.Position = UDim2.new(0, 8, 0.5, 0)
		idxLbl.Size = UDim2.fromOffset(26, 20)
		idxLbl.TextXAlignment = Enum.TextXAlignment.Center
		leftPad = 44
	end

	local thumbBox = Instance.new("Frame")
	thumbBox.AnchorPoint = Vector2.new(0, 0.5)
	thumbBox.Position = UDim2.new(0, leftPad, 0.5, 0)
	thumbBox.Size = UDim2.fromOffset(42, 42)
	thumbBox.BackgroundColor3 = Theme.Colors.BgCard
	thumbBox.BorderSizePixel = 0
	thumbBox.Parent = row
	Components.corner(thumbBox, Theme.Radii.MiniThumb)

	local thumb = Instance.new("ImageLabel")
	thumb.Size = UDim2.fromScale(1, 1)
	thumb.BackgroundTransparency = 1
	thumb.ScaleType = Enum.ScaleType.Crop
	thumb.Parent = thumbBox
	Components.corner(thumb, Theme.Radii.MiniThumb)

	local ov = Instance.new("Frame")
	ov.Size = UDim2.fromScale(1, 1)
	ov.BackgroundColor3 = Color3.new(0, 0, 0)
	ov.BackgroundTransparency = isCurrent and 0.45 or 1
	ov.BorderSizePixel = 0
	ov.Parent = thumbBox
	Components.corner(ov, Theme.Radii.MiniThumb)

	local playOverlay = Instance.new("ImageLabel")
	playOverlay.AnchorPoint = Vector2.new(0.5, 0.5)
	playOverlay.Position = UDim2.fromScale(0.5, 0.5)
	playOverlay.Size = UDim2.fromOffset(20, 20)
	playOverlay.BackgroundTransparency = 1
	playOverlay.ImageTransparency = 1
	playOverlay.Parent = ov
	Icons.apply(playOverlay, "play", Color3.new(1, 1, 1))
	playOverlay.ImageTransparency = 1

	local eq = Components.equalizer(ov, 18, Theme.Colors.TextPrimary)
	eq.AnchorPoint = Vector2.new(0.5, 0.5)
	eq.Position = UDim2.fromScale(0.5, 0.5)
	eq.Visible = isCurrent == true

	local textLeft = leftPad + 54
	local rightReserve = (opts.inlineActions and 146 or 84)
	local title = Components.label(
		row,
		track.title or "Unknown",
		14,
		"Medium",
		isCurrent and Theme.Colors.AccentRed or Theme.Colors.TextPrimary
	)
	title.Position = UDim2.fromOffset(textLeft, math.floor(rowH * 0.16))
	title.Size = UDim2.new(1, -(textLeft + rightReserve), 0, 20)

	local subText = track.artist or "YouTube Music"
	if opts.extraSub then
		subText = subText .. " • " .. opts.extraSub
	end
	local sub = Components.label(row, subText, 12, "Regular", Theme.Colors.TextSecondary)
	sub.Position = UDim2.fromOffset(textLeft, math.floor(rowH * 0.52))
	sub.Size = UDim2.new(1, -(textLeft + rightReserve), 0, 18)

	local rightGroup = Instance.new("Frame")
	rightGroup.AnchorPoint = Vector2.new(1, 0.5)
	rightGroup.Position = UDim2.new(1, -8, 0.5, 0)
	rightGroup.Size = UDim2.fromOffset(rightReserve - 10, 34)
	rightGroup.BackgroundTransparency = 1
	rightGroup.Parent = row
	Components.listLayout(
		rightGroup,
		Enum.FillDirection.Horizontal,
		2,
		Enum.HorizontalAlignment.Right,
		Enum.VerticalAlignment.Center
	)

	local actionNodes = {}
	if opts.onRemove then
		local rBtn = Components.iconButton(rightGroup, "delete", 28, 16, function()
			opts.onRemove(track, index)
		end, Theme.Colors.TextSecondary)
		rBtn.Visible = false
		table.insert(actionNodes, rBtn)
	end
	if opts.onLike then
		local lBtn = Components.iconButton(rightGroup, "thumb_up", 28, 16, function()
			opts.onLike(track)
		end, Theme.Colors.TextSecondary)
		lBtn.Visible = false
		table.insert(actionNodes, lBtn)
	end

	local dur = Components.label(rightGroup, track.duration or "", 12, "Regular", Theme.Colors.TextMuted)
	dur.Size = UDim2.fromOffset(42, 20)
	dur.TextXAlignment = Enum.TextXAlignment.Right

	if onMore then
		local mBtn = Components.iconButton(rightGroup, "more_vert", 28, 16, function()
			onMore(track, mBtn)
		end)
		mBtn.Visible = false
		table.insert(actionNodes, mBtn)
	end

	row.MouseEnter:Connect(function()
		Components.tween(row, Theme.Tweens.Fast, { BackgroundTransparency = 0.9 })
		if not isCurrent then
			Components.tween(ov, Theme.Tweens.Fast, { BackgroundTransparency = 0.45 })
			Components.tween(playOverlay, Theme.Tweens.Fast, { ImageTransparency = 0 })
		end
		for _, n in ipairs(actionNodes) do
			n.Visible = true
		end
	end)
	row.MouseLeave:Connect(function()
		Components.tween(row, Theme.Tweens.Fast, { BackgroundTransparency = isCurrent and 0.91 or 1 })
		if not isCurrent then
			Components.tween(ov, Theme.Tweens.Fast, { BackgroundTransparency = 1 })
			Components.tween(playOverlay, Theme.Tweens.Fast, { ImageTransparency = 1 })
		end
		for _, n in ipairs(actionNodes) do
			n.Visible = false
		end
	end)
	row.MouseButton1Click:Connect(function()
		if onPlay then
			onPlay(track)
		end
	end)
	row.MouseButton2Click:Connect(function()
		if onMore then
			onMore(track, row)
		end
	end)

	local statusPill = Components.label(row, "", 11, "Medium", Theme.Colors.AccentRed)
	statusPill.AnchorPoint = Vector2.new(1, 0.5)
	statusPill.Position = UDim2.new(1, -(rightReserve + 6), 0.5, 0)
	statusPill.Size = UDim2.fromOffset(100, 18)
	statusPill.TextXAlignment = Enum.TextXAlignment.Right
	statusPill.Visible = false

	local dlBarBg = Instance.new("Frame")
	dlBarBg.AnchorPoint = Vector2.new(0, 1)
	dlBarBg.Position = UDim2.fromScale(0, 1)
	dlBarBg.Size = UDim2.new(1, 0, 0, 2)
	dlBarBg.BackgroundTransparency = 1
	dlBarBg.Visible = false
	dlBarBg.Parent = row

	local dlBarFill = Instance.new("Frame")
	dlBarFill.Size = UDim2.fromScale(0, 1)
	dlBarFill.BackgroundColor3 = Theme.Colors.AccentRed
	dlBarFill.BorderSizePixel = 0
	dlBarFill.Parent = dlBarBg

	-- Circular Spinner created lazily ONLY when a row actually starts loading/downloading.
	local spinner, spGrad, spinConn
	local function ensureSpinner()
		if spinner then return end
		spinner = Instance.new("Frame")
		spinner.AnchorPoint = Vector2.new(0.5, 0.5)
		spinner.Position = UDim2.fromScale(0.5, 0.5)
		spinner.Size = UDim2.fromOffset(22, 22)
		spinner.BackgroundTransparency = 1
		spinner.Visible = false
		spinner.ZIndex = 4
		spinner.Parent = ov
		Components.corner(spinner, Theme.Radii.Pill)
		local spStroke = Components.stroke(spinner, Theme.Colors.AccentRed, 0, 2.5)
		spGrad = Instance.new("UIGradient")
		spGrad.Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0),
			NumberSequenceKeypoint.new(0.65, 0.2),
			NumberSequenceKeypoint.new(1, 1),
		})
		spGrad.Parent = spStroke
	end

	local function setDownloadStatus(st, pct, info)
		if not row.Parent then
			return
		end
		if not st or st == "ready" or st == "error" then
			statusPill.Visible = false
			dlBarBg.Visible = false
			if spinner then spinner.Visible = false end
			if spinConn then
				spinConn:Disconnect()
				spinConn = nil
			end
			ov.BackgroundTransparency = isCurrent and 0.45 or 1
			title.TextTransparency = 0
			sub.TextTransparency = 0
			return
		end
		ensureSpinner()
		statusPill.Visible = true
		dlBarBg.Visible = true
		spinner.Visible = true
		ov.BackgroundTransparency = 0.22
		title.TextTransparency = 0.35
		sub.TextTransparency = 0.45
		if not spinConn then
			spinConn = Scheduler.add(spinner, function(dt)
				if not spinner.Parent or not spinner.Visible then spinConn = nil; return false end
				spGrad.Rotation = (spGrad.Rotation + dt * 300) % 360
				return true
			end, 1 / 20)
		end
		if st == "queued" or st == "resolving" then
			statusPill.Text = "Resolving..."
		elseif st == "fast_cache" then
			statusPill.Text = "Checking cache..."
		elseif st == "downloading" then
			local lmb = (info and info.loadedBytes or 0) / 1048576
			local tmb = (info and info.totalBytes or 0) / 1048576
			if tmb > 0.05 then
				statusPill.Text = string.format("%.1f/%.1f MB (%d%%)", lmb, tmb, math.floor((pct or 0) * 100))
			else
				statusPill.Text = string.format("DL %d%%", math.floor((pct or 0) * 100))
			end
		elseif st == "transcoding" then
			statusPill.Text = "Converting MP3..."
		elseif st == "mounting" then
			statusPill.Text = "Mounting..."
		end
		Components.tween(dlBarFill, Theme.Tweens.Fast, {
			Size = UDim2.fromScale(math.clamp(pct or 0, 0.05, 1), 1),
		})
	end

	local function setActive(active)
		active = active == true
		isCurrent = active
		eq.Visible = active
		playOverlay.ImageTransparency = 1
		ov.BackgroundTransparency = active and 0.45 or 1
		row.BackgroundTransparency = active and 0.91 or 1
		title.TextColor3 = active and Theme.Colors.AccentRed or Theme.Colors.TextPrimary
	end

	local rowEntry = {
		row = row,
		id = track and track.id or nil,
		active = isCurrent == true,
		setActive = setActive,
	}
	if rowEntry.id then
		table.insert(trackRowEntries, rowEntry)
	end

	return {
		frame = row,
		thumb = thumb,
		equalizer = eq,
		titleLabel = title,
		setActive = setActive,
		setDownloadStatus = setDownloadStatus,
	}
end

function Components.collectionRow(parent, item, index, onOpen, onPlay, onMore)
	local row = Instance.new("TextButton")
	row.Name = "CollectionRow"
	row.LayoutOrder = index or 0
	row.Size = UDim2.new(1, 0, 0, Theme.Layout.RowHeight)
	row.BackgroundColor3 = Theme.Colors.SurfaceHover
	row.BackgroundTransparency = 1
	row.Text = ""
	row.AutoButtonColor = false
	row.ClipsDescendants = true
	row.Parent = parent
	Components.corner(row, Theme.Radii.Card)

	local thumb = Instance.new("ImageLabel")
	thumb.Position = UDim2.fromOffset(8, 7)
	thumb.Size = UDim2.fromOffset(42, 42)
	thumb.BackgroundColor3 = Theme.Colors.BgCard
	thumb.ScaleType = Enum.ScaleType.Crop
	thumb.Parent = row
	Components.corner(thumb, Theme.Radii.MiniThumb)

	local title = Components.label(row, item.title or "Untitled playlist", 13, "Medium", Theme.Colors.TextPrimary)
	title.Position = UDim2.fromOffset(60, 8)
	title.Size = UDim2.new(1, -154, 0, 18)

	local kind = item.itemType == "album" and "Album" or "Playlist"
	local count = tonumber(item.trackCount)
	local description = item.author or "YouTube Music"
	if count and count > 0 then
		description = string.format("%s  •  %d tracks", description, count)
	else
		description = string.format("%s  •  %s", description, kind)
	end
	local subtitle = Components.label(row, description, 11, "Regular", Theme.Colors.TextSecondary)
	subtitle.Position = UDim2.fromOffset(60, 29)
	subtitle.Size = UDim2.new(1, -154, 0, 16)

	local playButton = Components.iconButton(row, "play", 30, 17, function()
		if onPlay then onPlay(item) end
	end, Theme.Colors.TextPrimary)
	playButton.AnchorPoint = Vector2.new(1, 0.5)
	playButton.Position = UDim2.new(1, -42, 0.5, 0)
	playButton.ZIndex = 5

	local moreButton
	if onMore then
		moreButton = Components.iconButton(row, "more_vert", 28, 16, function()
			onMore(item, moreButton or row)
		end, Theme.Colors.TextMuted)
		moreButton.AnchorPoint = Vector2.new(1, 0.5)
		moreButton.Position = UDim2.new(1, -6, 0.5, 0)
		moreButton.ZIndex = 5
	end

	row.MouseEnter:Connect(function()
		Components.tween(row, Theme.Tweens.Fast, { BackgroundTransparency = 0.92 })
	end)
	row.MouseLeave:Connect(function()
		Components.tween(row, Theme.Tweens.Fast, { BackgroundTransparency = 1 })
	end)
	row.MouseButton1Click:Connect(function()
		if onOpen then onOpen(item, row) end
	end)
	row.MouseButton2Click:Connect(function()
		if onMore then onMore(item, row) end
	end)

	return { frame = row, thumb = thumb, title = title, subtitle = subtitle }
end

function Components.moodTile(parent, tile, onClick)
	local btn = Instance.new("TextButton")
	btn.Size = UDim2.fromOffset(176, 48)
	btn.BackgroundColor3 = Theme.Colors.BgElevated
	btn.BackgroundTransparency = 0.08
	btn.Text = ""
	btn.AutoButtonColor = false
	btn.ClipsDescendants = true
	btn.Parent = parent
	Components.corner(btn, Theme.Radii.Card)

	local stripe = Instance.new("Frame")
	stripe.Size = UDim2.new(0, 6, 1, 0)
	stripe.BackgroundColor3 = Theme.hexToColor3(tile.color, Theme.Colors.AccentRed)
	stripe.BorderSizePixel = 0
	stripe.Parent = btn

	local lbl = Components.label(btn, tile.label or "Mood", 14, "Medium", Theme.Colors.TextPrimary)
	lbl.Position = UDim2.fromOffset(16, 0)
	lbl.Size = UDim2.new(1, -24, 1, 0)

	btn.MouseEnter:Connect(function()
		Components.tween(btn, Theme.Tweens.Fast, { BackgroundTransparency = 0 })
	end)
	btn.MouseLeave:Connect(function()
		Components.tween(btn, Theme.Tweens.Fast, { BackgroundTransparency = 0.08 })
	end)
	Components.attachHoverLift(btn, 1.03)
	Components.attachPress(btn, 0.95)
	if onClick then
		btn.MouseButton1Click:Connect(function()
			onClick(tile)
		end)
	end
	return btn
end

function Components.toast(screenGui, message)
	local existing = screenGui:FindFirstChild("YTM_Toast")
	if existing then
		existing:Destroy()
	end

	local pill = Instance.new("Frame")
	pill.Name = "YTM_Toast"
	pill.AnchorPoint = Vector2.new(0.5, 1)
	pill.Position = UDim2.new(0.5, 0, 1, -92)
	pill.AutomaticSize = Enum.AutomaticSize.X
	pill.Size = UDim2.fromOffset(0, 36)
	pill.BackgroundColor3 = Theme.Colors.BgElevated
	pill.ZIndex = 120
	pill.Parent = screenGui
	Components.corner(pill, Theme.Radii.Chip)
	Components.stroke(pill, Theme.Colors.Divider, 0.85, 1)
	Components.padding(pill, 0, 16, 0, 16)

	local lbl = Components.label(pill, message, 13, "Medium", Theme.Colors.TextPrimary)
	lbl.AutomaticSize = Enum.AutomaticSize.X
	lbl.Size = UDim2.new(0, 0, 1, 0)
	lbl.TextXAlignment = Enum.TextXAlignment.Center
	lbl.ZIndex = 121

	local pScale = Instance.new("UIScale")
	pScale.Scale = 0.88
	pScale.Parent = pill
	pill.Position = UDim2.new(0.5, 0, 1, -76)
	Components.tween(pScale, TweenInfo.new(0.28, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = 1 })
	Components.tween(pill, TweenInfo.new(0.24, Enum.EasingStyle.Quint, Enum.EasingDirection.Out), {
		Position = UDim2.new(0.5, 0, 1, -92),
	})

	task.delay(3.0, function()
		if pill and pill.Parent then
			Components.tween(pScale, Theme.Tweens.Fast, { Scale = 0.92 })
			local tw = TweenService:Create(pill, Theme.Tweens.Fast, {
				BackgroundTransparency = 1,
				Position = UDim2.new(0.5, 0, 1, -80),
			})
			TweenService:Create(lbl, Theme.Tweens.Fast, { TextTransparency = 1 }):Play()
			tw:Play()
			tw.Completed:Wait()
			if pill and pill.Parent then
				pill:Destroy()
			end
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
	queue = "queue_music",
	copy = "content_copy",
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

local function validAsset(asset)
	return type(asset) == "string" and #asset > 0
end

local function shortIconPath(iconName)
	-- Keep filename <= 11 chars so Roblox's double-SHA256 getcustomasset cache
	-- never exceeds Windows MAX_PATH (260 chars) on long icon names like keyboard_arrow_down.
	local h = 5381
	for i = 1, #iconName do
		h = (h * 33 + string.byte(iconName, i)) % 16777216
	end
	return string.format("%s/i%06x.png", Config.ICONS_DIR, h)
end

-- Writes the embedded PNG to disk when the cached copy is missing or truncated.
-- A half-written file is exactly what makes a single icon disappear after a
-- flaky download, so the size is compared on every cold start.
local function ensureLocalFile(iconName)
	local path = shortIconPath(iconName)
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
	if validAsset(memoryCache[iconName]) then
		callback(memoryCache[iconName], true)
		return
	end

	local filePath = ensureLocalFile(iconName)
	if filePath then
		local asset = Storage.getAsset(filePath)
		if validAsset(asset) then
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
		local path = shortIconPath(iconName)
		if bytes and #bytes > 64 then
			if Storage.writeFile(path, bytes) then
				local loaded = Storage.getAsset(path)
				if validAsset(loaded) then
					asset = loaded
				end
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
	local iconName = resolveName(name)
	local asset = memoryCache[iconName]
	if validAsset(asset) then
		return asset
	end
	local path = ensureLocalFile(iconName)
	if path then
		local loaded = Storage.getAsset(path)
		if validAsset(loaded) then
			memoryCache[iconName] = loaded
			return loaded
		end
	end
	return nil
end

function Icons.apply(imageLabel, name, color, preserveColor)
	imageLabel.ScaleType = Enum.ScaleType.Fit
	imageLabel.ResampleMode = Enum.ResamplerMode.Default
	imageLabel.ImageRectOffset = Vector2.zero
	imageLabel.ImageRectSize = Vector2.zero
	if not preserveColor then
		local iconColor = color or Theme.Colors.TextPrimary
		if iconColor == Theme.Colors.TextMuted or iconColor == Theme.Colors.TextSecondary then
			iconColor = Color3.fromRGB(237, 237, 237)
		end
		imageLabel.ImageColor3 = iconColor
	else
		imageLabel.ImageColor3 = Color3.new(1, 1, 1)
	end

	-- Local first: the PNG is already on disk, so the icon paints on this frame.
	local immediate = Icons.getAsset(name)
	if validAsset(immediate) then
		imageLabel.Image = immediate
		imageLabel.ImageTransparency = 0
		return
	end

	imageLabel.ImageTransparency = 1
	Icons.getAssetAsync(name, function(asset, ok)
		if not imageLabel.Parent then
			return
		end
		if ok and validAsset(asset) then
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
	["add"] = "iVBORw0KGgoAAAANSUhEUgAAAIAAAACACAYAAADDPmHLAAADVUlEQVR4nO3cQW1VURhF4XMVUBzgABxQHBQlPBzUAdQBDloHvEpAAUgoCh5rh5D+g74w4oZ07S+5OeO/ewWY0G2VWgOQawByDUCuAcg1ALkGINcA5BqAXAOQawByDUCuAcg1ALkGINcA5BqAXAOQawByDUCuAcg1ALkGINcA5BqAXAOQ0wZwOp0ueF7zxbdt2x54dZQBMP4Hnuu11gVfPPBdE8ENr4ouAMa/4rnle8p7Irjj1TAGcFxrveV7yv22bZdLxBjAiecsAlD9TFTHBvs3gEF1bLB/AxhUxwb7N4BBdWywfwMYVMcG+zeAQXVssH8DGFTHBvs3gEF1bLB/AxhUxwb7N4BBdWywfwMYVMcG+zeAQXVssH8DGFTHBvs3gEF1bLB/AxhUxwb7N4BBdWywfwMYVMcG+zeAQXVssH8DGFTHBvs3gEF1bLB/AxhUxwb7N4BBdWywfwMYVMcG+zeAQXVssH8DGFTHBvs3gEF1bLB/AxhUxwb7N4BBdWywfwMYVMcG+zeAYfdj+flf8Xzgu1w1HddaN/R3x7ubXQNg/APPJ7467yMRfObdxW4BMP4Fz3e+vHXeAwG85N3FngFcrrW+8tXfvdu27bh20AD+T++2ZxhA/uj/sdZ6wVfn/eR7RQAPvP/cbgEEERx4PvHVec/zH4F/EMEVz4HvLV89uuf7zPh3vLvZ+FQI8MRzFgOofiaqY4P9G8CgOjbYvwEMqmOD/RvAoDo22L8BDKpjg/0bwKA6Nti/AQyqY4P9G8CgOjbYvwEMqmOD/RvAoDo22L8BDKpjg/0bwKA6Nti/AQyqY4P9G8CgOjbYvwEMqmOD/RvAoDo22L8BDKpjg/0bwKA6Nti/AQyqY4P9G8CgOjbYvwEMqmOD/RvAoDo22L8BDKpjg/0bwKA6Nti/AQyqY4P9G8CgOjbYvwEMqmOD/RvAoDo22L8BDKpjg/0bwKA6Ntj/uM7/1/T7bdsul4gxgCueW76nvCeAO14NXQBBBAee6/X462rya1kOjP9lySgDCCK44HnDl7/3j0tKG0D91gDkGoBcA5BrAHINQK4ByDUAuQYg1wDkGoBcA5BrAHINQK4ByDUAuQYg1wDkGoBcA5BrAHINQK4ByDUAuQYg1wDkfgHVA0SQejN44gAAAAt0RVh0eXRtLWljb24AdjRXuh1oAAAAAElFTkSuQmCC",
	["chevron_left"] = "iVBORw0KGgoAAAANSUhEUgAAAIAAAACACAYAAADDPmHLAAAC00lEQVR4nO3dbVFbYRCG4V0HSEBCHZQoqISCgoKC1kGpgiIBByUOggMkgAK6O8DwlZy8J8mf3ee+ZnZeAc89+Zc5bpBGAOIIQBwBiCMAcQQgjgDEEYA4AhBHAOIIQBwBiCMAcQQgjgDEEYA4AhBHAOIIQBwBiCMAcQQgjgDEEYA4AhBHAOIIQBwBiCMAcQQgjgDEEYA4AhBHAAMeHx9/xHNsZvdxt+5+HW8LHocNYvijeP7FfYl76yoiOIu3PI/DGhPjv7iICC7jLY0A1hgYPy3d/cSKI4APBsdPDxHAUbylEcAbM8ZPS+cXoI+Z46eFu99YcQQQdhj/zN2vrAH5AJTHT9IBqI+fZANg/CeSATD+K7kAGP89qQAY/zOZABh/PYkAGH+z9gEw/rTWATD+dm0DYPwxLQNg/HHtAmD8eVoFwPjztQmA8XfTIgDG3135ABh/P6UDYPz9lQ2A8Q+jZACMfzjlAmD8w6oYwHk8v+NGnDnjT6oYwI2ZfY3b5iLGv4wXEyoGcB3Pt7htVnELd7+PFxtUDODUzP7GjVjFLZwINioXQIoIrszse9yIVdzCiWCtkgEkIjiMsgEkIthf6QASEeynfACJCHbXIoBEBLtpE0AigvlaBZCIYJ52ASQiGNcygEQEY9oGkIhgu9YBJCKY1j6ARASbSQSQiGA9mQASEXwmFUAigvfkAkhE8EoygEQET2QDSEQgHkBSj0A+gKQcAQE8mxnBTQSwiLc8j8OzmRG0+OMJAXwwI4Kl88mYngYjWDoB9DUQwZ8I4Dze0ghgwkQED3HHEcB9vKURwBYRwS8z+xn34jbuNMZfxVseAQyKEE7M7C6Gv7NGCEAcAYgjAHEEII4AxBGAOAIQRwDiCEAcAYgjAHEEII4AxBGAOAIQRwDiCEAcAYgjAHEEII4AxBGAOAIQRwDiCEAcAYgjAHEEII4AxBGAOAIQRwDiCEDcf+YYUJD4L8YtAAAAC3RFWHR5dG0taWNvbgB2NFe6HWgAAAAASUVORK5CYII=",
	["chevron_right"] = "iVBORw0KGgoAAAANSUhEUgAAAIAAAACACAYAAADDPmHLAAAC3ElEQVR4nO3ScXETURSF8XcVtBLAQRzAKmBQwEQBwQFVUCRUQlEADroOQEJQEM6dhmlCdrO7Sf9573y/mTtXwPmiwBoBmCMAcwRgjgDMEYA5AjBHAOYIwBwBmCMAcwRgjgDMEYA5AjBHAOYIwBwBmCMAcwRgjgDMEYA5AjBHAOYIwBwBmCMAcwRgjgDMEYA5AjBHAOYIwFz1Aex2u5XeO92t7ntE9PqYqeoANP693kZ36KGU8kUhbPUxodoANP5GLwMY0uu6IIJJNQfwpLfSjel1XRDBWTUHsNOb0uu6IIJRNQeQo97opvS6LohgUM0BbPTudXP0ui6I4ES1ASRF8FBK+aSbo9d1QQRHqg4gEcF1qg8gEcHlmgggEcFlmgkgEcFyTQWQiGCZ5gJIRDBfkwEkIpin2QASEUxrOoBEBOc1H0AignEWASQiGGYTQCKCU1YBJCI4ZhdAIoIXlgEkInhmG0AiAvMAknsE9gEk5wgIYM81AgI44BgBAfxnYQSPCuCjfrUIYMDCCLqI+FkqRQAjFkRwFxFfS6UIYIDGv9X7oVvpptwFAbRj4fjpbUT8LpUigAMXjL+OiIdSMQLYcxw/EYC4jp/sA3AeP1kH4D5+sg2A8Z9ZBsD4L+wCYPxjVgEw/imbABh/mEUAjD+u+QAY/7ymA2D8ac0GwPjzNBkA48/XXACMv0xTATD+cs0EwPiXaSIAxr9c9QEw/nWqDoDxr1dtAIz/OmoO4JveZ90c62D8QTUH8EvvTZm2DsYfFboqKYCt3o3unHUw/lk1B/Co90E3Zh2MP6nmAFZ6T7oh62D8WaoNICmC96WUR92NLv3RbRh/vqoD+GcfQuo1/lYfMzURAC5HAOYIwBwBmCMAcwRgjgDMEYA5AjBHAOYIwBwBmCMAcwRgjgDMEYA5AjBHAOYIwBwBmCMAcwRgjgDMEYA5AjBHAOYIwBwBmCMAcwRgjgDMEYA5AjD3F82dUpBwjMhrAAAAC3RFWHR5dG0taWNvbgB2NFe6HWgAAAAASUVORK5CYII=",
	["close"] = "iVBORw0KGgoAAAANSUhEUgAAAIAAAACACAYAAADDPmHLAAAFWklEQVR4nO2d3W0bVxCF51YQdmCXsKkgYgWmK7BTQZIKonSQVBC5AtMVaFxBVILdwaYC+Qx0LmADkkhR1N6dnw84mCfv7sz5HswnNSlSUwIkpwRITgmQnBIgOSVAckqA5JQAySkBklMCJKcESE4JkJwSIDklQHJKgOSUAMkpAZJTAiSnBEhOCZCcEiA5JUBySoDklADJKQGSUwIkpwRITgmQnBIgOUMFuL293WG8QzaIisg/rbUZMyzYeYPxG3IhIjPyobW2xxzCMAFwiH8x3suPfBGRtzjIDWY4sPOE8RF5LT9yhZ1/xVychiwODrHDsEPcx4xsWzAJsPOEcY1skPsw8feYizJKAFv0DfIQM7JtQSTAvhPGY+Ubn7DvDnNRRgmgIvIL8hgzsm3OJcCuE8Y1skEe43Nr7UIWZpQAlyLyJ3KIGdk2pxJgzwnjGtkgh/gDe/6NuSijBNhg3CCvkEPMyLY5kwA7ThjXyAY5xFdkwo4z5qI0ZAg8kIrIT8ghZmTbnEjA3Y4t/3/kYtRuwwQweCiVQBJwJxflG0MFMHgwlQAScBc35RvDBTB4OBXHEnAHV+UbqxDA4AFVHErAb3dXvrEaAQweUsWRBPxml+UbqxLA4EFVHEjAb3VbvrE6AQweVmXFEvAbXZdvrFIAgwdWWaEE/Db35RurFcDgoVVWJAG/KUT5xqoFMHhwlRVIwG8JU76xegEMHl5loAT8hlDlGy4EMFiAygAJ+O5w5RtuBDBYhMqCEvCdIcs3XAlgsBCVBSTgu8KWb7gTwGAxKi8oAd8RunzDpQAGC1J5AQn47PDlG24FMFiUyhkl4DNTlG+4FsBgYSpnkIDPSlO+4V4Ag8WpPEMCPiNV+UYIAQwWqHKCBPy36co3wghgsEiVJ0iAGCnLNxoSihMkMDbIIcKVb4QTwHiiBMcQsnwjpADGGSUIW74RVgDjDBKELt8ILYDxDAnCl2+EF8A4QYIU5RuZBDj2p54xI9tWAvjnhPI7M7JtwSUILcAzyu/MyLYFliCsAGcovzMj2xZUgpACnLH8zoxsW0AJwgnwxPLtf/vGMb8OZmTbgkkQSoATyr+QO1SSShBGgFPK70Xy36oklCCEACzwpPI7fIZKMgncC8DinlV+h89SSSSBawFY2FnK7/CZKkkkcCsAizpr+R0+WyWBBC4FYEEvUn6H71AJLoE7AVjMi5bf4btUAkvgSgAWskj5Hb5TJagEbgRgEYuW3+G7VQJK4EIAFjCk/A6/QSWYBKsXgIcfWn6H36ISSIJVC8CDr6L8Dr9JJYgEqxWAh15V+R1+m0oACVYpAA+8yvI7/EYV5xKsTgAedtXld/itKo4lWJUAPKiL8jv8ZhWnEqxGAB7SVfkdfruKQwlWIQAP6LL8DndQcSbBcAF4ONfld7iLiiMJhgrAg4Uov8OdVJxIMEwAHipU+R3upuJAgiEC4EAbjP+Q13IYV+V3sOOEoXKcBF9E5GfsOGMuSkMWB8e5lOP+dKzL8jvYc8JQOU6Cv1prl7IwowRQOfzHo12X38GuE4bKYQk+t0R/PHqP8QZ5iBDld7DvhKHyuASfsO8Oc1FGCWCLfkTuI1T5Hew8Yag8LMFb7LzHXJQhAhg4yJWIvEO+5yuywyFuMMOBnSeMPfIK+Z4PrbX3MoCGDAMH2WG8l7ufgnvkCoeYMcOCnTcYvyMXcvcT0HbeYw5hqADFeEqA5JQAySkBklMCJKcESE4JkJwSIDklQHJKgOSUAMkpAZJTAiSnBEhOCZCcEiA5JUBySoDklADJKQGSUwIkpwRITgmQnBIgOSVAckqA5JQAySkBklMCJOcbXUPwny3/d0cAAAALdEVYdHl0bS1pY29uAHY0V7odaAAAAABJRU5ErkJggg==",
	["content_copy"] = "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",
	["delete"] = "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",
	["download"] = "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",
	["download_done"] = "iVBORw0KGgoAAAANSUhEUgAAAIAAAACACAYAAADDPmHLAAAEaUlEQVR4nO3c4W0bRxCG4dkKsh1EriCbDpgKopTACuJ0kBLcgd1BlAp0HUQdhKogdAXMOyENKLLJO1LcvT3O9wCD8R9Rh5sXkH9YTiahKYDgFEBwCiA4BRCcAghOAQSnAIJTAMEpgOAUQHAKIDgFEJwCCE4BBKcAglMAwSmA4BRAcAogOAUQnAIITgEEpwA6sdvtMusjszKzLTOY2W8pJf9zNQqgAxy/sB6ZzLy0Zd6lihEogJmdOP4XfxLAPbsKBTCjCcf/DwFUu1O1D5bTph7fcf9qd6r2wXLcOceHfgTckjOP/5kpBLCxShRAQxccf8Xxn9jVKIBGejy+UwAN9Hp8pwAq6/n4TgFU1PvxnQKoZAnHdwqggqUc3ymAK1vS8Z0CuKKlHd8pgCtZ4vGdAriCpR7fKYA3WvLxnQJ4g6Uf3ymAC93C8Z0CuMCtHN8pgDPd0vGdAjjDrR3fKYCJbvH4TgFMcKvHd80COLxEW8qL+eLw3Dd5fFc9AF7gyva/8nRne1tmnVJ6YHeNZy+sRyYzYxZ3fJeYakZe4Dql9Mk6NfLsry3y+K52AA+sn5lj1qnDCHjuwrr547vaAfzDyswp69RRBDxzYYU4vqsdwMbMvmfGrFMHEfC8hfXIZGbM4o/vagfwgfUrM8U6zRgBz1pYoY7vageQWYOZ/cBMsU4zRMBzFla447uqAThebmYN1mkEPF9hhTy+qx6A4yVn1mCdRcBzFVbY47smAThedmYN1kkEPE9hhT6+axaA46Vn1mAzR8BzFFb447umAThefmYNNlMEfP/C0vEPmgfgOEJmDdY4Ar5vYen4L8wSgOMYmTVYowj4foWl478yWwCOo2TWYJUj4PsUlo7/DbMG4DhOZg1WKQI+v7B0/CNmD8BxpMwa7MoR8LmFpeOf0EUAjmNl1mBXioDPKywdf0Q3ATiOllmDvTECPqewdPwJugrAcbzMGuzCCPj6wtLxJ+ouAMcRM2uwMyPg6wp/1vHP0GUAjmNm1mDTI/jdzN4zmRmj4x90G4C7IIIpdPwXug7AXTkCHf+V7gNwV4pAx/+GRQTg3hiBjn/EYgJwF0ag45+wqADcmRHo+CMWF4CbGIGOP8EiA3AjEej4Ey02AHeI4JP9//cPn5l7HX+axCweIazMrDBPPhx/y5YJbiIAuZwCCE4BBKcAglMAwSmA4BRAcAogOAUQnAIITgEEpwCCUwDBKYDgFEBwCiC4WQLY7XZ3Nu3/EI7kOaW0scaaBsDhM+sjc8/I1x6YdWr4L5paB/AH656R4x4I4Bd2E80C4Ph3ZvY3I+PepUY/DloGsLL97+7LuJ9SSoM10DKAwvqLkXE/EsATu7pmATgi2Jj+9j/mOaV0Z40kphkCKKzBzL5j5GufmRUBPLGbaBqAI4LMes/c2X7EbGP7+cDxt+xmEiOBKYDgFEBwCiA4BRCcAghOAQSnAIJTAMEpgOAUQHAKIDgFEJwCCE4BBKcAglMAwSmA4BRAcAogOAUQ3L8b1f2Qco1B6gAAAAt0RVh0eXRtLWljb24AdjRXuh1oAAAAAElFTkSuQmCC",
	["edit"] = "iVBORw0KGgoAAAANSUhEUgAAAIAAAACACAYAAADDPmHLAAAFEElEQVR4nO2d23HcRhBFuyMQQ6AicAgmIrAz8ITADCxGIDkCaDKgM1hlsI7ACoGOAL5DCXoSuwNg7mCA7lM11V979+McfaikIlUc03gAxvEAjOMBGMcDMI4HYBwPwDgegHE8AON4AMbxAIzjARjHAzCOB2AcD8A4HoBxPIANGYbhD5w7EbmVrzzi/a2qH6UCiudUBuJ/x3mLdyvTvMN7UNUnXBqK51QE8oOI9Hg5nPE6JUbgAVRkpvyRM16npAg8gEoslD9yxuuUEIEHUIGV8kfOeJ0WjsADIFNI/sgZr9OCEXgARArLHznjdVooAg+ABEn+yBmv0wIReAAEyPJHTgigw12F4jkFqSR/pFPVk6zAAyhIZfmJqKpBVuABFGID+YmPCOA17mIUz1nJRvKfQQCrHK76sLOt/AT8r3K46sPW2Vo++KCqd7ICD2AhDchPPKjqG1mBB7CARuQnXuvK/zjiAcykIfkPuvJPf8IDmMFM+f/gJX7BK03UlX//H/EAMlkg/04+cZKyEUQtJD/hAWSwRD4kPf9DDT57g3OSMhFELSg/4QFcAQKDLJQ/go0bnJOsiyBqYfkJD+ACEBckX37Eu4ekJ9yfwNYNzkmWRRCVID+heM4LQFiQGfI1QxA2l0QQNWN7KR7AC0BUkMLyR7CddoPkEXXG9hI8gB+AoCBG5Cc8gG+AoCCG5Cc8gM9AUBBj8hMeAICgIAblJ8wHAEFBjMpPmA4AgoIYlp8wGwAEBTEuP2EyAAgK4vKfMRcABAVx+V8wFQAE/YnzRvKIOkMQtnucIHlEnbHNxEwATEHMbTYmAmAKYm7X4PABMAUxt2tx6ACYgpjbNTlsAExBzO3aHDIApiDm9hYcLgCmIOb2VhwqAKYg5vaWHCYApiDm9tYcIgCmIOZ2C+w+AKYg5nYr7DoApiDmdkvsNgCmIOZ2a+wyAKYg5naL7C4ApiDmdqvsKgCmIOZ2y+wmAKYg5nbr7CIApiDm9h5oPgCmIOb2Xmg6AKYg5vaeaDYApiDm9t5oMgCmIOb2HmkuAKYg5vZeaSoApiDm9p5pJgCmIOb23mkiAKYg5vYR2DwApiDm9lHYNACmIOb2kdgsAKYg5vbR2CQApiDm9hGpHgBTEHP7qFQNgCmIuX1kqgXAFMTcPjpVAmAKYm5bgB4AUxBz2wrUAJiCmNuWoAXAFMTctgYlAKYg5rZFigfAFMTctkrRAJiCmNuWKRYAUxBz2zpFAoCgIP7jV3fJ6gAgKP0mrH/x0r1G1BmCsN3jBMkj6oxt5xMlArjHeYt3jagzBGHX5VegRAAnEfkV7xJRZwjCZo8TJI+oM7ad7ykRwIBziagzBGGuxwmSR9QZ287P0AOAoOzvwFSPEySPqC5/NdlypoC0AWcSSMr6Dsz0OEHyiOryi5Al5xIQN+BMAlFXvwMTPU6QPKK6/GJclXMNyBtwJoGsi9+Bj/c4QfKI6vKLclFODhA44EwCYZPfgY/2OEHyiOryizMpJxdIHHAmgbQXvwMf63GC5BHV5VN4Uc4cIHLAYRLV5dNoPYCoLp9KywFEdfl0Wg0gqsuvQokAnnBe4ZUiqsuvRokAHnF+wyvBX5B/j+tUokQAtyJyxnuFt5T/8O4h/704VVkdQOJzBO/w7mReCB/wHvHeQ/4TrlMZxXMM4wEYxwMwjgdgHA/AOB6AcTwA43gAxvEAjOMBGMcDMI4HYBwPwDgegHE8AON4AMb5H7xpOa69fihaAAAAC3RFWHR5dG0taWNvbgB2NFe6HWgAAAAASUVORK5CYII=",
	["explore"] = "iVBORw0KGgoAAAANSUhEUgAAAIAAAACACAYAAADDPmHLAAANf0lEQVR4nO2bi1XjSBOFqyJARLAighERjBwBIoKVI8BEsCYCTATIEWAiWDkCTASYCJAj4P/6F+yyzKjdbevhh75z7rkz58yqq6qvHpa9Kj1HTR+AI6cPwJHTB+DI6QNw5PQBOHL6ABw5fQCOnD4AR04fgCPnqALw/v4eYD+QjVdVXcqRcHAB+LLJsYiEUipCAfKhQAu0lFLmz8+HFg5Fe83Hhv9EsZSKUJMsRWSGchGZq2qB7y17GwA2/gJLRSRBXZKLSCYij/sYhr0KAJseYVcoQQHaJQo0Q1NVzWVP2IsAsPGxiPyFYtkPcuGqQBCm+E6jaGfZw43/zlJExrscBEU7BxsfYbcolsNgKSJD3cFbw04FgI0PMHPGj1ATPKMC2QjQD9QEmYhcE4QC3wl2JgBs/p/YBAVoW8xGL75oydCX4gH1hCISSvmxMpTyalRHMAo0pp47vHMUdQqDDrB7lKBNWaHZh3KGW+C181FrLKUS9AfalFxELpuq1ZVOA8BAI+wBheLPP5vOEI23DvXH8u+7iBPkS4FMCHLpCEWdwPCusAnyxWy8+e8mDK7AO4deAixBY9nsqjCmlxu8dRS1DgO7x1Lx4xWNpTzjC3wnobdUyjr/QD5k9DXEW0VRazCcALtFqfhxgyYMqMD3AnodS/lp5gS5kkt5SyjwVlDUCgwkwP5GEXJljlIGspQ9hJ5DIbjoArmyQANtKQSKGodBBJjP5pv7/IghZHIA0H+CZeJ+NViggbYQgsYDQPMB5rP5z8ic9Qv8YGAOofD8gn4gFxZooA2HoI0A3GOpuDFF5sxvtOkuYR6ZiPyJXMiZxQBvDEWNQbP3WCpu3NHsCD94mEsq5csvFzLmMsQbQVEj0ORYyvf6Lgz1QO73rjCfVNxDcKOqY2mARgJAc7GU930Xhnpkm/8Jc0ql/JRwgtYx0AbeGNYeAJoKsBdkfB1DPdLN/4R5peJ2JSjQmdb8fNREAP7GYlnPUI988z9hZqm4hSBnZgO8NhTVBo2MsFu0jhtt6J62rzC7VNxCcM3sJngt1BYAGgiwF2TcxlRVU+n5BWaYyfqPiAU605puBXUGIJP1xZuXPHFdxR8izHGB/UA2plrTSVRLACg6lvVP/StkNt802FMBswylfAt4gmwMtIZPBXUF4AULxc5Q+4c+J5hngj0gGwvmeY5vhaKtoNhU1j+8zFU1lh5nmOsMu0A2hrrlSVVHAF6wUKpZoYhCl9LjDHMNhbMcnaAqlsz1DN8YRRtDkamsP/tv9Eg+8jGPCyxCc63h/szxxrL+dfpAt1hr2wA8YabhKl5VNZQDhf4D7AIlKJb/fgQ+p/cFvhWssRT7z8ty1hngG6FoIygslvVP/kPd8h61a9B3KOWmx1JufBU3WsOVj/VSWX+VHeiGV4FtApCJ/XP/q6qGcgDQa4SZTU9QhFy4pP8ZvjWsvxT7VWCqG74XUOQNBQXYCzJexTVFTfC9hB7NhsdSbnoofqzoPcBrgVpSsV8FCtY7xb1R5I1DQSsUUlSB7wX0FGA/UfKhAG3KVDc8I3/HR21LsX8iGOoGt9tNA/A3Fks1U61xAE1BH6H8d9PrYqgbbIYNas3Efst9ZE3vHrwDQCEB9oZsXFLMDN85qD+U8n6eivv93JdT+i/w2qDuBHtANrzX3SQACWYr5FVVQ9khqDnCzNmToFCa5ZH+zTq1Qx9LsT8MXrL2DHdGkRcUMcGuUBV3FDHCO4U6QylfoiQoQG1xTf8TvHboyRy31tlvEoAXLJRqLilihncGNd5iI9QFZ9rQa2/6SrAHVMWCtc9xZxQ5QwGhlB//bJxSRIF3AjU+YRHqgmd6b2xteguwN2TjlBoK3AnfACTYA6rimcUjvBOo7x5LpTtutIa3fzbocYH9QFUM1OOtoG8AxlLeV6u4Y/ER3jrUFsv6V9NNc07/C7wx6HOCXaEqbtQjhL4ByKR8mq7imsVNga1DbTPsAnXFq6qG0jD0OcJuURVT9XgHo8gZFs+lfHFSxUA9Lj91QV0B9oa65I7eR3ij0Gss9ivdXD1+fOMbADPkAFVxpg09AdugrgR7QF0y0BbCT6+h2B/EC+o4xZ3wDcA7VgkLex2vLigrE/utqYo5MkToBG3KitYDvBXo9x2rhFoUc8L5H7JmKPbkPbNuhLcOtb1hAXJhhVJqneH/wDESLJPNgjBVj/vutlDrAvuBqjilngJfi08AYqnx3lMXDnV9xWx+SJ2/HQ7HCrCl+IfgkmPO8FagzlxqehY7hABMsCvkwtqN4ngJ9oB8OOW4Bd4K1JhLH4AS6nrBQlnPivoCfC0c8x1z5ZHjJnhrUF4ufQD+X1OEPSEX5upYH8fNxT7grwy15u/+1+FQ30CPJABjsb+Z/MpcHevjuLnYB/yVU45b4K3hUN9AjyQA5uyPkBPU59Qvx33HXHjmkM7r1wXl5XLsAaCeUOwfS3/HJTXO8Eo4boI9IBeuOd4EbxVqzKUPwNp34r+jQGdaccnmmAH2goy7cKbdvPnMpYMAmKG8oSqWLHqGtwL1zLAL5EuBhvrtSsDxEuweBciFV1UNpQOo9QULpQLqUswJ539oYOF3rBLW9TreplCG2aQ3tC25lMTizx3tjvDWof/a9sH5HxpYt8BOUBVn2sIlkTpSKc/WLjmn1wXeKvQeYU+oihV1BbgTvgHIpaZ7zzZQxwy7QF3hNeQ6ofdYanwW8w1AJvZv3a5ZfII3CnW8YQHqiqm2+OXPV+h9hN2iKu6ozfwbJ3wDMBb7i5epNjwYakiwB9QlZ9rCre530H8m9pPwRhv8SVgs9svPksXP8MaghkzsA2garzOsbuj/BQulmoF63IYVOcPiAfaGbJxSQIE3AjWsG0CTPNNbhHcCvYdSvqewcUqNBe6EIi8oYoH9QFVcUsAMrx3WjrAn1AVTbfj2tg76T7AHVMUzNUa4M5sEYIJdoSqm2tCgHNZuginK6CmXjqH/TOy3vzvqHOHOKPKCIhLsAVXh9aNEH1j7CYtQk6zQzIg+jO8M9P+GBaiKS9+aNwlAgJlCbHgXsg7WDWX9/W9TXpGp12x6LjsI/SfYA7JxSv0F7owibyhmhl2gKqZa822ANUfYLaqLZ5QJr4OpdYHvNPSfif3y/0gfCe7FpgEwCz0gG6cUVOC1wJpPWIS24RHlUp7pS9kT6D3A3pCNS3qa4V5sFAADRRXYCariRj1eSNhgrQB7Q76s0AzlglNPge8d9D8W+wu4Fb0FuDfbBCAT+yWpQGdaw9BZKxX3L39eUS7lhs/wvYbeA+wFGa/ijl5HuDeKNoLCIuwJ2bjRGq4CrDUW+xnwjHLhns56C/xgoPcRdotsnG/a98YBMFBcLvZvB5dSFlfgG8M6qfx6BZijmRHHX8oBQt8B9oRCqWauHt/+fUfRxlBgLPbvBgx3FDjCt4K1Uil/uJFLuekFftDQ81jsVz7DQLf46LpVAAwUmYv9KmA4p8gF3uMIcw2lvPfbmOsWZ7+hjgDEsv4qkFPoAO9xhLmamcZiZ6BbnP0GRVtDsbmsvwpcU+wE71kD8xxht8jGXLc8+w11BSDCntA6zil6gfdU0PYsawmAgcIn2BWysZSy8ALv+QYzDLAnFIqdO2Y4wrdGUS18FL9AfyAb5gn+Eu/5BjN8wBJkY4VCZljgW1NbAAw0kGCmiXVkNDDEez5gdvdYKuu5ZHYzvBYU1QqNZGJ/RfzJjdbwlvAQYGap/Pqi63dMteZvWZsIQIDlYv/Z2CdDbfn/rd81mFcqbpv/jGLmVeC1UXsADDQVYbnYvy38ZKhHGgLmlIrb5hvOmdMCr5VGAmDwbG5Mczf40eA5n2vmM8FrR1Fj0GQmbs8Dhowmh/jBw1xusRFyYao13/e/oqhRaDYT9xDM0FBrvs/tCswiwMzmp+LGVBvcfEPjATDQ+Ay7QC4spfyos8APBmYQYffIuAtzreFV7zraCkCA5eL2yeCTEQO4w/ce+k+lPPPNHFx4RjH9F3ijtBIAA0MIsEzcrwSGXMoHoAW+d9BzKOVZH4s7rW2+obUAfMJQMnF/Jvhkgm60" .. "paHUAX3+hY3Fj6k2fM//TusBMDCcTPxDsJTyCnLHkHY2CPRm+hqLSCh+TLXlzTco6gQGlUp5Zp8gHwo0QTsTBHoJsCuUikgo/lzTywRvHUWdweAiLBO/h8OvZMJHR4b3iLcO9V9gyYcC5MsrSqh/gXeCok5hiAE2QebSuSkFmn3omYEupQE+av2JYinPdvP3TTGhTam1wDuj8wB8wnATLBP/W8LvWEr5CWLxoRWDNu4M9YRS/rYhQqGUm27+vC0rNKKeTHYARTsDQw+wsZT30yZYSikboZRqgjs0ZvMLfCdQtHMQhAiboJ/oEJgjc9Yv8J1C0c5CEGLhjJH9DcIcmTM+lx1F0c6zh0GYo53e+E8U7Q0EIcJGKEEnaJdYoRmasPELfC/YqwB8hTAkWCp+3y00wSOasemZ7CF7G4BPCEKAxfKvfqAmeUa5fIiNL/C9Ze8D8J2PQEQolvJFTfShE+TDCi3QUkrlwt/3fcO/c3ABsPElHDYObpNtHFUAen6lD8CR0wfgyOkDcOT0AThy+gAcOX0Ajpw+AEdOH4Ajpw/AkfM/eihlzGawbogAAAALdEVYdHl0bS1pY29uAHY0V7odaAAAAABJRU5ErkJggg==",
	["history"] = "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",
	["home"] = "iVBORw0KGgoAAAANSUhEUgAAAIAAAACACAYAAADDPmHLAAAFJElEQVR4nO2d23HdRhBEeyIQMjAdgaAIBGSgDAxEYCoCkxGIisAIQRkYG4GgCHydARQB3VugSn+6S3IXr+lT1dV/rJqdgwV/QBqEaySAcySAcySAcySAcySAcySAcySAcySAcySAcySAcySAcySAcySAcySAcySAcySAcySAc9wJ8Pj4eAPgL+YGQM1EJuYC4N7MLnCEMS7g4itWXPwt8yvuAHymCDP79LgQgMuvWX8zsVOYmN7MYp+a0wvA5XcAPjEV8xxm5iMlGHBiTisAF1+x4uI7vI4Biwgz+3ScUgAuv2Y958q/xsT0dsJXwukE4PI7LE9+xeRkZuJNMOBEnEYALr5ixcV3KMuARYSZfXhOIQCXX7NyXvnXmJjeTvBKOLwAXH6H5cmvmDWZmXgTDDgwhxWAi69YcfEdtmXAIsLMPhyHFIDLr1lrXvnXmJjeDvhKOJwAXH6H5cmvmD0xM/EmGHAgDiMAF1+x4uI77JsBiwgze/ccQgAuv2bt6cq/xsT0doBXwu4F4PI7LE9+xRyJmYk3wYAds1sBuPiKFRff4dgMWESY2btjlwJw+TXrSFf+NSamtx2+EnYnAJffYXnyK+ZMzEy8CQbsiN0IwMVXrLj4DudmwCLCzN6cXQjA5desM13515iY3nbwSthcAC6/w/LkV4wnZibeBAM2ZDMBuPiKFRffwTcDFhFm9upsIgCXX7M8XfnXmJjeNnglrC4Al99hefIrRvxkZuJNMGBFVhOAi69YcfEdxK8YsIgws4uzigBcfs3SlZ/OxPS2wiuhuABcfoflya8Ykc7MxJtgQEGKCvC0/Pjki5fTW0EJignA5TcA/mHE62nNbEQBSgrwL+sGIgcXCvA7OzvGZIfLr1lfGZGPd5RgYmellAB3WD7FFvm4N7M7ZKaUAAOAPxiRj88U4JadlVICjADeMyIfwcwaZEYCHIdgEsA1wSSAa4JJANcEkwCuCSYBXBNMArgmmARwTTAJ4JpgEsA1wSSAa4JJANcEkwCuCSYBXBNMArgmmARwTTAJ4JpgEsA1wSSAa4JJANcEkwCuCSYBXsQ3ZmZeQsW8ZfZAMAnwLOLiOx7axH4xnKVmDdhehGASIJnvzA0PbGa/Gs5TsS4A3jBbEUwCJHNvmT+j4kx32PZzt2ASIJneMn9Tz5k6bPu3DoJJgGRay/w9PWdqsO3fOwgmAZJpTQIkIQES4UwNJEAaPKwREiA3wSRAMq1JgCQkQCKcqYEESIOHNUIC5CaYBEimNQmQhARIhDM1kABp8LBGSIDcBJMAybQmAZKQAIlwpgYSIA0e1ggJkJtgEiCZ1iRAEhIgEc7UQAKkwcMaIQFyE0wCJNOaBEhCAiTCmRpIgDR4WCMkQG6CSYBkWpMASUiARDhTAwmQBg9rhATITTAJkExrEiAJCZAIZ2ogAdLgYY2QALkJdiABHlh/MlvR2vkEONQ/jeqw7WdUrZ1PgN4yf+4WKSVAzfrKbEVr5xPgHWea2FkpIkCEBzZiu98DWjuXAMEKvP8jJQW4wfJ/8N8wa9PaeQSIf+ug5jwXFKCYABEeWof1fxf4zsOq2FnhLPFnXrC+0L0VePf/oKgAER5czfrC/MaswUce2AM7O5zllvWJWYP/mA+cZWIXw5ji8OAqVgdeZU95y+QmMA88sC/sYnCWD6xb5j2Tm2/M9JSBs8zsohgjHCMBnCMBnCMBnCMBnCMBnCMBnCMBnCMBnCMBnCMBnCMBnCMBnCMBnCMBnCMBnPM/PAu2n31Br5EAAAALdEVYdHl0bS1pY29uAHY0V7odaAAAAABJRU5ErkJggg==",
	["keyboard_arrow_down"] = "iVBORw0KGgoAAAANSUhEUgAAAIAAAACACAYAAADDPmHLAAAD60lEQVR4nO3Y8W0eRRCG8Z0OtgToYOkgXwfpAFqgAqADSrjtIB1sSrgOoAPcgXlGFhJCIV47Tr7de9+fNJq/Yt/dPFKURDFpDkCcAxDnAMQ5AHEOQJwDEOcAxDkAcQ5AnAMQ5wDEOQBxDkCcAxDnAMQ5AHEOQJwDEOcAxDkAcQ5AnAMQ5wDEOQBxDkCcAxDnAMQ5AHEOQJwDEOcAxDkAcQ5AnAMQ5wDEOQBxDkCcAxDnAMQ5AHEOQJwDEOcAxDkAcQ5A3FIBPD4+NtYvzLtSygPzgfktIh7YW+Kd8n3eM5X5WJ7e58+yiGUC4EO9K6UM5r9O5habRcD7VFa+T2P+7YG5RcTJvruVAviLVZlPOZlbbBIB71JZnzr+P07e5Qf23S0RAB/sXXn6YJ9zMrdYPALepbLyXRrzOd/HAn8V7BRAOplbLBoB71FZ+R6Nec4tIj6WO1slgO9KKX8wM07mFotFwDtU1mAa8yyef4lvv8RDJD7gr+XpXwAzTuYWi0TAs1fWYBoz42ee/Xf23S0TQOJDHqWUH5kZJ3OLO0fAM1fWYBozo0fET2URSwWQ+KBH2SQCnrWyBtOYGT0WOn5aLoDEhz3K4hHwjJU1mMbM6LHY8dOSASQ+8FEWjYBnq6zBNGZGjwWPn5YNIPGhj7JYBDxTZQ2mMTN6LHr8tHQAiQ9+lEUi4FkqazCNmdFj4eOn5QNIfPij3DkCnqGyBtOYGT0WP37aIoDEAY5ypwj43ZU1mMbM6LHB8dM2ASQOcZRvHAG/s7IG05gZPTY5ftoqgMRBjvKNIuB3VdZgGjOjx0bHT9sFkDjMUb5yBPyOyhpMY2b02Oz4acsAEgc6yleKgJ9dWYNpzIweGx4/bRtA4lBHeeMI+JmVNZjGzOix6fHT1gEkDnaUN4qAn1VZg2nMjB4bHz9tH0DicEf5wgj4GZU1mMbM6LH58dMlAkgc8CivjIA/W1mDacyMHhc4frpMAIlDHuWFETBpMI2Z0eMix0/BXMorIkiNmdHjQsdPlwsgvTCCWT0udvx0yQDSG0fQ44LHT5cNIL1RBD0uevx06QDSF0bQ48LHT5cPIL0ygh4XP36SCCC9MIIeAsdPMgGkyQh6iBw/SQWQnomgh9Dxk1wA6X8i6CF2/CQZQCKC/N+/90z6wPFPthzZAOyJAxDnAMQ5AHEOQJwDEOcAxDkAcQ5AnAMQ5wDEOQBxDkCcAxDnAMQ5AHEOQJwDEOcAxDkAcQ5AnAMQ5wDEOQBxDkCcAxDnAMQ5AHEOQJwDEOcAxDkAcQ5AnAMQ5wDEOQBxDkCcAxDnAMQ5AHEOQJwDEOcAxDkAcQ5AnAMQ5wDE/Q2n8z6QqD+BxAAAAAt0RVh0eXRtLWljb24AdjRXuh1oAAAAAElFTkSuQmCC",
	["keyboard_arrow_up"] = "iVBORw0KGgoAAAANSUhEUgAAAIAAAACACAYAAADDPmHLAAAD4UlEQVR4nO2c0W0dNxRE7+2AJaSDbCqItgOrAruDlJCUkBLICqIOViVsOkgqsDqQjyETsA0bomVJb5czBxjMl94jOQeCvpRhpLEA4lgAcSyAOBZAHAsgjgUQxwKIYwHEsQDiWABxLIA4FkAcCyCOBRDHAohjAcSxAOJYAHEsgDgWQBwLII4FEMcCiGMBxLEA4lgAcSyAOBZAHAsgjgUQxwKIYwHEsQDiWABxLIA4FkAcCyCOBRDHAohjAcSxAOJYAHEsgDiyAtzf37+lruKB28xstBxJpGD4Qv1DruJLbiPiGhHuaBmkBPg0/kYW8i12sqaQBDICDIzf2cmaIhJICPAD43d2sqaABNML8ITxOztZc3IJphbgJ8bv7GTNiSWYVoBnGL+zkzUnlWBKAZ5x/M5O1pxQgukEeIHxOztZczIJphLgCeM38pG3ZISdrDmRBEmm4CnjZ+a7AH62hqgEUwjAgIXayEJGaPlp/A6fUUNQgtMLwHCF2shCRmj51fgdPquGmASnFoDBCrWRhYzQ8jvjd/jMGkISnFYAhirURhYyQstHxu/w2TVEJDilAAxUqI0sZISWg+N3+I4aAhKcTgCGKdRGFjJCyx8cv8N31ZhcglMJwCCF2shCRmj5xPE7fGeNiSU4jQAMUaiNLGSElj85fofvrjGpBKcQgAEKtZGFjNDymcbvcIYaE0pweAF4+EJtZCEjtHzm8TucpcZkEhxaAB68UBtZyAgtX2j8DmeqMZEEhxWAhy7URhYyQssXHr/D2WpMIsEhBeCBC7WRhYzQ8pXG73DGGhNIcDgBeNhCbWQhI7R85fE7nLXGySU4lAA8aKE2spARWl5o/A5nrnFiCQ4jAA9ZqI0sZISWFx6/w9lrnFSCIwnwN/UHGaHlQcbvcP4a4xLccP5r+uIcQgAer1DvyQgtDzZ+h3vUGJfgN+6x0xflKAJcxcOv/8doedDxO9ylxpgE19zlhr4oRxGgUI/9Bmh58PE73KfG4xKsmXkbF+YQAnyER7uNiN/Jt2h5kvE73KfG9yX4l/ss9MU5kgC/BH8ckV/J57Q82fgd7vRXRPxJPud/8oY77fTFSXIYeLBCvYuHf95wR254qBv6tHCnhXpDCvkvIip3uqMPwaEEMK+PBRDHAohjAcSxAOJYAHEsgDgWQBwLII4FEMcCiGMBxLEA4lgAcSyAOBZAHAsgjgUQxwKIYwHEsQDiWABxLIA4FkAcCyCOBRDHAohjAcSxAOJYAHEsgDgWQBwLII4FEMcCiGMBxLEA4lgAcSyAOBZAHAsgjgUQxwKIYwHEsQDiWABxLIA4FkAcCyDOB3aORpD1Y8bUAAAAC3RFWHR5dG0taWNvbgB2NFe6HWgAAAAASUVORK5CYII=",
	["library_music"] = "iVBORw0KGgoAAAANSUhEUgAAAIAAAACACAYAAADDPmHLAAAG3klEQVR4nO2dgVFbRxRF71ZguQLkCiIqsFRBSAWBCqCDiAqCKzCuwLgCPyqwOrCowHIF5PwBZhzDSk9f+1ey952ZO88zidi77x8zGDBOCpomBGicEKBxQoDGCQEaJwRonBCgcUKAxgkBGicEaJyDEOD+/n4s6YgEfu5SSkvtyN4E4KGPGP+QU0ndr4PtWZFrSZcppe7XW7MXAXj4U0nvyVhBCZaSzlJKpi1JpCqPD/8zCcozS1tKUFUAHv6I8YWMFQzBUtIxEqyYLhKpBgJcMc5JMBzvEOCC6aK2AN8YIxIMxxIB3jBdJFIFHv5Y0lcSDM9rJFgxN1JTgKnWf/D3nSxIsJkJeUVyzJLzg8FDEuA2pTRVsBF2aZLekhyzFAL8vrBLUwjQLuzSFAK0C7s0hQDtwi5NIUC7sEtTCNAu7NK0TwEoMNbD1++/c9CCuRFeM1UIUAR2adqHABw8YrwnJ+SJpaS/OHDBzMJrpwoBisAuTXsS4CPjhPzMirxJaz79yGunCgGKwC5NtQXg0LHWfy7/MqU0VwZeP9UvLAD9zxkXZKx+LCVdc8dL5k7QxbQHAaZa/wA/pJROlcHx+tt0oALQfa6Hb18rwTvu2YnUG/qYDlCA27TmAe76+n1B7xHjGynJMXddMHtBJ1MIUAdH7z6cpZSu1RM6mUKAOjh69+EshQDPuE1rXr8vHL378Cbt8D39dDKFAHVw9N6Wy7TmT0se6GQKAerg6O3h6budrrjjDXMn6GQKAeqQ601X9+5KQydTCFCHXG+6undXGjqZQoA65HrT1b270tDJFALUIdebru7dlYZOphCgDrnedHXvrjR0MoUAdcj1pqt7d6WhkykEqEOuN13duysNnUwhQB1yvenq3l1p6GQKAeqQ601X9+5KQydTCFCHXG+6undXGjqZQoA65HrT1b270tDJFALUIdebru7dlYZOphCgDrnedHXvrjR0MoUAdcj1pqt7d6WhkykEqEOuN13duysNnUwhQB1yvenq3l1p6GQKAeqQ601X9+5KQydTCFCHXG+6undXGjqZQoA65HrT1b270tDJFALUIdebru7dlYZOphCgDrnedHXvrjR0MoUA/aDHW8YJmZCxHtKx1ENM0ie6LJjd/z/VC73574mxF+hkCgG24/H8f8mEeDBJl6TjWW+6JsZe4C6mEMAPZ79nnKofJmmqn6Cre3el4T6mEGAznDlidGdOSFHo6t5dabiXKQTYDGd+ZJyQ4tDVvbvScC9TCLAezpur3A91eAZd3bsrDXczhQB5OGush3+ZZEQGga7u3ZWG+5lCgDycdS3pbzIYdHXvrjTczxQC5OGsb4zBfvd30NW9u9JwP1MI8DKcM2F8IYNCV/fuSsMdTSHAy3DOXAN+8PcEXd27Kw13NIUAL8M5c4UAsxQCDAtd3bsrDXc0hQAvwzlzDS/Ad7qOmHuBO5pCgJfhnLmGF+A2FejaF+5oCgFehnNOGB/JkHxIa34s7tBwR1MIkIez7hlDcpZ2+EGPu8L1TCFAHs66YfxJhuI1XVfMvcD9TCFAHsdZu3CZdvxBj7vC/UwhwHo474ZR+r1A9wMfx/RcMfcGdzOFAOvhvBFjQY5IKWbJudgh4W6mEGAznDlhmNb/Q8teztIeP/D7Ee5lCgF8cO6uEnTv9i/odq0DgTuZQgA/nN1JcEXekm24Jd3DXzAPBu5jWn+XWQoBnkOHU/FAyR9kHbfkij43zIODe5hCgP7QZayHb/Ue6/8siNFjxTxY6G8KAdqFXZpCgHZhl6YQoF3YpSkEaBd2aQoB2oVdmkKAdmGXphCgXdilKQRoF3ZpCgHahV2afkMBus++LUiwmQkZkRyzdIACjCV9JcHwuL9lrZoAHbyNrtQrEgzHXUppLCeJuODhTbW7AFeMcxIMxzuewwXTRW0BRowFOSJBee7IhOewYrpIxAUPb6odBehwvJ2gP7Pk/ODvieoCdDy+rWvFe4JS3JFT9m/akkRcPD60zyTHbXIK0MHbGzHmevgpXkck2J47ckPm7H7F3JpEXPDApioowI/wtkeMCQn8LNj3irkTByFAsD9CgMYJARonBGicEKBxQoDGCQEap6QA3Z9JFyTYnqUe0n0hZ8WsxjYCjBVfzx+a7uHPUsW/jOoWoAMJVoxXJBiO7jN8x8wqbCvAFeOcBMNyjAQL5uBsK8CIsSBHJBiOWerxlb0+bCVABxJMtf6DwWB33qSUlqrA1gJ0PEpwrXhPMASfePgnzCr0EqADCUaMueLr+SX5RE4RYMWsQm8BfuRRhgkJ+rPkwS9VmSICBL8uIUDjhACNEwI0TgjQOCFA44QAjRMCNE4I0DghQOP8B9INIts3Pf/kAAAAC3RFWHR5dG0taWNvbgB2NFe6HWgAAAAASUVORK5CYII=",
	["lyrics"] = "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",
	["menu"] = "iVBORw0KGgoAAAANSUhEUgAAAIAAAACACAYAAADDPmHLAAAClElEQVR4nO3bUc3iUBRF4YMCigMkgAMcgJQZJSAFHOBgRgIOKAqY3QQF7eX+maz1JTtHQNdj76qEZgBwBgBnAHAGAGcAcAYAZwBwBgBnAHAGAGcAcAYAZwBwBgBnAHAGAGcAcAYAZwBwBgBnAHAGAGcAcAYAZwBwBgBnAHAGAGcAcAYAZwBwTQJ4v9/bqjpnh6oaMn3PmN2r6vdqtXrUQosD+Hz8P9mQqZ8x2y+NoEUA15xjpv5uCeCUO1uLAJ45Q6b+xgSwyZ2tRQBjzjpTf68EMOTO1iKAa84xU3+3BHDKna1FANuq+putM/XzynYJ4FELLA5g8ongkh3KEL5t+vD3qvq19ONPmgSg/5cBwBkAnAHAGQCcAcAZAJwBwBkAnAHAGQCcAcAZAJwBwBkAnAHAGQCcAcAZAJwBwDUJ4PNT6Dk7lI9Evm3M7uXbQLwx2y+NoEUA15xjpv5uCeCUO1uLAJ45Q6b+xgSwyZ2tRQBjzjpTf68EMOTO1iKAa84xU3+3BHDKna1FANvybeBPeGW7BPCoBRYHMPlEcMkOZQjfNn34e/k2UC0YAJwBwBkAnAHAGQCcAcAZAJwBwBkAnAHAGQCcAcAZAJwBwBkAnAHAGQCcAcAZAFyTAD4/hZ6zQ/lI5NvG7F6+DcQbs/3SCFoEcM05ZurvlgBOubO1COCZM2Tqb0wAm9zZWgQw5qwz9fdKAEPubC0CuOYcM/V3SwCn3NlaBLAt3wb+hFe2SwCPWmBxAJNPBJfsUIbwbdOHv5dvA9WCAcAZAJwBwBkAnAHAGQCcAcAZAJwBwBkAnAHAGQCcAcAZAJwBwBkAnAHAGQCcAcAZAJwBwBkAnAHAGQCcAcAZAJwBwBkAnAHAGQCcAcD9A0fRioHicvUzAAAAC3RFWHR5dG0taWNvbgB2NFe6HWgAAAAASUVORK5CYII=",
	["more_vert"] = "iVBORw0KGgoAAAANSUhEUgAAAIAAAACACAYAAADDPmHLAAADeElEQVR4nO3dbVEjQRSF4XsVEBTsoGCDAiYOwAE4IAoICoiDxQFxQFBAVsEOCggKsqdr9oslpGb+9nueqltXQL9FwlRNJ8PQHACcA4BzAHAOAM4BwDkAOAcA5wDgHACcA4BzAHAOAM4BwDkAOAcA5wDgHACcA4BzAHAOAA4ZwG63ayLiTDPVFBvNU2Z2AYMLQId/o7WI/RaK4FYbIzUYOvxHrTYOWyuCmTZCahB0+Ndad5oh5opgqV09UgCvWhPNEFsFcKxdPUQAOvyp1rNmjFNFsNGuGiWAc60HzRizzFxH5SgBtBFRvgCOMUsHUAcFMNF61YxxrAC22lVDBFAognX0D3+GeMrMNgBIATTRP/E70hzypmkUwFa7epgACkUw1Vppvmj2edGc6/A32gipQVEEE62lZqr5qim+a9bRPwreamPgArD3HACcA4BzAHAOAM4BwDkAOAcA5wDgHACcA4BzAHAOAM4BwDkAOAcA5wDgHACcA4BzAHAOAM4BwDkAOGwAu/5NoT/vBSTwfqACF4AOvo2Ib5om3usi4ioBbwT/KzUYOvxFRNxoDpkrgqU2AiYAHX4bw+8ImCXkLwEpgB9aTQzTKYAT7eqlpno6/CYiSgBjnCTgiyElgHOtB80YswR8DDiAz10ogJV21SgBNOGPgL0QARSKoIvPbwb530tmNgGQGgQF0Ib/DfwAE0ChCK617jSHXGXmfUCgAigUQRsR9/Hx4+BFc6nDXwdIapAUQhP9RVFbTaeD7wIIG4D1HACcA4BzAHAOAM4BwDkAOAcA5wDgHACcA4BzAHAOAM4BwDkAOAcA5wDgHACcA4BzAHAOAM4BwDkAOFwAu/7Ho8vbQdNfU3TR/3j0PP3j0fXS4U+1HjRN7NdF/1r4RhshNQg6/CYinjUTzSFbzUlC/hKQAnjUamOYlQK40K4eIgAd/kTrVTPGsSLYaleNEkAbw+8G+G2WgDeFKQFcRn876BgXCmClXTVKAFOtZ80Ypwpgo101RACFIthqHWmGeNPhT7SrRwrgWutOM8RcASy1q4cJoFAE64g40xzylJltQKACKBTBIj6/Mfw2MxcBggugUARN9A+Fpppio1nr8LuAQQZgfzkAOAcA5wDgHACcA4BzAHAOAM4BwDkAOAcA5wDgHACcA4BzAHAOAM4BwDkAOAcA5wDgHADcT5jR1YF5Y+ziAAAAC3RFWHR5dG0taWNvbgB2NFe6HWgAAAAASUVORK5CYII=",
	["music_note"] = "iVBORw0KGgoAAAANSUhEUgAAAIAAAACACAYAAADDPmHLAAAD1klEQVR4nO3d4VETURTF8XsrMFbgdmA6YFOBsQK2A7QC9nWQDowVECogVJBQgdhBqCCeR2TUGTUzwNt3s+f8Zu5cPzGj9x8mBCFuQk0BkFMA5BQAOQVATgGQUwDkFAA5BUBOAZBTAOQUADkFQE4BkFMA5BQAOQXw036/v8SaY6aYkraYlbsn7OocQw/Hv8FqbVhrRDDDrsox1HD8OdYVpoaZu6+tIgWw3/dmdompIbl7bxUpAAXATQGQUwDkFAA5BUBOAZBTAOQUADkFQE4BkFMA5CoHMHN9M6iuigFc4/j5O5FVKYDhA7jD5P8Q0lsACuB4AMmDHKsEBaAAuCkAcgqAnAIgpwDIKQByCoCcAiCnAMgpAHIKgJwCIKcAyCkAcgqAnAIgpwDIKQByCoCcAiCnAMgpAHIKgJwCIKcAyCkAcgqAnAIgpwDIKQByCoCcAiCnAMgpAHIKgJwCIKcAThQO15jZGSb/rr0JJmvtl7Ud3Nvhz/n38u2w/4CP05sCOA041gTrHNPZ897gcW1mCxz0GvsRPmZvCiA+HOocqzezxl7u3sw+47ArfNzeFEBcOFB+pOc3dmzs9S0wjrnA/EtyBVAHjj/H+oKZYGpJrgCGh+N3djh+bckVwLACHT9LrgCGg+NPsTaYKJIrgGHg+I0djj/BRJFcAQwDAVxhzTGRJFcA5eH4rZndYKJJrgDKQwD5+K3Fk1wBlIXjT7E2mIiSK4CyEMAC6wITUXIFUBYC2GBNMRElVwDl4PiNmX3DRJVcAZSDAFqL+ez/SXIFUA4C6CzOy75/k1wBlIMAevv/9+NrS64AylEAdSmA4z4igBX2KCmA42Ze+R2+S4oQQGexnwTOXAGUgwBaC/xlII5f/d+opOp/OQTQWNwXgr67e2Mj5pjqEMEW6z0mmq/u3tmIRQlggXWBiWbUXwFkUQKYYm0w0bxFADvs0QoRQIYI1nb4Wb8oko/4BaAnkQJoLc5XAw+YBgGM+tGfhQkgQwQrrA+Y2pITPPqzaAE0ZrbFvMHUcodpEcAOe/RCBZAhginWBlPDA6ZhOX4WLoAMEXQ2/MvD+fgtjr/FphEygGzgCPLxOxx/hU0lbAAZIphjLa3sc4I7TD7+FptO6AAyRDDFWlqZl4pvMXMcf4dNyTEnASF0dvgVMe8wL5Uf9Z9w+LWRO5kAMkQwwersMM/5jHCLWeLwS5NHjjlJiKExPGs3fArHTDDZGSZ7wGwx2b2ZrTBrHH6HLb852QDkdSgAcgqAnAIgpwDIKQByCoCcAiCnAMgpAHIKgJwCIKcAyCkAcgqAnAIg9wPbJwOflviV6QAAAAt0RVh0eXRtLWljb24AdjRXuh1oAAAAAElFTkSuQmCC",
	["notch"] = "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" .. "E28BQF8FLJUSzV3aJlhfBZw9e1YeAQAwO8nJycHS/4V2vx/Lo2MSACxf+g+JqwCgJAQky7S0srLyCXkN8PgXX3zBbwUAAGZFe/3rL/1J+f+3O3fu3CWPdPOPqxNl3AUAJSEgVaassrKyXw8NDd3X2dnJR4EAgBnRj/7y8vKMRYsWfdjQ0PAreRQ37/0ni8sAoCQEZAUCgV88//zzr3399dfZ8md5CgDAXybv+o0FCxZ0v/TSS0/Jn+Pqvf9kcRsA1OQQ0N/fn93b2ytPAQD4KT35L168WEfcb/4qrgOAkhBQ6PP5ihobG1/QSgCvAwAAU+nmr2V/PfmXlpa+WF5e3iqbf5v8VdyyQwDQmwEFUgn4a60EEAIAAJNN3vwvnPz/Tx5rt7+43ijiPgCoCyEgU0JA8HXA2NhYdk9PD1cEAcDm9KpfVlaWMX/+/NDmH9dl/8lsEQBCJAgEvwnYunXrxpMnT67p7+83aBYEAPakTX7kfb+Rmpr6+5qamu122vyVrQKAkhCQLlNmdXV1SWtr68Zvvvlm7tDQkMEPCAGAPTgcDr3iZ9x4441nioqKttfW1u6Vx30JCQnDMtuG7QKAkhCQLFOO3+9fUl9fv3F0dPS+U6dOGRoEaBoEAPFJm/voxr9w4UL9db8PKyoqthcXF58wDOO4bP5nZbYVWwYAJSFAvwtIk5Hh9XqXHzx4cOO3336bffr0aUPDwNjYGB8KAoDF6Qd+8n4/uOnPmzfPuOGGG7ofeOCB7R6Pp1n+ekDGiGz+tvyfvW0DQIgEgSSZlhiGkeLz+XL2799fpt8HyNqQQBB8NXD+/PlgZeD777+XpwAAs7ruuuuCJ/05c+YES/2y4RvXXHPNmZtuuunDVatWNZSXlx+Xf+2kjAHZ+G1d8k2QAXEhCKTLSJUxR6sCHR0dyyUMLJe18d1336X/8MMPWjEAAJjUtddeO3L99dcPy8n/tJT5u/Pz85svnPYnZIzKGLb7xh9CAJiGhAGHTJMHAMB6xkNDNn2dMQkBYIYkFCTLNEcGAMC8zstmf1Zm/AwCAAAANkQAAADAhggAAADYEAEAAAAbIgAAAGBDBAAAAGyIAAAAgA0RAAAAsCECAAAANkQAAADAhggAAADYEAEAAAAbIgAAAGBDBAAAAGzo/wFtgcNET/5csAAAAAt0RVh0eXRtLWljb24AdjRXuh1oAAAAAElFTkSuQmCC",
	["notch_shoulder_left"] = "iVBORw0KGgoAAAANSUhEUgAAACAAAAAgCAYAAABzenr0AAABB0lEQVR4nOXVwVHDMBRF0ZcKUAdxB3YHpAQ6IB3EHaAOoAMohQ5wB9CJuR/LjDMsrCSW/oI78+Zvz8Ia77RoHMeDpjrWaLr3rFg7tlqCPaTt2WZlAZaBaSRFTZg7dlMXA+aABE6fdjXkasBcgkRJJ3ZxNwPmgHScN0kty24zgAUicF7YI8tqU8AckKOkV7ZaEYCViygGsHIQRQHWGqI4wAJhH+aJ/akKwAIxcFp2Vk1AI+mTnVUNYIGIkp7Yb7UBgTOwPfupKsACcdTiVXgAAudL6Q9aHWCBiErfghegUXoRLgALxMBpPQE959kT0HE+3AAWiNEb8O4NiN6A3htw+PeA4Aqw3AHf6plz76qmEGEAAAALdEVYdHl0bS1pY29uAHY0V7odaAAAAABJRU5ErkJggg==",
	["notch_shoulder_right"] = "iVBORw0KGgoAAAANSUhEUgAAACAAAAAgCAYAAABzenr0AAABF0lEQVR4nO2U7Y2CQBRF3+tgS1g7cDuwlJ0O2A6gA7YD7cASsAPsQDvACvS86CSE+DXAzPzxJDd3/t1DGNAzSFx2pCUHubaoaiM3YggcyZasGWrpp8wlcCJbUjJ6kACmCthwbWG4o4OZIlCR0cOeMQJ78stwS08mVGBDCsY7ehZCBJyqrmVm3hVwGmHceEfAaaRx45WA04jjxjOBf8YLOiqPBPaML+noPBJYaOAvdSz3BCpVLSURQ4EjWSLQ0UkYCjiNfOuH9AVO5BuBZE9v9AUqTfjuPX2BhSa6+X28QLLvfogX+EOgppPjBX4QaOnkmEDH+BfnLJhAg8BKMmECJQKlZMIECgRqzlkwgRUCjWQivwDJykfgAk70mSGJsDExAAAAC3RFWHR5dG0taWNvbgB2NFe6HWgAAAAASUVORK5CYII=",
	["pause"] = "iVBORw0KGgoAAAANSUhEUgAAAIAAAACACAYAAADDPmHLAAAFSElEQVR4nO2d0Y2bZRBFv6kAU0G8lWSnArwVJKkgSyVsKmBTQUwFbEqgApYKcCoYjhVF4gWyCXfyG8090qf7eufq2PKbY5nRWIDhWIDhWIDhWIDhWIDhWIDhWIDhWIDhWIDhWIDhWIDhWIDhWIDhWIDhWIDhWIDhWIDhWIDhWIDhWIDhWIDhWIDhWIDhWIDhWIDhXKQAVbVfaz3j/SsR8Z7YHPo+Jz7HHxHxuC6M4F0EjLgjfuIdeDveU3lca90x7hvym0Hf18Qtb7+ezol35P1I3xO5OcHbHMY8ED/zdryv5WGt9SqaP2V03a+PXa/X13PivYqII7kpmwvAoAfiHU/BiXcVTZ8uuu6I33nnVHBD1yO5GZsK0DDomSOj3pBy6HsW9cBTceJdRZOwT2FrAe7XWi94auSfLLoeiLMAat5GxMu1EVsL8Cex46l5w6i3pAy63hGveWpOdP2e3ITNBGDQ/fr49d/B+4i4XkLo+7DWes7r4Cqaf7z+E1sKcL3W+pXXAoNKb6NvEV1kRDysDZCO9CWw5/WyAJ/IsABaGFR6G32L6CLDAmhhUOlt9C2iiwwLoIVBpbfRt4guMiyAFgaV3kbfIrrIsABaGFR6G32L6CLDAmhhUOlt9C2iiwwLoIVBpbfRt4guMiyAFgaV3kbfIrrIsABaGFR6G32L6CLDAmhhUOlt9C2iiwwLoIVBpbfRt4guMiyAFgaV3kbfIrrIsABaGFR6G32L6CLDAmhhUOlt9C2iiwwLoIVBpbfRt4guMiyAFgaV3kbfIrrIsABaGFR6G32L6CLDAmhhUOlt9C2iiwwLoIVBpbfRt4guMiyAFgaV3kbfIrrIsABaGFR6G32L6CLDAmhhUOlt9C2iiwwLoIVBpbfRt4guMiyAFgaV3kbfIrrIsABaGFR6G32L6CLDAmhhUOlt9C2iiwwLoIVBpbfRt4guMiyAFgaV3kbfIrrIsABaGFR6G32L6CLDAmhhUOlt9C2iiwwLoIVBpbfRt4guMiyAFgaV3kbfIrrIsABaGFR6G32L6CLDAmhhUOlt9C2iiwwLoIVBpbfRt4guMiyAFgaV3kbfIrrIsABaGFR6G32L6CLDAmhhUOlt9C2iiwwLoIVBpbfRt4guMiyAFgaV3kbfIrrIsABaGFR6G32L6CLDAmhhUOlt9C2iiwwLoIVBpbfRt4guMiyAFgaV3kbfIrrIsABaGFR6G32L6CLDAmhhUOlt9C2iiwwLoIVBpbfRt4guMiyAFgaV3kbfIrrIsABaGFR6G32L6CLDAmhhUOlt9C2iiwwLoIVBpbfRt4guMiyAFgaV3kbfIrrIsABaGFR6G32L6CLDAmhhUOlt9C2iiwwLoIVBpbfRt4guMiyAFgaV3kbfIrrIsABaGFR6G32L6CLDAmhhUOlt9C2ii4yBAuyX/zz6E1cx7c+jzzDqifiOp+b/9PfxH+i6IzdhawHu11oveGpuGPVIyqDrgXjHU/M2Il6ujdhagB3xuLTfAr8w6IGUQ98j8QNPxQfenr4nchM2FeAMox6IdzwFrYPSdUc8Lp2wN3Q9kpuxuQBnGPZA3K//Nux73ksGfVyN0HW/PnZ9zvtazqKeux7JTQneRcCwO+KOd+B9iQi/8e4Z8478ZtD3lji/Z7yn8oF35N3S90RuzsUI8HcYd7/W2q/PwIgP6wKg7/X6PI/0fVwXRvDMYCzAcCzAcCzAcCzAcCzAcCzAcCzAcCzAcCzAcCzAcCzAcCzAcCzAcCzAcCzAcCzAcCzAcCzAcCzAcCzAcCzAcCzAcCzAcCzAcCzAcP4Cn1LInzZRNtMAAAALdEVYdHl0bS1pY29uAHY0V7odaAAAAABJRU5ErkJggg==",
	["play_arrow"] = "iVBORw0KGgoAAAANSUhEUgAAAIAAAACACAYAAADDPmHLAAAD8klEQVR4nO3aAVXbYBTF8fcczMHmAOYACcxB64A5SBy0DkDBigJSBQsKljpIFbD7TtYBW4G20CYv9/7OuecT8P0TWsBNqCkAcgqAnAIgpwDIKQByCoCcAiCnAMgpAHIKgJwCIKcAyCkAcgqAnAIgpwDIKQByCoCcAiCnAMgpAHIKgJwCIKcAyCkAcgqAnAIgpwDIpQzg4eHhHMcZ1mJLd49TDpAqAFz8Jxw/sAt71GIFIpjjlD1lC+AOx4VtV5nZd4RQ45QdpQkAl//FzH5hb4m3QYlTduBYCgjgwszusF00ZjZ198rkVWMNYGOGla4PiS8aewChse6zwQKn/IMhgI0IYOp6GzzDFECIy48PifrK+AdbABuVdW+DxsixBrARb4MSJy3HUjhSAKHGpk76CyQF8GiGlU72IVEBPNdY9zaojIQC2G6BTZ3gbaAAXhaXf4UIbnCOlmMp9BDARmXd26CxEVIAu4m3wQwRlDhHxbEUeg5go8amPqKvjArgMIWZzRFCizM1BXC4xrq3QWWJKYD3u7buz80p3wYK4GPE5U894f8cKICPVVkXQmNJKICP12LxV8YU/3OgAI6nxqY+8K+MCuD44m1Q4hwkx1JIHEBorHsbVDYwCuC0ZljpA/rKqABOLy5/6gP5yqgA+hMBxC+QGuuRAuhXi0UE19YTBTAMXxFBjfPkFMAw3CKAS5wnpwCGYenuF9YDBTAMS1cArxt5AN8QwALnySmA/pXuXlhPFEB/VtgEl19ZjxxLYWQBlFj8l3GLs1eOpTCSAO6xeOprnIOgAE5jjRW4+BnOQVEAx7fEJrj8xgbIsRQSBhBPfVz8AudgKYDjuMGucPktzkFzLIUkAayweOorS8KxFBIEMMcKXP7gn/qnFMD73WMTXHyNMx0FcLg1NsPFF5aYAjjMEounvrHkHEthIAHEU3+Fi7+2kVAAu7vF4qlvcY6GAnjbCouLr2yEHEuhpwDmWIHLH9VT/5QC2O4ei5/1lY2cAvhf6cm/2u1DATxaYhNcfmNEHEvhiAGssQIXP8NJhz2AW2yCy29xUmINYIXFh7wFTmqOpfCBAcyxApff4qTHFMAKm+DiK5O/HEvhnQGUTvTVbh9jD2CJxc/6Gqds4VgKewawxgpc/AynvCJTAOc4fmJvucXiqW9M3pQmgIAIahxn2DZrbIKLX+CUHWUL4BzHAvuMPXWDxVPf4pQ9OJYKIviE4xL7Yp0FLr7GKQdwTIgpAHIKgJwCIKcAyCkAcgqAnAIgpwDIKQByCoCcAiCnAMgpAHIKgJwCIKcAyCkAcgqAnAIgpwDIKQByCoCcAiCnAMgpAHIKgJwCIKcAyCkAcr8BTiuSkCDFoisAAAALdEVYdHl0bS1pY29uAHY0V7odaAAAAABJRU5ErkJggg==",
	["playlist_add"] = "iVBORw0KGgoAAAANSUhEUgAAAIAAAACACAYAAADDPmHLAAADmElEQVR4nO3c3XHaUBRF4XMrQKkgKgF3IFeAW6CC4A7iCoI7SAlyBYEKIB3QgXEFzlLgIRl+rEHCXNj7mzlznuJIV2tiJ1acwqQ5AHEOQJwDEOcAxDkAcQ5AnAMQ5wDEOQBxDkCcAxDnAMQ5AHEOQJwDEOcAxDkAcQ5AnAMQ5wDEOQBxDkCcAxDnAMQ5AHEOQJwDEOcAxDkAcQ5AnAMQ10sA7+/vZUT8YKqIKJhbtWTqlNIT+yYkppPtw18wBaNiRgT37KuXmE4IoGaNGDXjlNLPuHJ9BPDKKhg1zwQwYV+1PgJYswaMGgfQIICaNWLUjJM/BfwNoIzNV8cDRsU8pVTFDegcQGMbwZSp4rZD+M00fw38HjeilwDsejkAcQ5AnAMQ5wDEOQBxDkCcAxDnAMQ5AHEOQJwDEOcAxDmAM+M7pQXrG1NGxCo230qeRSYS0xk3WYbfCt7BuQxZv5iC+dcjH2PKvrjEdMJNluG3gvfibJpzGTL73PExluyLSkwn3GTNGjFqxunIK2Gcy5C1YA55Shm8WNJHAK+sglHzzAOcsPfiXKrY/PF/yAu//oF9UX0EsGYNGDXPPMAJey/OpYrjAcxTBu8V9hFAzRoxasbp+KeAKkQCKGPz1fGAUTFPHzw8zqUKhQAa3GwZfiv4P5xJFSoB2C4HIM4BiHMA4hyAOAcgzgGIcwDiHIA4ByDOAYhzAOIcgDgHIE4qAG62jHzeCl4zs9i8ebuKFjK7/lPNYvOWUs1urXMA28NbMAWTkzVzx4Gs4oiMr/9Uj9zzlN1KHwHUrBGToxcO44F9UObXf4o19/yF3UofAbyyCiZHHx5G5td/qvvU8n8f9RHAmjVgcvTGQRTsgzK//lPdp08MoGaNmBy9cBAP7IMyv/5TvDEl971mf6iPAMrI863g5iCGHMQqjsj4+k/1yD1P2a10DqCxPcTmN63i8gfZPPhZREw4iFW0kNn1n2rOTLnnmt1aYuwMiKoKlX8Isl0OQJwDEOcAxDkAcQ5AnAMQ5wDEOQBxDkCcAxDnAMQ5AHEOQJwDEOcAxDkAcQ5AnAMQRwBD1oI55Cm1+Imj5+YAzogIVhHxldnnjgCW7ItyAGdEAEPWLHbfNB6nIz9p/DM5gDMjgoI1YQpmzdQ8/CU7Cw5AnAMQ5wDEOQBxDkCcAxDnAMQ5AHEOQJwDEOcAxDkAcQ5AnAMQ5wDEOQBxDkCcAxDnAMQ5AHEOQNwfraiVkOMCxEwAAAALdEVYdHl0bS1pY29uAHY0V7odaAAAAABJRU5ErkJggg==",
	["playlist_play"] = "iVBORw0KGgoAAAANSUhEUgAAAIAAAACACAYAAADDPmHLAAAEbElEQVR4nO3b0VHjSBSF4dsR4BAcAhvBmgjMZjBkABngCMZkwESwIgMRwZgMTASICNi/C1y7NVWzYKtbkn3OV3XrvsyDpf6xC6NJYdIcgDgHIM4BiHMA4hyAOAcgzgGIcwDiHIA4ByDOAYhzAOIcgDgHIM4BiHMA4hyAOAcgzgGIcwDiHIA4ByDOAYhzAOIcgDgHIM4BiHMA4hyAOAcgzgGIKxLA29vbPCK+M4uImDGnqmPaiFillDbso9c7gI/D/8nMGBUdc5FOIIISATSsJaPmgQAu2UetRAAvrBkjhwB637+x9b4AAuhYZ4wczr/3/Rtb7wsggIa1ZNT4IyAjgHlEbJgzRskfBJCv+6j1DiD7iGDNLOK0Q3hl2oi4PYXDz4oEYMfLAYhzAOIcgDgHIM4BiHMA4hyAOAcgzgGIcwDiHIA4ByDOAYgrEsDHn4O/M4s47cfDOqYNPxX8r4/D/8nMGBUdc5FOIIISATSsJaPmgQAu2UetRAAvrBkjhwB637+x9b4AAuhYZ4wczr/3/Rtb7wsggIa1ZNT4IyAjgHn4qeCj1TuA7COCNbOI0w7BTwXbaXEA4hyAOAcgzgGIcwDiHIA4ByDOAYhzAJXxLek5629mxqz5BnHFnozEWEUE0LCWzE4bEVcppW1MgAOojADaiPiT+a+OuUopNexROYDKfhPATv5IuGGPxgFU9kkA2Yb5ixC2MYIiAXCR85jWU8HbiGiYVUqpY4+Ge9PG/weQ5dd4w2u9j4H1DoALnMd0nwreMBdpxAi4P218HsDOfbyHMNjrLRFAw1oyU5Vv6Jo9Cu5PG18PINswV2mgB05KBPDCmjFT9ZhSWsRIuD9t7BdA1jH5qaM7dlUlAsgv9oyZqsd0fAHsNMxVqviRUCKAhrVkpurYPgJ+tY333xI27OJKBDCP98+tM2Zqnplzbl7HHgX3p41+Aezkj4QVu6jE9MZFzoMvNZhFTCOEZ6Zh8k3r2KPh3rRRJoCsjfd3g2LXlBirqHAAWT78HEEbBTiAyioEsJPf3VbsXhJjFVUMINsw+d1gGwdyAJVVDiDrmKt04F8WHUBlAwSwsyaCG/ZeHEBlAwaQtURwwf6yxFhFAwcQBLDXme71j21/AwfwmPb82tsBVDZgAD+YawLo2F+WGKtogABemXzw93EAB1BZ5QCemG8c/oZ9EAdQWcUA7phbDr9jH8wBVFYhgFfmGwffsHtzAJUVDuCJueTwt1GIA6isYACrlNJtFOYAKisQwCuTf+rbqMABVNYzgEcmH37HriIxVlGPAFapwlv+rxxAZQcE8Mzkn/oNu7rEWEV7BvDA5F/xOvYgHEBlewRww8Gv2YNyAJV9IYAnJv/Ub9iDcwCVfRLAD+aaw+/Yo0iMVfSbAF6ZfPD3MTIHUBkBNKwls/PEXHL425gAB1AZAZyz2nj/H1N3HPw1ezIcgDgHIM4BiHMA4hyAOAcgzgGIcwDiHIA4ByDOAYhzAOIcgDgHIM4BiHMA4hyAOAcg7h/UpGGQB80oUwAAAAt0RVh0eXRtLWljb24AdjRXuh1oAAAAAElFTkSuQmCC",
	["push_pin"] = "iVBORw0KGgoAAAANSUhEUgAAAIAAAACACAYAAADDPmHLAAAECUlEQVR4nO3c0VGTURDF8d0KiB1ABVJCUgFagVqBWIHcCoAKxArECkgHxg7ogFBBPDuQ8Y6DPO2db7+c85vZuY+Zzf5f8hI3oaYAyCkAcgqAnAIgpwDIKQByCoCcAiCnAMgpAHIKgJwCIKcAyCkAcgqAXMkAdrvdsZldYpZmtsDM2drMmruvraByATwf/xdm7of/18oLRlAxgFs8Z5hDc48ATvCW4phSEMADngXmEJ24+70VUjGALZ4jzCE6cQXwOgRwi+cMc2gecfwF3lIqBnBsZhvMEeaQvEcAt3hLKRdAeI7gCrO0eYfwiNlgLnD8tRVUMoCXIIqlmd1hqmvufmEzoQDyNVcA+RTAGAogX3MFkE8BjKEA8jVXAPkUwBgKIF9zBZBPAYyhAPI1VwD5FMAYCiBfcwWQTwGMoQDyNVcA+RTAGAogX3MFkE8BjKEA8jVXAPkUwBgKIF9zBZBPAYyhAPI1VwD5FMAYCiBfcwWQTwGMoQDyNVcA+RTAGAogX3MFkE8BjKEA8jVXAPkUwBgKIF9zBZBPAYyhAPI1VwD5FMAYCiBfcwWQTwGMoQDyNVcA+RTAGAogX3MFkE8BjKEA8jVXAPkUwBgKIF9zBZAPAXzD89Hqiz+HXrn7Fm95swhgRsff22BWPoMIygcww+PvxfFX7r7BW1bpAGZ8/L0tZuWFIygZAA6/wPMDs7TD8Mndb6ygcgE8H/8Oc4o5JOeI4BpvKaUCOODj790ggk94y3BMCQTH37sxsy8IYYt3ciUCIDr+3gaz8gIRTB4A4fH3NpiVTxxBhQBuzOwDhtF3d/9oE6oQwAOeBYbRFgG8wTuZCgHs8NBCAJPeYNIPD7i/ApjQpB8ecH8FMKFJPzzg/hs8bzGMfuP+p3gnUyGAczyXGEZfEMAV3slMHkBABPElfMYwucbxz/FOqkQAARGc4lna+J+EXzGvaZiRtpg1jr/BOznHUEFoOzz/hcNQfSdUywbcXwF0qJYNuL8C6FAtG3B/BdChWjbg/gqgQ7VswP0VQIdq2YD7K4AO1bIB91cAHaplA+6vADpUywbcXwF0qJYNuL8C6FAtG3B/BdChWjbg/gqgQ7VswP0VQIdq2YD7K4AO1bIB91cAHaplA+6vADpUywbcXwF0qJYNuL8C6FAtG3B/BdChWjbg/gqgQ7VswP0VQIdq2YD7K4AO1bIB91cAHaplA+6vADpUywbcXwF0qJYNuL8C6FAtG3B/BdChWjbg/gqgQ7VswP0VQIdq2YD7K4AO1bIB99/iOcK85BH3X+ClwRjALZ4zzEt+IoB3eGkwBnBsT3/TeoTpPWJOEcC9EaELIDxHcIVZ2pO1Pf2f/72RoQxA/lIA5BQAOQVATgGQUwDk/gDEQf6QVytLDwAAAAt0RVh0eXRtLWljb24AdjRXuh1oAAAAAElFTkSuQmCC",
	["queue_music"] = "iVBORw0KGgoAAAANSUhEUgAAAIAAAACACAYAAADDPmHLAAAFd0lEQVR4nO2c0VEbSRRFX0fgyWC1ESAi8BABcgSrDBARrIjAIgJ2I0COgCECyxFYRGARgXymZJf5MHLP9ExrmHdP1a33Y6un3z1gVSETTLhGAjhHAjhHAjhHAjhHAjhHAjhHAjhHAjhHAjhHAjhHAjhHAjhHAjhHAjhHAjhHAjhHAjhHAjhHAjhHAjhHAjhHAjhHAjhHAjhHAjhHAjhHAjhHAjhHAjhHAjhHAjinEwH2+/3EzD6S0swKMlZ2pDKzmxDChpkEe5sxrsiUFKQtmx+55rl2zGiSBeASEzP7TArihR25CAkSsLc7xty6ZUfOea6tRdKFAGvGJfHGJxY9YzaGndV/7570QcVzXTCjCCQJLvONURB3sOhW+2NnlZm9J33xd4j8LtDqAi/hMjvGO+IOltxqf+zsG6MgfXERQqgsglYXeAmXWTMuiTdS/gnYM/rkImQUYGKHd6DviCfOWXJ978awsz4FeOa5CmYUyQLUcJ+Jma1IaeMW4ZlUZrZkyRtmK9hXnwJc82wrZhSdCCCaQf99CFDLWYsZXX6NBDgB9P8nAW5IEzZ1KH9rDQlEZIb+jwpAkdl6yXaQ+AX9SwDP0L8E8Az9SwDP0L8E8Az9SwDP0L8E8Az9SwDP0L8E8Az9SwDP0L8E8Az9j08A7lQwzsjY+UI/O2Zr2NW4BOA+V4yl9fsxpyGxoKNbZivY13gE4C4zxj3xxgd6WjMbw85GJUBl/X7Cdahs6Omc2Rh2tme8Cq+b3EssyQdxl6OXGTP01Gp/rOzoznjZVq/bhuSDuMuGcUa88UxPBbMx7GxUAizN7F/ijVt6WjAbw872jFfhdZN7iaWTg7hPZb7eB3whJT3tmI1hX3vGq/C6nfQSQ2cHcae5Hf6Xa52xsiFb+lkxW8OuxieAiIf+JYBn6F8CeIb+JYBn6F8CeIb+JYBn6F8CeIb+JYBn6F8CeIb+JYBn6F8CeIb+JYBn6F8CeIb+JcBYoMsp4z2ZkZrSfrG1QzakotdPzPrv7Bmvwp/L1ktnB3GnfxjTHzk1lZk9hsjfldcG7lua2R2ZWDw7siJLOwLPHRhZSD6IRRSMe1La8Fixy2tmZ3DfiR2KL60neObkXmJJPoiFrBhXZKh8YJ9rZjLcdcp4IAXpDZ43uZdYkg9iKV8ZExsu/4cQ5pYI95wx7khBeoXnDYwsJB/EYvaMIfMYQigtAa44ZTyQgvQOz5vcSyzJB7Gcyg7vgofKLftcMFvB/QrGA5mSLPC8yb3EknwQC5ox7skQeSZT9rm1lnC/pWX+2DvPm9xLLJ0cxJIWjKUN6xdFP5EFu1wzW8G9CsZXUs9s8MyBkYVOD2JhpQ0EdlhZItxnaZm/+mt49k57OUa2g94iCPCZMSVZof9svWQ76K1B+RM7fPvPDv1n6yXbQW8NBJgx7kl26D9bL9kOemsgwNJO8O9/Df1n6yXbQW8NCeAcCeAcCeAcBFgwPpLcPIUQJpaJQMRvQIDSDj8DyM1jSPzhVRMkwBGQYM/IzU0IYWmZkABHoP8145Lk5BwBNswsSIAjIMDcDh8CycVTCGFiGQlEHAEJ6q/GM5KDi9DBD7GaIAH+AAKUlufN4GPI+ObvJxIgAiRYMa5IXyR/cKUtEiASJFgzLkkfZH3j9xIJEAkCFIz/rFsJ6q/8OeWvmSdBAjQEEVaMK5LKE5lR/oZ5MgIRDUGC0g7fDf4ibbghK8rfMU9KIKIliDA3voVb3Mfin0hlZkuK39pACEQkgggFY0YmdmBKtnb4z6B1KkrfMAdHIMIxEsA5EsA5EsA5EsA5EsA5EsA5EsA5EsA5EsA5EsA5EsA5EsA5EsA5EsA5EsA5EsA5EsA5EsA5EsA5EsA53wHFtOWQTz9sAgAAAAt0RVh0eXRtLWljb24AdjRXuh1oAAAAAElFTkSuQmCC",
	["remove"] = "iVBORw0KGgoAAAANSUhEUgAAAIAAAACACAYAAADDPmHLAAAB10lEQVR4nO3WwW0UQRRF0eoIgAzIBDsDZ8IQiU0mzgATCYRgIhj+LBBsRqxcsnzPkb5eAHXV6mORJoA4AcQJIE4AcQKIE0CcAOIEECeAOAHECSBOAHECiBNAnADiBBAngDgBxAkgTgBxAogTQJwA4gQQJ4A4AcQJIE4AcQKIE0CcAOIEECeAOAHECSBOAHECiBNAnADiBBAngDgBxAkgTgBxAogTQJwA4gQQJ4A4AcQJIE4AcQKIE0CcAOIEECeAOAHECSBuewDn8/lu5vPczeJfT2utr8dxPM5uszWAefzTzP0c132ZCB5mt9gWwDz++5kfc5fluucJ4MPsFjsDuFlrfZvj/26P43haGwjgdbo93mAAl0//z7XWuzmu+zX3cQJ4nn1x2wK4mAhOM/dzXPc2fwL/mAjuZk5zn+b46/vcwzz+4+w2xxxhAogTQJwA4gQQJ4A4AcQJIE4AcQKIE0CcAOIEECeAOAHECSBOAHECiBNAnADiBBAngDgBxAkgTgBxAogTQJwA4gQQJ4A4AcQJIE4AcQKIE0CcAOIEECeAOAHECSBOAHECiBNAnADiBBAngDgBxAkgTgBxAogTQJwA4gQQJ4A4AcQJIE4AcQKIE0CcAOJ+A2cmK4FbeDyHAAAAC3RFWHR5dG0taWNvbgB2NFe6HWgAAAAASUVORK5CYII=",
	["repeat"] = "iVBORw0KGgoAAAANSUhEUgAAAIAAAACACAYAAADDPmHLAAAFcElEQVR4nO2c4XUTVxCFZyrI0oFcQdQBcgUxFWS3gkAFkApwKlhTAXIFrCsIVACpAFOB800EJ4Fg+wnte2+td79z7rk/YWa+Y8nHK7mJppEAjSMBGkcCNI4EaBwJ0DgSoHEkQONIgMaRAI0jARpHAjSOBCjAzc3NY2pjZtfk0t0/2EKQABnh8B01kjPyX14gwe90dZyITCDAOfUb+R4XSDDQVXEiMsDxO+ojuYvqEjgRGUCAjZm9IfdRVQInIgMIsDKz9ySFahI4EZlAgi31C0mhigRORCYQoKMmM/uZpFBcAiciI0uXwInIzJIlcCIKsFQJnIhCLFECJ6IgS5PAiSjMkiRwIiqwFAmciEosQQIn1WABZ9RjsiYbEynMKoGT4nD4jhrJGRH78wwJzumDKS4Ax1+Z2Z+kI+LHOfEZniyqIcAbamPiUJ4gwJY+iKICcPyn1EsiDudBCvCeWpmYgxN/aC8BCHBDicMZ3P3CZqCYANx+Y2mPSIm7GXym4wdLEuDK3TfWEOyko2Ina5LC4DMeP5AAlWAfHRX7WJMUBp/5+IEEqAC76KjYxZqkMHiG4wcSoDDsoaNiD2uSwuCZjh9IgIKwg46KHaxJCoNnPH4gAQrB/B0V869JCoNnPn4gAQrA7B0Vs69JCoMXOH4gATLD3B0Vc69JCoMXOn4gATLCzB0VM69JCoMXPH4gATLCzK+pM5LC4IWPH0iATDDvytI/HDp4heMHEiATCfN+YfBKxw8kQCaYt6M+krsYvOLxAwmQEWa+MLNfyfcYvPLxAwmQEWaOnwIX9v/vCBh8AccPJEABPs++sd3XxG2Z84MtBAnQOEsS4JW79yaKUlKAld39e/EzBDinRUGKCRAgwZb69g1R8ImsEOCaFgUpLUBHXdjXErwjPcd/S4vCFBXgC4iwMrOV8a5Yh6+LE9EwEqBxJEDjSIDGkQCNIwEaRwI0jgRoHAnQOBKgcSRA40iAxpEAleEPY2vqJ/KXV3hUTAJU4vPhRxL9hS0ZvOBzERKgAhy/o96T6G/ZIsATuggSoAII8MLMnpPbOPFCLwcSoAIIcGG3f2AkOHX3yQogASqAAJPtvib/Nk69RQFYzMp2zwvGa+PEEq7oo4M5J5MAX8NSnlMv7Gu2ZPCC74pLwKyTSYB/YSEj1dv3eeVH9oER5p1MAuxgGSPV2908YiFH81OAmSeTAP8sYqR6u59TL7SQEjD3ZK0LwBJGqrc0TrzQ78UlYPbJWhaABYxUb2lcsowz+mhg/slaFYDhR6q3NN6RDcu4po8GdjBZiwIw+Ej1lsZRHj9gD5O1JgBDj1RvaRzt8QN2MVlLAjDwSPWWxlEfP2Afk7UiAMOOVG9pHP3xA3YyWQsCMOhI9ZZGE8cP2Mtkxy4AQ45Ub2k0c/yA3Ux2zAIw4Ej1lkZTxw/Yz2THKgDDjVRvaTR3/IAdTXaMAjDYSPUmDuXUH5oAHP8p9ZKIA+H4s93lPmb5hzj+ynZPuYrDecf913QR5hLgjHpNxOE8Q4BzuggSYFlceeHvS55LgJXpJeBQPpE1AnywgswiQIAEve0+6iT255L0HP+aLspsAgSSYC+uyFsycfgtXQUns7KnBG/JqVcwX+yYXYBAEjwcsggQSIKHQTYBAkmwfLIKEEiCZZNdgEASLJciAgSSYJkUEyCQBMujqACBJFgWxQUI9pRgiwBPaJGBKgIEe0rwCAn0UyAD1QQI9pDg1As9ItUaVQUIUiTg+NX/n8fKIhZ7jwR/cP+ntMjAIgQIbpHgkvQIcE2LDCxGgAAJVmZ2RjoycfjJRFYWJYAojwRoHAnQOBKgcSRA40iAxpEAjSMBGkcCNI4EaBwJ0DgSoHH+Btymh5+WoXFMAAAAC3RFWHR5dG0taWNvbgB2NFe6HWgAAAAASUVORK5CYII=",
	["repeat_one"] = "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",
	["search"] = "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",
	["settings"] = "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" .. "+TjXhSWKTYHEMwuQoRPkyi2xEtwaxp9hd8iVZzRl/BWxQqEuKXeSLiy0x1fsinqDIn0pT68uLFBCcSv8/xDTwxJ0hVyYq+M3k4wdS3nQc+ERRYxd4P+HmAE2Q1fIhVPt6dZmUNQrFBiL3aQtUNxUFHFDKe/tJ8iGR2JPcWsYM8MukA3PaMaY5m8rIbYv1C12jTBXx2auQlHvUNwKO0NVvKDEiIIKvDXEjqScuBPUhqU6HpgYK5f2W7ZTTYzhYbONvqAqnogb4L0yVAN4WIKu0FueUSr8G8UUuDOMMcOMTlAdBWN9xa1hjP8wD9XxghIjxilwJxjLw2Yokn9rWqBZl/hVKBoMivKFQxDyUE4BufQMY0yxB1QJ4zrVSexXrAqz8BGhM7xXGDaU8hvAAmWMsZaBcJqYfYMJy6V+qz5nEld4a4gZYL9QFUt1vLXsE2NpgFT+vd28ZaKWuw8xQ6l/r7HQHh/HdsVYGiCW+iePWxYrwVtDzBl2h6qYa88n8l0wlgYIpf5qnavlYhEzlvqmmqjlrrKPjKUBfKl/AfXIYk3x1hAzwy5QFac64OFsW4yiAQws2CtWxVItD2yEy6XmYEm8UczdKIowsGAr7Ax9RMF6fcVbQ7z/MA99xBPxAvzTM6YGyLAL9CEsmFWtxHvFqngk3BT/9FhNyj7DesVSf2jLxY5Qqpmr5aFyXxlTA5gr8gFtg0saIMM/PWNqgFDqHwX75JwGWOGfntE0gIEmeMUGh8UfzbyNphAD62+uyjM0JE+sf4CPgrE1wAy7Q0NySwMk+CgYVQMYaIJcal7gdGSpli+U9p0xNoCHzdB31CdzlNAABT4aFI0WmiGUHmDRcxkpo26AI80cG+DAOTbAgXNsgAPn2AAHzrEBDpxjAxw4xwY4cI4NcOAcG+DA+R9wF/fMxTwCDwAAAAt0RVh0eXRtLWljb24AdjRXuh1oAAAAAElFTkSuQmCC",
	["shuffle"] = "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",
	["skip_next"] = "iVBORw0KGgoAAAANSUhEUgAAAIAAAACACAYAAADDPmHLAAAFeklEQVR4nO2d7W0bRxRF71QQdRC5gqQDTyqI3YFYQeQKQlZgsYK4BLoCjyoIVUHoDqgKnDN4ImwI/pLE/aDePcDD+33vnB1iF7BVZFJjAZJjAZJjAZJjAZJjAZJjAZJjAZJjAZJjAZJjAZJjAZJjAZJjAZJjAZJjAZJjAZJjAZJjAZJjAZJjAZJjAZJjAZJjAZJjAZJjAZJjAZJjAZJjAZJjAZJjAZJjAZJjAUbm06dPr1h/MVXSTtKGWZVS9uzRsQAjwuFfst4y92kI8Ad7dApjRoDDP2P9x/T9NRallHcamUkFuCvlN+Zc0g0FbNnPErJWSR+Yb7Em/yV7VAozCXeF/MOc6zMbZlEm+j0ckru8H5hvcV1KqRqZwowOZZxL+pc5Y+6zZ15TRtMzgsxVFiCgjKWkv5nvccWsyjO5DchcZQECytiw/mR+xE5xG2zZJw2ZqyxAQBlN0kvmZ1lSzop9spC5ygIElNH0MAE6/RZYlBO9DchcZQECymh6uACdPdNvgzX7pCBzlQUIKKPpcQIcaIrbYKcTgcxVFiCgjKanCdDpt8GilLJhzx4yV1mAgDKani7AgS7Aosz8dZHMVRYgoIym4wnQ6YffXxebZgqZqyxAQBlNxxXgwBWzKjO8DchcZQECymgaRoDOTnEbbNmzgcxVFiCgjKbhBDjQXxdX7FlA5ioLEFBG0/ACdPotsCgzuA3IXGUBAspoGkeAA5eUO+nHIzJXWYCAMprGFaDTFLfBThNA5ioLEFBG0/gCdPbMG4p+p5Ehc5UFCCijaRoBDmyYRRnxdZHMVRYgoIymaQXo9MNflJE+JZO5ygIElNE0vQAHrphVGfg2IHOVBQgoo2k+AnR2itugaSDIXGUBAspompcABwb7eETmKgsQUEbTPAXobJlFOfLHIzJXWYCAMprmK8CBo348InOVBQgoo2n+AnTWHMol+8mQucoCBJTRdBoCdF6UI3w9JHOVBQgoo+l0BHjNwWzYT4LMVRYgoIwmC3Cf62IBZsmL4p+A40IZTachwKqUstQRIHOVBQgoo2n+ArzhQK7YR4HMVRYgoIym+Qpww1xwGFv20SBzlQUIKKNpngKsypGu/PuQucoCBJTRNC8BPjL9qW8aCDJXWYCAMprmI8CaWVL+nj0YZK6yAAFlNE0vwC1zQekb9uCQucoCBJTRNK0A75l++Hv2KJC5ygIElNE0jQC3TD/4DXtUyFxlAQLKaBpfgGumH/5OE0DmKgsQUEbTeAL0p35JuVfsySBzlQUIKKNpHAFumAuK3bInhcxVFiCgjKbhBViVgT7qPAYyV1mAgDKahhPgI/OKMid/6r+EzFUWIKCMpmEEWDNLityzZwWZqyxAQBlNxxXglulPfdNMIXOVBQgoo+l4ArxnLihvdk/9l5C5ygIElNH0dAFumX7wG/bsIXOVBQgoo+lpAlwz/fB3OhHIXGUBAspoepwA/alfUtQV+6Qgc5UFCCij6eEC3DAXlLRlnxxkrrIAAWU0PUyAVZnRR53HQOYqCxBQxob1M38w4iPTX++27JOGzFUWIKCMpX78J2PWzJJS9uyTh8xVFiCgjHPFP8P+hbnPLdOf+qZnBJmrLMBn7gp5J+lX5sB75oIi9uxnxV3eD8y3uC6ZBOhQyhnrd+aM2VHAlv0sIWvV9wVYk/+SPSqTCpAJBDhj7fT1n73Ookzw/xdagBFBgkvWW+Y+12WC679jAUYGCV6xLpmXzA3TNOHbjgVIjgVIjgVIjgVIjgVIjgVIjgVIjgVIjgVIjgVIjgVIjgVIjgVIjgVIjgVIjgVIjgVIjgVIjgVIjgVIjgVIjgVIjgVIjgVIjgVIjgVIjgVIjgVIjgVIjgVIjgVIjgVIzv8rro+fYnXgSwAAAAt0RVh0eXRtLWljb24AdjRXuh1oAAAAAElFTkSuQmCC",
	["skip_previous"] = "iVBORw0KGgoAAAANSUhEUgAAAIAAAACACAYAAADDPmHLAAAFEklEQVR4nO3d/20bRxDF8XkV+DoQU4GZCsKpICyBqUB0BTxXIKYC0hVYHUTbQVJBlA6UCpS3OHCBOPoRyXe3S877AIP583bFr2jkAtgwCU0BBKcAglMAwSmA4BRAcAogOAUQnAIITgEEpwCCUwDBKYDgFEBwCiA4BRCcAghOAQSnAIJTAMEpgOAUQHAKIDgFEJwCCE4BBKcAglMAwSmA4BRAcAogOAUQXLUAHh8fO64dZ81ZmNmdmf0K4JZbZgJOFQzgN66V/dcnRrDnlhlUCYAf/sbMDpynPHB+AJC3TKxWAHuua85zHMCdXSjef8n1kXNvZn/wrg/cVdQK4M7MfuI8x3GBAfDeHdeBs+ac3JvZL6h0XwUwE955ZWZfOR3nWw+cH3nne5uZApgY79px7Thbzks+A+htZgpgQrznyoav/IW97guAjc0MnNnxB3NnFx4A77jj6u3/SwBWNjMFMDLebcl14OT9FgkKoHCcYQC81zXXnvMeCQqgcJxRALzPwobf+pW9X4ICKBxnEgDvsjGzG07H+R4JCqBwNB4A75A/8ANnzRlDggIoHA0HwPPnD/3A6ThjSVAAhaPBAHju/IHvOFvO2BIUQOFoLACeeWXDb/3CppGgAApHQwHwvDuu3qaVoAAKRwMB8JxLrgMn76klKIDCUTkAnvGaa8+ZS4ICKByVAuDZFjb81q9sXgkKoHBUCIDn2tg4L3XeI0EBFI4ZA+B58gd+4Kw5tSQogMIxUwA8S/7QD5yOU1OCAigcEwfAM+QPfMfZclqQoAAKx4QB8PkrG37rF9aOBAVQOCYKgM/ecfXWngQFUDhGDoDPXHIdOHm3KEEBFI4RA+Dzrrn2nJYlKIDCMVIAfFb+4HMArUtQAIVjhAD4nIWZ/ck5BwkKoHCME8Ca6yvnHCQogMKhAGZx6QEsTH8EvOiiA8j4rN6GN36tS1AAhWOkADI+b8t1w2lZggIoHCMGkPGZS66jDX8xQ4sSFEDhGDmAEz67tzb/SEhQAIVjogAyPn9lw7fBFacVCQqgcEwYQMYzdFy9tfOWMEEBFI6JAzjhWdZcRzP7wKkpQQEUjpkCyHiejutoZj9zaklQAIVjxgBOeK6NDf/X8ANnbgkKoHBUCCDj2RY2fBu8dL4pJCiAwlEpgBOecct1w5lLggIoHJUDyHjOJdfR5nl5lKAACkcDAZzwvL1N//IoQQEUjoYCyHjmlQ3fBlecKSQogMLRWAAZz91x9TbNy6MEBVA4GgzghOdfcx1t3P9cTFAAhaPhADLeoeM62ngvjxIUQOFoPIAT3mVj47w8SlAAheNMAsh4n4UN3wYv3ek1CQqgcJxRACe815brhvMeCQqgcJxhABnvtuQ62ttfHiUogMJxpgGc8I69ve3lUYICKBxnHkDGe+Zvg1vOFec1X6B/MKJwXEAAGe/acfX2+sujz9A/GVM4LiSAE955ZcO3wQfOt/7mLHnne5uZApgR791xHe3fL4/+4mxq3Rec2fEHsee65jzHUekHMgfef8mV597MfuddH7irqBXAxoa/reMp+etwUfOHEkmVADJGcGdP/zHwiR/+nltmUDOAjqu34a9k/chJnD0//FtumQk4EpgCCE4BBKcAglMAwSmA4BRAcAogOAUQnAIITgEEpwCCUwDBKYDgFEBwCiA4BRCcAghOAQSnAIJTAMEpgOAUQHAKIDgFEJwCCE4BBKcAglMAwSmA4BRAcAoguH8A3WNsnwChWF8AAAALdEVYdHl0bS1pY29uAHY0V7odaAAAAABJRU5ErkJggg==",
	["smart_display"] = "iVBORw0KGgoAAAANSUhEUgAAAIAAAACACAYAAADDPmHLAAAE+0lEQVR4nO2a4VEjRxCFX2dwGRhHYBHBaSK4y8AoAosITorgRATmMhAReIiAJYMlA4gAvymgjKsk1Cu0q1n1+6pe9R+qdp762wVtYRChkQDBkQDBkQDBkQDBkQDBkQDBkQDBkQDBkQDBkQDBkQDBkQDBkQDBkQDBkQDBkQDBkQDBkQDBkQDBkQDB+bQAz8/PXzkmrzmDGIIWQFNiZrece2PMXnDxUwB/M2cQx6QFMDOzjD0wpjNc/k+OOSPqYUUJLjk70VkALn8B4Acj6uOSEqw43XQSgMufcNwxol7OKUHD6aKrAGuOb4yolxsK8J3TRVcBnjlE5VAA917dP8jdTzjuGFE/53Sg4dxJFwGmAP5htnHPzBnRPyvmD2YbyZxfCw8pwK2ZTSF6h7vIAL4y20gmAU4X7iJDAsSFu8iQAHHhLjIkQFy4iwwJEBfuIkMCxIW7yJAAceEuMiRAXLiLDAkQF+4iQwLEhbvIkABx4S4yJMDH8LxnPE+LE4TdMiTAZnjOCUc55xdmzczM7JHzZGDHDAmwGZ7zGsCfzBtl+Que7YrzJGDHDAmwGZ4zY/OHk/HyNGgxcj7o+EYyCbCR8jQo/z695BwtOzoWkkmAD2mYmTn/bao2HB2TSQAX5W+DJeeocHRMJgHctHh5GmSMBEfHZM4+EuA/VszSRvCV0dExmQTYixYjeBo4OiZzdpAAm1kzM6v0aeDomEwCfJqy/JmZrTmrwtExmQQ4GEWAS3ZrUQmOjskkwEF5ZMpXxipeJzs6JpMAvZDx8muhxRFxdEwmAXqjPA2O+jrZ0TGZBOidhpnZEV4nOzomkwCDUf42WHIOhqNjMgkwKC1engYZA+DomMx5FglwWFbM0np+geTomEwCHI2Gn8M5Z284OiaTAEclmXMB++DomMx5fQnQD79bj+8KHB2TSYCj8MTM+Tlco0ccHZNJgMG5YcryW/SMo2MyCTAYT8wFu685B8HRMZkEGIRfTLnrHzkHw9ExmQTolQem3PUZR8DRMZnzbMa44EWnkACFK2bBroPe9e9xdEwmAQ7OPVMe9xlHxtExmfOcEsDH0swWqARHx2QS4CCUu/6CvRrOanB0TCYBPsUTs2CfFWd1ODomkwB7c8tcsEuLSnF0TCYBOlP1Xf8eR8dkEqATN8wFz//IWT2OjskkgIsnpix+zTkaHB2TSYCd/GLK9/pHzlHh6JhMAmzlgSl3fcZIcXRM5uxnjAtedIrxC3DFLHjO0d3179nRsZBMAvyPe6Y87jNOgC0d35PM2fUUBZhz/GTeWFpFr3EPATtmSIDt8KxFgi/MNc/U4sRgvwwJEBfuIkMCxIW7yJAAceEuMiRAXLiLDAkQF+4iQwLEhbvIkABx4S4yJEBcuIsMCRAX7iJDAsSFu8iQAHHhLjIkQFy4iwwJEBfuIqNCARpmzoj+WTETZhvJehCgXPCOEfVzTgEazp24BShQgmcOUTlcvnuv7h8scP9rjm+MqJcb7v87p4uuAkw47hhRL+cUoOF00UmAAiVYAPjBiPq45PJXnG46C1CgBOUifzGiHq64/DlnJ/YSoEAJpgCuAfzGiOPxwFxw+Rl7YMyneBVh8poziCFo8fLepdl38W8YIwIjAYIjAYIjAYIjAYIjAYIjAYIjAYIjAYIjAYIjAYIjAYIjAYIjAYIjAYIjAYIjAYIjAYIjAYIjAYIjAYLzL0p6Ar3ac3+oAAAAC3RFWHR5dG0taWNvbgB2NFe6HWgAAAAASUVORK5CYII=",
	["thumb_down"] = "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",
	["thumb_up"] = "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",
	["thumb_up_filled"] = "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",
	["volume_off"] = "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",
	["volume_up"] = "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",
	["ytm_logo"] = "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" .. "JhTYmurSc+joPauAx+vx4U0HKC3qhKb9gZLuOmx12gS0SL/eL5k6QtJq4Ll6fHjjDUqPHNsmCIoiBEL6OXM5lOr1Jdg8t4V053xx6Og1q4HnmvGpVwSPUae0GT1CAaN1c9+BkGVhX0Ntb4OCV23vhm+OxSW2Fp5vxptlRpmC3qD0aATpSyRNq4PHaONEXy9TndAlmt/1NS6dvw2q9nVt6Qu+Ek5o+44hYg3w/GIIgokR56gblE41Spr2CR4j5+v1Chx9kpYSbWBpw0YjXkHQBq3z9Z7ZzDrkzAW/NcJr2uGJXUxLj0RAnSuHqsOXQcGg9xUFCfBbuL8Oaoe+0qbRKyfq/jKoDQqWdduxHD9w7D52IbyuHZ4usK4KwsdMJuSez7YyCgSl3dIBui+UkvW4UMYpp5w8tzvkaD1e3l8F1Shqf/ccOq7UWsDr2uPDBwknqFuyLHRkm1XCEFCVr/Z2m/JLzhxnt5bw2uXwjBvMO9Q9GpH6avey00JXqP5Quu/H8WLqyFm2BLx+ObxZZiEI3qB+yHNifDKcQJDj1Z6isB5hTltc9T+H1y+PpxzCXKF+0WhTYaaAKOfwrlANIYer4NQKpH8+4kwasxy8ZzUIgnPMCRoGZSDIVv0gNQb6WZkcXjp+OFy4R9/zWwbetzqe2DdKMzQsVCuUwaBqvu1+wnO0ftfqQc6WZjMbIJc4cWwrwnvXwzMejNkYDZ8sCxIKEgWHkJPLJaGcLG0GU0eo2xrw/vXwdCOmMMYZ2tEdpKe7n3fPsSvD+9dnFwSdE8X5gmPEgSDIjJkS7YIgLdGcLzhOPAiCPUxhuyBIRVTnC44Vl/sguEYHaEc8pujIRXS+4Hhp8ENdIm4mlzhqbAnguOnwQ9ss2kxW3uRpA8dOC0FwhPlqbNaiHe35g8Y46BqbDI6fHoIgs3Ah79COxUzR2LElZYnhHN1BIJxjTtCOes5wysQ6gnN1C0GQWwiEd2jHAz/QKQ4prEM4Xz8QCBPjgtEb9Jr5g85xxMR6gPP2B0GQGRePPqDXyDd06jqY6+vg3P1DIOQWRsABeg1M0cR1nO6roA3DwW9/IEzRxA3A8SW0ZXj4EAinaFumhkv01Q3I8SW0abgQCJmFjaRT9BZtEr/QObp2Pc7xi6Btm4G3u1+6nKIj9AYNkT/oGp3TsbfYwUM7Nw+CIbcHHaA+maLCkEO2YdDmzcaHj59zC9q/V6oMoRF+e6/CEB04x24stH87ITByM8ssaB/toZLMXtYUv9DMHpijWzQz5HC2bSH/A0BwgpMiXu/gAAAAC3RFWHR5dG0taWNvbgB2NFe6HWgAAAAASUVORK5CYII=",
}

end

__YTM_MODULES["ui/modals"] = function()
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")
local GuiService = game:GetService("GuiService")

local Theme = require("ui/theme")
local Icons = require("ui/icons")
local Components = require("ui/components")
local Player = require("core/player")

local Modals = {}

local overlayRoot = nil

function Modals.init(screenGui)
	overlayRoot = Instance.new("Frame")
	overlayRoot.Name = "YTM_Modals"
	overlayRoot.Size = UDim2.fromScale(1, 1)
	overlayRoot.BackgroundTransparency = 1
	overlayRoot.ZIndex = 100
	overlayRoot.Visible = false
	overlayRoot.Parent = screenGui
end

local function clearOverlay()
	if not overlayRoot then
		return
	end
	for _, c in ipairs(overlayRoot:GetChildren()) do
		c:Destroy()
	end
	overlayRoot.Visible = false
end

local function createBackdrop(dimTransparency)
	clearOverlay()
	overlayRoot.Visible = true
	local back = Instance.new("TextButton")
	back.Size = UDim2.fromScale(1, 1)
	back.BackgroundColor3 = Color3.new(0, 0, 0)
	back.BackgroundTransparency = dimTransparency or 0.55
	back.Text = ""
	back.AutoButtonColor = false
	back.ZIndex = 101
	back.Parent = overlayRoot
	back.MouseButton1Click:Connect(clearOverlay)
	return back
end

-- Create or Rename playlist dialog
function Modals.openPlaylistForm(mode, existingIdx, trackToAdd)
	if not overlayRoot then
		return
	end
	createBackdrop(0.45)

	local isEdit = mode == "edit"
	local existingPl = isEdit and Player.data.playlists[existingIdx] or nil

	local dlg = Instance.new("Frame")
	dlg.AnchorPoint = Vector2.new(0.5, 0.5)
	dlg.Position = UDim2.fromScale(0.5, 0.5)
	dlg.Size = UDim2.fromOffset(400, 260)
	dlg.BackgroundColor3 = Theme.Colors.BgModal
	dlg.ZIndex = 105
	dlg.Parent = overlayRoot
	Components.corner(dlg, Theme.Radii.Modal)
	Components.stroke(dlg, Theme.Colors.Divider, 0.82, 1)
	Components.padding(dlg, 20, 22, 18, 22)

	local heading = Components.label(
		dlg,
		isEdit and "Edit playlist" or "New playlist",
		18,
		"Bold",
		Theme.Colors.TextPrimary
	)
	heading.Size = UDim2.new(1, 0, 0, 24)
	heading.ZIndex = 106

	local nameLbl = Components.label(dlg, "Title", 12, "Medium", Theme.Colors.TextSecondary)
	nameLbl.Position = UDim2.fromOffset(0, 38)
	nameLbl.Size = UDim2.new(1, 0, 0, 16)
	nameLbl.ZIndex = 106

	local nameBox = Instance.new("TextBox")
	nameBox.Position = UDim2.fromOffset(0, 58)
	nameBox.Size = UDim2.new(1, 0, 0, 38)
	nameBox.BackgroundColor3 = Theme.Colors.BgPrimary
	nameBox.PlaceholderText = "My Mix, Late Night..."
	nameBox.PlaceholderColor3 = Theme.Colors.TextMuted
	nameBox.Text = existingPl and existingPl.name or ""
	nameBox.TextSize = 14
	nameBox.TextColor3 = Theme.Colors.TextPrimary
	nameBox.TextXAlignment = Enum.TextXAlignment.Left
	nameBox.ClearTextOnFocus = false
	nameBox.ZIndex = 106
	Theme.applyFont(nameBox, "Regular")
	nameBox.Parent = dlg
	Components.corner(nameBox, Theme.Radii.Card)
	Components.stroke(nameBox, Theme.Colors.Divider, 0.84, 1)
	Components.padding(nameBox, 0, 12, 0, 12)

	local descLbl = Components.label(dlg, "Description", 12, "Medium", Theme.Colors.TextSecondary)
	descLbl.Position = UDim2.fromOffset(0, 108)
	descLbl.Size = UDim2.new(1, 0, 0, 16)
	descLbl.ZIndex = 106

	local descBox = Instance.new("TextBox")
	descBox.Position = UDim2.fromOffset(0, 128)
	descBox.Size = UDim2.new(1, 0, 0, 38)
	descBox.BackgroundColor3 = Theme.Colors.BgPrimary
	descBox.PlaceholderText = "Optional notes"
	descBox.PlaceholderColor3 = Theme.Colors.TextMuted
	descBox.Text = existingPl and (existingPl.description or "") or ""
	descBox.TextSize = 14
	descBox.TextColor3 = Theme.Colors.TextPrimary
	descBox.TextXAlignment = Enum.TextXAlignment.Left
	descBox.ClearTextOnFocus = false
	descBox.ZIndex = 106
	Theme.applyFont(descBox, "Regular")
	descBox.Parent = dlg
	Components.corner(descBox, Theme.Radii.Card)
	Components.stroke(descBox, Theme.Colors.Divider, 0.84, 1)
	Components.padding(descBox, 0, 12, 0, 12)

	local btns = Instance.new("Frame")
	btns.AnchorPoint = Vector2.new(1, 1)
	btns.Position = UDim2.fromScale(1, 1)
	btns.Size = UDim2.fromOffset(220, 36)
	btns.BackgroundTransparency = 1
	btns.ZIndex = 106
	btns.Parent = dlg
	Components.listLayout(btns, Enum.FillDirection.Horizontal, 10, Enum.HorizontalAlignment.Right)

	local cancelBtn = Components.pillChip(btns, "Cancel", false, clearOverlay)
	cancelBtn.ZIndex = 107

	local saveBtn = Instance.new("TextButton")
	saveBtn.Size = UDim2.fromOffset(96, 36)
	saveBtn.BackgroundColor3 = Theme.Colors.PillActiveBg
	saveBtn.Text = isEdit and "Save" or "Create"
	saveBtn.TextSize = 14
	saveBtn.TextColor3 = Theme.Colors.PillActiveText
	saveBtn.AutoButtonColor = false
	saveBtn.ZIndex = 107
	Theme.applyFont(saveBtn, "Medium")
	saveBtn.Parent = btns
	Components.corner(saveBtn, Theme.Radii.Pill)

	saveBtn.MouseButton1Click:Connect(function()
		local title = nameBox.Text
		local desc = descBox.Text
		if isEdit and existingIdx then
			Player.renamePlaylist(existingIdx, title, desc)
		else
			local newIdx = Player.createPlaylist(title, desc)
			if trackToAdd and newIdx then
				Player.addTrackToPlaylist(newIdx, trackToAdd)
			end
		end
		clearOverlay()
	end)

	task.defer(function()
		if nameBox.Parent then
			nameBox:CaptureFocus()
		end
	end)
end

-- Save to Playlist modal picker
function Modals.openAddToPlaylist(track)
	if not overlayRoot or not track then
		return
	end
	createBackdrop(0.45)

	local dlg = Instance.new("Frame")
	dlg.AnchorPoint = Vector2.new(0.5, 0.5)
	dlg.Position = UDim2.fromScale(0.5, 0.5)
	dlg.Size = UDim2.fromOffset(360, 380)
	dlg.BackgroundColor3 = Theme.Colors.BgModal
	dlg.ZIndex = 105
	dlg.Parent = overlayRoot
	Components.corner(dlg, Theme.Radii.Modal)
	Components.stroke(dlg, Theme.Colors.Divider, 0.82, 1)
	Components.padding(dlg, 18, 18, 16, 18)

	local head = Components.label(dlg, "Save to playlist", 17, "Bold", Theme.Colors.TextPrimary)
	head.Size = UDim2.new(1, -32, 0, 24)
	head.ZIndex = 106

	local closeBtn = Components.iconButton(dlg, "close", 28, 18, clearOverlay)
	closeBtn.AnchorPoint = Vector2.new(1, 0)
	closeBtn.Position = UDim2.fromScale(1, 0)
	closeBtn.ZIndex = 107

	local list = Instance.new("ScrollingFrame")
	list.Position = UDim2.fromOffset(0, 38)
	list.Size = UDim2.new(1, 0, 1, -88)
	list.BackgroundTransparency = 1
	list.BorderSizePixel = 0
	list.ScrollBarThickness = 3
	list.CanvasSize = UDim2.new(0, 0, 0, 0)
	list.AutomaticCanvasSize = Enum.AutomaticSize.Y
	list.ZIndex = 106
	list.Parent = dlg
	Components.listLayout(list, Enum.FillDirection.Vertical, 4)

	local pls = Player.data.playlists or {}
	if #pls == 0 then
		local empty = Components.label(list, "No playlists yet. Create one below.", 13, "Regular", Theme.Colors.TextSecondary)
		empty.Size = UDim2.new(1, 0, 0, 32)
		empty.ZIndex = 107
	else
		for idx, pl in ipairs(pls) do
			local row = Instance.new("TextButton")
			row.Size = UDim2.new(1, 0, 0, 44)
			row.BackgroundColor3 = Theme.Colors.SurfaceHover
			row.BackgroundTransparency = 1
			row.Text = ""
			row.AutoButtonColor = false
			row.ZIndex = 107
			row.Parent = list
			Components.corner(row, Theme.Radii.Card)

			local ic = Instance.new("ImageLabel")
			ic.AnchorPoint = Vector2.new(0, 0.5)
			ic.Position = UDim2.new(0, 10, 0.5, 0)
			ic.Size = UDim2.fromOffset(20, 20)
			ic.BackgroundTransparency = 1
			ic.ZIndex = 108
			ic.Parent = row
			Icons.apply(ic, "library", Theme.Colors.TextSecondary)

			local nm = Components.label(row, pl.name, 14, "Medium", Theme.Colors.TextPrimary)
			nm.Position = UDim2.fromOffset(40, 4)
			nm.Size = UDim2.new(1, -54, 0, 20)
			nm.ZIndex = 108

			local sub = Components.label(row, tostring(#(pl.tracks or {})) .. " tracks", 11, "Regular", Theme.Colors.TextMuted)
			sub.Position = UDim2.fromOffset(40, 24)
			sub.Size = UDim2.new(1, -54, 0, 16)
			sub.ZIndex = 108

			row.MouseEnter:Connect(function()
				Components.tween(row, Theme.Tweens.Fast, { BackgroundTransparency = 0.9 })
			end)
			row.MouseLeave:Connect(function()
				Components.tween(row, Theme.Tweens.Fast, { BackgroundTransparency = 1 })
			end)
			row.MouseButton1Click:Connect(function()
				Player.addTrackToPlaylist(idx, track)
				clearOverlay()
			end)
		end
	end

	local newBtn = Instance.new("TextButton")
	newBtn.AnchorPoint = Vector2.new(0, 1)
	newBtn.Position = UDim2.fromScale(0, 1)
	newBtn.Size = UDim2.new(1, 0, 0, 38)
	newBtn.BackgroundColor3 = Theme.Colors.PillActiveBg
	newBtn.Text = "+  New playlist"
	newBtn.TextSize = 14
	newBtn.TextColor3 = Theme.Colors.PillActiveText
	newBtn.AutoButtonColor = false
	newBtn.ZIndex = 107
	Theme.applyFont(newBtn, "Medium")
	newBtn.Parent = dlg
	Components.corner(newBtn, Theme.Radii.Pill)

	newBtn.MouseButton1Click:Connect(function()
		Modals.openPlaylistForm("create", nil, track)
	end)
end

-- Floating YouTube Music Context Menu
function Modals.showTrackMenu(track, anchorNode, opts)
	if not overlayRoot or not track then
		return
	end
	opts = opts or {}
	createBackdrop(0.85)

	local actions = {
		{
			label = "Play now",
			icon = "play",
			fn = function()
				Player.playTrack(track)
			end,
		},
		{
			label = "Play next",
			icon = "playlist_play",
			fn = function()
				Player.playNext(track)
			end,
		},
		{
			label = "Add to queue",
			icon = "queue_music",
			fn = function()
				Player.addToQueue(track)
			end,
		},
		{
			label = "Save to playlist",
			icon = "playlist_add",
			fn = function()
				Modals.openAddToPlaylist(track)
			end,
			keepModal = true,
		},
		{
			label = Player.isLiked(track.id) and "Remove from Liked" or "Add to Liked Music",
			icon = "thumb_up",
			fn = function()
				Player.toggleLike(track)
			end,
		},
		{
			label = Player.isDisliked(track.id) and "Remove Dislike" or "Dislike",
			icon = "thumb_down",
			fn = function()
				Player.toggleDislike(track)
			end,
		},
		{
			label = Player.isDownloaded(track.id) and "Downloaded (MP3)" or "Download MP3",
			icon = Player.isDownloaded(track.id) and "check" or "download",
			fn = function()
				Player.downloadTrack(track)
			end,
		},
		{
			label = "Copy YouTube link",
			icon = "copy",
			fn = function()
				local url = "https://music.youtube.com/watch?v=" .. tostring(track.id)
				if type(setclipboard) == "function" then
					pcall(setclipboard, url)
					Player.toast("Link copied to clipboard")
				else
					Player.toast(url)
				end
			end,
		},
	}

	if opts.playlistIdx and opts.trackIdx then
		table.insert(actions, {
			label = "Remove from playlist",
			icon = "delete",
			fn = function()
				Player.removeTrackFromPlaylist(opts.playlistIdx, opts.trackIdx)
				Player.toast("Removed from playlist")
			end,
		})
	end

	local menuW = 224
	local menuH = #actions * 38 + 14
	local rootSize = overlayRoot.AbsoluteSize
	local maxY = math.max(12, rootSize.Y - Theme.Layout.PlayerBarHeight - menuH - 12)
	local maxX = math.max(12, rootSize.X - menuW - 12)

	local posX, posY
	if anchorNode and anchorNode.AbsolutePosition and anchorNode.AbsoluteSize.X < 64 then
		-- Anchored to a small icon button (⋮)
		local ap = anchorNode.AbsolutePosition
		local as = anchorNode.AbsoluteSize
		posX = (ap.X + as.X - menuW < 12) and (ap.X) or (ap.X + as.X - menuW)
		if ap.Y + as.Y + 4 + menuH > rootSize.Y - Theme.Layout.PlayerBarHeight - 8 then
			posY = ap.Y - menuH - 4
		else
			posY = ap.Y + as.Y + 4
		end
	else
		-- Right-click anywhere on row/card: position at cursor
		local mouseLoc = UserInputService:GetMouseLocation() - GuiService:GetGuiInset()
		posX = (mouseLoc.X + menuW > rootSize.X - 12) and (mouseLoc.X - menuW) or mouseLoc.X
		posY = (mouseLoc.Y + menuH > rootSize.Y - Theme.Layout.PlayerBarHeight - 8) and (mouseLoc.Y - menuH) or mouseLoc.Y
	end
	posX = math.clamp(posX, 12, maxX)
	posY = math.clamp(posY, 12, maxY)

	local card = Instance.new("Frame")
	card.Position = UDim2.fromOffset(posX, posY)
	card.Size = UDim2.fromOffset(menuW, menuH)
	card.BackgroundColor3 = Theme.Colors.BgModal
	card.ZIndex = 110
	card.Parent = overlayRoot
	Components.corner(card, Theme.Radii.Card)
	Components.stroke(card, Theme.Colors.Divider, 0.82, 1)
	Components.padding(card, 7, 6, 7, 6)
	Components.listLayout(card, Enum.FillDirection.Vertical, 2)

	for _, item in ipairs(actions) do
		local btn = Instance.new("TextButton")
		btn.Size = UDim2.new(1, 0, 0, 36)
		btn.BackgroundColor3 = Theme.Colors.SurfaceHover
		btn.BackgroundTransparency = 1
		btn.Text = ""
		btn.AutoButtonColor = false
		btn.ZIndex = 111
		btn.Parent = card
		Components.corner(btn, Theme.Radii.MiniThumb)

		local ic = Instance.new("ImageLabel")
		ic.AnchorPoint = Vector2.new(0, 0.5)
		ic.Position = UDim2.new(0, 10, 0.5, 0)
		ic.Size = UDim2.fromOffset(18, 18)
		ic.BackgroundTransparency = 1
		ic.ZIndex = 112
		ic.Parent = btn
		Icons.apply(ic, item.icon, Theme.Colors.TextSecondary)

		local lbl = Components.label(btn, item.label, 13, "Medium", Theme.Colors.TextPrimary)
		lbl.Position = UDim2.fromOffset(36, 0)
		lbl.Size = UDim2.new(1, -44, 1, 0)
		lbl.ZIndex = 112

		btn.MouseEnter:Connect(function()
			Components.tween(btn, Theme.Tweens.Fast, { BackgroundTransparency = 0.88 })
		end)
		btn.MouseLeave:Connect(function()
			Components.tween(btn, Theme.Tweens.Fast, { BackgroundTransparency = 1 })
		end)
		btn.MouseButton1Click:Connect(function()
			if not item.keepModal then
				clearOverlay()
			end
			item.fn()
		end)
	end
end

local LANGUAGES = {
	{ code = "af", name = "Afrikaans", flag = "🇿🇦" },
	{ code = "sq", name = "Albanian", flag = "🇦🇱" },
	{ code = "am", name = "Amharic", flag = "🇪🇹" },
	{ code = "ar", name = "Arabic", flag = "🇸🇦" },
	{ code = "hy", name = "Armenian", flag = "🇦🇲" },
	{ code = "as", name = "Assamese", flag = "🇮🇳" },
	{ code = "ay", name = "Aymara", flag = "🇧🇴" },
	{ code = "az", name = "Azerbaijani", flag = "🇦🇿" },
	{ code = "bm", name = "Bambara", flag = "🇲🇱" },
	{ code = "eu", name = "Basque", flag = "🇪🇸" },
	{ code = "be", name = "Belarusian", flag = "🇧🇾" },
	{ code = "bn", name = "Bengali", flag = "🇧🇩" },
	{ code = "bho", name = "Bhojpuri", flag = "🇮🇳" },
	{ code = "bs", name = "Bosnian", flag = "🇧🇦" },
	{ code = "bg", name = "Bulgarian", flag = "🇧🇬" },
	{ code = "ca", name = "Catalan", flag = "🇪🇸" },
	{ code = "ceb", name = "Cebuano", flag = "🇵🇭" },
	{ code = "ny", name = "Chichewa", flag = "🇲🇼" },
	{ code = "zh-CN", name = "Chinese (Simplified)", flag = "🇨🇳" },
	{ code = "zh-TW", name = "Chinese (Traditional)", flag = "🇹🇼" },
	{ code = "co", name = "Corsican", flag = "🇫🇷" },
	{ code = "hr", name = "Croatian", flag = "🇭🇷" },
	{ code = "cs", name = "Czech", flag = "🇨🇿" },
	{ code = "da", name = "Danish", flag = "🇩🇰" },
	{ code = "dv", name = "Dhivehi", flag = "🇲🇻" },
	{ code = "doi", name = "Dogri", flag = "🇮🇳" },
	{ code = "nl", name = "Dutch", flag = "🇳🇱" },
	{ code = "en", name = "English", flag = "🇬🇧" },
	{ code = "eo", name = "Esperanto", flag = "🌍" },
	{ code = "et", name = "Estonian", flag = "🇪🇪" },
	{ code = "ee", name = "Ewe", flag = "🇬🇭" },
	{ code = "tl", name = "Filipino", flag = "🇵🇭" },
	{ code = "fi", name = "Finnish", flag = "🇫🇮" },
	{ code = "fr", name = "French", flag = "🇫🇷" },
	{ code = "fy", name = "Frisian", flag = "🇳🇱" },
	{ code = "gl", name = "Galician", flag = "🇪🇸" },
	{ code = "ka", name = "Georgian", flag = "🇬🇪" },
	{ code = "de", name = "German", flag = "🇩🇪" },
	{ code = "el", name = "Greek", flag = "🇬🇷" },
	{ code = "gn", name = "Guarani", flag = "🇵🇾" },
	{ code = "gu", name = "Gujarati", flag = "🇮🇳" },
	{ code = "ht", name = "Haitian Creole", flag = "🇭🇹" },
	{ code = "ha", name = "Hausa", flag = "🇳🇬" },
	{ code = "haw", name = "Hawaiian", flag = "🇺🇸" },
	{ code = "iw", name = "Hebrew", flag = "🇮🇱" },
	{ code = "hi", name = "Hindi", flag = "🇮🇳" },
	{ code = "hmn", name = "Hmong", flag = "🇱🇦" },
	{ code = "hu", name = "Hungarian", flag = "🇭🇺" },
	{ code = "is", name = "Icelandic", flag = "🇮🇸" },
	{ code = "ig", name = "Igbo", flag = "🇳🇬" },
	{ code = "ilo", name = "Ilocano", flag = "🇵🇭" },
	{ code = "id", name = "Indonesian", flag = "🇮🇩" },
	{ code = "ga", name = "Irish", flag = "🇮🇪" },
	{ code = "it", name = "Italian", flag = "🇮🇹" },
	{ code = "ja", name = "Japanese", flag = "🇯🇵" },
	{ code = "jw", name = "Javanese", flag = "🇮🇩" },
	{ code = "kn", name = "Kannada", flag = "🇮🇳" },
	{ code = "kk", name = "Kazakh", flag = "🇰🇿" },
	{ code = "km", name = "Khmer", flag = "🇰🇭" },
	{ code = "rw", name = "Kinyarwanda", flag = "🇷🇼" },
	{ code = "gom", name = "Konkani", flag = "🇮🇳" },
	{ code = "ko", name = "Korean", flag = "🇰🇷" },
	{ code = "kri", name = "Krio", flag = "🇸🇱" },
	{ code = "ku", name = "Kurdish (Kurmanji)", flag = "🇹🇷" },
	{ code = "ckb", name = "Kurdish (Sorani)", flag = "🇮🇶" },
	{ code = "ky", name = "Kyrgyz", flag = "🇰🇬" },
	{ code = "lo", name = "Lao", flag = "🇱🇦" },
	{ code = "la", name = "Latin", flag = "🇻🇦" },
	{ code = "lv", name = "Latvian", flag = "🇱🇻" },
	{ code = "ln", name = "Lingala", flag = "🇨🇩" },
	{ code = "lt", name = "Lithuanian", flag = "🇱🇹" },
	{ code = "lg", name = "Luganda", flag = "🇺🇬" },
	{ code = "lb", name = "Luxembourgish", flag = "🇱🇺" },
	{ code = "mk", name = "Macedonian", flag = "🇲🇰" },
	{ code = "mai", name = "Maithili", flag = "🇮🇳" },
	{ code = "mg", name = "Malagasy", flag = "🇲🇬" },
	{ code = "ms", name = "Malay", flag = "🇲🇾" },
	{ code = "ml", name = "Malayalam", flag = "🇮🇳" },
	{ code = "mt", name = "Maltese", flag = "🇲🇹" },
	{ code = "mi", name = "Maori", flag = "🇳🇿" },
	{ code = "mr", name = "Marathi", flag = "🇮🇳" },
	{ code = "mni-Mtei", name = "Meiteilon", flag = "🇮🇳" },
	{ code = "lus", name = "Mizo", flag = "🇮🇳" },
	{ code = "mn", name = "Mongolian", flag = "🇲🇳" },
	{ code = "my", name = "Myanmar (Burmese)", flag = "🇲🇲" },
	{ code = "ne", name = "Nepali", flag = "🇳🇵" },
	{ code = "no", name = "Norwegian", flag = "🇳🇴" },
	{ code = "or", name = "Odia (Oriya)", flag = "🇮🇳" },
	{ code = "om", name = "Oromo", flag = "🇪🇹" },
	{ code = "ps", name = "Pashto", flag = "🇦🇫" },
	{ code = "fa", name = "Persian", flag = "🇮🇷" },
	{ code = "pl", name = "Polish", flag = "🇵🇱" },
	{ code = "pt", name = "Portuguese", flag = "🇵🇹" },
	{ code = "pa", name = "Punjabi", flag = "🇮🇳" },
	{ code = "qu", name = "Quechua", flag = "🇵🇪" },
	{ code = "ro", name = "Romanian", flag = "🇷🇴" },
	{ code = "ru", name = "Russian", flag = "🇷🇺" },
	{ code = "sm", name = "Samoan", flag = "🇼🇸" },
	{ code = "sa", name = "Sanskrit", flag = "🇮🇳" },
	{ code = "gd", name = "Scots Gaelic", flag = "🏴" },
	{ code = "nso", name = "Sepedi", flag = "🇿🇦" },
	{ code = "sr", name = "Serbian", flag = "🇷🇸" },
	{ code = "st", name = "Sesotho", flag = "🇱🇸" },
	{ code = "sn", name = "Shona", flag = "🇿🇼" },
	{ code = "sd", name = "Sindhi", flag = "🇵🇰" },
	{ code = "si", name = "Sinhala", flag = "🇱🇰" },
	{ code = "sk", name = "Slovak", flag = "🇸🇰" },
	{ code = "sl", name = "Slovenian", flag = "🇸🇮" },
	{ code = "so", name = "Somali", flag = "🇸🇴" },
	{ code = "es", name = "Spanish", flag = "🇪🇸" },
	{ code = "su", name = "Sundanese", flag = "🇮🇩" },
	{ code = "sw", name = "Swahili", flag = "🇰🇪" },
	{ code = "sv", name = "Swedish", flag = "🇸🇪" },
	{ code = "tg", name = "Tajik", flag = "🇹🇯" },
	{ code = "ta", name = "Tamil", flag = "🇮🇳" },
	{ code = "tt", name = "Tatar", flag = "🇷🇺" },
	{ code = "te", name = "Telugu", flag = "🇮🇳" },
	{ code = "th", name = "Thai", flag = "🇹🇭" },
	{ code = "ti", name = "Tigrinya", flag = "🇪🇷" },
	{ code = "ts", name = "Tsonga", flag = "🇿🇦" },
	{ code = "tr", name = "Turkish", flag = "🇹🇷" },
	{ code = "tk", name = "Turkmen", flag = "🇹🇲" },
	{ code = "ak", name = "Twi", flag = "🇬🇭" },
	{ code = "uk", name = "Ukrainian", flag = "🇺🇦" },
	{ code = "ur", name = "Urdu", flag = "🇵🇰" },
	{ code = "ug", name = "Uyghur", flag = "🇨🇳" },
	{ code = "uz", name = "Uzbek", flag = "🇺🇿" },
	{ code = "vi", name = "Vietnamese", flag = "🇻🇳" },
	{ code = "cy", name = "Welsh", flag = "🏴" },
	{ code = "xh", name = "Xhosa", flag = "🇿🇦" },
	{ code = "yi", name = "Yiddish", flag = "🇮🇱" },
	{ code = "yo", name = "Yoruba", flag = "🇳🇬" },
	{ code = "zu", name = "Zulu", flag = "🇿🇦" },
}

function Modals.openLanguagePicker(currentCode, onSelect)
	if not overlayRoot then
		return
	end
	createBackdrop(0.55)

	local dlg = Instance.new("Frame")
	dlg.AnchorPoint = Vector2.new(0.5, 0.5)
	dlg.Position = UDim2.fromScale(0.5, 0.5)
	dlg.Size = UDim2.fromOffset(520, 480)
	dlg.BackgroundColor3 = Theme.Colors.BgModal
	dlg.ZIndex = 105
	dlg.Parent = overlayRoot
	Components.corner(dlg, Theme.Radii.Modal)
	Components.stroke(dlg, Theme.Colors.Divider, 0.8, 1)
	Components.padding(dlg, 18, 20, 18, 20)

	local head = Components.label(dlg, "Translate Lyrics (133 Languages)", 18, "Bold", Theme.Colors.TextPrimary)
	head.Size = UDim2.new(1, -36, 0, 24)
	head.ZIndex = 106

	local closeBtn = Components.iconButton(dlg, "close", 28, 18, clearOverlay)
	closeBtn.AnchorPoint = Vector2.new(1, 0)
	closeBtn.Position = UDim2.fromScale(1, 0)
	closeBtn.ZIndex = 107

	local searchBox = Instance.new("TextBox")
	searchBox.Position = UDim2.fromOffset(0, 34)
	searchBox.Size = UDim2.new(1, 0, 0, 38)
	searchBox.BackgroundColor3 = Theme.Colors.BgPrimary
	searchBox.PlaceholderText = "Search language or ISO code (e.g. Russian, ja, es)..."
	searchBox.PlaceholderColor3 = Theme.Colors.TextMuted
	searchBox.Text = ""
	searchBox.TextSize = 13
	searchBox.TextColor3 = Theme.Colors.TextPrimary
	searchBox.TextXAlignment = Enum.TextXAlignment.Left
	searchBox.ClearTextOnFocus = false
	searchBox.ZIndex = 106
	Theme.applyFont(searchBox, "Regular")
	searchBox.Parent = dlg
	Components.corner(searchBox, Theme.Radii.Card)
	Components.stroke(searchBox, Theme.Colors.Divider, 0.84, 1)
	Components.padding(searchBox, 0, 12, 0, 12)

	local list = Instance.new("ScrollingFrame")
	list.Position = UDim2.fromOffset(0, 82)
	list.Size = UDim2.new(1, 0, 1, -82)
	list.BackgroundTransparency = 1
	list.BorderSizePixel = 0
	list.ScrollBarThickness = 4
	list.ScrollBarImageColor3 = Theme.Colors.TextMuted
	list.CanvasSize = UDim2.new(0, 0, 0, 0)
	list.AutomaticCanvasSize = Enum.AutomaticSize.Y
	list.ZIndex = 106
	list.Parent = dlg

	local grid = Instance.new("UIGridLayout")
	grid.CellSize = UDim2.new(0.49, 0, 0, 38)
	grid.CellPadding = UDim2.fromOffset(8, 6)
	grid.SortOrder = Enum.SortOrder.LayoutOrder
	grid.Parent = list

	local function renderList(filter)
		for _, c in ipairs(list:GetChildren()) do
			if c:IsA("TextButton") then
				c:Destroy()
			end
		end
		local q = string.lower((filter or ""):match("^%s*(.-)%s*$"))
		local ord = 1

		local function addRow(code, text, selected)
			local b = Instance.new("TextButton")
			b.LayoutOrder = ord
			ord = ord + 1
			b.BackgroundColor3 = selected and Theme.Colors.AccentRed or Theme.Colors.SurfaceHover
			b.BackgroundTransparency = selected and 0.78 or 0.93
			b.Text = ""
			b.AutoButtonColor = false
			b.ZIndex = 107
			b.Parent = list
			Components.corner(b, Theme.Radii.Card)
			Components.padding(b, 0, 10, 0, 10)

			local lbl = Components.label(b, text, 13, selected and "Bold" or "Medium", Theme.Colors.TextPrimary)
			lbl.Size = UDim2.fromScale(1, 1)
			lbl.ZIndex = 108

			b.MouseEnter:Connect(function()
				if not selected then
					Components.tween(b, Theme.Tweens.Fast, { BackgroundTransparency = 0.85 })
				end
			end)
			b.MouseLeave:Connect(function()
				if not selected then
					Components.tween(b, Theme.Tweens.Fast, { BackgroundTransparency = 0.93 })
				end
			end)
			b.MouseButton1Click:Connect(function()
				clearOverlay()
				if onSelect then
					onSelect(code)
				end
			end)
		end

		if q == "" or string.find("original off", q, 1, true) then
			addRow(nil, "🌐  Original (Off)", currentCode == nil)
		end
		for _, lang in ipairs(LANGUAGES) do
			local hay = string.lower(lang.name .. " " .. lang.code)
			if q == "" or string.find(hay, q, 1, true) then
				addRow(lang.code, string.format("%s  %s (%s)", lang.flag, lang.name, lang.code), currentCode == lang.code)
			end
		end
	end

	renderList("")
	searchBox:GetPropertyChangedSignal("Text"):Connect(function()
		renderList(searchBox.Text)
	end)
end

Modals.close = clearOverlay

return Modals

end

__YTM_MODULES["ui/theme"] = function()
local TweenService = game:GetService("TweenService")

local Theme = {}
Theme._registry = setmetatable({}, { __mode = "k" })

function Theme.bind(instance, property, resolve)
	if not instance or not property or type(resolve) ~= "function" then return end
	local properties = Theme._registry[instance]
	if not properties then
		properties = {}
		Theme._registry[instance] = properties
	end
	properties[property] = resolve
	local ok, value = pcall(resolve)
	if ok then pcall(function() instance[property] = value end) end
end

function Theme.refreshBindings()
	for instance, properties in pairs(Theme._registry) do
		if not instance.Parent then
			Theme._registry[instance] = nil
		else
			for property, resolve in pairs(properties) do
				local ok, value = pcall(resolve)
				if ok then pcall(function() instance[property] = value end) end
			end
		end
	end
end

function Theme.colorKey(color, property)
	if property == "TextColor3" then
		for _, key in ipairs({ "TextPrimary", "TextSecondary", "TextMuted", "AccentRed" }) do
			if Theme.Colors[key] == color then return key end
		end
	elseif property == "BackgroundColor3" then
		for _, key in ipairs({ "BgPrimary", "BgElevated", "BgCard", "BgSidebar", "BgModal", "BgSkeleton", "SurfaceHover", "SurfaceActive", "SurfaceHighlight", "PillActiveBg", "PillActiveText", "AccentRed", "ProgressRed" }) do
			if Theme.Colors[key] == color then return key end
		end
	elseif property == "Color" and Theme.Colors.Divider == color then
		return "Divider"
	end
	return nil
end

function Theme.radiusKey(radius)
	for key, value in pairs(Theme.Radii) do
		if value == radius then return key end
	end
	return nil
end

Theme.PRESETS = {
	["YouTube Music Dark"] = {
		BgPrimary = Color3.fromRGB(3, 3, 3),
		BgElevated = Color3.fromRGB(33, 33, 33),
		BgCard = Color3.fromRGB(18, 18, 18),
		BgSidebar = Color3.fromRGB(3, 3, 3),
		BgModal = Color3.fromRGB(33, 33, 33),
		BgSkeleton = Color3.fromRGB(28, 28, 28),
		SurfaceHover = Color3.fromRGB(255, 255, 255),
		SurfaceActive = Color3.fromRGB(45, 45, 45),
		SurfaceHighlight = Color3.fromRGB(255, 255, 255),
		PillActiveBg = Color3.fromRGB(255, 255, 255),
		PillActiveText = Color3.fromRGB(3, 3, 3),
		Divider = Color3.fromRGB(255, 255, 255),
		AccentRed = Color3.fromRGB(255, 0, 0),
		ProgressRed = Color3.fromRGB(255, 0, 0),
		TextPrimary = Color3.fromRGB(255, 255, 255),
		TextSecondary = Color3.fromRGB(170, 170, 170),
		TextMuted = Color3.fromRGB(115, 115, 115),
	},
	["AMOLED Pure Black"] = {
		BgPrimary = Color3.fromRGB(0, 0, 0),
		BgElevated = Color3.fromRGB(12, 12, 12),
		BgCard = Color3.fromRGB(8, 8, 8),
		BgSidebar = Color3.fromRGB(0, 0, 0),
		BgModal = Color3.fromRGB(16, 16, 16),
		BgSkeleton = Color3.fromRGB(18, 18, 18),
		SurfaceHover = Color3.fromRGB(255, 255, 255),
		SurfaceActive = Color3.fromRGB(32, 32, 32),
		SurfaceHighlight = Color3.fromRGB(255, 255, 255),
		PillActiveBg = Color3.fromRGB(255, 255, 255),
		PillActiveText = Color3.fromRGB(0, 0, 0),
		Divider = Color3.fromRGB(255, 255, 255),
		AccentRed = Color3.fromRGB(255, 0, 0),
		ProgressRed = Color3.fromRGB(255, 0, 0),
		TextPrimary = Color3.fromRGB(255, 255, 255),
		TextSecondary = Color3.fromRGB(165, 165, 165),
		TextMuted = Color3.fromRGB(108, 108, 108),
	},
	["Midnight Slate"] = {
		BgPrimary = Color3.fromRGB(11, 15, 23),
		BgElevated = Color3.fromRGB(22, 30, 46),
		BgCard = Color3.fromRGB(17, 24, 38),
		BgSidebar = Color3.fromRGB(10, 14, 22),
		BgModal = Color3.fromRGB(26, 34, 52),
		BgSkeleton = Color3.fromRGB(28, 36, 54),
		SurfaceHover = Color3.fromRGB(240, 246, 255),
		SurfaceActive = Color3.fromRGB(40, 52, 76),
		SurfaceHighlight = Color3.fromRGB(255, 255, 255),
		PillActiveBg = Color3.fromRGB(240, 246, 255),
		PillActiveText = Color3.fromRGB(11, 15, 23),
		Divider = Color3.fromRGB(210, 224, 255),
		AccentRed = Color3.fromRGB(62, 166, 255),
		ProgressRed = Color3.fromRGB(62, 166, 255),
		TextPrimary = Color3.fromRGB(244, 247, 252),
		TextSecondary = Color3.fromRGB(162, 176, 198),
		TextMuted = Color3.fromRGB(106, 120, 144),
	},
	["Crimson Velvet"] = {
		BgPrimary = Color3.fromRGB(16, 6, 10),
		BgElevated = Color3.fromRGB(36, 14, 22),
		BgCard = Color3.fromRGB(25, 10, 16),
		BgSidebar = Color3.fromRGB(14, 5, 9),
		BgModal = Color3.fromRGB(42, 17, 26),
		BgSkeleton = Color3.fromRGB(46, 19, 28),
		SurfaceHover = Color3.fromRGB(255, 236, 242),
		SurfaceActive = Color3.fromRGB(68, 28, 42),
		SurfaceHighlight = Color3.fromRGB(255, 240, 245),
		PillActiveBg = Color3.fromRGB(255, 240, 245),
		PillActiveText = Color3.fromRGB(18, 6, 10),
		Divider = Color3.fromRGB(255, 200, 215),
		AccentRed = Color3.fromRGB(255, 46, 84),
		ProgressRed = Color3.fromRGB(255, 26, 64),
		TextPrimary = Color3.fromRGB(255, 244, 247),
		TextSecondary = Color3.fromRGB(196, 160, 172),
		TextMuted = Color3.fromRGB(132, 98, 110),
	},
}

Theme.Colors = {}
for k, v in pairs(Theme.PRESETS["YouTube Music Dark"]) do
	Theme.Colors[k] = v
end

Theme.Radii = {
	Window = UDim.new(0, 12),
	Card = UDim.new(0, 8),
	Thumb = UDim.new(0, 6),
	MiniThumb = UDim.new(0, 4),
	Modal = UDim.new(0, 12),
	Chip = UDim.new(0, 8),
	Pill = UDim.new(1, 0),
}

Theme.Layout = {
	TopBarHeight = 64,
	PlayerBarHeight = 72,
	SidebarExpanded = 240,
	SidebarCollapsed = 72,
	SidebarItemHeight = 46,
	ChipHeight = 36,
	MinWindowWidth = 640,
	MinWindowHeight = 440,
	DefaultWidth = 1200,
	DefaultHeight = 785,
	MiniThumbSize = 44,
	CardThumbSize = 156,
	RowHeight = 56,
	BottomScrollPad = 40,
}

Theme.Settings = {
	themePreset = "YouTube Music Dark",
	accentHex = "#FF0000",
	adaptiveGradient = true,
	adaptiveIntensity = 0.55,
	windowRadius = 12,
	cardRadius = 8,
	bgTransparency = 0,
	strokeTransparency = 0.86,
	uiScale = 1.0,
	fontFamily = "Michroma",
	density = "Normal",
	animSpeed = "Normal",
	shimmerEnabled = true,
	equalizerEnabled = true,
	hoverZoomEnabled = true,
	notchMode = "HoverExpand",
	toggleKey = "RightShift",
}

local FONT_FAMILIES = {
	Gotham = { Bold = Enum.Font.GothamBold, Medium = Enum.Font.GothamMedium, Regular = Enum.Font.Gotham },
	BuilderSans = { Bold = Enum.Font.BuilderSansBold, Medium = Enum.Font.BuilderSansMedium, Regular = Enum.Font.BuilderSans },
	SourceSans = { Bold = Enum.Font.SourceSansBold, Medium = Enum.Font.SourceSansSemibold, Regular = Enum.Font.SourceSans },
	Arimo = { Bold = Enum.Font.ArimoBold, Medium = Enum.Font.ArimoBold, Regular = Enum.Font.Arimo },
	Arial = { Bold = Enum.Font.ArialBold, Medium = Enum.Font.Arial, Regular = Enum.Font.Arial },
}

local ALL_FONT_MAP = {}
local ALL_FONT_NAMES = {}
for _, item in ipairs(Enum.Font:GetEnumItems()) do
	if item ~= Enum.Font.Unknown then
		ALL_FONT_MAP[item.Name] = item
		table.insert(ALL_FONT_NAMES, item.Name)
	end
end
table.sort(ALL_FONT_NAMES)

function Theme.getAvailableFonts()
	return ALL_FONT_NAMES
end

function Theme.resolveFontEnum(name, weightName)
	local fam = FONT_FAMILIES[name or Theme.FontFamily]
	if fam then
		return fam[weightName] or fam.Regular
	end
	return ALL_FONT_MAP[name or Theme.FontFamily] or Enum.Font.Gotham
end

Theme.FontFamily = "Michroma"

local function makeTweens(mult)
	Theme.Tweens = {
		Fast = TweenInfo.new(0.13 * mult, Enum.EasingStyle.Cubic, Enum.EasingDirection.Out),
		Smooth = TweenInfo.new(0.21 * mult, Enum.EasingStyle.Quint, Enum.EasingDirection.Out),
		Slow = TweenInfo.new(0.24 * mult, Enum.EasingStyle.Quint, Enum.EasingDirection.Out),
		Plasticine = TweenInfo.new(0.22 * mult, Enum.EasingStyle.Quint, Enum.EasingDirection.Out),
		PlasticineIn = TweenInfo.new(0.16 * mult, Enum.EasingStyle.Cubic, Enum.EasingDirection.Out),
		Minimize = TweenInfo.new(0.20 * mult, Enum.EasingStyle.Quint, Enum.EasingDirection.Out),
	}
end

makeTweens(1.0)

function Theme.hexToColor3(hex, fallback)
	if type(hex) ~= "string" then
		return fallback or Theme.Colors.AccentRed
	end
	local clean = hex:gsub("#", ""):gsub("%s+", "")
	if #clean ~= 6 then
		return fallback or Theme.Colors.AccentRed
	end
	local r = tonumber(clean:sub(1, 2), 16)
	local g = tonumber(clean:sub(3, 4), 16)
	local b = tonumber(clean:sub(5, 6), 16)
	if not r or not g or not b then
		return fallback or Theme.Colors.AccentRed
	end
	return Color3.fromRGB(r, g, b)
end

function Theme.applyFont(inst, weightName)
	Theme.bind(inst, "Font", function()
		return Theme.resolveFontEnum(Theme.FontFamily, weightName)
	end)
end

function Theme.applySettings(ui)
	if type(ui) ~= "table" then
		return
	end
	Theme.Settings = ui

	local presetName = ui.themePreset or "YouTube Music Dark"
	local base = Theme.PRESETS[presetName] or Theme.PRESETS["YouTube Music Dark"]
	for k, v in pairs(base) do
		Theme.Colors[k] = v
	end

	if type(ui.accentHex) == "string" and #ui.accentHex >= 6 then
		local accent = Theme.hexToColor3(ui.accentHex, base.AccentRed)
		Theme.Colors.AccentRed = accent
		Theme.Colors.ProgressRed = accent
	end

	local wRad = math.clamp(tonumber(ui.windowRadius) or 12, 0, 24)
	local cRad = math.clamp(tonumber(ui.cardRadius) or 8, 0, 18)
	Theme.Radii.Window = UDim.new(0, wRad)
	Theme.Radii.Modal = UDim.new(0, math.max(8, wRad))
	Theme.Radii.Card = UDim.new(0, cRad)
	Theme.Radii.Thumb = UDim.new(0, math.max(4, cRad - 2))
	Theme.Radii.Chip = UDim.new(0, math.max(4, cRad))

	Theme.FontFamily = (FONT_FAMILIES[ui.fontFamily] or ALL_FONT_MAP[ui.fontFamily]) and ui.fontFamily or "Michroma"

	local density = ui.density or "Normal"
	if density == "Compact" then
		Theme.Layout.RowHeight = 48
		Theme.Layout.CardThumbSize = 142
	elseif density == "Comfortable" then
		Theme.Layout.RowHeight = 64
		Theme.Layout.CardThumbSize = 168
	else
		Theme.Layout.RowHeight = 56
		Theme.Layout.CardThumbSize = 156
	end

	local speed = ui.animSpeed or "Normal"
	local mult = speed == "Instant" and 0.02
		or (speed == "Fast" and 0.65
		or (speed == "Slow" and 1.55 or 1.0))
	makeTweens(mult)
	Theme.refreshBindings()
end

return Theme

end

__YTM_MODULES["ui/views/audio_service"] = function()
local UserInputService = game:GetService("UserInputService")

local Theme = require("ui/theme")
local Icons = require("ui/icons")
local Components = require("ui/components")
local Player = require("core/player")
local AudioMonitor = require("core/audio_monitor")
local Scheduler = require("core/scheduler")

local AudioServiceView = {}

local function formatGain(vol)
	if vol <= 0.001 then
		return "MUTED"
	end
	local pct = math.floor(vol * 100 + 0.5)
	local db = 20 * math.log10(vol)
	return string.format("%d%% · %.1f dB", pct, db)
end

local function shortPath(s)
	local p = s.Parent
	local parts = {}
	for _ = 1, 3 do
		if not p or p == game then break end
		table.insert(parts, 1, p.Name)
		p = p.Parent
	end
	return #parts > 0 and table.concat(parts, " › ") or "SoundService"
end

function AudioServiceView.create(parent)
	local masterScale, muteCharSfx = AudioMonitor.getSettings()
	local filterMode = "game" -- "game" | "playing" | "all"
	local activeDrag = nil -- { kind = "master" | "row", entry = rowEntry?, track = GuiObject }
	local rowPool = {}
	local activeCount = 0
	local meterOff = nil

	local scroll = Instance.new("ScrollingFrame")
	scroll.Name = "AudioServiceView"
	scroll.Size = UDim2.fromScale(1, 1)
	scroll.BackgroundTransparency = 1
	scroll.BorderSizePixel = 0
	scroll.ScrollBarThickness = 4
	scroll.ScrollBarImageColor3 = Theme.Colors.TextMuted
	scroll.ScrollBarImageTransparency = 0.75
	scroll.CanvasSize = UDim2.new(0, 0, 0, 0)
	scroll.AutomaticCanvasSize = Enum.AutomaticSize.Y
	scroll.ClipsDescendants = true
	scroll.Visible = false
	scroll.Parent = parent
	Components.padding(scroll, 22, 28, Theme.Layout.BottomScrollPad, 28)
	Components.listLayout(scroll, Enum.FillDirection.Vertical, 12)

	-- MD3 Header Control Card (uses strictly Theme.Colors)
	local header = Instance.new("Frame")
	header.LayoutOrder = 0
	header.Size = UDim2.new(1, 0, 0, 172)
	header.BackgroundColor3 = Theme.Colors.BgElevated
	header.BackgroundTransparency = 0.1
	header.BorderSizePixel = 0
	header.Parent = scroll
	Components.corner(header, UDim.new(0, 14))
	Components.padding(header, 16, 18, 14, 18)

	local hIconWrap = Instance.new("Frame")
	hIconWrap.Size = UDim2.fromOffset(36, 36)
	hIconWrap.BackgroundColor3 = Theme.Colors.AccentRed
	hIconWrap.BackgroundTransparency = 0.85
	hIconWrap.BorderSizePixel = 0
	hIconWrap.Parent = header
	Components.corner(hIconWrap, UDim.new(0, 10))

	local hIcon = Instance.new("ImageLabel")
	hIcon.AnchorPoint = Vector2.new(0.5, 0.5)
	hIcon.Position = UDim2.fromScale(0.5, 0.5)
	hIcon.Size = UDim2.fromOffset(18, 18)
	hIcon.BackgroundTransparency = 1
	hIcon.Parent = hIconWrap
	Icons.apply(hIcon, "volume_high", Theme.Colors.AccentRed)

	local hTitle = Components.label(header, "AudioService", 19, "Bold", Theme.Colors.TextPrimary)
	hTitle.Position = UDim2.fromOffset(48, 0)
	hTitle.Size = UDim2.new(1, -340, 0, 22)

	local hSub = Components.label(header, "Scanning sounds...", 12, "Regular", Theme.Colors.TextSecondary)
	hSub.Position = UDim2.fromOffset(48, 20)
	hSub.Size = UDim2.new(1, -340, 0, 16)

	local actionsRow = Instance.new("Frame")
	actionsRow.AnchorPoint = Vector2.new(1, 0)
	actionsRow.Position = UDim2.new(1, 0, 0, 2)
	actionsRow.Size = UDim2.fromOffset(310, 32)
	actionsRow.BackgroundTransparency = 1
	actionsRow.Parent = header
	Components.listLayout(actionsRow, Enum.FillDirection.Horizontal, 6, Enum.HorizontalAlignment.Right, Enum.VerticalAlignment.Center)

	-- Master Game Volume Slider Box
	local masterBox = Instance.new("Frame")
	masterBox.Position = UDim2.fromOffset(0, 50)
	masterBox.Size = UDim2.new(1, 0, 0, 44)
	masterBox.BackgroundColor3 = Theme.Colors.BgCard
	masterBox.BackgroundTransparency = 0.2
	masterBox.BorderSizePixel = 0
	masterBox.Parent = header
	Components.corner(masterBox, UDim.new(0, 10))
	Components.padding(masterBox, 0, 14, 0, 14)

	local mLbl = Components.label(masterBox, "Other game sounds", 13, "Medium", Theme.Colors.TextPrimary)
	mLbl.Size = UDim2.fromOffset(148, 44)

	local mReadout = Components.label(masterBox, formatGain(masterScale), 11, "Bold", Theme.Colors.TextPrimary)
	mReadout.AnchorPoint = Vector2.new(1, 0.5)
	mReadout.Position = UDim2.fromScale(1, 0.5)
	mReadout.Size = UDim2.fromOffset(102, 20)
	mReadout.TextXAlignment = Enum.TextXAlignment.Right

	local mSlHit = Instance.new("TextButton")
	mSlHit.AnchorPoint = Vector2.new(0, 0.5)
	mSlHit.Position = UDim2.new(0, 154, 0.5, 0)
	mSlHit.Size = UDim2.new(1, -264, 0, 28)
	mSlHit.BackgroundTransparency = 1
	mSlHit.Text = ""
	mSlHit.Parent = masterBox

	local mTrack = Instance.new("Frame")
	mTrack.AnchorPoint = Vector2.new(0, 0.5)
	mTrack.Position = UDim2.fromScale(0, 0.5)
	mTrack.Size = UDim2.new(1, 0, 0, 6)
	mTrack.BackgroundColor3 = Theme.Colors.SurfaceActive
	mTrack.BorderSizePixel = 0
	mTrack.Parent = mSlHit
	Components.corner(mTrack, Theme.Radii.Pill)

	local mFill = Instance.new("Frame")
	mFill.Size = UDim2.fromScale(masterScale, 1)
	mFill.BackgroundColor3 = Theme.Colors.AccentRed
	mFill.BorderSizePixel = 0
	mFill.Parent = mTrack
	Components.corner(mFill, Theme.Radii.Pill)

	local mKnob = Instance.new("Frame")
	mKnob.AnchorPoint = Vector2.new(0.5, 0.5)
	mKnob.Position = UDim2.fromScale(1, 0.5)
	mKnob.Size = UDim2.fromOffset(14, 14)
	mKnob.BackgroundColor3 = Theme.Colors.TextPrimary
	mKnob.BorderSizePixel = 0
	mKnob.Parent = mFill
	Components.corner(mKnob, Theme.Radii.Pill)

	local refresh
	local muteAllBtn, muteAllLbl

	local function syncMasterVisual()
		masterScale = select(1, AudioMonitor.getSettings())
		mFill.Size = UDim2.fromScale(masterScale, 1)
		mFill.BackgroundColor3 = masterScale > 0.001 and Theme.Colors.AccentRed or Theme.Colors.TextMuted
		mReadout.Text = masterScale <= 0.001 and "ALL MUTED" or formatGain(masterScale)
		mReadout.TextColor3 = masterScale <= 0.001 and Theme.Colors.AccentRed or Theme.Colors.TextPrimary
		if muteAllLbl then
			muteAllLbl.Text = masterScale <= 0.001 and "Unmute All" or "Mute All"
		end
	end

	muteAllBtn, muteAllLbl = Components.pillChip(actionsRow, "Mute All", true, function()
		local target = AudioMonitor.getSettings() <= 0.001 and 1 or 0
		AudioMonitor.setMasterVolume(target, true)
		syncMasterVisual()
		Player.toast(target == 0 and "Muted all other game sounds" or "Unmuted game sounds")
		refresh()
	end)
	muteAllBtn.Size = UDim2.fromOffset(0, 30)
	muteAllBtn.LayoutOrder = 1
	syncMasterVisual()

	local restoreBtn = Components.pillChip(actionsRow, "Restore Defaults", false, function()
		AudioMonitor.restoreDefaults()
		syncMasterVisual()
		Player.toast("Restored all sounds to game defaults")
		refresh()
	end)
	restoreBtn.Size = UDim2.fromOffset(0, 30)
	restoreBtn.LayoutOrder = 2

	local refBtn = Components.iconButton(actionsRow, "refresh", 30, 16, function()
		refresh()
	end)
	refBtn.BackgroundColor3 = Theme.Colors.SurfaceActive
	refBtn.BackgroundTransparency = 0
	refBtn.LayoutOrder = 3
	Components.corner(refBtn, Theme.Radii.Pill)

	mSlHit.MouseButton1Down:Connect(function(x)
		activeDrag = { kind = "master", track = mTrack }
		local r = math.clamp((x - mTrack.AbsolutePosition.X) / math.max(1, mTrack.AbsoluteSize.X), 0, 1)
		AudioMonitor.setMasterVolume(r, false)
		syncMasterVisual()
	end)

	-- Filter pills + Walk/Humanoid SFX switch row
	local bottomRow = Instance.new("Frame")
	bottomRow.Position = UDim2.fromOffset(0, 106)
	bottomRow.Size = UDim2.new(1, 0, 0, 32)
	bottomRow.BackgroundTransparency = 1
	bottomRow.Parent = header

	local filterRow = Instance.new("Frame")
	filterRow.Size = UDim2.new(0.56, 0, 1, 0)
	filterRow.BackgroundTransparency = 1
	filterRow.Parent = bottomRow
	Components.listLayout(filterRow, Enum.FillDirection.Horizontal, 6, Enum.HorizontalAlignment.Left, Enum.VerticalAlignment.Center)

	local sfxWrap = Instance.new("Frame")
	sfxWrap.AnchorPoint = Vector2.new(1, 0.5)
	sfxWrap.Position = UDim2.fromScale(1, 0.5)
	sfxWrap.Size = UDim2.fromOffset(220, 30)
	sfxWrap.BackgroundTransparency = 1
	sfxWrap.Parent = bottomRow

	local sfxLbl = Components.label(sfxWrap, "Mute Walk / Player SFX", 12, "Medium", Theme.Colors.TextSecondary)
	sfxLbl.Size = UDim2.new(1, -48, 1, 0)
	sfxLbl.TextXAlignment = Enum.TextXAlignment.Right

	local sfxTrack = Instance.new("TextButton")
	sfxTrack.AnchorPoint = Vector2.new(1, 0.5)
	sfxTrack.Position = UDim2.fromScale(1, 0.5)
	sfxTrack.Size = UDim2.fromOffset(40, 22)
	sfxTrack.BackgroundColor3 = muteCharSfx and Theme.Colors.AccentRed or Theme.Colors.SurfaceActive
	sfxTrack.Text = ""
	sfxTrack.AutoButtonColor = false
	sfxTrack.Parent = sfxWrap
	Components.corner(sfxTrack, Theme.Radii.Pill)

	local sfxDot = Instance.new("Frame")
	sfxDot.AnchorPoint = Vector2.new(0, 0.5)
	sfxDot.Position = muteCharSfx and UDim2.new(1, -19, 0.5, 0) or UDim2.new(0, 3, 0.5, 0)
	sfxDot.Size = UDim2.fromOffset(16, 16)
	sfxDot.BackgroundColor3 = Theme.Colors.TextPrimary
	sfxDot.BorderSizePixel = 0
	sfxDot.Parent = sfxTrack
	Components.corner(sfxDot, Theme.Radii.Pill)

	sfxTrack.MouseButton1Click:Connect(function()
		muteCharSfx = not muteCharSfx
		AudioMonitor.setMuteCharacterSfx(muteCharSfx, true)
		Components.tween(sfxTrack, Theme.Tweens.Fast, {
			BackgroundColor3 = muteCharSfx and Theme.Colors.AccentRed or Theme.Colors.SurfaceActive,
		})
		Components.tween(sfxDot, Theme.Tweens.Fast, {
			Position = muteCharSfx and UDim2.new(1, -19, 0.5, 0) or UDim2.new(0, 3, 0.5, 0),
		})
		refresh()
	end)

	local list = Instance.new("Frame")
	list.LayoutOrder = 1
	list.Size = UDim2.new(1, 0, 0, 0)
	list.AutomaticSize = Enum.AutomaticSize.Y
	list.BackgroundTransparency = 1
	list.Parent = scroll
	Components.listLayout(list, Enum.FillDirection.Vertical, 6)

	local emptyCard = Instance.new("Frame")
	emptyCard.Size = UDim2.new(1, 0, 0, 68)
	emptyCard.BackgroundColor3 = Theme.Colors.BgElevated
	emptyCard.BackgroundTransparency = 0.2
	emptyCard.BorderSizePixel = 0
	emptyCard.Visible = false
	emptyCard.Parent = list
	Components.corner(emptyCard, UDim.new(0, 12))
	local emptyLbl = Components.label(emptyCard, "No active game sounds right now.", 13, "Regular", Theme.Colors.TextSecondary)
	emptyLbl.Size = UDim2.fromScale(1, 1)
	emptyLbl.TextXAlignment = Enum.TextXAlignment.Center

	local filterChips = {}
	local function setFilter(mode)
		filterMode = mode
		for k, b in pairs(filterChips) do
			Components.setChipSelected(b, k == mode)
		end
		refresh()
	end
	for idx, def in ipairs({
		{ id = "game", label = "Game audio" },
		{ id = "playing", label = "Playing now" },
		{ id = "all", label = "All incl. SFX" },
	}) do
		local c = Components.pillChip(filterRow, def.label, def.id == filterMode, function()
			setFilter(def.id)
		end)
		c.Size = UDim2.fromOffset(0, 28)
		c.LayoutOrder = idx
		filterChips[def.id] = c
	end

	-- Create pooled row card ONCE (zero Destroy/Create lag on refresh)
	local function getOrCreateRow(index)
		if rowPool[index] then
			return rowPool[index]
		end

		local card = Instance.new("Frame")
		card.LayoutOrder = index
		card.Size = UDim2.new(1, 0, 0, 56)
		card.BackgroundColor3 = Theme.Colors.BgElevated
		card.BackgroundTransparency = 0.16
		card.BorderSizePixel = 0
		card.Visible = false
		card.Parent = list
		Components.corner(card, UDim.new(0, 12))
		Components.padding(card, 8, 14, 8, 14)

		local dot = Instance.new("Frame")
		dot.AnchorPoint = Vector2.new(0, 0.5)
		dot.Position = UDim2.fromScale(0, 0.5)
		dot.Size = UDim2.fromOffset(8, 8)
		dot.BackgroundColor3 = Theme.Colors.AccentRed
		dot.BorderSizePixel = 0
		dot.Parent = card
		Components.corner(dot, Theme.Radii.Pill)

		local nameLbl = Components.label(card, "", 13, "Bold", Theme.Colors.TextPrimary)
		nameLbl.Position = UDim2.fromOffset(18, 2)
		nameLbl.Size = UDim2.new(0.46, -24, 0, 18)

		local subLbl = Components.label(card, "", 11, "Regular", Theme.Colors.TextMuted)
		subLbl.Position = UDim2.fromOffset(18, 20)
		subLbl.Size = UDim2.new(0.46, -24, 0, 16)

		local slHit = Instance.new("TextButton")
		slHit.AnchorPoint = Vector2.new(1, 0.5)
		slHit.Position = UDim2.new(1, -138, 0.5, 0)
		slHit.Size = UDim2.new(0.28, 0, 0, 26)
		slHit.BackgroundTransparency = 1
		slHit.Text = ""
		slHit.Parent = card

		local slTrack = Instance.new("Frame")
		slTrack.AnchorPoint = Vector2.new(0, 0.5)
		slTrack.Position = UDim2.fromScale(0, 0.5)
		slTrack.Size = UDim2.new(1, 0, 0, 5)
		slTrack.BackgroundColor3 = Theme.Colors.SurfaceActive
		slTrack.BorderSizePixel = 0
		slTrack.Parent = slHit
		Components.corner(slTrack, Theme.Radii.Pill)

		local slFill = Instance.new("Frame")
		slFill.Size = UDim2.fromScale(1, 1)
		slFill.BackgroundColor3 = Theme.Colors.AccentRed
		slFill.BorderSizePixel = 0
		slFill.Parent = slTrack
		Components.corner(slFill, Theme.Radii.Pill)

		local slKnob = Instance.new("Frame")
		slKnob.AnchorPoint = Vector2.new(0.5, 0.5)
		slKnob.Position = UDim2.fromScale(1, 0.5)
		slKnob.Size = UDim2.fromOffset(12, 12)
		slKnob.BackgroundColor3 = Theme.Colors.TextPrimary
		slKnob.BorderSizePixel = 0
		slKnob.Parent = slFill
		Components.corner(slKnob, Theme.Radii.Pill)

		local dbBadge = Instance.new("Frame")
		dbBadge.AnchorPoint = Vector2.new(1, 0.5)
		dbBadge.Position = UDim2.new(1, -40, 0.5, 0)
		dbBadge.Size = UDim2.fromOffset(92, 24)
		dbBadge.BackgroundColor3 = Theme.Colors.BgCard
		dbBadge.BorderSizePixel = 0
		dbBadge.Parent = card
		Components.corner(dbBadge, UDim.new(0, 8))

		local dbLbl = Components.label(dbBadge, "0 dB", 11, "Bold", Theme.Colors.TextPrimary)
		dbLbl.Size = UDim2.fromScale(1, 1)
		dbLbl.TextXAlignment = Enum.TextXAlignment.Center

		local entry = {
			card = card,
			dot = dot,
			nameLbl = nameLbl,
			subLbl = subLbl,
			slTrack = slTrack,
			slFill = slFill,
			dbLbl = dbLbl,
			sound = nil,
			maxVol = 1,
		}

		local muteBtn, muteIcon
		muteBtn, muteIcon = Components.iconButton(card, "volume_high", 32, 16, function()
			local s = entry.sound
			if not s or not s.Parent then return end
			AudioMonitor.toggleSoundMute(s)
			entry.sync()
		end)
		muteBtn.AnchorPoint = Vector2.new(1, 0.5)
		muteBtn.Position = UDim2.new(1, 0, 0.5, 0)
		muteBtn.BackgroundColor3 = Theme.Colors.SurfaceActive
		muteBtn.BackgroundTransparency = 0
		Components.corner(muteBtn, Theme.Radii.Pill)
		entry.muteBtn = muteBtn
		entry.muteIcon = muteIcon

		function entry.sync()
			local s = entry.sound
			if not s or not s.Parent then return end
			local playing = s.IsPlaying or s.Playing
			local muted = s.Volume <= 0.001
			entry.dot.BackgroundColor3 = muted and Theme.Colors.AccentRed or (playing and Color3.fromRGB(74, 222, 128) or Theme.Colors.TextMuted)
			entry.subLbl.Text = (playing and "LIVE · " or "") .. shortPath(s)
			entry.slFill.Size = UDim2.fromScale(math.clamp(s.Volume / entry.maxVol, 0, 1), 1)
			entry.slFill.BackgroundColor3 = muted and Theme.Colors.TextMuted or Theme.Colors.AccentRed
			entry.dbLbl.Text = formatGain(s.Volume)
			entry.dbLbl.TextColor3 = muted and Theme.Colors.TextMuted or Theme.Colors.TextPrimary
			if entry.lastMuted ~= muted then
				entry.lastMuted = muted
				Icons.apply(entry.muteIcon, muted and "volume_mute" or "volume_high", muted and Theme.Colors.AccentRed or Theme.Colors.TextPrimary)
			end
		end

		slHit.MouseButton1Down:Connect(function(x)
			if not entry.sound or not entry.sound.Parent then return end
			activeDrag = { kind = "row", entry = entry, track = slTrack }
			local r = math.clamp((x - slTrack.AbsolutePosition.X) / math.max(1, slTrack.AbsoluteSize.X), 0, 1)
			AudioMonitor.setSoundVolume(entry.sound, r * entry.maxVol)
			entry.sync()
		end)

		rowPool[index] = entry
		return entry
	end

	-- Single shared global drag listener (zero connection leaks).
	UserInputService.InputChanged:Connect(function(inp)
		if not activeDrag or inp.UserInputType ~= Enum.UserInputType.MouseMovement then
			return
		end
		local tr = activeDrag.track
		local r = math.clamp((inp.Position.X - tr.AbsolutePosition.X) / math.max(1, tr.AbsoluteSize.X), 0, 1)
		if activeDrag.kind == "master" then
			AudioMonitor.setMasterVolume(r, false)
			syncMasterVisual()
			for i = 1, activeCount do
				rowPool[i].sync()
			end
		elseif activeDrag.kind == "row" and activeDrag.entry then
			local e = activeDrag.entry
			if e.sound and e.sound.Parent then
				AudioMonitor.setSoundVolume(e.sound, r * e.maxVol)
				e.sync()
			end
		end
	end)
	UserInputService.InputEnded:Connect(function(inp)
		if activeDrag and inp.UserInputType == Enum.UserInputType.MouseButton1 then
			if activeDrag.kind == "master" then
				AudioMonitor.setMasterVolume(AudioMonitor.getSettings(), true)
			end
			activeDrag = nil
		end
	end)

	local function startMeter()
		if meterOff then return end
		meterOff = Scheduler.add("audio-service-meter", function()
			if not scroll.Visible or not scroll.Parent then
				meterOff = nil
				return false
			end
			for i = 1, activeCount do
				local e = rowPool[i]
				if e and e.sound and e.sound.Parent and (not activeDrag or activeDrag.entry ~= e) then
					e.sync()
				end
			end
			return true
		end, 0.35)
	end

	refresh = function()
		syncMasterVisual()
		local snap = AudioMonitor.getSnapshot(filterMode)
		hSub.Text = string.format("%d playing · %d hidden SFX · %d total tracked", snap.liveCount, snap.hiddenSfx, snap.totalCount)

		local items = snap.items
		local count = math.min(#items, 24)
		activeCount = count
		emptyCard.Visible = count == 0

		for i = 1, count do
			local s = items[i]
			local e = getOrCreateRow(i)
			e.sound = s
			e.maxVol = math.max(1, math.ceil(math.max(AudioMonitor.getOriginalVolume(s), s.Volume)))
			e.nameLbl.Text = s.Name ~= "" and s.Name or "Sound"
			e.sync()
			e.card.Visible = true
		end
		for i = count + 1, #rowPool do
			rowPool[i].sound = nil
			rowPool[i].card.Visible = false
		end

		startMeter()
	end

	AudioMonitor.onChange(function()
		if scroll.Visible then
			refresh()
		end
	end)

	return {
		frame = scroll,
		refresh = refresh,
	}
end

return AudioServiceView

end

__YTM_MODULES["ui/views/explore_library"] = function()
local Http = require("core/http")
local Config = require("core/config")
local Player = require("core/player")
local Theme = require("ui/theme")
local Icons = require("ui/icons")
local Components = require("ui/components")

local ExploreLibrary = {}

function ExploreLibrary.createExplore(parent, onMore, onCollectionOpen, onCollectionPlay)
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
	Components.padding(scroll, 22, 28, Theme.Layout.BottomScrollPad, 28)
	Components.listLayout(scroll, Enum.FillDirection.Vertical, 22)

	local body = Instance.new("Frame")
	body.Size = UDim2.new(1, 0, 0, 0)
	body.AutomaticSize = Enum.AutomaticSize.Y
	body.BackgroundTransparency = 1
	body.Parent = scroll
	Components.listLayout(body, Enum.FillDirection.Vertical, 26)

	local function clear()
		for _, c in ipairs(body:GetChildren()) do
			if not c:IsA("UIListLayout") then
				c:Destroy()
			end
		end
	end

	local loadMainExplore
	local loadMoodCategory

	local function renderSection(sec, order)
		local wrap = Instance.new("Frame")
		wrap.LayoutOrder = order
		wrap.Size = UDim2.new(1, 0, 0, 0)
		wrap.AutomaticSize = Enum.AutomaticSize.Y
		wrap.BackgroundTransparency = 1
		wrap.Parent = body
		Components.listLayout(wrap, Enum.FillDirection.Vertical, 12)

		local header = Instance.new("Frame")
		header.Size = UDim2.new(1, 0, 0, 30)
		header.BackgroundTransparency = 1
		header.Parent = wrap

		local h = Components.label(header, sec.title or "Explore", 21, "Bold", Theme.Colors.TextPrimary)
		h.Size = UDim2.new(1, -110, 1, 0)

		if sec.items and #sec.items > 0 then
			local playAll = Components.pillChip(header, "Play all", false, function()
				if sec.items[1].itemType and onCollectionPlay then
					onCollectionPlay(sec.items[1])
				else
					Player.playTrack(sec.items[1], sec.items, 1)
				end
			end)
			playAll.AnchorPoint = Vector2.new(1, 0.5)
			playAll.Position = UDim2.new(1, 0, 0.5, 0)
			playAll.Size = UDim2.fromOffset(0, 30)
		end

		if sec.layout == "grid" then
			local list = Instance.new("Frame")
			list.Size = UDim2.new(1, 0, 0, 0)
			list.AutomaticSize = Enum.AutomaticSize.Y
			list.BackgroundTransparency = 1
			list.Parent = wrap
			Components.listLayout(list, Enum.FillDirection.Vertical, 2)
			for i = 1, math.min(#sec.items, 15) do
				local item = sec.items[i]
				local isCur = Player.currentTrack and Player.currentTrack.id == item.id
				local r
				if item.itemType then
					r = Components.collectionRow(list, item, i, onCollectionOpen, onCollectionPlay, onCollectionOpen)
				else
					r = Components.trackRow(list, item, i, isCur, function()
						Player.playTrack(item, sec.items, i)
					end, onMore, {
						showIndex = true,
						inlineActions = true,
						onLike = function(tr)
							Player.toggleLike(tr)
						end,
					})
				end
				r.frame.LayoutOrder = i
				Player.loadThumb(item.id, item.thumbnail, r.thumb)
			end
		else
			local isVideo = tostring(sec.title or ""):lower():find("video", 1, true) ~= nil
			local cardH = isVideo and math.floor(Theme.Layout.CardThumbSize * 1.44 * 9 / 16) or Theme.Layout.CardThumbSize
			local shelf = Instance.new("ScrollingFrame")
			shelf.Size = UDim2.new(1, 0, 0, cardH + 64)
			shelf.BackgroundTransparency = 1
			shelf.BorderSizePixel = 0
			shelf.ScrollBarThickness = 3
			shelf.ScrollingDirection = Enum.ScrollingDirection.X
			shelf.CanvasSize = UDim2.new(0, 0, 0, 0)
			shelf.AutomaticCanvasSize = Enum.AutomaticSize.X
			shelf.Parent = wrap
			Components.listLayout(shelf, Enum.FillDirection.Horizontal, 16)
			Components.enableHorizontalWheel(shelf)

			for i, item in ipairs(sec.items or {}) do
				local playItem = function()
					if item.itemType and onCollectionPlay then
						onCollectionPlay(item)
					else
						Player.playTrack(item, sec.items, i)
					end
				end
				local card = Components.card(shelf, item, Theme.Layout.CardThumbSize, playItem, item.itemType and onCollectionOpen or onMore, {
					aspect16x9 = isVideo,
					onTitleClick = item.itemType and onCollectionOpen or nil,
				})
				card.frame.LayoutOrder = i
				Player.loadThumb(item.id, item.thumbnail, card.thumb, isVideo and 16 / 9 or 1)
			end
		end
	end

	loadMoodCategory = function(tile)
		clear()
		local backBtn = Components.pillChip(body, "<  Back to Explore", false, function()
			loadMainExplore()
		end)
		backBtn.LayoutOrder = 1

		local title = Components.label(body, tile.label or "Mood", 24, "Bold", Theme.Colors.TextPrimary)
		title.LayoutOrder = 2
		title.Size = UDim2.new(1, 0, 0, 32)

		task.spawn(function()
			local url = Config.WORKER_URL .. "/home?browseId=" .. Http.urlEncode(tile.browseId)
			if tile.params then
				url = url .. "&params=" .. Http.urlEncode(tile.params)
			end
			local data = Http.getJson(url)
			if not body.Parent then
				return
			end
			if not data or #(data.sections or {}) == 0 then
				local empty = Components.label(body, "No tracks in this category yet.", 14, "Regular", Theme.Colors.TextSecondary)
				empty.LayoutOrder = 3
				empty.Size = UDim2.new(1, 0, 0, 28)
				return
			end
			for i, sec in ipairs(data.sections) do
				renderSection(sec, i + 2)
			end
		end)
	end

	loadMainExplore = function()
		clear()
		local loading = Components.label(body, "Loading Explore...", 15, "Medium", Theme.Colors.TextSecondary)
		loading.Size = UDim2.new(1, 0, 0, 30)

		task.spawn(function()
			local data, chartsData, phonkData, indieData = nil, nil, nil, nil
			local pending = 4
			task.spawn(function()
				data = Http.getJson(Config.WORKER_URL .. "/home?browseId=FEmusic_explore")
				pending = pending - 1
			end)
			task.spawn(function()
				chartsData = Http.getJson(Config.WORKER_URL .. "/search?q=global+top+charts+2026&type=songs")
				pending = pending - 1
			end)
			task.spawn(function()
				phonkData = Http.getJson(Config.WORKER_URL .. "/search?q=electronic+phonk+synthwave&type=songs")
				pending = pending - 1
			end)
			task.spawn(function()
				indieData = Http.getJson(Config.WORKER_URL .. "/search?q=indie+alternative+chill&type=songs")
				pending = pending - 1
			end)
			while pending > 0 do
				task.wait(0.03)
			end
			if not body.Parent then
				return
			end
			clear()

			local nextOrder = 1
			local seenIds = {}
			local function dedupItems(items)
				local out = {}
				for _, it in ipairs(items or {}) do
					if it.id and not it.isVideo and not seenIds[it.id] then
						seenIds[it.id] = true
						table.insert(out, it)
					end
				end
				return out
			end

			if chartsData and chartsData.items then
				local items = dedupItems(chartsData.items)
				if #items > 0 then
					renderSection({ title = "Global Top Charts", layout = "grid", items = items }, nextOrder)
					nextOrder += 1
				end
			end

			if data and data.moods and #data.moods > 0 then
				local mWrap = Instance.new("Frame")
				mWrap.LayoutOrder = nextOrder
				mWrap.Size = UDim2.new(1, 0, 0, 0)
				mWrap.AutomaticSize = Enum.AutomaticSize.Y
				mWrap.BackgroundTransparency = 1
				mWrap.Parent = body
				Components.listLayout(mWrap, Enum.FillDirection.Vertical, 14)

				local mh = Components.label(mWrap, "Moods & genres", 21, "Bold", Theme.Colors.TextPrimary)
				mh.Size = UDim2.new(1, 0, 0, 28)

				local gridFrame = Instance.new("Frame")
				gridFrame.Size = UDim2.new(1, 0, 0, 0)
				gridFrame.AutomaticSize = Enum.AutomaticSize.Y
				gridFrame.BackgroundTransparency = 1
				gridFrame.Parent = mWrap

				local grid = Instance.new("UIGridLayout")
				grid.CellSize = UDim2.fromOffset(176, 48)
				grid.CellPadding = UDim2.fromOffset(12, 12)
				grid.SortOrder = Enum.SortOrder.LayoutOrder
				grid.Parent = gridFrame

				for idx, tile in ipairs(data.moods) do
					local tBtn = Components.moodTile(gridFrame, tile, loadMoodCategory)
					tBtn.LayoutOrder = idx
				end
				nextOrder += 1
			end

			if phonkData and phonkData.items then
				local items = dedupItems(phonkData.items)
				if #items > 0 then
					renderSection({ title = "Electronic & Phonk", layout = "carousel", items = items }, nextOrder)
					nextOrder += 1
				end
			end

			if indieData and indieData.items then
				local items = dedupItems(indieData.items)
				if #items > 0 then
					renderSection({ title = "Indie & Chill", layout = "carousel", items = items }, nextOrder)
					nextOrder += 1
				end
			end

			for _, sec in ipairs((data and data.sections) or {}) do
				local lower = string.lower(tostring(sec.title or ""))
				if not lower:find("video", 1, true) then
					local items = dedupItems(sec.items)
					if #items > 0 then
						renderSection({ title = sec.title, layout = sec.layout, items = items }, nextOrder)
						nextOrder += 1
					end
				end
			end
		end)
	end

	return {
		frame = scroll,
		load = loadMainExplore,
	}
end

function ExploreLibrary.createLibrary(parent, callbacks)
	local onMore = callbacks and callbacks.onMore
	local onNewPlaylist = callbacks and callbacks.onNewPlaylist
	local onRenamePlaylist = callbacks and callbacks.onRenamePlaylist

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
	Components.padding(scroll, 22, 28, Theme.Layout.BottomScrollPad, 28)
	Components.listLayout(scroll, Enum.FillDirection.Vertical, 20)

	local headerBar = Instance.new("Frame")
	headerBar.LayoutOrder = 1
	headerBar.Size = UDim2.new(1, 0, 0, 42)
	headerBar.BackgroundTransparency = 1
	headerBar.Parent = scroll

	local tabs = Instance.new("Frame")
	tabs.Size = UDim2.new(1, -150, 1, 0)
	tabs.BackgroundTransparency = 1
	tabs.Parent = headerBar
	Components.listLayout(tabs, Enum.FillDirection.Horizontal, 10, Enum.HorizontalAlignment.Left, Enum.VerticalAlignment.Center)

	local newPlBtn = Components.pillChip(headerBar, "+  New playlist", true, function()
		if onNewPlaylist then
			onNewPlaylist()
		end
	end)
	newPlBtn.AnchorPoint = Vector2.new(1, 0.5)
	newPlBtn.Position = UDim2.new(1, 0, 0.5, 0)

	local body = Instance.new("Frame")
	body.LayoutOrder = 2
	body.Size = UDim2.new(1, 0, 0, 0)
	body.AutomaticSize = Enum.AutomaticSize.Y
	body.BackgroundTransparency = 1
	body.Parent = scroll
	Components.listLayout(body, Enum.FillDirection.Vertical, 18)

	local activeTab = "playlists" -- "playlists" | "liked" | "history" | "downloads"
	local activeDetail = nil -- { kind = "liked" } | { kind = "playlist", index = idx }

	local function buildCollage(container, tracks, sizePx)
		local box = Instance.new("Frame")
		box.Size = UDim2.fromOffset(sizePx, sizePx)
		box.BackgroundColor3 = Theme.Colors.BgCard
		box.ClipsDescendants = true
		box.BorderSizePixel = 0
		box.Parent = container
		Components.corner(box, Theme.Radii.Card)

		local unique = {}
		local seen = {}
		for _, tr in ipairs(tracks or {}) do
			if tr.id and not seen[tr.id] then
				seen[tr.id] = true
				table.insert(unique, tr)
				if #unique == 4 then
					break
				end
			end
		end

		if #unique == 0 then
			local ic = Instance.new("ImageLabel")
			ic.AnchorPoint = Vector2.new(0.5, 0.5)
			ic.Position = UDim2.fromScale(0.5, 0.5)
			ic.Size = UDim2.fromOffset(math.floor(sizePx * 0.34), math.floor(sizePx * 0.34))
			ic.BackgroundTransparency = 1
			ic.Parent = box
			Icons.apply(ic, "music_note", Theme.Colors.TextMuted)
			return box
		elseif #unique < 4 then
			local img = Instance.new("ImageLabel")
			img.Size = UDim2.fromScale(1, 1)
			img.BackgroundTransparency = 1
			img.ScaleType = Enum.ScaleType.Crop
			img.Parent = box
			Player.loadThumb(unique[1].id, unique[1].thumbnail, img)
			return box
		end

		-- 2x2 collage
		local offsets = {
			UDim2.fromScale(0, 0),
			UDim2.fromScale(0.5, 0),
			UDim2.fromScale(0, 0.5),
			UDim2.fromScale(0.5, 0.5),
		}
		for q = 1, 4 do
			local tile = Instance.new("ImageLabel")
			tile.Position = offsets[q]
			tile.Size = UDim2.fromScale(0.5, 0.5)
			tile.BackgroundColor3 = Theme.Colors.BgSkeleton
			tile.BorderSizePixel = 0
			tile.ScaleType = Enum.ScaleType.Crop
			tile.Parent = box
			Player.loadThumb(unique[q].id, unique[q].thumbnail, tile)
		end
		return box
	end

	local refresh

	local activeTrackRows = {}
	local renderRev = 0

	local function updateActiveRows(cur)
		local curId = cur and cur.id or nil
		for _, entry in ipairs(activeTrackRows) do
			if entry.row and entry.row.setActive then
				entry.row.setActive(curId ~= nil and entry.id == curId)
			end
		end
	end

	local function renderRowsBatched(parentList, listItems, buildRowFn)
		renderRev += 1
		local myRev = renderRev
		local total = #listItems
		local firstBatch = math.min(total, 4)
		for i = 1, firstBatch do
			buildRowFn(i, listItems[i])
		end
		if total <= firstBatch then
			return
		end
		task.spawn(function()
			local i = firstBatch + 1
			while i <= total do
				task.wait()
				if renderRev ~= myRev or not parentList.Parent then
					return
				end
				local stopAt = math.min(total, i + 2)
				for j = i, stopAt do
					buildRowFn(j, listItems[j])
				end
				i = stopAt + 1
			end
		end)
	end

	local function renderTrackCollection(items, emptyText, opts)
		activeTrackRows = {}
		opts = opts or {}
		if #items == 0 then
			local empty = Components.label(body, emptyText, 14, "Regular", Theme.Colors.TextSecondary)
			empty.Size = UDim2.new(1, 0, 0, 32)
			return
		end

		local list = Instance.new("Frame")
		list.LayoutOrder = 3
		list.Size = UDim2.new(1, 0, 0, 0)
		list.AutomaticSize = Enum.AutomaticSize.Y
		list.BackgroundTransparency = 1
		list.Parent = body
		Components.listLayout(list, Enum.FillDirection.Vertical, 2)

		renderRowsBatched(list, items, function(i, tr)
			local isCur = Player.currentTrack and Player.currentTrack.id == tr.id
			local r = Components.trackRow(list, tr, i, isCur, function()
				Player.playTrack(tr, items, i)
			end, function(track, anchor)
				if onMore then
					onMore(track, anchor, opts.playlistIdx and { playlistIdx = opts.playlistIdx, trackIdx = i } or nil)
				end
			end, {
				showIndex = true,
				inlineActions = true,
				extraSub = opts.extraSub and opts.extraSub(tr) or nil,
				onLike = function(track)
					Player.toggleLike(track)
				end,
				onRemove = opts.onRemove and function(track, idx)
					opts.onRemove(track, idx)
				end or nil,
			})
			r.frame.LayoutOrder = i
			table.insert(activeTrackRows, { id = tr.id, row = r })
			Player.loadThumb(tr.id, tr.thumbnail, r.thumb)
		end)
	end

	local function renderDetail(title, desc, tracks, isLikedKind, plIdx, showBack)
		local Players = game:GetService("Players")
		if showBack ~= false then
			local topRow = Instance.new("Frame")
			topRow.LayoutOrder = 1
			topRow.Size = UDim2.new(1, 0, 0, 34)
			topRow.BackgroundTransparency = 1
			topRow.Parent = body
			Components.listLayout(topRow, Enum.FillDirection.Horizontal, 10)

			Components.pillChip(topRow, "<  Back to Library", false, function()
				activeDetail = nil
				activeTab = "playlists"
				refresh()
			end)
		end

		local twoCol = Instance.new("Frame")
		twoCol.LayoutOrder = 2
		twoCol.Size = UDim2.new(1, 0, 0, 0)
		twoCol.AutomaticSize = Enum.AutomaticSize.Y
		twoCol.BackgroundTransparency = 1
		twoCol.Parent = body

		-- Left Column: Fixed-style Playlist Header (1-to-1 YTM Reference)
		local leftCol = Instance.new("Frame")
		leftCol.Size = UDim2.new(0.35, -12, 0, 0)
		leftCol.AutomaticSize = Enum.AutomaticSize.Y
		leftCol.BackgroundTransparency = 1
		leftCol.Parent = twoCol
		Components.listLayout(leftCol, Enum.FillDirection.Vertical, 10, Enum.HorizontalAlignment.Center, Enum.VerticalAlignment.Top)

		if isLikedKind then
			local box = Instance.new("Frame")
			box.LayoutOrder = 1
			box.Size = UDim2.fromOffset(188, 188)
			box.BackgroundColor3 = Color3.fromHex("#2546f0")
			box.BorderSizePixel = 0
			box.Parent = leftCol
			Components.corner(box, Theme.Radii.Card)

			local grad = Instance.new("UIGradient")
			grad.Rotation = 135
			grad.Color = ColorSequence.new({
				ColorSequenceKeypoint.new(0, Color3.fromHex("#2546f0")),
				ColorSequenceKeypoint.new(0.55, Color3.fromHex("#8838d8")),
				ColorSequenceKeypoint.new(1, Color3.fromHex("#d834a6")),
			})
			grad.Parent = box

			local ic = Instance.new("ImageLabel")
			ic.AnchorPoint = Vector2.new(0.5, 0.5)
			ic.Position = UDim2.fromScale(0.5, 0.5)
			ic.Size = UDim2.fromOffset(74, 74)
			ic.BackgroundTransparency = 1
			ic.Parent = box
			Icons.apply(ic, "thumb_up_filled", Color3.new(1, 1, 1))
		else
			local colBox = buildCollage(leftCol, tracks, 188)
			colBox.LayoutOrder = 1
		end

		local hTitle = Components.label(leftCol, title, 24, "Bold", Theme.Colors.TextPrimary)
		hTitle.LayoutOrder = 2
		hTitle.Size = UDim2.new(1, 0, 0, 30)
		hTitle.TextXAlignment = Enum.TextXAlignment.Center

		local userName = (Players.LocalPlayer and Players.LocalPlayer.DisplayName) or "YouTube Music"
		local uLbl = Components.label(leftCol, userName, 13, "Medium", Theme.Colors.TextPrimary)
		uLbl.LayoutOrder = 3
		uLbl.Size = UDim2.new(1, 0, 0, 18)
		uLbl.TextXAlignment = Enum.TextXAlignment.Center

		local metaStr = string.format(
			"%s • 2026 • %d %s",
			isLikedKind and "Auto playlist" or "Playlist",
			#tracks,
			#tracks == 1 and "song" or "songs"
		)
		local mLbl = Components.label(leftCol, metaStr, 12, "Regular", Theme.Colors.TextSecondary)
		mLbl.LayoutOrder = 4
		mLbl.Size = UDim2.new(1, 0, 0, 18)
		mLbl.TextXAlignment = Enum.TextXAlignment.Center

		if desc and desc ~= "" then
			local dLbl = Components.label(leftCol, desc, 12, "Regular", Theme.Colors.TextMuted)
			dLbl.LayoutOrder = 5
			dLbl.Size = UDim2.new(1, 0, 0, 18)
			dLbl.TextXAlignment = Enum.TextXAlignment.Center
		end

		-- 3 Circular Action Buttons: Shuffle (dark), Play/Pause (large white), More (dark)
		local btnRow = Instance.new("Frame")
		btnRow.LayoutOrder = 6
		btnRow.Size = UDim2.new(1, 0, 0, 62)
		btnRow.BackgroundTransparency = 1
		btnRow.Parent = leftCol
		Components.listLayout(btnRow, Enum.FillDirection.Horizontal, 16, Enum.HorizontalAlignment.Center, Enum.VerticalAlignment.Center)

		local shufBtn = Instance.new("TextButton")
		shufBtn.Size = UDim2.fromOffset(40, 40)
		shufBtn.BackgroundColor3 = Theme.Colors.BgElevated
		shufBtn.Text = ""
		shufBtn.AutoButtonColor = false
		shufBtn.Parent = btnRow
		Components.corner(shufBtn, Theme.Radii.Pill)
		local shufIc = Instance.new("ImageLabel")
		shufIc.AnchorPoint = Vector2.new(0.5, 0.5)
		shufIc.Position = UDim2.fromScale(0.5, 0.5)
		shufIc.Size = UDim2.fromOffset(20, 20)
		shufIc.BackgroundTransparency = 1
		shufIc.Parent = shufBtn
		Icons.apply(shufIc, "shuffle", Theme.Colors.TextPrimary)
		shufBtn.MouseButton1Click:Connect(function()
			if #tracks > 0 then
				local shuffled = {}
				for _, t in ipairs(tracks) do
					table.insert(shuffled, t)
				end
				for i = #shuffled, 2, -1 do
					local j = math.random(1, i)
					shuffled[i], shuffled[j] = shuffled[j], shuffled[i]
				end
				Player.playTrack(shuffled[1], shuffled, 1)
			end
		end)

		local playCircle = Instance.new("TextButton")
		playCircle.Size = UDim2.fromOffset(54, 54)
		playCircle.BackgroundColor3 = Theme.Colors.PillActiveBg
		playCircle.Text = ""
		playCircle.AutoButtonColor = false
		playCircle.Parent = btnRow
		Components.corner(playCircle, Theme.Radii.Pill)
		local playIc = Instance.new("ImageLabel")
		playIc.AnchorPoint = Vector2.new(0.5, 0.5)
		playIc.Position = UDim2.fromScale(0.52, 0.5)
		playIc.Size = UDim2.fromOffset(26, 26)
		playIc.BackgroundTransparency = 1
		playIc.Parent = playCircle
		Icons.apply(playIc, "play_arrow", Theme.Colors.PillActiveText)
		playCircle.MouseButton1Click:Connect(function()
			if #tracks > 0 then
				Player.playTrack(tracks[1], tracks, 1)
			end
		end)

		local moreCircle = Instance.new("TextButton")
		moreCircle.Size = UDim2.fromOffset(40, 40)
		moreCircle.BackgroundColor3 = Theme.Colors.BgElevated
		moreCircle.Text = ""
		moreCircle.AutoButtonColor = false
		moreCircle.Parent = btnRow
		Components.corner(moreCircle, Theme.Radii.Pill)
		local moreIc = Instance.new("ImageLabel")
		moreIc.AnchorPoint = Vector2.new(0.5, 0.5)
		moreIc.Position = UDim2.fromScale(0.5, 0.5)
		moreIc.Size = UDim2.fromOffset(20, 20)
		moreIc.BackgroundTransparency = 1
		moreIc.Parent = moreCircle
		Icons.apply(moreIc, isLikedKind and "more_vert" or "edit", Theme.Colors.TextPrimary)
		moreCircle.MouseButton1Click:Connect(function()
			if not isLikedKind and plIdx and onRenamePlaylist then
				onRenamePlaylist(plIdx)
			elseif #tracks > 0 and onMore then
				onMore(tracks[1], moreCircle)
			end
		end)

		if not isLikedKind and plIdx then
			local delBtn = Components.pillChip(leftCol, "Delete playlist", false, function()
				Player.deletePlaylist(plIdx)
				activeDetail = nil
				refresh()
			end)
			delBtn.LayoutOrder = 7
			delBtn.Size = UDim2.fromOffset(0, 28)
		end

		-- Right Column: Tag Filters + Sort + Track List
		local rightCol = Instance.new("Frame")
		rightCol.Position = UDim2.new(0.35, 16, 0, 0)
		rightCol.Size = UDim2.new(0.65, -16, 0, 0)
		rightCol.AutomaticSize = Enum.AutomaticSize.Y
		rightCol.BackgroundTransparency = 1
		rightCol.Parent = twoCol
		Components.listLayout(rightCol, Enum.FillDirection.Vertical, 10)

		local tagScroll = Instance.new("ScrollingFrame")
		tagScroll.LayoutOrder = 1
		tagScroll.Size = UDim2.new(1, 0, 0, 40)
		tagScroll.BackgroundTransparency = 1
		tagScroll.BorderSizePixel = 0
		tagScroll.ScrollBarThickness = 3
		tagScroll.ScrollBarImageColor3 = Theme.Colors.TextMuted
		tagScroll.ScrollBarImageTransparency = 0.75
		tagScroll.ScrollingDirection = Enum.ScrollingDirection.X
		tagScroll.CanvasSize = UDim2.new(0, 0, 0, 0)
		tagScroll.AutomaticCanvasSize = Enum.AutomaticSize.X
		tagScroll.Parent = rightCol
		Components.listLayout(tagScroll, Enum.FillDirection.Horizontal, 8, Enum.HorizontalAlignment.Left, Enum.VerticalAlignment.Center)
		Components.enableHorizontalWheel(tagScroll)

		local sortBar = Instance.new("Frame")
		sortBar.LayoutOrder = 2
		sortBar.Size = UDim2.new(1, 0, 0, 30)
		sortBar.BackgroundTransparency = 1
		sortBar.Parent = rightCol

		local sortMode = "default" -- "default" | "title" | "artist"
		local listWrap = Instance.new("Frame")
		listWrap.LayoutOrder = 3
		listWrap.Size = UDim2.new(1, 0, 0, 0)
		listWrap.AutomaticSize = Enum.AutomaticSize.Y
		listWrap.BackgroundTransparency = 1
		listWrap.Parent = rightCol
		Components.listLayout(listWrap, Enum.FillDirection.Vertical, 2)

		local activeTag = "All"
		local function rebuildRightList()
			for _, c in ipairs(listWrap:GetChildren()) do
				if not c:IsA("UIListLayout") then
					c:Destroy()
				end
			end
			local filtered = {}
			for _, tr in ipairs(tracks) do
				table.insert(filtered, tr)
			end
			if sortMode == "title" then
				table.sort(filtered, function(a, b)
					return tostring(a.title or "") < tostring(b.title or "")
				end)
			elseif sortMode == "artist" then
				table.sort(filtered, function(a, b)
					return tostring(a.artist or "") < tostring(b.artist or "")
				end)
			end

			if #filtered == 0 then
				local empty = Components.label(
					listWrap,
					isLikedKind and "No liked tracks yet. Tap thumbs-up while listening." or "This playlist is empty.",
					14,
					"Regular",
					Theme.Colors.TextSecondary
				)
				empty.Size = UDim2.new(1, 0, 0, 36)
				return
			end

			activeTrackRows = {}
			renderRowsBatched(listWrap, filtered, function(i, tr)
				local isCur = Player.currentTrack and Player.currentTrack.id == tr.id
				local r = Components.trackRow(listWrap, tr, i, isCur, function()
					Player.playTrack(tr, filtered, i)
				end, function(track, anchor)
					if onMore then
						onMore(track, anchor, plIdx and { playlistIdx = plIdx, trackIdx = i } or nil)
					end
				end, {
					inlineActions = true,
					onLike = function(track)
						Player.toggleLike(track)
					end,
					onRemove = not isLikedKind and plIdx and function(_, tIdx)
						Player.removeTrackFromPlaylist(plIdx, tIdx)
						refresh()
					end or nil,
				})
				r.frame.LayoutOrder = i
				table.insert(activeTrackRows, { id = tr.id, row = r })
				Player.loadThumb(tr.id, tr.thumbnail, r.thumb)
			end)
		end

		local TAGS = { "All", "Party", "Upbeat", "Chill", "Indie music", "Romance", "Soundtrack", "Pump-up", "Hip-hop", "Pop music", "Jazz", "Focus" }
		local tagChips = {}
		local function syncTags()
			for tg, chip in pairs(tagChips) do
				Components.setChipSelected(chip, activeTag == tg)
			end
		end
		for idx, tg in ipairs(TAGS) do
			local chip = Components.pillChip(tagScroll, tg, activeTag == tg, function()
				activeTag = tg
				syncTags()
				rebuildRightList()
			end)
			chip.LayoutOrder = idx
			chip.Size = UDim2.fromOffset(0, 30)
			tagChips[tg] = chip
		end

		local sortBtn = Components.pillChip(sortBar, "Sort: Recent", false, nil)
		sortBtn.Size = UDim2.fromOffset(0, 28)
		sortBtn.MouseButton1Click:Connect(function()
			sortMode = sortMode == "default" and "title" or (sortMode == "title" and "artist" or "default")
			sortBtn.Text = sortMode == "default" and "Sort: Recent" or (sortMode == "title" and "Sort: Title" or "Sort: Artist")
			rebuildRightList()
		end)

		task.defer(function()
			if listWrap.Parent then
				rebuildRightList()
			end
		end)
	end

	local tabChips = {}
	local tabList = {
		{ id = "playlists", label = "Playlists" },
		{ id = "liked", label = "Liked Music" },
		{ id = "history", label = "Recent History" },
		{ id = "downloads", label = "Downloads" },
	}
	for idx, t in ipairs(tabList) do
		local chip = Components.pillChip(tabs, t.label, activeTab == t.id and not activeDetail, function()
			activeTab = t.id
			activeDetail = nil
			refresh()
		end)
		chip.LayoutOrder = idx
		tabChips[t.id] = chip
	end

	refresh = function()
		renderRev += 1
		activeTrackRows = {}
		for _, c in ipairs(body:GetChildren()) do
			if not c:IsA("UIListLayout") then
				c:Destroy()
			end
		end

		for id, chip in pairs(tabChips) do
			Components.setChipSelected(chip, activeTab == id and not activeDetail)
		end

		headerBar.Visible = (activeDetail == nil)
		scroll.CanvasPosition = Vector2.zero

		if activeDetail then
			if activeDetail.kind == "liked" then
				renderDetail("Liked Music", "Your favorite tracks", Player.getLikedList(), true, nil, true)
				return
			elseif activeDetail.kind == "playlist" then
				local pl = Player.data.playlists[activeDetail.index]
				if pl then
					renderDetail(pl.name, pl.description, pl.tracks or {}, false, activeDetail.index, true)
					return
				else
					activeDetail = nil
					headerBar.Visible = true
				end
			end
		end

		if activeTab == "playlists" then
			local gridWrap = Instance.new("Frame")
			gridWrap.Size = UDim2.new(1, 0, 0, 0)
			gridWrap.AutomaticSize = Enum.AutomaticSize.Y
			gridWrap.BackgroundTransparency = 1
			gridWrap.Parent = body

			local grid = Instance.new("UIGridLayout")
			grid.CellSize = UDim2.fromOffset(162, 214)
			grid.CellPadding = UDim2.fromOffset(16, 16)
			grid.SortOrder = Enum.SortOrder.LayoutOrder
			grid.Parent = gridWrap

			-- Card 1: Auto Liked Music
			local likedList = Player.getLikedList()
			local likedCard = Instance.new("TextButton")
			likedCard.LayoutOrder = 1
			likedCard.BackgroundTransparency = 1
			likedCard.Text = ""
			likedCard.AutoButtonColor = false
			likedCard.Parent = gridWrap

			local lArt = Instance.new("Frame")
			lArt.Size = UDim2.fromOffset(162, 162)
			lArt.BackgroundColor3 = Theme.Colors.AccentRed
			lArt.BorderSizePixel = 0
			lArt.Parent = likedCard
			Components.corner(lArt, Theme.Radii.Card)

			local lGrad = Instance.new("UIGradient")
			lGrad.Rotation = 135
			lGrad.Color = ColorSequence.new({
				ColorSequenceKeypoint.new(0, Theme.Colors.AccentRed),
				ColorSequenceKeypoint.new(1, Color3.fromRGB(35, 35, 65)),
			})
			lGrad.Parent = lArt

			local lIcon = Instance.new("ImageLabel")
			lIcon.AnchorPoint = Vector2.new(0.5, 0.5)
			lIcon.Position = UDim2.fromScale(0.5, 0.5)
			lIcon.Size = UDim2.fromOffset(48, 48)
			lIcon.BackgroundTransparency = 1
			lIcon.Parent = lArt
			Icons.apply(lIcon, "thumb_up", Color3.new(1, 1, 1))

			local lt = Components.label(likedCard, "Liked Music", 14, "Medium", Theme.Colors.TextPrimary)
			lt.Position = UDim2.fromOffset(0, 170)
			lt.Size = UDim2.new(1, 0, 0, 20)

			local ls = Components.label(
				likedCard,
				string.format("Auto playlist • %d tracks", #likedList),
				12,
				"Regular",
				Theme.Colors.TextSecondary
			)
			ls.Position = UDim2.fromOffset(0, 190)
			ls.Size = UDim2.new(1, 0, 0, 18)

			likedCard.MouseButton1Click:Connect(function()
				activeDetail = { kind = "liked" }
				refresh()
			end)

			for idx, pl in ipairs(Player.data.playlists or {}) do
				local card = Instance.new("TextButton")
				card.LayoutOrder = idx + 1
				card.BackgroundTransparency = 1
				card.Text = ""
				card.AutoButtonColor = false
				card.Parent = gridWrap

				buildCollage(card, pl.tracks, 162)

				local ct = Components.label(card, pl.name or "Playlist", 14, "Medium", Theme.Colors.TextPrimary)
				ct.Position = UDim2.fromOffset(0, 170)
				ct.Size = UDim2.new(1, 0, 0, 20)

				local count = #(pl.tracks or {})
				local cs = Components.label(
					card,
					string.format("Playlist • %d %s", count, count == 1 and "track" or "tracks"),
					12,
					"Regular",
					Theme.Colors.TextSecondary
				)
				cs.Position = UDim2.fromOffset(0, 190)
				cs.Size = UDim2.new(1, 0, 0, 18)

				card.MouseButton1Click:Connect(function()
					activeDetail = { kind = "playlist", index = idx }
					refresh()
				end)
			end
		elseif activeTab == "liked" then
			renderDetail("Liked Music", "Auto-generated collection", Player.getLikedList(), true, nil, false)
		elseif activeTab == "history" then
			local hist = Player.data.history or {}
			local bar = Instance.new("Frame")
			bar.LayoutOrder = 1
			bar.Size = UDim2.new(1, 0, 0, 34)
			bar.BackgroundTransparency = 1
			bar.Parent = body
			Components.listLayout(bar, Enum.FillDirection.Horizontal, 10)
			if #hist > 0 then
				Components.pillChip(bar, "Play all", true, function()
					Player.playTrack(hist[1], hist, 1)
				end)
				Components.pillChip(bar, "Clear history", false, function()
					Player.data.history = {}
					Player.toast("Cleared playback history")
					refresh()
				end)
			end
			renderTrackCollection(hist, "Your recent listening history will appear here.")
		elseif activeTab == "downloads" then
			local dls = Player.getDownloadedTracks()
			local bar = Instance.new("Frame")
			bar.LayoutOrder = 1
			bar.Size = UDim2.new(1, 0, 0, 34)
			bar.BackgroundTransparency = 1
			bar.Parent = body
			Components.listLayout(bar, Enum.FillDirection.Horizontal, 10)
			if #dls > 0 then
				Components.pillChip(bar, "Play downloads", true, function()
					Player.playTrack(dls[1], dls, 1)
				end)
				Components.pillChip(bar, "Clear MP3 cache", false, function()
					Player.clearDownloads()
					refresh()
				end)
			end
			renderTrackCollection(dls, "No offline MP3 tracks yet. Use Download on any track to save it here.", {
				extraSub = function(tr)
					local mb = (tonumber(tr.bytes) or 0) / (1024 * 1024)
					return mb > 0 and string.format("%.1f MB", mb) or "MP3"
				end,
			})
		end
	end

	local libDirty = true
	local lastViewKey = ""
	local function currentViewKey()
		if activeDetail and activeDetail.kind == "liked" then return "liked" end
		if activeDetail and activeDetail.kind == "playlist" then return "pl:" .. tostring(activeDetail.index) end
		return "tab:" .. tostring(activeTab)
	end

	Player.on("track", updateActiveRows)

	Player.on("library", function()
		libDirty = true
		if scroll.Visible then
			lastViewKey = currentViewKey()
			libDirty = false
			refresh()
		end
	end)

	return {
		frame = scroll,
		refresh = function(force)
			local key = currentViewKey()
			if not force and not libDirty and lastViewKey == key then
				return
			end
			lastViewKey = key
			libDirty = false
			refresh()
		end,
		openLiked = function()
			activeTab = "playlists"
			activeDetail = { kind = "liked" }
			local key = currentViewKey()
			if not libDirty and lastViewKey == key then return end
			lastViewKey = key
			libDirty = false
			refresh()
		end,
		openPlaylist = function(idx)
			activeTab = "playlists"
			activeDetail = { kind = "playlist", index = idx }
			local key = currentViewKey()
			if not libDirty and lastViewKey == key then return end
			lastViewKey = key
			libDirty = false
			refresh()
		end,
	}
end

return ExploreLibrary

end

__YTM_MODULES["ui/views/home"] = function()
local Http = require("core/http")
local Config = require("core/config")
local Player = require("core/player")
local Theme = require("ui/theme")
local Components = require("ui/components")

local HomeView = {}

function HomeView.create(parent, onMore, onCollectionOpen, onCollectionPlay)
	local root = Instance.new("Frame")
	root.Name = "HomeView"
	root.Size = UDim2.fromScale(1, 1)
	root.BackgroundTransparency = 1
	root.ClipsDescendants = true
	root.Parent = parent

	local scroll = Instance.new("ScrollingFrame")
	scroll.Name = "HomeScroll"
	scroll.Size = UDim2.fromScale(1, 1)
	scroll.BackgroundTransparency = 1
	scroll.BorderSizePixel = 0
	scroll.ClipsDescendants = true
	scroll.ScrollBarThickness = 4
	scroll.ScrollBarImageColor3 = Theme.Colors.TextMuted
	scroll.ScrollBarImageTransparency = 0.75
	scroll.CanvasSize = UDim2.new(0, 0, 0, 0)
	scroll.AutomaticCanvasSize = Enum.AutomaticSize.Y
	scroll.Parent = root
	local responsiveGrids = {}
	local currentWindowWidth = parent.AbsoluteSize.X
	local function resizeGrid(grid)
		if not grid.Parent then return end
		local contentWidth = math.max(180, scroll.AbsoluteWindowSize.X - 56)
		local columns = currentWindowWidth < 780 and 1 or (currentWindowWidth < 1100 and 2 or math.clamp(math.floor((contentWidth + 14) / 240), 3, 4))
		grid.CellSize = UDim2.fromOffset(math.max(160, (contentWidth - 14 * (columns - 1)) / columns), Theme.Layout.RowHeight)
	end
	local function applyResponsive(windowWidth)
		currentWindowWidth = windowWidth
		for i = #responsiveGrids, 1, -1 do
			local grid = responsiveGrids[i]
			if grid.Parent then resizeGrid(grid) else table.remove(responsiveGrids, i) end
		end
	end
	Components.padding(scroll, 18, 28, Theme.Layout.BottomScrollPad, 28)
	Components.listLayout(scroll, Enum.FillDirection.Vertical, 26)

	local body = Instance.new("Frame")
	body.LayoutOrder = 1
	body.Size = UDim2.new(1, 0, 0, 0)
	body.AutomaticSize = Enum.AutomaticSize.Y
	body.BackgroundTransparency = 1
	body.Parent = scroll
	Components.listLayout(body, Enum.FillDirection.Vertical, 30)

	local showMoreWrap = Instance.new("Frame")
	showMoreWrap.LayoutOrder = 2
	showMoreWrap.Size = UDim2.new(1, 0, 0, 46)
	showMoreWrap.BackgroundTransparency = 1
	showMoreWrap.Visible = false
	showMoreWrap.Parent = scroll

	local showMoreBtn = Components.pillChip(showMoreWrap, "Show more", false, nil)
	showMoreBtn.AnchorPoint = Vector2.new(0.5, 0.5)
	showMoreBtn.Position = UDim2.fromScale(0.5, 0.5)

	local lastSections = nil
	local rowTrackRefs = {}
	local morePage = 0
	local isLoadingMore = false

	local function clearChildren(frame)
		for _, c in ipairs(frame:GetChildren()) do
			if not c:IsA("UIListLayout") and not c:IsA("UIPadding") then
				c:Destroy()
			end
		end
	end

	local function showSkeletons()
		clearChildren(body)
		showMoreWrap.Visible = false
		rowTrackRefs = {}
		for s = 1, 2 do
			local sec = Instance.new("Frame")
			sec.LayoutOrder = s
			sec.Size = UDim2.new(1, 0, 0, 232)
			sec.BackgroundTransparency = 1
			sec.Parent = body
			local h = Components.label(sec, "", 20, "Bold", Theme.Colors.TextPrimary)
			h.Size = UDim2.fromOffset(180, 26)
			h.BackgroundColor3 = Theme.Colors.BgSkeleton
			h.BackgroundTransparency = 0
			Components.corner(h, Theme.Radii.MiniThumb)

			local row = Instance.new("Frame")
			row.Position = UDim2.fromOffset(0, 38)
			row.Size = UDim2.new(1, 0, 0, 200)
			row.BackgroundTransparency = 1
			row.Parent = sec
			Components.listLayout(row, Enum.FillDirection.Horizontal, 18)
			for _ = 1, 4 do
				Components.skeletonCard(row, Theme.Layout.CardThumbSize)
			end
		end
	end

	local function renderSection(section, order)
		if not section.items or #section.items == 0 then
			return
		end
		local wrap = Instance.new("Frame")
		wrap.LayoutOrder = order
		wrap.Size = UDim2.new(1, 0, 0, 0)
		wrap.AutomaticSize = Enum.AutomaticSize.Y
		wrap.BackgroundTransparency = 1
		wrap.Parent = body
		Components.listLayout(wrap, Enum.FillDirection.Vertical, 12)

		local header = Instance.new("Frame")
		header.Size = UDim2.new(1, 0, 0, 30)
		header.BackgroundTransparency = 1
		header.Parent = wrap

		local title = Components.label(header, section.title or "Recommended", 22, "Bold", Theme.Colors.TextPrimary)
		title.Size = UDim2.new(1, -110, 1, 0)

		local playAll = Components.pillChip(header, "Play all", false, function()
			if section.items[1].itemType and onCollectionPlay then
				onCollectionPlay(section.items[1])
			else
				Player.playTrack(section.items[1], section.items, 1)
			end
		end)
		playAll.AnchorPoint = Vector2.new(1, 0.5)
		playAll.Position = UDim2.new(1, 0, 0.5, 0)
		playAll.Size = UDim2.fromOffset(0, 30)

		if section.layout == "grid" then
			local cols = Instance.new("Frame")
			cols.Size = UDim2.new(1, 0, 0, 0)
			cols.AutomaticSize = Enum.AutomaticSize.Y
			cols.BackgroundTransparency = 1
			cols.Parent = wrap

			local grid = Instance.new("UIGridLayout")
			grid.CellSize = UDim2.new(0.49, 0, 0, Theme.Layout.RowHeight)
			grid.CellPadding = UDim2.fromOffset(14, 4)
			grid.SortOrder = Enum.SortOrder.LayoutOrder
			grid.Parent = cols
			table.insert(responsiveGrids, grid)
			resizeGrid(grid)

			for i, item in ipairs(section.items) do
				local isCur = Player.currentTrack and Player.currentTrack.id == item.id
				local r
				if item.itemType then
					r = Components.collectionRow(cols, item, i, onCollectionOpen, onCollectionPlay, onCollectionOpen)
				else
					r = Components.trackRow(cols, item, i, isCur, function()
						Player.playTrack(item, section.items, i)
					end, onMore, {
						inlineActions = true,
						onLike = function(tr)
							Player.toggleLike(tr)
						end,
					})
				end
				r.frame.LayoutOrder = i
				if not item.itemType then table.insert(rowTrackRefs, { id = item.id, row = r }) end
				Player.loadThumb(item.id, item.thumbnail, r.thumb)
			end
		else
			local shelf = Instance.new("ScrollingFrame")
			shelf.Size = UDim2.new(1, 0, 0, Theme.Layout.CardThumbSize + 64)
			shelf.BackgroundTransparency = 1
			shelf.BorderSizePixel = 0
			shelf.ScrollBarThickness = 3
			shelf.ScrollBarImageColor3 = Theme.Colors.TextMuted
			shelf.ScrollBarImageTransparency = 0.8
			shelf.ScrollingDirection = Enum.ScrollingDirection.X
			shelf.CanvasSize = UDim2.new(0, 0, 0, 0)
			shelf.AutomaticCanvasSize = Enum.AutomaticSize.X
			shelf.Parent = wrap
			Components.listLayout(shelf, Enum.FillDirection.Horizontal, 18)
			Components.enableHorizontalWheel(shelf)

			for i, item in ipairs(section.items) do
				local playItem = function()
					if item.itemType and onCollectionPlay then
						onCollectionPlay(item)
					else
						Player.playTrack(item, section.items, i)
					end
				end
				local videoCard = item.isVideo == true or tostring(section.title or ""):lower():find("video", 1, true) ~= nil
				local card = Components.card(shelf, item, Theme.Layout.CardThumbSize, playItem, item.itemType and onCollectionOpen or onMore, {
					aspect16x9 = videoCard,
					onTitleClick = item.itemType and onCollectionOpen or nil,
				})
				card.frame.LayoutOrder = i
				Player.loadThumb(item.id, item.thumbnail, card.thumb, videoCard and 16 / 9 or 1)
			end
		end
	end

	Player.on("track", function(cur)
		local curId = cur and cur.id or nil
		for _, entry in ipairs(rowTrackRefs) do
			if entry.row.frame.Parent then
				local on = curId ~= nil and entry.id == curId
				entry.row.equalizer.Visible = on
				entry.row.titleLabel.TextColor3 = on and Theme.Colors.AccentRed or Theme.Colors.TextPrimary
			end
		end
	end)

	Player.on("download", function(info)
		if not info or not info.id then
			return
		end
		for _, entry in ipairs(rowTrackRefs) do
			if entry.row.frame.Parent and entry.id == info.id and entry.row.setDownloadStatus then
				entry.row.setDownloadStatus(info.state, info.pct)
			end
		end
	end)

	local function buildTelemetrySections(workerSections, globalTel, recResults)
		local sections = {}
		local tel = Player.data.telemetry or { plays = {}, artists = {}, skips = {}, completions = {} }
		local globalSeenIds = {}

		local function filterDedup(items, maxPerArtist, includeVideos)
			local out = {}
			local aCnt = {}
			for _, it in ipairs(items or {}) do
				local skipCnt = (tel.skips and tel.skips[it.id]) or 0
				local isCollection = it.itemType ~= nil or it.playlistId ~= nil or it.browseId ~= nil
				if it.id and not isCollection and (includeVideos or not it.isVideo) and not globalSeenIds[it.id] and skipCnt < 2 then
					local a = tostring(it.artist or "Unknown")
					aCnt[a] = (aCnt[a] or 0) + 1
					if not maxPerArtist or aCnt[a] <= maxPerArtist then
						globalSeenIds[it.id] = true
						table.insert(out, it)
					end
				end
			end
			return out
		end

		-- Quick picks lead the feed and contain songs only. Online collections belong in Search and Explore.
		local quickPool = {}
		for _, sec in ipairs(workerSections or {}) do
			local lower = string.lower(tostring(sec.title or ""))
			if not lower:find("mix", 1, true) and not lower:find("video", 1, true) then
				for _, track in ipairs(filterDedup(sec.items, 1)) do
					if #quickPool >= 8 then break end
					table.insert(quickPool, track)
				end
			end
			if #quickPool >= 8 then break end
		end
		if #quickPool > 0 then
			table.insert(sections, { title = "Quick picks", layout = "grid", items = quickPool })
		end

		-- Listen again (plays*3 + completions*5 + likes*8 - skips*6).
		local candidates = {}
		local localSeen = {}
		for _, tr in ipairs(Player.data.history or {}) do
			if tr.id and not localSeen[tr.id] then
				localSeen[tr.id] = true
				local score = (tel.plays[tr.id] or 0) * 3
					+ (tel.completions[tr.id] or 0) * 5
					+ (Player.isLiked(tr.id) and 8 or 0)
					- (tel.skips[tr.id] or 0) * 6
				if score >= 0 then
					table.insert(candidates, { track = tr, score = score })
				end
			end
		end
		for _, tr in pairs(Player.data.liked or {}) do
			if tr.id and not localSeen[tr.id] then
				localSeen[tr.id] = true
				table.insert(candidates, { track = tr, score = 10 })
			end
		end
		table.sort(candidates, function(a, b)
			return a.score > b.score
		end)
		local listenAgain = {}
		for i = 1, math.min(#candidates, 12) do
			local tr = candidates[i].track
			if not globalSeenIds[tr.id] then
				globalSeenIds[tr.id] = true
				table.insert(listenAgain, tr)
			end
		end
		if #listenAgain > 0 then
			table.insert(sections, { title = "Listen again", layout = "carousel", items = listenAgain })
		end

		-- Keep one modest Song mixes shelf, rather than repeating every playlist shelf returned by Home.
		local mixShelf = nil
		for _, sec in ipairs(workerSections or {}) do
			local lower = string.lower(tostring(sec.title or ""))
			if lower:find("mix", 1, true) then
				local mixes, seen = {}, {}
				for _, item in ipairs(sec.items or {}) do
					local id = item.playlistId or item.browseId or item.id
					if item.itemType == "playlist" and id and not seen[id] then
						seen[id] = true
						table.insert(mixes, item)
						if #mixes == 8 then break end
					end
				end
				if #mixes > 0 then mixShelf = mixes; break end
			end
		end
		if mixShelf then
			table.insert(sections, { title = "Song mixes", layout = "carousel", items = mixShelf })
		end

		local trending = {}
		for _, sec in ipairs(workerSections or {}) do
			local lower = string.lower(tostring(sec.title or ""))
			if lower:find("trend", 1, true) or lower:find("chart", 1, true) or lower:find("popular", 1, true) then
				trending = filterDedup(sec.items, 2)
				break
			end
		end
		if #trending == 0 and recResults and recResults[1] then
			trending = filterDedup(recResults[1].items, 2)
		end
		while #trending > 10 do table.remove(trending) end
		if #trending > 0 then
			table.insert(sections, { title = "Trending", layout = "carousel", items = trending })
		end

		local newVideos = {}
		for _, sec in ipairs(workerSections or {}) do
			if string.lower(tostring(sec.title or "")):find("video", 1, true) then
				for _, item in ipairs(filterDedup(sec.items, 2, true)) do
					if item.isVideo then
						table.insert(newVideos, item)
						if #newVideos >= 10 then break end
					end
				end
				if #newVideos >= 10 then break end
			end
		end
		if #newVideos > 0 then
			table.insert(sections, { title = "New music videos", layout = "carousel", items = newVideos })
		end

		return sections
	end

	local function collectDiverseSeeds()
		local seeds = {}
		local seen = {}
		local function addSeed(q, label)
			local key = string.lower(tostring(q or ""))
			if key ~= "" and not seen[key] then
				seen[key] = true
				table.insert(seeds, { query = q, label = label })
			end
		end

		local tel = Player.data.telemetry or {}
		local artists = {}
		for artist, cnt in pairs(tel.artists or {}) do
			table.insert(artists, { name = artist, count = cnt })
		end
		table.sort(artists, function(a, b)
			return a.count > b.count
		end)
		for i = 1, math.min(3, #artists) do
			addSeed(artists[i].name, "More like " .. artists[i].name)
		end

		for _, q in ipairs(Player.data.searchHistory or {}) do
			addSeed(q, "Inspired by \"" .. q .. "\"")
			if #seeds >= 6 then
				break
			end
		end

		for _, fb in ipairs({
			{ q = "top hits 2026", l = "Trending hits" },
			{ q = "chill indie", l = "Chill & Indie" },
			{ q = "electronic synth", l = "Electronic & Synth" },
			{ q = "hip hop hits", l = "Hip-Hop & Rap" },
			{ q = "rock classics", l = "Rock & Alternative" },
		}) do
			addSeed(fb.q, fb.l)
		end
		return seeds
	end

	local function loadMore()
		if isLoadingMore then
			return
		end
		isLoadingMore = true
		showMoreBtn.Text = "Loading..."
		morePage = morePage + 1

		task.spawn(function()
			local allSeeds = collectDiverseSeeds()
			local batch = {}
			for k = 0, 2 do
				local idx = ((morePage - 1) * 3 + k) % #allSeeds + 1
				table.insert(batch, allSeeds[idx])
			end

			local results = {}
			local doneCount = 0
			for bIdx, seed in ipairs(batch) do
				task.spawn(function()
					local res = Http.getJson(
						string.format("%s/search?q=%s&type=songs", Config.WORKER_URL, Http.urlEncode(seed.query))
					)
					results[bIdx] = { seed = seed, res = res }
					doneCount = doneCount + 1
				end)
			end
			while doneCount < #batch do
				task.wait(0.05)
			end

			isLoadingMore = false
			if not body.Parent then
				return
			end
			showMoreBtn.Text = "Show more"

			local combined = {}
			local seenIds = {}
			for _, entry in ipairs(results) do
				if entry.res and entry.res.items then
					for _, it in ipairs(entry.res.items) do
						if it.id and not seenIds[it.id] then
							seenIds[it.id] = true
							table.insert(combined, it)
						end
					end
				end
			end

			if #combined > 0 then
				local newSec = {
					title = batch[1].label or "Recommended for you",
					layout = morePage % 2 == 1 and "grid" or "carousel",
					items = combined,
				}
				lastSections = lastSections or {}
				table.insert(lastSections, newSec)
				renderSection(newSec, #lastSections)
			end
		end)
	end

	showMoreBtn.MouseButton1Click:Connect(loadMore)

	scroll:GetPropertyChangedSignal("CanvasPosition"):Connect(function()
		if Player.data.settings.autoLoadHome and showMoreWrap.Visible and not isLoadingMore then
			local bottom = scroll.AbsoluteCanvasSize.Y - scroll.AbsoluteWindowSize.Y
			if bottom > 100 and scroll.CanvasPosition.Y >= bottom - 120 then
				loadMore()
			end
		end
	end)

	local function loadHome()
		morePage = 0
		showSkeletons()
		task.spawn(function()
			local allSeeds = collectDiverseSeeds()
			local homeData, homeErr, globalTel = nil, nil, nil
			local recResults = {}
			local pending = 4

			task.spawn(function()
				homeData, homeErr = Http.getJson(Config.WORKER_URL .. "/home")
				pending = pending - 1
			end)
			task.spawn(function()
				globalTel = Http.getJson(Config.WORKER_URL .. "/telemetry/top")
				pending = pending - 1
			end)
			for sIdx = 1, 2 do
				task.spawn(function()
					local sd = allSeeds[sIdx]
					if sd then
						local r = Http.getJson(
							string.format("%s/search?q=%s&type=songs", Config.WORKER_URL, Http.urlEncode(sd.query))
						)
						if r and r.items and #r.items > 0 then
							recResults[sIdx] = { title = sd.label, layout = "carousel", items = r.items }
						end
					end
					pending = pending - 1
				end)
			end
			while pending > 0 do
				task.wait(0.03)
			end
			if not body.Parent then
				return
			end
			clearChildren(body)
			rowTrackRefs = {}

			if not homeData and not recResults[1] and not recResults[2] then
				local msg = Components.label(
					body,
					"Could not reach YouTube Music (" .. tostring(homeErr) .. "). Check Worker URL.",
					15,
					"Medium",
					Theme.Colors.TextSecondary
				)
				msg.Size = UDim2.new(1, 0, 0, 40)
				return
			end

			local orderedRecs = {}
			for sIdx = 1, 2 do
				if recResults[sIdx] then
					table.insert(orderedRecs, recResults[sIdx])
				end
			end
			lastSections = buildTelemetrySections(homeData and homeData.sections or {}, globalTel, orderedRecs)
			for i, sec in ipairs(lastSections) do
				renderSection(sec, i)
			end
			showMoreWrap.Visible = true
			scroll.CanvasPosition = Vector2.zero
		end)
	end

	loadHome()

	return {
		frame = root,
		refresh = loadHome,
		applyResponsive = applyResponsive,
		applyTheme = function()
			if lastSections and #lastSections > 0 then
				clearChildren(body)
				rowTrackRefs = {}
				for i, sec in ipairs(lastSections) do
					renderSection(sec, i)
				end
			end
		end,
	}
end

return HomeView

end

__YTM_MODULES["ui/views/imports"] = function()
local Http = require("core/http")
local Config = require("core/config")
local Player = require("core/player")
local Storage = require("core/storage")
local Theme = require("ui/theme")
local Components = require("ui/components")
local Icons = require("ui/icons")

local ImportsView = {}

local function trim(value)
	return tostring(value or ""):gsub("^%s+", ""):gsub("%s+$", "")
end

local function decodeQueryValue(value)
	return (value:gsub("%+", " "):gsub("%%(%x%x)", function(hex)
		return string.char(tonumber(hex, 16))
	end))
end

local function normalizePlaylistId(value)
	local raw = trim(value)
	if raw == "" then
		return ""
	end
	if raw:match("^https?://") then
		local list = raw:match("[?&]list=([^&#]+)")
		raw = list and decodeQueryValue(list) or ""
	elseif raw:find("?", 1, true) or raw:find("&", 1, true) then
		local query = raw:match("%?(.*)") or raw
		local list = query:match("[?&]?list=([^&#]+)")
		raw = list and decodeQueryValue(list) or raw
	end
	raw = trim(raw):gsub("^VL", "")
	if not raw:match("^[%w_%-]+$") or #raw < 6 then
		return ""
	end
	return raw
end

local function setChipState(button, label, active)
	Components.setChipSelected(button, active)
	label.TextColor3 = active and Theme.Colors.PillActiveText or Theme.Colors.TextPrimary
end

function ImportsView.create(parent, callbacks)
	callbacks = callbacks or {}

	local root = Instance.new("Frame")
	root.Name = "ImportsView"
	root.Size = UDim2.fromScale(1, 1)
	root.BackgroundTransparency = 1
	root.ClipsDescendants = true
	root.Visible = false
	root.Parent = parent

	local scroll = Instance.new("ScrollingFrame")
	scroll.Name = "ImportsScroll"
	scroll.Size = UDim2.fromScale(1, 1)
	scroll.BackgroundTransparency = 1
	scroll.BorderSizePixel = 0
	scroll.ClipsDescendants = true
	scroll.ScrollBarThickness = 4
	scroll.ScrollBarImageColor3 = Theme.Colors.TextMuted
	scroll.ScrollBarImageTransparency = 0.72
	scroll.CanvasSize = UDim2.new(0, 0, 0, 0)
	scroll.AutomaticCanvasSize = Enum.AutomaticSize.Y
	scroll.Parent = root
	Components.padding(scroll, 20, 24, Theme.Layout.BottomScrollPad, 24)
	Components.listLayout(scroll, Enum.FillDirection.Vertical, 14)

	local heading = Components.label(scroll, "Imports", 26, "Bold", Theme.Colors.TextPrimary)
	heading.LayoutOrder = 0
	heading.Size = UDim2.new(1, 0, 0, 34)

	local form = Instance.new("Frame")
	form.Name = "ImportForm"
	form.LayoutOrder = 1
	form.Size = UDim2.new(1, 0, 0, 0)
	form.AutomaticSize = Enum.AutomaticSize.Y
	form.BackgroundTransparency = 1
	form.Parent = scroll
	Components.listLayout(form, Enum.FillDirection.Vertical, 12)

	local sourceRow = Instance.new("Frame")
	sourceRow.LayoutOrder = 1
	sourceRow.Size = UDim2.new(1, 0, 0, 40)
	sourceRow.BackgroundTransparency = 1
	sourceRow.Parent = form

	local urlBox = Instance.new("TextBox")
	urlBox.Name = "PlaylistInput"
	urlBox.Size = UDim2.new(1, -166, 1, 0)
	urlBox.BackgroundColor3 = Theme.Colors.BgElevated
	urlBox.Text = ""
	urlBox.PlaceholderText = "Paste a YouTube playlist link or playlist ID"
	urlBox.PlaceholderColor3 = Theme.Colors.TextMuted
	urlBox.TextColor3 = Theme.Colors.TextPrimary
	urlBox.TextSize = 14
	urlBox.ClearTextOnFocus = false
	urlBox.TextXAlignment = Enum.TextXAlignment.Left
	urlBox.TextTruncate = Enum.TextTruncate.AtEnd
	urlBox.Parent = sourceRow
	Components.padding(urlBox, 0, 12, 0, 12)
	Components.corner(urlBox, Theme.Radii.Card)
	Components.stroke(urlBox, Theme.Colors.Divider, 0.88, 1)
	Theme.applyFont(urlBox, "Regular")

	local fetchButton = Components.pillChip(sourceRow, "Fetch Playlist", true, nil)
	fetchButton.AnchorPoint = Vector2.new(1, 0.5)
	fetchButton.Position = UDim2.new(1, -38, 0.5, 0)
	fetchButton.Size = UDim2.fromOffset(122, 34)

	local clearButton = Components.iconButton(sourceRow, "close", 32, 16, nil, Theme.Colors.TextMuted)
	clearButton.AnchorPoint = Vector2.new(1, 0.5)
	clearButton.Position = UDim2.new(1, 0, 0.5, 0)
	clearButton.Size = UDim2.fromOffset(32, 32)

	local normalizedLabel = Components.label(form, "Playlist ID will appear here", 12, "Regular", Theme.Colors.TextMuted)
	normalizedLabel.LayoutOrder = 2
	normalizedLabel.Size = UDim2.new(1, 0, 0, 18)

	local statusLabel = Components.label(form, "Paste a playlist link or ID to get started.", 13, "Regular", Theme.Colors.TextSecondary)
	statusLabel.LayoutOrder = 3
	statusLabel.Size = UDim2.new(1, 0, 0, 20)

	local preview = Instance.new("Frame")
	preview.Name = "PlaylistPreview"
	preview.LayoutOrder = 4
	preview.Size = UDim2.new(1, 0, 0, 92)
	preview.BackgroundColor3 = Theme.Colors.BgElevated
	preview.Visible = false
	preview.Parent = form
	Components.corner(preview, Theme.Radii.Card)
	Components.stroke(preview, Theme.Colors.Divider, 0.9, 1)

	local previewThumb = Instance.new("ImageLabel")
	previewThumb.Position = UDim2.fromOffset(10, 10)
	previewThumb.Size = UDim2.fromOffset(72, 72)
	previewThumb.BackgroundColor3 = Theme.Colors.BgSkeleton
	previewThumb.ScaleType = Enum.ScaleType.Crop
	previewThumb.Parent = preview
	Components.corner(previewThumb, Theme.Radii.Card)

	local previewTitle = Components.label(preview, "", 17, "Bold", Theme.Colors.TextPrimary)
	previewTitle.Position = UDim2.fromOffset(96, 14)
	previewTitle.Size = UDim2.new(1, -112, 0, 24)

	local previewAuthor = Components.label(preview, "", 13, "Regular", Theme.Colors.TextSecondary)
	previewAuthor.Position = UDim2.fromOffset(96, 42)
	previewAuthor.Size = UDim2.new(1, -112, 0, 18)

	local previewCount = Components.label(preview, "", 12, "Medium", Theme.Colors.TextMuted)
	previewCount.Position = UDim2.fromOffset(96, 64)
	previewCount.Size = UDim2.new(1, -112, 0, 16)

	local selectionPanel = Instance.new("Frame")
	selectionPanel.Name = "SelectionPanel"
	selectionPanel.LayoutOrder = 5
	selectionPanel.Size = UDim2.new(1, 0, 0, 0)
	selectionPanel.AutomaticSize = Enum.AutomaticSize.Y
	selectionPanel.BackgroundTransparency = 1
	selectionPanel.Visible = false
	selectionPanel.Parent = form
	Components.listLayout(selectionPanel, Enum.FillDirection.Vertical, 8)

	local toolbar = Instance.new("Frame")
	toolbar.LayoutOrder = 1
	toolbar.Size = UDim2.new(1, 0, 0, 36)
	toolbar.BackgroundTransparency = 1
	toolbar.Parent = selectionPanel
	Components.listLayout(toolbar, Enum.FillDirection.Horizontal, 6, Enum.HorizontalAlignment.Left, Enum.VerticalAlignment.Center)

	local bulkButtons = {}
for _, spec in ipairs({
	{ name = "Select All", key = "all" },
	{ name = "Clear", key = "clear" },
	{ name = "Invert", key = "invert" },
}) do
	local button = Components.pillChip(toolbar, spec.name, false, nil)
	button.Size = UDim2.fromOffset(0, 30)
	bulkButtons[spec.key] = button
end

	local filterBox = Instance.new("TextBox")
	filterBox.Name = "PlaylistFilter"
	filterBox.LayoutOrder = 4
	filterBox.Size = UDim2.new(1, -288, 0, 30)
	filterBox.BackgroundColor3 = Theme.Colors.BgElevated
	filterBox.Text = ""
	filterBox.PlaceholderText = "Filter tracks"
	filterBox.PlaceholderColor3 = Theme.Colors.TextMuted
	filterBox.TextColor3 = Theme.Colors.TextPrimary
	filterBox.TextSize = 12
	filterBox.ClearTextOnFocus = false
	filterBox.TextXAlignment = Enum.TextXAlignment.Left
	filterBox.TextTruncate = Enum.TextTruncate.AtEnd
	filterBox.Parent = toolbar
	Components.padding(filterBox, 0, 10, 0, 10)
	Components.corner(filterBox, Theme.Radii.Pill)
	Theme.applyFont(filterBox, "Regular")

	local rangeRow = Instance.new("Frame")
	rangeRow.LayoutOrder = 2
	rangeRow.Size = UDim2.new(1, 0, 0, 34)
	rangeRow.BackgroundTransparency = 1
	rangeRow.Parent = selectionPanel

	local rangeLabel = Components.label(rangeRow, "Select range", 12, "Medium", Theme.Colors.TextSecondary)
	rangeLabel.Size = UDim2.fromOffset(88, 30)

	local rangeBox = Instance.new("TextBox")
	rangeBox.Size = UDim2.fromOffset(116, 30)
	rangeBox.Position = UDim2.fromOffset(94, 0)
	rangeBox.BackgroundColor3 = Theme.Colors.BgElevated
	rangeBox.Text = ""
	rangeBox.PlaceholderText = "1-20 or 20"
	rangeBox.PlaceholderColor3 = Theme.Colors.TextMuted
	rangeBox.TextColor3 = Theme.Colors.TextPrimary
	rangeBox.TextSize = 12
	rangeBox.ClearTextOnFocus = false
	rangeBox.Parent = rangeRow
	Components.padding(rangeBox, 0, 9, 0, 9)
	Components.corner(rangeBox, Theme.Radii.Card)
	Theme.applyFont(rangeBox, "Regular")

	local rangeButton = Components.pillChip(rangeRow, "Apply", false, nil)
	rangeButton.Position = UDim2.fromOffset(218, 0)
	rangeButton.Size = UDim2.fromOffset(68, 30)

	local destinationHeader = Components.label(selectionPanel, "Save selected tracks to", 14, "Medium", Theme.Colors.TextPrimary)
	destinationHeader.LayoutOrder = 3
	destinationHeader.Size = UDim2.new(1, 0, 0, 20)

	local destinationModes = Instance.new("Frame")
	destinationModes.LayoutOrder = 4
	destinationModes.Size = UDim2.new(1, 0, 0, 34)
	destinationModes.BackgroundTransparency = 1
	destinationModes.Parent = selectionPanel
	Components.listLayout(destinationModes, Enum.FillDirection.Horizontal, 8)

	local newModeButton, newModeLabel = Components.pillChip(destinationModes, "New playlist", true, nil)
	local existingModeButton, existingModeLabel = Components.pillChip(destinationModes, "Existing playlist", false, nil)
newModeButton.Size = UDim2.fromOffset(0, 30)
existingModeButton.Size = UDim2.fromOffset(0, 30)

	local newNameBox = Instance.new("TextBox")
	newNameBox.Name = "NewPlaylistName"
	newNameBox.LayoutOrder = 5
	newNameBox.Size = UDim2.new(1, 0, 0, 34)
	newNameBox.BackgroundColor3 = Theme.Colors.BgElevated
	newNameBox.Text = ""
	newNameBox.PlaceholderText = "New playlist name"
	newNameBox.PlaceholderColor3 = Theme.Colors.TextMuted
	newNameBox.TextColor3 = Theme.Colors.TextPrimary
	newNameBox.TextSize = 13
	newNameBox.ClearTextOnFocus = false
	newNameBox.TextXAlignment = Enum.TextXAlignment.Left
	newNameBox.Parent = selectionPanel
	Components.padding(newNameBox, 0, 10, 0, 10)
	Components.corner(newNameBox, Theme.Radii.Card)
	Theme.applyFont(newNameBox, "Regular")

	local targetScroll = Instance.new("ScrollingFrame")
	targetScroll.Name = "PlaylistTargets"
	targetScroll.LayoutOrder = 6
	targetScroll.Size = UDim2.new(1, 0, 0, 38)
	targetScroll.BackgroundTransparency = 1
	targetScroll.BorderSizePixel = 0
	targetScroll.ClipsDescendants = true
	targetScroll.ScrollBarThickness = 2
	targetScroll.ScrollBarImageColor3 = Theme.Colors.TextMuted
	targetScroll.ScrollingDirection = Enum.ScrollingDirection.X
	targetScroll.AutomaticCanvasSize = Enum.AutomaticSize.X
	targetScroll.CanvasSize = UDim2.new(0, 0, 0, 0)
	targetScroll.Visible = false
	targetScroll.Parent = selectionPanel
	Components.listLayout(targetScroll, Enum.FillDirection.Horizontal, 8)

	local optionsRow = Instance.new("Frame")
	optionsRow.LayoutOrder = 7
	optionsRow.Size = UDim2.new(1, 0, 0, 34)
	optionsRow.BackgroundTransparency = 1
	optionsRow.Parent = selectionPanel
	Components.listLayout(optionsRow, Enum.FillDirection.Horizontal, 8)

	local skipDuplicates = true
	local autoCache = false
	local skipButton, skipLabel = Components.pillChip(optionsRow, "Skip duplicates: On", true, nil)
	local cacheButton, cacheLabel = Components.pillChip(optionsRow, "Auto-cache MP3: Off", false, nil)
skipButton.Size = UDim2.fromOffset(0, 30)
cacheButton.Size = UDim2.fromOffset(0, 30)

	local actionRow = Instance.new("Frame")
	actionRow.LayoutOrder = 8
	actionRow.Size = UDim2.new(1, 0, 0, 0)
	actionRow.AutomaticSize = Enum.AutomaticSize.Y
	actionRow.BackgroundTransparency = 1
	actionRow.Parent = selectionPanel
	Components.listLayout(actionRow, Enum.FillDirection.Horizontal, 8)
	actionRow:FindFirstChildOfClass("UIListLayout").Wraps = true

	local playSelectedButton = Components.pillChip(actionRow, "Play Selected", false, nil)
playSelectedButton.Size = UDim2.fromOffset(0, 34)
local queueSelectedButton = Components.pillChip(actionRow, "Add to Queue", false, nil)
queueSelectedButton.Size = UDim2.fromOffset(0, 34)
local importButton, importButtonLabel = Components.pillChip(actionRow, "Import Selected (0)", true, nil)
importButton.Size = UDim2.fromOffset(0, 34)

	local progressText = Components.label(selectionPanel, "", 12, "Medium", Theme.Colors.TextSecondary)
	progressText.LayoutOrder = 9
	progressText.Size = UDim2.new(1, 0, 0, 18)

	local progressBack = Instance.new("Frame")
	progressBack.LayoutOrder = 10
	progressBack.Size = UDim2.new(1, 0, 0, 4)
	progressBack.BackgroundColor3 = Theme.Colors.BgElevated
	progressBack.Visible = false
	progressBack.Parent = selectionPanel
	Components.corner(progressBack, Theme.Radii.Pill)

	local progressFill = Instance.new("Frame")
	progressFill.Size = UDim2.new(0, 0, 1, 0)
	progressFill.BackgroundColor3 = Theme.Colors.ProgressRed
	progressFill.Parent = progressBack
	Components.corner(progressFill, Theme.Radii.Pill)

	local trackList = Instance.new("ScrollingFrame")
	trackList.Name = "PlaylistTracks"
	trackList.LayoutOrder = 11
	trackList.Size = UDim2.new(1, 0, 0, 260)
	trackList.BackgroundColor3 = Theme.Colors.BgPrimary
	trackList.BackgroundTransparency = 0.18
	trackList.BorderSizePixel = 0
	trackList.ClipsDescendants = true
	trackList.ScrollBarThickness = 4
	trackList.ScrollBarImageColor3 = Theme.Colors.TextMuted
	trackList.AutomaticCanvasSize = Enum.AutomaticSize.Y
	trackList.CanvasSize = UDim2.new(0, 0, 0, 0)
	trackList.Parent = selectionPanel
	Components.corner(trackList, Theme.Radii.Card)
	Components.padding(trackList, 6, 8, 8, 8)
	Components.listLayout(trackList, Enum.FillDirection.Vertical, 2)

	local detail = Instance.new("Frame")
	detail.Name = "OnlinePlaylistDetail"
	detail.LayoutOrder = 1
	detail.Size = UDim2.new(1, 0, 0, 0)
	detail.AutomaticSize = Enum.AutomaticSize.Y
	detail.BackgroundTransparency = 1
	detail.Visible = false
	detail.Parent = scroll
	Components.listLayout(detail, Enum.FillDirection.Vertical, 12)

	local detailBack, detailBackLabel = Components.pillChip(detail, "Back to Imports", false, nil)
	detailBack.LayoutOrder = 1
	detailBack.Size = UDim2.fromOffset(0, 32)

	local detailHero = Instance.new("Frame")
	detailHero.LayoutOrder = 2
	detailHero.Size = UDim2.new(1, 0, 0, 132)
	detailHero.BackgroundColor3 = Theme.Colors.BgElevated
	detailHero.Parent = detail
	Components.corner(detailHero, Theme.Radii.Card)
	Components.stroke(detailHero, Theme.Colors.Divider, 0.9, 1)

	local detailThumb = Instance.new("ImageLabel")
	detailThumb.Position = UDim2.fromOffset(12, 12)
	detailThumb.Size = UDim2.fromOffset(108, 108)
	detailThumb.BackgroundColor3 = Theme.Colors.BgSkeleton
	detailThumb.ScaleType = Enum.ScaleType.Crop
	detailThumb.Parent = detailHero
	Components.corner(detailThumb, Theme.Radii.Card)

	local detailTitle = Components.label(detailHero, "", 21, "Bold", Theme.Colors.TextPrimary)
	detailTitle.Position = UDim2.fromOffset(136, 18)
	detailTitle.Size = UDim2.new(1, -152, 0, 28)

	local detailMeta = Components.label(detailHero, "", 13, "Regular", Theme.Colors.TextSecondary)
	detailMeta.Position = UDim2.fromOffset(136, 50)
	detailMeta.Size = UDim2.new(1, -152, 0, 20)

	local detailDescription = Components.label(detailHero, "", 12, "Regular", Theme.Colors.TextMuted)
	detailDescription.Position = UDim2.fromOffset(136, 76)
	detailDescription.Size = UDim2.new(1, -152, 0, 40)
	detailDescription.TextWrapped = true

	local detailActions = Instance.new("Frame")
	detailActions.LayoutOrder = 3
	detailActions.Size = UDim2.new(1, 0, 0, 36)
	detailActions.BackgroundTransparency = 1
	detailActions.Parent = detail
	Components.listLayout(detailActions, Enum.FillDirection.Horizontal, 8)

	local detailPlay = Components.pillChip(detailActions, "Play all", true, nil)
detailPlay.Size = UDim2.fromOffset(0, 32)
local detailShuffle = Components.pillChip(detailActions, "Shuffle", false, nil)
detailShuffle.Size = UDim2.fromOffset(0, 32)
local detailSave = Components.pillChip(detailActions, "Save to Library", false, nil)
detailSave.Size = UDim2.fromOffset(0, 32)
local detailImport = Components.pillChip(detailActions, "Open in Imports", false, nil)
detailImport.Size = UDim2.fromOffset(0, 32)
local detailQueue = Components.pillChip(detailActions, "Add all to Queue", false, nil)
detailQueue.Size = UDim2.fromOffset(0, 32)

	local detailProgress = Components.label(detail, "", 12, "Medium", Theme.Colors.TextSecondary)
	detailProgress.LayoutOrder = 4
	detailProgress.Size = UDim2.new(1, 0, 0, 18)

	local detailTrackList = Instance.new("ScrollingFrame")
	detailTrackList.Name = "OnlinePlaylistTracks"
	detailTrackList.LayoutOrder = 5
	detailTrackList.Size = UDim2.new(1, 0, 0, 300)
	detailTrackList.BackgroundColor3 = Theme.Colors.BgPrimary
	detailTrackList.BackgroundTransparency = 0.18
	detailTrackList.BorderSizePixel = 0
	detailTrackList.ClipsDescendants = true
	detailTrackList.ScrollBarThickness = 4
	detailTrackList.ScrollBarImageColor3 = Theme.Colors.TextMuted
	detailTrackList.AutomaticCanvasSize = Enum.AutomaticSize.Y
	detailTrackList.CanvasSize = UDim2.new(0, 0, 0, 0)
	detailTrackList.Parent = detail
	Components.corner(detailTrackList, Theme.Radii.Card)
	Components.padding(detailTrackList, 6, 8, 8, 8)
	Components.listLayout(detailTrackList, Enum.FillDirection.Vertical, 2)

	local currentPlaylist = nil
	local selected = {}
	local trackRows = {}
	local selectedTarget = "liked"
	local destinationMode = "new"
	local renderToken = 0
	local fetchToken = 0
	local isOnlineOverlay = false

	local function clearRows(list)
		for _, child in ipairs(list:GetChildren()) do
			if not child:IsA("UIListLayout") and not child:IsA("UIPadding") then
				child:Destroy()
			end
		end
	end

	local function selectedTracks()
		local out = {}
		for index, track in ipairs(currentPlaylist and currentPlaylist.tracks or {}) do
			if selected[index] then
				out[#out + 1] = track
			end
		end
		return out
	end

	local function updateSelectedCount()
		local count = #selectedTracks()
		importButtonLabel.Text = string.format("Import Selected (%d)", count)
	end

	local function applyFilter()
		local query = string.lower(trim(filterBox.Text))
		for _, record in ipairs(trackRows) do
			local text = string.lower((record.track.title or "") .. " " .. (record.track.artist or ""))
			record.row.Visible = query == "" or string.find(text, query, 1, true) ~= nil
		end
	end

	local function buildTrackRow(list, track, index, token, withCheckbox, collectionTracks)
		local row = Instance.new("TextButton")
		row.Name = "Track_" .. tostring(index)
		row.Size = UDim2.new(1, 0, 0, 54)
		row.BackgroundColor3 = Theme.Colors.SurfaceHover
		row.BackgroundTransparency = 1
		row.Text = ""
		row.AutoButtonColor = false
		row.ClipsDescendants = true
		Components.corner(row, Theme.Radii.Card)

		local thumb = Instance.new("ImageLabel")
		thumb.Position = UDim2.fromOffset(8, 6)
		thumb.Size = UDim2.fromOffset(42, 42)
		thumb.BackgroundColor3 = Theme.Colors.BgCard
		thumb.ScaleType = Enum.ScaleType.Crop
		thumb.Parent = row
		Components.corner(thumb, Theme.Radii.MiniThumb)

		local title = Components.label(row, track.title or "Unknown", 13, "Medium", Theme.Colors.TextPrimary)
		title.Position = UDim2.fromOffset(60, 7)
		title.Size = UDim2.new(1, withCheckbox and -150 or -120, 0, 19)

		local artist = Components.label(row, track.artist or "Unknown Artist", 11, "Regular", Theme.Colors.TextSecondary)
		artist.Position = UDim2.fromOffset(60, 29)
		artist.Size = UDim2.new(1, withCheckbox and -150 or -120, 0, 16)

		local time = Components.label(row, track.duration or "", 11, "Regular", Theme.Colors.TextMuted)
		time.AnchorPoint = Vector2.new(1, 0.5)
		time.Position = UDim2.new(1, withCheckbox and -42 or -12, 0.5, 0)
		time.Size = UDim2.fromOffset(46, 18)
		time.TextXAlignment = Enum.TextXAlignment.Right

		local checkButton = nil
		local checkIcon = nil
		if withCheckbox then
			checkButton = Instance.new("TextButton")
			checkButton.AnchorPoint = Vector2.new(1, 0.5)
			checkButton.Position = UDim2.new(1, -10, 0.5, 0)
			checkButton.Size = UDim2.fromOffset(24, 24)
			checkButton.BackgroundColor3 = selected[index] and Theme.Colors.AccentRed or Theme.Colors.BgElevated
			checkButton.BackgroundTransparency = selected[index] and 0 or 0.1
			checkButton.Text = ""
			checkButton.AutoButtonColor = false
			checkButton.Parent = row
			Components.corner(checkButton, Theme.Radii.Pill)
			checkIcon = Instance.new("ImageLabel")
			checkIcon.AnchorPoint = Vector2.new(0.5, 0.5)
			checkIcon.Position = UDim2.fromScale(0.5, 0.5)
			checkIcon.Size = UDim2.fromOffset(15, 15)
			checkIcon.BackgroundTransparency = 1
			checkIcon.ImageTransparency = selected[index] and 0 or 1
			checkIcon.Parent = checkButton
			Icons.apply(checkIcon, "check", Color3.new(1, 1, 1))
		end

		local function toggleSelection()
			selected[index] = not selected[index]
			if checkButton and checkIcon then
				checkButton.BackgroundColor3 = selected[index] and Theme.Colors.AccentRed or Theme.Colors.BgElevated
				checkButton.BackgroundTransparency = selected[index] and 0 or 0.1
				checkIcon.ImageTransparency = selected[index] and 0 or 1
			end
			updateSelectedCount()
		end

		row.MouseEnter:Connect(function()
			Components.tween(row, Theme.Tweens.Fast, { BackgroundTransparency = 0.92 })
		end)
		row.MouseLeave:Connect(function()
			Components.tween(row, Theme.Tweens.Fast, { BackgroundTransparency = 1 })
		end)
		if withCheckbox then
			row.MouseButton1Click:Connect(toggleSelection)
			checkButton.MouseButton1Click:Connect(toggleSelection)
		else
			row.MouseButton1Click:Connect(function()
			Player.playTrack(track, collectionTracks, index)
			end)
		end

		row.Parent = list
		Player.loadThumb(track.id, track.thumbnail, thumb)
		if withCheckbox then
			table.insert(trackRows, { row = row, track = track, index = index })
		end
		return row
	end

	local function renderTracks(list, tracks, withCheckbox, token)
		clearRows(list)
		if withCheckbox then trackRows = {} end
		for index, track in ipairs(tracks or {}) do
			if token ~= renderToken or not list.Parent then return end
			buildTrackRow(list, track, index, token, withCheckbox, tracks)
			if index % 20 == 0 then
				task.wait()
			end
		end
		if withCheckbox then
			applyFilter()
			updateSelectedCount()
		end
	end

	local function updatePreview(data)
		preview.Visible = data ~= nil
		selectionPanel.Visible = data ~= nil
		if not data then return end
		previewTitle.Text = data.title or "Untitled playlist"
		previewAuthor.Text = data.author or "YouTube Music"
		previewCount.Text = string.format("%d tracks found", tonumber(data.trackCount) or #(data.tracks or {}))
		newNameBox.Text = data.title or "YouTube playlist"
		Player.loadThumb(data.id, data.thumbnail, previewThumb)
	end

	local function fetchPlaylist(input, onComplete)
		local id = normalizePlaylistId(input)
		if id == "" then
			statusLabel.Text = "Enter a valid playlist ID or a YouTube playlist URL."
			return
		end
		fetchToken += 1
		local token = fetchToken
		normalizedLabel.Text = "Playlist ID: " .. id
		statusLabel.Text = "Fetching playlist…"
		selectionPanel.Visible = false
		preview.Visible = false
		task.spawn(function()
			local url = Config.WORKER_URL .. "/playlist?list=" .. Http.urlEncode(id)
			local data = Http.getJson(url)
			if token ~= fetchToken or not root.Parent then return end
			if not data or type(data.tracks) ~= "table" then
				statusLabel.Text = "Could not load this playlist. Check the link or try again."
				return
			end
			data.id = data.id or id
			data.tracks = data.tracks or {}
			currentPlaylist = data
			selected = {}
			for index = 1, #data.tracks do selected[index] = true end
			filterBox.Text = ""
			statusLabel.Text = "Playlist ready. Choose tracks and where to save them."
			updatePreview(data)
			renderToken += 1
			local rowToken = renderToken
			task.spawn(function()
				renderTracks(trackList, data.tracks, true, rowToken)
			end)
			if onComplete then onComplete(data) end
		end)
	end

	local function updateDestination()
		setChipState(newModeButton, newModeLabel, destinationMode == "new")
		setChipState(existingModeButton, existingModeLabel, destinationMode == "existing")
		newNameBox.Visible = destinationMode == "new"
		targetScroll.Visible = destinationMode == "existing"
	end

	local function refreshTargets()
		for _, child in ipairs(targetScroll:GetChildren()) do
			if not child:IsA("UIListLayout") then child:Destroy() end
		end
		local options = { { id = "liked", name = "Liked Music" } }
		for index, playlist in ipairs(Player.data.playlists or {}) do
			options[#options + 1] = { id = index, name = playlist.name or ("Playlist " .. index) }
		end
		for _, option in ipairs(options) do
			local active = option.id == selectedTarget
			local button, label = Components.pillChip(targetScroll, option.name, active, nil)
			button.Size = UDim2.fromOffset(0, 30)
			button.MouseButton1Click:Connect(function()
				selectedTarget = option.id
				refreshTargets()
			end)
		end
	end

	local function playTracks(tracks, shuffle)
		if #tracks == 0 then
			Player.toast("No tracks selected")
			return
		end
		local queue = table.clone(tracks)
		if shuffle then
			for index = #queue, 2, -1 do
				local other = math.random(1, index)
				queue[index], queue[other] = queue[other], queue[index]
			end
		end
		Player.playTrack(queue[1], queue, 1)
	end

	local function queueTracks(tracks)
		if #tracks == 0 then
			Player.toast("No tracks selected")
			return
		end
		for _, track in ipairs(tracks) do Player.addToQueue(track) end
	end

	local function importTracks(tracks, name, reportLabel)
		if #tracks == 0 then
			Player.toast("Select at least one track first")
			return
		end
		if destinationMode == "existing" and type(selectedTarget) == "number" and not Player.data.playlists[selectedTarget] then
			Player.toast("Choose a playlist that still exists")
			return
		end
		local targetMode = reportLabel == detailProgress and "new" or destinationMode
		local targetId = reportLabel == detailProgress and "liked" or selectedTarget
		local playlistIndex = nil
		if targetMode == "new" then
			playlistIndex = Player.createPlaylist(trim(name) ~= "" and trim(name) or (currentPlaylist and currentPlaylist.title) or "Imported playlist")
		elseif targetId ~= "liked" then
			playlistIndex = targetId
		end
		local targetPlaylist = playlistIndex and Player.data.playlists[playlistIndex] or nil
		local seen = {}
		if skipDuplicates then
			if targetId == "liked" and targetMode ~= "new" then
				for id in pairs(Player.data.liked or {}) do seen[id] = true end
			elseif targetPlaylist then
				for _, track in ipairs(targetPlaylist.tracks or {}) do seen[track.id] = true end
			end
		end

		task.spawn(function()
			local added = 0
			local skipped = 0
			for index, track in ipairs(tracks) do
				local duplicate = seen[track.id] == true
				if duplicate and skipDuplicates then
					skipped += 1
				else
					local copy = {
						id = track.id,
						title = track.title,
						artist = track.artist,
						album = track.album,
						duration = track.duration,
						thumbnail = track.thumbnail,
						isVideo = track.isVideo,
					}
					if targetMode == "existing" and targetId == "liked" then
						Player.data.liked[copy.id] = copy
					elseif targetPlaylist then
						targetPlaylist.tracks = targetPlaylist.tracks or {}
						table.insert(targetPlaylist.tracks, copy)
					end
					seen[track.id] = true
					added += 1
				end
				reportLabel.Text = string.format("Importing %d / %d", index, #tracks)
				progressBack.Visible = true
				progressFill.Size = UDim2.new(index / #tracks, 0, 1, 0)
				if index % 12 == 0 then task.wait() end
			end
			Storage.saveData(Player.data)
			if Player.notifyLibraryChanged then Player.notifyLibraryChanged() end
			if autoCache then
				task.spawn(function()
					for _, track in ipairs(tracks) do
						if not Player.isDownloaded(track.id) then
							local finished = false
						Player.downloadTrack(track, function() finished = true end)
						while not finished do task.wait(0.1) end
					end
					end
				end)
			end
			reportLabel.Text = string.format("Imported %d tracks; skipped %d duplicates.", added, skipped)
			progressFill.Size = UDim2.new(1, 0, 1, 0)
			Player.toast(string.format("Imported %d tracks", added))
			refreshTargets()
		end)
	end

	local function fillDetail(data)
		currentPlaylist = data
		detailTitle.Text = data.title or "YouTube playlist"
		detailMeta.Text = string.format("%s  •  %d tracks", data.author or "YouTube Music", tonumber(data.trackCount) or #(data.tracks or {}))
		detailDescription.Text = data.description or ""
		Player.loadThumb(data.id, data.thumbnail, detailThumb)
		detailProgress.Text = ""
		renderToken += 1
		local token = renderToken
		task.spawn(function()
			renderTracks(detailTrackList, data.tracks or {}, false, token)
		end)
	end

	local function showOnlinePlaylist(item, openAsOverlay)
		local id = (item and (item.playlistId or item.browseId or item.id)) or ""
		isOnlineOverlay = openAsOverlay == true
		if isOnlineOverlay then root.Visible = true end
		heading.Visible = not isOnlineOverlay
		detailBackLabel.Text = isOnlineOverlay and "Back" or "Back to Imports"
		form.Visible = false
		detail.Visible = true
		statusLabel.Text = "Loading playlist…"
		fetchPlaylist(id, function(data)
			if not root.Parent then return end
			fillDetail(data)
		end)
		detailProgress.Text = "Loading playlist…"
		scroll.CanvasPosition = Vector2.zero
	end

	local function openImportWithPlaylist()
		if not currentPlaylist then return end
		isOnlineOverlay = false
		heading.Visible = true
		detail.Visible = false
		form.Visible = true
		urlBox.Text = currentPlaylist.id or ""
		selected = {}
		for index = 1, #(currentPlaylist.tracks or {}) do selected[index] = true end
		updatePreview(currentPlaylist)
		renderToken += 1
		local token = renderToken
		task.spawn(function() renderTracks(trackList, currentPlaylist.tracks or {}, true, token) end)
		scroll.CanvasPosition = Vector2.zero
	end

	local function setInputHint()
		local id = normalizePlaylistId(urlBox.Text)
		normalizedLabel.Text = id ~= "" and ("Playlist ID: " .. id) or "Supported: playlist links, watch links with list=, or raw IDs"
	end

	local function applyRange()
		local raw = trim(rangeBox.Text)
		local first, last = raw:match("^(%d+)%s*[-–]%s*(%d+)$")
		if first and last then
			first, last = tonumber(first), tonumber(last)
		else
			local count = tonumber(raw)
			if not count then
				Player.toast("Enter a range such as 1-20 or a first-track count")
				return
			end
			first, last = 1, math.floor(count)
		end
		if not first or not last then return end
		first = math.max(1, math.min(first, last))
		last = math.min(#(currentPlaylist and currentPlaylist.tracks or {}), math.max(first, last))
		for index = 1, #(currentPlaylist and currentPlaylist.tracks or {}) do
			selected[index] = index >= first and index <= last
		end
		for _, record in ipairs(trackRows) do
			local button = record.row:FindFirstChildOfClass("TextButton")
			if button then
				button.BackgroundColor3 = selected[record.index] and Theme.Colors.AccentRed or Theme.Colors.BgElevated
				button.BackgroundTransparency = selected[record.index] and 0 or 0.1
				local icon = button:FindFirstChildOfClass("ImageLabel")
				if icon then icon.ImageTransparency = selected[record.index] and 0 or 1 end
			end
		end
		updateSelectedCount()
	end

	urlBox:GetPropertyChangedSignal("Text"):Connect(setInputHint)
	urlBox.FocusLost:Connect(function(enterPressed)
		if enterPressed then fetchPlaylist(urlBox.Text) end
	end)
	fetchButton.MouseButton1Click:Connect(function() fetchPlaylist(urlBox.Text) end)
	clearButton.MouseButton1Click:Connect(function()
		fetchToken += 1
		renderToken += 1
		urlBox.Text = ""
		filterBox.Text = ""
		rangeBox.Text = ""
		currentPlaylist = nil
		selected = {}
		statusLabel.Text = "Paste a playlist link or ID to get started."
		preview.Visible = false
		selectionPanel.Visible = false
		clearRows(trackList)
	end)

	bulkButtons.all.MouseButton1Click:Connect(function()
		for index = 1, #(currentPlaylist and currentPlaylist.tracks or {}) do selected[index] = true end
		for _, record in ipairs(trackRows) do
			local button = record.row:FindFirstChildOfClass("TextButton")
			if button then
				button.BackgroundColor3 = Theme.Colors.AccentRed
				button.BackgroundTransparency = 0
				local icon = button:FindFirstChildOfClass("ImageLabel")
				if icon then icon.ImageTransparency = 0 end
			end
		end
		updateSelectedCount()
	end)
	bulkButtons.clear.MouseButton1Click:Connect(function()
		for index = 1, #(currentPlaylist and currentPlaylist.tracks or {}) do selected[index] = false end
		for _, record in ipairs(trackRows) do
			local button = record.row:FindFirstChildOfClass("TextButton")
			if button then
				button.BackgroundColor3 = Theme.Colors.BgElevated
				button.BackgroundTransparency = 0.1
				local icon = button:FindFirstChildOfClass("ImageLabel")
				if icon then icon.ImageTransparency = 1 end
			end
		end
		updateSelectedCount()
	end)
	bulkButtons.invert.MouseButton1Click:Connect(function()
		for _, record in ipairs(trackRows) do
			selected[record.index] = not selected[record.index]
			local button = record.row:FindFirstChildOfClass("TextButton")
			if button then
				button.BackgroundColor3 = selected[record.index] and Theme.Colors.AccentRed or Theme.Colors.BgElevated
				button.BackgroundTransparency = selected[record.index] and 0 or 0.1
				local icon = button:FindFirstChildOfClass("ImageLabel")
				if icon then icon.ImageTransparency = selected[record.index] and 0 or 1 end
			end
		end
		updateSelectedCount()
	end)
	filterBox:GetPropertyChangedSignal("Text"):Connect(applyFilter)
	rangeButton.MouseButton1Click:Connect(applyRange)
	newModeButton.MouseButton1Click:Connect(function()
		destinationMode = "new"
		updateDestination()
	end)
	existingModeButton.MouseButton1Click:Connect(function()
		destinationMode = "existing"
		updateDestination()
	end)
	skipButton.MouseButton1Click:Connect(function()
		skipDuplicates = not skipDuplicates
		skipLabel.Text = "Skip duplicates: " .. (skipDuplicates and "On" or "Off")
		setChipState(skipButton, skipLabel, skipDuplicates)
	end)
	cacheButton.MouseButton1Click:Connect(function()
		autoCache = not autoCache
		cacheLabel.Text = "Auto-cache MP3: " .. (autoCache and "On" or "Off")
		setChipState(cacheButton, cacheLabel, autoCache)
	end)
	playSelectedButton.MouseButton1Click:Connect(function() playTracks(selectedTracks(), false) end)
	queueSelectedButton.MouseButton1Click:Connect(function() queueTracks(selectedTracks()) end)
	importButton.MouseButton1Click:Connect(function()
		importTracks(selectedTracks(), newNameBox.Text, progressText)
	end)
	detailBack.MouseButton1Click:Connect(function()
		if isOnlineOverlay then
			isOnlineOverlay = false
			heading.Visible = true
			root.Visible = false
		else
			detail.Visible = false
			form.Visible = true
			scroll.CanvasPosition = Vector2.zero
		end
	end)
	detailPlay.MouseButton1Click:Connect(function()
		playTracks(currentPlaylist and currentPlaylist.tracks or {}, false)
	end)
	detailShuffle.MouseButton1Click:Connect(function()
		playTracks(currentPlaylist and currentPlaylist.tracks or {}, true)
	end)
	detailQueue.MouseButton1Click:Connect(function()
		queueTracks(currentPlaylist and currentPlaylist.tracks or {})
	end)
	detailSave.MouseButton1Click:Connect(function()
		importTracks(currentPlaylist and currentPlaylist.tracks or {}, currentPlaylist and currentPlaylist.title or "Imported playlist", detailProgress)
	end)
	detailImport.MouseButton1Click:Connect(function()
		if isOnlineOverlay and callbacks.onOpenImports then
			callbacks.onOpenImports(currentPlaylist and currentPlaylist.id or "")
		else
			openImportWithPlaylist()
		end
	end)

	updateDestination()
	refreshTargets()
	setInputHint()

	return {
		frame = root,
		applyResponsive = function(windowWidth)
			trackList.Size = UDim2.new(1, 0, 0, windowWidth < 780 and 210 or 260)
			detailTrackList.Size = UDim2.new(1, 0, 0, windowWidth < 780 and 210 or 260)
		end,
		showPlaylist = showOnlinePlaylist,
		playPlaylist = function(item, shuffle)
			local id = (item and (item.playlistId or item.browseId or item.id)) or ""
			fetchPlaylist(id, function(data) playTracks(data.tracks or {}, shuffle == true) end)
		end,
		openImport = function(input)
			isOnlineOverlay = false
			heading.Visible = true
			root.Visible = true
			if input and input ~= "" then urlBox.Text = input end
			detail.Visible = false
			form.Visible = true
			if input and input ~= "" then fetchPlaylist(input) end
		end,
		refreshTargets = refreshTargets,
		applyTheme = function()
			preview.BackgroundColor3 = Theme.Colors.BgElevated
			detailHero.BackgroundColor3 = Theme.Colors.BgElevated
			trackList.BackgroundColor3 = Theme.Colors.BgPrimary
			detailTrackList.BackgroundColor3 = Theme.Colors.BgPrimary
			progressFill.BackgroundColor3 = Theme.Colors.ProgressRed
			updateDestination()
		end,
	}
end

return ImportsView

end

__YTM_MODULES["ui/views/notch"] = function()
local UserInputService = game:GetService("UserInputService")
local GuiService = game:GetService("GuiService")

local Theme = require("ui/theme")
local Icons = require("ui/icons")
local Components = require("ui/components")
local Player = require("core/player")

local Notch = {}

local TOP_BLEED = 16
local SIDE_BLEED = 16
local SHOULDER_SIZE = 18
local COMPACT_IDLE_W = 220
local COMPACT_PLAY_W = 292
local COMPACT_H = 42
local TOP_NOTCH_Y = 0
local SIDE_COMPACT_W = 54
local SIDE_COMPACT_H = 148
local EXPANDED_W = 428
local EXPANDED_H = 168
local SIDE_EXPANDED_W = 396
local SIDE_EXPANDED_H = 176
local NOTCH_BG = Color3.fromRGB(12, 12, 12)

function Notch.create(screenGui, callbacks)
	local root = Instance.new("Frame")
	root.Name = "YTM_PlasticineNotch"
	root.AnchorPoint = Vector2.new(0.5, 0)
	root.Position = UDim2.fromScale(0.5, 0)
	root.Size = UDim2.fromOffset(COMPACT_IDLE_W + SHOULDER_SIZE * 2, COMPACT_H)
	root.BackgroundTransparency = 1
	root.BorderSizePixel = 0
	root.ClipsDescendants = true
	root.Visible = false
	root.ZIndex = 90
	root.Parent = screenGui

	local shoulderL = Instance.new("ImageLabel")
	shoulderL.Name = "ShoulderLeft"
	shoulderL.AnchorPoint = Vector2.new(1, 0)
	shoulderL.Position = UDim2.new(0.5, -(COMPACT_IDLE_W / 2) + 2, 0, 0)
	shoulderL.Size = UDim2.fromOffset(SHOULDER_SIZE, SHOULDER_SIZE)
	shoulderL.BackgroundTransparency = 1
	shoulderL.ZIndex = 91
	shoulderL.Parent = root
	Icons.apply(shoulderL, "notch_shoulder_left", NOTCH_BG)

	local shoulderR = Instance.new("ImageLabel")
	shoulderR.Name = "ShoulderRight"
	shoulderR.AnchorPoint = Vector2.new(0, 0)
	shoulderR.Position = UDim2.new(0.5, (COMPACT_IDLE_W / 2) - 2, 0, 0)
	shoulderR.Size = UDim2.fromOffset(SHOULDER_SIZE, SHOULDER_SIZE)
	shoulderR.BackgroundTransparency = 1
	shoulderR.ZIndex = 91
	shoulderR.Parent = root
	Icons.apply(shoulderR, "notch_shoulder_right", NOTCH_BG)

	local pill = Instance.new("Frame")
	pill.Name = "NotchPill"
	pill.AnchorPoint = Vector2.new(0.5, 0)
	pill.Position = UDim2.new(0.5, 0, 0, -TOP_BLEED)
	pill.Size = UDim2.fromOffset(COMPACT_IDLE_W, COMPACT_H + TOP_BLEED)
	pill.BackgroundColor3 = NOTCH_BG
	pill.BorderSizePixel = 0
	pill.ClipsDescendants = true
	pill.ZIndex = 90
	pill.Parent = root

	local corner = Components.corner(pill, UDim.new(0, 18))
	local stroke = Components.stroke(pill, Theme.Colors.Divider, 0.84, 1)

	local body = Instance.new("Frame")
	body.Position = UDim2.fromOffset(0, TOP_BLEED)
	body.Size = UDim2.new(1, 0, 1, -TOP_BLEED)
	body.BackgroundTransparency = 1
	body.ZIndex = 91
	body.Parent = pill

	-- Horizontal Compact Pill (Top / Bottom)
	local compactH = Instance.new("TextButton")
	compactH.Size = UDim2.fromScale(1, 1)
	compactH.BackgroundTransparency = 1
	compactH.Text = ""
	compactH.AutoButtonColor = false
	compactH.ZIndex = 92
	compactH.Parent = body

	local cArt = Instance.new("ImageLabel")
	cArt.AnchorPoint = Vector2.new(0, 0.5)
	cArt.Position = UDim2.new(0, 12, 0.54, 0)
	cArt.Size = UDim2.fromOffset(20, 20)
	cArt.BackgroundColor3 = Theme.Colors.BgCard
	cArt.ScaleType = Enum.ScaleType.Crop
	cArt.ZIndex = 93
	cArt.Parent = compactH
	Components.corner(cArt, Theme.Radii.Pill)
	Icons.apply(cArt, "logo", nil, true)

	local cTitle = Components.label(compactH, "YTMusic", 12, "Medium", Theme.Colors.TextPrimary)
	cTitle.AnchorPoint = Vector2.new(0, 0.5)
	cTitle.Position = UDim2.new(0, 38, 0.54, 0)
	cTitle.Size = UDim2.new(1, -68, 0, 18)
	cTitle.ZIndex = 93

	local cEq = Components.equalizer(compactH, 14, Theme.Colors.AccentRed)
	cEq.AnchorPoint = Vector2.new(1, 0.5)
	cEq.Position = UDim2.new(1, -12, 0.5, 0)
	cEq.ZIndex = 93
	cEq.Visible = false

	-- Vertical Compact Tab (Left / Right)
	local compactV = Instance.new("TextButton")
	compactV.Size = UDim2.fromScale(1, 1)
	compactV.BackgroundTransparency = 1
	compactV.Text = ""
	compactV.AutoButtonColor = false
	compactV.Visible = false
	compactV.ZIndex = 92
	compactV.Parent = body

	local vLogo = Instance.new("ImageLabel")
	vLogo.AnchorPoint = Vector2.new(0.5, 0)
	vLogo.Position = UDim2.new(0.5, 0, 0, 14)
	vLogo.Size = UDim2.fromOffset(24, 24)
	vLogo.BackgroundTransparency = 1
	vLogo.ZIndex = 93
	vLogo.Parent = compactV
	Icons.apply(vLogo, "logo", nil, true)

	local vArt = Instance.new("ImageLabel")
	vArt.AnchorPoint = Vector2.new(0.5, 0.5)
	vArt.Position = UDim2.fromScale(0.5, 0.52)
	vArt.Size = UDim2.fromOffset(30, 30)
	vArt.BackgroundColor3 = Theme.Colors.BgCard
	vArt.ScaleType = Enum.ScaleType.Crop
	vArt.ZIndex = 93
	vArt.Parent = compactV
	Components.corner(vArt, Theme.Radii.MiniThumb)

	local vEq = Components.equalizer(compactV, 16, Theme.Colors.AccentRed)
	vEq.AnchorPoint = Vector2.new(0.5, 1)
	vEq.Position = UDim2.new(0.5, 0, 1, -14)
	vEq.ZIndex = 93
	vEq.Visible = false

	-- Expanded Mini-Player
	local expanded = Instance.new("Frame")
	expanded.Size = UDim2.fromScale(1, 1)
	expanded.BackgroundTransparency = 1
	expanded.Visible = false
	expanded.ZIndex = 92
	expanded.Parent = body
	Components.padding(expanded, 10, 14, 10, 14)

	local eArtBtn = Instance.new("TextButton")
	eArtBtn.Size = UDim2.fromOffset(56, 56)
	eArtBtn.BackgroundColor3 = Theme.Colors.BgCard
	eArtBtn.Text = ""
	eArtBtn.AutoButtonColor = false
	eArtBtn.ClipsDescendants = true
	eArtBtn.ZIndex = 93
	eArtBtn.Parent = expanded
	Components.corner(eArtBtn, Theme.Radii.Card)

	local eArt = Instance.new("ImageLabel")
	eArt.Size = UDim2.fromScale(1, 1)
	eArt.BackgroundTransparency = 1
	eArt.ScaleType = Enum.ScaleType.Crop
	eArt.ZIndex = 94
	eArt.Parent = eArtBtn

	local eArtNote = Instance.new("ImageLabel")
	eArtNote.AnchorPoint = Vector2.new(0.5, 0.5)
	eArtNote.Position = UDim2.fromScale(0.5, 0.5)
	eArtNote.Size = UDim2.fromOffset(24, 24)
	eArtNote.BackgroundTransparency = 1
	eArtNote.ZIndex = 94
	eArtNote.Parent = eArtBtn
	Icons.apply(eArtNote, "music_note", Theme.Colors.TextMuted)

	eArtBtn.MouseButton1Click:Connect(function()
		if callbacks and callbacks.onExpandMain then
			callbacks.onExpandMain()
		end
	end)

	local eTitle = Components.label(expanded, "Nothing playing", 14, "Bold", Theme.Colors.TextPrimary)
	eTitle.Position = UDim2.fromOffset(68, 2)
	eTitle.Size = UDim2.new(1, -142, 0, 20)
	eTitle.ZIndex = 93

	local eArtist = Components.label(expanded, "Click to open player", 12, "Regular", Theme.Colors.TextSecondary)
	eArtist.Position = UDim2.fromOffset(68, 22)
	eArtist.Size = UDim2.new(1, -142, 0, 16)
	eArtist.ZIndex = 93

	local eTopRight = Instance.new("Frame")
	eTopRight.AnchorPoint = Vector2.new(1, 0)
	eTopRight.Position = UDim2.fromScale(1, 0)
	eTopRight.Size = UDim2.fromOffset(70, 32)
	eTopRight.BackgroundTransparency = 1
	eTopRight.ZIndex = 93
	eTopRight.Parent = expanded
	Components.listLayout(eTopRight, Enum.FillDirection.Horizontal, 2, Enum.HorizontalAlignment.Right)

	local eLikeBtn, eLikeIcon = Components.iconButton(eTopRight, "thumb_up", 30, 16, function()
		if Player.currentTrack then
			Player.toggleLike(Player.currentTrack)
		end
	end)
	eLikeBtn.ZIndex = 94

	local eRestoreBtn = Components.iconButton(eTopRight, "expand", 30, 18, function()
		if callbacks and callbacks.onExpandMain then
			callbacks.onExpandMain()
		end
	end)
	eRestoreBtn.ZIndex = 94

	-- Transport + Volume Slider Row
	local eControls = Instance.new("Frame")
	eControls.Position = UDim2.fromOffset(68, 40)
	eControls.Size = UDim2.fromOffset(102, 28)
	eControls.BackgroundTransparency = 1
	eControls.ZIndex = 93
	eControls.Parent = expanded
	Components.listLayout(eControls, Enum.FillDirection.Horizontal, 2, Enum.HorizontalAlignment.Left, Enum.VerticalAlignment.Center)

	local pBtn = Components.iconButton(eControls, "skip_prev", 26, 17, function()
		Player.prev()
	end)
	pBtn.ZIndex = 94
	local plBtn, ePlayIcon = Components.iconButton(eControls, "play", 30, 20, function()
		Player.togglePlay()
	end)
	plBtn.ZIndex = 94
	local nBtn = Components.iconButton(eControls, "skip_next", 26, 17, function()
		Player.next()
	end)
	nBtn.ZIndex = 94

	-- Sleek Volume Slider with Knob & Percentage
	local eVolWrap = Instance.new("TextButton")
	eVolWrap.Position = UDim2.fromOffset(174, 41)
	eVolWrap.Size = UDim2.new(1, -252, 0, 26)
	eVolWrap.BackgroundTransparency = 1
	eVolWrap.Text = ""
	eVolWrap.ZIndex = 94
	eVolWrap.Parent = expanded

	local eVolIconBtn, eVolIcon = Components.iconButton(eVolWrap, "volume_high", 22, 15, function()
		Player.toggleMute()
	end)
	eVolIconBtn.Position = UDim2.fromOffset(0, 2)
	eVolIconBtn.ZIndex = 95

	local eVolTrack = Instance.new("Frame")
	eVolTrack.AnchorPoint = Vector2.new(0, 0.5)
	eVolTrack.Position = UDim2.new(0, 26, 0.5, 0)
	eVolTrack.Size = UDim2.new(1, -58, 0, 4)
	eVolTrack.BackgroundColor3 = Theme.Colors.Divider
	eVolTrack.BackgroundTransparency = 0.72
	eVolTrack.ZIndex = 94
	eVolTrack.Parent = eVolWrap
	Components.corner(eVolTrack, Theme.Radii.Pill)

	local eVolFill = Instance.new("Frame")
	eVolFill.Size = UDim2.new(Player.data.settings.volume or 0.75, 0, 1, 0)
	eVolFill.BackgroundColor3 = Theme.Colors.AccentRed
	eVolFill.ZIndex = 95
	eVolFill.Parent = eVolTrack
	Components.corner(eVolFill, Theme.Radii.Pill)

	local eVolKnob = Instance.new("Frame")
	eVolKnob.AnchorPoint = Vector2.new(0.5, 0.5)
	eVolKnob.Position = UDim2.fromScale(1, 0.5)
	eVolKnob.Size = UDim2.fromOffset(10, 10)
	eVolKnob.BackgroundColor3 = Color3.new(1, 1, 1)
	eVolKnob.BorderSizePixel = 0
	eVolKnob.ZIndex = 96
	eVolKnob.Parent = eVolFill
	Components.corner(eVolKnob, Theme.Radii.Pill)

	local eVolPct = Components.label(eVolWrap, "75%", 10, "Medium", Theme.Colors.TextSecondary)
	eVolPct.AnchorPoint = Vector2.new(1, 0.5)
	eVolPct.Position = UDim2.fromScale(1, 0.5)
	eVolPct.Size = UDim2.fromOffset(28, 16)
	eVolPct.TextXAlignment = Enum.TextXAlignment.Right
	eVolPct.ZIndex = 95

	local draggingVol = false
	local function applyNotchVol(x)
		local r = math.clamp((x - eVolTrack.AbsolutePosition.X) / math.max(1, eVolTrack.AbsoluteSize.X), 0, 1)
		Player.setVolume(r)
	end
	eVolWrap.MouseEnter:Connect(function()
		Components.tween(eVolTrack, Theme.Tweens.Fast, { Size = UDim2.new(1, -58, 0, 6) })
		Components.tween(eVolKnob, Theme.Tweens.Fast, { Size = UDim2.fromOffset(12, 12) })
	end)
	eVolWrap.MouseLeave:Connect(function()
		if not draggingVol then
			Components.tween(eVolTrack, Theme.Tweens.Fast, { Size = UDim2.new(1, -58, 0, 4) })
			Components.tween(eVolKnob, Theme.Tweens.Fast, { Size = UDim2.fromOffset(10, 10) })
		end
	end)
	eVolWrap.MouseButton1Down:Connect(function(x)
		draggingVol = true
		applyNotchVol(x)
	end)
	UserInputService.InputChanged:Connect(function(inp)
		if draggingVol and inp.UserInputType == Enum.UserInputType.MouseMovement then
			applyNotchVol(inp.Position.X)
		end
	end)
	UserInputService.InputEnded:Connect(function(inp)
		if draggingVol and inp.UserInputType == Enum.UserInputType.MouseButton1 then
			draggingVol = false
		end
	end)
	eVolWrap.MouseWheelForward:Connect(function()
		Player.setVolume((Player.data.settings.volume or 0.75) + 0.06)
	end)
	eVolWrap.MouseWheelBackward:Connect(function()
		Player.setVolume((Player.data.settings.volume or 0.75) - 0.06)
	end)

	local eTimer = Components.label(expanded, "0:00 / 0:00", 11, "Regular", Theme.Colors.TextSecondary)
	eTimer.AnchorPoint = Vector2.new(1, 0)
	eTimer.Position = UDim2.new(1, 0, 0, 46)
	eTimer.Size = UDim2.fromOffset(74, 16)
	eTimer.TextXAlignment = Enum.TextXAlignment.Right
	eTimer.ZIndex = 93

	-- Seekbar
	local eSeekHit = Instance.new("TextButton")
	eSeekHit.Position = UDim2.fromOffset(0, 70)
	eSeekHit.Size = UDim2.new(1, 0, 0, 14)
	eSeekHit.BackgroundTransparency = 1
	eSeekHit.Text = ""
	eSeekHit.ZIndex = 94
	eSeekHit.Parent = expanded

	local eSeekTrack = Instance.new("Frame")
	eSeekTrack.AnchorPoint = Vector2.new(0, 0.5)
	eSeekTrack.Position = UDim2.fromScale(0, 0.5)
	eSeekTrack.Size = UDim2.new(1, 0, 0, 3)
	eSeekTrack.BackgroundColor3 = Color3.new(1, 1, 1)
	eSeekTrack.BackgroundTransparency = 0.82
	eSeekTrack.BorderSizePixel = 0
	eSeekTrack.ZIndex = 94
	eSeekTrack.Parent = eSeekHit
	Components.corner(eSeekTrack, Theme.Radii.Pill)

	local eSeekFill = Instance.new("Frame")
	eSeekFill.Size = UDim2.new(0, 0, 1, 0)
	eSeekFill.BackgroundColor3 = Theme.Colors.ProgressRed
	eSeekFill.BorderSizePixel = 0
	eSeekFill.ZIndex = 95
	eSeekFill.Parent = eSeekTrack
	Components.corner(eSeekFill, Theme.Radii.Pill)

	-- Next Sound Mini-Card (with Thumbnail + Title + Artist on separate line)
	local nextCard = Instance.new("TextButton")
	nextCard.AnchorPoint = Vector2.new(0, 1)
	nextCard.Position = UDim2.fromScale(0, 1)
	nextCard.Size = UDim2.new(1, 0, 0, 44)
	nextCard.BackgroundColor3 = Theme.Colors.BgPrimary
	nextCard.BackgroundTransparency = 0.35
	nextCard.Text = ""
	nextCard.AutoButtonColor = false
	nextCard.ZIndex = 93
	nextCard.Parent = expanded
	Components.corner(nextCard, Theme.Radii.Card)
	Components.stroke(nextCard, Theme.Colors.Divider, 0.88, 1)
	Components.padding(nextCard, 6, 8, 6, 8)

	local nextThumb = Instance.new("ImageLabel")
	nextThumb.Size = UDim2.fromOffset(32, 32)
	nextThumb.BackgroundColor3 = Theme.Colors.BgCard
	nextThumb.ScaleType = Enum.ScaleType.Crop
	nextThumb.ZIndex = 94
	nextThumb.Parent = nextCard
	Components.corner(nextThumb, Theme.Radii.MiniThumb)

	local nextBadge = Components.label(nextCard, "NEXT", 9, "Bold", Theme.Colors.AccentRed)
	nextBadge.Position = UDim2.fromOffset(40, 1)
	nextBadge.Size = UDim2.fromOffset(32, 14)
	nextBadge.ZIndex = 94

	local nextTitle = Components.label(nextCard, "Auto-play related", 12, "SemiBold", Theme.Colors.TextPrimary)
	nextTitle.Position = UDim2.fromOffset(74, 0)
	nextTitle.Size = UDim2.new(1, -78, 0, 16)
	nextTitle.ZIndex = 94

	local nextArtist = Components.label(nextCard, "Queue updates automatically", 11, "Regular", Theme.Colors.TextSecondary)
	nextArtist.Position = UDim2.fromOffset(40, 17)
	nextArtist.Size = UDim2.new(1, -44, 0, 14)
	nextArtist.ZIndex = 94

	nextCard.MouseButton1Click:Connect(function()
		local nextTrack = Player.queue and Player.queue[(Player.queueIndex or 0) + 1]
		if nextTrack then
			Player.next()
		end
	end)

	local isHovering = false
	local isExpanded = false
	local isMainMinimized = false
	local hoverBlockedUntilLeave = false
	local leaveToken = 0
	local scrubbing = false

	local function getEdge()
		return (Player.data.settings and Player.data.settings.notchPosition) or "Top"
	end

	local function applyEdgePosition()
		local edge = getEdge()
		-- Keep the compact pill below Roblox's top inset, matching the game's viewport edge.
		local isTop = edge == "Top"
		shoulderL.Visible = isTop
		shoulderR.Visible = isTop
		if edge == "Bottom" then
			root.AnchorPoint = Vector2.new(0.5, 1)
			root.Position = UDim2.new(0.5, 0, 1, 0)
			pill.AnchorPoint = Vector2.new(0.5, 1)
			pill.Position = UDim2.new(0.5, 0, 1, TOP_BLEED)
			body.Position = UDim2.fromOffset(0, 0)
			body.Size = UDim2.new(1, 0, 1, -TOP_BLEED)
		elseif edge == "Left" then
			root.AnchorPoint = Vector2.new(0, 0.5)
			root.Position = UDim2.new(0, 0, 0.5, 0)
			pill.AnchorPoint = Vector2.new(0, 0.5)
			pill.Position = UDim2.new(0, -SIDE_BLEED, 0.5, 0)
			body.Position = UDim2.fromOffset(SIDE_BLEED, 0)
			body.Size = UDim2.new(1, -SIDE_BLEED, 1, 0)
		elseif edge == "Right" then
			root.AnchorPoint = Vector2.new(1, 0.5)
			root.Position = UDim2.new(1, 0, 0.5, 0)
			pill.AnchorPoint = Vector2.new(1, 0.5)
			pill.Position = UDim2.new(1, SIDE_BLEED, 0.5, 0)
			body.Position = UDim2.fromOffset(0, 0)
			body.Size = UDim2.new(1, -SIDE_BLEED, 1, 0)
		else
			root.AnchorPoint = Vector2.new(0.5, 0)
			root.Position = UDim2.new(0.5, 0, 0, TOP_NOTCH_Y)
			pill.AnchorPoint = Vector2.new(0.5, 0)
			pill.Position = UDim2.new(0.5, 0, 0, -TOP_BLEED)
			body.Position = UDim2.fromOffset(0, TOP_BLEED)
			body.Size = UDim2.new(1, 0, 1, -TOP_BLEED)
		end
	end

	local function applyNotchState(wantExpanded, animate)
		if not isMainMinimized then
			root.Visible = false
			return
		end
		local mode = Theme.Settings.notchMode or "HoverExpand"
		if mode == "Hidden" then
			root.Visible = false
			return
		end
		root.Visible = true

		if mode == "AlwaysCompact" then
			wantExpanded = false
		elseif mode == "AlwaysExpanded" then
			wantExpanded = true
		end

		isExpanded = wantExpanded
		local edge = getEdge()
		local isSide = (edge == "Left" or edge == "Right")

		local targetRootSize, targetPillSize, targetCorner
		if isSide then
			local w = wantExpanded and SIDE_EXPANDED_W or SIDE_COMPACT_W
			local h = wantExpanded and SIDE_EXPANDED_H or SIDE_COMPACT_H
			targetRootSize = UDim2.fromOffset(w, h)
			targetPillSize = UDim2.fromOffset(w + SIDE_BLEED, h)
			targetCorner = wantExpanded and 20 or 18
			compactH.Visible = false
			compactV.Visible = not wantExpanded
			expanded.Visible = wantExpanded
		else
			local compactW = Player.currentTrack and COMPACT_PLAY_W or COMPACT_IDLE_W
			local w = wantExpanded and EXPANDED_W or compactW
			local h = wantExpanded and EXPANDED_H or COMPACT_H
			targetRootSize = UDim2.fromOffset(w + SHOULDER_SIZE * 2, h)
			targetPillSize = UDim2.fromOffset(w, h + TOP_BLEED)
			targetCorner = wantExpanded and 22 or 18
			compactV.Visible = false
			compactH.Visible = not wantExpanded
			expanded.Visible = wantExpanded

			local leftPos = UDim2.new(0.5, -(w / 2) + 2, 0, 0)
			local rightPos = UDim2.new(0.5, (w / 2) - 2, 0, 0)
			if animate == false then
				shoulderL.Position = leftPos
				shoulderR.Position = rightPos
			else
				local twInfo = wantExpanded and Theme.Tweens.Plasticine or Theme.Tweens.PlasticineIn
				Components.tween(shoulderL, twInfo, { Position = leftPos })
				Components.tween(shoulderR, twInfo, { Position = rightPos })
			end
		end

		if animate == false then
			root.Size = targetRootSize
			pill.Size = targetPillSize
			corner.CornerRadius = UDim.new(0, targetCorner)
		else
			local twInfo = wantExpanded and Theme.Tweens.Plasticine or Theme.Tweens.PlasticineIn
			Components.tween(root, twInfo, { Size = targetRootSize })
			Components.tween(pill, twInfo, { Size = targetPillSize })
			Components.tween(corner, twInfo, { CornerRadius = UDim.new(0, targetCorner) })
		end
	end

	applyEdgePosition()

	eSeekHit.InputBegan:Connect(function(inp)
		if inp.UserInputType == Enum.UserInputType.MouseButton1 then
			scrubbing = true
			local ratio = math.clamp((inp.Position.X - eSeekTrack.AbsolutePosition.X) / math.max(1, eSeekTrack.AbsoluteSize.X), 0, 1)
			eSeekFill.Size = UDim2.new(ratio, 0, 1, 0)
		end
	end)
	UserInputService.InputChanged:Connect(function(inp)
		if scrubbing and inp.UserInputType == Enum.UserInputType.MouseMovement then
			local ratio = math.clamp((inp.Position.X - eSeekTrack.AbsolutePosition.X) / math.max(1, eSeekTrack.AbsoluteSize.X), 0, 1)
			eSeekFill.Size = UDim2.new(ratio, 0, 1, 0)
		end
	end)
	UserInputService.InputEnded:Connect(function(inp)
		if scrubbing and inp.UserInputType == Enum.UserInputType.MouseButton1 then
			scrubbing = false
			local ratio = math.clamp((inp.Position.X - eSeekTrack.AbsolutePosition.X) / math.max(1, eSeekTrack.AbsoluteSize.X), 0, 1)
			Player.seek(ratio * (Player.duration or 0))
		end
	end)

	local function isMouseInsideNotch()
		local m = UserInputService:GetMouseLocation() - GuiService:GetGuiInset()
		local p = root.AbsolutePosition
		local s = root.AbsoluteSize
		return m.X >= p.X - 6 and m.X <= p.X + s.X + 6 and m.Y >= p.Y - 6 and m.Y <= p.Y + s.Y + 6
	end

	local function onHoverEnter()
		if hoverBlockedUntilLeave then
			if not isMouseInsideNotch() then
				hoverBlockedUntilLeave = false
			else
				return
			end
		end
		if (Theme.Settings.notchMode or "HoverExpand") ~= "HoverExpand" then
			return
		end
		isHovering = true
		leaveToken += 1
		if not isExpanded then
			applyNotchState(true, true)
		end
	end

	local function onHoverLeave()
		hoverBlockedUntilLeave = false
		if (Theme.Settings.notchMode or "HoverExpand") ~= "HoverExpand" then
			return
		end
		leaveToken += 1
		local token = leaveToken
		task.delay(0.24, function()
			if leaveToken ~= token or scrubbing or draggingVol then
				return
			end
			if isMouseInsideNotch() then
				isHovering = true
				return
			end
			isHovering = false
			applyNotchState(false, true)
		end)
	end

	for _, hitNode in ipairs({ root, pill, compactH, compactV, expanded }) do
		hitNode.MouseEnter:Connect(onHoverEnter)
		hitNode.MouseLeave:Connect(onHoverLeave)
	end
	UserInputService.InputChanged:Connect(function(inp)
		if isMainMinimized and inp.UserInputType == Enum.UserInputType.MouseMovement then
			if (Theme.Settings.notchMode or "HoverExpand") == "HoverExpand" and not isExpanded and isMouseInsideNotch() then
				hoverBlockedUntilLeave = false
				onHoverEnter()
			end
		end
	end)

	compactH.MouseButton1Click:Connect(function()
		if callbacks and callbacks.onExpandMain then
			callbacks.onExpandMain()
		end
	end)
	compactV.MouseButton1Click:Connect(function()
		if callbacks and callbacks.onExpandMain then
			callbacks.onExpandMain()
		end
	end)

	local function refreshNextAndVol()
		local nextTrack = Player.queue and Player.queue[(Player.queueIndex or 0) + 1]
		if nextTrack then
			nextTitle.Text = nextTrack.title or "Unknown"
			nextArtist.Text = nextTrack.artist or "YouTube Music"
			Player.loadThumb(nextTrack.id, nextTrack.thumbnail, nextThumb)
		else
			nextTitle.Text = "Auto-play related"
			nextArtist.Text = "Queue updates automatically"
		end

		local muted = Player.data.settings.muted
		local vol = muted and 0 or (Player.data.settings.volume or 0.75)
		eVolFill.Size = UDim2.new(vol, 0, 1, 0)
		eVolPct.Text = string.format("%d%%", math.floor(vol * 100 + 0.5))
		Icons.apply(eVolIcon, muted and "volume_mute" or "volume_high", Theme.Colors.TextPrimary)
	end

	Player.on("track", function(track)
		if track then
			cTitle.Text = track.title or "YTMusic"
			eTitle.Text = track.title or "Unknown"
			eArtist.Text = track.artist or ""
			eArtNote.Visible = false
			Player.loadThumb(track.id, track.thumbnail, eArt)
			Player.loadThumb(track.id, track.thumbnail, cArt)
			Player.loadThumb(track.id, track.thumbnail, vArt)
		end
		refreshNextAndVol()
		if isMainMinimized and not isExpanded then
			applyNotchState(false, true)
		end
	end)

	Player.on("queue", refreshNextAndVol)

	Player.on("state", function()
		Icons.apply(ePlayIcon, Player.isPlaying and "pause" or "play", Theme.Colors.TextPrimary)
		cEq.Visible = Player.isPlaying and (Theme.Settings.equalizerEnabled ~= false)
		vEq.Visible = cEq.Visible
		if Player.currentTrack then
			local liked = Player.isLiked(Player.currentTrack.id)
			Icons.apply(eLikeIcon, liked and "thumb_up_filled" or "thumb_up", liked and Theme.Colors.AccentRed or Theme.Colors.TextMuted)
		end
		refreshNextAndVol()
	end)

	Player.on("time", function(pos, dur)
		eTimer.Text = string.format("%s / %s", Player.formatTime(pos), Player.formatTime(dur))
		if not scrubbing then
			local ratio = (dur and dur > 0) and math.clamp(pos / dur, 0, 1) or 0
			eSeekFill.Size = UDim2.new(ratio, 0, 1, 0)
		end
	end)

	return {
		frame = root,
		setMainMinimized = function(min)
			isMainMinimized = min == true
			hoverBlockedUntilLeave = isMainMinimized
			isHovering = false
			applyEdgePosition()
			applyNotchState(false, false)
		end,
		applyEdgePosition = function()
			applyEdgePosition()
			applyNotchState(isExpanded, false)
		end,
		applyTheme = function()
			stroke.Color = Theme.Colors.Divider
			stroke.Transparency = math.clamp(tonumber(Theme.Settings.strokeTransparency) or 0.84, 0.5, 1)
			eSeekFill.BackgroundColor3 = Theme.Colors.ProgressRed
			eVolFill.BackgroundColor3 = Theme.Colors.AccentRed
			cTitle.TextColor3 = Theme.Colors.TextPrimary
			eTitle.TextColor3 = Theme.Colors.TextPrimary
			eArtist.TextColor3 = Theme.Colors.TextSecondary
			applyNotchState(isExpanded, false)
		end,
	}
end

return Notch

end

__YTM_MODULES["ui/views/now_playing"] = function()
local Http = require("core/http")
local Config = require("core/config")
local Player = require("core/player")
local Theme = require("ui/theme")
local Icons = require("ui/icons")
local Components = require("ui/components")
local Scheduler = require("core/scheduler")

local NowPlayingView = {}

function NowPlayingView.create(parent, callbacks)
	local onMore = callbacks and callbacks.onMore
	local onAddToPlaylist = callbacks and callbacks.onAddToPlaylist

	local panel = Instance.new("Frame")
	panel.Name = "NowPlayingOverlay"
	panel.Position = UDim2.new(0, 0, 1, 0)
	panel.Size = UDim2.new(1, 0, 1, -Theme.Layout.PlayerBarHeight)
	panel.BackgroundColor3 = Theme.Colors.BgPrimary
	panel.BorderSizePixel = 0
	panel.Visible = false
	panel.ClipsDescendants = true
	panel.ZIndex = 40
	panel.Parent = parent
	local panelCorner = Components.corner(panel, Theme.Radii.Window)

	local bottomSkirt = Instance.new("Frame")
	bottomSkirt.AnchorPoint = Vector2.new(0, 1)
	bottomSkirt.Position = UDim2.fromScale(0, 1)
	bottomSkirt.Size = UDim2.new(1, 0, 0, 22)
	bottomSkirt.BackgroundColor3 = Theme.Colors.BgPrimary
	bottomSkirt.BorderSizePixel = 0
	bottomSkirt.ZIndex = 40
	bottomSkirt.Parent = panel

	local ambientBg = Instance.new("Frame")
	ambientBg.Size = UDim2.fromScale(1, 1)
	ambientBg.BackgroundColor3 = Theme.Colors.BgPrimary
	ambientBg.BackgroundTransparency = 0
	ambientBg.BorderSizePixel = 0
	ambientBg.ZIndex = 41
	ambientBg.Parent = panel
	ambientBg.ClipsDescendants = true
	local ambientCorner = Components.corner(ambientBg, Theme.Radii.Window)

	local currentAccent = Color3.fromRGB(48, 22, 28)
	local ambientGrad = Instance.new("UIGradient")
	ambientGrad.Rotation = 115
	ambientGrad.Parent = ambientBg

	local function refreshAmbientGradient()
		local enabled = Theme.Settings.adaptiveGradient ~= false
		local intensity = math.clamp(tonumber(Theme.Settings.adaptiveIntensity) or 0.55, 0, 1)
		local topColor = enabled
			and Theme.Colors.BgPrimary:Lerp(currentAccent, intensity * 0.72)
			or Theme.Colors.BgPrimary
		ambientGrad.Color = ColorSequence.new({
			ColorSequenceKeypoint.new(0, topColor),
			ColorSequenceKeypoint.new(0.58, Theme.Colors.BgPrimary:Lerp(topColor, 0.25)),
			ColorSequenceKeypoint.new(1, Theme.Colors.BgPrimary),
		})
	end
	refreshAmbientGradient()

	local topRow = Instance.new("Frame")
	topRow.Size = UDim2.new(1, 0, 0, 52)
	topRow.BackgroundTransparency = 1
	topRow.ZIndex = 45
	topRow.Parent = panel
	Components.padding(topRow, 10, 20, 0, 20)

	local collapseBtn = Components.iconButton(topRow, "collapse", 36, 22, function()
		if callbacks and callbacks.onClose then
			callbacks.onClose()
		end
	end)
	collapseBtn.ZIndex = 46

	local windowActions = Instance.new("Frame")
	windowActions.AnchorPoint = Vector2.new(1, 0)
	windowActions.Position = UDim2.new(1, -20, 0, 9)
	windowActions.Size = UDim2.fromOffset(72, 34)
	windowActions.BackgroundTransparency = 1
	windowActions.ZIndex = 46
	windowActions.Parent = topRow
	Components.listLayout(windowActions, Enum.FillDirection.Horizontal, 4, Enum.HorizontalAlignment.Right, Enum.VerticalAlignment.Center)
	local minimizeBtn = Components.iconButton(windowActions, "minimize", 34, 18, function()
		if callbacks and callbacks.onMinimize then callbacks.onMinimize() end
	end, Theme.Colors.TextPrimary)
	minimizeBtn.ZIndex = 47
	local closeGuiBtn = Components.iconButton(windowActions, "close", 34, 18, function()
		if callbacks and callbacks.onCloseGui then callbacks.onCloseGui() end
	end, Theme.Colors.TextPrimary)
	closeGuiBtn.ZIndex = 47

	local split = Instance.new("Frame")
	split.Position = UDim2.fromOffset(0, 52)
	split.Size = UDim2.new(1, 0, 1, -52)
	split.BackgroundTransparency = 1
	split.ZIndex = 43
	split.Parent = panel
	Components.padding(split, 8, 28, 20, 28)

	-- Left Column: Song | Video + Large Cover + Title + Actions
	local left = Instance.new("Frame")
	left.Size = UDim2.new(0.5, -14, 1, 0)
	left.BackgroundTransparency = 1
	left.ZIndex = 44
	left.Parent = split

	local modePill = Instance.new("Frame")
	modePill.AnchorPoint = Vector2.new(0.5, 0)
	modePill.Position = UDim2.new(0.5, 0, 0, 0)
	modePill.Size = UDim2.fromOffset(172, 34)
	modePill.BackgroundColor3 = Color3.new(1, 1, 1)
	modePill.BackgroundTransparency = 0.91
	modePill.ZIndex = 45
	modePill.Parent = left
	Components.corner(modePill, Theme.Radii.Pill)

	local songModeBtn = Instance.new("TextButton")
	songModeBtn.Position = UDim2.fromOffset(3, 3)
	songModeBtn.Size = UDim2.new(0.5, -4, 1, -6)
	songModeBtn.BackgroundColor3 = Theme.Colors.SurfaceActive
	songModeBtn.Text = "Song"
	songModeBtn.TextSize = 13
	songModeBtn.TextColor3 = Theme.Colors.TextPrimary
	songModeBtn.AutoButtonColor = false
	songModeBtn.ZIndex = 46
	Theme.applyFont(songModeBtn, "Medium")
	songModeBtn.Parent = modePill
	Components.corner(songModeBtn, Theme.Radii.Pill)

	local videoModeBtn = Instance.new("TextButton")
	videoModeBtn.Position = UDim2.new(0.5, 1, 0, 3)
	videoModeBtn.Size = UDim2.new(0.5, -4, 1, -6)
	videoModeBtn.BackgroundColor3 = Theme.Colors.SurfaceActive
	videoModeBtn.BackgroundTransparency = 1
	videoModeBtn.Text = "Visualize"
	videoModeBtn.TextSize = 13
	videoModeBtn.TextColor3 = Theme.Colors.TextSecondary
	videoModeBtn.AutoButtonColor = false
	videoModeBtn.ZIndex = 46
	Theme.applyFont(videoModeBtn, "Medium")
	videoModeBtn.Parent = modePill
	Components.corner(videoModeBtn, Theme.Radii.Pill)

	local artFrame = Instance.new("Frame")
	artFrame.AnchorPoint = Vector2.new(0.5, 0)
	artFrame.Position = UDim2.new(0.5, 0, 0, 48)
	artFrame.Size = UDim2.fromOffset(276, 276)
	artFrame.BackgroundColor3 = Theme.Colors.BgCard
	artFrame.ClipsDescendants = true
	artFrame.ZIndex = 45
	artFrame.Parent = left
	Components.corner(artFrame, Theme.Radii.Card)

	local artPh = Instance.new("ImageLabel")
	artPh.AnchorPoint = Vector2.new(0.5, 0.5)
	artPh.Position = UDim2.fromScale(0.5, 0.5)
	artPh.Size = UDim2.fromOffset(64, 64)
	artPh.BackgroundTransparency = 1
	artPh.ImageTransparency = 0.45
	artPh.ZIndex = 45
	artPh.Parent = artFrame
	Icons.apply(artPh, "music_note", Theme.Colors.TextMuted)

	local artImg = Instance.new("ImageLabel")
	artImg.Size = UDim2.fromScale(1, 1)
	artImg.BackgroundTransparency = 1
	artImg.ScaleType = Enum.ScaleType.Crop
	artImg.ZIndex = 46
	artImg.Parent = artFrame

	-- Smoothed, accent-colored radial visualizer driven by PlaybackLoudness.
	local vizBox = Instance.new("Frame")
	vizBox.Name = "VisualizerOverlay"
	vizBox.Size = UDim2.fromScale(1, 1)
	vizBox.BackgroundColor3 = Theme.Colors.BgPrimary
	vizBox.BackgroundTransparency = 0.06
	vizBox.Visible = false
	vizBox.ZIndex = 47
	vizBox.Parent = artFrame

	local vizBgGrad = Instance.new("UIGradient")
	vizBgGrad.Rotation = 135
	vizBgGrad.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, currentAccent:Lerp(Theme.Colors.BgPrimary, 0.45)),
		ColorSequenceKeypoint.new(1, Theme.Colors.BgPrimary),
	})
	vizBgGrad.Parent = vizBox

	local vizBars = {}
	local vizHeights = {}
	local barCount = 56
	local radius = 72
	for i = 1, barCount do
		local angle = ((i - 1) / barCount) * math.pi * 2
		local deg = math.deg(angle) + 90
		local b = Instance.new("Frame")
		b.AnchorPoint = Vector2.new(0.5, 1)
		b.Position = UDim2.new(0.5, math.cos(angle) * radius, 0.5, math.sin(angle) * radius)
		b.Size = UDim2.fromOffset(4, 10)
		b.Rotation = deg
		b.BackgroundColor3 = Theme.Colors.AccentRed
		b.BorderSizePixel = 0
		b.ZIndex = 50
		b.Parent = vizBox
		Components.corner(b, Theme.Radii.Pill)
		vizBars[i] = { frame = b, angle = angle }
		vizHeights[i] = 10
	end

	local vizCenterArt = Instance.new("ImageLabel")
	vizCenterArt.AnchorPoint = Vector2.new(0.5, 0.5)
	vizCenterArt.Position = UDim2.fromScale(0.5, 0.5)
	vizCenterArt.Size = UDim2.fromOffset(112, 112)
	vizCenterArt.BackgroundColor3 = Theme.Colors.BgCard
	vizCenterArt.ScaleType = Enum.ScaleType.Crop
	vizCenterArt.ZIndex = 52
	vizCenterArt.Parent = vizBox
	Components.corner(vizCenterArt, Theme.Radii.Pill)
	Components.stroke(vizCenterArt, Color3.new(1, 1, 1), 0.7, 2)

	local vizPhase = 0
	local smoothLoud = 0.1
	local vizOff
	local function startVisualizerScheduler()
		if vizOff then return end
		vizOff = Scheduler.add("now-playing-visualizer", function(dt)
			if not panel.Visible or Player.mode ~= "visualize" then vizOff = nil; return false end
		vizPhase = vizPhase + dt * 4.5
		local rawLoud = (Player.sound and Player.isPlaying)
			and math.clamp(Player.sound.PlaybackLoudness / 260, 0, 1.4) or 0
		local previousLoud = smoothLoud
		local response = rawLoud > smoothLoud and 18 or 7
		smoothLoud += (rawLoud - smoothLoud) * math.clamp(dt * response, 0.06, 0.6)
		local beatPulse = math.clamp((rawLoud - previousLoud) * 2.4, 0, 0.7)

		local artSz = math.floor(110 + smoothLoud * 12)
		vizCenterArt.Size = UDim2.fromOffset(artSz, artSz)
		vizCenterArt.Image = artImg.Image

		local curRadius = (artSz / 2) + 6
		for i = 1, barCount do
			local item = vizBars[i]
			local band = 0.42 + 0.3 * math.abs(math.sin(i * 0.19 + vizPhase * 0.62))
				+ 0.28 * math.abs(math.cos(i * 0.071 - vizPhase * 0.37))
			local wave = math.clamp((smoothLoud * band) + beatPulse, 0, 1.2)
			local targetH = math.clamp(7 + wave * 45, 7, 61)
			local responseRate = targetH > vizHeights[i] and 19 or 8
			vizHeights[i] += (targetH - vizHeights[i]) * math.clamp(dt * responseRate, 0.06, 0.62)
			local h = math.floor(vizHeights[i])
			item.frame.Position = UDim2.new(0.5, math.cos(item.angle) * curRadius, 0.5, math.sin(item.angle) * curRadius)
			item.frame.Size = UDim2.fromOffset(4, h)
			item.frame.BackgroundColor3 = Theme.Colors.AccentRed:Lerp(Color3.new(1, 1, 1), (h / 61) * 0.34)
		end
			return true
		end, 1 / 18)
	end
	panel:GetPropertyChangedSignal("Visible"):Connect(function()
		if panel.Visible then startVisualizerScheduler() end
	end)
	Player.on("state", startVisualizerScheduler)

	local npTitle = Components.label(left, "Select a song to play", 18, "Bold", Theme.Colors.TextPrimary)
	npTitle.AnchorPoint = Vector2.new(0.5, 0)
	npTitle.Position = UDim2.new(0.5, 0, 0, 338)
	npTitle.Size = UDim2.new(0.88, 0, 0, 24)
	npTitle.TextXAlignment = Enum.TextXAlignment.Center
	npTitle.ZIndex = 45

	local npArtist = Components.label(left, "YouTube Music", 13, "Regular", Theme.Colors.TextSecondary)
	npArtist.AnchorPoint = Vector2.new(0.5, 0)
	npArtist.Position = UDim2.new(0.5, 0, 0, 364)
	npArtist.Size = UDim2.new(0.88, 0, 0, 18)
	npArtist.TextXAlignment = Enum.TextXAlignment.Center
	npArtist.ZIndex = 45

	local quickRow = Instance.new("Frame")
	quickRow.AnchorPoint = Vector2.new(0.5, 0)
	quickRow.Position = UDim2.new(0.5, 0, 0, 390)
	quickRow.Size = UDim2.fromOffset(220, 38)
	quickRow.BackgroundTransparency = 1
	quickRow.ZIndex = 45
	quickRow.Parent = left
	Components.listLayout(quickRow, Enum.FillDirection.Horizontal, 8, Enum.HorizontalAlignment.Center, Enum.VerticalAlignment.Center)

	local npDisBtn, npDisIcon = Components.iconButton(quickRow, "thumb_down", 34, 18, function()
		if Player.currentTrack then
			Player.toggleDislike(Player.currentTrack)
		end
	end)
	npDisBtn.ZIndex = 46
	local npLikeBtn, npLikeIcon = Components.iconButton(quickRow, "thumb_up", 34, 18, function()
		if Player.currentTrack then
			Player.toggleLike(Player.currentTrack)
		end
	end)
	npLikeBtn.ZIndex = 46
	local npSaveBtn = Components.iconButton(quickRow, "playlist_add", 34, 18, function()
		if Player.currentTrack and onAddToPlaylist then
			onAddToPlaylist(Player.currentTrack)
		end
	end)
	npSaveBtn.ZIndex = 46
	local npDlBtn, npDlIcon = Components.iconButton(quickRow, "download", 34, 18, function()
		if Player.currentTrack then
			Player.downloadTrack(Player.currentTrack)
		end
	end)
	npDlBtn.ZIndex = 46
	local npMoreBtn = Components.iconButton(quickRow, "more_vert", 34, 18, function()
		if Player.currentTrack and onMore then
			onMore(Player.currentTrack, npMoreBtn)
		end
	end)
	npMoreBtn.ZIndex = 46

	-- Right Column: UP NEXT | LYRICS | RELATED
	local right = Instance.new("Frame")
	right.AnchorPoint = Vector2.new(1, 0)
	right.Position = UDim2.fromScale(1, 0)
	right.Size = UDim2.new(0.5, -14, 1, 0)
	right.BackgroundTransparency = 1
	right.ZIndex = 44
	right.Parent = split

	local tabRow = Instance.new("Frame")
	tabRow.Size = UDim2.new(1, 0, 0, 40)
	tabRow.BackgroundTransparency = 1
	tabRow.ZIndex = 45
	tabRow.Parent = right
	Components.listLayout(tabRow, Enum.FillDirection.Horizontal, 0, Enum.HorizontalAlignment.Left, Enum.VerticalAlignment.Center)

	local tabLine = Instance.new("Frame")
	tabLine.Position = UDim2.fromOffset(0, 39)
	tabLine.Size = UDim2.new(1, 0, 0, 1)
	tabLine.BackgroundColor3 = Theme.Colors.Divider
	tabLine.BackgroundTransparency = 0.88
	tabLine.BorderSizePixel = 0
	tabLine.ZIndex = 44
	tabLine.Parent = right

	local rightBody = Instance.new("ScrollingFrame")
	rightBody.Position = UDim2.fromOffset(0, 48)
	rightBody.Size = UDim2.new(1, 0, 1, -52)
	rightBody.BackgroundTransparency = 1
	rightBody.BorderSizePixel = 0
	rightBody.ScrollBarThickness = 4
	rightBody.ScrollBarImageColor3 = Theme.Colors.TextMuted
	rightBody.ScrollBarImageTransparency = 0.75
	rightBody.CanvasSize = UDim2.new(0, 0, 0, 0)
	rightBody.AutomaticCanvasSize = Enum.AutomaticSize.Y
	rightBody.ZIndex = 45
	rightBody.Parent = right
	Components.padding(rightBody, 8, 8, 24, 0)
	Components.listLayout(rightBody, Enum.FillDirection.Vertical, 4)

	local activeTab = "upnext"
	local tabBtns = {}
	local cache = { id = nil, upNext = {}, related = {}, lyrics = nil, translated = {} }
	local translateLang = nil -- nil | "ru" | "en" | "es"
	local syncedLineLabels = {}
	local lastActiveLineIdx = 0
	local manualScrollUntil = 0

	rightBody:GetPropertyChangedSignal("CanvasPosition"):Connect(function()
		if activeTab == "lyrics" then
			manualScrollUntil = os.clock() + 3.0
		end
	end)

	local function translateText(text, targetLang)
		local chunks = {}
		local cur = {}
		local curLen = 0
		for line in (text .. "\n"):gmatch("([^\r\n]*)\r?\n") do
			if curLen + #line + 1 > 900 and #cur > 0 then
				table.insert(chunks, table.concat(cur, "\n"))
				cur = { line }
				curLen = #line
			else
				table.insert(cur, line)
				curLen += #line + 1
			end
		end
		if #cur > 0 then
			table.insert(chunks, table.concat(cur, "\n"))
		end

		local out = {}
		for _, chunk in ipairs(chunks) do
			local translated = nil
			-- 1. clients5.google.com (direct, fast, preserves newlines cleanly)
			local c5Url = string.format(
				"https://clients5.google.com/translate_a/t?client=dict-chrome-ex&sl=auto&tl=%s&q=%s",
				Http.urlEncode(targetLang),
				Http.urlEncode(chunk)
			)
			local okC5, d5 = pcall(function() return Http.getJson(c5Url) end)
			if okC5 and type(d5) == "table" then
				if type(d5[1]) == "string" then
					translated = d5[1]
				elseif type(d5[1]) == "table" and type(d5[1][1]) == "string" then
					translated = d5[1][1]
				end
			end

			-- 2. translate.googleapis.com fallback
			if not translated or translated == "" then
				local gUrl = string.format(
					"https://translate.googleapis.com/translate_a/single?client=gtx&sl=auto&tl=%s&dt=t&q=%s",
					Http.urlEncode(targetLang),
					Http.urlEncode(chunk)
				)
				local okG, dG = pcall(function() return Http.getJson(gUrl) end)
				if okG and type(dG) == "table" and type(dG[1]) == "table" then
					local parts = {}
					for _, seg in ipairs(dG[1]) do
						if type(seg) == "table" and seg[1] then
							table.insert(parts, tostring(seg[1]))
						end
					end
					if #parts > 0 then translated = table.concat(parts) end
				end
			end

			-- 3. MyMemory fallback
			if not translated or translated == "" then
				local mUrl = string.format(
					"https://api.mymemory.translated.net/get?q=%s&langpair=en%%7C%s",
					Http.urlEncode(chunk:sub(1, 450)),
					Http.urlEncode(targetLang)
				)
				local okM, mData = pcall(function() return Http.getJson(mUrl) end)
				if okM and type(mData) == "table" and mData.responseData and mData.responseData.translatedText then
					translated = tostring(mData.responseData.translatedText)
				end
			end

			if not translated or translated == "" then
				-- 4. Worker edge fallback
				local okW, wRes = pcall(function()
					return Http.postJson(Config.WORKER_URL .. "/translate", { text = chunk, tl = targetLang })
				end)
				if okW and type(wRes) == "table" and wRes.ok and type(wRes.translated) == "string" then
					translated = wRes.translated
				end
			end

			if not translated or translated == "" then
				return nil
			end
			table.insert(out, translated)
		end
		return table.concat(out, "\n")
	end

	local rightRenderRev = 0
	local lastRenderKey = ""
	local dataRev = 0

	local function getRenderKey()
		return string.format("%s|%s|%d|%s|%d", tostring(cache.id), tostring(activeTab), #(Player.queue or {}), tostring(translateLang), dataRev)
	end

	local function renderRightBatched(listItems, buildFn)
		local myRev = rightRenderRev
		local total = #listItems
		local firstBatch = math.min(total, 5)
		for i = 1, firstBatch do
			buildFn(i, listItems[i])
		end
		if total <= firstBatch then return end
		task.spawn(function()
			local i = firstBatch + 1
			while i <= total do
				task.wait()
				if rightRenderRev ~= myRev or not rightBody.Parent then return end
				local stopAt = math.min(total, i + 2)
				for j = i, stopAt do
					buildFn(j, listItems[j])
				end
				i = stopAt + 1
			end
		end)
	end

	local function renderRight(force)
		local key = getRenderKey()
		if not force and lastRenderKey == key then
			return
		end
		lastRenderKey = key
		rightRenderRev += 1
		syncedLineLabels = {}
		lastActiveLineIdx = 0
		for _, c in ipairs(rightBody:GetChildren()) do
			if not c:IsA("UIListLayout") and not c:IsA("UIPadding") then
				c:Destroy()
			end
		end

		if activeTab == "lyrics" then
			local lyr = cache.lyrics
			if not lyr then
				local l = Components.label(rightBody, "Fetching lyrics...", 14, "Regular", Theme.Colors.TextSecondary)
				l.Size = UDim2.new(1, 0, 0, 32)
				l.ZIndex = 46
				return
			end
			if not lyr.available or (not lyr.lyrics and not lyr.synced) then
				local l = Components.label(rightBody, "Lyrics not available for this track.", 14, "Regular", Theme.Colors.TextSecondary)
				l.Size = UDim2.new(1, 0, 0, 32)
				l.ZIndex = 46
				return
			end

			local topTools = Instance.new("ScrollingFrame")
			topTools.Size = UDim2.new(1, 0, 0, 38)
			topTools.BackgroundTransparency = 1
			topTools.BorderSizePixel = 0
			topTools.ScrollBarThickness = 0
			topTools.ScrollingDirection = Enum.ScrollingDirection.X
			topTools.CanvasSize = UDim2.new(0, 0, 0, 0)
			topTools.AutomaticCanvasSize = Enum.AutomaticSize.X
			topTools.ZIndex = 46
			topTools.Parent = rightBody
			Components.listLayout(topTools, Enum.FillDirection.Horizontal, 6, Enum.HorizontalAlignment.Left, Enum.VerticalAlignment.Center)
			Components.enableHorizontalWheel(topTools)

			local copyBtn = Components.pillChip(topTools, "Copy", false, function()
				local txt = lyr.lyrics or ""
				if type(setclipboard) == "function" then
					pcall(setclipboard, txt)
					Player.toast("Lyrics copied")
				else
					Player.toast("Clipboard unavailable")
				end
			end)
			copyBtn.Size = UDim2.fromOffset(0, 28)
			copyBtn.ZIndex = 47

			local function triggerTranslate(langCode)
				translateLang = (langCode and langCode ~= "") and string.lower(langCode) or nil
				if translateLang and not cache.translated[translateLang] then
					Player.toast("Translating to " .. string.upper(translateLang) .. "...")
					task.spawn(function()
						local srcLines = {}
						if lyr.synced and #lyr.synced > 0 then
							for _, sl in ipairs(lyr.synced) do
								table.insert(srcLines, sl.text)
							end
						else
							for line in (lyr.lyrics or ""):gmatch("[^\r\n]+") do
								table.insert(srcLines, line)
							end
						end
						local res = translateText(table.concat(srcLines, "\n"), translateLang)
						if res then
							local tLines = {}
							for line in (res .. "\n"):gmatch("([^\n]*)\n") do
								table.insert(tLines, line)
							end
							cache.translated[translateLang] = { full = res, lines = tLines }
							dataRev += 1
							if activeTab == "lyrics" then
								renderRight(true)
							end
						else
							Player.toast("Translation failed (network error)")
							translateLang = nil
							dataRev += 1
							if activeTab == "lyrics" then
								renderRight(true)
							end
						end
					end)
				else
					renderRight()
				end
			end

			local langBtn = Components.pillChip(
				topTools,
				translateLang and ("Language: " .. string.upper(translateLang)) or "Choose Language...",
				translateLang ~= nil,
				function()
					if callbacks and callbacks.onPickLanguage then
						callbacks.onPickLanguage(translateLang, triggerTranslate)
					end
				end
			)
			langBtn.Size = UDim2.fromOffset(0, 28)
			langBtn.ZIndex = 47

			local transObj = translateLang and cache.translated[translateLang] or nil
			if lyr.synced and #lyr.synced > 0 then
				for idx, line in ipairs(lyr.synced) do
					local lineHolder = Instance.new("Frame")
					lineHolder.LayoutOrder = idx + 1
					lineHolder.AutomaticSize = Enum.AutomaticSize.Y
					lineHolder.Size = UDim2.new(1, 0, 0, 26)
					lineHolder.BackgroundTransparency = 1
					lineHolder.ZIndex = 46
					lineHolder.Parent = rightBody
					Components.listLayout(lineHolder, Enum.FillDirection.Vertical, 2)

					local lbl = Instance.new("TextLabel")
					lbl.LayoutOrder = 1
					lbl.AutomaticSize = Enum.AutomaticSize.Y
					lbl.Size = UDim2.new(1, 0, 0, 22)
					lbl.BackgroundTransparency = 1
					Theme.applyFont(lbl, "Medium")
					lbl.TextSize = 16
					lbl.TextWrapped = true
					lbl.TextXAlignment = Enum.TextXAlignment.Left
					lbl.TextColor3 = Theme.Colors.TextSecondary
					lbl.TextTransparency = 0.25
					lbl.Text = line.text
					lbl.ZIndex = 46
					lbl.Parent = lineHolder

					local subLbl = nil
					if transObj and transObj.lines and transObj.lines[idx] and transObj.lines[idx] ~= "" then
						subLbl = Instance.new("TextLabel")
						subLbl.LayoutOrder = 2
						subLbl.AutomaticSize = Enum.AutomaticSize.Y
						subLbl.Size = UDim2.new(1, 0, 0, 16)
						subLbl.BackgroundTransparency = 1
						Theme.bind(subLbl, "Font", function()
							-- Keep Cyrillic/Unicode legible even if UI font lacks non-Latin glyphs
							local f = Theme.FontFamily
							if f == "Michroma" or f == "Gotham" or f == "GothamBold" or f == "GothamMedium" or f == "GothamBlack" or f == "Arcade" or f == "Bangers" or f == "Creepster" then
								return Enum.Font.BuilderSans
							end
							return Theme.resolveFontEnum(f, "Regular")
						end)
						subLbl.TextSize = 13
						subLbl.TextWrapped = true
						subLbl.TextXAlignment = Enum.TextXAlignment.Left
						subLbl.TextColor3 = currentAccent:Lerp(Color3.new(1, 1, 1), 0.55)
						subLbl.TextTransparency = 0.2
						subLbl.Text = transObj.lines[idx]
						subLbl.ZIndex = 46
						subLbl.Parent = lineHolder
					end
					table.insert(syncedLineLabels, { time = line.time, label = lbl, subLabel = subLbl })
				end
				return
			end

			-- Plain lyrics (with bilingual line-by-line translation underneath original!)
			local origLines = {}
			for line in (lyr.lyrics or ""):gmatch("[^\r\n]+") do
				table.insert(origLines, line)
			end
			for idx, orig in ipairs(origLines) do
				local lbl = Instance.new("TextLabel")
				lbl.LayoutOrder = idx * 2
				lbl.AutomaticSize = Enum.AutomaticSize.Y
				lbl.Size = UDim2.new(1, 0, 0, 20)
				lbl.BackgroundTransparency = 1
				Theme.applyFont(lbl, "Medium")
				lbl.TextSize = 15
				lbl.TextWrapped = true
				lbl.TextXAlignment = Enum.TextXAlignment.Left
				lbl.TextColor3 = Theme.Colors.TextPrimary
				lbl.Text = orig
				lbl.ZIndex = 46
				lbl.Parent = rightBody

				if transObj and transObj.lines and transObj.lines[idx] and transObj.lines[idx] ~= "" then
					local sub = Instance.new("TextLabel")
					sub.LayoutOrder = idx * 2 + 1
					sub.AutomaticSize = Enum.AutomaticSize.Y
					sub.Size = UDim2.new(1, 0, 0, 16)
					sub.BackgroundTransparency = 1
					Theme.bind(sub, "Font", function()
						local f = Theme.FontFamily
						if f == "Michroma" or f == "Gotham" or f == "GothamBold" or f == "GothamMedium" or f == "GothamBlack" or f == "Arcade" or f == "Bangers" or f == "Creepster" then
							return Enum.Font.BuilderSans
						end
						return Theme.resolveFontEnum(f, "Regular")
					end)
					sub.TextSize = 13
					sub.TextWrapped = true
					sub.TextXAlignment = Enum.TextXAlignment.Left
					sub.TextColor3 = currentAccent:Lerp(Color3.new(1, 1, 1), 0.55)
					sub.Text = transObj.lines[idx]
					sub.ZIndex = 46
					sub.Parent = rightBody
				end
			end
			return
		end

		if activeTab == "upnext" then
			local queue = Player.queue or {}
			if #queue > 1 then
				local qHead = Instance.new("Frame")
				qHead.Size = UDim2.new(1, 0, 0, 28)
				qHead.BackgroundTransparency = 1
				qHead.ZIndex = 46
				qHead.Parent = rightBody

				local qTitle = Components.label(
					qHead,
					string.format("Playing from queue (%d)", #queue),
					12,
					"Medium",
					Theme.Colors.TextSecondary
				)
				qTitle.Size = UDim2.new(1, -80, 1, 0)
				qTitle.ZIndex = 47

				local clrBtn = Components.pillChip(qHead, "Clear", false, function()
					Player.clearQueue()
				end)
				clrBtn.AnchorPoint = Vector2.new(1, 0.5)
				clrBtn.Position = UDim2.fromScale(1, 0.5)
				clrBtn.Size = UDim2.fromOffset(0, 24)
				clrBtn.ZIndex = 47
			end

			local listToRender = (#queue > 1) and queue or (cache.upNext or {})
			local usingQueue = (#queue > 1)
			if #listToRender == 0 then
				local empty = Components.label(rightBody, "Play a song to see upcoming tracks.", 14, "Regular", Theme.Colors.TextSecondary)
				empty.Size = UDim2.new(1, 0, 0, 30)
				empty.ZIndex = 46
				return
			end

			renderRightBatched(listToRender, function(i, tr)
				local isCur = usingQueue and (i == Player.queueIndex)
					or (Player.currentTrack and Player.currentTrack.id == tr.id)
				local r = Components.trackRow(rightBody, tr, i, isCur, function()
					if usingQueue then
						Player.jumpToQueue(i)
					else
						Player.playTrack(tr, listToRender, i)
					end
				end, onMore, {
					onRemove = (usingQueue and i ~= Player.queueIndex) and function(_, idx)
						Player.removeFromQueue(idx)
					end or nil,
				})
				r.frame.ZIndex = 46
				r.frame.LayoutOrder = i + 1
				Player.loadThumb(tr.id, tr.thumbnail, r.thumb)
			end)
		else
			local list = cache.related or {}
			if #list == 0 then
				local empty = Components.label(rightBody, "Loading related music...", 14, "Regular", Theme.Colors.TextSecondary)
				empty.Size = UDim2.new(1, 0, 0, 30)
				empty.ZIndex = 46
				return
			end
			renderRightBatched(list, function(i, tr)
				local isCur = Player.currentTrack and Player.currentTrack.id == tr.id
				local r = Components.trackRow(rightBody, tr, i, isCur, function()
					Player.playTrack(tr, list, i)
				end, onMore, {
					inlineActions = true,
					onLike = function(t)
						Player.toggleLike(t)
					end,
				})
				r.frame.ZIndex = 46
				r.frame.LayoutOrder = i
				Player.loadThumb(tr.id, tr.thumbnail, r.thumb)
			end)
		end
	end

	local function createTab(id, label)
		local btn = Instance.new("TextButton")
		btn.Size = UDim2.new(1 / 3, 0, 1, 0)
		btn.BackgroundTransparency = 1
		btn.Text = label
		Theme.applyFont(btn, "Medium")
		btn.TextSize = 13
		btn.TextColor3 = Theme.Colors.TextSecondary
		btn.ZIndex = 46
		btn.Parent = tabRow

		local ind = Instance.new("Frame")
		ind.AnchorPoint = Vector2.new(0.5, 1)
		ind.Position = UDim2.fromScale(0.5, 1)
		ind.Size = UDim2.new(0.7, 0, 0, 2)
		ind.BackgroundColor3 = Theme.Colors.TextPrimary
		ind.BorderSizePixel = 0
		ind.Visible = false
		ind.ZIndex = 47
		ind.Parent = btn

		btn.MouseButton1Click:Connect(function()
			activeTab = id
			for k, pair in pairs(tabBtns) do
				local on = k == id
				pair.btn.TextColor3 = on and Theme.Colors.TextPrimary or Theme.Colors.TextSecondary
				pair.ind.Visible = on
			end
			renderRight()
		end)
		tabBtns[id] = { btn = btn, ind = ind }
	end

	createTab("upnext", "UP NEXT")
	createTab("lyrics", "LYRICS")
	createTab("related", "RELATED")
	tabBtns.upnext.btn.TextColor3 = Theme.Colors.TextPrimary
	tabBtns.upnext.ind.Visible = true

	songModeBtn.MouseButton1Click:Connect(function()
		Player.setMode("audio")
	end)
	videoModeBtn.MouseButton1Click:Connect(function()
		Player.setMode("visualize")
	end)

	Player.on("time", function(pos)
		if activeTab ~= "lyrics" or not panel.Visible or #syncedLineLabels == 0 then
			return
		end
		-- Slight +0.30s lead compensates audio output & scroll tween latency so lyrics hit on-beat.
		local syncPos = pos + 0.30
		local activeIdx = 0
		for i = 1, #syncedLineLabels do
			if syncPos >= syncedLineLabels[i].time then
				activeIdx = i
			else
				break
			end
		end
		if activeIdx ~= lastActiveLineIdx then
			local prev = syncedLineLabels[lastActiveLineIdx]
			if prev then
				prev.label.TextColor3 = Theme.Colors.TextMuted
				prev.label.TextTransparency = 0.48
				if prev.subLabel then prev.subLabel.TextTransparency = 0.56 end
			end
			lastActiveLineIdx = activeIdx
			local cur = syncedLineLabels[activeIdx]
			if cur then
				cur.label.TextColor3 = Theme.Colors.TextPrimary
				cur.label.TextTransparency = 0
				if cur.subLabel then cur.subLabel.TextTransparency = 0.05 end
				if os.clock() > manualScrollUntil then
					local relY = cur.label.AbsolutePosition.Y - rightBody.AbsolutePosition.Y + rightBody.CanvasPosition.Y - 76
					Components.tween(rightBody, TweenInfo.new(0.12, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
						CanvasPosition = Vector2.new(0, math.max(0, relY)),
					})
				end
			end
		end
	end)

	Player.on("ambient", function(color3)
		currentAccent = color3
		refreshAmbientGradient()
	end)

	Player.on("queue", function()
		dataRev += 1
		if activeTab == "upnext" and panel.Visible then
			renderRight()
		end
	end)

	Player.on("state", function()
		local isViz = Player.mode == "visualize"
		npTitle.TextColor3 = (Player.isPlaying or Player.isLoading) and Theme.Colors.AccentRed or Theme.Colors.TextPrimary
		songModeBtn.BackgroundTransparency = isViz and 1 or 0
		songModeBtn.TextColor3 = isViz and Theme.Colors.TextSecondary or Theme.Colors.TextPrimary
		videoModeBtn.BackgroundTransparency = isViz and 0 or 1
		videoModeBtn.TextColor3 = isViz and Theme.Colors.TextPrimary or Theme.Colors.TextSecondary
		vizBox.Visible = isViz

		if Player.currentTrack then
			local liked = Player.isLiked(Player.currentTrack.id)
			Icons.apply(npLikeIcon, liked and "thumb_up_filled" or "thumb_up", liked and Theme.Colors.AccentRed or Theme.Colors.TextMuted)
			npDisIcon.ImageColor3 = Player.isDisliked(Player.currentTrack.id) and Theme.Colors.TextPrimary or Theme.Colors.TextMuted
			local dl = Player.isDownloaded(Player.currentTrack.id)
			Icons.apply(npDlIcon, dl and "check" or "download", dl and Theme.Colors.AccentRed or Theme.Colors.TextMuted)
		end
	end)

	Player.on("track", function(track)
		if not track then
			return
		end
		artPh.Visible = false
		npTitle.Text = track.title or "Unknown"
		npArtist.Text = track.artist or ""
		Player.loadThumb(track.id, track.thumbnail, artImg)

		cache = { id = track.id, upNext = {}, related = {}, lyrics = nil, translated = {} }
		dataRev += 1
		if panel.Visible then
			renderRight()
		end

		task.spawn(function()
			local rel = Http.getJson(Config.WORKER_URL .. "/related?id=" .. Http.urlEncode(track.id))
			if cache.id == track.id and rel then
				cache.upNext = rel.upNext or {}
				cache.related = rel.related or {}
				dataRev += 1
				if panel.Visible then
					renderRight()
				end
			end
		end)
		task.spawn(function()
			local lyrUrl = string.format(
				"%s/lyrics?id=%s&title=%s&artist=%s",
				Config.WORKER_URL,
				Http.urlEncode(track.id),
				Http.urlEncode(track.title or ""),
				Http.urlEncode(track.artist or "")
			)
			local lyr = Http.getJson(lyrUrl)
			if cache.id == track.id then
				cache.lyrics = lyr or { available = false }
				dataRev += 1
				if activeTab == "lyrics" and panel.Visible then
					renderRight()
				end
			end
		end)
	end)

	local isOpenState = false
	return {
		frame = panel,
		setOpen = function(open)
			isOpenState = open == true
			if isOpenState then
				panel.Visible = true
				Components.tween(panel, Theme.Tweens.Slow, { Position = UDim2.fromScale(0, 0) })
				task.delay(0.04, function()
					if isOpenState and panel.Visible then
						renderRight()
					end
				end)
			else
				local tw = Components.tween(panel, Theme.Tweens.Smooth, { Position = UDim2.fromScale(0, 1) })
				tw.Completed:Connect(function()
					if not isOpenState then
						panel.Visible = false
					end
				end)
			end
		end,
		applyTheme = function()
			panel.BackgroundColor3 = Theme.Colors.BgPrimary
			bottomSkirt.BackgroundColor3 = Theme.Colors.BgPrimary
			ambientBg.BackgroundColor3 = Theme.Colors.BgPrimary
			ambientCorner.CornerRadius = Theme.Radii.Window
			for _, item in ipairs(vizBars) do item.frame.BackgroundColor3 = Theme.Colors.AccentRed end
			panelCorner.CornerRadius = Theme.Radii.Window
			refreshAmbientGradient()
			npTitle.TextColor3 = (Player.isPlaying or Player.isLoading) and Theme.Colors.AccentRed or Theme.Colors.TextPrimary
			npArtist.TextColor3 = Theme.Colors.TextSecondary
			if Player.currentTrack then
				local liked = Player.isLiked(Player.currentTrack.id)
				Icons.apply(npLikeIcon, liked and "thumb_up_filled" or "thumb_up", liked and Theme.Colors.AccentRed or Theme.Colors.TextPrimary)
				local downloaded = Player.isDownloaded(Player.currentTrack.id)
				Icons.apply(npDlIcon, downloaded and "check" or "download", downloaded and Theme.Colors.AccentRed or Theme.Colors.TextPrimary)
			end
			Theme.applyFont(npTitle, "Bold")
			Theme.applyFont(npArtist, "Regular")
			for _, pair in pairs(tabBtns) do
				Theme.applyFont(pair.btn, "Medium")
				pair.ind.BackgroundColor3 = Theme.Colors.TextPrimary
			end
		end,
	}
end

return NowPlayingView

end

__YTM_MODULES["ui/views/player_bar"] = function()
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")
local Theme = require("ui/theme")
local Icons = require("ui/icons")
local Components = require("ui/components")
local Player = require("core/player")
local Scheduler = require("core/scheduler")
local Janitor = require("core/janitor")

local PlayerBar = {}

function PlayerBar.create(parent, callbacks)
	local janitor = Janitor.new()
	local bar = Instance.new("Frame")
	bar.Name = "BottomPlayerBar"
	bar.AnchorPoint = Vector2.new(0, 1)
	bar.Position = UDim2.fromScale(0, 1)
	bar.Size = UDim2.new(1, 0, 0, Theme.Layout.PlayerBarHeight)
	bar.BackgroundColor3 = Theme.Colors.BgElevated
	bar.BorderSizePixel = 0
	bar.ZIndex = 30
	bar.Parent = parent
	bar.Destroying:Connect(function() janitor:cleanup() end)
	local barCorner = Components.corner(bar, Theme.Radii.Window)

	-- Square top skirt keeps the bar's top edge flat while bottom corners follow Window radius.
	local topSkirt = Instance.new("Frame")
	topSkirt.Position = UDim2.fromScale(0, 0)
	topSkirt.Size = UDim2.new(1, 0, 0, 22)
	topSkirt.BackgroundColor3 = Theme.Colors.BgElevated
	topSkirt.BorderSizePixel = 0
	topSkirt.ZIndex = 29
	topSkirt.Parent = bar

	-- Keep the seek hit-area and its tooltip above the expanded Now Playing sheet.
	local progHit = Instance.new("TextButton")
	progHit.Position = UDim2.fromOffset(0, -10)
	progHit.Size = UDim2.new(1, 0, 0, 20)
	progHit.BackgroundTransparency = 1
	progHit.Text = ""
	progHit.ZIndex = 60
	progHit.Parent = bar

	local progTrack = Instance.new("Frame")
	progTrack.AnchorPoint = Vector2.new(0, 0.5)
	progTrack.Position = UDim2.fromScale(0, 0.5)
	progTrack.Size = UDim2.new(1, 0, 0, 2)
	progTrack.BackgroundColor3 = Color3.new(1, 1, 1)
	progTrack.BackgroundTransparency = 0.85
	progTrack.BorderSizePixel = 0
	progTrack.ZIndex = 61
	progTrack.Parent = progHit

	local progFill = Instance.new("Frame")
	progFill.Size = UDim2.new(0, 0, 1, 0)
	progFill.BackgroundColor3 = Theme.Colors.AccentRed
	progFill.BorderSizePixel = 0
	progFill.ZIndex = 62
	progFill.Parent = progTrack

	local knob = Instance.new("Frame")
	knob.AnchorPoint = Vector2.new(0.5, 0.5)
	knob.Position = UDim2.fromScale(1, 0.5)
	knob.Size = UDim2.fromOffset(12, 12)
	knob.BackgroundColor3 = Theme.Colors.AccentRed
	knob.Visible = false
	knob.ZIndex = 63
	knob.Parent = progFill
	Components.corner(knob, Theme.Radii.Pill)

	local timeTip = Components.label(knob, "0:00", 11, "Medium", Theme.Colors.TextPrimary)
	timeTip.AnchorPoint = Vector2.new(0.5, 1)
	timeTip.Position = UDim2.new(0.5, 0, 0, -6)
	timeTip.Size = UDim2.fromOffset(48, 20)
	timeTip.BackgroundColor3 = Theme.Colors.BgPrimary
	timeTip.BackgroundTransparency = 0
	timeTip.ZIndex = 64

	local contentRow = Instance.new("Frame")
	contentRow.Name = "PlayerBarContent"
	contentRow.Position = UDim2.fromOffset(12, 0)
	contentRow.Size = UDim2.new(1, -24, 1, 0)
	contentRow.BackgroundTransparency = 1
	contentRow.ZIndex = 31
	contentRow.ClipsDescendants = true
	contentRow.Parent = bar
	local contentLayout = Instance.new("UIListLayout")
	contentLayout.FillDirection = Enum.FillDirection.Horizontal
	contentLayout.HorizontalAlignment = Enum.HorizontalAlignment.Left
	contentLayout.VerticalAlignment = Enum.VerticalAlignment.Center
	contentLayout.SortOrder = Enum.SortOrder.LayoutOrder
	contentLayout.Parent = contentRow
	pcall(function() contentLayout.HorizontalFlex = Enum.UIFlexAlignment.Fill end)
	timeTip.TextXAlignment = Enum.TextXAlignment.Center
	timeTip.Visible = false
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
		Components.tween(progTrack, Theme.Tweens.Fast, { Size = UDim2.new(1, 0, 0, 5) })
		knob.Visible = true
	end)
	progHit.MouseLeave:Connect(function()
		if not scrubbing then
			Components.tween(progTrack, Theme.Tweens.Fast, { Size = UDim2.new(1, 0, 0, 2) })
			knob.Visible = false
			timeTip.Visible = false
		end
	end)
	progHit.InputBegan:Connect(function(input)
		if not Player.isLoading and input.UserInputType == Enum.UserInputType.MouseButton1 then
			scrubbing = true
			timeTip.Visible = true
			seekFromX(input.Position.X)
		end
	end)
	janitor:add(UserInputService.InputChanged:Connect(function(input)
		if scrubbing and Player.isLoading then
			scrubbing = false
		elseif scrubbing and input.UserInputType == Enum.UserInputType.MouseMovement then
			seekFromX(input.Position.X)
		end
	end))
	janitor:add(UserInputService.InputEnded:Connect(function(input)
		if scrubbing and input.UserInputType == Enum.UserInputType.MouseButton1 then
			scrubbing = false
			timeTip.Visible = false
			knob.Visible = false
			Components.tween(progTrack, Theme.Tweens.Fast, { Size = UDim2.new(1, 0, 0, 2) })
			if not Player.isLoading then Player.seek(seekFromX(input.Position.X)) end
		end
	end))

	-- Left Controls: Prev, Play/Pause (with loading ring), Next, Time
	local left = Instance.new("Frame")
	left.LayoutOrder = 1
	left.Size = UDim2.fromOffset(250, Theme.Layout.PlayerBarHeight)
	left.BackgroundTransparency = 1
	left.ClipsDescendants = true
	left.ZIndex = 31
	left.Parent = contentRow
	Components.padding(left, 0, 0, 0, 14)
	Components.listLayout(left, Enum.FillDirection.Horizontal, 4, Enum.HorizontalAlignment.Left, Enum.VerticalAlignment.Center)

	local prevBtn = Components.iconButton(left, "skip_prev", 34, 20, function()
		Player.prev()
	end)
	prevBtn.ZIndex = 32

	local playBtn, playIcon = Components.iconButton(left, "play", 42, 26, function()
		Player.togglePlay()
	end)
	playBtn.ZIndex = 32

	-- Rotating ring around Play button while buffering/downloading
	local playSpinner = Instance.new("Frame")
	playSpinner.AnchorPoint = Vector2.new(0.5, 0.5)
	playSpinner.Position = UDim2.fromScale(0.5, 0.5)
	playSpinner.Size = UDim2.fromOffset(36, 36)
	playSpinner.BackgroundTransparency = 1
	playSpinner.Visible = false
	playSpinner.ZIndex = 33
	playSpinner.Parent = playBtn
	Components.corner(playSpinner, Theme.Radii.Pill)
	local pSpStroke = Components.stroke(playSpinner, Theme.Colors.AccentRed, 0, 2.5)
	local pSpGrad = Instance.new("UIGradient")
	pSpGrad.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0),
		NumberSequenceKeypoint.new(0.6, 0.2),
		NumberSequenceKeypoint.new(1, 1),
	})
	pSpGrad.Parent = pSpStroke

	local compactMode = false
	local currentWindowWidth = parent.AbsoluteSize.X

	local nextBtn = Components.iconButton(left, "skip_next", 34, 20, function()
		Player.next()
	end)
	nextBtn.ZIndex = 32

	local timeLbl = Components.label(left, "0:00 / 0:00", 12, "Regular", Theme.Colors.TextSecondary)
	timeLbl.Size = UDim2.fromOffset(92, 20)
	timeLbl.ZIndex = 32

	local dlStatusLbl = Components.label(left, "", 11, "Medium", Theme.Colors.AccentRed)
	dlStatusLbl.Size = UDim2.fromOffset(88, 20)
	dlStatusLbl.ZIndex = 32
	dlStatusLbl.Visible = false

	-- Floating, download-only queue panel. It is not mounted visually until a transfer starts.
	local downloadPanel = Instance.new("ScrollingFrame")
	downloadPanel.Name = "ActiveDownloads"
	downloadPanel.AnchorPoint = Vector2.new(1, 1)
	downloadPanel.Position = UDim2.new(1, -16, 1, -Theme.Layout.PlayerBarHeight - 14)
	downloadPanel.Size = UDim2.fromOffset(310, 0)
	downloadPanel.AutomaticSize = Enum.AutomaticSize.Y
	downloadPanel.AutomaticCanvasSize = Enum.AutomaticSize.Y
	downloadPanel.CanvasSize = UDim2.new(0, 0, 0, 0)
	downloadPanel.ScrollBarThickness = 2
	downloadPanel.ScrollBarImageColor3 = Theme.Colors.AccentRed
	downloadPanel.ScrollingDirection = Enum.ScrollingDirection.Y
	downloadPanel.BackgroundColor3 = Theme.Colors.BgElevated
	downloadPanel.BackgroundTransparency = 0.04
	downloadPanel.BorderSizePixel = 0
	downloadPanel.Visible = false
	downloadPanel.ZIndex = 75
	downloadPanel.Parent = parent
	Components.corner(downloadPanel, UDim.new(0, 16))
	Components.stroke(downloadPanel, Theme.Colors.Divider, 0.82, 1)
	Components.padding(downloadPanel, 12, 12, 10, 10)
	local downloadSizeConstraint = Instance.new("UISizeConstraint")
	downloadSizeConstraint.MaxSize = Vector2.new(340, 310)
	downloadSizeConstraint.Parent = downloadPanel
	local downloadLayout = Instance.new("UIListLayout")
	downloadLayout.Padding = UDim.new(0, 8)
	downloadLayout.SortOrder = Enum.SortOrder.LayoutOrder
	downloadLayout.Parent = downloadPanel
	local downloadRows = {}
	local function updateDownloadPanel(info)
		if not info or not info.id then return end
		local row = downloadRows[info.id]
		if info.state == "ready" or info.state == "error" then
			if row then row.frame:Destroy(); downloadRows[info.id] = nil end
			local any = next(downloadRows) ~= nil
			downloadPanel.Visible = any
			if any then downloadPanel.Size = UDim2.fromOffset(310, 0) end
			return
		end
		if not row then
			local track = info.track or {}
			local frame = Instance.new("Frame")
			frame.Name = "Download_" .. tostring(info.id)
			frame.Size = UDim2.new(1, 0, 0, 52)
			frame.BackgroundTransparency = 1
			frame.BorderSizePixel = 0
			frame.LayoutOrder = math.floor(os.clock() * 1000)
			frame.ZIndex = 76
			frame.Parent = downloadPanel
			local image = Instance.new("ImageLabel")
			image.Size = UDim2.fromOffset(40, 40)
			image.Position = UDim2.fromOffset(0, 2)
			image.BackgroundColor3 = Theme.Colors.BgCard
			image.ScaleType = Enum.ScaleType.Crop
			image.ZIndex = 77
			image.Parent = frame
			Components.corner(image, Theme.Radii.MiniThumb)
			if track.thumbnail then Player.loadThumb(info.id, track.thumbnail, image) end
			local title = Components.label(frame, track.title or tostring(info.id), 12, "SemiBold", Theme.Colors.TextPrimary)
			title.Position = UDim2.fromOffset(48, 1)
			title.Size = UDim2.new(1, -54, 0, 18)
			title.ZIndex = 77
			local artist = Components.label(frame, track.artist or "Preparing audio", 10, "Regular", Theme.Colors.TextSecondary)
			artist.Position = UDim2.fromOffset(48, 19)
			artist.Size = UDim2.new(1, -54, 0, 15)
			artist.ZIndex = 77
			local status = Components.label(frame, "Queued", 9, "Medium", Theme.Colors.TextMuted)
			status.Position = UDim2.fromOffset(48, 34)
			status.Size = UDim2.new(1, -54, 0, 13)
			status.ZIndex = 77
			local trackBg = Instance.new("Frame")
			trackBg.Position = UDim2.new(0, 48, 1, -1)
			trackBg.Size = UDim2.new(1, -54, 0, 2)
			trackBg.BackgroundColor3 = Theme.Colors.Divider
			trackBg.BackgroundTransparency = 0.6
			trackBg.BorderSizePixel = 0
			trackBg.ZIndex = 77
			trackBg.Parent = frame
			local fill = Instance.new("Frame")
			fill.Size = UDim2.new(0.03, 0, 1, 0)
			fill.BackgroundColor3 = Theme.Colors.AccentRed
			fill.BorderSizePixel = 0
			fill.ZIndex = 78
			fill.Parent = trackBg
			row = { frame = frame, status = status, fill = fill }
			downloadRows[info.id] = row
		end
		local percent = math.clamp(tonumber(info.pct) or 0, 0.03, 1)
		row.fill.Size = UDim2.new(percent, 0, 1, 0)
		row.fill.BackgroundColor3 = Theme.Colors.AccentRed
		row.status.Text = info.state == "transcoding" and "Converting audio"
			or (info.state == "downloading" and string.format("Downloading · %d%%", math.floor(percent * 100)) or "Queued")
		if not downloadPanel.Visible then
			downloadPanel.Visible = true
			downloadPanel.Position = UDim2.new(1, -16, 1, -Theme.Layout.PlayerBarHeight - 4)
			Components.tween(downloadPanel, Theme.Tweens.Fast, {
				Position = UDim2.new(1, -16, 1, -Theme.Layout.PlayerBarHeight - 14),
			})
		end
		downloadPanel.Size = UDim2.fromOffset(310, 0)
	end

	-- Center: Mini-thumb + Title/Artist (clickable to expand Watch View) + Quick actions
	local center = Instance.new("Frame")
	center.LayoutOrder = 2
	center.Size = UDim2.new(1, 0, 1, 0)
	center.BackgroundTransparency = 1
	center.ClipsDescendants = true
	center.ZIndex = 31
	center.Parent = contentRow
	pcall(function()
		local flex = Instance.new("UIFlexItem")
		flex.FlexMode = Enum.UIFlexMode.Fill
		flex.Parent = center
	end)

	local infoHit = Instance.new("TextButton")
	infoHit.Size = UDim2.new(1, -110, 1, 0)
	infoHit.BackgroundTransparency = 1
	infoHit.Text = ""
	infoHit.AutoButtonColor = false
	infoHit.ClipsDescendants = true
	infoHit.ZIndex = 31
	infoHit.Parent = center
	infoHit.MouseButton1Click:Connect(function()
		if Player.currentTrack and callbacks.onToggleNowPlaying then
			callbacks.onToggleNowPlaying()
		end
	end)

	local miniThumb = Instance.new("ImageLabel")
	miniThumb.AnchorPoint = Vector2.new(0, 0.5)
	miniThumb.Position = UDim2.new(0, 0, 0.5, 0)
	miniThumb.Size = UDim2.fromOffset(Theme.Layout.MiniThumbSize, Theme.Layout.MiniThumbSize)
	miniThumb.BackgroundColor3 = Theme.Colors.BgSkeleton
	miniThumb.ScaleType = Enum.ScaleType.Crop
	miniThumb.ZIndex = 32
	miniThumb.Parent = infoHit
	Components.corner(miniThumb, Theme.Radii.MiniThumb)

	local idleNote = Instance.new("ImageLabel")
	idleNote.AnchorPoint = Vector2.new(0.5, 0.5)
	idleNote.Position = UDim2.fromScale(0.5, 0.5)
	idleNote.Size = UDim2.fromOffset(22, 22)
	idleNote.BackgroundTransparency = 1
	idleNote.ZIndex = 33
	idleNote.Parent = miniThumb
	Icons.apply(idleNote, "music_note", Theme.Colors.TextMuted)

	local trackTitle = Components.label(infoHit, "Not playing", 14, "Medium", Theme.Colors.TextPrimary)
	trackTitle.Position = UDim2.fromOffset(56, 16)
	trackTitle.Size = UDim2.new(1, -60, 0, 20)
	trackTitle.ZIndex = 32

	local trackArtist = Components.label(infoHit, "Select a song to play", 13, "Regular", Theme.Colors.TextSecondary)
	trackArtist.Position = UDim2.fromOffset(56, 36)
	trackArtist.Size = UDim2.new(1, -60, 0, 18)
	trackArtist.ZIndex = 32

	local actions = Instance.new("Frame")
	actions.AnchorPoint = Vector2.new(1, 0.5)
	actions.Position = UDim2.new(1, 0, 0.5, 0)
	actions.Size = UDim2.fromOffset(106, 36)
	actions.BackgroundTransparency = 1
	actions.ZIndex = 32
	actions.Parent = center
	Components.listLayout(actions, Enum.FillDirection.Horizontal, 2)

	local dBtn, dislikeIcon = Components.iconButton(actions, "thumb_down", 32, 18, function()
		if Player.currentTrack then
			Player.toggleDislike(Player.currentTrack)
		end
	end)
	dBtn.ZIndex = 33
	local lBtn, likeIcon = Components.iconButton(actions, "thumb_up", 32, 18, function()
		if Player.currentTrack then
			Player.toggleLike(Player.currentTrack)
		end
	end)
	lBtn.ZIndex = 33
	local mBtn = Components.iconButton(actions, "more_vert", 32, 18, function()
		if Player.currentTrack and callbacks.onMore then
			callbacks.onMore(Player.currentTrack, mBtn)
		end
	end)
	mBtn.ZIndex = 33

	-- Right: Volume slider (with mouse wheel) + Mute + Repeat + Shuffle + Download + Expand chevron
	local right = Instance.new("Frame")
	right.LayoutOrder = 3
	right.Size = UDim2.fromOffset(220, Theme.Layout.PlayerBarHeight)
	right.BackgroundTransparency = 1
	right.ClipsDescendants = true
	right.ZIndex = 31
	right.Parent = contentRow
	Components.padding(right, 0, 12, 0, 0)
	Components.listLayout(right, Enum.FillDirection.Horizontal, 2, Enum.HorizontalAlignment.Right, Enum.VerticalAlignment.Center)

	local volWrap = Instance.new("TextButton")
	volWrap.Size = UDim2.fromOffset(58, 28)
	volWrap.BackgroundTransparency = 1
	volWrap.Text = ""
	volWrap.ZIndex = 32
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
	volFill.BackgroundColor3 = Theme.Colors.AccentRed
	volFill.Parent = volTrack
	Components.corner(volFill, Theme.Radii.Pill)

	local draggingVol = false
	local hoveringVol = false
	local function applyVolFromX(x)
		local ratio = math.clamp((x - volTrack.AbsolutePosition.X) / math.max(1, volTrack.AbsoluteSize.X), 0, 1)
		Player.setVolume(ratio)
	end

	volWrap.MouseEnter:Connect(function()
		hoveringVol = true
		Components.tween(volTrack, Theme.Tweens.Fast, { Size = UDim2.new(1, 0, 0, 5) })
	end)
	volWrap.MouseLeave:Connect(function()
		hoveringVol = false
		if not draggingVol then
			Components.tween(volTrack, Theme.Tweens.Fast, { Size = UDim2.new(1, 0, 0, 3) })
		end
	end)
	volWrap.InputBegan:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton1 then
			draggingVol = true
			applyVolFromX(input.Position.X)
		elseif input.UserInputType == Enum.UserInputType.MouseWheel then
			local cur = Player.data.settings.muted and 0 or (Player.data.settings.volume or 0.75)
			Player.setVolume(cur + input.Position.Z * 0.06)
		end
	end)
	janitor:add(UserInputService.InputChanged:Connect(function(input)
		if draggingVol and input.UserInputType == Enum.UserInputType.MouseMovement then
			applyVolFromX(input.Position.X)
		elseif hoveringVol and input.UserInputType == Enum.UserInputType.MouseWheel then
			local cur = Player.data.settings.muted and 0 or (Player.data.settings.volume or 0.75)
			Player.setVolume(cur + input.Position.Z * 0.06)
		end
	end))
	janitor:add(UserInputService.InputEnded:Connect(function(input)
		if draggingVol and input.UserInputType == Enum.UserInputType.MouseButton1 then
			draggingVol = false
			Components.tween(volTrack, Theme.Tweens.Fast, { Size = UDim2.new(1, 0, 0, 3) })
		end
	end))

	local muteBtn, muteIcon = Components.iconButton(right, "volume_high", 30, 18, function()
		Player.toggleMute()
	end)
	local repBtn, repIcon = Components.iconButton(right, "repeat", 30, 18, function()
		Player.cycleRepeat()
	end)
	local shuffleBtn, shufIcon = Components.iconButton(right, "shuffle", 30, 18, function()
		Player.toggleShuffle()
	end)
	local cacheBtn, cacheIcon = Components.iconButton(right, "download", 30, 17, function()
		if Player.currentTrack then
			Player.downloadTrack(Player.currentTrack)
		end
	end)
	local expandBtn, expandIcon = Components.iconButton(right, "keyboard_arrow_up", 32, 20, function()
		if callbacks.onToggleNowPlaying then
			callbacks.onToggleNowPlaying()
		end
	end)
	-- Closed state points UP (expand), Open state points DOWN (collapse)
	expandIcon.Rotation = 0

	Player.on("track", function(track)
		if track then
			idleNote.Visible = false
			trackTitle.Text = track.title or "Unknown"
			trackArtist.Text = track.artist or ""
			Player.loadThumb(track.id, track.thumbnail, miniThumb)
		end
	end)

	local lastTimerSecond, lastDurationSecond = -1, -1
	Player.on("time", function(pos, dur, second)
		if not scrubbing then
			local ratio = (dur and dur > 0) and math.clamp(pos / dur, 0, 1) or 0
			progFill.Size = UDim2.new(ratio, 0, 1, 0)
		end
		local currentSecond = second or math.floor(pos or 0)
		local durationSecond = math.floor(dur or 0)
		if currentSecond ~= lastTimerSecond or durationSecond ~= lastDurationSecond then
			lastTimerSecond, lastDurationSecond = currentSecond, durationSecond
			timeLbl.Text = string.format("%s / %s", Player.formatTime(currentSecond), Player.formatTime(durationSecond))
		end
	end)

	local function refreshState()
		local locked = Player.isLoading
		if locked then
			scrubbing = false
			knob.Visible = false
			timeTip.Visible = false
		end
		playBtn.Active = not locked
		playBtn.BackgroundTransparency = locked and 0.45 or 1
		progHit.Active = not locked
		prevBtn.Active = not locked
		nextBtn.Active = not locked
		Icons.apply(playIcon, Player.isPlaying and "pause" or "play", locked and Theme.Colors.TextMuted or Theme.Colors.TextPrimary)
		local muted = Player.data.settings.muted
		Icons.apply(muteIcon, muted and "volume_mute" or "volume_high", Theme.Colors.TextPrimary)
		volFill.Size = UDim2.new(muted and 0 or (Player.data.settings.volume or 0.75), 0, 1, 0)
		volFill.BackgroundColor3 = Theme.Colors.AccentRed

		local rep = Player.data.settings.repeatMode
		Icons.apply(
			repIcon,
			rep == "one" and "repeat_one" or "repeat",
			rep == "off" and Theme.Colors.TextMuted or Theme.Colors.AccentRed
		)
		shufIcon.ImageColor3 = Player.data.settings.shuffle and Theme.Colors.AccentRed or Theme.Colors.TextPrimary

		if Player.currentTrack then
			trackTitle.TextColor3 = (Player.isPlaying or Player.isLoading) and Theme.Colors.AccentRed or Theme.Colors.TextPrimary
			local liked = Player.isLiked(Player.currentTrack.id)
			Icons.apply(likeIcon, liked and "thumb_up_filled" or "thumb_up", liked and Theme.Colors.AccentRed or Theme.Colors.TextPrimary)
			dislikeIcon.ImageColor3 = Player.isDisliked(Player.currentTrack.id) and Theme.Colors.AccentRed or Theme.Colors.TextPrimary
			local dl = Player.isDownloaded(Player.currentTrack.id)
			Icons.apply(cacheIcon, dl and "check" or "download", dl and Theme.Colors.AccentRed or Theme.Colors.TextPrimary)
		end
		if Player.isLoading then
			playSpinner.Visible = true
		else
			playSpinner.Visible = false
			Scheduler.remove("player-bar-spinner")
		end
	end

	Player.on("download", function(info)
		updateDownloadPanel(info)
		local currentDownload = Player.isLoading and Player.currentTrack and info and info.id == Player.currentTrack.id
		if not info or info.state == "ready" or info.state == "error" then
			dlStatusLbl.Visible = false
			if not Player.isLoading then
				playSpinner.Visible = false
				Scheduler.remove("player-bar-spinner")
			end
			return
		end
		dlStatusLbl.Visible = currentDownload and currentWindowWidth > 780
		playSpinner.Visible = currentDownload
		if currentDownload then
			Scheduler.add("player-bar-spinner", function(dt)
				if not bar.Parent or not bar.Visible or not playSpinner.Visible then return false end
				pSpGrad.Rotation = (pSpGrad.Rotation + dt * 300) % 360
				return true
			end, 1 / 20)
		else
			Scheduler.remove("player-bar-spinner")
		end
		if info.state == "queued" or info.state == "resolving" then
			dlStatusLbl.Text = "• Resolving..."
		elseif info.state == "fast_cache" then
			dlStatusLbl.Text = "• Checking cache..."
		elseif info.state == "downloading" then
			local lmb = (info.loadedBytes or 0) / 1048576
			local tmb = (info.totalBytes or 0) / 1048576
			if tmb > 0.05 then
				dlStatusLbl.Text = string.format("• %.1f/%.1f MB (%d%%)", lmb, tmb, math.floor((info.pct or 0) * 100))
			else
				dlStatusLbl.Text = string.format("• DL %d%%", math.floor((info.pct or 0) * 100))
			end
		elseif info.state == "transcoding" then
			dlStatusLbl.Text = "• Converting MP3..."
		elseif info.state == "mounting" then
			dlStatusLbl.Text = "• Mounting..."
		end
		if currentDownload then refreshState() end
	end)

	Player.on("state", refreshState)

	local function applyResponsive(windowWidth)
		currentWindowWidth = windowWidth
		compactMode = windowWidth < 780
		local medium = windowWidth >= 780 and windowWidth <= 1280
		local leftWidth = compactMode and 208 or (medium and 250 or 320)
		local rightWidth = compactMode and 164 or (medium and 236 or 270)
		left.Size = UDim2.fromOffset(leftWidth, Theme.Layout.PlayerBarHeight)
		right.Size = UDim2.fromOffset(rightWidth, Theme.Layout.PlayerBarHeight)
		center.Size = UDim2.new(1, -leftWidth - rightWidth, 1, 0)
		volWrap.Visible = not compactMode
		dlStatusLbl.Visible = windowWidth > 1280 and Player.downloadingTrackId ~= nil
		for _, button in ipairs({ muteBtn, repBtn, shuffleBtn, cacheBtn, expandBtn }) do
			button.Size = UDim2.fromOffset(compactMode and 28 or 30, 32)
		end
		timeLbl.Size = UDim2.fromOffset(compactMode and 72 or 92, 20)
	end
	contentRow:GetPropertyChangedSignal("AbsoluteSize"):Connect(function()
		applyResponsive(parent.AbsoluteSize.X)
	end)
	applyResponsive(parent.AbsoluteSize.X)

	return {
		frame = bar,
		applyResponsive = applyResponsive,
		setExpanded = function(open)
			Components.tween(expandIcon, Theme.Tweens.Fast, {
				Rotation = open and 180 or 0,
			})
		end,
		applyTheme = function()
			bar.BackgroundColor3 = Theme.Colors.BgElevated
			topSkirt.BackgroundColor3 = Theme.Colors.BgElevated
			barCorner.CornerRadius = Theme.Radii.Window
			progFill.BackgroundColor3 = Theme.Colors.AccentRed
			knob.BackgroundColor3 = Theme.Colors.AccentRed
			volFill.BackgroundColor3 = Theme.Colors.AccentRed
			pSpStroke.Color = Theme.Colors.AccentRed
			for _, row in pairs(downloadRows) do row.fill.BackgroundColor3 = Theme.Colors.AccentRed end
			trackTitle.TextColor3 = Theme.Colors.TextPrimary
			trackArtist.TextColor3 = Theme.Colors.TextSecondary
			Theme.applyFont(trackTitle, "Medium")
			Theme.applyFont(trackArtist, "Regular")
			Theme.applyFont(timeLbl, "Regular")
			refreshState()
		end,
	}
end

return PlayerBar

end

__YTM_MODULES["ui/views/search"] = function()
local Http = require("core/http")
local Config = require("core/config")
local Player = require("core/player")
local Theme = require("ui/theme")
local Components = require("ui/components")

local SearchView = {}

function SearchView.create(parent, callbacks)
	local onMore = callbacks and callbacks.onMore
	local onAddToPlaylist = callbacks and callbacks.onAddToPlaylist
	local onOpenPlaylist = callbacks and callbacks.onOpenPlaylist
	local onPlayPlaylist = callbacks and callbacks.onPlayPlaylist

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
	Components.padding(scroll, 22, 28, Theme.Layout.BottomScrollPad, 28)
	Components.listLayout(scroll, Enum.FillDirection.Vertical, 20)

	local filterBar = Instance.new("Frame")
	filterBar.LayoutOrder = 1
	filterBar.Size = UDim2.new(1, 0, 0, 40)
	filterBar.BackgroundTransparency = 1
	filterBar.Parent = scroll
	Components.listLayout(filterBar, Enum.FillDirection.Horizontal, 10, Enum.HorizontalAlignment.Left, Enum.VerticalAlignment.Center)

	local body = Instance.new("Frame")
	body.LayoutOrder = 2
	body.Size = UDim2.new(1, 0, 0, 0)
	body.AutomaticSize = Enum.AutomaticSize.Y
	body.BackgroundTransparency = 1
	body.Parent = scroll
	Components.listLayout(body, Enum.FillDirection.Vertical, 22)

	local currentQuery = ""
	local currentType = "all"
	local activeNonce = 0
	local trackedRows = {}

	local function clearBody()
		trackedRows = {}
		for _, c in ipairs(body:GetChildren()) do
			if not c:IsA("UIListLayout") then
				c:Destroy()
			end
		end
	end

	local function buildHeroCard(top, items)
		local sec = Instance.new("Frame")
		sec.LayoutOrder = 1
		sec.Size = UDim2.new(1, 0, 0, 152)
		sec.BackgroundTransparency = 1
		sec.Parent = body

		local hLbl = Components.label(sec, "Top result", 20, "Bold", Theme.Colors.TextPrimary)
		hLbl.Size = UDim2.new(1, 0, 0, 26)

		local card = Instance.new("Frame")
		card.Position = UDim2.fromOffset(0, 34)
		card.Size = UDim2.new(1, 0, 0, 114)
		card.BackgroundColor3 = Theme.Colors.BgElevated
		card.BackgroundTransparency = 0.1
		card.Parent = sec
		Components.corner(card, Theme.Radii.Card)
		Components.stroke(card, Theme.Colors.Divider, 0.88, 1)

		local thumb = Instance.new("ImageLabel")
		thumb.AnchorPoint = Vector2.new(0, 0.5)
		thumb.Position = UDim2.new(0, 16, 0.5, 0)
		thumb.Size = UDim2.fromOffset(82, 82)
		thumb.BackgroundColor3 = Theme.Colors.BgSkeleton
		thumb.ScaleType = Enum.ScaleType.Crop
		thumb.Parent = card
		Components.corner(thumb, Theme.Radii.Thumb)
		Player.loadThumb(top.id, top.thumbnail, thumb)

		local tLbl = Components.label(card, top.title or "Top Result", 19, "Bold", Theme.Colors.TextPrimary)
		tLbl.Position = UDim2.fromOffset(114, 18)
		tLbl.Size = UDim2.new(1, -340, 0, 24)

		local kindTag = top.isVideo and "Video" or "Song"
		local subStr = string.format("%s • %s", kindTag, top.artist or "YouTube Music")
		if top.duration then
			subStr = subStr .. " • " .. top.duration
		end
		local sLbl = Components.label(card, subStr, 13, "Regular", Theme.Colors.TextSecondary)
		sLbl.Position = UDim2.fromOffset(114, 44)
		sLbl.Size = UDim2.new(1, -340, 0, 20)

		local actionRow = Instance.new("Frame")
		actionRow.Position = UDim2.fromOffset(114, 68)
		actionRow.Size = UDim2.fromOffset(260, 34)
		actionRow.BackgroundTransparency = 1
		actionRow.Parent = card
		Components.listLayout(actionRow, Enum.FillDirection.Horizontal, 8, Enum.HorizontalAlignment.Left, Enum.VerticalAlignment.Center)

		local playBtn = Components.pillChip(actionRow, "Play", true, function()
			local queue = { top }
			for _, item in ipairs(items or {}) do
				if not item.itemType and item.id ~= top.id then queue[#queue + 1] = item end
			end
			Player.playTrack(top, queue, 1)
		end)
		playBtn.Size = UDim2.fromOffset(0, 32)

		local saveBtn = Components.pillChip(actionRow, "Save", false, function()
			if onAddToPlaylist then
				onAddToPlaylist(top)
			elseif onMore then
				onMore(top, card)
			end
		end)
		saveBtn.Size = UDim2.fromOffset(0, 32)

		if onMore then
			local mBtn = Components.iconButton(card, "more_vert", 34, 18, function()
				onMore(top, mBtn)
			end)
			mBtn.AnchorPoint = Vector2.new(1, 0.5)
			mBtn.Position = UDim2.new(1, -14, 0.5, 0)
		end
	end

	local runSearch

	local function rebuildFilters()
		for _, c in ipairs(filterBar:GetChildren()) do
			if c:IsA("TextButton") then
				c:Destroy()
			end
		end
		local tabs = {
			{ id = "all", label = "All" },
			{ id = "songs", label = "Songs" },
			{ id = "videos", label = "Videos" },
			{ id = "albums", label = "Albums" },
			{ id = "playlists", label = "Playlists" },
		}
		for i, t in ipairs(tabs) do
			local c = Components.pillChip(filterBar, t.label, currentType == t.id, function()
				currentType = t.id
				if currentQuery ~= "" then
					runSearch(currentQuery, currentType)
				else
					rebuildFilters()
				end
			end)
			c.LayoutOrder = i
		end
	end

	runSearch = function(query, searchType)
		currentQuery = query
		currentType = searchType or currentType
		rebuildFilters()
		clearBody()

		activeNonce += 1
		local myNonce = activeNonce

		local loading = Components.label(body, string.format('Searching "%s"...', query), 15, "Medium", Theme.Colors.TextSecondary)
		loading.Size = UDim2.new(1, 0, 0, 28)

		task.spawn(function()
			local apiType = (currentType == "songs" or currentType == "videos") and currentType or "all"
			if currentType == "albums" or currentType == "playlists" then apiType = currentType end

			local url = string.format(
				"%s/search?q=%s&type=%s",
				Config.WORKER_URL,
				Http.urlEncode(query),
				apiType
			)
			local data = Http.getJson(url)
			if activeNonce ~= myNonce or not body.Parent then
				return
			end
			clearBody()

			if not data then
				local errLbl = Components.label(body, "Search request failed.", 14, "Regular", Theme.Colors.TextSecondary)
				errLbl.Size = UDim2.new(1, 0, 0, 28)
				return
			end

			local allItems = data.items or {}
			local order = 1
			if data.topResult then
				buildHeroCard(data.topResult, allItems)
				order += 1
			end

			local shelves = data.shelves or {}
			if #shelves == 0 and #allItems > 0 then
				shelves = { { title = "Results", items = allItems } }
			end

			for _, shelf in ipairs(shelves) do
				local wrap = Instance.new("Frame")
				wrap.LayoutOrder = order
				order += 1
				wrap.Size = UDim2.new(1, 0, 0, 0)
				wrap.AutomaticSize = Enum.AutomaticSize.Y
				wrap.BackgroundTransparency = 1
				wrap.Parent = body
				Components.listLayout(wrap, Enum.FillDirection.Vertical, 8)

				local st = Components.label(wrap, shelf.title or "Songs", 20, "Bold", Theme.Colors.TextPrimary)
				st.Size = UDim2.new(1, 0, 0, 28)

				for idx, item in ipairs(shelf.items or {}) do
					if item.itemType then
						local r = Components.collectionRow(wrap, item, idx, onOpenPlaylist, onPlayPlaylist, onOpenPlaylist)
						r.frame.LayoutOrder = idx
						Player.loadThumb(item.id, item.thumbnail, r.thumb)
					else
						local isCur = Player.currentTrack and Player.currentTrack.id == item.id
						local r = Components.trackRow(wrap, item, idx, isCur, function()
							Player.playTrack(item, shelf.items, idx)
						end, onMore, {
							inlineActions = true,
							extraSub = item.album,
							onLike = function(tr)
								Player.toggleLike(tr)
							end,
						})
						r.frame.LayoutOrder = idx
						table.insert(trackedRows, { id = item.id, row = r })
						Player.loadThumb(item.id, item.thumbnail, r.thumb)
					end
				end
			end

			if #allItems == 0 and not data.topResult then
				local empty = Components.label(body, "No results found for " .. query, 15, "Regular", Theme.Colors.TextSecondary)
				empty.Size = UDim2.new(1, 0, 0, 32)
			end
		end)
	end

	Player.on("track", function(cur)
		local curId = cur and cur.id or nil
		for _, entry in ipairs(trackedRows) do
			if entry.row.frame.Parent then
				local on = curId ~= nil and entry.id == curId
				entry.row.equalizer.Visible = on
				entry.row.titleLabel.TextColor3 = on and Theme.Colors.AccentRed or Theme.Colors.TextPrimary
			end
		end
	end)

	rebuildFilters()

	return {
		frame = scroll,
		search = runSearch,
	}
end

return SearchView

end

__YTM_MODULES["ui/views/settings"] = function()
local UserInputService = game:GetService("UserInputService")

local Theme = require("ui/theme")
local Icons = require("ui/icons")
local Components = require("ui/components")
local Player = require("core/player")
local Storage = require("core/storage")
local Janitor = require("core/janitor")

local SettingsView = {}

local ACCENT_SWATCHES = {
	"#FF0000",
	"#FF0033",
	"#FF4D6D",
	"#3EA6FF",
	"#2BA640",
	"#A855F7",
	"#F59E0B",
	"#EC4899",
}

function SettingsView.create(parent, callbacks)
	local janitor = Janitor.new()
	local scroll = Instance.new("ScrollingFrame")
	scroll.Name = "SettingsView"
	scroll.Size = UDim2.fromScale(1, 1)
	scroll.BackgroundTransparency = 1
	scroll.BorderSizePixel = 0
	scroll.ScrollBarThickness = 4
	scroll.ScrollBarImageColor3 = Theme.Colors.TextMuted
	scroll.ScrollBarImageTransparency = 0.75
	scroll.CanvasSize = UDim2.new(0, 0, 0, 0)
	scroll.AutomaticCanvasSize = Enum.AutomaticSize.Y
	scroll.ClipsDescendants = true
	scroll.Visible = false
	scroll.Parent = parent
	scroll.Destroying:Connect(function() janitor:cleanup() end)
	Components.padding(scroll, 22, 28, Theme.Layout.BottomScrollPad, 28)
	Components.listLayout(scroll, Enum.FillDirection.Vertical, 18)

	local activeCat = "all" -- "all" | "appearance" | "motion" | "audio" | "controls"

	local headerBanner = Instance.new("Frame")
	headerBanner.LayoutOrder = 0
	headerBanner.Size = UDim2.new(1, 0, 0, 96)
	headerBanner.BackgroundColor3 = Theme.Colors.BgElevated
	headerBanner.BackgroundTransparency = 0.15
	headerBanner.Parent = scroll
	Components.corner(headerBanner, Theme.Radii.Card)
	Components.padding(headerBanner, 14, 18, 12, 18)

	local hGrad = Instance.new("UIGradient")
	hGrad.Rotation = 15
	hGrad.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, Theme.Colors.AccentRed:Lerp(Theme.Colors.BgElevated, 0.82)),
		ColorSequenceKeypoint.new(1, Theme.Colors.BgElevated),
	})
	hGrad.Parent = headerBanner

	local hTitle = Components.label(headerBanner, "Settings", 22, "Bold", Theme.Colors.TextPrimary)
	hTitle.Size = UDim2.new(1, 0, 0, 26)
	local hSub = Components.label(headerBanner, "Customize theme, Animate UI motion, Mini-Player & Cache", 12, "Regular", Theme.Colors.TextSecondary)
	hSub.Position = UDim2.fromOffset(0, 26)
	hSub.Size = UDim2.new(1, 0, 0, 16)

	local catBar = Instance.new("Frame")
	catBar.Position = UDim2.fromOffset(0, 48)
	catBar.Size = UDim2.new(1, 0, 0, 32)
	catBar.BackgroundTransparency = 1
	catBar.Parent = headerBanner
	Components.listLayout(catBar, Enum.FillDirection.Horizontal, 8)

	local body = Instance.new("Frame")
	body.LayoutOrder = 1
	body.Size = UDim2.new(1, 0, 0, 0)
	body.AutomaticSize = Enum.AutomaticSize.Y
	body.BackgroundTransparency = 1
	body.Parent = scroll
	Components.listLayout(body, Enum.FillDirection.Vertical, 18)

	local capturingKey = false
	local keyCaptureConn = nil
	local isDraggingSlider = false
	local isSyncing = false
	local saveRevision = 0
	local cacheSortMode = "recent"
	local cacheRefreshScheduled = false
	local clearConfirmRevision = 0
	local controlSyncs = {}
	local function syncControls()
		isSyncing = true
		for _, sync in ipairs(controlSyncs) do pcall(sync) end
		isSyncing = false
	end
	local function scheduleSave(delaySeconds)
		saveRevision += 1
		local revision = saveRevision
		task.delay(delaySeconds or 0.4, function()
			if revision == saveRevision and Player.data then Storage.saveData(Player.data) end
		end)
	end

	local function createGroup(titleText, order, iconName)
		local card = Instance.new("Frame")
		card.LayoutOrder = order
		card.Size = UDim2.new(1, 0, 0, 0)
		card.AutomaticSize = Enum.AutomaticSize.Y
		card.BackgroundColor3 = Theme.Colors.BgElevated
		card.BackgroundTransparency = 0.22
		card.Parent = body
		Components.corner(card, Theme.Radii.Card)
		Components.padding(card, 18, 20, 18, 20)
		Components.listLayout(card, Enum.FillDirection.Vertical, 14)

		local headRow = Instance.new("Frame")
		headRow.LayoutOrder = 0
		headRow.Size = UDim2.new(1, 0, 0, 26)
		headRow.BackgroundTransparency = 1
		headRow.Parent = card

		if iconName then
			local ic = Instance.new("ImageLabel")
			ic.AnchorPoint = Vector2.new(0, 0.5)
			ic.Position = UDim2.fromScale(0, 0.5)
			ic.Size = UDim2.fromOffset(20, 20)
			ic.BackgroundTransparency = 1
			ic.Parent = headRow
			Icons.apply(ic, iconName, Theme.Colors.AccentRed)
		end

		local heading = Components.label(headRow, titleText, 16, "Bold", Theme.Colors.TextPrimary)
		heading.Position = UDim2.fromOffset(iconName and 28 or 0, 0)
		heading.Size = UDim2.new(1, iconName and -28 or 0, 1, 0)
		return card
	end

	local function applyAndBroadcast(fromSlider)
		isSyncing = true
		Theme.applySettings(Player.data.uiSettings)
		isSyncing = false
		syncControls()
		isDraggingSlider = fromSlider == true or isDraggingSlider
		Player.notifyThemeChanged(false)
		scheduleSave(0.4)
	end

	local function makeToggle(group, labelText, descText, key, order)
		local row = Instance.new("Frame")
		row.LayoutOrder = order
		row.Size = UDim2.new(1, 0, 0, 42)
		row.BackgroundTransparency = 1
		row.Parent = group

		local lbl = Components.label(row, labelText, 14, "Medium", Theme.Colors.TextPrimary)
		lbl.Size = UDim2.new(1, -70, 0, 20)

		local sub = Components.label(row, descText, 12, "Regular", Theme.Colors.TextSecondary)
		sub.Position = UDim2.fromOffset(0, 21)
		sub.Size = UDim2.new(1, -70, 0, 16)

		local ui = Player.data.uiSettings
		local on = ui[key] ~= false

		local track = Instance.new("TextButton")
		track.AnchorPoint = Vector2.new(1, 0.5)
		track.Position = UDim2.new(1, 0, 0.5, 0)
		track.Size = UDim2.fromOffset(44, 24)
		track.BackgroundColor3 = on and Theme.Colors.AccentRed or Theme.Colors.SurfaceActive
		track.Text = ""
		track.AutoButtonColor = false
		track.Parent = row
		Theme.bind(track, "BackgroundColor3", function() return on and Theme.Colors.AccentRed or Theme.Colors.SurfaceActive end)
		Components.corner(track, Theme.Radii.Pill)

		local dot = Instance.new("Frame")
		dot.AnchorPoint = Vector2.new(0, 0.5)
		dot.Position = on and UDim2.new(1, -21, 0.5, 0) or UDim2.new(0, 3, 0.5, 0)
		dot.Size = UDim2.fromOffset(18, 18)
		dot.BackgroundColor3 = Color3.new(1, 1, 1)
		dot.BorderSizePixel = 0
		dot.Parent = track
		Components.corner(dot, Theme.Radii.Pill)
		table.insert(controlSyncs, function()
			isSyncing = true
			on = ui[key] ~= false
			track.BackgroundColor3 = on and Theme.Colors.AccentRed or Theme.Colors.SurfaceActive
			dot.Position = on and UDim2.new(1, -21, 0.5, 0) or UDim2.new(0, 3, 0.5, 0)
			isSyncing = false
		end)

		track.MouseButton1Click:Connect(function()
			if isSyncing then return end
			on = not on
			ui[key] = on
			Components.tween(track, Theme.Tweens.Fast, {
				BackgroundColor3 = on and Theme.Colors.AccentRed or Theme.Colors.SurfaceActive,
			})
			Components.tween(dot, Theme.Tweens.Fast, {
				Position = on and UDim2.new(1, -21, 0.5, 0) or UDim2.new(0, 3, 0.5, 0),
			})
			applyAndBroadcast()
		end)
		Components.attachPress(track, 0.92)
	end

	local function makeSlider(group, labelText, key, minV, maxV, fmtFn, order)
		local row = Instance.new("Frame")
		row.LayoutOrder = order
		row.Size = UDim2.new(1, 0, 0, 46)
		row.BackgroundTransparency = 1
		row.Parent = group

		local ui = Player.data.uiSettings
		local cur = math.clamp(tonumber(ui[key]) or minV, minV, maxV)

		local lbl = Components.label(row, labelText, 14, "Medium", Theme.Colors.TextPrimary)
		lbl.Size = UDim2.new(1, -80, 0, 20)

		local valLbl = Components.label(row, fmtFn(cur), 13, "Medium", Theme.Colors.TextSecondary)
		valLbl.AnchorPoint = Vector2.new(1, 0)
		valLbl.Position = UDim2.fromScale(1, 0)
		valLbl.Size = UDim2.fromOffset(72, 20)
		valLbl.TextXAlignment = Enum.TextXAlignment.Right

		local hit = Instance.new("TextButton")
		hit.Position = UDim2.fromOffset(0, 26)
		hit.Size = UDim2.new(1, 0, 0, 20)
		hit.BackgroundTransparency = 1
		hit.Text = ""
		hit.Active = true
		hit.Parent = row

		local track = Instance.new("Frame")
		track.AnchorPoint = Vector2.new(0, 0.5)
		track.Position = UDim2.fromScale(0, 0.5)
		track.Size = UDim2.new(1, 0, 0, 4)
		track.BackgroundColor3 = Theme.Colors.Divider
		track.BackgroundTransparency = 0.78
		track.Parent = hit
		Components.corner(track, Theme.Radii.Pill)

		local ratio0 = (maxV > minV) and ((cur - minV) / (maxV - minV)) or 0
		local fill = Instance.new("Frame")
		fill.Size = UDim2.new(ratio0, 0, 1, 0)
		fill.BackgroundColor3 = Theme.Colors.AccentRed
		Theme.bind(fill, "BackgroundColor3", function() return Theme.Colors.AccentRed end)
		fill.Parent = track
		Components.corner(fill, Theme.Radii.Pill)

		local knob = Instance.new("Frame")
		knob.AnchorPoint = Vector2.new(0.5, 0.5)
		knob.Position = UDim2.fromScale(1, 0.5)
		knob.Size = UDim2.fromOffset(12, 12)
		knob.BackgroundColor3 = Color3.new(1, 1, 1)
		knob.BorderSizePixel = 0
		knob.Parent = fill
		Components.corner(knob, Theme.Radii.Pill)
		table.insert(controlSyncs, function()
			isSyncing = true
			cur = math.clamp(tonumber(ui[key]) or minV, minV, maxV)
			local ratio = (cur - minV) / math.max(0.0001, maxV - minV)
			fill.Size = UDim2.new(ratio, 0, 1, 0)
			valLbl.Text = fmtFn(cur)
			isSyncing = false
		end)

		local dragging = false
		local function updateFromX(x, broadcast)
			if isSyncing then return end
			local ratio = math.clamp((x - track.AbsolutePosition.X) / math.max(1, track.AbsoluteSize.X), 0, 1)
			local raw = minV + ratio * (maxV - minV)
			if maxV - minV >= 5 then
				raw = math.floor(raw + 0.5)
			else
				raw = math.floor(raw * 100 + 0.5) / 100
			end
			ui[key] = raw
			fill.Size = UDim2.new(ratio, 0, 1, 0)
			valLbl.Text = fmtFn(raw)
			if broadcast then
				applyAndBroadcast(true)
			end
		end

		hit.MouseEnter:Connect(function()
			Components.tween(track, Theme.Tweens.Fast, { Size = UDim2.new(1, 0, 0, 6) })
			Components.tween(knob, Theme.Tweens.Fast, { Size = UDim2.fromOffset(16, 16) })
		end)
		hit.MouseLeave:Connect(function()
			if not dragging then
				Components.tween(track, Theme.Tweens.Fast, { Size = UDim2.new(1, 0, 0, 4) })
				Components.tween(knob, Theme.Tweens.Fast, { Size = UDim2.fromOffset(12, 12) })
			end
		end)
		hit.MouseButton1Down:Connect(function(x)
			dragging = true
			isDraggingSlider = true
			updateFromX(x, true)
		end)
		janitor:add(UserInputService.InputChanged:Connect(function(inp)
			if dragging and inp.UserInputType == Enum.UserInputType.MouseMovement then
				updateFromX(inp.Position.X, true)
			end
		end))
		janitor:add(UserInputService.InputEnded:Connect(function(inp)
			if dragging and inp.UserInputType == Enum.UserInputType.MouseButton1 then
				dragging = false
				isDraggingSlider = false
				updateFromX(inp.Position.X, true)
				isDraggingSlider = false
				scheduleSave(0.05)
			end
		end))
	end

	local PRESET_META = {
		["YouTube Music Dark"] = { accentHex = "#FF0000", bgTransparency = 0 },
		["AMOLED Pure Black"]  = { accentHex = "#FF0033", bgTransparency = 0 },
		["Midnight Slate"]     = { accentHex = "#3EA6FF", bgTransparency = 0 },
		["Crimson Velvet"]     = { accentHex = "#FF2E54", bgTransparency = 0 },
	}

	local function makeOptionRow(group, labelText, options, key, order, customLabelFn)
		local row = Instance.new("Frame")
		row.LayoutOrder = order
		row.Size = UDim2.new(1, 0, 0, 0)
		row.AutomaticSize = Enum.AutomaticSize.Y
		row.BackgroundTransparency = 1
		row.Parent = group
		Components.listLayout(row, Enum.FillDirection.Vertical, 8)

		local lbl = Components.label(row, labelText, 14, "Medium", Theme.Colors.TextPrimary)
		lbl.Size = UDim2.new(1, 0, 0, 20)

		local wrap = Instance.new("Frame")
		wrap.Size = UDim2.new(1, 0, 0, 0)
		wrap.AutomaticSize = Enum.AutomaticSize.Y
		wrap.BackgroundTransparency = 1
		wrap.Parent = row
		if key == "themePreset" then
			local grid = Instance.new("UIGridLayout")
			grid.CellSize = UDim2.fromOffset(172, 34)
			grid.CellPadding = UDim2.fromOffset(8, 8)
			grid.SortOrder = Enum.SortOrder.LayoutOrder
			grid.Parent = wrap
		else
			Components.listLayout(wrap, Enum.FillDirection.Horizontal, 8)
			wrap:FindFirstChildOfClass("UIListLayout").Wraps = true
		end

		local ui = Player.data.uiSettings
		local chips = {}
		for idx, opt in ipairs(options) do
			local selected = tostring(ui[key]) == tostring(opt)
			local chip, chipLabel = Components.pillChip(
				wrap,
				customLabelFn and customLabelFn(opt) or tostring(opt),
				selected,
				function()
					if isSyncing then return end
					ui[key] = opt
					if key == "themePreset" and PRESET_META[opt] then
						ui.accentHex = PRESET_META[opt].accentHex
						ui.bgTransparency = PRESET_META[opt].bgTransparency
					end
					applyAndBroadcast()
				end
			)
			table.insert(chips, { button = chip, label = chipLabel, value = opt })
			chip.LayoutOrder = idx
			if key ~= "themePreset" then
				chip.Size = UDim2.fromOffset(0, 32)
			end
		end
		table.insert(controlSyncs, function()
			isSyncing = true
			for _, record in ipairs(chips) do
				local active = tostring(ui[key]) == tostring(record.value)
			Components.setChipSelected(record.button, active)
			if record.label then
				record.label.TextColor3 = active and Theme.Colors.PillActiveText or Theme.Colors.TextPrimary
			end
			end
			isSyncing = false
		end)
	end

	local rebuild

	rebuild = function()
		for _, c in ipairs(catBar:GetChildren()) do
			if c:IsA("TextButton") then c:Destroy() end
		end
		for idx, cat in ipairs({
			{ id = "all", label = "All" },
			{ id = "appearance", label = "Appearance" },
			{ id = "motion", label = "Motion & Notch" },
			{ id = "audio", label = "Audio & Cache" },
			{ id = "controls", label = "Controls" },
		}) do
			local cBtn = Components.pillChip(catBar, cat.label, activeCat == cat.id, function()
				activeCat = cat.id
				rebuild()
			end)
			cBtn.LayoutOrder = idx
			cBtn.Size = UDim2.fromOffset(0, 28)
		end

		table.clear(controlSyncs)
		for _, c in ipairs(body:GetChildren()) do
			if not c:IsA("UIListLayout") then
				c:Destroy()
			end
		end

		local ui = Player.data.uiSettings

		if activeCat == "all" or activeCat == "appearance" then
		-- 1. Theme & Colors
		local gTheme = createGroup("Theme & Accent", 1, "settings")
		makeOptionRow(
			gTheme,
			"Theme Preset",
			{ "YouTube Music Dark", "AMOLED Pure Black", "Midnight Slate", "Crimson Velvet", "Custom" },
			"themePreset",
			1
		)

		local swatchRow = Instance.new("Frame")
		swatchRow.LayoutOrder = 2
		swatchRow.Size = UDim2.new(1, 0, 0, 38)
		swatchRow.BackgroundTransparency = 1
		swatchRow.Parent = gTheme
		Components.listLayout(swatchRow, Enum.FillDirection.Horizontal, 8, Enum.HorizontalAlignment.Left, Enum.VerticalAlignment.Center)

		local accLbl = Components.label(swatchRow, "Accent:", 14, "Medium", Theme.Colors.TextPrimary)
		accLbl.Size = UDim2.fromOffset(62, 24)
		local accentSwatches = {}
		local hexBox

		for i, hex in ipairs(ACCENT_SWATCHES) do
			local sw = Instance.new("TextButton")
			sw.LayoutOrder = i
			sw.Size = UDim2.fromOffset(26, 26)
			sw.BackgroundColor3 = Theme.hexToColor3(hex)
			sw.Text = ""
			sw.AutoButtonColor = false
			sw.Parent = swatchRow
			Components.corner(sw, Theme.Radii.Pill)
			accentSwatches[hex] = sw
			local outline = Components.stroke(sw, Color3.new(1, 1, 1), 1, 2)
			Theme.bind(outline, "Color", function()
				return string.upper(ui.accentHex or "") == hex and Color3.new(1, 1, 1) or Theme.Colors.Divider
			end)
			Theme.bind(outline, "Transparency", function()
				return string.upper(ui.accentHex or "") == hex and 0 or 1
			end)
			sw.MouseButton1Click:Connect(function()
				if isSyncing then return end
				ui.accentHex = hex
				ui.themePreset = "Custom"
				if hexBox then hexBox.Text = hex end
				applyAndBroadcast()
			end)
		end

		hexBox = Instance.new("TextBox")
		hexBox.LayoutOrder = 20
		hexBox.Size = UDim2.fromOffset(88, 28)
		hexBox.BackgroundColor3 = Theme.Colors.BgPrimary
		hexBox.Text = ui.accentHex or "#FF0000"
		hexBox.PlaceholderText = "#FF0000"
		hexBox.TextSize = 12
		hexBox.TextColor3 = Theme.Colors.TextPrimary
		Theme.applyFont(hexBox, "Medium")
		hexBox.Parent = swatchRow
		Components.corner(hexBox, Theme.Radii.MiniThumb)
		hexBox.FocusLost:Connect(function()
			if isSyncing then return end
			ui.accentHex = hexBox.Text
			ui.themePreset = "Custom"
			applyAndBroadcast()
		end)
		table.insert(controlSyncs, function()
			isSyncing = true
			hexBox.Text = ui.accentHex or "#FF0000"
			for hex, sw in pairs(accentSwatches) do
				local chosen = string.upper(ui.accentHex or "") == hex
				local outline = sw:FindFirstChildOfClass("UIStroke")
				if outline then
					outline.Color = chosen and Color3.new(1, 1, 1) or Theme.Colors.Divider
					outline.Transparency = chosen and 0 or 1
				end
			end
			isSyncing = false
		end)

		makeToggle(gTheme, "Adaptive album ambient gradient", "Blend track cover color into Watch screen backdrop", "adaptiveGradient", 3)
		makeSlider(gTheme, "Ambient gradient intensity", "adaptiveIntensity", 0, 1, function(v)
			return string.format("%d%%", math.floor(v * 100))
		end, 4)

		-- 2. Window & Cards
		local gWin = createGroup("Window & Surface", 2, "edit")
		makeSlider(gWin, "Window corner radius", "windowRadius", 0, 22, function(v)
			return string.format("%d px", math.floor(v))
		end, 1)
		makeSlider(gWin, "Card corner radius", "cardRadius", 0, 18, function(v)
			return string.format("%d px", math.floor(v))
		end, 2)
		makeSlider(gWin, "Background glass transparency", "bgTransparency", 0, 0.45, function(v)
			return string.format("%d%%", math.floor(v * 100))
		end, 3)
		makeSlider(gWin, "Border stroke transparency", "strokeTransparency", 0.5, 1.0, function(v)
			return string.format("%d%%", math.floor((1 - v) * 200))
		end, 4)
		makeOptionRow(gWin, "UI Scale", { 0.8, 0.9, 1.0, 1.1, 1.2 }, "uiScale", 5, function(v)
			return string.format("%d%%", math.floor(v * 100 + 0.5))
		end)

		-- 3. Typography & Layout
		local gTyp = createGroup("Typography & Layout", 3, "lyrics")

		local fontRow = Instance.new("Frame")
		fontRow.LayoutOrder = 1
		fontRow.Size = UDim2.new(1, 0, 0, 0)
		fontRow.AutomaticSize = Enum.AutomaticSize.Y
		fontRow.BackgroundTransparency = 1
		fontRow.Parent = gTyp
		Components.listLayout(fontRow, Enum.FillDirection.Vertical, 8)

		local allFonts = Theme.getAvailableFonts()
		local fHeader = Components.label(
			fontRow,
			string.format("Font Family (%d Roblox fonts)", #allFonts),
			13,
			"Medium",
			Theme.Colors.TextPrimary
		)
		fHeader.LayoutOrder = 1
		fHeader.Size = UDim2.new(1, 0, 0, 18)

		local fontScroll = Instance.new("ScrollingFrame")
		fontScroll.LayoutOrder = 2
		fontScroll.Size = UDim2.new(1, 0, 0, 176)
		fontScroll.BackgroundColor3 = Theme.Colors.BgPrimary
		fontScroll.BackgroundTransparency = 0.25
		fontScroll.BorderSizePixel = 0
		fontScroll.ScrollBarThickness = 4
		fontScroll.ScrollBarImageColor3 = Theme.Colors.TextMuted
		fontScroll.ScrollBarImageTransparency = 0.65
		fontScroll.CanvasSize = UDim2.new(0, 0, 0, 0)
		fontScroll.AutomaticCanvasSize = Enum.AutomaticSize.Y
		fontScroll.Parent = fontRow
		Components.corner(fontScroll, Theme.Radii.Card)
		Components.padding(fontScroll, 8, 8, 8, 8)

		local fGrid = Instance.new("UIGridLayout")
		fGrid.CellSize = UDim2.fromOffset(146, 30)
		fGrid.CellPadding = UDim2.fromOffset(6, 6)
		fGrid.SortOrder = Enum.SortOrder.LayoutOrder
		fGrid.Parent = fontScroll

		local fontChips = {}
		for idx, fname in ipairs(allFonts) do
			local active = tostring(ui.fontFamily) == fname
			local chip = Instance.new("TextButton")
			chip.LayoutOrder = idx
			chip.BackgroundColor3 = active and Theme.Colors.PillActiveBg or Theme.Colors.BgElevated
			chip.Text = fname
			chip.Font = Theme.resolveFontEnum(fname, "Medium")
			chip.TextSize = 12
			chip.TextTruncate = Enum.TextTruncate.AtEnd
			chip.TextColor3 = active and Theme.Colors.PillActiveText or Theme.Colors.TextPrimary
			chip.AutoButtonColor = false
			chip.Parent = fontScroll
			Components.corner(chip, Theme.Radii.Chip)
			chip.MouseButton1Click:Connect(function()
				if isSyncing then return end
				ui.fontFamily = fname
				applyAndBroadcast()
			end)
			fontChips[fname] = chip
		end
		table.insert(controlSyncs, function()
			isSyncing = true
			for fname, chip in pairs(fontChips) do
				local active = tostring(ui.fontFamily) == fname
				chip.BackgroundColor3 = active and Theme.Colors.PillActiveBg or Theme.Colors.BgElevated
				chip.TextColor3 = active and Theme.Colors.PillActiveText or Theme.Colors.TextPrimary
			end
			isSyncing = false
		end)

		makeOptionRow(gTyp, "List & Card Density", { "Compact", "Normal", "Comfortable" }, "density", 2)
		end

		if activeCat == "all" or activeCat == "motion" then
		-- 4. Effects & Animations
		local gFx = createGroup("Effects & Animate UI Motion", 4, "play")
		makeOptionRow(gFx, "Animation Speed", { "Instant", "Fast", "Normal", "Slow" }, "animSpeed", 1)
		makeToggle(gFx, "Skeleton shimmer loading", "Animated highlight shimmer on loading placeholders", "shimmerEnabled", 2)
		makeToggle(gFx, "Live equalizer bars", "Animated 3-bar indicator on currently playing rows", "equalizerEnabled", 3)
		makeToggle(gFx, "Card cover hover zoom", "Subtle zoom on artwork when hovering cards", "hoverZoomEnabled", 4)

		-- 5. Notch & Controls
		local gNotch = createGroup("Mini-Player & Feed", 5, "queue")
		makeOptionRow(
			gNotch,
			"Plasticine Notch Mode",
			{ "HoverExpand", "AlwaysCompact", "AlwaysExpanded", "Hidden" },
			"notchMode",
			1
		)

		-- Mini-player Edge Position (Top / Bottom / Left / Right)
		local edgeRow = Instance.new("Frame")
		edgeRow.LayoutOrder = 2
		edgeRow.Size = UDim2.new(1, 0, 0, 56)
		edgeRow.BackgroundTransparency = 1
		edgeRow.Parent = gNotch

		local edgeLbl = Components.label(edgeRow, "Mini-Player Edge Position", 13, "Medium", Theme.Colors.TextPrimary)
		edgeLbl.Size = UDim2.new(1, 0, 0, 18)

		local edgeChips = Instance.new("Frame")
		edgeChips.Position = UDim2.fromOffset(0, 22)
		edgeChips.Size = UDim2.new(1, 0, 0, 32)
		edgeChips.BackgroundTransparency = 1
		edgeChips.Parent = edgeRow
		Components.listLayout(edgeChips, Enum.FillDirection.Horizontal, 8)

		for idx, edge in ipairs({ "Top", "Bottom", "Left", "Right" }) do
			local sel = (Player.data.settings.notchPosition or "Top") == edge
			local c = Components.pillChip(edgeChips, edge, sel, function()
				Player.data.settings.notchPosition = edge
				Storage.saveData(Player.data)
				if callbacks and callbacks.onNotchPosition then
					callbacks.onNotchPosition(edge)
				end
				rebuild()
			end)
			c.LayoutOrder = idx
			c.Size = UDim2.fromOffset(0, 28)
		end

		-- Auto-load Home toggle
		local autoRow = Instance.new("Frame")
		autoRow.LayoutOrder = 3
		autoRow.Size = UDim2.new(1, 0, 0, 40)
		autoRow.BackgroundTransparency = 1
		autoRow.Parent = gNotch

		local autoLbl = Components.label(autoRow, "Auto-load Home feed on scroll", 14, "Medium", Theme.Colors.TextPrimary)
		autoLbl.Size = UDim2.new(1, -70, 0, 20)
		local autoSub = Components.label(autoRow, "When off, click 'Show more' at bottom of Home", 12, "Regular", Theme.Colors.TextSecondary)
		autoSub.Position = UDim2.fromOffset(0, 20)
		autoSub.Size = UDim2.new(1, -70, 0, 16)

		local autoOn = Player.data.settings.autoLoadHome == true
		local autoBtn = Components.pillChip(autoRow, autoOn and "ON" or "OFF", autoOn, function()
			Player.data.settings.autoLoadHome = not (Player.data.settings.autoLoadHome == true)
			Storage.saveData(Player.data)
			rebuild()
		end)
		autoBtn.AnchorPoint = Vector2.new(1, 0.5)
		autoBtn.Position = UDim2.fromScale(1, 0.5)
		autoBtn.Size = UDim2.fromOffset(0, 28)

		local keyRow = Instance.new("Frame")
		keyRow.LayoutOrder = 4
		keyRow.Size = UDim2.new(1, 0, 0, 38)
		keyRow.BackgroundTransparency = 1
		keyRow.Parent = gNotch

		local kLbl = Components.label(keyRow, "Hide / Show Window Keybind", 14, "Medium", Theme.Colors.TextPrimary)
		kLbl.Size = UDim2.new(1, -150, 1, 0)

		local keyBtn = Components.pillChip(keyRow, tostring(ui.toggleKey or "RightShift"), false)
		keyBtn.AnchorPoint = Vector2.new(1, 0.5)
		keyBtn.Position = UDim2.fromScale(1, 0.5)
		keyBtn.Size = UDim2.fromOffset(0, 32)
		keyBtn.MouseButton1Click:Connect(function()
			if capturingKey then
				return
			end
			capturingKey = true
			local txtLbl = keyBtn:FindFirstChildOfClass("TextLabel")
			if txtLbl then
				txtLbl.Text = "Press any key..."
			end
			if keyCaptureConn then
				keyCaptureConn:Disconnect()
			end
			keyCaptureConn = UserInputService.InputBegan:Connect(function(inp, gpe)
				if gpe or inp.UserInputType ~= Enum.UserInputType.Keyboard then
					return
				end
				capturingKey = false
				keyCaptureConn:Disconnect()
				keyCaptureConn = nil
				ui.toggleKey = inp.KeyCode.Name
				applyAndBroadcast()
			end)
		end)

		end

		if activeCat == "all" or activeCat == "controls" then
		-- 6. FPS Mode & Smart Cursor Unlocker
		local gFps = createGroup("FPS Mode & Smart Cursor Unlocker", 6, "settings")
		local fpsRow = Instance.new("Frame")
		fpsRow.LayoutOrder = 1
		fpsRow.Size = UDim2.new(1, 0, 0, 42)
		fpsRow.BackgroundTransparency = 1
		fpsRow.Parent = gFps

		local fpsLbl = Components.label(fpsRow, "FPS Mode (Unlock cursor when UI open)", 14, "Medium", Theme.Colors.TextPrimary)
		fpsLbl.Size = UDim2.new(1, -76, 0, 20)
		local fpsSub = Components.label(fpsRow, "Prevents FPS camera locks from trapping your mouse", 12, "Regular", Theme.Colors.TextSecondary)
		fpsSub.Position = UDim2.fromOffset(0, 20)
		fpsSub.Size = UDim2.new(1, -76, 0, 16)

		local fpsOn = Player.data.settings.fpsMode == true
		local fpsBtn = Components.pillChip(fpsRow, fpsOn and "ON" or "OFF", fpsOn, function()
			Player.data.settings.fpsMode = not (Player.data.settings.fpsMode == true)
			Storage.saveData(Player.data)
			rebuild()
		end)
		fpsBtn.AnchorPoint = Vector2.new(1, 0.5)
		fpsBtn.Position = UDim2.fromScale(1, 0.5)
		fpsBtn.Size = UDim2.fromOffset(0, 28)

		local fpsKeyRow = Instance.new("Frame")
		fpsKeyRow.LayoutOrder = 2
		fpsKeyRow.Size = UDim2.new(1, 0, 0, 38)
		fpsKeyRow.BackgroundTransparency = 1
		fpsKeyRow.Parent = gFps

		local fkLbl = Components.label(fpsKeyRow, "Cursor Unlock Keybind", 14, "Medium", Theme.Colors.TextPrimary)
		fkLbl.Size = UDim2.new(1, -150, 1, 0)

		local fkBtn = Components.pillChip(fpsKeyRow, tostring(Player.data.settings.fpsUnlockKey or "KeypadNine"), false)
		fkBtn.AnchorPoint = Vector2.new(1, 0.5)
		fkBtn.Position = UDim2.fromScale(1, 0.5)
		fkBtn.Size = UDim2.fromOffset(0, 32)
		fkBtn.MouseButton1Click:Connect(function()
			if capturingKey then
				return
			end
			capturingKey = true
			local txtLbl = fkBtn:FindFirstChildOfClass("TextLabel")
			if txtLbl then
				txtLbl.Text = "Press any key..."
			end
			if keyCaptureConn then
				keyCaptureConn:Disconnect()
			end
			keyCaptureConn = UserInputService.InputBegan:Connect(function(inp, gpe)
				if gpe or inp.UserInputType ~= Enum.UserInputType.Keyboard then
					return
				end
				capturingKey = false
				keyCaptureConn:Disconnect()
				keyCaptureConn = nil
				Player.data.settings.fpsUnlockKey = inp.KeyCode.Name
				Storage.saveData(Player.data)
				rebuild()
			end)
		end)

		end

		if activeCat == "all" or activeCat == "audio" then
		-- 7. Audio & Privacy / Telemetry
		local gAudio = createGroup("Audio & Telemetry", 7, "music")
		local shareRow = Instance.new("Frame")
		shareRow.LayoutOrder = 1
		shareRow.Size = UDim2.new(1, 0, 0, 42)
		shareRow.BackgroundTransparency = 1
		shareRow.Parent = gAudio
		local shareLbl = Components.label(shareRow, "Share anonymous global telemetry", 14, "Medium", Theme.Colors.TextPrimary)
		shareLbl.Size = UDim2.new(1, -76, 0, 20)
		local shareSub = Components.label(shareRow, "Contributes plays/likes to Community Favorites", 12, "Regular", Theme.Colors.TextSecondary)
		shareSub.Position = UDim2.fromOffset(0, 20)
		shareSub.Size = UDim2.new(1, -76, 0, 16)
		local shareOn = Player.data.settings.shareTelemetry ~= false
		local shareBtn = Components.pillChip(shareRow, shareOn and "ON" or "OFF", shareOn, function()
			Player.data.settings.shareTelemetry = not (Player.data.settings.shareTelemetry ~= false)
			Storage.saveData(Player.data)
			rebuild()
		end)
		shareBtn.AnchorPoint = Vector2.new(1, 0.5)
		shareBtn.Position = UDim2.fromScale(1, 0.5)
		shareBtn.Size = UDim2.fromOffset(0, 28)

		local privBtns = Instance.new("Frame")
		privBtns.LayoutOrder = 2
		privBtns.Size = UDim2.new(1, 0, 0, 34)
		privBtns.BackgroundTransparency = 1
		privBtns.Parent = gAudio
		Components.listLayout(privBtns, Enum.FillDirection.Horizontal, 10)
		Components.pillChip(privBtns, "Clear Search History", false, function()
			Player.data.searchHistory = {}
			Storage.saveData(Player.data)
			Player.toast("Search history cleared")
		end).Size = UDim2.fromOffset(0, 28)
		Components.pillChip(privBtns, "Clear Play History", false, function()
			Player.data.history = {}
			Storage.saveData(Player.data)
			Player.toast("Listening history cleared")
		end).Size = UDim2.fromOffset(0, 28)

		-- 8. Cache Manager (Visual Storage Card + Track Cards)
		local gCache = createGroup("Cache Manager", 8, "download")
		local stats = Player.getCacheStats()
		local usedMB = stats.totalBytes / (1024 * 1024)
		local limitMB = stats.limitMB
		local limitStr = limitMB <= 0 and "Unlimited" or (limitMB >= 1024 and string.format("%.1f GB", limitMB / 1024) or string.format("%d MB", limitMB))

		local summaryCard = Instance.new("Frame")
		summaryCard.LayoutOrder = 1
		summaryCard.Size = UDim2.new(1, 0, 0, 68)
		summaryCard.BackgroundColor3 = Theme.Colors.BgPrimary
		summaryCard.BackgroundTransparency = 0.25
		summaryCard.Parent = gCache
		Components.corner(summaryCard, Theme.Radii.Card)
		Components.padding(summaryCard, 12, 14, 12, 14)

		local bigUsed = Components.label(summaryCard, string.format("%.2f MB", usedMB), 20, "Bold", Theme.Colors.TextPrimary)
		bigUsed.Size = UDim2.new(0.6, 0, 0, 24)

		local badge = Components.label(
			summaryCard,
			string.format("Limit: %s  •  %d tracks", limitStr, #stats.items),
			12,
			"Medium",
			Theme.Colors.TextSecondary
		)
		badge.AnchorPoint = Vector2.new(1, 0)
		badge.Position = UDim2.fromScale(1, 0)
		badge.Size = UDim2.new(0.45, 0, 0, 22)
		badge.TextXAlignment = Enum.TextXAlignment.Right

		local barBg = Instance.new("Frame")
		barBg.AnchorPoint = Vector2.new(0, 1)
		barBg.Position = UDim2.fromScale(0, 1)
		barBg.Size = UDim2.new(1, 0, 0, 8)
		barBg.BackgroundColor3 = Theme.Colors.BgElevated
		barBg.ClipsDescendants = true
		barBg.Parent = summaryCard
		Components.corner(barBg, Theme.Radii.Pill)
		Components.listLayout(barBg, Enum.FillDirection.Horizontal, 0)
		local musicBytes = tonumber(stats.musicBytes) or 0
		local videoBytes = tonumber(stats.videoBytes) or 0
		local coverBytes = tonumber(stats.thumbnailBytes) or 0
		local cacheBytes = tonumber(stats.cacheBytes) or 0
		local usedBytes = musicBytes + videoBytes + coverBytes + cacheBytes
		local capacity = limitMB > 0 and limitMB * 1024 * 1024 or math.max(usedBytes, 1)
		local denominator = math.max(capacity, usedBytes, 1)
		local parts = {
			{ label = "Audio", bytes = musicBytes, color = Theme.Colors.AccentRed },
			{ label = "Video", bytes = videoBytes, color = Color3.fromRGB(90, 156, 235) },
			{ label = "Artwork", bytes = coverBytes, color = Color3.fromRGB(227, 177, 82) },
			{ label = "Cache", bytes = cacheBytes, color = Color3.fromRGB(130, 170, 143) },
		}
		local usedRatio = 0
		for idx, part in ipairs(parts) do
			local width = math.clamp(part.bytes / denominator, 0, 1)
			usedRatio += width
			local segment = Instance.new("Frame")
			segment.LayoutOrder = idx
			segment.Size = UDim2.new(width, 0, 1, 0)
			segment.BackgroundColor3 = part.color
			segment.BorderSizePixel = 0
			segment.Parent = barBg
			if part.label == "Audio" then Theme.bind(segment, "BackgroundColor3", function() return Theme.Colors.AccentRed end) end
		end
		local freeBytes = limitMB > 0 and math.max(0, capacity - usedBytes) or 0
		local freeSegment = Instance.new("Frame")
		freeSegment.LayoutOrder = #parts + 1
		freeSegment.Size = UDim2.new(math.max(0, 1 - usedRatio), 0, 1, 0)
		freeSegment.BackgroundColor3 = Theme.Colors.BgElevated
		freeSegment.BorderSizePixel = 0
		freeSegment.Parent = barBg

		local legend = Instance.new("Frame")
		legend.LayoutOrder = 2
		legend.Size = UDim2.new(1, 0, 0, 30)
		legend.BackgroundTransparency = 1
		legend.Parent = gCache
		Components.listLayout(legend, Enum.FillDirection.Horizontal, 10, Enum.HorizontalAlignment.Left, Enum.VerticalAlignment.Center)
		local function addLegend(labelText, bytes, color, unlimited)
			local entry = Instance.new("Frame")
			entry.Size = UDim2.fromOffset(0, 22)
			entry.AutomaticSize = Enum.AutomaticSize.X
			entry.BackgroundTransparency = 1
			entry.Parent = legend
			local dot = Instance.new("Frame")
			dot.AnchorPoint = Vector2.new(0, 0.5)
			dot.Position = UDim2.new(0, 0, 0.5, 0)
			dot.Size = UDim2.fromOffset(7, 7)
			dot.BackgroundColor3 = color
			dot.BorderSizePixel = 0
			dot.Parent = entry
			if labelText == "Audio" then Theme.bind(dot, "BackgroundColor3", function() return Theme.Colors.AccentRed end) end
			Components.corner(dot, Theme.Radii.Pill)
			local percent = denominator > 0 and math.floor(bytes / denominator * 100 + 0.5) or 0
			local label = Components.label(entry, string.format("%s %d%%", labelText, percent), 10, "Medium", Theme.Colors.TextSecondary)
			label.Position = UDim2.fromOffset(12, 0)
			label.Size = UDim2.new(0, 82, 1, 0)
			if unlimited then label.Text = "Free unlimited" end
		end
		addLegend("Audio", musicBytes, Theme.Colors.AccentRed, false)
		addLegend("Video", videoBytes, Color3.fromRGB(90, 156, 235), false)
		addLegend("Artwork", coverBytes, Color3.fromRGB(227, 177, 82), false)
		addLegend("Cache", cacheBytes, Color3.fromRGB(130, 170, 143), false)
		addLegend("Free", freeBytes, Theme.Colors.BgElevated, limitMB <= 0)

		local sortRow = Instance.new("Frame")
		sortRow.LayoutOrder = 3
		sortRow.Size = UDim2.new(1, 0, 0, 30)
		sortRow.BackgroundTransparency = 1
		sortRow.Parent = gCache
		Components.listLayout(sortRow, Enum.FillDirection.Horizontal, 8)
		local sizeSort = Components.pillChip(sortRow, "Size ↓", cacheSortMode == "size", function()
			cacheSortMode = "size"
			rebuild()
		end)
		sizeSort.Size = UDim2.fromOffset(78, 28)
		local recentSort = Components.pillChip(sortRow, "Recent", cacheSortMode == "recent", function()
			cacheSortMode = "recent"
			rebuild()
		end)
		recentSort.Size = UDim2.fromOffset(82, 28)

		local limitRow = Instance.new("Frame")
		limitRow.LayoutOrder = 4
		limitRow.Size = UDim2.new(1, 0, 0, 34)
		limitRow.BackgroundTransparency = 1
		limitRow.Parent = gCache
		Components.listLayout(limitRow, Enum.FillDirection.Horizontal, 6)

		for idx, preset in ipairs({
			{ mb = 50, label = "50 MB" },
			{ mb = 100, label = "100 MB" },
			{ mb = 500, label = "500 MB" },
			{ mb = 1024, label = "1 GB" },
			{ mb = 10240, label = "10 GB" },
			{ mb = -1, label = "Unlimited" },
		}) do
			local c = Components.pillChip(limitRow, preset.label, limitMB == preset.mb, function()
				Player.data.settings.cacheLimitMB = preset.mb
				Storage.saveData(Player.data)
				Player.enforceCacheLimit()
				rebuild()
			end)
			c.LayoutOrder = idx
			c.Size = UDim2.fromOffset(0, 28)
		end

		local customRow = Instance.new("Frame")
		customRow.LayoutOrder = 5
		customRow.Size = UDim2.new(1, 0, 0, 34)
		customRow.BackgroundTransparency = 1
		customRow.Parent = gCache

		local customBox = Instance.new("TextBox")
		customBox.Size = UDim2.fromOffset(148, 30)
		customBox.BackgroundColor3 = Theme.Colors.BgPrimary
		customBox.PlaceholderText = "Custom MB (e.g. 2048)"
		customBox.PlaceholderColor3 = Theme.Colors.TextMuted
		customBox.Text = ""
		customBox.TextSize = 12
		customBox.TextColor3 = Theme.Colors.TextPrimary
		Theme.applyFont(customBox, "Regular")
		customBox.Parent = customRow
		Components.corner(customBox, Theme.Radii.Card)
		Components.padding(customBox, 0, 10, 0, 10)

		local applyCustom = Components.pillChip(customRow, "Apply", false, function()
			local n = tonumber(customBox.Text)
			if n and n >= 10 then
				Player.data.settings.cacheLimitMB = math.floor(n)
				Storage.saveData(Player.data)
				Player.enforceCacheLimit()
				rebuild()
			end
		end)
		applyCustom.Position = UDim2.fromOffset(156, 0)
		applyCustom.Size = UDim2.fromOffset(0, 30)

		local cacheItems = table.clone(stats.items)
		if cacheSortMode == "size" then
			table.sort(cacheItems, function(a, b) return a.bytes > b.bytes end)
		else
			table.sort(cacheItems, function(a, b) return a.lastPlayedAt > b.lastPlayedAt end)
		end
		for idx, item in ipairs(cacheItems) do
			if idx > 15 then
				break
			end
			local cRow = Instance.new("Frame")
			cRow.LayoutOrder = 5 + idx
			cRow.Size = UDim2.new(1, 0, 0, 48)
			cRow.BackgroundColor3 = Theme.Colors.BgPrimary
			cRow.BackgroundTransparency = 0.35
			cRow.Parent = gCache
			Components.corner(cRow, Theme.Radii.Card)
			Components.padding(cRow, 6, 10, 6, 10)
			local playHit = Instance.new("TextButton")
			playHit.Name = "PlayCachedTrack"
			playHit.Size = UDim2.fromScale(1, 1)
			playHit.BackgroundTransparency = 1
			playHit.Text = ""
			playHit.AutoButtonColor = false
			playHit.ZIndex = 1
			playHit.Parent = cRow
			playHit.MouseButton1Click:Connect(function()
				Player.playTrack({ id = item.id, title = item.title, artist = item.artist, thumbnail = nil })
			end)
			cRow.MouseEnter:Connect(function()
				Components.tween(cRow, Theme.Tweens.Fast, { BackgroundTransparency = 0.14 })
			end)
			cRow.MouseLeave:Connect(function()
				Components.tween(cRow, Theme.Tweens.Fast, { BackgroundTransparency = 0.35 })
			end)

			local thumb = Instance.new("ImageLabel")
			thumb.Size = UDim2.fromOffset(36, 36)
			thumb.BackgroundColor3 = Theme.Colors.BgCard
			thumb.ScaleType = Enum.ScaleType.Crop
			thumb.Parent = cRow
			Components.corner(thumb, Theme.Radii.MiniThumb)
			Player.loadThumb(item.id, nil, thumb)

			local cTitle = Components.label(cRow, item.title, 13, "SemiBold", Theme.Colors.TextPrimary)
			cTitle.Position = UDim2.fromOffset(46, 2)
			cTitle.Size = UDim2.new(1, -144, 0, 18)

			local cArt = Components.label(cRow, item.artist, 11, "Regular", Theme.Colors.TextSecondary)
			cArt.Position = UDim2.fromOffset(46, 20)
			cArt.Size = UDim2.new(1, -144, 0, 14)
			local formatBadge = Components.label(cRow, string.upper(item.format or "MP3"), 9, "Bold", Theme.Colors.TextMuted)
			formatBadge.AnchorPoint = Vector2.new(1, 0.5)
			formatBadge.Position = UDim2.new(1, -100, 0.5, 0)
			formatBadge.Size = UDim2.fromOffset(30, 20)
			formatBadge.BackgroundColor3 = Theme.Colors.BgElevated
			formatBadge.TextXAlignment = Enum.TextXAlignment.Center
			Components.corner(formatBadge, Theme.Radii.Pill)

			local szStr = item.bytes >= 1048576 and string.format("%.2f MB", item.bytes / 1048576) or string.format("%d KB", math.floor(item.bytes / 1024))
			local szBadge = Components.label(cRow, szStr, 11, "Bold", Theme.Colors.TextPrimary)
			szBadge.AnchorPoint = Vector2.new(1, 0.5)
			szBadge.Position = UDim2.new(1, -34, 0.5, 0)
			szBadge.Size = UDim2.fromOffset(62, 22)
			szBadge.BackgroundColor3 = Theme.Colors.BgElevated
			szBadge.BackgroundTransparency = 0.2
			szBadge.TextXAlignment = Enum.TextXAlignment.Center
			Components.corner(szBadge, Theme.Radii.Pill)

			local delIc = Components.iconButton(cRow, "delete", 28, 16, function()
				Player.deleteCachedTrack(item.id)
				rebuild()
			end, Theme.Colors.AccentRed)
			delIc.AnchorPoint = Vector2.new(1, 0.5)
			delIc.Position = UDim2.fromScale(1, 0.5)
			delIc.ZIndex = 5
			delIc.MouseEnter:Connect(function() Components.tween(delIc, Theme.Tweens.Fast, { BackgroundTransparency = 0.05 }) end)
			delIc.MouseLeave:Connect(function() Components.tween(delIc, Theme.Tweens.Fast, { BackgroundTransparency = 1 }) end)
		end

		end

		local footer = Instance.new("Frame")
		footer.LayoutOrder = 9
		footer.Size = UDim2.new(1, 0, 0, 42)
		footer.BackgroundTransparency = 1
		footer.Parent = body
		Components.listLayout(footer, Enum.FillDirection.Horizontal, 12)

		Components.pillChip(footer, "Reset Visual Defaults", false, function()
			local defaults = Storage.getDefaultUISettings()
			local settings = Player.data.uiSettings
			for key in pairs(settings) do if defaults[key] == nil then settings[key] = nil end end
			for key, value in pairs(defaults) do settings[key] = value end
			applyAndBroadcast()
			syncControls()
			Player.toast("Reset settings to defaults")
		end)
		local clearButton, clearLabel = Components.pillChip(footer, "Clear All Cache", false, nil)
		clearButton.MouseButton1Click:Connect(function()
			if clearConfirmRevision > 0 then
				clearConfirmRevision = 0
				clearButton.Active = false
				Player.clearCache()
				scheduleSave(0)
				rebuild()
				return
			end
			clearConfirmRevision = 1
			clearLabel.Text = "Confirm clear?"
			clearButton.BackgroundColor3 = Theme.Colors.AccentRed
			local revision = clearConfirmRevision
			task.delay(4, function()
				if clearConfirmRevision == revision and clearButton.Parent then
					clearConfirmRevision = 0
					clearLabel.Text = "Clear All Cache"
					clearButton.BackgroundColor3 = Theme.Colors.SurfaceActive
				end
			end)
		end)
	end

	Player.on("theme", function()
		if scroll.Visible and not isDraggingSlider then
			Theme.refreshBindings()
			syncControls()
		end
	end)

	Player.on("cache", function()
		if not scroll.Visible or isDraggingSlider or cacheRefreshScheduled then return end
		cacheRefreshScheduled = true
		task.delay(0.15, function()
			cacheRefreshScheduled = false
			if not scroll.Parent or not scroll.Visible or isDraggingSlider then return end
			local previousCanvasPosition = scroll.CanvasPosition
			rebuild()
			task.defer(function()
				if scroll.Parent then scroll.CanvasPosition = previousCanvasPosition end
			end)
		end)
	end)

	rebuild()

	return {
		frame = scroll,
		refresh = rebuild,
	}
end

return SettingsView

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
	local preferredExpanded = expanded
	local compactByWidth = false

	local bar = Instance.new("Frame")
	bar.Name = "Sidebar"
	bar.Size = UDim2.new(0, expanded and Theme.Layout.SidebarExpanded or Theme.Layout.SidebarCollapsed, 1, 0)
	local baseBgT = math.clamp(tonumber(Theme.Settings.bgTransparency) or 0, 0, 0.5)
	bar.BackgroundColor3 = Theme.Colors.BgSidebar
	bar.BackgroundTransparency = baseBgT > 0 and math.clamp(baseBgT + 0.04, 0, 0.55) or 0
	bar.BorderSizePixel = 0
	bar.ClipsDescendants = true
	bar.Parent = parent

	local rightBorder = Instance.new("Frame")
	rightBorder.AnchorPoint = Vector2.new(1, 0)
	rightBorder.Position = UDim2.fromScale(1, 0)
	rightBorder.Size = UDim2.new(0, 1, 1, 0)
	rightBorder.BackgroundColor3 = Theme.Colors.Divider
	rightBorder.BackgroundTransparency = Theme.Settings.strokeTransparency or 0.88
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
	scroll.ZIndex = 2
	scroll.Parent = bar
	Components.padding(scroll, 12, 10, Theme.Layout.BottomScrollPad, 10)
	Components.listLayout(scroll, Enum.FillDirection.Vertical, 4)

	local navButtons = {}
	local textLabels = {}
	local expandedOnlyNodes = {}

	-- Gliding active selection pill (Animate UI spring.selection / spring.highlight)
	local activePill = Instance.new("Frame")
	activePill.Name = "ActiveNavPill"
	activePill.Size = UDim2.new(1, -20, 0, Theme.Layout.SidebarItemHeight)
	activePill.Position = UDim2.fromOffset(10, 12)
	activePill.BackgroundColor3 = Theme.Colors.SurfaceHover
	activePill.BackgroundTransparency = 0.87
	activePill.BorderSizePixel = 0
	activePill.ZIndex = 1
	activePill.Visible = false
	activePill.Parent = bar
	Components.corner(activePill, Theme.Radii.Card)

	local activeAccent = Instance.new("Frame")
	activeAccent.AnchorPoint = Vector2.new(0, 0.5)
	activeAccent.Position = UDim2.new(0, 0, 0.5, 0)
	activeAccent.Size = UDim2.fromOffset(3, 20)
	activeAccent.BackgroundColor3 = Theme.Colors.AccentRed
	activeAccent.BorderSizePixel = 0
	activeAccent.ZIndex = 2
	activeAccent.Parent = activePill
	Components.corner(activeAccent, Theme.Radii.Pill)

	local activePillTarget = nil
	local function syncActivePill(instant)
		if not activePillTarget or not activePillTarget.Parent then
			activePill.Visible = false
			return
		end
		local relY = activePillTarget.AbsolutePosition.Y - bar.AbsolutePosition.Y
		local targetPos = UDim2.fromOffset(10, relY)
		activePill.Visible = true
		if instant then
			activePill.Position = targetPos
		else
			Components.tween(activePill, Theme.Tweens.Smooth, { Position = targetPos })
		end
	end
	scroll:GetPropertyChangedSignal("CanvasPosition"):Connect(function()
		syncActivePill(true)
	end)

	local function createNavItem(id, label, iconName, order)
		local btn = Instance.new("TextButton")
		btn.LayoutOrder = order
		btn.Size = UDim2.new(1, 0, 0, Theme.Layout.SidebarItemHeight)
		btn.BackgroundColor3 = Theme.Colors.SurfaceHover
		btn.BackgroundTransparency = 1
		btn.Text = ""
		btn.AutoButtonColor = false
		btn.ZIndex = 2
		btn.Parent = scroll
		Components.corner(btn, Theme.Radii.Card)
		if Components.attachPress then
			Components.attachPress(btn, 0.96)
		end

		local icon = Instance.new("ImageLabel")
		icon.AnchorPoint = Vector2.new(0, 0.5)
		icon.Position = UDim2.new(0, 14, 0.5, 0)
		icon.Size = UDim2.fromOffset(22, 22)
		icon.BackgroundTransparency = 1
		icon.Parent = btn
		Icons.apply(icon, iconName, Theme.Colors.TextPrimary)

		local txt = Components.label(btn, label, 15, "Medium", Theme.Colors.TextPrimary)
		txt.Position = UDim2.fromOffset(52, 0)
		txt.Size = UDim2.new(1, -60, 1, 0)
		txt.Visible = expanded
		txt.TextTransparency = expanded and 0 or 1
		table.insert(textLabels, txt)

		btn.MouseEnter:Connect(function()
			if navButtons[id].active then
				return
			end
			Components.tween(btn, Theme.Tweens.Fast, { BackgroundTransparency = 0.92 })
		end)
		btn.MouseLeave:Connect(function()
			if navButtons[id].active then
				return
			end
			Components.tween(btn, Theme.Tweens.Fast, { BackgroundTransparency = 1 })
		end)
		btn.MouseButton1Click:Connect(function()
			if callbacks.onNavigate then
				callbacks.onNavigate(id)
			end
		end)

		navButtons[id] = { btn = btn, txt = txt, icon = icon, active = false }
		return btn
	end

	createNavItem("home", "Home", "home", 1)
	createNavItem("explore", "Explore", "explore", 2)
	createNavItem("library", "Library", "library", 3)
	createNavItem("imports", "Imports", "playlist_add", 4)
	createNavItem("audio", "AudioService", "volume_high", 5)
	createNavItem("settings", "Settings", "settings", 6)

	-- Divider
	local div = Instance.new("Frame")
	div.LayoutOrder = 7
	div.Size = UDim2.new(1, 0, 0, 1)
	div.BackgroundColor3 = Theme.Colors.Divider
	div.BackgroundTransparency = 0.88
	div.BorderSizePixel = 0
	div.Visible = expanded
	div.Parent = scroll
	table.insert(expandedOnlyNodes, div)

	-- New Playlist button
	local newPlBtn = Instance.new("TextButton")
	newPlBtn.LayoutOrder = 8
	newPlBtn.Size = UDim2.new(1, 0, 0, 38)
	newPlBtn.BackgroundColor3 = Theme.Colors.SurfaceHover
	newPlBtn.BackgroundTransparency = 0.9
	newPlBtn.Text = ""
	newPlBtn.AutoButtonColor = false
	newPlBtn.Visible = expanded
	newPlBtn.Parent = scroll
	Components.corner(newPlBtn, Theme.Radii.Pill)
	if Components.attachPress then
		Components.attachPress(newPlBtn, 0.96)
	end
	table.insert(expandedOnlyNodes, newPlBtn)

	local plusImg = Instance.new("ImageLabel")
	plusImg.AnchorPoint = Vector2.new(0, 0.5)
	plusImg.Position = UDim2.new(0, 16, 0.5, 0)
	plusImg.Size = UDim2.fromOffset(18, 18)
	plusImg.BackgroundTransparency = 1
	plusImg.Parent = newPlBtn
	Icons.apply(plusImg, "plus", Theme.Colors.TextPrimary)

	local plusLbl = Components.label(newPlBtn, "New playlist", 14, "Medium", Theme.Colors.TextPrimary)
	plusLbl.Position = UDim2.fromOffset(42, 0)
	plusLbl.Size = UDim2.new(1, -50, 1, 0)

	newPlBtn.MouseEnter:Connect(function()
		Components.tween(newPlBtn, Theme.Tweens.Fast, { BackgroundTransparency = 0.82 })
	end)
	newPlBtn.MouseLeave:Connect(function()
		Components.tween(newPlBtn, Theme.Tweens.Fast, { BackgroundTransparency = 0.9 })
	end)
	newPlBtn.MouseButton1Click:Connect(function()
		if callbacks.onNewPlaylist then
			callbacks.onNewPlaylist()
		end
	end)

	local playlistContainer = Instance.new("Frame")
	playlistContainer.LayoutOrder = 9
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

		local likedCount = #Player.getLikedList()
		local likedBtn = Instance.new("TextButton")
		likedBtn.Size = UDim2.new(1, 0, 0, 48)
		likedBtn.BackgroundColor3 = Theme.Colors.SurfaceHover
		likedBtn.BackgroundTransparency = 1
		likedBtn.Text = ""
		likedBtn.AutoButtonColor = false
		likedBtn.Parent = playlistContainer
		Components.corner(likedBtn, Theme.Radii.Card)

		local lBadge = Instance.new("Frame")
		lBadge.AnchorPoint = Vector2.new(0, 0.5)
		lBadge.Position = UDim2.new(0, 8, 0.5, 0)
		lBadge.Size = UDim2.fromOffset(26, 26)
		lBadge.BackgroundColor3 = Theme.Colors.BgElevated
		lBadge.BorderSizePixel = 0
		lBadge.Parent = likedBtn
		Components.corner(lBadge, Theme.Radii.MiniThumb)

		local lThumb = Instance.new("ImageLabel")
		lThumb.AnchorPoint = Vector2.new(0.5, 0.5)
		lThumb.Position = UDim2.fromScale(0.5, 0.5)
		lThumb.Size = UDim2.fromOffset(15, 15)
		lThumb.BackgroundTransparency = 1
		lThumb.Parent = lBadge
		Icons.apply(lThumb, "thumb_up", Theme.Colors.TextPrimary)

		local lTitle = Components.label(likedBtn, "Liked Music", 14, "Medium", Theme.Colors.TextPrimary)
		lTitle.Position = UDim2.fromOffset(42, 6)
		lTitle.Size = UDim2.new(1, -48, 0, 18)

		local lSub = Components.label(
			likedBtn,
			string.format("%d %s", likedCount, likedCount == 1 and "track" or "tracks"),
			11,
			"Regular",
			Theme.Colors.TextMuted
		)
		lSub.Position = UDim2.fromOffset(42, 24)
		lSub.Size = UDim2.new(1, -48, 0, 16)

		likedBtn.MouseEnter:Connect(function()
			Components.tween(likedBtn, Theme.Tweens.Fast, { BackgroundTransparency = 0.92 })
		end)
		likedBtn.MouseLeave:Connect(function()
			Components.tween(likedBtn, Theme.Tweens.Fast, { BackgroundTransparency = 1 })
		end)
		likedBtn.MouseButton1Click:Connect(function()
			if callbacks.onOpenLiked then
				callbacks.onOpenLiked()
			end
		end)

		for idx, pl in ipairs(Player.data.playlists or {}) do
			local pb = Instance.new("TextButton")
			pb.Size = UDim2.new(1, 0, 0, 44)
			pb.BackgroundColor3 = Theme.Colors.SurfaceHover
			pb.BackgroundTransparency = 1
			pb.Text = ""
			pb.AutoButtonColor = false
			pb.Parent = playlistContainer
			Components.corner(pb, Theme.Radii.Card)

			local pTitle = Components.label(pb, pl.name or "Playlist", 13, "Medium", Theme.Colors.TextPrimary)
			pTitle.Position = UDim2.fromOffset(12, 4)
			pTitle.Size = UDim2.new(1, -20, 0, 18)

			local count = #(pl.tracks or {})
			local pSub = Components.label(
				pb,
				string.format("%d %s", count, count == 1 and "track" or "tracks"),
				11,
				"Regular",
				Theme.Colors.TextMuted
			)
			pSub.Position = UDim2.fromOffset(12, 22)
			pSub.Size = UDim2.new(1, -20, 0, 16)

			pb.MouseEnter:Connect(function()
				Components.tween(pb, Theme.Tweens.Fast, { BackgroundTransparency = 0.92 })
			end)
			pb.MouseLeave:Connect(function()
				Components.tween(pb, Theme.Tweens.Fast, { BackgroundTransparency = 1 })
			end)
			pb.MouseButton1Click:Connect(function()
				if callbacks.onOpenPlaylist then
					callbacks.onOpenPlaylist(idx, pl)
				end
			end)
		end
	end

	refreshPlaylists()
	Player.on("library", refreshPlaylists)

	local function setActive(id)
		for key, item in pairs(navButtons) do
			local on = key == id
			item.active = on
			Components.tween(item.btn, Theme.Tweens.Fast, {
				BackgroundTransparency = 1,
			})
			item.txt.TextColor3 = on and Theme.Colors.TextPrimary or Theme.Colors.TextSecondary
			item.icon.ImageColor3 = on and Theme.Colors.TextPrimary or Theme.Colors.TextSecondary
			if on then
				local wasVisible = activePill.Visible
				activePillTarget = item.btn
				task.defer(function()
					syncActivePill(not wasVisible)
				end)
			end
		end
	end

	local function setExpanded(want, persist)
		if persist then
			preferredExpanded = want
			Player.data.settings.sidebarExpanded = preferredExpanded
			Storage.saveData(Player.data)
		end
		if expanded == want then return end
		expanded = want
		local targetW = expanded and Theme.Layout.SidebarExpanded or Theme.Layout.SidebarCollapsed
		if expanded then
			for _, lbl in ipairs(textLabels) do
				lbl.Visible = true
				lbl.TextTransparency = 1
				Components.tween(lbl, Theme.Tweens.Fast, { TextTransparency = 0 })
			end
			for _, node in ipairs(expandedOnlyNodes) do
				node.Visible = true
			end
			Components.tween(bar, Theme.Tweens.Smooth, { Size = UDim2.new(0, targetW, 1, 0) })
			task.delay(0.05, function() syncActivePill(false) end)
		else
			local fadeOut = TweenInfo.new(0.14, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
			for _, lbl in ipairs(textLabels) do
				Components.tween(lbl, fadeOut, { TextTransparency = 1 })
			end
			for _, node in ipairs(expandedOnlyNodes) do
				node.Visible = false
			end
			local tw = Components.tween(bar, Theme.Tweens.Smooth, { Size = UDim2.new(0, targetW, 1, 0) })
			tw.Completed:Connect(function()
				if not expanded then
					for _, lbl in ipairs(textLabels) do
						lbl.Visible = false
					end
				end
				syncActivePill(true)
			end)
		end

		if callbacks.onResize then
			callbacks.onResize(targetW)
		end
	end

	local function toggle()
		setExpanded(not expanded, true)
	end

	local function applyResponsive(windowWidth)
		compactByWidth = windowWidth < 780
		setExpanded(compactByWidth and false or preferredExpanded, false)
	end

	return {
		frame = bar,
		setActive = setActive,
		toggle = toggle,
		applyResponsive = applyResponsive,
		getWidth = function()
			return expanded and Theme.Layout.SidebarExpanded or Theme.Layout.SidebarCollapsed
		end,
		refreshPlaylists = refreshPlaylists,
		applyTheme = function()
			local baseBgT = math.clamp(tonumber(Theme.Settings.bgTransparency) or 0, 0, 0.5)
			bar.BackgroundColor3 = Theme.Colors.BgSidebar
			bar.BackgroundTransparency = baseBgT > 0 and math.clamp(baseBgT + 0.04, 0, 0.55) or 0
			rightBorder.BackgroundColor3 = Theme.Colors.Divider
			rightBorder.BackgroundTransparency = Theme.Settings.strokeTransparency or 0.88
			for _, item in pairs(navButtons) do
				Theme.applyFont(item.txt, "Medium")
				item.txt.TextColor3 = item.active and Theme.Colors.TextPrimary or Theme.Colors.TextSecondary
			end
			Theme.applyFont(plusLbl, "Medium")
			plusLbl.TextColor3 = Theme.Colors.TextPrimary
			refreshPlaylists()
		end,
	}
end

return Sidebar

end

__YTM_MODULES["ui/views/topbar"] = function()
local TweenService = game:GetService("TweenService")

local Theme = require("ui/theme")
local Icons = require("ui/icons")
local Components = require("ui/components")
local Player = require("core/player")

local TopBar = {}

function TopBar.create(parent, callbacks)
	local bar = Instance.new("Frame")
	bar.Name = "TopBar"
	bar.Size = UDim2.new(1, 0, 0, Theme.Layout.TopBarHeight)
	bar.BackgroundColor3 = Theme.Colors.BgPrimary
	bar.BackgroundTransparency = math.clamp(tonumber(Theme.Settings.bgTransparency) or 0, 0, 0.5)
	bar.BorderSizePixel = 0
	bar.ZIndex = 30
	bar.Parent = parent
	local topCorner = Components.corner(bar, Theme.Radii.Window)

	-- Square bottom skirt so TopBar rounds cleanly on top corners and meets Sidebar flush below.
	local bottomSkirt = Instance.new("Frame")
	bottomSkirt.AnchorPoint = Vector2.new(0, 1)
	bottomSkirt.Position = UDim2.fromScale(0, 1)
	bottomSkirt.Size = UDim2.new(1, 0, 0, 22)
	bottomSkirt.BackgroundColor3 = Theme.Colors.BgPrimary
	bottomSkirt.BackgroundTransparency = bar.BackgroundTransparency
	bottomSkirt.BorderSizePixel = 0
	bottomSkirt.ZIndex = 29
	bottomSkirt.Parent = bar

	local bottomDivider = Instance.new("Frame")
	bottomDivider.AnchorPoint = Vector2.new(0, 1)
	bottomDivider.Position = UDim2.fromScale(0, 1)
	bottomDivider.Size = UDim2.new(1, 0, 0, 1)
	bottomDivider.BackgroundColor3 = Theme.Colors.Divider
	bottomDivider.BackgroundTransparency = Theme.Settings.strokeTransparency or 0.88
	bottomDivider.BorderSizePixel = 0
	bottomDivider.ZIndex = 31
	bottomDivider.Parent = bar

	local contentRow = Instance.new("Frame")
	contentRow.Name = "TopBarContent"
	contentRow.Position = UDim2.fromOffset(12, 0)
	contentRow.Size = UDim2.new(1, -24, 1, 0)
	contentRow.BackgroundTransparency = 1
	contentRow.ZIndex = 32
	contentRow.Parent = bar
	local contentLayout = Instance.new("UIListLayout")
	contentLayout.FillDirection = Enum.FillDirection.Horizontal
	contentLayout.HorizontalAlignment = Enum.HorizontalAlignment.Left
	contentLayout.VerticalAlignment = Enum.VerticalAlignment.Center
	contentLayout.SortOrder = Enum.SortOrder.LayoutOrder
	contentLayout.Padding = UDim.new(0, 8)
	contentLayout.Parent = contentRow
	pcall(function() contentLayout.HorizontalFlex = Enum.UIFlexAlignment.Fill end)

	-- Left: Hamburger + YouTube Music Brand
	local left = Instance.new("Frame")
	left.LayoutOrder = 1
	left.Size = UDim2.fromOffset(180, Theme.Layout.TopBarHeight)
	left.BackgroundTransparency = 1
	left.ClipsDescendants = true
	left.ZIndex = 32
	left.Parent = contentRow
	Components.listLayout(left, Enum.FillDirection.Horizontal, 10, Enum.HorizontalAlignment.Left, Enum.VerticalAlignment.Center)

	local menuBtn = Components.iconButton(left, "menu", 40, 22, function()
		if callbacks.onToggleSidebar then
			callbacks.onToggleSidebar()
		end
	end)
	menuBtn.ZIndex = 32

	local brand = Instance.new("TextButton")
	brand.Size = UDim2.fromOffset(110, 36)
	brand.BackgroundTransparency = 1
	brand.Text = ""
	brand.AutoButtonColor = false
	brand.ClipsDescendants = true
	brand.ZIndex = 32
	brand.Parent = left

	local logo = Instance.new("ImageLabel")
	logo.AnchorPoint = Vector2.new(0, 0.5)
	logo.Position = UDim2.new(0, 0, 0.5, 0)
	logo.Size = UDim2.fromOffset(26, 26)
	logo.BackgroundTransparency = 1
	logo.ZIndex = 33
	logo.Parent = brand
	Icons.apply(logo, "logo", nil, true)

	local brandText = Components.label(brand, "Music", 20, "Bold", Theme.Colors.TextPrimary)
	brandText.Position = UDim2.fromOffset(32, 0)
	brandText.Size = UDim2.new(1, -32, 1, 0)
	brandText.ZIndex = 33

	brand.MouseButton1Click:Connect(function()
		if callbacks.onHome then
			callbacks.onHome()
		end
	end)

	-- Center: Search Pill + History Dropdown
	local searchWrap = Instance.new("Frame")
	searchWrap.Name = "SearchWrap"
	searchWrap.LayoutOrder = 2
	searchWrap.Size = UDim2.new(1, 0, 0, 40)
	searchWrap.BackgroundColor3 = Theme.Colors.BgElevated
	searchWrap.BackgroundTransparency = 0.08
	searchWrap.ZIndex = 32
	searchWrap.Parent = contentRow
	pcall(function()
		local flex = Instance.new("UIFlexItem")
		flex.FlexMode = Enum.UIFlexMode.Fill
		flex.Parent = searchWrap
	end)
	Components.corner(searchWrap, Theme.Radii.Pill)
	local searchStroke = Components.stroke(searchWrap, Theme.Colors.Divider, 0.85, 1)

	local sIcon = Instance.new("ImageLabel")
	sIcon.AnchorPoint = Vector2.new(0, 0.5)
	sIcon.Position = UDim2.new(0, 14, 0.5, 0)
	sIcon.Size = UDim2.fromOffset(18, 18)
	sIcon.BackgroundTransparency = 1
	sIcon.ZIndex = 33
	sIcon.Parent = searchWrap
	Icons.apply(sIcon, "search", Theme.Colors.TextSecondary)

	local box = Instance.new("TextBox")
	box.Position = UDim2.fromOffset(42, 0)
	box.Size = UDim2.new(1, -78, 1, 0)
	box.BackgroundTransparency = 1
	box.PlaceholderText = "Search songs, albums, artists..."
	box.PlaceholderColor3 = Theme.Colors.TextMuted
	box.Text = ""
	box.TextSize = 14
	box.TextColor3 = Theme.Colors.TextPrimary
	box.TextXAlignment = Enum.TextXAlignment.Left
	box.TextTruncate = Enum.TextTruncate.AtEnd
	box.ClearTextOnFocus = false
	box.ZIndex = 33
	Theme.applyFont(box, "Regular")
	box.Parent = searchWrap

	local clearBtn = Components.iconButton(searchWrap, "close", 28, 16, function()
		box.Text = ""
		box:CaptureFocus()
	end)
	clearBtn.AnchorPoint = Vector2.new(1, 0.5)
	clearBtn.Position = UDim2.new(1, -6, 0.5, 0)
	clearBtn.Visible = false
	clearBtn.ZIndex = 33

	-- Search History Dropdown
	local dropdown = Instance.new("Frame")
	dropdown.Name = "SearchHistoryDropdown"
	dropdown.Position = UDim2.new(0, 0, 1, 6)
	dropdown.Size = UDim2.new(1, 0, 0, 0)
	dropdown.AutomaticSize = Enum.AutomaticSize.Y
	dropdown.BackgroundColor3 = Theme.Colors.BgModal
	dropdown.Visible = false
	dropdown.ZIndex = 80
	dropdown.Parent = searchWrap
	Components.corner(dropdown, Theme.Radii.Card)
	Components.stroke(dropdown, Theme.Colors.Divider, 0.82, 1)
	Components.padding(dropdown, 6, 6, 6, 6)
	Components.listLayout(dropdown, Enum.FillDirection.Vertical, 2)

	local dropdownHovering = false
	dropdown.MouseEnter:Connect(function()
		dropdownHovering = true
	end)
	dropdown.MouseLeave:Connect(function()
		dropdownHovering = false
	end)

	local function rebuildHistoryDropdown()
		for _, c in ipairs(dropdown:GetChildren()) do
			if c:IsA("TextButton") or c:IsA("TextLabel") then
				c:Destroy()
			end
		end
		local hist = Player.data.searchHistory or {}
		local qLower = string.lower(box.Text or "")
		local shown = 0
		for _, item in ipairs(hist) do
			if qLower == "" or string.find(string.lower(item), qLower, 1, true) then
				shown += 1
				if shown > 7 then
					break
				end
				local row = Instance.new("TextButton")
				row.LayoutOrder = shown
				row.Size = UDim2.new(1, 0, 0, 34)
				row.BackgroundColor3 = Theme.Colors.SurfaceHover
				row.BackgroundTransparency = 1
				row.Text = ""
				row.AutoButtonColor = false
				row.ZIndex = 81
				row.Parent = dropdown
				Components.corner(row, Theme.Radii.MiniThumb)

				local hIcon = Instance.new("ImageLabel")
				hIcon.AnchorPoint = Vector2.new(0, 0.5)
				hIcon.Position = UDim2.new(0, 10, 0.5, 0)
				hIcon.Size = UDim2.fromOffset(16, 16)
				hIcon.BackgroundTransparency = 1
				hIcon.ZIndex = 82
				hIcon.Parent = row
				Icons.apply(hIcon, "history", Theme.Colors.TextMuted)

				local txt = Components.label(row, item, 13, "Regular", Theme.Colors.TextPrimary)
				txt.Position = UDim2.fromOffset(34, 0)
				txt.Size = UDim2.new(1, -66, 1, 0)
				txt.ZIndex = 82

				local delBtn = Components.iconButton(row, "close", 24, 14, function()
					Player.removeSearchHistory(item)
					rebuildHistoryDropdown()
				end, Theme.Colors.TextMuted)
				delBtn.AnchorPoint = Vector2.new(1, 0.5)
				delBtn.Position = UDim2.new(1, -4, 0.5, 0)
				delBtn.ZIndex = 83

				row.MouseEnter:Connect(function()
					Components.tween(row, Theme.Tweens.Fast, { BackgroundTransparency = 0.9 })
				end)
				row.MouseLeave:Connect(function()
					Components.tween(row, Theme.Tweens.Fast, { BackgroundTransparency = 1 })
				end)
				row.MouseButton1Click:Connect(function()
					box.Text = item
					dropdown.Visible = false
					if callbacks.onSearch then
						callbacks.onSearch(item)
					end
				end)
			end
		end
		dropdown.Visible = shown > 0 and box:IsFocused()
	end

	box:GetPropertyChangedSignal("Text"):Connect(function()
		clearBtn.Visible = box.Text ~= ""
		if box:IsFocused() then
			rebuildHistoryDropdown()
		end
	end)

	box.Focused:Connect(function()
		Components.tween(searchStroke, Theme.Tweens.Fast, { Transparency = 0.5, Color = Theme.Colors.TextPrimary })
		Components.tween(searchWrap, Theme.Tweens.Fast, { BackgroundTransparency = 0 })
		rebuildHistoryDropdown()
	end)

	box.FocusLost:Connect(function(enterPressed)
		Components.tween(searchStroke, Theme.Tweens.Fast, { Transparency = 0.85, Color = Theme.Colors.Divider })
		Components.tween(searchWrap, Theme.Tweens.Fast, { BackgroundTransparency = 0.08 })
		if not dropdownHovering then
			dropdown.Visible = false
		else
			task.delay(0.18, function()
				if not box:IsFocused() then
					dropdown.Visible = false
				end
			end)
		end
		if enterPressed then
			dropdown.Visible = false
			local q = box.Text:gsub("^%s+", ""):gsub("%s+$", "")
			if q ~= "" and callbacks.onSearch then
				Player.addSearchHistory(q)
				callbacks.onSearch(q)
			end
		end
	end)

	-- Right: Settings, Minimize, Close
	local right = Instance.new("Frame")
	right.LayoutOrder = 3
	right.AnchorPoint = Vector2.zero
	right.Size = UDim2.fromOffset(140, Theme.Layout.TopBarHeight)
	right.BackgroundTransparency = 1
	right.ClipsDescendants = true
	right.ZIndex = 32
	right.Parent = contentRow
	Components.listLayout(right, Enum.FillDirection.Horizontal, 6, Enum.HorizontalAlignment.Right, Enum.VerticalAlignment.Center)

	local setBtn = Components.iconButton(right, "settings", 34, 19, function()
		if callbacks.onSettings then
			callbacks.onSettings()
		end
	end, Theme.Colors.TextSecondary)
	setBtn.ZIndex = 32

	local minBtn = Components.iconButton(right, "minimize", 34, 18, function()
		if callbacks.onMinimize then
			callbacks.onMinimize()
		end
	end, Theme.Colors.TextSecondary)
	minBtn.ZIndex = 32

	local closeBtn = Components.iconButton(right, "close", 34, 18, function()
		if callbacks.onClose then
			callbacks.onClose()
		end
	end, Theme.Colors.TextSecondary)
	closeBtn.ZIndex = 32

	local function applyResponsive(windowWidth)
		local compact = windowWidth < 780
		local leftWidth = compact and 160 or 180
		local rightWidth = compact and 120 or 140
		left.Size = UDim2.fromOffset(leftWidth, Theme.Layout.TopBarHeight)
		right.Size = UDim2.fromOffset(rightWidth, Theme.Layout.TopBarHeight)
		local available = math.max(160, windowWidth - 24 - leftWidth - rightWidth - 16)
		searchWrap.Size = UDim2.fromOffset(available, 40)
		box.PlaceholderText = compact and "Search music" or "Search songs, albums, artists..."
	end
	contentRow:GetPropertyChangedSignal("AbsoluteSize"):Connect(function()
		applyResponsive(bar.AbsoluteSize.X)
	end)
	applyResponsive(parent.AbsoluteSize.X)

	return {
		frame = bar,
		applyResponsive = applyResponsive,
		focusSearch = function()
			box:CaptureFocus()
		end,
		setQuery = function(text)
			box.Text = text or ""
			clearBtn.Visible = box.Text ~= ""
		end,
		applyTheme = function()
			local bgT = math.clamp(tonumber(Theme.Settings.bgTransparency) or 0, 0, 0.5)
			bar.BackgroundColor3 = Theme.Colors.BgPrimary
			bar.BackgroundTransparency = bgT
			bottomSkirt.BackgroundColor3 = Theme.Colors.BgPrimary
			bottomSkirt.BackgroundTransparency = bgT
			topCorner.CornerRadius = Theme.Radii.Window
			bottomDivider.BackgroundColor3 = Theme.Colors.Divider
			bottomDivider.BackgroundTransparency = Theme.Settings.strokeTransparency or 0.88
			searchWrap.BackgroundColor3 = Theme.Colors.BgElevated
			dropdown.BackgroundColor3 = Theme.Colors.BgModal
			brandText.TextColor3 = Theme.Colors.TextPrimary
			Theme.applyFont(brandText, "Bold")
			Theme.applyFont(box, "Regular")
			box.TextColor3 = Theme.Colors.TextPrimary
			box.PlaceholderColor3 = Theme.Colors.TextMuted
		end,
	}
end

return TopBar

end

-- Entry point: main.lua
local Players = game:GetService("Players")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")
local GuiService = game:GetService("GuiService")
local CoreGui = game:GetService("CoreGui")

local Storage = require("core/storage")
local Player = require("core/player")
local AudioMonitor = require("core/audio_monitor")
local Theme = require("ui/theme")
local Components = require("ui/components")
local Modals = require("ui/modals")
local Janitor = require("core/janitor")

local TopBar = require("ui/views/topbar")
local Sidebar = require("ui/views/sidebar")
local HomeView = require("ui/views/home")
local ExploreLibrary = require("ui/views/explore_library")
local SearchView = require("ui/views/search")
local ImportsView = require("ui/views/imports")
local NowPlayingView = require("ui/views/now_playing")
local PlayerBar = require("ui/views/player_bar")
local SettingsView = require("ui/views/settings")
local AudioServiceView = require("ui/views/audio_service")
local Notch = require("ui/views/notch")

Player.init()
AudioMonitor.init()
Theme.applySettings(Player.data.uiSettings)

local function mountScreenGui()
	local parent = nil
	pcall(function()
		if type(gethui) == "function" then
			parent = gethui()
		end
	end)
	if not parent then
		pcall(function()
			local cg = CoreGui
			local probe = Instance.new("Folder")
			probe.Parent = cg
			probe:Destroy()
			parent = cg
		end)
	end
	if not parent then
		parent = Players.LocalPlayer:WaitForChild("PlayerGui")
	end

	local old = parent:FindFirstChild("YouTubeMusicRBLX")
	if old then
		old:Destroy()
	end

	local gui = Instance.new("ScreenGui")
	gui.Name = "YouTubeMusicRBLX"
	gui.ResetOnSpawn = false
	gui.IgnoreGuiInset = true
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	gui.Parent = parent
	return gui
end

local gui = mountScreenGui()
local lifecycle = Janitor.new()
gui.Destroying:Connect(function() lifecycle:cleanup() end)
Modals.init(gui)

-- Root Window Frame (zero permanent CanvasGroup -> native 60-144 FPS text & scroll sharpness)
local win = Instance.new("Frame")
win.Name = "MainWindow"
win.AnchorPoint = Vector2.zero
local initialViewport = workspace.CurrentCamera and workspace.CurrentCamera.ViewportSize or Vector2.new(1280, 720)
local savedWindowSize = Player.data.settings.windowSize or {}
local initialMinWidth = math.min(Theme.Layout.MinWindowWidth, math.max(1, initialViewport.X - 32))
local initialMinHeight = math.min(Theme.Layout.MinWindowHeight, math.max(1, initialViewport.Y - 32))
local initialMaxWidth = math.max(initialMinWidth, initialViewport.X - 32)
local initialMaxHeight = math.max(initialMinHeight, initialViewport.Y - 32)
local windowScaleRevision = tonumber(Player.data.settings.windowScaleRevision) or 0
local initialWidth = math.floor(tonumber(savedWindowSize.width) or Theme.Layout.DefaultWidth)
local initialHeight = math.floor(tonumber(savedWindowSize.height) or Theme.Layout.DefaultHeight)
if windowScaleRevision < 2 and (tonumber(savedWindowSize.width) or tonumber(savedWindowSize.height)) then
	initialWidth = math.floor(initialWidth * 1.65)
	initialHeight = math.floor(initialHeight * 1.65)
end
initialWidth = math.clamp(initialWidth, initialMinWidth, initialMaxWidth)
initialHeight = math.clamp(initialHeight, initialMinHeight, initialMaxHeight)
if windowScaleRevision < 2 then
	Player.data.settings.windowSize = { width = initialWidth, height = initialHeight }
	Player.data.settings.windowScaleRevision = 2
	Storage.saveData(Player.data)
end
local initialGuiInset = select(1, GuiService:GetGuiInset())
win.Position = UDim2.fromOffset(
	math.floor((initialViewport.X - initialWidth) / 2),
	math.floor((initialViewport.Y - initialHeight) / 2 + initialGuiInset.Y)
)
win.Size = UDim2.fromOffset(initialWidth, initialHeight)
win.BackgroundColor3 = Theme.Colors.BgPrimary
win.BackgroundTransparency = math.clamp(tonumber(Theme.Settings.bgTransparency) or 0, 0, 0.5)
win.BorderSizePixel = 0
win.ClipsDescendants = true
win.Parent = gui

local windowConstraint = Instance.new("UISizeConstraint")
windowConstraint.MinSize = Vector2.new(initialMinWidth, initialMinHeight)
windowConstraint.MaxSize = Vector2.new(initialMaxWidth, initialMaxHeight)
windowConstraint.Parent = win

local winCorner = Components.corner(win, Theme.Radii.Window)
local winStroke = Components.stroke(win, Theme.Colors.Divider, Theme.Settings.strokeTransparency or 0.86, 1)
local winScale = Instance.new("UIScale")
winScale.Scale = math.clamp(tonumber(Theme.Settings.uiScale) or 1.0, 0.75, 1.3)
winScale.Parent = win

-- Body (between TopBar and BottomPlayerBar)
local bodyArea = Instance.new("Frame")
bodyArea.Name = "BodyArea"
bodyArea.Position = UDim2.fromOffset(0, Theme.Layout.TopBarHeight)
bodyArea.Size = UDim2.new(1, 0, 1, -(Theme.Layout.TopBarHeight + Theme.Layout.PlayerBarHeight))
bodyArea.BackgroundTransparency = 1
bodyArea.ClipsDescendants = true
bodyArea.Parent = win

local contentHost = Instance.new("Frame")
contentHost.Name = "ContentHost"
contentHost.Position = UDim2.fromOffset(
	Player.data.settings.sidebarExpanded ~= false and Theme.Layout.SidebarExpanded or Theme.Layout.SidebarCollapsed,
	0
)
contentHost.Size = UDim2.new(
	1,
	-(Player.data.settings.sidebarExpanded ~= false and Theme.Layout.SidebarExpanded or Theme.Layout.SidebarCollapsed),
	1,
	0
)
contentHost.BackgroundTransparency = 1
contentHost.ClipsDescendants = true
contentHost.Parent = bodyArea

local function openMoreMenu(track, anchor, opts)
	Modals.showTrackMenu(track, anchor, opts)
end

-- Views
local importsView
local navigate

local function showOnlinePlaylist(item)
	if importsView then importsView.showPlaylist(item, true) end
end

local function playOnlinePlaylist(item, shuffle)
	if importsView then importsView.playPlaylist(item, shuffle) end
end

local homeView = HomeView.create(contentHost, openMoreMenu, showOnlinePlaylist, playOnlinePlaylist)
local exploreView = ExploreLibrary.createExplore(contentHost, openMoreMenu, showOnlinePlaylist, playOnlinePlaylist)
local libraryView = ExploreLibrary.createLibrary(contentHost, {
	onMore = openMoreMenu,
	onNewPlaylist = function()
		Modals.openPlaylistForm("create")
	end,
	onRenamePlaylist = function(plIdx)
		Modals.openPlaylistForm("edit", plIdx)
	end,
})
local searchView = SearchView.create(contentHost, {
	onMore = openMoreMenu,
	onOpenPlaylist = showOnlinePlaylist,
	onPlayPlaylist = playOnlinePlaylist,
	onAddToPlaylist = function(track)
		Modals.openAddToPlaylist(track)
	end,
})
importsView = ImportsView.create(contentHost, {
	onOpenImports = function(playlistId)
		if navigate then navigate("imports") end
		if importsView then importsView.openImport(playlistId) end
	end,
})
local settingsView = SettingsView.create(contentHost, {
	onNotchPosition = function()
		if notch and notch.applyEdgePosition then
			notch.applyEdgePosition()
		end
	end,
})
local audioView = AudioServiceView.create(contentHost)

local nowPlayingOpen = false
local nowPlayingView = nil
local playerBar = nil
local sidebar = nil
local topBar = nil
local notch = nil

local views = {
	home = homeView.frame,
	explore = exploreView.frame,
	library = libraryView.frame,
	search = searchView.frame,
	imports = importsView.frame,
	audio = audioView.frame,
	settings = settingsView.frame,
}

navigate = function(target, skipLibraryRefresh)
	for id, frame in pairs(views) do
		frame.Visible = id == target
	end
	if sidebar then
		sidebar.setActive(target)
	end
	if target == "imports" and importsView then
		task.defer(function() importsView.openImport() end)
	end
	if target == "explore" then
		task.defer(function() exploreView.load() end)
	elseif target == "audio" then
		task.defer(function() audioView.refresh() end)
	elseif target == "library" and not skipLibraryRefresh then
		task.defer(function() libraryView.refresh() end)
	end
	if nowPlayingOpen and nowPlayingView then
		nowPlayingOpen = false
		nowPlayingView.setOpen(false)
		if playerBar then
			playerBar.setExpanded(false)
		end
	end
end

local function toggleNowPlaying()
	nowPlayingOpen = not nowPlayingOpen
	if nowPlayingView then
		nowPlayingView.setOpen(nowPlayingOpen)
	end
	if playerBar then
		playerBar.setExpanded(nowPlayingOpen)
	end
end

local minimized = false
local guiClosed = false
local fpsUnlockActive = false
local restorePos = win.Position
local restoreSize = win.Size
local restoreScale = winScale.Scale

local function syncCursorState()
	local fpsMode = Player.data.settings and Player.data.settings.fpsMode == true
	if fpsMode and (not minimized or fpsUnlockActive) then
		UserInputService.MouseBehavior = Enum.MouseBehavior.Default
		UserInputService.MouseIconEnabled = true
	end
end

local function setMinimized(wantMin)
	if guiClosed or minimized == wantMin then
		return
	end
	minimized = wantMin
	Modals.close()
	if wantMin then
		restorePos = win.Position
		restoreSize = win.Size
		restoreScale = winScale.Scale
		if notch then notch.setMainMinimized(true) end
		local center = Vector2.new(win.Position.X.Offset + win.Size.X.Offset / 2, win.Position.Y.Offset + win.Size.Y.Offset / 2)
		local targetCenter = Vector2.new(center.X, 22)
		if notch and notch.frame then
			local p, s = notch.frame.AbsolutePosition, notch.frame.AbsoluteSize
			targetCenter = Vector2.new(p.X + s.X / 2, p.Y + s.Y / 2)
		end
		win.AnchorPoint = Vector2.new(0.5, 0.5)
		win.Position = UDim2.fromOffset(center.X, center.Y)
		local tw = Components.tween(winScale, Theme.Tweens.Minimize, { Scale = restoreScale * 0.08 })
		Components.tween(win, Theme.Tweens.Minimize, { Position = UDim2.fromOffset(targetCenter.X, targetCenter.Y) })
		tw.Completed:Connect(function()
			if minimized then
				win.Visible = false
				win.AnchorPoint = Vector2.zero
				win.Position = restorePos
				win.Size = restoreSize
				winScale.Scale = restoreScale
			end
		end)
	else
		local startCenter = Vector2.new(win.Position.X.Offset + win.Size.X.Offset / 2, 22)
		if notch and notch.frame then
			local p, s = notch.frame.AbsolutePosition, notch.frame.AbsoluteSize
			startCenter = Vector2.new(p.X + s.X / 2, p.Y + s.Y / 2)
		end
		if notch then notch.setMainMinimized(false) end
		restoreScale = restoreScale or winScale.Scale
		win.AnchorPoint = Vector2.new(0.5, 0.5)
		win.Position = UDim2.fromOffset(startCenter.X, startCenter.Y)
		win.Size = restoreSize
		winScale.Scale = restoreScale * 0.08
		win.Visible = true
		local tw = Components.tween(winScale, Theme.Tweens.Minimize, { Scale = restoreScale })
		local endCenter = Vector2.new(restorePos.X.Offset + restoreSize.X.Offset / 2, restorePos.Y.Offset + restoreSize.Y.Offset / 2)
		Components.tween(win, Theme.Tweens.Minimize, { Position = UDim2.fromOffset(endCenter.X, endCenter.Y) })
		tw.Completed:Connect(function()
			if not minimized and win.Parent then
				win.AnchorPoint = Vector2.zero
				win.Position = restorePos
				win.Size = restoreSize
			end
		end)
	end
	syncCursorState()
end

local function closeGui()
	guiClosed = true
	minimized = false
	Modals.close()
	if notch then notch.setMainMinimized(false) end
	win.Visible = false
	syncCursorState()
end

local function reopenGui()
	guiClosed = false
	minimized = false
	win.AnchorPoint = Vector2.zero
	win.Position = restorePos
	win.Size = restoreSize
	winScale.Scale = restoreScale
	win.Visible = true
	if notch then notch.setMainMinimized(false) end
	syncCursorState()
end

sidebar = Sidebar.create(bodyArea, {
	onNavigate = navigate,
	onResize = function(newWidth)
		Components.tween(contentHost, Theme.Tweens.Smooth, {
			Position = UDim2.fromOffset(newWidth, 0),
			Size = UDim2.new(1, -newWidth, 1, 0),
		})
	end,
	onNewPlaylist = function()
		Modals.openPlaylistForm("create")
	end,
	onOpenLiked = function()
		navigate("library", true)
		libraryView.openLiked()
	end,
	onOpenPlaylist = function(idx)
		navigate("library", true)
		libraryView.openPlaylist(idx)
	end,
})

topBar = TopBar.create(win, {
	onToggleSidebar = function()
		sidebar.toggle()
	end,
	onHome = function()
		navigate("home")
	end,
	onSearch = function(query)
		navigate("search")
		searchView.search(query, "all")
	end,
	onSettings = function()
		navigate("settings")
	end,
	onMinimize = function()
		setMinimized(true)
	end,
	onClose = function()
		closeGui()
	end,
})

nowPlayingView = NowPlayingView.create(win, {
	onClose = toggleNowPlaying,
	onMinimize = function() setMinimized(true) end,
	onCloseGui = closeGui,
	onMore = openMoreMenu,
	onAddToPlaylist = function(track)
		Modals.openAddToPlaylist(track)
	end,
	onPickLanguage = function(curCode, onPicked)
		Modals.openLanguagePicker(curCode, onPicked)
	end,
})

playerBar = PlayerBar.create(win, {
	onToggleNowPlaying = toggleNowPlaying,
	onMore = openMoreMenu,
})

notch = Notch.create(gui, {
	onExpandMain = function()
		setMinimized(false)
	end,
})

-- Absolute-offset window geometry keeps opposite resize corners fixed.
do
	local margin = 16
	local mode, dragOrigin, startPosition, startSize, fixedRight, fixedBottom
	local saveRevision = 0
	local function viewport()
		return workspace.CurrentCamera and workspace.CurrentCamera.ViewportSize or Vector2.new(1280, 720)
	end
	local function bounds()
		local view = viewport()
		local minW = math.min(640, math.max(1, view.X - margin * 2))
		local minH = math.min(440, math.max(1, view.Y - margin * 2))
		return view, minW, minH, math.max(minW, view.X - margin * 2), math.max(minH, view.Y - margin * 2)
	end
	local function applyGeometry(x, y, width, height)
		local view, minW, minH, maxW, maxH = bounds()
		local topInset = select(1, GuiService:GetGuiInset()).Y
		width = math.clamp(width, minW, maxW)
		height = math.clamp(height, minH, maxH)
		x = math.clamp(x, margin, math.max(margin, view.X - width - margin))
		y = math.clamp(y, margin + topInset, math.max(margin + topInset, view.Y - height - margin + topInset))
		win.Position = UDim2.fromOffset(math.floor(x + 0.5), math.floor(y + 0.5))
		win.Size = UDim2.fromOffset(math.floor(width + 0.5), math.floor(height + 0.5))
		windowConstraint.MinSize = Vector2.new(minW, minH)
		windowConstraint.MaxSize = Vector2.new(maxW, maxH)
		if topBar and topBar.applyResponsive then topBar.applyResponsive(width) end
		if playerBar and playerBar.applyResponsive then playerBar.applyResponsive(width) end
		if sidebar and sidebar.applyResponsive then sidebar.applyResponsive(width) end
		if homeView.applyResponsive then homeView.applyResponsive(width) end
		if importsView.applyResponsive then importsView.applyResponsive(width) end
	end
	local function saveSizeSoon()
		saveRevision += 1
		local revision = saveRevision
		task.delay(0.4, function()
			if revision ~= saveRevision or not Player.data then return end
			Player.data.settings.windowSize = { width = win.Size.X.Offset, height = win.Size.Y.Offset }
			Storage.saveData(Player.data)
		end)
	end
	local function makeGrip(name, anchor, position, corner)
		local grip = Instance.new("TextButton")
		grip.Name = name
		grip.AnchorPoint = anchor
		grip.Position = position
		grip.Size = UDim2.fromOffset(18, 18)
		grip.BackgroundTransparency = 1
		grip.Text = ""
		grip.AutoButtonColor = false
		grip.ZIndex = 90
		grip.Parent = win
		local marks = {}
		for i = 1, 2 do
			local line = Instance.new("Frame")
			line.AnchorPoint = Vector2.new(0.5, 0.5)
			line.Position = corner == "bottomRight" and UDim2.new(1, -3 - i * 3, 1, -3 - i * 3) or UDim2.fromOffset(3 + i * 3, 3 + i * 3)
			line.Size = UDim2.fromOffset(1, 6)
			line.Rotation = 45
			line.BackgroundColor3 = Theme.Colors.TextMuted
			line.BackgroundTransparency = 1
			line.BorderSizePixel = 0
			line.ZIndex = 91
			line.Parent = grip
			table.insert(marks, line)
		end
		grip.MouseEnter:Connect(function()
			for _, line in ipairs(marks) do Components.tween(line, Theme.Tweens.Fast, { BackgroundTransparency = 0.58 }) end
		end)
		grip.MouseLeave:Connect(function()
			for _, line in ipairs(marks) do Components.tween(line, Theme.Tweens.Fast, { BackgroundTransparency = 1 }) end
		end)
		grip.InputBegan:Connect(function(input)
			if input.UserInputType ~= Enum.UserInputType.MouseButton1 then return end
			mode = corner
			dragOrigin = input.Position
			startPosition = Vector2.new(win.Position.X.Offset, win.Position.Y.Offset)
			startSize = Vector2.new(win.Size.X.Offset, win.Size.Y.Offset)
			fixedRight = startPosition.X + startSize.X
			fixedBottom = startPosition.Y + startSize.Y
		end)
		return grip
	end

	local view, minW, minH, maxW, maxH = bounds()
	local x = math.clamp(win.Position.X.Offset, margin, view.X - minW - margin)
	local y = math.clamp(win.Position.Y.Offset, margin, view.Y - minH - margin)
	applyGeometry(x, y, win.Size.X.Offset, win.Size.Y.Offset)
	makeGrip("ResizeBottomRight", Vector2.new(1, 1), UDim2.fromScale(1, 1), "bottomRight")
	local topLeftGrip = makeGrip("ResizeTopLeft", Vector2.zero, UDim2.fromOffset(0, 0), "topLeft")

	local dragging = false
	local dragOriginPosition, dragStartPosition
	topBar.frame.InputBegan:Connect(function(input)
		if input.UserInputType ~= Enum.UserInputType.MouseButton1 or mode then return end
		local mouse = input.Position
		local gp, gs = topLeftGrip.AbsolutePosition, topLeftGrip.AbsoluteSize
		if mouse.X >= gp.X and mouse.X <= gp.X + gs.X and mouse.Y >= gp.Y and mouse.Y <= gp.Y + gs.Y then return end
		for _, child in ipairs(topBar.frame:GetDescendants()) do
			if child:IsA("GuiButton") and child.Visible then
				local p, s = child.AbsolutePosition, child.AbsoluteSize
				if mouse.X >= p.X and mouse.X <= p.X + s.X and mouse.Y >= p.Y and mouse.Y <= p.Y + s.Y then return end
			end
		end
		dragging = true
		dragOriginPosition = input.Position
		dragStartPosition = Vector2.new(win.Position.X.Offset, win.Position.Y.Offset)
	end)
	lifecycle:add(UserInputService.InputChanged:Connect(function(input)
		if input.UserInputType ~= Enum.UserInputType.MouseMovement then return end
		if mode and dragOrigin and startSize then
			local delta = input.Position - dragOrigin
			local viewNow, minWidth, minHeight, maxWidth, maxHeight = bounds()
			if mode == "bottomRight" then
				local w = math.clamp(startSize.X + delta.X, minWidth, math.min(maxWidth, viewNow.X - startPosition.X - margin))
				local h = math.clamp(startSize.Y + delta.Y, minHeight, math.min(maxHeight, viewNow.Y - startPosition.Y - margin))
				applyGeometry(startPosition.X, startPosition.Y, w, h)
			else
				local maxLeftWidth = math.min(maxWidth, fixedRight - margin)
				local maxTopHeight = math.min(maxHeight, fixedBottom - margin)
				local w = math.clamp(startSize.X - delta.X, minWidth, maxLeftWidth)
				local h = math.clamp(startSize.Y - delta.Y, minHeight, maxTopHeight)
				win.Size = UDim2.fromOffset(w, h)
				win.Position = UDim2.fromOffset(fixedRight - w, fixedBottom - h)
				if topBar and topBar.applyResponsive then topBar.applyResponsive(w) end
				if playerBar and playerBar.applyResponsive then playerBar.applyResponsive(w) end
				if sidebar and sidebar.applyResponsive then sidebar.applyResponsive(w) end
				if homeView.applyResponsive then homeView.applyResponsive(w) end
				if importsView.applyResponsive then importsView.applyResponsive(w) end
			end
		elseif dragging and dragOriginPosition then
			local delta = input.Position - dragOriginPosition
			applyGeometry(dragStartPosition.X + delta.X, dragStartPosition.Y + delta.Y, win.Size.X.Offset, win.Size.Y.Offset)
		end
	end))
	lifecycle:add(UserInputService.InputEnded:Connect(function(input)
		if input.UserInputType ~= Enum.UserInputType.MouseButton1 then return end
		if mode then mode = nil; saveSizeSoon() end
		dragging = false
		dragOrigin = nil
	end))
	local camera = workspace.CurrentCamera
	if camera then
		lifecycle:add(camera:GetPropertyChangedSignal("ViewportSize"):Connect(function()
			applyGeometry(win.Position.X.Offset, win.Position.Y.Offset, win.Size.X.Offset, win.Size.Y.Offset)
		end))
	end
end

-- Live visual settings updates
Player.on("theme", function(ui)
	Theme.applySettings(ui)
	Theme.refreshBindings()
	win.BackgroundColor3 = Theme.Colors.BgPrimary
	win.BackgroundTransparency = math.clamp(tonumber(ui.bgTransparency) or 0, 0, 0.5)
	winCorner.CornerRadius = Theme.Radii.Window
	winStroke.Color = Theme.Colors.Divider
	winStroke.Transparency = math.clamp(tonumber(ui.strokeTransparency) or 0.86, 0.5, 1)
	winScale.Scale = math.clamp(tonumber(ui.uiScale) or 1.0, 0.75, 1.3)

	topBar.applyTheme()
	sidebar.applyTheme()
	playerBar.applyTheme()
	nowPlayingView.applyTheme()
	notch.applyTheme()
	importsView.applyTheme()
	if homeView.applyTheme then
		homeView.applyTheme()
	end
	if libraryView.frame.Visible and libraryView.refresh then
		libraryView.refresh()
	end
end)

-- Customizable Hide/Show Window Keybind + FPS Mode Smart Cursor Unlocker
Player.on("state", syncCursorState)

lifecycle:add(UserInputService.InputBegan:Connect(function(inp, gpe)
	if gpe or inp.UserInputType ~= Enum.UserInputType.Keyboard then
		return
	end
	local keyName = (Player.data.uiSettings and Player.data.uiSettings.toggleKey) or "RightShift"
	if inp.KeyCode.Name == keyName then
		if guiClosed then reopenGui() else setMinimized(not minimized) end
		return
	end
	local fpsKeyName = (Player.data.settings and Player.data.settings.fpsUnlockKey) or "KeypadNine"
	if inp.KeyCode.Name == fpsKeyName then
		fpsUnlockActive = not fpsUnlockActive
		if not fpsUnlockActive and minimized then
			UserInputService.MouseBehavior = Enum.MouseBehavior.LockCenter
		end
		syncCursorState()
		Player.toast(fpsUnlockActive and "Cursor unlocked" or "Cursor lock restored")
	end
end))

Player.on("toast", function(msg)
	Components.toast(gui, msg)
end)

navigate("home")
