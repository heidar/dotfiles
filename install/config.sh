#!/usr/bin/env bash
# The config-only step: puts this repo's config in place for the current user.
# No sudo, no prompt, no network, nothing installed. Running it again changes nothing.
#
# Nothing a tool writes may land in this repo, so a tool's own config file is never a link into
# it. The files tools write to (~/.gitconfig, the shell's rc files, mise's config.toml) stay
# the machine's own, and the repo's config is pulled in from them:
#   git   ~/.gitconfig includes git/.gitconfig
#   bash  ~/.profile and ~/.bashrc source shell/env.sh; ~/.bashrc sources shell/interactive.bash
#   zsh   ~/.zshenv, ~/.zprofile and ~/.zshrc source shell/ (Mac)
#   mise  ~/.config/mise/conf.d/dotfiles.toml is a generated copy of mise/global.toml, beside the
#         machine's own ~/.config/mise/config.toml (which wins over it). A copy, not a link:
#         `mise use -g` edits the file that already declares a tool, so a link would let it
#         write into the repo.
# Machine-specific differences live in those untracked files and in ~/.gitconfig.local and
# ~/.config/dotfiles/local.env.
set -euo pipefail

DOTFILES_DIR=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
OS=${DOTFILES_OS:-$(uname -s)}

# link <src> <dest>: dest becomes a link to src; a file that was there is kept as dest.bak.<time>.
link() {
  local src=$1 dest=$2
  mkdir -p "$(dirname "$dest")"
  if [ -L "$dest" ] && [ "$(readlink "$dest")" = "$src" ]; then
    return 0
  fi
  if [ -e "$dest" ] || [ -L "$dest" ]; then
    if [ -L "$dest" ]; then
      rm "$dest"
    else
      mv "$dest" "$dest.bak.$(date +%s)"
    fi
  fi
  ln -s "$src" "$dest"
}

