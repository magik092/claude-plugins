---
name: onboard-repo
description: "Sets up knowledge for a repository in the m-knowledge private vault: a Spaces/<Space>/Repositories/<repo>/ directory with INDEX.md (description, Current Focus, Facts) and an entry in the space's INDEX.md. Only with consent; never overwrites anything. Use when the user asks to \"set up knowledge for this repo\", \"onboard the repo to the vault\" (in any language), or agreed to the knowledge protocol's suggestion (a repo with no directory in the vault)."
---

# onboard-repo: knowledge for a new repository

Vault: `vault_private` from `$MAGIK_CONFIG_DIR/knowledge.json` (default `~/.config/magik/knowledge.json`). Paths below are relative to it. No config or no vault → suggest `/m-knowledge:knowledge-setup` and stop.

## Steps

1. **Repo name** `<repo>` = the slug from `git remote get-url origin` (last segment without `.git`); without a remote, the name of the git root directory (`git rev-parse --show-toplevel`), and outside git, the working directory's name. When the working directory is named differently from the slug, note that name as an alias (step 3).
2. **Space:** look through `Spaces/*/`. A `Spaces/*/Repositories/<repo>/` directory already exists → show its `INDEX.md` and stop (create nothing). The repo does not obviously belong to any space → ask the user; a new space → `Spaces/<Space>/INDEX.md` from `Templates/index-org.md` (replace `{{date}}`, `{{Org}}`).
3. **Repo INDEX:** prepare `Spaces/<Space>/Repositories/<repo>/INDEX.md` from `Templates/index-repo.md`, replacing every `{{...}}`: a 1–2 sentence description of the repo (README, structure), initial `## Facts` (stack, how to run the tests), an empty or starting `## Current Focus`; in the frontmatter `updated: <today>` and, when needed, `aliases: [<directory-name>]`.
4. **Space entry:** a row in the `## Repositories` table of `Spaces/<Space>/INDEX.md`, exactly in this format:

   ```markdown
   | <repo> | <one-line description> | [[Repositories/<repo>/INDEX]] |
   ```

   Remove the template's example row (`repo-x`) if this is the first entry.
5. **Consent:** show the new `INDEX.md` and the change in the space INDEX, wait for consent, only then save. No git in the vault.
6. **Report:** the files created; the next session in this repo gets the "Current repo" section from the hook.
