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

function Player.isDownloaded(id)
	if not id then
		return false
	end
	for _, ext in ipairs({ "m4a", "mp4", "webm", "mp3", "ogg" }) do
		if Storage.fileExists(string.format("%s/%s.%s", Config.MUSICS_DIR, id, ext)) then
			return true
		end
	end
	return false
end

local function findCachedMedia(id, mode)
	local exts = mode == "video" and { "mp4", "webm" } or { "m4a", "mp4", "webm", "mp3", "ogg" }
	for _, dir in ipairs({ Config.MUSICS_DIR, Config.MEDIA_DIR }) do
		for _, ext in ipairs(exts) do
			local p = string.format("%s/%s.%s", dir, id, ext)
			if Storage.fileExists(p) then
				return p, ext
			end
		end
	end
	return nil, nil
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

	-- Add to history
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
		-- Fetch ambient color metadata
		local meta = Http.getJson(string.format("%s/thumb?id=%s&meta=1", Config.WORKER_URL, Http.urlEncode(track.id)))
		if meta and meta.accentColor and Player.currentTrack and Player.currentTrack.id == track.id then
			emit("ambient", Theme.hexToColor3(meta.accentColor))
		end
	end)

	task.spawn(function()
		local mode = Player.mode
		local cachedPath = findCachedMedia(track.id, mode)
		local asset = cachedPath and Storage.getAsset(cachedPath) or nil

		if not asset then
			local mediaUrl = string.format(
				"%s/media?id=%s&mode=%s",
				Config.WORKER_URL,
				Http.urlEncode(track.id),
				mode
			)
			local info, err = Http.getJson(mediaUrl)
			if not info or not info.streamUrl then
				if Player.currentTrack and Player.currentTrack.id == track.id then
					Player.isLoading = false
					emit("state")
					emit("toast", "Failed to load stream: " .. tostring(err or "unknown"))
				end
				return
			end

			if info.accentColor then
				emit("ambient", Theme.hexToColor3(info.accentColor))
			end
			if info.durationMs and info.durationMs > 0 then
				Player.duration = info.durationMs / 1000
			end

			local bytes, bErr = Http.getBytes(info.streamUrl)
			if not bytes then
				if Player.currentTrack and Player.currentTrack.id == track.id then
					Player.isLoading = false
					emit("state")
					emit("toast", "Stream download failed: " .. tostring(bErr))
				end
				return
			end

			local outPath = string.format("%s/%s.%s", Config.MEDIA_DIR, track.id, info.ext or "mp4")
			Storage.writeFile(outPath, bytes)
			asset = Storage.getAsset(outPath)
		end

		if not Player.currentTrack or Player.currentTrack.id ~= track.id then
			return
		end

		if not asset then
			Player.isLoading = false
			emit("state")
			emit("toast", "Executor could not mount audio/video asset")
			return
		end

		Player.isLoading = false
		if mode == "video" and Player.videoFrame then
			Player.videoFrame.Video = asset
			Player.videoFrame.Volume = Player.data.settings.muted and 0 or (Player.data.settings.volume or 0.75)
			Player.videoFrame:Play()
			Player.isPlaying = true
		elseif Player.sound then
			Player.sound.SoundId = asset
			Player.sound.TimePosition = 0
			Player.sound:Play()
			Player.isPlaying = true
		end
		emit("state")
	end)
end

