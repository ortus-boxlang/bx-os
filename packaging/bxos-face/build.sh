#!/usr/bin/env bash
# Builds bxos-face for the CPU it runs on (website/docs/build/bxos-face.md): the program (src/, BoxLang plus the Rust module in src/native,
# compiled by MatchBox Native Fusion) and the PAM module (pam/, cargo), both stripped.
#   packaging/bxos-face/build.sh OUTDIR     writes OUTDIR/bxos-face and OUTDIR/pam_bxos_face.so
# MATCHBOX=/path/to/matchbox picks the compiler (default: matchbox on PATH). Needs cargo, and the network for the crates and for the
# ONNX Runtime build that ort links in (cdn.pyke.io). Used by the PKGBUILD and by CI job 7b.
set -euo pipefail
here="$(cd "$(dirname "$0")" && pwd)"
out="${1:?output folder}"
mb="${MATCHBOX:-matchbox}"
command -v "$mb" >/dev/null || { echo "build: no matchbox (set MATCHBOX or put it on PATH; scripts/get-matchbox.sh gets one)" >&2; exit 4; }
command -v cargo >/dev/null || { echo "build: cargo is required" >&2; exit 4; }
mkdir -p "$out"; out="$(cd "$out" && pwd)"
stage="$(mktemp -d)"
trap 'rm -rf "$stage"' EXIT
cp -r "$here/src/." "$stage/"
# MatchBox makes a cargo project under $TMPDIR/matchbox-fusion/ENTRY/PID-N and builds it with --offline, so on a machine whose cargo cache
# lacks its crates the first build fails: fetch them for that project and build once more (as bx-os-try's tools/build-guest.sh does)
fusion="${TMPDIR:-/tmp}/matchbox-fusion"
if ! (cd "$stage" && "$mb" --target native --output bxos-face Main.bxs); then
	project="$(ls -td "$fusion"/*/*/ 2>/dev/null | head -1 || true)"
	[[ -n "$project" && -f "$project/Cargo.toml" ]] || { echo "build: MatchBox failed and left no cargo project to fetch for" >&2; exit 1; }
	echo "build: fetching the crates of $project, then building again"
	cargo fetch --manifest-path "$project/Cargo.toml"
	(cd "$stage" && "$mb" --target native --output bxos-face Main.bxs)
fi
# the fusion build keeps debug info (about 70 MB); the stripped program is about a third of that
strip --strip-all -o "$out/bxos-face" "$stage/bxos-face"
chmod 755 "$out/bxos-face"
(cd "$here/pam" && CARGO_TARGET_DIR="$stage/pam-target" cargo build --quiet --release --locked --lib)
install -m 755 "$stage/pam-target/release/libpam_bxos_face.so" "$out/pam_bxos_face.so"
strip --strip-unneeded "$out/pam_bxos_face.so"
echo "build: $out/bxos-face ($(du -h "$out/bxos-face" | cut -f1)), $out/pam_bxos_face.so ($(du -h "$out/pam_bxos_face.so" | cut -f1)), $(uname -m)"
