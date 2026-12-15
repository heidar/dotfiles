#!/usr/bin/env bash
# Tests of the config-only step (install/config.sh) and of what it sets up.
# Every test runs against a temporary home directory; the real one is never touched.
set -euo pipefail

REPO=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
TMP=$(mktemp -d)
trap 'rm -rf "$TMP"' EXIT

# A clean environment: nothing from the machine running the tests leaks into git or the shells.
unset XDG_CONFIG_HOME XDG_DATA_HOME XDG_CACHE_HOME GIT_CONFIG_GLOBAL GIT_DIR GIT_INDEX_FILE GIT_WORK_TREE ZDOTDIR BASH_ENV ENV
export GIT_CONFIG_NOSYSTEM=1 GIT_CONFIG_SYSTEM=/dev/null

# A sudo that records the call and fails: the config-only step must never reach it.
STUBS=$TMP/stubs
mkdir -p "$STUBS"
cat >"$STUBS/sudo" <<EOF
#!/bin/sh
echo "\$@" >>"$TMP/sudo.log"
exit 1
EOF
chmod +x "$STUBS/sudo"
: >"$TMP/sudo.log"

PASSES=0
FAILS=0
H=
n=0

pass() {
  PASSES=$((PASSES + 1))
  echo "ok   - $1"
}
fail() {
  FAILS=$((FAILS + 1))
  echo "FAIL - $1"
  shift
  for line in "$@"; do echo "         $line"; done
}

# check <description> <command...>: the command's exit status is the verdict.
check() {
  local desc=$1
  shift
  if "$@" >"$TMP/out" 2>&1; then
    pass "$desc"
  else
    fail "$desc" "$(head -20 "$TMP/out")"
  fi
}

new_home() {
  n=$((n + 1))
  H=$TMP/home$n
  mkdir -p "$H"
}

config() { # config [OS]: run the config-only step as a user with no terminal
  env HOME="$H" PATH="$STUBS:$PATH" DOTFILES_OS="${1:-Linux}" bash "$REPO/install/config.sh" </dev/null
}

# A new session with the user's own minimal PATH, so anything found came from the config.
fresh() {
  env -i HOME="$H" PATH=/usr/bin:/bin TERM=dumb LANG=C "$@"
}

snapshot() { # one line per entry under $H: type, content hash or link target
  (
    cd "$H"
    find . -mindepth 1 | LC_ALL=C sort | while read -r f; do
      if [ -L "$f" ]; then
        echo "$f -> $(readlink "$f")"
      elif [ -f "$f" ]; then
        echo "$f $(cksum <"$f")"
      else
        echo "$f dir"
      fi
    done
  )
}

repo_state() {
  git -C "$REPO" status --porcelain --untracked-files=all
}

has_line() { grep -qxF -- "$1" "$2"; }
on_path() { case ":$1:" in *":$2:"*) return 0 ;; *) return 1 ;; esac; }

# --------------------------------------------------------------------------
echo "# config-only step: no sudo, no prompt, safe to repeat"

for os in Linux Darwin; do
  new_home
  cp "$REPO/tests/fixtures/debian.bashrc" "$H/.bashrc"
  cp "$REPO/tests/fixtures/debian.profile" "$H/.profile"
  before=$(repo_state)
  if config "$os" >"$TMP/run1" 2>&1; then
    pass "$os: first run succeeds with no terminal"
  else
    fail "$os: first run succeeds with no terminal" "$(tail -10 "$TMP/run1")"
  fi
  snapshot >"$TMP/snap1"
  config "$os" >"$TMP/run2" 2>&1 || fail "$os: second run succeeds" "$(tail -10 "$TMP/run2")"
  snapshot >"$TMP/snap2"
  check "$os: second run changes nothing in the home directory" diff "$TMP/snap1" "$TMP/snap2"
  check "$os: the repo working tree is unchanged by the step" test "$before" = "$(repo_state)"
  check "$os: sudo was never called" test ! -s "$TMP/sudo.log"
done

new_home
env HOME="$H" PATH="$STUBS:$PATH" bash "$REPO/install/config.sh" </dev/null >/dev/null 2>&1
if [ "$(uname -s)" = Darwin ]; then native=.zshenv; else native=.bashrc; fi
check "the system is detected without an override (expects $native)" test -s "$H/$native"
check "the repo's own commits are checked by the pre-commit hook" test "$(git -C "$REPO" config core.hooksPath)" = .githooks

