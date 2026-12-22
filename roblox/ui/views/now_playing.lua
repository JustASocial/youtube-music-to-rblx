local Http = require("core/http")
local Config = require("core/config")
local Player = require("core/player")
local Theme = require("ui/theme")
local Icons = require("ui/icons")
local Components = require("ui/components")
local Scheduler = require("core/scheduler")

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
	ambientBg.ClipsDescendants = true
	local ambientCorner = Components.corner(ambientBg, Theme.Radii.Window)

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

	local windowActions = Instance.new("Frame")
	windowActions.AnchorPoint = Vector2.new(1, 0)
	windowActions.Position = UDim2.new(1, -20, 0, 9)
	windowActions.Size = UDim2.fromOffset(72, 34)
	windowActions.BackgroundTransparency = 1
	windowActions.ZIndex = 46
	windowActions.Parent = topRow
	Components.listLayout(windowActions, Enum.FillDirection.Horizontal, 4, Enum.HorizontalAlignment.Right, Enum.VerticalAlignment.Center)
	local minimizeBtn = Components.iconButton(windowActions, "minimize", 34, 18, function()
		if callbacks and callbacks.onMinimize then callbacks.onMinimize() end
	end, Theme.Colors.TextPrimary)
	minimizeBtn.ZIndex = 47
	local closeGuiBtn = Components.iconButton(windowActions, "close", 34, 18, function()
		if callbacks and callbacks.onCloseGui then callbacks.onCloseGui() end
	end, Theme.Colors.TextPrimary)
	closeGuiBtn.ZIndex = 47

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

	-- Smoothed, accent-colored radial visualizer driven by PlaybackLoudness.
	local vizBox = Instance.new("Frame")
	vizBox.Name = "VisualizerOverlay"
	vizBox.Size = UDim2.fromScale(1, 1)
	vizBox.BackgroundColor3 = Theme.Colors.BgPrimary
	vizBox.BackgroundTransparency = 0.06
	vizBox.Visible = false
	vizBox.ZIndex = 47
	vizBox.Parent = artFrame

	local vizBgGrad = Instance.new("UIGradient")
	vizBgGrad.Rotation = 135
	vizBgGrad.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, currentAccent:Lerp(Theme.Colors.BgPrimary, 0.45)),
		ColorSequenceKeypoint.new(1, Theme.Colors.BgPrimary),
	})
	vizBgGrad.Parent = vizBox

	local vizBars = {}
	local vizHeights = {}
	local barCount = 56
	local radius = 72
	for i = 1, barCount do
		local angle = ((i - 1) / barCount) * math.pi * 2
		local deg = math.deg(angle) + 90
		local b = Instance.new("Frame")
		b.AnchorPoint = Vector2.new(0.5, 1)
		b.Position = UDim2.new(0.5, math.cos(angle) * radius, 0.5, math.sin(angle) * radius)
		b.Size = UDim2.fromOffset(4, 10)
		b.Rotation = deg
		b.BackgroundColor3 = Theme.Colors.AccentRed
		b.BorderSizePixel = 0
		b.ZIndex = 50
		b.Parent = vizBox
		Components.corner(b, Theme.Radii.Pill)
		vizBars[i] = { frame = b, angle = angle }
		vizHeights[i] = 10
	end

	local vizCenterArt = Instance.new("ImageLabel")
	vizCenterArt.AnchorPoint = Vector2.new(0.5, 0.5)
	vizCenterArt.Position = UDim2.fromScale(0.5, 0.5)
	vizCenterArt.Size = UDim2.fromOffset(112, 112)
	vizCenterArt.BackgroundColor3 = Theme.Colors.BgCard
	vizCenterArt.ScaleType = Enum.ScaleType.Crop
	vizCenterArt.ZIndex = 52
	vizCenterArt.Parent = vizBox
	Components.corner(vizCenterArt, Theme.Radii.Pill)
	Components.stroke(vizCenterArt, Color3.new(1, 1, 1), 0.7, 2)

	local vizPhase = 0
	local smoothLoud = 0.1
	local vizOff
	local function startVisualizerScheduler()
		if vizOff then return end
		vizOff = Scheduler.add("now-playing-visualizer", function(dt)
			if not panel.Visible or Player.mode ~= "visualize" then vizOff = nil; return false end
		vizPhase = vizPhase + dt * 4.5
		local rawLoud = (Player.sound and Player.isPlaying)
			and math.clamp(Player.sound.PlaybackLoudness / 260, 0, 1.4) or 0
		local previousLoud = smoothLoud
		local response = rawLoud > smoothLoud and 18 or 7
		smoothLoud += (rawLoud - smoothLoud) * math.clamp(dt * response, 0.06, 0.6)
		local beatPulse = math.clamp((rawLoud - previousLoud) * 2.4, 0, 0.7)

		local artSz = math.floor(110 + smoothLoud * 12)
		vizCenterArt.Size = UDim2.fromOffset(artSz, artSz)
		vizCenterArt.Image = artImg.Image

		local curRadius = (artSz / 2) + 6
		for i = 1, barCount do
			local item = vizBars[i]
			local band = 0.42 + 0.3 * math.abs(math.sin(i * 0.19 + vizPhase * 0.62))
				+ 0.28 * math.abs(math.cos(i * 0.071 - vizPhase * 0.37))
			local wave = math.clamp((smoothLoud * band) + beatPulse, 0, 1.2)
			local targetH = math.clamp(7 + wave * 45, 7, 61)
			local responseRate = targetH > vizHeights[i] and 19 or 8
			vizHeights[i] += (targetH - vizHeights[i]) * math.clamp(dt * responseRate, 0.06, 0.62)
			local h = math.floor(vizHeights[i])
			item.frame.Position = UDim2.new(0.5, math.cos(item.angle) * curRadius, 0.5, math.sin(item.angle) * curRadius)
			item.frame.Size = UDim2.fromOffset(4, h)
			item.frame.BackgroundColor3 = Theme.Colors.AccentRed:Lerp(Color3.new(1, 1, 1), (h / 61) * 0.34)
		end
			return true
		end, 1 / 18)
	end
	panel:GetPropertyChangedSignal("Visible"):Connect(function()
		if panel.Visible then startVisualizerScheduler() end
	end)
	Player.on("state", startVisualizerScheduler)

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
		local chunks = {}
		local cur = {}
		local curLen = 0
		for line in (text .. "\n"):gmatch("([^\r\n]*)\r?\n") do
			if curLen + #line + 1 > 900 and #cur > 0 then
				table.insert(chunks, table.concat(cur, "\n"))
				cur = { line }
				curLen = #line
			else
				table.insert(cur, line)
				curLen += #line + 1
			end
		end
		if #cur > 0 then
			table.insert(chunks, table.concat(cur, "\n"))
		end

		local out = {}
		for _, chunk in ipairs(chunks) do
			local translated = nil
			-- 1. clients5.google.com (direct, fast, preserves newlines cleanly)
			local c5Url = string.format(
				"https://clients5.google.com/translate_a/t?client=dict-chrome-ex&sl=auto&tl=%s&q=%s",
				Http.urlEncode(targetLang),
				Http.urlEncode(chunk)
			)
			local okC5, d5 = pcall(function() return Http.getJson(c5Url) end)
			if okC5 and type(d5) == "table" then
				if type(d5[1]) == "string" then
					translated = d5[1]
				elseif type(d5[1]) == "table" and type(d5[1][1]) == "string" then
					translated = d5[1][1]
				end
			end

			-- 2. translate.googleapis.com fallback
			if not translated or translated == "" then
				local gUrl = string.format(
					"https://translate.googleapis.com/translate_a/single?client=gtx&sl=auto&tl=%s&dt=t&q=%s",
					Http.urlEncode(targetLang),
					Http.urlEncode(chunk)
				)
				local okG, dG = pcall(function() return Http.getJson(gUrl) end)
				if okG and type(dG) == "table" and type(dG[1]) == "table" then
					local parts = {}
					for _, seg in ipairs(dG[1]) do
						if type(seg) == "table" and seg[1] then
							table.insert(parts, tostring(seg[1]))
						end
					end
					if #parts > 0 then translated = table.concat(parts) end
				end
			end

			-- 3. MyMemory fallback
			if not translated or translated == "" then
				local mUrl = string.format(
					"https://api.mymemory.translated.net/get?q=%s&langpair=en%%7C%s",
					Http.urlEncode(chunk:sub(1, 450)),
					Http.urlEncode(targetLang)
				)
				local okM, mData = pcall(function() return Http.getJson(mUrl) end)
				if okM and type(mData) == "table" and mData.responseData and mData.responseData.translatedText then
					translated = tostring(mData.responseData.translatedText)
				end
			end

			if not translated or translated == "" then
				-- 4. Worker edge fallback
				local okW, wRes = pcall(function()
					return Http.postJson(Config.WORKER_URL .. "/translate", { text = chunk, tl = targetLang })
				end)
				if okW and type(wRes) == "table" and wRes.ok and type(wRes.translated) == "string" then
					translated = wRes.translated
				end
			end

			if not translated or translated == "" then
				return nil
			end
			table.insert(out, translated)
		end
		return table.concat(out, "\n")
	end

	local rightRenderRev = 0
	local lastRenderKey = ""
	local dataRev = 0

	local function getRenderKey()
		return string.format("%s|%s|%d|%s|%d", tostring(cache.id), tostring(activeTab), #(Player.queue or {}), tostring(translateLang), dataRev)
	end

	local function renderRightBatched(listItems, buildFn)
		local myRev = rightRenderRev
		local total = #listItems
		local firstBatch = math.min(total, 5)
		for i = 1, firstBatch do
			buildFn(i, listItems[i])
		end
		if total <= firstBatch then return end
		task.spawn(function()
			local i = firstBatch + 1
			while i <= total do
				task.wait()
				if rightRenderRev ~= myRev or not rightBody.Parent then return end
				local stopAt = math.min(total, i + 2)
				for j = i, stopAt do
					buildFn(j, listItems[j])
				end
				i = stopAt + 1
			end
		end)
	end

	local function renderRight(force)
		local key = getRenderKey()
		if not force and lastRenderKey == key then
			return
		end
		lastRenderKey = key
		rightRenderRev += 1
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

			local topTools = Instance.new("ScrollingFrame")
			topTools.Size = UDim2.new(1, 0, 0, 38)
			topTools.BackgroundTransparency = 1
			topTools.BorderSizePixel = 0
			topTools.ScrollBarThickness = 0
			topTools.ScrollingDirection = Enum.ScrollingDirection.X
			topTools.CanvasSize = UDim2.new(0, 0, 0, 0)
			topTools.AutomaticCanvasSize = Enum.AutomaticSize.X
			topTools.ZIndex = 46
			topTools.Parent = rightBody
			Components.listLayout(topTools, Enum.FillDirection.Horizontal, 6, Enum.HorizontalAlignment.Left, Enum.VerticalAlignment.Center)
			Components.enableHorizontalWheel(topTools)

			local copyBtn = Components.pillChip(topTools, "Copy", false, function()
				local txt = lyr.lyrics or ""
				if type(setclipboard) == "function" then
					pcall(setclipboard, txt)
					Player.toast("Lyrics copied")
				else
					Player.toast("Clipboard unavailable")
				end
			end)
			copyBtn.Size = UDim2.fromOffset(0, 28)
			copyBtn.ZIndex = 47

			local function triggerTranslate(langCode)
				translateLang = (langCode and langCode ~= "") and string.lower(langCode) or nil
				if translateLang and not cache.translated[translateLang] then
					Player.toast("Translating to " .. string.upper(translateLang) .. "...")
					task.spawn(function()
						local srcLines = {}
						if lyr.synced and #lyr.synced > 0 then
							for _, sl in ipairs(lyr.synced) do
								table.insert(srcLines, sl.text)
							end
						else
							for line in (lyr.lyrics or ""):gmatch("[^\r\n]+") do
								table.insert(srcLines, line)
							end
						end
						local res = translateText(table.concat(srcLines, "\n"), translateLang)
						if res then
							local tLines = {}
							for line in (res .. "\n"):gmatch("([^\n]*)\n") do
								table.insert(tLines, line)
							end
							cache.translated[translateLang] = { full = res, lines = tLines }
							dataRev += 1
							if activeTab == "lyrics" then
								renderRight(true)
							end
						else
							Player.toast("Translation failed (network error)")
							translateLang = nil
							dataRev += 1
							if activeTab == "lyrics" then
								renderRight(true)
							end
						end
					end)
				else
					renderRight()
				end
			end

			local langBtn = Components.pillChip(
				topTools,
				translateLang and ("Language: " .. string.upper(translateLang)) or "Choose Language...",
				translateLang ~= nil,
				function()
					if callbacks and callbacks.onPickLanguage then
						callbacks.onPickLanguage(translateLang, triggerTranslate)
					end
				end
			)
			langBtn.Size = UDim2.fromOffset(0, 28)
			langBtn.ZIndex = 47

			local transObj = translateLang and cache.translated[translateLang] or nil
			if lyr.synced and #lyr.synced > 0 then
				for idx, line in ipairs(lyr.synced) do
					local lineHolder = Instance.new("Frame")
					lineHolder.LayoutOrder = idx + 1
					lineHolder.AutomaticSize = Enum.AutomaticSize.Y
					lineHolder.Size = UDim2.new(1, 0, 0, 26)
					lineHolder.BackgroundTransparency = 1
					lineHolder.ZIndex = 46
					lineHolder.Parent = rightBody
					Components.listLayout(lineHolder, Enum.FillDirection.Vertical, 2)

					local lbl = Instance.new("TextLabel")
					lbl.LayoutOrder = 1
					lbl.AutomaticSize = Enum.AutomaticSize.Y
					lbl.Size = UDim2.new(1, 0, 0, 22)
					lbl.BackgroundTransparency = 1
					Theme.applyFont(lbl, "Medium")
					lbl.TextSize = 16
					lbl.TextWrapped = true
					lbl.TextXAlignment = Enum.TextXAlignment.Left
					lbl.TextColor3 = Theme.Colors.TextSecondary
					lbl.TextTransparency = 0.25
					lbl.Text = line.text
					lbl.ZIndex = 46
					lbl.Parent = lineHolder

					local subLbl = nil
					if transObj and transObj.lines and transObj.lines[idx] and transObj.lines[idx] ~= "" then
						subLbl = Instance.new("TextLabel")
						subLbl.LayoutOrder = 2
						subLbl.AutomaticSize = Enum.AutomaticSize.Y
						subLbl.Size = UDim2.new(1, 0, 0, 16)
						subLbl.BackgroundTransparency = 1
						Theme.bind(subLbl, "Font", function()
							-- Keep Cyrillic/Unicode legible even if UI font lacks non-Latin glyphs
							local f = Theme.FontFamily
							if f == "Michroma" or f == "Gotham" or f == "GothamBold" or f == "GothamMedium" or f == "GothamBlack" or f == "Arcade" or f == "Bangers" or f == "Creepster" then
								return Enum.Font.BuilderSans
							end
							return Theme.resolveFontEnum(f, "Regular")
						end)
						subLbl.TextSize = 13
						subLbl.TextWrapped = true
						subLbl.TextXAlignment = Enum.TextXAlignment.Left
						subLbl.TextColor3 = currentAccent:Lerp(Color3.new(1, 1, 1), 0.55)
						subLbl.TextTransparency = 0.2
						subLbl.Text = transObj.lines[idx]
						subLbl.ZIndex = 46
						subLbl.Parent = lineHolder
					end
					table.insert(syncedLineLabels, { time = line.time, label = lbl, subLabel = subLbl })
				end
				return
			end

			-- Plain lyrics (with bilingual line-by-line translation underneath original!)
			local origLines = {}
			for line in (lyr.lyrics or ""):gmatch("[^\r\n]+") do
				table.insert(origLines, line)
			end
			for idx, orig in ipairs(origLines) do
				local lbl = Instance.new("TextLabel")
				lbl.LayoutOrder = idx * 2
				lbl.AutomaticSize = Enum.AutomaticSize.Y
				lbl.Size = UDim2.new(1, 0, 0, 20)
				lbl.BackgroundTransparency = 1
				Theme.applyFont(lbl, "Medium")
				lbl.TextSize = 15
				lbl.TextWrapped = true
				lbl.TextXAlignment = Enum.TextXAlignment.Left
				lbl.TextColor3 = Theme.Colors.TextPrimary
				lbl.Text = orig
				lbl.ZIndex = 46
				lbl.Parent = rightBody

				if transObj and transObj.lines and transObj.lines[idx] and transObj.lines[idx] ~= "" then
					local sub = Instance.new("TextLabel")
					sub.LayoutOrder = idx * 2 + 1
					sub.AutomaticSize = Enum.AutomaticSize.Y
					sub.Size = UDim2.new(1, 0, 0, 16)
					sub.BackgroundTransparency = 1
					Theme.bind(sub, "Font", function()
						local f = Theme.FontFamily
						if f == "Michroma" or f == "Gotham" or f == "GothamBold" or f == "GothamMedium" or f == "GothamBlack" or f == "Arcade" or f == "Bangers" or f == "Creepster" then
							return Enum.Font.BuilderSans
						end
						return Theme.resolveFontEnum(f, "Regular")
					end)
					sub.TextSize = 13
					sub.TextWrapped = true
					sub.TextXAlignment = Enum.TextXAlignment.Left
					sub.TextColor3 = currentAccent:Lerp(Color3.new(1, 1, 1), 0.55)
					sub.Text = transObj.lines[idx]
					sub.ZIndex = 46
					sub.Parent = rightBody
				end
			end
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

			renderRightBatched(listToRender, function(i, tr)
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
			end)
		else
			local list = cache.related or {}
			if #list == 0 then
				local empty = Components.label(rightBody, "Loading related music...", 14, "Regular", Theme.Colors.TextSecondary)
				empty.Size = UDim2.new(1, 0, 0, 30)
				empty.ZIndex = 46
				return
			end
			renderRightBatched(list, function(i, tr)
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
			end)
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
		-- Slight +0.30s lead compensates audio output & scroll tween latency so lyrics hit on-beat.
		local syncPos = pos + 0.30
		local activeIdx = 0
		for i = 1, #syncedLineLabels do
			if syncPos >= syncedLineLabels[i].time then
				activeIdx = i
			else
				break
			end
		end
		if activeIdx ~= lastActiveLineIdx then
			local prev = syncedLineLabels[lastActiveLineIdx]
			if prev then
				prev.label.TextColor3 = Theme.Colors.TextMuted
				prev.label.TextTransparency = 0.48
				if prev.subLabel then prev.subLabel.TextTransparency = 0.56 end
			end
			lastActiveLineIdx = activeIdx
			local cur = syncedLineLabels[activeIdx]
			if cur then
				cur.label.TextColor3 = Theme.Colors.TextPrimary
				cur.label.TextTransparency = 0
				if cur.subLabel then cur.subLabel.TextTransparency = 0.05 end
				if os.clock() > manualScrollUntil then
					local relY = cur.label.AbsolutePosition.Y - rightBody.AbsolutePosition.Y + rightBody.CanvasPosition.Y - 76
					Components.tween(rightBody, TweenInfo.new(0.12, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
						CanvasPosition = Vector2.new(0, math.max(0, relY)),
					})
				end
			end
		end
	end)

	Player.on("ambient", function(color3)
		currentAccent = color3
		refreshAmbientGradient()
	end)

	Player.on("queue", function()
		dataRev += 1
		if activeTab == "upnext" and panel.Visible then
			renderRight()
		end
	end)

	Player.on("state", function()
		local isViz = Player.mode == "visualize"
		npTitle.TextColor3 = (Player.isPlaying or Player.isLoading) and Theme.Colors.AccentRed or Theme.Colors.TextPrimary
		songModeBtn.BackgroundTransparency = isViz and 1 or 0
		songModeBtn.TextColor3 = isViz and Theme.Colors.TextSecondary or Theme.Colors.TextPrimary
		videoModeBtn.BackgroundTransparency = isViz and 0 or 1
		videoModeBtn.TextColor3 = isViz and Theme.Colors.TextPrimary or Theme.Colors.TextSecondary
		vizBox.Visible = isViz

		if Player.currentTrack then
			local liked = Player.isLiked(Player.currentTrack.id)
			Icons.apply(npLikeIcon, liked and "thumb_up_filled" or "thumb_up", liked and Theme.Colors.AccentRed or Theme.Colors.TextMuted)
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
		dataRev += 1
		if panel.Visible then
			renderRight()
		end

		task.spawn(function()
			local rel = Http.getJson(Config.WORKER_URL .. "/related?id=" .. Http.urlEncode(track.id))
			if cache.id == track.id and rel then
				cache.upNext = rel.upNext or {}
				cache.related = rel.related or {}
				dataRev += 1
				if panel.Visible then
					renderRight()
				end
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
				dataRev += 1
				if activeTab == "lyrics" and panel.Visible then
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
				task.delay(0.04, function()
					if isOpenState and panel.Visible then
						renderRight()
					end
				end)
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
			ambientCorner.CornerRadius = Theme.Radii.Window
			for _, item in ipairs(vizBars) do item.frame.BackgroundColor3 = Theme.Colors.AccentRed end
			panelCorner.CornerRadius = Theme.Radii.Window
			refreshAmbientGradient()
			npTitle.TextColor3 = (Player.isPlaying or Player.isLoading) and Theme.Colors.AccentRed or Theme.Colors.TextPrimary
			npArtist.TextColor3 = Theme.Colors.TextSecondary
			if Player.currentTrack then
				local liked = Player.isLiked(Player.currentTrack.id)
				Icons.apply(npLikeIcon, liked and "thumb_up_filled" or "thumb_up", liked and Theme.Colors.AccentRed or Theme.Colors.TextPrimary)
				local downloaded = Player.isDownloaded(Player.currentTrack.id)
				Icons.apply(npDlIcon, downloaded and "check" or "download", downloaded and Theme.Colors.AccentRed or Theme.Colors.TextPrimary)
			end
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
