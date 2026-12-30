#!/usr/bin/env bash
# `bxos security face ...` with a fake bxos-face program (the contract's JSON), a fake /sys with an IR camera, sudo and greetd's PAM file.
# Usage: face-test.sh BINARY
. "$(dirname "$0")/lib/harness.sh"
mkdir -p "$tmp/bin" "$tmp/home" "$tmp/pam" "$tmp/hw/sys/class/video4linux/video0" "$tmp/hw/sys/class/video4linux/video2" "$tmp/nohw/sys/class/video4linux/video0"
export LOG="$tmp/log"; : > "$LOG"
echo "Integrated Camera: Integrated C" > "$tmp/hw/sys/class/video4linux/video0/name"
echo "Integrated IR Camera" > "$tmp/hw/sys/class/video4linux/video2/name"
echo "Integrated Camera: Integrated C" > "$tmp/nohw/sys/class/video4linux/video0/name"
# greetd's PAM file as CachyOS ships it
printf '#%%PAM-1.0\n\nauth       required     pam_securetty.so\nauth       requisite    pam_nologin.so\nauth       include      system-local-login\naccount    include      system-local-login\nsession    include      system-local-login\n' > "$tmp/pam/greetd"
cp "$tmp/pam/greetd" "$tmp/greetd.original"
# sudo: logs, drops -n, runs the rest
stub sudo '[[ "$1" == --version ]] && { echo "Sudo version 1.9"; exit 0; }
echo "sudo $*" >> "$LOG"
[[ "$1" == -n ]] && shift
exec "$@"'
stub_id
# bxos-face: FAKE_MODELS=missing has no models yet, FAKE_USERS=none no faces, FAKE_MATCH=no a face that does not match, FAKE_EXIT forces an exit code
stub bxos-face 'echo "bxos-face $*" >> "$LOG"
[[ -n "${FAKE_EXIT:-}" ]] && { echo "{\"error\":\"no face is enrolled for $2\"}"; exit "$FAKE_EXIT"; }
case "$1" in
status) installed=true; [[ "${FAKE_MODELS:-yes}" == missing ]] && installed=false
	users="[{\"user\":\"dev\",\"poses\":5}]"; [[ "${FAKE_USERS:-one}" == none ]] && users="[]"
	ir=true; cam="Integrated IR Camera"; [[ "${FAKE_IR:-yes}" == no ]] && { ir=false; cam="Integrated Camera"; }
	echo "{\"camera\":{\"present\":true,\"name\":\"$cam\",\"device\":\"/dev/video2\",\"ir\":$ir,\"emitter\":true},\"models\":{\"installed\":$installed,\"version\":\"yunet-2023mar+sface-2021dec\",\"size_mb\":39},\"users\":$users}" ;;
