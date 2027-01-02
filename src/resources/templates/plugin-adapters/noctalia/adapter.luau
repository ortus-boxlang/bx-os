--!nonstrict
-- The Noctalia side of the BxOS plugin interface. It draws what a plugin's view() returned and sends clicks and typing back over the event bus.
-- It is the only drawing code that knows Noctalia: plugins never see it. `bxos plugins` writes it beside a plugin.toml and one small file per view.
--
--   adapter.widget({ plugin, view, title })   a widget on the bar
--   adapter.panel({ plugin, view, title })    a panel; returns open() and close() for onOpen and onClose
--
-- Each view has one connection to $XDG_RUNTIME_DIR/bxos/events.sock (/tmp/bxos-USER without that folder), kept by a small shell loop. What the plugin says arrives as the lines of that
-- loop; what the user does is written to a named pipe the loop reads, so everything stays in order.

local kit = require("./kit.luau")

local M = {}

-- Words of the BxOS interface to colors of the theme. The theme has no color for a warning, so it is a fixed one.
local TONE = { normal = "on_surface", muted = "on_surface_variant", accent = "primary", primary = "primary", success = "tertiary", warning = "#e0a030", danger = "error" }
local TEXT_SIZE = { small = 11, medium = 13, large = 20 }
local ICON_SIZE = { small = 14, medium = 18, large = 28 }
local IMAGE_SIZE = { small = 48, medium = 120, large = 240 }
-- Noctalia drops a line of more than 64 KB, so the bus cuts long ones to this many characters.
local PART_SIZE = 16000
-- How long a picture that nobody asked for waits for the answer to a click that is on its way.
local HOLD_MS = 1000

-- The loop that keeps the connection. It prints {"adapter":"up","file":F} when a connection starts and {"adapter":"down"} when it ends.
local LOOP = [[
D="${XDG_RUNTIME_DIR:+$XDG_RUNTIME_DIR/bxos}"; D="${D:-/tmp/bxos-${USER:-${LOGNAME:-$(id -un)}}}"; S="$D/events.sock"; P=$PPID; N=
mkdir -p -m 700 "$D"
for old in "$D"/shell-*.pipe; do id="${old##*/shell-}"; [ ! -p "$old" ] || kill -0 "${id%.pipe}" 2>/dev/null || rm -f "$old"; done
F="$D/shell-$$.pipe"; rm -f "$F"; mkfifo -m 600 "$F" || exit 1
trap 'rm -f "$F"; [ -z "$N" ] || kill "$N" 2>/dev/null' EXIT; trap 'exit 0' TERM INT HUP
exec 3<>"$F"; told=
while kill -0 "$P" 2>/dev/null; do
	if [ -S "$S" ]; then
		nc -U "$S" <&3 & N=$!
		sleep 0.05
		if kill -0 "$N" 2>/dev/null; then
			told=; printf '{"adapter":"up","file":"%s"}\n' "$F"
			while kill -0 "$N" 2>/dev/null && kill -0 "$P" 2>/dev/null; do sleep 1; done
			kill "$N" 2>/dev/null
		fi
		N=
	fi
	[ -n "$told" ] || { told=1; printf '{"adapter":"down"}\n'; }
	sleep 1
done
]]

local function quote(text)
	return "'" .. string.gsub(text, "'", "'\\''") .. "'"
end

local function truthy(value)
	return value == true or value == "true"
end

-- ---- drawing ----

-- Draws one element. context holds send(type, data), openPanel(view), open (which dropdowns are open), redraw() and vertical (a bar on the side).
local draw

local function drawAll(nodes, context, path)
	local out = {}
	for index, node in ipairs(nodes or {}) do
		table.insert(out, draw(node, context, path .. "." .. index))
	end
	return out
end

local function clickOf(properties, context)
	if properties.disabled then
		return nil
	end
	if properties.panel then
		return function()
			context.openPanel(properties.panel)
		end
	end
	if properties.action then
		return function()
			context.send("action", { name = properties.action, arguments = properties.arguments })
		end
	end
	return nil
end

local function changeOf(properties, context, convert)
	return function(value)
		if properties.bind and not properties.disabled then
			if convert then
				value = convert(value)
			end
			context.send("change", { name = properties.bind, value = value })
		end
	end
end

