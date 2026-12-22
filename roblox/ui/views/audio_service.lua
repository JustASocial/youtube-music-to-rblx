local UserInputService = game:GetService("UserInputService")
local SoundService = game:GetService("SoundService")
local Players = game:GetService("Players")

local Theme = require("ui/theme")
local Icons = require("ui/icons")
local Components = require("ui/components")
local Player = require("core/player")
local Storage = require("core/storage")
local Scheduler = require("core/scheduler")

local AudioServiceView = {}

local DEFAULT_SFX_NAMES = {
	Climbing = true, Running = true, Jumping = true, Landing = true,
	FreeFalling = true, Swimming = true, GettingUp = true, Died = true,
	Splash = true, Footstep = true, Walk = true,
}

local function toDb(vol)
	if vol <= 0.0005 then
		return "-∞ dB"
	end
	return string.format("%.1f dB", 20 * math.log10(vol))
end

local function isOurSound(s)
	if not s then return true end
	if Player.sound and s == Player.sound then return true end
	return s.Name == "YTM_Audio" or s.Name == "YTM_Sound"
end

local function isPrimitiveSfx(s)
	if DEFAULT_SFX_NAMES[s.Name] then
		return true
	end
	local p = s.Parent
	if p and p.Name == "HumanoidRootPart" and p.Parent and p.Parent:FindFirstChildOfClass("Humanoid") then
		return true
	end
	return false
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
	local settings = Player.data.settings or {}
	Player.data.settings = settings
	if settings.gameMasterVol == nil then settings.gameMasterVol = 1 end
	if settings.muteCharacterSfx == nil then settings.muteCharacterSfx = true end

	local masterScale = math.clamp(tonumber(settings.gameMasterVol) or 1, 0, 1)
	local muteCharSfx = settings.muteCharacterSfx ~= false

	-- True baseline snapshot + fast live sound registry (no full GetDescendants spam).
	local originalVolumes = setmetatable({}, { __mode = "k" })
	local userOverrides = setmetatable({}, { __mode = "k" })
	local muteBackups = setmetatable({}, { __mode = "k" })
	local trackedSounds = setmetatable({}, { __mode = "k" })
	local scannedOnce = false
	local hooksBound = false
	local rowEntries = {}
	local meterOff = nil
	local refreshScheduled = false
	local filterMode = "game" -- "game" | "playing" | "all"

	local function effectiveVolumeFor(s)
		if muteCharSfx and isPrimitiveSfx(s) then
			return 0
		end
		local base = userOverrides[s]
		if base == nil then
			base = originalVolumes[s]
		end
		if base == nil then
			base = s.Volume
		end
		return base * masterScale
	end

	local function applyRuleToSound(s)
		if not s or not s.Parent or isOurSound(s) then return end
		if originalVolumes[s] == nil then
			originalVolumes[s] = s.Volume
		end
		local target = effectiveVolumeFor(s)
		if math.abs(s.Volume - target) > 0.001 then
			s.Volume = target
		end
	end

	local function applyAllRules()
		for s in pairs(trackedSounds) do
			if s and s.Parent then
				applyRuleToSound(s)
			end
		end
	end

	local refresh

	local function scheduleRefresh()
		if not scroll or not scroll.Visible or refreshScheduled then return end
		refreshScheduled = true
		task.delay(0.25, function()
			refreshScheduled = false
			if scroll and scroll.Visible and scroll.Parent then
				refresh()
			end
		end)
	end

	local function registerSound(d)
		if not d or not d:IsA("Sound") or isOurSound(d) then return end
		if not trackedSounds[d] then
			trackedSounds[d] = true
			if originalVolumes[d] == nil then
				originalVolumes[d] = d.Volume
			end
			applyRuleToSound(d)
			if not isPrimitiveSfx(d) or filterMode == "all" then
				scheduleRefresh()
			end
		end
	end

	local function bindHooks()
		if hooksBound then return end
		hooksBound = true
		for _, root in ipairs({ SoundService, workspace, Players.LocalPlayer }) do
			if root then
				root.DescendantAdded:Connect(registerSound)
				root.DescendantRemoving:Connect(function(d)
					if trackedSounds[d] then
						trackedSounds[d] = nil
						if scroll and scroll.Visible then scheduleRefresh() end
					end
				end)
			end
		end
	end

	local function ensureInitialScan()
		bindHooks()
		if scannedOnce then return end
		scannedOnce = true
		for _, root in ipairs({ SoundService, workspace, Players.LocalPlayer }) do
			if root then
				for _, d in ipairs(root:GetDescendants()) do
					if d:IsA("Sound") and not isOurSound(d) then
						trackedSounds[d] = true
						if originalVolumes[d] == nil then
							originalVolumes[d] = d.Volume
						end
						applyRuleToSound(d)
					end
				end
			end
		end
	end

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
	Components.listLayout(scroll, Enum.FillDirection.Vertical, 14)

	-- Theme-matched MD3 Header Card
	local header = Instance.new("Frame")
	header.LayoutOrder = 0
	header.Size = UDim2.new(1, 0, 0, 174)
	header.BackgroundColor3 = Theme.Colors.BgElevated
	header.BackgroundTransparency = 0.12
	header.BorderSizePixel = 0
	header.Parent = scroll
	Components.corner(header, UDim.new(0, 14))
	Components.padding(header, 16, 20, 14, 20)

	local hIconWrap = Instance.new("Frame")
	hIconWrap.Size = UDim2.fromOffset(38, 38)
	hIconWrap.BackgroundColor3 = Theme.Colors.AccentRed
	hIconWrap.BackgroundTransparency = 0.85
	hIconWrap.BorderSizePixel = 0
	hIconWrap.Parent = header
	Components.corner(hIconWrap, UDim.new(0, 10))

	local hIcon = Instance.new("ImageLabel")
	hIcon.AnchorPoint = Vector2.new(0.5, 0.5)
	hIcon.Position = UDim2.fromScale(0.5, 0.5)
	hIcon.Size = UDim2.fromOffset(20, 20)
	hIcon.BackgroundTransparency = 1
	hIcon.Parent = hIconWrap
	Icons.apply(hIcon, "volume_high", Theme.Colors.AccentRed)

	local hTitle = Components.label(header, "AudioService", 20, "Bold", Theme.Colors.TextPrimary)
	hTitle.Position = UDim2.fromOffset(50, 0)
	hTitle.Size = UDim2.new(1, -240, 0, 22)

	local hSub = Components.label(header, "Live game audio control • Auto-applies to new sounds", 12, "Regular", Theme.Colors.TextSecondary)
	hSub.Position = UDim2.fromOffset(50, 21)
	hSub.Size = UDim2.new(1, -240, 0, 16)

	-- Top-right actions
	local actionsRow = Instance.new("Frame")
	actionsRow.AnchorPoint = Vector2.new(1, 0)
	actionsRow.Position = UDim2.new(1, 0, 0, 3)
	actionsRow.Size = UDim2.fromOffset(190, 32)
	actionsRow.BackgroundTransparency = 1
	actionsRow.Parent = header
	Components.listLayout(actionsRow, Enum.FillDirection.Horizontal, 8, Enum.HorizontalAlignment.Right, Enum.VerticalAlignment.Center)

	local restoreBtn = Components.pillChip(actionsRow, "Restore defaults", false, function()
		masterScale = 1
		settings.gameMasterVol = 1
		for s in pairs(userOverrides) do userOverrides[s] = nil end
		for s in pairs(muteBackups) do muteBackups[s] = nil end
		Storage.saveData(Player.data)
		applyAllRules()
		Player.toast("Restored all sounds to game defaults")
		refresh()
	end)
	restoreBtn.Size = UDim2.fromOffset(0, 30)
	restoreBtn.LayoutOrder = 1

	local refBtn = Components.iconButton(actionsRow, "refresh", 30, 16, function()
		scannedOnce = false
		ensureInitialScan()
		refresh()
	end)
	refBtn.BackgroundColor3 = Theme.Colors.SurfaceActive
	refBtn.BackgroundTransparency = 0
	refBtn.LayoutOrder = 2
	Components.corner(refBtn, Theme.Radii.Pill)

	-- Master Game Volume Slider Row ("Mute all except us" slider)
	local masterRow = Instance.new("Frame")
	masterRow.Position = UDim2.fromOffset(0, 52)
	masterRow.Size = UDim2.new(1, 0, 0, 42)
	masterRow.BackgroundColor3 = Theme.Colors.BgCard
	masterRow.BackgroundTransparency = 0.25
	masterRow.BorderSizePixel = 0
	masterRow.Parent = header
	Components.corner(masterRow, UDim.new(0, 10))
	Components.padding(masterRow, 0, 14, 0, 14)

	local mLbl = Components.label(masterRow, "Game volume (except us)", 13, "Medium", Theme.Colors.TextPrimary)
	mLbl.Size = UDim2.fromOffset(185, 42)

	local mDb = Components.label(masterRow, toDb(masterScale), 11, "Bold", masterScale > 0.001 and Theme.Colors.TextPrimary or Theme.Colors.AccentRed)
	mDb.AnchorPoint = Vector2.new(1, 0.5)
	mDb.Position = UDim2.fromScale(1, 0.5)
	mDb.Size = UDim2.fromOffset(62, 20)
	mDb.TextXAlignment = Enum.TextXAlignment.Right

	local mSlHit = Instance.new("TextButton")
	mSlHit.AnchorPoint = Vector2.new(0, 0.5)
	mSlHit.Position = UDim2.new(0, 195, 0.5, 0)
	mSlHit.Size = UDim2.new(1, -268, 0, 26)
	mSlHit.BackgroundTransparency = 1
	mSlHit.Text = ""
	mSlHit.Parent = masterRow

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

	local function syncMasterVisual()
		mFill.Size = UDim2.fromScale(masterScale, 1)
		mFill.BackgroundColor3 = masterScale > 0.001 and Theme.Colors.AccentRed or Theme.Colors.TextMuted
		mDb.Text = masterScale <= 0.001 and "MUTED" or toDb(masterScale)
		mDb.TextColor3 = masterScale <= 0.001 and Theme.Colors.AccentRed or Theme.Colors.TextPrimary
	end
	syncMasterVisual()

	local draggingMaster = false
	local function setMasterFromX(x)
		local r = math.clamp((x - mTrack.AbsolutePosition.X) / math.max(1, mTrack.AbsoluteSize.X), 0, 1)
		masterScale = r
		settings.gameMasterVol = r
		syncMasterVisual()
		applyAllRules()
	end
	mSlHit.MouseButton1Down:Connect(function(x)
		draggingMaster = true
		setMasterFromX(x)
	end)
	UserInputService.InputChanged:Connect(function(inp)
		if draggingMaster and inp.UserInputType == Enum.UserInputType.MouseMovement then
			setMasterFromX(inp.Position.X)
		end
	end)
	UserInputService.InputEnded:Connect(function(inp)
		if draggingMaster and inp.UserInputType == Enum.UserInputType.MouseButton1 then
			draggingMaster = false
			Storage.saveData(Player.data)
		end
	end)

	-- Bottom row inside header: Filter chips + Walk/Humanoid SFX toggle
	local bottomRow = Instance.new("Frame")
	bottomRow.Position = UDim2.fromOffset(0, 108)
	bottomRow.Size = UDim2.new(1, 0, 0, 32)
	bottomRow.BackgroundTransparency = 1
	bottomRow.Parent = header

	local filterRow = Instance.new("Frame")
	filterRow.Size = UDim2.new(0.58, 0, 1, 0)
	filterRow.BackgroundTransparency = 1
	filterRow.Parent = bottomRow
	Components.listLayout(filterRow, Enum.FillDirection.Horizontal, 8, Enum.HorizontalAlignment.Left, Enum.VerticalAlignment.Center)

	local sfxWrap = Instance.new("Frame")
	sfxWrap.AnchorPoint = Vector2.new(1, 0.5)
	sfxWrap.Position = UDim2.fromScale(1, 0.5)
	sfxWrap.Size = UDim2.fromOffset(220, 30)
	sfxWrap.BackgroundTransparency = 1
	sfxWrap.Parent = bottomRow

	local sfxLbl = Components.label(sfxWrap, "Mute Walk / Humanoid SFX", 12, "Medium", Theme.Colors.TextSecondary)
	sfxLbl.Size = UDim2.new(1, -50, 1, 0)
	sfxLbl.TextXAlignment = Enum.TextXAlignment.Right

	local sfxTrack = Instance.new("TextButton")
	sfxTrack.AnchorPoint = Vector2.new(1, 0.5)
	sfxTrack.Position = UDim2.fromScale(1, 0.5)
	sfxTrack.Size = UDim2.fromOffset(42, 22)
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
		settings.muteCharacterSfx = muteCharSfx
		Storage.saveData(Player.data)
		Components.tween(sfxTrack, Theme.Tweens.Fast, {
			BackgroundColor3 = muteCharSfx and Theme.Colors.AccentRed or Theme.Colors.SurfaceActive,
		})
		Components.tween(sfxDot, Theme.Tweens.Fast, {
			Position = muteCharSfx and UDim2.new(1, -19, 0.5, 0) or UDim2.new(0, 3, 0.5, 0),
		})
		applyAllRules()
		refresh()
	end)

	local list = Instance.new("Frame")
	list.LayoutOrder = 1
	list.Size = UDim2.new(1, 0, 0, 0)
	list.AutomaticSize = Enum.AutomaticSize.Y
	list.BackgroundTransparency = 1
	list.Parent = scroll
	Components.listLayout(list, Enum.FillDirection.Vertical, 8)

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

	local function startMeter()
		if meterOff then return end
		meterOff = Scheduler.add("audio-service-meter", function()
			if not scroll.Visible or not scroll.Parent then
				meterOff = nil
				return false
			end
			for _, e in ipairs(rowEntries) do
				local s = e.sound
				if s and s.Parent then
					local playing = s.IsPlaying or s.Playing
					local loud = playing and s.PlaybackLoudness or 0
					local norm = math.clamp(loud / 360, 0, 1)
					e.meterFill.Size = UDim2.fromScale(norm, 1)
					e.statusPill.Text = s.Volume <= 0.0005 and "MUTED" or (playing and "LIVE" or "IDLE")
					e.statusPill.TextColor3 = s.Volume <= 0.0005 and Theme.Colors.AccentRed or (playing and Theme.Colors.TextPrimary or Theme.Colors.TextMuted)
					e.dbLbl.Text = toDb(s.Volume)
				end
			end
			return true
		end, 0.2)
	end

	refresh = function()
		ensureInitialScan()
		syncMasterVisual()
		for _, c in ipairs(list:GetChildren()) do
			if c:IsA("GuiObject") then c:Destroy() end
		end
		rowEntries = {}

		local shown = {}
		local hiddenSfx, liveCount = 0, 0
		for s in pairs(trackedSounds) do
			if s and s.Parent and not isOurSound(s) then
				local playing = s.IsPlaying or s.Playing
				local sfx = isPrimitiveSfx(s)
				if sfx then hiddenSfx += 1 end
				if playing and not sfx then liveCount += 1 end

				local include = false
				if filterMode == "game" then
					include = not sfx and (playing or s.TimeLength > 0 or userOverrides[s] ~= nil)
				elseif filterMode == "playing" then
					include = not sfx and playing
				else
					include = playing or s.TimeLength > 0 or userOverrides[s] ~= nil
				end
				if include then
					table.insert(shown, s)
				end
			end
		end

		table.sort(shown, function(a, b)
			local ap = (a.IsPlaying or a.Playing) and 1 or 0
			local bp = (b.IsPlaying or b.Playing) and 1 or 0
			if ap ~= bp then return ap > bp end
			return a.Name < b.Name
		end)

		hSub.Text = string.format("%d live  •  %d shown  •  %d SFX filtered", liveCount, #shown, hiddenSfx)

		if #shown == 0 then
			local emptyCard = Instance.new("Frame")
			emptyCard.Size = UDim2.new(1, 0, 0, 76)
			emptyCard.BackgroundColor3 = Theme.Colors.BgElevated
			emptyCard.BackgroundTransparency = 0.2
			emptyCard.BorderSizePixel = 0
			emptyCard.Parent = list
			Components.corner(emptyCard, UDim.new(0, 12))
			local empty = Components.label(
				emptyCard,
				filterMode == "playing" and "No game sounds playing right now." or "No matching sounds yet — new sounds appear automatically.",
				13, "Regular", Theme.Colors.TextSecondary
			)
			empty.Size = UDim2.fromScale(1, 1)
			empty.TextXAlignment = Enum.TextXAlignment.Center
			return
		end

		local maxRender = math.min(#shown, 32)
		for i = 1, maxRender do
			local s = shown[i]
			local playing = s.IsPlaying or s.Playing
			local isMuted = s.Volume <= 0.0005

			local card = Instance.new("Frame")
			card.LayoutOrder = i
			card.Size = UDim2.new(1, 0, 0, 62)
			card.BackgroundColor3 = Theme.Colors.BgElevated
			card.BackgroundTransparency = playing and 0.14 or 0.34
			card.BorderSizePixel = 0
			card.Parent = list
			Components.corner(card, UDim.new(0, 12))
			Components.padding(card, 9, 14, 9, 14)

			local tile = Instance.new("Frame")
			tile.AnchorPoint = Vector2.new(0, 0.5)
			tile.Position = UDim2.fromScale(0, 0.5)
			tile.Size = UDim2.fromOffset(36, 36)
			tile.BackgroundColor3 = isMuted and Theme.Colors.AccentRed or Theme.Colors.SurfaceActive
			tile.BackgroundTransparency = isMuted and 0.82 or 0.2
			tile.BorderSizePixel = 0
			tile.Parent = card
			Components.corner(tile, UDim.new(0, 10))

			local tIcon = Instance.new("ImageLabel")
			tIcon.AnchorPoint = Vector2.new(0.5, 0.5)
			tIcon.Position = UDim2.fromScale(0.5, 0.5)
			tIcon.Size = UDim2.fromOffset(18, 18)
			tIcon.BackgroundTransparency = 1
			tIcon.Parent = tile
			Icons.apply(tIcon, isMuted and "volume_mute" or "music_note", isMuted and Theme.Colors.AccentRed or Theme.Colors.TextPrimary)

			local nameLbl = Components.label(card, s.Name ~= "" and s.Name or "Sound", 13, "Bold", Theme.Colors.TextPrimary)
			nameLbl.Position = UDim2.fromOffset(48, 0)
			nameLbl.Size = UDim2.new(0.46, -56, 0, 18)

			local statusPill = Components.label(card, isMuted and "MUTED" or (playing and "LIVE" or "IDLE"), 10, "Bold", isMuted and Theme.Colors.AccentRed or (playing and Theme.Colors.TextPrimary or Theme.Colors.TextMuted))
			statusPill.Position = UDim2.fromOffset(48, 18)
			statusPill.Size = UDim2.fromOffset(40, 14)

			local pathLbl = Components.label(card, shortPath(s), 11, "Regular", Theme.Colors.TextMuted)
			pathLbl.Position = UDim2.fromOffset(90, 17)
			pathLbl.Size = UDim2.new(0.46, -98, 0, 16)

			local meterWrap = Instance.new("Frame")
			meterWrap.Position = UDim2.fromOffset(48, 36)
			meterWrap.Size = UDim2.new(0.44, -56, 0, 4)
			meterWrap.BackgroundColor3 = Theme.Colors.SurfaceActive
			meterWrap.BorderSizePixel = 0
			meterWrap.Parent = card
			Components.corner(meterWrap, Theme.Radii.Pill)

			local meterFill = Instance.new("Frame")
			meterFill.Size = UDim2.fromScale(0, 1)
			meterFill.BackgroundColor3 = Theme.Colors.AccentRed
			meterFill.BorderSizePixel = 0
			meterFill.Parent = meterWrap
			Components.corner(meterFill, Theme.Radii.Pill)

			local maxVol = math.max(1, math.ceil(math.max(originalVolumes[s] or 1, s.Volume)))
			local slHit = Instance.new("TextButton")
			slHit.AnchorPoint = Vector2.new(1, 0.5)
			slHit.Position = UDim2.new(1, -114, 0.5, 0)
			slHit.Size = UDim2.new(0.32, 0, 0, 24)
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
			slFill.Size = UDim2.fromScale(math.clamp(s.Volume / maxVol, 0, 1), 1)
			slFill.BackgroundColor3 = isMuted and Theme.Colors.TextMuted or Theme.Colors.AccentRed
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
			dbBadge.Position = UDim2.new(1, -42, 0.5, 0)
			dbBadge.Size = UDim2.fromOffset(62, 24)
			dbBadge.BackgroundColor3 = Theme.Colors.BgCard
			dbBadge.BorderSizePixel = 0
			dbBadge.Parent = card
			Components.corner(dbBadge, UDim.new(0, 8))

			local dbLbl = Components.label(dbBadge, toDb(s.Volume), 11, "Bold", isMuted and Theme.Colors.TextMuted or Theme.Colors.TextPrimary)
			dbLbl.Size = UDim2.fromScale(1, 1)
			dbLbl.TextXAlignment = Enum.TextXAlignment.Center

			local dragging = false
			local function applyVol(x)
				local r = math.clamp((x - slTrack.AbsolutePosition.X) / math.max(1, slTrack.AbsoluteSize.X), 0, 1)
				local raw = r * maxVol
				userOverrides[s] = masterScale > 0.001 and (raw / masterScale) or raw
				s.Volume = raw
				slFill.Size = UDim2.fromScale(r, 1)
				slFill.BackgroundColor3 = raw > 0.0005 and Theme.Colors.AccentRed or Theme.Colors.TextMuted
				dbLbl.Text = toDb(raw)
				dbLbl.TextColor3 = raw > 0.0005 and Theme.Colors.TextPrimary or Theme.Colors.TextMuted
			end
			slHit.MouseButton1Down:Connect(function(x)
				dragging = true
				applyVol(x)
			end)
			UserInputService.InputChanged:Connect(function(inp)
				if dragging and inp.UserInputType == Enum.UserInputType.MouseMovement then
					applyVol(inp.Position.X)
				end
			end)
			UserInputService.InputEnded:Connect(function(inp)
				if dragging and inp.UserInputType == Enum.UserInputType.MouseButton1 then
					dragging = false
				end
			end)

			local muteBtn, muteIcon
			muteBtn, muteIcon = Components.iconButton(card, isMuted and "volume_mute" or "volume_high", 32, 16, function()
				if s.Volume > 0.0005 then
					muteBackups[s] = s.Volume
					userOverrides[s] = 0
					s.Volume = 0
					Icons.apply(muteIcon, "volume_mute", Theme.Colors.AccentRed)
					muteBtn.BackgroundColor3 = Theme.Colors.AccentRed
					muteBtn.BackgroundTransparency = 0.82
				else
					local restore = muteBackups[s] or originalVolumes[s] or 0.5
					muteBackups[s] = nil
					userOverrides[s] = masterScale > 0.001 and (restore / masterScale) or restore
					s.Volume = restore
					Icons.apply(muteIcon, "volume_high", Theme.Colors.TextPrimary)
					muteBtn.BackgroundColor3 = Theme.Colors.SurfaceActive
					muteBtn.BackgroundTransparency = 0
				end
				local m = s.Volume <= 0.0005
				slFill.Size = UDim2.fromScale(math.clamp(s.Volume / maxVol, 0, 1), 1)
				slFill.BackgroundColor3 = m and Theme.Colors.TextMuted or Theme.Colors.AccentRed
				dbLbl.Text = toDb(s.Volume)
				dbLbl.TextColor3 = m and Theme.Colors.TextMuted or Theme.Colors.TextPrimary
			end)
			muteBtn.AnchorPoint = Vector2.new(1, 0.5)
			muteBtn.Position = UDim2.new(1, 0, 0.5, 0)
			muteBtn.BackgroundColor3 = isMuted and Theme.Colors.AccentRed or Theme.Colors.SurfaceActive
			muteBtn.BackgroundTransparency = isMuted and 0.82 or 0
			Components.corner(muteBtn, Theme.Radii.Pill)

			table.insert(rowEntries, { sound = s, meterFill = meterFill, dbLbl = dbLbl, statusPill = statusPill })
		end
		startMeter()
	end

	-- Bind live listeners immediately so new sounds obey master slider & SFX toggle even before opening the tab.
	task.defer(ensureInitialScan)

	return {
		frame = scroll,
		refresh = refresh,
	}
end

return AudioServiceView
