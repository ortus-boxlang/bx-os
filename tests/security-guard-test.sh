#!/usr/bin/env bash
# `bxos security guard|agents` with a fake OpenSnitch folder, opensnitchd, systemctl, sudo and pacman. Usage: security-guard-test.sh BINARY
. "$(dirname "$0")/lib/harness.sh"
mkdir -p "$tmp/bin" "$tmp/os" "$tmp/home/.config" "$tmp/etc/rules"; export LOG="$tmp/log"; : > "$LOG"
stub_sudo_log
stub bxos 'echo "bxos $*" >> "$LOG"'
stub_id
stub pacman 'echo "pacman $*" >> "$LOG"; case "$1" in -Q) exit 1 ;; esac'
# systemctl: opensnitchd.service is active when GUARD=1
stub systemctl 'echo "systemctl $*" >> "$LOG"; if [[ "$1" == is-active ]]; then for u in "$@"; do [[ "$u" == opensnitchd.service ]] && { [[ "${GUARD:-1}" == 1 ]] && exit 0 || exit 3; }; done; exit 3; fi; exit 0'
printf '#!/usr/bin/env bash\nexit 0\n' > "$tmp/os/opensnitchd"
# two coding agents are installed
# claude is a link to a Node script (as npm installs it), codex a native program
mkdir -p "$tmp/lib/claude-code"; printf '#!/usr/bin/env node\n' > "$tmp/lib/claude-code/cli.js"; chmod +x "$tmp/lib/claude-code/cli.js"
ln -s "$tmp/lib/claude-code/cli.js" "$tmp/bin/claude"
printf '\177ELF fake\n' > "$tmp/bin/codex"
chmod +x "$tmp/os/opensnitchd" "$tmp/bin"/*
cat > "$tmp/etc/default-config.json" <<'J'
{
    "Server": {
        "Address": "unix:///tmp/osui.sock",
        "LogFile": "/var/log/opensnitchd.log"
    },
    "DefaultAction": "allow",
    "DefaultDuration": "once",
    "InterceptUnknown": false,
    "ProcMonitorMethod": "ebpf"
}
J
# a rule someone else wrote: shown, never changed
cat > "$tmp/etc/rules/000-allow-localhost.json" <<'J'
{"name":"000-allow-localhost","enabled":true,"precedence":false,"action":"allow","duration":"always","operator":{"type":"network","operand":"dest.network","sensitive":false,"data":"127.0.0.0/8"}}
J
cp "$tmp/etc/default-config.json" "$tmp/config.original"
run() { env BXOS_SELF="$binary" HOME="$tmp/home" USER=dev PATH="$tmp/bin:${OSDIR-$tmp/os}:$PATH" LOG="$LOG" GUARD="${GUARD:-1}" BXOS_OPENSNITCH_DIR="$tmp/etc" XDG_RUNTIME_DIR="$tmp/run" "$@"; }
has() { grep -qF -- "$1" "$LOG"; }
mutated() { grep -qE 'sudo |pacman -S|bxos install' "$LOG"; }
events="$tmp/home/.local/state/bxos/security-events.jsonl"
cfg="$tmp/home/.config/bxos/security.json"
rules="$tmp/etc/rules"

# ---- usage ----
[[ "$(code "$binary" security guard nonsense)" == 2 ]] || fail 'guard usage exits 2'
[[ "$(code "$binary" security guard mode sometimes)" == 2 ]] || fail 'an unknown mode exits 2'
[[ "$(code "$binary" security agents nonsense)" == 2 ]] || fail 'agents usage exits 2'
[[ "$(code "$binary" security agents allow claude 'bad host!' --yes)" == 2 ]] || fail 'a bad host exits 2'

# ---- status ----
run "$binary" security guard status --json | jq -e '.data.installed and .data.running and .data.mode == "ask" and .data.default_action == "allow"
	and .data.rules.ours == 0 and .data.rules.others == 1 and .data.locked_by == ""' >/dev/null || fail "guard status: $(run "$binary" security guard status --json)"
run "$binary" security guard --json | jq -e '.data.installed' >/dev/null || fail 'guard alone is status'
OSDIR="$tmp/none" GUARD=0 run "$binary" security guard status --json | jq -e '(.data.installed | not) and (.data.running | not)' >/dev/null || fail 'status when not installed'

# ---- on ----
run "$binary" security guard on --json | jq -e '.data.already' >/dev/null || fail 'on when running says already'
: > "$LOG"; [[ "$(OSDIR="$tmp/none" GUARD=0 code "$binary" security guard on)" == 2 ]] || fail 'on without --yes is a plan'
! mutated || fail "the plan ran something: $(cat "$LOG")"
: > "$LOG"; OSDIR="$tmp/none" GUARD=0 run "$binary" security guard on --yes >/dev/null
has 'bxos install opensnitch --yes' || fail "on installs opensnitch: $(cat "$LOG")"
has 'sudo systemctl enable --now opensnitchd.service' || fail 'on enables the daemon'
: > "$LOG"; GUARD=0 run "$binary" security guard on --yes >/dev/null; has 'enable --now opensnitchd.service' && ! has 'bxos install' || fail 'on when installed only enables'
jq -e 'select(.kind == "guard.on" and .source == "guard")' "$events" >/dev/null || fail 'on is logged'

# ---- off and the policy lock ----
: > "$LOG"; [[ "$(code "$binary" security guard off)" == 2 ]] && ! mutated || fail 'off without --yes is a plan'
run "$binary" security guard off --yes >/dev/null; has 'sudo systemctl disable --now opensnitchd.service' || fail 'off disables the daemon'
GUARD=0 run "$binary" security guard off --json | jq -e '.data.already' >/dev/null || fail 'off when stopped says already'
mkdir -p "$(dirname "$cfg")"; echo '{"policy":{"name":"Acme dev","locked":["guard"]}}' > "$cfg"
[[ "$(code "$binary" security guard off --yes)" == 4 ]] || fail 'a locked guard cannot be turned off'
{ run "$binary" security guard off --yes 2>&1 || true; } | grep -q 'Acme dev' || fail 'the refusal names the policy'
run "$binary" security guard status --json | jq -e '.data.locked_by == "Acme dev"' >/dev/null || fail 'status shows the lock'
rm -f "$cfg"

# ---- mode ----
run "$binary" security guard mode ask --json | jq -e '.data.already' >/dev/null || fail 'ask is the mode already'
: > "$LOG"; [[ "$(code "$binary" security guard mode block)" == 2 ]] && ! mutated || fail 'mode without --yes is a plan'
cmp -s "$tmp/etc/default-config.json" "$tmp/config.original" || fail 'the plan changed the settings'
run "$binary" security guard mode block --dry-run | grep -q 'DefaultAction to deny' || fail 'the dry run says what changes'
: > "$LOG"; run "$binary" security guard mode block --yes >/dev/null
jq -e '.DefaultAction == "deny" and .DefaultDuration == "once" and .Server.LogFile == "/var/log/opensnitchd.log" and .ProcMonitorMethod == "ebpf"' "$tmp/etc/default-config.json" >/dev/null || fail "block writes deny and keeps the rest: $(cat "$tmp/etc/default-config.json")"
has "sudo install -Dm644" && has 'sudo systemctl try-restart opensnitchd.service' || fail "mode installs and restarts: $(cat "$LOG")"
jq -e '.guard_mode == "block"' "$cfg" >/dev/null || fail 'the mode is kept in security.json'
run "$binary" security guard status --json | jq -e '.data.mode == "block" and .data.default_action == "deny"' >/dev/null || fail 'status shows block'
jq -e 'select(.kind == "guard.mode" and .data.mode == "block")' "$events" >/dev/null || fail 'mode is logged'
run "$binary" security guard mode learn --yes >/dev/null
jq -e '.DefaultAction == "allow"' "$tmp/etc/default-config.json" >/dev/null || fail 'learn allows'
run "$binary" security guard status --json | jq -e '.data.mode == "learn"' >/dev/null || fail 'status shows learn'
: > "$LOG"; run "$binary" security guard mode ask --yes >/dev/null
! has 'sudo install' || fail 'ask after learn writes nothing under /etc'
run "$binary" security guard status --json | jq -e '.data.mode == "ask"' >/dev/null || fail 'status shows ask'
[[ "$(OSDIR="$tmp/none" code "$binary" security guard mode block --yes)" == 4 ]] || fail 'mode without OpenSnitch exits 4'

# ---- profiles set the mode ----
cat > "$tmp/bin/nmcli" <<'FAKE'
#!/usr/bin/env bash
echo "nmcli $*" >> "$LOG"
case "$*" in
	"-t -f NAME,TYPE,DEVICE connection show --active") printf 'HomeNet:802-11-wireless:wlan0\n' ;;
	"connection modify"*|"connection up"*) ;;
	*) exit 10 ;;
esac
FAKE
chmod +x "$tmp/bin/nmcli"
run "$binary" security profile use lockdown --dry-run | grep -q 'security guard mode block --yes' || fail "lockdown sets block mode: $(run "$binary" security profile use lockdown --dry-run)"
! { run "$binary" security profile use home --dry-run | grep -q 'security guard mode'; } || fail 'home keeps ask mode without a step'
: > "$LOG"; run "$binary" security profile use lockdown --yes >/dev/null || fail "profile use: $(cat "$LOG")"
jq -e '.DefaultAction == "deny"' "$tmp/etc/default-config.json" >/dev/null || fail 'the lockdown profile applied block mode'
run "$binary" security guard mode ask --yes >/dev/null

# ---- rules: allow, block, forget ----
[[ "$(code "$binary" security guard allow nosuchprogram --yes)" == 4 ]] || fail 'an unknown program exits 4'
[[ "$(OSDIR="$tmp/none" code "$binary" security guard allow /usr/bin/curl --yes)" == 4 ]] || fail 'rules without OpenSnitch exit 4'
: > "$LOG"; [[ "$(code "$binary" security guard allow /usr/bin/curl example.com)" == 2 ]] && ! mutated || fail 'allow without --yes is a plan'
[[ ! -e "$rules/bxos-app-usr-bin-curl-allow-example.com.json" ]] || fail 'the plan wrote a rule'
run "$binary" security guard allow /usr/bin/curl Example.COM --yes >/dev/null
f="$rules/bxos-app-usr-bin-curl-allow-example.com.json"
jq -e '.name == "bxos-app-usr-bin-curl-allow-example.com" and .enabled and .action == "allow" and .duration == "always" and .precedence
	and .operator.type == "list" and .operator.operand == "list"
	and (.operator.list[] | select(.operand == "process.path") | .data == "/usr/bin/curl" and .type == "simple")
	and (.operator.list[] | select(.operand == "dest.host") | .data == "example.com")' "$f" >/dev/null || fail "allow writes an OpenSnitch rule: $(cat "$f")"
run "$binary" security guard block /usr/bin/curl example.com --yes >/dev/null
[[ -e "$rules/bxos-app-usr-bin-curl-deny-example.com.json" && ! -e "$f" ]] || fail 'block replaces the opposite rule'
run "$binary" security guard block /usr/bin/wget --yes >/dev/null
jq -e '.action == "deny" and .operator.type == "simple" and .operator.operand == "process.path" and .operator.data == "/usr/bin/wget"' "$rules/bxos-app-usr-bin-wget-deny.json" >/dev/null || fail 'a rule without a host is one simple operator'
run "$binary" security guard allow claude --yes >/dev/null
ls "$rules" | grep -q -- '-bin-claude-allow.json$' || fail "a command name is found on the PATH: $(ls "$rules")"
run "$binary" security guard rules --json | jq -e '(.data.rules | map(select(.ours)) | length) == 3 and (.data.rules[] | select(.name == "000-allow-localhost") | (.ours | not))
	and (.data.rules[] | select(.name == "bxos-app-usr-bin-curl-deny-example.com") | .process == "/usr/bin/curl" and .host == "example.com" and .action == "deny")' >/dev/null || fail "rules: $(run "$binary" security guard rules --json)"
[[ "$(code "$binary" security guard forget 000-allow-localhost --yes)" == 4 ]] || fail 'others rules cannot be forgotten'
[[ -e "$rules/000-allow-localhost.json" ]] || fail 'the other rule is still there'
[[ "$(code "$binary" security guard forget bxos-nothing --yes)" == 4 ]] || fail 'an unknown rule exits 4'
: > "$LOG"; [[ "$(code "$binary" security guard forget bxos-app-usr-bin-wget-deny)" == 2 ]] && ! mutated || fail 'forget without --yes is a plan'
run "$binary" security guard forget bxos-app-usr-bin-wget-deny.json --yes >/dev/null
[[ ! -e "$rules/bxos-app-usr-bin-wget-deny.json" ]] || fail 'forget removes the rule'
jq -e 'select(.kind == "guard.rule" and .data.host == "example.com")' "$events" >/dev/null || fail 'rules are logged'
jq -e 'select(.kind == "guard.forget")' "$events" >/dev/null || fail 'forget is logged'

# ---- agents ----
run "$binary" security agents --json | jq -e --arg p "$tmp/bin/claude" '.data.guard_running and (.data.agents[] | select(.id == "claude-code") | .installed and .path == $p and .hosts_allowed == [] and .name == "Claude Code")
	and (.data.agents[] | select(.id == "codex-cli") | .installed) and (.data.agents | length) > 5
	and (.data.agents[0] | has("id") and has("name") and has("path") and has("installed") and has("hosts_allowed") and has("hosts_blocked"))' >/dev/null || fail "agents: $(run "$binary" security agents --json)"
[[ "$(code "$binary" security agents allow nosuchagent example.com --yes)" == 4 ]] || fail 'an unknown agent exits 4'
: > "$LOG"; [[ "$(code "$binary" security agents allow claude api.anthropic.com)" == 2 ]] && ! mutated || fail 'agents allow without --yes is a plan'
run "$binary" security agents allow claude api.anthropic.com --yes >/dev/null
run "$binary" security agents block claude-code pastebin.com --yes >/dev/null
run "$binary" security agents allow Codex api.openai.com --yes >/dev/null
f="$rules/bxos-agent-claude-code-allow-api.anthropic.com.json"
jq -e --arg p "$tmp/lib/claude-code/cli.js" '.action == "allow" and (.operator.list[] | select(.operand == "process.command") | .type == "regexp" and (.data | startswith(".*") and endswith(".*") and contains("cli\\.js"))) and (.operator.list[] | select(.operand == "dest.host") | .data == "api.anthropic.com")' "$f" >/dev/null || fail "agent rule: $(cat "$f" 2>/dev/null)"
run "$binary" security agents --json | jq -e '(.data.agents[] | select(.id == "claude-code") | .hosts_allowed == ["api.anthropic.com"] and .hosts_blocked == ["pastebin.com"])
	and (.data.agents[] | select(.id == "codex-cli") | .hosts_allowed == ["api.openai.com"])' >/dev/null || fail "agents shows the hosts: $(run "$binary" security agents --json)"
run "$binary" security agents block claude api.anthropic.com --yes >/dev/null
[[ ! -e "$f" && -e "$rules/bxos-agent-claude-code-deny-api.anthropic.com.json" ]] || fail 'agents block replaces the allow rule'
jq -e 'select(.kind == "agent.rule" and .data.agent == "claude-code")' "$events" >/dev/null || fail 'agent rules are logged'
jq -e --arg p "$tmp/bin/codex" '(.operator.list[] | select(.operand == "process.path") | .type == "simple" and .data == $p)' "$rules/bxos-agent-codex-cli-allow-api.openai.com.json" >/dev/null || fail 'a native agent matches on its path'
GUARD=0 run "$binary" security agents | grep -q 'App guard: off' || fail 'agents says when the guard is off'
echo "security-guard-test: ok"