# drop_repo_link <dest>: remove dest if it is a link into this repo (what the old installer made).
drop_repo_link() {
  local dest=$1 target
  if [ -L "$dest" ]; then
    target=$(readlink "$dest")
    case $target in
      "$DOTFILES_DIR"/*) rm "$dest" ;;
    esac
  fi
}

# seed <src> <dest>: dest is a plain file the machine owns; copied from src only when absent.
seed() {
  local src=$1 dest=$2
  drop_repo_link "$dest"
  if [ ! -e "$dest" ]; then
    mkdir -p "$(dirname "$dest")"
    cp "$src" "$dest"
  fi
}

# ensure_block <file> <top|bottom> <id> <text>: keep a marked block of text in a file the
# machine owns. The block is replaced where it is, or added at the top or bottom. Nothing else in
# the file is touched, and nothing is written when the file is already right.
ensure_block() {
  local file=$1 where=$2 id=$3 text=$4
  local begin="# >>> dotfiles $id >>>" end="# <<< dotfiles $id <<<"
  local tmp
  tmp=$(mktemp)
  drop_repo_link "$file"
  [ -e "$file" ] || : >"$file"
  if grep -qxF "$begin" "$file"; then
    TEXT=$text awk -v b="$begin" -v e="$end" '
      $0 == b { print b; print ENVIRON["TEXT"]; print e; skip = 1; next }
      $0 == e { skip = 0; next }
      !skip
    ' "$file" >"$tmp"
  elif [ "$where" = top ]; then
    printf '%s\n%s\n%s\n' "$begin" "$text" "$end" >"$tmp"
    cat "$file" >>"$tmp"
  else
    cat "$file" >"$tmp"
    printf '%s\n%s\n%s\n' "$begin" "$text" "$end" >>"$tmp"
  fi
  # cat, not mv: keeps the file's mode and any link it is behind
  cmp -s "$tmp" "$file" || cat "$tmp" >"$file"
  rm -f "$tmp"
}

source_line() { # source_line <file>
  printf 'if [ -r "%s" ]; then . "%s"; fi' "$1" "$1"
}

# --- git ---------------------------------------------------------------------------------
# ~/.gitconfig stays the machine's own: `git config --global` and tools write there.
ensure_block "$HOME/.gitconfig" top git "$(printf '[include]\n\tpath = %s' "$DOTFILES_DIR/git/.gitconfig")"
link "$DOTFILES_DIR/git/.gitignore_global" "$HOME/.config/git/ignore"
drop_repo_link "$HOME/.gitignore_global"
# A machine that names a signing key signs its commits; one without commits unsigned.
if [ -n "$(git config --file "$HOME/.gitconfig" --includes --get user.signingkey || true)" ] &&
  [ -z "$(git config --file "$HOME/.gitconfig" --includes --get commit.gpgsign || true)" ]; then
  git config --file "$HOME/.gitconfig.local" commit.gpgsign true
fi

# --- shell environment: every kind of shell -------------------------------------------------
if [ "$OS" = Darwin ]; then
  env_line=$(source_line "$DOTFILES_DIR/shell/env.sh")
  ensure_block "$HOME/.zshenv" top env "$env_line"
  # /etc/zprofile reorders PATH on a login shell, so it is set again after it
  ensure_block "$HOME/.zprofile" top env "$env_line"
  ensure_block "$HOME/.zshrc" bottom interactive "$(source_line "$DOTFILES_DIR/shell/interactive.zsh")"
  drop_repo_link "$HOME/.zsh_plugins.txt"
else
  env_line=$(source_line "$DOTFILES_DIR/shell/env.sh")
  # At the top of ~/.bashrc, before the distribution's "not interactive, return": ssh runs
  # `bash -c` as a non-interactive shell that still reads it.
  ensure_block "$HOME/.bashrc" top env "$env_line"
  ensure_block "$HOME/.profile" top env "$env_line"
  [ ! -e "$HOME/.bash_profile" ] || ensure_block "$HOME/.bash_profile" top env "$env_line"
  # At the bottom, after the distribution's own aliases and prompt, which it undoes.
  ensure_block "$HOME/.bashrc" bottom interactive "$(source_line "$DOTFILES_DIR/shell/interactive.bash")"
fi

# --- mise ----------------------------------------------------------------------------------
# The tracked tool list is read beside the machine's own. It is a copy, rewritten when the
# tracked list changes; the machine's own tools go in ~/.config/mise/config.toml.
mise_dir=$HOME/.config/mise
drop_repo_link "$mise_dir/config.toml"
drop_repo_link "$mise_dir/conf.d/dotfiles.toml"
mkdir -p "$mise_dir/conf.d"
tmp=$(mktemp)
{
  echo "# Generated by install/config.sh from mise/global.toml; edits here are overwritten."
  echo "# This machine's own tools go in ~/.config/mise/config.toml, which wins over this file."
  echo
  cat "$DOTFILES_DIR/mise/global.toml"
} >"$tmp"
cmp -s "$tmp" "$mise_dir/conf.d/dotfiles.toml" || cat "$tmp" >"$mise_dir/conf.d/dotfiles.toml"
rm -f "$tmp"

# --- Neovim ----------------------------------------------------------------------------------
link "$DOTFILES_DIR/nvim/init.lua" "$HOME/.config/nvim/init.lua"

# --- Mac workstation config ------------------------------------------------------------------
if [ "$OS" = Darwin ]; then
  link "$DOTFILES_DIR/mise/default-npm-packages" "$HOME/.default-npm-packages"
  link "$DOTFILES_DIR/ghostty/config" "$HOME/.config/ghostty/config"
  # Zed rewrites its settings, so the machine gets its own copy to start from.
  seed "$DOTFILES_DIR/zed/settings.json" "$HOME/.config/zed/settings.json"
fi

# --- this repo's own commits ------------------------------------------------------------------
# Refuse commits that add a token or private key. A clone without .git (a tarball) has no hooks.
if [ -e "$DOTFILES_DIR/.git" ]; then
  git -C "$DOTFILES_DIR" config core.hooksPath .githooks
fi
