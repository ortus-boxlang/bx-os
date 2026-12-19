--!nonstrict
-- BxOS Security center (bxos/security, COMMAND-CONTRACT 13.87): a sidebar of pages grouped Protection, Access and Company, and the page.
--   Overview, Boxy (only when Boxy is set up), Profiles,
--   Protection: Firewall, App guard, Agent guard, Live traffic, Exposure, Disk encryption, Malware and integrity,
--   Access: VPN (the old VPN panel), Sign-in (the fingerprint moved here from System), Secrets, Privacy, Vulnerabilities,
--   Company: Team policy, Timeline and rules, Compliance.
-- The pages live in p_overview.luau, p_protect.luau, p_access.luau, p_company.luau and p_vpn.luau; sec.luau holds the state, the loader, the
-- plan card (every change shows its plan, then Confirm runs it with --yes, through `bxos admin run` when sudo wants a password) and the
-- shared ui pieces. A page loads only its own `bxos security ... --json` when it opens (Noctalia gives a callback a CPU budget, so no page
-- decodes a big answer); Refresh (or F5) reads it again.
--
-- Boxy: `bxos ai agents --json` is read when the panel opens; Boxy is set up when it names a default agent. Until then, and when it does not,
-- the Boxy page, its sidebar entry and the Ask Boxy card are not shown.
--
-- The right click menu on the bar shield (menu.luau) hands a change over through noctalia.state "pending" ({ kind = ask|act, title, args, page,
-- at }) and opens this panel on its page: an ask shows the plan card (Confirm runs it), an act runs at once (a scan). Older than 30 s is dropped.
--
-- Open it on a page: `noctalia msg panel-toggle bxos/security:panel PAGE` (the window: bxos/security:panel-window), PAGE one of overview,
-- boxy, profiles, firewall, guard, agents, traffic, exposure, disk, malware, vpn, signin, secrets, privacy, vulns, policy, timeline,
-- compliance. Colors are palette roles only, so the panel follows the active theme.

local bxos = require("./bxos.luau")
local kit = require("./kit.luau")
local S = require("./sec.luau")
local pOverview = require("./p_overview.luau")
local pProtect = require("./p_protect.luau")
local pAccess = require("./p_access.luau")
local pCompany = require("./p_company.luau")
local pVpn = require("./p_vpn.luau")

local str = kit.str

-- { id, label, glyph, page definition, group }; group starts a titled block in the sidebar
local PAGES = {
	{ "overview", "Overview", "layout-grid", pOverview.overview },
	{ "boxy", "Boxy", "sparkles", pOverview.boxy },
	{ "profiles", "Profiles", "map-pin", pProtect.profiles },
	{ "firewall", "Firewall", "flame", pProtect.firewall, "Protection" },
	{ "guard", "App guard", "eye-check", pProtect.guard },
	{ "agents", "Agent guard", "robot", pProtect.agents },
	{ "traffic", "Live traffic", "activity", pProtect.traffic },
	{ "exposure", "Exposure", "plug-connected", pProtect.exposure },
	{ "disk", "Disk encryption", "lock", pProtect.disk },
	{ "malware", "Malware and integrity", "bug", pProtect.malware },
	{ "vpn", "VPN", "shield-lock", pVpn.vpn, "Access" },
	{ "signin", "Sign-in", "fingerprint", pAccess.signin },
	{ "secrets", "Secrets", "key", pAccess.secrets },
	{ "privacy", "Privacy", "eye-off", pAccess.privacy },
	{ "vulns", "Vulnerabilities", "package", pAccess.vulns },
	{ "policy", "Team policy", "building", pCompany.policy, "Company" },
	{ "timeline", "Timeline and rules", "timeline", pCompany.timeline },
	{ "compliance", "Compliance", "briefcase", pCompany.compliance },
}

local closeButton = true
local wanted = nil -- a page asked for before Boxy was known (`panel-toggle ... boxy`)
local published = nil
local isOpen = false
local lastPending = nil -- the `at` of the last hand-over from the menu, so it runs once

local function pageDef(id)
	for _, p in ipairs(PAGES) do
		if p[1] == id then
			return p[4]
		end
	end
	return nil
end

local function visible(id)
	return id ~= "boxy" or S.boxy
end

