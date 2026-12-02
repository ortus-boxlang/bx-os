#!/usr/bin/env bash
# `bxrig init`: answers file in, ordinary commands out (a fake bxrig and git record them), plus the wizard in a pty. Usage: init-test.sh BINARY
. "$(dirname "$0")/lib/harness.sh"
mkdir -p "$tmp/bin" "$tmp/home"
export LOG="$tmp/log"; : > "$LOG"
# the fake "bxrig": records its arguments, fails on `setup shell` when FAIL_SHELL is set
cat > "$tmp/self" <<'FAKE'
#!/usr/bin/env bash
echo "bxrig $*" >> "$LOG"
[[ -n "${FAIL_SHELL:-}" && "$1 $2" == "setup shell" ]] && { echo "boom"; exit 3; }
[[ -n "${FAIL_KEY:-}" && "$1 $2" == "secrets set" ]] && exit 4
echo "ok $1 $2"
FAKE
printf '#!/usr/bin/env bash\necho "git $*" >> "$LOG"\n' > "$tmp/bin/git"
chmod +x "$tmp/self" "$tmp/bin/git"
run() { env BXRIG_CONFIG_HOME="$tmp/cfg" BXRIG_STATE_HOME="$tmp/state" BXRIG_SELF="$tmp/self" HOME="$tmp/home" PATH="$tmp/bin:$PATH" LOG="$LOG" "$@"; }
code() { set +e; run "$@" >/dev/null 2>&1; local c=$?; set -e; echo "$c"; }
cat > "$tmp/a.json" <<'JSON'
{"layout":"scrolling","terminal":"ghostty","terminals_extra":["kitty"],"shell":"zsh","mac_keys":true,
 "ai_orchestrators":["pane"],"git_name":"Ada Lovelace","git_email":"ada@example.com","vpn":["tailscale","nordvpn"],"databases":["postgres"],"ssh_key":true,"toolchains":["python"]}
JSON

# no --yes: the plan, exit 2, nothing run
[[ "$(code "$binary" init --answers="$tmp/a.json")" == 2 ]] || fail 'no --yes exits 2'
[[ ! -s "$LOG" ]] || fail 'the plan ran something'
run "$binary" init --answers="$tmp/a.json" --dry-run --json | jq -e '.ok and (.data.steps | map(.id) == ["key-style","hyprland","terminal","icons","shell","xremap","toolchain-python","toolchain-rust","java","runner-apps","apps","vpn-nordvpn","default-terminal","db-postgres","launcher-setup","launcher","menu","git-name","git-email","ssh-key","gestures","boot-splash","login-screen","session"]) and (.data.pending == [])' >/dev/null || fail 'dry-run --json plan'
[[ ! -s "$LOG" ]] || fail 'dry-run ran something'

# --yes: every step runs in order; our own commands get --yes, git does not
run "$binary" init --answers="$tmp/a.json" --yes --json | jq -e '.ok and (.data.done | length == 24) and (.data.failed | length == 0)' >/dev/null || fail 'init --yes --json'
expected='bxrig keys style mac --keyboard=pc --yes
bxrig setup hyprland --terminal=ghostty --yes
bxrig setup terminal --default=ghostty --also=kitty --yes
bxrig appearance icons bxrig --yes
bxrig setup shell --shell=zsh --yes
bxrig setup xremap --yes
bxrig profile-install python --yes
bxrig java setup --versions=25 --yes
bxrig install vicinae libinput-gestures bluez --yes
bxrig install tailscale nordvpn --yes
bxrig vpn nordvpn setup --yes
bxrig default terminal ghostty --yes
bxrig db start postgres --yes
bxrig launcher setup --yes
bxrig runner set vicinae --yes
bxrig runner menu-set vicinae --yes
git config --global user.name Ada Lovelace
git config --global user.email ada@example.com
bxrig ssh key --email=ada@example.com --yes
bxrig input gestures --yes
bxrig setup boot --yes
bxrig login enable --yes
bxrig session set bxrig --yes'
[[ "$(cat "$LOG")" == "$expected" ]] || fail "commands run were: $(cat "$LOG")"

