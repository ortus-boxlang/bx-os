--!nonstrict
-- BxRig Capture preview card: after a screenshot is taken, a small card in the top right corner shows the picture with Edit, Folder and
-- Delete. It closes itself after a few seconds, and stays while the pointer is on it. Opened with the file as its context:
--   noctalia msg panel-open bxrig/capture:card /path/to/screenshot.png
-- It is a persistent floating panel, so it does not replace the panel you have open and does not take the keyboard.

local bxrig = require("./bxrig.luau")
local kit = require("./kit.luau")
local framework = require("./framework.luau")

local str = kit.str
local SHOW_MS = 7000
local P

local function fileName(path)
	return string.match(path, "([^/]+)$") or path
end

local function folderOf(path)
	return string.match(path, "^(.*)/[^/]*$") or "."
end

local function view(self)
	local s = self.state
	local actions = {
		ui.button({ key = "folder", glyph = "folder", text = "Folder", variant = "ghost", controlSize = "sm", tooltip = "Show in the folder", onClick = "onFolder" }),
		ui.button({ key = "delete", glyph = "trash", text = "Delete", variant = "ghost", controlSize = "sm", onClick = "onDelete" }),
		ui.button({ key = "close", glyph = "close", text = "Close", variant = "ghost", controlSize = "sm", onClick = "onCloseClicked" }),
	}
	return ui.column({ flexGrow = 1, gap = 12, padding = 16 }, {
		ui.image({ key = "shot-" .. str(s.path), path = s.path, fit = "contain", radius = 10, width = 308, height = 140 }),
		ui.label({ text = s.note, fontSize = 12, color = "on_surface_variant", maxLines = 1 }),
		ui.button({ key = "edit", glyph = "pencil", text = "Edit", variant = "primary", controlSize = "sm", contentAlign = "center", onClick = "onEdit" }),
		ui.column({ gap = 0, paddingV = 10 }, {
			ui.row({ gap = 10, align = "center", justify = "center", paddingH = 8, paddingV = 8 }, actions),
		}),
	})
end

P = framework.panel({
	plugin = "bxrig/capture",
	id = "card",
	swappable = false,
	state = function()
		return { path = "", note = "" }
	end,
	open = function(self, context)
		local path = noctalia.string.trim(context or "")
		self.state.path = path
		self.state.note = path ~= "" and (fileName(path) .. "  ·  copied") or "No picture"
		self.state.openedMs = noctalia.nowMs()
		panel.setWantsSecondTicks(true)
	end,
	view = view,
})

function onOpen(context)
	P:open(context)
end

function onClose()
	panel.setWantsSecondTicks(false)
end

-- Closes itself after SHOW_MS.
function update()
	local opened = P.state.openedMs
	if opened ~= nil and noctalia.nowMs() - opened >= SHOW_MS then
		panel.close()
	end
end

function onEdit()
	local path = P.state.path
	panel.close()
	if path ~= "" then
		noctalia.runAsync({ "noctalia", "msg", "annotate", path })
	end
end

function onFolder()
	panel.close()
	noctalia.runAsync({ "xdg-open", folderOf(P.state.path) })
end

function onDelete()
	local path = P.state.path
	panel.close()
	if path ~= "" then
		noctalia.runAsync({ "rm", "-f", "--", path })
	end
end

function onCloseClicked()
	panel.close()
end
