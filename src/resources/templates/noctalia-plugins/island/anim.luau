--!nonstrict
-- Animations drawn from plain nodes and driven by the clock (the card redraws on frame ticks): Boxy, the mascot, and the weather scenes.
local M = {}

-- Boxy, the mascot: bounces, looks around, blinks, and jumps with an open mouth when the timer rings. mood: "idle" | "happy" | "alarm".
function M.boxy(size, mood)
	local t = noctalia.nowMs() / 1000
	local hop = mood == "alarm" and 9 or 3
	local lift = math.floor(math.abs(math.sin(t * (mood == "alarm" and 7 or 2.2))) * hop)
	local blink = (t % 6) > 5.7
	local shift = math.ceil(size * 0.07)
	local look = math.floor(math.sin(t * 0.9) * size * 0.07)
	local eye = math.floor(size * 0.16)
	local eyeH = blink and 2 or eye
	local mouthW = mood == "alarm" and math.floor(size * 0.18) or math.floor(size * (0.30 + 0.08 * math.sin(t * 2.2)))
	local mouthH = mood == "alarm" and math.floor(size * 0.18) or math.max(3, math.floor(size * 0.08))
	local body = ui.column({ width = size, height = size, radius = math.floor(size * 0.3), fill = "primary", align = "center", justify = "center", gap = math.floor(size * 0.12) }, {
		-- the eyes slide sideways with spacer boxes (rows have no padding on one side)
		ui.row({ gap = 0, align = "center" }, {
			ui.box({ width = shift + look, height = 1 }),
			ui.row({ gap = math.floor(size * 0.2) }, {
				ui.box({ width = eye, height = eyeH, radius = 3, fill = "on_primary" }),
				ui.box({ width = eye, height = eyeH, radius = 3, fill = "on_primary" }),
			}),
			ui.box({ width = shift - look, height = 1 }),
		}),
		ui.box({ width = mouthW, height = mouthH, radius = mouthH // 2 + 1, fill = "on_primary" }),
	})
	-- a spacer under the body lifts it by `lift` pixels
	return ui.column({ width = size, height = size + 10, justify = "end" }, { ui.column({ gap = 0 }, { body, ui.box({ width = 1, height = lift }) }) })
end

-- A cloud: two bumps over a rounded base, w wide, tinted by role/alpha.
local function cloud(w, fill, dx)
	local base = math.floor(w * 0.34)
	local b1 = math.floor(w * 0.34)
	local b2 = math.floor(w * 0.46)
	return ui.row({ gap = 0, width = w + 24 }, {
		ui.box({ width = math.max(0, dx), height = 1 }),
		ui.column({ gap = 0 }, {
			ui.row({ align = "end", gap = 0 }, {
				ui.box({ width = math.floor(w * 0.14), height = 1 }),
				ui.box({ width = b1, height = b1, radius = b1 // 2, fill = fill }),
				ui.box({ width = b2, height = b2, radius = b2 // 2, fill = fill }),
			}),
			ui.box({ width = w, height = base, radius = base // 2, fill = fill }),
		}),
	})
end

-- A sun: a pulsing halo around a core. tone "primary" (day) or "tertiary" (night, with a dark crescent shade).
local function sun(d, tone, t)
	local core = math.floor(d * (1 + 0.06 * math.sin(t * 2)))
	local halo = math.floor(d * (1.5 + 0.12 * math.sin(t * 1.6)))
	return ui.column({ width = halo, height = halo, radius = halo // 2, fill = tone .. "/0.16", align = "center", justify = "center" }, {
		ui.column({ width = core, height = core, radius = core // 2, fill = tone, align = "center", justify = "center" }, {
			tone == "tertiary" and ui.box({ width = math.floor(core * 0.5), height = math.floor(core * 0.5), radius = core // 4, fill = "on_tertiary/0.35" }) or ui.spacer({}),
		}),
	})
end

-- A weather scene laid out in zones (no overlap): the sky on top, falling drops or snow in a strip below.
-- cond: "sun" | "night" | "cloud" | "partly" | "rain" | "storm" | "snow". open 0..1 is the entrance: it grows and slides in.
function M.scene(cond, w, h, open)
	local t = noctalia.nowMs() / 1000
	open = open == nil and 1 or math.max(0, math.min(1, open))
	local e = 1 - (1 - open) * (1 - open) * (1 - open)
	local flash = cond == "storm" and (t % 3.2) < 0.18
	local skyH = (cond == "sun" or cond == "night" or cond == "cloud" or cond == "partly") and h or math.floor(h * 0.58)
	local drift = math.floor(math.sin(t * 0.6) * w * 0.07)
	local sky
	if cond == "sun" or cond == "night" then
		sky = ui.column({ width = w, height = skyH, align = "center", justify = "center" }, { sun(math.floor(skyH * 0.46 * (0.5 + 0.5 * e)), cond == "night" and "tertiary" or "primary", t) })
	elseif cond == "partly" then
		sky = ui.row({ width = w, height = skyH, align = "center", justify = "center", gap = 0 }, {
			cloud(math.floor(w * 0.46 * (0.5 + 0.5 * e)), "on_surface/0.85", drift + 8),
			ui.column({ gap = 0 }, { sun(math.floor(skyH * 0.26), "primary", t), ui.box({ width = 1, height = math.floor(skyH * 0.35) }) }),
		})
	else
		sky = ui.column({ width = w, height = skyH, align = "center", justify = "end" }, { cloud(math.floor(w * 0.5 * (0.5 + 0.5 * e)), cond == "storm" and "on_surface/0.5" or "on_surface/0.85", drift) })
	end
	local rows = { sky }
	if cond == "rain" or cond == "storm" or cond == "snow" then
		local stripH = h - skyH
		local cols = {}
		for i = 1, 7 do
			local speed = cond == "snow" and 0.35 or 1.4
			local phase = (t * speed + i * 0.31) % 1
			local top = math.floor(phase * (stripH - 10))
			local sway = cond == "snow" and math.floor(math.sin(t * 2 + i) * 4) or 0
			local node = cond == "snow" and ui.box({ width = 5, height = 5, radius = 3, fill = "on_surface" }) or ui.box({ width = 2, height = 10, radius = 1, fill = "primary" })
			table.insert(cols, ui.column({ flexGrow = 1, height = stripH, gap = 0 }, { ui.box({ width = 1, height = top }), ui.row({ gap = 0 }, { ui.box({ width = math.max(0, 6 + sway), height = 1 }), node }) }))
		end
		table.insert(rows, ui.row({ width = w, height = stripH, paddingH = 10 }, cols))
	end
	local inner = ui.column({ width = w, height = h, radius = 16, fill = flash and "primary/0.20" or nil }, rows)
	if cond == "storm" then
		-- the bolt sits in the strip row beside the drops in the real build; here it flashes under the cloud
		inner = ui.column({ width = w, height = h, radius = 16, fill = flash and "primary/0.20" or nil, align = "center" }, { sky, ui.glyph({ name = "bolt", size = math.floor(h * 0.2), color = flash and "primary" or "primary/0.45" }), rows[2] })
	end
	return inner
end

return M
