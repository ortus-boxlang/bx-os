#!/usr/bin/env bash
# The live ISO's install test (docs/try/live-iso-plan.md, I7-3 and I7-4): one scenario is one unattended install under QEMU UEFI with
# a TPM (swtpm), then a boot of the installed disk alone, then a look at the disk from the host.
#
#   scenario.sh ARCH ISO NAME OUTDIR     ARCH x86_64 or aarch64; NAME a file try/iso/test/scenarios/NAME.json
#   SCENARIO_LIB=1 . scenario.sh         loads the functions only (tests/iso-scenario-test.sh)
#
# 1. install: the ISO and a blank 40 GiB disk (/dev/vda); the answers, a password and (encrypted) a passphrase. x86_64: in QEMU fw_cfg
#    (opt/bxos/answers, opt/bxos/password, opt/bxos/passphrase; COMMAND-CONTRACT 13.89). aarch64 (Arch Linux ARM's kernel has no
#    fw_cfg driver): on a small FAT disk labelled BXOS-AUTO (answers.json, password, passphrase), deleted when the install ends.
#    bxos-installer-auto.service installs and writes "bxos-auto: ok" or "bxos-auto: failed STEP" on the serial console, then powers off.
# 2. boot: the disk alone, same firmware variables and TPM. No QEMU bootindex anywhere (I7-0: with a boot order OVMF drops the
#    "BxOS" entry efibootmgr made), so the firmware must start that entry. An encrypted root must open with the TPM: nobody types.
#    After BOOT_SECONDS the machine is asked to power off (ACPI), so the journal is written out.
# 3. check: the disk on the host (qemu-nbd; cryptsetup with the passphrase when encrypted), read only: the account's home, Limine's
#    config, and the installed system's own journal (journalctl in an Arch container: Ubuntu's may not read Arch's journal format).
#    The boot passes when that journal shows the graphical target reached.
#
# Writes OUTDIR/report.txt (the last line is "scenario NAME: pass" or "scenario NAME: fail (why)"), serial-install.log,
# serial-boot.log, journal.txt, and PNG pictures (every 60 s and at the end of each boot). Exit 0 pass, 1 fail, 2 bad input.
# aarch64 runs on QEMU's virt machine with AAVMF; with no /dev/kvm (GitHub's arm runners) the CPU is emulated (TCG), so its time limits
# are longer. The journal is read in an Arch Linux ARM container there (scripts/alarm-container.sh makes bxos-alarm:latest).
# Needs (host): qemu-system-x86_64 or qemu-system-aarch64, qemu-img, qemu-nbd (sudo, nbd module), OVMF or AAVMF, swtpm, socat, jq,
# ffmpeg, cryptsetup, docker; on aarch64 also mkfs.vfat (dosfstools) and mcopy (mtools).
set -uo pipefail
SCENARIOS=${SCENARIOS:-$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/scenarios}
OVMF_CODE=${OVMF_CODE:-/usr/share/OVMF/OVMF_CODE_4M.fd}; OVMF_VARS=${OVMF_VARS:-/usr/share/OVMF/OVMF_VARS_4M.fd}
AAVMF_CODE=${AAVMF_CODE:-/usr/share/AAVMF/AAVMF_CODE.fd}; AAVMF_VARS=${AAVMF_VARS:-/usr/share/AAVMF/AAVMF_VARS.fd}
DISK_SIZE=${DISK_SIZE:-40G}; MEMORY=${MEMORY:-6144}; CPUS=${CPUS:-4}
# empty: limits and journal_image pick the CPU's default
INSTALL_SECONDS=${INSTALL_SECONDS:-}; BOOT_SECONDS=${BOOT_SECONDS:-}; JOURNAL_IMAGE=${JOURNAL_IMAGE:-}
ARCH=${ARCH:-x86_64}

