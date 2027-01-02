#!/usr/bin/env bash
# The Try image factory's settings (try/factory/build-image.sh, FACTORY_LIB=1): TARGET=image stays the default with the Try edition's
# choices, TARGET=disk needs two different block devices, EDITION=iso runs the full init with no size budget, and bad values are refused.
# Usage: factory-target-test.sh [binary] (the binary is not used; the harness asks for one)
. "$(dirname "$0")/lib/harness.sh"
load() { (FACTORY_LIB=1 SRC="$root" OUT="$tmp"; . "$root/try/factory/build-image.sh"; "$@"); }
# the fake block devices: only the paths listed in BLOCKS are block devices
blocks() { (FACTORY_LIB=1 SRC="$root" OUT="$tmp"; . "$root/try/factory/build-image.sh"; is_block() { [[ " $BLOCKS " == *" $1 "* ]]; }; "$@"); }
ok() { "$@" >/dev/null 2>&1 || fail "expected to pass: $*"; }
no() { "$@" >/dev/null 2>&1 && fail "expected to be refused: $*"; return 0; }

[[ "$(load init_command)" == "bxos init --defaults --edition=try --yes" ]] || fail 'the default edition is try'
[[ "$(load default_budget)" == 6.5 ]] || fail 'a Try image keeps the 6.5 GB budget'
[[ "$(load target_name)" == "$tmp/bxos-try-$(uname -m).img" ]] || fail "the default target is the image file: $(load target_name)"
ok load check_inputs
# the installer passes an OUT that does not exist yet (/var/log/bxos-installer on the live ISO); the factory creates it
(FACTORY_LIB=1 SRC="$root" OUT="$tmp/logs/new"; . "$root/try/factory/build-image.sh"; check_inputs) >/dev/null 2>&1 || fail 'check_inputs with a new OUT failed'
[[ -d "$tmp/logs/new" ]] || fail 'check_inputs creates OUT'
[[ "$(EDITION=iso load init_command)" == "bxos init --defaults --yes" ]] || fail 'the iso edition runs the full init'
[[ "$(EDITION=iso load default_budget)" == 0 ]] || fail 'the iso edition has no size budget'
no env EDITION=server bash -c "$(declare -f load); root=$root tmp=$tmp; load check_inputs"
# keep_camera_module (a Try image): the DKMS module is copied out, the headers and v4l2loopback-dkms are removed, the module goes back
# in the kernel's extra/ folder and depmod runs; chroot_run is stubbed (it logs, and the fake pacman remove deletes the DKMS module)
cam="$tmp/cam"; mkdir -p "$cam/usr/lib/modules/6.18.1-arch1-1/updates/dkms" "$cam/var/tmp"; echo module > "$cam/usr/lib/modules/6.18.1-arch1-1/updates/dkms/v4l2loopback.ko.zst"
(FACTORY_LIB=1 SRC="$root" OUT="$tmp" . "$root/try/factory/build-image.sh"; mnt=$cam
	chroot_run() { echo "$*" >> "$tmp/cam.log"; case "$1 $2" in "pacman -Q") [[ "$3" != linux-aarch64-headers ]] ;; "pacman -Rns") rm -rf "$mnt/usr/lib/modules/6.18.1-arch1-1/updates" ;; esac; }
	keep_camera_module >/dev/null) || fail 'keep_camera_module failed'
