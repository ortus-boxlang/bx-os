--!nonstrict
-- The Plugins tab of the System panel: everything about the plugins of BxOS without a terminal.
--   list      a card per plugin (`bxos plugins list --json`): whether it runs, its memory, a switch, and the one thing to do about it: Look (it wants
--             something new), Review (a new version is ready), Start (the user stopped it), Try again and Open log (BxOS turned it off) or Why (the
--             review blocked it); a field to add one from a git repository; buttons that start all again (`bxos plugins restart`), turn all of them
--             off (`pause`) and the same ones on again (`resume`)
--   busy      while the code is checked: Boxy reads all files in one go, so this shows the seconds, not a share of the work
--   review    Boxy's yes or no, what to look at, and what it may use, each with a switch and the author's reason; nothing is turned on or updated
--             before this was shown
--   page      one plugin, like an app on a phone: Stop and Restart (`stop`, `restart`), its memory, a switch for each website, program and folder
--             (`allow`, `deny`) with its last use, and the way to its settings, versions, log and Remove
--   wants     what a new version asks for that the old one did not: blocked until the user allows it
--   confirm   which jobs a stop or a restart interrupts
--   settings  the settings a plugin declares (`bxos plugins settings`)
--   versions  all versions, newest first, with the author's notes (`bxos plugins versions`), and the switch that keeps the one it has (`keep`)
--   log       what it wrote (`bxos plugins log`)
--   checks    whether Boxy reads the code, with which model, and the daily look for new versions (`bxos plugins checks`)
-- A dangerous plugin cannot be turned on here; only the terminal can (`--force --yes`).
-- Turning a plugin on or off changes the bar, and the shell then closes every panel. So those commands run in a shell that outlives the panel,
-- write their answer to a file and open the panel again on this tab.

local bxos = require("./bxos.luau")
local kit = require("./kit.luau")

local M = {}

local str = kit.str
local LOOK_MS = 3600000 -- how often the repositories are asked for new versions while the panel is used
local REVIEW_TIMEOUT_MS = 900000
local FRESH_MS = 5000 -- how often the state, the memory and the jobs are read while they are on the screen

local redraw = function() end
local terminal = function(_lines) end

local view = "list"
local current = nil -- the plugin the view is about, a row of the list
local data = nil -- `plugins list --json`
local err = nil
local note = nil -- { text, tone }
local listLoading = false
local lookedMs = -LOOK_MS
local acting = nil -- the name of the plugin a command works on now

local address = ""
local addressKey = 0

local work = kit.sequence()
local busySince = 0
local isUpdate = false
local isBack = false -- the review is of the older version
local report = nil -- the review on screen
local isOlder = false -- the other version is lower than the one it has
local wanted = "" -- the version that was chosen from the list, or empty for the newest
local news = {} -- what the author wrote about the versions in between: { version, notes }
local oldVersion = ""

local settings = nil
local drafts = {}
local settingsKey = 0
local openSecret = nil
local isRemoving = false

local choices = {} -- the switches of the review: permission to true or false
local isDeciding = false -- a permission is being saved
local confirming = nil -- { what = "restart" or "stop", name = the plugin, or "*" for all }
local readMs = 0 -- when the list was asked for, to keep the state on the screen fresh

local versions = nil -- `plugins versions NAME --json`
local openVersion = nil -- the version whose notes are shown

local logData = nil
local checks = nil

local function list(v)
	return type(v) == "table" and v or {}
end

local function sentence(text)
	local s = str(text)
	return string.upper(string.sub(s, 1, 1)) .. string.sub(s, 2)
end

-- One word of a shell command line, single quoted.
local function quoted(s)
	return "'" .. (string.gsub(str(s), "'", "'\\''")) .. "'"
end

local function commandLine(args)
	local words = { quoted(bxos.command()) }
	for _, a in ipairs(args) do
		table.insert(words, quoted(a))
	end
	return table.concat(words, " ")
end

local function resultFile()
	local folder = noctalia.pluginDataDir()
	noctalia.mkdirAll(folder)
	return folder .. "/plugins-result.json"
end

-- The answer of bxos also when it is not ok: a plan and a blocked review carry the report. callback(answer, why): answer is { ok, exit, data }.
local function decode(text)
	local answer = noctalia.json.decode(text or "")
	if type(answer) ~= "table" or type(answer.data) ~= "table" then
		return nil
	end
	return answer
end

local function ask(args, callback, timeoutMs)
	local argv = { bxos.command() }
	for _, a in ipairs(args) do
		table.insert(argv, a)
	end
	table.insert(argv, "--json")
	local started = noctalia.runAsync(argv, function(res)
		if res.timedOut then
			callback(nil, "bxos did not answer in time")
			return
		end
		local answer = decode(res.stdout)
		if answer == nil then
			callback(nil, "bxos gave no answer")
			return
		end
		callback(answer, answer.data.error)
	end, timeoutMs or 30000)
	if not started then
		callback(nil, "could not start " .. bxos.command())
	end
end

-- ---- the list ----

function M.fetch()
	if listLoading then
		return
	end
	listLoading = true
	readMs = noctalia.nowMs()
	ask({ "plugins", "list" }, function(answer, why)
		listLoading = false
		if answer == nil or why ~= nil then
			err = why
		else
			data = answer.data
			err = nil
			for _, row in ipairs(list(data.plugins)) do
				if current ~= nil and row.name == current.name then
					current = row
				end
			end
		end
		redraw()
	end)
end

-- Asks the repositories for new versions, at most once an hour; the answer is remembered by bxos and read from the list.
-- Who turned the daily look off is not surprised here either: then only the button asks.
local function look(isAsked)
	if not isAsked and (checks == nil or checks.updates ~= true) then
		return
	end
	if #list((data or {}).plugins) == 0 or noctalia.nowMs() - lookedMs < LOOK_MS then
		return
	end
	lookedMs = noctalia.nowMs()
	ask({ "plugins", "update", "--check" }, function()
		M.fetch()
	end, 240000)
end

-- How many plugins have a new version, for the tab's label.
function M.updates()
	local n = 0
	for _, row in ipairs(list((data or {}).plugins)) do
		if list(row.available).version ~= nil then
			n += 1
		end
	end
	return n
end

local function goTo(name)
	work.next()
	view = name
	isRemoving = false
	redraw()
end

local function toList()
	report = nil
	current = nil
	confirming = nil
	goTo("list")
	M.fetch()
end

local function toPage()
	confirming = nil
	goTo("page")
	M.fetch()
end

-- Shows how a changing command ended.
local function finish(answer, doneText)
	acting = nil
	if answer == nil then
		note = { text = "bxos gave no answer.", tone = "error" }
	elseif answer.ok == true then
		-- what bxos adds, such as a bar file of your own that it left alone
		local more = str((answer.data or {}).note)
		for _, row in ipairs(list((answer.data or {}).plugins)) do
			more = more ~= "" and more or str(row.note)
		end
		note = { text = more ~= "" and (doneText .. " " .. more) or doneText, tone = more ~= "" and "tertiary" or "primary" }
	else
		local why = answer.data.error
		for _, row in ipairs(list(answer.data.plugins)) do
			if why == nil and row.state ~= nil then
				why = "The update did not work. Run bxos plugins update " .. str(row.name) .. " in a terminal to see why."
			end
		end
		note = { text = sentence(why or "that did not work"), tone = "error" }
	end
end

-- Runs a command that changes the bar. The shell may close this panel meanwhile; then the panel that opens again reads the file (M.resume).
local function change(name, args, doneText)
	acting = name
	note = nil
	local file = resultFile()
	noctalia.removeFile(file)
	table.insert(args, "--yes")
	table.insert(args, "--json")
	local open = "bxos/system:" .. (bxos.isWindow() and "panel-window" or "panel")
	local script = commandLine(args) .. " > " .. quoted(file .. ".part") .. " 2>/dev/null; mv " .. quoted(file .. ".part") .. " " .. quoted(file) .. "; noctalia msg panel-open " .. open .. " plugins"
	noctalia.writeFile(file .. ".text", doneText)
	noctalia.runAsync({ "sh", "-c", script }, function()
		M.resume()
	end, 180000)
	toList()
end

local showReview
local allButton

-- Reads the answer of a command that ended while no panel was there, or while this one was. Once.
function M.resume()
	local file = resultFile()
	if not noctalia.fileExists(file) then
		return
	end
	local answer = decode(noctalia.readFile(file))
	noctalia.removeFile(file)
	-- the plan again: the files or the way to check them changed after the review was shown
	if answer ~= nil and answer.exit == 2 then
		acting = nil
		local found = answer.data or {}
		local isNewVersion = found.plugins ~= nil
		local isOldVersion = found.review ~= nil
		local first = isNewVersion and (list(found.plugins)[1] or {}) or found
		if isNewVersion then
			found = first.review or {}
		elseif isOldVersion then
			found = found.review
		end
		note = { text = "Something changed since the review. Please read it again.", tone = "tertiary" }
		if found.result ~= nil and found.name ~= nil then
			local row = { name = found.name, title = found.name, version = found.version }
			for _, one in ipairs(list((data or {}).plugins)) do
				if one.name == found.name then
					row = one
				end
			end
			work.next()
			current = row
			isUpdate = isNewVersion
			isBack = isOldVersion
			isOlder = first.change == "older"
			wanted = isNewVersion and str(first.tag) ~= "" and str(first.version) or ""
			news = list(first.news)
			oldVersion = str(row.version)
			showReview(row, found)
		end
	else
		finish(answer, noctalia.readFile(file .. ".text") or "Done.")
	end
	M.fetch()
	redraw()
