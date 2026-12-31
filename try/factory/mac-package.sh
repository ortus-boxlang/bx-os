#!/usr/bin/env bash
# The Mac image's package for Asahi's installer (COMMAND-CONTRACT 13.98). build-image.sh's package phase runs it; it works on plain
# folders and files, so tests/mac-package-test.sh runs it on a fake system.
#
#   mac-package.sh check ROOT ESP          the release checks on a finished system (ROOT, its ESP mounted or copied at ESP). Every
#                                          failed check is printed; exit 1 when any failed. Needs ROOT_UUID and ESP_UUID (blkid's
#                                          values) and PACKAGES (name version repository lines)
#   mac-package.sh pack ESP ROOTIMG OUT    the package: OUT/bxos-mac-CHANNEL-IMAGE.zip (esp/ and root.img), installer_data.json, IMAGE,
#                                          PACKAGES and BUILD. Needs IMAGE, CHANNEL, ESP_UUID and PACKAGES; COMMIT and BUILT optional
set -euo pipefail
KERNEL_FILE=vmlinuz-linux-asahi; INITRAMFS_FILE=initramfs-linux-asahi.img; EFI_FILE=BOOTAA64.EFI
ESP_BYTES=$((4 * 1024 * 1024 * 1024))
usage() { sed -n '2,10p' "$0" | sed 's/^# \{0,1\}//' >&2; exit 2; }

# pkg_version NAME: the version PACKAGES lists for NAME, or nothing
pkg_version() { awk -v n="$1" '$1 == n { print $2; exit }' "$PACKAGES"; }
# local_version ROOT NAME: the version pacman's database in ROOT has for NAME, or nothing
local_version() {
	local d
	for d in "$1"/var/lib/pacman/local/"$2"-[0-9]*; do
		[[ -f "$d/desc" ]] || continue
		[[ "$(sed -n '/^%NAME%$/{n;p;q}' "$d/desc")" == "$2" ]] || continue
		sed -n '/^%VERSION%$/{n;p;q}' "$d/desc"; return 0
	done
}

check() {
	local root=$1 esp=$2 bad=0 v
	[[ -d "$root" && -d "$esp" ]] || { echo "check: ROOT and ESP must be folders" >&2; return 2; }
	[[ -n "${ROOT_UUID:-}" && -n "${ESP_UUID:-}" && -s "${PACKAGES:-}" ]] || { echo "check: ROOT_UUID, ESP_UUID and PACKAGES are needed" >&2; return 2; }
	no() { echo "FAIL $*" >&2; bad=1; }
	# the boot chain: Limine at the removable path, the same file as the limine package's; the kernel, initramfs and m1n1 on the ESP
	cmp -s "$esp/EFI/BOOT/$EFI_FILE" "$root/usr/share/limine/$EFI_FILE" || no "EFI/BOOT/$EFI_FILE is not the limine package's loader"
	[[ -s "$esp/$KERNEL_FILE" ]] || no "no $KERNEL_FILE on the ESP"
	[[ -s "$esp/$INITRAMFS_FILE" ]] || no "no $INITRAMFS_FILE on the ESP"
	[[ -s "$esp/m1n1/boot.bin" ]] || no "no m1n1/boot.bin on the ESP"
	if [[ -f "$esp/limine.conf" ]]; then
		grep -q "path: boot():/$KERNEL_FILE$" "$esp/limine.conf" || no "limine.conf does not boot $KERNEL_FILE"
		grep -q "module_path: boot():/$INITRAMFS_FILE$" "$esp/limine.conf" || no "limine.conf does not load $INITRAMFS_FILE"
		grep -q "cmdline: root=UUID=$ROOT_UUID " "$esp/limine.conf" || no "limine.conf does not name the root $ROOT_UUID"
		! grep -q 'dtb_path' "$esp/limine.conf" || no "limine.conf sets dtb_path (U-Boot hands over the device tree)"
		! grep -q 'console=ttyS0' "$esp/limine.conf" || no "limine.conf has the VM serial console"
	else
		no "no limine.conf on the ESP"
	fi
	# no GRUB anywhere
	[[ -z "$(local_version "$root" grub)" ]] || no "grub is installed"
	! compgen -G "$esp/EFI/*/grub*" >/dev/null || no "a GRUB loader is on the ESP"
	# the packages the image is made of, and the list agrees with pacman's database
	for p in linux-asahi m1n1 uboot-asahi limine; do
		v=$(local_version "$root" "$p")
		[[ -n "$v" ]] || { no "$p is not installed"; continue; }
		[[ "$(pkg_version "$p")" == "$v" ]] || no "PACKAGES says $p $(pkg_version "$p"), pacman has $v"
	done
	! awk '$1 == "grub" { f = 1 } END { exit !f }' "$PACKAGES" || no "PACKAGES lists grub"
	# nothing from the build is left
	! grep -q '^bxos-build:' "$root/etc/passwd" 2>/dev/null || no "the build user is in /etc/passwd"
	[[ ! -e "$root/home/bxos-build" && ! -e "$root/etc/sudoers.d/90-bxos-build" ]] || no "the build user's home or sudo rule is left"
	[[ ! -e "$root/etc/ca-certificates/trust-source/anchors/build-proxy.crt" ]] || no "the build proxy CA is left"
	[[ ! -e "$root/var/tmp/bxos-src" && ! -e "$root/var/tmp/bxos-pkgs" ]] || no "the build sources are left in /var/tmp"
	v=$(awk -F: '$1 == "root" { print $2 }' "$root/etc/shadow" 2>/dev/null)
	[[ "$v" == '!'* || "$v" == '*'* ]] || no "root has a password or none at all (it must be locked)"
	! compgen -G "$root/etc/ssh/ssh_host_*key" >/dev/null || no "SSH host keys are left (each Mac makes its own)"
	[[ ! -s "$root/etc/machine-id" ]] || no "the machine ID is set (each Mac makes its own)"
	[[ ! -e "$root/etc/pacman.d/gnupg" ]] || no "the pacman keyring is left (each Mac makes its own on the first boot)"
	# a plain btrfs root with the ESP at /boot, named the way the installer data names them
	grep -q "^UUID=$ROOT_UUID / btrfs .*subvol=/@ " "$root/etc/fstab" || no "fstab does not mount the btrfs root $ROOT_UUID"
	grep -q "^UUID=$ESP_UUID /boot vfat " "$root/etc/fstab" || no "fstab does not mount the ESP $ESP_UUID at /boot"
	[[ ! -e "$root/etc/crypttab.initramfs" ]] || no "the root is encrypted (the Mac image ships plain; the first boot encrypts)"
	# Asahi's own first boot is masked (it rewrites fstab for /boot/efi and runs update-grub); ours is on
	[[ "$(readlink "$root/etc/systemd/system/first-boot.service" 2>/dev/null)" == /dev/null ]] || no "Asahi's first-boot.service is not masked"
	[[ -L "$root/etc/systemd/system/multi-user.target.wants/bxos-mac-first-boot.service" ]] || no "bxos-mac-first-boot.service is not enabled"
	(( bad == 0 )) || return 1
	echo "check: the release checks passed (linux-asahi $(pkg_version linux-asahi), m1n1 $(pkg_version m1n1))"
}

