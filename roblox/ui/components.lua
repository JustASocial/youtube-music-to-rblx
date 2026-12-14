local TweenService = game:GetService("TweenService")
local RunService = game:GetService("RunService")

local Theme = require("ui/theme")
local Icons = require("ui/icons")

local Components = {}

-- Weak-keyed tween table cancels superseded animations before starting new ones.
local activeTweens = setmetatable({}, { __mode = "k" })

function Components.tween(inst, info, props)
	local old = activeTweens[inst]
	if old then
		pcall(function()
			old:Cancel()
		end)
	end
	local tw = TweenService:Create(inst, info or Theme.Tweens.Fast, props)
	activeTweens[inst] = tw
	tw:Play()
	return tw
end

function Components.enableHorizontalWheel(scrollFrame)
	if not scrollFrame or not scrollFrame:IsA("ScrollingFrame") then
		return
	end
	scrollFrame.MouseWheelForward:Connect(function()
		local target = math.max(0, scrollFrame.CanvasPosition.X - 180)
		Components.tween(scrollFrame, Theme.Tweens.Fast, {
			CanvasPosition = Vector2.new(target, scrollFrame.CanvasPosition.Y),
		})
	end)
	scrollFrame.MouseWheelBackward:Connect(function()
		local maxX = math.max(0, scrollFrame.AbsoluteCanvasSize.X - scrollFrame.AbsoluteWindowSize.X)
		local target = math.min(maxX, scrollFrame.CanvasPosition.X + 180)
		Components.tween(scrollFrame, Theme.Tweens.Fast, {
			CanvasPosition = Vector2.new(target, scrollFrame.CanvasPosition.Y),
		})
	end)
end

function Components.corner(parent, radius)
	local c = Instance.new("UICorner")
	c.CornerRadius = radius or Theme.Radii.Card
	c.Parent = parent
	return c
end

function Components.stroke(parent, color, transparency, thickness)
	local s = Instance.new("UIStroke")
	s.Color = color or Theme.Colors.Divider
	s.Transparency = transparency or 0.88
	s.Thickness = thickness or 1
	s.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	s.Parent = parent
	return s
end

function Components.padding(parent, top, right, bottom, left)
	local p = Instance.new("UIPadding")
	p.PaddingTop = UDim.new(0, top or 0)
	p.PaddingRight = UDim.new(0, right or top or 0)
	p.PaddingBottom = UDim.new(0, bottom or top or 0)
	p.PaddingLeft = UDim.new(0, left or right or top or 0)
	p.Parent = parent
	return p
end

function Components.listLayout(parent, direction, paddingPx, hAlign, vAlign)
	local l = Instance.new("UIListLayout")
	l.FillDirection = direction or Enum.FillDirection.Vertical
	l.SortOrder = Enum.SortOrder.LayoutOrder
	l.Padding = UDim.new(0, paddingPx or 0)
	if hAlign then
		l.HorizontalAlignment = hAlign
	end
	if vAlign then
		l.VerticalAlignment = vAlign
	end
	l.Parent = parent
	return l
end

function Components.label(parent, text, sizePx, weightName, color)
	local l = Instance.new("TextLabel")
	l.BackgroundTransparency = 1
	l.Text = text or ""
	l.TextSize = sizePx or 14
	l.TextColor3 = color or Theme.Colors.TextPrimary
	l.TextXAlignment = Enum.TextXAlignment.Left
	l.TextTruncate = Enum.TextTruncate.AtEnd
	l.TextScaled = false
	Theme.applyFont(l, weightName or "Regular")
	l.Parent = parent
	return l
end

function Components.iconButton(parent, iconName, sizePx, iconSizePx, onClick, iconColor)
	local btn = Instance.new("TextButton")
	btn.Size = UDim2.fromOffset(sizePx or 36, sizePx or 36)
	btn.BackgroundColor3 = Theme.Colors.SurfaceHover
	btn.BackgroundTransparency = 1
	btn.Text = ""
	btn.AutoButtonColor = false
	btn.Parent = parent
	Components.corner(btn, Theme.Radii.Pill)

	local img = Instance.new("ImageLabel")
	img.Name = "Icon"
	img.AnchorPoint = Vector2.new(0.5, 0.5)
	img.Position = UDim2.fromScale(0.5, 0.5)
	img.Size = UDim2.fromOffset(iconSizePx or 20, iconSizePx or 20)
	img.BackgroundTransparency = 1
	img.Parent = btn
	Icons.apply(img, iconName, iconColor or Theme.Colors.TextPrimary)

	btn.MouseEnter:Connect(function()
		Components.tween(btn, Theme.Tweens.Fast, { BackgroundTransparency = 0.88 })
	end)
	btn.MouseLeave:Connect(function()
		Components.tween(btn, Theme.Tweens.Fast, { BackgroundTransparency = 1 })
	end)
	if onClick then
		btn.MouseButton1Click:Connect(onClick)
	end
	return btn, img
