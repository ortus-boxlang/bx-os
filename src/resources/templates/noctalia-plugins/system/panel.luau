--!nonstrict
-- BxOS System panel: five tabs, Updates, Backups, Tasks, BoxLang and Plugins (plugins.luau). The fingerprint reader is on the Security center's Sign-in page; Share
-- Wi-Fi, the speed test and the DNS picker and test moved to the Network panel (bxos/connect:network).
--
-- Updates (`bxos system updates --json`, every 60 s while open): the number waiting and the repo / AUR split, a banner when a restart is
--   needed (a pending kernel, systemd or glibc update, or a kernel that was already replaced), a filter (All, Repo, AUR), the package list
--   (name, old -> new, repo or aur) and "Update all". That button opens a terminal that runs `bxos update all --yes` (yay when missing, a
--   snapshot, the repository and AUR packages, then BxOS), so the snapshot that comes first and the progress are on screen. Without
--   `checkupdates` (pacman-contrib) the tab says so and offers to install it. Above it, a BxOS card (`bxos update check --json`, every 10
--   minutes while open): the running version, "Update BxOS" (`bxos update apply --yes`) when the channel has a newer build, and "Roll back"
--   (`bxos update rollback --yes`) when an update kept the previous program.
-- Backups (`bxos backup status --json`, every 60 s while open): a row per kind (config snapshots, system snapshots, files) with its last run,
--   next run, size and health; a play button on a row and "Back up now" (all rows that can) run the rows' own commands in a terminal;
--   "Open Time Machine" runs `bxos timemachine` there.
-- BoxLang (`bxos boxlang check --json`, every 10 minutes while open, since it asks ForgeBox): the BoxLang you run and the latest release
--   with "Update BoxLang" (`bxos boxlang update --yes` in a terminal), the modules with the ForgeBox version of each outdated one and
--   "Update modules" (`bxos boxlang modules update`), "Open home folder" (`bxos boxlang home --open`) and the Modules page in the Control Center.
-- Tasks (`bxos scheduler --json`, every 60 s while open): the scheduler (running or not, with Install when it is not), a card for
--   each failing task (its last output, Run again, Show in a terminal, Pause), the next five runs, and Open the task manager
--   (`bxos tui tasks`). The number of failing tasks is published with noctalia.state (taskFailures) for the bar badge.
-- The Updates count and the restart flag are published with noctalia.state for the bar widget.
-- Colors are palette roles only, so the panel follows the active theme.

local bxos = require("./bxos.luau")
local kit = require("./kit.luau")
local plugins = require("./plugins.luau")

local REFRESH_MS = 60000
local UPDATES_TIMEOUT_MS = 240000
local BACKUPS_TIMEOUT_MS = 60000
local LIST_CAP = 300

local tab = "updates"
local filter = "all"
local closeButton = true

local upd = nil -- data of `system updates --json`
local updErr = nil
local updLoading = false
local updFetchedMs = -REFRESH_MS

local bk = nil -- data of `backup status --json`
local bkErr = nil
local bkLoading = false
local bkFetchedMs = -REFRESH_MS


local pluginsFetchedMs = -REFRESH_MS -- the data itself is in plugins.luau

local tk = nil -- data of `scheduler --json`
local tkErr = nil
local tkFetchedMs = -REFRESH_MS

local bu = nil -- data of `update check --json` (BxOS itself)
local buErr = nil
local buLoading = false
local BU_REFRESH_MS = 600000
local buFetchedMs = -BU_REFRESH_MS

local bl = nil -- data of `boxlang check --json`
local blErr = nil
local blLoading = false
local BL_REFRESH_MS = 600000
local blFetchedMs = -BL_REFRESH_MS

local TYPE_GLYPH = { config = "adjustments", system = "device-desktop", data = "folders" }

local str = kit.str

local function num(v)
	return tonumber(v) or 0
end

local function list(v)
	if type(v) == "table" then
		return v
	end
	return {}
end

local render

-- ---- terminal launch ----

-- One word of a shell command line, single quoted.
local function shq(s)
	return "'" .. (string.gsub(s, "'", "'\\''")) .. "'"
end

-- The shell text that runs `bxos <args>`; the executable comes from the plugin setting and may be a path, so it is quoted too.
local function bx(args)
	local words = { shq(bxos.command()) }
	for _, a in ipairs(args) do
		table.insert(words, shq(a))
	end
	return table.concat(words, " ")
end

