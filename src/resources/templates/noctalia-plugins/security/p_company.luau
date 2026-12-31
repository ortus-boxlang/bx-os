--!nonstrict
-- Security center pages for companies: Team policy, Timeline and rules, Compliance.
--   Team policy  `security policy status`: the policy in force, its locks and where this machine drifts from it. Apply one from a file or a
--                https URL (`policy apply FILE|URL`, the plan lists every change), BxOS's recommended settings in one click (`policy defaults`),
--                export this machine's settings as a policy (`policy export --out=FILE`) and forget the policy (`policy clear`).
--   Timeline     `security timeline --count=50` (newest first) and `security rules`: which events also become a notification (`rules on|off NAME`).
--   Compliance   `security baseline`: the checks, the company security agents found (Defender, CrowdStrike, SentinelOne, Wazuh, osquery) and the
--                policy; Export report writes `security report --out=FILE` (JSON for an auditor).

local kit = require("./kit.luau")
local S = require("./sec.luau")

local M = {}
local str = S.str

local function reload(...)
	local keys = { ... }
	return function()
		for _, k in ipairs(keys) do
			S.stale(k)
		end
		S.stale("overview")
		S.go(S.page)
	end
end

local function home(name)
	return noctalia.expandPath("~/" .. name)
end

local function today()
	return os.date("%Y-%m-%d")
end

-- ---- Team policy ----

local source = ""

