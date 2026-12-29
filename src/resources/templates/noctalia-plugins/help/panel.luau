--!nonstrict
-- Help and About (COMMAND-CONTRACT 13.94, mockup board 14): one panel, the same on the live USB and on an installed BxOS.
--   About        the logo, BxOS and the version, the build line, the update channel and whether it is up to date, then the computer
--   Ask Boxy     opens Boxy (bxos/launcher:boxy); hidden when the launcher plugin is not on this computer (the live USB)
--   Help         Take the tour, Shortcuts, Docs, Check this computer (`bxos doctor`, shown here), Report a problem, Community, Slack
--   Support      Star on GitHub, Patreon
-- When it opens it reads `bxos about --json` (version, build, the computer), then `bxos update check --json` (the network; "Checking for
-- updates" until it answers, "Could not check" when it cannot). Report a problem runs `bxos about report --open`: the report is saved with
-- personal details replaced and a new GitHub issue opens; the card says which file to attach.
local framework = require("./framework.luau")
local bxos = require("./bxos.luau")
local kit = require("./kit.luau")

local str = kit.str

-- The links, as bxos.util.Urls spells them (tests/plugin_help_test.bxs checks they match).
local LINKS = {
	docs = "https://bxos.boxlang.io/",
	github = "https://github.com/ortus-boxlang/bx-os",
	community = "https://community.ortussolutions.com",
	slack = "https://boxteam.ortussolutions.com",
	patreon = "https://patreon.com/ortussolutions",
}

local P

local function openUrl(url)
	noctalia.runAsync({ "xdg-open", url }, function(_res) end, 10000)
end

local function hasPlugin(name)
	return noctalia.fileExists(noctalia.expandPath("~/.local/share/noctalia/plugins/" .. name .. "/plugin.toml"))
end

-- ---- actions ----

local function openTour()
	P:run({ "tour", "open" })
	P:close()
end

-- Shortcuts: the shortcuts browser (Super+K), as the key opens it.
local function openShortcuts()
	noctalia.runAsync({ "sh", "-c", 'PATH="$HOME/.local/bin:$PATH"; noctalia msg panel-toggle bxos/launcher:keys || bxos keys sheet' }, function(_res) end, 15000)
	P:close()
end

local function askBoxy()
	noctalia.runAsync({ "noctalia", "msg", "panel-open", "bxos/launcher:boxy", "boxy" }, function(_res) end, 10000)
	P:close()
end

-- Check this computer: `bxos doctor --json`, shown in the card.
local function runCheck()
	P:set({ check = { loading = true } })
	P:fetch({ "doctor" }, function(d)
		local tools = type(d.tools) == "table" and d.tools or {}
		local bad = {}
		for _, t in ipairs(tools) do
			if t.ok ~= true then
				table.insert(bad, t)
			end
		end
		P.state.check = { loading = false, total = #tools, bad = bad }
	end, { channel = "doctor", timeout = 120000, onError = function(err)
		P.state.check = { loading = false, error = str(err) }
		P:render()
	end })
end

local function report()
	P:set({ reporting = true, note = "" })
	bxos.json({ "about", "report", "--open", "--json" }, function(d, err)
		P.state.reporting = false
		if d ~= nil then
			local file = str(d.file):gsub("^.*/", "~/")
			P.state.note = d.opened and ("Saved " .. file .. ". Attach it to the new issue that opened on GitHub.") or ("Saved " .. file .. ". Open github.com/ortus-boxlang/bx-os/issues and attach it.")
		else
			P.state.note = "The report was not saved: " .. str(err)
		end
		P:render()
	end, 120000)
end

-- ---- loading ----

local function loadAbout()
	P:fetch({ "about" }, function(d)
		P.state.about = d
	end, { channel = "about" })
end

-- The update check exits 10 when an update is waiting, so its envelope is read here whatever the exit code.
local function loadUpdates()
	P.state.update = { state = "checking" }
	noctalia.runAsync({ bxos.command(), "update", "check", "--json" }, function(res)
		local decoded = noctalia.json.decode(res.stdout or "")
		local d = type(decoded) == "table" and decoded.data or nil
		if type(d) == "table" and d.channel ~= nil then
			P.state.update = { state = d.update_available == true and "available" or "current", channel = str(d.channel) }
		else
			P.state.update = { state = "error" }
		end
		P:render()
	end, 60000)
end

-- ---- the views ----

local function brandTitle(prefix, size)
	return ui.row({ gap = 0, align = "center" }, {
		ui.label({ text = prefix .. "Bx", fontSize = size, fontWeight = "bold" }),
		ui.label({ text = "OS", fontSize = size, fontWeight = "bold", color = "primary" }),
	})
end

local function updateBadges(self)
	local u = self.state.update or { state = "checking" }
	local badges = {}
	if u.channel ~= nil and u.channel ~= "" then
		table.insert(badges, kit.badge(u.channel == "beta" and "Beta channel" or "Stable channel", nil, "git-branch"))
	end
	if u.state == "current" then
		table.insert(badges, kit.badge("Up to date", "primary", "check"))
	elseif u.state == "available" then
		table.insert(badges, kit.badge("Update available", "tertiary", "download"))
	elseif u.state == "error" then
		table.insert(badges, kit.badge("Could not check for updates", nil, "cloud-off"))
	else
		table.insert(badges, kit.badge("Checking for updates", nil, "refresh"))
	end
	return ui.row({ gap = 6, align = "center" }, badges)
end

local function aboutHeader(self)
	local a = self.state.about or {}
	local build = type(a.build) == "table" and str(a.build.line) or ""
	return ui.row({ gap = 16, align = "center" }, {
		ui.image({ key = "logo", path = noctalia.expandPath("~/.local/share/bxos/plates/bxos-menu.png"), fit = "contain", width = 64, height = 64 }),
		ui.column({ gap = 4, flexGrow = 1 }, {
			ui.row({ gap = 10, align = "center" }, {
				brandTitle("", 26),
				ui.label({ text = str(a.version) ~= "" and str(a.version) or "", fontSize = 18, color = "on_surface_variant" }),
			}),
			ui.label({ text = build ~= "" and build or str(a.tagline), fontSize = 12, color = "on_surface_variant", maxLines = 1 }),
			updateBadges(self),
		}),
	})
end

-- The computer: only the parts that are known.
local function computerCard(self)
	local a = self.state.about or {}
	local c = type(a.computer) == "table" and a.computer or {}
	local rows = {}
	local function add(label, value)
		if value ~= nil and value ~= "" and value ~= "0" then
			table.insert(rows, kit.kv(label, value))
		end
	end
	add("Computer", str(c.model))
	add("Processor", str(c.cpu))
	add("Memory", (tonumber(c.memory_gb) or 0) > 0 and (str(c.memory_gb) .. " GB") or "")
	add("Disk", (tonumber(c.disk_gb) or 0) > 0 and (str(c.disk_gb) .. " GB") or "")
	add("Graphics", str(c.gpu))
	if #rows == 0 then
		table.insert(rows, ui.label({ text = self.state.about and "This computer did not say what it is." or "Reading this computer", fontSize = 12, color = "on_surface_variant" }))
	end
	return kit.card(rows, { gap = 6 })
end

local function askBoxyRow()
	return ui.row({ key = "ask-boxy", gap = 10, align = "center", paddingH = 14, paddingV = 12, radius = 14, fill = "primary/0.14", onClick = askBoxy }, {
		ui.glyph({ name = "sparkles", size = 18, color = "primary" }),
		ui.label({ text = "Ask Boxy about BxOS, your computer or your code", fontSize = 13, color = "on_surface_variant", flexGrow = 1 }),
		ui.label({ text = "Super+Alt+B", fontSize = 11, fontWeight = "bold", color = "primary" }),
	})
end

-- One help tile: a glyph, a title and a small line; the whole tile is the button.
local function tile(key, glyph, title, sub, onClick)
	return ui.column({ key = key, gap = 4, width = 146, height = 92, paddingH = 12, paddingV = 10, radius = 14, fill = "on_surface/0.06", onClick = onClick }, {
		ui.glyph({ name = glyph, size = 20, color = "primary" }),
		ui.label({ text = title, fontSize = 13, fontWeight = "bold", maxLines = 1 }),
		ui.label({ text = sub, fontSize = 11, color = "on_surface_variant", maxLines = 2, wrap = true }),
	})
end

local function helpTiles(self)
	local tiles = {
		tile("tour", "player-play", "Take the tour", "Seven short pages", openTour),
		tile("keys", "keyboard", "Shortcuts", "Super+K shows them all", openShortcuts),
		tile("docs", "book", "Docs", "bxos.boxlang.io", function()
			openUrl(LINKS.docs)
		end),
		tile("check", "stethoscope", "Check this computer", "Every tool BxOS needs", runCheck),
		tile("report", "bug", "Report a problem", self.state.reporting and "Saving the report" or "A report and a GitHub issue", function()
			if not self.state.reporting then
				report()
			end
		end),
		tile("community", "users", "Community", "Ask and share", function()
			openUrl(LINKS.community)
		end),
		tile("slack", "brand-slack", "Slack", "Chat with the BoxTeam", function()
			openUrl(LINKS.slack)
		end),
	}
	return ui.column({ gap = 8 }, {
		ui.row({ gap = 8 }, { tiles[1], tiles[2], tiles[3], tiles[4] }),
		ui.row({ gap = 8 }, { tiles[5], tiles[6], tiles[7] }),
	})
end

-- What Check this computer found: how many checks are ok, and each one that is not, with its fix.
local function checkCard(self)
	local c = self.state.check
	if c == nil then
		return nil
	end
	if c.loading then
		return kit.card({ ui.label({ text = "Checking this computer", fontSize = 12, color = "on_surface_variant" }) })
	end
	if c.error ~= nil then
		return kit.card({ ui.label({ text = "The check did not run: " .. c.error, fontSize = 12, color = "error", wrap = true }) })
	end
	local rows = {}
	if #c.bad == 0 then
		table.insert(rows, ui.row({ gap = 8, align = "center" }, { ui.glyph({ name = "circle-check", size = 16, color = "primary" }), ui.label({ text = "All " .. c.total .. " checks are ok.", fontSize = 13 }) }))
	else
		table.insert(rows, ui.label({ text = (c.total - #c.bad) .. " of " .. c.total .. " checks are ok. These need you:", fontSize = 13 }))
		for i, t in ipairs(c.bad) do
			if i > 6 then
				break
			end
			local fix = str(t.fix)
			table.insert(rows, ui.row({ gap = 8, align = "center" }, {
				ui.glyph({ name = "alert-triangle", size = 14, color = "tertiary" }),
				ui.label({ text = str(t.id), fontSize = 12, fontWeight = "bold" }),
				ui.label({ text = fix ~= "" and fix or str(t.detail), fontSize = 12, color = "on_surface_variant", maxLines = 1, flexGrow = 1 }),
			}))
		end
	end
	return kit.card(rows, { gap = 6 })
end

local function supportRow()
	return ui.row({ gap = 8, align = "center" }, {
		ui.label({ text = "Enjoying BxOS? Help it grow.", fontSize = 13, color = "on_surface_variant", flexGrow = 1 }),
		ui.button({ key = "star", glyph = "star", text = "Star on GitHub", variant = "ghost", onClick = function()
			openUrl(LINKS.github)
		end }),
		ui.button({ key = "patreon", glyph = "heart", text = "Patreon", variant = "primary", onClick = function()
			openUrl(LINKS.patreon)
		end }),
	})
end

local function footer(self)
	local a = self.state.about or {}
	local credit = str(a.credit) ~= "" and str(a.credit) or "Built on Hyprland and Noctalia"
	return ui.row({ gap = 8, align = "center" }, {
		ui.label({ text = credit, fontSize = 11, color = "on_surface_variant", flexGrow = 1 }),
		ui.label({ text = "Powered by BoxLang", fontSize = 11, fontWeight = "bold", color = "primary" }),
	})
end

P = framework.panel({
	plugin = "bxos/help",
	id = "panel",
	swappable = false,
	state = function()
		return { about = nil, update = { state = "checking" }, check = nil, reporting = false, note = "", boxy = false }
	end,
	open = function(self)
		self.state.boxy = hasPlugin("launcher")
		loadAbout()
		loadUpdates()
	end,
	view = function(self)
		local kids = { aboutHeader(self), computerCard(self) }
		if self.state.boxy then
			table.insert(kids, askBoxyRow())
		end
		table.insert(kids, kit.section("Help"))
		table.insert(kids, helpTiles(self))
		local check = checkCard(self)
		if check ~= nil then
			table.insert(kids, check)
		end
		if self.state.note ~= "" then
			table.insert(kids, ui.label({ text = self.state.note, fontSize = 12, color = "on_surface_variant", wrap = true }))
		end
		table.insert(kids, kit.section("Support BxOS"))
		table.insert(kids, supportRow())
		table.insert(kids, ui.separator({}))
		table.insert(kids, footer(self))
		-- an explicit width: a panel sized to its content would shrink around the wrapped text
		return ui.column({ gap = 14, padding = 24, width = 660 }, kids)
	end,
	keys = {
		Escape = "close",
	},
})

function onOpen(context)
	P:open(context)
end

function onKey(chord, pressed)
	P:key(chord, pressed)
end
