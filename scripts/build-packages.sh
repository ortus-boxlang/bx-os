#!/usr/bin/env bash
# Builds the BxOS packages for the CPU it runs on, as root in a clean Arch (x86_64) or Arch Linux ARM (aarch64) container:
#   scripts/build-packages.sh OUTDIR [PACKAGE...]
# Default packages: bxos-hyprbars, limine-snapper-sync (snapshots in the Limine boot menu of the Try images) and bxos-face (face sign-in,
# website/docs/build/bxos-face.md) and bxos-jenv (jenv at a pinned commit for bxos java) on both CPUs; ghostty and
# bxos-xremap-hypr on aarch64 only (x86_64 gets them from Arch and the AUR). bxos-try, the Try guest package, is built and published
# by bx-os-try as its own [bxos-try] repository. Every AUR package that packaging/aur.txt pins for this CPU is built too, as
# aur/NAME, from that exact AUR commit.
# Each one is built with makepkg as a throwaway "builder" user, after root installs its dependencies with pacman. The finished
# .pkg.tar.zst files land in OUTDIR; scripts/build-pkg-repo.sh turns them into the repository folder. Used by CI job 7.
# BXOS_PACKAGE_CACHE=DIR: a package whose files are already in DIR/NAME is taken from there and not built, and a package that is built
# is copied there. CI job 7 keeps each DIR/NAME with actions/cache, keyed by a hash of the package's files and the week. bxos-hyprbars
# is never cached: it must match the Hyprland in the repositories that day. BUILD_PACKAGES_LIB=1 only defines the functions (tests).
set -euo pipefail

# from_cache NAME CACHE DEST: copies NAME's cached packages into DEST; fails (builds it) when CACHE is "", NAME is bxos-hyprbars or
# CACHE/NAME holds no package
from_cache() {
	local name="$1" cache="$2" dest="$3"
	[[ -n "$cache" && "$name" != bxos-hyprbars ]] && compgen -G "$cache/$name/*.pkg.tar.zst" >/dev/null || return 1
	cp -f "$cache/$name"/*.pkg.tar.zst "$dest/"
	echo "==> $name: from the cache ($(cd "$cache/$name" && echo *.pkg.tar.zst))"
}

# keep_in_cache NAME CACHE DEST BEFORE: copies the packages the build of NAME added to DEST (those not in BEFORE, the listing of DEST
# taken before the build; ghostty makes two) into CACHE/NAME, debug packages left out. Does nothing when CACHE is "" or NAME is bxos-hyprbars.
keep_in_cache() {
	local name="$1" cache="$2" dest="$3" before="$4" file
	[[ -n "$cache" && "$name" != bxos-hyprbars ]] || return 0
	mkdir -p "$cache/$name"
	while read -r file; do
		[[ -n "$file" && "$file" != *-debug-* ]] && cp -f "$dest/$file" "$cache/$name/"
	done < <(comm -13 <(printf '%s\n' "$before" | sort) <(ls "$dest" | sort))
	return 0
}

# aur_packages LIST CPU: prints aur/NAME for each package LIST (packaging/aur.txt) pins for CPU, in file order
aur_packages() {
	awk -v cpu="$2" '!/^#/ && NF >= 3 && index("," $3 ",", "," cpu ",") { print "aur/" $1 }' "$1"
}

# aur_commit LIST NAME: prints the AUR commit LIST pins for NAME; fails when NAME is not there
aur_commit() {
	awk -v name="$2" '!/^#/ && $1 == name { print $2; found = 1 } END { exit !found }' "$1"
}

[[ "${BUILD_PACKAGES_LIB:-0}" == 1 ]] && return 0
out="${1:?output folder}"; shift
cache="${BXOS_PACKAGE_CACHE:-}"
root="$(cd "$(dirname "$0")/.." && pwd)"
cpu="$(uname -m)"
if (( $# )); then pkgs=("$@"); else
	pkgs=(bxos-hyprbars limine-snapper-sync bxos-face bxos-jenv)
	[[ "$cpu" == aarch64 ]] && pkgs+=(ghostty bxos-xremap-hypr)
	mapfile -t -O "${#pkgs[@]}" pkgs < <(aur_packages "$root/packaging/aur.txt" "$cpu")
fi
mkdir -p "$out"; out="$(cd "$out" && pwd)"
pacman -Syu --noconfirm --needed base-devel git sudo >/dev/null
id -u builder >/dev/null 2>&1 || useradd -m builder
work=/home/builder/src; rm -rf "$work"; cp -r "$root" "$work"; chown -R builder "$work"
# makepkg runs as builder, so it writes to a folder builder owns; the packages are copied to OUTDIR at the end
dest=/home/builder/out; rm -rf "$dest"; install -d -o builder "$dest"
git config --system --add safe.directory '*'

# deps PKGDIR [VAR=VALUE...]: installs what the PKGBUILD depends on and needs to build (as root, from the repositories)
deps() {
	local dir="$1" list; shift
	# the PKGBUILD's own split packages (ghostty depends on ghostty-terminfo) are made here, not installed
	list="$(su builder -c "cd '$dir' && $* makepkg --printsrcinfo" | awk -F' = ' '/^pkgname = / { own[$2] = 1 } /^\t(make)?depends = / { sub(/[<>=].*/, "", $2); want[$2] = 1 } END { for (d in want) if (!(d in own)) print d }' | sort -u)"
	# sonames like libgtk-4.so are provided by the package named next to them; pacman resolves them too
	[[ -z "$list" ]] || pacman -S --noconfirm --needed $list >/dev/null
}

