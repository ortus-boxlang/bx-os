--!nonstrict
-- The Backups tab of the System panel: everything about saving this computer without a terminal.
--   main      a card for the whole machine, one for your files and one for the system snapshots (`bxos backup status` and `backup machine`). The first card
--             is an invitation before the first save, a progress bar while it saves (`backup progress`), and says what to do when something is wrong
--   settings  how many old backups stay (`backup cleanup`) and the checks of each place (`backup check`)
--   repair    what can be saved of a damaged backup, before anything changes (`backup repair`)
--   file      the whole machine in one file (`backup machine now --to=`)
--   setup     the place and the passphrase (backupplaces.luau)
--   folders   which of your files are saved (backupfolders.luau)
-- Going back to another day is in the window BxTimeMachine (timemachine.luau).

local kit = require("./kit.luau")
local parts = require("./backupparts.luau")
local places = require("./backupplaces.luau")
local folders = require("./backupfolders.luau")

local M = {}

local str = kit.str
local list = parts.list
local redraw = function() end
local terminal = function(_lines) end

local view = "main"
local afterFolders = "main"
local status = nil -- `backup status --json`
local machine = nil -- `backup machine --json`
local problem = nil
local isLoading = false
local note = nil

local progress = nil -- `backup progress --json` while a save runs
local progressMs = 0
local isAsking = false
local isStarting = false

local cleanup = nil
local checks = nil
local numbers = {}
local numbersKey = 0
local isOwnNumbers = false

local plan = nil -- what a repair would do
local repairPlace = ""
local isShowingLost = false

local filePath = ""
local filePass = ""
local fileAgain = ""
local fileKey = 0

local function goTo(name)
	view = name
	note = nil
	redraw()
end

local function rowOf(kind)
	for _, row in ipairs(list((status or {}).rows)) do
		if row.kind == kind then
			return row
		end
	end
	return {}
end

-- ---- data ----

function M.fetch()
	if isLoading then
		return
	end
	isLoading = true
	local open = 2
	local function one()
		open -= 1
		if open == 0 then
			isLoading = false
		end
		redraw()
	end
	parts.ask({ "backup", "status" }, function(answer, why)
		if answer ~= nil and answer.ok == true then
			status = answer.data
			problem = nil
		else
			problem = parts.sentence(why or "the backups could not be read")
		end
		one()
	end)
	parts.ask({ "backup", "machine" }, function(answer)
		if answer ~= nil and answer.ok == true then
			machine = answer.data
		end
		one()
	end)
end

-- How many backups need attention, for the sign on the tab.
function M.warnings()
	return parts.number((status or {}).warn_count)
end

local function askProgress()
	if isAsking then
		return
	end
	isAsking = true
	progressMs = noctalia.nowMs()
	parts.ask({ "backup", "progress" }, function(answer)
		isAsking = false
		local was = progress ~= nil
		local now = answer ~= nil and answer.ok == true and answer.data.running == true and answer.data or nil
		if now ~= nil or (was and not isStarting) then
			progress = now
			isStarting = false
			if now == nil then
				M.fetch()
			end
			redraw()
		end
	end, 10000)
end

-- Shows a save that has begun; it needs a moment before `backup progress` sees it.
local function expectSave()
	isStarting = true
	progress = { running = true, phase = "preparing", place = (machine or {}).place }
	progressMs = noctalia.nowMs()
	noctalia.runAsync({ "sleep", "3" }, function()
		isStarting = false
		askProgress()
	end)
end

local function startSave()
	note = nil
	isStarting = true
	progress = { running = true, phase = "preparing", place = (machine or {}).place }
	redraw()
	parts.ask({ "backup", "machine", "now", "--background", "--notify", "--yes" }, function(answer, why)
		if answer == nil or answer.ok ~= true then
			isStarting = false
			progress = nil
			note = { text = parts.sentence(why or "the save could not be started"), tone = "error" }
		else
			expectSave()
		end
		redraw()
	end)
end

-- ---- the pages around the main one ----

local function toMain(text, isStarted)
	goTo("main")
	if type(text) == "string" and text ~= "" then
		note = { text = text, tone = "tertiary" }
	end
	M.fetch()
	if isStarted == true then
		expectSave()
	else
		askProgress()
	end
