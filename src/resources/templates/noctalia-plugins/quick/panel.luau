--!nonstrict
-- BxOS Quick settings: a grid of round tiles, the two pickers (top bar layout, app grid) and Themes, Wallpaper and Control Center at the bottom.
-- A popover from the bar widget, with a window twin (Detach).
--
-- The tiles come from `bxos quick list --json` (catalog/quick-tiles.json plus your own, ~/.config/bxos/quick.json): { tiles = { { id, label,
-- glyph, kind (toggle | action), on, line, available, error, open, custom } }, available = { the tiles you could still add } }. A click flips a tile
-- with `bxos quick toggle ID --json` (the answer is the tile's new state); Share Wi-Fi shows the QR code here.
-- The pencil opens edit mode: a list with settings (opens the page that owns the setting: open.kind panel is a Noctalia panel, tui a Control Center
-- page in a terminal), up, down and hide, what you can still add, and a form for a tile of your own. Every change is saved at
-- once with `bxos quick tiles ID,ID,... --yes` and `bxos quick custom add|rm ... --yes`.
-- The pickers read `appearance bar layout status` and `appearance appgrid status` and write them with --yes.
-- On top, like the Apple control panel, are horizontal sliders: the volume of the default output (`audio status`, set with pactl) and one brightness
-- slider per connected monitor (`display brightness --json` for the built-in panel, `display brightness status --json` for monitors that answer DDC/CI).
-- Colors are palette roles only: a tile is filled (primary) while it is on, so a color always means "on".

local bxos = require("./bxos.luau")
local kit = require("./kit.luau")

local COLS = 4

local GRIDS = {
	{ id = "launchpad", label = "Launchpad" },
	{ id = "terminal", label = "Terminal" },
}

local LAYOUTS = {
	{ id = "minimal", label = "Minimal" },
	{ id = "standard", label = "Standard" },
	{ id = "dense", label = "Dense" },
}

-- The four bar size presets: thickness and icon/text scale move together (bxos appearance bar size).
local SIZES = {
	{ id = "small", label = "Small" },
	{ id = "medium", label = "Medium" },
	{ id = "large", label = "Large" },
	{ id = "xlarge", label = "Extra large" },
}

local str = kit.str

local T = nil -- the answer of `quick list`; nil until it arrives
local S = {} -- picker values (layout, appgrid, size)
local sizeDraft = nil -- the bar size index while the slider is dragged
local loadError = nil
local busyTile = nil -- id of the tile whose command is running
local busyPicker = false
local errorText = nil
local editing = false
local form = nil -- the form for a tile of your own, nil when closed
local formKey = 0
local closeButton = true

local render

local V = { volume = nil, muted = false, monitors = {}, lastSet = 0 } -- the sliders on top

-- ---- reading ----

-- Sliders fire on every pixel of a drag; send a value to the system at most every 120 ms.
local function slow()
	local now = noctalia.nowMs()
	if now - V.lastSet < 120 then
		return false
	end
	V.lastSet = now
	return true
end

local function fetchLevels()
	bxos.json({ "audio", "status", "--json" }, function(d)
		V.volume = nil
		for _, o in ipairs(d ~= nil and d.outputs or {}) do
			if o.default then
				V.volume = math.floor((tonumber(o.volume) or 0) + 0.5)
				V.muted = o.muted == true
			end
		end
		render()
	end)
	local list = {}
	bxos.json({ "display", "brightness", "--json" }, function(d)
		if d ~= nil and d.percent ~= nil then
			table.insert(list, { name = "Built-in display", percent = math.floor(tonumber(d.percent) + 0.5), internal = true })
		end
		bxos.json({ "display", "brightness", "status", "--json" }, function(e)
			for _, m in ipairs(e ~= nil and e.monitors or {}) do
				if m.percent ~= nil then
					table.insert(list, { name = str(m.name), percent = math.floor(tonumber(m.percent) + 0.5), internal = false })
				end
			end
			V.monitors = list
			render()
		end)
	end)
end

local function fetchTiles(force)
	if T ~= nil and force ~= true then
		return
	end
	bxos.json({ "quick", "list", "--json" }, function(data, err)
		if err ~= nil then
			loadError = err
		else
			loadError = nil
			T = data
		end
		render()
	end, 60000)
end

local function fetchPickers(force)
	if force == true then
		sizeDraft = nil
	end
	if S.layout ~= nil and S.appgrid ~= nil and S.size ~= nil and force ~= true then
		return
	end
	bxos.json({ "appearance", "bar", "layout", "status", "--json" }, function(d)
		if d ~= nil then
			S.layout = d.layout
		end
		render()
	end)
	bxos.json({ "appearance", "appgrid", "status", "--json" }, function(d)
		if d ~= nil then
			S.appgrid = d.appgrid
		end
		render()
	end)
	bxos.json({ "appearance", "bar", "size", "status", "--json" }, function(d)
		if d ~= nil then
			S.size = d.resolved or d.size
		end
		render()
	end)
end

-- ---- acting ----

local function openOwner(t)
	local o = t.open
	if type(o) ~= "table" or str(o.kind) == "" then
		return
	end
	local target = str(o.target)
	if str(o.kind) == "panel" then
		local argv = { "noctalia", "msg", "panel-open" }
		for w in target:gmatch("%S+") do
			table.insert(argv, w)
		end
		noctalia.runAsync(argv)
	elseif str(o.kind) == "tui" and target:match("^[%w_-]+$") ~= nil then
		-- the executable may be a path, so it is quoted for the terminal's shell
		noctalia.runInTerminal("'" .. bxos.command():gsub("'", "'\\''") .. "' tui " .. target)
		panel.close()
	end
end

-- Share Wi-Fi: bxos writes the QR code of the network you are on to a file in the cache; the panel shows it. Again hides it.
local wifiQr = nil
local wifiQrStamp = 0
local wifiQrBusy = false
local wifiQrError = nil

local function setWifiTile(on)
	if T == nil then
		return
	end
	for _, t in ipairs(T.tiles) do
		if str(t.id) == "wifi-qr" then
			t.on = on
			break
		end
	end
end

local function shareWifi()
	if wifiQr ~= nil then
		wifiQr = nil
		setWifiTile(false)
		render()
		return
	end
	local path = noctalia.expandPath("~/.cache/bxos/wifi-qr.png")
	wifiQrBusy = true
	wifiQrError = nil
	bxos.run({ "wifi", "qr", "--out=" .. path }, function(ok, msg)
		wifiQrBusy = false
		if ok then
			wifiQr = path
			wifiQrStamp = noctalia.nowMs()
			setWifiTile(true)
		else
			setWifiTile(false)
			wifiQrError = msg ~= "" and msg or "Could not make the code"
		end
		render()
	end, 30000)
	render()
end

local function toggleTile(t)
	if busyTile ~= nil then
		return
	end
	if str(t.id) == "wifi-qr" then
		shareWifi()
		return
	end
	busyTile = str(t.id)
	errorText = nil
	render()
	bxos.json({ "quick", "toggle", str(t.id), "--json" }, function(d, err)
		busyTile = nil
		if err ~= nil then
			errorText = str(t.label) .. ": " .. err
			fetchTiles(true)
		else
			t.on = d.on == true
			t.line = str(d.line)
		end
		render()
	end, 60000)
	render()
end

local function pick(label, args, onOk)
	if busyPicker then
		return
	end
	busyPicker = true
	local argv = {}
	for _, a in ipairs(args) do
		table.insert(argv, a)
	end
	table.insert(argv, "--yes")
	bxos.run(argv, function(ok, msg)
		busyPicker = false
		if ok then
			onOk()
		else
			errorText = label .. ": " .. (msg ~= "" and msg or "failed")
			fetchPickers(true)
		end
		render()
	end, 60000)
	render()
end

-- ---- edit mode ----

local function saveTiles()
	local ids = {}
	for _, t in ipairs(T.tiles) do
		table.insert(ids, str(t.id))
	end
	local argv = { "quick", "tiles" }
	if #ids > 0 then
		table.insert(argv, table.concat(ids, ","))
	end
	table.insert(argv, "--yes")
	bxos.run(argv, function(ok, msg)
		if not ok then
			errorText = msg ~= "" and msg or "Could not save the tiles"
			fetchTiles(true)
		end
		render()
	end, 30000)
end

local function moveTile(i, delta)
	local j = i + delta
	if j < 1 or j > #T.tiles then
		return
	end
	T.tiles[i], T.tiles[j] = T.tiles[j], T.tiles[i]
	saveTiles()
	render()
end

local function hideTile(i)
	local t = table.remove(T.tiles, i)
	t.shown = false
	table.insert(T.available, t)
	saveTiles()
	render()
end

local function showTile(i)
	local t = table.remove(T.available, i)
	t.shown = true
	table.insert(T.tiles, t)
	saveTiles()
	render()
end

local function slug(text)
	local s = string.lower(str(text)):gsub("[^%w]+", "-"):gsub("^%-+", ""):gsub("%-+$", "")
	if s == "" or not s:match("^%a") then
		s = "my-" .. s
	end
	return string.sub(s, 1, 30)
end

local function submitForm()
	if form == nil or str(form.label) == "" or str(form.on) == "" then
		errorText = "A tile needs a name and a command to run"
		render()
		return
	end
	local id = slug(form.label)
	local argv = { "quick", "custom", "add", id, "--label=" .. str(form.label), "--glyph=" .. (str(form.glyph) ~= "" and str(form.glyph) or "star"), "--on=" .. str(form.on) }
	if form.action then
		table.insert(argv, "--action")
	else
		if str(form.off) ~= "" then
			table.insert(argv, "--off=" .. str(form.off))
		end
		if str(form.state) ~= "" then
			table.insert(argv, "--state=" .. str(form.state))
		end
	end
	table.insert(argv, "--yes")
	bxos.run(argv, function(ok, msg)
		if ok then
			form = nil
			errorText = nil
			fetchTiles(true)
		else
			errorText = msg ~= "" and msg or "Could not add the tile"
		end
		render()
	end, 30000)
end

local function removeCustom(t)
	bxos.run({ "quick", "custom", "rm", str(t.id), "--yes" }, function(ok, msg)
		if not ok then
			errorText = msg ~= "" and msg or "Could not remove the tile"
		end
		fetchTiles(true)
	end, 30000)
end

-- ---- drawing ----

local function tileView(t)
	local on = t.on == true
	local usable = t.available ~= false
	local busy = busyTile == str(t.id)
	local line = str(t.line)
	local kids = {
		ui.glyph({ name = str(t.glyph) ~= "" and str(t.glyph) or "star", size = 20, color = on and "on_primary" or "on_surface" }),
		ui.label({ text = str(t.label), fontSize = 10, color = on and "on_primary" or "on_surface_variant", maxLines = 1, textAlign = "center" }),
	}
	-- the text under the label only when it says more than on or off ("Auto", "5 min", "2x")
	if t.kind ~= "action" and line ~= "" and line ~= "On" and line ~= "Off" then
		table.insert(kids, ui.label({ text = line, fontSize = 9, color = on and "on_primary/0.8" or "on_surface_variant/0.8", maxLines = 1, textAlign = "center" }))
	end
	local tip = str(t.label)
	if not usable then
		tip = tip .. ": " .. str(t.error)
	end
	return ui.column({
		key = "tile-" .. str(t.id),
		flexGrow = 1,
		height = 74,
		radius = 16,
		fill = on and "primary" or "on_surface/0.08",
		opacity = (not usable) and 0.45 or (busy and 0.7 or 1),
		align = "center",
		justify = "center",
		gap = 3,
		paddingH = 2,
		tooltip = tip,
		onClick = function()
			toggleTile(t)
		end,
	}, kids)
end

local function grid()
	if T == nil then
		return ui.label({ text = loadError ~= nil and loadError or "Reading the tiles…", fontSize = 12, color = loadError ~= nil and "error" or "on_surface_variant", maxLines = 3 })
	end
	local rows = {}
	local i = 1
	while i <= #T.tiles do
		local cells = {}
		for c = 0, COLS - 1 do
			local t = T.tiles[i + c]
			if t ~= nil then
				table.insert(cells, tileView(t))
			else
				table.insert(cells, ui.column({ flexGrow = 1 }, {}))
			end
		end
		table.insert(rows, ui.row({ gap = 8 }, cells))
		i = i + COLS
	end
	if #T.tiles == 0 then
		table.insert(rows, ui.label({ text = "No tiles. Press the pencil to add some.", fontSize = 12, color = "on_surface_variant" }))
	end
	return ui.column({ gap = 8 }, rows)
end

local function segmented(key, title, options, current, onPick)
	local cells = {}
	for _, o in ipairs(options) do
		local on = current == o.id
		table.insert(cells, ui.column({
			key = key .. "-" .. o.id,
			flexGrow = 1,
			height = 32,
			radius = 10,
			fill = on and "on_surface/0.14" or nil,
			align = "center",
			justify = "center",
			onClick = function()
				if not on then
					onPick(o)
				end
			end,
		}, {
			ui.label({ text = o.label, fontSize = 12, fontWeight = on and "semibold" or "normal", color = on and "on_surface" or "on_surface_variant" }),
		}))
	end
	return ui.column({ gap = 5 }, {
		ui.label({ text = string.upper(title), fontSize = 10, fontWeight = "bold", color = "on_surface_variant" }),
		ui.row({ gap = 2, padding = 3, radius = 13, fill = "on_surface/0.06" }, cells),
	})
end

local function footer()
	local function b(key, glyph, text, onClick)
		return ui.button({ key = key, glyph = glyph, text = text, variant = "ghost", controlSize = "sm", flexGrow = 1, onClick = onClick })
	end
	return ui.row({ gap = 6 }, {
		b("f-themes", "palette", "Themes", function()
			-- opening a panel replaces the open one, so there is no close first
			noctalia.togglePanel("bxos/quick:themes")
		end),
		b("f-icons", "icons", "Icons", function()
			noctalia.togglePanel("bxos/quick:icons")
		end),
		b("f-wall", "photo", "Wallpaper", function()
			noctalia.runAsync({ "noctalia", "msg", "panel-open", "wallpaper" })
		end),
		b("f-cc", "layout-dashboard", "Control", function()
			-- the BxOS Control Center (`bxos tui` in a terminal)
			noctalia.runInTerminal("'" .. bxos.command():gsub("'", "'\\''") .. "' tui")
			panel.close()
		end),
	})
end

local function header(title, glyph)
	local kids = {
		ui.glyph({ name = glyph, size = 18, color = "on_surface_variant" }),
		ui.label({ text = title, fontSize = 16, fontWeight = "bold", flexGrow = 1 }),
	}
	if not editing and form == nil then
		table.insert(kids, ui.button({ key = "edit", glyph = "pencil", variant = "ghost", controlSize = "sm", tooltip = "Edit the tiles", onClick = function()
			editing = true
			render()
		end }))
	end
	if closeButton then
		for _, b in ipairs(bxos.windowButtons({ plugin = "bxos/quick", panel = "panel" })) do
			table.insert(kids, b)
		end
		table.insert(kids, ui.button({ key = "close", glyph = "close", variant = "ghost", controlSize = "sm", onClick = "onCloseClicked" }))
	end
	return ui.row({ align = "center", gap = 8 }, kids)
end

local function errorLine()
	if errorText == nil then
		return nil
	end
	return ui.label({ text = errorText, fontSize = 11, color = "error", maxLines = 3 })
end

-- One horizontal slider row: a glyph, the name, the slider and the value.
local function levelRow(key, glyph, label, value, onChange)
	return ui.row({ key = key, gap = 10, align = "center", paddingH = 12, paddingV = 8, radius = 20, fill = "surface_container" }, {
		ui.glyph({ name = glyph, size = 18 }),
		ui.column({ flexGrow = 1, gap = 2 }, {
			ui.label({ text = label, fontSize = 11, color = "on_surface_variant", maxLines = 1 }),
			ui.slider({ key = key .. "-slider", min = 0, max = 100, step = 1, value = value, onChange = onChange }),
		}),
		ui.label({ text = tostring(value) .. "%", fontSize = 12 }),
	})
end

local function levels()
	local rows = {}
	if V.volume ~= nil then
		table.insert(rows, levelRow("lv-volume", V.muted and "volume-off" or "volume", "Volume", V.volume, function(v)
			V.volume = math.floor(v + 0.5)
			if slow() then
				noctalia.runAsync({ "pactl", "set-sink-volume", "@DEFAULT_SINK@", tostring(V.volume) .. "%" })
			end
			render()
		end))
	end
	for i, m in ipairs(V.monitors) do
		table.insert(rows, levelRow("lv-br-" .. i, m.internal and "device-laptop" or "device-desktop", m.name, m.percent, function(v)
			V.monitors[i].percent = math.floor(v + 0.5)
			if slow() then
				local pct = tostring(V.monitors[i].percent)
				bxos.run(m.internal and { "display", "brightness", "set", tostring(math.max(1, V.monitors[i].percent)) } or { "display", "brightness", m.name, "set", pct })
			end
			render()
		end))
	end
	return rows
end

local function sizeIndexOf(id)
	for i, o in ipairs(SIZES) do
		if o.id == id then
			return i
		end
	end
	return 3
end

-- The bar size slider: four stops, applied once when the drag ends so a drag does not rewrite the config at every pixel.
local function barSizeSlider()
	local idx = sizeDraft or sizeIndexOf(S.size)
	local label = SIZES[idx] ~= nil and SIZES[idx].label or "Large"
	return ui.column({ gap = 5 }, {
		ui.row({ gap = 8, align = "center" }, {
			ui.label({ text = "BAR SIZE", fontSize = 10, fontWeight = "bold", color = "on_surface_variant", flexGrow = 1 }),
			ui.label({ text = label, fontSize = 11, color = "on_surface_variant" }),
		}),
		ui.slider({
			key = "bar-size",
			min = 1,
			max = #SIZES,
			step = 1,
			value = idx,
			enabled = S.size ~= nil and not busyPicker,
			onChange = function(v)
				sizeDraft = math.floor((tonumber(v) or idx) + 0.5)
				render()
			end,
			onDragEnd = function()
				local want = SIZES[sizeDraft or idx]
				if want ~= nil and want.id ~= S.size then
					pick("Bar size", { "appearance", "bar", "size", want.id }, function()
						S.size = want.id
						sizeDraft = nil
					end)
				else
					sizeDraft = nil
					render()
				end
			end,
		}),
		ui.row({ gap = 8, align = "center" }, {
			ui.label({ text = "Small", fontSize = 9, color = "on_surface_variant", flexGrow = 1 }),
			ui.label({ text = "Extra large", fontSize = 9, color = "on_surface_variant" }),
		}),
	})
end

local function mainPage()
	local items = { header("Quick settings", "bolt") }
	for _, row in ipairs(levels()) do
		table.insert(items, row)
	end
	table.insert(items, grid())
	if wifiQr ~= nil then
		table.insert(items, ui.column({ key = "wifi-qr", align = "center", gap = 6, paddingV = 6 }, {
			ui.column({ key = "wifi-qr-image", onClick = shareWifi, tooltip = "Hide Wi-Fi QR code" }, {
				ui.image({ key = "qr-" .. wifiQrStamp, path = wifiQr, fit = "contain", radius = 10, width = 200, height = 200 }),
			}),
			ui.label({ text = "Point a phone camera at the code to join", fontSize = 11, color = "on_surface_variant" }),
		}))
	end
	if wifiQrError ~= nil then
		table.insert(items, ui.label({ key = "wifi-qr-error", text = wifiQrError, fontSize = 11, color = "error", maxLines = 3 }))
	end
	table.insert(items, barSizeSlider())
	table.insert(items, segmented("layout", "Top bar layout", LAYOUTS, S.layout, function(o)
		pick("Top bar layout", { "appearance", "bar", "layout", o.id }, function()
			S.layout = o.id
		end)
	end))
	table.insert(items, segmented("grid", "App grid", GRIDS, S.appgrid, function(o)
		pick("App grid style", { "appearance", "appgrid", o.id }, function()
			S.appgrid = o.id
		end)
	end))
	local e = errorLine()
	if e ~= nil then
		table.insert(items, e)
	end
	table.insert(items, ui.separator({}))
	table.insert(items, footer())
	return ui.column({ flexGrow = 1, gap = 12, padding = 12, fill = "surface" }, items)
end

local function smallButton(key, glyph, tip, enabled, onClick)
	return ui.button({ key = key, glyph = glyph, variant = "ghost", controlSize = "sm", tooltip = tip, enabled = enabled, onClick = onClick })
end

local function editRow(i, t)
	local kids = {
		ui.glyph({ name = str(t.glyph) ~= "" and str(t.glyph) or "star", size = 18, color = "on_surface_variant" }),
		ui.label({ text = str(t.label) .. (t.custom == true and "  ·  yours" or ""), fontSize = 13, flexGrow = 1, maxLines = 1 }),
		smallButton("open-" .. i, "settings", "Open its settings", type(t.open) == "table" and str(t.open.kind) ~= "", function()
			openOwner(t)
		end),
		smallButton("up-" .. i, "chevron-up", "Move up", i > 1, function()
			moveTile(i, -1)
		end),
		smallButton("down-" .. i, "chevron-down", "Move down", i < #T.tiles, function()
			moveTile(i, 1)
		end),
		smallButton("hide-" .. i, "eye-off", "Hide this tile", true, function()
			hideTile(i)
		end),
	}
	return ui.row({ key = "edit-" .. str(t.id), align = "center", gap = 4, paddingH = 10, paddingV = 2, radius = 12, fill = "on_surface/0.06" }, kids)
end

local function formField(key, placeholder, value, onChange)
	return ui.row({ align = "center", paddingH = 10, paddingV = 2, radius = 10, fill = "on_surface/0.06" }, {
		ui.input({ key = key .. "-" .. formKey, value = value or "", placeholder = placeholder, fontSize = 13, frameVisible = false, flexGrow = 1, onChange = onChange }),
	})
end

local function formPage()
	local kids = {
		ui.row({ align = "center", gap = 8 }, {
			smallButton("form-back", "arrow-left", "Back", true, function()
				form = nil
				errorText = nil
				render()
			end),
			ui.label({ text = "A tile of your own", fontSize = 16, fontWeight = "bold", flexGrow = 1 }),
		}),
		ui.label({ text = "It runs a program you name, nothing else. Write the command as words with spaces (no quotes, no shell); for more, point it at a script.", fontSize = 11, color = "on_surface_variant", maxLines = 4 }),
		formField("f-label", "Name (shown under the icon)", form.label, function(v)
			form.label = str(v)
		end),
		formField("f-glyph", "Icon name, for example star, shield, bolt", form.glyph, function(v)
			form.glyph = str(v)
		end),
		formField("f-on", form.action and "Command to run" or "Command that turns it on", form.on, function(v)
			form.on = str(v)
		end),
	}
	if not form.action then
		table.insert(kids, formField("f-off", "Command that turns it off", form.off, function(v)
			form.off = str(v)
		end))
		table.insert(kids, formField("f-state", "Command that exits 0 while it is on (optional)", form.state, function(v)
			form.state = str(v)
		end))
	end
	table.insert(kids, ui.row({ align = "center", gap = 10 }, {
		ui.label({ text = "A button that runs once, not a switch", fontSize = 12, flexGrow = 1 }),
		ui.toggle({ checked = form.action == true, onChange = function(v)
			form.action = v == "true"
			formKey = formKey + 1
			render()
		end }),
	}))
	local e = errorLine()
	if e ~= nil then
		table.insert(kids, e)
	end
	table.insert(kids, ui.button({ text = "Add tile", glyph = "plus", variant = "primary", contentAlign = "center", onClick = submitForm }))
	return ui.column({ flexGrow = 1, gap = 10, padding = 12, fill = "surface" }, kids)
end

local function editPage()
	local kids = {
		ui.row({ align = "center", gap = 8 }, {
			ui.glyph({ name = "bolt", size = 18, color = "on_surface_variant" }),
			ui.label({ text = "Edit the tiles", fontSize = 16, fontWeight = "bold", flexGrow = 1 }),
			ui.button({ key = "done", glyph = "check", text = "Done", variant = "primary", controlSize = "sm", onClick = function()
				editing = false
				fetchTiles(true)
				render()
			end }),
		}),
		ui.label({ text = "SHOWN", fontSize = 10, fontWeight = "bold", color = "on_surface_variant" }),
	}
	for i, t in ipairs(T.tiles) do
		table.insert(kids, editRow(i, t))
	end
	table.insert(kids, ui.label({ text = "YOU CAN ADD", fontSize = 10, fontWeight = "bold", color = "on_surface_variant" }))
	local chips = {}
	for i, t in ipairs(T.available) do
		table.insert(chips, ui.button({ key = "add-" .. str(t.id), glyph = "plus", text = str(t.label), variant = "outline", controlSize = "sm", onClick = function()
			showTile(i)
		end }))
		if t.custom == true then
			table.insert(chips, ui.button({ key = "rm-" .. str(t.id), glyph = "trash", variant = "ghost", controlSize = "sm", tooltip = "Delete " .. str(t.label), onClick = function()
				removeCustom(t)
			end }))
		end
	end
	if #chips > 0 then
		table.insert(kids, ui.row({ gap = 6, wrap = true }, chips))
	end
	table.insert(kids, ui.button({ text = "A tile of your own", glyph = "terminal-2", variant = "secondary", contentAlign = "center", onClick = function()
		form = { label = "", glyph = "star", on = "", off = "", state = "", action = false }
		formKey = formKey + 1
		errorText = nil
		render()
	end }))
	table.insert(kids, ui.button({ text = "Back to the defaults", glyph = "restore", variant = "ghost", contentAlign = "center", onClick = function()
		bxos.run({ "quick", "reset", "--yes" }, function()
			fetchTiles(true)
		end, 30000)
	end }))
	local e = errorLine()
	if e ~= nil then
		table.insert(kids, e)
	end
	return ui.column({ flexGrow = 1, gap = 8, padding = 12, fill = "surface" }, { ui.scroll({ flexGrow = 1, gap = 8 }, kids) })
end

render = function()
	if form ~= nil then
		panel.render(formPage())
	elseif editing and T ~= nil then
		panel.render(editPage())
	else
		panel.render(mainPage())
	end
end

function onOpen(_context)
	kit.frostOn("quick:panel")
	closeButton = noctalia.getSetting("shell.show_close_buttons") ~= false
	errorText = nil
	editing = false
	form = nil
	busyTile = nil
	render()
	fetchTiles(false)
	fetchPickers(false)
	fetchLevels()
end

function onCloseClicked()
	panel.close()
end

function onClose()
	kit.frostOff("quick:panel")
end
