#!/usr/bin/env bash
# `bxos ai agents` with fakes: bx-module (installs a fake bx-agents into BOXLANG_HOME), bxAgents (records what it is given and where; `new`
# makes a project), systemctl (records, answers is-active from a file), curl (ForgeBox) and xdg-open. Usage: ai-agents-test.sh BINARY
. "$(dirname "$0")/lib/harness.sh"
export LOG="$tmp/log"; : > "$LOG"
H="$tmp/home"; BL="$H/.boxlang"; mkdir -p "$H/.config/bxos" "$tmp/state"
cat > "$H/.config/bxos/ai.json" <<'JSON'
{ "active": "tiny-a", "models": { "tiny-a": { "kind": "chat" } }, "serve": { "listen": "127.0.0.1", "port": 8089 } }
JSON
stub bx-module 'echo "bx-module $*" >> "$LOG"
[[ "$1" == install ]] || exit 0
d="$BOXLANG_HOME/modules/bx-agents"; mkdir -p "$d"; : > "$d/ModuleConfig.bx"
v="${2#bx-agents@}"; [[ "$v" == snapshot ]] && v=1.0.0-snapshot; printf "{\"version\":\"%s\"}" "$v" > "$d/box.json"'
export FAKE_SETTINGS="$tmp/boxy-settings"
stub bxAgents 'echo "bxAgents $* (in $PWD)" >> "$LOG"
if [[ "$1" == settings ]]; then exec bash "$BXOS_TEST_LIB/fake-bxagents-settings.sh" "$@"; fi
if [[ "$1" == new ]]; then mkdir -p "$2"; printf "name: %s\nmodel: openai-compatible/x\n" "$2" > "$2/Agent.yml"; echo "Created $2"; fi
exit 0'
stub boxlang-miniserver 'exit 0'
stub notify-send 'echo "notify-send $*" >> "$LOG"; exit 0'
stub systemctl 'echo "systemctl $*" >> "$LOG"
unit=""; for a in "$@"; do case "$a" in *.service) unit="$a";; esac; done
case "$*" in
  *is-active*) if [[ -e "$STATE/$unit" ]]; then echo active; else echo inactive; exit 3; fi ;;
  *enable*) touch "$STATE/$unit" ;;
  *disable*) rm -f "$STATE/$unit" ;;
esac
exit 0'
stub curl 'echo "curl $*" >> "$LOG"
case "$*" in
  *forgebox.test/api/v1/entry/bx-agents*) if [[ -e "$STATE/stable" ]]; then printf "{\"data\":{\"versions\":[{\"version\":\"1.1.0-snapshot\"},{\"version\":\"1.0.0\"}]}}"; else printf "{\"data\":{\"versions\":[{\"version\":\"1.0.0-snapshot\"}]}}"; fi ;;
  *127.0.0.1:8790/__bxagents/invoke*) if [[ "$*" == *lock* ]]; then printf "{\"output\":{\"data\":{\"pendingActions\":[{\"toolName\":\"screen_lock\",\"toolArgs\":{}}],\"assistantMessage\":{\"content\":\"\"}}},\"success\":true}\n200"; else printf "{\"output\":\"Your battery is at 80 percent.\",\"success\":true}\n200"; fi ;;
  *127.0.0.1:8790/__bxagents/pending*) if [[ "$(cat "$STATE/waiting" 2>/dev/null)" == true ]]; then printf "{\"pending\":true,\"pendingActions\":[{\"toolName\":\"screen_lock\",\"toolArgs\":{}}],\"success\":true}\n200"; else printf "{\"pending\":false,\"pendingActions\":[],\"success\":true}\n200"; fi ;;
  *127.0.0.1:8790/__bxagents/resume*) if [[ -e "$STATE/forbid" ]]; then printf "{\"code\":\"not_your_run\",\"success\":false}\n403"; elif [[ -e "$STATE/breaks" ]]; then printf "event: error\ndata: {\"message\":\"the screen would not lock\"}\n\n\n200"; elif [[ "$*" == *reject* ]]; then printf "event: chunk\ndata: {\"choices\":[{\"delta\":{\"content\":\"OK, I left it.\"}}]}\n\nevent: done\ndata: [DONE]\n\n\n200"; else printf "event: tool\ndata: {\"name\":\"screen_lock\",\"status\":\"ok\"}\n\nevent: chunk\ndata: {\"choices\":[{\"delta\":{\"content\":\"Locked.\"}}]}\n\nevent: done\ndata: [DONE]\n\n\n200"; fi ;;
  *) exit 7 ;;
