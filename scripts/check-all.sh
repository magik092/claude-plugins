#!/usr/bin/env bash
# Pre-commit/PR check: marketplace validation and lint-generic.
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"
claude plugin validate .
bash scripts/lint-generic.sh
echo "check-all: OK"
