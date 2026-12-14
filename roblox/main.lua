local Players = game:GetService("Players")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")
local CoreGui = game:GetService("CoreGui")

local Storage = require("core/storage")
local Player = require("core/player")
local Theme = require("ui/theme")
local Components = require("ui/components")
local Modals = require("ui/modals")

local TopBar = require("ui/views/topbar")
local Sidebar = require("ui/views/sidebar")
local HomeView = require("ui/views/home")
local ExploreLibrary = require("ui/views/explore_library")
local SearchView = require("ui/views/search")
local NowPlayingView = require("ui/views/now_playing")
local PlayerBar = require("ui/views/player_bar")
local SettingsView = require("ui/views/settings")
local Notch = require("ui/views/notch")

Player.init()
Theme.applySettings(Player.data.uiSettings)

local function mountScreenGui()
	local parent = nil
	pcall(function()
		if type(gethui) == "function" then
			parent = gethui()
		end
	end)
	if not parent then
		pcall(function()
			local cg = CoreGui
			local probe = Instance.new("Folder")
			probe.Parent = cg
			probe:Destroy()
			parent = cg
		end)
	end
	if not parent then
		parent = Players.LocalPlayer:WaitForChild("PlayerGui")
	end

	local old = parent:FindFirstChild("YouTubeMusicRBLX")
	if old then
		old:Destroy()
	end

	local gui = Instance.new("ScreenGui")
	gui.Name = "YouTubeMusicRBLX"
	gui.ResetOnSpawn = false
	gui.IgnoreGuiInset = true
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	gui.Parent = parent
	return gui
end

local gui = mountScreenGui()
Modals.init(gui)

-- Root Window Frame (zero permanent CanvasGroup -> native 60-144 FPS text & scroll sharpness)
local win = Instance.new("Frame")
win.Name = "MainWindow"
win.AnchorPoint = Vector2.new(0.5, 0.5)
win.Position = UDim2.fromScale(0.5, 0.52)
win.Size = UDim2.fromOffset(Theme.Layout.DefaultWidth, Theme.Layout.DefaultHeight)
win.BackgroundColor3 = Theme.Colors.BgPrimary
win.BackgroundTransparency = math.clamp(tonumber(Theme.Settings.bgTransparency) or 0, 0, 0.5)
win.BorderSizePixel = 0
win.ClipsDescendants = true
win.Parent = gui

local winCorner = Components.corner(win, Theme.Radii.Window)
local winStroke = Components.stroke(win, Theme.Colors.Divider, Theme.Settings.strokeTransparency or 0.86, 1)
local winScale = Instance.new("UIScale")
winScale.Scale = math.clamp(tonumber(Theme.Settings.uiScale) or 1.0, 0.75, 1.3)
winScale.Parent = win

-- Body (between TopBar and BottomPlayerBar)
local bodyArea = Instance.new("Frame")
bodyArea.Name = "BodyArea"
bodyArea.Position = UDim2.fromOffset(0, Theme.Layout.TopBarHeight)
bodyArea.Size = UDim2.new(1, 0, 1, -(Theme.Layout.TopBarHeight + Theme.Layout.PlayerBarHeight))
bodyArea.BackgroundTransparency = 1
bodyArea.ClipsDescendants = true
bodyArea.Parent = win

local contentHost = Instance.new("Frame")
contentHost.Name = "ContentHost"
contentHost.Position = UDim2.fromOffset(
	Player.data.settings.sidebarExpanded ~= false and Theme.Layout.SidebarExpanded or Theme.Layout.SidebarCollapsed,
	0
)
contentHost.Size = UDim2.new(
	1,
	-(Player.data.settings.sidebarExpanded ~= false and Theme.Layout.SidebarExpanded or Theme.Layout.SidebarCollapsed),
	1,
	0
)
contentHost.BackgroundTransparency = 1
contentHost.ClipsDescendants = true
contentHost.Parent = bodyArea

local function openMoreMenu(track, anchor, opts)
	Modals.showTrackMenu(track, anchor, opts)
end

