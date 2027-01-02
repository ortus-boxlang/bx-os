--!nonstrict
-- The Web app and data page: the service, what is stored, who can reach it, and a security check.

local ui2 = require("./ui.luau")
local kit = require("./kit.luau")

local str = kit.str

local M = { title = "Web app and data", subtitle = "Boxy's web page, its data and who can reach it." }

local function serviceRow(ctx, service)
	local buttons = {}
	if service.running then
		table.insert(buttons, ui2.button("open-web", "Open", "world", function()
			ctx.run({ "ai", "agents", "open", "Boxy" }, "Opening the web page")
		end, "primary"))
		table.insert(buttons, ui2.button("stop", "Stop", "player-stop", function()
			ctx.run({ "ai", "agents", "stop", "Boxy" }, "Stopped")
		end))
	else
		table.insert(buttons, ui2.button("start", "Start", "player-play", function()
			ctx.run({ "ai", "agents", "start", "Boxy" }, "Started", 180000)
		end, "primary"))
	end
	return ui2.row(service.running and ("Running on port " .. str(service.port)) or "Stopped", "Starting it also starts it when you sign in.", ui.row({ gap = 6 }, buttons))
end

function M.view(ctx)
	local data = ctx.data
	if data.available == false then
		return { ui2.unavailable(data) }
	end
	local scratch = ctx.scratch
	local store = data.data or {}
	local rows = {}
	for i, item in ipairs(store.items or {}) do
		table.insert(rows, ui2.row(str(item.name), str(item.files) .. " files", ui.label({ text = ui2.size(item.bytes), fontSize = 12 })))
	end
	table.insert(rows, ui.row({ gap = 8 }, {
		ui2.button("backup", "Back up", "download", function()
			ctx.act("data.backup", "", {}, { timeout = 320000, message = "Backup saved." })
		end, "primary"),
		ui2.button("folder", "Open folder", "folder", function()
			ctx.open(str(store.home))
		end),
	}))

	local exposures = {}
	for _, level in ipairs(data.exposures or {}) do
		local on = level.id == data.exposure
		table.insert(exposures, ui2.item("level-" .. str(level.id), on and "check" or "circle", level.name, level.text, { on and kit.badge("Now", "primary") or ui.spacer({}) }, {}))
	end
	table.insert(exposures, ui2.note("Boxy's web page listens on this computer only. Opening it to your network cannot be done from here yet."))

	local accounts = {}
	local info = data.accounts or {}
	for i, user in ipairs(data.users or {}) do
		local admin = user.admin == true
		table.insert(accounts, ui2.item("user-" .. i, "user", user.username, user.displayName, { kit.badge(admin and "Admin" or "Member", admin and "primary" or nil) }, {
			ui2.button("role-" .. i, admin and "Make member" or "Make admin", "shield", function()
				ctx.act(admin and "users.member" or "users.admin", user.username)
			end),
		}))
	end
	if #accounts == 0 then
		table.insert(accounts, ui2.note(str(info.hint) ~= "" and info.hint or "No accounts. Accounts are declared in bx-agents' configuration and cannot be created here."))
	end

	local tokens = {}
	for i, token in ipairs(data.tokens or {}) do
		local active = str(token.status) == "active"
		table.insert(tokens, ui2.item("token-" .. i, "key", token.name, str(token.scope) .. "   expires " .. str(token.expiresAt), { kit.badge(str(token.status), active and "primary" or "warning") }, {
			active and ctx.confirm("token-" .. token.name, "Revoke", "x", function()
				ctx.act("token.revoke", token.name)
			end) or ui.spacer({}),
		}))
	end
	if ctx.token then
		table.insert(tokens, ui2.item("new-token", "key", ctx.token.token, "Copy it now: it is shown only once.", {}, {
			ui2.button("copy", "Copy", "copy", function()
				noctalia.copyToClipboard(ctx.token.token)
				ctx.toast("Copied")
			end, "primary"),
		}))
	end
	table.insert(tokens, ui.row({ gap = 8, align = "end" }, {
		ui2.input(ctx.key("token-name"), "New token name", scratch.token, "laptop", function(text)
			scratch.token = text
		end),
		ui2.button("new", "New token", "plus", function()
			ctx.act("token.create", scratch.token or "", {}, { done = function(data)
				ctx.setToken(data)
				scratch.token = nil
			end })
		end),
	}))

	local checks = {}
	for i, finding in ipairs(data.security or {}) do
		local bad = finding.level ~= "ok"
		table.insert(checks, ui2.item("check-" .. i, bad and "alert-triangle" or "check", finding.text, finding.fix, { kit.badge(str(finding.level), bad and "warning" or "primary") }, {}))
	end

	return {
		ui2.group("Web page", { serviceRow(ctx, data.service or {}) }),
		ui2.group("Data", rows),
		ui2.group("Who can reach it", exposures),
		ui2.group("Accounts", accounts),
		ui2.group("Access tokens", tokens),
		ui2.group("Security check", checks),
	}
end

return M
