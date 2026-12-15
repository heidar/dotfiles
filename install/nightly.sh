#!/usr/bin/env bash
# Debian: the nightly update, as a systemd user timer. The counterpart of the Mac's LaunchAgent.
# No sudo: the units live in the user's own ~/.config/systemd/user.
#
# A user timer runs while the user is logged out only when lingering is on for that user.
# Turning it on needs root, so this says so when it is off and names the command.
set -euo pipefail

DOTFILES_DIR=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
units=$HOME/.config/systemd/user
timer=dotfiles-update.timer
me=$(id -un)

mkdir -p "$units" "$HOME/.local/state/dotfiles"
for unit in dotfiles-update.service "$timer"; do
  cmp -s "$DOTFILES_DIR/install/$unit" "$units/$unit" 2>/dev/null || cat "$DOTFILES_DIR/install/$unit" >"$units/$unit"
done

# enable only links the timer in; it works with no user session running (a container, a first
# login over ssh). Starting it needs the user's manager, which may not be there yet.
systemctl --user enable "$timer" >/dev/null
if systemctl --user daemon-reload 2>/dev/null && systemctl --user start "$timer" 2>/dev/null; then
  echo "The nightly update is on: see systemctl --user list-timers. Its log: ~/.local/state/dotfiles/update.log"
else
  echo "The nightly update is set up, and starts at your next login (no user session is running now)."
fi

if [ "$(loginctl show-user "$me" --property=Linger --value 2>/dev/null || true)" != yes ]; then
  echo "Lingering is off for $me, so the nightly update runs only while you are logged in."
  echo "To run it while logged out, turn lingering on, as root:  loginctl enable-linger $me"
fi
