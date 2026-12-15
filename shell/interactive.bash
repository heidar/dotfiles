# shellcheck shell=bash
# For interactive bash: prompt, history, fuzzy history search. It adds commands and
# never changes what a standard command does. Sourced from ~/.bashrc (see install/config.sh).

case $- in
  *i*) ;;
  *) return 0 ;;
esac

# History: long, timestamped, deduplicated, written after every command. In its own file:
# Debian's stock ~/.bashrc sets HISTFILESIZE=2000 before this runs, and bash cuts
# ~/.bash_history down to that the moment it is set.
HISTFILE=$HOME/.bash_history_long
HISTSIZE=200000
HISTFILESIZE=200000
HISTCONTROL=ignoreboth:erasedups
HISTTIMEFORMAT='%F %T  '
shopt -s histappend checkwinsize
PROMPT_COMMAND="history -a${PROMPT_COMMAND:+; $PROMPT_COMMAND}"

# Standard commands stay standard: undo the colour aliases some distributions set for grep,
# and allow only a colour flag on ls.
unalias grep egrep fgrep 2>/dev/null || true
alias ls='ls --color=auto'

# mise: per-project tool versions and env files
if command -v mise >/dev/null 2>&1; then
  eval "$(mise activate bash)"
  # Activation wraps cd, pushd and popd in functions so it can act the moment the directory
  # changes. Standard commands stay standard: drop the wrappers. mise still updates the
  # environment at the next prompt, and its shims pick the right version in between.
  unset -f cd pushd popd
fi

# fzf: Ctrl-R fuzzy history, Ctrl-T files, Alt-C directories. Colours are the terminal's own.
if command -v fzf >/dev/null 2>&1; then
  export FZF_DEFAULT_OPTS="--color=16 --layout=reverse --border=rounded --height=40% --prompt='❯ ' --pointer='▸' --marker='✓' --info=inline"
  eval "$(fzf --bash)"
fi

# Prompt, with the git branch. Not on a dumb terminal (an agent's shell): starship refuses to
# start there and says so.
if [ "${TERM:-}" != dumb ] && command -v starship >/dev/null 2>&1; then
  eval "$(starship init bash)"
fi
