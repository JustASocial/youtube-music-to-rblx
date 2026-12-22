local TweenService = game:GetService("TweenService")

local Theme = require("ui/theme")
local Icons = require("ui/icons")
local Components = require("ui/components")
local Player = require("core/player")
local Storage = require("core/storage")

local Sidebar = {}

function Sidebar.create(parent, callbacks)
	local expanded = Player.data.settings.sidebarExpanded ~= false
	local preferredExpanded = expanded
	local compactByWidth = false

	local bar = Instance.new("Frame")
	bar.Name = "Sidebar"
	bar.Size = UDim2.new(0, expanded and Theme.Layout.SidebarExpanded or Theme.Layout.SidebarCollapsed, 1, 0)
	local baseBgT = math.clamp(tonumber(Theme.Settings.bgTransparency) or 0, 0, 0.5)
	bar.BackgroundColor3 = Theme.Colors.BgSidebar
	bar.BackgroundTransparency = baseBgT > 0 and math.clamp(baseBgT + 0.04, 0, 0.55) or 0
	bar.BorderSizePixel = 0
	bar.ClipsDescendants = true
	bar.Parent = parent

	local rightBorder = Instance.new("Frame")
	rightBorder.AnchorPoint = Vector2.new(1, 0)
	rightBorder.Position = UDim2.fromScale(1, 0)
	rightBorder.Size = UDim2.new(0, 1, 1, 0)
	rightBorder.BackgroundColor3 = Theme.Colors.Divider
	rightBorder.BackgroundTransparency = Theme.Settings.strokeTransparency or 0.88
	rightBorder.BorderSizePixel = 0
	rightBorder.Parent = bar

	local scroll = Instance.new("ScrollingFrame")
	scroll.Size = UDim2.fromScale(1, 1)
	scroll.BackgroundTransparency = 1
	scroll.BorderSizePixel = 0
	scroll.ScrollBarThickness = 3
	scroll.ScrollBarImageColor3 = Theme.Colors.TextMuted
	scroll.ScrollBarImageTransparency = 0.75
	scroll.CanvasSize = UDim2.new(0, 0, 0, 0)
	scroll.AutomaticCanvasSize = Enum.AutomaticSize.Y
	scroll.ZIndex = 2
	scroll.Parent = bar
	Components.padding(scroll, 12, 10, Theme.Layout.BottomScrollPad, 10)
	Components.listLayout(scroll, Enum.FillDirection.Vertical, 4)

	local navButtons = {}
	local textLabels = {}
	local expandedOnlyNodes = {}

	-- Gliding active selection pill (Animate UI spring.selection / spring.highlight)
	local activePill = Instance.new("Frame")
	activePill.Name = "ActiveNavPill"
	activePill.Size = UDim2.new(1, -20, 0, Theme.Layout.SidebarItemHeight)
	activePill.Position = UDim2.fromOffset(10, 12)
	activePill.BackgroundColor3 = Theme.Colors.SurfaceHover
	activePill.BackgroundTransparency = 0.87
	activePill.BorderSizePixel = 0
	activePill.ZIndex = 1
	activePill.Visible = false
	activePill.Parent = bar
	Components.corner(activePill, Theme.Radii.Card)

	local activeAccent = Instance.new("Frame")
	activeAccent.AnchorPoint = Vector2.new(0, 0.5)
	activeAccent.Position = UDim2.new(0, 0, 0.5, 0)
	activeAccent.Size = UDim2.fromOffset(3, 20)
	activeAccent.BackgroundColor3 = Theme.Colors.AccentRed
	activeAccent.BorderSizePixel = 0
	activeAccent.ZIndex = 2
	activeAccent.Parent = activePill
	Components.corner(activeAccent, Theme.Radii.Pill)

	local activePillTarget = nil
	local function syncActivePill(instant)
		if not activePillTarget or not activePillTarget.Parent then
			activePill.Visible = false
			return
		end
		local relY = activePillTarget.AbsolutePosition.Y - bar.AbsolutePosition.Y
		local targetPos = UDim2.fromOffset(10, relY)
		activePill.Visible = true
		if instant then
			activePill.Position = targetPos
		else
			Components.tween(activePill, Theme.Tweens.Smooth, { Position = targetPos })
		end
	end
	scroll:GetPropertyChangedSignal("CanvasPosition"):Connect(function()
		syncActivePill(true)
	end)

	local function createNavItem(id, label, iconName, order)
		local btn = Instance.new("TextButton")
		btn.LayoutOrder = order
		btn.Size = UDim2.new(1, 0, 0, Theme.Layout.SidebarItemHeight)
		btn.BackgroundColor3 = Theme.Colors.SurfaceHover
		btn.BackgroundTransparency = 1
		btn.Text = ""
		btn.AutoButtonColor = false
		btn.ZIndex = 2
		btn.Parent = scroll
		Components.corner(btn, Theme.Radii.Card)
		if Components.attachPress then
			Components.attachPress(btn, 0.96)
		end

		local icon = Instance.new("ImageLabel")
		icon.AnchorPoint = Vector2.new(0, 0.5)
		icon.Position = UDim2.new(0, 14, 0.5, 0)
		icon.Size = UDim2.fromOffset(22, 22)
		icon.BackgroundTransparency = 1
		icon.Parent = btn
		Icons.apply(icon, iconName, Theme.Colors.TextPrimary)

		local txt = Components.label(btn, label, 15, "Medium", Theme.Colors.TextPrimary)
		txt.Position = UDim2.fromOffset(52, 0)
		txt.Size = UDim2.new(1, -60, 1, 0)
		txt.Visible = expanded
		txt.TextTransparency = expanded and 0 or 1
		table.insert(textLabels, txt)

		btn.MouseEnter:Connect(function()
			if navButtons[id].active then
				return
			end
			Components.tween(btn, Theme.Tweens.Fast, { BackgroundTransparency = 0.92 })
		end)
		btn.MouseLeave:Connect(function()
			if navButtons[id].active then
				return
			end
			Components.tween(btn, Theme.Tweens.Fast, { BackgroundTransparency = 1 })
		end)
		btn.MouseButton1Click:Connect(function()
			if callbacks.onNavigate then
				callbacks.onNavigate(id)
			end
		end)

		navButtons[id] = { btn = btn, txt = txt, icon = icon, active = false }
		return btn
	end

	createNavItem("home", "Home", "home", 1)
	createNavItem("explore", "Explore", "explore", 2)
	createNavItem("library", "Library", "library", 3)
	createNavItem("imports", "Imports", "playlist_add", 4)
	createNavItem("audio", "AudioService", "volume_high", 5)
	createNavItem("settings", "Settings", "settings", 6)

	-- Divider
	local div = Instance.new("Frame")
	div.LayoutOrder = 7
	div.Size = UDim2.new(1, 0, 0, 1)
	div.BackgroundColor3 = Theme.Colors.Divider
	div.BackgroundTransparency = 0.88
	div.BorderSizePixel = 0
	div.Visible = expanded
	div.Parent = scroll
	table.insert(expandedOnlyNodes, div)

	-- New Playlist button
	local newPlBtn = Instance.new("TextButton")
	newPlBtn.LayoutOrder = 8
	newPlBtn.Size = UDim2.new(1, 0, 0, 38)
	newPlBtn.BackgroundColor3 = Theme.Colors.SurfaceHover
	newPlBtn.BackgroundTransparency = 0.9
	newPlBtn.Text = ""
	newPlBtn.AutoButtonColor = false
	newPlBtn.Visible = expanded
	newPlBtn.Parent = scroll
	Components.corner(newPlBtn, Theme.Radii.Pill)
	if Components.attachPress then
		Components.attachPress(newPlBtn, 0.96)
	end
	table.insert(expandedOnlyNodes, newPlBtn)

	local plusImg = Instance.new("ImageLabel")
	plusImg.AnchorPoint = Vector2.new(0, 0.5)
	plusImg.Position = UDim2.new(0, 16, 0.5, 0)
	plusImg.Size = UDim2.fromOffset(18, 18)
	plusImg.BackgroundTransparency = 1
	plusImg.Parent = newPlBtn
	Icons.apply(plusImg, "plus", Theme.Colors.TextPrimary)

	local plusLbl = Components.label(newPlBtn, "New playlist", 14, "Medium", Theme.Colors.TextPrimary)
	plusLbl.Position = UDim2.fromOffset(42, 0)
	plusLbl.Size = UDim2.new(1, -50, 1, 0)

	newPlBtn.MouseEnter:Connect(function()
		Components.tween(newPlBtn, Theme.Tweens.Fast, { BackgroundTransparency = 0.82 })
	end)
	newPlBtn.MouseLeave:Connect(function()
		Components.tween(newPlBtn, Theme.Tweens.Fast, { BackgroundTransparency = 0.9 })
	end)
	newPlBtn.MouseButton1Click:Connect(function()
		if callbacks.onNewPlaylist then
			callbacks.onNewPlaylist()
		end
	end)

	local playlistContainer = Instance.new("Frame")
	playlistContainer.LayoutOrder = 9
	playlistContainer.Size = UDim2.new(1, 0, 0, 0)
	playlistContainer.AutomaticSize = Enum.AutomaticSize.Y
	playlistContainer.BackgroundTransparency = 1
	playlistContainer.Visible = expanded
	playlistContainer.Parent = scroll
	Components.listLayout(playlistContainer, Enum.FillDirection.Vertical, 2)
	table.insert(expandedOnlyNodes, playlistContainer)

	local function refreshPlaylists()
		for _, c in ipairs(playlistContainer:GetChildren()) do
			if c:IsA("TextButton") then
				c:Destroy()
			end
		end

		local likedCount = #Player.getLikedList()
		local likedBtn = Instance.new("TextButton")
		likedBtn.Size = UDim2.new(1, 0, 0, 48)
		likedBtn.BackgroundColor3 = Theme.Colors.SurfaceHover
		likedBtn.BackgroundTransparency = 1
		likedBtn.Text = ""
		likedBtn.AutoButtonColor = false
		likedBtn.Parent = playlistContainer
		Components.corner(likedBtn, Theme.Radii.Card)

		local lBadge = Instance.new("Frame")
		lBadge.AnchorPoint = Vector2.new(0, 0.5)
		lBadge.Position = UDim2.new(0, 8, 0.5, 0)
		lBadge.Size = UDim2.fromOffset(26, 26)
		lBadge.BackgroundColor3 = Theme.Colors.BgElevated
		lBadge.BorderSizePixel = 0
		lBadge.Parent = likedBtn
		Components.corner(lBadge, Theme.Radii.MiniThumb)

		local lThumb = Instance.new("ImageLabel")
		lThumb.AnchorPoint = Vector2.new(0.5, 0.5)
		lThumb.Position = UDim2.fromScale(0.5, 0.5)
		lThumb.Size = UDim2.fromOffset(15, 15)
		lThumb.BackgroundTransparency = 1
		lThumb.Parent = lBadge
		Icons.apply(lThumb, "thumb_up", Theme.Colors.TextPrimary)

		local lTitle = Components.label(likedBtn, "Liked Music", 14, "Medium", Theme.Colors.TextPrimary)
		lTitle.Position = UDim2.fromOffset(42, 6)
		lTitle.Size = UDim2.new(1, -48, 0, 18)

		local lSub = Components.label(
			likedBtn,
			string.format("%d %s", likedCount, likedCount == 1 and "track" or "tracks"),
			11,
			"Regular",
			Theme.Colors.TextMuted
		)
		lSub.Position = UDim2.fromOffset(42, 24)
		lSub.Size = UDim2.new(1, -48, 0, 16)

		likedBtn.MouseEnter:Connect(function()
			Components.tween(likedBtn, Theme.Tweens.Fast, { BackgroundTransparency = 0.92 })
		end)
		likedBtn.MouseLeave:Connect(function()
			Components.tween(likedBtn, Theme.Tweens.Fast, { BackgroundTransparency = 1 })
		end)
		likedBtn.MouseButton1Click:Connect(function()
			if callbacks.onOpenLiked then
				callbacks.onOpenLiked()
			end
		end)

		for idx, pl in ipairs(Player.data.playlists or {}) do
			local pb = Instance.new("TextButton")
			pb.Size = UDim2.new(1, 0, 0, 44)
			pb.BackgroundColor3 = Theme.Colors.SurfaceHover
			pb.BackgroundTransparency = 1
			pb.Text = ""
			pb.AutoButtonColor = false
			pb.Parent = playlistContainer
			Components.corner(pb, Theme.Radii.Card)

			local pTitle = Components.label(pb, pl.name or "Playlist", 13, "Medium", Theme.Colors.TextPrimary)
			pTitle.Position = UDim2.fromOffset(12, 4)
			pTitle.Size = UDim2.new(1, -20, 0, 18)

			local count = #(pl.tracks or {})
			local pSub = Components.label(
				pb,
				string.format("%d %s", count, count == 1 and "track" or "tracks"),
				11,
				"Regular",
				Theme.Colors.TextMuted
			)
			pSub.Position = UDim2.fromOffset(12, 22)
			pSub.Size = UDim2.new(1, -20, 0, 16)

			pb.MouseEnter:Connect(function()
				Components.tween(pb, Theme.Tweens.Fast, { BackgroundTransparency = 0.92 })
			end)
			pb.MouseLeave:Connect(function()
				Components.tween(pb, Theme.Tweens.Fast, { BackgroundTransparency = 1 })
			end)
			pb.MouseButton1Click:Connect(function()
				if callbacks.onOpenPlaylist then
					callbacks.onOpenPlaylist(idx, pl)
				end
			end)
		end
	end

	refreshPlaylists()
	Player.on("library", refreshPlaylists)

	local function setActive(id)
		for key, item in pairs(navButtons) do
			local on = key == id
			item.active = on
			Components.tween(item.btn, Theme.Tweens.Fast, {
				BackgroundTransparency = 1,
			})
			item.txt.TextColor3 = on and Theme.Colors.TextPrimary or Theme.Colors.TextSecondary
			item.icon.ImageColor3 = on and Theme.Colors.TextPrimary or Theme.Colors.TextSecondary
			if on then
				local wasVisible = activePill.Visible
				activePillTarget = item.btn
				task.defer(function()
					syncActivePill(not wasVisible)
				end)
			end
		end
	end

	local function setExpanded(want, persist)
		if persist then
			preferredExpanded = want
			Player.data.settings.sidebarExpanded = preferredExpanded
			Storage.saveData(Player.data)
		end
		if expanded == want then return end
		expanded = want
		local targetW = expanded and Theme.Layout.SidebarExpanded or Theme.Layout.SidebarCollapsed
		if expanded then
			for _, lbl in ipairs(textLabels) do
				lbl.Visible = true
				lbl.TextTransparency = 1
				Components.tween(lbl, Theme.Tweens.Fast, { TextTransparency = 0 })
			end
			for _, node in ipairs(expandedOnlyNodes) do
				node.Visible = true
			end
			Components.tween(bar, Theme.Tweens.Smooth, { Size = UDim2.new(0, targetW, 1, 0) })
			task.delay(0.05, function() syncActivePill(false) end)
		else
			local fadeOut = TweenInfo.new(0.14, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
			for _, lbl in ipairs(textLabels) do
				Components.tween(lbl, fadeOut, { TextTransparency = 1 })
			end
			for _, node in ipairs(expandedOnlyNodes) do
				node.Visible = false
			end
			local tw = Components.tween(bar, Theme.Tweens.Smooth, { Size = UDim2.new(0, targetW, 1, 0) })
			tw.Completed:Connect(function()
				if not expanded then
					for _, lbl in ipairs(textLabels) do
						lbl.Visible = false
					end
				end
				syncActivePill(true)
			end)
		end

		if callbacks.onResize then
			callbacks.onResize(targetW)
		end
	end

	local function toggle()
		setExpanded(not expanded, true)
	end

	local function applyResponsive(windowWidth)
		compactByWidth = windowWidth < 780
		setExpanded(compactByWidth and false or preferredExpanded, false)
	end

	return {
		frame = bar,
		setActive = setActive,
		toggle = toggle,
		applyResponsive = applyResponsive,
		getWidth = function()
			return expanded and Theme.Layout.SidebarExpanded or Theme.Layout.SidebarCollapsed
		end,
		refreshPlaylists = refreshPlaylists,
		applyTheme = function()
			local baseBgT = math.clamp(tonumber(Theme.Settings.bgTransparency) or 0, 0, 0.5)
			bar.BackgroundColor3 = Theme.Colors.BgSidebar
			bar.BackgroundTransparency = baseBgT > 0 and math.clamp(baseBgT + 0.04, 0, 0.55) or 0
			rightBorder.BackgroundColor3 = Theme.Colors.Divider
			rightBorder.BackgroundTransparency = Theme.Settings.strokeTransparency or 0.88
			for _, item in pairs(navButtons) do
				Theme.applyFont(item.txt, "Medium")
				item.txt.TextColor3 = item.active and Theme.Colors.TextPrimary or Theme.Colors.TextSecondary
			end
			Theme.applyFont(plusLbl, "Medium")
			plusLbl.TextColor3 = Theme.Colors.TextPrimary
			refreshPlaylists()
		end,
	}
end

return Sidebar
