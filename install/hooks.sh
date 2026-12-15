#!/usr/bin/env bash
# Contributor setup, once per clone of this repo: turns on its git hooks, which refuse a commit
# (its files or its message) that holds something shaped like a token or private key.
# Installing the dotfiles does not do this: it sets up a machine, not a clone.
set -euo pipefail

cd "$(dirname "${BASH_SOURCE[0]}")/.."
git config core.hooksPath .githooks
echo "Git hooks on for $PWD (core.hooksPath = .githooks)."