esac'
stub foot 'echo "foot $*" >> "$LOG"'
stub xdg-open 'echo "xdg-open $*" >> "$LOG"'
run() { env HOME="$H" XDG_STATE_HOME="$tmp/state" BXOS_SELF="$binary" BOXLANG_HOME="$BL" STATE="$tmp/state" PATH="$tmp/bin:$PATH" BXOS_BXAGENTS="$tmp/bin/bxAgents" BXOS_MINISERVER="$tmp/bin/boxlang-miniserver" \
	BXOS_BOXLANG_JARS="$tmp/jars" BXOS_FORGEBOX_API="http://forgebox.test/api/v1" BXAGENTS_USER_CONFIG="$H/.bxagents/Agent.yml" "$binary" "$@"; }
yml="$H/.bxagents/Agent.yml"

# nothing yet
out="$(run ai agents)"; [[ "$out" == *"bx-agents is not installed"* && "$out" == *"No agents in $H/Agents"* ]] || fail "an empty machine: $out"
run ai agents --json | jq -e '.data.installed == false and .data.root == "'"$H/Agents"'" and (.data.agents | length) == 0' >/dev/null || fail 'the empty list as JSON'
[[ "$(code ai agents new Boxy)" == 4 ]] || fail 'new before bx-agents is installed'

# install: the plan, then the snapshot, the jar cache cleared, the profile written
out="$(run ai agents install || true)"; [[ "$out" == *"bx-module install bx-agents@snapshot"* && "$out" == *"Add --yes"* ]] || fail "the install plan: $out"
! grep -q bx-module "$LOG" || fail 'the plan ran bx-module'
mkdir -p "$tmp/jars"; : > "$tmp/jars/old.jar"
out="$(run ai agents install --yes)"; [[ "$out" == *"bx-agents 1.0.0-snapshot installed"* && "$out" == *"profile bxos (tiny-a at http://127.0.0.1:8089/v1)"* ]] || fail "install: $out"
grep -q 'bx-module install bx-agents@snapshot' "$LOG" || fail 'install ran bx-module with the snapshot'
[[ ! -e "$tmp/jars" ]] || fail 'the jar cache was cleared'
grep -q '^  bxos:$' "$yml" && grep -q 'baseURL: "http://127.0.0.1:8089/v1"' "$yml" && grep -q 'model: tiny-a' "$yml" || fail 'the bxos profile was written'

# --stable: refused while ForgeBox has no stable release, then the newest stable one
[[ "$(code ai agents install --stable --yes)" == 4 ]] || fail '--stable without a stable release'
touch "$tmp/state/stable"; run ai agents update --stable --yes >/dev/null
grep -q 'bx-module install bx-agents@1.0.0' "$LOG" || fail '--stable installs the newest stable version'

# the profile follows the active model, and keeps the person's own settings
printf 'chat:\n  shell: true\n' > "$tmp/mine"; cat "$yml" >> "$tmp/mine"; mv "$tmp/mine" "$yml"
sed -i 's/"active": "tiny-a"/"active": "tiny-b"/' "$H/.config/bxos/ai.json"
run ai agents profile >/dev/null
grep -q 'model: tiny-b' "$yml" && head -1 "$yml" | grep -q '^chat:' || fail 'the profile again: the new model, the rest kept'
run ai agents profile --off >/dev/null; [[ "$(cat "$yml")" == $'chat:\n  shell: true' ]] || fail "profile --off: $(cat "$yml")"

