#!/usr/bin/env bash
# The live ISO's profile (try/iso/build-iso.sh, ISO_LIB=1) built on a small fake releng: the BxOS packages, the [bxos] repository,
# the serial console last on every boot entry, the live user and the unattended install turned on, bxos and the factory with its
# settings on the live system, the aarch64 fixes, and the package check (BxOS names must exist, releng's may be dropped).
# Usage: iso-profile-test.sh [binary] (the binary is only copied into the profile)
. "$(dirname "$0")/lib/harness.sh"

# a releng with the parts make_profile touches (archiso 92's layout)
fake_releng() {
	local r="$tmp/releng"; rm -rf "$r"
	mkdir -p "$r/efiboot/loader/entries" "$r/grub" "$r/syslinux" "$r/airootfs/etc/systemd/system/getty@tty1.service.d" "$r/airootfs/etc/mkinitcpio.conf.d"
	printf 'HOOKS=(base udev microcode modconf memdisk archiso archiso_loop_mnt archiso_pxe_common block filesystems keyboard)\nCOMPRESSION="xz"\n' > "$r/airootfs/etc/mkinitcpio.conf.d/archiso.conf"
	printf 'title Arch speech\nlinux /arch/boot/x86_64/vmlinuz-linux\noptions archisobasedir=arch archisosearchuuid=X accessibility=on\n' > "$r/efiboot/loader/entries/03-archiso-speech-linux.conf"
	printf 'base\nlinux\nlinux-dtbs\nsyslinux\nmemtest86+\n' > "$r/packages.x86_64"; cp "$r/packages.x86_64" "$r/packages.aarch64"
	cat > "$r/profiledef.sh" <<-'P'
	iso_name="archlinux"
	iso_label="ARCH_202612"
	iso_version="2026.12.01"
	airootfs_image_tool_options=('-comp' 'xz' '-Xbcj' 'x86,arm64' '-b' '1M')
	file_permissions=(
	  ["/etc/shadow"]="0:0:400"
	)
	P
	printf '[options]\nHoldPkg = pacman\n\n[core]\nInclude = /etc/pacman.d/mirrorlist\n' > "$r/pacman.conf"
	printf 'title Arch\nlinux /arch/boot/x86_64/vmlinuz-linux\noptions archisobasedir=arch archisosearchuuid=X\n' > "$r/efiboot/loader/entries/01-archiso-linux.conf"
	printf 'title Shell\nefi /shellx64.efi\n' > "$r/efiboot/loader/entries/02-shell.conf"
	printf 'timeout 15\ndefault 01-archiso-linux.conf\n' > "$r/efiboot/loader/loader.conf"
	printf 'menuentry "Arch" {\n    linux /arch/boot/x86_64/vmlinuz-linux archisobasedir=arch archisosearchuuid=X\n}\n' > "$r/grub/grub.cfg"
	printf 'LABEL arch\nAPPEND archisobasedir=arch archisosearchuuid=X\n' > "$r/syslinux/archiso_sys-linux.cfg"
	# releng's network: systemd-networkd and iwd
	local s="$r/airootfs/etc/systemd/system"
	mkdir -p "$s/multi-user.target.wants" "$s/sockets.target.wants" "$s/network-online.target.wants"
	ln -s /usr/lib/systemd/system/systemd-networkd.service "$s/multi-user.target.wants/systemd-networkd.service"
	ln -s /usr/lib/systemd/system/iwd.service "$s/multi-user.target.wants/iwd.service"
	ln -s /usr/lib/systemd/system/systemd-networkd.socket "$s/sockets.target.wants/systemd-networkd.socket"
	ln -s /usr/lib/systemd/system/systemd-networkd-wait-online.service "$s/network-online.target.wants/systemd-networkd-wait-online.service"
	ln -s /usr/lib/systemd/system/systemd-networkd.service "$s/dbus-org.freedesktop.network1.service"
	printf '[Service]\nExecStart=-/sbin/agetty -o "-p -f -- \\\\u" --noclear --autologin root - $TERM\n' > "$r/airootfs/etc/systemd/system/getty@tty1.service.d/autologin.conf"
	echo "$r"
}
# iso KEY=VALUE... -- FUNCTION...: build-iso.sh's functions with the test's settings (curl is never reached: PKG_DIR or a stub)
iso() {
	local envs=()
	while [[ "$1" != -- ]]; do envs+=("$1"); shift; done; shift
	env "${envs[@]}" bash -c '. "$1/try/iso/build-iso.sh"; shift; for f in "$@"; do $f; done' _ "$root" "$@"
}
fake=$(fake_releng)
# a fake bxos: `live home --target=DIR` writes a hyprland.lua, as the real one does
cat > "$tmp/bxos" <<'B'
#!/bin/sh
# fake bxos
if [ "$1 $2" = "live home" ]; then
	for a in "$@"; do case "$a" in --target=*) t=${a#--target=} ;; esac; done
	mkdir -p "$t/.config/hypr" && echo '-- live' > "$t/.config/hypr/hyprland.lua"
fi
B
chmod 644 "$tmp/bxos"  # as CI's artifact arrives: no execute bit (build-iso.sh runs a mode-755 copy)
mkdir -p "$tmp/pkgs"; : > "$tmp/pkgs/bxos.db"; : > "$tmp/pkgs/ghostty-1-1-x86_64.pkg.tar.zst"
common=(ISO_LIB=1 SRC="$root" OUT="$tmp/out" BXOS_BINARY="$tmp/bxos" RELENG="$fake" PATH="$PATH")

# x86_64 with a local package folder
P="$tmp/p64"
iso "${common[@]}" ARCH=x86_64 PROFILE="$P" PKG_DIR="$tmp/pkgs" PKG_URL=https://example.com/bxos IMAGE=1.2.3-snapshot -- check_inputs make_profile >/dev/null || fail 'make_profile (x86_64) failed'
for p in base linux hyprland noctalia limine cryptsetup efibootmgr arch-install-scripts socat; do
	grep -qx "$p" "$P/packages.x86_64" || fail "packages.x86_64 lacks $p"
done
[[ "$(grep -c . "$P/packages.x86_64")" == "$(sort -u "$P/packages.x86_64" | grep -c .)" ]] || fail 'packages.x86_64 has duplicates'
grep -q '^#' "$P/packages.x86_64" && fail 'packages.x86_64 keeps comments'
grep -A2 '^\[bxos\]' "$P/pacman.conf" | grep -qx "Server = file://$tmp/pkgs" || fail "[bxos] does not read PKG_DIR: $(cat "$P/pacman.conf")"
grep -A1 '^\[bxos\]' "$P/pacman.conf" | grep -qx 'SigLevel = Optional TrustAll' || fail 'an unsigned local folder is trusted for the build only'
for f in "$P/efiboot/loader/entries/01-archiso-linux.conf" "$P/grub/grub.cfg" "$P/syslinux/archiso_sys-linux.cfg"; do
	line=$(grep archisobasedir "$f")
	[[ "$line" == *"cow_spacesize=1G console=tty0 console=ttyS0,115200" ]] || fail "the serial console is not last in $f: $line"
done
for f in "$P/efiboot/loader/entries/01-archiso-linux.conf" "$P/grub/grub.cfg" "$P/syslinux/archiso_sys-linux.cfg"; do
	grep archisobasedir "$f" | grep -q ' quiet splash cow_spacesize' || fail "the boot splash is not asked for in $f"
done
speech=$(grep archisobasedir "$P/efiboot/loader/entries/03-archiso-speech-linux.conf")
[[ "$speech" != *splash* && "$speech" != *quiet* && "$speech" == *"console=ttyS0,115200" ]] || fail "the speech entry keeps the text console: $speech"
grep -qx 'HOOKS=(base udev plymouth microcode modconf memdisk archiso archiso_loop_mnt archiso_pxe_common block filesystems keyboard)' "$P/airootfs/etc/mkinitcpio.conf.d/archiso.conf" || fail "plymouth is not after udev: $(cat "$P/airootfs/etc/mkinitcpio.conf.d/archiso.conf")"
for f in bxos.plymouth bxos.script logo.png glow.png dot.png; do [[ -s "$P/airootfs/usr/share/plymouth/themes/bxos/$f" ]] || fail "the splash theme lacks $f"; done
grep -qx 'Theme=bxos' "$P/airootfs/etc/plymouth/plymouthd.conf" || fail 'plymouthd.conf does not pick the BxOS theme'
grep -qx plymouth "$P/packages.x86_64" || fail 'packages.x86_64 lacks plymouth'
grep -qx archlinuxarm-keyring "$P/packages.x86_64" && fail 'x86_64 has no archlinuxarm-keyring'
grep -q 'usr/share/plymouth/themes/bxos/bxos.script' "$P/live-only.txt" || fail 'the splash theme is not live-only'
# the network: NetworkManager (with wait-online) in place of systemd-networkd; iwd stays as its Wi-Fi backend
sd="$P/airootfs/etc/systemd/system"
for l in multi-user.target.wants/systemd-networkd.service sockets.target.wants/systemd-networkd.socket network-online.target.wants/systemd-networkd-wait-online.service dbus-org.freedesktop.network1.service; do
	[[ -e "$sd/$l" || -L "$sd/$l" ]] && fail "releng's systemd-networkd is still on: $l"
done
[[ "$(readlink "$sd/multi-user.target.wants/NetworkManager.service")" == /usr/lib/systemd/system/NetworkManager.service ]] || fail 'NetworkManager is not turned on'
[[ "$(readlink "$sd/network-online.target.wants/NetworkManager-wait-online.service")" == /usr/lib/systemd/system/NetworkManager-wait-online.service ]] || fail 'network-online does not wait for NetworkManager (the auto installer needs the network)'
[[ -L "$sd/dbus-org.freedesktop.NetworkManager.service" && -L "$sd/dbus-org.freedesktop.nm-dispatcher.service" ]] || fail "NetworkManager's D-Bus names are not linked"
[[ -L "$sd/multi-user.target.wants/iwd.service" ]] || fail 'iwd (the Wi-Fi backend) was turned off'
grep -qx 'wifi.backend=iwd' "$P/airootfs/etc/NetworkManager/conf.d/bxos-live.conf" || fail 'NetworkManager does not use iwd for Wi-Fi'
grep -qx networkmanager "$P/packages.x86_64" || fail 'packages.x86_64 lacks networkmanager'
grep -q 'etc/NetworkManager/conf.d/bxos-live.conf' "$P/live-only.txt" || fail 'the live network setting is not live-only'
odd=$(fake_releng); sed -i 's/^HOOKS=(base udev /HOOKS=(base systemd /' "$odd/airootfs/etc/mkinitcpio.conf.d/archiso.conf"
iso "${common[@]}" ARCH=x86_64 PROFILE="$tmp/odd" PKG_DIR="$tmp/pkgs" RELENG="$odd" -- make_profile >/dev/null 2>&1 && fail 'a releng whose HOOKS do not start with base udev is refused'
fake=$(fake_releng)
grep -q console "$P/efiboot/loader/entries/02-shell.conf" && fail 'the EFI shell entry has no kernel line to change'
grep -qx 'timeout 1' "$P/efiboot/loader/loader.conf" || fail 'the boot menu waits one second'
grep -q -- '--autologin live' "$P/airootfs/etc/systemd/system/getty@tty1.service.d/autologin.conf" || fail 'tty1 logs in the live user'
for u in bxos-live-user.service bxos-installer-auto.service; do
	[[ "$(readlink "$P/airootfs/etc/systemd/system/multi-user.target.wants/$u")" == "../$u" ]] || fail "$u is not turned on"
	[[ -f "$P/airootfs/etc/systemd/system/$u" ]] || fail "$u is not in the profile"
done
grep -qx 'ExecStart=/usr/local/bin/bxos installer auto' "$P/airootfs/etc/systemd/system/bxos-installer-auto.service" || fail 'the auto unit runs bxos installer auto'
grep -q '^# fake bxos$' "$P/airootfs/usr/local/bin/bxos" || fail 'bxos is not on the live system'
[[ -s "$P/airootfs/usr/share/bxos/live-home/.config/hypr/hyprland.lua" ]] || fail 'the live home (bxos live home) is not in the profile'
grep -q 'cp -a /usr/share/bxos/live-home/. /home/live/' "$P/airootfs/usr/local/bin/bxos-live-user" || fail 'bxos-live-user does not copy the live home'
[[ -x "$P/airootfs/usr/local/bin/bxos-live-user" ]] || fail 'bxos-live-user is not executable'
grep -q '\["/usr/local/bin/bxos"\]="0:0:755"' "$P/profiledef.sh" || fail 'bxos keeps its mode (file_permissions)'
grep -q '\["/usr/local/bin/bxos-live-user"\]="0:0:755"' "$P/profiledef.sh" || fail 'bxos-live-user keeps its mode'
grep -q '\["/etc/shadow"\]="0:0:400"' "$P/profiledef.sh" || fail "releng's own file_permissions are kept"
grep -q '\["/etc/sudoers.d/bxos-live"\]="0:0:440"' "$P/profiledef.sh" || fail 'the live sudo rule keeps mode 440'
grep -qx 'live ALL=(root) NOPASSWD: /usr/local/bin/bxos installer \*' "$P/airootfs/etc/sudoers.d/bxos-live" || fail 'the live user runs bxos installer without a password, and nothing else'
lo="$P/airootfs/usr/share/bxos/live-only.txt"
grep -qx 'etc/sudoers.d/bxos-live' "$lo" || fail 'an offline install leaves the live sudo rule out'
grep -qx 'usr/share/bxos/live-home/.config/hypr/hyprland.lua' "$lo" || fail 'an offline install leaves the live home out'
grep -qx 'etc/systemd/system/multi-user.target.wants/bxos-installer-auto.service' "$lo" || fail 'an offline install leaves the auto unit out'
grep -qx 'etc/systemd/system/getty@tty1.service.d/autologin.conf' "$lo" || fail 'an offline install leaves the autologin out'
grep -qxE 'etc/(passwd|shadow|group|gshadow)' "$lo" && fail 'the account files must stay in an offline install'
grep -q 'usr/local/bin/bxos$' "$lo" && grep -qx 'usr/local/bin/bxos' "$lo" && fail 'bxos must stay in an offline install'
grep -qx 'iso_name="bxos"' "$P/profiledef.sh" || fail 'the ISO is named bxos'
grep -qx 'iso_version="1.2.3-snapshot"' "$P/profiledef.sh" || fail 'the ISO version is IMAGE'
grep -q "'-Xbcj' 'x86,arm64'" "$P/profiledef.sh" || fail 'x86_64 keeps releng'"'"'s -Xbcj'
cmp -s "$root/try/factory/build-image.sh" "$P/airootfs/usr/share/bxos/factory/build-image.sh" || fail 'the factory is not on the live system'
envf="$P/airootfs/usr/share/bxos/factory/installer.env"
grep -qx 'PKG_DIR=/usr/share/bxos/packages/x86_64' "$envf" || fail "installer.env points the install at the bundled packages: $(cat "$envf")"
grep -qx 'IMAGE=1.2.3-snapshot' "$envf" || fail 'installer.env has the version'
grep -qx 'PKG_URL=https://example.com/bxos' "$envf" || fail 'installer.env keeps PKG_URL with PKG_DIR (the installed system updates from it)'
grep -qE '^(TARGET|EDITION|SRC|BXOS_BINARY|ESP_DEV|ROOT_DEV|OUT)=' "$envf" && fail 'installer.env sets keys apply owns'
grep -q "^MATCHBOX_FILE=" "$envf" && fail "installer.env names no MatchBox when none is carried"
grep -q "^MIRROR_BASE=" "$envf" && fail "without MatchBox the ISO carries no copy of the package mirror"
[[ ! -e "$P/airootfs/opt/bxos/offline" ]] || fail "no offline mirror without MatchBox"
[[ ! -e "$P/airootfs/usr/share/bxos/factory/matchbox" ]] || fail "no MatchBox is carried without MATCHBOX_BINARY"
[[ -f "$P/airootfs/usr/share/bxos/packages/x86_64/ghostty-1-1-x86_64.pkg.tar.zst" ]] || fail 'the packages are bundled'
for f in box.json bootstrap/install.sh packaging/bxos-full-os/PKGBUILD assets; do
	[[ -e "$P/airootfs/usr/share/bxos/src/$f" ]] || fail "the factory's source lacks $f"
done
# MATCHBOX_BINARY: the MatchBox is carried in the factory folder, mode 755, and installer.env hands it to install.sh as MATCHBOX_FILE
# it also makes the ISO's copy of the package mirror (mirror.bxs offline): the fake records its words and writes one file under --out
cat > "$tmp/matchbox" <<MB
#!/bin/sh
echo "\$*" > "$tmp/matchbox.words"
for word; do case \$word in --out=*) mkdir -p "\${word#--out=}/arch/pool" && echo package > "\${word#--out=}/arch/pool/tree.pkg.tar.zst" ;; esac; done
echo matchbox
MB
chmod 644 "$tmp/matchbox"
P="$tmp/pmb"
iso "${common[@]}" ARCH=x86_64 PROFILE="$P" PKG_DIR="$tmp/pkgs" MATCHBOX_BINARY="$tmp/matchbox" -- check_inputs make_profile >/dev/null || fail 'make_profile with MATCHBOX_BINARY failed'
cmp -s "$tmp/matchbox" "$P/airootfs/usr/share/bxos/factory/matchbox" || fail 'the MatchBox is carried on the ISO'
grep -qx 'MATCHBOX_FILE=/usr/share/bxos/factory/matchbox' "$P/airootfs/usr/share/bxos/factory/installer.env" || fail "installer.env names the MatchBox: $(cat "$P/airootfs/usr/share/bxos/factory/installer.env")"
grep -qF '["/usr/share/bxos/factory/matchbox"]="0:0:755"' "$P/profiledef.sh" || fail 'the carried MatchBox is listed as a program (mode 755)'
grep -q "scripts/mirror.bxs offline --arch=x86_64 --date=" "$tmp/matchbox.words" || fail "the offline mirror is copied with mirror.bxs: $(cat "$tmp/matchbox.words")"
[[ -f "$P/airootfs/opt/bxos/offline/arch/pool/tree.pkg.tar.zst" ]] || fail 'the offline mirror is in /opt/bxos/offline'
grep -qx 'MIRROR_BASE=file:///opt/bxos/offline' "$P/airootfs/usr/share/bxos/factory/installer.env" || fail 'installer.env points the factory at the offline mirror'
grep -qx 'opt/bxos/offline' "$P/airootfs/usr/share/bxos/live-only.txt" || fail 'a copy install leaves the offline mirror out'
iso "${common[@]}" ARCH=x86_64 PROFILE="$tmp/pmb0" PKG_DIR="$tmp/pkgs" MATCHBOX_BINARY="$tmp/matchbox" OFFLINE_MIRROR=0 -- check_inputs make_profile >/dev/null || fail 'make_profile with OFFLINE_MIRROR=0 failed'
grep -q '^MIRROR_BASE=' "$tmp/pmb0/airootfs/usr/share/bxos/factory/installer.env" && fail 'OFFLINE_MIRROR=0 leaves the offline mirror out'
[[ ! -e "$tmp/pmb0/airootfs/opt/bxos/offline" ]] || fail 'OFFLINE_MIRROR=0 copies nothing'
# OFFLINE_MIRROR=auto: copied only when the mirror has the week (curl answers), and installer.env follows
stub curl 'exit 22'
iso "${common[@]}" PATH="$tmp/bin:$PATH" ARCH=x86_64 PROFILE="$tmp/pauto" PKG_DIR="$tmp/pkgs" MATCHBOX_BINARY="$tmp/matchbox" OFFLINE_MIRROR=auto -- check_inputs make_profile >/dev/null || fail 'make_profile with OFFLINE_MIRROR=auto failed'
grep -q '^MIRROR_BASE=' "$tmp/pauto/airootfs/usr/share/bxos/factory/installer.env" && fail 'auto with no week on the mirror leaves the copy out'
stub curl 'exit 0'
iso "${common[@]}" PATH="$tmp/bin:$PATH" ARCH=x86_64 PROFILE="$tmp/pauto2" PKG_DIR="$tmp/pkgs" MATCHBOX_BINARY="$tmp/matchbox" OFFLINE_MIRROR=auto -- check_inputs make_profile >/dev/null || fail 'make_profile with OFFLINE_MIRROR=auto (week there) failed'
grep -qx 'MIRROR_BASE=file:///opt/bxos/offline' "$tmp/pauto2/airootfs/usr/share/bxos/factory/installer.env" || fail 'auto with the week on the mirror copies it'
iso "${common[@]}" ARCH=x86_64 PROFILE="$tmp/pmb2" PKG_DIR="$tmp/pkgs" MATCHBOX_BINARY="$tmp/nothing" -- check_inputs >/dev/null 2>&1 && fail 'a missing MATCHBOX_BINARY is refused'
[[ -e "$P/airootfs/usr/share/bxos/src/src/bxos" ]] && fail 'the BoxLang sources are not needed on the ISO'
# the published repository (curl answers) and the signing key
stub curl 'exit 0'
iso "${common[@]}" PATH="$tmp/bin:$PATH" ARCH=x86_64 PROFILE="$tmp/pub" -- make_profile >/dev/null || fail 'make_profile with PKG_URL failed'
grep -A2 '^\[bxos\]' "$tmp/pub/pacman.conf" | grep -q 'Server = https://.*/bxos/packages/\$arch' || fail '[bxos] reads PKG_URL'
grep -qx 'PKG_URL=https://downloads.ortussolutions.com/ortussolutions/bxos/packages' "$tmp/pub/airootfs/usr/share/bxos/factory/installer.env" || fail 'installer.env has PKG_URL'
if [[ -s "$root/src/resources/keys/bxos-pkg.fpr" ]]; then
	grep -A1 '^\[bxos\]' "$tmp/pub/pacman.conf" | grep -qx 'SigLevel = Required DatabaseOptional' || fail 'the published repository is checked with the key'
