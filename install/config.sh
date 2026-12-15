#!/usr/bin/env bash
# The config-only step: puts this repo's config in place for the current user.
# No sudo, no prompt, no network, nothing installed. Running it again changes nothing.
#
# Nothing a tool writes may land in this repo, so a tool's own config file is never a link into
# it. The files tools write to (~/.gitconfig, the shell's rc files, mise's config.toml) stay
# the machine's own, and the repo's config is pulled in from them:
#   git   ~/.gitconfig includes git/.gitconfig (and, on the Mac, git/lfs.gitconfig); the ignore
#         rules are a marked block in ~/.config/git/ignore beside the machine's own rules
#   bash  ~/.profile and ~/.bashrc source shell/env.sh; ~/.bashrc sources shell/interactive.bash
#   zsh   ~/.zshenv, ~/.zprofile and ~/.zshrc source shell/ (Mac)
#   mise  ~/.config/mise/conf.d/dotfiles.toml is a generated copy of mise/global.toml, beside the
#         machine's own ~/.config/mise/config.toml (which wins over it). A copy, not a link:
#         `mise use -g` edits the file that already declares a tool, so a link would let it
#         write into the repo.
# Machine-specific differences live in those untracked files and in ~/.gitconfig.local and
# ~/.config/dotfiles/local.env.
#
# A machine set up by the old installer has links into an older checkout, possibly in another
# directory. Those are replaced by plain files before anything is written to them.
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

# drop_legacy_link <dest> <path>: remove dest if it is a link to a file the old installer linked
# from a checkout of this repo: <path> relative to the checkout, in any directory.
drop_legacy_link() {
  local dest=$1 path=$2 target
  [ -L "$dest" ] || return 0
  target=$(readlink "$dest")
  case $target in
    */"$path" | "$path") rm "$dest" ;;
  esac
}

# seed <src> <dest>: dest is a plain file the machine owns; copied from src only when absent.
# A link in its place (the old installer's) becomes a file with the content it showed.
seed() {
  local src=$1 dest=$2 tmp
  if [ -L "$dest" ]; then
    if [ -f "$dest" ]; then
      tmp=$(mktemp)
      cat "$dest" >"$tmp"
      rm "$dest"
      cat "$tmp" >"$dest"
      rm -f "$tmp"
    else
      rm "$dest"
    fi
  fi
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
    # the block starts on its own line even when the file's last line has no newline
    if [ -s "$file" ] && [ -n "$(tail -c 1 "$file")" ]; then echo >>"$tmp"; fi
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
# ~/.gitconfig stays the machine's own: `git config --global` and tools write there. Includes
# come first, so anything the machine sets itself wins.
signing_file=$HOME/.config/dotfiles/signing.gitconfig
git_includes=$(printf '[include]\n\tpath = %s\n\tpath = %s' "$signing_file" "$DOTFILES_DIR/git/.gitconfig")
if [ "$OS" = Darwin ]; then
  # Git LFS is installed on the Mac only; its filter is required, so Debian must not get it.
  git_includes=$(printf '%s\n\tpath = %s' "$git_includes" "$DOTFILES_DIR/git/lfs.gitconfig")
fi
drop_legacy_link "$HOME/.gitconfig" git/.gitconfig
ensure_block "$HOME/.gitconfig" top git "$git_includes"

# A machine that names a signing key signs its commits; one without commits unsigned. This is
# decided on every run: the file turning signing on exists only while a key is named, and it is
# included before everything else, so a commit.gpgsign the machine sets itself wins.
mkdir -p "$(dirname "$signing_file")"
if [ -n "$(git config --file "$HOME/.gitconfig" --includes --get user.signingkey || true)" ]; then
  tmp=$(mktemp)
  printf '# Generated by install/config.sh: a signing key is named, so sign commits.\n[commit]\n\tgpgsign = true\n' >"$tmp"
  cmp -s "$tmp" "$signing_file" || cat "$tmp" >"$signing_file"
  rm -f "$tmp"
else
  rm -f "$signing_file"
fi

# Ignore rules: git's default file, with the tracked rules as a block beside the machine's own.
drop_legacy_link "$HOME/.gitignore_global" git/.gitignore_global
drop_legacy_link "$HOME/.config/git/ignore" git/.gitignore_global
mkdir -p "$HOME/.config/git"
ensure_block "$HOME/.config/git/ignore" bottom ignore "$(cat "$DOTFILES_DIR/git/.gitignore_global")"

# --- shell environment: every kind of shell -------------------------------------------------
env_line=$(source_line "$DOTFILES_DIR/shell/env.sh")
if [ "$OS" = Darwin ]; then
  drop_legacy_link "$HOME/.zshrc" zsh/.zshrc
  drop_legacy_link "$HOME/.zsh_plugins.txt" zsh/.zsh_plugins.txt
  ensure_block "$HOME/.zshenv" top env "$env_line"
  # /etc/zprofile reorders PATH on a login shell, so it is set again after it
  ensure_block "$HOME/.zprofile" top env "$env_line"
  ensure_block "$HOME/.zshrc" bottom interactive "$(source_line "$DOTFILES_DIR/shell/interactive.zsh")"
else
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
drop_legacy_link "$mise_dir/config.toml" mise/config.toml
drop_legacy_link "$mise_dir/conf.d/dotfiles.toml" mise/global.toml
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
