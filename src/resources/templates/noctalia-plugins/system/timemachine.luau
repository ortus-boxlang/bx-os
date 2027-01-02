--!nonstrict
-- BxTimeMachine: a window of its own with every backup of this computer on one line of time. Opened with the button on the Backups tab, or with
--   noctalia msg panel-toggle bxos/system:timemachine
--   time     a day, week, month or year (`bxos backup timeline`): one line for the whole machine, one for the system and one for your files.
--            A dot is a backup; under the lines is what changed since the one before it (`backup machine compare`)
--   inside   one saved day in groups (theme, shortcuts, apps ...): what is different now, and one group back (`backup machine restore --only=`)
--   files    your files of a day like a folder (`backup data files`), and a copy of some of them back (`backup data bring-back`)
--   ask      what going back changes, before it starts
--   going    the steps while it goes back, the result, and the way to undo it (`backup config restore`)
-- Snapshots of the system are only shown: going back to one happens in the boot menu.

local kit = require("./kit.luau")
local parts = require("./backupparts.luau")
local places = require("./backupplaces.luau")

local str = kit.str
local list = parts.list
local number = parts.number

local REFRESH_MS = 60000
local DAY = 86400
local SHOWN = 200
-- apps and system settings need the administrator, so they are offered in a terminal
local WITHOUT_ADMINISTRATOR = "settings,themes,wallpapers,keys,extras,plugins,ai,services"
local LANES = {
	{ id = "machine", label = "Whole machine", glyph = "device-laptop" },
	{ id = "system", label = "System", glyph = "camera" },
	{ id = "files", label = "My files", glyph = "folder" },
}
local ZOOMS = { { "day", "Day" }, { "week", "Week" }, { "month", "Month" }, { "year", "Year" } }

local view = "time"
local zoom = "month"
local earlier = 0 -- how many screens back in time
local closeButton = true

local lanes = nil -- lane id -> its points, the newest first
local errors = {} -- lane id -> why its backups could not be read
local problem = nil
local isLoading = false
local fetchedMs = -REFRESH_MS
local note = nil

local lane = "machine"
local point = nil -- the picked backup
local changes = {} -- backup id -> what changed since the one before it, or false while that is asked
local now = {} -- backup id -> what is different now, or false while that is asked
local group = "" -- the group that is open in "inside"

local trail = {} -- the folders that are open in "files"
local entries = nil
local entriesProblem = nil
local filter = ""
local ticked = {} -- path -> true
local existing = "both"
local isElsewhere = false
local elsewhere = ""

local restoring = nil -- { title, undo, steps, done, ok, why }
local stepsMs = 0
local isAskingSteps = false
local asked = 0 -- the number of the newest question for a folder, so that a late answer is not drawn

local render = function() end

-- ---- time ----

local function dateOf(epoch)
	return os.date("*t", epoch)
end

-- The start of the day, moved by some days. Noon is used on the way, so a day of 23 or 25 hours does not matter.
local function dayStart(epoch, days)
	local d = dateOf(epoch)
	return os.time({ year = d.year, month = d.month, day = d.day + (days or 0), hour = 0, min = 0, sec = 0 })
end

local function monthStart(epoch, months)
	local d = dateOf(epoch)
	return os.time({ year = d.year, month = d.month + (months or 0), day = 1, hour = 0, min = 0, sec = 0 })
end

local function today()
	return math.floor(noctalia.nowMs() / 1000)
end

-- "29 December", and the year when it is not this one
local function dayText(epoch)
	local d = dateOf(epoch)
	return d.day .. os.date(" %B", epoch) .. (d.year ~= dateOf(today()).year and (" " .. d.year) or "")
end

-- "Tuesday 29 December, 03:10"
local function momentText(epoch)
	return os.date("%A ", epoch) .. dayText(epoch) .. os.date(", %H:%M", epoch)
end

-- The starts of the slots on screen, with the end of the last one behind them.
local function slots()
	local starts = {}
	if zoom == "day" then
		local first = dayStart(today(), -earlier)
		for i = 0, 24 do
			table.insert(starts, first + i * 3600)
		end
	elseif zoom == "year" then
		for i = 0, 12 do
			table.insert(starts, monthStart(today(), i - 11 - 12 * earlier))
		end
	else
		local days = zoom == "week" and 7 or 30
		for i = 0, days do
			table.insert(starts, dayStart(today(), i + 1 - days - days * earlier))
		end
	end
	return starts
