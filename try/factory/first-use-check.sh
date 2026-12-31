#!/usr/bin/env bash
# bxos-ci-first-use USER: checks, in a booted Try image, what the slim image leaves for first use (website/docs/try/factory.md, "Installs on
# first use"). The image must not carry the apps that install on demand, the build tools or the kernel headers; the camera module must
# still load; and as USER, the first cargo fetches the Rust toolchain and bxos install brings in a repository app (Dolphin) and an AUR app
# (VS Code). Run as root (screens.py runs it through the QEMU guest agent). USER gets passwordless sudo for this run only.
# Prints one "ok" or "FAIL" line per check; exits 1 when any check failed.
set -uo pipefail
user=${1:-sam}
fails=0
sudoers=/etc/sudoers.d/90-bxos-ci-first-use

# check NAME COMMAND...: runs COMMAND and prints the result (the end of its output when it failed)
check() {
	local name=$1 out
	shift
	if out=$("$@" 2>&1); then
		echo "ok   $name"
	else
		echo "FAIL $name: $(tail -c 600 <<<"$out")"
		fails=$((fails + 1))
	fi
}
installed() { pacman -Q "$1" >/dev/null; }
# the image's own packages, listed when it was built (build-image.sh phase_screens): Setup has run by now and installed more
image_list=/etc/bxos-ci/image-packages.txt
in_image() { grep -qxF -- "$1" "$image_list"; }
not_in_image() { ! grep -qxF -- "$1" "$image_list"; }

id "$user" >/dev/null 2>&1 || { echo "FAIL no user $user"; exit 1; }
[[ -s "$image_list" ]] || { echo "FAIL no list of the image's packages ($image_list)"; exit 1; }
trap 'rm -f "$sudoers"' EXIT
printf '%s ALL=(ALL) NOPASSWD: ALL\n' "$user" > "$sudoers" && chmod 440 "$sudoers" || { echo "FAIL sudoers for $user"; exit 1; }

# what the image leaves out (catalog image: false, the build tools yay --removemake takes away, the camera's build inputs)
for p in pane-bin dolphin ufw timeshift cups cups-pdf visual-studio-code-bin go cmake linux-headers v4l2loopback-dkms dkms; do
	check "not in the image: $p" not_in_image "$p"
done
for p in ripgrep okular gwenview brave-bin rustup; do
	check "in the image: $p" in_image "$p"
done
check "no Rust toolchain in the image" bash -c "! compgen -G '/home/$user/.rustup/toolchains/*' >/dev/null"
check "the camera module is kept" modinfo v4l2loopback
check "the camera module loads" modprobe v4l2loopback

# first use, as USER in a login shell (its PATH has ~/.cargo/bin and ~/.local/bin)
check "first cargo fetches the Rust toolchain" timeout 1200 runuser -l "$user" -c "cargo --version"
check "bxos install dolphin (a repository app)" timeout 900 runuser -l "$user" -c "bxos install dolphin --yes"
check "dolphin is installed" installed dolphin
check "bxos install vscode (an AUR app)" timeout 1500 runuser -l "$user" -c "bxos install vscode --yes"
check "VS Code is installed" bash -c "pacman -Q visual-studio-code-bin && command -v code"
check "the AUR build left no build tools" bash -c "! pacman -Q go cmake 2>/dev/null | grep -q ."

echo "first use: $fails failed"
[[ $fails -eq 0 ]]
