local Players = game:GetService("Players")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")
local GuiService = game:GetService("GuiService")
local CoreGui = game:GetService("CoreGui")

local Storage = require("core/storage")
local Player = require("core/player")
local AudioMonitor = require("core/audio_monitor")
local Theme = require("ui/theme")
local Components = require("ui/components")
local Modals = require("ui/modals")
local Janitor = require("core/janitor")

local TopBar = require("ui/views/topbar")
local Sidebar = require("ui/views/sidebar")
local HomeView = require("ui/views/home")
local ExploreLibrary = require("ui/views/explore_library")
local SearchView = require("ui/views/search")
local ImportsView = require("ui/views/imports")
local NowPlayingView = require("ui/views/now_playing")
local PlayerBar = require("ui/views/player_bar")
local SettingsView = require("ui/views/settings")
local AudioServiceView = require("ui/views/audio_service")
local Notch = require("ui/views/notch")

Player.init()
AudioMonitor.init()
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
local lifecycle = Janitor.new()
gui.Destroying:Connect(function() lifecycle:cleanup() end)
Modals.init(gui)

-- Root Window Frame (zero permanent CanvasGroup -> native 60-144 FPS text & scroll sharpness)
local win = Instance.new("Frame")
win.Name = "MainWindow"
win.AnchorPoint = Vector2.zero
local initialViewport = workspace.CurrentCamera and workspace.CurrentCamera.ViewportSize or Vector2.new(1280, 720)
local savedWindowSize = Player.data.settings.windowSize or {}
local initialMinWidth = math.min(Theme.Layout.MinWindowWidth, math.max(1, initialViewport.X - 32))
local initialMinHeight = math.min(Theme.Layout.MinWindowHeight, math.max(1, initialViewport.Y - 32))
local initialMaxWidth = math.max(initialMinWidth, initialViewport.X - 32)
local initialMaxHeight = math.max(initialMinHeight, initialViewport.Y - 32)
local windowScaleRevision = tonumber(Player.data.settings.windowScaleRevision) or 0
local initialWidth = math.floor(tonumber(savedWindowSize.width) or Theme.Layout.DefaultWidth)
local initialHeight = math.floor(tonumber(savedWindowSize.height) or Theme.Layout.DefaultHeight)
if windowScaleRevision < 2 and (tonumber(savedWindowSize.width) or tonumber(savedWindowSize.height)) then
	initialWidth = math.floor(initialWidth * 1.65)
	initialHeight = math.floor(initialHeight * 1.65)
end
initialWidth = math.clamp(initialWidth, initialMinWidth, initialMaxWidth)
initialHeight = math.clamp(initialHeight, initialMinHeight, initialMaxHeight)
if windowScaleRevision < 2 then
	Player.data.settings.windowSize = { width = initialWidth, height = initialHeight }
	Player.data.settings.windowScaleRevision = 2
	Storage.saveData(Player.data)
end
local initialGuiInset = select(1, GuiService:GetGuiInset())
win.Position = UDim2.fromOffset(
	math.floor((initialViewport.X - initialWidth) / 2),
	math.floor((initialViewport.Y - initialHeight) / 2 + initialGuiInset.Y)
)
win.Size = UDim2.fromOffset(initialWidth, initialHeight)
win.BackgroundColor3 = Theme.Colors.BgPrimary
win.BackgroundTransparency = math.clamp(tonumber(Theme.Settings.bgTransparency) or 0, 0, 0.5)
win.BorderSizePixel = 0
win.ClipsDescendants = true
win.Parent = gui

local windowConstraint = Instance.new("UISizeConstraint")
windowConstraint.MinSize = Vector2.new(initialMinWidth, initialMinHeight)
windowConstraint.MaxSize = Vector2.new(initialMaxWidth, initialMaxHeight)
windowConstraint.Parent = win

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
local importsView
local navigate

local function showOnlinePlaylist(item)
	if importsView then importsView.showPlaylist(item, true) end
