# BxRig: the folders of BxRig and its toolchains on PATH, for fish (managed by `bxrig setup path`).
# Your own settings belong in ~/.config/fish/config.fish. A folder that does not exist (yet) is skipped.
set -l bxp_bin $HOME/.local/bin; set -q BXRIG_BIN_DIR; and set bxp_bin $BXRIG_BIN_DIR
set -l bxp_mvm $HOME/.mvm; set -q MVM_HOME; and set bxp_mvm $MVM_HOME
set -l bxp_bvm $HOME/.bvm; set -q BVM_HOME; and set bxp_bvm $BVM_HOME
set -l bxp_cargo $HOME/.cargo; set -q CARGO_HOME; and set bxp_cargo $CARGO_HOME
for d in $bxp_bin $bxp_mvm/bin $bxp_bvm/bin $bxp_bvm/current/bin $bxp_cargo/bin $HOME/.boxlang/bin
	test -d $d; and fish_add_path -g $d
end
