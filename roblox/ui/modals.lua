local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")
local GuiService = game:GetService("GuiService")

local Theme = require("ui/theme")
local Icons = require("ui/icons")
local Components = require("ui/components")
local Player = require("core/player")

local Modals = {}

local overlayRoot = nil

function Modals.init(screenGui)
	overlayRoot = Instance.new("Frame")
	overlayRoot.Name = "YTM_Modals"
	overlayRoot.Size = UDim2.fromScale(1, 1)
	overlayRoot.BackgroundTransparency = 1
	overlayRoot.ZIndex = 100
	overlayRoot.Visible = false
	overlayRoot.Parent = screenGui
end

local function clearOverlay()
	if not overlayRoot then
		return
	end
	for _, c in ipairs(overlayRoot:GetChildren()) do
		c:Destroy()
	end
	overlayRoot.Visible = false
end

local function createBackdrop(dimTransparency)
	clearOverlay()
	overlayRoot.Visible = true
	local back = Instance.new("TextButton")
	back.Size = UDim2.fromScale(1, 1)
	back.BackgroundColor3 = Color3.new(0, 0, 0)
	back.BackgroundTransparency = dimTransparency or 0.55
	back.Text = ""
	back.AutoButtonColor = false
	back.ZIndex = 101
	back.Parent = overlayRoot
	back.MouseButton1Click:Connect(clearOverlay)
	return back
end

-- Create or Rename playlist dialog
function Modals.openPlaylistForm(mode, existingIdx, trackToAdd)
	if not overlayRoot then
		return
	end
	createBackdrop(0.45)

	local isEdit = mode == "edit"
	local existingPl = isEdit and Player.data.playlists[existingIdx] or nil

	local dlg = Instance.new("Frame")
	dlg.AnchorPoint = Vector2.new(0.5, 0.5)
	dlg.Position = UDim2.fromScale(0.5, 0.5)
	dlg.Size = UDim2.fromOffset(400, 260)
	dlg.BackgroundColor3 = Theme.Colors.BgModal
	dlg.ZIndex = 105
	dlg.Parent = overlayRoot
	Components.corner(dlg, Theme.Radii.Modal)
	Components.stroke(dlg, Theme.Colors.Divider, 0.82, 1)
	Components.padding(dlg, 20, 22, 18, 22)

	local heading = Components.label(
		dlg,
		isEdit and "Edit playlist" or "New playlist",
		18,
		"Bold",
		Theme.Colors.TextPrimary
	)
	heading.Size = UDim2.new(1, 0, 0, 24)
	heading.ZIndex = 106

	local nameLbl = Components.label(dlg, "Title", 12, "Medium", Theme.Colors.TextSecondary)
	nameLbl.Position = UDim2.fromOffset(0, 38)
	nameLbl.Size = UDim2.new(1, 0, 0, 16)
	nameLbl.ZIndex = 106

	local nameBox = Instance.new("TextBox")
	nameBox.Position = UDim2.fromOffset(0, 58)
	nameBox.Size = UDim2.new(1, 0, 0, 38)
	nameBox.BackgroundColor3 = Theme.Colors.BgPrimary
	nameBox.PlaceholderText = "My Mix, Late Night..."
	nameBox.PlaceholderColor3 = Theme.Colors.TextMuted
	nameBox.Text = existingPl and existingPl.name or ""
	nameBox.TextSize = 14
	nameBox.TextColor3 = Theme.Colors.TextPrimary
	nameBox.TextXAlignment = Enum.TextXAlignment.Left
	nameBox.ClearTextOnFocus = false
	nameBox.ZIndex = 106
	Theme.applyFont(nameBox, "Regular")
	nameBox.Parent = dlg
	Components.corner(nameBox, Theme.Radii.Card)
	Components.stroke(nameBox, Theme.Colors.Divider, 0.84, 1)
	Components.padding(nameBox, 0, 12, 0, 12)

	local descLbl = Components.label(dlg, "Description", 12, "Medium", Theme.Colors.TextSecondary)
	descLbl.Position = UDim2.fromOffset(0, 108)
	descLbl.Size = UDim2.new(1, 0, 0, 16)
	descLbl.ZIndex = 106

	local descBox = Instance.new("TextBox")
	descBox.Position = UDim2.fromOffset(0, 128)
	descBox.Size = UDim2.new(1, 0, 0, 38)
	descBox.BackgroundColor3 = Theme.Colors.BgPrimary
	descBox.PlaceholderText = "Optional notes"
	descBox.PlaceholderColor3 = Theme.Colors.TextMuted
	descBox.Text = existingPl and (existingPl.description or "") or ""
	descBox.TextSize = 14
	descBox.TextColor3 = Theme.Colors.TextPrimary
	descBox.TextXAlignment = Enum.TextXAlignment.Left
	descBox.ClearTextOnFocus = false
	descBox.ZIndex = 106
	Theme.applyFont(descBox, "Regular")
	descBox.Parent = dlg
	Components.corner(descBox, Theme.Radii.Card)
	Components.stroke(descBox, Theme.Colors.Divider, 0.84, 1)
	Components.padding(descBox, 0, 12, 0, 12)

	local btns = Instance.new("Frame")
	btns.AnchorPoint = Vector2.new(1, 1)
	btns.Position = UDim2.fromScale(1, 1)
	btns.Size = UDim2.fromOffset(220, 36)
	btns.BackgroundTransparency = 1
	btns.ZIndex = 106
	btns.Parent = dlg
	Components.listLayout(btns, Enum.FillDirection.Horizontal, 10, Enum.HorizontalAlignment.Right)

	local cancelBtn = Components.pillChip(btns, "Cancel", false, clearOverlay)
	cancelBtn.ZIndex = 107

	local saveBtn = Instance.new("TextButton")
	saveBtn.Size = UDim2.fromOffset(96, 36)
	saveBtn.BackgroundColor3 = Theme.Colors.PillActiveBg
	saveBtn.Text = isEdit and "Save" or "Create"
	saveBtn.TextSize = 14
	saveBtn.TextColor3 = Theme.Colors.PillActiveText
	saveBtn.AutoButtonColor = false
	saveBtn.ZIndex = 107
	Theme.applyFont(saveBtn, "Medium")
	saveBtn.Parent = btns
	Components.corner(saveBtn, Theme.Radii.Pill)

	saveBtn.MouseButton1Click:Connect(function()
		local title = nameBox.Text
		local desc = descBox.Text
		if isEdit and existingIdx then
			Player.renamePlaylist(existingIdx, title, desc)
		else
			local newIdx = Player.createPlaylist(title, desc)
			if trackToAdd and newIdx then
				Player.addTrackToPlaylist(newIdx, trackToAdd)
			end
		end
		clearOverlay()
	end)

	task.defer(function()
		if nameBox.Parent then
			nameBox:CaptureFocus()
		end
	end)
