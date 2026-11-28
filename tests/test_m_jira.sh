#!/usr/bin/env bash
# Tests of plugins/m-jira/bin/jira-rest without network (validation, missing token, dry-run).
set -uo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
J="$ROOT/plugins/m-jira/bin/jira-rest"
FAIL=0
check() { # name, code, output fragment (stdout+stderr), command...
  local name="$1" want_rc="$2" want="$3"; shift 3
  local out rc; out="$("$@" 2>&1 </dev/null)"; rc=$?
  if [[ $rc -eq $want_rc && "$out" == *"$want"* ]]; then echo "ok   $name"; else echo "FAIL $name (rc=$rc: $out)"; FAIL=1; fi
}
T="$(mktemp -d)"; trap 'rm -rf "$T"' EXIT
export MAGIK_CONFIG_DIR="$T"

check no_cmd 2 "attachment" "$J"
check bad_key 2 "bad issue key" "$J" get-field "abc-1" summary
check bad_field 2 "bad field" "$J" get-field ABC-1 'x;rm'
check bad_attachment_id 2 "attachment" "$J" attachment abc out
check no_token 3 "NO_TOKEN" "$J" get-field ABC-1 summary
printf 'JIRA_SITE=https://x.atlassian.net\nJIRA_EMAIL=a\nJIRA_TOKEN=\n' >"$T/jira.env"
check empty_token 3 "empty JIRA_TOKEN" "$J" get-field ABC-1 summary
printf '\xEF\xBB\xBFJIRA_SITE=https://x.atlassian.net\r\nJIRA_EMAIL=a\r\nJIRA_TOKEN=\r\n' >"$T/jira.env"
check crlf_bom_env 3 "empty JIRA_TOKEN" "$J" get-field ABC-1 summary
# bash 3.2 (macOS) silently loads nothing from `source <(...)`
if grep -vE '^[[:space:]]*#' "$J" | grep -E '(source|\.) <\('; then echo "FAIL no_source_procsub"; FAIL=1; else echo "ok   no_source_procsub"; fi

check dry_get 0 "GET https://example.atlassian.net/rest/api/2/issue/ABC-1?fields=customfield_12345" "$J" --dry-run get-field ABC-1 customfield_12345
printf '* [open] "quote" and [bracket] żółw\n' >"$T/body.txt"
check dry_set_json 0 '{"fields": {"customfield_12345": "* [open] \"quote\" and [bracket] żółw\n"}}' "$J" --dry-run set-field ABC-1 customfield_12345 "$T/body.txt"
check set_missing_file 2 "attachment" "$J" set-field ABC-1 summary "$T/nope.txt"

[[ $FAIL -eq 0 ]] && echo "ALL OK" || exit 1
