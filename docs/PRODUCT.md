# Product

Personal dotfiles: one command turns a fresh Mac into a set-up workstation, and keeps it that way when run again.

## For whom

One person, and the coding agents working on that person's machines. Agents read and change this repo, and they run in the shell environment it sets up.

## What it does

- Installs command-line tools and apps with Homebrew, and language runtimes with mise.
- Puts each tool's config in place: zsh, git, Neovim, Ghostty, Zed, mise.
- Applies macOS settings, Touch ID for sudo and Caps Lock as Control.
- Updates Homebrew and mise packages every night.

## Core flows

- **New Mac.** Clone, run `./install.sh`, work through `MANUAL_SETUP.md`, restart.
- **Change a setting.** Edit the file in the repo. A symlinked config takes effect at once; anything else needs `./install.sh` again.
- **Add a tool.** Add its config folder, a symlink line in `install.sh` and, if needed, a line in `homebrew/Brewfile`.

## Limits today

Mac only. A Linux machine is set up by hand.
