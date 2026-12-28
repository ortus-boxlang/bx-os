#!/usr/bin/env bash
# Ghostty's Zig dependencies, from the BxOS mirror first and upstream second (packaging/ghostty/PKGBUILD runs `fetch`; CI's
# scripts/mirror-zig-deps.sh runs `fill`). Replaces nix/build-support/fetch-zig-cache.sh, which only knows each package's upstream
# URL: Codeberg blocks the addresses of cloud runners (HTTP 429), and arocc is only there.
#
# The mirror holds each package's source archive as HASH.EXT, where HASH is the package's Zig hash (the key in build.zig.zon.json)
# and EXT comes from its URL (tar.gz for git). Zig hashes what it fetches, and every fetch here must print the expected hash, so a
# wrong or altered file in the mirror can never be used.
#
# Usage:
#   zig-deps.sh fetch ZON_JSON          into $ZIG_GLOBAL_CACHE_DIR: each package the cache lacks, from the mirror, then upstream,
#                                       then a known copy of a Codeberg repository
#   zig-deps.sh fill ZON_JSON OUTDIR    each package the mirror lacks, as HASH.EXT in OUTDIR, checked by Zig (CI uploads OUTDIR)
# Environment: ZIG_MIRROR (default the BxOS mirror on downloads.ortussolutions.com), ZIG (default zig).
# Exit codes: 0 done, 1 a package could not be fetched or did not match its hash, 2 bad usage.
set -euo pipefail
ZIG_MIRROR=${ZIG_MIRROR:-https://downloads.ortussolutions.com/ortussolutions/bxos/mirror/zig}
ZIG=${ZIG:-zig}

# copies of repositories that refuse CI runners: "UPSTREAM COPY", the same commits (the hash check proves it)
ALTERNATES=(
	"https://codeberg.org/ziglang/arocc https://github.com/Vexu/arocc"
)

# entries ZON_JSON: one "HASH<TAB>URL" line per package
entries() {
	jq -r 'to_entries[] | "\(.key)\t\(.value.url)"' "$1"
}

# ext URL: the mirror file's extension (git sources are archived as tar.gz)
ext() {
	local u=${1%%[?#]*}
	case $1 in git+*) echo tar.gz; return 0 ;; esac
	case $u in
		*.tar.gz) echo tar.gz ;; *.tgz) echo tgz ;; *.tar.xz) echo tar.xz ;; *.tar.zst) echo tar.zst ;; *.zip) echo zip ;;
		*) echo "zig-deps: no archive type in $1" >&2; return 1 ;;
	esac
}

# alternates URL: the known copies of URL's repository, same commit (none for most)
alternates() {
	local u=$1 pair up copy repo
	[[ $u == git+* ]] || return 0
	repo=${u#git+}; repo=${repo%%#*}
	for pair in "${ALTERNATES[@]}"; do
		read -r up copy <<<"$pair"
		[[ "$repo" == "$up" ]] && echo "git+$copy#${u#*#}"
	done
	return 0
}

# fetched SOURCE HASH: zig fetch SOURCE into $ZIG_GLOBAL_CACHE_DIR (15 minutes at most); 0 only when Zig printed HASH
fetched() {
	local got
	got=$(timeout 900 "$ZIG" fetch "$1" 2>&1 | tail -n 1) || { echo "zig-deps: zig fetch $1: ${got:-failed}" >&2; return 1; }
	[[ "$got" == "$2" ]] && return 0
	echo "zig-deps: $1 is $got, not $2" >&2
	return 1
}

# fetch ZON_JSON: every package into the cache, mirror first
fetch() {
	local zon=$1 hash url src e
	[[ -n "${ZIG_GLOBAL_CACHE_DIR:-}" ]] || { echo "zig-deps: set ZIG_GLOBAL_CACHE_DIR" >&2; return 2; }
	while IFS=$'\t' read -r hash url; do
		[[ -e "$ZIG_GLOBAL_CACHE_DIR/p/$hash.tar.gz" || -d "$ZIG_GLOBAL_CACHE_DIR/p/$hash" ]] && continue
		e=$(ext "$url") || return 1
		if fetched "$ZIG_MIRROR/$hash.$e" "$hash"; then echo "zig-deps: $hash from the mirror"; continue; fi
		for src in "$url" $(alternates "$url"); do
			if fetched "$src" "$hash"; then echo "zig-deps: $hash from $src"; continue 2; fi
		done
		echo "zig-deps: $hash could not be fetched (the mirror, $url$([[ -n "$(alternates "$url")" ]] && echo ", $(alternates "$url")"))" >&2
		return 1
	done < <(entries "$zon")
	return 0
}

# archive URL FILE: the source archive of URL (a git commit is archived with git), 0 when made
archive() {
	local url=$1 file=$2 repo commit work
	if [[ $url != git+* ]]; then
		curl -sfL --retry 2 -o "$file" "$url"
		return
	fi
	repo=${url#git+}; commit=${repo#*#}; repo=${repo%%#*}
	work=$(mktemp -d)
	git -C "$work" init -q && git -C "$work" fetch -q --depth 1 "$repo" "$commit" \
		&& git -C "$work" archive --prefix="${repo##*/}/" -o "$file" FETCH_HEAD
	local c=$?
	rm -rf "$work"
	return "$c"
}

# fill ZON_JSON OUTDIR: what the mirror lacks, checked, into OUTDIR
fill() {
	local zon=$1 out=$2 hash url e src made cache
	# absolute: archive() runs git in a scratch folder
	mkdir -p "$out"; out=$(cd "$out" && pwd)
	cache=$(mktemp -d)
	while IFS=$'\t' read -r hash url; do
		e=$(ext "$url") || { rm -rf "$cache"; return 1; }
		if curl -sfI "$ZIG_MIRROR/$hash.$e" >/dev/null; then echo "zig-deps: $hash is mirrored"; continue; fi
		made=""
		for src in "$url" $(alternates "$url"); do
			archive "$src" "$out/$hash.$e" 2>/dev/null && { made=$src; break; }
		done
		[[ -n "$made" ]] || { echo "zig-deps: $hash could not be downloaded ($url)" >&2; rm -rf "$cache"; return 1; }
		if ! ZIG_GLOBAL_CACHE_DIR="$cache" fetched "$out/$hash.$e" "$hash"; then
			rm -f "$out/$hash.$e"; rm -rf "$cache"; return 1
		fi
		echo "zig-deps: $hash added from $made"
	done < <(entries "$zon")
	rm -rf "$cache"
	return 0
}

[[ "${ZIG_DEPS_LIB:-0}" == 1 ]] && return 0
case "${1:-}" in
	fetch) [[ $# -eq 2 ]] || { echo "usage: zig-deps.sh fetch ZON_JSON" >&2; exit 2; }; fetch "$2" ;;
	fill) [[ $# -eq 3 ]] || { echo "usage: zig-deps.sh fill ZON_JSON OUTDIR" >&2; exit 2; }; fill "$2" "$3" ;;
	*) echo "usage: zig-deps.sh fetch ZON_JSON | fill ZON_JSON OUTDIR" >&2; exit 2 ;;
esac
