local RunService = game:GetService("RunService")

local Scheduler = { jobs = {}, connection = nil }

local function stopIfIdle()
	if next(Scheduler.jobs) == nil and Scheduler.connection then
		Scheduler.connection:Disconnect()
		Scheduler.connection = nil
	end
end

local function start()
	if Scheduler.connection then return end
	Scheduler.connection = RunService.Heartbeat:Connect(function(dt)
		local remove = {}
		for key, job in pairs(Scheduler.jobs) do
			job.elapsed += dt
			if job.elapsed >= job.interval then
				local step = job.elapsed
				job.elapsed = 0
				local ok, keep = pcall(job.callback, step)
				if not ok or keep == false then table.insert(remove, key) end
			end
		end
		for _, key in ipairs(remove) do Scheduler.jobs[key] = nil end
		stopIfIdle()
	end)
end

function Scheduler.add(key, callback, interval)
	Scheduler.jobs[key] = { callback = callback, interval = math.max(1 / 144, interval or 1 / 20), elapsed = 0 }
	start()
	return function() Scheduler.remove(key) end
end

function Scheduler.remove(key)
	Scheduler.jobs[key] = nil
	stopIfIdle()
end

function Scheduler.clear()
	Scheduler.jobs = {}
	stopIfIdle()
end

return Scheduler
