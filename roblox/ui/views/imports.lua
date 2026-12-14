local Http = require("core/http")
local Config = require("core/config")
local Player = require("core/player")
local Storage = require("core/storage")
local Theme = require("ui/theme")
local Components = require("ui/components")
local Icons = require("ui/icons")

local ImportsView = {}

local function trim(value)
	return tostring(value or ""):gsub("^%s+", ""):gsub("%s+$", "")
end

local function decodeQueryValue(value)
	return (value:gsub("%+", " "):gsub("%%(%x%x)", function(hex)
		return string.char(tonumber(hex, 16))
	end))
end

local function normalizePlaylistId(value)
	local raw = trim(value)
	if raw == "" then
		return ""
	end
	if raw:match("^https?://") then
		local list = raw:match("[?&]list=([^&#]+)")
		raw = list and decodeQueryValue(list) or ""
	elseif raw:find("?", 1, true) or raw:find("&", 1, true) then
		local query = raw:match("%?(.*)") or raw
		local list = query:match("[?&]?list=([^&#]+)")
		raw = list and decodeQueryValue(list) or raw
	end
	raw = trim(raw):gsub("^VL", "")
	if not raw:match("^[%w_%-]+$") or #raw < 6 then
		return ""
	end
	return raw
end

local function setChipState(button, label, active)
	Components.setChipSelected(button, active)
	label.TextColor3 = active and Theme.Colors.PillActiveText or Theme.Colors.TextPrimary
end

function ImportsView.create(parent, callbacks)
	callbacks = callbacks or {}

	local root = Instance.new("Frame")
	root.Name = "ImportsView"
	root.Size = UDim2.fromScale(1, 1)
	root.BackgroundTransparency = 1
	root.ClipsDescendants = true
	root.Visible = false
	root.Parent = parent

	local scroll = Instance.new("ScrollingFrame")
	scroll.Name = "ImportsScroll"
	scroll.Size = UDim2.fromScale(1, 1)
	scroll.BackgroundTransparency = 1
	scroll.BorderSizePixel = 0
	scroll.ClipsDescendants = true
	scroll.ScrollBarThickness = 4
	scroll.ScrollBarImageColor3 = Theme.Colors.TextMuted
	scroll.ScrollBarImageTransparency = 0.72
	scroll.CanvasSize = UDim2.new(0, 0, 0, 0)
	scroll.AutomaticCanvasSize = Enum.AutomaticSize.Y
	scroll.Parent = root
	Components.padding(scroll, 20, 24, Theme.Layout.BottomScrollPad, 24)
	Components.listLayout(scroll, Enum.FillDirection.Vertical, 14)

	local heading = Components.label(scroll, "Imports", 26, "Bold", Theme.Colors.TextPrimary)
	heading.LayoutOrder = 0
	heading.Size = UDim2.new(1, 0, 0, 34)

	local form = Instance.new("Frame")
	form.Name = "ImportForm"
	form.LayoutOrder = 1
	form.Size = UDim2.new(1, 0, 0, 0)
	form.AutomaticSize = Enum.AutomaticSize.Y
	form.BackgroundTransparency = 1
	form.Parent = scroll
	Components.listLayout(form, Enum.FillDirection.Vertical, 12)

	local sourceRow = Instance.new("Frame")
	sourceRow.LayoutOrder = 1
	sourceRow.Size = UDim2.new(1, 0, 0, 40)
	sourceRow.BackgroundTransparency = 1
	sourceRow.Parent = form

	local urlBox = Instance.new("TextBox")
	urlBox.Name = "PlaylistInput"
	urlBox.Size = UDim2.new(1, -166, 1, 0)
	urlBox.BackgroundColor3 = Theme.Colors.BgElevated
	urlBox.Text = ""
	urlBox.PlaceholderText = "Paste a YouTube playlist link or playlist ID"
	urlBox.PlaceholderColor3 = Theme.Colors.TextMuted
	urlBox.TextColor3 = Theme.Colors.TextPrimary
	urlBox.TextSize = 14
	urlBox.ClearTextOnFocus = false
	urlBox.TextXAlignment = Enum.TextXAlignment.Left
	urlBox.TextTruncate = Enum.TextTruncate.AtEnd
	urlBox.Parent = sourceRow
	Components.padding(urlBox, 0, 12, 0, 12)
	Components.corner(urlBox, Theme.Radii.Card)
	Components.stroke(urlBox, Theme.Colors.Divider, 0.88, 1)
	Theme.applyFont(urlBox, "Regular")

	local fetchButton = Components.pillChip(sourceRow, "Fetch Playlist", true, nil)
	fetchButton.AnchorPoint = Vector2.new(1, 0.5)
	fetchButton.Position = UDim2.new(1, -38, 0.5, 0)
	fetchButton.Size = UDim2.fromOffset(122, 34)

	local clearButton = Components.iconButton(sourceRow, "close", 32, 16, nil, Theme.Colors.TextMuted)
	clearButton.AnchorPoint = Vector2.new(1, 0.5)
	clearButton.Position = UDim2.new(1, 0, 0.5, 0)
	clearButton.Size = UDim2.fromOffset(32, 32)

	local normalizedLabel = Components.label(form, "Playlist ID will appear here", 12, "Regular", Theme.Colors.TextMuted)
	normalizedLabel.LayoutOrder = 2
	normalizedLabel.Size = UDim2.new(1, 0, 0, 18)

	local statusLabel = Components.label(form, "Paste a playlist link or ID to get started.", 13, "Regular", Theme.Colors.TextSecondary)
	statusLabel.LayoutOrder = 3
	statusLabel.Size = UDim2.new(1, 0, 0, 20)

	local preview = Instance.new("Frame")
	preview.Name = "PlaylistPreview"
	preview.LayoutOrder = 4
	preview.Size = UDim2.new(1, 0, 0, 92)
	preview.BackgroundColor3 = Theme.Colors.BgElevated
	preview.Visible = false
	preview.Parent = form
	Components.corner(preview, Theme.Radii.Card)
	Components.stroke(preview, Theme.Colors.Divider, 0.9, 1)

	local previewThumb = Instance.new("ImageLabel")
	previewThumb.Position = UDim2.fromOffset(10, 10)
	previewThumb.Size = UDim2.fromOffset(72, 72)
	previewThumb.BackgroundColor3 = Theme.Colors.BgSkeleton
	previewThumb.ScaleType = Enum.ScaleType.Crop
	previewThumb.Parent = preview
	Components.corner(previewThumb, Theme.Radii.Card)

	local previewTitle = Components.label(preview, "", 17, "Bold", Theme.Colors.TextPrimary)
	previewTitle.Position = UDim2.fromOffset(96, 14)
	previewTitle.Size = UDim2.new(1, -112, 0, 24)

	local previewAuthor = Components.label(preview, "", 13, "Regular", Theme.Colors.TextSecondary)
	previewAuthor.Position = UDim2.fromOffset(96, 42)
	previewAuthor.Size = UDim2.new(1, -112, 0, 18)

	local previewCount = Components.label(preview, "", 12, "Medium", Theme.Colors.TextMuted)
	previewCount.Position = UDim2.fromOffset(96, 64)
	previewCount.Size = UDim2.new(1, -112, 0, 16)

	local selectionPanel = Instance.new("Frame")
	selectionPanel.Name = "SelectionPanel"
	selectionPanel.LayoutOrder = 5
	selectionPanel.Size = UDim2.new(1, 0, 0, 0)
	selectionPanel.AutomaticSize = Enum.AutomaticSize.Y
	selectionPanel.BackgroundTransparency = 1
	selectionPanel.Visible = false
	selectionPanel.Parent = form
	Components.listLayout(selectionPanel, Enum.FillDirection.Vertical, 8)

	local toolbar = Instance.new("Frame")
	toolbar.LayoutOrder = 1
	toolbar.Size = UDim2.new(1, 0, 0, 36)
	toolbar.BackgroundTransparency = 1
	toolbar.Parent = selectionPanel
	Components.listLayout(toolbar, Enum.FillDirection.Horizontal, 6, Enum.HorizontalAlignment.Left, Enum.VerticalAlignment.Center)

	local bulkButtons = {}
