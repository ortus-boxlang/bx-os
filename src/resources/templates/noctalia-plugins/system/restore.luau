--!nonstrict
-- Restore my machine: a window of its own that brings a saved machine back, for a new computer. Opened from the first page of Setup, from the Backups tab, or with
--   noctalia msg panel-open bxos/system:restore
--   where      a NAS, the cloud (backupplaces has those pages), a disk or a file, and the passphrase (`bxos backup machine list --from=`)
--   shares     the folders of the NAS, when it has more than one (`bxos nas add`, `shares` and `mount`)
--   choose     the computer, the day, and the parts with a switch each (`bxos backup machine restore ID` without --yes says what a backup has)
--   password   the password of the administrator, for apps, tools and a NAS (`bxos admin`)
--   going      the steps while it runs; it goes on when the window closes (`bxos backup machine`)
--   stopped    a restore that was stopped goes on (`bxos backup machine restore --continue`)
--   done       what came back, what did not and why, and the way to undo it (`bxos backup config restore`)
-- Secrets stay in this window until it closes, and reach bxos through a file in the private folder in memory, never as an argument.

local bxos = require("./bxos.luau")
local kit = require("./kit.luau")
local parts = require("./backupparts.luau")
local places = require("./backupplaces.luau")

local str = kit.str
local list = parts.list
local number = parts.number

local OPEN = "noctalia msg panel-open bxos/system:restore"
local STEPS_MS = 2000
local UNSEEN_MS = 600000 -- opening a backup in the cloud can take a while before anything runs
local SETTLE_MS = 60000 -- your settings come back first; Noctalia reads them again and closes its windows
-- a switch on screen, and the parts of a backup it stands for
local GROUPS = {
	{ id = "settings", label = "Settings and look", glyph = "adjustments", parts = { "settings", "system", "services" } },
	{ id = "themes", label = "Themes and wallpapers", glyph = "palette", parts = { "themes", "wallpapers" } },
	{ id = "plugins", label = "Plugins", glyph = "puzzle", parts = { "plugins" } },
	{ id = "apps", label = "Apps and packages", glyph = "apps", parts = { "apps", "extras" } },
	{ id = "keys", label = "Passwords and keys", glyph = "key", parts = { "keys" } },
	{ id = "ai", label = "Boxy and AI", glyph = "robot", parts = { "ai" } },
}

local view = "where"
local isFromSetup = false
local closeButton = true
local note = nil
local formKey = 0
local opened = 0 -- goes up when the window closes, so that an answer for an earlier page is not used

local kind = "" -- nas, cloud or disk: the card that is open
local place = nil -- { from, label }: what --from gets
local passphrase = ""
local nas = { name = "", host = "", user = "", password = "", shares = nil }
local password = "" -- of the administrator, once it was accepted
local isPasswordKnown = false
local typed = ""
local reason = ""
local afterPassword = nil
local cameFrom = "where"
local busy = "" -- what the window waits for, in words

local backups = nil
local computer = ""
local day = "" -- the id of the backup
local isDayOpen = false
local isComputerOpen = false
local facts = {} -- backup id -> what it has, or { why }
local isOff = {} -- group id -> true when its switch is off
local withFiles = false
local existing = "both"
local models = {} -- model id -> true
local isChoosingModels = false

local machine = nil -- `backup machine`: the last restore
local machineMs = 0
local hasBeenSeen = false -- the restore was seen running
local misses = 0 -- how often in a row it was not running
local startedMs = 0 -- when the restore began
local undoneMs = -SETTLE_MS -- when Undo was pressed
local reopens = 0 -- how often the window may come back by itself
local result = nil -- { isUndone }
local isContinued = false -- the running restore is one that was stopped before

local render = function() end

local function goTo(name)
	view = name
	note = nil
	render()
end

local function tell(text, tone)
	note = { text = parts.sentence(text), tone = tone or "error" }
	render()
end

local function forgetSecrets()
	passphrase = ""
	password = ""
	isPasswordKnown = false
	typed = ""
	nas.password = ""
	afterPassword = nil
	formKey += 1
end

local function whyOf(answer, why)
	local said = str(why)
	if said == "" and answer ~= nil then
		said = str(answer.data.output)
	end
	return said ~= "" and said or "that did not work"
end

-- Long work of this window; the answer is not used when the window was closed in between.
local function work(name, args, callback)
	local mine = opened
	parts.work(name, args, function(answer, why)
		if mine == opened then
			busy = ""
			callback(answer, why)
		end
	end)
end

-- The same for a quick question.
local function ask(args, callback)
	local mine = opened
	parts.ask(args, function(answer, why)
		if mine == opened then
			callback(answer, why)
		end
	end)
end

-- Adds a secret to a command as a file. False when it cannot be handed over safely.
local function addSecret(args, flag, text)
	local file = parts.secretFile(places.runtime(), text)
	if file == nil then
		busy = ""
		tell("The secret could not be handed over safely.")
		return false, nil
	end
	table.insert(args, "--" .. flag .. "=" .. file)
	return true, file
end

-- ---- the administrator ----

