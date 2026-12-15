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
# The installer installs into $PI_INSTALL_DIR when that is set, which need not be on PATH.
if [ -x "${PI_INSTALL_DIR:-/nonexistent}/omp" ]; then
  echo "omp is already installed (${PI_INSTALL_DIR}/omp); leaving it as it is."
  exit 0
fi
# A new copy goes where every kind of shell looks, whatever directory the caller named.
unset PI_INSTALL_DIR

# Fetched over https only, to a file, and run only when the whole download arrived: a dropped
# connection never runs half a script. The installer then checks the signature of the binary.
installer=$(mktemp)
trap 'rm -f "$installer"' EXIT
curl --proto '=https' --proto-redir '=https' --tlsv1.2 -fsSL https://omp.sh/install -o "$installer"
sh "$installer"
