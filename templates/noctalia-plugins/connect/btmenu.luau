--!nonstrict
-- Right click on Bluetooth: a short menu.
local store = require("./store.luau")

local function row(key, glyph, text, onClick, tone)
	return ui.row({ key = key, gap = 10, align = "center", paddingH = 12, paddingV = 9, radius = 12, onClick = function()
		panel.close()
		onClick()
	end }, {
		ui.glyph({ name = glyph, size = 16, color = tone or "on_surface" }),
		ui.label({ text = text, fontSize = 13, color = tone or "on_surface", flexGrow = 1 }),
	})
end

local function openPanel(extra)
	store.set("bt_extra", extra or "")
	noctalia.togglePanel("bxrig/connect:bluetooth")
end

function onOpen(_context)
	store.refreshBt()
	local b = store.bt()
	local on = b.powered == true
	local items = {
		row("t", on and "bluetooth-off" or "bluetooth", on and "Turn Bluetooth off" or "Turn Bluetooth on", function()
			store.act({ "bluetooth", "power", on and "off" or "on" }, { ok = on and "Bluetooth off" or "Bluetooth on", glyph = on and "bluetooth-off" or "bluetooth", refresh = store.refreshBt })
		end),
		row("a", "plus", "Add new device", function()
			store.act({ "bluetooth", "scan", "on" }, { refresh = store.refreshBt })
			store.quiet("bt_scan_until", noctalia.nowMs() + 12000)
			openPanel()
		end),
		row("x", "plug-x", "Disconnect all", function()
			for _, d in ipairs(b.devices or {}) do
				if d.connected == true then
					store.act({ "bluetooth", "disconnect", d.address }, { refresh = store.refreshBt })
				end
			end
			store.toast("Bluetooth devices disconnected", "plug-x")
		end),
		ui.separator({}),
		row("o", "headphones", "Sound output", function() noctalia.togglePanel("bxrig/connect:volume") end),
		row("d", "stethoscope", "Bluetooth diagnostics", function() openPanel("diag") end),
		row("s", "settings", "Bluetooth settings", function() openPanel() end),
	}
	panel.render(ui.column({ gap = 2, paddingH = 8, paddingV = 8, fill = "surface", radius = 20 }, items))
end