end

local function slotText(start)
	if zoom == "day" then
		return os.date("%H:%M", start)
	elseif zoom == "year" then
		return os.date("%B", start)
	elseif zoom == "week" then
		return os.date("%a ", start) .. dateOf(start).day
	end
	return dayText(start)
end

-- ---- data ----

local function pointsOf(id)
	return list((lanes or {})[id])
end

-- The backup of the same computer before this one, in the same place: one comparison reads one place.
local function before(one)
	for _, other in ipairs(pointsOf("machine")) do
		if other.epoch < one.epoch and other.host == one.host and other.target == one.target then
			return other
		end
	end
	return nil
end

-- The word that says which place a backup is in.
local function placeOf(one)
	return "--from=" .. str(one.target)
end

local function askChanges(one)
	if changes[one.id] ~= nil then
		return
	end
	local previous = before(one)
	changes[one.id] = false
	local args = { "backup", "machine", "compare" }
	if previous ~= nil then
		table.insert(args, previous.id)
	end
	table.insert(args, one.id)
	table.insert(args, placeOf(one))
	parts.ask(args, function(answer, why)
		if answer ~= nil and answer.ok == true then
			changes[one.id] = { isFirst = previous == nil, groups = list(answer.data.groups) }
		else
			changes[one.id] = { why = parts.sentence(why or "this day could not be read") }
		end
		render()
	end)
end

local function pick(laneId, one)
	lane = laneId
	point = one
	note = nil
	if laneId == "machine" and one ~= nil then
		askChanges(one)
	end
	render()
end

local function fetch()
	if isLoading then
		return
	end
	isLoading = true
	fetchedMs = noctalia.nowMs()
	parts.ask({ "backup", "timeline" }, function(answer, why)
		isLoading = false
		if answer == nil or answer.ok ~= true then
			problem = parts.sentence(why or "the backups could not be read")
			render()
			return
		end
		problem = nil
		lanes = { machine = {}, system = {}, files = {} }
		errors = {}
		for _, row in ipairs(list(answer.data.rows)) do
			if lanes[row.kind] ~= nil then
				if str(row.error) ~= "" then
					errors[row.kind] = str(row.error)
				end
				for _, one in ipairs(list(row.points)) do
					table.insert(lanes[row.kind], one)
				end
			end
		end
		for _, points in pairs(lanes) do
			table.sort(points, function(a, b)
				return a.epoch > b.epoch
			end)
		end
		-- an old backup can be gone after a cleanup
		local isThere = false
		for _, one in ipairs(pointsOf(lane)) do
			isThere = isThere or (point ~= nil and one.id == point.id)
		end
		if not isThere and view == "time" then
			point = nil
			for _, one in ipairs(LANES) do
				if #pointsOf(one.id) > 0 then
					pick(one.id, pointsOf(one.id)[1])
					return
				end
			end
		end
		render()
	end)
end

-- ---- going back ----

local function askSteps()
	if isAskingSteps then
		return
	end
	isAskingSteps = true
	stepsMs = noctalia.nowMs()
	parts.ask({ "backup", "machine" }, function(answer)
		isAskingSteps = false
		local state = answer ~= nil and answer.ok == true and answer.data.restore or nil
		if restoring ~= nil and restoring.isUndo ~= true and state ~= nil and state.known == true and (restoring.id == "" or str(state.id) == restoring.id) then
			restoring.steps = list(state.steps)
			restoring.undo = str(state.undo)
		end
		render()
	end, 20000)
end

local function finishGoing(answer, why)
	restoring = restoring or { id = "", title = "this day", steps = {}, undo = "" }
	restoring.isDone = true
	restoring.ok = answer ~= nil and answer.ok == true
	restoring.why = str(why)
	view = "going"
	changes = {}
	now = {}
	if restoring.isUndo ~= true then
		askSteps()
	end
	fetch()
	render()
end

local function goBack(only, title)
	note = nil
	restoring = { id = point.id, title = title, steps = {}, undo = "" }
	view = "going"
	stepsMs = noctalia.nowMs()
	parts.work("going-back", { "backup", "machine", "restore", point.id, placeOf(point), "--only=" .. only, "--yes" }, finishGoing, "noctalia msg panel-open bxos/system:timemachine")
	render()
end

