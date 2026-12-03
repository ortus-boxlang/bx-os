--!nonstrict
-- BxRig Capture panel (Super+Shift+5): one small panel for everything you capture from the screen. Built on framework.luau and kit.luau.
--   Screenshot   Screen, Region, Window. What happens after is the three switches below (`bxrig screenshot settings`): copy to the clipboard,
--                save a file, open Noctalia's editor first.
--   Read         Text (OCR), QR code and Color are copied to the clipboard.
--   Record       area (screen or a region you drag), sound (none, desktop, mic), webcam corner; Start. The panel closes and the recording
--                runs; open the panel again (or click the bar timer) to stop it.
-- A capture closes the panel first, then starts after a short pause so the panel is not in the picture. Colors are palette roles only.

local bxrig = require("./bxrig.luau")
local kit = require("./kit.luau")
local framework = require("./framework.luau")

local str = kit.str
local P

-- A record option kept from the last time (noctalia.state lives until the shell restarts).
local function remembered(field, fallback)
	local v = noctalia.state.get("capture." .. field)
	if type(v) == "string" and v ~= "" then
		return v
	end
	return fallback
end

local AREAS = { { "screen", "Screen" }, { "region", "Region" } }
local SOUNDS = { { "none", "No sound" }, { "desktop", "Desktop" }, { "mic", "Mic" } }
local CAMS = { { "off", "Off" }, { "bottom-right", "Bottom right" }, { "top-left", "Top left" } }

local function shellQuote(value)
	return "'" .. tostring(value):gsub("'", "'\\''") .. "'"
end

local function reportRecording(action, res)
	if res.exitCode ~= 0 or res.timedOut then
		local message = noctalia.string.trim(res.stderr or res.stdout or "")
		noctalia.notifyError("Recording", message ~= "" and message or "Could not " .. action .. " recording")
	elseif action == "start" then
		noctalia.notify("Recording started", "The red timer is now in the bar")
	end
	-- Stop shows the saved-file card from bxrig itself. A plugin callback is
	-- intentionally not used here because the panel may already be closed.
end

-- The `bxrig record` arguments for the chosen options.
local function recordArgs(s)
	local args = { "record", "start" }
	if s.area == "region" then
		table.insert(args, "--region")
	end
	if s.sound ~= "none" then
		table.insert(args, "--audio=" .. s.sound)
	end
	if s.cam ~= "off" then
		table.insert(args, "--webcam=" .. s.cam)
	end
	return args
end

-- Closes the panel, waits a moment so it is gone from the screen, then runs `bxrig ARGS` detached.
local function capture(args)
	local argv = { "sh", "-c", 'sleep 0.5; exec "$@"', "bxrig-capture", bxrig.command() }
	for _, a in ipairs(args) do
		table.insert(argv, a)
	end
	panel.close()
	local kind = args[2]
	if kind == "color" then
		noctalia.runStream("sleep 0.5; exec " .. shellQuote(bxrig.command()) .. " screenshot color", function() end)
	elseif kind == "ocr" or kind == "qr" then
		noctalia.runAsync({ "noctalia", "msg", "panel-open", "bxrig/capture:progress", kind })
	elseif args[1] == "record" then
		noctalia.runAsync(argv, function(res)
			reportRecording(kind, res)
		end)
	else
		noctalia.runAsync(argv)
	end
end

local function loadSettings()
	P:fetch({ "screenshot", "settings" }, function(data)
		P.state.copy = data.copy == true
		P.state.save = data.save == true
		P.state.edit = data.edit == true
		P.state.card = data.card == true
		P.state.dir = str(data.dir)
	end)
end

-- Changes one switch: the command writes it, then the panel reads it back so the toggle shows what is really set.
local function setSwitch(name, on)
	P:run({ "screenshot", "settings", "--" .. name .. "=" .. (on and "on" or "off") }, function()
		loadSettings()
	end)
end

local function loadRecording()
	P:fetch({ "record", "status" }, function(data)
		P.state.recording = data.recording == true
	end, { channel = "record" })
end

-- One big action tile: the icon over its label on a rounded card.
local function tile(key, glyph, label, onClick, tooltip)
	return ui.column({
		key = key,
		tooltip = tooltip,
		flexGrow = 1,
		align = "center",
		gap = 8,
		paddingH = 8,
		paddingV = 14,
		radius = 14,
		fill = "surface_container",
		onClick = onClick,
	}, {
		ui.glyph({ name = glyph, size = 28, color = "primary" }),
		ui.label({ text = label, fontSize = 13, fontWeight = "semibold", textAlign = "center", maxLines = 1 }),
	})
end

-- A titled block: the small caps title, then its content with room around it.
local function block(title, children)
	local kids = {
		ui.row({ paddingH = 4 }, {
			ui.label({ text = title, fontSize = 11, fontWeight = "bold", color = "on_surface_variant" }),
		}),
	}
	for _, c in ipairs(children) do
		table.insert(kids, c)
	end
	return ui.column({ gap = 10 }, kids)
end

-- A rounded card around rows that belong together.
local function card(children)
	return ui.column({ gap = 14, paddingH = 16, paddingV = 14, radius = 14, fill = "surface_container" }, children)
end

