# Architecture

## Parts

- `install.sh`: the only entry point, in bash. Runs every step in order, each safe to repeat: Xcode tools, Homebrew, Touch ID for sudo, `brew bundle`, mise, macOS settings, LaunchAgents, symlinks, Syncthing, Claude Code.
- `homebrew/Brewfile`: every package and app. Removing a line does not uninstall it.
- `mise/config.toml`: language runtimes, installed globally. `mise/default-npm-packages`: npm packages installed with each Node version.
- `install/macos.sh`: macOS settings, hostname, power, firewall. Needs sudo.
- `install/*.plist`: LaunchAgents, copied into `~/Library/LaunchAgents`: nightly package updates at 03:00, and the Caps Lock remap at login.
- One folder per tool (`zsh/`, `git/`, `nvim/`, `ghostty/`, `zed/`): its config.

## How config reaches the machine

Each config file is symlinked from the home directory into this repo. An edit in the repo is live at once. A tool that writes to its own config in the home directory writes into this repo.

Per-machine git identity and the signing key are in `~/.gitconfig.local`, which is not tracked.

## Shell

zsh, set up in `zsh/.zshrc`. That one file holds the environment (Homebrew, mise, PATH) and the interactive setup (prompt, plugins, aliases, fzf, zoxide), so only an interactive zsh gets either.

## External services

- Homebrew and the Mac App Store: packages and apps.
- mise: downloads runtimes.
- GitHub: hosts the repo; `gh` is git's credential helper.
- claude.ai: the Claude Code installer.
- lazy.nvim and antidote: fetch Neovim and zsh plugins from GitHub on first use.