-- Runs next() once the password of the administrator is known, or not needed. text says what it is for.
local function withPassword(text, next)
	if isPasswordKnown then
		next()
		return
	end
	ask({ "admin", "status" }, function(answer, why)
		if answer == nil or answer.ok ~= true then
			busy = ""
			tell(whyOf(answer, why))
			return
		end
		if answer.data.needed ~= true then
			isPasswordKnown = true
			next()
			return
		end
		busy = ""
		reason = text
		afterPassword = next
		typed = ""
		formKey += 1
		cameFrom = view
		goTo("password")
	end)
end

local function checkPassword()
	if typed == "" or busy ~= "" then
		return
	end
	local args = { "admin", "check" }
	if not addSecret(args, "password-file", typed) then
		return
	end
	busy = "Checking..."
	note = nil
	render()
	ask(args, function(answer)
		busy = ""
		if view ~= "password" then
			return
		end
		if answer == nil or answer.ok ~= true then
			typed = ""
			formKey += 1
			tell("That password was not accepted. Try again.")
			return
		end
		password = typed
		typed = ""
		isPasswordKnown = true
		local next = afterPassword
		afterPassword = nil
		view = cameFrom
		if next ~= nil then
			next()
		end
		render()
	end)
end

-- Runs one bxos command as the administrator.
local function asAdministrator(name, words, callback)
	local args = { "admin", "run", "--do=" .. (noctalia.json.encode(words) or "") }
	if password ~= "" and not addSecret(args, "password-file", password) then
		return
	end
	work(name, args, callback)
end

local function install(name)
	withPassword("BxOS installs " .. name .. ".", function()
		busy = "Installing " .. name .. "..."
		render()
		asAdministrator("tool", { "install", name, "--yes" }, function(answer, why)
			if answer == nil or answer.ok ~= true then
				tell(whyOf(answer, why))
				return
			end
			places.fetch()
			render()
		end)
	end)
end

-- ---- finding the backups ----

local function rowsOf(name)
	local rows = {}
	for _, row in ipairs(list(backups)) do
		if row.computer == name then
			table.insert(rows, row)
		end
	end
	return rows
end

-- What the chosen day has.
local function askFacts()
	local id = day
	if id == "" or facts[id] ~= nil then
		return
	end
	local args = { "backup", "machine", "restore", id, "--from=" .. place.from }
	if not addSecret(args, "passphrase-file", passphrase) then
		return
	end
	facts[id] = false
	work("facts-" .. id, args, function(answer, why)
		facts[id] = answer ~= nil and type(answer.data.parts) == "table" and answer.data or { why = parts.sentence(whyOf(answer, why)) }
		render()
	end)
end

local function pickDay(id)
	day = id
	models = {}
	isChoosingModels = false
	askFacts()
	render()
end

local function pickComputer(name)
	computer = name
	pickDay(str((rowsOf(name)[1] or {}).id))
end

local function look()
	local args = { "backup", "machine", "list", "--from=" .. place.from }
	if not addSecret(args, "passphrase-file", passphrase) then
		return
	end
	busy = "Looking for your backups..."
	note = nil
	render()
	work("find", args, function(answer, why)
		if answer == nil or answer.ok ~= true then
			tell(whyOf(answer, why))
			return
		end
		backups = list(answer.data.backups)
		if #backups == 0 then
			tell("There is no backup of a whole machine in " .. place.label .. ".", "tertiary")
			return
		end
		table.sort(backups, function(a, b)
			return number(a.epoch) > number(b.epoch)
		end)
		facts = {}
		isOff = {}
		withFiles = false
		view = "choose"
		pickComputer(backups[1].computer)
	end)
end

-- ---- the NAS ----

local function openShare(share)
	withPassword("BxOS connects the folder " .. share .. " of your NAS.", function()
		busy = "Opening " .. share .. "..."
		render()
		asAdministrator("mount", { "nas", "mount", nas.name, share, "--yes" }, function(answer, why)
			-- one that is open already is fine
			if (answer == nil or answer.ok ~= true) and not string.find(whyOf(answer, why), "already mounted", 1, true) then
				tell(whyOf(answer, why))
				return
			end
			ask({ "nas", "show", nas.name }, function(shown, problem)
				local known = shown ~= nil and type(shown.data.nas) == "table" and type(shown.data.nas.shares) == "table" and shown.data.nas.shares[share] or nil
				if type(known) ~= "table" or str(known.mountpoint) == "" then
					busy = ""
					tell(whyOf(shown, problem))
					return
				end
				place = { from = known.mountpoint, label = share .. " on your NAS" }
				look()
			end)
		end)
	end)
end