# new: bxAgents new in the projects folder, with the flags as typed
run ai agents new Boxy --model=openai-compatible/tiny-a --no-wizard >/dev/null
grep -q "bxAgents new Boxy --model=openai-compatible/tiny-a --no-wizard (in $H/Agents)" "$LOG" || fail "new: $(grep bxAgents "$LOG")"
[[ "$(code ai agents new Boxy)" == 4 ]] || fail 'a second agent with the same name'
[[ "$(code ai agents new start)" == 2 ]] || fail 'a command word as a name'
run ai agents --json | jq -e '.data.agents[0].name == "Boxy" and .data.agents[0].port == 8790 and .data.agents[0].running == false' >/dev/null || fail 'Boxy is listed on port 8790'

# the rest goes to bxAgents with the project, exactly as typed
run ai agents Boxy routines list "--name=Morning news" >/dev/null
grep -q "bxAgents routines --projectRoot=$H/Agents/Boxy list --name=Morning news (in $H/Agents/Boxy)" "$LOG" || fail "pass-through: $(grep 'bxAgents routines' "$LOG")"
[[ "$(code ai agents Nobody chat)" == 2 ]] || fail 'an unknown agent'

# start, status, open, default, stop
run ai agents start Boxy >/dev/null
u="$H/.config/systemd/user/bxos-agent-boxy.service"
grep -q "^ExecStartPre=$tmp/bin/bxAgents build --projectRoot=$H/Agents/Boxy --no-banner$" "$u" || fail 'the unit builds first'
grep -q "^ExecStart=/bin/sh -c \"cd .build && BOXLANG_HOME=$H/Agents/Boxy/.build/runtime exec $tmp/bin/boxlang-miniserver --port 8790 --host 127.0.0.1\"$" "$u" || fail "the unit runs the miniserver: $(grep ExecStart= "$u")"
! grep -q '^Environment=BOXLANG_HOME' "$u" || fail 'BOXLANG_HOME only for the server, not the build step'
grep -q "^Environment=BXOS_SELF=$binary$" "$u" || fail 'the unit gives the tools the path of bxos'
grep -q 'systemctl --user enable --now bxos-agent-boxy.service' "$LOG" || fail 'start enables the unit'
run ai agents status Boxy | grep -q 'Boxy is running at http://127.0.0.1:8790/' || fail 'status while running'
run ai agents open Boxy >/dev/null; grep -q 'xdg-open http://127.0.0.1:8790/' "$LOG" || fail 'open'
run ai agents default Boxy >/dev/null; run ai agents | grep -q '^● Boxy .*running' || fail 'the default and running mark'
run ai agents stop Boxy >/dev/null; grep -q 'systemctl --user disable --now bxos-agent-boxy.service' "$LOG" || fail 'stop'
[[ "$(code ai agents open Boxy)" == 4 ]] || fail 'open while stopped'
# restart is a stop and a start again (the default agent without a name); every start, stop and restart sends a desktop notice
: > "$LOG"; run ai agents restart >/dev/null
[[ "$(grep -n 'disable --now bxos-agent-boxy' "$LOG" | head -1 | cut -d: -f1)" -lt "$(grep -n 'enable --now bxos-agent-boxy' "$LOG" | head -1 | cut -d: -f1)" ]] || fail 'restart stops, then starts'
grep -q 'notify-send --app-name=Boxy Boxy Restarted Boxy' "$LOG" || fail "restart notice: $(grep notify "$LOG")"
run ai agents status Boxy | grep -q 'Boxy is running' || fail 'running after a restart'
run ai agents restart Boxy --json | jq -e '.data.restarted == true' >/dev/null || fail 'restart json'
: > "$LOG"; run ai agents stop Boxy >/dev/null; grep -q 'notify-send --app-name=Boxy Boxy Stopped Boxy' "$LOG" || fail 'stop notice'
: > "$LOG"; [[ "$(code ai agents restart Nobody)" == 4 ]] || fail 'restart of an unknown agent'; grep -q 'notify-send.*Boxy agents' "$LOG" || fail 'a failed restart says so'

