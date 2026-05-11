---
name: userspice-audit
description: "Audit a UserSpice site's custom code (everything outside the users/ framework folder) against the official UserSpice security & best-practices guide. Reports violations with file:line references — does NOT modify code. Trigger: /userspice-audit"
---

# /userspice-audit

Audit a UserSpice project's custom code against the 12 rules of the official UserSpice Security & Best Practices guide. Report findings with file paths, line numbers, and concrete fixes. **This skill never modifies code — it only reports.**

The audit covers **everything in the project except known framework/vendor paths**. UserSpice's framework code lives in `users/` and is out of scope (the maintainers own it). Everything else — top-level pages, `usersc/`, custom folders, plugins, AJAX parsers — is the developer's responsibility and gets audited.

## Usage

```
/userspice-audit                          # audit the whole project (minus framework/vendor)
/userspice-audit <path>                   # audit a folder, or a single file if path is a .php file
/userspice-audit <file.php>               # single-file mode (auto-detected when path is a file)
/userspice-audit --scope app              # only PHP files outside usersc/, plugins, parsers/
/userspice-audit --scope usersc           # only files inside usersc/ (excluding plugins/parsers)
/userspice-audit --scope plugins          # only usersc/plugins/
/userspice-audit --scope ajax             # only parsers/ folders (anywhere)
/userspice-audit --walk                   # sequential file-by-file with inline findings (no subagents)
/userspice-audit --quick                  # skip the plan-confirmation step, just run
```

## Platform notes

