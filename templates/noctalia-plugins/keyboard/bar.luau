--!nonstrict
-- BxRig Keyboard bar widget: shows the current keyboard layout code (US, ES, etc).
-- Click to switch to the next layout (runs `hyprctl switchxkblayout all next`).
-- Polls `hyprctl devices -j` every 2 seconds and parses the first keyboard's active_keymap.

local lastCode = nil

local function shortCode(keymap)
	if not keymap then return "?" end
	-- "English (US)" -> "US", "Spanish (Latin American)" -> "ES", "us" -> "US"
	local code = keymap:match("%((%u%u)%)")
		or keymap:match("^(%u%u)")
		or keymap:sub(1, 2):upper()
	return code
end

local function draw(code)
	if code == lastCode then return end
	lastCode = code
	barWidget.render(function()
		return ui.button({
			key = "keyboard-layout",
			text = code,
			variant = "ghost",
			controlSize = "sm",
			tooltip = "Keyboard layout: " .. code .. " (click to switch)",
			onClick = function()
				noctalia.runAsync({ "hyprctl", "switchxkblayout", "all", "next" })
			end
		})
	end)
end

local function update()
	noctalia.runAsync({ "hyprctl", "devices", "-j" }, function(res)
		local code = "?"
		if res.exitCode == 0 then
			local ok, devices = pcall(noctalia.json.decode, res.stdout or "{}")
			if ok and type(devices) == "table" and type(devices.keyboards) == "table" and #devices.keyboards > 0 then
				local kb = devices.keyboards[1]
				if kb and kb.active_keymap then
					code = shortCode(kb.active_keymap)
				end
			end
		end
		draw(code)
	end, 5000)
end

update()
noctalia.setUpdateInterval(2000)
