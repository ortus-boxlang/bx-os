--!nonstrict
-- The Noctalia side of the BxOS plugin API: draws a BxOS UI tree and sends events back. The only file that knows Noctalia.
local M = { panels = { ["panels.Details"] = "bxos-plugin/weather:details" } } -- generated from the manifest
local URL = "http://127.0.0.1:" .. (noctalia.getenv("BXOS_PLUGIN_PORT") or "7101") .. "/"
local TONE = { normal = "on_surface", muted = "on_surface_variant", accent = "primary", danger = "error" }
local SIZE = { small = 11, medium = 13, large = 20 }

local function draw(node, send)
	local p, kids = node.p or {}, {}
	for i, k in ipairs(node.c or {}) do kids[i] = draw(k, send) end
	local click = p.action and function()
		if string.sub(p.action, 1, 5) == "open:" then return noctalia.togglePanel(M.panels[string.sub(p.action, 6)]) end
		send({ op = "action", name = p.action, args = p.args })
	end or nil
	local change = p.bind and function(v) send({ op = "change", key = p.bind, value = v }) end or nil
	local t = node.t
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

local function client(plugin, view, render, height)
	local seq = 0
	local function send(req)
		seq += 1
		local mine, t0 = seq, noctalia.nowMs()
		req.plugin, req.view = plugin, view
		noctalia.http({ url = URL, method = "POST", headers = { "Content-Type: application/json" }, body = noctalia.json.encode(req) }, function(res)
			if mine ~= seq then noctalia.log("SPIKE stale " .. req.op) return end
			local t1 = noctalia.nowMs()
			local d = res.ok and noctalia.json.decode(res.body) or nil
			if not d then return render(ui.label({ text = "The plugin host is not running", color = "error" })) end
			if not d.ok then return render(ui.label({ text = "This plugin failed: " .. d.error, color = "error" })) end
			local tree = draw(d.tree, send)
			if height then tree = ui.column({ height = height, align = "stretch" }, { ui.column({ flexGrow = 1, gap = 10, height = height, align = "stretch" }, tree.children) }) end
			render(tree)
			noctalia.log(string.format("SPIKE %s %s wait=%d draw=%d total=%d", view, req.op, t1 - t0, noctalia.nowMs() - t1, noctalia.nowMs() - t0))
		end)
	end
	return send
end

function M.widget(plugin, view)
	client(plugin, view, barWidget.render)({ op = "open" })
end

function M.panel(plugin, view)
	local send = client(plugin, view, panel.render, 494)
	return {
		open = function() send({ op = "open" }) end,
		ipc = function(event, payload)
			if event == "type" then send({ op = "change", key = "q", value = payload or "" }) end
			if event == "click" then send({ op = "action", name = "refresh", args = { by = 1 } }) end
		end,
	}
end

return M
