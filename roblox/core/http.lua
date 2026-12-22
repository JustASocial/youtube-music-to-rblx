local HttpService = game:GetService("HttpService")

local Http = {}

local function getRequestFn()
	if type(request) == "function" then
		return request
	end
	if type(http_request) == "function" then
		return http_request
	end
	if type(syn) == "table" and type(syn.request) == "function" then
		return syn.request
	end
	if type(http) == "table" and type(http.request) == "function" then
		return http.request
	end
	if type(fluxus) == "table" and type(fluxus.request) == "function" then
		return fluxus.request
	end
	return nil
end

function Http.urlEncode(str)
	return HttpService:UrlEncode(tostring(str or ""))
end

function Http.jsonDecode(str)
	if type(str) ~= "string" or str == "" then
		return nil, "Empty response body"
	end
	local trimmed = str:match("^%s*(.-)%s*$") or ""
	if trimmed:sub(1, 1) == "<" then
		return nil, "Unexpected HTML response instead of JSON"
	end
	local ok, data = pcall(function()
		return HttpService:JSONDecode(trimmed)
	end)
	if not ok then
		return nil, "JSON decode failed: " .. tostring(data)
	end
	return data, nil
end

function Http.jsonEncode(tbl)
	return HttpService:JSONEncode(tbl)
end

function Http.requestAsync(options)
	local reqFn = getRequestFn()
	if not reqFn then
		return nil, "No HTTP request function available in this executor"
	end

	local hdrs = {}
	if type(options.Headers) == "table" then
		for k, v in pairs(options.Headers) do
			hdrs[k] = v
		end
	end
	local Config = require("core/config")
	if type(options.Url) == "string" and Config.WORKER_URL ~= "" and options.Url:sub(1, #Config.WORKER_URL) == Config.WORKER_URL then
		hdrs["X-Client-Key"] = Config.CLIENT_KEY
	end

	local ok, res = pcall(reqFn, {
		Url = options.Url,
		Method = options.Method or "GET",
		Headers = hdrs,
		Body = options.Body,
	})

	if not ok or type(res) ~= "table" then
		return nil, "Request failed: " .. tostring(res)
	end

	local status = tonumber(res.StatusCode or res.status_code or 0) or 0
	if status < 200 or status >= 300 then
		return nil, string.format("HTTP %d", status), res
	end

	local body = res.Body or res.body
	if type(body) ~= "string" or #body == 0 then
		return nil, "Empty response body", res
	end

	return res, nil
end

function Http.getJson(url)
	local res, err = Http.requestAsync({
		Url = url,
		Method = "GET",
		Headers = {
			["Accept"] = "application/json",
		},
	})
	if not res then
		return nil, err
	end
	return Http.jsonDecode(res.Body or res.body)
end

function Http.postJson(url, payload)
	local ok, encoded = pcall(Http.jsonEncode, payload)
	if not ok or not encoded then
		return nil, "JSON encode failed"
	end
	local res, err = Http.requestAsync({
		Url = url,
		Method = "POST",
		Headers = {
			["Accept"] = "application/json",
			["Content-Type"] = "application/json",
		},
		Body = encoded,
	})
	if not res then
		return nil, err
	end
	return Http.jsonDecode(res.Body or res.body)
end

function Http.getBytes(url)
	local res, err = Http.requestAsync({
		Url = url,
		Method = "GET",
	})
	if not res then
		return nil, err
	end
	local body = res.Body or res.body
	local head = body:sub(1, 32):lower()
	if head:find("<html", 1, true) or head:find("<!doctype", 1, true) then
		return nil, "Received HTML instead of binary asset"
	end
	return body, nil, res.Headers or res.headers or {}
end

return Http
