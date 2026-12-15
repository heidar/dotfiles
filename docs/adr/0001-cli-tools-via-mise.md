# 0001: Command-line tools are installed with mise on every system

Status: accepted

## Context

The setup must work on macOS and Debian. Today every tool comes from Homebrew, which the Debian machines do not have. The same tools from apt have other names (`fd` is `fdfind`), older versions and need sudo. Homebrew on Linux works, but it is a large second system under `/home/linuxbrew`, far from the plain environment agents should get.

mise is already on both systems for language runtimes, and its registry has every command-line tool this setup keeps: `ripgrep`, `fd`, `jq`, `gh`, `fzf`, `starship`, `delta`, `neovim`, `tmux`, `uv`, and the `shellcheck`, `shfmt` and `gitleaks` this repo checks itself with.

## Decision

Cross-platform command-line tools are declared once, in the tracked mise config, and installed by mise on both systems.

That machine-wide list is the common minimum. A tool only some projects need is declared in those projects' own mise config. This repo does so for the tools its checks use.

Homebrew keeps only what is Mac-specific or that mise cannot provide: apps, fonts, Mac App Store installs, services and Mac-only formulae. apt is not used by this repo.

## Consequences

- One tool list for both systems; adding a tool is one line.
- Setting up Linux needs no sudo.
- A tool exists only where mise is on the PATH, so the environment must put it there for every kind of shell, not just an interactive one.
- Tools are downloaded from their GitHub releases rather than from a distribution's packages. mise checks checksums where the registry has them; there is no distribution maintainer in between.
- `git` and `curl` must be on a machine before the setup runs, since they fetch the repo and mise.
- Going back means moving the list into the Brewfile and an apt list, and uninstalling the mise copies.
