--!nonstrict
-- BxOS Security center bar widget: a bare shield glyph. shield-lock in primary while a VPN is connected; otherwise shield-check when the
-- security score is 80 or more and shield-half below, in the common bar color. Always shown. A click opens the Security center
-- (bxos/security:panel); a right click opens the quick menu (bxos/security:menu, menu.luau): profiles, Lockdown now, the profile's VPN, scans.
-- The score (`bxos security overview --json`, small by design) is read every 5 minutes and the VPN state (`bxos vpn list --json`, vpn.luau)
-- every minute; while the panel is open it hands both over through noctalia.state.

local vpn = require("./vpn.luau")
local bxos = require("./bxos.luau")

local REFRESH_MS = 60000
local SCORE_MS = 300000

local score = nil -- nil until the first answer
local connected = 0
local summary = "Not connected"
local scoreAt = -SCORE_MS
local loading = false

local function draw()
	local glyph = "shield-check"
	local color = nil
	if connected > 0 then
		glyph = "shield-lock"
		color = "primary"
	elseif score ~= nil and score < 80 then
		glyph = "shield-half"
	end
	barWidget.render(ui.glyph({ name = glyph, color = color }))
	barWidget.setTooltip("Security" .. (score ~= nil and (": score " .. tostring(score) .. " of 100") or "") .. ". VPN: " .. summary)
end

local function refresh()
	if loading then
		return
	end
	loading = true
	vpn.load(function(answer)
		loading = false
		connected = #answer.connected
		summary = vpn.summary(answer.connected)
		draw()
	end, 30000)
	if noctalia.nowMs() - scoreAt >= SCORE_MS then
		scoreAt = noctalia.nowMs()
		bxos.json({ "security", "overview", "--json" }, function(data, err)
			if err == nil and data ~= nil then
				score = tonumber(data.score)
				draw()
			end
		end, 30000)
	end
end

function update()
	refresh()
end

function onClick()
	noctalia.togglePanel("bxos/security:panel")
end

function onRightClick()
	noctalia.togglePanel("bxos/security:menu")
end

-- the open panel reads more often and hands its answers over
noctalia.state.watch("score", function(value)
	if tonumber(value) ~= nil then
		score = tonumber(value)
		draw()
	end
end)
noctalia.state.watch("vpn", function(value)
	if type(value) == "table" then
		connected = tonumber(value.connected) or 0
		summary = tostring(value.summary or summary)
		draw()
	end
end)

noctalia.setUpdateInterval(REFRESH_MS)
draw()
refresh()
