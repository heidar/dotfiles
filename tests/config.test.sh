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

# zsh is the Mac's shell; a machine without one (stock Debian) runs these tests with the static
# build ./check.sh provides.
ZSH=$(command -v zsh || true)

refused() { ! "$@"; }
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

if [ -n "$ZSH" ]; then
  new_home
  config Darwin >/dev/null
  # shellcheck disable=SC2016 # the shell under test expands it
  zc=$(fresh "$ZSH" -c 'echo "$PATH"')
  check "zsh -c has mise shims on PATH" on_path "$zc" "$H/.local/share/mise/shims"
  # shellcheck disable=SC2016
  zl=$(fresh "$ZSH" -lc 'echo "$PATH"')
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

# With mise installed its activation runs (mise becomes a function), and it must not leave cd,
# pushd or popd wrapped in functions.
mkdir -p "$H/.local/bin"
ln -s "$(command -v mise)" "$H/.local/bin/mise"
kinds=$(fresh bash -ic 'type -t mise cd pushd popd' 2>/dev/null | tr '\n' ' ')
check "bash with mise active: cd, pushd and popd are still builtins" test "$kinds" = "function builtin builtin builtin "

if [ -n "$ZSH" ]; then
  new_home
  config Darwin >/dev/null
  zk=$(fresh "$ZSH" -ic 'whence -w cd cat grep find' 2>/dev/null | tr '\n' ' ')
  check "zsh: cd is a builtin; cat, grep, find are commands" test "$zk" = "cd: builtin cat: command grep: command find: command "
  za=$(fresh "$ZSH" -ic 'alias' 2>/dev/null | grep -vE '^(run-help|which-command)=' || true) # zsh's own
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

commit_state() { # commit_state <message>: commit in $repo as $H; print the commit, or the error
  (
    cd "$repo"
    HOME="$H" git commit -q --allow-empty -m "$1" 2>&1 && HOME="$H" git cat-file commit HEAD
  )
}
is_signed() { grep -q '^gpgsig -----BEGIN SSH SIGNATURE' <<<"$1"; }
is_clean() { ! grep -qi 'error\|fatal\|gpgsig' <<<"$1"; }

check "no signing key: commit succeeds, unsigned, no error" is_clean "$(commit_state unsigned)"
printf '\tsigningkey = %s\n' "$H/signing_key.pub" >>"$H/.gitconfig.local"
config Linux >/dev/null
check "signing key in the local config: commit is signed" is_signed "$(commit_state signed)"
snapshot >"$TMP/snap1"
config Linux >/dev/null
snapshot >"$TMP/snap2"
check "turning signing on from the key is idempotent" diff "$TMP/snap1" "$TMP/snap2"

# remove the key from the local config and run setup again: the machine commits unsigned
printf '[user]\n\tname = Test\n\temail = test@example.invalid\n' >"$H/.gitconfig.local"
config Linux >/dev/null
check "the key is removed and setup run again: commit succeeds, unsigned, no error" is_clean "$(commit_state unsigned-again)"

# an explicit commit.gpgsign = false wins over what setup would turn on
printf '[user]\n\tname = Test\n\temail = test@example.invalid\n\tsigningkey = %s\n[commit]\n\tgpgsign = false\n' "$H/signing_key.pub" >"$H/.gitconfig.local"
config Linux >/dev/null
check "a key and an explicit gpgsign = false: commit is unsigned" is_clean "$(commit_state explicit-off)"

# --------------------------------------------------------------------------
echo "# a Mac set up by the old installer is moved over without writing into any checkout"