# limits ARCH: the install and boot time limits in seconds, "INSTALL BOOT" (aarch64 is emulated on CI, so slower; a GitHub job has 6 h)
limits() {
	if [[ "$1" == aarch64 ]]; then echo "${INSTALL_SECONDS:-16200} ${BOOT_SECONDS:-900}"; else echo "${INSTALL_SECONDS:-7200} ${BOOT_SECONDS:-300}"; fi
}
# firmware ARCH: the UEFI code and variables files, one per line
firmware() { if [[ "$1" == aarch64 ]]; then printf '%s\n' "$AAVMF_CODE" "$AAVMF_VARS"; else printf '%s\n' "$OVMF_CODE" "$OVMF_VARS"; fi; }
# journal_image ARCH: the container that reads the installed system's journal (the official archlinux image is x86_64 only)
journal_image() { if [[ -n "$JOURNAL_IMAGE" ]]; then echo "$JOURNAL_IMAGE"; elif [[ "$1" == aarch64 ]]; then echo bxos-alarm:latest; else echo archlinux:latest; fi; }

# answer FILE FILTER: one value from the answers file (jq), "" when missing
answer() { jq -r "$2 // empty" "$1"; }
# encrypted FILE: the scenario's root is encrypted
encrypted() { [[ "$(answer "$1" '.encryption.enabled')" == true ]]; }

# check_scenario FILE: the answers make sense for this harness (the installer checks the rest)
check_scenario() {
	local f=$1
	[[ -f "$f" ]] || { echo "scenario: no $f" >&2; return 1; }
	jq -e . "$f" >/dev/null 2>&1 || { echo "scenario: $f is not JSON" >&2; return 1; }
	[[ "$(answer "$f" '.disk.device')" == /dev/vda ]] || { echo "scenario: disk.device must be /dev/vda (the test disk)" >&2; return 1; }
	[[ -n "$(answer "$f" '.account.user')" ]] || { echo "scenario: account.user is missing" >&2; return 1; }
	[[ -z "$(answer "$f" '.account.password_file')$(answer "$f" '.encryption.passphrase_file')" ]] \
		|| { echo "scenario: the harness hands over the secrets, not *_file keys" >&2; return 1; }
	return 0
}

# make_secrets FILE DIR: a password (and a passphrase when encrypted) for this run only, mode 600, with no newline: the installer drops
# it when it stages the key, and cryptsetup --key-file on the host reads every byte
make_secrets() {
	local f=$1 dir=$2
	install -d -m 700 "$dir"
	(umask 077; head -c 18 /dev/urandom | base64 | tr -d '/+=\n' > "$dir/password")
	if encrypted "$f"; then (umask 077; head -c 18 /dev/urandom | base64 | tr -d '/+=\n' > "$dir/passphrase"); fi
	return 0
}

# fw_cfg_args FILE DIR: the -fw_cfg options for the install boot (files, so no secret is on the QEMU command line)
fw_cfg_args() {
	local f=$1 dir=$2
	echo "-fw_cfg"; echo "name=opt/bxos/answers,file=$f"
	echo "-fw_cfg"; echo "name=opt/bxos/password,file=$dir/password"
	if [[ -f "$dir/passphrase" ]]; then echo "-fw_cfg"; echo "name=opt/bxos/passphrase,file=$dir/passphrase"; fi
	return 0
}

# answers_disk FILE DIR IMG: the aarch64 answers disk, a FAT file system labelled BXOS-AUTO (no partition table) with answers.json,
# password and passphrase (when DIR has one), mode 600: it holds the secrets until the install ends
answers_disk() {
	local f=$1 dir=$2 img=$3
	rm -f "$img"
	(umask 077; mkfs.vfat -C -n BXOS-AUTO "$img" 8192 >/dev/null) || { echo "scenario: mkfs.vfat failed" >&2; return 1; }
	MTOOLS_SKIP_CHECK=1 mcopy -i "$img" "$f" ::answers.json && MTOOLS_SKIP_CHECK=1 mcopy -i "$img" "$dir/password" ::password \
		|| { echo "scenario: mcopy failed" >&2; return 1; }
	if [[ -f "$dir/passphrase" ]]; then MTOOLS_SKIP_CHECK=1 mcopy -i "$img" "$dir/passphrase" ::passphrase || { echo "scenario: mcopy failed" >&2; return 1; }; fi
	return 0
}

