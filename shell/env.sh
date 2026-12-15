# shellcheck shell=bash
# Base layer: the environment every shell gets, interactive or not. Sourced from the shell's
# startup files (see install/config.sh); never executed. Works in bash and zsh.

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
  # curl is keg-only (macOS ships its own); prefer Homebrew's newer build
  _dotfiles_prepend "$HOMEBREW_PREFIX/opt/curl/bin"
fi

# Tools installed by mise: shims work in shells that never run `mise activate`.
_dotfiles_prepend "${MISE_DATA_DIR:-${XDG_DATA_HOME:-$HOME/.local/share}/mise}/shims"
_dotfiles_prepend "$HOME/.local/bin"
export PATH

export EDITOR=nvim

unset -f _dotfiles_prepend
