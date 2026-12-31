#!/usr/bin/env bash
# The Mac image's package step (try/factory/mac-package.sh, COMMAND-CONTRACT 13.98) on a fake finished system: the release checks pass,
# then each one fails on its own; the package (zip, installer_data.json, IMAGE, PACKAGES, BUILD); and the Mac first boot script
# (packaging/bxos-full-os/bxos-mac-first-boot) with stand-in commands. Usage: mac-package-test.sh [binary] (the binary is not used)
. "$(dirname "$0")/lib/harness.sh"
pk="$root/try/factory/mac-package.sh"
bash -n "$pk" || fail 'syntax'
RU=725346d2-f127-47bc-b464-9dd46155e8d6; EU=1A2B-3C4D

# a finished Mac system: ROOT and its ESP, as the factory leaves them
make_system() {
	local r=$1 e=$2 d
	rm -rf "$r" "$e"; mkdir -p "$r/etc/systemd/system/multi-user.target.wants" "$r/usr/share/limine" "$r/etc/ssh" "$e/EFI/BOOT" "$e/m1n1"
	for d in linux-asahi:7.3.9.asahi1-3 m1n1:2.0.1-1 uboot-asahi:2026.07.asahi2-1 limine:12.12.0-1; do
		mkdir -p "$r/var/lib/pacman/local/${d%%:*}-${d#*:}"
		printf '%%NAME%%\n%s\n\n%%VERSION%%\n%s\n' "${d%%:*}" "${d#*:}" > "$r/var/lib/pacman/local/${d%%:*}-${d#*:}/desc"
	done
	echo loader > "$r/usr/share/limine/BOOTAA64.EFI"; cp "$r/usr/share/limine/BOOTAA64.EFI" "$e/EFI/BOOT/BOOTAA64.EFI"
	echo kernel > "$e/vmlinuz-linux-asahi"; echo initramfs > "$e/initramfs-linux-asahi.img"; echo m1n1 > "$e/m1n1/boot.bin"
	cat > "$e/limine.conf" <<-C
	timeout: 3
	default_entry: 2

	/+BxOS
	    //Linux
	    protocol: linux
	    path: boot():/vmlinuz-linux-asahi
	    cmdline: root=UUID=$RU rootflags=subvol=@ rw quiet splash
	    module_path: boot():/initramfs-linux-asahi.img

	    //Snapshots
	C
	printf 'root:x:0:0::/root:/bin/bash\n' > "$r/etc/passwd"; printf 'root:!*:20000::::::\n' > "$r/etc/shadow"; : > "$r/etc/machine-id"
	printf 'UUID=%s / btrfs rw,noatime,compress=zstd,subvol=/@ 0 0\nUUID=%s /boot vfat rw,relatime,fmask=0077,dmask=0077 0 2\n' "$RU" "$EU" > "$r/etc/fstab"
	ln -s /dev/null "$r/etc/systemd/system/first-boot.service"
	ln -s /usr/lib/systemd/system/bxos-mac-first-boot.service "$r/etc/systemd/system/multi-user.target.wants/bxos-mac-first-boot.service"
	printf 'limine 12.12.0-1 extra\nlinux-asahi 7.3.9.asahi1-3 asahi-alarm\nm1n1 2.0.1-1 asahi-alarm\nuboot-asahi 2026.07.asahi2-1 asahi-alarm\nbxos-full-os 1.1.0_snapshot-1 local\n' > "$tmp/PACKAGES"
}
R="$tmp/root"; E="$tmp/esp"
chk() { ROOT_UUID=$RU ESP_UUID=$EU PACKAGES="$tmp/PACKAGES" bash "$pk" check "$R" "$E" 2>&1; }
make_system "$R" "$E"
out=$(chk) || fail "a good system passes the release checks: $out"
[[ "$out" == *"linux-asahi 7.3.9.asahi1-3, m1n1 2.0.1-1"* ]] || fail "the check names the kernel and m1n1: $out"

