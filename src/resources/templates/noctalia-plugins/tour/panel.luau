--!nonstrict
-- The BxOS tour (COMMAND-CONTRACT 13.91): seven pages, each a drawn picture of what it shows, a few lines and Show me, then the end card.
-- The same tour runs on the live USB and on an installed BxOS. Show me does what the page's key does: it opens the Noctalia panel
-- (Boxy, Security center, System, Control Center) or runs the launcher key's command. A panel whose plugin is not on this computer (the
-- live USB has only a few) shows a line in place of Show me. When it opens it reads `bxos tour status --json` (the saved page) and
-- `bxos live status --json` (which end card), and the open request `bxos tour open` wrote ($XDG_RUNTIME_DIR/bxos/tour-open.json):
--   { step, end, demo, at }   step 0 is the saved page; end opens the end card; a demo saves nothing and Show me does nothing
--   (except { show = true }, which the CI run uses to press Show me on the launcher page: Noctalia shows one panel at a time, so the
--   launcher takes the card's place until `tour open --cycle` opens the card again at the next page), and the panel follows the file
--   every second.
-- Next and Back save the page (`bxos tour step N`); Skip and Finish run `bxos tour done`. The key style chip on page 1 runs
-- `bxos keys style traditional|mac --yes`.
local framework = require("./framework.luau")
local kit = require("./kit.luau")

local str = kit.str

local STEPS = 7

-- The pages: glyph, title, text, and Show me: { panel, arg, needs } opens a Noctalia panel (needs: the plugin folder it lives in),
-- { sh } runs a shell line like the key does; nil: no Show me (page 1, and the terminal, which has no command of its own).
local PAGES = {
	{
		glyph = "device-desktop",
		title = "The desktop",
		text = "The bar at the top shows your workspaces, the clock and Wi-Fi, sound and power. Windows tile on their own. Pick how your keys work:",
	},
	{
		glyph = "search",
		title = "The launcher",
		text = "Press Super+Space and type. It finds apps, files, settings and BxOS commands, and installs new apps too. Super+Alt+Space opens the BxOS menu by section.",
		show = { sh = 'PATH="$HOME/.local/bin:$PATH"; bxos runner launch || noctalia msg panel-toggle launcher' },
	},
	{
		glyph = "sparkles",
		title = "Boxy, your AI",
		text = "Press Super+Alt+B to ask Boxy, or Super+Period for a full chat. Boxy asks before it runs anything. Hold Super+Comma, speak and let go to dictate.",
		show = { panel = "bxos/launcher:boxy", arg = "boxy", needs = "launcher" },
	},
	{
		glyph = "shield",
		title = "Security center",
		text = "The shield on the bar, or Super+Alt+S, opens it: firewall, app guard, encryption and privacy, with a Fix button for anything that needs you.",
		show = { panel = "bxos/security:panel", needs = "security" },
	},
	{
		glyph = "terminal",
		title = "Developer tools",
		text = "Press Super+Enter for the terminal. BoxLang, Java and Git are ready, and the Develop section of the menu sets up more.",
	},
	{
		glyph = "refresh",
		title = "Updates and rollback",
		text = "System, Updates updates everything in one step, and takes a snapshot first. If something breaks, roll back, or start an older snapshot from the boot menu.",
		liveText = "On the live USB, updates start once BxOS is installed.",
		show = { panel = "bxos/system:panel", needs = "system" },
	},
	{
		glyph = "adjustments",
		title = "Control Center and look",
		text = "Super+Alt+C opens Wi-Fi, Bluetooth, sound and power. Pick one of 24 themes, and Super+Shift+B changes the bar. Lost? Super+K shows every shortcut, and the tour is in the launcher.",
		show = { panel = "bxos/quick:panel", needs = "quick" },
	},
}

local P
local rt = nil
local requestAt = nil

-- ---- the drawn pictures: a small sketch of the desktop with the part the page is about lit up ----

local function block(w, h, lit, kids)
	return ui.column({ width = w, height = h, radius = 6, fill = lit and "primary/0.30" or "on_surface/0.08", align = "center", justify = "center" }, kids or {})
end

local function glyphBlock(w, h, name, lit)
	return block(w, h, lit, { ui.glyph({ name = name, size = 16, color = lit and "primary" or "on_surface_variant" }) })
end

-- The bar along the top of the sketch: workspaces, the middle, then the right-hand icons; `lit` names the part to light up.
local function sketchBar(lit)
	return ui.row({ gap = 6, align = "center", padding = 6, radius = 8, fill = lit == "bar" and "primary/0.14" or "on_surface/0.05" }, {
		block(18, 14, lit == "bar"),
		block(18, 14, lit == "bar"),
		block(18, 14, lit == "bar"),
		ui.spacer({ flexGrow = 1 }),
		block(70, 14, lit == "bar"),
		ui.spacer({ flexGrow = 1 }),
		glyphBlock(22, 16, "shield", lit == "shield"),
		glyphBlock(22, 16, "wifi", lit == "bar" or lit == "cc"),
		glyphBlock(22, 16, "volume", lit == "bar" or lit == "cc"),
		glyphBlock(22, 16, "power", lit == "bar"),
	})
end

-- The middle of the sketch for each page.
local function sketchBody(step)
	if step == 1 then
		return ui.row({ gap = 6, flexGrow = 1 }, { block(200, 92, false), ui.column({ gap = 6 }, { block(160, 43, false), block(160, 43, false) }) })
	elseif step == 2 then
		return ui.column({ gap = 6, align = "center", flexGrow = 1 }, {
			ui.row({ gap = 8, align = "center", padding = 8, radius = 8, width = 300, fill = "primary/0.22" }, {
				ui.glyph({ name = "search", size = 14, color = "primary" }),
				ui.label({ text = "Search apps, files, commands", fontSize = 11, color = "on_surface_variant" }),
			}),
			block(300, 14, false), block(300, 14, false), block(300, 14, false),
		})
	elseif step == 3 then
		return ui.column({ gap = 6, align = "center", flexGrow = 1 }, {
			ui.row({ gap = 8, align = "center", padding = 8, radius = 8, width = 320, fill = "primary/0.22" }, {
				ui.glyph({ name = "sparkles", size = 14, color = "primary" }),
				ui.label({ text = "Ask Boxy anything", fontSize = 11, color = "on_surface_variant" }),
			}),
			ui.row({ gap = 6 }, { block(150, 40, false), block(160, 40, false) }),
		})
	elseif step == 4 then
		return ui.row({ gap = 6, flexGrow = 1, justify = "end" }, {
			ui.column({ gap = 6, padding = 8, radius = 8, width = 220, fill = "primary/0.16" }, {
				ui.row({ gap = 6, align = "center" }, { ui.glyph({ name = "shield-check", size = 14, color = "primary" }), ui.label({ text = "Protected", fontSize = 11, color = "primary" }) }),
				block(204, 12, false), block(204, 12, false), block(204, 12, false),
			}),
		})
	elseif step == 5 then
		return ui.column({ gap = 4, padding = 10, radius = 8, flexGrow = 1, fill = "primary/0.12" }, {
			ui.label({ text = "$ boxlang --version", fontSize = 11, color = "primary" }),
			ui.label({ text = "$ java --version", fontSize = 11, color = "on_surface_variant" }),
			ui.label({ text = "$ git status", fontSize = 11, color = "on_surface_variant" }),
		})
	elseif step == 6 then
		return ui.column({ gap = 6, padding = 8, radius = 8, flexGrow = 1, fill = "on_surface/0.05" }, {
			ui.row({ gap = 6, align = "center" }, { ui.glyph({ name = "refresh", size = 14, color = "primary" }), ui.label({ text = "Update BxOS", fontSize = 11, color = "primary" }), ui.spacer({ flexGrow = 1 }), ui.glyph({ name = "history", size = 14, color = "on_surface_variant" }), ui.label({ text = "Roll back", fontSize = 11, color = "on_surface_variant" }) }),
			ui.progress({ value = 0.6 }),
			block(320, 12, false),
		})
	end
	return ui.row({ gap = 6, flexGrow = 1, justify = "end" }, {
		ui.column({ gap = 6, padding = 8, radius = 8, width = 240, fill = "primary/0.16" }, {
			ui.row({ gap = 6 }, { glyphBlock(72, 30, "wifi", true), glyphBlock(72, 30, "bluetooth", false), glyphBlock(72, 30, "volume", false) }),
			ui.row({ gap = 6, align = "center" }, { ui.glyph({ name = "palette", size = 14, color = "primary" }), block(150, 10, false) }),
		}),
	})
end

local LIT = { "bar", "", "", "shield", "", "", "cc" }

local function picture(step)
	return ui.column({ key = "pic-" .. step, gap = 8, padding = 10, radius = 14, height = 160, fill = "on_surface/0.04" }, {
		sketchBar(LIT[step]),
		sketchBody(step),
	})
end

-- ---- actions ----

local function saveStep(n)
	if not P.state.demo then
		P:run({ "tour", "step", tostring(n) })
	end
end

local function go(n)
	n = math.max(1, math.min(STEPS, n))
	P:set({ step = n, finished = false, note = "" })
	saveStep(n)
end

local function finish()
	if not P.state.demo then
		P:run({ "tour", "done" })
	end
	P:set({ finished = true, note = "" })
end

-- Whether Show me can work here: a panel needs its plugin on this computer.
local function canShow(step)
	local what = PAGES[step].show
	if what == nil then
		return false
	end
	if what.needs == nil then
		return true
	end
	return noctalia.fileExists(noctalia.expandPath("~/.local/share/noctalia/plugins/" .. what.needs .. "/plugin.toml"))
end

-- Show me: what the page's key does; the card stays open.
local function showMe(step)
	local what = PAGES[step].show
	if what == nil or P.state.demo or not canShow(step) then
		return
	end
	local argv
	if what.panel ~= nil then
		argv = { "noctalia", "msg", "panel-open", what.panel }
		if what.arg ~= nil then
			table.insert(argv, what.arg)
		end
	else
		argv = { "sh", "-c", what.sh }
	end
	noctalia.runAsync(argv, function(res)
		if res.exitCode ~= nil and res.exitCode ~= 0 then
			P:set({ note = "That did not open (exit " .. tostring(res.exitCode) .. ")." })
		end
	end, 15000)
end

-- The CI demo's Show me: Noctalia's launcher opens in the card's place; the next page's panel-open brings the card back.
local function demoShowLauncher()
	noctalia.runAsync({ "noctalia", "msg", "panel-toggle", "launcher" }, function(_res) end, 10000)
end

local function setKeyStyle(style)
	if P.state.demo then
		P:set({ keyStyle = style })
		return
	end
	P:set({ busy = true, note = "" })
	P:run({ "keys", "style", style, "--yes" }, function(ok, message)
		P.state.busy = false
		if ok then
			P.state.keyStyle = style
		else
			P.state.note = message ~= "" and message or "The key style did not change."
		end
		P:render()
	end, 120000)
end

-- ---- the views ----

local function primary(key, glyph, text, onClick)
	return ui.button({ key = key, glyph = glyph, text = text, variant = "primary", onClick = onClick })
end

local function secondary(key, glyph, text, onClick)
	return ui.button({ key = key, glyph = glyph, text = text, variant = "ghost", onClick = onClick })
end

local function dots(step)
	local out = {}
	for i, p in ipairs(PAGES) do
		local done = i <= step
		table.insert(out, ui.column({
			key = "dot-" .. i,
			width = 28,
			height = 28,
			radius = 8,
			align = "center",
			justify = "center",
			fill = done and "primary/0.16" or "on_surface/0.06",
			onClick = function()
				go(i)
			end,
		}, { ui.glyph({ name = p.glyph, size = 14, color = done and "primary" or "on_surface_variant" }) }))
	end
	return ui.row({ gap = 6, align = "center" }, out)
end

local function keyChips()
	local current = P.state.keyStyle or "traditional"
	local chip = function(id, text)
		return ui.button({ key = "style-" .. id, text = text, variant = current == id and "primary" or "ghost", controlSize = "sm", disabled = P.state.busy, onClick = function()
			setKeyStyle(id)
		end })
	end
	return ui.row({ gap = 8 }, { chip("traditional", "Traditional"), chip("mac", "Mac style (Super+C, Super+V)") })
end

local function pageView(self)
	local step = self.state.step
	local p = PAGES[step]
	local text = p.text
	if self.state.live and p.liveText then
		text = text .. " " .. p.liveText
	end
	local kids = {
		ui.row({ align = "center" }, {
			ui.label({ text = "Tour · " .. step .. " of " .. STEPS, fontSize = 12, color = "on_surface_variant", flexGrow = 1 }),
			ui.button({ key = "skip", text = "Skip tour", variant = "ghost", controlSize = "sm", onClick = finish }),
		}),
		picture(step),
		ui.row({ gap = 12, align = "center" }, {
			ui.column({ width = 40, height = 40, radius = 12, fill = "primary/0.16", align = "center", justify = "center" }, { ui.glyph({ name = p.glyph, size = 22, color = "primary" }) }),
			ui.label({ text = p.title, fontSize = 22, fontWeight = "bold" }),
		}),
		ui.label({ text = text, fontSize = 13, color = "on_surface_variant", wrap = true }),
	}
	if step == 1 then
		table.insert(kids, keyChips())
	end
	local buttons = {}
	if step > 1 then
		table.insert(buttons, secondary("back", "arrow-left", "Back", function()
			go(step - 1)
		end))
	end
	if canShow(step) then
		table.insert(buttons, secondary("show", "player-play", "Show me", function()
			showMe(step)
		end))
	elseif p.show ~= nil then
		table.insert(buttons, ui.label({ text = self.state.live and "Show me works once BxOS is installed" or "Not on this computer", fontSize = 12, color = "on_surface_variant" }))
	end
	if step < STEPS then
		table.insert(buttons, primary("next", "arrow-right", "Next", function()
			go(step + 1)
		end))
	else
		table.insert(buttons, primary("finish", "check", "Finish", finish))
	end
	table.insert(kids, ui.row({ gap = 8, align = "center" }, { dots(step), ui.spacer({ flexGrow = 1 }), ui.row({ gap = 8 }, buttons) }))
	return kids
end

local function endView(self)
	if self.state.live then
		return {
			ui.row({ gap = 12, align = "center" }, {
				ui.column({ width = 44, height = 44, radius = 12, fill = "primary/0.16", align = "center", justify = "center" }, { ui.glyph({ name = "player-play", size = 22, color = "primary" }) }),
				ui.label({ text = "That's BxOS", fontSize = 24, fontWeight = "bold" }),
			}),
			ui.label({ text = "Keep exploring as long as you like: nothing is saved to this computer. When you're ready, install it.", fontSize = 13, color = "on_surface_variant", wrap = true }),
			ui.row({ gap = 8 }, {
				primary("install", "download", "Install BxOS", function()
					if self.state.demo then
						return
					end
					P:run({ "live", "install" }, function(ok, message)
						if ok then
							P:close()
						else
							P:set({ note = message ~= "" and message or "The installer did not open." })
						end
					end, 30000)
				end),
				secondary("explore", "player-play", "Keep exploring", function()
					P:close()
				end),
			}),
		}
	end
	return {
		ui.row({ gap = 12, align = "center" }, {
			ui.column({ width = 44, height = 44, radius = 12, fill = "primary/0.16", align = "center", justify = "center" }, { ui.glyph({ name = "check", size = 22, color = "primary" }) }),
			ui.label({ text = "You're all set", fontSize = 24, fontWeight = "bold" }),
		}),
		ui.label({ text = "Open the tour again any time from the launcher: BxOS Tour.", fontSize = 13, color = "on_surface_variant", wrap = true }),
		ui.row({ gap = 8 }, {
			primary("done", "check", "Done", function()
				P:close()
			end),
			secondary("replay", "refresh", "Replay the tour", function()
				if not self.state.demo then
					P:run({ "tour", "reset" })
				end
				P:set({ step = 1, finished = false, note = "" })
			end),
		}),
	}
end

-- ---- loading ----

local function readRequest()
	if rt == nil then
		return nil
	end
	local req = noctalia.json.decode(noctalia.readFile(rt .. "/bxos/tour-open.json") or "")
	return type(req) == "table" and req or nil
end

-- Follows an open request: its page or the end card; a demo marks the panel so nothing is saved.
local function applyRequest(req)
	requestAt = req.at
	local n = tonumber(req.step) or 0
	P.state.demo = req.demo == true
	if req["end"] == true then
		P.state.finished = true
	elseif n >= 1 and n <= STEPS then
		P.state.step = n
		P.state.finished = false
	end
	-- once per Show me request: the panel reads the file every second, and a second toggle would close the launcher again
	if P.state.demo and req.show == true and not P.state.finished and not P.state.demoShown then
		P.state.demoShown = true
		demoShowLauncher()
	elseif req.show ~= true then
		P.state.demoShown = false
	end
	P:render()
end

local function loadSaved()
	P:fetch({ "tour", "status" }, function(d)
		-- the saved page, unless the request named one; a done tour starts again at page 1
		if not P.state.asked then
			local n = tonumber(d.step) or 1
			P.state.step = (d.done == true) and 1 or math.max(1, math.min(STEPS, n))
		end
	end, { channel = "tour" })
end

local function loadLive()
	P:fetch({ "live", "status" }, function(d)
		P.state.live = d.live == true
	end, { channel = "live" })
end

local function loadStyle()
	P:fetch({ "keys", "style" }, function(d)
		P.state.keyStyle = str(d.style) ~= "" and str(d.style) or "traditional"
	end, { channel = "style" })
end

local function start()
	local req = readRequest()
	if req ~= nil then
		P.state.asked = (tonumber(req.step) or 0) > 0 or req["end"] == true
		applyRequest(req)
	end
	loadLive()
	if not P.state.demo then
		loadSaved()
		loadStyle()
	end
end

P = framework.panel({
	plugin = "bxos/tour",
	id = "panel",
	swappable = false,
	state = function()
		return { step = 1, finished = false, demo = false, demoShown = false, asked = false, live = false, keyStyle = "traditional", busy = false, note = "" }
	end,
	open = function(self)
		if rt ~= nil then
			start()
			return
		end
		noctalia.runAsync({ "sh", "-c", 'printf %s "$XDG_RUNTIME_DIR"' }, function(res)
			local v = noctalia.string.trim(res.stdout or "")
			rt = v ~= "" and v or "/tmp"
			start()
		end, 5000)
	end,
	view = function(self)
		local kids = self.state.finished and endView(self) or pageView(self)
		if self.state.note ~= "" then
			table.insert(kids, ui.label({ text = self.state.note, fontSize = 12, color = "error", wrap = true }))
		end
		-- an explicit width: a panel sized to its content would shrink around the wrapped text
		return ui.column({ gap = 14, padding = 24, width = 680 }, kids)
	end,
	keys = {
		Escape = "close",
		Right = function(self)
			if not self.state.finished then
				if self.state.step < STEPS then
					go(self.state.step + 1)
				else
					finish()
				end
			end
		end,
		Left = function(self)
			if not self.state.finished and self.state.step > 1 then
				go(self.state.step - 1)
			end
		end,
	},
})

function onOpen(context)
	panel.setWantsSecondTicks(true)
	P:open(context)
end

-- Once a second, in a demo: follow the request file, so `bxos tour open --demo --cycle` moves the open card.
function update()
	if not P.state.demo then
		return
	end
	local req = readRequest()
	if req ~= nil and req.at ~= requestAt then
		applyRequest(req)
	end
end

function onKey(chord, pressed)
	P:key(chord, pressed)
end

function onClose()
	panel.setWantsSecondTicks(false)
end
