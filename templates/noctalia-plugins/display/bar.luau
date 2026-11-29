--!nonstrict
-- BxRig Displays bar widget: a bare Tabler glyph that toggles the Displays window. It is not on the standard bar layouts (Displays opens from
-- the Display tile of Quick settings and Super+Ctrl+D); add it to a bar zone by hand as bxrig/display:bar if you want an icon.

barWidget.render(ui.glyph({ name = "device-desktop" }))
barWidget.setTooltip("Displays")

function onClick()
	noctalia.togglePanel("bxrig/display:panel")
end
