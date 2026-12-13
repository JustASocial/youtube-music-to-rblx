local Players = game:GetService("Players")
local CoreGui = game:GetService("CoreGui")
local GuiService = game:GetService("GuiService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local Config = require("core/config")
local Storage = require("core/storage")
local Player = require("core/player")
local Theme = require("ui/theme")
local Icons = require("ui/icons")
local Components = require("ui/components")

local TopBar = require("ui/views/topbar")
local Sidebar = require("ui/views/sidebar")
local HomeView = require("ui/views/home")
local SearchView = require("ui/views/search")
local ExploreLibrary = require("ui/views/explore_library")
local NowPlaying = require("ui/views/now_playing")
local PlayerBar = require("ui/views/player_bar")

local function getGuiParent()
	local ok, cg = pcall(function()
		return (gethui and gethui()) or CoreGui
	end)
	if ok and cg then
		return cg
	end
	local lp = Players.LocalPlayer
	return lp and lp:WaitForChild("PlayerGui")
end

local guiParent = getGuiParent()
local existing = guiParent:FindFirstChild(Config.APP_NAME)
if existing then
	existing:Destroy()
end

Player.init()

local screenGui = Instance.new("ScreenGui")
screenGui.Name = Config.APP_NAME
screenGui.ResetOnSpawn = false
screenGui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
screenGui.Parent = guiParent

local root = Instance.new("Frame")
root.Name = "MainWindow"
root.AnchorPoint = Vector2.new(0.5, 0.5)
root.Position = UDim2.fromScale(0.5, 0.5)
root.Size = UDim2.fromOffset(980, 640)
root.BackgroundColor3 = Theme.Colors.BgPrimary
root.ClipsDescendants = true
root.Parent = screenGui
Components.corner(root, Theme.Radii.Popup)
Components.stroke(root, Theme.Colors.Divider, 0.85, 1)

local sizeConstraint = Instance.new("UISizeConstraint")
sizeConstraint.MinSize = Vector2.new(760, 480)
sizeConstraint.MaxSize = Vector2.new(1400, 900)
sizeConstraint.Parent = root

-- Ambient UIGradient Background
local ambientBg = Instance.new("Frame")
ambientBg.Name = "AmbientBackground"
ambientBg.Size = UDim2.new(1, 0, 0.55, 0)
ambientBg.BackgroundColor3 = Color3.new(1, 1, 1)
ambientBg.BackgroundTransparency = 0.65
ambientBg.BorderSizePixel = 0
ambientBg.ZIndex = 0
ambientBg.Parent = root

local ambientGrad = Instance.new("UIGradient")
ambientGrad.Rotation = 90
ambientGrad.Color = ColorSequence.new({
	ColorSequenceKeypoint.new(0, Theme.Colors.BgElevated),
	ColorSequenceKeypoint.new(1, Theme.Colors.BgPrimary),
})
ambientGrad.Transparency = NumberSequence.new({
	NumberSequenceKeypoint.new(0, 0.35),
	NumberSequenceKeypoint.new(1, 1),
})
ambientGrad.Parent = ambientBg

-- Toast Container (Bottom-Left above PlayerBar)
local toastContainer = Instance.new("Frame")
toastContainer.Name = "ToastContainer"
toastContainer.AnchorPoint = Vector2.new(0, 1)
toastContainer.Position = UDim2.new(0, 20, 1, -(Theme.Layout.PlayerBarHeight + 16))
toastContainer.Size = UDim2.fromOffset(360, 48)
toastContainer.BackgroundTransparency = 1
toastContainer.ZIndex = 60
toastContainer.Parent = root

Player.on("toast", function(msg)
	Components.showToast(toastContainer, msg)
end)

Player.on("ambient", function(col)
	ambientGrad.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, col),
		ColorSequenceKeypoint.new(1, Theme.Colors.BgPrimary),
	})
end)