-- Runs shell lines one after the other in a terminal and waits for Enter, so the output can be read.
local function inTerminal(lines)
	local script = table.concat(lines, "; ") .. "; echo; printf 'Done. Press Enter to close. '; read -r _"
	noctalia.runInTerminal(script)
end

-- ---- data ----

local function fetchUpdates()
	if updLoading then
		return
	end
	updLoading = true
	updFetchedMs = noctalia.nowMs()
	bxos.json({ "system", "updates", "--json" }, function(data, err)
		updLoading = false
		if err ~= nil then
			updErr = err
		else
			upd = data
			updErr = nil
			noctalia.state.set("updates", num(data.total))
			noctalia.state.set("reboot", data.needs_reboot == true)
		end
		render()
	end, UPDATES_TIMEOUT_MS)
end

local function fetchBackups()
	if bkLoading then
		return
	end
	bkLoading = true
	bkFetchedMs = noctalia.nowMs()
	bxos.json({ "backup", "status", "--json" }, function(data, err)
		bkLoading = false
		if err ~= nil then
			bkErr = err
		else
			bk = data
			bkErr = nil
		end
		render()
	end, BACKUPS_TIMEOUT_MS)
end

local function fetchBoxlang()
	if blLoading then
		return
	end
	blLoading = true
	blFetchedMs = noctalia.nowMs()
	-- `boxlang check` exits 10 (ok false) when something is behind, and its data is still the answer, so it is read here and not with bxos.json
	local started = noctalia.runAsync({ bxos.command(), "boxlang", "check", "--json" }, function(res)
		blLoading = false
		local decoded = noctalia.json.decode(res.stdout or "")
		if res.timedOut then
			blErr = "bxos timed out"
		elseif type(decoded) == "table" and type(decoded.data) == "table" and decoded.data.boxlang ~= nil then
			bl = decoded.data
			blErr = nil
		else
			blErr = (type(decoded) == "table" and type(decoded.data) == "table" and decoded.data.error) or "could not check BoxLang"
		end
		render()
	end, 360000)
	if not started then
		blLoading = false
		blErr = "could not start " .. bxos.command()
	end
	render()
end

-- `update check` exits 10 (ok false) when BxOS can be updated, and its data is still the answer, so it is read here and not with bxos.json
local function fetchBxos()
	if buLoading then
		return
	end
	buLoading = true
	buFetchedMs = noctalia.nowMs()
	local started = noctalia.runAsync({ bxos.command(), "update", "check", "--json" }, function(res)
		buLoading = false
		local decoded = noctalia.json.decode(res.stdout or "")
		if res.timedOut then
			buErr = "bxos timed out"
		elseif type(decoded) == "table" and type(decoded.data) == "table" and decoded.data.channel ~= nil then
			bu = decoded.data
			buErr = nil
		else
			buErr = (type(decoded) == "table" and type(decoded.data) == "table" and decoded.data.error) or "could not check for a BxOS update"
		end
		render()
	end, 240000)
	if not started then
		buLoading = false
		buErr = "could not start " .. bxos.command()
	end
end

local function fetchTasks()
	tkFetchedMs = noctalia.nowMs()
	bxos.json({ "scheduler", "--json" }, function(data, err)
		if err ~= nil then
			tkErr = err
		else
			tk = data
			tkErr = nil
			noctalia.state.set("taskFailures", num(data.failing))
		end
		render()
	end, 30000)
end

local function fetchCurrent()
	if tab == "tasks" then
		fetchTasks()
		return
	end
	if tab == "plugins" then
		pluginsFetchedMs = noctalia.nowMs()
		plugins.fetch()
		return
	end
	if tab == "updates" then
		fetchUpdates()
		if noctalia.nowMs() - buFetchedMs >= BU_REFRESH_MS then
			fetchBxos()
		end
	elseif tab == "backups" then
		fetchBackups()
	else
		fetchBoxlang()
	end
end

local function fetchedFor(name)
	if name == "updates" then
		return updFetchedMs
	elseif name == "backups" then
		return bkFetchedMs
	elseif name == "tasks" then
		return tkFetchedMs
	elseif name == "plugins" then
		return pluginsFetchedMs
	end
	-- the BoxLang check asks ForgeBox, so it is refreshed every 10 minutes, not every minute
	return blFetchedMs + BL_REFRESH_MS - REFRESH_MS
end

local function selectTab(name)
	if tab == name then
		return
	end
	tab = name
	if noctalia.nowMs() - fetchedFor(name) >= REFRESH_MS then
		fetchCurrent()
	end
	render()
end

