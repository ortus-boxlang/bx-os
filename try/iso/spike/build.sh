#!/usr/bin/env bash
# I7-0 spike (not product code): builds a live ISO with a desktop (Hyprland, Noctalia if the repositories have it) on this machine's
# CPU, x86_64 in the archlinux image or aarch64 in Arch Linux ARM (scripts/alarm-container.sh), and reports what it took.
#   - Arch Linux ARM does not package archiso, but archiso and mkinitcpio-archiso are "any" packages: they come from the Arch Linux
#     x86_64 mirror into a local repository that both the build host and the ISO use.
#   - Arch Linux ARM's kernel is linux-aarch64 and installs /boot/Image; mkarchiso looks for /boot/vmlinuz-<pkgbase>, so a pacman hook
#     copies it.
#   - the live system logs in a "live" user on tty1 and starts Hyprland; live-test.sh runs at boot and reports on the serial console.
# Usage (CI): docker run --privileged -v /dev:/dev -v $PWD/out:/out -v $PWD:/src:ro IMAGE bash /src/try/iso/spike/build.sh
# Writes /out/bxos-spike-ARCH.iso, /out/build-report-ARCH.txt and /out/mkarchiso-ARCH.log.
set -euo pipefail
OUT=${OUT:-/out}; SRC=${SRC:-/src}; arch=$(uname -m)
rep="$OUT/build-report-$arch.txt"
mkdir -p "$OUT"
say() { echo "$*" | tee -a "$rep"; }
: > "$rep"
grep -q '^DisableSandbox' /etc/pacman.conf || sed -i '/^\[options\]/a DisableSandbox' /etc/pacman.conf
pacman -Syu --noconfirm >/dev/null

