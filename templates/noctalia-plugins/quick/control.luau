--!nonstrict
-- BxRig control center button: a themed dashboard glyph at the end of the bar that opens Noctalia's control center. Click toggles it.
-- (Noctalia's own control-center widget draws its owl; this one follows the BxRig icon style, a bare glyph in the theme's colors.)

barWidget.render(ui.glyph({ name = "layout-dashboard" }))
barWidget.setTooltip("Control center")

function onClick()
	noctalia.runAsync({ "noctalia", "msg", "panel-toggle", "control-center" })
end
