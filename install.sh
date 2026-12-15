#!/usr/bin/env bash
# Sets up this machine. Safe to run again.
#   Debian: tools, config, omp and a nightly update, for the current user. No sudo. Needs git,
#           curl and libatomic1 installed first (install/prereqs.sh checks).
#   Mac:    the same, plus apps, macOS settings and LaunchAgents. Asks for sudo.
# To put only the config in place (no sudo, no installs): install/config.sh
set -euo pipefail

DOTFILES_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
OS="$(uname -s)"

export PATH="$HOME/.local/bin:$PATH"

# mise installs the command-line tools and language runtimes on both systems.
install_tools() {
  echo "==> Installing tools with mise..."
  # From the home directory, so only the machine-wide list is installed, not this repo's linters
  (cd "$HOME" && mise install --yes)
}

if [ "$OS" = Linux ]; then
  bash "$DOTFILES_DIR/install/prereqs.sh"

  echo "==> Installing mise..."
  if ! command -v mise >/dev/null 2>&1; then
    curl -fsSL https://mise.run | sh
  fi

  echo "==> Putting config in place..."
  bash "$DOTFILES_DIR/install/config.sh"

  install_tools

  echo "==> Installing omp..."
  bash "$DOTFILES_DIR/install/omp.sh"

  echo "==> Setting up the nightly update..."
  bash "$DOTFILES_DIR/install/nightly.sh"

  echo
  echo "Install complete! Start a new shell (or log in again) to pick up the environment."
  exit 0
fi

if [ "$OS" != Darwin ]; then
  echo "install.sh: unsupported system: $OS" >&2
  exit 1
fi

# Config first: it needs nothing installed below, so a download that fails further down still
# leaves a working shell and git.
echo "==> Putting config in place..."
bash "$DOTFILES_DIR/install/config.sh"

echo "==> Installing Homebrew..."
if ! command -v brew >/dev/null 2>&1; then
  /bin/bash -c "$(curl -fsSL https://raw.githubusercontent.com/Homebrew/install/HEAD/install.sh)"
fi

# Ensure Homebrew is in PATH for the rest of this script (needed on Apple Silicon fresh installs)
eval "$(/opt/homebrew/bin/brew shellenv)"

echo "==> Updating Homebrew..."
brew update

echo "==> Enabling TouchID for sudo..."
# sudo_local survives macOS updates
SUDO_LOCAL="/etc/pam.d/sudo_local"
if ! grep -q "pam_tid" "$SUDO_LOCAL" 2>/dev/null; then
  sudo tee "$SUDO_LOCAL" >/dev/null <<'PAM'
# sudo_local: local config which survives system updates and is included by sudo
auth       sufficient     pam_tid.so
PAM
  echo "TouchID sudo enabled."
else
  echo "TouchID sudo already configured."
fi

echo "==> Installing packages from Brewfile..."
brew bundle --file="$DOTFILES_DIR/homebrew/Brewfile" --force

install_tools

bash "$DOTFILES_DIR/install/macos.sh"

# LaunchAgents: the nightly update, and Caps Lock as Control
install_agent() {
  local label dest
  label="$(basename "$1" .plist)"
  dest="$HOME/Library/LaunchAgents/$label.plist"
  cp "$1" "$dest"
  # launchd refuses to load plists carrying the quarantine xattr
  xattr -d com.apple.quarantine "$dest" 2>/dev/null || true
  launchctl bootout "gui/$(id -u)/$label" 2>/dev/null || true
  launchctl bootstrap "gui/$(id -u)" "$dest"
}

echo "==> Installing LaunchAgents..."
mkdir -p ~/Library/LaunchAgents
install_agent "$DOTFILES_DIR/install/com.user.brew-maint.plist"
install_agent "$DOTFILES_DIR/install/com.user.keyremap.plist"

echo "==> Starting Syncthing..."
brew services start syncthing 2>/dev/null || true

echo "==> Installing omp..."
bash "$DOTFILES_DIR/install/omp.sh"

echo
echo "Install complete! Restart for all changes to take effect."
