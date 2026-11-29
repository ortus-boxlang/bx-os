--!nonstrict
-- BxRig Media player: the one panel behind both the mini player and the big one. `M.make("mini")` or `M.make("big")` returns the panel object;
-- the entry scripts bind the host's globals to it (see mini.luau and panel.luau).
--
-- Data: `bxrig media status --json` every 2 s (and right after an action); between answers the position counts on its own, so the seek bar
-- moves every second. Actions: `bxrig media play-pause|next|previous|seek N|volume N|mute`. Cover art is the file the CLI cached.
-- The seek and volume bars are thin bars made of touching clickable cells (a click picks the spot), so they work with a mouse and need no drag.

local bxrig = require("./bxrig.luau")
local kit = require("./kit.luau")
local framework = require("./framework.luau")

local str = kit.str
local M = {}

local POLL_TICKS = 2
local SEEK_SEGMENTS = 48
local VOLUME_SEGMENTS = 24

local NONE = { player = "", state = "none", title = "", artist = "", album = "", art = "", icon = "", position = 0, length = 0, volume = 0, muted = false, volumeTarget = "player" }

local function clock(total)
	total = math.max(0, math.floor(tonumber(total) or 0))
	return string.format("%d:%02d", math.floor(total / 60), total % 60)
end

-- A round control: a filled circle with a glyph. kind "primary" is the accent circle (play), "soft" a quiet tinted circle, "ghost" only the glyph.
local function circle(key, glyph, size, kind, onClick)
	local fill, color = nil, "on_surface_variant"
	if kind == "primary" then
		fill, color = "primary", "on_primary"
	elseif kind == "soft" then
		fill, color = "on_surface/0.08", "on_surface"
	end
	return ui.column({
		key = key,
		width = size,
		height = size,
		radius = size / 2,
		fill = fill,
		align = "center",
		justify = "center",
		onClick = onClick,
	}, {
		ui.glyph({ name = glyph, size = math.floor(size * 0.5), color = color }),
	})
end

-- A thin continuous bar of `count` touching cells, the first `filled` lit; a click on cell i calls onPick(i). The cells touch, so a click
-- anywhere on the bar picks a spot (a gap between clickable cells would swallow clicks); the two ends are rounded.
local function bar(prefix, count, filled, onPick, enabled)
	local kids = {}
	for i = 1, count do
		local round = (i == 1 or i == count) and 4 or 0
		table.insert(
			kids,
			ui.column({
				key = prefix .. i,
				flexGrow = 1,
				height = 8,
				radius = round,
				fill = i <= filled and "primary" or "on_surface/0.14",
				onClick = enabled and function()
					onPick(i)
				end or nil,
			}, {})
		)
	end
	return ui.row({ height = 8, align = "center", flexGrow = 1 }, kids)
end

-- The source of the sound: the app's icon (or a glyph that stands for it) and its name, quiet, for the top left.
local GLYPHS = { spotify = "brand-spotify", firefox = "brand-firefox", chromium = "brand-chrome", chrome = "brand-chrome", vlc = "brand-vlc", mpv = "player-play" }

local function sourceName(player)
	local base = string.match(str(player), "^[^.]+") or ""
	if base == "" then
		return "Media"
	end
	return string.upper(string.sub(base, 1, 1)) .. string.sub(base, 2)
end

