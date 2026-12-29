#!/usr/bin/env bash
# Product-Kit covers: P1.B-04 R-01 R-03 Q-01 Q-02
source "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
project="$(make_inited_project --copy --host none)" || exit 1
track_tmp "$project"
cd "$project" || exit 1
fill_seeded_policy "$project" || exit 1
git checkout -qb 001-book || exit 1
split() { bash .prdkit/scripts/bash/split-spec.sh "$@"; }
doctor() { bash .prdkit/scripts/bash/doctor.sh --checkout-only --strict; }
save() { git add -A && git commit -qm "$1" || exit 1; }
mkdir -p specs/changes
cat > specs/SPEC.md <<'MD'
# Booking
**Stage**: Idea · next: MVP.
## Direction
- **Now**: Compare times while booked.
- **Why**: Calling is the only safe way.
- **Next proof**: Conflict preserves the original.
- **Later**: More filters.
- **Basis**: [Proof](#journeys) [Choice](#d-01-confirm-first)
## Lifecycle
**Now**: Idea · **Next**: MVP
## Problem and users
Customers risk losing a booking while rescheduling.
## Journeys
- **J-01 Reschedule** (validated): Compare times while booked.
  Keep the original on conflict. [Design](design.md)
<!--
## Not a real heading
-->
## Requirements and qualities
- **R-01 Keep booking** (hypothesis): Keep the original on conflict. Journeys: J-01.
- **Q-01 Fast** (validated): Confirm in a second. Journeys: J-01. Enforced by: clock.
## Constraints and non-goals
- **C-01 Private**: Show only the owner's reservations.
- **N-01 Sell tickets**: Leave sales to another service.
## Shape and parts
| Part | Purpose | Maturity |
|------|---------|----------|
| P1 Calendar | J-01, R-01, Q-01 | validated |
## P1 Calendar
- **P1.B-01 Confirm**: Reject conflicts.
## Decisions and why it works
### D-01 Confirm first
Cancelling first risks R-01. [Requirement](#requirements-and-qualities)
## Left open
How long should a held slot last?
MD
printf '%s\n' '# Design' '## Direction' '## Composition' '## Copy' '## Decisions' > specs/design.md
cat > specs/changes/001-book.md <<'MD'
# Change: Show available slots

**Opened**: 2026-12-01
**Parts**: P1
**Journeys**: J-01
**Tier**: T1

## Intent
Follow [the journey](../SPEC.md#journeys).

## Tasks
- [ ] T001 Show available slots.

## State
**Step**: implementation
**Waiting on**: nothing
**Next**: Check availability.
MD
echo 'Read [the choice](specs/SPEC.md#d-01-confirm-first).' > README.md
save 'small project'
it 'the single file stays supported'
run doctor
assert_eq 0 "$STATUS" "$OUTPUT"
assert_not_contains "$OUTPUT" '/prdkit-product split'
assert_file specs/SPEC.md

it 'overflow points to an opt-in preview'
awk '/^- \*\*Q-01/ {for(i=1;i<=270;i++) print "Supporting evidence " i "."} {print}' specs/SPEC.md > .git/grown
mv .git/grown specs/SPEC.md
save 'growing project'
run doctor
assert_eq 1 "$STATUS" "$OUTPUT"
assert_contains "$OUTPUT" '/prdkit-product split'
run split --preview
assert_eq 0 "$STATUS" "$OUTPUT"
assert_contains "$OUTPUT" 'J-01 -> specs/product/journeys/j-01-reschedule.md'
assert_contains "$OUTPUT" 'P1.B-01 -> specs/parts/p1-calendar.md'
assert_contains "$OUTPUT" 'D-01 -> specs/architecture/decisions.md'
assert_contains "$OUTPUT" 'Update specs/changes/001-book.md'
assert_eq '' "$(git status --porcelain)"
plan="${OUTPUT##* }"

it 'ambiguity, stale inputs, invalid links and competing files stop before any writes'
for heading in 'Unsorted notes' 'Direction'; do
    echo "## $heading" >> specs/SPEC.md
    run split --apply "$plan"
    assert_eq 1 "$STATUS"
    assert_contains "$OUTPUT" "$heading"
    git restore specs/SPEC.md
done
echo '# Occupied' > specs/product.md
run split --apply "$plan"
assert_contains "$OUTPUT" 'existing destination: specs/product.md'
assert_eq '# Occupied' "$(cat specs/product.md)"
rm specs/product.md
ln -s .git specs/parts
run split --apply "$plan"
assert_contains "$OUTPUT" 'existing destination: specs/parts'
rm specs/parts
echo 'specs/product/' > .git/info/exclude
run split
assert_contains "$OUTPUT" 'ignored destinations'
: > .git/info/exclude
printf '\nHidden choice\n=============\n' >> specs/SPEC.md
run split
assert_eq 1 "$STATUS" "$OUTPUT"
assert_contains "$OUTPUT" 'Setext'
git restore specs/SPEC.md
echo '[Missing](../SPEC.md#missing)' >> specs/changes/001-book.md
run split
assert_contains "$OUTPUT" 'unknown heading #missing'
git restore specs/changes/001-book.md
echo 'Still pending.' >> specs/SPEC.md
run split --apply "$plan"
assert_contains "$OUTPUT" 'plan changed'
run split
run split --apply "${OUTPUT##* }"
assert_contains "$OUTPUT" 'commit specs/SPEC.md'
git restore specs/SPEC.md
assert_eq '' "$(git status --porcelain)"

it 'a sparse checkout cannot hide an open change that links to the source'
git update-index --skip-worktree specs/changes/001-book.md || exit 1
rm specs/changes/001-book.md
run split --preview
assert_eq 1 "$STATUS" "$OUTPUT"
assert_contains "$OUTPUT" 'missing Markdown file: specs/changes/001-book.md'
run split --apply "$plan"
assert_eq 1 "$STATUS" "$OUTPUT"
assert_contains "$OUTPUT" 'missing Markdown file: specs/changes/001-book.md'
assert_file specs/SPEC.md
git update-index --no-skip-worktree specs/changes/001-book.md || exit 1
git restore specs/changes/001-book.md
assert_eq '' "$(git status --porcelain)"
if [ ! -f specs/SPEC.md ]; then finish; exit 1; fi

it 'one confirmed move preserves the same journey, decisions, design and open work'
run split --apply "$plan"
assert_eq 0 "$STATUS" "$OUTPUT"
if [ "$STATUS" != 0 ]; then finish; exit 1; fi
assert_eq absent "$([ -e specs/SPEC.md ] && echo present || echo absent)"
journey=product/journeys/j-01-reschedule.md
assert_contains "$(cat specs/product.md)" "[Proof]($journey#journeys)"
assert_contains "$(cat specs/changes/001-book.md)" "[the journey](../$journey#journeys)"
assert_contains "$(cat "specs/$journey")" 'J-01 Reschedule** (validated)'
assert_contains "$(cat "specs/$journey")" '[Design](../../design.md)'
assert_contains "$(cat specs/product/requirements.md)" 'Supporting evidence 270.'
assert_contains "$(cat specs/architecture.md)" 'How long should a held slot last?'
assert_contains "$(cat specs/architecture/decisions.md)" '[Requirement](../product/requirements.md#requirements-and-qualities)'
assert_contains "$(cat README.md)" 'specs/architecture/decisions.md#d-01-confirm-first'
assert_eq '' "$(git diff -- specs/design.md)"
run doctor
assert_eq 0 "$STATUS" "$OUTPUT"
run bash .prdkit/scripts/bash/status.sh --local-only --checkout-only
assert_eq 0 "$STATUS" "$OUTPUT"
assert_contains "$OUTPUT" 'Check availability.'
assert_contains "$OUTPUT" "($journey#journeys)"
git add -A
run split --apply "$plan"
assert_eq 0 "$STATUS"
assert_contains "$OUTPUT" 'Already split'
assert_eq '' "$(git diff --name-only)"
it 'restoring the checkpoint recovers the small form with all original links'
git restore --source=HEAD --staged --worktree -- specs README.md
assert_eq '' "$(git status --porcelain)"
assert_file specs/SPEC.md

it 'a shared reference cannot silently lose its target across pages'
printf '\n[research]: https://example.com/proof\n' >> specs/SPEC.md
sed '/^## Problem and users/a\
See [research].
' specs/SPEC.md > .git/edit && mv .git/edit specs/SPEC.md
save 'shared reference'
run split
run split --apply "${OUTPUT##* }"
assert_eq 1 "$STATUS" "$OUTPUT"
assert_contains "$OUTPUT" 'link coverage changed'
assert_eq '' "$(git status --porcelain)"

it 'several journeys keep distinct anchors and project-owned titles'
git show HEAD~1:specs/SPEC.md | sed '/^## Requirements/i\
- **J-02 Cancel** (hypothesis): Release a booking.\
### Cancellation proof\
The original slot is free.
' > specs/SPEC.md
printf '\n[Second journey](specs/SPEC.md#cancellation-proof)\n' >> README.md
printf '# <Product> — service overview\n' > .prdkit/templates/architecture-template.md
save 'multiple journeys'
run split
assert_eq 0 "$STATUS" "$OUTPUT"
run split --apply "${OUTPUT##* }"
assert_eq 0 "$STATUS" "$OUTPUT"
assert_contains "$(cat specs/architecture.md)" '# Booking — service overview'
assert_contains "$(cat README.md)" 'specs/product/journeys/j-02-cancel.md#cancellation-proof'
journeys=$(awk '/^## / {show=($0=="## Journeys")} show' specs/product.md)
assert_contains "$journeys" 'product/journeys/j-02-cancel.md'
assert_contains "$journeys" 'product/journeys/j-01-reschedule.md'
assert_contains "$(cat specs/changes/001-book.md)" '../product.md#journeys'
finish