fi
# the repository not published: x86_64 goes on without it, aarch64 stops
stub curl 'exit 22'
iso "${common[@]}" PATH="$tmp/bin:$PATH" ARCH=x86_64 PROFILE="$tmp/nopub" -- make_profile >/dev/null 2>&1 || fail 'x86_64 builds without [bxos]'
grep -q '^\[bxos\]' "$tmp/nopub/pacman.conf" && fail 'no [bxos] section when the repository is not there'

# aarch64
printf '[options]\nArchitecture = aarch64\n\n[core]\nInclude = /etc/pacman.d/mirrorlist\n' > "$tmp/alarm.conf"
P="$tmp/parm"
iso "${common[@]}" ARCH=aarch64 PROFILE="$P" PKG_DIR="$tmp/pkgs" HOST_PACMAN_CONF="$tmp/alarm.conf" ANY_REPO=/var/tmp/anyrepo -- make_profile >/dev/null || fail 'make_profile (aarch64) failed'
grep -qx linux-aarch64 "$P/packages.aarch64" || fail 'aarch64 uses linux-aarch64'
grep -qx linux "$P/packages.aarch64" && fail 'aarch64 has no linux'
grep -qx linux-dtbs "$P/packages.aarch64" && fail 'aarch64 has no linux-dtbs'
grep -qx archlinuxarm-keyring "$P/packages.aarch64" || fail 'aarch64 ships archlinuxarm-keyring, so pacstrap trusts Arch Linux ARM packages'
grep -q "'-Xbcj' 'arm64'" "$P/profiledef.sh" || fail 'aarch64 packs with -Xbcj arm64'
grep -q 'Exec = /bin/cp /boot/Image /boot/vmlinuz-linux' "$P/airootfs/etc/pacman.d/hooks/00-vmlinuz.hook" || fail 'the kernel copy hook'
grep -q '^DisableSandbox' "$P/pacman.conf" || fail 'the Arch Linux ARM pacman.conf turns the sandbox off'
grep -A2 '^\[any\]' "$P/pacman.conf" | grep -qx 'Server = file:///var/tmp/anyrepo' || fail 'the any repository'
[[ "$(grep archisobasedir "$P/grub/grub.cfg")" == *"console=ttyAMA0,115200" ]] || fail 'aarch64 uses ttyAMA0, last'
grep -qx 'PKG_DIR=/usr/share/bxos/packages/aarch64' "$P/airootfs/usr/share/bxos/factory/installer.env" || fail 'aarch64 bundles its own packages'
iso "${common[@]}" PATH="$tmp/bin:$PATH" ARCH=aarch64 PROFILE="$tmp/nopubarm" HOST_PACMAN_CONF="$tmp/alarm.conf" -- make_profile >/dev/null 2>&1 && fail 'aarch64 needs the [bxos] repository'

