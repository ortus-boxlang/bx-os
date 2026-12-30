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
# A stalled mirror is tried again (3 runs at most); another failure is not; every pacman download in the factory goes through it.
cnt="$tmp/pac-count"
stall() { echo x >> "$cnt"; (( $(wc -l < "$cnt") <= STALLS )) && { echo "error: failed retrieving file 'a' : Operation too slow"; return 1; }; [[ "${OTHER:-0}" == 1 ]] && { echo 'error: conflicting files'; return 1; }; return 0; }
export -f stall; export cnt
: > "$cnt"; (FACTORY_LIB=1 SRC="$root" OUT="$tmp" . "$root/try/factory/build-image.sh"; PAC_RETRY_WAIT=0 STALLS=2 pac_retry stall) >/dev/null 2>&1 || fail 'two stalls then a good run passes'
[[ "$(wc -l < "$cnt")" == 3 ]] || fail "two stalls: 3 runs, not $(wc -l < "$cnt")"
: > "$cnt"; (FACTORY_LIB=1 SRC="$root" OUT="$tmp" . "$root/try/factory/build-image.sh"; PAC_RETRY_WAIT=0 STALLS=3 pac_retry stall) >/dev/null 2>&1 && fail 'three stalls fail'
[[ "$(wc -l < "$cnt")" == 3 ]] || fail "three stalls: 3 runs at most, not $(wc -l < "$cnt")"
: > "$cnt"; (FACTORY_LIB=1 SRC="$root" OUT="$tmp" . "$root/try/factory/build-image.sh"; PAC_RETRY_WAIT=0 STALLS=0 OTHER=1 pac_retry stall) >/dev/null 2>&1 && fail 'another failure fails'
[[ "$(wc -l < "$cnt")" == 1 ]] || fail "another failure is not tried again: $(wc -l < "$cnt") runs"
grep -nE 'pacman -S[yu]* ' "$root/try/factory/build-image.sh" | grep -v '^[0-9]*:[[:space:]]*#' | grep -v 'pac_retry' | grep -q . && fail "a pacman download without pac_retry: $(grep -nE 'pacman -S[yu]* ' "$root/try/factory/build-image.sh" | grep -v pac_retry | grep -v '^[0-9]*:[[:space:]]*#')"
echo 'factory target tests passed'
