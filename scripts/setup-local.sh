#!/usr/bin/env bash
# Sets up a local BxOS development environment: picks a MatchBox, records it in .cache/dev.env
# (read by scripts/dev-build.sh and tests/run-all.sh), builds dist/bxos and runs a smoke test.
#   scripts/setup-local.sh [--matchbox stable|snapshot|branch] [--matchbox-branch REF] [--matchbox-repo REPO] [--release] [--no-build]
#                          [--no-setup] [--local] [--no-wizard] [--defaults]
#     stable    the released MatchBox, installed with mvm (`mvm install latest`, `mvm use latest`)
#     snapshot  the snapshot MatchBox from mvm (`mvm install snapshot`, `mvm use snapshot`)
#     branch    a branch of a MatchBox repository, shallow clone in .cache/matchbox-src/<repo>-<ref> built with cargo
#               (default: ortus-boxlang/matchbox, branch develop; debug build, --release for an optimized one)
#   --matchbox-branch REF   the branch, tag or commit (full 40 character id); implies --matchbox branch
#   --matchbox-repo REPO    a fork: https://host/owner/name or owner/name on GitHub (default: box.json toolchain.matchbox.repo)
#   --release               build the branch MatchBox in release mode
#   BXOS_MATCHBOX_BRANCH and BXOS_MATCHBOX_REPO set the two options (the flags win).
# Without --matchbox it asks (1 stable, 2 snapshot, 3 branch); with no terminal it builds the branch develop and says so.
# BxOS is always built with the MatchBox chosen. It needs both the terminal UI (bif-tui) and the class-file sharing fix (in the
# develop branch and its snapshots, not in the 0.13 release). The script probes both and stops with the reason before saving
# anything or building; it never switches to another MatchBox by itself.
# After a successful build it provisions this machine with the same stages as bootstrap/install.sh (packages, toolchains, the
# fresh dist/bxos, core apps), then starts the setup wizard at a terminal. --defaults runs the wizard with its defaults when
# there is no terminal. --no-setup only builds; --no-wizard skips just the wizard.
# --local skips those provisioning stages: it wipes your bxos and noctalia config, Noctalia's live state (settings.toml) and
# caches, and the installed plates and icon theme, reinstalls the fresh binary, applies (forces) the generated noctalia bar
# config, re-runs the setup wizard, then fully restarts Hyprland. Use it to see changed SVGs, layouts and settings on this
# machine. --no-setup skips the local install too.
# .cache/dev.env records the MatchBox path, repo, ref and commit. Switch: scripts/setup-local.sh --matchbox branch --matchbox-branch develop
set -euo pipefail
root="$(cd "$(dirname "$0")/.." && pwd)"
. "$root/scripts/lib/matchbox-ref.sh"
envfile="$root/.cache/dev.env"
choice=""; build=1; release=0; setup=1; wizard=1; wizard_defaults=0; local_mode=0
branch="${BXOS_MATCHBOX_BRANCH:-}"; branch_set=0; [[ -z "$branch" ]] || branch_set=1
repo_in="${BXOS_MATCHBOX_REPO:-}"; repo_set=0; [[ -z "$repo_in" ]] || repo_set=1
branch_from="BXOS_MATCHBOX_BRANCH"; repo_from="BXOS_MATCHBOX_REPO"
die() { echo "$1" >&2; exit "${2:-2}"; }
while (( $# )); do
	case "$1" in
		--matchbox) [[ $# -ge 2 ]] || die "--matchbox needs a value"; choice="$2"; shift 2 ;;
		--matchbox=*) choice="${1#*=}"; shift ;;
		--matchbox-branch) [[ $# -ge 2 ]] || die "--matchbox-branch needs a value"; branch="$2"; branch_set=1; branch_from="--matchbox-branch"; shift 2 ;;
		--matchbox-branch=*) branch="${1#*=}"; branch_set=1; branch_from="--matchbox-branch"; shift ;;
		--matchbox-repo) [[ $# -ge 2 ]] || die "--matchbox-repo needs a value"; repo_in="$2"; repo_set=1; repo_from="--matchbox-repo"; shift 2 ;;
		--matchbox-repo=*) repo_in="${1#*=}"; repo_set=1; repo_from="--matchbox-repo"; shift ;;
		--release) release=1; shift ;;
		--no-build) build=0; shift ;;
		--setup) setup=1; shift ;;
		--no-setup) setup=0; shift ;;
		--local) local_mode=1; shift ;;
		--no-wizard) wizard=0; shift ;;
		--defaults) wizard_defaults=1; shift ;;
		-h|--help) awk 'NR > 1 && /^#/ { sub(/^# ?/, ""); print; next } NR > 1 { exit }' "$0"; exit 0 ;;
		*) echo "unknown argument: $1" >&2; exit 2 ;;
	esac
