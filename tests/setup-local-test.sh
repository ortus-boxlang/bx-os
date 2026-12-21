#!/usr/bin/env bash
# Tests scripts/setup-local.sh, scripts/get-matchbox.sh and scripts/dev-build.sh (and scripts/lib/matchbox-ref.sh) with fake git, cargo, curl and mvm
# binaries first on PATH: no network, no real clone, no real build, no real mvm. The fake MatchBox they produce answers --version and the
# capability probes (the terminal UI canvas and a bytecode compile of cross-referencing classes): FAKE_TUI=1 (default) plays a build
# with bif-tui, FAKE_TUI=0 one without it; FAKE_SHARE=1 (default) plays a build with the class-file sharing fix, FAKE_SHARE=0 one without.
# Each case runs a copy of the scripts in its own scratch tree.
# Usage: bash tests/setup-local-test.sh   (needs no binary)
set -euo pipefail
src="$(cd "$(dirname "$0")/.." && pwd)"
tmp="$(mktemp -d)"; trap 'rm -rf "${tmp:?}"' EXIT
# system tools only: the host's ~/.local/bin, ~/.mvm/bin, etc. must not leak into the fakes
base_path=/usr/local/bin:/usr/bin:/bin
fail() { printf 'FAIL: %s\n' "$*" >&2; exit 1; }
has() { grep -qF -- "$2" "$1" 2>/dev/null || fail "$3: '$2' not found in $1: $(cat "$1" 2>/dev/null | head -n 20)"; }
lacks() { if grep -qF -- "$2" "$1" 2>/dev/null; then fail "$3: '$2' must not be in $1"; fi; }
command -v jq >/dev/null || fail "jq is required"

manifest_repo=https://github.com/ortus-boxlang/matchbox
manifest_version="$(jq -r .toolchain.matchbox.version "$src/box.json")"
sha=0123456789abcdef0123456789abcdef01234567

# ---- the fakes: they log every call to $FAKE_LOG and create what the scripts expect ----
mkdir -p "$tmp/bin" "$tmp/mvmbin"
cat > "$tmp/mb-template" <<'FAKE'
#!/usr/bin/env bash
printf 'fakebin %s\n' "$*" >> "${FAKE_LOG:-/dev/null}"
case "${1:-}" in
	--version|-v) echo "matchbox version ${FAKE_MB_VERSION:-${MB_VERSION:-0.14.0}}"; echo "commit: feedbee" ;;
	*--build*) if [[ "${FAKE_SHARE:-1}" == 1 ]]; then echo "Error: Compiler Error: Circular class reference: A -> B -> A" >&2; exit 1; else echo "thread 'main' has overflowed its stack" >&2; exit 134; fi ;;
	*probe.bxs) if [[ "${FAKE_TUI:-1}" == 1 ]]; then echo bxos-tui-ok; else echo "Error: Native class 'tui.TUI' not found. Ensure it is registered." >&2; exit 1; fi ;;
esac
# dev-build puts --output after --target; create the binary from whichever argument carries the path
case " $* " in
	*" --output "*)
		out=""
		while (( $# )); do [[ "$1" == --output ]] && { out="${2:-}"; break; }; shift; done
		[[ -n "$out" ]] || exit 0
		cat > "$out" <<'BIN'
#!/usr/bin/env bash
printf 'fakebin %s\n' "$*" >> "${FAKE_LOG:-/dev/null}"
[[ "${1:-}" == version ]] && echo "BxOS 0.11.0-dev"
exit 0
BIN
		chmod +x "$out" ;;
esac
exit 0
FAKE
cat > "$tmp/bin/git" <<'FAKE'
#!/usr/bin/env bash
echo "git $*" >> "$FAKE_LOG"
[[ "$1" == -C ]] && shift 2
case "$1" in
	clone|init) dest="${*: -1}"; mkdir -p "$dest/.git" ;;
	rev-parse) case "$*" in *--short*) echo "${FAKE_COMMIT:-abc1234}" ;; *--abbrev-ref*) echo "${FAKE_BRANCH:-develop}" ;; esac ;;
	ls-remote) printf '%s\trefs/heads/develop\n' "$sha" ;;
esac
exit 0
FAKE
sed -i "s/\$sha/$sha/" "$tmp/bin/git"
cat > "$tmp/bin/cargo" <<'FAKE'
#!/usr/bin/env bash
echo "cargo $* (in $PWD)" >> "$FAKE_LOG"
profile=debug; [[ " $* " == *" --release "* ]] && profile=release
mkdir -p "target/$profile"
cp "$FAKE_MB_TEMPLATE" "target/$profile/matchbox"; chmod +x "target/$profile/matchbox"
FAKE
# mvm: "use X" puts a MatchBox in $HOME/.mvm/bin, like the real one
cat > "$tmp/mvmbin/mvm" <<'FAKE'
#!/usr/bin/env bash
echo "mvm $*" >> "$FAKE_LOG"
case "$1" in use) mkdir -p "$HOME/.mvm/bin"; cp "$FAKE_MB_TEMPLATE" "$HOME/.mvm/bin/matchbox"; chmod +x "$HOME/.mvm/bin/matchbox" ;; esac
exit 0
FAKE
cat > "$tmp/bin/curl" <<'FAKE'
#!/usr/bin/env bash
echo "curl $*" >> "$FAKE_LOG"
out=""; url=""
while (( $# )); do case "$1" in -o) out="$2"; shift 2 ;; -*) shift ;; *) url="$1"; shift ;; esac; done
case "$url" in
	*/snapshot/version.json) printf '{"build_version":"0.14.0-snapshot+1","revision":"abc1234def","artifacts":[{"file":"matchbox-linux-x64","sha256":"%s"}]}\n' "$(sha256sum "$FAKE_PUBLISHED" | awk '{print $1}')" > "$out" ;;
	*/snapshot/matchbox-linux-x64) cp "$FAKE_PUBLISHED" "$out" ;;
	*) [[ "$out" == /dev/null ]] || echo ok > "$out" ;;
