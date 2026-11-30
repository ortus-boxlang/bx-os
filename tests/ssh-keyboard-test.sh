#!/usr/bin/env bash
# `bxrig ssh key` with a fake ssh-keygen. Usage: ssh-keyboard-test.sh BINARY
. "$(dirname "$0")/lib/harness.sh"
mkdir -p "$tmp/bin" "$tmp/home"; export LOG="$tmp/log"; : > "$LOG"
cat > "$tmp/bin/ssh-keygen" <<'SH'
#!/usr/bin/env bash
echo "ssh-keygen $*" >> "$LOG"
while [[ $# -gt 0 ]]; do [[ "$1" == -f ]] && f="$2"; shift; done
echo "private" > "$f"; echo "ssh-ed25519 AAAA fake" > "$f.pub"
SH
printf '#!/usr/bin/env bash\necho "kwriteconfig6 $*" >> "$LOG"\n' > "$tmp/bin/kwriteconfig6"
chmod +x "$tmp/bin"/*
run() { env HOME="$tmp/home" PATH="$tmp/bin:$PATH" LOG="$LOG" "$@"; }

# ssh key
[[ "$(code "$binary" ssh key)" == 2 ]] || fail 'no --yes exits 2'
[[ ! -e "$tmp/home/.ssh/id_ed25519" ]] || fail 'the plan created a key'
run "$binary" ssh key --dry-run --json --email=ada@example.com | jq -e '.dry_run and .data.command == ["ssh-keygen","-t","ed25519","-f","'"$tmp"'/home/.ssh/id_ed25519","-C","ada@example.com"]' >/dev/null || fail 'dry-run command'
run "$binary" ssh key --yes --email=ada@example.com | grep -q 'ssh-ed25519 AAAA fake' || fail 'create prints the public key'
[[ "$(stat -c %a "$tmp/home/.ssh")" == 700 ]] || fail '.ssh is mode 700'
grep -q 'ssh-keygen -t ed25519 -f .*/id_ed25519 -C ada@example.com' "$LOG" || fail "ssh-keygen args: $(cat "$LOG")"
: > "$LOG"; echo mine > "$tmp/home/.ssh/id_ed25519"
run "$binary" ssh key --yes | grep -q 'already exists' || fail 'an existing key is kept'
[[ ! -s "$LOG" && "$(cat "$tmp/home/.ssh/id_ed25519")" == mine ]] || fail 'an existing key was touched'
rm -f "$tmp/home/.ssh/id_ed25519"; mkdir -p "$tmp/nobin"; ln -sf "$(command -v sh)" "$tmp/nobin/sh"
set +e; env HOME="$tmp/home" PATH="$tmp/nobin" "$binary" ssh key --yes >/dev/null 2>&1; rc=$?; set -e; [[ "$rc" == 4 ]] || fail "no ssh-keygen exits 4 (got $rc)"

echo "ssh-keyboard-test: ok"
