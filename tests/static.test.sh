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
# Spec 0002 drops one more tool: its criterion names it first, then the places it may stay.
SPEC2=docs/features/0002-near-defaults-omp-only.md
# shellcheck disable=SC2016
REMOVED2=$(grep -m 1 -i 'is not installed and not mentioned' "$SPEC2" | grep -o '`[^`]*`' | head -n 1 | tr -d '`' || true)
if [ -z "$REMOVED2" ]; then
  bad "no removed tool found in $SPEC2"
else
  REMOVED="$REMOVED|$REMOVED2"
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
if [ -z "$hits" ]; then ok "git/.gitconfig has no Git LFS filter"; else bad "git/.gitconfig sets a filter" "$hits"; fi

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
for tool in ripgrep fd jq gh fzf starship neovim tmux uv node python; do
  grep -qE "^\"?$tool\"?[[:space:]]*=" mise/global.toml || missing="$missing $tool"
done
if [ -z "$missing" ]; then ok "the machine-wide mise list holds the common minimum"; else bad "missing from mise/global.toml:$missing"; fi

for tool in shellcheck shfmt gitleaks github:romkatv/zsh-bin; do
  if grep -qE "^\"?${tool}\"?[[:space:]]*=" mise.toml; then ok "the repo's own mise.toml declares $tool"; else bad "mise.toml does not declare $tool"; fi
done

# --- spec 0002 ---------------------------------------------------------------------------

want() { # want <description> <command...>: the command's exit status is the verdict
  local desc=$1
  shift
  if "$@" >/dev/null 2>&1; then ok "$desc"; else bad "$desc"; fi
}
gone() { [ ! -e "$1" ]; }
has() { grep -qE -- "$1" "$2"; }
lacks() { ! grep -qE -- "$1" "$2"; }

# Tools
want "Python is 3.14" has '^python = "3\.14"' mise/global.toml
want "mise waits 7 days before installing a new release" has '^minimum_release_age = "7d"' mise/global.toml
want "the Brewfile has no curl, git or git-lfs" lacks '^(brew|cask) "(curl|git|git-lfs)"' homebrew/Brewfile
want "the Brewfile still has the font" has '^cask "font-monaspice-nerd-font"' homebrew/Brewfile
want "omp is in neither the mise list nor the Brewfile (it has its own installer)" sh -c "! grep -qiw omp mise/global.toml homebrew/Brewfile"
want "git/lfs.gitconfig is gone" gone git/lfs.gitconfig
want "mise/default-npm-packages is gone" gone mise/default-npm-packages
want "nothing links default-npm-packages" sh -c "! grep -q 'default-npm-packages' install/config.sh install.sh shell/env.sh"
want "install.sh has no Claude Code step" lacks 'claude' install.sh
want "README.md does not ask for Tailscale" sh -c "! grep -qi tailscale README.md"
want "shell/env.sh does not put Homebrew's curl first" lacks 'curl' shell/env.sh
want "install.sh installs omp with its own installer, on both systems" sh -c "grep -q 'install/omp.sh' install.sh && [ \$(grep -c 'install/omp.sh' install.sh) -ge 2 ]"
want "the omp installer script uses omp's own installer" has 'https://omp\.sh/install' install/omp.sh
want "...fetched over https only, and run from a file, not piped into a shell" sh -c "grep -q -e \"--proto '=https'\" install/omp.sh && ! grep -v '^#' install/omp.sh | grep -qE '\\| *(ba)?sh'"

# Git
cfg() { git config --file git/.gitconfig "$@"; }
want "git/.gitconfig has no aliases" sh -c "[ -z \"\$(git config --file git/.gitconfig --get-regexp '^alias\\.')\" ]"
want "git/.gitconfig sets no pager, no interactive filter and no section for the dropped tool" sh -c "! git config --file git/.gitconfig --list | grep -qE '^(core\\.pager|interactive\\.|$REMOVED2\\.)'"
want "git/.gitconfig no longer states push.default" sh -c "! git config --file git/.gitconfig --get push.default"
settings=$(git config --file git/.gitconfig --list | sed '/^include\.path=/d' | LC_ALL=C sort | paste -s -d ' ' -)
expected="core.editor=nvim diff.colormoved=default fetch.prune=true gpg.format=ssh gpg.ssh.allowedsignersfile=~/.ssh/allowed_signers init.defaultbranch=main merge.conflictstyle=zdiff3 pull.rebase=true push.autosetupremote=true"
if [ "$settings" = "$expected" ]; then ok "every other setting in git/.gitconfig is as before"; else bad "git/.gitconfig settings changed" "$settings"; fi
for pat in '.AppleDouble' '.zed/' '*.swo' '*.log' 'tmp/' 'node_modules/'; do
  want "the global ignore rules lost $pat" sh -c "! grep -qxF -- '$pat' git/.gitignore_global"
done
for pat in '.DS_Store' '*.swp' '.env' '.env.local' '.env.*.local' '**/.claude/settings.local.json'; do
  want "the global ignore rules keep $pat" grep -qxF -- "$pat" git/.gitignore_global
done

