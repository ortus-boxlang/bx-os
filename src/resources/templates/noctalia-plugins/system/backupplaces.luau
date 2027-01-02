--!nonstrict
-- Setting up the backup of the whole machine, from nothing to the first save: where it goes, the passphrase, and the cloud.
--   where     a place that is set up already, the cloud, or a disk; the passphrase; every day or not (`bxos backup machine setup`)
--   how       what happens when you back up to the cloud
--   cloud     which one (`bxos backup data places` has the list of services and their fields)
--   key       the fields of a service with a key; the key is tried first (`bxos backup data connect`)
--   browser   a service you sign in to (`bxos backup data sign-in`); this page goes on by itself
-- The window that restores a machine uses the pages how, cloud, key and browser to reach a place that has backups already (M.find).
-- Keys and the passphrase reach bxos through a file in the private folder in memory, never as an argument.

local kit = require("./kit.luau")
local parts = require("./backupparts.luau")

local M = {}

local str = kit.str
local redraw = function() end
local leave = function(_text, _isStarted) end
local inTerminal = function(_lines) end
local openFolders = function() end

local view = "where"
local facts = nil -- `backup data places --json`
local chosen = nil -- { place = NAME or folder, label, icon }
local isFinding = false -- for a restore: a place with backups is wanted, and the window asks for the passphrase itself
local found = function(_place) end
local install = nil -- installs a tool without a terminal, when the window can
local opensAgain = "bxos/system:panel backups" -- what shows again after the browser
local isRenewing = false -- only a new key for a place that is in use
local note = nil
local isOthers = false -- the services that are not so well known

local passphrase = ""
local again = ""
local isDaily = true
local formKey = 0
local isSaving = false

local service = nil
local placeName = "" -- the place that is connected; a new one has the id of its service
local filled = {}
local connected = nil -- the answer of a connect that worked
local isTrying = false
local link = ""
local statusMs = 0
local isStopped = false -- Cancel was pressed: the answer of that sign-in is not for the screen

local function labelOf(name)
	for _, place in ipairs(parts.list((facts or {}).places)) do
		if place.name == name then
			return place.label, place.icon
		end
	end
	return name, "server"
end
M.labelOf = labelOf

-- What `backup data places` said; nil before it answered.
function M.facts()
	return facts
end

-- The private folder in memory for a file with a secret; empty when it is not known.
function M.runtime()
	return str((facts or {}).runtime)
end

-- Reads the places and services. callback() runs when they are there.
function M.fetch(callback)
	parts.ask({ "backup", "data", "places" }, function(answer, why)
		if answer ~= nil and answer.ok == true then
			facts = answer.data
		elseif facts == nil then
			note = { text = parts.sentence(why or "the backup places could not be read"), tone = "error" }
		end
		if callback ~= nil then
			callback()
		end
		redraw()
	end)
end

local function goTo(name)
	view = name
	note = nil
	redraw()
end

-- ---- connecting a cloud ----

-- A name that no place has yet: backblaze, then backblaze-2.
local function freeName(id)
	local taken = {}
	for _, place in ipairs(parts.list((facts or {}).places)) do
		taken[place.name] = true
	end
	local name = id
	local n = 2
	while taken[name] do
		name = id .. "-" .. n
		n += 1
	end
	return name
end

local function done(answer)
	-- before "Connected" shows, because its button hands this on. The places are read again for the lists
	chosen = { place = placeName, label = service.label, icon = service.icon }
	connected = answer.data
	M.fetch()
	redraw()
end

local function connect()
	local lines = {}
	local args = { "backup", "data", "connect", service.id, "--name=" .. placeName }
	for _, field in ipairs(service.fields) do
		local value = str(filled[field.id])
		if string.match(field.id, "^%u") then
			table.insert(lines, field.id .. "=" .. value)
		elseif value ~= "" then
			table.insert(args, "--" .. field.id .. "=" .. value)
		end
	end
	if #lines > 0 then
		local file = parts.secretFile(facts.runtime, table.concat(lines, "\n"))
		if file == nil then
			note = { text = "The key could not be handed over safely.", tone = "error" }
			redraw()
			return
		end
		table.insert(args, "--keys-file=" .. file)
	end
	note = nil
	connected = nil
	isTrying = true
	redraw()
	parts.work("connect", args, function(answer, why)
		isTrying = false
		if answer ~= nil and answer.ok == true then
			done(answer)
			return
		end
		note = { text = parts.sentence(why or "it did not work"), tone = "error" }
		redraw()
	end)