end

function Components.pillChip(parent, text, selected, onClick)
	local btn = Instance.new("TextButton")
	btn.AutomaticSize = Enum.AutomaticSize.X
	btn.Size = UDim2.fromOffset(0, Theme.Layout.ChipHeight)
	btn.BackgroundColor3 = selected and Theme.Colors.PillActiveBg or Theme.Colors.SurfaceHover
	btn.BackgroundTransparency = selected and 0 or 0.9
	btn.Text = ""
	btn.AutoButtonColor = false
	btn.Parent = parent
	Components.corner(btn, Theme.Radii.Chip)
	Components.padding(btn, 0, 14, 0, 14)

	local lbl = Components.label(
		btn,
		text,
		14,
		"Medium",
		selected and Theme.Colors.PillActiveText or Theme.Colors.TextPrimary
	)
	lbl.AutomaticSize = Enum.AutomaticSize.X
	lbl.Size = UDim2.new(0, 0, 1, 0)
	lbl.TextXAlignment = Enum.TextXAlignment.Center

	local stroke = Components.stroke(btn, Theme.Colors.Divider, selected and 1 or 0.85, 1)

	btn.MouseEnter:Connect(function()
		if not selected then
			Components.tween(btn, Theme.Tweens.Fast, { BackgroundTransparency = 0.82 })
		end
	end)
	btn.MouseLeave:Connect(function()
		if not selected then
			Components.tween(btn, Theme.Tweens.Fast, { BackgroundTransparency = 0.9 })
		end
	end)
	if onClick then
		btn.MouseButton1Click:Connect(onClick)
	end
	return btn, lbl, stroke
end

-- Shared throttled equalizer loop (~22 FPS) so rows have zero idle CPU cost.
local eqEntries = {}
local eqConn = nil
local eqAccum = 0

local function ensureEqLoop()
	if eqConn then
		return
	end
	eqConn = RunService.Heartbeat:Connect(function(dt)
		eqAccum += dt
		if eqAccum < 0.045 then
			return
		end
		eqAccum = 0

		local alive = false
		local t = os.clock()
		local enabled = Theme.Settings.equalizerEnabled ~= false
		for i = #eqEntries, 1, -1 do
			local item = eqEntries[i]
			if not item.holder.Parent then
				table.remove(eqEntries, i)
			else
				alive = true
				if item.holder.Visible and enabled then
					for b = 1, 3 do
						local phase = t * (6 + b * 2.3) + item.seed + b * 1.4
						local h = 0.25 + 0.72 * (0.5 + 0.5 * math.sin(phase))
						item.bars[b].Size = UDim2.new(0, 3, h, 0)
					end
				end
			end
		end
		if not alive and eqConn then
			eqConn:Disconnect()
			eqConn = nil
		end
	end)
end

function Components.equalizer(parent, sizePx, color)
	sizePx = sizePx or 18
	local holder = Instance.new("Frame")
	holder.Name = "Equalizer"
	holder.Size = UDim2.fromOffset(sizePx, sizePx)
	holder.BackgroundTransparency = 1
	holder.Visible = false
	holder.Parent = parent

	local bars = {}
	for b = 1, 3 do
		local bar = Instance.new("Frame")
		bar.AnchorPoint = Vector2.new(0, 1)
		bar.Position = UDim2.new(0, (b - 1) * 5 + 2, 1, -2)
		bar.Size = UDim2.new(0, 3, 0.5, 0)
		bar.BackgroundColor3 = color or Theme.Colors.TextPrimary
		bar.BorderSizePixel = 0
		bar.Parent = holder
		Components.corner(bar, Theme.Radii.Pill)
		bars[b] = bar
	end

	table.insert(eqEntries, {
		holder = holder,
		bars = bars,
		seed = math.random() * 6,
	})
	ensureEqLoop()
	return holder