local function labelled(label, node)
	if label == nil or label == "" then
		return node
	end
	return ui.column({ gap = 4 }, { ui.label({ text = label, fontSize = 12, color = "on_surface_variant" }), node })
end

local ELEMENTS = {}

function ELEMENTS.column(p, kids, click, key)
	return ui.column({ key = key, gap = 10, onClick = click, tooltip = p.tooltip }, kids)
end

function ELEMENTS.row(p, kids, click, key, context)
	local container = context.vertical and ui.column or ui.row
	return container({ key = key, gap = context.bar and 4 or 8, align = "center", onClick = click, tooltip = p.tooltip }, kids)
end

function ELEMENTS.grid(p, kids)
	local columns = math.max(1, tonumber(p.columns) or 2)
	local rows = {}
	for first = 1, #kids, columns do
		local cells = {}
		for index = first, first + columns - 1 do
			table.insert(cells, ui.column({ flexGrow = 1 }, { kids[index] or ui.spacer({}) }))
		end
		table.insert(rows, ui.row({ gap = 8 }, cells))
	end
	return ui.column({ gap = 8 }, rows)
end

function ELEMENTS.card(p, kids, click, key)
	return ui.column({ key = key, gap = 8, paddingH = 14, paddingV = 12, radius = 16, flexGrow = p.cell and 1 or nil, fill = "on_surface/0.06", onClick = click, tooltip = p.tooltip }, kids)
end

function ELEMENTS.section(p, kids)
	table.insert(kids, 1, kit.section(kit.str(p.title)))
	return ui.column({ gap = 8 }, kids)
end

function ELEMENTS.scroll(p, kids, click, key)
	return ui.scroll({ key = key, flexGrow = 1, gap = 8 }, kids)
end

function ELEMENTS.separator()
	return ui.separator({})
end

function ELEMENTS.spacer()
	return ui.spacer({ flexGrow = 1 })
end

function ELEMENTS.text(p, kids, click, key)
	return ui.label({ key = key, text = kit.str(p.text), color = TONE[p.tone], fontSize = TEXT_SIZE[p.size], fontWeight = p.size == "large" and "bold" or "normal", onClick = click })
end

function ELEMENTS.icon(p, kids, click, key, context)
	return ui.glyph({ key = key, name = p.name, color = TONE[p.tone], size = context.bar and 16 or ICON_SIZE[p.size], onClick = click })
end

function ELEMENTS.image(p, kids, click, key)
	return ui.image({ key = key, path = p.path, fit = "contain", height = IMAGE_SIZE[p.size], radius = 10 })
end

function ELEMENTS.badge(p)
	if p.tone == "warning" then
		return ui.row({ align = "center", paddingH = 8, paddingV = 3, radius = 10, fill = "on_surface/0.10" }, { ui.label({ text = kit.str(p.text), fontSize = 10, fontWeight = "bold", color = TONE.warning }) })
	end
	return kit.badge(kit.str(p.text), p.tone ~= "normal" and TONE[p.tone] or nil)
end

function ELEMENTS.keyValue(p)
	return kit.kv(kit.str(p.label), p.text, TONE[p.tone])
end

function ELEMENTS.statistic(p, kids, click, key)
	local lines = {
		ui.label({ text = string.upper(kit.str(p.label)), fontSize = 10, fontWeight = "bold", color = "on_surface_variant", maxLines = 1 }),
		ui.label({ text = kit.str(p.text), fontSize = 28, fontWeight = "bold", color = TONE[p.tone] }),
	}
	if kit.str(p.note) ~= "" then
		table.insert(lines, ui.label({ text = p.note, fontSize = 11, color = "on_surface_variant" }))
	end
	return ui.column({ key = key, gap = 1, onClick = click }, lines)
end

function ELEMENTS.button(p, kids, click, key)
	local style = p.tone == "primary" and "primary" or (p.tone == "danger" and "danger" or nil)
	if p.disabled then
		return ui.row({ key = key, gap = 6, align = "center", justify = "center", paddingH = 14, paddingV = 8, radius = 18, fill = "on_surface/0.05" }, {
			ui.label({ text = kit.str(p.text), fontSize = 12, color = "on_surface/0.4" }),
		})
	end
	return kit.pill(key, kit.str(p.icon) ~= "" and p.icon or nil, kit.str(p.text), click, style)
