local Config = require("core/config")
local Http = require("core/http")
local Storage = require("core/storage")
local Theme = require("ui/theme")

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
}

local memoryCache = {}
local pendingCallbacks = {}

local function resolveName(name)
	return ALIASES[name] or name
end

function Icons.getAssetAsync(name, callback)
	local iconName = resolveName(name)
	if memoryCache[iconName] then
		callback(memoryCache[iconName], true)
		return
	end

	local filePath = string.format("%s/%s_v2.png", Config.ICONS_DIR, iconName)
	if Storage.fileExists(filePath) then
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
		if bytes and #bytes > 64 then
			if Storage.writeFile(filePath, bytes) then
				asset = Storage.getAsset(filePath)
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

function Icons.apply(imageLabel, name, color, preserveColor)
	imageLabel.ScaleType = Enum.ScaleType.Fit
	if not preserveColor then
		imageLabel.ImageColor3 = color or Theme.Colors.TextPrimary
	else
		imageLabel.ImageColor3 = Color3.new(1, 1, 1)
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