end

function Components.skeletonCard(parent, sizePx)
	sizePx = sizePx or Theme.Layout.CardThumbSize
	local holder = Instance.new("Frame")
	holder.Size = UDim2.fromOffset(sizePx, sizePx + 50)
	holder.BackgroundTransparency = 1
	holder.Parent = parent

	local box = Instance.new("Frame")
	box.Size = UDim2.fromOffset(sizePx, sizePx)
	box.BackgroundColor3 = Theme.Colors.BgSkeleton
	box.BorderSizePixel = 0
	box.Parent = holder
	Components.corner(box, Theme.Radii.Card)

	local line1 = Instance.new("Frame")
	line1.Position = UDim2.fromOffset(0, sizePx + 10)
	line1.Size = UDim2.new(0.84, 0, 0, 12)
	line1.BackgroundColor3 = Theme.Colors.BgSkeleton
	line1.BorderSizePixel = 0
	line1.Parent = holder
	Components.corner(line1, Theme.Radii.MiniThumb)

	local line2 = Instance.new("Frame")
	line2.Position = UDim2.fromOffset(0, sizePx + 28)
	line2.Size = UDim2.new(0.56, 0, 0, 10)
	line2.BackgroundColor3 = Theme.Colors.BgSkeleton
	line2.BorderSizePixel = 0
	line2.Parent = holder
	Components.corner(line2, Theme.Radii.MiniThumb)

	if Theme.Settings.shimmerEnabled ~= false then
		local grad = Instance.new("UIGradient")
		grad.Color = ColorSequence.new({
			ColorSequenceKeypoint.new(0, Theme.Colors.BgSkeleton),
			ColorSequenceKeypoint.new(0.5, Color3.fromRGB(54, 54, 54)),
			ColorSequenceKeypoint.new(1, Theme.Colors.BgSkeleton),
		})
		grad.Offset = Vector2.new(-1, 0)
		grad.Parent = box

		task.spawn(function()
			while holder.Parent and Theme.Settings.shimmerEnabled ~= false do
				grad.Offset = Vector2.new(-1, 0)
				local tw = TweenService:Create(
					grad,
					TweenInfo.new(1.15, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut),
					{ Offset = Vector2.new(1, 0) }
				)
				tw:Play()
				tw.Completed:Wait()
			end
		end)
	end

	return holder
end

