--!nonstrict
-- The live system's Welcome card (COMMAND-CONTRACT 13.92): Try BxOS or Install BxOS, with the keyboard and accessibility a click away.
-- Three views in one card: choice (the two big cards), keyboard (`bxos input layouts`) and access (`bxos accessibility`). It reads
-- `bxos live status --json` when it opens. Try BxOS starts the tour (`bxos tour open --unless-done`: only while it is not done) and closes the card; Install BxOS runs
-- `bxos live install`.
local framework = require("./framework.luau")
local kit = require("./kit.luau")

local str = kit.str

local TEXT_SIZES = { 100, 125, 150 }
local POINTER_SIZES = { 24, 32, 48 }
local CONTRASTS = {
	{ id = "off", label = "Off" },
	{ id = "dark", label = "Dark" },
	{ id = "light", label = "Light" },
	{ id = "colorblind", label = "Color safe" },
}

local P

-- The BxOS name with OS in the brand color.
local function brandTitle(prefix, size)
	return ui.row({ gap = 0, align = "center" }, {
		ui.label({ text = prefix .. "Bx", fontSize = size, fontWeight = "bold" }),
		ui.label({ text = "OS", fontSize = size, fontWeight = "bold", color = "primary" }),
	})
end

-- One of the two big choices. opts { key, glyph, tone, title, body, action, onClick, disabled }
local function choiceCard(opts)
	local tone = opts.disabled and "on_surface_variant" or opts.tone
	return ui.column({
		key = opts.key,
		flexGrow = 1,
		gap = 12,
		padding = 22,
		radius = 20,
		fill = opts.disabled and "on_surface/0.04" or (opts.tone .. "/0.10"),
		onClick = (not opts.disabled) and opts.onClick or nil,
	}, {
		ui.column({ width = 52, height = 52, radius = 14, fill = tone .. "/0.16", align = "center", justify = "center" }, {
			ui.glyph({ name = opts.glyph, size = 26, color = tone }),
		}),
		ui.label({ text = opts.title, fontSize = 20, fontWeight = "bold" }),
		ui.label({ text = opts.body, fontSize = 13, color = "on_surface_variant", wrap = true }),
		ui.spacer({ flexGrow = 1 }),
		ui.row({ gap = 6, align = "center" }, {
			ui.label({ text = opts.action, fontSize = 13, fontWeight = "bold", color = tone }),
			ui.glyph({ name = "chevron-right", size = 16, color = tone }),
		}),
	})
end

-- A small footer button. opts { key, glyph, text, onClick }
local function footButton(opts)
	return ui.button({ key = opts.key, glyph = opts.glyph, text = opts.text, variant = "ghost", controlSize = "sm", onClick = opts.onClick })
end

-- A row of choices for one setting: the active one is filled. opts { key, label, glyph, values = { { id, label } }, current, onPick }
local function choiceRow(opts)
	local buttons = {}
	for _, v in ipairs(opts.values) do
		local active = str(v.id) == str(opts.current)
		table.insert(buttons, ui.button({
			key = opts.key .. "-" .. str(v.id),
			text = v.label,
			variant = active and "primary" or "ghost",
			controlSize = "sm",
			onClick = function()
				opts.onPick(v.id)
			end,
		}))
	end
	return ui.row({ align = "center", gap = 8 }, {
		ui.glyph({ name = opts.glyph, size = 18, color = "on_surface_variant" }),
		ui.label({ text = opts.label, fontSize = 13, flexGrow = 1 }),
		ui.row({ gap = 4 }, buttons),
	})
end

local function sizeValues(list, suffix)
	local out = {}
	for _, n in ipairs(list) do
		table.insert(out, { id = n, label = tostring(n) .. suffix })
	end
	return out
end

-- Runs a bxos command, then reloads what the card shows.
local function act(args, after)
	P:set({ busy = true, note = "" })
	P:run(args, function(ok, message)
		P.state.busy = false
		if not ok then
			P.state.note = message ~= "" and message or "That did not work."
		end
		if after then
			after()
		else
			P:render()
		end
	end, 120000)
end

local function loadStatus()
	P:fetch({ "live", "status" }, function(d)
		P.state.status = d
	end, { channel = "status" })
end

local function loadKeyboards()
	P:fetch({ "input", "layouts" }, function(d)
		P.state.keyboards = d.catalog or {}
	end, { channel = "keyboards" })
end

local function loadAccess()
	P:fetch({ "accessibility", "status" }, function(d)
		P.state.access = d
	end, { channel = "access" })
end

local function header()
	return ui.row({ gap = 16, align = "center" }, {
		ui.image({ key = "logo", path = noctalia.expandPath("~/.local/share/bxos/plates/bxos-menu.png"), fit = "contain", width = 56, height = 56 }),
		ui.column({ gap = 4, flexGrow = 1 }, {
			brandTitle("Welcome to ", 26),
			ui.label({ text = "You're running BxOS live from the USB stick. Nothing on this computer has changed.", fontSize = 13, color = "on_surface_variant", wrap = true }),
		}),
	})
end

