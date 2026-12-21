#!/usr/bin/env bash
set -euo pipefail

# Tool versions, installer URLs and the Java package live in box.json at the repository root (loaded below).
# BoxLang follows the latest stable release (owner decision 2026-11-09); BXOS_BOXLANG_VERSION=x.y.z pins it.
# MatchBox comes from mvm: the stable release by default (`mvm install latest`), the snapshot build with --snapshot
# (BXOS_MATCHBOX_CHANNEL=snapshot), or a branch built here with cargo (--matchbox-branch REF, see "MatchBox" below). Neither stable nor
# snapshot contains all the BxOS changes (the snapshot has bif-tui now, but not the class-file sharing fix), so they cannot compile bxos
# well enough: the binary stage probes the MatchBox it would use (mb_can_compile_bxos: bif-tui + class sharing).
# BXOS_MVM_VERSION=x.y.z asks the MVM installer for a specific release.
# Free disk space in $HOME. A single stage needs MIN_FREE_GB; the whole install needs FULL_FREE_GB, checked up front so a machine that
# passes stage 1 cannot run out of space in stage 2. Derived from a real Arch run (2026-11-16): the image had 6 GB free and Rust alone
# took about 2.5 GB (4 GB left); packages about 1.3 GB (pacman reported 1334 MiB installed), the MatchBox branch build (cargo release
# target dir) about 3 GB, Java, mvm, BoxLang and the bxos binary about 0.5 GB: about 7.3 GB, plus 0.7 GB headroom = 8 GB.
MIN_FREE_GB=5
FULL_FREE_GB=8
BOXLANG_LATEST_URL="https://downloads.ortussolutions.com/ortussolutions/boxlang/version-latest.properties"

usage() {
	cat >&2 <<'USAGE'
Usage: install.sh [--yes] [--dry-run] [--snapshot | --matchbox-branch REF [--matchbox-repo OWNER/NAME]]
                                          install everything: packages, toolchains, the bxos binary, PATH in your shell files, the core apps
       install.sh check                   read-only report of what is installed
       install.sh packages|toolchains|binary|path|core|bundle --yes [--binary PATH --force]   re-run one stage
                                          (toolchains also takes --snapshot, --matchbox-branch REF and --matchbox-repo OWNER/NAME)
       MatchBox: stable by default; --snapshot = the mvm snapshot build; --matchbox-branch REF = built from that branch (default repo
       ortus-boxlang/matchbox). --matchbox-from-source is the same as --matchbox-branch develop.
       install.sh wizard                  the setup wizard (bxos init); the full install ends with it at a terminal
USAGE
	exit 2
}
# Public words: no word = the whole install. Stage words re-run one stage. Internally the stages keep their old mode names.
mode=full; yes=0; dry=0; force=0; binary_arg=""; mb_branch_arg=""; mb_branch_set=0; mb_source=0; mb_snapshot=0; mb_repo_arg=""; mb_repo_set=0
# The MatchBox branch to install (default: the manifest's toolchain.matchbox.ref). Only [A-Za-z0-9._/@+-], no leading dash, no "..", no
# leading or trailing slash: it ends up in a git argument and in an API path, never in a shell string.
valid_ref() { [[ "$1" =~ ^[A-Za-z0-9._/@+-]+$ && "$1" != -* && "$1" != *..* && "$1" != /* && "$1" != */ ]]; }
valid_repo() { [[ "$1" =~ ^[A-Za-z0-9._-]+/[A-Za-z0-9._-]+$ && "$1" != -* && "$1" != *..* && "$1" != */-* ]]; }   # OWNER/NAME on GitHub
case "${1:-}" in
	check) mode=--check; shift ;;
	packages) mode=--install; shift ;;
	toolchains) mode=--install-toolchains; shift ;;
	binary) mode=--install-binary; shift ;;
	bundle) mode=--bundle; shift ;;
	core) mode=--core; shift ;;
	path) mode=--path; shift ;;
	wizard) mode=--wizard; shift ;;
esac
case "$mode" in
	--check|--wizard) [[ $# -eq 0 ]] || usage ;;
	full|--install-toolchains)
		while [[ $# -gt 0 ]]; do
			case "$1" in
				--yes) yes=1 ;;
				--dry-run) [[ "$mode" == full ]] || usage; dry=1 ;;
				--matchbox-branch) [[ $# -ge 2 ]] || usage; mb_branch_arg="$2"; mb_branch_set=1; shift ;;
				--matchbox-repo) [[ $# -ge 2 ]] || usage; mb_repo_arg="$2"; mb_repo_set=1; shift ;;
				--matchbox-from-source) mb_source=1 ;;
				--snapshot) mb_snapshot=1 ;;
				*) usage ;;
			esac
			shift
		done
		[[ "$mode" == full || $yes -eq 1 ]] || usage ;;
	--install|--core|--path|--bundle)
		[[ $# -eq 1 && "$1" == --yes ]] || usage; yes=1 ;;
	--install-binary)
		while [[ $# -gt 0 ]]; do
			case "$1" in
				--yes) yes=1; shift ;;
				--force) force=1; shift ;;
				--binary) [[ $# -ge 2 ]] || usage; binary_arg="$2"; shift 2 ;;
				*) usage ;;
			esac
		done
		[[ $yes -eq 1 ]] || usage ;;
esac

# ---- which MatchBox: stable (the default), snapshot (--snapshot), or a branch built here (--matchbox-branch REF) ----
# Flags beat the environment (BXOS_MATCHBOX_CHANNEL=snapshot, BXOS_MATCHBOX_BRANCH, BXOS_MATCHBOX_REPO). --matchbox-from-source is the
# old spelling of "the manifest's branch" and means --matchbox-branch develop when no branch is given.
bad_option() { echo "$1" >&2; exit 2; }
env_channel="${BXOS_MATCHBOX_CHANNEL:-}"
[[ -z "$env_channel" || "$env_channel" == stable || "$env_channel" == snapshot ]] || bad_option "Invalid BXOS_MATCHBOX_CHANNEL: '$env_channel' (stable or snapshot; a branch is --matchbox-branch REF)"
MB_BRANCH_REQ="${mb_branch_arg:-}"; (( mb_branch_set )) || MB_BRANCH_REQ="${BXOS_MATCHBOX_BRANCH:-}"
MB_REPO_REQ="${mb_repo_arg:-}"; (( mb_repo_set )) || MB_REPO_REQ="${BXOS_MATCHBOX_REPO:-}"
(( ! mb_snapshot || ( ! mb_branch_set && ! mb_source ) )) || bad_option "--snapshot and --matchbox-branch cannot be combined: pick one MatchBox"
if (( mb_snapshot )); then MB_CHANNEL=snapshot
elif (( mb_branch_set || mb_source )) || [[ -n "$MB_BRANCH_REQ" ]]; then MB_CHANNEL=branch
else MB_CHANNEL="${env_channel:-stable}"; fi
[[ "$env_channel" != snapshot || -z "${BXOS_MATCHBOX_BRANCH:-}" || $mb_snapshot -eq 1 || $mb_branch_set -eq 1 || $mb_source -eq 1 ]] || bad_option "BXOS_MATCHBOX_CHANNEL=snapshot and a MatchBox branch cannot be combined: pick one MatchBox"
if (( mb_branch_set )) || { [[ "$MB_CHANNEL" == branch ]] && [[ -n "$MB_BRANCH_REQ" ]]; }; then
	valid_ref "$MB_BRANCH_REQ" || bad_option "Invalid MatchBox branch: '$MB_BRANCH_REQ' (letters, digits and . _ / @ + - only; no leading dash, no ..)"
fi
if (( mb_repo_set )) && [[ "$MB_CHANNEL" != branch ]]; then bad_option "--matchbox-repo needs --matchbox-branch REF"; fi
if [[ "$MB_CHANNEL" == branch ]] && { (( mb_repo_set )) || [[ -n "$MB_REPO_REQ" ]]; }; then
	valid_repo "$MB_REPO_REQ" || bad_option "Invalid MatchBox repository: '$MB_REPO_REQ' (OWNER/NAME: letters, digits and . _ - only)"
fi
# ---- the distribution: arch (CachyOS, Arch), suse (Tumbleweed, Slowroll), debian (13) or ubuntu (26.04), each with its package manager ----
os_id() { ( . "${BXOS_OS_RELEASE:-/etc/os-release}" 2>/dev/null; echo "${ID:-unknown}|${ID_LIKE:-}|${VERSION_ID:-}" ) || echo "unknown||"; }
os_family() {  # ID ID_LIKE -> arch|suse|debian|ubuntu|""
	local id="$1" like=" $2 "
	if [[ "$id" == cachyos || "$id" == arch || "$like" == *" arch "* ]]; then echo arch
	elif [[ "$id" == opensuse* || "$like" == *" suse "* || "$like" == *" opensuse "* ]]; then echo suse
	elif [[ "$id" == ubuntu ]]; then echo ubuntu
	elif [[ "$id" == debian ]]; then echo debian
	elif [[ "$like" == *" ubuntu "* ]]; then echo ubuntu
	elif [[ "$like" == *" debian "* ]]; then echo debian
	else echo ""; fi
}
IFS='|' read -r os_name os_like os_version <<<"$(os_id)"
os_fam="$(os_family "$os_name" "$os_like")"
case "$os_fam" in
	arch) pm=pacman ;; suse) pm=zypper ;; debian|ubuntu) pm=apt-get ;;
	*) pm=pacman ;;   # an unknown system: `check` reports it unsupported, the stages refuse it (preflight_common)
