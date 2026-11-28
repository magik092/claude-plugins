#!/usr/bin/env bash
# Tests of the m-knowledge SessionStart and UserPromptSubmit hooks. Each test has its own fake HOME.
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
PLUGIN="$ROOT/plugins/m-knowledge"
HOOK="$PLUGIN/hooks/session-start.sh"
UPS="$PLUGIN/hooks/user-prompt-submit.sh"
FAILS=0
command -v jq >/dev/null || { echo "skip test_knowledge_hook (no jq)"; exit 0; }
ok()   { echo "ok   $1"; }
fail() { echo "FAIL $1: $2"; FAILS=$((FAILS+1)); }

new_home() { mktemp -d; }
write_config() { mkdir -p "$1/.config/magik"; printf '%s' "$2" > "$1/.config/magik/knowledge.json"; }
write_old_config() { mkdir -p "$1/.config/other-tool"; printf '%s' "$2" > "$1/.config/other-tool/config.json"; }
# run_hook HOME → hook stdout in $OUT, exit code in $RC
OUT=""; RC=0
# HOOK_PATH: the PATH the hook sees (second pass: no jq, node only)
# HOOK_CWD: the hook's working directory (HOME by default, i.e. outside a repo with knowledge)
run_hook() { set +e; OUT="$(cd "${HOOK_CWD:-$1}" && HOME="$1" CLAUDE_PLUGIN_ROOT="$PLUGIN" PATH="${HOOK_PATH:-$PATH}" bash "$HOOK" 2>/dev/null)"; RC=$?; set -e; }
# repo_index VAULT REPO CONTENT: a repo INDEX.md in the vault
repo_index() { mkdir -p "$1/Spaces/Org/Repositories/$2"; printf '%s\n' "$3" > "$1/Spaces/Org/Repositories/$2/INDEX.md"; }
TODAY="$(date +%Y-%m-%d)"
# run_ups HOME PROMPT: the UserPromptSubmit hook with the prompt on stdin
run_ups() { set +e; OUT="$(jq -n --arg p "$2" '{prompt:$p}' | HOME="$1" CLAUDE_PLUGIN_ROOT="$PLUGIN" PATH="${HOOK_PATH:-$PATH}" bash "$UPS" 2>/dev/null)"; RC=$?; set -e; }
# ups_vault: HOME with a private (~/kv) and a public (~/pub) vault with notes about ABC-448
ups_vault() {
  local h; h="$(new_home)"; mkdir -p "$h/kv/Spaces/Org/Repositories/foo-repo" "$h/kv/Archive" "$h/pub/Spaces/Org"
  write_config "$h" '{"vault_private":"~/kv","vault_public":"~/pub"}'
  printf '# investigation\nABC-448 root cause\n' > "$h/kv/Spaces/Org/Repositories/foo-repo/2026-11-01-abc-448.md"
  printf 'XYZ-7 only in the archive\n' > "$h/kv/Archive/old.md"
  printf '# Notatnik\n\n- [ ] ask about ABC-448 📅 2026-11-13\n' > "$h/kv/Notatnik.md"
  printf 'ABC-448 in public\n' > "$h/pub/Spaces/Org/decision.md"
  printf '%s' "$h"
}
ctx() { jq -r '.hookSpecificOutput.additionalContext // empty' <<<"$1"; }

test_no_config() {
  local h out c; h="$(new_home)"; run_hook "$h"; out="$OUT"; c="$(ctx "$out")"
  if [[ $RC -eq 0 && "$c" == *knowledge-setup* && "$c" != *"# Knowledge Protocol"* ]]; then ok "${FUNCNAME[0]}"
  else fail "${FUNCNAME[0]}" "rc=$RC ctx=$c"; fi
}

test_broken_json() {
  local h out c; h="$(new_home)"; write_config "$h" '{x'; run_hook "$h"; out="$OUT"; c="$(ctx "$out")"
  if [[ $RC -eq 0 && "$c" == *knowledge-setup* && "$c" != *"# Knowledge Protocol"* ]]; then ok "${FUNCNAME[0]}"
  else fail "${FUNCNAME[0]}" "rc=$RC ctx=$c"; fi
}

test_missing_vault_dir() {
  local h out c; h="$(new_home)"; write_config "$h" '{"vault_private":"~/missing"}'
  run_hook "$h"; out="$OUT"; c="$(ctx "$out")"
  if [[ $RC -eq 0 && "$c" == *knowledge-setup* && "$c" != *"# Knowledge Protocol"* ]]; then ok "${FUNCNAME[0]}"
  else fail "${FUNCNAME[0]}" "rc=$RC ctx=$c"; fi
}

