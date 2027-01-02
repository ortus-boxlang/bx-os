--!nonstrict
-- The BxOS setup wizard as one window. The pages, their questions and which of them show all come from `bxos wizard state` (the panel holds
-- no wizard logic). A page that only changes the look is applied when you leave it (`wizard apply --page=ID`); the rest runs after the last page
-- (`wizard apply --live-done`, streamed as JSON lines). Answers live in a private file in the plugin data folder, used for this run only.
-- API keys are never in that file: a typed key goes to a 0600 file, `bxos secrets set NAME --from-file=F` reads it into the keyring, the file is
-- deleted at once and the answer becomes "stored".
-- The final run installs with sudo and has no terminal, so when sudo wants a password the panel asks for it once (`bxos admin status`), checks
-- it (`bxos admin check`), and hands it to `wizard apply --password-file=F` through a private file in the runtime folder that bxos deletes at
-- once. The password is never kept by the panel after the run starts.
-- An install made offline from the live USB (COMMAND-CONTRACT 13.93) comes first: while `welcome finish-online` says pending, the panel
-- shows Finishing BxOS (connect, then the password, then `welcome finish-online run`), and the pages load once that is done.
local kit = require("./kit.luau")
local bxos = require("./bxos.luau")

local ICONS = {
	look = "palette", top_bar = "layout-navbar", app_grid = "layout-grid", theme_page = "brush", desktop_feel = "adjustments",
	input_extras = "keyboard", ai = "sparkles", local_ai = "cpu", boxy_page = "robot", voice = "microphone", dev = "code", tools = "tool",
	containers = "box", apps = "apps", backups = "database", machines = "device-desktop", done = "confetti",
}
local AGENT_GLYPHS = {
	["claude-code"] = "asterisk", ["codex"] = "brand-openai", ["codex-cli"] = "brand-openai", ["opencode"] = "code", ["opencode-cli"] = "code",
	["cursor"] = "cube", ["gemini"] = "sparkles", ["gemini-cli"] = "sparkles", ["copilot"] = "brand-github-copilot",
	["copilot-cli"] = "brand-github-copilot", ["github-copilot"] = "brand-github-copilot", ["pi-agent"] = "terminal-2",
}

local state = nil -- the last `wizard state` answer: { pages, answers, steps }
local answers = {} -- what the person chose; sent back to `wizard state` to recompute what shows
local secrets = {} -- typed API keys by env name, in memory only, until the page is left
local storingKeys = false -- true while typed keys are being handed to `bxos secrets set`
local current = 1 -- index into the visible pages
local phase = "loading" -- loading | finish | pages | password | applying | done
local openKey = nil -- the dropdown that is open
local failure = nil -- a load error shown in place of the pages
local pageNote = "" -- a short status under the page (a live apply running or failed)
local steps = {} -- the final apply's step lines, in order
local result = nil -- the final envelope's data
local seq = kit.sequence()
local intro = false -- the Welcome to BxOS card before the first page
local introTick = 0 -- seconds since the card opened; each line of the card fades in on its own second
local moreOpen = false -- the More chapter (optional pages) is opened in the side list, so Next goes through its pages
local admin = nil -- the password page: { user, dir, upto, typed, note, busy, mode }; typed is cleared as soon as the run starts
local finishing = nil -- Finishing BxOS: { online, packages, checking, running, steps, done, ok, note }

local function str(v)
	return kit.str(v)
end

local function shellQuote(s)
	return "'" .. tostring(s):gsub("'", "'\\''") .. "'"
end

-- The private file the answers are kept in (this run only).
local function dataFile(name)
	local dir = noctalia.pluginDataDir()
	noctalia.mkdirAll(dir)
	return dir .. "/" .. name
end

