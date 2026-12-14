local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")
local Theme = require("ui/theme")
local Icons = require("ui/icons")
local Components = require("ui/components")
local Player = require("core/player")
local Scheduler = require("core/scheduler")
local Janitor = require("core/janitor")

local PlayerBar = {}

function PlayerBar.create(parent, callbacks)
	local janitor = Janitor.new()
	local bar = Instance.new("Frame")
	bar.Name = "BottomPlayerBar"
	bar.AnchorPoint = Vector2.new(0, 1)
	bar.Position = UDim2.fromScale(0, 1)
	bar.Size = UDim2.new(1, 0, 0, Theme.Layout.PlayerBarHeight)
	bar.BackgroundColor3 = Theme.Colors.BgElevated
	bar.BorderSizePixel = 0
	bar.ZIndex = 30
	bar.Parent = parent
	bar.Destroying:Connect(function() janitor:cleanup() end)
	local barCorner = Components.corner(bar, Theme.Radii.Window)

	-- Square top skirt keeps the bar's top edge flat while bottom corners follow Window radius.
	local topSkirt = Instance.new("Frame")
	topSkirt.Position = UDim2.fromScale(0, 0)
	topSkirt.Size = UDim2.new(1, 0, 0, 22)
	topSkirt.BackgroundColor3 = Theme.Colors.BgElevated
	topSkirt.BorderSizePixel = 0
	topSkirt.ZIndex = 29
	topSkirt.Parent = bar

	-- Top-edge interactive Progress Bar
	local progHit = Instance.new("TextButton")
	progHit.Position = UDim2.fromOffset(0, -10)
	progHit.Size = UDim2.new(1, 0, 0, 20)
	progHit.BackgroundTransparency = 1
	progHit.Text = ""
	progHit.ZIndex = 35
	progHit.Parent = bar

	local progTrack = Instance.new("Frame")
	progTrack.AnchorPoint = Vector2.new(0, 0.5)
	progTrack.Position = UDim2.fromScale(0, 0.5)
	progTrack.Size = UDim2.new(1, 0, 0, 2)
	progTrack.BackgroundColor3 = Color3.new(1, 1, 1)
	progTrack.BackgroundTransparency = 0.85
	progTrack.BorderSizePixel = 0
	progTrack.Parent = progHit

	local progFill = Instance.new("Frame")
	progFill.Size = UDim2.new(0, 0, 1, 0)
	progFill.BackgroundColor3 = Theme.Colors.ProgressRed
	progFill.BorderSizePixel = 0
	progFill.Parent = progTrack

	local knob = Instance.new("Frame")
	knob.AnchorPoint = Vector2.new(0.5, 0.5)
	knob.Position = UDim2.fromScale(1, 0.5)
	knob.Size = UDim2.fromOffset(12, 12)
	knob.BackgroundColor3 = Theme.Colors.ProgressRed
	knob.Visible = false
	knob.Parent = progFill
	Components.corner(knob, Theme.Radii.Pill)

	local timeTip = Components.label(knob, "0:00", 11, "Medium", Theme.Colors.TextPrimary)
	timeTip.AnchorPoint = Vector2.new(0.5, 1)
	timeTip.Position = UDim2.new(0.5, 0, 0, -6)
	timeTip.Size = UDim2.fromOffset(48, 20)
	timeTip.BackgroundColor3 = Theme.Colors.BgPrimary
	timeTip.BackgroundTransparency = 0

	local contentRow = Instance.new("Frame")
	contentRow.Name = "PlayerBarContent"
	contentRow.Position = UDim2.fromOffset(12, 0)
	contentRow.Size = UDim2.new(1, -24, 1, 0)
	contentRow.BackgroundTransparency = 1
	contentRow.ZIndex = 31
	contentRow.ClipsDescendants = true
	contentRow.Parent = bar
	local contentLayout = Instance.new("UIListLayout")
	contentLayout.FillDirection = Enum.FillDirection.Horizontal
	contentLayout.HorizontalAlignment = Enum.HorizontalAlignment.Left
	contentLayout.VerticalAlignment = Enum.VerticalAlignment.Center
	contentLayout.SortOrder = Enum.SortOrder.LayoutOrder
	contentLayout.Parent = contentRow
	pcall(function() contentLayout.HorizontalFlex = Enum.UIFlexAlignment.Fill end)
	timeTip.TextXAlignment = Enum.TextXAlignment.Center
	timeTip.Visible = false
	Components.corner(timeTip, Theme.Radii.MiniThumb)

	local scrubbing = false
	local function seekFromX(x)
		local absPos = progTrack.AbsolutePosition.X
		local absSize = math.max(1, progTrack.AbsoluteSize.X)
		local ratio = math.clamp((x - absPos) / absSize, 0, 1)
		progFill.Size = UDim2.new(ratio, 0, 1, 0)
		local targetSec = ratio * (Player.duration or 0)
		timeTip.Text = Player.formatTime(targetSec)
		return targetSec
	end

	progHit.MouseEnter:Connect(function()
		Components.tween(progTrack, Theme.Tweens.Fast, { Size = UDim2.new(1, 0, 0, 5) })
		knob.Visible = true
	end)
	progHit.MouseLeave:Connect(function()
		if not scrubbing then
			Components.tween(progTrack, Theme.Tweens.Fast, { Size = UDim2.new(1, 0, 0, 2) })
			knob.Visible = false
			timeTip.Visible = false
		end
	end)
	progHit.InputBegan:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton1 then
			scrubbing = true
			timeTip.Visible = true
			seekFromX(input.Position.X)
		end
	end)
	janitor:add(UserInputService.InputChanged:Connect(function(input)
		if scrubbing and input.UserInputType == Enum.UserInputType.MouseMovement then
			seekFromX(input.Position.X)
		end
	end))
	janitor:add(UserInputService.InputEnded:Connect(function(input)
		if scrubbing and input.UserInputType == Enum.UserInputType.MouseButton1 then
			scrubbing = false
			timeTip.Visible = false
			knob.Visible = false
			Components.tween(progTrack, Theme.Tweens.Fast, { Size = UDim2.new(1, 0, 0, 2) })
			Player.seek(seekFromX(input.Position.X))
		end
	end))

	-- Left Controls: Prev, Play/Pause (with loading ring), Next, Time
	local left = Instance.new("Frame")
	left.LayoutOrder = 1
	left.Size = UDim2.fromOffset(250, Theme.Layout.PlayerBarHeight)
	left.BackgroundTransparency = 1
	left.ClipsDescendants = true
	left.ZIndex = 31
	left.Parent = contentRow
	Components.padding(left, 0, 0, 0, 14)
	Components.listLayout(left, Enum.FillDirection.Horizontal, 4, Enum.HorizontalAlignment.Left, Enum.VerticalAlignment.Center)

	local prevBtn = Components.iconButton(left, "skip_prev", 34, 20, function()
		Player.prev()
	end)
	prevBtn.ZIndex = 32

	local playBtn, playIcon = Components.iconButton(left, "play", 42, 26, function()
		Player.togglePlay()
	end)
	playBtn.ZIndex = 32

	-- Rotating ring around Play button while buffering/downloading
	local playSpinner = Instance.new("Frame")
	playSpinner.AnchorPoint = Vector2.new(0.5, 0.5)
	playSpinner.Position = UDim2.fromScale(0.5, 0.5)
	playSpinner.Size = UDim2.fromOffset(36, 36)
	playSpinner.BackgroundTransparency = 1
	playSpinner.Visible = false
	playSpinner.ZIndex = 33
	playSpinner.Parent = playBtn
	Components.corner(playSpinner, Theme.Radii.Pill)
	local pSpStroke = Components.stroke(playSpinner, Theme.Colors.AccentRed, 0, 2.5)
	local pSpGrad = Instance.new("UIGradient")
	pSpGrad.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0),
		NumberSequenceKeypoint.new(0.6, 0.2),
		NumberSequenceKeypoint.new(1, 1),
	})
	pSpGrad.Parent = pSpStroke

	local compactMode = false
	local currentWindowWidth = parent.AbsoluteSize.X

	local nextBtn = Components.iconButton(left, "skip_next", 34, 20, function()
		Player.next()
	end)
	nextBtn.ZIndex = 32

	local timeLbl = Components.label(left, "0:00 / 0:00", 12, "Regular", Theme.Colors.TextSecondary)
	timeLbl.Size = UDim2.fromOffset(92, 20)
	timeLbl.ZIndex = 32

	local dlStatusLbl = Components.label(left, "", 11, "Medium", Theme.Colors.AccentRed)
	dlStatusLbl.Size = UDim2.fromOffset(88, 20)
	dlStatusLbl.ZIndex = 32
	dlStatusLbl.Visible = false

	-- Center: Mini-thumb + Title/Artist (clickable to expand Watch View) + Quick actions
	local center = Instance.new("Frame")
	center.LayoutOrder = 2
	center.Size = UDim2.new(1, 0, 1, 0)
	center.BackgroundTransparency = 1
	center.ClipsDescendants = true
	center.ZIndex = 31
	center.Parent = contentRow
	pcall(function()
		local flex = Instance.new("UIFlexItem")
		flex.FlexMode = Enum.UIFlexMode.Fill
		flex.Parent = center
	end)

	local infoHit = Instance.new("TextButton")
	infoHit.Size = UDim2.new(1, -110, 1, 0)
	infoHit.BackgroundTransparency = 1
	infoHit.Text = ""
	infoHit.AutoButtonColor = false
	infoHit.ClipsDescendants = true
	infoHit.ZIndex = 31
	infoHit.Parent = center
	infoHit.MouseButton1Click:Connect(function()
		if Player.currentTrack and callbacks.onToggleNowPlaying then
			callbacks.onToggleNowPlaying()
		end
	end)

	local miniThumb = Instance.new("ImageLabel")
	miniThumb.AnchorPoint = Vector2.new(0, 0.5)
	miniThumb.Position = UDim2.new(0, 0, 0.5, 0)
	miniThumb.Size = UDim2.fromOffset(Theme.Layout.MiniThumbSize, Theme.Layout.MiniThumbSize)
	miniThumb.BackgroundColor3 = Theme.Colors.BgSkeleton
	miniThumb.ScaleType = Enum.ScaleType.Crop
	miniThumb.ZIndex = 32
	miniThumb.Parent = infoHit
	Components.corner(miniThumb, Theme.Radii.MiniThumb)

	local idleNote = Instance.new("ImageLabel")
	idleNote.AnchorPoint = Vector2.new(0.5, 0.5)
	idleNote.Position = UDim2.fromScale(0.5, 0.5)
	idleNote.Size = UDim2.fromOffset(22, 22)
	idleNote.BackgroundTransparency = 1
	idleNote.ZIndex = 33
	idleNote.Parent = miniThumb
	Icons.apply(idleNote, "music_note", Theme.Colors.TextMuted)

	local trackTitle = Components.label(infoHit, "Not playing", 14, "Medium", Theme.Colors.TextPrimary)
	trackTitle.Position = UDim2.fromOffset(56, 16)
	trackTitle.Size = UDim2.new(1, -60, 0, 20)
	trackTitle.ZIndex = 32

	local trackArtist = Components.label(infoHit, "Select a song to play", 13, "Regular", Theme.Colors.TextSecondary)
	trackArtist.Position = UDim2.fromOffset(56, 36)
	trackArtist.Size = UDim2.new(1, -60, 0, 18)
	trackArtist.ZIndex = 32

	local actions = Instance.new("Frame")
	actions.AnchorPoint = Vector2.new(1, 0.5)
	actions.Position = UDim2.new(1, 0, 0.5, 0)
	actions.Size = UDim2.fromOffset(106, 36)
	actions.BackgroundTransparency = 1
	actions.ZIndex = 32
	actions.Parent = center
	Components.listLayout(actions, Enum.FillDirection.Horizontal, 2)

	local dBtn, dislikeIcon = Components.iconButton(actions, "thumb_down", 32, 18, function()
		if Player.currentTrack then
			Player.toggleDislike(Player.currentTrack)
		end
	end)
	dBtn.ZIndex = 33
	local lBtn, likeIcon = Components.iconButton(actions, "thumb_up", 32, 18, function()
		if Player.currentTrack then
			Player.toggleLike(Player.currentTrack)
		end
	end)
	lBtn.ZIndex = 33
	local mBtn = Components.iconButton(actions, "more_vert", 32, 18, function()
		if Player.currentTrack and callbacks.onMore then
			callbacks.onMore(Player.currentTrack, mBtn)
		end
	end)
	mBtn.ZIndex = 33

	-- Right: Volume slider (with mouse wheel) + Mute + Repeat + Shuffle + Download + Expand chevron
	local right = Instance.new("Frame")
	right.LayoutOrder = 3
	right.Size = UDim2.fromOffset(220, Theme.Layout.PlayerBarHeight)
	right.BackgroundTransparency = 1
	right.ClipsDescendants = true
	right.ZIndex = 31
	right.Parent = contentRow
	Components.padding(right, 0, 12, 0, 0)
	Components.listLayout(right, Enum.FillDirection.Horizontal, 2, Enum.HorizontalAlignment.Right, Enum.VerticalAlignment.Center)

	local volWrap = Instance.new("TextButton")
	volWrap.Size = UDim2.fromOffset(58, 28)
	volWrap.BackgroundTransparency = 1
	volWrap.Text = ""
	volWrap.ZIndex = 32
	volWrap.Parent = right

	local volTrack = Instance.new("Frame")
	volTrack.AnchorPoint = Vector2.new(0, 0.5)
	volTrack.Position = UDim2.fromScale(0, 0.5)
	volTrack.Size = UDim2.new(1, 0, 0, 3)
	volTrack.BackgroundColor3 = Theme.Colors.Divider
	volTrack.BackgroundTransparency = 0.75
	volTrack.Parent = volWrap
	Components.corner(volTrack, Theme.Radii.Pill)

	local volFill = Instance.new("Frame")
	volFill.Size = UDim2.new(Player.data.settings.volume or 0.75, 0, 1, 0)
	volFill.BackgroundColor3 = Theme.Colors.TextPrimary
	volFill.Parent = volTrack
	Components.corner(volFill, Theme.Radii.Pill)

	local draggingVol = false
	local hoveringVol = false
	local function applyVolFromX(x)
		local ratio = math.clamp((x - volTrack.AbsolutePosition.X) / math.max(1, volTrack.AbsoluteSize.X), 0, 1)
		Player.setVolume(ratio)
	end

	volWrap.MouseEnter:Connect(function()
		hoveringVol = true
		Components.tween(volTrack, Theme.Tweens.Fast, { Size = UDim2.new(1, 0, 0, 5) })
	end)
	volWrap.MouseLeave:Connect(function()
		hoveringVol = false
		if not draggingVol then
			Components.tween(volTrack, Theme.Tweens.Fast, { Size = UDim2.new(1, 0, 0, 3) })
		end
	end)
	volWrap.InputBegan:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton1 then
			draggingVol = true
			applyVolFromX(input.Position.X)
		elseif input.UserInputType == Enum.UserInputType.MouseWheel then
			local cur = Player.data.settings.muted and 0 or (Player.data.settings.volume or 0.75)
			Player.setVolume(cur + input.Position.Z * 0.06)
		end
	end)
	janitor:add(UserInputService.InputChanged:Connect(function(input)
		if draggingVol and input.UserInputType == Enum.UserInputType.MouseMovement then
			applyVolFromX(input.Position.X)
		elseif hoveringVol and input.UserInputType == Enum.UserInputType.MouseWheel then
			local cur = Player.data.settings.muted and 0 or (Player.data.settings.volume or 0.75)
			Player.setVolume(cur + input.Position.Z * 0.06)
		end
	end))
	janitor:add(UserInputService.InputEnded:Connect(function(input)
		if draggingVol and input.UserInputType == Enum.UserInputType.MouseButton1 then
			draggingVol = false
			Components.tween(volTrack, Theme.Tweens.Fast, { Size = UDim2.new(1, 0, 0, 3) })
		end
	end))

	local muteBtn, muteIcon = Components.iconButton(right, "volume_high", 30, 18, function()
		Player.toggleMute()
	end)
	local repBtn, repIcon = Components.iconButton(right, "repeat", 30, 18, function()
		Player.cycleRepeat()
	end)
	local shuffleBtn, shufIcon = Components.iconButton(right, "shuffle", 30, 18, function()
		Player.toggleShuffle()
	end)
	local cacheBtn, cacheIcon = Components.iconButton(right, "download", 30, 17, function()
		if Player.currentTrack then
			Player.downloadTrack(Player.currentTrack)
		end
	end)
	local expandBtn, expandIcon = Components.iconButton(right, "keyboard_arrow_up", 32, 20, function()
		if callbacks.onToggleNowPlaying then
			callbacks.onToggleNowPlaying()
		end
	end)
	-- Closed state points UP (expand), Open state points DOWN (collapse)
	expandIcon.Rotation = 0

	Player.on("track", function(track)
		if track then
			idleNote.Visible = false
			trackTitle.Text = track.title or "Unknown"
			trackArtist.Text = track.artist or ""
			Player.loadThumb(track.id, track.thumbnail, miniThumb)
		end
	end)

	local lastTimerSecond, lastDurationSecond = -1, -1
	Player.on("time", function(pos, dur, second)
		if not scrubbing then
			local ratio = (dur and dur > 0) and math.clamp(pos / dur, 0, 1) or 0
			progFill.Size = UDim2.new(ratio, 0, 1, 0)
		end
		local currentSecond = second or math.floor(pos or 0)
		local durationSecond = math.floor(dur or 0)
		if currentSecond ~= lastTimerSecond or durationSecond ~= lastDurationSecond then
			lastTimerSecond, lastDurationSecond = currentSecond, durationSecond
			timeLbl.Text = string.format("%s / %s", Player.formatTime(currentSecond), Player.formatTime(durationSecond))
		end
	end)

	local function refreshState()
		Icons.apply(playIcon, Player.isPlaying and "pause" or "play", Theme.Colors.TextPrimary)
		local muted = Player.data.settings.muted
		Icons.apply(muteIcon, muted and "volume_mute" or "volume_high", Theme.Colors.TextPrimary)
		volFill.Size = UDim2.new(muted and 0 or (Player.data.settings.volume or 0.75), 0, 1, 0)

		local rep = Player.data.settings.repeatMode
		Icons.apply(
			repIcon,
			rep == "one" and "repeat_one" or "repeat",
			rep == "off" and Theme.Colors.TextMuted or Theme.Colors.TextPrimary
		)
		shufIcon.ImageColor3 = Player.data.settings.shuffle and Theme.Colors.TextPrimary or Theme.Colors.TextMuted

		if Player.currentTrack then
			local liked = Player.isLiked(Player.currentTrack.id)
			Icons.apply(likeIcon, liked and "thumb_up_filled" or "thumb_up", liked and Theme.Colors.AccentRed or Theme.Colors.TextMuted)
			dislikeIcon.ImageColor3 = Player.isDisliked(Player.currentTrack.id) and Theme.Colors.TextPrimary or Theme.Colors.TextMuted
			local dl = Player.isDownloaded(Player.currentTrack.id)
			Icons.apply(cacheIcon, dl and "check" or "download", dl and Theme.Colors.AccentRed or Theme.Colors.TextMuted)
		end
	end

	Player.on("download", function(info)
		if not info or info.state == "ready" or info.state == "error" then
			dlStatusLbl.Visible = false
			playSpinner.Visible = false
			Scheduler.remove("player-bar-spinner")
			return
		end
		dlStatusLbl.Visible = currentWindowWidth > 1100
		playSpinner.Visible = true
		Scheduler.add("player-bar-spinner", function(dt)
			if not bar.Parent or not bar.Visible or not playSpinner.Visible then return false end
			pSpGrad.Rotation = (pSpGrad.Rotation + dt * 300) % 360
			return true
		end, 1 / 20)
		if info.state == "queued" then
			dlStatusLbl.Text = "• Queued"
		elseif info.state == "downloading" then
			dlStatusLbl.Text = string.format("• %d%%", math.floor((info.pct or 0) * 100))
		elseif info.state == "transcoding" then
			dlStatusLbl.Text = "• Loading"
		end
	end)

	Player.on("state", refreshState)

	local function applyResponsive(windowWidth)
		currentWindowWidth = windowWidth
		compactMode = windowWidth < 780
		local medium = windowWidth >= 780 and windowWidth <= 1100
		local leftWidth = compactMode and 208 or (medium and 250 or 320)
		local rightWidth = compactMode and 164 or (medium and 236 or 270)
		left.Size = UDim2.fromOffset(leftWidth, Theme.Layout.PlayerBarHeight)
		right.Size = UDim2.fromOffset(rightWidth, Theme.Layout.PlayerBarHeight)
		center.Size = UDim2.new(1, -leftWidth - rightWidth, 1, 0)
		volWrap.Visible = not compactMode
		dlStatusLbl.Visible = windowWidth > 1100 and Player.downloadingTrackId ~= nil
		for _, button in ipairs({ muteBtn, repBtn, shuffleBtn, cacheBtn, expandBtn }) do
			button.Size = UDim2.fromOffset(compactMode and 28 or 30, 32)
		end
		timeLbl.Size = UDim2.fromOffset(compactMode and 72 or 92, 20)
	end
	contentRow:GetPropertyChangedSignal("AbsoluteSize"):Connect(function()
		applyResponsive(parent.AbsoluteSize.X)
	end)
	applyResponsive(parent.AbsoluteSize.X)

	return {
		frame = bar,
		applyResponsive = applyResponsive,
		setExpanded = function(open)
			Components.tween(expandIcon, Theme.Tweens.Fast, {
				Rotation = open and 180 or 0,
			})
		end,
		applyTheme = function()
			bar.BackgroundColor3 = Theme.Colors.BgElevated
			topSkirt.BackgroundColor3 = Theme.Colors.BgElevated
			barCorner.CornerRadius = Theme.Radii.Window
			progFill.BackgroundColor3 = Theme.Colors.ProgressRed
			knob.BackgroundColor3 = Theme.Colors.ProgressRed
			trackTitle.TextColor3 = Theme.Colors.TextPrimary
			trackArtist.TextColor3 = Theme.Colors.TextSecondary
			Theme.applyFont(trackTitle, "Medium")
			Theme.applyFont(trackArtist, "Regular")
			Theme.applyFont(timeLbl, "Regular")
			refreshState()
		end,
	}
end

return PlayerBar
