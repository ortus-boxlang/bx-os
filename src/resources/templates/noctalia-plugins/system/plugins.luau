--!nonstrict
-- The Plugins tab of the System panel: everything about the plugins of BxOS without a terminal.
--   list      a card per plugin (`bxos plugins list --json`): what it adds, a switch, and the one thing to do about it: Review (a new version is
--             ready), Try again and Log (the service stopped it) or Why (the review blocked it); a field to add one from a git repository; a button that
--             turns all of them off (`bxos plugins pause`) and the same ones on again (`resume`)
--   busy      while the code is checked: Boxy reads all files in one go, so this shows the seconds, not a share of the work
--   review    Boxy's yes or no, what leaves the computer, why, what it may also do; nothing is turned on or updated before this was shown
--   settings  the settings a plugin declares (`bxos plugins settings`), its log, the way back to the version before (`back`), and Remove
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
	goTo("list")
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
	local isOn = state == "running" or state == "waiting" or state == "failed"
	local tone = isOn and "primary" or "on_surface_variant"
	local sub = sentence(row.adds)
	local action = nil
	if state == "stopped" or state == "failed" then
		tone = "error"
		sub = sentence((state == "stopped" and "stopped: " or "it does not run: ") .. str(row.error))
		action = ui.row({ key = "stopped-" .. row.name, gap = 6 }, {
			button("log-" .. row.name, "Log", function() openLog(row) end),
			button("again-" .. row.name, "Try again", function() turnOn(row) end, "primary", nil, acting == nil),
		})
	elseif blocked then
		sub = "Off: blocked by the review"
		action = button("why-" .. row.name, "Why", function() check(row, "enable") end)
	elseif ready ~= "" then
		tone = "tertiary"
		-- semantic versions: a higher first number says that something works differently
		sub = ready .. (str(row.available.change) == "major" and " is ready, a major version. Read the review first" or " is ready. Read the review first")
		action = button("update-" .. row.name, "Review", function() check(row, "update") end, "primary")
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
	local kids = {
		tile(str(row.icon) ~= "" and row.icon or "puzzle", tone),
		ui.column({ flexGrow = 1, gap = 2 }, {
			ui.row({ gap = 8, align = "center" }, name),
			ui.label({ text = acting == row.name and "Working..." or sub, fontSize = 12, color = "on_surface_variant", maxLines = 2 }),
		}),
	}
	if action ~= nil then
		table.insert(kids, action)
	end
	table.insert(kids, ui.button({ key = "gear-" .. row.name, glyph = "settings", variant = "ghost", controlSize = "sm", tooltip = "Settings and remove", onClick = function() openSettings(row) end }))
	table.insert(kids, kit.toggle({ key = "on-" .. row.name, checked = isOn, enabled = acting == nil, onChange = function(v)
		if v then
			turnOn(row)
		else
			change(row.name, { "plugins", "disable", row.name }, str(row.title) .. " is off.")
		end
	end }))
	return ui.row({ key = "plugin-" .. row.name, align = "center", gap = 12, paddingH = 12, paddingV = 10, radius = 14, fill = "on_surface/0.06" }, kids)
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
		allButton(rows),
		button("plug-look", "Look for updates", function()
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

local ALLOWS = {
	run = { "terminal-2", "Start the program " },
	read = { "file-search", "Read " },
	write = { "file-pencil", "Change files in " },
	java = { "package", "Use the Java package " },
}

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

	-- what leaves the computer comes first, and what is new in an update before what was there
	local network = list(r.network)
	local hosts = list(network.hosts)
	local added = #list(network.added) > 0
	table.insert(rows, heading(added and "New: more will leave your computer" or ((#hosts > 0 or network.unknown == true) and "Leaves your computer" or "Stays on your computer")))
	for pass = 1, 2 do
		for i, h in ipairs(hosts) do
			if (h.new == true) == (pass == 1) then
				local listed = h.listed == true
				local sub = "The plugin lists this website"
				if h.new == true then
					sub = (isBack or isOlder) and "The version you have does not contact it" or "A website it did not contact before"
				elseif isUpdate then
					sub = "As before"
				end
				if not listed then
					sub = sub == "The plugin lists this website" and "The plugin does not say that it uses this website" or (sub .. ", and it does not list it")
				end
				table.insert(rows, fact({ key = "host-" .. i, glyph = listed and "world-share" or "world-x", tone = listed and (h.new == true and "tertiary" or "secondary") or "error", title = str(h.host), sub = sub, badge = h.new == true and badge("new", "tertiary") or badge(listed and "listed" or "not listed", listed and "primary" or "error") }))
			end
		end
	end
	if network.unknown == true then
		table.insert(rows, fact({ key = "host-unknown", glyph = "world-question", tone = "tertiary", title = "An address that is only known while it runs", sub = "BxOS cannot say which website that is" }))
	elseif #hosts == 0 then
		table.insert(rows, fact({ key = "host-none", glyph = "device-desktop", tone = "primary", title = "No internet use was found in its code", sub = "BxOS stops a plugin that contacts a website it does not list" }))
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

	-- what it asks for besides the internet
	table.insert(rows, heading("May also"))
	local some = false
	for i, p in ipairs(list(r.permissions)) do
		local kind, what = string.match(str(p), "^(%a+):%s*(.*)$")
		local allow = ALLOWS[string.lower(str(kind))]
		if allow ~= nil then
			some = true
			table.insert(rows, fact({ key = "may-" .. i, glyph = allow[1], tone = "secondary", title = allow[2] .. what, sub = "The plugin says so itself" }))
		end
	end
	table.insert(rows, fact({ key = "may-own", glyph = "folder", tone = "primary", title = "Keep files in its own folder", sub = some and "Every plugin may do that" or "It asks for nothing else" }))

	local reader = "The review lowers the risk. A plugin still runs with your rights."
	if boxy.reviewed == true then
		reader = "Read by " .. str(boxy.model) .. (str(boxy.place) == "this computer" and " on this computer" or (" at " .. str(boxy.place))) .. ". Boxy can be wrong, and a plugin runs with your rights."
	end
	table.insert(rows, ui.row({ key = "rev-reader", gap = 6, align = "center", justify = "center", paddingV = 4 }, {
		ui.glyph({ name = "cpu", size = 14, color = "on_surface_variant" }),
		ui.label({ text = reader, fontSize = 11, color = "on_surface_variant", maxLines = 2 }),
	}))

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
		table.insert(buttons, ui.button({ key = "rev-yes", text = isUpdate and ((isOlder and "Use " or "Update to ") .. str(r.version)) or isBack and ("Go back to " .. str(r.version)) or ("Turn on " .. str(current.title)), variant = "primary", flexGrow = 1, onClick = function()
			if isUpdate then
				change(current.name, { "plugins", "update", wanted ~= "" and (current.name .. "@" .. wanted) or current.name }, str(current.title) .. (isOlder and " is now " or " is updated to ") .. str(r.version) .. "." .. left)
			elseif isBack then
				change(current.name, { "plugins", "back", current.name }, str(current.title) .. " is " .. str(r.version) .. " again." .. left)
			else
				change(current.name, { "plugins", "enable", current.name }, str(current.title) .. " is on.")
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
	table.insert(items, back(str(current.title), "Versions", str(current.icon) ~= "" and current.icon or "puzzle", function() openSettings(current) end))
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
	toList()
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
	table.insert(items, back(str(current.title), running and "Settings" or str(current.description), str(current.icon) ~= "" and current.icon or "puzzle"))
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
	if current.developed ~= true and not isRemoving then
		local ready = str(list(current.available).version)
		local sub = str(current.version) .. " is on." .. (ready ~= "" and (" " .. ready .. " is new.") or current.kept == true and " You keep this version." or "")
		table.insert(items, fact({ key = "set-versions", glyph = "versions", tone = "secondary", title = "Versions", sub = sub, onClick = function() openVersions(current) end }))
	end
	local older = str(list(current.previous).version)
	if older ~= "" and not isRemoving then
		table.insert(items, fact({ key = "set-back", glyph = "history", tone = "secondary", title = "Go back to " .. older, sub = "The version before the last update", onClick = acting == nil and function() check(current, "back") end or nil }))
	end
	if isRemoving then
		table.insert(items, ui.row({ key = "set-remove", align = "center", gap = 8, paddingH = 12, paddingV = 10, radius = 12, fill = "error/0.12" }, {
			ui.label({ text = current.developed == true and "Unlink it? Your folder stays." or "Delete this plugin? Its settings stay for later.", fontSize = 12, flexGrow = 1, maxLines = 2 }),
			button("set-remove-no", "Keep it", function()
				isRemoving = false
				redraw()
			end),
			button("set-remove-yes", "Remove", function()
				change(current.name, { "plugins", "remove", current.name }, str(current.title) .. " is removed.")
			end, "primary"),
		}))
		return
	end
	local changed = false
	for _, one in ipairs(settings or {}) do
		changed = changed or (one.changed == true and one.type ~= "secret")
	end
	local buttons = {
		button("set-delete", "Remove", function()
			isRemoving = true
			redraw()
		end, "ghost", "trash", acting == nil),
	}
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
	table.insert(buttons, button("set-log", "Open log", function() openLog(current) end))
	table.insert(buttons, button("set-done", "Done", saveAll, "primary"))
	table.insert(items, ui.row({ key = "set-buttons", align = "center", gap = 6 }, buttons))
end

-- ---- the log on screen ----

local function logBody(items)
	table.insert(items, back(str(current.title), "Log since the BxOS service started", str(current.icon) ~= "" and current.icon or "puzzle"))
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
		table.insert(buttons, button("log-on", "Turn it on again", function() turnOn(current) end, "primary"))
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