models) echo "{\"installed\":true,\"version\":\"yunet-2023mar+sface-2021dec\",\"size_mb\":39}" ;;
enroll) echo "{\"step\":\"look straight\"}"; echo "{\"step\":\"turn a little left\"}"; echo "{\"user\":\"$2\",\"poses\":5,\"quality\":0.91}" ;;
verify) if [[ "${FAKE_MATCH:-yes}" == no ]]; then echo "{\"match\":false,\"score\":0.12,\"live\":true,\"ms\":410}"; else echo "{\"match\":true,\"score\":0.71,\"live\":true,\"ms\":380}"; fi ;;
delete) if [[ "$2" == --all ]]; then echo "{\"removed\":[\"dev\",\"sam\"]}"; else echo "{\"removed\":[\"$2\"]}"; fi ;;
esac'
stub systemctl 'echo "systemctl $*" >> "$LOG"; [[ "${FAKE_SERVICE:-on}" == on ]]'
stub install 'echo "install $*" >> "$LOG"
args=(); skip=0
for a in "$@"; do if (( skip )); then skip=0; continue; fi; case "$a" in -o|-g) skip=1 ;; *) args+=("$a") ;; esac; done
exec /usr/bin/install "${args[@]}"'
stub cp 'echo "cp $*" >> "$LOG"; exec /bin/cp "$@"'
stub pacman 'echo "pacman $*" >> "$LOG"'
run() { env HOME="$tmp/home" USER=dev BXOS_DISTRO=arch BXOS_PAM_DIR="$tmp/pam" BXOS_HARDWARE_ROOT="${HW:-$tmp/hw}" PATH="${BIN:-$tmp/bin}:$PATH" LOG="$LOG" "$@"; }
has() { grep -qF -- "$1" "$LOG"; }
# the same fakes without the bxos-face program (the package is not installed)
mkdir -p "$tmp/nobin"; cp "$tmp/bin"/* "$tmp/nobin/"; mv "$tmp/nobin/bxos-face" "$tmp/bxos-face.unused"

# ---- status: the camera, the models, the service, the faces, login off ----
out="$(run "$binary" security face status --json)"
jq -e '.data.user == "dev" and .data.installed and .data.camera.present and .data.camera.ir and .data.camera.name == "Integrated IR Camera" and .data.camera.device == "/dev/video2" and .data.camera.emitter and .data.models.installed and .data.models.size_mb == 39 and .data.service.running and .data.users == [{"user":"dev","poses":5}] and (.data.places.login | not)' <<<"$out" >/dev/null || fail "status: $out"
has 'sudo -n bxos-face status --json' || fail "status reads bxos-face without waiting for a password: $(cat "$LOG")"
run "$binary" security face | grep -q 'camera: Integrated IR Camera (infrared)' || fail 'status text names the camera'
FAKE_SERVICE=off run "$binary" security face status --json | jq -e '(.data.service.running | not)' >/dev/null || fail 'status: service off'
# no bxos-face program: installed false, the camera still found by the hardware check
BIN="$tmp/nobin" run "$binary" security face status --json | jq -e '(.data.installed | not) and .data.camera.present and .data.camera.name == "Integrated IR Camera" and .data.users == []' >/dev/null || fail "status without bxos-face: $(BIN="$tmp/nobin" run "$binary" security face status --json)"

# ---- no IR camera: a plain webcam is refused (exit 4) ----
export FAKE_IR=no
[[ "$(HW="$tmp/nohw" code "$binary" security face enroll --yes)" == 4 ]] || fail 'enroll without an IR camera exits 4'
[[ "$(HW="$tmp/nohw" code "$binary" security face verify)" == 4 ]] || fail 'verify without an IR camera exits 4'
[[ "$(HW="$tmp/nohw" code "$binary" security face on --yes)" == 4 ]] || fail 'on without an IR camera exits 4'
HW="$tmp/nohw" run "$binary" security face status --json | jq -e '(.data.camera.present | not) and (.data.camera.ir | not)' >/dev/null || fail 'status: a plain webcam is not an IR camera'
cmp -s "$tmp/pam/greetd" "$tmp/greetd.original" || fail 'a refused on changed the PAM file'
unset FAKE_IR
[[ "$(BIN="$tmp/nobin" code "$binary" security face enroll --yes)" == 4 ]] || fail 'enroll without the package exits 4'

# ---- on: a plan first, --dry-run prints the line, --yes writes it before the first auth line with a backup ----
[[ "$(code "$binary" security face on)" == 2 ]] || fail 'on without --yes is a plan'
out="$(run "$binary" security face on --dry-run 2>&1)"
[[ "$out" == *"auth sufficient pam_bxos_face.so services=greetd timeout=5 # bxos face"* && "$out" == *"password always works"* ]] || fail "dry run: $out"
cmp -s "$tmp/pam/greetd" "$tmp/greetd.original" || fail 'a plan or dry run changed the PAM file'
{ run "$binary" security face on --json || true; } | jq -e '.data.changed == ["'"$tmp/pam/greetd"'"] and (.data.places.login | not)' >/dev/null || fail 'plan JSON'
: > "$LOG"; run "$binary" security face on --yes --json | jq -e '.data.places.login == true' >/dev/null || fail "on --yes: $(cat "$LOG")"
[[ "$(sed -n 3p "$tmp/pam/greetd")" == 'auth sufficient pam_bxos_face.so services=greetd timeout=5 # bxos face' ]] || fail "greetd: $(cat "$tmp/pam/greetd")"
[[ "$(sed -n 4p "$tmp/pam/greetd")" == 'auth       required     pam_securetty.so' ]] || fail 'the first auth line follows ours'
cmp -s "$tmp/pam/greetd.bxos-backup" "$tmp/greetd.original" || fail 'the backup is the original'
has "sudo cp -p $tmp/pam/greetd $tmp/pam/greetd.bxos-backup" || fail 'backup first'
run "$binary" security face status --json | jq -e '.data.places.login' >/dev/null || fail 'status sees login on'
run "$binary" security face on --yes >/dev/null; [[ "$(grep -c pam_bxos_face "$tmp/pam/greetd")" == 1 ]] || fail 'twice added a second line'
# with no face for this user, on says how to set one up
FAKE_USERS=none run "$binary" security face off --yes >/dev/null
out="$(FAKE_USERS=none run "$binary" security face on --yes 2>&1)"; [[ "$out" == *"bxos security face enroll --yes"* ]] || fail "on hints enroll: $out"

# ---- off: removes only our line; the file comes back byte for byte ----
[[ "$(code "$binary" security face off)" == 2 ]] || fail 'off without --yes is a plan'
run "$binary" security face off --yes >/dev/null
cmp -s "$tmp/pam/greetd" "$tmp/greetd.original" || fail "off did not restore the file: $(diff "$tmp/greetd.original" "$tmp/pam/greetd")"
run "$binary" security face off --yes | grep -q 'does not take a face' || fail 'off twice is a no-op'
# off works without the package and the camera (taking our line out never needs them)
run "$binary" security face on --yes >/dev/null; HW="$tmp/nohw" BIN="$tmp/nobin" run "$binary" security face off --yes >/dev/null; cmp -s "$tmp/pam/greetd" "$tmp/greetd.original" || fail 'off without the package or camera'
[[ "$(code "$binary" security face on elsewhere)" == 2 ]] || fail 'an unknown place exits 2'
printf '#%%PAM-1.0\naccount include system-local-login\n' > "$tmp/pam/greetd"
[[ "$(code "$binary" security face on --yes)" == 4 ]] || fail 'a file with no auth line exits 4'
cp "$tmp/greetd.original" "$tmp/pam/greetd"

# ---- on without the package: installing bxos-face is part of the plan, then the PAM line ----
: > "$LOG"; [[ "$(BIN="$tmp/nobin" code "$binary" security face on)" == 2 ]] || fail 'on without the package is still a plan'
! has 'pacman' || fail "the plan installed something: $(cat "$LOG")"
out="$(BIN="$tmp/nobin" run "$binary" security face on --dry-run 2>&1)"
[[ "$out" == *"pacman -S --needed --noconfirm bxos-face"* && "$out" == *"installs the bxos-face package"* && "$out" == *"pam_bxos_face.so"* ]] || fail "the plan shows the install: $out"
cmp -s "$tmp/pam/greetd" "$tmp/greetd.original" || fail 'a plan without the package changed the PAM file'
: > "$LOG"; BIN="$tmp/nobin" run "$binary" security face on --yes --json | jq -e '.data.places.login == true' >/dev/null || fail "on --yes without the package: $(cat "$LOG")"
has 'sudo pacman -S --needed --noconfirm bxos-face' || fail "on installs bxos-face: $(cat "$LOG")"
[[ "$(grep -n 'pacman' "$LOG" | head -1 | cut -d: -f1)" -lt "$(grep -n 'install ' "$LOG" | grep -v pacman | head -1 | cut -d: -f1)" ]] || fail 'the package comes before the PAM line'
# the line is there but the package is gone: on installs it and leaves the PAM file as it is
: > "$LOG"; BIN="$tmp/nobin" run "$binary" security face on --yes --json | jq -e '.data.changed == [] and .data.places.login' >/dev/null || fail 'on with the line but no package'
has 'pacman -S --needed --noconfirm bxos-face' || fail 'the missing package is installed again'
[[ "$(grep -c pam_bxos_face "$tmp/pam/greetd")" == 1 ]] || fail 'installing again added a second line'
# with the package there, nothing is installed
run "$binary" security face off --yes >/dev/null; : > "$LOG"; run "$binary" security face on --yes >/dev/null; ! has 'pacman' || fail 'on installed a package that was there'
run "$binary" security face off --yes >/dev/null; cmp -s "$tmp/pam/greetd" "$tmp/greetd.original" || fail 'off after the install did not restore the file'
# no IR camera: refused before any install
: > "$LOG"; [[ "$(FAKE_IR=no HW="$tmp/nohw" BIN="$tmp/nobin" code "$binary" security face on --yes)" == 4 ]] || fail 'on without the package or an IR camera exits 4'
! has 'pacman' || fail 'no IR camera: nothing installed'

# ---- enroll: downloads the models when missing, then takes the poses ----
[[ "$(code "$binary" security face enroll)" == 2 ]] || fail 'enroll without --yes is a plan'
: > "$LOG"; out="$(FAKE_MODELS=missing run "$binary" security face enroll --yes --json)"
jq -e '.data.user == "dev" and .data.poses == 5 and .data.quality == 0.91 and .data.models_fetched' <<<"$out" >/dev/null || fail "enroll: $out"
has 'sudo bxos-face models fetch --json' || fail "enroll fetches the models when missing: $(cat "$LOG")"
has 'sudo bxos-face enroll dev --json' || fail 'enroll runs bxos-face enroll for the user'
[[ "$(grep -n 'models fetch' "$LOG" | head -1 | cut -d: -f1)" -lt "$(grep -n 'bxos-face enroll' "$LOG" | head -1 | cut -d: -f1)" ]] || fail 'the models come before the poses'
: > "$LOG"; run "$binary" security face enroll --user=sam --yes >/dev/null; has 'bxos-face enroll sam --json' || fail 'enroll --user'
! has 'models fetch' || fail 'the models were already there'
FAKE_MODELS=missing run "$binary" security face enroll --dry-run | grep -q 'models fetch' || fail 'the plan shows the download'
[[ "$(code "$binary" security face enroll --user='Bad;Name' --yes)" == 2 ]] || fail 'a bad user name exits 2'

# ---- verify: runs at once, the contract JSON; no match exits 1; bxos-face exit 4 and 124 map to 4 and 3 ----
: > "$LOG"; run "$binary" security face verify --json | jq -e '.data.match and .data.score == 0.71 and .data.live and .data.ms == 380' >/dev/null || fail 'verify JSON'
has 'sudo bxos-face verify dev --json' || fail 'verify runs bxos-face'
[[ "$(FAKE_MATCH=no code "$binary" security face verify)" == 1 ]] || fail 'no match exits 1'
[[ "$(FAKE_EXIT=4 code "$binary" security face verify)" == 4 ]] || fail 'no templates exits 4'
{ FAKE_EXIT=4 run "$binary" security face verify 2>&1 || true; } | grep -q 'no face is enrolled' || fail 'the reason is shown'
[[ "$(FAKE_EXIT=124 code "$binary" security face verify)" == 3 ]] || fail 'a camera timeout exits 3'
[[ "$(FAKE_EXIT=6 code "$binary" security face verify)" == 6 ]] || fail 'a failure exits 6'

# ---- delete ----
[[ "$(code "$binary" security face delete)" == 2 ]] || fail 'delete without --yes is a plan'
: > "$LOG"; run "$binary" security face delete --yes --json | jq -e '.data.removed == ["dev"]' >/dev/null || fail 'delete'
has 'bxos-face delete dev --json' || fail 'delete runs bxos-face for you'
run "$binary" security face delete --all --yes --json | jq -e '.data.removed == ["dev","sam"]' >/dev/null || fail 'delete --all'
[[ "$(BIN="$tmp/nobin" code "$binary" security face delete --yes)" == 4 ]] || fail 'delete without the package exits 4'

[[ "$(code "$binary" security face nonsense)" == 2 ]] || fail 'usage exits 2'
echo "face-test: ok"
