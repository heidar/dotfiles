#!/usr/bin/env zsh
# Interactive layer for zsh (the Mac's shell): prompt, history, fuzzy history search,
# suggestions as you type, syntax colours. It adds commands and never changes what a standard
# command does. Sourced from ~/.zshrc (see install/config.sh).

[[ -o interactive ]] || return 0

bindkey -e
export VISUAL="zed --wait"

# History: long, timestamped, deduplicated, shared between sessions
HISTSIZE=200000
SAVEHIST=$HISTSIZE
HISTFILE=${HISTFILE:-$HOME/.zsh_history}
setopt INC_APPEND_HISTORY_TIME HIST_IGNORE_ALL_DUPS HIST_REDUCE_BLANKS HIST_VERIFY HIST_IGNORE_SPACE SHARE_HISTORY

# Only a colour flag may be aliased
alias ls='ls -G'

# Completion
autoload -Uz compinit
compinit -C
_comp_options+=(globdots)
zstyle ':completion:*' menu select
zstyle ':completion::complete:*' gain-privileges 1

# Suggestions as you type (Homebrew's package, no plugin manager)
if [[ -n ${HOMEBREW_PREFIX:-} && -r $HOMEBREW_PREFIX/share/zsh-autosuggestions/zsh-autosuggestions.zsh ]]; then
  source "$HOMEBREW_PREFIX/share/zsh-autosuggestions/zsh-autosuggestions.zsh"
  bindkey '^F' autosuggest-accept
fi

# mise: per-project tool versions and env files
if (( $+commands[mise] )); then
  eval "$(mise activate zsh)"
fi

# fzf: Ctrl-R fuzzy history, Ctrl-T files, Alt-C directories. Colours are the terminal's own.
if (( $+commands[fzf] )); then
  export FZF_DEFAULT_OPTS="--color=16 --layout=reverse --border=rounded --height=40% --prompt='❯ ' --pointer='▸' --marker='✓' --info=inline"
  eval "$(fzf --zsh)"
fi

# Prompt, with the git branch. Not on a dumb terminal (an agent's shell): starship refuses to
# start there and says so.
if [[ ${TERM:-} != dumb ]] && (( $+commands[starship] )); then
  eval "$(starship init zsh)"
fi

# Syntax colours: must be loaded last
if [[ -n ${HOMEBREW_PREFIX:-} && -r $HOMEBREW_PREFIX/share/zsh-syntax-highlighting/zsh-syntax-highlighting.zsh ]]; then
  source "$HOMEBREW_PREFIX/share/zsh-syntax-highlighting/zsh-syntax-highlighting.zsh"
fi