function Components.card(parent, track, sizePx, onPlay, onMore, opts)
	opts = opts or {}
	sizePx = sizePx or Theme.Layout.CardThumbSize
	local cardW = opts.aspect16x9 and math.floor(sizePx * 1.44) or sizePx
	local cardH = opts.aspect16x9 and math.floor(cardW * 9 / 16) or sizePx

	local holder = Instance.new("TextButton")
	holder.Size = UDim2.fromOffset(cardW, cardH + 54)
	holder.BackgroundTransparency = 1
	holder.Text = ""
	holder.AutoButtonColor = false
	holder.Parent = parent

	local coverClip = Instance.new("Frame")
	coverClip.Size = UDim2.fromOffset(cardW, cardH)
	coverClip.BackgroundColor3 = Theme.Colors.BgCard
	coverClip.ClipsDescendants = true
	coverClip.BorderSizePixel = 0
	coverClip.Parent = holder
	Components.corner(coverClip, Theme.Radii.Card)

	local thumb = Instance.new("ImageLabel")
	thumb.AnchorPoint = Vector2.new(0.5, 0.5)
	thumb.Position = UDim2.fromScale(0.5, 0.5)
	thumb.Size = UDim2.fromScale(1, 1)
	thumb.BackgroundTransparency = 1
	thumb.ScaleType = Enum.ScaleType.Crop
	thumb.Parent = coverClip

	local notePh = Instance.new("ImageLabel")
	notePh.AnchorPoint = Vector2.new(0.5, 0.5)
	notePh.Position = UDim2.fromScale(0.5, 0.5)
	notePh.Size = UDim2.fromOffset(36, 36)
	notePh.BackgroundTransparency = 1
	notePh.ImageTransparency = 0.65
	notePh.Parent = coverClip
	Icons.apply(notePh, "music_note", Theme.Colors.TextMuted)

	local dim = Instance.new("Frame")
	dim.Size = UDim2.fromScale(1, 1)
	dim.BackgroundColor3 = Color3.new(0, 0, 0)
	dim.BackgroundTransparency = 1
	dim.BorderSizePixel = 0
	dim.ZIndex = 2
	dim.Parent = coverClip

	-- Signature YouTube Music circular play badge
	local playCircle = Instance.new("Frame")
	playCircle.AnchorPoint = Vector2.new(0.5, 0.5)
	playCircle.Position = UDim2.fromScale(0.5, 0.5)
	playCircle.Size = UDim2.fromOffset(44, 44)
	playCircle.BackgroundColor3 = Color3.fromRGB(0, 0, 0)
	playCircle.BackgroundTransparency = 1
	playCircle.ZIndex = 4
	playCircle.Parent = coverClip
	Components.corner(playCircle, Theme.Radii.Pill)

	local playIcon = Instance.new("ImageLabel")
	playIcon.AnchorPoint = Vector2.new(0.5, 0.5)
	playIcon.Position = UDim2.fromScale(0.52, 0.5)
	playIcon.Size = UDim2.fromOffset(24, 24)
	playIcon.BackgroundTransparency = 1
	playIcon.ImageTransparency = 1
	playIcon.ZIndex = 5
	playIcon.Parent = playCircle
	Icons.apply(playIcon, "play", Color3.new(1, 1, 1))
	playIcon.ImageTransparency = 1

	local moreBtn, moreIcon
	if onMore then
		moreBtn, moreIcon = Components.iconButton(coverClip, "more_vert", 28, 16, function()
			onMore(track, moreBtn)
		end)
		moreBtn.AnchorPoint = Vector2.new(1, 0)
		moreBtn.Position = UDim2.new(1, -6, 0, 6)
		moreBtn.ZIndex = 6
		moreBtn.Visible = false
	end

	local title = Components.label(holder, track.title or "Unknown", 14, "Medium", Theme.Colors.TextPrimary)
	title.Position = UDim2.fromOffset(0, cardH + 8)
	title.Size = UDim2.new(1, 0, 0, 20)

	local subText = track.artist or ""
	if track.duration then
		subText = subText .. " • " .. track.duration
	end
	local sub = Components.label(holder, subText, 13, "Regular", Theme.Colors.TextSecondary)
	sub.Position = UDim2.fromOffset(0, cardH + 28)
	sub.Size = UDim2.new(1, 0, 0, 18)

	holder.MouseEnter:Connect(function()
		Components.tween(dim, Theme.Tweens.Fast, { BackgroundTransparency = 0.45 })
		Components.tween(playCircle, Theme.Tweens.Fast, { BackgroundTransparency = 0.25 })
		Components.tween(playIcon, Theme.Tweens.Fast, { ImageTransparency = 0 })
		if Theme.Settings.hoverZoomEnabled ~= false then
			Components.tween(thumb, Theme.Tweens.Fast, { Size = UDim2.fromScale(1.07, 1.07) })
		end
		if moreBtn then
			moreBtn.Visible = true
		end
	end)
	holder.MouseLeave:Connect(function()
		Components.tween(dim, Theme.Tweens.Fast, { BackgroundTransparency = 1 })
		Components.tween(playCircle, Theme.Tweens.Fast, { BackgroundTransparency = 1 })
		Components.tween(playIcon, Theme.Tweens.Fast, { ImageTransparency = 1 })
		Components.tween(thumb, Theme.Tweens.Fast, { Size = UDim2.fromScale(1, 1) })
		if moreBtn then
			moreBtn.Visible = false
		end
	end)
	holder.MouseButton1Click:Connect(function()
		if onPlay then
			onPlay(track)
		end
	end)
	holder.MouseButton2Click:Connect(function()
		if onMore then
			onMore(track, holder)
		end
	end)

	return {
		frame = holder,
		thumb = thumb,
		notePlaceholder = notePh,
	}
end