-- Opens a page: a new page drops the plan and the note of the last one; then its data is read (or read again when it is stale).
S.go = function(id)
	if pageDef(id) == nil or not visible(id) then
		id = "overview"
	end
	if id ~= S.page then
		local old = pageDef(S.page)
		if old ~= nil and old.leave ~= nil then
			old.leave()
		end
		S.plan = nil
		S.note = nil
		S.page = id
		local def = pageDef(id)
		if def.enter ~= nil then
			def.enter()
		end
	end
	pageDef(id).load(false)
	S.render()
end

local function refresh()
	S.note = nil
	pageDef(S.page).load(true)
	S.render()
end

-- ---- the sidebar ----

local function badgeFor(id)
	local ov = S.get("overview")
	local t = ov and type(ov.tiles) == "table" and ov.tiles or nil
	if id == "boxy" then
		return kit.badge("AI", "tertiary")
	end
	if t == nil then
		return nil
	end
	if id == "firewall" then
		local on = (t.firewall or {}).running == true
		return kit.badge(on and "On" or "Off", on and "primary" or "error")
	elseif id == "guard" then
		local on = (t.guard or {}).running == true
		return on and kit.badge("On", "primary") or nil
	elseif id == "vulns" then
		local n = S.num((t.vulns or {}).fixable)
		return n > 0 and kit.badge(tostring(n), "tertiary") or nil
	elseif id == "disk" then
		if (t.disk or {}).encrypted ~= true then
			return kit.badge("!", "error")
		end
	end
	return nil
end

local function navItem(p)
	local id = p[1]
	local on = S.page == id
	local kids = {
		ui.glyph({ name = p[3], size = 16, color = on and "primary" or "on_surface_variant" }),
		ui.label({ text = p[2], fontSize = 12, fontWeight = on and "bold" or "normal", flexGrow = 1, maxLines = 1 }),
	}
	local b = badgeFor(id)
	if b ~= nil then
		table.insert(kids, b)
	end
	return ui.row({ key = "nav-" .. id, gap = 8, align = "center", paddingH = 10, paddingV = 6, radius = 10, fill = on and "primary/0.14" or "on_surface/0.0", onClick = function()
		S.go(id)
	end }, kids)
end

local function sidebar(width)
	local items = {
		ui.row({ gap = 8, align = "center", paddingH = 6, paddingV = 4 }, {
			ui.glyph({ name = "shield-check", size = 26, color = "primary" }),
			ui.column({ gap = 0, flexGrow = 1 }, {
				ui.label({ text = "Security", fontSize = 15, fontWeight = "bold" }),
				ui.label({ text = "BxOS Security center", fontSize = 9, color = "on_surface_variant", maxLines = 1 }),
			}),
		}),
	}
	for _, p in ipairs(PAGES) do
		if visible(p[1]) then
			if p[5] ~= nil then
				table.insert(items, ui.row({ key = "grp-" .. p[5], paddingH = 10, paddingV = 4 }, { ui.label({ text = string.upper(p[5]), fontSize = 9, fontWeight = "bold", color = "on_surface_variant" }) }))
			end
			table.insert(items, navItem(p))
		end
	end
	local ov = S.get("overview")
	local footer = ui.column({ gap = 1, paddingH = 10, paddingV = 6 }, {
		ui.label({ text = (ov and str(ov.profile) ~= "") and (str(ov.profile) .. " profile") or "No profile", fontSize = 11, fontWeight = "bold", maxLines = 1 }),
		ui.label({ text = ov and ("Score " .. tostring(S.num(ov.score)) .. " of 100") or "", fontSize = 10, color = "on_surface_variant", maxLines = 1 }),
	})
	return ui.column({ width = width, gap = 4, paddingV = 4, radius = 14, fill = "on_surface/0.04" }, {
		ui.scroll({ flexGrow = 1, gap = 1 }, items),
		footer,
	})
end

-- ---- the page ----

