local Http = require("core/http")
local Config = require("core/config")
local Player = require("core/player")
local Theme = require("ui/theme")
local Components = require("ui/components")

local HomeView = {}

function HomeView.create(parent, onMore, onCollectionOpen, onCollectionPlay)
	local root = Instance.new("Frame")
	root.Name = "HomeView"
	root.Size = UDim2.fromScale(1, 1)
	root.BackgroundTransparency = 1
	root.ClipsDescendants = true
	root.Parent = parent

	local scroll = Instance.new("ScrollingFrame")
	scroll.Name = "HomeScroll"
	scroll.Size = UDim2.fromScale(1, 1)
	scroll.BackgroundTransparency = 1
	scroll.BorderSizePixel = 0
	scroll.ClipsDescendants = true
	scroll.ScrollBarThickness = 4
	scroll.ScrollBarImageColor3 = Theme.Colors.TextMuted
	scroll.ScrollBarImageTransparency = 0.75
	scroll.CanvasSize = UDim2.new(0, 0, 0, 0)
	scroll.AutomaticCanvasSize = Enum.AutomaticSize.Y
	scroll.Parent = root
	local responsiveGrids = {}
	local currentWindowWidth = parent.AbsoluteSize.X
	local function resizeGrid(grid)
		if not grid.Parent then return end
		local contentWidth = math.max(180, scroll.AbsoluteWindowSize.X - 56)
		local columns = currentWindowWidth < 780 and 1 or (currentWindowWidth < 1100 and 2 or math.clamp(math.floor((contentWidth + 14) / 240), 3, 4))
		grid.CellSize = UDim2.fromOffset(math.max(160, (contentWidth - 14 * (columns - 1)) / columns), Theme.Layout.RowHeight)
	end
	local function applyResponsive(windowWidth)
		currentWindowWidth = windowWidth
		for i = #responsiveGrids, 1, -1 do
			local grid = responsiveGrids[i]
			if grid.Parent then resizeGrid(grid) else table.remove(responsiveGrids, i) end
		end
	end
	Components.padding(scroll, 18, 28, Theme.Layout.BottomScrollPad, 28)
	Components.listLayout(scroll, Enum.FillDirection.Vertical, 26)

	local body = Instance.new("Frame")
	body.LayoutOrder = 1
	body.Size = UDim2.new(1, 0, 0, 0)
	body.AutomaticSize = Enum.AutomaticSize.Y
	body.BackgroundTransparency = 1
	body.Parent = scroll
	Components.listLayout(body, Enum.FillDirection.Vertical, 30)

	local showMoreWrap = Instance.new("Frame")
	showMoreWrap.LayoutOrder = 2
	showMoreWrap.Size = UDim2.new(1, 0, 0, 46)
	showMoreWrap.BackgroundTransparency = 1
	showMoreWrap.Visible = false
	showMoreWrap.Parent = scroll

	local showMoreBtn = Components.pillChip(showMoreWrap, "Show more", false, nil)
	showMoreBtn.AnchorPoint = Vector2.new(0.5, 0.5)
	showMoreBtn.Position = UDim2.fromScale(0.5, 0.5)

	local lastSections = nil
	local rowTrackRefs = {}
	local morePage = 0
	local isLoadingMore = false

	local function clearChildren(frame)
		for _, c in ipairs(frame:GetChildren()) do
			if not c:IsA("UIListLayout") and not c:IsA("UIPadding") then
				c:Destroy()
			end
		end
	end

	local function showSkeletons()
		clearChildren(body)
		showMoreWrap.Visible = false
		rowTrackRefs = {}
		for s = 1, 2 do
			local sec = Instance.new("Frame")
			sec.LayoutOrder = s
			sec.Size = UDim2.new(1, 0, 0, 232)
			sec.BackgroundTransparency = 1
			sec.Parent = body
			local h = Components.label(sec, "", 20, "Bold", Theme.Colors.TextPrimary)
			h.Size = UDim2.fromOffset(180, 26)
			h.BackgroundColor3 = Theme.Colors.BgSkeleton
			h.BackgroundTransparency = 0
			Components.corner(h, Theme.Radii.MiniThumb)

			local row = Instance.new("Frame")
			row.Position = UDim2.fromOffset(0, 38)
			row.Size = UDim2.new(1, 0, 0, 200)
			row.BackgroundTransparency = 1
			row.Parent = sec
			Components.listLayout(row, Enum.FillDirection.Horizontal, 18)
			for _ = 1, 4 do
				Components.skeletonCard(row, Theme.Layout.CardThumbSize)
			end
		end
	end

	local function renderSection(section, order)
		if not section.items or #section.items == 0 then
			return
		end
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

		local title = Components.label(header, section.title or "Recommended", 22, "Bold", Theme.Colors.TextPrimary)
		title.Size = UDim2.new(1, -110, 1, 0)

		local playAll = Components.pillChip(header, "Play all", false, function()
			if section.items[1].itemType and onCollectionPlay then
				onCollectionPlay(section.items[1])
			else
				Player.playTrack(section.items[1], section.items, 1)
			end
		end)
		playAll.AnchorPoint = Vector2.new(1, 0.5)
		playAll.Position = UDim2.new(1, 0, 0.5, 0)
		playAll.Size = UDim2.fromOffset(0, 30)

		if section.layout == "grid" then
			local cols = Instance.new("Frame")
			cols.Size = UDim2.new(1, 0, 0, 0)
			cols.AutomaticSize = Enum.AutomaticSize.Y
			cols.BackgroundTransparency = 1
			cols.Parent = wrap

			local grid = Instance.new("UIGridLayout")
			grid.CellSize = UDim2.new(0.49, 0, 0, Theme.Layout.RowHeight)
			grid.CellPadding = UDim2.fromOffset(14, 4)
			grid.SortOrder = Enum.SortOrder.LayoutOrder
			grid.Parent = cols
			table.insert(responsiveGrids, grid)
			resizeGrid(grid)

			for i, item in ipairs(section.items) do
				local isCur = Player.currentTrack and Player.currentTrack.id == item.id
				local r
				if item.itemType then
					r = Components.collectionRow(cols, item, i, onCollectionOpen, onCollectionPlay, onCollectionOpen)
				else
					r = Components.trackRow(cols, item, i, isCur, function()
						Player.playTrack(item, section.items, i)
					end, onMore, {
						inlineActions = true,
						onLike = function(tr)
							Player.toggleLike(tr)
						end,
					})
				end
				r.frame.LayoutOrder = i
				if not item.itemType then table.insert(rowTrackRefs, { id = item.id, row = r }) end
				Player.loadThumb(item.id, item.thumbnail, r.thumb)
			end
		else
			local shelf = Instance.new("ScrollingFrame")
			shelf.Size = UDim2.new(1, 0, 0, Theme.Layout.CardThumbSize + 64)
			shelf.BackgroundTransparency = 1
			shelf.BorderSizePixel = 0
			shelf.ScrollBarThickness = 3
			shelf.ScrollBarImageColor3 = Theme.Colors.TextMuted
			shelf.ScrollBarImageTransparency = 0.8
			shelf.ScrollingDirection = Enum.ScrollingDirection.X
			shelf.CanvasSize = UDim2.new(0, 0, 0, 0)
			shelf.AutomaticCanvasSize = Enum.AutomaticSize.X
			shelf.Parent = wrap
			Components.listLayout(shelf, Enum.FillDirection.Horizontal, 18)
			Components.enableHorizontalWheel(shelf)

			for i, item in ipairs(section.items) do
				local playItem = function()
					if item.itemType and onCollectionPlay then
						onCollectionPlay(item)
					else
						Player.playTrack(item, section.items, i)
					end
				end
				local videoCard = item.isVideo == true or tostring(section.title or ""):lower():find("video", 1, true) ~= nil
				local card = Components.card(shelf, item, Theme.Layout.CardThumbSize, playItem, item.itemType and onCollectionOpen or onMore, {
					aspect16x9 = videoCard,
					onTitleClick = item.itemType and onCollectionOpen or nil,
				})
				card.frame.LayoutOrder = i
				Player.loadThumb(item.id, item.thumbnail, card.thumb, videoCard and 16 / 9 or 1)
			end
		end
	end

	Player.on("track", function(cur)
		local curId = cur and cur.id or nil
		for _, entry in ipairs(rowTrackRefs) do
			if entry.row.frame.Parent then
				local on = curId ~= nil and entry.id == curId
				entry.row.equalizer.Visible = on
				entry.row.titleLabel.TextColor3 = on and Theme.Colors.AccentRed or Theme.Colors.TextPrimary
			end
		end
	end)

	Player.on("download", function(info)
		if not info or not info.id then
			return
		end
		for _, entry in ipairs(rowTrackRefs) do
			if entry.row.frame.Parent and entry.id == info.id and entry.row.setDownloadStatus then
				entry.row.setDownloadStatus(info.state, info.pct)
			end
		end
	end)

	local function buildTelemetrySections(workerSections, globalTel, recResults)
		local sections = {}
		local tel = Player.data.telemetry or { plays = {}, artists = {}, skips = {}, completions = {} }
		local globalSeenIds = {}

		local function filterDedup(items, maxPerArtist, includeVideos)
			local out = {}
			local aCnt = {}
			for _, it in ipairs(items or {}) do
				local skipCnt = (tel.skips and tel.skips[it.id]) or 0
				local isCollection = it.itemType ~= nil or it.playlistId ~= nil or it.browseId ~= nil
				if it.id and not isCollection and (includeVideos or not it.isVideo) and not globalSeenIds[it.id] and skipCnt < 2 then
					local a = tostring(it.artist or "Unknown")
					aCnt[a] = (aCnt[a] or 0) + 1
					if not maxPerArtist or aCnt[a] <= maxPerArtist then
						globalSeenIds[it.id] = true
						table.insert(out, it)
					end
				end
			end
			return out
		end

		-- Quick picks lead the feed and contain songs only. Online collections belong in Search and Explore.
		local quickPool = {}
		for _, sec in ipairs(workerSections or {}) do
			local lower = string.lower(tostring(sec.title or ""))
			if not lower:find("mix", 1, true) and not lower:find("video", 1, true) then
				for _, track in ipairs(filterDedup(sec.items, 1)) do
					if #quickPool >= 8 then break end
					table.insert(quickPool, track)
				end
			end
			if #quickPool >= 8 then break end
		end
		if #quickPool > 0 then
			table.insert(sections, { title = "Quick picks", layout = "grid", items = quickPool })
		end

		-- Listen again (plays*3 + completions*5 + likes*8 - skips*6).
		local candidates = {}
		local localSeen = {}
		for _, tr in ipairs(Player.data.history or {}) do
			if tr.id and not localSeen[tr.id] then
				localSeen[tr.id] = true
				local score = (tel.plays[tr.id] or 0) * 3
					+ (tel.completions[tr.id] or 0) * 5
					+ (Player.isLiked(tr.id) and 8 or 0)
					- (tel.skips[tr.id] or 0) * 6
				if score >= 0 then
					table.insert(candidates, { track = tr, score = score })
				end
			end
		end
		for _, tr in pairs(Player.data.liked or {}) do
			if tr.id and not localSeen[tr.id] then
				localSeen[tr.id] = true
				table.insert(candidates, { track = tr, score = 10 })
			end
		end
		table.sort(candidates, function(a, b)
			return a.score > b.score
		end)
		local listenAgain = {}
		for i = 1, math.min(#candidates, 12) do
			local tr = candidates[i].track
			if not globalSeenIds[tr.id] then
				globalSeenIds[tr.id] = true
				table.insert(listenAgain, tr)
			end
		end
		if #listenAgain > 0 then
			table.insert(sections, { title = "Listen again", layout = "carousel", items = listenAgain })
		end

		-- Keep one modest Song mixes shelf, rather than repeating every playlist shelf returned by Home.
		local mixShelf = nil
		for _, sec in ipairs(workerSections or {}) do
			local lower = string.lower(tostring(sec.title or ""))
			if lower:find("mix", 1, true) then
				local mixes, seen = {}, {}
				for _, item in ipairs(sec.items or {}) do
					local id = item.playlistId or item.browseId or item.id
					if item.itemType == "playlist" and id and not seen[id] then
						seen[id] = true
						table.insert(mixes, item)
						if #mixes == 8 then break end
					end
				end
				if #mixes > 0 then mixShelf = mixes; break end
			end
		end
		if mixShelf then
			table.insert(sections, { title = "Song mixes", layout = "carousel", items = mixShelf })
		end

		local trending = {}
		for _, sec in ipairs(workerSections or {}) do
			local lower = string.lower(tostring(sec.title or ""))
			if lower:find("trend", 1, true) or lower:find("chart", 1, true) or lower:find("popular", 1, true) then
				trending = filterDedup(sec.items, 2)
				break
			end
		end
		if #trending == 0 and recResults and recResults[1] then
			trending = filterDedup(recResults[1].items, 2)
		end
		while #trending > 10 do table.remove(trending) end
		if #trending > 0 then
			table.insert(sections, { title = "Trending", layout = "carousel", items = trending })
		end

		local newVideos = {}
		for _, sec in ipairs(workerSections or {}) do
			if string.lower(tostring(sec.title or "")):find("video", 1, true) then
				for _, item in ipairs(filterDedup(sec.items, 2, true)) do
					if item.isVideo then
						table.insert(newVideos, item)
						if #newVideos >= 10 then break end
					end
				end
				if #newVideos >= 10 then break end
			end
		end
		if #newVideos > 0 then
			table.insert(sections, { title = "New music videos", layout = "carousel", items = newVideos })
		end

		return sections
	end

	local function collectDiverseSeeds()
		local seeds = {}
		local seen = {}
		local function addSeed(q, label)
			local key = string.lower(tostring(q or ""))
			if key ~= "" and not seen[key] then
				seen[key] = true
				table.insert(seeds, { query = q, label = label })
			end
		end

		local tel = Player.data.telemetry or {}
		local artists = {}
		for artist, cnt in pairs(tel.artists or {}) do
			table.insert(artists, { name = artist, count = cnt })
		end
		table.sort(artists, function(a, b)
			return a.count > b.count
		end)
		for i = 1, math.min(3, #artists) do
			addSeed(artists[i].name, "More like " .. artists[i].name)
		end

		for _, q in ipairs(Player.data.searchHistory or {}) do
			addSeed(q, "Inspired by \"" .. q .. "\"")
			if #seeds >= 6 then
				break
			end
		end

		for _, fb in ipairs({
			{ q = "top hits 2026", l = "Trending hits" },
			{ q = "chill indie", l = "Chill & Indie" },
			{ q = "electronic synth", l = "Electronic & Synth" },
			{ q = "hip hop hits", l = "Hip-Hop & Rap" },
			{ q = "rock classics", l = "Rock & Alternative" },
		}) do
			addSeed(fb.q, fb.l)
		end
		return seeds
	end

	local function loadMore()
		if isLoadingMore then
			return
		end
		isLoadingMore = true
		showMoreBtn.Text = "Loading..."
		morePage = morePage + 1

		task.spawn(function()
			local allSeeds = collectDiverseSeeds()
			local batch = {}
			for k = 0, 2 do
				local idx = ((morePage - 1) * 3 + k) % #allSeeds + 1
				table.insert(batch, allSeeds[idx])
			end

			local results = {}
			local doneCount = 0
			for bIdx, seed in ipairs(batch) do
				task.spawn(function()
					local res = Http.getJson(
						string.format("%s/search?q=%s&type=songs", Config.WORKER_URL, Http.urlEncode(seed.query))
					)
					results[bIdx] = { seed = seed, res = res }
					doneCount = doneCount + 1
				end)
			end
			while doneCount < #batch do
				task.wait(0.05)
			end

			isLoadingMore = false
			if not body.Parent then
				return
			end
			showMoreBtn.Text = "Show more"

			local combined = {}
			local seenIds = {}
			for _, entry in ipairs(results) do
				if entry.res and entry.res.items then
					for _, it in ipairs(entry.res.items) do
						if it.id and not seenIds[it.id] then
							seenIds[it.id] = true
							table.insert(combined, it)
						end
					end
				end
			end

			if #combined > 0 then
				local newSec = {
					title = batch[1].label or "Recommended for you",
					layout = morePage % 2 == 1 and "grid" or "carousel",
					items = combined,
				}
				lastSections = lastSections or {}
				table.insert(lastSections, newSec)
				renderSection(newSec, #lastSections)
			end
		end)
	end

	showMoreBtn.MouseButton1Click:Connect(loadMore)

	scroll:GetPropertyChangedSignal("CanvasPosition"):Connect(function()
		if Player.data.settings.autoLoadHome and showMoreWrap.Visible and not isLoadingMore then
			local bottom = scroll.AbsoluteCanvasSize.Y - scroll.AbsoluteWindowSize.Y
			if bottom > 100 and scroll.CanvasPosition.Y >= bottom - 120 then
				loadMore()
			end
		end
	end)

	local function loadHome()
		morePage = 0
		showSkeletons()
		task.spawn(function()
			local allSeeds = collectDiverseSeeds()
			local homeData, homeErr, globalTel = nil, nil, nil
			local recResults = {}
			local pending = 4

			task.spawn(function()
				homeData, homeErr = Http.getJson(Config.WORKER_URL .. "/home")
				pending = pending - 1
			end)
			task.spawn(function()
				globalTel = Http.getJson(Config.WORKER_URL .. "/telemetry/top")
				pending = pending - 1
			end)
			for sIdx = 1, 2 do
				task.spawn(function()
					local sd = allSeeds[sIdx]
					if sd then
						local r = Http.getJson(
							string.format("%s/search?q=%s&type=songs", Config.WORKER_URL, Http.urlEncode(sd.query))
						)
						if r and r.items and #r.items > 0 then
							recResults[sIdx] = { title = sd.label, layout = "carousel", items = r.items }
						end
					end
					pending = pending - 1
				end)
			end
			while pending > 0 do
				task.wait(0.03)
			end
			if not body.Parent then
				return
			end
			clearChildren(body)
			rowTrackRefs = {}

			if not homeData and not recResults[1] and not recResults[2] then
				local msg = Components.label(
					body,
					"Could not reach YouTube Music (" .. tostring(homeErr) .. "). Check Worker URL.",
					15,
					"Medium",
					Theme.Colors.TextSecondary
				)
				msg.Size = UDim2.new(1, 0, 0, 40)
				return
			end

			local orderedRecs = {}
			for sIdx = 1, 2 do
				if recResults[sIdx] then
					table.insert(orderedRecs, recResults[sIdx])
				end
			end
			lastSections = buildTelemetrySections(homeData and homeData.sections or {}, globalTel, orderedRecs)
			for i, sec in ipairs(lastSections) do
				renderSection(sec, i)
			end
			showMoreWrap.Visible = true
			scroll.CanvasPosition = Vector2.zero
		end)
	end

	loadHome()

	return {
		frame = root,
		refresh = loadHome,
		applyResponsive = applyResponsive,
		applyTheme = function()
			if lastSections and #lastSections > 0 then
				clearChildren(body)
				rowTrackRefs = {}
				for i, sec in ipairs(lastSections) do
					renderSection(sec, i)
				end
			end
		end,
	}
end

return HomeView
