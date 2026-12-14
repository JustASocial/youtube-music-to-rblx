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
