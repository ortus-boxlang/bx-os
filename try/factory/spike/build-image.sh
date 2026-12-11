#!/bin/bash
# Spike: build a minimal Try BxOS disk (x86_64) from a dated Arch Linux Archive snapshot. Runs inside a privileged archlinux container.
set -euo pipefail
SNAP=${SNAP:-2026/12/01}
OUT=${OUT:-/out}
cp /ca.crt /etc/ca-certificates/trust-source/anchors/proxy.crt && update-ca-trust
echo "Server = https://archive.archlinux.org/repos/$SNAP/\$repo/os/\$arch" > /etc/pacman.d/mirrorlist
pacman -Syy --noconfirm --needed arch-install-scripts btrfs-progs dosfstools mtools util-linux >/dev/null
img=$OUT/bxos-try-spike-x86_64.img
rm -f "$img"; truncate -s 8G "$img"
sfdisk -q "$img" <<P
label: gpt
start=2048, size=512MiB, type=uefi
start=1050624, size=15724544, type=linux
P
# No udev in a container, so each partition gets its own loop device at its offset (fixed layout above).
s1=2048; n1=1048576; s2=$((s1+n1)); n2=15724544
P1=$(losetup -f --show -o $((s1*512)) --sizelimit $((n1*512)) "$img")
P2=$(losetup -f --show -o $((s2*512)) --sizelimit $((n2*512)) "$img")
trap 'umount -R /mnt 2>/dev/null || true; losetup -d "$P1" "$P2"' EXIT
mkfs.vfat -F32 -n ESP "$P1" >/dev/null
mkfs.btrfs -q -L bxos "$P2"
mount "$P2" /mnt
for s in @ @home @log @pkg @snapshots; do btrfs -q subvolume create /mnt/$s; done
umount /mnt
o=compress=zstd,noatime
mount -o $o,subvol=@ "$P2" /mnt
mkdir -p /mnt/{home,var/log,var/cache/pacman/pkg,.snapshots,boot}
mount -o $o,subvol=@home "$P2" /mnt/home
mount -o $o,subvol=@log "$P2" /mnt/var/log
mount -o $o,subvol=@pkg "$P2" /mnt/var/cache/pacman/pkg
mount -o $o,subvol=@snapshots "$P2" /mnt/.snapshots
pacstrap -K /mnt base linux btrfs-progs limine snapper sudo >/dev/null
# genfstab would write the loop device paths, so fstab is written by UUID.
u=$(blkid -s UUID -o value "$P2")
for m in "@ /" "@home /home" "@log /var/log" "@pkg /var/cache/pacman/pkg" "@snapshots /.snapshots"; do set -- $m; echo "UUID=$u $2 btrfs rw,noatime,compress=zstd,subvol=/$1 0 0"; done > /mnt/etc/fstab
uuid=$(blkid -s UUID -o value "$P2")
# This VM's kernel cannot mount vfat, so the ESP is filled with mtools (CI runners mount it normally).
cat > /tmp/limine.conf <<C
timeout: 1
/BxOS (spike)
    protocol: linux
    path: boot():/vmlinuz-linux
    cmdline: root=UUID=$uuid rootflags=subvol=@ rw console=ttyS0
    module_path: boot():/initramfs-linux.img
C
export MTOOLS_SKIP_CHECK=1
mmd -i "$P1" ::/EFI ::/EFI/BOOT
mcopy -i "$P1" /mnt/usr/share/limine/BOOTX64.EFI ::/EFI/BOOT/BOOTX64.EFI
mcopy -i "$P1" /tmp/limine.conf /mnt/boot/vmlinuz-linux /mnt/boot/initramfs-linux.img ::/
mdir -i "$P1" ::/ | tail -6
arch-chroot /mnt bash -c 'echo bxos > /etc/hostname; systemctl enable systemd-networkd >/dev/null 2>&1; passwd -d root >/dev/null; mkdir -p /usr/lib/bxos; printf "{\"v\":1,\"edition\":\"try\",\"image\":\"spike\",\"arch\":\"x86_64\",\"snapshot\":\"%s\"}\n" "'"$SNAP"'" > /usr/lib/bxos/full-os.json'
echo "packages: $(arch-chroot /mnt pacman -Q | wc -l)  kernel: $(arch-chroot /mnt pacman -Q linux)"
echo "used: $(df -h /mnt | tail -1 | awk '{print $3}')"