end

-- Save to Playlist modal picker
function Modals.openAddToPlaylist(track)
	if not overlayRoot or not track then
		return
	end
	createBackdrop(0.45)

	local dlg = Instance.new("Frame")
	dlg.AnchorPoint = Vector2.new(0.5, 0.5)
	dlg.Position = UDim2.fromScale(0.5, 0.5)
	dlg.Size = UDim2.fromOffset(360, 380)
	dlg.BackgroundColor3 = Theme.Colors.BgModal
	dlg.ZIndex = 105
	dlg.Parent = overlayRoot
	Components.corner(dlg, Theme.Radii.Modal)
	Components.stroke(dlg, Theme.Colors.Divider, 0.82, 1)
	Components.padding(dlg, 18, 18, 16, 18)

	local head = Components.label(dlg, "Save to playlist", 17, "Bold", Theme.Colors.TextPrimary)
	head.Size = UDim2.new(1, -32, 0, 24)
	head.ZIndex = 106

	local closeBtn = Components.iconButton(dlg, "close", 28, 18, clearOverlay)
	closeBtn.AnchorPoint = Vector2.new(1, 0)
	closeBtn.Position = UDim2.fromScale(1, 0)
	closeBtn.ZIndex = 107

	local list = Instance.new("ScrollingFrame")
	list.Position = UDim2.fromOffset(0, 38)
	list.Size = UDim2.new(1, 0, 1, -88)
	list.BackgroundTransparency = 1
	list.BorderSizePixel = 0
	list.ScrollBarThickness = 3
	list.CanvasSize = UDim2.new(0, 0, 0, 0)
	list.AutomaticCanvasSize = Enum.AutomaticSize.Y
	list.ZIndex = 106
	list.Parent = dlg
	Components.listLayout(list, Enum.FillDirection.Vertical, 4)

	local pls = Player.data.playlists or {}
	if #pls == 0 then
		local empty = Components.label(list, "No playlists yet. Create one below.", 13, "Regular", Theme.Colors.TextSecondary)
		empty.Size = UDim2.new(1, 0, 0, 32)
		empty.ZIndex = 107
	else
		for idx, pl in ipairs(pls) do
			local row = Instance.new("TextButton")
			row.Size = UDim2.new(1, 0, 0, 44)
			row.BackgroundColor3 = Theme.Colors.SurfaceHover
			row.BackgroundTransparency = 1
			row.Text = ""
			row.AutoButtonColor = false
			row.ZIndex = 107
			row.Parent = list
			Components.corner(row, Theme.Radii.Card)

			local ic = Instance.new("ImageLabel")
			ic.AnchorPoint = Vector2.new(0, 0.5)
			ic.Position = UDim2.new(0, 10, 0.5, 0)
			ic.Size = UDim2.fromOffset(20, 20)
			ic.BackgroundTransparency = 1
			ic.ZIndex = 108
			ic.Parent = row
			Icons.apply(ic, "library", Theme.Colors.TextSecondary)

			local nm = Components.label(row, pl.name, 14, "Medium", Theme.Colors.TextPrimary)
			nm.Position = UDim2.fromOffset(40, 4)
			nm.Size = UDim2.new(1, -54, 0, 20)
			nm.ZIndex = 108

			local sub = Components.label(row, tostring(#(pl.tracks or {})) .. " tracks", 11, "Regular", Theme.Colors.TextMuted)
			sub.Position = UDim2.fromOffset(40, 24)
			sub.Size = UDim2.new(1, -54, 0, 16)
			sub.ZIndex = 108

			row.MouseEnter:Connect(function()
				Components.tween(row, Theme.Tweens.Fast, { BackgroundTransparency = 0.9 })
			end)
			row.MouseLeave:Connect(function()
				Components.tween(row, Theme.Tweens.Fast, { BackgroundTransparency = 1 })
			end)
			row.MouseButton1Click:Connect(function()
				Player.addTrackToPlaylist(idx, track)
				clearOverlay()
			end)
		end
	end

	local newBtn = Instance.new("TextButton")
	newBtn.AnchorPoint = Vector2.new(0, 1)
	newBtn.Position = UDim2.fromScale(0, 1)
	newBtn.Size = UDim2.new(1, 0, 0, 38)
	newBtn.BackgroundColor3 = Theme.Colors.PillActiveBg
	newBtn.Text = "+  New playlist"
	newBtn.TextSize = 14
	newBtn.TextColor3 = Theme.Colors.PillActiveText
	newBtn.AutoButtonColor = false
	newBtn.ZIndex = 107
	Theme.applyFont(newBtn, "Medium")
	newBtn.Parent = dlg
	Components.corner(newBtn, Theme.Radii.Pill)

	newBtn.MouseButton1Click:Connect(function()
		Modals.openPlaylistForm("create", nil, track)
	end)
end

-- Floating YouTube Music Context Menu
function Modals.showTrackMenu(track, anchorNode, opts)
	if not overlayRoot or not track then
		return
	end
	opts = opts or {}
	createBackdrop(0.85)

	local actions = {
		{
			label = "Play now",
			icon = "play",
			fn = function()
				Player.playTrack(track)
			end,
		},
		{
			label = "Play next",
			icon = "playlist_play",
			fn = function()
				Player.playNext(track)
			end,
		},
		{
			label = "Add to queue",
			icon = "queue_music",
			fn = function()
				Player.addToQueue(track)
			end,
		},
		{
			label = "Save to playlist",
			icon = "playlist_add",
			fn = function()
				Modals.openAddToPlaylist(track)
			end,
			keepModal = true,
		},
		{
			label = Player.isLiked(track.id) and "Remove from Liked" or "Add to Liked Music",
			icon = "thumb_up",
			fn = function()
				Player.toggleLike(track)
			end,
		},
		{
			label = Player.isDisliked(track.id) and "Remove Dislike" or "Dislike",
			icon = "thumb_down",
			fn = function()
				Player.toggleDislike(track)
			end,
		},
		{
			label = Player.isDownloaded(track.id) and "Downloaded (MP3)" or "Download MP3",
			icon = Player.isDownloaded(track.id) and "check" or "download",
			fn = function()
				Player.downloadTrack(track)
			end,
		},
		{
			label = "Copy YouTube link",
			icon = "copy",
			fn = function()
				local url = "https://music.youtube.com/watch?v=" .. tostring(track.id)
				if type(setclipboard) == "function" then
					pcall(setclipboard, url)
					Player.toast("Link copied to clipboard")
				else
					Player.toast(url)
				end
			end,
		},
	}

	if opts.playlistIdx and opts.trackIdx then
		table.insert(actions, {
			label = "Remove from playlist",
			icon = "delete",
			fn = function()
				Player.removeTrackFromPlaylist(opts.playlistIdx, opts.trackIdx)
				Player.toast("Removed from playlist")
			end,
		})
	end

	local menuW = 224
	local menuH = #actions * 38 + 14
	local rootSize = overlayRoot.AbsoluteSize
	local maxY = math.max(12, rootSize.Y - Theme.Layout.PlayerBarHeight - menuH - 12)
	local maxX = math.max(12, rootSize.X - menuW - 12)

	local posX, posY
	if anchorNode and anchorNode.AbsolutePosition and anchorNode.AbsoluteSize.X < 64 then
		-- Anchored to a small icon button (⋮)
		local ap = anchorNode.AbsolutePosition
		local as = anchorNode.AbsoluteSize
		posX = (ap.X + as.X - menuW < 12) and (ap.X) or (ap.X + as.X - menuW)
		if ap.Y + as.Y + 4 + menuH > rootSize.Y - Theme.Layout.PlayerBarHeight - 8 then
			posY = ap.Y - menuH - 4
		else
			posY = ap.Y + as.Y + 4
		end
	else
		-- Right-click anywhere on row/card: position at cursor
		local mouseLoc = UserInputService:GetMouseLocation() - GuiService:GetGuiInset()
		posX = (mouseLoc.X + menuW > rootSize.X - 12) and (mouseLoc.X - menuW) or mouseLoc.X
		posY = (mouseLoc.Y + menuH > rootSize.Y - Theme.Layout.PlayerBarHeight - 8) and (mouseLoc.Y - menuH) or mouseLoc.Y
	end
	posX = math.clamp(posX, 12, maxX)
	posY = math.clamp(posY, 12, maxY)

	local card = Instance.new("Frame")
	card.Position = UDim2.fromOffset(posX, posY)
	card.Size = UDim2.fromOffset(menuW, menuH)
	card.BackgroundColor3 = Theme.Colors.BgModal
	card.ZIndex = 110
	card.Parent = overlayRoot
	Components.corner(card, Theme.Radii.Card)
	Components.stroke(card, Theme.Colors.Divider, 0.82, 1)
	Components.padding(card, 7, 6, 7, 6)
	Components.listLayout(card, Enum.FillDirection.Vertical, 2)

	local cScale = Instance.new("UIScale")
	cScale.Scale = 0.9
	cScale.Parent = card
	Components.tween(cScale, TweenInfo.new(0.22, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = 1 })

	for _, item in ipairs(actions) do
		local btn = Instance.new("TextButton")
		btn.Size = UDim2.new(1, 0, 0, 36)
		btn.BackgroundColor3 = Theme.Colors.SurfaceHover
		btn.BackgroundTransparency = 1
		btn.Text = ""
		btn.AutoButtonColor = false
		btn.ZIndex = 111
		btn.Parent = card
		Components.corner(btn, Theme.Radii.MiniThumb)

		local ic = Instance.new("ImageLabel")
		ic.AnchorPoint = Vector2.new(0, 0.5)
		ic.Position = UDim2.new(0, 10, 0.5, 0)
		ic.Size = UDim2.fromOffset(18, 18)
		ic.BackgroundTransparency = 1
		ic.ZIndex = 112
		ic.Parent = btn
		Icons.apply(ic, item.icon, Theme.Colors.TextSecondary)

		local lbl = Components.label(btn, item.label, 13, "Medium", Theme.Colors.TextPrimary)
		lbl.Position = UDim2.fromOffset(36, 0)
		lbl.Size = UDim2.new(1, -44, 1, 0)
		lbl.ZIndex = 112

		btn.MouseEnter:Connect(function()
			Components.tween(btn, Theme.Tweens.Fast, { BackgroundTransparency = 0.88 })
		end)
		btn.MouseLeave:Connect(function()
			Components.tween(btn, Theme.Tweens.Fast, { BackgroundTransparency = 1 })
		end)
		btn.MouseButton1Click:Connect(function()
			if not item.keepModal then
				clearOverlay()
			end
			item.fn()
		end)
	end
end

local LANGUAGES = {
	{ code = "af", name = "Afrikaans", flag = "🇿🇦" },
	{ code = "sq", name = "Albanian", flag = "🇦🇱" },
	{ code = "am", name = "Amharic", flag = "🇪🇹" },
	{ code = "ar", name = "Arabic", flag = "🇸🇦" },
	{ code = "hy", name = "Armenian", flag = "🇦🇲" },
	{ code = "as", name = "Assamese", flag = "🇮🇳" },
	{ code = "ay", name = "Aymara", flag = "🇧🇴" },
	{ code = "az", name = "Azerbaijani", flag = "🇦🇿" },
	{ code = "bm", name = "Bambara", flag = "🇲🇱" },
	{ code = "eu", name = "Basque", flag = "🇪🇸" },
	{ code = "be", name = "Belarusian", flag = "🇧🇾" },
	{ code = "bn", name = "Bengali", flag = "🇧🇩" },
	{ code = "bho", name = "Bhojpuri", flag = "🇮🇳" },
	{ code = "bs", name = "Bosnian", flag = "🇧🇦" },
	{ code = "bg", name = "Bulgarian", flag = "🇧🇬" },
	{ code = "ca", name = "Catalan", flag = "🇪🇸" },
	{ code = "ceb", name = "Cebuano", flag = "🇵🇭" },
	{ code = "ny", name = "Chichewa", flag = "🇲🇼" },
	{ code = "zh-CN", name = "Chinese (Simplified)", flag = "🇨🇳" },
	{ code = "zh-TW", name = "Chinese (Traditional)", flag = "🇹🇼" },
	{ code = "co", name = "Corsican", flag = "🇫🇷" },
	{ code = "hr", name = "Croatian", flag = "🇭🇷" },
	{ code = "cs", name = "Czech", flag = "🇨🇿" },
	{ code = "da", name = "Danish", flag = "🇩🇰" },
	{ code = "dv", name = "Dhivehi", flag = "🇲🇻" },
	{ code = "doi", name = "Dogri", flag = "🇮🇳" },
	{ code = "nl", name = "Dutch", flag = "🇳🇱" },
	{ code = "en", name = "English", flag = "🇬🇧" },
	{ code = "eo", name = "Esperanto", flag = "🌍" },
	{ code = "et", name = "Estonian", flag = "🇪🇪" },
	{ code = "ee", name = "Ewe", flag = "🇬🇭" },
	{ code = "tl", name = "Filipino", flag = "🇵🇭" },
	{ code = "fi", name = "Finnish", flag = "🇫🇮" },
	{ code = "fr", name = "French", flag = "🇫🇷" },
	{ code = "fy", name = "Frisian", flag = "🇳🇱" },
	{ code = "gl", name = "Galician", flag = "🇪🇸" },
	{ code = "ka", name = "Georgian", flag = "🇬🇪" },
	{ code = "de", name = "German", flag = "🇩🇪" },
	{ code = "el", name = "Greek", flag = "🇬🇷" },
	{ code = "gn", name = "Guarani", flag = "🇵🇾" },
	{ code = "gu", name = "Gujarati", flag = "🇮🇳" },
	{ code = "ht", name = "Haitian Creole", flag = "🇭🇹" },
	{ code = "ha", name = "Hausa", flag = "🇳🇬" },
	{ code = "haw", name = "Hawaiian", flag = "🇺🇸" },
	{ code = "iw", name = "Hebrew", flag = "🇮🇱" },
	{ code = "hi", name = "Hindi", flag = "🇮🇳" },
	{ code = "hmn", name = "Hmong", flag = "🇱🇦" },
	{ code = "hu", name = "Hungarian", flag = "🇭🇺" },
	{ code = "is", name = "Icelandic", flag = "🇮🇸" },
	{ code = "ig", name = "Igbo", flag = "🇳🇬" },
	{ code = "ilo", name = "Ilocano", flag = "🇵🇭" },
	{ code = "id", name = "Indonesian", flag = "🇮🇩" },
	{ code = "ga", name = "Irish", flag = "🇮🇪" },
	{ code = "it", name = "Italian", flag = "🇮🇹" },
	{ code = "ja", name = "Japanese", flag = "🇯🇵" },
	{ code = "jw", name = "Javanese", flag = "🇮🇩" },
	{ code = "kn", name = "Kannada", flag = "🇮🇳" },
	{ code = "kk", name = "Kazakh", flag = "🇰🇿" },
	{ code = "km", name = "Khmer", flag = "🇰🇭" },
	{ code = "rw", name = "Kinyarwanda", flag = "🇷🇼" },
	{ code = "gom", name = "Konkani", flag = "🇮🇳" },
	{ code = "ko", name = "Korean", flag = "🇰🇷" },
	{ code = "kri", name = "Krio", flag = "🇸🇱" },
	{ code = "ku", name = "Kurdish (Kurmanji)", flag = "🇹🇷" },
	{ code = "ckb", name = "Kurdish (Sorani)", flag = "🇮🇶" },
	{ code = "ky", name = "Kyrgyz", flag = "🇰🇬" },
	{ code = "lo", name = "Lao", flag = "🇱🇦" },
	{ code = "la", name = "Latin", flag = "🇻🇦" },
	{ code = "lv", name = "Latvian", flag = "🇱🇻" },
	{ code = "ln", name = "Lingala", flag = "🇨🇩" },
	{ code = "lt", name = "Lithuanian", flag = "🇱🇹" },
	{ code = "lg", name = "Luganda", flag = "🇺🇬" },
	{ code = "lb", name = "Luxembourgish", flag = "🇱🇺" },
	{ code = "mk", name = "Macedonian", flag = "🇲🇰" },
	{ code = "mai", name = "Maithili", flag = "🇮🇳" },
	{ code = "mg", name = "Malagasy", flag = "🇲🇬" },
	{ code = "ms", name = "Malay", flag = "🇲🇾" },
	{ code = "ml", name = "Malayalam", flag = "🇮🇳" },
	{ code = "mt", name = "Maltese", flag = "🇲🇹" },
	{ code = "mi", name = "Maori", flag = "🇳🇿" },
	{ code = "mr", name = "Marathi", flag = "🇮🇳" },
	{ code = "mni-Mtei", name = "Meiteilon", flag = "🇮🇳" },
	{ code = "lus", name = "Mizo", flag = "🇮🇳" },
	{ code = "mn", name = "Mongolian", flag = "🇲🇳" },
	{ code = "my", name = "Myanmar (Burmese)", flag = "🇲🇲" },
	{ code = "ne", name = "Nepali", flag = "🇳🇵" },
	{ code = "no", name = "Norwegian", flag = "🇳🇴" },
	{ code = "or", name = "Odia (Oriya)", flag = "🇮🇳" },
	{ code = "om", name = "Oromo", flag = "🇪🇹" },
	{ code = "ps", name = "Pashto", flag = "🇦🇫" },
	{ code = "fa", name = "Persian", flag = "🇮🇷" },
	{ code = "pl", name = "Polish", flag = "🇵🇱" },
	{ code = "pt", name = "Portuguese", flag = "🇵🇹" },
	{ code = "pa", name = "Punjabi", flag = "🇮🇳" },
	{ code = "qu", name = "Quechua", flag = "🇵🇪" },
	{ code = "ro", name = "Romanian", flag = "🇷🇴" },
	{ code = "ru", name = "Russian", flag = "🇷🇺" },
	{ code = "sm", name = "Samoan", flag = "🇼🇸" },
	{ code = "sa", name = "Sanskrit", flag = "🇮🇳" },
	{ code = "gd", name = "Scots Gaelic", flag = "🏴" },
	{ code = "nso", name = "Sepedi", flag = "🇿🇦" },
	{ code = "sr", name = "Serbian", flag = "🇷🇸" },
	{ code = "st", name = "Sesotho", flag = "🇱🇸" },
	{ code = "sn", name = "Shona", flag = "🇿🇼" },
	{ code = "sd", name = "Sindhi", flag = "🇵🇰" },
	{ code = "si", name = "Sinhala", flag = "🇱🇰" },
	{ code = "sk", name = "Slovak", flag = "🇸🇰" },
	{ code = "sl", name = "Slovenian", flag = "🇸🇮" },
	{ code = "so", name = "Somali", flag = "🇸🇴" },
	{ code = "es", name = "Spanish", flag = "🇪🇸" },
	{ code = "su", name = "Sundanese", flag = "🇮🇩" },
	{ code = "sw", name = "Swahili", flag = "🇰🇪" },
	{ code = "sv", name = "Swedish", flag = "🇸🇪" },
	{ code = "tg", name = "Tajik", flag = "🇹🇯" },
	{ code = "ta", name = "Tamil", flag = "🇮🇳" },
	{ code = "tt", name = "Tatar", flag = "🇷🇺" },
	{ code = "te", name = "Telugu", flag = "🇮🇳" },
	{ code = "th", name = "Thai", flag = "🇹🇭" },
	{ code = "ti", name = "Tigrinya", flag = "🇪🇷" },
	{ code = "ts", name = "Tsonga", flag = "🇿🇦" },
	{ code = "tr", name = "Turkish", flag = "🇹🇷" },
	{ code = "tk", name = "Turkmen", flag = "🇹🇲" },
	{ code = "ak", name = "Twi", flag = "🇬🇭" },
	{ code = "uk", name = "Ukrainian", flag = "🇺🇦" },
	{ code = "ur", name = "Urdu", flag = "🇵🇰" },
	{ code = "ug", name = "Uyghur", flag = "🇨🇳" },
	{ code = "uz", name = "Uzbek", flag = "🇺🇿" },
	{ code = "vi", name = "Vietnamese", flag = "🇻🇳" },
	{ code = "cy", name = "Welsh", flag = "🏴" },
	{ code = "xh", name = "Xhosa", flag = "🇿🇦" },
	{ code = "yi", name = "Yiddish", flag = "🇮🇱" },
	{ code = "yo", name = "Yoruba", flag = "🇳🇬" },
	{ code = "zu", name = "Zulu", flag = "🇿🇦" },
}

function Modals.openLanguagePicker(currentCode, onSelect)
	if not overlayRoot then
		return
	end
	createBackdrop(0.55)

	local dlg = Instance.new("Frame")
	dlg.AnchorPoint = Vector2.new(0.5, 0.5)
	dlg.Position = UDim2.fromScale(0.5, 0.5)
	dlg.Size = UDim2.fromOffset(520, 480)
	dlg.BackgroundColor3 = Theme.Colors.BgModal
	dlg.ZIndex = 105
	dlg.Parent = overlayRoot
	Components.corner(dlg, Theme.Radii.Modal)
	Components.stroke(dlg, Theme.Colors.Divider, 0.8, 1)
	Components.padding(dlg, 18, 20, 18, 20)

	local head = Components.label(dlg, "Translate Lyrics (133 Languages)", 18, "Bold", Theme.Colors.TextPrimary)
	head.Size = UDim2.new(1, -36, 0, 24)
	head.ZIndex = 106

	local closeBtn = Components.iconButton(dlg, "close", 28, 18, clearOverlay)
	closeBtn.AnchorPoint = Vector2.new(1, 0)
	closeBtn.Position = UDim2.fromScale(1, 0)
	closeBtn.ZIndex = 107

	local searchBox = Instance.new("TextBox")
	searchBox.Position = UDim2.fromOffset(0, 34)
	searchBox.Size = UDim2.new(1, 0, 0, 38)
	searchBox.BackgroundColor3 = Theme.Colors.BgPrimary
	searchBox.PlaceholderText = "Search language or ISO code (e.g. Russian, ja, es)..."
	searchBox.PlaceholderColor3 = Theme.Colors.TextMuted
	searchBox.Text = ""
	searchBox.TextSize = 13
	searchBox.TextColor3 = Theme.Colors.TextPrimary
	searchBox.TextXAlignment = Enum.TextXAlignment.Left
	searchBox.ClearTextOnFocus = false
	searchBox.ZIndex = 106
	Theme.applyFont(searchBox, "Regular")
	searchBox.Parent = dlg
	Components.corner(searchBox, Theme.Radii.Card)
	Components.stroke(searchBox, Theme.Colors.Divider, 0.84, 1)
	Components.padding(searchBox, 0, 12, 0, 12)

	local list = Instance.new("ScrollingFrame")
	list.Position = UDim2.fromOffset(0, 82)
	list.Size = UDim2.new(1, 0, 1, -82)
	list.BackgroundTransparency = 1
	list.BorderSizePixel = 0
	list.ScrollBarThickness = 4
	list.ScrollBarImageColor3 = Theme.Colors.TextMuted
	list.CanvasSize = UDim2.new(0, 0, 0, 0)
	list.AutomaticCanvasSize = Enum.AutomaticSize.Y
	list.ZIndex = 106
	list.Parent = dlg

	local grid = Instance.new("UIGridLayout")
	grid.CellSize = UDim2.new(0.49, 0, 0, 38)
	grid.CellPadding = UDim2.fromOffset(8, 6)
	grid.SortOrder = Enum.SortOrder.LayoutOrder
	grid.Parent = list

	local function renderList(filter)
		for _, c in ipairs(list:GetChildren()) do
			if c:IsA("TextButton") then
				c:Destroy()
			end
		end
		local q = string.lower((filter or ""):match("^%s*(.-)%s*$"))
		local ord = 1

		local function addRow(code, text, selected)
			local b = Instance.new("TextButton")
			b.LayoutOrder = ord
			ord = ord + 1
			b.BackgroundColor3 = selected and Theme.Colors.AccentRed or Theme.Colors.SurfaceHover
			b.BackgroundTransparency = selected and 0.78 or 0.93
			b.Text = ""
			b.AutoButtonColor = false
			b.ZIndex = 107
			b.Parent = list
			Components.corner(b, Theme.Radii.Card)
			Components.padding(b, 0, 10, 0, 10)

			local lbl = Components.label(b, text, 13, selected and "Bold" or "Medium", Theme.Colors.TextPrimary)
			lbl.Size = UDim2.fromScale(1, 1)
			lbl.ZIndex = 108

			b.MouseEnter:Connect(function()
				if not selected then
					Components.tween(b, Theme.Tweens.Fast, { BackgroundTransparency = 0.85 })
				end
			end)
			b.MouseLeave:Connect(function()
				if not selected then
					Components.tween(b, Theme.Tweens.Fast, { BackgroundTransparency = 0.93 })
				end
			end)
			b.MouseButton1Click:Connect(function()
				clearOverlay()
				if onSelect then
					onSelect(code)
				end
			end)
		end

		if q == "" or string.find("original off", q, 1, true) then
			addRow(nil, "🌐  Original (Off)", currentCode == nil)
		end
		for _, lang in ipairs(LANGUAGES) do
			local hay = string.lower(lang.name .. " " .. lang.code)
			if q == "" or string.find(hay, q, 1, true) then
				addRow(lang.code, string.format("%s  %s (%s)", lang.flag, lang.name, lang.code), currentCode == lang.code)
			end
		end
	end

	renderList("")
	searchBox:GetPropertyChangedSignal("Text"):Connect(function()
		renderList(searchBox.Text)
	end)
end

Modals.close = clearOverlay

return Modals
