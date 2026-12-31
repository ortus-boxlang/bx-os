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
jq -e '. == { v: 1, edition: "try", image: "2026.12.1", arch: "x86_64", snapshot: "2026-12-01", build: "", built: "", commit: "", bxos: "" }' "$marker" >/dev/null || fail "the marker: $(cat "$marker")"
[[ "$(stat -c %a "$marker")" == 644 ]] || fail 'the marker is 644'
unit="$tmp/pkg/usr/lib/systemd/system/bxos-first-boot.service"
grep -qx 'ExecStart=/usr/local/bin/bxos first-boot' "$unit" || fail 'the first boot unit runs bxos first-boot'
grep -qx 'ConditionPathExists=!/var/lib/bxos/first-boot.json' "$unit" || fail 'the first boot unit stops once first boot ran'
grep -qx 'Before=display-manager.service getty@tty1.service' "$unit" || fail 'the first boot unit runs before the login screen'
grep -qx 'ExecStartPre=-/usr/bin/plymouth quit' "$unit" || fail 'the first boot unit takes tty1 from the boot splash'
! grep -q $'^\t' "$unit" || fail 'the unit has no leading tabs'
env BXOS_FULL_OS_FILE="$marker" HOME="$tmp" "$binary" about --json | jq -e '.data.fullOs.active and .data.fullOs.edition == "try" and (.data.fullOs.problems | length == 0)' >/dev/null || fail 'bxos reads the marker with no problems'
# the image's build identity (try-images.yml passes it through the factory)
[[ "$(build BXOS_EDITION=try BXOS_IMAGE=1.0.0-snapshot BXOS_SNAPSHOT=2026-12-01 BXOS_IMAGE_BUILD=57 BXOS_IMAGE_BUILT=2026-12-21T04:17:00Z BXOS_IMAGE_COMMIT=abc1234 BXOS_IMAGE_BXOS=1.0.0-snapshot+412)" == 0 ]] || fail 'a snapshot image with its build identity'
jq -e '.image == "1.0.0-snapshot" and .build == "57" and .built == "2026-12-21T04:17:00Z" and .commit == "abc1234" and .bxos == "1.0.0-snapshot+412"' "$marker" >/dev/null || fail "the build identity: $(cat "$marker")"
env BXOS_FULL_OS_FILE="$marker" HOME="$tmp" "$binary" about --plain | grep -Fq 'Try BxOS image 1.0.0-snapshot (build 57, built 2026-12-21), packages from 2026-12-01' || fail 'about shows the image build'
for bad in BXOS_IMAGE_BUILD=x BXOS_IMAGE_BUILT=yesterday BXOS_IMAGE_COMMIT=nothex BXOS_IMAGE_BXOS=latest; do
	[[ "$(build BXOS_EDITION=try BXOS_IMAGE=1.0.0 BXOS_SNAPSHOT=2026-12-01 "$bad")" != 0 ]] || fail "a bad build identity is refused: $bad"
done
[[ "$(build BXOS_EDITION=iso BXOS_IMAGE=2027.1.2 BXOS_SNAPSHOT=2027-01-01 BXOS_ARCH=aarch64)" == 0 ]] && jq -e '.edition == "iso" and .arch == "aarch64"' "$marker" >/dev/null || fail 'iso on aarch64'
# the mac edition (aarch64 only) adds the Mac first boot: the script and its unit, once, before the first boot screen
[[ "$(build BXOS_EDITION=mac BXOS_IMAGE=1.1.0 BXOS_SNAPSHOT=2027-01-01 BXOS_ARCH=aarch64)" == 0 ]] && jq -e '.edition == "mac" and .arch == "aarch64"' "$marker" >/dev/null || fail 'mac on aarch64'
cmp -s "$tmp/pkg/usr/lib/bxos/bxos-mac-first-boot" "$root/packaging/bxos-full-os/bxos-mac-first-boot" && [[ -x "$tmp/pkg/usr/lib/bxos/bxos-mac-first-boot" ]] || fail 'the Mac first boot script is installed'
u="$tmp/pkg/usr/lib/systemd/system/bxos-mac-first-boot.service"
grep -qx 'ExecStart=/usr/lib/bxos/bxos-mac-first-boot' "$u" && grep -qx 'ConditionPathExists=!/var/lib/bxos/mac-first-boot.done' "$u" && grep -qx 'Type=oneshot' "$u" \
	&& grep -q '^Before=bxos-first-boot.service' "$u" && grep -qx 'WantedBy=multi-user.target' "$u" || fail "the Mac first boot unit: $(cat "$u" 2>/dev/null)"