test_tilde_vault() {
  local h out c; h="$(new_home)"; mkdir -p "$h/kv"; write_config "$h" '{"vault_private":"~/kv"}'
  run_hook "$h"; out="$OUT"; c="$(ctx "$out")"
  if [[ "$c" == *"# Knowledge Protocol"* && "$c" == *"$h/kv"* && "$c" != *"{{VAULT_PRIVATE}}"* ]]; then ok "${FUNCNAME[0]}"
  else fail "${FUNCNAME[0]}" "ctx=${c:0:300}"; fi
}

test_spaces_and_extension() {
  local h v out c; h="$(new_home)"; v="$h/my vault"; mkdir -p "$v/Skills"
  echo "EXT-MARK" > "$v/Skills/m-knowledge.md"
  write_config "$h" "$(jq -n --arg v "$v" '{vault_private:$v}')"
  run_hook "$h"; out="$OUT"; c="$(ctx "$out")"
  if [[ "$c" == *"$v"* && "$c" == *EXT-MARK* && "$c" == *"Personal extension"* ]]; then ok "${FUNCNAME[0]}"
  else fail "${FUNCNAME[0]}" "ctx=${c:0:300}"; fi
}

test_builtin_memory_rule() {
  local h out c; h="$(new_home)"; mkdir -p "$h/kv"; write_config "$h" '{"vault_private":"~/kv"}'
  run_hook "$h"; out="$OUT"; c="$(ctx "$out")"
  if [[ "$c" == *"not built-in memory"* && "$c" == *"MEMORY.md"* && "$c" == *"regardless of the working directory"* \
        && "$c" != *"Applies to work in project repositories"* ]]; then ok "${FUNCNAME[0]}"
  else fail "${FUNCNAME[0]}" "no built-in memory rule"; fi
}

test_ampersand_path() {
  local h v out c; h="$(new_home)"; v="$h/v a&b"; mkdir -p "$v"
  write_config "$h" "$(jq -n --arg v "$v" '{vault_private:$v}')"
  run_hook "$h"; out="$OUT"; c="$(ctx "$out")"
  if [[ "$c" == *"$v"* && "$c" != *"{{VAULT_PRIVATE}}"* ]]; then ok "${FUNCNAME[0]}"
  else fail "${FUNCNAME[0]}" "path with & mangled"; fi
}

test_no_public() {
  local h out c; h="$(new_home)"; mkdir -p "$h/kv"; write_config "$h" '{"vault_private":"~/kv","vault_public":"~/absent"}'
  run_hook "$h"; out="$OUT"; c="$(ctx "$out")"
  if [[ "$c" == *"the Public layer is unavailable"* && "$c" != *"{{VAULT_PUBLIC}}"* ]]; then ok "${FUNCNAME[0]}"
  else fail "${FUNCNAME[0]}" "ctx=${c:0:300}"; fi
}

test_public_present() {
  local h out c; h="$(new_home)"; mkdir -p "$h/kv" "$h/pub"; write_config "$h" '{"vault_private":"~/kv","vault_public":"~/pub"}'
  run_hook "$h"; out="$OUT"; c="$(ctx "$out")"
  if [[ "$c" == *"$h/pub"* && "$c" != *"unavailable"* ]]; then ok "${FUNCNAME[0]}"
  else fail "${FUNCNAME[0]}" "ctx=${c:0:300}"; fi
}

test_dedup_claude_md() {
  local h out; h="$(new_home)"; mkdir -p "$h/kv" "$h/.claude"; write_config "$h" '{"vault_private":"~/kv"}'
  echo 'read ~/x/AI/knowledge-protocol.md' > "$h/.claude/CLAUDE.md"
  run_hook "$h"; out="$OUT"
  if [[ $RC -eq 0 && -z "$out" ]]; then ok "${FUNCNAME[0]}"; else fail "${FUNCNAME[0]}" "rc=$RC out=${out:0:200}"; fi
}