done

need() { # tool...
	local missing=()
	for t in "$@"; do command -v "$t" >/dev/null || missing+=("$t"); done
	(( ${#missing[@]} == 0 )) || { echo "Missing tools: ${missing[*]}" >&2; exit 4; }
}
check_ref() { mb_valid_ref "$1" || { printf 'invalid MatchBox branch/ref (%s): %q\n  use letters, digits and . _ / @ + - only, no leading dash\n' "$2" "$1" >&2; exit 2; }; }
check_repo() { mb_valid_repo "$1" || { printf 'invalid MatchBox repo (%s): %q\n  use https://host/owner/name or owner/name\n' "$2" "$1" >&2; exit 2; }; }
(( ! branch_set )) || check_ref "$branch" "$branch_from"
(( ! repo_set )) || check_repo "$repo_in" "$repo_from"

# the default repo and branch for `--matchbox branch`: what box.json names
manifest_repo="$(jq -r '.toolchain.matchbox.repo // empty' "$root/box.json" 2>/dev/null || true)"
[[ -n "$manifest_repo" ]] || manifest_repo=https://github.com/ortus-boxlang/matchbox
manifest_ref="$(jq -r '.toolchain.matchbox.ref // empty' "$root/box.json" 2>/dev/null || true)"
[[ -n "$manifest_ref" ]] || manifest_ref=develop

case "$choice" in
	""|stable|snapshot|branch) ;;
	edge|source) die "--matchbox $choice was removed: use --matchbox branch (it builds the $manifest_ref branch of $manifest_repo; add --matchbox-branch REF or --matchbox-repo REPO for another). To use your own checkout, build it and run: MATCHBOX=/path/to/matchbox scripts/dev-build.sh" ;;
	*) die "unknown MatchBox choice: $choice (stable, snapshot or branch)" ;;
esac
if [[ "$choice" == stable || "$choice" == snapshot ]] && (( branch_set || repo_set )); then
	die "--matchbox $choice cannot be combined with --matchbox-branch or --matchbox-repo (a branch is built from source: --matchbox branch)"
fi
# a branch or repo given without --matchbox means the branch choice
if [[ -z "$choice" ]] && (( branch_set || repo_set )); then choice=branch; fi

if [[ -z "$choice" ]]; then
	if [[ -t 0 ]]; then
		echo "Which MatchBox should BxOS use?"
		echo "  1) stable    the released MatchBox from mvm (no bif-tui yet: cannot compile BxOS)"
		echo "  2) snapshot  the official snapshot MatchBox from mvm (built from develop, has everything BxOS needs)"
		echo "  3) branch    build a branch of a MatchBox repository (default $manifest_ref of ortus-boxlang/matchbox; needs git and Rust)"
		while [[ -z "$choice" ]]; do
			read -rp "Choose 1, 2 or 3: " a || die "No answer; nothing was changed"
			case "$a" in 1|stable) choice=stable ;; 2|snapshot) choice=snapshot ;; 3|branch) choice=branch ;; esac
		done
		if [[ "$choice" == branch ]]; then
			if (( ! repo_set )); then
				while true; do
					read -rp "Repository (owner/name or https URL) [ortus-boxlang/matchbox]: " a || die "No answer; nothing was changed"
					[[ -n "$a" ]] || a="${manifest_repo#https://github.com/}"
					mb_valid_repo "$a" && break; echo "Not a valid repository: use https://host/owner/name or owner/name"
				done
				repo_in="$a"; repo_set=1
			fi
			if (( ! branch_set )); then
				while true; do
					read -rp "Branch, tag or full commit id [$manifest_ref]: " a || die "No answer; nothing was changed"
					[[ -n "$a" ]] || a="$manifest_ref"
					mb_valid_ref "$a" && break; echo "Not a valid ref: letters, digits and . _ / @ + - only, no leading dash"
				done
				branch="$a"; branch_set=1
			fi
		fi
	else
		choice=branch
		echo "No terminal to ask on: using the branch build (--matchbox branch, $manifest_ref of $manifest_repo). Pass --matchbox stable|snapshot|branch to choose."
	fi