local function askShares()
	busy = "Asking your NAS..."
	render()
	work("shares", { "nas", "shares", nas.name }, function(answer, why)
		local text = whyOf(answer, why)
		if answer ~= nil and answer.ok == true then
			nas.shares = list(answer.data.shares)
			if #nas.shares == 0 then
				tell("Your NAS shares no folders with this user.", "tertiary")
			elseif #nas.shares == 1 then
				openShare(nas.shares[1].name)
			else
				goTo("shares")
			end
		elseif string.find(text, "nas setup", 1, true) then
			withPassword("BxOS installs the tools for your NAS.", function()
				busy = "Installing the tools for your NAS..."
				render()
				asAdministrator("tool", { "nas", "setup", "--yes" }, function(done, problem)
					if done == nil or done.ok ~= true then
						tell(whyOf(done, problem))
						return
					end
					askShares()
				end)
			end)
		else
			tell(text)
		end
	end)
end

-- "nas.local" -> "box-nas-local": a name of its own for every address
local function nasName(host)
	return (string.gsub("box-" .. string.gsub(string.lower(host), "[^a-z0-9]+", "-"), "%-+$", ""))
end

local function connectNas()
	nas.name = nasName(nas.host)
	local args = { "nas", "add", nas.name, "--host=" .. nas.host, "--user=" .. nas.user }
	local isAdded, file = addSecret(args, "password-file", nas.password)
	if not isAdded then
		return
	end
	busy = "Connecting to your NAS..."
	note = nil
	render()
	work("nas", args, function(answer, why)
		noctalia.removeFile(file)
		if answer == nil or answer.ok ~= true then
			tell(whyOf(answer, why))
			return
		end
		askShares()
	end)
end

local function find()
	if busy ~= "" then
		return
	end
	if kind == "nas" then
		connectNas()
	elseif place ~= nil then
		look()
	end
end

-- ---- restoring ----

-- The parts for --only.
local function chosenParts()
	local has = {}
	for _, id in ipairs(list((facts[day] or {}).parts)) do
		has[id] = true
	end
	local chosen = {}
	for _, group in ipairs(GROUPS) do
		if not isOff[group.id] then
			for _, id in ipairs(group.parts) do
				if has[id] then
					table.insert(chosen, id)
				end
			end
		end
	end
	if withFiles then
		table.insert(chosen, "files")
	end
	return chosen
end

local function askMachine(callback)
	machineMs = noctalia.nowMs()
	parts.ask({ "backup", "machine" }, function(answer)
		if answer ~= nil and type(answer.data.restore) == "table" then
			machine = answer.data.restore
		end
		if callback ~= nil then
			callback()
		end
		render()
	end)
end

local function finished(answer, why)
	busy = ""
	local isOk = answer ~= nil and answer.ok == true
	result = { isUndone = false }
	local hasRun = answer ~= nil and type(answer.data.steps) == "table"
	askMachine(function()
		if machine ~= nil and machine.running == true then
			view = "going"
			return
		end
		-- a wrong passphrase or a place that is gone: nothing started. No answer at all: something stopped it
		if machine == nil or machine.known ~= true or not hasRun then
			local isLeft = (isContinued or answer == nil) and machine ~= nil and machine.unfinished == true
			view = isLeft and "stopped" or "where"
			if isLeft and answer == nil then
				return
			end
			tell(whyOf(answer, why))
			return
		end
		view = "done"
		if isOk then
			-- this computer is set up now, so Setup does not open by itself at the next login
			bxos.run({ "welcome", "skip", "--json" })
		end
	end)
end

local function run(args)
	if password ~= "" and not addSecret(args, "password-file", password) then
		return
	end
	table.insert(args, "--yes")
	machine = nil
	result = nil
	parts.work("restore", args, finished, OPEN)
	forgetSecrets()
	goTo("going")
	machineMs = noctalia.nowMs()
	startedMs = machineMs
	hasBeenSeen = false
	misses = 0
	reopens = 2
end

local function restore()
	isContinued = false
	withPassword("BxOS installs your apps and brings system settings back.", function()
		local args = { "backup", "machine", "restore", day, "--from=" .. place.from, "--only=" .. table.concat(chosenParts(), ","), "--existing=" .. existing }
		local wanted = {}
		for id, isWanted in pairs(models) do
			if isWanted then
				table.insert(wanted, id)
			end
		end
		if #wanted > 0 and not isOff.ai then
			table.insert(args, "--models=" .. table.concat(wanted, ","))
		end
		if addSecret(args, "passphrase-file", passphrase) then
			run(args)
		end
	end)
end

local function goOn()
	isContinued = true
	withPassword("BxOS installs your apps and brings system settings back.", function()
		local args = { "backup", "machine", "restore", "--continue" }
		if passphrase ~= "" and not addSecret(args, "passphrase-file", passphrase) then
			return
		end
		run(args)
	end)
end

local function undo()
	busy = "Putting your settings back..."
	render()
	undoneMs = noctalia.nowMs()
	-- when the files are back, the running desktop reads them. That can close this window and make it forget everything, so it is told
	parts.work("restore-undo", { "backup", "config", "restore", machine.undo, "--yes" }, function(answer, why)
		busy = ""
		if answer == nil or answer.ok ~= true then
			tell(whyOf(answer, why))
			return
		end
		result = { isUndone = true }
		render()
	end, "if [ $code = 0 ]; then " .. parts.commandLine({ "refresh", "all", "--yes" }) .. " > /dev/null 2>&1; " .. OPEN .. " undone; else " .. OPEN .. "; fi")