test_repo_context_by_dirname() {
  local h c; h="$(new_home)"; mkdir -p "$h/kv" "$h/work/foo"; write_config "$h" '{"vault_private":"~/kv"}'
  repo_index "$h/kv" foo "---
updated: $TODAY
---
# foo
## Current Focus
- (x) FOCUS-MARK
## Facts
- FACT-MARK"
  HOOK_CWD="$h/work/foo" run_hook "$h"; c="$(ctx "$OUT")"
  if [[ "$c" == *"## Current repo: foo"* && "$c" == *"Repositories/foo/INDEX.md"* && "$c" == *FOCUS-MARK* \
        && "$c" != *FACT-MARK* && "$c" != *"WARNING: Current Focus"* && "$c" == *"0 days ago"* ]]; then ok "${FUNCNAME[0]}"
  else fail "${FUNCNAME[0]}" "ctx=${c: -500}"; fi
}

test_repo_context_stale() {
  local h c; h="$(new_home)"; mkdir -p "$h/kv" "$h/work/foo"; write_config "$h" '{"vault_private":"~/kv"}'
  repo_index "$h/kv" foo "---
updated: 2020-01-01
---
## Current Focus
- old"
  HOOK_CWD="$h/work/foo" run_hook "$h"; c="$(ctx "$OUT")"
  if [[ "$c" == *"state as of 2020-01-01 (updated"* && "$c" == *"WARNING: Current Focus"* ]]; then ok "${FUNCNAME[0]}"
  else fail "${FUNCNAME[0]}" "ctx=${c: -500}"; fi
}

test_repo_context_focus_date() {
  local h c; h="$(new_home)"; mkdir -p "$h/kv" "$h/work/foo"; write_config "$h" '{"vault_private":"~/kv"}'
  repo_index "$h/kv" foo "# foo
## Current Focus
- (2020-02-03) something"
  HOOK_CWD="$h/work/foo" run_hook "$h"; c="$(ctx "$OUT")"
  if [[ "$c" == *"state as of 2020-02-03 (Current Focus"* && "$c" == *"WARNING: Current Focus"* ]]; then ok "${FUNCNAME[0]}"
  else fail "${FUNCNAME[0]}" "ctx=${c: -500}"; fi
}

test_repo_context_no_focus() {
  local h c; h="$(new_home)"; mkdir -p "$h/kv" "$h/work/foo"; write_config "$h" '{"vault_private":"~/kv"}'
  repo_index "$h/kv" foo "# foo"
  HOOK_CWD="$h/work/foo" run_hook "$h"; c="$(ctx "$OUT")"
  if [[ "$c" == *"## Current repo: foo"* && "$c" == *"no \`## Current Focus\` section"* ]]; then ok "${FUNCNAME[0]}"
  else fail "${FUNCNAME[0]}" "ctx=${c: -500}"; fi
}

