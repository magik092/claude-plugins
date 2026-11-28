#!/usr/bin/env bash
# SessionStart: injects the knowledge protocol with the vaults from ~/.config/magik/knowledge.json.
# Never blocks the session: every path ends with exit 0.
set -uo pipefail
trap 'exit 0' ERR

PLUGIN_ROOT="${CLAUDE_PLUGIN_ROOT:-$(cd "$(dirname "$0")/.." && pwd)}"
CONFIG="${MAGIK_CONFIG_DIR:-$HOME/.config/magik}/knowledge.json"
PROTOCOL="$PLUGIN_ROOT/protocol/knowledge-protocol.md"
SETUP_MSG="The m-knowledge plugin is not configured (no config or no private vault). Once per session, at a natural moment, suggest /m-knowledge:knowledge-setup to the user. If another plugin in this session reports a knowledge config migration (an existing vault), do that first and do not create a new vault."

HOOK_EVENT="SessionStart"
# shellcheck source=common.sh
source "$PLUGIN_ROOT/hooks/common.sh"

STALE_DAYS=7
FOCUS_MAX_LINES=15

# repo_names: candidates for the current repo name: from origin, from the git root directory, from $PWD (no duplicates).
repo_names() {
  local url top names=()
  if has git; then
    url="$(git -C "$PWD" remote get-url origin 2>/dev/null | tr -d '\r')" || url=""
    [[ -n "$url" ]] && { url="${url%/}"; url="${url##*/}"; url="${url##*:}"; names+=("${url%.git}"); }
    top="$(git -C "$PWD" rev-parse --show-toplevel 2>/dev/null)" || top=""
    [[ -n "$top" ]] && names+=("${top##*/}")
  fi
  names+=("${PWD##*/}")
  printf '%s\n' "${names[@]}" | awk 'NF && !seen[$0]++'
}

# index_matches <INDEX.md> <names…>: the repo directory in the vault or its frontmatter `aliases:` matches one of the names.
index_matches() {
  local index="$1" dir aliases n; shift
  dir="$(basename "$(dirname "$index")")"
  aliases="$(awk 'NR==1 && $0!="---"{exit} NR>1 && $0=="---"{exit} /^aliases:/{sub(/^aliases:[ \t]*/,""); gsub(/[][,"\047]/," "); print}' "$index" | tr -d '\r')"
  for n in "$@"; do
    [[ "$n" == "$dir" ]] && return 0
    [[ " $aliases " == *" $n "* ]] && return 0
  done
  return 1
}

# focus_of <INDEX.md>: the `## Current Focus` section without the heading, trimmed.
focus_of() {
  awk '/^## Current Focus/{f=1; next} f && /^## /{exit} f' "$1" | tr -d '\r' | awk 'NF' | head -n "$FOCUS_MAX_LINES"
}

