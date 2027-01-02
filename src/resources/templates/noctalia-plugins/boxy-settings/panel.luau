--!nonstrict
-- BxOS Boxy settings: every setting of the Boxy assistant in one window. A sidebar of pages, the page's content, and a footer
-- that applies what you changed. Pages live in their own files; this one loads data, keeps the changes that are not applied yet
-- and runs the commands.
--
-- Data: `bxos boxy settings AREA page --json` (one call per page, kept and refreshed when it is shown again).
-- Changes: `bxos boxy settings AREA set --changes=JSON [--restart] --yes`; actions: `... AREA do --key=VERB --value=NAME --yes`.
-- A secret is written to a private file in the runtime folder that `bxos` reads and deletes; it is never on a command line.
-- Open it from a keybind with: noctalia msg panel-toggle bxos/boxy-settings:panel

local bxos = require("./bxos.luau")
local kit = require("./kit.luau")
local framework = require("./framework.luau")
local ui2 = require("./ui.luau")

local PAGES = {
	look = require("./look.luau"),
	voice = require("./voice.luau"),
	model = require("./model.luau"),
	tools = require("./tools.luau"),
	memory = require("./memory.luau"),
	routines = require("./routines.luau"),
	connections = require("./connections.luau"),
	secrets = require("./secrets.luau"),
	web = require("./web.luau"),
	activity = require("./activity.luau"),
	advanced = require("./advanced.luau"),
}

local GROUPS = {
	{ "Boxy", { { "look", "Look", "mood-smile" }, { "voice", "Voice", "microphone" }, { "model", "Model and profiles", "cpu" } } },
	{ "Abilities", { { "tools", "Tools and safety", "shield" }, { "memory", "Memory and skills", "brain" }, { "routines", "Routines", "clock" } } },
	{ "Connect", { { "connections", "Connections", "plug" }, { "secrets", "Secrets", "key" }, { "web", "Web app and data", "world" } } },
	{ "Insight", { { "activity", "Activity and usage", "chart-bar" }, { "advanced", "Advanced", "adjustments" } } },
}

-- a page read this recently is shown as it is, without asking again
local FRESH_MS = 30000
local HEIGHT = 900
local HEADER = 62
local FOOTER = 56

local str = kit.str

local P
local data = {} -- page -> data, kept while the shell runs
local loadedAt = {}
local errors = {}
local busyPages = {}
local scratches = {}
local header = nil -- { running, mode, model, name }

local function same(a, b)
	if type(a) == "table" and type(b) == "table" then
		return noctalia.json.encode(a) == noctalia.json.encode(b)
	end
	return str(a) == str(b)
end

local function pendingCount()
	local n = 0
	for _, changes in pairs(P.state.pending) do
		for _ in pairs(changes) do
			n += 1
		end
	end
	return n
end

local function scratchOf(page)
	if scratches[page] == nil then
		scratches[page] = {}
	end
	return scratches[page]
end

local function load(page, force)
	if busyPages[page] then
		return
	end
	if not force and data[page] ~= nil and noctalia.nowMs() - (loadedAt[page] or 0) < FRESH_MS then
		return
	end
	busyPages[page] = true
	errors[page] = nil
	local args = { "boxy", "settings", page, "page" }
	if page == "activity" then
		for _, extra in ipairs(PAGES.activity.args(scratchOf(page))) do
			table.insert(args, extra)
		end
	end
	P:fetch(args, function(answer)
		busyPages[page] = nil
		data[page] = answer
		loadedAt[page] = noctalia.nowMs()
		if type(answer.header) == "table" then
			header = answer.header
		end
		if type(answer.service) == "table" then
			header = answer.service
		end
	end, { channel = page, timeout = 120000, onError = function(why)
		busyPages[page] = nil
		errors[page] = why
	end })
end

local function go(page)
	P.state.page = page
	P.state.confirm = nil
	P.state.notice = nil
	load(page, false)
	P:render()
end

local function say(text, bad)
	P.state.notice = { text = text, bad = bad }
	P.state.busy = false
	P:render()
