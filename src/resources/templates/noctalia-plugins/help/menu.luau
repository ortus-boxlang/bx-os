--!nonstrict
-- The start button's right click menu (COMMAND-CONTRACT 13.94, mockup board 15): a small list near the click, items left aligned.
--
--   About BxOS            the Help and About panel (bxos/help:panel)
--   Help and support      the same panel
--   Take the tour         `bxos tour open`
--   Keyboard shortcuts    the shortcuts browser (Super+K)
--   Check for updates     `bxos update check --notify` (the answer comes as a notice)
--   Report a problem      `bxos about report --open` (the report is saved and a new GitHub issue opens)
--   Star on GitHub        the BxOS repository
--   Lock, Log out, Restart, Power off   `bxos system lock|logout|reboot|shutdown --yes`
-- The left click on the start button is unchanged.

local bxos = require("./bxos.luau")

local GITHUB = "https://github.com/ortus-boxlang/bx-os"

-- Runs a command, closes the menu and, when it fails, says why in a notice (a click is never silent).
local function act(args, timeoutMs)
	bxos.run(args, function(ok, message)
		if not ok then
			noctalia.notifyError(message ~= "" and message or "bxos failed")
		end
	end, timeoutMs)
	panel.close()
end

local function openPanel()
	noctalia.runAsync({ "noctalia", "msg", "panel-open", "bxos/help:panel" }, function(_res) end, 10000)
	panel.close()
end

-- One left aligned menu row.
local function row(key, glyph, text, onClick)
	return ui.button({ key = key, glyph = glyph, text = text, variant = "ghost", controlSize = "md", contentAlign = "start", flexGrow = 1, onClick = onClick })
end

local function render()
	panel.render(ui.column({ fill = "surface", gap = 2, paddingH = 6, paddingV = 6, width = 248 }, {
		row("about", "info-circle", "About BxOS", openPanel),
		ui.separator({}),
		row("help", "help", "Help and support", openPanel),
		row("tour", "player-play", "Take the tour", function()
			act({ "tour", "open" })
		end),
		row("keys", "keyboard", "Keyboard shortcuts", function()
			noctalia.runAsync({ "sh", "-c", 'PATH="$HOME/.local/bin:$PATH"; noctalia msg panel-toggle bxos/launcher:keys || bxos keys sheet' }, function(_res) end, 15000)
			panel.close()
		end),
		row("updates", "refresh", "Check for updates", function()
			-- exit 10 means an update is waiting: the notice says so, so the exit code is not an error here
			bxos.run({ "update", "check", "--notify" })
			panel.close()
		end),
		row("report", "bug", "Report a problem", function()
			bxos.run({ "about", "report", "--open" }, function(ok, message)
				if ok then
					noctalia.notify("Report saved", message ~= "" and message or "Attach it to the new GitHub issue.")
				else
					noctalia.notifyError(message ~= "" and message or "The report was not saved")
				end
			end, 120000)
			panel.close()
		end),
		row("star", "star", "Star on GitHub", function()
			noctalia.runAsync({ "xdg-open", GITHUB }, function(_res) end, 10000)
			panel.close()
		end),
		ui.separator({}),
		row("lock", "lock", "Lock", function()
			act({ "system", "lock" })
		end),
		row("logout", "logout", "Log out", function()
			act({ "system", "logout", "--yes" })
		end),
		row("reboot", "refresh-dot", "Restart", function()
			act({ "system", "reboot", "--yes" })
		end),
		row("shutdown", "power", "Power off", function()
			act({ "system", "shutdown", "--yes" })
		end),
	}))
end

function onOpen(_context)
	render()
end