esac
command -v "$pm" >/dev/null 2>&1 || {
	if [[ "$pm" == pacman ]]; then echo "BxOS requires Arch Linux/CachyOS (pacman), openSUSE Tumbleweed or Slowroll (zypper), Ubuntu 26.04 or Debian 13 (apt)" >&2
	else echo "BxOS needs $pm on $os_name, and it was not found" >&2; fi
	exit 1
}
# The prerequisites in this distribution's names (the Java package from box.json, named for Arch, is translated in load_manifest).
base_packages() {
	case "$os_fam" in
		suse) echo "git curl unzip rustup gcc make jq" ;;
		debian|ubuntu) echo "git curl unzip rustup build-essential jq" ;;
		*) echo "git curl unzip rustup base-devel jq" ;;
	esac
}
java_package() {  # MAJOR ARCH_PACKAGE
	case "$os_fam" in
		suse) echo "java-$1-openjdk-devel" ;;
		debian|ubuntu) echo "openjdk-$1-jdk" ;;
		*) echo "$2" ;;
	esac
}
pm_has() {  # PACKAGE: installed?
	case "$os_fam" in
		suse) rpm -q --whatprovides "$1" >/dev/null 2>&1 ;;
		debian|ubuntu) [[ "$(dpkg-query -W -f='${db:Status-Abbrev}' "$1" 2>/dev/null)" == ii* ]] ;;
		*) pacman -Qq "$1" >/dev/null 2>&1 ;;
	esac
}
pm_install_line() {  # the command a plan shows
	case "$os_fam" in
		suse) echo "sudo zypper install $*" ;;
		debian|ubuntu) echo "sudo apt-get update && sudo apt-get install $*" ;;
		*) echo "sudo pacman -Syu --needed $*" ;;
	esac
}
pm_install() {  # PACKAGE...: installs them (pacman also upgrades the system, as it always did)
	case "$os_fam" in
		suse) sudo zypper "${zy_flags[@]}" install "$@" ;;
		debian|ubuntu) sudo apt-get update && sudo apt-get install "${apt_flags[@]}" "$@" ;;
		*) sudo pacman -Syu "${pm_flags[@]}" --needed "$@" ;;
	esac
}
read -r -a packages <<<"$(base_packages)"   # the Java package is added from box.json
root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." 2>/dev/null && pwd || true)"

# ---- box.json: the single place that names tool versions (needs jq, so --install installs jq first) ----
MANIFEST="${BXOS_MANIFEST:-$root/box.json}"
manifest_error=""
# A MatchBox built from a branch (or given as BXOS_MATCHBOX_FILE) lives here, with build.info; mvm manages the others.
MATCHBOX_HOME="${BXOS_HOME:-$HOME/.local/share/bxos}/matchbox"
load_manifest() {
	manifest_error=""
	command -v jq >/dev/null 2>&1 || { manifest_error="jq is required to read box.json"; return 1; }
	[[ -f "$MANIFEST" ]] || { manifest_error="box.json not found at $MANIFEST (run this script from a BxOS checkout)"; return 1; }
	jq -e . "$MANIFEST" >/dev/null 2>&1 || { manifest_error="box.json is not valid JSON: $MANIFEST"; return 1; }
	local key
	for key in .toolchain.java.version .toolchain.java.package .toolchain.boxlang.version .toolchain.bvm.installer \
						 .toolchain.mvm.installer .toolchain.rust.channel; do
		jq -e "$key" "$MANIFEST" >/dev/null 2>&1 || { manifest_error="box.json is missing ${key#.}"; return 1; }
	done
	JAVA_MAJOR="$(jq -r .toolchain.java.version "$MANIFEST")"
	JAVA_PKG="$(jq -r .toolchain.java.package "$MANIFEST")"
	# The MatchBox repository and branch for --matchbox-branch (and its alias --matchbox-from-source): box.json toolchain.matchbox
	MATCHBOX_REPO="$(jq -r '.toolchain.matchbox.repo // empty' "$MANIFEST")"; MATCHBOX_REPO="${MATCHBOX_REPO:-https://github.com/ortus-boxlang/matchbox}"
	MATCHBOX_REF="$(jq -r '.toolchain.matchbox.ref // empty' "$MANIFEST")"; MATCHBOX_REF="${MATCHBOX_REF:-develop}"
	MB_BRANCH="${MB_BRANCH_REQ:-$MATCHBOX_REF}"
	MB_REPO_URL="$MATCHBOX_REPO"; [[ -z "$MB_REPO_REQ" ]] || MB_REPO_URL="https://github.com/$MB_REPO_REQ"
	BVM_URL="$(jq -r .toolchain.bvm.installer "$MANIFEST")"
	MVM_URL="$(jq -r .toolchain.mvm.installer "$MANIFEST")"
	RUST_CHANNEL="$(jq -r .toolchain.rust.channel "$MANIFEST")"
	BOXLANG_VERSION="${BXOS_BOXLANG_VERSION:-$(jq -r .toolchain.boxlang.version "$MANIFEST")}"
	JAVA_PKG="$(java_package "$JAVA_MAJOR" "$JAVA_PKG")"
	read -r -a packages <<<"$JAVA_PKG $(base_packages)"
}
if load_manifest; then manifest_ok=1; else manifest_ok=0; fi
need_manifest() {  # for modes that cannot work without it
	(( manifest_ok )) && return 0
	echo "$manifest_error" >&2
	[[ "$manifest_error" == jq* ]] && echo "Run install.sh packages --yes first: it installs jq, then reads box.json." >&2
	exit 1
}

# ---- Read-only inspection (used by --check and --plan; never changes the system) ----
BIN_DIR="${BXOS_BIN_DIR:-/usr/local/bin}"
BVM_HOME="${BVM_HOME:-$HOME/.bvm}"
MVM_HOME="${MVM_HOME:-$HOME/.mvm}"
probe_path="$BVM_HOME/bin:$BVM_HOME/current/bin:$MVM_HOME/bin:$HOME/.cargo/bin:$BIN_DIR:$PATH"
probe_path="$MATCHBOX_HOME/bin:$probe_path"   # a MatchBox built here wins over the one mvm manages

