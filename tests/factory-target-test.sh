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
echo 'factory target tests passed'