local function choiceView(self)
	local s = self.state.status or {}
	local running = s.installer_running == true
	local online = s.online == true
	local footer = ui.row({ gap = 8, align = "center" }, {
		footButton({ key = "kb", glyph = "keyboard", text = (s.keyboard and s.keyboard ~= "") and string.upper(s.keyboard) or "Keyboard", onClick = function()
			loadKeyboards()
			P:set({ view = "keyboard" })
		end }),
		footButton({ key = "a11y", glyph = "accessible", text = "Accessibility", onClick = function()
			loadAccess()
			P:set({ view = "access" })
		end }),
		ui.spacer({ flexGrow = 1 }),
		ui.glyph({ name = online and "wifi" or "wifi-off", size = 16, color = online and "primary" or "on_surface_variant" }),
		ui.label({ text = online and "Connected" or "Not connected", fontSize = 12, color = "on_surface_variant" }),
	})
	return {
		header(),
		ui.row({ gap = 16, flexGrow = 1 }, {
			choiceCard({
				key = "try", glyph = "player-play", tone = "secondary", title = "Try BxOS",
				body = "Explore the live desktop first, with a short tour. You can install at any time from the top bar.",
				action = "Start exploring",
				onClick = function()
					P:run({ "tour", "open", "--unless-done" })
					P:close()
				end,
			}),
			choiceCard({
				key = "install", glyph = "download", tone = "primary", title = "Install BxOS",
				body = running and "An install is running. Its window shows how far it is."
					or "Make BxOS this computer's system, on its own or next to Windows or Linux. Your choices are shown before anything changes.",
				action = running and "Installing" or "Open the installer",
				disabled = running,
				onClick = function()
					act({ "live", "install" }, function()
						if P.state.note == "" then
							P:close()
						else
							P:render()
						end
					end)
				end,
			}),
		}),
		ui.separator({}),
		footer,
	}
end

local function keyboardView(self)
	local current = (self.state.status or {}).keyboard or ""
	local rows = {}
	for _, k in ipairs(self.state.keyboards or {}) do
		local id = str(k.id)
		table.insert(rows, kit.listRow({
			key = "kb-" .. id,
			glyph = "keyboard",
			title = str(k.label),
			sub = id,
			active = id == current,
			onClick = function()
				act({ "input", "layouts", id }, function()
					loadStatus()
					P:set({ view = "choice" })
				end)
			end,
		}))
	end
	if #rows == 0 then
		table.insert(rows, ui.label({ text = self.state.loading and "Loading the keyboards..." or "No keyboards to show.", fontSize = 13, color = "on_surface_variant" }))
	end
	return {
		kit.header({ glyph = "keyboard", title = "Keyboard", caption = "the layout for the live system and the installer" }),
		framework.body(360, {}, { ui.column({ gap = 6 }, rows) }),
	}
end

local function accessView(self)
	local a = self.state.access or {}
	local on = function(v)
		return v == true or v == "on"
	end
	local switch = function(verb, value)
		act({ "accessibility", verb, value }, loadAccess)
	end
	return {
		kit.header({ glyph = "accessible", title = "Accessibility", caption = "for the live system; the installer keeps them" }),
		framework.body(360, {}, {
			ui.column({ gap = 12 }, {
				choiceRow({ key = "text", label = "Text size", glyph = "text-size", values = sizeValues(TEXT_SIZES, "%"), current = a.text_size or 100, onPick = function(v)
					switch("text-size", tostring(v))
				end }),
				choiceRow({ key = "contrast", label = "Contrast", glyph = "contrast", values = CONTRASTS, current = a.contrast or "off", onPick = function(v)
					switch("contrast", v)
				end }),
				choiceRow({ key = "pointer", label = "Pointer size", glyph = "pointer", values = sizeValues(POINTER_SIZES, ""), current = a.pointer_size or 24, onPick = function(v)
					switch("pointer-size", tostring(v))
				end }),
				kit.toggleRow({ label = "Zoom", hint = "Super+Alt+8 turns it on and off", checked = on(a.zoom), onChange = function(v)
					switch("zoom", v and "on" or "off")
				end }),
				kit.toggleRow({ label = "Reduce motion", checked = on(a.reduce_motion), onChange = function(v)
					switch("reduce-motion", v and "on" or "off")
				end }),
				kit.toggleRow({ label = "Screen reader", hint = "Orca reads the screen aloud", checked = on(a.screen_reader), onChange = function(v)
					switch("screen-reader", v and "on" or "off")
				end }),
				kit.toggleRow({ label = "On-screen keyboard", checked = on(a.keyboard), onChange = function(v)
					switch("keyboard", v and "on" or "off")
				end }),
			}),
		}),
	}
end

P = framework.panel({
	plugin = "bxos/live",
	id = "welcome",
	swappable = false,
	state = function()
		return { view = "choice", status = nil, keyboards = nil, access = nil, busy = false, note = "" }
	end,
	open = function(self)
		loadStatus()
	end,
	view = function(self)
		local kids
		if self.state.view == "keyboard" then
			kids = keyboardView(self)
		elseif self.state.view == "access" then
			kids = accessView(self)
		else
			kids = choiceView(self)
		end
		if self.state.view ~= "choice" then
			table.insert(kids, ui.row({ gap = 8, align = "center" }, {
				footButton({ key = "back", glyph = "arrow-left", text = "Back", onClick = function()
					P:set({ view = "choice", note = "" })
				end }),
				ui.spacer({ flexGrow = 1 }),
				ui.label({ text = self.state.busy and "Working..." or "", fontSize = 12, color = "on_surface_variant" }),
			}))
		end
		if self.state.note ~= "" then
			table.insert(kids, ui.label({ text = self.state.note, fontSize = 12, color = "error", wrap = true }))
		end
		return ui.column({ flexGrow = 1, gap = 18, padding = 28 }, kids)
	end,
	keys = {
		Escape = function(self)
			if self.state.view ~= "choice" then
				self:set({ view = "choice", note = "" })
			else
				self:close()
			end
		end,
	},
})

function onOpen(context)
	P:open(context)
end

function onKey(chord, pressed)
	P:key(chord, pressed)
end
