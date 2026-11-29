#!/usr/bin/env bash
# The install screen end to end in a real pseudo-terminal: `bxrig init --answers=FILE --yes --screen` runs the plan with a fake bxrig on the
# progress screen (a slow step, a failing step), the log opens with `v`, Ctrl+C asks first, and the log file keeps every line. Usage: install-screen-test.sh BINARY
. "$(dirname "$0")/lib/harness.sh"
mkdir -p "$tmp/bin" "$tmp/home"
export LOG="$tmp/log"; : > "$LOG"
cat > "$tmp/self" <<'FAKE'
#!/usr/bin/env bash
echo "bxrig $*" >> "$LOG"
if [[ "$1 $2" == "setup shell" ]]; then echo "installing the shell"; echo "error: target not found: zsh-foo" >&2; exit 3; fi
if [[ "$1 $2" == "setup xremap" ]] && command -v sudo >/dev/null && [[ -n "${FAKE_SUDO:-}" ]]; then sudo echo "sudo-ok-from-step"; echo "askpass=${SUDO_ASKPASS:+set}"; tty || echo "no-tty"; fi
if [[ "$1" == "install" ]]; then echo "(1/3) installing alpha"; sleep 1; echo "(2/3) installing beta"; sleep "${APPS_SLEEP:-1}"; echo "(3/3) installing gamma"; exit 0; fi
echo "ok $1 $2"
FAKE
printf '#!/usr/bin/env bash\necho "git $*" >> "$LOG"\n' > "$tmp/bin/git"
chmod +x "$tmp/self" "$tmp/bin/git"
echo '{"desktops":"hyprland","terminal":"ghostty","shell":"zsh","ai_orchestrators":["pane"],"toolchains":["python"]}' > "$tmp/a.json"
screen() {  # OUT KEYS APPS_SLEEP: runs the screen in a pty, sends keys (python escapes, | between), writes everything drawn to OUT, returns the exit code
	APPS_SLEEP="$3" python3 - "$binary" "$tmp/a.json" "$1" "$2" <<'PY'
import os, pty, select, sys, time, struct, fcntl, termios
sys.path.insert(0, os.environ['BXRIG_TEST_LIB'])
bin, answers, out, keys = sys.argv[1:5]
keys = keys.encode().decode('unicode_escape').encode('latin-1')
env = dict(os.environ, BXRIG_CONFIG_HOME=os.environ['T'] + '/cfg', BXRIG_STATE_HOME=os.environ['T'] + '/state', BXRIG_SELF=os.environ['T'] + '/self', HOME=os.environ['T'] + '/home', PATH=os.environ['T'] + '/bin:' + os.environ['PATH'])
pid, fd = pty.fork()
if pid == 0:
    os.execve(bin, [bin, 'init', '--answers=' + answers, '--yes', '--screen'], env)
fcntl.ioctl(fd, termios.TIOCSWINSZ, struct.pack('HHHH', 36, 120, 0, 0))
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
import re
def plain(): return re.sub(rb'\x1b\[[0-9;?]*[A-Za-z]|\x1b[()][0-9A-B]|\x1b[=>]', b'', buf)
pump(1.8)   # (the screen animates all the time, so waiting for it to go quiet would never end)
for k in keys.split(b'|'):
    if k.startswith(b'WAITFOR'):   # wait (up to 2 min) until the screen has drawn this text: a slow runner must not decide when a key is sent
        stop = time.time() + 120
        while time.time() < stop and k[7:] not in plain(): pump(0.2)
        continue
    if k.startswith(b'WAIT'): pump(float(k[4:])); continue
    os.write(fd, k); pump(0.4)
pump(0.5)
rc = None
for i in range(400):   # up to ~80 s: a loaded CI runner can take long to finish the plan
    p, status = os.waitpid(pid, os.WNOHANG)
    if p: rc = os.WEXITSTATUS(status) if os.WIFEXITED(status) else 1; break
    # Enter leaves the finished screen. It is sent only once the screen says "enter leave": an Enter typed while the plan still runs is kept
    # and makes the screen leave the moment it finishes, before anyone saw the summary
    if i % 10 == 9 and b'leave' in plain():
        try: os.write(fd, b'\r')
        except OSError: pass
    pump(0.2)
pump(0.5)   # what the screen drew just before it exited
open(out, 'wb').write(plain())
sys.exit(rc if rc is not None else 99)
PY
}
export T="$tmp"
# the plan runs on the screen; at the end Enter leaves. One step fails, so the exit code is 7 (some done, some failed).
rc=0; screen "$tmp/s1.out" 'WAITFORInstalling|WAIT0.5|v|WAITFORLog|WAITFORleave|WAIT0.5|v|WAITFORSummary' 4 || rc=$?
[[ "$rc" == 7 ]] || fail "the screen run exits 7 (some failed), got $rc"
grep -q 'Summary' "$tmp/s1.out" || fail "the end of the run says Summary (titles drawn: $(grep -a -o -E 'Summary|Finished|Installing|Log|Password|sudo' "$tmp/s1.out" | sort | uniq -c | tr '\n' ' '); the end: $(tr -d '\r' < "$tmp/s1.out" | tail -c 700 | tr '\n' ' '))"
grep -q 'of 3' "$tmp/s1.out" || fail 'the apps step shows its own progress (n of 3)'
grep -q 'Log' "$tmp/s1.out" && grep -q 'installing alpha' "$tmp/s1.out" || fail 'v shows the live log with the lines'
grep -q 'WHAT FAILED' "$tmp/s1.out" || fail 'the end shows what failed'
# the summary printed after the screen, and the log file with every line, the failing step's error and the exit codes
log="$(ls "$tmp"/state/bxrig/logs/init-*.log 2>/dev/null | head -1)"
[[ -f "$log" ]] || fail "no log file: $(find "$tmp/state" | head)"
grep -q '\[apps\] (1/3) installing alpha' "$log" || fail "the log has the apps lines: $(head -30 "$log")"
grep -q 'error: target not found: zsh-foo' "$log" || fail 'the log has the failing step stderr'
grep -q 'exit 3 after' "$log" && grep -q 'exit 0 after' "$log" || fail 'the log has the exit codes'
grep -q 'finished: .* done, 1 failed' "$log" || fail 'the log has the finish line'
ls "$tmp"/state/bxrig/logs/init-*/ | grep -q 'shell.log' || fail 'the raw step output is kept in its own file'
# the same commands as the plain run, in the same order
grep -q '^bxrig setup shell --shell=zsh --yes' "$LOG" && grep -q '^bxrig profile-install python --yes' "$LOG" || fail "the steps ran: $(cat "$LOG")"
# Ctrl+C asks first; y stops: the running step is killed and the rest does not run
rm -rf "$tmp/state/bxrig/logs"; : > "$LOG"
rc=0; screen "$tmp/s2.out" 'WAIT1.5|\x03|WAIT0.3|y|WAIT0.5|\r' 30 || rc=$?
grep -q 'Stop the install?' "$tmp/s2.out" || fail 'Ctrl+C asks before stopping'
[[ "$rc" != 0 ]] || fail "a stopped install does not exit 0"
log="$(ls "$tmp"/state/bxrig/logs/init-*.log | head -1)"
grep -q 'stop requested' "$log" && grep -q 'stopped' "$log" || fail "the log says it was stopped: $(tail -8 "$log")"
! pgrep -f 'sleep 30' >/dev/null || fail 'the stopped step is still running'
# the sudo password: sudo would ask, so the screen asks (hidden, three tries), then the steps run with no terminal and a helper that gives sudo
# the password. A fake sudo wants the password "secret": from the screen's own check, and from a step (through SUDO_ASKPASS, as there is no terminal).
cat > "$tmp/bin/sudo" <<'FAKESUDO'
#!/usr/bin/env bash
[[ "$1 $2" == "-n true" ]] && exit 1
if [[ "$1" == "-S" ]]; then read -r pw; [[ "$pw" == secret ]] && exit 0; echo "Sorry, try again." >&2; exit 1; fi
if [[ -n "${SUDO_ASKPASS:-}" ]] && [[ "$("$SUDO_ASKPASS")" == secret ]]; then exec "$@"; fi
echo "sudo: a terminal is required to read the password" >&2; exit 1
FAKESUDO
chmod +x "$tmp/bin/sudo"; stub_id
rm -rf "$tmp/state/bxrig/logs"; : > "$LOG"
mkdir -p "$tmp/xdg"; chmod 700 "$tmp/xdg"
export FAKE_SUDO=1 XDG_RUNTIME_DIR="$tmp/xdg"
rc=0; screen "$tmp/s3.out" 'WAIT0.5|wrong\r|WAIT1.5|secret\r|WAIT12|\r' 1 || rc=$?
grep -q 'sudo password' "$tmp/s3.out" || fail 'the screen asks for the sudo password'
grep -q 'was not accepted' "$tmp/s3.out" || fail 'a wrong password is refused on the screen'
! grep -q 'secret' "$tmp/s3.out" || fail 'the password is never drawn on the screen'
[[ "$rc" == 7 ]] || fail "after the right password the install ran (exit 7, one step fails), got $rc"
log="$(ls "$tmp"/state/bxrig/logs/init-*.log | head -1)"
grep -q 'sudo-ok-from-step' "$log" || fail "a sudo inside a step got its password from the helper: $(grep -n 'xremap' "$log" | head)"
grep -q 'no-tty' "$log" || fail 'the steps run with no terminal'
! grep -rq 'secret' "$log" "$tmp"/state/bxrig/logs/ || fail 'the password is not in the log'
[[ -z "$(ls "$tmp/xdg")" ]] || fail "the password folder is removed after the run: $(ls "$tmp/xdg")"
# escape on the password box: nothing runs, exit 130
rm -rf "$tmp/state/bxrig/logs"; : > "$LOG"
rc=0; screen "$tmp/s4.out" 'WAIT0.5|\x1b' 1 || rc=$?
[[ "$rc" == 130 ]] || fail "escape on the password box exits 130, got $rc"
[[ ! -s "$LOG" ]] || fail 'nothing ran after escape'
[[ -z "$(ls "$tmp/xdg")" ]] || fail 'no password folder is left after escape'
echo "install-screen-test ok"
