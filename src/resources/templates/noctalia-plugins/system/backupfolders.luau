--!nonstrict
-- Choosing which of your folders and files are saved (`bxos backup data folders`, `tick` and `untick`): a list with ticks that opens folder by folder.
-- A ticked folder is saved with everything in it, also what you add later. Each tick is kept at once. A second page has the names that are skipped
-- everywhere (`bxos backup data exclude`).

local kit = require("./kit.luau")
local parts = require("./backupparts.luau")

local M = {}

local str = kit.str
local redraw = function() end
local leave = function() end

local folder = "" -- the one that is open, under your home folder
local isFiles = false -- the loose files of the home folder instead of its folders
local isHidden = false
local search = ""
local searchKey = 0
local data = nil
local isMeasured = false
local savedSize = -1
local free = -1
local problem = nil
local isAdding = false
local added = ""
local addedKey = 0
local isSkipPage = false
local skipped = nil -- the names that are skipped everywhere
local work = kit.sequence()

local function read(isQuiet)
	local mine = work.next()
	if not isQuiet then
		data = nil
	end
	isMeasured = false
	local args = { "backup", "data", "folders" }
	if folder ~= "" then
		table.insert(args, folder)
	end
	if isHidden then
		table.insert(args, "--hidden")
	end
	if isFiles and folder == "" then
		table.insert(args, "--files")
	end
	if search ~= "" then
		table.insert(args, "--search=" .. search)
	end
	redraw()
	parts.ask(args, function(answer, why)
		if not work.isCurrent(mine) then
			return
		end
		if answer == nil or answer.ok ~= true then
			problem = parts.sentence(why or "the folder could not be read")
			data = data or { entries = {} }
			redraw()
			return
		end
		data = answer.data
		problem = nil
		redraw()
		-- measuring can take a while, so the names are there first
		local sized = table.clone(args)
		table.insert(sized, "--sizes")
		parts.ask(sized, function(measured)
			if not work.isCurrent(mine) then
				return
			end
			isMeasured = true
			if measured ~= nil and measured.ok == true then
				data = measured.data
				savedSize = parts.number(data.saved_size)
				free = parts.number(data.free)
			end
			redraw()
		end)
	end)
end

local function open(path)
	folder = path
	isFiles = false
	search = ""
	searchKey += 1
	read()
end

local function choose(path, isOn)
	parts.ask({ "backup", "data", isOn and "tick" or "untick", path }, function(answer, why)
		if answer == nil or answer.ok ~= true then
			problem = parts.sentence(why or "that did not work")
			redraw()
			return
		end
		isAdding = false
		read(true)
	end)
end

-- Reads or changes the names that are skipped everywhere. action: list, add or remove.
local function skip(action, name)
	local args = { "backup", "data", "exclude", action }
	if name ~= nil then
		table.insert(args, name)
	end
	parts.ask(args, function(answer, why)
		if answer == nil or answer.ok ~= true then
			problem = parts.sentence(why or "that did not work")
		else
			skipped = parts.list(answer.data.exclude)
			problem = nil
			added = ""
			addedKey += 1
		end
		redraw()
	end)
end

local function entryRow(entry)
	local isFolder = entry.type == "folder"
	local glyph = entry.label == "SSH keys" and "key" or isFolder and "folder" or "file"
	local right = entry.skipped and "always skipped" or parts.size(entry.size)
	if right == "" and not isMeasured then
		right = "..."
	end
	local kids = {
		ui.row({ key = "tick-" .. entry.path, paddingH = 2, paddingV = 2, tooltip = entry.state == "all" and "Saved. Click to leave it out" or "Click to save it", onClick = not entry.skipped and function()
			choose(entry.path, entry.state ~= "all")
		end or nil }, { parts.tickBox(entry.state) }),
		ui.glyph({ name = glyph, size = 18, color = "secondary" }),
		ui.label({ text = str(entry.label), fontSize = 13, flexGrow = 1, maxLines = 1, color = entry.skipped and "on_surface_variant" or "on_surface" }),
		ui.label({ text = (entry.state == "some" and "a part of it  ·  " or "") .. right, fontSize = 12, color = "on_surface_variant", maxLines = 1 }),
	}
	if isFolder then
		table.insert(kids, ui.glyph({ name = "chevron-right", size = 16, color = "on_surface_variant" }))
	end
	return ui.row({ key = "entry-" .. entry.path, align = "center", gap = 11, paddingH = 12, paddingV = 7, radius = 10, fill = entry.state == "some" and "secondary/0.10" or "on_surface/0.03", onClick = isFolder and not entry.skipped and function()
		open(entry.path)
	end or nil }, kids)
