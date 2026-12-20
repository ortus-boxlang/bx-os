--!nonstrict
-- Right click on the Security shield (COMMAND-CONTRACT 13.87): a short menu, same row style as the Wi-Fi and Boxy menus.
--   Header: the score and the active profile.
--   Home / Office / Travel, Lockdown now: a change, so the menu hands it to the panel (noctalia.state "pending"), which opens on the
--     Profiles page and shows the plan; Confirm runs it with --yes, through `bxos admin run` when sudo wants a password.
--   Connect / Disconnect the profile's VPN (only when the profile names one): `bxos vpn connect|disconnect NAME` at once.
--   Review waiting apps (App guard page), Make all ports private (Exposure page), Scan Downloads now (the Malware page runs the scan),
--   Ask Boxy about security (only when Boxy is set up: `ai agents --json` names a default agent), Open Security center.
-- Reads `security profile list --json`, `security overview --json`, `vpn list --json` and `ai agents --json` once when it opens; nothing polls.

local bxos = require("./bxos.luau")
local kit = require("./kit.luau")
local vpn = require("./vpn.luau")

local str = kit.str

local NAMES = { home = "Home", office = "Office", travel = "Travel", lockdown = "Lockdown" }

local profiles = nil -- the `security profile list` answer, nil until it is in
local score = nil
local connected = {} -- the VPN entries that are connected now
local boxy = false

local function row(key, glyph, text, onClick, tone)
	return ui.row({ key = key, gap = 10, align = "center", paddingH = 12, paddingV = 9, radius = 12, onClick = function()
		panel.close()
		onClick()
	end }, {
		ui.glyph({ name = glyph, size = 16, color = tone or "on_surface" }),
		ui.label({ text = text, fontSize = 13, color = tone or "on_surface", flexGrow = 1 }),
	})
end

-- Opens the Security center on PAGE; pending (or nil) is a plan or an action the panel runs when it opens.
local function openOn(page, pending)
	if pending ~= nil then
		pending.at = noctalia.nowMs()
		pending.page = page
	end
	noctalia.state.set("pending", pending or false)
	noctalia.runAsync({ "noctalia", "msg", "panel-open", "bxos/security:panel", page })
end

local function active()
	for _, p in ipairs(type(profiles) == "table" and type(profiles.profiles) == "table" and profiles.profiles or {}) do
		if type(p) == "table" and p.active == true then
			return p
		end
	end
	return nil
end

local function vpnOn(name)
	for _, item in ipairs(connected) do
		if str(item.id) == name or str(item.name) == name then
			return true
		end
	end
	return false
end

local function draw()
	local cur = active()
	local curName = cur ~= nil and str(cur.name) or ""
	local items = {
		ui.row({ key = "head", gap = 10, align = "center", paddingH = 12, paddingV = 8 }, {
			ui.glyph({ name = (score ~= nil and score < 80) and "shield-half" or "shield-check", size = 22, color = "primary" }),
			ui.column({ gap = 0, flexGrow = 1 }, {
				ui.label({ text = score ~= nil and ("Score " .. tostring(score) .. " of 100") or "Security", fontSize = 13, fontWeight = "bold" }),
				ui.label({ text = curName ~= "" and ((NAMES[curName] or curName) .. " profile") or "No profile yet", fontSize = 11, color = "on_surface_variant", maxLines = 1 }),
			}),
		}),
		ui.separator({}),
	}
	for _, p in ipairs({ { "home", "home" }, { "office", "building" }, { "travel", "plane" } }) do
		local id = p[1]
		local on = curName == id
		table.insert(items, row("p-" .. id, on and "circle-check" or p[2], NAMES[id] .. (on and " (in use)" or ""), function()
			if not on then
				openOn("profiles", { kind = "ask", title = "Use the " .. NAMES[id] .. " profile", args = { "security", "profile", "use", id } })
			else
				openOn("profiles", nil)
			end
		end, on and "primary" or nil))
	end
	table.insert(items, row("lockdown", "lock", "Lockdown now", function()
		openOn("profiles", { kind = "ask", title = "Lockdown: block all incoming and every app not allowed", args = { "security", "profile", "use", "lockdown" } })
	end, curName ~= "lockdown" and "error" or "primary"))
	local vpnName = cur ~= nil and str(cur.vpn) or ""
	if vpnName ~= "" then
		local up = vpnOn(vpnName)
		table.insert(items, row("vpn", up and "shield-off" or "shield-lock", (up and "Disconnect " or "Connect ") .. vpnName, function()
			bxos.run({ "vpn", up and "disconnect" or "connect", vpnName }, function(ok, message)
				if ok then
					noctalia.notify("VPN", (up and "Disconnected from " or "Connected to ") .. vpnName)
				else
					noctalia.notifyError("VPN", message ~= "" and message or ("Could not reach " .. vpnName))
				end
			end, 120000)
		end))
	end
	table.insert(items, ui.separator({}))
	table.insert(items, row("guard", "eye-check", "Review waiting apps", function()
		openOn("guard", nil)
	end))
	table.insert(items, row("ports", "plug-connected", "Make all ports private", function()
		openOn("exposure", nil)
	end))
	table.insert(items, row("scan", "bug", "Scan Downloads now", function()
		openOn("malware", { kind = "act", title = "Scanning Downloads", args = { "security", "scan", "downloads" } })
	end))
	if boxy then
		table.insert(items, row("boxy", "sparkles", "Ask Boxy about security", function()
			openOn("boxy", nil)
		end))
	end
	table.insert(items, ui.separator({}))
	table.insert(items, row("open", "shield-check", "Open Security center", function()
		openOn("overview", nil)
	end))
	panel.render(ui.column({ gap = 2, paddingH = 8, paddingV = 8, fill = "surface", radius = 20 }, items))
end

function onOpen(_context)
	score = tonumber(noctalia.state.get("score"))
	draw()
	bxos.json({ "security", "profile", "list", "--json" }, function(data, err)
		if err == nil and data ~= nil then
			profiles = data
			draw()
		end
	end, 20000)
	bxos.json({ "security", "overview", "--json" }, function(data, err)
		if err == nil and data ~= nil and tonumber(data.score) ~= nil then
			score = tonumber(data.score)
			draw()
		end
	end, 30000)
	vpn.load(function(answer)
		connected = answer.connected
		draw()
	end, 20000)
	bxos.json({ "ai", "agents", "--json" }, function(data, _err)
		local on = false
		if data ~= nil then
			if str(data.default) ~= "" then
				on = true
			end
			for _, a in ipairs(type(data.agents) == "table" and data.agents or {}) do
				if type(a) == "table" and a.default == true then
					on = true
				end
			end
		end
		boxy = on
		draw()
	end, 20000)
end