-- ---- drawing helpers ----

local function notice(glyph, color, title, sub, key)
	local texts = { ui.label({ text = title, fontSize = 13, fontWeight = "semibold", maxLines = 1 }) }
	if sub ~= nil and sub ~= "" then
		table.insert(texts, ui.label({ text = sub, fontSize = 11, color = "on_surface_variant", maxLines = 4 }))
	end
	return ui.row({ key = key, align = "center", gap = 10, paddingH = 12, paddingV = 10, radius = 12, fill = color .. "/0.14" }, {
		ui.glyph({ name = glyph, size = 20, color = color }),
		ui.column({ flexGrow = 1, gap = 2 }, texts),
	})
end

local function centered(glyph, color, text, key)
	return ui.column({ key = key, paddingV = 16, align = "center", gap = 6 }, {
		ui.glyph({ name = glyph, size = 20, color = color }),
		ui.label({ text = text, fontSize = 12, color = "on_surface_variant", textAlign = "center", maxLines = 5 }),
	})
end

local function chipButton(key, text, on, onClick)
	return ui.button({
		key = key,
		text = text,
		variant = on and "primary" or "outline",
		selected = on,
		controlSize = "sm",
		flexGrow = 1,
		onClick = onClick,
	})
end

-- ---- the Updates tab ----

local function packageRow(p, index)
	local isAur = str(p.repo) == "aur"
	return ui.column({ key = "pkg-" .. index .. "-" .. str(p.name), gap = 1, paddingH = 10, paddingV = 6, radius = 8, fill = "surface_container" }, {
		ui.row({ align = "center", gap = 6 }, {
			ui.label({ text = str(p.name), fontSize = 12, fontWeight = "semibold", maxLines = 1, flexGrow = 1 }),
			ui.label({ text = isAur and "AUR" or "repo", fontSize = 10, fontWeight = "bold", color = isAur and "tertiary" or "on_surface_variant" }),
		}),
		ui.label({ text = str(p.old) .. " -> " .. str(p.new), fontSize = 11, color = "on_surface_variant", maxLines = 1 }),
	})
end

local function rebootBanner()
	if upd.needs_reboot ~= true then
		return nil
	end
	local stale = upd.reboot_stale == true
	local reasons = {}
	for _, r in ipairs(list(upd.reboot_reasons)) do
		table.insert(reasons, str(r))
	end
	local sub = table.concat(reasons, "; ")
	if stale and sub == "" then
		sub = "The running kernel was replaced by an update."
	end
	return notice("refresh-alert", "tertiary", stale and "Restart needed" or "Restart after updating", sub, "reboot")
end

-- The BxOS card on the Updates tab: the running version, Update BxOS when the channel has a newer build, Roll back when an update kept one.
local function bxosCard(items)
	local title = "BxOS"
	local sub = "Checking for a BxOS update..."
	local glyph = "loader"
	local color = "on_surface_variant"
	if bu ~= nil then
		title = "BxOS " .. str(bu.version)
		if bu.update_available == true then
			local what = {}
			if bu.binary_available == true then
				table.insert(what, "the program")
			end
			if bu.assets_available == true then
				table.insert(what, "images and wallpapers")
			end
			sub = "New on " .. str(bu.channel) .. ": " .. str(bu.latest) .. " (" .. table.concat(what, " and ") .. ")"
			glyph = "circle-arrow-up"
			color = "secondary"
		else
			sub = "Up to date on " .. str(bu.channel)
			glyph = "circle-check"
			color = "primary"
		end
	elseif buErr ~= nil then
		sub = buErr
		glyph = "alert-triangle"
		color = "error"
	end
	local rowItems = {
		ui.glyph({ name = glyph, size = 22, color = color }),
		ui.column({ flexGrow = 1, gap = 1 }, {
			ui.label({ text = title, fontSize = 13, fontWeight = "bold" }),
			ui.label({ text = sub, fontSize = 11, color = "on_surface_variant", maxLines = 2 }),
		}),
	}
	if bu ~= nil and bu.update_available == true then
		table.insert(rowItems, ui.button({
			key = "bxos-update",
			text = "Update BxOS",
			glyph = "download",
			variant = "outline",
			controlSize = "sm",
			onClick = function()
				inTerminal({ bx({ "update", "apply", "--yes" }) })
				panel.close()
			end,
		}))
	end
	if bu ~= nil and bu.rollback_available == true then
		local prev = str(bu.previous_version)
		table.insert(rowItems, ui.button({
			key = "bxos-rollback",
			text = "Roll back",
			glyph = "arrow-back-up",
			variant = "ghost",
			controlSize = "sm",
			tooltip = prev ~= "" and ("Go back to BxOS " .. prev) or "Go back to the BxOS program the last update replaced",
			onClick = function()
				inTerminal({ bx({ "update", "rollback", "--yes" }) })
				panel.close()
			end,
		}))
	end
	table.insert(items, ui.row({ key = "bxos-card", align = "center", gap = 8 }, rowItems))
