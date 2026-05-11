# UserSpice Claude Code skills

Three Claude Code skills that teach Claude how to work correctly on a [UserSpice](https://userspice.com) site. They read the live install for canonical helper signatures, audit custom code against the framework's security checklist, and scaffold new pages with the right structure on the first try.

These are companion tools to the **ai_prompts** UserSpice plugin (available through Spice Shaker). The plugin ships agent-readable docs that explain the patterns; these skills are the slash commands that act on them. Each one works standalone — the plugin is optional supplementary context.

## The three skills

| Skill | Trigger | What it does |
|-------|---------|--------------|
| `userspice-audit` | `/userspice-audit` | Walks custom code (everything outside `users/`) and reports security/best-practices violations with file:line references. Never modifies code — report only. |
| `userspice-helper-lookup` | `/userspice-helper-lookup` | Resolves a helper name, class method, or task description to the canonical signature read live from `users/helpers/` and `users/classes/`. |
| `userspice-page-scaffold` | `/userspice-page-scaffold` | Generates a new page (simple guarded / form / AJAX endpoint) with `securePage`, CSRF via `tokenHere()`, `Token::check`, `Validate->check`, `safeReturn`, and `usError`/`usSuccess` flash messages wired correctly. Writes one file at a chosen path; touches nothing else. |

Each skill's own `SKILL.md` is the authoritative spec — read it for the full behavior, options, and edge cases.

## Install

Skills install per-user under `~/.claude/skills/<name>/SKILL.md`. Clone this repo, then drop each folder into place:

```bash
git clone https://github.com/userspice/userspice-claude-skills.git
mkdir -p ~/.claude/skills
cp -r userspice-claude-skills/userspice-audit          ~/.claude/skills/
cp -r userspice-claude-skills/userspice-helper-lookup  ~/.claude/skills/
cp -r userspice-claude-skills/userspice-page-scaffold  ~/.claude/skills/
```

Or install just the one you want by copying its folder only.

Verify Claude Code sees them — open a Claude Code session in any directory and type `/`; the three commands should appear in the list.

## Requirements

- **Claude Code** with skill support (skills folder at `~/.claude/skills/` is read on startup).
- **UserSpice 6.0.9+** on the site you're working with. Older installs trigger a warning and a y/N gate — some helper signatures, rule numbers, and KB references in the skills are calibrated against 6.0.9. Override the floor with the `MIN_USERSPICE_VER` environment variable if needed.
- **Bash** — every skill is bash-driven for the discovery / grep steps. On Linux and macOS this is native. On Windows, run Claude Code under Git Bash or WSL — both ship the required commands (`find`, `grep`, `sort`). Use forward-slash paths on Windows (`C:/Users/you/site`, not `C:\Users\...`).

## Permissions

The skills run `find` and `grep` extensively to locate UserSpice installs, walk file trees, and look up helper signatures. Without an allowlist, Claude Code will prompt for permission on every call.

After the first run, `userspice-audit` and `userspice-page-scaffold` offer to add the relevant entries (`Bash(find:*)`, `Bash(grep:*)`) to either `~/.claude/settings.json` (global) or `<install>/.claude/settings.json` (project) — opt in if you want to skip the prompts going forward. You can also add them yourself before first run:

```json
{
  "permissions": {
    "allow": ["Bash(find:*)", "Bash(grep:*)"]
  }
}
```

The skills never modify code under `users/` and never touch the database. `userspice-page-scaffold` writes exactly one new file at a path you confirm; `userspice-audit` writes only an audit report under `_noupload/audit-reports/`; `userspice-helper-lookup` is read-only.

## The ai_prompts plugin

These skills detect the presence of the **ai_prompts** UserSpice plugin (`usersc/plugins/ai_prompts/`) on the install they're working with. If installed, the plugin's prompt files are treated as the most current canonical reference for UserSpice patterns — the skills will read from them for context when explaining findings or recommending fixes. If the plugin isn't installed, the skills fall back to the canonical guide at <https://userspice.com/userspice-best-practices/>.

Install the plugin from the Spice Shaker plugin manager inside any UserSpice site, or browse it on [bugs.userspice.com](https://bugs.userspice.com).

## Compatibility

| OS | Status |
|----|--------|
| Linux | Native |
| macOS | Native |
| Windows (Git Bash) | Supported — use forward-slash paths |
| Windows (WSL) | Supported — use forward-slash paths |
| Windows (cmd / PowerShell directly) | Not supported — Claude Code must be using a bash environment |

## Reporting issues

Bug reports, feature requests, and questions: open an issue on this repo. For security-relevant issues (a prompt injection vector, a permissions escalation, an unsafe file operation), see [SECURITY.md](SECURITY.md) — please report those privately by email rather than in a public issue.