function Player.setMode(newMode)
	if newMode ~= "audio" and newMode ~= "video" then
		return
	end
	if Player.mode == newMode then
		return
	end
	local savedPos = Player.position
	Player.mode = newMode
	if not Player.currentTrack then
		emit("state")
		return
	end

	if newMode == "audio" then
		if Player.videoFrame then
			savedPos = Player.videoFrame.TimePosition
			Player.videoFrame:Pause()
		end
		Player.playTrack(Player.currentTrack)
		task.delay(0.35, function()
			if Player.sound and Player.sound.IsLoaded and savedPos > 0 then
				Player.sound.TimePosition = savedPos
			end
		end)
	else
		if Player.sound then
			savedPos = Player.sound.TimePosition
			Player.sound:Pause()
		end
		Player.playTrack(Player.currentTrack)
		task.delay(0.35, function()
			if Player.videoFrame and savedPos > 0 then
				Player.videoFrame.TimePosition = savedPos
			end
		end)
	end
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
		local info = Http.getJson(
			string.format("%s/media?id=%s&mode=audio", Config.WORKER_URL, Http.urlEncode(track.id))
		)
		if not info or not info.streamUrl then
			emit("toast", "Download failed")
			return
		end
		local bytes = Http.getBytes(info.streamUrl)
		if not bytes then
			emit("toast", "Download failed")
			return
		end
		local ext = info.ext or "m4a"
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
	img.ScaleType = Enum.ScaleType.Fit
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
	btn.Font = Theme.Fonts.Medium
	btn.TextSize = 14
	btn.TextColor3 = selected and Theme.Colors.PillActiveText or Theme.Colors.TextPrimary
	btn.Text = text
	btn.AutoButtonColor = false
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

function Components.skeleton(parent, size, radius)
	local f = Instance.new("Frame")
	f.Size = size
	f.BackgroundColor3 = Theme.Colors.BgSkeleton
	f.BorderSizePixel = 0
	f.Parent = parent
	Components.corner(f, radius or Theme.Radii.Card)

	task.spawn(function()
		while f.Parent do
			local t1 = TweenService:Create(f, Theme.Tweens.Slow, { BackgroundTransparency = 0.45 })
			t1:Play()
			t1.Completed:Wait()
			if not f.Parent then
				break
			end
			local t2 = TweenService:Create(f, Theme.Tweens.Slow, { BackgroundTransparency = 0 })
			t2:Play()
			t2.Completed:Wait()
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
		t = t + dt * 7
		for i, b in ipairs(bars) do
			local h = 4 + math.abs(math.sin(t + i * 1.4)) * 12
			b.Size = UDim2.fromOffset(3, math.floor(h))
		end
	end)

	return holder
end