end

local function updatesBody(items)
	if upd == nil then
		if updErr ~= nil then
			table.insert(items, centered("alert-triangle", "error", updErr, "upd-error"))
			if string.find(updErr, "pacman-contrib", 1, true) ~= nil then
				table.insert(items, ui.button({
					text = "Install pacman-contrib",
					glyph = "package",
					variant = "outline",
					onClick = function()
						inTerminal({ "sudo pacman -S pacman-contrib" })
						panel.close()
					end,
				}))
			end
		else
			table.insert(items, centered("loader", "on_surface_variant", "Checking for updates... this can take a few seconds", "upd-loading"))
		end
		return
	end

	local total = num(upd.total)
	local repoCount = num(upd.repo_count)
	local aurCount = num(upd.aur_count)

	-- summary
	local sub = total == 0 and "Nothing is waiting." or (repoCount .. " repo - " .. aurCount .. " AUR")
	local last = str(upd.last_update_ago) ~= "" and ("Last upgrade " .. str(upd.last_update_ago)) or "No upgrade found in the pacman log"
	table.insert(items, ui.row({ key = "summary", align = "center", gap = 10 }, {
		ui.glyph({ name = total == 0 and "circle-check" or "package", size = 28, color = total == 0 and "primary" or "secondary" }),
		ui.column({ flexGrow = 1, gap = 1 }, {
			ui.label({ text = total == 0 and "Up to date" or (total == 1 and "1 update" or (total .. " updates")), fontSize = 16, fontWeight = "bold" }),
			ui.label({ text = sub .. "  ·  " .. last, fontSize = 11, color = "on_surface_variant", maxLines = 2 }),
		}),
	}))

	local banner = rebootBanner()
	if banner ~= nil then
		table.insert(items, banner)
	end
	if str(upd.aur_error) ~= "" then
		table.insert(items, notice("alert-triangle", "error", "The AUR check failed", str(upd.aur_error), "aur-error"))
	end
	if updErr ~= nil then
		table.insert(items, ui.label({ key = "stale-error", text = "Could not refresh: " .. updErr, fontSize = 10, color = "error", maxLines = 2 }))
	end

	if total == 0 then
		return
	end

	-- filter and list
	table.insert(items, ui.row({ key = "filter", gap = 4 }, {
		chipButton("f-all", "All " .. total, filter == "all", function()
			filter = "all"
			render()
		end),
		chipButton("f-repo", "Repo " .. repoCount, filter == "repo", function()
			filter = "repo"
			render()
		end),
		chipButton("f-aur", "AUR " .. aurCount, filter == "aur", function()
			filter = "aur"
			render()
		end),
	}))
	local rows = {}
	local shown = 0
	local hidden = 0
	for i, p in ipairs(list(upd.packages)) do
		if type(p) == "table" and (filter == "all" or str(p.repo) == filter) then
			if shown < LIST_CAP then
				shown = shown + 1
				table.insert(rows, packageRow(p, i))
			else
				hidden = hidden + 1
			end
		end
	end
	if hidden > 0 then
		table.insert(rows, ui.label({ key = "more", text = "and " .. hidden .. " more", fontSize = 11, color = "on_surface_variant" }))
	end
	if #rows == 0 then
		table.insert(rows, ui.label({ key = "none", text = "Nothing in this list.", fontSize = 11, color = "on_surface_variant" }))
	end
	table.insert(items, ui.scroll({ key = "packages", flexGrow = 1, gap = 4 }, rows))
end

local function updatesFooter(items)
	local total = upd ~= nil and num(upd.total) or 0
	local bxosNew = bu ~= nil and bu.update_available == true
	if total == 0 and not bxosNew then
		return
	end
	local snapshot = upd ~= nil and str(upd.snapshot_tool) or ""
	local note = snapshot ~= "" and ("A " .. snapshot .. " snapshot is taken first, then pacman, the AUR and BxOS. A terminal shows the progress.")
		or "No snapshot tool found (snapper or timeshift): the update runs without one. Packages first, then BxOS. A terminal shows the progress."
	table.insert(items, ui.button({
		key = "update-all",
		text = "Update all",
		glyph = "circle-arrow-up",
		variant = "primary",
		onClick = function()
			inTerminal({ bx({ "update", "all", "--yes" }) })
			panel.close()
		end,
	}))
	table.insert(items, ui.label({ key = "update-note", text = note, fontSize = 10, color = "on_surface_variant", maxLines = 3 }))
