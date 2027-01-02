#!/usr/bin/env bash
# Decides which live ISOs a nightly or release run publishes (.github/workflows/iso.yml, website/docs/try/live-iso-plan.md, I7-5) and lays them
# out for S3 (ortussolutions/bxos/iso): VERSION/bxos-VERSION-ARCH.iso, its .sha256, its manifest (.json) and the install reports, plus
# latest.json, which names the newest ISO of each CPU on each channel (snapshot: X.Y.Z-snapshot, stable: X.Y.Z). A stable ISO has a build
# id (BUILD_ID, the build date as YYYYMMDD, try/factory/plan.sh) and goes in its own folder: VERSION/BUILD_ID/bxos-VERSION-BUILD_ID-ARCH.iso,
# so the monthly rebuild of a version never replaces an earlier build (no "+" in the names: S3 can read it as a space).
#
# The rule (decided 2026-12-28): an ISO is published only when every install scenario passed on it. The one exception: until an aarch64
# install has passed once (no published aarch64 manifest says "install": "pass"), the aarch64 ISO is published anyway, marked
# "install": "untested" (its installs are emulated and new). A held ISO leaves the last published one in place.
#
#   publish.sh RESULTS OUTDIR    RESULTS holds the run's artifacts: iso-image-ARCH/ (the ISO and .sha256) and iso-install-ARCH-NAME/
#                                (report.txt). env: IMAGE, CHANNEL, SNAP, BUILD_ID (stable only), BUILD, BUILT, REVISION, BXOS, CI_RUN, BASE (the published URL),
#                                SETS (the scenarios each CPU runs; try/iso/test/sets.json), LATEST (a file with the published
#                                latest.json; else BASE's).
#                                Writes OUTDIR/IMAGE/... (OUTDIR/IMAGE/BUILD_ID/... when stable) and OUTDIR/latest.json, prints one "ARCH: publish pass|publish untested|hold"
#                                line each, and writes OUTDIR/held with the CPUs it held. Exit 0, 1 a file is missing or bad, 2 usage.
#   PUBLISH_LIB=1 . publish.sh   loads the functions only (tests/iso-publish-test.sh)
set -euo pipefail
ARCHES=(x86_64 aarch64)
SETS=${SETS:-$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/test/sets.json}

# scenarios_for ARCH: the scenarios that CPU's installs run (SETS), one per line
scenarios_for() { jq -r --arg a "$1" '.[$a][]' "$SETS"; }

# install_result RESULTS ARCH: pass when every scenario's report for ARCH ends "scenario NAME: pass", else fail (a missing one is a fail)
install_result() {
	local dir=$1 arch=$2 name last
	for name in $(scenarios_for "$arch"); do
		last=$(tail -n 1 "$dir/iso-install-$arch-$name/report.txt" 2>/dev/null || true)
		[[ "$last" == "scenario $name: pass" ]] || { echo fail; return 0; }
	done
	echo pass
}

# passed_before LATEST ARCH: true when a published manifest of ARCH (either channel) says its installs passed
passed_before() { jq -e --arg a "$2" '[.[]? | objects | .[$a]?.install? // empty] | index("pass") != null' "$1" >/dev/null 2>&1; }

# decide RESULT ARCH LATEST: "publish pass", "publish untested" or "hold"
decide() {
	local result=$1 arch=$2 latest=$3
	if [[ "$result" == pass ]]; then echo "publish pass"; return; fi
	if [[ "$arch" == aarch64 ]] && ! passed_before "$latest" aarch64; then echo "publish untested"; return; fi
	echo hold
}

# scenario_results RESULTS ARCH: {"NAME": "pass" or "fail (why)"} for each scenario (the report's verdict), as JSON
scenario_results() {
	local dir=$1 arch=$2 name last out='{}'
	for name in $(scenarios_for "$arch"); do
		last=$(tail -n 1 "$dir/iso-install-$arch-$name/report.txt" 2>/dev/null || echo "no report")
		last=${last#"scenario $name: "}
		out=$(jq -c --arg n "$name" --arg r "$last" '. + {($n): $r}' <<<"$out")
	done
	echo "$out"
}

# manifest ISO ARCH INSTALL SCENARIOS_JSON [FILE]: the manifest of one published ISO (the same fields as a Try image's, plus the installs);
# FILE is its published name (default the ISO's own), and buildId the stable build id ("" on the snapshot channel)
manifest() {
	local iso=$1 arch=$2 install=$3 scen=$4 file=${5:-$(basename "$1")}
	jq -n --arg version "$IMAGE" --arg arch "$arch" --arg snapshot "$SNAP" --arg file "$file" --arg buildId "${BUILD_ID:-}" \
		--arg sha256 "$(sha256sum "$iso" | cut -d' ' -f1)" --argjson size "$(stat -c %s "$iso")" --arg revision "$REVISION" \
		--arg build "$BUILD" --arg built "$BUILT" --arg bxos "$BXOS" --arg ciRun "$CI_RUN" --arg install "$install" --argjson scenarios "$scen" \
		'{version: $version, buildId: $buildId, edition: "iso", arch: $arch, snapshot: $snapshot, file: $file, sha256: $sha256, size: $size, build: $build,
		  built: $built, revision: $revision, commit: $revision[0:7], bxos: $bxos, ciRun: $ciRun, install: $install, scenarios: $scenarios}'
}