for p in "${pkgs[@]}"; do
	dir="$work/packaging/$p"
	from_cache "$p" "$cache" "$dest" && continue
	if [[ "$p" == aur/* ]]; then
		# the AUR package at the pinned commit (a full clone, so any pinned commit can be checked out)
		commit="$(aur_commit "$work/packaging/aur.txt" "${p#aur/}")" || { echo "not in packaging/aur.txt: ${p#aur/}" >&2; exit 2; }
		dir="$work/$p"
		su builder -c "git clone -q 'https://aur.archlinux.org/${p#aur/}.git' '$dir' && git -C '$dir' checkout -q '$commit'"
	fi
	[[ -f "$dir/PKGBUILD" ]] || { echo "no such package: $p" >&2; exit 2; }
	before="$(ls "$dest")"
	echo "==> $p for $cpu"
	envs=()
	if [[ "$p" == bxos-hyprbars ]]; then
		# the plugin loads only into the exact Hyprland it was built for: build against the one in the repositories now
		pacman -S --noconfirm --needed hyprland cmake ninja pkgconf patch >/dev/null
		hypr="$(pacman -Q hyprland | awk '{print $2}' | sed 's/-[0-9.]*$//; s/^[0-9]*://')"
		minor="$(echo "$hypr" | cut -d. -f1-2)"
		ref="$(git ls-remote --tags --refs https://github.com/hyprwm/hyprland-plugins.git "v${minor}.*" | awk -F/ '{print $NF}' | sort -V | tail -1)"
		[[ -n "$ref" ]] || { echo "no hyprland-plugins tag for Hyprland $hypr (looked for v${minor}.*)" >&2; exit 1; }
		echo "Hyprland $hypr, hyprland-plugins $ref"
		envs=("BXOS_HYPRLAND=$hypr" "BXOS_PLUGINS_REF=$ref")
	fi
	deps "$dir" "${envs[@]}"
	su builder -c "cd '$dir' && ${envs[*]} PKGDEST='$dest' PKGEXT=.pkg.tar.zst makepkg -f --noconfirm --nodeps"
	keep_in_cache "$p" "$cache" "$dest" "$before"
done
# no debug split packages in the repository
rm -f "$dest"/*-debug-*.pkg.tar.zst
cp -f "$dest"/*.pkg.tar.zst "$out/"
ls -l "$out"
