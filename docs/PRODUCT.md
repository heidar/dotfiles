# Product

Personal dotfiles: one command sets up a Mac workstation or a Debian machine, and keeps it that way when run again.

## For whom

One person, and the coding agents working on that person's machines. Agents read and change this repo, and they run in the shell environment it sets up.

## What it does

The setup is three layers:

| Layer | Machines | Holds |
|---|---|---|
| Base | Every machine | Environment, git config, Node, Python, core command-line tools, omp |
| Interactive | Every machine | Prompt, fuzzy history search, history, editor config |
| Workstation | Mac only | Apps, macOS settings, LaunchAgents, Touch ID, hostname |

- Installs the same command-line tools and language runtimes on both systems with mise, installing a new release only once it is 7 days old, and puts them on the PATH of every kind of shell.
- Installs omp, the coding agent, on both systems with omp's own installer; omp updates itself.
- Gives an interactive shell a prompt, history and fuzzy search, without changing what any standard command does. The prompt stays out of a dumb terminal, which is what an agent's shell is.
- Leaves git's and the editors' behaviour at their defaults wherever it can: no git aliases, no custom pager, no LFS filter.
- On the Mac, installs apps with Homebrew, applies macOS settings, Touch ID for sudo and Caps Lock as Control, and updates packages every night.
- On Debian, updates mise and its tools every night with a systemd user timer.
- Keeps each machine's differences in untracked local files, so nothing a tool writes lands in this public repo.
- Checks itself with one command, `./check.sh`, which CI runs on every pull request.

## Core flows

- **New Mac.** Clone, run `./install.sh`, work through `MANUAL_SETUP.md`, restart.
- **New Debian machine.** Install `git`, `curl`, `libatomic1` and `unattended-upgrades` as root, clone, run `./install.sh`. No sudo, nothing personal; every Debian machine gets the same.
- **Change a setting.** Edit the file in the repo. Shell, git and Neovim config take effect in the next shell or command; a change to the tool list or to anything Mac-only needs `./install.sh` again.
- **A setting for one machine only.** Put it in that machine's local files: `~/.gitconfig.local`, the shell's rc file, `~/.config/mise/config.toml`, `~/.config/dotfiles/local.env`.
- **Add a tool.** One line in `mise/global.toml` if every machine needs it. A tool only some projects need is declared by those projects. Mac-only apps go in `homebrew/Brewfile`.
- **Check a change.** Run `./check.sh`.

## Limits today

- Linux means Debian 13, without desktop apps and without anything that needs sudo. `git`, `curl`, `libatomic1` and `unattended-upgrades` are installed by hand first, as root.
- Each system keeps its default shell: zsh on the Mac, bash on Debian. Suggestions as you type and syntax colours are on the Mac only.
- Debian's nightly update runs while the user is logged out only when lingering is on for that user, which takes `loginctl enable-linger <user>` as root; `./install.sh` says when it is off.
- Neither nightly update touches omp, and nothing installs any other agent CLI.
