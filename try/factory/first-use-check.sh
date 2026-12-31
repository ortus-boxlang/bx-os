#!/usr/bin/env bash
# bxos-ci-first-use USER image|installs: checks, in a booted Try image, what the slim image leaves for first use (website/docs/try/factory.md,
# "Installs on first use"). Run as root (screens.py runs it through the QEMU guest agent), in two parts:
#   image     before Setup, because Setup installs some of these apps itself: the image does not carry the apps that install on demand, the
#             build tools or the kernel headers, and the camera module still loads.
#   installs  after Setup, as USER (with passwordless sudo for this run only): the first cargo fetches the Rust toolchain, and bxos install
#             brings in a repository app (Dolphin) and an AUR app (VS Code).
# Prints one "ok" or "FAIL" line per check; exits 1 when any check failed.
set -uo pipefail
user=${1:-sam}
part=${2:-}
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
absent() { ! pacman -Q "$1" >/dev/null 2>&1; }

[[ $part == image || $part == installs ]] || { echo "FAIL say image or installs"; exit 2; }
id "$user" >/dev/null 2>&1 || { echo "FAIL no user $user"; exit 1; }

finish() {
	echo "first use ($part): $fails failed"
	[[ $fails -eq 0 ]]
	exit
}

if [[ $part == image ]]; then
	# what the image leaves out (catalog image: false, the build tools yay --removemake takes away, the camera's build inputs)
	for p in pane-bin dolphin ufw timeshift cups cups-pdf visual-studio-code-bin go cmake linux-headers v4l2loopback-dkms dkms; do
		check "not in the image: $p" absent "$p"
	done
	for p in ripgrep okular gwenview brave-bin rustup; do
		check "in the image: $p" installed "$p"
	done
	check "no Rust toolchain in the image" bash -c "! compgen -G '/home/$user/.rustup/toolchains/*' >/dev/null"
	check "the camera module is kept" modinfo v4l2loopback
	check "the camera module loads" modprobe v4l2loopback
	finish
fi

trap 'rm -f "$sudoers"' EXIT
printf '%s ALL=(ALL) NOPASSWD: ALL\n' "$user" > "$sudoers" && chmod 440 "$sudoers" || { echo "FAIL sudoers for $user"; exit 1; }

# first use, as USER in a login shell (its PATH has ~/.cargo/bin and ~/.local/bin)
check "first cargo fetches the Rust toolchain" timeout 1200 runuser -l "$user" -c "cargo --version"
check "bxos install dolphin (a repository app)" timeout 900 runuser -l "$user" -c "bxos install dolphin --yes"
check "dolphin is installed" installed dolphin
# Setup may have installed VS Code already: taken away, so that the next check is a real install
installed visual-studio-code-bin 2>/dev/null && check "VS Code is removed for the next check" pacman -R --noconfirm visual-studio-code-bin
check "bxos install vscode (an AUR app)" timeout 1500 runuser -l "$user" -c "bxos install vscode --yes"
check "VS Code is installed" bash -c "pacman -Q visual-studio-code-bin && command -v code"
check "the AUR build left no build tools" bash -c "! pacman -Q go cmake 2>/dev/null | grep -q ."

finish