grep -qx 'pacman -Rns --noconfirm v4l2loopback-dkms linux-headers' "$tmp/cam.log" || fail "the headers and dkms are removed: $(cat "$tmp/cam.log")"
grep -qx 'depmod -a 6.18.1-arch1-1' "$tmp/cam.log" || fail "depmod runs for the kernel: $(cat "$tmp/cam.log")"
[[ "$(cat "$cam/usr/lib/modules/6.18.1-arch1-1/extra/v4l2loopback.ko.zst" 2>/dev/null)" == module && ! -e "$cam/var/tmp/v4l2loopback.keep" ]] || fail 'the camera module is kept in extra/'
# no module built (no camera support): nothing is removed
cam2="$tmp/cam2"; mkdir -p "$cam2/usr/lib/modules"; : > "$tmp/cam2.log"
(FACTORY_LIB=1 SRC="$root" OUT="$tmp" . "$root/try/factory/build-image.sh"; mnt=$cam2; chroot_run() { echo "$*" >> "$tmp/cam2.log"; }; keep_camera_module >/dev/null) || fail 'keep_camera_module without a module failed'
[[ ! -s "$tmp/cam2.log" ]] || fail "nothing is removed without a module: $(cat "$tmp/cam2.log")"
# drop_debugger (a Try image): gdb goes when pacman lets it (nothing depends on it), and stays when pacman refuses
: > "$tmp/gdb.log"
out=$(FACTORY_LIB=1 SRC="$root" OUT="$tmp" . "$root/try/factory/build-image.sh"; chroot_run() { echo "$*" >> "$tmp/gdb.log"; }; drop_debugger) || fail 'drop_debugger failed'
grep -qx 'pacman -Rns --noconfirm gdb gdb-common' "$tmp/gdb.log" && [[ "$out" == *"removed gdb gdb-common"* ]] || fail "gdb is removed: $out $(cat "$tmp/gdb.log")"
out=$(FACTORY_LIB=1 SRC="$root" OUT="$tmp" . "$root/try/factory/build-image.sh"; chroot_run() { [[ "$2" != -Rns ]]; }; drop_debugger) || fail 'drop_debugger failed when gdb is needed'
[[ "$out" == *"kept gdb gdb-common"* ]] || fail "gdb stays when another package needs it: $out"
out=$(FACTORY_LIB=1 SRC="$root" OUT="$tmp" . "$root/try/factory/build-image.sh"; chroot_run() { [[ "$1 $2" != "pacman -Q" ]]; }; drop_debugger) || fail 'drop_debugger failed without gdb'
[[ -z "$out" ]] || fail "nothing happens without gdb: $out"
# the template home leaves out the BoxLang version manager's download cache
grep -q -- '--exclude=.bvm/cache/' "$root/try/factory/build-image.sh" || fail 'the skel copy leaves out ~/.bvm/cache'
# the Rust toolchain is left for first use: install.sh and init run with the edition and without rustup's auto-install
grep -q 'BXOS_EDITION="$EDITION" RUSTUP_AUTO_INSTALL=0' "$root/try/factory/build-image.sh" || fail 'as_build passes the edition and turns off the rustup auto-install'
export BLOCKS="/dev/vdb1 /dev/mapper/bxos-root"
ok env TARGET=disk ESP_DEV=/dev/vdb1 ROOT_DEV=/dev/mapper/bxos-root EDITION=iso bash -c "$(declare -f blocks); root=$root tmp=$tmp; blocks check_inputs"
[[ "$(TARGET=disk ESP_DEV=/dev/vdb1 ROOT_DEV=/dev/mapper/bxos-root blocks target_name)" == "/dev/mapper/bxos-root (boot /dev/vdb1)" ]] || fail 'a disk target names its partitions'
for bad in "TARGET=disk" "TARGET=disk ESP_DEV=/dev/vdb1" "TARGET=disk ESP_DEV=/dev/vdb1 ROOT_DEV=/dev/vdb1" "TARGET=disk ESP_DEV=/dev/vdb1 ROOT_DEV=/dev/vdb9" \
	"TARGET=disk ESP_DEV=/dev/vdb1 ROOT_DEV=/dev/mapper/bxos-root ESP_FORMAT=2" "ESP_DEV=/dev/vdb1" "TARGET=cloud" "EXTRA_PKGS=a;reboot" 'KERNEL_OPTIONS=$(id)'; do
	no env $bad bash -c "$(declare -f blocks); root=$root tmp=$tmp; blocks check_inputs"
