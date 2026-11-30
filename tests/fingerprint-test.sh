#!/usr/bin/env bash
# `bxrig security fingerprint ...` with fakes shaped like a real Goodix reader on CachyOS (fprintd-list output, a chwd line in sudo, the system's polkit-1).
# Usage: fingerprint-test.sh BINARY
. "$(dirname "$0")/lib/harness.sh"
mkdir -p "$tmp/bin" "$tmp/home/.config/noctalia" "$tmp/home/.local/state/noctalia" "$tmp/pam" "$tmp/vendor"; export LOG="$tmp/log"; : > "$LOG"
printf '#%%PAM-1.0\nauth sufficient pam_fprintd.so # chwd-fprintd\nauth\t\tinclude\t\tsystem-auth\naccount\t\tinclude\t\tsystem-auth\n' > "$tmp/pam/sudo"
printf '#%%PAM-1.0\n\nauth       include      system-auth\naccount    include      system-auth\npassword   include      system-auth\nsession    include      system-auth\n' > "$tmp/vendor/polkit-1"
cp "$tmp/pam/sudo" "$tmp/sudo.original"
stub_sudo_log; stub_id
# fprintd-list: the real output shape; FAKE_FINGERS=none lists no finger, FAKE_READER=none has no reader
cat > "$tmp/bin/fprintd-list" <<'FAKE'
#!/usr/bin/env bash
if [[ "${FAKE_READER:-yes}" == none ]]; then echo "No devices available"; exit 0; fi
echo "found 1 devices"
echo "Device at /net/reactivated/Fprint/Device/0"
echo "Using device /net/reactivated/Fprint/Device/0"
echo "Fingerprints for user $1 on Goodix MOC Fingerprint Sensor (press):"
[[ "${FAKE_FINGERS:-one}" == none ]] || echo " - #0: right-index-finger"
FAKE
for t in fprintd-enroll fprintd-delete fprintd-verify noctalia; do printf '#!/usr/bin/env bash\necho "%s $*" >> "$LOG"\n' "$t" > "$tmp/bin/$t"; done
printf '#!/usr/bin/env bash\necho "pacman $*" >> "$LOG"\n' > "$tmp/bin/pacman"
cat > "$tmp/bin/install" <<'FAKE'
#!/usr/bin/env bash
echo "install $*" >> "$LOG"
args=(); skip=0
for a in "$@"; do if (( skip )); then skip=0; continue; fi; case "$a" in -o|-g) skip=1 ;; *) args+=("$a") ;; esac; done
exec /usr/bin/install "${args[@]}"
FAKE
chmod +x "$tmp/bin"/*
run() { env HOME="$tmp/home" USER=dev BXRIG_PAM_DIR="$tmp/pam" BXRIG_PAM_VENDOR_DIR="$tmp/vendor" PATH="$tmp/bin:$PATH" LOG="$LOG" FAKE_FINGERS="${FAKE_FINGERS:-one}" FAKE_READER="${FAKE_READER:-yes}" "$@"; }
has() { grep -qF -- "$1" "$LOG"; }

# ---- status: the reader, the finger, sudo set by chwd, polkit off, the lock screen on by default ----
run "$binary" security fingerprint status --json | jq -e '.data.reader.present and (.data.reader.name | startswith("Goodix MOC")) and .data.reader.type == "press" and .data.fingers == ["right-index-finger"] and .data.places.sudo.on and (.data.places.sudo.by | contains("chwd-fprintd")) and (.data.places.polkit.on | not) and .data.places.lock.on and .data.places.lock.by == "default"' >/dev/null || fail "status: $(run "$binary" security fingerprint status --json)"
run "$binary" security fingerprint status | grep -q 'sudo: on (system: chwd-fprintd)' || fail 'status text names who set sudo'
run "$binary" security fingerprint list --json | jq -e '.data.fingers == ["right-index-finger"]' >/dev/null || fail 'list'
FAKE_FINGERS=none run "$binary" security fingerprint list | grep -q 'none enrolled' || fail 'list with no finger'

# ---- on: a plan first; sudo (chwd) and the lock screen are already fine, polkit gets a copy of the system file with one line ----
[[ "$(code "$binary" security fingerprint on)" == 2 ]] || fail 'on without --yes is a plan'
out="$(run "$binary" security fingerprint on --dry-run 2>&1)"
[[ "$out" == *"polkit: adds"*"pam_fprintd.so"* && "$out" == *"skipped: sudo already accepts a finger (system: chwd-fprintd)"* && "$out" == *"Login is never changed"* ]] || fail "plan: $out"
[[ ! -e "$tmp/pam/polkit-1" ]] || fail 'a plan wrote the polkit file'
: > "$LOG"; run "$binary" security fingerprint on --yes >/dev/null || fail 'on --yes'
[[ "$(sed -n 3p "$tmp/pam/polkit-1")" == 'auth sufficient pam_fprintd.so # bxrig fingerprint' ]] || fail "polkit-1: $(cat "$tmp/pam/polkit-1")"
[[ "$(grep -c 'system-auth' "$tmp/pam/polkit-1")" == 4 ]] || fail 'the system lines are intact'
[[ ! -e "$tmp/pam/polkit-1.bxrig-backup" ]] || fail 'there was no file of ours to back up'
cmp -s "$tmp/pam/sudo" "$tmp/sudo.original" || fail 'sudo (chwd) was changed'
[[ ! -e "$tmp/pam/system-auth" && ! -e "$tmp/pam/login" ]] || fail 'login or system-auth was touched'
! has 'noctalia msg' || fail 'the lock screen was already on, so nothing was set'
run "$binary" security fingerprint status --json | jq -e '.data.places.polkit.on and .data.places.polkit.by == "bxrig"' >/dev/null || fail 'status sees polkit'
run "$binary" security fingerprint on --yes >/dev/null; [[ "$(grep -c pam_fprintd "$tmp/pam/polkit-1")" == 1 ]] || fail 'twice added a second line'

# ---- off: ours only; the chwd line is never removed; the system file comes back (shown, rm is not run here) ----
out="$(run "$binary" security fingerprint off --dry-run 2>&1)"
[[ "$out" == *"polkit: removes"*"polkit-1"*"system's"* && "$out" == *"skipped: sudo takes a finger from system: chwd-fprintd, not from BxRig"* ]] || fail "off plan: $out"
run "$binary" security fingerprint off sudo --yes >/dev/null; cmp -s "$tmp/pam/sudo" "$tmp/sudo.original" || fail 'off sudo removed the chwd line'
# a polkit file that has more than the system's plus our line is edited, not deleted
printf '# mine\n' >> "$tmp/pam/polkit-1"
run "$binary" security fingerprint off polkit --yes >/dev/null; ! grep -q pam_fprintd "$tmp/pam/polkit-1" && grep -q '# mine' "$tmp/pam/polkit-1" || fail 'off keeps your own edits and removes our line'

# ---- the lock screen: Noctalia's own layer, default on ----
: > "$LOG"; run "$binary" security fingerprint off lock --yes >/dev/null; has 'noctalia msg config-set lockscreen.fingerprint false' || fail "lock off: $(cat "$LOG")"
printf '[lockscreen]\nfingerprint = false\n' > "$tmp/home/.local/state/noctalia/settings.toml"
run "$binary" security fingerprint status --json | jq -e '(.data.places.lock.on | not) and .data.places.lock.by == "settings"' >/dev/null || fail 'status reads Noctalia settings.toml'
: > "$LOG"; run "$binary" security fingerprint on lock --yes >/dev/null; has 'noctalia msg config-set lockscreen.fingerprint true' || fail 'lock on'
printf '[lockscreen]\nfingerprint = false\n' > "$tmp/home/.config/noctalia/config.toml"; rm -f "$tmp/home/.local/state/noctalia/settings.toml"
run "$binary" security fingerprint status --json | jq -e '(.data.places.lock.on | not) and .data.places.lock.by == "config"' >/dev/null || fail 'status reads config.toml'
rm -f "$tmp/home/.config/noctalia/config.toml"

# ---- enroll, delete, verify ----
: > "$LOG"; run "$binary" security fingerprint enroll --finger=left-thumb --yes >/dev/null; has 'fprintd-enroll -f left-thumb dev' || fail "enroll: $(cat "$LOG")"
: > "$LOG"; run "$binary" security fingerprint enroll --yes >/dev/null; has 'fprintd-enroll -f right-index-finger dev' || fail 'enroll defaults to the right index finger'
[[ "$(code "$binary" security fingerprint enroll --finger=pinky --yes)" == 2 ]] || fail 'an unknown finger exits 2'
[[ "$(code "$binary" security fingerprint delete --yes)" == 2 ]] || fail 'delete needs --finger or --all'
[[ "$(code "$binary" security fingerprint delete --all)" == 2 ]] || fail 'delete without --yes is a plan'
: > "$LOG"; run "$binary" security fingerprint delete --all --yes >/dev/null; has 'fprintd-delete dev' || fail 'delete --all'
: > "$LOG"; run "$binary" security fingerprint delete --finger=right-index-finger --yes >/dev/null; has 'fprintd-delete -f right-index-finger dev' || fail 'delete one finger'
: > "$LOG"; run "$binary" security fingerprint verify >/dev/null; has 'fprintd-verify dev' || fail 'verify runs at once'

# ---- no reader: nothing to turn on, nothing to enroll ----
[[ "$(FAKE_READER=none code "$binary" security fingerprint on --yes)" == 4 ]] || fail 'on without a reader exits 4'
[[ "$(FAKE_READER=none code "$binary" security fingerprint enroll --yes)" == 4 ]] || fail 'enroll without a reader exits 4'
FAKE_READER=none run "$binary" security fingerprint status --json | jq -e '(.data.reader.present | not) and .data.fingers == []' >/dev/null || fail 'status with no reader'
[[ "$(code "$binary" security fingerprint nonsense)" == 2 ]] || fail 'usage exits 2'
[[ "$(code "$binary" security fingerprint on elsewhere)" == 2 ]] || fail 'an unknown place exits 2'
echo "fingerprint-test: ok"
