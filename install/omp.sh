#!/usr/bin/env bash
# Installs omp, the coding agent, with omp's own installer, on both systems. A copy that is
# already on this machine, wherever it is, is left as it is. omp is not in mise/global.toml or the
# Brewfile: it replaces its own binary when it updates, and keeps itself up to date.
set -euo pipefail

# omp's installer puts it in ~/.local/bin, which new shells have first on PATH (shell/env.sh).
export PATH="$HOME/.local/bin:$PATH"

if command -v omp >/dev/null 2>&1; then
  echo "omp is already installed ($(command -v omp)); leaving it as it is."
  exit 0
fi

curl -fsSL https://omp.sh/install | sh
