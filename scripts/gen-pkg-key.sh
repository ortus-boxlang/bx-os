#!/usr/bin/env bash
# Makes the BxOS package repository signing key (OpenPGP, Ed25519, no passphrase). pacman verifies with OpenPGP, so this is a different key from
# the release key (scripts/gen-signing-key.sh). Run once, on your machine:
#   scripts/gen-pkg-key.sh [OUTDIR]
# Writes OUTDIR/bxos-pkg.key (PRIVATE: store it as the GitHub secret BXOS_PKG_SIGNING_KEY, then delete the file), src/resources/keys/bxos-pkg.asc (public:
# commit it) and src/resources/keys/bxos-pkg.fpr (the fingerprint, one line: `bxos setup windows` trusts exactly this key). Until the secret exists the
# repository is published unsigned (scripts/build-pkg-repo.sh) and `bxos setup windows` installs from it with a warning.
set -euo pipefail
out="${1:-$HOME}"
root="$(cd "$(dirname "$0")/.." && pwd)"
command -v gpg >/dev/null || { echo "gpg is required" >&2; exit 1; }
[[ ! -e "$out/bxos-pkg.key" ]] || { echo "$out/bxos-pkg.key exists; not overwriting" >&2; exit 1; }
umask 077
home="$(mktemp -d)"; trap 'rm -rf "${home:?}"' EXIT
export GNUPGHOME="$home"
gpg --batch --quiet --passphrase '' --quick-generate-key "BxOS packages <packages@ortussolutions.com>" ed25519 sign never
fpr="$(gpg --batch --with-colons --list-keys | awk -F: '$1 == "fpr" { print $10; exit }')"
mkdir -p "$out" "$root/src/resources/keys"
gpg --batch --armor --export-secret-keys "$fpr" > "$out/bxos-pkg.key"
gpg --batch --armor --export "$fpr" > "$root/src/resources/src/resources/keys/bxos-pkg.asc"
echo "$fpr" > "$root/src/resources/src/resources/keys/bxos-pkg.fpr"
echo "Private key: $out/bxos-pkg.key"
echo "  -> add it as the repository secret BXOS_PKG_SIGNING_KEY (paste the whole file), then delete it or keep it offline."
echo "Public key:  $root/src/resources/src/resources/keys/bxos-pkg.asc and the fingerprint $root/src/resources/src/resources/keys/bxos-pkg.fpr"
echo "  -> commit both. From then on the repository is signed and bxos requires the signature."
