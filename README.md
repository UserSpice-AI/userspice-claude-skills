# UserSpice Agent Skills

Three portable Agent Skills for working correctly with a [UserSpice](https://userspice.com) site. They read the installed framework for canonical helper signatures, audit custom PHP against the UserSpice security checklist, and scaffold new pages with version-appropriate patterns.

The skills were originally developed for Claude Code. Their instructions are now maintained as host-neutral workflows for Claude Code and OpenAI Codex. Each skill remains independently installable.

These are companion tools to the optional **ai_prompts** UserSpice plugin available through Spice Shaker. The plugin provides versioned usage context; the installed UserSpice source remains authoritative for helper signatures.

## Skills

| Skill | Claude Code | Codex | What it does |
|---|---|---|---|
| `userspice-audit` | `/userspice-audit` | `$userspice-audit` | Audits custom PHP outside `users/` and writes a cited report without modifying application code or Git configuration. |
| `userspice-helper-lookup` | `/userspice-helper-lookup` | `$userspice-helper-lookup` | Resolves a helper name, class method, or task to the live signature, source location, example, and relevant warnings. |
| `userspice-page-scaffold` | `/userspice-page-scaffold` | `$userspice-page-scaffold` | Previews and writes one guarded page, self-posting form, or AJAX parser endpoint using confirmed live helpers. |

Both hosts may also select a skill implicitly when the request matches its description.

## Requirements

- Claude Code or OpenAI Codex with Agent Skills support.
- UserSpice 6.0.9 or newer. Older or unknown versions require confirmation because helpers and rules may differ.
- A Bash-compatible environment with `awk`, `find`, and `grep`.
- Git Bash or WSL on Windows, using forward-slash paths.

## Install

Clone the canonical repository:

```bash
git clone https://github.com/UserSpice-AI/userspice-claude-skills.git
```

### Claude Code

Copy one or all skill directories under `~/.claude/skills/`:

```bash
mkdir -p ~/.claude/skills
cp -r userspice-claude-skills/userspice-audit ~/.claude/skills/
cp -r userspice-claude-skills/userspice-helper-lookup ~/.claude/skills/
cp -r userspice-claude-skills/userspice-page-scaffold ~/.claude/skills/
```

### OpenAI Codex

Copy one or all skill directories under `~/.agents/skills/`:

```bash
mkdir -p ~/.agents/skills
cp -r userspice-claude-skills/userspice-audit ~/.agents/skills/
cp -r userspice-claude-skills/userspice-helper-lookup ~/.agents/skills/
cp -r userspice-claude-skills/userspice-page-scaffold ~/.agents/skills/
```

Codex also discovers repository-scoped skills under `.agents/skills/`. Both hosts can use symlinks to the checked-out skill directories when a single local copy is preferred.

## Write boundaries and host permissions

The skills describe the work they need but never manage the host agent's permissions, sandbox, approvals, or settings files.

- `userspice-helper-lookup` is read-only.
- `userspice-page-scaffold` writes one explicitly previewed and confirmed target file.
- `userspice-audit` writes one new report under `_noupload/audit-reports/`.

The audit does not add `_noupload/` to `.gitignore` and never reads or changes `.gitignore`. If your repository tracks `_noupload/`, generated reports will appear in the working tree normally.

None of the skills modify framework code under `users/` or touch the database.

## The ai_prompts plugin

When installed at `usersc/plugins/ai_prompts/`, its prompt files provide current UserSpice usage context. The skills read relevant prompt files completely when needed, but always verify helper and class signatures against the live `users/` source.

If the plugin is absent, the bundled checklists and patterns remain sufficient. The skills consult [UserSpice best practices](https://userspice.com/userspice-best-practices/) only when network access is available and additional context is useful.

## Compatibility status

| Platform | Status |
|---|---|
| Claude Code | Primary development environment; regression testing required after compatibility changes |
| OpenAI Codex | Agent Skills structure supported; representative runtime testing in progress |

Only mark both platforms fully tested after all three skills complete the fixture-based validation matrix in the compatibility plan.

Run the repeatable structural and template checks with:

```bash
./tests/validate-skills.sh
```

## Operating-system support

| OS | Status |
|---|---|
| Linux | Native Bash environment |
| macOS | Bash-compatible shell; portable version comparison does not require GNU `sort -V` |
| Windows with Git Bash | Supported with forward-slash paths |
| Windows with WSL | Supported with forward-slash paths |
| Windows cmd or PowerShell directly | Not supported for the bundled shell recipes |

## Reporting issues

Open repository issues for bugs, feature requests, and questions. For prompt-injection, permission-escalation, or unsafe-file-operation reports, follow [SECURITY.md](SECURITY.md) and report privately.