# latest_with LATEST CHANNEL ARCH MANIFEST URL: LATEST with CHANNEL.ARCH set to MANIFEST plus its url (the other entries kept)
latest_with() { jq --arg c "$2" --arg a "$3" --argjson m "$4" --arg u "$5" 'del(.beta) | .[$c] = ((.[$c] // {}) + {($a): ($m + {url: $u})})' "$1"; }

[[ "${PUBLISH_LIB:-0}" == 1 ]] && return 0

[[ $# -eq 2 ]] || { echo "usage: publish.sh RESULTS OUTDIR" >&2; exit 2; }
results=$1; out=$2
[[ -f "$SETS" ]] || { echo "publish: no scenario sets at $SETS" >&2; exit 2; }
for v in IMAGE CHANNEL SNAP REVISION BASE; do [[ -n "${!v:-}" ]] || { echo "publish: $v is not set" >&2; exit 2; }; done
BUILD=${BUILD:-}; BUILT=${BUILT:-}; BXOS=${BXOS:-}; CI_RUN=${CI_RUN:-}
[[ "$CHANNEL" == snapshot || "$CHANNEL" == stable ]] || { echo "publish: CHANNEL must be snapshot or stable, not $CHANNEL" >&2; exit 2; }
BUILD_ID=${BUILD_ID:-}
if [[ "$CHANNEL" == stable ]]; then
	[[ "$BUILD_ID" =~ ^[0-9]{8}$ ]] || { echo "publish: a stable ISO needs BUILD_ID as YYYYMMDD, not '$BUILD_ID'" >&2; exit 2; }
	folder="$IMAGE/$BUILD_ID"; stem="bxos-$IMAGE-$BUILD_ID"
else
	BUILD_ID=""; folder="$IMAGE"; stem="bxos-$IMAGE"
fi
mkdir -p "$out/$folder"
latest="$out/latest.json"
if [[ -n "${LATEST:-}" ]]; then cp "$LATEST" "$latest"; else curl -fsSL "$BASE/latest.json" -o "$latest" 2>/dev/null || echo '{}' > "$latest"; fi
jq -e 'type == "object"' "$latest" >/dev/null 2>&1 || { echo "publish: the published latest.json is not a JSON object" >&2; exit 1; }
: > "$out/held"
for arch in "${ARCHES[@]}"; do
	result=$(install_result "$results" "$arch")
	what=$(decide "$result" "$arch" "$latest")
	echo "$arch: $what"
	if [[ "$what" == hold ]]; then echo "$arch" >> "$out/held"; continue; fi
	iso="$results/iso-image-$arch/bxos-$IMAGE-$arch.iso"
	[[ -f "$iso" && -f "$iso.sha256" ]] || { echo "publish: $iso or its .sha256 is missing" >&2; exit 1; }
	(cd "$(dirname "$iso")" && sha256sum -c --quiet "$(basename "$iso").sha256") || { echo "publish: $iso does not match its .sha256" >&2; exit 1; }
	# published under its build's name, with a .sha256 that names it
	cp "$iso" "$out/$folder/$stem-$arch.iso"
	(cd "$out/$folder" && sha256sum "$stem-$arch.iso" > "$stem-$arch.iso.sha256")
	for name in $(scenarios_for "$arch"); do
		[[ -f "$results/iso-install-$arch-$name/report.txt" ]] && cp "$results/iso-install-$arch-$name/report.txt" "$out/$folder/$stem-$arch-$name.txt"
	done
	m=$(manifest "$iso" "$arch" "${what#publish }" "$(scenario_results "$results" "$arch")" "$stem-$arch.iso")
	echo "$m" > "$out/$folder/$stem-$arch.json"
	latest_with "$latest" "$CHANNEL" "$arch" "$m" "$BASE/$folder/$stem-$arch.iso" > "$latest.new" && mv "$latest.new" "$latest"
done
exit 0
