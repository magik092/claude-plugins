# For plugin authors

Before committing: `bash scripts/check-all.sh` and `for t in tests/*.sh; do bash "$t"; done`. `lint-generic.sh` catches UUIDs and your private patterns from `~/.config/magik/lint-generic.txt` (PCRE, one per line, kept outside the repo: names, hosts, issue keys you do not want to publish) and from `LINT_GENERIC_EXTRA`.

Keep designs and development plans outside the repo (e.g. in your knowledge vault).

The repo is in English: docs, skills, scripts, messages and tests.

Releases: a `<plugin>--v<semver>` tag (e.g. `m-knowledge--v1.0.0`); dependencies from other marketplaces resolve against these tags.

## Compatibility: Linux, macOS, Windows

Skills and scripts must work on Linux, macOS and Windows (Claude Code on Windows runs commands in Git Bash; WSL is plain Linux). When writing them:

- **MCP servers** (`.mcp.json`): start them with `node` (an `.mjs` launcher without dependencies); `bash` on Windows may resolve to WSL or be missing from PATH. Example: `plugins/m-connections/bin/run-mcp.mjs`.
- **Other scripts in bash**, run as `bash "<path>"`: no reliance on the executable bit or the shebang (on Windows they run in Git Bash).
- **Only portable tool options** (macOS has BSD `sed`/`date`/`sort`): no `sed -i`, `date -I…`/`date -d`, `sort -V`, `readlink -f`, `stat -c`, `grep -P`. Dates: `date +%Y-%m-%dT%H:%M:%S%z`; date arithmetic → in Python or by the model.
- **Python** via the fallback `python3` → `python` → `py -3` (on Windows `python3` is often an alias to the Microsoft Store); open files with `encoding="utf-8"`, output with `sys.stdout.reconfigure(encoding="utf-8")`.
- **Files from the user** (`.env`, config) may have CRLF line endings: strip `\r` before use (`eval "$(tr -d '\r' < file)"`). Not `source <(...)`: bash 3.2 on macOS silently loads nothing then. In general, code must run in bash 3.2 (the macOS system bash), even though we recommend bash 5 from Homebrew to users.
- **Paths:** `$HOME/.config/...` instead of `/home/...`; Windows paths (`C:\...`, e.g. `NVM_HOME`) through `cygpath -u` when available; file names without `:`, `*`, `?` and not relying on letter case.
- **Optional tools** (`jq` etc.): check with `command -v` and have a `node` fallback (it is everywhere, since MCP servers need it) or degrade with a clear message; do not assume `apt`/`brew`.
- **Instructions in `SKILL.md` and guides** give commands that work in Git Bash and on macOS; a step the user runs in a terminal themselves (e.g. a token file) also has a PowerShell variant.
