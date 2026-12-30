--!nonstrict
-- The Noctalia side of the BxOS plugin API: draws a BxOS UI tree and sends events back. The only file that knows Noctalia.
local M = { panels = { ["panels.Details"] = "bxos-plugin/weather:details" } } -- generated from the manifest
local HOME = noctalia.getenv("BXOS_RUN") or "/spike/run"
local SEND = noctalia.getenv("BXOS_SEND") or "http"
local URL = "http://127.0.0.1:7101/"
local TONE = { normal = "on_surface", muted = "on_surface_variant", accent = "primary", danger = "error" }
local SIZE = { small = 11, medium = 13, large = 20 }

local function draw(node, send)
	local p, kids = node.properties or {}, {}
	for i, k in ipairs(node.children or {}) do kids[i] = draw(k, send) end
	local click = p.action and function()
		if string.sub(p.action, 1, 5) == "open:" then return noctalia.togglePanel(M.panels[string.sub(p.action, 6)]) end
		send("action", { name = p.action, arguments = p.arguments })
	end or nil
	local change = p.bind and function(v) send("change", { name = p.bind, value = v }) end or nil
	local t = node.element
	if t == "column" then return ui.column({ gap = 10, onClick = click }, kids) end
	if t == "row" then return ui.row({ gap = 8, align = "center", onClick = click }, kids) end
	if t == "card" then return ui.column({ gap = 2, padding = 10, radius = 10, fill = "surface_container", flexGrow = 1, onClick = click }, kids) end
	if t == "scroll" then return ui.scroll({ flexGrow = 1, gap = 6 }, kids) end
	if t == "text" then return ui.label({ text = p.text, color = TONE[p.tone], fontSize = SIZE[p.size] }) end
	if t == "icon" then return ui.glyph({ name = p.name, color = TONE[p.tone], size = 16 }) end
	if t == "button" then return ui.button({ text = p.text, variant = p.tone == "primary" and "primary" or "default", onClick = click }) end
	if t == "input" then return ui.input({ key = p.bind, value = p.value, placeholder = p.hint, focus = true, onChange = change }) end
	if t == "toggle" then return ui.row({ gap = 8, align = "center" }, { ui.label({ text = p.label, flexGrow = 1 }), ui.toggle({ checked = p.value, onChange = function(v) change(v == "true") end }) }) end
	if t == "slider" then return ui.slider({ min = p.min, max = p.max, value = p.value, onChange = function(v) change(tonumber(v)) end }) end
	if t == "progress" then return ui.progress({ progress = p.value }) end
	if t == "separator" then return ui.separator({}) end
	return ui.label({ text = "This shell cannot draw " .. tostring(t), color = "error" })
end

-- One live stream for this surface (everything comes in here) and small sends going out.
local function client(plugin, view, render, height)
	local channel = "interface:" .. plugin .. ":" .. view
	local count, waiting, sentAt, kind = 0, nil, 0, ""

	local function send(type, data)
		count += 1
		waiting, sentAt, kind = view .. "-" .. noctalia.nowMs() .. "-" .. count, noctalia.nowMs(), type
		local line = noctalia.json.encode({ identifier = waiting, channel = channel, type = type, data = data })
		if SEND == "socket" then
			noctalia.runAsync("printf '%s\n' '" .. string.gsub(line, "'", "'\\''") .. "' | nc -NU " .. HOME .. "/events.sock", function() end)
		else
			noctalia.http({ url = URL, method = "POST", headers = { "X-Bxos-Token: " .. (noctalia.readFile(HOME .. "/token") or "") }, body = line }, function() end)
		end
	end

	local function receive(line)
		local message = noctalia.json.decode(line)
		if not message or message.channel ~= channel then return end
		if message.type == "reply" then return end
		if message.replyTo and message.replyTo ~= waiting then return noctalia.log("SPIKE stale") end
		if not message.replyTo and waiting and noctalia.nowMs() - sentAt < 1000 then return noctalia.log("SPIKE held") end -- our own answer is on its way and is newer
		local arrived = noctalia.nowMs()
		if message.type == "error" then return render(ui.label({ text = "This plugin failed: " .. message.data.message, color = "error" })) end
		local tree = draw(message.data.content, send)
		if height then tree = ui.column({ height = height, align = "stretch" }, { ui.column({ flexGrow = 1, gap = 10, height = height, align = "stretch" }, tree.children) }) end
		render(tree)
		local now = noctalia.nowMs()
		if message.replyTo then
			waiting = nil
			noctalia.log(string.format("SPIKE %s %s total=%d draw=%d bytes=%d", view, kind, now - sentAt, now - arrived, #line))
		else
			noctalia.log(string.format("SPIKE %s live total=%d draw=%d bytes=%d", view, now - message.time, now - arrived, #line))
		end
	end

	local hello = noctalia.json.encode({ identifier = "hello", channel = "control", type = "subscribe", data = { channels = { channel } } })
	-- comes back by itself when the service restarts
	noctalia.runStream("P=$PPID; while kill -0 $P 2>/dev/null; do printf '%s\n' '" .. hello .. "' '" .. noctalia.json.encode({ identifier = "first", channel = channel, type = "read" }) .. "' | nc -U " .. HOME .. "/events.sock & while kill -0 $! 2>/dev/null; do kill -0 $P 2>/dev/null || kill $!; sleep 1; done; done", function(line)
		if string.find(line, '"replyTo":"first"', 1, true) then
			waiting = nil -- a new connection: an answer we were waiting for is not coming
			line = string.gsub(line, '"replyTo":"first",', "", 1)
		end
		receive(line)
	end)
	return send
end

function M.widget(plugin, view)
	client(plugin, view, barWidget.render)("open", nil)
end

function M.panel(plugin, view)
	local send = client(plugin, view, panel.render, 494)
	return {
		open = function() send("open", nil) end,
		ipc = function(event, payload)
			if event == "live" then send("action", { name = "startLive" }) end
			if event == "many" then send("action", { name = "many", arguments = { rows = tonumber(payload) } }) end
		end,
	}
end

return M
