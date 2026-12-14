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

function SettingsView.create(parent, callbacks)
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
	local isDraggingSlider = false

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

	local function applyAndBroadcast(fromSlider)
		Theme.applySettings(Player.data.uiSettings)
		if fromSlider then
			isDraggingSlider = true
		end
		Player.notifyThemeChanged()
		if fromSlider then
			-- keep isDraggingSlider managed by mouse up
		end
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
		hit.Size = UDim2.new(1, 0, 0, 20)
		hit.BackgroundTransparency = 1
		hit.Text = ""
		hit.Active = true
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

		local knob = Instance.new("Frame")
		knob.AnchorPoint = Vector2.new(0.5, 0.5)
		knob.Position = UDim2.fromScale(1, 0.5)
		knob.Size = UDim2.fromOffset(12, 12)
		knob.BackgroundColor3 = Color3.new(1, 1, 1)
		knob.BorderSizePixel = 0
		knob.Parent = fill
		Components.corner(knob, Theme.Radii.Pill)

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
				applyAndBroadcast(true)
			end
		end

		hit.MouseButton1Down:Connect(function(x)
			dragging = true
			isDraggingSlider = true
			updateFromX(x, true)
		end)
		UserInputService.InputChanged:Connect(function(inp)
			if dragging and inp.UserInputType == Enum.UserInputType.MouseMovement then
				updateFromX(inp.Position.X, true)
			end
		end)
		UserInputService.InputEnded:Connect(function(inp)
			if dragging and inp.UserInputType == Enum.UserInputType.MouseButton1 then
				dragging = false
				isDraggingSlider = false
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
		local gNotch = createGroup("Mini-Player, Feed & Keybinds", 5)
		makeOptionRow(
			gNotch,
			"Plasticine Notch Mode",
			{ "HoverExpand", "AlwaysCompact", "AlwaysExpanded", "Hidden" },
			"notchMode",
			1
		)

		-- Mini-player Edge Position (Top / Bottom / Left / Right)
		local edgeRow = Instance.new("Frame")
		edgeRow.LayoutOrder = 2
		edgeRow.Size = UDim2.new(1, 0, 0, 56)
		edgeRow.BackgroundTransparency = 1
		edgeRow.Parent = gNotch

		local edgeLbl = Components.label(edgeRow, "Mini-Player Edge Position", 13, "Medium", Theme.Colors.TextPrimary)
		edgeLbl.Size = UDim2.new(1, 0, 0, 18)

		local edgeChips = Instance.new("Frame")
		edgeChips.Position = UDim2.fromOffset(0, 22)
		edgeChips.Size = UDim2.new(1, 0, 0, 32)
		edgeChips.BackgroundTransparency = 1
		edgeChips.Parent = edgeRow
		Components.listLayout(edgeChips, Enum.FillDirection.Horizontal, 8)

		for idx, edge in ipairs({ "Top", "Bottom", "Left", "Right" }) do
			local sel = (Player.data.settings.notchPosition or "Top") == edge
			local c = Components.pillChip(edgeChips, edge, sel, function()
				Player.data.settings.notchPosition = edge
				Storage.saveData(Player.data)
				if callbacks and callbacks.onNotchPosition then
					callbacks.onNotchPosition(edge)
				end
				rebuild()
			end)
			c.LayoutOrder = idx
			c.Size = UDim2.fromOffset(0, 28)
		end

		-- Auto-load Home toggle
		local autoRow = Instance.new("Frame")
		autoRow.LayoutOrder = 3
		autoRow.Size = UDim2.new(1, 0, 0, 40)
		autoRow.BackgroundTransparency = 1
		autoRow.Parent = gNotch

		local autoLbl = Components.label(autoRow, "Auto-load Home feed on scroll", 14, "Medium", Theme.Colors.TextPrimary)
		autoLbl.Size = UDim2.new(1, -70, 0, 20)
		local autoSub = Components.label(autoRow, "When off, click 'Show more' at bottom of Home", 12, "Regular", Theme.Colors.TextSecondary)
		autoSub.Position = UDim2.fromOffset(0, 20)
		autoSub.Size = UDim2.new(1, -70, 0, 16)

		local autoOn = Player.data.settings.autoLoadHome == true
		local autoBtn = Components.pillChip(autoRow, autoOn and "ON" or "OFF", autoOn, function()
			Player.data.settings.autoLoadHome = not (Player.data.settings.autoLoadHome == true)
			Storage.saveData(Player.data)
			rebuild()
		end)
		autoBtn.AnchorPoint = Vector2.new(1, 0.5)
		autoBtn.Position = UDim2.fromScale(1, 0.5)
		autoBtn.Size = UDim2.fromOffset(0, 28)

		local keyRow = Instance.new("Frame")
		keyRow.LayoutOrder = 4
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

		-- 6. FPS Mode & Smart Cursor Unlocker
		local gFps = createGroup("FPS Mode & Smart Cursor Unlocker", 6)
		local fpsRow = Instance.new("Frame")
		fpsRow.LayoutOrder = 1
		fpsRow.Size = UDim2.new(1, 0, 0, 42)
		fpsRow.BackgroundTransparency = 1
		fpsRow.Parent = gFps

		local fpsLbl = Components.label(fpsRow, "FPS Mode (Unlock cursor when UI open)", 14, "Medium", Theme.Colors.TextPrimary)
		fpsLbl.Size = UDim2.new(1, -76, 0, 20)
		local fpsSub = Components.label(fpsRow, "Prevents FPS camera locks from trapping your mouse", 12, "Regular", Theme.Colors.TextSecondary)
		fpsSub.Position = UDim2.fromOffset(0, 20)
		fpsSub.Size = UDim2.new(1, -76, 0, 16)

		local fpsOn = Player.data.settings.fpsMode == true
		local fpsBtn = Components.pillChip(fpsRow, fpsOn and "ON" or "OFF", fpsOn, function()
			Player.data.settings.fpsMode = not (Player.data.settings.fpsMode == true)
			Storage.saveData(Player.data)
			rebuild()
		end)
		fpsBtn.AnchorPoint = Vector2.new(1, 0.5)
		fpsBtn.Position = UDim2.fromScale(1, 0.5)
		fpsBtn.Size = UDim2.fromOffset(0, 28)

		local fpsKeyRow = Instance.new("Frame")
		fpsKeyRow.LayoutOrder = 2
		fpsKeyRow.Size = UDim2.new(1, 0, 0, 38)
		fpsKeyRow.BackgroundTransparency = 1
		fpsKeyRow.Parent = gFps

		local fkLbl = Components.label(fpsKeyRow, "Cursor Unlock Keybind", 14, "Medium", Theme.Colors.TextPrimary)
		fkLbl.Size = UDim2.new(1, -150, 1, 0)

		local fkBtn = Components.pillChip(fpsKeyRow, tostring(Player.data.settings.fpsUnlockKey or "KeypadNine"), false)
		fkBtn.AnchorPoint = Vector2.new(1, 0.5)
		fkBtn.Position = UDim2.fromScale(1, 0.5)
		fkBtn.Size = UDim2.fromOffset(0, 32)
		fkBtn.MouseButton1Click:Connect(function()
			if capturingKey then
				return
			end
			capturingKey = true
			local txtLbl = fkBtn:FindFirstChildOfClass("TextLabel")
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
				Player.data.settings.fpsUnlockKey = inp.KeyCode.Name
				Storage.saveData(Player.data)
				rebuild()
			end)
		end)

		-- 7. Audio & Privacy / Telemetry
		local gAudio = createGroup("Audio & Telemetry", 7)
		local shareRow = Instance.new("Frame")
		shareRow.LayoutOrder = 1
		shareRow.Size = UDim2.new(1, 0, 0, 42)
		shareRow.BackgroundTransparency = 1
		shareRow.Parent = gAudio
		local shareLbl = Components.label(shareRow, "Share anonymous global telemetry", 14, "Medium", Theme.Colors.TextPrimary)
		shareLbl.Size = UDim2.new(1, -76, 0, 20)
		local shareSub = Components.label(shareRow, "Contributes plays/likes to Community Favorites", 12, "Regular", Theme.Colors.TextSecondary)
		shareSub.Position = UDim2.fromOffset(0, 20)
		shareSub.Size = UDim2.new(1, -76, 0, 16)
		local shareOn = Player.data.settings.shareTelemetry ~= false
		local shareBtn = Components.pillChip(shareRow, shareOn and "ON" or "OFF", shareOn, function()
			Player.data.settings.shareTelemetry = not (Player.data.settings.shareTelemetry ~= false)
			Storage.saveData(Player.data)
			rebuild()
		end)
		shareBtn.AnchorPoint = Vector2.new(1, 0.5)
		shareBtn.Position = UDim2.fromScale(1, 0.5)
		shareBtn.Size = UDim2.fromOffset(0, 28)

		local privBtns = Instance.new("Frame")
		privBtns.LayoutOrder = 2
		privBtns.Size = UDim2.new(1, 0, 0, 34)
		privBtns.BackgroundTransparency = 1
		privBtns.Parent = gAudio
		Components.listLayout(privBtns, Enum.FillDirection.Horizontal, 10)
		Components.pillChip(privBtns, "Clear Search History", false, function()
			Player.data.searchHistory = {}
			Storage.saveData(Player.data)
			Player.toast("Search history cleared")
		end).Size = UDim2.fromOffset(0, 28)
		Components.pillChip(privBtns, "Clear Play History", false, function()
			Player.data.history = {}
			Storage.saveData(Player.data)
			Player.toast("Listening history cleared")
		end).Size = UDim2.fromOffset(0, 28)

		-- 8. Cache Manager (Visual Storage Card + Track Cards)
		local gCache = createGroup("Cache Manager", 8)
		local stats = Player.getCacheStats()
		local usedMB = stats.usedBytes / (1024 * 1024)
		local limitMB = stats.limitMB
		local limitStr = limitMB <= 0 and "Unlimited" or (limitMB >= 1024 and string.format("%.1f GB", limitMB / 1024) or string.format("%d MB", limitMB))

		local summaryCard = Instance.new("Frame")
		summaryCard.LayoutOrder = 1
		summaryCard.Size = UDim2.new(1, 0, 0, 68)
		summaryCard.BackgroundColor3 = Theme.Colors.BgPrimary
		summaryCard.BackgroundTransparency = 0.25
		summaryCard.Parent = gCache
		Components.corner(summaryCard, Theme.Radii.Card)
		Components.stroke(summaryCard, Theme.Colors.Divider, 0.86, 1)
		Components.padding(summaryCard, 12, 14, 12, 14)

		local bigUsed = Components.label(summaryCard, string.format("%.2f MB", usedMB), 20, "Bold", Theme.Colors.TextPrimary)
		bigUsed.Size = UDim2.new(0.6, 0, 0, 24)

		local badge = Components.label(
			summaryCard,
			string.format("Limit: %s  •  %d tracks", limitStr, #stats.items),
			12,
			"Medium",
			Theme.Colors.TextSecondary
		)
		badge.AnchorPoint = Vector2.new(1, 0)
		badge.Position = UDim2.fromScale(1, 0)
		badge.Size = UDim2.new(0.45, 0, 0, 22)
		badge.TextXAlignment = Enum.TextXAlignment.Right

		local barBg = Instance.new("Frame")
		barBg.AnchorPoint = Vector2.new(0, 1)
		barBg.Position = UDim2.fromScale(0, 1)
		barBg.Size = UDim2.new(1, 0, 0, 8)
		barBg.BackgroundColor3 = Theme.Colors.BgElevated
		barBg.Parent = summaryCard
		Components.corner(barBg, Theme.Radii.Pill)

		local barFill = Instance.new("Frame")
		local pct = limitMB > 0 and math.clamp(usedMB / limitMB, 0.02, 1) or 0.08
		barFill.Size = UDim2.new(pct, 0, 1, 0)
		barFill.BackgroundColor3 = pct > 0.85 and Theme.Colors.AccentRed or Color3.fromHex("#3EA6FF")
		barFill.Parent = barBg
		Components.corner(barFill, Theme.Radii.Pill)

		local limitRow = Instance.new("Frame")
		limitRow.LayoutOrder = 2
		limitRow.Size = UDim2.new(1, 0, 0, 34)
		limitRow.BackgroundTransparency = 1
		limitRow.Parent = gCache
		Components.listLayout(limitRow, Enum.FillDirection.Horizontal, 6)

		for idx, preset in ipairs({
			{ mb = 50, label = "50 MB" },
			{ mb = 100, label = "100 MB" },
			{ mb = 500, label = "500 MB" },
			{ mb = 1024, label = "1 GB" },
			{ mb = 10240, label = "10 GB" },
			{ mb = -1, label = "Unlimited" },
		}) do
			local c = Components.pillChip(limitRow, preset.label, limitMB == preset.mb, function()
				Player.data.settings.cacheLimitMB = preset.mb
				Storage.saveData(Player.data)
				Player.enforceCacheLimit()
				rebuild()
			end)
			c.LayoutOrder = idx
			c.Size = UDim2.fromOffset(0, 28)
		end

		local customRow = Instance.new("Frame")
		customRow.LayoutOrder = 3
		customRow.Size = UDim2.new(1, 0, 0, 34)
		customRow.BackgroundTransparency = 1
		customRow.Parent = gCache

		local customBox = Instance.new("TextBox")
		customBox.Size = UDim2.fromOffset(148, 30)
		customBox.BackgroundColor3 = Theme.Colors.BgPrimary
		customBox.PlaceholderText = "Custom MB (e.g. 2048)"
		customBox.PlaceholderColor3 = Theme.Colors.TextMuted
		customBox.Text = ""
		customBox.TextSize = 12
		customBox.TextColor3 = Theme.Colors.TextPrimary
		Theme.applyFont(customBox, "Regular")
		customBox.Parent = customRow
		Components.corner(customBox, Theme.Radii.Card)
		Components.padding(customBox, 0, 10, 0, 10)

		local applyCustom = Components.pillChip(customRow, "Set Limit", false, function()
			local n = tonumber(customBox.Text)
			if n and n >= 10 then
				Player.data.settings.cacheLimitMB = math.floor(n)
				Storage.saveData(Player.data)
				Player.enforceCacheLimit()
				rebuild()
			end
		end)
		applyCustom.Position = UDim2.fromOffset(156, 0)
		applyCustom.Size = UDim2.fromOffset(0, 30)

		for idx, item in ipairs(stats.items) do
			if idx > 15 then
				break
			end
			local cRow = Instance.new("Frame")
			cRow.LayoutOrder = 3 + idx
			cRow.Size = UDim2.new(1, 0, 0, 48)
			cRow.BackgroundColor3 = Theme.Colors.BgPrimary
			cRow.BackgroundTransparency = 0.35
			cRow.Parent = gCache
			Components.corner(cRow, Theme.Radii.Card)
			Components.stroke(cRow, Theme.Colors.Divider, 0.9, 1)
			Components.padding(cRow, 6, 10, 6, 10)

			local thumb = Instance.new("ImageLabel")
			thumb.Size = UDim2.fromOffset(36, 36)
			thumb.BackgroundColor3 = Theme.Colors.BgCard
			thumb.ScaleType = Enum.ScaleType.Crop
			thumb.Parent = cRow
			Components.corner(thumb, Theme.Radii.MiniThumb)
			Player.loadThumb(item.id, nil, thumb)

			local cTitle = Components.label(cRow, item.title, 13, "SemiBold", Theme.Colors.TextPrimary)
			cTitle.Position = UDim2.fromOffset(46, 2)
			cTitle.Size = UDim2.new(1, -144, 0, 18)

			local cArt = Components.label(cRow, item.artist, 11, "Regular", Theme.Colors.TextSecondary)
			cArt.Position = UDim2.fromOffset(46, 20)
			cArt.Size = UDim2.new(1, -144, 0, 14)

			local szStr = item.bytes >= 1048576 and string.format("%.2f MB", item.bytes / 1048576) or string.format("%d KB", math.floor(item.bytes / 1024))
			local szBadge = Components.label(cRow, szStr, 11, "Bold", Theme.Colors.TextPrimary)
			szBadge.AnchorPoint = Vector2.new(1, 0.5)
			szBadge.Position = UDim2.new(1, -34, 0.5, 0)
			szBadge.Size = UDim2.fromOffset(62, 22)
			szBadge.BackgroundColor3 = Theme.Colors.BgElevated
			szBadge.BackgroundTransparency = 0.2
			szBadge.TextXAlignment = Enum.TextXAlignment.Center
			Components.corner(szBadge, Theme.Radii.Pill)

			local delIc = Components.iconButton(cRow, "delete", 28, 16, function()
				Player.deleteCachedTrack(item.id)
				rebuild()
			end, Theme.Colors.AccentRed)
			delIc.AnchorPoint = Vector2.new(1, 0.5)
			delIc.Position = UDim2.fromScale(1, 0.5)
		end

		local footer = Instance.new("Frame")
		footer.LayoutOrder = 9
		footer.Size = UDim2.new(1, 0, 0, 42)
		footer.BackgroundTransparency = 1
		footer.Parent = body
		Components.listLayout(footer, Enum.FillDirection.Horizontal, 12)

		Components.pillChip(footer, "Reset Visual Defaults", false, function()
			Player.data.uiSettings = Storage.getDefaultUISettings()
			applyAndBroadcast()
			Player.toast("Reset settings to defaults")
		end)
		Components.pillChip(footer, "Clear All Cache", false, function()
			Player.clearCache()
			rebuild()
		end)
	end

	Player.on("theme", function()
		if scroll.Visible and not isDraggingSlider then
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
