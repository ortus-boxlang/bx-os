#!/usr/bin/env bash
# `bxos security disk|scan|vulns` with a fake lsblk, clamscan, gitleaks, osv-scanner, lynis, rkhunter, arch-audit and sudo. Usage: security-scan-test.sh BINARY
. "$(dirname "$0")/lib/harness.sh"
mkdir -p "$tmp/bin" "$tmp/eng" "$tmp/home/.config" "$tmp/home/Downloads" "$tmp/home/Projects/leaky/.git" "$tmp/home/Projects/clean/.git" "$tmp/home/Projects/web/node_modules/dep/.git"
export LOG="$tmp/log"; : > "$LOG"
stub_sudo_log
stub_id
# lsblk: DISK=plain (btrfs on a partition), luks (btrfs on LUKS2), old (no MOUNTPOINTS column: one mountpoint), none (no root)
cat > "$tmp/bin/lsblk" <<'FAKE'
#!/usr/bin/env bash
echo "lsblk $*" >> "$LOG"
if [[ "${DISK:-plain}" == old && "$*" == *MOUNTPOINTS* ]]; then echo "lsblk: unknown column: MOUNTPOINTS" >&2; exit 1; fi
case "${DISK:-plain}" in
	plain) echo '{"blockdevices":[{"name":"nvme0n1","type":"disk","fstype":null,"fsver":null,"mountpoints":[null],"pkname":null,"children":[{"name":"nvme0n1p1","type":"part","fstype":"vfat","fsver":"FAT32","mountpoints":["/boot"],"pkname":"nvme0n1"},{"name":"nvme0n1p2","type":"part","fstype":"btrfs","fsver":null,"mountpoints":["/home","/"],"pkname":"nvme0n1"}]}]}' ;;
	luks) echo '{"blockdevices":[{"name":"sda","type":"disk","fstype":null,"fsver":null,"mountpoints":[null],"pkname":null,"children":[{"name":"sda1","type":"part","fstype":"vfat","fsver":"FAT32","mountpoints":["/boot"],"pkname":"sda"},{"name":"sda2","type":"part","fstype":"crypto_LUKS","fsver":"2","mountpoints":[null],"pkname":"sda","children":[{"name":"luks-root","type":"crypt","fstype":"btrfs","fsver":null,"mountpoints":["/","/home"],"pkname":"sda2"}]}]}]}' ;;
	old) echo '{"blockdevices":[{"name":"sda","type":"disk","fstype":null,"mountpoint":null,"pkname":null,"children":[{"name":"sda1","type":"part","fstype":"ext4","mountpoint":"/","pkname":"sda"}]}]}' ;;
	none) echo '{"blockdevices":[{"name":"loop0","type":"loop","fstype":"squashfs","fsver":"4.0","mountpoints":["/run/archiso"],"pkname":null}]}' ;;