for _, spec in ipairs({
	{ name = "Select All", key = "all" },
	{ name = "Clear", key = "clear" },
	{ name = "Invert", key = "invert" },
}) do
	local button = Components.pillChip(toolbar, spec.name, false, nil)
	button.Size = UDim2.fromOffset(0, 30)
	bulkButtons[spec.key] = button
end

	local filterBox = Instance.new("TextBox")
	filterBox.Name = "PlaylistFilter"
	filterBox.LayoutOrder = 4
	filterBox.Size = UDim2.new(1, -288, 0, 30)
	filterBox.BackgroundColor3 = Theme.Colors.BgElevated
	filterBox.Text = ""
	filterBox.PlaceholderText = "Filter tracks"
	filterBox.PlaceholderColor3 = Theme.Colors.TextMuted
	filterBox.TextColor3 = Theme.Colors.TextPrimary
	filterBox.TextSize = 12
	filterBox.ClearTextOnFocus = false
	filterBox.TextXAlignment = Enum.TextXAlignment.Left
	filterBox.TextTruncate = Enum.TextTruncate.AtEnd
	filterBox.Parent = toolbar
	Components.padding(filterBox, 0, 10, 0, 10)
	Components.corner(filterBox, Theme.Radii.Pill)
	Theme.applyFont(filterBox, "Regular")

	local rangeRow = Instance.new("Frame")
	rangeRow.LayoutOrder = 2
	rangeRow.Size = UDim2.new(1, 0, 0, 34)
	rangeRow.BackgroundTransparency = 1
	rangeRow.Parent = selectionPanel

	local rangeLabel = Components.label(rangeRow, "Select range", 12, "Medium", Theme.Colors.TextSecondary)
	rangeLabel.Size = UDim2.fromOffset(88, 30)

	local rangeBox = Instance.new("TextBox")
	rangeBox.Size = UDim2.fromOffset(116, 30)
	rangeBox.Position = UDim2.fromOffset(94, 0)
	rangeBox.BackgroundColor3 = Theme.Colors.BgElevated
	rangeBox.Text = ""
	rangeBox.PlaceholderText = "1-20 or 20"
	rangeBox.PlaceholderColor3 = Theme.Colors.TextMuted
	rangeBox.TextColor3 = Theme.Colors.TextPrimary
	rangeBox.TextSize = 12
	rangeBox.ClearTextOnFocus = false
	rangeBox.Parent = rangeRow
	Components.padding(rangeBox, 0, 9, 0, 9)
	Components.corner(rangeBox, Theme.Radii.Card)
	Theme.applyFont(rangeBox, "Regular")

	local rangeButton = Components.pillChip(rangeRow, "Apply", false, nil)
	rangeButton.Position = UDim2.fromOffset(218, 0)
	rangeButton.Size = UDim2.fromOffset(68, 30)

	local destinationHeader = Components.label(selectionPanel, "Save selected tracks to", 14, "Medium", Theme.Colors.TextPrimary)
	destinationHeader.LayoutOrder = 3
	destinationHeader.Size = UDim2.new(1, 0, 0, 20)

	local destinationModes = Instance.new("Frame")
	destinationModes.LayoutOrder = 4
	destinationModes.Size = UDim2.new(1, 0, 0, 34)
	destinationModes.BackgroundTransparency = 1
	destinationModes.Parent = selectionPanel
	Components.listLayout(destinationModes, Enum.FillDirection.Horizontal, 8)

	local newModeButton, newModeLabel = Components.pillChip(destinationModes, "New playlist", true, nil)
	local existingModeButton, existingModeLabel = Components.pillChip(destinationModes, "Existing playlist", false, nil)