end

-- Where you are: Home, Projects, website.
local function crumbs()
	local kids = { ui.button({ key = "crumb-home", text = "Home", glyph = "home", variant = "ghost", controlSize = "sm", onClick = function()
		open("")
	end }) }
	local path = ""
	for name in string.gmatch(folder, "[^/]+") do
		path = path == "" and name or (path .. "/" .. name)
		local target = path
		table.insert(kids, ui.glyph({ name = "chevron-right", size = 14, color = "on_surface_variant" }))
		table.insert(kids, ui.button({ key = "crumb-" .. target, text = name, variant = "ghost", controlSize = "sm", onClick = function()
			open(target)
		end }))
	end
	if isFiles and folder == "" then
		table.insert(kids, ui.glyph({ name = "chevron-right", size = 14, color = "on_surface_variant" }))
		table.insert(kids, ui.label({ text = "Loose files", fontSize = 13 }))
	end
	table.insert(kids, ui.spacer({ flexGrow = 1 }))
	table.insert(kids, ui.input({ key = "folder-search-" .. searchKey, value = search, placeholder = "Search", fontSize = 12, width = 170, onSubmit = function(v)
		search = v or ""
		read(true)
	end, onChange = function(v)
		search = v or ""
		read(true)
	end }))
	return ui.row({ key = "crumbs", align = "center", gap = 2 }, kids)
end

local function looseRow(loose)
	local ticked = parts.number(loose.ticked)
	local state = ticked == 0 and "none" or ticked == parts.number(loose.count) and "all" or "some"
	return ui.row({ key = "entry-loose", align = "center", gap = 11, paddingH = 12, paddingV = 8, radius = 10, fill = "on_surface/0.03", onClick = function()
		isFiles = true
		read()
	end }, {
		parts.tickBox(state),
		ui.glyph({ name = "files", size = 18, color = "secondary" }),
		ui.label({ text = "Loose files in your home folder", fontSize = 13, flexGrow = 1 }),
		ui.label({ text = parts.count(loose.count, "file") .. "  ·  " .. parts.size(loose.size), fontSize = 12, color = "on_surface_variant" }),
		ui.glyph({ name = "chevron-right", size = 16, color = "on_surface_variant" }),
	})
end

local function hiddenRow()
	local count = parts.number(data.hidden_count)
	if count == 0 and not isHidden then
		return nil
	end
	local ticked = parts.number(data.hidden_ticked)
	return kit.toggleRow({ label = "Show hidden folders and files", hint = parts.count(count, "hidden name") .. (ticked > 0 and (", " .. ticked .. " saved") or ", none saved"), checked = isHidden, onChange = function(v)
		isHidden = v
		read(true)
	end })
end

-- Tells this page how to draw the panel again and where to go when you are done.
function M.setup(render, onLeave)
	redraw = render
	leave = onLeave
end

function M.start()
	problem = nil
	isHidden = false
	isAdding = false
	isSkipPage = false
	open("")
end

