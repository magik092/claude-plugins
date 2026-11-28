# Shared functions of the m-knowledge hooks (sourced). Requires: CONFIG, HOOK_EVENT.

# JSON through jq, or node without it (Windows usually has no jq; plugins require node).
has() { command -v "$1" >/dev/null 2>&1; }

emit() {
  if has jq; then
    jq -n --arg ctx "$1" --arg ev "$HOOK_EVENT" '{hookSpecificOutput:{hookEventName:$ev,additionalContext:$ctx}}'
  elif has node; then
    node -e 'process.stdout.write(JSON.stringify({hookSpecificOutput:{hookEventName:process.argv[2],additionalContext:process.argv[1]}}))' "$1" "$HOOK_EVENT"
  else
    printf '%s\n' "$1"
  fi
  exit 0
}

# cfg_get <field>: a string value from the config or empty; code 1 when the config is not a JSON object.
cfg_get() {
  if has jq; then
    jq -e 'type == "object"' "$CONFIG" >/dev/null 2>&1 || return 1
    jq -r --arg k "$1" '.[$k] // empty' "$CONFIG"
  else
    node -e 'const fs = require("fs");
let c; try { c = JSON.parse(fs.readFileSync(process.argv[1], "utf8").replace(/^\uFEFF/, "")); } catch { process.exit(1); }
if (!c || typeof c !== "object" || Array.isArray(c)) process.exit(1);
const v = c[process.argv[2]]; if (typeof v === "string") process.stdout.write(v);' "$CONFIG" "$1"
  fi
}

expand() { local p="$1"; [[ "$p" == "~" || "$p" == "~/"* ]] && p="$HOME${p:1}"; printf '%s' "$p"; }