end

-- ---- the review ----

function showReview(row, newReport)
	-- the list may have been read meanwhile: its row knows the title and icon of a plugin that was just added
	if current == nil or current.name ~= row.name then
		current = row
	end
	report = newReport
	view = "review"
	-- what the user chose before stays so; the first time, what has no reason starts blocked
	choices = {}
	local was = list(current)
	for _, p in ipairs(list(newReport.permissions)) do
		if was.wasOn == true then
			choices[p] = table.find(list(was.blocked), p) == nil
		else
			choices[p] = str(list(newReport.reasons)[p]) ~= ""
		end
	end
	redraw()
end

-- Checks the code, then shows the review. The review is kept by bxos, so opening it again is quick.
-- what: enable, update (the new version, or the one in `version`) or back (the version before).
local function check(row, what, version)
	local wantsUpdate = what == "update"
	current = row
	isUpdate = wantsUpdate
	isBack = what == "back"
	isOlder = false
	wanted = str(version)
	news = {}
	oldVersion = str(row.version)
	report = nil
	note = nil
	busySince = noctalia.nowMs()
	view = "busy"
	local mine = work.next()
	redraw()
	ask({ "plugins", what, wanted ~= "" and (row.name .. "@" .. wanted) or row.name }, function(answer, why)
		if not work.isCurrent(mine) then
			return
		end
		local found = answer ~= nil and answer.data or nil
		if wantsUpdate and found ~= nil then
			local first = list(found.plugins)[1] or {}
			found = first.review
			isOlder = first.change == "older"
			news = list(first.news)
			-- exactly the version that was reviewed is installed, also when a newer one appears meanwhile
			wanted = str(first.tag) ~= "" and str(first.version) or wanted
			if first.state == "current" then
				why = "It is up to date."
			elseif first.state == "failed" then
				why = "That version could not be read. Run bxos plugins update " .. row.name .. (wanted ~= "" and ("@" .. wanted) or "") .. " in a terminal to see why."
			end
		elseif what == "back" and found ~= nil then
			isOlder = found.change == "older"
			found = found.review
		end
		if type(found) == "table" and found.result ~= nil then
			showReview(row, found)
			return
		end
		toList()
		note = { text = sentence(why or "the code could not be checked"), tone = "error" }
		redraw()
	end, REVIEW_TIMEOUT_MS)
end

local function turnOn(row)
	if row.wasOn ~= true and row.developed ~= true then
		check(row, "enable") -- the first time the user always sees what it asks for, with the switches
		return
	end
	-- the review of exactly these files was seen before, or it is your own folder
	if row.accepted == true and row.review ~= "dangerous" then
		change(row.name, { "plugins", "enable", row.name }, str(row.title) .. " is on.")
	else
		check(row, "enable")
	end
end

local function add()
	local text = noctalia.string.trim(address)
	if text == "" or acting ~= nil then
		return
	end
	acting = "+"
	note = { text = "Getting it. Its code does not run yet.", tone = "secondary" }
	redraw()
	ask({ "plugins", "add", text, "--yes" }, function(answer, why)
		acting = nil
		if answer == nil or answer.ok ~= true then
			note = { text = sentence(why or "it could not be added"), tone = "error" }
			redraw()
			return
		end
		address = ""
		addressKey += 1
		M.fetch()
		check({ name = answer.data.name, title = answer.data.name, version = answer.data.version, folder = answer.data.folder }, "enable")
	end, 320000)
end

-- Where the code can be read: the file on this computer, or the new version on the website it comes from.
local function codeAt(file, line)
	-- the older version waits in a folder of bxos; its code was readable before the update
	if isBack then
		return nil
	end
	if isUpdate then
		local site = string.match(str(current.address), "^https://[^/]+/[^/]+/[^/]+")
		if site == nil then
			return nil
		end
		site = string.gsub(site, "%.git$", "")
		local commit = str((report or {}).commit)
		if str(file) == "" then
			return function()
				noctalia.runAsync({ "xdg-open", site .. "/tree/" .. commit })
			end
		end
		local path = string.gsub(str(file), "[^%w%-%._~/]", function(c)
			return string.format("%%%02X", string.byte(c))
		end)
		return function()
			noctalia.runAsync({ "xdg-open", site .. "/blob/" .. commit .. "/" .. path .. "#L" .. math.max(1, tonumber(line) or 1) })
		end
	end
	local folder = str(current.folder)
	if folder == "" then
		return nil
	end
	if str(file) == "" then
		return function()
			noctalia.runAsync({ "xdg-open", folder })
		end
	end
	return function()
		-- less shows control characters as text, so a file cannot drive the terminal
		noctalia.runInTerminal("LESSSECURE=1 less -L -N +" .. math.max(1, math.floor(tonumber(line) or 1)) .. " -- " .. quoted(folder .. "/" .. str(file)))
	end
end

-- ---- pieces ----

local function button(key, text, onClick, variant, glyph, enabled)
	return ui.button({ key = key, text = text, glyph = glyph, variant = variant or "outline", controlSize = "sm", enabled = enabled ~= false, onClick = onClick })
end

local function badge(text, tone)
	return kit.badge(text, tone)
end

local function tile(glyph, tone)
	return ui.column({ width = 40, height = 40, radius = 10, align = "center", justify = "center", fill = tone .. "/0.18" }, { ui.glyph({ name = glyph, size = 21, color = tone }) })
end

local function heading(text)
	return ui.label({ text = string.upper(text), fontSize = 11, fontWeight = "bold", color = "on_surface_variant" })
end

-- A row of a section: { key, glyph, tone, title, sub, badge = node, onClick }
local function fact(opts)
	local kids = {
		ui.glyph({ name = opts.glyph, size = 18, color = opts.tone }),
		ui.column({ flexGrow = 1, gap = 1 }, {
			ui.label({ text = opts.title, fontSize = 13, fontWeight = "semibold", maxLines = 3 }),
			ui.label({ text = str(opts.sub), fontSize = 11, color = "on_surface_variant", maxLines = 2 }),
		}),
	}
	if opts.badge ~= nil then
		table.insert(kids, opts.badge)
	end
	if opts.onClick ~= nil then
		table.insert(kids, ui.glyph({ name = "chevron-right", size = 16, color = "on_surface_variant" }))
	end
	return ui.row({ key = opts.key, align = "center", gap = 12, paddingH = 12, paddingV = 9, radius = 12, fill = "on_surface/0.05", onClick = opts.onClick }, kids)
end

local KINDS = {
	network = { glyph = "world", heading = "Internet", verb = "Use " },
	run = { glyph = "terminal-2", heading = "Programs", verb = "Start " },
	read = { glyph = "folder", heading = "Folders", verb = "Read " },
	write = { glyph = "folder-share", heading = "Folders", verb = "Read and change " },
}

-- The kind of a permission and what it names: network, api.example.com. A folder is written as people call it.
local function parts(permission)
	local kind, what = string.match(str(permission), "^(%a+):%s*(.*)$")
	kind = string.lower(str(kind))
	what = str(what)
	if kind == "read" or kind == "write" then
		what = string.gsub(what, "^~/", "")
		what = what == "~" and "your home folder" or what
	end
	return kind, what
end

-- What a permission allows, in words: Use api.example.com.
local function words(permission)
	local kind, what = parts(permission)
	local known = KINDS[kind] or { verb = "" }
	if (kind == "read" or kind == "write") and string.sub(what, 1, 1) ~= "/" and what ~= "your home folder" then
		what = "your " .. what .. " folder"
	end
	return known.verb .. what
end

-- When something was last used. seconds: since 1970, or nil.
local function lastUse(seconds)
	local used = tonumber(seconds) or 0
	if used < 1 then
		return "Not used yet"
	end
	local minutes = math.floor((os.time() - used) / 60)
	if minutes < 1 then
		return "Last used just now"
	elseif minutes < 60 then
		return "Last used " .. minutes .. (minutes == 1 and " minute ago" or " minutes ago")
	elseif os.date("%Y-%m-%d", used) == os.date("%Y-%m-%d") then
		return "Last used today at " .. os.date("%H:%M", used)
	end
	return "Last used on " .. os.date("%Y-%m-%d", used)
end

-- A permission with a switch, or with a node of its own at the end: { key, permission, title, sub, checked, enabled, onChange, last }
local function permissionRow(opts)
	local kind = parts(opts.permission)
	return ui.row({ key = opts.key, align = "center", gap = 12, paddingH = 12, paddingV = 9, radius = 12, fill = "on_surface/0.05" }, {
		ui.glyph({ name = (KINDS[kind] or { glyph = "lock" }).glyph, size = 18, color = "secondary" }),
		ui.column({ flexGrow = 1, gap = 1 }, {
			ui.label({ text = opts.title, fontSize = 13, fontWeight = "semibold", maxLines = 2 }),
			ui.label({ text = opts.sub, fontSize = 11, color = "on_surface_variant", maxLines = 3 }),
		}),
		opts.last or kit.toggle({ key = opts.key .. "-on", checked = opts.checked, enabled = opts.enabled ~= false, onChange = opts.onChange }),
	})
