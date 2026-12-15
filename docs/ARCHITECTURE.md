# Architecture

## Layers

| Layer | Machines | Files |
|---|---|---|
| Base | Every machine | `shell/env.sh`, `git/`, `mise/global.toml` |
| Interactive | Every machine | `shell/interactive.bash`, `shell/interactive.zsh`, `nvim/` |
| Workstation | Mac only | `homebrew/Brewfile`, `install/macos.sh`, `install/hostname.sh`, `install/*.plist`, `ghostty/`, `zed/` |

## Parts

- `install.sh`: the entry point, in bash, safe to repeat.
  - Debian: checks the prerequisites (`install/prereqs.sh`), installs mise, runs `install/config.sh`, then `mise install`. No sudo.
  - Mac: Xcode tools, Homebrew, Touch ID for sudo, `brew bundle`, `install/config.sh`, `mise install`, macOS settings, LaunchAgents, Syncthing, Claude Code.
- `install/config.sh`: the config-only step, and the only place that links or includes config. No sudo, no prompt, no network; a second run changes nothing.
- `install/prereqs.sh`: stops a Debian install early, naming what is missing of `git`, `curl` and `libatomic1`. It installs nothing.
- `mise/global.toml`: the machine-wide tool list for both systems (ADR 0001). `mise/default-npm-packages`: npm packages installed with each Node version, Mac only.
- `mise.toml`: the tools this repo's own checks use. Not part of the machine-wide list.
- `homebrew/Brewfile`: Mac-only packages and apps, and what mise cannot provide. Removing a line does not uninstall it.
- `install/macos.sh`: macOS settings, power, firewall. Needs sudo. It calls `install/hostname.sh`, which sets the hostname only when `~/.config/dotfiles/local.env` names one.
- `install/*.plist`: LaunchAgents, copied into `~/Library/LaunchAgents`: nightly package updates at 03:00, and the Caps Lock remap at login.
- `check.sh`, `tests/`, `.githooks/`, `.github/workflows/check.yml`: the checks (below).

## How config reaches the machine

Nothing a tool writes may land in this repo, so a file a tool writes to is never a link into it. Those files stay the machine's own, and the repo's config is pulled in from them:

| Tool | The machine's file | How the repo's config comes in |
|---|---|---|
| git | `~/.gitconfig` | A marked block at the top includes `git/.gitconfig` (on the Mac also `git/lfs.gitconfig`), so anything the machine sets itself wins |
| git ignore rules | `~/.config/git/ignore` | The tracked rules are a marked block beside the machine's own |
| bash (Debian) | `~/.profile`, `~/.bashrc` | Marked blocks source `shell/env.sh` at the top and `shell/interactive.bash` at the bottom |
| zsh (Mac) | `~/.zshenv`, `~/.zprofile`, `~/.zshrc` | Marked blocks source `shell/env.sh` and `shell/interactive.zsh` |
| mise | `~/.config/mise/config.toml` | `mise/global.toml` is copied to `~/.config/mise/conf.d/dotfiles.toml`; the machine's own file wins over it |
| Zed (Mac) | `~/.config/zed/settings.json` | Copied once from `zed/settings.json`, then the machine's own |

Neovim's `init.lua`, Ghostty's config and `~/.default-npm-packages` are links into the repo: those tools do not write to them.

A machine set up by the old installer has links from the home directory into a checkout. `install/config.sh` replaces them with plain files before it writes anything.

Per-machine git identity and the signing key are in `~/.gitconfig.local`, which is not tracked. When that file names a signing key, `install/config.sh` writes `~/.config/dotfiles/signing.gitconfig`, which turns commit signing on; without a key it removes that file and commits are unsigned. The choice is made each time the step runs.

## Shell

`shell/env.sh` is the environment: Homebrew on the Mac, mise's shims, `~/.local/bin`, `EDITOR`. Every kind of shell gets it, interactive or not, so `bash -c`, `zsh -c` and `ssh <machine> <command>` find the tools.

`shell/interactive.bash` and `shell/interactive.zsh` are for interactive shells only: history, the starship prompt, fzf (Ctrl-R, Ctrl-T, Alt-C) with the terminal's own colours, and `mise activate`. They add commands and change no standard one; the only alias is a colour flag on `ls`. zsh also loads Homebrew's suggestions and syntax-colour plugins, with no plugin manager.

Each system keeps its default login shell: zsh on the Mac, bash on Debian.

## Checks

- `./check.sh`: lints every shell script (shellcheck, shfmt, `zsh -n`), checks the tracked files (`tests/static.test.sh`), tests the config-only step against temporary home directories (`tests/config.test.sh`) and scans the history, file changes and commit messages, for secrets (`tests/scan-history.sh`). It needs only `git` and `mise`.
- `tests/e2e.sh`: checks a machine that `./install.sh` has set up. CI runs it on a fresh Debian 13.
- `.githooks/`: refuse a commit whose files or message hold a token or private key. Turned on per clone with `install/hooks.sh`.
- CI (`.github/workflows/check.yml`): `./check.sh` on Linux and macOS and the fresh-Debian install, on every pull request and on pushes to `master`.

## External services

- Homebrew and the Mac App Store: Mac packages and apps.
- mise: downloads command-line tools and runtimes from their releases; `mise.run` installs mise itself on Debian.
- GitHub: hosts the repo and runs CI.
- claude.ai: the Claude Code installer, Mac only.
