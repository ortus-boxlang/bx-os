#!/usr/bin/env bash
# The live ISO's install test (website/docs/try/live-iso-plan.md, I7-3 and I7-4): one scenario is one unattended install under QEMU UEFI with
# a TPM (swtpm), then a boot of the installed disk alone, then a look at the disk from the host.
#
#   scenario.sh ARCH ISO NAME OUTDIR     ARCH x86_64 or aarch64; NAME a file try/iso/test/scenarios/NAME.json
#   scenario.sh x86_64 ISO pages OUTDIR  the installer pages demo: no install, pictures and a video of every page (below)
#   scenario.sh x86_64 ISO tour OUTDIR   the tour demo: no install, pictures and a video of every tour page (below)
#   SCENARIO_LIB=1 . scenario.sh         loads the functions only (tests/iso-scenario-test.sh)
#
# 0. fixture (alongside and manual scenarios): the scenario's "test.partitions" are made on the disk first, each with a real file system,
#    a marker file of random bytes (its sha256 kept), and on an ESP the loader files of the system it stands for. Nothing there boots:
#    the systems are stand-ins, enough for the installer's probe (shrink sizes, loaders) and for the checks after.
# 1. install: the ISO and the disk (/dev/vda; blank 40 GiB, or "test.disk_size" with the fixture); the answers, a password and (encrypted) a passphrase. x86_64: in QEMU fw_cfg
#    (opt/bxos/answers, opt/bxos/password, opt/bxos/passphrase; COMMAND-CONTRACT 13.89). aarch64 (Arch Linux ARM's kernel has no
#    fw_cfg driver): on a small FAT disk labelled BXOS-AUTO (answers.json, password, passphrase), deleted when the install ends.
#    bxos-installer-auto.service installs and writes "bxos-auto: ok" or "bxos-auto: failed STEP" on the serial console, then powers off.
# 2. boot: the disk alone, same firmware variables and TPM. No QEMU bootindex anywhere (I7-0: with a boot order OVMF drops the
#    "BxOS" entry efibootmgr made), so the firmware must start that entry. An encrypted root must open with the TPM: nobody types.
#    After BOOT_SECONDS the machine is asked to power off (ACPI), so the journal is written out.
# 3. check: the disk on the host (qemu-nbd; cryptsetup with the passphrase when encrypted), read only: the account's home, Limine's
#    config, and the installed system's own journal (journalctl in an Arch container: Ubuntu's may not read Arch's journal format).
#    The boot passes when that journal shows the graphical target reached. With a fixture, "test.expect" is checked too: the partitions
#    kept still have their file system and marker (an ESP its loader files), the sizes ("size_bytes", by partition number), the
#    partitions gone ("gone": no file system with their UUID left), and Limine's menu entries ("menu"). "test.network": false runs the
#    install and the boot with no network card (-nic none), and "test.expect.finished": true checks that the whole of BxOS was installed
#    (a package list, no /var/lib/bxos/finish-online.json): the offline scenario, which the packaged ISO must pass from its own mirror copy.
# The answers handed to the installer are the scenario file without its "test" block.
# pages (x86_64): the ISO boots with QEMU fw_cfg opt/bxos/demo=pages and no answers, so installer auto installs nothing and writes
#    /run/bxos-demo.json; the live session's `live welcome --boot` then shows the Welcome card and every installer page in turn with
#    made-up data (`live install --demo --cycle`, COMMAND-CONTRACT 13.92). After PAGES_SECONDS (480) the machine is asked to power off.
#    Writes pages-NNN.png (every second frame, so each page at least once), pages.mp4 and pages-start.png; it passes when it has pictures.
# tour (x86_64): the same with opt/bxos/demo=tour: `live welcome --boot` shows the Welcome card, then the tour's seven pages and its end
#    card (`tour open --demo --cycle`, COMMAND-CONTRACT 13.91; page 2 presses Show me, so the launcher shows in the card's place), then the
#    start button menu and the Help and About panel (13.94). After
#    TOUR_SECONDS (360) the machine is asked to power off. Writes tour-NNN.png, tour.mp4 and tour-start.png.
#
# Writes OUTDIR/report.txt (the last line is "scenario NAME: pass" or "scenario NAME: fail (why)"), serial-install.log,
# serial-boot.log, journal.txt, PNG pictures (every 60 s and at the end of each boot), and for each run (install, boot) TAG.mp4, a video
# sped up about 12 times, and TAG-start.png, its first frames on one sheet (FRAMES=0 skips both). Exit 0 pass, 1 fail, 2 bad input.
# aarch64 runs on QEMU's virt machine with AAVMF; with no /dev/kvm (GitHub's arm runners) the CPU is emulated (TCG), so its time limits
# are longer, and pointer authentication uses QEMU's own cheap algorithm (pauth-impdef) instead of QARMA, which is slow to emulate. The journal is read in an Arch Linux ARM container there (scripts/alarm-container.sh makes bxos-alarm:latest).
# Needs (host): qemu-system-x86_64 or qemu-system-aarch64, qemu-img, qemu-nbd (sudo, nbd module), OVMF or AAVMF, swtpm, socat, jq,
# ffmpeg, cryptsetup, docker; on aarch64 also mkfs.vfat (dosfstools) and mcopy (mtools); for a fixture sfdisk, mkfs.vfat, mkfs.ntfs
# (ntfs-3g), mkfs.ext4 and mkfs.btrfs.
set -uo pipefail
SCENARIOS=${SCENARIOS:-$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/scenarios}
OVMF_CODE=${OVMF_CODE:-/usr/share/OVMF/OVMF_CODE_4M.fd}; OVMF_VARS=${OVMF_VARS:-/usr/share/OVMF/OVMF_VARS_4M.fd}
AAVMF_CODE=${AAVMF_CODE:-/usr/share/AAVMF/AAVMF_CODE.fd}; AAVMF_VARS=${AAVMF_VARS:-/usr/share/AAVMF/AAVMF_VARS.fd}
DISK_SIZE=${DISK_SIZE:-}; MEMORY=${MEMORY:-6144}; CPUS=${CPUS:-4}
# empty: limits and journal_image pick the CPU's default
INSTALL_SECONDS=${INSTALL_SECONDS:-}; BOOT_SECONDS=${BOOT_SECONDS:-}; JOURNAL_IMAGE=${JOURNAL_IMAGE:-}
ARCH=${ARCH:-x86_64}
# the host block device the disk image is connected to (qemu-nbd)
NBD_DEV=${NBD_DEV:-/dev/nbd0}