# the wizard's answers: an older file with one VPN as a string still works, and Kilo and Pi are agents like the rest
printf '{"vpn":"tailscale","ai_agents":["kilo-cli"],"ai_default":"pi-agent"}' > "$tmp/old.json"
run "$binary" init --answers="$tmp/old.json" --dry-run --json | jq -e '.ok and ([.data.steps[] | select(.id=="apps") | .title] | .[0] | test("tailscale")) and ([.data.steps[].id] | index("vpn-nordvpn") == null)' >/dev/null || fail 'old string vpn'
# the agents are packages of the welcome stage
run "$binary" welcome --answers="$tmp/old.json" --dry-run --json | jq -e '.ok and ([.data.steps[] | select(.id=="welcome-apps") | .title] | .[0] | test("kilo-cli") and test("pi-agent"))' >/dev/null || fail 'the new agents'

# a name that is not in this system's catalog is taken out of the apps step and reported as skipped; the others still install
printf '{"ai_orchestrators":["pane","not-an-app-xyz"]}' > "$tmp/unk.json"
run "$binary" welcome --answers="$tmp/unk.json" --dry-run --json | jq -e '.ok and ([.data.steps[] | select(.id=="welcome-apps") | .argv | index("not-an-app-xyz")] | .[0] == null) and ([.data.steps[] | select(.id=="welcome-apps") | .argv | index("pane")] | .[0] != null) and (.data.skipped | map(.id) | index("not-an-app-xyz") != null)' >/dev/null || fail 'an unknown app is dropped from the install and reported as skipped'

# a failing step is reported and the rest still run: exit 7 (some done, one failed), nothing skipped
: > "$LOG"
rc=0; FAIL_SHELL=1 run "$binary" init --answers="$tmp/a.json" --yes --json > "$tmp/out.json" || rc=$?
[[ "$rc" == 7 ]] || fail "exit was $rc, wanted 7"
jq -e '(.data.done | map(.id) | index("terminal") != null) and (.data.failed | map(.id) == ["shell"]) and (.data.skipped | length == 0)' "$tmp/out.json" >/dev/null || fail "failure report: $(cat "$tmp/out.json")"
grep -q 'session set' "$LOG" || fail 'the steps after the failure did not run'
# the failed step carries its real error text (what it printed), in --json and in the text report
jq -e '(.data.failed[0].output == "boom") and (.data.failed[0].command | test("setup shell")) and .data.failed[0].exit == 3' "$tmp/out.json" >/dev/null || fail "the failed step's error text: $(jq -c .data.failed "$tmp/out.json")"
txt="$(FAIL_SHELL=1 run "$binary" init --answers="$tmp/a.json" --yes 2>&1 || true)"
grep -q '^Failed: shell (exit 3)' <<<"$txt" && grep -q '^  | boom' <<<"$txt" || fail "the text report shows the error: $txt"

# bad input
[[ "$(code "$binary" init --answers="$tmp/missing.json")" == 4 ]] || fail 'a missing answers file exits 4'
echo '{' > "$tmp/bad.json"; [[ "$(code "$binary" init --answers="$tmp/bad.json")" == 4 ]] || fail 'a broken answers file exits 4'
[[ "$(code "$binary" init extra)" == 2 ]] || fail 'stray arguments exit 2'
[[ "$(run "$binary" init --print-answers)" == '{}' ]] || fail 'no saved answers prints {}'
rc=0; run "$binary" init </dev/null >/dev/null 2>&1 || rc=$?; [[ "$rc" == 4 ]] || fail "no terminal should exit 4, got $rc"

# an optional step (typing an API key) that cannot run is reported and the plan goes on
: > "$LOG"
cat > "$tmp/ai.json" <<'JSON'
{"ai_agents":["claude-code","codex-cli"],"ai_default":"claude-code","ai_keys":"now","ai_global_keys":["ANTHROPIC_API_KEY"],"git_name":"Ada"}
JSON
FAIL_KEY=1 run "$binary" welcome --answers="$tmp/ai.json" --yes > "$tmp/ai.out" 2>&1 || fail "a skipped key must not fail the run: $(cat "$tmp/ai.out")"
grep -q 'Skipped: key-ANTHROPIC_API_KEY (could not run' "$tmp/ai.out" || fail "the skipped key is reported: $(cat "$tmp/ai.out")"
grep -q 'bxrig ai default claude-code' "$LOG" || fail "steps after a skipped key still run: $(cat "$LOG")"
grep -q 'bxrig secrets setup' "$LOG" || fail 'the keyring check runs'