end

-- Noctalia keeps the text of a field that has the focus, whatever we draw. When the plugin changed the text itself (a form that is emptied after
-- Enter), the field gets a new key: Noctalia then makes a new field, with the plugin's text and the focus.
local function fieldKey(properties, key, context)
	local changes = context.fields and context.fields[properties.bind or ""] or 0
	return (properties.bind or key) .. (changes > 0 and "-" .. changes or ""), changes > 0
end

function ELEMENTS.input(p, kids, click, key, context)
	local name, focus = fieldKey(p, key, context)
	return ui.input({ key = name, focus = focus, value = kit.str(p.value), placeholder = kit.str(p.hint), fontSize = 13, enabled = not p.disabled, onChange = changeOf(p, context), onSubmit = click })
end

function ELEMENTS.search(p, kids, click, key, context)
	local name = fieldKey(p, key, context)
	return kit.searchRow({ key = name, value = p.value, placeholder = p.hint, fontSize = 14, radius = 14, fill = "on_surface/0.06", onChange = changeOf(p, context), onSubmit = click or function() end })
end

function ELEMENTS.toggle(p, kids, click, key, context)
	return ui.row({ gap = 8, align = "center" }, {
		ui.label({ text = kit.str(p.label), fontSize = 13, flexGrow = 1, color = p.disabled and "on_surface/0.4" or nil }),
		ui.toggle({ key = p.bind or key, checked = truthy(p.value), enabled = not p.disabled, onChange = changeOf(p, context, truthy) }),
	})
end

function ELEMENTS.slider(p, kids, click, key, context)
	local slider = ui.slider({ key = p.bind or key, min = p.minimum, max = p.maximum, step = p.step, value = tonumber(p.value) or p.minimum, enabled = not p.disabled, onChange = changeOf(p, context, tonumber) })
	if kit.str(p.label) == "" then
		return slider
	end
	return ui.column({ gap = 4 }, {
		ui.row({ align = "center", gap = 8 }, { ui.label({ text = p.label, fontSize = 12, flexGrow = 1 }), ui.label({ text = kit.str(p.value), fontSize = 12, fontWeight = "bold" }) }),
		slider,
	})
end

function ELEMENTS.dropdown(p, kids, click, key, context)
	local name = p.bind or key
	local options = {}
	for _, choice in ipairs(p.choices or {}) do
		table.insert(options, { choice.id, choice.label })
	end
	return kit.dropdown({ key = name, label = p.label, value = p.value, options = options, open = context.open[name] == true, onSelect = changeOf(p, context), onToggle = function(open)
		if not p.disabled then
			context.open[name] = open
			context.redraw()
		end
	end })
end

function ELEMENTS.tabs(p, kids, click, key, context)
	local tabs = {}
	for _, choice in ipairs(p.choices or {}) do
		table.insert(tabs, { choice.id, choice.label })
	end
	return kit.tabRow({ tabs = tabs, current = p.value, keyPrefix = (p.bind or key) .. "-", onSelect = changeOf(p, context) })
end

function ELEMENTS.list(p, kids, click, key, context)
	local more = (tonumber(p.total) or 0) - #kids
	if more > 0 then
		table.insert(kids, ui.row({ justify = "center" }, { kit.pill(key .. "-more", "chevron-down", more .. " more", function()
			context.send("action", { name = "$more", arguments = { list = p.name } })
		end) }))
	end
	return ui.scroll({ key = key, flexGrow = 1, gap = 6 }, kids)
end

function ELEMENTS.listRow(p, kids, click, key)
	local middle = { ui.label({ text = kit.str(p.title), fontSize = 13, maxLines = 1 }) }
	if kit.str(p.note) ~= "" then
		table.insert(middle, ui.label({ text = p.note, fontSize = 10, color = "on_surface_variant", maxLines = 1 }))
	end
	local parts = { ui.column({ gap = 1, flexGrow = 1 }, middle) }
	if kit.str(p.icon) ~= "" then
		table.insert(parts, 1, ui.glyph({ name = p.icon, size = 18 }))
	end
	if kit.str(p.text) ~= "" then
		table.insert(parts, ui.label({ text = p.text, fontSize = 12, fontWeight = "bold", color = "on_surface_variant" }))
	end
	for _, child in ipairs(kids) do
		table.insert(parts, child)
	end
	return ui.row({ key = key, gap = 10, align = "center", paddingH = 12, paddingV = 9, radius = 14, fill = "on_surface/0.05", onClick = click }, parts)
