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
