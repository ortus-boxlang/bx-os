--!nonstrict
-- Security center pages for protection: Profiles, Firewall, App guard, Agent guard, Live traffic, Exposure, Disk encryption, Malware and integrity.
-- Each page reads only its own `bxos security ... --json` and every change goes through S.ask (the plan, then Confirm with --yes).
--   Profiles     `security profile list`: four cards (home, office, travel, lockdown) with Use; what the chosen one sets; Wi-Fi networks mapped to
--                a profile (`profile map SSID NAME`, `profile unmap SSID`) and the default for new networks (`profile default NAME`).
--   Firewall     `security firewall status`: on or off, the default zone (`firewall zone NAME`), the active zones with their ports and services,
--                close a port (`firewall close PORT`) and allow one for 1 hour, 1 day or always (`firewall allow PORT --for=...`).
--   App guard    `security guard status` and `guard rules`: on or off, the mode (ask, learn, block), the rules, Forget for ours.
--   Agent guard  `security agents`: the coding agents with the hosts they may and may not reach; type a host, then Allow or Block per agent.
--   Live traffic `security traffic`: the established connections grouped by app (read every 10 s while the page is open). A list, not a map.
--   Exposure     `security exposure`: what listens, and whether it is local, open to the network or blocked; Share 1h, Private, Stop (replaces
--                the Developer panel's Ports tab: `ports stop pid:N --yes`, the same as there).
--   Disk         `security disk status`; Encrypt shows the plan only (the CLI refuses to run it in this version).
--   Malware      the overview's scan tile for the summary, a Scan button per area (`security scan AREA`, it only reads), the findings of an
--                area on demand (`security scan results`), and the quarantine (`scan quarantine list`, restore and delete with a plan).

local S = require("./sec.luau")

local M = {}
local str = S.str

local function reloadAfter(...)
	local keys = { ... }
	return function()
		for _, k in ipairs(keys) do
			S.stale(k)
		end
		S.stale("overview")
		S.go(S.page)
	end
end

-- ---- Profiles ----

local PROFILE_LOOK = {
	home = { "home", "Home", "Trusted network. Nearby sharing and printers can reach you." },
	office = { "building", "Office", "Company network. Nothing else can reach you." },
	travel = { "plane", "Travel", "Hotels, airports, cafes. Locked down, random Wi-Fi MAC." },
	lockdown = { "lock", "Lockdown", "Something feels wrong. Block all incoming and every app not allowed." },
}

local ssidDraft = ""
local selectedProfile = nil

local function profileCard(p)
	local name = str(p.name)
	local look = PROFILE_LOOK[name] or { "map-pin", name, "Your own profile." }
	local on = p.active == true
	local chosen = selectedProfile == name or (selectedProfile == nil and on)
	return ui.column({ key = "prof-" .. name, flexGrow = 1, gap = 6, paddingH = 12, paddingV = 10, radius = 14, fill = on and "primary/0.14" or "on_surface/0.06", border = chosen and "primary" or "on_surface/0", borderWidth = 1, onClick = function()
		selectedProfile = name
		S.render()
	end }, {
		ui.row({ gap = 6, align = "center" }, {
			ui.glyph({ name = look[1], size = 18, color = on and "primary" or "on_surface_variant" }),
			ui.label({ text = look[2], fontSize = 13, fontWeight = "bold", flexGrow = 1 }),
			on and S.badge("Active", "primary") or ui.spacer({}),
		}),
		ui.label({ text = look[3], fontSize = 10, color = "on_surface_variant", maxLines = 3 }),
		on and ui.spacer({}) or S.button("use-" .. name, "Use", "player-play", function()
			S.ask("Use the " .. look[2] .. " profile", { "security", "profile", "use", name }, reloadAfter("profiles"))
		end),
	})
end

M.profiles = {
	load = function(force)
		S.load("profiles", { "security", "profile", "list" }, force and 0 or 20000)
	end,
	view = function()
		local out = { S.title("Profiles", "One click sets the firewall zone, Wi-Fi MAC, App guard and nearby sharing together. BxOS can switch them per Wi-Fi network.") }
		local wait = S.waiting("profiles", "the profiles")
		if wait then
			table.insert(out, wait)
			return out
		end
		local d = S.get("profiles")
		local cards = {}
		local shown = nil
		for _, p in ipairs(S.list(d.profiles)) do
			table.insert(cards, profileCard(p))
			if selectedProfile == str(p.name) or (selectedProfile == nil and p.active == true) then
				shown = p
			end
		end
		for i = 1, #cards, 2 do
			table.insert(out, ui.row({ gap = 8 }, { cards[i], cards[i + 1] or ui.spacer({ flexGrow = 1 }) }))
		end
		if shown ~= nil then
			table.insert(out, S.section("What " .. str(shown.name) .. " sets"))
			table.insert(out, S.row("ps-zone", "flame", "Firewall zone", nil, { S.badge(str(shown.zone)) }))
			table.insert(out, S.row("ps-mac", "wifi", "Wi-Fi MAC address", nil, { S.badge(str(shown.mac) == "random" and "Random" or "Stable per network") }))
			table.insert(out, S.row("ps-guard", "eye-check", "App guard", nil, { S.badge(str(shown.guard)) }))
			table.insert(out, S.row("ps-share", "share", "Nearby sharing", nil, { S.badge(shown.sharing == true and "On" or "Off") }))
			table.insert(out, S.row("ps-vpn", "shield-lock", "VPN", nil, { S.badge(str(shown.vpn) ~= "" and str(shown.vpn) or "Off") }))
		end
		local names = {}
		for _, p in ipairs(S.list(d.profiles)) do
			table.insert(names, { str(p.name), (PROFILE_LOOK[str(p.name)] or { "", str(p.name) })[2] })
		end
		table.insert(out, S.section("Switch by itself"))
		local wifi = type(d.wifi) == "table" and d.wifi or {}
		local any = false
		for ssid, prof in pairs(wifi) do
			any = true
			table.insert(out, S.row("map-" .. ssid, "wifi", "Wi-Fi \"" .. ssid .. "\"", nil, {
				S.chips("mapc-" .. ssid, names, str(prof), function(id)
					S.ask("Use " .. id .. " on Wi-Fi " .. ssid, { "security", "profile", "map", ssid, id }, reloadAfter("profiles"))
				end),
				S.button("unmap-" .. ssid, nil, "x", function()
					S.ask("Forget the profile of Wi-Fi " .. ssid, { "security", "profile", "unmap", ssid }, reloadAfter("profiles"))
				end, "ghost"),
			}))
		end
		if not any then
			table.insert(out, ui.label({ text = "No Wi-Fi network has a profile yet.", fontSize = 11, color = "on_surface_variant" }))
		end
		local addRow = { ui.input({ key = "ssid-new", placeholder = "Wi-Fi name", controlSize = "sm", flexGrow = 1, onChange = function(v)
			ssidDraft = v or ""
		end }) }
		for _, n in ipairs(names) do
			table.insert(addRow, S.button("mapnew-" .. n[1], n[2], nil, function()
				if noctalia.string.trim(ssidDraft) ~= "" then
					S.ask("Use " .. n[2] .. " on Wi-Fi " .. ssidDraft, { "security", "profile", "map", noctalia.string.trim(ssidDraft), n[1] }, reloadAfter("profiles"))
				end
			end, "ghost"))
		end
		table.insert(out, ui.row({ gap = 6, align = "center" }, addRow))
		table.insert(out, S.row("map-default", "help-circle", "Any network you have not mapped", "Uses this profile's firewall zone.", {
			S.chips("defc", names, str(d.default), function(id)
				S.ask("Use " .. id .. " for networks you have not mapped", { "security", "profile", "default", id }, reloadAfter("profiles"))
			end),
		}))
		return out
	end,
}

-- ---- Firewall ----

local portDraft = ""
local ZONES = { { "home", "Home" }, { "work", "Work" }, { "public", "Public" }, { "drop", "Drop all" } }

local function allowPort(forWhat)
	local port = noctalia.string.trim(portDraft)
	if port == "" then
		S.note = { text = "Type a port first, like 8080 or 5353/udp.", tone = "error" }
		S.render()
		return
	end
	local args = { "security", "firewall", "allow", port }
	if forWhat ~= nil then
		table.insert(args, "--for=" .. forWhat)
	end
	S.ask("Allow port " .. port .. (forWhat and (" for " .. forWhat) or " always"), args, reloadAfter("firewall"))
end

M.firewall = {
	load = function(force)
		S.load("firewall", { "security", "firewall", "status" }, force and 0 or 15000)
	end,
	view = function()
		local out = { S.title("Firewall", "firewalld decides who can reach this computer. Zones say how much you trust a network.") }
		local wait = S.waiting("firewall", "the firewall")
		if wait then
			table.insert(out, wait)
			return out
		end
		local d = S.get("firewall")
		local on = d.running == true
		table.insert(out, S.row("fw-state", "flame", on and "The firewall is on" or (d.installed == true and "The firewall is off" or "firewalld is not installed"), on and ("Default zone " .. str(d.default_zone)) or "Turning it on installs firewalld when it is missing.", {
			S.state(on, "On", "Off", "error"),
			S.button("fw-toggle", on and "Turn off" or "Turn on", on and "power" or "shield-check", function()
				S.ask(on and "Turn the firewall off" or "Turn the firewall on", { "security", "firewall", on and "off" or "on" }, reloadAfter("firewall"))
			end, on and "outline" or "primary"),
		}, on and "primary" or "error"))
		if d.ufw_active == true then
			table.insert(out, ui.label({ text = "ufw is active too. Turning the firewall on turns ufw off.", fontSize = 11, color = "tertiary" }))
		end
		if str(d.locked_by) ~= "" then
			table.insert(out, ui.label({ text = "Locked on by " .. str(d.locked_by) .. ".", fontSize = 11, color = "tertiary" }))
		end
		if not on then
			return out
		end
		table.insert(out, S.section("Default zone"))
		table.insert(out, S.chips("zone", ZONES, str(d.default_zone), function(id)
			S.ask("Make " .. id .. " the default zone", { "security", "firewall", "zone", id }, reloadAfter("firewall"))
		end))
		table.insert(out, S.section("What can reach you"))
		local count = 0
		for zi, z in ipairs(S.list(d.active_zones)) do
			for pi, p in ipairs(S.list(z.ports)) do
				count += 1
				table.insert(out, S.row("fwp-" .. zi .. "-" .. pi, "plug-connected", "Port " .. str(p), "zone " .. str(z.name), {
					S.button("fwclose-" .. zi .. "-" .. pi, "Close", "x", function()
						S.ask("Close port " .. str(p), { "security", "firewall", "close", str(p), "--zone=" .. str(z.name) }, reloadAfter("firewall"))
					end),
				}))
			end
			for si, s in ipairs(S.list(z.services)) do
				count += 1
				table.insert(out, S.row("fws-" .. zi .. "-" .. si, "server", str(s), "service, zone " .. str(z.name), {}))
			end
		end
		if count == 0 then
			table.insert(out, ui.label({ text = "Nothing is allowed in from outside.", fontSize = 11, color = "on_surface_variant" }))
		end
		table.insert(out, S.section("Allow a port"))
		table.insert(out, ui.row({ gap = 6, align = "center" }, {
			ui.input({ key = "fw-port", placeholder = "Port, like 8080 or 5353/udp", controlSize = "sm", flexGrow = 1, onChange = function(v)
				portDraft = v or ""
			end }),
			S.button("fw-1h", "1 hour", "clock", function()
				allowPort("1h")
			end),
			S.button("fw-1d", "1 day", nil, function()
				allowPort("1d")
			end),
			S.button("fw-always", "Always", nil, function()
				allowPort(nil)
			end),
		}))
		return out
	end,
}

-- ---- App guard ----

M.guard = {
	load = function(force)
		S.load("guard", { "security", "guard", "status" }, force and 0 or 15000)
		S.load("guard_rules", { "security", "guard", "rules" }, force and 0 or 15000)
	end,
	view = function()
		local out = { S.title("App guard", "OpenSnitch asks before an app goes online for the first time. Ask: you decide. Learn: allowed and remembered. Block: denied.") }
		local wait = S.waiting("guard", "App guard")
		if wait then
			table.insert(out, wait)
			return out
		end
		local d = S.get("guard")
		local on = d.running == true
		table.insert(out, S.row("g-state", "eye-check", on and "App guard is on" or (d.installed == true and "App guard is off" or "OpenSnitch is not installed"), str(d.default_action) ~= "" and ("Unknown connections: " .. str(d.default_action)) or "", {
			S.state(on, "On", "Off", "error"),
			S.button("g-toggle", on and "Turn off" or "Turn on", on and "power" or "shield-check", function()
				S.ask(on and "Turn App guard off" or "Turn App guard on", { "security", "guard", on and "off" or "on" }, reloadAfter("guard", "guard_rules"))
			end, on and "outline" or "primary"),
		}, on and "primary" or "error"))
		if str(d.locked_by) ~= "" then
			table.insert(out, ui.label({ text = "Locked on by " .. str(d.locked_by) .. ".", fontSize = 11, color = "tertiary" }))
		end
		if d.installed == true then
			table.insert(out, S.section("Mode"))
			table.insert(out, S.chips("gmode", { { "ask", "Ask" }, { "learn", "Learn" }, { "block", "Block" } }, str(d.mode), function(id)
				S.ask("Set App guard to " .. id, { "security", "guard", "mode", id }, reloadAfter("guard"))
			end))
		end
		table.insert(out, S.section("Rules"))
		local r = S.get("guard_rules")
		local rules = r and S.list(r.rules) or {}
		if #rules == 0 then
			table.insert(out, ui.label({ text = r == nil and "Reading..." or "No rules yet.", fontSize = 11, color = "on_surface_variant" }))
		end
		for i, rule in ipairs(rules) do
			if i > 60 then
				break
			end
			local allow = str(rule.action) == "allow"
			local trailing = { S.badge(str(rule.action) ~= "" and str(rule.action) or "?", allow and "primary" or "error") }
			if rule.ours == true then
				table.insert(trailing, S.button("gforget-" .. i, nil, "trash", function()
					S.ask("Forget the rule " .. str(rule.name), { "security", "guard", "forget", str(rule.name) }, reloadAfter("guard_rules"))
				end, "ghost"))
			end
			table.insert(out, S.row("grule-" .. i, allow and "check" or "ban", str(rule.process) ~= "" and str(rule.process) or str(rule.name), (str(rule.host) ~= "" and ("to " .. str(rule.host)) or "any host") .. (rule.ours == true and "" or ", not written by BxOS"), trailing))
		end
		return out
	end,
}

-- ---- Agent guard ----

local hostDraft = ""

M.agents = {
	load = function(force)
		S.load("agents", { "security", "agents" }, force and 0 or 30000)
	end,
	view = function()
		local out = { S.title("Agent guard", "Coding agents run code for you. Say which hosts each one may reach; App guard enforces it.") }
		local wait = S.waiting("agents", "the agents")
		if wait then
			table.insert(out, wait)
			return out
		end
		local d = S.get("agents")
		if d.guard_running ~= true then
			table.insert(out, S.row("ag-guard", "alert-triangle", "App guard is off", "The rules are kept but nothing enforces them until App guard is on.", {
				S.button("ag-guard-go", "Open App guard", "eye-check", function()
					S.go("guard")
				end),
			}, "tertiary"))
		end
		table.insert(out, ui.input({ key = "ag-host", placeholder = "A host, like api.github.com, then Allow or Block on an agent", controlSize = "sm", onChange = function(v)
			hostDraft = v or ""
		end }))
		local missing = 0
		for i, a in ipairs(S.list(d.agents)) do
			if a.installed ~= true then
				missing += 1
			else
				local id = str(a.id)
				local allowed = S.list(a.hosts_allowed)
				local blocked = S.list(a.hosts_blocked)
				local sub = (#allowed > 0 and ("May reach: " .. table.concat(allowed, ", ")) or "No hosts allowed yet") .. (#blocked > 0 and (". Blocked: " .. table.concat(blocked, ", ")) or "")
				local function change(verb)
					local host = noctalia.string.trim(hostDraft)
					if host == "" then
						S.note = { text = "Type a host first.", tone = "error" }
						S.render()
						return
					end
					S.ask((verb == "allow" and "Let " or "Block ") .. str(a.name) .. (verb == "allow" and " reach " or " from ") .. host, { "security", "agents", verb, id, host }, reloadAfter("agents"))
				end
				table.insert(out, S.row("agent-" .. i, "robot", str(a.name), sub, {
					S.button("ag-allow-" .. i, "Allow", "check", function()
						change("allow")
					end),
					S.button("ag-block-" .. i, "Block", "ban", function()
						change("block")
					end),
				}, "primary"))
			end
		end
		if missing > 0 then
			table.insert(out, ui.label({ text = tostring(missing) .. " other agents are not installed.", fontSize = 10, color = "on_surface_variant" }))
		end
		return out
	end,
}

-- ---- Live traffic ----

M.traffic = {
	refreshMs = 10000,
	load = function(force)
		S.load("traffic", { "security", "traffic" }, force and 0 or 9000)
	end,
	view = function()
		local out = { S.title("Live traffic", "Apps on this computer and where they talk to now. Read every 10 seconds while this page is open.") }
		local wait = S.waiting("traffic", "the connections")
		if wait then
			table.insert(out, wait)
			return out
		end
		local d = S.get("traffic")
		local apps = S.list(d.apps)
		if #apps == 0 then
			table.insert(out, S.message("activity", "on_surface_variant", "No connection is open right now.", nil))
		end
		for i, a in ipairs(apps) do
			if i > 40 then
				break
			end
			local hosts = {}
			for j, c in ipairs(S.list(a.connections)) do
				if j > 6 then
					table.insert(hosts, "...")
					break
				end
				table.insert(hosts, str(c.remote) .. ":" .. str(c.port))
			end
			table.insert(out, S.row("app-" .. i, "app-window", str(a.app) == "?" and "system (no process)" or str(a.app), table.concat(hosts, "  "), { S.badge(tostring(S.num(a.count))) }, "primary"))
		end
		return out
	end,
}

-- ---- Exposure ----

local stuck = {} -- pids whose Stop did not work: their button is Kill -9
local REACH = { ["local"] = { "This machine only", "primary", "lock" }, network = { "Open to your network", "tertiary", "world" }, blocked = { "Blocked by the firewall", "primary", "shield-check" } }

M.exposure = {
	load = function(force)
		S.load("exposure", { "security", "exposure" }, force and 0 or 10000)
	end,
	view = function()
		local out = { S.title("Exposure", "What listens on this computer and who can reach it. Share a port for an hour, or make it private again.") }
		local wait = S.waiting("exposure", "the ports")
		if wait then
			table.insert(out, wait)
			return out
		end
		local d = S.get("exposure")
		local fw = d.firewall or {}
		if fw.running ~= true then
			table.insert(out, S.row("ex-fw", "alert-triangle", "The firewall is off", "Every port that listens on the network is open to it.", {
				S.button("ex-fw-on", "Turn on", "shield-check", function()
					S.ask("Turn the firewall on", { "security", "firewall", "on" }, reloadAfter("exposure"))
				end, "primary"),
			}, "error"))
		end
		local ports = S.list(d.ports)
		if #ports == 0 then
			table.insert(out, S.message("plug-off", "on_surface_variant", "Nothing is listening", "Dev servers, databases and apps show up here with their port."))
		end
		for i, p in ipairs(ports) do
			if i > 80 then
				break
			end
			local port = str(p.port)
			local reach = REACH[str(p.reachable)] or { str(p.reachable), "on_surface_variant", "plug" }
			local trailing = { S.badge(reach[1], reach[2]) }
			if str(p.reachable) == "network" and fw.running == true then
				table.insert(trailing, S.button("ex-priv-" .. i, "Private", "lock", function()
					S.ask("Make port " .. port .. " private", { "security", "exposure", "private", port }, reloadAfter("exposure"))
				end))
			elseif str(p.reachable) == "blocked" then
				table.insert(trailing, S.button("ex-share-" .. i, "Share 1h", "share", function()
					S.ask("Share port " .. port .. " with your network for 1 hour", { "security", "exposure", "share", port, "--for=1h" }, reloadAfter("exposure"))
				end))
			end
			if p.mine == true then
				local pid = tostring(math.floor(S.num(p.pid)))
				local hard = stuck[pid] == true
				-- Stop asks the process to end (it can save its work); when that did not work the button becomes Kill -9
				table.insert(trailing, S.button("ex-stop-" .. i, hard and "Kill -9" or nil, hard and "skull" or "player-stop", function()
					S.act({ "ports", hard and "kill" or "stop", "pid:" .. pid, "--yes" }, (hard and "Killing " or "Stopping ") .. str(p.process), function(ok)
						stuck[pid] = (not ok) or nil
						S.stale("exposure")
						M.exposure.load(true)
					end, 30000)
				end, "ghost"))
			end
			local sub = str(p.address) .. " · " .. str(p.user) .. (str(p.up) ~= "" and (" · up " .. str(p.up)) or "")
			if p.conflict == true then
				sub = "Another process also listens on " .. port .. ". Stop one of them."
			elseif p.mine ~= true and str(p.stop_hint) ~= "" then
				sub = sub .. " · system service: " .. str(p.stop_hint)
			end
			table.insert(out, S.row("ex-" .. i, reach[3], port .. "  " .. (str(p.process) ~= "" and str(p.process) or "unknown"), sub, trailing, reach[2]))
		end
		return out
	end,
}

-- ---- Disk encryption ----

M.disk = {
	load = function(force)
		S.load("disk", { "security", "disk", "status" }, force and 0 or 60000)
	end,
	view = function()
		local out = { S.title("Disk encryption", "With LUKS a lost or stolen laptop gives away nothing. You type a password at boot.") }
		local wait = S.waiting("disk", "the disk")
		if wait then
			table.insert(out, wait)
			return out
		end
		local d = S.get("disk")
		local enc = d.encrypted == true
		table.insert(out, S.row("dk-state", "lock", enc and ("Encrypted with LUKS" .. str(d.luks_version)) or "The disk is not encrypted", "Root file system on " .. str(d.root), { S.state(enc, "Encrypted", "Not encrypted", "error") }, enc and "primary" or "error"))
		table.insert(out, S.section("Device chain"))
		for i, c in ipairs(S.list(d.chain)) do
			table.insert(out, S.kv(str(c.name), str(c.type) .. (str(c.fstype) ~= "" and (" · " .. str(c.fstype) .. " " .. str(c.fsver)) or "")))
		end
		if not enc then
			table.insert(out, S.section("Encrypt"))
			table.insert(out, ui.label({ text = "Encrypting is not available yet: BxOS refuses to run it. The plan shows what it will do: encrypt in place at the next boot, after a snapshot and a backup check.", fontSize = 11, color = "on_surface_variant", maxLines = 3 }))
			table.insert(out, ui.row({}, { S.button("dk-plan", "Show the plan", "list-check", function()
				S.ask("Encrypt the disk", { "security", "disk", "encrypt" }, nil)
			end, "primary") }))
		end
		return out
	end,
}

-- ---- Malware and integrity ----

local AREAS = {
	{ "downloads", "Downloads", "download", "ClamAV looks for known malware in ~/Downloads." },
	{ "projects", "Projects", "code", "gitleaks and osv-scanner look for leaked keys and vulnerable dependencies in ~/Projects." },
	{ "system", "System", "device-desktop", "Lynis and rkhunter check how the system is set up and look for rootkits." },
}
local openArea = nil

local function findingText(f)
	if type(f) ~= "table" then
		return str(f)
	end
	if str(f.text) ~= "" then
		return str(f.text)
	end
	local parts = {}
	for _, k in ipairs({ "file", "line", "rule", "package", "id", "virus", "name" }) do
		if str(f[k]) ~= "" then
			table.insert(parts, str(f[k]))
		end
	end
	return table.concat(parts, " · ")
end

M.malware = {
	load = function(force)
		S.load("overview", { "security", "overview" }, force and 0 or 20000)
		S.load("quarantine", { "security", "scan", "quarantine", "list" }, force and 0 or 30000)
		if openArea ~= nil then
			S.load("scan_results", { "security", "scan", "results" }, force and 0 or 30000)
		end
	end,
	view = function()
		local out = { S.title("Malware and integrity", "Scans only read. What ClamAV finds can go to quarantine, where nothing can run it.") }
		local ov = S.get("overview") or {}
		local areas = (((ov.tiles or {}).scan or {}).areas) or {}
		for _, a in ipairs(AREAS) do
			local st = areas[a[1]] or {}
			local status = str(st.status)
			local word = status == "" and "Not scanned" or (status == "clean" and "Clean" or (status == "found" and (tostring(S.num(st.findings)) .. " found") or status))
			local tone = status == "clean" and "primary" or ((status == "found" or status == "error") and "error" or nil)
			local trailing = { S.badge(word, tone) }
			if status ~= "" then
				table.insert(trailing, S.button("sc-show-" .. a[1], openArea == a[1] and "Hide" or "Results", nil, function()
					openArea = openArea ~= a[1] and a[1] or nil
					if openArea ~= nil then
						S.load("scan_results", { "security", "scan", "results" }, 0)
					end
					S.render()
				end, "ghost"))
			end
			table.insert(trailing, S.button("sc-run-" .. a[1], "Scan", "player-play", function()
				S.act({ "security", "scan", a[1] }, "Scanning " .. a[2], function()
					S.stale("overview", "scan_results")
					S.load("overview", { "security", "overview" }, 0)
				end, 1800000)
			end, "primary"))
			table.insert(out, S.row("sc-" .. a[1], a[3], a[2], (str(st.at) ~= "" and ("Last scan " .. str(st.at) .. ". ") or "") .. a[4], trailing, tone))
			if openArea == a[1] then
				local res = S.get("scan_results")
				local r = res and type(res.areas) == "table" and res.areas[a[1]] or nil
				if r == nil then
					table.insert(out, ui.label({ text = "Reading the results...", fontSize = 11, color = "on_surface_variant" }))
				else
					if str(r.reason) ~= "" then
						table.insert(out, ui.label({ text = str(r.reason) .. (str(r.fix) ~= "" and (". Fix: " .. str(r.fix)) or ""), fontSize = 11, color = "tertiary", maxLines = 3 }))
					end
					for i, f in ipairs(S.list(r.findings)) do
						if i > 25 then
							table.insert(out, ui.label({ text = "And " .. tostring(#S.list(r.findings) - 25) .. " more: bxos security scan results", fontSize = 10, color = "on_surface_variant" }))
							break
						end
						table.insert(out, ui.label({ key = "fnd-" .. a[1] .. "-" .. i, text = "• " .. findingText(f), fontSize = 11, maxLines = 3 }))
					end
				end
			end
		end
		table.insert(out, ui.row({}, { S.button("sc-all", "Scan everything", "player-play", function()
			S.act({ "security", "scan", "all" }, "Scanning everything", function()
				S.stale("overview", "scan_results")
				S.load("overview", { "security", "overview" }, 0)
			end, 3600000)
		end) }))
		table.insert(out, S.section("Quarantine"))
		local q = S.get("quarantine")
		local items = q and S.list(q.items) or {}
		if #items == 0 then
			table.insert(out, ui.label({ text = q == nil and "Reading..." or "Nothing is in quarantine.", fontSize = 11, color = "on_surface_variant" }))
		end
		for i, it in ipairs(items) do
			local id = str(it.id)
			table.insert(out, S.row("q-" .. i, "biohazard", str(it.original), str(it.found) .. " · " .. str(it.at), {
				S.button("q-restore-" .. i, "Restore", "arrow-back-up", function()
					S.ask("Restore " .. str(it.original), { "security", "scan", "quarantine", "restore", id }, reloadAfter("quarantine"))
				end),
				S.button("q-delete-" .. i, "Delete", "trash", function()
					S.ask("Delete " .. str(it.original) .. " for good", { "security", "scan", "quarantine", "delete", id }, reloadAfter("quarantine"))
				end),
			}, "error"))
		end
		return out
	end,
}

return M