tool_path() { PATH="$probe_path" command -v "$1" 2>/dev/null; }
first_version() { grep -m1 -oE '[0-9]+\.[0-9]+(\.[0-9]+)?' || true; }
tool_version() {  # NAME [ARG]: first x.y[.z] printed by the tool, empty if unknown
	local bin; bin="$(tool_path "$1")" || return 0
	PATH="$probe_path" "$bin" "${2:---version}" 2>&1 | first_version || true
}
is_interactive() { [[ "${BXOS_INTERACTIVE:-0}" == 1 || ( -t 0 && -t 1 ) ]]; }
# Refuse early, with a reason, when the machine cannot be provisioned. Needs inspect() to have run.
preflight_common() {  # [NEED_GB]: free space needed, default one stage
	local need_gb="${1:-$MIN_FREE_GB}"
	[[ "$os_ok" == 1 ]] || { echo "Unsupported OS: $os_name ${os_version} (BxOS supports CachyOS, Arch Linux, openSUSE Tumbleweed and Slowroll, Ubuntu 26.04 LTS and Debian 13)" >&2; exit 1; }
	[[ "$cpu" == x86_64 || "$cpu" == aarch64 ]] || { echo "Unsupported CPU: $cpu (x86_64 and aarch64 only)" >&2; exit 1; }
	(( free_gb >= need_gb )) || { echo "Not enough free disk space: ${free_gb} GB free in $HOME, need at least $need_gb GB" >&2; exit 1; }
}
step_run() { local what="$1"; shift; "$@" || { echo "Failed: $what" >&2; exit 1; }; }
# Like step_run, but tries up to three times (0s, 10s, 30s apart): GitHub answers 403 to anonymous API calls
# when a shared address is rate limited, and that is usually brief. The command's own output is shown (and kept to pick the hint):
# the rate-limit hint only for real 403/429 output; anything else is most often a proxy or a TLS-inspecting firewall.
step_retry() {
	local what="$1" wait log last=""; shift
	log="$(mktemp)"
	for wait in ${BXOS_RETRY_WAITS:-0 10 30}; do
		(( wait )) && { echo "Retrying in ${wait}s: $what" >&2; sleep "$wait"; }
		set +e; "$@" 2>&1 | tee "$log"; local rc="${PIPESTATUS[0]}"; set -e
		(( rc )) || { rm -f "$log"; return 0; }
		last="$(cat "$log")"
	done
	rm -f "$log"
	echo "Failed after 3 attempts: $what" >&2
	if grep -qiE '(^|[^0-9])(403|429)([^0-9]|$)|rate.?limit' <<<"$last"; then
		echo "GitHub reports a rate limit (HTTP 403/429): wait a while and rerun." >&2
	else
		echo "Could not reach GitHub. Behind a corporate proxy or a TLS-inspecting firewall? mvm may not trust its certificate. You can use the branch build instead: install.sh toolchains --yes --matchbox-branch develop" >&2
	fi
	exit 1
}
# ---- MatchBox ----
# stable (default): `mvm install latest` + `mvm use latest`. --snapshot: `mvm install snapshot` + `mvm use snapshot` (mvm skips an unchanged
# build). --matchbox-branch REF: a shallow clone of the branch built here with `cargo build --release --features bif-tui` and installed under
# $MATCHBOX_HOME/bin (build.info records repo, branch, commit); that directory is first on the installer's PATH, so the branch build is the one
# the binary stage uses and it never replaces the `matchbox` that mvm manages. BXOS_MATCHBOX_FILE=PATH installs a local build there instead.
mb_marker() { sed -n "s/^$1=//p" "$MATCHBOX_HOME/build.info" 2>/dev/null | head -n 1 || true; }   # repo, branch, commit, source of the installed build
mb_local_build() { [[ -x "$MATCHBOX_HOME/bin/matchbox" ]]; }
# Can MatchBox $1 compile BxOS? BxOS draws its terminal UI with the canvas classes that only a build with the bif-tui feature registers
# (`createObject( "rust", "tui.TUI" )`). The probe runs a three line script that creates one and draws a frame; a MatchBox without the
# feature stops with "Native class 'tui.TUI' not found" and exits 1. Stable and snapshot builds do not have it yet (the develop branch is ahead of develop).
mb_builds_bxos() {
	local mb="$1" dir out rc=0
	dir="$(mktemp -d)" || return 1
	printf '%s\n' 'tui = createObject( "rust", "tui.TUI" );' 'tui.begin_frame();' 'tui.render_to_string( 2, 1 );' 'println( "bxos-tui-ok" );' > "$dir/probe.bxs"
	if command -v timeout >/dev/null 2>&1; then out="$(cd "$dir" && timeout 60 "$mb" probe.bxs </dev/null 2>/dev/null)" || rc=1
	else out="$(cd "$dir" && "$mb" probe.bxs </dev/null 2>/dev/null)" || rc=1; fi
	rm -rf "$dir"
	(( rc == 0 )) && [[ "$out" == *bxos-tui-ok* ]]
}
# The other half of the capability check: does MatchBox compile each class file once? MatchBox's "Compile and store each class
# once" fix (commit e7812e6) is on develop, but a snapshot or release built before it has bif-tui and still explodes on BxOS's ~200 classes:
# minutes, >50 GB and a 1.2 GB binary instead of ~20 MB. Two cross-referencing class files make a fixed compiler report
# "Circular class reference" quickly; the unfixed one recurses until it overflows the stack. Copy of scripts/lib/matchbox-ref.sh:
# this script ships alone in the install bundle and cannot source that file.
mb_shares_class_files() {
	local mb="$1" dir out rc=0
	[[ "$mb" == /* ]] || mb="$(cd "$(dirname "$mb")" && pwd)/$(basename "$mb")"
	dir="$(mktemp -d)" || return 1
	mkdir -p "$dir/probe" || { rm -rf "$dir"; return 1; }
	printf '%s\n' 'class A {' '  function makeB() { return new probe.B(); }' '}' > "$dir/probe/A.bx"
	printf '%s\n' 'class B {' '  function makeA() { return new probe.A(); }' '}' > "$dir/probe/B.bx"
	printf '%s\n' 'a = new probe.A();' 'println( "ok" );' > "$dir/main.bxs"
	if command -v timeout >/dev/null 2>&1; then
		out="$(cd "$dir" && ulimit -c 0 && ulimit -v 2097152 && timeout 20 "$mb" --build --output probe.bxb main.bxs </dev/null 2>&1)" || rc=1
	else
		out="$(cd "$dir" && ulimit -c 0 && ulimit -v 2097152 && "$mb" --build --output probe.bxb main.bxs </dev/null 2>&1)" || rc=1
	fi
	rm -rf "$dir"
	(( rc != 0 )) && [[ "$out" == *"Circular class reference"* ]]
}
mb_can_compile_bxos() { mb_builds_bxos "$1" && mb_shares_class_files "$1"; }
mb_cannot_compile_message() {  # the active MatchBox version
	echo "This MatchBox (${1:-unknown version}) cannot compile BxOS: it needs bif-tui and the class-file sharing fix (MatchBox commit e7812e6, on the develop branch)." >&2
	echo "  Use the branch build: install.sh toolchains --yes --matchbox-branch $MATCHBOX_REF, then run this again (or pass --binary PATH with a bxos you built)." >&2
}
# The commit REF points at in REPO, 40 characters, empty when it cannot be read (no network, a commit id instead of a branch or tag).
mb_remote_head() {
	[[ "${BXOS_SKIP_NETWORK:-0}" != 1 ]] && command -v git >/dev/null 2>&1 || return 0
	GIT_TERMINAL_PROMPT=0 git ls-remote "$MB_REPO_URL" "refs/heads/$MB_BRANCH" "refs/tags/$MB_BRANCH" 2>/dev/null | head -n 1 | cut -f1 | grep -E '^[0-9a-f]{40}$' || true
}
# Whether the toolchains stage has to (re)install MatchBox. Stable: only when none is installed (re-running does not move it; use mvm update).
# Snapshot: always asked of mvm, which skips an unchanged build. Branch: no build here, another repo or branch, or the branch head moved.
mb_need() {
	if [[ -n "${BXOS_MATCHBOX_FILE:-}" ]]; then mb_local_build && cmp -s "$BXOS_MATCHBOX_FILE" "$MATCHBOX_HOME/bin/matchbox" && return 1; return 0; fi
	case "$MB_CHANNEL" in
		stable) tool_path matchbox >/dev/null && return 1; return 0 ;;
		snapshot) return 0 ;;
		branch)
			mb_local_build || return 0
			[[ "$(mb_marker repo)" == "$MB_REPO_URL" && "$(mb_marker branch)" == "$MB_BRANCH" ]] || return 0
			local head; head="$(mb_remote_head)"
			[[ -n "$head" && "$head" == "$(mb_marker commit)" ]] || return 0
			return 1 ;;
	esac
}
# Clone BRANCH shallow and build it into DEST (a file); the full commit goes to MB_BUILT_COMMIT.
MB_BUILT_COMMIT=""
matchbox_build_source() {
	local dest="$1" work="$2"
	command -v git >/dev/null 2>&1 || { echo "git is required to build MatchBox from source" >&2; exit 1; }
	PATH="$probe_path" command -v cargo >/dev/null 2>&1 || { echo "cargo is required to build MatchBox from source (run install.sh packages --yes first: it sets up Rust)" >&2; exit 1; }
	echo "Building MatchBox from source: branch $MB_BRANCH of $MB_REPO_URL (cargo build --release --features bif-tui)"
	step_run "clone $MB_REPO_URL branch $MB_BRANCH" env GIT_TERMINAL_PROMPT=0 git clone --quiet --depth 1 --branch "$MB_BRANCH" "$MB_REPO_URL" "$work/mbsrc"
	MB_BUILT_COMMIT="$(git -C "$work/mbsrc" rev-parse HEAD)"
	( cd "$work/mbsrc" && PATH="$probe_path" cargo build --release --features bif-tui ) || { echo "The MatchBox build failed; nothing was installed" >&2; exit 1; }
	[[ -x "$work/mbsrc/target/release/matchbox" ]] || { echo "The MatchBox build produced no executable; nothing was installed" >&2; exit 1; }
	cp "$work/mbsrc/target/release/matchbox" "$dest"
}
# A MatchBox of our own (built from a branch, or BXOS_MATCHBOX_FILE), run once before it replaces anything, installed atomically.
install_matchbox_local() {
	local tmp source commit="" file_src="${BXOS_MATCHBOX_FILE:-}"
	tmp="$(mktemp -d)"
	if [[ -n "$file_src" ]]; then
		[[ -f "$file_src" && -x "$file_src" && ! -L "$file_src" ]] || { echo "BXOS_MATCHBOX_FILE must be an executable regular file: $file_src" >&2; rm -rf "$tmp"; exit 1; }
		cp "$file_src" "$tmp/matchbox"; source=file
	else
		matchbox_build_source "$tmp/matchbox" "$tmp"; source=branch; commit="$MB_BUILT_COMMIT"
	fi
	chmod 755 "$tmp/matchbox"
	"$tmp/matchbox" --version >/dev/null 2>&1 || { echo "The MatchBox build does not run; nothing was installed" >&2; rm -rf "$tmp"; exit 1; }
	mkdir -p "$MATCHBOX_HOME/bin"
	mv -f "$tmp/matchbox" "$MATCHBOX_HOME/bin/.matchbox.new" && mv -f "$MATCHBOX_HOME/bin/.matchbox.new" "$MATCHBOX_HOME/bin/matchbox"
	printf 'repo=%s\nbranch=%s\ncommit=%s\nsource=%s\n' "$MB_REPO_URL" "$MB_BRANCH" "$commit" "$source" > "$MATCHBOX_HOME/build.info"
	rm -rf "$tmp"
}
# mvm installs stable or snapshot; the local build of an earlier branch install must not shadow it.
install_matchbox_mvm() {
	local what="$1"
	step_retry "mvm install $what" mvm install "$what"; step_run "mvm use $what" mvm use "$what"
	if mb_local_build; then
		rm -f "$MATCHBOX_HOME/bin/matchbox" "$MATCHBOX_HOME/build.info"
		echo "Removed the MatchBox built from a branch earlier ($MATCHBOX_HOME): the $what MatchBox from mvm is the one in use now."
	fi
	tool_path matchbox >/dev/null || { echo "mvm installed MatchBox ($what) but no matchbox was found on the PATH ($MVM_HOME/bin)" >&2; exit 1; }
}
# BoxLang's active version, read from BVM's `current` symlink. Running `boxlang --version` starts the whole
# runtime, which rewrites its logs under ~/.boxlang on every call, so routine probes avoid it. Falls back to
# running boxlang only when BVM is not managing it. Install steps still run the real binary to verify.
bl_version() {
	local t
	if [[ -L "$BVM_HOME/current" ]] && t="$(basename "$(readlink "$BVM_HOME/current")")" && [[ "$t" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]]; then
		printf '%s\n' "$t"
	else
		tool_version boxlang
	fi
}
# What "want" means for BoxLang: the pinned version, or the newest stable (empty when it cannot be looked up).
boxlang_want() {
	if [[ "$BOXLANG_VERSION" != latest ]]; then printf '%s\n' "$BOXLANG_VERSION"; return 0; fi
	command -v curl >/dev/null 2>&1 || return 0
	curl -fsS -m 8 "$BOXLANG_LATEST_URL" 2>/dev/null | sed -n 's/^version=\([0-9][0-9.]*\).*/\1/p' | head -n 1 || true
}

inspect() {
	missing_pkgs=()
	for pkg in "${packages[@]}"; do pm_has "$pkg" || missing_pkgs+=("$pkg"); done
	case "$os_fam" in
		arch) os_ok=1 ;;
		suse) [[ "$os_name" == *tumbleweed* || "$os_name" == *slowroll* ]] && os_ok=1 || os_ok=0 ;;
		debian) [[ "$os_version" == 13 ]] && os_ok=1 || os_ok=0 ;;
		ubuntu) [[ "$os_version" == 26.04 ]] && os_ok=1 || os_ok=0 ;;
		*) os_ok=0 ;;
	esac
	cpu="$(uname -m)"; [[ "$cpu" != arm64 ]] || cpu=aarch64
	if [[ "$(id -u)" == 0 ]]; then is_root=1; else is_root=0; fi
	have_sudo=0; command -v sudo >/dev/null 2>&1 && have_sudo=1
	free_kb="$(df -Pk "$HOME" 2>/dev/null | sed -n 2p | tr -s ' ' | cut -d' ' -f4)"; free_gb=$(( ${free_kb:-0} / 1048576 ))
	if [[ "${BXOS_SKIP_NETWORK:-0}" == 1 ]]; then net="skipped"
	elif curl -fsSI -m 6 -o /dev/null https://downloads.ortussolutions.com/ >/dev/null 2>&1; then net="ok"; else net="unreachable"; fi
	java_ver=""; if jb="$(tool_path java)"; then java_ver="$(PATH="$probe_path" "$jb" -version 2>&1 | grep -m1 -oE 'version "[0-9][0-9.]*' | grep -oE '[0-9][0-9.]*' || true)"; fi
  java_major="${java_ver%%.*}"
  # yay (the AUR helper) is for Arch and CachyOS only: elsewhere it is never needed
  have_yay=0; tool_path yay >/dev/null && have_yay=1; [[ "$os_fam" == arch ]] || have_yay=1
  mvm_ver="$(tool_version mvm)"; have_mvm=0; tool_path mvm >/dev/null && have_mvm=1
  mb_ver="$(tool_version matchbox)"; mb_cc=no
  if mb_path="$(tool_path matchbox)" && mb_can_compile_bxos "$mb_path"; then mb_cc=yes; fi
  have_bvm=0; tool_path bvm >/dev/null && have_bvm=1; bvm_ver="$(tool_version bvm)"
  bl_ver="$(bl_version)"; bl_want="$(boxlang_want)"
  rust_ver="$(tool_version rustc)"; have_rustup=0; tool_path rustup >/dev/null && have_rustup=1
  have_bxos=0; tool_path bxos >/dev/null && have_bxos=1; bx_ver="$(tool_version bxos version)"
  case ":$PATH:" in *":$BIN_DIR:"*) bin_on_path=1 ;; *) bin_on_path=0 ;; esac
}