end

local function signIn()
	note = nil
	isStopped = false
	connected = nil
	link = ""
	isTrying = true
	redraw()
	parts.work("sign-in", { "backup", "data", "sign-in", service.id, "--name=" .. placeName, "--yes" }, function(answer, why)
		isTrying = false
		if answer ~= nil and answer.ok == true then
			done(answer)
			return
		end
		note = { text = parts.sentence(why or "you were not signed in"), tone = "error" }
		redraw()
	end, "noctalia msg panel-open " .. opensAgain)
end

local function stopSignIn()
	parts.forget("sign-in")
	isTrying = false
	isStopped = true
	parts.ask({ "backup", "data", "sign-in", "--cancel" }, function() end)
end

local function pick(one, name)
	service = one
	placeName = name or freeName(one.id)
	filled = {}
	connected = nil
	formKey += 1
	for _, field in ipairs(parts.list(one.fields)) do
		filled[field.id] = str(field.value)
	end
	goTo(one.group == "browser" and "browser" or "key")
	if one.group == "browser" and facts.rclone == true and facts.restic == true then
		signIn()
	end
end

-- Opens the page of a place that is in use, for a new key.
function M.renew(name)
	isRenewing = true
	note = nil
	M.fetch(function()
		for _, place in ipairs(parts.list((facts or {}).places)) do
			if place.name == name then
				for _, one in ipairs(parts.list(facts.services)) do
					if one.id == place.service then
						pick(one, name)
						for id, value in pairs(parts.list(place.fields)) do
							filled[id] = str(value)
						end
						redraw()
						return
					end
				end
			end
		end
		-- a place that was made in the terminal has no page of its own
		note = { text = "This place was added in a terminal. Give it a new key there: bxos backup data target add " .. name, tone = "tertiary" }
		view = "where"
		redraw()
	end)
end

-- ---- the first save ----

local function missing()
	if chosen == nil then
		return "Choose where it should go."
	end
	if #passphrase < 10 then
		return "The passphrase needs 10 characters or more. A few words are easy to remember."
	end
	if passphrase ~= again then
		return "The two passphrases are not the same."
	end
	return nil
end

local function failed(why)
	isSaving = false
	note = { text = parts.sentence(why), tone = "error" }
	redraw()
end

local function save()
	local why = missing()
	if why ~= nil then
		note = { text = why, tone = "tertiary" }
		redraw()
		return
	end
	local file = parts.secretFile(facts.runtime, passphrase)
	if file == nil then
		failed("the passphrase could not be handed over safely")
		return
	end
	note = nil
	isSaving = true
	redraw()
	parts.work("setup", { "backup", "machine", "setup", "--place=" .. chosen.place, "--passphrase-file=" .. file, "--yes" }, function(answer, reason)
		if answer == nil or answer.ok ~= true then
			failed(reason or "the backup could not be set up")
			return
		end
		passphrase = ""
		again = ""
		formKey += 1
		local isTimed = answer.data.timed ~= false
		parts.ask({ "backup", "machine", "schedule", isDaily and "daily" or "off", "--yes" }, function()
			parts.ask({ "backup", "machine", "now", "--background", "--notify", "--yes" }, function(started, problem)
				isSaving = false
				if started == nil or started.ok ~= true then
					failed(problem or "the first save could not be started")
					return
				end
				leave((isDaily and not isTimed) and "It is not saved by itself yet. Turn on the BxOS service in the Tasks tab." or nil, true)
			end)
		end)
	end)
end

-- ---- for the panel ----

-- render draws the panel again; onLeave(text, isStarted) goes back to the Backups page, isStarted when a save has begun; folders opens the choice of folders; terminal runs lines in a terminal.
function M.setup(render, onLeave, folders, terminal)
	redraw = render
	leave = onLeave
	openFolders = folders
	inTerminal = terminal
end