end

-- ---- the Backups tab ----

local HEALTH = {
	ok = { glyph = "circle-check", color = "primary" },
	warn = { glyph = "alert-triangle", color = "error" },
	none = { glyph = "circle-dashed", color = "on_surface_variant" },
}

local function backupRow(r, index)
	local kind = str(r.kind)
	local health = HEALTH[str(r.health)] or HEALTH.none
	local action = list(r.action)
	local when = str(r.last_ago) ~= "" and str(r.last_ago) or "never"
	local detail = "Last " .. when .. "  ·  next " .. str(r.next)
	if str(r.size_text) ~= "" then
		detail = detail .. "  ·  " .. str(r.size_text)
	end
	local texts = {
		ui.label({ text = str(r.label), fontSize = 13, fontWeight = "semibold", maxLines = 1 }),
		ui.label({ text = detail, fontSize = 11, color = "on_surface_variant", maxLines = 2 }),
	}
	if str(r.note) ~= "" then
		table.insert(texts, ui.label({ text = str(r.note), fontSize = 10, color = str(r.health) == "warn" and "error" or "on_surface_variant", maxLines = 3 }))
	end
	return ui.row({ key = "bk-" .. index .. "-" .. str(r.id), align = "center", gap = 10, paddingH = 12, paddingV = 10, radius = 12, fill = "surface_container" }, {
		ui.glyph({ name = TYPE_GLYPH[kind] or "folders", size = 20, color = "secondary" }),
		ui.column({ flexGrow = 1, gap = 2 }, texts),
		ui.glyph({ name = health.glyph, size = 18, color = health.color }),
		ui.button({
			glyph = "player-play",
			variant = "ghost",
			controlSize = "sm",
			enabled = #action > 0,
			tooltip = #action > 0 and "Back up now" or "Not set up yet",
			onClick = function()
				inTerminal({ bx(action) })
			end,
		}),
	})
end

local function backupsBody(items)
	if bk == nil then
		if bkErr ~= nil then
			table.insert(items, centered("alert-triangle", "error", bkErr, "bk-error"))
		else
			table.insert(items, centered("loader", "on_surface_variant", "Reading your backups...", "bk-loading"))
		end
		return
	end
	local rows = {}
	for i, r in ipairs(list(bk.rows)) do
		if type(r) == "table" then
			table.insert(rows, backupRow(r, i))
		end
	end
	if #rows == 0 then
		table.insert(items, centered("folders", "on_surface_variant", "No backup information", "bk-empty"))
	else
		table.insert(items, ui.column({ key = "bk-rows", gap = 8 }, rows))
	end
	if bkErr ~= nil then
		table.insert(items, ui.label({ key = "bk-stale", text = "Could not refresh: " .. bkErr, fontSize = 10, color = "error", maxLines = 2 }))
	end
end

local function backupsFooter(items)
	local lines = {}
	if bk ~= nil then
		for _, r in ipairs(list(bk.rows)) do
			local action = type(r) == "table" and list(r.action) or {}
			if #action > 0 then
				table.insert(lines, bx(action))
			end
		end
	end
	table.insert(items, ui.row({ key = "bk-actions", gap = 6 }, {
		ui.button({
			text = "Back up now",
			glyph = "device-floppy",
			variant = "primary",
			flexGrow = 1,
			enabled = #lines > 0,
			onClick = function()
				inTerminal(lines)
			end,
		}),
		ui.button({
			text = "Open Time Machine",
			glyph = "history",
			variant = "outline",
			flexGrow = 1,
			onClick = function()
				inTerminal({ bx({ "timemachine" }) })
				panel.close()
			end,
		}),
	}))
end

local function card(key, children)
	return ui.column({ key = key, gap = 8, paddingH = 12, paddingV = 10, radius = 12, fill = "on_surface/0.05" }, children)
end

-- ---- the Tasks tab ----

-- "2026-11-22T23:00:00" -> "23:00", or "Mon 09:00" when it is not today
local function whenText(iso)
	local s2 = str(iso)
	if s2 == "" then
		return "-"
	end
	local today = os.date("%Y-%m-%d")
	if s2:sub(1, 10) == today then
		return s2:sub(12, 16)
	end
	return s2:sub(6, 10) .. " " .. s2:sub(12, 16)
