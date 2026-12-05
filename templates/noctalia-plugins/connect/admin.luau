--!nonstrict
-- The one administrator password prompt every BxRig panel uses (time zone, network time, lid action, charge limit). It opens in the middle of the
-- screen, dims everything behind it (the compositor blurs it where it can), says what is being changed and takes the sudo password.
-- The password goes to a private file in the runtime folder (mode 600) that `bxrig admin run` reads and deletes at once; it is never on a command
-- line and never kept. The request (what to run) comes from store.admin through plugin state.
local kit = require("./kit.luau")
local store = require("./store.luau")
local bxrig = require("./bxrig.luau")

local typed = ""
local busy = false
local err = ""
local pending = nil

local function close()
	typed = ""
	busy = false
	panel.close()
end

-- Runs the pending command with the typed password; closes on success and shows the reason on a wrong password.
local function unlock()
	if pending == nil or busy then
		return
	end
	if typed == "" then
		err = "Type your password."
		render()
		return
	end
	local file = pending.dir .. "/bxrig-admin-" .. tostring(noctalia.nowMs()) .. ".pw"
	if pending.dir == "" or not noctalia.writeFile(file, typed .. "\n") then
		err = "Could not hand the password over safely."
		render()
		return
	end
	typed = ""
	busy = true
	err = ""
	render()
	bxrig.json({ "admin", "run", "--password-file=" .. file, "--do=" .. pending.cmd, "--json" }, function(_, why)
		busy = false
		if why ~= nil then
			err = string.find(why, "wrong password", 1, true) and "That password did not work. Try again." or why
			render()
			return
		end
		if pending.ok ~= "" then
			store.toast(pending.ok, pending.glyph)
		end
		store.set("admin_done", noctalia.nowMs())
		close()
	end, 180000)
end

function render()
	if pending == nil then
		panel.render(ui.column({ flexGrow = 1 }, {}))
		return
	end
	local card = ui.column({ width = 400, gap = 14, paddingH = 24, paddingV = 22, radius = 24, fill = "surface", align = "center" }, {
		ui.column({ width = 56, height = 56, radius = 28, fill = "primary", align = "center", justify = "center" }, { ui.glyph({ name = "lock", size = 28, color = "on_primary" }) }),
		ui.label({ text = "Administrator password", fontSize = 18, fontWeight = "bold" }),
		ui.label({ text = pending.label, fontSize = 13, color = "on_surface_variant", maxLines = 3 }),
		ui.input({ key = "adminpw", width = 330, placeholder = "Password for " .. pending.user, password = true, fontSize = 14, onChange = function(v)
			typed = v or ""
			if err ~= "" then
				err = ""
				render()
			end
		end, onSubmit = function() unlock() end }),
		err ~= "" and ui.row({ gap = 6, align = "center", justify = "center" }, { ui.glyph({ name = "alert-circle", size = 14, color = "error" }), ui.label({ text = err, fontSize = 11, color = "error", maxLines = 3 }) }) or ui.spacer({}),
		ui.row({ gap = 10, justify = "center" }, { kit.pill("adc", nil, "Cancel", function() close() end), kit.pill("adu", busy and "loader" or "lock-open", busy and "Working" or "Unlock", function() unlock() end, "primary") }),
		ui.label({ text = "Only passed to sudo, never saved.", fontSize = 10, color = "on_surface_variant" }),
	})
	-- the scrim: a full-size veil with the card in the middle; a click outside the card cancels
	panel.render(ui.column({ flexGrow = 1, fill = "surface/0.62", align = "center", justify = "center", onClick = function() close() end }, { ui.column({ onClick = function() end }, { card }) }))
end

function onOpen(_context)
	typed = ""
	busy = false
	err = ""
	pending = store.data("admin_pending", nil)
	render()
end

function onClose()
	typed = ""
end
