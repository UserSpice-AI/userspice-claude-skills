#!/usr/bin/env bash
set -euo pipefail

script_dir=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
repo_root=$(CDPATH= cd -- "$script_dir/.." && pwd)
skills=(userspice-audit userspice-helper-lookup userspice-page-scaffold)

fail() {
    echo "FAIL: $*" >&2
    exit 1
}

for skill in "${skills[@]}"; do
    skill_dir="$repo_root/$skill"
    skill_file="$skill_dir/SKILL.md"
    [ -f "$skill_file" ] || fail "$skill/SKILL.md is missing"

    declared_name=$(awk -F ': *' '/^name:/{print $2; exit}' "$skill_file")
    [ "$declared_name" = "$skill" ] || fail "$skill frontmatter name is '$declared_name'"

    description=$(awk -F ': *' '/^description:/{sub(/^description: */, ""); print; exit}' "$skill_file")
    [ -n "$description" ] || fail "$skill description is missing"
    case "$description" in
        *'<'*|*'>'*) fail "$skill description contains an angle bracket" ;;
    esac

    while IFS= read -r reference; do
        [ -f "$skill_dir/$reference" ] || fail "$skill references missing $reference"
    done < <(grep -oE 'references/[A-Za-z0-9._/-]+\.md' "$skill_file" | sort -u)

    awk '
        /^```bash[[:space:]]*$/ { inside = 1; next }
        /^```[[:space:]]*$/ { if (inside) inside = 0; next }
        inside { print }
    ' "$skill_file" | bash -n
done

if grep -R -nE '(\.claude/settings\.json|Bash\((find|grep):\*\)|general-purpose)' \
    "$repo_root"/userspice-*/SKILL.md "$repo_root"/userspice-*/references 2>/dev/null; then
    fail "vendor-specific permission or worker instructions remain"
fi

if grep -R -nF "Input::get('csrf_token')" \
    "$repo_root"/userspice-*/SKILL.md "$repo_root"/userspice-*/references 2>/dev/null; then
    fail "legacy csrf_token field remains in executable guidance"
fi

if grep -R -nE '(touch|>>|printf.*>>|echo.*>>) .*\.gitignore|GITIGNORE=' \
    "$repo_root"/userspice-*/SKILL.md "$repo_root"/userspice-*/references 2>/dev/null; then
    fail "a skill still contains .gitignore mutation logic"
fi

ver_lt() {
    awk -v lhs="$1" -v rhs="$2" 'BEGIN {
        left_n = split(lhs, left, ".")
        right_n = split(rhs, right, ".")
        max_n = left_n > right_n ? left_n : right_n
        for (i = 1; i <= max_n; i++) {
            left_v = i <= left_n ? left[i] + 0 : 0
            right_v = i <= right_n ? right[i] + 0 : 0
            if (left_v < right_v) exit 0
            if (left_v > right_v) exit 1
        }
        exit 1
    }'
}

ver_lt 6.0.8 6.0.9 || fail "version comparison rejected an older patch"
! ver_lt 6.0.9 6.0.9 || fail "version comparison treated equal versions as older"
! ver_lt 6.1.0 6.0.9 || fail "version comparison treated a newer minor as older"
ver_lt 6.0 6.0.1 || fail "version comparison did not normalize a missing patch"
! ver_lt 10.0.0 9.9.9 || fail "version comparison mishandled multi-digit majors"

extract_php_template() {
    heading="$1"
    awk -v heading="$heading" '
        $0 == heading { section = 1; next }
        section && /^```php[[:space:]]*$/ { code = 1; next }
        code && /^```[[:space:]]*$/ { exit }
        code { print }
    ' "$repo_root/userspice-page-scaffold/references/scaffold-patterns.md"
}

if command -v php >/dev/null 2>&1; then
    extract_php_template '## Simple page' |
        sed -e "s#<INIT_REL>#users/init.php#g" \
            -e '/<AUTH_CHECK_PAGE>/d' \
            -e '/<PERMISSION_CHECK_PAGE>/d' \
            -e "s#<PAGE_TITLE_LITERAL>#'Example'#g" |
        php -l >/dev/null

    extract_php_template '## Form page that posts to itself' |
        sed -e "s#<INIT_REL>#users/init.php#g" \
            -e '/<AUTH_CHECK_PAGE>/d' \
            -e '/<PERMISSION_CHECK_PAGE>/d' \
            -e "s#<PAGE_TITLE_LITERAL>#'Example'#g" \
            -e "s#<VALIDATION_RULES>#'name' => ['display' => 'Name', 'required' => true]#" \
            -e "s#<FIELD_READS>#\$name = Input::get('name');#" \
            -e 's#<DB_WRITE>#// TODO#' \
            -e 's#<FORM_FIELDS_HTML>#<input name="name">#' |
        php -l >/dev/null

    extract_php_template '## AJAX endpoint inside a parsers folder' |
        sed -e "s#<INIT_REL>#users/init.php#g" \
            -e '/<AUTH_CHECK_AJAX>/d' \
            -e '/<PERMISSION_CHECK_AJAX>/d' \
            -e "s#<FIELD_READS>#\$name = Input::get('name');#" |
        php -l >/dev/null
fi

echo "All UserSpice skill checks passed."
