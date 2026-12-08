# BxOS shell setup for fish (managed by `bxos setup shell`; your own settings belong in ~/.config/fish/config.fish).
# Fish has autosuggestions, syntax highlighting and completions built in.
if status is-interactive
	command -q fzf; and fzf --fish | source
	command -q zoxide; and zoxide init fish | source
	# Starship prompt (the same prompt in every shell; config: ~/.config/starship.toml)
	command -q starship; and starship init fish | source
end
# API keys: per-command loaders written by `bxos secrets` (no values in this file)
set -l bxc_cfg $HOME/.config; set -q XDG_CONFIG_HOME; and set bxc_cfg $XDG_CONFIG_HOME
test -r "$bxc_cfg/bxos/secrets.fish"; and source "$bxc_cfg/bxos/secrets.fish"
test -r "$bxc_cfg/bxos/jenv.fish"; and source "$bxc_cfg/bxos/jenv.fish"
test -r "$bxc_cfg/bxos/sdk.fish"; and source "$bxc_cfg/bxos/sdk.fish"
