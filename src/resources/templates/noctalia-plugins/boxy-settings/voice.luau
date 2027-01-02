--!nonstrict
-- The Voice page: whether Boxy speaks, where the speech is made, how it sounds, and listening.

local ui2 = require("./ui.luau")
local kit = require("./kit.luau")

local str = kit.str

local M = { title = "Voice", subtitle = "Speaking and listening.", saves = true }

function M.view(ctx)
	local data = ctx.data
	local scratch = ctx.scratch
	local localEngine = data.engine == "bx-audio"
	local source = scratch.source or (localEngine and "local" or "server")
	local nodes = {
		ui2.group("Speaking", {
			ui2.switch("speaks", "Boxy speaks its answers", "", data.enabled, function(on)
				ctx.run({ "boxy", "voice", on and "on" or "off" }, on and "Boxy speaks" or "Boxy is quiet")
			end),
			ui2.row("Where the speech is made", "On this computer nothing leaves it. A server sends the text there.", ui2.segment("source", { { "local", "This computer" }, { "server", "A server" } }, source, function(id)
				scratch.source = id
				ctx.render()
			end)),
		}),
	}

	if source == "local" then
		local kids = {}
		if not localEngine then
			table.insert(kids, ui2.note("Local speech downloads the bx-audio voices the first time."))
			table.insert(kids, ui2.button("install", "Turn on local speech", "download", function()
				ctx.run({ "boxy", "voice", "local", "--yes" }, "Local speech is on", 900000)
			end, "primary"))
		else
			local lang = ctx.value("lang", data.lang)
			table.insert(kids, ui2.row("Language", "", ui2.segment("lang", { { "auto", "Automatic" }, { "en", "English" }, { "es", "Spanish" } }, lang, function(id)
				ctx.change("lang", id, data.lang)
			end)))
			-- each language keeps its own voice, and Automatic speaks both
			local languages = lang == "auto" and { "en", "es" } or { lang }
			for _, which in ipairs(languages) do
				local names = (data.choices or {})[which] or {}
				local key = which == "es" and "voiceEs" or "voiceEn"
				local label = #languages == 1 and "VOICE" or (which == "es" and "SPANISH VOICE" or "ENGLISH VOICE")
				if #names > 0 then
					local options = {}
					for _, name in ipairs(names) do
						table.insert(options, { name, name })
					end
					local current = (data.voices or {})[which]
					table.insert(kids, kit.dropdown({
						key = "voice-list-" .. which,
						label = label,
						value = ctx.value(key, current),
						options = options,
						open = scratch.voices == which,
						onToggle = function(open)
							scratch.voices = open and which or nil
							ctx.render()
						end,
						onSelect = function(id)
							ctx.change(key, id, current)
						end,
					}))
				else
					table.insert(kids, ui2.note("bx-audio did not list any voices."))
				end
			end
			if lang ~= "en" then
				table.insert(kids, ui2.row("Spanish accent", "", ui2.segment("accent", { { "latam", "Latin America" }, { "castilian", "Spain" } }, ctx.value("accent", data.accent), function(id)
					ctx.change("accent", id, data.accent)
				end)))
			end
			local speed = tonumber(ctx.value("speed", data.speed)) or 1
			table.insert(kids, ui2.slider("speed", "Speed", speed, 0.5, 2, 0.05, string.format("%.2fx", speed), function(v)
				ctx.change("speed", math.floor(v * 100 + 0.5) / 100, data.speed)
			end))
		end
		table.insert(nodes, ui2.group("Voice", kids))
	else
		local fields = { url = data.url, model = data.model, voice = data.voice, key = data.key }
		local kids = {}
		local labels = { { "url", "Server address", "https://api.openai.com/v1/audio/speech" }, { "model", "Model", "tts-1" }, { "voice", "Voice", "alloy" }, { "key", "Name of the stored key (not the key)", "OPENAI_API_KEY" } }
		for _, field in ipairs(labels) do
			local name = field[1]
			local shown = fields[name]
			table.insert(kids, ui2.input(ctx.key("server-" .. name), field[2], localEngine and scratch["server-" .. name] or ctx.value(name, shown), field[3], function(text)
				if localEngine then
					scratch["server-" .. name] = text
				else
					ctx.change(name, text, shown)
				end
			end))
		end
		if localEngine then
			table.insert(kids, ui2.button("use-server", "Use this server", "world", function()
				-- what the fields show is what is sent, typed just now or saved before
				local args = { "boxy", "voice", "set" }
				local sent = {}
				for _, field in ipairs(labels) do
					local name = field[1]
					local shown = str(scratch["server-" .. name] or ctx.value(name, fields[name]))
					sent[name] = shown
					-- an emptied key name is sent too: it means "no key"
					if shown ~= "" or (name == "key" and str(fields.key) ~= "") then
						table.insert(args, "--" .. name .. "=" .. shown)
					end
				end
				-- without these, switching would turn local speech off for a server that cannot be used
				if str(sent.url) == "" or str(sent.model) == "" then
					ctx.toast("Type the server address and model first.")
					return
				end
				ctx.run(args, "Boxy uses the server")
			end, "primary"))
		end
		table.insert(nodes, ui2.group("Speech server", kids))
	end

	table.insert(nodes, ui2.group("Try it", {
		ui2.input(ctx.key("say"), "", scratch.say or "Hello, I am Boxy.", "Text to speak", function(text)
			scratch.say = text
		end),
		ui2.button("hear", "Hear it", "volume", function()
			ctx.run({ "boxy", "say", scratch.say or "Hello, I am Boxy." }, "Speaking")
		end, "primary"),
		ui2.note("Speaks with the applied settings: apply your changes first."),
	}))

	table.insert(nodes, ui2.group("Listening", {
		ui2.row("Hold to talk", "Hold the key, speak, let go.", ui.label({ text = "Super + Comma", fontSize = 12, fontWeight = "bold" })),
		ui2.row("Voxtype", "Turns your speech into text on this computer.", kit.badge(data.voxtype and "Installed" or "Not installed", data.voxtype and "primary" or "warning")),
	}))
	return nodes
end

return M
