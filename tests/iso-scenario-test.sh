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
set +e
runs aarch64 "$tmp/x.iso" erase-plain "$tmp/run3" >/dev/null 2>&1; c1=$?
runs x86_64 "$tmp/none.iso" erase-plain "$tmp/run3" >/dev/null 2>&1; c2=$?
runs x86_64 "$tmp/x.iso" nope "$tmp/run3" >/dev/null 2>&1; c3=$?
set -e
[[ "$c1$c2$c3" == 222 ]] || fail "bad input exits 2 (aarch64, no ISO, unknown scenario): $c1$c2$c3"
echo "iso-scenario-test: ok"
