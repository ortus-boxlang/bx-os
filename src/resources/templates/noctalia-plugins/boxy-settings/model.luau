--!nonstrict
-- The Model page: the profiles on the left, the chosen one on the right, and a form for a new one.

local ui2 = require("./ui.luau")
local kit = require("./kit.luau")

local str = kit.str

local M = { title = "Model and profiles", subtitle = "Which model Boxy thinks with.", saves = true }

local function byId(list, id)
	for _, item in ipairs(list or {}) do
		if item.id == id then
			return item
		end
	end
	return nil
end

local function number(ctx, profile, field, label, setting, min, max, step, fallback)
	local key = "profiles." .. profile.id .. "." .. setting
	local value = ctx.value(key, profile[field])
	local shown = value == "" and "default" or str(value)
	return ui2.slider(key, label, tonumber(value) or fallback, min, max, step, shown, function(v)
		ctx.change(key, math.floor(v * 100 + 0.5) / 100, profile[field])
	end)
end

local function editor(ctx, profile)
	local data = ctx.data
	local scratch = ctx.scratch
	local base = "profiles." .. profile.id .. "."
	local kids = {
		ui2.row(profile.id, str(profile.provider) .. (profile.baseURL ~= "" and ("  " .. profile.baseURL) or ""), profile.usedByBoxy and kit.badge("Boxy uses this", "primary") or nil),
		ui2.input(ctx.key("model-" .. profile.id), "Model", ctx.value(base .. "model", profile.model), "model name", function(text)
			ctx.change(base .. "model", text, profile.model)
		end),
	}
	if profile.baseURLValid == false then
		table.insert(kids, ui2.note("The server address of this profile is not an http address.", "error"))
	end
	if profile.apiKeyEnv ~= "" then
		table.insert(kids, ui2.row("API key " .. profile.apiKeyEnv, profile.keyStored and "Stored in BxOS secrets." or "Not stored yet.", kit.badge(profile.keyStored and "Saved" or "Missing", profile.keyStored and "primary" or "warning")))
		table.insert(kids, ui.row({ gap = 8, align = "end" }, {
			ui2.input(ctx.key("apikey-" .. profile.id), "New key", "", "Paste the key", function(text)
				scratch.apikey = text
			end, true),
			ui2.button("savekey", "Save key", "key", function()
				ctx.act("model.key", profile.apiKeyEnv, {}, { secret = scratch.apikey, done = function()
					scratch.apikey = nil
				end })
			end, "primary"),
		}))
	end
	table.insert(kids, number(ctx, profile, "temperature", "Creativity", "params.temperature", 0, 1, 0.05, 0.5))
	table.insert(kids, number(ctx, profile, "maxTokens", "Longest answer (tokens)", "params.max_tokens", 256, 32000, 256, 4096))
	table.insert(kids, number(ctx, profile, "timeoutSeconds", "Give up after (seconds)", "options.timeout", 10, 600, 10, 60))
	table.insert(kids, ui2.switch("vision", "Send pictures to this model", "Only if the model can see images.", ctx.value(base .. "vision", profile.vision), function(on)
		ctx.change(base .. "vision", on, profile.vision)
	end))
	local buttons = {
		ui2.button("test", "Test this profile", "bolt", function()
			ctx.act("model.test", profile.id, {}, { timeout = 200000, message = "The model answered." })
		end),
	}
	if not profile.usedByBoxy then
		table.insert(buttons, ui2.button("use", "Use for Boxy", "check", function()
			ctx.act("model.use", profile.id)
		end, "primary"))
		table.insert(buttons, ctx.confirm("del-" .. profile.id, "Delete", "trash", function()
			scratch.selected = nil
			ctx.act("model.delete", profile.id)
		end))
	end
	table.insert(kids, ui.row({ gap = 8 }, buttons))
	return kit.card(kids, { flexGrow = 1, gap = 10 })
end

local function addForm(ctx)
	local data = ctx.data
	local scratch = ctx.scratch
	local options = { { "ollama", "Ollama (this computer)" } }
	for _, provider in ipairs(data.providers or {}) do
		table.insert(options, { provider.id, provider.name })
	end
	local chosen = byId(data.providers, scratch.provider)
	return kit.card({
		ui.label({ text = "New profile", fontSize = 14, fontWeight = "bold" }),
		ui2.input(ctx.key("add-name"), "Name", scratch.name, "fast", function(text)
			scratch.name = text
		end),
		kit.dropdown({
			key = "add-provider",
			label = "PROVIDER",
			value = scratch.provider or "choose",
			options = options,
			open = scratch.providers == true,
			onToggle = function(open)
				scratch.providers = open
				ctx.render()
			end,
			onSelect = function(id)
				scratch.provider = id
				ctx.render()
			end,
		}),
		ui2.input(ctx.key("add-model"), "Model", scratch.model, chosen and chosen.model or "model name", function(text)
			scratch.model = text
		end),
		ui2.input(ctx.key("add-url"), "Server address (your own server only)", scratch.url, chosen and chosen.url or "https://", function(text)
			scratch.url = text
		end),
		ui.row({ gap = 8 }, {
			ui2.button("add-save", "Add profile", "plus", function()
				ctx.act("model.add", scratch.name or "", { provider = scratch.provider or "", model = scratch.model or "", url = scratch.url or "" }, { done = function()
					scratch.selected = scratch.name
					scratch.adding = false
				end })
			end, "primary"),
			ui2.button("add-cancel", "Cancel", "x", function()
				scratch.adding = false
				ctx.render()
			end),
		}),
	}, { flexGrow = 1, gap = 10 })
end

function M.view(ctx)
	local data = ctx.data
	if data.available == false then
		return { ui2.unavailable(data) }
	end
	local scratch = ctx.scratch
	local profiles = data.profiles or {}
	local selected = byId(profiles, scratch.selected) or byId(profiles, data.profile) or profiles[1]
	local list = {}
	for _, profile in ipairs(profiles) do
		local on = selected and profile.id == selected.id and not scratch.adding
		table.insert(list, ui.column({
			key = "profile-" .. profile.id,
			gap = 2,
			paddingH = 12,
			paddingV = 8,
			radius = 12,
			fill = on and "primary/0.16" or "on_surface/0.05",
			onClick = function()
				scratch.selected = profile.id
				scratch.adding = false
				ctx.render()
			end,
		}, {
			ui.label({ text = profile.id .. (profile.usedByBoxy and "  (Boxy)" or ""), fontSize = 13, fontWeight = on and "bold" or "normal", maxLines = 1 }),
			ui.label({ text = str(profile.model), fontSize = 10, color = "on_surface_variant", maxLines = 1 }),
		}))
	end
	table.insert(list, ui2.button("add", "Add profile", "plus", function()
		scratch.adding = true
		ctx.render()
	end))
	local right
	if scratch.adding or selected == nil then
		right = addForm(ctx)
	else
		right = editor(ctx, selected)
	end
	return {
		ui.row({ gap = 12, align = "start" }, {
			ui.column({ width = 210, gap = 6 }, list),
			right,
		}),
		ui2.note("A key you paste goes to BxOS secrets, never into Boxy's settings file."),
	}
end

return M
