#!/bin/bash
# The Try BxOS image factory (website/docs/try/factory.md, website/docs/try/full-os-mode.md): a disk with everything installed and set up with the wizard's
# defaults; first boot only creates the account. Runs as root inside a privileged Arch container (see try/factory/README.md).
#
#   build-image.sh [PHASE...]   phases: base install skel finish (default: all four, in order). Each phase works on the same disk
#                               file, so a failed phase can be run again alone. screens (only when named, after finish): first boot
#                               answers itself, for the CI screenshots of Setup (try/factory/screens.py); never publish that image.
#                               package (EDITION=mac, after finish; in its default phases): the release checks, then the zip, root.img,
#                               installer_data.json and the records in $OUT/mac (try/factory/mac-package.bxs)
#                               copy (only when named, in place of base install skel): the offline install from the live ISO copies
#                               the live system (COPY_FROM=/run/archiso/airootfs, COPY_BOOT, LIVE_ONLY) and the rest installs online
#   FACTORY_LIB=1 . build-image.sh   loads the settings and functions only (tests/factory-target-test.sh)
#
# Where it builds (TARGET) and what (EDITION):
#   TARGET=image              (default) a sparse disk file, $OUT/bxos-EDITION-ARCH.img, with its partitions on loop devices
#   TARGET=disk               a real disk, for `bxos installer apply` (COMMAND-CONTRACT 13.89). The caller partitions it (and opens LUKS);
#                             the factory never partitions a real disk. ESP_DEV=/dev/X is the EFI partition, ROOT_DEV=/dev/Y the root
#                             (a partition, or /dev/mapper/NAME when encrypted); base formats ROOT_DEV as btrfs, and formats ESP_DEV only
#                             with ESP_FORMAT=1 (the default; 0 keeps an existing ESP, for installing alongside another system)
#   EDITION=try               (default) a Try image: guest tools, bxos-try, and `bxos init --edition=try` (the big apps stay out)
#   EDITION=iso               an install from the live ISO: no guest tools, the full `bxos init --defaults`, no size budget
#   EDITION=mac               the Apple Silicon image for Asahi's installer (COMMAND-CONTRACT 13.98): aarch64 and TARGET=image only,
#                             Asahi Alarm's linux-asahi, m1n1 and U-Boot under Limine, the full init; run the package phase after finish.
#                             ASAHI_REPO (its pacman Server line) and ASAHI_KEY (the key's fingerprint, checked against the copy in
#                             src/resources/keys/asahi-alarm.asc) default to Asahi Alarm's own. SIZE is 48G as for the others
#   EXTRA_PKGS="a b"          packages the hardware profile adds (microcode, GPU drivers...), installed in the install phase
#   KERNEL_OPTIONS="a=b c"    words added to the kernel command line (the T2 Mac options, say)
#   LUKS_DEV=/dev/Z           TARGET=disk with an encrypted root: the LUKS2 partition the caller opened as ROOT_DEV (/dev/mapper/NAME).
#                             finish writes /etc/crypttab.initramfs (NAME UUID=... none LUKS_OPTIONS) and the sd-encrypt initramfs hooks
#   LUKS_OPTIONS=discard      the crypttab options (default discard; tpm2-device=auto,discard when the disk is bound to the TPM)
#   KEYMAP=us                 the console keyboard (/etc/vconsole.conf), written before the initramfs so the passphrase prompt uses it
#   OFFLINE=1                 the offline install from the live ISO: no package refresh on the host (its tools are checked instead)
#   EFI_DISK=/dev/X EFI_PART=N  TARGET=disk: finish adds a firmware boot entry "BxOS" for the loader on partition N of disk X (any older
#                             "BxOS" entry is removed first). With another system's EFI partition on the disk, it is how BxOS starts.
#   CHAIN_ENTRIES="Windows=PARTUUID:/EFI/Microsoft/Boot/bootmgfw.efi;..."  TARGET=disk: one Limine entry per other system (protocol efi,
#                             path guid(PARTUUID):LOADER). With none, a disk install hides the boot menu (quiet, any key shows it);
#                             with some, the menu shows for 5 seconds
#
# Inputs (environment):
#   OUT=/out                  where the disk goes ($OUT/bxos-try-ARCH.img) and the logs
#   SRC=/src                  a bx-os checkout (bootstrap/install.sh, box.json, packaging/bxos-full-os)
#   BXOS_BINARY=/bxos         the bxos program to install (the CI build for this CPU)
#   SNAP=2026/12/01           the Arch Linux Archive snapshot (x86_64). Arch Linux ARM keeps no snapshots: an aarch64 build uses its
#                             live mirror (MIRROR_AARCH64) and records SNAP only as the date of the package set
#   PKG_URL=URL               the BxOS package repository ([bxos] in pacman.conf; the image keeps it): ghostty and xremap on aarch64
#   PKG_DIR=PATH              optional: a folder of freshly built packages (scripts/build-packages.sh) used for this build instead of PKG_URL
#   TRY_PKG_URL=URL           the Try guest package repository ([bxos-try], published by bx-os-try, signed with the same key as [bxos])
#   IMAGE=1.0.0-snapshot      the image version: the BxOS version it ships (box.json, plus -snapshot from development); EDITION=try; SIZE=48G (sparse)
#   IMAGE_BUILD=57            the image build id (the Try images run number); IMAGE_BUILT=2026-12-21T04:17:00Z the build date (default: now)
#   IMAGE_COMMIT=abc1234      the bx-os commit the image and its bxos come from; BXOS_BUILD=1.0.0-snapshot+412 the bxos build it ships
#                             (all four go into /usr/lib/bxos/full-os.json, so a running machine can be matched to its download)
#   CA=/ca.crt                optional: a proxy CA trusted during the build only, removed before the image is finished
#   MATCHBOX_FILE=PATH        optional: a local MatchBox for install.sh (BXOS_MATCHBOX_FILE) where GitHub downloads are not reachable
#   PACKAGE_MATCHBOX=PATH     the MatchBox that runs the package phase's try/factory/mac-package.bxs (default: matchbox on PATH)
#   GITHUB_TOKEN=TOKEN        optional: given to the build user's commands (never written to the image), so mvm's GitHub API calls are not rate limited
#   ALLOW_INIT_FAILURES=1     keep going when bxos init still fails after a retry (test images only)
#
# The boot partition (ESP, vfat) is mounted at /boot while building and in the image (fstab), so pacman puts each new kernel and
# initramfs where Limine reads them, and limine-snapper-sync adds snapper snapshots to the boot menu. The build host must mount vfat.
#   DEBUG=1                   root without a password, for a test image; never for a published one
set -euo pipefail
OUT=${OUT:-/out}; SRC=${SRC:-/src}; BXOS_BINARY=${BXOS_BINARY:-/bxos}
SNAP=${SNAP:-2026/12/01}; IMAGE=${IMAGE:-$(sed -n 's/^[[:space:]]*"version":[[:space:]]*"\([^"]*\)".*/\1/p' "$SRC/box.json" 2>/dev/null | head -1)-snapshot}; EDITION=${EDITION:-try}; SIZE=${SIZE:-}; DEBUG=${DEBUG:-0}
TARGET=${TARGET:-image}; ESP_DEV=${ESP_DEV:-}; ROOT_DEV=${ROOT_DEV:-}; ESP_FORMAT=${ESP_FORMAT:-1}; EXTRA_PKGS=${EXTRA_PKGS:-}; KERNEL_OPTIONS=${KERNEL_OPTIONS:-}
LUKS_DEV=${LUKS_DEV:-}; LUKS_OPTIONS=${LUKS_OPTIONS:-discard}; KEYMAP=${KEYMAP:-}
EFI_DISK=${EFI_DISK:-}; EFI_PART=${EFI_PART:-}; CHAIN_ENTRIES=${CHAIN_ENTRIES:-}
IMAGE_BUILD=${IMAGE_BUILD:-}; IMAGE_BUILT=${IMAGE_BUILT:-$(date -u +%Y-%m-%dT%H:%M:%SZ)}; IMAGE_COMMIT=${IMAGE_COMMIT:-}; BXOS_BUILD=${BXOS_BUILD:-}
ARCH=${FACTORY_ARCH:-$(uname -m)}; REPO_ENV=""; BUILD_USER=bxos-build; BUILD_HOME=/home/$BUILD_USER
PKG_URL=${PKG_URL:-https://downloads.ortussolutions.com/ortussolutions/bxos/packages}; PKG_DIR=${PKG_DIR:-}
TRY_PKG_URL=${TRY_PKG_URL:-https://downloads.ortussolutions.com/ortussolutions/bxos/try/packages}
# the Mac image (EDITION=mac): Asahi Alarm's repository and its signing key
ASAHI_REPO=${ASAHI_REPO:-https://github.com/asahi-alarm/asahi-alarm/releases/download/\$arch}; ASAHI_KEY=${ASAHI_KEY:-12CE6799A94A3F1B5DDFFE88F576553597FB8FEB}
# what the Mac image adds to the base system: the Asahi kernel and boot chain (m1n1, U-Boot), firmware, audio and the Apple GPU
MAC_PKGS=(linux-asahi m1n1 uboot-asahi asahi-meta asahi-scripts asahi-alarm-keyring asahi-fwextract speakersafetyd asahi-audio alsa-ucm-conf-asahi mesa vulkan-asahi)
SIZE=${SIZE:-48G}
# what differs between the two CPUs: where packages come from, the kernel package and file, the keyring and the UEFI loader
case "$ARCH" in
	x86_64) MIRROR="https://archive.archlinux.org/repos/$SNAP/\$repo/os/\$arch"; KERNEL=linux; KERNEL_FILE=vmlinuz-linux; KEYRING=archlinux; EFI_FILE=BOOTX64.EFI ;;
	aarch64) MIRROR="${MIRROR_AARCH64:-http://mirror.archlinuxarm.org/\$arch/\$repo}"; KERNEL=linux-aarch64; KERNEL_FILE=Image; KEYRING=archlinuxarm; EFI_FILE=BOOTAA64.EFI ;;
	*) echo "no image for $ARCH (x86_64 and aarch64)" >&2; exit 2 ;;
