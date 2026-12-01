# BxRig: the folders of BxRig and its toolchains on PATH, for bash and zsh (managed by `bxrig setup path`).
# Your own settings belong in your rc file, not here. A folder that does not exist (yet) is skipped.
_bxrig_path_add() {
	[ -d "$1" ] || return 0
	case ":$PATH:" in
		*":$1:"*) ;;
		*) PATH="$1:$PATH" ;;
	esac
}
_bxrig_path_add "${BXRIG_BIN_DIR:-$HOME/.local/bin}"
_bxrig_path_add "${MVM_HOME:-$HOME/.mvm}/bin"
_bxrig_path_add "${BVM_HOME:-$HOME/.bvm}/bin"
_bxrig_path_add "${BVM_HOME:-$HOME/.bvm}/current/bin"
_bxrig_path_add "${CARGO_HOME:-$HOME/.cargo}/bin"
_bxrig_path_add "$HOME/.boxlang/bin"
unset -f _bxrig_path_add 2>/dev/null
export PATH