-- Views
local homeView = HomeView.create(contentHost, openMoreMenu)
local exploreView = ExploreLibrary.createExplore(contentHost, openMoreMenu)
local libraryView = ExploreLibrary.createLibrary(contentHost, {
	onMore = openMoreMenu,
	onNewPlaylist = function()
		Modals.openPlaylistForm("create")
	end,
	onRenamePlaylist = function(plIdx)
		Modals.openPlaylistForm("edit", plIdx)
	end,
})
local searchView = SearchView.create(contentHost, {
	onMore = openMoreMenu,
	onAddToPlaylist = function(track)
		Modals.openAddToPlaylist(track)
	end,
})
local settingsView = SettingsView.create(contentHost, {
	onNotchPosition = function()
		if notch and notch.applyEdgePosition then
			notch.applyEdgePosition()
		end
	end,
})

local nowPlayingOpen = false
local nowPlayingView = nil
local playerBar = nil
local sidebar = nil
local topBar = nil
local notch = nil

local views = {
	home = homeView.frame,
	explore = exploreView.frame,
	library = libraryView.frame,
	search = searchView.frame,
	settings = settingsView.frame,
}

local function navigate(target)
	for id, frame in pairs(views) do
		frame.Visible = id == target
	end
	if sidebar then
		sidebar.setActive(target)
	end
	if target == "explore" then
		exploreView.load()
	elseif target == "library" then
		libraryView.refresh()
	elseif target == "settings" then
		settingsView.refresh()
	end
	if nowPlayingOpen and nowPlayingView then
		nowPlayingOpen = false
		nowPlayingView.setOpen(false)
		if playerBar then
			playerBar.setExpanded(false)
		end
	end
end

local function toggleNowPlaying()
	nowPlayingOpen = not nowPlayingOpen
	if nowPlayingView then
		nowPlayingView.setOpen(nowPlayingOpen)
	end
	if playerBar then
		playerBar.setExpanded(nowPlayingOpen)
	end
end

local minimized = false
local restorePos = win.Position
local restoreSize = win.Size

local function setMinimized(wantMin)
	if minimized == wantMin then
		return
	end
	minimized = wantMin
	Modals.close()
	if wantMin then
		restorePos = win.Position
		restoreSize = win.Size
		local tw = Components.tween(win, Theme.Tweens.Smooth, {
			Position = UDim2.new(0.5, 0, 0, -40),
			Size = UDim2.fromOffset(220, 48),
		})
		tw.Completed:Connect(function()
			if minimized then
				win.Visible = false
			end
		end)
	else
		win.Visible = true
		win.Position = UDim2.new(0.5, 0, 0, -40)
		win.Size = UDim2.fromOffset(220, 48)
		Components.tween(win, Theme.Tweens.Plasticine, {
			Position = restorePos,
			Size = restoreSize,
		})
	end
	if notch then
		notch.setMainMinimized(minimized)
	end
end

sidebar = Sidebar.create(bodyArea, {
	onNavigate = navigate,
	onResize = function(newWidth)
		Components.tween(contentHost, Theme.Tweens.Smooth, {
			Position = UDim2.fromOffset(newWidth, 0),
			Size = UDim2.new(1, -newWidth, 1, 0),
		})
	end,
	onNewPlaylist = function()
		Modals.openPlaylistForm("create")
	end,
	onOpenLiked = function()
		navigate("library")
		libraryView.openLiked()
	end,
	onOpenPlaylist = function(idx)
		navigate("library")
		libraryView.openPlaylist(idx)
	end,
})

topBar = TopBar.create(win, {
	onToggleSidebar = function()
		sidebar.toggle()
	end,
	onHome = function()
		navigate("home")
	end,
	onSearch = function(query)
		navigate("search")
		searchView.search(query, "all")
	end,
	onSettings = function()
		navigate("settings")
	end,
	onMinimize = function()
		setMinimized(true)
	end,
	onClose = function()
		setMinimized(true)
	end,
})

nowPlayingView = NowPlayingView.create(win, {
	onClose = toggleNowPlaying,
	onMore = openMoreMenu,
	onAddToPlaylist = function(track)
		Modals.openAddToPlaylist(track)
	end,
	onPickLanguage = function(curCode, onPicked)
		Modals.openLanguagePicker(curCode, onPicked)
	end,
})

playerBar = PlayerBar.create(win, {
	onToggleNowPlaying = toggleNowPlaying,
	onMore = openMoreMenu,
})

notch = Notch.create(gui, {
	onExpandMain = function()
		setMinimized(false)
	end,
})

