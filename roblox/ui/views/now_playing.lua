local Http = require("core/http")
local Config = require("core/config")
local Player = require("core/player")
local Theme = require("ui/theme")
local Icons = require("ui/icons")
local Components = require("ui/components")

local NowPlayingView = {}

function NowPlayingView.create(parent, callbacks)
	local onMore = callbacks and callbacks.onMore
	local onAddToPlaylist = callbacks and callbacks.onAddToPlaylist

	local panel = Instance.new("Frame")
	panel.Name = "NowPlayingOverlay"
	panel.Position = UDim2.new(0, 0, 1, 0)
	panel.Size = UDim2.new(1, 0, 1, -Theme.Layout.PlayerBarHeight)
	panel.BackgroundColor3 = Theme.Colors.BgPrimary
	panel.BorderSizePixel = 0
	panel.Visible = false
	panel.ClipsDescendants = true
	panel.ZIndex = 40
	panel.Parent = parent
	local panelCorner = Components.corner(panel, Theme.Radii.Window)

	local bottomSkirt = Instance.new("Frame")
	bottomSkirt.AnchorPoint = Vector2.new(0, 1)
	bottomSkirt.Position = UDim2.fromScale(0, 1)
	bottomSkirt.Size = UDim2.new(1, 0, 0, 22)
	bottomSkirt.BackgroundColor3 = Theme.Colors.BgPrimary
	bottomSkirt.BorderSizePixel = 0
	bottomSkirt.ZIndex = 40
	bottomSkirt.Parent = panel

	local ambientBg = Instance.new("Frame")
	ambientBg.Size = UDim2.fromScale(1, 1)
	ambientBg.BackgroundColor3 = Theme.Colors.BgPrimary
	ambientBg.BackgroundTransparency = 0
	ambientBg.BorderSizePixel = 0
	ambientBg.ZIndex = 41
	ambientBg.Parent = panel

	local currentAccent = Color3.fromRGB(48, 22, 28)
	local ambientGrad = Instance.new("UIGradient")
	ambientGrad.Rotation = 115
	ambientGrad.Parent = ambientBg

	local function refreshAmbientGradient()
		local enabled = Theme.Settings.adaptiveGradient ~= false
		local intensity = math.clamp(tonumber(Theme.Settings.adaptiveIntensity) or 0.55, 0, 1)
		local topColor = enabled
			and Theme.Colors.BgPrimary:Lerp(currentAccent, intensity * 0.72)
			or Theme.Colors.BgPrimary
		ambientGrad.Color = ColorSequence.new({
			ColorSequenceKeypoint.new(0, topColor),
			ColorSequenceKeypoint.new(0.58, Theme.Colors.BgPrimary:Lerp(topColor, 0.25)),
			ColorSequenceKeypoint.new(1, Theme.Colors.BgPrimary),
		})
	end
	refreshAmbientGradient()

	local topRow = Instance.new("Frame")
	topRow.Size = UDim2.new(1, 0, 0, 52)
	topRow.BackgroundTransparency = 1
	topRow.ZIndex = 45
	topRow.Parent = panel
	Components.padding(topRow, 10, 20, 0, 20)

	local collapseBtn = Components.iconButton(topRow, "collapse", 36, 22, function()
		if callbacks and callbacks.onClose then
			callbacks.onClose()
		end
	end)
	collapseBtn.ZIndex = 46

	local split = Instance.new("Frame")
	split.Position = UDim2.fromOffset(0, 52)
	split.Size = UDim2.new(1, 0, 1, -52)
	split.BackgroundTransparency = 1
	split.ZIndex = 43
	split.Parent = panel
	Components.padding(split, 8, 28, 20, 28)

	-- Left Column: Song | Video + Large Cover + Title + Actions
	local left = Instance.new("Frame")
	left.Size = UDim2.new(0.5, -14, 1, 0)
	left.BackgroundTransparency = 1
	left.ZIndex = 44
	left.Parent = split

	local modePill = Instance.new("Frame")
	modePill.AnchorPoint = Vector2.new(0.5, 0)
	modePill.Position = UDim2.new(0.5, 0, 0, 0)
	modePill.Size = UDim2.fromOffset(172, 34)
	modePill.BackgroundColor3 = Color3.new(1, 1, 1)
	modePill.BackgroundTransparency = 0.91
	modePill.ZIndex = 45
	modePill.Parent = left
	Components.corner(modePill, Theme.Radii.Pill)

	local songModeBtn = Instance.new("TextButton")
	songModeBtn.Position = UDim2.fromOffset(3, 3)
	songModeBtn.Size = UDim2.new(0.5, -4, 1, -6)
	songModeBtn.BackgroundColor3 = Theme.Colors.SurfaceActive
	songModeBtn.Text = "Song"
	songModeBtn.TextSize = 13
	songModeBtn.TextColor3 = Theme.Colors.TextPrimary
	songModeBtn.AutoButtonColor = false
	songModeBtn.ZIndex = 46
	Theme.applyFont(songModeBtn, "Medium")
	songModeBtn.Parent = modePill
	Components.corner(songModeBtn, Theme.Radii.Pill)

	local videoModeBtn = Instance.new("TextButton")
	videoModeBtn.Position = UDim2.new(0.5, 1, 0, 3)
	videoModeBtn.Size = UDim2.new(0.5, -4, 1, -6)
	videoModeBtn.BackgroundColor3 = Theme.Colors.SurfaceActive
	videoModeBtn.BackgroundTransparency = 1
	videoModeBtn.Text = "Video"
	videoModeBtn.TextSize = 13
	videoModeBtn.TextColor3 = Theme.Colors.TextSecondary
	videoModeBtn.AutoButtonColor = false
	videoModeBtn.ZIndex = 46
	Theme.applyFont(videoModeBtn, "Medium")
	videoModeBtn.Parent = modePill
	Components.corner(videoModeBtn, Theme.Radii.Pill)

	local artFrame = Instance.new("Frame")
	artFrame.AnchorPoint = Vector2.new(0.5, 0)
	artFrame.Position = UDim2.new(0.5, 0, 0, 48)
	artFrame.Size = UDim2.fromOffset(276, 276)
	artFrame.BackgroundColor3 = Theme.Colors.BgCard
	artFrame.ClipsDescendants = true
	artFrame.ZIndex = 45
	artFrame.Parent = left
	Components.corner(artFrame, Theme.Radii.Card)

	local artPh = Instance.new("ImageLabel")
	artPh.AnchorPoint = Vector2.new(0.5, 0.5)
	artPh.Position = UDim2.fromScale(0.5, 0.5)
	artPh.Size = UDim2.fromOffset(64, 64)
	artPh.BackgroundTransparency = 1
	artPh.ImageTransparency = 0.45
	artPh.ZIndex = 45
	artPh.Parent = artFrame
	Icons.apply(artPh, "music_note", Theme.Colors.TextMuted)

	local artImg = Instance.new("ImageLabel")
	artImg.Size = UDim2.fromScale(1, 1)
	artImg.BackgroundTransparency = 1
	artImg.ScaleType = Enum.ScaleType.Crop
	artImg.ZIndex = 46
	artImg.Parent = artFrame

	local npTitle = Components.label(left, "Select a song to play", 18, "Bold", Theme.Colors.TextPrimary)
	npTitle.AnchorPoint = Vector2.new(0.5, 0)
	npTitle.Position = UDim2.new(0.5, 0, 0, 338)
	npTitle.Size = UDim2.new(0.88, 0, 0, 24)
	npTitle.TextXAlignment = Enum.TextXAlignment.Center
	npTitle.ZIndex = 45

	local npArtist = Components.label(left, "YouTube Music", 13, "Regular", Theme.Colors.TextSecondary)
	npArtist.AnchorPoint = Vector2.new(0.5, 0)
	npArtist.Position = UDim2.new(0.5, 0, 0, 364)
	npArtist.Size = UDim2.new(0.88, 0, 0, 18)
	npArtist.TextXAlignment = Enum.TextXAlignment.Center
	npArtist.ZIndex = 45

	local quickRow = Instance.new("Frame")
	quickRow.AnchorPoint = Vector2.new(0.5, 0)
	quickRow.Position = UDim2.new(0.5, 0, 0, 390)
	quickRow.Size = UDim2.fromOffset(220, 38)
	quickRow.BackgroundTransparency = 1
	quickRow.ZIndex = 45
	quickRow.Parent = left
	Components.listLayout(quickRow, Enum.FillDirection.Horizontal, 8, Enum.HorizontalAlignment.Center, Enum.VerticalAlignment.Center)

	local npDisBtn, npDisIcon = Components.iconButton(quickRow, "thumb_down", 34, 18, function()
		if Player.currentTrack then
			Player.toggleDislike(Player.currentTrack)
		end
	end)
	npDisBtn.ZIndex = 46
	local npLikeBtn, npLikeIcon = Components.iconButton(quickRow, "thumb_up", 34, 18, function()
		if Player.currentTrack then
			Player.toggleLike(Player.currentTrack)
		end
	end)
	npLikeBtn.ZIndex = 46
	local npSaveBtn = Components.iconButton(quickRow, "playlist_add", 34, 18, function()
		if Player.currentTrack and onAddToPlaylist then
			onAddToPlaylist(Player.currentTrack)
		end
	end)
	npSaveBtn.ZIndex = 46
	local npDlBtn, npDlIcon = Components.iconButton(quickRow, "download", 34, 18, function()
		if Player.currentTrack then
			Player.downloadTrack(Player.currentTrack)
		end
	end)
	npDlBtn.ZIndex = 46
	local npMoreBtn = Components.iconButton(quickRow, "more_vert", 34, 18, function()
		if Player.currentTrack and onMore then
			onMore(Player.currentTrack, npMoreBtn)
		end
	end)
	npMoreBtn.ZIndex = 46

	-- Right Column: UP NEXT | LYRICS | RELATED
	local right = Instance.new("Frame")
	right.AnchorPoint = Vector2.new(1, 0)
	right.Position = UDim2.fromScale(1, 0)
	right.Size = UDim2.new(0.5, -14, 1, 0)
	right.BackgroundTransparency = 1
	right.ZIndex = 44
	right.Parent = split

	local tabRow = Instance.new("Frame")
	tabRow.Size = UDim2.new(1, 0, 0, 40)
	tabRow.BackgroundTransparency = 1
	tabRow.ZIndex = 45
	tabRow.Parent = right
	Components.listLayout(tabRow, Enum.FillDirection.Horizontal, 0, Enum.HorizontalAlignment.Left, Enum.VerticalAlignment.Center)

	local tabLine = Instance.new("Frame")
	tabLine.Position = UDim2.fromOffset(0, 39)
	tabLine.Size = UDim2.new(1, 0, 0, 1)
	tabLine.BackgroundColor3 = Theme.Colors.Divider
	tabLine.BackgroundTransparency = 0.88
	tabLine.BorderSizePixel = 0
	tabLine.ZIndex = 44
	tabLine.Parent = right

	local rightBody = Instance.new("ScrollingFrame")
	rightBody.Position = UDim2.fromOffset(0, 48)
	rightBody.Size = UDim2.new(1, 0, 1, -52)
	rightBody.BackgroundTransparency = 1
	rightBody.BorderSizePixel = 0
	rightBody.ScrollBarThickness = 4
	rightBody.ScrollBarImageColor3 = Theme.Colors.TextMuted
	rightBody.ScrollBarImageTransparency = 0.75
	rightBody.CanvasSize = UDim2.new(0, 0, 0, 0)
	rightBody.AutomaticCanvasSize = Enum.AutomaticSize.Y
	rightBody.ZIndex = 45
	rightBody.Parent = right
	Components.padding(rightBody, 8, 8, 24, 0)
	Components.listLayout(rightBody, Enum.FillDirection.Vertical, 4)

	local activeTab = "upnext"
	local tabBtns = {}
	local cache = { id = nil, upNext = {}, related = {}, lyrics = nil }

	local function renderRight()
		for _, c in ipairs(rightBody:GetChildren()) do
			if not c:IsA("UIListLayout") and not c:IsA("UIPadding") then
				c:Destroy()
			end
		end

		if activeTab == "lyrics" then
			local lyr = cache.lyrics
			if not lyr then
				local l = Components.label(rightBody, "Fetching lyrics...", 14, "Regular", Theme.Colors.TextSecondary)
				l.Size = UDim2.new(1, 0, 0, 32)
				l.ZIndex = 46
				return
			end
			if not lyr.available or not lyr.lyrics then
				local l = Components.label(rightBody, "Lyrics not available for this track.", 14, "Regular", Theme.Colors.TextSecondary)
				l.Size = UDim2.new(1, 0, 0, 32)
				l.ZIndex = 46
				return
			end

			local topTools = Instance.new("Frame")
			topTools.Size = UDim2.new(1, 0, 0, 34)
			topTools.BackgroundTransparency = 1
			topTools.ZIndex = 46
			topTools.Parent = rightBody

			local copyBtn = Components.pillChip(topTools, "Copy lyrics", false, function()
				if type(setclipboard) == "function" then
					pcall(setclipboard, lyr.lyrics)
					Player.toast("Lyrics copied")
				else
					Player.toast("Clipboard unavailable")
				end
			end)
			copyBtn.Size = UDim2.fromOffset(0, 30)
			copyBtn.ZIndex = 47

			local box = Instance.new("TextLabel")
			box.AutomaticSize = Enum.AutomaticSize.Y
			box.Size = UDim2.new(1, 0, 0, 0)
			box.BackgroundTransparency = 1
			Theme.applyFont(box, "Medium")
			box.TextSize = 15
			box.LineHeight = 1.45
			box.TextWrapped = true
			box.TextXAlignment = Enum.TextXAlignment.Left
			box.TextColor3 = Theme.Colors.TextPrimary
			box.Text = lyr.lyrics .. (lyr.source and ("\n\n" .. lyr.source) or "")
			box.ZIndex = 46
			box.Parent = rightBody
			return
		end

		if activeTab == "upnext" then
			local queue = Player.queue or {}
			if #queue > 1 then
				local qHead = Instance.new("Frame")
				qHead.Size = UDim2.new(1, 0, 0, 28)
				qHead.BackgroundTransparency = 1
				qHead.ZIndex = 46
				qHead.Parent = rightBody

				local qTitle = Components.label(
					qHead,
					string.format("Playing from queue (%d)", #queue),
					12,
					"Medium",
					Theme.Colors.TextSecondary
				)
				qTitle.Size = UDim2.new(1, -80, 1, 0)
				qTitle.ZIndex = 47

				local clrBtn = Components.pillChip(qHead, "Clear", false, function()
					Player.clearQueue()
				end)
				clrBtn.AnchorPoint = Vector2.new(1, 0.5)
				clrBtn.Position = UDim2.fromScale(1, 0.5)
				clrBtn.Size = UDim2.fromOffset(0, 24)
				clrBtn.ZIndex = 47
			end

			local listToRender = (#queue > 1) and queue or (cache.upNext or {})
			local usingQueue = (#queue > 1)
			if #listToRender == 0 then
				local empty = Components.label(rightBody, "Play a song to see upcoming tracks.", 14, "Regular", Theme.Colors.TextSecondary)
				empty.Size = UDim2.new(1, 0, 0, 30)
				empty.ZIndex = 46
				return
			end

			for i, tr in ipairs(listToRender) do
				local isCur = usingQueue and (i == Player.queueIndex)
					or (Player.currentTrack and Player.currentTrack.id == tr.id)
				local r = Components.trackRow(rightBody, tr, i, isCur, function()
					if usingQueue then
						Player.jumpToQueue(i)
					else
						Player.playTrack(tr, listToRender, i)
					end
				end, onMore, {
					onRemove = (usingQueue and i ~= Player.queueIndex) and function(_, idx)
						Player.removeFromQueue(idx)
					end or nil,
				})
				r.frame.ZIndex = 46
				r.frame.LayoutOrder = i + 1
				Player.loadThumb(tr.id, tr.thumbnail, r.thumb)
			end
		else
			local list = cache.related or {}
			if #list == 0 then
				local empty = Components.label(rightBody, "Loading related music...", 14, "Regular", Theme.Colors.TextSecondary)
				empty.Size = UDim2.new(1, 0, 0, 30)
				empty.ZIndex = 46
				return
			end
			for i, tr in ipairs(list) do
				local isCur = Player.currentTrack and Player.currentTrack.id == tr.id
				local r = Components.trackRow(rightBody, tr, i, isCur, function()
					Player.playTrack(tr, list, i)
				end, onMore, {
					inlineActions = true,
					onLike = function(t)
						Player.toggleLike(t)
					end,
				})
				r.frame.ZIndex = 46
				r.frame.LayoutOrder = i
				Player.loadThumb(tr.id, tr.thumbnail, r.thumb)
			end
		end
	end

	local function createTab(id, label)
		local btn = Instance.new("TextButton")
		btn.Size = UDim2.new(1 / 3, 0, 1, 0)
		btn.BackgroundTransparency = 1
		btn.Text = label
		Theme.applyFont(btn, "Medium")
		btn.TextSize = 13
		btn.TextColor3 = Theme.Colors.TextSecondary
		btn.ZIndex = 46
		btn.Parent = tabRow

		local ind = Instance.new("Frame")
		ind.AnchorPoint = Vector2.new(0.5, 1)
		ind.Position = UDim2.fromScale(0.5, 1)
		ind.Size = UDim2.new(0.7, 0, 0, 2)
		ind.BackgroundColor3 = Theme.Colors.TextPrimary
		ind.BorderSizePixel = 0
		ind.Visible = false
		ind.ZIndex = 47
		ind.Parent = btn

		btn.MouseButton1Click:Connect(function()
			activeTab = id
			for k, pair in pairs(tabBtns) do
				local on = k == id
				pair.btn.TextColor3 = on and Theme.Colors.TextPrimary or Theme.Colors.TextSecondary
				pair.ind.Visible = on
			end
			renderRight()
		end)
		tabBtns[id] = { btn = btn, ind = ind }
	end

	createTab("upnext", "UP NEXT")
	createTab("lyrics", "LYRICS")
	createTab("related", "RELATED")
	tabBtns.upnext.btn.TextColor3 = Theme.Colors.TextPrimary
	tabBtns.upnext.ind.Visible = true

	songModeBtn.MouseButton1Click:Connect(function()
		Player.setMode("audio")
	end)
	videoModeBtn.MouseButton1Click:Connect(function()
		Player.setMode("video")
	end)

	Player.on("ambient", function(color3)
		currentAccent = color3
		refreshAmbientGradient()
	end)

	Player.on("queue", function()
		if activeTab == "upnext" and panel.Visible then
			renderRight()
		end
	end)

	Player.on("state", function()
		local isVid = Player.mode == "video"
		songModeBtn.BackgroundTransparency = isVid and 1 or 0
		songModeBtn.TextColor3 = isVid and Theme.Colors.TextSecondary or Theme.Colors.TextPrimary
		videoModeBtn.BackgroundTransparency = isVid and 0 or 1
		videoModeBtn.TextColor3 = isVid and Theme.Colors.TextPrimary or Theme.Colors.TextSecondary

		if Player.currentTrack then
			npLikeIcon.ImageColor3 = Player.isLiked(Player.currentTrack.id) and Theme.Colors.AccentRed or Theme.Colors.TextMuted
			npDisIcon.ImageColor3 = Player.isDisliked(Player.currentTrack.id) and Theme.Colors.TextPrimary or Theme.Colors.TextMuted
			local dl = Player.isDownloaded(Player.currentTrack.id)
			Icons.apply(npDlIcon, dl and "check" or "download", dl and Theme.Colors.AccentRed or Theme.Colors.TextMuted)
		end
	end)

	Player.on("track", function(track)
		if not track then
			return
		end
		artPh.Visible = false
		npTitle.Text = track.title or "Unknown"
		npArtist.Text = track.artist or ""
		Player.loadThumb(track.id, track.thumbnail, artImg)

		cache = { id = track.id, upNext = {}, related = {}, lyrics = nil }
		renderRight()

		task.spawn(function()
			local rel = Http.getJson(Config.WORKER_URL .. "/related?id=" .. Http.urlEncode(track.id))
			if cache.id == track.id and rel then
				cache.upNext = rel.upNext or {}
				cache.related = rel.related or {}
				renderRight()
			end
		end)
		task.spawn(function()
			local lyr = Http.getJson(Config.WORKER_URL .. "/lyrics?id=" .. Http.urlEncode(track.id))
			if cache.id == track.id then
				cache.lyrics = lyr or { available = false }
				if activeTab == "lyrics" then
					renderRight()
				end
			end
		end)
	end)

	return {
		frame = panel,
		setOpen = function(open)
			if open then
				panel.Visible = true
				Components.tween(panel, Theme.Tweens.Slow, { Position = UDim2.fromScale(0, 0) })
				renderRight()
			else
				local tw = Components.tween(panel, Theme.Tweens.Smooth, { Position = UDim2.fromScale(0, 1) })
				tw.Completed:Connect(function()
					if panel.Position.Y.Scale > 0.9 then
						panel.Visible = false
					end
				end)
			end
		end,
		applyTheme = function()
			panel.BackgroundColor3 = Theme.Colors.BgPrimary
			bottomSkirt.BackgroundColor3 = Theme.Colors.BgPrimary
			ambientBg.BackgroundColor3 = Theme.Colors.BgPrimary
			panelCorner.CornerRadius = Theme.Radii.Window
			refreshAmbientGradient()
			npTitle.TextColor3 = Theme.Colors.TextPrimary
			npArtist.TextColor3 = Theme.Colors.TextSecondary
			Theme.applyFont(npTitle, "Bold")
			Theme.applyFont(npArtist, "Regular")
			for _, pair in pairs(tabBtns) do
				Theme.applyFont(pair.btn, "Medium")
				pair.ind.BackgroundColor3 = Theme.Colors.TextPrimary
			end
		end,
	}
end

return NowPlayingView
