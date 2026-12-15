# Repo structure and conventions

What it is and how it is built: `docs/PRODUCT.md`, `docs/ARCHITECTURE.md`.

## Run

On a Mac (Apple Silicon), signed in to the App Store: `./install.sh`. It asks for sudo, changes system settings and restarts Finder and the Dock. It does not run on Linux.

## Test

There is no test suite and no CI. The only check is syntax:

```sh
bash -n install.sh && bash -n install/macos.sh
```

## Review

A change is reviewed by running `./install.sh` on a Mac and looking at the result: the symlink, the installed package, the changed setting. There is no sample data and no login. The repo is public: no secret, token, private hostname or private project name goes in a tracked file.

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
