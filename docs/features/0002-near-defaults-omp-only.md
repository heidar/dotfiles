# 0002: A shorter tool list, no dead config, and omp as the only agent

Issue: https://github.com/heidar/dotfiles/issues/4

## Why

Spec 0001 made the setup work on both systems. Coding agents now do most of the typing in it, and three things hurt:

- **Agents meet behaviour they do not expect.** An interactive shell on a dumb terminal prints a prompt error. Searches with `rg` and `fd` skip `*.log`, `tmp/` and `node_modules/` in every repo, because the global ignore rules name them. On a terminal, `git diff` goes through a pager that prints something that is not a diff.
- **Some config does nothing, or serves a habit that is gone.** Lines that restate a tool's default, git aliases nobody types, a panel layout for an editor that is rarely opened, packages nothing uses.
- **Agent tooling was left out of 0001 and is uneven.** The Mac installs two agent CLIs that are not used. The one that is used, omp, is installed by hand on Debian. Nothing updates the Debian machine's tools.

## What changes

Removed is exactly the list under "Removed, exactly" below. Anything not on it stays as it is: the font, the colour schemes, and every setting that changes how a tool looks or feels.

- **Tool list.** `delta` goes. Python is 3.14. A new release of any tool is installed only once it is 7 days old.
- **omp.** The setup installs omp on both systems, with omp's own installer. omp keeps itself up to date.
- **Mac packages.** Homebrew no longer installs `git`, `curl` or `git-lfs`: the Mac uses its own git and curl. Claude Code and pi are no longer installed by the setup.
- **Git.** No aliases, no custom pager, no LFS filter. The global ignore rules lose the six patterns that belong to projects.
- **Shell.** The prompt stays quiet on a dumb terminal.
- **Zed.** Its panels go back to Zed's default layout.
- **Lines that do nothing** go from the git, Ghostty, Zed and bash config.
- **Updates.** The Debian machine updates its tools every night, as the Mac does.
- **Docs.** How config reaches a machine is explained in one place.
- **CI.** The repo has no CI. `./check.sh` and `tests/e2e.sh` are run by hand.

## Removed, exactly

The builder removes these and nothing else. A line not named here stays, unchanged.

### Asked for

| Where | What goes | What is different afterwards |
|---|---|---|
| `mise/global.toml` | `delta` | Not installed. |
| `git/.gitconfig` | `core.pager = delta`, the `[interactive]` section, the `[delta]` section | On a terminal, `git diff` and `git log -p` show git's own coloured diff in `less`. |
| `git/.gitconfig` | The `[alias]` section: `st`, `co`, `br`, `cm`, `df`, `gr`, `lg`, `amend`, `unstage`, `last` | Those ten short commands no longer exist. |
| `homebrew/Brewfile` | `brew "git"`, `brew "curl"` | A fresh Mac uses Apple's git and curl. Apple's curl has no HTTP/3. |
| `shell/env.sh` | The two lines that put Homebrew's curl first on `PATH` | Same. |
| `homebrew/Brewfile` | `brew "git-lfs"` | Not installed on a fresh Mac. |
| `git/lfs.gitconfig`, and its include in `install/config.sh` | The whole file | The tracked config sets no LFS filter. |
| `install.sh` | Step 9, the Claude Code install; the Tailscale note in `README.md` | A fresh Mac gets no Claude Code. |
| `mise/default-npm-packages`, and its link in `install/config.sh` | The whole file (it names pi) | A fresh Mac gets no pi. |
| `git/.gitignore_global` | `.AppleDouble`, `.zed/`, `*.swo`, `*.log`, `tmp/`, `node_modules/` | Those files show in `git status`, and `rg` and `fd` find them, unless the project ignores them itself. |
| `zed/settings.json` | The `dock` setting of `project_panel`, `outline_panel`, `collaboration_panel`, `git_panel` and `agent` | On a Mac with no Zed settings yet, the panels sit where Zed puts them by default. |
| `.github/workflows/check.yml`, and the `ci_budget` line in `AGENTS.md` | The whole file | Nothing runs on GitHub for a pull request. `./check.sh` and `tests/e2e.sh` are run by hand. |