end

local function tasksBody(items)
	if tk == nil then
		if tkErr ~= nil then
			table.insert(items, notice("alert-triangle", "error", "Could not read the scheduler", tkErr, "tk-err"))
		else
			table.insert(items, centered("loader", "primary", "Reading the scheduler…", "tk-loading"))
		end
		return
	end
	local svc = str(tk.service)
	local tasks = list(tk.tasks)
	local up = svc == "active"
	local headRow = {
		ui.box({ width = 10, height = 10, radius = 5, fill = up and "primary" or "error" }),
		ui.column({ flexGrow = 1, gap = 1 }, {
			ui.label({ text = up and "Scheduler running" or ("Scheduler " .. svc), fontSize = 14, fontWeight = "semibold" }),
			ui.label({ text = (#tasks + #list(tk.plugin_tasks)) .. " tasks" .. (num(tk.failing) > 0 and (", " .. num(tk.failing) .. " failing") or ""), fontSize = 11, color = "on_surface_variant" }),
		}),
	}
	if svc == "not installed" then
		table.insert(headRow, ui.button({ key = "tk-install", text = "Install", glyph = "download", variant = "primary", controlSize = "sm",
			onClick = function()
				inTerminal({ bx({ "scheduler", "install", "--yes" }) })
				panel.close()
			end }))
	end
	table.insert(items, card("tk-head", { ui.row({ align = "center", gap = 10 }, headRow) }))

	for _, t in ipairs(tasks) do
		local st = str(t.last_status)
		if (st == "failed" or st == "timeout") and t.enabled ~= false then
			local name = str(t.name)
			local runs = list((t.stats or {}).trend)
			local lastOut = ""
			local stats = t.stats or {}
			if type(stats.last) == "table" then
				lastOut = str(stats.last.output)
			end
			local lastLine = lastOut:match("([^\n]+)%s*$") or ""
			table.insert(items, ui.column({ key = "fail-" .. name, gap = 8, paddingH = 12, paddingV = 10, radius = 12, fill = "error/0.10" }, {
				ui.row({ align = "center", gap = 8 }, {
					ui.glyph({ name = "alert-circle", size = 18, color = "error" }),
					ui.label({ text = name .. " " .. (st == "timeout" and "timed out" or "failed"), fontSize = 13, fontWeight = "semibold", flexGrow = 1, maxLines = 1 }),
					ui.label({ text = whenText(t.last_run), fontSize = 11, color = "on_surface_variant" }),
				}),
				ui.label({ text = lastLine ~= "" and lastLine or ("exit " .. str((stats.last or {}).exit)), fontSize = 11, color = "error", maxLines = 2 }),
				ui.row({ gap = 6 }, {
					ui.button({ text = "Run again", glyph = "player-play", variant = "primary", controlSize = "sm", onClick = function()
						inTerminal({ bx({ "scheduler", "run", name }) })
						panel.close()
					end }),
					ui.button({ text = "Show", glyph = "file-text", variant = "outline", controlSize = "sm", onClick = function()
						inTerminal({ bx({ "scheduler", "show", name }) })
						panel.close()
					end }),
					ui.button({ text = "Pause", glyph = "player-pause", variant = "outline", controlSize = "sm", onClick = function()
						bxos.run({ "scheduler", "disable", name }, function()
							fetchTasks()
						end, 30000)
					end }),
				}),
			}))
		end
	end

	-- the timed tasks of plugins belong to their plugin: a failed one is shown with a way to its plugin, not to run or pause it here
	local ofPlugins = list(tk.plugin_tasks)
	for _, t in ipairs(ofPlugins) do
		if str(t.last_status) == "failed" then
			table.insert(items, ui.row({ key = "fail-" .. str(t.name), align = "center", gap = 8, paddingH = 12, paddingV = 10, radius = 12, fill = "error/0.10" }, {
				ui.glyph({ name = "puzzle", size = 18, color = "error" }),
				ui.column({ flexGrow = 1, gap = 1 }, {
					ui.label({ text = str(t.name) .. " failed", fontSize = 13, fontWeight = "semibold", maxLines = 1 }),
					ui.label({ text = str(t.problem), fontSize = 11, color = "error", maxLines = 2 }),
				}),
				ui.button({ text = "Plugins", variant = "outline", controlSize = "sm", onClick = function()
					selectTab("plugins")
				end }),
			}))
		end
	end

	-- the next runs, soonest first
	local upcoming = {}
	for _, t in ipairs(ofPlugins) do
		if str(t.next_run) ~= "" then
			table.insert(upcoming, t)
		end
	end
	for _, t in ipairs(tasks) do
		if t.enabled ~= false and str(t.next_run) ~= "" then
			table.insert(upcoming, t)
		end
	end
	table.sort(upcoming, function(a, b)
		return str(a.next_run) < str(b.next_run)
	end)
	local nextRows = { ui.label({ text = "Next up", fontSize = 13, fontWeight = "semibold" }) }
	for i, t in ipairs(upcoming) do
		if i > 5 then
			break
		end
		table.insert(nextRows, ui.row({ key = "next-" .. str(t.name), gap = 10, align = "center" }, {
			ui.label({ text = whenText(t.next_run), fontSize = 12, color = "primary", width = 76, maxLines = 1 }),
			ui.label({ text = str(t.name), fontSize = 12, flexGrow = 1, maxLines = 1 }),
			ui.label({ text = str(t.when), fontSize = 11, color = "on_surface_variant", maxLines = 1 }),
		}))
	end
	if #upcoming == 0 then
		table.insert(nextRows, ui.label({ text = "Nothing scheduled.", fontSize = 11, color = "on_surface_variant" }))
	end
	table.insert(items, card("tk-next", nextRows))
	table.insert(items, ui.button({ key = "tk-open", text = "Open the task manager", glyph = "terminal-2", variant = "ghost",
		onClick = function()
			noctalia.runInTerminal(shq(bxos.command()) .. " tui tasks")
			panel.close()
		end }))
end

-- ---- the BoxLang tab ----

local function boxlangBody(items)
	if bl == nil then
		if blErr ~= nil then
			table.insert(items, notice("alert-triangle", "error", "Could not check BoxLang", blErr, "bl-err"))
		else
			table.insert(items, centered("loader", "primary", "Checking BoxLang and its modules (asks ForgeBox)…", "bl-loading"))
		end
		return
	end
	local b = bl.boxlang or {}
	local installed = str(b.installed)
	local latest = str(b.latest)
	local verRows = {
		ui.row({ align = "center", gap = 8 }, {
			ui.glyph({ name = "brand-java", size = 20, color = "primary" }),
			ui.label({ text = installed ~= "" and ("BoxLang " .. installed) or "BoxLang is not installed", fontSize = 15, fontWeight = "bold", flexGrow = 1 }),
			ui.label({ text = b.update == true and ("→ " .. latest) or (latest ~= "" and "latest" or ""), fontSize = 12, fontWeight = "semibold", color = b.update == true and "tertiary" or "primary" }),
		}),
	}
	if b.update == true or installed == "" then
		table.insert(verRows, ui.button({ key = "bl-update", text = installed == "" and "Install BoxLang" or ("Update to " .. latest), glyph = "download", variant = "primary", controlSize = "sm",
			onClick = function()
				inTerminal({ bx({ "boxlang", "update", "--yes" }) })
				panel.close()
			end }))
	end
	table.insert(items, card("bl-version", verRows))

	local mods = list(bl.modules)
	local behind = num(bl.outdated)
	local modRows = {
		ui.row({ align = "center", gap = 8 }, {
			ui.label({ text = "Modules", fontSize = 13, fontWeight = "semibold" }),
			ui.label({ text = behind > 0 and (behind .. " outdated") or (#mods .. " up to date"), fontSize = 11, color = behind > 0 and "tertiary" or "on_surface_variant", flexGrow = 1 }),
		}),
	}
	local shown = 0
	for _, m in ipairs(mods) do
		if shown >= 12 then
			break
		end
		shown = shown + 1
		local old = m.outdated == true
		table.insert(modRows, ui.row({ key = "mod-" .. str(m.name), align = "center", gap = 8, paddingH = 4 }, {
			ui.glyph({ name = old and "circle-arrow-up" or "circle-check", size = 14, color = old and "tertiary" or "primary" }),
			ui.label({ text = (m.nested == true and "↳ " or "") .. str(m.name), fontSize = 12, flexGrow = 1, maxLines = 1, color = m.nested == true and "on_surface_variant" or nil }),
			ui.label({ text = str(m.current) .. (old and (" → " .. str(m.latest)) or ""), fontSize = 11, color = old and "tertiary" or "on_surface_variant", maxLines = 1 }),
		}))
	end
	if #mods == 0 then
		table.insert(modRows, ui.label({ text = "No modules installed. bx-ai, bx-orm and more are on ForgeBox.", fontSize = 11, color = "on_surface_variant" }))
	end
	if behind > 0 then
		table.insert(modRows, ui.button({ key = "bl-mod-update", text = "Update modules", glyph = "refresh", variant = "outline", controlSize = "sm",
			onClick = function()
				inTerminal({ bx({ "boxlang", "modules", "update" }) })
				panel.close()
			end }))
	end
	table.insert(items, card("bl-modules", modRows))

	table.insert(items, ui.row({ gap = 6 }, {
		ui.button({ key = "bl-home", text = "Open home folder", glyph = "folder", variant = "ghost", flexGrow = 1,
			onClick = function()
				bxos.run({ "boxlang", "home", "--open" }, function() end, 10000)
				panel.close()
			end }),
		ui.button({ key = "bl-cc", text = "Modules page", glyph = "terminal-2", variant = "ghost", flexGrow = 1,
			onClick = function()
				noctalia.runInTerminal(shq(bxos.command()) .. " tui modules")
				panel.close()
			end }),
	}))
end

-- ---- the panel ----

render = function()
	local badge = nil
	if bk ~= nil and num(bk.warn_count) > 0 then
		badge = "alert-triangle"
	end
	local header = {
		ui.glyph({ name = "device-desktop-cog", size = 24, color = "secondary" }),
		ui.label({ text = "System", fontSize = 16, fontWeight = "bold", flexGrow = 1 }),
		ui.button({ glyph = "refresh", variant = "ghost", controlSize = "sm", tooltip = "Check again", onClick = "onRefresh" }),
	}
	if closeButton then
		for _, b in ipairs(bxos.windowButtons({ plugin = "bxos/system", panel = "panel", tui = "dashboard" })) do
			table.insert(header, b)
		end
table.insert(header, ui.button({ glyph = "close", variant = "ghost", controlSize = "sm", onClick = "onCloseClicked" }))
	end

	local updatesLabel = "Updates"
	if upd ~= nil and num(upd.total) > 0 then
		updatesLabel = "Updates " .. num(upd.total)
	end
	local sysTabs = {
		{ "updates", updatesLabel, "package" },
		{ "backups", "Backups", badge or "device-floppy" },
		{ "tasks", (tk ~= nil and num(tk.failing) > 0) and ("Tasks " .. num(tk.failing) .. " ✗") or "Tasks", "list-check" },
		{ "boxlang", (bl ~= nil and (bl.boxlang or {}).update == true or num((bl or {}).outdated) > 0) and "BoxLang •" or "BoxLang", "brand-java" },
		{ "plugins", plugins.updates() > 0 and ("Plugins " .. plugins.updates()) or "Plugins", "puzzle" },
	}
	local sections = {
		ui.row({ align = "center", gap = 10 }, header),
		kit.tabRow({
			tabs = sysTabs,
			current = tab,
			onSelect = selectTab,
		}),
		ui.separator({}),
	}
	if tab == "updates" then
		bxosCard(sections)
		updatesBody(sections)
		updatesFooter(sections)
	elseif tab == "backups" then
		backupsBody(sections)
		backupsFooter(sections)
	elseif tab == "boxlang" then
		boxlangBody(sections)
	elseif tab == "plugins" then
		plugins.body(sections)
	else
		tasksBody(sections)
	end
	panel.render(ui.column({ fill = "surface", flexGrow = 1, gap = 10, padding = 12 }, sections))
end

function onRefresh()
	fetchCurrent()
end

function onCloseClicked()
	panel.close()
end

function onOpen(context)
	kit.frostOn("system:panel")
	closeButton = noctalia.getSetting("shell.show_close_buttons") ~= false
	-- `noctalia msg panel-toggle bxos/system:panel tasks` opens straight on a tab (network, DNS and speed are in bxos/connect:network)
	if type(context) == "string" and (context == "updates" or context == "backups" or context == "boxlang" or context == "tasks" or context == "plugins") then
		tab = context
	end
	panel.setWantsSecondTicks(true)
	render()
	fetchCurrent()
	plugins.setup(render, inTerminal)
	plugins.open()
end

function onClose()
	kit.frostOff("system:panel")
	panel.setWantsSecondTicks(false)
end

function update()
	plugins.tick(tab == "plugins")
	if noctalia.nowMs() - fetchedFor(tab) >= REFRESH_MS then
		fetchCurrent()
	end
end
