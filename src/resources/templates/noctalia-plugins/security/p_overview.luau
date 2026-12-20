--!nonstrict
-- Security center pages: Overview and Boxy.
--   Overview (`security overview --json`, small by design): the score in a ring, the profile in use, the checks that failed with a Fix button
--   (a fix that is a change shows its plan first; a fix that is a page opens it), and a tile per area that opens its page. When Boxy is set up
--   a card offers to ask it; without Boxy nothing of it shows.
--   Boxy (only when Boxy is set up): ask about your security (`ai agents ask TEXT --json`, the same thread until you start a new one), a tool
--   Boxy wants to run shows Approve and Reject (`ai agents approve|reject THREAD --json`), what Boxy noticed (`security timeline --count=5`),
--   and what Boxy may do (read always, changes after your OK, never the firewall, App guard, encryption or a policy).

local bxos = require("./bxos.luau")
local S = require("./sec.luau")

local M = {}
local str = S.str

-- the page a check's fix opens when the fix is not a change to confirm
local CHECK_PAGE = { firewall = "firewall", disk = "disk", vulns = "vulns", ssh = "signin", guard = "guard", secrets = "malware", sudo = "signin", updates = "vulns" }

local function scoreTone(score)
	if score >= 80 then
		return "primary"
	elseif score >= 50 then
		return "tertiary"
	end
	return "error"
end

local function ring(score)
	local tone = scoreTone(score)
	return ui.column({ width = 112, height = 112, radius = 56, border = tone, borderWidth = 10, fill = tone .. "/0.08", align = "center", justify = "center" }, {
		ui.label({ text = tostring(score), fontSize = 32, fontWeight = "bold", color = tone }),
		ui.label({ text = "OF 100", fontSize = 9, fontWeight = "bold", color = "on_surface_variant" }),
	})
end

-- What the Fix button of a check does.
local function fix(check)
	local line = str(check.fix)
	local words = S.words(line)
	if string.find(line, "--yes", 1, true) then
		S.ask(str(check.title), words, function()
			S.stale("overview")
			S.load("overview", { "security", "overview" }, 0)
		end)
		return
	end
	local page = CHECK_PAGE[str(check.id)]
	if str(check.id) == "updates" and #words > 0 then
		S.terminal(words)
		return
	end
	if page ~= nil then
		S.go(page)
	elseif #words > 0 then
		S.terminal(words)
	end
end

local function checkRow(c, i)
	local ok = c.ok == true
	local trailing = {}
	if not ok and (str(c.fix) ~= "" or CHECK_PAGE[str(c.id)] ~= nil) then
		table.insert(trailing, S.button("fix-" .. i, "Fix", "tool", function()
			fix(c)
		end, "tonal"))
	end
	table.insert(trailing, S.badge(ok and "OK" or ("-" .. tostring(S.num(c.weight))), ok and "primary" or "error"))
	return S.row("check-" .. str(c.id), ok and "circle-check" or "alert-circle", str(c.title), str(c.detail), trailing, ok and "primary" or "error")
end

-- One tile: a glyph, a name, a line, a state word; a click opens its page.
local function tile(key, page, glyph, name, line, good, word)
	return ui.column({ key = "tile-" .. key, flexGrow = 1, gap = 4, paddingH = 12, paddingV = 10, radius = 14, fill = "on_surface/0.06", onClick = function()
		S.go(page)
	end }, {
		ui.row({ gap = 8, align = "center" }, {
			ui.glyph({ name = glyph, size = 16, color = good and "primary" or "tertiary" }),
			ui.label({ text = name, fontSize = 13, fontWeight = "bold", flexGrow = 1, maxLines = 1 }),
		}),
		ui.label({ text = line, fontSize = 10, color = "on_surface_variant", maxLines = 2 }),
		ui.label({ text = word, fontSize = 11, fontWeight = "bold", color = good and "primary" or "tertiary" }),
	})
end