# add a project from elsewhere, refuse a second one with the same name, forget it
mkdir -p "$tmp/work/helper" "$tmp/work/other"; printf 'name: Helper\n' > "$tmp/work/helper/Agent.yml"; printf 'name: Boxy\n' > "$tmp/work/other/Agent.yml"
run ai agents add "$tmp/work/helper" | grep -q 'Added Helper .* on port 8791' || fail 'add'
[[ "$(code ai agents add "$tmp/work/other")" == 4 ]] || fail 'a second Boxy'
[[ "$(code ai agents add "$tmp")" == 4 ]] || fail 'a folder that is not a project'
{ run ai agents forget Helper || true; } | grep -q 'Add --yes' || fail 'forget shows its plan'
run ai agents forget Helper --yes >/dev/null; run ai agents --json | jq -e '[.data.agents[].name] == ["Boxy"]' >/dev/null || fail 'forget'
[[ -f "$tmp/work/helper/Agent.yml" ]] || fail 'forget keeps the project'

# the projects folder
run ai agents dir "$tmp/work" >/dev/null; run ai agents --json | jq -e '.data.root == "'"$tmp/work"'" and ([.data.agents[].name] | sort) == ["Boxy","Helper"]' >/dev/null || fail 'dir'
[[ "$(code ai agents dir relative/path)" == 2 ]] || fail 'dir wants a full path'

# update restarts the agents that run
run ai agents dir "$H/Agents" >/dev/null; run ai agents start Boxy >/dev/null; : > "$LOG"
run ai agents update --yes | grep -q 'Restarted Boxy' || fail 'update restarts'
grep -q 'systemctl --user restart bxos-agent-boxy.service' "$LOG" || fail 'update restarts the running unit'

# the Control Center page
run tui ai-boxlang --json | jq -e '.data.items[0].name == "Boxy" and .data.items[0].state == "running"' >/dev/null || fail 'the BoxLang agents page'
# ---- Boxy (11b) ----
run ai agents stop Boxy >/dev/null; run ai agents forget Boxy --yes >/dev/null; rm -rf "$H/Agents/Boxy"
out="$(run ai agents setup || true)"; [[ "$out" == *"Make Boxy"* && "$out" == *"Add --yes"* ]] || fail "the Boxy plan: $out"
[[ ! -e "$H/Agents/Boxy" ]] || fail 'the plan made files'
for off in --no-start --start=false; do
	out="$(run ai agents setup "$off" || true)"; [[ "$out" == *"Make Boxy"* && "$out" != *"Start it:"* ]] || fail "the Boxy plan with $off: $out"
