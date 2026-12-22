local SoundService = game:GetService("SoundService")
local Workspace = game:GetService("Workspace")
local Players = game:GetService("Players")

local Storage = require("core/storage")
local Player = require("core/player")

local AudioMonitor = {}

local DEFAULT_SFX_NAMES = {
	Climbing = true, Running = true, Jumping = true, Landing = true,
	FreeFalling = true, Swimming = true, GettingUp = true, Died = true,
	Splash = true, Footstep = true, Walk = true,
}

local originalVolumes = setmetatable({}, { __mode = "k" })
local userOverrides = setmetatable({}, { __mode = "k" })
local muteBackups = setmetatable({}, { __mode = "k" })
local trackedSounds = setmetatable({}, { __mode = "k" })
local soundConns = setmetatable({}, { __mode = "k" })
local applyingSet = setmetatable({}, { __mode = "k" })

local initialized = false
local workspaceScanned = false
local scanningWorkspace = false
local listeners = {}

local function emitChanged()
	for _, fn in ipairs(listeners) do
		pcall(fn)
	end
end

function AudioMonitor.onChange(fn)
	table.insert(listeners, fn)
	return function()
		for i, f in ipairs(listeners) do
			if f == fn then
				table.remove(listeners, i)
				break
			end
		end
	end
end

function AudioMonitor.isOurSound(s)
	if not s then return true end
	if Player.sound and s == Player.sound then return true end
	return s.Name == "YTM_Audio" or s.Name == "YTM_Sound"
end

function AudioMonitor.isPrimitiveSfx(s)
	if DEFAULT_SFX_NAMES[s.Name] then
		return true
	end
	local p = s.Parent
	if p and p.Name == "HumanoidRootPart" and p.Parent and p.Parent:FindFirstChildOfClass("Humanoid") then
		return true
	end
	return false
end

function AudioMonitor.getSettings()
	local settings = Player.data and Player.data.settings
	if not settings then
		return 1, true
	end
	if settings.gameMasterVol == nil then settings.gameMasterVol = 1 end
	if settings.muteCharacterSfx == nil then settings.muteCharacterSfx = true end
	return math.clamp(tonumber(settings.gameMasterVol) or 1, 0, 1), settings.muteCharacterSfx ~= false
end

local function computeTargetVolume(s)
	local masterScale, muteCharSfx = AudioMonitor.getSettings()
	if muteCharSfx and AudioMonitor.isPrimitiveSfx(s) then
		return 0
	end
	local base = userOverrides[s]
	if base == nil then
		base = originalVolumes[s]
	end
	if base == nil then
		base = s.Volume
	end
	return math.max(0, base * masterScale)
end

local function enforceVolume(s)
	if not s or not s.Parent or AudioMonitor.isOurSound(s) then return end
	if originalVolumes[s] == nil then
		originalVolumes[s] = s.Volume
	end
	local target = computeTargetVolume(s)
	if math.abs(s.Volume - target) > 0.002 then
		applyingSet[s] = true
		pcall(function()
			s.Volume = target
		end)
		applyingSet[s] = nil
	end
end

local function trackSound(s)
	if not s or not s:IsA("Sound") or AudioMonitor.isOurSound(s) then return end
	if trackedSounds[s] then
		enforceVolume(s)
		return
	end
	trackedSounds[s] = true
	if originalVolumes[s] == nil then
		originalVolumes[s] = s.Volume
	end

	-- Intercept game scripts that reset or tween Volume after creation / playback.
	local c1 = s:GetPropertyChangedSignal("Volume"):Connect(function()
		if applyingSet[s] then return end
		local current = s.Volume
		local target = computeTargetVolume(s)
		if math.abs(current - target) > 0.002 then
			-- Record the game's newly intended volume as baseline only if we aren't actively overriding it,
			-- then immediately re-apply masterScale / mute rules.
			if userOverrides[s] == nil then
				local masterScale = AudioMonitor.getSettings()
				if masterScale > 0.001 then
					originalVolumes[s] = current
				elseif current > 0.001 then
					originalVolumes[s] = current
				end
			end
			enforceVolume(s)
		end
	end)

	local c2 = s:GetPropertyChangedSignal("Playing"):Connect(function()
		enforceVolume(s)
	end)

	soundConns[s] = { c1, c2 }
	enforceVolume(s)
end

local function untrackSound(s)
	trackedSounds[s] = nil
	local conns = soundConns[s]
	if conns then
		for _, c in ipairs(conns) do
			pcall(function() c:Disconnect() end)
		end
		soundConns[s] = nil
	end
end

function AudioMonitor.applyAll()
	for s in pairs(trackedSounds) do
		if s and s.Parent then
			enforceVolume(s)
		else
			untrackSound(s)
		end
	end
end

function AudioMonitor.setMasterVolume(vol, save)
	local settings = Player.data and Player.data.settings
	if settings then
		settings.gameMasterVol = math.clamp(tonumber(vol) or 1, 0, 1)
		if save then
			Storage.saveData(Player.data)
		end
	end
	AudioMonitor.applyAll()
end

function AudioMonitor.setMuteCharacterSfx(mute, save)
	local settings = Player.data and Player.data.settings
	if settings then
		settings.muteCharacterSfx = mute == true
		if save ~= false then
			Storage.saveData(Player.data)
		end
	end
	AudioMonitor.applyAll()
end

