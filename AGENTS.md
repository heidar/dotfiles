# Repo structure and conventions

What it is and how it is built: `docs/PRODUCT.md`, `docs/ARCHITECTURE.md`.

## Run

- On a Mac (Apple Silicon), signed in to the App Store: `./install.sh`. It asks for sudo, changes system settings and restarts Finder and the Dock.
- On Debian 13 with `git`, `curl` and `libatomic1` (Node 26 needs that library; install what is missing by hand with `apt install`): `./install.sh`. It needs no sudo and installs no apps or system packages; it sets up the base and interactive layers for the current user, installs omp and sets up the nightly update timer. Without a prerequisite it stops early and names the package.
- Config only, on either system (no sudo, no prompt, no installs, safe to repeat): `install/config.sh`.

Never run either against a home directory you care about just to try it. Use a throwaway home: `HOME=$(mktemp -d) install/config.sh`.

## Test

One command lints every shell script (and checks zsh syntax), checks the tracked files, tests the config-only step against temporary home directories and scans the history, file changes and commit messages, for secrets. It needs only `git` and `mise`; the linters, the scanner and, on a machine with no zsh, a static zsh (`mise.toml`) are installed on first use. It runs on Linux and macOS, and in CI on every pull request.

```sh
./check.sh
```

`tests/e2e.sh` checks a machine that `./install.sh` has already set up (tools on PATH for a login shell and `ssh`, Ctrl-R, the prompt, Neovim offline). CI runs it on a fresh Debian 13.

Once per clone, turn on the git hooks that refuse a commit whose files or message hold a token or private key (installing the dotfiles does not do it; `./check.sh` reminds you while it is off):

```sh
install/hooks.sh
```

## Review

- Run `./check.sh`; it needs no login and no sample data.
- Debian: in a throwaway Debian 13 (a container is enough) with `git`, `curl` and `libatomic1`, run `./install.sh` as a normal user, then `tests/e2e.sh`. It installs omp from the network, and its output says whether lingering is on.
- Mac: run `./install.sh` and look at the result: the installed apps, the changed setting, `~/.zshrc`, the loaded LaunchAgents.

The repo is public: no secret, token, private hostname or private project name goes in a tracked file.

## Supercharge

```yaml
issues: github
docs: docs
ci_budget: 5m
```

## Layout

```
dotfiles/
├── .githooks/      # pre-commit, commit-msg: refuse secrets (install/hooks.sh turns them on)
├── .github/        # workflows/check.yml (CI)
├── docs/           # PRODUCT, ARCHITECTURE, features/ (specs), adr/
├── ghostty/        # config (Mac)
├── git/            # .gitconfig, .gitignore_global
├── homebrew/       # Brewfile (Mac-only packages and apps)
├── install/        # config.sh, prereqs.sh, omp.sh, nightly.sh, hooks.sh, macos.sh, hostname.sh, LaunchAgent plists, systemd units
├── mise/           # global.toml (machine-wide tools)
├── nvim/           # init.lua
├── shell/          # env.sh (base), interactive.bash, interactive.zsh
├── tests/          # static, config and end-to-end tests, run by check.sh and CI
├── zed/            # settings.json (Mac)
├── check.sh        # the one check command
├── install.sh      # idempotent bootstrap script
└── mise.toml       # tools this repo's checks use
```

## Layers

Base and interactive go on every machine; workstation is Mac only. `docs/ARCHITECTURE.md` lists the files of each. The interactive layer adds commands and never changes a standard one: no alias on anything but a colour flag for `ls`.

## How config reaches a machine

`install/config.sh` is the only place that links or includes config, and nothing a tool writes may land in this repo; which files are linked, included or copied, and where a machine's own differences go, is in `docs/ARCHITECTURE.md` ("How config reaches the machine").

## Adding a new tool

1. A command-line tool every machine needs: one line in `mise/global.toml`. A tool only some projects need belongs in those projects' own mise config, not here.
2. A Mac app or Mac-only package: `homebrew/Brewfile`. A tool is never in both lists.
3. If it has config, add a directory for it and a line in `install/config.sh`, following the rule in `docs/ARCHITECTURE.md` for links, blocks and copies.
4. Run `./check.sh`.

## mise (tools and runtime versions)

The machine-wide list is `mise/global.toml` (ADR 0001). `install/config.sh` copies it to `~/.config/mise/conf.d/dotfiles.toml`; the machine's own `~/.config/mise/config.toml` wins over it. Edit the tracked file to add or change versions. `mise use -g` on a machine edits that machine's files only, and its change to a tool the tracked list already names is overwritten on the next run.

The file is not named `mise/config.toml` because mise would load that as this repo's project config. The repo's own project config is `mise.toml`: the linters and the secret scanner `./check.sh` uses.

omp is not in that list: it has its own installer (`install/omp.sh`) and updates itself.

## Homebrew

`install.sh` runs `brew bundle --file=homebrew/Brewfile --force` without `--cleanup`, so removing an entry from the Brewfile does **not** uninstall it. Uninstall it manually, or preview strays with `brew bundle cleanup --file=homebrew/Brewfile` (add `--force` to remove them).

## LaunchAgents

Plists in `install/` are copied (not symlinked) to `~/Library/LaunchAgents` and loaded with `launchctl bootstrap`. Re-run `install.sh` after editing them. `com.user.brew-maint` runs daily at 03:00 and logs to `~/Library/Logs/brew-maint.log`.

## Debian nightly update

`install/dotfiles-update.service` and `.timer` are copied to `~/.config/systemd/user` and enabled by `install/nightly.sh` (run by `./install.sh`): daily at 03:00 they run `mise self-update` and `mise upgrade` of the tools in `mise/global.toml` only (the mise and the tool names are written to `~/.config/dotfiles/update.env` by `install/nightly.sh`, which enables the timer by linking it, with no bus needed), and append to `~/.local/state/dotfiles/update.log`. Re-run `./install.sh` after editing them. They run while the user is logged out only when lingering is on (`loginctl enable-linger <user>`, as root).
