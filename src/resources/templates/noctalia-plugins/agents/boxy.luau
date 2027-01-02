--!nonstrict
-- The Boxy tab of the Agents panel: your default BoxLang agent (Boxy unless you picked another).
--   the agent: running or not, Start or Stop (`bxos ai agents start|stop NAME`), Chat in a terminal (`bxos ai agents chat`) and
--   its web page (`bxos ai agents open`)
--   Ask: one question, the answer below (`bxos ai agents ask TEXT --json`); when the agent wants to change something it waits,
--   and Approve or Reject answers it (`bxos ai agents approve|reject THREAD --json`); everything that waits shows here, also
--   what was asked by voice or in the Boxy panel (approvals.luau reads `bxos ai agents pending`)
--   new skills it saved for itself, not reviewed yet, with Review (`bxos ai agents skills` in a terminal)
--   no agent yet: Make Boxy (`bxos ai agents setup --yes`)
-- Data: `bxos ai agents --json`. Colors are palette roles only, so the tab follows the active theme.

local bxos = require("./bxos.luau")
local kit = require("./kit.luau")
local approvals = require("./approvals.luau")

local M = {}

local data = nil
local look = nil -- `bxos boxy --json`: { name, state, image, outfit, voice = { enabled } }
local errorText = nil
local busy = nil -- "ask", "decide", "service", "make"
local question = ""
local reply = nil -- { text, failed = true when the text is an error }
local notes = {} -- what happened to requests that waited

local str = kit.str

local function shq(s)
	return "'" .. string.gsub(str(s), "'", "'\\''") .. "'"
end

-- The default agent's row, or nil.
local function agent()
	if data == nil or type(data.agents) ~= "table" then
		return nil
	end
	for _, a in ipairs(data.agents) do
		if type(a) == "table" and a.default == true then
			return a
		end
	end
	return nil
end

function M.fetch(render)
	bxos.json({ "ai", "agents", "--json" }, function(result, err)
		if err ~= nil then
			errorText = err
		else
			data = result
			errorText = nil
		end
		render()
	end, 30000)
	M.fetchLook(render)
	M.fetchApprovals(render)
end

function M.fetchApprovals(render)
	approvals.refresh(function(changes)
		if #changes > 0 then
			notes = changes
		end
		render()
	end)
end

local lastLookMs = 0

-- How Boxy looks and what it is doing now (`bxos boxy --json`); renders only when the picture or the state changed. The tab works without it.
function M.fetchLook(render)
	bxos.json({ "boxy", "--json" }, function(result, err)
		if err == nil and type(result) == "table" then
			local changed = look == nil or str(look.state) ~= str(result.state) or str(look.image) ~= str(result.image)
			look = result
			if changed then
				render()
			end
		end
	end, 30000)
end

-- Called once a second while the panel is open: follows Boxy's state (the hold-to-talk key changes it from outside) and turns the swirl.
function M.tick(render)
	local now = noctalia.nowMs()
	if now - lastLookMs >= 3000 then
		lastLookMs = now
		M.fetchLook(render)
		M.fetchApprovals(render)
	end
	if look ~= nil and type(look.frames) == "table" and #look.frames > 1 then
		render()
	end
end