end

-- ---- on screen ----

local function when(epoch)
	local now = os.time()
	local moment = os.date("*t", epoch)
	local text = os.date("%A ", epoch) .. moment.day .. os.date(" %B", epoch)
	if os.date("%Y-%m-%d", epoch) == os.date("%Y-%m-%d", now) then
		text = "Today"
	elseif os.date("%Y-%m-%d", epoch) == os.date("%Y-%m-%d", now - 86400) then
		text = "Yesterday"
	elseif moment.year ~= os.date("*t", now).year then
		text = moment.day .. os.date(" %B %Y", epoch)
	end
	return text .. os.date(", %H:%M", epoch)
end

local function close()
	reopens = 0
	undoneMs = -SETTLE_MS
	-- onClose() keeps them on the page of the cloud, for when the browser closes this window
	forgetSecrets()
	panel.close()
end

-- Out of this window: back to Setup when it came from there.
local function leave()
	if isFromSetup then
		noctalia.runAsync({ "noctalia", "msg", "panel-open", "bxos/setup:panel" })
	else
		close()
	end
end

local function pickKind(name)
	if busy ~= "" then
		return
	end
	kind = name
	place = nil
	note = nil
	formKey += 1
	if kind == "cloud" then
		view = "cloud"
		places.find()
	elseif kind == "disk" then
		-- the only one there is
		local known = places.facts() or {}
		local found = {}
		for _, disk in ipairs(list(known.disks)) do
			if disk.has_backups == true then
				table.insert(found, { from = disk.path, label = disk.label })
			end
		end
		for _, file in ipairs(list(known.files)) do
			table.insert(found, { from = file.path, label = file.label })
		end
		if #found == 1 then
			place = found[1]
		end
	end
	render()
end

local function pickPlace(from, label)
	place = { from = from, label = label }
	note = nil
	render()
end

local function placeChoice(key, from, label, sub)
	return parts.choice(key, label, sub, place ~= nil and place.from == from, function()
		pickPlace(from, label)
	end)
end

local function kindCard(name, glyph, title, sub, below)
	local isOpen = kind == name
	return parts.card({ key = "kind-" .. name, glyph = glyph, tone = isOpen and "primary" or nil, isOn = isOpen, isPicked = isOpen, title = title, sub = sub, onClick = not isOpen and function()
		pickKind(name)
	end or nil, below = isOpen and below or nil })
end

local function nasFields()
	local function field(name, label, hint, isSecret)
		return parts.field({ key = "nas-" .. formKey .. "-" .. name, label = label, value = isSecret and "" or nas[name], hint = hint, isSecret = isSecret, focus = name == "host", onChange = function(v)
			nas[name] = v or ""
			render()
		end, onSubmit = find })
	end
	return { field("host", "Address", "nas.local or 192.168.1.20", false), field("user", "User", "", false), field("password", "Password of that user", "", true) }
end

local function diskRows(known)
	local rows = {}
	for _, disk in ipairs(list(known.disks)) do
		if disk.has_backups == true then
			table.insert(rows, placeChoice("disk-" .. disk.path, disk.path, disk.label, "a disk with backups"))
		end
	end
	for _, file in ipairs(list(known.files)) do
		table.insert(rows, placeChoice("file-" .. file.path, file.path, file.label, file.size_text))
	end
	if #rows == 0 then
		table.insert(rows, parts.small("No backup was found on a disk, in your home folder or in Downloads.", "disk-none"))
	end
	table.insert(rows, parts.buttons("disk-buttons", { "", parts.button("disk-look", "Look again", function()
		places.fetch()
	end, nil, "refresh") }))
	return rows
end

local function whereBody(items)
	table.insert(items, parts.back("Where is your backup?", "Nothing changes until you have seen what it will restore.", leave))
	local known = places.facts()
	if known == nil then
		table.insert(items, parts.small("Looking for places...", "where-wait"))
		return
	end
	local rows = {}
	if known.restic ~= true then
		table.insert(rows, parts.card({ key = "need-restic", glyph = "package", tone = "tertiary", title = "restic is needed", sub = "It opens the encrypted backups.", right = { parts.button("install-restic", "Install", function()
			install("restic")
		end, "primary", nil, busy == "") } }))
	end
	local connected = {}
	for _, one in ipairs(list(known.places)) do
		table.insert(connected, placeChoice("place-" .. one.name, one.name, one.label, "connected already"))
	end
	if #connected > 0 then
		table.insert(rows, kindCard("known", "server", "A place this computer knows", "Where it saves its own backups", connected))
	end
	table.insert(rows, kindCard("nas", "server-2", "My NAS", "A folder on your home network", nasFields()))
	table.insert(rows, kindCard("cloud", "cloud", "The cloud", place ~= nil and kind == "cloud" and (place.label .. " is connected") or "Google Drive, OneDrive, Backblaze, Amazon and others", { parts.buttons("cloud-again", { "", parts.button("cloud-other", "Choose another", function()
		kind = ""
		pickKind("cloud")
	end) }) }))
	table.insert(rows, kindCard("disk", "usb", "A file or a USB drive", "A backup you made with Save to a file, or a disk", diskRows(known)))
	table.insert(items, ui.scroll({ key = "where-rows", flexGrow = 1, gap = 8 }, rows))
	table.insert(items, parts.field({ key = "passphrase-" .. formKey, label = "Backup passphrase", value = "", hint = "The one you chose when you set up the backup", isSecret = true, onChange = function(v)
		passphrase = v or ""
		render()
	end, onSubmit = find }))
	local isReady = passphrase ~= "" and known.restic == true and (place ~= nil or kind == "nas" and nas.host ~= "" and nas.user ~= "" and nas.password ~= "")
	table.insert(items, parts.buttons("where-buttons", {
		parts.button("where-back", "Back", leave),
		"",
		parts.button("where-find", busy ~= "" and busy or "Find my backups", find, "primary", "search", isReady and busy == ""),
	}))