local function undo()
	local id = restoring.undo
	restoring = { id = id, title = "", steps = {}, undo = "", isUndo = true }
	parts.work("undo", { "backup", "config", "restore", id, "--yes" }, function(answer, why)
		if answer == nil or answer.ok ~= true then
			finishGoing(answer, why)
			return
		end
		-- the files are back; this makes the running desktop read them
		parts.work("refresh", { "refresh", "all", "--yes" }, function()
			finishGoing(answer, why)
		end)
	end)
	render()
end

local function inTerminal(args)
	noctalia.runInTerminal(parts.commandLine(args) .. "; echo; printf 'Done. Press Enter to close. '; read -r _")
	panel.close()
end

-- ---- looking inside ----

local function askNow(one)
	if now[one.id] ~= nil then
		return
	end
	now[one.id] = false
	parts.ask({ "backup", "machine", "compare", one.id, placeOf(one) }, function(answer, why)
		if answer ~= nil and answer.ok == true then
			now[one.id] = { groups = list(answer.data.groups) }
			if group == "" then
				for _, each in ipairs(now[one.id].groups) do
					if #list(each.changes) > 0 then
						group = each.id
						break
					end
				end
			end
		else
			now[one.id] = { groups = {}, why = parts.sentence(why or "this day could not be read") }
		end
		render()
	end)
end

local function openInside()
	view = "inside"
	group = ""
	now[point.id] = nil
	askNow(point)
	render()
end

local function openAsk()
	view = "ask"
	now[point.id] = nil
	askNow(point)
	render()
end

-- ---- files ----

local function baseName(path)
	local name = string.match(path, "([^/]+)/?$") or path
	return name == ".ssh" and "SSH keys" or name
end