-- The picture to draw: the one for the state, or the frame of the turning swirl for this moment.
local function picture()
	if look == nil then
		return ""
	end
	if type(look.frames) == "table" and #look.frames > 1 then
		return str(look.frames[(math.floor(noctalia.nowMs() / 700) % #look.frames) + 1])
	end
	return str(look.image)
end

-- Boxy's picture for what it is doing (the antenna swirl turns while it works), with a Talk button (hold-to-talk by key is Super+Comma): `bxos boxy listen toggle`.
local function portrait(render)
	if look == nil or picture() == "" then
		return ui.spacer({})
	end
	local listening = str(look.state) == "listening"
	return ui.row({ align = "center", gap = 10 }, {
		ui.image({ key = "boxy-img", path = picture(), fit = "contain", height = 72, width = 72 }),
		ui.column({ flexGrow = 1, gap = 2 }, {
			ui.label({ text = str(look.name) .. " is " .. str(look.state), fontSize = 12, fontWeight = "semibold", maxLines = 1 }),
			ui.label({ text = "Hold Super+Comma to talk", fontSize = 10, color = "on_surface_variant", maxLines = 1 }),
		}),
		ui.button({ key = "talk", glyph = listening and "player-stop" or "microphone", text = listening and "Send" or "Talk", variant = listening and "secondary" or "ghost", controlSize = "sm", tooltip = "Talk to Boxy (needs Voxtype)", onClick = function()
			bxos.run({ "boxy", "listen", "toggle" }, function(ok, msg)
				if not ok then
					errorText = msg
				end
				M.fetch(render)
			end, 120000)
		end }),
	})
end

function M.ask(render)
	if busy ~= nil or question == "" then
		return
	end
	busy = "ask"
	reply = nil
	notes = {}
	local thread = string.format("bxos-%x-%06x", math.floor(noctalia.nowMs()), math.random(0, 0xffffff))
	approvals.hold(thread, true)
	render()
	approvals.call({ "ai", "agents", "ask", question, "--thread=" .. thread, "--json" }, function(result, ok, why)
		busy = nil
		approvals.hold(thread, false)
		if ok then
			reply = { text = str(result.answer) }
			approvals.put(result.agent, thread, result.pending, result.id)
		else
			reply = { text = why, failed = true }
		end
		M.fetchApprovals(render)
		render()
	end, 600000)
end

local function decide(render, card, verb)
	if busy ~= nil then
		return
	end
	busy = "decide"
	notes = {}
	render()
	approvals.decide(card, verb, function(result)
		busy = nil
		local note, failure = approvals.outcome(verb, result)
		if failure ~= nil then
			reply = { text = (note ~= nil and (note .. " ") or "") .. failure, failed = true }
		else
			reply = { text = result.answer ~= "" and result.answer or note }
		end
		M.fetchApprovals(render)
		render()
	end)
end

local function header(a, render)
	local running = a.running == true
	return ui.row({ align = "center", gap = 8 }, {
		ui.glyph({ name = running and "circle-filled" or "circle", size = 12, color = running and "primary" or "on_surface_variant" }),
		ui.column({ flexGrow = 1, gap = 1 }, {
			ui.label({ text = str(a.name), fontSize = 14, fontWeight = "semibold", maxLines = 1 }),
			ui.label({ text = running and str(a.url) or "stopped", fontSize = 10, color = "on_surface_variant", maxLines = 1 }),
		}),
		ui.button({ key = "svc", text = busy == "service" and "…" or (running and "Stop" or "Start"), glyph = running and "player-stop" or "player-play", variant = "ghost", controlSize = "sm", onClick = function()
			busy = "service"
			render()
			bxos.run({ "ai", "agents", running and "stop" or "start", str(a.name) }, function(ok, msg)
				busy = nil
				if not ok then
					errorText = msg
				end
				M.fetch(render)
			end, 120000)
		end }),
	})
end

-- Past chats and logs are bx-agents' own: its chat in a terminal (`bxos ai agents chat`), its web page (`bxos ai agents open`) and
-- its log viewer (`bxos ai agents NAME logs --ui`). BxOS keeps no copy of your conversations.
local function links(a)
	local running = a.running == true
	return ui.row({ align = "center", gap = 6 }, {
		ui.button({ key = "chat", text = "Chat", glyph = "message-chatbot", variant = "ghost", controlSize = "sm", tooltip = "Chat in a terminal, with your past chats (Super+Period)", onClick = function()
			noctalia.runInTerminal(shq(bxos.command()) .. " ai agents chat")
			panel.close()
		end }),
		running and ui.button({ key = "web", text = "Web", glyph = "world", variant = "ghost", controlSize = "sm", tooltip = "bx-agents' web page: past chats, files, skills (Super+Shift+Period)", onClick = function()
			bxos.run({ "ai", "agents", "open" }, function() end, 10000)
		end }) or ui.spacer({}),
		ui.button({ key = "settings", text = "Settings", glyph = "settings", variant = "ghost", controlSize = "sm", tooltip = "Boxy settings: look, voice, model, tools and more", onClick = function()
			noctalia.togglePanel("bxos/boxy-settings:panel")
		end }),
		ui.button({ key = "logs", text = "Logs", glyph = "file-text", variant = "ghost", controlSize = "sm", tooltip = "bx-agents' log viewer", onClick = function()
			noctalia.runInTerminal(shq(bxos.command()) .. " ai agents " .. shq(str(a.name)) .. " logs --ui")
			panel.close()
		end }),
	})
end

local function askBox(a, render)
	local children = {
		ui.row({ align = "center", gap = 6 }, {
			ui.input({ key = "ask", placeholder = "Ask " .. str(a.name), controlSize = "sm", flexGrow = 1, onChange = function(text)
				question = str(text)
			end, onSubmit = function()
				M.ask(render)
			end }),
			ui.button({ key = "ask-go", glyph = busy == "ask" and "loader" or "send", variant = "ghost", controlSize = "sm", tooltip = "Ask", onClick = function()
				M.ask(render)
			end }),
		}),
	}
	if reply ~= nil and reply.text ~= "" then
		table.insert(children, ui.label({ text = reply.text, fontSize = 12, color = reply.failed and "error" or "on_surface", maxLines = 14 }))
	end
	for _, note in ipairs(notes) do
		table.insert(children, ui.label({ text = note, fontSize = 11, color = "on_surface_variant", maxLines = 4 }))
	end
	for _, card in ipairs(approvals.cards()) do
		for i, p in ipairs(card.calls) do
			local args = ""
			if type(p.args) == "table" and next(p.args) ~= nil then
				local ok, enc = pcall(function()
					return noctalia.json.encode(p.args)
				end)
				args = ok and (" " .. str(enc)) or ""
			end
			table.insert(children, ui.label({ key = "want-" .. card.thread .. i, text = card.agent .. " wants to: " .. str(p.tool) .. args, fontSize = 11, fontWeight = "semibold", color = "primary", maxLines = 4 }))
		end
		table.insert(children, ui.row({ key = "decide-" .. card.thread, align = "center", gap = 6 }, {
			ui.button({ key = "approve-" .. card.thread, text = busy == "decide" and "…" or "Approve", glyph = "check", variant = "secondary", controlSize = "sm", onClick = function()
				decide(render, card, "approve")
			end }),
			ui.button({ key = "reject-" .. card.thread, text = "Reject", glyph = "x", variant = "ghost", controlSize = "sm", onClick = function()
				decide(render, card, "reject")
			end }),
		}))
	end
	return ui.column({ gap = 6 }, children)
end

function M.view(render)
	if data == nil then
		return ui.column({ paddingV = 16, align = "center", gap = 6 }, {
			ui.glyph({ name = errorText ~= nil and "alert-triangle" or "loader", size = 20, color = errorText ~= nil and "error" or "on_surface_variant" }),
			ui.label({ text = errorText or "Loading…", fontSize = 12, color = "on_surface_variant", textAlign = "center", maxLines = 4 }),
		})
	end
	local a = agent()
	if a == nil then
		return ui.column({ paddingV = 16, align = "center", gap = 8 }, {
			portrait(render),
			ui.glyph({ name = "message-chatbot", size = 24, color = "on_surface_variant" }),
			ui.label({ text = "Boxy, your desktop assistant, is not set up yet", fontSize = 12, textAlign = "center", maxLines = 3 }),
			ui.button({ key = "make", text = busy == "make" and "…" or "Make Boxy", glyph = "sparkles", variant = "secondary", controlSize = "sm", onClick = function()
				busy = "make"
				render()
				bxos.run({ "ai", "agents", "setup", "--yes" }, function(ok, msg)
					busy = nil
					if not ok then
						errorText = msg
					end
					M.fetch(render)
				end, 900000)
			end }),
		})
	end
	local children = { header(a, render), portrait(render), links(a), ui.separator({}) }
	if a.running == true then
		table.insert(children, askBox(a, render))
	else
		table.insert(children, ui.label({ text = "Start " .. str(a.name) .. " to ask it something here.", fontSize = 11, color = "on_surface_variant", maxLines = 2 }))
	end
	local fresh = tonumber(a.unreviewed) or 0
	if fresh > 0 then
		table.insert(children, ui.separator({}))
		table.insert(children, ui.row({ align = "center", gap = 8 }, {
			ui.glyph({ name = "bulb", size = 14, color = "primary" }),
			ui.label({ text = str(fresh) .. (fresh == 1 and " new skill" or " new skills") .. " to review", fontSize = 11, flexGrow = 1 }),
			ui.button({ key = "review", text = "Review", variant = "ghost", controlSize = "sm", onClick = function()
				noctalia.runInTerminal(shq(bxos.command()) .. " ai agents skills")
				panel.close()
			end }),
		}))
	end
	if errorText ~= nil then
		table.insert(children, ui.label({ text = errorText, fontSize = 10, color = "error", maxLines = 2 }))
	end
	return ui.scroll({ flexGrow = 1, gap = 10 }, children)
end

-- The footer button: the Control Center's BoxLang agents page in a terminal.
function M.openPage()
	noctalia.runInTerminal(shq(bxos.command()) .. " tui ai-boxlang")
	panel.close()
end

return M
