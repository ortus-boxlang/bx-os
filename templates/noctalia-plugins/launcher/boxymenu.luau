--!nonstrict
-- The right click menu of the Boxy icon in the bar: a small list under the icon, items left aligned.
--
--   Mute / Unmute   `bxrig boxy voice off|on` (needs a voice; without one the row is "Set up Boxy voice", which opens the Boxy page)
--   Restart         `bxrig ai agents restart` (the default agent: stop, then start again; the command sends the desktop notice)
--   Open Web Console  `bxrig ai agents open`     Open TUI  the agent's chat in a terminal (`bxrig ai agents chat`)
--   Settings        opens Boxy's settings file (`bxrig boxy config` makes sure it exists)
--   Hide            `bxrig boxy icon hide`; the Boxy icon tile in Quick settings brings it back
-- It reads `boxy --json` and `ai agents --json` once when it opens, never on a timer: the bar icon itself follows the config.

local bxrig = require("./bxrig.luau")

local speech = { configured = false, enabled = false }
local agent = nil -- the default agent: { name, running }, nil when there is none

local function shq(s)
	return "'" .. tostring(s):gsub("'", "'\\''") .. "'"
end

-- Runs a command, closes the menu and, when it fails, says why in a notice (a click is never silent).
local function act(args, timeoutMs)
	bxrig.run(args, function(ok, message)
		if not ok then
			noctalia.notifyError(message ~= "" and message or "bxrig failed")
		end
	end, timeoutMs)
	panel.close()
end

-- One left aligned menu row.
local function row(key, glyph, text, onClick, enabled)
	return ui.button({ key = key, glyph = glyph, text = text, variant = "ghost", controlSize = "md", contentAlign = "start", flexGrow = 1, enabled = enabled ~= false, onClick = onClick })
end

local function voiceRow()
	if not speech.configured then
		return row("voice", "microphone", "Set up Boxy voice", function()
			noctalia.runInTerminal(shq(bxrig.command()) .. " tui boxy")
			panel.close()
		end)
	end
	if speech.enabled then
		return row("voice", "volume-off", "Mute", function()
			act({ "boxy", "voice", "off" })
		end)
	end
	return row("voice", "volume", "Unmute", function()
		act({ "boxy", "voice", "on" })
	end)
end

local function render()
	local haveAgent = agent ~= nil
	panel.render(ui.column({ fill = "surface", gap = 2, paddingH = 6, paddingV = 6 }, {
		voiceRow(),
		row("restart", "refresh", "Restart", function()
			act({ "ai", "agents", "restart" }, 180000)
		end, haveAgent),
		ui.separator({}),
		row("web", "world", "Open Web Console", function()
			act({ "ai", "agents", "open" })
		end, haveAgent and agent.running == true),
		row("tui", "terminal", "Open TUI", function()
			noctalia.runInTerminal(shq(bxrig.command()) .. " ai agents chat")
			panel.close()
		end, haveAgent),
		ui.separator({}),
		row("settings", "settings", "Settings", function()
			bxrig.json({ "boxy", "config", "--json" }, function(d, err)
				if type(d) == "table" and type(d.file) == "string" then
					noctalia.openPath(d.file)
				else
					noctalia.notifyError(err or "could not open Boxy's settings")
				end
			end)
			panel.close()
		end),
		row("hide", "eye-off", "Hide", function()
			act({ "boxy", "icon", "hide" })
		end),
	}))
end

function onOpen(_context)
	render()
	bxrig.json({ "boxy", "--json" }, function(d)
		if type(d) == "table" and type(d.voice) == "table" then
			speech.configured = d.voice.configured == true
			speech.enabled = d.voice.enabled == true
			render()
		end
	end)
	bxrig.json({ "ai", "agents", "--json" }, function(d)
		agent = nil
		if type(d) == "table" and type(d.agents) == "table" then
			for _, a in ipairs(d.agents) do
				if type(a) == "table" and (a.name == d.default or (agent == nil and (d.default or "") == "")) then
					agent = { name = a.name, running = a.running == true }
				end
			end
		end
		render()
	end)
end