[[ "$(build BXOS_EDITION=mac BXOS_IMAGE=1.1.0 BXOS_SNAPSHOT=2027-01-01 BXOS_ARCH=x86_64)" != 0 ]] || fail 'the mac edition is refused on x86_64'
[[ "$(build BXOS_EDITION=try BXOS_IMAGE=1.1.0 BXOS_SNAPSHOT=2027-01-01 BXOS_ARCH=aarch64)" == 0 && ! -e "$tmp/pkg/usr/lib/systemd/system/bxos-mac-first-boot.service" ]] || fail 'only the mac edition has the Mac first boot'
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
# Arch Linux ARM's makepkg.conf names packages .pkg.tar.xz; the factory asks for .zst so pacman -U finds the full OS package on both CPUs
grep -q 'PKGEXT=.pkg.tar.zst makepkg' "$factory" || fail 'the full OS package is built as .pkg.tar.zst on every CPU'
# the build user's commands get the run's GitHub token (mvm reads it), so the API rate limit does not stop install.sh
grep -q 'GITHUB_TOKEN="${GITHUB_TOKEN:-}" bash -lc' "$factory" || fail 'as_build passes GITHUB_TOKEN to the build user'
# the image layout the factory writes (try/factory/build-image.sh): the ESP is /boot in the image, so kernel updates reach Limine, and
# limine.conf names the entry limine-snapper-sync looks for, with a //Snapshots place for the snapshot entries
fac="$root/try/factory/build-image.sh"
grep -q '/boot vfat rw,relatime' "$fac" || fail 'fstab mounts the ESP at /boot'
grep -q 'mount -t vfat .* "$P1" "$mnt/boot"' "$fac" || fail 'the build mounts the ESP at /boot, so pacstrap puts the kernel there'
grep -q 'cat > "$mnt/boot/limine.conf"' "$fac" && ! grep -q 'mcopy' "$fac" || fail 'limine.conf is written on the mounted ESP'
# limine.conf exists before bxos init runs, so the boot splash step can add `splash` to its cmdline: line (the install phase calls
# limine_conf before the first install.sh, and finish does not write it again)
inst="$(sed -n '/^phase_install() {/,/^}/p' "$fac")"
lc="$(grep -n '^	limine_conf$' <<<"$inst" | cut -d: -f1 || true)"; is="$(grep -n 'install.sh' <<<"$inst" | head -1 | cut -d: -f1 || true)"
[[ -n "$lc" && -n "$is" ]] && (( lc < is )) || fail 'limine.conf is written before bxos init'
! sed -n '/^phase_finish() {/,/^}/p' "$fac" | grep -q 'limine.conf' || fail 'phase_finish does not write limine.conf again'
grep -q '^	/+BxOS$' "$fac" && grep -q 'TARGET_OS_NAME="BxOS"' "$fac" || fail 'the boot entry and limine-snapper-sync agree on the name BxOS'
grep -q '^	    //Snapshots$' "$fac" && grep -q '^	default_entry: 2$' "$fac" || fail 'limine.conf has //Snapshots and boots the kernel entry under /+BxOS'
grep -q 'snapper --no-dbus -c root create-config /' "$fac" || fail 'the image has a snapper root config'
grep -q 'Target = limine' "$fac" || fail 'a pacman hook copies a new Limine loader to the ESP'
grep -q 'pkgs=(bxos-hyprbars limine-snapper-sync bxos-face)' "$root/scripts/build-packages.sh" && bash -n "$root/packaging/limine-snapper-sync/PKGBUILD" || fail 'limine-snapper-sync is built for [bxos] on both CPUs'
echo "full-os-package-test ok"
