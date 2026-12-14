#!/usr/bin/env bash
# Makes the BxOS release signing key pair (Ed25519, OpenSSL). Run once, on your machine:
#   scripts/gen-signing-key.sh [OUTDIR]
# Writes OUTDIR/bxos-release.key (PRIVATE: store it as the GitHub secret BXOS_SIGNING_KEY, then delete the file) and
# src/resources/keys/release.pub (public: commit it). CI signs version-latest.properties and install.sh with the secret; the installer and
# `bxos update` verify with the public key.
set -euo pipefail
out="${1:-$HOME}"
root="$(cd "$(dirname "$0")/.." && pwd)"
command -v openssl >/dev/null || { echo "openssl is required" >&2; exit 1; }
[[ ! -e "$out/bxos-release.key" ]] || { echo "$out/bxos-release.key exists; not overwriting" >&2; exit 1; }
umask 077
openssl genpkey -algorithm ed25519 -out "$out/bxos-release.key"
mkdir -p "$root/src/resources/keys"
openssl pkey -in "$out/bxos-release.key" -pubout -out "$root/src/resources/keys/release.pub"
echo "Private key: $out/bxos-release.key"
echo "  -> add it as the repository secret BXOS_SIGNING_KEY (paste the whole file), then delete it or keep it offline."
echo "Public key:  $root/src/resources/keys/release.pub"
echo "  -> commit it, it is packed into the binary as a resource (src/resources/keys)."
