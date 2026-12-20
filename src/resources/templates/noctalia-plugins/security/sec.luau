--!nonstrict
-- The state and the shared pieces of the Security center (bxos/security). Every page module requires this file; a module is cached per entry,
-- so the panel and its pages share one copy while the panel is open.
--
-- Data: S.load(key, args, maxAgeMs) runs `bxos ARGS --json` and keeps the answer under key (S.get(key), S.errOf(key)). A page loads only its
-- own commands when it opens, so a callback never decodes more than one page's JSON.
-- Changes follow the plan protocol of the CLI: S.ask(title, args, after) runs `bxos ARGS` without --yes and shows the plan's lines in a card;
-- Confirm runs `bxos ARGS --yes`. When the plan has a sudo step and sudo wants a password, the card asks for it and hands it to
-- `bxos admin run --password-file=FILE --do="ARGS --yes"` (the file is mode 600 in the runtime folder `bxos admin status` names; admin run
-- reads and deletes it). The password is never on a command line and never kept. S.act(args, label, after) runs a command that is not a
-- change (a scan, a VPN connect) at once.
-- Colors are palette roles only, so the pages follow the active theme.

local bxos = require("./bxos.luau")
local kit = require("./kit.luau")

local S = {}

S.str = kit.str
S.page = "overview"
S.data = {}
S.err = {}
S.at = {}
S.loading = {}
S.busy = nil -- the label of a running S.act, or nil
S.note = nil -- { text, tone } shown under the page title
S.plan = nil -- { title, args, lines, state = loading|ready|password|running|done|error, text, admin, confirm, after }
S.boxy = false -- true once `ai agents --json` names a default agent (Boxy is set up)
S.render = function() end
S.go = function(_page) end

local str = kit.str

-- A list, or an empty one.
function S.list(v)
	return type(v) == "table" and v or {}
end

-- A number, or 0.
function S.num(v)
	return tonumber(v) or 0
end

-- True for true and "true" (a toggle hands either).
function S.truthy(v)
	return v == true or v == "true"
end

function S.get(key)
	return S.data[key]
end

function S.errOf(key)
	return S.err[key]
end

-- Loads `bxos ARGS --json` into S.data[key] unless it was loaded less than maxAgeMs ago (0 forces). Draws when the answer is in.
function S.load(key, args, maxAgeMs, timeoutMs)
	local now = noctalia.nowMs()
	if S.loading[key] then
		return
	end
	if maxAgeMs ~= 0 and S.at[key] ~= nil and now - S.at[key] < (maxAgeMs or 30000) then
		return
	end
	S.loading[key] = true
	local full = {}
	for _, a in ipairs(args) do
		table.insert(full, a)
	end
	table.insert(full, "--json")
	bxos.json(full, function(data, err)
		S.loading[key] = nil
		S.at[key] = noctalia.nowMs()
		if err ~= nil then
			S.err[key] = err
		else
			S.err[key] = nil
			S.data[key] = data
		end
		S.render()
	end, timeoutMs or 30000)
end

-- Forgets what was loaded, so the next S.load reads again.
function S.stale(...)
	for _, key in ipairs({ ... }) do
		S.at[key] = nil
	end
end

local function shq(s)
	return "'" .. string.gsub(str(s), "'", "'\\''") .. "'"
end
S.shq = shq

local function argv(args)
	local out = { bxos.command() }
	for _, a in ipairs(args) do
		table.insert(out, a)
	end
	return out
end

local function lines(text)
	local out = {}
	for line in string.gmatch(str(text), "[^\n]+") do
		if noctalia.string.trim(line) ~= "" then
			table.insert(out, line)
		end
	end
	return out
end

local function firstLine(text)
	local l = lines(text)
	return l[1] or ""
end

-- Opens a terminal that runs `bxos WORDS` and waits for Enter.
function S.terminal(words)
	local parts = { shq(bxos.command()) }
	for _, w in ipairs(words) do
		table.insert(parts, shq(w))
	end
	noctalia.runInTerminal(table.concat(parts, " ") .. "; echo; printf 'Press Enter to close. '; read -r _")
