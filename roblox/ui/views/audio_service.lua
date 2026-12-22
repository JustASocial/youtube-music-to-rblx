local UserInputService = game:GetService("UserInputService")
local SoundService = game:GetService("SoundService")
local Players = game:GetService("Players")

local Theme = require("ui/theme")
local Icons = require("ui/icons")
local Components = require("ui/components")
local Player = require("core/player")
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
	-- True baseline snapshot: recorded once per Sound instance, never overwritten.
	local originalVolumes = setmetatable({}, { __mode = "k" })
	local muteBackups = setmetatable({}, { __mode = "k" })
	local rowEntries = {}
	local meterOff = nil
	local filterMode = "game" -- "game" | "playing" | "all"

	local function rememberOriginal(s)
		if s and originalVolumes[s] == nil then
			originalVolumes[s] = s.Volume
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

	-- MD3 Tonal Hero Header Card
	local header = Instance.new("Frame")
	header.LayoutOrder = 0
	header.Size = UDim2.new(1, 0, 0, 126)
	header.BackgroundColor3 = Color3.fromRGB(28, 28, 32)
	header.BorderSizePixel = 0
	header.Parent = scroll
	Components.corner(header, UDim.new(0, 16))
	Components.padding(header, 16, 20, 14, 20)

	local hIconWrap = Instance.new("Frame")
	hIconWrap.Size = UDim2.fromOffset(40, 40)
	hIconWrap.BackgroundColor3 = Theme.Colors.AccentRed
	hIconWrap.BackgroundTransparency = 0.84
	hIconWrap.BorderSizePixel = 0
	hIconWrap.Parent = header
	Components.corner(hIconWrap, UDim.new(0, 12))

	local hIcon = Instance.new("ImageLabel")
	hIcon.AnchorPoint = Vector2.new(0.5, 0.5)
	hIcon.Position = UDim2.fromScale(0.5, 0.5)
	hIcon.Size = UDim2.fromOffset(22, 22)
	hIcon.BackgroundTransparency = 1
	hIcon.Parent = hIconWrap
	Icons.apply(hIcon, "volume_high", Theme.Colors.AccentRed)

	local hTitle = Components.label(header, "AudioService", 20, "Bold", Theme.Colors.TextPrimary)
	hTitle.Position = UDim2.fromOffset(52, 0)
	hTitle.Size = UDim2.new(1, -240, 0, 24)

	local hSub = Components.label(header, "Game audio channels • True defaults & dB meter", 12, "Regular", Theme.Colors.TextSecondary)
	hSub.Position = UDim2.fromOffset(52, 23)
	hSub.Size = UDim2.new(1, -240, 0, 16)

	-- Actions (top-right inside header)
	local actionsRow = Instance.new("Frame")
	actionsRow.AnchorPoint = Vector2.new(1, 0)
	actionsRow.Position = UDim2.new(1, 0, 0, 4)
	actionsRow.Size = UDim2.fromOffset(310, 34)
	actionsRow.BackgroundTransparency = 1
	actionsRow.Parent = header
	Components.listLayout(actionsRow, Enum.FillDirection.Horizontal, 8, Enum.HorizontalAlignment.Right, Enum.VerticalAlignment.Center)

	-- Segmented Filter Chips Row (bottom inside header)
	local filterRow = Instance.new("Frame")
	filterRow.Position = UDim2.fromOffset(0, 62)
	filterRow.Size = UDim2.new(1, 0, 0, 32)
	filterRow.BackgroundTransparency = 1
	filterRow.Parent = header
	Components.listLayout(filterRow, Enum.FillDirection.Horizontal, 8, Enum.HorizontalAlignment.Left, Enum.VerticalAlignment.Center)

	local statLbl = Components.label(header, "", 11, "Medium", Theme.Colors.TextMuted)
	statLbl.AnchorPoint = Vector2.new(1, 1)
	statLbl.Position = UDim2.new(1, 0, 1, -2)
	statLbl.Size = UDim2.fromOffset(220, 16)
	statLbl.TextXAlignment = Enum.TextXAlignment.Right

	local list = Instance.new("Frame")
	list.LayoutOrder = 1
	list.Size = UDim2.new(1, 0, 0, 0)
	list.AutomaticSize = Enum.AutomaticSize.Y
	list.BackgroundTransparency = 1
	list.Parent = scroll
	Components.listLayout(list, Enum.FillDirection.Vertical, 8)

	local function collectAllSounds()
		local found = {}
		local seen = {}
		for _, root in ipairs({ SoundService, workspace, Players.LocalPlayer }) do
			if root then
				for _, d in ipairs(root:GetDescendants()) do
					if d:IsA("Sound") and not seen[d] and not isOurSound(d) then
						seen[d] = true
						rememberOriginal(d)
						table.insert(found, d)
					end
				end
			end
		end
		table.sort(found, function(a, b)
			local ap = (a.IsPlaying or a.Playing) and 1 or 0
			local bp = (b.IsPlaying or b.Playing) and 1 or 0
			if ap ~= bp then return ap > bp end
			if a.Volume ~= b.Volume then return a.Volume > b.Volume end
			return a.Name < b.Name
		end)
		return found
	end

	local refresh

	-- MD3 Primary Filled Pill: Mute all
	local muteAllBtn = Components.pillChip(actionsRow, "Mute all", true, function()
		local count = 0
		for _, s in ipairs(collectAllSounds()) do
			rememberOriginal(s)
			if s.Volume > 0 then
				s.Volume = 0
				count += 1
			end
		end
		Player.toast(string.format("Muted %d game sounds", count))
		refresh()
	end)
	muteAllBtn.Size = UDim2.fromOffset(0, 32)
	muteAllBtn.LayoutOrder = 1

	-- MD3 Tonal Pill: Restore true original defaults
	local restoreBtn = Components.pillChip(actionsRow, "Restore defaults", false, function()
		local count = 0
		for s, orig in pairs(originalVolumes) do
			if s and s.Parent and not isOurSound(s) then
				if s.Volume ~= orig then
					s.Volume = orig
					count += 1
				end
				muteBackups[s] = nil
			end
		end
		Player.toast(string.format("Restored %d sounds to game defaults", count))
		refresh()
	end)
	restoreBtn.Size = UDim2.fromOffset(0, 32)
	restoreBtn.LayoutOrder = 2

	local refBtn = Components.iconButton(actionsRow, "refresh", 32, 18, function()
		refresh()
	end)
	refBtn.BackgroundColor3 = Color3.fromRGB(44, 44, 49)
	refBtn.BackgroundTransparency = 0
	refBtn.LayoutOrder = 3
	Components.corner(refBtn, Theme.Radii.Pill)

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
		c.Size = UDim2.fromOffset(0, 30)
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
					e.meterFill.BackgroundColor3 = norm > 0.78 and Theme.Colors.AccentRed or Color3.fromRGB(74, 222, 128)
					e.statusPill.Text = s.Volume <= 0.0005 and "MUTED" or (playing and "LIVE" or "IDLE")
					e.statusPill.TextColor3 = s.Volume <= 0.0005 and Theme.Colors.AccentRed or (playing and Color3.fromRGB(74, 222, 128) or Theme.Colors.TextMuted)
					e.dbLbl.Text = toDb(s.Volume)
				end
			end
			return true
		end, 0.14)
	end

	refresh = function()
		for _, c in ipairs(list:GetChildren()) do
			if c:IsA("GuiObject") then c:Destroy() end
		end
		rowEntries = {}

		local all = collectAllSounds()
		local playingCount, mutedCount, hiddenSfx = 0, 0, 0
		local shown = {}

		for _, s in ipairs(all) do
			local playing = s.IsPlaying or s.Playing
			local sfx = isPrimitiveSfx(s)
			if playing and not sfx then playingCount += 1 end
			if s.Volume <= 0.0005 and not sfx then mutedCount += 1 end
			if sfx then hiddenSfx += 1 end

			local include = false
			if filterMode == "game" then
				include = not sfx and (playing or s.TimeLength > 0 or s.Volume ~= originalVolumes[s])
			elseif filterMode == "playing" then
				include = not sfx and playing
			else
				include = playing or s.TimeLength > 0 or s.Volume ~= originalVolumes[s]
			end
			if include then
				table.insert(shown, s)
			end
		end

		statLbl.Text = string.format("%d live  •  %d muted  •  %d SFX hidden", playingCount, mutedCount, hiddenSfx)

		if #shown == 0 then
			local emptyCard = Instance.new("Frame")
			emptyCard.Size = UDim2.new(1, 0, 0, 88)
			emptyCard.BackgroundColor3 = Color3.fromRGB(28, 28, 32)
			emptyCard.BorderSizePixel = 0
			emptyCard.Parent = list
			Components.corner(emptyCard, UDim.new(0, 14))

			local eTitle = Components.label(emptyCard, "Clean audio canvas", 15, "Bold", Theme.Colors.TextPrimary)
			eTitle.Position = UDim2.fromOffset(0, 22)
			eTitle.Size = UDim2.new(1, 0, 0, 20)
			eTitle.TextXAlignment = Enum.TextXAlignment.Center

			local eSub = Components.label(
				emptyCard,
				filterMode == "playing" and "No non-SFX sounds playing right now." or "Default character SFX are filtered out. Switch to 'All incl. SFX' to inspect them.",
				12, "Regular", Theme.Colors.TextSecondary
			)
			eSub.Position = UDim2.fromOffset(0, 46)
			eSub.Size = UDim2.new(1, 0, 0, 18)
			eSub.TextXAlignment = Enum.TextXAlignment.Center
			return
		end

		local maxRender = math.min(#shown, 40)
		for i = 1, maxRender do
			local s = shown[i]
			local playing = s.IsPlaying or s.Playing
			local isMuted = s.Volume <= 0.0005

			local card = Instance.new("Frame")
			card.LayoutOrder = i
			card.Size = UDim2.new(1, 0, 0, 68)
			card.BackgroundColor3 = playing and Color3.fromRGB(34, 34, 39) or Color3.fromRGB(26, 26, 30)
			card.BorderSizePixel = 0
			card.Parent = list
			Components.corner(card, UDim.new(0, 14))
			Components.padding(card, 10, 14, 10, 14)

			-- Left MD3 rounded icon tile
			local tile = Instance.new("Frame")
			tile.AnchorPoint = Vector2.new(0, 0.5)
			tile.Position = UDim2.fromScale(0, 0.5)
			tile.Size = UDim2.fromOffset(40, 40)
			tile.BackgroundColor3 = isMuted and Theme.Colors.AccentRed or (playing and Color3.fromRGB(74, 222, 128) or Color3.fromRGB(160, 160, 170))
			tile.BackgroundTransparency = 0.86
			tile.BorderSizePixel = 0
			tile.Parent = card
			Components.corner(tile, UDim.new(0, 12))

			local tIcon = Instance.new("ImageLabel")
			tIcon.AnchorPoint = Vector2.new(0.5, 0.5)
			tIcon.Position = UDim2.fromScale(0.5, 0.5)
			tIcon.Size = UDim2.fromOffset(20, 20)
			tIcon.BackgroundTransparency = 1
			tIcon.Parent = tile
			Icons.apply(tIcon, isMuted and "volume_mute" or "music_note", isMuted and Theme.Colors.AccentRed or (playing and Color3.fromRGB(74, 222, 128) or Theme.Colors.TextSecondary))

			-- Info block
			local nameLbl = Components.label(card, s.Name ~= "" and s.Name or "Sound", 14, "Bold", Theme.Colors.TextPrimary)
			nameLbl.Position = UDim2.fromOffset(52, 0)
			nameLbl.Size = UDim2.new(0.46, -64, 0, 18)

			local statusPill = Components.label(card, isMuted and "MUTED" or (playing and "LIVE" or "IDLE"), 10, "Bold", isMuted and Theme.Colors.AccentRed or (playing and Color3.fromRGB(74, 222, 128) or Theme.Colors.TextMuted))
			statusPill.Position = UDim2.fromOffset(52, 20)
			statusPill.Size = UDim2.fromOffset(42, 14)

			local pathLbl = Components.label(card, shortPath(s), 11, "Regular", Theme.Colors.TextMuted)
			pathLbl.Position = UDim2.fromOffset(96, 19)
			pathLbl.Size = UDim2.new(0.46, -108, 0, 16)

			-- Integrated peak level bar
			local meterWrap = Instance.new("Frame")
			meterWrap.Position = UDim2.fromOffset(52, 40)
			meterWrap.Size = UDim2.new(0.44, -64, 0, 4)
			meterWrap.BackgroundColor3 = Color3.fromRGB(60, 60, 68)
			meterWrap.BorderSizePixel = 0
			meterWrap.Parent = card
			Components.corner(meterWrap, Theme.Radii.Pill)

			local meterFill = Instance.new("Frame")
			meterFill.Size = UDim2.fromScale(0, 1)
			meterFill.BackgroundColor3 = Color3.fromRGB(74, 222, 128)
			meterFill.BorderSizePixel = 0
			meterFill.Parent = meterWrap
			Components.corner(meterFill, Theme.Radii.Pill)

			-- Right control cluster: MD3 Slider + dB badge + Circular Mute Button
			local maxVol = math.max(1, math.ceil(math.max(s.Volume, originalVolumes[s] or 1)))
			local slHit = Instance.new("TextButton")
			slHit.AnchorPoint = Vector2.new(1, 0.5)
			slHit.Position = UDim2.new(1, -118, 0.5, 0)
			slHit.Size = UDim2.new(0.32, 0, 0, 26)
			slHit.BackgroundTransparency = 1
			slHit.Text = ""
			slHit.Parent = card

			local slTrack = Instance.new("Frame")
			slTrack.AnchorPoint = Vector2.new(0, 0.5)
			slTrack.Position = UDim2.fromScale(0, 0.5)
			slTrack.Size = UDim2.new(1, 0, 0, 6)
			slTrack.BackgroundColor3 = Color3.fromRGB(64, 64, 72)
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
			slKnob.Size = UDim2.fromOffset(14, 14)
			slKnob.BackgroundColor3 = Color3.new(1, 1, 1)
			slKnob.BorderSizePixel = 0
			slKnob.Parent = slFill
			Components.corner(slKnob, Theme.Radii.Pill)

			local dbBadge = Instance.new("Frame")
			dbBadge.AnchorPoint = Vector2.new(1, 0.5)
			dbBadge.Position = UDim2.new(1, -44, 0.5, 0)
			dbBadge.Size = UDim2.fromOffset(64, 26)
			dbBadge.BackgroundColor3 = Color3.fromRGB(44, 44, 50)
			dbBadge.BorderSizePixel = 0
			dbBadge.Parent = card
			Components.corner(dbBadge, UDim.new(0, 8))

			local dbLbl = Components.label(dbBadge, toDb(s.Volume), 11, "Bold", isMuted and Theme.Colors.TextMuted or Theme.Colors.TextPrimary)
			dbLbl.Size = UDim2.fromScale(1, 1)
			dbLbl.TextXAlignment = Enum.TextXAlignment.Center

			local dragging = false
			local function applyVol(x)
				local r = math.clamp((x - slTrack.AbsolutePosition.X) / math.max(1, slTrack.AbsoluteSize.X), 0, 1)
				s.Volume = r * maxVol
				slFill.Size = UDim2.fromScale(r, 1)
				slFill.BackgroundColor3 = s.Volume > 0.0005 and Theme.Colors.AccentRed or Theme.Colors.TextMuted
				dbLbl.Text = toDb(s.Volume)
				dbLbl.TextColor3 = s.Volume > 0.0005 and Theme.Colors.TextPrimary or Theme.Colors.TextMuted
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
			muteBtn, muteIcon = Components.iconButton(card, isMuted and "volume_mute" or "volume_high", 34, 18, function()
				if s.Volume > 0.0005 then
					muteBackups[s] = s.Volume
					s.Volume = 0
					Icons.apply(muteIcon, "volume_mute", Theme.Colors.AccentRed)
					muteBtn.BackgroundColor3 = Theme.Colors.AccentRed
					muteBtn.BackgroundTransparency = 0.82
				else
					s.Volume = muteBackups[s] or originalVolumes[s] or 0.5
					muteBackups[s] = nil
					Icons.apply(muteIcon, "volume_high", Theme.Colors.TextPrimary)
					muteBtn.BackgroundColor3 = Color3.fromRGB(48, 48, 54)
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
			muteBtn.BackgroundColor3 = isMuted and Theme.Colors.AccentRed or Color3.fromRGB(48, 48, 54)
			muteBtn.BackgroundTransparency = isMuted and 0.82 or 0
			Components.corner(muteBtn, Theme.Radii.Pill)

			table.insert(rowEntries, { sound = s, meterFill = meterFill, dbLbl = dbLbl, statusPill = statusPill })
		end
		startMeter()
	end

	return {
		frame = scroll,
		refresh = refresh,
	}
end

return AudioServiceView