function AudioMonitor.setSoundVolume(s, displayedVol)
	if not s or not s.Parent then return end
	local masterScale = AudioMonitor.getSettings()
	local raw = math.max(0, tonumber(displayedVol) or 0)
	userOverrides[s] = masterScale > 0.002 and (raw / masterScale) or raw
	applyingSet[s] = true
	pcall(function()
		s.Volume = raw
	end)
	applyingSet[s] = nil
end

function AudioMonitor.toggleSoundMute(s)
	if not s or not s.Parent then return end
	local masterScale = AudioMonitor.getSettings()
	if s.Volume > 0.001 then
		muteBackups[s] = s.Volume
		userOverrides[s] = 0
		applyingSet[s] = true
		pcall(function() s.Volume = 0 end)
		applyingSet[s] = nil
	else
		local restore = muteBackups[s] or originalVolumes[s] or 0.5
		muteBackups[s] = nil
		userOverrides[s] = masterScale > 0.002 and (restore / masterScale) or restore
		applyingSet[s] = true
		pcall(function() s.Volume = restore end)
		applyingSet[s] = nil
	end
end

function AudioMonitor.restoreDefaults()
	local settings = Player.data and Player.data.settings
	if settings then
		settings.gameMasterVol = 1
		Storage.saveData(Player.data)
	end
	for s in pairs(userOverrides) do userOverrides[s] = nil end
	for s in pairs(muteBackups) do muteBackups[s] = nil end
	AudioMonitor.applyAll()
	emitChanged()
end

function AudioMonitor.getOriginalVolume(s)
	return originalVolumes[s] or (s and s.Volume) or 1
end

-- Time-sliced background scanner: never blocks a frame (>1.5ms yields to next frame).
local function scanRootBudgeted(root)
	if not root then return end
	local queue = root:GetChildren()
	local idx = 1
	local sliceStart = os.clock()
	while idx <= #queue do
		local node = queue[idx]
		idx += 1
		if node then
			if node:IsA("Sound") then
				trackSound(node)
			end
			-- Only descend into containers that commonly hold sounds or children, in slices
			local children = node:GetChildren()
			for j = 1, #children do
				table.insert(queue, children[j])
			end
		end
		if (idx % 60 == 0) and (os.clock() - sliceStart > 0.0015) then
			task.wait()
			sliceStart = os.clock()
		end
	end
end

function AudioMonitor.ensureWorkspaceScan(onDone)
	if workspaceScanned or scanningWorkspace then
		if onDone then onDone() end
		return
	end
	scanningWorkspace = true
	task.spawn(function()
		scanRootBudgeted(Workspace)
		workspaceScanned = true
		scanningWorkspace = false
		emitChanged()
		if onDone then onDone() end
	end)
end

function AudioMonitor.getSnapshot(filterMode)
	local shown = {}
	local liveCount, hiddenSfx, totalCount = 0, 0, 0
	for s in pairs(trackedSounds) do
		if s and s.Parent and not AudioMonitor.isOurSound(s) then
			totalCount += 1
			local playing = s.IsPlaying or s.Playing
			local sfx = AudioMonitor.isPrimitiveSfx(s)
			if sfx then hiddenSfx += 1 end
			if playing and not sfx then liveCount += 1 end

			local include = false
			if filterMode == "playing" then
				include = not sfx and playing
			elseif filterMode == "game" then
				include = not sfx and (playing or s.TimeLength > 0 or userOverrides[s] ~= nil or s.SoundGroup ~= nil)
			else
				include = playing or s.TimeLength > 0 or userOverrides[s] ~= nil
			end
			if include then
				table.insert(shown, s)
			end
		end
	end

	table.sort(shown, function(a, b)
		local ap = (a.IsPlaying or a.Playing) and 1 or 0
		local bp = (b.IsPlaying or b.Playing) and 1 or 0
		if ap ~= bp then return ap > bp end
		if a.Volume ~= b.Volume then return a.Volume > b.Volume end
		return a.Name < b.Name
	end)

	return {
		items = shown,
		liveCount = liveCount,
		hiddenSfx = hiddenSfx,
		totalCount = totalCount,
		scanning = scanningWorkspace,
	}
end

function AudioMonitor.init()
	if initialized then return end
	initialized = true

	-- Fast initial pass on SoundService & LocalPlayer (< 5ms total).
	for _, root in ipairs({ SoundService, Players.LocalPlayer }) do
		if root then
			for _, d in ipairs(root:GetDescendants()) do
				if d.ClassName == "Sound" then
					trackSound(d)
				end
			end
			root.DescendantAdded:Connect(function(d)
				if d.ClassName == "Sound" then
					trackSound(d)
				end
			end)
			root.DescendantRemoving:Connect(function(d)
				if d.ClassName == "Sound" and trackedSounds[d] then
					untrackSound(d)
				end
			end)
		end
	end

	-- Watch Workspace without freezing: scan in tiny 1.5ms slices and watch DescendantAdded with O(1) ClassName check.
	Workspace.DescendantAdded:Connect(function(d)
		if d.ClassName == "Sound" then
			trackSound(d)
		end
	end)
	Workspace.DescendantRemoving:Connect(function(d)
		if d.ClassName == "Sound" and trackedSounds[d] then
			untrackSound(d)
		end
	end)

	task.delay(0.5, function()
		AudioMonitor.ensureWorkspaceScan()
	end)
end

return AudioMonitor
