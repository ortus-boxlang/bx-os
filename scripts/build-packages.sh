#!/usr/bin/env bash
# Builds the BxOS packages for the CPU it runs on, as root in a clean Arch (x86_64) or Arch Linux ARM (aarch64) container:
#   scripts/build-packages.sh OUTDIR [PACKAGE...]
# Default packages: bxos-hyprbars and limine-snapper-sync (snapshots in the Limine boot menu of the Try images) on both CPUs; ghostty and
# bxos-xremap-hypr on aarch64 only (x86_64 gets them from Arch and the AUR); bxos-try (the Try guest package) when its binary is at
# try/guest/dist/bxos-try-CPU (CI job 7 puts it there from jobs 4 and 4b).
# Each one is built with makepkg as a throwaway "builder" user, after root installs its dependencies with pacman. The finished
# .pkg.tar.zst files land in OUTDIR; scripts/build-pkg-repo.sh turns them into the repository folder. Used by CI job 7.
set -euo pipefail
out="${1:?output folder}"; shift
root="$(cd "$(dirname "$0")/.." && pwd)"
cpu="$(uname -m)"
if (( $# )); then pkgs=("$@"); else
	pkgs=(bxos-hyprbars limine-snapper-sync)
	[[ "$cpu" == aarch64 ]] && pkgs+=(ghostty bxos-xremap-hypr)
	[[ -x "$root/try/guest/dist/bxos-try-$cpu" ]] && pkgs+=(bxos-try)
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
	[[ -f "$dir/PKGBUILD" ]] || { echo "no such package: packaging/$p" >&2; exit 2; }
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
done
# no debug split packages in the repository
rm -f "$dest"/*-debug-*.pkg.tar.zst
cp -f "$dest"/*.pkg.tar.zst "$out/"
ls -l "$out"
