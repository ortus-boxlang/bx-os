#!/usr/bin/env bash
# Builds the BxOS pacman repository folder for one architecture from finished packages:
#   scripts/build-pkg-repo.sh OUTDIR PACKAGE.pkg.tar.zst...
# Writes OUTDIR/bxos.db.tar.gz and bxos.files.tar.gz (repo-add) and copies the packages in. When the secret BXOS_PKG_SIGNING_KEY (the armored
# private key from scripts/gen-pkg-key.sh) is set, every package and the database get a .sig and the script prints "signed"; without it
# it prints "unsigned" and warns. A stable publish must refuse the unsigned result (the caller checks the printed mode).
# A package with an epoch (name-1:2.0-1-ARCH) is copied in as name-1_2.0-1-ARCH, because GitHub artifacts refuse a colon; pacman
# downloads the file name the database records, so the name is free.
# Publish OUTDIR as https://downloads.ortussolutions.com/ortussolutions/bxos/packages/ARCH/ (one folder per architecture).
set -euo pipefail
out="${1:?output folder}"; shift
(( $# )) || { echo "give at least one package file" >&2; exit 2; }
command -v repo-add >/dev/null || { echo "repo-add (pacman) is required" >&2; exit 1; }
mkdir -p "$out"
copied=()
for pkg in "$@"; do
	[[ -f "$pkg" ]] || { echo "no such package: $pkg" >&2; exit 2; }
	name="$(basename "$pkg")"; cp -f "$pkg" "$out/${name//:/_}"; copied+=("$out/${name//:/_}")
done
mode=unsigned
if [[ -n "${BXOS_PKG_SIGNING_KEY:-}" ]]; then
	command -v gpg >/dev/null || { echo "gpg is required to sign" >&2; exit 1; }
	umask 077
	home="$(mktemp -d)"; trap 'rm -rf "${home:?}"' EXIT
	export GNUPGHOME="$home"
	printf '%s\n' "$BXOS_PKG_SIGNING_KEY" | gpg --batch --quiet --import
	fpr="$(gpg --batch --with-colons --list-secret-keys | awk -F: '$1 == "fpr" { print $10; exit }')"
	[[ -n "$fpr" ]] || { echo "BXOS_PKG_SIGNING_KEY holds no secret key" >&2; exit 1; }
	if [[ -f "$(dirname "$0")/../src/resources/keys/bxos-pkg.fpr" && "$(tr -d '[:space:]' < "$(dirname "$0")/../src/resources/keys/bxos-pkg.fpr")" != "$fpr" ]]; then
		echo "the secret is not the key in src/resources/keys/bxos-pkg.fpr" >&2; exit 1
	fi
	for pkg in "${copied[@]}"; do gpg --batch --yes --detach-sign --local-user "$fpr" -o "$pkg.sig" "$pkg"; done
	repo-add --sign --key "$fpr" "$out/bxos.db.tar.gz" "${copied[@]}" >&2
	mode=signed
else
	echo "warning: BXOS_PKG_SIGNING_KEY is not set, the repository is UNSIGNED (clients install from it with a warning)" >&2
	repo-add "$out/bxos.db.tar.gz" "${copied[@]}" >&2
fi
echo "$mode"
