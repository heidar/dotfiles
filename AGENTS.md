# Repo structure and conventions

What it is and how it is built: `docs/PRODUCT.md`, `docs/ARCHITECTURE.md`.

## Run

- On a Mac (Apple Silicon), signed in to the App Store: `./install.sh`. It asks for sudo, changes system settings and restarts Finder and the Dock.
- On Debian 13 with `git`, `curl` and `libatomic1` (Node 26 needs that library; install it by hand with `apt install libatomic1`): `./install.sh`. It needs no sudo and installs no apps or system packages; it sets up the base and interactive layers for the current user. Without `libatomic1` it stops early and names the package.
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
- Debian: in a throwaway Debian 13 (a container is enough) with `git`, `curl` and `libatomic1`, run `./install.sh` as a normal user, then `tests/e2e.sh`.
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
├── docs/           # PRODUCT, ARCHITECTURE, features/ (specs), adr/
├── ghostty/        # config
├── git/            # .gitconfig, .gitignore_global
├── homebrew/       # Brewfile
├── install/        # macos.sh, LaunchAgent plists
├── mise/           # config.toml (global tool versions)
├── nvim/           # init.lua
├── zed/            # settings.json
├── zsh/            # .zshrc, .zsh_plugins.txt
└── install.sh      # idempotent bootstrap script
```

## Symlink pattern

Each tool's config lives in its own directory in this repo and is symlinked into place by `install.sh`. Example:

```sh
ln -sf "$DOTFILES_DIR/nvim/init.lua" ~/.config/nvim/init.lua
```

`install.sh` uses `ln -sf` throughout, so re-running it is safe.

## Adding a new tool

1. Create a directory for the tool (e.g. `starship/`)
2. Add the config file(s) there
3. Add a `ln -sf` line in the **Symlink dotfiles** section of `install.sh`
4. If it needs a Homebrew package, add it to `homebrew/Brewfile`

## mise (runtime versions)

Global tool versions are declared in `mise/config.toml`, symlinked to `~/.config/mise/config.toml`. Edit that file to add or change versions — no imperative `mise use` commands needed.

Global npm packages to install alongside Node are declared in `mise/default-npm-packages`, symlinked to `~/.default-npm-packages` (a file mise reads automatically when installing/using node, one package per line).

## Homebrew

`install.sh` runs `brew bundle --file=homebrew/Brewfile --force` without `--cleanup`, so removing an entry from the Brewfile does **not** uninstall it. Uninstall it manually, or preview strays with `brew bundle cleanup --file=homebrew/Brewfile` (add `--force` to remove them).

## LaunchAgents

Plists in `install/` are copied (not symlinked) to `~/Library/LaunchAgents` and loaded with `launchctl bootstrap`. Re-run `install.sh` after editing them. `com.user.brew-maint` runs daily at 03:00 and logs to `~/Library/Logs/brew-maint.log`.