# Ordered list of steps still needed, derived from inspect(). One line per step.
build_steps() {
  steps=()
  if (( ${#missing_pkgs[@]} )); then
    if [[ "$os_fam" == arch ]]; then steps+=("packages|sudo pacman -Syu --needed ${missing_pkgs[*]}|installs missing packages and also upgrades the system")
    else steps+=("packages|$(pm_install_line "${missing_pkgs[@]}")|installs missing packages"); fi
  fi
  if (( ! have_yay )); then
    steps+=("yay|sudo pacman -S --needed yay|AUR helper from your repositories (CachyOS has it), otherwise built from the AUR as yay-bin; only runs if yay is absent (part of the packages stage)")
  fi
  if (( ! have_mvm )); then
    steps+=("mvm|download and run $MVM_URL|external script, shown and run")
  fi
  if mb_need; then
    if [[ -n "${BXOS_MATCHBOX_FILE:-}" ]]; then
      steps+=("matchbox|copy BXOS_MATCHBOX_FILE=$BXOS_MATCHBOX_FILE to $MATCHBOX_HOME/bin/matchbox|a MatchBox you built yourself")
    else
      case "$MB_CHANNEL" in
        stable) steps+=("matchbox|mvm install latest && mvm use latest|the stable MatchBox from mvm (not enough to compile BxOS; the prebuilt bxos does not need it)") ;;
        snapshot) steps+=("matchbox|mvm install snapshot && mvm use snapshot|the snapshot MatchBox from mvm (mvm skips a build that has not changed; not enough to compile BxOS)") ;;
        branch) steps+=("matchbox|git clone --depth 1 --branch $MB_BRANCH $MB_REPO_URL, then cargo build --release --features bif-tui|MatchBox built from the $MB_BRANCH branch, installed under $MATCHBOX_HOME (it can compile BxOS)") ;;
      esac
    fi
  fi
  if (( ! have_bvm )); then
    steps+=("bvm|download and run $BVM_URL|external script, shown and run; it may add BVM to your shell startup files")
  fi
  if [[ -z "$bl_ver" ]]; then
    steps+=("boxlang|bvm install $BOXLANG_VERSION && bvm use $BOXLANG_VERSION|BoxLang runtime ($([[ $BOXLANG_VERSION == latest ]] && echo "latest stable${bl_want:+, $bl_want}" || echo "pinned"))")
  elif [[ -n "$bl_want" && "$bl_ver" != "$bl_want" ]]; then
    steps+=("boxlang|bvm install $BOXLANG_VERSION && bvm use $BOXLANG_VERSION|update BoxLang $bl_ver to $bl_want")
  fi
  if (( ! have_rustup )) || [[ -z "$rust_ver" ]]; then
    steps+=("rust|rustup default $RUST_CHANNEL|activates Rust and Cargo for your user (part of the packages stage)")
  fi
  if (( ! have_bxos )); then
    steps+=("binary|install.sh binary --yes|builds src/Main.bxs with MatchBox (or use --binary PATH), verifies it, installs to $BIN_DIR/bxos")
  fi
  if (( have_bxos && ! bin_on_path )); then
    steps+=("path|install.sh path --yes|bxos setup path: puts $BIN_DIR and the toolchain folders on PATH with a marked block in your shell rc files (backups kept)")
  fi
}

