local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local Theme = require("ui/theme")
local Icons = require("ui/icons")
local Components = require("ui/components")
local Player = require("core/player")

local PlayerBar = {}

function PlayerBar.create(parent, callbacks)
	local bar = Instance.new("Frame")
	bar.Name = "BottomPlayerBar"
	bar.AnchorPoint = Vector2.new(0, 1)
	bar.Position = UDim2.fromScale(0, 1)
	bar.Size = UDim2.new(1, 0, 0, Theme.Layout.PlayerBarHeight)
	bar.BackgroundColor3 = Theme.Colors.BgElevated
	bar.BorderSizePixel = 0
	bar.ZIndex = 30
	bar.Parent = parent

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
	progFill.BackgroundColor3 = Theme.Colors.AccentRed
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

	local timeTip = Instance.new("TextLabel")
	timeTip.AnchorPoint = Vector2.new(0.5, 1)
	timeTip.Position = UDim2.new(0.5, 0, 0, -6)
	timeTip.Size = UDim2.fromOffset(48, 20)
	timeTip.BackgroundColor3 = Theme.Colors.BgPrimary
	Theme.applyFont(timeTip, "Medium")
	timeTip.TextSize = 11
	timeTip.TextColor3 = Theme.Colors.TextPrimary
	timeTip.Visible = false
	timeTip.Parent = knob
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
		TweenService:Create(progTrack, Theme.Tweens.Fast, { Size = UDim2.new(1, 0, 0, 5) }):Play()
		knob.Visible = true
	end)
	progHit.MouseLeave:Connect(function()
		if not scrubbing then
			TweenService:Create(progTrack, Theme.Tweens.Fast, { Size = UDim2.new(1, 0, 0, 2) }):Play()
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
	UserInputService.InputChanged:Connect(function(input)
		if scrubbing and input.UserInputType == Enum.UserInputType.MouseMovement then
			seekFromX(input.Position.X)
		end
	end)
	UserInputService.InputEnded:Connect(function(input)
		if scrubbing and input.UserInputType == Enum.UserInputType.MouseButton1 then
			scrubbing = false
			timeTip.Visible = false
			knob.Visible = false
			TweenService:Create(progTrack, Theme.Tweens.Fast, { Size = UDim2.new(1, 0, 0, 2) }):Play()
			Player.seek(seekFromX(input.Position.X))
		end
	end)

	-- Left Controls: Prev, Play/Pause, Next, Time
	local left = Instance.new("Frame")
	left.Size = UDim2.new(0.28, 0, 1, 0)
	left.BackgroundTransparency = 1
	left.Parent = bar
	Components.padding(left, 0, 0, 0, 14)
	Components.listLayout(left, Enum.FillDirection.Horizontal, 6, Enum.HorizontalAlignment.Left, Enum.VerticalAlignment.Center)

	Components.iconButton(left, "skip_prev", 36, 20, function()
		Player.prev()
	end)
	local playBtn, playIcon = Components.iconButton(left, "play", 42, 26, function()
		Player.togglePlay()
	end)
	Components.iconButton(left, "skip_next", 36, 20, function()
		Player.next()
	end)

	local timeLbl = Instance.new("TextLabel")
	timeLbl.Size = UDim2.fromOffset(92, 20)
	timeLbl.BackgroundTransparency = 1
	Theme.applyFont(timeLbl, "Regular")
	timeLbl.TextSize = 12
	timeLbl.TextColor3 = Theme.Colors.TextSecondary
	timeLbl.TextXAlignment = Enum.TextXAlignment.Left
	timeLbl.Text = "0:00 / 0:00"
	timeLbl.Parent = left

	-- Center: Mini-thumb + Title/Artist + Like/Dislike/More
	local center = Instance.new("Frame")
	center.AnchorPoint = Vector2.new(0.5, 0.5)
	center.Position = UDim2.fromScale(0.5, 0.5)
	center.Size = UDim2.new(0.42, 0, 1, 0)
	center.BackgroundTransparency = 1
	center.Parent = bar

	local miniThumb = Instance.new("ImageLabel")
	miniThumb.AnchorPoint = Vector2.new(0, 0.5)
	miniThumb.Position = UDim2.new(0, 0, 0.5, 0)
	miniThumb.Size = UDim2.fromOffset(Theme.Layout.MiniThumbSize, Theme.Layout.MiniThumbSize)
	miniThumb.BackgroundColor3 = Theme.Colors.BgSkeleton
	miniThumb.ScaleType = Enum.ScaleType.Crop
	miniThumb.Parent = center
	Components.corner(miniThumb, Theme.Radii.MiniThumb)

	local trackTitle = Instance.new("TextLabel")
	trackTitle.Position = UDim2.fromOffset(56, 16)
	trackTitle.Size = UDim2.new(1, -172, 0, 20)
	trackTitle.BackgroundTransparency = 1
	Theme.applyFont(trackTitle, "Medium")
	trackTitle.TextSize = 14
	trackTitle.TextColor3 = Theme.Colors.TextPrimary
	trackTitle.TextXAlignment = Enum.TextXAlignment.Left
	trackTitle.TextTruncate = Enum.TextTruncate.AtEnd
	trackTitle.Text = "Not playing"
	trackTitle.Parent = center

	local trackArtist = Instance.new("TextLabel")
	trackArtist.Position = UDim2.fromOffset(56, 36)
	trackArtist.Size = UDim2.new(1, -172, 0, 18)
	trackArtist.BackgroundTransparency = 1
	Theme.applyFont(trackArtist, "Regular")
	trackArtist.TextSize = 13
	trackArtist.TextColor3 = Theme.Colors.TextSecondary
	trackArtist.TextXAlignment = Enum.TextXAlignment.Left
	trackArtist.TextTruncate = Enum.TextTruncate.AtEnd
	trackArtist.Text = "Select a song to play"
	trackArtist.Parent = center

	local actions = Instance.new("Frame")
	actions.AnchorPoint = Vector2.new(1, 0.5)
	actions.Position = UDim2.new(1, 0, 0.5, 0)
	actions.Size = UDim2.fromOffset(108, 36)
	actions.BackgroundTransparency = 1
	actions.Parent = center
	Components.listLayout(actions, Enum.FillDirection.Horizontal, 2)

	local _, dislikeIcon = Components.iconButton(actions, "thumb_down", 34, 18, function()
		if Player.currentTrack then
			Player.toggleDislike(Player.currentTrack)
		end
	end)
	local _, likeIcon = Components.iconButton(actions, "thumb_up", 34, 18, function()
		if Player.currentTrack then
			Player.toggleLike(Player.currentTrack)
		end
	end)
	Components.iconButton(actions, "more_vert", 34, 18, function()
		if Player.currentTrack and callbacks.onMore then
			callbacks.onMore(Player.currentTrack, bar)
		end
	end)

	-- Right: Volume + Mute + Repeat + Shuffle + Cache badge + Expand chevron
	local right = Instance.new("Frame")
	right.AnchorPoint = Vector2.new(1, 0)
	right.Position = UDim2.fromScale(1, 0)
	right.Size = UDim2.new(0.28, 0, 1, 0)
	right.BackgroundTransparency = 1
	right.Parent = bar
	Components.padding(right, 0, 14, 0, 0)
	Components.listLayout(right, Enum.FillDirection.Horizontal, 4, Enum.HorizontalAlignment.Right, Enum.VerticalAlignment.Center)

	-- Volume slider
	local volWrap = Instance.new("TextButton")
	volWrap.Size = UDim2.fromOffset(64, 24)
	volWrap.BackgroundTransparency = 1
	volWrap.Text = ""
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

	volWrap.MouseButton1Down:Connect(function(x)
		local ratio = math.clamp((x - volTrack.AbsolutePosition.X) / math.max(1, volTrack.AbsoluteSize.X), 0, 1)
		Player.setVolume(ratio)
	end)

	local _, muteIcon = Components.iconButton(right, "volume_high", 32, 18, function()
		Player.toggleMute()
	end)
	local _, repIcon = Components.iconButton(right, "repeat", 32, 18, function()
		Player.cycleRepeat()
	end)
	local _, shufIcon = Components.iconButton(right, "shuffle", 32, 18, function()
		Player.toggleShuffle()
	end)
	local _, cacheIcon = Components.iconButton(right, "download", 30, 16, function()
		if Player.currentTrack then
			Player.downloadTrack(Player.currentTrack)
		end
	end)
	local _, expandIcon = Components.iconButton(right, "keyboard_arrow_up", 34, 20, function()
		if callbacks.onToggleNowPlaying then
			callbacks.onToggleNowPlaying()
		end
	end)
	expandIcon.Rotation = 180

	Player.on("track", function(track)
		if track then
			trackTitle.Text = track.title or "Unknown"
			trackArtist.Text = track.artist or ""
			Player.loadThumb(track.id, track.thumbnail, miniThumb)
		end
	end)

	Player.on("time", function(pos, dur)
		if not scrubbing then
			local ratio = (dur and dur > 0) and math.clamp(pos / dur, 0, 1) or 0
			progFill.Size = UDim2.new(ratio, 0, 1, 0)
		end
		timeLbl.Text = string.format("%s / %s", Player.formatTime(pos), Player.formatTime(dur))
	end)

	Player.on("state", function()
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
			likeIcon.ImageColor3 = Player.isLiked(Player.currentTrack.id) and Theme.Colors.TextPrimary or Theme.Colors.TextMuted
			dislikeIcon.ImageColor3 = Player.isDisliked(Player.currentTrack.id) and Theme.Colors.TextPrimary or Theme.Colors.TextMuted
			local dl = Player.isDownloaded(Player.currentTrack.id)
			Icons.apply(cacheIcon, dl and "check" or "download", dl and Theme.Colors.AccentRed or Theme.Colors.TextMuted)
		end
	end)

	return {
		frame = bar,
		setExpanded = function(open)
			TweenService:Create(expandIcon, Theme.Tweens.Fast, {
				Rotation = open and 0 or 180,
			}):Play()
		end,
	}
end

return PlayerBar