end

-- ---- changes: plan, confirm, admin ----

-- Shows the plan of `bxos ARGS` (run without --yes) and waits for Confirm. after() runs when the change is done.
function S.ask(title, args, after)
	S.plan = { title = title, args = args, lines = {}, state = "loading", text = "", admin = false, confirm = false, after = after }
	local mine = S.plan
	S.render()
	noctalia.runAsync(argv(args), function(res)
		if S.plan ~= mine then
			return
		end
		local out = lines(res.stdout)
		if res.exitCode == 2 and #out > 0 and string.sub(out[1], 1, 5) == "Plan:" then
			mine.lines = out
			mine.state = "ready"
			local all = table.concat(out, "\n")
			mine.admin = string.find(all, "sudo ", 1, true) ~= nil
			mine.confirm = string.find(all, "--yes", 1, true) ~= nil
		elseif res.exitCode == 0 then
			mine.state = "done"
			mine.text = #out > 0 and table.concat(out, " ") or "Nothing to change."
			if mine.after then
				mine.after()
			end
		else
			mine.state = "error"
			local why = firstLine(res.stderr)
			if why == "" then
				why = firstLine(res.stdout)
			end
			mine.text = why ~= "" and why or ("bxos exited with code " .. tostring(res.exitCode))
		end
		S.render()
	end, 60000)
end

local function finished(mine, err)
	if S.plan ~= mine then
		return
	end
	if err ~= nil then
		mine.state = "error"
		mine.text = string.find(err, "wrong password", 1, true) and "That password did not work. Try again." or err
		if string.find(err, "wrong password", 1, true) then
			mine.state = "password"
		end
	else
		mine.state = "done"
		mine.text = "Done."
		if mine.after then
			mine.after()
		end
	end
	S.render()
end

local function withYes(args)
	local out = {}
	for _, a in ipairs(args) do
		table.insert(out, a)
	end
	table.insert(out, "--yes")
	return out
end

-- Runs the shown plan with --yes, through the admin door when it has a sudo step and sudo wants a password.
function S.confirm()
	local mine = S.plan
	if mine == nil or mine.state ~= "ready" then
		return
	end
	mine.state = "running"
	S.render()
	local full = withYes(mine.args)
	if not mine.admin then
		local cmd = withYes(mine.args)
		table.insert(cmd, "--json")
		bxos.json(cmd, function(_, err)
			finished(mine, err)
		end, 900000)
		return
	end
	bxos.json({ "admin", "status", "--json" }, function(info, err)
		if S.plan ~= mine then
			return
		end
		if info == nil then
			finished(mine, "Could not check administrator access: " .. str(err))
			return
		end
		if info.needed ~= true then
			local cmd = withYes(mine.args)
			table.insert(cmd, "--json")
			bxos.json(cmd, function(_, why)
				finished(mine, why)
			end, 900000)
			return
		end
		-- `admin run --do` splits its text on spaces: a word with a space goes to a terminal, where sudo asks itself
		for _, a in ipairs(full) do
			if string.find(a, " ", 1, true) then
				S.terminal(full)
				finished(mine, nil)
				return
			end
		end
		mine.user = str(info.user)
		mine.dir = str(info.dir)
		mine.state = "password"
		mine.text = ""
		S.render()
	end, 20000)
end

-- Hands the typed password to `bxos admin run` through a private file.
function S.unlock(password)
	local mine = S.plan
	if mine == nil or mine.state ~= "password" then
		return
	end
	if str(password) == "" then
		mine.text = "Type your password."
		S.render()
		return
	end
	local file = mine.dir .. "/bxos-admin-" .. tostring(noctalia.nowMs()) .. ".pw"
	if mine.dir == "" or not noctalia.writeFile(file, password .. "\n") then
		mine.text = "Could not hand the password over safely."
		S.render()
		return
	end
	mine.state = "running"
	mine.text = ""
	S.render()
	bxos.json({ "admin", "run", "--password-file=" .. file, "--do=" .. table.concat(withYes(mine.args), " "), "--json" }, function(_, err)
		finished(mine, err)
	end, 900000)