# --------------------------------------------------------------------------
echo "# tools writing to their own config never write into the repo"

new_home
cp "$REPO/tests/fixtures/debian.bashrc" "$H/.bashrc"
cp "$REPO/tests/fixtures/debian.profile" "$H/.profile"
config Darwin >/dev/null
before=$(repo_state)
(
  export HOME="$H"
  git config --global foo.bar baz
  # what `gh auth setup-git` writes
  git config --global 'credential.https://github.com.helper' '!gh auth git-credential'
  cd "$H"
  mise use -g jq@system    # a tool the tracked list declares
  mise use -g shfmt@system # one it does not
  mise settings experimental=true
  echo 'export FROM_TOOL=1' >>"$H/.bashrc"
  echo 'export FROM_TOOL=1' >>"$H/.profile"
  echo 'export FROM_TOOL=1' >>"$H/.zshrc"
  echo 'export FROM_TOOL=1' >>"$H/.zshenv"
) >"$TMP/out" 2>&1 || fail "tools can write their own config" "$(tail -10 "$TMP/out")"
check "git status in the repo stays as it was" test "$before" = "$(repo_state)"
check "git config --global wrote into the home directory" test "$(git config --file "$H/.gitconfig" foo.bar)" = baz
check "mise use -g of a tool the repo does not list wrote the machine's own list" grep -q 'shfmt' "$H/.config/mise/config.toml"
config Darwin >/dev/null
check "re-running keeps what the tools wrote" grep -q 'foo' "$H/.gitconfig"
check "re-running keeps the line appended to .bashrc" test "$(grep -c 'FROM_TOOL' "$H/.bashrc")" = 1
check "re-running keeps the line appended to .zshrc" test "$(grep -c 'FROM_TOOL' "$H/.zshrc")" = 1

# --------------------------------------------------------------------------
echo "# the tracked config is in effect, without being linked to"