local function sourceChip(d)
	local base = string.lower(string.match(str(d.player), "^[^.]+") or "")
	local mark
	if d.icon ~= "" then
		mark = ui.image({ key = "src-" .. d.icon, path = d.icon, fit = "contain", width = 18, height = 18, radius = 4 })
	else
		mark = ui.glyph({ name = GLYPHS[base] or "music", size = 16, color = "on_surface_variant" })
	end
	return ui.row({ gap = 6, align = "center" }, {
		mark,
		ui.label({ text = sourceName(d.player), fontSize = 12, color = "on_surface_variant", maxLines = 1 }),
	})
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
			icon = str(data.icon),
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

	-- The cover: the picture, or (when no source has one) a quiet tinted plate with the app's icon, or a note.
	local function cover(d, size)
		if d.art ~= "" then
			return ui.image({ key = "art-" .. d.art, path = d.art, fit = "cover", radius = 14, width = size, height = size })
		end
		local mark
		if d.icon ~= "" then
			mark = ui.image({ key = "plate-" .. d.icon, path = d.icon, fit = "contain", width = math.floor(size * 0.5), height = math.floor(size * 0.5), radius = 10 })
		else
			mark = ui.glyph({ name = "music", size = math.floor(size * 0.4), color = "primary" })
		end
		return ui.column({ width = size, height = size, radius = 14, fill = "primary/0.12", align = "center", justify = "center" }, { mark })
	end

	local function controls(d)
		local playing = d.state == "playing"
		return ui.row({ gap = 10, align = "center" }, {
			circle("prev", "player-skip-back-filled", 36, "ghost", function()
				act(args("previous"))
			end),
			circle("pp", playing and "player-pause-filled" or "player-play-filled", 48, "primary", toggle),
			circle("next", "player-skip-forward-filled", 36, "ghost", function()
				act(args("next"))
			end),
		})
	end

	local function volumeRow(d, barWidth)
		local filled = math.floor(d.muted and 0 or (d.volume * VOLUME_SEGMENTS / 100 + 0.5))
		local level = d.muted and "volume-3" or (d.volume < 34 and "volume-2" or "volume")
		return ui.row({ gap = 8, align = "center" }, {
			circle("mute", level, 32, d.muted and "soft" or "ghost", mute),
			ui.row({ width = barWidth, align = "center" }, { bar("vol", VOLUME_SEGMENTS, filled, setVolume, true) }),
			ui.row({ width = 36, justify = "end" }, {
				ui.label({ text = (d.muted and "0" or str(d.volume)) .. "%", fontSize = 11, color = "on_surface_variant" }),
			}),
		})
	end

	-- one quiet pill per running player; the one in control is tinted
	local function playersRow(s)
		local list = s.players or {}
		if #list < 2 then
			return nil
		end
		local chips = {}
		for i, name in ipairs(list) do
			local on = s.player == name or (s.player == "" and i == 1)
			table.insert(
				chips,
				ui.row({
					key = "pl-" .. i,
					gap = 6,
					align = "center",
					paddingH = 12,
					paddingV = 6,
					radius = 14,
					fill = on and "primary/0.18" or "on_surface/0.07",
					onClick = function()
						P.state.player = name
						refresh()
					end,
				}, {
					ui.label({ text = sourceName(name), fontSize = 12, color = on and "primary" or "on_surface_variant" }),
				})
			)
		end
		return ui.row({ gap = 8, align = "center" }, chips)
	end

	local function idle()
		return ui.column({ flexGrow = 1, gap = 8, padding = 20, align = "center", justify = "center" }, {
			ui.glyph({ name = "music", size = 30, color = "on_surface_variant" }),
			ui.label({ text = "Nothing is playing", fontSize = 15, fontWeight = "bold" }),
			ui.label({ text = "Start Spotify, a video in the browser or mpv.", fontSize = 12, color = "on_surface_variant" }),
		})
	end

	-- the window buttons: always at the top right, two quiet round glyphs
	local function windowButtons()
		return ui.row({ gap = 4, align = "center" }, {
			circle("size", big and "arrows-minimize" or "arrows-maximize", 28, "ghost", big and shrink or expand),
			circle("close", "x", 28, "ghost", function()
				panel.close()
			end),
		})
	end

	local function header(d)
		return ui.row({ align = "center" }, { sourceChip(d), ui.spacer({ flexGrow = 1 }), windowButtons() })
	end

	local function times(pos, d)
		return ui.row({ align = "center" }, {
			ui.label({ text = clock(pos), fontSize = 11, color = "on_surface_variant" }),
			ui.spacer({ flexGrow = 1 }),
			ui.label({ text = clock(d.length), fontSize = 11, color = "on_surface_variant" }),
		})
	end

	local function titles(d, source, size, withAlbum)
		local lines = {
			ui.label({ text = d.title, fontSize = size, fontWeight = "bold", maxLines = 1 }),
			ui.label({ text = d.artist ~= "" and d.artist or source, fontSize = size - 3, color = "on_surface_variant", maxLines = 1 }),
		}
		if withAlbum then
			table.insert(lines, ui.label({ text = d.album, fontSize = size - 4, color = "on_surface_variant", maxLines = 1 }))
		end
		return ui.column({ gap = 2, height = (withAlbum and size * 3 or size * 2) + 10 }, lines)
	end

	local function view(self)
		local s = self.state
		local d = s.d
		if d.state == "none" then
			return ui.column({ flexGrow = 1 }, {
				ui.row({ padding = 12, align = "center" }, { ui.spacer({ flexGrow = 1 }), windowButtons() }),
				idle(),
			})
		end
		local pos = position(s)
		local filled = d.length > 0 and math.floor(pos * SEEK_SEGMENTS / d.length + 0.5) or 0
		local source = sourceName(d.player)
		local seek = bar("seek", SEEK_SEGMENTS, filled, seekTo, d.length > 0)
		if big then
			local body = {
				header(d),
				ui.row({ align = "center", justify = "center" }, { cover(d, 240) }),
				titles(d, source, 17, true),
				seek,
				times(pos, d),
				ui.row({ align = "center", justify = "center" }, { controls(d) }),
				volumeRow(d, 300),
			}
			local pl = playersRow(s)
			if pl ~= nil then
				table.insert(body, pl)
			end
			return ui.column({ flexGrow = 1, gap = 12, padding = 16 }, body)
		end
		-- the mini player: the cover on the left, everything else on the right
		return ui.column({ flexGrow = 1, gap = 10, padding = 14 }, {
			ui.row({ gap = 14, align = "start" }, {
				cover(d, 124),
				ui.column({ flexGrow = 1, gap = 6 }, {
					header(d),
					titles(d, source, 15, false),
					ui.row({ align = "center" }, { controls(d) }),
				}),
			}),
			seek,
			times(pos, d),
			volumeRow(d, 220),
		})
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
