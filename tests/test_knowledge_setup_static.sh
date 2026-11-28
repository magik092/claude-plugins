#!/usr/bin/env bash
# Static tests of the m-knowledge/knowledge-setup skill: no dependencies on other plugins, complete templates.
set -uo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
S="$ROOT/plugins/m-knowledge/skills/knowledge-setup"
FAIL=0
ok() { echo "ok   $1"; }; bad() { echo "FAIL $1"; FAIL=1; }
[[ -f "$S/SKILL.md" ]] && ok skill_exists || bad skill_exists
for w in '_shared/' 'team_id' 'a-knowledge'; do
  grep -q -- "$w" "$S/SKILL.md" 2>/dev/null && bad "no_ref:$w" || ok "no_ref:$w"
done
grep -q 'knowledge.json' "$S/SKILL.md" 2>/dev/null && ok config_path || bad config_path
for t in $(grep -o 'Templates/[a-z-]*\.md' "$S/SKILL.md" 2>/dev/null | sort -u); do
  [[ -f "$S/assets/templates/${t#Templates/}" ]] && ok "tpl:$t" || bad "tpl:$t"
done
n=$(ls "$S/assets/templates/"*.md 2>/dev/null | wc -l); [[ $n -eq 8 ]] && ok templates_8 || bad "templates_8 ($n)"

O="$ROOT/plugins/m-knowledge/skills/onboard-repo/SKILL.md"
[[ -f "$O" ]] && ok onboard_exists || bad onboard_exists
grep -q 'Templates/index-repo.md' "$O" 2>/dev/null && ok onboard_template || bad onboard_template
grep -qE '/var/www|~/Knowledge|/home/' "$O" 2>/dev/null && bad onboard_no_private_paths || ok onboard_no_private_paths
grep -q 'onboard-repo' "$ROOT/plugins/m-knowledge/protocol/knowledge-protocol.md" && ok protocol_points_onboard || bad protocol_points_onboard
[[ $FAIL -eq 0 ]] && echo "ALL OK" || exit 1
