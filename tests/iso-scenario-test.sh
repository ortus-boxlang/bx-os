#!/usr/bin/env bash
# The live ISO's install test harness (try/iso/test/scenario.sh): the QEMU command line (no bootindex, the CD only for the install,
# secrets as fw_cfg files), the serial lines it reads (bxos-auto: ok|failed STEP, the firmware's boot entry), the journal verdict,
# the scenario checks, and whole runs against a fake QEMU that writes a failed and a good install.
# Usage: iso-scenario-test.sh [binary] (not used; the harness asks for one)
. "$(dirname "$0")/lib/harness.sh"
lib() { (SCENARIO_LIB=1 . "$root/try/iso/test/scenario.sh"; "$@"); }

# the scenario files
for f in "$root"/try/iso/test/scenarios/*.json; do
	lib check_scenario "$f" || fail "$(basename "$f") is refused by the harness"
done
lib encrypted "$root/try/iso/test/scenarios/erase-encrypted.json" || fail 'erase-encrypted is encrypted'
lib encrypted "$root/try/iso/test/scenarios/erase-plain.json" && fail 'erase-plain is not encrypted'
bad() { printf '%s' "$1" > "$tmp/bad.json"; lib check_scenario "$tmp/bad.json" 2>/dev/null && fail "expected to be refused: $1"; return 0; }
bad 'not json'
bad '{"disk":{"device":"/dev/sda"},"account":{"user":"sam"}}'
bad '{"disk":{"device":"/dev/vda"},"account":{}}'
bad '{"disk":{"device":"/dev/vda"},"account":{"user":"sam","password_file":"/run/bxos-installer/p"}}'
lib check_scenario "$tmp/none.json" 2>/dev/null && fail 'a missing scenario is refused'

# the scenario sets (try/iso/test/sets.json): every name has a file and every file is in a set; job 12 runs the pr set
sets="$root/try/iso/test/sets.json"
for n in $(jq -r '.[][]' "$sets"); do [[ -f "$root/try/iso/test/scenarios/$n.json" ]] || fail "sets.json names $n, which has no file"; done
for f in "$root"/try/iso/test/scenarios/*.json; do jq -e --arg n "$(basename "$f" .json)" '[.[][]] | index($n)' "$sets" >/dev/null || fail "$(basename "$f") is in no set"; done
[[ "$(jq -c .x86_64 "$sets")" == "$(jq -c '[.[][]] | unique' "$sets" | jq -c --slurpfile s "$sets" '. as $u | $s[0].x86_64 | select((sort) == $u)')" ]] || fail 'x86_64 runs every scenario'
[[ "$(jq -c .aarch64 "$sets")" == '["erase-plain","erase-encrypted"]' ]] || fail 'aarch64 runs only the erase scenarios (each emulated install takes hours)'
job12=$(grep -A40 '^  iso-install:' "$root/.github/workflows/ci.yml" | grep -m1 'scenario: \[' | sed -E 's/.*\[(.*)\].*/\1/; s/ //g')
[[ "$job12" == "$(jq -r '.pr | join(",")' "$sets"),pages,tour" ]] || fail "BxOS CI job 12 runs the pr set, then the pages and tour demos: $job12"
# fixtures: the test block is checked, never handed to the installer, and becomes the sfdisk script and the disk size
bad '{"disk":{"device":"/dev/vda"},"account":{"user":"sam"},"test":{"partitions":[{"size_mib":10,"fs":"zfs"}]}}'
bad '{"disk":{"device":"/dev/vda"},"account":{"user":"sam"},"test":{"partitions":[{"fs":"ext4"}]}}'
bad '{"disk":{"device":"/dev/vda"},"account":{"user":"sam"},"test":{"partitions":[{"size_mib":10,"fs":"ext4"}],"expect":{"kept":[2]}}}'
bad '{"disk":{"device":"/dev/vda"},"account":{"user":"sam"},"test":{"partitions":[{"size_mib":10,"fs":"ext4"}],"expect":{"size_bytes":{"3":1}}}}'
win="$root/try/iso/test/scenarios/alongside-windows.json"
lib installer_answers "$win" "$tmp/answers.json"
jq -e 'has("test") | not' "$tmp/answers.json" >/dev/null || fail 'the installer never sees the test block'
[[ "$(jq -c .disk "$tmp/answers.json")" == "$(jq -c .disk "$win")" ]] || fail 'the answers are otherwise the scenario'
[[ "$(stat -c %a "$tmp/answers.json")" == 600 ]] || fail 'the staged answers are root-only'
[[ "$(lib fixture_script "$win" | tr '\n' '|')" == "label: gpt|size=512MiB, type=U|size=61440MiB, type=EBD0A0A2-B9E5-4433-87C0-68B6B72699C7|" ]] || fail "the Windows fixture: $(lib fixture_script "$win")"
[[ "$(lib fixture_script "$root/try/iso/test/scenarios/alongside-ubuntu.json" | tail -1)" == "size=61440MiB, type=L" ]] || fail 'ext4 is a Linux partition'
[[ "$(lib disk_size "$win")" == 64G && "$(lib disk_size "$root/try/iso/test/scenarios/erase-plain.json")" == 40G ]] || fail 'disk sizes: the fixture asks for 64G, erase is 40G'
[[ "$(DISK_SIZE=80G lib disk_size "$win")" == 80G ]] || fail 'DISK_SIZE overrides'
# the emulated aarch64 CPU skips QARMA (pointer authentication's slow algorithm); KVM takes the host's CPU
[[ "$(lib cpu aarch64 tcg)" == max,pauth-impdef=on && "$(lib cpu aarch64 kvm)" == host && "$(lib cpu x86_64 tcg)" == max && "$(lib cpu x86_64 kvm)" == host ]] || fail 'the -cpu values'