end

local function reload()
	local page = P.state.page
	loadedAt = {}
	load(page, true)
	P:render()
end

-- runs a bxos command, then reads the page again
local function run(args, message, timeout)
	if P.state.busy then
		return
	end
	P:set({ busy = true, notice = { text = "Working" } })
	P:run(args, function(ok, why)
		P.state.generation += 1
		say(ok and (message or "Done") or why, not ok)
		reload()
	end, timeout or 60000)
end

local function writeSecret(folder, text)
	if str(folder) == "" or str(text) == "" then
		return nil
	end
	local file = folder .. "/bxos-boxy-" .. tostring(noctalia.nowMs())
	if not noctalia.writeFile(file, text .. "\n") then
		return nil
	end
	return file
end

-- one action of a page: opts { secret, done(data), timeout, message }
local function act(verb, value, extra, opts)
	opts = opts or {}
	if P.state.busy then
		return
	end
	local page = P.state.page
	local args = { "boxy", "settings", page, "do", "--key=" .. verb, "--value=" .. str(value), "--yes", "--json" }
	if extra and next(extra) ~= nil then
		table.insert(args, "--extra=" .. noctalia.json.encode(extra))
	end
	local file = nil
	if opts.secret ~= nil then
		file = writeSecret((data[page] or {}).runtime, opts.secret)
		if file == nil then
			say("Type the value first.", true)
			return
		end
		table.insert(args, "--secret-file=" .. file)
	end
	P:set({ busy = true, notice = { text = "Working" } })
	bxos.json(args, function(answer, why)
		if file ~= nil then
			noctalia.removeFile(file)
		end
		P.state.generation += 1
		if why ~= nil then
			say(why, true)
			return
		end
		if opts.done then
			opts.done(answer)
		end
		say(opts.message or "Done")
		reload()
	end, opts.timeout or 120000)
end

-- applies changes of one page: the pages that save at once call this with their own values
local function apply(page, changes, restart, onDone)
	local args = { "boxy", "settings", page, "set", "--changes=" .. noctalia.json.encode(changes), "--yes", "--json" }
	if restart then
		table.insert(args, "--restart")
	end
	bxos.json(args, onDone, 180000)
end

local function applyAll()
	if P.state.busy then
		return
	end
	local pages = {}
	for page, changes in pairs(P.state.pending) do
		if next(changes) ~= nil then
			table.insert(pages, page)
		end
	end
	-- Look and Voice go first, so the last page, which carries the restart, is one that needs it whenever any does
	local function ownPage(page)
		return page == "look" or page == "voice"
	end
	table.sort(pages, function(a, b)
		if ownPage(a) ~= ownPage(b) then
			return ownPage(a)
		end
		return a < b
	end)
	if #pages == 0 then
		return
	end
	P:set({ busy = true, notice = { text = "Applying" } })
	local function step(i)
		local page = pages[i]
		apply(page, P.state.pending[page], not ownPage(page) and i == #pages, function(_, why)
			if why ~= nil then
				if i < #pages then
					why = why .. " Still to apply: " .. table.concat(pages, ", ", i + 1) .. "."
				end
				say(why, true)
				reload()
				return
			end
			P.state.pending[page] = nil
			if i < #pages then
				step(i + 1)
				return
			end
			P.state.generation += 1
			say("Applied")
			reload()
		end)
	end
	step(1)
end