# answer_args ARCH FILE DIR OUT: the QEMU options that hand the answers and secrets to the install boot. x86_64: fw_cfg files.
# aarch64: OUT/answers.img (answers_disk) on the SCSI bus, so the target disk stays /dev/vda.
answer_args() {
	local arch=$1 f=$2 dir=$3 out=$4
	if [[ "$arch" != aarch64 ]]; then fw_cfg_args "$f" "$dir"; return; fi
	answers_disk "$f" "$dir" "$out/answers.img" || return 1
	printf '%s\n' -drive "file=$out/answers.img,format=raw,if=none,id=auto,readonly=on" -device scsi-hd,drive=auto,bus=scsi0.0
}

# qemu_args OUT TAG [ISO]: the QEMU command line for $ARCH, one word per line. With ISO it is the install boot (the CD); without, the
# disk alone. aarch64: the virt machine has no IDE, so the CD (and the answers disk) are on virtio-scsi.
qemu_args() {
	local out=$1 tag=$2 iso=${3:-} accel=tcg cpu=max code
	[[ -w /dev/kvm ]] && { accel=kvm; cpu=host; }
	code=$(firmware "$ARCH" | head -1)
	if [[ "$ARCH" == aarch64 ]]; then
		printf '%s\n' qemu-system-aarch64 -machine virt -accel "$accel" -cpu "$cpu"
	else
		printf '%s\n' qemu-system-x86_64 -machine q35 -accel "$accel" -cpu "$cpu"
	fi
	printf '%s\n' -m "$MEMORY" -smp "$CPUS" \
		-drive "if=pflash,format=raw,readonly=on,file=$code" -drive "if=pflash,format=raw,file=$out/vars.fd" \
		-drive "file=$out/disk.qcow2,if=none,id=hd,format=qcow2" -device virtio-blk-pci,drive=hd \
		-chardev "socket,id=chrtpm,path=$out/tpm/sock" -tpmdev emulator,id=tpm0,chardev=chrtpm \
		-display none -netdev user,id=n0 -device virtio-net-pci,netdev=n0 \
		-serial "file:$out/serial-$tag.log" -qmp "unix:$out/qmp.sock,server,nowait"
	if [[ "$ARCH" == aarch64 ]]; then
		printf '%s\n' -device tpm-tis-device,tpmdev=tpm0 -device virtio-gpu-pci -device virtio-scsi-pci,id=scsi0
		[[ -n "$iso" ]] && printf '%s\n' -drive "file=$iso,media=cdrom,if=none,id=cd,readonly=on" -device scsi-cd,drive=cd,bus=scsi0.0
	else
		printf '%s\n' -device tpm-tis,tpmdev=tpm0 -device virtio-vga
		[[ -n "$iso" ]] && printf '%s\n' -drive "file=$iso,media=cdrom,if=none,id=cd,readonly=on" -device ide-cd,drive=cd
	fi
	return 0
}

# install_result LOG: ok, failed STEP, or nothing yet (the auto installer's last line on the serial console)
install_result() {
	local line
	line=$(tr -d '\r' < "$1" 2>/dev/null | grep -a -oE 'bxos-auto: (ok|failed [A-Za-z0-9_-]+)' | tail -1)
	echo "${line#bxos-auto: }"
}

# boot_entry LOG: the firmware entry OVMF or AAVMF started (its "BdsDxe: starting Boot0003 "BxOS"" line), or ""
boot_entry() { tr -d '\r' < "$1" 2>/dev/null | grep -a -oE 'BdsDxe: starting Boot[0-9A-F]+ "[^"]*"' | tail -1 | sed -E 's/.*"([^"]*)"/\1/'; }

# journal_verdict FILE: pass when the installed system's journal reached the graphical target, else the reason
journal_verdict() {
	local j=$1
	[[ -s "$j" ]] || { echo "no journal on the installed disk (the system never started)"; return 1; }
	if grep -qE 'Reached target (graphical\.target|Graphical Interface)' "$j"; then echo pass; return 0; fi
	if grep -qE 'Reached target (multi-user\.target|Multi-User System)' "$j"; then echo "multi-user reached, the graphical target not"; return 1; fi
	echo "the journal never reached multi-user"; return 1
}

