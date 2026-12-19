#!/usr/bin/env bash
# `bxos security overview|baseline|report|privacy|secrets|policy|timeline|rules` with a fake firewall-cmd, systemctl, lsblk, nmcli, pw-dump,
# ssh-keygen, git, curl, arch-audit, OpenSnitch folder and sudo, in a fake HOME. Usage: security-policy-test.sh BINARY
. "$(dirname "$0")/lib/harness.sh"
mkdir -p "$tmp/bin" "$tmp/home/.config/bxos" "$tmp/etc/rules" "$tmp/nm" "$tmp/ssh/sshd_config.d" "$tmp/sudoers" "$tmp/pam"; export LOG="$tmp/log"; : > "$LOG"
stub_sudo_log
stub_id
stub pacman 'echo "pacman $*" >> "$LOG"; case "$1" in -Q) exit 1 ;; esac'
# systemctl: sshd when SSHD=1, opensnitchd when GUARD=1 (default), osqueryd when OSQ=1
stub systemctl 'echo "systemctl $*" >> "$LOG"; if [[ "$1" == is-active ]]; then for u in "$@"; do case "$u" in
	sshd.service) [[ "${SSHD:-0}" == 1 ]] && exit 0 || exit 3 ;;
	opensnitchd.service) [[ "${GUARD:-1}" == 1 ]] && exit 0 || exit 3 ;;
	osqueryd.service) [[ "${OSQ:-0}" == 1 ]] && exit 0 || exit 3 ;;
esac; done; exit 3; fi; exit 0'
stub opensnitchd 'exit 0'
# firewall-cmd: the default zone is kept in $tmp/zone, ipsets in $tmp/ipsets, the drop zone's sources in $tmp/dropsrc
echo public > "$tmp/zone"; : > "$tmp/ipsets"; : > "$tmp/dropsrc"
cat > "$tmp/bin/firewall-cmd" <<'FAKE'
#!/usr/bin/env bash
echo "firewall-cmd $*" >> "$LOG"
if [[ "${FW_RUNNING:-1}" != 1 ]]; then echo "not running"; exit 252; fi
d="$(dirname "$LOG")"
case "$*" in
	--state) echo running ;;
	--get-default-zone) cat "$d/zone" ;;
	--get-active-zones) printf 'home\n  interfaces: wlan0\n' ;;
	--get-zones) echo "block dmz drop external home internal public trusted work" ;;
	"--zone="*" --list-all") printf '%s\n  target: default\n  interfaces: \n  services: ssh\n  ports: \n' "${1#--zone=}" ;;
	--set-default-zone=*) echo "${1#--set-default-zone=}" > "$d/zone"; echo success ;;
	"--permanent --get-ipsets") cat "$d/ipsets" ;;
	"--permanent --new-ipset=bxos-blocked"*) echo bxos-blocked > "$d/ipsets"; echo success ;;
	"--permanent --delete-ipset=bxos-blocked") : > "$d/ipsets"; echo success ;;
	"--permanent --zone=drop --query-source=ipset:bxos-blocked") grep -q bxos-blocked "$d/dropsrc" ;;
	"--permanent --zone=drop --add-source=ipset:bxos-blocked") echo ipset:bxos-blocked > "$d/dropsrc"; echo success ;;
	"--permanent --zone=drop --remove-source=ipset:bxos-blocked") : > "$d/dropsrc"; echo success ;;
	"--permanent --ipset=bxos-blocked --add-entries-from-file="*) f="${3#--add-entries-from-file=}"; [[ -s "$f" ]] || exit 1; echo success ;;
	--reload) echo success ;;
	*) echo "unknown: $*" >&2; exit 2 ;;
