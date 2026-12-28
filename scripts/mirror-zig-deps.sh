#!/usr/bin/env bash
# Fill the BxOS mirror of ghostty's Zig dependencies (CI job 13): downloads the ghostty release and Zig for this CPU that
# packaging/ghostty/PKGBUILD names, checks both against the PKGBUILD's sha256 sums, then writes every package the mirror lacks into
# OUTDIR as HASH.EXT (packaging/ghostty/zig-deps.sh fill). CI uploads OUTDIR to ortussolutions/bxos/mirror/zig.
# Usage: mirror-zig-deps.sh OUTDIR
# Environment: WORK (default a scratch folder), ZIG_MIRROR (passed on to zig-deps.sh).
# Exit codes: 0 done (OUTDIR may be empty), 1 a download or a check failed, 2 bad usage.
set -euo pipefail
[[ $# -eq 1 ]] || { echo "usage: mirror-zig-deps.sh OUTDIR" >&2; exit 2; }
out=$1
root="$(cd "$(dirname "$0")/.." && pwd)"
pkg="$root/packaging/ghostty"
work=${WORK:-$(mktemp -d)}
mkdir -p "$work" "$out"
cpu=$(uname -m)

# the PKGBUILD's own names and sums, read in a subshell: sourcing it here would overwrite this script's variables (its arch=())
pkgvars() {
	# shellcheck disable=SC1091
	( . "$pkg/PKGBUILD"; z="source_$1[0]"; zs="sha256sums_$1[0]"
	  printf '%s\n' "${source[0]}" "${sha256sums[0]}" "${!z:-}" "${!zs:-}" "$_archive" "$_zig" )
}
mapfile -t v < <(pkgvars "$cpu")
src=${v[0]}; sum=${v[1]}; zsrc=${v[2]}; zsum=${v[3]}; archive=${v[4]}; zigver=${v[5]}
[[ -n "$zsrc" && -n "$zsum" ]] || { echo "mirror-zig-deps: the PKGBUILD names no Zig for $cpu" >&2; exit 1; }
echo "mirror-zig-deps: $src and, for $cpu, $zsrc"

# get URL SUM FILE: downloads URL to FILE and checks its sha256
get() {
	[[ -f "$3" ]] || curl -sfL --retry 3 -o "$3" "$1" || { echo "mirror-zig-deps: $1 could not be downloaded" >&2; return 1; }
	echo "$2  $3" | sha256sum -c --quiet - || { echo "mirror-zig-deps: $1 does not match the PKGBUILD's sha256" >&2; rm -f "$3"; return 1; }
}

get "$src" "$sum" "$work/${src##*/}"
get "$zsrc" "$zsum" "$work/${zsrc##*/}"
tar -xzf "$work/${src##*/}" -C "$work" "$archive/build.zig.zon.json"
tar -xJf "$work/${zsrc##*/}" -C "$work"
ZIG="$work/zig-$cpu-linux-$zigver/zig" bash "$pkg/zig-deps.sh" fill "$work/$archive/build.zig.zon.json" "$out"
echo "mirror-zig-deps: $(find "$out" -type f | wc -l) new file(s) in $out"
