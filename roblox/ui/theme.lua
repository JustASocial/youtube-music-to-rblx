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
