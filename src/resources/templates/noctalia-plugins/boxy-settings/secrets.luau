--!nonstrict
-- The Secrets page: the keys Boxy's tools may use. A value is written once to a private file that `bxos` reads and deletes;
-- it is never shown again and never on a command line.

local ui2 = require("./ui.luau")
local kit = require("./kit.luau")

local str = kit.str

local M = { title = "Secrets", subtitle = "Keys and passwords for Boxy's tools. Values are never shown." }

local PROTECTION = { env = "The key that protects them comes from the environment.", file = "The key that protects them is a file beside the database.", none = "No key protects them yet." }

local function form(ctx)
	local scratch = ctx.scratch
	local replacing = scratch.replacing
	local kids = {
		replacing and ui.spacer({}) or ui2.input(ctx.key("s-name"), "Name", scratch.name, "GITHUB_TOKEN", function(text)
			scratch.name = text
		end),
		ui2.input(ctx.key("s-value"), "Value", "", "Paste it here", function(text)
			scratch.value = text
		end, true),
		ui2.input(ctx.key("s-hosts"), "Only for these hosts (optional)", scratch.hosts, "api.github.com", function(text)
			scratch.hosts = text
		end),
		ui2.input(ctx.key("s-description"), "Description (optional)", scratch.description, "What it is for", function(text)
			scratch.description = text
		end),
		ui.row({ gap = 8 }, {
			ui2.button("s-save", "Save", "lock", function()
				local name = replacing or scratch.name or ""
				ctx.act(replacing and "vault.replace" or "vault.add", name, { hosts = scratch.hosts or "", description = scratch.description or "" }, { secret = scratch.value or "", done = function()
					scratch.form = false
					scratch.replacing = nil
					scratch.name, scratch.value, scratch.hosts, scratch.description = nil, nil, nil, nil
				end })
			end, "primary"),
			ui2.button("s-cancel", "Cancel", "x", function()
				scratch.form = false
				scratch.replacing = nil
				scratch.value = nil
				ctx.render()
			end),
		}),
	}
	return ui2.group(replacing and ("Replace " .. replacing) or "Add a secret", kids)
end

function M.view(ctx)
	local data = ctx.data
	if data.available == false then
		return { ui2.unavailable(data) }
	end
	local scratch = ctx.scratch
	local canWrite = str(data.runtime) ~= ""
	local rows = {}
	for i, secret in ipairs(data.secrets or {}) do
		local hosts = table.concat(secret.hosts or {}, ", ")
		local sub = str(secret.description) .. (hosts ~= "" and ("   only for " .. hosts) or "") .. (str(secret.lastUsedAt) ~= "" and ("   used " .. secret.lastUsedAt) or "")
		local buttons = {}
		if canWrite then
			table.insert(buttons, ui2.button("replace-" .. i, "Replace value", "refresh", function()
				scratch.form = true
				scratch.replacing = secret.name
				scratch.hosts, scratch.description = hosts, secret.description
				ctx.fresh()
				ctx.render()
			end))
		end
		table.insert(buttons, ctx.confirm("secret-" .. secret.name, "Remove", "trash", function()
			ctx.act("vault.remove", secret.name)
		end))
		table.insert(rows, ui2.item("secret-row-" .. i, "key", secret.name, sub, {}, buttons))
	end
	if #rows == 0 then
		table.insert(rows, ui2.note("No secrets yet."))
	end
	if canWrite then
		table.insert(rows, ui2.button("s-new", "Add secret", "plus", function()
			scratch.form = true
			scratch.replacing = nil
			ctx.render()
		end, "primary"))
	else
		table.insert(rows, ui2.note("Adding needs a private runtime folder, which this session does not have. Use: bxAgents vault add --stdin", "warning"))
	end

	local nodes = { ui2.group("Secrets", rows) }
	if scratch.form then
		table.insert(nodes, form(ctx))
	end
	local status = data.status or {}
	table.insert(nodes, ui2.group("Protection", {
		ui2.note(PROTECTION[status.keySource or "none"] or ""),
		(tonumber(status.wrongKey) or 0) > 0 and ui2.note(str(status.wrongKey) .. " secrets cannot be opened with this key.", "error") or ui.spacer({}),
	}))
	local audit = {}
	local list = data.audit or {}
	for i = #list, math.max(1, #list - 14), -1 do
		local entry = list[i]
		if entry then
			table.insert(audit, ui2.item("audit-" .. i, "history", str(entry.action) .. "  " .. str(entry.name), str(entry.at) .. "   by " .. str(entry.actor) .. " (" .. str(entry.via) .. ")", {}, {}))
		end
	end
	if #audit == 0 then
		table.insert(audit, ui2.note("Nothing recorded yet."))
	end
	table.insert(nodes, ui2.group("What happened to them", audit))
	table.insert(nodes, ui2.note("The keys of cloud models are kept in BxOS secrets, not here: see Model and profiles."))
	return nodes
end

return M
