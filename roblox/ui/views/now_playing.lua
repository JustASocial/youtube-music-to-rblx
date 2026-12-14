local RunService = game:GetService("RunService")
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
	videoModeBtn.Text = "Visualize"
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

	-- Real-time Audio Visualizer (replaces Video mode)
	local vizBox = Instance.new("Frame")
	vizBox.Name = "VisualizerOverlay"
	vizBox.Size = UDim2.fromScale(1, 1)
	vizBox.BackgroundColor3 = Theme.Colors.BgPrimary
	vizBox.BackgroundTransparency = 0.28
	vizBox.Visible = false
	vizBox.ZIndex = 47
	vizBox.Parent = artFrame

	local vizRing = Instance.new("Frame")
	vizRing.AnchorPoint = Vector2.new(0.5, 0.42)
	vizRing.Position = UDim2.fromScale(0.5, 0.42)
	vizRing.Size = UDim2.fromOffset(116, 116)
	vizRing.BackgroundTransparency = 1
	vizRing.ZIndex = 48
	vizRing.Parent = vizBox
	Components.corner(vizRing, Theme.Radii.Pill)
	local vizRingStroke = Components.stroke(vizRing, currentAccent, 0.2, 3)

	local vizBars = {}
	local barCount = 24
	local barsHolder = Instance.new("Frame")
	barsHolder.AnchorPoint = Vector2.new(0.5, 1)
	barsHolder.Position = UDim2.new(0.5, 0, 1, -18)
	barsHolder.Size = UDim2.new(1, -28, 0, 96)
	barsHolder.BackgroundTransparency = 1
	barsHolder.ZIndex = 48
	barsHolder.Parent = vizBox

	for i = 1, barCount do
		local b = Instance.new("Frame")
		b.AnchorPoint = Vector2.new(0, 1)
		b.Position = UDim2.new((i - 1) / barCount, 2, 1, 0)
		b.Size = UDim2.new(1 / barCount, -4, 0, 8)
		b.BackgroundColor3 = currentAccent
		b.BorderSizePixel = 0
		b.ZIndex = 49
		b.Parent = barsHolder
		Components.corner(b, Theme.Radii.Pill)
		table.insert(vizBars, b)
	end

	local vizPhase = 0
	RunService.RenderStepped:Connect(function(dt)
		if not panel.Visible or Player.mode ~= "visualize" then
			return
		end
		vizPhase = vizPhase + dt * 6
		local loud = (Player.sound and Player.isPlaying) and math.clamp(Player.sound.PlaybackLoudness / 350, 0.05, 1.4) or 0.08
		local ringSz = math.floor(108 + loud * 44)
		vizRing.Size = UDim2.fromOffset(ringSz, ringSz)
		vizRingStroke.Color = currentAccent:Lerp(Color3.new(1, 1, 1), 0.35)
		for i, b in ipairs(vizBars) do
			local wave = 0.35 + 0.65 * math.abs(math.sin(vizPhase + i * 0.45))
			local h = math.clamp(math.floor(8 + wave * loud * 82), 6, 94)
			b.Size = UDim2.new(1 / barCount, -4, 0, h)
			b.BackgroundColor3 = currentAccent:Lerp(Theme.Colors.AccentRed, i / barCount * 0.45)
		end
	end)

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
	local cache = { id = nil, upNext = {}, related = {}, lyrics = nil, translated = {} }
	local translateLang = nil -- nil | "ru" | "en" | "es"
	local syncedLineLabels = {}
	local lastActiveLineIdx = 0
	local manualScrollUntil = 0

	rightBody:GetPropertyChangedSignal("CanvasPosition"):Connect(function()
		if activeTab == "lyrics" then
			manualScrollUntil = os.clock() + 3.0
		end
	end)

	local function translateText(text, targetLang)
		local out = {}
		-- Split into chunks <= 1200 chars to respect URL limits
		local pos = 1
		while pos <= #text do
			local chunk = text:sub(pos, pos + 1199)
			local url = string.format(
				"https://translate.googleapis.com/translate_a/single?client=gtx&sl=auto&tl=%s&dt=t&q=%s",
				Http.urlEncode(targetLang),
				Http.urlEncode(chunk)
			)
			local ok, data = pcall(function()
				return Http.getJson(url)
			end)
			if ok and type(data) == "table" and type(data[1]) == "table" then
				for _, seg in ipairs(data[1]) do
					if type(seg) == "table" and seg[1] then
						table.insert(out, tostring(seg[1]))
					end
				end
			else
				return nil
			end
			pos = pos + 1200
		end
		return table.concat(out)
	end

	local function renderRight()
		syncedLineLabels = {}
		lastActiveLineIdx = 0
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
			if not lyr.available or (not lyr.lyrics and not lyr.synced) then
				local l = Components.label(rightBody, "Lyrics not available for this track.", 14, "Regular", Theme.Colors.TextSecondary)
				l.Size = UDim2.new(1, 0, 0, 32)
				l.ZIndex = 46
				return
			end

			local topTools = Instance.new("Frame")
			topTools.Size = UDim2.new(1, 0, 0, 36)
			topTools.BackgroundTransparency = 1
			topTools.ZIndex = 46
			topTools.Parent = rightBody
			Components.listLayout(topTools, Enum.FillDirection.Horizontal, 8, Enum.HorizontalAlignment.Left, Enum.VerticalAlignment.Center)

			local copyBtn = Components.pillChip(topTools, "Copy", false, function()
				local txt = lyr.lyrics or ""
				if type(setclipboard) == "function" then
					pcall(setclipboard, txt)
					Player.toast("Lyrics copied")
				else
					Player.toast("Clipboard unavailable")
				end
			end)
			copyBtn.Size = UDim2.fromOffset(0, 30)
			copyBtn.ZIndex = 47

			for _, langDef in ipairs({
				{ code = nil, label = "Original" },
				{ code = "ru", label = "RU" },
				{ code = "en", label = "EN" },
				{ code = "es", label = "ES" },
			}) do
				local sel = translateLang == langDef.code
				local lb = Components.pillChip(topTools, langDef.label, sel, function()
					translateLang = langDef.code
					if translateLang and not cache.translated[translateLang] then
						Player.toast("Translating lyrics...")
						task.spawn(function()
							local srcText = lyr.lyrics or ""
							if lyr.synced and #lyr.synced > 0 then
								local lines = {}
								for _, sl in ipairs(lyr.synced) do
									table.insert(lines, sl.text)
								end
								srcText = table.concat(lines, "\n")
							end
							local res = translateText(srcText, translateLang)
							if res then
								cache.translated[translateLang] = res
								if activeTab == "lyrics" then
									renderRight()
								end
							else
								Player.toast("Translation failed (network error)")
								translateLang = nil
								if activeTab == "lyrics" then
									renderRight()
								end
							end
						end)
					else
						renderRight()
					end
				end)
				lb.Size = UDim2.fromOffset(0, 30)
				lb.ZIndex = 47
			end

			local translatedText = translateLang and cache.translated[translateLang] or nil
			if lyr.synced and #lyr.synced > 0 and not translatedText then
				for idx, line in ipairs(lyr.synced) do
					local lbl = Instance.new("TextLabel")
					lbl.LayoutOrder = idx + 1
					lbl.AutomaticSize = Enum.AutomaticSize.Y
					lbl.Size = UDim2.new(1, 0, 0, 26)
					lbl.BackgroundTransparency = 1
					Theme.applyFont(lbl, "Medium")
					lbl.TextSize = 15
					lbl.TextWrapped = true
					lbl.TextXAlignment = Enum.TextXAlignment.Left
					lbl.TextColor3 = Theme.Colors.TextSecondary
					lbl.Text = line.text
					lbl.ZIndex = 46
					lbl.Parent = rightBody
					table.insert(syncedLineLabels, { time = line.time, label = lbl })
				end
				return
			end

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
			box.Text = (translatedText or lyr.lyrics or "") .. (lyr.source and ("\n\n" .. lyr.source) or "")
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
		Player.setMode("visualize")
	end)

	Player.on("time", function(pos)
		if activeTab ~= "lyrics" or not panel.Visible or #syncedLineLabels == 0 then
			return
		end
		local activeIdx = 0
		for i, item in ipairs(syncedLineLabels) do
			if pos >= item.time then
				activeIdx = i
			else
				break
			end
		end
		if activeIdx ~= lastActiveLineIdx then
			lastActiveLineIdx = activeIdx
			for i, item in ipairs(syncedLineLabels) do
				local isAct = i == activeIdx
				item.label.TextColor3 = isAct and Theme.Colors.TextPrimary or Theme.Colors.TextMuted
				item.label.TextSize = isAct and 18 or 14
				Theme.applyFont(item.label, isAct and "Bold" or "Medium")
			end
			if activeIdx > 0 and os.clock() > manualScrollUntil then
				local targetLbl = syncedLineLabels[activeIdx].label
				local relY = targetLbl.AbsolutePosition.Y - rightBody.AbsolutePosition.Y + rightBody.CanvasPosition.Y - 80
				Components.tween(rightBody, Theme.Tweens.Smooth, {
					CanvasPosition = Vector2.new(0, math.max(0, relY)),
				})
			end
		end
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
		local isViz = Player.mode == "visualize"
		songModeBtn.BackgroundTransparency = isViz and 1 or 0
		songModeBtn.TextColor3 = isViz and Theme.Colors.TextSecondary or Theme.Colors.TextPrimary
		videoModeBtn.BackgroundTransparency = isViz and 0 or 1
		videoModeBtn.TextColor3 = isViz and Theme.Colors.TextPrimary or Theme.Colors.TextSecondary
		vizBox.Visible = isViz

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

		cache = { id = track.id, upNext = {}, related = {}, lyrics = nil, translated = {} }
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
			local lyrUrl = string.format(
				"%s/lyrics?id=%s&title=%s&artist=%s",
				Config.WORKER_URL,
				Http.urlEncode(track.id),
				Http.urlEncode(track.title or ""),
				Http.urlEncode(track.artist or "")
			)
			local lyr = Http.getJson(lyrUrl)
			if cache.id == track.id then
				cache.lyrics = lyr or { available = false }
				if activeTab == "lyrics" then
					renderRight()
				end
			end
		end)
	end)

	local isOpenState = false
	return {
		frame = panel,
		setOpen = function(open)
			isOpenState = open == true
			if isOpenState then
				panel.Visible = true
				Components.tween(panel, Theme.Tweens.Slow, { Position = UDim2.fromScale(0, 0) })
				renderRight()
			else
				local tw = Components.tween(panel, Theme.Tweens.Smooth, { Position = UDim2.fromScale(0, 1) })
				tw.Completed:Connect(function()
					if not isOpenState then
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
