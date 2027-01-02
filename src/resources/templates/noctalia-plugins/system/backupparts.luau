--!nonstrict
-- The pieces the backup screens of BxOS share (backups, backupplaces, backupfolders, timemachine and restore): asking bxos, long work that goes on when the
-- panel closes, files with a secret, and the cards, ticks and fields they are drawn with. It keeps no state but the work it started.

local bxos = require("./bxos.luau")
local kit = require("./kit.luau")

local M = {}

local str = kit.str
local secrets = 0 -- how many files with a secret were written, so that two in one moment have their own name
local running = {} -- the long work this panel waits for: name -> function(answer, why)

function M.list(v)
	return type(v) == "table" and v or {}
end

function M.number(v)
	return tonumber(v) or 0
end

-- A text that starts with a capital letter.
function M.sentence(text)
	local s = str(text)
	return string.upper(string.sub(s, 1, 1)) .. string.sub(s, 2)
end

-- One word of a shell command line, single quoted.
function M.quoted(s)
	return "'" .. (string.gsub(str(s), "'", "'\\''")) .. "'"
end

-- The shell text that runs `bxos <args>`.
function M.commandLine(args)
	local words = { M.quoted(bxos.command()) }
	for _, a in ipairs(args) do
		table.insert(words, M.quoted(a))
	end
	return table.concat(words, " ")
end

-- ---- asking bxos ----

local function decode(text)
	local answer = noctalia.json.decode(text or "")
	if type(answer) ~= "table" or type(answer.data) ~= "table" then
		return nil
	end
	return answer
end

-- callback(answer, why): answer is { ok, exit, data }, also when it is not ok, because a plan and a failure carry data. Noctalia waits a minute at
-- most, so what can take longer goes through M.work.
function M.ask(args, callback, timeoutMs)
	local argv = { bxos.command() }
	for _, a in ipairs(args) do
		table.insert(argv, a)
	end
	table.insert(argv, "--json")
	local started = noctalia.runAsync(argv, function(res)
		local answer = decode(res.stdout)
		if answer == nil then
			callback(nil, res.timedOut and "bxos did not answer in time" or "bxos gave no answer")
			return
		end
		callback(answer, answer.data.error)
	end, timeoutMs or 60000)
	if not started then
		callback(nil, "could not start " .. bxos.command())
	end
end

-- ---- long work ----

local function answerFile(name)
	local folder = noctalia.pluginDataDir()
	noctalia.mkdirAll(folder)
	return folder .. "/work-" .. name .. ".json"
end

-- Runs a command that can take long. It does not end with the panel: its answer waits in a file. after: shell text that runs when it is done.
function M.work(name, args, callback, after)
	local file = answerFile(name)
	noctalia.removeFile(file)
	running[name] = callback
	local words = table.clone(args)
	table.insert(words, "--json")
	local part = M.quoted(file .. ".part")
	local script = "(" .. M.commandLine(words) .. " > " .. part .. " 2>/dev/null; code=$?; mv " .. part .. " " .. M.quoted(file) .. "; " .. (after or ":") .. ") < /dev/null &"
	if not noctalia.runAsync({ "setsid", "sh", "-c", script }) then
		running[name] = nil
		callback(nil, "could not start " .. bxos.command())
	end
end

function M.isWorking(name)
	return running[name] ~= nil
end

-- Waits for work that an earlier panel started.
function M.expect(name, callback)
	running[name] = callback
end

-- Stops waiting for a piece of work; what it says later is not read.
function M.forget(name)
	running[name] = nil
end

-- Takes an answer that is ready. callback is for work that an earlier panel started.
function M.collect(name, callback)
	local file = answerFile(name)
	local take = running[name] or callback
	if take == nil or not noctalia.fileExists(file) then
		return false
	end
	local answer = decode(noctalia.readFile(file))
	noctalia.removeFile(file)
	running[name] = nil
	take(answer, answer == nil and "bxos gave no answer" or answer.data.error)
	return true
end

-- Call it every second while the panel is open.
function M.tick()
	local names = {}
	for name in pairs(running) do
		table.insert(names, name)
	end
	for _, name in ipairs(names) do
		M.collect(name)
	end
