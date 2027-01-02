--!nonstrict
-- The Memory and skills page: how much Boxy remembers, its notes, the skills it saved, and where it all lives.

local ui2 = require("./ui.luau")
local kit = require("./kit.luau")

local str = kit.str

local M = { title = "Memory and skills", subtitle = "What Boxy keeps and what it has learned.", saves = true }

function M.view(ctx)
	local data = ctx.data
	if data.available == false then
		return { ui2.unavailable(data) }
	end
	local scratch = ctx.scratch
	local remembers = tonumber(ctx.value("maxMessages", data.maxMessages)) or 500
	local memory = {
		ui2.slider("remember", "Remembers the last messages", remembers, 20, 1000, 10, str(remembers), function(v)
			ctx.change("maxMessages", math.floor(v + 0.5), data.maxMessages)
		end),
		ui2.switch("notes", "Keep notes about you", "Things you ask Boxy to remember.", ctx.value("notesOn", data.notesOn), function(on)
			ctx.change("notesOn", on, data.notesOn)
		end),
		ui2.switch("count", "Count the tokens used", "Shown under Activity and usage.", ctx.value("countTokens", data.countTokens), function(on)
			ctx.change("countTokens", on, data.countTokens)
		end),
	}

	-- only with notes on: saving how notes are forgotten is what turns notes on
	if ctx.value("notesOn", data.notesOn) then
		table.insert(memory, 3, ui2.switch("forget", "Ask before forgetting", "", ctx.value("approveForget", data.approveForget), function(on)
			ctx.change("approveForget", on, data.approveForget)
		end))
	end

	local notes = data.notes or {}
	local noteKids = { ui2.row(#notes == 1 and "1 note" or (str(#notes) .. " notes"), "", ui.row({ gap = 6 }, {
		ui2.button("read-notes", scratch.reading and "Hide" or "Read", "eye", function()
			scratch.reading = not scratch.reading
			ctx.render()
		end),
		ctx.confirm("clear-notes", "Clear notes", "trash", function()
			ctx.act("notes.clear", "")
		end),
	})) }
	if scratch.reading then
		for i, note in ipairs(notes) do
			table.insert(noteKids, ui2.item("note-" .. i, "note", note.text, note.scope == "user" and "About you" or "Boxy's own", {}, {}))
		end
	end

	local skills = {
		ui2.switch("skill-save", "Boxy may save skills", "A skill is a how-to it writes for itself.", ctx.value("skillsSave", data.skillsAgentCanSave), function(on)
			ctx.change("skillsSave", on, data.skillsAgentCanSave)
		end),
		ui2.switch("skill-auto", "Use new skills without review", "Off: you read a skill before Boxy uses it.", ctx.value("skillsAutoApprove", data.skillsAutoApprove), function(on)
			ctx.change("skillsAutoApprove", on, data.skillsAutoApprove)
		end),
	}
	for i, skill in ipairs(data.skills or {}) do
		local buttons = { ui2.button("open-" .. i, "Read", "eye", function()
			ctx.open(skill.file)
		end) }
		if not skill.reviewed then
			table.insert(buttons, ui2.button("approve-" .. i, "Approve", "check", function()
				ctx.act("skills.approve", skill.folder)
			end, "primary"))
		end
		table.insert(buttons, ctx.confirm("skill-" .. skill.folder, "Remove", "trash", function()
			ctx.act("skills.remove", skill.folder)
		end))
		table.insert(skills, ui2.item("skill-row-" .. i, "book", skill.name, skill.description, { kit.badge(skill.reviewed and "Reviewed" or "To review", skill.reviewed and "primary" or "warning") }, buttons))
	end
	if #(data.skills or {}) == 0 then
		table.insert(skills, ui2.note("No saved skills yet."))
	end

	local home = (data.data or {}).home or ""
	return {
		ui2.group("Memory", memory),
		ui2.group("Notes", noteKids),
		ui2.group("Skills", skills),
		ui2.group("Where it lives", {
			ui2.row("Data folder", home, ui.row({ gap = 6 }, {
				ui2.button("open-home", "Open folder", "folder", function()
					ctx.open(home)
				end),
				ui2.button("backup", "Back up", "download", function()
					ctx.act("data.backup", "", {}, { timeout = 320000, message = "Backup saved." })
				end),
			})),
		}),
	}
end

return M
