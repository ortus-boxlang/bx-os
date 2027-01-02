--!nonstrict
-- What Boxy waits for you to approve or reject, whoever asked: this panel, the bar's Boxy tab, the hold-to-talk key or the
-- command line. The same file ships in the launcher and agents plugins.
--
-- A card is one thread: { agent, thread, calls = { { tool, args } }, id }. The list is what `bxos ai agents pending` says now;
-- an answer is `bxos ai agents approve|reject THREAD --expect=ID`, which runs nothing when something else waits by then.
-- Nothing here answers by itself: decide() is only called from a button.

local bxos = require("./bxos.luau")
local kit = require("./kit.luau")

local M = {}

local str = kit.str

local cards = {} -- in the order they appeared
local own = {} -- thread -> true while this panel asks or answers on it: a refresh must not judge it then
local generation = 0 -- a refresh that started before a local change is out of date
local reading = false

M.GONE = "no longer waits: Boxy was restarted, or it was answered somewhere else. Nothing was run from here."

local function indexOf(thread)
	for i, card in ipairs(cards) do
		if card.thread == thread then
			return i
		end
	end
	return nil
end

function M.cards()
	return cards
end

-- The tool names of a card's calls, as one text.
function M.tools(calls)
	local names = {}
	for _, call in ipairs(calls) do
		table.insert(names, str(call.tool))
	end
	return table.concat(names, ", ")
end

function M.drop(thread)
	local i = indexOf(thread)
	if i ~= nil then
		table.remove(cards, i)
		generation += 1
	end
end

-- Shows (or updates) the card of a thread. Returns what to tell the person when it took the place of another request.
function M.put(agent, thread, calls, id)
	if str(thread) == "" or type(calls) ~= "table" or #calls == 0 then
		return nil
	end
	local card = { agent = str(agent), thread = str(thread), calls = calls, id = str(id) }
	local i = indexOf(card.thread)
	generation += 1
	if i == nil then
		table.insert(cards, card)
		return nil
	end
	local before = cards[i]
	cards[i] = card
	if before.id ~= card.id then
		return "The earlier request (" .. M.tools(before.calls) .. ") was replaced and will not run."
	end
	return nil
end

-- While this panel has a question or an answer on the way for a thread, its card is left alone.
function M.hold(thread, on)
	own[thread] = on or nil
	generation += 1
end

-- Runs bxos and hands on the whole envelope: callback(data, ok, why, timedOut). bxos.json drops the data of a failure.
function M.call(args, callback, timeoutMs)
	local argv = { bxos.command() }
	for _, a in ipairs(args) do
		table.insert(argv, a)
	end
	local started = noctalia.runAsync(argv, function(res)
		if res.timedOut then
			callback({}, false, "bxos timed out", true)
			return
		end
		local decoded = noctalia.json.decode(res.stdout or "")
		if type(decoded) ~= "table" then
			local why = noctalia.string.trim(res.stderr or "")
			callback({}, false, why ~= "" and why or `bxos exited with code {res.exitCode}`, false)
			return
		end
		local data = type(decoded.data) == "table" and decoded.data or {}
		local why = nil
		if decoded.ok ~= true then
			why = type(data.error) == "string" and data.error or (type(decoded.error) == "string" and decoded.error or "bxos reported an error")
		end
		callback(data, decoded.ok == true, why, false)
	end, timeoutMs or 15000)
	if not started then
		callback({}, false, "could not start " .. bxos.command(), false)
	end
end

-- Reads what waits now. onChange(notes) runs when the cards changed: notes are texts for the person (a request that expired
-- or was replaced).
function M.refresh(onChange)
	if reading then
		return
	end
	reading = true
	local started = generation
	M.call({ "ai", "agents", "pending", "--json" }, function(data, ok)
		reading = false
		if not ok or started ~= generation or type(data.waiting) ~= "table" then
			return
		end
		local notes = {}
		local changed = false
		local keep = {}
		for _, list in ipairs({ data.working or {}, data.unchecked or {} }) do
			for _, thread in ipairs(list) do
				keep[str(thread)] = true
			end
		end
		for _, w in ipairs(data.waiting) do
			keep[str(w.thread)] = true
			local i = indexOf(str(w.thread))
			if not own[str(w.thread)] and (i == nil or cards[i].id ~= str(w.id)) then
				local note = M.put(w.agent, w.thread, w.calls, w.id)
				if note ~= nil then
					table.insert(notes, note)
				end
				changed = true
			end
		end
		for i = #cards, 1, -1 do
			local card = cards[i]
			if not keep[card.thread] and not own[card.thread] then
				table.insert(notes, "The request to run " .. M.tools(card.calls) .. " " .. M.GONE)
				table.remove(cards, i)
				changed = true
			end
		end
		if changed and onChange then
			onChange(notes)
		end
	end, 60000)
end

-- Answers a card. done(result) with result = { ran, answer, failed, expired, changed, error }; the cards are already updated.
function M.decide(card, verb, done)
	local thread = card.thread
	M.hold(thread, true)
	local args = { "ai", "agents", verb, thread, "--agent=" .. card.agent, "--expect=" .. card.id, "--json" }
	M.call(args, function(data, ok, why)
		M.hold(thread, false)
		local result = { ran = type(data.ran) == "table" and data.ran or {}, answer = str(data.answer) }
		if type(data.pending) == "table" and #data.pending > 0 then
			M.put(card.agent, thread, data.pending, data.id)
			if data.changed then
				result.changed = true
				result.error = why
			elseif not ok then
				result.failed = true
				result.error = why
			end
		elseif ok then
			M.drop(thread)
		elseif data.expired then
			M.drop(thread)
			result.expired = true
			result.error = why
		elseif type(data.ran) == "table" then
			-- the answer was taken and the run failed after it
			M.drop(thread)
			result.failed = true
			result.error = why
		else
			result.error = why
		end
		done(result)
	end, 900000)
end

-- The lines that tell what an answer did: the note, and the error to show in red (or nil).
function M.outcome(verb, result)
	local word = verb == "reject" and "Rejected" or "Approved"
	local ran = #result.ran > 0 and (" Ran: " .. table.concat(result.ran, ", ")) or ""
	if result.failed then
		return word .. ", but it failed." .. ran, str(result.error)
	end
	if result.error ~= nil then
		return nil, result.error
	end
	return word .. "." .. ran, nil
end

return M
