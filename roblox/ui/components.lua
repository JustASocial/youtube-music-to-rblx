local TweenService = game:GetService("TweenService")
local RunService = game:GetService("RunService")

local Theme = require("ui/theme")
local Icons = require("ui/icons")

local Components = {}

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

function Components.iconButton(parent, iconName, sizePx, iconSizePx, onClick)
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
	img.ScaleType = Enum.ScaleType.Fit
	img.Parent = btn
	Icons.apply(img, iconName, Theme.Colors.TextPrimary)

	btn.MouseEnter:Connect(function()
		TweenService:Create(btn, Theme.Tweens.Fast, { BackgroundTransparency = 0.88 }):Play()
	end)
	btn.MouseLeave:Connect(function()
		TweenService:Create(btn, Theme.Tweens.Fast, { BackgroundTransparency = 1 }):Play()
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
	btn.Font = Theme.Fonts.Medium
	btn.TextSize = 14
	btn.TextColor3 = selected and Theme.Colors.PillActiveText or Theme.Colors.TextPrimary
	btn.Text = text
	btn.AutoButtonColor = false
	btn.Parent = parent
	Components.corner(btn, Theme.Radii.Chip)
	Components.padding(btn, 0, 14, 0, 14)

	btn.MouseEnter:Connect(function()
		if btn.BackgroundColor3 ~= Theme.Colors.PillActiveBg then
			TweenService:Create(btn, Theme.Tweens.Fast, { BackgroundTransparency = 0.8 }):Play()
		end
	end)
	btn.MouseLeave:Connect(function()
		if btn.BackgroundColor3 ~= Theme.Colors.PillActiveBg then
			TweenService:Create(btn, Theme.Tweens.Fast, { BackgroundTransparency = 0.9 }):Play()
		end
	end)
	if onClick then
		btn.MouseButton1Click:Connect(function()
			onClick(btn)
		end)
	end
	return btn
end

function Components.skeleton(parent, size, radius)
	local f = Instance.new("Frame")
	f.Size = size
	f.BackgroundColor3 = Theme.Colors.BgSkeleton
	f.BorderSizePixel = 0
	f.Parent = parent
	Components.corner(f, radius or Theme.Radii.Card)

	task.spawn(function()
		while f.Parent do
			local t1 = TweenService:Create(f, Theme.Tweens.Slow, { BackgroundTransparency = 0.45 })
			t1:Play()
			t1.Completed:Wait()
			if not f.Parent then
				break
			end
			local t2 = TweenService:Create(f, Theme.Tweens.Slow, { BackgroundTransparency = 0 })
			t2:Play()
			t2.Completed:Wait()
		end
	end)
	return f
end

function Components.equalizer(parent)
	local holder = Instance.new("Frame")
	holder.Name = "Equalizer"
	holder.Size = UDim2.fromOffset(18, 16)
	holder.BackgroundTransparency = 1
	holder.Parent = parent

	local bars = {}
	for i = 1, 3 do
		local b = Instance.new("Frame")
		b.AnchorPoint = Vector2.new(0, 1)
		b.Position = UDim2.new(0, (i - 1) * 6, 1, 0)
		b.Size = UDim2.fromOffset(3, 6 + i * 3)
		b.BackgroundColor3 = Theme.Colors.TextPrimary
		b.BorderSizePixel = 0
		b.Parent = holder
		Components.corner(b, Theme.Radii.Pill)
		table.insert(bars, b)
	end

	local conn
	local t = 0
	conn = RunService.RenderStepped:Connect(function(dt)
		if not holder.Parent or not holder.Visible then
			if not holder.Parent and conn then
				conn:Disconnect()
			end
			return
		end
		t = t + dt * 7
		for i, b in ipairs(bars) do
			local h = 4 + math.abs(math.sin(t + i * 1.4)) * 12
			b.Size = UDim2.fromOffset(3, math.floor(h))
		end
	end)

	return holder
end

function Components.mediaCard(parent, item, loadThumbFn, onPlay)
	local card = Instance.new("TextButton")
	card.Size = UDim2.fromOffset(172, 224)
	card.BackgroundTransparency = 1
	card.Text = ""
	card.AutoButtonColor = false
	card.Parent = parent

	local thumbWrap = Instance.new("Frame")
	thumbWrap.Size = UDim2.fromOffset(172, 172)
	thumbWrap.BackgroundColor3 = Theme.Colors.BgSkeleton
	thumbWrap.ClipsDescendants = true
	thumbWrap.Parent = card
	Components.corner(thumbWrap, Theme.Radii.Card)

	local img = Instance.new("ImageLabel")
	img.Size = UDim2.fromScale(1, 1)
	img.BackgroundTransparency = 1
	img.ScaleType = Enum.ScaleType.Crop
	img.Parent = thumbWrap
	loadThumbFn(item.id, item.thumbnail, img)

	local dim = Instance.new("Frame")
	dim.Size = UDim2.fromScale(1, 1)
	dim.BackgroundColor3 = Color3.new(0, 0, 0)
	dim.BackgroundTransparency = 1
	dim.Parent = thumbWrap

	local playCircle = Instance.new("Frame")
	playCircle.AnchorPoint = Vector2.new(0.5, 0.5)
	playCircle.Position = UDim2.fromScale(0.5, 0.5)
	playCircle.Size = UDim2.fromOffset(44, 44)
	playCircle.BackgroundColor3 = Color3.new(0, 0, 0)
	playCircle.BackgroundTransparency = 1
	playCircle.Parent = thumbWrap
	Components.corner(playCircle, Theme.Radii.Pill)

	local playIcon = Instance.new("ImageLabel")
	playIcon.AnchorPoint = Vector2.new(0.5, 0.5)
	playIcon.Position = UDim2.fromScale(0.52, 0.5)
	playIcon.Size = UDim2.fromOffset(22, 22)
	playIcon.BackgroundTransparency = 1
	playIcon.ImageTransparency = 1
	playIcon.Parent = playCircle
	Icons.apply(playIcon, "play", Theme.Colors.TextPrimary)

	local title = Instance.new("TextLabel")
	title.Position = UDim2.fromOffset(0, 180)
	title.Size = UDim2.new(1, 0, 0, 20)
	title.BackgroundTransparency = 1
	title.Font = Theme.Fonts.Bold
	title.TextSize = 14
	title.TextColor3 = Theme.Colors.TextPrimary
	title.TextXAlignment = Enum.TextXAlignment.Left
	title.TextTruncate = Enum.TextTruncate.AtEnd
	title.Text = item.title or "Unknown"
	title.Parent = card

	local sub = Instance.new("TextLabel")
	sub.Position = UDim2.fromOffset(0, 200)
	sub.Size = UDim2.new(1, 0, 0, 18)
	sub.BackgroundTransparency = 1
	sub.Font = Theme.Fonts.Regular
	sub.TextSize = 13
	sub.TextColor3 = Theme.Colors.TextSecondary
	sub.TextXAlignment = Enum.TextXAlignment.Left
	sub.TextTruncate = Enum.TextTruncate.AtEnd
	sub.Text = item.artist or ""
	sub.Parent = card

	card.MouseEnter:Connect(function()
		TweenService:Create(dim, Theme.Tweens.Fast, { BackgroundTransparency = 0.55 }):Play()
		TweenService:Create(playCircle, Theme.Tweens.Fast, { BackgroundTransparency = 0.25 }):Play()
		TweenService:Create(playIcon, Theme.Tweens.Fast, { ImageTransparency = 0 }):Play()
	end)
	card.MouseLeave:Connect(function()
		TweenService:Create(dim, Theme.Tweens.Fast, { BackgroundTransparency = 1 }):Play()
		TweenService:Create(playCircle, Theme.Tweens.Fast, { BackgroundTransparency = 1 }):Play()
		TweenService:Create(playIcon, Theme.Tweens.Fast, { ImageTransparency = 1 }):Play()
	end)
	card.MouseButton1Click:Connect(function()
		if onPlay then
			onPlay(item)
		end
	end)

	return card
end

function Components.trackRow(parent, item, isActive, loadThumbFn, onPlay, onMore)
	local row = Instance.new("TextButton")
	row.Size = UDim2.new(1, 0, 0, 56)
	row.BackgroundColor3 = Theme.Colors.SurfaceHover
	row.BackgroundTransparency = isActive and 0.9 or 1
	row.Text = ""
	row.AutoButtonColor = false
	row.Parent = parent
	Components.corner(row, Theme.Radii.Card)
	Components.padding(row, 6, 10, 6, 10)

	local thumb = Instance.new("ImageLabel")
	thumb.Size = UDim2.fromOffset(44, 44)
	thumb.BackgroundColor3 = Theme.Colors.BgSkeleton
	thumb.ScaleType = Enum.ScaleType.Crop
	thumb.Parent = row
	Components.corner(thumb, Theme.Radii.MiniThumb)
	loadThumbFn(item.id, item.thumbnail, thumb)

	local overlay = Instance.new("Frame")
	overlay.Size = UDim2.fromScale(1, 1)
	overlay.BackgroundColor3 = Color3.new(0, 0, 0)
	overlay.BackgroundTransparency = isActive and 0.45 or 1
	overlay.Parent = thumb
	Components.corner(overlay, Theme.Radii.MiniThumb)

	local playHover = Instance.new("ImageLabel")
	playHover.AnchorPoint = Vector2.new(0.5, 0.5)
	playHover.Position = UDim2.fromScale(0.5, 0.5)
	playHover.Size = UDim2.fromOffset(20, 20)
	playHover.BackgroundTransparency = 1
	playHover.Visible = false
	playHover.Parent = overlay
	Icons.apply(playHover, "play", Theme.Colors.TextPrimary)

	local eq = Components.equalizer(overlay)
	eq.AnchorPoint = Vector2.new(0.5, 0.5)
	eq.Position = UDim2.fromScale(0.5, 0.5)
	eq.Visible = isActive

	local info = Instance.new("Frame")
	info.Position = UDim2.fromOffset(56, 0)
	info.Size = UDim2.new(1, -136, 1, 0)
	info.BackgroundTransparency = 1
	info.Parent = row

	local title = Instance.new("TextLabel")
	title.Position = UDim2.fromOffset(0, 4)
	title.Size = UDim2.new(1, 0, 0, 18)
	title.BackgroundTransparency = 1
	title.Font = Theme.Fonts.Medium
	title.TextSize = 14
	title.TextColor3 = isActive and Theme.Colors.TextPrimary or Theme.Colors.TextPrimary
	title.TextXAlignment = Enum.TextXAlignment.Left
	title.TextTruncate = Enum.TextTruncate.AtEnd
	title.Text = item.title or "Unknown"
	title.Parent = info

	local artist = Instance.new("TextLabel")
	artist.Position = UDim2.fromOffset(0, 23)
	artist.Size = UDim2.new(1, 0, 0, 16)
	artist.BackgroundTransparency = 1
	artist.Font = Theme.Fonts.Regular
	artist.TextSize = 13
	artist.TextColor3 = Theme.Colors.TextSecondary
	artist.TextXAlignment = Enum.TextXAlignment.Left
	artist.TextTruncate = Enum.TextTruncate.AtEnd
	artist.Text = item.artist or ""
	artist.Parent = info

	local dur = Instance.new("TextLabel")
	dur.AnchorPoint = Vector2.new(1, 0.5)
	dur.Position = UDim2.new(1, -36, 0.5, 0)
	dur.Size = UDim2.fromOffset(44, 18)
	dur.BackgroundTransparency = 1
	dur.Font = Theme.Fonts.Regular
	dur.TextSize = 12
	dur.TextColor3 = Theme.Colors.TextMuted
	dur.TextXAlignment = Enum.TextXAlignment.Right
	dur.Text = item.duration or ""
	dur.Parent = row

	local moreBtn = Components.iconButton(row, "more_vert", 30, 18, function()
		if onMore then
			onMore(item, row)
		end
	end)
	moreBtn.AnchorPoint = Vector2.new(1, 0.5)
	moreBtn.Position = UDim2.new(1, 0, 0.5, 0)

	row.MouseEnter:Connect(function()
		TweenService:Create(row, Theme.Tweens.Fast, { BackgroundTransparency = 0.88 }):Play()
		TweenService:Create(overlay, Theme.Tweens.Fast, { BackgroundTransparency = 0.45 }):Play()
		eq.Visible = false
		playHover.Visible = true
	end)
	row.MouseLeave:Connect(function()
		TweenService:Create(row, Theme.Tweens.Fast, { BackgroundTransparency = isActive and 0.9 or 1 }):Play()
		TweenService:Create(overlay, Theme.Tweens.Fast, { BackgroundTransparency = isActive and 0.45 or 1 }):Play()
		playHover.Visible = false
		eq.Visible = isActive
	end)
	row.MouseButton1Click:Connect(function()
		if onPlay then
			onPlay(item)
		end
	end)

	return row
end

function Components.showToast(toastContainer, message)
	for _, c in ipairs(toastContainer:GetChildren()) do
		if c:IsA("Frame") then
			c:Destroy()
		end
	end

	local toast = Instance.new("Frame")
	toast.AutomaticSize = Enum.AutomaticSize.X
	toast.Size = UDim2.fromOffset(0, 40)
	toast.BackgroundColor3 = Theme.Colors.BgPopup
	toast.BackgroundTransparency = 1
	toast.Parent = toastContainer
	Components.corner(toast, Theme.Radii.Card)
	Components.stroke(toast, Theme.Colors.Divider, 0.85, 1)
	Components.padding(toast, 0, 16, 0, 16)

	local lbl = Instance.new("TextLabel")
	lbl.AutomaticSize = Enum.AutomaticSize.X
	lbl.Size = UDim2.new(0, 0, 1, 0)
	lbl.BackgroundTransparency = 1
	lbl.Font = Theme.Fonts.Medium
	lbl.TextSize = 13
	lbl.TextColor3 = Theme.Colors.TextPrimary
	lbl.TextTransparency = 1
	lbl.Text = message
	lbl.Parent = toast

	TweenService:Create(toast, Theme.Tweens.Fast, { BackgroundTransparency = 0.05 }):Play()
	TweenService:Create(lbl, Theme.Tweens.Fast, { TextTransparency = 0 }):Play()

	task.delay(2.8, function()
		if not toast.Parent then
			return
		end
		local t = TweenService:Create(toast, Theme.Tweens.Fast, { BackgroundTransparency = 1 })
		TweenService:Create(lbl, Theme.Tweens.Fast, { TextTransparency = 1 }):Play()
		t:Play()
		t.Completed:Wait()
		if toast.Parent then
			toast:Destroy()
		end
	end)
end

return Components
