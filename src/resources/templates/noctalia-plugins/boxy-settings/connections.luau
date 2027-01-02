--!nonstrict
-- The Connections page: tool servers, where you can talk to Boxy from, and extensions.

local ui2 = require("./ui.luau")
local kit = require("./kit.luau")

local str = kit.str

local M = { title = "Connections", subtitle = "Tool servers, chat platforms and extensions." }

local NAMES = { web = "Web app", telegram = "Telegram", slack = "Slack", discord = "Discord", email = "Email", whatsapp = "WhatsApp", teams = "Teams", signal = "Signal" }
local GLYPHS = { web = "world", telegram = "brand-telegram", slack = "brand-slack", discord = "brand-discord", email = "mail", whatsapp = "brand-whatsapp", teams = "brand-teams", signal = "message" }

function M.view(ctx)
	local data = ctx.data
	if data.available == false then
		return { ui2.unavailable(data) }
	end
	local servers = {}
	for i, server in ipairs(data.mcp or {}) do
		table.insert(servers, ui2.item("mcp-" .. i, "plug", server.name or server.id, server.url or server.command or "", {}, {}))
	end
	if #servers == 0 then
		table.insert(servers, ui2.note("No tool servers are connected."))
	end
	table.insert(servers, ui2.note(str(data.knownConnectors or 0) .. " ready-made connectors are known. Adding one needs a terminal for now: bxAgents add mcp"))

	local tiles = {}
	for _, gateway in ipairs(data.gateways or {}) do
		table.insert(tiles, ui.column({ key = "gate-" .. gateway.id, width = 168, gap = 6, align = "center", paddingV = 12, radius = 14, fill = gateway.on and "primary/0.14" or "on_surface/0.05" }, {
			ui.glyph({ name = GLYPHS[gateway.id] or "message", size = 22 }),
			ui.label({ text = NAMES[gateway.id] or gateway.id, fontSize = 12 }),
			kit.badge(gateway.on and "On" or "Off", gateway.on and "primary" or nil),
		}))
	end
	local talk = kit.grid({ items = tiles, columns = 4, gap = 8 })
	table.insert(talk, ui2.note("This shows what is set up. Turning a platform on needs its bot token and a terminal: bxAgents add gateway"))

	local extensions = {}
	for i, extension in ipairs(data.extensions or {}) do
		local name = type(extension) == "table" and (extension.name or extension.slug) or str(extension)
		table.insert(extensions, ui2.item("ext-" .. i, "puzzle", name, type(extension) == "table" and str(extension.version) or "", {}, {
			ui2.button("up-" .. i, "Update", "refresh", function()
				ctx.act("extension.update", name, {}, { timeout = 320000 })
			end),
			ctx.confirm("ext-" .. name, "Remove", "trash", function()
				ctx.act("extension.remove", name, {}, { timeout = 320000 })
			end),
		}))
	end
	if #extensions == 0 then
		table.insert(extensions, ui2.note("No extensions installed."))
	end

	return {
		ui2.group("Tool servers (MCP)", servers),
		ui2.group("Talk to Boxy from", talk),
		ui2.group("Extensions", extensions),
	}
end

return M
