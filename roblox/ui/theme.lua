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
