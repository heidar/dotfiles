# dotfiles

Personal dotfiles for macOS (Apple Silicon) and Debian 13: one command sets a machine up, and is safe to run again. For one person and the coding agents on that person's machines. Installing and a machine's own settings: `README.md`.

Keep it small and close to each tool's defaults, the same on both systems. Prefer removing config to adding it.

The repo is public: no secret, token, private hostname or private project name goes in a tracked file.

## Run

- Mac, signed in to the App Store: `./install.sh`. It asks for sudo, changes system settings and restarts Finder and the Dock.
- Debian 13 with `git`, `curl` and `libatomic1`: `./install.sh`. No sudo, no system packages; without a prerequisite it stops early and names the package.
- Config only, on either system (no sudo, no network, safe to repeat): `install/config.sh`.

Never run either against a home directory you care about just to try a change. Use a throwaway home: `HOME=$(mktemp -d) install/config.sh`.

## Check

```sh
./check.sh
```

It lints every shell script (shellcheck, shfmt, `zsh -n`), checks the tracked files, tests the scripts against temporary home directories and scans the history for secrets. It needs only `git` and `mise`, and runs on both systems.

Nothing checks the Mac-only steps (the Mac half of `install.sh`, `install/macos.sh`, the plists): after changing them, run `./install.sh` on the Mac and look.

Once per clone, `install/hooks.sh` turns on the git hooks that refuse a commit holding a token or private key.

## Layout

```
├── install.sh      # the entry point
├── install/        # config.sh, prereqs.sh, omp.sh, nightly.sh and its systemd units (Debian),
│                   # macos.sh, hostname.sh and the LaunchAgent plists (Mac), hooks.sh
├── shell/          # env.sh (every shell), interactive.bash (Debian), interactive.zsh (Mac)
├── git/            # .gitconfig, .gitignore_global
├── mise/           # global.toml: the tools every machine gets
├── nvim/           # init.lua
├── homebrew/       # Brewfile (Mac)
├── ghostty/ zed/   # Mac
├── check.sh        # the one check command
├── tests/          # what check.sh runs
├── .githooks/      # refuse secrets
└── mise.toml       # the tools check.sh uses
```

`install.sh` runs, in order:

- Debian: `install/prereqs.sh`, mise's installer, `install/config.sh`, `mise install`, `install/omp.sh`, `install/nightly.sh`.
- Mac: `install/config.sh`, Homebrew, Touch ID for sudo, `brew bundle`, `mise install`, `install/macos.sh`, the LaunchAgents, Syncthing, `install/omp.sh`.

## Rules

**Nothing a tool writes may land in this repo.** A file a tool writes to is never a link into it: the file stays the machine's own, and `install/config.sh`, the only place that puts config on a machine, pulls the repo's config in:

| The machine's file | How the repo's config comes in |
|---|---|
| `~/.gitconfig` | A marked block at the top includes `git/.gitconfig`, which includes `~/.gitconfig.local` |
| `~/.config/git/ignore` | A marked block holds `git/.gitignore_global` |
| `~/.profile`, `~/.bashrc` (Debian) | Marked blocks source `shell/env.sh` at the top and `shell/interactive.bash` at the bottom |
| `~/.zshenv`, `~/.zprofile`, `~/.zshrc` (Mac) | Marked blocks source `shell/env.sh` and `shell/interactive.zsh` |
| `~/.config/mise/config.toml` | `mise/global.toml` is copied beside it, to `~/.config/mise/conf.d/dotfiles.toml`; the machine's own file wins |
| `~/.config/zed/settings.json` (Mac) | Copied once from `zed/settings.json` |

Neovim and Ghostty do not write to their config, so theirs are links into the repo. The blocks name the checkout's path: after moving it, run `install/config.sh` again.

**Every shell finds the tools.** `shell/env.sh` puts mise's shims and `~/.local/bin` on `PATH` for login, interactive and non-interactive shells alike, so `bash -c` and `ssh <machine> <command>` work. The interactive files guard themselves and are for people.

**Standard commands stay standard.** The interactive files add a prompt, history and fzf; the only alias is a colour flag on `ls`. The prompt is not started on `TERM=dumb`, which is what an agent's shell is.

**One place per tool.** A command-line tool every machine needs is one line in `mise/global.toml`; a tool only some projects need belongs in those projects' own mise config. A Mac app or Mac-only package goes in `homebrew/Brewfile`. Never both. Removing a line uninstalls nothing: do that by hand. A tool with config gets a directory and a line in `install/config.sh`, following the table above.

**omp is installed by its own installer** (`install/omp.sh`, into `~/.local/bin`) and updates itself, so it is in neither list, and a copy already on the machine is left alone.

## Updates

Every night at 03:00, logging to a file:

- Mac: `install/com.user.brew-maint.plist` runs `brew update`, `brew upgrade`, `brew cleanup` and `mise upgrade`. Log: `~/Library/Logs/brew-maint.log`.
- Debian: `install/dotfiles-update.timer` runs `mise self-update` and `mise upgrade`. Log: `~/.local/state/dotfiles/update.log`. It runs while the user is logged out only when lingering is on (`loginctl enable-linger <user>`, as root); `install/nightly.sh` says when it is off.

mise installs a new release of a tool only once it is 7 days old (`minimum_release_age` in `mise/global.toml`), because these updates install unattended.

The plists and units are copied, not linked: run `./install.sh` again after editing them, and after changing `mise/global.toml`. Changes to `shell/`, `git/` and `nvim/` take effect as soon as the checkout has them.