# limits ARCH: the install and boot time limits in seconds, "INSTALL BOOT" (aarch64 is emulated on CI, so slower; a GitHub job has 6 h)
limits() {
	if [[ "$1" == aarch64 ]]; then echo "${INSTALL_SECONDS:-16200} ${BOOT_SECONDS:-900}"; else echo "${INSTALL_SECONDS:-7200} ${BOOT_SECONDS:-300}"; fi
}
# firmware ARCH: the UEFI code and variables files, one per line
firmware() { if [[ "$1" == aarch64 ]]; then printf '%s\n' "$AAVMF_CODE" "$AAVMF_VARS"; else printf '%s\n' "$OVMF_CODE" "$OVMF_VARS"; fi; }
# journal_image ARCH: the container that reads the installed system's journal (the official archlinux image is x86_64 only)
journal_image() { if [[ -n "$JOURNAL_IMAGE" ]]; then echo "$JOURNAL_IMAGE"; elif [[ "$1" == aarch64 ]]; then echo bxos-alarm:latest; else echo archlinux:latest; fi; }

# cpu ARCH ACCEL: the -cpu value (the host's with KVM; emulated aarch64 skips QARMA, the slow part of pointer authentication)
cpu() {
	if [[ "$2" == kvm ]]; then echo host; elif [[ "$1" == aarch64 ]]; then echo max,pauth-impdef=on; else echo max; fi
}
# disk_size FILE: the test disk's size (DISK_SIZE, else the scenario's test.disk_size, else 40G)
disk_size() {
	if [[ -n "$DISK_SIZE" ]]; then echo "$DISK_SIZE"; return; fi
	local s; s=$(answer "$1" '.test.disk_size'); echo "${s:-40G}"
}

