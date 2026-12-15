#!/usr/bin/env bash
# Checks of what the tracked files contain: what must be gone, and what must not be there.
set -euo pipefail

REPO=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
cd "$REPO"

FAILS=0
ok() { echo "ok   - $1"; }
bad() {
  FAILS=$((FAILS + 1))
  echo "FAIL - $1"
  shift
  [ $# -eq 0 ] || printf '%s\n' "$@" | sed 's/^/         /'
}

# Specs and decisions keep a record of what was removed and why, so they may name it.
files=()
while IFS= read -r f; do
  [ -f "$f" ] || continue
  case $f in
    docs/features/* | docs/adr/*) continue ;;
  esac
  files+=("$f")
done < <(git ls-files --cached --others --exclude-standard)

# The names come from the spec's "Removed" criterion, so no file outside docs/features names them.
SPEC=docs/features/0001-simplify-agent-friendly.md
# shellcheck disable=SC2016 # backticks are the markdown being read
REMOVED=$(grep -m 1 'Not installed and not mentioned' "$SPEC" | grep -o '`[^`]*`' | tr -d '`' | paste -s -d '|' -)
if [ -z "$REMOVED" ]; then
  bad "no list of removed tools found in $SPEC"
  REMOVED='^$'
fi
# also as library or file names, which use underscores instead of hyphens
REMOVED="$REMOVED|$(tr - _ <<<"$REMOVED")"
hits=$(grep -nwiE -- "$REMOVED" "${files[@]}" /dev/null || true)
if [ -z "$hits" ]; then
  ok "no removed tool is mentioned in a tracked file"
else
  bad "a removed tool is still mentioned" "$hits"
fi

hits=$(grep -nE -- '^(ruby|terraform|awscli)[[:space:]]*=' mise/global.toml || true)
if [ -z "$hits" ]; then ok "Ruby, Terraform and the AWS CLI are not in the machine-wide tool list"; else bad "machine-wide tool list names a project tool" "$hits"; fi

hits=$(grep -nE '^\[(credential|safe)' git/.gitconfig || true)
if [ -z "$hits" ]; then ok "git/.gitconfig has no credential or safe-directory section"; else bad "git/.gitconfig has a machine-specific section" "$hits"; fi

hits=$(grep -nE '^\[filter' git/.gitconfig || true)
if [ -z "$hits" ]; then ok "git/.gitconfig has no Git LFS filter (it is for machines that install git-lfs)"; else bad "git/.gitconfig requires a filter Debian lacks" "$hits"; fi

hits=$(grep -nE '^[[:space:]]*gpgsign' git/.gitconfig || true)
if [ -z "$hits" ]; then ok "git/.gitconfig does not force signing"; else bad "git/.gitconfig forces signing" "$hits"; fi

# A specific user's home directory path. /home/linuxbrew is Homebrew's, not a user's.
hits=$(grep -nE -- '(/Users/[A-Za-z0-9._-]+|/home/[A-Za-z0-9._-]+)' "${files[@]}" /dev/null | grep -v '/home/linuxbrew' || true)
if [ -z "$hits" ]; then ok "no tracked file holds a specific user's home path"; else bad "a home path is tracked" "$hits"; fi

hits=$(grep -nE -- 'scutil --set [A-Za-z]+ +"?[A-Za-z0-9_-]+"?$' "${files[@]}" /dev/null || true)
if [ -z "$hits" ]; then ok "no tracked file sets a literal hostname"; else bad "a hostname is hard-coded" "$hits"; fi

# One tool list: nothing that mise installs is also in the Brewfile.
dups=
while read -r tool; do
  [ -n "$tool" ] || continue
  if grep -qE "^(brew|cask) \"$tool\"" homebrew/Brewfile; then dups="$dups $tool"; fi
done < <(sed -n '/^\[tools\]/,/^\[/p' mise/global.toml | sed -nE 's/^"?([A-Za-z0-9_.:/-]+)"?[[:space:]]*=.*/\1/p')
if [ -z "$dups" ]; then ok "no tool is both in mise's list and in the Brewfile"; else bad "tools in both lists:$dups"; fi

if grep -qE '^node = "26"' mise/global.toml; then ok "Node is pinned to 26"; else bad "mise/global.toml does not pin Node 26"; fi

# Everything the ADR says comes from mise is in the list.
missing=
for tool in ripgrep fd jq gh fzf starship delta neovim tmux uv node python; do
  grep -qE "^\"?$tool\"?[[:space:]]*=" mise/global.toml || missing="$missing $tool"
done
if [ -z "$missing" ]; then ok "the machine-wide mise list holds the common minimum"; else bad "missing from mise/global.toml:$missing"; fi

for tool in shellcheck shfmt gitleaks github:romkatv/zsh-bin; do
  if grep -qE "^\"?${tool}\"?[[:space:]]*=" mise.toml; then ok "the repo's own mise.toml declares $tool"; else bad "mise.toml does not declare $tool"; fi
done

echo
[ "$FAILS" -eq 0 ] && echo "static checks passed" || echo "$FAILS static check(s) failed"
[ "$FAILS" -eq 0 ]
