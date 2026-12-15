# 0002: Near-default configs, a shorter tool list, and omp as the only agent

Issue: https://github.com/heidar/dotfiles/issues/4

## Why

Spec 0001 made the setup work on both systems. What it kept was still tuned for one person's taste, and that person now rarely types into these tools: coding agents do. Three things hurt:

- **Agents meet behaviour they do not expect.** An interactive shell on a dumb terminal prints a prompt error. Searches with `rg` and `fd` skip `*.log`, `tmp/` and `node_modules/` in every repo, because the global ignore rules name them. On a terminal, `git diff` goes through a pager that prints something that is not a diff.
- **Config restates defaults or overrides them for a taste nobody exercises.** Zed's panel layout, most of Ghostty's file, the git aliases and the fuzzy finder's look are lines to read, test and keep true, for no one.
- **Agent tooling was left out of 0001 and is uneven.** The Mac installs two agent CLIs that are not used. The one that is used, omp, is installed and updated by hand on Debian. Nothing updates the Debian machine's tools.

## What changes

- **Tool list.** `delta` goes. Python is 3.14. A new release of any tool is installed only once it is 7 days old.
- **omp.** The setup installs omp on both systems, with omp's own installer. omp keeps itself up to date.
- **Mac packages.** Homebrew no longer installs `git`, `curl`, `git-lfs` or the font: the Mac uses its own git and curl. Claude Code and pi are no longer installed by the setup.
- **Git.** No aliases, no custom pager, no LFS filter, nothing that restates a default. The global ignore rules hold only what belongs to the person and the machine, plus env files as a safety net.
- **Shell.** The prompt stays quiet on a dumb terminal. The fuzzy finder keeps only the setting that makes it follow the terminal's colours. zsh loses the options and key binding that did nothing.
- **Editors and terminal.** Zed and Neovim keep a minimal config: the colour scheme and a few small comforts that are there today. Ghostty keeps two settings.
- **Updates.** The Debian machine updates its tools every night, as the Mac does.
- **Docs.** `AGENTS.md` is shorter, and how config reaches a machine is explained in one place.

## Acceptance criteria

### Tools

- In a new login session on both systems, `bash -c 'command -v omp'` and `ssh <machine> 'command -v omp'` find omp. There is one copy of omp on the machine, and it is not in `mise/global.toml` or the Brewfile.
- On a machine that already has omp, `./install.sh` leaves that copy as it is.
- `python3 --version` prints 3.14.
- `delta` is not installed and not mentioned in any tracked file outside `docs/features/` and `docs/adr/`.
- On a set-up machine, `mise settings get minimum_release_age` prints `7d`.
- `homebrew/Brewfile` has no `curl`, `git`, `git-lfs` or `font-monaspice-nerd-font`. On a fresh Mac, `command -v git curl` shows the system's own.
- `./install.sh` installs no agent CLI other than omp. It has no Claude Code step, `README.md` no longer asks for Tailscale, and `mise/default-npm-packages` and its link in the home directory are gone.

### Git

- `git config --get-regexp '^alias\.'`, `git config core.pager`, `git config core.editor` and `git config push.default` print nothing that comes from this repo.
- On a terminal, `git diff` prints a plain diff through git's default pager.
- `git var GIT_EDITOR` prints `nvim` in every kind of shell, on both systems. The setup sets no `VISUAL`.
- Still set: the `zdiff3` conflict style, `push.autoSetupRemote`, `pull.rebase`, `fetch.prune`, `init.defaultBranch`, `diff.colorMoved`, and SSH signing as in 0001.
- The tracked config sets no LFS filter on either system, and `git/lfs.gitconfig` is gone. Running the config step on a Mac drops the include of it.
- The tracked ignore rules are exactly `.DS_Store`, `*.swp`, `.env`, `.env.local`, `.env.*.local` and `.claude/settings.local.json`. In a repo with untracked `tmp/a.log` and `node_modules/b.js`, `git status` lists both and `rg --files` finds both.

### Shell

- `TERM=dumb bash -ic true` prints nothing about the prompt. The same holds for zsh on the Mac.
- `FZF_DEFAULT_OPTS` is `--color=16` in both shells. Ctrl-R still opens the fuzzy history search.
- In zsh, history is still shared between sessions, Ctrl-F is zsh's own, and a command installed after the first shell start gets its completion in the next shell.
- `shell/interactive.bash` has no macOS branch.
- Everything 0001 required of the shell still holds: standard commands stay standard, the tools are on the PATH of every kind of shell, the prompt shows the git branch.

### Editors and terminal

- `zed/settings.json` holds only: the Catppuccin theme following light and dark mode, the extension that theme needs, Vim mode, telemetry off, and autosave when focus changes. It is still copied once and then the machine's own. On a Mac with no Zed settings yet, Zed shows that theme without a manual step.
- `nvim/init.lua` holds only the colours that follow the terminal's theme and the editor options it has today. Lines that do nothing without plugins (the leader key, the sign column) are gone. `nvim` still starts with no network access.
- `ghostty/config` holds only the theme that follows light and dark mode, and `term = xterm-256color`.