local function here()
	return trail[#trail] or ""
end

local function askEntries()
	entriesProblem = nil
	filter = ""
	asked += 1
	local question = asked
	if here() == "" then
		-- the top of a backup is the folders that were chosen
		entries = {}
		for _, path in ipairs(list(point.paths)) do
			table.insert(entries, { path = path, type = "", size = 0, state = "" })
		end
		render()
		return
	end
	entries = nil
	parts.ask({ "backup", "data", "files", point.id, here(), "--target=" .. str(point.target) }, function(answer, why)
		if question ~= asked then
			return
		end
		entries = {}
		if answer ~= nil and answer.ok == true then
			entries = list(answer.data.files)
			table.sort(entries, function(a, b)
				if a.type ~= b.type then
					return a.type == "dir"
				end
				return string.lower(a.path) < string.lower(b.path)
			end)
		else
			entriesProblem = parts.sentence(why or "this folder could not be read")
		end
		render()
	end)
	render()
end

local function openFiles()
	view = "files"
	trail = {}
	ticked = {}
	askEntries()
end

local function tickedPaths()
	local paths = {}
	for path in pairs(ticked) do
		table.insert(paths, path)
	end
	table.sort(paths)
	return paths
end

local function bringBack()
	local args = { "backup", "data", "bring-back", point.id }
	for _, path in ipairs(tickedPaths()) do
		table.insert(args, path)
	end
	table.insert(args, "--existing=" .. existing)
	table.insert(args, "--target=" .. str(point.target))
	if isElsewhere then
		table.insert(args, "--to=" .. elsewhere)
	end
	table.insert(args, "--yes")
	note = nil
	parts.work("bring-back", args, function(answer, why)
		if answer ~= nil and answer.ok == true then
			local d = answer.data
			local words = {}
			for _, one in ipairs({ { d.added, "brought back" }, { d.both, "beside yours, with the date in the name" }, { d.replaced, "replaced" }, { d.skipped, "left alone" }, { d.same, "the same already" } }) do
				if number(one[1]) > 0 then
					table.insert(words, parts.count(one[1], "file") .. " " .. one[2])
				end
			end
			note = { text = #words > 0 and (table.concat(words, ", ") .. ".") or "There was nothing to bring back.", tone = "primary" }
			ticked = {}
			if view == "files" then
				askEntries()
			end
		else
			note = { text = parts.sentence(why or "the files could not be brought back"), tone = "error" }
		end
		render()
	end)
	render()
end

-- ---- the line of time on screen ----

local function axis(starts)
	local count = #starts - 1
	local marks = { starts[1], starts[math.floor(count / 2) + 1], starts[count] }
	local kids = { ui.spacer({ width = 134 }) }
	for i, start in ipairs(marks) do
		if i > 1 then
			table.insert(kids, ui.spacer({ flexGrow = 1 }))
		end
		local text = (i == 3 and earlier == 0 and zoom ~= "day" and zoom ~= "year") and "Today" or slotText(start)
		table.insert(kids, ui.label({ text = text, fontSize = 11, color = "on_surface_variant" }))
	end
	return ui.row({ key = "axis", align = "center" }, kids)
end

local function laneRow(one, starts)
	local cells = {}
	local points = pointsOf(one.id)
	for i = 1, #starts - 1 do
		local found = nil
		local isPicked = false
		local count = 0
		for _, each in ipairs(points) do
			if each.epoch >= starts[i] and each.epoch < starts[i + 1] then
				found = found or each
				count += 1
				if point ~= nil and lane == one.id and each.id == point.id then
					isPicked = true
				end
			end
		end
		local size = isPicked and 18 or 11
		local node = ui.column({ width = 3, height = 3, radius = 1.5, fill = "on_surface/0.16" }, {})
		if found ~= nil then
			node = ui.column({ width = size, height = size, radius = size / 2, fill = isPicked and "primary" or "secondary", border = isPicked and "on_surface" or nil, borderWidth = isPicked and 2 or nil }, {})
		end
		table.insert(cells, ui.column({
			key = one.id .. "-" .. i,
			flexGrow = 1,
			height = 34,
			align = "center",
			justify = "center",
			tooltip = found ~= nil and (slotText(starts[i]) .. (count > 1 and ("  ·  " .. count .. " backups") or "")) or nil,
			onClick = found ~= nil and function()
				pick(one.id, found)
			end or nil,
		}, { node }))
	end
	return ui.row({ key = "lane-" .. one.id, align = "center", gap = 10 }, {
		ui.row({ width = 124, align = "center", gap = 8 }, {
			ui.glyph({ name = one.glyph, size = 17, color = lane == one.id and "primary" or "secondary" }),
			ui.label({ text = one.label, fontSize = 13, maxLines = 1 }),
		}),
		ui.row({ flexGrow = 1, align = "center", paddingH = 4, radius = 10, fill = "on_surface/0.04" }, cells),
	})
end

-- The other backups in the slot of the picked one.
local function others(starts)
	local found = {}
	for i = 1, #starts - 1 do
		if point.epoch >= starts[i] and point.epoch < starts[i + 1] then
			for _, one in ipairs(pointsOf(lane)) do
				if one.epoch >= starts[i] and one.epoch < starts[i + 1] then
					table.insert(found, one)
				end
			end
		end
	end
	if #found < 2 then
		return nil
	end
	local kids = {}
	for i, one in ipairs(found) do
		if i > 7 then
			table.insert(kids, parts.small("and " .. (#found - 7) .. " more", "others-more"))
			break
		end
		local text = os.date(zoom == "year" and "%d %b" or "%H:%M", one.epoch)
		table.insert(kids, parts.button("other-" .. one.id, text, function()
			pick(lane, one)
		end, one.id == point.id and "primary" or "ghost"))
	end
	return ui.row({ key = "others", align = "center", gap = 4 }, kids)
end

-- A change in few words: names of files are for "Look inside".
local function shortly(label, text)
	if string.sub(text, 1, 7) == "Files: " then
		return label .. " changed"
	end
	return label .. ": " .. text
end

-- The same change in full, one file per line.
local function fully(text)
	if string.sub(text, 1, 7) == "Files: " then
		return (string.gsub(string.sub(text, 8), ", ", "\n"))
	end
	return text
end

local function changeLines()
	local found = changes[point.id]
	if not found then
		return { parts.small("Looking at what changed...", "changes-wait") }
	end
	if found.why ~= nil then
		return { parts.line("alert-circle", found.why, "error", "changes-why") }
	end
	local lines = {}
	local more = 0
	for _, each in ipairs(found.groups) do
		if found.isFirst then
			if str(each.has) ~= "" then
				table.insert(lines, parts.line("point", str(each.label) .. ": " .. each.has, nil, "has-" .. each.id))
			end
		else
			for i, text in ipairs(list(each.changes)) do
				if #lines < 6 then
					table.insert(lines, parts.line("point", shortly(str(each.label), text), nil, "change-" .. each.id .. "-" .. i))
				else
					more += 1
				end
			end
		end
	end
	if found.isFirst then
		table.insert(lines, 1, parts.small("The first backup of this computer that is still here.", "changes-first"))
	elseif #lines == 0 then
		table.insert(lines, parts.small("Nothing changed since the backup before it.", "changes-none"))
	end
	if more > 0 then
		table.insert(lines, parts.small("and " .. more .. " more", "changes-more"))
	end
	return lines
end

local function dayCard()
	local below = {}
	local sub = ""
	local glyph = "device-laptop"
	if lane == "machine" then
		sub = "On " .. places.labelOf(str(point.target)) .. "  ·  encrypted  ·  computer " .. str(point.host)
		below = changeLines()
		table.insert(below, parts.buttons("day-buttons", {
			parts.button("day-back", "Go back to this day", openAsk, "primary", "history"),
			parts.button("day-inside", "Look inside", openInside),
		}))
	elseif lane == "files" then
		glyph = "folder"
		sub = "On " .. places.labelOf(str(point.target)) .. "  ·  encrypted  ·  " .. parts.count(#list(point.paths), "folder")
		table.insert(below, parts.buttons("day-buttons", { parts.button("day-open", "Open this day", openFiles, "primary", "folder-open") }))
	else
		glyph = "camera"
		sub = str(point.label)
		table.insert(below, parts.small("To go back to this snapshot, choose it in the menu that shows when the computer starts."))
	end
	return parts.card({ key = "day-card", glyph = glyph, tone = "primary", isOn = true, title = momentText(point.epoch), sub = sub, below = below })
end

local function timeBody(items)
	if lanes == nil then
		table.insert(items, problem ~= nil and parts.line("alert-circle", problem, "error", "problem") or parts.hero("wait", "history", "Reading your backups", "This asks the place they are on."))
		return
	end
	local starts = slots()
	table.insert(items, ui.row({ key = "zoom", align = "center", gap = 8 }, {
		kit.tabRow({ tabs = ZOOMS, current = zoom, onSelect = function(id)
			zoom = id
			earlier = 0
			render()
		end }),
		ui.spacer({ flexGrow = 1 }),
		parts.button("earlier", "Earlier", function()
			earlier += 1
			render()
		end, "ghost", "chevron-left"),
		parts.button("later", "Later", function()
			earlier = math.max(0, earlier - 1)
			render()
		end, "ghost", "chevron-right", earlier > 0),
	}))
	table.insert(items, axis(starts))
	for _, one in ipairs(LANES) do
		table.insert(items, laneRow(one, starts))
		if errors[one.id] ~= nil then
			table.insert(items, parts.small(parts.sentence(errors[one.id]), "error-" .. one.id, "error"))
		end
	end
	if point == nil then
		table.insert(items, parts.hero("empty", "history", "No backups yet", "Set up your first one on the Backups tab of the System panel.", {
			parts.button("empty-open", "Open Backups", function()
				noctalia.runAsync({ "noctalia", "msg", "panel-open", "bxos/system:panel", "backups" })
			end, "primary"),
		}))
		return
	end
	local more = others(starts)
	if more ~= nil then
		table.insert(items, more)
	end
	table.insert(items, dayCard())
end

-- ---- inside a day on screen ----

local function toTime()
	view = "time"
	note = nil
	render()
end

local function needsTerminal(only)
	return only == "apps" or only == "system"
end

local function insideBody(items)
	table.insert(items, parts.back(momentText(point.epoch), "What is different between that day and now", toTime))
	local found = now[point.id]
	if not found then
		table.insert(items, parts.hero("inside-wait", "history", "Looking inside", "Comparing that day with how things are now."))
		return
	end
	if found.why ~= nil then
		table.insert(items, parts.line("alert-circle", found.why, "error", "inside-why"))
		return
	end
	local rows = {}
	local open = nil
	for _, each in ipairs(found.groups) do
		local count = #list(each.changes)
		if each.id == group then
			open = each
		end
		table.insert(rows, ui.row({ key = "group-" .. each.id, align = "center", gap = 10, paddingH = 12, paddingV = 8, radius = 9, fill = each.id == group and "primary/0.14" or nil, onClick = function()
			group = each.id
			render()
		end }, {
			ui.label({ text = str(each.label), fontSize = 13, flexGrow = 1, maxLines = 1 }),
			ui.label({ text = count > 0 and "changed" or str(each.has) ~= "" and each.has or "same", fontSize = 11, color = count > 0 and "tertiary" or "on_surface_variant", maxLines = 1 }),
		}))
	end
	local detail = {}
	if open == nil then
		table.insert(detail, parts.small("Everything is the same as on that day.", "detail-none"))
	else
		local different = list(open.changes)
		table.insert(detail, ui.label({ text = str(open.label), fontSize = 15, fontWeight = "bold" }))
		table.insert(detail, parts.small(#different > 0 and "Different now" or "The same as on that day", "detail-sub"))
		local lines = {}
		for i, text in ipairs(different) do
			table.insert(lines, ui.label({ key = "line-" .. i, text = fully(text), fontSize = 12, maxLines = 12 }))
		end
		if #lines > 0 then
			table.insert(detail, ui.column({ key = "detail-lines", gap = 6, paddingH = 14, paddingV = 11, radius = 10, fill = "on_surface/0.05" }, lines))
			if needsTerminal(open.only) then
				table.insert(detail, parts.small("This needs the administrator, so it runs in a terminal.", "detail-terminal"))
			end
			table.insert(detail, parts.buttons("detail-buttons", { parts.button("detail-back", "Bring this back", function()
				if needsTerminal(open.only) then
					inTerminal({ "backup", "machine", "restore", point.id, placeOf(point), "--only=" .. open.only, "--yes" })
				else
					goBack(open.only, string.lower(str(open.label)) .. " of " .. dayText(point.epoch))
				end
			end, "primary") }))
		end
	end
	table.insert(items, ui.row({ key = "inside", gap = 16, align = "start", flexGrow = 1 }, {
		ui.scroll({ key = "groups", width = 350, height = 430, gap = 2 }, rows),
		ui.scroll({ key = "detail", flexGrow = 1, height = 430, gap = 9 }, detail),
	}))
	table.insert(items, parts.small("Passwords are counted here, never shown.", "inside-foot"))
end

-- ---- files on screen ----

local STATES = { same = "same as now", alike = "looks the same", changed = "changed since", gone = "deleted since" }

local function entryRow(entry)
	local isFile = entry.type == "file"
	local isOn = ticked[entry.path] == true
	local right = isFile and parts.size(entry.size) or ""
	if STATES[entry.state] ~= nil then
		right = right .. (right ~= "" and "  ·  " or "") .. STATES[entry.state]
	end
	local function tick()
		ticked[entry.path] = not isOn and true or nil
		render()
	end
	local function open()
		table.insert(trail, entry.path)
		askEntries()
	end
	return ui.row({ key = "entry-" .. entry.path, align = "center", gap = 10, paddingH = 10, paddingV = 6, radius = 9, fill = isOn and "primary/0.12" or nil }, {
		ui.row({ key = "tick-" .. entry.path, onClick = tick }, { parts.tickBox(isOn and "all" or "none") }),
		ui.row({ key = "name-" .. entry.path, align = "center", gap = 10, flexGrow = 1, onClick = isFile and tick or open }, {
			ui.glyph({ name = isFile and "file" or "folder", size = 18, color = "secondary" }),
			ui.label({ text = baseName(entry.path), fontSize = 13, flexGrow = 1, maxLines = 1 }),
			ui.label({ text = right, fontSize = 11, color = entry.state == "gone" and "tertiary" or "on_surface_variant", maxLines = 1 }),
			ui.glyph({ name = isFile and "point" or "chevron-right", size = 15, color = "on_surface_variant" }),
		}),
	})
end

local function filesBody(items)
	local title = here() == "" and "My files" or baseName(here())
	table.insert(items, parts.back(title, momentText(point.epoch), function()
		if #trail == 0 then
			toTime()
		else
			table.remove(trail)
			askEntries()
		end
	end))
	if entries == nil then
		table.insert(items, parts.small("Reading the folder...", "entries-wait"))
		return
	end
	if entriesProblem ~= nil then
		table.insert(items, parts.line("alert-circle", entriesProblem, "error", "entries-problem"))
		return
	end
	table.insert(items, ui.input({ key = "filter-" .. asked, value = filter, placeholder = "Search in this folder", fontSize = 13, onChange = function(v)
		filter = str(v)
		render()
	end }))
	local rows = {}
	local hidden = 0
	for _, entry in ipairs(entries) do
		if filter == "" or string.find(string.lower(baseName(entry.path)), string.lower(filter), 1, true) then
			if #rows < SHOWN then
				table.insert(rows, entryRow(entry))
			else
				hidden += 1
			end
		end
	end
	if #rows == 0 then
		table.insert(rows, parts.small("Nothing here.", "entries-none"))
	end
	if hidden > 0 then
		table.insert(rows, parts.small("and " .. hidden .. " more. Search to find them.", "entries-more"))
	end
	table.insert(items, ui.scroll({ key = "entries-" .. here(), height = 240, gap = 2 }, rows))
	local function way(id, text, sub)
		return parts.choice("existing-" .. id, text, sub, existing == id, function()
			existing = id
			render()
		end)
	end
	table.insert(items, parts.heading("If a file is already here"))
	table.insert(items, way("both", "Keep both", "the one from the backup gets the date in its name"))
	table.insert(items, way("skip", "Keep mine", "only files that are missing come back"))
	table.insert(items, way("replace", "Replace mine", "yours is overwritten"))
	table.insert(items, ui.row({ key = "elsewhere-row", align = "center", gap = 10 }, {
		ui.label({ text = "Into another folder", fontSize = 13 }),
		kit.toggle({ key = "elsewhere", checked = isElsewhere, onChange = function(v)
			isElsewhere = v == true
			if elsewhere == "" then
				elsewhere = "~/Restored"
			end
			render()
		end }),
		isElsewhere and ui.input({ key = "elsewhere-path", value = elsewhere, fontSize = 13, flexGrow = 1, onChange = function(v)
			elsewhere = str(v)
		end }) or ui.label({ text = "They go where they were", fontSize = 12, color = "on_surface_variant", flexGrow = 1 }),
	}))
	local count = #tickedPaths()
	local isBusy = parts.isWorking("bring-back")
	table.insert(items, parts.buttons("files-buttons", {
		parts.small(count == 0 and "Tick what should come back." or (count .. " ticked"), "files-count"),
		"",
		parts.button("files-back", isBusy and "Bringing back..." or existing == "replace" and "Bring back and replace" or "Bring back a copy", bringBack, "primary", nil, count > 0 and not isBusy and (not isElsewhere or elsewhere ~= "")),
	}))
end

-- ---- going back on screen ----

local function askBody(items)
	table.insert(items, parts.hero("ask-hero", "history", "Go back to " .. dayText(point.epoch) .. "?", "How things are now is saved first."))
	local found = now[point.id]
	if not found then
		table.insert(items, parts.small("Looking at what would change...", "ask-wait"))
	elseif found.why ~= nil then
		table.insert(items, parts.line("alert-circle", found.why, "error", "ask-why"))
	else
		local rows = {}
		local isSame = true
		for _, each in ipairs(found.groups) do
			local texts = {}
			for _, text in ipairs(list(each.changes)) do
				table.insert(texts, string.sub(text, 1, 7) == "Files: " and string.sub(text, 8) or text)
			end
			if #texts > 0 and not needsTerminal(each.only) then
				isSame = false
				table.insert(rows, parts.card({ key = "ask-" .. each.id, glyph = "arrow-back-up", tone = "primary", title = str(each.label), sub = table.concat(texts, "\n") }))
			end
		end
		if isSame then
			table.insert(rows, parts.line("circle-check", "Your settings are the same as on that day.", "primary", "ask-same"))
		end
		table.insert(rows, parts.card({ key = "ask-apps", glyph = "apps", tone = "on_surface_variant", title = "Apps and system settings stay as they are", sub = "New apps are not removed. You can bring apps back under Look inside." }))
		table.insert(items, ui.scroll({ key = "ask-rows", height = 330, gap = 8 }, rows))
	end
	table.insert(items, parts.buttons("ask-buttons", {
		"",
		parts.button("ask-cancel", "Cancel", toTime),
		parts.button("ask-go", "Go back", function()
			goBack(WITHOUT_ADMINISTRATOR, dayText(point.epoch))
		end, "primary", "history", type(found) == "table" and found.why == nil),
	}))
end

local function goingBody(items)
	local r = restoring
	local isDone = r.isDone == true
	local failed = 0
	local rows = {}
	for _, step in ipairs(r.steps) do
		local isFailed = step.status == "failed"
		failed += isFailed and 1 or 0
		local text = str(step.label) .. (str(step.text) ~= "" and ("  ·  " .. step.text) or "")
		table.insert(rows, parts.line(isFailed and "alert-circle" or step.status == "done" and "circle-check" or "circle-dashed", text, isFailed and "error" or step.status == "done" and "primary" or "on_surface_variant", "step-" .. str(step.id)))
		for i, one in ipairs(list(step.left)) do
			if i <= 5 then
				table.insert(rows, parts.small(str(one.name) .. (str(one.why) ~= "" and (": " .. one.why) or ""), "left-" .. str(step.id) .. "-" .. i))
			end
		end
	end
	if not isDone then
		table.insert(items, parts.hero("going", "history", r.isUndo and "Putting it back" or ("Going back to " .. r.title), r.isUndo and "Your settings become how they were before." or "You can close this window. It goes on, and opens again when it is done."))
		table.insert(items, ui.scroll({ key = "going-steps", height = 300, gap = 7 }, rows))
		return
	end
	local isGood = r.ok and failed == 0
	table.insert(items, parts.card({
		key = "gone",
		glyph = isGood and "circle-check" or "alert-triangle",
		tone = isGood and "primary" or "tertiary",
		isOn = true,
		title = isGood and (r.isUndo and "Your settings are how they were before" or "You are back on " .. r.title) or r.ok and ("You are back on " .. r.title .. ", but not with everything") or "Going back did not work",
		sub = r.ok and (r.undo ~= "" and "How it was before is saved. Undo brings your settings back; it does not remove plugins or keys that came back." or "") or parts.sentence(r.why),
		right = r.undo ~= "" and { parts.button("gone-undo", "Undo", undo, nil, "arrow-back-up") } or nil,
	}))
	if #rows > 0 then
		table.insert(items, ui.scroll({ key = "gone-steps", height = 300, gap = 7 }, rows))
	end
	table.insert(items, parts.buttons("gone-buttons", { "", parts.button("gone-done", "Done", function()
		restoring = nil
		toTime()
	end, "primary") }))
end

-- ---- the window ----

render = function()
	local header = {
		ui.glyph({ name = "history", size = 24, color = "secondary" }),
		ui.label({ text = "BxTimeMachine", fontSize = 16, fontWeight = "bold", flexGrow = 1 }),
		ui.button({ key = "refresh", glyph = "refresh", variant = "ghost", controlSize = "sm", tooltip = "Read the backups again", onClick = "onRefresh" }),
	}
	if closeButton then
		table.insert(header, ui.button({ key = "close", glyph = "close", variant = "ghost", controlSize = "sm", onClick = "onCloseClicked" }))
	end
	local items = { ui.row({ key = "header", align = "center", gap = 10 }, header), ui.separator({}) }
	if note ~= nil then
		table.insert(items, parts.note(note, function()
			note = nil
			render()
		end))
	end
	if view == "going" and restoring ~= nil then
		goingBody(items)
	elseif view == "inside" and point ~= nil then
		insideBody(items)
	elseif view == "files" and point ~= nil then
		filesBody(items)
	elseif view == "ask" and point ~= nil then
		askBody(items)
	else
		timeBody(items)
	end
	panel.render(ui.column({ fill = "surface", flexGrow = 1, gap = 10, padding = 14 }, items))
end

function onRefresh()
	changes = {}
	now = {}
	if point ~= nil and lane == "machine" then
		askChanges(point)
	end
	if point ~= nil and (view == "inside" or view == "ask") then
		askNow(point)
	end
	fetch()
end

function onCloseClicked()
	panel.close()
end

function onOpen(_context)
	kit.frostOn("system:timemachine")
	closeButton = noctalia.getSetting("shell.show_close_buttons") ~= false
	panel.setWantsSecondTicks(true)
	-- it opens on the line of time, unless it is going back or bringing files back
	if view ~= "going" and not parts.isWorking("bring-back") then
		view = "time"
		note = nil
	end
	places.setup(render)
	places.fetch()
	render()
	parts.collect("going-back", finishGoing)
	fetch()
end

function onClose()
	kit.frostOff("system:timemachine")
	panel.setWantsSecondTicks(false)
end

function update()
	parts.tick()
	if parts.isWorking("going-back") and noctalia.nowMs() - stepsMs >= 2000 then
		askSteps()
	end
	if view == "time" and noctalia.nowMs() - fetchedMs >= REFRESH_MS then
		fetch()
	end
end
