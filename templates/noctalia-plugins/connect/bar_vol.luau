--!nonstrict
-- The volume bar button. Click opens the Volume panel; right click mutes or unmutes (no menu).
local store = require("./store.luau")
local bxrig = require("./bxrig.luau")

local function draw()
	local d = store.defaultOf(store.audio().sinks)
	local muted = d ~= nil and d.muted == true
	local vol = d and tonumber(d.volume) or 0
	local name = (muted or vol == 0) and "volume-off" or (vol < 35 and "volume-2" or "volume")
	barWidget.render(ui.glyph({ name = name, size = 18, color = "on_surface" }))
	barWidget.setTooltip(muted and "Muted (right click to unmute)" or ("Volume " .. vol .. "% (right click to mute)"))
end

noctalia.state.watch("rev", function(_)
	draw()
end)

function update()
	local now = noctalia.nowMs()
	if now - (tonumber(noctalia.state.get("vol_tick")) or 0) >= 3000 then
		noctalia.state.set("vol_tick", now)
		store.refreshAudio()
	end
end

function onClick()
	noctalia.togglePanel("bxrig/connect:volume")
end

function onRightClick()
	local d = store.defaultOf(store.audio().sinks)
	local muted = d ~= nil and d.muted == true
	bxrig.run({ "audio", "mute", "sink", "toggle", "--yes" }, function(_, _)
		store.toast(muted and "Unmuted" or "Muted", muted and "volume" or "volume-off", 3)
		store.refreshAudio()
	end)
end

noctalia.setUpdateInterval(1000)
draw()