# the package check: a missing BxOS name stops the build, a missing releng name is dropped
stub pacman 'if [[ "$3" == -Si ]]; then [[ " $MISSING " != *" $4 "* ]]; fi'
P="$tmp/p64"
out=$(iso "${common[@]}" PATH="$tmp/bin:$PATH" ARCH=x86_64 PROFILE="$P" BUILD_CONF="$P/pacman.conf" MISSING="memtest86+" -- check_packages) || fail "a missing releng package stops the build: $out"
[[ "$out" == *"(dropped): memtest86+"* ]] || fail "the dropped package is reported: $out"
grep -qx 'memtest86+' "$P/packages.x86_64" && fail 'the missing releng package is dropped'
iso "${common[@]}" PATH="$tmp/bin:$PATH" ARCH=x86_64 PROFILE="$P" BUILD_CONF="$P/pacman.conf" MISSING="noctalia" -- check_packages >/dev/null 2>&1 && fail 'a missing BxOS package stops the build'

# inputs that are refused
no() { iso "${common[@]}" "$@" -- check_inputs >/dev/null 2>&1 && fail "expected to be refused: $*"; return 0; }
no ARCH=riscv64
no ARCH=x86_64 BXOS_BINARY="$tmp/none"
no ARCH=x86_64 PKG_DIR="$tmp"
no ARCH=x86_64 IMAGE='1.0;id'
no ARCH=x86_64 SNAP=2026-12-01
no ARCH=x86_64 SRC="$tmp"
# a real run refuses another CPU and an unknown phase
other=x86_64; [[ "$(uname -m)" == x86_64 ]] && other=aarch64
ARCH=$other OUT="$tmp/out" SRC="$root" BXOS_BINARY="$tmp/bxos" bash "$root/try/iso/build-iso.sh" profile >/dev/null 2>&1 && fail 'build-iso.sh builds for another CPU'
OUT="$tmp/out" SRC="$root" BXOS_BINARY="$tmp/bxos" RELENG="$fake" PROFILE="$tmp/ph" bash "$root/try/iso/build-iso.sh" nope >/dev/null 2>&1 && fail 'an unknown phase is refused'
echo "iso-profile-test: ok"