end

function ELEMENTS.progress(p)
	return labelled(p.label, ui.progress({ progress = tonumber(p.part) or 0, fill = TONE[p.tone], track = "on_surface/0.12", height = 6, radius = 3 }))
end

function ELEMENTS.chart(p)
	local numbers = {}
	for _, value in ipairs(p.values or {}) do
		table.insert(numbers, tonumber(value) or 0)
	end
	return labelled(p.label, kit.chart(numbers, { tone = TONE[p.tone] }))
end

function ELEMENTS.footer(p, kids)
	table.insert(kids, 1, ui.spacer({ flexGrow = 1 }))
	return ui.row({ gap = 8, align = "center" }, kids)
end

function ELEMENTS.emptyState(p, kids)
	local parts = {
		ui.glyph({ name = p.icon, size = 36, color = "on_surface_variant" }),
		ui.label({ text = kit.str(p.title), fontSize = 14, fontWeight = "bold" }),
	}
	if kit.str(p.text) ~= "" then
		table.insert(parts, ui.label({ text = p.text, fontSize = 12, color = "on_surface_variant" }))
	end
	for _, child in ipairs(kids) do
		table.insert(parts, child)
	end
	return ui.column({ gap = 8, align = "center", justify = "center", paddingV = 24 }, parts)
end

function ELEMENTS.loading(p)
	return ui.row({ gap = 8, align = "center", justify = "center", paddingV = 16 }, {
		ui.glyph({ name = "loader-2", size = 16, color = "on_surface_variant" }),
		ui.label({ text = kit.str(p.text), fontSize = 12, color = "on_surface_variant" }),
	})
end

function ELEMENTS.confirm(p, kids, click, key, context)
	return ui.column({ gap = 8, paddingH = 14, paddingV = 12, radius = 16, fill = "error/0.12" }, {
		ui.label({ text = kit.str(p.title), fontSize = 13, fontWeight = "bold" }),
		ui.label({ text = kit.str(p.text), fontSize = 12, color = "on_surface_variant" }),
		ui.row({ gap = 8, justify = "end" }, {
			kit.pill(key .. "-no", nil, "Cancel", clickOf({ action = p.cancel }, context)),
			kit.pill(key .. "-yes", nil, kit.str(p.label), click, "danger"),
		}),
	})
end

