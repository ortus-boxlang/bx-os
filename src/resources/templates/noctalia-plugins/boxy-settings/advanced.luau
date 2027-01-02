--!nonstrict
-- The Advanced page: the settings file, the service, where things live, backups and reset.

local ui2 = require("./ui.luau")
local kit = require("./kit.luau")

local str = kit.str

local M = { title = "Advanced", subtitle = "The file, the service, backups and reset." }

local LAYERS = { project = "Boxy's shipped settings", global = "Your settings for every agent", agent = "Your settings for Boxy" }

function M.view(ctx)
	local data = ctx.data
	if data.available == false then
		return { ui2.unavailable(data) }
	end
	local scratch = ctx.scratch
	local header = data.header or {}
	local file = {
		ui2.note("Every save makes a backup of this file first."),
		ui2.row("Your file", data.file, ui.row({ gap = 6 }, {
			ui2.button("show", scratch.show and "Hide" or "Show", "eye", function()
				scratch.show = not scratch.show
				ctx.render()
			end),
			ui2.button("open", "Open", "external-link", function()
				ctx.open(str(data.file))
			end),
		})),
	}
	if scratch.show then
		table.insert(file, ui.label({ text = str(data.text) ~= "" and data.text or "Nothing of your own yet: Boxy uses the shipped settings.", fontSize = 11, maxLines = 60 }))
		table.insert(file, ui2.note("Keys and tokens are hidden here."))
	end

	local running = {
		ui2.row(header.running and ("Running on port " .. str(header.port)) or "Stopped", "Starting it also starts it when you sign in.", ui.row({ gap = 6 }, {
			ui2.button("restart", "Restart", "refresh", function()
				ctx.run({ "ai", "agents", "restart", "Boxy" }, "Restarted", 180000)
			end),
			ui2.button("log", "Open log", "list", function()
				ctx.go("activity")
			end),
		})),
	}

	local places = {}
	for i, layer in ipairs(data.layers or {}) do
		table.insert(places, ui2.item("layer-" .. i, "file", LAYERS[layer.layer] or layer.layer, layer.path, { layer.exists and ui.spacer({}) or kit.badge("Not there") }, {}))
	end

	local backups = {}
	for i, backup in ipairs(data.backups or {}) do
		if i > 8 then
			break
		end
		table.insert(backups, ui2.item("backup-" .. i, "history", backup.madeAt or backup.file, backup.file, {}, {
			ctx.confirm("restore-" .. str(backup.file), "Restore", "restore", function()
				ctx.run({ "boxy", "settings", "advanced", "restore", "--file=" .. backup.file, "--yes" }, "Restored. Restart Boxy to use it.")
			end),
		}))
	end
	if #backups == 0 then
		table.insert(backups, ui2.note("No backups yet."))
	end

	return {
		ui2.group("Settings file", file),
		ui2.group("Running", running),
		ui2.group("Where things live", places),
		ui2.group("Restore a backup", backups),
		ui2.group("Start over", {
			ui2.note("Takes out what you changed for Boxy, so the shipped settings apply again. A backup is made first. Look and voice are kept."),
			ctx.confirm("reset", "Reset to defaults", "trash", function()
				ctx.run({ "boxy", "settings", "advanced", "reset", "--yes" }, "Back to the defaults")
			end),
		}),
	}
end

return M
