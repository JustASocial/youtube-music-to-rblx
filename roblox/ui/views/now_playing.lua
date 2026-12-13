local TweenService = game:GetService("TweenService")

local Config = require("core/config")
local Http = require("core/http")
local Player = require("core/player")
local Theme = require("ui/theme")
local Components = require("ui/components")

local NowPlaying = {}

function NowPlaying.create(parent, onMore)
	local panel = Instance.new("Frame")
	panel.Name = "NowPlayingView"
	panel.Position = UDim2.fromScale(0, 1)
	panel.Size = UDim2.fromScale(1, 1)
	panel.BackgroundColor3 = Theme.Colors.BgPrimary
	panel.BorderSizePixel = 0
	panel.Visible = false
	panel.ZIndex = 20
	panel.Parent = parent

	local bgGrad = Instance.new("UIGradient")
	bgGrad.Rotation = 90
	bgGrad.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, Theme.Colors.BgElevated),
		ColorSequenceKeypoint.new(0.65, Theme.Colors.BgPrimary),
		ColorSequenceKeypoint.new(1, Theme.Colors.BgPrimary),
	})
	bgGrad.Parent = panel

	Components.padding(panel, 28, 36, 28, 36)

	-- Left Column: Song | Video pill toggle + Large Art / VideoFrame
	local leftCol = Instance.new("Frame")
	leftCol.Size = UDim2.new(0.52, -16, 1, 0)
	leftCol.BackgroundTransparency = 1
	leftCol.Parent = panel

	local togglePill = Instance.new("Frame")
	togglePill.AnchorPoint = Vector2.new(0.5, 0)
	togglePill.Position = UDim2.new(0.5, 0, 0, 4)
	togglePill.Size = UDim2.fromOffset(156, 34)
	togglePill.BackgroundColor3 = Theme.Colors.SurfaceHover
	togglePill.BackgroundTransparency = 0.9
	togglePill.Parent = leftCol
	Components.corner(togglePill, Theme.Radii.Pill)

	local songBtn = Instance.new("TextButton")
	songBtn.Size = UDim2.new(0.5, 0, 1, 0)
	songBtn.BackgroundColor3 = Theme.Colors.SurfaceHover
	songBtn.BackgroundTransparency = 0.82
	Theme.applyFont(songBtn, "Medium")
	songBtn.TextSize = 13
	songBtn.TextColor3 = Theme.Colors.TextPrimary
	songBtn.Text = "Song"
	songBtn.Parent = togglePill
	Components.corner(songBtn, Theme.Radii.Pill)

	local videoBtn = Instance.new("TextButton")
	videoBtn.Position = UDim2.fromScale(0.5, 0)
	videoBtn.Size = UDim2.new(0.5, 0, 1, 0)
	videoBtn.BackgroundColor3 = Theme.Colors.SurfaceHover
	videoBtn.BackgroundTransparency = 1
	Theme.applyFont(videoBtn, "Medium")
	videoBtn.TextSize = 13
	videoBtn.TextColor3 = Theme.Colors.TextSecondary
	videoBtn.Text = "Video"
	videoBtn.Parent = togglePill
	Components.corner(videoBtn, Theme.Radii.Pill)

	local mediaBox = Instance.new("Frame")
	mediaBox.AnchorPoint = Vector2.new(0.5, 0.5)
	mediaBox.Position = UDim2.new(0.5, 0, 0.52, 0)
	mediaBox.Size = UDim2.new(0.85, 0, 0.72, 0)
	mediaBox.BackgroundColor3 = Theme.Colors.BgCard
	mediaBox.ClipsDescendants = true
	mediaBox.Parent = leftCol
	Components.corner(mediaBox, Theme.Radii.Card)

	local aspect = Instance.new("UIAspectRatioConstraint")
	aspect.AspectRatio = 1
	aspect.Parent = mediaBox

	local art = Instance.new("ImageLabel")
	art.Size = UDim2.fromScale(1, 1)
	art.BackgroundTransparency = 1
	art.ScaleType = Enum.ScaleType.Crop
	art.Parent = mediaBox

	local videoFrame = Instance.new("VideoFrame")
	videoFrame.Size = UDim2.fromScale(1, 1)
	videoFrame.BackgroundTransparency = 1
	videoFrame.Visible = false
	videoFrame.Parent = mediaBox
	Player.setVideoFrame(videoFrame)

	local function updateModeToggle()
		local isVid = Player.mode == "video"
		songBtn.BackgroundTransparency = isVid and 1 or 0.82
		songBtn.TextColor3 = isVid and Theme.Colors.TextSecondary or Theme.Colors.TextPrimary
		videoBtn.BackgroundTransparency = isVid and 0.82 or 1
		videoBtn.TextColor3 = isVid and Theme.Colors.TextPrimary or Theme.Colors.TextSecondary
		-- Executor-local files never decode in VideoFrame (measured TimeLength 0
		-- for mp4 and webm), so the cover art stays and only its frame changes.
		art.Visible = true
		videoFrame.Visible = false
		aspect.AspectRatio = isVid and 1.777 or 1
	end

	songBtn.MouseButton1Click:Connect(function()
		Player.setMode("audio")
		updateModeToggle()
	end)
	videoBtn.MouseButton1Click:Connect(function()
		Player.setMode("video")
		updateModeToggle()
	end)

	-- Right Column: UP NEXT | LYRICS | RELATED
	local rightCol = Instance.new("Frame")
	rightCol.Position = UDim2.new(0.52, 16, 0, 0)
	rightCol.Size = UDim2.new(0.48, -16, 1, 0)
	rightCol.BackgroundTransparency = 1
	rightCol.Parent = panel

	local tabBar = Instance.new("Frame")
	tabBar.Size = UDim2.new(1, 0, 0, 44)
	tabBar.BackgroundTransparency = 1
	tabBar.Parent = rightCol

	local tabBorder = Instance.new("Frame")
	tabBorder.AnchorPoint = Vector2.new(0, 1)
	tabBorder.Position = UDim2.fromScale(0, 1)
	tabBorder.Size = UDim2.new(1, 0, 0, 1)
	tabBorder.BackgroundColor3 = Theme.Colors.Divider
	tabBorder.BackgroundTransparency = 0.88
	tabBorder.BorderSizePixel = 0
	tabBorder.Parent = tabBar

	local indicator = Instance.new("Frame")
	indicator.AnchorPoint = Vector2.new(0, 1)
	indicator.Position = UDim2.fromScale(0, 1)
	indicator.Size = UDim2.new(0.333, 0, 0, 2)
	indicator.BackgroundColor3 = Theme.Colors.TextPrimary
	indicator.BorderSizePixel = 0
	indicator.Parent = tabBar

	local tabNames = { "UP NEXT", "LYRICS", "RELATED" }
	local tabButtons = {}
	local activeTab = 1

	local bodyScroll = Instance.new("ScrollingFrame")
	bodyScroll.Position = UDim2.fromOffset(0, 54)
	bodyScroll.Size = UDim2.new(1, 0, 1, -54)
	bodyScroll.BackgroundTransparency = 1
	bodyScroll.BorderSizePixel = 0
	bodyScroll.ScrollBarThickness = 4
	bodyScroll.ScrollBarImageColor3 = Theme.Colors.TextMuted
	bodyScroll.ScrollBarImageTransparency = 0.75
	bodyScroll.CanvasSize = UDim2.new(0, 0, 0, 0)
	bodyScroll.AutomaticCanvasSize = Enum.AutomaticSize.Y
	bodyScroll.Parent = rightCol
	Components.listLayout(bodyScroll, Enum.FillDirection.Vertical, 6)

	local cachedLyricsId = nil
	local cachedLyricsText = nil
	local cachedRelatedId = nil
	local cachedRelatedList = nil

	local function clearBody()
		for _, c in ipairs(bodyScroll:GetChildren()) do
			if c:IsA("GuiObject") then
				c:Destroy()
			end
		end
	end

	local function renderBody()
		clearBody()
		local track = Player.currentTrack

		if activeTab == 1 then
			local q = Player.queue or {}
			if #q == 0 then
				local lbl = Instance.new("TextLabel")
				lbl.Size = UDim2.new(1, 0, 0, 50)
				lbl.BackgroundTransparency = 1
				Theme.applyFont(lbl, "Regular")
				lbl.TextSize = 14
				lbl.TextColor3 = Theme.Colors.TextSecondary
				lbl.Text = "Queue is empty."
				lbl.Parent = bodyScroll
				return
			end
			for idx, item in ipairs(q) do
				local isAct = track and track.id == item.id
				local row = Components.trackRow(bodyScroll, item, isAct, Player.loadThumb, function(tr)
					Player.playTrack(tr, q, idx)
				end, onMore)
				row.LayoutOrder = idx
			end
		elseif activeTab == 2 then
			if not track then
				return
			end
			local lbl = Instance.new("TextLabel")
			lbl.Size = UDim2.new(1, 0, 0, 0)
			lbl.AutomaticSize = Enum.AutomaticSize.Y
			lbl.BackgroundTransparency = 1
			Theme.applyFont(lbl, "Regular")
			lbl.TextSize = 15
			lbl.TextColor3 = Theme.Colors.TextPrimary
			lbl.TextXAlignment = Enum.TextXAlignment.Left
			lbl.TextYAlignment = Enum.TextYAlignment.Top
			lbl.TextWrapped = true
			lbl.Parent = bodyScroll

			if cachedLyricsId == track.id then
				lbl.Text = cachedLyricsText or "Lyrics not available for this track."
			else
				lbl.Text = "Loading lyrics..."
				task.spawn(function()
					local res = Http.getJson(
						string.format("%s/lyrics?id=%s", Config.WORKER_URL, Http.urlEncode(track.id))
					)
					cachedLyricsId = track.id
					cachedLyricsText = (res and res.available and res.lyrics)
						or "Lyrics not available for this track."
					if lbl.Parent and activeTab == 2 then
						lbl.Text = cachedLyricsText
					end
				end)
			end
		elseif activeTab == 3 then
			if not track then
				return
			end
			if cachedRelatedId == track.id and cachedRelatedList then
				for idx, item in ipairs(cachedRelatedList) do
					local row = Components.trackRow(bodyScroll, item, false, Player.loadThumb, function(tr)
						Player.playTrack(tr, cachedRelatedList, idx)
					end, onMore)
					row.LayoutOrder = idx
				end
			else
				local sk = Components.skeleton(bodyScroll, UDim2.new(1, 0, 0, 56), Theme.Radii.Card)
				task.spawn(function()
					local res = Http.getJson(
						string.format("%s/related?id=%s", Config.WORKER_URL, Http.urlEncode(track.id))
					)
					cachedRelatedId = track.id
					cachedRelatedList = (res and res.related) or {}
					if sk.Parent and activeTab == 3 then
						renderBody()
					end
				end)
			end
		end
	end

	for i, name in ipairs(tabNames) do
		local b = Instance.new("TextButton")
		b.Position = UDim2.fromScale((i - 1) / 3, 0)
		b.Size = UDim2.new(1 / 3, 0, 1, 0)
		b.BackgroundTransparency = 1
		Theme.applyFont(b, "Medium")
		b.TextSize = 13
		b.TextColor3 = i == 1 and Theme.Colors.TextPrimary or Theme.Colors.TextSecondary
		b.Text = name
		b.Parent = tabBar
		tabButtons[i] = b

		b.MouseButton1Click:Connect(function()
			activeTab = i
			for j, btn in ipairs(tabButtons) do
				btn.TextColor3 = j == i and Theme.Colors.TextPrimary or Theme.Colors.TextSecondary
			end
			TweenService:Create(indicator, Theme.Tweens.Fast, {
				Position = UDim2.new((i - 1) / 3, 0, 1, 0),
			}):Play()
			renderBody()
		end)
	end

	Player.on("track", function(track)
		if track then
			Player.loadThumb(track.id, track.thumbnail, art)
			if panel.Visible then
				renderBody()
			end
		end
	end)

	Player.on("ambient", function(col)
		bgGrad.Color = ColorSequence.new({
			ColorSequenceKeypoint.new(0, col),
			ColorSequenceKeypoint.new(0.65, Theme.Colors.BgPrimary),
			ColorSequenceKeypoint.new(1, Theme.Colors.BgPrimary),
		})
	end)

	Player.on("state", function()
		updateModeToggle()
	end)

	local isOpen = false
	local function setOpen(open)
		isOpen = open
		if open then
			panel.Visible = true
			renderBody()
			TweenService:Create(panel, Theme.Tweens.Smooth, {
				Position = UDim2.fromScale(0, 0),
			}):Play()
		else
			local tw = TweenService:Create(panel, Theme.Tweens.Smooth, {
				Position = UDim2.fromScale(0, 1),
			})
			tw:Play()
			tw.Completed:Connect(function()
				if not isOpen then
					panel.Visible = false
				end
			end)
		end
	end

	return {
		frame = panel,
		setOpen = setOpen,
		isOpen = function()
			return isOpen
		end,
	}
end

return NowPlaying
