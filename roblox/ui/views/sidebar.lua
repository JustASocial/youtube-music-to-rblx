local TweenService = game:GetService("TweenService")

local Theme = require("ui/theme")
local Icons = require("ui/icons")
local Components = require("ui/components")
local Player = require("core/player")
local Storage = require("core/storage")

local Sidebar = {}

function Sidebar.create(parent, callbacks)
	local expanded = Player.data.settings.sidebarExpanded ~= false

	local bar = Instance.new("Frame")
	bar.Name = "Sidebar"
	bar.Size = UDim2.new(0, expanded and Theme.Layout.SidebarExpanded or Theme.Layout.SidebarCollapsed, 1, 0)
	bar.BackgroundColor3 = Theme.Colors.BgPrimary
	bar.BackgroundTransparency = 0.15
	bar.BorderSizePixel = 0
	bar.ClipsDescendants = true
	bar.Parent = parent

	local rightBorder = Instance.new("Frame")
	rightBorder.AnchorPoint = Vector2.new(1, 0)
	rightBorder.Position = UDim2.fromScale(1, 0)
	rightBorder.Size = UDim2.new(0, 1, 1, 0)
	rightBorder.BackgroundColor3 = Theme.Colors.Divider
	rightBorder.BackgroundTransparency = 0.9
	rightBorder.BorderSizePixel = 0
	rightBorder.Parent = bar

	local scroll = Instance.new("ScrollingFrame")
	scroll.Size = UDim2.fromScale(1, 1)
	scroll.BackgroundTransparency = 1
	scroll.BorderSizePixel = 0
	scroll.ScrollBarThickness = 3
	scroll.ScrollBarImageColor3 = Theme.Colors.TextMuted
	scroll.ScrollBarImageTransparency = 0.75
	scroll.CanvasSize = UDim2.new(0, 0, 0, 0)
	scroll.AutomaticCanvasSize = Enum.AutomaticSize.Y
	scroll.Parent = bar
	Components.padding(scroll, 12, 10, 12, 10)
	Components.listLayout(scroll, Enum.FillDirection.Vertical, 4)

	local navButtons = {}
	local textLabels = {}
	local expandedOnlyNodes = {}

	local function createNavItem(id, label, iconName, order)
		local btn = Instance.new("TextButton")
		btn.LayoutOrder = order
		btn.Size = UDim2.new(1, 0, 0, Theme.Layout.SidebarItemHeight)
		btn.BackgroundColor3 = Theme.Colors.SurfaceHover
		btn.BackgroundTransparency = 1
		btn.Text = ""
		btn.AutoButtonColor = false
		btn.Parent = scroll
		Components.corner(btn, Theme.Radii.Card)

		local icon = Instance.new("ImageLabel")
		icon.AnchorPoint = Vector2.new(0, 0.5)
		icon.Position = UDim2.new(0, 14, 0.5, 0)
		icon.Size = UDim2.fromOffset(22, 22)
		icon.BackgroundTransparency = 1
		icon.Parent = btn
		Icons.apply(icon, iconName, Theme.Colors.TextPrimary)

		local txt = Instance.new("TextLabel")
		txt.Position = UDim2.fromOffset(52, 0)
		txt.Size = UDim2.new(1, -60, 1, 0)
		txt.BackgroundTransparency = 1
		Theme.applyFont(txt, "Medium")
		txt.TextSize = 15
		txt.TextColor3 = Theme.Colors.TextPrimary
		txt.TextXAlignment = Enum.TextXAlignment.Left
		txt.Text = label
		txt.Visible = expanded
		txt.Parent = btn
		table.insert(textLabels, txt)

		btn.MouseEnter:Connect(function()
			if navButtons[id].active then
				return
			end
			TweenService:Create(btn, Theme.Tweens.Fast, { BackgroundTransparency = 0.92 }):Play()
		end)
		btn.MouseLeave:Connect(function()
			if navButtons[id].active then
				return
			end
			TweenService:Create(btn, Theme.Tweens.Fast, { BackgroundTransparency = 1 }):Play()
		end)
		btn.MouseButton1Click:Connect(function()
			if callbacks.onNavigate then
				callbacks.onNavigate(id)
			end
		end)

		navButtons[id] = { btn = btn, active = false }
		return btn
	end

	createNavItem("home", "Home", "home", 1)
	createNavItem("explore", "Explore", "explore", 2)
	createNavItem("library", "Library", "library", 3)

	-- Divider
	local div = Instance.new("Frame")
	div.LayoutOrder = 4
	div.Size = UDim2.new(1, 0, 0, 1)
	div.BackgroundColor3 = Theme.Colors.Divider
	div.BackgroundTransparency = 0.88
	div.BorderSizePixel = 0
	div.Visible = expanded
	div.Parent = scroll
	table.insert(expandedOnlyNodes, div)

	-- New Playlist button
	local newPlBtn = Instance.new("TextButton")
	newPlBtn.LayoutOrder = 5
	newPlBtn.Size = UDim2.new(1, 0, 0, 38)
	newPlBtn.BackgroundColor3 = Theme.Colors.SurfaceHover
	newPlBtn.BackgroundTransparency = 0.9
	newPlBtn.Text = ""
	newPlBtn.AutoButtonColor = false
	newPlBtn.Visible = expanded
	newPlBtn.Parent = scroll
	Components.corner(newPlBtn, Theme.Radii.Pill)
	table.insert(expandedOnlyNodes, newPlBtn)

	local plusImg = Instance.new("ImageLabel")
	plusImg.AnchorPoint = Vector2.new(0, 0.5)
	plusImg.Position = UDim2.new(0, 16, 0.5, 0)
	plusImg.Size = UDim2.fromOffset(18, 18)
	plusImg.BackgroundTransparency = 1
	plusImg.Parent = newPlBtn
	Icons.apply(plusImg, "plus", Theme.Colors.TextPrimary)

	local plusLbl = Instance.new("TextLabel")
	plusLbl.Position = UDim2.fromOffset(42, 0)
	plusLbl.Size = UDim2.new(1, -50, 1, 0)
	plusLbl.BackgroundTransparency = 1
	Theme.applyFont(plusLbl, "Medium")
	plusLbl.TextSize = 14
	plusLbl.TextColor3 = Theme.Colors.TextPrimary
	plusLbl.TextXAlignment = Enum.TextXAlignment.Left
	plusLbl.Text = "New playlist"
	plusLbl.Parent = newPlBtn

	local playlistContainer = Instance.new("Frame")
	playlistContainer.LayoutOrder = 6
	playlistContainer.Size = UDim2.new(1, 0, 0, 0)
	playlistContainer.AutomaticSize = Enum.AutomaticSize.Y
	playlistContainer.BackgroundTransparency = 1
	playlistContainer.Visible = expanded
	playlistContainer.Parent = scroll
	Components.listLayout(playlistContainer, Enum.FillDirection.Vertical, 2)
	table.insert(expandedOnlyNodes, playlistContainer)

	local function refreshPlaylists()
		for _, c in ipairs(playlistContainer:GetChildren()) do
			if c:IsA("TextButton") then
				c:Destroy()
			end
		end

		-- Liked Music (pinned)
		local likedBtn = Instance.new("TextButton")
		likedBtn.Size = UDim2.new(1, 0, 0, 44)
		likedBtn.BackgroundColor3 = Theme.Colors.SurfaceHover
		likedBtn.BackgroundTransparency = 1
		likedBtn.Text = ""
		likedBtn.Parent = playlistContainer
		Components.corner(likedBtn, Theme.Radii.Card)

		local lt = Instance.new("TextLabel")
		lt.Position = UDim2.fromOffset(12, 4)
		lt.Size = UDim2.new(1, -36, 0, 18)
		lt.BackgroundTransparency = 1
		Theme.applyFont(lt, "Medium")
		lt.TextSize = 13
		lt.TextColor3 = Theme.Colors.TextPrimary
		lt.TextXAlignment = Enum.TextXAlignment.Left
		lt.Text = "Liked Music"
		lt.Parent = likedBtn

		local ls = Instance.new("TextLabel")
		ls.Position = UDim2.fromOffset(12, 22)
		ls.Size = UDim2.new(1, -36, 0, 16)
		ls.BackgroundTransparency = 1
		Theme.applyFont(ls, "Regular")
		ls.TextSize = 12
		ls.TextColor3 = Theme.Colors.TextSecondary
		ls.TextXAlignment = Enum.TextXAlignment.Left
		ls.Text = "Auto playlist"
		ls.Parent = likedBtn

		local pin = Instance.new("ImageLabel")
		pin.AnchorPoint = Vector2.new(1, 0.5)
		pin.Position = UDim2.new(1, -10, 0.5, 0)
		pin.Size = UDim2.fromOffset(14, 14)
		pin.BackgroundTransparency = 1
		pin.Parent = likedBtn
		Icons.apply(pin, "pin", Theme.Colors.TextSecondary)

		likedBtn.MouseButton1Click:Connect(function()
			if callbacks.onNavigate then
				callbacks.onNavigate("library")
			end
		end)

		for idx, pl in ipairs(Player.data.playlists or {}) do
			local pBtn = Instance.new("TextButton")
			pBtn.Size = UDim2.new(1, 0, 0, 40)
			pBtn.BackgroundColor3 = Theme.Colors.SurfaceHover
			pBtn.BackgroundTransparency = 1
			pBtn.Text = ""
			pBtn.Parent = playlistContainer
			Components.corner(pBtn, Theme.Radii.Card)

			local pt = Instance.new("TextLabel")
			pt.Position = UDim2.fromOffset(12, 0)
			pt.Size = UDim2.new(1, -24, 1, 0)
			pt.BackgroundTransparency = 1
			Theme.applyFont(pt, "Regular")
			pt.TextSize = 13
			pt.TextColor3 = Theme.Colors.TextPrimary
			pt.TextXAlignment = Enum.TextXAlignment.Left
			pt.TextTruncate = Enum.TextTruncate.AtEnd
			pt.Text = pl.name or ("Playlist #" .. idx)
			pt.Parent = pBtn

			pBtn.MouseButton1Click:Connect(function()
				if callbacks.onOpenPlaylist then
					callbacks.onOpenPlaylist(pl)
				end
			end)
		end
	end

	newPlBtn.MouseButton1Click:Connect(function()
		local count = #(Player.data.playlists or {}) + 1
		table.insert(Player.data.playlists, {
			name = "My Playlist #" .. count,
			tracks = {},
		})
		Storage.saveData(Player.data)
		refreshPlaylists()
		if callbacks.onToast then
			callbacks.onToast("Created My Playlist #" .. count)
		end
	end)

	refreshPlaylists()

	local function setActive(id)
		for k, item in pairs(navButtons) do
			local isAct = (k == id)
			item.active = isAct
			TweenService:Create(item.btn, Theme.Tweens.Fast, {
				BackgroundTransparency = isAct and 0.9 or 1,
			}):Play()
		end
	end

	local function toggle()
		expanded = not expanded
		Player.data.settings.sidebarExpanded = expanded
		Storage.saveData(Player.data)
		local targetW = expanded and Theme.Layout.SidebarExpanded or Theme.Layout.SidebarCollapsed
		TweenService:Create(bar, Theme.Tweens.Smooth, {
			Size = UDim2.new(0, targetW, 1, 0),
		}):Play()
		for _, lbl in ipairs(textLabels) do
			lbl.Visible = expanded
		end
		for _, node in ipairs(expandedOnlyNodes) do
			node.Visible = expanded
		end
	end

	return {
		frame = bar,
		setActive = setActive,
		toggle = toggle,
		refreshPlaylists = refreshPlaylists,
	}
end

return Sidebar