function Components.trackRow(parent, track, index, isCurrent, onPlay, onMore, opts)
	opts = opts or {}
	local rowH = opts.height or Theme.Layout.RowHeight

	local row = Instance.new("TextButton")
	row.Size = UDim2.new(1, 0, 0, rowH)
	row.BackgroundColor3 = Theme.Colors.SurfaceHover
	row.BackgroundTransparency = isCurrent and 0.91 or 1
	row.Text = ""
	row.AutoButtonColor = false
	row.Parent = parent
	Components.corner(row, Theme.Radii.Card)

	local leftPad = 10
	if opts.showIndex then
		local idxLbl = Components.label(row, tostring(index or ""), 13, "Medium", Theme.Colors.TextMuted)
		idxLbl.AnchorPoint = Vector2.new(0, 0.5)
		idxLbl.Position = UDim2.new(0, 8, 0.5, 0)
		idxLbl.Size = UDim2.fromOffset(26, 20)
		idxLbl.TextXAlignment = Enum.TextXAlignment.Center
		leftPad = 44
	end

	local thumbBox = Instance.new("Frame")
	thumbBox.AnchorPoint = Vector2.new(0, 0.5)
	thumbBox.Position = UDim2.new(0, leftPad, 0.5, 0)
	thumbBox.Size = UDim2.fromOffset(42, 42)
	thumbBox.BackgroundColor3 = Theme.Colors.BgCard
	thumbBox.BorderSizePixel = 0
	thumbBox.Parent = row
	Components.corner(thumbBox, Theme.Radii.MiniThumb)

	local thumb = Instance.new("ImageLabel")
	thumb.Size = UDim2.fromScale(1, 1)
	thumb.BackgroundTransparency = 1
	thumb.ScaleType = Enum.ScaleType.Crop
	thumb.Parent = thumbBox
	Components.corner(thumb, Theme.Radii.MiniThumb)

	local ov = Instance.new("Frame")
	ov.Size = UDim2.fromScale(1, 1)
	ov.BackgroundColor3 = Color3.new(0, 0, 0)
	ov.BackgroundTransparency = isCurrent and 0.45 or 1
	ov.BorderSizePixel = 0
	ov.Parent = thumbBox
	Components.corner(ov, Theme.Radii.MiniThumb)

	local playOverlay = Instance.new("ImageLabel")
	playOverlay.AnchorPoint = Vector2.new(0.5, 0.5)
	playOverlay.Position = UDim2.fromScale(0.5, 0.5)
	playOverlay.Size = UDim2.fromOffset(20, 20)
	playOverlay.BackgroundTransparency = 1
	playOverlay.ImageTransparency = 1
	playOverlay.Parent = ov
	Icons.apply(playOverlay, "play", Color3.new(1, 1, 1))
	playOverlay.ImageTransparency = 1

	local eq = Components.equalizer(ov, 18, Theme.Colors.TextPrimary)
	eq.AnchorPoint = Vector2.new(0.5, 0.5)
	eq.Position = UDim2.fromScale(0.5, 0.5)
	eq.Visible = isCurrent == true

	local textLeft = leftPad + 54
	local rightReserve = (opts.inlineActions and 146 or 84)
	local title = Components.label(
		row,
		track.title or "Unknown",
		14,
		"Medium",
		isCurrent and Theme.Colors.AccentRed or Theme.Colors.TextPrimary
	)
	title.Position = UDim2.fromOffset(textLeft, math.floor(rowH * 0.16))
	title.Size = UDim2.new(1, -(textLeft + rightReserve), 0, 20)

	local subText = track.artist or "YouTube Music"
	if opts.extraSub then
		subText = subText .. " • " .. opts.extraSub
	end
	local sub = Components.label(row, subText, 12, "Regular", Theme.Colors.TextSecondary)
	sub.Position = UDim2.fromOffset(textLeft, math.floor(rowH * 0.52))
	sub.Size = UDim2.new(1, -(textLeft + rightReserve), 0, 18)

	local rightGroup = Instance.new("Frame")
	rightGroup.AnchorPoint = Vector2.new(1, 0.5)
	rightGroup.Position = UDim2.new(1, -8, 0.5, 0)
	rightGroup.Size = UDim2.fromOffset(rightReserve - 10, 34)
	rightGroup.BackgroundTransparency = 1
	rightGroup.Parent = row
	Components.listLayout(
		rightGroup,
		Enum.FillDirection.Horizontal,
		2,
		Enum.HorizontalAlignment.Right,
		Enum.VerticalAlignment.Center
	)

	local actionNodes = {}
	if opts.onRemove then
		local rBtn = Components.iconButton(rightGroup, "delete", 28, 16, function()
			opts.onRemove(track, index)
		end, Theme.Colors.TextSecondary)
		rBtn.Visible = false
		table.insert(actionNodes, rBtn)
	end
	if opts.onLike then
		local lBtn = Components.iconButton(rightGroup, "thumb_up", 28, 16, function()
			opts.onLike(track)
		end, Theme.Colors.TextSecondary)
		lBtn.Visible = false
		table.insert(actionNodes, lBtn)
	end

	local dur = Components.label(rightGroup, track.duration or "", 12, "Regular", Theme.Colors.TextMuted)
	dur.Size = UDim2.fromOffset(42, 20)
	dur.TextXAlignment = Enum.TextXAlignment.Right

	if onMore then
		local mBtn = Components.iconButton(rightGroup, "more_vert", 28, 16, function()
			onMore(track, mBtn)
		end)
		mBtn.Visible = false
		table.insert(actionNodes, mBtn)
	end

	row.MouseEnter:Connect(function()
		Components.tween(row, Theme.Tweens.Fast, { BackgroundTransparency = 0.9 })
		if not isCurrent then
			Components.tween(ov, Theme.Tweens.Fast, { BackgroundTransparency = 0.45 })
			Components.tween(playOverlay, Theme.Tweens.Fast, { ImageTransparency = 0 })
		end
		for _, n in ipairs(actionNodes) do
			n.Visible = true
		end
	end)
	row.MouseLeave:Connect(function()
		Components.tween(row, Theme.Tweens.Fast, { BackgroundTransparency = isCurrent and 0.91 or 1 })
		if not isCurrent then
			Components.tween(ov, Theme.Tweens.Fast, { BackgroundTransparency = 1 })
			Components.tween(playOverlay, Theme.Tweens.Fast, { ImageTransparency = 1 })
		end
		for _, n in ipairs(actionNodes) do
			n.Visible = false
		end
	end)
	row.MouseButton1Click:Connect(function()
		if onPlay then
			onPlay(track)
		end
	end)
	row.MouseButton2Click:Connect(function()
		if onMore then
			onMore(track, row)
		end
	end)

	local statusPill = Components.label(row, "", 11, "Medium", Theme.Colors.AccentRed)
	statusPill.AnchorPoint = Vector2.new(1, 0.5)
	statusPill.Position = UDim2.new(1, -(rightReserve + 6), 0.5, 0)
	statusPill.Size = UDim2.fromOffset(100, 18)
	statusPill.TextXAlignment = Enum.TextXAlignment.Right
	statusPill.Visible = false

	local dlBarBg = Instance.new("Frame")
	dlBarBg.AnchorPoint = Vector2.new(0, 1)
	dlBarBg.Position = UDim2.fromScale(0, 1)
	dlBarBg.Size = UDim2.new(1, 0, 0, 2)
	dlBarBg.BackgroundTransparency = 1
	dlBarBg.Visible = false
	dlBarBg.Parent = row

	local dlBarFill = Instance.new("Frame")
	dlBarFill.Size = UDim2.fromScale(0, 1)
	dlBarFill.BackgroundColor3 = Theme.Colors.AccentRed
	dlBarFill.BorderSizePixel = 0
	dlBarFill.Parent = dlBarBg

	-- Circular Spinner on thumbnail during loading/blur
	local spinner = Instance.new("Frame")
	spinner.AnchorPoint = Vector2.new(0.5, 0.5)
	spinner.Position = UDim2.fromScale(0.5, 0.5)
	spinner.Size = UDim2.fromOffset(22, 22)
	spinner.BackgroundTransparency = 1
	spinner.Visible = false
	spinner.ZIndex = 4
	spinner.Parent = ov
	Components.corner(spinner, Theme.Radii.Pill)
	local spStroke = Components.stroke(spinner, Theme.Colors.AccentRed, 0, 2.5)
	local spGrad = Instance.new("UIGradient")
	spGrad.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0),
		NumberSequenceKeypoint.new(0.65, 0.2),
		NumberSequenceKeypoint.new(1, 1),
	})
	spGrad.Parent = spStroke

	local spinConn
	local function setDownloadStatus(st, pct)
		if not row.Parent then
			return
		end
		if not st or st == "ready" or st == "error" then
			statusPill.Visible = false
			dlBarBg.Visible = false
			spinner.Visible = false
			if spinConn then
				spinConn:Disconnect()
				spinConn = nil
			end
			ov.BackgroundTransparency = isCurrent and 0.45 or 1
			title.TextTransparency = 0
			sub.TextTransparency = 0
			return
		end
		statusPill.Visible = true
		dlBarBg.Visible = true
		spinner.Visible = true
		ov.BackgroundTransparency = 0.22
		title.TextTransparency = 0.35
		sub.TextTransparency = 0.45
		if not spinConn then
			spinConn = RunService.RenderStepped:Connect(function(dt)
				if not spinner.Parent or not spinner.Visible then
					if spinConn then
						spinConn:Disconnect()
						spinConn = nil
					end
					return
				end
				spGrad.Rotation = (spGrad.Rotation + dt * 340) % 360
			end)
		end
		if st == "queued" then
			statusPill.Text = "Queued"
		elseif st == "downloading" then
			statusPill.Text = string.format("%d%%", math.floor((pct or 0) * 100))
		elseif st == "transcoding" then
			statusPill.Text = "Loading..."
		end
		Components.tween(dlBarFill, Theme.Tweens.Fast, {
			Size = UDim2.fromScale(math.clamp(pct or 0, 0.05, 1), 1),
		})
	end

	return {
		frame = row,
		thumb = thumb,
		equalizer = eq,
		titleLabel = title,
		setDownloadStatus = setDownloadStatus,
	}
