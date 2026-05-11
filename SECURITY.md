# Security Policy

The skills in this repository are agent instructions that run on a developer's workstation. They read the local UserSpice install, grep code, write audit reports, and (in the case of `userspice-page-scaffold`) create one new file at a path the user confirms. They never modify code under `users/`, never touch the database, and never make outbound network calls.

We actively maintain the latest version of each skill. If a security issue is discovered in an older version of a skill and a fix is feasible without forcing users to update, we will backport the fix. Otherwise, we strongly recommend pulling the latest version from this repository.

## Supported Versions

| Version | Supported          |
| ------- | ------------------ |
| latest `main` | :white_check_mark: |
| anything older | :x:        |

Skills don't carry version numbers in their `SKILL.md` files (Claude Code doesn't currently have a skill-versioning concept). "Latest" means whatever's on this repo's `main` branch.

## Scope

Issues we consider in-scope for a security report:

- **Prompt injection vectors** — content the skill might read (file contents, command output, the canonical patterns reference, etc.) that could be crafted to make the skill take an unintended action.
- **Privilege escalation** — anywhere the skill might be coaxed into writing outside its declared boundaries (e.g. `userspice-page-scaffold` writing to a path other than the one the user confirmed).
- **Unsafe file operations** — paths constructed without proper validation, glob patterns that could match the wrong files, writes that could clobber unintended targets.
- **Permission-allowlist abuse** — anywhere the skill suggests adding broader permissions to `~/.claude/settings.json` than the documented `Bash(find:*)` / `Bash(grep:*)`.
- **Bugs in the audit checklist itself** — a rule that fails to flag a real anti-pattern, or one that flags safe code as unsafe in a way that leads developers to introduce a vulnerability in the "fix".

Out of scope:

- Bugs in UserSpice itself (report those to <https://bugs.userspice.com>).
- Issues in the `ai_prompts` plugin (report those to <https://bugs.userspice.com> as well — that's a separate project).
- Theoretical "what if Claude misinterprets this prompt" reports without a concrete reproduction.

## Reporting a Vulnerability

Please report (suspected) security vulnerabilities to mudmin@gmail.com. You will receive a response within 48 hours. If the issue is confirmed, we will publish a fix as soon as practical depending on complexity — historically within a few days.

Please include in the report:

- Which skill(s) the issue affects.
- The reproduction steps (the exact slash command invocation, the contents of any file the skill reads, the OS and Claude Code version).
- The unintended action you observed.

If you have a fix in mind, a draft pull request to a private fork is welcome but not required. Do not file the issue publicly until a patch is released.
