local Http = require("core/http")
local Config = require("core/config")
local Player = require("core/player")
local Theme = require("ui/theme")
local Components = require("ui/components")

local HomeView = {}

function HomeView.create(parent, onMore)
	local root = Instance.new("Frame")
	root.Name = "HomeView"
	root.Size = UDim2.fromScale(1, 1)
	root.BackgroundTransparency = 1
	root.ClipsDescendants = true
	root.Parent = parent

	local chipBar = Instance.new("Frame")
	chipBar.Name = "ChipBar"
	chipBar.Position = UDim2.fromOffset(0, 0)
	chipBar.Size = UDim2.new(1, 0, 0, 56)
	chipBar.BackgroundTransparency = 1
	chipBar.ZIndex = 5
	chipBar.Parent = root
	Components.padding(chipBar, 14, 28, 2, 28)

	local chipRow = Instance.new("ScrollingFrame")
	chipRow.Size = UDim2.fromScale(1, 1)
	chipRow.BackgroundTransparency = 1
	chipRow.BorderSizePixel = 0
	chipRow.ScrollBarThickness = 0
	chipRow.ScrollingDirection = Enum.ScrollingDirection.X
	chipRow.CanvasSize = UDim2.new(0, 0, 0, 0)
	chipRow.AutomaticCanvasSize = Enum.AutomaticSize.X
	chipRow.Parent = chipBar
	Components.listLayout(chipRow, Enum.FillDirection.Horizontal, 10, Enum.HorizontalAlignment.Left, Enum.VerticalAlignment.Center)

	local scroll = Instance.new("ScrollingFrame")
	scroll.Name = "HomeScroll"
	scroll.Position = UDim2.fromOffset(0, 56)
	scroll.Size = UDim2.new(1, 0, 1, -56)
	scroll.BackgroundTransparency = 1
	scroll.BorderSizePixel = 0
	scroll.ClipsDescendants = true
	scroll.ScrollBarThickness = 4
	scroll.ScrollBarImageColor3 = Theme.Colors.TextMuted
	scroll.ScrollBarImageTransparency = 0.75
	scroll.CanvasSize = UDim2.new(0, 0, 0, 0)
	scroll.AutomaticCanvasSize = Enum.AutomaticSize.Y
	scroll.Parent = root
	Components.padding(scroll, 8, 28, Theme.Layout.BottomScrollPad, 28)
	Components.listLayout(scroll, Enum.FillDirection.Vertical, 26)

	local body = Instance.new("Frame")
	body.LayoutOrder = 1
	body.Size = UDim2.new(1, 0, 0, 0)
	body.AutomaticSize = Enum.AutomaticSize.Y
	body.BackgroundTransparency = 1
	body.Parent = scroll
	Components.listLayout(body, Enum.FillDirection.Vertical, 30)

	local currentParams = nil
	local cachedBaseChips = nil
	local lastSections = nil
	local rowTrackRefs = {}

	local function clearChildren(frame)
		for _, c in ipairs(frame:GetChildren()) do
			if not c:IsA("UIListLayout") and not c:IsA("UIPadding") then
				c:Destroy()
			end
		end
	end

	local function showSkeletons()
		clearChildren(body)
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

	local loadHome

	local function renderSection(section, order)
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

		if section.items and #section.items > 0 then
			local playAll = Components.pillChip(header, "Play all", false, function()
				Player.playTrack(section.items[1], section.items, 1)
			end)
			playAll.AnchorPoint = Vector2.new(1, 0.5)
			playAll.Position = UDim2.new(1, 0, 0.5, 0)
			playAll.Size = UDim2.fromOffset(0, 30)
		end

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

			local cap = math.min(#section.items, 12)
			for i = 1, cap do
				local item = section.items[i]
				local isCur = Player.currentTrack and Player.currentTrack.id == item.id
				local r = Components.trackRow(cols, item, i, isCur, function()
					Player.playTrack(item, section.items, i)
				end, onMore, {
					inlineActions = true,
					onLike = function(tr)
						Player.toggleLike(tr)
					end,
				})
				r.frame.LayoutOrder = i
				table.insert(rowTrackRefs, { id = item.id, row = r })
				Player.loadThumb(item.id, item.thumbnail, r.thumb)
			end
		else
			local isVideo = tostring(section.title or ""):lower():find("video", 1, true) ~= nil
			local cardH = isVideo and math.floor(Theme.Layout.CardThumbSize * 1.44 * 9 / 16) or Theme.Layout.CardThumbSize
			local shelf = Instance.new("ScrollingFrame")
			shelf.Size = UDim2.new(1, 0, 0, cardH + 64)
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

			for i, item in ipairs(section.items) do
				local card = Components.card(shelf, item, Theme.Layout.CardThumbSize, function()
					Player.playTrack(item, section.items, i)
				end, onMore, { aspect16x9 = isVideo })
				card.frame.LayoutOrder = i
				Player.loadThumb(item.id, item.thumbnail, card.thumb)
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

	local function renderChips()
		clearChildren(chipRow)
		local list = cachedBaseChips
		if not list or #list == 0 then
			return
		end
		for i, chip in ipairs(list) do
			local sel = (currentParams == nil and chip.params == nil)
				or (currentParams ~= nil and chip.params == currentParams)
			local c = Components.pillChip(chipRow, chip.label, sel, function()
				if chip.params == nil or chip.params == currentParams then
					loadHome(nil)
				else
					loadHome(chip.params)
				end
			end)
			c.LayoutOrder = i
		end
	end

	loadHome = function(params)
		currentParams = params
		renderChips()
		showSkeletons()

		task.spawn(function()
			local url = Config.WORKER_URL .. "/home"
			if params then
				url = url .. "?params=" .. Http.urlEncode(params)
			end
			local data, err = Http.getJson(url)
			if not body.Parent then
				return
			end
			clearChildren(body)
			rowTrackRefs = {}

			if not data then
				local msg = Components.label(
					body,
					"Could not reach YouTube Music (" .. tostring(err) .. "). Check Worker URL.",
					15,
					"Medium",
					Theme.Colors.TextSecondary
				)
				msg.Size = UDim2.new(1, 0, 0, 40)
				return
			end

			if data.chips and #data.chips > 0 and (not cachedBaseChips or not params) then
				local merged = {}
				local hasAll = false
				for _, ch in ipairs(data.chips) do
					if string.lower(tostring(ch.label or "")) == "all" then
						hasAll = true
					end
					table.insert(merged, ch)
				end
				if not hasAll then
					table.insert(merged, 1, { label = "All", params = nil })
				end
				cachedBaseChips = merged
			elseif not cachedBaseChips then
				cachedBaseChips = { { label = "All", params = nil } }
			end
			renderChips()

			lastSections = data.sections or {}
			for i, sec in ipairs(lastSections) do
				renderSection(sec, i)
			end
			scroll.CanvasPosition = Vector2.zero
		end)
	end

	loadHome(nil)

	return {
		frame = root,
		refresh = function()
			loadHome(currentParams)
		end,
		applyTheme = function()
			renderChips()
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