- **Linux / macOS** — works as-is. All commands (`find`, `grep`, bash arrays, `case`) are standard.
- **Windows** — works through Git Bash or WSL (whichever Claude Code's Bash tool is configured to use). Both ship the required commands. Two things to know:
  - **Use forward slashes in paths.** Type `C:/Users/you/site` or `/c/Users/you/site`, not `C:\Users\you\site` — backslashes get interpreted as escape sequences in bash.
  - **Path display will look like Unix.** When the skill prints `<install_root>/usersc` it'll show `/c/Users/you/site/usersc` (Git Bash) or `/mnt/c/Users/you/site/usersc` (WSL), not `C:\Users\...`. Cosmetic — the paths still work.
- **Settings.json location is the same everywhere** — `~/.claude/settings.json` resolves correctly on all three platforms.

## What this skill is for

UserSpice ships with helpers (`Input::get`, `Token::check`, `safeReturn`, `RateLimit`, etc.) precisely so app code doesn't have to reinvent CSRF, escaping, SQL safety, or rate limiting. App code that bypasses those helpers — by reaching into `$_POST` directly, interpolating user input into SQL, or echoing raw values — is what this audit catches.

The 12 rules below are exhaustive — anything not covered here is out of scope for this audit.

## Canonical patterns reference

The **ai_prompts** UserSpice plugin (`usersc/plugins/ai_prompts/`) ships agent-readable prompts for UserSpice patterns and pitfalls. If it's installed on this site, it's the most current canonical reference — read from it when you need deeper context for a finding, especially when explaining a fix or assessing whether something is a false positive. Check once at the start of the run:

```bash
PROMPTS_DIR=""
[ -d "$INSTALL_ROOT/usersc/plugins/ai_prompts/prompts" ] && \
    PROMPTS_DIR="$INSTALL_ROOT/usersc/plugins/ai_prompts/prompts"
echo "prompts_dir:${PROMPTS_DIR:-NONE}"
```

If set, the most relevant files for this skill are:
- `00_start_here.md.php` — index + common gotchas (Input::exists, path conventions, $config shadowing, etc.)
- `secure_page_pattern.md.php` — canonical page recipe with anti-patterns called out
- `where_to_look.md.php` — file map

The `.md.php` extension is a security wrapper; the files are plain markdown — just `Read` them. Read the whole file — don't anchor on specific headings, since the structure evolves across plugin versions.

If `PROMPTS_DIR` is empty, the plugin isn't installed. Fall back to the canonical guide at https://userspice.com/userspice-best-practices/.

The 12 rules below are still the source of truth for what gets flagged — the plugin is supplementary context, not a replacement for the checklist.

## What You Must Do When Invoked

Follow these steps in order. Do not skip steps.

### Step 0a — Locate the UserSpice install and verify version

Walk up from the current directory looking for `users/init.php`. The first ancestor (or cwd itself) that has it is the **install root**. This sets `INSTALL_ROOT` — used later to scope exclusions (`$INSTALL_ROOT/users` is framework code, always skipped).

```bash
INSTALL_ROOT=""
DIR="$(pwd)"
while [ "$DIR" != "/" ]; do
    if [ -f "$DIR/users/init.php" ]; then
        INSTALL_ROOT="$DIR"; break
    fi
    DIR="$(dirname "$DIR")"
done
echo "install_root:${INSTALL_ROOT:-NONE}"
```

If no install was found, ask the user where it is: "Couldn't find a UserSpice install (no `users/init.php` in this dir or any ancestor). Where is it? (paste an absolute path, or `cancel`)". Wait for the answer; verify the path; cancel = stop.

#### Version check

After locating the install, verify it meets the minimum supported version. The audit checklist (helper signatures, rule numbers, KB references) is calibrated against **6.0.9+**. Below that, recommendations may misfire. Override the floor with `MIN_USERSPICE_VER` if needed.

```bash
MIN_USERSPICE_VER="${MIN_USERSPICE_VER:-6.0.9}"
VER_FILE="$INSTALL_ROOT/users/includes/user_spice_ver.php"
USER_SPICE_VER=""
[ -f "$VER_FILE" ] && USER_SPICE_VER=$(grep -oE "[0-9]+\.[0-9]+\.[0-9]+" "$VER_FILE" 2>/dev/null | head -1)

ver_lt() {
    [ "$1" = "$2" ] && return 1
    [ "$(printf '%s\n%s\n' "$1" "$2" | sort -V | head -n1)" = "$1" ]
}

if [ -z "$USER_SPICE_VER" ]; then
    echo "version:UNKNOWN (min:$MIN_USERSPICE_VER)"
elif ver_lt "$USER_SPICE_VER" "$MIN_USERSPICE_VER"; then
    echo "version:$USER_SPICE_VER BELOW $MIN_USERSPICE_VER"
else
    echo "version:$USER_SPICE_VER ok"
fi
```

Behavior:
- **`ok`** — silent, continue to Step 0b.
- **`BELOW`** — warn and ask before proceeding:
  > ⚠️ **UserSpice version warning:** Detected `<X.Y.Z>` at `users/includes/user_spice_ver.php`. This skill targets **<MIN>+**. Some helper signatures, rule numbers, or KB references may not match. Continue anyway? (y/N)

  Default no — wait for explicit `y`/`yes`. Anything else stops the run.
- **`UNKNOWN`** — version file missing or unparseable. Same shape, but say "Couldn't determine UserSpice version (read failed at `<path>`)." Same y/N gate.

### Step 0b — Ask which folder (or file) to audit

Skip this step ONLY when a path was explicitly passed on the command line (`/userspice-audit /some/path`); in that case use it as `TARGET` and continue.

Otherwise, prompt the user to pick the audit target. The target can be the install root, any subfolder, or a single `.php` file. Show useful candidates:

```bash
# Candidates: cwd, usersc/, install root — only show ones that exist and are distinct
echo "cwd: $(pwd)"
echo "usersc: $INSTALL_ROOT/usersc"
echo "install_root: $INSTALL_ROOT"
```

Prompt:

> **Which folder should I audit?**
>
>   • Current dir — `<cwd>`  *(default)*
>   • `usersc/` — `<install_root>/usersc`
>   • Whole site — `<install_root>`
>
> Press enter for the default, type `usersc` or `whole`, or paste any folder OR a single .php file path.

Wait for the user's answer. Set `TARGET` to the chosen path. Resolve `~` and relative paths to absolute. Verify the path exists; if not, re-prompt.

**Mode detection — branch here:**

```bash
if [ -f "$TARGET" ]; then
    MODE="single"     # single-file mode
elif [ -d "$TARGET" ]; then
    MODE="folder"     # bucketed audit
else
    # re-prompt
fi
```

- **`MODE=single`** — skip Step 1 (no bucketing), skip the plan menu. Go straight to Step 2's single-file path: audit just this file inline, then jump to Step 3.
- **`MODE=folder`** — continue with Step 1.

`TARGET` does NOT need to contain `users/init.php` — it's just the audit target. The framework exclusion uses `INSTALL_ROOT/users`, which was found in Step 0a regardless of where `TARGET` points.

### Step 0c — Pre-load canonical helper signatures

Before any auditing, grep the framework helpers for the canonical signatures of the helpers the report will recommend. This puts the real signatures in context so fix snippets are accurate the first time, instead of being invented from memory and corrected later.

```bash
# Canonical helpers — grep for declarations and one line of context
grep -nE 'function (safeReturn|trustedHtml|tokenHere|safeJsonEncodeForJs|safeCurl|hed)\b' \
    "$INSTALL_ROOT/users/helpers/us_helpers.php"

# Canonical class methods used in fix suggestions
grep -nE '(public|static).*function (getInstance|to|sanitized|generate|check|getClientIp|getHost|getOrigin|unique)\b' \
    "$INSTALL_ROOT/users/classes/Redirect.php" \
    "$INSTALL_ROOT/users/classes/Token.php" \
    "$INSTALL_ROOT/users/classes/Hash.php" \
    "$INSTALL_ROOT/users/classes/Server.php" \
    "$INSTALL_ROOT/users/classes/Input.php" 2>/dev/null
```

Read enough surrounding context (3-5 lines around each match) to confirm parameter counts and return types. **If a helper signature in this codebase contradicts what's in the Audit Checklist below, trust the codebase, not the checklist** — note the discrepancy in the report's "Notes" section.

The project root is the audit target. **In scope:** every `.php` file under the project root EXCEPT the exclusion paths below. **Out of scope** (always skipped):

- `users/` — framework code, owned by UserSpice maintainers
- any `vendor/` directory at any depth (Composer / third-party)
- `node_modules/`, `.git/`, `.svn/`, `.hg/`
- `_noupload/` — convention for working files outside the webroot
- backup/dump folders: anything matching `*_backup`, `*_bak`, `*.orig`

### Step 1 — Enumerate and classify

Walk the audit target and bucket files. Buckets are mutually exclusive — every PHP file lands in exactly one. Order matters: parsers and plugins win over the generic "app" bucket.

The canonical plugins location is `$INSTALL_ROOT/usersc/plugins` regardless of where `$TARGET` points. Compute it once, then only include plugins that fall inside `$TARGET`:

```bash
PLUGINS_DIR="$INSTALL_ROOT/usersc/plugins"

# Common exclusion args used in every find below.
# */users/* would also match a custom folder named users, but find is rooted at $TARGET
# and the framework users/ lives at $INSTALL_ROOT/users — only reachable when
# TARGET == INSTALL_ROOT, so this works in practice.
EXCLUDES=( -not -path '*/users/*' -not -path '*/vendor/*' \
           -not -path '*/node_modules/*' -not -path '*/.git/*' \
           -not -path '*/_noupload/*' )

# Bucket 1 — AJAX (parsers/): every parsers/ folder anywhere in scope.
# These take precedence — files here belong to the ajax bucket regardless of where they sit.
find "$TARGET" -type d -name parsers "${EXCLUDES[@]}"

# Bucket 2 — Plugins: one bucket per plugin directory, but only those inside TARGET.
if [ -d "$PLUGINS_DIR" ]; then
    case "$PLUGINS_DIR/" in
        "$TARGET"/*|"$TARGET/")
            find "$PLUGINS_DIR" -mindepth 1 -maxdepth 1 -type d ;;
    esac
fi

# Bucket 3 — App: every other .php file under TARGET, minus framework/vendor,
# minus anything already claimed by parsers/ or the plugins dir.
find "$TARGET" -type f -name '*.php' "${EXCLUDES[@]}" \
  -not -path '*/parsers/*' \
  -not -path "$PLUGINS_DIR/*"
```

The "app" bucket subsumes the old "pages / includes / usersc" split — the rules are the same for all of them, and grouping them avoids missing top-level pages outside `usersc/`. If the bucket gets large (>30 files), partition it for fanout: by top-level subdirectory (e.g. one chunk per `usersc/`, one per `admin/`, one per the project root) so each chunk has shared context.

Skip these extensions in all buckets: `.css .js .html .json .lock .md .png .jpg .gif .svg .map .min.*`. PHP only — that's where the rules apply.

Print a plan summary:

```
Audit plan for $TARGET:
  app:      N PHP files across <K> top-level dirs
  plugins:  N plugins (X total PHP files)
  ajax:     N parsers/ folders (Y total PHP files)

Excluded: users/ (framework), vendor/, node_modules/, _noupload/

Will fan out subagents for: <plugins with >2 PHP files; app chunks if app > 30 files>
Will audit in main thread: ajax, small plugins, small app chunks
```

If `--quick` was given, skip the menu. If `--scope` was passed on the command line, only enumerate that bucket and skip the menu. If `--walk` was passed on the command line, set `MODE=walk` and skip the menu.

Otherwise, present the options menu and wait for the user's answer:

> **Options:**
>
>   • _enter_ — proceed as planned (parallel where possible)
>   • `list`  — show me the actual file list before starting
>   • `walk`  — file-by-file with inline findings (slower, more visible — no subagents)
>   • `scope` — narrow it (e.g. `just plugins`, `skip ajax`, `usersc only`)
>   • `one`   — just audit a single file (paste the path)

Handle each:
- **enter (or empty)** — set `MODE=parallel`, continue to Step 2.
- **`list`** — print every file path the audit will scan, grouped by bucket. Then re-show the same menu (minus `list`) and wait again.
- **`walk`** — set `MODE=walk`, continue to Step 2.
- **`scope <expr>`** — re-filter the buckets per the user's expression (e.g. drop the ajax bucket, keep only plugins), re-print the plan, ask again.
- **`one <path>`** — set `TARGET=<path>`, set `MODE=single`, continue to Step 2.

### Step 2 — Run the audits

Three execution modes — `MODE` was set in Step 0b or Step 1.

#### MODE=single (one file)

Read the file with `Read`. Apply the full **Audit Checklist** to it manually — no grep needed for one file. Print findings inline as you go:

```
$TARGET
  HIGH  Rule 04 — line 42 — SQL interpolation
        $db->query("SELECT * FROM users WHERE id = " . $id)
        Fix: use placeholder + bind: $db->query("... WHERE id = ?", [$id])
  ...
  No more findings.
```

Then jump to Step 3 with the single-file findings — the report still gets written, just with one file's worth of content.

#### MODE=walk (sequential, inline)

Build a flat ordered list of every PHP file across all buckets (parsers first, then plugins, then app — that's the order findings will stream in). For each file, in order:

1. Print `→ $file` so the user sees where you are.
2. Read the file. Apply the **Audit Checklist** with grep + Read context-checks.
3. Print any findings inline immediately (same format as single-file mode above), or `clean` if none.
4. Move to the next file.

No subagents in walk mode. The user can stop at any time. After the last file, jump to Step 3 to write the consolidated report.

#### MODE=parallel (default — bucketed fanout)

For each bucket, apply the **Audit Checklist** below. Two execution paths within parallel mode:

**Subagent fanout** — dispatch parallel `general-purpose` subagents (all in the same message) for:
- Each plugin with more than 2 PHP files (one subagent per plugin).
- The `app` bucket if it has more than 30 PHP files: split it by top-level subdirectory (e.g. one chunk for `usersc/`, one for the project root, one per other custom dir like `admin/`), one subagent per chunk.

Each subagent receives:
- The list of files (or directory) to audit
- The full Audit Checklist (paste it into the prompt)
- Instructions to return findings as JSON: `{"findings": [{"file": "...", "line": N, "rule": "RULE_NUM", "severity": "HIGH|MEDIUM|LOW", "snippet": "...", "issue": "...", "fix": "..."}]}`
- Instructions: report only, never modify

**Main-thread audit** — for the ajax bucket, small plugins, and a small `app` bucket, do it yourself. Use `grep -nE` with the patterns in the checklist, then read the surrounding context with `Read` to verify it's a real finding (not a false positive in a comment or string).

### Step 3 — Synthesize the report

Aggregate all findings (yours + subagents'). Deduplicate. Group by severity, then by rule.

**Report destination:** `$INSTALL_ROOT/_noupload/audit-reports/audit-report-YYYY-MM-DD.md`. Set this up with the following bash before writing:

```bash
REPORT_DIR="$INSTALL_ROOT/_noupload/audit-reports"
mkdir -p "$REPORT_DIR"

# Make sure _noupload is gitignored (root .gitignore). Add the entry only if missing.
GITIGNORE="$INSTALL_ROOT/.gitignore"
touch "$GITIGNORE"
if ! grep -qxE '_noupload/?' "$GITIGNORE"; then
    [ -s "$GITIGNORE" ] && [ "$(tail -c1 "$GITIGNORE")" != "" ] && echo "" >> "$GITIGNORE"
    echo "_noupload/" >> "$GITIGNORE"
fi

# Build a non-clobbering filename — append -N if today's report already exists
DATE=$(date +%Y-%m-%d)
REPORT="$REPORT_DIR/audit-report-$DATE.md"
N=2
while [ -e "$REPORT" ]; do
    REPORT="$REPORT_DIR/audit-report-$DATE-$N.md"
    N=$((N+1))
done
echo "$REPORT"
```

This guarantees:
- `_noupload/audit-reports/` exists (creates both dirs if needed).
- `_noupload/` is in `.gitignore` (idempotent — only adds if missing).
- Re-running on the same day doesn't overwrite previous reports — the second run of the day becomes `audit-report-2026-05-05-2.md`, the third becomes `-3`, etc.

Use this structure:

```markdown
# UserSpice Best-Practices Audit
**Date:** YYYY-MM-DD
**Target:** <absolute path>
**Scope:** <buckets audited>
**Files scanned:** N
**Findings:** X high · Y medium · Z low

## High-severity findings
### Rule 04 — SQL parameter binding
- `usersc/plugins/foo/bar.php:42` — `$db->query("... " . $var)` interpolates user input. Use placeholders: `$db->query("... = ?", [$var])`.
  ```php
  $rows = $db->query("SELECT * FROM x WHERE y = '" . $_POST['y'] . "'");
  ```

### Rule 03 — CSRF
...

## Medium-severity findings
...

## Low-severity findings
...

## Files clean
<list of audited files with no findings>
```

Then print to chat: a short summary (counts by severity, top 3 most-common rules violated, path to the full report). **Do not paste the full report in chat** — point at the file.

End with: "Report written to `<path>`. Want me to walk through any specific finding?"

### Step 4 — Offer to skip permission prompts next time

The audit just completed; the user has now seen the value the skill provides and is in a position to decide whether to grant it broader permissions. Check whether `Bash(find:*)` and `Bash(grep:*)` are already covered:

```bash
SETTINGS_USER="$HOME/.claude/settings.json"
SETTINGS_PROJ="$INSTALL_ROOT/.claude/settings.json"
NEEDED=""
for tool in find grep; do
    found=0
    for f in "$SETTINGS_USER" "$SETTINGS_PROJ"; do
        [ -f "$f" ] && grep -qE "\"Bash\\(${tool}" "$f" 2>/dev/null && found=1
    done
    [ $found -eq 0 ] && NEEDED="$NEEDED $tool"
done
echo "needed:$NEEDED"
```

If `NEEDED` is empty, skip this step silently — they're already set up.

If the user dismissed prompts during the run (or NEEDED is non-empty), ask once:

> Want to skip the `find` / `grep` prompts next time? I can add them to:
>
>   1. **Global** — `~/.claude/settings.json` (works on every project)
>   2. **This project** — `<install_root>/.claude/settings.json`
>   3. **No, leave it** — keep prompting
>
> Reply `1`, `2`, or `3`.

On `1` or `2`: edit the chosen settings.json. If the file doesn't exist, create it with `{ "permissions": { "allow": ["Bash(find:*)", "Bash(grep:*)"] } }`. If it exists, add the missing entries to `permissions.allow` without duplicating, preserving other entries and formatting.

On `3` or no answer: do nothing. Don't ask again this session.

---

## Audit Checklist

Each rule maps to a number from the canonical best-practices guide. Patterns are starting points — verify with `Read` before reporting; comments and strings can produce false positives.

### Rule 02 — Input::get over $_POST / $_GET (HIGH)
- **Anti-pattern:** `\$_POST\[`, `\$_GET\[`, `\$_REQUEST\[` outside of `init.php`/framework files.
- **Exceptions (do NOT flag these):**
  1. **Validate passthrough** — `Validate->check($_POST, ...)`. Passing the whole array to the validator is idiomatic.
  2. **Rich-text editor fields** — Summernote, TinyMCE, CKEditor, ProseMirror, Quill, etc. submit raw HTML on purpose, and the project's render path (e.g. `parseKBDocs()`) is built to handle it. Switching these to `Input::get()` would `htmlspecialchars()`-encode the HTML on save, double-encoding it on every subsequent render. **Mark these as "contextual exception" with severity LOW**, noting that the field appears to be a rich-text editor target — never flag HIGH.
  3. **JSON / file uploads** — endpoints that read raw `php://input` or `$_FILES` are not in scope for this rule.
- **Fix (default):** `Input::get('field')` or `Input::exists()`.
- **Why:** `Input::get()` trims and runs `htmlspecialchars()`; raw access skips that.

**Retrofit caveat (when proposing fixes on existing apps):** swapping `$_POST → Input::get` on a save handler in production-data territory is risky. New rows will be `htmlspecialchars`-encoded; old rows are still raw. If the matching display path also gets `safeReturn()`, new rows render as double-encoded text (`Tom&amp;amp;Jerry`). The safer retrofit pattern is **escape at output, not input** — leave the save side alone, fix the display side with `safeReturn()` / `trustedHtml()` as appropriate. Greenfield code: do both. Brownfield code touching existing tables: prefer output-side fixes only, and call out the migration cost in the report.

### Rule 03 — CSRF tokens (HIGH)
- **The canonical field name is `csrf`, NOT `csrf_token`.** UserSpice's `tokenHere()` helper at `users/helpers/us_helpers.php:1553` emits `<input type="hidden" name="csrf" value="...">`. Reports must use `csrf` in fix suggestions and grep against `name=["']csrf["']` (with optional `_token` only as a fallback search for legacy code).
- **Anti-pattern:** `<form` with `method="post"` and no CSRF field at all. Or a handler that calls `Input::exists()` / processes a POST without `Token::check(`.
- **Preferred fix (form side):** `<?= tokenHere(); ?>` — one call emits the whole hidden input. Don't suggest a literal `<input type="hidden">` snippet when the helper exists.
- **Fix (handler side):** `if (!Token::check(Input::get('csrf'))) { Redirect::to(...); }` — note `csrf`, not `csrf_token`.
- **Why:** without CSRF, attackers can submit forms on a logged-in user's behalf from another site.

### Rule 04 — SQL parameter binding (HIGH)
- **Anti-pattern:** any `$db->query(...)` argument that contains string concatenation (`.`) with a variable, or interpolated `$var` inside the SQL string. Also `sprintf` building a SQL string.
- **Anti-pattern:** user input flowing into `ORDER BY`, table names, or `LIMIT/OFFSET` without a whitelist or `(int)` cast.
- **Fix:** `$db->query("... ?", [$var])`, or `$db->insert/update/delete`. For identifiers: `in_array($col, $allowedCols, true)`. For LIMIT: `(int)` cast into a named variable, then interpolate.
- **Why:** SQL injection.

### Rule 05 — Server::get over $_SERVER (MEDIUM)
- **Anti-pattern:** `\$_SERVER\[` direct access in app code (outside `users/`).
- **Fix:** `Server::get('HTTP_HOST')`, `Server::getClientIp($trustedProxies)`, `Server::getOrigin($trustedProxies)`.

### Rule 06 — safeReturn for output escaping (MEDIUM)

UserSpice has three distinct output helpers — pick the right one for the field's content type. Step 0c's helper-preload should have grabbed the canonical signatures from `users/helpers/us_helpers.php`; if any signature differs from what's described here, **trust the codebase, not this checklist**, and note the discrepancy in the report.

| Helper | Use for | Notes |
|--------|---------|-------|
| `safeReturn($var)` | Plain-text fields (names, emails, titles) | One-arg form: `htmlspecialchars` with `ENT_QUOTES` and UTF-8 |
| `safeReturn($var, true)` | Plain-text fields whose value was already `htmlspecialchars`-encoded once on the way in (e.g. via `Input::get()` then stored) | Two-arg form: decodes first via `hed()`, then re-escapes. Avoids double-encoding artifacts like `Tom&amp;amp;Jerry`. Verify the second arg exists in this install before recommending it. |
| `trustedHtml($var)` | Fields that legitimately contain rendered HTML (Summernote/TinyMCE/CKEditor output, parsed Markdown from `parseKBDocs()`, admin-edited HTML) | Identity function with `@psalm-taint-escape html` annotation — passes content through and tells the static analyzer "this is intentionally HTML". |
| `safeJsonEncodeForJs($var)` | Values embedded inside `<script>` blocks | `json_encode` with all `JSON_HEX_*` flags so quotes/tags/ampersands cannot break out of a JS string literal. |

- **Anti-pattern:** `<?= $var ?>` or `<?= $row->field ?>` in template files (raw, unescaped).
- **Anti-pattern:** `<?= htmlspecialchars($var) ?>` — works but trips Psalm; not the project standard.
- **Fix:** match the helper to the content type per the table above.
- **Why:** XSS from unescaped DB content rendered to the page.

**Don't naively flag rich-text editor fields as Rule 06 violations.** A Summernote field rendered with `trustedHtml()` is correct; "fixing" it to `safeReturn()` would render the user's intended HTML as escaped source text. See Rule 02 carve-outs for how to recognize these fields.

### Rule 07 — Redirect::to (HIGH)
- **Anti-pattern:** `header('Location: ' . $something)` followed by `exit`. Especially dangerous if `$something` comes from user input.
- **Fix:** `Redirect::to('account.php')` for fixed targets, `Redirect::sanitized(Input::get('next'), null, 302, ['same_origin' => true])` for user-supplied destinations.
- **Why:** open redirect + CRLF header injection.

### Rule 08 — Crypto (HIGH)
- **Anti-pattern:** `md5(uniqid())`, `mt_rand()`, `rand()`, or `str_shuffle` used to generate a token, reset code, or cookie value.
- **Anti-pattern:** `spiceEncrypt(` called on a password or anything that should be one-way hashed.
- **Fix:** `Hash::unique()` for unguessable tokens. `password_hash()` / `password_verify()` for passwords (already in the User class — don't roll your own).

### Rule 09 — Validate class (LOW)
- **Soft signal:** chains of `if (empty($_POST['x'])) { $errors[] = ... }` building up a manual validation chain. Not always wrong, but `Validate->check()` is preferred when there are 3+ fields.
- **Fix:** `(new Validate)->check($_POST, [...])`, then `display_errors()`.

### Rule 10 — RateLimit on auth endpoints (HIGH)
- **Anti-pattern:** any handler that processes login, register, password-reset, magic-link, 2FA verify, or email-verify and does NOT call `RateLimit->check(`. Identify these by file name (`login.php`, `forgot.php`, `register.php`, `reset_*.php`) or by the presence of `password_verify(`, `Hash::unique()` issued to a user, etc.
- **Fix:** `$rl = new RateLimit; if (!$rl->check('login', ['ip' => Server::getClientIp(), 'email' => $email])) { die(...); }` and `$rl->record(...)` after.

### Rule 11 — $config shadowing (HIGH)
- **Anti-pattern:** `\$config\s*=` at global scope (i.e., not inside a function). Same goes for `$user`, `$db`, `$settings`, `$abs_us_root`, `$us_url_root` reassigned at global scope.
- **Fix:** rename the local variable.
- **Why:** `$config` at global scope IS `$GLOBALS['config']`. Assigning to it nukes the framework's config tree mid-request.

### Rule 12 — AJAX endpoints in parsers/ (HIGH on auth gaps)
For every PHP file inside a `parsers/` folder, verify ALL of:
1. **CSRF check first:** `Token::check(Input::get('csrf_token'))` before any DB writes.
2. **Auth re-check:** `securePage($_SERVER['PHP_SELF'])` or equivalent.
3. **Permission re-check:** if the parent page calls `$user->hasPermission(N)`, the parser must too.
- **Anti-pattern:** AJAX endpoint outside a `parsers/` folder (the URL rewriter will mangle it).
- **Anti-pattern:** parser missing any of the three checks above. Missing CSRF or auth = HIGH. Missing permission re-check = HIGH if the page enforces one.

### Rule (DB pattern) — global $db inside functions (LOW)
- **Anti-pattern:** `DB::getInstance()` called inside a function in app code. Works, but the project convention is `global $db;`.
- **Fix:** `function foo() { global $db; ... }`.

---

## False-positive guards

Before reporting any finding, verify with `Read`:
- The pattern is in executable code, not a comment (`//`, `#`, `/* ... */`) or a string literal in an unrelated context (e.g., a string that happens to contain `$_POST` as documentation).
- For SQL findings: the variable being interpolated actually carries user input. `$db->query("SELECT * FROM " . TABLE_PREFIX . "users")` interpolates a constant — not a finding.
- For CSRF findings on forms: the form actually mutates state. `<form method="get">` and search forms don't need CSRF.
- For Rule 11: an assignment like `$config = $GLOBALS['config']` inside a function is fine.

When unsure, mark the finding as severity LOW with a note: "verify manually — pattern matched but context is ambiguous."

## Honesty rules

- Never modify code in this skill. Report only.
- Never invent a rule that isn't in this checklist. The 12 rules above are exhaustive — if you spot something else, mention it in a "Notes" section at the end of the report, not as a numbered finding.
- Always show the file:line and the actual snippet so the user can verify. Don't summarize without citation.
- If a bucket has zero findings, say so — silence on a bucket reads as "I forgot it."