local function context(page)
	local ctx = {
		data = data[page],
		scratch = scratchOf(page),
		token = P.state.token,
	}
	function ctx.value(key, current)
		local changes = P.state.pending[page]
		if changes ~= nil and changes[key] ~= nil then
			return changes[key]
		end
		return current
	end
	function ctx.change(key, value, current)
		local changes = P.state.pending[page] or {}
		if same(value, current) then
			changes[key] = nil
		else
			changes[key] = value
		end
		P.state.pending[page] = next(changes) ~= nil and changes or nil
		P.state.confirm = nil
		P:render()
	end
	-- an input keeps its text until its key changes: this makes the next render use the values again
	function ctx.fresh()
		P.state.generation += 1
	end
	function ctx.key(name)
		return page .. "-" .. name .. "-" .. P.state.generation
	end
	function ctx.render()
		P:render()
	end
	function ctx.reload()
		load(page, true)
		P:render()
	end
	function ctx.go(other)
		go(other)
	end
	ctx.run = run
	ctx.act = act
	function ctx.save(changes)
		if P.state.busy then
			return
		end
		P:set({ busy = true, notice = { text = "Saving" } })
		apply(page, changes, false, function(_, why)
			P.state.generation += 1
			say(why or "Saved", why ~= nil)
			reload()
		end)
	end
	function ctx.open(path)
		if str(path) ~= "" then
			noctalia.openPath(path)
		end
	end
	function ctx.toast(text)
		say(text)
	end
	function ctx.setToken(answer)
		P.state.token = { token = str(answer.token), name = str(answer.name) }
	end
	-- a button that has to be pressed twice
	function ctx.confirm(id, text, glyph, fn)
		local armed = P.state.confirm == id
		return kit.pill(id, glyph, armed and ("Confirm: " .. text) or text, function()
			if armed then
				P.state.confirm = nil
				fn()
			else
				P.state.confirm = id
				P:render()
			end
		end, armed and "danger" or "soft")
	end
	return ctx
end

local function subtitle()
	if header == nil then
		return "Loading"
	end
	if header.made == false then
		return "Not set up yet"
	end
	return (header.running and "Running" or "Stopped") .. ", " .. (header.mode == "cloud" and "cloud model" or "local model")
end

