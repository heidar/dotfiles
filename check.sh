#!/usr/bin/env bash
# The one check: lints every shell script, checks the tracked files, tests the config-only step
# against temporary home directories and scans for secrets. Needs only git and mise; the
# linters and the scanner (see mise.toml) are installed by mise on first use.
#
#   ./check.sh
set -euo pipefail

cd "$(dirname "${BASH_SOURCE[0]}")"

if [ -z "${DOTFILES_CHECK_INSIDE:-}" ]; then
  if ! command -v mise >/dev/null 2>&1; then
    echo "check.sh: mise is not installed. Run ./install.sh, or see https://mise.jdx.dev" >&2
    exit 1
  fi
  # Running this script already means trusting this repo's mise.toml.
  export MISE_TRUSTED_CONFIG_PATHS="$PWD"
  exec mise exec shellcheck shfmt gitleaks -- env DOTFILES_CHECK_INSIDE=1 bash "$0" "$@"
fi

# Shell scripts: by extension or by shebang. zsh is checked for syntax only: shellcheck and
# shfmt do not know it.
bash_scripts=()
zsh_scripts=()
while IFS= read -r f; do
  [ -f "$f" ] && [ ! -L "$f" ] || continue
  first=$(head -n 1 "$f" || true)
  case $f in
    *.zsh) zsh_scripts+=("$f") ;;
    *.sh | *.bash) bash_scripts+=("$f") ;;
    *)
      case $first in
        '#!'*zsh*) zsh_scripts+=("$f") ;;
        '#!'*bash* | '#!'*/sh | '#!'*' sh') bash_scripts+=("$f") ;;
      esac
      ;;
  esac
done < <(git ls-files --cached --others --exclude-standard)

step() { printf '\n==> %s\n' "$1"; }

step "shellcheck (${#bash_scripts[@]} scripts)"
shellcheck "${bash_scripts[@]}"

step "shfmt"
shfmt -i 2 -ci -d "${bash_scripts[@]}"

if command -v zsh >/dev/null 2>&1; then
  step "zsh -n (${#zsh_scripts[@]} scripts)"
  for f in "${zsh_scripts[@]}"; do zsh -n "$f"; done
else
  echo "zsh is not installed: skipping the zsh syntax check"
fi

step "tracked files"
bash tests/static.test.sh

step "config-only step"
bash tests/config.test.sh

step "secrets in history"
gitleaks git --redact --no-banner --log-level warn

printf '\nAll checks passed.\n'
