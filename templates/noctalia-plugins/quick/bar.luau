--!nonstrict
-- BxRig Quick settings bar widget: a bare Tabler glyph (the common bar color, no plate) that toggles the quick settings popover.

barWidget.render(ui.glyph({ name = "adjustments-horizontal" }))
barWidget.setTooltip("Quick settings")

function onClick()
	noctalia.togglePanel("bxrig/quick:panel")
end
