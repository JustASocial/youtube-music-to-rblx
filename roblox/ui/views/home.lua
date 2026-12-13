local TweenService = game:GetService("TweenService")

local Config = require("core/config")
local Http = require("core/http")
local Player = require("core/player")
local Theme = require("ui/theme")
local Components = require("ui/components")

local HomeView = {}

local DEFAULT_CHIPS = {
	{ label = "All", browseId = "FEmusic_home" },
	{ label = "Energize", browseId = "FEmusic_moods_and_genres" },
	{ label = "Focus", browseId = "FEmusic_explore" },
	{ label = "Relax", browseId = "FEmusic_charts" },
	{ label = "Workout", browseId = "FEmusic_new_releases" },
}

function HomeView.create(parent, onMore)
	local scroll = Instance.new("ScrollingFrame")
	scroll.Name = "HomeView"
	scroll.Size = UDim2.fromScale(1, 1)
	scroll.BackgroundTransparency = 1
	scroll.BorderSizePixel = 0
	scroll.ScrollBarThickness = 4
	scroll.ScrollBarImageColor3 = Theme.Colors.TextMuted
	scroll.ScrollBarImageTransparency = 0.75
	scroll.CanvasSize = UDim2.new(0, 0, 0, 0)
	scroll.AutomaticCanvasSize = Enum.AutomaticSize.Y
	scroll.Parent = parent
	Components.padding(scroll, 18, 28, 32, 28)
	Components.listLayout(scroll, Enum.FillDirection.Vertical, 22)

	-- Mood/Genre Chips Row
	local chipScroll = Instance.new("ScrollingFrame")
	chipScroll.LayoutOrder = 1
	chipScroll.Size = UDim2.new(1, 0, 0, 42)
	chipScroll.BackgroundTransparency = 1
	chipScroll.BorderSizePixel = 0
	chipScroll.ScrollBarThickness = 0
	chipScroll.ScrollingDirection = Enum.ScrollingDirection.X
	chipScroll.CanvasSize = UDim2.new(0, 0, 0, 0)
	chipScroll.AutomaticCanvasSize = Enum.AutomaticSize.X
	chipScroll.Parent = scroll
	Components.listLayout(chipScroll, Enum.FillDirection.Horizontal, 10, Enum.HorizontalAlignment.Left, Enum.VerticalAlignment.Center)

	local contentHolder = Instance.new("Frame")
	contentHolder.LayoutOrder = 2
	contentHolder.Size = UDim2.new(1, 0, 0, 0)
	contentHolder.AutomaticSize = Enum.AutomaticSize.Y
	contentHolder.BackgroundTransparency = 1
	contentHolder.Parent = scroll
	Components.listLayout(contentHolder, Enum.FillDirection.Vertical, 26)

	local activeChipLabel = "All"

	local function clearContent()
		for _, c in ipairs(contentHolder:GetChildren()) do
			if c:IsA("GuiObject") then
				c:Destroy()
			end
		end
	end

	local function showSkeletons()
		clearContent()
		for i = 1, 2 do
			local sec = Instance.new("Frame")
			sec.LayoutOrder = i
			sec.Size = UDim2.new(1, 0, 0, 240)
			sec.BackgroundTransparency = 1
			sec.Parent = contentHolder
			Components.skeleton(sec, UDim2.fromOffset(180, 24), Theme.Radii.Chip)

			local row = Instance.new("Frame")
			row.Position = UDim2.fromOffset(0, 40)
			row.Size = UDim2.new(1, 0, 0, 190)
			row.BackgroundTransparency = 1
			row.Parent = sec
			Components.listLayout(row, Enum.FillDirection.Horizontal, 16)
			for j = 1, 5 do
				local card = Components.skeleton(row, UDim2.fromOffset(172, 172), Theme.Radii.Card)
				card.LayoutOrder = j
			end
		end
	end

	local function renderSections(sections)
		clearContent()
		if not sections or #sections == 0 then
			local empty = Instance.new("TextLabel")
			empty.Size = UDim2.new(1, 0, 0, 80)
			empty.BackgroundTransparency = 1
			empty.Font = Theme.Fonts.Medium
			empty.TextSize = 15
			empty.TextColor3 = Theme.Colors.TextSecondary
			empty.Text = "No recommendations available right now. Try searching above!"
			empty.Parent = contentHolder
			return
		end

		for sIdx, sec in ipairs(sections) do
			local secFrame = Instance.new("Frame")
			secFrame.LayoutOrder = sIdx
			secFrame.Size = UDim2.new(1, 0, 0, 0)
			secFrame.AutomaticSize = Enum.AutomaticSize.Y
			secFrame.BackgroundTransparency = 1
			secFrame.Parent = contentHolder
			Components.listLayout(secFrame, Enum.FillDirection.Vertical, 12)

			local header = Instance.new("Frame")
			header.LayoutOrder = 1
			header.Size = UDim2.new(1, 0, 0, 32)
			header.BackgroundTransparency = 1
			header.Parent = secFrame

			local title = Instance.new("TextLabel")
			title.Size = UDim2.new(1, -90, 1, 0)
			title.BackgroundTransparency = 1
			title.Font = Theme.Fonts.Bold
			title.TextSize = 22
			title.TextColor3 = Theme.Colors.TextPrimary
			title.TextXAlignment = Enum.TextXAlignment.Left
			title.Text = sec.title or "Recommended"
			title.Parent = header

			if sec.layout == "grid" then
				local grid = Instance.new("Frame")
				grid.LayoutOrder = 2
				grid.Size = UDim2.new(1, 0, 0, 0)
				grid.AutomaticSize = Enum.AutomaticSize.Y
				grid.BackgroundTransparency = 1
				grid.Parent = secFrame

				local gl = Instance.new("UIGridLayout")
				gl.CellSize = UDim2.new(0.49, 0, 0, 56)
				gl.CellPadding = UDim2.fromOffset(12, 6)
				gl.SortOrder = Enum.SortOrder.LayoutOrder
				gl.Parent = grid

				for idx, item in ipairs(sec.items) do
					if idx > 8 then
						break
					end
					local isAct = Player.currentTrack and Player.currentTrack.id == item.id
					local row = Components.trackRow(grid, item, isAct, Player.loadThumb, function(t)
						Player.playTrack(t, sec.items, idx)
					end, onMore)
					row.LayoutOrder = idx
				end
			else
				local carScroll = Instance.new("ScrollingFrame")
				carScroll.LayoutOrder = 2
				carScroll.Size = UDim2.new(1, 0, 0, 232)
				carScroll.BackgroundTransparency = 1
				carScroll.BorderSizePixel = 0
				carScroll.ScrollBarThickness = 0
				carScroll.ScrollingDirection = Enum.ScrollingDirection.X
				carScroll.CanvasSize = UDim2.new(0, 0, 0, 0)
				carScroll.AutomaticCanvasSize = Enum.AutomaticSize.X
				carScroll.Parent = secFrame
				Components.listLayout(carScroll, Enum.FillDirection.Horizontal, 16)

				-- < > Carousel buttons
				local navBtns = Instance.new("Frame")
				navBtns.AnchorPoint = Vector2.new(1, 0.5)
				navBtns.Position = UDim2.new(1, 0, 0.5, 0)
				navBtns.Size = UDim2.fromOffset(72, 32)
				navBtns.BackgroundTransparency = 1
				navBtns.Parent = header
				Components.listLayout(navBtns, Enum.FillDirection.Horizontal, 6)

				Components.iconButton(navBtns, "chevron_left", 32, 16, function()
					TweenService:Create(carScroll, Theme.Tweens.Smooth, {
						CanvasPosition = Vector2.new(math.max(0, carScroll.CanvasPosition.X - 360), 0),
					}):Play()
				end)
				Components.iconButton(navBtns, "chevron_right", 32, 16, function()
					TweenService:Create(carScroll, Theme.Tweens.Smooth, {
						CanvasPosition = Vector2.new(carScroll.CanvasPosition.X + 360, 0),
					}):Play()
				end)

				for idx, item in ipairs(sec.items) do
					local c = Components.mediaCard(carScroll, item, Player.loadThumb, function(t)
						Player.playTrack(t, sec.items, idx)
					end)
					c.LayoutOrder = idx
				end
			end
		end
	end

	local function loadHome(browseId, params)
		showSkeletons()
		task.spawn(function()
			local url = string.format("%s/home?browseId=%s", Config.WORKER_URL, Http.urlEncode(browseId or "FEmusic_home"))
			if params then
				url = url .. "&params=" .. Http.urlEncode(params)
			end
			local data = Http.getJson(url)
			if data and data.sections then
				renderSections(data.sections)
			else
				renderSections({})
			end
		end)
	end

	local function renderChips()
		for _, c in ipairs(chipScroll:GetChildren()) do
			if c:IsA("TextButton") then
				c:Destroy()
			end
		end
		for i, ch in ipairs(DEFAULT_CHIPS) do
			local btn = Components.pillChip(chipScroll, ch.label, ch.label == activeChipLabel, function()
				activeChipLabel = ch.label
				renderChips()
				loadHome(ch.browseId, ch.params)
			end)
			btn.LayoutOrder = i
		end
	end

	renderChips()
	loadHome("FEmusic_home")

	return {
		frame = scroll,
		reload = function()
			loadHome("FEmusic_home")
		end,
	}
end

return HomeView