end

local function openFolders(from)
	afterFolders = from
	folders.start()
	goTo("folders")
end

local function openSettings()
	goTo("settings")
	isOwnNumbers = false
	parts.ask({ "backup", "cleanup" }, function(answer)
		if answer ~= nil and answer.ok == true then
			cleanup = answer.data
			isOwnNumbers = cleanup.choice == "custom"
			numbers = { daily = str(cleanup.daily), weekly = str(cleanup.weekly), monthly = str(cleanup.monthly) }
			numbersKey += 1
		end
		redraw()
	end)
	parts.ask({ "backup", "check" }, function(answer)
		if answer ~= nil and answer.ok == true then
			checks = list(answer.data.places)
		end
		redraw()
	end)
end

local function choose(id)
	local args = { "backup", "cleanup", id, "--yes" }
	if id == "custom" then
		for _, name in ipairs({ "daily", "weekly", "monthly" }) do
			table.insert(args, "--" .. name .. "=" .. parts.number(numbers[name]))
		end
	end
	parts.ask(args, function(answer, why)
		if answer == nil or answer.ok ~= true then
			note = { text = parts.sentence(why or "that did not work"), tone = "error" }
			redraw()
			return
		end
		openSettings()
	end)
end

local function checkNow(place)
	note = nil
	parts.work("check", { "backup", "check", "all", "--target=" .. place }, function(answer, why)
		if answer == nil or answer.data.places == nil then
			note = { text = parts.sentence(why or "the check did not run"), tone = "error" }
		end
		M.fetch()
		if view == "settings" then
			openSettings()
		end
		redraw()
	end)
	redraw()
end

local function openRepair(place)
	repairPlace = place
	plan = nil
	isShowingLost = false
	goTo("repair")
	parts.work("repair-plan", { "backup", "repair", "--target=" .. place }, function(answer, why)
		if answer ~= nil and answer.data.here ~= nil then
			plan = answer.data
		elseif answer ~= nil and answer.ok == true then
			toMain("There is nothing to repair any more.")
		else
			note = { text = parts.sentence(why or "the backup could not be read"), tone = "error" }
		end
		redraw()
	end)
end

local function repair()
	note = nil
	parts.work("repair", { "backup", "repair", "--target=" .. repairPlace, "--yes" }, function(answer, why)
		if answer ~= nil and answer.ok == true then
			toMain()
			note = { text = "The backup is repaired.", tone = "primary" }
		else
			note = { text = parts.sentence(why or "the repair did not work"), tone = "error" }
			M.fetch()
		end
		redraw()
	end)
	redraw()
end

