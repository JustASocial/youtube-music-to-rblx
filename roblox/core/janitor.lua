local Janitor = {}
Janitor.__index = Janitor

function Janitor.new()
	return setmetatable({ items = {}, closed = false }, Janitor)
end

function Janitor:add(item)
	if not item then return item end
	if self.closed then
		Janitor.cleanItem(item)
	else
		table.insert(self.items, item)
	end
	return item
end

function Janitor.cleanItem(item)
	if typeof(item) == "RBXScriptConnection" then
		pcall(function() item:Disconnect() end)
	elseif typeof(item) == "Instance" then
		pcall(function() item:Destroy() end)
	elseif type(item) == "function" then
		pcall(item)
	elseif type(item) == "table" then
		if type(item.Cancel) == "function" then pcall(function() item:Cancel() end)
		elseif type(item.Disconnect) == "function" then pcall(function() item:Disconnect() end)
		elseif type(item.Destroy) == "function" then pcall(function() item:Destroy() end) end
	end
end

function Janitor:cleanup()
	if self.closed then return end
	self.closed = true
	for i = #self.items, 1, -1 do Janitor.cleanItem(self.items[i]) end
	table.clear(self.items)
end

return Janitor
