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

# What the service runs, as this machine has it: the mise found now (install.sh has just made
# sure there is one), and the tools in mise/global.toml, so that nothing else is upgraded.
mise_bin=$(command -v mise)
tools=$(sed -n '/^\[tools\]/,/^\[/p' "$DOTFILES_DIR/mise/global.toml" | sed -nE 's/^"?([A-Za-z0-9_.:/-]+)"?[[:space:]]*=.*/\1/p' | paste -s -d ' ' -)

mkdir -p "$units/timers.target.wants" "$HOME/.config/dotfiles" "$HOME/.local/state/dotfiles"
tmp=$(mktemp)
printf 'MISE_BIN=%s\nTOOLS="%s"\n' "$mise_bin" "$tools" >"$tmp"
cmp -s "$tmp" "$HOME/.config/dotfiles/update.env" 2>/dev/null || cat "$tmp" >"$HOME/.config/dotfiles/update.env"
rm -f "$tmp"
for unit in dotfiles-update.service "$timer"; do
  cmp -s "$DOTFILES_DIR/install/$unit" "$units/$unit" 2>/dev/null || cat "$DOTFILES_DIR/install/$unit" >"$units/$unit"
done

# Enabling a timer is a link into timers.target.wants. It is made here, not by `systemctl --user
# enable`, which on a booted machine asks the user's manager over a bus that a login by `su -`
# may not have. The manager is told, and the timer started, only when it can be reached.
ln -sfn "$units/$timer" "$units/timers.target.wants/$timer"
if systemctl --user daemon-reload 2>/dev/null && systemctl --user start "$timer" 2>/dev/null; then
  echo "The nightly update is on: see systemctl --user list-timers. Its log: ~/.local/state/dotfiles/update.log"
else
  echo "The nightly update is set up, and starts at your next login (no user session is running now)."
fi

if [ "$(loginctl show-user "$me" --property=Linger --value 2>/dev/null || true)" != yes ]; then
  echo "Lingering is off for $me, so the nightly update runs only while you are logged in."
  echo "To run it while logged out, turn lingering on, as root:  loginctl enable-linger $me"
fi
