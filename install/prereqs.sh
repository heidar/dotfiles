#!/usr/bin/env bash
# What a Debian machine needs before ./install.sh. Installs nothing and needs no sudo: it stops
# and names what to install, by hand, as root.
#   git, curl  fetch the repo, mise and omp
#   libatomic1 Node 26's official build links libatomic.so.1
# DOTFILES_LIB_DIRS (colon-separated) replaces the directories searched for the library.
set -euo pipefail

have_libatomic() {
  local d
  local -a dirs
  if [ -n "${DOTFILES_LIB_DIRS:-}" ]; then
    IFS=: read -r -a dirs <<<"$DOTFILES_LIB_DIRS"
  else
    dirs=(/lib /usr/lib /lib64 /usr/lib64 /usr/local/lib /lib/*-linux-gnu /usr/lib/*-linux-gnu)
  fi
  for d in "${dirs[@]}"; do
    [ ! -e "$d/libatomic.so.1" ] || return 0
  done
  return 1
}

missing=
for tool in git curl; do
  command -v "$tool" >/dev/null 2>&1 || missing="$missing $tool"
done
have_libatomic || missing="$missing libatomic1"

if [ -n "$missing" ]; then
  echo "install.sh: this machine needs$missing first. Install with: apt install$missing" >&2
  echo "(this setup uses no sudo and installs no system package itself)" >&2
  exit 1
fi