# each problem alone fails the check, with its own line: "what to break" "the line it prints"
while IFS='|' read -r what line; do
	[[ -n "$what" ]] || continue
	make_system "$R" "$E"
	eval "$what"
	out=$(chk) && fail "the check passed with: $what"
	[[ "$out" == *"FAIL $line"* ]] || fail "the check says '$line' for: $what (got: $out)"
done <<'T'
echo other > "$E/EFI/BOOT/BOOTAA64.EFI"|EFI/BOOT/BOOTAA64.EFI is not the limine package's loader
rm "$E/vmlinuz-linux-asahi"|no vmlinuz-linux-asahi on the ESP
rm "$E/initramfs-linux-asahi.img"|no initramfs-linux-asahi.img on the ESP
rm "$E/m1n1/boot.bin"|no m1n1/boot.bin on the ESP
sed -i 's/vmlinuz-linux-asahi/Image/' "$E/limine.conf"|limine.conf does not boot vmlinuz-linux-asahi
sed -i 's/rw quiet/rw quiet console=ttyS0/' "$E/limine.conf"|limine.conf has the VM serial console
echo '    dtb_path: boot():/apple.dtb' >> "$E/limine.conf"|limine.conf sets dtb_path
sed -i "s/$RU/00000000-0000-0000-0000-000000000000/" "$E/limine.conf"|limine.conf does not name the root
rm "$E/limine.conf"|no limine.conf on the ESP
mkdir -p "$R/var/lib/pacman/local/grub-2:2.16-3"; printf '%%NAME%%\ngrub\n\n%%VERSION%%\n2:2.16-3\n' > "$R/var/lib/pacman/local/grub-2:2.16-3/desc"|grub is installed
mkdir -p "$E/EFI/arch"; echo x > "$E/EFI/arch/grubaa64.efi"|a GRUB loader is on the ESP
echo 'grub 2:2.16-3 asahi-alarm' >> "$tmp/PACKAGES"|PACKAGES lists grub
rm -r "$R/var/lib/pacman/local/m1n1-2.0.1-1"|m1n1 is not installed
sed -i 's/^linux-asahi .*/linux-asahi 7.3.8.asahi1-1 asahi-alarm/' "$tmp/PACKAGES"|PACKAGES says linux-asahi 7.3.8.asahi1-1, pacman has 7.3.9.asahi1-3
echo 'bxos-build:x:1000:1000::/home/bxos-build:/bin/bash' >> "$R/etc/passwd"|the build user is in /etc/passwd
mkdir -p "$R/etc/sudoers.d"; : > "$R/etc/sudoers.d/90-bxos-build"|the build user's home or sudo rule is left
mkdir -p "$R/etc/ca-certificates/trust-source/anchors"; : > "$R/etc/ca-certificates/trust-source/anchors/build-proxy.crt"|the build proxy CA is left
mkdir -p "$R/var/tmp/bxos-src"|the build sources are left in /var/tmp
printf 'root::20000::::::\n' > "$R/etc/shadow"|root has a password or none at all
printf 'root:$6$salt$hash:20000::::::\n' > "$R/etc/shadow"|root has a password or none at all
: > "$R/etc/ssh/ssh_host_ed25519_key"|SSH host keys are left
echo 0123456789abcdef > "$R/etc/machine-id"|the machine ID is set
mkdir -p "$R/etc/pacman.d/gnupg"|the pacman keyring is left
sed -i '/ \/ btrfs/d' "$R/etc/fstab"|fstab does not mount the btrfs root
sed -i "s/^UUID=$EU/UUID=FFFF-0000/" "$R/etc/fstab"|fstab does not mount the ESP 1A2B-3C4D at /boot
: > "$R/etc/crypttab.initramfs"|the root is encrypted
rm "$R/etc/systemd/system/first-boot.service"|Asahi's first-boot.service is not masked
rm "$R/etc/systemd/system/multi-user.target.wants/bxos-mac-first-boot.service"|bxos-mac-first-boot.service is not enabled
T
# the check needs its inputs
make_system "$R" "$E"
(PACKAGES="$tmp/PACKAGES" bash "$pk" check "$R" "$E") >/dev/null 2>&1 && fail 'the check needs ROOT_UUID and ESP_UUID'
rc=0; bash "$pk" >/dev/null 2>&1 || rc=$?; [[ $rc == 2 ]] || fail "no command is a usage error (exit 2, not $rc)"

