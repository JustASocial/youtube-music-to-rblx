local Http = require("core/http")
local Config = require("core/config")
local Player = require("core/player")
local Theme = require("ui/theme")
local Components = require("ui/components")

local SearchView = {}

function SearchView.create(parent, callbacks)
	local onMore = callbacks and callbacks.onMore
	local onAddToPlaylist = callbacks and callbacks.onAddToPlaylist
	local onOpenPlaylist = callbacks and callbacks.onOpenPlaylist
	local onPlayPlaylist = callbacks and callbacks.onPlayPlaylist

	local scroll = Instance.new("ScrollingFrame")
	scroll.Name = "SearchView"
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

	local filterBar = Instance.new("Frame")
	filterBar.LayoutOrder = 1
	filterBar.Size = UDim2.new(1, 0, 0, 40)
	filterBar.BackgroundTransparency = 1
	filterBar.Parent = scroll
	Components.listLayout(filterBar, Enum.FillDirection.Horizontal, 10, Enum.HorizontalAlignment.Left, Enum.VerticalAlignment.Center)

	local body = Instance.new("Frame")
	body.LayoutOrder = 2
	body.Size = UDim2.new(1, 0, 0, 0)
	body.AutomaticSize = Enum.AutomaticSize.Y
	body.BackgroundTransparency = 1
	body.Parent = scroll
	Components.listLayout(body, Enum.FillDirection.Vertical, 22)

	local currentQuery = ""
	local currentType = "all"
	local activeNonce = 0
	local trackedRows = {}

	local function clearBody()
		trackedRows = {}
		for _, c in ipairs(body:GetChildren()) do
			if not c:IsA("UIListLayout") then
				c:Destroy()
			end
		end
	end

	local function buildHeroCard(top, items)
		local sec = Instance.new("Frame")
		sec.LayoutOrder = 1
		sec.Size = UDim2.new(1, 0, 0, 152)
		sec.BackgroundTransparency = 1
		sec.Parent = body

		local hLbl = Components.label(sec, "Top result", 20, "Bold", Theme.Colors.TextPrimary)
		hLbl.Size = UDim2.new(1, 0, 0, 26)

		local card = Instance.new("Frame")
		card.Position = UDim2.fromOffset(0, 34)
		card.Size = UDim2.new(1, 0, 0, 114)
		card.BackgroundColor3 = Theme.Colors.BgElevated
		card.BackgroundTransparency = 0.1
		card.Parent = sec
		Components.corner(card, Theme.Radii.Card)
		Components.stroke(card, Theme.Colors.Divider, 0.88, 1)

		local thumb = Instance.new("ImageLabel")
		thumb.AnchorPoint = Vector2.new(0, 0.5)
		thumb.Position = UDim2.new(0, 16, 0.5, 0)
		thumb.Size = UDim2.fromOffset(82, 82)
		thumb.BackgroundColor3 = Theme.Colors.BgSkeleton
		thumb.ScaleType = Enum.ScaleType.Crop
		thumb.Parent = card
		Components.corner(thumb, Theme.Radii.Thumb)
		Player.loadThumb(top.id, top.thumbnail, thumb)

		local tLbl = Components.label(card, top.title or "Top Result", 19, "Bold", Theme.Colors.TextPrimary)
		tLbl.Position = UDim2.fromOffset(114, 18)
		tLbl.Size = UDim2.new(1, -340, 0, 24)

		local kindTag = top.isVideo and "Video" or "Song"
		local subStr = string.format("%s • %s", kindTag, top.artist or "YouTube Music")
		if top.duration then
			subStr = subStr .. " • " .. top.duration
		end
		local sLbl = Components.label(card, subStr, 13, "Regular", Theme.Colors.TextSecondary)
		sLbl.Position = UDim2.fromOffset(114, 44)
		sLbl.Size = UDim2.new(1, -340, 0, 20)

		local actionRow = Instance.new("Frame")
		actionRow.Position = UDim2.fromOffset(114, 68)
		actionRow.Size = UDim2.fromOffset(260, 34)
		actionRow.BackgroundTransparency = 1
		actionRow.Parent = card
		Components.listLayout(actionRow, Enum.FillDirection.Horizontal, 8, Enum.HorizontalAlignment.Left, Enum.VerticalAlignment.Center)

		local playBtn = Components.pillChip(actionRow, "Play", true, function()
			local queue = { top }
			for _, item in ipairs(items or {}) do
				if not item.itemType and item.id ~= top.id then queue[#queue + 1] = item end
			end
			Player.playTrack(top, queue, 1)
		end)
		playBtn.Size = UDim2.fromOffset(0, 32)

		local saveBtn = Components.pillChip(actionRow, "Save", false, function()
			if onAddToPlaylist then
				onAddToPlaylist(top)
			elseif onMore then
				onMore(top, card)
			end
		end)
		saveBtn.Size = UDim2.fromOffset(0, 32)

		if onMore then
			local mBtn = Components.iconButton(card, "more_vert", 34, 18, function()
				onMore(top, mBtn)
			end)
			mBtn.AnchorPoint = Vector2.new(1, 0.5)
			mBtn.Position = UDim2.new(1, -14, 0.5, 0)
		end
	end

	local runSearch

	local function rebuildFilters()
		for _, c in ipairs(filterBar:GetChildren()) do
			if c:IsA("TextButton") then
				c:Destroy()
			end
		end
		local tabs = {
			{ id = "all", label = "All" },
			{ id = "songs", label = "Songs" },
			{ id = "videos", label = "Videos" },
			{ id = "albums", label = "Albums" },
			{ id = "playlists", label = "Playlists" },
		}
		for i, t in ipairs(tabs) do
			local c = Components.pillChip(filterBar, t.label, currentType == t.id, function()
				currentType = t.id
				if currentQuery ~= "" then
					runSearch(currentQuery, currentType)
				else
					rebuildFilters()
				end
			end)
			c.LayoutOrder = i
		end
	end

	runSearch = function(query, searchType)
		currentQuery = query
		currentType = searchType or currentType
		rebuildFilters()
		clearBody()

		activeNonce += 1
		local myNonce = activeNonce

		local loading = Components.label(body, string.format('Searching "%s"...', query), 15, "Medium", Theme.Colors.TextSecondary)
		loading.Size = UDim2.new(1, 0, 0, 28)

		task.spawn(function()
			local apiType = (currentType == "songs" or currentType == "videos") and currentType or "all"
			if currentType == "albums" or currentType == "playlists" then apiType = currentType end

			local url = string.format(
				"%s/search?q=%s&type=%s",
				Config.WORKER_URL,
				Http.urlEncode(query),
				apiType
			)
			local data = Http.getJson(url)
			if activeNonce ~= myNonce or not body.Parent then
				return
			end
			clearBody()

			if not data then
				local errLbl = Components.label(body, "Search request failed.", 14, "Regular", Theme.Colors.TextSecondary)
				errLbl.Size = UDim2.new(1, 0, 0, 28)
				return
			end

			local allItems = data.items or {}
			local order = 1
			if data.topResult then
				buildHeroCard(data.topResult, allItems)
				order += 1
			end

			local shelves = data.shelves or {}
			if #shelves == 0 and #allItems > 0 then
				shelves = { { title = "Results", items = allItems } }
			end

			for _, shelf in ipairs(shelves) do
				local wrap = Instance.new("Frame")
				wrap.LayoutOrder = order
				order += 1
				wrap.Size = UDim2.new(1, 0, 0, 0)
				wrap.AutomaticSize = Enum.AutomaticSize.Y
				wrap.BackgroundTransparency = 1
				wrap.Parent = body
				Components.listLayout(wrap, Enum.FillDirection.Vertical, 8)

				local st = Components.label(wrap, shelf.title or "Songs", 20, "Bold", Theme.Colors.TextPrimary)
				st.Size = UDim2.new(1, 0, 0, 28)

				for idx, item in ipairs(shelf.items or {}) do
					if item.itemType then
						local r = Components.collectionRow(wrap, item, idx, onOpenPlaylist, onPlayPlaylist, onOpenPlaylist)
						r.frame.LayoutOrder = idx
						Player.loadThumb(item.id, item.thumbnail, r.thumb)
					else
						local isCur = Player.currentTrack and Player.currentTrack.id == item.id
						local r = Components.trackRow(wrap, item, idx, isCur, function()
							Player.playTrack(item, shelf.items, idx)
						end, onMore, {
							inlineActions = true,
							extraSub = item.album,
							onLike = function(tr)
								Player.toggleLike(tr)
							end,
						})
						r.frame.LayoutOrder = idx
						table.insert(trackedRows, { id = item.id, row = r })
						Player.loadThumb(item.id, item.thumbnail, r.thumb)
					end
				end
			end

			if #allItems == 0 and not data.topResult then
				local empty = Components.label(body, "No results found for " .. query, 15, "Regular", Theme.Colors.TextSecondary)
				empty.Size = UDim2.new(1, 0, 0, 32)
			end
		end)
	end

	Player.on("track", function(cur)
		local curId = cur and cur.id or nil
		for _, entry in ipairs(trackedRows) do
			if entry.row.frame.Parent then
				local on = curId ~= nil and entry.id == curId
				entry.row.equalizer.Visible = on
				entry.row.titleLabel.TextColor3 = on and Theme.Colors.AccentRed or Theme.Colors.TextPrimary
			end
		end
	end)

	rebuildFilters()

	return {
		frame = scroll,
		search = runSearch,
	}
end

return SearchView