report() { echo "$*" | tee -a "$OUT/report.txt"; }
qmp() { { printf '{"execute":"qmp_capabilities"}\n%s\n' "$1"; sleep 1; } | socat - "UNIX-CONNECT:$OUT/qmp.sock" >/dev/null 2>&1; }
shot() { qmp "{\"execute\":\"screendump\",\"arguments\":{\"filename\":\"$1\"}}"; }
start_tpm() {
	pgrep -f "swtpm socket --tpmstate dir=$OUT/tpm" >/dev/null && return 0
	swtpm socket --tpmstate "dir=$OUT/tpm" --ctrl "type=unixio,path=$OUT/tpm/sock" --tpm2 --daemon
}

# run_vm TAG LIMIT WATCH [ISO] [FW_CFG...]: runs QEMU until it powers off or LIMIT seconds; WATCH is install or boot
run_vm() {
	local tag=$1 limit=$2 watch=$3 iso=${4:-} t0=$SECONDS n=0 pid args=() result asked=0
	shift 4
	mapfile -t args < <(qemu_args "$OUT" "$tag" "$iso")
	start_tpm; rm -f "$OUT/qmp.sock"
	"${args[@]}" "$@" & pid=$!
	while kill -0 "$pid" 2>/dev/null; do
		sleep 5
		if (( (SECONDS - t0) / 60 > n )); then n=$(( (SECONDS - t0) / 60 )); shot "$OUT/$tag-$(printf %03d "$n")m.ppm"; fi
		if [[ $watch == install ]]; then
			result=$(install_result "$OUT/serial-$tag.log")
			[[ $result == failed* ]] && { shot "$OUT/$tag-failed.ppm"; sleep 3; kill "$pid" 2>/dev/null; break; }
		elif (( !asked && SECONDS - t0 >= limit )); then
			shot "$OUT/$tag-end.ppm"; qmp '{"execute":"system_powerdown"}'; asked=1; limit=$(( limit + 120 ))
			continue
		fi
		if (( SECONDS - t0 > limit )); then report "$tag: still running after $((SECONDS - t0)) s, stopped"; kill "$pid"; break; fi
	done
	wait "$pid" 2>/dev/null
	report "$tag: QEMU ended after $((SECONDS - t0)) s"
}

# inspect: the disk on the host, read only; writes journal.txt and reports what it finds; 1 when any check fails
inspect() {
	local dev=/dev/nbd0 root mnt="$OUT/mnt" user bad=0
	user=$(answer "$ANSWERS" '.account.user')
	sudo modprobe nbd max_part=8
	sudo qemu-nbd --read-only --connect="$dev" "$OUT/disk.qcow2" || { report "check: qemu-nbd failed"; return 1; }
	sleep 2; sudo partprobe "$dev" 2>/dev/null || true; sleep 1
	root="${dev}p2"
	if encrypted "$ANSWERS"; then
		sudo cryptsetup open --readonly --key-file "$OUT/secrets/passphrase" "$root" bxos-test-root || { report "check: the passphrase does not open the root"; sudo qemu-nbd --disconnect "$dev"; return 1; }
		root=/dev/mapper/bxos-test-root
	fi
	mkdir -p "$mnt"
	if sudo mount -o ro,subvol=@ "$root" "$mnt"; then
		sudo test -d "$mnt/home/$user" 2>/dev/null || sudo mount -o ro,subvol=@home "$root" "$mnt/home" 2>/dev/null || true
		if sudo test -d "$mnt/home/$user"; then report "check: /home/$user exists"; else report "check: /home/$user is missing"; bad=1; fi
		sudo umount -R "$mnt"
	else
		report "check: the root does not mount"; bad=1
	fi
	if sudo mount -o ro,subvol=@log "$root" "$mnt"; then
		sudo docker run --rm -v "$mnt:/log:ro" "$(journal_image "$ARCH")" journalctl -D /log/journal --no-pager -o short-monotonic > "$OUT/journal.txt" 2>&1 || true
		sudo umount "$mnt"
	else
		report "check: the @log subvolume does not mount"; bad=1
	fi
	if sudo mount -o ro "${dev}p1" "$mnt" 2>/dev/null; then
		if sudo test -f "$mnt/limine.conf" || sudo test -f "$mnt/EFI/BOOT/limine.conf"; then report "check: limine.conf on the ESP"; else report "check: no limine.conf on the ESP"; bad=1; fi
		sudo umount "$mnt"
	else
		report "check: the ESP does not mount"; bad=1
	fi
	encrypted "$ANSWERS" && sudo cryptsetup close bxos-test-root
	sudo qemu-nbd --disconnect "$dev" >/dev/null
	return "$bad"
}