# the package
head -c 3145728 /dev/urandom > "$tmp/root.img"
pack() { IMAGE=1.1.0-snapshot CHANNEL=beta ESP_UUID=$EU PACKAGES="$tmp/PACKAGES" COMMIT=abc1234 BUILT=2026-12-31T10:00:00Z bash "$pk" pack "$E" "$tmp/root.img" "$tmp/out" 2>&1; }
out=$(pack) || fail "pack failed: $out"
z="$tmp/out/bxos-mac-beta-1.1.0-snapshot.zip"
[[ -s "$z" ]] || fail "no zip: $(ls "$tmp/out")"
list=$(unzip -Z1 "$z" | LC_ALL=C sort | tr '\n' ' ')
[[ "$list" == *"esp/EFI/BOOT/BOOTAA64.EFI "* && "$list" == *"esp/m1n1/boot.bin "* && "$list" == *"esp/vmlinuz-linux-asahi "* && "$list" == *"root.img "* ]] || fail "the zip holds esp/ and root.img at its top: $list"
unzip -p "$z" root.img | cmp -s - "$tmp/root.img" || fail 'root.img in the zip is the image'
d="$tmp/out/installer_data.json"
jq -e --arg b "$(stat -c %s "$tmp/root.img")B" '.os_list | length == 1 and (.[0] | .name == "BxOS" and .default_os_name == "BxOS" and .boot_object == "m1n1.bin" and .next_object == "m1n1/boot.bin" and .package == "bxos-mac-beta-1.1.0-snapshot.zip" and .icon == "bxos.icns" and (has("supported_fw") | not)
	and .partitions[0] == { name: "EFI", type: "EFI", format: "fat", size: "4294967296B", volume_id: "0x1a2b3c4d", copy_firmware: true, copy_installer_data: true, source: "esp" }
	and .partitions[1] == { name: "Root", type: "Linux", size: $b, expand: true, image: "root.img" })' "$d" >/dev/null || fail "installer_data.json: $(cat "$d")"
[[ "$(cat "$tmp/out/BUILD")" == $'version=1.1.0-snapshot\nchannel=beta\ncommit=abc1234\nbuilt=2026-12-31T10:00:00Z\nkernel=7.3.9.asahi1-3\nm1n1=2.0.1-1' ]] || fail "BUILD: $(cat "$tmp/out/BUILD")"
cmp -s "$tmp/out/PACKAGES" <(LC_ALL=C sort "$tmp/PACKAGES") || fail 'PACKAGES is the sorted list'
grep -q "^$(sha256sum "$z" | cut -d' ' -f1)  bxos-mac-beta-1.1.0-snapshot.zip$" "$tmp/out/IMAGE" || fail "IMAGE has the zip's sha256: $(cat "$tmp/out/IMAGE")"
grep -q "^$(sha256sum "$tmp/root.img" | cut -d' ' -f1)  root.img$" "$tmp/out/IMAGE" || fail 'IMAGE has root.img'
grep -q "^$(sha256sum "$E/m1n1/boot.bin" | cut -d' ' -f1)  esp/m1n1/boot.bin$" "$tmp/out/IMAGE" || fail 'IMAGE has every ESP file'
[[ "$(wc -l < "$tmp/out/IMAGE")" == $(( 2 + $(find "$E" -type f | wc -l) )) ]] || fail "IMAGE: one line per file: $(cat "$tmp/out/IMAGE")"
# a stable package and bad inputs
out=$(IMAGE=1.1.0 CHANNEL=stable ESP_UUID=$EU PACKAGES="$tmp/PACKAGES" bash "$pk" pack "$E" "$tmp/root.img" "$tmp/out2" 2>&1) || fail "a stable package: $out"
[[ -s "$tmp/out2/bxos-mac-stable-1.1.0.zip" ]] && grep -qx 'commit=' "$tmp/out2/BUILD" || fail 'the stable zip, with an empty commit'
for bad in "IMAGE=latest" "CHANNEL=nightly" "ESP_UUID=1A2B3C4D" "COMMIT=xyz"; do
	(IMAGE=1.1.0 CHANNEL=stable ESP_UUID=$EU PACKAGES="$tmp/PACKAGES"; export IMAGE CHANNEL ESP_UUID PACKAGES; export "${bad?}"; bash "$pk" pack "$E" "$tmp/root.img" "$tmp/out3") >/dev/null 2>&1 && fail "pack refuses $bad"
