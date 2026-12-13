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
