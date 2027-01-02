--!nonstrict
-- The Routines page: things Boxy does on a schedule. Actions save as you go.

local ui2 = require("./ui.luau")
local kit = require("./kit.luau")

local str = kit.str

local M = { title = "Routines", subtitle = "Things Boxy does on a schedule." }

local function form(ctx)
	local scratch = ctx.scratch
	local editing = scratch.editing
	return ui2.group(editing and ("Edit " .. editing) or "New routine", {
		editing and ui.spacer({}) or ui2.input(ctx.key("r-name"), "Name", scratch.name, "morning-brief", function(text)
			scratch.name = text
		end),
		ui2.input(ctx.key("r-schedule"), "When (cron, or words bx-agents knows)", scratch.schedule, "30 8 * * 1-5", function(text)
			scratch.schedule = text
		end),
		ui2.input(ctx.key("r-prompt"), "What Boxy should do", scratch.prompt, "Tell me what is on today", function(text)
			scratch.prompt = text
		end),
		ui.row({ gap = 8 }, {
			ui2.button("r-save", "Save", "check", function()
				local name = editing or scratch.name or ""
				ctx.act(editing and "routine.edit" or "routine.add", name, { schedule = scratch.schedule or "", prompt = scratch.prompt or "" }, { done = function()
					scratch.form = false
					scratch.editing = nil
					scratch.name, scratch.schedule, scratch.prompt = nil, nil, nil
				end })
			end, "primary"),
			ui2.button("r-cancel", "Cancel", "x", function()
				scratch.form = false
				scratch.editing = nil
				ctx.render()
			end),
		}),
	})
end

function M.view(ctx)
	local data = ctx.data
	local scratch = ctx.scratch
	local settings = data.settings or {}
	local nodes = {
		ui2.group("Routines", {
			ui2.switch("r-on", "Routines are on", "", data.enabledSetting, function(on)
				ctx.save({ enabled = on })
			end),
			ui.row({ gap = 8, align = "end" }, {
				ui2.input(ctx.key("r-zone"), "Time zone", scratch.zone or settings.timezone or "", "Europe/Madrid", function(text)
					scratch.zone = text
				end),
				ui2.button("r-zone-save", "Save", "check", function()
					ctx.save({ timezone = scratch.zone or "" })
				end),
			}),
		}),
	}
	if data.available == false then
		if data.enabledSetting then
			table.insert(nodes, ui2.group("Not listed", {
				ui2.note("Routines are on, but this version of bx-agents cannot list them from here: it only looks in the project's Agent.yml, not in your settings.", "warning"),
				ui2.note(data.error),
			}))
		else
			table.insert(nodes, ui2.note("Turn routines on to make one."))
		end
		return nodes
	end

	local rows = {}
	for i, routine in ipairs(data.routines or {}) do
		local on = routine.enabled ~= false
		table.insert(rows, ui2.item("routine-" .. i, "clock", routine.name, str(routine.scheduleText) .. "   next: " .. str(routine.nextRunText), { kit.badge(on and str(routine.statusText) or "Paused", on and "primary" or "warning") }, {
			ui2.button("run-" .. i, "Run now", "player-play", function()
				ctx.act("routine.run", routine.name, {}, { message = "It starts at the next minute." })
			end),
			ui2.button("pause-" .. i, on and "Pause" or "Resume", on and "player-pause" or "player-play", function()
				ctx.act(on and "routine.pause" or "routine.resume", routine.name)
			end),
			ui2.button("edit-" .. i, "Edit", "edit", function()
				scratch.form = true
				scratch.editing = routine.name
				scratch.schedule = routine.schedule
				scratch.prompt = routine.promptPreview
				ctx.fresh()
				ctx.render()
			end),
			ctx.confirm("routine-del-" .. routine.name, "Delete", "trash", function()
				ctx.act("routine.delete", routine.name)
			end),
		}))
	end
	if #rows == 0 then
		table.insert(rows, ui2.note("No routines yet."))
	end
	table.insert(rows, ui2.button("r-new", "New routine", "plus", function()
		scratch.form = true
		scratch.editing = nil
		ctx.render()
	end, "primary"))
	table.insert(nodes, ui2.group("Your routines", rows))
	if scratch.form then
		table.insert(nodes, form(ctx))
	end

	local report = data.report or {}
	local latest = {}
	if report.text then
		table.insert(latest, ui.label({ text = str(report.routine) .. "   " .. str(report.savedAt), fontSize = 12, fontWeight = "bold" }))
		table.insert(latest, ui.label({ text = str(report.text), fontSize = 11, maxLines = 14 }))
		table.insert(latest, ctx.confirm("clean", "Delete reports older than 30 days", "trash", function()
			ctx.act("routine.clean", report.routine)
		end))
	else
		table.insert(latest, ui2.note("No report saved yet."))
	end
	table.insert(nodes, ui2.group("Latest report", latest))

	local limits = {}
	for _, item in ipairs({ { "maxPerUser", "Most routines per person" }, { "minInterval", "Shortest gap between runs" }, { "maxParallel", "Runs at the same time" }, { "approvalTimeout", "Wait for an approval" } }) do
		if settings[item[1]] ~= nil then
			table.insert(limits, ui2.row(item[2], "", ui.label({ text = str(settings[item[1]]), fontSize = 12, fontWeight = "bold" })))
		end
	end
	if #limits == 0 then
		table.insert(limits, ui2.note("bx-agents' own limits apply: 20 routines, at least 5 minutes apart, 2 at a time."))
	end
	table.insert(nodes, ui2.group("Limits", limits))
	return nodes
end

return M