# answer FILE FILTER: one value from the answers file (jq), "" when missing
answer() { jq -r "$2 // empty" "$1"; }
# no_network FILE: whether the scenario runs with no network ("test.network": false, the packaged ISO's offline install)
# (jq's // takes false as missing, so compare instead)
no_network() { [[ "$(jq -r '.test.network == false' "$1")" == true ]]; }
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
	jq -e '(.test.partitions // []) | all(.size_mib > 0 and (.fs | IN("vfat","ntfs","ext4","btrfs")))' "$f" >/dev/null \
		|| { echo "scenario: each test partition needs size_mib and fs vfat, ntfs, ext4 or btrfs" >&2; return 1; }
	jq -e '(.test.partitions // []) as $p | ((.test.expect.kept // []) + (.test.expect.gone // []) + ((.test.expect.size_bytes // {}) | keys | map(tonumber)))
		| all(. >= 1 and . <= ($p | length))' "$f" >/dev/null || { echo "scenario: test.expect names a partition the fixture does not make" >&2; return 1; }
	return 0
}

# installer_answers FILE OUT: the answers the installer gets, the scenario without its "test" block (mode 600, in OUT)
installer_answers() { (umask 077; jq 'del(.test)' "$1" > "$2"); }

# fixture_script FILE: the sfdisk script for the scenario's test partitions (GPT; an ESP, Microsoft basic data for NTFS, Linux else)
fixture_script() {
	echo "label: gpt"
	jq -r '.test.partitions[] | "size=\(.size_mib)MiB, type=" + (if .esp then "U" elif .fs == "ntfs" then "EBD0A0A2-B9E5-4433-87C0-68B6B72699C7" else "L" end)' "$1"
}

# mkfs_for FS DEVICE: makes the file system (labels like the systems they stand for)
mkfs_for() {
	case $1 in
		vfat) sudo mkfs.vfat -F 32 -n EFI "$2" >/dev/null ;;
		ntfs) sudo mkfs.ntfs -Q -L Windows "$2" >/dev/null ;;
		ext4) sudo mkfs.ext4 -q -L ubuntu "$2" ;;
		btrfs) sudo mkfs.btrfs -q -f -L fedora "$2" >/dev/null ;;
		*) return 1 ;;
	esac
}

# mount_ro FS DEVICE DIR / mount_rw FS DEVICE DIR: NTFS through ntfs-3g; ext4 read only without replaying its journal
mount_ro() {
	case $1 in
		ntfs) sudo mount -t ntfs-3g -o ro "$2" "$3" ;;
		ext4) sudo mount -o ro,noload "$2" "$3" ;;
		*) sudo mount -o ro "$2" "$3" ;;
	esac
}
mount_rw() { if [[ "$1" == ntfs ]]; then sudo mount -t ntfs-3g "$2" "$3"; else sudo mount "$2" "$3"; fi; }