local function tiles(t)
	local fw = t.firewall or {}
	local gd = t.guard or {}
	local dk = t.disk or {}
	local vu = t.vulns or {}
	local sc = t.scan or {}
	local si = t.signin or {}
	local se = t.secrets or {}
	local pr = t.privacy or {}
	local scanned, found = 0, 0
	for _, a in pairs(type(sc.areas) == "table" and sc.areas or {}) do
		scanned += 1
		if str(a.status) == "found" then
			found += 1
		end
	end
	local strong = si.passwordless_sudo ~= true and si.ssh_server ~= true
	local items = {
		tile("fw", "firewall", "flame", "Firewall", fw.installed == true and ("firewalld, zone " .. (str(fw.default_zone) ~= "" and str(fw.default_zone) or "none")) or "firewalld is not installed", fw.running == true, fw.running == true and "On" or "Off"),
		tile("guard", "guard", "eye-check", "App guard", gd.installed == true and ("OpenSnitch, " .. (str(gd.mode) ~= "" and str(gd.mode) or "no mode")) or "OpenSnitch is not installed", gd.running == true, gd.running == true and "On" or "Off"),
		tile("disk", "disk", "lock", "Disk encryption", dk.encrypted == true and ("LUKS" .. str(dk.luks_version)) or "The disk is not encrypted", dk.encrypted == true, dk.encrypted == true and "Encrypted" or "Not encrypted"),
		tile("vulns", "vulns", "package", "Vulnerabilities", vu.checked == true and (tostring(S.num(vu.count)) .. " packages with known issues") or "Not checked yet", vu.checked == true and S.num(vu.fixable) == 0, vu.checked ~= true and "Check" or (S.num(vu.fixable) > 0 and "Update now" or "Clean")),
		tile("scan", "malware", "bug", "Malware scan", scanned > 0 and (tostring(scanned) .. " areas scanned") or "No scan yet", scanned > 0 and found == 0, found > 0 and "Found" or (scanned > 0 and "Clean" or "Scan")),
		tile("signin", "signin", "fingerprint", "Sign-in", (si.fingerprint_sudo == true and "Fingerprint for sudo. " or "") .. (si.passwordless_sudo == true and "Passwordless sudo is on." or "sudo asks for a password."), strong, strong and "Strong" or "Weak"),
		tile("secrets", "secrets", "key", "Secrets", tostring(S.num(se.vault_keys)) .. " keys in the Vault" .. (se.scanned == true and (", " .. tostring(S.num(se.leaked)) .. " leaked") or ""), S.num(se.leaked) == 0, S.num(se.leaked) > 0 and "Leaked" or "Clean"),
		tile("privacy", "privacy", "eye-off", "Privacy", "DNS " .. (str(pr.dns) ~= "" and str(pr.dns) or "default") .. ", Wi-Fi MAC " .. str(pr.mac), str(pr.mac) == "random" or str(pr.dns) ~= "", str(pr.mac) == "random" and "On" or "Default"),
	}
	local rows = {}
	for i = 1, #items, 2 do
		table.insert(rows, ui.row({ gap = 8 }, { items[i], items[i + 1] or ui.spacer({ flexGrow = 1 }) }))
	end
	return ui.column({ gap = 8 }, rows)
end

local function boxyCard(score)
	return ui.row({ key = "ov-boxy", gap = 10, align = "center", paddingH = 14, paddingV = 10, radius = 14, fill = "tertiary/0.12", onClick = function()
		S.go("boxy")
	end }, {
		ui.glyph({ name = "sparkles", size = 20, color = "tertiary" }),
		ui.column({ gap = 1, flexGrow = 1 }, {
			ui.label({ text = "Ask Boxy", fontSize = 13, fontWeight = "bold" }),
			ui.label({ text = "Why is my score " .. tostring(score) .. "? What is open to my network? Boxy explains and asks before it changes anything.", fontSize = 10, color = "on_surface_variant", maxLines = 2 }),
		}),
		ui.glyph({ name = "chevron-right", size = 16, color = "on_surface_variant" }),
	})
end