newModeButton.Size = UDim2.fromOffset(0, 30)
existingModeButton.Size = UDim2.fromOffset(0, 30)

	local newNameBox = Instance.new("TextBox")
	newNameBox.Name = "NewPlaylistName"
	newNameBox.LayoutOrder = 5
	newNameBox.Size = UDim2.new(1, 0, 0, 34)
	newNameBox.BackgroundColor3 = Theme.Colors.BgElevated
	newNameBox.Text = ""
	newNameBox.PlaceholderText = "New playlist name"
	newNameBox.PlaceholderColor3 = Theme.Colors.TextMuted
	newNameBox.TextColor3 = Theme.Colors.TextPrimary
	newNameBox.TextSize = 13
	newNameBox.ClearTextOnFocus = false
	newNameBox.TextXAlignment = Enum.TextXAlignment.Left
	newNameBox.Parent = selectionPanel
	Components.padding(newNameBox, 0, 10, 0, 10)
	Components.corner(newNameBox, Theme.Radii.Card)
	Theme.applyFont(newNameBox, "Regular")

	local targetScroll = Instance.new("ScrollingFrame")
	targetScroll.Name = "PlaylistTargets"
	targetScroll.LayoutOrder = 6
	targetScroll.Size = UDim2.new(1, 0, 0, 38)
	targetScroll.BackgroundTransparency = 1
	targetScroll.BorderSizePixel = 0
	targetScroll.ClipsDescendants = true
	targetScroll.ScrollBarThickness = 2
	targetScroll.ScrollBarImageColor3 = Theme.Colors.TextMuted
	targetScroll.ScrollingDirection = Enum.ScrollingDirection.X
	targetScroll.AutomaticCanvasSize = Enum.AutomaticSize.X
	targetScroll.CanvasSize = UDim2.new(0, 0, 0, 0)
	targetScroll.Visible = false
	targetScroll.Parent = selectionPanel
	Components.listLayout(targetScroll, Enum.FillDirection.Horizontal, 8)

	local optionsRow = Instance.new("Frame")
	optionsRow.LayoutOrder = 7
	optionsRow.Size = UDim2.new(1, 0, 0, 34)
	optionsRow.BackgroundTransparency = 1
	optionsRow.Parent = selectionPanel
	Components.listLayout(optionsRow, Enum.FillDirection.Horizontal, 8)

	local skipDuplicates = true
	local autoCache = false
	local skipButton, skipLabel = Components.pillChip(optionsRow, "Skip duplicates: On", true, nil)
	local cacheButton, cacheLabel = Components.pillChip(optionsRow, "Auto-cache MP3: Off", false, nil)
skipButton.Size = UDim2.fromOffset(0, 30)
cacheButton.Size = UDim2.fromOffset(0, 30)

	local actionRow = Instance.new("Frame")
	actionRow.LayoutOrder = 8
	actionRow.Size = UDim2.new(1, 0, 0, 0)
	actionRow.AutomaticSize = Enum.AutomaticSize.Y
	actionRow.BackgroundTransparency = 1
	actionRow.Parent = selectionPanel
	Components.listLayout(actionRow, Enum.FillDirection.Horizontal, 8)
	actionRow:FindFirstChildOfClass("UIListLayout").Wraps = true

	local playSelectedButton = Components.pillChip(actionRow, "Play Selected", false, nil)