done
ok env EXTRA_PKGS="intel-ucode vulkan-intel" KERNEL_OPTIONS="intel_iommu=on iommu=pt pm_async=off" bash -c "$(declare -f load); root=$root tmp=$tmp; load check_inputs"
# an encrypted root: LUKS_DEV is the partition, ROOT_DEV the opened mapper; the crypttab line names it and carries the options
export BLOCKS="/dev/vdb1 /dev/vdb2 /dev/mapper/bxos-root"
ok env TARGET=disk ESP_DEV=/dev/vdb1 ROOT_DEV=/dev/mapper/bxos-root LUKS_DEV=/dev/vdb2 LUKS_OPTIONS=tpm2-device=auto,discard KEYMAP=es bash -c "$(declare -f blocks); root=$root tmp=$tmp; blocks check_inputs"
[[ "$(ROOT_DEV=/dev/mapper/bxos-root blocks crypttab_line 1234-abcd)" == "bxos-root UUID=1234-abcd none discard" ]] || fail "crypttab line: $(ROOT_DEV=/dev/mapper/bxos-root blocks crypttab_line 1234-abcd)"
[[ "$(ROOT_DEV=/dev/mapper/bxos-root LUKS_OPTIONS=tpm2-device=auto,discard blocks crypttab_line u)" == "bxos-root UUID=u none tpm2-device=auto,discard" ]] || fail 'crypttab line with the TPM'
hooks=$(FACTORY_LIB=1 SRC="$root" OUT="$tmp" . "$root/try/factory/build-image.sh"; echo "$LUKS_HOOKS")
[[ "$hooks" == *"sd-vconsole block sd-encrypt filesystems"* ]] || fail "the encrypted hooks ask with the console keyboard, then open the disk: $hooks"
for bad in "LUKS_DEV=/dev/vdb2" "TARGET=disk ESP_DEV=/dev/vdb1 ROOT_DEV=/dev/vdb2 LUKS_DEV=/dev/vdb2" "TARGET=disk ESP_DEV=/dev/vdb1 ROOT_DEV=/dev/mapper/bxos-root LUKS_DEV=/dev/vdb9" \
	"TARGET=disk ESP_DEV=/dev/vdb1 ROOT_DEV=/dev/mapper/bxos-root LUKS_DEV=/dev/vdb1" "TARGET=disk ESP_DEV=/dev/vdb1 ROOT_DEV=/dev/mapper/bxos-root LUKS_DEV=/dev/vdb2 LUKS_OPTIONS=a;b" "KEYMAP=es;id"; do
	no env $bad bash -c "$(declare -f blocks); root=$root tmp=$tmp; blocks check_inputs"
done
# boot_crypto writes the keyboard, the crypttab line and the hooks into a fake mounted system
fake="$tmp/m"; mkdir -p "$fake/etc"; printf 'MODULES=()\nHOOKS=(base udev autodetect modconf block filesystems fsck)\n' > "$fake/etc/mkinitcpio.conf"
(FACTORY_LIB=1 SRC="$root" OUT="$tmp" . "$root/try/factory/build-image.sh"; mnt=$fake; blkid() { echo 1234-abcd; }; TARGET=disk ROOT_DEV=/dev/mapper/bxos-root LUKS_DEV=/dev/vdb2 KEYMAP=es; boot_crypto >/dev/null) || fail 'boot_crypto failed'
[[ "$(cat "$fake/etc/vconsole.conf")" == "KEYMAP=es" ]] || fail 'the console keyboard is written'
[[ "$(cat "$fake/etc/crypttab.initramfs")" == "bxos-root UUID=1234-abcd none discard" ]] || fail 'crypttab.initramfs is written'
grep -q '^HOOKS=(base systemd autodetect microcode modconf kms keyboard sd-vconsole block sd-encrypt filesystems fsck)$' "$fake/etc/mkinitcpio.conf" || fail "the hooks: $(grep HOOKS "$fake/etc/mkinitcpio.conf")"
# no LUKS_DEV: only the keyboard, the hooks stay as they were
fake2="$tmp/m2"; mkdir -p "$fake2/etc"; printf 'HOOKS=(base udev block filesystems)\n' > "$fake2/etc/mkinitcpio.conf"
(FACTORY_LIB=1 SRC="$root" OUT="$tmp" . "$root/try/factory/build-image.sh"; mnt=$fake2; KEYMAP=us; boot_crypto >/dev/null) || fail 'boot_crypto without LUKS failed'
[[ ! -e "$fake2/etc/crypttab.initramfs" ]] && grep -q '^HOOKS=(base udev block filesystems)$' "$fake2/etc/mkinitcpio.conf" || fail 'an unencrypted root keeps its hooks'
# a write that fails stops boot_crypto (it runs as `boot_crypto || return 1`, where set -e does not apply)
fake3="$tmp/m3"; mkdir -p "$fake3"
(FACTORY_LIB=1 SRC="$root" OUT="$tmp" . "$root/try/factory/build-image.sh"; mnt=$fake3; KEYMAP=es; boot_crypto) >/dev/null 2>&1 && fail 'boot_crypto fails when vconsole.conf cannot be written (no /etc)'
mkdir -p "$fake3/etc"
(FACTORY_LIB=1 SRC="$root" OUT="$tmp" . "$root/try/factory/build-image.sh"; mnt=$fake3; blkid() { echo u; }; TARGET=disk ROOT_DEV=/dev/mapper/bxos-root LUKS_DEV=/dev/vdb2; chmod() { return 1; }; boot_crypto) >/dev/null 2>&1 && fail 'boot_crypto fails when crypttab.initramfs cannot be made root-only'
# the firmware boot entry and the other systems' boot menu entries (TARGET=disk only)
W=1a2b3c4d-0000-4000-8000-00000000aaaa
export BLOCKS="/dev/vdb /dev/vdb4 /dev/vdb5"
ok env TARGET=disk ESP_DEV=/dev/vdb4 ROOT_DEV=/dev/vdb5 EFI_DISK=/dev/vdb EFI_PART=4 "CHAIN_ENTRIES=Windows=$W:/EFI/Microsoft/Boot/bootmgfw.efi;Ubuntu=$W:/EFI/ubuntu/shimx64.efi" bash -c "$(declare -f blocks); root=$root tmp=$tmp; blocks check_inputs"
for bad in "EFI_DISK=/dev/vdb EFI_PART=4" "CHAIN_ENTRIES=Windows=$W:/EFI/x.efi" "TARGET=disk ESP_DEV=/dev/vdb4 ROOT_DEV=/dev/vdb5 EFI_DISK=/dev/vdb9 EFI_PART=4" \
	"TARGET=disk ESP_DEV=/dev/vdb4 ROOT_DEV=/dev/vdb5 EFI_DISK=/dev/vdb EFI_PART=x" "TARGET=disk ESP_DEV=/dev/vdb4 ROOT_DEV=/dev/vdb5 CHAIN_ENTRIES=Win=nope:/EFI/x.efi" \
	"TARGET=disk ESP_DEV=/dev/vdb4 ROOT_DEV=/dev/vdb5 CHAIN_ENTRIES=Win=$W:/EFI/x.efi;\$(id)"; do
	no env $bad bash -c "$(declare -f blocks); root=$root tmp=$tmp; blocks check_inputs"
