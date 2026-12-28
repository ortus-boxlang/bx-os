#!/usr/bin/env bash
# ghostty's Zig dependencies (packaging/ghostty/zig-deps.sh) with a fake zig, curl and git: fetch takes the mirror first, then
# upstream, then the GitHub copy of a Codeberg repository, and refuses any source whose Zig hash is not the expected one; fill skips
# what the mirror has, archives git commits, and keeps only files Zig hashes as expected. Also the mirror helper's refusals
# (scripts/mirror-zig-deps.sh) and the PKGBUILD's use of the script and its sum.
# Usage: zig-deps-test.sh [binary] (not used; the harness asks for one)
. "$(dirname "$0")/lib/harness.sh"
script="$root/packaging/ghostty/zig-deps.sh"
export tmp
M=https://mirror.test/zig
AROCC='git+https://codeberg.org/ziglang/arocc#d0c8'
AROCC_GH='git+https://github.com/Vexu/arocc#d0c8'
FONT=https://deps.test/font-1.tar.xz
IMG='git+https://github.com/sergot/zigimg#c701'
cat > "$tmp/zon.json" <<EOF
{"aro-0.0.0-AAA": {"name": "aro", "url": "$AROCC", "hash": "x"},
 "N-V-__8AAFONT": {"url": "$FONT", "hash": "y"},
 "zigimg-0.1.0-IMG": {"name": "zigimg", "url": "$IMG", "hash": "z"}}