playSelectedButton.Size = UDim2.fromOffset(0, 34)
local queueSelectedButton = Components.pillChip(actionRow, "Add to Queue", false, nil)
queueSelectedButton.Size = UDim2.fromOffset(0, 34)
local importButton, importButtonLabel = Components.pillChip(actionRow, "Import Selected (0)", true, nil)
importButton.Size = UDim2.fromOffset(0, 34)

	local progressText = Components.label(selectionPanel, "", 12, "Medium", Theme.Colors.TextSecondary)
	progressText.LayoutOrder = 9
	progressText.Size = UDim2.new(1, 0, 0, 18)

	local progressBack = Instance.new("Frame")
	progressBack.LayoutOrder = 10
	progressBack.Size = UDim2.new(1, 0, 0, 4)
	progressBack.BackgroundColor3 = Theme.Colors.BgElevated
	progressBack.Visible = false
	progressBack.Parent = selectionPanel
	Components.corner(progressBack, Theme.Radii.Pill)

	local progressFill = Instance.new("Frame")
	progressFill.Size = UDim2.new(0, 0, 1, 0)
	progressFill.BackgroundColor3 = Theme.Colors.ProgressRed
	progressFill.Parent = progressBack
	Components.corner(progressFill, Theme.Radii.Pill)

	local trackList = Instance.new("ScrollingFrame")
	trackList.Name = "PlaylistTracks"
	trackList.LayoutOrder = 11
	trackList.Size = UDim2.new(1, 0, 0, 260)
	trackList.BackgroundColor3 = Theme.Colors.BgPrimary
	trackList.BackgroundTransparency = 0.18
	trackList.BorderSizePixel = 0
	trackList.ClipsDescendants = true
	trackList.ScrollBarThickness = 4
	trackList.ScrollBarImageColor3 = Theme.Colors.TextMuted
	trackList.AutomaticCanvasSize = Enum.AutomaticSize.Y
	trackList.CanvasSize = UDim2.new(0, 0, 0, 0)
	trackList.Parent = selectionPanel
	Components.corner(trackList, Theme.Radii.Card)
	Components.padding(trackList, 6, 8, 8, 8)
	Components.listLayout(trackList, Enum.FillDirection.Vertical, 2)

	local detail = Instance.new("Frame")
	detail.Name = "OnlinePlaylistDetail"
	detail.LayoutOrder = 1
	detail.Size = UDim2.new(1, 0, 0, 0)
	detail.AutomaticSize = Enum.AutomaticSize.Y
	detail.BackgroundTransparency = 1
	detail.Visible = false
	detail.Parent = scroll
	Components.listLayout(detail, Enum.FillDirection.Vertical, 12)

	local detailBack, detailBackLabel = Components.pillChip(detail, "Back to Imports", false, nil)
	detailBack.LayoutOrder = 1
	detailBack.Size = UDim2.fromOffset(0, 32)

	local detailHero = Instance.new("Frame")
	detailHero.LayoutOrder = 2
	detailHero.Size = UDim2.new(1, 0, 0, 132)
	detailHero.BackgroundColor3 = Theme.Colors.BgElevated
	detailHero.Parent = detail
	Components.corner(detailHero, Theme.Radii.Card)
	Components.stroke(detailHero, Theme.Colors.Divider, 0.9, 1)

	local detailThumb = Instance.new("ImageLabel")
	detailThumb.Position = UDim2.fromOffset(12, 12)
	detailThumb.Size = UDim2.fromOffset(108, 108)
	detailThumb.BackgroundColor3 = Theme.Colors.BgSkeleton
	detailThumb.ScaleType = Enum.ScaleType.Crop
	detailThumb.Parent = detailHero
	Components.corner(detailThumb, Theme.Radii.Card)

	local detailTitle = Components.label(detailHero, "", 21, "Bold", Theme.Colors.TextPrimary)
	detailTitle.Position = UDim2.fromOffset(136, 18)
	detailTitle.Size = UDim2.new(1, -152, 0, 28)

	local detailMeta = Components.label(detailHero, "", 13, "Regular", Theme.Colors.TextSecondary)
	detailMeta.Position = UDim2.fromOffset(136, 50)
	detailMeta.Size = UDim2.new(1, -152, 0, 20)

	local detailDescription = Components.label(detailHero, "", 12, "Regular", Theme.Colors.TextMuted)
	detailDescription.Position = UDim2.fromOffset(136, 76)
	detailDescription.Size = UDim2.new(1, -152, 0, 40)
	detailDescription.TextWrapped = true

	local detailActions = Instance.new("Frame")
	detailActions.LayoutOrder = 3
	detailActions.Size = UDim2.new(1, 0, 0, 36)
	detailActions.BackgroundTransparency = 1
	detailActions.Parent = detail
	Components.listLayout(detailActions, Enum.FillDirection.Horizontal, 8)

	local detailPlay = Components.pillChip(detailActions, "Play all", true, nil)