# The old installer linked into whichever checkout it ran from: here an older one, elsewhere.
new_home
OLD=$TMP/old-checkout-$n
mkdir -p "$OLD/zsh" "$OLD/git" "$OLD/mise" "$OLD/zed" "$H/.config/mise" "$H/.config/zed" "$H/.config/git"
echo 'source plugin-manager' >"$OLD/zsh/.zshrc"
echo 'zsh-users/zsh-autosuggestions' >"$OLD/zsh/.zsh_plugins.txt"
printf '[core]\n\teditor = nvim\n' >"$OLD/git/.gitconfig"
echo '.DS_Store' >"$OLD/git/.gitignore_global"
printf '[tools]\nruby = "latest"\n' >"$OLD/mise/config.toml"
echo '{"vim_mode": true}' >"$OLD/zed/settings.json"
ln -s "$OLD/zsh/.zshrc" "$H/.zshrc"
ln -s "$OLD/zsh/.zsh_plugins.txt" "$H/.zsh_plugins.txt"
ln -s "$OLD/git/.gitconfig" "$H/.gitconfig"
ln -s "$OLD/git/.gitignore_global" "$H/.gitignore_global"
ln -s "$OLD/mise/config.toml" "$H/.config/mise/config.toml"
ln -s "$OLD/zed/settings.json" "$H/.config/zed/settings.json"
printf '[user]\n\tname = Old\n\temail = old@example.invalid\n\tsigningkey = ~/.ssh/old\n' >"$H/.gitconfig.local"
old_before=$(cd "$OLD" && find . -type f | LC_ALL=C sort | while read -r f; do echo "$f $(cksum <"$f")"; done)
before=$(repo_state)
config Darwin >/dev/null
check "no legacy link is left in the home directory" sh -c "
  cd '$H'
  for f in .zshrc .zsh_plugins.txt .gitconfig .gitignore_global .config/mise/config.toml .config/zed/settings.json; do
    if [ -L \"\$f\" ]; then echo \"\$f is still a link\"; exit 1; fi
  done"
old_after=$(cd "$OLD" && find . -type f | LC_ALL=C sort | while read -r f; do echo "$f $(cksum <"$f")"; done)
check "the older checkout was not written to" test "$old_before" = "$old_after"
check "the shell block was written to a plain .zshrc" grep -q 'dotfiles interactive' "$H/.zshrc"
check "the old machine-local git identity is kept" test "$(git config --file "$H/.gitconfig.local" user.name)" = Old
check "the old signing key turns signing on, as the tracked config used to" test "$(HOME=$H git config --global --includes commit.gpgsign)" = true
check "Zed settings stay a file Zed may write, with the content it had" sh -c "[ -f '$H/.config/zed/settings.json' ] && [ ! -L '$H/.config/zed/settings.json' ] && grep -q vim_mode '$H/.config/zed/settings.json'"
(
  export HOME="$H"
  cd "$H"
  git config --global foo.bar baz
  echo '{}' >"$H/.config/zed/settings.json"
  echo 'export X=1' >>"$H/.zshrc"
  mise use -g jq@system
  mise use -g shfmt@system
) >/dev/null 2>&1
old_after=$(cd "$OLD" && find . -type f | LC_ALL=C sort | while read -r f; do echo "$f $(cksum <"$f")"; done)
check "tool writes after the move leave the older checkout untouched" test "$old_before" = "$old_after"
check "tool writes after the move leave this repo untouched" test "$before" = "$(repo_state)"

# --------------------------------------------------------------------------
echo "# the machine's own files keep working after setup"

new_home
printf 'export MY_SETTING=1' >"$H/.bashrc" # a valid file whose last line has no newline
printf 'export MY_SETTING=1' >"$H/.zshrc"
config Linux >/dev/null
config Darwin >/dev/null
check "bash: .bashrc is still valid, its last line intact" sh -c "bash -n '$H/.bashrc' && grep -qx 'export MY_SETTING=1' '$H/.bashrc'"
if [ -n "$ZSH" ]; then
  check "zsh: .zshrc is still valid, its last line intact" sh -c "'$ZSH' -n '$H/.zshrc' && grep -qx 'export MY_SETTING=1' '$H/.zshrc'"
fi
snapshot >"$TMP/snap1"
config Linux >/dev/null
config Darwin >/dev/null
snapshot >"$TMP/snap2"
check "...and running setup again changes nothing" diff "$TMP/snap1" "$TMP/snap2"

new_home
mkdir -p "$H/.config/git"
printf 'my-private-rule.txt\n' >"$H/.config/git/ignore"
config Linux >/dev/null
repo=$TMP/ignored$n
git init -q "$repo"
touch "$repo/my-private-rule.txt" "$repo/.DS_Store" "$repo/notes.txt"
ignored=$(cd "$repo" && HOME=$H git check-ignore my-private-rule.txt .DS_Store notes.txt | tr '\n' ' ')
check "git ignore: the machine's own rule and the tracked rules are both active" test "$ignored" = "my-private-rule.txt .DS_Store "
check "git ignore: the file is the machine's own, not a link into the repo" test ! -L "$H/.config/git/ignore"

for os in Linux Darwin; do
  new_home
  config "$os" >/dev/null
  check "$os: no Git LFS filter is set by the tracked config" test -z "$(HOME=$H git config --global --includes --get-regexp '^filter\.' || true)"
done

# A Mac set up before this change has a block that includes the LFS file: the next run drops it.
new_home
printf '# >>> dotfiles git >>>\n[include]\n\tpath = %s\n\tpath = %s\n\tpath = %s\n# <<< dotfiles git <<<\n[user]\n\tname = Mine\n' \
  "$H/.config/dotfiles/signing.gitconfig" "$REPO/git/.gitconfig" "$REPO/git/lfs.gitconfig" >"$H/.gitconfig"
config Darwin >/dev/null
check "Mac: the old include of git/lfs.gitconfig is dropped, the machine's own lines stay" sh -c "! grep -q lfs '$H/.gitconfig' && grep -q 'name = Mine' '$H/.gitconfig' && grep -q '$REPO/git/.gitconfig' '$H/.gitconfig'"
check "Mac: no link for default-npm-packages is made" test ! -e "$H/.default-npm-packages" -a ! -L "$H/.default-npm-packages"

# --------------------------------------------------------------------------
echo "# git: the defaults are git's own"

new_home
config Linux >/dev/null
check "no alias, pager or push.default comes from the tracked config" test -z "$(HOME=$H git config --global --includes --get-regexp '^(alias\.|core\.pager$|push\.default$|interactive\.)' || true)"
# git's own default: less, or Debian's `pager` alias for it
pager=$(env -u PAGER -u GIT_PAGER HOME="$H" git var GIT_PAGER)
check "git diff goes through git's default pager ($pager)" test "$pager" = less -o "$pager" = pager
check "core.editor is still nvim" test "$(HOME=$H git config --global --includes core.editor)" = nvim
check "push.autoSetupRemote and pull.rebase are as before" test "$(HOME=$H git config --global --includes --get-regexp '^(push\.autosetupremote|pull\.rebase)$' | paste -s -d ' ' -)" = "push.autosetupremote true pull.rebase true"

# Patterns that belong to projects are not ignored; the rest still are.
repo=$TMP/untracked$n
git init -q "$repo"
mkdir -p "$repo/tmp" "$repo/node_modules" "$repo/.claude"
touch "$repo/tmp/a.log" "$repo/node_modules/b.js" "$repo/.DS_Store" "$repo/x.swp" "$repo/.env" "$repo/.env.local" "$repo/.env.test.local" "$repo/.claude/settings.local.json"
listed=$(cd "$repo" && HOME=$H git status --porcelain --untracked-files=all | paste -s -d ' ' -)
check "git status lists tmp/a.log and node_modules/b.js, and not the files still ignored" test "$listed" = "?? node_modules/b.js ?? tmp/a.log"
if (cd "$repo" && HOME=$H rg --version) >/dev/null 2>&1; then
  found=$(cd "$repo" && HOME=$H rg --files | LC_ALL=C sort | paste -s -d ' ' -)
  check "rg --files finds both, and not the files still ignored" test "$found" = "node_modules/b.js tmp/a.log"
else
  echo "skip - rg is not usable here: rg --files (tests/e2e.sh checks it on the installed machine)"
fi

# --------------------------------------------------------------------------
echo "# Debian prerequisites: git, curl and libatomic1, named when missing"

libs=$TMP/libs-missing
mkdir -p "$libs"
prereq() { DOTFILES_LIB_DIRS=$libs bash "$REPO/install/prereqs.sh"; }
missing_lib() { ! out=$(prereq 2>&1) && grep -q 'libatomic1' <<<"$out" && grep -q 'apt install' <<<"$out"; }
check "without libatomic.so.1 it stops early and names libatomic1" missing_lib
mkdir -p "$TMP/libs-present"
touch "$TMP/libs-present/libatomic.so.1"
check "with libatomic.so.1 (and git, curl) the prerequisites pass" env DOTFILES_LIB_DIRS="$TMP/libs-present" bash "$REPO/install/prereqs.sh"
empty=$TMP/emptybin
mkdir -p "$empty"
all_named() { ! out=$(env PATH="$empty" DOTFILES_LIB_DIRS="$libs" "$BASH" "$REPO/install/prereqs.sh" 2>&1) && grep -q 'git curl libatomic1' <<<"$out"; }
check "without git, curl and the library it names all three" all_named

# --------------------------------------------------------------------------
echo "# mise waits 7 days for a new release"

new_home
config Linux >/dev/null
check "mise settings get minimum_release_age prints 7d" test "$(cd "$H" && HOME=$H mise settings get minimum_release_age)" = 7d

# --------------------------------------------------------------------------
echo "# the prompt stays quiet on a dumb terminal"

# A stand-in for starship: the real one prints an error from `init` when TERM=dumb.
stub_starship() {
  mkdir -p "$H/.local/bin"
  cat >"$H/.local/bin/starship" <<'STUB'
#!/bin/sh
if [ "$1" = init ]; then
  if [ "${TERM:-}" = dumb ]; then echo "[ERROR] - (starship::print): Under a 'dumb' terminal (TERM=dumb)." >&2; fi
  case $2 in
    bash) echo "PS1='STARSHIP> '" ;;
    zsh) echo "PROMPT='STARSHIP> '" ;;
  esac
