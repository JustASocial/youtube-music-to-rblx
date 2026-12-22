local UserInputService = game:GetService("UserInputService")
local SoundService = game:GetService("SoundService")
local Players = game:GetService("Players")

local Theme = require("ui/theme")
local Icons = require("ui/icons")
local Components = require("ui/components")
local Player = require("core/player")
local Scheduler = require("core/scheduler")

local AudioServiceView = {}

local function toDb(vol)
	if vol <= 0.0005 then
		return "-∞ dB"
	end
	return string.format("%.1f dB", 20 * math.log10(vol))
end

local function isOurSound(s)
	if not s then return true end
	if Player.sound and s == Player.sound then return true end
	if s.Name == "YTM_Audio" or s.Name == "YTM_Sound" then return true end
	return false
end

local CHARACTER_SFX = {
	Climbing = true, Running = true, Jumping = true, Landing = true,
	FreeFalling = true, Swimming = true, GettingUp = true, Died = true, Splash = true,
}

local function isCharacterSfx(s)
	return CHARACTER_SFX[s.Name] == true
end

local function shortPath(s)
	local p = s.Parent
	local parts = {}
	for _ = 1, 3 do
		if not p or p == game then break end
		table.insert(parts, 1, p.Name)
		p = p.Parent
	end
	return #parts > 0 and table.concat(parts, " › ") or "game"
end