M.overview = {
	load = function(force)
		S.load("overview", { "security", "overview" }, force and 0 or 20000)
	end,
	view = function()
		local wait = S.waiting("overview", "the checks")
		if wait then
			return { wait }
		end
		local d = S.get("overview")
		local score = S.num(d.score)
		local failed = {}
		local passed = 0
		for i, c in ipairs(S.list(d.checks)) do
			if c.ok == true then
				passed += 1
			else
				table.insert(failed, checkRow(c, i))
			end
		end
		local headline = score >= 80 and "You're protected" or (score >= 50 and "A few things to fix" or "Your computer needs attention")
		local out = {
			ui.row({ gap = 16, align = "center" }, {
				ring(score),
				ui.column({ gap = 4, flexGrow = 1 }, {
					ui.label({ text = headline, fontSize = 20, fontWeight = "bold" }),
					ui.label({ text = "Score " .. tostring(score) .. " of 100 from the checks below. " .. tostring(passed) .. " of " .. tostring(#S.list(d.checks)) .. " pass.", fontSize = 11, color = "on_surface_variant", maxLines = 2 }),
					ui.label({ text = str(d.profile) ~= "" and ("Profile: " .. str(d.profile)) or "No profile in use. Pick one on Profiles.", fontSize = 11, color = "on_surface_variant", maxLines = 1 }),
				}),
			}),
		}
		if S.boxy then
			table.insert(out, boxyCard(score))
		end
		if #failed > 0 then
			table.insert(out, S.section("To fix"))
			for _, r in ipairs(failed) do
				table.insert(out, r)
			end
		end
		table.insert(out, S.section("Areas"))
		table.insert(out, tiles(type(d.tiles) == "table" and d.tiles or {}))
		return out
	end,
}

-- ---- Boxy ----

local chat = { messages = {}, thread = nil, pending = {}, busy = false, err = nil, draft = "", key = 0 }

local function applyAnswer(res)
	if type(res.thread) == "string" and res.thread ~= "" then
		chat.thread = res.thread
	end
	if str(res.answer) ~= "" then
		table.insert(chat.messages, { role = "boxy", text = str(res.answer) })
	end
	chat.pending = type(res.pending) == "table" and res.pending or {}
end

local function send(text)
	text = noctalia.string.trim(text or "")
	if text == "" or chat.busy then
		return
	end
	table.insert(chat.messages, { role = "user", text = text })
	chat.draft = ""
	chat.key += 1
	chat.busy = true
	chat.err = nil
	chat.pending = {}
	S.render()
	local args = { "ai", "agents", "ask", "About my computer's security (the Security center): " .. text }
	if chat.thread ~= nil then
		args = { "ai", "agents", "ask", text, "--thread=" .. chat.thread }
	end
	table.insert(args, "--json")
	bxos.json(args, function(res, err)
		chat.busy = false
		if err ~= nil then
			chat.err = err == "bxos timed out" and "Boxy did not answer within two minutes. The model may still be loading; try again." or err
		else
			applyAnswer(res)
		end
		S.render()
	end, 120000)
end

local function decide(decision)
	if chat.thread == nil or chat.busy then
		return
	end
	chat.busy = true
	chat.err = nil
	S.render()
	bxos.json({ "ai", "agents", decision, chat.thread, "--json" }, function(res, err)
		chat.busy = false
		if err ~= nil then
			chat.err = err
		else
			table.insert(chat.messages, { role = "note", text = decision == "reject" and "Rejected." or "Approved." })
			applyAnswer(res)
			S.stale("overview")
		end
		S.render()
	end, 900000)
end

local function bubble(m, i)
	local mine = m.role == "user"
	return ui.row({ key = "msg-" .. i, justify = mine and "end" or "start" }, {
		ui.column({ paddingH = 12, paddingV = 8, radius = 12, fill = mine and "on_surface/0.08" or (m.role == "note" and "on_surface/0.04" or "tertiary/0.14") }, {
			ui.label({ text = m.text, fontSize = 12, maxLines = 30, color = m.role == "note" and "on_surface_variant" or "on_surface" }),
		}),
	})
end

local function mayRow(key, glyph, title, sub, word, tone)
	return S.row(key, glyph, title, sub, { S.badge(word, tone) }, tone)
end

M.boxy = {
	load = function(force)
		S.load("timeline5", { "security", "timeline", "--count=5" }, force and 0 or 30000)
	end,
	view = function()
		local d = S.get("overview") or {}
		local out = { S.title("Boxy", "Your security assistant. Boxy explains and suggests. It changes nothing without your OK.") }
		local convo = {}
		if #chat.messages == 0 then
			table.insert(convo, ui.label({ text = "Ask something, or pick a question:", fontSize = 11, color = "on_surface_variant" }))
			local qs = { "Why is my score " .. tostring(S.num(d.score)) .. "?", "What is open to my network?", "Do my packages have known security issues?" }
			for i, q in ipairs(qs) do
				table.insert(convo, S.button("q-" .. i, q, "sparkles", function()
					send(q)
				end, "ghost"))
			end
		end
		for i, m in ipairs(chat.messages) do
			table.insert(convo, bubble(m, i))
		end
		for i, a in ipairs(chat.pending) do
			table.insert(convo, ui.column({ key = "pend-" .. i, gap = 6, paddingH = 12, paddingV = 10, radius = 12, fill = "tertiary/0.14" }, {
				ui.label({ text = "Boxy wants to run " .. str(type(a) == "table" and a.tool or a), fontSize = 12, fontWeight = "semibold", maxLines = 2 }),
				ui.row({ gap = 8 }, {
					S.pill("approve-" .. i, "check", "Do it", function()
						decide("approve")
					end, "primary"),
					S.pill("reject-" .. i, "x", "Not now", function()
						decide("reject")
					end),
				}),
			}))
		end
		if chat.busy then
			table.insert(convo, ui.label({ text = "Boxy is thinking...", fontSize = 11, color = "tertiary" }))
		end
		if chat.err ~= nil then
			table.insert(convo, ui.label({ text = chat.err, fontSize = 11, color = "error", maxLines = 4 }))
		end
		table.insert(convo, ui.row({ gap = 6, align = "center" }, {
			ui.input({ key = "boxy-ask-" .. chat.key, placeholder = "Ask about your security...", controlSize = "sm", flexGrow = 1, onChange = function(v)
				chat.draft = v or ""
			end, onSubmit = function()
				send(chat.draft)
			end }),
			S.button("boxy-send", nil, "send", function()
				send(chat.draft)
			end, "primary", not chat.busy),
			S.button("boxy-new", nil, "plus", function()
				chat.messages = {}
				chat.thread = nil
				chat.pending = {}
				chat.err = nil
				S.render()
			end, "ghost"),
		}))
		table.insert(out, S.card("boxy-chat", convo))

		table.insert(out, S.section("Boxy noticed"))
		local tl = S.get("timeline5")
		local events = tl and S.list(tl.events) or {}
		if #events == 0 then
			table.insert(out, ui.label({ text = tl == nil and "Reading..." or "Nothing new. Events from the firewall, scans and policies show here.", fontSize = 11, color = "on_surface_variant" }))
		end
		for i, e in ipairs(events) do
			table.insert(out, S.row("noticed-" .. i, "point", str(e.text), str(e.at) .. "  " .. str(e.source), { S.button("noticed-ask-" .. i, "Ask", "sparkles", function()
				send("Explain this event and whether I should act: " .. str(e.text))
			end, "ghost") }))
		end

		table.insert(out, S.section("What Boxy may do"))
		table.insert(out, mayRow("may-look", "eye", "Look", "Overview, timeline, exposure and vulnerabilities.", "Always", "primary"))
		table.insert(out, mayRow("may-change", "hand-click", "Change things", "Switch a profile, make a port private, start a scan.", "Asks you", "tertiary"))
		table.insert(out, mayRow("may-never", "ban", "Never", "Turn off the firewall, App guard, encryption or a team policy.", "Locked", "error"))
		return out
	end,
}

return M
