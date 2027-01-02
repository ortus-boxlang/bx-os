--!nonstrict
-- The Tools and safety page: when Boxy asks first, its limits, what protects it, and which folders it may read.

local ui2 = require("./ui.luau")
local kit = require("./kit.luau")

local str = kit.str

local M = { title = "Tools and safety", subtitle = "What Boxy may do, and when it asks you first.", saves = true }

local function has(list, item)
	for _, entry in ipairs(list or {}) do
		if entry == item then
			return true
		end
	end
	return false
end

function M.view(ctx)
	local data = ctx.data
	if data.available == false then
		return { ui2.unavailable(data) }
	end
	local scratch = ctx.scratch
	local asks = data.asksFirst or { tools = {} }
	local asking = ctx.value("asksFirst", asks.on)
	local list = ctx.value("askTools", asks.tools or {})
	local first = {
		ui2.switch("asks", "Ask before doing things", "Boxy waits for your approval.", asking, function(on)
			ctx.change("asksFirst", on, asks.on)
		end),
	}
	if asking then
		-- "Chat only" was removed: Boxy runs as a service and cannot ask there. Someone who had set it is told, and fixes it here.
		if ctx.value("askMode", asks.mode) == "cli" then
			table.insert(first, ui2.row("Approvals are set to Chat only", "That no longer exists: every action that needs approval fails. Use Chat and web.", ui2.button("web-approvals", "Use Chat and web", "check", function()
				ctx.change("askMode", "web", asks.mode)
			end)))
		end
		table.insert(first, ui2.switch("args", "Show what it is about to change", "The values are shown with the question.", ctx.value("showArguments", asks.showArguments), function(on)
			ctx.change("showArguments", on, asks.showArguments)
		end))
		table.insert(first, ui2.row(str(#list) .. " actions need your approval", "", ui2.button("edit", scratch.editing and "Done" or "Edit list", "edit", function()
			scratch.editing = not scratch.editing
			ctx.render()
		end)))
		if scratch.editing then
			local tiles = {}
			local all = table.clone(data.allTools or {})
			for _, name in ipairs(list) do
				if not has(all, name) then
					table.insert(all, name)
				end
			end
			for _, name in ipairs(all) do
				local on = has(list, name)
				table.insert(tiles, ui.row({ key = "tool-" .. name, width = 236, gap = 6, align = "center", paddingH = 10, paddingV = 6, radius = 10, fill = on and "primary/0.16" or "on_surface/0.05", onClick = function()
					local next = {}
					for _, entry in ipairs(all) do
						if (entry == name and not on) or (entry ~= name and has(list, entry)) then
							table.insert(next, entry)
						end
					end
					ctx.change("askTools", next, asks.tools or {})
				end }, {
					ui.glyph({ name = on and "check" or "circle", size = 13 }),
					ui.label({ text = name, fontSize = 11, maxLines = 1 }),
				}))
			end
			for _, row in ipairs(kit.grid({ items = tiles, columns = 3, gap = 6 })) do
				table.insert(first, row)
			end
		end
	end

	local calls = tonumber(ctx.value("maxToolCalls", data.maxToolCalls)) or 10
	local blocked = ctx.value("blockedTools", data.blockedTools or {})
	local blockedText = type(blocked) == "table" and table.concat(blocked, ", ") or str(blocked)
	local limits = {
		ui2.slider("calls", "Most actions in one answer", calls, 1, 50, 1, str(calls), function(v)
			ctx.change("maxToolCalls", math.floor(v + 0.5), data.maxToolCalls)
		end),
		ui2.switch("retry", "Try again after an error", "", ctx.value("retryOnErrors", data.retryOnErrors), function(on)
			ctx.change("retryOnErrors", on, data.retryOnErrors)
		end),
		ui2.input(ctx.key("blocked"), "Never allow these actions (names, separated by commas)", blockedText, "app_remove, vm_stop", function(text)
			ctx.change("blockedTools", text, table.concat(data.blockedTools or {}, ", "))
		end),
	}

	local protection = {}
	for _, item in ipairs({
		{ "cleanInput", "Check what comes in", "Flags text that tries to give Boxy new orders." },
		{ "checkAnswers", "Check answers", "Hides keys and card numbers in replies." },
		{ "flightRecorder", "Record each run", "Keeps a replayable record of what Boxy did." },
	}) do
		table.insert(protection, ui2.switch(item[1], item[2], item[3], ctx.value(item[1], data[item[1]]), function(on)
			ctx.change(item[1], on, data[item[1]])
		end))
	end

	local paths = ctx.value("allowedPaths", data.allowedPaths or {})
	local folders = {}
	for i, path in ipairs(paths) do
		table.insert(folders, ui2.item("path-" .. i, "folder", path, "", {}, { ui2.button("drop-" .. i, "Remove", "x", function()
			local next = table.clone(paths)
			table.remove(next, i)
			ctx.change("allowedPaths", next, data.allowedPaths or {})
		end) }))
	end
	table.insert(folders, ui.row({ gap = 8, align = "end" }, {
		ui2.input(ctx.key("newpath"), "Add a folder", "", "~/Documents", function(text)
			scratch.newpath = text
		end),
		ui2.button("add-path", "Add", "plus", function()
			if scratch.newpath and scratch.newpath ~= "" then
				local next = table.clone(paths)
				table.insert(next, scratch.newpath)
				scratch.newpath = nil
				ctx.fresh()
				ctx.change("allowedPaths", next, data.allowedPaths or {})
			end
		end),
	}))

	return {
		ui2.group("Asks first", first),
		ui2.group("Limits", limits),
		ui2.group("Protection", protection),
		ui2.group("Folders Boxy can read", folders),
		ui2.group("Extra abilities", { ui2.row("Connected tool servers (MCP)", "See Connections.", ui.label({ text = str(data.mcpCount or 0), fontSize = 13, fontWeight = "bold" })) }),
	}
end

return M