done
: > "$LOG"; run ai agents setup --yes --no-start >/dev/null
! grep -q 'systemctl --user .*start.*bxos-agent-boxy' "$LOG" || fail "--no-start started Boxy: $(cat "$LOG")"
for f in Agent.yml instructions.md tools/BxOS.bx gateways/chat.bx; do cmp -s "$root/src/resources/templates/agents/boxy/$f" "$H/Agents/Boxy/$f" || fail "boxy: $f is the template's"; done
run ai agents --json | jq -e '.data.default == "Boxy" and ([.data.agents[] | select(.name == "Boxy")] | length) == 1' >/dev/null || fail 'Boxy is the default agent'
# a second setup: nothing to do, then a changed file is refreshed and what was there is kept
run ai agents setup --yes --no-start | grep -q 'up to date' || fail 'setup again: up to date'
echo '# mine' >> "$H/Agents/Boxy/instructions.md"; rm "$H/Agents/Boxy/gateways/chat.bx"
out="$(run ai agents setup || true)"; [[ "$out" == *"Update gateways/chat.bx, instructions.md"* && "$out" == *"Add --yes"* ]] || fail "the update plan: $out"
grep -q '^# mine' "$H/Agents/Boxy/instructions.md" || fail 'the update plan changed a file'
run ai agents setup --yes --no-start >/dev/null
for f in instructions.md gateways/chat.bx; do cmp -s "$root/src/resources/templates/agents/boxy/$f" "$H/Agents/Boxy/$f" || fail "refresh: $f is the template's"; done
grep -q '^# mine' "$H"/Agents/Boxy/backups/*/instructions.md || fail 'the changed file was backed up'
# "Approve in: Chat only" was removed: setup changes it, says so and keeps a copy
mine="$H/.bxagents/Boxy/Agent.yml"; mkdir -p "$(dirname "$mine")"; echo 'middleware: [{"humanInTheLoop":{"tools":["screen_lock"],"mode":"cli"}}]' > "$mine"
out="$(run ai agents setup || true)"; [[ "$out" == *"Chat only to Chat and web"* ]] || fail "the plan names the change: $out"
grep -q '"mode":"cli"' "$mine" || fail 'the plan changed the settings'
out="$(run ai agents setup --yes --no-start)"; [[ "$out" == *"Chat only to Chat and web"* ]] || fail "setup says what it changed: $out"
grep -q '"mode":"web"' "$mine" && grep -q '"mode":"cli"' "$H"/.bxagents/Boxy/backups/*/Agent.yml || fail "changed, with a copy: $(cat "$mine")"
run ai agents setup --yes --no-start | grep -q 'up to date' || fail 'nothing left to change'
rm -rf "$H/.bxagents/Boxy"
# a Boxy from before it was YAML is not touched
mv "$H/Agents/Boxy/Agent.yml" "$tmp/Agent.yml"; : > "$H/Agents/Boxy/Agent.bx"
out="$(run ai agents setup --yes 2>&1 || true)"; [[ "$out" == *"old Agent.bx project"* && "$out" == *"Remove that folder"* ]] || fail "an old Boxy: $out"
[[ "$(code ai agents setup --yes)" == 4 && "$(code boxy model cloud openrouter --yes)" == 4 ]] || fail 'an old Boxy is a precondition'
rm "$H/Agents/Boxy/Agent.bx"; mv "$tmp/Agent.yml" "$H/Agents/Boxy/Agent.yml"

# chat: the default agent, connected to its server when it runs
: > "$LOG"; run ai agents stop Boxy >/dev/null; run ai agents chat >/dev/null || true
grep -q "bxAgents chat --projectRoot=$H/Agents/Boxy (in $H/Agents/Boxy)" "$LOG" || fail "chat while stopped: $(grep bxAgents "$LOG")"
run ai agents start Boxy >/dev/null; : > "$LOG"; run ai agents chat >/dev/null || true
grep -q "bxAgents chat --projectRoot=$H/Agents/Boxy --connect=http://127.0.0.1:8790 " "$LOG" || fail "chat while running: $(grep bxAgents "$LOG")"
run ai agents chat --window >/dev/null; sleep 1
grep -q "foot $binary ai agents chat Boxy" "$LOG" || fail "chat --window opens a terminal: $(grep foot "$LOG")"

# ask, then answer what it waits for
run ai agents ask how is my battery | grep -q 'Your battery is at 80 percent.' || fail 'ask: an answer'
out="$(run ai agents ask please lock the screen --thread=t1)"; [[ "$out" == *"Boxy wants to run screen_lock"* && "$out" == *"bxos ai agents approve t1"* ]] || fail "ask: what it waits for: $out"
grep -q '"threadId":"t1"' "$LOG" && grep -q '"input":"please lock the screen"' "$LOG" || fail 'ask sends the question as input, and the thread'
run ai agents approve t1 --json | jq -e '.data.ran == ["screen_lock"] and .data.answer == "Locked."' >/dev/null || fail 'approve'
grep -q '"decision":"approve"' "$LOG" || fail 'approve sends approve'
run ai agents reject t1 | grep -q 'OK, I left it.' || fail 'reject'
run ai agents approve t1 --session >/dev/null; grep -q '"decision":"approve_session"' "$LOG" || fail 'approve --session'