local function saveFile()
	if #filePass < 10 or filePass ~= fileAgain then
		note = { text = #filePass < 10 and "The passphrase needs 10 characters or more." or "The two passphrases are not the same.", tone = "tertiary" }
		redraw()
		return
	end
	places.fetch(function()
		local file = parts.secretFile(places.runtime(), filePass)
		if file == nil then
			note = { text = "The passphrase could not be handed over safely.", tone = "error" }
			redraw()
			return
		end
		local target = filePath
		note = nil
		parts.work("file", { "backup", "machine", "now", "--to=" .. target, "--passphrase-file=" .. file, "--yes" }, function(answer, why)
			if answer ~= nil and answer.ok == true then
				toMain()
				note = { text = "Saved into " .. target .. ". Your own files are not in it.", tone = "primary" }
			else
				note = { text = parts.sentence(why or "the file was not made"), tone = "error" }
			end
			redraw()
		end)
		redraw()
	end)
end

-- ---- the main page on screen ----

-- "Last today 03:10", or that there was none.
local function lastOf(row)
	return str(row.last_ago) ~= "" and ("Last " .. row.last_ago) or "Not saved yet"
end

-- "next in 9h"; a save that is due starts with the next round of the task runner.
local function nextOf(row)
	return str(row.next) == "in 0s" and "next one soon" or "next " .. str(row.next)
end

local PARTS = { settings = "Settings", themes = "themes", plugins = "plugin", apps = "app and package", keys = "password and key", services = "services", ai = "Boxy and AI" }

-- "Settings, themes, 6 plugins, 212 apps and packages, 11 passwords and keys, services, Boxy and AI"
local function contents()
	local words = {}
	for _, part in ipairs(list((machine or {}).parts)) do
		local n = parts.number(part.count)
		if part.on == true and PARTS[part.id] ~= nil then
			if part.id == "plugins" and n > 0 then
				table.insert(words, parts.count(n, "plugin"))
			elseif part.id == "apps" and n > 0 then
				table.insert(words, n .. " apps and packages")
			elseif part.id == "keys" and n > 0 then
				table.insert(words, n .. " passwords and keys")
			elseif part.id ~= "plugins" and part.id ~= "apps" and part.id ~= "keys" then
				table.insert(words, PARTS[part.id])
			end
		end
	end
	return table.concat(words, ", ")
end

local function mark(glyph, tone)
	return ui.glyph({ name = glyph, size = 20, color = tone })
end

local function gear()
	return ui.button({ key = "machine-gear", glyph = "settings", variant = "ghost", controlSize = "sm", tooltip = "Backup settings", onClick = openSettings })
end

local function openRestore()
	noctalia.runAsync({ "noctalia", "msg", "panel-open", "bxos/system:restore", "backups" })
end

-- A restore that runs, or was stopped.
local function restoreCard()
	local isRunning = machine.restore.running == true
	return parts.card({ key = "machine-restoring", glyph = isRunning and "loader-2" or "player-pause", tone = "tertiary", isOn = true, title = isRunning and "Restoring your machine" or "Your restore is not finished", sub = isRunning and "You can keep using the desktop" or "It goes on from where it was", right = { parts.button("restore-open", isRunning and "Show" or "Go on", openRestore, "primary") } })
end

local function welcome()
	return parts.card({ key = "machine-start", glyph = "device-laptop", tone = "primary", title = "My whole machine", sub = "Not saved yet", below = {
		parts.hero("machine-hero", "device-laptop", "Save your whole machine", { "Settings, themes, plugins, apps, keys, Boxy and AI,", "ready for your next computer" }, {
			parts.button("machine-setup", "Set it up", function()
				places.start()
				goTo("setup")
			end, "primary"),
			parts.button("machine-restore", "Restore a machine", openRestore),
		}),
	} })
end

local function progressCard()
	local label = places.labelOf(str(progress.place))
	local phase = progress.phase
	local percent = parts.number(progress.percent)
	local text = phase == "saving" and (str(progress.done_text) .. " of " .. str(progress.total_text)) or phase == "finishing" and "Almost done" or "Getting ready"
	return parts.card({ key = "machine-progress", glyph = "device-laptop", tone = "primary", isOn = true, title = "My whole machine", sub = (progress.first == true and "First save to " or "Saving to ") .. label .. (progress.what == "files" and "  ·  your files" or progress.what == "machine" and "  ·  settings and apps" or ""), right = { mark("loader-2", "tertiary") }, below = {
		ui.progress({ key = "save-bar", progress = percent / 100, height = 10, radius = 5, fill = "primary", track = "on_surface/0.14" }),
		ui.row({ align = "center" }, {
			ui.label({ text = text, fontSize = 13, flexGrow = 1 }),
			ui.label({ text = str(progress.left_text), fontSize = 12, color = "on_surface_variant" }),
		}),
		parts.small("You can keep working. If it stops, it goes on from where it was."),
		parts.buttons("save-buttons", { parts.button("save-stop", "Stop", function()
			parts.ask({ "backup", "stop" }, function()
				note = { text = "The save is stopped. Your older backups are still there.", tone = "tertiary" }
				askProgress()
			end)
		end) }),
	} })
end

-- What is wrong, and the buttons that help: { glyph, tone, text, more, buttons }.
local function trouble(row, label)
	if #list(row.repair) > 0 then
		local place = str(list(row.targets)[1])
		return { glyph = "alert-circle", tone = "error", text = str(row.check), more = "No old backup is deleted until this is solved. New ones are still saved.", buttons = {
			parts.button("trouble-repair", "Repair", function()
				openRepair(place)
			end, "primary"),
			parts.button("trouble-check", parts.isWorking("check") and "Checking..." or "Check again", function()
				checkNow(place)
			end, nil, nil, not parts.isWorking("check")),
		} }
	end
	local again = parts.button("trouble-again", "Try again", startSave, str(row.cause) ~= "key" and "primary" or nil)
	if row.cause == "key" then
		return { glyph = "key-off", tone = "tertiary", text = label .. " no longer accepts the key or the sign-in", more = "Your older backups are still there.", buttons = {
			parts.button("trouble-key", "Enter a new key", function()
				goTo("setup")
				places.renew(str(machine.place))
			end, "primary"),
			again,
		} }
	end
	if row.cause == "space" then
		return { glyph = "database-x", tone = "error", text = "There is no space left on " .. label, more = "Make room there, or keep fewer old backups.", buttons = { again, parts.button("trouble-fewer", "Keep fewer backups", openSettings) } }
	end
	return { glyph = "alert-triangle", tone = "tertiary", text = parts.sentence(row.note), more = "Your older backups are still there.", buttons = { again } }
end

local function machineCard()
	local row = rowOf("machine")
	local label = places.labelOf(str(machine.place))
	local isDaily = machine.schedule ~= "off"
	local sub = lastOf(row) .. "  ·  " .. (isDaily and nextOf(row) or "only when you ask") .. "  ·  on " .. label
	if row.health == "warn" then
		local wrong = trouble(row, label)
		return parts.card({ key = "machine-trouble", glyph = "device-laptop", tone = wrong.tone, fill = wrong.tone .. "/0.12", title = "My whole machine", sub = sub, right = { gear(), mark(wrong.glyph == "alert-circle" and "alert-circle" or "alert-triangle", wrong.tone) }, below = {
			parts.line(wrong.glyph, wrong.text, wrong.tone),
			parts.small(wrong.more),
			parts.buttons("trouble-buttons", wrong.buttons),
		} })
	end
	return parts.card({ key = "machine-card", glyph = "device-laptop", tone = "primary", isOn = true, title = "My whole machine", sub = sub, right = { gear(), str(row.last_ago) ~= "" and mark("circle-check", "primary") or mark("circle-dashed", "on_surface_variant") }, below = {
		parts.small(contents()),
		parts.line("shield-check", str(row.check), string.find(str(row.check), "all good", 1, true) and "primary" or "on_surface_variant"),
		ui.row({ align = "center", gap = 8 }, {
			parts.badge("Encrypted", "primary", "lock"),
			ui.spacer({ flexGrow = 1 }),
			ui.label({ text = machine.schedule == "weekly" and "Every week" or "Every day", fontSize = 12, color = "on_surface_variant" }),
			kit.toggle({ key = "machine-daily", checked = isDaily, onChange = function(v)
				parts.ask({ "backup", "machine", "schedule", v and "daily" or "off", "--yes" }, function(answer, why)
					if answer == nil or answer.ok ~= true then
						note = { text = parts.sentence(why or "that did not work"), tone = "error" }
					end
					M.fetch()
				end)
			end }),
		}),
		parts.buttons("machine-buttons", {
			parts.button("machine-now", "Back up now", startSave, "primary", "device-floppy"),
			parts.button("machine-file", "Save to a file", function()
				filePath = "~/my-machine-" .. os.date("%Y-%m-%d") .. ".bxos"
				filePass = ""
				fileAgain = ""
				fileKey += 1
				goTo("file")
			end),
			parts.button("machine-restore", "Restore", function()
				noctalia.togglePanel("bxos/system:timemachine")
			end),
		}),
	} })
end

local function filesCard()
	local row = rowOf("data")
	local isWithMachine = machine ~= nil and machine.ready == true and machine.files == true
	local sub = "Not set up yet"
	local state = mark("circle-dashed", "on_surface_variant")
	if row.configured == true then
		sub = lastOf(row) .. "  ·  " .. (row.schedule ~= "off" and nextOf(row) or isWithMachine and "saved with your machine" or "only when you ask")
		state = row.health == "warn" and mark("alert-triangle", "tertiary") or str(row.last_ago) ~= "" and mark("circle-check", "primary") or state
	end
	return parts.card({ key = "files-card", glyph = "folder", title = "My files", sub = sub, right = { state, parts.button("files-choose", "Choose folders", function()
		openFolders("main")
	end, "ghost") } })
end

local function systemCard()
	local row = rowOf("system")
	local isReady = row.configured == true
	local sub = isReady and (lastOf(row) .. "  ·  before the next update") or "Not set up yet. They bring the system back after a bad update"
	return parts.card({ key = "system-card", glyph = "camera", title = "System snapshots", sub = sub, right = {
		mark(not isReady and "circle-dashed" or row.health == "warn" and "alert-triangle" or "circle-check", not isReady and "on_surface_variant" or row.health == "warn" and "tertiary" or "primary"),
		parts.button("system-now", isReady and "Take one now" or "Set up", function()
			terminal({ parts.commandLine(isReady and list(row.action) or { "backup", "snapshots", "setup", "--yes" }) })
		end, "ghost"),
	} })
end

-- The snapshots of the BxOS settings take care of themselves, so they only show when they did not.
local function configCard()
	local row = rowOf("config")
	if row.health ~= "warn" then
		return nil
	end
	return parts.card({ key = "config-card", glyph = "adjustments", title = "Snapshots of your settings", sub = parts.sentence(row.note), right = { mark("alert-triangle", "tertiary"), parts.button("config-now", "Take one now", function()
		parts.ask(list(row.action), function()
			M.fetch()
		end)
	end, "ghost") } })
end

local function mainBody(items)
	if status == nil or machine == nil then
		table.insert(items, parts.small(problem or "Reading your backups...", "backups-wait", problem ~= nil and "error" or nil))
		return
	end
	local rows = {}
	if type(machine.restore) == "table" and machine.restore.unfinished == true then
		table.insert(rows, restoreCard())
	end
	if progress ~= nil then
		table.insert(rows, progressCard())
	elseif machine.ready == true then
		table.insert(rows, machineCard())
	else
		table.insert(rows, welcome())
	end
	table.insert(rows, filesCard())
	table.insert(rows, systemCard())
	local config = configCard()
	if config ~= nil then
		table.insert(rows, config)
	end
	table.insert(items, ui.scroll({ key = "backups-rows", flexGrow = 1, gap = 8 }, rows))
	table.insert(items, parts.button("backups-time", "Open BxTimeMachine", function()
		noctalia.togglePanel("bxos/system:timemachine")
	end, nil, "history"))
	table.insert(items, parts.button("backups-restore", "Restore a machine from another place", openRestore, "ghost", "device-laptop"))
end

-- ---- the settings on screen ----

local function keeps(choice)
	if choice.id == "everything" then
		return "nothing is deleted"
	elseif choice.id == "custom" then
		return "you choose"
	end
	local words = {}
	for _, name in ipairs({ "daily", "weekly", "monthly" }) do
		if parts.number(choice[name]) > 0 then
			table.insert(words, choice[name] .. " " .. name)
		end
	end
	return table.concat(words, ", ")
end

local function settingsBody(items)
	table.insert(items, parts.back("Backup settings", "", toMain))
	local rows = { parts.heading("Old backups"), parts.small("Deleted after a save that worked. The newest always stays.") }
	if cleanup == nil then
		table.insert(rows, parts.small("Reading the settings...", "cleanup-wait"))
	end
	for _, choice in ipairs(list((cleanup or {}).choices)) do
		local isOn = choice.id == cleanup.choice
		if choice.id == "custom" then
			isOn = isOwnNumbers
		elseif isOwnNumbers then
			isOn = false
		end
		table.insert(rows, parts.choice("keep-" .. choice.id, choice.id == "custom" and "My own numbers" or choice.label, keeps(choice), isOn, function()
			if choice.id == "custom" then
				isOwnNumbers = true
				redraw()
			else
				choose(choice.id)
			end
		end))
	end
	if isOwnNumbers and cleanup ~= nil then
		local fields = {}
		for _, name in ipairs({ "daily", "weekly", "monthly" }) do
			table.insert(fields, parts.field({ key = "keep-" .. numbersKey .. "-" .. name, label = parts.sentence(name), value = str(numbers[name]), onChange = function(v)
				numbers[name] = v or ""
			end }))
		end
		table.insert(fields, parts.button("keep-save", "Keep these", function()
			choose("custom")
		end, "primary"))
		table.insert(rows, ui.row({ key = "keep-numbers", align = "end", gap = 8 }, fields))
	end
	table.insert(rows, parts.heading("Checks"))
	local isWorking = parts.isWorking("check")
	local hasCloud = false
	local isReading = false
	local size = ""
	for _, check in ipairs(checks or {}) do
		local label = places.labelOf(check.place)
		local reading = list(check.reading)
		if reading.remote == true then
			hasCloud = true
			isReading = reading.on == true
			size = str(reading.size_text)
		end
		local sub = str(check.text)
		if parts.number(reading.parts) > 1 and parts.number(reading.part) > 0 then
			sub = sub .. ". Read part " .. reading.part .. " of " .. reading.parts
		end
		table.insert(rows, parts.card({ key = "check-" .. check.place, glyph = check.ok == true and "shield-check" or "shield-x", tone = check.ok == true and "primary" or "error", title = label, sub = sub, right = {
			check.ok ~= true and parts.button("check-repair-" .. check.place, "Repair", function()
				openRepair(check.place)
			end, "primary") or ui.spacer({}),
			parts.button("check-now-" .. check.place, isWorking and "Checking..." or "Check now", function()
				checkNow(check.place)
			end, nil, nil, not isWorking),
		} }))
	end
	if checks ~= nil and #checks == 0 then
		table.insert(rows, parts.small("There is no backup place yet.", "check-none"))
	end
	if hasCloud then
		table.insert(rows, parts.card({ key = "check-cloud", glyph = "cloud-download", title = "Read cloud backups every month", sub = (size ~= "" and ("Downloads about " .. size) or "Downloads a part of it") .. ", another part each time", right = { kit.toggle({ key = "check-cloud-switch", checked = isReading, onChange = function(v)
			parts.ask({ "backup", "check", "--monthly-reading=" .. (v and "on" or "off") }, openSettings)
		end }) } }))
	end
	table.insert(rows, parts.heading("Passphrase and place"))
	table.insert(rows, parts.card({ key = "settings-place", glyph = "server", title = "On " .. places.labelOf(str((machine or {}).place)), sub = "Another place, or a new passphrase", right = { parts.button("settings-change", "Change", function()
		places.start()
		goTo("setup")
	end) } }))
	table.insert(items, ui.scroll({ key = "settings-rows", flexGrow = 1, gap = 7 }, rows))
end

-- ---- the repair on screen ----

local function repairBody(items)
	table.insert(items, parts.back("Repair the backup on " .. places.labelOf(repairPlace), "Nothing changes until you press Repair.", toMain))
	local isWorking = parts.isWorking("repair")
	if plan == nil then
		if note == nil then
			table.insert(items, parts.card({ key = "repair-wait", glyph = "loader-2", tone = "tertiary", title = "Looking what can be saved", sub = "This can take a few minutes" }))
		end
		return
	end
	local here = list(plan.here)
	local lost = list(plan.lost)
	local others = list(plan.others)
	local rows = {}
	if #here > 0 then
		table.insert(rows, parts.card({ key = "repair-here", glyph = "circle-check", tone = "primary", title = parts.count(#here, "file") .. (#here == 1 and " is" or " are") .. " still on this computer", sub = "Saved again from here" }))
	end
	if #lost > 0 then
		local names = {}
		for i, path in ipairs(lost) do
			if isShowingLost or i <= 2 then
				table.insert(names, str(type(path) == "table" and path.path or path))
			end
		end
		table.insert(rows, parts.card({ key = "repair-lost", glyph = "alert-triangle", tone = "error", title = parts.count(#lost, "file") .. (#lost == 1 and " is" or " are") .. " gone from old backups", sub = not isShowingLost and table.concat(names, ", ") or nil, right = #lost > 2 and { parts.button("repair-show", isShowingLost and "Hide" or "Show", function()
			isShowingLost = not isShowingLost
			redraw()
		end) } or {}, below = isShowingLost and { parts.small(table.concat(names, "\n")) } or {} }))
	end
	if #others > 0 then
		table.insert(rows, parts.card({ key = "repair-others", glyph = "devices", tone = "tertiary", title = parts.count(#others, "file") .. " of other computers", sub = "Save those computers again after this" }))
	end
	if #here + #lost + #others == 0 then
		table.insert(rows, parts.card({ key = "repair-none", glyph = "circle-check", tone = "primary", title = plan.known == false and "Not clear yet which files have damage" or "No file is lost", sub = plan.known == false and "The repair reads the backup and tells you" or "Only the list of the backup is damaged" }))
	end
	table.insert(rows, parts.heading("What happens"))
	for i, step in ipairs({ { "lifebuoy", "Rescue everything that can still be read" }, { "device-floppy", "Save this computer again, to fill the holes" }, { "eraser", "Take the lost parts out of old backups" }, { "shield-check", "Check again" } }) do
		table.insert(rows, parts.line(step[1], step[2], nil, "repair-step-" .. i))
	end
	table.insert(rows, parts.small("If the new save fails, nothing is taken out."))
	table.insert(items, ui.scroll({ key = "repair-rows", flexGrow = 1, gap = 9 }, rows))
	table.insert(items, parts.buttons("repair-buttons", {
		parts.button("repair-cancel", isWorking and "Close" or "Cancel", toMain),
		"",
		parts.button("repair-go", isWorking and "Repairing..." or "Repair", repair, "primary", "lifebuoy", not isWorking),
	}))
end

-- ---- the file on screen ----

local function fileBody(items)
	local isWorking = parts.isWorking("file")
	table.insert(items, parts.back("Save your machine to a file", "For a computer without a backup place. Your own files are not in it.", toMain))
	table.insert(items, parts.field({ key = "file-path-" .. fileKey, label = "File", value = filePath, onChange = function(v)
		filePath = v or ""
	end }))
	table.insert(items, parts.field({ key = "file-pass-" .. fileKey, label = "A passphrase for this file", value = "", hint = "10 characters or more", isSecret = true, onChange = function(v)
		filePass = v or ""
	end }))
	table.insert(items, parts.field({ key = "file-again-" .. fileKey, value = "", hint = "Type it again", isSecret = true, onChange = function(v)
		fileAgain = v or ""
	end, onSubmit = saveFile }))
	table.insert(items, parts.card({ key = "file-warning", glyph = "alert-triangle", tone = "tertiary", title = "Write it down", sub = "Nobody can open the file without it." }))
	table.insert(items, parts.buttons("file-buttons", {
		parts.button("file-cancel", "Cancel", toMain),
		"",
		parts.button("file-save", isWorking and "Saving..." or "Save", saveFile, "primary", "device-floppy", not isWorking),
	}))
end

-- ---- for the panel ----

-- Tells this tab how to draw the panel again and how to run lines in a terminal.
function M.setup(render, inTerminal)
	redraw = render
	terminal = inTerminal
	places.setup(render, toMain, function()
		openFolders("setup")
	end, inTerminal)
	folders.setup(render, function()
		if afterFolders == "setup" then
			goTo("setup")
			places.resume()
		else
			toMain()
		end
	end)
end

-- The panel was opened.
function M.open()
	note = nil
	places.goOn(function(isSigningIn)
		if isSigningIn then
			view = "setup"
			redraw()
		end
	end)
	askProgress()
end

-- Every second while the panel is open.
function M.tick(isShown)
	parts.tick()
	if not isShown then
		return
	end
	if view == "setup" then
		places.tick()
	end
	local every = progress ~= nil and 2000 or 10000
	if view == "main" and not isStarting and noctalia.nowMs() - progressMs >= every then
		askProgress()
	end
end

function M.body(items)
	if view == "setup" then
		places.body(items)
		return
	elseif view == "folders" then
		folders.body(items)
		return
	end
	if note ~= nil then
		table.insert(items, parts.note(note, function()
			note = nil
			redraw()
		end))
	end
	if view == "settings" then
		settingsBody(items)
	elseif view == "repair" then
		repairBody(items)
	elseif view == "file" then
		fileBody(items)
	else
		mainBody(items)
	end
end

return M