esac
FAKE
# lsblk: the root file system is on LUKS2
stub lsblk 'echo '"'"'{"blockdevices":[{"name":"sda","type":"disk","fstype":null,"fsver":null,"mountpoints":[null],"pkname":null,"children":[{"name":"sda2","type":"part","fstype":"crypto_LUKS","fsver":"2","mountpoints":[null],"pkname":"sda","children":[{"name":"root","type":"crypt","fstype":"btrfs","fsver":null,"mountpoints":["/"],"pkname":"sda2"}]}]}]}'"'"
cat > "$tmp/bin/nmcli" <<'FAKE'
#!/usr/bin/env bash
echo "nmcli $*" >> "$LOG"
case "$*" in
	"-t -f NAME,TYPE,DEVICE connection show --active") printf 'lo:loopback:lo\nHomeNet:802-11-wireless:wlan0\n' ;;
	"-g ipv4.dns,ipv6.dns connection show HomeNet") echo "1.1.1.1 1.0.0.1" ;;
	"general reload") ;;
	*) exit 10 ;;
esac
FAKE
# pw-dump: Zoom takes the microphone, Firefox the camera, OBS a screen cast; cava reads the speakers (not listed)
cat > "$tmp/bin/pw-dump" <<'FAKE'
#!/usr/bin/env bash
cat <<'J'
[
 {"id":40,"type":"PipeWire:Interface:Node","info":{"state":"running","props":{"media.class":"Audio/Source","node.name":"alsa_input.usb-mic"}}},
 {"id":41,"type":"PipeWire:Interface:Node","info":{"state":"running","props":{"media.class":"Video/Source","node.name":"v4l2_input.usb-cam"}}},
 {"id":42,"type":"PipeWire:Interface:Node","info":{"state":"running","props":{"media.class":"Video/Source","node.name":"xdph-streaming-0","application.name":"xdg-desktop-portal-hyprland"}}},
 {"id":60,"type":"PipeWire:Interface:Node","info":{"state":"running","props":{"media.class":"Audio/Sink","node.name":"alsa_output.speakers"}}},
 {"id":50,"type":"PipeWire:Interface:Node","info":{"state":"running","props":{"media.class":"Stream/Input/Audio","application.name":"Zoom","application.process.binary":"zoom","application.process.id":"1234"}}},
 {"id":51,"type":"PipeWire:Interface:Node","info":{"state":"running","props":{"media.class":"Stream/Input/Video","application.name":"Firefox","application.process.binary":"firefox"}}},
 {"id":52,"type":"PipeWire:Interface:Node","info":{"state":"running","props":{"media.class":"Stream/Input/Video","application.process.binary":"obs"}}},
 {"id":53,"type":"PipeWire:Interface:Node","info":{"state":"running","props":{"media.class":"Stream/Input/Audio","application.name":"cava"}}},
 {"id":70,"type":"PipeWire:Interface:Link","info":{"output-node-id":40,"input-node-id":50}},
 {"id":71,"type":"PipeWire:Interface:Link","info":{"output-node-id":41,"input-node-id":51}},
 {"id":72,"type":"PipeWire:Interface:Link","info":{"output-node-id":42,"input-node-id":52}},
 {"id":73,"type":"PipeWire:Interface:Link","info":{"output-node-id":60,"input-node-id":53}}
]
J
FAKE
# ssh-keygen -y -P "" -f KEY: opens (exit 0, prints the public key) only for a key file with NOPASS in it
stub ssh-keygen 'echo "ssh-keygen $*" >> "$LOG"; key="${@: -1}"; [[ "$1" == -y && " $* " == *" -P "* ]] && grep -q NOPASS "$key" && { echo "ssh-ed25519 PUBLICKEYDATA dev"; exit 0; }; echo "incorrect passphrase" >&2; exit 1'
stub git 'case "$*" in "config --global --get commit.gpgsign") echo true ;; "config --global --get gpg.format") echo ssh ;; "config --global --get user.signingkey") echo "~/.ssh/id_ed25519.pub" ;; *) exit 1 ;; esac'
# curl: a zone file for -o, a policy for $tmp/web/NAME
mkdir -p "$tmp/web"
cat > "$tmp/bin/curl" <<'FAKE'
#!/usr/bin/env bash
echo "curl $*" >> "$LOG"
out=""; url="${@: -1}"
while [[ $# -gt 0 ]]; do [[ "$1" == -o ]] && { out="$2"; shift; }; shift; done
if [[ -n "$out" ]]; then printf '1.2.3.0/24\n5.6.0.0/16\n' > "$out"; exit 0; fi
f="$(dirname "$LOG")/web/${url##*/}"; [[ -f "$f" ]] && cat "$f" || exit 22
FAKE
cat > "$tmp/bin/arch-audit" <<'FAKE'
#!/usr/bin/env bash
case "$*" in
	--help) echo "Usage: arch-audit [OPTIONS]"; echo "      --show-cve    Print the CVE numbers" ;;
	--show-cve) printf "curl is affected by multiple issues. (CVE-2023-38545). High risk! Update to at least 8.5.0-1!\n" ;;
