local Config = require("core/config")
local Http = require("core/http")
local Player = require("core/player")
local Theme = require("ui/theme")
local Icons = require("ui/icons")
local Components = require("ui/components")

local SearchView = {}

function SearchView.create(parent, onMore)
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
	Components.padding(scroll, 18, 28, 32, 28)
	Components.listLayout(scroll, Enum.FillDirection.Vertical, 18)

	local filterBar = Instance.new("Frame")
	filterBar.LayoutOrder = 1
	filterBar.Size = UDim2.new(1, 0, 0, 38)
	filterBar.BackgroundTransparency = 1
	filterBar.Parent = scroll
	Components.listLayout(filterBar, Enum.FillDirection.Horizontal, 10)

	local resultsWrap = Instance.new("Frame")
	resultsWrap.LayoutOrder = 2
	resultsWrap.Size = UDim2.new(1, 0, 0, 0)
	resultsWrap.AutomaticSize = Enum.AutomaticSize.Y
	resultsWrap.BackgroundTransparency = 1
	resultsWrap.Parent = scroll
	Components.listLayout(resultsWrap, Enum.FillDirection.Vertical, 14)

	local currentQuery = ""
	local currentType = "all"

	local function clearResults()
		for _, c in ipairs(resultsWrap:GetChildren()) do
			if c:IsA("GuiObject") then
				c:Destroy()
			end
		end
	end

	local function runSearch(q, filterType)
		currentQuery = q
		currentType = filterType or "all"
		clearResults()

		for i = 1, 5 do
			local sk = Components.skeleton(resultsWrap, UDim2.new(1, 0, 0, 56), Theme.Radii.Card)
			sk.LayoutOrder = i
		end

		task.spawn(function()
			local url = string.format(
				"%s/search?q=%s&type=%s",
				Config.WORKER_URL,
				Http.urlEncode(currentQuery),
				currentType
			)
			local data = Http.getJson(url)
			clearResults()
			if not data then
				return
			end

			local order = 1
			if data.topResult then
				local topHeader = Instance.new("TextLabel")
				topHeader.LayoutOrder = order
				order = order + 1
				topHeader.Size = UDim2.new(1, 0, 0, 26)
				topHeader.BackgroundTransparency = 1
				topHeader.Font = Theme.Fonts.Bold
				topHeader.TextSize = 20
				topHeader.TextColor3 = Theme.Colors.TextPrimary
				topHeader.TextXAlignment = Enum.TextXAlignment.Left
				topHeader.Text = "Top result"
				topHeader.Parent = resultsWrap

				local card = Instance.new("Frame")
				card.LayoutOrder = order
				order = order + 1
				card.Size = UDim2.new(1, 0, 0, 104)
				card.BackgroundColor3 = Theme.Colors.SurfaceHover
				card.BackgroundTransparency = 0.92
				card.Parent = resultsWrap
				Components.corner(card, Theme.Radii.Card)
				Components.padding(card, 14, 16, 14, 16)

				local art = Instance.new("ImageLabel")
				art.Size = UDim2.fromOffset(76, 76)
				art.BackgroundColor3 = Theme.Colors.BgSkeleton
				art.ScaleType = Enum.ScaleType.Crop
				art.Parent = card
				Components.corner(art, Theme.Radii.Card)
				Player.loadThumb(data.topResult.id, data.topResult.thumbnail, art)

				local t = Instance.new("TextLabel")
				t.Position = UDim2.fromOffset(94, 10)
				t.Size = UDim2.new(1, -170, 0, 24)
				t.BackgroundTransparency = 1
				t.Font = Theme.Fonts.Bold
				t.TextSize = 18
				t.TextColor3 = Theme.Colors.TextPrimary
				t.TextXAlignment = Enum.TextXAlignment.Left
				t.TextTruncate = Enum.TextTruncate.AtEnd
				t.Text = data.topResult.title
				t.Parent = card

				local s = Instance.new("TextLabel")
				s.Position = UDim2.fromOffset(94, 38)
				s.Size = UDim2.new(1, -170, 0, 20)
				s.BackgroundTransparency = 1
				s.Font = Theme.Fonts.Regular
				s.TextSize = 14
				s.TextColor3 = Theme.Colors.TextSecondary
				s.TextXAlignment = Enum.TextXAlignment.Left
				s.Text = data.topResult.artist
				s.Parent = card

				local playBtn = Instance.new("TextButton")
				playBtn.AnchorPoint = Vector2.new(1, 0.5)
				playBtn.Position = UDim2.new(1, -8, 0.5, 0)
				playBtn.Size = UDim2.fromOffset(44, 44)
				playBtn.BackgroundColor3 = Theme.Colors.PillActiveBg
				playBtn.Text = ""
				playBtn.Parent = card
				Components.corner(playBtn, Theme.Radii.Pill)

				local pIcon = Instance.new("ImageLabel")
				pIcon.AnchorPoint = Vector2.new(0.5, 0.5)
				pIcon.Position = UDim2.fromScale(0.53, 0.5)
				pIcon.Size = UDim2.fromOffset(22, 22)
				pIcon.BackgroundTransparency = 1
				pIcon.Parent = playBtn
				Icons.apply(pIcon, "play", Theme.Colors.PillActiveText)

				playBtn.MouseButton1Click:Connect(function()
					Player.playTrack(data.topResult, data.items, 1)
				end)
			end

			local listHeader = Instance.new("TextLabel")
			listHeader.LayoutOrder = order
			order = order + 1
			listHeader.Size = UDim2.new(1, 0, 0, 26)
			listHeader.BackgroundTransparency = 1
			listHeader.Font = Theme.Fonts.Bold
			listHeader.TextSize = 18
			listHeader.TextColor3 = Theme.Colors.TextPrimary
			listHeader.TextXAlignment = Enum.TextXAlignment.Left
			listHeader.Text = currentType == "videos" and "Videos" or "Songs"
			listHeader.Parent = resultsWrap

			for idx, item in ipairs(data.items or {}) do
				local isAct = Player.currentTrack and Player.currentTrack.id == item.id
				local row = Components.trackRow(resultsWrap, item, isAct, Player.loadThumb, function(tr)
					Player.playTrack(tr, data.items, idx)
				end, onMore)
				row.LayoutOrder = order
				order = order + 1
			end
		end)
	end

	local function renderFilters()
		for _, c in ipairs(filterBar:GetChildren()) do
			if c:IsA("TextButton") then
				c:Destroy()
			end
		end
		local defs = {
			{ id = "all", label = "All" },
			{ id = "songs", label = "Songs" },
			{ id = "videos", label = "Videos" },
		}
		for i, d in ipairs(defs) do
			local chip = Components.pillChip(filterBar, d.label, currentType == d.id, function()
				currentType = d.id
				renderFilters()
				if currentQuery ~= "" then
					runSearch(currentQuery, currentType)
				end
			end)
			chip.LayoutOrder = i
		end
	end

	renderFilters()

	return {
		frame = scroll,
		search = function(q)
			renderFilters()
			runSearch(q, currentType)
		end,
	}
end

return SearchView
