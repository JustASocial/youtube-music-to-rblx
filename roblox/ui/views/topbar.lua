local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local Theme = require("ui/theme")
local Icons = require("ui/icons")
local Components = require("ui/components")

local TopBar = {}

function TopBar.create(parent, rootFrame, callbacks)
	local bar = Instance.new("Frame")
	bar.Name = "TopBar"
	bar.Size = UDim2.new(1, 0, 0, Theme.Layout.TopBarHeight)
	bar.BackgroundColor3 = Theme.Colors.BgPrimary
	bar.BackgroundTransparency = 0.15
	bar.BorderSizePixel = 0
	bar.ZIndex = 10
	bar.Parent = parent

	local bottomLine = Instance.new("Frame")
	bottomLine.AnchorPoint = Vector2.new(0, 1)
	bottomLine.Position = UDim2.fromScale(0, 1)
	bottomLine.Size = UDim2.new(1, 0, 0, 1)
	bottomLine.BackgroundColor3 = Theme.Colors.Divider
	bottomLine.BackgroundTransparency = 0.88
	bottomLine.BorderSizePixel = 0
	bottomLine.Parent = bar

	-- Draggable TopBar
	local dragging = false
	local dragStart, startPos
	bar.InputBegan:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton1 then
			dragging = true
			dragStart = input.Position
			startPos = rootFrame.Position
		end
	end)
	UserInputService.InputChanged:Connect(function(input)
		if dragging and input.UserInputType == Enum.UserInputType.MouseMovement then
			local delta = input.Position - dragStart
			rootFrame.Position = UDim2.new(
				startPos.X.Scale,
				startPos.X.Offset + delta.X,
				startPos.Y.Scale,
				startPos.Y.Offset + delta.Y
			)
		end
	end)
	UserInputService.InputEnded:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton1 then
			dragging = false
		end
	end)

	-- Left: Hamburger + YTM Logo
	local left = Instance.new("Frame")
	left.Size = UDim2.fromOffset(220, Theme.Layout.TopBarHeight)
	left.BackgroundTransparency = 1
	left.Parent = bar
	Components.padding(left, 0, 0, 0, 16)
	Components.listLayout(left, Enum.FillDirection.Horizontal, 14, Enum.HorizontalAlignment.Left, Enum.VerticalAlignment.Center)

	Components.iconButton(left, "menu", 40, 22, function()
		if callbacks.onToggleSidebar then
			callbacks.onToggleSidebar()
		end
	end)

	local logoBtn = Instance.new("TextButton")
	logoBtn.Size = UDim2.fromOffset(122, 36)
	logoBtn.BackgroundTransparency = 1
	logoBtn.Text = ""
	logoBtn.Parent = left
	logoBtn.MouseButton1Click:Connect(function()
		if callbacks.onLogoClick then
			callbacks.onLogoClick()
		end
	end)

	local logoImg = Instance.new("ImageLabel")
	logoImg.AnchorPoint = Vector2.new(0, 0.5)
	logoImg.Position = UDim2.fromScale(0, 0.5)
	logoImg.Size = UDim2.fromOffset(28, 28)
	logoImg.BackgroundTransparency = 1
	logoImg.Parent = logoBtn
	Icons.apply(logoImg, "ytm_logo", nil, true)

	local logoText = Components.label(logoBtn, "Music", 20, "Bold", Theme.Colors.TextPrimary)
	logoText.Position = UDim2.fromOffset(36, 0)
	logoText.Size = UDim2.new(1, -36, 1, 0)

	-- Center: Search Box
	local searchWrap = Instance.new("Frame")
	searchWrap.AnchorPoint = Vector2.new(0.5, 0.5)
	searchWrap.Position = UDim2.fromScale(0.5, 0.5)
	searchWrap.Size = UDim2.new(0.42, 0, 0, 40)
	searchWrap.BackgroundColor3 = Theme.Colors.SearchBg
	searchWrap.BackgroundTransparency = 0.85
	searchWrap.Parent = bar
	Components.corner(searchWrap, Theme.Radii.Card)
	local searchStroke = Components.stroke(searchWrap, Theme.Colors.Divider, 0.85, 1)

	local sc = Instance.new("UISizeConstraint")
	sc.MinSize = Vector2.new(200, 40)
	sc.MaxSize = Vector2.new(480, 40)
	sc.Parent = searchWrap

	local searchIcon = Instance.new("ImageLabel")
	searchIcon.AnchorPoint = Vector2.new(0, 0.5)
	searchIcon.Position = UDim2.new(0, 14, 0.5, 0)
	searchIcon.Size = UDim2.fromOffset(18, 18)
	searchIcon.BackgroundTransparency = 1
	searchIcon.Parent = searchWrap
	Icons.apply(searchIcon, "search", Theme.Colors.TextSecondary)

	local input = Instance.new("TextBox")
	input.Position = UDim2.fromOffset(42, 0)
	input.Size = UDim2.new(1, -80, 1, 0)
	input.BackgroundTransparency = 1
	Theme.applyFont(input, "Regular")
	input.TextSize = 15
	input.TextColor3 = Theme.Colors.TextPrimary
	input.PlaceholderText = "Search songs, albums, artists..."
	input.PlaceholderColor3 = Theme.Colors.TextSecondary
	input.TextXAlignment = Enum.TextXAlignment.Left
	input.ClearTextOnFocus = false
	input.Text = ""
	input.Parent = searchWrap

	local clearBtn = Components.iconButton(searchWrap, "close", 32, 16, function()
		input.Text = ""
		if callbacks.onClearSearch then
			callbacks.onClearSearch()
		end
	end)
	clearBtn.AnchorPoint = Vector2.new(1, 0.5)
	clearBtn.Position = UDim2.new(1, -6, 0.5, 0)
	clearBtn.Visible = false

	input:GetPropertyChangedSignal("Text"):Connect(function()
		clearBtn.Visible = #input.Text > 0
	end)

	input.Focused:Connect(function()
		TweenService:Create(searchWrap, Theme.Tweens.Fast, {
			BackgroundColor3 = Theme.Colors.SearchBgFocused,
			BackgroundTransparency = 0,
		}):Play()
		TweenService:Create(searchStroke, Theme.Tweens.Fast, {
			Transparency = 0.5,
		}):Play()
	end)

	input.FocusLost:Connect(function(enterPressed)
		TweenService:Create(searchWrap, Theme.Tweens.Fast, {
			BackgroundColor3 = Theme.Colors.SearchBg,
			BackgroundTransparency = 0.85,
		}):Play()
		TweenService:Create(searchStroke, Theme.Tweens.Fast, {
			Transparency = 0.85,
		}):Play()
		if enterPressed and #input.Text > 0 and callbacks.onSearch then
			callbacks.onSearch(input.Text)
		end
	end)

	-- Right: Window controls
	local right = Instance.new("Frame")
	right.AnchorPoint = Vector2.new(1, 0.5)
	right.Position = UDim2.new(1, -12, 0.5, 0)
	right.Size = UDim2.fromOffset(84, 40)
	right.BackgroundTransparency = 1
	right.Parent = bar
	Components.listLayout(right, Enum.FillDirection.Horizontal, 6, Enum.HorizontalAlignment.Right, Enum.VerticalAlignment.Center)

	Components.iconButton(right, "minimize", 34, 18, function()
		if callbacks.onMinimize then
			callbacks.onMinimize()
		end
	end)
	Components.iconButton(right, "close", 34, 18, function()
		if callbacks.onClose then
			callbacks.onClose()
		end
	end)

	return {
		frame = bar,
		searchInput = input,
	}
end

return TopBar