esac
FAKE
chmod +x "$tmp/bin"/*
cat > "$tmp/etc/default-config.json" <<'J'
{ "Server": { "Address": "unix:///tmp/osui.sock" }, "DefaultAction": "allow", "DefaultDuration": "once" }
J
# a system upgrade 2 days before "now" (2026-12-19)
now=1797638400
printf '[2026-12-17T10:00:00+0000] [PACMAN] starting full system upgrade\n' > "$tmp/pacman.log"
cat > "$tmp/home/.config/bxos/screensaver.json" <<'J'
{"enabled":true,"screensaver":150,"lock":300}
J
run() { env BXOS_SELF="$binary" HOME="$tmp/home" USER=dev PATH="$tmp/bin:$PATH" LOG="$LOG" SSHD="${SSHD:-0}" GUARD="${GUARD:-1}" OSQ="${OSQ:-0}" FW_RUNNING="${FW_RUNNING:-1}" \
	BXOS_OPENSNITCH_DIR="$tmp/etc" BXOS_NM_CONF_DIR="$tmp/nm" BXOS_SSH_DIR="$tmp/ssh" BXOS_SUDOERS_DIR="$tmp/sudoers" BXOS_PAM_DIR="$tmp/pam" \
	BXOS_PACMAN_LOG="$tmp/pacman.log" BXOS_NOW_EPOCH="${NOW:-$now}" XDG_RUNTIME_DIR="$tmp/run" "$@"; }
has() { grep -qF -- "$1" "$LOG"; }
events="$tmp/home/.local/state/bxos/security-events.jsonl"
cfg="$tmp/home/.config/bxos/security.json"
state="$tmp/home/.local/state/bxos"

# ---- usage ----
[[ "$(code "$binary" security overview extra)" == 2 ]] || fail 'overview takes no words'
[[ "$(code "$binary" security policy nonsense)" == 2 ]] || fail 'policy usage exits 2'
[[ "$(code "$binary" security privacy mac purple)" == 2 ]] || fail 'an unknown MAC mode exits 2'
[[ "$(code "$binary" security rules nonsense)" == 2 ]] || fail 'rules usage exits 2'
[[ "$(code "$binary" security secrets extra)" == 2 ]] || fail 'secrets takes no words'

# ---- overview ----
mkdir -p "$state"; echo '{"projects":{"at":"2026-12-18T10:00:00","engine":"gitleaks","status":"clean","findings":[]}}' > "$state/security-scan.json"
j="$(run "$binary" security overview --json)"
echo "$j" | jq -e '.data.checks | length == 9 and (map(.weight) | add) == 100' >/dev/null || fail "overview has 9 checks weighing 100: $j"
echo "$j" | jq -e '.data.checks | map(select(.ok | not) | .id) == ["vulns"]' >/dev/null || fail "only the vulnerability check fails before a vulns run: $j"
echo "$j" | jq -e '.data.score == 90 and (.data.checks[] | select(.id == "vulns") | .fix == "bxos security vulns")' >/dev/null || fail "score 90 and the fix runs vulns: $j"
echo "$j" | jq -e '.data.tiles | (.firewall.running and .firewall.default_zone == "public" and .guard.running and .disk.encrypted
	and .scan.areas.projects.status == "clean" and (.signin.ssh_server | not) and .privacy.dns == "cloudflare" and .privacy.mac == "default" and .secrets.scanned)' >/dev/null || fail "overview tiles: $j"
run "$binary" security vulns >/dev/null
run "$binary" security overview --json | jq -e '.data.score == 90 and (.data.checks[] | select(.id == "vulns") | (.ok | not) and .fix == "bxos system update")' >/dev/null || fail 'a fixed vulnerability waiting fails the check with the update fix'
grep -q 'arch-audit' "$LOG" && fail 'the overview ran arch-audit'
SSHD=1 run "$binary" security overview --json | jq -e '.data.score == 80 and (.data.checks[] | select(.id == "ssh") | .detail == "on and takes passwords")' >/dev/null || fail 'an SSH server with passwords fails'
echo "PasswordAuthentication no" > "$tmp/ssh/sshd_config.d/10-keys.conf"; echo "PasswordAuthentication yes" > "$tmp/ssh/sshd_config"
SSHD=1 run "$binary" security overview --json | jq -e '.data.checks[] | select(.id == "ssh") | .ok' >/dev/null || fail 'an SSH server with keys only passes (the .d file wins)'
NOW=$((now + 30 * 86400)) run "$binary" security overview --json | jq -e '.data.checks[] | select(.id == "updates") | (.ok | not) and .fix == "bxos system update"' >/dev/null || fail 'an upgrade 32 days ago fails'
touch "$tmp/sudoers/50-bxos-nopasswd"
run "$binary" security overview --json | jq -e '.data.checks[] | select(.id == "sudo") | .ok | not' >/dev/null || fail 'passwordless sudo fails'
rm "$tmp/sudoers/50-bxos-nopasswd"
echo '{"projects":{"at":"x","engine":"gitleaks","status":"found","findings":[{"kind":"secret","file":"/p/a","line":3,"rule":"aws"}]}}' > "$state/security-scan.json"
run "$binary" security overview --json | jq -e '.data.tiles.secrets.leaked == 1 and (.data.checks[] | select(.id == "secrets") | .ok | not)' >/dev/null || fail 'a found secret fails'
GUARD=0 FW_RUNNING=0 run "$binary" security overview --json | jq -e '[.data.checks[] | select(.id == "firewall" or .id == "guard") | .ok] == [false, false]' >/dev/null || fail 'firewall and guard off fail'
run "$binary" security overview | grep -q 'Security score: ' || fail 'the overview prints the score'

# ---- baseline and report ----
stub osqueryd 'exit 0'
OSQ=1 run "$binary" security baseline --json | jq -e '.data.checks | length == 9' >/dev/null || fail 'baseline has the checks'
OSQ=1 run "$binary" security baseline --json | jq -e '.data.agents[] | select(.id == "osquery") | .installed and .running' >/dev/null || fail 'baseline finds osquery'
run "$binary" security baseline --json | jq -e '.data.agents[] | select(.id == "mdatp") | .installed | not' >/dev/null || fail 'no Defender here'
run "$binary" security report --out="$tmp/report.json" | grep -qF "$tmp/report.json" || fail 'report prints its path'
jq -e '.generated_at and .hostname and (.score | type == "number") and (.baseline.checks | length == 9) and (.vulns.rows | length == 1) and (.agents | length == 5)' "$tmp/report.json" >/dev/null || fail "report contents: $(cat "$tmp/report.json")"
run "$binary" security report >/dev/null; ls "$tmp/home"/bxos-security-report-*.json >/dev/null 2>&1 || fail 'report goes to the home folder by default'
rm -f "$tmp/home"/bxos-security-report-*.json

# ---- privacy ----
j="$(run "$binary" security privacy --json)"
echo "$j" | jq -e '.data.dns.provider == "cloudflare" and .data.dns.connections[0].connection == "HomeNet" and .data.mac == "default" and (.data.ai | has("cloud_agents"))' >/dev/null || fail "privacy: $j"
run "$binary" security privacy devices --json | jq -e '[.data.devices[] | .kind + ":" + .app] | sort == ["camera:Firefox","microphone:Zoom","screen:obs"]' >/dev/null || fail "devices: $(run "$binary" security privacy devices --json)"
: > "$LOG"; [[ "$(code "$binary" security privacy mac random)" == 2 ]] || fail 'mac without --yes is a plan'
[[ ! -e "$tmp/nm/90-bxos-mac.conf" ]] && ! has 'nmcli general reload' || fail 'the plan changed something'
run "$binary" security privacy mac random --yes >/dev/null
grep -q '^wifi.scan-rand-mac-address=yes' "$tmp/nm/90-bxos-mac.conf" && grep -q '^wifi.cloned-mac-address=random' "$tmp/nm/90-bxos-mac.conf" || fail "mac random writes the file: $(cat "$tmp/nm/90-bxos-mac.conf")"
has 'nmcli general reload' && has 'sudo install -Dm644' || fail 'mac installs with sudo and reloads NetworkManager'
run "$binary" security privacy --json | jq -e '.data.mac == "random"' >/dev/null || fail 'privacy reads the MAC mode'
run "$binary" security privacy mac random --json | jq -e '.data.already' >/dev/null || fail 'the same mode again says already'
run "$binary" security privacy mac stable --yes >/dev/null; grep -q 'cloned-mac-address=stable' "$tmp/nm/90-bxos-mac.conf" || fail 'mac stable'
run "$binary" security privacy mac off --yes >/dev/null; [[ ! -e "$tmp/nm/90-bxos-mac.conf" ]] || fail 'mac off removes the file'
jq -e 'select(.kind == "privacy.mac")' "$events" >/dev/null || fail 'mac changes are logged'

# ---- secrets ----
mkdir -p "$tmp/home/.ssh" "$tmp/home/Projects/app/sub" "$tmp/home/.local/share/bxos/secrets"
echo "KEY NOPASS" > "$tmp/home/.ssh/id_ed25519"; echo "ssh-ed25519 AAAA dev" > "$tmp/home/.ssh/id_ed25519.pub"
echo "KEY ENCRYPTED" > "$tmp/home/.ssh/id_rsa"
printf 'OPENAI_API_KEY=sk-envsecretvalue0000000000\nDEBUG=1\nEMPTY_TOKEN=\nexport DB_PASSWORD="hunter2value"\n' > "$tmp/home/Projects/app/.env"
printf 'NAME=x\n' > "$tmp/home/Projects/app/sub/.env.local"
printf 'ls\nexport GH=ghp_abcdefghijklmnopqrstuvwxyz0123\ncd /\ncurl -H "x-api-key: sk-ant-api03-aaaaaaaaaaaaaaaaaaaaaaaa"\n' > "$tmp/home/.bash_history"
printf 'vaultsecretvalue' > "$tmp/home/.local/share/bxos/secrets/ANTHROPIC_API_KEY"
j="$(run "$binary" security secrets --json)"
echo "$j" | jq -e '.data.vault.keys | map(.name) == ["ANTHROPIC_API_KEY"]' >/dev/null || fail "vault names: $j"
echo "$j" | jq -e '.data.ssh_keys | map({(.name): .has_passphrase}) | add == {"id_ed25519": false, "id_rsa": true}' >/dev/null || fail "ssh keys: $j"
echo "$j" | jq -e '.data.ssh_keys[] | select(.name == "id_ed25519") | .type == "ssh-ed25519"' >/dev/null || fail 'the key type comes from the .pub file'
echo "$j" | jq -e '.data.signing == {"available": true, "enabled": true, "format": "ssh", "key_set": true}' >/dev/null || fail "signing: $j"
echo "$j" | jq -e --arg f "$tmp/home/Projects/app/.env" '.data.env_files == [{"file": $f, "names": ["OPENAI_API_KEY", "DB_PASSWORD"]}]' >/dev/null || fail "env files: $j"
echo "$j" | jq -e '.data.history[0].lines == [2, 4] and (.data.history[0].rules | sort) == ["anthropic-key", "github-token"]' >/dev/null || fail "history: $j"
echo "$j" | jq -e '.data.issues == 3' >/dev/null || fail "issues: $j"
all="$(run "$binary" security secrets --json; run "$binary" security secrets)"
for v in PUBLICKEYDATA envsecretvalue hunter2value ghp_abc sk-ant-api03 vaultsecretvalue; do [[ "$all" != *"$v"* ]] || fail "a secret value was printed: $v"; done
run "$binary" security secrets | grep -q 'id_ed25519.*no passphrase' || fail 'the text says which key has no passphrase'

# ---- policy: apply from a file ----
cat > "$tmp/acme.json" <<'J'
{ "version": 1, "name": "Acme dev", "firewall": { "on": true, "default_zone": "work" }, "ssh_server": false, "guard": { "mode": "block" },
  "screen_lock_max_minutes": 3, "block_countries": ["CN", "ru"], "locked": ["firewall", "ssh_server", "screen_lock"] }
J
echo '{"version":2,"name":"x"}' > "$tmp/bad.json"
[[ "$(code "$binary" security policy apply "$tmp/bad.json")" == 2 ]] || fail 'version 2 is refused'
echo '{"version":1,"name":"x","locked":["everything"]}' > "$tmp/bad.json"
{ run "$binary" security policy apply "$tmp/bad.json" 2>&1 || true; } | grep -q 'everything' || fail 'an unknown lock key is named'
echo '{"version":1,"name":"x","block_countries":["china"]}' > "$tmp/bad.json"
[[ "$(code "$binary" security policy apply "$tmp/bad.json")" == 2 ]] || fail 'a bad country code is refused'
[[ "$(code "$binary" security policy apply "$tmp/none.json")" == 4 ]] || fail 'a missing file exits 4'
[[ "$(code "$binary" security policy apply http://example.com/acme.json)" == 2 ]] || fail 'a plain http URL is refused'
SSHD=1; export SSHD
: > "$LOG"; [[ "$(code "$binary" security policy apply "$tmp/acme.json")" == 2 ]] || fail 'apply without --yes is a plan'
! has 'sudo ' || fail "the plan ran something: $(cat "$LOG")"
! jq -e '.policy.name' "$cfg" >/dev/null 2>&1 || fail 'the plan recorded the policy'
plan="$(run "$binary" security policy apply "$tmp/acme.json" 2>&1 || true)"
for want in 'firewall.default_zone: public -> work' 'ssh_server: on -> off' 'guard: ask mode -> block mode' 'screen_lock: 5 min -> within 3 min' 'block_countries: none -> cn ru' 'cn-aggregated.zone' 'locks firewall, ssh_server, screen_lock'; do
	[[ "$plan" == *"$want"* ]] || fail "the plan shows $want: $plan"
done
{ run "$binary" security policy apply "$tmp/acme.json" --json || true; } | jq -e '.exit == 2 and (.data.changes | length == 5)' >/dev/null || fail 'the plan has the five changes as JSON'
: > "$LOG"; run "$binary" security policy apply "$tmp/acme.json" --yes >/dev/null || fail "apply --yes: $(cat "$LOG")"
[[ "$(cat "$tmp/zone")" == work ]] || fail 'the default zone is work'
has 'sudo systemctl disable --now sshd.service' || fail 'the SSH server is turned off'
jq -e '.DefaultAction == "deny"' "$tmp/etc/default-config.json" >/dev/null || fail 'App guard is in block mode'
jq -e '.lock == 180' "$tmp/home/.config/bxos/screensaver.json" >/dev/null || fail "the screen lock is 3 minutes: $(cat "$tmp/home/.config/bxos/screensaver.json")"
has 'sudo firewall-cmd --permanent --new-ipset=bxos-blocked --type=hash:net' && has 'https://www.ipdeny.com/ipblocks/data/aggregated/ru-aggregated.zone' \
	&& has 'sudo firewall-cmd --permanent --zone=drop --add-source=ipset:bxos-blocked' && has 'sudo firewall-cmd --reload' || fail "the countries are blocked: $(cat "$LOG")"
[[ "$(grep -c -- '^sudo firewall-cmd --permanent --ipset=bxos-blocked --add-entries-from-file=' "$LOG")" == 2 ]] || fail 'one zone file per country'
ls /tmp/bxos-zone-* >/dev/null 2>&1 && fail 'the zone files were left behind'
jq -e '.policy.name == "Acme dev" and .policy.source and .policy.applied_at and .policy.locked == ["firewall","ssh_server","screen_lock"] and .policy.data.version == 1' "$cfg" >/dev/null || fail "the policy is recorded: $(cat "$cfg")"
jq -e 'select(.kind == "policy.apply")' "$events" >/dev/null || fail 'apply is logged'

# ---- locks ----
[[ "$(code "$binary" security firewall off --yes)" == 4 ]] || fail 'a locked firewall cannot be turned off'
{ run "$binary" security firewall off --yes 2>&1 || true; } | grep -q 'Acme dev' || fail 'the refusal names the policy'
[[ "$(SSHD=0 code "$binary" security ssh-server on --yes)" == 4 ]] || fail 'a locked SSH server cannot be turned on'
[[ "$(code "$binary" security ssh-server off)" == 2 ]] || fail 'turning it off is still a plan'
[[ "$(code "$binary" screensaver set lock=0 --yes)" == 4 ]] || fail 'a locked screen lock cannot be turned off'
[[ "$(code "$binary" screensaver set lock=600 --yes)" == 4 ]] || fail 'a locked screen lock cannot be longer'
[[ "$(code "$binary" screensaver set lock=170 --yes)" == 0 ]] || fail 'a shorter screen lock is fine'

# ---- status and drift ----
SSHD=0; export SSHD
j="$(run "$binary" security policy status --json)"
echo "$j" | jq -e '.data.active and .data.name == "Acme dev" and .data.locked == ["firewall","ssh_server","screen_lock"] and .data.drift == []' >/dev/null || fail "status without drift: $j"
echo home > "$tmp/zone"
run "$binary" security policy status --json | jq -e '.data.drift == [{"key":"firewall.default_zone","have":"home","want":"work"}]' >/dev/null || fail "drift: $(run "$binary" security policy status --json)"
run "$binary" security policy status | grep -q 'drift: firewall.default_zone is home' || fail 'status prints the drift'
echo work > "$tmp/zone"

# ---- apply from a URL, again: nothing to change ----
cp "$tmp/acme.json" "$tmp/web/acme.json"
: > "$LOG"; run "$binary" security policy apply https://example.com/acme.json --yes --json | jq -e '.ok and .data.changes == []' >/dev/null || fail "apply from a URL with nothing to change: $(cat "$LOG")"
has 'curl -fsSL --proto =https --max-time 30 https://example.com/acme.json' || fail 'the URL is fetched with curl, https only'
[[ "$(code "$binary" security policy apply https://example.com/missing.json)" == 4 ]] || fail 'a URL that fails exits 4'

# ---- export ----
run "$binary" security policy export --out="$tmp/export.json" | grep -qF "$tmp/export.json" || fail 'export prints the path'
jq -e '.version == 1 and .firewall.on and .firewall.default_zone == "work" and .ssh_server == false and .guard.mode == "block" and .screen_lock_max_minutes == 3 and .block_countries == ["cn","ru"] and .locked == []' "$tmp/export.json" >/dev/null || fail "export: $(cat "$tmp/export.json")"
run "$binary" security policy export | jq -e '.version == 1' >/dev/null || fail 'export prints the policy without --out'

# ---- clear ----
[[ "$(code "$binary" security policy clear)" == 2 ]] || fail 'clear without --yes is a plan'
jq -e '.policy.name == "Acme dev"' "$cfg" >/dev/null || fail 'the plan kept the policy'
run "$binary" security policy clear --yes >/dev/null
jq -e '.policy == {}' "$cfg" >/dev/null || fail 'clear removes the policy'
[[ "$(code "$binary" security firewall off)" == 2 ]] || fail 'without the policy, firewall off is a plan again'
run "$binary" security policy status --json | jq -e '.data.active | not' >/dev/null || fail 'status after clear'
run "$binary" security policy clear --json | jq -e '.data.already' >/dev/null || fail 'clear twice says already'

# ---- defaults ----
plan="$(run "$binary" security policy defaults --dry-run)"
[[ "$plan" == *'firewall.default_zone: work -> public'* && "$plan" == *'guard: block mode -> ask mode'* && "$plan" == *'BxOS recommended'* ]] || fail "defaults plan: $plan"
[[ "$plan" != *ssh_server* ]] || fail 'the SSH server is off already'
: > "$LOG"; run "$binary" security policy defaults --yes >/dev/null
[[ "$(cat "$tmp/zone")" == public ]] && jq -e '.policy.name == "BxOS recommended" and .policy.source == "defaults" and .policy.locked == []' "$cfg" >/dev/null || fail 'defaults applies the recommended policy'
jq -e '.policy.data.block_countries == null' "$cfg" >/dev/null || fail 'the recommended policy blocks no country'
grep -q 'delete-ipset=bxos-blocked' "$LOG" || fail 'a policy without countries removes the old block'

# ---- timeline ----
run "$binary" security timeline --json | jq -e '.data.count >= 5 and (.data.events | .[0].at >= .[-1].at)' >/dev/null || fail 'timeline, newest first'
run "$binary" security timeline --count=2 --json | jq -e '.data.count == 2' >/dev/null || fail 'timeline --count'
run "$binary" security timeline --since=2999-01-01 --json | jq -e '.data.count == 0' >/dev/null || fail 'timeline --since in the future'
run "$binary" security timeline --since=1h --json | jq -e '.data.count >= 5' >/dev/null || fail 'timeline --since=1h'
[[ "$(code "$binary" security timeline --since=yesterday)" == 2 ]] || fail 'a bad --since exits 2'
[[ "$(code "$binary" security timeline --count=0)" == 2 ]] || fail 'a bad --count exits 2'
run "$binary" security timeline | grep -q 'policy' || fail 'the timeline prints the events'

# ---- rules ----
run "$binary" security rules --json | jq -e '[.data.rules[] | select(.on | not) | .name] == ["big-upload"] and (.data.rules | length == 6)' >/dev/null || fail 'rules: all on but big-upload'
[[ "$(code "$binary" security rules on big-upload)" == 2 ]] || fail 'rules on without --yes is a plan'
run "$binary" security rules on big-upload --yes >/dev/null; jq -e '.rules["big-upload"] == true' "$cfg" >/dev/null || fail 'rules on writes security.json'
run "$binary" security rules off secret --yes >/dev/null
run "$binary" security rules list --json | jq -e '[.data.rules[] | select(.on | not) | .name] == ["secret"]' >/dev/null || fail 'rules list reads the choices'
run "$binary" security rules off secret --json | jq -e '.data.already' >/dev/null || fail 'the same state says already'
[[ "$(code "$binary" security rules on nope --yes)" == 4 ]] || fail 'an unknown rule exits 4'
jq -e 'select(.kind == "rule.on")' "$events" >/dev/null || fail 'rule changes are logged'

echo "security-policy-test: ok"
