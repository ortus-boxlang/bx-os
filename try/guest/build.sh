#!/usr/bin/env bash
# Compiles bxos-try, the Try BxOS guest binary: the BoxLang sources in src/ plus the native I/O module in src/native/ (MatchBox Native
# Fusion, which needs cargo). The version comes from VERSION (pkgver-pkgrel, also read by packaging/bxos-try/PKGBUILD).
#   try/guest/build.sh OUTPUT            MATCHBOX=/path/to/matchbox overrides the matchbox on PATH
set -euo pipefail
here="$(cd "$(dirname "$0")" && pwd)"
out="${1:?output file}"
mb="${MATCHBOX:-matchbox}"
version="$(tr -d '[:space:]' < "$here/VERSION")"
[[ "$version" =~ ^[0-9][0-9A-Za-z.+_]*-[0-9]+$ ]] || { echo "build: VERSION must be pkgver-pkgrel, not $version" >&2; exit 2; }
stage="$(mktemp -d)"
trap 'rm -rf "$stage"' EXIT
cp -r "$here/src/." "$stage/"
sed -i "s/@@VERSION@@/$version/" "$stage/bxtry/Entry.bx"
(cd "$stage" && "$mb" --target native --output bxos-try Main.bxs)
mkdir -p "$(dirname "$out")"
install -m 755 "$stage/bxos-try" "$out"
echo "build: $out ($version, $(uname -m))"
