--!nonstrict
-- BxRig Media player: the one panel behind both the mini player and the big one. `M.make("mini")` or `M.make("big")` returns the panel object;
-- the entry scripts bind the host's globals to it (see mini.luau and panel.luau).
--
-- Data: `bxrig media status --json` every 2 s (and right after an action); between answers the position counts on its own, so the seek bar
-- moves every second. Actions: `bxrig media play-pause|next|previous|seek N|volume N|mute`. Cover art is the file the CLI cached.
-- The seek and volume bars are rows of clickable segments (a click picks the spot), so they work with a mouse and need no drag.

local bxrig = require("./bxrig.luau")
local kit = require("./kit.luau")
local framework = require("./framework.luau")

local str = kit.str
local M = {}

local POLL_TICKS = 2
local SEEK_SEGMENTS = 32
local VOLUME_SEGMENTS = 20

local NONE = { player = "", state = "none", title = "", artist = "", album = "", art = "", position = 0, length = 0, volume = 0, muted = false, volumeTarget = "player" }

local function clock(total)
	total = math.max(0, math.floor(tonumber(total) or 0))
	return string.format("%d:%02d", math.floor(total / 60), total % 60)
end

-- A bar of `count` segments, the first `filled` lit; a click on segment i calls onPick(i). The segments are buttons that touch each other,
-- so a click anywhere on the bar picks a spot (a gap between clickable cells would swallow clicks).
local function segments(prefix, count, filled, onPick, enabled)
	local kids = {}
	for i = 1, count do
		local lit = i <= filled
		table.insert(
			kids,
			ui.button({
				key = prefix .. i,
				text = "",
				variant = lit and "primary" or "outline",
				flexGrow = 1,
				height = 12,
				enabled = enabled,
				onClick = function()
					onPick(i)
				end,
			})
		)
	end
	return ui.row({ gap = 0, height = 12, align = "center", flexGrow = 1 }, kids)
end