local function badgeFor(page)
	local d = data[page]
	if d == nil then
		return nil
	end
	if page == "model" and d.profiles then
		return str(#d.profiles)
	end
	if page == "memory" and d.skills then
		local n = 0
		for _, skill in ipairs(d.skills) do
			if not skill.reviewed then
				n += 1
			end
		end
		return n > 0 and (n .. " new") or nil
	end
	if page == "routines" and d.routines then
		return str(#d.routines)
	end
	return nil
end

local function sidebar(height)
	local kids = {
		ui.row({ gap = 10, align = "center", paddingH = 8, paddingV = 6 }, {
			ui.glyph({ name = "robot", size = 28, color = "primary" }),
			ui.column({ gap = 1, flexGrow = 1 }, {
				ui.label({ text = header and str(header.name) ~= "" and header.name or "Boxy", fontSize = 15, fontWeight = "bold", maxLines = 1 }),
				ui.label({ text = subtitle(), fontSize = 10, color = "on_surface_variant", maxLines = 1 }),
			}),
		}),
	}
	for _, group in ipairs(GROUPS) do
		table.insert(kids, ui.label({ text = string.upper(group[1]), fontSize = 9, fontWeight = "bold", color = "on_surface_variant" }))
		for _, entry in ipairs(group[2]) do
			local id, label, glyph = entry[1], entry[2], entry[3]
			local on = P.state.page == id
			local row = {
				ui.glyph({ name = glyph, size = 16, color = on and "primary" or "on_surface_variant" }),
				ui.label({ text = label, fontSize = 13, fontWeight = on and "bold" or "normal", flexGrow = 1, maxLines = 1 }),
			}
			local badge = badgeFor(id)
			if badge then
				table.insert(row, kit.badge(badge))
			end
			table.insert(kids, ui.row({ key = "nav-" .. id, gap = 10, align = "center", paddingH = 12, paddingV = 7, radius = 12, fill = on and "primary/0.16" or "on_surface/0.0", onClick = function()
				go(id)
			end }, row))
		end
	end
	table.insert(kids, ui.spacer({ flexGrow = 1 }))
	table.insert(kids, ui2.note("Boxy is a bx-agents project. Its settings are kept by bx-agents."))
	return ui.column({ width = 240, height = height, gap = 3, padding = 10, fill = "surface_container" }, kids)
end

local function footer(page)
	local count = pendingCount()
	local notice = P.state.notice
	local hint
	local tone = "on_surface_variant"
	local buttons = {}
	if notice ~= nil then
		hint = notice.text
		tone = notice.bad and "error" or "on_surface_variant"
	elseif PAGES[page].saves then
		hint = count == 0 and "No changes" or (count == 1 and "1 change not applied yet" or (count .. " changes not applied yet"))
	else
		hint = "Saved as you go. Boxy picks it up right away."
	end
	if PAGES[page].saves or count > 0 then
		table.insert(buttons, kit.pill("show-file", "file", "Show the file", function()
			scratchOf("advanced").show = true
			go("advanced")
		end))
		if count > 0 then
			table.insert(buttons, kit.pill("revert", "restore", "Revert", function()
				P.state.pending = {}
				P.state.generation += 1
				P.state.notice = nil
				P:render()
			end))
			table.insert(buttons, kit.pill("apply", "check", "Apply and restart Boxy", applyAll, "primary"))
		end
	end
	return kit.footer({ hint = hint, hintColor = tone, buttons = buttons })
end

local function view(self)
	local page = self.state.page
	local module = PAGES[page]
	local height = self.state.height
	local body
	if data[page] ~= nil then
		local ok, nodes = pcall(module.view, context(page))
		if ok then
			body = nodes
		else
			body = { ui2.unavailable({ error = "This page could not be drawn: " .. str(nodes) }) }
		end
	elseif errors[page] then
		body = { ui2.unavailable({ error = errors[page], hint = "Press Refresh to try again." }) }
	else
		body = { ui.column({ gap = 10, align = "center", paddingV = 60 }, {
			ui.glyph({ name = "loader", size = 30, color = "primary" }),
			ui.label({ text = "Loading", fontSize = 13, color = "on_surface_variant" }),
		}) }
	end
	local top = ui.row({ height = HEADER, gap = 8, align = "center", paddingH = 16 }, {
		ui.column({ gap = 2, flexGrow = 1 }, {
			ui.label({ text = module.title, fontSize = 18, fontWeight = "bold" }),
			ui.label({ text = module.subtitle, fontSize = 11, color = "on_surface_variant", maxLines = 1 }),
		}),
		kit.pill("refresh-page", busyPages[page] and "loader" or "refresh", "Refresh", function()
			self.state.notice = nil
			self.state.generation += 1
			load(page, true)
			self:render()
		end),
		ui.button({ key = "close", glyph = "x", variant = "ghost", controlSize = "sm", tooltip = "Close", onClick = function()
			panel.close()
		end }),
	})
	return ui.row({ flexGrow = 1 }, {
		sidebar(height),
		ui.column({ flexGrow = 1, height = height, gap = 0 }, {
			top,
			ui.column({ height = height - HEADER - FOOTER }, { ui.scroll({ key = "scroll-" .. page, flexGrow = 1, gap = 12, padding = 14 }, body) }),
			ui.column({ height = FOOTER, paddingH = 10, paddingV = 6 }, { footer(page) }),
		}),
	})
end

P = framework.panel({
	plugin = "bxos/boxy-settings",
	id = "panel",
	swappable = false,
	state = function()
		return { page = "look", pending = {}, generation = 0, height = HEIGHT, busy = false }
	end,
	open = function(self, opening)
		local _, screen = kit.screenSize()
		-- the window keeps some padding around what it draws, and a scaled interface makes it taller than the screen says
		self.state.height = math.min(HEIGHT - 40, math.floor(screen * 0.8))
		local wanted = str(opening)
		if PAGES[wanted] then
			self.state.page = wanted
		end
		loadedAt = {}
		load(self.state.page, true)
		-- the sidebar's status line comes with the look page
		if self.state.page ~= "look" then
			load("look", false)
		end
	end,
	view = view,
	keys = { Escape = "close" },
})

function onOpen(opening)
	P:open(opening)
end

function onKey(chord, pressed)
	P:key(chord, pressed)
end
