#!/usr/bin/env bash
# Sets the Mac's hostname, but only when the machine's own settings name one:
# DOTFILES_HOSTNAME in ~/.config/dotfiles/local.env (untracked). Needs sudo.
set -euo pipefail

LOCAL_ENV=$HOME/.config/dotfiles/local.env
DOTFILES_HOSTNAME=
if [ -r "$LOCAL_ENV" ]; then
  # shellcheck source=/dev/null
  . "$LOCAL_ENV"
fi

if [ -z "$DOTFILES_HOSTNAME" ]; then
  echo "  -> No hostname in $LOCAL_ENV, leaving it as it is."
  exit 0
fi

echo "  -> Setting hostname to $DOTFILES_HOSTNAME..."
sudo scutil --set ComputerName "$DOTFILES_HOSTNAME"
sudo scutil --set HostName "$DOTFILES_HOSTNAME"
sudo scutil --set LocalHostName "$DOTFILES_HOSTNAME"
sudo defaults write /Library/Preferences/SystemConfiguration/com.apple.smb.server NetBIOSName -string "$DOTFILES_HOSTNAME"
