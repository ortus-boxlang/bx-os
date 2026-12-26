#!/usr/bin/env bash
# I0 spike (not product code), runs inside the live ISO at boot (bxos-spike.service) and writes to the serial port.
# Installs a minimal Arch onto /dev/vda the way the BxOS installer would: ESP at /boot, LUKS2 root with btrfs, the systemd initramfs
# with sd-encrypt, Limine with a hidden menu (quiet, short timeout), then binds the disk to the TPM2 (PCR 7) and adds a recovery key.
# The host then boots the disk with no one typing a passphrase: reaching the login prompt proves the TPM2 unlock through Limine.
# The passphrase is random for each run and never printed; the test disk is thrown away with the run. No account gets a password:
# the check only waits for the login prompt.
set -uo pipefail
say() { echo "spike: $*"; }
fail() { say "FAIL $*"; sleep 2; systemctl poweroff; exit 1; }
t0=$SECONDS
say "live ready after $(cut -d. -f1 /proc/uptime)s of uptime"
say "tpm: $(ls /dev/tpmrm0 2>/dev/null || echo none)"
say "fido2 tool: $(systemd-cryptenroll --fido2-device=list 2>&1 | head -1)"

D=/dev/vda; PASS=$(head -c 24 /dev/urandom | base64 | tr -d "/+=")
[[ -b $D ]] || fail "no test disk $D"
for _ in $(seq 1 60); do [[ "$(systemctl is-active pacman-init.service)" == active ]] && break; sleep 2; done
for _ in $(seq 1 60); do curl -fsI https://geo.mirror.pkgbuild.com >/dev/null 2>&1 && break; sleep 2; done

sfdisk "$D" <<P || fail "sfdisk"
label: gpt
size=1GiB, type=uefi
type=linux
P
udevadm settle
mkfs.fat -F32 "${D}1" >/dev/null || fail "mkfs.fat"
echo -n "$PASS" | cryptsetup luksFormat --type luks2 --batch-mode "${D}2" - || fail "luksFormat"
echo -n "$PASS" | cryptsetup open "${D}2" root - || fail "luks open"
mkfs.btrfs -q /dev/mapper/root || fail "mkfs.btrfs"
mount /dev/mapper/root /mnt && mount --mkdir "${D}1" /mnt/boot || fail "mount"
say "disk: GPT, ESP 1 GiB, LUKS2 + btrfs"

pacstrap -K /mnt base linux mkinitcpio cryptsetup btrfs-progs limine > /root/pacstrap.log 2>&1 || { tail -20 /root/pacstrap.log; fail "pacstrap"; }
say "pacstrap done ($(arch-chroot /mnt pacman -Q | wc -l) packages)"

luks=$(blkid -s UUID -o value "${D}2")
echo "root UUID=$luks none tpm2-device=auto,discard" > /mnt/etc/crypttab.initramfs
echo "KEYMAP=us" > /mnt/etc/vconsole.conf
sed -i 's/^HOOKS=.*/HOOKS=(base systemd modconf kms keyboard sd-vconsole block sd-encrypt filesystems fsck)/' /mnt/etc/mkinitcpio.conf
arch-chroot /mnt mkinitcpio -P > /root/mkinitcpio.log 2>&1 || { tail -20 /root/mkinitcpio.log; fail "mkinitcpio"; }
systemctl --root=/mnt enable serial-getty@ttyS0.service >/dev/null 2>&1

install -D -m 644 /mnt/usr/share/limine/BOOTX64.EFI /mnt/boot/EFI/BOOT/BOOTX64.EFI
cat > /mnt/boot/limine.conf <<C
timeout: 2
quiet: yes

/BxOS
    protocol: linux
    path: boot():/vmlinuz-linux
    cmdline: root=/dev/mapper/root rw console=ttyS0,115200 console=tty1
    module_path: boot():/initramfs-linux.img
C
say "limine: $(arch-chroot /mnt pacman -Q limine), quiet: yes, timeout: 2"

PASSWORD="$PASS" systemd-cryptenroll --tpm2-device=auto --tpm2-pcrs=7 "${D}2" > /root/enroll.log 2>&1 && say "tpm2: enrolled (PCR 7)" || { cat /root/enroll.log; say "FAIL tpm2 enroll"; }
rk=$(PASSWORD="$PASS" systemd-cryptenroll --recovery-key "${D}2" 2>/dev/null | grep -E '^[a-z]{8}(-[a-z]{8}){7}$' | head -1)
[[ -n "$rk" ]] && say "recovery key: made (${#rk} characters, not printed)" || say "FAIL recovery key"
say "luks keyslots: $(cryptsetup luksDump "${D}2" | grep -c -E '^\s+[0-9]+: luks2')"
say "installed system: $(du -sh /mnt --exclude=/mnt/proc 2>/dev/null | cut -f1)"

umount -R /mnt; cryptsetup close root
say "DONE in $(( SECONDS - t0 ))s"
sync; systemctl poweroff
