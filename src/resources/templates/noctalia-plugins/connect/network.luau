--!nonstrict
-- The Network panel. Header, tabs (Wi-Fi, Ethernet only while a cable is in, Hotspot, Speed), caps sections, pill footer.
-- Reads `bxos network status|list|speed`; every change is a `bxos network ...` command through store.act.
-- Moved here from the System panel's old Network tab: Share Wi-Fi (`bxos wifi qr --out=FILE`, the QR code shown on the Wi-Fi tab), the speed
-- test (the Speed tab, `bxos system speedtest network`) and, under the DNS pill on every tab, the DNS provider picker (`bxos dns --json`;
-- picking runs `bxos dns NAME --yes`) with the lookup times of `bxos dns bench --json` (the last run from `bxos system speedtest last --json`).
-- Open it on a tab or the DNS part: `noctalia msg panel-open bxos/connect:network wifi|eth|hotspot|speed|dns|diag`.
local kit = require("./kit.luau")
local store = require("./store.luau")
local top = require("./top.luau")
local bxos = require("./bxos.luau")

local hiddenSsid = ""
local hiddenPass = ""
local passText = ""
local hotspotName = ""
local lastRev = nil

local function rerender() render() end

local function tabs()
	local t = { { "wifi", "Wi-Fi", "wifi" } }
	if store.net().ethernet.plugged then
		table.insert(t, { "eth", "Ethernet", "plug-connected" })
	end
	table.insert(t, { "hotspot", "Hotspot", "access-point" })
	table.insert(t, { "speed", "Speed", "gauge" })
	return t
end

local function refreshAll(rescan)
	store.refreshNet()
	store.refreshNets(rescan)
	store.refreshSpeed()
	if store.net().hotspot.on == true then
		store.refreshHotspot()
	end
end

local function afterChange()
	store.refreshNet()
	store.refreshNets(false)
	-- the hotspot lists are read once it is on (a turn off leaves them stale, and the tab hides them)
	store.refreshHotspot()
end

local function vpnBadge()
	local v = store.net().vpn
	if v == nil or v == "" then
		return nil
	end
	return kit.badge("VPN  " .. v, "primary", "shield-lock")
end

local function ipCard(ip)
	return ui.row({ key = "ip", gap = 8, align = "center", paddingH = 14, paddingV = 10, radius = 16, fill = "on_surface/0.08", onClick = function()
		noctalia.copyToClipboard(ip)
		noctalia.notify("Copied", ip)
	end }, {
		ui.column({ gap = 1, flexGrow = 1 }, {
			ui.label({ text = "IP ADDRESS", fontSize = 9, fontWeight = "bold", color = "on_surface_variant" }),
			ui.label({ text = ip, fontSize = 22, fontWeight = "bold" }),
		}),
		ui.glyph({ name = "copy", size = 16, color = "on_surface_variant" }),
	})
end

local function captiveBanner(net)
	if not (net.captive == true and net.ssid ~= "") then
		return nil
	end
	return ui.row({ gap = 10, align = "center", paddingH = 14, paddingV = 10, radius = 16, fill = "warning/0.16", border = "warning/0.4", borderWidth = 1 }, {
		ui.glyph({ name = "world-www", size = 20, color = "warning" }),
		ui.column({ gap = 1, flexGrow = 1 }, {
			ui.label({ text = "Sign-in needed", fontSize = 13, fontWeight = "bold", color = "warning" }),
			ui.label({ text = "This network wants a login page first", fontSize = 10, color = "on_surface_variant" }),
		}),
		kit.pill("portal", "external-link", "Open login page", function()
			noctalia.runAsync({ "xdg-open", "http://neverssl.com" })
		end, "primary"),
	})
end