detailPlay.Size = UDim2.fromOffset(0, 32)
local detailShuffle = Components.pillChip(detailActions, "Shuffle", false, nil)
detailShuffle.Size = UDim2.fromOffset(0, 32)
local detailSave = Components.pillChip(detailActions, "Save to Library", false, nil)
detailSave.Size = UDim2.fromOffset(0, 32)
local detailImport = Components.pillChip(detailActions, "Open in Imports", false, nil)
detailImport.Size = UDim2.fromOffset(0, 32)
local detailQueue = Components.pillChip(detailActions, "Add all to Queue", false, nil)
detailQueue.Size = UDim2.fromOffset(0, 32)

	local detailProgress = Components.label(detail, "", 12, "Medium", Theme.Colors.TextSecondary)
	detailProgress.LayoutOrder = 4
	detailProgress.Size = UDim2.new(1, 0, 0, 18)

	local detailTrackList = Instance.new("ScrollingFrame")
	detailTrackList.Name = "OnlinePlaylistTracks"
	detailTrackList.LayoutOrder = 5
	detailTrackList.Size = UDim2.new(1, 0, 0, 300)
	detailTrackList.BackgroundColor3 = Theme.Colors.BgPrimary
	detailTrackList.BackgroundTransparency = 0.18
	detailTrackList.BorderSizePixel = 0
	detailTrackList.ClipsDescendants = true
	detailTrackList.ScrollBarThickness = 4
	detailTrackList.ScrollBarImageColor3 = Theme.Colors.TextMuted
	detailTrackList.AutomaticCanvasSize = Enum.AutomaticSize.Y
	detailTrackList.CanvasSize = UDim2.new(0, 0, 0, 0)
	detailTrackList.Parent = detail
	Components.corner(detailTrackList, Theme.Radii.Card)
	Components.padding(detailTrackList, 6, 8, 8, 8)
	Components.listLayout(detailTrackList, Enum.FillDirection.Vertical, 2)

	local currentPlaylist = nil
	local selected = {}
	local trackRows = {}
	local selectedTarget = "liked"
	local destinationMode = "new"
	local renderToken = 0
	local fetchToken = 0
	local isOnlineOverlay = false

	local function clearRows(list)
		for _, child in ipairs(list:GetChildren()) do
			if not child:IsA("UIListLayout") and not child:IsA("UIPadding") then
				child:Destroy()
			end
		end
	end

	local function selectedTracks()
		local out = {}
		for index, track in ipairs(currentPlaylist and currentPlaylist.tracks or {}) do
			if selected[index] then
				out[#out + 1] = track
			end
		end
		return out
	end

	local function updateSelectedCount()
		local count = #selectedTracks()
		importButtonLabel.Text = string.format("Import Selected (%d)", count)
	end

	local function applyFilter()
		local query = string.lower(trim(filterBox.Text))
		for _, record in ipairs(trackRows) do
			local text = string.lower((record.track.title or "") .. " " .. (record.track.artist or ""))
			record.row.Visible = query == "" or string.find(text, query, 1, true) ~= nil
		end
	end

	local function buildTrackRow(list, track, index, token, withCheckbox, collectionTracks)
		local row = Instance.new("TextButton")
		row.Name = "Track_" .. tostring(index)
		row.Size = UDim2.new(1, 0, 0, 54)
		row.BackgroundColor3 = Theme.Colors.SurfaceHover
		row.BackgroundTransparency = 1
		row.Text = ""
		row.AutoButtonColor = false
		row.ClipsDescendants = true
		Components.corner(row, Theme.Radii.Card)

		local thumb = Instance.new("ImageLabel")
		thumb.Position = UDim2.fromOffset(8, 6)
		thumb.Size = UDim2.fromOffset(42, 42)
		thumb.BackgroundColor3 = Theme.Colors.BgCard
		thumb.ScaleType = Enum.ScaleType.Crop
		thumb.Parent = row
		Components.corner(thumb, Theme.Radii.MiniThumb)

		local title = Components.label(row, track.title or "Unknown", 13, "Medium", Theme.Colors.TextPrimary)
		title.Position = UDim2.fromOffset(60, 7)
		title.Size = UDim2.new(1, withCheckbox and -150 or -120, 0, 19)

		local artist = Components.label(row, track.artist or "Unknown Artist", 11, "Regular", Theme.Colors.TextSecondary)
		artist.Position = UDim2.fromOffset(60, 29)
		artist.Size = UDim2.new(1, withCheckbox and -150 or -120, 0, 16)

		local time = Components.label(row, track.duration or "", 11, "Regular", Theme.Colors.TextMuted)
		time.AnchorPoint = Vector2.new(1, 0.5)
		time.Position = UDim2.new(1, withCheckbox and -42 or -12, 0.5, 0)
		time.Size = UDim2.fromOffset(46, 18)
		time.TextXAlignment = Enum.TextXAlignment.Right

		local checkButton = nil
		local checkIcon = nil
		if withCheckbox then
			checkButton = Instance.new("TextButton")
			checkButton.AnchorPoint = Vector2.new(1, 0.5)
			checkButton.Position = UDim2.new(1, -10, 0.5, 0)
			checkButton.Size = UDim2.fromOffset(24, 24)
			checkButton.BackgroundColor3 = selected[index] and Theme.Colors.AccentRed or Theme.Colors.BgElevated
			checkButton.BackgroundTransparency = selected[index] and 0 or 0.1
			checkButton.Text = ""
			checkButton.AutoButtonColor = false
			checkButton.Parent = row
			Components.corner(checkButton, Theme.Radii.Pill)
			checkIcon = Instance.new("ImageLabel")
			checkIcon.AnchorPoint = Vector2.new(0.5, 0.5)
			checkIcon.Position = UDim2.fromScale(0.5, 0.5)
			checkIcon.Size = UDim2.fromOffset(15, 15)
			checkIcon.BackgroundTransparency = 1
			checkIcon.ImageTransparency = selected[index] and 0 or 1
			checkIcon.Parent = checkButton
			Icons.apply(checkIcon, "check", Color3.new(1, 1, 1))
		end

		local function toggleSelection()
			selected[index] = not selected[index]
			if checkButton and checkIcon then
				checkButton.BackgroundColor3 = selected[index] and Theme.Colors.AccentRed or Theme.Colors.BgElevated
				checkButton.BackgroundTransparency = selected[index] and 0 or 0.1
				checkIcon.ImageTransparency = selected[index] and 0 or 1
			end
			updateSelectedCount()
		end

		row.MouseEnter:Connect(function()
			Components.tween(row, Theme.Tweens.Fast, { BackgroundTransparency = 0.92 })
		end)
		row.MouseLeave:Connect(function()
			Components.tween(row, Theme.Tweens.Fast, { BackgroundTransparency = 1 })
		end)
		if withCheckbox then
			row.MouseButton1Click:Connect(toggleSelection)
			checkButton.MouseButton1Click:Connect(toggleSelection)
		else
			row.MouseButton1Click:Connect(function()
			Player.playTrack(track, collectionTracks, index)
			end)
		end

		row.Parent = list
		Player.loadThumb(track.id, track.thumbnail, thumb)
		if withCheckbox then
			table.insert(trackRows, { row = row, track = track, index = index })
		end
		return row
	end

	local function renderTracks(list, tracks, withCheckbox, token)
		clearRows(list)
		if withCheckbox then trackRows = {} end
		for index, track in ipairs(tracks or {}) do
			if token ~= renderToken or not list.Parent then return end
			buildTrackRow(list, track, index, token, withCheckbox, tracks)
			if index % 20 == 0 then
				task.wait()
			end
		end
		if withCheckbox then
			applyFilter()
			updateSelectedCount()
		end
	end

	local function updatePreview(data)
		preview.Visible = data ~= nil
		selectionPanel.Visible = data ~= nil
		if not data then return end
		previewTitle.Text = data.title or "Untitled playlist"
		previewAuthor.Text = data.author or "YouTube Music"
		previewCount.Text = string.format("%d tracks found", tonumber(data.trackCount) or #(data.tracks or {}))
		newNameBox.Text = data.title or "YouTube playlist"
		Player.loadThumb(data.id, data.thumbnail, previewThumb)
	end

	local function fetchPlaylist(input, onComplete)
		local id = normalizePlaylistId(input)
		if id == "" then
			statusLabel.Text = "Enter a valid playlist ID or a YouTube playlist URL."
			return
		end
		fetchToken += 1
		local token = fetchToken
		normalizedLabel.Text = "Playlist ID: " .. id
		statusLabel.Text = "Fetching playlist…"
		selectionPanel.Visible = false
		preview.Visible = false
		task.spawn(function()
			local url = Config.WORKER_URL .. "/playlist?list=" .. Http.urlEncode(id)
			local data = Http.getJson(url)
			if token ~= fetchToken or not root.Parent then return end
			if not data or type(data.tracks) ~= "table" then
				statusLabel.Text = "Could not load this playlist. Check the link or try again."
				return
			end
			data.id = data.id or id
			data.tracks = data.tracks or {}
			currentPlaylist = data
			selected = {}
			for index = 1, #data.tracks do selected[index] = true end
			filterBox.Text = ""
			statusLabel.Text = "Playlist ready. Choose tracks and where to save them."
			updatePreview(data)
			renderToken += 1
			local rowToken = renderToken
			task.spawn(function()
				renderTracks(trackList, data.tracks, true, rowToken)
			end)
			if onComplete then onComplete(data) end
		end)
	end

	local function updateDestination()
		setChipState(newModeButton, newModeLabel, destinationMode == "new")
		setChipState(existingModeButton, existingModeLabel, destinationMode == "existing")
		newNameBox.Visible = destinationMode == "new"
		targetScroll.Visible = destinationMode == "existing"
	end

	local function refreshTargets()
		for _, child in ipairs(targetScroll:GetChildren()) do
			if not child:IsA("UIListLayout") then child:Destroy() end
		end
		local options = { { id = "liked", name = "Liked Music" } }
		for index, playlist in ipairs(Player.data.playlists or {}) do
			options[#options + 1] = { id = index, name = playlist.name or ("Playlist " .. index) }
		end
		for _, option in ipairs(options) do
			local active = option.id == selectedTarget
			local button, label = Components.pillChip(targetScroll, option.name, active, nil)
			button.Size = UDim2.fromOffset(0, 30)
			button.MouseButton1Click:Connect(function()
				selectedTarget = option.id
				refreshTargets()
			end)
		end
	end

	local function playTracks(tracks, shuffle)
		if #tracks == 0 then
			Player.toast("No tracks selected")
			return
		end
		local queue = table.clone(tracks)
		if shuffle then
			for index = #queue, 2, -1 do
				local other = math.random(1, index)
				queue[index], queue[other] = queue[other], queue[index]
			end
		end
		Player.playTrack(queue[1], queue, 1)
	end

	local function queueTracks(tracks)
		if #tracks == 0 then
			Player.toast("No tracks selected")
			return
		end
		for _, track in ipairs(tracks) do Player.addToQueue(track) end
	end

	local function importTracks(tracks, name, reportLabel)
		if #tracks == 0 then
			Player.toast("Select at least one track first")
			return
		end
		if destinationMode == "existing" and type(selectedTarget) == "number" and not Player.data.playlists[selectedTarget] then
			Player.toast("Choose a playlist that still exists")
			return
		end
		local targetMode = reportLabel == detailProgress and "new" or destinationMode
		local targetId = reportLabel == detailProgress and "liked" or selectedTarget
		local playlistIndex = nil
		if targetMode == "new" then
			playlistIndex = Player.createPlaylist(trim(name) ~= "" and trim(name) or (currentPlaylist and currentPlaylist.title) or "Imported playlist")
		elseif targetId ~= "liked" then
			playlistIndex = targetId
		end
		local targetPlaylist = playlistIndex and Player.data.playlists[playlistIndex] or nil
		local seen = {}
		if skipDuplicates then
			if targetId == "liked" and targetMode ~= "new" then
				for id in pairs(Player.data.liked or {}) do seen[id] = true end
			elseif targetPlaylist then
				for _, track in ipairs(targetPlaylist.tracks or {}) do seen[track.id] = true end
			end
		end

		task.spawn(function()
			local added = 0
			local skipped = 0
			for index, track in ipairs(tracks) do
				local duplicate = seen[track.id] == true
				if duplicate and skipDuplicates then
					skipped += 1
				else
					local copy = {
						id = track.id,
						title = track.title,
						artist = track.artist,
						album = track.album,
						duration = track.duration,
						thumbnail = track.thumbnail,
						isVideo = track.isVideo,
					}
					if targetMode == "existing" and targetId == "liked" then
						Player.data.liked[copy.id] = copy
					elseif targetPlaylist then
						targetPlaylist.tracks = targetPlaylist.tracks or {}
						table.insert(targetPlaylist.tracks, copy)
					end
					seen[track.id] = true
					added += 1
				end
				reportLabel.Text = string.format("Importing %d / %d", index, #tracks)
				progressBack.Visible = true
				progressFill.Size = UDim2.new(index / #tracks, 0, 1, 0)
				if index % 12 == 0 then task.wait() end
			end
			Storage.saveData(Player.data)
			if Player.notifyLibraryChanged then Player.notifyLibraryChanged() end
			if autoCache then
				task.spawn(function()
					for _, track in ipairs(tracks) do
						if not Player.isDownloaded(track.id) then
							local finished = false
						Player.downloadTrack(track, function() finished = true end)
						while not finished do task.wait(0.1) end
					end
					end
				end)
			end
			reportLabel.Text = string.format("Imported %d tracks; skipped %d duplicates.", added, skipped)
			progressFill.Size = UDim2.new(1, 0, 1, 0)
			Player.toast(string.format("Imported %d tracks", added))
			refreshTargets()
		end)
	end

	local function fillDetail(data)
		currentPlaylist = data
		detailTitle.Text = data.title or "YouTube playlist"
		detailMeta.Text = string.format("%s  •  %d tracks", data.author or "YouTube Music", tonumber(data.trackCount) or #(data.tracks or {}))
		detailDescription.Text = data.description or ""
		Player.loadThumb(data.id, data.thumbnail, detailThumb)
		detailProgress.Text = ""
		renderToken += 1
		local token = renderToken
		task.spawn(function()
			renderTracks(detailTrackList, data.tracks or {}, false, token)
		end)
	end

	local function showOnlinePlaylist(item, openAsOverlay)
		local id = (item and (item.playlistId or item.browseId or item.id)) or ""
		isOnlineOverlay = openAsOverlay == true
		if isOnlineOverlay then root.Visible = true end
		heading.Visible = not isOnlineOverlay
		detailBackLabel.Text = isOnlineOverlay and "Back" or "Back to Imports"
		form.Visible = false
		detail.Visible = true
		statusLabel.Text = "Loading playlist…"
		fetchPlaylist(id, function(data)
			if not root.Parent then return end
			fillDetail(data)
		end)
		detailProgress.Text = "Loading playlist…"
		scroll.CanvasPosition = Vector2.zero
	end

	local function openImportWithPlaylist()
		if not currentPlaylist then return end
		isOnlineOverlay = false
		heading.Visible = true
		detail.Visible = false
		form.Visible = true
		urlBox.Text = currentPlaylist.id or ""
		selected = {}
		for index = 1, #(currentPlaylist.tracks or {}) do selected[index] = true end
		updatePreview(currentPlaylist)
		renderToken += 1
		local token = renderToken
		task.spawn(function() renderTracks(trackList, currentPlaylist.tracks or {}, true, token) end)
		scroll.CanvasPosition = Vector2.zero
	end

	local function setInputHint()
		local id = normalizePlaylistId(urlBox.Text)
		normalizedLabel.Text = id ~= "" and ("Playlist ID: " .. id) or "Supported: playlist links, watch links with list=, or raw IDs"
	end

	local function applyRange()
		local raw = trim(rangeBox.Text)
		local first, last = raw:match("^(%d+)%s*[-–]%s*(%d+)$")
		if first and last then
			first, last = tonumber(first), tonumber(last)
		else
			local count = tonumber(raw)
			if not count then
				Player.toast("Enter a range such as 1-20 or a first-track count")
				return
			end
			first, last = 1, math.floor(count)
		end
		if not first or not last then return end
		first = math.max(1, math.min(first, last))
		last = math.min(#(currentPlaylist and currentPlaylist.tracks or {}), math.max(first, last))
		for index = 1, #(currentPlaylist and currentPlaylist.tracks or {}) do
			selected[index] = index >= first and index <= last
		end
		for _, record in ipairs(trackRows) do
			local button = record.row:FindFirstChildOfClass("TextButton")
			if button then
				button.BackgroundColor3 = selected[record.index] and Theme.Colors.AccentRed or Theme.Colors.BgElevated
				button.BackgroundTransparency = selected[record.index] and 0 or 0.1
				local icon = button:FindFirstChildOfClass("ImageLabel")
				if icon then icon.ImageTransparency = selected[record.index] and 0 or 1 end
			end
		end
		updateSelectedCount()
	end

	urlBox:GetPropertyChangedSignal("Text"):Connect(setInputHint)
	urlBox.FocusLost:Connect(function(enterPressed)
		if enterPressed then fetchPlaylist(urlBox.Text) end
	end)
	fetchButton.MouseButton1Click:Connect(function() fetchPlaylist(urlBox.Text) end)
	clearButton.MouseButton1Click:Connect(function()
		fetchToken += 1
		renderToken += 1
		urlBox.Text = ""
		filterBox.Text = ""
		rangeBox.Text = ""
		currentPlaylist = nil
		selected = {}
		statusLabel.Text = "Paste a playlist link or ID to get started."
		preview.Visible = false
		selectionPanel.Visible = false
		clearRows(trackList)
	end)

	bulkButtons.all.MouseButton1Click:Connect(function()
		for index = 1, #(currentPlaylist and currentPlaylist.tracks or {}) do selected[index] = true end
		for _, record in ipairs(trackRows) do
			local button = record.row:FindFirstChildOfClass("TextButton")
			if button then
				button.BackgroundColor3 = Theme.Colors.AccentRed
				button.BackgroundTransparency = 0
				local icon = button:FindFirstChildOfClass("ImageLabel")
				if icon then icon.ImageTransparency = 0 end
			end
		end
		updateSelectedCount()
	end)
	bulkButtons.clear.MouseButton1Click:Connect(function()
		for index = 1, #(currentPlaylist and currentPlaylist.tracks or {}) do selected[index] = false end
		for _, record in ipairs(trackRows) do
			local button = record.row:FindFirstChildOfClass("TextButton")
			if button then
				button.BackgroundColor3 = Theme.Colors.BgElevated
				button.BackgroundTransparency = 0.1
				local icon = button:FindFirstChildOfClass("ImageLabel")
				if icon then icon.ImageTransparency = 1 end
			end
		end
		updateSelectedCount()
	end)
	bulkButtons.invert.MouseButton1Click:Connect(function()
		for _, record in ipairs(trackRows) do
			selected[record.index] = not selected[record.index]
			local button = record.row:FindFirstChildOfClass("TextButton")
			if button then
				button.BackgroundColor3 = selected[record.index] and Theme.Colors.AccentRed or Theme.Colors.BgElevated
				button.BackgroundTransparency = selected[record.index] and 0 or 0.1
				local icon = button:FindFirstChildOfClass("ImageLabel")
				if icon then icon.ImageTransparency = selected[record.index] and 0 or 1 end
			end
		end
		updateSelectedCount()
	end)
	filterBox:GetPropertyChangedSignal("Text"):Connect(applyFilter)
	rangeButton.MouseButton1Click:Connect(applyRange)
	newModeButton.MouseButton1Click:Connect(function()
		destinationMode = "new"
		updateDestination()
	end)
	existingModeButton.MouseButton1Click:Connect(function()
		destinationMode = "existing"
		updateDestination()
	end)
	skipButton.MouseButton1Click:Connect(function()
		skipDuplicates = not skipDuplicates
		skipLabel.Text = "Skip duplicates: " .. (skipDuplicates and "On" or "Off")
		setChipState(skipButton, skipLabel, skipDuplicates)
	end)
	cacheButton.MouseButton1Click:Connect(function()
		autoCache = not autoCache
		cacheLabel.Text = "Auto-cache MP3: " .. (autoCache and "On" or "Off")
		setChipState(cacheButton, cacheLabel, autoCache)
	end)
	playSelectedButton.MouseButton1Click:Connect(function() playTracks(selectedTracks(), false) end)
	queueSelectedButton.MouseButton1Click:Connect(function() queueTracks(selectedTracks()) end)
	importButton.MouseButton1Click:Connect(function()
		importTracks(selectedTracks(), newNameBox.Text, progressText)
	end)
	detailBack.MouseButton1Click:Connect(function()
		if isOnlineOverlay then
			isOnlineOverlay = false
			heading.Visible = true
			root.Visible = false
		else
			detail.Visible = false
			form.Visible = true
			scroll.CanvasPosition = Vector2.zero
		end
	end)
	detailPlay.MouseButton1Click:Connect(function()
		playTracks(currentPlaylist and currentPlaylist.tracks or {}, false)
	end)
	detailShuffle.MouseButton1Click:Connect(function()
		playTracks(currentPlaylist and currentPlaylist.tracks or {}, true)
	end)
	detailQueue.MouseButton1Click:Connect(function()
		queueTracks(currentPlaylist and currentPlaylist.tracks or {})
	end)
	detailSave.MouseButton1Click:Connect(function()
		importTracks(currentPlaylist and currentPlaylist.tracks or {}, currentPlaylist and currentPlaylist.title or "Imported playlist", detailProgress)
	end)
	detailImport.MouseButton1Click:Connect(function()
		if isOnlineOverlay and callbacks.onOpenImports then
			callbacks.onOpenImports(currentPlaylist and currentPlaylist.id or "")
		else
			openImportWithPlaylist()
		end
	end)

	updateDestination()
	refreshTargets()
	setInputHint()

	return {
		frame = root,
		applyResponsive = function(windowWidth)
			trackList.Size = UDim2.new(1, 0, 0, windowWidth < 780 and 210 or 260)
			detailTrackList.Size = UDim2.new(1, 0, 0, windowWidth < 780 and 210 or 260)
		end,
		showPlaylist = showOnlinePlaylist,
		playPlaylist = function(item, shuffle)
			local id = (item and (item.playlistId or item.browseId or item.id)) or ""
			fetchPlaylist(id, function(data) playTracks(data.tracks or {}, shuffle == true) end)
		end,
		openImport = function(input)
			isOnlineOverlay = false
			heading.Visible = true
			root.Visible = true
			if input and input ~= "" then urlBox.Text = input end
			detail.Visible = false
			form.Visible = true
			if input and input ~= "" then fetchPlaylist(input) end
		end,
		refreshTargets = refreshTargets,
		applyTheme = function()
			preview.BackgroundColor3 = Theme.Colors.BgElevated
			detailHero.BackgroundColor3 = Theme.Colors.BgElevated
			trackList.BackgroundColor3 = Theme.Colors.BgPrimary
			detailTrackList.BackgroundColor3 = Theme.Colors.BgPrimary
			progressFill.BackgroundColor3 = Theme.Colors.ProgressRed
			updateDestination()
		end,
	}
end

return ImportsView
