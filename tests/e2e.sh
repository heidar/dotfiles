#!/usr/bin/env bash
# End-to-end checks of a machine that ./install.sh has set up, as the user it ran as.
# Not part of ./check.sh: it needs the installed tools. CI runs it on a fresh Debian 13.
# It only reads and starts shells; it does not change the machine's config.
#
#   tests/e2e.sh                 environment, interactive shell, Neovim
#   E2E_SSH=1 tests/e2e.sh       also `ssh localhost ...` (needs a running sshd that accepts this user's key;
#                                E2E_SSH_PORT for a port other than 22)
set -euo pipefail

FAILS=0
ok() { echo "ok   - $1"; }
bad() {
  FAILS=$((FAILS + 1))
  echo "FAIL - $1"
  shift
  [ $# -eq 0 ] || printf '%s\n' "$@" | sed 's/^/         /'
}

TOOLS="rg fd jq gh tmux node python uv"

# A new login session with only the system's own PATH: whatever it finds, the config put there.
out=$(env -i HOME="$HOME" PATH=/usr/bin:/bin bash -lc "command -v $TOOLS" 2>&1) || true
if [ "$(printf '%s\n' "$out" | grep -c '^/')" -eq 8 ]; then
  ok "login shell: command -v $TOOLS finds all 8"
else
  bad "login shell: command -v $TOOLS" "$out"
fi

out=$(env -i HOME="$HOME" PATH=/usr/bin:/bin bash -lc 'rg --version | head -1; node --version; python --version; uv --version; nvim --version | head -1; fzf --version; starship --version | head -1' 2>&1) || true
if [ "$(printf '%s\n' "$out" | wc -l)" -ge 7 ] && ! grep -qi 'not found\|error' <<<"$out"; then
  ok "login shell: the tools run, not just exist"
else
  bad "login shell: the tools run" "$out"
fi

out=$(env -i HOME="$HOME" PATH=/usr/bin:/bin bash -lc 'node --version' 2>&1) || true
if [[ $out == v26.* ]]; then ok "node is $out"; else bad "node is not 26" "$out"; fi

# An interactive shell on the set-up machine, with mise active: standard commands stay standard.
out=$(env -i HOME="$HOME" PATH=/usr/bin:/bin TERM=dumb bash -ic 'type -t mise cd cat grep find' 2>/dev/null | tr '\n' ' ') || true
if [ "$out" = "function builtin file file file " ]; then
  ok "interactive bash: mise is active; cd is a builtin; cat, grep, find are files"
else
  bad "interactive bash: type -t mise cd cat grep find" "$out"
fi

if [ -n "${E2E_SSH:-}" ]; then
  out=$(ssh -o BatchMode=yes -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null -o LogLevel=ERROR -p "${E2E_SSH_PORT:-22}" localhost 'command -v rg node' 2>&1) || true
  if [ "$(printf '%s\n' "$out" | grep -c '^/')" -eq 2 ]; then
    ok "ssh localhost 'command -v rg node' finds both"
  else
    bad "ssh localhost 'command -v rg node'" "$out"
  fi
fi

shell=$(getent passwd "$(id -un)" | cut -d: -f7)
case $(uname -s) in
  Linux)
    if [ "$shell" = /bin/bash ]; then ok "the login shell is still bash"; else bad "the login shell is $shell, not bash"; fi
    ;;
esac

# Neovim starts with no network and downloads nothing.
before=$({ find "$HOME/.local/share/nvim" -type f 2>/dev/null || true; } | wc -l)
if command -v unshare >/dev/null 2>&1 && unshare -rn true 2>/dev/null; then
  offline=(unshare -rn)
else
  offline=()
  echo "note - cannot unshare the network here; Neovim is checked for downloads only"
fi
out=$(env -i HOME="$HOME" PATH="$HOME/.local/share/mise/shims:/usr/bin:/bin" TERM=dumb ${offline[@]+"${offline[@]}"} nvim --headless '+lua print(vim.g.colors_name)' +qa 2>&1) || bad "nvim --headless exits non-zero" "$out"
after=$({ find "$HOME/.local/share/nvim" -type f 2>/dev/null || true; } | wc -l)
if [ "$before" = "$after" ] && [ ! -e "$HOME/.local/share/nvim/lazy" ]; then
  ok "nvim --headless starts and downloads nothing (colorscheme: $out)"
else
  bad "nvim created files under ~/.local/share/nvim" "$out"
fi