-- Hands the password to `network join` through a private file in the runtime folder (written by Noctalia with mode 600, removed once
-- the join finishes), never on a command line.
local function joinWith(ssid, password, hidden)
	local args = { "network", "join", ssid }
	if hidden then table.insert(args, "--hidden") end
	local function run(extra, file)
		local full = {}
		for _, a in ipairs(args) do table.insert(full, a) end
		if extra then table.insert(full, extra) end
		store.act(full, { ok = "Joined " .. ssid, glyph = "wifi", fail = "Could not join " .. ssid, refresh = afterChange, after = function()
			if file then noctalia.runAsync({ "rm", "-f", file }, function(_) end) end
		end })
	end
	if password == "" then
		run(nil, nil)
		return
	end
	bxos.json({ "admin", "status", "--json" }, function(info, _)
		local dir = info ~= nil and info.dir or ""
		if dir == "" then
			store.toast("No private folder for the password", "alert-circle", 8)
			return
		end
		local file = dir .. "/bxos-wifi-" .. tostring(noctalia.nowMs()) .. ".pw"
		if not noctalia.writeFile(file, password .. "\n") then
			store.toast("Could not hand the password over safely", "alert-circle", 8)
			return
		end
		run("--password-file=" .. file, file)
	end)
end

local function netRow(n)
	local open = store.get("net_open") == n.ssid
	local active = n.active == true
	local secure = n.security ~= "" and n.security ~= "open"
	local badges = { kit.badge(n.band, active and "primary" or nil) }
	if n.saved then
		table.insert(badges, kit.badge("Saved"))
	end
	local pending = store.get("pending") == n.ssid
	local trailing = ui.row({ gap = 6, align = "center" }, {
		ui.glyph({ name = secure and "lock" or "lock-open", size = 13, color = "on_surface_variant" }),
		ui.label({ text = pending and "Connecting" or (active and "Connected" or (tostring(n.signal) .. "%")), fontSize = 11, color = (active or pending) and "primary" or "on_surface_variant" }),
	})
	local row = kit.listRow({ key = "n-" .. n.ssid, glyph = store.wifiGlyph(n.signal), title = n.ssid, active = active, badges = badges, trailing = trailing, onClick = function()
		store.set("net_open", open and "" or n.ssid)
		passText = ""
		rerender()
	end })
	if not open then
		return row
	end
	local actions = {}
	if active then
		table.insert(actions, kit.pill("c", "plug-x", "Disconnect", function()
			store.act({ "network", "disconnect", n.ssid }, { ok = "Wi-Fi disconnected", glyph = "wifi-off", refresh = afterChange })
		end, "primary"))
	elseif n.saved or not secure then
		table.insert(actions, kit.pill("c", "plug", "Connect", function()
			store.set("pending", n.ssid)
			store.act({ "network", "join", n.ssid }, { ok = n.ssid .. " connected", glyph = "wifi", fail = "Could not join " .. n.ssid, refresh = afterChange, after = function() store.set("pending", "") end })
		end, "primary"))
	end
	if n.saved then
		table.insert(actions, kit.pill("f", "trash", "Forget", function()
			store.act({ "network", "forget", n.ssid }, { ok = "Forgot " .. n.ssid, glyph = "trash", refresh = afterChange })
		end, "danger"))
	end
	local opts = {}
	if not n.saved and secure then
		table.insert(opts, ui.row({ gap = 8, align = "center" }, {
			ui.input({ key = "pw-" .. n.ssid, placeholder = "Password", controlSize = "sm", flexGrow = 1, onChange = function(t) passText = t end, onSubmit = function() joinWith(n.ssid, passText, false) end }),
			kit.pill("j", "plug", "Join", function() joinWith(n.ssid, passText, false) end, "primary"),
		}))
	end
	if #actions > 0 then
		table.insert(opts, ui.row({ gap = 8 }, actions))
	end
	if n.saved then
		table.insert(opts, ui.row({ align = "center", gap = 8 }, {
			ui.glyph({ name = "refresh", size = 14, color = "on_surface_variant" }),
			ui.label({ text = "Connect automatically", fontSize = 12, flexGrow = 1 }),
			kit.toggle({ checked = n.auto == true, onChange = function(v)
				store.act({ "network", "auto", n.ssid, v and "on" or "off" }, { refresh = store.refreshNets })
			end }),
		}))
		table.insert(opts, ui.row({ align = "center", gap = 8 }, {
			ui.glyph({ name = "coin", size = 14, color = "on_surface_variant" }),
			ui.column({ flexGrow = 1 }, {
				ui.label({ text = "Metered connection", fontSize = 12 }),
				ui.label({ text = "Limited data: updates and syncs wait", fontSize = 10, color = "on_surface_variant" }),
			}),
			kit.toggle({ checked = active and store.net().metered == true, onChange = function(v)
				store.act({ "network", "metered", n.ssid, v and "on" or "off" }, { refresh = store.refreshNet })
			end }),
		}))
	end
	table.insert(opts, kit.kv("Security", secure and n.security or "Open"))
	table.insert(opts, kit.kv("Band", n.band))
	return ui.column({ gap = 0 }, { row, ui.column({ gap = 10, paddingH = 14, paddingV = 10, radius = 14, fill = "on_surface/0.03" }, opts) })
