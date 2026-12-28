-- The BxOS live system's Hyprland config (Hyprland 0.55+, Lua), written into the ISO by `bxos live home` (COMMAND-CONTRACT 13.92).
-- It has the BxOS look and a few keys only: the live desktop is for trying BxOS and installing it. Nothing here is copied by an install.

---- MONITORS ----
hl.monitor({
	output   = "",
	mode     = "preferred",
	position = "auto",
	scale    = "auto",
})

---- PROGRAMS ----
local terminal = "foot"
local mainMod  = "SUPER"

---- AUTOSTART ----
-- Noctalia draws the bar and the wallpaper; the Welcome card opens once per boot (bxos live welcome --boot waits for Noctalia).
hl.on("hyprland.start", function()
	hl.exec_cmd("noctalia")
	hl.exec_cmd("/usr/local/bin/bxos live welcome --boot")
end)

---- ENVIRONMENT VARIABLES ----
hl.env("XCURSOR_SIZE", "24")
hl.env("HYPRCURSOR_SIZE", "24")

---- LOOK AND FEEL ----
hl.config({
	general = {
		gaps_in     = 3,
		gaps_out    = 6,
		border_size = 2,
		col = {
			-- BoxLang green to cyan on the focused window
			active_border   = { colors = {"rgba(00ff78ee)", "rgba(00dbffee)"}, angle = 45 },
			inactive_border = "rgba(626880aa)",
		},
		resize_on_border = true,
		layout           = "dwindle",
	},
	decoration = {
		rounding       = 14,
		rounding_power = 2,
		shadow = { enabled = true, range = 4, render_power = 3, color = 0xee1a1a1a },
		blur   = { enabled = true, xray = true, size = 3, passes = 2, vibrancy = 0.1696 },
	},
	animations = { enabled = true },
	misc = {
		force_default_wallpaper = 0,    -- Noctalia draws the wallpaper
		disable_hyprland_logo   = true,
	},
})

---- INPUT ----
hl.config({
	input = {
		kb_layout    = "us",
		follow_mouse = 1,
		touchpad = { natural_scroll = false, tap_to_click = true },
	},
})

-- BXOS-DESKTOP-FEEL

---- KEYS ----
hl.bind(mainMod .. " + RETURN", hl.dsp.exec_cmd(terminal))
hl.bind(mainMod .. " + Q", hl.dsp.window.close())
hl.bind(mainMod .. " + I", hl.dsp.exec_cmd("/usr/local/bin/bxos live install"))
hl.bind(mainMod .. " + W", hl.dsp.exec_cmd("noctalia msg panel-open bxos/live:welcome"))
for i = 1, 4 do
	hl.bind(mainMod .. " + " .. i, hl.dsp.focus({ workspace = tostring(i) }))
end