-- Removes what this run left in the plugin data folder (answers, progress, the final run's lines); keys were never in it.
local function cleanup()
	for _, f in ipairs({ "answers.json", "apply-answers.json", "progress.json", "apply.jsonl", "finish.jsonl" }) do
		noctalia.removeFile(dataFile(f))
	end
end

-- Writes the answers where `bxos wizard` can read them; the marker key keeps an empty table an object in JSON.
local function saveAnswers()
	answers.__panel = true
	noctalia.writeFile(dataFile("answers.json"), noctalia.json.encode(answers))
	return dataFile("answers.json")
end

-- The pages that show now, in order: the optional ones (the More chapter) only while it is open.
local function visiblePages()
	local out = {}
	if state == nil then
		return out
	end
	for _, p in ipairs(state.pages or {}) do
		if p.visible ~= false and (moreOpen or p.optional ~= true) then
			table.insert(out, p)
		end
	end
	return out
end

-- How many optional pages would show if the More chapter were open.
local function optionalCount()
	local n = 0
	for _, p in ipairs(state ~= nil and state.pages or {}) do
		if p.visible ~= false and p.optional == true then
			n = n + 1
		end
	end
	return n
end

local function currentPage()
	local pages = visiblePages()
	if current > #pages then
		current = #pages
	end
	if current < 1 then
		current = 1
	end
	return pages[current]
end

local function contains(list, value)
	for _, v in ipairs(list or {}) do
		if tostring(v) == tostring(value) then
			return true
		end
	end
	return false
end

-- Loads the pages for the answers so far; keepAnswers false takes the machine's defaults (the first load).
local function reload(keepAnswers, done)
	local mine = seq.next()
	local args = { "wizard", "state", "--stage=welcome", "--json" }
	if keepAnswers then
		table.insert(args, 4, "--answers=" .. saveAnswers())
	end
	bxos.json(args, function(data, err)
		if not seq.isCurrent(mine) then
			return
		end
		if err ~= nil then
			failure = err
			phase = "loading"
			render()
			return
		end
		failure = nil
		state = data
		if not keepAnswers then
			answers = {}
			for k, v in pairs(data.answers or {}) do
				answers[k] = v
			end
			phase = "pages"
		else
			-- a question that just showed (Apps: Basic to Customize) starts from its default; an answer you gave is kept
			for k, v in pairs(data.answers or {}) do
				if answers[k] == nil then
					answers[k] = v
				end
			end
		end
		if done ~= nil then
			done()
		end
		render()
	end, 90000) -- the state scans the system: up to a minute and a half on a slow machine
end

-- One answer changed: keep it, recompute what shows, redraw at once.
local function setAnswer(id, value)
	answers[id] = value
	render()
	reload(true)
end

-- ---------------------------------------------------------------------------------------------------------------------------------------
-- One control per question type.

local function optionList(q)
	local out = {}
	for _, o in ipairs(q.options or {}) do
		table.insert(out, o)
	end
	return out
end

-- A small picture of how windows sit for one option: tiling, master, or a floating window with Mac dots or Windows buttons.
local function diagram(kind, on)
	local line = on and "primary" or "on_surface_variant"
	local function win(extra)
		extra = extra or {}
		extra.radius = 3
		extra.fill = on and "primary/0.35" or "on_surface/0.18"
		return ui.box(extra)
	end
	if kind == "tiling" then
		return ui.row({ gap = 3, height = 44, width = 72 }, { ui.column({ flexGrow = 1 }, { win({ flexGrow = 1 }) }), ui.column({ gap = 3, flexGrow = 1 }, { win({ flexGrow = 1 }), win({ flexGrow = 1 }) }) })
	elseif kind == "master" then
		return ui.row({ gap = 3, height = 44, width = 72 }, { ui.column({ flexGrow = 2 }, { win({ flexGrow = 1 }) }), ui.column({ gap = 3, flexGrow = 1 }, { win({ flexGrow = 1 }), win({ flexGrow = 1 }), win({ flexGrow = 1 }) }) })
	end
	local function dot(color)
		return ui.box({ width = 6, height = 6, radius = 3, fill = color })
	end
	local bar
	if kind == "mac" then
		bar = ui.row({ gap = 3, height = 10, align = "center", paddingH = 4 }, { dot("error"), dot("tertiary"), dot("primary") })
	else
		bar = ui.row({ gap = 3, height = 10, align = "center", justify = "end", paddingH = 4 }, { dot(line), dot(line), dot(line) })
	end
	return ui.column({ height = 44, width = 72, radius = 5, fill = on and "primary/0.18" or "on_surface/0.1" }, { bar, win({ flexGrow = 1 }) })
end

local function choiceControl(q)
	local opts = optionList(q)
	local value = tostring(answers[q.id])
	-- up to four short options read best as pills; more become a dropdown
	if #opts <= 4 then
		local cards = {}
		for _, o in ipairs(opts) do
			local on = tostring(o.value) == value
			local kids = {}
			if o.diagram ~= nil then
				table.insert(kids, diagram(tostring(o.diagram), on))
			end
			table.insert(kids, ui.label({ text = str(o.label), fontSize = 13, fontWeight = on and "bold" or "normal", color = on and "primary" or "on_surface", maxLines = 1 }))
			if o.description ~= nil and o.description ~= "" then
				table.insert(kids, ui.label({ text = str(o.description), fontSize = 10, color = "on_surface_variant", maxLines = 2 }))
			end
			table.insert(cards, ui.column({ key = "c-" .. q.id .. "-" .. tostring(o.value), gap = 2, flexGrow = 1, paddingH = 12, paddingV = 9, radius = 14, fill = on and "primary/0.14" or "on_surface/0.06", onClick = function() setAnswer(q.id, o.value) end }, kids))
		end
		-- up to three cards sit side by side (rows do not wrap), four stack
		if #opts <= 3 then
			return ui.row({ gap = 8 }, cards)
		end
		if opts[1].diagram ~= nil then
			return ui.column({ gap = 8 }, { ui.row({ gap = 8 }, { cards[1], cards[2] }), ui.row({ gap = 8 }, { cards[3], cards[4] }) })
		end
		return ui.column({ gap = 6 }, cards)
	end
	local list = {}
	for _, o in ipairs(opts) do
		table.insert(list, { o.value, str(o.label) })
	end
	return kit.dropdown({
		key = "dd-" .. q.id, value = value, options = list, open = openKey == q.id,
		onToggle = function(open) openKey = open and q.id or nil render() end,
		onSelect = function(id) openKey = nil setAnswer(q.id, id) end,
	})
end

local function multiControl(q)
	local chips = {}
	local chosen = type(answers[q.id]) == "table" and answers[q.id] or {}
	for _, o in ipairs(optionList(q)) do
		local on = contains(chosen, o.value)
		local glyph = AGENT_GLYPHS[tostring(o.icon or o.value)] or (o.icon ~= nil and "terminal-2" or nil)
		table.insert(chips, ui.row({ key = "m-" .. q.id .. "-" .. tostring(o.value), gap = 6, align = "center", paddingH = 12, paddingV = 7, radius = 16, fill = on and "primary/0.18" or "on_surface/0.06", onClick = function()
			local next = {}
			for _, v in ipairs(chosen) do
				if tostring(v) ~= tostring(o.value) then
					table.insert(next, v)
				end
			end
			if not on then
				table.insert(next, o.value)
			end
			setAnswer(q.id, next)
		end }, {
			ui.glyph({ name = on and "check" or (glyph or "plus"), size = 14, color = on and "primary" or "on_surface_variant" }),
			ui.label({ text = str(o.label), fontSize = 12, fontWeight = on and "bold" or "normal", color = on and "primary" or "on_surface", maxLines = 1 }),
		}))
	end
	-- chips do not wrap: three to a row
	local rows, row = {}, {}
	for _, c in ipairs(chips) do
		table.insert(row, c)
		if #row == 3 then
			table.insert(rows, ui.row({ gap = 6 }, row))
			row = {}
		end
	end
	if #row > 0 then
		table.insert(rows, ui.row({ gap = 6 }, row))
	end
	return ui.column({ gap = 6 }, rows)
end

local function control(q)
	if q.type == "choice" then
		return choiceControl(q)
	elseif q.type == "multi" then
		return multiControl(q)
	elseif q.type == "confirm" then
		return kit.toggleRow({ label = str(q.label), hint = q.help, checked = answers[q.id] == true, onChange = function(v) setAnswer(q.id, v) end })
	elseif q.type == "number" then
		return kit.sliderRow({ key = "n-" .. q.id, glyph = "adjustments", label = str(q.label), value = tonumber(answers[q.id]) or q.default or q.min or 0, min = q.min or 0, max = q.max or 10, step = 1, onChange = function(v) setAnswer(q.id, math.floor(v + 0.5)) end })
	elseif q.type == "text" then
		return ui.input({ key = "t-" .. q.id, value = str(answers[q.id]), placeholder = str(q.placeholder), fontSize = 13, onChange = function(v) answers[q.id] = v or "" end, onSubmit = function() reload(true) end })
	elseif q.type == "secret" then
		local stored = answers[q.id] == "stored"
		if stored then
			return ui.row({ gap = 8, align = "center" }, { ui.glyph({ name = "lock", size = 14, color = "primary" }), ui.label({ text = "Saved to your keyring", fontSize = 12, color = "primary" }) })
		end
		return ui.input({ key = "s-" .. q.id, password = true, value = "", placeholder = "Paste the key, or leave empty to add it later", fontSize = 13, onChange = function(v) secrets[q.env] = v or "" end })
	end
	return ui.spacer({})
end

-- One question block: its label, the control, then the help text. Toggles carry their own label and hint.
local function questionBlock(q)
	if q.type == "info" then
		return kit.card({ ui.label({ text = str(q.label), fontSize = 13, fontWeight = "bold" }), ui.label({ text = str(q.help), fontSize = 11, color = "on_surface_variant", maxLines = 4 }) })
	end
	if q.type == "confirm" or q.type == "number" then
		return control(q)
	end
	local kids = { ui.label({ text = str(q.label), fontSize = 13, fontWeight = "bold" }), control(q) }
	local help = q.help
	if q.type == "secret" then
		-- the wizard's own text says "as you press Enter"; here the key is saved when you leave the page
		help = "Typed hidden and saved to your keyring when you press Next. Never written to a file. Leave it empty to add it later: `bxos secrets set " .. str(q.env) .. "`."
	end
	if help ~= nil and help ~= "" then
		table.insert(kids, ui.label({ text = str(help), fontSize = 10, color = "on_surface_variant", maxLines = 3 }))
	end
	return ui.column({ gap = 6 }, kids)
end

-- ---------------------------------------------------------------------------------------------------------------------------------------
-- Leaving a page: store typed keys, apply a live page, move on.

-- Stores every typed key of the page in the keyring, one after the other, then calls done().
local function storeKeys(page, done)
	-- a second click must not move on while the first one is still storing
	if storingKeys then
		return
	end
	local pending = {}
	for _, q in ipairs(page.questions or {}) do
		if q.type == "secret" and q.visible ~= false and (secrets[q.env] or "") ~= "" then
			table.insert(pending, q)
		end
	end
	local function nextKey(i)
		local q = pending[i]
		if q == nil then
			storingKeys = false
			done()
			return
		end
		local file = dataFile("key-" .. tostring(noctalia.nowMs()) .. ".tmp")
		if not noctalia.writeFile(file, secrets[q.env] .. "\n") then
			storingKeys = false
			pageNote = "Could not hand the key over safely."
			render()
			return
		end
		secrets[q.env] = nil
		bxos.run({ "secrets", "set", q.env, "--from-file=" .. file }, function(ok, why)
			noctalia.removeFile(file)
			if not ok then
				storingKeys = false
				pageNote = "Could not save " .. q.env .. ": " .. str(why)
				render()
				return
			end
			answers[q.id] = "stored"
			nextKey(i + 1)
		end)
	end
	storingKeys = true
	nextKey(1)
end

local function goTo(delta)
	local pages = visiblePages()
	current = math.max(1, math.min(#pages, current + delta))
	openKey = nil
	pageNote = ""
	render()
end

-- A reload of Noctalia's config (a theme, the bar, the dock) closes every panel. So the work runs in a shell that outlives the panel and ends with
-- `panel-open`; a small progress file tells the panel that opens again where it was (answers.json holds the answers, never a key).
local OPEN = "noctalia msg panel-open bxos/setup:panel"

local function progressFile()
	return dataFile("progress.json")
end

local function writeProgress(fields)
	fields.at = noctalia.nowMs()
	noctalia.writeFile(progressFile(), noctalia.json.encode(fields))
end

-- The progress left by a panel that was closed by a reload, once: nil when there is none or it is old. Finishing BxOS can run for an hour,
-- so its record neither expires nor goes when read: it stays until its result has been shown (readFinish) or the run is found dead.
local function takeProgress()
	if not noctalia.fileExists(progressFile()) then
		return nil
	end
	local d = noctalia.json.decode(noctalia.readFile(progressFile()) or "")
	if type(d) == "table" and d.phase == "finishing" then
		return d
	end
	noctalia.removeFile(progressFile())
	-- `keep`: the person left for another panel on purpose, so the answers wait for a day, not for the three minutes of a reload
	local oldest = type(d) == "table" and d.keep == true and 86400000 or 180000
	if type(d) ~= "table" or noctalia.nowMs() - (d.at or 0) > oldest then
		return nil
	end
	return d
end

-- Reads the step lines the final run wrote; fills `steps` and, once the closing line is there, `result` and the done phase.
local function readLines()
	local text = noctalia.fileExists(dataFile("apply.jsonl")) and noctalia.readFile(dataFile("apply.jsonl")) or ""
	local list = {}
	for line in string.gmatch(text or "", "[^\n]+") do
		local d = noctalia.json.decode(line)
		if type(d) == "table" then
			if d.event == "step" then
				local found = false
				for i, s in ipairs(list) do
					if s.id == d.id then
						list[i] = d
						found = true
					end
				end
				if not found then
					table.insert(list, d)
				end
			elseif d.ok ~= nil then
				result = type(d.data) == "table" and d.data or {}
				result.ok = d.ok
				phase = "done"
			end
		end
	end
	steps = list
end

-- The answers of the shown questions on the first `upto` pages (all shown pages when nil), written for the final run: a page you did not go
-- through (Skip the rest) runs nothing.
local function answersThrough(upto)
	saveAnswers()
	local pages = visiblePages()
	local out = { __panel = true }
	for i, p in ipairs(pages) do
		if upto == nil or i <= upto then
			for _, q in ipairs(p.questions or {}) do
				if q.id ~= nil and q.type ~= "info" and q.visible ~= false and answers[q.id] ~= nil then
					out[q.id] = answers[q.id]
				end
			end
		end
	end
	local file = dataFile("apply-answers.json")
	noctalia.writeFile(file, noctalia.json.encode(out))
	return file
end

-- Writes the password to a new file in the private runtime folder `admin status` named (mode 700, yours only); nil when it cannot.
local function passwordFile(password)
	if admin == nil or str(admin.dir) == "" then
		return nil
	end
	local file = admin.dir .. "/bxos-setup-" .. tostring(noctalia.nowMs()) .. ".pw"
	if not noctalia.writeFile(file, password .. "\n") then
		return nil
	end
	return file
end

-- Starts the final run (the pages up to `upto`, all when nil); the steps show as the file fills, and the panel comes back if a reload closed
-- it. pwFile is the private password file for the steps' sudo, or nil when sudo needs none.
local function startApply(upto, pwFile)
	phase = "applying"
	steps = {}
	result = nil
	noctalia.removeFile(dataFile("apply.jsonl"))
	writeProgress({ phase = "applying" })
	panel.setWantsSecondTicks(true)
	render()
	local file = answersThrough(upto)
	-- the last page's Next applied every live page already; Skip the rest did not apply the page you are on, so the live pages run again
	local liveDone = upto == nil and " --live-done" or ""
	local pw = pwFile ~= nil and (" --password-file=" .. shellQuote(pwFile)) or ""
	local cmd = shellQuote(bxos.command()) .. " wizard apply --answers=" .. shellQuote(file) .. liveDone .. pw .. " --yes --json > " .. shellQuote(dataFile("apply.jsonl")) .. " 2>&1; " .. OPEN
	noctalia.runAsync({ "sh", "-c", cmd })
end

-- Finishing BxOS: runs `welcome finish-online run` in a shell that outlives the panel (bxos init can reload Noctalia), its lines in finish.jsonl.
local function startFinish(pwFile)
	phase = "finish"
	finishing = finishing or {}
	finishing.running = true
	finishing.steps = {}
	finishing.done = false
	finishing.note = ""
	noctalia.removeFile(dataFile("finish.jsonl"))
	writeProgress({ phase = "finishing" })
	panel.setWantsSecondTicks(true)
	render()
	local pw = pwFile ~= nil and (" --password-file=" .. shellQuote(pwFile)) or ""
	local cmd = shellQuote(bxos.command()) .. " welcome finish-online run" .. pw .. " --yes --json > " .. shellQuote(dataFile("finish.jsonl")) .. " 2>&1; " .. OPEN
	noctalia.runAsync({ "sh", "-c", cmd })
end

-- Reads the lines the finishing run wrote: its steps, and once the closing line is there, whether it worked.
local function readFinish()
	if finishing == nil then
		return
	end
	local text = noctalia.fileExists(dataFile("finish.jsonl")) and noctalia.readFile(dataFile("finish.jsonl")) or ""
	local list = {}
	for line in string.gmatch(text or "", "[^\n]+") do
		local d = noctalia.json.decode(line)
		if type(d) == "table" then
			if d.event == "step" then
				local found = false
				for i, s in ipairs(list) do
					if s.id == d.id then
						list[i] = d
						found = true
					end
				end
				if not found then
					table.insert(list, d)
				end
			elseif d.ok ~= nil then
				-- the result is on screen now: the record a reload would come back to is not needed any more
				noctalia.removeFile(progressFile())
				finishing.done = true
				finishing.running = false
				finishing.ok = d.ok == true
				local data = type(d.data) == "table" and d.data or {}
				finishing.note = d.ok and "" or (str(data.error) ~= "" and str(data.error) or "Finishing did not work.")
			end
		end
	end
	finishing.steps = list
end

-- The Welcome card, then the pages (loaded fresh).
local function startPages()
	finishing = nil
	phase = "loading"
	intro = true
	introTick = 0
	panel.setWantsSecondTicks(true)
	render()
	reload(false)
end

-- Asks `welcome finish-online` again (Check again, and when the panel opens); with nothing to finish, the pages.
local function checkFinish()
	finishing = finishing or {}
	finishing.checking = true
	render()
	bxos.json({ "welcome", "finish-online", "--json" }, function(d, err)
		if finishing == nil then
			return
		end
		finishing.checking = false
		-- the pages only on a clear "nothing to finish"; a failed check is shown, with Check again
		if type(d) ~= "table" then
			finishing.statusError = true
			finishing.note = "Could not check whether BxOS still needs finishing: " .. str(err ~= nil and err or "no answer")
			phase = "finish"
			render()
			return
		end
		if d.pending ~= true then
			startPages()
			return
		end
		finishing.statusError = false
		finishing.note = ""
		finishing.online = d.online == true
		finishing.packages = d.packages or {}
		phase = "finish"
		render()
	end, 20000)
end

-- Finish now: the password page first when sudo wants one, then the run.
local function finishNow()
	-- one worker at a time: a second click while the admin check runs does nothing
	if finishing == nil or finishing.starting or finishing.running then
		return
	end
	finishing.starting = true
	render()
	bxos.json({ "admin", "status", "--json" }, function(info, _err)
		if finishing ~= nil then
			finishing.starting = false
		end
		if type(info) == "table" and info.needed == true and info.available == true then
			admin = { user = str(info.user), dir = str(info.dir), typed = "", note = "", busy = false, mode = "finish" }
			phase = "password"
			render()
			return
		end
		startFinish(nil)
	end, 20000)
end

-- The final run: when sudo wants a password (and it can be handed over safely) the password page comes first; otherwise the run starts now.
local function applyAll(upto)
	pageNote = "Checking administrator access..."
	render()
	bxos.json({ "admin", "status", "--json" }, function(info, _err)
		pageNote = ""
		if type(info) == "table" and info.needed == true and info.available == true then
			admin = { user = str(info.user), dir = str(info.dir), upto = upto, typed = "", note = "", busy = false }
			phase = "password"
			render()
			return
		end
		startApply(upto, nil)
	end, 20000)
end

-- The password page's Continue (or Enter): checks the password, then starts the run with it.
local function unlock()
	if admin == nil or admin.busy then
		return
	end
	local typed = str(admin.typed)
	if typed == "" then
		admin.note = "Type your password."
		render()
		return
	end
	local check = passwordFile(typed)
	if check == nil then
		admin.note = "Could not hand the password over safely."
		render()
		return
	end
	admin.busy = true
	admin.note = ""
	render()
	bxos.json({ "admin", "check", "--password-file=" .. check, "--json" }, function(_, err)
		if admin == nil then
			return
		end
		admin.busy = false
		if err ~= nil then
			admin.typed = ""
			admin.note = "That password was not accepted. Try again."
			render()
			return
		end
		local file = passwordFile(typed)
		local upto = admin.upto
		local mode = admin.mode
		admin = nil
		if mode == "finish" then
			startFinish(file)
			return
		end
		startApply(upto, file)
	end, 40000)
end

-- The password page: whose password, why, the hidden field (focused, Enter continues) and Back to the pages.
local function passwordView()
	local a = admin or {}
	local kids = {
		ui.label({ text = (a.mode == "finish" and "Finishing BxOS installs the rest of it with sudo." or "Setup installs your apps and tools with sudo.") .. " Type the password for " .. str(a.user) .. " once. It is used for this run only and never saved.", fontSize = 13, color = "on_surface_variant", maxLines = 3 }),
		ui.input({
			key = "setup-adminpw",
			value = str(a.typed),
			placeholder = "Password for " .. str(a.user),
			password = true,
			focus = true,
			onChange = function(v)
				if admin ~= nil then
					admin.typed = v or ""
				end
			end,
			onSubmit = function()
				unlock()
			end,
		}),
	}
	if str(a.note) ~= "" then
		table.insert(kids, ui.label({ text = str(a.note), fontSize = 12, color = "error", maxLines = 2 }))
	end
	-- Continue sits centered under the field, not in the footer: it reads as the page's one action.
	-- align = "center" keeps the pill its own height (a row stretches its children by default, which made it a tall block)
	table.insert(kids, ui.row({ justify = "center", align = "center" }, { kit.pill("pw-go", "lock-open", "Continue", function() unlock() end, "primary") }))
	local footer = kit.footer({
		hint = a.busy and "Checking the password..." or "",
		leading = { kit.pill("pw-back", "chevron-left", "Back", function()
			phase = (admin ~= nil and admin.mode == "finish") and "finish" or "pages"
			admin = nil
			render()
		end) },
	})
	panel.render(ui.column({ gap = 14, paddingH = 24, paddingV = 20, flexGrow = 1, fill = "surface", radius = 20 }, {
		kit.header({ glyph = "lock", title = "Administrator password", caption = "Setup" }),
		ui.column({ gap = 12, flexGrow = 1, justify = "center", paddingH = 60 }, kids),
		footer,
	}))
end

-- Next: store keys, apply the page now when it is a live one, then move on (or finish on the last page).
local function nextPage()
	local page = currentPage()
	if page == nil then
		return
	end
	local pages = visiblePages()
	local last = current >= #pages
	storeKeys(page, function()
		saveAnswers()
		local function advance()
			pageNote = ""
			if last then
				applyAll()
			else
				goTo(1)
			end
		end
		if page.live == true then
			pageNote = "Applying " .. str(page.title) .. "..."
			render()
			local from = current
			writeProgress({ phase = "pages", next = current + 1, last = last })
			local cmd = shellQuote(bxos.command()) .. " wizard apply --answers=" .. shellQuote(dataFile("answers.json")) .. " --page=" .. page.id .. " --yes --json > /dev/null 2>&1; rc=$?; " .. OPEN .. " >/dev/null 2>&1; exit $rc"
			noctalia.runAsync({ "sh", "-c", cmd }, function(res)
				-- still the same panel (nothing reloaded): go on here, unless it was already reopened and moved
				noctalia.removeFile(progressFile())
				if current ~= from then
					return
				end
				if res.exitCode ~= 0 then
					pageNote = str(page.title) .. " could not be applied (exit " .. tostring(res.exitCode) .. ")"
					render()
					return
				end
				advance()
			end, 120000)
		else
			advance()
		end
	end)
end

local function skipAll()
	bxos.run({ "welcome", "skip", "--json" }, function()
		cleanup()
		panel.close()
	end)
end

-- Skip the rest: keep this page's keys, then apply the pages so far (the live ones again, this page's included) and end Setup.
local function skipRest()
	local page = currentPage()
	if page == nil then
		return
	end
	storeKeys(page, function()
		applyAll(current)
	end)
end

-- ---------------------------------------------------------------------------------------------------------------------------------------
-- Layout: a sidebar of pages, the questions, a footer.

local function sidebarRow(i, p)
	local on = i == current
	local done = i < current
	return ui.row({ key = "sb-" .. p.id, gap = 10, align = "center", paddingH = 12, paddingV = 7, radius = 14, fill = on and "primary/0.16" or nil }, {
		ui.glyph({ name = done and "circle-check" or (ICONS[p.id] or "circle"), size = 17, color = (on or done) and "primary" or "on_surface_variant" }),
		ui.label({ text = str(p.title), fontSize = 13, fontWeight = on and "bold" or "normal", color = on and "primary" or "on_surface", maxLines = 1 }),
	})
end

-- Opens or closes the More chapter; closing it while on one of its pages goes back to the page before them.
local function toggleMore()
	local page = currentPage()
	moreOpen = not moreOpen
	if not moreOpen and page ~= nil and page.optional == true then
		for i, p in ipairs(visiblePages()) do
			if p.optional ~= true then
				current = i
			end
			if p.kind == "done" then
				break
			end
		end
	elseif page ~= nil then
		for i, p in ipairs(visiblePages()) do
			if p.id == page.id then
				current = i
			end
		end
	end
	render()
end

-- The side list: the pages grouped by chapter. The More chapter is one row that opens it.
local function sidebar(pages)
	local rows = {}
	local chapter = nil
	local moreShown = false
	local all = state ~= nil and state.pages or {}
	local at = 0
	for _, p in ipairs(all) do
		if p.visible ~= false then
			local ch = str(p.chapter)
			if p.optional == true and not moreOpen then
				if not moreShown then
					moreShown = true
					table.insert(rows, ui.row({ key = "sb-more", gap = 10, align = "center", paddingH = 12, paddingV = 7, radius = 14, fill = "on_surface/0.05", onClick = function() toggleMore() end }, {
						ui.glyph({ name = "chevron-right", size = 17, color = "on_surface_variant" }),
						ui.label({ text = (ch ~= "" and ch or "More") .. " (" .. tostring(optionalCount()) .. ", optional)", fontSize = 13, color = "on_surface_variant", maxLines = 1 }),
					}))
				end
			else
				if ch ~= chapter then
					chapter = ch
					if ch ~= "" then
						local label = ui.label({ text = string.upper(ch), fontSize = 10, fontWeight = "bold", color = "on_surface_variant", maxLines = 1 })
						if p.optional == true then
							-- the open More chapter: its title closes it again
							table.insert(rows, ui.row({ key = "ch-" .. ch, gap = 6, align = "center", paddingH = 12, paddingV = 4, onClick = function() toggleMore() end }, {
								ui.glyph({ name = "chevron-down", size = 13, color = "on_surface_variant" }),
								label,
							}))
						else
							table.insert(rows, ui.row({ key = "ch-" .. ch, gap = 6, align = "center", paddingH = 12, paddingV = 4 }, { label }))
						end
					end
				end
				at = at + 1
				table.insert(rows, sidebarRow(at, p))
			end
		end
	end
	return ui.column({ width = 220 }, { ui.scroll({ key = "sidebar", flexGrow = 1, gap = 2, paddingV = 4 }, rows) })
end

-- The closing page: the keys to remember, each as its combo and what it does.
local function doneBody(page)
	local kids = {}
	if page.intro ~= nil and page.intro ~= "" then
		table.insert(kids, ui.label({ text = str(page.intro), fontSize = 12, color = "on_surface_variant", maxLines = 4 }))
	end
	local rows = {}
	for _, k in ipairs(page.keys or {}) do
		table.insert(rows, ui.row({ key = "key-" .. str(k.id), gap = 12, align = "center", paddingV = 4 }, {
			ui.row({ width = 190, paddingH = 10, paddingV = 5, radius = 8, fill = "on_surface/0.08" }, { ui.label({ text = str(k.combo), fontSize = 12, fontWeight = "bold", color = "primary", maxLines = 1 }) }),
			ui.label({ text = str(k.label), fontSize = 13, color = "on_surface", maxLines = 1 }),
		}))
	end
	table.insert(kids, kit.card(rows))
	return kids
end

-- Boxy's settings are their own window. This one closes for it, so the answers are kept for when Setup opens again. Closing forgets the
-- typed keys, so they go to the keyring first; when that fails the window stays open and says why.
local function customizeBoxy()
	local page = currentPage()
	if page == nil then
		return
	end
	storeKeys(page, function()
		saveAnswers()
		writeProgress({ phase = "pages", next = current, keep = true })
		noctalia.togglePanel("bxos/boxy-settings:panel")
	end)
end

local function pageBody(page)
	if page.kind == "done" then
		return doneBody(page)
	end
	local kids = {}
	if page.intro ~= nil and page.intro ~= "" then
		table.insert(kids, ui.label({ text = str(page.intro), fontSize = 12, color = "on_surface_variant", maxLines = 4 }))
	end
	for _, q in ipairs(page.questions or {}) do
		if q.visible ~= false then
			table.insert(kids, questionBlock(q))
		end
	end
	if page.id == "boxy_page" then
		table.insert(kids, ui.row({ gap = 10, align = "center" }, { kit.pill("boxy-customize", "settings", "Customize Boxy...", customizeBoxy) }))
		table.insert(kids, ui.label({ text = "Opens Boxy settings. Open Setup again to carry on from this page.", fontSize = 11, color = "on_surface_variant" }))
	end
	return kids
end

local function stepRow(s)
	local glyph, tone = "loader", "on_surface_variant"
	if s.status == "done" then
		glyph, tone = "circle-check", "primary"
	elseif s.status == "failed" then
		glyph, tone = "alert-circle", "error"
	elseif s.status == "skipped" then
		glyph, tone = "player-skip-forward", "on_surface_variant"
	end
	local text = str(s.title)
	if s.status == "failed" and s.output ~= nil and s.output ~= "" then
		text = text .. ": " .. string.match(tostring(s.output), "^[^\n]*")
	elseif s.status == "skipped" and s.reason ~= nil then
		text = text .. ": " .. string.match(tostring(s.reason), "^[^\n;]*")
	end
	return ui.row({ gap = 10, align = "center", paddingV = 3 }, { ui.glyph({ name = glyph, size = 16, color = tone }), ui.label({ text = text, fontSize = 12, color = s.status == "failed" and "error" or "on_surface", maxLines = 2 }) })
end

-- Finish: a run with failures still counts as done (`welcome skip` writes the marker), so Setup does not open again at every login; a clean
-- run wrote it already. Then the BxOS tour opens once (`tour open --unless-done`: not again once this user has seen it to the end).
local function finish()
	if result ~= nil and result.ok then
		cleanup()
		panel.close()
		bxos.run({ "tour", "open", "--unless-done" })
		return
	end
	bxos.run({ "welcome", "skip", "--json" }, function()
		cleanup()
		panel.close()
		bxos.run({ "tour", "open", "--unless-done" })
	end)
end

local function progressView()
	local rows = {}
	for _, s in ipairs(steps) do
		table.insert(rows, stepRow(s))
	end
	local title = phase == "done" and (result ~= nil and result.ok and "Your desktop is ready" or "Done, with a few things to look at") or "Setting up your desktop"
	local hint = "This can take a few minutes."
	if phase == "done" then
		local function count(list)
			return type(list) == "table" and #list or 0
		end
		hint = tostring(count(result and result.done)) .. " done, " .. tostring(count(result and result.skipped)) .. " skipped, " .. tostring(count(result and result.failed)) .. " failed. Fix the red ones later with the command shown."
	end
	local footer = kit.footer({
		hint = hint,
		buttons = phase == "done" and { kit.pill("finish", "check", "Finish", function() finish() end, "primary") } or {},
	})
	panel.render(ui.column({ gap = 14, paddingH = 24, paddingV = 20, flexGrow = 1, fill = "surface", radius = 20 }, {
		kit.header({ glyph = phase == "done" and "confetti" or "loader", title = title, caption = "Setup" }),
		ui.row({ flexGrow = 1 }, { ui.scroll({ flexGrow = 1, gap = 4 }, rows) }),
		footer,
	}))
end

-- A line of the intro card: invisible (but holding its room) until its second comes, so nothing jumps while the card builds up.
local function introLine(at, glyph, text)
	local on = introTick >= at
	return ui.row({ gap = 10, align = "center", opacity = on and 1 or 0 }, {
		ui.glyph({ name = glyph, size = 18, color = "primary" }),
		ui.label({ text = text, fontSize = 14, color = "on_surface" }),
	})
end

-- The Welcome to BxOS card: the mark, the name, one line of what this is, three things the next pages set up, and a way in.
local function introView()
	local ready = introTick >= 2
	panel.render(ui.column({ gap = 18, paddingH = 24, paddingV = 20, flexGrow = 1, fill = "surface", radius = 20, align = "center", justify = "center" }, {
		ui.column({ width = 84, height = 84, radius = 42, fill = "primary", align = "center", justify = "center" }, {
			ui.glyph({ name = "robot", size = 44, color = "on_primary" }),
		}),
		ui.label({ text = "Welcome to BxOS", fontSize = 30, fontWeight = "bold", color = "on_surface", opacity = introTick >= 1 and 1 or 0 }),
		ui.label({ text = "A developer OS built around BoxLang. Start fresh, or bring back a machine you already set up.", fontSize = 14, color = "on_surface_variant", opacity = introTick >= 2 and 1 or 0, maxLines = 2 }),
		ui.column({ gap = 10, align = "start" }, {
			introLine(3, "palette", "Pick a theme and how the desktop feels"),
			introLine(4, "code", "Set up your tools and apps"),
			introLine(5, "robot", "Set up your coding agents and Boxy"),
		}),
		ready and kit.pill("start", "chevron-right", "Get started", function()
			intro = false
			if phase == "pages" then
				panel.setWantsSecondTicks(false)
			end
			render()
		end, "primary") or ui.spacer({ height = 36 }),
		ready and kit.pill("restore-machine", "device-laptop", "Restore my machine", function()
			noctalia.runAsync({ "noctalia", "msg", "panel-open", "bxos/system:restore", "setup" })
		end) or ui.spacer({ height = 36 }),
		ready and kit.pill("skip-intro", "player-skip-forward", "Skip setup", function() skipAll() end) or ui.spacer({ height = 36 }),
	}))
end

-- Finishing BxOS: what happened (installed offline), the network, then Finish now; the steps while it runs; Try again when it failed.
local function finishView()
	local f = finishing or {}
	local kids = {
		ui.label({ text = "BxOS was installed from the USB stick without the internet. The rest of it downloads now, then Setup goes on.", fontSize = 13, color = "on_surface_variant", maxLines = 3 }),
	}
	local buttons = {}
	if f.running or f.done then
		local rows = {}
		for _, s in ipairs(f.steps or {}) do
			table.insert(rows, stepRow(s))
		end
		table.insert(kids, ui.row({ flexGrow = 1 }, { ui.scroll({ flexGrow = 1, gap = 4 }, rows) }))
		if f.done and f.ok then
			table.insert(buttons, kit.pill("fo-go", "chevron-right", "Continue to Setup", function()
				noctalia.removeFile(dataFile("finish.jsonl"))
				noctalia.removeFile(progressFile())
				startPages()
			end, "primary"))
		elseif f.done then
			table.insert(buttons, kit.pill("fo-retry", "refresh", "Try again", function() finishNow() end, "primary"))
		end
	else
		local online = f.online == true
		table.insert(kids, ui.row({ gap = 10, align = "center" }, {
			ui.glyph({ name = online and "wifi" or "wifi-off", size = 20, color = online and "primary" or "error" }),
			ui.label({ text = online and "Connected to the internet." or "Not connected. Connect to Wi-Fi or a cable from the top bar.", fontSize = 13 }),
		}))
		if #(f.packages or {}) > 0 then
			table.insert(kids, ui.label({ text = "For this computer it also adds: " .. table.concat(f.packages, ", "), fontSize = 12, color = "on_surface_variant", maxLines = 3 }))
		end
		if online and not f.statusError then
			table.insert(buttons, kit.pill("fo-go", "download", f.starting and "Starting..." or "Finish now", function() finishNow() end, "primary"))
		else
			table.insert(buttons, kit.pill("fo-check", "refresh", f.checking and "Checking..." or "Check again", function() checkFinish() end, "primary"))
		end
	end
	if str(f.note) ~= "" then
		table.insert(kids, ui.label({ text = str(f.note), fontSize = 12, color = "error", maxLines = 3 }))
	end
	local footer = kit.footer({
		hint = f.running and "This can take a while." or "",
		leading = (not f.running) and { kit.pill("fo-later", "clock", "Later", function() panel.close() end) } or {},
		buttons = buttons,
	})
	panel.render(ui.column({ gap = 14, paddingH = 24, paddingV = 20, flexGrow = 1, fill = "surface", radius = 20 }, {
		kit.header({ glyph = f.running and "loader" or "download", title = "Finishing BxOS", caption = "Setup" }),
		ui.column({ gap = 12, flexGrow = 1 }, kids),
		footer,
	}))
end

function render()
	if phase == "finish" then
		finishView()
		return
	end
	if intro and phase ~= "applying" and phase ~= "done" and (state ~= nil or phase == "loading") and failure == nil then
		introView()
		return
	end
	if phase == "applying" or phase == "done" then
		progressView()
		return
	end
	if phase == "password" then
		passwordView()
		return
	end
	local pages = visiblePages()
	local page = currentPage()
	if state == nil or page == nil then
		panel.render(ui.column({ gap = 12, paddingH = 24, paddingV = 20, flexGrow = 1, fill = "surface", radius = 20, align = "center", justify = "center" }, {
			ui.glyph({ name = failure ~= nil and "alert-circle" or "loader", size = 28, color = failure ~= nil and "error" or "on_surface_variant" }),
			ui.label({ text = failure ~= nil and failure or "Loading the setup pages", fontSize = 13, color = failure ~= nil and "error" or "on_surface_variant", maxLines = 4 }),
			failure ~= nil and kit.pill("retry", "refresh", "Try again", function() reload(false) end) or ui.spacer({}),
		}))
		return
	end
	local last = current >= #pages
	local buttons = {}
	if current > 1 then
		table.insert(buttons, kit.pill("back", "chevron-left", "Back", function() goTo(-1) end))
	end
	table.insert(buttons, kit.pill("next", last and "check" or "chevron-right", last and "Apply" or "Next", function() nextPage() end, "primary"))
	-- Skip setup ends it with nothing applied; Skip the rest (once a page was done) applies the pages so far and ends it
	local leading = { kit.pill("skip", "player-skip-forward", "Skip setup", function() skipAll() end) }
	if current > 1 and not last then
		table.insert(leading, kit.pill("skip-rest", "player-track-next", "Skip the rest", function() skipRest() end))
	end
	local footer = kit.footer({
		hint = pageNote ~= "" and pageNote or ("Step " .. tostring(current) .. " of " .. tostring(#pages)),
		hintColor = pageNote ~= "" and "primary" or "on_surface_variant",
		leading = leading,
		buttons = buttons,
	})
	panel.render(ui.column({ gap = 14, paddingH = 24, paddingV = 20, flexGrow = 1, fill = "surface", radius = 20 }, {
		kit.header({ glyph = ICONS[page.id] or "wand", title = str(page.title), caption = str(page.chapter) ~= "" and str(page.chapter) or "Welcome to BxOS" }),
		ui.row({ gap = 18, flexGrow = 1 }, {
			sidebar(pages),
			ui.scroll({ key = "pg-" .. tostring(page.id), flexGrow = 1, gap = 14 }, pageBody(page)),
		}),
		footer,
	}))
end

function onOpen(_context)
	openKey = nil
	storingKeys = false
	pageNote = ""
	secrets = {}
	steps = {}
	result = nil
	local back = takeProgress()
	if back ~= nil then
		-- reopened after a reload: carry on where the wizard was
		local saved = noctalia.json.decode(noctalia.readFile(dataFile("answers.json")) or "")
		answers = type(saved) == "table" and saved or {}
		if back.phase == "finishing" then
			phase = "finish"
			finishing = { running = true, steps = {} }
			panel.setWantsSecondTicks(true)
			readFinish()
			render()
			if not finishing.done then
				-- no result yet: is the run still going, or did it die (a restart, a crash)?
				bxos.json({ "welcome", "finish-online", "--json" }, function(d, _err)
					if finishing == nil or finishing.done or type(d) ~= "table" or d.running == true then
						return
					end
					noctalia.removeFile(progressFile())
					finishing.running = false
					finishing.online = d.online == true
					finishing.packages = d.packages or {}
					finishing.note = "Finishing stopped before it ended. Finish now starts it again."
					panel.setWantsSecondTicks(false)
					if d.pending ~= true then
						startPages()
						return
					end
					render()
				end, 20000)
			end
			return
		end
		if back.phase == "applying" then
			phase = "applying"
			panel.setWantsSecondTicks(true)
			readLines()
			render()
			return
		end
		phase = "loading"
		render()
		reload(true, function()
			phase = "pages"
			if back.last then
				applyAll()
				return
			end
			current = back.next or 1
		end)
		return
	end
	current = 1
	phase = "loading"
	intro = false
	finishing = nil
	render()
	-- an offline install first: Finishing BxOS; otherwise the Welcome card and the pages
	checkFinish()
end

-- Once a second while the final run is going: show the steps it has written.
function update()
	if phase == "finish" then
		if finishing ~= nil and finishing.running then
			readFinish()
			if not finishing.running then
				panel.setWantsSecondTicks(false)
			end
			render()
		end
		return
	end
	if intro then
		introTick = introTick + 1
		render()
		return
	end
	if phase == "applying" then
		readLines()
		if phase == "done" then
			panel.setWantsSecondTicks(false)
		end
		render()
	end
end

function onClose()
	secrets = {}
	if phase == "password" then
		phase = (admin ~= nil and admin.mode == "finish") and "finish" or "pages"
		admin = nil
	end
end
