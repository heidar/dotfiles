# dotfiles

Personal macOS dotfiles. Tested on Apple Silicon.

## Prerequisites

- macOS (Apple Silicon)
- Internet connection (Homebrew and packages will be downloaded)
- Signed in to the App Store app (Xcode is installed via `mas`; `brew bundle` fails otherwise)
- Tailscale connected (required for Claude Code install — skipped if unavailable)

## Install

```sh
git clone https://github.com/heidar/dotfiles.git ~/Code/heidar/dotfiles
cd ~/Code/heidar/dotfiles
./install.sh
```

## What gets installed

- **Homebrew** packages from `homebrew/Brewfile` (CLI tools + GUI apps)
- **TouchID** for sudo (via `sudo_local`, survives macOS updates)
- **mise** config symlinked to `~/.config/mise/config.toml` (node, python, ruby, terraform, awscli)
- **macOS defaults** from `install/macos.sh`
- **Caps Lock → Control** remapped via a LaunchAgent (persists across reboots)
- **Automatic Homebrew updates** via a LaunchAgent (daily 03:00: brew, mise, antidote; log in `~/Library/Logs/brew-maint.log`)
- **Claude Code** installed to `~/.local/bin/claude` (requires Tailscale)
- **Symlinks**: `~/.zshrc`, `~/.zsh_plugins.txt`, `~/.gitconfig`, `~/.gitignore_global`, `~/.config/nvim/init.lua`, `~/.config/mise/config.toml`, `~/.default-npm-packages`, `~/.config/ghostty/config`, `~/.config/zed/settings.json`

After `install.sh` completes, work through [`MANUAL_SETUP.md`](MANUAL_SETUP.md) for settings that can't be scripted, then restart.

## Post-install

Set git identity and signing key in `~/.gitconfig.local`:

```gitconfig
[user]
    name = Your Name
    email = you@example.com
    signingkey = ~/.ssh/git_signing
```

Commits are signed with a dedicated, passphrase-less SSH key that is only used for signing, so agents can commit without prompts. Create it and register it with GitHub as a **signing** key (not an auth key):

```sh
ssh-keygen -t ed25519 -f ~/.ssh/git_signing -N "" -C "git signing ($(hostname -s))"
echo "you@example.com $(cut -d' ' -f1,2 ~/.ssh/git_signing.pub)" > ~/.ssh/allowed_signers
gh auth refresh -s admin:ssh_signing_key
gh ssh-key add ~/.ssh/git_signing.pub --type signing --title "$(hostname -s) signing"
```