pack() {
	local esp=$1 rootimg=$2 out=$3 zip vol bytes stage
	[[ -d "$esp" && -s "$rootimg" ]] || { echo "pack: ESP must be a folder and ROOTIMG a file" >&2; return 2; }
	[[ "${IMAGE:-}" =~ ^[0-9]+\.[0-9]+\.[0-9]+(-snapshot)?$ ]] || { echo "pack: IMAGE must look like 1.0.0 or 1.0.0-snapshot" >&2; return 2; }
	[[ "${CHANNEL:-}" =~ ^(beta|stable)$ ]] || { echo "pack: CHANNEL must be beta or stable" >&2; return 2; }
	[[ "${ESP_UUID:-}" =~ ^[0-9A-Fa-f]{4}-[0-9A-Fa-f]{4}$ ]] || { echo "pack: ESP_UUID must be a FAT serial like 1A2B-3C4D" >&2; return 2; }
	[[ -s "${PACKAGES:-}" ]] || { echo "pack: PACKAGES is needed" >&2; return 2; }
	[[ -z "${COMMIT:-}" || "$COMMIT" =~ ^[0-9a-f]{7,40}$ ]] || { echo "pack: COMMIT must be a git commit id" >&2; return 2; }
	[[ -n "$(pkg_version linux-asahi)" && -n "$(pkg_version m1n1)" ]] || { echo "pack: PACKAGES has no linux-asahi or m1n1" >&2; return 2; }
	mkdir -p "$out"
	zip="bxos-mac-$CHANNEL-$IMAGE.zip"
	# Asahi's installer formats the ESP with this serial (volume_id), so fstab finds it on the Mac
	vol="0x$(tr -d '-' <<<"$ESP_UUID" | tr 'A-F' 'a-f')"
	bytes=$(stat -c %s "$rootimg")
	# the zip: esp/ (a tree) and root.img, at its top level
	stage=$(mktemp -d)
	trap 'rm -rf "$stage"' RETURN
	cp -r "$esp" "$stage/esp"; ln "$rootimg" "$stage/root.img" 2>/dev/null || cp "$rootimg" "$stage/root.img"
	rm -f "$out/$zip"
	(cd "$stage" && find esp root.img -print | LC_ALL=C sort | zip -q -X -@ "$out/$zip")
	jq -n --arg package "$zip" --arg vol "$vol" --arg esp "${ESP_BYTES}B" --arg root "${bytes}B" '{
		os_list: [{
			name: "BxOS", default_os_name: "BxOS", boot_object: "m1n1.bin", next_object: "m1n1/boot.bin", package: $package, icon: "bxos.icns",
			partitions: [
				{ name: "EFI", type: "EFI", format: "fat", size: $esp, volume_id: $vol, copy_firmware: true, copy_installer_data: true, source: "esp" },
				{ name: "Root", type: "Linux", size: $root, expand: true, image: "root.img" }
			]
		}]
	}' > "$out/installer_data.json"
	LC_ALL=C sort "$PACKAGES" > "$out/PACKAGES"
	{
		echo "version=$IMAGE"; echo "channel=$CHANNEL"; echo "commit=${COMMIT:-}"; echo "built=${BUILT:-}"
		echo "kernel=$(pkg_version linux-asahi)"; echo "m1n1=$(pkg_version m1n1)"
	} > "$out/BUILD"
	{
		(cd "$out" && sha256sum "$zip")
		(cd "$stage" && find esp root.img -type f -print0 | LC_ALL=C sort -z | xargs -0 sha256sum)
	} > "$out/IMAGE"
	echo "pack: $out/$zip ($(du -h "$out/$zip" | cut -f1)), root.img $((bytes / 1048576)) MiB, ESP volume_id $vol"
}

case "${1:-}" in
	check) [[ $# -eq 3 ]] || usage; check "$2" "$3" ;;
	pack) [[ $# -eq 4 ]] || usage; pack "$2" "$3" "$4" ;;
	*) usage ;;
esac