-- Window drag (TopBar) + Bottom-right resize grip
do
	local dragging = false
	local dragStart, winStart

	topBar.frame.InputBegan:Connect(function(inp)
		if inp.UserInputType == Enum.UserInputType.MouseButton1 then
			dragging = true
			dragStart = inp.Position
			winStart = win.Position
		end
	end)
	UserInputService.InputChanged:Connect(function(inp)
		if dragging and inp.UserInputType == Enum.UserInputType.MouseMovement then
			local d = inp.Position - dragStart
			win.Position = UDim2.new(
				winStart.X.Scale,
				winStart.X.Offset + d.X,
				winStart.Y.Scale,
				winStart.Y.Offset + d.Y
			)
		end
	end)
	UserInputService.InputEnded:Connect(function(inp)
		if dragging and inp.UserInputType == Enum.UserInputType.MouseButton1 then
			dragging = false
		end
	end)

	local grip = Instance.new("TextButton")
	grip.AnchorPoint = Vector2.new(1, 1)
	grip.Position = UDim2.fromScale(1, 1)
	grip.Size = UDim2.fromOffset(16, 16)
	grip.BackgroundTransparency = 1
	grip.Text = ""
	grip.ZIndex = 60
	grip.Parent = win

	local resizing = false
	local rStart, sizeStart
	grip.InputBegan:Connect(function(inp)
		if inp.UserInputType == Enum.UserInputType.MouseButton1 then
			resizing = true
			rStart = inp.Position
			sizeStart = Vector2.new(win.AbsoluteSize.X, win.AbsoluteSize.Y)
		end
	end)
	UserInputService.InputChanged:Connect(function(inp)
		if resizing and inp.UserInputType == Enum.UserInputType.MouseMovement then
			local d = inp.Position - rStart
			local w = math.max(Theme.Layout.MinWindowWidth, sizeStart.X + d.X)
			local h = math.max(Theme.Layout.MinWindowHeight, sizeStart.Y + d.Y)
			win.Size = UDim2.fromOffset(w, h)
		end
	end)
	UserInputService.InputEnded:Connect(function(inp)
		if resizing and inp.UserInputType == Enum.UserInputType.MouseButton1 then
			resizing = false
		end
	end)
end

-- Live visual settings updates
Player.on("theme", function(ui)
	Theme.applySettings(ui)
	win.BackgroundColor3 = Theme.Colors.BgPrimary
	win.BackgroundTransparency = math.clamp(tonumber(ui.bgTransparency) or 0, 0, 0.5)
	winCorner.CornerRadius = Theme.Radii.Window
	winStroke.Color = Theme.Colors.Divider
	winStroke.Transparency = math.clamp(tonumber(ui.strokeTransparency) or 0.86, 0.5, 1)
	winScale.Scale = math.clamp(tonumber(ui.uiScale) or 1.0, 0.75, 1.3)

	topBar.applyTheme()
	sidebar.applyTheme()
	playerBar.applyTheme()
	nowPlayingView.applyTheme()
	notch.applyTheme()
	if homeView.applyTheme then
		homeView.applyTheme()
	end
	if libraryView.frame.Visible and libraryView.refresh then
		libraryView.refresh()
	end
end)

-- Customizable Hide/Show Window Keybind + FPS Mode Smart Cursor Unlocker
local fpsUnlockActive = false
local RunService = game:GetService("RunService")

RunService.RenderStepped:Connect(function()
	if not gui.Parent then
		return
	end
	local fpsMode = Player.data.settings and Player.data.settings.fpsMode == true
	if fpsMode and (not minimized or fpsUnlockActive) then
		UserInputService.MouseBehavior = Enum.MouseBehavior.Default
		UserInputService.MouseIconEnabled = true
	end
end)

UserInputService.InputBegan:Connect(function(inp, gpe)
	if gpe or inp.UserInputType ~= Enum.UserInputType.Keyboard then
		return
	end
	local keyName = (Player.data.uiSettings and Player.data.uiSettings.toggleKey) or "RightShift"
	if inp.KeyCode.Name == keyName then
		setMinimized(not minimized)
		return
	end
	local fpsKeyName = (Player.data.settings and Player.data.settings.fpsUnlockKey) or "KeypadNine"
	if inp.KeyCode.Name == fpsKeyName then
		fpsUnlockActive = not fpsUnlockActive
		if not fpsUnlockActive and minimized then
			UserInputService.MouseBehavior = Enum.MouseBehavior.LockCenter
		end
		Player.toast(fpsUnlockActive and "Cursor unlocked" or "Cursor lock restored")
	end
end)

Player.on("toast", function(msg)
	Components.toast(gui, msg)
end)

navigate("home")