end

-- ---- secrets ----

-- Writes a secret into the private folder in memory, for the one command that reads and deletes it. nil when that is not possible.
function M.secretFile(folder, text)
	if str(folder) == "" then
		return nil
	end
	secrets += 1
	local file = folder .. "/screen-" .. tostring(noctalia.nowMs()) .. "-" .. secrets
	if not noctalia.writeFile(file, text .. "\n") then
		return nil
	end
	return file
end

-- ---- words ----

-- 1536 -> "1.5 KB"; an empty text for a size that is not known.
function M.size(bytes)
	local n = tonumber(bytes) or -1
	if n < 0 then
		return ""
	end
	local units = { "B", "KB", "MB", "GB", "TB" }
	local i = 1
	while n >= 1024 and i < #units do
		n /= 1024
		i += 1
	end
	if i == 1 or n >= 100 then
		return string.format("%d %s", math.floor(n + 0.5), units[i])
	end
	return (string.gsub(string.format("%.1f", n), "%.0$", "")) .. " " .. units[i]
end

-- "1 file", "3 files"
function M.count(n, word)
	return M.number(n) .. " " .. word .. (M.number(n) == 1 and "" or "s")
end

-- ---- drawing ----

function M.button(key, text, onClick, variant, glyph, enabled)
	-- Noctalia hands a click over with values of its own, which are not for onClick
	return ui.button({ key = key, text = text, glyph = glyph, variant = variant or "outline", controlSize = "sm", enabled = enabled ~= false, onClick = function()
		onClick()
	end })
end

-- The row of buttons that ends a page; the last one is the main one. A "" leaves a gap.
function M.buttons(key, kids)
	local out = {}
	for _, one in ipairs(kids) do
		table.insert(out, one == "" and ui.spacer({ flexGrow = 1 }) or one)
	end
	return ui.row({ key = key, align = "center", gap = 8 }, out)
end

function M.heading(text, right)
	local label = ui.label({ text = string.upper(text), fontSize = 11, fontWeight = "bold", color = "on_surface_variant", flexGrow = 1 })
	return ui.row({ key = "heading-" .. text, align = "center", paddingV = 3 }, right ~= nil and { label, right } or { label })
end

function M.small(text, key, color)
	return ui.label({ key = key, text = text, fontSize = 12, color = color or "on_surface_variant", maxLines = 6 })
end

-- The title of a page with a way back.
function M.back(title, sub, onBack, right)
	local texts = { ui.label({ text = title, fontSize = 16, fontWeight = "bold", maxLines = 1 }) }
	if str(sub) ~= "" then
		table.insert(texts, ui.label({ text = sub, fontSize = 12, color = "on_surface_variant", maxLines = 3 }))
	end
	local kids = {
		ui.button({ key = "back-button", glyph = "arrow-left", variant = "ghost", controlSize = "sm", tooltip = "Back", onClick = function()
			onBack()
		end }),
		ui.column({ flexGrow = 1, gap = 1 }, texts),
	}
	if right ~= nil then
		table.insert(kids, right)
	end
	return ui.row({ key = "back-row", align = "center", gap = 8 }, kids)
end

-- A card: { key, glyph, tone, title, sub, subColor, isOn (tinted), isPicked (outlined), right = { nodes }, below = { nodes }, onClick }
function M.card(opts)
	local texts = { ui.label({ text = str(opts.title), fontSize = 13, fontWeight = "semibold", maxLines = 2 }) }
	if str(opts.sub) ~= "" then
		table.insert(texts, ui.label({ text = opts.sub, fontSize = 11, color = opts.subColor or "on_surface_variant", maxLines = 4 }))
	end
	local head = { ui.glyph({ name = opts.glyph, size = 20, color = opts.tone or "secondary" }), ui.column({ flexGrow = 1, gap = 2 }, texts) }
	for _, node in ipairs(opts.right or {}) do
		table.insert(head, node)
	end
	local rows = { ui.row({ align = "center", gap = 12 }, head) }
	for _, node in ipairs(opts.below or {}) do
		table.insert(rows, node)
	end
	return ui.column({
		key = opts.key,
		gap = 9,
		paddingH = 14,
		paddingV = 11,
		radius = 12,
		flexGrow = opts.flexGrow,
		fill = opts.fill or (opts.isOn and "primary/0.12" or "on_surface/0.05"),
		border = opts.isPicked and "primary" or nil,
		borderWidth = opts.isPicked and 2 or nil,
		onClick = opts.onClick,
	}, rows)