test_repo_context_alias() {
  local h c; h="$(new_home)"; mkdir -p "$h/kv" "$h/work/bar-2"; write_config "$h" '{"vault_private":"~/kv"}'
  repo_index "$h/kv" bar "---
aliases: [bar-2, \"bar-old\"]
---
## Current Focus
- ALIAS-MARK"
  HOOK_CWD="$h/work/bar-2" run_hook "$h"; c="$(ctx "$OUT")"
  if [[ "$c" == *"Repositories/bar/INDEX.md"* && "$c" == *ALIAS-MARK* ]]; then ok "${FUNCNAME[0]}"
  else fail "${FUNCNAME[0]}" "ctx=${c: -500}"; fi
}

test_repo_context_public() {
  local h c; h="$(new_home)"; mkdir -p "$h/kv" "$h/pub" "$h/work/foo"
  write_config "$h" '{"vault_private":"~/kv","vault_public":"~/pub"}'
  repo_index "$h/pub" foo "## Current Focus
- PUB-MARK"
  HOOK_CWD="$h/work/foo" run_hook "$h"; c="$(ctx "$OUT")"
  if [[ "$c" == *"(<public>)"* && "$c" == *PUB-MARK* && "$c" != *"(<private>)"* ]]; then ok "${FUNCNAME[0]}"
  else fail "${FUNCNAME[0]}" "ctx=${c: -500}"; fi
}

test_repo_context_none() {
  local h c; h="$(new_home)"; mkdir -p "$h/kv" "$h/work/other"; write_config "$h" '{"vault_private":"~/kv"}'
  repo_index "$h/kv" foo "## Current Focus
- x"
  HOOK_CWD="$h/work/other" run_hook "$h"; c="$(ctx "$OUT")"
  if [[ "$c" == *"# Knowledge Protocol"* && "$c" != *"## Current repo:"* ]]; then ok "${FUNCNAME[0]}"
  else fail "${FUNCNAME[0]}" "ctx=${c: -500}"; fi
}

# A clone with a different directory name: the repo name comes from origin.
test_repo_context_git_origin() {
  command -v git >/dev/null || { echo "skip ${FUNCNAME[0]} (no git)"; return; }
  local h c; h="$(new_home)"; mkdir -p "$h/kv" "$h/work/clone"; write_config "$h" '{"vault_private":"~/kv"}'
  git -C "$h/work/clone" init -q && git -C "$h/work/clone" remote add origin "git@example.com:acme/foo.git"
  repo_index "$h/kv" foo "## Current Focus
- ORIGIN-MARK"
  HOOK_CWD="$h/work/clone" run_hook "$h"; c="$(ctx "$OUT")"
  if [[ "$c" == *"## Current repo: foo"* && "$c" == *ORIGIN-MARK* ]]; then ok "${FUNCNAME[0]}"
  else fail "${FUNCNAME[0]}" "ctx=${c: -500}"; fi
}

test_continuity_rule() {
  local h c; h="$(new_home)"; mkdir -p "$h/kv"; write_config "$h" '{"vault_private":"~/kv"}'
  run_hook "$h"; c="$(ctx "$OUT")"
  if [[ "$c" == *"where did we leave off?"* && "$c" == *"without asking for consent"* && "$c" == *"never skip \`INDEX.md\` itself"* ]]; then ok "${FUNCNAME[0]}"
  else fail "${FUNCNAME[0]}" "no continuity / Current Focus rules"; fi
}

test_ups_key_found() {
  local h c; h="$(ups_vault)"; run_ups "$h" "how is ABC-448 going?"; c="$(ctx "$OUT")"
  if [[ $RC -eq 0 && "$c" == *"**ABC-448**"* && "$c" == *"2026-11-01-abc-448.md"* && "$c" == *"pub/Spaces/Org/decision.md"* \
        && "$c" == *"Notatnik.md:3:"* && "$c" != *"\`$h/kv/Notatnik.md\`"* ]]; then ok "${FUNCNAME[0]}"
  else fail "${FUNCNAME[0]}" "rc=$RC ctx=$c"; fi
}

test_ups_named_file_first() {
  local h c first; h="$(ups_vault)"; printf 'a mention of ABC-448\n' > "$h/kv/aaa.md"
  run_ups "$h" "ABC-448"; c="$(ctx "$OUT")"
  first="$(grep -m1 '^  - `' <<<"$c")"
  if [[ "$first" == *"abc-448.md"* && "$c" == *"aaa.md"* ]]; then ok "${FUNCNAME[0]}"
  else fail "${FUNCNAME[0]}" "first=$first"; fi
}

test_ups_archive_skipped() {
  local h; h="$(ups_vault)"; run_ups "$h" "what about XYZ-7"
  if [[ $RC -eq 0 && -z "$OUT" ]]; then ok "${FUNCNAME[0]}"; else fail "${FUNCNAME[0]}" "out=$OUT"; fi
}

test_ups_no_key() {
  local h; h="$(ups_vault)"; run_ups "$h" "where did we leave off? a file in UTF-8, abc-448 in lowercase"
  if [[ $RC -eq 0 && -z "$OUT" ]]; then ok "${FUNCNAME[0]}"; else fail "${FUNCNAME[0]}" "out=$OUT"; fi
}

test_ups_unknown_key() {
  local h; h="$(ups_vault)"; run_ups "$h" "take ABC-999"
  if [[ $RC -eq 0 && -z "$OUT" ]]; then ok "${FUNCNAME[0]}"; else fail "${FUNCNAME[0]}" "out=$OUT"; fi
}

test_ups_key_boundaries() {
  local h c; h="$(ups_vault)"; run_ups "$h" "(ABC-448), ABC-448 and XABC-448 and ABC-4480"; c="$(ctx "$OUT")"
  local n; n="$(grep -c '\*\*ABC-448\*\*' <<<"$c")"
  if [[ "$n" == 1 && "$c" != *"XABC-448"* && "$c" != *"ABC-4480"* ]]; then ok "${FUNCNAME[0]}"
  else fail "${FUNCNAME[0]}" "n=$n ctx=$c"; fi
}

test_ups_no_config() {
  local h; h="$(new_home)"; run_ups "$h" "ABC-448"
  if [[ $RC -eq 0 && -z "$OUT" ]]; then ok "${FUNCNAME[0]}"; else fail "${FUNCNAME[0]}" "out=$OUT"; fi
}

test_delegation_rule() {
  local h c; h="$(new_home)"; mkdir -p "$h/kv"; write_config "$h" '{"vault_private":"~/kv"}'
  run_hook "$h"; c="$(ctx "$OUT")"
  if [[ "$c" == *"**Delegation**"* && "$c" == *"Tasks from the message"* ]]; then ok "${FUNCNAME[0]}"
  else fail "${FUNCNAME[0]}" "no delegation rule"; fi
}

# topics_vault: HOME with a vault: a topic directory, a meeting note, an archive, a directory named after a team
topics_vault() {
  local h; h="$(new_home)"; mkdir -p "$h/kv/Spaces/Org/Invoices" "$h/kv/Spaces/Org/Meetings" "$h/kv/Spaces/Org/Alfa" "$h/kv/Archive/Invoices-old"
  write_config "$h" '{"vault_private":"~/kv"}'
  echo "# Invoices" > "$h/kv/Spaces/Org/Invoices/INDEX.md"
  echo "x" > "$h/kv/Spaces/Org/Meetings/2026-11-06-invoice-migration-q3.md"
  echo "x" > "$h/kv/Spaces/Org/Meetings/2026-11-07-other.md"
  printf '%s' "$h"
}

test_ups_topics_inflection() {
  local h c; h="$(topics_vault)"
  run_ups "$h" "find me fireflies links to the talks about invoicing and the invoice migration in ALFA"; c="$(ctx "$OUT")"
  if [[ "$c" == *"Topics from the message"* && "$c" == *"Invoices/INDEX.md"* && "$c" == *"invoice-migration-q3.md"* \
        && "$c" != *"other.md"* && "$c" != *Archive* && "$c" != *"Org/Alfa"* && "$c" != *"Tasks from the message"* ]]; then ok "${FUNCNAME[0]}"
  else fail "${FUNCNAME[0]}" "ctx=$c"; fi
}

test_ups_topics_dir_first() {
  local h first; h="$(topics_vault)"; run_ups "$h" "invoices"
  first="$(ctx "$OUT" | grep -m1 '^- `')"
  if [[ "$first" == *"Invoices/INDEX.md"* ]]; then ok "${FUNCNAME[0]}"; else fail "${FUNCNAME[0]}" "first=$first"; fi
}

test_ups_topics_stopwords_only() {
  local h; h="$(topics_vault)"; run_ups "$h" "find me links to the talks, check please"
  if [[ $RC -eq 0 && -z "$OUT" ]]; then ok "${FUNCNAME[0]}"; else fail "${FUNCNAME[0]}" "out=$OUT"; fi
}

test_ups_keys_and_topics() {
  local h c; h="$(topics_vault)"; echo "ABC-448 note" > "$h/kv/Spaces/Org/Invoices/abc-448.md"
  run_ups "$h" "ABC-448 and invoices"; c="$(ctx "$OUT")"
  if [[ "$c" == *"Tasks from the message"* && "$c" == *"Topics from the message"* ]]; then ok "${FUNCNAME[0]}"
  else fail "${FUNCNAME[0]}" "ctx=$c"; fi
}

test_spaces_map() {
  local h c; h="$(topics_vault)"; mkdir -p "$h/kv/Spaces/Org/Repositories/a" "$h/kv/Spaces/Org/Repositories/b" "$h/kv/Spaces/Org/.hidden"
  run_hook "$h"; c="$(ctx "$OUT")"
  if [[ "$c" == *"## Space map"* && "$c" == *"- Org (<private>): Alfa, Invoices, Meetings, Repositories (2 repo)"* && "$c" != *hidden* ]]; then ok "${FUNCNAME[0]}"
  else fail "${FUNCNAME[0]}" "ctx=${c: -400}"; fi
}

test_vault_first_rule() {
  local h c; h="$(new_home)"; mkdir -p "$h/kv"; write_config "$h" '{"vault_private":"~/kv"}'
  run_hook "$h"; c="$(ctx "$OUT")"
  if [[ "$c" == *"Vault first, external sources second"* && "$c" == *"Topics from the message"* && "$c" != *"## Space map"* ]]; then ok "${FUNCNAME[0]}"
  else fail "${FUNCNAME[0]}" "no vault-first rule, or a map without Spaces/"; fi
}


test_hooks_json() {
  if jq -e '.hooks.SessionStart[0].hooks[0].command | contains("session-start.sh")' "$PLUGIN/hooks/hooks.json" >/dev/null 2>&1; then ok "${FUNCNAME[0]}"
  else fail "${FUNCNAME[0]}" "hooks.json without SessionStart → session-start.sh"; fi
  # no matcher: the hook also runs on resume, clear and compact
  if jq -e '.hooks.SessionStart[0] | has("matcher") | not' "$PLUGIN/hooks/hooks.json" >/dev/null 2>&1; then ok "${FUNCNAME[0]}_no_matcher"
  else fail "${FUNCNAME[0]}_no_matcher" "a matcher limits SessionStart"; fi
  if jq -e '.hooks.UserPromptSubmit[0].hooks[0].command | contains("user-prompt-submit.sh")' "$PLUGIN/hooks/hooks.json" >/dev/null 2>&1; then ok "${FUNCNAME[0]}_ups"
  else fail "${FUNCNAME[0]}_ups" "hooks.json without UserPromptSubmit"; fi
}

test_old_config_only() {
  local h c; h="$(new_home)"; mkdir -p "$h/kv"; write_old_config "$h" '{"vault_private":"~/kv"}'
  run_hook "$h"; c="$(ctx "$OUT")"
  if [[ $RC -eq 0 && "$c" == *"/m-knowledge:knowledge-setup"* && "$c" == *"migration"* && "$c" != *"# Knowledge Protocol"* ]]; then ok "${FUNCNAME[0]}"
  else fail "${FUNCNAME[0]}" "ctx=${c:0:200}"; fi
}

test_magik_config_dir() {
  local h d c; h="$(new_home)"; d="$h/cfg"; mkdir -p "$h/kv" "$d"; printf '{"vault_private":"%s"}' "$h/kv" > "$d/knowledge.json"
  set +e; OUT="$(cd "$h" && HOME="$h" MAGIK_CONFIG_DIR="$d" CLAUDE_PLUGIN_ROOT="$PLUGIN" PATH="${HOOK_PATH:-$PATH}" bash "$HOOK" 2>/dev/null)"; RC=$?; set -e
  c="$(ctx "$OUT")"
  if [[ "$c" == *"# Knowledge Protocol"* && "$c" == *"$h/kv"* ]]; then ok "${FUNCNAME[0]}"
  else fail "${FUNCNAME[0]}" "MAGIK_CONFIG_DIR ignored"; fi
}

test_generic_protocol() {
  local h c; h="$(new_home)"; mkdir -p "$h/kv"; write_config "$h" '{"vault_private":"~/kv"}'
  run_hook "$h"; c="$(ctx "$OUT")"; local miss=""
  [[ "$c" == *"across the whole vault"* ]] || miss+=" lazy-vault"
  [[ "$c" == *"Research/<topic>/"* ]] || miss+=" research"
  [[ "$c" == *"Prompts/"* && "$c" == *"explicitly asks"* ]] || miss+=" prompts"
  [[ "$c" == *"pilot"* || "$c" == *"a-*"* || "$c" == *".ai/skills"* ]] && miss+=" company-specific"
  if [[ -z "$miss" ]]; then ok "${FUNCNAME[0]}"; else fail "${FUNCNAME[0]}" "missing/unwanted:$miss"; fi
}

run_all() {
  test_no_config
  test_broken_json
  test_missing_vault_dir
  test_tilde_vault
  test_spaces_and_extension
  test_ampersand_path
  test_no_public
  test_builtin_memory_rule
  test_public_present
  test_dedup_claude_md
  test_continuity_rule
  test_repo_context_by_dirname
  test_repo_context_stale
  test_repo_context_focus_date
  test_repo_context_no_focus
  test_repo_context_alias
  test_repo_context_public
  test_repo_context_none
  test_repo_context_git_origin
  test_delegation_rule
  test_ups_key_found
  test_ups_named_file_first
  test_ups_archive_skipped
  test_ups_no_key
  test_ups_unknown_key
  test_ups_key_boundaries
  test_ups_no_config
  test_ups_topics_inflection
  test_ups_topics_dir_first
  test_ups_topics_stopwords_only
  test_ups_keys_and_topics
  test_spaces_map
  test_vault_first_rule
  test_old_config_only
  test_magik_config_dir
  test_generic_protocol
}
run_all
test_hooks_json

# Second pass: the hook without jq (as usual on Windows); the config is read by node.
if command -v node >/dev/null; then
  NOJQ="$(mktemp -d)"
  for c in bash node cat grep dirname basename awk tr head sed date git cut; do ln -s "$(command -v "$c")" "$NOJQ/$c"; done
  echo "--- without jq (node)"
  HOOK_PATH="$NOJQ" run_all
fi

[[ $FAILS -eq 0 ]] && echo "ALL OK" || { echo "$FAILS FAILED"; exit 1; }