end

function Components.moodTile(parent, tile, onClick)
	local btn = Instance.new("TextButton")
	btn.Size = UDim2.fromOffset(176, 48)
	btn.BackgroundColor3 = Theme.Colors.BgElevated
	btn.BackgroundTransparency = 0.08
	btn.Text = ""
	btn.AutoButtonColor = false
	btn.ClipsDescendants = true
	btn.Parent = parent
	Components.corner(btn, Theme.Radii.Card)

	local stripe = Instance.new("Frame")
	stripe.Size = UDim2.new(0, 6, 1, 0)
	stripe.BackgroundColor3 = Theme.hexToColor3(tile.color, Theme.Colors.AccentRed)
	stripe.BorderSizePixel = 0
	stripe.Parent = btn

	local lbl = Components.label(btn, tile.label or "Mood", 14, "Medium", Theme.Colors.TextPrimary)
	lbl.Position = UDim2.fromOffset(16, 0)
	lbl.Size = UDim2.new(1, -24, 1, 0)

	btn.MouseEnter:Connect(function()
		Components.tween(btn, Theme.Tweens.Fast, { BackgroundTransparency = 0 })
	end)
	btn.MouseLeave:Connect(function()
		Components.tween(btn, Theme.Tweens.Fast, { BackgroundTransparency = 0.08 })
	end)
	if onClick then
		btn.MouseButton1Click:Connect(function()
			onClick(tile)
		end)
	end
	return btn