esac
FAKE
# The desktop tools are faked too, so --local can be tested without a running session. FAKE_NOCTALIA=1 makes the
# pgrep fake report a live shell; HYPRLAND_INSTANCE_SIGNATURE=x makes the script try to restart the desktop. uwsm is
# faked first so the test can never stop the real session.
cat > "$tmp/bin/uwsm" <<'FAKE'
#!/usr/bin/env bash
printf 'uwsm %s\n' "$*" >> "${FAKE_LOG:-/dev/null}"
exit 0
FAKE
cat > "$tmp/bin/hyprctl" <<'FAKE'
#!/usr/bin/env bash
printf 'hyprctl %s\n' "$*" >> "${FAKE_LOG:-/dev/null}"
exit 0
FAKE
cat > "$tmp/bin/noctalia" <<'FAKE'
#!/usr/bin/env bash
printf 'noctalia %s\n' "$*" >> "${FAKE_LOG:-/dev/null}"
exit 0
FAKE
cat > "$tmp/bin/pgrep" <<'FAKE'
#!/usr/bin/env bash
printf 'pgrep %s\n' "$*" >> "${FAKE_LOG:-/dev/null}"
[[ "${FAKE_NOCTALIA:-0}" == 1 && " $* " == *" -x noctalia "* ]]
FAKE
# bxos is faked so config apply does not reach the real binary.
cat > "$tmp/bin/bxos" <<'FAKE'
#!/usr/bin/env bash
printf 'bxos %s\n' "$*" >> "${FAKE_LOG:-/dev/null}"
exit 0
FAKE
chmod +x "$tmp/bin/"* "$tmp/mvmbin/"*
# Safety: every script under test runs with $tmp/bin first, so uwsm must resolve to the fake and never to the real one.
[[ "$(PATH="$tmp/bin:$base_path" command -v uwsm)" == "$tmp/bin/uwsm" ]] || fail "uwsm is not faked on the test PATH"

n=0
# fresh: a scratch repo with the scripts under test (root = $w/repo, so .cache is $w/repo/.cache); a clean HOME without mvm
fresh() {
	n=$((n+1)); w="$tmp/case$n"; r="$w/repo"; log="$w/log"
	mkdir -p "$r/scripts/lib" "$r/bootstrap" "$r/src" "$r/tests" "$r/tools"
	cp "$src/box.json" "$r/"; cp "$src/scripts/setup-local.sh" "$src/scripts/get-matchbox.sh" "$src/scripts/dev-build.sh" "$r/scripts/"
	cp "$src/scripts/lib/matchbox-ref.sh" "$r/scripts/lib/"
	: > "$r/src/Main.bxs"
	printf '#!/usr/bin/env bash\nexit 0\n' | tee "$r/bootstrap/gen-assets.sh" "$r/bootstrap/gen-version.sh" "$r/bootstrap/gen-docs.sh" "$r/tools/gen-commands.sh" "$r/scripts/get-modules.sh" > /dev/null
	chmod +x "$r/bootstrap/gen-assets.sh" "$r/bootstrap/gen-version.sh" "$r/bootstrap/gen-docs.sh" "$r/tools/gen-commands.sh" "$r/scripts/get-modules.sh"
	# The installer stages are faked: they log the exact call (and the MatchBox env) and install the binary they are given.
	cat > "$r/bootstrap/install.sh" <<'FAKE'
#!/usr/bin/env bash
printf 'installer %s [mb=%s]\n' "$*" "${BXOS_MATCHBOX_FILE:-none}" >> "${FAKE_LOG:-/dev/null}"
if [[ -n "${FAKE_INSTALLER_FAIL:-}" && "${1:-}" == "$FAKE_INSTALLER_FAIL" ]]; then
	echo "fake installer stage $1 failed" >&2
	exit 7
fi
case "${1:-}" in
	binary)
		dest="${BXOS_BIN_DIR:-$HOME/.local/bin}/bxos"; mkdir -p "${dest%/*}"
		for a in "$@"; do [[ -f "$a" && -x "$a" ]] && { cp "$a" "$dest"; chmod +x "$dest"; }; done ;;
esac
exit 0
FAKE
	chmod +x "$r/bootstrap/install.sh"
	rm -rf "${tmp:?}/home"; mkdir -p "$tmp/home"
	: > "$log"
}
# run SCRIPT ARGS...: output in $w/out, exit code in $rc; env: BXOS_MATCHBOX_* are cleared unless the case sets them.
# Every XDG/BXOS directory is pointed at the case HOME, so a script can never touch the real config, state, cache or data.
# mvm is only on the PATH when the case sets with_mvm=1.
with_mvm=0
run() {
	local s="$1" p="$tmp/bin"; shift
	(( ! with_mvm )) || p="$p:$tmp/mvmbin"
	set +e
	env -u BXOS_MATCHBOX_BRANCH -u BXOS_MATCHBOX_REPO -u MVM_HOME -u HYPRLAND_INSTANCE_SIGNATURE \
		-u BXOS_CONFIG_HOME -u BXOS_STATE_HOME -u BXOS_DATA_HOME -u BXOS_CACHE_HOME \
		XDG_CONFIG_HOME="$tmp/home/.config" XDG_STATE_HOME="$tmp/home/.local/state" \
		XDG_CACHE_HOME="$tmp/home/.cache" XDG_DATA_HOME="$tmp/home/.local/share" \
		"${extra_env[@]}" PATH="$p:$base_path" FAKE_LOG="$log" MB_VERSION="$manifest_version" FAKE_MB_TEMPLATE="$tmp/mb-template" \
		bash "$r/scripts/$s" "$@" </dev/null > "$w/out" 2>&1
	rc=$?
	set -e
}
extra_env=(HOME="$tmp/home" BXOS_BIN_DIR="$tmp/home/.local/bin")
mbdir() { echo "$r/.cache/matchbox-src/$1"; }
# the dev.env of the case as variables
devenv() { ( . "$r/.cache/dev.env"; printf '%s|%s|%s|%s\n' "$MATCHBOX" "$MATCHBOX_REPO" "$MATCHBOX_REF" "$MATCHBOX_COMMIT" ); }

