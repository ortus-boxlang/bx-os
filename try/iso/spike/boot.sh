#!/usr/bin/env bash
# I7-0 spike (not product code): boots the spike ISO twice under QEMU with a TPM (swtpm), answers in fw_cfg and a 2 GiB disk, and
# keeps the same firmware variables, so the second boot shows whether the boot entry made on the first one survived.
# Pictures come from QMP screendump when the live system says "desktop-shot-now", and every 20 s.
#   try/iso/spike/boot.sh ARCH ISO OUTDIR
# Needs qemu-system-ARCH, swtpm, socat, ffmpeg, OVMF (x86_64) or AAVMF (aarch64). KVM when /dev/kvm is usable, else TCG (reported).
set -uo pipefail
arch=$1; iso=$2; out=$3
mkdir -p "$out" "$out/tpm"
accel=tcg; [[ -w /dev/kvm ]] && accel=kvm
echo "accel: $accel" | tee "$out/boot-report.txt"
qemu-img create -q -f qcow2 "$out/disk.qcow2" 2G
if [[ "$arch" == x86_64 ]]; then
	cp /usr/share/OVMF/OVMF_VARS_4M.fd "$out/vars.fd"
	cpu=(-machine q35 -accel "$accel" -cpu "$([[ $accel == kvm ]] && echo host || echo max)")
	fw=(-drive if=pflash,format=raw,readonly=on,file=/usr/share/OVMF/OVMF_CODE_4M.fd -drive "if=pflash,format=raw,file=$out/vars.fd")
	cd=(-drive "file=$iso,media=cdrom,if=none,id=cd,readonly=on" -device ide-cd,drive=cd)
	tpm=(-device tpm-tis,tpmdev=tpm0); gpu=(-device virtio-vga); q=qemu-system-x86_64
else
	cp /usr/share/AAVMF/AAVMF_VARS.fd "$out/vars.fd"
	cpu=(-machine virt -accel "$accel" -cpu "$([[ $accel == kvm ]] && echo host || echo max)")
	fw=(-drive if=pflash,format=raw,readonly=on,file=/usr/share/AAVMF/AAVMF_CODE.fd -drive "if=pflash,format=raw,file=$out/vars.fd")
	cd=(-device virtio-scsi-pci,id=scsi -drive "file=$iso,media=cdrom,if=none,id=cd,readonly=on" -device scsi-cd,drive=cd)
	tpm=(-device tpm-tis-device,tpmdev=tpm0); gpu=(-device virtio-gpu-pci -device qemu-xhci -device usb-kbd); q=qemu-system-aarch64
fi
shot() { { printf '{"execute":"qmp_capabilities"}\n{"execute":"screendump","arguments":{"filename":"%s"}}\n' "$1"; sleep 1; } | socat - "UNIX-CONNECT:$out/qmp.sock" >/dev/null 2>&1; }
boot() { # $1 tag, $2 timeout in seconds, $3 "cd" to attach the ISO
	local tag=$1 limit=$2 t0=$SECONDS n=0 shotDone=0 media=()
	[[ ${3:-} == cd ]] && media=("${cd[@]}")
	pgrep -f "swtpm socket --tpmstate dir=$out/tpm" >/dev/null || swtpm socket --tpmstate "dir=$out/tpm" --ctrl "type=unixio,path=$out/tpm/sock" --tpm2 --daemon
	rm -f "$out/qmp.sock"
	"$q" "${cpu[@]}" -m 4096 -smp 2 "${fw[@]}" "${media[@]}" \
		-drive "file=$out/disk.qcow2,if=none,id=hd,format=qcow2" -device virtio-blk-pci,drive=hd \
		-chardev "socket,id=chrtpm,path=$out/tpm/sock" -tpmdev emulator,id=tpm0,chardev=chrtpm "${tpm[@]}" \
		"${gpu[@]}" -display none -netdev user,id=n0 -device virtio-net-pci,netdev=n0 \
		-fw_cfg name=opt/bxos/answers,string=spike-answers-ok \
		-serial "file:$out/serial-$tag.log" -qmp "unix:$out/qmp.sock,server,nowait" &
	local pid=$!
	while kill -0 "$pid" 2>/dev/null; do
		sleep 5
		if (( SECONDS - t0 > limit )); then echo "$tag: timed out after ${limit}s" | tee -a "$out/boot-report.txt"; kill "$pid"; break; fi
		if grep -aq 'Kernel panic' "$out/serial-$tag.log" 2>/dev/null; then echo "$tag: kernel panic after $((SECONDS - t0))s" | tee -a "$out/boot-report.txt"; tr -d '\r' < "$out/serial-$tag.log" | grep -a -m5 -i 'error' >> "$out/boot-report.txt"; kill "$pid"; break; fi
		if [[ $tag == second ]] && grep -aq 'BdsDxe: starting Boot[0-9A-F]* "BxOS-spike"' "$out/serial-$tag.log" 2>/dev/null; then echo "spike: nvram: the firmware started BxOS-spike from the disk" | tee -a "$out/boot-report.txt"; sleep 5; kill "$pid"; break; fi
		if (( !shotDone )) && grep -q 'spike: desktop-shot-now' "$out/serial-$tag.log" 2>/dev/null; then shot "$out/$tag-desktop.ppm"; shotDone=1; fi
		if (( (SECONDS - t0) / 20 > n )); then n=$(( (SECONDS - t0) / 20 )); shot "$out/$tag-t$(printf %04d $((SECONDS - t0))).ppm"; fi
	done
	wait "$pid" 2>/dev/null
	echo "$tag: ended after $((SECONDS - t0))s" | tee -a "$out/boot-report.txt"
	grep -a 'spike:' "$out/serial-$tag.log" >> "$out/boot-report.txt"
}
# No bootindex anywhere: with a QEMU boot order OVMF drops Boot#### entries whose path is not in it, and efibootmgr's
# short HD() path never is (seen on the first runs: the entry made on boot one was gone on boot two). Boot one finds
# a blank disk and falls through to the CD; boot two has no CD, so the firmware must start the BxOS-spike entry.
limit=1200; [[ $accel == tcg ]] && limit=3600
boot first "$limit" cd
boot second 300
for f in "$out"/*.ppm; do [[ -f "$f" ]] && ffmpeg -loglevel error -y -i "$f" "${f%.ppm}.png" && rm -f "$f"; done
pkill -f "swtpm socket --tpmstate dir=$out/tpm" || true
cat "$out/boot-report.txt"