function Components.mediaCard(parent, item, loadThumbFn, onPlay)
	local card = Instance.new("TextButton")
	card.Size = UDim2.fromOffset(172, 224)
	card.BackgroundTransparency = 1
	card.Text = ""
	card.AutoButtonColor = false
	card.Parent = parent

	local thumbWrap = Instance.new("Frame")
	thumbWrap.Size = UDim2.fromOffset(172, 172)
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

	local playIcon = Instance.new("ImageLabel")
	playIcon.AnchorPoint = Vector2.new(0.5, 0.5)
	playIcon.Position = UDim2.fromScale(0.52, 0.5)
	playIcon.Size = UDim2.fromOffset(22, 22)
	playIcon.BackgroundTransparency = 1
	playIcon.ImageTransparency = 1
	playIcon.Parent = playCircle
	Icons.apply(playIcon, "play", Theme.Colors.TextPrimary)

	local title = Instance.new("TextLabel")
	title.Position = UDim2.fromOffset(0, 180)
	title.Size = UDim2.new(1, 0, 0, 20)
	title.BackgroundTransparency = 1
	title.Font = Theme.Fonts.Bold
	title.TextSize = 14
	title.TextColor3 = Theme.Colors.TextPrimary
	title.TextXAlignment = Enum.TextXAlignment.Left
	title.TextTruncate = Enum.TextTruncate.AtEnd
	title.Text = item.title or "Unknown"
	title.Parent = card

	local sub = Instance.new("TextLabel")
	sub.Position = UDim2.fromOffset(0, 200)
	sub.Size = UDim2.new(1, 0, 0, 18)
	sub.BackgroundTransparency = 1
	sub.Font = Theme.Fonts.Regular
	sub.TextSize = 13
	sub.TextColor3 = Theme.Colors.TextSecondary
	sub.TextXAlignment = Enum.TextXAlignment.Left
	sub.TextTruncate = Enum.TextTruncate.AtEnd
	sub.Text = item.artist or ""
	sub.Parent = card

	card.MouseEnter:Connect(function()
		TweenService:Create(dim, Theme.Tweens.Fast, { BackgroundTransparency = 0.55 }):Play()
		TweenService:Create(playCircle, Theme.Tweens.Fast, { BackgroundTransparency = 0.25 }):Play()
		TweenService:Create(playIcon, Theme.Tweens.Fast, { ImageTransparency = 0 }):Play()
	end)
	card.MouseLeave:Connect(function()
		TweenService:Create(dim, Theme.Tweens.Fast, { BackgroundTransparency = 1 }):Play()
		TweenService:Create(playCircle, Theme.Tweens.Fast, { BackgroundTransparency = 1 }):Play()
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
	playHover.Size = UDim2.fromOffset(20, 20)
	playHover.BackgroundTransparency = 1
	playHover.Visible = false
	playHover.Parent = overlay
	Icons.apply(playHover, "play", Theme.Colors.TextPrimary)

	local eq = Components.equalizer(overlay)
	eq.AnchorPoint = Vector2.new(0.5, 0.5)
	eq.Position = UDim2.fromScale(0.5, 0.5)
	eq.Visible = isActive

	local info = Instance.new("Frame")
	info.Position = UDim2.fromOffset(56, 0)
	info.Size = UDim2.new(1, -136, 1, 0)
	info.BackgroundTransparency = 1
	info.Parent = row

	local title = Instance.new("TextLabel")
	title.Position = UDim2.fromOffset(0, 4)
	title.Size = UDim2.new(1, 0, 0, 18)
	title.BackgroundTransparency = 1
	title.Font = Theme.Fonts.Medium
	title.TextSize = 14
	title.TextColor3 = isActive and Theme.Colors.TextPrimary or Theme.Colors.TextPrimary
	title.TextXAlignment = Enum.TextXAlignment.Left
	title.TextTruncate = Enum.TextTruncate.AtEnd
	title.Text = item.title or "Unknown"
	title.Parent = info

	local artist = Instance.new("TextLabel")
	artist.Position = UDim2.fromOffset(0, 23)
	artist.Size = UDim2.new(1, 0, 0, 16)
	artist.BackgroundTransparency = 1
	artist.Font = Theme.Fonts.Regular
	artist.TextSize = 13
	artist.TextColor3 = Theme.Colors.TextSecondary
	artist.TextXAlignment = Enum.TextXAlignment.Left
	artist.TextTruncate = Enum.TextTruncate.AtEnd
	artist.Text = item.artist or ""
	artist.Parent = info

	local dur = Instance.new("TextLabel")
	dur.AnchorPoint = Vector2.new(1, 0.5)
	dur.Position = UDim2.new(1, -36, 0.5, 0)
	dur.Size = UDim2.fromOffset(44, 18)
	dur.BackgroundTransparency = 1
	dur.Font = Theme.Fonts.Regular
	dur.TextSize = 12
	dur.TextColor3 = Theme.Colors.TextMuted
	dur.TextXAlignment = Enum.TextXAlignment.Right
	dur.Text = item.duration or ""
	dur.Parent = row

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

	local lbl = Instance.new("TextLabel")
	lbl.AutomaticSize = Enum.AutomaticSize.X
	lbl.Size = UDim2.new(0, 0, 1, 0)
	lbl.BackgroundTransparency = 1
	lbl.Font = Theme.Fonts.Medium
	lbl.TextSize = 13
	lbl.TextColor3 = Theme.Colors.TextPrimary
	lbl.TextTransparency = 1
	lbl.Text = message
	lbl.Parent = toast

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

local Icons = {}

local ICON_MAP = {
	home = { url = "https://img.icons8.com/material-rounded/48/ffffff/home.png", fallback = "H" },
	explore = { url = "https://img.icons8.com/material-rounded/48/ffffff/compass.png", fallback = "E" },
	library = { url = "https://img.icons8.com/material-rounded/48/ffffff/music-library.png", fallback = "L" },
	search = { url = "https://img.icons8.com/material-rounded/48/ffffff/search.png", fallback = "Q" },
	close = { url = "https://img.icons8.com/material-rounded/48/ffffff/multiply.png", fallback = "X" },
	menu = { url = "https://img.icons8.com/material-rounded/48/ffffff/menu.png", fallback = "=" },
	play = { url = "https://img.icons8.com/material-rounded/48/ffffff/play.png", fallback = ">" },
	pause = { url = "https://img.icons8.com/material-rounded/48/ffffff/pause.png", fallback = "||" },
	skip_next = { url = "https://img.icons8.com/material-rounded/48/ffffff/end.png", fallback = ">>" },
	skip_prev = { url = "https://img.icons8.com/material-rounded/48/ffffff/skip-to-start.png", fallback = "<<" },
	["repeat"] = { url = "https://img.icons8.com/material-rounded/48/ffffff/repeat.png", fallback = "R" },
	repeat_one = { url = "https://img.icons8.com/material-rounded/48/ffffff/repeat-one.png", fallback = "R1" },
	shuffle = { url = "https://img.icons8.com/material-rounded/48/ffffff/shuffle.png", fallback = "S" },
	volume_high = { url = "https://img.icons8.com/material-rounded/48/ffffff/high-volume.png", fallback = "V" },
	volume_mute = { url = "https://img.icons8.com/material-rounded/48/ffffff/mute.png", fallback = "M" },
	thumb_up = { url = "https://img.icons8.com/material-rounded/48/ffffff/thumb-up.png", fallback = "+" },
	thumb_down = { url = "https://img.icons8.com/material-rounded/48/ffffff/thumbs-down.png", fallback = "-" },
	download = { url = "https://img.icons8.com/material-rounded/48/ffffff/download.png", fallback = "D" },
	check = { url = "https://img.icons8.com/material-rounded/48/ffffff/checkmark.png", fallback = "OK" },
	more_vert = { url = "https://img.icons8.com/material-rounded/48/ffffff/menu-2.png", fallback = ":" },
	chevron_down = { url = "https://img.icons8.com/material-rounded/48/ffffff/expand-arrow.png", fallback = "v" },
	chevron_left = { url = "https://img.icons8.com/material-rounded/48/ffffff/back.png", fallback = "<" },
	chevron_right = { url = "https://img.icons8.com/material-rounded/48/ffffff/forward.png", fallback = ">" },
	plus = { url = "https://img.icons8.com/material-rounded/48/ffffff/plus-math.png", fallback = "+" },
	pin = { url = "https://img.icons8.com/material-rounded/48/ffffff/pin.png", fallback = "*" },
	video = { url = "https://img.icons8.com/material-rounded/48/ffffff/video.png", fallback = "TV" },
	music = { url = "https://img.icons8.com/material-rounded/48/ffffff/musical-notes.png", fallback = "♪" },
	minimize = { url = "https://img.icons8.com/material-rounded/48/ffffff/minus.png", fallback = "_" },
}

local memoryCache = {}
local pendingCallbacks = {}

function Icons.getAssetAsync(name, callback)
	if memoryCache[name] then
		callback(memoryCache[name], true)
		return
	end

	local meta = ICON_MAP[name]
	if not meta then
		callback(nil, false, "?")
		return
	end

	local filePath = string.format("%s/%s.png", Config.ICONS_DIR, name)
	if Storage.fileExists(filePath) then
		local asset = Storage.getAsset(filePath)
		if asset then
			memoryCache[name] = asset
			callback(asset, true)
			return
		end
	end

	if pendingCallbacks[name] then
		table.insert(pendingCallbacks[name], callback)
		return
	end
	pendingCallbacks[name] = { callback }

	task.spawn(function()
		local bytes = Http.getBytes(meta.url)
		local asset = nil
		if bytes and #bytes > 64 then
			if Storage.writeFile(filePath, bytes) then
				asset = Storage.getAsset(filePath)
			end
		end
		if asset then
			memoryCache[name] = asset
		end
		local list = pendingCallbacks[name] or {}
		pendingCallbacks[name] = nil
		for _, cb in ipairs(list) do
			cb(asset, asset ~= nil, meta.fallback)
		end
	end)
end

function Icons.apply(imageLabel, name, color)
	imageLabel.ImageColor3 = color or Theme.Colors.TextPrimary
	local meta = ICON_MAP[name]
	local fallbackLabel = imageLabel:FindFirstChild("_Fallback")
	if not fallbackLabel then
		fallbackLabel = Instance.new("TextLabel")
		fallbackLabel.Name = "_Fallback"
		fallbackLabel.Size = UDim2.fromScale(1, 1)
		fallbackLabel.BackgroundTransparency = 1
		fallbackLabel.Font = Theme.Fonts.Bold
		fallbackLabel.TextSize = 12
		fallbackLabel.TextColor3 = color or Theme.Colors.TextPrimary
		fallbackLabel.Text = meta and meta.fallback or ""
		fallbackLabel.Visible = false
		fallbackLabel.Parent = imageLabel
	end

	Icons.getAssetAsync(name, function(asset, ok, fb)
		if not imageLabel.Parent then
			return
		end
		if ok and asset then
			imageLabel.Image = asset
			imageLabel.ImageTransparency = 0
			fallbackLabel.Visible = false
		else
			imageLabel.Image = ""
			imageLabel.ImageTransparency = 1
			fallbackLabel.Text = fb or (meta and meta.fallback) or "?"
			fallbackLabel.TextColor3 = color or Theme.Colors.TextPrimary
			fallbackLabel.Visible = true
		end
	end)
end

return Icons

end

__YTM_MODULES["ui/theme"] = function()
local Theme = {}

Theme.Colors = {
	BgPrimary = Color3.fromHex("#030303"),
	BgElevated = Color3.fromHex("#212121"),
	BgCard = Color3.fromHex("#121212"),
	BgSkeleton = Color3.fromHex("#1d1d1d"),
	BgPopup = Color3.fromHex("#282828"),
	SurfaceHover = Color3.fromRGB(255, 255, 255), -- use with BackgroundTransparency = 0.9
	SearchBg = Color3.fromRGB(255, 255, 255), -- use with BackgroundTransparency = 0.85
	SearchBgFocused = Color3.fromHex("#212121"),
	Divider = Color3.fromRGB(255, 255, 255), -- Transparency 0.88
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

Theme.Fonts = {
	Regular = Enum.Font.BuilderSans,
	Medium = Enum.Font.BuilderSansMedium,
	Bold = Enum.Font.BuilderSansBold,
}

Theme.Tweens = {
	Fast = TweenInfo.new(0.15, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
	Smooth = TweenInfo.new(0.28, Enum.EasingStyle.Quart, Enum.EasingDirection.Out),
	Slow = TweenInfo.new(0.45, Enum.EasingStyle.Sine, Enum.EasingDirection.Out),
}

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
	Components.padding(scroll, 18, 28, 32, 28)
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
				h.Font = Theme.Fonts.Bold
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
	Components.padding(scroll, 18, 28, 32, 28)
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
				lbl.Font = Theme.Fonts.Medium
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
			empty.Font = Theme.Fonts.Regular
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
	Components.padding(scroll, 18, 28, 32, 28)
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
			empty.Font = Theme.Fonts.Medium
			empty.TextSize = 15
			empty.TextColor3 = Theme.Colors.TextSecondary
			empty.Text = "No recommendations available right now. Try searching above!"
			empty.Parent = contentHolder
			return
		end

		for sIdx, sec in ipairs(sections) do
			local secFrame = Instance.new("Frame")
			secFrame.LayoutOrder = sIdx
			secFrame.Size = UDim2.new(1, 0, 0, 0)
			secFrame.AutomaticSize = Enum.AutomaticSize.Y
			secFrame.BackgroundTransparency = 1
			secFrame.Parent = contentHolder
			Components.listLayout(secFrame, Enum.FillDirection.Vertical, 12)

			local header = Instance.new("Frame")
			header.LayoutOrder = 1
			header.Size = UDim2.new(1, 0, 0, 32)
			header.BackgroundTransparency = 1
			header.Parent = secFrame

			local title = Instance.new("TextLabel")
			title.Size = UDim2.new(1, -90, 1, 0)
			title.BackgroundTransparency = 1
			title.Font = Theme.Fonts.Bold
			title.TextSize = 22
			title.TextColor3 = Theme.Colors.TextPrimary
			title.TextXAlignment = Enum.TextXAlignment.Left
			title.Text = sec.title or "Recommended"
			title.Parent = header

			if sec.layout == "grid" then
				local grid = Instance.new("Frame")
				grid.LayoutOrder = 2
				grid.Size = UDim2.new(1, 0, 0, 0)
				grid.AutomaticSize = Enum.AutomaticSize.Y
				grid.BackgroundTransparency = 1
				grid.Parent = secFrame

				local gl = Instance.new("UIGridLayout")
				gl.CellSize = UDim2.new(0.49, 0, 0, 56)
				gl.CellPadding = UDim2.fromOffset(12, 6)
				gl.SortOrder = Enum.SortOrder.LayoutOrder
				gl.Parent = grid

				for idx, item in ipairs(sec.items) do
					if idx > 8 then
						break
					end
					local isAct = Player.currentTrack and Player.currentTrack.id == item.id
					local row = Components.trackRow(grid, item, isAct, Player.loadThumb, function(t)
						Player.playTrack(t, sec.items, idx)
					end, onMore)
					row.LayoutOrder = idx
				end
			else
				local carScroll = Instance.new("ScrollingFrame")
				carScroll.LayoutOrder = 2
				carScroll.Size = UDim2.new(1, 0, 0, 232)
				carScroll.BackgroundTransparency = 1
				carScroll.BorderSizePixel = 0
				carScroll.ScrollBarThickness = 0
				carScroll.ScrollingDirection = Enum.ScrollingDirection.X
				carScroll.CanvasSize = UDim2.new(0, 0, 0, 0)
				carScroll.AutomaticCanvasSize = Enum.AutomaticSize.X
				carScroll.Parent = secFrame
				Components.listLayout(carScroll, Enum.FillDirection.Horizontal, 16)

				-- < > Carousel buttons
				local navBtns = Instance.new("Frame")
				navBtns.AnchorPoint = Vector2.new(1, 0.5)
				navBtns.Position = UDim2.new(1, 0, 0.5, 0)
				navBtns.Size = UDim2.fromOffset(72, 32)
				navBtns.BackgroundTransparency = 1
				navBtns.Parent = header
				Components.listLayout(navBtns, Enum.FillDirection.Horizontal, 6)

				Components.iconButton(navBtns, "chevron_left", 32, 16, function()
					TweenService:Create(carScroll, Theme.Tweens.Smooth, {
						CanvasPosition = Vector2.new(math.max(0, carScroll.CanvasPosition.X - 360), 0),
					}):Play()
				end)
				Components.iconButton(navBtns, "chevron_right", 32, 16, function()
					TweenService:Create(carScroll, Theme.Tweens.Smooth, {
						CanvasPosition = Vector2.new(carScroll.CanvasPosition.X + 360, 0),
					}):Play()
				end)

				for idx, item in ipairs(sec.items) do
					local c = Components.mediaCard(carScroll, item, Player.loadThumb, function(t)
						Player.playTrack(t, sec.items, idx)
					end)
					c.LayoutOrder = idx
				end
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
	songBtn.Font = Theme.Fonts.Medium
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
	videoBtn.Font = Theme.Fonts.Medium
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
		art.Visible = not isVid
		videoFrame.Visible = isVid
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
				lbl.Font = Theme.Fonts.Regular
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
			lbl.Font = Theme.Fonts.Regular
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
		b.Font = Theme.Fonts.Medium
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
	timeTip.Font = Theme.Fonts.Medium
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
		TweenService:Create(progTrack, Theme.Tweens.Fast, { Size = UDim2.new(1, 0, 0, 4) }):Play()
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
	timeLbl.Font = Theme.Fonts.Regular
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
	trackTitle.Font = Theme.Fonts.Medium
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
	trackArtist.Font = Theme.Fonts.Regular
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
	local _, expandIcon = Components.iconButton(right, "chevron_down", 34, 20, function()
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
	Components.padding(scroll, 18, 28, 32, 28)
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
				local topHeader = Instance.new("TextLabel")
				topHeader.LayoutOrder = order
				order = order + 1
				topHeader.Size = UDim2.new(1, 0, 0, 26)
				topHeader.BackgroundTransparency = 1
				topHeader.Font = Theme.Fonts.Bold
				topHeader.TextSize = 20
				topHeader.TextColor3 = Theme.Colors.TextPrimary
				topHeader.TextXAlignment = Enum.TextXAlignment.Left
				topHeader.Text = "Top result"
				topHeader.Parent = resultsWrap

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
				art.Parent = card
				Components.corner(art, Theme.Radii.Card)
				Player.loadThumb(data.topResult.id, data.topResult.thumbnail, art)

				local t = Instance.new("TextLabel")
				t.Position = UDim2.fromOffset(94, 10)
				t.Size = UDim2.new(1, -170, 0, 24)
				t.BackgroundTransparency = 1
				t.Font = Theme.Fonts.Bold
				t.TextSize = 18
				t.TextColor3 = Theme.Colors.TextPrimary
				t.TextXAlignment = Enum.TextXAlignment.Left
				t.TextTruncate = Enum.TextTruncate.AtEnd
				t.Text = data.topResult.title
				t.Parent = card

				local s = Instance.new("TextLabel")
				s.Position = UDim2.fromOffset(94, 38)
				s.Size = UDim2.new(1, -170, 0, 20)
				s.BackgroundTransparency = 1
				s.Font = Theme.Fonts.Regular
				s.TextSize = 14
				s.TextColor3 = Theme.Colors.TextSecondary
				s.TextXAlignment = Enum.TextXAlignment.Left
				s.Text = data.topResult.artist
				s.Parent = card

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
				Icons.apply(pIcon, "play", Theme.Colors.PillActiveText)

				playBtn.MouseButton1Click:Connect(function()
					Player.playTrack(data.topResult, data.items, 1)
				end)
			end

			local listHeader = Instance.new("TextLabel")
			listHeader.LayoutOrder = order
			order = order + 1
			listHeader.Size = UDim2.new(1, 0, 0, 26)
			listHeader.BackgroundTransparency = 1
			listHeader.Font = Theme.Fonts.Bold
			listHeader.TextSize = 18
			listHeader.TextColor3 = Theme.Colors.TextPrimary
			listHeader.TextXAlignment = Enum.TextXAlignment.Left
			listHeader.Text = currentType == "videos" and "Videos" or "Songs"
			listHeader.Parent = resultsWrap

			for idx, item in ipairs(data.items or {}) do
				local isAct = Player.currentTrack and Player.currentTrack.id == item.id
				local row = Components.trackRow(resultsWrap, item, isAct, Player.loadThumb, function(tr)
					Player.playTrack(tr, data.items, idx)
				end, onMore)
				row.LayoutOrder = order
				order = order + 1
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
		txt.Font = Theme.Fonts.Medium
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
	plusLbl.Font = Theme.Fonts.Medium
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
		lt.Font = Theme.Fonts.Medium
		lt.TextSize = 13
		lt.TextColor3 = Theme.Colors.TextPrimary
		lt.TextXAlignment = Enum.TextXAlignment.Left
		lt.Text = "Liked Music"
		lt.Parent = likedBtn

		local ls = Instance.new("TextLabel")
		ls.Position = UDim2.fromOffset(12, 22)
		ls.Size = UDim2.new(1, -36, 0, 16)
		ls.BackgroundTransparency = 1
		ls.Font = Theme.Fonts.Regular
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
			pt.Font = Theme.Fonts.Regular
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
	logoBtn.Size = UDim2.fromOffset(110, 36)
	logoBtn.BackgroundTransparency = 1
	logoBtn.Text = ""
	logoBtn.Parent = left
	logoBtn.MouseButton1Click:Connect(function()
		if callbacks.onLogoClick then
			callbacks.onLogoClick()
		end
	end)

	local logoCircle = Instance.new("Frame")
	logoCircle.AnchorPoint = Vector2.new(0, 0.5)
	logoCircle.Position = UDim2.fromScale(0, 0.5)
	logoCircle.Size = UDim2.fromOffset(28, 28)
	logoCircle.BackgroundColor3 = Theme.Colors.AccentRed
	logoCircle.BorderSizePixel = 0
	logoCircle.Parent = logoBtn
	Components.corner(logoCircle, Theme.Radii.Pill)

	local logoRing = Instance.new("Frame")
	logoRing.AnchorPoint = Vector2.new(0.5, 0.5)
	logoRing.Position = UDim2.fromScale(0.5, 0.5)
	logoRing.Size = UDim2.fromOffset(16, 16)
	logoRing.BackgroundTransparency = 1
	logoRing.Parent = logoCircle
	Components.corner(logoRing, Theme.Radii.Pill)
	Components.stroke(logoRing, Theme.Colors.TextPrimary, 0, 1.5)

	local logoTri = Instance.new("ImageLabel")
	logoTri.AnchorPoint = Vector2.new(0.5, 0.5)
	logoTri.Position = UDim2.fromScale(0.53, 0.5)
	logoTri.Size = UDim2.fromOffset(10, 10)
	logoTri.BackgroundTransparency = 1
	logoTri.Parent = logoRing
	Icons.apply(logoTri, "play", Theme.Colors.TextPrimary)

	local logoText = Instance.new("TextLabel")
	logoText.Position = UDim2.fromOffset(35, 0)
	logoText.Size = UDim2.new(1, -35, 1, 0)
	logoText.BackgroundTransparency = 1
	logoText.Font = Theme.Fonts.Bold
	logoText.TextSize = 20
	logoText.TextColor3 = Theme.Colors.TextPrimary
	logoText.TextXAlignment = Enum.TextXAlignment.Left
	logoText.Text = "Music"
	logoText.Parent = logoBtn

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
	input.Font = Theme.Fonts.Regular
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
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local Config = require("core/config")
local Storage = require("core/storage")
local Player = require("core/player")
local Theme = require("ui/theme")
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
		b.Font = Theme.Fonts.Medium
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

local minimized = false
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
		minimized = not minimized
		body.Visible = not minimized
		TweenService:Create(root, Theme.Tweens.Smooth, {
			Size = minimized and UDim2.fromOffset(760, Theme.Layout.TopBarHeight + Theme.Layout.PlayerBarHeight)
				or UDim2.fromOffset(980, 640),
		}):Play()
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
