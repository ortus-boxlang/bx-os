--!nonstrict
-- The Activity page: how much Boxy was used, its conversations and its logs.

local ui2 = require("./ui.luau")
local kit = require("./kit.luau")

local str = kit.str

local M = { title = "Activity and usage", subtitle = "What Boxy has been doing." }

function M.args(scratch)
	return { "--source=" .. (scratch.source or "all"), "--level=" .. (scratch.level or "warn"), "--tail=60" }
end

function M.view(ctx)
	local data = ctx.data
	if data.available == false then
		return { ui2.unavailable(data) }
	end
	local scratch = ctx.scratch
	local usage = data.usage or {}
	local stats = usage.stats or {}
	local report = stats.report or {}
	local sessions = usage.sessions or {}
	local nodes = {
		ui.row({ gap = 8 }, {
			ui2.stat("Answers, 30 days", report.calls or 0),
			ui2.stat("Tokens", report.totalTokens or 0),
			ui2.stat("Tokens in", report.promptTokens or 0),
			ui2.stat("Conversations", #sessions),
		}),
	}
	local bars = {}
	local most = 1
	for _, group in ipairs(report.groups or {}) do
		most = math.max(most, tonumber(group.totalTokens) or 0)
	end
	for i, group in ipairs(report.groups or {}) do
		table.insert(bars, ui.column({ gap = 3 }, {
			ui.row({ align = "center" }, { ui.label({ text = str(group.name), fontSize = 12, flexGrow = 1 }), ui.label({ text = str(group.totalTokens), fontSize = 12, fontWeight = "bold" }) }),
			ui.progress({ progress = (tonumber(group.totalTokens) or 0) / most, height = 6, radius = 3, fill = "primary", track = "on_surface/0.12" }),
		}))
	end
	table.insert(bars, ui2.switch("count", "Count the tokens used", "", data.countTokens, function(on)
		ctx.save({ countTokens = on })
	end))
	table.insert(nodes, ui2.group("Tokens by model", bars))

	local talks = {}
	for i = 1, math.min(8, #sessions) do
		local session = sessions[i]
		table.insert(talks, ui2.item("session-" .. i, "message", session.title, str(session.messageCount) .. " messages   " .. str(session.updatedAt), {}, {
			ui2.button("export-" .. i, "Export", "download", function()
				ctx.act("session.export", session.id, {}, { message = "Saved to Downloads." })
			end),
		}))
	end
	if #talks == 0 then
		table.insert(talks, ui2.note("No conversations yet."))
	end
	table.insert(nodes, ui2.group("Conversations", talks))

	local logs = data.logs or {}
	local lines = {
		ui2.segment("source", { { "all", "All" }, { "agent", "Agent" }, { "gateways", "Gateways" }, { "routines", "Routines" }, { "api", "API" } }, scratch.source or "all", function(id)
			scratch.source = id
			ctx.reload()
		end),
		ui.row({ gap = 8 }, {
			ui2.segment("level", { { "info", "Everything" }, { "warn", "Warnings" }, { "error", "Errors" } }, scratch.level or "warn", function(id)
				scratch.level = id
				ctx.reload()
			end),
			ui2.button("refresh", "Refresh", "refresh", function()
				ctx.reload()
			end),
		}),
	}
	for i, line in ipairs(logs.lines or {}) do
		table.insert(lines, ui.label({ text = str(line.time) .. "  " .. str(line.level) .. "  " .. str(line.message), fontSize = 11, maxLines = 2, color = line.level == "error" and "error" or "on_surface_variant" }))
	end
	if #(logs.lines or {}) == 0 then
		table.insert(lines, ui2.note("No log lines at this level."))
	end
	table.insert(lines, ui2.switch("record", "Record each run", "A replayable record of what Boxy did.", data.record, function(on)
		ctx.save({ flightRecorder = on })
	end))
	table.insert(nodes, ui2.group("Logs", lines))
	return nodes
end

return M