fi

mkdir -p "$root/.cache"
s_repo=""; s_ref=""; s_commit=""
case "$choice" in
	stable|snapshot)
		need curl
		if ! command -v mvm >/dev/null; then
			installer="$(jq -r .toolchain.mvm.installer "$root/box.json" 2>/dev/null || true)"
			[[ -n "$installer" && "$installer" != null ]] || installer="https://raw.githubusercontent.com/ortus-boxlang/matchbox-quick-installer/main/install/install.sh"
			echo "mvm is not installed. Install it with:"
			echo "  curl -fsSL $installer | bash"
			echo "then open a new shell and run this script again."
			exit 4
		fi
		what=latest
		if [[ "$choice" == snapshot ]]; then what=snapshot; fi
		mvm install "$what"
		mvm use "$what"
		mb="${MVM_HOME:-$HOME/.mvm}/bin/matchbox"
		[[ -x "$mb" ]] || mb="$(command -v matchbox || true)"
		[[ -n "$mb" ]] || mb="$(find "${MVM_HOME:-$HOME/.mvm}" -type f -name matchbox -perm -u+x 2>/dev/null | head -n1)"
		[[ -n "$mb" ]] || { echo "mvm installed MatchBox but it is not on PATH; open a new shell and run this again" >&2; exit 4; }
		s_repo="mvm ($choice)"; s_ref="$what"
		s_commit="$("$mb" --version 2>&1 | sed -n 's/^commit: *//p' | head -n1 || true)"
		;;
	branch)
		need git cargo
		want_repo="$manifest_repo"; want_ref="$manifest_ref"
		(( ! repo_set )) || want_repo="$(mb_repo_url "$repo_in")"
		(( ! branch_set )) || want_ref="$branch"
		src="$root/.cache/matchbox-src/$(mb_repo_slug "$want_repo")-$(mb_ref_slug "$want_ref")"
		echo "Getting $want_repo $want_ref into $src"
		mb_git_checkout "$want_repo" "$want_ref" "$src" || { echo "Could not get $want_ref of $want_repo (is the repo and the branch, tag or full commit id right?)" >&2; exit 4; }
		s_repo="$want_repo"; s_ref="$want_ref"
		s_commit="$(git -C "$src" rev-parse --short HEAD)"
		if (( release )); then
			(cd "$src" && cargo build --release --features bif-tui)
			mb="$src/target/release/matchbox"
		else
			(cd "$src" && cargo build --features bif-tui)
			mb="$src/target/debug/matchbox"
		fi
		;;
esac

[[ -x "$mb" ]] || { echo "No MatchBox at $mb" >&2; exit 4; }
echo "MatchBox: $("$mb" --version 2>&1 | head -n1) ($mb)"
# BxOS is always built with this MatchBox: if it cannot compile it, stop here (nothing is recorded, nothing switches silently)
mb_require_bxos_capable "$mb" || exit 1
printf '# written by scripts/setup-local.sh (%s)\nMATCHBOX=%q\nMATCHBOX_REPO=%q\nMATCHBOX_REF=%q\nMATCHBOX_COMMIT=%q\n' "$choice" "$mb" "$s_repo" "$s_ref" "$s_commit" > "$envfile"
echo "Saved in .cache/dev.env"

summary() {
	echo
	printf 'MatchBox in use: repo %s, ref %s, commit %s, path %s\n' "${s_repo:-unknown}" "${s_ref:-unknown}" "${s_commit:-unknown}" "$mb"
	echo "Switch:          scripts/setup-local.sh --matchbox stable|snapshot|branch   (for example: --matchbox branch --matchbox-branch develop)"
	printf 'Test the end-user installer with it:\n  BXOS_MATCHBOX_FILE=%q bash bootstrap/install.sh toolchains --yes\n' "$mb"
}

