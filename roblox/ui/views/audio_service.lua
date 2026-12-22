local UserInputService = game:GetService("UserInputService")
local SoundService = game:GetService("SoundService")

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

local function shortPath(s)
	local p = s.Parent
	local parts = {}
	for _ = 1, 3 do
		if not p or p == game then break end
		table.insert(parts, 1, p.Name)
		p = p.Parent
	end
	return #parts > 0 and table.concat(parts, ".") or "game"
end

function AudioServiceView.create(parent)
	local savedVolumes = setmetatable({}, { __mode = "k" })
	local rowEntries = {}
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

	-- Header
	local header = Instance.new("Frame")
	header.LayoutOrder = 0
	header.Size = UDim2.new(1, 0, 0, 86)
	header.BackgroundColor3 = Theme.Colors.BgElevated
	header.BackgroundTransparency = 0.2
	header.Parent = scroll
	Components.corner(header, Theme.Radii.Card)
	Components.padding(header, 14, 18, 12, 18)

	local hTitle = Components.label(header, "AudioService Mixer", 22, "Bold", Theme.Colors.TextPrimary)
	hTitle.Size = UDim2.new(1, 0, 0, 26)
	local hSub = Components.label(header, "Active in-game sounds • Live loudness & volume (dB)", 12, "Regular", Theme.Colors.TextSecondary)
	hSub.Position = UDim2.fromOffset(0, 26)
	hSub.Size = UDim2.new(1, 0, 0, 16)

	local btnBar = Instance.new("Frame")
	btnBar.Position = UDim2.fromOffset(0, 46)
	btnBar.Size = UDim2.new(1, 0, 0, 30)
	btnBar.BackgroundTransparency = 1
	btnBar.Parent = header
	Components.listLayout(btnBar, Enum.FillDirection.Horizontal, 8)

	local list = Instance.new("Frame")
	list.LayoutOrder = 1
	list.Size = UDim2.new(1, 0, 0, 0)
	list.AutomaticSize = Enum.AutomaticSize.Y
	list.BackgroundTransparency = 1
	list.Parent = scroll
	Components.listLayout(list, Enum.FillDirection.Vertical, 6)

	local function collectSounds()
		local found = {}
		local seen = {}
		for _, root in ipairs({ SoundService, workspace, game:GetService("Players").LocalPlayer }) do
			if root then
				for _, d in ipairs(root:GetDescendants()) do
					if d:IsA("Sound") and not seen[d] and not isOurSound(d) then
						seen[d] = true
						if d.IsPlaying or d.Playing or d.TimeLength > 0 or savedVolumes[d] ~= nil then
							table.insert(found, d)
						end
					end
				end
			end
		end
		table.sort(found, function(a, b)
			local ap = a.IsPlaying and 1 or 0
			local bp = b.IsPlaying and 1 or 0
			if ap ~= bp then return ap > bp end
			return a.Name < b.Name
		end)
		return found
	end

	local refresh

	local muteAllBtn = Components.pillChip(btnBar, "Mute all except us", true, function()
		local count = 0
		for _, s in ipairs(collectSounds()) do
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

	local restoreBtn = Components.pillChip(btnBar, "Restore all", false, function()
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

	local refBtn = Components.pillChip(btnBar, "Refresh", false, function()
		refresh()
	end)
	refBtn.LayoutOrder = 3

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
					local loud = s.IsPlaying and s.PlaybackLoudness or 0
					local norm = math.clamp(loud / 400, 0, 1)
					e.meterFill.Size = UDim2.fromScale(norm, 1)
					e.dbLbl.Text = string.format("%s  •  %.0f loud", toDb(s.Volume), loud)
				end
			end
			return true
		end, 0.12)
	end

	refresh = function()
		for _, c in ipairs(list:GetChildren()) do
			if c:IsA("GuiObject") then c:Destroy() end
		end
		rowEntries = {}

		local sounds = collectSounds()
		hSub.Text = string.format("%d active/loaded game sounds • Volume & peak meter in dB", #sounds)

		if #sounds == 0 then
			local empty = Components.label(list, "No active in-game sounds detected.", 14, "Regular", Theme.Colors.TextSecondary)
			empty.Size = UDim2.new(1, 0, 0, 36)
			return
		end

		for i, s in ipairs(sounds) do
			local row = Instance.new("Frame")
			row.LayoutOrder = i
			row.Size = UDim2.new(1, 0, 0, 62)
			row.BackgroundColor3 = Theme.Colors.BgElevated
			row.BackgroundTransparency = 0.25
			row.Parent = list
			Components.corner(row, Theme.Radii.Card)
			Components.padding(row, 8, 14, 8, 14)

			local nameLbl = Components.label(row, s.Name ~= "" and s.Name or "Sound", 13, "Medium", s.IsPlaying and Theme.Colors.TextPrimary or Theme.Colors.TextSecondary)
			nameLbl.Size = UDim2.new(0.55, 0, 0, 18)

			local pathLbl = Components.label(row, shortPath(s) .. (s.IsPlaying and "  •  Playing" or "  •  Idle"), 11, "Regular", Theme.Colors.TextMuted)
			pathLbl.Position = UDim2.fromOffset(0, 18)
			pathLbl.Size = UDim2.new(0.55, 0, 0, 14)

			local dbLbl = Components.label(row, string.format("%s  •  %.0f loud", toDb(s.Volume), s.IsPlaying and s.PlaybackLoudness or 0), 11, "Medium", Theme.Colors.TextSecondary)
			dbLbl.AnchorPoint = Vector2.new(1, 0)
			dbLbl.Position = UDim2.new(1, -40, 0, 2)
			dbLbl.Size = UDim2.fromOffset(150, 16)
			dbLbl.TextXAlignment = Enum.TextXAlignment.Right

			-- Meter bar
			local meterBg = Instance.new("Frame")
			meterBg.Position = UDim2.fromOffset(0, 38)
			meterBg.Size = UDim2.new(0.45, 0, 0, 5)
			meterBg.BackgroundColor3 = Theme.Colors.Divider
			meterBg.BackgroundTransparency = 0.8
			meterBg.BorderSizePixel = 0
			meterBg.Parent = row
			Components.corner(meterBg, Theme.Radii.Pill)

			local meterFill = Instance.new("Frame")
			meterFill.Size = UDim2.fromScale(0, 1)
			meterFill.BackgroundColor3 = Color3.fromRGB(43, 166, 64)
			meterFill.BorderSizePixel = 0
			meterFill.Parent = meterBg
			Components.corner(meterFill, Theme.Radii.Pill)

			-- Volume slider (0..1 -> displayed up to 2.0 max if sound > 1)
			local maxVol = math.max(1, math.ceil(s.Volume))
			local slHit = Instance.new("TextButton")
			slHit.AnchorPoint = Vector2.new(1, 0.5)
			slHit.Position = UDim2.new(1, -40, 0, 40)
			slHit.Size = UDim2.new(0.46, -12, 0, 18)
			slHit.BackgroundTransparency = 1
			slHit.Text = ""
			slHit.Parent = row

			local slTrack = Instance.new("Frame")
			slTrack.AnchorPoint = Vector2.new(0, 0.5)
			slTrack.Position = UDim2.fromScale(0, 0.5)
			slTrack.Size = UDim2.new(1, 0, 0, 4)
			slTrack.BackgroundColor3 = Theme.Colors.Divider
			slTrack.BackgroundTransparency = 0.72
			slTrack.BorderSizePixel = 0
			slTrack.Parent = slHit
			Components.corner(slTrack, Theme.Radii.Pill)

			local slFill = Instance.new("Frame")
			slFill.Size = UDim2.fromScale(math.clamp(s.Volume / maxVol, 0, 1), 1)
			slFill.BackgroundColor3 = Theme.Colors.AccentRed
			slFill.BorderSizePixel = 0
			slFill.Parent = slTrack
			Components.corner(slFill, Theme.Radii.Pill)

			local dragging = false
			local function applyVol(x)
				local r = math.clamp((x - slTrack.AbsolutePosition.X) / math.max(1, slTrack.AbsoluteSize.X), 0, 1)
				s.Volume = r * maxVol
				slFill.Size = UDim2.fromScale(r, 1)
				dbLbl.Text = string.format("%s  •  %.0f loud", toDb(s.Volume), s.IsPlaying and s.PlaybackLoudness or 0)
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
				dbLbl.Text = string.format("%s  •  %.0f loud", toDb(s.Volume), s.IsPlaying and s.PlaybackLoudness or 0)
			end)
			muteBtn.AnchorPoint = Vector2.new(1, 0.5)
			muteBtn.Position = UDim2.new(1, 0, 0.5, 0)

			table.insert(rowEntries, { sound = s, meterFill = meterFill, dbLbl = dbLbl })
		end
		startMeter()
	end

	return {
		frame = scroll,
		refresh = refresh,
	}
end

return AudioServiceView
