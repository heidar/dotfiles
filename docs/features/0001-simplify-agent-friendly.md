# 0001: A smaller setup that works on Mac and Debian, for people and agents

Issue: https://github.com/heidar/dotfiles/issues/1

## Why

The setup grew by accretion and only works on a Mac. Three things hurt:

- **Agents get an odd shell.** `cd`, `ls` and `cat` are aliased to other programs, and Homebrew and mise are only on the PATH of an interactive zsh. A command an agent runs can behave differently from what it expects, or not find a tool at all.
- **Linux machines are set up by hand.** More development now happens on Debian machines. Their config is a hand copy that has already drifted from this repo.
- **The repo is public and tools write into it.** Home-directory configs are symlinks into the repo, so a tool that edits its config edits a public file. Machine-specific lines have already been committed this way.

There is also no check to run, so nobody, person or agent, can prove a change works without running the whole install on a Mac.

## What changes

The setup is three layers:

| Layer | Machines | Holds |
|---|---|---|
| Base | Every machine | Environment, git config, Node, Python, core command-line tools |
| Interactive | Every machine | Prompt, fuzzy history search, history, editor config |
| Workstation | Mac only | Apps, macOS settings, LaunchAgents, Touch ID, hostname |

- A Debian machine is set up with one command and gets the base and interactive layers, nothing personal. Every Debian machine gets the same; there is no per-machine choice to make.
- The machine-wide tool list is the common minimum. A tool that only some projects need is declared by those projects, this repo included.
- The interactive layer adds commands; it never changes what a standard command does.
- Each machine keeps its own differences in untracked local files. Nothing a tool writes on a machine lands in the repo.
- The command-line tools come from one list for both systems (see ADR 0001).
- Unused tools and the plumbing around them are gone.
- One command checks the repo, and CI runs it on every pull request.

## Acceptance criteria

### Any machine

- A step that only puts config in place runs with no sudo and no prompt, on Mac and Debian. Running it twice changes nothing the second time.
- In a new login session, `bash -c 'command -v rg fd jq gh tmux node python uv'` finds every tool. So does `ssh <machine> 'command -v rg node'`. On the Mac, so does `zsh -c`.
- In an interactive shell, `type cd cat grep find` shows the shell's or the system's own. `ls` runs the system `ls`; a colour flag is the only alias allowed on it.
- Ctrl-R opens a fuzzy history search. The prompt shows the git branch.
- After `git config --global foo.bar baz`, `gh auth setup-git`, `mise use -g <tool>` and appending a line to the shell's rc file in the home directory, `git status` in this repo is clean.
- `nvim` starts with no network access and downloads nothing. Its colours, and the fuzzy finder's, follow the terminal's theme.
- A machine with a signing key named in its local git config signs commits. A machine without one commits unsigned, with no error.

### Debian

- On a fresh Debian 13 with `git`, `curl` and `libatomic1`, cloning the repo and running one command sets up the base and interactive layers. It needs no sudo.
- Without `libatomic1`, that command stops early and names the package to install.
- No app, macOS setting or personal service is installed there.
- The login shell is still bash.

### Mac

- `./install.sh` on a Mac still installs the apps, applies the macOS settings, loads both LaunchAgents and enables Touch ID for sudo.
- The login shell is still zsh, with suggestions as you type and syntax colours, and no plugin manager.
- The nightly update still runs and logs to `~/Library/Logs/brew-maint.log`.
- The hostname is set only when the machine's untracked settings name one.

### Removed

- Not installed and not mentioned in any tracked file: `antidote`, `bat`, `bat-extras`, `btop`, `direnv`, `eza`, `ffmpeg`, `httpie`, `imagemagick`, `lazygit`, `libyaml`, `lnav`, `overmind`, `pam-reattach`, `postgresql`, `zoxide`.
- Not in the machine-wide tool list: Ruby, Terraform, the AWS CLI.
- `git/.gitconfig` has no credential-helper or safe-directory section. No tracked file holds a hostname, a private project name or a specific user's home path.