local function skipBody(items)
	table.insert(items, parts.back("Skipped everywhere", "A folder or file with one of these names is never saved. *.tmp means every name that ends in .tmp.", function()
		isSkipPage = false
		problem = nil
		read()
	end))
	if problem ~= nil then
		table.insert(items, parts.small(problem, "skip-problem", "error"))
	end
	local rows = {}
	for _, name in ipairs(skipped or {}) do
		table.insert(rows, ui.row({ key = "skip-" .. name, align = "center", gap = 10, paddingH = 12, paddingV = 5, radius = 10, fill = "on_surface/0.04" }, {
			ui.label({ text = name, fontSize = 13, flexGrow = 1, maxLines = 1 }),
			ui.button({ key = "skip-remove-" .. name, glyph = "close", variant = "ghost", controlSize = "sm", tooltip = "Save these again", onClick = function()
				skip("remove", name)
			end }),
		}))
	end
	table.insert(items, skipped == nil and parts.small("Reading the names...", "skip-wait") or ui.scroll({ key = "skip-list", flexGrow = 1, gap = 4 }, rows))
	table.insert(items, ui.row({ key = "skip-add", align = "center", gap = 8 }, {
		ui.input({ key = "skip-add-" .. addedKey, value = "", placeholder = "dist", fontSize = 13, flexGrow = 1, onChange = function(v)
			added = v or ""
		end, onSubmit = function()
			skip("add", added)
		end }),
		parts.button("skip-add-yes", "Skip this name", function()
			skip("add", added)
		end, "primary"),
	}))
end

function M.body(items)
	if isSkipPage then
		skipBody(items)
		return
	end
	table.insert(items, parts.back("Which files should we keep?", "Everything inside a ticked folder is saved, also what you add later.", leave))
	if problem ~= nil then
		table.insert(items, parts.note({ text = problem, tone = "error" }, function()
			problem = nil
			redraw()
		end))
	end
	table.insert(items, crumbs())
	if data == nil then
		table.insert(items, parts.small("Reading the folder...", "folders-wait"))
	else
		local rows = {}
		for _, entry in ipairs(parts.list(data.entries)) do
			table.insert(rows, entryRow(entry))
		end
		if folder == "" and not isFiles and search == "" and parts.number(parts.list(data.loose).count) > 0 then
			table.insert(rows, looseRow(data.loose))
		end
		if #rows == 0 then
			table.insert(rows, parts.small(search ~= "" and "Nothing has that name here." or "This folder is empty.", "folders-none"))
		end
		if parts.number(data.total) > #parts.list(data.entries) then
			table.insert(rows, parts.small("The first " .. #parts.list(data.entries) .. " of " .. data.total .. ". Search to find the others.", "folders-more"))
		end
		table.insert(items, ui.scroll({ key = "folders-" .. folder .. (isFiles and "-files" or ""), flexGrow = 1, gap = 4 }, rows))
		local hidden = hiddenRow()
		if hidden ~= nil then
			table.insert(items, hidden)
		end
	end
	if folder == "" and isAdding then
		table.insert(items, ui.row({ key = "folder-add", align = "center", gap = 8 }, {
			ui.input({ key = "folder-add-" .. addedKey, value = "", placeholder = "~/Work/reports", fontSize = 13, flexGrow = 1, focus = true, onChange = function(v)
				added = v or ""
			end, onSubmit = function()
				choose(added, true)
			end }),
			parts.button("folder-add-yes", "Save it too", function()
				choose(added, true)
			end, "primary"),
		}))
	end
	table.insert(items, parts.card({ key = "folders-skipped", glyph = "filter-off", title = "Skipped by itself", sub = "Things that can be made again, such as node_modules and caches", right = {
		parts.button("folders-skipped-change", "Change", function()
			isSkipPage = true
			added = ""
			addedKey += 1
			skip("list")
			redraw()
		end, "ghost"),
	} }))
	local total = savedSize >= 0 and (parts.size(savedSize) .. " to save") or isMeasured and "" or "Measuring..."
	table.insert(items, parts.buttons("folders-buttons", {
		ui.label({ text = total, fontSize = 13, fontWeight = "bold" }),
		ui.label({ text = free >= 0 and (parts.size(free) .. " free in the backup place") or "", fontSize = 12, color = "on_surface_variant" }),
		"",
		parts.button("folders-add", "Add another folder", function()
			isAdding = not isAdding
			added = ""
			addedKey += 1
			if folder ~= "" then
				open("")
			else
				redraw()
			end
		end, "ghost", "plus"),
		parts.button("folders-done", "Done", leave, "primary"),
	}))
end

return M