end

local function sharesBody(items)
	table.insert(items, parts.back("Which folder has your backups?", nas.host, function()
		goTo("where")
	end))
	local rows = {}
	for _, share in ipairs(list(nas.shares)) do
		table.insert(rows, parts.card({ key = "share-" .. share.name, glyph = "folder", title = share.name, sub = str(share.comment), onClick = busy == "" and function()
			openShare(share.name)
		end or nil, right = { ui.glyph({ name = "chevron-right", size = 16, color = "on_surface_variant" }) } }))
	end
	table.insert(items, ui.scroll({ key = "share-rows", flexGrow = 1, gap = 8 }, rows))
	if busy ~= "" then
		table.insert(items, parts.small(busy, "share-wait"))
	end
end

local function passwordBody(items)
	table.insert(items, parts.back("Your password", reason, function()
		afterPassword = nil
		goTo(cameFrom)
	end))
	table.insert(items, parts.field({ key = "administrator-" .. formKey, label = "The password you sign in to this computer with", value = "", isSecret = true, focus = true, onChange = function(v)
		typed = v or ""
		render()
	end, onSubmit = checkPassword }))
	table.insert(items, parts.small("It is used for this restore only and never saved.", "password-why"))
	table.insert(items, parts.buttons("password-buttons", { "", parts.button("password-go", busy ~= "" and busy or "Continue", checkPassword, "primary", nil, typed ~= "" and busy == "") }))
end

-- What a switch brings, in one line.
local function textOf(id, found)
	local texts = type(found.texts) == "table" and found.texts or {}
	if id == "settings" then
		local words = { "Desktop, terminals, shell, editor, shortcuts" }
		for _, name in ipairs({ "system", "services" }) do
			if str(texts[name]) ~= "" and not string.find(texts[name], "already", 1, true) then
				table.insert(words, texts[name])
			end
		end
		return table.concat(words, ", ")
	elseif id == "themes" then
		return parts.count(found.themes, "theme") .. " of your own, " .. parts.count(found.wallpapers, "wallpaper")
	elseif id == "plugins" then
		local n = #list(found.plugins)
		return n == 0 and "None is missing here" or parts.count(n, "plugin") .. ", at the same versions. Checked again before they run"
	elseif id == "apps" then
		local apps = type(found.apps) == "table" and found.apps or {}
		local gone = #list(apps.gone)
		local n = #list(apps.packages) + #list(apps.foreign) + #list(apps.flatpaks) + #list(apps.catalog) - gone
		local text = n <= 0 and "None is missing here" or n .. " to install"
		if gone > 0 then
			text = text .. ", " .. gone .. (gone == 1 and " no longer exists" or " no longer exist")
		end
		return text .. (str(texts.extras) ~= "" and ("  ·  " .. texts.extras) or "")
	elseif id == "keys" then
		return number(found.keys) == 1 and "1 saved key, back into your keyring" or number(found.keys) .. " saved keys, back into your keyring"
	end
	local agents = #list((found.ai or {}).agents)
	return agents == 0 and "Boxy and what it remembers, speech to text" or "Boxy, " .. parts.count(agents, "agent") .. " and what they remember, speech to text"
end

local function switch(id, isOn, onChange)
	return kit.toggle({ key = "switch-" .. id, checked = isOn, onChange = function(v)
		onChange(v == true)
		render()
	end })
end

local function gigabytes(mb)
	return parts.size(number(mb) * 1048576)
end

local function modelsCard(found)
	local all = list(found.ai.models)
	local total = 0
	local picked = 0
	for _, model in ipairs(all) do
		total += number(model.size_mb)
		if models[model.id] then
			picked += 1
		end
	end
	local below = nil
	if isChoosingModels then
		below = {}
		for _, model in ipairs(all) do
			table.insert(below, ui.row({ key = "model-" .. model.id, align = "center", gap = 10, paddingV = 3, onClick = function()
				models[model.id] = not models[model.id]
				render()
			end }, { parts.tickBox(models[model.id] and "all" or "none"), ui.label({ text = model.id, fontSize = 12, flexGrow = 1, maxLines = 1 }), ui.label({ text = gigabytes(model.size_mb), fontSize = 11, color = "on_surface_variant" }) }))
		end
		table.insert(below, parts.small(gigabytes(found.ai.free_mb) .. " free on this computer", "models-free"))
	end
	return parts.card({ key = "part-models", glyph = "download", title = "AI models", sub = parts.count(#all, "model") .. ", " .. gigabytes(total) .. ". " .. (picked == 0 and "None is downloaded unless you choose it" or picked .. " chosen. They download last"), below = below, right = { parts.button("models-choose", isChoosingModels and "Close" or "Choose", function()
		isChoosingModels = not isChoosingModels
		render()
	end) } })