# what waits: noted per thread, privately, and always asked from the server; an answer names the request that was shown
noted="$tmp/state/bxos/boxy-pending"
printf 'true' > "$tmp/state/waiting"
out="$(run ai agents ask please lock the screen --thread=t2 --json)"; id="$(jq -r .data.id <<<"$out")"; [[ -n "$id" && "$id" != null ]] || fail "ask gives the id: $out"
[[ "$(stat -c %a "$noted")" == 700 && "$(stat -c %a "$noted/t2.json")" == 600 ]] || fail "the list is private: $(ls -la "$noted")"
! grep -q 'lock' "$noted/t2.json" || fail "the list holds words or tools: $(cat "$noted/t2.json")"
run ai agents pending --json | jq -e '[.data.waiting[] | select(.thread == "t2" and .id == "'"$id"'" and .calls[0].tool == "screen_lock")] | length == 1' >/dev/null || fail "pending: $(run ai agents pending --json)"
: > "$LOG"; [[ "$(code ai agents approve t2 --expect=somethingelse)" == 4 ]] || fail 'approve of a request that changed'
! grep -q '__bxagents/resume' "$LOG" || fail 'a changed request was answered'
run ai agents approve t2 --expect="$id" --json | jq -e '.data.ran == ["screen_lock"]' >/dev/null || fail 'approve of the request shown'
[[ ! -e "$noted/t2.json" ]] || fail 'an answered thread stays on the list'
# gone (a restart, or answered elsewhere): nothing is run, and it says so
run ai agents ask please lock the screen --thread=t3 >/dev/null; printf 'false' > "$tmp/state/waiting"; : > "$LOG"
out="$(run ai agents approve t3 --expect="$id" --json || true)"; jq -e '.ok == false and .data.expired == true and (.data.error | test("expired"))' <<<"$out" >/dev/null || fail "an expired request: $out"
! grep -q '__bxagents/resume' "$LOG" || fail 'an expired request was answered'
printf 'true' > "$tmp/state/waiting"; run ai agents ask please lock the screen --thread=t4 >/dev/null; printf 'false' > "$tmp/state/waiting"
run ai agents pending --json | jq -e '.data.waiting == []' >/dev/null || fail 'a stale entry is listed'
[[ ! -e "$noted/t4.json" ]] || fail 'a stale entry is kept'
touch "$tmp/state/forbid"; out="$(run ai agents approve t5 || true)"; [[ "$out" == *"That request expired"* ]] || fail "a 403 says it expired: $out"; rm "$tmp/state/forbid"
# a failure after the decision is not a success
touch "$tmp/state/breaks"; [[ "$(code ai agents approve t6)" == 6 ]] || fail 'a failed run exits 6'
out="$(run ai agents approve t6 || true)"; [[ "$out" == *"Approved, but it failed: the screen would not lock"* ]] || fail "a failed run says so: $out"
rm "$tmp/state/breaks"
run ai agents stop Boxy >/dev/null; [[ "$(code ai agents ask hello)" == 4 ]] || fail 'ask while stopped'

