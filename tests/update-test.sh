#!/usr/bin/env bash
# `bxos update ...` and `system update` with a fake curl serving local files and fake systemctl, notify-send, snapper, pacman. Usage: update-test.sh BINARY
. "$(dirname "$0")/lib/harness.sh"
mkdir -p "$tmp/bin" "$tmp/home" "$tmp/srv/stable" "$tmp/srv/snapshot" "$tmp/inst"; export LOG="$tmp/log"; : > "$LOG"
# the fake server: http://fake/<path> is $tmp/srv/<path>; curl -o FILE URL copies, otherwise prints
printf '#!/usr/bin/env bash\nout=""; url=""\nwhile [ $# -gt 0 ]; do case "$1" in -o) out="$2"; shift ;; http://*) url="$1" ;; esac; shift; done\nsrc="%s/srv/${url#http://fake/}"\n[ -f "$src" ] || exit 22\nif [ -n "$out" ]; then cp "$src" "$out"; else cat "$src"; fi\n' "$tmp" > "$tmp/bin/curl"
for t in systemctl notify-send snapper yay; do printf '#!/usr/bin/env bash\necho "%s $*" >> "$LOG"\n' $t > "$tmp/bin/$t"; done
printf '#!/usr/bin/env bash\necho "sudo $*" >> "$LOG"\n' > "$tmp/bin/sudo"
printf '#!/usr/bin/env bash\nprintf "pkg1 1 -> 2\\npkg2 1 -> 2\\n"\n' > "$tmp/bin/checkupdates"
# the fixtures are the x86_64 build whatever CPU runs the test; the aarch64 cases put their own uname first
printf '#!/usr/bin/env bash\necho x86_64\n' > "$tmp/bin/uname"
chmod +x "$tmp/bin"/*
echo "old build" > "$tmp/inst/bxos"; chmod +x "$tmp/inst/bxos"
new="$tmp/srv/snapshot/bxos-linux-x86_64"; echo "new build" > "$new"; sum="$(sha256sum "$new" | cut -d' ' -f1)"
echo "$sum  bxos-linux-x86_64" > "$new.sha256"
printf 'version=0.12.0\ncommit=abc1234\nsha256=%s\nbuiltAt=2026-11-13T00:00:00Z\n' "$sum" > "$tmp/srv/snapshot/version-latest.properties"
oldsum="$(sha256sum "$tmp/inst/bxos" | cut -d' ' -f1)"
printf 'version=0.11.0\ncommit=1111111\nsha256=%s\nbuiltAt=2026-11-01T00:00:00Z\n' "$oldsum" > "$tmp/srv/stable/version-latest.properties"
run() { env HOME="$tmp/home" BXOS_PUBKEY_FILE=none BXOS_CONFIG_HOME="$tmp/cfg" BXOS_BASE_URL=http://fake BXOS_SELF="$tmp/inst/bxos" PATH="$tmp/bin:$PATH" LOG="$LOG" "$@"; }

# channels
run "$binary" update channel | grep -q 'channel: snapshot' || fail 'default channel is snapshot (stable has no release until the first v* tag)'
[[ "$(code "$binary" update channel nightly)" == 4 ]] || fail 'unknown channel exits 4'
# stable: the binary matches the published sha, so it is current (and two system updates are counted)
run "$binary" update channel stable >/dev/null || fail 'set the stable channel'
run "$binary" update check --json | jq -e '.data.update_available == false and .data.system_updates == 2 and .data.channel == "stable"' >/dev/null || fail "stable check: $(run "$binary" update check --json)"
# snapshot: a different sha is an update (exit 10)
run "$binary" update channel snapshot >/dev/null
[[ "$(code "$binary" update check)" == 10 ]] || fail 'snapshot update available exits 10'
run "$binary" update check --notify >/dev/null || true; grep -q '^notify-send -a BxOS BxOS updates' "$LOG" || fail "notification: $(cat "$LOG")"
# apply: plan, then replace; the checksum must match
[[ "$(code "$binary" update apply)" == 2 ]] || fail 'apply without --yes exits 2'
echo "deadbeef  bxos-linux-x86_64" > "$new.sha256"
[[ "$(code "$binary" update apply --yes)" == 5 ]] || fail 'a checksum mismatch exits 5'
grep -q 'old build' "$tmp/inst/bxos" || fail 'the binary changed despite the mismatch'
echo "$sum  bxos-linux-x86_64" > "$new.sha256"
run "$binary" update apply --yes | grep -q 'Updated' || fail 'apply'
grep -q 'new build' "$tmp/inst/bxos" && [[ -x "$tmp/inst/bxos" ]] || fail 'the binary was replaced and is executable'
run "$binary" update apply --yes | grep -q 'Already on the latest' || fail 'already current'
[[ "$(code "$binary" update check)" == 0 ]] || fail 'current after the update'
# rollback: apply kept the replaced program next to the installed one; rollback swaps them, a second rollback goes forward again
[[ "$(cat "$tmp/inst/bxos.previous")" == "old build" ]] || fail 'apply kept the replaced program as bxos.previous'
[[ "$(code "$binary" update rollback)" == 2 ]] || fail 'rollback without --yes exits 2'
[[ "$(code "$binary" update rollback --dry-run)" == 0 ]] || fail 'rollback --dry-run exits 0'
grep -q 'new build' "$tmp/inst/bxos" || fail 'a rollback plan changed the program'
run "$binary" update rollback --yes --json | jq -e '.data.rolled_back == true and (.data.previous | endswith("bxos.previous"))' >/dev/null || fail 'rollback json'
grep -q 'old build' "$tmp/inst/bxos" && grep -q 'new build' "$tmp/inst/bxos.previous" && [[ -x "$tmp/inst/bxos" ]] || fail 'rollback swapped the programs'
{ run "$binary" update check --json || true; } | jq -e '.data.rollback_available == true and (.data.version | length > 0)' >/dev/null || fail 'check says a rollback is there'
run "$binary" update rollback --yes >/dev/null; grep -q 'new build' "$tmp/inst/bxos" || fail 'a second rollback goes forward again'
mv "$tmp/inst/bxos.previous" "$tmp/prev.keep"
[[ "$(code "$binary" update rollback --yes)" == 4 ]] || fail 'nothing to roll back to exits 4'
{ run "$binary" update check --json || true; } | jq -e '.data.rollback_available == false' >/dev/null || fail 'check says no rollback'
mv "$tmp/prev.keep" "$tmp/inst/bxos.previous"
# notifications: a daily user timer
: > "$LOG"; run "$binary" update notifications on >/dev/null
grep -q 'OnCalendar=daily' "$tmp/cfg/systemd/user/bxos-update-check.timer" && grep -q 'bxos update check --notify' "$tmp/cfg/systemd/user/bxos-update-check.service" || fail 'timer units'
grep -q 'systemctl --user enable --now bxos-update-check.timer' "$LOG" || fail 'timer enabled'
run "$binary" update notifications status | grep -q 'on (daily)' || fail 'status on'
run "$binary" update notifications off >/dev/null; grep -q 'disable --now bxos-update-check.timer' "$LOG" || fail 'timer disabled'
# signatures: with a public key the properties must be signed (Ed25519), a missing or bad signature is exit 5
if command -v openssl >/dev/null; then
	mkdir -p "$tmp/srv/snapshot" "$tmp/keys"; cp "$new.keep" "$new" 2>/dev/null || true
	openssl genpkey -algorithm ed25519 -out "$tmp/keys/k.pem" 2>/dev/null; openssl pkey -in "$tmp/keys/k.pem" -pubout -out "$tmp/keys/pub.pem"
	openssl genpkey -algorithm ed25519 -out "$tmp/keys/other.pem" 2>/dev/null; openssl pkey -in "$tmp/keys/other.pem" -pubout -out "$tmp/keys/other.pub"
	echo "signed build" > "$new"; sum2="$(sha256sum "$new" | cut -d' ' -f1)"; echo "$sum2  bxos-linux-x86_64" > "$new.sha256"
	printf 'version=0.13.0\ncommit=def5678\nsha256=%s\nchannel=snapshot\n' "$sum2" > "$tmp/srv/snapshot/version-latest.properties"
	signit() { openssl pkeyutl -sign -rawin -inkey "$tmp/keys/k.pem" -in "$tmp/srv/snapshot/version-latest.properties" -out "$tmp/srv/snapshot/version-latest.properties.sig"; }
	srun() { env HOME="$tmp/home" BXOS_CONFIG_HOME="$tmp/cfg" BXOS_BASE_URL=http://fake BXOS_SELF="$tmp/inst/bxos" BXOS_PUBKEY_FILE="${KEY:-$tmp/keys/pub.pem}" PATH="$tmp/bin:$PATH" LOG="$LOG" "$@"; }
	scode() { set +e; srun "$@" >/dev/null 2>&1; local c=$?; set -e; echo "$c"; }
	[[ "$(scode "$binary" update check)" == 5 ]] || fail 'a missing signature is exit 5'
	signit; [[ "$(scode "$binary" update check)" == 10 ]] || fail 'a valid signature checks fine (update available)'
	KEY="$tmp/keys/other.pub" bash -c 'true'; [[ "$(KEY="$tmp/keys/other.pub" scode "$binary" update check)" == 5 ]] || fail 'a signature by another key is exit 5'
	printf 'version=0.13.0\ncommit=def5678\nsha256=%s\nchannel=snapshot\nextra=1\n' "$sum2" > "$tmp/srv/snapshot/version-latest.properties"
	[[ "$(scode "$binary" update check)" == 5 ]] || fail 'properties changed after signing are exit 5'
	[[ "$(scode "$binary" update apply --yes)" == 5 ]] || fail 'apply refuses a bad signature'
	grep -q 'new build' "$tmp/inst/bxos" || fail 'the binary changed despite a bad signature'
	printf 'version=0.13.0\ncommit=def5678\nsha256=%s\nchannel=snapshot\n' "$sum2" > "$tmp/srv/snapshot/version-latest.properties"; signit
	srun "$binary" update apply --yes | grep -q 'Updated' || fail 'apply with a valid signature'
	grep -q 'signed build' "$tmp/inst/bxos" || fail 'the signed build was installed'
fi
# aarch64: bxos-linux-aarch64 and sha256_aarch64; a release without an aarch64 build is not an update, and apply says so
mkdir -p "$tmp/arm" "$tmp/srv/snapshot"; printf '#!/usr/bin/env bash\necho aarch64\n' > "$tmp/arm/uname"; chmod +x "$tmp/arm/uname"
arun() { env HOME="$tmp/home" BXOS_PUBKEY_FILE=none BXOS_CONFIG_HOME="$tmp/cfg" BXOS_BASE_URL=http://fake BXOS_SELF="$tmp/inst/bxos" PATH="$tmp/arm:$tmp/bin:$PATH" LOG="$LOG" "$@"; }
acode() { set +e; arun "$@" >/dev/null 2>&1; local c=$?; set -e; echo "$c"; }
printf 'version=0.14.0\ncommit=a64a64a\nsha256=%s\n' "$(printf x | sha256sum | cut -d' ' -f1)" > "$tmp/srv/snapshot/version-latest.properties"
[[ "$(acode "$binary" update check)" == 0 ]] || fail 'no aarch64 build is no update on aarch64'
arm="$tmp/srv/snapshot/bxos-linux-aarch64"; echo "arm build" > "$arm"; armsum="$(sha256sum "$arm" | cut -d' ' -f1)"; echo "$armsum  bxos-linux-aarch64" > "$arm.sha256"
printf 'version=0.14.0\ncommit=a64a64a\nsha256=%s\nsha256_aarch64=%s\n' "$(printf x | sha256sum | cut -d' ' -f1)" "$armsum" > "$tmp/srv/snapshot/version-latest.properties"
[[ "$(acode "$binary" update check)" == 10 ]] || fail 'an aarch64 build is an update on aarch64'
arun "$binary" update apply --yes | grep -q 'Updated' || fail 'apply on aarch64'
grep -q 'arm build' "$tmp/inst/bxos" || fail 'the aarch64 build was installed'
printf '#!/usr/bin/env bash\necho armv7l\n' > "$tmp/arm/uname"; [[ "$(acode "$binary" update apply --yes)" == 4 ]] || fail 'another CPU is a precondition failure'
# the server is down: exit 5
rm -rf "$tmp/srv/snapshot"; [[ "$(code "$binary" update check)" == 5 ]] || fail 'unreachable server exits 5'
# update all checks the release first: an unreachable server is exit 5 and nothing runs
: > "$LOG"; [[ "$(code "$binary" update all --yes)" == 5 ]] || fail 'update all with an unreachable server exits 5'
[[ -z "$(cat "$LOG")" ]] || fail "update all ran something before the release check: $(cat "$LOG")"
# system update: a snapshot first when snapper is there
[[ "$(code "$binary" system update)" == 2 ]] || fail 'system update without --yes exits 2'
: > "$LOG"; run "$binary" system update --yes >/dev/null
[[ "$(sed -n 1p "$LOG")" == sudo\ snapper* ]] && grep -q 'sudo pacman -Syu --noconfirm' "$LOG" && grep -q 'yay -Sua --noconfirm --removemake' "$LOG" || fail "system update order: $(cat "$LOG")"
# scopes: --repo is the snapshot and pacman only, --aur the snapshot and the AUR helper only, --all (the default) both
: > "$LOG"; run "$binary" system update --repo --yes >"$tmp/o.txt" 2>&1 || fail "repo run: $(cat "$tmp/o.txt")"
[[ "$(sed -n 1p "$LOG")" == sudo\ snapper* ]] && grep -q 'sudo pacman -Syu --noconfirm' "$LOG" && ! grep -q 'yay' "$LOG" || fail "system update --repo: $(cat "$LOG")"
: > "$LOG"; run "$binary" system update --aur --yes >/dev/null
[[ "$(sed -n 1p "$LOG")" == sudo\ snapper* ]] && grep -q 'yay -Sua --noconfirm --removemake' "$LOG" && ! grep -q 'pacman -Syu' "$LOG" || fail "system update --aur: $(cat "$LOG")"
: > "$LOG"; run "$binary" system update --all --yes >/dev/null
grep -q 'pacman -Syu' "$LOG" && grep -q 'yay -Sua' "$LOG" || fail "system update --all: $(cat "$LOG")"
: > "$LOG"; [[ "$(code "$binary" system update --repo)" == 2 ]] || fail 'a scoped plan without --yes exits 2'
{ run "$binary" system update --aur --json || true; } | jq -e '.exit == 2 and .data.scope == "aur" and .data.snapshot == true and (.data.steps | length == 2) and .data.steps[1] == "yay -Sua --noconfirm --removemake"' >/dev/null || fail "aur plan json: $(run "$binary" system update --aur --json || true)"
[[ -z "$(cat "$LOG")" ]] || fail "a plan ran something: $(cat "$LOG")"
[[ "$(code "$binary" system update --repo --dry-run)" == 0 ]] || fail '--dry-run exits 0'
[[ "$(code "$binary" system update --repo --aur --yes)" == 2 ]] || fail 'two scopes are a usage error'
[[ -z "$(cat "$LOG")" ]] || fail "two scopes ran something: $(cat "$LOG")"
# --aur without a helper: exit 4 and nothing runs
mkdir -p "$tmp/nohelper"; cp "$tmp/bin/"* "$tmp/nohelper/"; rm "$tmp/nohelper/yay"
nh() { env HOME="$tmp/home" BXOS_PUBKEY_FILE=none BXOS_CONFIG_HOME="$tmp/cfg" PATH="$tmp/nohelper:$PATH" LOG="$LOG" "$@"; }
set +e; nh "$binary" system update --aur --yes >/dev/null 2>&1; c=$?; set -e
if command -v yay >/dev/null; then :; else [[ "$c" == 4 ]] || fail "--aur without a helper exits 4, got $c"; fi
# a helper that is paru is used
printf '#!/usr/bin/env bash\necho "paru $*" >> "$LOG"\n' > "$tmp/nohelper/paru"; chmod +x "$tmp/nohelper/paru"
: > "$LOG"; nh "$binary" system update --aur --yes >/dev/null 2>&1 || true
if command -v yay >/dev/null; then :; else grep -q 'paru -Sua --noconfirm --removemake' "$LOG" || fail "paru as the helper: $(cat "$LOG")"; fi
# the install bundle (images and wallpapers): check says which part is old, apply updates it, a local bundle is kept
b="$tmp/bundle"; mkdir -p "$b/bootstrap" "$tmp/srv/snapshot" "$tmp/home/.local/share/bxos"
printf '#!/usr/bin/env bash\n# stub install.sh: the bundle stage records what it was given\n[[ "$1" == bundle && "$2" == --yes ]] || exit 2\nmkdir -p "$HOME/.local/share/bxos"\nprintf "{\\"source\\":\\"release\\",\\"sha256\\":\\"%%s\\",\\"version\\":\\"%%s\\"}\\n" "$BXOS_BUNDLE_SHA256" "$BXOS_BUNDLE_VERSION" > "$HOME/.local/share/bxos/bundle.json"\n' > "$b/bootstrap/install.sh"
tar -czf "$tmp/srv/snapshot/bootstrap.tar.gz" -C "$b" bootstrap; bsum="$(sha256sum "$tmp/srv/snapshot/bootstrap.tar.gz" | cut -d' ' -f1)"; bsize="$(stat -c %s "$tmp/srv/snapshot/bootstrap.tar.gz")"
cursum="$(sha256sum "$tmp/inst/bxos" | cut -d' ' -f1)"
printf 'version=0.14.0\ncommit=aaa1111\nsha256=%s\nbootstrap_sha256=%s\nbootstrap_size=%s\nchannel=snapshot\n' "$cursum" "$bsum" "$bsize" > "$tmp/srv/snapshot/version-latest.properties"
run "$binary" update channel snapshot >/dev/null; rm -f "$tmp/home/.local/share/bxos/bundle.json"
# the program is current, the bundle is not (no note): exit 10 and only the assets are available
[[ "$(code "$binary" update check)" == 10 ]] || fail 'a missing bundle note is an update (exit 10)'
j="$(run "$binary" update check --json || true)"  # exit 10 is the answer
jq -e '.data.binary_available == false and .data.assets_available == true and .data.assets_size > 0' <<<"$j" >/dev/null || fail "bundle check json: $j"
{ run "$binary" update apply || true; } | grep -q 'images and wallpapers' || fail 'the plan names the images'
[[ "$(code "$binary" update apply)" == 2 ]] || fail 'the bundle plan exits 2'
[[ "$(code "$binary" update apply --yes --only=nothing)" == 2 ]] || fail '--only takes binary or assets'
echo "bad" > "$tmp/srv/snapshot/bootstrap.tar.gz.keep"; cp "$tmp/srv/snapshot/bootstrap.tar.gz" "$tmp/bundle.keep"; echo corrupt > "$tmp/srv/snapshot/bootstrap.tar.gz"
[[ "$(code "$binary" update apply --yes)" == 5 ]] || fail 'a bundle that does not match its SHA-256 exits 5'
[[ ! -f "$tmp/home/.local/share/bxos/bundle.json" ]] || fail 'a bad bundle changed the note'
cp "$tmp/bundle.keep" "$tmp/srv/snapshot/bootstrap.tar.gz"
out="$(run "$binary" update apply --yes --only=assets 2>&1 || true)" ; grep -q 'Updated the images' <<<"$out" || fail "apply the bundle: $out"
jq -e --arg s "$bsum" '.source == "release" and .sha256 == $s and .version == "0.14.0"' "$tmp/home/.local/share/bxos/bundle.json" >/dev/null || fail 'the note records the release bundle'
[[ "$(code "$binary" update check)" == 0 ]] || fail 'current after the bundle update'
# a bundle copied from a checkout (setup-local.sh) is never offered a release one
echo '{"source":"local"}' > "$tmp/home/.local/share/bxos/bundle.json"
printf 'version=0.15.0\ncommit=bbb2222\nsha256=%s\nbootstrap_sha256=%s\nbootstrap_size=%s\nchannel=snapshot\n' "$cursum" "0000000000000000000000000000000000000000000000000000000000000000" "$bsize" > "$tmp/srv/snapshot/version-latest.properties"
[[ "$(code "$binary" update check)" == 0 ]] || fail 'a local bundle is not offered a release one'
run "$binary" update check | grep -q 'local build' || fail 'check says the bundle is local'
run "$binary" update apply --yes | grep -q 'local build' || fail 'apply keeps a local bundle'
# install.sh bundle: records where the images came from (skipped as root, the installer refuses root)
if [[ "$(id -u)" != 0 ]]; then
	b="$tmp/bundle-home"; mkdir -p "$b"
	env HOME="$b" XDG_DATA_HOME="$b/d" bash "$(cd "$(dirname "$0")/.." && pwd)/bootstrap/install.sh" bundle --yes >/dev/null 2>&1 || fail 'install.sh bundle'
	[[ "$(jq -r .source "$b/d/bxos/bundle.json")" == local ]] || fail 'a checkout install is marked local'
	env HOME="$b" XDG_DATA_HOME="$b/d" BXOS_BUNDLE_SHA256="$(printf 'b%.0s' {1..64})" BXOS_BUNDLE_VERSION=1.2 bash "$(cd "$(dirname "$0")/.." && pwd)/bootstrap/install.sh" bundle --yes >/dev/null 2>&1 || fail 'install.sh bundle (release)'
	[[ "$(jq -r '.source + .version' "$b/d/bxos/bundle.json")" == release1.2 ]] || fail 'a release install records its hash and version'
fi

# update all: the snapshot, the repository packages, the AUR packages, then BxOS, as one step
mkdir -p "$tmp/srv/snapshot"; rm -f "$tmp/home/.local/share/bxos/bundle.json"; echo '{"source":"local"}' > "$tmp/home/.local/share/bxos/bundle.json"
new="$tmp/srv/snapshot/bxos-linux-x86_64"; echo "all build" > "$new"; asum="$(sha256sum "$new" | cut -d' ' -f1)"; echo "$asum  bxos-linux-x86_64" > "$new.sha256"
printf 'version=0.16.0\ncommit=ccc3333\nsha256=%s\nchannel=snapshot\n' "$asum" > "$tmp/srv/snapshot/version-latest.properties"
echo "before all" > "$tmp/inst/bxos"; chmod +x "$tmp/inst/bxos"
: > "$LOG"; [[ "$(code "$binary" update all)" == 2 ]] || fail 'update all without --yes exits 2'
[[ "$(code "$binary" update all --dry-run)" == 0 ]] || fail 'update all --dry-run exits 0'
j="$(run "$binary" update all --json || true)"
jq -e '.exit == 2 and .data.snapshot == true and .data.install_yay == false and .data.update_binary == true and (.data.steps | length == 4) and (.data.steps[0] | startswith("sudo snapper create")) and .data.steps[2] == "yay -Sua --noconfirm --removemake" and (.data.steps[3] | startswith("replace "))' <<<"$j" >/dev/null || fail "update all plan json: $j"
[[ -z "$(cat "$LOG")" ]] || fail "an update all plan ran something: $(cat "$LOG")"
run "$binary" update all --yes >"$tmp/all.txt" 2>&1 || fail "update all: $(cat "$tmp/all.txt")"
[[ "$(sed -n 1p "$LOG")" == "sudo snapper create --description before bxos update all" && "$(sed -n 2p "$LOG")" == "sudo pacman -Syu --noconfirm" && "$(sed -n 3p "$LOG")" == "yay -Sua --noconfirm --removemake" ]] || fail "update all order: $(cat "$LOG")"
grep -q 'all build' "$tmp/inst/bxos" && grep -q 'before all' "$tmp/inst/bxos.previous" || fail 'update all replaced the program last and kept the old one'
grep -q '\[4/4\]' "$tmp/all.txt" || fail "update all counts its steps: $(cat "$tmp/all.txt")"
run "$binary" update all --yes | grep -q 'already on the latest' || fail 'update all says BxOS is current'
# a package step that fails stops update all before BxOS
mkdir -p "$tmp/failbin"; cp "$tmp/bin/"* "$tmp/failbin/"
printf '#!/usr/bin/env bash\necho "sudo $*" >> "$LOG"\n[ "$1" = pacman ] && exit 1\nexit 0\n' > "$tmp/failbin/sudo"; chmod +x "$tmp/failbin/sudo"
echo "before fail" > "$tmp/inst/bxos"; chmod +x "$tmp/inst/bxos"
fr() { env HOME="$tmp/home" BXOS_PUBKEY_FILE=none BXOS_CONFIG_HOME="$tmp/cfg" BXOS_BASE_URL=http://fake BXOS_SELF="$tmp/inst/bxos" PATH="$tmp/failbin:$PATH" LOG="$LOG" "$@"; }
: > "$LOG"; set +e; fr "$binary" update all --yes >/dev/null 2>&1; c=$?; set -e
[[ "$c" == 6 ]] || fail "a failed package step exits 6, got $c"
grep -q 'before fail' "$tmp/inst/bxos" && ! grep -q 'yay -Sua' "$LOG" || fail "update all went on after a failed step: $(cat "$LOG")"
# no AUR helper on Arch: update all installs yay first (pacman has it here), then uses it
if ! command -v yay >/dev/null && ! command -v paru >/dev/null; then
	rm -f "$tmp/nohelper/paru"
	printf '#!/usr/bin/env bash\nexit 0\n' > "$tmp/nohelper/pacman"
	cat > "$tmp/nohelper/sudo" <<'SUDO'
#!/usr/bin/env bash
echo "sudo $*" >> "$LOG"
if [ "$1" = pacman ] && [ "$2" = -S ] && [ "${@: -1}" = yay ]; then printf '#!/usr/bin/env bash\necho "yay $*" >> "$LOG"\n' > "$(dirname "$0")/yay"; chmod +x "$(dirname "$0")/yay"; fi
SUDO
	chmod +x "$tmp/nohelper/pacman" "$tmp/nohelper/sudo"
	nha() { env HOME="$tmp/home" BXOS_PUBKEY_FILE=none BXOS_CONFIG_HOME="$tmp/cfg" BXOS_BASE_URL=http://fake BXOS_SELF="$tmp/inst/bxos" PATH="$tmp/nohelper:$PATH" LOG="$LOG" "$@"; }
	j="$(nha "$binary" update all --json || true)"
	jq -e '.data.install_yay == true and (.data.steps[0] | startswith("install yay")) and .data.steps[3] == "yay -Sua --noconfirm --removemake"' <<<"$j" >/dev/null || fail "update all plans yay: $j"
	: > "$LOG"; nha "$binary" update all --yes >/dev/null 2>&1 || fail "update all with yay installed first: $(cat "$LOG")"
	[[ "$(sed -n 1p "$LOG")" == "sudo pacman -S --needed --noconfirm yay" ]] && grep -q '^yay -Sua --noconfirm --removemake' "$LOG" || fail "update all installed yay, then used it: $(cat "$LOG")"
fi

# the launcher layout: BXOS_SELF is the `bxos` launcher script; an update replaces the program next to it (bxos-native), never the launcher
mkdir -p "$tmp/inst2"; printf '#!/bin/sh\n' > "$tmp/inst2/bxos"; chmod +x "$tmp/inst2/bxos"; echo "old build" > "$tmp/inst2/bxos-native"; chmod +x "$tmp/inst2/bxos-native"
run "$binary" update channel snapshot >/dev/null
out2="$(run env BXOS_SELF="$tmp/inst2/bxos" "$binary" update apply --yes 2>&1)"; [[ "$out2" == *Updated* ]] || fail "apply with the launcher layout: $out2"
grep -q "all build" "$tmp/inst2/bxos-native" || fail 'the update replaced bxos-native'
grep -q '^#!/bin/sh' "$tmp/inst2/bxos" || fail 'the launcher was left alone'
[[ "$(cat "$tmp/inst2/bxos-native.previous")" == "old build" ]] || fail 'the old program is kept as bxos-native.previous'

echo "update-test ok"