# ---- --matchbox stable and snapshot: mvm installs and activates the MatchBox, then the capability probe decides ----
for kind in stable snapshot; do
	what=latest; [[ $kind == stable ]] || what=snapshot
	fresh; with_mvm=1; run setup-local.sh --matchbox "$kind" --no-build
	[[ $rc == 0 ]] || fail "$kind: exit $rc: $(cat "$w/out")"
	has "$log" "mvm install $what" "$kind: mvm install"; has "$log" "mvm use $what" "$kind: mvm use"
	lacks "$log" "git clone" "$kind: no clone"; lacks "$log" "cargo" "$kind: no cargo"
	[[ "$(devenv)" == "$tmp/home/.mvm/bin/matchbox|mvm ($kind)|$what|feedbee" ]] || fail "$kind dev.env: $(devenv)"
	has "$w/out" "MatchBox in use: repo mvm ($kind), ref $what, commit feedbee, path $tmp/home/.mvm/bin/matchbox" "$kind: summary"
	# a MatchBox without the terminal UI cannot compile bxos: stop, say so, record nothing, switch to nothing
	fresh; with_mvm=1; extra_env=(HOME="$tmp/home" BXOS_BIN_DIR="$tmp/home/.local/bin" FAKE_TUI=0); run setup-local.sh --matchbox "$kind" --no-build; extra_env=(HOME="$tmp/home" BXOS_BIN_DIR="$tmp/home/.local/bin")
	[[ $rc == 1 ]] || fail "$kind without the terminal UI: exit $rc: $(cat "$w/out")"
	has "$w/out" "cannot compile BxOS" "$kind: the capability message"; has "$w/out" "--matchbox branch --matchbox-branch develop" "$kind: names the way out"
	[[ ! -e "$r/.cache/dev.env" ]] || fail "$kind: a MatchBox that cannot compile bxos was recorded"
	lacks "$log" "cargo" "$kind: never switches to a branch build by itself"
	# a snapshot-like MatchBox with bif-tui but without class sharing must be refused too (the real trap: it starts compiling and eats 50 GB)
	fresh; with_mvm=1; extra_env=(HOME="$tmp/home" BXOS_BIN_DIR="$tmp/home/.local/bin" FAKE_SHARE=0); run setup-local.sh --matchbox "$kind" --no-build; extra_env=(HOME="$tmp/home" BXOS_BIN_DIR="$tmp/home/.local/bin")
	[[ $rc == 1 ]] || fail "$kind without class sharing: exit $rc: $(cat "$w/out")"
	has "$w/out" "cannot compile BxOS efficiently" "$kind: the class-sharing message"; has "$w/out" "e7812e6" "$kind: names the fix"
	[[ ! -e "$r/.cache/dev.env" ]] || fail "$kind: a MatchBox that cannot compile bxos was recorded"
done
fresh; with_mvm=0; run setup-local.sh --matchbox stable --no-build
[[ $rc == 4 ]] || fail "no mvm: exit $rc"; has "$w/out" "mvm is not installed" "no mvm: the install hint"