-- Context Menu (3-dots)
local contextMenu = Instance.new("Frame")
contextMenu.Name = "ContextMenu"
contextMenu.Size = UDim2.fromOffset(200, 0)
contextMenu.AutomaticSize = Enum.AutomaticSize.Y
contextMenu.BackgroundColor3 = Theme.Colors.BgPopup
contextMenu.Visible = false
contextMenu.ZIndex = 70
contextMenu.Parent = root
Components.corner(contextMenu, Theme.Radii.Popup)
Components.stroke(contextMenu, Theme.Colors.Divider, 0.85, 1)
Components.padding(contextMenu, 6, 6, 6, 6)
Components.listLayout(contextMenu, Enum.FillDirection.Vertical, 2)

local sidebarRef
local function openContextMenu(track, anchorObj)
	for _, c in ipairs(contextMenu:GetChildren()) do
		if c:IsA("TextButton") then
			c:Destroy()
		end
	end

	local function addAction(label, fn)
		local b = Instance.new("TextButton")
		b.Size = UDim2.new(1, 0, 0, 34)
		b.BackgroundColor3 = Theme.Colors.SurfaceHover
		b.BackgroundTransparency = 1
		Theme.applyFont(b, "Medium")
		b.TextSize = 13
		b.TextColor3 = Theme.Colors.TextPrimary
		b.TextXAlignment = Enum.TextXAlignment.Left
		b.Text = label
		b.ZIndex = 71
		b.Parent = contextMenu
		Components.corner(b, Theme.Radii.Card)
		Components.padding(b, 0, 10, 0, 10)
		b.MouseEnter:Connect(function()
			b.BackgroundTransparency = 0.9
		end)
		b.MouseLeave:Connect(function()
			b.BackgroundTransparency = 1
		end)
		b.MouseButton1Click:Connect(function()
			contextMenu.Visible = false
			fn()
		end)
	end

	addAction("Download locally", function()
		Player.downloadTrack(track)
	end)
	addAction(Player.isLiked(track.id) and "Remove from Liked" or "Add to Liked", function()
		Player.toggleLike(track)
	end)
	if #(Player.data.playlists or {}) > 0 then
		local firstPl = Player.data.playlists[1]
		addAction("Add to " .. firstPl.name, function()
			table.insert(firstPl.tracks, {
				id = track.id,
				title = track.title,
				artist = track.artist,
				duration = track.duration,
				thumbnail = track.thumbnail,
			})
			Storage.saveData(Player.data)
			if sidebarRef then
				sidebarRef.refreshPlaylists()
			end
			Components.showToast(toastContainer, "Added to " .. firstPl.name)
		end)
	end
	addAction("Copy Video ID", function()
		if type(setclipboard) == "function" then
			pcall(setclipboard, track.id)
			Components.showToast(toastContainer, "Copied ID: " .. track.id)
		else
			Components.showToast(toastContainer, "ID: " .. track.id)
		end
	end)

	local ax = anchorObj.AbsolutePosition.X - root.AbsolutePosition.X
	local ay = anchorObj.AbsolutePosition.Y - root.AbsolutePosition.Y
	contextMenu.Position = UDim2.fromOffset(
		math.clamp(ax + anchorObj.AbsoluteSize.X - 200, 12, root.AbsoluteSize.X - 212),
		math.clamp(ay - 110, 72, root.AbsoluteSize.Y - 210)
	)
	contextMenu.Visible = true
end

-- Body Layout (between TopBar and BottomPlayerBar)
local body = Instance.new("Frame")
body.Name = "Body"
body.Position = UDim2.fromOffset(0, Theme.Layout.TopBarHeight)
body.Size = UDim2.new(1, 0, 1, -(Theme.Layout.TopBarHeight + Theme.Layout.PlayerBarHeight))
body.BackgroundTransparency = 1
body.ZIndex = 2
body.Parent = root