end

local function hiddenForm()
	if store.get("net_hidden") ~= true then
		return nil
	end
	return ui.column({ gap = 8, paddingH = 14, paddingV = 12, radius = 16, fill = "on_surface/0.06" }, {
		ui.label({ text = "JOIN A HIDDEN NETWORK", fontSize = 10, fontWeight = "bold", color = "on_surface_variant" }),
		ui.input({ key = "hs", placeholder = "Network name (SSID)", controlSize = "sm", onChange = function(t) hiddenSsid = t end }),
		ui.input({ key = "hp", placeholder = "Password", controlSize = "sm", onChange = function(t) hiddenPass = t end }),
		ui.row({ gap = 8 }, {
			kit.pill("hj", "plug", "Join", function()
				if hiddenSsid ~= "" then
					joinWith(hiddenSsid, hiddenPass, true)
					store.set("net_hidden", false)
				end
			end, "primary"),
			kit.pill("hc", nil, "Cancel", function()
				store.set("net_hidden", false)
			end),
		}),
	})
end

-- Share Wi-Fi (moved from the System panel): `bxos wifi qr --out=FILE` writes the QR code of the network you are on, shown here.
local function shareWifi(ssid)
	local path = store.str(store.get("net_qr"), "")
	local busy = store.get("net_qr_busy") == true
	local out = {
		ui.row({ gap = 8, justify = "center" }, {
			kit.pill("qr", busy and "loader" or "qrcode", path ~= "" and "Hide QR code" or "Share Wi-Fi", function()
				if busy then return end
				if path ~= "" then
					store.set("net_qr", "")
					return
				end
				local file = noctalia.expandPath("~/.cache/bxos/wifi-qr.png")
				store.set("net_qr_busy", true)
				bxos.run({ "wifi", "qr", "--out=" .. file }, function(ok, msg)
					store.quiet("net_qr_busy", false)
					if ok then
						store.quiet("net_qr_at", noctalia.nowMs())
						store.set("net_qr", file)
					else
						store.set("net_qr", "")
						store.toast("Could not make the QR code" .. (msg ~= "" and (": " .. msg) or ""), "alert-circle", 8)
					end
				end, 30000)
			end, path ~= "" and "primary" or nil),
		}),
	}
	if path ~= "" then
		table.insert(out, ui.column({ key = "qr", align = "center", gap = 6 }, {
			ui.image({ key = "qr-" .. tostring(store.get("net_qr_at") or 0), path = path, fit = "contain", radius = 10, width = 220, height = 220 }),
			ui.label({ text = "Point a phone camera at the code to join " .. ssid, fontSize = 11, color = "on_surface_variant", maxLines = 2 }),
		}))
	end
	return out
end

