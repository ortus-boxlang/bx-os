#!/usr/bin/env bash
# scripts/gen-pkg-key.sh and scripts/build-pkg-repo.sh: the key pair, the unsigned build without the secret, the signed build with it. repo-add is
# faked (the real one needs pacman); gpg is real. Usage: pkg-repo-test.sh BINARY
. "$(dirname "$0")/lib/harness.sh"
command -v gpg >/dev/null || fail 'gpg is needed for this test'
mkdir -p "$tmp/repo/scripts" "$tmp/repo/src/resources/keys" "$tmp/bin" "$tmp/out"
cp "$root/scripts/gen-pkg-key.sh" "$root/scripts/build-pkg-repo.sh" "$tmp/repo/scripts/"
# repo-add fake: records its arguments and makes the database file (and a .sig with --sign)
stub repo-add 'echo "repo-add $*" >> "$LOG"; db=""; for a in "$@"; do case "$a" in *.db.tar.gz) db="$a";; esac; done; : > "$db"; [[ "$*" == *--sign* ]] && : > "$db.sig"; exit 0'
export LOG="$tmp/log"; : > "$LOG"
run() { env PATH="$tmp/bin:$PATH" HOME="$tmp" LOG="$LOG" "$@"; }
echo "pkg" > "$tmp/bxos-hyprbars-0.57.2-1-x86_64.pkg.tar.zst"
pkg="$tmp/bxos-hyprbars-0.57.2-1-x86_64.pkg.tar.zst"

# without the secret: unsigned, loud, still a usable repository
mode="$(run bash "$tmp/repo/scripts/build-pkg-repo.sh" "$tmp/out/u" "$pkg" 2>"$tmp/err")"
[[ "$mode" == unsigned ]] || fail "unsigned mode: $mode"
grep -q UNSIGNED "$tmp/err" || fail 'the unsigned warning'
[[ -f "$tmp/out/u/bxos.db.tar.gz" && -f "$tmp/out/u/$(basename "$pkg")" && ! -e "$tmp/out/u/$(basename "$pkg").sig" ]] || fail 'unsigned files'
grep -q -- '--sign' "$LOG" && fail 'unsigned run asked repo-add to sign'
[[ "$(code bash "$tmp/repo/scripts/build-pkg-repo.sh" "$tmp/out/x")" == 2 ]] || fail 'no packages exits 2'
# a package with an epoch is copied in without the colon (GitHub artifacts refuse one), and repo-add records that file
echo "pkg" > "$tmp/brave-bin-1:1.101.68-1-x86_64.pkg.tar.zst"; : > "$LOG"
run bash "$tmp/repo/scripts/build-pkg-repo.sh" "$tmp/out/e" "$tmp/brave-bin-1:1.101.68-1-x86_64.pkg.tar.zst" >/dev/null 2>&1 || fail 'epoch build'
[[ -f "$tmp/out/e/brave-bin-1_1.101.68-1-x86_64.pkg.tar.zst" ]] && ! ls "$tmp/out/e" | grep -q : || fail "epoch file name: $(ls "$tmp/out/e")"
grep -q "repo-add $tmp/out/e/bxos.db.tar.gz $tmp/out/e/brave-bin-1_1.101.68-1-x86_64.pkg.tar.zst" "$LOG" || fail "repo-add gets the copied file: $(cat "$LOG")"

# the key pair
run bash "$tmp/repo/scripts/gen-pkg-key.sh" "$tmp/priv" >/dev/null || fail 'gen-pkg-key'
[[ -s "$tmp/priv/bxos-pkg.key" && -s "$tmp/repo/src/resources/keys/bxos-pkg.asc" && "$(wc -l < "$tmp/repo/src/resources/keys/bxos-pkg.fpr")" == 1 ]] || fail 'key files'
grep -q 'BEGIN PGP PRIVATE KEY' "$tmp/priv/bxos-pkg.key" && grep -q 'BEGIN PGP PUBLIC KEY' "$tmp/repo/src/resources/keys/bxos-pkg.asc" || fail 'key armor'
[[ "$(code bash "$tmp/repo/scripts/gen-pkg-key.sh" "$tmp/priv")" != 0 ]] || fail 'an existing key is not overwritten'

# with the secret: signed, and the signature verifies with the public key
: > "$LOG"
mode="$(BXOS_PKG_SIGNING_KEY="$(cat "$tmp/priv/bxos-pkg.key")" run bash "$tmp/repo/scripts/build-pkg-repo.sh" "$tmp/out/s" "$pkg" 2>/dev/null)"
[[ "$mode" == signed ]] || fail "signed mode: $mode"
grep -q -- '--sign' "$LOG" && [[ -f "$tmp/out/s/$(basename "$pkg").sig" ]] || fail 'signed files'
verify="$(mktemp -d)"; GNUPGHOME="$verify" gpg --batch --quiet --import "$tmp/repo/src/resources/keys/bxos-pkg.asc"
GNUPGHOME="$verify" gpg --batch --verify "$tmp/out/s/$(basename "$pkg").sig" "$tmp/out/s/$(basename "$pkg")" 2>/dev/null || fail 'the package signature verifies'
# a secret that is not the committed key is refused
echo "0000000000000000000000000000000000000000" > "$tmp/repo/src/resources/keys/bxos-pkg.fpr"
[[ "$(BXOS_PKG_SIGNING_KEY="$(cat "$tmp/priv/bxos-pkg.key")" code bash "$tmp/repo/scripts/build-pkg-repo.sh" "$tmp/out/m" "$pkg")" != 0 ]] || fail 'a secret that is not keys/bxos-pkg.fpr is refused'
echo "pkg-repo-test ok"
