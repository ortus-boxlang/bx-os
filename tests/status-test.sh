#!/usr/bin/env bash
# `bxos status` and the system-aware wizard flags, with a fake pacman. Usage: status-test.sh BINARY
. "$(dirname "$0")/lib/harness.sh"
mkdir -p "$tmp/bin" "$tmp/home"
printf '#!/usr/bin/env bash\nprintf "git\\ncurl\\nhyprland\\nghostty\\nollama\\nclaude-code\\n"\n' > "$tmp/bin/pacman"; chmod +x "$tmp/bin/pacman"
run() { env HOME="$tmp/home" BXOS_CONFIG_HOME="$tmp/cfg" BXOS_ROOT_FS=ext4 SHELL=/usr/bin/zsh PATH="$tmp/bin:$PATH" "$@"; }

# status: detected answers and the missing default apps
run "$binary" status --json | jq -e '.data.detected | map(.id) | (index("terminal") != null)' >/dev/null || fail "status json: $(run "$binary" status --json)"
run "$binary" status --json | jq -e '.data.default_apps_missing | (index("timeshift") != null) and (index("btrfs-assistant") == null)' >/dev/null || fail 'status missing apps (timeshift yes, btrfs-assistant not on ext4)'
run "$binary" status | grep -q 'Default apps not installed:' || fail 'status text'
# full OS mode: the summary line first and full_os in --json
run "$binary" status --json | jq -e '.data.full_os.active == false' >/dev/null || fail 'status: not full OS'
printf '{ "v": 1, "edition": "try", "image": "2026.12.1", "arch": "x86_64", "snapshot": "2026-12-01" }' > "$tmp/full-os.json"
run env BXOS_FULL_OS_FILE="$tmp/full-os.json" "$binary" status | head -1 | grep -qx 'Try BxOS image 2026.12.1, packages from 2026-12-01' || fail 'status: the full OS line'
run env BXOS_FULL_OS_FILE="$tmp/full-os.json" "$binary" status --json | jq -e '.data.full_os.edition == "try"' >/dev/null || fail 'status --json full_os'

# init --from-system --print-answers: what the machine has, as wizard answers
run "$binary" init --from-system --print-answers --json | jq -e '.data.answers.terminal == "ghostty" and (.data.answers.ai_agents | index("claude-code") != null)' >/dev/null || fail "from-system: $(run "$binary" init --from-system --print-answers --json)"
# the Theme page starts from what the desktop has now: theme.json
mkdir -p "$tmp/cfg/bxos"; echo '{"name":"nord","mode":"theme"}' > "$tmp/cfg/bxos/theme.json"
run "$binary" init --from-system --print-answers --json | jq -e '.data.answers.theme_name == "nord" and (.data.answers | has("bar_layout") | not) and (.data.answers | has("appgrid_style") | not)' >/dev/null || fail "theme prefill: $(run "$binary" init --from-system --print-answers --json)"
echo "status-test ok"
