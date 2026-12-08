# BxOS shell setup for bash (managed by `bxos setup shell`; your own settings belong in ~/.bashrc).
HISTSIZE=50000
HISTFILESIZE=50000
HISTCONTROL=ignoreboth:erasedups
shopt -s histappend checkwinsize autocd 2>/dev/null

[[ -r /usr/share/bash-completion/bash_completion ]] && source /usr/share/bash-completion/bash_completion
command -v fzf >/dev/null && eval "$(fzf --bash)"
command -v zoxide >/dev/null && eval "$(zoxide init bash)"
# Starship prompt (the same prompt in every shell; config: ~/.config/starship.toml)
command -v starship >/dev/null && eval "$(starship init bash)"
# API keys: per-command loaders written by `bxos secrets` (no values in this file)
[ -r "${XDG_CONFIG_HOME:-$HOME/.config}/bxos/secrets.sh" ] && . "${XDG_CONFIG_HOME:-$HOME/.config}/bxos/secrets.sh"
# Java: jenv, set up by `bxos java setup` (no file, no change)
[ -r "${XDG_CONFIG_HOME:-$HOME/.config}/bxos/jenv.sh" ] && . "${XDG_CONFIG_HOME:-$HOME/.config}/bxos/jenv.sh"
# Maven and Gradle from SDKMAN, set by `bxos sdk` (no file, no change)
[ -r "${XDG_CONFIG_HOME:-$HOME/.config}/bxos/sdk.sh" ] && . "${XDG_CONFIG_HOME:-$HOME/.config}/bxos/sdk.sh"
