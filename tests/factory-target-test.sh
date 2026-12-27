#!/usr/bin/env bash
# The Try image factory's settings (try/factory/build-image.sh, FACTORY_LIB=1): TARGET=image stays the default with the Try edition's
# choices, TARGET=disk needs two different block devices, EDITION=iso runs the full init with no size budget, and bad values are refused.
# Usage: factory-target-test.sh [binary] (the binary is not used; the harness asks for one)
. "$(dirname "$0")/lib/harness.sh"
load() { (FACTORY_LIB=1 SRC="$root" OUT="$tmp" . "$root/try/factory/build-image.sh"; "$@"); }
# the fake block devices: only the paths listed in BLOCKS are block devices
blocks() { (FACTORY_LIB=1 SRC="$root" OUT="$tmp" . "$root/try/factory/build-image.sh"; is_block() { [[ " $BLOCKS " == *" $1 "* ]]; }; "$@"); }
ok() { "$@" >/dev/null 2>&1 || fail "expected to pass: $*"; }
no() { "$@" >/dev/null 2>&1 && fail "expected to be refused: $*"; return 0; }

[[ "$(load init_command)" == "bxos init --defaults --edition=try --yes" ]] || fail 'the default edition is try'
[[ "$(load default_budget)" == 8 ]] || fail 'a Try image keeps the 8 GB budget'
[[ "$(load target_name)" == "$tmp/bxos-try-$(uname -m).img" ]] || fail "the default target is the image file: $(load target_name)"
ok load check_inputs
[[ "$(EDITION=iso load init_command)" == "bxos init --defaults --yes" ]] || fail 'the iso edition runs the full init'
[[ "$(EDITION=iso load default_budget)" == 0 ]] || fail 'the iso edition has no size budget'
no env EDITION=server bash -c "$(declare -f load); root=$root tmp=$tmp; load check_inputs"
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
echo 'factory target tests passed'