-- Lets a restore window use the pages of the cloud. onFound(place) gets { place, label, icon } when one is connected; installer(name) installs a tool;
-- again is the panel that opens after the sign-in.
function M.forRestore(render, onLeave, onFound, installer, again)
	isFinding = true
	redraw = render
	leave = onLeave
	found = onFound
	install = installer
	opensAgain = again
end

-- Shows the clouds to choose from.
function M.find()
	isRenewing = false
	connected = nil
	goTo("cloud")
end

-- Starts at the first page.
function M.start()
	isRenewing = false
	note = nil
	connected = nil
	chosen = nil
	passphrase = ""
	again = ""
	isDaily = true
	isSaving = false
	formKey += 1
	view = "where"
	M.fetch()
end

-- Goes back to the page that was open, for example from the choice of folders.
function M.resume()
	M.fetch()
	redraw()
end

-- A sign-in goes on while the panel is closed, because the browser takes the focus. Returns true when one is waiting or has just ended.
function M.goOn(callback)
	M.fetch(function()
		parts.ask({ "backup", "data", "sign-in", "--status" }, function(answer)
			local state = answer ~= nil and answer.data or {}
			local isWaiting = state.state == "waiting"
			local function finished(result, why)
				isTrying = false
				if result ~= nil and result.ok == true then
					placeName = str(result.data.name)
					done(result)
				else
					note = { text = parts.sentence(why or "you were not signed in"), tone = "error" }
				end
				redraw()
			end
			if isWaiting then
				placeName = str(state.name)
				link = str(state.link)
			end
			for _, one in ipairs(parts.list((facts or {}).services)) do
				if isWaiting and one.id == state.service then
					service = one
				end
			end
			if isWaiting and service ~= nil then
				view = "browser"
				if not parts.isWorking("sign-in") then
					isTrying = true
					parts.expect("sign-in", finished)
				end
				callback(true)
			elseif not parts.isWorking("sign-in") then
				callback(parts.collect("sign-in", function(result, why)
					if isStopped then
						return
					end
					for _, one in ipairs(parts.list((facts or {}).services)) do
						if result ~= nil and one.id == result.data.service then
							service = one
						end
					end
					if service ~= nil then
						view = "browser"
						finished(result, why)
					end
				end) and service ~= nil and not isStopped)
			end
		end)
	end)
end

function M.tick()
	if view == "browser" and isTrying and noctalia.nowMs() - statusMs > 2000 then
		statusMs = noctalia.nowMs()
		parts.ask({ "backup", "data", "sign-in", "--status" }, function(answer)
			if answer ~= nil and answer.ok == true and str(answer.data.link) ~= link then
				link = str(answer.data.link)
				redraw()
			end
		end)
	end
end

-- ---- on screen ----

local function addNote(items)
	if note ~= nil then
		table.insert(items, parts.note(note, function()
			note = nil
			redraw()
		end))
	end
end

-- A tool that is not there yet, with the button that installs it.
local function toolCard(name, why)
	return parts.card({ key = "need-" .. name, glyph = "package", tone = "tertiary", title = name .. " is needed", sub = why, right = {
		parts.button("install-" .. name, "Install", function()
			if install ~= nil then
				install(name)
				return
			end
			inTerminal({ parts.commandLine({ "install", name, "--yes" }) })
		end, "primary"),
		parts.button("installed-" .. name, "Look again", function()
			M.fetch()
		end),
	} })
end

local function placeCard(key, place, label, icon, sub)
	local isPicked = chosen ~= nil and chosen.place == place
	return parts.card({ key = key, glyph = icon, title = label, sub = sub, isOn = isPicked, isPicked = isPicked, tone = isPicked and "primary" or nil, onClick = function()
		chosen = { place = place, label = label, icon = icon }
		note = nil
		redraw()
	end })
end

