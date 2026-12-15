# dotfiles

Personal dotfiles for macOS (Apple Silicon) and Debian 13.

The setup is three layers:

| Layer | Machines | Holds |
|---|---|---|
| Base | Every machine | Environment, git config, Node, Python, core command-line tools |
| Interactive | Every machine | Prompt, fuzzy history search, history, editor config |
| Workstation | Mac only | Apps, macOS settings, LaunchAgents, Touch ID, hostname |

## Install on a Mac

You need:

- macOS on Apple Silicon and an internet connection
- to be signed in to the App Store app (Xcode is installed via `mas`; `brew bundle` fails otherwise)

```sh
git clone https://github.com/heidar/dotfiles.git ~/Code/heidar/dotfiles
cd ~/Code/heidar/dotfiles
./install.sh
```

It asks for sudo. Afterwards, work through [`MANUAL_SETUP.md`](MANUAL_SETUP.md) for settings that can't be scripted, then restart.

## Install on Debian 13

You need `git`, `curl` and `libatomic1` (Node 26 needs that library). Install them once, as root, together with `unattended-upgrades`, which keeps the machine's security updates coming (the setup does not check for it):

```sh
apt install git curl libatomic1 unattended-upgrades
```

Then, as your own user:

```sh
git clone https://github.com/heidar/dotfiles.git ~/dotfiles
cd ~/dotfiles
./install.sh
```

It uses no sudo and installs no app or system package. If a prerequisite is missing, it stops before changing anything and names the package. The login shell stays bash. Start a new shell when it finishes.

The nightly update is a systemd user timer, which runs while you are logged out only when lingering is on for your user. If it is off, `./install.sh` says so and names the command: `loginctl enable-linger <you>`, as root.

## What gets installed

On every machine:

- **Command-line tools and runtimes** from `mise/global.toml`, installed by mise: Node, Python, `uv`, `rg`, `fd`, `jq`, `gh`, `fzf`, `starship`, `nvim`, `tmux`. A new release of any of them is installed only once it is 7 days old. They are on the `PATH` of every shell, including `bash -c` and `ssh <machine> <command>`.
- **omp**, the coding agent, from omp's own installer into `~/.local/bin/omp` (a copy already there is left as it is). It keeps itself up to date.
- **Shell setup** that adds commands and never changes a standard one: a prompt with the git branch, Ctrl-R fuzzy history search, long shared history. The only alias is a colour flag on `ls`.
- **Git config** from `git/.gitconfig` and **Neovim config** from `nvim/init.lua` (no plugins, nothing downloaded).

On Debian as well:

- **Nightly updates** by a systemd user timer (daily 03:00: mise itself and its tools; log in `~/.local/state/dotfiles/update.log`)

On the Mac as well:

- **Homebrew** apps and Mac-only packages from `homebrew/Brewfile`
- **Touch ID** for sudo (via `sudo_local`, survives macOS updates)
- **macOS defaults** from `install/macos.sh`
- **Caps Lock → Control**, remapped by a LaunchAgent
- **Nightly updates** by a LaunchAgent (daily 03:00: brew, mise; log in `~/Library/Logs/brew-maint.log`)
- **zsh** with suggestions as you type and syntax colours
- **Ghostty and Zed config**

To put only the config in place, with no sudo and no installs, run `install/config.sh`. It is safe to repeat.

## This machine's own settings

Nothing a tool writes on a machine lands in this repo. The files tools write to stay the machine's own, and the repo's config is pulled in from them. Each machine keeps its differences in these untracked files:

| File | Holds |
|---|---|
| `~/.gitconfig.local` | Git identity and, if the machine signs commits, its signing key |
| `~/.gitconfig` | Anything `git config --global` or a tool such as `gh` writes |
| `~/.bashrc`, `~/.zshrc` | The machine's own shell lines, outside the marked `dotfiles` blocks |
| `~/.config/mise/config.toml` | Tools this machine wants everywhere, beyond the shared list |
| `~/.config/dotfiles/local.env` | Mac only: `DOTFILES_HOSTNAME=<name>` to have the installer set the hostname |

## Post-install

Set the git identity in `~/.gitconfig.local`:

```gitconfig
[user]
    name = Your Name
    email = you@example.com
```

Commits are unsigned until the machine names a signing key. To sign, create a dedicated, passphrase-less SSH key that is only used for signing, so agents can commit without prompts, and register it with GitHub as a **signing** key (not an auth key):

```sh
ssh-keygen -t ed25519 -f ~/.ssh/git_signing -N "" -C "git signing ($(hostname -s))"
echo "you@example.com $(cut -d' ' -f1,2 ~/.ssh/git_signing.pub)" > ~/.ssh/allowed_signers
gh auth refresh -s admin:ssh_signing_key
gh ssh-key add ~/.ssh/git_signing.pub --type signing --title "$(hostname -s) signing"
```

Name it in `~/.gitconfig.local`, then run `install/config.sh` again, which turns signing on:

```gitconfig
[user]
    signingkey = ~/.ssh/git_signing
```

Remove the key and run `install/config.sh` again to go back to unsigned commits.

## Checks

One command lints every shell script, tests the config-only step against temporary home directories and scans the history for secrets. It needs only `git` and `mise`, and CI runs it on every pull request.

```sh
./check.sh
```

Once per clone, turn on the git hooks that refuse a commit holding a token or private key:

```sh
install/hooks.sh
```