end

-- A quiet line under a section, with a small picture.
local function hint(key, glyph, text)
	return ui.row({ key = key, gap = 6, align = "center", paddingH = 4, paddingV = 2 }, {
		ui.glyph({ name = glyph, size = 14, color = "on_surface_variant" }),
		ui.label({ text = text, fontSize = 11, color = "on_surface_variant", flexGrow = 1, maxLines = 3 }),
	})
end

local function megabytes(row)
	return math.ceil((tonumber(row.memory) or 0) / 1048576)
end

local function jobsOf(row)
	local jobs = list(row.jobs)
	return tonumber(jobs.count) or 0, table.concat(list(jobs.names), ", ")
end

-- Stopped by the user: it starts again at the next login. BxOS gives a reason when it stopped the plugin itself.
local function isRested(row)
	return row.state == "stopped" and str(row.error) == ""
end

local function noteRow()
	return ui.row({ key = "plug-note", align = "center", gap = 8, paddingH = 12, paddingV = 8, radius = 12, fill = note.tone .. "/0.14" }, {
		ui.glyph({ name = note.tone == "error" and "alert-circle" or "info-circle", size = 16, color = note.tone }),
		ui.label({ text = note.text, fontSize = 12, flexGrow = 1, maxLines = 4 }),
		ui.button({ key = "plug-note-close", glyph = "close", variant = "ghost", controlSize = "sm", onClick = function()
			note = nil
			redraw()
		end }),
	})
end

-- The line with a way back that starts every view but the list. It goes to the list, or runs onBack.
local function back(title, sub, glyph, onBack)
	return ui.row({ key = "plug-back", align = "center", gap = 10 }, {
		ui.button({ key = "plug-back-button", glyph = "arrow-left", variant = "ghost", controlSize = "sm", tooltip = onBack ~= nil and "Back" or "Back to the plugins", onClick = onBack or toList }),
		tile(glyph, "primary"),
		ui.column({ flexGrow = 1, gap = 1 }, {
			ui.label({ text = title, fontSize = 15, fontWeight = "bold", maxLines = 1 }),
			ui.label({ text = sub, fontSize = 11, color = "on_surface_variant", maxLines = 2 }),
		}),
	})
end

-- ---- the list on screen ----

local function openPage(row)
	current = row
	note = nil
	confirming = nil
	goTo("page")
end

-- Starts or stops a plugin, or all ("*"). The bar stays as it is, so the panel stays open.
local function act(what, name, doneText)
	acting = name
	note = nil
	redraw()
	local args = { "plugins", what }
	if name ~= "*" then
		table.insert(args, name)
	end
	table.insert(args, "--yes")
	ask(args, function(answer)
		finish(answer, doneText)
		M.fetch()
		redraw()
	end, 120000)
end

-- Asks first when jobs would be interrupted, and always before all plugins start again.
local function confirm(what, row)
	if row ~= nil and jobsOf(row) == 0 then
		act(what, row.name, str(row.title) .. (what == "stop" and " is stopped." or " started again."))
		return
	end
	confirming = { what = what, name = row ~= nil and row.name or "*" }
	note = nil
	goTo("confirm")
	M.fetch()
end

local function start(row)
	act("restart", row.name, str(row.title) .. " is running.")
end

-- Allows or blocks permissions; done() afterwards.
local function decide(row, permissions, isGiven, done)
	isDeciding = true
	note = nil
	redraw()
	ask({ "plugins", isGiven and "allow" or "deny", row.name, table.concat(permissions, ","), "--yes" }, function(answer, why)
		isDeciding = false
		if answer == nil or answer.ok ~= true then
			note = { text = sentence(why or "that did not work"), tone = "error" }
		else
			row.blocked = list(answer.data.blocked)
			if done ~= nil then
				done()
			end
		end
		M.fetch()
		redraw()
	end, 60000)
end

local function openSettings(row)
	current = row
	settings = nil
	drafts = {}
	settingsKey += 1
	openSecret = nil
	isRemoving = false
	note = nil
	view = "settings"
	local mine = work.next()
	redraw()
	if row.state ~= "running" then
		return
	end
	ask({ "plugins", "settings", row.name }, function(answer, why)
		if not work.isCurrent(mine) then
			return
		end
		if answer == nil or answer.ok ~= true then
			note = { text = sentence(why or "the settings could not be read"), tone = "error" }
		else
			settings = list(answer.data.settings)
		end
		redraw()
	end)
end

local function openLog(row)
	current = row
	logData = nil
	note = nil
	view = "log"
	local mine = work.next()
	redraw()
	ask({ "plugins", "log", row.name }, function(answer, why)
		if not work.isCurrent(mine) then
			return
		end
		logData = answer ~= nil and answer.ok == true and answer.data or { lines = {}, stopped = sentence(why or "the log could not be read") }
		redraw()
	end)
end

local function readChecks()
	ask({ "plugins", "checks" }, function(answer)
		if answer ~= nil and answer.ok == true then
			checks = answer.data
		end
		redraw()
	end)
end

