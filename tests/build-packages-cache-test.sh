#!/usr/bin/env bash
# The package cache of scripts/build-packages.sh (BUILD_PACKAGES_LIB=1): a cached package is copied instead of built, a built one is kept
# with its split packages and without debug packages, and bxos-hyprbars is never cached. Also the pinned AUR list (packaging/aur.txt).
# Usage: build-packages-cache-test.sh [binary] (the binary is not used; the harness asks for one)
. "$(dirname "$0")/lib/harness.sh"
lib() { (BUILD_PACKAGES_LIB=1; . "$root/scripts/build-packages.sh"; "$@"); }
cache="$tmp/cache"; dest="$tmp/dest"; mkdir -p "$cache" "$dest"

# nothing cached yet: from_cache fails, so the package is built
lib from_cache ghostty "$cache" "$dest" >/dev/null && fail 'an empty cache builds the package'
# no cache folder given: always built
lib from_cache ghostty "" "$dest" >/dev/null && fail 'no cache builds the package'

# a build of ghostty adds two packages and a debug package next to one that was there before
: > "$dest/limine-snapper-sync-1.33.2-1-aarch64.pkg.tar.zst"
before="$(ls "$dest")"
: > "$dest/ghostty-1.4.0-2-aarch64.pkg.tar.zst"; : > "$dest/ghostty-terminfo-1.4.0-2-aarch64.pkg.tar.zst"; : > "$dest/ghostty-debug-1.4.0-2-aarch64.pkg.tar.zst"
lib keep_in_cache ghostty "$cache" "$dest" "$before" || fail 'keep_in_cache failed'
[[ "$(ls "$cache/ghostty" | tr '\n' ' ')" == "ghostty-1.4.0-2-aarch64.pkg.tar.zst ghostty-terminfo-1.4.0-2-aarch64.pkg.tar.zst " ]] \
	|| fail "the cache keeps what the build made, without debug packages: $(ls "$cache/ghostty")"

# the next run: ghostty comes from the cache
fresh="$tmp/fresh"; mkdir -p "$fresh"
out=$(lib from_cache ghostty "$cache" "$fresh") || fail 'a cached package is not built again'
[[ "$out" == *"ghostty: from the cache"* ]] || fail "the log says it came from the cache: $out"
[[ -f "$fresh/ghostty-1.4.0-2-aarch64.pkg.tar.zst" && -f "$fresh/ghostty-terminfo-1.4.0-2-aarch64.pkg.tar.zst" ]] || fail 'both cached packages are copied'

# bxos-hyprbars is never kept nor taken
before="$(ls "$dest")"; : > "$dest/bxos-hyprbars-0.57.2-1-aarch64.pkg.tar.zst"
lib keep_in_cache bxos-hyprbars "$cache" "$dest" "$before" || fail 'keep_in_cache bxos-hyprbars failed'
[[ ! -e "$cache/bxos-hyprbars" ]] || fail 'bxos-hyprbars is not cached'
mkdir -p "$cache/bxos-hyprbars"; : > "$cache/bxos-hyprbars/bxos-hyprbars-0.57.2-1-aarch64.pkg.tar.zst"
lib from_cache bxos-hyprbars "$cache" "$fresh" >/dev/null && fail 'bxos-hyprbars is always built'
# no cache folder: nothing is kept
lib keep_in_cache ghostty "" "$dest" "" || fail 'keep_in_cache without a cache failed'
# the pinned AUR list: packages per CPU, in file order, and the commit of one
list="$tmp/aur.txt"
printf '%s\n' '# comment line' 'alpha-bin 1111 x86_64,aarch64' 'beta 2222 x86_64' 'gamma 3333 aarch64' '' > "$list"
[[ "$(lib aur_packages "$list" x86_64 | tr '\n' ' ')" == "aur/alpha-bin aur/beta " ]] || fail "x86_64 packages: $(lib aur_packages "$list" x86_64)"
[[ "$(lib aur_packages "$list" aarch64 | tr '\n' ' ')" == "aur/alpha-bin aur/gamma " ]] || fail "aarch64 packages: $(lib aur_packages "$list" aarch64)"
[[ "$(lib aur_commit "$list" beta)" == 2222 ]] || fail 'the commit of a pinned package'
lib aur_commit "$list" missing >/dev/null && fail 'a package that is not pinned has no commit'
# the real list: every line has a full commit and known CPUs
while read -r name commit cpus; do
	[[ -z "$name" || "$name" == \#* ]] && continue
	[[ "$commit" =~ ^[0-9a-f]{40}$ ]] || fail "$name: the commit is not a full git commit: $commit"
	[[ ",$cpus," =~ ^(,(x86_64|aarch64))+,$ ]] || fail "$name: unknown CPUs: $cpus"
done < "$root/packaging/aur.txt"
echo 'build packages cache tests passed'