esac
FAKE
# clamscan: anything named eicar* is found
cat > "$tmp/eng/clamscan" <<'FAKE'
#!/usr/bin/env bash
echo "clamscan $*" >> "$LOG"
dir="${@: -1}"; found=0
while IFS= read -r f; do echo "$f: Win.Test.EICAR_HDB-1 FOUND"; found=1; done < <(find "$dir" -name 'eicar*' -type f)
exit "$found"
FAKE
# gitleaks: the leaky repo has one leak (the report holds a secret value that must never be printed)
cat > "$tmp/eng/gitleaks" <<'FAKE'
#!/usr/bin/env bash
echo "gitleaks $*" >> "$LOG"
report=""; src=""
while (( $# )); do case "$1" in --report-path) report="$2"; shift ;; --source) src="$2"; shift ;; esac; shift; done
if [[ "$src" == */leaky ]]; then
	echo '[{"Description":"AWS Access Key","StartLine":3,"EndLine":3,"File":"config/app.env","RuleID":"aws-access-token","Secret":"AKIAIOSFODNN7SECRETX","Match":"KEY=AKIAIOSFODNN7SECRETX","Commit":"abc"}]' > "$report"; exit 1
fi
echo '[]' > "$report"; exit 0
FAKE
cat > "$tmp/eng/osv-scanner" <<'FAKE'
#!/usr/bin/env bash
echo "osv-scanner $*" >> "$LOG"
echo "Scanning dir ..." >&2
echo '{"results":[{"source":{"path":"'"$HOME"'/Projects/web/package-lock.json","type":"lockfile"},"packages":[{"package":{"name":"lodash","version":"4.17.15","ecosystem":"npm"},"vulnerabilities":[{"id":"GHSA-p6mc-m468-83gw"},{"id":"GHSA-35jh-r3h4-6jhm"}]},{"package":{"name":"ok","version":"1.0.0","ecosystem":"npm"},"vulnerabilities":[]}]}]}'
exit 1
FAKE
cat > "$tmp/eng/lynis" <<'FAKE'
#!/usr/bin/env bash
echo "lynis $*" >> "$LOG"
cat <<'L'
  -[ Lynis 3.1.1 Results ]-

  Warnings (1):
  ----------------------------
  ! Found one or more vulnerable packages. [PKGS-7392]
      https://cisofy.com/lynis/controls/PKGS-7392/

  Suggestions (2):
  ----------------------------
  * Set a password on GRUB boot loader [BOOT-5122]

  Lynis security scan details:

  Hardening index : 67 [#############       ]
  Tests performed : 250
L
FAKE
cat > "$tmp/eng/rkhunter" <<'FAKE'
#!/usr/bin/env bash
echo "rkhunter $*" >> "$LOG"
echo "Warning: The command '/usr/bin/egrep' has been replaced by a script: /usr/bin/egrep: POSIX shell script"
echo "         more text that belongs to it"
exit 1
FAKE
# arch-audit: AJSON=1 offers --json, otherwise only text (with --show-cve)
cat > "$tmp/eng/arch-audit" <<'FAKE'
#!/usr/bin/env bash
echo "arch-audit $*" >> "$LOG"
case "$*" in
	--help) echo "Usage: arch-audit [OPTIONS]"; echo "  -u, --upgradable  Show only packages that have already been fixed"; echo "      --show-cve    Print the CVE numbers"; [[ "${AJSON:-0}" == 1 ]] && echo "      --json        Print in JSON" ; exit 0 ;;
	--json) echo '[{"name":"AVG-2841","packages":["curl","lib32-curl"],"status":"Fixed","type":"multiple issues","severity":"High","fixed":"8.5.0-1","issues":["CVE-2023-38545","CVE-2023-38546"]},{"name":"AVG-1990","packages":["openjpeg2"],"status":"Vulnerable","type":"denial of service","severity":"Low","fixed":null,"issues":["CVE-2021-3575"]}]' ;;
	--show-cve) printf "curl is affected by multiple issues. (CVE-2023-38545, CVE-2023-38546). High risk! Update to at least 8.5.0-1!\nopenjpeg2 is affected by denial of service. (CVE-2021-3575). It's required by poppler. Low risk!\n" ;;
	"") printf 'curl is affected by multiple issues. High risk! Update to at least 8.5.0-1!\n' ;;