fi
STUB
  chmod +x "$H/.local/bin/starship"
}
quiet() { ! grep -qiE 'starship|error|dumb' <<<"$1"; }

new_home
cp "$REPO/tests/fixtures/debian.bashrc" "$H/.bashrc"
cp "$REPO/tests/fixtures/debian.profile" "$H/.profile"
config Linux >/dev/null
stub_starship
out=$(fresh bash -ic 'echo "[$PS1]"' 2>&1 </dev/null)
check "bash on TERM=dumb: nothing about the prompt is printed" quiet "$out"
check "bash on TERM=dumb: the prompt is bash's own" test "$(fresh bash -ic 'echo "$PS1"' 2>/dev/null </dev/null)" != "STARSHIP> "
check "bash on another terminal: the starship prompt, as before" test "$(fresh env TERM=xterm-256color bash -ic 'echo "$PS1"' 2>/dev/null </dev/null)" = "STARSHIP> "

if [ -n "$ZSH" ]; then
  new_home
  config Darwin >/dev/null
  stub_starship
  # shellcheck disable=SC2016 # the shell under test expands it
  out=$(fresh "$ZSH" -ic 'print -r -- "[$PROMPT]"' 2>&1 </dev/null)
  check "zsh on TERM=dumb: nothing about the prompt is printed" quiet "$out"
  # shellcheck disable=SC2016
  check "zsh on another terminal: the starship prompt, as before" test "$(fresh env TERM=xterm-256color "$ZSH" -ic 'print -r -- "$PROMPT"' 2>/dev/null </dev/null)" = "STARSHIP> "
