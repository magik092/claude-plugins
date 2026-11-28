# claude-plugins (magik092)

[Claude Code](https://code.claude.com) plugins for a developer's everyday work.

```
/plugin marketplace add magik092/claude-plugins
/plugin install <plugin>@magik092
```

| Plugin | What it does |
|---|---|
| `m-connections` | Bitbucket and Sentry MCP servers with secrets in `~/.config/magik/*.env` ([Bitbucket](plugins/m-connections/docs/setup-bitbucket.md), [Sentry](plugins/m-connections/docs/setup-sentry.md)) |
| `m-knowledge` | the developer's knowledge protocol in every session: a private vault (+ an optional shared one), the repo's Current Focus, a map of spaces; setup: `/m-knowledge:knowledge-setup` (`~/.config/magik/knowledge.json`) |
| `m-jira` | `jira-rest`: attachments and fields as text via the Jira REST API v2 (`~/.config/magik/jira.env`) |

Configuration: `~/.config/magik/` (or the directory in `MAGIK_CONFIG_DIR`). Works on Linux, macOS and Windows (Git Bash).

For authors: [docs/authors.md](docs/authors.md).
