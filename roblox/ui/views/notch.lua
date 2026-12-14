local UserInputService = game:GetService("UserInputService")

local Theme = require("ui/theme")
local Icons = require("ui/icons")
local Components = require("ui/components")
local Player = require("core/player")

local Notch = {}

local TOP_BLEED = 16
local SHOULDER_SIZE = 18
local COMPACT_IDLE_W = 166
local COMPACT_PLAY_W = 252
local COMPACT_H = 42
local EXPANDED_W = 420
local EXPANDED_H = 140
local NOTCH_BG = Color3.fromRGB(10, 10, 10)

function Notch.create(screenGui, callbacks)
	local root = Instance.new("Frame")
	root.Name = "YTM_PlasticineNotch"
	root.AnchorPoint = Vector2.new(0.5, 0)
	root.Position = UDim2.fromScale(0.5, 0)
	root.Size = UDim2.fromOffset(COMPACT_IDLE_W + SHOULDER_SIZE * 2, COMPACT_H)
	root.BackgroundTransparency = 1
	root.BorderSizePixel = 0
	root.ClipsDescendants = true
	root.Visible = false
	root.ZIndex = 90
	root.Parent = screenGui

	-- Concave curved shoulders gluing the top edge cleanly at y = 0
	local shoulderL = Instance.new("ImageLabel")
	shoulderL.Name = "ShoulderLeft"
	shoulderL.AnchorPoint = Vector2.new(1, 0)
	shoulderL.Position = UDim2.new(0.5, -(COMPACT_IDLE_W / 2) + 2, 0, 0)
	shoulderL.Size = UDim2.fromOffset(SHOULDER_SIZE, SHOULDER_SIZE)
	shoulderL.BackgroundTransparency = 1
	shoulderL.ZIndex = 91
	shoulderL.Parent = root
	Icons.apply(shoulderL, "notch_shoulder_left", NOTCH_BG)

	local shoulderR = Instance.new("ImageLabel")
	shoulderR.Name = "ShoulderRight"
	shoulderR.AnchorPoint = Vector2.new(0, 0)
	shoulderR.Position = UDim2.new(0.5, (COMPACT_IDLE_W / 2) - 2, 0, 0)
	shoulderR.Size = UDim2.fromOffset(SHOULDER_SIZE, SHOULDER_SIZE)
	shoulderR.BackgroundTransparency = 1
	shoulderR.ZIndex = 91
	shoulderR.Parent = root
	Icons.apply(shoulderR, "notch_shoulder_right", NOTCH_BG)

	local pill = Instance.new("Frame")
	pill.Name = "NotchPill"
	pill.AnchorPoint = Vector2.new(0.5, 0)
	pill.Position = UDim2.new(0.5, 0, 0, -TOP_BLEED)
	pill.Size = UDim2.fromOffset(COMPACT_IDLE_W, COMPACT_H + TOP_BLEED)
	pill.BackgroundColor3 = NOTCH_BG
	pill.BorderSizePixel = 0
	pill.ClipsDescendants = true
	pill.ZIndex = 90
	pill.Parent = root

	local corner = Components.corner(pill, UDim.new(0, 18))
	local stroke = Components.stroke(pill, Theme.Colors.Divider, 0.84, 1)

	-- Inner visible area starts at Y = TOP_BLEED so top corners stay clipped cleanly at y = 0
	local body = Instance.new("Frame")
	body.Position = UDim2.fromOffset(0, TOP_BLEED)
	body.Size = UDim2.new(1, 0, 1, -TOP_BLEED)
	body.BackgroundTransparency = 1
	body.ZIndex = 91
	body.Parent = pill

	-- Compact Pill Layer
	local compact = Instance.new("TextButton")
	compact.Size = UDim2.fromScale(1, 1)
	compact.BackgroundTransparency = 1
	compact.Text = ""
	compact.AutoButtonColor = false
	compact.ZIndex = 92
	compact.Parent = body

	local cArt = Instance.new("ImageLabel")
	cArt.AnchorPoint = Vector2.new(0, 0.5)
	cArt.Position = UDim2.new(0, 12, 0.54, 0)
	cArt.Size = UDim2.fromOffset(20, 20)
	cArt.BackgroundColor3 = Theme.Colors.BgCard
	cArt.ScaleType = Enum.ScaleType.Crop
	cArt.ZIndex = 93
	cArt.Parent = compact
	Components.corner(cArt, Theme.Radii.Pill)
	Icons.apply(cArt, "logo", nil, true)

	local cTitle = Components.label(compact, "YTMusic", 12, "Medium", Theme.Colors.TextPrimary)
	cTitle.AnchorPoint = Vector2.new(0, 0.5)
	cTitle.Position = UDim2.new(0, 38, 0.54, 0)
	cTitle.Size = UDim2.new(1, -68, 0, 18)
	cTitle.ZIndex = 93

	local cEq = Components.equalizer(compact, 14, Theme.Colors.AccentRed)
	cEq.AnchorPoint = Vector2.new(1, 0.5)
	cEq.Position = UDim2.new(1, -12, 0.5, 0)
	cEq.ZIndex = 93
	cEq.Visible = false

	local cProgBg = Instance.new("Frame")
	cProgBg.AnchorPoint = Vector2.new(0.5, 1)
	cProgBg.Position = UDim2.new(0.5, 0, 1, -2)
	cProgBg.Size = UDim2.new(0.7, 0, 0, 2)
	cProgBg.BackgroundColor3 = Color3.new(1, 1, 1)
	cProgBg.BackgroundTransparency = 0.85
	cProgBg.BorderSizePixel = 0
	cProgBg.Visible = false
	cProgBg.ZIndex = 93
	cProgBg.Parent = compact
	Components.corner(cProgBg, Theme.Radii.Pill)

	local cProgFill = Instance.new("Frame")
	cProgFill.Size = UDim2.new(0, 0, 1, 0)
	cProgFill.BackgroundColor3 = Theme.Colors.ProgressRed
	cProgFill.BorderSizePixel = 0
	cProgFill.ZIndex = 94
	cProgFill.Parent = cProgBg
	Components.corner(cProgFill, Theme.Radii.Pill)

	-- Expanded Gooey Mini-MP3 Player Layer
	local expanded = Instance.new("Frame")
	expanded.Size = UDim2.fromScale(1, 1)
	expanded.BackgroundTransparency = 1
	expanded.Visible = false
	expanded.ZIndex = 92
	expanded.Parent = body
	Components.padding(expanded, 10, 14, 10, 14)

	local eArtBtn = Instance.new("TextButton")
	eArtBtn.Size = UDim2.fromOffset(58, 58)
	eArtBtn.BackgroundColor3 = Theme.Colors.BgCard
	eArtBtn.Text = ""
	eArtBtn.AutoButtonColor = false
	eArtBtn.ClipsDescendants = true
	eArtBtn.ZIndex = 93
	eArtBtn.Parent = expanded
	Components.corner(eArtBtn, Theme.Radii.Card)

	local eArt = Instance.new("ImageLabel")
	eArt.Size = UDim2.fromScale(1, 1)
	eArt.BackgroundTransparency = 1
	eArt.ScaleType = Enum.ScaleType.Crop
	eArt.ZIndex = 94
	eArt.Parent = eArtBtn

	local eArtNote = Instance.new("ImageLabel")
	eArtNote.AnchorPoint = Vector2.new(0.5, 0.5)
	eArtNote.Position = UDim2.fromScale(0.5, 0.5)
	eArtNote.Size = UDim2.fromOffset(26, 26)
	eArtNote.BackgroundTransparency = 1
	eArtNote.ZIndex = 94
	eArtNote.Parent = eArtBtn
	Icons.apply(eArtNote, "music_note", Theme.Colors.TextMuted)

	eArtBtn.MouseButton1Click:Connect(function()
		if callbacks and callbacks.onExpandMain then
			callbacks.onExpandMain()
		end
	end)

	local eTitle = Components.label(expanded, "Nothing playing", 14, "Bold", Theme.Colors.TextPrimary)
	eTitle.Position = UDim2.fromOffset(70, 2)
	eTitle.Size = UDim2.new(1, -148, 0, 20)
	eTitle.ZIndex = 93

	local eArtist = Components.label(expanded, "Click to open player", 12, "Regular", Theme.Colors.TextSecondary)
	eArtist.Position = UDim2.fromOffset(70, 22)
	eArtist.Size = UDim2.new(1, -148, 0, 16)
	eArtist.ZIndex = 93

	local eTopRight = Instance.new("Frame")
	eTopRight.AnchorPoint = Vector2.new(1, 0)
	eTopRight.Position = UDim2.fromScale(1, 0)
	eTopRight.Size = UDim2.fromOffset(72, 32)
	eTopRight.BackgroundTransparency = 1
	eTopRight.ZIndex = 93
	eTopRight.Parent = expanded
	Components.listLayout(eTopRight, Enum.FillDirection.Horizontal, 2, Enum.HorizontalAlignment.Right)

	local eLikeBtn, eLikeIcon = Components.iconButton(eTopRight, "thumb_up", 30, 16, function()
		if Player.currentTrack then
			Player.toggleLike(Player.currentTrack)
		end
	end)
	eLikeBtn.ZIndex = 94

	local eRestoreBtn = Components.iconButton(eTopRight, "expand", 30, 18, function()
		if callbacks and callbacks.onExpandMain then
			callbacks.onExpandMain()
		end
	end)
	eRestoreBtn.ZIndex = 94

	-- Transport row
	local eControls = Instance.new("Frame")
	eControls.Position = UDim2.fromOffset(70, 40)
	eControls.Size = UDim2.fromOffset(116, 30)
	eControls.BackgroundTransparency = 1
	eControls.ZIndex = 93
	eControls.Parent = expanded
	Components.listLayout(eControls, Enum.FillDirection.Horizontal, 4, Enum.HorizontalAlignment.Left, Enum.VerticalAlignment.Center)

	local pBtn = Components.iconButton(eControls, "skip_prev", 28, 18, function()
		Player.prev()
	end)
	pBtn.ZIndex = 94
	local plBtn, ePlayIcon = Components.iconButton(eControls, "play", 32, 22, function()
		Player.togglePlay()
	end)
	plBtn.ZIndex = 94
	local nBtn = Components.iconButton(eControls, "skip_next", 28, 18, function()
		Player.next()
	end)
	nBtn.ZIndex = 94

	local eTimer = Components.label(expanded, "0:00 / 0:00", 11, "Regular", Theme.Colors.TextSecondary)
	eTimer.AnchorPoint = Vector2.new(1, 0)
	eTimer.Position = UDim2.new(1, 0, 0, 48)
	eTimer.Size = UDim2.fromOffset(82, 16)
	eTimer.TextXAlignment = Enum.TextXAlignment.Right
	eTimer.ZIndex = 93

	-- Working Volume Slider inside Expanded Notch
	local eVolWrap = Instance.new("TextButton")
	eVolWrap.Position = UDim2.fromOffset(192, 42)
	eVolWrap.Size = UDim2.fromOffset(84, 26)
	eVolWrap.BackgroundTransparency = 1
	eVolWrap.Text = ""
	eVolWrap.ZIndex = 94
	eVolWrap.Parent = expanded

	local eVolIconBtn, eVolIcon = Components.iconButton(eVolWrap, "volume_high", 24, 15, function()
		Player.toggleMute()
	end)
	eVolIconBtn.Position = UDim2.fromOffset(0, 1)
	eVolIconBtn.ZIndex = 95

	local eVolTrack = Instance.new("Frame")
	eVolTrack.AnchorPoint = Vector2.new(0, 0.5)
	eVolTrack.Position = UDim2.new(0, 28, 0.5, 0)
	eVolTrack.Size = UDim2.new(1, -30, 0, 4)
	eVolTrack.BackgroundColor3 = Theme.Colors.Divider
	eVolTrack.BackgroundTransparency = 0.72
	eVolTrack.ZIndex = 94
	eVolTrack.Parent = eVolWrap
	Components.corner(eVolTrack, Theme.Radii.Pill)

	local eVolFill = Instance.new("Frame")
	eVolFill.Size = UDim2.new(Player.data.settings.volume or 0.75, 0, 1, 0)
	eVolFill.BackgroundColor3 = Theme.Colors.TextPrimary
	eVolFill.ZIndex = 95
	eVolFill.Parent = eVolTrack
	Components.corner(eVolFill, Theme.Radii.Pill)

	local draggingVol = false
	local function applyNotchVol(x)
		local r = math.clamp((x - eVolTrack.AbsolutePosition.X) / math.max(1, eVolTrack.AbsoluteSize.X), 0, 1)
		Player.setVolume(r)
	end
	eVolWrap.InputBegan:Connect(function(inp)
		if inp.UserInputType == Enum.UserInputType.MouseButton1 then
			draggingVol = true
			applyNotchVol(inp.Position.X)
		end
	end)
	UserInputService.InputChanged:Connect(function(inp)
		if draggingVol and inp.UserInputType == Enum.UserInputType.MouseMovement then
			applyNotchVol(inp.Position.X)
		end
	end)
	UserInputService.InputEnded:Connect(function(inp)
		if draggingVol and inp.UserInputType == Enum.UserInputType.MouseButton1 then
			draggingVol = false
		end
	end)
	eVolWrap.MouseWheelForward:Connect(function()
		Player.setVolume((Player.data.settings.volume or 0.75) + 0.06)
	end)
	eVolWrap.MouseWheelBackward:Connect(function()
		Player.setVolume((Player.data.settings.volume or 0.75) - 0.06)
	end)

	-- Next Up line inside Expanded Notch
	local eNextLbl = Components.label(expanded, "Next: —", 11, "Medium", Theme.Colors.TextMuted)
	eNextLbl.Position = UDim2.fromOffset(0, 74)
	eNextLbl.Size = UDim2.new(1, 0, 0, 18)
	eNextLbl.ZIndex = 93

	local function refreshNextUp()
		local nextTrack = Player.queue and Player.queue[(Player.queueIndex or 0) + 1]
		if nextTrack then
			eNextLbl.Text = string.format("Next: %s — %s", nextTrack.title or "Unknown", nextTrack.artist or "")
		else
			eNextLbl.Text = "Next: Auto-play related"
		end
		local muted = Player.data.settings.muted
		eVolFill.Size = UDim2.new(muted and 0 or (Player.data.settings.volume or 0.75), 0, 1, 0)
		Icons.apply(eVolIcon, muted and "volume_mute" or "volume_high", Theme.Colors.TextPrimary)
	end
	Player.on("queue", refreshNextUp)
	Player.on("track", refreshNextUp)
	Player.on("state", refreshNextUp)

	-- Interactive seekbar inside Expanded Notch
	local eSeekHit = Instance.new("TextButton")
	eSeekHit.AnchorPoint = Vector2.new(0, 1)
	eSeekHit.Position = UDim2.new(0, 0, 1, 2)
	eSeekHit.Size = UDim2.new(1, 0, 0, 16)
	eSeekHit.BackgroundTransparency = 1
	eSeekHit.Text = ""
	eSeekHit.ZIndex = 94
	eSeekHit.Parent = expanded

	local eSeekTrack = Instance.new("Frame")
	eSeekTrack.AnchorPoint = Vector2.new(0, 0.5)
	eSeekTrack.Position = UDim2.fromScale(0, 0.5)
	eSeekTrack.Size = UDim2.new(1, 0, 0, 3)
	eSeekTrack.BackgroundColor3 = Color3.new(1, 1, 1)
	eSeekTrack.BackgroundTransparency = 0.82
	eSeekTrack.BorderSizePixel = 0
	eSeekTrack.ZIndex = 94
	eSeekTrack.Parent = eSeekHit
	Components.corner(eSeekTrack, Theme.Radii.Pill)

	local eSeekFill = Instance.new("Frame")
	eSeekFill.Size = UDim2.new(0, 0, 1, 0)
	eSeekFill.BackgroundColor3 = Theme.Colors.ProgressRed
	eSeekFill.BorderSizePixel = 0
	eSeekFill.ZIndex = 95
	eSeekFill.Parent = eSeekTrack
	Components.corner(eSeekFill, Theme.Radii.Pill)

	local isHovering = false
	local isExpanded = false
	local isMainMinimized = false
	local leaveToken = 0
	local scrubbing = false

	local function getCompactWidth()
		return Player.currentTrack and COMPACT_PLAY_W or COMPACT_IDLE_W
	end

	local function applyEdgePosition()
		local edge = (Player.data.settings and Player.data.settings.notchPosition) or "Top"
		local isTop = edge == "Top"
		shoulderL.Visible = isTop
		shoulderR.Visible = isTop
		if edge == "Bottom" then
			root.AnchorPoint = Vector2.new(0.5, 1)
			root.Position = UDim2.new(0.5, 0, 1, -6)
			pill.AnchorPoint = Vector2.new(0.5, 1)
			pill.Position = UDim2.fromScale(0.5, 1)
			body.Position = UDim2.fromOffset(0, 0)
			body.Size = UDim2.fromScale(1, 1)
		elseif edge == "Left" then
			root.AnchorPoint = Vector2.new(0, 0.5)
			root.Position = UDim2.new(0, 8, 0.5, 0)
			pill.AnchorPoint = Vector2.new(0, 0.5)
			pill.Position = UDim2.fromScale(0, 0.5)
			body.Position = UDim2.fromOffset(0, 0)
			body.Size = UDim2.fromScale(1, 1)
		elseif edge == "Right" then
			root.AnchorPoint = Vector2.new(1, 0.5)
			root.Position = UDim2.new(1, -8, 0.5, 0)
			pill.AnchorPoint = Vector2.new(1, 0.5)
			pill.Position = UDim2.fromScale(1, 0.5)
			body.Position = UDim2.fromOffset(0, 0)
			body.Size = UDim2.fromScale(1, 1)
		else
			root.AnchorPoint = Vector2.new(0.5, 0)
			root.Position = UDim2.fromScale(0.5, 0)
			pill.AnchorPoint = Vector2.new(0.5, 0)
			pill.Position = UDim2.new(0.5, 0, 0, -TOP_BLEED)
			body.Position = UDim2.fromOffset(0, TOP_BLEED)
			body.Size = UDim2.new(1, 0, 1, -TOP_BLEED)
		end
	end
	applyEdgePosition()

	local function applyNotchState(wantExpanded, animate)
		-- Strictly hidden (zero top hitbox) while the main player window is open
		if not isMainMinimized then
			root.Visible = false
			return
		end
		local mode = Theme.Settings.notchMode or "HoverExpand"
		if mode == "Hidden" then
			root.Visible = false
			return
		end
		root.Visible = true

		if mode == "AlwaysCompact" then
			wantExpanded = false
		elseif mode == "AlwaysExpanded" then
			wantExpanded = true
		end

		isExpanded = wantExpanded
		local targetW = wantExpanded and EXPANDED_W or getCompactWidth()
		local targetBodyH = wantExpanded and EXPANDED_H or COMPACT_H
		local targetPillH = targetBodyH + TOP_BLEED
		local targetCorner = wantExpanded and 22 or 18
		local leftPos = UDim2.new(0.5, -(targetW / 2) + 2, 0, 0)
		local rightPos = UDim2.new(0.5, (targetW / 2) - 2, 0, 0)

		if wantExpanded then
			compact.Visible = false
			expanded.Visible = true
		else
			expanded.Visible = false
			compact.Visible = true
		end

		if animate == false then
			root.Size = UDim2.fromOffset(targetW + SHOULDER_SIZE * 2, targetBodyH)
			pill.Size = UDim2.fromOffset(targetW, targetPillH)
			corner.CornerRadius = UDim.new(0, targetCorner)
			shoulderL.Position = leftPos
			shoulderR.Position = rightPos
		else
			local twInfo = wantExpanded and Theme.Tweens.Plasticine or Theme.Tweens.PlasticineIn
			Components.tween(root, twInfo, { Size = UDim2.fromOffset(targetW + SHOULDER_SIZE * 2, targetBodyH) })
			Components.tween(pill, twInfo, { Size = UDim2.fromOffset(targetW, targetPillH) })
			Components.tween(corner, twInfo, { CornerRadius = UDim.new(0, targetCorner) })
			Components.tween(shoulderL, twInfo, { Position = leftPos })
			Components.tween(shoulderR, twInfo, { Position = rightPos })
		end
	end

	eSeekHit.InputBegan:Connect(function(inp)
		if inp.UserInputType == Enum.UserInputType.MouseButton1 then
			scrubbing = true
			local ratio = math.clamp((inp.Position.X - eSeekTrack.AbsolutePosition.X) / math.max(1, eSeekTrack.AbsoluteSize.X), 0, 1)
			eSeekFill.Size = UDim2.new(ratio, 0, 1, 0)
		end
	end)
	UserInputService.InputChanged:Connect(function(inp)
		if scrubbing and inp.UserInputType == Enum.UserInputType.MouseMovement then
			local ratio = math.clamp((inp.Position.X - eSeekTrack.AbsolutePosition.X) / math.max(1, eSeekTrack.AbsoluteSize.X), 0, 1)
			eSeekFill.Size = UDim2.new(ratio, 0, 1, 0)
		end
	end)
	UserInputService.InputEnded:Connect(function(inp)
		if scrubbing and inp.UserInputType == Enum.UserInputType.MouseButton1 then
			scrubbing = false
			local ratio = math.clamp((inp.Position.X - eSeekTrack.AbsolutePosition.X) / math.max(1, eSeekTrack.AbsoluteSize.X), 0, 1)
			Player.seek(ratio * (Player.duration or 0))
		end
	end)

	pill.MouseEnter:Connect(function()
		isHovering = true
		leaveToken += 1
		if (Theme.Settings.notchMode or "HoverExpand") == "HoverExpand" then
			applyNotchState(true, true)
		end
	end)

	pill.MouseLeave:Connect(function()
		isHovering = false
		if scrubbing then
			return
		end
		leaveToken += 1
		local myToken = leaveToken
		task.delay(0.2, function()
			if myToken == leaveToken and not isHovering and not scrubbing then
				if (Theme.Settings.notchMode or "HoverExpand") == "HoverExpand" then
					applyNotchState(false, true)
				end
			end
		end)
	end)

	compact.MouseButton1Click:Connect(function()
		if callbacks and callbacks.onExpandMain then
			callbacks.onExpandMain()
		end
	end)

	Player.on("track", function(track)
		if track then
			cTitle.Text = track.title or "Playing"
			eTitle.Text = track.title or "Unknown"
			eArtist.Text = track.artist or ""
			eArtNote.Visible = false
			cProgBg.Visible = true
			Player.loadThumb(track.id, track.thumbnail, cArt)
			Player.loadThumb(track.id, track.thumbnail, eArt)
			if not isExpanded then
				applyNotchState(false, true)
			end
		end
	end)

	Player.on("time", function(pos, dur)
		local ratio = (dur and dur > 0) and math.clamp(pos / dur, 0, 1) or 0
		cProgFill.Size = UDim2.new(ratio, 0, 1, 0)
		if not scrubbing then
			eSeekFill.Size = UDim2.new(ratio, 0, 1, 0)
		end
		eTimer.Text = string.format("%s / %s", Player.formatTime(pos), Player.formatTime(dur))
	end)

	Player.on("state", function()
		cEq.Visible = Player.isPlaying == true
		Icons.apply(ePlayIcon, Player.isPlaying and "pause" or "play", Theme.Colors.TextPrimary)
		if Player.currentTrack then
			eLikeIcon.ImageColor3 = Player.isLiked(Player.currentTrack.id)
				and Theme.Colors.AccentRed
				or Theme.Colors.TextMuted
		end
	end)

	return {
		frame = root,
		setMainMinimized = function(min)
			isMainMinimized = min
			applyNotchState(isHovering, false)
		end,
		applyEdgePosition = applyEdgePosition,
		applyTheme = function()
			cProgFill.BackgroundColor3 = Theme.Colors.ProgressRed
			eSeekFill.BackgroundColor3 = Theme.Colors.ProgressRed
			stroke.Color = Theme.Colors.Divider
			stroke.Transparency = math.clamp((Theme.Settings.strokeTransparency or 0.84), 0.5, 0.96)
			cTitle.TextColor3 = Theme.Colors.TextPrimary
			eTitle.TextColor3 = Theme.Colors.TextPrimary
			eArtist.TextColor3 = Theme.Colors.TextSecondary
			Theme.applyFont(cTitle, "Medium")
			Theme.applyFont(eTitle, "Bold")
			Theme.applyFont(eArtist, "Regular")
			applyNotchState(isHovering, true)
		end,
	}
end

return Notch