### Checks

- One documented command lints every shell script and tests the config-only step against a temporary home directory. It passes on Mac and Debian.
- The linters and the secret scanner that command needs come with this repo: on a machine with only the setup above, cloning the repo and running the command works.
- CI runs that command on Linux and macOS for every pull request, and finishes within 5 minutes.
- A commit to this repo that adds something shaped like a token or private key is refused before it is made, and fails CI.

### Docs

- `README.md` has install steps for both systems. `AGENTS.md`, `docs/PRODUCT.md` and `docs/ARCHITECTURE.md` describe the layers, the local files and the check command, and nothing that no longer exists.

### Before the existing machine is moved

- Each project on the existing Debian machine that used a global npm package declares that tool itself, in a pull request on its own repo, opened before the machine is moved over.

## Out of scope

- Agent tooling: which agent CLIs are installed where, agent skills, `~/.claude`, a global `AGENTS.md`. Claude Code is installed as today, on the Mac only.
- Credentials. Which tokens and keys a machine holds is decided per machine, by hand.
- Which apps are installed on the Mac.
- Other repos, apart from the pull requests under "Before the existing machine is moved": each declares one tool and changes nothing else. Moving any other tool into the project that uses it is that project's change.
- Making the repo private, or rewriting its history.
- Linux other than Debian; desktop apps on Linux; anything on Linux that needs sudo.
- Changing the login shell on either system.

## Assumptions

- **Each system keeps its default shell**: zsh on the Mac, bash on Debian. Changing it needs sudo, and on Linux it would change the shell agents inherit. The cost is no suggestions-as-you-type on Linux.
- **tmux stays, overmind goes.** tmux is wanted for the odd background job; no Procfile was found.
- **`pam-reattach` goes** because it only matters for Touch ID inside tmux, which is now rare. Touch ID for sudo itself stays.
- **`direnv` goes.** No `.envrc` was found on the Debian machine, and mise already loads env files. Unchecked on the Mac.
- **Signing is per machine.** The tracked git config no longer forces it; a machine turns it on in its local config beside its key. The Mac keeps signing with its signing-only key, as today. A new Linux machine works at once, unsigned, and can be given a key later.
- **`uv` is added** to the machine-wide list, as the way to run a Python script with its dependencies.
- **Node is 26, the current release.** Its official Linux build needs the system library `libatomic1`, which a minimal Debian lacks. That package is a prerequisite beside `git` and `curl`, installed by hand with apt before the setup runs; the setup itself still uses no sudo.
- **Terraform and the AWS CLI leave the machine-wide list** for the projects that use them. A machine that wants either everywhere adds it to its own untracked tool list.
- **The npm packages installed with Node (one coding agent today) stay Mac only**, as now. Which agents go on which machine is the agent-tooling feature's question, not this one's.
- **`ffmpeg` and `imagemagick` go.** Nothing needs them now. They are system packages, so a project that comes to need one says so in its own setup and it is installed on that machine then.
- **`cocoapods` and Xcode stay** on the Mac, for mobile work. **`curl`, `git-lfs` and every app stay** too, unreviewed.
- **The nightly update stays Mac only.**
- **The existing Debian machine is moved over as the review step**, after the build: its current git config and shell rc are backed up first, and what they do today keeps working from local files. Its hand-installed global npm packages are not carried over: each belongs to a project or is going. It signs commits from then on, with its own signing-only key, once that key is registered with GitHub.

## Slices

### 1: The three-layer setup, on both systems, with its checks

Every criterion above is this slice's, except the one under "Before the existing machine is moved".

### 2: Projects declare the tools they took from the machine

In parallel with slice 1. The criterion under "Before the existing machine is moved" is this slice's. Nothing in this repo changes: the work is one pull request on each project's own repo, which the human merges.
