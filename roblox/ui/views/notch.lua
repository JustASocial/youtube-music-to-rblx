local UserInputService = game:GetService("UserInputService")
local GuiService = game:GetService("GuiService")

local Theme = require("ui/theme")
local Icons = require("ui/icons")
local Components = require("ui/components")
local Player = require("core/player")

local Notch = {}

local TOP_BLEED = 16
local SIDE_BLEED = 16
local SHOULDER_SIZE = 18
local COMPACT_IDLE_W = 220
local COMPACT_PLAY_W = 292
local COMPACT_H = 42
local TOP_NOTCH_Y = 0
local SIDE_COMPACT_W = 54
local SIDE_COMPACT_H = 148
local EXPANDED_W = 428
local EXPANDED_H = 168
local SIDE_EXPANDED_W = 396
local SIDE_EXPANDED_H = 176
local NOTCH_BG = Color3.fromRGB(12, 12, 12)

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

	local body = Instance.new("Frame")
	body.Position = UDim2.fromOffset(0, TOP_BLEED)
	body.Size = UDim2.new(1, 0, 1, -TOP_BLEED)
	body.BackgroundTransparency = 1
	body.ZIndex = 91
	body.Parent = pill

	-- Horizontal Compact Pill (Top / Bottom)
	local compactH = Instance.new("TextButton")
	compactH.Size = UDim2.fromScale(1, 1)
	compactH.BackgroundTransparency = 1
	compactH.Text = ""
	compactH.AutoButtonColor = false
	compactH.ZIndex = 92
	compactH.Parent = body

	local cArt = Instance.new("ImageLabel")
	cArt.AnchorPoint = Vector2.new(0, 0.5)
	cArt.Position = UDim2.new(0, 12, 0.54, 0)
	cArt.Size = UDim2.fromOffset(20, 20)
	cArt.BackgroundColor3 = Theme.Colors.BgCard
	cArt.ScaleType = Enum.ScaleType.Crop
	cArt.ZIndex = 93
	cArt.Parent = compactH
	Components.corner(cArt, Theme.Radii.Pill)
	Icons.apply(cArt, "logo", nil, true)

	local cTitle = Components.label(compactH, "YTMusic", 12, "Medium", Theme.Colors.TextPrimary)
	cTitle.AnchorPoint = Vector2.new(0, 0.5)
	cTitle.Position = UDim2.new(0, 38, 0.54, 0)
	cTitle.Size = UDim2.new(1, -68, 0, 18)
	cTitle.ZIndex = 93

	local cEq = Components.equalizer(compactH, 14, Theme.Colors.AccentRed)
	cEq.AnchorPoint = Vector2.new(1, 0.5)
	cEq.Position = UDim2.new(1, -12, 0.5, 0)
	cEq.ZIndex = 93
	cEq.Visible = false

	-- Vertical Compact Tab (Left / Right)
	local compactV = Instance.new("TextButton")
	compactV.Size = UDim2.fromScale(1, 1)
	compactV.BackgroundTransparency = 1
	compactV.Text = ""
	compactV.AutoButtonColor = false
	compactV.Visible = false
	compactV.ZIndex = 92
	compactV.Parent = body

	local vLogo = Instance.new("ImageLabel")
	vLogo.AnchorPoint = Vector2.new(0.5, 0)
	vLogo.Position = UDim2.new(0.5, 0, 0, 14)
	vLogo.Size = UDim2.fromOffset(24, 24)
	vLogo.BackgroundTransparency = 1
	vLogo.ZIndex = 93
	vLogo.Parent = compactV
	Icons.apply(vLogo, "logo", nil, true)

	local vArt = Instance.new("ImageLabel")
	vArt.AnchorPoint = Vector2.new(0.5, 0.5)
	vArt.Position = UDim2.fromScale(0.5, 0.52)
	vArt.Size = UDim2.fromOffset(30, 30)
	vArt.BackgroundColor3 = Theme.Colors.BgCard
	vArt.ScaleType = Enum.ScaleType.Crop
	vArt.ZIndex = 93
	vArt.Parent = compactV
	Components.corner(vArt, Theme.Radii.MiniThumb)

	local vEq = Components.equalizer(compactV, 16, Theme.Colors.AccentRed)
	vEq.AnchorPoint = Vector2.new(0.5, 1)
	vEq.Position = UDim2.new(0.5, 0, 1, -14)
	vEq.ZIndex = 93
	vEq.Visible = false

	-- Expanded Mini-Player
	local expanded = Instance.new("Frame")
	expanded.Size = UDim2.fromScale(1, 1)
	expanded.BackgroundTransparency = 1
	expanded.Visible = false
	expanded.ZIndex = 92
	expanded.Parent = body
	Components.padding(expanded, 10, 14, 10, 14)

	local eArtBtn = Instance.new("TextButton")
	eArtBtn.Size = UDim2.fromOffset(56, 56)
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
	eArtNote.Size = UDim2.fromOffset(24, 24)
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
	eTitle.Position = UDim2.fromOffset(68, 2)
	eTitle.Size = UDim2.new(1, -142, 0, 20)
	eTitle.ZIndex = 93

	local eArtist = Components.label(expanded, "Click to open player", 12, "Regular", Theme.Colors.TextSecondary)
	eArtist.Position = UDim2.fromOffset(68, 22)
	eArtist.Size = UDim2.new(1, -142, 0, 16)
	eArtist.ZIndex = 93

	local eTopRight = Instance.new("Frame")
	eTopRight.AnchorPoint = Vector2.new(1, 0)
	eTopRight.Position = UDim2.fromScale(1, 0)
	eTopRight.Size = UDim2.fromOffset(70, 32)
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

	-- Transport + Volume Slider Row
	local eControls = Instance.new("Frame")
	eControls.Position = UDim2.fromOffset(68, 40)
	eControls.Size = UDim2.fromOffset(102, 28)
	eControls.BackgroundTransparency = 1
	eControls.ZIndex = 93
	eControls.Parent = expanded
	Components.listLayout(eControls, Enum.FillDirection.Horizontal, 2, Enum.HorizontalAlignment.Left, Enum.VerticalAlignment.Center)

	local pBtn = Components.iconButton(eControls, "skip_prev", 26, 17, function()
		Player.prev()
	end)
	pBtn.ZIndex = 94
	local plBtn, ePlayIcon = Components.iconButton(eControls, "play", 30, 20, function()
		Player.togglePlay()
	end)
	plBtn.ZIndex = 94
	local nBtn = Components.iconButton(eControls, "skip_next", 26, 17, function()
		Player.next()
	end)
	nBtn.ZIndex = 94

	-- Sleek Volume Slider with Knob & Percentage
	local eVolWrap = Instance.new("TextButton")
	eVolWrap.Position = UDim2.fromOffset(174, 41)
	eVolWrap.Size = UDim2.new(1, -252, 0, 26)
	eVolWrap.BackgroundTransparency = 1
	eVolWrap.Text = ""
	eVolWrap.ZIndex = 94
	eVolWrap.Parent = expanded

	local eVolIconBtn, eVolIcon = Components.iconButton(eVolWrap, "volume_high", 22, 15, function()
		Player.toggleMute()
	end)
	eVolIconBtn.Position = UDim2.fromOffset(0, 2)
	eVolIconBtn.ZIndex = 95

	local eVolTrack = Instance.new("Frame")
	eVolTrack.AnchorPoint = Vector2.new(0, 0.5)
	eVolTrack.Position = UDim2.new(0, 26, 0.5, 0)
	eVolTrack.Size = UDim2.new(1, -58, 0, 4)
	eVolTrack.BackgroundColor3 = Theme.Colors.Divider
	eVolTrack.BackgroundTransparency = 0.72
	eVolTrack.ZIndex = 94
	eVolTrack.Parent = eVolWrap
	Components.corner(eVolTrack, Theme.Radii.Pill)

	local eVolFill = Instance.new("Frame")
	eVolFill.Size = UDim2.new(Player.data.settings.volume or 0.75, 0, 1, 0)
	eVolFill.BackgroundColor3 = Theme.Colors.AccentRed
	eVolFill.ZIndex = 95
	eVolFill.Parent = eVolTrack
	Components.corner(eVolFill, Theme.Radii.Pill)

	local eVolKnob = Instance.new("Frame")
	eVolKnob.AnchorPoint = Vector2.new(0.5, 0.5)
	eVolKnob.Position = UDim2.fromScale(1, 0.5)
	eVolKnob.Size = UDim2.fromOffset(10, 10)
	eVolKnob.BackgroundColor3 = Color3.new(1, 1, 1)
	eVolKnob.BorderSizePixel = 0
	eVolKnob.ZIndex = 96
	eVolKnob.Parent = eVolFill
	Components.corner(eVolKnob, Theme.Radii.Pill)

	local eVolPct = Components.label(eVolWrap, "75%", 10, "Medium", Theme.Colors.TextSecondary)
	eVolPct.AnchorPoint = Vector2.new(1, 0.5)
	eVolPct.Position = UDim2.fromScale(1, 0.5)
	eVolPct.Size = UDim2.fromOffset(28, 16)
	eVolPct.TextXAlignment = Enum.TextXAlignment.Right
	eVolPct.ZIndex = 95

	local draggingVol = false
	local function applyNotchVol(x)
		local r = math.clamp((x - eVolTrack.AbsolutePosition.X) / math.max(1, eVolTrack.AbsoluteSize.X), 0, 1)
		Player.setVolume(r)
	end
	eVolWrap.MouseEnter:Connect(function()
		Components.tween(eVolTrack, Theme.Tweens.Fast, { Size = UDim2.new(1, -58, 0, 6) })
		Components.tween(eVolKnob, Theme.Tweens.Fast, { Size = UDim2.fromOffset(12, 12) })
	end)
	eVolWrap.MouseLeave:Connect(function()
		if not draggingVol then
			Components.tween(eVolTrack, Theme.Tweens.Fast, { Size = UDim2.new(1, -58, 0, 4) })
			Components.tween(eVolKnob, Theme.Tweens.Fast, { Size = UDim2.fromOffset(10, 10) })
		end
	end)
	eVolWrap.MouseButton1Down:Connect(function(x)
		draggingVol = true
		applyNotchVol(x)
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

	local eTimer = Components.label(expanded, "0:00 / 0:00", 11, "Regular", Theme.Colors.TextSecondary)
	eTimer.AnchorPoint = Vector2.new(1, 0)
	eTimer.Position = UDim2.new(1, 0, 0, 46)
	eTimer.Size = UDim2.fromOffset(74, 16)
	eTimer.TextXAlignment = Enum.TextXAlignment.Right
	eTimer.ZIndex = 93

	-- Seekbar
	local eSeekHit = Instance.new("TextButton")
	eSeekHit.Position = UDim2.fromOffset(0, 70)
	eSeekHit.Size = UDim2.new(1, 0, 0, 14)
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

	-- Next Sound Mini-Card (with Thumbnail + Title + Artist on separate line)
	local nextCard = Instance.new("TextButton")
	nextCard.AnchorPoint = Vector2.new(0, 1)
	nextCard.Position = UDim2.fromScale(0, 1)
	nextCard.Size = UDim2.new(1, 0, 0, 44)
	nextCard.BackgroundColor3 = Theme.Colors.BgPrimary
	nextCard.BackgroundTransparency = 0.35
	nextCard.Text = ""
	nextCard.AutoButtonColor = false
	nextCard.ZIndex = 93
	nextCard.Parent = expanded
	Components.corner(nextCard, Theme.Radii.Card)
	Components.stroke(nextCard, Theme.Colors.Divider, 0.88, 1)
	Components.padding(nextCard, 6, 8, 6, 8)

	local nextThumb = Instance.new("ImageLabel")
	nextThumb.Size = UDim2.fromOffset(32, 32)
	nextThumb.BackgroundColor3 = Theme.Colors.BgCard
	nextThumb.ScaleType = Enum.ScaleType.Crop
	nextThumb.ZIndex = 94
	nextThumb.Parent = nextCard
	Components.corner(nextThumb, Theme.Radii.MiniThumb)

	local nextBadge = Components.label(nextCard, "NEXT", 9, "Bold", Theme.Colors.AccentRed)
	nextBadge.Position = UDim2.fromOffset(40, 1)
	nextBadge.Size = UDim2.fromOffset(32, 14)
	nextBadge.ZIndex = 94

	local nextTitle = Components.label(nextCard, "Auto-play related", 12, "SemiBold", Theme.Colors.TextPrimary)
	nextTitle.Position = UDim2.fromOffset(74, 0)
	nextTitle.Size = UDim2.new(1, -78, 0, 16)
	nextTitle.ZIndex = 94

	local nextArtist = Components.label(nextCard, "Queue updates automatically", 11, "Regular", Theme.Colors.TextSecondary)
	nextArtist.Position = UDim2.fromOffset(40, 17)
	nextArtist.Size = UDim2.new(1, -44, 0, 14)
	nextArtist.ZIndex = 94

	nextCard.MouseButton1Click:Connect(function()
		local nextTrack = Player.queue and Player.queue[(Player.queueIndex or 0) + 1]
		if nextTrack then
			Player.next()
		end
	end)

	local isHovering = false
	local isExpanded = false
	local isMainMinimized = false
	local hoverBlockedUntilLeave = false
	local leaveToken = 0
	local scrubbing = false

	local function getEdge()
		return (Player.data.settings and Player.data.settings.notchPosition) or "Top"
	end

	local function applyEdgePosition()
		local edge = getEdge()
		-- Keep the compact pill below Roblox's top inset, matching the game's viewport edge.
		local isTop = edge == "Top"
		shoulderL.Visible = isTop
		shoulderR.Visible = isTop
		if edge == "Bottom" then
			root.AnchorPoint = Vector2.new(0.5, 1)
			root.Position = UDim2.new(0.5, 0, 1, 0)
			pill.AnchorPoint = Vector2.new(0.5, 1)
			pill.Position = UDim2.new(0.5, 0, 1, TOP_BLEED)
			body.Position = UDim2.fromOffset(0, 0)
			body.Size = UDim2.new(1, 0, 1, -TOP_BLEED)
		elseif edge == "Left" then
			root.AnchorPoint = Vector2.new(0, 0.5)
			root.Position = UDim2.new(0, 0, 0.5, 0)
			pill.AnchorPoint = Vector2.new(0, 0.5)
			pill.Position = UDim2.new(0, -SIDE_BLEED, 0.5, 0)
			body.Position = UDim2.fromOffset(SIDE_BLEED, 0)
			body.Size = UDim2.new(1, -SIDE_BLEED, 1, 0)
		elseif edge == "Right" then
			root.AnchorPoint = Vector2.new(1, 0.5)
			root.Position = UDim2.new(1, 0, 0.5, 0)
			pill.AnchorPoint = Vector2.new(1, 0.5)
			pill.Position = UDim2.new(1, SIDE_BLEED, 0.5, 0)
			body.Position = UDim2.fromOffset(0, 0)
			body.Size = UDim2.new(1, -SIDE_BLEED, 1, 0)
		else
			root.AnchorPoint = Vector2.new(0.5, 0)
			root.Position = UDim2.new(0.5, 0, 0, TOP_NOTCH_Y)
			pill.AnchorPoint = Vector2.new(0.5, 0)
			pill.Position = UDim2.new(0.5, 0, 0, -TOP_BLEED)
			body.Position = UDim2.fromOffset(0, TOP_BLEED)
			body.Size = UDim2.new(1, 0, 1, -TOP_BLEED)
		end
	end

	local function applyNotchState(wantExpanded, animate)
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
		local edge = getEdge()
		local isSide = (edge == "Left" or edge == "Right")

		local targetRootSize, targetPillSize, targetCorner
		if isSide then
			local w = wantExpanded and SIDE_EXPANDED_W or SIDE_COMPACT_W
			local h = wantExpanded and SIDE_EXPANDED_H or SIDE_COMPACT_H
			targetRootSize = UDim2.fromOffset(w, h)
			targetPillSize = UDim2.fromOffset(w + SIDE_BLEED, h)
			targetCorner = wantExpanded and 20 or 18
			compactH.Visible = false
			compactV.Visible = not wantExpanded
			expanded.Visible = wantExpanded
		else
			local compactW = Player.currentTrack and COMPACT_PLAY_W or COMPACT_IDLE_W
			local w = wantExpanded and EXPANDED_W or compactW
			local h = wantExpanded and EXPANDED_H or COMPACT_H
			targetRootSize = UDim2.fromOffset(w + SHOULDER_SIZE * 2, h)
			targetPillSize = UDim2.fromOffset(w, h + TOP_BLEED)
			targetCorner = wantExpanded and 22 or 18
			compactV.Visible = false
			compactH.Visible = not wantExpanded
			expanded.Visible = wantExpanded

			local leftPos = UDim2.new(0.5, -(w / 2) + 2, 0, 0)
			local rightPos = UDim2.new(0.5, (w / 2) - 2, 0, 0)
			if animate == false then
				shoulderL.Position = leftPos
				shoulderR.Position = rightPos
			else
				local twInfo = wantExpanded and Theme.Tweens.Plasticine or Theme.Tweens.PlasticineIn
				Components.tween(shoulderL, twInfo, { Position = leftPos })
				Components.tween(shoulderR, twInfo, { Position = rightPos })
			end
		end

		if animate == false then
			root.Size = targetRootSize
			pill.Size = targetPillSize
			corner.CornerRadius = UDim.new(0, targetCorner)
		else
			local twInfo = wantExpanded and Theme.Tweens.Plasticine or Theme.Tweens.PlasticineIn
			Components.tween(root, twInfo, { Size = targetRootSize })
			Components.tween(pill, twInfo, { Size = targetPillSize })
			Components.tween(corner, twInfo, { CornerRadius = UDim.new(0, targetCorner) })
		end
	end

	applyEdgePosition()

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

	local function isMouseInsideNotch()
		local m = UserInputService:GetMouseLocation() - GuiService:GetGuiInset()
		local p = root.AbsolutePosition
		local s = root.AbsoluteSize
		return m.X >= p.X - 6 and m.X <= p.X + s.X + 6 and m.Y >= p.Y - 6 and m.Y <= p.Y + s.Y + 6
	end

	local function onHoverEnter()
		if hoverBlockedUntilLeave then
			if not isMouseInsideNotch() then
				hoverBlockedUntilLeave = false
			else
				return
			end
		end
		if (Theme.Settings.notchMode or "HoverExpand") ~= "HoverExpand" then
			return
		end
		isHovering = true
		leaveToken += 1
		if not isExpanded then
			applyNotchState(true, true)
		end
	end

	local function onHoverLeave()
		hoverBlockedUntilLeave = false
		if (Theme.Settings.notchMode or "HoverExpand") ~= "HoverExpand" then
			return
		end
		leaveToken += 1
		local token = leaveToken
		task.delay(0.24, function()
			if leaveToken ~= token or scrubbing or draggingVol then
				return
			end
			if isMouseInsideNotch() then
				isHovering = true
				return
			end
			isHovering = false
			applyNotchState(false, true)
		end)
	end

	for _, hitNode in ipairs({ root, pill, compactH, compactV, expanded }) do
		hitNode.MouseEnter:Connect(onHoverEnter)
		hitNode.MouseLeave:Connect(onHoverLeave)
	end
	UserInputService.InputChanged:Connect(function(inp)
		if isMainMinimized and inp.UserInputType == Enum.UserInputType.MouseMovement then
			if (Theme.Settings.notchMode or "HoverExpand") == "HoverExpand" and not isExpanded and isMouseInsideNotch() then
				hoverBlockedUntilLeave = false
				onHoverEnter()
			end
		end
	end)

	compactH.MouseButton1Click:Connect(function()
		if callbacks and callbacks.onExpandMain then
			callbacks.onExpandMain()
		end
	end)
	compactV.MouseButton1Click:Connect(function()
		if callbacks and callbacks.onExpandMain then
			callbacks.onExpandMain()
		end
	end)

	local function refreshNextAndVol()
		local nextTrack = Player.queue and Player.queue[(Player.queueIndex or 0) + 1]
		if nextTrack then
			nextTitle.Text = nextTrack.title or "Unknown"
			nextArtist.Text = nextTrack.artist or "YouTube Music"
			Player.loadThumb(nextTrack.id, nextTrack.thumbnail, nextThumb)
		else
			nextTitle.Text = "Auto-play related"
			nextArtist.Text = "Queue updates automatically"
		end

		local muted = Player.data.settings.muted
		local vol = muted and 0 or (Player.data.settings.volume or 0.75)
		eVolFill.Size = UDim2.new(vol, 0, 1, 0)
		eVolPct.Text = string.format("%d%%", math.floor(vol * 100 + 0.5))
		Icons.apply(eVolIcon, muted and "volume_mute" or "volume_high", Theme.Colors.TextPrimary)
	end

	Player.on("track", function(track)
		if track then
			cTitle.Text = track.title or "YTMusic"
			eTitle.Text = track.title or "Unknown"
			eArtist.Text = track.artist or ""
			eArtNote.Visible = false
			Player.loadThumb(track.id, track.thumbnail, eArt)
			Player.loadThumb(track.id, track.thumbnail, cArt)
			Player.loadThumb(track.id, track.thumbnail, vArt)
		end
		refreshNextAndVol()
		if isMainMinimized and not isExpanded then
			applyNotchState(false, true)
		end
	end)

	Player.on("queue", refreshNextAndVol)

	Player.on("state", function()
		Icons.apply(ePlayIcon, Player.isPlaying and "pause" or "play", Theme.Colors.TextPrimary)
		cEq.Visible = Player.isPlaying and (Theme.Settings.equalizerEnabled ~= false)
		vEq.Visible = cEq.Visible
		if Player.currentTrack then
			local liked = Player.isLiked(Player.currentTrack.id)
			Icons.apply(eLikeIcon, liked and "thumb_up_filled" or "thumb_up", liked and Theme.Colors.AccentRed or Theme.Colors.TextMuted)
		end
		refreshNextAndVol()
	end)

	Player.on("time", function(pos, dur)
		eTimer.Text = string.format("%s / %s", Player.formatTime(pos), Player.formatTime(dur))
		if not scrubbing then
			local ratio = (dur and dur > 0) and math.clamp(pos / dur, 0, 1) or 0
			eSeekFill.Size = UDim2.new(ratio, 0, 1, 0)
		end
	end)

	return {
		frame = root,
		setMainMinimized = function(min)
			isMainMinimized = min == true
			hoverBlockedUntilLeave = isMainMinimized
			isHovering = false
			applyEdgePosition()
			applyNotchState(false, false)
		end,
		applyEdgePosition = function()
			applyEdgePosition()
			applyNotchState(isExpanded, false)
		end,
		applyTheme = function()
			stroke.Color = Theme.Colors.Divider
			stroke.Transparency = math.clamp(tonumber(Theme.Settings.strokeTransparency) or 0.84, 0.5, 1)
			eSeekFill.BackgroundColor3 = Theme.Colors.ProgressRed
			eVolFill.BackgroundColor3 = Theme.Colors.AccentRed
			cTitle.TextColor3 = Theme.Colors.TextPrimary
			eTitle.TextColor3 = Theme.Colors.TextPrimary
			eArtist.TextColor3 = Theme.Colors.TextSecondary
			applyNotchState(isExpanded, false)
		end,
	}
end

return Notch
