#!/usr/bin/env bash
# Checks of what the tracked files contain. The repo is public: nothing personal goes in.
set -euo pipefail

cd "$(dirname "${BASH_SOURCE[0]}")/.."

FAILS=0
ok() { echo "ok   - $1"; }
bad() {
  FAILS=$((FAILS + 1))
  echo "FAIL - $1"
  shift
  [ $# -eq 0 ] || printf '%s\n' "$@" | sed 's/^/         /'
}

files=()
while IFS= read -r f; do
  [ ! -f "$f" ] || files+=("$f")
done < <(git ls-files --cached --others --exclude-standard)

hits=$(grep -nE -- '(/Users/[A-Za-z0-9._-]+|/home/[A-Za-z0-9._-]+)' "${files[@]}" /dev/null || true)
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

# A repo path the docs name in backticks exists.
missing=
for doc in README.md AGENTS.md; do
  # shellcheck disable=SC2016 # backticks are the markdown being read
  while IFS= read -r p; do
    p=${p#./}
    case $p in */*) ;; *) continue ;; esac
    case $p in '~'* | /* | *'*'* | *'<'* | *' '* | *'$'* | http*) continue ;; esac
    [ -e "$p" ] || missing="$missing $doc:$p"
  done < <(grep -o '`[^`]*`' "$doc" | tr -d '`' | sort -u)
done
if [ -z "$missing" ]; then ok "every repo path the docs name exists"; else bad "the docs name paths that do not exist:$missing"; fi

echo
[ "$FAILS" -eq 0 ] && echo "static checks passed" || echo "$FAILS static check(s) failed"
[ "$FAILS" -eq 0 ]
