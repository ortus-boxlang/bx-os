#!/usr/bin/env bash
# `bxos setup windows`: the plan (package repository, title bar plugin, window style) and what gets written, with fake pacman, sudo, id. The
# repository is signed with the key committed in keys/. Usage: windows-setup-test.sh BINARY
. "$(dirname "$0")/lib/harness.sh"
mkdir -p "$tmp/bin" "$tmp/home" "$tmp/etc/pacman.d"
export LOG="$tmp/log"; : > "$LOG"
cat > "$tmp/bin/pacman" <<'MOCK'
#!/usr/bin/env bash
case "$1" in
  -Q) [[ -n "${HAVE_BARS:-}" && "$*" == *bxos-hyprbars* ]] && exit 0; exit 1 ;;
  -Qq) [[ -n "${HAVE_BARS:-}" ]] && echo bxos-hyprbars; true ;;
  -Sy | -S) echo "pacman $*" >> "$LOG" ;;
  --version) echo "Pacman v7.0" ;;
  *) exit 9 ;;
esac
MOCK
stub_sudo_log
stub_id
stub pacman-conf 'echo "pacman-conf $*" >> "$LOG"; exit 0'
stub pacman-key 'echo "pacman-key $*" >> "$LOG"; exit 0'
printf '#!/usr/bin/env bash\necho "${FAKE_ARCH:-x86_64}"\n' > "$tmp/bin/uname"
chmod +x "$tmp/bin/"*
printf 'ID=arch\n' > "$tmp/os"; printf '[options]\n\n[core]\nInclude = /etc/pacman.d/mirrorlist\n\n[bxos]\nSigLevel = Never\nServer = old\n' > "$tmp/etc/pacman.conf"
run() { env BXOS_ETC="$tmp/etc" BXOS_OS_RELEASE="${OSF:-$tmp/os}" BXOS_STATE_HOME="$tmp/state" BXOS_CONFIG_HOME="$tmp/cfg" BXOS_SELF="$tmp/bin/self" HOME="$tmp/home" USER=dev PATH="$tmp/bin:$PATH" LOG="$LOG" "$@"; }
stub self 'echo "self $*" >> "$LOG"; exit 0'

# the plan: nothing written without --yes
[[ "$(code "$binary" setup windows)" == 2 ]] || fail 'no --yes exits 2'
run "$binary" setup windows --dry-run --json | jq -e '.ok and (.data.steps | map(.id) == ["repo-key","repo-bxos","packages","style"])' >/dev/null || fail "signed plan: $(run "$binary" setup windows --dry-run --json)"
run "$binary" setup windows --dry-run --json | jq -e '[.data.warnings[] | select(test("not signed"))] | length == 0' >/dev/null || fail 'a signed repository has no unsigned warning'
[[ "$(code "$binary" setup windows --style=cosmic --dry-run)" != 0 ]] || fail 'a bad style is refused'
[[ "$(FAKE_ARCH=riscv64 code "$binary" setup windows --dry-run)" != 0 ]] || fail 'an unsupported CPU is refused'
printf 'ID=ubuntu\n' > "$tmp/os2"
[[ "$(OSF="$tmp/os2" code "$binary" setup windows --dry-run)" != 0 ]] || fail 'a non-pacman system is refused'

# --yes: the repository script is written and run, the plugin installed, the style set
run "$binary" setup windows --yes --style=windows >/dev/null 2>&1 || fail "setup windows --yes: $(run "$binary" setup windows --yes --style=windows 2>&1 | tail -5)"
grep -q 'sudo bash .*bxos-repo.sh' "$LOG" || fail 'the repository script ran under sudo'
grep -q 'sudo pacman -Sy --needed --noconfirm bxos-hyprbars' "$LOG" || fail 'the plugin was installed'
grep -q 'pacman-key --lsign-key' "$LOG" || fail 'the package key was trusted'
grep -q 'self appearance windows style windows' "$LOG" || fail 'the style was set'

[[ "$(grep -c '^\[bxos\]' "$tmp/etc/pacman.conf")" == 1 ]] && grep -q '^SigLevel = Required DatabaseOptional' "$tmp/etc/pacman.conf" && ! grep -q 'Server = old' "$tmp/etc/pacman.conf" && grep -q '^\[core\]' "$tmp/etc/pacman.conf" || fail "pacman.conf: $(cat "$tmp/etc/pacman.conf")"
grep -q '^Include = .*/pacman.d/bxos-mirrorlist' "$tmp/etc/pacman.conf" || fail 'pacman.conf includes the mirror list'
[[ "$(cat "$tmp/etc/pacman.d/bxos-mirrorlist")" == 'Server = https://downloads.ortussolutions.com/ortussolutions/bxos/packages/$arch' ]] || fail "mirror list: $(cat "$tmp/etc/pacman.d/bxos-mirrorlist")"
# already installed: no repository, no install, only the style
: > "$LOG"
HAVE_BARS=1 run "$binary" setup windows --dry-run --json | jq -e '.data.steps | map(.id) == ["style"]' >/dev/null || fail 'an installed plugin only needs the style step'
echo "windows-setup-test ok"