esac
FAKE
chmod +x "$tmp/bin"/* "$tmp/eng"/*
run() { env HOME="$tmp/home" USER=dev PATH="$tmp/bin:${ENGDIR-$tmp/eng}:$PATH" LOG="$LOG" DISK="${DISK:-plain}" AJSON="${AJSON:-0}" XDG_RUNTIME_DIR="$tmp/run" "$@"; }
has() { grep -qF -- "$1" "$LOG"; }
events="$tmp/home/.local/state/bxos/security-events.jsonl"
results="$tmp/home/.local/state/bxos/security-scan.json"
qdir="$tmp/home/.local/share/bxos/quarantine"

# ---- usage ----
[[ "$(code "$binary" security disk nonsense)" == 2 ]] || fail 'disk usage exits 2'
[[ "$(code "$binary" security scan nowhere)" == 2 ]] || fail 'scan usage exits 2'
[[ "$(code "$binary" security vulns extra)" == 2 ]] || fail 'vulns usage exits 2'
[[ "$(code "$binary" security scan quarantine nonsense x)" == 2 ]] || fail 'quarantine usage exits 2'

# ---- disk ----
run "$binary" security disk --json | jq -e '.data.root == "nvme0n1p2" and (.data.encrypted | not) and ([.data.chain[].name] == ["nvme0n1p2","nvme0n1"])' >/dev/null || fail "disk plain: $(run "$binary" security disk --json)"
DISK=luks run "$binary" security disk status --json | jq -e '.data.root == "luks-root" and .data.encrypted and .data.luks_version == "2" and ([.data.chain[].name] == ["luks-root","sda2","sda"])' >/dev/null || fail "disk luks: $(DISK=luks run "$binary" security disk --json)"
DISK=old run "$binary" security disk --json | jq -e '.data.root == "sda1" and (.data.encrypted | not) and ([.data.chain[].name] == ["sda1","sda"])' >/dev/null || fail "disk with an old lsblk: $(DISK=old run "$binary" security disk --json)"
DISK=none run "$binary" security disk --json | jq -e '.data.root == "" and .data.chain == []' >/dev/null || fail 'disk without a root device'
run "$binary" security disk | grep -q 'disk encryption: off' || fail 'disk says off'
[[ "$(DISK=luks code "$binary" security disk encrypt --yes)" == 0 ]] || fail 'encrypt when encrypted exits 0'
DISK=luks run "$binary" security disk encrypt | grep -q 'already encrypted' || fail 'encrypt says already encrypted'
[[ "$(code "$binary" security disk encrypt)" == 2 ]] || fail 'encrypt without --yes is the plan'
run "$binary" security disk encrypt --dry-run | grep -q 'LUKS2' || fail 'the plan names LUKS2'
run "$binary" security disk encrypt --dry-run | grep -q 'recovery key' || fail 'the plan has the recovery key'
run "$binary" security disk encrypt --dry-run | grep -q 'snapshot' || fail 'the plan has the snapshot'
[[ "$(code "$binary" security disk encrypt --yes)" == 4 ]] || fail 'encrypt --yes is refused'
{ run "$binary" security disk encrypt --yes 2>&1 || true; } | grep -q 'not available yet: the boot step is being tested' || fail 'the refusal says why'
{ run "$binary" security disk encrypt --yes 2>&1 || true; } | grep -q 'Plan: encrypt' || fail 'the refusal prints the plan'

# ---- scan: missing engines are skipped, never a failure ----
[[ "$(ENGDIR="$tmp/none" code "$binary" security scan all)" == 0 ]] || fail 'a scan with no engines exits 0'
ENGDIR="$tmp/none" run "$binary" security scan --json | jq -e '.data.areas.downloads.status == "skipped" and (.data.areas.downloads.fix == "bxos install clamav")
	and .data.areas.projects.status == "skipped" and .data.areas.system.status == "skipped" and (.data.areas.system.reason | test("not installed"))' >/dev/null || fail "skipped engines: $(ENGDIR="$tmp/none" run "$binary" security scan --json)"

# ---- scan downloads: found, no move without --yes ----
echo 'X5O!P%@AP' > "$tmp/home/Downloads/eicar.com"; echo ok > "$tmp/home/Downloads/fine.txt"
: > "$LOG"; run "$binary" security scan downloads --json | jq -e --arg f "$tmp/home/Downloads/eicar.com" '.data.areas.downloads.status == "found" and .data.areas.downloads.engine == "clamscan"
	and .data.areas.downloads.findings[0].file == $f and .data.areas.downloads.findings[0].signature == "Win.Test.EICAR_HDB-1"' >/dev/null || fail "scan downloads: $(run "$binary" security scan downloads --json)"
has "clamscan -i -r" || fail 'clamscan runs with -i -r'
[[ -e "$tmp/home/Downloads/eicar.com" ]] || fail 'without --yes nothing is moved'
run "$binary" security scan downloads | grep -q 'Add --yes to move' || fail 'the scan says how to move them'
jq -e 'select(.kind == "malware.found")' "$events" >/dev/null || fail 'malware is logged'

# ---- with --yes: quarantine ----
run "$binary" security scan downloads --yes --json > "$tmp/out.json"
[[ ! -e "$tmp/home/Downloads/eicar.com" && -e "$tmp/home/Downloads/fine.txt" ]] || fail 'the infected file is moved, the rest stays'
id="$(jq -r '.data.areas.downloads.findings[0].quarantine_id' "$tmp/out.json")"
[[ -n "$id" && "$id" != null && -e "$qdir/$id" ]] || fail "the file is in quarantine: $(cat "$tmp/out.json")"
[[ "$(stat -c %a "$qdir/$id")" == 0 ]] || fail "quarantined files have mode 000: $(stat -c %a "$qdir/$id")"
jq -e --arg id "$id" --arg f "$tmp/home/Downloads/eicar.com" '.items[0].id == $id and .items[0].original == $f and .items[0].found == "Win.Test.EICAR_HDB-1" and (.items[0].at | length) > 0' "$qdir/index.json" >/dev/null || fail 'the index has the entry'
run "$binary" security scan quarantine --json | jq -e --arg id "$id" '.data.items[0].id == $id' >/dev/null || fail 'quarantine lists it'
run "$binary" security scan quarantine list | grep -q "$id" || fail 'quarantine list for people'
[[ "$(code "$binary" security scan quarantine restore nosuchid --yes)" == 4 ]] || fail 'an unknown id exits 4'
[[ "$(code "$binary" security scan quarantine restore "$id")" == 2 ]] || fail 'restore without --yes is a plan'
[[ -e "$qdir/$id" ]] || fail 'the plan moved nothing'
echo other > "$tmp/home/Downloads/eicar.com"
[[ "$(code "$binary" security scan quarantine restore "$id" --yes)" == 4 ]] || fail 'restore over an existing file exits 4'
rm "$tmp/home/Downloads/eicar.com"
run "$binary" security scan quarantine restore "$id" --yes >/dev/null
[[ -e "$tmp/home/Downloads/eicar.com" && ! -e "$qdir/$id" ]] || fail 'restore puts it back'
[[ "$(stat -c %a "$tmp/home/Downloads/eicar.com")" == 600 ]] || fail 'a restored file has mode 600'
jq -e '.items == []' "$qdir/index.json" >/dev/null || fail 'restore removes the entry'
run "$binary" security scan downloads --yes >/dev/null
id="$(jq -r '.items[0].id' "$qdir/index.json")"
[[ "$(code "$binary" security scan quarantine delete "$id")" == 2 ]] || fail 'delete without --yes is a plan'
run "$binary" security scan quarantine delete "$id" --yes >/dev/null
[[ ! -e "$qdir/$id" ]] && jq -e '.items == []' "$qdir/index.json" >/dev/null || fail 'delete removes the file and the entry'
jq -e 'select(.kind == "quarantine.restore")' "$events" >/dev/null && jq -e 'select(.kind == "quarantine.delete")' "$events" >/dev/null || fail 'quarantine changes are logged'

# ---- scan projects: gitleaks per repo (no secret printed), osv-scanner ----
: > "$LOG"; run "$binary" security scan projects --json > "$tmp/out.json"
jq -e --arg f "$tmp/home/Projects/leaky/config/app.env" '.data.areas.projects.status == "found" and .data.areas.projects.repos == 2
	and (.data.areas.projects.findings[] | select(.kind == "secret") | .file == $f and .line == 3 and .rule == "aws-access-token")
	and (.data.areas.projects.findings[] | select(.kind == "package") | .package == "lodash" and .ids == ["GHSA-p6mc-m468-83gw","GHSA-35jh-r3h4-6jhm"])
	and ([.data.areas.projects.findings[] | select(.kind == "package")] | length) == 1' "$tmp/out.json" >/dev/null || fail "scan projects: $(cat "$tmp/out.json")"
! grep -q 'AKIAIOSFODNN7SECRETX' "$tmp/out.json" || fail 'the secret value is printed in JSON'
! { run "$binary" security scan projects 2>&1 | grep -q 'AKIAIOSFODNN7SECRETX'; } || fail 'the secret value is printed for people'
! grep -q 'AKIAIOSFODNN7SECRETX' "$results" || fail 'the secret value is saved'
! has 'node_modules' || fail 'node_modules is not scanned'
has 'gitleaks detect --no-banner --redact --report-format json --report-path' || fail "gitleaks arguments: $(cat "$LOG")"
has 'osv-scanner --format json -r' || fail 'osv-scanner runs'
jq -e 'select(.kind == "secret.found")' "$events" >/dev/null || fail 'secrets are logged'

# ---- scan system: lynis and rkhunter through sudo ----
: > "$LOG"; run "$binary" security scan system --json | jq -e '.data.areas.system.status == "found" and .data.areas.system.hardening_index == 67
	and (.data.areas.system.findings[] | select(.engine == "lynis") | .text == "Found one or more vulnerable packages." and .test == "PKGS-7392")
	and (.data.areas.system.findings[] | select(.engine == "rkhunter") | .text | test("egrep"))
	and ([.data.areas.system.findings[]] | length) == 2' >/dev/null || fail "scan system: $(run "$binary" security scan system --json)"
has 'sudo lynis audit system --quick --no-colour' && has 'sudo rkhunter --check --sk --rwo' || fail "system engines run through sudo: $(cat "$LOG")"

# ---- results keep every area ----
run "$binary" security scan results --json | jq -e '.data.areas.downloads.engine == "clamscan" and .data.areas.projects.status == "found" and .data.areas.system.hardening_index == 67' >/dev/null || fail 'results keep every area'
jq -e '.downloads.at and .projects.at and .system.at' "$results" >/dev/null || fail 'the results file has every area'
run "$binary" security scan results | grep -q 'hardening index 67' || fail 'results for people'
: > "$LOG"; run "$binary" security scan --dry-run | grep -q 'Nothing was changed' || fail 'a dry run only shows the plan'
! has 'clamscan' || fail 'the dry run scanned'

# ---- vulns ----
[[ "$(ENGDIR="$tmp/none" code "$binary" security vulns)" == 4 ]] || fail 'vulns without arch-audit exits 4'
{ ENGDIR="$tmp/none" run "$binary" security vulns 2>&1 || true; } | grep -q 'arch-audit' || fail 'the refusal says how to install it'
run "$binary" security vulns --json | jq -e '.data.format == "text" and .data.count == 2
	and (.data.vulns[0] | .package == "curl" and .issues == ["CVE-2023-38545","CVE-2023-38546"] and .severity == "High" and .fixed == "8.5.0-1")
	and (.data.vulns[1] | .package == "openjpeg2" and .fixed == false and .severity == "Low")' >/dev/null || fail "vulns text: $(run "$binary" security vulns --json)"
AJSON=1 run "$binary" security vulns --json | jq -e '.data.format == "json" and .data.count == 3 and .data.vulns[1].package == "lib32-curl" and .data.vulns[0].advisory == "AVG-2841"
	and (.data.vulns[0] | .package == "curl" and .issues == ["CVE-2023-38545","CVE-2023-38546"] and .severity == "High" and .fixed == "8.5.0-1")
	and (.data.vulns[2] | .fixed == false)' >/dev/null || fail "vulns json: $(AJSON=1 run "$binary" security vulns --json)"
run "$binary" security vulns | grep -q 'bxos system update' || fail 'vulns says how to fix'
echo "security-scan-test: ok"
