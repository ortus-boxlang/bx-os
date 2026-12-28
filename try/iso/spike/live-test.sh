#!/usr/bin/env bash
# I7-0 spike (not product code), inside the live ISO. Two modes:
#   user   makes the "live" user and its Hyprland session (before tty1 logs in)
#   probe  reports on the serial console: fw_cfg, the TPM, virtualization, whether Hyprland and Noctalia came up; then checks that
#          a firmware boot entry survives a restart (first boot: makes one on /dev/vda and powers off; second boot: lists them)
# Every line starts with "spike:" so the host can grep the serial log.
set -uo pipefail
say() { echo "spike: $*"; }
fw=/sys/firmware/qemu_fw_cfg/by_name/opt/bxos

if [[ "${1:-}" == user ]]; then
	id live >/dev/null 2>&1 || useradd -m -G video,input,wheel -s /bin/bash live
	passwd -d live >/dev/null
	install -d -o live -g live /home/live/.config/hypr
	# Hyprland 0.55+ reads Lua (src/resources/templates/hyprland.lua has the same autostart form)
	{
		echo 'hl.on("hyprland.start", function()'
		command -v noctalia >/dev/null && echo '	hl.exec_cmd("noctalia")'
		command -v foot >/dev/null && echo '	hl.exec_cmd("foot")'
		echo 'end)'
	} > /home/live/.config/hypr/hyprland.lua
	cat > /home/live/.bash_profile <<-'B'
	if [[ "$(tty)" == /dev/tty1 ]]; then
		if command -v start-hyprland >/dev/null; then exec start-hyprland > ~/hyprland.log 2>&1; else exec Hyprland > ~/hyprland.log 2>&1; fi
	fi
	B
	chown -R live:live /home/live
	exit 0
fi

# Straight to the serial port, opened again for every line: the kernel's last console= is tty0 (where
# journal+console goes), and the serial login prompt hangs the port up once, which kills a handle kept open.
tty=/dev/ttyS0; [[ "$(uname -m)" == aarch64 ]] && tty=/dev/ttyAMA0
[[ -c $tty ]] || tty=/dev/stdout
say() { echo "spike: $*" >> "$tty"; }
lines() { while IFS= read -r line; do say "  $line"; done; }
say "live ready after $(cut -d. -f1 /proc/uptime)s of uptime, $(uname -m), kernel $(uname -r)"
say "virt: $(systemd-detect-virt 2>/dev/null || echo none)"
say "tpm: $(ls /dev/tpmrm0 2>/dev/null || echo none)"
modprobe qemu_fw_cfg 2>/dev/null || true
if [[ -r "$fw/answers/raw" ]]; then say "fw_cfg answers: $(head -c 200 "$fw/answers/raw")"; else say "fw_cfg answers: none ($(ls /sys/firmware/qemu_fw_cfg 2>&1 | head -1))"; fi
say "fw_cfg kernel: $( { zgrep -h 'FW_CFG' /proc/config.gz 2>/dev/null || echo 'no /proc/config.gz'; } | tr '\n' ' ')module: $(find /lib/modules/"$(uname -r)" -name 'qemu_fw_cfg*' 2>/dev/null | head -1 || true)"
say "fw_cfg devices: $(ls /sys/bus/platform/devices 2>/dev/null | grep -i -m3 'fw.cfg\|QEMU0002' | tr '\n' ' ')"
say "efivars: $(ls /sys/firmware/efi/efivars 2>/dev/null | wc -l) variables"

# the desktop, up to 3 minutes
for i in $(seq 1 90); do pgrep -x Hyprland >/dev/null && break; sleep 2; done
say "Hyprland: $(pgrep -x Hyprland >/dev/null && echo "running after $(cut -d. -f1 /proc/uptime)s" || echo 'not running')"
# Noctalia: up to 10 more minutes (TCG on aarch64 is slow)
for i in $(seq 1 120); do pgrep -f noctalia >/dev/null && break; sleep 5; done
say "noctalia: $(pgrep -f noctalia >/dev/null && echo "running after $(cut -d. -f1 /proc/uptime)s" || echo 'not running')"
sleep 30
say "hyprland.log tail:"; tail -n 15 /home/live/hyprland.log 2>/dev/null | lines
say "renderer: $(grep -m1 -iE 'renderer|llvmpipe|virgl' /home/live/hyprland.log 2>/dev/null || echo unknown)"
say "memory: $(free -m | awk '/Mem:/ {print $3 " MiB used of " $2}')"
say "desktop-shot-now"
sleep 25

# a firmware boot entry: made on the first boot, looked for on the second
D=/dev/vda
if [[ -b $D ]] && ! blkid "${D}1" >/dev/null 2>&1; then
	printf 'label: gpt\nsize=256MiB, type=uefi\n' | sfdisk -q "$D" && udevadm settle && mkfs.fat -F32 "${D}1" >/dev/null
	mount --mkdir "${D}1" /mnt/esp
	# the CPU's own systemd-boot (a bare ls picks systemd-bootia32.efi first on x86_64: the firmware said "Not Found")
	cpu=x64; name=BOOTX64.EFI; [[ "$(uname -m)" == aarch64 ]] && { cpu=aa64; name=BOOTAA64.EFI; }
	install -D "/usr/lib/systemd/boot/efi/systemd-boot$cpu.efi" "/mnt/esp/EFI/BOOT/$name"
	say "esp: $(cd /mnt/esp && find . -type f -printf '%p %s bytes ')"; umount /mnt/esp
	if efibootmgr -q --create --disk "$D" --part 1 --label BxOS-spike --loader "\\EFI\\BOOT\\$name"; then say "nvram: entry made"; else say "nvram: efibootmgr --create failed"; fi
	efibootmgr 2>&1 | lines
	say "first boot done"
else
	say "second boot, entries:"; efibootmgr 2>&1 | lines
	efibootmgr | grep -q 'BxOS-spike' && say "nvram: entry kept" || say "nvram: entry lost"
	say "second boot done"
fi
sleep 2
systemctl poweroff
