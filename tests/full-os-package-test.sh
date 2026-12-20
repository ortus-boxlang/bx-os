#!/usr/bin/env bash
# packaging/bxos-full-os/PKGBUILD: package() writes the full OS marker, refuses bad values, and bxos reads what it writes. Runs package()
# directly (no makepkg). Usage: full-os-package-test.sh BINARY
. "$(dirname "$0")/lib/harness.sh"
pkgbuild="$root/packaging/bxos-full-os/PKGBUILD"
bash -n "$pkgbuild" || fail 'syntax'
# build ENV...: runs package() in a clean shell with these variables, into $tmp/pkg; prints its exit code
build() { rm -rf "$tmp/pkg"; set +e; env -i PATH="$PATH" CARCH=x86_64 "$@" bash -c 'source "$1"; pkgdir="$2"; package' _ "$pkgbuild" "$tmp/pkg" >/dev/null 2>&1; local c=$?; set -e; echo "$c"; }
marker="$tmp/pkg/usr/lib/bxos/full-os.json"

[[ "$(build BXOS_EDITION=try BXOS_IMAGE=2026.12.1 BXOS_SNAPSHOT=2026-12-01)" == 0 ]] || fail 'a good build'
jq -e '. == { v: 1, edition: "try", image: "2026.12.1", arch: "x86_64", snapshot: "2026-12-01" }' "$marker" >/dev/null || fail "the marker: $(cat "$marker")"
[[ "$(stat -c %a "$marker")" == 644 ]] || fail 'the marker is 644'
unit="$tmp/pkg/usr/lib/systemd/system/bxos-first-boot.service"
grep -qx 'ExecStart=/usr/local/bin/bxos first-boot' "$unit" || fail 'the first boot unit runs bxos first-boot'
grep -qx 'ConditionPathExists=!/var/lib/bxos/first-boot.json' "$unit" || fail 'the first boot unit stops once first boot ran'
grep -qx 'Before=display-manager.service getty@tty1.service' "$unit" || fail 'the first boot unit runs before the login screen'
grep -qx 'ExecStartPre=-/usr/bin/plymouth quit' "$unit" || fail 'the first boot unit takes tty1 from the boot splash'
! grep -q $'^\t' "$unit" || fail 'the unit has no leading tabs'
env BXOS_FULL_OS_FILE="$marker" HOME="$tmp" "$binary" about --json | jq -e '.data.fullOs.active and .data.fullOs.edition == "try" and (.data.fullOs.problems | length == 0)' >/dev/null || fail 'bxos reads the marker with no problems'
[[ "$(build BXOS_EDITION=iso BXOS_IMAGE=2027.1.2 BXOS_SNAPSHOT=2027-01-01 BXOS_ARCH=aarch64)" == 0 ]] && jq -e '.edition == "iso" and .arch == "aarch64"' "$marker" >/dev/null || fail 'iso on aarch64'
[[ "$(build BXOS_EDITION=usb BXOS_IMAGE=2026.12.1 BXOS_SNAPSHOT=2026-12-01)" != 0 ]] || fail 'an unknown edition is refused'
[[ "$(build BXOS_EDITION=try BXOS_IMAGE=latest BXOS_SNAPSHOT=2026-12-01)" != 0 ]] || fail 'a bad image version is refused'
[[ "$(build BXOS_EDITION=try BXOS_IMAGE=2026.12.1 BXOS_SNAPSHOT=december)" != 0 ]] || fail 'a bad snapshot date is refused'
[[ "$(build BXOS_EDITION=try BXOS_IMAGE=2026.12.1 BXOS_SNAPSHOT=2026-12-01 BXOS_ARCH=armv7h)" != 0 ]] || fail 'an unknown CPU is refused'
[[ "$(env -i BXOS_IMAGE=2026.12.1 bash -c 'source "$1"; echo "$pkgname $pkgver $arch"' _ "$pkgbuild")" == "bxos-full-os 2026.12.1 any" ]] || fail 'name, version and arch'
# the factory serves PKG_DIR per CPU and keeps bxos on it, so a Setup step that adds the repository (xremap on aarch64) does not
# switch to the published one mid-build (that database with these packages fails every signature check)
factory="$root/try/factory/build-image.sh"
grep -q 'server="file:///var/tmp/bxos-pkgs/\\$arch"' "$factory" || fail 'the factory serves the local packages per CPU'
grep -q 'REPO_ENV="BXOS_PKG_URL=file:///var/tmp/bxos-pkgs "' "$factory" || fail 'the factory points bxos at the local packages'
[[ "$(grep -c 'as_build "${REPO_ENV}' "$factory")" == 3 ]] || fail 'install.sh and both bxos init runs see the local packages'
echo "full-os-package-test ok"