# updated_of <INDEX.md>: "<date>|<days ago>|<source>": `updated:` from the frontmatter, else the first "(YYYY-MM-DD)"
# in Current Focus, else the file modification time (via node).
updated_of() {
  has node || return 0
  node -e 'const fs = require("fs"); const f = process.argv[1];
const txt = fs.readFileSync(f, "utf8").replace(/^﻿/, "");
const fm = txt.match(/^---\r?\n([\s\S]*?)\r?\n---/);
const m = fm && fm[1].match(/^updated:\s*["\x27]?(\d{4}-\d{2}-\d{2})/m);
const cf = txt.match(/^## Current Focus[^\n]*\n[\s\S]*?\((\d{4}-\d{2}-\d{2})\)/m);
const src = m ? "updated" : cf ? "Current Focus" : "mtime";
const d = m ? new Date(m[1] + "T00:00:00") : cf ? new Date(cf[1] + "T00:00:00") : fs.statSync(f).mtime;
if (isNaN(d)) process.exit(0);
const day = (x) => new Date(x.getFullYear(), x.getMonth(), x.getDate());
const age = Math.round((day(new Date()) - day(d)) / 86400000);
const iso = d.getFullYear() + "-" + String(d.getMonth() + 1).padStart(2, "0") + "-" + String(d.getDate()).padStart(2, "0");
process.stdout.write(iso + "|" + age + "|" + src);' "$1" 2>/dev/null
}

# spaces_map: one line per space: its topic directories (Repositories only as a repo count).
spaces_map() {
  local layer vault space d name dirs out="" repos
  shopt -s nullglob
  for layer in private public; do
    vault="$private"; [[ "$layer" == public ]] && vault="$public"
    [[ -d "$vault/Spaces" ]] || continue
    for space in "$vault"/Spaces/*/; do
      dirs=""; repos=0
      for d in "$space"*/; do
        name="${d%/}"; name="${name##*/}"
        [[ "$name" == .* || "$name" == Archive ]] && continue
        if [[ "$name" == Repositories ]]; then
          for _ in "$d"*/; do repos=$((repos+1)); done
          continue
        fi
        dirs+="${dirs:+, }$name"
      done
      (( repos > 0 )) && dirs+="${dirs:+, }Repositories ($repos repo)"
      name="${space%/}"; name="${name##*/}"
      out+=$'\n'"- $name (<$layer>): ${dirs:-—}"
    done
  done
  shopt -u nullglob
  [[ -n "$out" ]] || return 0
  printf '%s' $'\n\n## Space map\n\nTopic directories in `Spaces/`: start a question about such a topic (meetings, agreements, links, people) from its `INDEX.md` (protocol section 1).'"$out"
}

# repo_context: the "Current repo" section for the working directory when the vault has its directory; otherwise empty.
repo_context() {
  local names=() index found=() layer vault out="" focus meta date age src
  while IFS= read -r n; do names+=("$n"); done < <(repo_names)
  [[ ${#names[@]} -gt 0 ]] || return 0
  shopt -s nullglob
  for layer in private public; do
    vault="$private"; [[ "$layer" == public ]] && vault="$public"
    [[ -d "$vault" ]] || continue
    for index in "$vault"/Spaces/*/Repositories/*/INDEX.md; do
      index_matches "$index" "${names[@]}" && found+=("$layer|$index")
    done
  done
  shopt -u nullglob
  [[ ${#found[@]} -gt 0 ]] || return 0

  out+=$'\n\n## Current repo: '"${names[0]}"$'\n\n'
  out+="The working directory has knowledge in the vault (protocol section 1). For questions about the state and continuity of work, start from these files and \`Notatnik.md\`, only then git/Jira."$'\n'
  for f in "${found[@]}"; do
    layer="${f%%|*}"; index="${f#*|}"
    out+=$'\n'"- \`$index\` (<$layer>)"
    meta="$(updated_of "$index")"
    if [[ -n "$meta" ]]; then
      date="${meta%%|*}"; age="${meta#*|}"; src="${age#*|}"; age="${age%%|*}"
      out+=", state as of $date ($src, $age days ago)"
      if (( age > STALE_DAYS )); then
        out+=$'\n'"  - WARNING: Current Focus is older than $STALE_DAYS days; verify it against git/Jira/the notepad and update it (protocol section 3)."
      fi
    fi
    focus="$(focus_of "$index")"
    if [[ -n "$focus" ]]; then
      out+=$'\n  - Current Focus:\n'"$(printf '%s\n' "$focus" | sed 's/^/    /')"
    else
      out+=$'\n'"  - no \`## Current Focus\` section; add it at the next update."
    fi
  done
  printf '%s' "$out"
}

# An old protocol wired manually into the global CLAUDE.md → do not duplicate.
if [[ -f "$HOME/.claude/CLAUDE.md" ]] && grep -q 'knowledge-protocol\.md' "$HOME/.claude/CLAUDE.md"; then
  exit 0
fi

has jq || has node || emit "$SETUP_MSG (no jq and no node: cannot read the config)"
[[ -f "$CONFIG" ]] || emit "$SETUP_MSG"

private="$(cfg_get vault_private)" || emit "$SETUP_MSG"
public="$(cfg_get vault_public)" || public=""
[[ -n "$private" ]] || emit "$SETUP_MSG"
private="$(expand "$private")"
[[ -d "$private" ]] || emit "$SETUP_MSG"

if [[ -n "$public" ]]; then public="$(expand "$public")"; fi
if [[ -z "$public" || ! -d "$public" ]]; then public="(none: the Public layer is unavailable)"; fi

[[ -f "$PROTOCOL" ]] || exit 0
ctx="$(cat "$PROTOCOL")"
ctx="${ctx//\{\{VAULT_PRIVATE\}\}/"$private"}"
ctx="${ctx//\{\{VAULT_PUBLIC\}\}/"$public"}"

ext="$private/Skills/m-knowledge.md"
if [[ -f "$ext" ]]; then
  ctx+=$'\n\n## Personal extension (cannot remove consent questions or safety gates)\n\n'
  ctx+="$(cat "$ext")"
fi

ctx+="$(spaces_map)"
ctx+="$(repo_context)"

emit "$ctx"
