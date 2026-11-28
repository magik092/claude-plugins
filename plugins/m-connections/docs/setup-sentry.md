# Sentry via m-connections

The plugin runs `@sentry/mcp-server` (stdio) through `node bin/run-mcp.mjs sentry` (Linux, macOS, Windows). The token and the host live in a single file, not in `~/.claude.json`.

## 1. Token

Sentry → **User Settings → Personal Tokens** (`https://<host>/settings/account/api/auth-tokens/`) → **Create New Token**, read-only scopes: `org:read`, `project:read`, `event:read`, `team:read`.

## 2. Secret file (you fill it in yourself)

```bash
mkdir -p ~/.config/magik
install -m 600 /dev/null ~/.config/magik/sentry.env
${EDITOR:-nano} ~/.config/magik/sentry.env
```

Native Windows (PowerShell; in Git Bash and WSL use the variant above):

```powershell
New-Item -ItemType Directory -Force "$HOME\.config\magik" | Out-Null
$f = "$HOME\.config\magik\sentry.env"; if (-not (Test-Path $f)) { New-Item $f | Out-Null }
icacls $f /inheritance:r /grant:r "${env:USERNAME}:F" | Out-Null   # access for you only
notepad $f
```

```
SENTRY_AUTH_TOKEN=<token>
SENTRY_HOST=<host without https://, e.g. sentry.example.com>
```

A different directory → the `MAGIK_CONFIG_DIR` variable.

## 3. Node

Node ≥ 22.15 is required. The launcher takes `node` from `PATH` and, when it is too old, the newest matching version from nvm (`~/.nvm/versions/node`). No matching version → `nvm install 22`.

## 4. Check

`/mcp` → the `sentry` server from the `m-connections` plugin → Connected. Test: the `find_organizations` tool returns your organization.

## Troubleshooting

| Symptom | Cause |
|---|---|
| "Connection closed" at startup | missing/empty `sentry.env` or no Node ≥ 22.15; the message is in the `/mcp` logs (prefix `m-connections:`) |
| `403 Forbidden` (HTML) on a query | the instance is behind a VPN / firewall; connect and retry. Without the network the server runs, but the API refuses |
| `401` | the token expired or is wrong; replace it in `sentry.env` |
| two Sentry servers in `/mcp` | an old `claude mcp add sentry` entry; remove it: `claude mcp remove sentry -s user` |