local contentArea = Instance.new("Frame")
contentArea.Name = "ContentArea"
contentArea.Position = UDim2.fromOffset(
	Player.data.settings.sidebarExpanded ~= false and Theme.Layout.SidebarExpanded or Theme.Layout.SidebarCollapsed,
	0
)
contentArea.Size = UDim2.new(
	1,
	-(Player.data.settings.sidebarExpanded ~= false and Theme.Layout.SidebarExpanded or Theme.Layout.SidebarCollapsed),
	1,
	0
)
contentArea.BackgroundTransparency = 1
contentArea.ClipsDescendants = true
contentArea.Parent = body

local homeView = HomeView.create(contentArea, openContextMenu)
local searchView = SearchView.create(contentArea, openContextMenu)
local exploreView = ExploreLibrary.createExplore(contentArea, openContextMenu)
local libraryView = ExploreLibrary.createLibrary(contentArea, openContextMenu)
local nowPlayingView = NowPlaying.create(body, openContextMenu)

local function showView(name)
	homeView.frame.Visible = name == "home"
	searchView.frame.Visible = name == "search"
	exploreView.frame.Visible = name == "explore"
	libraryView.frame.Visible = name == "library"
	if name == "explore" then
		exploreView.load()
	elseif name == "library" then
		libraryView.refresh()
	end
	if sidebarRef and (name == "home" or name == "explore" or name == "library") then
		sidebarRef.setActive(name)
	end
	if nowPlayingView.isOpen() then
		nowPlayingView.setOpen(false)
	end
end

sidebarRef = Sidebar.create(body, {
	onNavigate = showView,
	onToast = function(msg)
		Components.showToast(toastContainer, msg)
	end,
	onOpenPlaylist = function(pl)
		if pl.tracks and #pl.tracks > 0 then
			Player.playTrack(pl.tracks[1], pl.tracks, 1)
		else
			showView("library")
		end
	end,
})
sidebarRef.setActive("home")

-- Top-Edge Attached MacBook-Style Notch (Dynamic Island)
-- GuiService inset is subtracted so the notch hugs the physical top edge (y = 0
-- on screen), instead of floating ~36px lower inside the safe area.
local guiInsetY = 0
do
	local ok, inset = pcall(function()
		return GuiService:GetGuiInset()
	end)
	if ok and typeof(inset) == "Vector2" then
		guiInsetY = inset.Y
	end
end
local NOTCH_REST_Y = -guiInsetY

local notch = Instance.new("ImageButton")
notch.Name = "TopNotch"
notch.AnchorPoint = Vector2.new(0.5, 0)
notch.Position = UDim2.new(0.5, 0, 0, NOTCH_REST_Y)
notch.Size = UDim2.fromOffset(256, 56)
notch.BackgroundTransparency = 1
notch.ScaleType = Enum.ScaleType.Fit
notch.AutoButtonColor = false
notch.Visible = false
notch.ZIndex = 90
notch.Parent = screenGui
Icons.apply(notch, "notch", nil, true)

local notchContent = Instance.new("Frame")
notchContent.Position = UDim2.fromOffset(36, 4)
notchContent.Size = UDim2.new(1, -72, 1, -14)
notchContent.BackgroundTransparency = 1
notchContent.Parent = notch
Components.listLayout(notchContent, Enum.FillDirection.Horizontal, 8, Enum.HorizontalAlignment.Center, Enum.VerticalAlignment.Center)

local notchLogo = Instance.new("ImageLabel")
notchLogo.LayoutOrder = 1
notchLogo.Size = UDim2.fromOffset(20, 20)
notchLogo.BackgroundTransparency = 1
notchLogo.Parent = notchContent
Icons.apply(notchLogo, "ytm_logo", nil, true)

local notchEq = Components.equalizer(notchContent)
notchEq.LayoutOrder = 2
notchEq.Visible = false