local function whereBody(items)
	table.insert(items, parts.back("Where should it go?", "", function()
		leave()
	end))
	addNote(items)
	if facts == nil then
		table.insert(items, parts.small("Looking for places...", "where-wait"))
		return
	end
	local rows = {}
	if facts.restic ~= true then
		table.insert(rows, toolCard("restic", "It makes the encrypted backups."))
	end
	for _, place in ipairs(parts.list(facts.places)) do
		table.insert(rows, placeCard("place-" .. place.name, place.name, place.label, place.icon, place.service ~= "" and str(parts.list(place.fields).bucket or "Connected") or str(place.where)))
	end
	table.insert(rows, parts.card({ key = "place-cloud", glyph = "cloud", title = "The cloud", sub = "Google Drive, OneDrive, Backblaze, Amazon and others", right = { ui.glyph({ name = "chevron-right", size = 16, color = "on_surface_variant" }) }, onClick = function()
		goTo("cloud")
	end }))
	local disks = parts.list(facts.disks)
	for _, disk in ipairs(disks) do
		table.insert(rows, placeCard("disk-" .. disk.path, disk.path, disk.label, "usb", str(disk.free_text) .. " free. Keep it plugged in for the daily save"))
	end
	if #disks == 0 then
		table.insert(rows, parts.card({ key = "disk-none", glyph = "usb", title = "A disk or USB drive", sub = "Plug it in, then look again", right = { parts.button("disk-look", "Look again", function()
			M.fetch()
		end) } }))
	end
	table.insert(rows, parts.heading("Choose a backup passphrase"))
	local isSame = passphrase ~= "" and passphrase == again
	table.insert(rows, parts.field({ key = "passphrase-" .. formKey, value = "", hint = "Passphrase, 10 characters or more", isSecret = true, onChange = function(v)
		passphrase = v or ""
		redraw()
	end }))
	table.insert(rows, parts.field({ key = "again-" .. formKey, value = "", hint = "Type it again", isSecret = true, mark = ui.glyph({ name = isSame and "check" or "circle-dashed", size = 18, color = isSame and "primary" or "on_surface_variant" }), onChange = function(v)
		again = v or ""
		redraw()
	end, onSubmit = save }))
	table.insert(rows, parts.card({ key = "passphrase-warning", glyph = "alert-triangle", tone = "tertiary", title = "Write it down", sub = "Without it and this computer, nobody can open your backup, not even us." }))
	table.insert(rows, parts.card({ key = "where-files", glyph = "folder", title = "My files", sub = "Your documents, pictures and projects are saved too", right = { parts.button("where-folders", "Choose folders", openFolders) } }))
	table.insert(rows, parts.card({ key = "where-daily", glyph = "clock", title = "Save every day", right = { kit.toggle({ key = "where-daily-switch", checked = isDaily, onChange = function(v)
		isDaily = v
		redraw()
	end }) } }))
	table.insert(items, ui.scroll({ key = "where-rows", flexGrow = 1, gap = 8 }, rows))
	table.insert(items, parts.buttons("where-buttons", {
		parts.button("where-cancel", "Cancel", function()
			leave()
		end, nil, nil, not isSaving),
		"",
		parts.button("where-save", isSaving and "Getting it ready..." or "Save and back up now", save, "primary", "device-floppy", not isSaving and facts.restic == true),
	}))
end

local function howBody(items)
	table.insert(items, parts.back("How a cloud backup works", "Your files are locked before they leave this computer.", function()
		goTo("cloud")
	end))
	local function step(key, glyph, title, text)
		return ui.column({ key = key, flexGrow = 1, align = "center", gap = 6, paddingH = 8, paddingV = 14, radius = 12, fill = "on_surface/0.05" }, {
			ui.glyph({ name = glyph, size = 30, color = glyph == "lock" and "primary" or "secondary" }),
			ui.label({ text = title, fontSize = 13, fontWeight = "bold" }),
			ui.label({ text = text, fontSize = 11, color = "on_surface_variant", maxLines = 3, maxWidth = 170, textAlign = "center" }),
		})
	end
	local function arrow(key)
		return ui.column({ key = key, justify = "center" }, { ui.glyph({ name = "arrow-right", size = 20, color = "on_surface_variant" }) })
	end
	table.insert(items, ui.row({ key = "how-steps", align = "stretch", gap = 10 }, {
		step("how-computer", "device-laptop", "This computer", "Finds what changed since the last save"),
		arrow("how-arrow-1"),
		step("how-lock", "lock", "Locked here", "With a key only you have"),
		arrow("how-arrow-2"),
		step("how-cloud", "cloud", "Your cloud", "Stores pieces it cannot read"),
	}))
	table.insert(items, parts.card({ key = "how-first", glyph = "upload", title = "The first save takes long", sub = "After that only what changed is sent" }))
	table.insert(items, parts.card({ key = "how-eye", glyph = "eye-off", title = "The cloud company sees no names and no content", sub = "It sees the size and when you save" }))
	table.insert(items, parts.card({ key = "how-wallet", glyph = "wallet", title = "You use your own account", sub = "The company may charge you for space and downloads" }))
	table.insert(items, parts.card({ key = "how-new", glyph = "device-laptop", tone = "tertiary", title = "A new computer needs two things", sub = "Your cloud sign-in and your passphrase" }))
	table.insert(items, parts.buttons("how-buttons", { "", parts.button("how-go", "Choose a cloud", function()
		goTo("cloud")
	end, "primary") }))
