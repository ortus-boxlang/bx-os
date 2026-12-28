#!/usr/bin/env bash
# The live ISO's install test (docs/try/live-iso-plan.md, I7-3): one scenario is one unattended install under QEMU UEFI with a TPM
# (swtpm), then a boot of the installed disk alone, then a look at the disk from the host.
#
#   scenario.sh ARCH ISO NAME OUTDIR     ARCH x86_64 (aarch64 comes in I7-4); NAME a file try/iso/test/scenarios/NAME.json
#   SCENARIO_LIB=1 . scenario.sh         loads the functions only (tests/iso-scenario-test.sh)
#
# 1. install: the ISO and a blank 40 GiB disk; the answers, a password and (encrypted) a passphrase in QEMU fw_cfg
#    (opt/bxos/answers, opt/bxos/password, opt/bxos/passphrase; COMMAND-CONTRACT 13.89). bxos-installer-auto.service installs and
#    writes "bxos-auto: ok" or "bxos-auto: failed STEP" on the serial console, then powers off.
# 2. boot: the disk alone, same firmware variables and TPM. No QEMU bootindex anywhere (I7-0: with a boot order OVMF drops the
#    "BxOS" entry efibootmgr made), so the firmware must start that entry. An encrypted root must open with the TPM: nobody types.
#    After BOOT_SECONDS the machine is asked to power off (ACPI), so the journal is written out.
# 3. check: the disk on the host (qemu-nbd; cryptsetup with the passphrase when encrypted), read only: the account's home, Limine's
#    config, and the installed system's own journal (journalctl in an Arch container: Ubuntu's may not read Arch's journal format).
#    The boot passes when that journal shows the graphical target reached.
#
# Writes OUTDIR/report.txt (the last line is "scenario NAME: pass" or "scenario NAME: fail (why)"), serial-install.log,
# serial-boot.log, journal.txt, and PNG pictures (every 60 s and at the end of each boot). Exit 0 pass, 1 fail, 2 bad input.
# Needs (host): qemu-system-x86_64, qemu-img, qemu-nbd (sudo, nbd module), OVMF, swtpm, socat, jq, ffmpeg, cryptsetup, docker.
set -uo pipefail
SCENARIOS=${SCENARIOS:-$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/scenarios}
OVMF_CODE=${OVMF_CODE:-/usr/share/OVMF/OVMF_CODE_4M.fd}; OVMF_VARS=${OVMF_VARS:-/usr/share/OVMF/OVMF_VARS_4M.fd}
DISK_SIZE=${DISK_SIZE:-40G}; MEMORY=${MEMORY:-6144}; CPUS=${CPUS:-4}
INSTALL_SECONDS=${INSTALL_SECONDS:-7200}; BOOT_SECONDS=${BOOT_SECONDS:-300}
JOURNAL_IMAGE=${JOURNAL_IMAGE:-archlinux:latest}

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
		|| { echo "scenario: secrets come from fw_cfg, not *_file keys" >&2; return 1; }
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

# qemu_args OUT TAG [ISO]: the QEMU command line, one word per line. With ISO it is the install boot (the CD); without, the disk alone.
qemu_args() {
	local out=$1 tag=$2 iso=${3:-} accel=tcg cpu=max
	[[ -w /dev/kvm ]] && { accel=kvm; cpu=host; }
	printf '%s\n' qemu-system-x86_64 -machine q35 -accel "$accel" -cpu "$cpu" -m "$MEMORY" -smp "$CPUS" \
		-drive "if=pflash,format=raw,readonly=on,file=$OVMF_CODE" -drive "if=pflash,format=raw,file=$out/vars.fd" \
		-drive "file=$out/disk.qcow2,if=none,id=hd,format=qcow2" -device virtio-blk-pci,drive=hd \
		-chardev "socket,id=chrtpm,path=$out/tpm/sock" -tpmdev emulator,id=tpm0,chardev=chrtpm -device tpm-tis,tpmdev=tpm0 \
		-device virtio-vga -display none -netdev user,id=n0 -device virtio-net-pci,netdev=n0 \
		-serial "file:$out/serial-$tag.log" -qmp "unix:$out/qmp.sock,server,nowait"
	[[ -n "$iso" ]] && printf '%s\n' -drive "file=$iso,media=cdrom,if=none,id=cd,readonly=on" -device ide-cd,drive=cd
	return 0
}

# install_result LOG: ok, failed STEP, or nothing yet (the auto installer's last line on the serial console)
install_result() {
	local line
	line=$(tr -d '\r' < "$1" 2>/dev/null | grep -a -oE 'bxos-auto: (ok|failed [A-Za-z0-9_-]+)' | tail -1)
	echo "${line#bxos-auto: }"
}

# boot_entry LOG: the firmware entry OVMF started (its "BdsDxe: starting Boot0003 "BxOS"" line), or ""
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
		sudo docker run --rm -v "$mnt:/log:ro" "$JOURNAL_IMAGE" journalctl -D /log/journal --no-pager -o short-monotonic > "$OUT/journal.txt" 2>&1 || true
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
[[ "$ARCH" == x86_64 ]] || { echo "scenario: x86_64 only for now (aarch64 is I7-4)" >&2; exit 2; }
[[ -f "$ISO" ]] || { echo "scenario: no ISO at $ISO" >&2; exit 2; }
check_scenario "$ANSWERS" || exit 2
# absolute, for the Docker mount in inspect (a relative -v source reads as a volume name)
mkdir -p "$OUT/tpm"; OUT=$(cd "$OUT" && pwd); : > "$OUT/report.txt"
report "scenario $NAME: $(basename "$ISO"), accel $([[ -w /dev/kvm ]] && echo kvm || echo tcg), encrypted $(encrypted "$ANSWERS" && echo yes || echo no)"
qemu-img create -q -f qcow2 "$OUT/disk.qcow2" "$DISK_SIZE"
cp "$OVMF_VARS" "$OUT/vars.fd"
make_secrets "$ANSWERS" "$OUT/secrets"
mapfile -t fw < <(fw_cfg_args "$ANSWERS" "$OUT/secrets")

verdict=""
run_vm install "$INSTALL_SECONDS" install "$ISO" "${fw[@]}"
result=$(install_result "$OUT/serial-install.log")
report "install: ${result:-no result line}"
[[ "$result" == ok ]] || verdict="install ${result:-gave no result}"
if [[ -z "$verdict" ]]; then
	run_vm boot "$BOOT_SECONDS" boot ""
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
rm -rf "$OUT/secrets" "$OUT/mnt"
if [[ -z "$verdict" ]]; then report "scenario $NAME: pass"; exit 0; fi
report "scenario $NAME: fail ($verdict)"; exit 1
