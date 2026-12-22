local Http = require("core/http")
local Config = require("core/config")
local Player = require("core/player")
local Theme = require("ui/theme")
local Icons = require("ui/icons")
local Components = require("ui/components")

local ExploreLibrary = {}

function ExploreLibrary.createExplore(parent, onMore, onCollectionOpen, onCollectionPlay)
	local scroll = Instance.new("ScrollingFrame")
	scroll.Name = "ExploreView"
	scroll.Size = UDim2.fromScale(1, 1)
	scroll.BackgroundTransparency = 1
	scroll.BorderSizePixel = 0
	scroll.ScrollBarThickness = 4
	scroll.ScrollBarImageColor3 = Theme.Colors.TextMuted
	scroll.ScrollBarImageTransparency = 0.75
	scroll.CanvasSize = UDim2.new(0, 0, 0, 0)
	scroll.AutomaticCanvasSize = Enum.AutomaticSize.Y
	scroll.Visible = false
	scroll.Parent = parent
	Components.padding(scroll, 22, 28, Theme.Layout.BottomScrollPad, 28)
	Components.listLayout(scroll, Enum.FillDirection.Vertical, 22)

	local body = Instance.new("Frame")
	body.Size = UDim2.new(1, 0, 0, 0)
	body.AutomaticSize = Enum.AutomaticSize.Y
	body.BackgroundTransparency = 1
	body.Parent = scroll
	Components.listLayout(body, Enum.FillDirection.Vertical, 26)

	local function clear()
		for _, c in ipairs(body:GetChildren()) do
			if not c:IsA("UIListLayout") then
				c:Destroy()
			end
		end
	end

	local loadMainExplore
	local loadMoodCategory

	local function renderSection(sec, order)
		local wrap = Instance.new("Frame")
		wrap.LayoutOrder = order
		wrap.Size = UDim2.new(1, 0, 0, 0)
		wrap.AutomaticSize = Enum.AutomaticSize.Y
		wrap.BackgroundTransparency = 1
		wrap.Parent = body
		Components.listLayout(wrap, Enum.FillDirection.Vertical, 12)

		local header = Instance.new("Frame")
		header.Size = UDim2.new(1, 0, 0, 30)
		header.BackgroundTransparency = 1
		header.Parent = wrap

		local h = Components.label(header, sec.title or "Explore", 21, "Bold", Theme.Colors.TextPrimary)
		h.Size = UDim2.new(1, -110, 1, 0)

		if sec.items and #sec.items > 0 then
			local playAll = Components.pillChip(header, "Play all", false, function()
				if sec.items[1].itemType and onCollectionPlay then
					onCollectionPlay(sec.items[1])
				else
					Player.playTrack(sec.items[1], sec.items, 1)
				end
			end)
			playAll.AnchorPoint = Vector2.new(1, 0.5)
			playAll.Position = UDim2.new(1, 0, 0.5, 0)
			playAll.Size = UDim2.fromOffset(0, 30)
		end

		if sec.layout == "grid" then
			local list = Instance.new("Frame")
			list.Size = UDim2.new(1, 0, 0, 0)
			list.AutomaticSize = Enum.AutomaticSize.Y
			list.BackgroundTransparency = 1
			list.Parent = wrap
			Components.listLayout(list, Enum.FillDirection.Vertical, 2)
			for i = 1, math.min(#sec.items, 15) do
				local item = sec.items[i]
				local isCur = Player.currentTrack and Player.currentTrack.id == item.id
				local r
				if item.itemType then
					r = Components.collectionRow(list, item, i, onCollectionOpen, onCollectionPlay, onCollectionOpen)
				else
					r = Components.trackRow(list, item, i, isCur, function()
						Player.playTrack(item, sec.items, i)
					end, onMore, {
						showIndex = true,
						inlineActions = true,
						onLike = function(tr)
							Player.toggleLike(tr)
						end,
					})
				end
				r.frame.LayoutOrder = i
				Player.loadThumb(item.id, item.thumbnail, r.thumb)
			end
		else
			local isVideo = tostring(sec.title or ""):lower():find("video", 1, true) ~= nil
			local cardH = isVideo and math.floor(Theme.Layout.CardThumbSize * 1.44 * 9 / 16) or Theme.Layout.CardThumbSize
			local shelf = Instance.new("ScrollingFrame")
			shelf.Size = UDim2.new(1, 0, 0, cardH + 64)
			shelf.BackgroundTransparency = 1
			shelf.BorderSizePixel = 0
			shelf.ScrollBarThickness = 3
			shelf.ScrollingDirection = Enum.ScrollingDirection.X
			shelf.CanvasSize = UDim2.new(0, 0, 0, 0)
			shelf.AutomaticCanvasSize = Enum.AutomaticSize.X
			shelf.Parent = wrap
			Components.listLayout(shelf, Enum.FillDirection.Horizontal, 16)
			Components.enableHorizontalWheel(shelf)

			for i, item in ipairs(sec.items or {}) do
				local playItem = function()
					if item.itemType and onCollectionPlay then
						onCollectionPlay(item)
					else
						Player.playTrack(item, sec.items, i)
					end
				end
				local card = Components.card(shelf, item, Theme.Layout.CardThumbSize, playItem, item.itemType and onCollectionOpen or onMore, {
					aspect16x9 = isVideo,
					onTitleClick = item.itemType and onCollectionOpen or nil,
				})
				card.frame.LayoutOrder = i
				Player.loadThumb(item.id, item.thumbnail, card.thumb, isVideo and 16 / 9 or 1)
			end
		end
	end

	loadMoodCategory = function(tile)
		clear()
		local backBtn = Components.pillChip(body, "<  Back to Explore", false, function()
			loadMainExplore()
		end)
		backBtn.LayoutOrder = 1

		local title = Components.label(body, tile.label or "Mood", 24, "Bold", Theme.Colors.TextPrimary)
		title.LayoutOrder = 2
		title.Size = UDim2.new(1, 0, 0, 32)

		task.spawn(function()
			local url = Config.WORKER_URL .. "/home?browseId=" .. Http.urlEncode(tile.browseId)
			if tile.params then
				url = url .. "&params=" .. Http.urlEncode(tile.params)
			end
			local data = Http.getJson(url)
			if not body.Parent then
				return
			end
			if not data or #(data.sections or {}) == 0 then
				local empty = Components.label(body, "No tracks in this category yet.", 14, "Regular", Theme.Colors.TextSecondary)
				empty.LayoutOrder = 3
				empty.Size = UDim2.new(1, 0, 0, 28)
				return
			end
			for i, sec in ipairs(data.sections) do
				renderSection(sec, i + 2)
			end
		end)
	end

	loadMainExplore = function()
		clear()
		local loading = Components.label(body, "Loading Explore...", 15, "Medium", Theme.Colors.TextSecondary)
		loading.Size = UDim2.new(1, 0, 0, 30)

		task.spawn(function()
			local data, chartsData, phonkData, indieData = nil, nil, nil, nil
			local pending = 4
			task.spawn(function()
				data = Http.getJson(Config.WORKER_URL .. "/home?browseId=FEmusic_explore")
				pending = pending - 1
			end)
			task.spawn(function()
				chartsData = Http.getJson(Config.WORKER_URL .. "/search?q=global+top+charts+2026&type=songs")
				pending = pending - 1
			end)
			task.spawn(function()
				phonkData = Http.getJson(Config.WORKER_URL .. "/search?q=electronic+phonk+synthwave&type=songs")
				pending = pending - 1
			end)
			task.spawn(function()
				indieData = Http.getJson(Config.WORKER_URL .. "/search?q=indie+alternative+chill&type=songs")
				pending = pending - 1
			end)
			while pending > 0 do
				task.wait(0.03)
			end
			if not body.Parent then
				return
			end
			clear()

			local nextOrder = 1
			local seenIds = {}
			local function dedupItems(items)
				local out = {}
				for _, it in ipairs(items or {}) do
					if it.id and not it.isVideo and not seenIds[it.id] then
						seenIds[it.id] = true
						table.insert(out, it)
					end
				end
				return out
			end

			if chartsData and chartsData.items then
				local items = dedupItems(chartsData.items)
				if #items > 0 then
					renderSection({ title = "Global Top Charts", layout = "grid", items = items }, nextOrder)
					nextOrder += 1
				end
			end

			if data and data.moods and #data.moods > 0 then
				local mWrap = Instance.new("Frame")
				mWrap.LayoutOrder = nextOrder
				mWrap.Size = UDim2.new(1, 0, 0, 0)
				mWrap.AutomaticSize = Enum.AutomaticSize.Y
				mWrap.BackgroundTransparency = 1
				mWrap.Parent = body
				Components.listLayout(mWrap, Enum.FillDirection.Vertical, 14)

				local mh = Components.label(mWrap, "Moods & genres", 21, "Bold", Theme.Colors.TextPrimary)
				mh.Size = UDim2.new(1, 0, 0, 28)

				local gridFrame = Instance.new("Frame")
				gridFrame.Size = UDim2.new(1, 0, 0, 0)
				gridFrame.AutomaticSize = Enum.AutomaticSize.Y
				gridFrame.BackgroundTransparency = 1
				gridFrame.Parent = mWrap

				local grid = Instance.new("UIGridLayout")
				grid.CellSize = UDim2.fromOffset(176, 48)
				grid.CellPadding = UDim2.fromOffset(12, 12)
				grid.SortOrder = Enum.SortOrder.LayoutOrder
				grid.Parent = gridFrame

				for idx, tile in ipairs(data.moods) do
					local tBtn = Components.moodTile(gridFrame, tile, loadMoodCategory)
					tBtn.LayoutOrder = idx
				end
				nextOrder += 1
			end

			if phonkData and phonkData.items then
				local items = dedupItems(phonkData.items)
				if #items > 0 then
					renderSection({ title = "Electronic & Phonk", layout = "carousel", items = items }, nextOrder)
					nextOrder += 1
				end
			end

			if indieData and indieData.items then
				local items = dedupItems(indieData.items)
				if #items > 0 then
					renderSection({ title = "Indie & Chill", layout = "carousel", items = items }, nextOrder)
					nextOrder += 1
				end
			end

			for _, sec in ipairs((data and data.sections) or {}) do
				local lower = string.lower(tostring(sec.title or ""))
				if not lower:find("video", 1, true) then
					local items = dedupItems(sec.items)
					if #items > 0 then
						renderSection({ title = sec.title, layout = sec.layout, items = items }, nextOrder)
						nextOrder += 1
					end
				end
			end
		end)
	end

	return {
		frame = scroll,
		load = loadMainExplore,
	}
end

function ExploreLibrary.createLibrary(parent, callbacks)
	local onMore = callbacks and callbacks.onMore
	local onNewPlaylist = callbacks and callbacks.onNewPlaylist
	local onRenamePlaylist = callbacks and callbacks.onRenamePlaylist

	local scroll = Instance.new("ScrollingFrame")
	scroll.Name = "LibraryView"
	scroll.Size = UDim2.fromScale(1, 1)
	scroll.BackgroundTransparency = 1
	scroll.BorderSizePixel = 0
	scroll.ScrollBarThickness = 4
	scroll.ScrollBarImageColor3 = Theme.Colors.TextMuted
	scroll.ScrollBarImageTransparency = 0.75
	scroll.CanvasSize = UDim2.new(0, 0, 0, 0)
	scroll.AutomaticCanvasSize = Enum.AutomaticSize.Y
	scroll.Visible = false
	scroll.Parent = parent
	Components.padding(scroll, 22, 28, Theme.Layout.BottomScrollPad, 28)
	Components.listLayout(scroll, Enum.FillDirection.Vertical, 20)

	local headerBar = Instance.new("Frame")
	headerBar.LayoutOrder = 1
	headerBar.Size = UDim2.new(1, 0, 0, 42)
	headerBar.BackgroundTransparency = 1
	headerBar.Parent = scroll

	local tabs = Instance.new("Frame")
	tabs.Size = UDim2.new(1, -150, 1, 0)
	tabs.BackgroundTransparency = 1
	tabs.Parent = headerBar
	Components.listLayout(tabs, Enum.FillDirection.Horizontal, 10, Enum.HorizontalAlignment.Left, Enum.VerticalAlignment.Center)

	local newPlBtn = Components.pillChip(headerBar, "+  New playlist", true, function()
		if onNewPlaylist then
			onNewPlaylist()
		end
	end)
	newPlBtn.AnchorPoint = Vector2.new(1, 0.5)
	newPlBtn.Position = UDim2.new(1, 0, 0.5, 0)

	local body = Instance.new("Frame")
	body.LayoutOrder = 2
	body.Size = UDim2.new(1, 0, 0, 0)
	body.AutomaticSize = Enum.AutomaticSize.Y
	body.BackgroundTransparency = 1
	body.Parent = scroll
	Components.listLayout(body, Enum.FillDirection.Vertical, 18)

	local activeTab = "playlists" -- "playlists" | "liked" | "history" | "downloads"
	local activeDetail = nil -- { kind = "liked" } | { kind = "playlist", index = idx }

	local function buildCollage(container, tracks, sizePx)
		local box = Instance.new("Frame")
		box.Size = UDim2.fromOffset(sizePx, sizePx)
		box.BackgroundColor3 = Theme.Colors.BgCard
		box.ClipsDescendants = true
		box.BorderSizePixel = 0
		box.Parent = container
		Components.corner(box, Theme.Radii.Card)

		local unique = {}
		local seen = {}
		for _, tr in ipairs(tracks or {}) do
			if tr.id and not seen[tr.id] then
				seen[tr.id] = true
				table.insert(unique, tr)
				if #unique == 4 then
					break
				end
			end
		end

		if #unique == 0 then
			local ic = Instance.new("ImageLabel")
			ic.AnchorPoint = Vector2.new(0.5, 0.5)
			ic.Position = UDim2.fromScale(0.5, 0.5)
			ic.Size = UDim2.fromOffset(math.floor(sizePx * 0.34), math.floor(sizePx * 0.34))
			ic.BackgroundTransparency = 1
			ic.Parent = box
			Icons.apply(ic, "music_note", Theme.Colors.TextMuted)
			return box
		elseif #unique < 4 then
			local img = Instance.new("ImageLabel")
			img.Size = UDim2.fromScale(1, 1)
			img.BackgroundTransparency = 1
			img.ScaleType = Enum.ScaleType.Crop
			img.Parent = box
			Player.loadThumb(unique[1].id, unique[1].thumbnail, img)
			return box
		end

		-- 2x2 collage
		local offsets = {
			UDim2.fromScale(0, 0),
			UDim2.fromScale(0.5, 0),
			UDim2.fromScale(0, 0.5),
			UDim2.fromScale(0.5, 0.5),
		}
		for q = 1, 4 do
			local tile = Instance.new("ImageLabel")
			tile.Position = offsets[q]
			tile.Size = UDim2.fromScale(0.5, 0.5)
			tile.BackgroundColor3 = Theme.Colors.BgSkeleton
			tile.BorderSizePixel = 0
			tile.ScaleType = Enum.ScaleType.Crop
			tile.Parent = box
			Player.loadThumb(unique[q].id, unique[q].thumbnail, tile)
		end
		return box
	end

	local refresh

	local activeTrackRows = {}
	local renderRev = 0

	local function updateActiveRows(cur)
		local curId = cur and cur.id or nil
		for _, entry in ipairs(activeTrackRows) do
			if entry.row and entry.row.setActive then
				entry.row.setActive(curId ~= nil and entry.id == curId)
			end
		end
	end

	local function renderRowsBatched(parentList, listItems, buildRowFn)
		renderRev += 1
		local myRev = renderRev
		local total = #listItems
		local firstBatch = math.min(total, 4)
		for i = 1, firstBatch do
			buildRowFn(i, listItems[i])
		end
		if total <= firstBatch then
			return
		end
		task.spawn(function()
			local i = firstBatch + 1
			while i <= total do
				task.wait()
				if renderRev ~= myRev or not parentList.Parent then
					return
				end
				local stopAt = math.min(total, i + 2)
				for j = i, stopAt do
					buildRowFn(j, listItems[j])
				end
				i = stopAt + 1
			end
		end)
	end

	local function renderTrackCollection(items, emptyText, opts)
		activeTrackRows = {}
		opts = opts or {}
		if #items == 0 then
			local empty = Components.label(body, emptyText, 14, "Regular", Theme.Colors.TextSecondary)
			empty.Size = UDim2.new(1, 0, 0, 32)
			return
		end

		local list = Instance.new("Frame")
		list.LayoutOrder = 3
		list.Size = UDim2.new(1, 0, 0, 0)
		list.AutomaticSize = Enum.AutomaticSize.Y
		list.BackgroundTransparency = 1
		list.Parent = body
		Components.listLayout(list, Enum.FillDirection.Vertical, 2)

		renderRowsBatched(list, items, function(i, tr)
			local isCur = Player.currentTrack and Player.currentTrack.id == tr.id
			local r = Components.trackRow(list, tr, i, isCur, function()
				Player.playTrack(tr, items, i)
			end, function(track, anchor)
				if onMore then
					onMore(track, anchor, opts.playlistIdx and { playlistIdx = opts.playlistIdx, trackIdx = i } or nil)
				end
			end, {
				showIndex = true,
				inlineActions = true,
				extraSub = opts.extraSub and opts.extraSub(tr) or nil,
				onLike = function(track)
					Player.toggleLike(track)
				end,
				onRemove = opts.onRemove and function(track, idx)
					opts.onRemove(track, idx)
				end or nil,
			})
			r.frame.LayoutOrder = i
			table.insert(activeTrackRows, { id = tr.id, row = r })
			Player.loadThumb(tr.id, tr.thumbnail, r.thumb)
		end)
	end

	local function renderDetail(title, desc, tracks, isLikedKind, plIdx, showBack)
		local Players = game:GetService("Players")
		if showBack ~= false then
			local topRow = Instance.new("Frame")
			topRow.LayoutOrder = 1
			topRow.Size = UDim2.new(1, 0, 0, 34)
			topRow.BackgroundTransparency = 1
			topRow.Parent = body
			Components.listLayout(topRow, Enum.FillDirection.Horizontal, 10)

			Components.pillChip(topRow, "<  Back to Library", false, function()
				activeDetail = nil
				activeTab = "playlists"
				refresh()
			end)
		end

		local twoCol = Instance.new("Frame")
		twoCol.LayoutOrder = 2
		twoCol.Size = UDim2.new(1, 0, 0, 0)
		twoCol.AutomaticSize = Enum.AutomaticSize.Y
		twoCol.BackgroundTransparency = 1
		twoCol.Parent = body

		-- Left Column: Fixed-style Playlist Header (1-to-1 YTM Reference)
		local leftCol = Instance.new("Frame")
		leftCol.Size = UDim2.new(0.35, -12, 0, 0)
		leftCol.AutomaticSize = Enum.AutomaticSize.Y
		leftCol.BackgroundTransparency = 1
		leftCol.Parent = twoCol
		Components.listLayout(leftCol, Enum.FillDirection.Vertical, 10, Enum.HorizontalAlignment.Center, Enum.VerticalAlignment.Top)

		if isLikedKind then
			local box = Instance.new("Frame")
			box.LayoutOrder = 1
			box.Size = UDim2.fromOffset(188, 188)
			box.BackgroundColor3 = Color3.fromHex("#2546f0")
			box.BorderSizePixel = 0
			box.Parent = leftCol
			Components.corner(box, Theme.Radii.Card)

			local grad = Instance.new("UIGradient")
			grad.Rotation = 135
			grad.Color = ColorSequence.new({
				ColorSequenceKeypoint.new(0, Color3.fromHex("#2546f0")),
				ColorSequenceKeypoint.new(0.55, Color3.fromHex("#8838d8")),
				ColorSequenceKeypoint.new(1, Color3.fromHex("#d834a6")),
			})
			grad.Parent = box

			local ic = Instance.new("ImageLabel")
			ic.AnchorPoint = Vector2.new(0.5, 0.5)
			ic.Position = UDim2.fromScale(0.5, 0.5)
			ic.Size = UDim2.fromOffset(74, 74)
			ic.BackgroundTransparency = 1
			ic.Parent = box
			Icons.apply(ic, "thumb_up_filled", Color3.new(1, 1, 1))
		else
			local colBox = buildCollage(leftCol, tracks, 188)
			colBox.LayoutOrder = 1
		end

		local hTitle = Components.label(leftCol, title, 24, "Bold", Theme.Colors.TextPrimary)
		hTitle.LayoutOrder = 2
		hTitle.Size = UDim2.new(1, 0, 0, 30)
		hTitle.TextXAlignment = Enum.TextXAlignment.Center

		local userName = (Players.LocalPlayer and Players.LocalPlayer.DisplayName) or "YouTube Music"
		local uLbl = Components.label(leftCol, userName, 13, "Medium", Theme.Colors.TextPrimary)
		uLbl.LayoutOrder = 3
		uLbl.Size = UDim2.new(1, 0, 0, 18)
		uLbl.TextXAlignment = Enum.TextXAlignment.Center

		local metaStr = string.format(
			"%s • 2026 • %d %s",
			isLikedKind and "Auto playlist" or "Playlist",
			#tracks,
			#tracks == 1 and "song" or "songs"
		)
		local mLbl = Components.label(leftCol, metaStr, 12, "Regular", Theme.Colors.TextSecondary)
		mLbl.LayoutOrder = 4
		mLbl.Size = UDim2.new(1, 0, 0, 18)
		mLbl.TextXAlignment = Enum.TextXAlignment.Center

		if desc and desc ~= "" then
			local dLbl = Components.label(leftCol, desc, 12, "Regular", Theme.Colors.TextMuted)
			dLbl.LayoutOrder = 5
			dLbl.Size = UDim2.new(1, 0, 0, 18)
			dLbl.TextXAlignment = Enum.TextXAlignment.Center
		end

		-- 3 Circular Action Buttons: Shuffle (dark), Play/Pause (large white), More (dark)
		local btnRow = Instance.new("Frame")
		btnRow.LayoutOrder = 6
		btnRow.Size = UDim2.new(1, 0, 0, 62)
		btnRow.BackgroundTransparency = 1
		btnRow.Parent = leftCol
		Components.listLayout(btnRow, Enum.FillDirection.Horizontal, 16, Enum.HorizontalAlignment.Center, Enum.VerticalAlignment.Center)

		local shufBtn = Instance.new("TextButton")
		shufBtn.Size = UDim2.fromOffset(40, 40)
		shufBtn.BackgroundColor3 = Theme.Colors.BgElevated
		shufBtn.Text = ""
		shufBtn.AutoButtonColor = false
		shufBtn.Parent = btnRow
		Components.corner(shufBtn, Theme.Radii.Pill)
		local shufIc = Instance.new("ImageLabel")
		shufIc.AnchorPoint = Vector2.new(0.5, 0.5)
		shufIc.Position = UDim2.fromScale(0.5, 0.5)
		shufIc.Size = UDim2.fromOffset(20, 20)
		shufIc.BackgroundTransparency = 1
		shufIc.Parent = shufBtn
		Icons.apply(shufIc, "shuffle", Theme.Colors.TextPrimary)
		shufBtn.MouseButton1Click:Connect(function()
			if #tracks > 0 then
				local shuffled = {}
				for _, t in ipairs(tracks) do
					table.insert(shuffled, t)
				end
				for i = #shuffled, 2, -1 do
					local j = math.random(1, i)
					shuffled[i], shuffled[j] = shuffled[j], shuffled[i]
				end
				Player.playTrack(shuffled[1], shuffled, 1)
			end
		end)

		local playCircle = Instance.new("TextButton")
		playCircle.Size = UDim2.fromOffset(54, 54)
		playCircle.BackgroundColor3 = Theme.Colors.PillActiveBg
		playCircle.Text = ""
		playCircle.AutoButtonColor = false
		playCircle.Parent = btnRow
		Components.corner(playCircle, Theme.Radii.Pill)
		local playIc = Instance.new("ImageLabel")
		playIc.AnchorPoint = Vector2.new(0.5, 0.5)
		playIc.Position = UDim2.fromScale(0.52, 0.5)
		playIc.Size = UDim2.fromOffset(26, 26)
		playIc.BackgroundTransparency = 1
		playIc.Parent = playCircle
		Icons.apply(playIc, "play_arrow", Theme.Colors.PillActiveText)
		playCircle.MouseButton1Click:Connect(function()
			if #tracks > 0 then
				Player.playTrack(tracks[1], tracks, 1)
			end
		end)

		local moreCircle = Instance.new("TextButton")
		moreCircle.Size = UDim2.fromOffset(40, 40)
		moreCircle.BackgroundColor3 = Theme.Colors.BgElevated
		moreCircle.Text = ""
		moreCircle.AutoButtonColor = false
		moreCircle.Parent = btnRow
		Components.corner(moreCircle, Theme.Radii.Pill)
		local moreIc = Instance.new("ImageLabel")
		moreIc.AnchorPoint = Vector2.new(0.5, 0.5)
		moreIc.Position = UDim2.fromScale(0.5, 0.5)
		moreIc.Size = UDim2.fromOffset(20, 20)
		moreIc.BackgroundTransparency = 1
		moreIc.Parent = moreCircle
		Icons.apply(moreIc, isLikedKind and "more_vert" or "edit", Theme.Colors.TextPrimary)
		moreCircle.MouseButton1Click:Connect(function()
			if not isLikedKind and plIdx and onRenamePlaylist then
				onRenamePlaylist(plIdx)
			elseif #tracks > 0 and onMore then
				onMore(tracks[1], moreCircle)
			end
		end)

		if not isLikedKind and plIdx then
			local delBtn = Components.pillChip(leftCol, "Delete playlist", false, function()
				Player.deletePlaylist(plIdx)
				activeDetail = nil
				refresh()
			end)
			delBtn.LayoutOrder = 7
			delBtn.Size = UDim2.fromOffset(0, 28)
		end

		-- Right Column: Tag Filters + Sort + Track List
		local rightCol = Instance.new("Frame")
		rightCol.Position = UDim2.new(0.35, 16, 0, 0)
		rightCol.Size = UDim2.new(0.65, -16, 0, 0)
		rightCol.AutomaticSize = Enum.AutomaticSize.Y
		rightCol.BackgroundTransparency = 1
		rightCol.Parent = twoCol
		Components.listLayout(rightCol, Enum.FillDirection.Vertical, 10)

		local tagScroll = Instance.new("ScrollingFrame")
		tagScroll.LayoutOrder = 1
		tagScroll.Size = UDim2.new(1, 0, 0, 40)
		tagScroll.BackgroundTransparency = 1
		tagScroll.BorderSizePixel = 0
		tagScroll.ScrollBarThickness = 3
		tagScroll.ScrollBarImageColor3 = Theme.Colors.TextMuted
		tagScroll.ScrollBarImageTransparency = 0.75
		tagScroll.ScrollingDirection = Enum.ScrollingDirection.X
		tagScroll.CanvasSize = UDim2.new(0, 0, 0, 0)
		tagScroll.AutomaticCanvasSize = Enum.AutomaticSize.X
		tagScroll.Parent = rightCol
		Components.listLayout(tagScroll, Enum.FillDirection.Horizontal, 8, Enum.HorizontalAlignment.Left, Enum.VerticalAlignment.Center)
		Components.enableHorizontalWheel(tagScroll)

		local sortBar = Instance.new("Frame")
		sortBar.LayoutOrder = 2
		sortBar.Size = UDim2.new(1, 0, 0, 30)
		sortBar.BackgroundTransparency = 1
		sortBar.Parent = rightCol

		local sortMode = "default" -- "default" | "title" | "artist"
		local listWrap = Instance.new("Frame")
		listWrap.LayoutOrder = 3
		listWrap.Size = UDim2.new(1, 0, 0, 0)
		listWrap.AutomaticSize = Enum.AutomaticSize.Y
		listWrap.BackgroundTransparency = 1
		listWrap.Parent = rightCol
		Components.listLayout(listWrap, Enum.FillDirection.Vertical, 2)

		local activeTag = "All"
		local function rebuildRightList()
			for _, c in ipairs(listWrap:GetChildren()) do
				if not c:IsA("UIListLayout") then
					c:Destroy()
				end
			end
			local filtered = {}
			for _, tr in ipairs(tracks) do
				table.insert(filtered, tr)
			end
			if sortMode == "title" then
				table.sort(filtered, function(a, b)
					return tostring(a.title or "") < tostring(b.title or "")
				end)
			elseif sortMode == "artist" then
				table.sort(filtered, function(a, b)
					return tostring(a.artist or "") < tostring(b.artist or "")
				end)
			end

			if #filtered == 0 then
				local empty = Components.label(
					listWrap,
					isLikedKind and "No liked tracks yet. Tap thumbs-up while listening." or "This playlist is empty.",
					14,
					"Regular",
					Theme.Colors.TextSecondary
				)
				empty.Size = UDim2.new(1, 0, 0, 36)
				return
			end

			activeTrackRows = {}
			renderRowsBatched(listWrap, filtered, function(i, tr)
				local isCur = Player.currentTrack and Player.currentTrack.id == tr.id
				local r = Components.trackRow(listWrap, tr, i, isCur, function()
					Player.playTrack(tr, filtered, i)
				end, function(track, anchor)
					if onMore then
						onMore(track, anchor, plIdx and { playlistIdx = plIdx, trackIdx = i } or nil)
					end
				end, {
					inlineActions = true,
					onLike = function(track)
						Player.toggleLike(track)
					end,
					onRemove = not isLikedKind and plIdx and function(_, tIdx)
						Player.removeTrackFromPlaylist(plIdx, tIdx)
						refresh()
					end or nil,
				})
				r.frame.LayoutOrder = i
				table.insert(activeTrackRows, { id = tr.id, row = r })
				Player.loadThumb(tr.id, tr.thumbnail, r.thumb)
			end)
		end

		local TAGS = { "All", "Party", "Upbeat", "Chill", "Indie music", "Romance", "Soundtrack", "Pump-up", "Hip-hop", "Pop music", "Jazz", "Focus" }
		local tagChips = {}
		local function syncTags()
			for tg, chip in pairs(tagChips) do
				Components.setChipSelected(chip, activeTag == tg)
			end
		end
		for idx, tg in ipairs(TAGS) do
			local chip = Components.pillChip(tagScroll, tg, activeTag == tg, function()
				activeTag = tg
				syncTags()
				rebuildRightList()
			end)
			chip.LayoutOrder = idx
			chip.Size = UDim2.fromOffset(0, 30)
			tagChips[tg] = chip
		end

		local sortBtn = Components.pillChip(sortBar, "Sort: Recent", false, nil)
		sortBtn.Size = UDim2.fromOffset(0, 28)
		sortBtn.MouseButton1Click:Connect(function()
			sortMode = sortMode == "default" and "title" or (sortMode == "title" and "artist" or "default")
			sortBtn.Text = sortMode == "default" and "Sort: Recent" or (sortMode == "title" and "Sort: Title" or "Sort: Artist")
			rebuildRightList()
		end)

		task.defer(function()
			if listWrap.Parent then
				rebuildRightList()
			end
		end)
	end

	local tabChips = {}
	local tabList = {
		{ id = "playlists", label = "Playlists" },
		{ id = "liked", label = "Liked Music" },
		{ id = "history", label = "Recent History" },
		{ id = "downloads", label = "Downloads" },
	}
	for idx, t in ipairs(tabList) do
		local chip = Components.pillChip(tabs, t.label, activeTab == t.id and not activeDetail, function()
			activeTab = t.id
			activeDetail = nil
			refresh()
		end)
		chip.LayoutOrder = idx
		tabChips[t.id] = chip
	end

	refresh = function()
		renderRev += 1
		activeTrackRows = {}
		for _, c in ipairs(body:GetChildren()) do
			if not c:IsA("UIListLayout") then
				c:Destroy()
			end
		end

		for id, chip in pairs(tabChips) do
			Components.setChipSelected(chip, activeTab == id and not activeDetail)
		end

		headerBar.Visible = (activeDetail == nil)
		scroll.CanvasPosition = Vector2.zero

		if activeDetail then
			if activeDetail.kind == "liked" then
				renderDetail("Liked Music", "Your favorite tracks", Player.getLikedList(), true, nil, true)
				return
			elseif activeDetail.kind == "playlist" then
				local pl = Player.data.playlists[activeDetail.index]
				if pl then
					renderDetail(pl.name, pl.description, pl.tracks or {}, false, activeDetail.index, true)
					return
				else
					activeDetail = nil
					headerBar.Visible = true
				end
			end
		end

		if activeTab == "playlists" then
			local gridWrap = Instance.new("Frame")
			gridWrap.Size = UDim2.new(1, 0, 0, 0)
			gridWrap.AutomaticSize = Enum.AutomaticSize.Y
			gridWrap.BackgroundTransparency = 1
			gridWrap.Parent = body

			local grid = Instance.new("UIGridLayout")
			grid.CellSize = UDim2.fromOffset(162, 214)
			grid.CellPadding = UDim2.fromOffset(16, 16)
			grid.SortOrder = Enum.SortOrder.LayoutOrder
			grid.Parent = gridWrap

			-- Card 1: Auto Liked Music
			local likedList = Player.getLikedList()
			local likedCard = Instance.new("TextButton")
			likedCard.LayoutOrder = 1
			likedCard.BackgroundTransparency = 1
			likedCard.Text = ""
			likedCard.AutoButtonColor = false
			likedCard.Parent = gridWrap

			local lArt = Instance.new("Frame")
			lArt.Size = UDim2.fromOffset(162, 162)
			lArt.BackgroundColor3 = Theme.Colors.AccentRed
			lArt.BorderSizePixel = 0
			lArt.Parent = likedCard
			Components.corner(lArt, Theme.Radii.Card)

			local lGrad = Instance.new("UIGradient")
			lGrad.Rotation = 135
			lGrad.Color = ColorSequence.new({
				ColorSequenceKeypoint.new(0, Theme.Colors.AccentRed),
				ColorSequenceKeypoint.new(1, Color3.fromRGB(35, 35, 65)),
			})
			lGrad.Parent = lArt

			local lIcon = Instance.new("ImageLabel")
			lIcon.AnchorPoint = Vector2.new(0.5, 0.5)
			lIcon.Position = UDim2.fromScale(0.5, 0.5)
			lIcon.Size = UDim2.fromOffset(48, 48)
			lIcon.BackgroundTransparency = 1
			lIcon.Parent = lArt
			Icons.apply(lIcon, "thumb_up", Color3.new(1, 1, 1))

			local lt = Components.label(likedCard, "Liked Music", 14, "Medium", Theme.Colors.TextPrimary)
			lt.Position = UDim2.fromOffset(0, 170)
			lt.Size = UDim2.new(1, 0, 0, 20)

			local ls = Components.label(
				likedCard,
				string.format("Auto playlist • %d tracks", #likedList),
				12,
				"Regular",
				Theme.Colors.TextSecondary
			)
			ls.Position = UDim2.fromOffset(0, 190)
			ls.Size = UDim2.new(1, 0, 0, 18)

			likedCard.MouseButton1Click:Connect(function()
				activeDetail = { kind = "liked" }
				refresh()
			end)

			for idx, pl in ipairs(Player.data.playlists or {}) do
				local card = Instance.new("TextButton")
				card.LayoutOrder = idx + 1
				card.BackgroundTransparency = 1
				card.Text = ""
				card.AutoButtonColor = false
				card.Parent = gridWrap

				buildCollage(card, pl.tracks, 162)

				local ct = Components.label(card, pl.name or "Playlist", 14, "Medium", Theme.Colors.TextPrimary)
				ct.Position = UDim2.fromOffset(0, 170)
				ct.Size = UDim2.new(1, 0, 0, 20)

				local count = #(pl.tracks or {})
				local cs = Components.label(
					card,
					string.format("Playlist • %d %s", count, count == 1 and "track" or "tracks"),
					12,
					"Regular",
					Theme.Colors.TextSecondary
				)
				cs.Position = UDim2.fromOffset(0, 190)
				cs.Size = UDim2.new(1, 0, 0, 18)

				card.MouseButton1Click:Connect(function()
					activeDetail = { kind = "playlist", index = idx }
					refresh()
				end)
			end
		elseif activeTab == "liked" then
			renderDetail("Liked Music", "Auto-generated collection", Player.getLikedList(), true, nil, false)
		elseif activeTab == "history" then
			local hist = Player.data.history or {}
			local bar = Instance.new("Frame")
			bar.LayoutOrder = 1
			bar.Size = UDim2.new(1, 0, 0, 34)
			bar.BackgroundTransparency = 1
			bar.Parent = body
			Components.listLayout(bar, Enum.FillDirection.Horizontal, 10)
			if #hist > 0 then
				Components.pillChip(bar, "Play all", true, function()
					Player.playTrack(hist[1], hist, 1)
				end)
				Components.pillChip(bar, "Clear history", false, function()
					Player.data.history = {}
					Player.toast("Cleared playback history")
					refresh()
				end)
			end
			renderTrackCollection(hist, "Your recent listening history will appear here.")
		elseif activeTab == "downloads" then
			local dls = Player.getDownloadedTracks()
			local bar = Instance.new("Frame")
			bar.LayoutOrder = 1
			bar.Size = UDim2.new(1, 0, 0, 34)
			bar.BackgroundTransparency = 1
			bar.Parent = body
			Components.listLayout(bar, Enum.FillDirection.Horizontal, 10)
			if #dls > 0 then
				Components.pillChip(bar, "Play downloads", true, function()
					Player.playTrack(dls[1], dls, 1)
				end)
				Components.pillChip(bar, "Clear MP3 cache", false, function()
					Player.clearDownloads()
					refresh()
				end)
			end
			renderTrackCollection(dls, "No offline MP3 tracks yet. Use Download on any track to save it here.", {
				extraSub = function(tr)
					local mb = (tonumber(tr.bytes) or 0) / (1024 * 1024)
					return mb > 0 and string.format("%.1f MB", mb) or "MP3"
				end,
			})
		end
	end

	local libDirty = true
	local lastViewKey = ""
	local function currentViewKey()
		if activeDetail and activeDetail.kind == "liked" then return "liked" end
		if activeDetail and activeDetail.kind == "playlist" then return "pl:" .. tostring(activeDetail.index) end
		return "tab:" .. tostring(activeTab)
	end

	Player.on("track", updateActiveRows)

	Player.on("library", function()
		libDirty = true
		if scroll.Visible then
			lastViewKey = currentViewKey()
			libDirty = false
			refresh()
		end
	end)

	return {
		frame = scroll,
		refresh = function(force)
			local key = currentViewKey()
			if not force and not libDirty and lastViewKey == key then
				return
			end
			lastViewKey = key
			libDirty = false
			refresh()
		end,
		openLiked = function()
			activeTab = "playlists"
			activeDetail = { kind = "liked" }
			local key = currentViewKey()
			if not libDirty and lastViewKey == key then return end
			lastViewKey = key
			libDirty = false
			refresh()
		end,
		openPlaylist = function(idx)
			activeTab = "playlists"
			activeDetail = { kind = "playlist", index = idx }
			local key = currentViewKey()
			if not libDirty and lastViewKey == key then return end
			lastViewKey = key
			libDirty = false
			refresh()
		end,
	}
end

return ExploreLibrary