# Full restart: stop Hyprland via `uwsm stop`, wait for it to restart, then reload Noctalia. Best effort: no desktop (or no
# tool) here is not a build failure, and a restart failing only means the running session keeps its old config until the next
# login.
restart_desktop() {
	if [[ -z "${HYPRLAND_INSTANCE_SIGNATURE:-}" ]]; then
		echo "Desktop is not running here; changes apply at your next login."
		return 0
	fi
	if command -v uwsm >/dev/null 2>&1; then
		echo
		echo "== restart Hyprland (uwsm stop) =="
		uwsm stop || echo "warning: uwsm stop failed" >&2
		# Wait for Hyprland to come back up (up to 30 seconds).
		local waited=0
		while (( waited < 30 )); do
			if [[ -n "${HYPRLAND_INSTANCE_SIGNATURE:-}" ]]; then break; fi
			sleep 1; (( waited++ ))
		done
		[[ -n "${HYPRLAND_INSTANCE_SIGNATURE:-}" ]] || echo "Hyprland did not restart within 30 seconds" >&2
		# Reload Noctalia once Hyprland is back.
		if command -v noctalia >/dev/null 2>&1 && pgrep -x noctalia >/dev/null 2>&1; then
			echo "== reload Noctalia =="
			noctalia msg config-reload || echo "warning: noctalia msg config-reload failed" >&2
		fi
		return 0
	fi
	echo "uwsm is not available; cannot restart Hyprland."
}
# Wipe BxOS config plus Noctalia's config, live state and caches, refresh the installed plates and icon theme, reinstall the
# binary, re-run the wizard, then fully restart the desktop. Noctalia's settings.toml and in-memory image cache survive a plain
# config-reload, so a local build with changed SVGs would otherwise keep showing the old picture. Leave BXOS_BIN_DIR alone so
# the destination is the same one the system-wide installer uses.
local_install() {
	local inst="$root/bootstrap/install.sh" bin="$root/dist/bxos"
	local cfg="${XDG_CONFIG_HOME:-$HOME/.config}"
	local bxos_cfg="${BXOS_CONFIG_HOME:-$cfg}"
	local state="${XDG_STATE_HOME:-$HOME/.local/state}"
	local cache="${XDG_CACHE_HOME:-$HOME/.cache}"
	local data="${XDG_DATA_HOME:-$HOME/.local/share}"
	[[ -f "$inst" ]] || { echo "No installer at $inst" >&2; return 4; }
	[[ -x "$bin" ]] || { echo "No built binary at $bin" >&2; return 4; }
	# Install the fresh binary first: if it cannot be installed, stop before wiping anything.
	echo "== local install: the bxos binary from dist/bxos =="
	if ! bash "$inst" binary --yes --force --binary "$bin" 2>&1; then
		# no sudo (or the installer stage failed): copy it where the installer would have
		# the same two files the installer writes: the compiled program and the launcher that gives it its own BoxLang home
		if ! { mkdir -p "${BXOS_BIN_DIR:-/usr/local/bin}" && cp -f "$bin" "${BXOS_BIN_DIR:-/usr/local/bin}/bxos-native" && bash "$inst" launcher > "${BXOS_BIN_DIR:-/usr/local/bin}/bxos" && chmod 755 "${BXOS_BIN_DIR:-/usr/local/bin}/bxos"; } 2>/dev/null; then
			echo "Could not install the binary (no sudo, and ${BXOS_BIN_DIR:-/usr/local/bin} is not writable); nothing was changed." >&2
			return 1
		fi
	fi
	local installed="${BXOS_BIN_DIR:-/usr/local/bin}/bxos"
	[[ -x "$installed" ]] || installed="$(command -v bxos || true)"
	[[ -n "$installed" ]] || { echo "No bxos binary to run after the install" >&2; return 1; }
	# Wipe config and Noctalia's live state and caches: the wizard starts fresh, settings.toml cannot keep pointing at an old
	# icon, and the thumbnails and community caches do not survive.
	echo "== local install: wiping config and Noctalia state/caches =="
	rm -rf "$cfg/noctalia" "$bxos_cfg/bxos"
	rm -rf "$state/noctalia" "$cache/noctalia"
	# `assets install` keeps files that already exist and the icon theme is rewritten only when its marker is stale, so remove
	# the plates, the app icons and the icon-theme marker this checkout owns. The stages below write the new SVGs.
	echo "== local install: refreshing the installed plates and icons =="
	rm -rf "$data/bxos/plates"
	rm -f "$data/icons/BxOS/.bxos-icons"
	rm -f "$data/icons/hicolor/scalable/apps/bxos.svg" "$data/icons/hicolor/scalable/apps/bxos-apps.svg"
	rm -f "$data"/icons/hicolor/*/apps/bxos.png
	# Deploy the SVG plates (the Boxy bar icon, the menu and grid) to ~/.local/share/bxos/plates/.
	echo "== local install: deploy SVG plates =="
	"$installed" assets install --yes 2>&1 || echo "warning: assets install skipped" >&2
	echo "== local install: apply the noctalia bar config =="
	"$installed" config apply noctalia --force --yes 2>&1 || echo "warning: config apply skipped (may already be clean or drifted)" >&2
	# Re-run the setup wizard (defaults, non-interactive); it also rewrites the BxOS icon theme whose marker was removed.
	echo "== local install: re-running the setup wizard =="
	"$installed" init --defaults --yes 2>&1 || echo "warning: wizard skipped (binary may not be on PATH yet)" >&2
	# Full restart so Noctalia drops its in-memory image cache.
	restart_desktop
}
# Provision this machine from the local checkout, with the exact binary and MatchBox just built. These are the same stages the
# web installer runs through bootstrap/install.sh; only the download/signature part is skipped (there is nothing to download).
setup_machine() {
	local inst="$root/bootstrap/install.sh" bin="$root/dist/bxos" installed="${BXOS_BIN_DIR:-/usr/local/bin}/bxos"
	[[ -f "$inst" ]] || { echo "No installer at $inst" >&2; return 4; }
	[[ -x "$bin" ]] || { echo "No built binary at $bin" >&2; return 4; }
	stage() { # LABEL CMD...
		local label="$1"; shift
		echo
		echo "== $label =="
		"$@" || { printf 'Machine setup failed at %s. dist/bxos is still ready; fix the problem and rerun this script.\n' "$label" >&2; return 1; }
	}
	stage "packages (bootstrap/install.sh packages)" bash "$inst" packages --yes || return $?
	# The branch, snapshot or stable MatchBox chosen above is installed the way the installer's summary suggests.
	stage "toolchains (with the MatchBox chosen above)" env BXOS_MATCHBOX_FILE="$mb" bash "$inst" toolchains --yes || return $?
	stage "the bxos binary from dist/bxos" bash "$inst" binary --yes --force --binary "$bin" || return $?
	stage "PATH in your shell files" bash "$inst" path --yes || return $?
	stage "the core apps" bash "$inst" core --yes || return $?
	if (( wizard )); then
		echo
		if (( wizard_defaults )); then
			stage "the setup wizard (defaults)" "$installed" init --defaults --yes || return $?
		elif [[ -t 0 && -t 1 ]]; then
			stage "the setup wizard" bash "$inst" wizard || return $?
		else
			echo "No terminal for the setup wizard. Run: bxos init"
		fi
	fi
}

(( build )) || { summary; exit 0; }
echo
echo "Building dist/bxos with $mb (usually about a second) ..."
MATCHBOX="$mb" "$root/scripts/dev-build.sh"
echo "Running smoke test ..."
"$root/dist/bxos" version
if (cd "$root/src" && "$mb" ../tests/init_plan_test.bxs >/dev/null); then echo "smoke test passed"; else echo "Smoke test failed; this machine was not set up" >&2; exit 1; fi
if (( setup )); then
	if (( local_mode )); then
		local_install || exit $?
	else
		setup_machine || exit $?
	fi
else
	echo
	echo "Machine setup skipped (--no-setup); dist/bxos is ready."
fi
echo
echo "Ready. Next:"
echo "  scripts/dev-build.sh            rebuild dist/bxos"
echo "  tests/run-all.sh                run every test"
echo "  tests/run-all.sh dist/bxos X   run the tests whose name contains X"
summary