end

local function filesCard(found)
	local names = {}
	local more = 0
	for _, path in ipairs(list(found.files.paths)) do
		-- the folder with the snapshots of the settings goes with your files, but it is not one you know
		if string.find(path, "/bxos/backups/config", 1, true) == nil then
			if #names < 4 then
				table.insert(names, string.match(path, "[^/]+$") or path)
			else
				more += 1
			end
		end
	end
	local sub = table.concat(names, ", ") .. (more > 0 and (" and " .. more .. " more") or "") .. (str(found.files.size_text) ~= "" and ("  ·  " .. found.files.size_text) or "")
	local function way(id, title, text)
		return parts.choice("existing-" .. id, title, text, existing == id, function()
			existing = id
			render()
		end)
	end
	return parts.card({ key = "part-files", glyph = "folder", title = "Your files", sub = sub, right = { switch("files", withFiles, function(isOn)
		withFiles = isOn
	end) }, below = withFiles and {
		parts.small("When a file is here already:", "existing-why"),
		way("both", "Keep both", "the one from the backup gets the date in its name"),
		way("skip", "Keep mine", "only files that are missing come back"),
		way("replace", "Replace mine", "yours is overwritten"),
	} or nil })
end

local function partRows(found)
	local has = {}
	for _, id in ipairs(list(found.parts)) do
		has[id] = true
	end
	local rows = {}
	for _, group in ipairs(GROUPS) do
		local isThere = false
		for _, id in ipairs(group.parts) do
			isThere = isThere or has[id] == true
		end
		if isThere then
			table.insert(rows, parts.card({ key = "part-" .. group.id, glyph = group.glyph, title = group.label, sub = textOf(group.id, found), right = { switch(group.id, not isOff[group.id], function(isOn)
				isOff[group.id] = not isOn
			end) } }))
		end
	end
	if has.ai and not isOff.ai and type(found.ai) == "table" and #list(found.ai.models) > 0 then
		table.insert(rows, modelsCard(found))
	end
	if type(found.files) == "table" and #list(found.files.paths) > 0 then
		table.insert(rows, filesCard(found))
	end
	table.insert(rows, parts.card({ key = "part-never", glyph = "device-desktop", tone = "on_surface_variant", title = "Left out", sub = "Screens, disks, drivers and fingerprints belong to the old computer. Browser and mail profiles, databases, containers and virtual machines are not saved." }))
	return rows
end