# export the saved answers to take them to another machine
rm -f "$tmp/cfg/bxrig/answers.json"
[[ "$(code "$binary" init --export="$tmp/exported-answers.json")" == 4 ]] || fail 'export without saved answers exits 4'
mkdir -p "$tmp/cfg/bxrig"; echo '{"shell":"zsh"}' > "$tmp/cfg/bxrig/answers.json"
run "$binary" init --export="$tmp/exported-answers.json" | grep -q 'bxrig init --from=' || fail 'export tells how to use it'
[[ "$(jq -r .shell "$tmp/exported-answers.json")" == zsh && "$(stat -c %a "$tmp/exported-answers.json")" == 600 ]] || fail 'the export is a mode 600 copy'
[[ "$(code "$binary" init --export="$tmp/exported-answers.json")" == 4 ]] || fail 'export refuses to replace a file without --force'
run "$binary" init --export="$tmp/exported-answers.json" --force >/dev/null || fail 'export --force'
rm -f "$tmp/cfg/bxrig/answers.json"

# the start screen in a pty: Enter on the welcome, Down to "Import answers from a file", Enter, type the path of an answers file, Enter: the review
# (with "Imported N answers") straight away, then Enter: the plan of the imported answers (--dry-run). Nothing is asked page by page.
rm -f "$tmp/cfg/bxrig/answers.json"
printf '{"terminal":"kitty","shell":"fish","git_name":"Ada"}' > "$tmp/mine.json"
python3 - "$binary" "$tmp" > "$tmp/start.out" <<'PY'
import os, pty, select, sys, time, struct, fcntl, termios, re
binary, tmp = sys.argv[1:3]
env = dict(os.environ, BXRIG_CONFIG_HOME=tmp + '/cfg', BXRIG_STATE_HOME=tmp + '/state', BXRIG_SELF=tmp + '/self', HOME=tmp + '/home', PATH=tmp + '/bin:' + os.environ['PATH'], LOG=tmp + '/log')
pid, fd = pty.fork()
if pid == 0:
    os.execve(binary, [binary, 'init', '--dry-run'], env)
fcntl.ioctl(fd, termios.TIOCSWINSZ, struct.pack('HHHH', 40, 120, 0, 0))
buf = b''
def pump(t):
    global buf
    end = time.time() + t
    while time.time() < end:
        r, _, _ = select.select([fd], [], [], 0.05)
        if r:
            try:
                d = os.read(fd, 65536)
                if not d: return
                buf += d
            except OSError: return
def wait_for(text, limit):
    # wait until the screen shows text (a slow CI runner draws late), at most limit seconds
    end = time.time() + limit
    while time.time() < end:
        pump(0.2)
        if text.encode() in re.sub(rb'\x1b\[[0-9;?]*[A-Za-z]|\x1b[()][0-9A-B]|\x1b[=>]', b'', buf): return
pump(1.0)
wait_for('How do you want to start', 20)
for n, k in enumerate([b'\r', b'\x1b[B', b'\r', tmp.encode() + b'/mine.json', b'\r', b'\r']):
    os.write(fd, k); pump(0.6)
    if n == 4: wait_for('Imported 3 answers', 20)
pump(2.0)
_, status = os.waitpid(pid, 0)
txt = re.sub(rb'\x1b\[[0-9;?]*[A-Za-z]|\x1b[()][0-9A-B]|\x1b[=>]', b'', buf).decode('utf8', 'replace')
sys.stdout.write(txt)
sys.exit(os.WEXITSTATUS(status) if os.WIFEXITED(status) else 1)
PY
grep -q 'How do you want to start' "$tmp/start.out" || fail 'the start screen is shown'
grep -q 'Imported 3 answers' "$tmp/start.out" || fail "the import goes to the review with its notice: $(tail -c 600 "$tmp/start.out")"
grep -q 'kitty' "$tmp/start.out" && grep -q 'init, ' "$tmp/start.out" || fail 'the imported answers reach the plan'
[[ -f "$tmp/cfg/bxrig/answers.json" ]] && jq -e '.terminal == "kitty" and .shell == "fish"' "$tmp/cfg/bxrig/answers.json" >/dev/null || fail 'the imported answers were saved'

