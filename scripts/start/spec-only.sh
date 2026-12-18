#!/usr/bin/env bash
# Before installation: use the calling checkout, never the kit's own spec.
set -euo pipefail
scripts="$(CDPATH='' cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd -P)"
source "$scripts/spec-lib.sh"
source "$scripts/install-lib.sh"
source "$scripts/template-residue-lib.sh"

usage='Usage: bash /path/to/product-kit/scripts/start/spec-only.sh init | check'
fail() { printf '%s\n' "$1" >&2; exit 1; }
case "${1:-}:$#" in
    init:1|check:1) ;;
    --help:1|-h:1) echo "$usage"; exit 0 ;;
    *) echo "$usage" >&2; exit 2 ;;
esac

export GIT_NO_LAZY_FETCH=1
root="$(git rev-parse --show-toplevel)"
[[ . -ef "$root" && ! . -ef "$scripts/.." ]] || fail 'Run from the root of your project.'
file=specs/SPEC.md
refusal="Spec only needs an uninstalled project with no other specs. Keep existing work and gates; see docs/adoption.md."
[[ ! -e .prdkit && ! -L .prdkit && ! -L specs ]] || fail "$refusal"

# Also catch deleted or sparse paths. A missing working copy is not a fresh start.
tracked="$(verify_lines git ls-files --with-tree=HEAD -- .prdkit specs)" ||
    fail 'Cannot check existing work. Use a Git checkout with at least one commit.'
if [ "$1" = init ]; then
    [[ -z "$tracked" && ! -e specs ]] || fail "$refusal"
    template="$scripts/../templates/spec-template.md"
    verify_lf_file "$template" || fail 'Missing or invalid single-file template.'
    mkdir specs
    cat "$template" > "$file"
    echo "Created $file. Fill in one journey and its promises, then run spec-only.sh check."
    exit 0
fi

[[ -z "$tracked" || "$tracked" = "$file" ]] || fail "$refusal"
[[ -f "$file" && ! -L "$file" ]] || fail "Expected a regular $file."
shopt -s dotglob
for path in specs/*; do [ "$path" = "$file" ] || fail "$refusal"; done

verify_lf_file "$file" || fail "Expected non-empty LF-terminated text in $file."
residue="$(verify_lines template_residue_rows "$root" "$file")"
if [ -n "$residue" ]; then
    while IFS="$SPEC_SEP" read -r _ slot; do echo "Check template: $slot" >&2; done <<< "$residue"
    exit 1
fi
spec_lifecycle_require "$root"
measure="$(spec_reading_lines "$file")"
read -r reading lines <<< "$measure"
[[ "$reading" =~ ^[0-9]+$ && "$lines" =~ ^[0-9]+$ ]] || fail "Cannot measure $file."
[ "$reading" -le 300 ] || fail "$file exceeds 300 reading lines; see workflows/spec.md for the split layout."

items="$(verify_lines spec_items "$root" "$file")"
citations="$(verify_lines spec_citations "$root" "$file")"
printf '%s\n%s\n' "$items" "$citations" | awk -F "$SPEC_SEP" '
    NF == 7 {
        if ($1 in defined) { print "Duplicate ID " $1 " at " $7; bad=1 }
        defined[$1]=$7
        if ($1 ~ /^J-[0-9][0-9]+$/ && $5 == "no") journey=1
    }
    NF == 2 && !($1 in defined) { print "Undefined ID " $1 " at " $2; bad=1 }
    END {
        if (!journey) { print "Define a current journey, e.g. - **J-01 Title** (hypothesis): ..."; bad=1 }
        exit bad
    }' >&2
echo "$file: spec-only checks passed ($reading/300 reading lines). No installation or approval verified."
