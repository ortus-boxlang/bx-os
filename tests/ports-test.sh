#!/usr/bin/env bash
# `bxrig ports ...` with fake ss, ps and kill. Usage: ports-test.sh BINARY
. "$(dirname "$0")/lib/harness.sh"
mkdir -p "$tmp/bin" "$tmp/home"; export LOG="$tmp/log"; : > "$LOG"; export DEAD="$tmp/dead"; : > "$DEAD"
cat > "$tmp/bin/ss" <<'F'
#!/usr/bin/env bash
for row in '9090 hidden 0' '3000 node 9921' '8080 java 4021' '8080 python3 4033' '631 cupsd 812' '5432 postgres 700'; do
  set -- $row
  grep -qx "$3" "$DEAD" && continue
  [[ "$3" == 700 && -n "${STUBBORN:-}" ]] || true
  echo "LISTEN 0 511 0.0.0.0:$1 0.0.0.0:* users:((\"$2\",pid=$3,fd=20))"
done
F
cat > "$tmp/bin/ps" <<'F'
#!/usr/bin/env bash
printf '9921 dev 7200 npm run dev\n4021 dev 300 java -jar app.jar\n4033 dev 120 python3 -m http.server 8080\n812 root 900000 /usr/sbin/cupsd\n700 dev 4000 postgres -D /data\n'
F
cat > "$tmp/bin/kill" <<'F'
#!/usr/bin/env bash
echo "kill $*" >> "$LOG"
pid="${@: -1}"
# SIGTERM works unless the process is the stubborn one (700); SIGKILL always works
if [[ "$pid" == 700 && "$1" != -9 ]]; then exit 0; fi
echo "$pid" >> "$DEAD"
F
printf '#!/usr/bin/env bash\nexit 0\n' > "$tmp/bin/sleep"
chmod +x "$tmp/bin"/*
run() { env HOME="$tmp/home" USER=dev BXRIG_CONFIG_HOME="$tmp/cfg" PATH="$tmp/bin:$PATH" LOG="$LOG" DEAD="$DEAD" "$@"; }
has() { grep -qF -- "$1" "$LOG"; }

run "$binary" ports list --json | jq -e '(.data.ports | length) == 6 and ([.data.ports[] | select(.port == 8080)] | all(.conflict)) and ([.data.ports[] | select(.port == 631)][0].system == true) and ([.data.ports[] | select(.port == 3000)][0].mine == true) and ([.data.ports[] | select(.port == 3000)][0].dev == true)' >/dev/null || fail 'list: rows, conflict on a shared port, system and mine flags'
run "$binary" ports list --json | jq -e '[.data.ports[] | select(.port == 9090)][0].stop_hint | test("^sudo ss")' >/dev/null || fail 'a port whose owner is hidden says to look with sudo ss, not sudo kill 0'
run "$binary" ports | grep -q 'CONFLICT' || fail 'the text list marks a conflict'
[[ "$(code "$binary" ports nonsense)" == 2 ]] || fail 'usage exits 2'

# a plan changes nothing; --yes stops
[[ "$(code "$binary" ports stop 3000)" == 2 ]] && ! has 'kill' || fail 'stop without --yes is a plan'
run "$binary" ports stop 3000 --dry-run --json | jq -e '.dry_run and .data.signal == "SIGTERM" and .data.targets[0].pid == 9921' >/dev/null || fail 'dry run names the process and the signal'
run "$binary" ports stop 3000 --yes --json | jq -e '.data.free == true' >/dev/null && has 'kill 9921' || fail 'stop sends SIGTERM and reports the port free'

# a process that is not yours is never stopped
set +e; run "$binary" ports stop 631 --yes --json > "$tmp/o" 2>&1; c=$?; set -e
[[ "$c" == 4 ]] && jq -e '.data.sudo == "sudo kill 812"' "$tmp/o" >/dev/null && ! has 'kill 812' || fail 'a system service is refused with the sudo line (exit 4)'

# a port with two owners: free stops both
run "$binary" ports free 8080 --yes --json | jq -e '.data.free == true and (.data.targets | length) == 2' >/dev/null && has 'kill 4021' && has 'kill 4033' || fail 'free stops every owner of the port'

# a process that ignores SIGTERM: failed (exit 6) and the way to kill it; --force kills it
set +e; run "$binary" ports free 5432 --yes --json > "$tmp/o" 2>&1; c=$?; set -e
[[ "$c" == 6 ]] && jq -e '.data.free == false and .data.still_running[0] == 700' "$tmp/o" >/dev/null || fail 'a process that did not stop is reported (exit 6)'
run "$binary" ports free 5432 --yes --force --json | jq -e '.data.free == true' >/dev/null && has 'kill -9 700' || fail '--force kills what did not stop'

# targets
[[ "$(code "$binary" ports stop 9999 --yes)" == 4 && "$(code "$binary" ports stop)" == 2 && "$(code "$binary" ports stop abc --yes)" == 4 ]] || fail 'unknown target 4, missing target 2'
: > "$DEAD"; run "$binary" ports kill pid:9921 --yes >/dev/null && has 'kill -9 9921' || fail 'kill pid:N sends SIGKILL'
echo "ports-test ok"
