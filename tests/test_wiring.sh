#!/usr/bin/env bash
# Every installed reference resolves; workflows are included in the installation corpus.
source "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
it "public wrappers point to installed protocol and a real operation"
for file in "$PK_ROOT"/commands/*.md "$PK_ROOT/scripts/agents-section.md"; do
    entry="$(cat "$file")"
    assert_contains "$entry" '.prdkit/workflows/protocol.md' "$(basename "$file") loads protocol"
    assert_not_contains "$entry" '.prdkit/workflows/README.md' "$(basename "$file") skips index"
    case "${file##*/}" in
        prdkit.md|agents-section.md) routes="change resume review inbox" ;;
        prdkit-product.md) routes=spec ;;
        prdkit-target.md) routes=planning ;;
        *) routes="${file##*/prdkit-}"; routes="${routes%.md}" ;;
    esac
    for route in $routes; do
        assert_contains "$entry" ".prdkit/workflows/$route.md" "$(basename "$file") routes to $route"
    done
done
it "command frontmatter is one-line YAML every harness loads"
# Harnesses parse frontmatter as YAML. Hold each line to a subset every parser accepts: a key
# and a double-quoted value, or a plain one-line value with no leading indicator, `: ` or ` #`.
# Anything else (a continuation line, a bare colon) is reported with its line number.
# A heredoc inside $(...) does not parse in bash 3.2 when it holds a quote or a backtick.
read -r -d '' frontmatter_awk <<'AWK' || true
NR == 1 { if ($0 != "---") { print "1: no opening ---"; exit } next }
/^---$/ { closed = 1; exit }
/^[a-z][a-z0-9_-]*: "[^"]*"$/ { next }
{
    v = $0
    if (sub(/^[a-z][a-z0-9_-]*: /, "", v) && v != "" && !index("-?:,[]{}#&*!|>'\"%@` \t", substr(v, 1, 1)) \
        && !index(v, ": ") && !index(v, " #") && v !~ /:$/) next
    print NR ": " $0
}
END { if (!closed) print "no closing ---" }
AWK
for file in "$PK_ROOT"/commands/*.md; do
    bad="$(awk "$frontmatter_awk" "$file")"
    if [ -z "$bad" ]; then _ok "$(basename "$file") frontmatter"; else _no "$(basename "$file") frontmatter" "$bad"; fi
done
# Where PyYAML exists, parse it the way a harness does; the subset above runs everywhere.
if python3 -c 'import yaml' 2>/dev/null; then
    for file in "$PK_ROOT"/commands/*.md; do
        if python3 - "$file" 2>/dev/null <<'PY'; then _ok "$(basename "$file") parses as YAML"; else _no "$(basename "$file") parses as YAML"; fi
import sys, yaml
meta = yaml.safe_load(open(sys.argv[1], encoding="utf-8").read().split("---\n", 2)[1])
assert isinstance(meta, dict) and isinstance(meta.get("description"), str) and meta["description"].strip()
PY
    done
fi
it "all workflow/template/helper references resolve to shipped sources"
while IFS= read -r ref; do
    case "$ref" in
        .prdkit/workflows/*) source_path="workflows/${ref##*/}" ;;
        .prdkit/templates/*) source_path="templates/${ref##*/}" ;;
        .prdkit/scripts/bash/*) source_path="scripts/${ref##*/}" ;;
        *) continue ;;
    esac
    assert_file "$PK_ROOT/$source_path" "installed reference $ref"
done < <(grep -rohE '\.prdkit/(workflows/[a-zA-Z0-9-]+\.md|templates/[a-zA-Z0-9-]+\.md|scripts/bash/[a-zA-Z0-9-]+\.sh)' "$PK_ROOT/commands" "$PK_ROOT/workflows" "$PK_ROOT/scripts/agents-section.md" | sort -u)
it "templates have an operational or documented consumer"
for file in "$PK_ROOT"/templates/*.md; do
    name="$(basename "$file")"
    if grep -rqF "$name" "$PK_ROOT/workflows" "$PK_ROOT/scripts" "$PK_ROOT/docs"; then _ok "$name used"; else _no "$name orphaned"; fi
done

# Product-Kit covers: R-03, R-05
it "the native resume example returns either focused status or current guidance"
mkdir -p .prdkit/workflows .prdkit/scripts/bash 'local skills' || exit 1
installed=.prdkit/workflows/resume.md
skill="$PWD/local skills/SKILL.md"
cp "$PK_ROOT/workflows/resume.md" "$installed" && cp "$installed" "$skill" || exit 1
lookup="$(awk '/^```bash$/ { code=1; next } /^```$/ { if (code) exit } code { print }' "$skill")"
# Older project copies lack the example; the installed protocol must supply the guard.
guard="$(sed -n 's/^if \(cmp .*\); then$/\1/p' "$skill")"
if [ -n "$guard" ]; then
    assert_contains "$(cat "$PK_ROOT/workflows/protocol.md")" "$guard" "comparison independent of native copy"
else
    _no "missing resume comparison"
fi
# Observe the call and propagate lookup failures without depending on a Git fixture.
cat > .prdkit/scripts/bash/status.sh <<'SH'
echo "lookup $*"
exit "${lookup_exit:-0}"
SH
run env skill="$skill" bash -c "$lookup"
assert_eq 0 "$STATUS"
assert_eq 'lookup --local-only --focus export-csv' "$OUTPUT" "identical skill: one lookup, no playbook output"
run env skill="$skill" lookup_exit=2 bash -c "$lookup"
assert_eq 2 "$STATUS" "failure after a match remains a failed lookup"
printf '\nNew checkout instructions\n' >> "$installed"
for source in "$skill" "$PWD/missing"; do
    run env skill="$source" bash -c "$lookup"
    assert_eq 0 "$STATUS"
    assert_eq "$(cat "$installed")" "$OUTPUT" "stale or unavailable skill: only installed instructions"
done
rm "$installed"
run env skill="$skill" bash -c "$lookup"
assert_not_contains "$OUTPUT" 'lookup ' "missing installed operation cannot use the copy"
if [ "$STATUS" -ne 0 ]; then _ok "missing operation fails"; else _no "missing operation fails"; fi
finish
