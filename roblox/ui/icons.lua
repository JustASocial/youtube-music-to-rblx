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
