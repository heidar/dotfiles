# shellcheck shell=bash
# The environment every shell gets, interactive or not. Sourced from the shell's startup files
# (see install/config.sh); never executed. For bash and zsh: a plain sh that reads ~/.profile
# stops here, since the syntax below would end its session.
[ -n "${BASH_VERSION:-}${ZSH_VERSION:-}" ] || return 0

# Put a directory first on PATH, once.
_dotfiles_prepend() {
  local p=":${PATH}:"
  p=${p//":$1:"/:}
  p=${p#:}
  p=${p%:}
  PATH="$1${p:+:$p}"
}

# Homebrew (Mac): set again on every source, since a login shell's /etc/zprofile reorders PATH.
if [ -x /opt/homebrew/bin/brew ]; then
  eval "$(/opt/homebrew/bin/brew shellenv)"
fi

# Tools installed by mise: shims work in shells that never run `mise activate`.
_dotfiles_prepend "${MISE_DATA_DIR:-${XDG_DATA_HOME:-$HOME/.local/share}/mise}/shims"
_dotfiles_prepend "$HOME/.local/bin"
export PATH

export EDITOR=nvim

unset -f _dotfiles_prepend
