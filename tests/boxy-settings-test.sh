#!/usr/bin/env bash
# `bxos boxy settings AREA [get|set|reset|restore]`: the JSON the Boxy panel reads and the writes it makes, with a fake bxAgents
# (BXOS_BXAGENTS) that logs its calls and answers the settings, vault, users and token verbs. Nothing real is started or written.
# The fake never sees a secret on its command line. Usage: boxy-settings-test.sh BINARY
. "$(dirname "$0")/lib/harness.sh"
export LOG="$tmp/log"; : > "$LOG"
H="$tmp/home"; mkdir -p "$H"
N="$tmp/nohome"; mkdir -p "$N"
# Boxy is a bx-agents project in ~/Agents/Boxy; without it nothing runs (another agent's folder must never be used)
mkdir -p "$H/Agents/Boxy"; printf 'name: Boxy\n' > "$H/Agents/Boxy/Agent.yml"
cat > "$tmp/bxAgents" <<'FAKE'
#!/usr/bin/env bash
args=(); for a in "$@"; do [[ "$a" == --projectRoot=* ]] || args+=("$a"); done
set -- "${args[@]}"
echo "$*" >> "$LOG"
# a value of a setting arrives on standard input
[[ "$*" == *"settings set "*--stdin* ]] && echo "value: $(cat)" >> "$LOG"
case "$*" in
*"settings list --changed"*) echo '{"values":{"profile":"boxy-cloud","profiles.boxy-cloud.model":"m","profiles.bxos.model":"gemma"},"sources":{"profile":"agent","profiles.boxy-cloud.model":"agent","profiles.bxos.model":"global"}}' ;;
*"settings list"*) echo '{"file":"/x/Agent.yml","scope":"agent","layers":[{"layer":"project","path":"/x/Agent.yml","exists":true}],"values":{"profile":"boxy-cloud","defaultProfile":"bxos","profiles.bxos.model":"gemma","profiles.boxy-cloud.model":"claude-sonnet-5-5","profiles.boxy-cloud.apiKeyEnv":"ANTHROPIC_API_KEY","middleware":[{"humanInTheLoop":{"tools":["theme_set"],"mode":"web"}}]},"sources":{},"hidden":[]}' ;;
*"settings unset"*) echo '{"ok":true,"removed":["profile","profiles.boxy-cloud"],"unchanged":[],"file":"/x/Agent.yml"}' ;;
*"settings set params.bad"*) echo '{"error":"flow-style block","hint":"edit by hand"}'; exit 2 ;;
*"settings set"*) echo '{"ok":true,"key":"k","value":"v","file":"/x/Agent.yml","scope":"agent","action":"changed","backup":"/x/backups/Agent.yml.20270101-093015","applies":"the next time the agent starts"}' ;;
*"settings restore"*) echo '{"ok":true,"file":"/x/Agent.yml","scope":"agent","restored":"Agent.yml.20270101-093015","backup":"/x/backups/Agent.yml.20270102-000000"}' ;;
*"settings backups"*) echo '{"file":"/x/Agent.yml","backups":[{"name":"Agent.yml.20270101-093015","path":"/x/backups/Agent.yml.20270101-093015","bytes":10,"madeAt":"2027-01-01T09:30:15"}]}' ;;
*"vault list"*) echo '[{"name":"GITHUB_TOKEN","scope":"agent","owner":"boxy","description":"","hosts":["api.github.com"],"createdAt":"{ts '"'"'2027-01-01 10:00:00'"'"'}","updatedAt":"{ts '"'"'2027-01-01 10:00:00'"'"'}","lastUsedAt":"","value":"ghp_SHOULDNEVERSHOW1234"}]' ;;
*"vault status"*) echo '{"keySource":"file","keyId":"k1","secrets":1,"wrongKey":0,"database":"/x/vault.db"}' ;;
*"vault audit"*) echo '[]' ;;
*"users list"*) echo '[{"username":"ada","displayName":"Ada","admin":true,"active":true,"passwordHash":"pbkdf2$x"}]' ;;
*"inspect"*) echo '{"gateways":[],"agent":{"mcpServers":[]},"connectors":{}}' ;;
*"token list"*) echo '[{"name":"laptop","scope":"chat","status":"active","createdAt":"{ts '"'"'2027-01-01 10:00:00'"'"'}","expiresAt":"2027-03-01","lastUsedAt":""},{"name":"old","scope":"admin","status":"revoked","createdAt":"","expiresAt":"","lastUsedAt":""}]' ;;
*"data"*) echo '{"source":"project","home":"/x","database":"/x/chat.db","volumes":[],"items":[]}' ;;
*"routines list"*) echo 'Routines are off.' ;;
*"stats"*) echo '{"enabled":false,"report":{}}' ;;
*"sessions list"*) echo '[]' ;;
*"logs agent"*) echo '{"area":"agent","lines":[{"time":"2027-01-02 03:00:00","level":"warn","area":"agent","subject":"s","message":"slow"}]}' ;;
*"logs"*) echo '{"logs":[{"file":"agent.log","area":"agent","bytes":10,"modified":"2027-01-02 03:00:00"}]}' ;;
*) echo '{"error":"unknown verb","hint":"Needs bx-agents"}'; exit 1 ;;
esac
FAKE
chmod +x "$tmp/bxAgents"
run() { env HOME="$H" LOG="$LOG" BXOS_BXAGENTS="$tmp/bxAgents" "$@"; }
bx() { run "$binary" boxy settings "$@"; }

