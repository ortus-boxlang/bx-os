#!/usr/bin/env bash
# The BxOS live ISO (website/docs/try/live-iso-plan.md): archiso's releng profile plus the BxOS layer, built on this machine's CPU. Runs as root
# inside a privileged Arch container: archlinux on x86_64, Arch Linux ARM on aarch64 (scripts/alarm-container.sh).
#
#   build-iso.sh [PHASE...]   phases: host profile build (default: all three, in order)
#                               host     pacman and archiso on the build machine (archiso comes from Arch's mirror on aarch64)
#                               profile  the archiso profile in $PROFILE: releng plus try/iso/profile and the files below
#                               build    mkarchiso: $OUT/bxos-IMAGE-ARCH.iso
#   ISO_LIB=1 . build-iso.sh     loads the settings and functions only (tests/iso-profile-test.sh)
#
# What the BxOS layer adds to releng:
#   - packages: try/iso/profile/packages.any and packages.ARCH (all must exist; releng's own names this CPU lacks are dropped)
#   - the [bxos] repository in the build's pacman.conf (PKG_DIR, else PKG_URL)
#   - try/iso/profile/airootfs: bxos-installer-auto.service (COMMAND-CONTRACT 13.89) and the live user, both turned on
#   - the live user's desktop in /usr/share/bxos/live-home (`bxos live home`, run here with BXOS_BINARY: the BxOS look, the live bar,
#     the Welcome card), copied into /home/live at every boot
#   - the package mirror's week for this CPU in /opt/bxos/offline (`mirror.bxs offline`: indexes, every file of the week's list, the
#     pinned JDKs and Rust), with MIRROR_BASE=file:///opt/bxos/offline in installer.env, so an install needs no network; OFFLINE_MIRROR=0
#     leaves it out (a smaller ISO that downloads while it installs), OFFLINE_MIRROR=auto copies it only when the mirror has the week
#     (pull request builds, before the mirror's first run)
#   - /usr/local/bin/bxos (BXOS_BINARY), the factory in /usr/share/bxos/factory with installer.env (its settings for
#     `bxos installer apply`), the bx-os files the factory installs from in /usr/share/bxos/src, and with PKG_DIR the packages
#     themselves in /usr/share/bxos/packages/ARCH
#   - the BxOS boot splash (Plymouth, the theme `bxos setup boot` installs): the plymouth hook after udev in archiso's initramfs, the
#     theme in /usr/share/plymouth/themes/bxos, and "quiet splash" on every boot entry but the speech one (it needs the text console)
#   - NetworkManager runs the network (the Welcome card's Wi-Fi picker and online dot read it), with iwd as its Wi-Fi backend;
#     releng's systemd-networkd and its wait-online are turned off (systemd-resolved stays: NetworkManager uses it)
#   - every boot entry: cow_spacesize=1G (the factory's pacman runs on the live system) and the serial console last, so
#     `bxos-auto:` lines (journal+console) reach it; the boot menu waits one second
#   - aarch64: linux-aarch64, its /boot/Image copied where mkarchiso looks, and -Xbcj arm64 (I7-0 findings)
#
# Inputs (environment):
#   OUT=/out                  where the ISO, iso-report-ARCH.txt and mkarchiso-ARCH.log go
#   SRC=/src                  a bx-os checkout
#   BXOS_BINARY=/bxos         the bxos program for this CPU (the CI build)
#   MATCHBOX_BINARY=PATH      optional: the MatchBox program for this CPU, carried on the ISO so install.sh does not ask GitHub for it
#                             (the install gets it as MATCHBOX_FILE in installer.env)
#   PKG_URL=URL               the BxOS package repository; PKG_DIR=PATH a folder of fresh packages (this CPU's) used instead
#   SNAP=2026/12/01           the package mirror week (YYYY/MM/DD) the build and the installs read, written to installer.env;
#                             MIRROR_BASE=URL another mirror, or none for Arch's own servers (try/mirror/servers.sh)
#   IMAGE=1.0.0-snapshot      the ISO version (box.json plus -snapshot by default); IMAGE_COMMIT and BXOS_BUILD go to installer.env too
#   PROFILE=/var/tmp/bxos-iso-profile   where the profile is assembled; RELENG the profile it starts from
#   CA=/ca.crt                optional: a proxy CA trusted by the build machine only (never put in the ISO)
set -euo pipefail
OUT=${OUT:-/out}; SRC=${SRC:-/src}; BXOS_BINARY=${BXOS_BINARY:-/bxos}; MATCHBOX_BINARY=${MATCHBOX_BINARY:-}
ARCH=${ARCH:-$(uname -m)}
PKG_URL=${PKG_URL:-https://downloads.ortussolutions.com/ortussolutions/bxos/packages}; PKG_DIR=${PKG_DIR:-}
SNAP=${SNAP:-2026/12/01}; IMAGE=${IMAGE:-$(sed -n 's/^[[:space:]]*"version":[[:space:]]*"\([^"]*\)".*/\1/p' "$SRC/box.json" 2>/dev/null | head -1)-snapshot}
IMAGE_COMMIT=${IMAGE_COMMIT:-}; BXOS_BUILD=${BXOS_BUILD:-}
PROFILE=${PROFILE:-/var/tmp/bxos-iso-profile}; RELENG=${RELENG:-/usr/share/archiso/configs/releng}
ANY_REPO=${ANY_REPO:-/var/tmp/anyrepo}; BUILD_CONF=${BUILD_CONF:-/var/tmp/pacman-iso.conf}
# the paths on the live system (InstallerApply reads them)
LIVE_FACTORY=/usr/share/bxos/factory; LIVE_SRC=/usr/share/bxos/src; LIVE_PKGS=/usr/share/bxos/packages; LIVE_HOME=/usr/share/bxos/live-home
LIVE_MIRROR=/opt/bxos/offline
# the local copy of the package mirror needs MatchBox (mirror.bxs) and a mirror to copy
OFFLINE_MIRROR=${OFFLINE_MIRROR:-1}; [[ -n "$MATCHBOX_BINARY" && "${MIRROR_BASE:-}" != none ]] || OFFLINE_MIRROR=0
CA_FILE=${CA:-/ca.crt}
phases=("$@"); [[ ${#phases[@]} -gt 0 ]] || phases=(host profile build)

report() { mkdir -p "$OUT"; echo "$*" | tee -a "$OUT/iso-report-$ARCH.txt"; }
# serial_tty: the serial console's device for this CPU
serial_tty() { if [[ "$ARCH" == aarch64 ]]; then echo ttyAMA0; else echo ttyS0; fi; }
# kernel_words: what every boot entry gets; the serial console is the last console=, so it is /dev/console (journal+console)
kernel_words() { echo "cow_spacesize=1G console=tty0 console=$(serial_tty),115200"; }

# check_inputs: the settings make sense before anything is built
check_inputs() {
	[[ "$ARCH" == x86_64 || "$ARCH" == aarch64 ]] || { echo "iso: ARCH must be x86_64 or aarch64, not $ARCH" >&2; return 1; }
	[[ -f "$SRC/box.json" && -f "$SRC/try/factory/build-image.sh" ]] || { echo "iso: SRC=$SRC is not a bx-os checkout" >&2; return 1; }
	[[ -s "$BXOS_BINARY" ]] || { echo "iso: BXOS_BINARY=$BXOS_BINARY is missing" >&2; return 1; }
	[[ -z "$MATCHBOX_BINARY" || -s "$MATCHBOX_BINARY" ]] || { echo "iso: MATCHBOX_BINARY=$MATCHBOX_BINARY is missing" >&2; return 1; }
	[[ -z "$PKG_DIR" || -f "$PKG_DIR/bxos.db" ]] || { echo "iso: PKG_DIR=$PKG_DIR has no bxos.db" >&2; return 1; }
	[[ "$IMAGE" =~ ^[0-9A-Za-z.+-]+$ ]] || { echo "iso: IMAGE=$IMAGE is not a version" >&2; return 1; }
	[[ "$SNAP" =~ ^[0-9]{4}/[0-9]{2}/[0-9]{2}$ ]] || { echo "iso: SNAP=$SNAP is not YYYY/MM/DD" >&2; return 1; }
	return 0
}

# wanted: the BxOS layer's package names for this CPU, one per line
wanted() {
	local f
	for f in "$SRC/try/iso/profile/packages.any" "$SRC/try/iso/profile/packages.$ARCH"; do
		[[ -f "$f" ]] && sed 's/#.*//; s/[[:space:]]//g; /^$/d' "$f"
	done
	return 0
}

# bxos_repo_section: the [bxos] section of the build's pacman.conf, or nothing when the repository is not there (x86_64 only: the
# layer names no [bxos] package yet, so the build goes on). A local folder without a signed database is trusted for this build only.
bxos_repo_section() {
	local level="Optional TrustAll" server="$PKG_URL/\$arch"
	[[ -s "$SRC/src/resources/keys/bxos-pkg.fpr" ]] && level="Required DatabaseOptional"
	if [[ -n "$PKG_DIR" ]]; then
		server="file://$PKG_DIR"
		[[ -f "$PKG_DIR/bxos.db.sig" ]] || level="Optional TrustAll"
	elif ! curl -fsSI -m 20 -o /dev/null "$PKG_URL/$ARCH/bxos.db"; then
		echo "iso: the BxOS package repository is not published at $PKG_URL/$ARCH" >&2
		[[ "$ARCH" == x86_64 ]] || return 1
		return 0
	fi
	printf '\n[bxos]\nSigLevel = %s\nServer = %s\n' "$level" "$server"
}

# any_packages DIR: archiso, mkinitcpio-archiso and edk2-shell for Arch Linux ARM, which does not package them. They are "any"
# packages: they come from the x86_64 side of the package mirror (that week's extra index names the files), with the Arch Linux
# Archive for the same week as the safety net.
any_packages() {
	local dir=$1 tmp x f p db base=${MIRROR_BASE:-https://downloads.ortussolutions.com/ortussolutions/bxos/mirror}
	local archive="https://archive.archlinux.org/repos/$SNAP/extra/os/x86_64" indexes=() pools=()
	[[ "$base" == none ]] || { indexes+=("$base/arch/$SNAP/extra/os/x86_64/extra.db"); pools+=("$base/arch/pool"); }
	indexes+=("$archive/extra.db"); pools+=("$archive")
	tmp=$(mktemp -d); mkdir -p "$tmp/x" "$dir"
	for db in "${indexes[@]}"; do curl -fsSL --retry 3 -o "$tmp/extra.db" "$db" && break; done
	[[ -s "$tmp/extra.db" ]] || { echo "iso: no x86_64 extra index for $SNAP" >&2; return 1; }
	bsdtar -xf "$tmp/extra.db" -C "$tmp/x"
	for p in archiso mkinitcpio-archiso edk2-shell; do
		f=$(awk -v p="$p" 'FNR == 1 && n == p { print f } FNR == 1 { n = ""; f = "" } /^%NAME%$/ { getline n } /^%FILENAME%$/ { getline f } END { if (n == p) print f }' "$tmp"/x/*/desc | tail -1)
		[[ -n "$f" ]] || { echo "iso: $p is not in the x86_64 extra index for $SNAP" >&2; return 1; }
		for x in "${pools[@]}"; do curl -fsSL --retry 3 -o "$dir/$f" "$x/$f" && break; done
		[[ -s "$dir/$f" ]] || { echo "iso: could not download $f" >&2; return 1; }
	done
	rm -rf "$tmp"
}

# host_setup: the build machine's pacman (reading the package mirror), the BxOS package key, and archiso (any_packages on
# Arch Linux ARM, into a local repository the ISO also reads)
host_setup() {
	if [[ -f "$CA_FILE" ]]; then cp "$CA_FILE" /etc/ca-certificates/trust-source/anchors/build-proxy.crt && update-ca-trust; fi
	grep -q '^DisableSandbox' /etc/pacman.conf || sed -i '/^\[options\]/a DisableSandbox' /etc/pacman.conf
	# the build, mkarchiso included, reads the package mirror first (try/mirror/servers.sh)
	. "$SRC/try/mirror/servers.sh"; mirror_servers "$ARCH" "$SNAP" > /etc/pacman.d/mirrorlist
	pacman -Syu --noconfirm >/dev/null
	if [[ -s "$SRC/src/resources/keys/bxos-pkg.fpr" && -s "$SRC/src/resources/keys/bxos-pkg.asc" ]]; then
		# the archlinux container ships the keyring without its local signing key, which --lsign-key needs (--init makes it, once)
		pacman-key --init >/dev/null 2>&1
		pacman-key --add "$SRC/src/resources/keys/bxos-pkg.asc" >/dev/null
		pacman-key --lsign-key "$(tr -d '[:space:]' < "$SRC/src/resources/keys/bxos-pkg.fpr")" >/dev/null
	fi
	if [[ "$ARCH" == aarch64 ]]; then
		any_packages "$ANY_REPO" || return 1
		repo-add -q "$ANY_REPO/any.db.tar.gz" "$ANY_REPO"/*.pkg.tar.zst
		pacman -U --noconfirm --needed "$ANY_REPO"/archiso-*.pkg.tar.zst >/dev/null
	else
		pacman -S --noconfirm --needed archiso >/dev/null
	fi
	report "arch $ARCH, $(pacman -Q archiso)"
}

# add_kernel_words FILE...: the words at the end of each archiso kernel line (systemd-boot options, GRUB linux, syslinux APPEND)
add_kernel_words() {
	local words; words=$(kernel_words)
	sed -i -E "/archisobasedir/ s|\$| $words|" "$@"
}

# boot_splash PROFILE: the BxOS theme and plymouthd.conf in the live system, and the plymouth hook in archiso's initramfs
# live_network PROFILE: NetworkManager in place of releng's systemd-networkd (iwd stays on: it is NetworkManager's Wi-Fi backend here)
live_network() {
	local s="$1/airootfs/etc/systemd/system"
	[[ -d "$s" ]] || { echo "iso: no $s, look again" >&2; return 1; }
	rm -f "$s/multi-user.target.wants/systemd-networkd.service" "$s/sockets.target.wants/systemd-networkd.socket" \
		"$s/network-online.target.wants/systemd-networkd-wait-online.service" "$s/dbus-org.freedesktop.network1.service"
	install -d "$s/multi-user.target.wants" "$s/network-online.target.wants"
	ln -sf /usr/lib/systemd/system/NetworkManager.service "$s/multi-user.target.wants/NetworkManager.service"
	ln -sf /usr/lib/systemd/system/NetworkManager.service "$s/dbus-org.freedesktop.NetworkManager.service"
	ln -sf /usr/lib/systemd/system/NetworkManager-dispatcher.service "$s/dbus-org.freedesktop.nm-dispatcher.service"
	ln -sf /usr/lib/systemd/system/NetworkManager-wait-online.service "$s/network-online.target.wants/NetworkManager-wait-online.service"
	install -D -m 644 /dev/stdin "$1/airootfs/etc/NetworkManager/conf.d/bxos-live.conf" <<-'C'
	# BxOS live ISO (try/iso/build-iso.sh): iwd, which releng starts, is the Wi-Fi backend
	[device]
	wifi.backend=iwd
	C
}

boot_splash() {
	local P=$1 conf="$1/airootfs/etc/mkinitcpio.conf.d/archiso.conf" theme="$1/airootfs/usr/share/plymouth/themes/bxos"
	grep -qE '^HOOKS=\(base udev ' "$conf" 2>/dev/null || { echo "iso: archiso.conf's HOOKS does not start with base udev, look again" >&2; return 1; }
	grep -qE '^HOOKS=.* plymouth[ )]' "$conf" || sed -i -E '/^HOOKS=/ s/^HOOKS=\(base udev /HOOKS=(base udev plymouth /' "$conf"
	install -d "$theme"
	cp "$SRC/src/resources/templates/plymouth/bxos.plymouth" "$SRC/src/resources/templates/plymouth/bxos.script" "$SRC"/assets/plymouth/*.png "$theme/"
	install -d "$P/airootfs/etc/plymouth"
	printf '[Daemon]\nTheme=bxos\nShowDelay=0\n' > "$P/airootfs/etc/plymouth/plymouthd.conf"
}

# make_profile: releng copied to $PROFILE with the BxOS layer on top (no network, no root needed: tests run it)
make_profile() {
	local P=$PROFILE pk
	rm -rf "$P"; cp -r "$RELENG" "$P"
	pk="$P/packages.$ARCH"
	# the build's pacman.conf: releng's on x86_64; the build machine's own on Arch Linux ARM (its repositories) plus the "any" one
	if [[ "$ARCH" == aarch64 ]]; then
		cp "${HOST_PACMAN_CONF:-/etc/pacman.conf}" "$P/pacman.conf"
		grep -q '^DisableSandbox' "$P/pacman.conf" || sed -i 's/^\[options\]/[options]\nDisableSandbox/' "$P/pacman.conf"
		printf '\n[any]\nSigLevel = Optional TrustAll\nServer = file://%s\n' "$ANY_REPO" >> "$P/pacman.conf"
		sed -i 's/^linux$/linux-aarch64/; /^linux-dtbs$/d' "$pk"
		# releng packs the image with -Xbcj x86,arm64; Arch Linux ARM's kernel cannot decode the x86 blocks (it panicked in I7-0)
		sed -i "s/'-Xbcj' 'x86,arm64'/'-Xbcj' 'arm64'/" "$P/profiledef.sh"
		grep -q "'-Xbcj' 'arm64'" "$P/profiledef.sh" || { echo "iso: profiledef.sh's -Xbcj option changed upstream, look again" >&2; return 1; }
		install -d "$P/airootfs/etc/pacman.d/hooks"
		cat > "$P/airootfs/etc/pacman.d/hooks/00-vmlinuz.hook" <<-'H'
		# remove from airootfs!
		[Trigger]
		Operation = Install
		Operation = Upgrade
		Type = Package
		Target = linux-aarch64
		[Action]
		Description = Copying /boot/Image to /boot/vmlinuz-linux for mkarchiso...
		When = PostTransaction
		Exec = /bin/cp /boot/Image /boot/vmlinuz-linux
		H
	fi
	bxos_repo_section >> "$P/pacman.conf"
	{ cat "$pk"; wanted; } | sed '/^#/d; /^$/d' | sort -u > "$pk.new" && mv "$pk.new" "$pk"

	# boot entries: the kernel words, and a one-second menu
	local entries
	mapfile -t entries < <(grep -rl 'archisobasedir' "$P/efiboot" "$P/grub" "$P/syslinux" 2>/dev/null || true)
	[[ ${#entries[@]} -gt 0 ]] || { echo "iso: no boot entries with archisobasedir in $P" >&2; return 1; }
	# the splash on every entry but the speech one (accessibility=on reads the text console aloud); before the console words, which stay last
	sed -i -E '/archisobasedir/ { /accessibility=on/! s|$| quiet splash| }' "${entries[@]}"
	add_kernel_words "${entries[@]}"
	[[ -f "$P/efiboot/loader/loader.conf" ]] && sed -i 's/^timeout .*/timeout 1/' "$P/efiboot/loader/loader.conf"

	# the live user on tty1, and the BxOS units
	sed -i 's/--autologin root/--autologin live/' "$P/airootfs/etc/systemd/system/getty@tty1.service.d/autologin.conf"
	cp -r "$SRC/try/iso/profile/airootfs/." "$P/airootfs/"
	boot_splash "$P" || return 1
	live_network "$P" || return 1
	install -d "$P/airootfs/etc/systemd/system/multi-user.target.wants"
	local unit
	for unit in bxos-live-user.service bxos-installer-auto.service; do
		ln -sf "../$unit" "$P/airootfs/etc/systemd/system/multi-user.target.wants/$unit"
	done
	# the live user's desktop (`bxos live home`, COMMAND-CONTRACT 13.92): bxos-live-user copies it into /home/live at every boot
	rm -rf "$P/airootfs$LIVE_HOME"
	# BXOS_BINARY may come without its execute bit (a CI artifact, mounted read-only): run a mode-755 copy outside the profile
	local runner; runner=$(mktemp -d)/bxos
	install -m 755 "$BXOS_BINARY" "$runner"
	BXOS_ASSETS_DIR="$SRC/assets" "$runner" live home --target="$P/airootfs$LIVE_HOME" --wallpapers="$SRC/assets/wallpapers" >/dev/null || { echo "iso: bxos live home failed" >&2; return 1; }
	rm -rf "$(dirname "$runner")"
	[[ -s "$P/airootfs$LIVE_HOME/.config/hypr/hyprland.lua" ]] || { echo "iso: bxos live home wrote no hyprland.lua" >&2; return 1; }
	# the live system's own files (releng's and the ones above): an offline install (the factory's copy phase) leaves them out of the new
	# system. The account files stay: the factory and apply change them in place
	live_only > "$P/live-only.txt"
	install -D -m 644 "$P/live-only.txt" "$P/airootfs/usr/share/bxos/live-only.txt"

	# bxos, the factory and its settings, the sources it installs from, and with PKG_DIR the packages
	install -D -m 755 "$BXOS_BINARY" "$P/airootfs/usr/local/bin/bxos"
	install -D -m 644 "$SRC/try/factory/build-image.sh" "$P/airootfs$LIVE_FACTORY/build-image.sh"
	[[ -z "$MATCHBOX_BINARY" ]] || install -D -m 755 "$MATCHBOX_BINARY" "$P/airootfs$LIVE_FACTORY/matchbox"
	# the mirror copy first: it settles OFFLINE_MIRROR (auto), which installer.env reads
	offline_mirror || return 1
	installer_env > "$P/airootfs$LIVE_FACTORY/installer.env"
	install -d "$P/airootfs$LIVE_SRC/src/resources"
	cp -r "$SRC/bootstrap" "$SRC/box.json" "$SRC/assets" "$SRC/packaging" "$P/airootfs$LIVE_SRC/"
	# the factory reads its base package list and the package mirror's Server lines from the checkout
	install -D -m 644 "$SRC/try/factory/base-packages.txt" "$P/airootfs$LIVE_SRC/try/factory/base-packages.txt"
	install -D -m 644 "$SRC/try/mirror/servers.sh" "$P/airootfs$LIVE_SRC/try/mirror/servers.sh"
	[[ -d "$SRC/src/resources/keys" ]] && cp -r "$SRC/src/resources/keys" "$P/airootfs$LIVE_SRC/src/resources/"
	if [[ -n "$PKG_DIR" ]]; then install -d "$P/airootfs$LIVE_PKGS/$ARCH" && cp -a "$PKG_DIR"/. "$P/airootfs$LIVE_PKGS/$ARCH/"; fi

	# mkarchiso copies airootfs without its modes: the programs are listed
	local perm='  ["/usr/local/bin/bxos"]="0:0:755"\n  ["/usr/local/bin/bxos-live-user"]="0:0:755"\n  ["/etc/sudoers.d/bxos-live"]="0:0:440"\n'
	[[ -z "$MATCHBOX_BINARY" ]] || perm+="  [\"$LIVE_FACTORY/matchbox\"]=\"0:0:755\"\\n"
	grep -q '^file_permissions=(' "$P/profiledef.sh" || { echo "iso: profiledef.sh has no file_permissions, look again" >&2; return 1; }
	sed -i "s|^file_permissions=(|file_permissions=(\n$perm|" "$P/profiledef.sh"
	sed -i "s/^iso_name=.*/iso_name=\"bxos\"/; s/^iso_label=.*/iso_label=\"BXOS_$(date -u +%Y%m)\"/; s/^iso_version=.*/iso_version=\"$IMAGE\"/" "$P/profiledef.sh"
}

# offline_mirror: this CPU's week of the package mirror in the ISO (OFFLINE_MIRROR=1), so installs read it with no network
offline_mirror() {
	local base=${MIRROR_BASE:-https://downloads.ortussolutions.com/ortussolutions/bxos/mirror} runner folder=arch
	[[ "$ARCH" == aarch64 ]] && folder=archlinuxarm
	if [[ "$OFFLINE_MIRROR" == auto ]]; then
		if curl -fsSI -m 30 -o /dev/null "$base/$folder/lists/${SNAP//\//-}.txt"; then OFFLINE_MIRROR=1
		else OFFLINE_MIRROR=0; report "offline mirror: the mirror has no week $SNAP yet, left out"; return 0; fi
	fi
	[[ "$OFFLINE_MIRROR" == 1 ]] || { report "offline mirror: left out"; return 0; }
	# like BXOS_BINARY, MATCHBOX_BINARY may come without its execute bit: run a mode-755 copy
	runner=$(mktemp -d)/matchbox; install -m 755 "$MATCHBOX_BINARY" "$runner"
	"$runner" "$SRC/scripts/mirror.bxs" offline --arch="$ARCH" --date="$SNAP" --base="$base" \
		--list="$SRC/try/mirror/files.json" --out="$P/airootfs$LIVE_MIRROR" || { echo "iso: the offline mirror copy failed" >&2; return 1; }
	rm -rf "$(dirname "$runner")"
	report "offline mirror: $(du -sm "$P/airootfs$LIVE_MIRROR" | cut -f1) MiB in $LIVE_MIRROR (week $SNAP)"
}

# live_only: the files of the profile's airootfs, one path per line from the top (etc/motd), the account files left out
live_only() {
	(cd "$P/airootfs" && find . \( -type f -o -type l \) ! -path ./etc/passwd ! -path ./etc/shadow ! -path ./etc/group ! -path ./etc/gshadow | sed 's#^\./##' | LC_ALL=C sort)
	# the ISO's copy of the package mirror (offline_mirror, made after this list) is for the install, never part of it
	echo "${LIVE_MIRROR#/}"
}

# installer_env: the factory settings the live system's `bxos installer apply` passes on (KEY=VALUE; InstallerApply.parseEnv)
installer_env() {
	echo "# The BxOS live ISO's factory settings (try/iso/build-iso.sh): read by bxos installer apply, passed to build-image.sh"
	echo "SNAP=$SNAP"
	echo "IMAGE=$IMAGE"
	# PKG_URL always: an install from bundled packages (PKG_DIR) still points the new system at it for updates
	echo "PKG_URL=$PKG_URL"
	[[ -n "$PKG_DIR" ]] && echo "PKG_DIR=$LIVE_PKGS/$ARCH"
	[[ -n "$IMAGE_COMMIT" ]] && echo "IMAGE_COMMIT=$IMAGE_COMMIT"
	[[ -n "$BXOS_BUILD" ]] && echo "BXOS_BUILD=$BXOS_BUILD"
	# the MatchBox on the ISO: install.sh uses it (BXOS_MATCHBOX_FILE) and does not ask GitHub, which CI runners and offline installs cannot count on
	[[ -n "$MATCHBOX_BINARY" ]] && echo "MATCHBOX_FILE=$LIVE_FACTORY/matchbox"
	# the ISO's own copy of the package mirror: the factory reads it first (try/mirror/servers.sh), upstream only for what it lacks
	[[ "$OFFLINE_MIRROR" == 1 ]] && echo "MIRROR_BASE=file://$LIVE_MIRROR"
	return 0
}

# check_packages: every BxOS layer name must exist in the build's repositories; releng's own names this CPU lacks are dropped
check_packages() {
	local pk="$PROFILE/packages.$ARCH" p missing=() dropped=() keep=() ours
	ours=" $(wanted | tr '\n' ' ') "
	pacman --config "$BUILD_CONF" -Sy >/dev/null
	while IFS= read -r p; do
		if pacman --config "$BUILD_CONF" -Si "$p" >/dev/null 2>&1; then keep+=("$p")
		elif [[ "$ours" == *" $p "* ]]; then missing+=("$p")
		else dropped+=("$p"); fi
	done < "$pk"
	[[ ${#dropped[@]} -eq 0 ]] || report "releng packages not in this CPU's repositories (dropped): ${dropped[*]}"
	[[ ${#missing[@]} -eq 0 ]] || { report "BxOS packages not in this CPU's repositories: ${missing[*]}"; return 1; }
	printf '%s\n' "${keep[@]}" > "$pk"
	report "packages: ${#keep[@]}"
}

# build_iso: mkarchiso on the profile
build_iso() {
	local work=/var/tmp/archiso-work t0=$SECONDS iso="$OUT/bxos-$IMAGE-$ARCH.iso"
	cp "$PROFILE/pacman.conf" "$BUILD_CONF"
	check_packages
	rm -rf "$work" "$OUT/iso"
	if mkarchiso -v -C "$BUILD_CONF" -w "$work" -o "$OUT/iso" "$PROFILE" > "$OUT/mkarchiso-$ARCH.log" 2>&1; then
		mv "$OUT/iso"/*.iso "$iso"; rmdir "$OUT/iso"
		report "ISO: $iso, $(du -m "$iso" | cut -f1) MiB, built in $(( (SECONDS - t0) / 60 )) min"
		(cd "$OUT" && sha256sum "$(basename "$iso")" > "$(basename "$iso").sha256")
	else
		report "mkarchiso failed after $(( (SECONDS - t0) / 60 )) min:"; tail -30 "$OUT/mkarchiso-$ARCH.log" | tee -a "$OUT/iso-report-$ARCH.txt"
		return 1
	fi
}

[[ "${ISO_LIB:-0}" == 1 ]] && return 0

[[ "$ARCH" == "$(uname -m)" ]] || { echo "iso: builds on its own CPU only (ARCH=$ARCH on $(uname -m))" >&2; exit 2; }
check_inputs || exit 2
mkdir -p "$OUT"; : > "$OUT/iso-report-$ARCH.txt"
for phase in "${phases[@]}"; do
	case "$phase" in
		host) host_setup ;;
		profile) make_profile; report "profile: $PROFILE" ;;
		build) build_iso ;;
		*) echo "iso: unknown phase $phase (host, profile, build)" >&2; exit 2 ;;
	esac
done
