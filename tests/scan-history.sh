#!/usr/bin/env bash
# Scans the history reachable from HEAD for secrets: the file changes of every commit, and every
# commit message (other branches are not this commit's history, so they are not scanned).
# gitleaks matches file changes only, so the messages are scanned as text. Needs gitleaks on PATH.
#   tests/scan-history.sh [repo]    (default: the current directory)
set -euo pipefail

repo=${1:-.}

gitleaks git --redact --no-banner --log-level warn --log-opts=HEAD "$repo"

if git -C "$repo" rev-parse -q --verify HEAD >/dev/null; then
  git -C "$repo" log --format='%H%n%B' | gitleaks stdin --redact --no-banner --log-level warn
fi