end

function S.cancel()
	S.plan = nil
	S.render()
end

-- Runs a command that changes nothing to confirm (a scan, a VPN switch): a busy label while it runs, the reason when it fails.
function S.act(args, label, after, timeoutMs)
	if S.busy ~= nil then
		return
	end
	S.busy = label or "Working"
	S.note = nil
	S.render()
	bxos.run(args, function(ok, msg)
		S.busy = nil
		if not ok then
			S.note = { text = msg ~= "" and msg or "That did not work", tone = "error" }
		end
		if after then
			after(ok)
		end
		S.render()
	end, timeoutMs or 120000)
end

-- The words of a `bxos ...` fix line (the overview's checks carry them), without "bxos" and without --yes.
function S.words(line)
	local out = {}
	for w in string.gmatch(str(line), "%S+") do
		table.insert(out, w)
	end
	if out[1] == "bxos" then
		table.remove(out, 1)
	end
	local clean = {}
	for _, w in ipairs(out) do
		if w ~= "--yes" then
			table.insert(clean, w)
		end
	end
	return clean
end

-- ---- shared ui pieces ----

-- The card of the plan in progress (nil when there is none).
function S.planCard()
	local p = S.plan
	if p == nil then
		return nil
	end
	local kids = {
		ui.row({ align = "center", gap = 8 }, {
			ui.glyph({ name = p.state == "done" and "circle-check" or (p.state == "error" and "alert-triangle" or "list-check"), size = 18, color = p.state == "error" and "error" or "primary" }),
			ui.label({ text = p.title, fontSize = 13, fontWeight = "bold", flexGrow = 1, maxLines = 2 }),
		}),
	}
	if p.state == "loading" then
		table.insert(kids, ui.label({ text = "Reading the plan...", fontSize = 11, color = "on_surface_variant" }))
	end
	for i, l in ipairs(p.lines) do
		if i > 14 then
			break
		end
		table.insert(kids, ui.label({ key = "plan-l-" .. i, text = l, fontSize = 11, color = "on_surface_variant", maxLines = 3 }))
	end
	if p.admin and p.state == "ready" then
		table.insert(kids, ui.row({ gap = 6, align = "center" }, {
			ui.glyph({ name = "lock", size = 13, color = "tertiary" }),
			ui.label({ text = "Needs admin. BxOS asks for your password when sudo needs it.", fontSize = 10, color = "tertiary", maxLines = 2 }),
		}))
	end
	if p.state == "password" then
		table.insert(kids, ui.input({
			key = "sec-adminpw",
			placeholder = "Password for " .. str(p.user),
			password = true,
			controlSize = "sm",
			onChange = function(v)
				p.typed = v or ""
			end,
			onSubmit = function()
				S.unlock(p.typed or "")
			end,
		}))
		table.insert(kids, ui.label({ text = "Only passed to sudo, never saved.", fontSize = 10, color = "on_surface_variant" }))
	end
	if p.text ~= "" then
		table.insert(kids, ui.label({ text = p.text, fontSize = 11, color = p.state == "error" and "error" or "on_surface", maxLines = 4 }))
	end
	local buttons = {}
	if p.state == "ready" and p.confirm then
		table.insert(buttons, kit.pill("plan-ok", "check", "Confirm", function()
			S.confirm()
		end, "primary"))
	elseif p.state == "password" then
		table.insert(buttons, kit.pill("plan-unlock", "lock-open", "Unlock", function()
			S.unlock(p.typed or "")
		end, "primary"))
	elseif p.state == "running" then
		table.insert(buttons, kit.pill("plan-run", "loader", "Working", function() end))
	end
	if p.state ~= "running" then
		table.insert(buttons, kit.pill("plan-close", nil, (p.state == "done" or p.state == "error" or not p.confirm) and "Close" or "Cancel", function()
			S.cancel()
		end))
	end
	table.insert(kids, ui.row({ gap = 8, justify = "end" }, buttons))
	return ui.column({ key = "plan-card", gap = 6, paddingH = 14, paddingV = 12, radius = 14, fill = p.state == "error" and "error/0.12" or "primary/0.10", border = "primary/0.35", borderWidth = 1 }, kids)
end

-- A page title with a line under it.
function S.title(text, sub)
	local kids = { ui.label({ text = text, fontSize = 20, fontWeight = "bold", maxLines = 1 }) }
	if sub ~= nil and sub ~= "" then
		table.insert(kids, ui.label({ text = sub, fontSize = 11, color = "on_surface_variant", maxLines = 3 }))
	end
	return ui.column({ gap = 2 }, kids)
end

-- A soft card.
function S.card(key, kids, tone)
	return ui.column({ key = key, gap = 8, paddingH = 14, paddingV = 12, radius = 14, fill = tone and (tone .. "/0.12") or "on_surface/0.06" }, kids)
end

-- A message in the middle: loading, empty, an error.
function S.message(glyph, color, title, hint)
	local kids = {
		ui.glyph({ name = glyph, size = 22, color = color }),
		ui.label({ text = title, fontSize = 12, color = "on_surface_variant", textAlign = "center", maxLines = 4 }),
	}
	if hint ~= nil and hint ~= "" then
		table.insert(kids, ui.label({ text = hint, fontSize = 11, color = "on_surface_variant/0.7", textAlign = "center", maxLines = 4 }))
	end
	return ui.column({ paddingV = 18, align = "center", gap = 6 }, kids)
end

-- The loading or error block of a key, or nil once its data is in.
function S.waiting(key, what)
	if S.data[key] ~= nil then
		return nil
	end
	if S.err[key] ~= nil then
		return S.message("alert-triangle", "error", S.err[key], nil)
	end
	return S.message("loader", "on_surface_variant", "Reading " .. (what or "") .. "...", nil)
end

-- A small button.
function S.button(key, text, glyph, onClick, variant, enabled)
	return ui.button({ key = key, text = text, glyph = glyph, variant = variant or "outline", controlSize = "sm", enabled = enabled ~= false and S.busy == nil, onClick = onClick })
end

-- A row: glyph, title and a line under it, then trailing nodes.
function S.row(key, glyph, title, sub, trailing, tone)
	local mid = { ui.label({ text = title, fontSize = 13, fontWeight = "semibold", maxLines = 1 }) }
	if sub ~= nil and sub ~= "" then
		table.insert(mid, ui.label({ text = sub, fontSize = 10, color = "on_surface_variant", maxLines = 2 }))
	end
	local kids = {
		ui.glyph({ name = glyph, size = 18, color = tone or "on_surface_variant" }),
		ui.column({ gap = 1, flexGrow = 1 }, mid),
	}
	for _, t in ipairs(trailing or {}) do
		table.insert(kids, t)
	end
	return ui.row({ key = key, gap = 10, align = "center", paddingH = 12, paddingV = 8, radius = 12, fill = "on_surface/0.05" }, kids)
end

-- A state word: "On" in primary, "Off" muted, or a warning.
function S.state(on, onText, offText, offTone)
	if on then
		return kit.badge(onText or "On", "primary")
	end
	return kit.badge(offText or "Off", offTone)
end

-- Choice chips in a row: options = { { id, text } }; the current one is filled.
function S.chips(key, options, current, onPick)
	local kids = {}
	for _, o in ipairs(options) do
		local on = str(o[1]) == str(current)
		table.insert(kids, ui.button({
			key = key .. "-" .. str(o[1]),
			text = o[2],
			variant = on and "primary" or "outline",
			selected = on,
			controlSize = "sm",
			enabled = S.busy == nil,
			onClick = function()
				if not on then
					onPick(o[1])
				end
			end,
		}))
	end
	return ui.row({ gap = 6, align = "center" }, kids)
end

-- A section title.
S.section = kit.section
S.kv = kit.kv
S.badge = kit.badge
S.pill = kit.pill

return S
