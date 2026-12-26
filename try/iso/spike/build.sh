#!/usr/bin/env bash
# I0 spike (not product code): builds two live ISOs with archiso in a privileged Arch Linux container and measures them.
#   A  the stock releng profile (the plain Arch install medium), for a baseline
#   B  A plus the live-desktop and install pieces the BxOS installer needs (Hyprland, Quickshell, Plymouth, Limine, TPM2, FIDO2),
#      a serial console, and a service that runs live-test.sh (the disk install test) at boot
# Usage (CI): docker run --privileged -v /dev:/dev -v $PWD/out:/out -v $PWD:/src:ro archlinux:latest bash /src/try/iso/spike/build.sh
# Writes /out/bxos-spike-A.iso, /out/bxos-spike-B.iso and /out/build-report.txt.
set -euo pipefail
OUT=${OUT:-/out}; SRC=${SRC:-/src}
rep="$OUT/build-report.txt"
mkdir -p "$OUT"
pacman -Syu --noconfirm --needed archiso >/dev/null
echo "archiso $(pacman -Q archiso | cut -d' ' -f2), $(uname -m)" | tee "$rep"

# the extra packages for B: only the ones the repositories have (the report lists what is missing)
want=(hyprland quickshell plymouth limine tpm2-tss tpm2-tools libfido2 cryptsetup btrfs-progs xdg-desktop-portal-hyprland qt6-wayland foot)
have=(); missing=()
for p in "${want[@]}"; do if pacman -Si "$p" >/dev/null 2>&1; then have+=("$p"); else missing+=("$p"); fi; done
echo "B adds: ${have[*]}" | tee -a "$rep"
[[ ${#missing[@]} -gt 0 ]] && echo "not in the repositories: ${missing[*]}" | tee -a "$rep"

build() { # $1 profile dir, $2 name
	local work; work=$(mktemp -d /var/tmp/archiso-work.XXXX)
	local t0=$SECONDS
	mkarchiso -v -w "$work" -o "$OUT/iso-$2" "$1" > "$OUT/mkarchiso-$2.log" 2>&1 || { echo "mkarchiso $2 failed:"; tail -30 "$OUT/mkarchiso-$2.log"; return 1; }
	mv "$OUT/iso-$2"/*.iso "$OUT/bxos-spike-$2.iso"; rmdir "$OUT/iso-$2"
	rm -rf "$work"
	echo "ISO $2: $(du -m "$OUT/bxos-spike-$2.iso" | cut -f1) MiB, built in $(( (SECONDS - t0) / 60 )) min" | tee -a "$rep"
}

# A: stock releng
cp -r /usr/share/archiso/configs/releng /var/tmp/profile-A
build /var/tmp/profile-A A

# B: releng + packages + serial console + the live test service
P=/var/tmp/profile-B
cp -r /usr/share/archiso/configs/releng "$P"
printf '%s\n' "${have[@]}" >> "$P/packages.x86_64"
# every boot entry (systemd-boot, GRUB, syslinux) also talks on the serial port, so CI can read the boot
grep -rl 'archisobasedir' "$P/efiboot" "$P/grub" "$P/syslinux" 2>/dev/null | while read -r f; do
	sed -i -E '/archisobasedir/ s/$/ console=ttyS0,115200 console=tty0/' "$f"
done
# the boot menus wait for no one
sed -i 's/^timeout .*/timeout 1/' "$P/efiboot/loader/loader.conf" 2>/dev/null || true
install -D -m 755 "$SRC/try/iso/spike/live-test.sh" "$P/airootfs/root/live-test.sh"
mkdir -p "$P/airootfs/etc/systemd/system/multi-user.target.wants"
cat > "$P/airootfs/etc/systemd/system/bxos-spike.service" <<'U'
[Unit]
Description=BxOS I0 spike: install onto the test disk with LUKS2, Limine and TPM2
After=network-online.target pacman-init.service
Wants=network-online.target

[Service]
Type=oneshot
ExecStart=/root/live-test.sh
StandardOutput=tty
StandardError=tty
TTYPath=/dev/ttyS0

[Install]
WantedBy=multi-user.target
U
ln -sf /etc/systemd/system/bxos-spike.service "$P/airootfs/etc/systemd/system/multi-user.target.wants/bxos-spike.service"
# archiso sets file modes from profiledef.sh; the test script must stay executable
sed -i 's|^file_permissions=(|file_permissions=(\n  ["/root/live-test.sh"]="0:0:755"|' "$P/profiledef.sh"
build "$P" B

# what B's extra packages cost, installed (pacman -Si, so their dependencies already in A are not counted twice)
{
	echo
	echo "== installed size of B's extra packages (each alone, without its dependencies)"
	for p in "${have[@]}"; do LC_ALL=C pacman -Si "$p" | awk -v n="$p" '/^Installed Size/{printf "  %-30s %s %s\n", n, $4, $5}'; done
	echo
	echo "== B minus A: $(( $(du -m "$OUT/bxos-spike-B.iso" | cut -f1) - $(du -m "$OUT/bxos-spike-A.iso" | cut -f1) )) MiB on the ISO (squashfs, compressed)"
} | tee -a "$rep"
chmod -R a+rw "$OUT"
