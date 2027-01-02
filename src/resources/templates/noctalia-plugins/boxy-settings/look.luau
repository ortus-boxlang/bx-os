--!nonstrict
-- The Look page: Boxy's picture, name, birthday, colour, holidays, outfit and whether the bar shows it.

local ui2 = require("./ui.luau")
local kit = require("./kit.luau")

local str = kit.str

local COLORS = { "#00ff78", "#4fc3f7", "#b388ff", "#ff7aa2", "#ffb74d", "#ffd54f", "#e0e0e0" }
local HOLIDAY_NAMES = { christmas = "Christmas", halloween = "Halloween", newyear = "New Year", birthday = "Birthday" }

local M = { title = "Look", subtitle = "How Boxy looks and what it is called.", saves = true }

local function has(list, item)
	for _, entry in ipairs(list or {}) do
		if entry == item then
			return true
		end
	end
	return false
end

local function outfitTile(ctx, id, label, current)
	local picture = ((ctx.data.pictures or {}).outfits or {})[id]
	local on = current == id
	local kids = {}
	if picture then
		table.insert(kids, ui.image({ key = "outfit-img-" .. id, path = picture, fit = "contain", width = 56, height = 56 }))
	end
	table.insert(kids, ui.label({ text = label, fontSize = 10, maxLines = 1 }))
	return ui.column({
		key = "outfit-" .. id,
		width = 132,
		gap = 4,
		align = "center",
		paddingV = 8,
		radius = 14,
		fill = on and "primary/0.18" or "on_surface/0.05",
		onClick = function()
			ctx.change("outfit", id, ctx.data.outfit)
		end,
	}, kids)
end

function M.view(ctx)
	local data = ctx.data
	local scratch = ctx.scratch
	local state = scratch.preview or "idle"
	local preview = {}
	local picture = ((data.pictures or {}).states or {})[state]
	if picture then
		table.insert(preview, ui.image({ key = "preview-" .. state, path = picture, fit = "contain", width = 120, height = 120 }))
	end
	table.insert(preview, ui2.segment("state", { { "idle", "Idle" }, { "listening", "Listen" }, { "working", "Work" }, { "speaking", "Speak" } }, state, function(id)
		scratch.preview = id
		ctx.render()
	end))

	local color = ctx.value("color", data.color)
	local colorKids = {
		ui2.row("Colour", "Boxy can follow the theme or keep its own colour.", ui2.segment("color", { { "theme", "Follow theme" }, { "pick", "Pick" } }, color == "theme" and "theme" or "pick", function(id)
			ctx.change("color", id == "theme" and "theme" or COLORS[1], data.color)
		end)),
	}
	if color ~= "theme" then
		local swatches = {}
		for i, hex in ipairs(COLORS) do
			table.insert(swatches, ui.column({
				key = "swatch-" .. i,
				width = 30,
				height = 30,
				radius = 15,
				fill = hex,
				align = "center",
				justify = "center",
				onClick = function()
					ctx.change("color", hex, data.color)
				end,
			}, { color == hex and ui.glyph({ name = "check", size = 16, color = "surface" }) or ui.spacer({}) }))
		end
		table.insert(colorKids, ui.row({ gap = 8 }, swatches))
		table.insert(colorKids, ui2.input(ctx.key("hex"), "Or a hex colour", color, "#00ff78", function(text)
			ctx.change("color", text, data.color)
		end))
	end

	local holidays = ctx.value("holidays", data.holidays or {})
	local chips = {}
	for _, id in ipairs(data.holidayChoices or {}) do
		local on = has(holidays, id)
		table.insert(chips, kit.pill("holiday-" .. id, on and "check" or nil, HOLIDAY_NAMES[id] or id, function()
			local next = {}
			for _, choice in ipairs(data.holidayChoices) do
				if (choice == id and not on) or (choice ~= id and has(holidays, choice)) then
					table.insert(next, choice)
				end
			end
			ctx.change("holidays", next, data.holidays or {})
		end, on and "primary" or "soft"))
	end

	local current = ctx.value("outfit", data.outfit)
	local tiles = { outfitTile(ctx, "auto", "By date", current), outfitTile(ctx, "none", "Nothing", current) }
	for _, outfit in ipairs(data.outfits or {}) do
		table.insert(tiles, outfitTile(ctx, outfit.id, outfit.name, current))
	end

	return {
		kit.card(preview, { gap = 10 }),
		ui2.group("Name", {
			ui2.input(ctx.key("name"), "What Boxy is called", ctx.value("name", data.name), "Boxy", function(text)
				ctx.change("name", text, data.name)
			end),
			ui2.input(ctx.key("birthday"), "Your birthday (month-day)", ctx.value("birthday", data.birthday), "07-21", function(text)
				ctx.change("birthday", text, data.birthday)
			end),
		}),
		ui2.group("Colour and holidays", { colorKids[1], colorKids[2] or ui.spacer({}), colorKids[3] or ui.spacer({}), ui.row({ gap = 6 }, chips) }),
		ui2.group("Outfit", kit.grid({ items = tiles, columns = 5, gap = 8 })),
		ui2.group("Bar", {
			ui2.switch("icon", "Show Boxy in the bar", "Click the icon to open the Boxy menu.", data.iconShown, function(on)
				ctx.run({ "boxy", "icon", on and "show" or "hide" }, on and "Boxy is on the bar" or "Boxy is hidden from the bar")
			end),
		}),
	}
end

return M