function M.make(mode)
	local big = mode == "big"
	local P

	-- The position now: what the CLI said, plus the time since, while it plays.
	local function position(s)
		local d = s.d
		if d.state ~= "playing" then
			return d.position
		end
		local pos = d.position + math.floor((noctalia.nowMs() - s.since) / 1000)
		if d.length > 0 then
			pos = math.min(pos, d.length)
		end
		return pos
	end

	-- A media command: the verb and its arguments, then --player when the big player picked one.
	local function args(...)
		local a = { "media", ... }
		if P.state.player ~= "" then
			table.insert(a, "--player=" .. P.state.player)
		end
		return a
	end

	local function apply(data)
		P.state.d = {
			player = str(data.player),
			state = str(data.state),
			title = str(data.title),
			artist = str(data.artist),
			album = str(data.album),
			art = str(data.art),
			position = tonumber(data.position) or 0,
			length = tonumber(data.length) or 0,
			volume = tonumber(data.volume) or 0,
			muted = data.muted == true,
			volumeTarget = str(data.volumeTarget),
		}
		P.state.since = noctalia.nowMs()
	end

	local function refresh()
		P:fetch(args("status"), apply, { channel = "status", onError = function()
			P.state.d = NONE
		end })
		if big then
			P:fetch({ "media", "players" }, function(data)
				P.state.players = data.players or {}
			end, { channel = "players" })
		end
	end

	-- Runs an action, then asks again so the panel shows what really happened.
	local function act(a)
		P:run(a, function()
			refresh()
		end)
	end

	local function toggle()
		P.state.d.state = P.state.d.state == "playing" and "paused" or "playing"
		P.state.since = noctalia.nowMs()
		P:render()
		act(args("play-pause"))
	end

	local function seekTo(i)
		local d = P.state.d
		if d.length <= 0 then
			return
		end
		local to = math.floor(d.length * i / SEEK_SEGMENTS)
		d.position = to
		P.state.since = noctalia.nowMs()
		P:render()
		act(args("seek", tostring(to)))
	end

	local function setVolume(i)
		local pct = math.floor(100 * i / VOLUME_SEGMENTS)
		P.state.d.volume = pct
		P.state.d.muted = false
		P:render()
		act(args("volume", tostring(pct)))
	end

	local function mute()
		P.state.d.muted = not P.state.d.muted
		P:render()
		act(args("mute", "toggle"))
	end

	local function expand()
		panel.close()
		noctalia.runAsync({ "sh", "-c", "sleep 0.3; exec noctalia msg panel-open bxrig/media:panel" })
	end

	local function shrink()
		noctalia.runAsync({ "noctalia", "msg", "panel-open", "bxrig/media:mini" })
		panel.close()
	end

	local function cover(d, size)
		if d.art ~= "" then
			return ui.image({ key = "art-" .. d.art, path = d.art, fit = "cover", radius = 12, width = size, height = size })
		end
		return ui.column({ width = size, height = size, radius = 12, fill = "primary/0.18", align = "center", justify = "center" }, {
			ui.glyph({ name = "music", size = math.floor(size / 2.5), color = "primary" }),
		})
	end

	local function controls(d)
		local playing = d.state == "playing"
		return ui.row({ gap = 8, align = "center" }, {
			ui.button({ key = "prev", glyph = "player-skip-back", variant = "secondary", controlSize = "md", tooltip = "Previous", onClick = function()
				act(args("previous"))
			end }),
			ui.button({ key = "pp", glyph = playing and "player-pause" or "player-play", variant = "primary", controlSize = "lg", tooltip = playing and "Pause" or "Play", onClick = toggle }),
			ui.button({ key = "next", glyph = "player-skip-forward", variant = "secondary", controlSize = "md", tooltip = "Next", onClick = function()
				act(args("next"))
			end }),
		})
	end

	local function volumeRow(d)
		local filled = math.floor(d.muted and 0 or (d.volume * VOLUME_SEGMENTS / 100 + 0.5))
		return ui.row({ gap = 8, align = "center" }, {
			ui.button({ key = "mute", glyph = d.muted and "volume-3" or "volume", variant = d.muted and "primary" or "ghost", controlSize = "sm", tooltip = d.muted and "Unmute" or "Mute", onClick = mute }),
			segments("vol", VOLUME_SEGMENTS, filled, setVolume, true),
			ui.row({ width = 38, justify = "end" }, {
				ui.label({ text = (d.muted and "0" or str(d.volume)) .. "%", fontSize = 12, color = "on_surface_variant" }),
			}),
		})
	end

	local function playersRow(s)
		local list = s.players or {}
		if #list < 2 then
			return nil
		end
		local chips = {}
		for i, name in ipairs(list) do
			local on = s.player == name or (s.player == "" and i == 1)
			table.insert(chips, ui.button({
				key = "pl-" .. i,
				text = name,
				variant = on and "primary" or "secondary",
				controlSize = "sm",
				onClick = function()
					P.state.player = name
					refresh()
				end,
			}))
		end
		return ui.row({ gap = 6, align = "center" }, chips)
	end

	local function idle()
		return ui.column({ flexGrow = 1, gap = 8, padding = 16, align = "center", justify = "center" }, {
			ui.glyph({ name = "music", size = 30, color = "on_surface_variant" }),
			ui.label({ text = "Nothing is playing", fontSize = 14 }),
			ui.label({ text = "Start Spotify, a video in the browser or mpv.", fontSize = 12, color = "on_surface_variant" }),
		})
	end

	local function view(self)
		local s = self.state
		local d = s.d
		if d.state == "none" then
			return idle()
		end
		local pos = position(s)
		local filled = d.length > 0 and math.floor(pos * SEEK_SEGMENTS / d.length + 0.5) or 0
		local source = d.player ~= "" and d.player or "player"
		local head
		if big then
			head = {
				ui.row({ align = "center", justify = "center" }, { cover(d, 220) }),
				ui.column({ gap = 2 }, {
					ui.label({ text = d.title, fontSize = 17, fontWeight = "bold", maxLines = 1 }),
					ui.label({ text = d.artist ~= "" and d.artist or source, fontSize = 13, color = "on_surface_variant", maxLines = 1 }),
					ui.label({ text = d.album, fontSize = 12, color = "on_surface_variant", maxLines = 1 }),
				}),
			}
		else
			head = {
				ui.row({ gap = 12, align = "center" }, {
					cover(d, 72),
					ui.column({ flexGrow = 1, gap = 2 }, {
						ui.label({ text = d.title, fontSize = 14, fontWeight = "bold", maxLines = 1 }),
						ui.label({ text = d.artist ~= "" and d.artist or source, fontSize = 12, color = "on_surface_variant", maxLines = 1 }),
						ui.label({ text = source, fontSize = 11, color = "on_surface_variant", maxLines = 1 }),
					}),
				}),
			}
		end
		local body = {}
		for _, n in ipairs(head) do
			table.insert(body, n)
		end
		table.insert(body, segments("seek", SEEK_SEGMENTS, filled, seekTo, d.length > 0))
		table.insert(body, ui.row({ align = "center" }, {
			ui.label({ text = clock(pos), fontSize = 11, color = "on_surface_variant" }),
			ui.spacer({ flexGrow = 1 }),
			ui.label({ text = clock(d.length), fontSize = 11, color = "on_surface_variant" }),
		}))
		local sizeBtn = ui.button({
			key = "size",
			glyph = big and "arrows-minimize" or "arrows-maximize",
			variant = "ghost",
			controlSize = "sm",
			tooltip = big and "Mini player" or "Big player",
			onClick = big and shrink or expand,
		})
		local closeBtn = ui.button({ key = "close", glyph = "close", variant = "ghost", controlSize = "sm", tooltip = "Close", onClick = function()
			panel.close()
		end })
		table.insert(body, ui.row({ align = "center", gap = 4 }, {
			ui.spacer({ width = 70 }),
			ui.spacer({ flexGrow = 1 }),
			controls(d),
			ui.spacer({ flexGrow = 1 }),
			sizeBtn,
			closeBtn,
		}))
		table.insert(body, volumeRow(d))
		local pl = playersRow(s)
		if pl ~= nil then
			table.insert(body, pl)
		end
		return ui.column({ flexGrow = 1, gap = 10, padding = 14 }, body)
	end

	P = framework.panel({
		plugin = "bxrig/media",
		id = big and "panel" or "mini",
		swappable = false,
		state = function()
			return { d = NONE, since = 0, ticks = 0, player = "", players = {} }
		end,
		open = function(self)
			refresh()
			panel.setWantsSecondTicks(true)
		end,
		view = view,
		keys = {
			Escape = "close",
			space = function()
				toggle()
			end,
		},
	})
	P.tick = function(self)
		if self.state.d == nil then
			return
		end
		self.state.ticks = self.state.ticks + 1
		if self.state.ticks % POLL_TICKS == 0 then
			refresh()
		else
			self:render()
		end
	end
	return P
end

return M