[[ "${SCENARIO_LIB:-0}" == 1 ]] && return 0

[[ $# -eq 4 ]] || { echo "usage: scenario.sh ARCH ISO NAME OUTDIR" >&2; exit 2; }
ARCH=$1; ISO=$2; NAME=$3; OUT=$4; ANSWERS="$SCENARIOS/$NAME.json"
[[ "$ARCH" == x86_64 || "$ARCH" == aarch64 ]] || { echo "scenario: ARCH must be x86_64 or aarch64, not $ARCH" >&2; exit 2; }
[[ -f "$ISO" ]] || { echo "scenario: no ISO at $ISO" >&2; exit 2; }
check_scenario "$ANSWERS" || exit 2
# absolute, for the Docker mount in inspect (a relative -v source reads as a volume name)
mkdir -p "$OUT/tpm"; OUT=$(cd "$OUT" && pwd); : > "$OUT/report.txt"
read -r install_limit boot_limit < <(limits "$ARCH")
report "scenario $NAME: $(basename "$ISO"), $ARCH, accel $([[ -w /dev/kvm ]] && echo kvm || echo tcg), encrypted $(encrypted "$ANSWERS" && echo yes || echo no)"
qemu-img create -q -f qcow2 "$OUT/disk.qcow2" "$DISK_SIZE"
cp "$(firmware "$ARCH" | tail -1)" "$OUT/vars.fd"
make_secrets "$ANSWERS" "$OUT/secrets"
verdict=""
fw=()
# (a process substitution's exit status is lost: no options means it failed)
mapfile -t fw < <(answer_args "$ARCH" "$ANSWERS" "$OUT/secrets" "$OUT")
if [[ ${#fw[@]} == 0 ]]; then
	rm -rf "$OUT/secrets" "$OUT/answers.img"; report "scenario $NAME: fail (the answers could not be handed over)"; exit 1
fi

run_vm install "$install_limit" install "$ISO" "${fw[@]}"
# the answers disk holds the secrets: gone once the install ends
rm -f "$OUT/answers.img"
result=$(install_result "$OUT/serial-install.log")
report "install: ${result:-no result line}"
[[ "$result" == ok ]] || verdict="install ${result:-gave no result}"
if [[ -z "$verdict" ]]; then
	run_vm boot "$boot_limit" boot ""
	entry=$(boot_entry "$OUT/serial-boot.log")
	report "boot: the firmware started ${entry:+\"$entry\"}${entry:-no entry it named on the serial console}"
	# the factory's entry, not the firmware's fallback (EFI/BOOT/BOOTX64.EFI would boot too): the I7-0 regression
	[[ "$entry" == BxOS ]] || verdict="boot: the firmware did not start the BxOS entry"
	inspect || [[ -n "$verdict" ]] || verdict="a disk check failed"
	j=$(journal_verdict "$OUT/journal.txt"); report "boot: $j"
	[[ -z "$verdict" && "$j" != pass ]] && verdict="boot: $j"
fi
pkill -f "swtpm socket --tpmstate dir=$OUT/tpm" || true
for f in "$OUT"/*.ppm; do [[ -f "$f" ]] && ffmpeg -loglevel error -y -i "$f" "${f%.ppm}.png" && rm -f "$f"; done
rm -rf "$OUT/secrets" "$OUT/mnt" "$OUT/answers.img"
if [[ -z "$verdict" ]]; then report "scenario $NAME: pass"; exit 0; fi
report "scenario $NAME: fail ($verdict)"; exit 1
