#!/usr/bin/env bash
# The pacman Server lines that read from the BxOS package mirror (website/docs/try/mirror.md), for the shell build scripts
# (try/factory/build-image.sh, try/iso/build-iso.sh). The same lines as `matchbox scripts/mirror.bxs servers`, which
# tests/mirror_test.bxs checks.
#   . try/mirror/servers.sh; mirror_servers ARCH SNAP [BASE]
# ARCH is x86_64 or aarch64, SNAP the mirror week (YYYY/MM/DD), BASE the mirror's URL (default MIRROR_BASE, else our S3).
# MIRROR_BASE=none prints only the upstream line: a build straight from Arch's own servers, as before the mirror.
#   . try/mirror/servers.sh; mirror_files [BASE]
# The mirror's pinned files folder (try/mirror/files.json), or nothing for MIRROR_BASE=none or a mirror without files.

# mirror_servers ARCH SNAP [BASE]: the pool, the week's indexes, then the upstream as a safety net
mirror_servers() {
	local arch=$1 snap=$2 base=${3:-${MIRROR_BASE:-https://downloads.ortussolutions.com/ortussolutions/bxos/mirror}}
	if [[ "$arch" == x86_64 ]]; then
		[[ "$base" == none ]] || printf 'Server = %s\n' "$base/arch/pool" "$base/arch/$snap/\$repo/os/\$arch"
		printf 'Server = %s\n' "https://archive.archlinux.org/repos/$snap/\$repo/os/\$arch"
	else
		[[ "$base" == none ]] || printf 'Server = %s\n' "$base/archlinuxarm/pool" "$base/archlinuxarm/$snap/\$arch/\$repo"
		printf 'Server = %s\n' "http://mirror.archlinuxarm.org/\$arch/\$repo"
	fi
}

# mirror_files [BASE]: the folder of pinned files (JDKs, the Rust toolchain), or nothing when the build skips the mirror or
# the mirror has no files yet (no files/manifest.json). Packages fall back to the upstream by themselves; rustup and bxos java
# do not, so they keep their own servers then.
mirror_files() {
	local base=${1:-${MIRROR_BASE:-https://downloads.ortussolutions.com/ortussolutions/bxos/mirror}}
	[[ "$base" == none ]] && return 0
	curl -fsI --max-time 20 "$base/files/manifest.json" >/dev/null 2>&1 || return 0
	printf '%s\n' "$base/files"
}