new_home
config Linux >/dev/null
check "git reads the tracked config (init.defaultBranch)" test "$(HOME=$H git config --global --includes init.defaultBranch)" = main
check "git has no credential helper from the tracked config" test -z "$(HOME=$H git config --global --includes --get-regexp '^credential\.' || true)"
check "git has no safe.directory from the tracked config" test -z "$(HOME=$H git config --global --includes --get-all safe.directory || true)"
check "the home .gitconfig is the machine's own file, not a link into the repo" test ! -L "$H/.gitconfig"
check "mise tool list is read from the tracked config" sh -c "cd '$H' && HOME='$H' mise config ls | grep -q 'conf.d/dotfiles.toml.*ripgrep'"
check "no file a tool writes to is a link into the repo" sh -c "
  cd '$H'
  for f in .gitconfig .bashrc .profile .zshrc .zshenv .zprofile .config/mise/config.toml .config/mise/conf.d/dotfiles.toml; do
    [ ! -L \"\$f\" ] || exit 1
  done"

# --------------------------------------------------------------------------
echo "# environment: tools are on PATH for every kind of shell"

new_home
cp "$REPO/tests/fixtures/debian.bashrc" "$H/.bashrc"
cp "$REPO/tests/fixtures/debian.profile" "$H/.profile"
config Linux >/dev/null
shims=$H/.local/share/mise/shims
login=$(fresh bash -lc 'echo "$PATH"')
check "bash login shell has mise shims on PATH" on_path "$login" "$shims"
check "bash login shell has ~/.local/bin on PATH" on_path "$login" "$H/.local/bin"
# sshd runs `bash -c` as a non-login, non-interactive shell that still reads ~/.bashrc
nonint=$(fresh bash -c '. "$HOME/.bashrc"; echo "$PATH"')
check "non-interactive bash reading ~/.bashrc has mise shims despite Debian's early return" on_path "$nonint" "$shims"
check "EDITOR is nvim in a login shell" test "$(fresh bash -lc 'echo "$EDITOR"')" = nvim

if command -v zsh >/dev/null 2>&1; then
  new_home
  config Darwin >/dev/null
  zc=$(fresh zsh -c 'echo "$PATH"')
  check "zsh -c has mise shims on PATH" on_path "$zc" "$H/.local/share/mise/shims"
  zl=$(fresh zsh -lc 'echo "$PATH"')
  check "zsh login shell has mise shims on PATH" on_path "$zl" "$H/.local/share/mise/shims"
else
  echo "skip - zsh is not installed: zsh environment checks"
fi

# --------------------------------------------------------------------------
echo "# interactive shell: standard commands stay standard"

new_home
cp "$REPO/tests/fixtures/debian.bashrc" "$H/.bashrc"
cp "$REPO/tests/fixtures/debian.profile" "$H/.profile"
config Linux >/dev/null
kinds=$(fresh bash -ic 'type -t cd cat grep find egrep fgrep' 2>/dev/null | tr '\n' ' ')
check "bash: cd is a builtin; cat, grep, find, egrep, fgrep are files" test "$kinds" = "builtin file file file file file "
check "bash: ls is aliased to nothing but a colour flag" sh -c "
  a=\$(env -i HOME='$H' PATH=/usr/bin:/bin bash -ic 'alias ls' 2>/dev/null)
  case \"\$a\" in \"alias ls='ls --color=auto'\"|\"alias ls='ls -G'\") exit 0 ;; esac
  echo \"\$a\"; exit 1"
check "bash: no aliases other than ls and the user's own" test -z "$(fresh bash -ic 'alias' 2>/dev/null | grep -vE "^alias (ls|ll)=" || true)"

if command -v zsh >/dev/null 2>&1; then
  new_home
  config Darwin >/dev/null
  zk=$(fresh zsh -ic 'whence -w cd cat grep find' 2>/dev/null | tr '\n' ' ')
  check "zsh: cd is a builtin; cat, grep, find are commands" test "$zk" = "cd: builtin cat: command grep: command find: command "
  za=$(fresh zsh -ic 'alias' 2>/dev/null | grep -vE '^(run-help|which-command)=' || true) # zsh's own
  check "zsh: the only alias is a colour flag on ls" test "$za" = "ls='ls -G'"
fi

# --------------------------------------------------------------------------
echo "# git: signing is per machine"

new_home
config Linux >/dev/null
ssh-keygen -q -t ed25519 -N '' -C test -f "$H/signing_key" >/dev/null
repo=$TMP/signed
git init -q "$repo"
printf '[user]\n\tname = Test\n\temail = test@example.invalid\n' >"$H/.gitconfig.local"
unsigned=$(
  cd "$repo"
  HOME="$H" git commit -q --allow-empty -m unsigned 2>&1 && HOME="$H" git cat-file commit HEAD
)
check "no signing key: commit succeeds, unsigned, no error" sh -c "! printf '%s' \"\$1\" | grep -q gpgsig && ! printf '%s' \"\$1\" | grep -qi 'error\|fatal'" _ "$unsigned"
printf '\tsigningkey = %s\n' "$H/signing_key.pub" >>"$H/.gitconfig.local"
config Linux >/dev/null
signed=$(
  cd "$repo"
  HOME="$H" git commit -q --allow-empty -m signed 2>&1 && HOME="$H" git cat-file commit HEAD
)
check "signing key in the local config: commit is signed" sh -c "printf '%s' \"\$1\" | grep -q '^gpgsig -----BEGIN SSH SIGNATURE'" _ "$signed"
check "enabling signing from the key is idempotent" sh -c "[ \"\$(grep -c gpgsign '$H/.gitconfig.local')\" = 1 ]"

# --------------------------------------------------------------------------
echo "# a Mac set up by the old installer is moved over without writing into the repo"

new_home
mkdir -p "$H/.config/mise" "$H/.config/zed"
ln -s "$REPO/zsh/.zshrc" "$H/.zshrc"
ln -s "$REPO/zsh/.zsh_plugins.txt" "$H/.zsh_plugins.txt"
ln -s "$REPO/git/.gitconfig" "$H/.gitconfig"
ln -s "$REPO/git/.gitignore_global" "$H/.gitignore_global"
ln -s "$REPO/mise/config.toml" "$H/.config/mise/config.toml"
ln -s "$REPO/zed/settings.json" "$H/.config/zed/settings.json"
printf '[user]\n\tname = Old\n\temail = old@example.invalid\n\tsigningkey = ~/.ssh/old\n' >"$H/.gitconfig.local"
before=$(repo_state)
config Darwin >/dev/null
check "old links into the repo are gone" sh -c "
  cd '$H'
  for f in .zshrc .zsh_plugins.txt .gitconfig .gitignore_global .config/mise/config.toml .config/zed/settings.json; do
    if [ -L \"\$f\" ] && case \$(readlink \"\$f\") in '$REPO'/*) true ;; *) false ;; esac; then echo \"\$f still links into the repo\"; exit 1; fi
  done"
check "the old machine-local git identity is kept" test "$(git config --file "$H/.gitconfig.local" user.name)" = Old
check "the old signing key now turns signing on (as the tracked config used to)" test "$(git config --file "$H/.gitconfig.local" commit.gpgsign)" = true
check "Zed settings stay a file Zed may write" sh -c "[ -f '$H/.config/zed/settings.json' ] && [ ! -L '$H/.config/zed/settings.json' ]"
(
  export HOME="$H"
  cd "$H"
  git config --global foo.bar baz
  echo '{}' >"$H/.config/zed/settings.json"
  mise use -g jq@system
  mise use -g shfmt@system
) >/dev/null 2>&1
check "tool writes after the move leave the repo untouched" test "$before" = "$(repo_state)"

# --------------------------------------------------------------------------
echo "# hostname is set only when the machine's own settings name one"

stubs2=$TMP/macstubs
mkdir -p "$stubs2"
for tool in scutil defaults; do
  cat >"$stubs2/$tool" <<EOF
#!/bin/sh
echo "$tool \$@" >>"$TMP/mac.log"
EOF
  chmod +x "$stubs2/$tool"
done
cat >"$stubs2/sudo" <<'EOF'
#!/bin/sh
exec "$@"
EOF
chmod +x "$stubs2/sudo"

new_home
: >"$TMP/mac.log"
env HOME="$H" PATH="$stubs2:$PATH" bash "$REPO/install/hostname.sh" </dev/null >/dev/null 2>&1
check "no local settings: hostname is not touched" test ! -s "$TMP/mac.log"
mkdir -p "$H/.config/dotfiles"
echo 'DOTFILES_HOSTNAME=testhost' >"$H/.config/dotfiles/local.env"
env HOME="$H" PATH="$stubs2:$PATH" bash "$REPO/install/hostname.sh" </dev/null >/dev/null 2>&1
check "local settings name a host: scutil sets all three names" test "$(grep -c '^scutil --set .* testhost$' "$TMP/mac.log")" = 3

# --------------------------------------------------------------------------
echo "# a commit that adds a token or private key is refused before it is made"

mkrepo() {
  rm -rf "$TMP/hooked"
  git init -q "$TMP/hooked"
  git -C "$TMP/hooked" config user.name Test
  git -C "$TMP/hooked" config user.email test@example.invalid
  git -C "$TMP/hooked" config commit.gpgsign false
  git -C "$TMP/hooked" config core.hooksPath "$REPO/.githooks"
}
# Built at run time so this file holds nothing token-shaped itself.
rand=$(head -c 900 /dev/urandom | base64 | tr -dc 'A-Za-z0-9')
token="ghp_${rand:0:36}"
key=$(
  printf '%s%s%s\n' '-----BEGIN ' 'OPENSSH PRIVATE KEY' '-----'
  printf '%s' "${rand:36:350}" | fold -w 70
  printf '\n%s%s%s\n' '-----END ' 'OPENSSH PRIVATE KEY' '-----'
)

mkrepo
echo "hello" >"$TMP/hooked/clean.txt"
git -C "$TMP/hooked" add clean.txt
check "a clean commit goes through" git -C "$TMP/hooked" commit -q -m clean

mkrepo
echo "token = $token" >"$TMP/hooked/notes.txt"
git -C "$TMP/hooked" add notes.txt
check "a token-shaped string refuses the commit" sh -c "! git -C '$TMP/hooked' commit -q -m token"
check "...and no commit was made" sh -c "! git -C '$TMP/hooked' rev-parse -q --verify HEAD"

mkrepo
printf '%s\n' "$key" >"$TMP/hooked/id"
git -C "$TMP/hooked" add id
check "a private key refuses the commit" sh -c "! git -C '$TMP/hooked' commit -q -m key"

# --------------------------------------------------------------------------
echo
echo "$PASSES passed, $FAILS failed"
[ "$FAILS" -eq 0 ]