done
[[ "$(load boot_look)" == "timeout: 3" ]] || fail 'an image keeps its short visible menu'
[[ "$(TARGET=disk load boot_look)" == $'timeout: 2\nquiet: yes' ]] || fail "a disk install with no other system hides the menu: $(TARGET=disk load boot_look)"
[[ "$(TARGET=disk CHAIN_ENTRIES=x load boot_look)" == "timeout: 5" ]] || fail 'with another system the menu shows for 5 seconds'
want=$(printf '\n/Windows\n    protocol: efi\n    path: guid(%s):/EFI/Microsoft/Boot/bootmgfw.efi\n\n/Ubuntu\n    protocol: efi\n    path: guid(%s):/EFI/ubuntu/shimx64.efi' "$W" "$W")
[[ "$(CHAIN_ENTRIES="Windows=$W:/EFI/Microsoft/Boot/bootmgfw.efi;Ubuntu=$W:/EFI/ubuntu/shimx64.efi" load chain_entries)" == "$want" ]] || fail "chain entries: $(CHAIN_ENTRIES="Windows=$W:/EFI/Microsoft/Boot/bootmgfw.efi;Ubuntu=$W:/EFI/ubuntu/shimx64.efi" load chain_entries)"
# limine.conf: the hidden menu, BxOS's entries, then Windows after them (default_entry 2 still names BxOS's kernel)
fake4="$tmp/m4"; mkdir -p "$fake4/boot"
(FACTORY_LIB=1 SRC="$root" OUT="$tmp" . "$root/try/factory/build-image.sh"; mnt=$fake4; P2=/dev/vdb5; blkid() { echo rootuuid; }; TARGET=disk CHAIN_ENTRIES="Windows=$W:/EFI/Microsoft/Boot/bootmgfw.efi"; limine_conf) || fail 'limine_conf failed'
conf=$(cat "$fake4/boot/limine.conf")
[[ "$conf" == "timeout: 5"$'\n'"default_entry: 2"* && "$conf" == *"root=UUID=rootuuid "* && "$conf" == *"//Snapshots"*"/Windows"*"path: guid($W):/EFI/Microsoft/Boot/bootmgfw.efi" ]] || fail "limine.conf with Windows: $conf"
(FACTORY_LIB=1 SRC="$root" OUT="$tmp" . "$root/try/factory/build-image.sh"; mnt=$fake4; P2=/dev/vdb5; blkid() { echo rootuuid; }; TARGET=disk; limine_conf) || fail 'limine_conf failed'
[[ "$(head -3 "$fake4/boot/limine.conf")" == $'timeout: 2\nquiet: yes\ndefault_entry: 2' ]] || fail "limine.conf hidden: $(head -3 "$fake4/boot/limine.conf")"
# efi_entry: removes the old BxOS entry, then makes one for the ESP's loader; a failure stops finish
log="$tmp/efi.log"; : > "$log"
efistub() { efibootmgr() { echo "efibootmgr $*" >> "$log"; [[ $# -eq 0 ]] && printf 'BootCurrent: 0001\nBoot0000* Windows Boot Manager\tHD(1)\nBoot0003* BxOS\tHD(4)\nBoot0004  BxOS Tools\tHD(4)\nBoot0005  BxOS\tHD(4)\nBoot0006* BxOS Tools\tHD(4)\nBoot0007* BxOS\n'; return 0; }; }
(FACTORY_LIB=1 SRC="$root" OUT="$tmp" . "$root/try/factory/build-image.sh"; efistub; EFI_DISK=/dev/vdb EFI_PART=4; efi_entry >/dev/null) || fail 'efi_entry failed'
grep -qx 'efibootmgr -q -b 0003 -B' "$log" || fail "the old BxOS entry is removed: $(cat "$log")"
grep -q 'efibootmgr -q -b 0004' "$log" && fail 'an entry that only starts with BxOS is kept'
grep -qx 'efibootmgr -q -b 0005 -B' "$log" || fail "an inactive BxOS entry is removed too: $(cat "$log")"
grep -q 'efibootmgr -q -b 0006' "$log" && fail 'an active entry named BxOS Tools is kept'
grep -qx 'efibootmgr -q -b 0007 -B' "$log" || fail "a BxOS entry printed without its path (older efibootmgr) is removed: $(cat "$log")"
grep -qxF 'efibootmgr -q --create --disk /dev/vdb --part 4 --label BxOS --loader \EFI\BOOT\BOOTX64.EFI' "$log" || [[ "$(uname -m)" != x86_64 ]] || fail "the new entry: $(cat "$log")"
(FACTORY_LIB=1 SRC="$root" OUT="$tmp" . "$root/try/factory/build-image.sh"; efibootmgr() { return 1; }; EFI_DISK=/dev/vdb EFI_PART=4; efi_entry) >/dev/null 2>&1 && fail 'efi_entry fails when the entry cannot be made'
(FACTORY_LIB=1 SRC="$root" OUT="$tmp" . "$root/try/factory/build-image.sh"; efibootmgr() { echo called; }; efi_entry) | grep -q called && fail 'no EFI_DISK, no firmware entry'
# A stalled mirror is tried again (5 runs at most, the archive can refuse connections for minutes); another failure is not; every pacman download in the factory goes through it.
cnt="$tmp/pac-count"
stall() { echo x >> "$cnt"; (( $(wc -l < "$cnt") <= STALLS )) && { echo "error: failed retrieving file 'a' : Operation too slow"; return 1; }; [[ "${OTHER:-0}" == 1 ]] && { echo 'error: conflicting files'; return 1; }; return 0; }
export -f stall; export cnt
: > "$cnt"; (FACTORY_LIB=1 SRC="$root" OUT="$tmp" . "$root/try/factory/build-image.sh"; PAC_RETRY_WAIT=0 STALLS=4 pac_retry stall) >/dev/null 2>&1 || fail 'four stalls then a good run passes'
[[ "$(wc -l < "$cnt")" == 5 ]] || fail "four stalls: 5 runs, not $(wc -l < "$cnt")"
: > "$cnt"; (FACTORY_LIB=1 SRC="$root" OUT="$tmp" . "$root/try/factory/build-image.sh"; PAC_RETRY_WAIT=0 STALLS=5 pac_retry stall) >/dev/null 2>&1 && fail 'five stalls fail'
[[ "$(wc -l < "$cnt")" == 5 ]] || fail "five stalls: 5 runs at most, not $(wc -l < "$cnt")"
: > "$cnt"; (FACTORY_LIB=1 SRC="$root" OUT="$tmp" . "$root/try/factory/build-image.sh"; PAC_RETRY_WAIT=0 STALLS=0 OTHER=1 pac_retry stall) >/dev/null 2>&1 && fail 'another failure fails'
[[ "$(wc -l < "$cnt")" == 1 ]] || fail "another failure is not tried again: $(wc -l < "$cnt") runs"
grep -nE 'pacman -S[yu]* ' "$root/try/factory/build-image.sh" | grep -v '^[0-9]*:[[:space:]]*#' | grep -v 'pac_retry' | grep -q . && fail "a pacman download without pac_retry: $(grep -nE 'pacman -S[yu]* ' "$root/try/factory/build-image.sh" | grep -v pac_retry | grep -v '^[0-9]*:[[:space:]]*#')"
# The Mac image (EDITION=mac, COMMAND-CONTRACT 13.98): aarch64 and TARGET=image only; Asahi Alarm's kernel and initramfs names, the full
# init, no budget, no VM serial console, 48G by default (sparse; the package phase shrinks the root), and the package phase after finish when no phases are named
mac() { (FACTORY_LIB=1 SRC="$root" OUT="$tmp" EDITION=mac FACTORY_ARCH=aarch64; . "$root/try/factory/build-image.sh"; "$@"); }
mac check_inputs >/dev/null 2>&1 || fail 'EDITION=mac on aarch64 is accepted'
[[ "$(mac init_command)" == "bxos init --defaults --yes" && "$(mac default_budget)" == 0 ]] || fail 'the Mac image runs the full init with no budget'
[[ "$(mac eval 'echo "$KERNEL $KERNEL_FILE $INITRAMFS_FILE $SIZE"')" == "linux-asahi vmlinuz-linux-asahi initramfs-linux-asahi.img 48G" ]] \
	|| fail "the Mac kernel, initramfs and size: $(mac eval 'echo "$KERNEL $KERNEL_FILE $INITRAMFS_FILE $SIZE"')"
[[ "$(mac console_options)" == "" ]] || fail 'the Mac image has no VM serial console'
# package_list works with no keyring: -Sl gets a pacman.conf copy with SigLevel = Never, outside /tmp and /run (arch-chroot mounts tmpfs
# there), and the copy is removed afterwards
mkdir -p "$tmp/plroot/etc" "$tmp/plroot/var/tmp"
printf '[options]\nSigLevel = Required DatabaseOptional\nLocalFileSigLevel = Optional\n[core]\n  SigLevel = Required\nInclude = /etc/pacman.d/mirrorlist\n' > "$tmp/plroot/etc/pacman.conf"
pl=$(mac eval 'mnt='"$tmp/plroot"'; chroot_run() { if [[ "$2" == --config ]]; then case "$3" in /tmp/*|/run/*) return 1;; esac; grep -c "^SigLevel = Never$" "$mnt$3" > "$mnt/never"; grep -q "^LocalFileSigLevel = Optional$" "$mnt$3" && echo "core zlib 1.3-1"; echo "asahi-alarm m1n1 2.0.1-1"; else printf "m1n1 2.0.1-1\nbxos-full-os 1.0-1\nzlib 1.3-1\n"; fi; }; package_list')
[[ "$pl" == $'bxos-full-os 1.0-1 local\nm1n1 2.0.1-1 asahi-alarm\nzlib 1.3-1 core' ]] || fail "package_list: $pl"
[[ "$(cat "$tmp/plroot/never")" == 2 && ! -e "$tmp/plroot/var/tmp/bxos-package-list.conf" ]] || fail 'package_list sets every SigLevel to Never in a copy and removes it'
grep -q '^SigLevel = Required DatabaseOptional$' "$tmp/plroot/etc/pacman.conf" || fail "package_list leaves the image's pacman.conf alone"
[[ "$(load console_options)" == " console=ttyS0 console=tty1" ]] || fail 'a Try image keeps the serial console'
[[ "$(load eval 'echo "$INITRAMFS_FILE $SIZE"')" == "initramfs-linux.img 48G" ]] || fail 'a Try image keeps its initramfs name and 48G'
[[ "$(mac image_channel)" == snapshot && "$(IMAGE=1.1.0 mac image_channel)" == stable ]] || fail 'snapshot images go to the snapshot channel, releases to stable'
for bad in "FACTORY_ARCH=x86_64" "TARGET=disk ESP_DEV=/dev/vdb1 ROOT_DEV=/dev/vdb2" "ASAHI_KEY=12ce6799" "ASAHI_REPO=http://example.com/x"; do
	(FACTORY_LIB=1 SRC="$root" OUT="$tmp" EDITION=mac FACTORY_ARCH=aarch64; export $bad; . "$root/try/factory/build-image.sh"; is_block() { true; }; check_inputs) >/dev/null 2>&1 && fail "EDITION=mac refuses $bad"
done
phs=$(FACTORY_LIB=1 SRC="$root" OUT="$tmp" EDITION=mac FACTORY_ARCH=aarch64; set --; . "$root/try/factory/build-image.sh"; echo "${phases[*]}")
[[ "$phs" == "base install skel finish package" ]] || fail "the Mac image's default phases: $phs"
phs=$(FACTORY_LIB=1 SRC="$root" OUT="$tmp"; set --; . "$root/try/factory/build-image.sh"; echo "${phases[*]}")
[[ "$phs" == "base install skel finish" ]] || fail "a Try image's default phases: $phs"
# asahi_section: [asahi-alarm] goes before [core], once; a pacman.conf without [core] is refused
printf '[options]\nArchitecture = auto\n\n[core]\nInclude = /etc/pacman.d/mirrorlist\n\n[extra]\nInclude = /etc/pacman.d/mirrorlist\n' > "$tmp/pacman.conf"
mac asahi_section "$tmp/pacman.conf" || fail 'asahi_section failed'
mac asahi_section "$tmp/pacman.conf" || fail 'asahi_section again failed'
[[ "$(grep -c '^\[asahi-alarm\]' "$tmp/pacman.conf")" == 1 ]] || fail 'asahi_section adds the section once'
[[ "$(grep -n '^\[' "$tmp/pacman.conf" | tr '\n' ' ')" == "1:[options] 4:[asahi-alarm] 7:[core] 10:[extra] " ]] || fail "[asahi-alarm] comes before [core]: $(cat "$tmp/pacman.conf")"
grep -qx 'Server = https://github.com/asahi-alarm/asahi-alarm/releases/download/$arch' "$tmp/pacman.conf" || fail "the Asahi Alarm server: $(cat "$tmp/pacman.conf")"
printf '[options]\n' > "$tmp/nocore.conf"; mac asahi_section "$tmp/nocore.conf" >/dev/null 2>&1 && fail 'asahi_section needs [core]'
grep -q 'asahi' "$tmp/nocore.conf" && fail 'a refused pacman.conf is left as it was'
# the vendored Asahi Alarm key: its fingerprint file matches the key, and a different ASAHI_KEY is refused before pacman-key runs
if command -v gpg >/dev/null; then
	fp=$(gpg --batch --with-colons --show-keys "$root/src/resources/keys/asahi-alarm.asc" 2>/dev/null | awk -F: '$1 == "fpr" { print $10; exit }')
	[[ "$fp" == "$(tr -d '[:space:]' < "$root/src/resources/keys/asahi-alarm.fpr")" && "$fp" == 12CE6799A94A3F1B5DDFFE88F576553597FB8FEB ]] || fail "the Asahi Alarm key's fingerprint: $fp"
fi
(FACTORY_LIB=1 SRC="$root" OUT="$tmp" EDITION=mac FACTORY_ARCH=aarch64 ASAHI_KEY=0000000000000000000000000000000000000000; . "$root/try/factory/build-image.sh"; pacman-key() { echo called; }; trust_asahi_key) 2>/dev/null | grep -q called && fail 'a different ASAHI_KEY is refused before pacman-key'
# mac_boot runs only for the Mac image, and refuses GRUB
(FACTORY_LIB=1 SRC="$root" OUT="$tmp"; . "$root/try/factory/build-image.sh"; mac_boot) || fail 'mac_boot does nothing outside the Mac image'
mkdir -p "$tmp/grubroot/var/lib/pacman/local/grub-2:2.16-3"
(FACTORY_LIB=1 SRC="$root" OUT="$tmp" EDITION=mac FACTORY_ARCH=aarch64; . "$root/try/factory/build-image.sh"; mnt="$tmp/grubroot"; mac_boot) >/dev/null 2>&1 && fail 'mac_boot refuses GRUB'
# make_target on a disk (TARGET=disk): old file system signatures are wiped before each mkfs, so mount cannot pick up an old ext4
: > "$tmp/mkfs.log"
(FACTORY_LIB=1 SRC="$root" OUT="$tmp" TARGET=disk ESP_FORMAT=1; . "$root/try/factory/build-image.sh"; P1=/dev/vda1 P2=/dev/vda2
	attach() { :; }; wipefs() { echo "wipefs $*" >> "$tmp/mkfs.log"; }; mkfs.vfat() { echo "mkfs.vfat $*" >> "$tmp/mkfs.log"; }; mkfs.btrfs() { echo "mkfs.btrfs $*" >> "$tmp/mkfs.log"; }
	make_target) || fail 'make_target on a disk failed'
[[ "$(cat "$tmp/mkfs.log")" == "$(printf 'wipefs -q -a /dev/vda1\nmkfs.vfat -F32 -n ESP /dev/vda1\nwipefs -q -a /dev/vda2\nmkfs.btrfs -q -f -L bxos /dev/vda2')" ]] || fail "make_target wipes before it formats: $(cat "$tmp/mkfs.log")"
# a kept ESP (ESP_FORMAT=0) is not wiped
: > "$tmp/mkfs.log"
(FACTORY_LIB=1 SRC="$root" OUT="$tmp" TARGET=disk ESP_FORMAT=0; . "$root/try/factory/build-image.sh"; P1=/dev/vda1 P2=/dev/vda2
	attach() { :; }; blkid() { echo vfat; }; wipefs() { echo "wipefs $*" >> "$tmp/mkfs.log"; }; mkfs.btrfs() { echo "mkfs.btrfs $*" >> "$tmp/mkfs.log"; }
	make_target) || fail 'make_target with a kept ESP failed'
grep -q vda1 "$tmp/mkfs.log" && fail "a kept ESP is not wiped: $(cat "$tmp/mkfs.log")"
# a local package mirror (MIRROR_BASE=file://..., the live ISO's copy): bound read-only at the same path in the new system, then taken out
mkdir -p "$tmp/offline/arch/pool" "$tmp/newroot/opt"
(FACTORY_LIB=1 SRC="$root" OUT="$tmp" MIRROR_BASE="file://$tmp/offline"; . "$root/try/factory/build-image.sh"; mnt="$tmp/newroot"
	mount() { echo "mount $*" >> "$tmp/bind.log"; }; umount() { echo "umount $*" >> "$tmp/bind.log"; }
	mountpoint() { grep -q "^mount .* $2\$" "$tmp/bind.log" 2>/dev/null && ! grep -q "^umount $2\$" "$tmp/bind.log"; }
	bind_local_mirror; bind_local_mirror; [[ -d "$mnt$tmp/offline" ]] || exit 1
	unbind_local_mirror) || fail 'bind_local_mirror or unbind_local_mirror failed'
[[ "$(grep -c "^mount --bind -o ro $tmp/offline $tmp/newroot$tmp/offline$" "$tmp/bind.log")" == 1 ]] || fail "the mirror is bound once, read-only: $(cat "$tmp/bind.log")"
grep -q "^umount $tmp/newroot$tmp/offline$" "$tmp/bind.log" || fail 'finish takes the mirror out'
top=$(cut -d/ -f2 <<< "$tmp")
[[ ! -e "$tmp/newroot/$top" && -d "$tmp/newroot/opt" ]] || fail "the folders made for it are removed, the rest kept: $(find "$tmp/newroot" | head)"
: > "$tmp/bind.log"
(FACTORY_LIB=1 SRC="$root" OUT="$tmp" MIRROR_BASE=https://example.com/mirror; . "$root/try/factory/build-image.sh"; mnt="$tmp/newroot"
	mount() { echo "mount $*" >> "$tmp/bind.log"; }; bind_local_mirror) || fail 'bind_local_mirror with a web mirror failed'
[[ ! -s "$tmp/bind.log" ]] || fail 'a web mirror is not bound'
echo 'factory target tests passed'