-- A switch row: icon, title with a hint, toggle.
local function switchRow(key, glyph, title, hint, checked, name)
	return ui.row({ key = key, align = "center", gap = 12 }, {
		ui.glyph({ name = glyph, size = 20, color = checked and "primary" or "on_surface_variant" }),
		ui.column({ flexGrow = 1, gap = 2 }, {
			ui.label({ text = title, fontSize = 13, fontWeight = "semibold" }),
			ui.label({ text = hint, fontSize = 11, color = "on_surface_variant", maxLines = 1 }),
		}),
		ui.toggle({
			checked = checked,
			onChange = function(value)
				setSwitch(name, value == true or value == "true")
			end,
		}),
	})
end

-- One row of option chips for the record settings: a label, then the choices, the current one filled.
local function chipRow(key, label, options, current, field)
	local chips = {
		ui.row({ width = 70, align = "center" }, {
			ui.label({ text = label, fontSize = 12, color = "on_surface_variant" }),
		}),
	}
	for _, o in ipairs(options) do
		table.insert(chips, ui.button({
			key = key .. "-" .. o[1],
			text = o[2],
			variant = o[1] == current and "primary" or "ghost",
			controlSize = "sm",
			onClick = function()
				noctalia.state.set("capture." .. field, o[1])
				P:set({ [field] = o[1] })
			end,
		}))
	end
	return ui.row({ align = "center", gap = 6 }, chips)
end

local function view(self)
	local s = self.state
	local body = {}

	local header = {
		ui.glyph({ name = "camera", size = 24, color = "primary" }),
		ui.label({ text = "Capture", fontSize = 19, fontWeight = "bold", flexGrow = 1 }),
	}
	for _, b in ipairs(bxrig.windowButtons({ plugin = "bxrig/capture", panel = "panel", tui = nil })) do
		table.insert(header, b)
	end
	table.insert(header, ui.button({ glyph = "close", variant = "ghost", controlSize = "sm", onClick = "onCloseClicked" }))
	local headerRow = ui.row({ align = "center", gap = 10, paddingV = 2 }, header)

	table.insert(body, block("SCREENSHOT", {
		ui.row({ gap = 10 }, {
			tile("shot-screen", "device-desktop", "Screen", function()
				capture({ "screenshot", "screen" })
			end),
			tile("shot-region", "crop", "Region", function()
				capture({ "screenshot", "region" })
			end),
			tile("shot-window", "app-window", "Window", function()
				capture({ "screenshot", "window" })
			end),
		}),
	}))

	table.insert(body, block("READ FROM THE SCREEN", {
		ui.row({ gap = 10 }, {
			tile("read-text", "text-recognition", "Text / OCR", function()
				capture({ "screenshot", "ocr" })
			end, "Drag over text; copy the recognized words"),
			tile("read-qr", "qrcode", "Scan QR", function()
				capture({ "screenshot", "qr" })
			end, "Drag over a QR code; copy its decoded value"),
			tile("read-color", "color-picker", "Color", function()
				capture({ "screenshot", "color" })
			end, "Click a color; copy its hex value"),
		}),
	}))

	table.insert(body, block("AFTER A SCREENSHOT", {
		card({
			switchRow("sw-copy", "clipboard", "Copy to the clipboard", "Paste it anywhere right away", s.copy, "copy"),
			switchRow("sw-save", "device-floppy", "Save a file", s.dir ~= "" and s.dir or "Pictures/Screenshots", s.save, "save"),
			switchRow("sw-edit", "pencil", "Edit first", "Arrows, text, blur and more before it is copied", s.edit, "edit"),
			switchRow("sw-card", "photo", "Preview card", "A small card with Edit, Folder and Delete after a saved shot", s.card, "card"),
		}),
	}))

	-- The record button stays under the scroll area, so it is always in reach.
	local action
	if s.recording then
		table.insert(body, block("RECORDING", {
			ui.label({ text = "A recording is running. Stop it to save the video.", fontSize = 12, color = "on_surface_variant", maxLines = 2 }),
		}))
		action = ui.button({
			key = "rec-stop",
			glyph = "player-stop",
			text = "Stop recording",
			variant = "primary",
			contentAlign = "center",
			onClick = function()
				capture({ "record", "stop" })
			end,
		})
	else
		table.insert(body, block("RECORD", {
			card({
				chipRow("area", "Area", AREAS, s.area, "area"),
				chipRow("sound", "Sound", SOUNDS, s.sound, "sound"),
				chipRow("cam", "Webcam", CAMS, s.cam, "cam"),
			}),
		}))
		action = ui.button({
			key = "rec-start",
			glyph = "player-record",
			text = "Start recording",
			variant = "primary",
			contentAlign = "center",
			onClick = function()
				capture(recordArgs(s))
			end,
		})
	end

	if s.error ~= nil then
		table.insert(body, ui.label({ text = s.error, fontSize = 11, color = "error", maxLines = 3 }))
	end
	-- The header stays; the rest scrolls when the screen is shorter than the panel.
	return ui.column({ flexGrow = 1, gap = 14, padding = 20 }, {
		headerRow,
		ui.scroll({ flexGrow = 1, gap = 16 }, body),
		action,
	})
end

P = framework.panel({
	plugin = "bxrig/capture",
	id = "panel",
	state = function()
		return {
			copy = true,
			save = true,
			edit = false,
			card = true,
			dir = "",
			area = remembered("area", "screen"),
			sound = remembered("sound", "none"),
			cam = remembered("cam", "off"),
			recording = false,
		}
	end,
	open = function(self)
		loadSettings()
		loadRecording()
	end,
	view = view,
})

-- The host calls these globals by name.
function onOpen(context)
	P:open(context)
end

function onKey(chord, pressed)
	P:key(chord, pressed)
end

function onCloseClicked()
	panel.close()
end