local function wifiTab()
	local net = store.net()
	local on = net.radio == "enabled"
	local connected = on and net.ssid ~= ""
	local body = {}
	if connected then
		local badges = { kit.badge(net.band, "primary", "antenna-bars-5") }
		local v = vpnBadge()
		if v then table.insert(badges, v) end
		table.insert(body, kit.header({ glyph = store.wifiGlyph(net.signal), title = net.ssid, caption = "Wi-Fi  " .. net.security .. "  connected", stat = tostring(net.signal) .. "%", statLabel = "signal", badges = badges }))
		local c = captiveBanner(net)
		if c then table.insert(body, c) end
		table.insert(body, ipCard(net.ip))
		for _, n in ipairs(shareWifi(net.ssid)) do table.insert(body, n) end
	else
		table.insert(body, kit.header({ glyph = "wifi-off", title = on and "Not connected" or "Wi-Fi is off", caption = on and "Pick a network below" or "Turn Wi-Fi on to see networks", tone = "muted" }))
	end
	local wifiToggle = kit.toggle({ checked = on, onChange = function(v)
		store.act({ "network", "radio", v and "on" or "off" }, { ok = v and "Wi-Fi on" or "Wi-Fi off", glyph = v and "wifi" or "wifi-off", refresh = function() refreshAll(false) end })
	end })
	if not on then
		table.insert(body, ui.row({ align = "center", gap = 8 }, { ui.label({ text = "Wi-Fi", fontSize = 13, fontWeight = "bold", flexGrow = 1 }), wifiToggle }))
		return body
	end
	table.insert(body, kit.section("Networks", ui.row({ gap = 6, align = "center" }, {
		kit.pill("hid", "eye-off", "Hidden", function()
			store.set("net_hidden", store.get("net_hidden") ~= true)
		end),
		kit.pill("scan", "refresh", "", function()
			store.refreshNets(true)
		end),
		wifiToggle,
	})))
	local h = hiddenForm()
	if h then table.insert(body, h) end
	local rows = {}
	for _, n in ipairs(store.nets()) do
		table.insert(rows, netRow(n))
	end
	if #rows == 0 then
		local why = store.error("d_nets")
		table.insert(rows, ui.label({ text = why ~= "" and why or "No networks in range.", fontSize = 12, color = "on_surface_variant" }))
	end
	table.insert(body, ui.column({ gap = 6 }, rows))
	return body
end

local function ethTab()
	local net = store.net()
	local e = net.ethernet
	local body = {}
	if e.plugged then
		local badges = {}
		local v = vpnBadge()
		if v then table.insert(badges, v) end
		table.insert(body, kit.header({ glyph = "plug-connected", title = "Wired connection", caption = "Ethernet  " .. (e.device ~= "" and e.device or "cable in"), stat = e.speed ~= "" and e.speed or nil, statLabel = "link", badges = badges }))
		if net.ip ~= "" then
			table.insert(body, ipCard(net.ip))
			table.insert(body, ui.column({ gap = 5 }, { kit.kv("Gateway", net.gateway), kit.kv("DNS", table.concat(net.dns or {}, ", ")), kit.kv("Interface", e.device) }))
		end
		table.insert(body, ui.row({ gap = 8, justify = "center" }, {
			kit.pill("ed", "plug-x", "Disconnect", function()
				store.act({ "network", "disconnect", "ethernet" }, { ok = "Ethernet disconnected", glyph = "plug-x", refresh = afterChange })
			end, "danger"),
			kit.pill("eh", "access-point", "Share to Wi-Fi", function()
				store.set("net_tab", "hotspot")
			end),
		}))
	else
		table.insert(body, kit.header({ glyph = "plug-x", title = "No cable", caption = "Plug in an Ethernet cable", tone = "muted" }))
	end
	return body
end

