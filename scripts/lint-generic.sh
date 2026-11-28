#!/usr/bin/env bash
# The whole repo (without .git): no UUIDs and none of your private names. Exit 1 on a hit.
# Keep private patterns (PCRE, one per line) OUTSIDE the repo:
#   ${MAGIK_CONFIG_DIR:-~/.config/magik}/lint-generic.txt  and/or the LINT_GENERIC_EXTRA variable.
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
PATTERN='[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}'
F="${MAGIK_CONFIG_DIR:-$HOME/.config/magik}/lint-generic.txt"
if [[ -f "$F" ]]; then
  while IFS= read -r l || [[ -n "$l" ]]; do l="${l%$'\r'}"; [[ -n "$l" && "$l" != \#* ]] && PATTERN+="|$l"; done < "$F"
fi
[[ -n "${LINT_GENERIC_EXTRA:-}" ]] && PATTERN+="|$LINT_GENERIC_EXTRA"
if hits="$(grep -rnP --exclude-dir=.git --exclude-dir=.superpowers "$PATTERN" "$ROOT")"; then
  echo "Private data in the repo:"
  sed "s#$ROOT/#  #" <<<"$hits"
  exit 1
fi
