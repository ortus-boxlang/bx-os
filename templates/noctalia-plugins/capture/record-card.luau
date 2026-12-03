--!nonstrict
-- BxRig recording result card: a compact top-right panel with the saved video path and file actions.

local P

local function folderOf(path)
	return string.match(path, "^(.*)/[^/]*$") or "."
end

local function view(self)
	local path = self.state.path
	return ui.column({ flexGrow = 1, gap = 10, padding = 14 }, {
		ui.row({ gap = 10, align = "center" }, {
			ui.glyph({ name = "video", size = 22, color = "primary" }),
			ui.column({ flexGrow = 1, gap = 2 }, {
				ui.label({ text = "Recording saved", fontSize = 16, fontWeight = "bold" }),
				ui.label({ text = path, fontSize = 11, color = "on_surface_variant", maxLines = 2 }),
			}),
		}),
		ui.row({ gap = 6, align = "center", justify = "center" }, {
			ui.button({ key = "open", glyph = "player-play", text = "Open / Edit", variant = "primary", controlSize = "sm", onClick = "onOpenFile" }),
			ui.button({ key = "folder", glyph = "folder", text = "Folder", variant = "ghost", controlSize = "sm", onClick = "onFolder" }),
			ui.button({ key = "delete", glyph = "trash", text = "Delete", variant = "ghost", controlSize = "sm", onClick = "onDelete" }),
			ui.button({ key = "close", glyph = "close", text = "Close", variant = "ghost", controlSize = "sm", onClick = "onClose" }),
		}),
	})
end

P = {
	state = { path = "" },
}

function onOpen(context)
	P.state.path = noctalia.string.trim(context or "")
	panel.render(view(P))
end

function onOpenFile()
	if P.state.path ~= "" then
		panel.close()
		noctalia.runAsync({ "xdg-open", P.state.path })
	end
end

function onFolder()
	if P.state.path ~= "" then
		panel.close()
		noctalia.runAsync({ "xdg-open", folderOf(P.state.path) })
	end
end

function onDelete()
	local path = P.state.path
	panel.close()
	if path ~= "" then
		noctalia.runAsync({ "rm", "-f", "--", path })
	end
end

function onClose()
	panel.close()
end