end

local function playOnlinePlaylist(item, shuffle)
	if importsView then importsView.playPlaylist(item, shuffle) end
end

local homeView = HomeView.create(contentHost, openMoreMenu, showOnlinePlaylist, playOnlinePlaylist)
local exploreView = ExploreLibrary.createExplore(contentHost, openMoreMenu, showOnlinePlaylist, playOnlinePlaylist)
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
	onOpenPlaylist = showOnlinePlaylist,
	onPlayPlaylist = playOnlinePlaylist,
	onAddToPlaylist = function(track)
		Modals.openAddToPlaylist(track)
	end,
})
importsView = ImportsView.create(contentHost, {
	onOpenImports = function(playlistId)
		if navigate then navigate("imports") end
		if importsView then importsView.openImport(playlistId) end
	end,
})
local settingsView = SettingsView.create(contentHost, {
	onNotchPosition = function()
		if notch and notch.applyEdgePosition then
			notch.applyEdgePosition()
		end
	end,
})
local audioView = AudioServiceView.create(contentHost)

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
	imports = importsView.frame,
	audio = audioView.frame,
	settings = settingsView.frame,
}

navigate = function(target, skipLibraryRefresh)
	for id, frame in pairs(views) do
		frame.Visible = id == target
	end
	if sidebar then
		sidebar.setActive(target)
	end
	if target == "imports" and importsView then
		task.defer(function() importsView.openImport() end)
	end
	if target == "explore" then
		task.defer(function() exploreView.load() end)
	elseif target == "audio" then
		task.defer(function() audioView.refresh() end)
	elseif target == "library" and not skipLibraryRefresh then
		task.defer(function() libraryView.refresh() end)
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
local guiClosed = false
local fpsUnlockActive = false
local restorePos = win.Position
local restoreSize = win.Size
local restoreScale = winScale.Scale

local function syncCursorState()
	local fpsMode = Player.data.settings and Player.data.settings.fpsMode == true
	if fpsMode and (not minimized or fpsUnlockActive) then
		UserInputService.MouseBehavior = Enum.MouseBehavior.Default
		UserInputService.MouseIconEnabled = true
	end
end

local function setMinimized(wantMin)
	if guiClosed or minimized == wantMin then
		return
	end
	minimized = wantMin
	Modals.close()
	if wantMin then
		restorePos = win.Position
		restoreSize = win.Size
		restoreScale = winScale.Scale
		if notch then notch.setMainMinimized(true) end
		local center = Vector2.new(win.Position.X.Offset + win.Size.X.Offset / 2, win.Position.Y.Offset + win.Size.Y.Offset / 2)
		local targetCenter = Vector2.new(center.X, 22)
		if notch and notch.frame then
			local p, s = notch.frame.AbsolutePosition, notch.frame.AbsoluteSize
			targetCenter = Vector2.new(p.X + s.X / 2, p.Y + s.Y / 2)
		end
		win.AnchorPoint = Vector2.new(0.5, 0.5)
		win.Position = UDim2.fromOffset(center.X, center.Y)
		local tw = Components.tween(winScale, Theme.Tweens.Minimize, { Scale = restoreScale * 0.08 })
		Components.tween(win, Theme.Tweens.Minimize, { Position = UDim2.fromOffset(targetCenter.X, targetCenter.Y) })
		tw.Completed:Connect(function()
			if minimized then
				win.Visible = false
				win.AnchorPoint = Vector2.zero
				win.Position = restorePos
				win.Size = restoreSize
				winScale.Scale = restoreScale
			end
		end)
	else
		local startCenter = Vector2.new(win.Position.X.Offset + win.Size.X.Offset / 2, 22)
		if notch and notch.frame then
			local p, s = notch.frame.AbsolutePosition, notch.frame.AbsoluteSize
			startCenter = Vector2.new(p.X + s.X / 2, p.Y + s.Y / 2)
		end
		if notch then notch.setMainMinimized(false) end
		restoreScale = restoreScale or winScale.Scale
		win.AnchorPoint = Vector2.new(0.5, 0.5)
		win.Position = UDim2.fromOffset(startCenter.X, startCenter.Y)
		win.Size = restoreSize
		winScale.Scale = restoreScale * 0.08
		win.Visible = true
		local tw = Components.tween(winScale, Theme.Tweens.Minimize, { Scale = restoreScale })
		local endCenter = Vector2.new(restorePos.X.Offset + restoreSize.X.Offset / 2, restorePos.Y.Offset + restoreSize.Y.Offset / 2)
		Components.tween(win, Theme.Tweens.Minimize, { Position = UDim2.fromOffset(endCenter.X, endCenter.Y) })
		tw.Completed:Connect(function()
			if not minimized and win.Parent then
				win.AnchorPoint = Vector2.zero
				win.Position = restorePos
				win.Size = restoreSize
			end
		end)
	end
	syncCursorState()
