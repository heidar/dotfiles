#!/usr/bin/env bash
# Sets up this machine. Safe to run again.
#   Debian: the base and interactive layers. No sudo, nothing personal. Needs git and curl.
#   Mac:    all three layers, plus apps, macOS settings and LaunchAgents. Asks for sudo.
# To put only the config in place (no sudo, no installs): install/config.sh
set -euo pipefail

DOTFILES_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
OS="$(uname -s)"

export PATH="$HOME/.local/bin:$PATH"

# mise installs the command-line tools and language runtimes on both systems (ADR 0001).
install_tools() {
  echo "==> Installing tools with mise..."
  # From the home directory, so only the machine-wide list is installed, not this repo's linters
  (cd "$HOME" && mise install --yes)
}

if [ "$OS" = Linux ]; then
  # --------------------------------------
  # Debian: base and interactive layers, as the current user
  # --------------------------------------
  for tool in git curl; do
    command -v "$tool" >/dev/null 2>&1 || {
      echo "install.sh: $tool is needed first (apt install $tool)." >&2
      exit 1
    }
  done

  echo "==> Installing mise..."
  if ! command -v mise >/dev/null 2>&1; then
    curl -fsSL https://mise.run | sh
  fi

  echo "==> Putting config in place..."
  bash "$DOTFILES_DIR/install/config.sh"

  install_tools

  echo
  echo "Install complete! Start a new shell (or log in again) to pick up the environment."
  exit 0
fi

if [ "$OS" != Darwin ]; then
  echo "install.sh: unsupported system: $OS" >&2
  exit 1
fi

# --------------------------------------
# Mac paths
# --------------------------------------
BREWFILE="$DOTFILES_DIR/homebrew/Brewfile"
MACOS_SCRIPT="$DOTFILES_DIR/install/macos.sh"
BREW_PLIST="$DOTFILES_DIR/install/com.user.brew-maint.plist"

# --------------------------------------
# 1. Xcode Command Line Tools
# --------------------------------------
echo "==> Installing Xcode CLI tools..."
if ! xcode-select -p >/dev/null 2>&1; then
  xcode-select --install || true
fi

# --------------------------------------
# 2. Homebrew
# --------------------------------------
echo "==> Installing Homebrew..."
if ! command -v brew >/dev/null 2>&1; then
  /bin/bash -c "$(curl -fsSL https://raw.githubusercontent.com/Homebrew/install/HEAD/install.sh)"
fi

# Ensure Homebrew is in PATH for the rest of this script (needed on Apple Silicon fresh installs)
eval "$(/opt/homebrew/bin/brew shellenv)"

echo "==> Updating Homebrew..."
brew update

# --------------------------------------
# 3. TouchID for sudo (survives macOS updates via sudo_local)
# --------------------------------------
echo "==> Enabling TouchID for sudo..."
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

# --------------------------------------
# 4. Install packages from Brewfile
# --------------------------------------
echo "==> Installing packages from Brewfile..."
brew bundle --file="$BREWFILE" --force

# --------------------------------------
# 5. Config (shell, git, mise, Neovim, Ghostty, Zed), then the tools it lists
# --------------------------------------
echo "==> Putting config in place..."
bash "$DOTFILES_DIR/install/config.sh"
install_tools

# --------------------------------------
# 6. Apply macOS defaults
# --------------------------------------
echo "==> Applying macOS defaults..."
bash "$MACOS_SCRIPT"

# --------------------------------------
# 7. LaunchAgents (Homebrew auto-update, Caps Lock → Control)
# --------------------------------------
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
install_agent "$BREW_PLIST"
install_agent "$DOTFILES_DIR/install/com.user.keyremap.plist"

# --------------------------------------
# 8. Start services
# --------------------------------------
echo "==> Starting Syncthing..."
brew services start syncthing 2>/dev/null || true

# --------------------------------------
# 9. Claude (requires Tailscale — skip if unavailable)
# --------------------------------------
echo "==> Installing Claude..."
if [[ -f ~/.local/bin/claude ]]; then
  echo "Claude already installed, skipping."
else
  curl -fsSL https://claude.ai/install.sh | bash || echo "Claude install failed (Tailscale required?) — skipping."
fi

# --------------------------------------
echo
echo "Install complete! Restart for all changes to take effect."