local function hotspotTab()
	local net = store.net()
	local hs = net.hotspot
	local on = hs.on == true
	local body = {}
	table.insert(body, kit.header({ glyph = "access-point", title = on and hs.ssid or "Hotspot", caption = on and "Sharing this connection" or "Off", tone = on and "primary" or "muted" }))
	table.insert(body, ui.row({ align = "center", gap = 8 }, {
		ui.label({ text = "Share this connection", fontSize = 13, fontWeight = "bold", flexGrow = 1 }),
		kit.toggle({ checked = on, onChange = function(v)
			if v then
				local args = { "network", "hotspot", "on" }
				if hotspotName ~= "" then table.insert(args, "--ssid=" .. hotspotName) end
				store.act(args, { ok = "Hotspot on", glyph = "access-point", fail = "Hotspot did not start", refresh = afterChange })
			else
				store.act({ "network", "hotspot", "off" }, { ok = "Hotspot off", glyph = "access-point", refresh = afterChange })
			end
		end }),
	}))
	if not net.ethernet.plugged then
		table.insert(body, ui.row({ gap = 8, align = "center", paddingH = 12, paddingV = 8, radius = 14, fill = "warning/0.12" }, {
			ui.glyph({ name = "info-circle", size = 14, color = "warning" }),
			ui.label({ text = "Wi-Fi cannot share itself. Plug in Ethernet to share it.", fontSize = 11, color = "on_surface_variant", flexGrow = 1 }),
		}))
	end
	if on then
		local clients, qr = store.hotspotExtras()
		table.insert(body, kit.section("Connected devices"))
		if #(clients.clients or {}) == 0 then
			table.insert(body, ui.label({ text = "No devices yet", fontSize = 11, color = "on_surface_variant" }))
		end
		for i, c in ipairs(clients.clients or {}) do
			table.insert(body, kit.listRow({ key = "hsc" .. i, glyph = "device-mobile", title = c.ip, sub = c.mac }))
		end
		table.insert(body, kit.section("Share with a phone"))
		if (qr.text or "") ~= "" then
			-- the code is drawn in block characters
			table.insert(body, ui.label({ text = qr.text, fontSize = 9, color = "on_surface" }))
		else
			table.insert(body, ui.label({ text = "Install qrencode to show a code that joins this hotspot.", fontSize = 11, color = "on_surface_variant", maxLines = 2 }))
		end
	end
	if not on then
		table.insert(body, kit.section("Name"))
		table.insert(body, ui.input({ key = "hn", placeholder = "Hotspot name (optional)", controlSize = "sm", onChange = function(t) hotspotName = t end }))
	end
	return body
end

local function speedTab()
	local running = store.get("speed_running") == true
	local s = store.speed()
	local body = {}
	table.insert(body, kit.header({ glyph = "gauge", title = running and "Testing" or "Speed", caption = running and "This takes about half a minute" or (s.at ~= "" and ("Last test  " .. s.at) or "No test yet"), stat = running and "..." or (s.down ~= "" and tostring(s.down) or nil), statLabel = "Mbps down" }))
	if running then
		table.insert(body, ui.progress({ progress = 0, fill = "primary", track = "on_surface/0.12", height = 8, radius = 4 }))
	else
		table.insert(body, ui.row({ justify = "center" }, { kit.pill("go", "player-play", "Run speed test", function()
			store.set("speed_running", true)
			bxos.run({ "system", "speedtest", "network" }, function(ok, msg)
				store.set("speed_running", false)
				store.refreshSpeed(function()
					local r = store.speed()
					store.toast(ok and ("Speed test: " .. tostring(r.down) .. " down, " .. tostring(r.up) .. " up, " .. tostring(r.ping) .. " ms") or ("Speed test failed: " .. msg), "gauge", 8)
				end)
			end, 120000)
		end, "primary") }))
	end
	local function tile(glyph, v, unit)
		return ui.column({ gap = 2, flexGrow = 1, align = "center", paddingV = 10, radius = 14, fill = "on_surface/0.06" }, {
			ui.glyph({ name = glyph, size = 14, color = "on_surface_variant" }),
			ui.label({ text = v ~= "" and tostring(v) or "-", fontSize = 20, fontWeight = "bold" }),
			ui.label({ text = unit, fontSize = 9, color = "on_surface_variant" }),
		})
	end
	table.insert(body, ui.row({ gap = 8 }, { tile("arrow-down", s.down, "MBPS DOWN"), tile("arrow-up", s.up, "MBPS UP"), tile("clock", s.ping, "MS PING") }))
	local net = store.net()
	if net.ssid ~= "" then
		table.insert(body, kit.section("Signal", ui.label({ text = tostring(net.signal) .. "%  " .. net.band, fontSize = 11, fontWeight = "bold", color = "primary" })))
		table.insert(body, ui.progress({ progress = (tonumber(net.signal) or 0) / 100, fill = "primary", track = "on_surface/0.12", height = 8, radius = 4 }))
	end
	return body