# ---- --matchbox branch: the default repo and branch, a clone of its own, cargo with bif-tui ----
fresh; run setup-local.sh --matchbox branch --no-build
[[ $rc == 0 ]] || fail "branch: exit $rc: $(cat "$w/out")"
d="$(mbdir ortus-boxlang-matchbox-develop)"
has "$log" "git clone --quiet --depth 1 --branch develop $manifest_repo $d" "the default is the develop branch of the manifest repo"
has "$log" "cargo build --features bif-tui (in $d)" "debug build"
lacks "$log" "--release" "debug by default"; lacks "$log" "mvm" "no mvm for a branch"
[[ ! -e "$w/matchbox" ]] || fail "../matchbox must not be touched"
[[ "$(cat "$r/.cache/dev.env")" == "# written by scripts/setup-local.sh (branch)
MATCHBOX=$d/target/debug/matchbox
MATCHBOX_REPO=$manifest_repo
MATCHBOX_REF=develop
MATCHBOX_COMMIT=abc1234" ]] || fail "branch dev.env: $(cat "$r/.cache/dev.env")"
fresh; run setup-local.sh --matchbox branch --release --no-build
has "$log" "cargo build --release --features bif-tui (in $(mbdir ortus-boxlang-matchbox-develop))" "--release"
has "$r/.cache/dev.env" "MATCHBOX=$(mbdir ortus-boxlang-matchbox-develop)/target/release/matchbox" "--release path in dev.env"
# a branch that cannot compile bxos (a build without bif-tui) is refused the same way
fresh; extra_env=(HOME="$tmp/home" BXOS_BIN_DIR="$tmp/home/.local/bin" FAKE_TUI=0); run setup-local.sh --matchbox branch --no-build; extra_env=(HOME="$tmp/home" BXOS_BIN_DIR="$tmp/home/.local/bin")
[[ $rc == 1 ]] || fail "branch without the terminal UI: exit $rc"; has "$w/out" "cannot compile BxOS" "branch: the capability message"; [[ ! -e "$r/.cache/dev.env" ]] || fail "branch: recorded"
fresh; extra_env=(HOME="$tmp/home" BXOS_BIN_DIR="$tmp/home/.local/bin" FAKE_SHARE=0); run setup-local.sh --matchbox branch --no-build; extra_env=(HOME="$tmp/home" BXOS_BIN_DIR="$tmp/home/.local/bin")
[[ $rc == 1 ]] || fail "branch without class sharing: exit $rc"; has "$w/out" "cannot compile BxOS efficiently" "branch: the class-sharing message"; [[ ! -e "$r/.cache/dev.env" ]] || fail "branch: recorded"

# no terminal and no option: the branch build, said out loud
fresh; run setup-local.sh --no-build
[[ $rc == 0 ]] || fail "no option, no tty: exit $rc: $(cat "$w/out")"
has "$w/out" "No terminal to ask on: using the branch build (--matchbox branch, develop of $manifest_repo)" "the default is announced"
has "$log" "--branch develop $manifest_repo $(mbdir ortus-boxlang-matchbox-develop)" "no option, no tty builds bxos"
lacks "$log" "mvm" "no option, no tty does not touch mvm"

# the removed choices say what to use now
for old in edge source; do
	fresh; run setup-local.sh --matchbox $old --no-build
	[[ $rc == 2 ]] || fail "--matchbox $old: exit $rc"; has "$w/out" "was removed: use --matchbox branch" "--matchbox $old"; [[ ! -s "$log" ]] || fail "--matchbox $old ran something"
done
fresh; run setup-local.sh --matchbox nonsense --no-build; [[ $rc == 2 ]] || fail "unknown choice: $rc"; has "$w/out" "stable, snapshot or branch" "unknown choice"
for kind in stable snapshot; do
	fresh; with_mvm=1; run setup-local.sh --matchbox $kind --matchbox-branch develop --no-build
	[[ $rc == 2 ]] || fail "$kind + branch: exit $rc"; [[ ! -s "$log" ]] || fail "$kind + branch ran something"
	fresh; with_mvm=1; run setup-local.sh --matchbox $kind --matchbox-repo someone/fork --no-build; [[ $rc == 2 ]] || fail "$kind + repo: exit $rc"
done
with_mvm=0

# ---- --matchbox-branch, --matchbox-repo, env vars (they imply the branch choice) ----
fresh; run setup-local.sh --matchbox-branch develop --no-build
[[ $rc == 0 ]] || fail "branch: exit $rc: $(cat "$w/out")"
d="$(mbdir ortus-boxlang-matchbox-develop)"
has "$log" "git clone --quiet --depth 1 --branch develop $manifest_repo $d" "shallow clone into the dedicated dir"
has "$log" "cargo build --features bif-tui (in $d)" "debug build of the dedicated clone"
has "$r/.cache/dev.env" "MATCHBOX_REF=develop" "ref recorded"
fresh; run setup-local.sh --matchbox-branch=develop --release --no-build
has "$log" "cargo build --release --features bif-tui (in $(mbdir ortus-boxlang-matchbox-develop))" "--release for a branch"
fresh; run setup-local.sh --matchbox branch --matchbox-branch feature/x+y@2 --no-build
has "$log" "--branch feature/x+y@2 $manifest_repo $(mbdir ortus-boxlang-matchbox-feature-x-y-2)" "slashes become dashes in the dir name"
fresh; run setup-local.sh --matchbox-repo someone/matchbox-fork --matchbox-branch topic --no-build
d="$(mbdir someone-matchbox-fork-topic)"
has "$log" "--branch topic https://github.com/someone/matchbox-fork $d" "owner/name is a GitHub repo"
has "$r/.cache/dev.env" "MATCHBOX_REPO=https://github.com/someone/matchbox-fork" "repo recorded"
fresh; run setup-local.sh --matchbox-repo=https://github.com/someone/matchbox-fork.git --matchbox-branch topic --no-build
has "$log" "--branch topic https://github.com/someone/matchbox-fork.git $(mbdir someone-matchbox-fork-topic)" "a full URL is kept, .git is not in the dir name"
fresh; run setup-local.sh --matchbox-repo https://git.example.org/team/mb --no-build
has "$log" "--branch develop https://git.example.org/team/mb $(mbdir git.example.org-team-mb-develop)" "repo alone: another host, manifest ref"
env_run() { set +e; env -u BXOS_CONFIG_HOME -u BXOS_STATE_HOME -u BXOS_DATA_HOME -u BXOS_CACHE_HOME XDG_CONFIG_HOME="$tmp/home/.config" XDG_STATE_HOME="$tmp/home/.local/state" XDG_CACHE_HOME="$tmp/home/.cache" XDG_DATA_HOME="$tmp/home/.local/share" PATH="$tmp/bin:$base_path" FAKE_LOG="$log" MB_VERSION="$manifest_version" FAKE_MB_TEMPLATE="$tmp/mb-template" HOME="$tmp/home" BXOS_BIN_DIR="$tmp/home/.local/bin" "$@" bash "$r/scripts/setup-local.sh" --no-build </dev/null > "$w/out" 2>&1; rc=$?; set -e; }
fresh; env_run BXOS_MATCHBOX_BRANCH=develop BXOS_MATCHBOX_REPO=someone/fork
has "$log" "--branch develop https://github.com/someone/fork $(mbdir someone-fork-develop)" "env vars"
fresh; env_run BXOS_MATCHBOX_BRANCH=develop
has "$log" "--branch develop $manifest_repo $(mbdir ortus-boxlang-matchbox-develop)" "env branch alone"
fresh
set +e; env PATH="$tmp/bin:$base_path" FAKE_LOG="$log" MB_VERSION="$manifest_version" FAKE_MB_TEMPLATE="$tmp/mb-template" HOME="$tmp/home" BXOS_MATCHBOX_BRANCH=develop bash "$r/scripts/setup-local.sh" --matchbox-branch other --no-build </dev/null > "$w/out" 2>&1; rc=$?; set -e
has "$log" "--branch other " "flag wins over the env var"; lacks "$log" "--branch develop" "env var overridden"
# a second run refreshes the dedicated clone with a fetch, no second clone
fresh; run setup-local.sh --matchbox-branch develop --no-build; : > "$log"; run setup-local.sh --matchbox-branch develop --no-build
d="$(mbdir ortus-boxlang-matchbox-develop)"
lacks "$log" "git clone" "no second clone"
has "$log" "git -C $d remote set-url origin $manifest_repo" "origin refreshed"
has "$log" "git -C $d fetch --quiet --depth 1 origin develop" "refresh is a shallow fetch"
has "$log" "git -C $d checkout --quiet --force --detach FETCH_HEAD" "refresh checks out FETCH_HEAD"
# a full commit id is fetched by itself
fresh; run setup-local.sh --matchbox-branch "$sha" --no-build
d="$(mbdir ortus-boxlang-matchbox-$sha)"
has "$log" "git init --quiet $d" "commit: init"; has "$log" "git -C $d remote add origin $manifest_repo" "commit: remote"
has "$log" "git -C $d fetch --quiet --depth 1 origin $sha" "commit: fetch of that sha"; lacks "$log" "git clone" "commit: no clone"
has "$r/.cache/dev.env" "MATCHBOX_REF=$sha" "commit recorded as ref"
# a dedicated dir that is not a clone is refused, not reused
fresh; mkdir -p "$(mbdir ortus-boxlang-matchbox-develop)"; run setup-local.sh --matchbox-branch develop --no-build
[[ $rc == 4 ]] || fail "dir that is not a clone: exit $rc"; has "$w/out" "is not a git clone" "dir that is not a clone"

# ---- bad values are refused before anything runs ----
bad() { # FLAG VALUE
	fresh; run setup-local.sh "$1" "$2" --no-build
	[[ $rc == 2 ]] || fail "$1 '$2': exit $rc, expected 2: $(cat "$w/out")"
	has "$w/out" "invalid MatchBox" "$1 '$2' message"
	[[ ! -s "$log" ]] || fail "$1 '$2' ran something: $(cat "$log")"
	[[ ! -e "$r/.cache" ]] || fail "$1 '$2' wrote .cache"
}
for v in "a b" "a;b" 'a$(id)' '$(id)' "a\`id\`" "-x" "--upload-pack=x" "" "a|b" "a&b" "a>b" "a'b" 'a"b' "a*" "a..b" "a/" "$(printf 'a\nb')" "a:b" "a\\b"; do bad --matchbox-branch "$v"; done
for v in "a b" "x;y/z" 'o/$(id)' "-owner/name" "" "name" "http://github.com/a/b" "https://host/a b" "https://host/a;b" "../x/y" "a/b/c" "git@github.com:a/b" "file:///etc"; do bad --matchbox-repo "$v"; done
fresh; set +e; env PATH="$tmp/bin:$base_path" FAKE_LOG="$log" BXOS_MATCHBOX_BRANCH='x;y' bash "$r/scripts/setup-local.sh" --no-build </dev/null > "$w/out" 2>&1; rc=$?; set -e
[[ $rc == 2 ]] || fail "bad env branch: exit $rc"; has "$w/out" "BXOS_MATCHBOX_BRANCH" "the message names the env var"; [[ ! -s "$log" ]] || fail "bad env branch ran something"
fresh; run setup-local.sh --matchbox-branch; [[ $rc == 2 ]] || fail "--matchbox-branch without a value: $rc"
[[ ! -e "$tmp/pwned" ]] || fail "injection"

# ---- the interactive menu (a real terminal through a pty) ----
if command -v python3 >/dev/null; then
	pty() { # ANSWERS... ; runs setup-local.sh --no-build on a pty and feeds the answers
		env HOME="$tmp/home" PATH="$tmp/bin:$tmp/mvmbin:$base_path" FAKE_LOG="$log" MB_VERSION="$manifest_version" FAKE_MB_TEMPLATE="$tmp/mb-template" python3 -I - "$r/scripts/setup-local.sh" "$@" > "$w/out" 2>&1 <<'PY' || true
import os, pty, sys, time
script, answers = sys.argv[1], sys.argv[2:]
pid, fd = pty.fork()
if pid == 0:
    os.execvp("bash", ["bash", script, "--no-build"])
out = b""
for a in answers:
    time.sleep(0.4)
    os.write(fd, (a + "\n").encode())
while True:
    try:
        d = os.read(fd, 4096)
    except OSError:
        break
    if not d:
        break
    out += d
os.waitpid(pid, 0)
sys.stdout.write(out.decode(errors="replace"))
PY
	}
	fresh; pty 1
	has "$w/out" "1) stable" "the menu lists stable"; has "$w/out" "2) snapshot" "the menu lists snapshot"; has "$w/out" "3) branch" "the menu lists branch"
	lacks "$w/out" "4)" "the menu has three choices"
	has "$log" "mvm install latest" "choice 1 installs the stable MatchBox"; has "$log" "mvm use latest" "choice 1 activates it"; lacks "$log" "snapshot" "choice 1 is not the snapshot"
	fresh; pty 2
	has "$log" "mvm install snapshot" "choice 2 installs the snapshot"; has "$log" "mvm use snapshot" "choice 2 activates it"
	fresh; pty 3 someone/fork 'x;y' feature/q
	has "$w/out" "Not a valid ref" "an invalid branch is asked again"
	has "$log" "--branch feature/q https://github.com/someone/fork $(mbdir someone-fork-feature-q)" "choice 3 asks for repo and branch"
	fresh; pty 3 "" ""
	has "$log" "--branch develop $manifest_repo $(mbdir ortus-boxlang-matchbox-develop)" "choice 3 defaults to ortus-boxlang/matchbox and bxos"
	fresh; pty 9 7 1
	has "$w/out" "Choose 1, 2 or 3" "an unknown choice is asked again"; has "$log" "mvm install latest" "the menu goes on after a wrong answer"
	fresh; pty 1; lacks "$w/out" "No terminal to ask on" "a terminal gets the menu, not the default"
else
	echo "skip: interactive menu (no python3)"
fi

# get-matchbox.sh: default behaviour first
published() { printf '#!/usr/bin/env bash\necho "matchbox version %s"\n' "$1" > "$w/published"; chmod +x "$w/published"; }
fresh; published "$manifest_version"
extra_env=(HOME="$tmp/home" BXOS_BIN_DIR="$tmp/home/.local/bin" FAKE_PUBLISHED="$w/published"); run get-matchbox.sh "$w/out-mb"; extra_env=(HOME="$tmp/home" BXOS_BIN_DIR="$tmp/home/.local/bin")
[[ $rc == 0 ]] || fail "get-matchbox default: $rc: $(cat "$w/out")"
lacks "$log" "cargo" "the default path takes the official snapshot build"
has "$w/out-mb.info" "version=$manifest_version" "default .info"
lacks "$w/out-mb.info" "repo=" "the default .info has no repo line"
fresh; run get-matchbox.sh "$w/out-mb" --from-source
[[ $rc == 0 ]] || fail "get-matchbox --from-source: $rc: $(cat "$w/out")"
has "$log" "git clone --quiet --depth 1 --branch develop $manifest_repo" "--from-source clones the manifest branch"
has "$log" "cargo build --release --locked --features bif-tui" "--from-source keeps --locked"
# the check is not weakened: a published build with another version is refused, and so is a source build of it
fresh; published 0.99.0
extra_env=(HOME="$tmp/home" BXOS_BIN_DIR="$tmp/home/.local/bin" FAKE_PUBLISHED="$w/published" FAKE_MB_VERSION=0.99.0); run get-matchbox.sh "$w/out-mb"; extra_env=(HOME="$tmp/home" BXOS_BIN_DIR="$tmp/home/.local/bin")
[[ $rc != 0 ]] || fail "a wrong published version was accepted"; has "$w/out" "box.json wants $manifest_version" "published version mismatch is an error"
[[ ! -e "$w/out-mb" ]] || fail "a refused MatchBox was installed"
fresh; extra_env=(HOME="$tmp/home" BXOS_BIN_DIR="$tmp/home/.local/bin" FAKE_MB_VERSION=0.99.0); run get-matchbox.sh "$w/out-mb" --from-source; extra_env=(HOME="$tmp/home" BXOS_BIN_DIR="$tmp/home/.local/bin")
[[ $rc != 0 ]] || fail "a wrong source build was accepted by default"
# the same --ref/--repo as box.json is the default path
fresh; run get-matchbox.sh "$w/out-mb" --ref develop --repo ortus-boxlang/matchbox --from-source
has "$log" "cargo build --release --locked" "the manifest ref and repo keep the default path"

# --ref / --repo: built from source, a version difference is a warning
fresh; extra_env=(HOME="$tmp/home" BXOS_BIN_DIR="$tmp/home/.local/bin" FAKE_MB_VERSION=0.99.0); run get-matchbox.sh "$w/out-mb" --ref master; extra_env=(HOME="$tmp/home" BXOS_BIN_DIR="$tmp/home/.local/bin")
[[ $rc == 0 ]] || fail "get-matchbox --ref: $rc: $(cat "$w/out")"
has "$log" "git clone --quiet --depth 1 --branch master $manifest_repo" "--ref clones that ref"
has "$log" "cargo build --release --features bif-tui" "--ref builds in release mode"
lacks "$log" "--locked" "--ref does not insist on the lock file"
lacks "$log" "matchbox-linux-x64" "--ref never downloads the published build"
has "$w/out" "warning:" "--ref version mismatch warns"; has "$w/out" "$manifest_version" "--ref warning names box.json's version"
[[ -x "$w/out-mb" ]] || fail "--ref left no executable"
has "$w/out-mb.info" "ref=master" ".info ref"; has "$w/out-mb.info" "repo=$manifest_repo" ".info repo"; has "$w/out-mb.info" "commit=abc1234" ".info commit"
fresh; run get-matchbox.sh "$w/out-mb" --repo=someone/fork --ref=topic
has "$log" "--branch topic https://github.com/someone/fork" "--repo shorthand and the = forms"
lacks "$w/out" "warning:" "no warning when the version matches"
fresh; run get-matchbox.sh "$w/out-mb" --repo someone/fork     # repo alone: the manifest branch of the fork
has "$log" "--branch develop https://github.com/someone/fork" "--repo alone keeps the manifest ref"
fresh; run get-matchbox.sh "$w/out-mb" --ref "$sha"
has "$log" "fetch --quiet --depth 1 origin $sha" "--ref with a full commit id fetches it"
for v in "a b" "a;b" 'a$(id)' "-x" ""; do
	fresh; run get-matchbox.sh "$w/out-mb" --ref "$v"
	[[ $rc == 2 ]] || fail "get-matchbox --ref '$v': $rc"; [[ ! -s "$log" ]] || fail "get-matchbox --ref '$v' ran something"
done
for v in "a b" "x;y/z" "-o/n" "" "name"; do
	fresh; run get-matchbox.sh "$w/out-mb" --repo "$v"
	[[ $rc == 2 ]] || fail "get-matchbox --repo '$v': $rc"; [[ ! -s "$log" ]] || fail "get-matchbox --repo '$v' ran something"
done


# dev-build.sh: builds with the MatchBox it is given, but only one that can compile bxos
fresh
printf '#!/usr/bin/env bash\n' | tee "$r/bootstrap/gen-assets.sh" "$r/bootstrap/gen-version.sh" "$r/bootstrap/gen-docs.sh" "$r/tools/gen-commands.sh" "$r/scripts/get-modules.sh" > /dev/null
chmod +x "$r/bootstrap/gen-assets.sh" "$r/bootstrap/gen-version.sh" "$r/bootstrap/gen-docs.sh" "$r/tools/gen-commands.sh" "$r/scripts/get-modules.sh"
mkdir -p "$r/src"; : > "$r/src/Main.bxs"
cat > "$w/mb" <<'MB'
#!/usr/bin/env bash
case "${1:-}" in
	--version) echo "matchbox version 0.99.0"; exit 0 ;;
	*--build*) [[ "${FAKE_SHARE:-1}" == 1 ]] && { echo "Error: Compiler Error: Circular class reference: A -> B -> A" >&2; exit 1; }; echo "thread 'main' has overflowed its stack" >&2; exit 134 ;;
	*probe.bxs) [[ "${FAKE_TUI:-1}" == 1 ]] && { echo bxos-tui-ok; exit 0; }; echo "Native class 'tui.TUI' not found" >&2; exit 1 ;;
