local UserInputService = game:GetService("UserInputService")

local Theme = require("ui/theme")
local Icons = require("ui/icons")
local Components = require("ui/components")
local Player = require("core/player")
local AudioMonitor = require("core/audio_monitor")
local Scheduler = require("core/scheduler")

local AudioServiceView = {}

local function formatGain(vol)
	if vol <= 0.001 then
		return "MUTED"
	end
	local pct = math.floor(vol * 100 + 0.5)
	local db = 20 * math.log10(vol)
	return string.format("%d%% · %.1f dB", pct, db)
end

local function shortPath(s)
	local p = s.Parent
	local parts = {}
	for _ = 1, 3 do
		if not p or p == game then break end
		table.insert(parts, 1, p.Name)
		p = p.Parent
	end
	return #parts > 0 and table.concat(parts, " › ") or "SoundService"
end

function AudioServiceView.create(parent)
	local masterScale, muteCharSfx = AudioMonitor.getSettings()
	local filterMode = "game" -- "game" | "playing" | "all"
	local activeDrag = nil -- { kind = "master" | "row", entry = rowEntry?, track = GuiObject }
	local rowPool = {}
	local activeCount = 0
	local meterOff = nil

	local scroll = Instance.new("ScrollingFrame")
	scroll.Name = "AudioServiceView"
	scroll.Size = UDim2.fromScale(1, 1)
	scroll.BackgroundTransparency = 1
	scroll.BorderSizePixel = 0
	scroll.ScrollBarThickness = 4
	scroll.ScrollBarImageColor3 = Theme.Colors.TextMuted
	scroll.ScrollBarImageTransparency = 0.75
	scroll.CanvasSize = UDim2.new(0, 0, 0, 0)
	scroll.AutomaticCanvasSize = Enum.AutomaticSize.Y
	scroll.ClipsDescendants = true
	scroll.Visible = false
	scroll.Parent = parent
	Components.padding(scroll, 22, 28, Theme.Layout.BottomScrollPad, 28)
	Components.listLayout(scroll, Enum.FillDirection.Vertical, 12)

	-- MD3 Header Control Card (uses strictly Theme.Colors)
	local header = Instance.new("Frame")
	header.LayoutOrder = 0
	header.Size = UDim2.new(1, 0, 0, 172)
	header.BackgroundColor3 = Theme.Colors.BgElevated
	header.BackgroundTransparency = 0.1
	header.BorderSizePixel = 0
	header.Parent = scroll
	Components.corner(header, UDim.new(0, 14))
	Components.padding(header, 16, 18, 14, 18)

	local hIconWrap = Instance.new("Frame")
	hIconWrap.Size = UDim2.fromOffset(36, 36)
	hIconWrap.BackgroundColor3 = Theme.Colors.AccentRed
	hIconWrap.BackgroundTransparency = 0.85
	hIconWrap.BorderSizePixel = 0
	hIconWrap.Parent = header
	Components.corner(hIconWrap, UDim.new(0, 10))

	local hIcon = Instance.new("ImageLabel")
	hIcon.AnchorPoint = Vector2.new(0.5, 0.5)
	hIcon.Position = UDim2.fromScale(0.5, 0.5)
	hIcon.Size = UDim2.fromOffset(18, 18)
	hIcon.BackgroundTransparency = 1
	hIcon.Parent = hIconWrap
	Icons.apply(hIcon, "volume_high", Theme.Colors.AccentRed)

	local hTitle = Components.label(header, "AudioService", 19, "Bold", Theme.Colors.TextPrimary)
	hTitle.Position = UDim2.fromOffset(48, 0)
	hTitle.Size = UDim2.new(1, -340, 0, 22)

	local hSub = Components.label(header, "Scanning sounds...", 12, "Regular", Theme.Colors.TextSecondary)
	hSub.Position = UDim2.fromOffset(48, 20)
	hSub.Size = UDim2.new(1, -340, 0, 16)

	local actionsRow = Instance.new("Frame")
	actionsRow.AnchorPoint = Vector2.new(1, 0)
	actionsRow.Position = UDim2.new(1, 0, 0, 2)
	actionsRow.Size = UDim2.fromOffset(310, 32)
	actionsRow.BackgroundTransparency = 1
	actionsRow.Parent = header
	Components.listLayout(actionsRow, Enum.FillDirection.Horizontal, 6, Enum.HorizontalAlignment.Right, Enum.VerticalAlignment.Center)

	-- Master Game Volume Slider Box
	local masterBox = Instance.new("Frame")
	masterBox.Position = UDim2.fromOffset(0, 50)
	masterBox.Size = UDim2.new(1, 0, 0, 44)
	masterBox.BackgroundColor3 = Theme.Colors.BgCard
	masterBox.BackgroundTransparency = 0.2
	masterBox.BorderSizePixel = 0
	masterBox.Parent = header
	Components.corner(masterBox, UDim.new(0, 10))
	Components.padding(masterBox, 0, 14, 0, 14)

	local mLbl = Components.label(masterBox, "Other game sounds", 13, "Medium", Theme.Colors.TextPrimary)
	mLbl.Size = UDim2.fromOffset(148, 44)

	local mReadout = Components.label(masterBox, formatGain(masterScale), 11, "Bold", Theme.Colors.TextPrimary)
	mReadout.AnchorPoint = Vector2.new(1, 0.5)
	mReadout.Position = UDim2.fromScale(1, 0.5)
	mReadout.Size = UDim2.fromOffset(102, 20)
	mReadout.TextXAlignment = Enum.TextXAlignment.Right

	local mSlHit = Instance.new("TextButton")
	mSlHit.AnchorPoint = Vector2.new(0, 0.5)
	mSlHit.Position = UDim2.new(0, 154, 0.5, 0)
	mSlHit.Size = UDim2.new(1, -264, 0, 28)
	mSlHit.BackgroundTransparency = 1
	mSlHit.Text = ""
	mSlHit.Parent = masterBox

	local mTrack = Instance.new("Frame")
	mTrack.AnchorPoint = Vector2.new(0, 0.5)
	mTrack.Position = UDim2.fromScale(0, 0.5)
	mTrack.Size = UDim2.new(1, 0, 0, 6)
	mTrack.BackgroundColor3 = Theme.Colors.SurfaceActive
	mTrack.BorderSizePixel = 0
	mTrack.Parent = mSlHit
	Components.corner(mTrack, Theme.Radii.Pill)

	local mFill = Instance.new("Frame")
	mFill.Size = UDim2.fromScale(masterScale, 1)
	mFill.BackgroundColor3 = Theme.Colors.AccentRed
	mFill.BorderSizePixel = 0
	mFill.Parent = mTrack
	Components.corner(mFill, Theme.Radii.Pill)

	local mKnob = Instance.new("Frame")
	mKnob.AnchorPoint = Vector2.new(0.5, 0.5)
	mKnob.Position = UDim2.fromScale(1, 0.5)
	mKnob.Size = UDim2.fromOffset(14, 14)
	mKnob.BackgroundColor3 = Theme.Colors.TextPrimary
	mKnob.BorderSizePixel = 0
	mKnob.Parent = mFill
	Components.corner(mKnob, Theme.Radii.Pill)

	local refresh
	local muteAllBtn, muteAllLbl

	local function syncMasterVisual()
		masterScale = select(1, AudioMonitor.getSettings())
		mFill.Size = UDim2.fromScale(masterScale, 1)
		mFill.BackgroundColor3 = masterScale > 0.001 and Theme.Colors.AccentRed or Theme.Colors.TextMuted
		mReadout.Text = masterScale <= 0.001 and "ALL MUTED" or formatGain(masterScale)
		mReadout.TextColor3 = masterScale <= 0.001 and Theme.Colors.AccentRed or Theme.Colors.TextPrimary
		if muteAllLbl then
			muteAllLbl.Text = masterScale <= 0.001 and "Unmute All" or "Mute All"
		end
	end

	muteAllBtn, muteAllLbl = Components.pillChip(actionsRow, "Mute All", true, function()
		local target = AudioMonitor.getSettings() <= 0.001 and 1 or 0
		AudioMonitor.setMasterVolume(target, true)
		syncMasterVisual()
		Player.toast(target == 0 and "Muted all other game sounds" or "Unmuted game sounds")
		refresh()
	end)
	muteAllBtn.Size = UDim2.fromOffset(0, 30)
	muteAllBtn.LayoutOrder = 1
	syncMasterVisual()

	local restoreBtn = Components.pillChip(actionsRow, "Restore Defaults", false, function()
		AudioMonitor.restoreDefaults()
		syncMasterVisual()
		Player.toast("Restored all sounds to game defaults")
		refresh()
	end)
	restoreBtn.Size = UDim2.fromOffset(0, 30)
	restoreBtn.LayoutOrder = 2

	local refBtn = Components.iconButton(actionsRow, "refresh", 30, 16, function()
		refresh()
	end)
	refBtn.BackgroundColor3 = Theme.Colors.SurfaceActive
	refBtn.BackgroundTransparency = 0
	refBtn.LayoutOrder = 3
	Components.corner(refBtn, Theme.Radii.Pill)

	mSlHit.MouseButton1Down:Connect(function(x)
		activeDrag = { kind = "master", track = mTrack }
		local r = math.clamp((x - mTrack.AbsolutePosition.X) / math.max(1, mTrack.AbsoluteSize.X), 0, 1)
		AudioMonitor.setMasterVolume(r, false)
		syncMasterVisual()
	end)

	-- Filter pills + Walk/Humanoid SFX switch row
	local bottomRow = Instance.new("Frame")
	bottomRow.Position = UDim2.fromOffset(0, 106)
	bottomRow.Size = UDim2.new(1, 0, 0, 32)
	bottomRow.BackgroundTransparency = 1
	bottomRow.Parent = header

	local filterRow = Instance.new("Frame")
	filterRow.Size = UDim2.new(0.56, 0, 1, 0)
	filterRow.BackgroundTransparency = 1
	filterRow.Parent = bottomRow
	Components.listLayout(filterRow, Enum.FillDirection.Horizontal, 6, Enum.HorizontalAlignment.Left, Enum.VerticalAlignment.Center)

	local sfxWrap = Instance.new("Frame")
	sfxWrap.AnchorPoint = Vector2.new(1, 0.5)
	sfxWrap.Position = UDim2.fromScale(1, 0.5)
	sfxWrap.Size = UDim2.fromOffset(220, 30)
	sfxWrap.BackgroundTransparency = 1
	sfxWrap.Parent = bottomRow

	local sfxLbl = Components.label(sfxWrap, "Mute Walk / Player SFX", 12, "Medium", Theme.Colors.TextSecondary)
	sfxLbl.Size = UDim2.new(1, -48, 1, 0)
	sfxLbl.TextXAlignment = Enum.TextXAlignment.Right

	local sfxTrack = Instance.new("TextButton")
	sfxTrack.AnchorPoint = Vector2.new(1, 0.5)
	sfxTrack.Position = UDim2.fromScale(1, 0.5)
	sfxTrack.Size = UDim2.fromOffset(40, 22)
	sfxTrack.BackgroundColor3 = muteCharSfx and Theme.Colors.AccentRed or Theme.Colors.SurfaceActive
	sfxTrack.Text = ""
	sfxTrack.AutoButtonColor = false
	sfxTrack.Parent = sfxWrap
	Components.corner(sfxTrack, Theme.Radii.Pill)

	local sfxDot = Instance.new("Frame")
	sfxDot.AnchorPoint = Vector2.new(0, 0.5)
	sfxDot.Position = muteCharSfx and UDim2.new(1, -19, 0.5, 0) or UDim2.new(0, 3, 0.5, 0)
	sfxDot.Size = UDim2.fromOffset(16, 16)
	sfxDot.BackgroundColor3 = Theme.Colors.TextPrimary
	sfxDot.BorderSizePixel = 0
	sfxDot.Parent = sfxTrack
	Components.corner(sfxDot, Theme.Radii.Pill)

	sfxTrack.MouseButton1Click:Connect(function()
		muteCharSfx = not muteCharSfx
		AudioMonitor.setMuteCharacterSfx(muteCharSfx, true)
		Components.tween(sfxTrack, Theme.Tweens.Fast, {
			BackgroundColor3 = muteCharSfx and Theme.Colors.AccentRed or Theme.Colors.SurfaceActive,
		})
		Components.tween(sfxDot, Theme.Tweens.Fast, {
			Position = muteCharSfx and UDim2.new(1, -19, 0.5, 0) or UDim2.new(0, 3, 0.5, 0),
		})
		refresh()
	end)

	local list = Instance.new("Frame")
	list.LayoutOrder = 1
	list.Size = UDim2.new(1, 0, 0, 0)
	list.AutomaticSize = Enum.AutomaticSize.Y
	list.BackgroundTransparency = 1
	list.Parent = scroll
	Components.listLayout(list, Enum.FillDirection.Vertical, 6)

	local emptyCard = Instance.new("Frame")
	emptyCard.Size = UDim2.new(1, 0, 0, 68)
	emptyCard.BackgroundColor3 = Theme.Colors.BgElevated
	emptyCard.BackgroundTransparency = 0.2
	emptyCard.BorderSizePixel = 0
	emptyCard.Visible = false
	emptyCard.Parent = list
	Components.corner(emptyCard, UDim.new(0, 12))
	local emptyLbl = Components.label(emptyCard, "No active game sounds right now.", 13, "Regular", Theme.Colors.TextSecondary)
	emptyLbl.Size = UDim2.fromScale(1, 1)
	emptyLbl.TextXAlignment = Enum.TextXAlignment.Center

	local filterChips = {}
	local function setFilter(mode)
		filterMode = mode
		for k, b in pairs(filterChips) do
			Components.setChipSelected(b, k == mode)
		end
		refresh()
	end
	for idx, def in ipairs({
		{ id = "game", label = "Game audio" },
		{ id = "playing", label = "Playing now" },
		{ id = "all", label = "All incl. SFX" },
	}) do
		local c = Components.pillChip(filterRow, def.label, def.id == filterMode, function()
			setFilter(def.id)
		end)
		c.Size = UDim2.fromOffset(0, 28)
		c.LayoutOrder = idx
		filterChips[def.id] = c
	end

	-- Create pooled row card ONCE (zero Destroy/Create lag on refresh)
	local function getOrCreateRow(index)
		if rowPool[index] then
			return rowPool[index]
		end

		local card = Instance.new("Frame")
		card.LayoutOrder = index
		card.Size = UDim2.new(1, 0, 0, 56)
		card.BackgroundColor3 = Theme.Colors.BgElevated
		card.BackgroundTransparency = 0.16
		card.BorderSizePixel = 0
		card.Visible = false
		card.Parent = list
		Components.corner(card, UDim.new(0, 12))
		Components.padding(card, 8, 14, 8, 14)

		local dot = Instance.new("Frame")
		dot.AnchorPoint = Vector2.new(0, 0.5)
		dot.Position = UDim2.fromScale(0, 0.5)
		dot.Size = UDim2.fromOffset(8, 8)
		dot.BackgroundColor3 = Theme.Colors.AccentRed
		dot.BorderSizePixel = 0
		dot.Parent = card
		Components.corner(dot, Theme.Radii.Pill)

		local nameLbl = Components.label(card, "", 13, "Bold", Theme.Colors.TextPrimary)
		nameLbl.Position = UDim2.fromOffset(18, 2)
		nameLbl.Size = UDim2.new(0.46, -24, 0, 18)

		local subLbl = Components.label(card, "", 11, "Regular", Theme.Colors.TextMuted)
		subLbl.Position = UDim2.fromOffset(18, 20)
		subLbl.Size = UDim2.new(0.46, -24, 0, 16)

		local slHit = Instance.new("TextButton")
		slHit.AnchorPoint = Vector2.new(1, 0.5)
		slHit.Position = UDim2.new(1, -138, 0.5, 0)
		slHit.Size = UDim2.new(0.28, 0, 0, 26)
		slHit.BackgroundTransparency = 1
		slHit.Text = ""
		slHit.Parent = card

		local slTrack = Instance.new("Frame")
		slTrack.AnchorPoint = Vector2.new(0, 0.5)
		slTrack.Position = UDim2.fromScale(0, 0.5)
		slTrack.Size = UDim2.new(1, 0, 0, 5)
		slTrack.BackgroundColor3 = Theme.Colors.SurfaceActive
		slTrack.BorderSizePixel = 0
		slTrack.Parent = slHit
		Components.corner(slTrack, Theme.Radii.Pill)

		local slFill = Instance.new("Frame")
		slFill.Size = UDim2.fromScale(1, 1)
		slFill.BackgroundColor3 = Theme.Colors.AccentRed
		slFill.BorderSizePixel = 0
		slFill.Parent = slTrack
		Components.corner(slFill, Theme.Radii.Pill)

		local slKnob = Instance.new("Frame")
		slKnob.AnchorPoint = Vector2.new(0.5, 0.5)
		slKnob.Position = UDim2.fromScale(1, 0.5)
		slKnob.Size = UDim2.fromOffset(12, 12)
		slKnob.BackgroundColor3 = Theme.Colors.TextPrimary
		slKnob.BorderSizePixel = 0
		slKnob.Parent = slFill
		Components.corner(slKnob, Theme.Radii.Pill)

		local dbBadge = Instance.new("Frame")
		dbBadge.AnchorPoint = Vector2.new(1, 0.5)
		dbBadge.Position = UDim2.new(1, -40, 0.5, 0)
		dbBadge.Size = UDim2.fromOffset(92, 24)
		dbBadge.BackgroundColor3 = Theme.Colors.BgCard
		dbBadge.BorderSizePixel = 0
		dbBadge.Parent = card
		Components.corner(dbBadge, UDim.new(0, 8))

		local dbLbl = Components.label(dbBadge, "0 dB", 11, "Bold", Theme.Colors.TextPrimary)
		dbLbl.Size = UDim2.fromScale(1, 1)
		dbLbl.TextXAlignment = Enum.TextXAlignment.Center

		local entry = {
			card = card,
			dot = dot,
			nameLbl = nameLbl,
			subLbl = subLbl,
			slTrack = slTrack,
			slFill = slFill,
			dbLbl = dbLbl,
			sound = nil,
			maxVol = 1,
		}

		local muteBtn, muteIcon
		muteBtn, muteIcon = Components.iconButton(card, "volume_high", 32, 16, function()
			local s = entry.sound
			if not s or not s.Parent then return end
			AudioMonitor.toggleSoundMute(s)
			entry.sync()
		end)
		muteBtn.AnchorPoint = Vector2.new(1, 0.5)
		muteBtn.Position = UDim2.new(1, 0, 0.5, 0)
		muteBtn.BackgroundColor3 = Theme.Colors.SurfaceActive
		muteBtn.BackgroundTransparency = 0
		Components.corner(muteBtn, Theme.Radii.Pill)
		entry.muteBtn = muteBtn
		entry.muteIcon = muteIcon

		function entry.sync()
			local s = entry.sound
			if not s or not s.Parent then return end
			local playing = s.IsPlaying or s.Playing
			local muted = s.Volume <= 0.001
			entry.dot.BackgroundColor3 = muted and Theme.Colors.AccentRed or (playing and Color3.fromRGB(74, 222, 128) or Theme.Colors.TextMuted)
			entry.subLbl.Text = (playing and "LIVE · " or "") .. shortPath(s)
			entry.slFill.Size = UDim2.fromScale(math.clamp(s.Volume / entry.maxVol, 0, 1), 1)
			entry.slFill.BackgroundColor3 = muted and Theme.Colors.TextMuted or Theme.Colors.AccentRed
			entry.dbLbl.Text = formatGain(s.Volume)
			entry.dbLbl.TextColor3 = muted and Theme.Colors.TextMuted or Theme.Colors.TextPrimary
			if entry.lastMuted ~= muted then
				entry.lastMuted = muted
				Icons.apply(entry.muteIcon, muted and "volume_mute" or "volume_high", muted and Theme.Colors.AccentRed or Theme.Colors.TextPrimary)
			end
		end

		slHit.MouseButton1Down:Connect(function(x)
			if not entry.sound or not entry.sound.Parent then return end
			activeDrag = { kind = "row", entry = entry, track = slTrack }
			local r = math.clamp((x - slTrack.AbsolutePosition.X) / math.max(1, slTrack.AbsoluteSize.X), 0, 1)
			AudioMonitor.setSoundVolume(entry.sound, r * entry.maxVol)
			entry.sync()
		end)

		rowPool[index] = entry
		return entry
	end

	-- Single shared global drag listener (zero connection leaks).
	UserInputService.InputChanged:Connect(function(inp)
		if not activeDrag or inp.UserInputType ~= Enum.UserInputType.MouseMovement then
			return
		end
		local tr = activeDrag.track
		local r = math.clamp((inp.Position.X - tr.AbsolutePosition.X) / math.max(1, tr.AbsoluteSize.X), 0, 1)
		if activeDrag.kind == "master" then
			AudioMonitor.setMasterVolume(r, false)
			syncMasterVisual()
			for i = 1, activeCount do
				rowPool[i].sync()
			end
		elseif activeDrag.kind == "row" and activeDrag.entry then
			local e = activeDrag.entry
			if e.sound and e.sound.Parent then
				AudioMonitor.setSoundVolume(e.sound, r * e.maxVol)
				e.sync()
			end
		end
	end)
	UserInputService.InputEnded:Connect(function(inp)
		if activeDrag and inp.UserInputType == Enum.UserInputType.MouseButton1 then
			if activeDrag.kind == "master" then
				AudioMonitor.setMasterVolume(AudioMonitor.getSettings(), true)
			end
			activeDrag = nil
		end
	end)

	local function startMeter()
		if meterOff then return end
		meterOff = Scheduler.add("audio-service-meter", function()
			if not scroll.Visible or not scroll.Parent then
				meterOff = nil
				return false
			end
			for i = 1, activeCount do
				local e = rowPool[i]
				if e and e.sound and e.sound.Parent and (not activeDrag or activeDrag.entry ~= e) then
					e.sync()
				end
			end
			return true
		end, 0.35)
	end

	refresh = function()
		syncMasterVisual()
		local snap = AudioMonitor.getSnapshot(filterMode)
		hSub.Text = string.format("%d playing · %d hidden SFX · %d total tracked", snap.liveCount, snap.hiddenSfx, snap.totalCount)

		local items = snap.items
		local count = math.min(#items, 24)
		activeCount = count
		emptyCard.Visible = count == 0

		for i = 1, count do
			local s = items[i]
			local e = getOrCreateRow(i)
			e.sound = s
			e.maxVol = math.max(1, math.ceil(math.max(AudioMonitor.getOriginalVolume(s), s.Volume)))
			e.nameLbl.Text = s.Name ~= "" and s.Name or "Sound"
			e.sync()
			e.card.Visible = true
		end
		for i = count + 1, #rowPool do
			rowPool[i].sound = nil
			rowPool[i].card.Visible = false
		end

		startMeter()
	end

	AudioMonitor.onChange(function()
		if scroll.Visible then
			refresh()
		end
	end)

	return {
		frame = scroll,
		refresh = refresh,
	}
end

return AudioServiceView