# make_fixture FILE: the scenario's partitions on $OUT/disk.qcow2, each with its marker (an ESP with its loader files); writes
# $OUT/fixture.txt, one line per partition: NUMBER FS UUID SHA256 (the marker's, or "-" on an ESP). 1 when any step fails.
make_fixture() {
	local f=$1 dev=$NBD_DEV mnt="$OUT/mnt" n=0 fs esp uuid sum file
	[[ "$(jq '.test.partitions // [] | length' "$f")" -gt 0 ]] || return 0
	sudo modprobe nbd max_part=8
	sudo qemu-nbd --connect="$dev" "$OUT/disk.qcow2" || { report "fixture: qemu-nbd failed"; return 1; }
	sleep 2
	fixture_script "$f" | sudo sfdisk -q "$dev" >/dev/null || { report "fixture: sfdisk failed"; sudo qemu-nbd --disconnect "$dev" >/dev/null; return 1; }
	sudo partprobe "$dev" 2>/dev/null || true; sleep 1
	mkdir -p "$mnt"; : > "$OUT/fixture.txt"
	# (fd 3: mkfs and sudo inside the loop must not read the list)
	while read -r fs esp <&3; do
		n=$((n + 1))
		mkfs_for "$fs" "${dev}p$n" && mount_rw "$fs" "${dev}p$n" "$mnt" || { report "fixture: partition $n ($fs) failed"; sudo qemu-nbd --disconnect "$dev" >/dev/null; return 1; }
		sum=-
		if [[ "$esp" == true ]]; then
			while read -r file <&4; do
				sudo install -D -m 644 /dev/null "$mnt/$file" && head -c 4096 /dev/urandom | sudo tee "$mnt/$file" >/dev/null
			done 4< <(jq -r --argjson i "$((n - 1))" '.test.partitions[$i].files[]?' "$f")
		else
			head -c 1048576 /dev/urandom | sudo tee "$mnt/bxos-test-marker" >/dev/null
			sum=$(sudo sha256sum "$mnt/bxos-test-marker" | cut -d' ' -f1)
		fi
		sudo umount "$mnt"
		uuid=$(sudo blkid -o value -s UUID "${dev}p$n")
		echo "$n $fs $uuid $sum" >> "$OUT/fixture.txt"
	done 3< <(jq -r '.test.partitions[] | "\(.fs) \(.esp // false)"' "$f")
	sudo qemu-nbd --disconnect "$dev" >/dev/null
	report "fixture: $n partitions ($(cut -d' ' -f2 "$OUT/fixture.txt" | tr '\n' ' ' | sed 's/ $//'))"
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
	local out=$1 tag=$2 iso=${3:-} accel=tcg code
	[[ -w /dev/kvm ]] && accel=kvm
	code=$(firmware "$ARCH" | head -1)
	if [[ "$ARCH" == aarch64 ]]; then
		printf '%s\n' qemu-system-aarch64 -machine virt -accel "$accel" -cpu "$(cpu "$ARCH" "$accel")"
	else
		printf '%s\n' qemu-system-x86_64 -machine q35 -accel "$accel" -cpu "$(cpu "$ARCH" "$accel")"
	fi
	printf '%s\n' -m "$MEMORY" -smp "$CPUS" \
		-drive "if=pflash,format=raw,readonly=on,file=$code" -drive "if=pflash,format=raw,file=$out/vars.fd" \
		-drive "file=$out/disk.qcow2,if=none,id=hd,format=qcow2" -device virtio-blk-pci,drive=hd \
		-chardev "socket,id=chrtpm,path=$out/tpm/sock" -tpmdev emulator,id=tpm0,chardev=chrtpm \
		-display none -serial "file:$out/serial-$tag.log" -qmp "unix:$out/qmp.sock,server,nowait"
	# "test.network": false: no network card at all, so the install and the first boot cannot reach anything
	if [[ -n "${ANSWERS:-}" ]] && no_network "$ANSWERS"; then printf '%s\n' -nic none; else printf '%s\n' -netdev user,id=n0 -device virtio-net-pci,netdev=n0; fi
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
# runner_dns: what this runner's resolver gives for the GitHub hosts. QEMU's user network asks it for the VM, so an odd answer in the VM
# (api.github.com as 127.0.0.2 once) shows here too when it comes from the runner, not from the live system.
runner_dns() {
	local host ip
	for host in api.github.com github.com; do
		ip=$(getent hosts "$host" 2>/dev/null | awk '{ printf "%s ", $1 }')
		echo "runner dns $host: ${ip:-no answer}"
	done
}

# demo_args NAME: the QEMU options of a demo (pages or tour): fw_cfg opt/bxos/demo (a string, no file) and no answers, so nothing is
# installed
demo_args() { printf '%s\n' -fw_cfg "name=opt/bxos/demo,string=${1:-pages}"; }

# keep_page_frames DIR EVERY [NAME]: every EVERYth frame of DIR becomes OUT/NAME-NNN.png (NAME: pages); prints how many were kept
keep_page_frames() {
	local d=$1 every=$2 name=${3:-pages} i=0 n=0 f
	for f in "$d"/*.ppm; do
		[[ -s "$f" ]] || continue
		if (( i % every == 0 )) && ffmpeg -loglevel error -y -i "$f" -vf "scale=1280:-2" "$OUT/$name-$(printf %03d "$n").png"; then n=$((n + 1)); fi
		i=$((i + 1))
	done
	echo "$n"
}

# make_videos: each run's frames (OUT/frames-TAG, about one every 3 s) become TAG.mp4 (4 frames a second, so about 12 times real speed) and
# TAG-start.png, the first 12 frames on one sheet (the boot splash, then the desktop); the frames are removed
make_videos() {
	local d tag n
	for d in "$OUT"/frames-*; do
		[[ -d "$d" ]] || continue
		tag=${d##*/frames-}
		n=$(find "$d" -name '*.ppm' -size +0 | wc -l)
		if (( n > 0 )); then
			ffmpeg -loglevel error -y -framerate 4 -pattern_type glob -i "$d/*.ppm" -vf "scale=1280:-2" -c:v libx264 -pix_fmt yuv420p "$OUT/$tag.mp4" \
				|| echo "video: $tag.mp4 could not be made" >&2
			ffmpeg -loglevel error -y -pattern_type glob -i "$d/*.ppm" -vf "select='lt(n,12)',scale=640:-2,tile=4x3" -frames:v 1 "$OUT/$tag-start.png" \
				|| echo "video: $tag-start.png could not be made" >&2
		fi
		rm -rf "$d"
	done
}
qmp() { { printf '{"execute":"qmp_capabilities"}\n%s\n' "$1"; sleep 1; } | socat - "UNIX-CONNECT:$OUT/qmp.sock" >/dev/null 2>&1; }
shot() { qmp "{\"execute\":\"screendump\",\"arguments\":{\"filename\":\"$1\"}}"; }
start_tpm() {
	pgrep -f "swtpm socket --tpmstate dir=$OUT/tpm" >/dev/null && return 0
	swtpm socket --tpmstate "dir=$OUT/tpm" --ctrl "type=unixio,path=$OUT/tpm/sock" --tpm2 --daemon
}

