# dotfiles

Personal dotfiles for macOS (Apple Silicon) and Debian 13. One command sets a machine up, and is safe to run again. How the repo works and how to change it: [`AGENTS.md`](AGENTS.md).

## Install on a Mac

Sign in to the App Store app first (Xcode comes from it), then:

```sh
git clone https://github.com/heidar/dotfiles.git ~/Code/heidar/dotfiles
cd ~/Code/heidar/dotfiles
./install.sh
```

It asks for sudo. Afterwards, work through [Mac: by hand](#mac-by-hand), then restart.

## Install on Debian 13

Once, as root: the prerequisites (Node needs `libatomic1`), security updates, and lingering, so the nightly update runs while you are logged out:

```sh
apt install git curl libatomic1 unattended-upgrades
loginctl enable-linger <you>
```

Then, as your own user:

```sh
git clone https://github.com/heidar/dotfiles.git ~/dotfiles
cd ~/dotfiles
./install.sh
```

It uses no sudo and installs no system package. Start a new shell when it finishes.

## What you get

- **Tools** on the `PATH` of every shell, `ssh <machine> <command>` included: Node, Python, `uv`, `rg`, `fd`, `jq`, `gh`, `fzf`, `starship`, `nvim` and `tmux` from mise, and omp, the coding agent.
- **Shell**: a prompt with the git branch, Ctrl-R fuzzy history, long history. No standard command is changed; the only alias is a colour flag on `ls`.
- **Git and Neovim config**, close to the defaults. Neovim has no plugins.
- **Updates** every night at 03:00.
- **Mac only**: the apps in `homebrew/Brewfile`, Touch ID for sudo, macOS settings, Caps Lock as Control, zsh suggestions and syntax colours, Ghostty and Zed config.

## This machine's own settings

Nothing a tool writes on a machine lands in this repo. Each machine keeps its differences in its own untracked files:

| File | Holds |
|---|---|
| `~/.gitconfig.local` | Git identity and signing |
| `~/.gitconfig` | Anything `git config --global` or a tool such as `gh` writes |
| `~/.bashrc`, `~/.zshrc` | The machine's own shell lines, outside the marked `dotfiles` blocks |
| `~/.config/mise/config.toml` | Tools this machine wants everywhere, beyond the shared list |
| `~/.config/dotfiles/local.env` | Mac only: `DOTFILES_HOSTNAME=<name>` to have the installer set the hostname |

## Git identity and signing

Set the identity in `~/.gitconfig.local`:

```gitconfig
[user]
    name = Your Name
    email = you@example.com
```

Commits are unsigned unless the machine says otherwise. To sign, create a passphrase-less SSH key used only for signing, so agents can commit without prompts, and register it with GitHub as a **signing** key:

```sh
ssh-keygen -t ed25519 -f ~/.ssh/git_signing -N "" -C "git signing ($(hostname -s))"
echo "you@example.com $(cut -d' ' -f1,2 ~/.ssh/git_signing.pub)" > ~/.ssh/allowed_signers
gh auth refresh -s admin:ssh_signing_key
gh ssh-key add ~/.ssh/git_signing.pub --type signing --title "$(hostname -s) signing"
```

Then add to `~/.gitconfig.local`:

```gitconfig
[user]
    signingkey = ~/.ssh/git_signing
[commit]
    gpgsign = true
```

## Mac: by hand

Settings the installer cannot script.

System Settings:

- **Apple ID**: Focus → Share across devices off
- **Displays**: Night Shift from sunset to sunrise at 40%; Universal Control off (Advanced)
- **General → AirDrop & Handoff**: AirPlay Receiver off
- **Sound**: alert sound Crystal
- **Control Center**: clock shows the time only; hide Battery, WiFi, Spotlight and Input Sources from the menu bar
- **Desktop & Stage Manager**: Show items on desktop off; iPhone Widgets off
- **Siri & Spotlight**: Help Apple improve search off; Search Results → Clipboard on
- **Lock Screen**: require password 1 minute after the screen saver begins
- **Touch ID & Password**: Touch ID only for unlocking the Mac
- **Privacy & Security**: FileVault on (the installer warns when it is off)

Elsewhere:

- **Dock**: remove every app icon, leaving Finder and Trash
- **Desktop**: long-press → Edit Widgets → remove all widgets
- **1Password**: turn on its SSH agent, add the SSH keys, put the public keys in `~/.ssh/`, and set `IdentityAgent` and per-host `IdentityFile` in `~/.ssh/config`
- **TextEdit**, only if the installer printed "skipped TextEdit settings": plain text for new documents, Menlo Regular 13 as the plain text font, UTF-8 for opening and saving