# Editors and terminal
for line in font-size confirm-close-surface shell-integration clipboard-read clipboard-paste-protection; do
  want "ghostty/config lost $line" lacks "^${line}[[:space:]]*=" ghostty/config
done
for line in font-family theme macos-titlebar-style window-padding-x window-padding-y mouse-hide-while-typing scrollback-limit copy-on-select term; do
  want "ghostty/config keeps $line" has "^${line}[[:space:]]*=" ghostty/config
done
want "Zed's panels have no dock setting" lacks '"dock"' zed/settings.json
for key in ui_font_size buffer_font_size favorite_models model_parameters; do
  want "zed/settings.json lost $key" lacks "\"$key\"" zed/settings.json
done
for key in tab_size buffer_font_family vim_mode theme autosave telemetry; do
  want "zed/settings.json keeps $key" has "\"$key\"" zed/settings.json
done
if command -v jq >/dev/null 2>&1; then
  want "zed/settings.json is valid once its comments are dropped" sh -c "grep -v '^//' zed/settings.json | jq -e . >/dev/null"
fi

# Shell
want "shell/interactive.bash has no macOS branch" sh -c "! grep -qE 'Darwin|ls -G' shell/interactive.bash"
want "the prompt is not started on a dumb terminal (bash)" has 'TERM:-}" != dumb|TERM:-}" = dumb' shell/interactive.bash
want "the prompt is not started on a dumb terminal (zsh)" has 'TERM:-\} != dumb|TERM:-\} = dumb' shell/interactive.zsh

# Updates on Debian
UNIT=install/dotfiles-update.service
TIMER=install/dotfiles-update.timer
want "a systemd user timer runs every night" has '^OnCalendar=\*-\*-\* 03:' "$TIMER"
want "the timer starts with the user's timers" has '^WantedBy=timers.target' "$TIMER"
want "the update service updates mise itself" has 'self-update --yes' "$UNIT"
# shellcheck disable=SC2016 # the patterns name shell variables the unit expands
want "the update service upgrades the tools install/nightly.sh lists for this machine, not every tool" has 'upgrade --yes \$TOOLS' "$UNIT"
want "the update service runs the mise this machine has" has '\$\{MISE_BIN\}' "$UNIT"
want "the update service leaves a log" has '^StandardOutput=append:' "$UNIT"
want "the update units never name omp" sh -c "! grep -hv '^#' $UNIT $TIMER install/com.user.brew-maint.plist | grep -qiw omp"
want "the Mac's nightly update still runs brew and mise" sh -c "grep -q 'brew upgrade' install/com.user.brew-maint.plist && grep -q 'mise upgrade' install/com.user.brew-maint.plist"
want "install.sh sets the Debian timer up" sh -c "grep -q 'install/nightly.sh' install.sh"

# Docs
want "the repo has no CI workflow" gone .github/workflows
want "no doc says CI runs anything" sh -c "! grep -qw CI README.md AGENTS.md docs/PRODUCT.md docs/ARCHITECTURE.md"
want "AGENTS.md sets no CI budget" lacks 'ci_budget' AGENTS.md
want "README.md tells a new Debian machine's owner to install unattended-upgrades" sh -c "grep -q 'apt install.*unattended-upgrades' README.md"
want "install/prereqs.sh does not check for unattended-upgrades" sh -c "! grep -q unattended-upgrades install/prereqs.sh install.sh"
section=$(sed -n '/^## How config reaches a machine/,/^## /p' AGENTS.md | sed '1d;$d' | sed '/^$/d')
if [ "$(wc -l <<<"$section")" -eq 1 ] && grep -q 'docs/ARCHITECTURE.md' <<<"$section"; then
  ok "AGENTS.md keeps the config rule in one sentence that points to docs/ARCHITECTURE.md"
else
  bad "AGENTS.md's section on how config reaches a machine is not one sentence with a pointer" "$section"
fi
want "docs/ARCHITECTURE.md says why omp is not in the tool list" sh -c "grep -qi 'omp' docs/ARCHITECTURE.md && grep -qi 'installer' docs/ARCHITECTURE.md"
# A path the four docs name in backticks exists.
missing=
for doc in README.md AGENTS.md docs/PRODUCT.md docs/ARCHITECTURE.md; do
  # shellcheck disable=SC2016 # backticks are the markdown being read
  while IFS= read -r p; do
    p=${p#./}
    case $p in */*) ;; *) continue ;; esac
    case $p in '~'* | /* | *'*'* | *'<'* | *' '* | *'$'* | http* | *'..'* | *.local | *.bak* | mise/config.toml) continue ;; esac # the last one is named to say it must not exist
    [ -e "$p" ] || missing="$missing $doc:$p"
  done < <(grep -o '`[^`]*`' "$doc" | tr -d '`' | sort -u)
done
if [ -z "$missing" ]; then ok "every repo path the docs name exists"; else bad "the docs name paths that do not exist:$missing"; fi

echo
[ "$FAILS" -eq 0 ] && echo "static checks passed" || echo "$FAILS static check(s) failed"
[ "$FAILS" -eq 0 ]