end

local function closeGui()
	guiClosed = true
	minimized = false
	Modals.close()
	if notch then notch.setMainMinimized(false) end
	win.Visible = false
	syncCursorState()
end

local function reopenGui()
	guiClosed = false
	minimized = false
	win.AnchorPoint = Vector2.zero
	win.Position = restorePos
	win.Size = restoreSize
	winScale.Scale = restoreScale
	win.Visible = true
	if notch then notch.setMainMinimized(false) end
	syncCursorState()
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
		navigate("library", true)
		libraryView.openLiked()
	end,
	onOpenPlaylist = function(idx)
		navigate("library", true)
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
		closeGui()
	end,
})

nowPlayingView = NowPlayingView.create(win, {
	onClose = toggleNowPlaying,
	onMinimize = function() setMinimized(true) end,
	onCloseGui = closeGui,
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

-- Absolute-offset window geometry keeps opposite resize corners fixed.
do
	local margin = 16
	local mode, dragOrigin, startPosition, startSize, fixedRight, fixedBottom
	local saveRevision = 0
	local function viewport()
		return workspace.CurrentCamera and workspace.CurrentCamera.ViewportSize or Vector2.new(1280, 720)
	end
	local function bounds()
		local view = viewport()
		local minW = math.min(640, math.max(1, view.X - margin * 2))
		local minH = math.min(440, math.max(1, view.Y - margin * 2))
		return view, minW, minH, math.max(minW, view.X - margin * 2), math.max(minH, view.Y - margin * 2)
	end
	local function applyGeometry(x, y, width, height)
		local view, minW, minH, maxW, maxH = bounds()
		local topInset = select(1, GuiService:GetGuiInset()).Y
		width = math.clamp(width, minW, maxW)
		height = math.clamp(height, minH, maxH)
		x = math.clamp(x, margin, math.max(margin, view.X - width - margin))
		y = math.clamp(y, margin + topInset, math.max(margin + topInset, view.Y - height - margin + topInset))
		win.Position = UDim2.fromOffset(math.floor(x + 0.5), math.floor(y + 0.5))
		win.Size = UDim2.fromOffset(math.floor(width + 0.5), math.floor(height + 0.5))
		windowConstraint.MinSize = Vector2.new(minW, minH)
		windowConstraint.MaxSize = Vector2.new(maxW, maxH)
		if topBar and topBar.applyResponsive then topBar.applyResponsive(width) end
		if playerBar and playerBar.applyResponsive then playerBar.applyResponsive(width) end
		if sidebar and sidebar.applyResponsive then sidebar.applyResponsive(width) end
		if homeView.applyResponsive then homeView.applyResponsive(width) end
		if importsView.applyResponsive then importsView.applyResponsive(width) end
	end
	local function saveSizeSoon()
		saveRevision += 1
		local revision = saveRevision
		task.delay(0.4, function()
			if revision ~= saveRevision or not Player.data then return end
			Player.data.settings.windowSize = { width = win.Size.X.Offset, height = win.Size.Y.Offset }
			Storage.saveData(Player.data)
		end)
	end
	local function makeGrip(name, anchor, position, corner)
		local grip = Instance.new("TextButton")
		grip.Name = name
		grip.AnchorPoint = anchor
		grip.Position = position
		grip.Size = UDim2.fromOffset(18, 18)
		grip.BackgroundTransparency = 1
		grip.Text = ""
		grip.AutoButtonColor = false
		grip.ZIndex = 90
		grip.Parent = win
		local marks = {}
		for i = 1, 2 do
			local line = Instance.new("Frame")
			line.AnchorPoint = Vector2.new(0.5, 0.5)
			line.Position = corner == "bottomRight" and UDim2.new(1, -3 - i * 3, 1, -3 - i * 3) or UDim2.fromOffset(3 + i * 3, 3 + i * 3)
			line.Size = UDim2.fromOffset(1, 6)
			line.Rotation = 45
			line.BackgroundColor3 = Theme.Colors.TextMuted
			line.BackgroundTransparency = 1
			line.BorderSizePixel = 0
			line.ZIndex = 91
			line.Parent = grip
			table.insert(marks, line)
		end
		grip.MouseEnter:Connect(function()
			for _, line in ipairs(marks) do Components.tween(line, Theme.Tweens.Fast, { BackgroundTransparency = 0.58 }) end
		end)
		grip.MouseLeave:Connect(function()
			for _, line in ipairs(marks) do Components.tween(line, Theme.Tweens.Fast, { BackgroundTransparency = 1 }) end
		end)
		grip.InputBegan:Connect(function(input)
			if input.UserInputType ~= Enum.UserInputType.MouseButton1 then return end
			mode = corner
			dragOrigin = input.Position
			startPosition = Vector2.new(win.Position.X.Offset, win.Position.Y.Offset)
			startSize = Vector2.new(win.Size.X.Offset, win.Size.Y.Offset)
			fixedRight = startPosition.X + startSize.X
			fixedBottom = startPosition.Y + startSize.Y
		end)
		return grip
	end

	local view, minW, minH, maxW, maxH = bounds()
	local x = math.clamp(win.Position.X.Offset, margin, view.X - minW - margin)
	local y = math.clamp(win.Position.Y.Offset, margin, view.Y - minH - margin)
	applyGeometry(x, y, win.Size.X.Offset, win.Size.Y.Offset)
	makeGrip("ResizeBottomRight", Vector2.new(1, 1), UDim2.fromScale(1, 1), "bottomRight")
	local topLeftGrip = makeGrip("ResizeTopLeft", Vector2.zero, UDim2.fromOffset(0, 0), "topLeft")

	local dragging = false
	local dragOriginPosition, dragStartPosition
	topBar.frame.InputBegan:Connect(function(input)
		if input.UserInputType ~= Enum.UserInputType.MouseButton1 or mode then return end
		local mouse = input.Position
		local gp, gs = topLeftGrip.AbsolutePosition, topLeftGrip.AbsoluteSize
		if mouse.X >= gp.X and mouse.X <= gp.X + gs.X and mouse.Y >= gp.Y and mouse.Y <= gp.Y + gs.Y then return end
		for _, child in ipairs(topBar.frame:GetDescendants()) do
			if child:IsA("GuiButton") and child.Visible then
				local p, s = child.AbsolutePosition, child.AbsoluteSize
				if mouse.X >= p.X and mouse.X <= p.X + s.X and mouse.Y >= p.Y and mouse.Y <= p.Y + s.Y then return end
			end
		end
		dragging = true
		dragOriginPosition = input.Position
		dragStartPosition = Vector2.new(win.Position.X.Offset, win.Position.Y.Offset)
	end)
	lifecycle:add(UserInputService.InputChanged:Connect(function(input)
		if input.UserInputType ~= Enum.UserInputType.MouseMovement then return end
		if mode and dragOrigin and startSize then
			local delta = input.Position - dragOrigin
			local viewNow, minWidth, minHeight, maxWidth, maxHeight = bounds()
			if mode == "bottomRight" then
				local w = math.clamp(startSize.X + delta.X, minWidth, math.min(maxWidth, viewNow.X - startPosition.X - margin))
				local h = math.clamp(startSize.Y + delta.Y, minHeight, math.min(maxHeight, viewNow.Y - startPosition.Y - margin))
				applyGeometry(startPosition.X, startPosition.Y, w, h)
			else
				local maxLeftWidth = math.min(maxWidth, fixedRight - margin)
				local maxTopHeight = math.min(maxHeight, fixedBottom - margin)
				local w = math.clamp(startSize.X - delta.X, minWidth, maxLeftWidth)
				local h = math.clamp(startSize.Y - delta.Y, minHeight, maxTopHeight)
				win.Size = UDim2.fromOffset(w, h)
				win.Position = UDim2.fromOffset(fixedRight - w, fixedBottom - h)
				if topBar and topBar.applyResponsive then topBar.applyResponsive(w) end
				if playerBar and playerBar.applyResponsive then playerBar.applyResponsive(w) end
				if sidebar and sidebar.applyResponsive then sidebar.applyResponsive(w) end
				if homeView.applyResponsive then homeView.applyResponsive(w) end
				if importsView.applyResponsive then importsView.applyResponsive(w) end
			end
		elseif dragging and dragOriginPosition then
			local delta = input.Position - dragOriginPosition
			applyGeometry(dragStartPosition.X + delta.X, dragStartPosition.Y + delta.Y, win.Size.X.Offset, win.Size.Y.Offset)
		end
	end))
	lifecycle:add(UserInputService.InputEnded:Connect(function(input)
		if input.UserInputType ~= Enum.UserInputType.MouseButton1 then return end
		if mode then mode = nil; saveSizeSoon() end
		dragging = false
		dragOrigin = nil
	end))
	local camera = workspace.CurrentCamera
	if camera then
		lifecycle:add(camera:GetPropertyChangedSignal("ViewportSize"):Connect(function()
			applyGeometry(win.Position.X.Offset, win.Position.Y.Offset, win.Size.X.Offset, win.Size.Y.Offset)
		end))
	end
end

-- Live visual settings updates
Player.on("theme", function(ui)
	Theme.applySettings(ui)
	Theme.refreshBindings()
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
	importsView.applyTheme()
	if homeView.applyTheme then
		homeView.applyTheme()
	end
	if libraryView.frame.Visible and libraryView.refresh then
		libraryView.refresh()
	end
end)

-- Customizable Hide/Show Window Keybind + FPS Mode Smart Cursor Unlocker
Player.on("state", syncCursorState)

lifecycle:add(UserInputService.InputBegan:Connect(function(inp, gpe)
	if gpe or inp.UserInputType ~= Enum.UserInputType.Keyboard then
		return
	end
	local keyName = (Player.data.uiSettings and Player.data.uiSettings.toggleKey) or "RightShift"
	if inp.KeyCode.Name == keyName then
		if guiClosed then reopenGui() else setMinimized(not minimized) end
		return
	end
	local fpsKeyName = (Player.data.settings and Player.data.settings.fpsUnlockKey) or "KeypadNine"
	if inp.KeyCode.Name == fpsKeyName then
		fpsUnlockActive = not fpsUnlockActive
		if not fpsUnlockActive and minimized then
			UserInputService.MouseBehavior = Enum.MouseBehavior.LockCenter
		end
		syncCursorState()
		Player.toast(fpsUnlockActive and "Cursor unlocked" or "Cursor lock restored")
	end
end))

Player.on("toast", function(msg)
	Components.toast(gui, msg)
end)

navigate("home")