bx model get --json | jq -e '.data.available and .data.profile == "boxy-cloud" and (.data.profiles | length) == 2' >/dev/null || fail "model get: $(bx model get --json)"
bx tools get --json | jq -e '.data.asksFirst.on and .data.asksFirst.mode == "web" and (.data.asksFirst | has("allowForChat") | not)' >/dev/null || fail 'tools get'
bx knowledge get --json | jq -e '.data.available == false' >/dev/null || fail 'knowledge is not built yet'
bx web get --json | jq -e '.data.exposure == "sign-in" and (.data.security | length) > 0 and (.data.users[0] | has("passwordHash") | not) and .data.accounts.declared and .data.activeTokens == 1 and (.data.tokens | length) == 2' >/dev/null || fail "web get: $(bx web get --json)"
bx secrets get --json | jq -e '.data.secrets[0].name == "GITHUB_TOKEN" and (.data.secrets[0] | has("value") | not)' >/dev/null || fail 'secrets get shows names only'
bx secrets get --json | grep -q SHOULDNEVERSHOW && fail 'a secret value reached the output'
bx secrets get --json | jq -e '.data.secrets[0].createdAt == "2027-01-01 10:00:00" and .data.status.keySource == "file"' >/dev/null || fail 'secrets get: plain dates and the key source'
bx routines get --json | jq -e '.data.available == false and .data.hint == "Routines are not turned on"' >/dev/null || fail 'routines off says so'
bx activity get --source=agent --tail=5 --json | jq -e '.data.logs.lines[0].message == "slow" and .data.usage.stats.enabled == false' >/dev/null || fail "activity get: $(bx activity get --source=agent --tail=5 --json)"
bx look get --json | jq -e '.data.name != null and (.data.outfits | length) > 0' >/dev/null || fail 'look get'

# ---- writes: a plan without --yes, a backup with it ----
: > "$LOG"
[[ "$(code "$binary" boxy settings model set --key=params.temperature --value=0.3)" == 2 ]] || fail 'set without --yes is a plan (exit 2)'
grep -q 'settings set' "$LOG" && fail 'a plan must not write'
bx model set --key=params.temperature --value=0.3 --yes --json | jq -e '.ok and .data.backup == "Agent.yml.20270101-093015"' >/dev/null || fail 'set --yes reports the backup'
grep -q 'settings set params.temperature --stdin' "$LOG" && grep -qx 'value: 0.3' "$LOG" || fail "the write goes to bxAgents settings set, the value on stdin: $(cat "$LOG")"
[[ "$(code "$binary" boxy settings model set --key=params.bad --value=1 --yes)" == 6 ]] || fail 'a refused write is exit 6'
[[ "$(code "$binary" boxy settings model set --key=profiles.x.apiKey --value=abc --yes)" == 2 ]] || fail 'a key that holds a secret is refused'
[[ "$(code "$binary" boxy settings model set --key=profile --value=sk-abcdefghijklmnop --yes)" == 2 ]] || fail 'a value that looks like a key is refused'
[[ "$(code "$binary" boxy settings secrets set --key=GITHUB_TOKEN --value=x --yes)" == 2 ]] || fail 'secrets are never set here'
[[ "$(code "$binary" boxy settings nope get)" == 2 ]] || fail 'an unknown area is exit 2'
[[ "$(code "$binary" boxy settings model set --key=profile)" == 2 ]] || fail 'set needs a value'
grep -q 'sk-abc\|ghp_' <(grep -v '^vault' "$LOG") && fail 'no secret on a bxAgents command line'

# ---- no Boxy project: bxAgents is never run ----
: > "$LOG"
[[ "$(env HOME="$N" LOG="$LOG" BXOS_BXAGENTS="$tmp/bxAgents" "$binary" boxy settings model set --key=profile --value=bxos --yes >/dev/null 2>&1; echo $?)" == 6 ]] || fail 'a write with no Boxy project fails'
env HOME="$N" LOG="$LOG" BXOS_BXAGENTS="$tmp/bxAgents" "$binary" boxy settings model get --json | jq -e '.data.available == false and (.data.hint | test("setup"))' >/dev/null || fail 'a read with no Boxy project says how to make it'
[[ ! -s "$LOG" ]] || fail "bxAgents ran with no Boxy project: $(cat "$LOG")"
# a secret inside a value, given as JSON, is refused before any call
[[ "$(code "$binary" boxy settings model set --key=profiles.x --value='{"apiKey":"abc"}' --yes)" == 2 ]] || fail 'a nested secret is refused'

# ---- restore ----
[[ "$(code "$binary" boxy settings advanced restore --file=../../etc/passwd --yes)" == 2 ]] || fail 'restore takes a backup name only'
bx advanced restore --file=Agent.yml.20270101-093015 --yes --json | jq -e '.ok and .data.backup == "Agent.yml.20270102-000000"' >/dev/null || fail 'restore'

# ---- reset: only what the person set for Boxy is unset ----
: > "$LOG"
[[ "$(code "$binary" boxy settings advanced reset)" == 2 ]] || fail 'reset without --yes is a plan'
grep -q 'settings unset' "$LOG" && fail 'a plan must not unset'
bx advanced reset --yes --json | jq -e '.ok and (.data.removed | length) == 2' >/dev/null || fail "reset: $(bx advanced reset --yes --json)"
grep -q 'settings unset profile profiles.boxy-cloud --agent=Boxy' "$LOG" || fail "reset unsets the person's keys only: $(cat "$LOG")"
[[ "$(code "$binary" boxy settings model reset --yes)" == 2 ]] || fail 'reset belongs to the advanced area'
bx advanced get --json | jq -e '.data.backups[0].file == "Agent.yml.20270101-093015"' >/dev/null || fail 'advanced get lists the backups'
echo 'boxy settings passed'