local function chooseBody(items)
	table.insert(items, parts.back(computer, "From " .. place.label, function()
		goTo("where")
	end))
	local names = {}
	local seen = {}
	for _, row in ipairs(list(backups)) do
		if not seen[row.computer] then
			seen[row.computer] = true
			table.insert(names, { row.computer, row.computer })
		end
	end
	local rows = {}
	if #names > 1 then
		table.insert(rows, kit.dropdown({ key = "computer", label = "Computer", value = computer, options = names, open = isComputerOpen, onToggle = function(isOpen)
			isComputerOpen = isOpen
			render()
		end, onSelect = pickComputer }))
	end
	local mine = rowsOf(computer)
	local days = {}
	for i, row in ipairs(mine) do
		table.insert(days, { row.id, when(row.epoch) .. (i == 1 and #mine > 1 and ("  ·  newest of " .. #mine) or "") })
	end
	table.insert(rows, kit.dropdown({ key = "day", value = day, options = days, open = isDayOpen, onToggle = function(isOpen)
		isDayOpen = isOpen
		render()
	end, onSelect = pickDay }))
	local found = facts[day]
	local isReady = type(found) == "table" and found.why == nil
	if isReady then
		for _, row in ipairs(partRows(found)) do
			table.insert(rows, row)
		end
	elseif found then
		table.insert(rows, parts.line("alert-circle", found.why, "error", "facts-why"))
	else
		table.insert(rows, parts.small("Looking at what it has...", "facts-wait"))
	end
	table.insert(items, ui.scroll({ key = "choose-rows", flexGrow = 1, gap = 8 }, rows))
	table.insert(items, parts.small("How this computer is now is saved first, so you can undo it.", "choose-undo"))
	table.insert(items, parts.buttons("choose-buttons", {
		parts.button("choose-back", "Back", function()
			goTo("where")
		end),
		"",
		parts.button("choose-go", "Restore my machine", restore, "primary", "history", isReady and busy == "" and #chosenParts() > 0),
	}))
end

local function stepCard(step)
	local status = str(step.status)
	local isRunning = status == "running"
	local text = str(step.text)
	if isRunning and number(step.total) > 0 then
		text = "Installing " .. number(step.done) .. " of " .. number(step.total)
	elseif text == "" then
		text = status == "done" and "Done" or isRunning and "Working on it" or status == "failed" and "Did not work" or "Next"
	end
	local glyph = status == "done" and "circle-check" or isRunning and "loader-2" or status == "failed" and "alert-circle" or "circle-dashed"
	local tone = status == "done" and "primary" or isRunning and "tertiary" or status == "failed" and "error" or "on_surface_variant"
	return parts.card({ key = "step-" .. str(step.id), glyph = glyph, tone = tone, isOn = isRunning, title = str(step.label), sub = parts.sentence(text) })
end

-- The things that did not come back: { name, why, retry }
local function leftOf(steps)
	local all = {}
	for _, step in ipairs(steps) do
		for _, one in ipairs(list(step.left)) do
			table.insert(all, one)
		end
	end
	return all
end

local function share(steps)
	if #steps == 0 then
		return 0
	end
	local sum = 0
	for _, step in ipairs(steps) do
		if step.status == "done" or step.status == "failed" then
			sum += 1
		elseif step.status == "running" and number(step.total) > 0 then
			sum += number(step.done) / number(step.total)
		end
	end
	return sum / #steps
end

local function goingBody(items)
	local steps = list((machine or {}).steps)
	local isRunning = machine ~= nil and machine.running == true
	table.insert(items, ui.column({ key = "going-title", gap = 2 }, {
		ui.label({ text = "Restoring your machine", fontSize = 16, fontWeight = "bold" }),
		ui.label({ text = "You can keep using the desktop.", fontSize = 12, color = "on_surface_variant" }),
	}))
	table.insert(items, ui.progress({ key = "going-bar", progress = isRunning and share(steps) or 0, height = 10, radius = 5, fill = "primary", track = "on_surface/0.14" }))
	local rows = {}
	if isRunning then
		for _, step in ipairs(steps) do
			table.insert(rows, stepCard(step))
		end
		local left = leftOf(steps)
		if #left > 0 then
			local names = {}
			for i, one in ipairs(left) do
				if i <= 5 then
					table.insert(names, str(one.name))
				end
			end
			table.insert(rows, parts.card({ key = "going-left", glyph = "alert-triangle", tone = "tertiary", title = #left == 1 and "1 thing did not come back" or #left .. " things did not come back", sub = table.concat(names, ", ") .. ". You get the list at the end." }))
		end
	else
		table.insert(rows, parts.small("Opening the backup, and saving how this computer is now...", "going-wait"))
	end
	table.insert(items, ui.scroll({ key = "going-steps", flexGrow = 1, gap = 8 }, rows))
	table.insert(items, parts.small("You can close this window. It opens again when everything is done. After a restart of the computer, open it to go on from where it was.", "going-foot"))
end

local function stoppedBody(items)
	table.insert(items, parts.hero("stopped", "player-pause", "Your restore is not finished", { str(machine.computer) .. " as it was on " .. string.sub(str(machine.time), 1, 10), "It goes on from where it was." }))
	local rows = {}
	for _, step in ipairs(list(machine.steps)) do
		local isDone = step.status == "done"
		table.insert(rows, parts.line(isDone and "circle-check" or "circle-dashed", str(step.label), isDone and "primary" or "on_surface_variant", "step-" .. str(step.id)))
	end
	table.insert(items, ui.scroll({ key = "stopped-steps", flexGrow = 1, gap = 7 }, rows))
	if machine.needs_passphrase == true then
		table.insert(items, parts.field({ key = "again-" .. formKey, label = "Backup passphrase", value = "", isSecret = true, focus = true, onChange = function(v)
			passphrase = v or ""
			render()
		end, onSubmit = function()
			if passphrase ~= "" then
				goOn()
			end
		end }))
	end
	table.insert(items, parts.buttons("stopped-buttons", {
		parts.button("stopped-new", "Start another restore", function()
			goTo("where")
		end),
		"",
		parts.button("stopped-go", "Go on", goOn, "primary", "player-play", busy == "" and (machine.needs_passphrase ~= true or passphrase ~= "")),
	}))
end

local function doneBody(items)
	local steps = list(machine.steps)
	local left = leftOf(steps)
	local isUndone = result ~= nil and result.isUndone == true
	local isUnfinished = machine.unfinished == true
	local isGood = #left == 0 and not isUnfinished
	local title = isUndone and "Your settings are how they were before" or isGood and "Your machine is back" or "Your machine is back, but not with everything"
	local sub = isUndone and "New apps, plugins and keys stay. The desktop follows in a few seconds." or "Sign out and in again, so that every app sees its settings."
	table.insert(items, parts.card({ key = "finished", glyph = (isGood or isUndone) and "circle-check" or "alert-triangle", tone = (isGood or isUndone) and "primary" or "tertiary", isOn = true, title = title, sub = sub, right = not isUndone and str(machine.undo) ~= "" and { parts.button("finished-undo", busy ~= "" and busy or "Undo", undo, nil, "arrow-back-up", busy == "") } or nil }))
	local rows = {}
	for _, step in ipairs(steps) do
		table.insert(rows, stepCard(step))
	end
	if #left > 0 then
		table.insert(rows, 1, parts.heading("What did not come back"))
		for i, one in ipairs(left) do
			table.insert(rows, i + 1, parts.line(one.retry == true and "refresh-alert" or "alert-triangle", str(one.name) .. (str(one.why) ~= "" and (": " .. one.why) or ""), "tertiary", "left-" .. i))
		end
		table.insert(rows, #left + 2, parts.heading("What was done"))
	end
	table.insert(items, ui.scroll({ key = "finished-rows", flexGrow = 1, gap = 8 }, rows))
	table.insert(items, parts.buttons("finished-buttons", {
		isUnfinished and not isUndone and parts.button("finished-again", "Try again", function()
			goTo("stopped")
		end, nil, "refresh") or parts.button("finished-setup", "Look through Setup", function()
			noctalia.runAsync({ "noctalia", "msg", "panel-open", "bxos/setup:panel" })
		end),
		"",
		parts.button("finished-close", "Later", close),
		parts.button("finished-out", "Sign out now", function()
			bxos.run({ "system", "logout", "--yes" })
		end, "primary", "logout", busy == ""),
	}))
end

-- ---- the window ----

render = function()
	local header = {
		ui.glyph({ name = "device-laptop", size = 24, color = "secondary" }),
		ui.label({ text = "Restore my machine", fontSize = 16, fontWeight = "bold", flexGrow = 1 }),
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
	if view == "cloud" then
		if busy ~= "" then
			table.insert(items, parts.small(busy, "cloud-busy"))
		end
		places.body(items)
	elseif view == "shares" then
		sharesBody(items)
	elseif view == "password" then
		passwordBody(items)
	elseif view == "choose" and place ~= nil then
		chooseBody(items)
	elseif view == "going" then
		goingBody(items)
	elseif view == "stopped" and machine ~= nil then
		stoppedBody(items)
	elseif view == "done" and machine ~= nil then
		doneBody(items)
	else
		whereBody(items)
	end
	panel.render(ui.column({ fill = "surface", flexGrow = 1, gap = 10, padding = 14 }, items))
end

function onCloseClicked()
	close()
end

function onOpen(context)
	kit.frostOn("system:restore")
	closeButton = noctalia.getSetting("shell.show_close_buttons") ~= false
	isFromSetup = context == "setup" or (isFromSetup and context ~= "backups")
	panel.setWantsSecondTicks(true)
	note = nil
	places.forRestore(render, function()
		kind = place ~= nil and "cloud" or ""
		goTo("where")
	end, function(chosen)
		kind = "cloud"
		place = { from = chosen.place, label = chosen.label }
		goTo("where")
	end, install, "bxos/system:restore")
	places.fetch()
	places.goOn(function(isSigningIn)
		if isSigningIn then
			kind = "cloud"
			goTo("cloud")
		end
	end)
	render()
	if context == "undone" then
		result = { isUndone = true }
		askMachine(function()
			view = "done"
		end)
		return
	end
	if view == "done" or parts.collect("restore", finished) or parts.isWorking("restore") then
		return
	end
	-- a restore that another window started, or that was stopped
	askMachine(function()
		if machine == nil then
			return
		end
		if machine.running == true then
			view = "going"
			hasBeenSeen = true
			misses = 0
			parts.expect("restore", finished)
		elseif machine.unfinished == true and view == "where" and place == nil and kind == "" then
			view = "stopped"
		end
	end)
end

function onClose()
	kit.frostOff("system:restore")
	panel.setWantsSecondTicks(false)
	if view == "going" then
		if reopens > 0 and noctalia.nowMs() - startedMs < SETTLE_MS then
			reopens -= 1
			noctalia.runAsync({ "setsid", "sh", "-c", "(sleep 2; " .. OPEN .. ") > /dev/null 2>&1 < /dev/null &" })
		end
		return
	end
	-- the browser is in front while you sign in, and an undo shows that it worked
	if view == "cloud" or (view == "done" and noctalia.nowMs() - undoneMs < SETTLE_MS) then
		return
	end
	opened += 1
	busy = ""
	forgetSecrets()
	view = "where"
	kind = ""
	place = nil
	backups = nil
	facts = {}
end

function update()
	parts.tick()
	if view == "cloud" then
		places.tick()
	end
	if view == "going" and noctalia.nowMs() - machineMs >= STEPS_MS then
		askMachine(function()
			if view ~= "going" or machine == nil then
				return
			end
			if machine.running == true then
				hasBeenSeen = true
				misses = 0
				return
			end
			misses += 1
			-- it ended without an answer, for example because something stopped it
			if misses >= 3 and (hasBeenSeen or noctalia.nowMs() - startedMs > UNSEEN_MS) then
				parts.forget("restore")
				view = machine.unfinished == true and "stopped" or machine.known == true and "done" or "where"
			end
		end)
	end
end