# run_vm TAG LIMIT WATCH [ISO] [FW_CFG...]: runs QEMU until it powers off or LIMIT seconds; WATCH is install or boot. With FRAMES=1 (the
# default) a frame is kept every few seconds in OUT/frames-TAG, for the video (make_videos)
run_vm() {
	local tag=$1 limit=$2 watch=$3 iso=${4:-} t0=$SECONDS n=0 k=0 pid args=() result asked=0
	shift 4
	mapfile -t args < <(qemu_args "$OUT" "$tag" "$iso")
	start_tpm; rm -f "$OUT/qmp.sock"
	[[ ${FRAMES:-1} == 1 ]] && mkdir -p "$OUT/frames-$tag"
	"${args[@]}" "$@" & pid=$!
	while kill -0 "$pid" 2>/dev/null; do
		sleep 2
		if [[ ${FRAMES:-1} == 1 ]]; then shot "$OUT/frames-$tag/$(printf %05d "$k").ppm"; k=$((k + 1)); fi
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

# partitions DEV: the partitions of the connected disk, one device per line
partitions() { local p; for p in "$1"p*; do [[ -b "$p" ]] && echo "$p"; done; return 0; }

# find_esp DEV MNT: BxOS's ESP, the FAT partition with limine.conf (at its top or in EFI/BOOT), or ""
find_esp() {
	local p
	for p in $(partitions "$1"); do
		[[ "$(sudo blkid -o value -s TYPE "$p")" == vfat ]] || continue
		sudo mount -o ro "$p" "$2" 2>/dev/null || continue
		if sudo test -f "$2/limine.conf" || sudo test -f "$2/EFI/BOOT/limine.conf"; then sudo umount "$2"; echo "$p"; return 0; fi
		sudo umount "$2"
	done
	return 0
}

# find_root DEV MNT: BxOS's root, the LUKS partition when encrypted, else the btrfs partition with an @ subvolume (a stand-in Fedora's
# btrfs has none), or ""
find_root() {
	local p
	for p in $(partitions "$1"); do
		if encrypted "$ANSWERS"; then [[ "$(sudo blkid -o value -s TYPE "$p")" == crypto_LUKS ]] && { echo "$p"; return 0; }; continue; fi
		[[ "$(sudo blkid -o value -s TYPE "$p")" == btrfs ]] || continue
		sudo mount -o ro,subvol=@ "$p" "$2" 2>/dev/null || continue
		sudo umount "$2"; echo "$p"; return 0
	done
	return 0
}

# check_fixture DEV MNT: test.expect against the disk after the install (fixture.txt has what make_fixture made, limine.conf the menu);
# reports each check, 1 when any fails
check_fixture() {
	local dev=$1 mnt=$2 bad=0 ok n fs uuid sum now file size name
	[[ -f "$OUT/fixture.txt" ]] || return 0
	for n in $(jq -r '.test.expect.kept[]?' "$ANSWERS"); do
		read -r _ fs uuid sum < <(awk -v n="$n" '$1 == n' "$OUT/fixture.txt")
		now=$(sudo blkid -o value -s UUID "${dev}p$n" 2>/dev/null)
		if [[ "$now" != "$uuid" ]]; then report "check: partition $n ($fs) is no longer there (UUID ${now:-none}, was $uuid)"; bad=1; continue; fi
		if ! mount_ro "$fs" "${dev}p$n" "$mnt" 2>/dev/null; then report "check: partition $n ($fs) does not mount"; bad=1; continue; fi
		ok=1
		if [[ "$sum" == - ]]; then
			while read -r file <&3; do
				sudo test -f "$mnt/$file" || { report "check: partition $n lost $file"; ok=0; }
			done 3< <(jq -r --argjson i "$((n - 1))" '.test.partitions[$i].files[]?' "$ANSWERS")
		elif [[ "$(sudo sha256sum "$mnt/bxos-test-marker" 2>/dev/null | cut -d' ' -f1)" != "$sum" ]]; then
			report "check: partition $n ($fs) lost its data"; ok=0
		fi
		sudo umount "$mnt"
		if (( ok )); then report "check: partition $n ($fs) kept, with its data"; else bad=1; fi
	done
	while read -r n size <&3; do
		now=$(sudo blockdev --getsize64 "${dev}p$n" 2>/dev/null)
		if [[ "$now" == "$size" ]]; then report "check: partition $n is $size bytes"; else report "check: partition $n is ${now:-gone} bytes, not $size"; bad=1; fi
	done 3< <(jq -r '.test.expect.size_bytes // {} | to_entries[] | "\(.key) \(.value)"' "$ANSWERS")
	for n in $(jq -r '.test.expect.gone[]?' "$ANSWERS"); do
		uuid=$(awk -v n="$n" '$1 == n { print $3 }' "$OUT/fixture.txt")
		if partitions "$dev" | xargs -r sudo blkid -o value -s UUID | grep -qx "$uuid"; then report "check: partition $n's file system is still there"; bad=1; else report "check: partition $n's file system is gone"; fi
	done
	while read -r name <&3; do
		[[ -n "$name" ]] || continue
		if grep -qx "/$name" "$OUT/limine.conf" 2>/dev/null; then report "check: the boot menu starts $name"; else report "check: the boot menu has no $name entry"; bad=1; fi
	done 3< <(jq -r '.test.expect.menu[]?' "$ANSWERS")
	return "$bad"
}

# inspect: the disk on the host, read only; writes journal.txt and limine.conf and reports what it finds; 1 when any check fails
inspect() {
	local dev=$NBD_DEV root esp mnt="$OUT/mnt" user bad=0
	user=$(answer "$ANSWERS" '.account.user')
	sudo modprobe nbd max_part=8
	sudo qemu-nbd --read-only --connect="$dev" "$OUT/disk.qcow2" || { report "check: qemu-nbd failed"; return 1; }
	sleep 2; sudo partprobe "$dev" 2>/dev/null || true; sleep 1
	mkdir -p "$mnt"
	esp=$(find_esp "$dev" "$mnt"); root=$(find_root "$dev" "$mnt")
	if [[ -n "$esp" ]] && sudo mount -o ro "$esp" "$mnt"; then
		report "check: limine.conf on the ESP ($esp)"
		sudo cat "$mnt/limine.conf" "$mnt/EFI/BOOT/limine.conf" 2>/dev/null > "$OUT/limine.conf"
		sudo umount "$mnt"
	else
		report "check: no ESP with limine.conf"; bad=1
	fi
	[[ -n "$root" ]] || { report "check: no BxOS root partition"; check_fixture "$dev" "$mnt" || true; sudo qemu-nbd --disconnect "$dev" >/dev/null; return 1; }
	if encrypted "$ANSWERS"; then
		sudo cryptsetup open --readonly --key-file "$OUT/secrets/passphrase" "$root" bxos-test-root || { report "check: the passphrase does not open the root"; sudo qemu-nbd --disconnect "$dev"; return 1; }
		root=/dev/mapper/bxos-test-root
	fi
	if sudo mount -o ro,subvol=@ "$root" "$mnt"; then
		sudo test -d "$mnt/home/$user" 2>/dev/null || sudo mount -o ro,subvol=@home "$root" "$mnt/home" 2>/dev/null || true
		if sudo test -d "$mnt/home/$user"; then report "check: /home/$user exists"; else report "check: /home/$user is missing"; bad=1; fi
		# the package names the install ended with (the factory writes them): iso.yml gives them to the package mirror
		sudo cat "$mnt/var/lib/bxos/packages-installed.txt" > "$OUT/packages-installed.txt" 2>/dev/null || rm -f "$OUT/packages-installed.txt"
		# "test.expect.finished": the whole of BxOS was installed, nothing was left for the first sign-in (finish-online.json)
		if [[ "$(jq -r '.test.expect.finished // false' "$ANSWERS")" == true ]]; then
			if sudo test -e "$mnt/var/lib/bxos/finish-online.json"; then report "check: the install left BxOS to finish online"; bad=1
			elif [[ ! -s "$OUT/packages-installed.txt" ]]; then report "check: the install wrote no package list"; bad=1
			else report "check: all of BxOS installed, nothing left for the first sign-in ($(grep -c . "$OUT/packages-installed.txt") packages)"; fi
		fi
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
	encrypted "$ANSWERS" && sudo cryptsetup close bxos-test-root
	check_fixture "$dev" "$mnt" || bad=1
	sudo qemu-nbd --disconnect "$dev" >/dev/null
	return "$bad"
}

[[ "${SCENARIO_LIB:-0}" == 1 ]] && return 0

[[ $# -eq 4 ]] || { echo "usage: scenario.sh ARCH ISO NAME OUTDIR" >&2; exit 2; }
ARCH=$1; ISO=$2; NAME=$3; OUT=$4; ANSWERS="$SCENARIOS/$NAME.json"
[[ "$ARCH" == x86_64 || "$ARCH" == aarch64 ]] || { echo "scenario: ARCH must be x86_64 or aarch64, not $ARCH" >&2; exit 2; }
[[ -f "$ISO" ]] || { echo "scenario: no ISO at $ISO" >&2; exit 2; }
if [[ "$NAME" == pages || "$NAME" == tour ]]; then
	# fw_cfg is x86_64 only here (Arch Linux ARM's kernel has no fw_cfg driver)
	[[ "$ARCH" == x86_64 ]] || { echo "scenario: the $NAME demo runs on x86_64 only" >&2; exit 2; }
	mkdir -p "$OUT/tpm"; OUT=$(cd "$OUT" && pwd); : > "$OUT/report.txt"
	report "scenario $NAME: $(basename "$ISO"), $ARCH, accel $([[ -w /dev/kvm ]] && echo kvm || echo tcg)"
	qemu-img create -q -f qcow2 "$OUT/disk.qcow2" 64G
	cp "$(firmware "$ARCH" | tail -1)" "$OUT/vars.fd"
	mapfile -t demo < <(demo_args "$NAME")
	seconds=${PAGES_SECONDS:-480}
	[[ "$NAME" == tour ]] && seconds=${TOUR_SECONDS:-360}
	run_vm "$NAME" "$seconds" boot "$ISO" "${demo[@]}"
	pkill -f "swtpm socket --tpmstate dir=$OUT/tpm" || true
	kept=0
	[[ -d "$OUT/frames-$NAME" ]] && kept=$(keep_page_frames "$OUT/frames-$NAME" 2 "$NAME")
	for f in "$OUT"/*.ppm; do [[ -f "$f" ]] && ffmpeg -loglevel error -y -i "$f" "${f%.ppm}.png" && rm -f "$f"; done
	make_videos
	rm -f "$OUT/disk.qcow2"
	report "$NAME: $kept pictures"
	if (( kept > 0 )); then report "scenario $NAME: pass"; exit 0; fi
	report "scenario $NAME: fail (no pictures)"; exit 1
fi
check_scenario "$ANSWERS" || exit 2
# absolute, for the Docker mount in inspect (a relative -v source reads as a volume name)
mkdir -p "$OUT/tpm"; OUT=$(cd "$OUT" && pwd); : > "$OUT/report.txt"
read -r install_limit boot_limit < <(limits "$ARCH")
report "scenario $NAME: $(basename "$ISO"), $ARCH, accel $([[ -w /dev/kvm ]] && echo kvm || echo tcg), encrypted $(encrypted "$ANSWERS" && echo yes || echo no)"
while read -r line; do report "$line"; done < <(runner_dns)
qemu-img create -q -f qcow2 "$OUT/disk.qcow2" "$(disk_size "$ANSWERS")"
cp "$(firmware "$ARCH" | tail -1)" "$OUT/vars.fd"
make_fixture "$ANSWERS" || { report "scenario $NAME: fail (the fixture could not be made)"; exit 1; }
make_secrets "$ANSWERS" "$OUT/secrets"
installer_answers "$ANSWERS" "$OUT/secrets/answers.json"
verdict=""
fw=()
# (a process substitution's exit status is lost: no options means it failed)
mapfile -t fw < <(answer_args "$ARCH" "$OUT/secrets/answers.json" "$OUT/secrets" "$OUT")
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
make_videos
rm -rf "$OUT/secrets" "$OUT/mnt" "$OUT/answers.img"
if [[ -z "$verdict" ]]; then report "scenario $NAME: pass"; exit 0; fi
report "scenario $NAME: fail ($verdict)"; exit 1