end

local function serviceGrid(rows, group)
	local cards = {}
	local hasMore = false
	for _, one in ipairs(parts.list(facts.services)) do
		if one.group == group then
			if one.more == true and not isOthers then
				hasMore = true
			else
				table.insert(cards, parts.card({ key = "service-" .. one.id, glyph = one.icon, title = one.label, flexGrow = 1, onClick = function()
					pick(one)
				end }))
			end
		end
	end
	if hasMore then
		table.insert(cards, parts.card({ key = "service-more-" .. group, glyph = "dots", title = "pCloud, Box and more", flexGrow = 1, onClick = function()
			isOthers = true
			redraw()
		end }))
	end
	if #cards % 2 == 1 then
		table.insert(cards, ui.spacer({ flexGrow = 1 }))
	end
	for start = 1, #cards, 2 do
		table.insert(rows, ui.row({ key = "services-" .. group .. "-" .. start, gap = 8 }, { cards[start], cards[start + 1] }))
	end
end

local function cloudBody(items)
	table.insert(items, parts.back("Which cloud?", isFinding and "The one your backups are in" or "", function()
		if isFinding then
			leave()
			return
		end
		goTo("where")
	end, parts.button("cloud-how", "How it works", function()
		goTo("how")
	end, "ghost", "info-circle")))
	addNote(items)
	if facts == nil then
		return
	end
	local rows = {}
	table.insert(rows, parts.heading("Sign in with your browser"))
	serviceGrid(rows, "browser")
	table.insert(rows, parts.heading("Paste a key"))
	serviceGrid(rows, "key")
	table.insert(rows, parts.heading("Your own server"))
	serviceGrid(rows, "server")
	table.insert(items, ui.scroll({ key = "cloud-rows", flexGrow = 1, gap = 8 }, rows))
end

local function backFromService()
	if isTrying and view == "browser" then
		stopSignIn()
	end
	if isRenewing then
		leave()
		return
	end
	goTo("cloud")
end

-- What follows when the cloud works: back to the card, or on to the passphrase.
local function nextButton()
	if isRenewing then
		return parts.button("connect-done", "Save now", function()
			parts.ask({ "backup", "machine", "now", "--background", "--notify", "--yes" }, function(answer, why)
				leave(why, answer ~= nil and answer.ok == true)
			end)
		end, "primary", "device-floppy")
	end
	return parts.button("connect-next", "Next: passphrase", function()
		if isFinding then
			found(chosen)
			return
		end
		goTo("where")
	end, "primary")
end

local function worksCard()
	if isFinding then
		local hasBackups = connected.has_backups == true
		return parts.card({ key = "connect-works", glyph = hasBackups and "circle-check" or "alert-triangle", tone = hasBackups and "primary" or "tertiary", isOn = hasBackups, title = hasBackups and "Connected" or "Connected, but there are no backups in it", sub = hasBackups and "Your backups are there." or "Look at the name of the bucket or folder, or choose another cloud." })
	end
	return parts.card({ key = "connect-works", glyph = "circle-check", tone = "primary", isOn = true, title = "Connected", sub = isRenewing and "The key works. Your older backups are there." or connected.has_backups == true and "There are backups already. Use the passphrase you chose for them." or "The key works. Only what you back up goes there, locked." })
end

