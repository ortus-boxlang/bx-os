--!nonstrict
-- BxRig Media, the big player: large cover, title, seek, volume and the list of players. Opened from the mini player's expand button or with
--   noctalia msg panel-toggle bxrig/media:panel
-- It closes on an outside click; the shrink button goes back to the mini player. See player.luau.

local player = require("./player.luau")

local P = player.make("big")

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