EOF
# fake zig: `zig fetch SRC` prints the hash $tmp/zigmap gives SRC (lines "SRC HASH") and caches it; anything else fails
stub zig 'echo "zig $*" >> "$tmp/log"; [[ "$1" == fetch ]] || exit 2
h=$(awk -v s="$2" '"'"'$1 == s {print $2}'"'"' "$tmp/zigmap"); [[ -n "$h" ]] || { echo "error: fetch failed" >&2; exit 1; }
mkdir -p "$ZIG_GLOBAL_CACHE_DIR/p"; : > "$ZIG_GLOBAL_CACHE_DIR/p/$h.tar.gz"; echo "$h"'
# fake curl: -I URL answers when URL is in $tmp/mirrored; -o FILE URL writes FILE when URL is in $tmp/web
stub curl 'echo "curl $*" >> "$tmp/log"; out=""; head=0; url=""
while (( $# )); do case $1 in -o) out=$2; shift ;; -sfI) head=1 ;; -*) ;; *) url=$1 ;; esac; shift; done
if (( head )); then grep -qxF "$url" "$tmp/mirrored" 2>/dev/null; exit; fi
grep -qxF "$url" "$tmp/web" 2>/dev/null || exit 22; echo "$url" > "$out"'
# fake git: fetch works for the repositories in $tmp/gitok; archive writes its -o file (relative to -C, as git does)
stub git 'echo "git $*" >> "$tmp/log"; dir=.; [[ "$1" == -C ]] && { dir=$2; shift 2; }
case $1 in init) ;; fetch) grep -qxF "${@: -2:1}" "$tmp/gitok" 2>/dev/null || exit 128 ;;
archive) for a in "$@"; do [[ "$prev" == -o ]] && (cd "$dir" && echo archived > "$a"); prev=$a; done; [[ "$*" == *"--prefix="*/* ]] || exit 3 ;; esac'
cat > "$tmp/zigmap0" <<EOF
$M/aro-0.0.0-AAA.tar.gz aro-0.0.0-AAA
$M/N-V-__8AAFONT.tar.xz N-V-__8AAFONT
$M/zigimg-0.1.0-IMG.tar.gz zigimg-0.1.0-IMG
EOF
run() { PATH="$tmp/bin:$PATH" ZIG_MIRROR=$M ZIG_GLOBAL_CACHE_DIR="$tmp/cache" bash "$script" "$@"; }
reset() { rm -rf "$tmp/cache" "$tmp/out"; : > "$tmp/log"; : > "$tmp/mirrored"; : > "$tmp/web"; : > "$tmp/gitok"; cp "$tmp/zigmap0" "$tmp/zigmap"; }

# fetch: everything from the mirror, nothing upstream
reset
run fetch "$tmp/zon.json" >/dev/null || fail 'fetch from a full mirror'
[[ $(grep -c '^zig fetch' "$tmp/log") == 3 ]] || fail "one fetch per package: $(cat "$tmp/log")"
grep -q codeberg "$tmp/log" && fail 'a mirrored package is not fetched upstream'
# a second run fetches nothing (the cache has them)
: > "$tmp/log"; run fetch "$tmp/zon.json" >/dev/null; [[ ! -s "$tmp/log" ]] || fail "cached packages are skipped: $(cat "$tmp/log")"

# fetch: the mirror lacks arocc and Codeberg refuses: the GitHub copy is used
reset
sed -i '/aro-0.0.0-AAA.tar.gz/d' "$tmp/zigmap"; echo "$AROCC_GH aro-0.0.0-AAA" >> "$tmp/zigmap"
o=$(run fetch "$tmp/zon.json") || fail 'arocc comes from its GitHub copy'
[[ "$o" == *"aro-0.0.0-AAA from $AROCC_GH"* ]] || fail "the source is named: $o"
grep -qF "zig fetch $AROCC" "$tmp/log" || fail 'upstream is tried before the copy'

# fetch: a mirror file with the wrong hash is not used; upstream is
reset
sed -i "s|^$M/N-V-__8AAFONT.tar.xz .*|$M/N-V-__8AAFONT.tar.xz N-V-__8AAEVIL|" "$tmp/zigmap"; echo "$FONT N-V-__8AAFONT" >> "$tmp/zigmap"
o=$(run fetch "$tmp/zon.json" 2>&1) || fail "a wrong mirror file falls back to upstream: $o"
[[ "$o" == *"is N-V-__8AAEVIL, not N-V-__8AAFONT"* && "$o" == *"N-V-__8AAFONT from $FONT"* ]] || fail "the mismatch is reported: $o"

# fetch: no source has the right hash: exit 1, naming every source tried
reset
sed -i '/aro-0.0.0-AAA/d' "$tmp/zigmap"; echo "$AROCC_GH aro-0.0.0-BAD" >> "$tmp/zigmap"
set +e; o=$(run fetch "$tmp/zon.json" 2>&1); c=$?; set -e
[[ $c == 1 ]] || fail "an unfetchable package exits 1, not $c"
[[ "$o" == *"aro-0.0.0-AAA could not be fetched (the mirror, $AROCC, $AROCC_GH)"* ]] || fail "the sources are named: $o"
set +e; o=$(PATH="$tmp/bin:$PATH" ZIG_GLOBAL_CACHE_DIR= bash "$script" fetch "$tmp/zon.json" 2>&1); c=$?; set -e
[[ $c == 2 && "$o" == *ZIG_GLOBAL_CACHE_DIR* ]] || fail "fetch needs the cache folder: $c $o"

# fill: the mirror has the font; arocc is archived from its GitHub copy, zigimg from upstream; both checked by Zig
reset
echo "$M/N-V-__8AAFONT.tar.xz" > "$tmp/mirrored"
printf '%s\n' https://github.com/Vexu/arocc https://github.com/sergot/zigimg > "$tmp/gitok"
printf '%s %s\n' "$tmp/out/aro-0.0.0-AAA.tar.gz" aro-0.0.0-AAA "$tmp/out/zigimg-0.1.0-IMG.tar.gz" zigimg-0.1.0-IMG >> "$tmp/zigmap"
o=$(cd "$tmp" && run fill "$tmp/zon.json" out) || fail "fill (a relative OUTDIR): $o"
[[ "$(cd "$tmp/out" && ls | tr '\n' ' ')" == "aro-0.0.0-AAA.tar.gz zigimg-0.1.0-IMG.tar.gz " ]] || fail "fill writes what the mirror lacks: $(ls "$tmp/out")"
[[ "$o" == *"N-V-__8AAFONT is mirrored"* && "$o" == *"aro-0.0.0-AAA added from $AROCC_GH"* ]] || fail "fill reports each package: $o"
grep -q -- '--prefix=arocc/' "$tmp/log" || fail 'a git commit is archived under one top folder'
# fill: a download Zig hashes differently is removed and fails the run
reset
echo "$FONT" > "$tmp/web"; printf '%s\n' https://github.com/Vexu/arocc https://github.com/sergot/zigimg > "$tmp/gitok"
printf '%s %s\n' "$tmp/out/aro-0.0.0-AAA.tar.gz" aro-0.0.0-AAA "$tmp/out/N-V-__8AAFONT.tar.xz" N-V-__8AAOTHER >> "$tmp/zigmap"
set +e; o=$(run fill "$tmp/zon.json" "$tmp/out" 2>&1); c=$?; set -e
[[ $c == 1 && ! -e "$tmp/out/N-V-__8AAFONT.tar.xz" ]] || fail "a file with the wrong hash is not kept: $c $(ls "$tmp/out")"
[[ "$o" == *"is N-V-__8AAOTHER, not N-V-__8AAFONT"* ]] || fail "the mismatch is reported: $o"

# usage
[[ $(code bash "$script") == 2 && $(code bash "$script" fill "$tmp/zon.json") == 2 ]] || fail 'bad usage exits 2'
# the PKGBUILD ships the script with its sum and runs it instead of fetch-zig-cache.sh
pkgb="$root/packaging/ghostty/PKGBUILD"
grep -q "$(sha256sum "$script" | cut -d' ' -f1)" "$pkgb" || fail 'the PKGBUILD has zig-deps.sh sha256 (update it after editing the script)'
grep -q 'zig-deps.sh" fetch build.zig.zon.json' "$pkgb" || fail 'prepare() fetches with zig-deps.sh'
grep -q fetch-zig-cache "$pkgb" && fail 'fetch-zig-cache.sh is not used (it only knows upstream)'
[[ $(code bash "$root/scripts/mirror-zig-deps.sh") == 2 ]] || fail 'mirror-zig-deps.sh needs OUTDIR'
# mirror-zig-deps.sh downloads the Zig for the CPU it runs on (the PKGBUILD's arch=() must not override it); the fake curl refuses all
reset
for cpu in x86_64 aarch64; do
	stub uname "echo $cpu"
	set +e; o=$(PATH="$tmp/bin:$PATH" WORK="$tmp/w-$cpu" bash "$root/scripts/mirror-zig-deps.sh" "$tmp/m" 2>&1); c=$?; set -e
	[[ $c == 1 ]] || fail "a download that fails exits 1 ($cpu): $c"
	[[ "$o" == *"for $cpu, https://ziglang.org/download/"*"/zig-$cpu-linux-"* ]] || fail "the $cpu Zig is the one downloaded on $cpu: $o"
	[[ "$o" == *"ghostty-"*"could not be downloaded"* ]] || fail "the failed download is named: $o"
done
echo "zig-deps-test: ok"