end

-- The DNS providers `bxos dns NAME` knows, in the order they are shown.
local DNS_ORDER = { { "cloudflare", "Cloudflare" }, { "quad9", "Quad9" }, { "google", "Google" }, { "dhcp", "Your router" } }

local function refreshDns()
	store.fetch("d_dns", { "dns", "--json" })
	store.fetch("d_speedlast", { "system", "speedtest", "last", "--json" })
end

-- The DNS part (moved from the System panel): the servers in use, the providers as a pick-one list with the last lookup times, and Test.
local function dnsPart()
	local net = store.net()
	local cur = table.concat(net.dns or {}, ", ")
	local d = store.data("d_dns", { available = true, provider = "" })
	local last = store.data("d_speedlast", {})
	local bench = type(last.dns) == "table" and last.dns or {}
	local benching = store.get("dns_bench") == true
	local times = {}
	local worst = 1
	for _, p in ipairs(type(bench.providers) == "table" and bench.providers or {}) do
		local ms = tonumber(p.ms) or -1
		times[store.str(p.id)] = { ms = ms, fastest = p.fastest == true }
		if ms > worst then worst = ms end
	end
	local body = {
		kit.section("DNS", kit.pill("dns-test", benching and "loader" or "player-play", benching and "Testing" or "Test", function()
			if benching then return end
			store.set("dns_bench", true)
			bxos.json({ "dns", "bench", "--json" }, function(_data, err)
				store.set("dns_bench", false)
				if err ~= nil then
					store.toast("DNS test failed: " .. err, "alert-circle", 8)
				end
				refreshDns()
			end, 300000)
		end)),
		ui.label({ text = "In use: " .. (cur ~= "" and cur or "automatic") .. (store.str(bench.at) ~= "" and ("  Tested " .. string.sub(store.str(bench.at), 12, 16)) or ""), fontSize = 11, color = "on_surface_variant", maxLines = 2 }),
	}
	if d.available == false then
		table.insert(body, ui.label({ text = "NetworkManager is not available, so DNS cannot be changed here.", fontSize = 11, color = "error", maxLines = 2 }))
		return body
	end
	for _, p in ipairs(DNS_ORDER) do
		local id, name = p[1], p[2]
		local t = times[id]
		local using = store.str(d.provider) == id
		local kids = {
			ui.glyph({ name = using and "circle-dot" or "circle", size = 16, color = using and "primary" or "on_surface_variant" }),
			ui.label({ text = name, fontSize = 12, fontWeight = using and "bold" or "normal", width = 96, maxLines = 1 }),
		}
		if t ~= nil and t.ms >= 0 then
			table.insert(kids, ui.progress({ progress = math.min(1, t.ms / worst), flexGrow = 1, height = 6, radius = 3, fill = t.fastest and "primary" or "secondary", track = "on_surface/0.12" }))
			table.insert(kids, ui.label({ text = string.format("%d ms", math.floor(t.ms + 0.5)) .. (t.fastest and "  Fastest" or ""), fontSize = 11, color = t.fastest and "primary" or "on_surface_variant", maxLines = 1 }))
		else
			table.insert(kids, ui.spacer({ flexGrow = 1 }))
			if t ~= nil then
				table.insert(kids, ui.label({ text = "no answer", fontSize = 11, color = "on_surface_variant" }))
			end
		end
		table.insert(body, ui.row({ key = "dns-" .. id, gap = 8, align = "center", paddingH = 10, paddingV = 7, radius = 10, fill = using and "primary/0.10" or "on_surface/0.05", onClick = function()
			if using or store.busy() then return end
			store.act({ "dns", id }, { ok = "DNS: " .. name, glyph = "server", refresh = function()
				store.refreshNet()
				refreshDns()
			end })
		end }, kids))
	end
	return body