-- The panel element: its header, the tabs right under it, the rest, and its footer. The middle scrolls when it is too long, unless a list in it already does.
-- The caption names the plugin, so people see whose panel it is.
function ELEMENTS.panel(p, kids, click, key, context, node)
	local caption = kit.str(p.title) ~= context.title and context.title or "Plugin"
	local top, middle, bottom, scrolls = {}, {}, {}, false
	for index, child in ipairs(node.children or {}) do
		local place = child.element == "footer" and bottom or (child.element == "tabs" and #middle == 0 and top or middle)
		table.insert(place, kids[index])
		scrolls = scrolls or child.element == "list" or child.element == "scroll"
	end
	local out = { kit.header({ glyph = kit.str(p.icon) ~= "" and p.icon or "puzzle", title = kit.str(p.title), caption = caption }) }
	for _, drawn in ipairs(top) do
		table.insert(out, drawn)
	end
	if scrolls then
		for _, drawn in ipairs(middle) do
			table.insert(out, drawn)
		end
	else
		table.insert(out, ui.scroll({ key = key .. "-middle", flexGrow = 1, gap = 12 }, middle))
	end
	for _, drawn in ipairs(bottom) do
		table.insert(out, drawn)
	end
	return ui.column({ gap = 12, flexGrow = 1 }, out)
end

draw = function(node, context, path)
	local make = ELEMENTS[node.element]
	local properties = node.properties or {}
	if make == nil then
		return ui.label({ text = "This shell cannot draw " .. kit.str(node.element), color = "error", fontSize = 12 })
	end
	if node.element == "grid" then
		-- cards in one row of a grid are equally high
		for _, child in ipairs(node.children or {}) do
			child.properties = child.properties or {}
			child.properties.cell = true
		end
	end
	return make(properties, drawAll(node.children, context, path), clickOf(properties, context), path, context, node)
end

-- ---- the connection ----

-- Connects one view. options: plugin, view; show(tree, problem) draws; isOpen() says whether somebody looks at it.
local function connect(options)
	local channel = "interface:" .. options.plugin .. ":" .. options.view
	local pipe = nil
	local outbox = {}
	local writing = false
	local count = 0
	-- the beginning of this view's identifiers: another screen that shows the same view has another one
	local own = options.view .. "-"
	local waiting = nil
	local sentAt = 0
	local typed = {}
	local parts = {}
	local tree = nil
	-- the last text sent for each field, and how often the plugin put another text in its place
	local sent = {}
	local self = { fields = {} }

	local function noteFields(node)
		local bind = node.properties and node.properties.bind
		if bind ~= nil and (node.element == "input" or node.element == "search") then
			local isTyping = false
			for _, change in ipairs(typed) do
				isTyping = isTyping or change.name == bind
			end
			if sent[bind] ~= nil and not isTyping and kit.str(node.properties.value) ~= sent[bind] then
				self.fields[bind] = (self.fields[bind] or 0) + 1
				sent[bind] = nil
			end
		end
		for _, child in ipairs(node.children or {}) do
			noteFields(child)
		end
	end

	local function flush()
		if writing or pipe == nil or #outbox == 0 then
			return
		end
		local lines = table.concat(outbox, "\n")
		outbox = {}
		writing = true
		noctalia.runAsync("printf '%s\\n' " .. quote(lines) .. " 1<>" .. quote(pipe), function()
			writing = false
			flush()
		end)
	end

	local function say(where, type, data)
		count += 1
		local identifier = own .. count
		table.insert(outbox, noctalia.json.encode({ identifier = identifier, channel = where, type = type, data = data }))
		return identifier
	end

	-- What was typed or dragged while an answer was on its way: only the newest value of each control counts.
	local function sayTyped()
		for _, change in ipairs(typed) do
			waiting = say(channel, "change", change)
			sentAt = noctalia.nowMs()
		end
		typed = {}
	end

	local function isWaiting()
		return waiting ~= nil and noctalia.nowMs() - sentAt < 6000
	end

	function self.send(type, data)
		if type == "change" then
			sent[data.name] = kit.str(data.value)
		end
		if type == "change" and isWaiting() then
			for index, change in ipairs(typed) do
				if change.name == data.name then
					table.remove(typed, index)
					break
				end
			end
			table.insert(typed, data)
			return
		end
		sayTyped()
		waiting = say(channel, type, data)
		sentAt = noctalia.nowMs()
		flush()
	end

	function self.subscribe()
		say("control", "subscribe", { channels = { channel }, partSize = PART_SIZE })
	end

	function self.leave()
		say(channel, "close", nil)
		say("control", "unsubscribe", { channels = { channel } })
		waiting = nil
		typed = {}
		flush()
	end

	function self.tree()
		return tree
	end

	local function receive(line)
		local message = noctalia.json.decode(line)
		if type(message) ~= "table" then
			return
		end
		if message.adapter == "up" then
			pipe = message.file
			own = options.view .. "-" .. (string.match(pipe, "shell%-(%d+)%.pipe$") or "0") .. "-"
			outbox = {}
			writing = false
			waiting = nil
			parts = {}
			if options.isOpen() then
				self.subscribe()
				self.send(tree == nil and "open" or "read", nil)
			end
			return
		end
		if message.adapter == "down" then
			pipe = nil
			waiting = nil
			options.show(tree, "The BxOS service is not running. Start it with: bxos scheduler install --yes")
			return
		end
		if message.type == "part" then
			local part = message.data
			local whole = parts[part.of] or {}
			whole[part.index] = part.text
			parts[part.of] = whole
			if #whole == part.count then
				parts[part.of] = nil
				receive(table.concat(whole))
			end
			return
		end
		if message.channel ~= channel or (message.type ~= "render" and message.type ~= "error") then
			return
		end
		local replyTo = kit.str(message.replyTo)
		local isOwn = string.sub(replyTo, 1, #own) == own
		if replyTo ~= "" and not isOwn and message.type == "error" then
			return -- the problem of a click on another screen
		end
		if isOwn then
			if replyTo ~= waiting then
				return -- an answer to something older: a newer one is coming
			end
			waiting = nil
		elseif waiting ~= nil and noctalia.nowMs() - sentAt < HOLD_MS then
			return -- the answer to the user's own click is on its way and is newer than this one
		end
		if message.type == "error" then
			options.show(tree, kit.str(message.data.message), message.data.code == "stopped")
		else
			tree = message.data.content
			noteFields(tree)
			options.show(tree, nil)
		end
		if #typed > 0 and waiting == nil then
			sayTyped()
			flush()
		end
	end

	noctalia.runStream(LOOP, receive)
	return self
end

-- ---- what the generated files call ----

function M.widget(options)
	local client = nil
	local context = { bar = true, title = options.title, open = {} }
	context.vertical = barWidget.isVertical()
	context.openPanel = function(view)
		noctalia.togglePanel("bxos-plugin/" .. options.plugin .. ":" .. view)
	end
	context.send = function(type, data)
		client.send(type, data)
	end
	context.redraw = function() end

	client = connect({
		plugin = options.plugin,
		view = options.view,
		isOpen = function()
			return true
		end,
		show = function(tree, problem, isStopped)
			if isStopped then
				-- the user stopped it: it keeps its place on the bar, without colour
				local last = tree ~= nil and draw(tree, context, "0") or ui.glyph({ name = "puzzle", size = 16, color = "on_surface_variant" })
				barWidget.render(ui.row({ align = "center", opacity = 0.4 }, { last }))
				barWidget.setTooltip(options.title .. ": " .. problem)
				return
			end
			if problem ~= nil then
				barWidget.render(ui.glyph({ name = "alert-triangle", size = 16, color = "error" }))
				barWidget.setTooltip(options.title .. ": " .. problem)
				return
			end
			barWidget.render(draw(tree, context, "0"))
			barWidget.setTooltip(kit.str(tree.properties.tooltip or options.title))
		end,
	})
end

function M.panel(options)
	local client = nil
	local opened = false
	local lastProblem = nil
	local context = { title = options.title, open = {} }

	local function show(tree, problem)
		lastProblem = problem
		if not opened then
			return
		end
		local kids = {}
		if tree ~= nil then
			local content = tree
			if tree.element ~= "panel" then
				content = { element = "panel", properties = { title = options.title }, children = { tree } }
			end
			table.insert(kids, draw(content, context, "0"))
		else
			table.insert(kids, kit.header({ glyph = "puzzle", title = options.title, caption = "Plugin" }))
			if problem == nil then
				table.insert(kids, ELEMENTS.loading({ text = "Loading" }))
			end
		end
		if problem ~= nil then
			table.insert(kids, ui.row({ key = "problem", gap = 10, align = "center", paddingH = 14, paddingV = 10, radius = 14, fill = "error/0.14" }, {
				ui.glyph({ name = "alert-triangle", size = 18, color = "error" }),
				ui.label({ text = problem, fontSize = 12, flexGrow = 1, maxLines = 6 }),
				kit.pill("problem-again", "refresh", "Try again", function()
					client.send("read", nil)
				end),
			}))
		end
		panel.render(ui.column({ gap = 12, paddingH = 20, paddingV = 16, flexGrow = 1, fill = "surface", radius = 20 }, kids))
	end

	context.openPanel = function(view)
		noctalia.togglePanel("bxos-plugin/" .. options.plugin .. ":" .. view)
	end
	context.send = function(type, data)
		client.send(type, data)
	end
	context.redraw = function()
		show(client.tree(), lastProblem)
	end

	client = connect({
		plugin = options.plugin,
		view = options.view,
		isOpen = function()
			return opened
		end,
		show = show,
	})
	context.fields = client.fields

	return {
		open = function()
			noctalia.runAsync({ "bxos", "appearance", "bar", "frost", "on", "plugin-" .. options.plugin })
			opened = true
			context.open = {}
			show(client.tree(), nil)
			client.subscribe()
			client.send("open", nil)
		end,
		close = function()
			noctalia.runAsync({ "bxos", "appearance", "bar", "frost", "off", "plugin-" .. options.plugin })
			opened = false
			client.leave()
		end,
	}
end

return M