local function keyBody(items)
	table.insert(items, parts.back((isRenewing and "A new key for " or "Connect ") .. service.label, "", backFromService))
	addNote(items)
	if facts.restic ~= true then
		table.insert(items, toolCard("restic", "It makes the encrypted backups."))
	end
	if str(service.site) ~= "" then
		table.insert(items, parts.card({ key = "connect-site", glyph = "external-link", title = service.id == "google-cloud" and "Make a bucket and a key file on their site" or "Make a bucket and a key on their site", sub = service.help, right = { parts.button("connect-open", "Open site", function()
			noctalia.runAsync({ "xdg-open", service.site })
		end) } }))
	elseif str(service.help) ~= "" then
		table.insert(items, parts.small(service.help, "connect-help"))
	end
	local isFull = true
	for i, field in ipairs(parts.list(service.fields)) do
		isFull = isFull and (field.optional == true or str(filled[field.id]) ~= "")
		table.insert(items, parts.field({ key = "connect-" .. formKey .. "-" .. field.id, label = field.label .. (field.optional == true and " (when it has one)" or ""), value = filled[field.id], hint = field.hint, isSecret = field.secret == true, focus = i == 1, onChange = function(v)
			filled[field.id] = v or ""
			if connected ~= nil then
				connected = nil
			end
			redraw()
		end }))
	end
	if connected ~= nil then
		table.insert(items, worksCard())
	end
	if service.id ~= "ssh" and service.id ~= "google-cloud" then
		table.insert(items, parts.small("The key is kept in your keyring, never in a settings file.", "connect-keyring"))
	end
	local test = parts.button("connect-test", isTrying and "Trying it..." or connected ~= nil and "Test again" or "Connect", connect, connected == nil and "primary" or nil, nil, isFull and not isTrying and facts.restic == true)
	table.insert(items, parts.buttons("connect-buttons", connected ~= nil and { "", test, (not isFinding or connected.has_backups == true) and nextButton() or nil } or { "", test }))
end

local function browserBody(items)
	table.insert(items, parts.back("Connect " .. service.label, "", backFromService))
	addNote(items)
	for _, tool in ipairs({ { "restic", "It makes the encrypted backups." }, { "rclone", "It talks to " .. service.label .. "." } }) do
		if facts[tool[1]] ~= true then
			table.insert(items, toolCard(tool[1], tool[2]))
		end
	end
	if connected ~= nil then
		table.insert(items, worksCard())
		table.insert(items, parts.card({ key = "browser-folder", glyph = "folder", title = "Folder", sub = "BxOS-Backups" }))
		table.insert(items, parts.buttons("browser-next", { "", (not isFinding or connected.has_backups == true) and nextButton() or parts.button("browser-other", "Choose another", backFromService) }))
		return
	end
	table.insert(items, parts.hero("browser-hero", "world", "Finish in your browser", { "Sign in to " .. service.label .. " and allow it.", "BxOS never sees your password. The sign-in is kept in a file only you can read." }, {
		parts.button("browser-open", "Open the page again", function()
			noctalia.runAsync({ "xdg-open", link })
		end, nil, "external-link", isTrying and link ~= ""),
	}))
	table.insert(items, parts.card({ key = "browser-folder", glyph = "folder", title = "Folder in your " .. service.label, sub = "BxOS-Backups" }))
	if isTrying then
		table.insert(items, parts.card({ key = "browser-wait", glyph = "loader-2", tone = "tertiary", title = "Waiting for " .. service.label, sub = "This screen goes on by itself" }))
	end
	table.insert(items, parts.buttons("browser-buttons", {
		parts.button("browser-cancel", "Cancel", backFromService),
		"",
		not isTrying and parts.button("browser-again", "Sign in", signIn, "primary", nil, facts.rclone == true and facts.restic == true) or nil,
	}))
end

function M.body(items)
	if view == "how" then
		howBody(items)
	elseif view == "cloud" and facts ~= nil then
		cloudBody(items)
	elseif view == "key" and service ~= nil and facts ~= nil then
		keyBody(items)
	elseif view == "browser" and service ~= nil and facts ~= nil then
		browserBody(items)
	else
		whereBody(items)
	end
end

return M
