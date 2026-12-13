local UserInputService = game:GetService("UserInputService")

local Theme = require("ui/theme")
local Components = require("ui/components")
local Player = require("core/player")
local Storage = require("core/storage")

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

function SettingsView.create(parent)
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
	scroll.Visible = false
	scroll.Parent = parent
	Components.padding(scroll, 22, 28, Theme.Layout.BottomScrollPad, 28)
	Components.listLayout(scroll, Enum.FillDirection.Vertical, 18)

	local body = Instance.new("Frame")
	body.Size = UDim2.new(1, 0, 0, 0)
	body.AutomaticSize = Enum.AutomaticSize.Y
	body.BackgroundTransparency = 1
	body.Parent = scroll
	Components.listLayout(body, Enum.FillDirection.Vertical, 18)

	local capturingKey = false
	local keyCaptureConn = nil

	local function createGroup(titleText, order)
		local card = Instance.new("Frame")
		card.LayoutOrder = order
		card.Size = UDim2.new(1, 0, 0, 0)
		card.AutomaticSize = Enum.AutomaticSize.Y
		card.BackgroundColor3 = Theme.Colors.BgElevated
		card.BackgroundTransparency = 0.25
		card.Parent = body
		Components.corner(card, Theme.Radii.Card)
		Components.stroke(card, Theme.Colors.Divider, 0.88, 1)
		Components.padding(card, 16, 18, 16, 18)
		Components.listLayout(card, Enum.FillDirection.Vertical, 14)

		local heading = Components.label(card, titleText, 16, "Bold", Theme.Colors.TextPrimary)
		heading.LayoutOrder = 0
		heading.Size = UDim2.new(1, 0, 0, 22)
		return card
	end

	local function applyAndBroadcast()
		Theme.applySettings(Player.data.uiSettings)
		Player.notifyThemeChanged()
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
		Components.corner(track, Theme.Radii.Pill)

		local dot = Instance.new("Frame")
		dot.AnchorPoint = Vector2.new(0, 0.5)
		dot.Position = on and UDim2.new(1, -21, 0.5, 0) or UDim2.new(0, 3, 0.5, 0)
		dot.Size = UDim2.fromOffset(18, 18)
		dot.BackgroundColor3 = Color3.new(1, 1, 1)
		dot.BorderSizePixel = 0
		dot.Parent = track
		Components.corner(dot, Theme.Radii.Pill)

		track.MouseButton1Click:Connect(function()
			on = not on
			ui[key] = on
			track.BackgroundColor3 = on and Theme.Colors.AccentRed or Theme.Colors.SurfaceActive
			Components.tween(dot, Theme.Tweens.Fast, {
				Position = on and UDim2.new(1, -21, 0.5, 0) or UDim2.new(0, 3, 0.5, 0),
			})
			applyAndBroadcast()
		end)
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
		hit.Size = UDim2.new(1, 0, 0, 18)
		hit.BackgroundTransparency = 1
		hit.Text = ""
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
		fill.Parent = track
		Components.corner(fill, Theme.Radii.Pill)

		local dragging = false
		local function updateFromX(x, broadcast)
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
				applyAndBroadcast()
			end
		end

		hit.InputBegan:Connect(function(inp)
			if inp.UserInputType == Enum.UserInputType.MouseButton1 then
				dragging = true
				updateFromX(inp.Position.X, true)
			end
		end)
		UserInputService.InputChanged:Connect(function(inp)
			if dragging and inp.UserInputType == Enum.UserInputType.MouseMovement then
				updateFromX(inp.Position.X, true)
			end
		end)
		UserInputService.InputEnded:Connect(function(inp)
			if dragging and inp.UserInputType == Enum.UserInputType.MouseButton1 then
				dragging = false
				updateFromX(inp.Position.X, true)
			end
		end)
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
		for idx, opt in ipairs(options) do
			local selected = tostring(ui[key]) == tostring(opt)
			local chip = Components.pillChip(
				wrap,
				customLabelFn and customLabelFn(opt) or tostring(opt),
				selected,
				function()
					ui[key] = opt
					if key == "themePreset" and PRESET_META[opt] then
						ui.accentHex = PRESET_META[opt].accentHex
						ui.bgTransparency = PRESET_META[opt].bgTransparency
					end
					applyAndBroadcast()
				end
			)
			chip.LayoutOrder = idx
			if key ~= "themePreset" then
				chip.Size = UDim2.fromOffset(0, 32)
			end
		end
	end

	local rebuild

	rebuild = function()
		for _, c in ipairs(body:GetChildren()) do
			if not c:IsA("UIListLayout") then
				c:Destroy()
			end
		end

		local title = Components.label(body, "Visual Settings", 24, "Bold", Theme.Colors.TextPrimary)
		title.LayoutOrder = 0
		title.Size = UDim2.new(1, 0, 0, 30)

		local ui = Player.data.uiSettings

		-- 1. Theme & Colors
		local gTheme = createGroup("Theme & Accent", 1)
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

		for i, hex in ipairs(ACCENT_SWATCHES) do
			local sw = Instance.new("TextButton")
			sw.LayoutOrder = i
			sw.Size = UDim2.fromOffset(26, 26)
			sw.BackgroundColor3 = Theme.hexToColor3(hex)
			sw.Text = ""
			sw.AutoButtonColor = false
			sw.Parent = swatchRow
			Components.corner(sw, Theme.Radii.Pill)
			if string.upper(ui.accentHex or "") == hex then
				Components.stroke(sw, Color3.new(1, 1, 1), 0, 2)
			end
			sw.MouseButton1Click:Connect(function()
				ui.accentHex = hex
				ui.themePreset = "Custom"
				applyAndBroadcast()
			end)
		end

		local hexBox = Instance.new("TextBox")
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
		Components.stroke(hexBox, Theme.Colors.Divider, 0.82, 1)
		hexBox.FocusLost:Connect(function()
			ui.accentHex = hexBox.Text
			ui.themePreset = "Custom"
			applyAndBroadcast()
		end)

		makeToggle(gTheme, "Adaptive album ambient gradient", "Blend track cover color into Watch screen backdrop", "adaptiveGradient", 3)
		makeSlider(gTheme, "Ambient gradient intensity", "adaptiveIntensity", 0, 1, function(v)
			return string.format("%d%%", math.floor(v * 100))
		end, 4)

		-- 2. Window & Cards
		local gWin = createGroup("Window & Surface", 2)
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
		local gTyp = createGroup("Typography & Layout", 3)
		makeOptionRow(gTyp, "Font Family", { "Gotham", "SourceSans", "RobotoMono", "Ubuntu" }, "fontFamily", 1)
		makeOptionRow(gTyp, "List & Card Density", { "Compact", "Normal", "Comfortable" }, "density", 2)

		-- 4. Effects & Animations
		local gFx = createGroup("Effects & Animations", 4)
		makeOptionRow(gFx, "Animation Speed", { "Instant", "Fast", "Normal", "Slow" }, "animSpeed", 1)
		makeToggle(gFx, "Skeleton shimmer loading", "Animated highlight shimmer on loading placeholders", "shimmerEnabled", 2)
		makeToggle(gFx, "Live equalizer bars", "Animated 3-bar indicator on currently playing rows", "equalizerEnabled", 3)
		makeToggle(gFx, "Card cover hover zoom", "Subtle zoom on artwork when hovering cards", "hoverZoomEnabled", 4)

		-- 5. Notch & Controls
		local gNotch = createGroup("Top Notch & Keybinds", 5)
		makeOptionRow(
			gNotch,
			"Plasticine Top Notch Mode",
			{ "HoverExpand", "AlwaysCompact", "AlwaysExpanded", "Hidden" },
			"notchMode",
			1
		)

		local keyRow = Instance.new("Frame")
		keyRow.LayoutOrder = 2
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

		local footer = Instance.new("Frame")
		footer.LayoutOrder = 6
		footer.Size = UDim2.new(1, 0, 0, 42)
		footer.BackgroundTransparency = 1
		footer.Parent = body
		Components.listLayout(footer, Enum.FillDirection.Horizontal, 12)

		Components.pillChip(footer, "Reset Visual Defaults", false, function()
			Player.data.uiSettings = Storage.getDefaultUISettings()
			applyAndBroadcast()
			Player.toast("Reset settings to defaults")
		end)
		Components.pillChip(footer, "Clear Audio Cache", false, function()
			Player.clearDownloads()
		end)
	end

	Player.on("theme", function()
		if scroll.Visible then
			rebuild()
		end
	end)

	rebuild()

	return {
		frame = scroll,
		refresh = rebuild,
	}
end

return SettingsView