esac
# the initramfs the kernel's mkinitcpio preset makes (pacman rebuilds it there on every kernel update)
INITRAMFS_FILE=initramfs-linux.img
if [[ "$EDITION" == mac ]]; then KERNEL=linux-asahi; KERNEL_FILE=vmlinuz-linux-asahi; INITRAMFS_FILE=initramfs-linux-asahi.img; fi
img=$OUT/bxos-$EDITION-$ARCH.img; mnt=/mnt
log() { printf '\n==> %s\n' "$*"; }
# is_block PATH: whether PATH is a block device (a function, so the tests can stand in for real disks)
is_block() { [[ -b "$1" ]]; }
# check_inputs: the TARGET, EDITION and disk settings make sense together; prints the first problem and fails (exit 2 at the top)
check_inputs() {
	case "$EDITION" in try | iso | mac) ;; *) echo "EDITION must be try, iso or mac, not '$EDITION'" >&2; return 1 ;; esac
	if [[ "$EDITION" == mac ]]; then
		[[ "$ARCH" == aarch64 ]] || { echo "EDITION=mac builds on aarch64 only, not $ARCH" >&2; return 1; }
		[[ "$TARGET" == image ]] || { echo "EDITION=mac builds TARGET=image only" >&2; return 1; }
		[[ "$ASAHI_KEY" =~ ^[0-9A-F]{40}$ ]] || { echo "ASAHI_KEY is a key fingerprint (40 hex digits, upper case)" >&2; return 1; }
		[[ "$ASAHI_REPO" =~ ^https://[A-Za-z0-9./_\$-]+$ ]] || { echo "ASAHI_REPO is an https URL" >&2; return 1; }
	fi
	case "$TARGET" in
		image) [[ -z "$ESP_DEV$ROOT_DEV$LUKS_DEV$EFI_DISK$EFI_PART$CHAIN_ENTRIES" ]] || { echo "ESP_DEV, ROOT_DEV, LUKS_DEV, EFI_DISK, EFI_PART and CHAIN_ENTRIES are for TARGET=disk" >&2; return 1; } ;;
		disk)
			[[ -n "$ESP_DEV" && -n "$ROOT_DEV" ]] || { echo "TARGET=disk needs ESP_DEV and ROOT_DEV" >&2; return 1; }
			[[ "$ESP_DEV" != "$ROOT_DEV" ]] || { echo "ESP_DEV and ROOT_DEV must be different" >&2; return 1; }
			is_block "$ESP_DEV" || { echo "ESP_DEV $ESP_DEV is not a block device" >&2; return 1; }
			is_block "$ROOT_DEV" || { echo "ROOT_DEV $ROOT_DEV is not a block device" >&2; return 1; }
			[[ "$ESP_FORMAT" == 0 || "$ESP_FORMAT" == 1 ]] || { echo "ESP_FORMAT must be 0 or 1" >&2; return 1; }
			if [[ -n "$LUKS_DEV" ]]; then
				is_block "$LUKS_DEV" || { echo "LUKS_DEV $LUKS_DEV is not a block device" >&2; return 1; }
				[[ "$ROOT_DEV" =~ ^/dev/mapper/[A-Za-z0-9_-]+$ ]] || { echo "with LUKS_DEV, ROOT_DEV is the opened /dev/mapper/NAME" >&2; return 1; }
				[[ "$LUKS_DEV" != "$ESP_DEV" ]] || { echo "LUKS_DEV and ESP_DEV must be different" >&2; return 1; }
			fi
			if [[ -n "$EFI_DISK$EFI_PART" ]]; then
				is_block "$EFI_DISK" || { echo "EFI_DISK $EFI_DISK is not a block device" >&2; return 1; }
				[[ "$EFI_PART" =~ ^[1-9][0-9]*$ ]] || { echo "EFI_PART is the ESP's partition number" >&2; return 1; }
			fi
			;;
		*) echo "TARGET must be image or disk, not '$TARGET'" >&2; return 1 ;;
	esac
	[[ "$EXTRA_PKGS" =~ ^[a-z0-9@._+\ -]*$ ]] || { echo "EXTRA_PKGS holds package names only" >&2; return 1; }
	[[ "$KERNEL_OPTIONS" =~ ^[A-Za-z0-9_.,=:/\ -]*$ ]] || { echo "KERNEL_OPTIONS holds kernel options only" >&2; return 1; }
	[[ "$LUKS_OPTIONS" =~ ^[a-z0-9=,_-]+$ ]] || { echo "LUKS_OPTIONS holds crypttab options only" >&2; return 1; }
	[[ "$KEYMAP" =~ ^[A-Za-z0-9_-]*$ ]] || { echo "KEYMAP is a console keymap name" >&2; return 1; }
	local chain='[A-Za-z0-9._-]+=[0-9a-f-]{36}:/[A-Za-z0-9/._-]+'
	[[ -z "$CHAIN_ENTRIES" || "$CHAIN_ENTRIES" =~ ^$chain(\;$chain)*$ ]] || { echo "CHAIN_ENTRIES is NAME=PARTUUID:/EFI/PATH, separated by ;" >&2; return 1; }
	# the logs go to OUT: a Docker build mounts it, the installer on the live ISO names a directory that does not exist yet
	mkdir -p "$OUT" || { echo "OUT $OUT cannot be created" >&2; return 1; }
}
# crypttab_line UUID: the initramfs line that opens the root (the name is ROOT_DEV's, so it opens where fstab and Limine look)
crypttab_line() { echo "${ROOT_DEV##*/} UUID=$1 none $LUKS_OPTIONS"; }
# The initramfs hooks of an encrypted root: systemd-based, with the console keyboard (sd-vconsole) before sd-encrypt asks for the
# passphrase. The I0 spike's line, plus microcode (the profile's microcode package)
LUKS_HOOKS="base systemd autodetect microcode modconf kms keyboard sd-vconsole block sd-encrypt filesystems fsck"
# boot_crypto: before the initramfs is built, the console keyboard (KEYMAP) and, for an encrypted root, crypttab.initramfs and its hooks
boot_crypto() {
	# called as `boot_crypto || return 1`, so set -e does not apply inside: every step checks its own result
	if [[ -n "$KEYMAP" ]]; then echo "KEYMAP=$KEYMAP" > "$mnt/etc/vconsole.conf" || { echo "finish: vconsole.conf could not be written" >&2; return 1; }; fi
	[[ -n "$LUKS_DEV" ]] || return 0
	local u; u=$(blkid -s UUID -o value "$LUKS_DEV") || u=""
	[[ -n "$u" ]] || { echo "finish: $LUKS_DEV has no LUKS UUID" >&2; return 1; }
	crypttab_line "$u" > "$mnt/etc/crypttab.initramfs" || { echo "finish: crypttab.initramfs could not be written" >&2; return 1; }
	chmod 600 "$mnt/etc/crypttab.initramfs" || { echo "finish: crypttab.initramfs could not be made root-only" >&2; return 1; }
	sed -i "s/^HOOKS=.*/HOOKS=($LUKS_HOOKS)/" "$mnt/etc/mkinitcpio.conf" || { echo "finish: mkinitcpio.conf could not be changed" >&2; return 1; }
	grep -q "^HOOKS=($LUKS_HOOKS)$" "$mnt/etc/mkinitcpio.conf" || { echo "finish: mkinitcpio.conf has no HOOKS line to set" >&2; return 1; }
	echo "finish: encrypted root, opened by the initramfs as ${ROOT_DEV##*/}"
}
# the size budget: a Try image is kept small (BUDGET_GB, default 6.5, decimals allowed); an install from the ISO has none unless BUDGET_GB is given
default_budget() { if [[ "$EDITION" == try ]]; then echo 6.5; else echo 0; fi; }
# the bxos init line for the edition: a Try image leaves out the big apps Setup offers with one click (catalog image: false) and the extra JDKs
init_command() { if [[ "$EDITION" == try ]]; then echo "bxos init --defaults --edition=try --yes"; else echo "bxos init --defaults --yes"; fi; }
# where the build went, for the last log line
target_name() { if [[ "$TARGET" == image ]]; then echo "$img"; else echo "$ROOT_DEV (boot $ESP_DEV)"; fi; }
phases=("$@"); [[ ${#phases[@]} -gt 0 ]] || phases=(base install skel finish)
[[ $# -gt 0 || "$EDITION" != mac ]] || phases+=(package)

# The fixed layout: a 4 GiB ESP (kernels, and the kernels kept for snapshot boot entries) and btrfs for the rest. No udev in a container,
# so each partition gets its own loop device at its offset.
s1=2048; n1=$((4 * 1024 * 1024 * 2)); s2=$((s1 + n1))
# the size sfdisk gave partition 2 (it rounds the end down to the alignment), so the filesystem never runs past it
part2_sectors() { partx -g -o SECTORS -n 2 "$img" | tr -d ' '; }
# attach: P1 (the ESP) and P2 (the root): loop devices over the image file, or the caller's ESP_DEV and ROOT_DEV on a real disk
attach() {
	if [[ "$TARGET" == disk ]]; then
		P1=$ESP_DEV; P2=$ROOT_DEV
	else
		P1=$(losetup -f --show -o $((s1 * 512)) --sizelimit $((n1 * 512)) "$img")
		P2=$(losetup -f --show -o $((s2 * 512)) --sizelimit $(( $(part2_sectors) * 512 )) "$img")
	fi
	trap release EXIT
}
mount_all() {
	local o=compress=zstd,noatime
	mount -o $o,subvol=@ "$P2" "$mnt"
	mkdir -p "$mnt"/{home,var/log,var/cache/pacman/pkg,.snapshots,boot}
	mount -o $o,subvol=@home "$P2" "$mnt/home"
	mount -o $o,subvol=@log "$P2" "$mnt/var/log"
	mount -o $o,subvol=@pkg "$P2" "$mnt/var/cache/pacman/pkg"
	mount -o $o,subvol=@snapshots "$P2" "$mnt/.snapshots"
	mount -t vfat -o fmask=0077,dmask=0077 "$P1" "$mnt/boot"
}
# asahi_section CONF: Asahi Alarm's repository in a pacman.conf, before [core] as Asahi Alarm asks, so its kernel and boot packages win
asahi_section() {
	local conf=$1 tmp r
	grep -q '^\[asahi-alarm\]' "$conf" && return 0
	tmp=$(mktemp)
	awk -v repo="$ASAHI_REPO" '/^\[core\]/ && !done { print "[asahi-alarm]"; print "Server = " repo; print ""; done = 1 } { print }' "$conf" > "$tmp"
	r=$?; grep -q '^\[asahi-alarm\]' "$tmp" || r=1
	(( r == 0 )) && cat "$tmp" > "$conf"
	rm -f "$tmp"
	(( r == 0 )) || { echo "base: $conf has no [core] section to put [asahi-alarm] before" >&2; return 1; }
}
# trust_asahi_key [GPGDIR]: the Asahi Alarm key from src/resources/keys, trusted only when its fingerprint is ASAHI_KEY
trust_asahi_key() {
	local dir=${1:-/etc/pacman.d/gnupg} asc="$SRC/src/resources/keys/asahi-alarm.asc" fpr
	fpr=$(tr -d '[:space:]' < "$SRC/src/resources/keys/asahi-alarm.fpr" 2>/dev/null) || fpr=""
	[[ -s "$asc" && "$fpr" == "$ASAHI_KEY" ]] || { echo "the Asahi Alarm key in src/resources/keys is not $ASAHI_KEY" >&2; return 1; }
	pacman-key --gpgdir "$dir" --add "$asc" >/dev/null 2>&1 && pacman-key --gpgdir "$dir" --lsign-key "$ASAHI_KEY" >/dev/null 2>&1 \
		|| { echo "the Asahi Alarm key $ASAHI_KEY could not be trusted" >&2; return 1; }
}
host_setup() {
	if [[ "${OFFLINE:-0}" == 1 ]]; then
		# the offline install: the live ISO carries these tools, and there may be no network to fetch them
		local t missing=()
		for t in arch-chroot mkfs.btrfs mkfs.fat findmnt rsync; do command -v "$t" >/dev/null || missing+=("$t"); done
		[[ ${#missing[@]} -eq 0 ]] || { echo "offline: missing on this system: ${missing[*]}" >&2; exit 4; }
		return 0
	fi
	if [[ -f "$CA_FILE" ]]; then cp "$CA_FILE" /etc/ca-certificates/trust-source/anchors/build-proxy.crt && update-ca-trust; fi
	echo "Server = $MIRROR" > /etc/pacman.d/mirrorlist
	pac_retry pacman -Syy --noconfirm --needed arch-install-scripts btrfs-progs dosfstools mtools util-linux rsync >/dev/null
	# the Mac image: pacstrap checks Asahi Alarm's packages with this keyring, and the package phase zips
	if [[ "$EDITION" == mac ]]; then
		trust_asahi_key || exit 1
		pac_retry pacman -S --noconfirm --needed zip jq >/dev/null
	fi
}
CA_FILE=${CA:-/ca.crt}
# chroot_run CMD...: a command in the image, with the build's proxy settings
chroot_run() { arch-chroot "$mnt" env http_proxy="${http_proxy:-}" https_proxy="${https_proxy:-}" HTTP_PROXY="${HTTP_PROXY:-}" HTTPS_PROXY="${HTTPS_PROXY:-}" no_proxy="${no_proxy:-}" NO_PROXY="${NO_PROXY:-}" "$@"; }
# pac_retry COMMAND...: a pacman download (sync or install), tried up to 3 times when the mirror stalls or fails ("Operation too slow",
# "failed retrieving file"), waiting 10 s, then 20 s (PAC_RETRY_WAIT seconds, times the try); pacman keeps what it already has, so a
# retry fetches only the rest. Any other failure returns at once. Output goes where the caller sends it.
pac_retry() {
	local try rc=0 log pause=${PAC_RETRY_WAIT:-10}
	log=$(mktemp)
	for try in 1 2 3; do
		set +e; "$@" 2>&1 | tee "$log"; rc=${PIPESTATUS[0]}; set -e
		(( rc == 0 )) && break
		grep -qiE 'failed retrieving file|failed to retrieve some files|failed to synchroni[sz]e|operation too slow|could not resolve host|timed out' "$log" || break
		(( try < 3 )) || break
		echo "pacman: a download failed (try $try of 3); trying again in $(( pause * try )) s" >&2
		sleep $(( pause * try ))
	done
	rm -f "$log"
	return "$rc"
}
# as_build CMD: a shell line run as the build user, in its home, with a login environment
# BXOS_EDITION tells install.sh which image it builds (a Try image gets no Rust toolchain); RUSTUP_AUTO_INSTALL=0 keeps a cargo or rustc
# run during the build from fetching the toolchain the image leaves for first use
as_build() { chroot_run runuser -u "$BUILD_USER" -- env HOME="$BUILD_HOME" USER="$BUILD_USER" LOGNAME="$BUILD_USER" BXOS_EDITION="$EDITION" RUSTUP_AUTO_INSTALL=0 http_proxy="${http_proxy:-}" https_proxy="${https_proxy:-}" HTTP_PROXY="${HTTP_PROXY:-}" HTTPS_PROXY="${HTTPS_PROXY:-}" GITHUB_TOKEN="${GITHUB_TOKEN:-}" bash -lc "cd ~ && $1"; }

# make_target: the disk file and its two partitions, formatted (TARGET=image); or the caller's partitions formatted (TARGET=disk): the
# root always, the ESP only with ESP_FORMAT=1. An ESP that is kept must already be FAT.
make_target() {
	if [[ "$TARGET" == disk ]]; then
		attach
		if [[ "$ESP_FORMAT" == 1 ]]; then
			mkfs.vfat -F32 -n ESP "$P1" >/dev/null
		else
			[[ "$(blkid -s TYPE -o value "$P1")" == vfat ]] || { echo "base: ESP_DEV $P1 is kept (ESP_FORMAT=0) but is not FAT" >&2; return 1; }
		fi
		mkfs.btrfs -q -f -L bxos "$P2"
		return
	fi
	rm -f "$img"; truncate -s "$SIZE" "$img"
	sfdisk -q "$img" <<-P
	label: gpt
	start=$s1, size=$n1, type=uefi
	start=$s2, type=linux
	P
	attach
	mkfs.vfat -F32 -n ESP "$P1" >/dev/null
	mkfs.btrfs -q -L bxos "$P2"
}

phase_base() {
	log "base: $TARGET ($EDITION), btrfs, Arch ($ARCH) from $MIRROR"
	make_target || return 1
	mount "$P2" "$mnt"; for s in @ @home @log @pkg @snapshots; do btrfs -q subvolume create "$mnt/$s"; done; umount "$mnt"
	mount_all
	# a stock pacman.conf: the container's own one has NoExtract lines that would leave locales and docs out of the image
	sed '/^NoExtract/d' /etc/pacman.conf > /tmp/pacman.conf
	local extra=()
	if [[ "$EDITION" == mac ]]; then asahi_section /tmp/pacman.conf || return 1; extra=("${MAC_PKGS[@]}"); fi
	# downloads through a proxy can drop; the package cache keeps what arrived, so a retry picks up where it stopped
	local try
	for try in 1 2 3 4 5; do
		pacstrap -C /tmp/pacman.conf -K "$mnt" base "$KEYRING-keyring" "$KERNEL" btrfs-progs limine snapper sudo networkmanager base-devel git rsync ${extra[@]+"${extra[@]}"} > "$OUT/pacstrap.log" 2>&1 && break
		echo "base: pacstrap try $try failed: $(grep -m1 -i error "$OUT/pacstrap.log")"; [[ $try == 5 ]] && return 1; sleep 5
	done
	install -m 644 /tmp/pacman.conf "$mnt/etc/pacman.conf"
	[[ -x "$mnt/usr/bin/env" && -s "$mnt/etc/pacman.conf" ]] || { echo "base: pacstrap left an incomplete system" >&2; return 1; }
	# the account first boot creates is in wheel; Arch ships the wheel rule commented out
	echo '%wheel ALL=(ALL:ALL) ALL' > "$mnt/etc/sudoers.d/10-wheel"; chmod 440 "$mnt/etc/sudoers.d/10-wheel"
	local u; u=$(blkid -s UUID -o value "$P2")
	for m in "@ /" "@home /home" "@log /var/log" "@pkg /var/cache/pacman/pkg" "@snapshots /.snapshots"; do set -- $m; echo "UUID=$u $2 btrfs rw,noatime,compress=zstd,subvol=/$1 0 0"; done > "$mnt/etc/fstab"
	echo "UUID=$(blkid -s UUID -o value "$P1") /boot vfat rw,relatime,fmask=0077,dmask=0077 0 2" >> "$mnt/etc/fstab"
	echo "Server = $MIRROR" > "$mnt/etc/pacman.d/mirrorlist"
	sed -i 's/^#en_US.UTF-8/en_US.UTF-8/' "$mnt/etc/locale.gen"; echo 'LANG=en_US.UTF-8' > "$mnt/etc/locale.conf"
	echo bxos > "$mnt/etc/hostname"; ln -sf /usr/share/zoneinfo/UTC "$mnt/etc/localtime"
	chroot_run locale-gen >/dev/null
	chroot_run systemctl enable NetworkManager >/dev/null 2>&1
	echo "base: $(chroot_run pacman -Q | wc -l) packages, $(df -h "$mnt" | tail -1 | awk '{print $3}') used"
}

# add_bxos_repo: the BxOS package repository in the image's pacman.conf, with its signing key trusted (the same section `bxos setup
# windows` writes). PKG_DIR serves this build from a local folder; finish points the image back at PKG_URL. When neither the folder nor
# the published repository is there, the build goes on without it on x86_64 (nothing in the default install needs it) and stops on aarch64.
add_bxos_repo() {
	local fpr="" level="Optional TrustAll" server="$PKG_URL/\$arch"
	if [[ -s "$SRC/src/resources/keys/bxos-pkg.fpr" && -s "$SRC/src/resources/keys/bxos-pkg.asc" ]]; then
		fpr=$(tr -d '[:space:]' < "$SRC/src/resources/keys/bxos-pkg.fpr")
		# /var/tmp, not /tmp: arch-chroot mounts an empty tmpfs on /tmp, so a file copied there is not seen inside
		cp "$SRC/src/resources/keys/bxos-pkg.asc" "$mnt/var/tmp/bxos-pkg.asc"
		chroot_run bash -c "pacman-key --add /var/tmp/bxos-pkg.asc >/dev/null && pacman-key --lsign-key $fpr >/dev/null; r=\$?; rm -f /var/tmp/bxos-pkg.asc; gpgconf --homedir /etc/pacman.d/gnupg --kill all; exit \$r" || { echo "install: could not trust the BxOS package key" >&2; return 1; }
		level="Required DatabaseOptional"
	fi
	if [[ -n "$PKG_DIR" ]]; then
		# one folder per CPU, like the published repository, so the base URL works for pacman's $arch and for bxos (BXOS_PKG_URL below)
		rm -rf "$mnt/var/tmp/bxos-pkgs"; mkdir -p "$mnt/var/tmp/bxos-pkgs/$ARCH"; cp -a "$PKG_DIR"/. "$mnt/var/tmp/bxos-pkgs/$ARCH/"
		server="file:///var/tmp/bxos-pkgs/\$arch"
		# Setup steps that add the repository themselves (xremap on aarch64) must keep this folder, not switch to PKG_URL mid-build:
		# this folder's database with the published packages fails every signature check
		REPO_ENV="BXOS_PKG_URL=file:///var/tmp/bxos-pkgs "
		# a local build made without the signing key (a pull request, a laptop): trusted for this build only, finish puts the level back
		[[ -f "$PKG_DIR/bxos.db.sig" ]] || level="Optional TrustAll"
	elif ! curl -fsSI -m 20 -o /dev/null "$PKG_URL/$ARCH/bxos.db"; then
		echo "install: the BxOS package repository is not published at $PKG_URL/$ARCH yet"
		[[ "$ARCH" == x86_64 ]] || return 1
		return 0
	fi
	echo "Server = $server" > "$mnt/etc/pacman.d/bxos-mirrorlist"
	awk '/^\[bxos\]/ { skip = 1; next } /^\[/ { skip = 0 } !skip { print }' "$mnt/etc/pacman.conf" > /tmp/pacman.conf.bxos
	printf '\n[bxos]\nSigLevel = %s\nInclude = /etc/pacman.d/bxos-mirrorlist\n' "$level" >> /tmp/pacman.conf.bxos
	install -m 644 /tmp/pacman.conf.bxos "$mnt/etc/pacman.conf"
	pac_retry chroot_run pacman -Sy --noconfirm >/dev/null || { echo "install: pacman cannot read the [bxos] repository ($server)" >&2; return 1; }
	echo "install: [bxos] from $server (SigLevel $level${fpr:+, key $fpr trusted})"
}

# boot_snapshots: snapper's root config, and limine-snapper-sync (from [bxos]) so every snapshot, such as the one `bxos update all` takes
# first, becomes a boot menu entry. snapper create-config wants to make /.snapshots itself, so the @snapshots subvolume steps aside while
# it runs and its own nested one is removed after. Without limine-snapper-sync in a repository the image keeps snapshots without entries.
boot_snapshots() {
	if ! chroot_run snapper --no-dbus list-configs 2>/dev/null | grep -q '^root '; then
		umount "$mnt/.snapshots"; rmdir "$mnt/.snapshots"
		chroot_run snapper --no-dbus -c root create-config / || { echo "install: snapper create-config failed" >&2; return 1; }
		btrfs -q subvolume delete "$mnt/.snapshots" && mkdir "$mnt/.snapshots"
		mount -o compress=zstd,noatime,subvol=@snapshots "$P2" "$mnt/.snapshots"; chmod 750 "$mnt/.snapshots"
	fi
	if chroot_run pacman -Si limine-snapper-sync >/dev/null 2>&1; then
		pac_retry chroot_run pacman -S --noconfirm --needed limine-snapper-sync >/dev/null || { echo "install: limine-snapper-sync did not install" >&2; return 1; }
		# the entry names limine.conf uses (phase_finish), and snapshots that boot with a throwaway writable layer on top
		printf 'TARGET_OS_NAME="BxOS"\nESP_PATH="/boot"\nSNAPSHOT_KERNEL_PARAMETERS+=systemd.volatile=overlay\n' > "$mnt/etc/default/limine"
		chroot_run systemctl enable limine-snapper-sync.service >/dev/null 2>&1 || { echo "install: limine-snapper-sync.service could not be enabled" >&2; return 1; }
		echo "install: snapper root config, limine-snapper-sync $(chroot_run pacman -Q limine-snapper-sync | awk '{print $2}')"
	else
		echo "install: no limine-snapper-sync in the repositories; snapshots work, the boot menu does not list them"
	fi
}

# guest_tools: every hypervisor's guest tools packaged for this CPU, as Fedora ships them (website/docs/try/vm-guests.md). Each unit runs only on
# its own hypervisor (ConditionVirtualization=vmware|oracle, /dev/vmbus for Hyper-V; udev starts the SPICE and QEMU agents when their
# virtio port exists), so they cost nothing elsewhere. The lists match bxos.models.vm.Guest's catalog (tests/vm_guest_test.bxs checks).
GUEST_PKGS_x86_64=(spice-vdagent qemu-guest-agent open-vm-tools virtualbox-guest-utils hyperv)
GUEST_UNITS_x86_64=(vmtoolsd.service vmware-vmblock-fuse.service vboxservice.service hv_kvp_daemon.service hv_vss_daemon.service)
GUEST_PKGS_aarch64=(spice-vdagent qemu-guest-agent)
GUEST_UNITS_aarch64=()
guest_tools() {
	local -n pkgs="GUEST_PKGS_$ARCH" units="GUEST_UNITS_$ARCH"
	pac_retry chroot_run pacman -S --noconfirm --needed "${pkgs[@]}" >/dev/null || { echo "install: the guest tools did not install (${pkgs[*]})" >&2; return 1; }
	local u
	for u in "${units[@]}"; do chroot_run systemctl enable "$u" >/dev/null 2>&1 || { echo "install: $u could not be enabled" >&2; return 1; }; done
	echo "install: guest tools ${pkgs[*]}${units[*]:+; enabled ${units[*]}}"
	try_guest
}

# add_try_repo: [bxos-try], the Try guest package's own repository (bx-os-try publishes it), in the image's pacman.conf, so Try machines
# update bxos-try with the rest of the system. It is signed with the BxOS package key, which add_bxos_repo already trusted.
add_try_repo() {
	local level="Optional TrustAll"
	[[ -s "$SRC/src/resources/keys/bxos-pkg.fpr" ]] && level="Required DatabaseOptional"
	if ! curl -fsSI -m 20 -o /dev/null "$TRY_PKG_URL/$ARCH/bxos-try.db"; then
		echo "install: the Try guest repository is not published at $TRY_PKG_URL/$ARCH yet"
		return 0
	fi
	echo "Server = $TRY_PKG_URL/\$arch" > "$mnt/etc/pacman.d/bxos-try-mirrorlist"
	awk '/^\[bxos-try\]/ { skip = 1; next } /^\[/ { skip = 0 } !skip { print }' "$mnt/etc/pacman.conf" > /tmp/pacman.conf.try
	printf '\n[bxos-try]\nSigLevel = %s\nInclude = /etc/pacman.d/bxos-try-mirrorlist\n' "$level" >> /tmp/pacman.conf.try
	install -m 644 /tmp/pacman.conf.try "$mnt/etc/pacman.conf"
	pac_retry chroot_run pacman -Sy --noconfirm >/dev/null || { echo "install: pacman cannot read the [bxos-try] repository ($TRY_PKG_URL)" >&2; return 1; }
	echo "install: [bxos-try] from $TRY_PKG_URL (SigLevel $level)"
}

# try_guest: bxos-try, the Try app's guest side (website/docs/try/guest-package.md), from [bxos-try]; its install hook presets its units on. The
# camera needs v4l2loopback, a DKMS module built here for the image's kernel: when that build fails the image goes on without the camera.
try_guest() {
	add_try_repo || return 1
	if ! chroot_run pacman -Si bxos-try >/dev/null 2>&1; then
		echo "install: no bxos-try in the repositories; the image has no Try app integration"
		return 0
	fi
	pac_retry chroot_run pacman -S --noconfirm --needed bxos-try >/dev/null || { echo "install: bxos-try did not install" >&2; return 1; }
	echo "install: $(chroot_run pacman -Q bxos-try)"
	local headers=linux-headers
	[[ "$ARCH" == aarch64 ]] && headers=linux-aarch64-headers
	if pac_retry chroot_run pacman -S --noconfirm --needed "$headers" v4l2loopback-dkms >/dev/null 2>&1; then
		echo "install: v4l2loopback-dkms (the host camera)"
	else
		echo "install: v4l2loopback-dkms did not build; the image has no host camera" >&2
	fi
}

# limine.conf on the mounted ESP. Written before `bxos init` runs (phase_install), so the boot splash step finds it and adds `splash` to
# its cmdline: line; phase_finish leaves it as it is.
limine_conf() {
	local u; u=$(blkid -s UUID -o value "$P2")
	# The kernel and initramfs are on the ESP (mounted at /boot), where pacman keeps them current. /+BxOS opens by default; entry 2 is the
	# kernel under it, and limine-snapper-sync fills //Snapshots with one entry per snapshot
	cat > "$mnt/boot/limine.conf" <<-C
	$(boot_look)
	default_entry: 2

	/+BxOS
	    //Linux
	    protocol: linux
	    path: boot():/$KERNEL_FILE
	    cmdline: root=UUID=$u rootflags=subvol=@ rw quiet$(console_options)${KERNEL_OPTIONS:+ $KERNEL_OPTIONS}
	    module_path: boot():/$INITRAMFS_FILE

	    //Snapshots
	C
	chain_entries >> "$mnt/boot/limine.conf"
}

# console_options: the serial console for VMs; a Mac has no ttyS0 (and U-Boot hands Limine the device tree, so no dtb_path either)
console_options() { [[ "$EDITION" == mac ]] || echo " console=ttyS0 console=tty1"; }

# boot_look: the menu's timing. An image keeps a short visible menu; a disk install with no other system hides it (Limine's quiet mode:
# any key during the 2 seconds shows it, for the snapshots); with another system the menu shows for 5 seconds (Limine CONFIG.md, read
# 2026-12-27)
boot_look() {
	if [[ "$TARGET" != disk ]]; then echo "timeout: 3"
	elif [[ -n "$CHAIN_ENTRIES" ]]; then echo "timeout: 5"
	else printf 'timeout: 2\nquiet: yes\n'
	fi
}

# chain_entries: one top-level Limine entry per other system, after BxOS's own (so default_entry 2 still names BxOS's kernel)
chain_entries() {
	local e name rest
	[[ -n "$CHAIN_ENTRIES" ]] || return 0
	IFS=';' read -ra list <<< "$CHAIN_ENTRIES"
	for e in "${list[@]}"; do
		name=${e%%=*}; rest=${e#*=}
		printf '\n/%s\n    protocol: efi\n    path: guid(%s):%s\n' "$name" "${rest%%:*}" "${rest#*:}"
	done
}

# efi_entry: the firmware boot entry for BxOS's loader (TARGET=disk with EFI_DISK). Called as `efi_entry || return 1`, so each command
# checks its own result
efi_entry() {
	[[ -n "$EFI_DISK" ]] || return 0
	local n
	# efibootmgr prints BootXXXX, * (active) or a space, a space, the label, then a tab and the path (efibootmgr.c, show_vars)
	for n in $(efibootmgr | sed -n "s/^Boot\([0-9A-Fa-f]\{4\}\)[* ] BxOS\($(printf '\t').*\)\{0,1\}\$/\1/p"); do
		efibootmgr -q -b "$n" -B || { echo "finish: the old BxOS boot entry $n could not be removed" >&2; return 1; }
	done
	efibootmgr -q --create --disk "$EFI_DISK" --part "$EFI_PART" --label BxOS --loader "\\EFI\\BOOT\\$EFI_FILE" || { echo "finish: the firmware boot entry could not be made" >&2; return 1; }
	echo "finish: firmware boot entry BxOS ($EFI_DISK partition $EFI_PART)"
}

# After the install: the -debug packages (debug symbols only) and the packages that nothing needs any more (the build tools AUR builds
# pulled in: go, nodejs, npm, yarn, cmake...) leave the image. Each round can free more, so it repeats until nothing is left.
slim_packages() {
	[[ "$EDITION" == try ]] && { keep_camera_module || return 1; drop_debugger; }
	local dbg; dbg=$(chroot_run pacman -Qq | grep -- '-debug$' || true)
	if [[ -n "$dbg" ]]; then echo "slim: removing debug packages: $(echo $dbg)"; chroot_run pacman -Rns --noconfirm $dbg >/dev/null || return 1; fi
	local round orphans
	for round in 1 2 3 4 5; do
		orphans=$(chroot_run pacman -Qdtq || true)
		[[ -z "$orphans" ]] && break
		echo "slim: removing packages nothing needs: $(echo $orphans)"
		chroot_run pacman -Rns --noconfirm $orphans >/dev/null || return 1
	done
}

# drop_debugger: a Try image leaves gdb out (about 33 MB installed; it installs on first use). It goes only when nothing needs it:
# pacman refuses to remove a package another one depends on, and then it stays.
drop_debugger() {
	local pkgs=() p
	for p in gdb gdb-common; do chroot_run pacman -Q "$p" >/dev/null 2>&1 && pkgs+=("$p"); done
	(( ${#pkgs[@]} )) || return 0
	if chroot_run pacman -Rns --noconfirm "${pkgs[@]}" >/dev/null 2>&1; then echo "slim: removed ${pkgs[*]} (installs on first use)"
	else echo "slim: kept ${pkgs[*]} (another package needs it)"; fi
}

# keep_camera_module: a Try image keeps the v4l2loopback module DKMS built (the host camera) and drops what built it, the kernel headers
# and v4l2loopback-dkms (about 330 MB). Removing the DKMS package removes its module, so the module is copied out first and put back in
# the kernel's extra/ folder (depmod finds it there). A later kernel update inside the VM leaves the camera off until the next image.
keep_camera_module() {
	local ko kver keep="$mnt/var/tmp/v4l2loopback.keep" name pkgs=()
	ko=$(cd "$mnt" && ls usr/lib/modules/*/updates/dkms/v4l2loopback.ko* 2>/dev/null | head -1 || true)
	[[ -n "$ko" ]] || { echo "slim: no v4l2loopback module was built; nothing to keep"; return 0; }
	kver=${ko#usr/lib/modules/}; kver=${kver%%/*}; name=${ko##*/}
	cp "$mnt/$ko" "$keep" || return 1
	for p in v4l2loopback-dkms linux-headers linux-aarch64-headers; do chroot_run pacman -Q "$p" >/dev/null 2>&1 && pkgs+=("$p"); done
	echo "slim: removing ${pkgs[*]}, keeping the camera module ($name, kernel $kver)"
	chroot_run pacman -Rns --noconfirm "${pkgs[@]}" >/dev/null || { rm -f "$keep"; return 1; }
	install -D -m 644 "$keep" "$mnt/usr/lib/modules/$kver/extra/$name" && rm -f "$keep" || return 1
	chroot_run depmod -a "$kver" || return 1
}

# The size report ($OUT/size-report.txt): the space used, the biggest packages and the biggest folders of the template home.
# BUDGET_GB (default 6.5 for a Try image, decimals allowed, 0 = no limit) fails the build when the image uses more, so it cannot grow unnoticed.
size_report() {
	local used_kb budget=${BUDGET_GB:-$(default_budget)} budget_kb rep="$OUT/size-report.txt"
	used_kb=$(df -k --output=used "$mnt" | tail -1 | tr -d ' ')
	{
		echo "BxOS $EDITION image $IMAGE (build $IMAGE_BUILD): $((used_kb / 1024)) MiB used on disk (compressed), $(chroot_run pacman -Q | wc -l) packages"
		echo
		echo "== the 40 biggest packages (installed size)"
		chroot_run env LC_ALL=C pacman -Qi | awk '/^Name/{n=$3} /^Installed Size/{v=$4; u=$5; if(u=="KiB")v/=1024; if(u=="GiB")v*=1024; if(u=="B")v/=1048576; printf "%8.1f MiB  %s\n", v, n}' | sort -rn | head -40
		echo
		[[ -f "$OUT/size-home.txt" ]] && cat "$OUT/size-home.txt"
	} > "$rep"
	head -1 "$rep"
	# BUDGET_GB may have decimals (6.5), so the limit in KiB comes from awk; bash arithmetic is integers only
	budget_kb=$(awk -v g="$budget" 'BEGIN { printf "%d", g * 1024 * 1024 }')
	if (( budget_kb > 0 && used_kb > budget_kb )); then
		echo "finish: the image uses $((used_kb / 1024)) MiB, over the BUDGET_GB=$budget budget (see $rep)" >&2
		return 1
	fi
}

# phase_copy (the offline install, `bxos installer apply` with "offline": true): in place of base, install and skel, the live system's own
# files (COPY_FROM, the squashfs archiso mounts at /run/archiso/airootfs) go onto the new root, so nothing is downloaded. The files only the
# live system uses are left out: LIVE_ONLY lists them (try/iso/build-iso.sh writes it from the ISO profile). mkarchiso empties /boot in
# the squashfs, so the kernel comes from the modules folder (else COPY_BOOT, the boot medium). The rest of BxOS (install.sh and bxos init)
# runs once the new system is online: /var/lib/bxos/finish-online.json says so, with the hardware packages that were not on the live system.
phase_copy() {
	local from=${COPY_FROM:-/run/archiso/airootfs} bootfrom=${COPY_BOOT:-/run/archiso/bootmnt/arch/boot/$ARCH}
	local list=${LIVE_ONLY:-$from/usr/share/bxos/live-only.txt}
	log "copy: the live system ($from) onto $(target_name)"
	[[ -x "$from/usr/bin/env" ]] || { echo "copy: no live system at $from" >&2; return 1; }
	[[ -s "$list" ]] || { echo "copy: no list of the live system's own files at $list" >&2; return 1; }
	make_target || return 1
	mount "$P2" "$mnt"; for s in @ @home @log @pkg @snapshots; do btrfs -q subvolume create "$mnt/$s"; done; umount "$mnt"
	mount_all
	# each listed path is anchored at the top of the copy; the account files stay (the factory and apply change them in place)
	sed -e '/^$/d' -e 's#^/*#/#' "$list" > /tmp/bxos-live-only.txt
	rsync -aHAX --numeric-ids --exclude-from=/tmp/bxos-live-only.txt --exclude='/boot/*' --exclude='/dev/*' --exclude='/proc/*' \
		--exclude='/sys/*' --exclude='/run/*' --exclude='/tmp/*' --exclude='/mnt/*' "$from/" "$mnt/" > "$OUT/copy.log" 2>&1 \
		|| { echo "copy: rsync failed (see $OUT/copy.log)" >&2; return 1; }
	local kver kernel=""
	kver=$(ls "$mnt/usr/lib/modules" | head -1)
	if [[ -s "$mnt/usr/lib/modules/$kver/vmlinuz" ]]; then kernel="$mnt/usr/lib/modules/$kver/vmlinuz"
	elif [[ -s "$bootfrom/$KERNEL_FILE" ]]; then kernel="$bootfrom/$KERNEL_FILE"
	elif [[ -s "$bootfrom/vmlinuz-linux" ]]; then kernel="$bootfrom/vmlinuz-linux"
	fi
	[[ -n "$kernel" ]] || { echo "copy: no kernel in $mnt/usr/lib/modules/$kver or $bootfrom" >&2; return 1; }
	install -m 644 "$kernel" "$mnt/boot/$KERNEL_FILE"
	# the kernel's mkinitcpio preset, as pacman's hook makes it (the live system's own one boots the ISO)
	if [[ -f "$mnt/usr/share/mkinitcpio/hook.preset" ]]; then
		install -d "$mnt/etc/mkinitcpio.d"
		sed "s|%PKGBASE%|$KERNEL|g" "$mnt/usr/share/mkinitcpio/hook.preset" > "$mnt/etc/mkinitcpio.d/$KERNEL.preset"
	fi
	echo '%wheel ALL=(ALL:ALL) ALL' > "$mnt/etc/sudoers.d/10-wheel"; chmod 440 "$mnt/etc/sudoers.d/10-wheel"
	local u; u=$(blkid -s UUID -o value "$P2")
	for m in "@ /" "@home /home" "@log /var/log" "@pkg /var/cache/pacman/pkg" "@snapshots /.snapshots"; do set -- $m; echo "UUID=$u $2 btrfs rw,noatime,compress=zstd,subvol=/$1 0 0"; done > "$mnt/etc/fstab"
	echo "UUID=$(blkid -s UUID -o value "$P1") /boot vfat rw,relatime,fmask=0077,dmask=0077 0 2" >> "$mnt/etc/fstab"
	[[ -s "$mnt/etc/locale.gen" ]] && sed -i 's/^#en_US.UTF-8/en_US.UTF-8/' "$mnt/etc/locale.gen"
	echo 'LANG=en_US.UTF-8' > "$mnt/etc/locale.conf"; echo bxos > "$mnt/etc/hostname"
	chroot_run systemctl enable NetworkManager >/dev/null 2>&1 || echo "copy: NetworkManager is not on the live system (the network is set up online)"
	# the hardware packages this machine wants that the live system does not have are installed online
	local missing=() p
	# shellcheck disable=SC2086 # a list of package names, checked in check_inputs
	for p in $EXTRA_PKGS; do chroot_run pacman -Q "$p" >/dev/null 2>&1 || missing+=("$p"); done
	install -d "$mnt/var/lib/bxos"
	local names=""; [[ ${#missing[@]} -gt 0 ]] && names=$(printf '"%s",' "${missing[@]}" | sed 's/,$//')
	printf '{"v":1,"by":"installer","reason":"offline","packages":[%s]}\n' "$names" > "$mnt/var/lib/bxos/finish-online.json"
	limine_conf
	echo "copy: $(chroot_run pacman -Q | wc -l) packages, $(df -h "$mnt" | tail -1 | awk '{print $3}') used${missing[*]:+; online later: ${missing[*]}}"
}

phase_install() {
	log "install: the normal BxOS install and bxos init --defaults, as $BUILD_USER"
	attach; mount_all
	echo "install: $(findmnt -n -o SOURCE "$mnt"), $(chroot_run pacman -Q | wc -l) packages"
	# pacstrap -K leaves the keyring empty when its gpg-agent dies with the container; populate it again (cheap when it is there). Every
	# keyring the image has: on aarch64 that is archlinuxarm (its packages) besides archlinux (Arch Linux ARM's base pulls it in)
	[[ -f "$mnt/usr/share/pacman/keyrings/$KEYRING.gpg" ]] || { echo "install: the image has no $KEYRING keyring" >&2; return 1; }
	chroot_run bash -c 'pacman-key --init >/dev/null 2>&1; pacman-key --populate >"/var/tmp/keyring.log" 2>&1; r=$?; gpgconf --homedir /etc/pacman.d/gnupg --kill all; exit $r' || { echo "install: pacman keyring: $(tail -3 "$mnt/var/tmp/keyring.log")" >&2; return 1; }
	rm -f "$mnt/var/tmp/keyring.log"
	[[ -f "$CA_FILE" ]] && { cp "$CA_FILE" "$mnt/etc/ca-certificates/trust-source/anchors/build-proxy.crt"; chroot_run update-ca-trust; }
	add_bxos_repo || return 1
	boot_snapshots || return 1
	if [[ "$EDITION" == try ]]; then guest_tools || return 1; else echo "install: no guest tools (edition $EDITION)"; fi
	if [[ -n "$EXTRA_PKGS" ]]; then
		# shellcheck disable=SC2086 # a list of package names, checked in check_inputs
		pac_retry chroot_run pacman -S --noconfirm --needed $EXTRA_PKGS >/dev/null || { echo "install: the hardware packages did not install ($EXTRA_PKGS)" >&2; return 1; }
		echo "install: hardware packages $EXTRA_PKGS"
	fi
	limine_conf
	id -u "$BUILD_USER" >/dev/null 2>&1 || true
	chroot_run bash -c "id -u $BUILD_USER >/dev/null 2>&1 || useradd -m -G wheel $BUILD_USER"
	printf '%s ALL=(ALL) NOPASSWD: ALL\nDefaults env_keep += "http_proxy https_proxy HTTP_PROXY HTTPS_PROXY no_proxy NO_PROXY"\n' "$BUILD_USER" > "$mnt/etc/sudoers.d/90-bxos-build"
	chmod 440 "$mnt/etc/sudoers.d/90-bxos-build"
	rm -rf "$mnt/var/tmp/bxos-src"; mkdir -p "$mnt/var/tmp/bxos-src"
	cp -a "$SRC/bootstrap" "$SRC/box.json" "$SRC/assets" "$SRC/packaging" "$mnt/var/tmp/bxos-src/"
	install -m 755 "$BXOS_BINARY" "$mnt/var/tmp/bxos-src/bxos"
	local mbenv=""
	if [[ -n "${MATCHBOX_FILE:-}" ]]; then install -m 755 "$MATCHBOX_FILE" "$mnt/var/tmp/bxos-src/matchbox"; mbenv="BXOS_MATCHBOX_FILE=/var/tmp/bxos-src/matchbox "; fi
	chroot_run chown -R "$BUILD_USER:$BUILD_USER" /var/tmp/bxos-src
	# AUR and PKGBUILD builds in the image make no -debug packages (they only hold debug symbols); finish removes this file again
	install -d "$mnt/etc/makepkg.conf.d"; printf 'OPTIONS+=(!debug)\n' > "$mnt/etc/makepkg.conf.d/90-bxos-image.conf"
	local inst=/var/tmp/bxos-src/bootstrap/install.sh
	# the stages web-install.sh runs, in its order, then the wizard with the defaults
	for st in "packages --yes" "toolchains --yes" "binary --yes --binary /var/tmp/bxos-src/bxos --force" "path --yes" "core --yes"; do
		log "install.sh $st"
		as_build "${REPO_ENV}${mbenv}bash $inst $st" > >(tee -a "$OUT/install.log" | tail -n 25) 2>&1 || { echo "install.sh $st failed (see $OUT/install.log)" >&2; return 1; }
	done
	local initcmd; initcmd=$(init_command)
	log "$initcmd"
	# downloads from the archive can time out; a second run only redoes what failed. ALLOW_INIT_FAILURES=1 keeps going (test images only)
	if ! as_build "${REPO_ENV}$initcmd" > >(tee -a "$OUT/init.log" | tail -n 40) 2>&1; then
		log "bxos init again (it failed once)"
		if ! as_build "${REPO_ENV}$initcmd" > >(tee -a "$OUT/init.log" | tail -n 40) 2>&1; then
			echo "bxos init failed (see $OUT/init.log)" >&2
			[[ "${ALLOW_INIT_FAILURES:-0}" == 1 ]] || return 1
			echo "install: ALLOW_INIT_FAILURES=1, going on" >&2
		fi
	fi
	log "the full OS marker package"
	as_build "cd /var/tmp/bxos-src/packaging/bxos-full-os && BXOS_EDITION=$EDITION BXOS_IMAGE=$IMAGE BXOS_SNAPSHOT=${SNAP//\//-} BXOS_IMAGE_BUILD=$IMAGE_BUILD BXOS_IMAGE_BUILT=$IMAGE_BUILT BXOS_IMAGE_COMMIT=$IMAGE_COMMIT BXOS_IMAGE_BXOS=$BXOS_BUILD PKGEXT=.pkg.tar.zst makepkg -f --noconfirm >/dev/null && sudo pacman -U --noconfirm ./bxos-full-os-*.pkg.tar.zst >/dev/null"
	chroot_run cat /usr/lib/bxos/full-os.json
	slim_packages || return 1
	echo "install: $(chroot_run pacman -Q | wc -l) packages, $(df -h "$mnt" | tail -1 | awk '{print $3}') used"
}

phase_skel() {
	log "skel: $BUILD_HOME becomes the template home"
	attach; mount_all
	local skel="$mnt/etc/skel" list="$mnt/usr/share/bxos/skel-paths.txt"
	# personal and machine-specific files never go into the template
	rsync -aHAX --delete --delete-excluded \
		--exclude=.cache/ --exclude=.ssh/ --exclude=.gnupg/ --exclude=.local/share/keyrings/ --exclude=.bash_history --exclude=.zsh_history \
		--exclude=.local/share/fish/fish_history --exclude=.local/state/bxos/logs/ --exclude=.cargo/registry/ --exclude=.cargo/git/ \
		--exclude=.npm/_cacache/ --exclude=.bvm/cache/ --exclude=.boxlang/cache/*.jsa --exclude=.lesshst --exclude=.sudo_as_admin_successful --exclude=.local/share/recently-used.xbel \
		"$mnt$BUILD_HOME/" "$skel/"
	# absolute links into the build home become relative, so they work in any home
	while IFS= read -r -d '' l; do
		local t; t=$(readlink "$l")
		if [[ "$t" == "$BUILD_HOME"/* ]]; then ln -sfnr "$skel${t#"$BUILD_HOME"}" "$l"; fi
	done < <(find "$skel" -type l -print0)
	# text files that name the build home get the placeholder, and are listed for first boot
	mkdir -p "$(dirname "$list")"; : > "$list"
	while IFS= read -r f; do
		sed -i "s#$BUILD_HOME#@BXOS_HOME@#g" "$f"
		echo "${f#"$skel"/}" >> "$list"
	done < <(grep -rlI -e "$BUILD_HOME" "$skel" 2>/dev/null)
	# git reflogs only record who cloned; the rest that names the build user (a socket path, say) gets @BXOS_USER@ for first boot
	find "$skel" -type d -path '*/.git/logs' -prune -exec rm -rf {} +
	while IFS= read -r f; do
		sed -i "s#$BUILD_USER#@BXOS_USER@#g" "$f"
		echo "${f#"$skel"/}" >> "$list"
	done < <(grep -rlI -e "$BUILD_USER" "$skel" 2>/dev/null)
	sort -u -o "$list" "$list"
	echo "skel: $(du -sh "$skel" | cut -f1), $(wc -l < "$list") files with @BXOS_HOME@ or @BXOS_USER@"
	{ echo "== the template home (/etc/skel), biggest folders"; du -xh --max-depth=3 "$skel" 2>/dev/null | sort -rh | head -30 | sed "s#$skel#~#"; echo; } > "$OUT/size-home.txt"
	# what still names the build user is a factory bug: list it and stop
	local left; left=$(grep -rl -e "$BUILD_USER" "$skel" 2>/dev/null || true)
	if [[ -n "$left" ]]; then echo "skel: these still name $BUILD_USER:"; echo "$left"; [[ "${ALLOW_LEFTOVERS:-0}" == 1 ]] || return 1; fi
}

# mac_boot (EDITION=mac, in finish): no GRUB; the asahi initramfs hook; m1n1/boot.bin on the ESP (m1n1 stage 2, the device trees,
# U-Boot; update-m1n1's pacman hook keeps it current); Asahi's own first-boot.service masked (it rewrites fstab for /boot/efi and runs
# update-grub); ours enabled; the pacman keyring and any SSH host keys removed, so each Mac makes its own on the first boot
mac_boot() {
	[[ "$EDITION" == mac ]] || return 0
	if compgen -G "$mnt/var/lib/pacman/local/grub-[0-9]*" >/dev/null; then echo "finish: grub is installed; the Mac image boots with Limine only" >&2; return 1; fi
	grep -q '^HOOKS=(base asahi ' "$mnt/etc/mkinitcpio.conf" || sed -i 's/^HOOKS=(base /HOOKS=(base asahi /' "$mnt/etc/mkinitcpio.conf" || return 1
	grep -q '^HOOKS=(base asahi ' "$mnt/etc/mkinitcpio.conf" || { echo "finish: mkinitcpio.conf has no HOOKS=(base ...) line for the asahi hook" >&2; return 1; }
	install -d "$mnt/boot/m1n1" || return 1
	chroot_run update-m1n1 /boot/m1n1/boot.bin > "$OUT/update-m1n1.log" 2>&1 || { echo "finish: update-m1n1 failed (see $OUT/update-m1n1.log)" >&2; return 1; }
	[[ -s "$mnt/boot/m1n1/boot.bin" ]] || { echo "finish: no m1n1/boot.bin on the boot partition" >&2; return 1; }
	ln -sfn /dev/null "$mnt/etc/systemd/system/first-boot.service" || return 1
	[[ -f "$mnt/usr/lib/systemd/system/bxos-mac-first-boot.service" ]] || { echo "finish: bxos-full-os has no bxos-mac-first-boot.service" >&2; return 1; }
	chroot_run systemctl enable bxos-mac-first-boot.service >/dev/null 2>&1 || { echo "finish: bxos-mac-first-boot.service could not be enabled" >&2; return 1; }
	chroot_run gpgconf --homedir /etc/pacman.d/gnupg --kill all >/dev/null 2>&1 || true
	rm -rf "$mnt/etc/pacman.d/gnupg"
	rm -f "$mnt"/etc/ssh/ssh_host_*key "$mnt"/etc/ssh/ssh_host_*key.pub
	echo "finish: Mac boot chain (m1n1, U-Boot, Limine, $KERNEL), Asahi's first-boot.service masked, keyring left for the first boot"
}
phase_finish() {
	log "finish: build user out, first boot in, bootloader"
	attach; mount_all
	chroot_run bash -c "userdel -r $BUILD_USER 2>/dev/null; rm -f /etc/sudoers.d/90-bxos-build; rm -rf /var/tmp/bxos-src /var/tmp/bxos-pkgs"
	# a build served from PKG_DIR: the image keeps the published repository
	if [[ -f "$mnt/etc/pacman.d/bxos-mirrorlist" ]]; then
		echo "Server = $PKG_URL/\$arch" > "$mnt/etc/pacman.d/bxos-mirrorlist"
		if [[ -s "$SRC/src/resources/keys/bxos-pkg.fpr" ]]; then sed -i '/^\[bxos\]/,/^\[/ s/^SigLevel = .*/SigLevel = Required DatabaseOptional/' "$mnt/etc/pacman.conf"; fi
	fi
	rm -f "$mnt/etc/ca-certificates/trust-source/anchors/build-proxy.crt"; chroot_run update-ca-trust
	# with the account gone, nothing in /etc may still name it (the "-" files are shadow's own backups)
	local left; left=$(grep -rlI -e "$BUILD_USER" "$mnt/etc" 2>/dev/null | grep -v -- '-$' || true)
	if [[ -n "$left" ]]; then echo "finish: these still name $BUILD_USER:"; echo "$left"; [[ "${ALLOW_LEFTOVERS:-0}" == 1 ]] || return 1; fi
	if [[ -f "$mnt/usr/lib/systemd/system/bxos-first-boot.service" ]]; then chroot_run systemctl enable bxos-first-boot.service; else echo "finish: no bxos-first-boot.service in this bxos (first boot stays manual)"; fi
	if [[ "$DEBUG" == 1 ]]; then chroot_run passwd -d root >/dev/null; echo "finish: DEBUG image, root has no password"; else chroot_run passwd -l root >/dev/null; fi
	chroot_run pacman -Scc --noconfirm >/dev/null 2>&1 || true
	boot_crypto || return 1
	mac_boot || return 1
	# autodetect would only keep the modules of the build machine; the first image boots on any VM (later kernels detect on the VM).
	# -S is ignored with -P (presets), so the kernel and image are named
	local kver; kver=$(ls "$mnt/usr/lib/modules" | head -1)
	chroot_run mkinitcpio -k "$kver" -g "/boot/$INITRAMFS_FILE" -S autodetect > "$OUT/mkinitcpio.log" 2>&1 || { echo "finish: mkinitcpio failed (see $OUT/mkinitcpio.log)" >&2; return 1; }
	rm -f "$mnt"/etc/machine-id; touch "$mnt/etc/machine-id"
	install -D -m 644 "$mnt/usr/share/limine/$EFI_FILE" "$mnt/boot/EFI/BOOT/$EFI_FILE"
	efi_entry || return 1
	# a new limine package brings a new loader: copy it to the ESP, as the first one was
	install -d "$mnt/etc/pacman.d/hooks"
	cat > "$mnt/etc/pacman.d/hooks/90-bxos-limine.hook" <<-H
	[Trigger]
	Operation = Install
	Operation = Upgrade
	Type = Package
	Target = limine

	[Action]
	Description = Copying the Limine loader to the boot partition
	When = PostTransaction
	Exec = /usr/bin/install -D -m 644 /usr/share/limine/$EFI_FILE /boot/EFI/BOOT/$EFI_FILE
	H
	[[ -s "$mnt/boot/$KERNEL_FILE" && -s "$mnt/boot/$INITRAMFS_FILE" ]] || { echo "finish: no kernel or initramfs on the boot partition" >&2; return 1; }
	rm -f "$mnt/etc/makepkg.conf.d/90-bxos-image.conf"
	echo "finish: $(df -h "$mnt" | tail -1 | awk '{print $3}') used"
	size_report || return 1
	sync
	# a real disk is done here (the installed system trims on its own schedule)
	[[ "$TARGET" == image ]] || return 0
	# the blocks of what the build deleted (the package cache, the build account, the sources) still hold their old bytes in the image file,
	# and zstd would ship them: fstrim tells the loop device they are free, which punches holes in the sparse file (they compress to nothing)
	if fstrim "$mnt" 2>/dev/null; then echo "finish: trimmed the free space"; else echo "finish: fstrim is not supported here; the image keeps the deleted blocks"; fi
	echo "finish: the image file holds $(du -h "$img" | cut -f1)"
}

# phase_screens (CI only, never in a published image): first boot answers itself from a file, so the image boots unattended to the desktop
# and Setup opens by itself at the first login (try/factory/screens.py takes the pictures). Account sam, with the password SCREENS_PASSWORD (the first login is automatic; Setup asks for it once).
phase_screens() {
	attach; mount_all
	install -d -m 700 "$mnt/etc/bxos-ci"
	# SCREENS_PASSWORD (CI makes one per run, lowercase hex): screens.py types it on Setup's password page; random when it is not given
	local pw="${SCREENS_PASSWORD:-}"; [[ -n "$pw" ]] || pw=$(head -c 18 /dev/urandom | base64 | tr -d '/+=')
	cat > "$mnt/etc/bxos-ci/first-boot.json" <<-J
	{"full_name":"Sam Demo","username":"sam","password":"$pw","password_again":"$pw","locale":"en_US.UTF-8","keyboard":"us","timezone":"UTC","hostname":"bxos","git_name":"Sam Demo","git_email":"sam@example.com","ssh_key":"no","git_signing":"no"}
	J
	chmod 600 "$mnt/etc/bxos-ci/first-boot.json"
	# the packages of the image as built: Setup installs more at the first login, so first-use-check.sh reads "in the image" from this list
	chroot_run pacman -Qq > "$mnt/etc/bxos-ci/image-packages.txt" || { echo "screens: could not list the image's packages" >&2; exit 1; }
	install -d "$mnt/etc/systemd/system/bxos-first-boot.service.d"
	printf '[Service]\nExecStart=\nExecStart=/usr/local/bin/bxos first-boot --answers=/etc/bxos-ci/first-boot.json\n' > "$mnt/etc/systemd/system/bxos-first-boot.service.d/screens.conf"
	# the first login is automatic, as `bxos login autologin on` would write it (greetd runs initial_session once, at its first start)
	local cmd; cmd=$(sed -n 's/^Exec=//p' "$mnt/usr/share/wayland-sessions/bxos.desktop" 2>/dev/null | head -1)
	[[ -n "$cmd" ]] || cmd="uwsm start -e -D Hyprland hyprland.desktop"
	[[ -f "$mnt/etc/greetd/config.toml" ]] || { echo "screens: no /etc/greetd/config.toml" >&2; exit 1; }
	grep -q '^\[initial_session\]' "$mnt/etc/greetd/config.toml" || printf '\n[initial_session]\ncommand = "%s"\nuser = "sam"\n' "$cmd" >> "$mnt/etc/greetd/config.toml"
	# after Setup, a tour opens each Security center page in turn (screens.py takes a picture of each when the tour says so, and security.mp4)
	install -d "$mnt/etc/systemd/user/graphical-session.target.wants" "$mnt/usr/local/bin"
	cat > "$mnt/usr/local/bin/bxos-ci-tour" <<-'T'
	#!/bin/bash
	# CI only: waits for Setup to finish (welcome-done, or 30 minutes: a Setup run with a failed step writes no marker), logging how its final
	# run goes every 30 seconds, then opens each Security center page. After 25 seconds on a page it logs "shot: PAGE" and keeps the page open
	# 5 seconds more: screens.py reads that line in the serial log and takes the picture then.
	export PATH="$HOME/.local/bin:/usr/local/bin:$PATH"
	say() { logger -t bxos-ci-tour "$*"; }
	# Setup's final run writes its step lines to apply.jsonl in the plugin's data folder, then reopens the panel (a reload closes it)
	setup_state() {
		local a shells
		shells=$(pgrep -c -f 'noctalia|quickshell' || true)
		a=$(find "$HOME/.local" "$HOME/.config" -name apply.jsonl -path '*setup*' 2>/dev/null | head -n 1)
		if [[ -n $a ]]; then
			say "setup: shell processes ${shells:-0}, apply.jsonl $(wc -l < "$a") lines, last: $(tail -n 1 "$a" | tr -d '\r' | cut -c1-200)"
		else
			say "setup: shell processes ${shells:-0}, no apply.jsonl"
		fi
	}
	m="$HOME/.local/state/bxos/welcome-done"
	for i in $(seq 1 360); do
		[[ -e $m ]] && break
		(( i % 6 == 0 )) && setup_state
		sleep 5
	done
	if [[ -e $m ]]; then say "setup: done"; else setup_state; say "setup: no welcome-done after 30 minutes"; fi
	sleep 20
	# how long each Security center read takes on this machine
	for c in "security overview" "security firewall status" "security exposure" "security baseline" "security disk status"; do
		s=$(date +%s%N); bxos $c --json >/dev/null 2>&1; e=$?
		say "time: bxos $c took $(( ($(date +%s%N) - s) / 1000000 )) ms, exit $e"
	done
	for p in overview profiles firewall guard agents traffic exposure disk malware vpn signin secrets privacy vulns policy timeline compliance; do
		say "page: $p"
		noctalia msg panel-open bxos/security:panel "$p" >/dev/null 2>&1 || say "page: $p did not open"
		sleep 25
		say "shot: $p"
		sleep 5
		noctalia msg panel-toggle bxos/security:panel >/dev/null 2>&1 || true
		sleep 3
	done
	say "done"
	T
	chmod 755 "$mnt/usr/local/bin/bxos-ci-tour"
	# the installs on first use (screens.py runs it as root after the tour)
	install -D -m 755 "$SRC/try/factory/first-use-check.sh" "$mnt/usr/local/sbin/bxos-ci-first-use"
	# the tour's lines reach the serial console (screens.py keeps it as serial.log)
	install -d "$mnt/etc/systemd/journald.conf.d"
	printf '[Journal]\nForwardToConsole=yes\nTTYPath=/dev/ttyS0\nMaxLevelConsole=info\n' > "$mnt/etc/systemd/journald.conf.d/bxos-ci.conf"
	printf '[Unit]\nDescription=BxOS CI Security center tour\nAfter=graphical-session.target\n\n[Service]\nType=oneshot\nExecStart=/usr/local/bin/bxos-ci-tour\n\n[Install]\nWantedBy=graphical-session.target\n' > "$mnt/etc/systemd/user/bxos-ci-tour.service"
	ln -sf ../bxos-ci-tour.service "$mnt/etc/systemd/user/graphical-session.target.wants/bxos-ci-tour.service"
	echo "screens: first boot answers itself (a CI image for screenshots; never publish it)"
}

# image_channel: snapshot for a snapshot image (X.Y.Z-snapshot), stable for a release (try/factory/plan.sh names them the same way)
image_channel() { if [[ "$IMAGE" == *-snapshot ]]; then echo snapshot; else echo stable; fi; }
# package_list: name version repository for every installed package, sorted; the repository from the sync databases, "local" for
# what the build made itself (AUR builds, bxos-full-os)
# The Mac image leaves no pacman keyring (mac_boot: each Mac makes its own at first boot), so the sync databases cannot be checked here:
# -Sl reads them with a copy of pacman.conf that sets SigLevel = Never. It only reads repository names; nothing is installed with it.
# The copy is in /var/tmp: arch-chroot mounts an empty tmpfs on /tmp and /run, which would hide it.
package_list() {
	local sl q rc conf=/var/tmp/bxos-package-list.conf
	sed -E 's/^[[:space:]]*SigLevel[[:space:]]*=.*/SigLevel = Never/' "$mnt/etc/pacman.conf" > "$mnt$conf" || return 1
	sl=$(chroot_run pacman --config "$conf" -Sl); rc=$?
	rm -f "$mnt$conf"
	[[ $rc -eq 0 ]] || return 1
	q=$(chroot_run pacman -Q) || return 1
	awk 'NR == FNR { repo[$2] = $1; next } { print $1, $2, ($1 in repo ? repo[$1] : "local") }' <(printf '%s\n' "$sl") <(printf '%s\n' "$q") | LC_ALL=C sort
}
# shrink_root FILE: the root btrfs shrunk to its smallest size plus room for the first boot (MAC_ROOT_ROOM_MB, default 1024), then the
# partition's first bytes up to that size copied to FILE. Asahi's installer writes FILE to a bigger partition; the first boot grows it.
shrink_root() {
	local file=$1 min size room=$(( ${MAC_ROOT_ROOM_MB:-1024} * 1048576 )) try
	mount -o compress=zstd,noatime "$P2" "$mnt" || return 1
	for try in 1 2 3 4; do
		min=$(btrfs inspect-internal min-dev-size "$mnt" | awk '{print $1}') || min=""
		[[ "$min" =~ ^[0-9]+$ ]] || { umount "$mnt"; echo "package: btrfs could not say its smallest size" >&2; return 1; }
		size=$(( (min + room * try + 1048575) / 1048576 * 1048576 ))
		btrfs filesystem resize "$size" "$mnt" >/dev/null 2>&1 && break
		(( try < 4 )) || { umount "$mnt"; echo "package: btrfs would not shrink to $size bytes" >&2; return 1; }
	done
	sync; umount "$mnt" || return 1
	dd if="$P2" of="$file" bs=1M count=$(( size / 1048576 )) conv=sparse status=none || return 1
	echo "package: root.img $(( size / 1048576 )) MiB (btrfs needs $(( min / 1048576 )) MiB)"
}
# phase_package (EDITION=mac, after finish): the release checks on the finished system, then the package for Asahi's installer in
# $OUT/mac (try/factory/mac-package.bxs run with PACKAGE_MATCHBOX, COMMAND-CONTRACT 13.98): the ESP as a tree, the root shrunk to root.img, installer_data.json,
# IMAGE, PACKAGES and BUILD
phase_package() {
	[[ "$EDITION" == mac ]] || { echo "package: only for EDITION=mac" >&2; return 1; }
	log "package: release checks, then the Mac package in $OUT/mac"
	attach; mount_all
	local pk="$SRC/try/factory/mac-package.bxs" stage="$OUT/mac-stage" root_uuid esp_uuid mb="${PACKAGE_MATCHBOX:-matchbox}"
	command -v "$mb" >/dev/null || { echo "package: no MatchBox at '$mb' (set PACKAGE_MATCHBOX)" >&2; return 1; }
	root_uuid=$(blkid -s UUID -o value "$P2"); esp_uuid=$(blkid -s UUID -o value "$P1")
	[[ "$(blkid -s TYPE -o value "$P2")" == btrfs ]] || { echo "package: the root is not plain btrfs" >&2; return 1; }
	rm -rf "$stage" "$OUT/mac"; mkdir -p "$stage/esp" "$OUT/mac"
	package_list > "$stage/PACKAGES" || { echo "package: pacman could not list the packages" >&2; return 1; }
	ROOT_UUID=$root_uuid ESP_UUID=$esp_uuid PACKAGES="$stage/PACKAGES" "$mb" "$pk" check "$mnt" "$mnt/boot" || return 1
	cp -r "$mnt/boot/." "$stage/esp/" || return 1
	release; attach
	shrink_root "$stage/root.img" || return 1
	IMAGE=$IMAGE CHANNEL=$(image_channel) COMMIT=$IMAGE_COMMIT BUILT=$IMAGE_BUILT ESP_UUID=$esp_uuid PACKAGES="$stage/PACKAGES" \
		"$mb" "$pk" pack "$stage/esp" "$stage/root.img" "$OUT/mac" || return 1
	rm -rf "$stage"
	ls -l "$OUT/mac"
}
# release: stops what the chroot left running (gpg-agent from pacman-key), flushes and unmounts, then frees this build's loop devices
release() {
	if mountpoint -q "$mnt"; then
		chroot_run gpgconf --homedir /etc/pacman.d/gnupg --kill all >/dev/null 2>&1 || true
		fuser -km "$mnt" >/dev/null 2>&1 || true
		sync; umount -R "$mnt"
	fi
	# a real disk's partitions belong to the caller (bxos installer apply closes LUKS and the disk after the last phase)
	[[ "$TARGET" == image ]] && { losetup -d "$P1" "$P2" 2>/dev/null || true; }
	trap - EXIT
}
[[ "${FACTORY_LIB:-0}" == 1 ]] && return 0
check_inputs || exit 2
host_setup
for p in "${phases[@]}"; do
	case "$p" in base | copy | install | skel | finish | screens | package) "phase_$p" ;; *) echo "unknown phase: $p" >&2; exit 2 ;; esac
	release
done
log "done: $(target_name)"
