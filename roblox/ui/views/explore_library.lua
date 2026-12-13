local Config = require("core/config")
local Http = require("core/http")
local Player = require("core/player")
local Theme = require("ui/theme")
local Components = require("ui/components")

local ExploreLibrary = {}

function ExploreLibrary.createExplore(parent, onMore)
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
	Components.padding(scroll, 18, 28, 96, 28)
	Components.listLayout(scroll, Enum.FillDirection.Vertical, 20)

	local loaded = false
	local function load()
		if loaded then
			return
		end
		loaded = true
		for i = 1, 4 do
			Components.skeleton(scroll, UDim2.new(1, 0, 0, 56), Theme.Radii.Card).LayoutOrder = i
		end
		task.spawn(function()
			local data = Http.getJson(Config.WORKER_URL .. "/home?browseId=FEmusic_explore")
			for _, c in ipairs(scroll:GetChildren()) do
				if c:IsA("GuiObject") then
					c:Destroy()
				end
			end
			if not data or not data.sections then
				return
			end
			local order = 1
			for _, sec in ipairs(data.sections) do
				local h = Instance.new("TextLabel")
				h.LayoutOrder = order
				order = order + 1
				h.Size = UDim2.new(1, 0, 0, 28)
				h.BackgroundTransparency = 1
				Theme.applyFont(h, "Bold")
				h.TextSize = 20
				h.TextColor3 = Theme.Colors.TextPrimary
				h.TextXAlignment = Enum.TextXAlignment.Left
				h.Text = sec.title or "Explore"
				h.Parent = scroll

				local car = Instance.new("ScrollingFrame")
				car.LayoutOrder = order
				order = order + 1
				car.Size = UDim2.new(1, 0, 0, 232)
				car.BackgroundTransparency = 1
				car.BorderSizePixel = 0
				car.ScrollBarThickness = 0
				car.ScrollingDirection = Enum.ScrollingDirection.X
				car.CanvasSize = UDim2.new(0, 0, 0, 0)
				car.AutomaticCanvasSize = Enum.AutomaticSize.X
				car.Parent = scroll
				Components.listLayout(car, Enum.FillDirection.Horizontal, 16)

				for idx, item in ipairs(sec.items) do
					Components.mediaCard(car, item, Player.loadThumb, function(tr)
						Player.playTrack(tr, sec.items, idx)
					end).LayoutOrder = idx
				end
			end
		end)
	end

	return { frame = scroll, load = load }
end

function ExploreLibrary.createLibrary(parent, onMore)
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
	Components.padding(scroll, 18, 28, 96, 28)
	Components.listLayout(scroll, Enum.FillDirection.Vertical, 16)

	local tabs = Instance.new("Frame")
	tabs.LayoutOrder = 1
	tabs.Size = UDim2.new(1, 0, 0, 38)
	tabs.BackgroundTransparency = 1
	tabs.Parent = scroll
	Components.listLayout(tabs, Enum.FillDirection.Horizontal, 10)

	local listWrap = Instance.new("Frame")
	listWrap.LayoutOrder = 2
	listWrap.Size = UDim2.new(1, 0, 0, 0)
	listWrap.AutomaticSize = Enum.AutomaticSize.Y
	listWrap.BackgroundTransparency = 1
	listWrap.Parent = scroll
	Components.listLayout(listWrap, Enum.FillDirection.Vertical, 6)

	local activeTab = "liked" -- "liked" | "history" | "playlists"

	local function refresh()
		for _, c in ipairs(tabs:GetChildren()) do
			if c:IsA("TextButton") then
				c:Destroy()
			end
		end
		for _, c in ipairs(listWrap:GetChildren()) do
			if c:IsA("GuiObject") then
				c:Destroy()
			end
		end

		local tabDefs = {
			{ id = "liked", label = "Liked Music" },
			{ id = "history", label = "Recent History" },
			{ id = "playlists", label = "Playlists" },
		}
		for i, td in ipairs(tabDefs) do
			local chip = Components.pillChip(tabs, td.label, activeTab == td.id, function()
				activeTab = td.id
				refresh()
			end)
			chip.LayoutOrder = i
		end

		local tracks = {}
		if activeTab == "liked" then
			for _, t in pairs(Player.data.liked or {}) do
				table.insert(tracks, t)
			end
		elseif activeTab == "history" then
			tracks = Player.data.history or {}
		elseif activeTab == "playlists" then
			for idx, pl in ipairs(Player.data.playlists or {}) do
				local card = Instance.new("TextButton")
				card.LayoutOrder = idx
				card.Size = UDim2.new(1, 0, 0, 52)
				card.BackgroundColor3 = Theme.Colors.SurfaceHover
				card.BackgroundTransparency = 0.92
				card.Text = ""
				card.Parent = listWrap
				Components.corner(card, Theme.Radii.Card)
				Components.padding(card, 0, 16, 0, 16)

				local lbl = Instance.new("TextLabel")
				lbl.Size = UDim2.new(1, -80, 1, 0)
				lbl.BackgroundTransparency = 1
				Theme.applyFont(lbl, "Medium")
				lbl.TextSize = 15
				lbl.TextColor3 = Theme.Colors.TextPrimary
				lbl.TextXAlignment = Enum.TextXAlignment.Left
				lbl.Text = string.format("%s  (%d tracks)", pl.name, #(pl.tracks or {}))
				lbl.Parent = card

				card.MouseButton1Click:Connect(function()
					if pl.tracks and #pl.tracks > 0 then
						Player.playTrack(pl.tracks[1], pl.tracks, 1)
					end
				end)
			end
			return
		end

		if #tracks == 0 then
			local empty = Instance.new("TextLabel")
			empty.Size = UDim2.new(1, 0, 0, 60)
			empty.BackgroundTransparency = 1
			Theme.applyFont(empty, "Regular")
			empty.TextSize = 14
			empty.TextColor3 = Theme.Colors.TextSecondary
			empty.Text = "Nothing here yet."
			empty.Parent = listWrap
			return
		end

		for idx, item in ipairs(tracks) do
			local isAct = Player.currentTrack and Player.currentTrack.id == item.id
			local row = Components.trackRow(listWrap, item, isAct, Player.loadThumb, function(tr)
				Player.playTrack(tr, tracks, idx)
			end, onMore)
			row.LayoutOrder = idx
		end
	end

	return { frame = scroll, refresh = refresh }
end

return ExploreLibrary