### No visible effect

| Where | What goes | Why it does nothing |
|---|---|---|
| `git/.gitconfig` | `push.default = simple` | Git's default since 2.0. |
| `ghostty/config` | `font-size = 13`, `confirm-close-surface = true`, `shell-integration = detect`, `clipboard-read = ask`, `clipboard-paste-protection = true` | Each is Ghostty's default on macOS. |
| `zed/settings.json` | `ui_font_size: 16`, `buffer_font_size: 15.0`, `favorite_models: []`, `model_parameters: []` | Each is Zed's default. |
| `shell/interactive.bash` | The macOS branch of the `ls` colour alias | The file is only ever loaded on Linux. |

### Changed, not removed

- `mise/global.toml`: `python = "3.13"` becomes `"3.14"`.
- `AGENTS.md`: the section "How config reaches a machine" becomes one sentence with the rule and a pointer to `docs/ARCHITECTURE.md`, which already has it. The other docs change only where they describe something on these lists.

## Acceptance criteria

### Tools

- In a new login session on both systems, `bash -c 'command -v omp'` and `ssh <machine> 'command -v omp'` find omp. There is one copy of omp on the machine, and it is not in `mise/global.toml` or the Brewfile.
- On a machine that already has omp, `./install.sh` leaves that copy as it is.
- `python3 --version` prints 3.14.
- `delta` is not installed and not mentioned in any tracked file outside `docs/features/` and `docs/adr/`.
- On a set-up machine, `mise settings get minimum_release_age` prints `7d`.
- `homebrew/Brewfile` has no `curl`, `git` or `git-lfs`, and still has the font. On a fresh Mac, `command -v git curl` shows the system's own.
- `./install.sh` installs no agent CLI other than omp. It has no Claude Code step, `README.md` no longer asks for Tailscale, and `mise/default-npm-packages` and its link in the home directory are gone.

### Git

- `git config --get-regexp '^alias\.'`, `git config core.pager` and `git config push.default` print nothing that comes from this repo.
- On a terminal, `git diff` prints a plain diff through git's default pager.
- The tracked config sets no LFS filter on either system, and `git/lfs.gitconfig` is gone. Running the config step on a Mac drops the include of it.
- In a repo with untracked `tmp/a.log` and `node_modules/b.js`, `git status` lists both and `rg --files` finds both. `.DS_Store`, `*.swp`, the three env-file patterns and `.claude/settings.local.json` are still ignored.
- Every other setting in `git/.gitconfig` is as before, `core.editor` included.

### Shell

- `TERM=dumb bash -ic true` prints nothing about the prompt. The same holds for zsh on the Mac. On any other terminal the prompt is as before.
- `shell/interactive.bash` has no macOS branch.
- Nothing else in `shell/interactive.bash` and `shell/interactive.zsh` changes: the fuzzy finder's look, zsh's history options, completion, key bindings and `VISUAL` are as before.
- Everything 0001 required of the shell still holds.

### Editors and terminal

- `ghostty/config` differs from today only by the five lines named above. The font, the theme, the title bar style, the padding and the rest are as before.
- `zed/settings.json` differs from today only by the panel layout and the four lines named above. The font, the theme, Vim mode and the rest are as before. It is still copied once and then the machine's own.
- `nvim/init.lua` is unchanged.

### Updates

- On a set-up Debian machine, a nightly job updates mise itself and the tools in the list, and leaves a log. `systemctl --user list-timers` shows it. It needs no sudo.
- When the machine would not run that job while the user is logged out, `./install.sh` says so and names the command that fixes it.
- The Mac's nightly update still runs.
- Neither nightly job touches omp.
- `README.md` tells a new Debian machine's owner to install `unattended-upgrades` as root, beside the other prerequisites. The setup does not check for it.

### Docs and checks

- How config reaches a machine is explained once, in `docs/ARCHITECTURE.md`. `AGENTS.md` keeps the rule in one sentence and points there.
- `docs/ARCHITECTURE.md` says why omp is not in the tool list.
- `README.md`, `AGENTS.md`, `docs/PRODUCT.md` and `docs/ARCHITECTURE.md` describe nothing that no longer exists.
- `./check.sh` passes on both systems.
- The repo has no CI: no workflow file is tracked, and no doc says CI runs anything.

