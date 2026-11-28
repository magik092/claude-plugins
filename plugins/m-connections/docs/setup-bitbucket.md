# Bitbucket via m-connections

The plugin runs `@aashari/mcp-server-atlassian-bitbucket` (stdio, pinned version 3.1.0) through `node bin/run-mcp.mjs bitbucket` (Linux, macOS, Windows). The token lives in a single file, not in `~/.claude.json`.

**When to use this server instead of the official Atlassian MCP:** the official server (Rovo) connects to one Atlassian organization. When the Bitbucket workspace belongs to a different organization than Jira (common when repositories live under a separate account), you will not see its repositories, PRs and builds from there. This community server talks directly to the Bitbucket API with your token, regardless of the organization.

## 1. Token

1. https://id.atlassian.com/manage-profile/security/api-tokens → **Create API token with scopes** → app **Bitbucket**.
2. Scopes, at least: `read:repository:bitbucket`, `read:pullrequest:bitbucket`, `write:pullrequest:bitbucket` (comments, approve, merge), `read:pipeline:bitbucket` (builds); optionally `write:issue:bitbucket`.
3. Copy the token (shown only once). App passwords are being phased out; use API tokens.

## 2. Secret file (you fill it in yourself)

```bash
mkdir -p ~/.config/magik
install -m 600 /dev/null ~/.config/magik/bitbucket.env
${EDITOR:-nano} ~/.config/magik/bitbucket.env
```

Native Windows (PowerShell; in Git Bash and WSL use the variant above):

```powershell
New-Item -ItemType Directory -Force "$HOME\.config\magik" | Out-Null
$f = "$HOME\.config\magik\bitbucket.env"; if (-not (Test-Path $f)) { New-Item $f | Out-Null }
icacls $f /inheritance:r /grant:r "${env:USERNAME}:F" | Out-Null   # access for you only
notepad $f
```

```
ATLASSIAN_USER_EMAIL=<Atlassian account e-mail>
ATLASSIAN_API_TOKEN=<token>
```

## 3. Check

`/mcp` → the `bitbucket` server from the `m-connections` plugin → Connected. Test: `bb_get` with `path: /user` returns your account; `path: /repositories/<workspace>` returns the list of repositories.

## Troubleshooting

| Symptom | Cause |
|---|---|
| "Connection closed" at startup | missing/empty `bitbucket.env` or no Node ≥ 18; the message is in the `/mcp` logs (prefix `m-connections:`) |
| `401` | wrong e-mail/token or the token expired; replace it in `bitbucket.env` |
| `403` on a comment / merge | token without `write:pullrequest` |
| two Bitbucket servers in `/mcp` | an old `claude mcp add bitbucket` entry; remove it: `claude mcp remove bitbucket -s user` |
