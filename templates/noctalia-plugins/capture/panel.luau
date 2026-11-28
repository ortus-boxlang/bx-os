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
	noctalia.runAsync(argv)
end

local function loadSettings()
	P:fetch({ "screenshot", "settings" }, function(data)
		P.state.copy = data.copy == true
		P.state.save = data.save == true
		P.state.edit = data.edit == true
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

-- One big action button.
local function tile(key, glyph, label, onClick, variant)
	return ui.button({
		key = key,
		glyph = glyph,
		text = label,
		variant = variant or "secondary",
		contentAlign = "center",
		flexGrow = 1,
		onClick = onClick,
	})
end

local function section(title)
	return ui.row({ paddingH = 4 }, {
		ui.label({ text = title, fontSize = 11, fontWeight = "bold", color = "on_surface_variant" }),
	})
end

-- A switch row: icon, title with a hint, toggle.
local function switchRow(key, glyph, title, hint, checked, name)
	return ui.row({ key = key, align = "center", gap = 10, paddingH = 4 }, {
		ui.glyph({ name = glyph, size = 18, color = checked and "primary" or "on_surface_variant" }),
		ui.column({ flexGrow = 1, gap = 1 }, {
			ui.label({ text = title, fontSize = 13 }),
			ui.label({ text = hint, fontSize = 10, color = "on_surface_variant", maxLines = 1 }),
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
		ui.row({ width = 64, align = "center" }, {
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
	return ui.row({ align = "center", gap = 4, paddingH = 4 }, chips)
end

local function view(self)
	local s = self.state
	local body = {}

	local header = {
		ui.glyph({ name = "camera", size = 22, color = "primary" }),
		ui.label({ text = "Capture", fontSize = 18, fontWeight = "bold", flexGrow = 1 }),
	}
	for _, b in ipairs(bxrig.windowButtons({ plugin = "bxrig/capture", panel = "panel", tui = nil })) do
		table.insert(header, b)
	end
	table.insert(header, ui.button({ glyph = "close", variant = "ghost", controlSize = "sm", onClick = "onCloseClicked" }))
	table.insert(body, ui.row({ align = "center", gap = 8, paddingH = 4 }, header))

	table.insert(body, section("SCREENSHOT"))
	table.insert(body, ui.row({ gap = 8 }, {
		tile("shot-screen", "device-desktop", "Screen", function()
			capture({ "screenshot", "screen" })
		end),
		tile("shot-region", "crop", "Region", function()
			capture({ "screenshot", "region" })
		end),
		tile("shot-window", "app-window", "Window", function()
			capture({ "screenshot", "window" })
		end),
	}))

	table.insert(body, section("READ FROM THE SCREEN"))
	table.insert(body, ui.row({ gap = 8 }, {
		tile("read-text", "text-recognition", "Text", function()
			capture({ "screenshot", "ocr" })
		end),
		tile("read-qr", "qrcode", "QR code", function()
			capture({ "screenshot", "qr" })
		end),
		tile("read-color", "color-picker", "Color", function()
			capture({ "screenshot", "color" })
		end),
	}))

	table.insert(body, section("AFTER A SCREENSHOT"))
	table.insert(body, switchRow("sw-copy", "clipboard", "Copy to the clipboard", "Paste it anywhere right away", s.copy, "copy"))
	table.insert(body, switchRow("sw-save", "device-floppy", "Save a file", s.dir ~= "" and s.dir or "Pictures/Screenshots", s.save, "save"))
	table.insert(body, switchRow("sw-edit", "pencil", "Edit first", "Arrows, text, blur and more before it is copied", s.edit, "edit"))

	table.insert(body, section("RECORD"))
	if s.recording then
		table.insert(body, tile("rec-stop", "player-stop", "Stop recording", function()
			capture({ "record", "stop" })
		end, "primary"))
	else
		table.insert(body, chipRow("area", "Area", AREAS, s.area, "area"))
		table.insert(body, chipRow("sound", "Sound", SOUNDS, s.sound, "sound"))
		table.insert(body, chipRow("cam", "Webcam", CAMS, s.cam, "cam"))
		table.insert(body, tile("rec-start", "player-record", "Start recording", function()
			capture(recordArgs(s))
		end, "primary"))
	end

	if s.error ~= nil then
		table.insert(body, ui.label({ text = s.error, fontSize = 11, color = "error", maxLines = 3 }))
	end
	return ui.column({ flexGrow = 1, gap = 10, padding = 14 }, body)
end

P = framework.panel({
	plugin = "bxrig/capture",
	id = "panel",
	state = function()
		return {
			copy = true,
			save = true,
			edit = false,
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