M.policy = {
	load = function(force)
		S.load("policy", { "security", "policy", "status" }, force and 0 or 20000)
	end,
	view = function()
		local out = { S.title("Team policy", "One file sets the firewall, SSH, App guard, screen lock, agents and blocked countries on every machine of a team, and can lock them.") }
		local wait = S.waiting("policy", "the policy")
		if wait then
			table.insert(out, wait)
			return out
		end
		local d = S.get("policy")
		if d.active == true then
			local locked = S.list(d.locked)
			table.insert(out, S.row("pol-now", "building", str(d.name), "from " .. str(d.source) .. (str(d.applied_at) ~= "" and (", applied " .. str(d.applied_at)) or ""), { S.badge(#locked > 0 and ("Locks " .. table.concat(locked, ", ")) or "Nothing locked", #locked > 0 and "tertiary" or nil) }, "primary"))
			local drift = S.list(d.drift)
			if #drift > 0 then
				table.insert(out, S.section("Differs from the policy", S.badge(tostring(#drift), "error")))
				for i, x in ipairs(drift) do
					table.insert(out, S.kv(str(x.key), str(x.have) .. " -> " .. str(x.want), "error"))
				end
				table.insert(out, ui.row({}, { S.button("pol-reapply", "Apply it again", "refresh", function()
					S.ask("Apply " .. str(d.name) .. " again", { "security", "policy", "apply", str(d.source) }, reload("policy"))
				end, "primary", str(d.source) ~= "") }))
			else
				table.insert(out, ui.label({ text = "This machine follows the policy.", fontSize = 11, color = "primary" }))
			end
		else
			table.insert(out, S.row("pol-none", "building", "No team policy", "Apply one from your company, or use the recommended settings.", {}))
		end
		table.insert(out, S.section("Recommended settings"))
		table.insert(out, S.row("pol-def", "shield-check", "Turn on everything BxOS recommends", "Firewall on, public zone for new networks, SSH server off, App guard asks, screen locks within 5 minutes. Nothing is locked.", {
			S.button("pol-defaults", "Turn on", "check", function()
				S.ask("Apply the recommended settings", { "security", "policy", "defaults" }, reload("policy"))
			end, "primary"),
		}, "primary"))
		table.insert(out, S.section("Import"))
		table.insert(out, ui.row({ gap = 6, align = "center" }, {
			ui.input({ key = "pol-src", placeholder = "A policy file or an https URL", controlSize = "sm", flexGrow = 1, onChange = function(v)
				source = v or ""
			end }),
			S.button("pol-apply", "Apply", "download", function()
				local src = noctalia.string.trim(source)
				if src == "" then
					S.note = { text = "Type a file path or an https URL first.", tone = "error" }
					S.render()
					return
				end
				if string.sub(src, 1, 1) == "~" then
					src = noctalia.expandPath(src)
				end
				S.ask("Apply the team policy " .. src, { "security", "policy", "apply", src }, reload("policy"))
			end, "primary"),
		}))
		table.insert(out, S.section("Export"))
		local file = home("bxos-policy.json")
		table.insert(out, S.row("pol-exp", "upload", "Export this machine as a policy", "Writes " .. file .. " to share with your team.", {
			S.button("pol-export", "Export", "file-export", function()
				S.act({ "security", "policy", "export", "--out=" .. file }, "Exporting", function(ok)
					if ok then
						S.note = { text = "Saved " .. file, tone = "primary" }
					end
				end)
			end),
		}))
		if d.active == true then
			table.insert(out, S.row("pol-clr", "trash", "Forget the policy", "Its locks go away; the settings stay as they are.", {
				S.button("pol-clear", "Forget", "trash", function()
					S.ask("Forget the team policy", { "security", "policy", "clear" }, reload("policy"))
				end),
			}))
		end
		return out
	end,
}

-- ---- Timeline and rules ----

M.timeline = {
	load = function(force)
		S.load("timeline", { "security", "timeline", "--count=50" }, force and 0 or 15000)
		S.load("rules", { "security", "rules" }, force and 0 or 60000)
	end,
	view = function()
		local out = { S.title("Timeline and rules", "What happened, newest first. Rules decide which events also become a notification.") }
		table.insert(out, S.section("Rules"))
		local r = S.get("rules")
		for i, rule in ipairs(r and S.list(r.rules) or {}) do
			local name = str(rule.name)
			table.insert(out, S.row("rule-" .. i, "bell", str(rule.title), name .. (rule.default == true and "" or ", off by default"), {
				kit.toggle({ key = "rule-t-" .. name, checked = rule.on == true, enabled = S.plan == nil, onChange = function(v)
					local want = S.truthy(v)
					S.ask((want and "Turn on" or "Turn off") .. " the rule " .. name, { "security", "rules", want and "on" or "off", name }, reload("rules"))
				end }),
			}))
		end
		table.insert(out, S.section("Timeline"))
		local wait = S.waiting("timeline", "the timeline")
		if wait then
			table.insert(out, wait)
			return out
		end
		local events = S.list(S.get("timeline").events)
		if #events == 0 then
			table.insert(out, ui.label({ text = "Nothing yet. Firewall, App guard, scans and policies write here.", fontSize = 11, color = "on_surface_variant" }))
		end
		for i, e in ipairs(events) do
			table.insert(out, S.row("ev-" .. i, "point", str(e.text), str(e.at) .. " · " .. str(e.source) .. " · " .. str(e.kind), {}))
		end
		return out
	end,
}

-- ---- Compliance ----

M.compliance = {
	load = function(force)
		S.load("baseline", { "security", "baseline" }, force and 0 or 30000)
	end,
	view = function()
		local out = { S.title("Compliance", "The baseline an auditor asks for: the checks, the company agents on this machine and the policy.") }
		local wait = S.waiting("baseline", "the baseline")
		if wait then
			table.insert(out, wait)
			return out
		end
		local d = S.get("baseline")
		local file = home("bxos-security-report-" .. today() .. ".json")
		table.insert(out, S.row("bl-score", "briefcase", "Score " .. tostring(S.num(d.score)) .. " of 100", str(d.policy) ~= "" and ("Policy: " .. str(d.policy)) or "No team policy", {
			S.button("bl-report", "Export report", "file-export", function()
				S.act({ "security", "report", "--out=" .. file }, "Writing the report", function(ok)
					if ok then
						S.note = { text = "Saved " .. file, tone = "primary" }
					end
				end, 180000)
			end, "primary"),
		}, "primary"))
		table.insert(out, S.section("Checks"))
		for i, c in ipairs(S.list(d.checks)) do
			table.insert(out, S.row("bl-c-" .. i, c.ok == true and "circle-check" or "alert-circle", str(c.title), str(c.detail), { S.badge(c.ok == true and "Pass" or "Fail", c.ok == true and "primary" or "error") }, c.ok == true and "primary" or "error"))
		end
		table.insert(out, S.section("Company security agents"))
		local found = 0
		for i, a in ipairs(S.list(d.agents)) do
			if a.installed == true then
				found += 1
				table.insert(out, S.row("bl-a-" .. i, "shield", str(a.name), nil, { S.state(a.running == true, "Running", "Stopped", "error") }, "primary"))
			end
		end
		if found == 0 then
			table.insert(out, ui.label({ text = "None found (Microsoft Defender, CrowdStrike, SentinelOne, Wazuh, osquery).", fontSize = 11, color = "on_surface_variant", maxLines = 2 }))
		end
		return out
	end,
}

return M