esac
while (( $# )); do [[ "$1" == --output ]] && { echo built > "$2"; }; shift; done
MB
chmod +x "$w/mb"
extra_env=(HOME="$tmp/home" BXOS_BIN_DIR="$tmp/home/.local/bin" MATCHBOX="$w/mb"); run dev-build.sh; extra_env=(HOME="$tmp/home" BXOS_BIN_DIR="$tmp/home/.local/bin")
[[ $rc == 0 && -f "$r/dist/bxos" ]] || fail "dev-build with a capable MatchBox (any version is fine): $rc: $(cat "$w/out")"
rm -f "$r/dist/bxos"
extra_env=(HOME="$tmp/home" BXOS_BIN_DIR="$tmp/home/.local/bin" MATCHBOX="$w/mb" FAKE_TUI=0); run dev-build.sh; extra_env=(HOME="$tmp/home" BXOS_BIN_DIR="$tmp/home/.local/bin")
[[ $rc == 1 ]] || fail "dev-build with a MatchBox without the terminal UI: exit $rc"
has "$w/out" "cannot compile BxOS" "dev-build: the capability message"; has "$w/out" "0.99.0" "dev-build names the MatchBox version"; [[ ! -e "$r/dist/bxos" ]] || fail "dev-build built with a MatchBox that cannot compile bxos"
rm -f "$r/dist/bxos"
extra_env=(HOME="$tmp/home" BXOS_BIN_DIR="$tmp/home/.local/bin" MATCHBOX="$w/mb" FAKE_SHARE=0); run dev-build.sh; extra_env=(HOME="$tmp/home" BXOS_BIN_DIR="$tmp/home/.local/bin")
[[ $rc == 1 ]] || fail "dev-build with a MatchBox without class sharing: exit $rc"
has "$w/out" "cannot compile BxOS efficiently" "dev-build: the class-sharing message"; [[ ! -e "$r/dist/bxos" ]] || fail "dev-build built with a MatchBox that cannot compile bxos"

# ---- after a successful build: provision this machine with the same stages as bootstrap/install.sh ----
fresh; run setup-local.sh --matchbox branch
[[ $rc == 0 ]] || fail "build + machine setup: exit $rc: $(cat "$w/out")"
d="$(mbdir ortus-boxlang-matchbox-develop)"
has "$log" "installer packages --yes [mb=none]" "setup: packages"
has "$log" "installer toolchains --yes [mb=$d/target/debug/matchbox]" "setup: toolchains use the MatchBox just built"
has "$log" "installer binary --yes --force --binary $r/dist/bxos [mb=none]" "setup: installs the binary just built"
has "$log" "installer core --yes [mb=none]" "setup: core apps"
has "$w/out" "== the bxos binary from dist/bxos ==" "setup: stage names are shown"
p="$(grep -n '^installer packages ' "$log" | cut -d: -f1)"; t="$(grep -n '^installer toolchains ' "$log" | cut -d: -f1)"
b="$(grep -n '^installer binary ' "$log" | cut -d: -f1)"; c="$(grep -n '^installer core ' "$log" | cut -d: -f1)"
[[ -n "$p" && -n "$t" && -n "$b" && -n "$c" && $p -lt $t && $t -lt $b && $b -lt $c ]] || fail "setup: stages ran out of order ($p $t $b $c)"
# no terminal: the wizard is left to the user, like the installer without --yes
lacks "$log" "installer wizard" "setup: no wizard call without a terminal"
has "$w/out" "No terminal for the setup wizard. Run: bxos init" "setup: wizard hint"

fresh; run setup-local.sh --matchbox branch --defaults
[[ $rc == 0 ]] || fail "setup with --defaults: exit $rc: $(cat "$w/out")"
has "$log" "fakebin init --defaults --yes" "--defaults runs the wizard against the installed binary"
[[ -x "$tmp/home/.local/bin/bxos" ]] || fail "--defaults: the binary stage did not install bxos"
fresh; run setup-local.sh --matchbox branch --defaults --no-wizard
[[ $rc == 0 ]] || fail "--no-wizard: exit $rc"
lacks "$log" "fakebin init" "--no-wizard: the wizard did not run"

fresh; run setup-local.sh --matchbox branch --no-setup
[[ $rc == 0 ]] || fail "--no-setup: exit $rc: $(cat "$w/out")"
lacks "$log" "installer " "--no-setup: no installer stage ran"
has "$w/out" "Machine setup skipped (--no-setup)" "--no-setup: says so"

# --local: wipe config, Noctalia's live state and caches, and the stale plates/icon marker; install only the binary; refresh
# the assets; re-run the wizard; restart the desktop. No packages, toolchains, PATH or core apps.
fresh
mkdir -p "$tmp/home/.config/noctalia" "$tmp/home/.config/bxos" \
									"$tmp/home/.local/state/noctalia" "$tmp/home/.cache/noctalia" \
									"$tmp/home/.local/share/bxos/plates" "$tmp/home/.local/share/icons/BxOS" \
									"$tmp/home/.local/share/icons/hicolor/scalable/apps"
touch "$tmp/home/.config/noctalia/config.toml" "$tmp/home/.config/bxos/appearance.json" \
						"$tmp/home/.local/state/noctalia/settings.toml" "$tmp/home/.cache/noctalia/thumb.webp" \
						"$tmp/home/.local/share/bxos/plates/bxos-boxy.svg" "$tmp/home/.local/share/icons/BxOS/.bxos-icons" \
						"$tmp/home/.local/share/icons/hicolor/scalable/apps/bxos.svg"
extra_env=(HOME="$tmp/home" BXOS_BIN_DIR="$tmp/home/.local/bin" HYPRLAND_INSTANCE_SIGNATURE=x FAKE_NOCTALIA=1)
run setup-local.sh --matchbox branch --local
extra_env=(HOME="$tmp/home" BXOS_BIN_DIR="$tmp/home/.local/bin")
[[ $rc == 0 ]] || fail "--local: exit $rc: $(cat "$w/out")"
has "$log" "installer binary --yes --force --binary $r/dist/bxos [mb=none]" "--local: installs the binary just built"
lacks "$log" "installer packages" "--local: no packages"; lacks "$log" "installer toolchains" "--local: no toolchains"
lacks "$log" "installer path" "--local: no PATH stage"; lacks "$log" "installer core" "--local: no core apps"
has "$log" "fakebin assets install --yes" "--local: deploys the assets"
has "$log" "fakebin config apply noctalia --force --yes" "--local: applies the bar config"
has "$log" "fakebin init --defaults --yes" "--local: re-runs the wizard"
has "$log" "uwsm stop" "--local: restarts the desktop"
has "$log" "noctalia msg config-reload" "--local: reloads Noctalia"
[[ -x "$tmp/home/.local/bin/bxos" ]] || fail "--local: the binary stage did not install bxos"
has "$w/out" "== local install: the bxos binary from dist/bxos ==" "--local: names the stage"
for p in .config/noctalia .config/bxos .local/state/noctalia .cache/noctalia .local/share/bxos/plates; do
	[[ ! -e "$tmp/home/$p" ]] || fail "--local: $p was not cleared"
done
[[ ! -e "$tmp/home/.local/share/icons/BxOS/.bxos-icons" ]] || fail "--local: the icon-theme marker was not cleared"
[[ ! -e "$tmp/home/.local/share/icons/hicolor/scalable/apps/bxos.svg" ]] || fail "--local: the app icon was not cleared"
# without a running desktop the restart is skipped, not an error
fresh; run setup-local.sh --matchbox branch --local
[[ $rc == 0 ]] || fail "--local without a desktop: exit $rc: $(cat "$w/out")"
lacks "$log" "uwsm stop" "--local: no desktop restart"; lacks "$log" "noctalia msg config-reload" "--local: no Noctalia here"
has "$w/out" "Desktop is not running here; changes apply at your next login." "--local: says reloads were skipped"
# --no-setup wins over --local: no machine changes at all
fresh; run setup-local.sh --matchbox branch --local --no-setup
[[ $rc == 0 ]] || fail "--local --no-setup: exit $rc: $(cat "$w/out")"
lacks "$log" "installer " "--local --no-setup: no installer stage ran"
# a failed binary stage falls back to copying the built binary, then the rest of the local install runs
fresh; extra_env=(HOME="$tmp/home" BXOS_BIN_DIR="$tmp/home/.local/bin" HYPRLAND_INSTANCE_SIGNATURE=x FAKE_NOCTALIA=1 FAKE_INSTALLER_FAIL=binary); run setup-local.sh --matchbox branch --local; extra_env=(HOME="$tmp/home" BXOS_BIN_DIR="$tmp/home/.local/bin")
[[ $rc == 0 ]] || fail "--local: the binary fallback should still succeed: exit $rc: $(cat "$w/out")"
[[ -x "$tmp/home/.local/bin/bxos" ]] || fail "--local: the fallback did not install the binary"
has "$log" "uwsm stop" "--local: the fallback still restarts the desktop"
# when the binary cannot be installed at all, nothing else is wiped or restarted
fresh; touch "$tmp/home/not-a-directory"; extra_env=(HOME="$tmp/home" BXOS_BIN_DIR="$tmp/home/not-a-directory" HYPRLAND_INSTANCE_SIGNATURE=x FAKE_NOCTALIA=1 FAKE_INSTALLER_FAIL=binary); run setup-local.sh --matchbox branch --local; extra_env=(HOME="$tmp/home" BXOS_BIN_DIR="$tmp/home/.local/bin")
[[ $rc != 0 ]] || fail "--local: an uninstallable binary must fail setup-local"
lacks "$log" "uwsm stop" "--local: no restart when the binary could not be installed"
lacks "$log" "fakebin assets install" "--local: no assets stage when the binary could not be installed"

fresh; extra_env=(HOME="$tmp/home" BXOS_BIN_DIR="$tmp/home/.local/bin" FAKE_INSTALLER_FAIL=core); run setup-local.sh --matchbox branch; extra_env=(HOME="$tmp/home" BXOS_BIN_DIR="$tmp/home/.local/bin")
[[ $rc != 0 ]] || fail "a failed installer stage must fail setup-local"
has "$w/out" "Machine setup failed at the core apps" "setup: failure names the stage"
has "$w/out" "dist/bxos is still ready" "setup: failure keeps the build"
lacks "$log" "fakebin init" "setup: failure stops before the wizard"

# ---- the summary at the end: which MatchBox, how to switch, how to test the installer with it ----
fresh; run setup-local.sh --matchbox-branch develop --no-build
d="$(mbdir ortus-boxlang-matchbox-develop)"
has "$w/out" "MatchBox in use: repo $manifest_repo, ref develop, commit abc1234, path $d/target/debug/matchbox" "summary names repo, ref, commit and path"
has "$w/out" "--matchbox branch --matchbox-branch develop" "summary says how to switch"
has "$w/out" "BXOS_MATCHBOX_FILE=$d/target/debug/matchbox bash bootstrap/install.sh toolchains --yes" "summary gives the installer command"
mb_path="$d/target/debug/matchbox"
[[ -f "$mb_path" && -x "$mb_path" && ! -L "$mb_path" ]] || fail "the built MatchBox must be an executable regular file (what install.sh requires of BXOS_MATCHBOX_FILE)"
"$mb_path" --version >/dev/null || fail "the built MatchBox must run"
fresh; run setup-local.sh --matchbox-repo someone/fork --matchbox-branch topic --no-build
has "$w/out" "MatchBox in use: repo https://github.com/someone/fork, ref topic" "summary for a fork"

export FAKE_LOG=/dev/null

echo "setup-local tests passed"