# An interactive bash or zsh on a pseudo-terminal: prompt with the git branch, Ctrl-R fuzzy search.
repo=$(mktemp -d)
trap 'rm -rf "$repo"' EXIT
git init -q -b e2e-branch "$repo"
git -C "$repo" -c user.name=t -c user.email=t@example.invalid commit -q --allow-empty -m init
hist=$repo/hist
printf 'echo needle-one\necho haystack\necho needle-two\n' >"$hist"

# Python comes from mise too, so it is found the way a new session finds it.
PYTHON=$(env -i HOME="$HOME" PATH=/usr/bin:/bin bash -lc 'command -v python3 || command -v python' || true)
cat >"$repo/pty_check.py" <<'PY'
import fcntl, os, pty, re, select, struct, sys, termios, time

ANSI = re.compile(r"\x1b\[[0-9;?$]*[a-zA-Z]")

shell, cwd, hist = sys.argv[1], sys.argv[2], sys.argv[3]
env = {"HOME": os.environ["HOME"], "PATH": "/usr/bin:/bin", "TERM": "xterm-256color",
       "HISTFILE": hist, "LANG": "C.UTF-8"}
if "MISE_DATA_DIR" in os.environ:
    env["MISE_DATA_DIR"] = os.environ["MISE_DATA_DIR"]
pid, fd = pty.fork()
if pid == 0:
    os.chdir(cwd)
    os.execve(shell, [shell, "-i"], env)
fcntl.ioctl(fd, termios.TIOCSWINSZ, struct.pack("HHHH", 24, 80, 0, 0))  # a terminal has a size

def read_until(pred, timeout):
    buf = b""
    end = time.time() + timeout
    while time.time() < end:
        r, _, _ = select.select([fd], [], [], 0.2)
        if r:
            try:
                data = os.read(fd, 4096)
            except OSError:
                break
            if not data:
                break
            buf += data
            # a terminal answers the queries programs send it (cursor position, mode support)
            for _ in range(data.count(b"\x1b[6n")):
                os.write(fd, b"\x1b[2;1R")
            for _ in range(data.count(b"\x1b[?2004$p")):
                os.write(fd, b"\x1b[?2004;2$y")
            if pred(ANSI.sub("", buf.decode("utf-8", "replace"))):
                return buf.decode("utf-8", "replace"), True
    return buf.decode("utf-8", "replace"), False

screen, got_prompt = read_until(lambda s: "e2e-branch" in s, 15)
print("PROMPT_BRANCH", "yes" if got_prompt else "no")
if not got_prompt:
    print(repr(screen[-400:]))
os.write(fd, b"\x12")  # Ctrl-R
screen, got_fzf = read_until(lambda s: "\u276f" in s or "fzf" in s.lower(), 10)
os.write(fd, b"needle")
screen2, got_match = read_until(lambda s: "needle-" in s, 10)
print("CTRL_R_FZF", "yes" if got_fzf else "no")
print("CTRL_R_MATCH", "yes" if got_match else "no")
if not (got_fzf and got_match):
    print(repr((screen + screen2)[-600:]))
os.write(fd, b"\x1b")
os.write(fd, b"\x03exit\r")
try:
    os.kill(pid, 15)
except OSError:
    pass
PY

pty_check() {
  "$PYTHON" "$repo/pty_check.py" "$@" 2>&1
}

# The machine's own shell: bash on Debian, zsh on the Mac. E2E_SHELLS overrides.
case $(uname -s) in
  Darwin) default_shells=/bin/zsh ;;
  *) default_shells=/bin/bash ;;
esac
for sh in ${E2E_SHELLS:-$default_shells}; do
  [ -x "$sh" ] || continue
  res=$(pty_check "$sh" "$repo" "$hist" || true)
  name=$(basename "$sh")
  if grep -q 'PROMPT_BRANCH yes' <<<"$res"; then ok "$name: the prompt shows the git branch"; else bad "$name: prompt shows the git branch" "$res"; fi
  if grep -q 'CTRL_R_FZF yes' <<<"$res" && grep -q 'CTRL_R_MATCH yes' <<<"$res"; then ok "$name: Ctrl-R opens a fuzzy history search"; else bad "$name: Ctrl-R fuzzy history search" "$res"; fi
done

echo
[ "$FAILS" -eq 0 ] && echo "e2e checks passed" || echo "$FAILS e2e check(s) failed"
[ "$FAILS" -eq 0 ]
