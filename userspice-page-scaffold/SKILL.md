---
name: userspice-page-scaffold
description: "Generate a new UserSpice page (simple guarded page, form-with-handler, or AJAX parsers/ endpoint) with init.php include, securePage guard, CSRF via tokenHere(), Token::check on submit, Validate->check, safeReturn output escaping, and usError/usSuccess flash. Output is designed to pass /userspice-audit cleanly. Writes ONE file at the chosen path, never modifies anything else. Trigger: /userspice-page-scaffold"
---

# /userspice-page-scaffold

Generate a new UserSpice page with the right structure on day one — `init.php` include, `securePage` guard, CSRF via `tokenHere()`, `Token::check` on submit, `Validate->check`, `safeReturn` for output, `usError`/`usSuccess` for flash messages, and `Redirect::to` to redirect after a successful POST. The output passes a clean `/userspice-audit` run because every helper is wired the way the audit checklist expects.

**This skill writes ONE file at the user-chosen path. It never modifies anything else.**

## Usage

```
/userspice-page-scaffold                  # interactive — chained Q&A
/userspice-page-scaffold <path>           # path is the target file (still asks the rest)
```

Examples:
- `/userspice-page-scaffold feedback.php`
- `/userspice-page-scaffold usersc/contact.php`
- `/userspice-page-scaffold parsers/save_note.php`

## Platform notes

Same as `/userspice-audit`. Linux/macOS work as-is. Windows via Git Bash or WSL — use forward-slash paths.

## What this skill is for

Repetitive UserSpice page boilerplate is hard to get right from memory. The init.php relative path depends on file depth, the CSRF field name is `csrf` (not `csrf_token`), `Server::get('PHP_SELF')` beats `$_SERVER['PHP_SELF']`, and the order of the Token-check / Validate / Redirect dance has subtle requirements. This skill bakes all of that into three templates (simple page, form page, AJAX endpoint) and stamps out a fresh file — so the audit-pass-on-day-one promise stays true.

It does NOT:
- Modify routes, navigation, or menus — that's a separate concern.
- Add database tables — even when scaffolding a form. The DB write is left as a TODO comment with the right shape.
- Touch any file other than the new one being created.

## Canonical patterns reference

The **ai_prompts** UserSpice plugin (`usersc/plugins/ai_prompts/`) ships agent-readable prompts that document the same patterns this scaffold implements. If installed, it's the most current canonical reference — if you see drift between this skill's templates and the plugin's prompts, the plugin wins (it's versioned with the framework, this skill lags). Check once at the start of the run:

```bash
PROMPTS_DIR=""
[ -d "$INSTALL_ROOT/usersc/plugins/ai_prompts/prompts" ] && \
    PROMPTS_DIR="$INSTALL_ROOT/usersc/plugins/ai_prompts/prompts"
echo "prompts_dir:${PROMPTS_DIR:-NONE}"
```

If set, the most relevant files for this skill are:
- `secure_page_pattern.md.php` — the canonical page recipe (init.php bootstrap, securePage, CSRF, validation, output escaping, redirect-after-POST)
- `00_start_here.md.php` — common gotchas (path conventions, `Input::exists()` semantics, `$config` shadowing)

The `.md.php` extension is a security wrapper; the files are plain markdown — just `Read` them. Read the whole file — don't anchor on specific headings, since the structure evolves across plugin versions.

If `PROMPTS_DIR` is empty, the plugin isn't installed. Fall back to https://userspice.com/userspice-best-practices/.

If the plugin's recipe contradicts a template detail in this skill (helper name, path pattern, field name), adjust the generated file to match the plugin and note the drift in Step 6's post-write summary so the discrepancy gets reported back.

## What You Must Do When Invoked

### Step 0a — Locate the UserSpice install and verify version