### Updates

- On a set-up Debian machine, a nightly job updates mise itself and the tools in the list, and leaves a log. `systemctl --user list-timers` shows it. It needs no sudo.
- When the machine would not run that job while the user is logged out, `./install.sh` says so and names the command that fixes it.
- The Mac's nightly update still runs.
- Neither nightly job touches omp.
- `README.md` tells a new Debian machine's owner to install `unattended-upgrades` as root, beside the other prerequisites. The setup does not check for it.

### Docs and checks

- `AGENTS.md` holds how to run, test and review, and the rules. How config reaches a machine is explained once, in `docs/ARCHITECTURE.md`, and the other files point to it.
- `docs/ARCHITECTURE.md` says why omp is not in the tool list.
- `README.md`, `AGENTS.md`, `docs/PRODUCT.md` and `docs/ARCHITECTURE.md` describe nothing that no longer exists.
- `./check.sh` passes on both systems, and CI still finishes within 5 minutes, including the fresh-Debian install.

### Existing machines

- The setup uninstalls nothing. The commands to run by hand, once, on the existing Mac and on the existing Debian machine are under "Cleanup by hand" below, and they match what was built.

## Out of scope

- Which apps the Mac has, the Claude and ChatGPT desktop apps included. `install/macos.sh` and `MANUAL_SETUP.md`.
- `cocoapods`, `mas` and Xcode: they stay. Expo builds for iOS run CocoaPods on the Mac.
- Claude Code on a machine that wants Orca's usage display. That display reads Claude Code's login, which a timer on the Debian machine keeps fresh. Both stay that machine's own, untracked.
- omp's own settings, skills, plugins, logins and updates. The Debian machine's hand-made timers for omp (nightly update, weekly storage clean-up) stay that machine's own.
- The code that replaces the old installer's links. It goes once the Mac has run the new installer, in a later change.
- Anything that needs sudo on Debian. `unattended-upgrades` is documented, not installed.
- Replacing starship, changing a login shell, or dropping `mise activate`.

## Assumptions

- **This builds on `master` with pull request #3** (`cd` stays a builtin in bash), which is merged.
- **omp is installed by its own installer, not from the tool list.** It replaces its own binary when it updates: on the Debian machine its log shows it updating `~/.local/bin/omp` by itself. A copy managed by mise would be changed behind mise's back, or need its updater turned off and an exemption from the 7-day wait. omp's README offers mise only for pinned versions. This is the same exception to ADR 0001 as mise itself on Debian, which its own installer puts in place.
- **omp does not need the other agent CLIs.** It has its own logins (`omp login anthropic`, `omp login openai-codex`), and neither its docs nor its binary name Claude Code's or Codex's credential file. Not tested by removing them.
- **Zed and Neovim keep a minimal config, as asked.** Zed's panel layout, fonts, sizes, tab size and search settings go back to Zed's defaults. An existing Mac keeps its own Zed settings file unless it is deleted before the setup runs.
- **Ghostty keeps `term = xterm-256color`** so that a machine reached over ssh always knows the terminal, and the light and dark theme. Its built-in font has the prompt's symbols, and Zed no longer names a font, so the font package goes.
- **The Mac's own git and curl are enough.** Nothing in the tracked git config needs a newer git than macOS ships, and nothing needs HTTP/3 from curl.
- **`git-lfs` goes** because no repo is known to use it. A repo that does shows pointer files until it is installed again. A filter that `git lfs install` once wrote to a machine's own `~/.gitconfig` is that machine's; the cleanup below removes it on the Mac.
- **The env-file ignore rules stay** as a safety net against an agent's `git add -A` in a repo with no ignore file. The cost: such a file is also hidden from `rg` and `fd`.
- **All git aliases go**, `lg` included.
- **The Debian nightly job is a systemd user timer**, the counterpart of the Mac's LaunchAgent. It runs while the user is logged out only when lingering is on for that user.

## Cleanup by hand

The setup uninstalls nothing, so each existing machine is cleaned once, by hand, after the new `./install.sh` has run there. Not before: while the tool list names `delta`, mise installs it again on its next use. The builder corrects this list if what is built differs.

Debian machine:

```sh
mise uninstall delta
```

Mac:

```sh
git lfs uninstall                 # removes the filter git-lfs wrote to ~/.gitconfig
brew uninstall git-lfs git curl   # leave any that brew says something else needs
# optional: nothing in the setup names the font any more, but it does no harm installed
brew uninstall --cask font-monaspice-nerd-font
mise uninstall delta
npm uninstall -g @earendil-works/pi-coding-agent
rm -f ~/.default-npm-packages
# Claude Code, unless Orca's usage display is wanted on the Mac
rm -f ~/.local/bin/claude && rm -rf ~/.local/share/claude
```

Python 3.13 stays installed until no project's virtual environment was made with it; then `mise uninstall python@3.13`.

## Slices

### 1: Near-default configs, the shorter tool list, omp on both systems and nightly updates on Debian

The criteria above are this slice's.
