#!/usr/bin/env bash
# Tests of the plugins/m-connections/bin/run-mcp.mjs launcher (error paths and Node selection, no network).
set -uo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
RUN=(node "$ROOT/plugins/m-connections/bin/run-mcp.mjs")
FAIL=0
check() { # name, expected code, expected stderr fragment, command...
  local name="$1" want_rc="$2" want_msg="$3"; shift 3
  local err rc
  err="$("$@" 2>&1 >/dev/null </dev/null)"; rc=$?
  if [[ $rc -eq $want_rc && "$err" == *"$want_msg"* ]]; then echo "ok   $name"
  else echo "FAIL $name (rc=$rc, stderr: $err)"; FAIL=1; fi
}
T="$(mktemp -d)"; trap 'rm -rf "$T"' EXIT

check unknown_server 2 "unknown server" env MAGIK_CONFIG_DIR="$T" "${RUN[@]}" foo
check missing_env 3 "sentry.env; see the setup-sentry guide" env MAGIK_CONFIG_DIR="$T" "${RUN[@]}" sentry
printf 'SENTRY_AUTH_TOKEN=\nSENTRY_HOST=h\n' >"$T/sentry.env"
check empty_token 3 "empty SENTRY_AUTH_TOKEN" env MAGIK_CONFIG_DIR="$T" "${RUN[@]}" sentry

check bb_missing_env 3 "bitbucket.env; see the setup-bitbucket guide" env MAGIK_CONFIG_DIR="$T" "${RUN[@]}" bitbucket
printf 'ATLASSIAN_USER_EMAIL=a\nATLASSIAN_API_TOKEN=\n' >"$T/bitbucket.env"
check bb_empty_token 3 "empty ATLASSIAN_API_TOKEN" env MAGIK_CONFIG_DIR="$T" "${RUN[@]}" bitbucket

# Fake Node versions in nvm (MAGIK_MCP_TEST: nvm only, not the launcher's Node or system directories).
printf 'SENTRY_AUTH_TOKEN=x\nSENTRY_HOST=h\n' >"$T/sentry.env"
fake_node() { mkdir -p "$T/nvm/versions/node/$1/bin"; printf '#!/bin/sh\necho %s\n' "$1" >"$T/nvm/versions/node/$1/bin/node"; chmod +x "$T/nvm/versions/node/$1/bin/node"; }
fake_node v18.0.0
NOHOME=(env MAGIK_CONFIG_DIR="$T" NVM_DIR="$T/nvm" HOME="$T" MAGIK_MCP_TEST=1)
check old_node 4 "Node >= 22.15 is required" "${NOHOME[@]}" "${RUN[@]}" sentry

# Choice: the newest matching version, numeric sort (22.16 > 22.9).
# On Windows the launcher looks for node.exe and the fake nodes are sh scripts, so Linux/macOS only.
if [[ "$(uname -s)" == MINGW* || "$(uname -s)" == MSYS* ]]; then echo "skip picks_newest (Windows)"
else
fake_node v22.9.0; fake_node v22.16.0; fake_node v20.1.0
out="$("${NOHOME[@]}" MAGIK_MCP_DRY_RUN=1 "${RUN[@]}" sentry 2>&1)"
if [[ "$out" == *"v22.16.0/bin/node"* ]]; then echo "ok   picks_newest"; else echo "FAIL picks_newest ($out)"; FAIL=1; fi
fi

# A .env file from Windows (CRLF), quotes and export.
printf 'export SENTRY_AUTH_TOKEN="x"\r\nSENTRY_HOST=h\r\n' >"$T/sentry.env"
out="$(env MAGIK_CONFIG_DIR="$T" MAGIK_MCP_DRY_RUN=1 "${RUN[@]}" sentry 2>&1)"
if [[ "$out" == *"package: @sentry/mcp-server"* ]]; then echo "ok   crlf_env"; else echo "FAIL crlf_env ($out)"; FAIL=1; fi
printf '\xEF\xBB\xBFSENTRY_AUTH_TOKEN=x\r\nSENTRY_HOST=h\r\n' >"$T/sentry.env"
out="$(env MAGIK_CONFIG_DIR="$T" MAGIK_MCP_DRY_RUN=1 "${RUN[@]}" sentry 2>&1)"
if [[ "$out" == *"package: @sentry/mcp-server"* ]]; then echo "ok   bom_env"; else echo "FAIL bom_env ($out)"; FAIL=1; fi
printf 'SENTRY_AUTH_TOKEN=\r\nSENTRY_HOST=h\r\n' >"$T/sentry.env"
check crlf_empty_token 3 "empty SENTRY_AUTH_TOKEN" env MAGIK_CONFIG_DIR="$T" "${RUN[@]}" sentry

[[ $FAIL -eq 0 ]] && echo "ALL OK" || exit 1