local function pluginCard(row)
	local state = str(row.state)
	local ready = str(list(row.available).version)
	local blocked = state == "off" and row.review == "dangerous"
	local rested = isRested(row)
	local isOn = state == "running" or state == "waiting" or state == "failed" or rested
	local undecided = list(row.undecided)
	local tone = isOn and "primary" or "on_surface_variant"
	local sub = sentence(row.adds)
	local subTone = "on_surface_variant"
	local fill = "on_surface/0.06"
	local action, more = nil, nil -- the buttons of the second line, and the words before them
	if state == "running" then
		sub = "Running, " .. megabytes(row) .. " MB"
		subTone = "primary"
	end
	if rested then
		sub = "Stopped by you"
		action = { button("start-" .. row.name, "Start", function() start(row) end, "outline", "player-play", acting == nil) }
	elseif state == "stopped" or state == "failed" then
		tone, subTone, fill = "error", "error", "error/0.12"
		sub = (state == "stopped" and "Turned off by BxOS: " or "It does not run: ") .. str(row.error)
		action = {
			button("log-" .. row.name, "Open log", function() openLog(row) end, "ghost"),
			button("again-" .. row.name, "Try again", function() turnOn(row) end, "outline", nil, acting == nil),
		}
	elseif blocked then
		sub = "Off: blocked by the review"
		action = { button("why-" .. row.name, "Why", function() check(row, "enable") end) }
	elseif #undecided > 0 and isOn then
		fill = "tertiary/0.14"
		local _, first = parts(undecided[1].permission)
		more = { "lock", "Wants something new: " .. first .. (#undecided > 1 and (" and " .. (#undecided - 1) .. " more") or "") }
		action = { button("look-" .. row.name, "Look", function()
			current = row
			note = nil
			goTo("wants")
		end, "primary") }
	elseif ready ~= "" then
		fill = "tertiary/0.14"
		-- semantic versions: a higher first number says that something works differently
		more = { "sparkles", ready .. (str(row.available.change) == "major" and " is ready, a major version" or " is ready") }
		action = { button("update-" .. row.name, "Review", function() check(row, "update") end, "primary") }
	elseif state == "paused" then
		sub = "Paused with your other plugins"
	elseif state == "waiting" then
		sub = "Waits for the BxOS service"
	end
	if sub == "" then
		sub = str(row.description)
	end
	local name = {
		ui.label({ text = str(row.title), fontSize = 14, fontWeight = "bold", maxLines = 1 }),
		ui.label({ text = str(row.version), fontSize = 12, color = "on_surface_variant", maxLines = 1 }),
	}
	if blocked then
		table.insert(name, badge("Dangerous", "error"))
	end
	if row.developed == true then
		table.insert(name, badge("Your folder"))
	end
	if row.kept == true then
		table.insert(name, ui.glyph({ name = "pin", size = 14, color = "primary" }))
		table.insert(name, badge("Kept"))
	end
	local top = {
		tile(str(row.icon) ~= "" and row.icon or "puzzle", tone),
		ui.column({ flexGrow = 1, gap = 2 }, {
			ui.row({ gap = 8, align = "center" }, name),
			ui.label({ text = (acting == row.name or acting == "*") and "Working..." or sub, fontSize = 12, color = subTone, maxLines = 3 }),
		}),
		ui.button({ key = "gear-" .. row.name, glyph = "settings", variant = "ghost", controlSize = "sm", tooltip = "What it may use, its settings and remove", onClick = function() openPage(row) end }),
		kit.toggle({ key = "on-" .. row.name, checked = isOn, enabled = acting == nil, onChange = function(v)
			if v then
				turnOn(row)
			else
				change(row.name, { "plugins", "disable", row.name }, str(row.title) .. " is off.")
			end
		end }),
	}
	local lines = { ui.row({ key = "top-" .. row.name, align = "center", gap = 12 }, top) }
	if action ~= nil then
		local second = { ui.spacer({ flexGrow = 1 }) }
		if more ~= nil then
			second = {
				ui.glyph({ name = more[1], size = 14, color = "tertiary" }),
				ui.label({ text = more[2], fontSize = 12, color = "tertiary", flexGrow = 1, maxLines = 2 }),
			}
		end
		for _, one in ipairs(action) do
			table.insert(second, one)
		end
		table.insert(lines, ui.row({ key = "second-" .. row.name, align = "center", gap = 6 }, second))
	end
	return ui.column({ key = "plugin-" .. row.name, gap = 8, paddingH = 12, paddingV = 10, radius = 14, fill = fill }, lines)
end

-- Turns all plugins off, or the ones that were on back on.
function allButton(rows)
	if (tonumber(data.paused) or 0) > 0 then
		return button("plug-resume", "Turn back on", function()
			change("*", { "plugins", "resume" }, "Your plugins are on again.")
		end, "primary", "player-play", acting == nil)
	end
	local on = 0
	for _, row in ipairs(rows) do
		if row.state == "running" or row.state == "waiting" or row.state == "failed" then
			on += 1
		end
	end
	return button("plug-pause", "Turn all off", function()
		change("*", { "plugins", "pause" }, "All plugins are off, also after a restart. Turn back on starts the same ones.")
	end, "ghost", "player-pause", acting == nil and on > 0)
end

local function listBody(items)
	if data == nil then
		table.insert(items, ui.column({ key = "plug-wait", paddingV = 16, align = "center", gap = 6 }, {
			ui.glyph({ name = err ~= nil and "alert-triangle" or "loader", size = 20, color = err ~= nil and "error" or "primary" }),
			ui.label({ text = err or "Reading your plugins...", fontSize = 12, color = "on_surface_variant", maxLines = 4 }),
		}))
		return
	end
	local rows = list(data.plugins)
	if #rows > 0 and data.running == false then
		table.insert(items, ui.row({ key = "plug-service", align = "center", gap = 10, paddingH = 12, paddingV = 10, radius = 12, fill = "tertiary/0.14" }, {
			ui.glyph({ name = "alert-triangle", size = 18, color = "tertiary" }),
			ui.label({ text = "Plugins do not run now: the BxOS service is not running.", fontSize = 12, flexGrow = 1, maxLines = 2 }),
			button("plug-service-start", "Start it", function()
				terminal({ commandLine({ "scheduler", "install", "--yes" }) })
				panel.close()
			end),
		}))
	end
	if #rows == 0 then
		table.insert(items, ui.column({ key = "plug-empty", paddingV = 18, align = "center", gap = 8 }, {
			ui.glyph({ name = "puzzle", size = 30, color = "primary" }),
			ui.label({ text = "No plugins yet", fontSize = 15, fontWeight = "bold" }),
			ui.label({ text = "A plugin adds widgets, panels and commands. Boxy or you check its code before it runs.", fontSize = 12, color = "on_surface_variant", textAlign = "center", maxLines = 3 }),
		}))
	else
		local cards = {}
		for _, row in ipairs(rows) do
			table.insert(cards, pluginCard(row))
		end
		table.insert(items, ui.scroll({ key = "plug-list", flexGrow = 1, gap = 8 }, cards))
	end
	table.insert(items, ui.row({ key = "plug-add", align = "center", gap = 8 }, {
		ui.input({ key = "plug-address-" .. addressKey, value = address, placeholder = "owner/repository or a git address", fontSize = 13, flexGrow = 1, onChange = function(v)
			address = v or ""
		end, onSubmit = add }),
		button("plug-add-button", acting == "+" and "Getting it" or "Add", add, "primary", "plus", acting == nil),
	}))
	table.insert(items, ui.label({ key = "plug-add-hint", text = "Add @1.2.0 for one version. Without it you get the newest.", fontSize = 11, color = "on_surface_variant", maxLines = 1 }))
	table.insert(items, ui.row({ key = "plug-more", align = "center", gap = 6 }, {
		button("plug-checks", "Plugin checks", function()
			note = nil
			goTo("checks")
			readChecks()
		end, "ghost", "shield-check"),
		ui.spacer({ flexGrow = 1 }),
		button("plug-restart", "Restart all", function() confirm("restart", nil) end, "ghost", "reload", acting == nil and data.running ~= false and #rows > 0),
		allButton(rows),
		button("plug-look", "Updates", function()
			lookedMs = -LOOK_MS
			look(true)
			note = { text = "Asking the repositories for new versions.", tone = "secondary" }
			redraw()
		end, "ghost", "refresh", #rows > 0),
	}))
end

-- ---- the checking on screen ----

local function busyBody(items)
	local reads = checks ~= nil and checks.ai == true and checks.ready == true
	local seconds = math.floor((noctalia.nowMs() - busySince) / 1000)
	table.insert(items, ui.column({ key = "plug-busy", align = "center", gap = 10, paddingV = 22 }, {
		ui.column({ width = 76, height = 76, radius = 38, align = "center", justify = "center", fill = "secondary/0.18" }, { ui.glyph({ name = reads and "robot" or "shield-search", size = 36, color = "secondary" }) }),
		ui.label({ text = reads and "Boxy is reading the code" or "Checking the code", fontSize = 19, fontWeight = "bold" }),
		ui.label({ text = str(current.title) .. " " .. (wanted ~= "" and wanted or isUpdate and str(list(current.available).version) or isBack and str(list(current.previous).version) or str(current.version)) .. (seconds > 2 and (", " .. seconds .. " seconds") or ""), fontSize = 13, color = "on_surface_variant" }),
		ui.label({ text = reads and "This can take a few minutes. The result is kept, so you can close this panel." or "Nothing runs before you have seen the result.", fontSize = 12, color = "on_surface_variant", textAlign = "center", maxLines = 2 }),
	}))
	table.insert(items, ui.button({ key = "plug-cancel", text = "Cancel", variant = "outline", onClick = toList }))
end

-- ---- the review on screen ----

-- What the circle, its words and the colour of the review are.
local function verdictOf(r)
	local boxy = list(r.boxy)
	local says = str(boxy.verdict)
	if says == "no" then
		return { glyph = "close", tone = "error", title = "Boxy says no", text = str(boxy.summary) }
	end
	if r.result == "dangerous" then
		return { glyph = "close", tone = "error", title = "Blocked by the safety rules", text = "The code does something that a plugin must not do." }
	end
	if says == "yes" then
		if r.result == "careful" then
			return { glyph = "check", tone = "tertiary", title = "Boxy says yes, but look at this", text = str(boxy.summary) }
		end
		return { glyph = "check", tone = "primary", title = "Boxy says yes", text = str(boxy.summary) }
	end
	if boxy.reviewed == true then
		return { glyph = "help", tone = "tertiary", title = "Boxy cannot say yes or no", text = str(boxy.summary) }
	end
	return { glyph = "user-question", tone = "tertiary", title = "You decide", text = "Boxy did not read this code: " .. str(boxy.reason) .. ". Only the fixed safety rules were used." }
end

-- Lines of release notes, with a title when there is one.
local function noteLines(lines, title, most)
	local out = {}
	if title ~= "" then
		table.insert(out, ui.label({ text = title, fontSize = 12, fontWeight = "bold" }))
	end
	for i, line in ipairs(list(lines)) do
		if i > most then
			table.insert(out, ui.label({ text = "...", fontSize = 12, color = "on_surface_variant" }))
			break
		end
		table.insert(out, ui.label({ text = str(line), fontSize = 12, maxLines = 4 }))
	end
	return out
end

local function reviewBody(items)
	local r = report
	local boxy = list(r.boxy)
	local v = verdictOf(r)
	local blocked = r.result == "dangerous"
	local rows = {}
	table.insert(rows, ui.column({ key = "rev-top", align = "center", gap = 8, paddingV = 16, paddingH = 20, radius = 16, fill = v.tone .. "/0.14" }, {
		ui.column({ width = 72, height = 72, radius = 36, align = "center", justify = "center", fill = v.tone .. "/0.25" }, {
			ui.column({ width = 58, height = 58, radius = 29, align = "center", justify = "center", fill = v.tone }, { ui.glyph({ name = v.glyph, size = 26, color = "on_" .. v.tone }) }),
		}),
		ui.label({ text = v.title, fontSize = 20, fontWeight = "bold", textAlign = "center" }),
		ui.label({ text = v.text, fontSize = 13, color = "on_surface_variant", textAlign = "center", maxLines = 6 }),
	}))

	if isBack or isOlder then
		table.insert(rows, fact({ key = "rev-settings", glyph = "settings", tone = "tertiary", title = "Your settings stay", sub = isOlder and "This older version may not understand a setting that is new" or "They are used by the other version too" }))
	end

	-- what the author wrote, as plain text
	if #news > 0 then
		table.insert(rows, heading("What is new, from the author"))
		for i, one in ipairs(news) do
			table.insert(rows, ui.column({ key = "news-" .. i, gap = 4, paddingH = 12, paddingV = 10, radius = 12, fill = "on_surface/0.05" }, noteLines(one.notes, #news > 1 and str(one.version) or "", 12)))
		end
	end

	-- what it asks for; what is new in an update comes before what was there
	local title = str(r.name) == str(current.name) and str(current.title) or str(r.name)
	local isFirst = not isUpdate and not isBack
	local fresh, known = {}, {}
	for _, p in ipairs(list(r.permissions)) do
		table.insert((not isFirst and table.find(list(current.permissions), p) == nil) and fresh or known, p)
	end
	local function wish(p, i, isNew)
		local reason = str(list(r.reasons)[p])
		local last = nil
		if isNew then
			last = badge("new", "tertiary")
		elseif not isFirst then
			local allowed = table.find(list(current.blocked), p) == nil
			last = ui.glyph({ name = allowed and "check" or "lock", size = 16, color = allowed and "primary" or "on_surface_variant" })
		end
		return permissionRow({ key = (isNew and "wish-new-" or "wish-") .. i, permission = p, title = words(p), sub = reason ~= "" and reason or "The plugin does not say what for", last = last, checked = choices[p] == true, enabled = not blocked, onChange = function(v)
			choices[p] = v
			redraw()
		end })
	end
	if #fresh > 0 then
		table.insert(rows, heading("New in " .. str(r.version) .. ", blocked until you allow it"))
		for i, p in ipairs(fresh) do
			table.insert(rows, wish(p, i, true))
		end
	end
	table.insert(rows, heading(isFirst and (title .. " may") or "As before"))
	for i, p in ipairs(known) do
		table.insert(rows, wish(p, i, false))
	end
	table.insert(rows, fact({ key = "may-own", glyph = "device-floppy", tone = "primary", title = "Keep files in its own folder", sub = #list(r.permissions) > 0 and "Every plugin may do that" or "It asks for nothing else" }))

	-- what the code tries without asking for it
	local network = list(r.network)
	for i, h in ipairs(list(network.hosts)) do
		if h.listed ~= true then
			table.insert(rows, fact({ key = "host-" .. i, glyph = "world-x", tone = "error", title = str(h.host) .. " is blocked", sub = "Its code contacts this website, and the plugin does not ask for it", badge = h.new == true and badge("new", "tertiary") or nil }))
		end
	end
	if network.unknown == true then
		table.insert(rows, fact({ key = "host-unknown", glyph = "world-question", tone = "tertiary", title = "An address that is only known while it runs", sub = "BxOS opens it only when it is one of the websites above" }))
	end

	-- why
	local why = {}
	for _, level in ipairs({ "dangerous", "careful" }) do
		for _, source in ipairs({ list(r.checks), list(boxy.findings) }) do
			for _, f in ipairs(source) do
				if f.level == level and f.text ~= "Says no to this plugin" then
					table.insert(why, f)
				end
			end
		end
	end
	if #why > 0 then
		table.insert(rows, heading(blocked and "Why" or "Look at this"))
	end
	for i, f in ipairs(why) do
		if i > 40 then
			table.insert(rows, ui.label({ key = "why-more", text = "and " .. (#why - 40) .. " more: bxos plugins review " .. str(r.name), fontSize = 11, color = "on_surface_variant" }))
			break
		end
		local place = str(f.file) ~= "" and (str(f.file) .. ((tonumber(f.line) or 0) > 0 and (", line " .. math.floor(tonumber(f.line) or 0)) or "")) or "The whole plugin"
		table.insert(rows, fact({ key = "why-" .. i, glyph = "file-code", tone = f.level == "dangerous" and "error" or "tertiary", title = sentence(f.text), sub = place, onClick = str(f.file) ~= "" and codeAt(f.file, f.line) or nil }))
	end

	table.insert(rows, hint("rev-sandbox", "shield-lock", "It runs in its own sandbox and sees nothing else on your computer. You can change this at any time."))
	table.insert(rows, hint("rev-reader", "cpu", boxy.reviewed == true and ("Read by " .. str(boxy.model) .. (str(boxy.place) == "this computer" and " on this computer" or (" at " .. str(boxy.place))) .. ". Boxy can be wrong.") or "The review lowers the risk. It does not prove that a plugin is safe."))

	table.insert(items, back(str(r.name) == str(current.title) and str(r.name) or str(current.title), (isUpdate or isBack) and ("Version " .. oldVersion .. ((isBack or isOlder) and " back to " or " to ") .. str(r.version)) or ("Version " .. str(r.version)), str(current.icon) ~= "" and current.icon or "puzzle"))
	table.insert(items, ui.scroll({ key = "rev-scroll", flexGrow = 1, gap = 8 }, rows))
	local buttons = {}
	local code = codeAt("", 0)
	local left = isOlder and (" " .. oldVersion .. " is not offered again, only a higher version.") or ""
	if blocked then
		if code ~= nil then
			table.insert(buttons, ui.button({ key = "rev-code", text = "Show the code", variant = "outline", flexGrow = 1, onClick = code }))
		end
		table.insert(buttons, ui.button({ key = "rev-keep", text = (isUpdate or isBack) and ("Keep " .. oldVersion) or "Keep it off", variant = "primary", flexGrow = 1, onClick = toList }))
	else
		table.insert(buttons, ui.button({ key = "rev-not", text = (isUpdate or isBack) and ("Keep " .. oldVersion) or "Not now", variant = "outline", flexGrow = 1, onClick = toList }))
		table.insert(buttons, ui.button({ key = "rev-yes", text = isUpdate and ((isOlder and "Use " or "Update to ") .. str(r.version)) or isBack and ("Go back to " .. str(r.version)) or "Turn on", variant = "primary", flexGrow = 1, onClick = function()
			if isUpdate then
				change(current.name, { "plugins", "update", wanted ~= "" and (current.name .. "@" .. wanted) or current.name }, str(current.title) .. (isOlder and " is now " or " is updated to ") .. str(r.version) .. "." .. left)
			elseif isBack then
				change(current.name, { "plugins", "back", current.name }, str(current.title) .. " is " .. str(r.version) .. " again." .. left)
			else
				local args = { "plugins", "enable", current.name }
				local without = {}
				for _, p in ipairs(list(r.permissions)) do
					if choices[p] ~= true then
						table.insert(without, p)
					end
				end
				if #list(r.permissions) > 0 then
					table.insert(args, "--without=" .. (#without > 0 and table.concat(without, ",") or "none"))
				end
				change(current.name, args, str(current.title) .. " is on.")
			end
		end }))
	end
	table.insert(items, ui.row({ key = "rev-buttons", gap = 8 }, buttons))
end

-- ---- the versions on screen ----

local function openVersions(row)
	current = row
	versions = nil
	openVersion = nil
	note = nil
	view = "versions"
	local mine = work.next()
	redraw()
	ask({ "plugins", "versions", row.name }, function(answer, why)
		if not work.isCurrent(mine) then
			return
		end
		if answer == nil or answer.ok ~= true then
			note = { text = sentence(why or "the versions could not be read"), tone = "error" }
			versions = { versions = {} }
		else
			versions = answer.data
			-- the notes of the newest version are what people come for
			for _, one in ipairs(list(versions.versions)) do
				if one.new == true and #list(one.notes) > 0 then
					openVersion = one.version
					break
				end
			end
		end
		redraw()
	end, 60000)
end

-- Stays on this version, or not any more. One change at a time; a click while one is saved only draws the switch again.
local isKeeping = false
local function setKept(on)
	if isKeeping or versions == nil then
		redraw()
		return
	end
	isKeeping = true
	local row, mine = current, versions
	local args = { "plugins", "keep", row.name, "--yes" }
	if not on then
		table.insert(args, "--off")
	end
	mine.kept = on
	redraw()
	ask(args, function(answer, why)
		isKeeping = false
		if answer == nil or answer.ok ~= true then
			mine.kept = not on
			if view == "versions" and versions == mine then
				note = { text = sentence(why or "that did not work"), tone = "error" }
			end
		end
		M.fetch()
		redraw()
	end)
end

local function versionCard(one)
	local version = str(one.version)
	local hasNotes = #list(one.notes) > 0
	local isOpen = openVersion == version
	local isOn = one.on == true
	local glyph, tone = "history", "on_surface_variant"
	local mark = nil
	if isOn then
		glyph, tone, mark = "circle-check", "primary", badge("On now")
	elseif one.test == true then
		glyph, tone, mark = "flask", "secondary", badge("Test version", "secondary")
	elseif one.new == true then
		glyph, tone, mark = "sparkles", "tertiary", badge("New", "tertiary")
	end
	local function review()
		check(current, "update", version)
	end
	local day = str(one.day)
	local top = {
		ui.glyph({ name = glyph, size = 18, color = tone }),
		ui.column({ flexGrow = 1, gap = 1 }, {
			ui.label({ text = version, fontSize = 13, fontWeight = "semibold", maxLines = 1 }),
			ui.label({ text = hasNotes and day or (day ~= "" and (day .. ", no release notes") or "No release notes"), fontSize = 11, color = "on_surface_variant", maxLines = 1 }),
		}),
	}
	if mark ~= nil then
		table.insert(top, mark)
	end
	if hasNotes then
		table.insert(top, ui.glyph({ name = isOpen and "chevron-up" or "chevron-down", size = 16, color = "on_surface_variant" }))
	elseif not isOn then
		table.insert(top, button("version-review-" .. version, "Review", review, "outline", nil, acting == nil))
	end
	local kids = { ui.row({ align = "center", gap = 12 }, top) }
	if isOpen and hasNotes then
		table.insert(kids, ui.column({ gap = 4, paddingH = 30 }, noteLines(one.notes, "", 12)))
		local actions = { button("version-page-" .. version, "All notes on GitHub", function()
			noctalia.runAsync({ "xdg-open", str(one.page) })
		end, "ghost", "external-link"), ui.spacer({ flexGrow = 1 }) }
		if not isOn then
			table.insert(actions, button("version-get-" .. version, one.new == true and "Review and update" or ("Review " .. version), review, "primary", nil, acting == nil))
		end
		table.insert(kids, ui.row({ align = "center", gap = 6 }, actions))
	end
	return ui.column({ key = "version-" .. version, gap = 8, paddingH = 12, paddingV = 10, radius = 12, fill = isOn and "primary/0.12" or "on_surface/0.05", onClick = hasNotes and function()
		openVersion = not isOpen and version or nil
		redraw()
	end or nil }, kids)
end

local function versionsBody(items)
	table.insert(items, back(str(current.title), "Versions", str(current.icon) ~= "" and current.icon or "puzzle", toPage))
	if versions == nil then
		table.insert(items, ui.label({ key = "versions-wait", text = "Asking for its versions...", fontSize = 13, color = "on_surface_variant" }))
		return
	end
	if str(versions.version) == "" then
		return
	end
	table.insert(items, kit.toggleRow({ label = "Keep this version", hint = versions.kept == true and ("You stay on " .. str(versions.version) .. " until you turn this off") or "BxOS stops telling you about new versions", checked = versions.kept == true, onChange = setKept }))
	table.insert(items, heading("All versions"))
	local cards = {}
	for _, one in ipairs(list(versions.versions)) do
		table.insert(cards, versionCard(one))
	end
	table.insert(items, ui.scroll({ key = "versions-list", flexGrow = 1, gap = 8 }, cards))
	if str(versions.note) ~= "" then
		table.insert(items, ui.label({ key = "versions-note", text = str(versions.note), fontSize = 11, color = "on_surface_variant", textAlign = "center", maxLines = 2 }))
	end
end

-- ---- the settings on screen ----

-- Saves one value; done(ok) afterwards.
local function save(one, value, done)
	ask({ "plugins", "settings", current.name, one.name, "--value=" .. str(value), "--yes" }, function(answer, why)
		if answer ~= nil and answer.ok == true then
			one.value = answer.data.value
			drafts[one.name] = nil
			note = nil
		else
			note = { text = sentence(why or "it could not be saved"), tone = "error" }
		end
		redraw()
		if done ~= nil then
			done(answer ~= nil and answer.ok == true)
		end
	end)
end

-- Saves what was typed, one after the other, then goes back; a value that is not accepted stays on screen with the reason.
local function saveAll()
	for _, one in ipairs(settings or {}) do
		if one.type ~= "secret" and drafts[one.name] ~= nil and str(drafts[one.name]) ~= str(one.value) then
			save(one, drafts[one.name], function(ok)
				if ok then
					saveAll()
				end
			end)
			return
		end
	end
	toPage()
end

-- A secret goes to `bxos secrets` through a file in the private runtime folder, never on a command line.
local function saveSecret(one)
	local value = str(drafts[one.name])
	if value == "" then
		return
	end
	noctalia.runAsync({ "sh", "-c", 'printf %s "$XDG_RUNTIME_DIR"' }, function(res)
		local folder = noctalia.string.trim(res.stdout or "")
		local file = folder .. "/bxos-plugin-" .. tostring(noctalia.nowMs()) .. ".tmp"
		if folder == "" or not noctalia.writeFile(file, value .. "\n") then
			note = { text = "Could not hand the key over safely.", tone = "error" }
			redraw()
			return
		end
		drafts[one.name] = nil
		bxos.run({ "secrets", "set", one.secret, "--from-file=" .. file }, function(ok, why)
			noctalia.removeFile(file)
			if ok then
				one.value = true
				openSecret = nil
				note = nil
			else
				note = { text = sentence(why), tone = "error" }
			end
			redraw()
		end)
	end, 5000)
end

local function settingRow(one)
	local key = "set-" .. settingsKey .. "-" .. one.name
	local label = ui.label({ text = str(one.label), fontSize = 12, color = "on_surface_variant", maxLines = 2 })
	if one.type == "boolean" then
		return ui.row({ key = key, align = "center", gap = 10, paddingV = 2 }, {
			ui.label({ text = str(one.label), fontSize = 13, flexGrow = 1, maxLines = 2 }),
			kit.toggle({ checked = one.value == true, onChange = function(v) save(one, v and "true" or "false") end }),
		})
	end
	if one.type == "choice" then
		local choices = {}
		for i, c in ipairs(list(one.choices)) do
			local on = str(c) == str(one.value)
			table.insert(choices, ui.button({ key = key .. "-" .. i, text = sentence(c), variant = on and "primary" or "outline", selected = on, controlSize = "sm", flexGrow = 1, onClick = function() save(one, c) end }))
		end
		return ui.column({ key = key, gap = 5 }, { label, #choices > 4 and ui.column({ gap = 4 }, kit.grid({ items = choices, columns = 4 })) or ui.row({ gap = 6 }, choices) })
	end
	if one.type == "secret" then
		local isOpen = openSecret == one.name
		local field = isOpen and ui.input({ key = key, value = "", password = true, placeholder = "Paste the new key", fontSize = 13, flexGrow = 1, focus = true, onChange = function(v) drafts[one.name] = v or "" end, onSubmit = function() saveSecret(one) end })
			or ui.row({ flexGrow = 1, paddingH = 12, paddingV = 8, radius = 10, fill = "on_surface/0.06" }, { ui.label({ text = one.value == true and "••••••••••••" or "Not set", fontSize = 13, color = "on_surface_variant" }) })
		return ui.column({ key = key .. "-secret", gap = 5 }, {
			ui.row({ gap = 6 }, { label, ui.label({ text = "kept in your keyring", fontSize = 12, color = "on_surface_variant/0.7" }) }),
			ui.row({ gap = 8, align = "center" }, { field, button(key .. "-change", isOpen and "Save" or "Change", function()
				if isOpen then
					saveSecret(one)
				else
					openSecret = one.name
					redraw()
				end
			end) }),
		})
	end
	local hints = { color = "A color such as #FF8800", file = "The path of a file", folder = "The path of a folder" }
	return ui.column({ key = key .. "-text", gap = 5 }, {
		label,
		ui.input({ key = key, value = str(drafts[one.name] or one.value), placeholder = hints[one.type] or "", fontSize = 13, width = one.type == "number" and 140 or nil, onChange = function(v) drafts[one.name] = v or "" end, onSubmit = function()
			if drafts[one.name] ~= nil then
				save(one, drafts[one.name])
			end
		end }),
	})
end

local function settingsBody(items)
	local running = current.state == "running"
	table.insert(items, back(str(current.title), "Settings", str(current.icon) ~= "" and current.icon or "puzzle", toPage))
	local rows = {}
	if not running then
		table.insert(rows, ui.label({ key = "set-off", text = "Turn it on to change its settings.", fontSize = 13, color = "on_surface_variant" }))
	elseif settings == nil then
		table.insert(rows, ui.label({ key = "set-wait", text = note == nil and "Reading the settings..." or "", fontSize = 13, color = "on_surface_variant" }))
	elseif #settings == 0 then
		table.insert(rows, ui.label({ key = "set-none", text = "This plugin has no settings.", fontSize = 13, color = "on_surface_variant" }))
	else
		for _, one in ipairs(settings) do
			table.insert(rows, settingRow(one))
		end
	end
	if #rows > 5 then
		table.insert(items, ui.scroll({ key = "set-scroll", flexGrow = 1, gap = 12 }, rows))
	else
		table.insert(items, ui.column({ key = "set-rows", gap = 12 }, rows))
	end
	local changed = false
	for _, one in ipairs(settings or {}) do
		changed = changed or (one.changed == true and one.type ~= "secret")
	end
	local buttons = {}
	if running and #(settings or {}) > 0 then
		table.insert(buttons, button("set-reset", "Reset all", function()
			local row = current
			ask({ "plugins", "settings", row.name, "--reset", "--yes" }, function(answer, why)
				openSettings(row)
				if answer == nil or answer.ok ~= true then
					note = { text = sentence(why or "that did not work"), tone = "error" }
					redraw()
				end
			end)
		end, "ghost", "restore", changed))
	end
	table.insert(buttons, ui.spacer({ flexGrow = 1 }))
	table.insert(buttons, button("set-done", "Done", saveAll, "primary"))
	table.insert(items, ui.row({ key = "set-buttons", align = "center", gap = 6 }, buttons))
end

-- ---- one plugin on screen ----

-- What it does now, with Stop and Restart, or Start.
local function stateCard(row)
	local free = acting == nil
	local count, names = jobsOf(row)
	local tasks = #list(row.tasks)
	local glyph, tone, title, sub = "player-pause", "on_surface_variant", "Off", "Turn it on in the list of plugins"
	local buttons = {}
	if acting == row.name then
		glyph, tone, title, sub = "loader", "secondary", "Working...", "One moment"
	elseif row.state == "running" then
		glyph, tone, title = "circle-check", "primary", "Running"
		sub = megabytes(row) .. " of 128 MB" .. (tasks > 0 and (", " .. tasks .. (tasks == 1 and " timed task" or " timed tasks")) or "")
		if count > 0 then
			sub = sub .. ". Working on: " .. names
		end
		buttons = {
			button("page-stop", "Stop", function() confirm("stop", row) end, "outline", "player-stop", free),
			button("page-restart", "Restart", function() confirm("restart", row) end, "outline", "reload", free),
		}
	elseif isRested(row) then
		glyph, title, sub = "player-stop", "Stopped by you", "It starts again when you log in next time"
		buttons = { button("page-start", "Start", function() start(row) end, "primary", "player-play", free) }
	elseif row.state == "stopped" or row.state == "failed" then
		glyph, tone, title, sub = "alert-circle", "error", row.state == "stopped" and "Turned off by BxOS" or "It does not run", sentence(row.error)
		buttons = { button("page-again", "Try again", function() turnOn(row) end, "outline", nil, free) }
	elseif row.state == "waiting" then
		title, sub = "Waiting", "The BxOS service is not running"
	elseif row.state == "paused" then
		title, sub = "Paused", "Turned off with your other plugins"
	end
	local kids = {
		ui.glyph({ name = glyph, size = 20, color = tone }),
		ui.column({ flexGrow = 1, gap = 1 }, {
			ui.label({ text = title, fontSize = 13, fontWeight = "semibold", maxLines = 1 }),
			ui.label({ text = sub, fontSize = 11, color = "on_surface_variant", maxLines = 4 }),
		}),
	}
	for _, one in ipairs(buttons) do
		table.insert(kids, one)
	end
	return ui.row({ key = "page-state", align = "center", gap = 10, paddingH = 12, paddingV = 10, radius = 14, fill = tone .. "/0.14" }, kids)
end

-- What a permission is for, and when it was used.
local function aboutPermission(row, p)
	local kind = parts(p)
	local reason = str(list(row.reasons)[p])
	local text = reason ~= "" and reason or "The plugin does not say what for."
	if string.sub(text, -1) ~= "." then
		text = text .. "."
	end
	if kind == "read" then
		return text .. " It cannot change anything there."
	elseif kind == "write" then
		return text .. " It may change and delete files there."
	end
	return text .. " " .. lastUse(list(row.used)[p])
end

local function pageBody(items)
	local row = current
	table.insert(items, back(str(row.title), str(row.version), str(row.icon) ~= "" and row.icon or "puzzle"))
	table.insert(items, stateCard(row))
	if isRested(row) then
		table.insert(items, hint("page-rested", "info-circle", "Its widget stays on the bar, grey. To keep a plugin off, use the switch in the list."))
	end
	local rows = {}
	local canChoose = row.wasOn == true and row.developed ~= true
	local last = ""
	for _, kind in ipairs({ "network", "run", "read", "write" }) do
		for i, p in ipairs(list(row.permissions)) do
			local own, what = parts(p)
			if own == kind then
				if KINDS[kind].heading ~= last then
					last = KINDS[kind].heading
					table.insert(rows, heading(last))
				end
				local isAllowed = table.find(list(row.blocked), p) == nil
				table.insert(rows, permissionRow({ key = "page-may-" .. i, permission = p, title = what, sub = aboutPermission(row, p), last = row.developed == true and badge("allowed") or nil, checked = canChoose and isAllowed, enabled = canChoose and not isDeciding, onChange = function(v)
					decide(row, { p }, v)
				end }))
			end
		end
	end
	if #rows > 0 and not canChoose then
		table.insert(rows, hint("page-choose", "info-circle", row.developed == true and "This is your own folder, so it may use all its plugin.json asks for." or "You choose what it may use when you turn it on."))
	end
	table.insert(rows, hint("page-closed", "shield-lock", (#list(row.permissions) > 0 and "Everything else is closed" or "It asks for nothing. All of this is closed") .. ": your other files, other websites, your passwords and the other plugins."))
	if row.state == "running" and row.hasSettings == true then
		table.insert(rows, fact({ key = "page-settings", glyph = "adjustments", tone = "secondary", title = "Settings", sub = "What you can change in it", onClick = function() openSettings(row) end }))
	end
	if row.developed ~= true then
		local ready = str(list(row.available).version)
		local sub = "You have " .. str(row.version) .. "." .. (ready ~= "" and (" " .. ready .. " is new.") or row.kept == true and " You keep this version." or "")
		table.insert(rows, fact({ key = "page-versions", glyph = "versions", tone = "secondary", title = "Versions", sub = sub, onClick = function() openVersions(row) end }))
	end
	local older = str(list(row.previous).version)
	if older ~= "" then
		table.insert(rows, fact({ key = "page-back", glyph = "history", tone = "secondary", title = "Go back to " .. older, sub = "The version before the last update", onClick = acting == nil and function() check(row, "back") end or nil }))
	end
	table.insert(items, ui.scroll({ key = "page-scroll", flexGrow = 1, gap = 8 }, rows))
	if isRemoving then
		table.insert(items, ui.row({ key = "page-remove", align = "center", gap = 8, paddingH = 12, paddingV = 10, radius = 12, fill = "error/0.12" }, {
			ui.label({ text = row.developed == true and "Unlink it? Your folder stays." or "Delete this plugin? Its settings stay for later.", fontSize = 12, flexGrow = 1, maxLines = 2 }),
			button("page-remove-no", "Keep it", function()
				isRemoving = false
				redraw()
			end),
			button("page-remove-yes", "Remove", function()
				change(row.name, { "plugins", "remove", row.name }, str(row.title) .. " is removed.")
			end, "primary"),
		}))
		return
	end
	table.insert(items, ui.row({ key = "page-buttons", align = "center", gap = 6 }, {
		button("page-delete", "Remove", function()
			isRemoving = true
			redraw()
		end, "ghost", "trash", acting == nil),
		ui.spacer({ flexGrow = 1 }),
		button("page-log", "Open log", function() openLog(row) end),
		button("page-done", "Done", toList, "primary"),
	}))
end

-- ---- what a new version asks for, on screen ----

local function wantsBody(items)
	local row = current
	local wishes = {}
	local isNew = {}
	local rows = {}
	local older = str(list(row.previous).version)
	table.insert(rows, ui.column({ key = "wants-top", align = "center", gap = 8, paddingV = 16, paddingH = 20, radius = 16, fill = "tertiary/0.14" }, {
		ui.column({ width = 58, height = 58, radius = 29, align = "center", justify = "center", fill = "tertiary" }, { ui.glyph({ name = "lock", size = 26, color = "on_tertiary" }) }),
		ui.label({ text = str(row.title) .. " wants something new", fontSize = 20, fontWeight = "bold", textAlign = "center", maxLines = 2 }),
		ui.label({ text = #list(row.undecided) > 1 and "It runs already. These things are blocked until you allow them." or "It runs already. This one thing is blocked until you allow it.", fontSize = 13, color = "on_surface_variant", textAlign = "center", maxLines = 2 }),
	}))
	table.insert(rows, heading("New in " .. str(row.version)))
	for i, one in ipairs(list(row.undecided)) do
		local p = str(one.permission)
		table.insert(wishes, p)
		isNew[p] = true
		local reason = str(list(row.reasons)[p])
		local place = str(one.file) ~= "" and (str(one.file) .. ", line " .. math.floor(tonumber(one.line) or 0)) or ""
		table.insert(rows, fact({ key = "wants-" .. i, glyph = (KINDS[parts(p)] or { glyph = "lock" }).glyph, tone = "tertiary", title = words(p), sub = (reason ~= "" and reason or "The plugin does not say what for") .. (place ~= "" and ("\n" .. place) or ""), onClick = place ~= "" and function()
			isUpdate, isBack = false, false
			codeAt(one.file, one.line)()
		end or nil }))
	end
	local before = {}
	for i, p in ipairs(list(row.permissions)) do
		if not isNew[p] and table.find(list(row.blocked), p) == nil then
			table.insert(before, permissionRow({ key = "before-" .. i, permission = p, title = words(p), sub = aboutPermission(row, p), last = ui.glyph({ name = "check", size = 16, color = "primary" }) }))
		end
	end
	if #before > 0 then
		table.insert(rows, heading("Allowed before"))
		for _, one in ipairs(before) do
			table.insert(rows, one)
		end
	end
	table.insert(items, back(str(row.title), older ~= "" and ("Updated from " .. older .. " to " .. str(row.version)) or str(row.version), str(row.icon) ~= "" and row.icon or "puzzle"))
	table.insert(items, ui.scroll({ key = "wants-scroll", flexGrow = 1, gap = 8 }, rows))
	local canAnswer = #wishes > 0 and not isDeciding
	table.insert(items, ui.row({ key = "wants-buttons", gap = 8 }, {
		ui.button({ key = "wants-no", text = #wishes > 1 and "Keep them blocked" or "Keep it blocked", variant = "outline", flexGrow = 1, enabled = canAnswer, onClick = function() decide(row, wishes, false, toList) end }),
		ui.button({ key = "wants-yes", text = "Allow", variant = "primary", flexGrow = 1, enabled = canAnswer, onClick = function() decide(row, wishes, true, toList) end }),
	}))
end

-- ---- before a stop or a restart, on screen ----

local function confirmBody(items)
	local isAll = confirming.name == "*"
	local isStop = confirming.what == "stop"
	local leave = isAll and toList or toPage
	local rows, quiet, running, busy = {}, {}, 0, 0
	for _, row in ipairs(list((data or {}).plugins)) do
		if row.state == "running" and (isAll or row.name == confirming.name) then
			running += 1
			local count, names = jobsOf(row)
			if count > 0 then
				busy += count
				table.insert(rows, ui.row({ key = "busy-" .. row.name, align = "center", gap = 12, paddingH = 12, paddingV = 10, radius = 12, fill = "tertiary/0.14" }, {
					ui.glyph({ name = "loader", size = 18, color = "tertiary" }),
					ui.column({ flexGrow = 1, gap = 1 }, {
						ui.label({ text = str(row.title) .. " is still working", fontSize = 13, fontWeight = "semibold", maxLines = 2 }),
						ui.label({ text = count .. (count == 1 and " job: " or " jobs: ") .. names, fontSize = 11, color = "on_surface_variant", maxLines = 4 }),
					}),
				}))
			else
				table.insert(quiet, str(row.title))
			end
		end
	end
	if #quiet > 0 then
		table.insert(rows, fact({ key = "quiet", glyph = "circle-check", tone = "primary", title = table.concat(quiet, ", "), sub = "Nothing is running" }))
	end
	local title = isAll and "Restart all plugins" or ((isStop and "Stop " or "Restart ") .. str(list(current).title))
	table.insert(items, back(title, isAll and (running .. (running == 1 and " plugin is running" or " plugins are running")) or str(list(current).version), (not isAll and str(list(current).icon) ~= "") and current.icon or "puzzle", leave))
	table.insert(items, ui.scroll({ key = "confirm-scroll", flexGrow = 1, gap = 8 }, rows))
	table.insert(items, hint("confirm-hint", "info-circle", (busy > 0 and ((isStop and "Stopping" or "Restarting") .. " ends these jobs. ") or "") .. (isAll and "The settings and everything the plugins saved stay." or "Its settings and everything it saved stay.")))
	table.insert(items, ui.row({ key = "confirm-buttons", gap = 8 }, {
		ui.button({ key = "confirm-no", text = "Cancel", variant = "outline", flexGrow = 1, onClick = leave }),
		ui.button({ key = "confirm-yes", text = isAll and "Restart all" or (isStop and "Stop" or "Restart"), glyph = isStop and "player-stop" or "reload", variant = "primary", flexGrow = 1, enabled = acting == nil, onClick = function()
			local wantedAct = confirming
			local name = isAll and "The plugins" or str(list(current).title)
			leave()
			act(wantedAct.what, wantedAct.name, isStop and (name .. " is stopped.") or (name .. " started again."))
		end }),
	}))
end

-- ---- the log on screen ----

local function logBody(items)
	table.insert(items, back(str(current.title), "Log since the BxOS service started", str(current.icon) ~= "" and current.icon or "puzzle", toPage))
	local rows = {}
	for i, line in ipairs(list((logData or {}).lines)) do
		local bad = line.level == "ERROR"
		table.insert(rows, ui.row({ key = "log-" .. i, gap = 10 }, {
			ui.label({ text = string.sub(str(line.time), 12), fontSize = 11, color = "on_surface_variant", width = 62 }),
			ui.label({ text = str(line.text), fontSize = 11, color = bad and "error" or "on_surface", flexGrow = 1, maxLines = 6 }),
		}))
	end
	local stopped = str((logData or {}).stopped)
	if stopped ~= "" then
		table.insert(items, ui.row({ key = "log-stopped", align = "center", gap = 8, paddingH = 12, paddingV = 8, radius = 12, fill = "error/0.12" }, {
			ui.glyph({ name = "alert-circle", size = 16, color = "error" }),
			ui.label({ text = sentence(stopped), fontSize = 12, flexGrow = 1, maxLines = 4 }),
		}))
	end
	if #rows == 0 then
		table.insert(items, ui.label({ key = "log-none", text = logData == nil and "Reading the log..." or "It wrote nothing.", fontSize = 12, color = "on_surface_variant" }))
	else
		table.insert(items, ui.scroll({ key = "log-scroll", flexGrow = 1, gap = 4 }, rows))
	end
	local buttons = { ui.spacer({ flexGrow = 1 }), button("log-again", "Read again", function() openLog(current) end) }
	if current.state == "stopped" then
		table.insert(buttons, button("log-on", isRested(current) and "Start" or "Turn it on again", function()
			if isRested(current) then
				start(current)
			else
				turnOn(current)
			end
		end, "primary"))
	end
	table.insert(items, ui.row({ key = "log-buttons", gap = 6 }, buttons))
end

-- ---- how plugins are checked, on screen ----

local function setChecks(flag)
	local before = checks
	ask({ "plugins", "checks", flag, "--yes" }, function(answer, why)
		if answer ~= nil and answer.ok == true then
			checks = answer.data
			note = nil
		else
			checks = before
			note = { text = sentence(why or "that did not work"), tone = "error" }
		end
		redraw()
	end)
end

local function profileRow(id, glyph, tone, sub)
	local on = checks.profile == id
	return ui.row({ key = "profile-" .. id, align = "center", gap = 12, paddingH = 12, paddingV = 10, radius = 12, fill = on and "primary/0.14" or "on_surface/0.05", onClick = function()
		if not on then
			setChecks("--profile=" .. id)
		end
	end }, {
		ui.glyph({ name = glyph, size = 20, color = on and "primary" or tone }),
		ui.column({ flexGrow = 1, gap = 1 }, {
			ui.label({ text = id, fontSize = 13, fontWeight = "semibold" }),
			ui.label({ text = sub, fontSize = 11, color = "on_surface_variant", maxLines = 2 }),
		}),
		ui.glyph({ name = on and "circle-check" or "circle", size = 18, color = on and "primary" or "on_surface_variant" }),
	})
end

local function checksBody(items)
	table.insert(items, back("Plugin checks", "Before a plugin runs, and new versions", "shield-check"))
	if checks == nil then
		table.insert(items, ui.label({ key = "checks-wait", text = "Reading the setting...", fontSize = 12, color = "on_surface_variant" }))
		return
	end
	table.insert(items, kit.toggleRow({ label = "Let AI check plugins", hint = "Boxy reads the code and says yes or no", checked = checks.ai == true, onChange = function(v)
		setChecks(v and "--ai=on" or "--ai=off")
	end }))
	if checks.ai == true then
		table.insert(items, heading("AI profile"))
		table.insert(items, profileRow("bxos", "cpu", "primary", "The model on this computer. The code stays here"))
		table.insert(items, profileRow("boxy-cloud", "cloud-up", "tertiary", "Boxy's online model. The plugin's code leaves your computer"))
		if checks.ready ~= true then
			table.insert(items, ui.row({ key = "checks-reason", align = "center", gap = 8, paddingH = 12, paddingV = 8, radius = 12, fill = "tertiary/0.14" }, {
				ui.glyph({ name = "alert-triangle", size = 16, color = "tertiary" }),
				ui.label({ text = "Not ready yet: " .. str(checks.reason) .. ". Until then you decide yourself.", fontSize = 12, flexGrow = 1, maxLines = 3 }),
			}))
		end
	end
	table.insert(items, heading("New versions"))
	table.insert(items, kit.toggleRow({ label = "Look once a day", hint = "BxOS tells you about a new version. It never updates by itself", checked = checks.updates == true, onChange = function(v)
		setChecks(v and "--updates=on" or "--updates=off")
	end }))
	table.insert(items, heading("Always on"))
	table.insert(items, fact({ key = "checks-rules", glyph = "list-check", tone = "primary", title = "Fixed safety rules", sub = "They run without AI. A yes from Boxy never overrides them" }))
end

-- ---- for the panel ----

-- Tells this tab how to draw the panel again and how to run lines in a terminal.
function M.setup(render, inTerminal)
	redraw = render
	terminal = inTerminal
end

-- The tab was opened: the list, the way plugins are checked, and once an hour the repositories.
function M.open()
	M.resume()
	M.fetch()
	readChecks()
end

-- Every second while the panel is open.
function M.tick(isShown)
	look()
	if isShown and view == "busy" then
		redraw()
	elseif isShown and not isDeciding and acting == nil and (view == "list" or view == "page" or view == "confirm") and noctalia.nowMs() - readMs > FRESH_MS then
		M.fetch()
	end
end

function M.body(items)
	if note ~= nil then
		table.insert(items, noteRow())
	end
	if view == "busy" and current ~= nil then
		busyBody(items)
	elseif view == "review" and current ~= nil and report ~= nil then
		reviewBody(items)
	elseif view == "page" and current ~= nil then
		pageBody(items)
	elseif view == "wants" and current ~= nil then
		wantsBody(items)
	elseif view == "confirm" and confirming ~= nil then
		confirmBody(items)
	elseif view == "settings" and current ~= nil then
		settingsBody(items)
	elseif view == "versions" and current ~= nil then
		versionsBody(items)
	elseif view == "log" and current ~= nil then
		logBody(items)
	elseif view == "checks" then
		checksBody(items)
	else
		listBody(items)
	end
end

return M