local function topBar()
	local kids = {}
	if S.busy ~= nil then
		table.insert(kids, ui.glyph({ name = "loader", size = 14, color = "primary" }))
		table.insert(kids, ui.label({ text = S.busy .. "...", fontSize = 11, color = "primary", flexGrow = 1, maxLines = 1 }))
	elseif S.note ~= nil then
		table.insert(kids, ui.label({ text = S.note.text, fontSize = 11, color = S.note.tone or "on_surface_variant", flexGrow = 1, maxLines = 2 }))
	else
		table.insert(kids, ui.spacer({ flexGrow = 1 }))
	end
	table.insert(kids, ui.button({ glyph = "refresh", variant = "ghost", controlSize = "sm", tooltip = "Refresh  F5", onClick = refresh }))
	if closeButton then
		for _, b in ipairs(bxos.windowButtons({ plugin = "bxos/security", panel = "panel", tui = nil })) do
			table.insert(kids, b)
		end
		table.insert(kids, ui.button({ glyph = "close", variant = "ghost", controlSize = "sm", onClick = function()
			panel.close()
		end }))
	end
	return ui.row({ align = "center", gap = 6 }, kids)
end

S.render = function()
	local def = pageDef(S.page) or pageDef("overview")
	local body = def.view()
	local column = { topBar() }
	local card = S.planCard()
	if card ~= nil then
		table.insert(column, card)
	end
	if def.ownScroll ~= nil and def.ownScroll() then
		for _, n in ipairs(body) do
			table.insert(column, n)
		end
	else
		table.insert(column, ui.scroll({ flexGrow = 1, gap = 8 }, body))
	end
	local window = bxos.isWindow()
	panel.render(ui.row({ flexGrow = 1, gap = 12, padding = 10, fill = "surface", radius = 20 }, {
		sidebar(window and 220 or 186),
		ui.column({ flexGrow = 1, gap = 8 }, column),
	}))
	-- the bar shield follows the score and the VPN
	local ov = S.get("overview")
	if ov ~= nil and published ~= S.num(ov.score) then
		published = S.num(ov.score)
		noctalia.state.set("score", published)
	end
end

local function detectBoxy()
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
		S.boxy = on
		if on and wanted == "boxy" then
			wanted = nil
			S.go("boxy")
		elseif not on and S.page == "boxy" then
			S.go("overview")
		else
			S.render()
		end
	end, 20000)
end

-- Runs what the right click menu handed over (see the header), once, while the panel is open.
local function takePending()
	local p = noctalia.state.get("pending")
	if not isOpen or type(p) ~= "table" or tonumber(p.at) == nil or p.at == lastPending then
		return
	end
	lastPending = p.at
	noctalia.state.set("pending", false)
	if noctalia.nowMs() - tonumber(p.at) > 30000 or type(p.args) ~= "table" then
		return
	end
	if str(p.page) ~= "" and str(p.page) ~= S.page then
		S.go(str(p.page))
	end
	local after = function()
		S.stale("overview", "profiles", "scan_results")
		S.load("overview", { "security", "overview" }, 0)
		S.go(S.page)
	end
	if p.kind == "ask" then
		S.ask(str(p.title), p.args, after)
	elseif p.kind == "act" then
		S.act(p.args, str(p.title), after, 1800000)
	end
end

noctalia.state.watch("pending", function(_)
	takePending()
end)

function onOpen(context)
	kit.frostOn("security:panel")
	closeButton = noctalia.getSetting("shell.show_close_buttons") ~= false
	S.plan = nil
	S.note = nil
	S.busy = nil
	local want = type(context) == "string" and noctalia.string.trim(context) or ""
	if want == "boxy" and not S.boxy then
		wanted = "boxy"
		want = "overview"
	end
	if want == "" or pageDef(want) == nil then
		want = S.page or "overview"
	end
	panel.setWantsSecondTicks(true)
	-- the overview feeds the sidebar badges and the bar, so it is read whatever page opens
	S.load("overview", { "security", "overview" }, 15000)
	S.page = ""
	S.go(want)
	detectBoxy()
	isOpen = true
	takePending()
end

function onClose()
	isOpen = false
	kit.frostOff("security:panel")
	local def = pageDef(S.page)
	if def ~= nil and def.leave ~= nil then
		def.leave()
	end
	panel.setWantsSecondTicks(false)
end

function update()
	local def = pageDef(S.page)
	if def == nil then
		return
	end
	if def.tick ~= nil then
		def.tick()
	elseif def.refreshMs ~= nil and S.plan == nil then
		def.load(false)
	end
end

function onKey(chord, pressed)
	if not pressed then
		return
	end
	if chord == "F5" then
		refresh()
	elseif chord == "F3" then
		kit.swap("bxos/security", "panel")
	end
end