end

local function extra()
	local e = store.get("net_extra")
	if e == "dns" then
		return dnsPart()
	elseif e == "diag" then
		local net = store.net()
		local function check(ok, label, v)
			return ui.row({ gap = 8, align = "center" }, {
				ui.glyph({ name = ok and "circle-check" or "alert-circle", size = 15, color = ok and "primary" or "error" }),
				ui.label({ text = label, fontSize = 12, flexGrow = 1 }),
				ui.label({ text = v, fontSize = 12, color = "on_surface_variant" }),
			})
		end
		local linked = net.ssid ~= "" or net.ethernet.plugged
		return { kit.section("Diagnostics"), ui.column({ gap = 5 }, {
			check(linked, "Link", net.ssid ~= "" and (net.ssid .. "  " .. net.band) or (net.ethernet.plugged and net.ethernet.speed or "none")),
			check(net.ip ~= "", "Address", net.ip ~= "" and net.ip or "none"),
			check(net.gateway ~= "", "Gateway", net.gateway ~= "" and net.gateway or "none"),
			check(#(net.dns or {}) > 0, "DNS", #(net.dns or {}) > 0 and net.dns[1] or "none"),
			check(net.captive ~= true, "Internet", net.captive and "login needed" or "ok"),
		}) }
	end
	return {}
end

function render()
	local net = store.net()
	local tab = store.str(store.get("net_tab"), "wifi")
	if tab == "eth" and not net.ethernet.plugged then tab = "wifi" end
	local body = tab == "eth" and ethTab() or (tab == "hotspot" and hotspotTab() or (tab == "speed" and speedTab() or wifiTab()))
	for _, n in ipairs(extra()) do table.insert(body, n) end
	local ex = store.get("net_extra")
	local footer = ui.row({ gap = 8, justify = "center" }, {
		kit.pill("dns", "server", "DNS", function()
			if ex ~= "dns" then refreshDns() end
			store.set("net_extra", ex == "dns" and "" or "dns")
		end, ex == "dns" and "primary" or nil),
		kit.pill("diag", "stethoscope", "Diagnostics", function() store.set("net_extra", ex == "diag" and "" or "diag") end, ex == "diag" and "primary" or nil),
	})
	local tabBar = kit.tabRow({ tabs = tabs(), current = tab, onSelect = function(id)
		store.set("net_tab", id)
		store.set("net_extra", "")
	end })
	panel.render(ui.column({ gap = 14, paddingH = 20, paddingV = 16, flexGrow = 1, fill = "surface", radius = 20 }, { top.row("network", tabBar), ui.scroll({ flexGrow = 1, gap = 16 }, body), ui.separator({}), footer }))
end

function update()
	local r = store.get("rev")
	if r ~= lastRev then
		lastRev = r
		render()
	end
end

function onOpen(context)
	kit.frostOn("connect:network")
	-- a context opens a tab (wifi, eth, hotspot, speed) or the DNS or Diagnostics part (dns, diag), e.g. from the Security center
	local want = type(context) == "string" and noctalia.string.trim(context) or ""
	if want == "dns" or want == "diag" then
		store.quiet("net_extra", want)
	elseif want == "wifi" or want == "eth" or want == "hotspot" or want == "speed" then
		store.quiet("net_tab", want)
		store.quiet("net_extra", "")
	end
	if store.get("net_extra") == "dns" then
		refreshDns()
	end
	panel.setWantsSecondTicks(true)
	render()
	refreshAll(false)
end

function onClose()
	kit.frostOff("connect:network")
	panel.setWantsSecondTicks(false)
end