report_check() {
  echo "== system =="
  printf 'os: %s (%s)\n' "$os_name" "$([[ $os_ok == 1 ]] && echo supported || echo unsupported)"
  printf 'cpu: %s (%s)\n' "$cpu" "$([[ $cpu == x86_64 || $cpu == aarch64 ]] && echo supported || echo unsupported)"
  printf 'user: %s\n' "$([[ $is_root == 1 ]] && echo 'root (run as a normal user)' || echo normal)"
  printf 'sudo: %s\n' "$([[ $have_sudo == 1 ]] && echo available || echo missing)"
  printf 'disk-free: %s GB (%s)\n' "$free_gb" "$([[ $free_gb -ge $FULL_FREE_GB ]] && echo "ok, the whole install needs $FULL_FREE_GB" || echo "need $FULL_FREE_GB for the whole install")"
  printf 'network: %s\n' "$net"
  echo "== packages =="
  for pkg in "${packages[@]}"; do
    if [[ " ${missing_pkgs[*]-} " == *" $pkg "* ]]; then printf 'missing: %s\n' "$pkg"; else printf 'installed: %s\n' "$pkg"; fi
  done
  printf '%s: yay\n' "$([[ $have_yay == 1 ]] && echo installed || echo missing)"
  echo "== tools =="
  printf 'java: %s (want %s)\n' "${java_ver:-missing}" "$JAVA_MAJOR"
  printf 'mvm: %s\n' "$([[ $have_mvm == 1 ]] && echo "${mvm_ver:-installed}" || echo missing)"
  if [[ -z "$mb_ver" ]]; then echo 'matchbox: missing'
  else printf 'matchbox: %s (compiles BxOS: %s)\n' "$mb_ver" "$mb_cc"; fi
  printf 'bvm: %s\n' "$([[ $have_bvm == 1 ]] && echo "${bvm_ver:-installed}" || echo missing)"
  if [[ "$BOXLANG_VERSION" != latest ]]; then bl_desc="$BOXLANG_VERSION (pinned)"
  elif [[ -n "$bl_want" ]]; then bl_desc="latest = $bl_want"
  else bl_desc="latest, version lookup unavailable"; fi
  printf 'boxlang: %s (want %s)\n' "${bl_ver:-missing}" "$bl_desc"
  printf 'rust: %s\n' "${rust_ver:-no default toolchain}"
  printf 'bxos: %s\n' "$([[ $have_bxos == 1 ]] && echo "${bx_ver:-installed}" || echo missing)"
  echo "== path =="
  printf 'bin-dir: %s (%s)\n' "$BIN_DIR" "$([[ $bin_on_path == 1 ]] && echo on-PATH || echo not-on-PATH)"
  if (( ${#steps[@]} )); then printf 'summary: %d step(s) needed, run install.sh --dry-run\n' "${#steps[@]}"; else echo "summary: ready"; fi
}

# One line about the MatchBox the plan would install.
report_matchbox() {
  case "$MB_CHANNEL" in
    stable) echo "MatchBox: stable, installed with mvm (not enough to compile BxOS; pass --matchbox-branch $MATCHBOX_REF to compile it here)" ;;
    snapshot) echo "MatchBox: snapshot, installed with mvm (has bif-tui but not the class-sharing fix; pass --matchbox-branch $MATCHBOX_REF to compile it here)" ;;
    branch) printf 'MatchBox: branch %s of %s, built here with cargo (cargo build --release --features bif-tui)\n' "$MB_BRANCH" "$MB_REPO_URL" ;;
  esac
}
report_plan() {
	echo "Read-only plan. Nothing below has been run."
	if (( ${#steps[@]} == 0 )); then echo "Nothing to do: everything is installed at the pinned versions."; return; fi
	local i=0 line name cmd why
	for line in "${steps[@]}"; do
		i=$((i+1)); IFS='|' read -r name cmd why <<<"$line"
		printf '%d. %s\n   run: %s\n   why: %s\n' "$i" "$name" "$cmd" "$why"
	done
	echo "Re-run one stage with: install.sh packages|toolchains|binary|core --yes"
}

if [[ "$mode" == --check || "$mode" == full ]] && (( ! manifest_ok )); then
	if [[ "$manifest_error" == jq* ]]; then
		if [[ "$mode" == --check ]]; then
			printf '== manifest ==\nbox.json: cannot be read (%s)\nsummary: 1 step(s) needed, run install.sh --dry-run\n' "$manifest_error"
		else
			printf 'Read-only plan. Nothing below has been run.\n1. jq\n   run: sudo pacman -S --needed jq\n   why: %s; the other steps depend on versions listed in box.json\nThen run install.sh again for the full list. (install.sh --install --yes installs jq first.)\n' "$manifest_error"
		fi
		exit 0
	fi
	echo "$manifest_error" >&2; exit 1
fi
if [[ "$mode" == --check ]]; then
	inspect; build_steps; report_check; exit 0
fi
if [[ "$mode" == full ]]; then
	# The whole install: show the plan, ask once (a terminal) or need --yes, then run every stage in order.
	# BXOS_ALL_SCRIPT replaces the script the stages are delegated to (tests only).
	[[ "$(id -u)" != 0 ]] || { echo "Run as a regular user; sudo is used only for pacman steps" >&2; exit 1; }
	inspect; build_steps
	report_matchbox
	if (( free_gb >= FULL_FREE_GB )); then disk_ok=1; else disk_ok=0; fi
	printf 'Disk: need %s GB for the whole install, %s GB free in %s (%s)\n' "$FULL_FREE_GB" "$free_gb" "$HOME" "$([[ $disk_ok == 1 ]] && echo ok || echo "not enough")"
	report_plan
	if (( ! dry && ! disk_ok && ${#steps[@]} )); then
		echo "Not enough free disk space: ${free_gb} GB free in $HOME, need $FULL_FREE_GB GB for the whole install. Nothing was changed." >&2; exit 1
	fi
	echo "Last: bxos profile-install core --yes installs the core apps with pacman (a re-run installs nothing that is already there)."
	if (( dry )); then echo "Dry run: nothing was changed."; exit 0; fi
	if (( ! yes )); then
		if is_interactive; then
			printf 'Proceed? [Y/n] '; read -r answer || answer=n
			case "${answer:-Y}" in [Yy]*|"") ;; *) echo "Cancelled. Nothing was changed." >&2; exit 2 ;; esac
		else
			echo "Not running unattended without --yes. Nothing was changed." >&2; exit 2
		fi
	fi
	all_self="${BXOS_ALL_SCRIPT:-${BASH_SOURCE[0]}}"
	mb_args=()
	case "$MB_CHANNEL" in
		snapshot) mb_args+=(--snapshot) ;;
		branch) mb_args+=(--matchbox-branch "$MB_BRANCH"); [[ -z "$MB_REPO_REQ" ]] || mb_args+=(--matchbox-repo "$MB_REPO_REQ") ;;
	esac
	echo "== 1/5 packages, yay and Rust =="; bash "$all_self" packages --yes || exit $?
	echo "== 2/5 Java 21 check, mvm, MatchBox, bvm and BoxLang =="; bash "$all_self" toolchains --yes ${mb_args[@]+"${mb_args[@]}"} || exit $?
	echo "== 3/5 the bxos binary =="; bash "$all_self" binary --yes || exit $?
	echo "== 4/5 PATH in your shell files =="; bash "$all_self" path --yes || exit $?
	echo "== 5/5 the core apps =="; bash "$all_self" core --yes || exit $?
	if is_interactive; then
		echo "Tools installed."
		echo "== the setup wizard =="; bash "$all_self" wizard || exit $?
	else
		echo "Tools installed. Run \`bxos init\` for the desktop and apps."
	fi
	exit 0
fi

if [[ "$mode" == --wizard ]]; then
	wiz_bin="$BIN_DIR/bxos"
	[[ -x "$wiz_bin" ]] || { echo "bxos is not installed at $wiz_bin (run install.sh binary --yes first)" >&2; exit 1; }
	exec "$wiz_bin" init
fi
if [[ "$mode" == --path ]]; then
	# Puts the install folders on PATH for your shells: `bxos setup path` (a managed init and one marked block per rc file, backups kept).
	[[ "$(id -u)" != 0 ]] || { echo "Run as a regular user: PATH is set up for your own shell files" >&2; exit 1; }
	path_bin="$BIN_DIR/bxos"
	[[ -x "$path_bin" ]] || { echo "bxos is not installed at $path_bin (run install.sh binary --yes first)" >&2; exit 1; }
	exec "$path_bin" setup path --yes
fi
if [[ "$mode" == --core ]]; then
	# The core profile through the installed binary (it names the apps, installs them with pacman, and re-runs safely).
	[[ "$(id -u)" != 0 ]] || { echo "Run as a regular user; sudo is used only for pacman steps" >&2; exit 1; }
	core_bin="$BIN_DIR/bxos"
	[[ -x "$core_bin" ]] || { echo "bxos is not installed at $core_bin (run install.sh binary --yes first)" >&2; exit 1; }
	exec "$core_bin" profile-install core --yes
fi

if [[ "$mode" == --install-toolchains ]]; then
	# Re-runnable: only the steps still needed are performed. Runs as the normal user.
	need_manifest
	command -v curl >/dev/null 2>&1 || { echo "curl is required" >&2; exit 1; }
	[[ "$(id -u)" != 0 ]] || { echo "Toolchains must be installed as a regular user" >&2; exit 1; }
	inspect
	preflight_common
	[[ "$java_major" == "$JAVA_MAJOR" ]] || { echo "Java $JAVA_MAJOR is required (found: ${java_ver:-none})" >&2; exit 1; }
	export PATH="$probe_path"
	cache_dir="${XDG_CACHE_HOME:-$HOME/.cache}/bxos/external"

	# Download an external installer, show what it is (url, saved copy, sha256), and run it as the normal user.
	# There is no confirmation gate: installing the toolchain is what the command is for (owner decision 2026-11-10).
	run_external() {  # NAME URL [VAR=VALUE ...] [-- ARG ...]  (assignments go to the script's environment, arguments to the script)
		local name="$1" url="$2" file hash lines; shift 2
		local -a envs=() args=()
		while (( $# )) && [[ "$1" != -- ]]; do envs+=("$1"); shift; done
		(( ! $# )) || { shift; args=("$@"); }
		mkdir -p "$cache_dir"; chmod 700 "$cache_dir"
		file="$(mktemp "$cache_dir/$name.XXXXXX.sh")"
		if ! curl -fsSL --retry 3 --retry-delay 2 "$url" -o "$file"; then echo "Download failed: $url" >&2; rm -f "$file"; exit 1; fi
		[[ -s "$file" ]] || { echo "Empty download: $url" >&2; rm -f "$file"; exit 1; }
		chmod 600 "$file"
		hash="$(sha256sum "$file" | cut -d' ' -f1)"; lines="$(wc -l < "$file")"
		printf 'External script: %s\n  url:    %s\n  saved:  %s (%s lines)\n  sha256: %s\n' "$name" "$url" "$file" "$lines" "$hash"
		if ! env ${envs[@]+"${envs[@]}"} bash "$file" ${args[@]+"${args[@]}"}; then echo "$name installer failed (script kept at $file)" >&2; exit 1; fi
	}

	done_any=0
	if (( ! have_mvm )); then
		run_external mvm "$MVM_URL" ${BXOS_MVM_VERSION:+MVM_VERSION="$BXOS_MVM_VERSION"}; done_any=1
		tool_path mvm >/dev/null || { echo "MVM installation failed: mvm not found afterwards" >&2; exit 1; }
	fi
	if mb_need; then
		if [[ -n "${BXOS_MATCHBOX_FILE:-}" || "$MB_CHANNEL" == branch ]]; then install_matchbox_local; else install_matchbox_mvm "$([[ $MB_CHANNEL == snapshot ]] && echo snapshot || echo latest)"; fi
		done_any=1
		mb_now="$(tool_version matchbox)"
		[[ -n "$mb_now" ]] || { echo "MatchBox is not active after install" >&2; exit 1; }
		mb_kind="$MB_CHANNEL"; [[ -z "${BXOS_MATCHBOX_FILE:-}" ]] || mb_kind=file
		case "$mb_kind" in
			file) echo "MatchBox $mb_now (the local build $BXOS_MATCHBOX_FILE) installed and verified: $MATCHBOX_HOME/bin/matchbox" ;;
			branch) echo "MatchBox $mb_now (branch $MB_BRANCH of $MB_REPO_URL) installed and verified: $MATCHBOX_HOME/bin/matchbox"
				echo "Note: BxOS's installer finds it by absolute path; add $MATCHBOX_HOME/bin to your PATH if you want it to be your matchbox." ;;
			*) echo "MatchBox $mb_now ($MB_CHANNEL) installed and verified." ;;
		esac
		if mb_path="$(tool_path matchbox)" && mb_can_compile_bxos "$mb_path"; then echo "This MatchBox can compile BxOS."
		else echo "Note: this MatchBox cannot compile BxOS well enough (it needs bif-tui and the class-file sharing fix). That is fine for the prebuilt bxos; to compile it here use --matchbox-branch $MATCHBOX_REF."; fi
	fi
	if (( ! have_bvm )); then
		run_external bvm "$BVM_URL" -- --non-interactive --without-java --without-runtime; done_any=1
		tool_path bvm >/dev/null || { echo "BVM installation failed: bvm not found afterwards" >&2; exit 1; }
		echo "Note: the BVM installer may add BVM to your shell startup files; open a new shell to pick that up."
	fi
	bl_now="$(bl_version)"; bl_target="$(boxlang_want)"
	if [[ -z "$bl_now" || ( -n "$bl_target" && "$bl_now" != "$bl_target" ) ]]; then
		step_run "bvm install $BOXLANG_VERSION" bvm install "$BOXLANG_VERSION"; step_run "bvm use $BOXLANG_VERSION" bvm use "$BOXLANG_VERSION"; done_any=1
		bl_real="$(tool_version boxlang)"   # the one place the runtime is started: proof that it works
		[[ -n "$bl_real" ]] || { echo "BoxLang does not run after install" >&2; exit 1; }
		[[ -z "$bl_target" || "$bl_real" == "$bl_target" ]] || { echo "BoxLang $bl_target not active after install (found: $bl_real)" >&2; exit 1; }
		echo "BoxLang $bl_real installed and verified."
	elif [[ -z "$bl_target" ]]; then
		echo "BoxLang $bl_now is installed; could not look up the latest version, so it was left as is."
	fi
	if (( ! done_any )); then echo "Nothing to do: MVM, MatchBox ${mb_now:-$(tool_version matchbox)}, BVM, BoxLang ${bl_now:-?} are already installed."; fi
	echo "Rust and the bxos binary are handled by later steps."
	exit 0
fi

# The wallpaper library travels in this bundle (not in the binary): copied with its manifest and collection folders.
copy_wallpapers() {
	local src="$root/assets/wallpapers" dest="${XDG_DATA_HOME:-$HOME/.local/share}/bxos/wallpapers"
	[[ -d "$src" ]] || return 0
	mkdir -p "$dest" || return 1
	local f rel target
	while IFS= read -r -d '' f; do
		rel="${f#$src/}"; target="$dest/$rel"
		mkdir -p "$(dirname "$target")" || return 1
		cmp -s "$f" "$target" 2>/dev/null || cp -f "$f" "$target" || return 1
	done < <(find "$src" -type f -print0)
	echo "Wallpaper library ready in $dest"
}
# The icon sets travel the same way (templates, drawn in the theme's colours on the desktop): ~/.local/share/bxos/icon-sets.
copy_icon_sets() {
	local src="$root/assets/icons/sets" dest="${XDG_DATA_HOME:-$HOME/.local/share}/bxos/icon-sets"
	[[ -d "$src" ]] || return 0
	mkdir -p "$dest" || return 1
	local f rel target
	while IFS= read -r -d '' f; do
		rel="${f#$src/}"; target="$dest/$rel"
		[[ "$rel" == README.md ]] && continue
		mkdir -p "$(dirname "$target")" || return 1
		cmp -s "$f" "$target" 2>/dev/null || cp -f "$f" "$target" || return 1
	done < <(find "$src" -type f -print0)
	echo "Icon sets ready in $dest"
}
# The brand images travel in this bundle too (not in the binary): the logo, app icons, bar plates, BxOS icon theme, boot splash and login images,
# copied with the layout of assets/ to ~/.local/share/bxos/assets (bxos.models.install.Bundle reads them there).
copy_brand_assets() {
	local src="$root/assets" dest="${XDG_DATA_HOME:-$HOME/.local/share}/bxos/assets"
	[[ -f "$src/logo.png" ]] || return 0
	mkdir -p "$dest" || return 1
	local f rel target
	while IFS= read -r -d '' f; do
		rel="${f#$src/}"; target="$dest/$rel"
		mkdir -p "$(dirname "$target")" || return 1
		cmp -s "$f" "$target" 2>/dev/null || cp -f "$f" "$target" || return 1
	done < <(find "$src/logo.png" "$src/plymouth" "$src/login" "$src/icons/plates" "$src/icons/theme" "$src/icons/bxos.svg" "$src/icons/bxos-small.svg" "$src"/icons/[0-9]*.png -type f -print0)
	echo "Brand images ready in $dest"
}
# The mpv player files (uosc, thumbfast, their fonts and the uosc helper) travel in this bundle too: ~/.local/share/bxos/assets/mpv.
# `bxos setup player` copies them into ~/.config/mpv.
copy_mpv_assets() {
	local src="$root/assets/mpv" dest="${XDG_DATA_HOME:-$HOME/.local/share}/bxos/assets/mpv"
	[[ -d "$src" ]] || return 0
	mkdir -p "$dest" || return 1
	local f rel target
	while IFS= read -r -d '' f; do
		rel="${f#$src/}"; target="$dest/$rel"
		mkdir -p "$(dirname "$target")" || return 1
		cmp -s "$f" "$target" 2>/dev/null || cp -f "$f" "$target" || return 1
	done < <(find "$src" -type f -print0)
	echo "Player files ready in $dest"
}
# Records which install bundle is on this machine (bxos update compares it with the release): BXOS_BUNDLE_SHA256 is the SHA-256 of
# bootstrap.tar.gz, set by the web installer and by `bxos update apply`. Without it (a checkout, setup-local.sh) the bundle is "local":
# bxos update never offers a release bundle over it.
record_bundle() {
	local dest="${XDG_DATA_HOME:-$HOME/.local/share}/bxos" sha="${BXOS_BUNDLE_SHA256:-}" text
	[[ -d "$dest" ]] || return 0
	if [[ "$sha" =~ ^[0-9a-f]{64}$ ]]; then text="$(printf '{"source":"release","sha256":"%s","version":"%s"}' "$sha" "${BXOS_BUNDLE_VERSION:-}")"
	else text='{"source":"local"}'; fi
	# written only when it changes, so running the install again changes nothing
	[[ -f "$dest/bundle.json" && "$(cat "$dest/bundle.json")" == "$text" ]] && return 0
	printf '%s\n' "$text" > "$dest/bundle.json"
}
# All the bundle files: wallpapers, icon sets, brand images, player files, then the record.
install_bundle() { copy_wallpapers && copy_icon_sets && copy_brand_assets && copy_mpv_assets && record_bundle; }

if [[ "$mode" == --bundle ]]; then
	[[ "$(id -u)" != 0 ]] || { echo "Run as a regular user; no sudo is needed" >&2; exit 1; }
	install_bundle || { echo "Could not copy the install bundle" >&2; exit 1; }
	exit 0
fi

if [[ "$mode" == --install-binary ]]; then
	# Build (or accept) the bxos binary, verify it BEFORE touching the installed copy, then replace atomically.
	[[ "$(id -u)" != 0 ]] || { echo "Run as a regular user; no sudo is needed" >&2; exit 1; }
	need_manifest
	if [[ ! -w "$BIN_DIR" && ! -w "$(dirname "$BIN_DIR")" ]]; then
		if (( yes == 1 )); then sudo -n true 2>/dev/null || { echo "--yes needs passwordless sudo to install $BIN_DIR/bxos (or run sudo -v first)" >&2; exit 1; }
		else sudo -v || exit 1; fi
	fi
	work="$(mktemp -d)"; trap 'rm -rf "$work"' EXIT
	installed="$BIN_DIR/bxos"
	check_binary() {  # PATH -> prints its version line; fails unless it identifies itself as BxOS
		local out; out="$("$1" version </dev/null 2>&1 | head -n 1)" || true
		[[ "$out" == BxOS\ * ]] || { echo "Not a working bxos binary: $1 (version printed: ${out:-nothing})" >&2; return 1; }
		printf '%s\n' "$out"
	}
	if [[ -n "$binary_arg" ]]; then
		[[ -f "$binary_arg" && -x "$binary_arg" && ! -L "$binary_arg" ]] || { echo "--binary must be an executable regular file (not a symlink): $binary_arg" >&2; exit 1; }
		candidate="$binary_arg"
		new_version="$(check_binary "$candidate")" || exit 1
		if [[ -f "$installed" ]] && cmp -s "$candidate" "$installed" && (( ! force )); then echo "Nothing to do: $installed is identical ($new_version)."; install_bundle; exit 0; fi
	else
		src="$root/src/Main.bxs"
		[[ -n "$root" && -f "$src" ]] || { echo "Source not found ($src). Run this script from a BxOS checkout, or pass --binary PATH." >&2; exit 1; }
		# the version is generated from box.json into src/bxos/util/Version.bx; bxos prints it as "BxOS VERSION"
		want="$(sed -n 's/.*return "\([^"]*\)".*/BxOS \1/p' "$root/src/bxos/util/Version.bx" 2>/dev/null | head -n 1 || true)"
    if (( ! force )) && [[ -x "$installed" && -n "$want" ]] && [[ "$(check_binary "$installed" 2>/dev/null || true)" == "$want" ]]; then
      echo "Nothing to do: $installed is already $want (use --force to rebuild)."; install_bundle; exit 0
    fi
    mb_have="$(tool_version matchbox)"
    [[ -n "$mb_have" ]] || { echo "MatchBox is required to compile BxOS (found: none). Run install.sh toolchains --yes --matchbox-branch $MATCHBOX_REF first." >&2; exit 1; }
    mb_can_compile_bxos "$(tool_path matchbox)" || { mb_cannot_compile_message "$mb_have"; exit 1; }
    cp -rL "$root/src" "$work/src"; chmod -R u+rwX,go+rX "$work/src"   # -L: src/resources/box.json and cli.json are links to files
    echo "Building bxos with MatchBox $mb_have (native compile; a few seconds with a capable MatchBox)"
    # the BoxLang modules bxos embeds (box.json toolchain.modules); --module must come before the program
    mods=()
    if [[ -x "$root/scripts/get-modules.sh" && "${BXOS_SKIP_NETWORK:-0}" != 1 ]]; then   # offline: built without them
      modlist="$(PATH="$probe_path" "$root/scripts/get-modules.sh" "$work/modules" 2>>"$work/build.log")" || { echo "Could not get the BoxLang modules bxos embeds:" >&2; tail -n 5 "$work/build.log" >&2; exit 1; }
      while IFS= read -r m; do [[ -n "$m" ]] && mods+=( --module "$m" ); done <<<"$modlist"
    fi
    if ! ( cd "$work" && PATH="$probe_path" matchbox "${mods[@]}" --target native --output "$work/bxos" src/Main.bxs ) >> "$work/build.log" 2>&1; then
      echo "Build failed; the installed copy was not touched. Last lines of the build log:" >&2; tail -n 20 "$work/build.log" >&2; exit 1
    fi
    candidate="$work/bxos"
    [[ -f "$candidate" && -x "$candidate" ]] || { echo "Build produced no executable; the installed copy was not touched" >&2; tail -n 20 "$work/build.log" >&2; exit 1; }
    new_version="$(check_binary "$candidate")" || { echo "The built binary failed its self-check; the installed copy was not touched" >&2; exit 1; }
  fi
  if [[ -w "$BIN_DIR" ]]; then
    mkdir -p "$BIN_DIR"
    tmpdest="$(mktemp "$BIN_DIR/.bxos.XXXXXX")"
    cp "$candidate" "$tmpdest"; chmod 755 "$tmpdest"; mv -f "$tmpdest" "$installed"
  else
    sudo install -d -m 755 "$BIN_DIR"
    sudo install -m 755 "$candidate" "$installed"
  fi
  final="$(check_binary "$installed")" || exit 1
  echo "Installed $installed ($final)"
  case ":$PATH:" in *":$BIN_DIR:"*) ;; *) echo "Note: $BIN_DIR is not on your PATH yet: run install.sh path --yes (the full install does it for you)." ;; esac
  install_bundle
  exit 0
fi

# build_yay_from_aur: clones yay-bin from the AUR into a scratch folder and installs it with makepkg (-s dependencies, -i install, through sudo pacman).
# Needs git and base-devel, which the packages step installs first. pm_flags carries --noconfirm when nobody can answer pacman's prompt.
build_yay_from_aur() {
	command -v git >/dev/null 2>&1 || { echo "git is required to fetch yay from the AUR" >&2; return 1; }
	local work ok=1
	work="$(mktemp -d)" || return 1
	if git clone --depth 1 "${BXOS_YAY_AUR_URL:-https://aur.archlinux.org/yay-bin.git}" "$work/yay-bin" && ( cd "$work/yay-bin" && makepkg -si "${pm_flags[@]}" ); then ok=0; fi
	rm -rf "$work"
	return $ok
}

# ---- --install --yes: packages, yay (only if absent), Rust. Runs as the normal user; sudo only for pacman. ----
[[ "$(id -u)" != 0 ]] || { echo "Run as a regular user; sudo is used only for pacman steps" >&2; exit 1; }
# At a terminal pacman shows its own transaction prompt (a full upgrade deserves a second look);
# unattended there is nobody to answer it, and --yes already approved the plan.
pm_flags=(); is_interactive || pm_flags=(--noconfirm)
zy_flags=(); is_interactive || zy_flags=(--non-interactive)
apt_flags=(); is_interactive || apt_flags=(-y)
# box.json needs jq to be read, so jq comes first.
if (( ! manifest_ok )) && ! command -v jq >/dev/null 2>&1; then
	command -v sudo >/dev/null 2>&1 || { echo "sudo is required to install packages but was not found" >&2; exit 1; }
	echo "Installing jq first (needed to read box.json)"
	if [[ "$os_fam" == arch ]]; then sudo pacman -S "${pm_flags[@]}" --needed jq || { echo "Could not install jq; nothing else was changed" >&2; exit 1; }
	else pm_install jq || { echo "Could not install jq; nothing else was changed" >&2; exit 1; }; fi
	if load_manifest; then manifest_ok=1; else manifest_ok=0; fi
fi
need_manifest
inspect
preflight_common
if (( ${#missing_pkgs[@]} )) || { [[ "$os_fam" == arch ]] && ! tool_path yay >/dev/null; }; then
	(( have_sudo )) || { echo "sudo is required to install packages but was not found" >&2; exit 1; }
fi
changed=0
if (( ${#missing_pkgs[@]} )); then
	if [[ "$os_fam" == arch ]]; then echo "Installing missing packages (this also upgrades the system): ${missing_pkgs[*]}"; else echo "Installing missing packages: ${missing_pkgs[*]}"; fi
	pm_install "${missing_pkgs[@]}" || { echo "$pm failed; nothing else was changed" >&2; exit 1; }
	changed=1
else
	echo "packages: all installed"
fi
if [[ "$os_fam" != arch ]]; then
	:  # no AUR off Arch
elif ! tool_path yay >/dev/null; then
	echo "Installing yay (AUR helper) from your configured repositories"
	if ! sudo pacman -S "${pm_flags[@]}" --needed yay; then
		# Plain Arch has no yay in its repositories (CachyOS does): build yay-bin from the AUR, as the normal user (makepkg refuses root).
		echo "yay is not in your repositories: building yay-bin from the AUR (makepkg asks pacman only for its dependencies and the install)"
		build_yay_from_aur || { echo "Could not build yay from the AUR. Install it by hand (git clone https://aur.archlinux.org/yay-bin.git, then makepkg -si) and run this again." >&2; exit 1; }
		tool_path yay >/dev/null || { echo "yay was built but is not on the PATH" >&2; exit 1; }
	fi
	changed=1
else
	echo "yay: already installed"
fi
if tool_path rustup >/dev/null && [[ -z "$(tool_version rustc)" ]]; then
	echo "Activating the stable Rust toolchain for your user"
	rustup default "$RUST_CHANNEL" || { echo "rustup could not install the stable toolchain" >&2; exit 1; }
	[[ -n "$(tool_version rustc)" ]] || { echo "Rust is still not available after rustup default $RUST_CHANNEL" >&2; exit 1; }
	changed=1
else
	echo "rust: ${rust_ver:-rustup not available}"
fi
if (( ! changed )); then echo "Nothing to do for packages, yay and Rust."; fi
echo "Next: install.sh toolchains --yes (or run install.sh with no word to do every stage)"
