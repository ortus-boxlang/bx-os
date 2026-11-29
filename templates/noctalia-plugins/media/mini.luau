--!nonstrict
-- BxRig Media, the mini player: a small persistent floating panel at the top right. Opened from the bar widget or with
--   noctalia msg panel-toggle bxrig/media:mini
-- It stays beside other panels and does not close on outside clicks; the X button or Escape closes it. See player.luau.

local player = require("./player.luau")

local P = player.make("mini")

function onOpen(context)
	P:open(context)
end

function onKey(chord, pressed)
	P:key(chord, pressed)
end

function onClose()
	panel.setWantsSecondTicks(false)
end

function update()
	P:tick()
end
