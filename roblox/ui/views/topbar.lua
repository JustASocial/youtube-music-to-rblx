local TweenService = game:GetService("TweenService")

local Theme = require("ui/theme")
local Icons = require("ui/icons")
local Components = require("ui/components")
local Player = require("core/player")

local TopBar = {}

function TopBar.create(parent, callbacks)
	local bar = Instance.new("Frame")
	bar.Name = "TopBar"
	bar.Size = UDim2.new(1, 0, 0, Theme.Layout.TopBarHeight)
	bar.BackgroundColor3 = Theme.Colors.BgPrimary
	bar.BackgroundTransparency = math.clamp(tonumber(Theme.Settings.bgTransparency) or 0, 0, 0.5)
	bar.BorderSizePixel = 0
	bar.ZIndex = 30
	bar.Parent = parent
	local topCorner = Components.corner(bar, Theme.Radii.Window)

	-- Square bottom skirt so TopBar rounds cleanly on top corners and meets Sidebar flush below.
	local bottomSkirt = Instance.new("Frame")
	bottomSkirt.AnchorPoint = Vector2.new(0, 1)
	bottomSkirt.Position = UDim2.fromScale(0, 1)
	bottomSkirt.Size = UDim2.new(1, 0, 0, 22)
	bottomSkirt.BackgroundColor3 = Theme.Colors.BgPrimary
	bottomSkirt.BackgroundTransparency = bar.BackgroundTransparency
	bottomSkirt.BorderSizePixel = 0
	bottomSkirt.ZIndex = 29
	bottomSkirt.Parent = bar

	local bottomDivider = Instance.new("Frame")
	bottomDivider.AnchorPoint = Vector2.new(0, 1)
	bottomDivider.Position = UDim2.fromScale(0, 1)
	bottomDivider.Size = UDim2.new(1, 0, 0, 1)
	bottomDivider.BackgroundColor3 = Theme.Colors.Divider
	bottomDivider.BackgroundTransparency = Theme.Settings.strokeTransparency or 0.88
	bottomDivider.BorderSizePixel = 0
	bottomDivider.ZIndex = 31
	bottomDivider.Parent = bar

	local contentRow = Instance.new("Frame")
	contentRow.Name = "TopBarContent"
	contentRow.Position = UDim2.fromOffset(12, 0)
	contentRow.Size = UDim2.new(1, -24, 1, 0)
	contentRow.BackgroundTransparency = 1
	contentRow.ZIndex = 32
	contentRow.Parent = bar
	local contentLayout = Instance.new("UIListLayout")
	contentLayout.FillDirection = Enum.FillDirection.Horizontal
	contentLayout.HorizontalAlignment = Enum.HorizontalAlignment.Left
	contentLayout.VerticalAlignment = Enum.VerticalAlignment.Center
	contentLayout.SortOrder = Enum.SortOrder.LayoutOrder
	contentLayout.Padding = UDim.new(0, 8)
	contentLayout.Parent = contentRow
	pcall(function() contentLayout.HorizontalFlex = Enum.UIFlexAlignment.Fill end)

	-- Left: Hamburger + YouTube Music Brand
	local left = Instance.new("Frame")
	left.LayoutOrder = 1
	left.Size = UDim2.fromOffset(180, Theme.Layout.TopBarHeight)
	left.BackgroundTransparency = 1
	left.ClipsDescendants = true
	left.ZIndex = 32
	left.Parent = contentRow
	Components.listLayout(left, Enum.FillDirection.Horizontal, 10, Enum.HorizontalAlignment.Left, Enum.VerticalAlignment.Center)

	local menuBtn = Components.iconButton(left, "menu", 40, 22, function()
		if callbacks.onToggleSidebar then
			callbacks.onToggleSidebar()
		end
	end)
	menuBtn.ZIndex = 32

	local brand = Instance.new("TextButton")
	brand.Size = UDim2.fromOffset(110, 36)
	brand.BackgroundTransparency = 1
	brand.Text = ""
	brand.AutoButtonColor = false
	brand.ClipsDescendants = true
	brand.ZIndex = 32
	brand.Parent = left

	local logo = Instance.new("ImageLabel")
	logo.AnchorPoint = Vector2.new(0, 0.5)
	logo.Position = UDim2.new(0, 0, 0.5, 0)
	logo.Size = UDim2.fromOffset(26, 26)
	logo.BackgroundTransparency = 1
	logo.ZIndex = 33
	logo.Parent = brand
	Icons.apply(logo, "logo", nil, true)

	local brandText = Components.label(brand, "Music", 20, "Bold", Theme.Colors.TextPrimary)
	brandText.Position = UDim2.fromOffset(32, 0)
	brandText.Size = UDim2.new(1, -32, 1, 0)
	brandText.ZIndex = 33

	brand.MouseButton1Click:Connect(function()
		if callbacks.onHome then
			callbacks.onHome()
		end
	end)

	-- Center: Search Pill + History Dropdown
	local searchWrap = Instance.new("Frame")
	searchWrap.Name = "SearchWrap"
	searchWrap.LayoutOrder = 2
	searchWrap.Size = UDim2.new(1, 0, 0, 40)
	searchWrap.BackgroundColor3 = Theme.Colors.BgElevated
	searchWrap.BackgroundTransparency = 0.08
	searchWrap.ZIndex = 32
	searchWrap.Parent = contentRow
	pcall(function()
		local flex = Instance.new("UIFlexItem")
		flex.FlexMode = Enum.UIFlexMode.Fill
		flex.Parent = searchWrap
	end)
	Components.corner(searchWrap, Theme.Radii.Pill)
	local searchStroke = Components.stroke(searchWrap, Theme.Colors.Divider, 0.85, 1)

	local sIcon = Instance.new("ImageLabel")
	sIcon.AnchorPoint = Vector2.new(0, 0.5)
	sIcon.Position = UDim2.new(0, 14, 0.5, 0)
	sIcon.Size = UDim2.fromOffset(18, 18)
	sIcon.BackgroundTransparency = 1
	sIcon.ZIndex = 33
	sIcon.Parent = searchWrap
	Icons.apply(sIcon, "search", Theme.Colors.TextSecondary)

	local box = Instance.new("TextBox")
	box.Position = UDim2.fromOffset(42, 0)
	box.Size = UDim2.new(1, -78, 1, 0)
	box.BackgroundTransparency = 1
	box.PlaceholderText = "Search songs, albums, artists..."
	box.PlaceholderColor3 = Theme.Colors.TextMuted
	box.Text = ""
	box.TextSize = 14
	box.TextColor3 = Theme.Colors.TextPrimary
	box.TextXAlignment = Enum.TextXAlignment.Left
	box.TextTruncate = Enum.TextTruncate.AtEnd
	box.ClearTextOnFocus = false
	box.ZIndex = 33
	Theme.applyFont(box, "Regular")
	box.Parent = searchWrap

	local clearBtn = Components.iconButton(searchWrap, "close", 28, 16, function()
		box.Text = ""
		box:CaptureFocus()
	end)
	clearBtn.AnchorPoint = Vector2.new(1, 0.5)
	clearBtn.Position = UDim2.new(1, -6, 0.5, 0)
	clearBtn.Visible = false
	clearBtn.ZIndex = 33

	-- Search History Dropdown
	local dropdown = Instance.new("Frame")
	dropdown.Name = "SearchHistoryDropdown"
	dropdown.Position = UDim2.new(0, 0, 1, 6)
	dropdown.Size = UDim2.new(1, 0, 0, 0)
	dropdown.AutomaticSize = Enum.AutomaticSize.Y
	dropdown.BackgroundColor3 = Theme.Colors.BgModal
	dropdown.Visible = false
	dropdown.ZIndex = 80
	dropdown.Parent = searchWrap
	Components.corner(dropdown, Theme.Radii.Card)
	Components.stroke(dropdown, Theme.Colors.Divider, 0.82, 1)
	Components.padding(dropdown, 6, 6, 6, 6)
	Components.listLayout(dropdown, Enum.FillDirection.Vertical, 2)

	local dropdownHovering = false
	dropdown.MouseEnter:Connect(function()
		dropdownHovering = true
	end)
	dropdown.MouseLeave:Connect(function()
		dropdownHovering = false
	end)

	local function rebuildHistoryDropdown()
		for _, c in ipairs(dropdown:GetChildren()) do
			if c:IsA("TextButton") or c:IsA("TextLabel") then
				c:Destroy()
			end
		end
		local hist = Player.data.searchHistory or {}
		local qLower = string.lower(box.Text or "")
		local shown = 0
		for _, item in ipairs(hist) do
			if qLower == "" or string.find(string.lower(item), qLower, 1, true) then
				shown += 1
				if shown > 7 then
					break
				end
				local row = Instance.new("TextButton")
				row.LayoutOrder = shown
				row.Size = UDim2.new(1, 0, 0, 34)
				row.BackgroundColor3 = Theme.Colors.SurfaceHover
				row.BackgroundTransparency = 1
				row.Text = ""
				row.AutoButtonColor = false
				row.ZIndex = 81
				row.Parent = dropdown
				Components.corner(row, Theme.Radii.MiniThumb)

				local hIcon = Instance.new("ImageLabel")
				hIcon.AnchorPoint = Vector2.new(0, 0.5)
				hIcon.Position = UDim2.new(0, 10, 0.5, 0)
				hIcon.Size = UDim2.fromOffset(16, 16)
				hIcon.BackgroundTransparency = 1
				hIcon.ZIndex = 82
				hIcon.Parent = row
				Icons.apply(hIcon, "history", Theme.Colors.TextMuted)

				local txt = Components.label(row, item, 13, "Regular", Theme.Colors.TextPrimary)
				txt.Position = UDim2.fromOffset(34, 0)
				txt.Size = UDim2.new(1, -66, 1, 0)
				txt.ZIndex = 82

				local delBtn = Components.iconButton(row, "close", 24, 14, function()
					Player.removeSearchHistory(item)
					rebuildHistoryDropdown()
				end, Theme.Colors.TextMuted)
				delBtn.AnchorPoint = Vector2.new(1, 0.5)
				delBtn.Position = UDim2.new(1, -4, 0.5, 0)
				delBtn.ZIndex = 83

				row.MouseEnter:Connect(function()
					Components.tween(row, Theme.Tweens.Fast, { BackgroundTransparency = 0.9 })
				end)
				row.MouseLeave:Connect(function()
					Components.tween(row, Theme.Tweens.Fast, { BackgroundTransparency = 1 })
				end)
				row.MouseButton1Click:Connect(function()
					box.Text = item
					dropdown.Visible = false
					if callbacks.onSearch then
						callbacks.onSearch(item)
					end
				end)
			end
		end
		dropdown.Visible = shown > 0 and box:IsFocused()
	end

	box:GetPropertyChangedSignal("Text"):Connect(function()
		clearBtn.Visible = box.Text ~= ""
		if box:IsFocused() then
			rebuildHistoryDropdown()
		end
	end)

	box.Focused:Connect(function()
		Components.tween(searchStroke, Theme.Tweens.Fast, { Transparency = 0.5, Color = Theme.Colors.TextPrimary })
		Components.tween(searchWrap, Theme.Tweens.Fast, { BackgroundTransparency = 0 })
		rebuildHistoryDropdown()
	end)

	box.FocusLost:Connect(function(enterPressed)
		Components.tween(searchStroke, Theme.Tweens.Fast, { Transparency = 0.85, Color = Theme.Colors.Divider })
		Components.tween(searchWrap, Theme.Tweens.Fast, { BackgroundTransparency = 0.08 })
		if not dropdownHovering then
			dropdown.Visible = false
		else
			task.delay(0.18, function()
				if not box:IsFocused() then
					dropdown.Visible = false
				end
			end)
		end
		if enterPressed then
			dropdown.Visible = false
			local q = box.Text:gsub("^%s+", ""):gsub("%s+$", "")
			if q ~= "" and callbacks.onSearch then
				Player.addSearchHistory(q)
				callbacks.onSearch(q)
			end
		end
	end)

	-- Right: Settings, Minimize, Close
	local right = Instance.new("Frame")
	right.LayoutOrder = 3
	right.AnchorPoint = Vector2.zero
	right.Size = UDim2.fromOffset(140, Theme.Layout.TopBarHeight)
	right.BackgroundTransparency = 1
	right.ClipsDescendants = true
	right.ZIndex = 32
	right.Parent = contentRow
	Components.listLayout(right, Enum.FillDirection.Horizontal, 6, Enum.HorizontalAlignment.Right, Enum.VerticalAlignment.Center)

	local setBtn = Components.iconButton(right, "settings", 34, 19, function()
		if callbacks.onSettings then
			callbacks.onSettings()
		end
	end, Theme.Colors.TextSecondary)
	setBtn.ZIndex = 32

	local minBtn = Components.iconButton(right, "minimize", 34, 18, function()
		if callbacks.onMinimize then
			callbacks.onMinimize()
		end
	end, Theme.Colors.TextSecondary)
	minBtn.ZIndex = 32

	local closeBtn = Components.iconButton(right, "close", 34, 18, function()
		if callbacks.onClose then
			callbacks.onClose()
		end
	end, Theme.Colors.TextSecondary)
	closeBtn.ZIndex = 32

	local function applyResponsive(windowWidth)
		local compact = windowWidth < 780
		local leftWidth = compact and 160 or 180
		local rightWidth = compact and 120 or 140
		left.Size = UDim2.fromOffset(leftWidth, Theme.Layout.TopBarHeight)
		right.Size = UDim2.fromOffset(rightWidth, Theme.Layout.TopBarHeight)
		local available = math.max(160, windowWidth - 24 - leftWidth - rightWidth - 16)
		searchWrap.Size = UDim2.fromOffset(available, 40)
		box.PlaceholderText = compact and "Search music" or "Search songs, albums, artists..."
	end
	contentRow:GetPropertyChangedSignal("AbsoluteSize"):Connect(function()
		applyResponsive(bar.AbsoluteSize.X)
	end)
	applyResponsive(parent.AbsoluteSize.X)

	return {
		frame = bar,
		applyResponsive = applyResponsive,
		focusSearch = function()
			box:CaptureFocus()
		end,
		setQuery = function(text)
			box.Text = text or ""
			clearBtn.Visible = box.Text ~= ""
		end,
		applyTheme = function()
			local bgT = math.clamp(tonumber(Theme.Settings.bgTransparency) or 0, 0, 0.5)
			bar.BackgroundColor3 = Theme.Colors.BgPrimary
			bar.BackgroundTransparency = bgT
			bottomSkirt.BackgroundColor3 = Theme.Colors.BgPrimary
			bottomSkirt.BackgroundTransparency = bgT
			topCorner.CornerRadius = Theme.Radii.Window
			bottomDivider.BackgroundColor3 = Theme.Colors.Divider
			bottomDivider.BackgroundTransparency = Theme.Settings.strokeTransparency or 0.88
			searchWrap.BackgroundColor3 = Theme.Colors.BgElevated
			dropdown.BackgroundColor3 = Theme.Colors.BgModal
			brandText.TextColor3 = Theme.Colors.TextPrimary
			Theme.applyFont(brandText, "Bold")
			Theme.applyFont(box, "Regular")
			box.TextColor3 = Theme.Colors.TextPrimary
			box.PlaceholderColor3 = Theme.Colors.TextMuted
		end,
	}
end

return TopBar