# the "any" packages from the Arch Linux mirror, as a local repository
any=/var/tmp/anyrepo; mkdir -p "$any"
idx=$(curl -fsSL https://geo.mirror.pkgbuild.com/extra/os/x86_64/)
for p in archiso mkinitcpio-archiso edk2-shell; do
	f=$(grep -oE "\"$p-[0-9][^\"]*-any\.pkg\.tar\.zst\"" <<<"$idx" | tr -d '"' | sort -V | tail -1)
	[[ -n "$f" ]] || { say "any package $p: not found on the mirror"; continue; }
	curl -fsSL -o "$any/$f" "https://geo.mirror.pkgbuild.com/extra/os/x86_64/$f"
	say "any package: $f"
done
repo-add -q "$any/any.db.tar.gz" "$any"/*.pkg.tar.zst
if [[ "$arch" == aarch64 ]]; then
	pacman -U --noconfirm --needed "$any"/archiso-*.pkg.tar.zst >/dev/null
else
	pacman -S --noconfirm --needed archiso >/dev/null
fi
say "arch $arch, $(pacman -Q archiso)"

P=/var/tmp/profile
rm -rf "$P"; cp -r /usr/share/archiso/configs/releng "$P"
pk="$P/packages.$arch"
# the ISO's pacman.conf: on Arch Linux ARM its own repositories (the host's), plus the local one
if [[ "$arch" == aarch64 ]]; then
	cp /etc/pacman.conf "$P/pacman.conf"
	sed -i "s/^\[options\]/[options]\nDisableSandbox/" "$P/pacman.conf"
	sed -i 's/^linux$/linux-aarch64/; /^linux-dtbs$/d' "$pk"
	# releng packs the image with -Xbcj x86,arm64 (mksquashfs picks one per block); Arch Linux ARM's kernel cannot
	# decode x86 BCJ blocks, so the first run panicked with "xz decompression failed" on the live image.
	sed -i "s/'-Xbcj' 'x86,arm64'/'-Xbcj' 'arm64'/" "$P/profiledef.sh"
	grep -q "'-Xbcj' 'arm64'" "$P/profiledef.sh" || { say "profiledef.sh: the -Xbcj option changed upstream, look again"; exit 1; }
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
printf '\n[any]\nSigLevel = Optional TrustAll\nServer = file://%s\n' "$any" >> "$P/pacman.conf"
# pacman reads the local repository with the profile's pacman.conf
cp "$P/pacman.conf" /var/tmp/pacman-build.conf

# packages the profile names that this CPU's repositories lack are dropped (and reported)
want=(hyprland noctalia quickshell foot mesa xdg-desktop-portal-hyprland qt6-wayland plymouth limine tpm2-tools cryptsetup btrfs-progs
	ntfs-3g efibootmgr sbctl socat)
missing=()
mapfile -t base < <(grep -v '^#' "$pk" | sed '/^$/d')
keep=()
pacman --config /var/tmp/pacman-build.conf -Sy >/dev/null
for p in "${base[@]}" "${want[@]}"; do
	if pacman --config /var/tmp/pacman-build.conf -Si "$p" >/dev/null 2>&1; then keep+=("$p"); else missing+=("$p"); fi
done
printf '%s\n' "${keep[@]}" | sort -u > "$pk"
say "desktop packages wanted: ${want[*]}"
[[ ${#missing[@]} -gt 0 ]] && say "not in this CPU's repositories (dropped): ${missing[*]}"

# serial console on every boot entry, and a one-second menu
con=ttyS0; [[ "$arch" == aarch64 ]] && con=ttyAMA0
grep -rl 'archisobasedir' "$P/efiboot" "$P/grub" "$P/syslinux" 2>/dev/null | while read -r f; do
	sed -i -E "/archisobasedir/ s/\$/ console=$con,115200 console=tty0/" "$f"
done
sed -i 's/^timeout .*/timeout 1/' "$P/efiboot/loader/loader.conf" 2>/dev/null || true

# the live user, logged in on tty1, starts Hyprland
sed -i 's/--autologin root/--autologin live/' "$P/airootfs/etc/systemd/system/getty@tty1.service.d/autologin.conf"
install -D -m 755 "$SRC/try/iso/spike/live-test.sh" "$P/airootfs/usr/local/bin/bxos-spike-live"
install -d "$P/airootfs/etc/systemd/system/multi-user.target.wants"
cat > "$P/airootfs/etc/systemd/system/bxos-spike-user.service" <<-'U'
[Unit]
Description=BxOS I7-0 spike: the live user
Before=getty@tty1.service

[Service]
Type=oneshot
ExecStart=/usr/local/bin/bxos-spike-live user

[Install]
WantedBy=multi-user.target
U
cat > "$P/airootfs/etc/systemd/system/bxos-spike.service" <<-'U'
[Unit]
Description=BxOS I7-0 spike: report on the serial console
After=bxos-spike-user.service

[Service]
Type=oneshot
ExecStart=/usr/local/bin/bxos-spike-live probe
StandardOutput=journal+console
StandardError=journal+console

[Install]
WantedBy=multi-user.target
U
ln -sf ../bxos-spike-user.service "$P/airootfs/etc/systemd/system/multi-user.target.wants/bxos-spike-user.service"
ln -sf ../bxos-spike.service "$P/airootfs/etc/systemd/system/multi-user.target.wants/bxos-spike.service"
sed -i 's|\["/usr/local/bin/choose-mirror"\]|["/usr/local/bin/bxos-spike-live"]="0:0:755"\n  ["/usr/local/bin/choose-mirror"]|' "$P/profiledef.sh"
grep -h '^bootmodes\|^ *.uefi\|^ *.bios' "$P/profiledef.sh" | tr -s ' ' | tee -a "$rep"

work=/var/tmp/archiso-work; rm -rf "$work"
t0=$SECONDS
if mkarchiso -v -C /var/tmp/pacman-build.conf -w "$work" -o "$OUT/iso" "$P" > "$OUT/mkarchiso-$arch.log" 2>&1; then
	mv "$OUT/iso"/*.iso "$OUT/bxos-spike-$arch.iso"; rmdir "$OUT/iso"
	say "ISO: $(du -m "$OUT/bxos-spike-$arch.iso" | cut -f1) MiB, built in $(( (SECONDS - t0) / 60 )) min"
	say "boot files: $(ls "$work/iso/arch/boot/$arch" 2>/dev/null | tr '\n' ' ')"
else
	say "mkarchiso failed after $(( (SECONDS - t0) / 60 )) min:"; tail -30 "$OUT/mkarchiso-$arch.log" | tee -a "$rep"
	exit 1
fi