# check_fixture against a fake disk: partitions are files under $FAKE, sudo runs the fakes (blkid reads uuid-*, mount copies fs-*)
FAKE="$tmp/fake"; mkdir -p "$FAKE/mnt"; export FAKE
stub sudo 'case $1 in
	blkid) cat "$FAKE/uuid-$(basename "${@: -1}")" 2>/dev/null ;;
	blockdev) cat "$FAKE/size-$(basename "${@: -1}")" ;;
	mount) src=${@: -2:1}; [[ -d "$FAKE/fs-$(basename "$src")" ]] && cp -r "$FAKE/fs-$(basename "$src")/." "${@: -1}" ;;
	umount) rm -rf "${@: -1:1}"/* ;;
	*) "$@" ;;
esac'
fake_disk() { # the state after a good alongside-windows install: p1 the old ESP, p2 shrunk NTFS, p3 and p4 BxOS
	rm -rf "$FAKE"/fs-* "$FAKE"/uuid-* "$FAKE"/size-*
	mkdir -p "$FAKE/fs-nbd0p1/EFI/Microsoft/Boot" "$FAKE/fs-nbd0p2"
	echo loader > "$FAKE/fs-nbd0p1/EFI/Microsoft/Boot/bootmgfw.efi"; echo data > "$FAKE/fs-nbd0p2/bxos-test-marker"
	echo AAAA-1111 > "$FAKE/uuid-nbd0p1"; echo 2222 > "$FAKE/uuid-nbd0p2"; echo 25769803776 > "$FAKE/size-nbd0p2"
	printf '1 vfat AAAA-1111 -\n2 ntfs 2222 %s\n' "$(echo data | sha256sum | cut -d' ' -f1)" > "$FAKE/out/fixture.txt"
	printf 'timeout: 5\n/BxOS\n    protocol: linux\n\n/Windows\n    protocol: efi\n' > "$FAKE/out/limine.conf"
}
mkdir -p "$FAKE/out"
checkfix() { PATH="$tmp/bin:$PATH" OUT="$FAKE/out" ANSWERS="$1" bash -c 'SCENARIO_LIB=1 . "$0"; partitions() { local p; for p in "$FAKE"/uuid-nbd0p*; do echo "/dev/${p##*uuid-}"; done; }; check_fixture /dev/nbd0 "$FAKE/mnt"' "$root/try/iso/test/scenario.sh"; }
fake_disk; : > "$FAKE/out/report.txt"
set +e; out=$(checkfix "$win"); c=$?; set -e
[[ $c == 0 ]] || fail "a good alongside install passes the fixture checks: $out"
for w in "partition 1 (vfat) kept" "partition 2 (ntfs) kept, with its data" "partition 2 is 25769803776 bytes" "the boot menu starts Windows"; do
	[[ "$out" == *"$w"* ]] || fail "the fixture check reports: $w ($out)"
done
fake_disk; echo changed > "$FAKE/fs-nbd0p2/bxos-test-marker"
set +e; out=$(checkfix "$win"); c=$?; set -e
[[ $c == 1 && "$out" == *"partition 2 (ntfs) lost its data"* ]] || fail "changed data fails: $out"
fake_disk; echo 64424509440 > "$FAKE/size-nbd0p2"
set +e; out=$(checkfix "$win"); c=$?; set -e
[[ $c == 1 && "$out" == *"partition 2 is 64424509440 bytes, not 25769803776"* ]] || fail "an unshrunk partition fails: $out"
fake_disk; rm "$FAKE/fs-nbd0p1/EFI/Microsoft/Boot/bootmgfw.efi"
set +e; out=$(checkfix "$win"); c=$?; set -e
[[ $c == 1 && "$out" == *"partition 1 lost EFI/Microsoft/Boot/bootmgfw.efi"* ]] || fail "a lost loader fails: $out"
fake_disk; echo 9999 > "$FAKE/uuid-nbd0p2"
set +e; out=$(checkfix "$win"); c=$?; set -e
[[ $c == 1 && "$out" == *"partition 2 (ntfs) is no longer there"* ]] || fail "a reformatted partition fails: $out"
fake_disk; sed -i '/Windows/d' "$FAKE/out/limine.conf"
set +e; out=$(checkfix "$win"); c=$?; set -e
[[ $c == 1 && "$out" == *"the boot menu has no Windows entry"* ]] || fail "a missing menu entry fails: $out"
# manual: the deleted partition's file system must be gone (its number is reused by the new root)
man="$root/try/iso/test/scenarios/manual.json"
fake_disk; echo 3333 > "$FAKE/uuid-nbd0p2"; rm -rf "$FAKE/fs-nbd0p2"
set +e; out=$(checkfix "$man"); c=$?; set -e
[[ $c == 0 && "$out" == *"partition 2's file system is gone"* ]] || fail "manual: the deleted partition is gone: $out"
fake_disk
set +e; out=$(checkfix "$man"); c=$?; set -e
[[ $c == 1 && "$out" == *"partition 2's file system is still there"* ]] || fail "manual: a partition not deleted fails: $out"
rm -f "$FAKE/out/fixture.txt"
[[ "$(checkfix "$win")" == "" ]] || fail 'no fixture, no fixture checks'
stub sudo 'exit 1'

# secrets: a password always, a passphrase only when encrypted, root-only, never on the command line
lib make_secrets "$root/try/iso/test/scenarios/erase-encrypted.json" "$tmp/s1"
[[ -s "$tmp/s1/password" && -s "$tmp/s1/passphrase" ]] || fail 'an encrypted scenario gets a password and a passphrase'
[[ "$(stat -c %a "$tmp/s1/password")" == 600 && "$(stat -c %a "$tmp/s1")" == 700 ]] || fail 'secrets are root-only'
lib make_secrets "$root/try/iso/test/scenarios/erase-plain.json" "$tmp/s2"
[[ -f "$tmp/s2/passphrase" ]] && fail 'a plain scenario gets no passphrase'
fw=$(lib fw_cfg_args "$root/try/iso/test/scenarios/erase-encrypted.json" "$tmp/s1" | tr '\n' ' ')
[[ "$fw" == *"name=opt/bxos/answers,file=$root/try/iso/test/scenarios/erase-encrypted.json"* ]] || fail "the answers go in fw_cfg: $fw"
[[ "$fw" == *"name=opt/bxos/password,file=$tmp/s1/password"* && "$fw" == *"name=opt/bxos/passphrase,file=$tmp/s1/passphrase"* ]] || fail "the secrets go in fw_cfg as files: $fw"
[[ "$fw" == *"$(cat "$tmp/s1/password")"* ]] && fail 'the password is not on the command line'
[[ "$(tail -c 1 "$tmp/s1/passphrase" | od -An -c)" == *'\n'* ]] && fail 'the passphrase has no newline (cryptsetup --key-file reads every byte)'
[[ "$(lib fw_cfg_args "$root/try/iso/test/scenarios/erase-plain.json" "$tmp/s2")" == *passphrase* ]] && fail 'no passphrase for a plain scenario'

# the QEMU command line
install=$(lib qemu_args /o install /iso/x.iso | tr '\n' ' ')
boot=$(lib qemu_args /o boot | tr '\n' ' ')
[[ "$install$boot" == *bootindex* ]] && fail 'no bootindex: OVMF would drop the BxOS entry (I7-0)'
[[ "$install" == *"file=/iso/x.iso,media=cdrom"* ]] || fail 'the install boot has the CD'
[[ "$boot" == *cdrom* ]] && fail 'the second boot has no CD'
for w in "file=/o/vars.fd" "file=/o/disk.qcow2" "tpm-tis,tpmdev=tpm0" "file:/o/serial-install.log" "unix:/o/qmp.sock"; do
	[[ "$install" == *"$w"* ]] || fail "the install boot lacks $w"
done
[[ "$boot" == *"file:/o/serial-boot.log"* ]] || fail 'each boot has its own serial log'
# the network: a card on the user network, none at all for "test.network": false (the offline scenario)
[[ "$(ANSWERS="$root/try/iso/test/scenarios/erase-plain.json" lib qemu_args /o install /iso/x.iso | tr '\n' ' ')" == *"-netdev user,id=n0"* ]] || fail 'a scenario has a network card'
off_install=$(ANSWERS="$root/try/iso/test/scenarios/offline.json" lib qemu_args /o install /iso/x.iso | tr '\n' ' ')
off_boot=$(ANSWERS="$root/try/iso/test/scenarios/offline.json" lib qemu_args /o boot | tr '\n' ' ')
[[ "$off_install" == *"-nic none"* && "$off_boot" == *"-nic none"* && "$off_install$off_boot" != *netdev* ]] || fail 'the offline scenario has no network card, install or boot'
lib check_scenario "$root/try/iso/test/scenarios/offline.json" || fail 'the offline scenario is a good scenario'
[[ "$(lib installer_answers "$root/try/iso/test/scenarios/offline.json" /dev/stdout | jq -c '[.version, .offline, has("test")]')" == '[2,true,false]' ]] || fail 'the offline scenario hands version 2 answers with offline: true and no test block'

# aarch64 (I7-4): the virt machine, AAVMF, the TPM as a platform device, the CD on virtio-scsi; still no bootindex
a_install=$(ARCH=aarch64 AAVMF_CODE=/fw/code.fd lib qemu_args /o install /iso/x.iso | tr '\n' ' ')
a_boot=$(ARCH=aarch64 lib qemu_args /o boot | tr '\n' ' ')
[[ "$a_install" == "qemu-system-aarch64 -machine virt "* ]] || fail "aarch64 uses the virt machine: $a_install"
for w in "file=/fw/code.fd" "file=/o/vars.fd" "file=/o/disk.qcow2,if=none,id=hd" "virtio-blk-pci,drive=hd" "tpm-tis-device,tpmdev=tpm0" \
	"virtio-scsi-pci,id=scsi0" "file=/iso/x.iso,media=cdrom" "scsi-cd,drive=cd,bus=scsi0.0" "virtio-gpu-pci" "file:/o/serial-install.log"; do
	[[ "$a_install" == *"$w"* ]] || fail "the aarch64 install boot lacks $w"
done
[[ "$a_install$a_boot" == *bootindex* || "$a_install" == *ide-cd* || "$a_install" == *virtio-vga* || "$a_install" == *"tpm-tis,"* ]] && fail "aarch64 has no bootindex, IDE, VGA or ISA TPM: $a_install"
[[ "$a_boot" == *cdrom* ]] && fail 'the aarch64 second boot has no CD'
[[ "$(lib firmware aarch64 | tr '\n' ' ')" == "/usr/share/AAVMF/AAVMF_CODE.fd /usr/share/AAVMF/AAVMF_VARS.fd " ]] || fail "aarch64 firmware: $(lib firmware aarch64)"
[[ "$(lib firmware x86_64 | head -1)" == /usr/share/OVMF/OVMF_CODE_4M.fd ]] || fail 'x86_64 firmware'
[[ "$(lib limits aarch64)" == "16200 900" && "$(lib limits x86_64)" == "7200 300" ]] || fail "time limits: $(lib limits aarch64) / $(lib limits x86_64)"
[[ "$(INSTALL_SECONDS=60 BOOT_SECONDS=5 lib limits aarch64)" == "60 5" ]] || fail 'INSTALL_SECONDS and BOOT_SECONDS override the limits'
[[ "$(lib journal_image aarch64)" == bxos-alarm:latest && "$(lib journal_image x86_64)" == archlinux:latest ]] || fail 'journal images by CPU'
[[ "$(JOURNAL_IMAGE=mine lib journal_image aarch64)" == mine ]] || fail 'JOURNAL_IMAGE overrides'
# the answers disk: fakes record what goes on it (mkfs.vfat IMG with the label, mcopy -i IMG SRC ::NAME)
stub mkfs.vfat 'echo "mkfs $*" >> "$tmp/disk.log"; touch "${@: -2:1}"'
stub mcopy 'echo "mcopy $*" >> "$tmp/disk.log"'
export tmp
: > "$tmp/disk.log"; mkdir -p "$tmp/a1"
args=$(PATH="$tmp/bin:$PATH" lib answer_args aarch64 "$root/try/iso/test/scenarios/erase-encrypted.json" "$tmp/s1" "$tmp/a1" | tr '\n' ' ')
[[ "$args" == *"file=$tmp/a1/answers.img,format=raw,if=none,id=auto,readonly=on"*"scsi-hd,drive=auto,bus=scsi0.0"* ]] || fail "the answers disk is on the SCSI bus: $args"
[[ "$args" == *fw_cfg* || "$args" == *"$(cat "$tmp/s1/password")"* ]] && fail "aarch64 has no fw_cfg and no secret on the command line: $args"
grep -q "^mkfs -C -n BXOS-AUTO $tmp/a1/answers.img " "$tmp/disk.log" || fail "the disk is FAT labelled BXOS-AUTO: $(cat "$tmp/disk.log")"
for w in "erase-encrypted.json ::answers.json" "$tmp/s1/password ::password" "$tmp/s1/passphrase ::passphrase"; do
	grep -q -- "-i $tmp/a1/answers.img .*$w" "$tmp/disk.log" || fail "the answers disk gets $w: $(cat "$tmp/disk.log")"
done
[[ "$(stat -c %a "$tmp/a1/answers.img")" == 600 ]] || fail 'the answers disk is root-only'
: > "$tmp/disk.log"; PATH="$tmp/bin:$PATH" lib answer_args aarch64 "$root/try/iso/test/scenarios/erase-plain.json" "$tmp/s2" "$tmp/a1" >/dev/null
grep -q passphrase "$tmp/disk.log" && fail 'no passphrase on a plain answers disk'
stub mkfs.vfat 'exit 1'
PATH="$tmp/bin:$PATH" lib answer_args aarch64 "$root/try/iso/test/scenarios/erase-plain.json" "$tmp/s2" "$tmp/a1" >/dev/null 2>&1 && fail 'a failed mkfs.vfat fails answer_args'
stub mkfs.vfat 'echo "mkfs $*" >> "$tmp/disk.log"; touch "${@: -2:1}"'
[[ "$(lib answer_args x86_64 "$root/try/iso/test/scenarios/erase-plain.json" "$tmp/s2" "$tmp/a1")" == *"-fw_cfg"* ]] || fail 'x86_64 keeps fw_cfg'

# the serial lines
printf 'BdsDxe: loading Boot0001\r\n[  OK  ] Started x\nbxos-auto: failed partition\n' > "$tmp/s.log"
[[ "$(lib install_result "$tmp/s.log")" == "failed partition" ]] || fail "a failed step is read: $(lib install_result "$tmp/s.log")"
printf 'bxos-auto: installing\nbxos-auto: ok\r\n' > "$tmp/s.log"
[[ "$(lib install_result "$tmp/s.log")" == ok ]] || fail 'ok is read'
: > "$tmp/s.log"; [[ -z "$(lib install_result "$tmp/s.log")" ]] || fail 'no line, no result'
printf 'BdsDxe: loading Boot0003 "BxOS" from HD(1,GPT,..)\r\nBdsDxe: starting Boot0003 "BxOS" from HD(1,GPT,..)\r\n' > "$tmp/b.log"
[[ "$(lib boot_entry "$tmp/b.log")" == BxOS ]] || fail "the started entry is read: $(lib boot_entry "$tmp/b.log")"

# the journal verdict
printf '[ 9.1] host systemd[1]: Reached target Multi-User System.\n[ 9.2] host systemd[1]: Reached target Graphical Interface.\n' > "$tmp/j"
[[ "$(lib journal_verdict "$tmp/j")" == pass ]] || fail 'the graphical target passes'
printf '[ 9.1] host systemd[1]: Reached target Multi-User System.\n' > "$tmp/j"
v=$(lib journal_verdict "$tmp/j") && fail 'multi-user only does not pass'
[[ "$v" == *"graphical target not"* ]] || fail "multi-user only is named: $v"
: > "$tmp/j"; v=$(lib journal_verdict "$tmp/j") && fail 'an empty journal does not pass'
[[ "$v" == *"never started"* ]] || fail "an empty journal is named: $v"

# whole runs with a fake QEMU (it writes RESULT to its serial log, then exits) and fake swtpm, qemu-img, socat, ffmpeg
stub qemu-system-x86_64 'for a in "$@"; do [[ "$a" == file:*serial* ]] && log=${a#file:}; done; printf "%b" "$FAKE_SERIAL" > "$log"; sleep 1'
stub qemu-img 'touch "${@: -2:1}"'
stub swtpm 'exit 0'
stub socat 'cat >/dev/null'
stub ffmpeg 'exit 0'
stub sudo 'exit 1'
: > "$tmp/x.iso"; printf 'vars' > "$tmp/vars.fd"
runs() { PATH="$tmp/bin:$PATH" OVMF_VARS="$tmp/vars.fd" OVMF_CODE="$tmp/vars.fd" bash "$root/try/iso/test/scenario.sh" "$@"; }
set +e
FAKE_SERIAL='bxos-auto: failed encrypt\n' runs x86_64 "$tmp/x.iso" erase-encrypted "$tmp/run1" >/dev/null 2>&1; c=$?
set -e
[[ $c == 1 ]] || fail "a failed install exits 1, not $c"
[[ "$(tail -1 "$tmp/run1/report.txt")" == "scenario erase-encrypted: fail (install failed encrypt)" ]] || fail "the report names the step: $(tail -1 "$tmp/run1/report.txt")"
[[ -e "$tmp/run1/secrets" ]] && fail 'the secrets are removed after a run'
# a whole aarch64 run: the answers disk, then removed with the secrets
stub qemu-system-aarch64 'for a in "$@"; do [[ "$a" == file:*serial* ]] && log=${a#file:}; [[ "$a" == file=*answers.img* ]] && echo "$a" >> "$tmp/qemu.log"; done; printf "%b" "$FAKE_SERIAL" > "$log"; sleep 1'
printf 'vars' > "$tmp/avars.fd"
set +e
FAKE_SERIAL='bxos-auto: failed base\n' AAVMF_VARS="$tmp/avars.fd" AAVMF_CODE="$tmp/avars.fd" runs aarch64 "$tmp/x.iso" erase-encrypted "$tmp/run4" >/dev/null 2>&1; c=$?
set -e
[[ $c == 1 ]] || fail "a failed aarch64 install exits 1, not $c"
grep -q 'erase-encrypted: x.iso, aarch64, accel' "$tmp/run4/report.txt" || fail "the report names the CPU: $(head -1 "$tmp/run4/report.txt")"
grep -q '^runner dns api.github.com: ' "$tmp/run4/report.txt" || fail "the report gives the runner's answer for api.github.com: $(head -3 "$tmp/run4/report.txt")"
[[ "$(tail -1 "$tmp/run4/report.txt")" == "scenario erase-encrypted: fail (install failed base)" ]] || fail "aarch64 report: $(tail -1 "$tmp/run4/report.txt")"
grep -q "file=$tmp/run4/answers.img" "$tmp/qemu.log" || fail 'the aarch64 install boot gets the answers disk'
[[ -e "$tmp/run4/answers.img" || -e "$tmp/run4/secrets" ]] && fail 'the answers disk and the secrets are removed after an aarch64 run'
set +e
FAKE_SERIAL='bxos-auto: ok\n' BOOT_SECONDS=1 runs x86_64 "$tmp/x.iso" erase-plain "$tmp/run2" >/dev/null 2>&1; c=$?
set -e
[[ $c == 1 ]] || fail "a boot without the BxOS entry exits 1, not $c"
grep -qx 'install: ok' "$tmp/run2/report.txt" || fail 'a good install is reported'
grep -q 'scenario erase-plain: fail (boot: the firmware did not start the BxOS entry)' "$tmp/run2/report.txt" || fail "the fallback boot is the verdict: $(tail -1 "$tmp/run2/report.txt")"
set +e
(cd "$tmp" && FAKE_SERIAL='BdsDxe: starting Boot0003 "BxOS" from HD(1)\r\nbxos-auto: ok\n' BOOT_SECONDS=1 runs x86_64 x.iso erase-plain rel >/dev/null 2>&1); c=$?
set -e
[[ $c == 1 ]] || fail "an install the disk check cannot read exits 1, not $c"
grep -q 'scenario erase-plain: fail (a disk check failed)' "$tmp/rel/report.txt" || fail "the failed disk check is the verdict: $(tail -1 "$tmp/rel/report.txt")"
# the pages demo: fw_cfg opt/bxos/demo and no answers; a picture every second frame
[[ "$(lib demo_args | tr '\n' ' ')" == "-fw_cfg name=opt/bxos/demo,string=pages " ]] || fail "the demo's QEMU options: $(lib demo_args)"
[[ "$(lib demo_args tour | tr '\n' ' ')" == "-fw_cfg name=opt/bxos/demo,string=tour " ]] || fail "the tour demo's QEMU options: $(lib demo_args tour)"
mkdir -p "$tmp/frames" "$tmp/pout"; for i in 1 2 3 4 5; do echo x > "$tmp/frames/0000$i.ppm"; done; : > "$tmp/frames/00006.ppm"
[[ "$(PATH="$tmp/bin:$PATH" OUT="$tmp/pout" bash -c 'SCENARIO_LIB=1 . "$0"; keep_page_frames "$1" 2' "$root/try/iso/test/scenario.sh" "$tmp/frames")" == 3 ]] || fail 'every second frame is kept, empty ones skipped'
# ffmpeg is a stub here: it echoes its output path, which names the picture
[[ "$(PATH="$tmp/bin:$PATH" OUT="$tmp/pout" bash -c 'SCENARIO_LIB=1 . "$0"; ffmpeg() { echo "${@: -1}" >> "$OUT/made.txt"; }; keep_page_frames "$1" 2 tour' "$root/try/iso/test/scenario.sh" "$tmp/frames")" == 3 ]] && grep -q "/tour-000.png$" "$tmp/pout/made.txt" || fail 'the tour frames are named tour-NNN.png'
stub qemu-system-x86_64 'for a in "$@"; do [[ "$a" == file:*serial* ]] && log=${a#file:}; done; echo "$*" >> "$tmp/qemu-pages.log"; : > "$log"; sleep 1'
set +e
PAGES_SECONDS=1 runs x86_64 "$tmp/x.iso" pages "$tmp/pages" >/dev/null 2>&1; c=$?
set -e
[[ $c == 1 ]] || fail "a demo with no pictures exits 1, not $c"
grep -q 'name=opt/bxos/demo,string=pages' "$tmp/qemu-pages.log" || fail 'the demo boot gets the fw_cfg demo'
grep -q 'opt/bxos/answers\|opt/bxos/password' "$tmp/qemu-pages.log" && fail 'the demo boot gets no answers and no password'
grep -q "file=$tmp/x.iso,media=cdrom" "$tmp/qemu-pages.log" || fail 'the demo boots the ISO'
[[ "$(tail -1 "$tmp/pages/report.txt")" == "scenario pages: fail (no pictures)" ]] || fail "the demo's verdict: $(tail -1 "$tmp/pages/report.txt")"
[[ -e "$tmp/pages/disk.qcow2" ]] && fail 'the demo removes its blank disk'
set +e
runs aarch64 "$tmp/x.iso" pages "$tmp/pages2" >/dev/null 2>&1; c=$?
set -e
[[ $c == 2 ]] || fail "the pages demo is x86_64 only (exit 2), not $c"
# the tour demo: the same run with demo=tour and its own time limit
: > "$tmp/qemu-pages.log"
set +e
TOUR_SECONDS=1 runs x86_64 "$tmp/x.iso" tour "$tmp/tour" >/dev/null 2>&1; c=$?
set -e
[[ $c == 1 ]] || fail "a tour demo with no pictures exits 1, not $c"
grep -q 'name=opt/bxos/demo,string=tour' "$tmp/qemu-pages.log" || fail 'the tour demo boot gets the fw_cfg demo tour'
grep -q 'opt/bxos/answers\|opt/bxos/password' "$tmp/qemu-pages.log" && fail 'the tour demo boot gets no answers and no password'
[[ "$(tail -1 "$tmp/tour/report.txt")" == "scenario tour: fail (no pictures)" ]] || fail "the tour demo's verdict: $(tail -1 "$tmp/tour/report.txt")"
set +e
runs aarch64 "$tmp/x.iso" tour "$tmp/tour2" >/dev/null 2>&1; c=$?
set -e
[[ $c == 2 ]] || fail "the tour demo is x86_64 only (exit 2), not $c"
set +e
runs riscv64 "$tmp/x.iso" erase-plain "$tmp/run3" >/dev/null 2>&1; c1=$?
runs x86_64 "$tmp/none.iso" erase-plain "$tmp/run3" >/dev/null 2>&1; c2=$?
runs x86_64 "$tmp/x.iso" nope "$tmp/run3" >/dev/null 2>&1; c3=$?
set -e
[[ "$c1$c2$c3" == 222 ]] || fail "bad input exits 2 (riscv64, no ISO, unknown scenario): $c1$c2$c3"
echo "iso-scenario-test: ok"