local notchTitle = Components.label(notchContent, "YouTube Music", 13, "SemiBold", Theme.Colors.TextPrimary)
notchTitle.LayoutOrder = 3
notchTitle.Size = UDim2.new(1, -56, 0, 20)

Player.on("track", function(track)
	if track then
		notchTitle.Text = track.title or "YouTube Music"
	end
end)
Player.on("state", function()
	notchEq.Visible = Player.isPlaying
end)

local minimized = false
local function setMinimized(state)
	minimized = state
	if minimized then
		local twOut = TweenService:Create(root, Theme.Tweens.Smooth, {
			Position = UDim2.new(0.5, 0, 0, -340),
			Size = UDim2.fromOffset(320, 64),
		})
		twOut:Play()
		twOut.Completed:Connect(function()
			if minimized then
				root.Visible = false
			end
		end)
		notch.Visible = true
		notch.Position = UDim2.new(0.5, 0, 0, NOTCH_REST_Y - 60)
		TweenService:Create(notch, Theme.Tweens.Spring, {
			Position = UDim2.new(0.5, 0, 0, NOTCH_REST_Y),
		}):Play()
	else
		TweenService:Create(notch, Theme.Tweens.Fast, {
			Position = UDim2.new(0.5, 0, 0, NOTCH_REST_Y - 60),
		}):Play()
		task.delay(0.16, function()
			if not minimized then
				notch.Visible = false
			end
		end)
		root.Visible = true
		root.Position = UDim2.new(0.5, 0, 0, -240)
		root.Size = UDim2.fromOffset(320, 64)
		TweenService:Create(root, Theme.Tweens.Spring, {
			Position = UDim2.fromScale(0.5, 0.5),
			Size = UDim2.fromOffset(980, 640),
		}):Play()
	end
end

notch.MouseEnter:Connect(function()
	if minimized then
		TweenService:Create(notch, Theme.Tweens.Fast, {
			Position = UDim2.new(0.5, 0, 0, NOTCH_REST_Y + 5),
		}):Play()
	end
end)
notch.MouseLeave:Connect(function()
	if minimized then
		TweenService:Create(notch, Theme.Tweens.Fast, {
			Position = UDim2.new(0.5, 0, 0, NOTCH_REST_Y),
		}):Play()
	end
end)
notch.MouseButton1Click:Connect(function()
	setMinimized(false)
end)

TopBar.create(root, root, {
	onToggleSidebar = function()
		sidebarRef.toggle()
		local targetW = Player.data.settings.sidebarExpanded and Theme.Layout.SidebarExpanded or Theme.Layout.SidebarCollapsed
		TweenService:Create(contentArea, Theme.Tweens.Smooth, {
			Position = UDim2.fromOffset(targetW, 0),
			Size = UDim2.new(1, -targetW, 1, 0),
		}):Play()
	end,
	onLogoClick = function()
		showView("home")
	end,
	onSearch = function(q)
		showView("search")
		searchView.search(q)
	end,
	onClearSearch = function()
		showView("home")
	end,
	onMinimize = function()
		setMinimized(true)
	end,
	onClose = function()
		root.Visible = false
		Components.showToast(toastContainer, "Press RightShift to reopen")
	end,
})

local playerBarRef
playerBarRef = PlayerBar.create(root, {
	onMore = openContextMenu,
	onToggleNowPlaying = function()
		local nextOpen = not nowPlayingView.isOpen()
		nowPlayingView.setOpen(nextOpen)
		playerBarRef.setExpanded(nextOpen)
	end,
})

-- RightShift toggle
UserInputService.InputBegan:Connect(function(input, gp)
	if gp then
		return
	end
	if input.KeyCode == Config.TOGGLE_KEY then
		root.Visible = not root.Visible
	elseif input.UserInputType == Enum.UserInputType.MouseButton1 and contextMenu.Visible then
		contextMenu.Visible = false
	end
end)

screenGui.Destroying:Connect(function()
	Player.destroy()
end)
