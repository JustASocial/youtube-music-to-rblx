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
		fontFamily = "Gotham", -- "Gotham" | "SourceSans" | "RobotoMono" | "Ubuntu"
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