Walk up from cwd looking for `users/init.php` to find `INSTALL_ROOT`. Then version-gate against `MIN_USERSPICE_VER` (default 6.0.9). Use the bash from `/userspice-helper-lookup` Step 0a — same pattern. Below floor: warn + y/N gate. UNKNOWN: same gate.

### Step 0b — Pre-grep helper signatures from the live install

The templates below reference helpers and class methods. Before assembling output, grep the install to confirm signatures match what the templates assume. **If a signature on this install differs from the template, trust the install** — adjust the template before writing the file, and note the drift in the post-write summary.

```bash
grep -nE 'function (safeReturn|tokenHere|securePage|usError|usSuccess|display_errors)\b' \
    "$INSTALL_ROOT/users/helpers/"*.php

grep -nE 'function (check|generate|exists|get|to|sanitized|hasPermission|isLoggedIn)\b' \
    "$INSTALL_ROOT/users/classes/Token.php" \
    "$INSTALL_ROOT/users/classes/Input.php" \
    "$INSTALL_ROOT/users/classes/Validate.php" \
    "$INSTALL_ROOT/users/classes/Server.php" \
    "$INSTALL_ROOT/users/classes/Redirect.php" \
    "$INSTALL_ROOT/users/classes/User.php" 2>/dev/null
```