fi

# --------------------------------------------------------------------------
echo "# omp: installed by its own installer, an existing copy left alone"

# curl stands in for the network: it records what was asked for and writes, to the file given
# with -o, a script that stands in for omp's installer. Like the real installer, that script
# installs into $PI_INSTALL_DIR when it is set. CURL_FAIL makes the download fail.
omp_stubs=$TMP/omp-stubs
mkdir -p "$omp_stubs"
cat >"$omp_stubs/curl" <<STUB
#!/bin/sh
echo "\$@" >>"$TMP/curl.log"
[ -z "\${CURL_FAIL:-}" ] || exit 22
while [ \$# -gt 0 ]; do
  if [ "\$1" = -o ]; then out=\$2; fi
  shift
done
[ -n "\${out:-}" ] || exit 2
cat >"\$out" <<'INSTALLER'
dir=\${PI_INSTALL_DIR:-\$HOME/.local/bin}
mkdir -p "\$dir" && printf '#!/bin/sh\necho omp\n' >"\$dir/omp" && chmod +x "\$dir/omp"
INSTALLER
STUB
chmod +x "$omp_stubs/curl"
run_omp() { # run_omp [extra PATH directory]; PI_INSTALL_DIR and CURL_FAIL pass through
  env HOME="$H" PATH="$omp_stubs:${1:+$1:}/usr/bin:/bin" ${PI_INSTALL_DIR:+PI_INSTALL_DIR="$PI_INSTALL_DIR"} ${CURL_FAIL:+CURL_FAIL="$CURL_FAIL"} bash "$REPO/install/omp.sh" </dev/null
}

new_home
: >"$TMP/curl.log"
run_omp >/dev/null 2>&1 || fail "the omp step runs" "no omp on the machine"
check "no omp on the machine: its own installer is fetched and run" test -x "$H/.local/bin/omp"
check "...from omp's own address, over https only, to a file that is then run" grep -qx -- "--proto =https --proto-redir =https --tlsv1.2 -fsSL https://omp.sh/install -o .*" "$TMP/curl.log"
: >"$TMP/curl.log"
before=$(cksum <"$H/.local/bin/omp")
run_omp >/dev/null 2>&1 || fail "the omp step runs again" "omp in ~/.local/bin"
check "omp in ~/.local/bin: the installer is not run again" test ! -s "$TMP/curl.log"
check "...and that copy is as it was" test "$before" = "$(cksum <"$H/.local/bin/omp")"

new_home
: >"$TMP/curl.log"
CURL_FAIL=1 run_omp >/dev/null 2>&1 && fail "a failed download fails the step" "it succeeded"
check "a failed download runs nothing and installs nothing" test ! -e "$H/.local/bin/omp"

new_home
: >"$TMP/curl.log"
mkdir -p "$TMP/elsewhere"
printf '#!/bin/sh\necho mine\n' >"$TMP/elsewhere/omp"
chmod +x "$TMP/elsewhere/omp"
run_omp "$TMP/elsewhere" >/dev/null 2>&1 || fail "the omp step runs" "omp elsewhere on PATH"
check "omp elsewhere on PATH: the installer is not run" test ! -s "$TMP/curl.log"
check "...and no second copy is made" test ! -e "$H/.local/bin/omp"

# The installer installs into $PI_INSTALL_DIR when it is set, so a copy there is "already installed"
# even when that directory is not on PATH; with none there, the new copy still goes where every
# kind of shell looks.
new_home
: >"$TMP/curl.log"
mkdir -p "$TMP/custom"
printf '#!/bin/sh\necho custom\n' >"$TMP/custom/omp"
chmod +x "$TMP/custom/omp"
before=$(cksum <"$TMP/custom/omp")
PI_INSTALL_DIR=$TMP/custom run_omp >/dev/null 2>&1 || fail "the omp step runs" "omp in PI_INSTALL_DIR"
check "omp in PI_INSTALL_DIR, off PATH: the installer is not run, that copy is as it was" test ! -s "$TMP/curl.log" -a "$before" = "$(cksum <"$TMP/custom/omp")"
check "...and no second copy is made in ~/.local/bin" test ! -e "$H/.local/bin/omp"
new_home
: >"$TMP/curl.log"
mkdir -p "$TMP/empty-custom"
PI_INSTALL_DIR=$TMP/empty-custom run_omp >/dev/null 2>&1 || fail "the omp step runs" "PI_INSTALL_DIR with no omp"
check "PI_INSTALL_DIR with no omp in it: the new copy goes to ~/.local/bin, which every shell has on PATH" test -x "$H/.local/bin/omp" -a ! -e "$TMP/empty-custom/omp"

# --------------------------------------------------------------------------
echo "# Debian: a nightly update as a systemd user timer, no sudo"

# systemctl and loginctl record their calls; LINGER is what loginctl answers; SYSTEMCTL_FAIL makes
# systemctl fail as it does with no user bus. mise is found where this machine has it, which is
# not a directory the service could guess.
nightly_stubs=$TMP/nightly-stubs
mkdir -p "$nightly_stubs" "$TMP/cargo/bin"
cat >"$nightly_stubs/systemctl" <<STUB
#!/bin/sh
echo "systemctl \$@" >>"$TMP/systemctl.log"
[ -z "\${SYSTEMCTL_FAIL:-}" ] || { echo "Failed to connect to user scope bus" >&2; exit 1; }
STUB
cat >"$nightly_stubs/loginctl" <<STUB
#!/bin/sh
echo "loginctl \$@" >>"$TMP/systemctl.log"
[ -n "\${LINGER:-}" ] || exit 1
echo "\$LINGER"
STUB
printf '#!/bin/sh\nexit 0\n' >"$TMP/cargo/bin/mise"
chmod +x "$nightly_stubs/systemctl" "$nightly_stubs/loginctl" "$TMP/cargo/bin/mise"
nightly() { # nightly [LINGER]: run the step; no LINGER answer means loginctl fails
  env HOME="$H" PATH="$nightly_stubs:$STUBS:$TMP/cargo/bin:/usr/bin:/bin" LINGER="${1:-}" ${SYSTEMCTL_FAIL:+SYSTEMCTL_FAIL="$SYSTEMCTL_FAIL"} bash "$REPO/install/nightly.sh" </dev/null
}
me=$(id -un)
units=$H/.config/systemd/user

new_home
units=$H/.config/systemd/user
: >"$TMP/systemctl.log"
nightly yes >"$TMP/nightly.out" 2>&1 || fail "the nightly step runs" "$(tail -5 "$TMP/nightly.out")"
check "the service and the timer are in the user's systemd directory" sh -c "cmp -s '$REPO/install/dotfiles-update.service' '$units/dotfiles-update.service' && cmp -s '$REPO/install/dotfiles-update.timer' '$units/dotfiles-update.timer'"
check "the timer is enabled: linked into the user's timers.target.wants" test "$(readlink "$units/timers.target.wants/dotfiles-update.timer")" = "$units/dotfiles-update.timer"
check "the user's manager is reloaded and the timer started, for the user, not the system" sh -c "grep -q '^systemctl --user daemon-reload' '$TMP/systemctl.log' && grep -q '^systemctl --user start dotfiles-update.timer' '$TMP/systemctl.log' && ! grep -v -e '^systemctl --user' -e '^loginctl' '$TMP/systemctl.log' | grep -q ."
check "the update runs the mise this machine has, not one the service would have to guess" grep -qx "MISE_BIN=$TMP/cargo/bin/mise" "$H/.config/dotfiles/update.env"
# Only the tools in the machine-wide list are upgraded: not omp, nor anything else the machine has.
listed=$(sed -n '/^\[tools\]/,/^\[/p' "$REPO/mise/global.toml" | sed -nE 's/^"?([A-Za-z0-9_.:/-]+)"?[[:space:]]*=.*/\1/p' | paste -s -d ' ' -)
check "the update upgrades exactly the tools in mise/global.toml ($listed)" grep -qx "TOOLS=\"$listed\"" "$H/.config/dotfiles/update.env"
check "...which does not include omp" sh -c "! grep -qiw omp '$H/.config/dotfiles/update.env'"
check "the log's directory exists" test -d "$H/.local/state/dotfiles"
check "lingering is on: nothing is said about it" sh -c "! grep -qi linger '$TMP/nightly.out'"
snapshot >"$TMP/snap1"
nightly yes >/dev/null 2>&1
snapshot >"$TMP/snap2"
check "a second run changes nothing in the home directory" diff "$TMP/snap1" "$TMP/snap2"
check "sudo was never called" test ! -s "$TMP/sudo.log"

new_home
units=$H/.config/systemd/user
nightly no >"$TMP/nightly.out" 2>&1
check "lingering is off: it says so and names the command that fixes it" grep -q "loginctl enable-linger $me" "$TMP/nightly.out"
nightly >"$TMP/nightly.out" 2>&1
check "lingering cannot be read: it names the command too" grep -q "loginctl enable-linger $me" "$TMP/nightly.out"

# A login that has no user bus (su - on a booted machine): systemctl fails, and the step still
# enables the timer, says what is left, and reaches the lingering message.
new_home
units=$H/.config/systemd/user
SYSTEMCTL_FAIL=1 nightly no >"$TMP/nightly.out" 2>&1 || fail "with no user bus the nightly step still succeeds" "$(tail -5 "$TMP/nightly.out")"
check "no user bus: the timer is still enabled" test "$(readlink "$units/timers.target.wants/dotfiles-update.timer")" = "$units/dotfiles-update.timer"
check "no user bus: it says it starts at the next login" grep -q 'next login' "$TMP/nightly.out"
check "no user bus: the lingering message still comes" grep -q "loginctl enable-linger $me" "$TMP/nightly.out"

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
echo "# a commit that adds a token or private key, in a file or in its message, is refused"

# A clone with the hooks turned on the way a contributor does: install/hooks.sh.
mkrepo() {
  rm -rf "$TMP/hooked"
  git init -q "$TMP/hooked"
  mkdir -p "$TMP/hooked/install"
  cp -R "$REPO/.githooks" "$TMP/hooked/.githooks"
  cp "$REPO/install/hooks.sh" "$TMP/hooked/install/hooks.sh"
  git -C "$TMP/hooked" config user.name Test
  git -C "$TMP/hooked" config user.email test@example.invalid
  git -C "$TMP/hooked" config commit.gpgsign false
}
hooked_commit() { git -C "$TMP/hooked" commit -q "$@"; }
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
check "hooks are off in a fresh clone until install/hooks.sh runs" test -z "$(git -C "$TMP/hooked" config core.hooksPath || true)"
bash "$TMP/hooked/install/hooks.sh" >/dev/null
check "install/hooks.sh turns them on" test "$(git -C "$TMP/hooked" config core.hooksPath)" = .githooks
check "a clean commit goes through" hooked_commit -m "clean message"

mkrepo
bash "$TMP/hooked/install/hooks.sh" >/dev/null
echo "token = $token" >"$TMP/hooked/notes.txt"
git -C "$TMP/hooked" add notes.txt
check "a token-shaped string in a file refuses the commit" refused hooked_commit -m token
check "...and no commit was made" refused git -C "$TMP/hooked" rev-parse -q --verify HEAD

mkrepo
bash "$TMP/hooked/install/hooks.sh" >/dev/null
printf '%s\n' "$key" >"$TMP/hooked/id"
git -C "$TMP/hooked" add id
check "a private key in a file refuses the commit" refused hooked_commit -m key

mkrepo
bash "$TMP/hooked/install/hooks.sh" >/dev/null
echo "hello" >"$TMP/hooked/clean.txt"
git -C "$TMP/hooked" add clean.txt
check "a token-shaped string in the commit message refuses the commit" refused hooked_commit -m "use $token for now"
check "...and no commit was made" refused git -C "$TMP/hooked" rev-parse -q --verify HEAD
check "a private key in the commit message refuses the commit" refused hooked_commit -m "$(printf 'key follows\n\n%s' "$key")"

# The history scan ./check.sh runs: file changes and messages, over the history.
scan_repo=$TMP/scanned
mkscan() {
  rm -rf "$scan_repo"
  git init -q "$scan_repo"
  git -C "$scan_repo" config user.name Test
  git -C "$scan_repo" config user.email test@example.invalid
  git -C "$scan_repo" config commit.gpgsign false
  git -C "$scan_repo" config core.hooksPath /dev/null
  echo hello >"$scan_repo/a.txt"
  git -C "$scan_repo" add a.txt
  git -C "$scan_repo" commit -q -m "clean history"
}
mkscan
check "history scan: a clean history passes" bash "$REPO/tests/scan-history.sh" "$scan_repo"
mkscan
git -C "$scan_repo" checkout -q -b elsewhere
echo more >>"$scan_repo/a.txt"
git -C "$scan_repo" commit -q -am "use $token for now"
git -C "$scan_repo" checkout -q -
check "history scan: a secret on another branch is not this history" bash "$REPO/tests/scan-history.sh" "$scan_repo"
mkscan
echo "token = $token" >"$scan_repo/b.txt"
git -C "$scan_repo" add b.txt
git -C "$scan_repo" commit -q -m "add notes"
check "history scan: a token in a file change fails" refused bash "$REPO/tests/scan-history.sh" "$scan_repo"
mkscan
echo more >>"$scan_repo/a.txt"
git -C "$scan_repo" commit -q -am "use $token for now"
check "history scan: a token only in a commit message fails" refused bash "$REPO/tests/scan-history.sh" "$scan_repo"

# --------------------------------------------------------------------------
echo
echo "$PASSES passed, $FAILS failed"
[ "$FAILS" -eq 0 ]