# the skills Boxy saved: flagged until reviewed, flagged again when it saves over one
sk="$H/.bxagents/Boxy/skills/morning-check"; mkdir -p "$sk"; printf -- '---\nname: morning-check\ndescription: Check the machine each morning\n---\n1. machine_status\n' > "$sk/SKILL.md"
run ai agents skills --json | jq -e '.data.agent == "Boxy" and .data.unreviewed == 1 and .data.skills[0].name == "morning-check"' >/dev/null || fail 'a new skill is flagged'
run ai agents --json | jq -e '.data.agents[] | select(.name == "Boxy") | .unreviewed == 1' >/dev/null || fail 'the list counts it'
run ai agents skills show morning-check | grep -q '1. machine_status' || fail 'show'
run ai agents skills approve morning-check >/dev/null; run ai agents skills --json | jq -e '.data.unreviewed == 0' >/dev/null || fail 'approve marks it reviewed'
echo '2. updates_waiting' >> "$sk/SKILL.md"; run ai agents skills --json | jq -e '.data.unreviewed == 1' >/dev/null || fail 'saving over it flags it again'
run ai agents skills approve --all >/dev/null; run ai agents skills --json | jq -e '.data.unreviewed == 0' >/dev/null || fail 'approve --all'
{ run ai agents skills Boxy remove morning-check || true; } | grep -q 'Add --yes' || fail 'remove shows its plan'
run ai agents skills Boxy remove morning-check --yes >/dev/null; [[ ! -e "$sk" ]] || fail 'remove deletes it'
[[ "$(code ai agents skills Boxy show nope)" == 4 ]] || fail 'an unknown skill'
# ---- Boxy's model: local or a cloud provider ----
run ai agents start Boxy >/dev/null; run ai agents profile >/dev/null
has() { grep -qxF "$(printf '%s\t%s' "$1" "$2")" "$FAKE_SETTINGS"; }
run boxy model --json | jq -e '.data.mode == "local" and .data.boxy_made and .data.agent_profile == "bxos"' >/dev/null || fail 'model status starts local'
[[ "$(code boxy model cloud nope --yes)" == 4 ]] || fail 'an unknown provider'
[[ "$(code boxy model cloud custom --yes)" == 2 ]] || fail 'custom needs --model and --url'
: > "$LOG"; [[ "$(code boxy model cloud openrouter)" == 2 ]] || fail 'a change without --yes is a plan'
run boxy model cloud openrouter --dry-run --json | jq -e '.dry_run and .data.profile == "boxy-cloud" and .data.model == "anthropic/claude-sonnet-5.5"' >/dev/null || fail 'dry run'
! grep -qE 'settings (set|unset)' "$LOG" || fail "the plan wrote settings: $(cat "$LOG")"
run boxy model cloud openrouter --yes >/dev/null
has profile boxy-cloud && has profiles.boxy-cloud.provider openrouter && has profiles.boxy-cloud.apiKeyEnv OPENROUTER_API_KEY || fail "the cloud profile in Boxy's settings: $(cat "$FAKE_SETTINGS")"
! grep -q boxy-cloud "$yml" && grep -q '^  bxos:$' "$yml" || fail "the file of every agent holds only the local profile: $(cat "$yml")"
grep -q -- '--agent=Boxy' "$LOG" || fail 'settings are written for Boxy'
grep -q 'systemctl --user disable --now bxos-agent-boxy.service' "$LOG" && grep -q 'systemctl --user enable --now bxos-agent-boxy.service' "$LOG" || fail "a running Boxy was restarted: $(grep -n systemctl "$LOG" | tail -5)"
grep -q "secrets run OPENROUTER_API_KEY -- " "$H/.config/systemd/user/bxos-agent-boxy.service" || fail 'the unit gives Boxy its key only'
run boxy model --json | jq -e '.data.mode == "cloud" and .data.provider == "openrouter" and .data.key == "OPENROUTER_API_KEY" and (.data.key_stored | not)' >/dev/null || fail 'cloud status'
run boxy model cloud custom --model=m1 --url=http://10.0.0.5:8000/v1 --yes >/dev/null
has profiles.boxy-cloud.options.baseURL http://10.0.0.5:8000/v1 && ! grep -q apiKeyEnv "$FAKE_SETTINGS" || fail "custom server: base URL, no key: $(cat "$FAKE_SETTINGS")"
run boxy model --json | jq -e '.data.provider == "custom" and .data.model == "m1"' >/dev/null || fail 'custom status'
run boxy model local --yes >/dev/null
! grep -q . "$FAKE_SETTINGS" || fail "back to local: $(cat "$FAKE_SETTINGS")"
! grep -q "secrets run" "$H/.config/systemd/user/bxos-agent-boxy.service" || fail 'the unit drops the key wrapper'
echo "ai-agents-test: ok"