# the wizard in a pty: Enter on the welcome screen, Tab through the pages to the review, Enter. The answers are saved (mode 600).
: > "$LOG"
python3 - "$binary" "$tmp" <<'PY'
import os, pty, select, sys, time, struct, fcntl, termios
sys.path.insert(0, os.environ['BXRIG_TEST_LIB'])
from pty_ready import ready
binary, tmp = sys.argv[1:3]
env = dict(os.environ, BXRIG_CONFIG_HOME=tmp + '/cfg', BXRIG_STATE_HOME=tmp + '/state', BXRIG_SELF=tmp + '/self', HOME=tmp + '/home', PATH=tmp + '/bin:' + os.environ['PATH'], LOG=tmp + '/log')
pid, fd = pty.fork()
if pid == 0:
    os.execve(binary, [binary, 'init', '--fresh', '--dry-run'], env)
fcntl.ioctl(fd, termios.TIOCSWINSZ, struct.pack('HHHH', 36, 120, 0, 0))
def pump(t):
    end = time.time() + t
    while time.time() < end:
        r, _, _ = select.select([fd], [], [], 0.05)
        if r:
            try:
                if not os.read(fd, 65536): return
            except OSError: return
ready(fd)
for k in [b'\r'] + [b'\t'] * 16 + [b'\r']:
    os.write(fd, k); pump(0.3)
pump(1.5)
_, status = os.waitpid(pid, 0)
sys.exit(os.WEXITSTATUS(status) if os.WIFEXITED(status) else 1)
PY
[[ -f "$tmp/cfg/bxrig/answers.json" ]] || fail 'the wizard did not save the answers'
[[ "$(stat -c %a "$tmp/cfg/bxrig/answers.json")" == 600 ]] || fail 'answers.json must be mode 600'
run "$binary" init --print-answers | jq -e '.shell == "zsh" and .terminal == "ghostty" and (has("desktops") | not)' >/dev/null || fail "saved answers: $(run "$binary" init --print-answers)"
# (the wizard reads what the desktop is set to with the read-only `appearance ... status --json`; nothing else may run)
[[ -z "$(grep -v ' status --json$' "$LOG")" ]] || fail "--dry-run ran commands: $(cat "$LOG")"
# the laptop power question: yes on a laptop, no on a desktop
mkdir -p "$tmp/ps/BAT0" "$tmp/ps/none"
BXRIG_POWER_DIR="$tmp/ps" run "$binary" init --print-answers --from-system | jq -e '.power_setup == true' >/dev/null || fail 'power_setup is yes on a laptop'
BXRIG_POWER_DIR="$tmp/ps/none" run "$binary" init --print-answers --from-system | jq -e '.power_setup == false' >/dev/null || fail 'power_setup is no on a desktop'
# the Input page: which Apple Magic and Logitech devices are found (a fake sysfs; no device, no answer worth acting on)
mkdir -p "$tmp/in/hid/0005:05AC:0265.0001" "$tmp/in/hid/0003:046D:C52B.0002" "$tmp/in/empty" "$tmp/in/inp"
printf 'HID_ID=0005:000005AC:00000265\nHID_NAME=Magic Mouse 2\n' > "$tmp/in/hid/0005:05AC:0265.0001/uevent"
printf 'HID_ID=0003:0000046D:0000C52B\nHID_NAME=Logitech USB Receiver\n' > "$tmp/in/hid/0003:046D:C52B.0002/uevent"
BXRIG_SYS_HID="$tmp/in/hid" BXRIG_SYS_INPUT="$tmp/in/inp" run "$binary" init --print-answers --from-system | jq -e '.input_detected == "both"' >/dev/null || fail 'input_detected is both with a Magic Mouse and a Logitech receiver'
rm -r "$tmp/in/hid/0003:046D:C52B.0002"
BXRIG_SYS_HID="$tmp/in/hid" BXRIG_SYS_INPUT="$tmp/in/inp" run "$binary" init --print-answers --from-system | jq -e '.input_detected == "apple"' >/dev/null || fail 'input_detected is apple'
BXRIG_SYS_HID="$tmp/in/empty" BXRIG_SYS_INPUT="$tmp/in/inp" run "$binary" init --print-answers --from-system | jq -e '.input_detected == "none"' >/dev/null || fail 'input_detected is none without devices'
echo "init tests passed"
