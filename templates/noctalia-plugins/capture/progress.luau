--!nonstrict
-- Immediate, indeterminate progress for OCR and QR selection/decoding.
-- The card owns the full command so it remains alive until the result is ready.

local bxrig = require("./bxrig.luau")

local kind = "ocr"
local startedAt = 0
local phase = "select"
local finished = false

local function shellQuote(value)
	return "'" .. tostring(value):gsub("'", "'\\''") .. "'"
end

local function finish()
	if finished then
		return
	end
	finished = true
	panel.close()
end

local function draw()
	local isQr = kind == "qr"
	local waiting = noctalia.nowMs() - startedAt >= 30000
	local heading = isQr and "Reading QR code" or "Reading text"
	local detail = phase == "decode"
		and (isQr and "Decoding the selected region..." or "Recognizing the selected text...")
		or (isQr and "Drag a rectangle around a QR code." or "Drag a rectangle around the text.")
	local pulse = (noctalia.nowMs() - startedAt) % 1600 / 1600
	panel.render(ui.column({ fill = "surface", flexGrow = 1, gap = 12, padding = 16 }, {
		ui.row({ gap = 10, align = "center" }, {
			ui.glyph({ name = isQr and "qrcode" or "text-recognition", size = 24, color = "primary" }),
			ui.column({ flexGrow = 1, gap = 2 }, {
				ui.label({ text = heading, fontSize = 16, fontWeight = "bold" }),
				ui.label({ text = detail, fontSize = 12, color = "on_surface_variant", maxLines = 2 }),
			}),
		}),
		ui.progress({ progress = 0.12 + pulse * 0.76, height = 6, radius = 3, fill = "primary", track = "on_surface/0.12" }),
		ui.label({ text = waiting and "Still working. Keep waiting or press Escape to cancel." or "Release to start. Escape cancels.", fontSize = 11, color = "on_surface_variant", maxLines = 2 }),
	}))
end

function onOpen(context)
	kind = context == "qr" and "qr" or "ocr"
	startedAt = noctalia.nowMs()
	phase = "select"
	finished = false
	panel.setWantsSecondTicks(true)
	draw()
	local command = "sleep 0.5; exec " .. shellQuote(bxrig.command()) .. " screenshot " .. kind
	noctalia.runAsync(command, function(res)
		if res.exitCode ~= 0 or res.timedOut then
			finish()
			return
		end
		finish()
	end)
end

function update()
	if finished then
		return
	end
	if phase == "select" and noctalia.nowMs() - startedAt >= 3500 then
		phase = "decode"
	end
	draw()
end

function onClose()
	panel.setWantsSecondTicks(false)
end