end

-- One of several choices, with a round mark.
function M.choice(key, title, sub, isOn, onClick)
	return ui.row({ key = key, align = "center", gap = 12, paddingH = 14, paddingV = 9, radius = 10, fill = isOn and "primary/0.12" or "on_surface/0.04", onClick = onClick }, {
		ui.glyph({ name = isOn and "circle-dot" or "circle", size = 18, color = isOn and "primary" or "on_surface_variant" }),
		ui.label({ text = title, fontSize = 13, flexGrow = 1, maxLines = 1 }),
		ui.label({ text = str(sub), fontSize = 11, color = "on_surface_variant", maxLines = 1 }),
	})
end

-- The mark of a tick box: all, some or none.
function M.tickBox(state)
	local glyph = state == "all" and "square-check" or state == "some" and "square-minus" or "square"
	return ui.glyph({ name = glyph, size = 20, color = state == "none" and "on_surface_variant" or "primary" })
end

-- A line with a glyph, such as a step or a reason.
function M.line(glyph, text, tone, key)
	return ui.row({ key = key, align = "center", gap = 10 }, {
		ui.glyph({ name = glyph, size = 17, color = tone or "secondary" }),
		ui.label({ text = text, fontSize = 12, color = tone == "error" and "error" or "on_surface", flexGrow = 1, maxLines = 5 }),
	})
end

-- A labelled text field: { key, label, value, hint, isSecret, focus, onChange, onSubmit, mark = node }
function M.field(opts)
	local row = {
		ui.input({ key = opts.key, value = opts.value, placeholder = str(opts.hint), password = opts.isSecret == true, fontSize = 13, flexGrow = 1, focus = opts.focus, onChange = opts.onChange, onSubmit = opts.onSubmit }),
	}
	if opts.mark ~= nil then
		table.insert(row, opts.mark)
	end
	local kids = {}
	if str(opts.label) ~= "" then
		table.insert(kids, ui.label({ text = opts.label, fontSize = 12, color = "on_surface_variant" }))
	end
	table.insert(kids, ui.row({ align = "center", gap = 8 }, row))
	return ui.column({ key = opts.key .. "-field", gap = 4 }, kids)
end

-- What just happened, or why not: note is { text, tone }.
function M.note(note, onClose)
	local glyph = note.tone == "error" and "alert-circle" or note.tone == "primary" and "circle-check" or "info-circle"
	return ui.row({ key = "backup-note", align = "center", gap = 8, paddingH = 12, paddingV = 8, radius = 12, fill = note.tone .. "/0.14" }, {
		ui.glyph({ name = glyph, size = 16, color = note.tone }),
		ui.label({ text = note.text, fontSize = 12, flexGrow = 1, maxLines = 6 }),
		ui.button({ key = "backup-note-close", glyph = "close", variant = "ghost", controlSize = "sm", onClick = onClose }),
	})
end

-- The round picture, title and text in the middle of an empty page.
function M.hero(key, glyph, title, text, below)
	local kids = {
		ui.column({ width = 64, height = 64, radius = 32, align = "center", justify = "center", fill = "primary/0.16" }, { ui.glyph({ name = glyph, size = 32, color = "primary" }) }),
		ui.label({ text = title, fontSize = 17, fontWeight = "bold", maxLines = 2 }),
	}
	for _, line in ipairs(type(text) == "table" and text or { text }) do
		table.insert(kids, ui.label({ text = line, fontSize = 12, color = "on_surface_variant", maxLines = 2 }))
	end
	for _, node in ipairs(below or {}) do
		table.insert(kids, node)
	end
	return ui.column({ key = key, align = "center", gap = 7, paddingV = 12 }, kids)
end

function M.badge(text, tone, glyph)
	return kit.badge(text, tone, glyph)
end

return M