done
grep -v '^m1n1 ' "$tmp/PACKAGES" > "$tmp/nom1n1"
(IMAGE=1.1.0 CHANNEL=stable ESP_UUID=$EU PACKAGES="$tmp/nom1n1" bash "$pk" pack "$E" "$tmp/root.img" "$tmp/out3") >/dev/null 2>&1 && fail 'pack needs m1n1 in PACKAGES'

# the Mac first boot: grows the root to the partition less 32 MiB, never shrinks it, makes the keyring once, then is done
fb="$root/packaging/bxos-full-os/bxos-mac-first-boot"
bash -n "$fb" || fail 'first boot syntax'
mkdir -p "$tmp/fbin"
printf '#!/bin/bash\necho "/dev/nvme0n1p5[/@]"\n' > "$tmp/fbin/findmnt"
printf '#!/bin/bash\n[[ "$2" == /dev/nvme0n1p5 ]] && echo "$PART"\n' > "$tmp/fbin/blockdev"
printf '#!/bin/bash\nif [[ "$1 $2" == "filesystem usage" ]]; then printf "Overall:\\n    Device size:\\t\\t%%s\\n" "$HAVE"; else echo "btrfs $*" >> "$LOG"; fi\n' > "$tmp/fbin/btrfs"
printf '#!/bin/bash\necho "pacman-key $*" >> "$LOG"\n' > "$tmp/fbin/pacman-key"
chmod +x "$tmp/fbin"/*
fbrun() { env PATH="$tmp/fbin:$PATH" LOG="$tmp/fb.log" BXOS_MAC_STATE="$tmp/state" BXOS_MAC_GNUPG="$tmp/gnupg" PART="$1" HAVE="$2" bash "$fb"; }
: > "$tmp/fb.log"
out=$(fbrun 107374182400 3221225472) || fail "first boot failed: $out"
grep -qx "btrfs filesystem resize 1:$(( (107374182400 - 33554432) / 4096 * 4096 )) /" "$tmp/fb.log" || fail "the root grows to the partition less 32 MiB: $(cat "$tmp/fb.log")"
grep -qx "pacman-key --gpgdir $tmp/gnupg --init" "$tmp/fb.log" && grep -qx "pacman-key --gpgdir $tmp/gnupg --populate" "$tmp/fb.log" || fail "the keyring is made: $(cat "$tmp/fb.log")"
[[ -s "$tmp/state/mac-first-boot.done" ]] || fail 'the done file is written'
: > "$tmp/fb.log"; out=$(fbrun 107374182400 3221225472)
[[ "$out" == *"already done"* && ! -s "$tmp/fb.log" ]] || fail "a second run does nothing: $out $(cat "$tmp/fb.log")"
rm -rf "$tmp/state"; mkdir -p "$tmp/gnupg"; : > "$tmp/fb.log"
out=$(fbrun 107374182400 107340627968) || fail "first boot on a grown root failed: $out"
[[ ! -s "$tmp/fb.log" && "$out" == *"already uses the partition"* ]] || fail "a grown root and a keyring are left alone: $out $(cat "$tmp/fb.log")"
rm -rf "$tmp/state"; out=$(fbrun "" 1 2>&1) && fail "first boot without sizes passes: $out"
echo 'mac package tests passed'