Things to verify in particular:
- `safeReturn` — confirm one-arg form exists. (The two-arg form `safeReturn($v, true)` is recent — only relevant when generating retrofit code, which this skill doesn't do.)
- `Token::check` takes one arg (the token value).
- `Server::get('KEY', $default)` — confirm two-arg form.
- `securePage` exists (it's in `users/helpers/permissions.php`, not `us_helpers.php`).

### Step 1 — Gather requirements (chained Q&A)

Ask one question at a time. After each answer, set the variable and move to the next. Skip questions that don't apply to the chosen page type (e.g. don't ask about form fields for a simple page).

#### 1.1 — Path

If a path was passed on the command line, use it as `REL_PATH`. Otherwise:

> **Where does the page go?** Path relative to project root.
> Examples: `feedback.php`, `usersc/contact.php`, `admin/reports.php`, `parsers/save_note.php`.

Resolve to absolute: `TARGET = $INSTALL_ROOT/$REL_PATH`. Reject paths that aren't under `$INSTALL_ROOT`. Reject paths with `..` segments.

If `TARGET` already exists:
> ⚠️ `<path>` already exists. `[o]verwrite`, `[r]ename` (give a new name), or `[c]ancel`?

Default cancel.

#### 1.2 — Page type

> **Type?**
> - `simple` — guarded display page, no form
> - `form` — form that posts to itself, validated, on success redirects with usSuccess
> - `ajax` — AJAX endpoint (returns JSON, no template). MUST live inside a `parsers/` folder.
>
> Press enter for `form` (default).

For `ajax`, verify `REL_PATH` contains a `parsers/` segment. If not, suggest:
> AJAX endpoints must live in a `parsers/` folder so UserSpice's URL rewriter doesn't mangle them. Want me to use `<dirname>/parsers/<basename>` instead? (y/N)

#### 1.3 — Auth level

> **Auth?**
> - `public` — no securePage call (rare; pick this only for explicitly public pages)
> - `login` — securePage (any logged-in user with default permission for the page)
> - `permission <N>` — securePage AND `$user->hasPermission(N)` (specific permission ID)
>
> Press enter for `login` (default).

Note: in UserSpice, securePage already enforces per-page permissions configured in admin. The `permission <N>` mode adds an explicit code-level check on top — useful for code-as-source-of-truth checks or when the page mounts content for a specific permission.

#### 1.4 — Page title (skip for ajax)

> **Page title?** Used in the `<h1>` and as the `<title>` hint. Press enter to default to the filename.

#### 1.5 — Form fields (form / ajax only)

> **Form fields?** Comma- or space-separated `name:type` pairs.
> Types: `text`, `email`, `password`, `textarea`, `number`, `checkbox`, `select(opt1|opt2|opt3)`, `hidden`.
> Example: `name:text email:email message:textarea subscribe:checkbox`.
>
> Or paste a list, one per line. Or `none` for no fields.

Parse into an array of `{name, type, label}` where label is title-cased from the name (e.g. `first_name` → "First Name").

#### 1.6 — DB write (form only)

> **Write to a DB table on submit?** Table name (or `none` for a TODO comment).

If a table name is given, the scaffold inserts a `$db->insert($table, [...])` call with the field array. If `none`, a `// TODO:` comment goes in that spot.

### Step 2 — Compute the init.php path

The bootstrap line uses a plain *relative* path — this matches the framework convention (shipped pages like `users/admin.php:23` do `require_once '../users/init.php';`). `__DIR__` would also work but isn't the idiom — and `$abs_us_root` / `$us_url_root` can't be used here because they're set up *by* init.php, so they don't exist yet on this line.

Compute the relative segment from the new file's directory up to `$INSTALL_ROOT`, then append `users/init.php`:

- Project root file (`feedback.php`) → `users/init.php`
- One subdir deep (`usersc/contact.php`) → `../users/init.php`
- Two deep (`admin/reports/page.php`) → `../../users/init.php`

Formula: count the slashes in `REL_PATH` — that's the number of `..` segments needed.

```bash
DEPTH=$(echo "$REL_PATH" | tr -cd '/' | wc -c)
INIT_REL=""
i=0; while [ $i -lt $DEPTH ]; do INIT_REL="../$INIT_REL"; i=$((i+1)); done
INIT_REL="${INIT_REL}users/init.php"
echo "$INIT_REL"   # e.g. "../users/init.php" for usersc/contact.php
```

**Every other `require_once`** in the generated file (prep.php, html_footer.php, anything else) uses `$abs_us_root . $us_url_root . '...'` — those globals are defined by init.php and resolve correctly regardless of file location or subpath install. Never use `__DIR__`, `dirname(__FILE__)`, or hardcoded paths after the bootstrap line.

### Step 3 — Assemble the file content

Pick the matching template from the **Templates** section below. Substitute placeholders:

| Placeholder | Source |
|-------------|--------|
| `<INIT_REL>` | computed in Step 2 |
| `<PAGE_TITLE>` | from 1.4 |
| `<PERMISSION_CHECK>` | empty for `login` / `public`; for `permission <N>`, insert the check block (see Templates) |
| `<VALIDATION_RULES>` | built from form fields (1.5) using the **Field-type rule map** below |
| `<FORM_FIELDS_HTML>` | rendered from form fields (1.5) using the **Field-type input map** below |
| `<FIELD_READS>` | `$<name> = Input::get('<name>');` lines, one per field |
| `<DB_WRITE>` | from 1.6: either `$db->insert(...)` block or `// TODO:` comment |

For `public` auth, omit the entire `securePage` block. For `permission <N>`, add the permission check after the securePage line:

```php
if (!$user->hasPermission(<N>)) {
    usError('You do not have permission to view this page.');
    Redirect::to($us_url_root);
}
```

### Step 4 — Preview and confirm

Print the full proposed file content in chat with line numbers (so the user can quickly cite a line they want changed). Then:

> **Write `<TARGET>`?** `[y]es` / `[n]o` / `[e]dit` (describe a change)
>
> Default: yes.

On `e`, ask "what should I change?" — apply the change to the in-memory content, re-print, ask again.

On `n`, abort.

On `y` (or empty), proceed to Step 5.

### Step 5 — Write the file

Create the parent directory if it doesn't exist:

```bash
mkdir -p "$(dirname "$TARGET")"
```

Write the file content. Don't add a trailing comment about being scaffold-generated — leave the file clean.

### Step 6 — Post-write summary

Print:

```
✓ Wrote <relative-target> (<N> lines)

Next steps:
  - Visit it in a browser: <suggested URL based on REL_PATH>
  - Audit it: /userspice-audit <REL_PATH>
  - <if any signature drift was detected in Step 0b>: Note: the install's <helper> signature is <X>, which differs from this skill's defaults — the generated file uses the install's signature, but you may want to review.
```

If `--quick` or no permission asks were dismissed, skip Step 7. Otherwise:

### Step 7 — (Optional) Skip permission prompts next time

If the user dismissed prompts during this run, ask once whether to add `Bash(grep:*)` to settings. Same pattern as `/userspice-audit` Step 4. Skip silently if they're already covered.

---

## Templates

### Simple guarded page

```php
<?php
require_once '<INIT_REL>';
if (!securePage(Server::get('PHP_SELF'))) {
    die();
}
require_once $abs_us_root . $us_url_root . 'users/includes/template/prep.php';
<PERMISSION_CHECK>
?>

<div class="container py-4">
    <h1><?= safeReturn('<PAGE_TITLE>') ?></h1>

    <p>Replace this content with your own.</p>
</div>

<?php require_once $abs_us_root . $us_url_root . 'users/includes/html_footer.php'; ?>
```

### Form page (posts to itself)

```php
<?php
require_once '<INIT_REL>';
if (!securePage(Server::get('PHP_SELF'))) {
    die();
}
require_once $abs_us_root . $us_url_root . 'users/includes/template/prep.php';
<PERMISSION_CHECK>

global $db;

$errors = [];

if (Input::exists()) {
    if (!Token::check(Input::get('csrf'))) {
        usError('Invalid security token. Please refresh and try again.');
        Redirect::to(Server::get('PHP_SELF'));
    }

    $validate = new Validate();
    $validate->check($_POST, [
        <VALIDATION_RULES>
    ]);

    if ($validate->passed()) {
        <FIELD_READS>

        <DB_WRITE>

        usSuccess('Saved successfully.');
        Redirect::to(Server::get('PHP_SELF'));
    } else {
        $errors = $validate->errors();
    }
}
?>

<div class="container py-4">
    <h1><?= safeReturn('<PAGE_TITLE>') ?></h1>

    <?= display_errors($errors) ?>

    <form method="post" action="<?= safeReturn(Server::get('PHP_SELF')) ?>">
        <?= tokenHere() ?>

        <FORM_FIELDS_HTML>

        <button type="submit" class="btn btn-primary">Save</button>
    </form>
</div>

<?php require_once $abs_us_root . $us_url_root . 'users/includes/html_footer.php'; ?>
```

### AJAX endpoint (parsers/)

```php
<?php
require_once '<INIT_REL>';

header('Content-Type: application/json');

// CSRF — first thing, before any DB or auth logic.
if (!Token::check(Input::get('csrf'))) {
    http_response_code(403);
    echo json_encode(['ok' => false, 'error' => 'Invalid security token']);
    die();
}

// Auth re-check — the URL rewriter exempts parsers/, so we have to gate explicitly.
if (!isset($user) || !$user->isLoggedIn()) {
    http_response_code(401);
    echo json_encode(['ok' => false, 'error' => 'Not logged in']);
    die();
}

<PERMISSION_CHECK_AJAX>

global $db;

<FIELD_READS>

// TODO: replace with the real handler logic.
<DB_WRITE>

echo json_encode(['ok' => true]);
```

For `<PERMISSION_CHECK_AJAX>` (when permission `<N>` is required):

```php
if (!$user->hasPermission(<N>)) {
    http_response_code(403);
    echo json_encode(['ok' => false, 'error' => 'Forbidden']);
    die();
}
```

---

## Field-type maps

### Input HTML map

For each form field, render the matching HTML block. Substitute `<NAME>` and `<LABEL>`. The `value=""` attribute uses `Input::get('<NAME>')` so the form is "sticky" on validation failure.

**text / email / number / password / hidden:**
```html
<div class="mb-3">
    <label for="<NAME>" class="form-label"><LABEL></label>
    <input type="<TYPE>" id="<NAME>" name="<NAME>" class="form-control"
           value="<?= safeReturn(Input::get('<NAME>')) ?>" required>
</div>
```

For `hidden`, omit the wrapping `<div>` and label.

**textarea:**
```html
<div class="mb-3">
    <label for="<NAME>" class="form-label"><LABEL></label>
    <textarea id="<NAME>" name="<NAME>" class="form-control" rows="4" required><?= safeReturn(Input::get('<NAME>')) ?></textarea>
</div>
```

**checkbox:**
```html
<div class="form-check mb-3">
    <input type="checkbox" id="<NAME>" name="<NAME>" value="1" class="form-check-input"
           <?= Input::get('<NAME>') ? 'checked' : '' ?>>
    <label for="<NAME>" class="form-check-label"><LABEL></label>
</div>
```

**select(opt1|opt2|opt3):**
```html
<div class="mb-3">
    <label for="<NAME>" class="form-label"><LABEL></label>
    <select id="<NAME>" name="<NAME>" class="form-select" required>
        <option value="opt1" <?= Input::get('<NAME>') === 'opt1' ? 'selected' : '' ?>>opt1</option>
        <option value="opt2" <?= Input::get('<NAME>') === 'opt2' ? 'selected' : '' ?>>opt2</option>
        <!-- etc per option list -->
    </select>
</div>
```

### Validate rule map

For each form field, emit a rule entry inside `Validate->check()`:

| Type | Rule entry |
|------|-----------|
| `text` | `'<NAME>' => ['display' => '<LABEL>', 'required' => true, 'min' => 1, 'max' => 255]` |
| `email` | `'<NAME>' => ['display' => '<LABEL>', 'required' => true, 'valid_email' => true]` |
| `password` | `'<NAME>' => ['display' => '<LABEL>', 'required' => true, 'min' => 8]` |
| `textarea` | `'<NAME>' => ['display' => '<LABEL>', 'required' => true, 'min' => 1, 'max' => 5000]` |
| `number` | `'<NAME>' => ['display' => '<LABEL>', 'required' => true, 'is_numeric' => true]` |
| `checkbox` | (omit — checkboxes are presence/absence, not validated) |
| `select(...)` | `'<NAME>' => ['display' => '<LABEL>', 'required' => true]` |
| `hidden` | (omit unless explicitly requested) |

The rule name for numeric values is **`is_numeric`** (not `numeric`) on UserSpice — this is a common gotcha. Other useful rules on the same install: `is_int` / `is_integer`, `matches`, `unique`, `unique_update`, `is_in_array`, `is_in_database`, `is_datetime`. Verify before recommending in custom field types:

```bash
grep -nE "case '[^']+'" "$INSTALL_ROOT/users/classes/Validate.php" 2>/dev/null
```

`required` is handled specially (not via a `case` block — it's checked at the top of the rule loop). Don't be confused if `grep "case 'required'"` returns nothing.

If the install is missing a rule the template wants (e.g. very old version without `valid_email`), drop back to the generic `'min' => 5, 'max' => 255` shape and note the drift in Step 6's post-write summary.

---

## Honesty rules

- Write exactly one file. Don't touch anything else — not menus, not routes, not the database.
- Don't add a comment header saying "generated by /userspice-page-scaffold" — leave the file clean. The git commit history is enough provenance.
- If the user's request would require touching a second file (e.g. "and add it to the menu"), say no — that's outside this skill's scope. Suggest they do it manually or that we build a separate menu-edit skill.
- Never invent helper names. If a helper the template wants doesn't exist on the install (Step 0b found a drift), either swap to one that does or stop and ask.
- Show the full proposed file before writing. Don't write first and explain after.
- Default the confirmation to "yes" only after preview is shown. Default to "cancel" if the file already exists at the target path.