### Existing machines

- The setup uninstalls nothing. The commands to run by hand, once, on the existing Mac and on the existing Debian machine are under "Cleanup by hand" below, and they match what was built.

## Out of scope

- Everything not under "Removed, exactly". In particular: the font; the fuzzy finder's look; zsh's history options, completion settings and Ctrl-F binding; `VISUAL` and `core.editor`; every other Ghostty and Zed setting; `nvim/init.lua`.
- Which apps the Mac has, the Claude and ChatGPT desktop apps included. `install/macos.sh` and `MANUAL_SETUP.md`.
- `cocoapods`, `mas` and Xcode: they stay. Expo builds for iOS run CocoaPods on the Mac.
- Claude Code and Codex on a machine that wants Orca's usage display. That display reads each one's own login; a timer on the Debian machine keeps Claude Code's fresh. The CLIs, their logins and that timer stay that machine's own, untracked.
- omp's own settings, skills, plugins, logins and updates. The Debian machine's hand-made timers for omp (nightly update, weekly storage clean-up) stay that machine's own.
- The code that replaces the old installer's links. It goes once the Mac has run the new installer, in a later change.
- Anything that needs sudo on Debian. `unattended-upgrades` is documented, not installed.
- Replacing starship, changing a login shell, or dropping `mise activate`.

## Assumptions

- **This builds on `master` with pull request #3** (`cd` stays a builtin in bash), which is merged.
- **Only what was asked for, or what does nothing, is removed.** A setting that changes how a tool looks or feels stays unless its removal was asked for by name.
- **omp is installed by its own installer, not from the tool list.** It replaces its own binary when it updates: on the Debian machine its log shows it updating `~/.local/bin/omp` by itself. A copy managed by mise would be changed behind mise's back, or need its updater turned off and an exemption from the 7-day wait. omp's README offers mise only for pinned versions. This is the same exception to ADR 0001 as mise itself on Debian, which its own installer puts in place.
- **omp does not need the other agent CLIs.** It has its own logins (`omp login anthropic`, `omp login openai-codex`), and neither its docs nor its binary name Claude Code's or Codex's credential file. The Debian machine keeps both, installed by hand, for Orca's usage display only.
- **The Mac's own git and curl are enough.** Nothing in the tracked git config needs a newer git than 2.37. Which git a given macOS ships was not checked.
- **`git-lfs` goes** because no repo is known to use it. A repo that does shows pointer files until it is installed again. A filter that `git lfs install` once wrote to a machine's own `~/.gitconfig` is that machine's; the cleanup below removes it on the Mac.
- **The env-file ignore rules stay** as a safety net against an agent's `git add -A` in a repo with no ignore file. The cost: such a file is also hidden from `rg` and `fd`.
- **Zed's settings are copied once.** A Mac that already has a Zed settings file keeps it, panel layout included, unless the file is deleted before the setup runs.
- **The Debian nightly job is a systemd user timer**, the counterpart of the Mac's LaunchAgent. It runs while the user is logged out only when lingering is on for that user.

## Cleanup by hand

The setup uninstalls nothing, so each existing machine is cleaned once, by hand, after the new `./install.sh` has run there. Not before: while the tool list names `delta`, mise installs it again on its next use. The builder corrects this list if what is built differs.

Debian machine:

```sh
mise uninstall delta
```

Python 3.13 stays installed until no project's virtual environment was made with it; then `mise uninstall python@3.13`.

Mac:

```sh
git lfs uninstall                 # removes the filter git-lfs wrote to ~/.gitconfig
brew uninstall git-lfs git curl   # leave any that brew says something else needs
mise uninstall delta
npm uninstall -g @earendil-works/pi-coding-agent
rm -f ~/.default-npm-packages
# Claude Code, unless Orca's usage display is wanted on the Mac
rm -f ~/.local/bin/claude && rm -rf ~/.local/share/claude
```

## Slices

### 1: The shorter tool list, the removals, omp on both systems and nightly updates on Debian

The criteria above are this slice's.