end

function Components.toast(screenGui, message)
	local existing = screenGui:FindFirstChild("YTM_Toast")
	if existing then
		existing:Destroy()
	end

	local pill = Instance.new("Frame")
	pill.Name = "YTM_Toast"
	pill.AnchorPoint = Vector2.new(0.5, 1)
	pill.Position = UDim2.new(0.5, 0, 1, -92)
	pill.AutomaticSize = Enum.AutomaticSize.X
	pill.Size = UDim2.fromOffset(0, 36)
	pill.BackgroundColor3 = Theme.Colors.BgElevated
	pill.ZIndex = 120
	pill.Parent = screenGui
	Components.corner(pill, Theme.Radii.Chip)
	Components.stroke(pill, Theme.Colors.Divider, 0.85, 1)
	Components.padding(pill, 0, 16, 0, 16)

	local lbl = Components.label(pill, message, 13, "Medium", Theme.Colors.TextPrimary)
	lbl.AutomaticSize = Enum.AutomaticSize.X
	lbl.Size = UDim2.new(0, 0, 1, 0)
	lbl.TextXAlignment = Enum.TextXAlignment.Center
	lbl.ZIndex = 121

	task.delay(3.0, function()
		if pill and pill.Parent then
			local tw = TweenService:Create(pill, Theme.Tweens.Fast, { BackgroundTransparency = 1 })
			TweenService:Create(lbl, Theme.Tweens.Fast, { TextTransparency = 1 }):Play()
			tw:Play()
			tw.Completed:Wait()
			if pill and pill.Parent then
				pill:Destroy()
			end
		end
	end)
end

return Components