function AudioServiceView.create(parent)
	local savedVolumes = setmetatable({}, { __mode = "k" })
	local rowEntries = {}
	local meterOff = nil
	local filterMode = "active" -- "active" | "nomove" | "all"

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

	-- Studio Hero Header
	local header = Instance.new("Frame")
	header.LayoutOrder = 0
	header.Size = UDim2.new(1, 0, 0, 128)
	header.BackgroundColor3 = Theme.Colors.BgElevated
	header.BackgroundTransparency = 0.16
	header.Parent = scroll
	Components.corner(header, Theme.Radii.Card)
	Components.padding(header, 16, 20, 14, 20)

	local hGrad = Instance.new("UIGradient")
	hGrad.Rotation = 18
	hGrad.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, Theme.Colors.AccentRed:Lerp(Theme.Colors.BgElevated, 0.84)),
		ColorSequenceKeypoint.new(1, Theme.Colors.BgElevated),
	})
	hGrad.Parent = header

	local hIcon = Instance.new("ImageLabel")
	hIcon.Position = UDim2.fromOffset(0, 2)
	hIcon.Size = UDim2.fromOffset(22, 22)
	hIcon.BackgroundTransparency = 1
	hIcon.Parent = header
	Icons.apply(hIcon, "volume_high", Theme.Colors.AccentRed)

	local hTitle = Components.label(header, "AudioService Mixer", 20, "Bold", Theme.Colors.TextPrimary)
	hTitle.Position = UDim2.fromOffset(30, 0)
	hTitle.Size = UDim2.new(1, -180, 0, 26)

	local statBadge = Components.label(header, "0 playing", 12, "Medium", Theme.Colors.TextSecondary)
	statBadge.AnchorPoint = Vector2.new(1, 0)
	statBadge.Position = UDim2.new(1, 0, 0, 5)
	statBadge.Size = UDim2.fromOffset(170, 18)
	statBadge.TextXAlignment = Enum.TextXAlignment.Right

	local hSub = Components.label(header, "Control every in-game sound channel • Live peak meter & gain in dB", 12, "Regular", Theme.Colors.TextSecondary)
	hSub.Position = UDim2.fromOffset(0, 30)
	hSub.Size = UDim2.new(1, 0, 0, 16)

	-- Actions Row
	local actionsRow = Instance.new("Frame")
	actionsRow.Position = UDim2.fromOffset(0, 54)
	actionsRow.Size = UDim2.new(1, 0, 0, 32)
	actionsRow.BackgroundTransparency = 1
	actionsRow.Parent = header
	Components.listLayout(actionsRow, Enum.FillDirection.Horizontal, 8, Enum.HorizontalAlignment.Left, Enum.VerticalAlignment.Center)

	-- Filters Row
	local filterRow = Instance.new("Frame")
	filterRow.Position = UDim2.fromOffset(0, 90)
	filterRow.Size = UDim2.new(1, 0, 0, 28)
	filterRow.BackgroundTransparency = 1
	filterRow.Parent = header
	Components.listLayout(filterRow, Enum.FillDirection.Horizontal, 6, Enum.HorizontalAlignment.Left, Enum.VerticalAlignment.Center)

	-- Column labels header
	local cols = Instance.new("Frame")
	cols.LayoutOrder = 1
	cols.Size = UDim2.new(1, 0, 0, 18)
	cols.BackgroundTransparency = 1
	cols.Parent = scroll
	Components.padding(cols, 0, 14, 0, 14)

	local cName = Components.label(cols, "SOUND / SOURCE", 11, "Bold", Theme.Colors.TextMuted)
	cName.Size = UDim2.new(0.46, 0, 1, 0)
	local cMeter = Components.label(cols, "LEVEL", 11, "Bold", Theme.Colors.TextMuted)
	cMeter.Position = UDim2.new(0.48, 0, 0, 0)
	cMeter.Size = UDim2.new(0.16, 0, 1, 0)
	local cGain = Components.label(cols, "GAIN (dB)", 11, "Bold", Theme.Colors.TextMuted)
	cGain.Position = UDim2.new(0.66, 0, 0, 0)
	cGain.Size = UDim2.new(0.26, 0, 1, 0)

	local list = Instance.new("Frame")
	list.LayoutOrder = 2
	list.Size = UDim2.new(1, 0, 0, 0)
	list.AutomaticSize = Enum.AutomaticSize.Y
	list.BackgroundTransparency = 1
	list.Parent = scroll
	Components.listLayout(list, Enum.FillDirection.Vertical, 6)

	local function collectAllSounds()
		local found = {}
		local seen = {}
		for _, root in ipairs({ SoundService, workspace, Players.LocalPlayer }) do
			if root then
				for _, d in ipairs(root:GetDescendants()) do
					if d:IsA("Sound") and not seen[d] and not isOurSound(d) then
						seen[d] = true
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

	local muteAllBtn = Components.pillChip(actionsRow, "Mute all except us", true, function()
		local count = 0
		for _, s in ipairs(collectAllSounds()) do
			if s.Volume > 0 then
				savedVolumes[s] = s.Volume
				s.Volume = 0
				count += 1
			end
		end
		Player.toast(string.format("Muted %d game sounds", count))
		refresh()
	end)
	muteAllBtn.LayoutOrder = 1

	local restoreBtn = Components.pillChip(actionsRow, "Restore all", false, function()
		local count = 0
		for s, orig in pairs(savedVolumes) do
			if s and s.Parent then
				s.Volume = orig
				count += 1
			end
			savedVolumes[s] = nil
		end
		Player.toast(string.format("Restored %d sounds", count))
		refresh()
	end)
	restoreBtn.LayoutOrder = 2

	local refBtn = Components.pillChip(actionsRow, "Refresh", false, function()
		refresh()
	end)
	refBtn.LayoutOrder = 3

	local filterChips = {}
	local function setFilter(mode)
		filterMode = mode
		for k, b in pairs(filterChips) do
			Components.setChipSelected(b, k == mode)
		end
		refresh()
	end
	for idx, def in ipairs({
		{ id = "active", label = "Playing now" },
		{ id = "nomove", label = "Music & FX" },
		{ id = "all", label = "All sounds" },
	}) do
		local c = Components.pillChip(filterRow, def.label, def.id == filterMode, function()
			setFilter(def.id)
		end)
		c.Size = UDim2.fromOffset(0, 26)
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
					e.meterFill.BackgroundColor3 = norm > 0.78 and Theme.Colors.AccentRed or Color3.fromRGB(43, 166, 64)
					e.dot.BackgroundColor3 = playing and Color3.fromRGB(43, 166, 64) or Theme.Colors.TextMuted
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
		local playingCount, mutedCount = 0, 0
		local shown = {}
		for _, s in ipairs(all) do
			local playing = s.IsPlaying or s.Playing
			if playing then playingCount += 1 end
			if s.Volume <= 0.0005 then mutedCount += 1 end
			if filterMode == "active" then
				if playing or savedVolumes[s] ~= nil then table.insert(shown, s) end
			elseif filterMode == "nomove" then
				if not isCharacterSfx(s) and (playing or s.TimeLength > 0 or savedVolumes[s] ~= nil) then
					table.insert(shown, s)
				end
			else
				if playing or s.TimeLength > 0 or savedVolumes[s] ~= nil then
					table.insert(shown, s)
				end
			end
		end

		statBadge.Text = string.format("%d playing  •  %d muted  •  %d total", playingCount, mutedCount, #all)

		if #shown == 0 then
			local emptyCard = Instance.new("Frame")
			emptyCard.Size = UDim2.new(1, 0, 0, 64)
			emptyCard.BackgroundColor3 = Theme.Colors.BgElevated
			emptyCard.BackgroundTransparency = 0.3
			emptyCard.Parent = list
			Components.corner(emptyCard, Theme.Radii.Card)
			local empty = Components.label(
				emptyCard,
				filterMode == "active" and "No game sounds playing right now. Switch to 'Music & FX' or 'All sounds'." or "No sounds match this filter.",
				13, "Regular", Theme.Colors.TextSecondary
			)
			empty.Size = UDim2.fromScale(1, 1)
			empty.TextXAlignment = Enum.TextXAlignment.Center
			return
		end

		local maxRender = math.min(#shown, 40)
		for i = 1, maxRender do
			local s = shown[i]
			local playing = s.IsPlaying or s.Playing

			local row = Instance.new("Frame")
			row.LayoutOrder = i
			row.Size = UDim2.new(1, 0, 0, 56)
			row.BackgroundColor3 = Theme.Colors.BgElevated
			row.BackgroundTransparency = playing and 0.18 or 0.38
			row.Parent = list
			Components.corner(row, Theme.Radii.Card)
			Components.padding(row, 8, 14, 8, 14)

			-- Status dot + Title/Path (left 46%)
			local dot = Instance.new("Frame")
			dot.AnchorPoint = Vector2.new(0, 0.5)
			dot.Position = UDim2.new(0, 0, 0.5, 0)
			dot.Size = UDim2.fromOffset(7, 7)
			dot.BackgroundColor3 = playing and Color3.fromRGB(43, 166, 64) or Theme.Colors.TextMuted
			dot.BorderSizePixel = 0
			dot.Parent = row
			Components.corner(dot, Theme.Radii.Pill)

			local nameLbl = Components.label(row, s.Name ~= "" and s.Name or "Sound", 13, "Medium", playing and Theme.Colors.TextPrimary or Theme.Colors.TextSecondary)
			nameLbl.Position = UDim2.fromOffset(16, 2)
			nameLbl.Size = UDim2.new(0.46, -20, 0, 18)

			local pathLbl = Components.label(row, shortPath(s), 11, "Regular", Theme.Colors.TextMuted)
			pathLbl.Position = UDim2.fromOffset(16, 21)
			pathLbl.Size = UDim2.new(0.46, -20, 0, 16)

			-- Live peak meter (48%..64%)
			local meterWrap = Instance.new("Frame")
			meterWrap.AnchorPoint = Vector2.new(0, 0.5)
			meterWrap.Position = UDim2.new(0.48, 0, 0.5, 0)
			meterWrap.Size = UDim2.new(0.15, 0, 0, 6)
			meterWrap.BackgroundColor3 = Theme.Colors.Divider
			meterWrap.BackgroundTransparency = 0.8
			meterWrap.BorderSizePixel = 0
			meterWrap.Parent = row
			Components.corner(meterWrap, Theme.Radii.Pill)

			local meterFill = Instance.new("Frame")
			meterFill.Size = UDim2.fromScale(0, 1)
			meterFill.BackgroundColor3 = Color3.fromRGB(43, 166, 64)
			meterFill.BorderSizePixel = 0
			meterFill.Parent = meterWrap
			Components.corner(meterFill, Theme.Radii.Pill)

			-- Gain slider (66%..86%)
			local maxVol = math.max(1, math.ceil(s.Volume))
			local slHit = Instance.new("TextButton")
			slHit.AnchorPoint = Vector2.new(0, 0.5)
			slHit.Position = UDim2.new(0.66, 0, 0.5, 0)
			slHit.Size = UDim2.new(0.2, -10, 0, 24)
			slHit.BackgroundTransparency = 1
			slHit.Text = ""
			slHit.Parent = row

			local slTrack = Instance.new("Frame")
			slTrack.AnchorPoint = Vector2.new(0, 0.5)
			slTrack.Position = UDim2.fromScale(0, 0.5)
			slTrack.Size = UDim2.new(1, 0, 0, 4)
			slTrack.BackgroundColor3 = Theme.Colors.Divider
			slTrack.BackgroundTransparency = 0.7
			slTrack.BorderSizePixel = 0
			slTrack.Parent = slHit
			Components.corner(slTrack, Theme.Radii.Pill)

			local slFill = Instance.new("Frame")
			slFill.Size = UDim2.fromScale(math.clamp(s.Volume / maxVol, 0, 1), 1)
			slFill.BackgroundColor3 = s.Volume > 0 and Theme.Colors.AccentRed or Theme.Colors.TextMuted
			slFill.BorderSizePixel = 0
			slFill.Parent = slTrack
			Components.corner(slFill, Theme.Radii.Pill)

			local slKnob = Instance.new("Frame")
			slKnob.AnchorPoint = Vector2.new(0.5, 0.5)
			slKnob.Position = UDim2.fromScale(1, 0.5)
			slKnob.Size = UDim2.fromOffset(10, 10)
			slKnob.BackgroundColor3 = Color3.new(1, 1, 1)
			slKnob.BorderSizePixel = 0
			slKnob.Parent = slFill
			Components.corner(slKnob, Theme.Radii.Pill)

			-- dB readout pill (right, next to mute)
			local dbLbl = Components.label(row, toDb(s.Volume), 11, "Medium", s.Volume > 0 and Theme.Colors.TextPrimary or Theme.Colors.TextMuted)
			dbLbl.AnchorPoint = Vector2.new(1, 0.5)
			dbLbl.Position = UDim2.new(1, -38, 0.5, 0)
			dbLbl.Size = UDim2.fromOffset(58, 20)
			dbLbl.TextXAlignment = Enum.TextXAlignment.Right

			local dragging = false
			local function applyVol(x)
				local r = math.clamp((x - slTrack.AbsolutePosition.X) / math.max(1, slTrack.AbsoluteSize.X), 0, 1)
				s.Volume = r * maxVol
				slFill.Size = UDim2.fromScale(r, 1)
				slFill.BackgroundColor3 = s.Volume > 0 and Theme.Colors.AccentRed or Theme.Colors.TextMuted
				dbLbl.Text = toDb(s.Volume)
				dbLbl.TextColor3 = s.Volume > 0 and Theme.Colors.TextPrimary or Theme.Colors.TextMuted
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
			muteBtn, muteIcon = Components.iconButton(row, s.Volume <= 0 and "volume_mute" or "volume_high", 28, 17, function()
				if s.Volume > 0 then
					savedVolumes[s] = s.Volume
					s.Volume = 0
					Icons.apply(muteIcon, "volume_mute", Theme.Colors.AccentRed)
				else
					s.Volume = savedVolumes[s] or 0.5
					savedVolumes[s] = nil
					Icons.apply(muteIcon, "volume_high", Theme.Colors.TextPrimary)
				end
				slFill.Size = UDim2.fromScale(math.clamp(s.Volume / maxVol, 0, 1), 1)
				slFill.BackgroundColor3 = s.Volume > 0 and Theme.Colors.AccentRed or Theme.Colors.TextMuted
				dbLbl.Text = toDb(s.Volume)
				dbLbl.TextColor3 = s.Volume > 0 and Theme.Colors.TextPrimary or Theme.Colors.TextMuted
			end)
			muteBtn.AnchorPoint = Vector2.new(1, 0.5)
			muteBtn.Position = UDim2.new(1, 0, 0.5, 0)

			table.insert(rowEntries, { sound = s, meterFill = meterFill, dbLbl = dbLbl, dot = dot })
		end
		startMeter()
	end

	return {
		frame = scroll,
		refresh = refresh,
	}
end

return AudioServiceView
