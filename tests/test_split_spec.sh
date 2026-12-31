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
Check [one-second confirmation](../SPEC.md#requirements-and-qualities).
Respect [excluded sales](../SPEC.md#constraints-and-non-goals).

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
awk '/^- \*\*Q-01/ {for(i=1;i<=270;i++) print "  Supporting evidence " i "."} {print}' specs/SPEC.md > .git/grown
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
assert_contains "$OUTPUT" 'specs/product/requirements.md#requirements-and-qualities -> qualities.md'
assert_contains "$OUTPUT" 'specs/product/constraints.md#constraints-and-non-goals -> non-goals.md'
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

it 'unsupported groupings and references require a decision before migration'
refuse_preview() {
    local before
    before=$(git diff -- specs)
    run split --preview
    assert_eq 1 "$STATUS" "$1"
    assert_contains "$OUTPUT" "$1" "$1"
    assert_not_contains "$OUTPUT" 'use --apply'
    run split --apply "$plan"
    assert_eq 1 "$STATUS" "$1"
    assert_contains "$OUTPUT" "$1" "$1"
    assert_file specs/SPEC.md
    assert_eq "$before" "$(git diff -- specs)"
    git restore specs/SPEC.md README.md specs/changes/001-book.md
}
sed '/^## Requirements and qualities/a\
### Staffed line
/^## Constraints and non-goals/i\
### After hours\
- **R-02 Callback** (validated): Return calls the next morning.
' specs/SPEC.md > .git/edit && mv .git/edit specs/SPEC.md
echo '[Policy](specs/SPEC.md#after-hours)' > README.md
refuse_preview 'grouped Requirements and qualities'
echo '[Journey](specs/%53PEC.md#journeys)' > README.md
refuse_preview 'encoded path'
sed '/^## Journeys/a\
[![Calendar](calendar.svg)](design.md)
' specs/SPEC.md > .git/edit && mv .git/edit specs/SPEC.md
refuse_preview 'image'
sed 's/^## P1 Calendar/### P1 Calendar/' specs/SPEC.md > .git/edit && mv .git/edit specs/SPEC.md
refuse_preview 'use ## P1 Calendar'
sed 's/^## P1 Calendar/### Promises/' specs/SPEC.md > .git/edit && mv .git/edit specs/SPEC.md
refuse_preview 'P1.B-01 belongs'
it 'free-standing conditions must not be assigned to just one kind of promise'
sed '/^## Requirements and qualities/a\
The following guarantees apply only to reservations made in advance.
' specs/SPEC.md > .git/edit && mv .git/edit specs/SPEC.md
refuse_preview 'shared text in Requirements and qualities'
sed '/^- \*\*C-01/a\
\
Only for guest bookings.
' specs/SPEC.md > .git/edit && mv .git/edit specs/SPEC.md
refuse_preview 'shared text in Constraints and non-goals'

it 'an audience heading or eligibility rule cannot silently follow the previous journey'
sed 's/#journeys/#hosts/
/^## Journeys/a\
### Guests\
Guests can change their own time.
/^## Requirements/i\
### Hosts\
Only account owners can use this journey.\
- **J-02 Cancel** (hypothesis): Release a booking.
' specs/SPEC.md > .git/audiences
cp .git/audiences specs/SPEC.md
echo '[Who may cancel?](../SPEC.md#hosts)' >> specs/changes/001-book.md
refuse_preview 'grouped Journeys'
sed '/^### Guests$/d; /^Guests can/d; /^### Hosts$/d; s/#hosts/#journeys/' .git/audiences > specs/SPEC.md
refuse_preview 'shared text in Journeys'
sed 's/### Guests/### J-02 Guests/; s/### Hosts/### J-01 Hosts/' .git/audiences > specs/SPEC.md
refuse_preview 'does not match'
assert_eq '' "$(git status --porcelain)"

it 'preview and apply reject anchors duplicated by generated headings'
sed 's/#hosts/#cancel/; s/### Guests/### J-01 Guests/; s/### Hosts/### J-02 Hosts/
/^- \*\*J-02/a\
#### Cancel\
Only after confirmation.
' .git/audiences > specs/SPEC.md
echo '[When?](../SPEC.md#cancel)' >> specs/changes/001-book.md
refuse_preview 'ambiguous specs/product/journeys/j-02-cancel.md#cancel'
sed '/^## Problem and users/a\
### Linked pages
' specs/SPEC.md > .git/edit && mv .git/edit specs/SPEC.md
refuse_preview 'ambiguous specs/product.md#linked-pages'
assert_eq '' "$(git status --porcelain)"

it 'a rendered template title cannot take the anchor of a linked rule'
template=.prdkit/templates/architecture-template.md
cp "$template" .git/architecture-original
for title in '&#83;upport' '&#x53;upport' '<em>Support</em>' '[Support](design.md)' 'S<!-- note -->upport'; do
    printf '# <Product> %s\n' "$title" > "$template"
    sed '/^## P1 Calendar/i\
\
### Booking Support\
Only account owners are eligible.
' specs/SPEC.md > .git/edit && mv .git/edit specs/SPEC.md
    echo '[Eligibility](../SPEC.md#booking-support)' >> specs/changes/001-book.md
    refuse_preview 'specs/architecture.md:1: use a plain heading'
done
cp .git/architecture-original "$template"
it 'the same guard covers source headings and titles generated from journey bullets'
printf '\n### Booking &#83;upport\n' >> specs/SPEC.md
refuse_preview 'use a plain heading'
sed 's/J-01 Reschedule/J-01 Re\&amp;schedule/' specs/SPEC.md > .git/edit && mv .git/edit specs/SPEC.md
refuse_preview 'use a plain heading'
printf '\n- ### Booking Support\n' >> specs/SPEC.md
refuse_preview 'use a plain heading'
assert_eq '' "$(git status --porcelain)"

it 'cancelling while retiring the source restores the entire checkpoint'
mkdir .git/cancel
cat > .git/cancel/python3 <<'SH'
#!/usr/bin/env bash
exec "$INTERPRETER" -IB -X utf8 -c '
import os, signal, sys
from pathlib import Path
sys.argv = sys.argv[sys.argv.index("-"):]
def cancel(event, args):
    if event == "os.remove" and args[0] == "specs/SPEC.md":
        assert Path("specs/product.md").exists()
        assert "product/journeys/" in Path("specs/changes/001-book.md").read_text()
        os.kill(os.getpid(), signal.SIGTERM)
sys.addaudithook(cancel)
exec(compile(sys.stdin.read(), "split-spec", "exec"))
' "$@"
SH
chmod +x .git/cancel/python3
INTERPRETER="$(command -v python3)" PATH="$PWD/.git/cancel:$PATH" run split --apply "$plan"
assert_eq 1 "$STATUS" "$OUTPUT"
assert_contains "$OUTPUT" 'split cancelled'
assert_eq '' "$(git status --porcelain)"
assert_eq '' "$(find specs -mindepth 1 -type d ! -name changes -print)"
if [ -e specs/product.md ]; then finish; exit 1; fi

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
assert_eq '## Left open' "$(grep '^## ' specs/architecture.md | tail -1)"
assert_contains "$(cat specs/architecture/decisions.md)" '[Requirement](../product/requirements.md#requirements-and-qualities)'
it 'an open change can reach both halves of each combined section from the old heading'
assert_contains "$(cat specs/changes/001-book.md)" '[one-second confirmation](../product/requirements.md#requirements-and-qualities)'
assert_contains "$(cat specs/changes/001-book.md)" '[excluded sales](../product/constraints.md#constraints-and-non-goals)'
requirements=$(awk '/^## / {show=($0=="## Requirements and qualities")} show' specs/product/requirements.md)
constraints=$(awk '/^## / {show=($0=="## Constraints and non-goals")} show' specs/product/constraints.md)
assert_contains "$requirements" 'R-01 Keep booking'
assert_contains "$requirements" '[Qualities](qualities.md)'
assert_contains "$(cat specs/product/qualities.md)" 'Q-01 Fast** (validated): Confirm in a second.'
assert_contains "$constraints" 'C-01 Private'
assert_contains "$constraints" '[Non-goals](non-goals.md)'
assert_contains "$(cat specs/product/non-goals.md)" 'N-01 Sell tickets'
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

it 'preview and apply both catch shared references before offering a migration'
printf '\n[research]: https://example.com/proof\n' >> specs/SPEC.md
sed '/^## Direction/a\
See [research].
' specs/SPEC.md > .git/edit && mv .git/edit specs/SPEC.md
save 'shared reference'
refuse_preview 'link coverage changed'
sed 's/See \[research\]\./See [the study][research]./' specs/SPEC.md > .git/edit && mv .git/edit specs/SPEC.md
refuse_preview 'link coverage changed'
assert_eq '' "$(git status --porcelain)"

it 'flat journeys and references on the same page still preview without writes'
git show HEAD~1:specs/SPEC.md | sed '/^## Journeys/,/^## Requirements/c\
## Journeys\
- **J-01 Reschedule** (validated): Compare times while booked.\
  Keep the original on conflict.\
- **J-02 Cancel** (hypothesis): Release a booking.\
## Requirements and qualities
' > specs/SPEC.md
printf '\nSee [research].\n\n[research]: https://example.com/proof\n' >> specs/SPEC.md
run split --preview
assert_eq 0 "$STATUS" "$OUTPUT"
assert_contains "$OUTPUT" 'J-02 -> specs/product/journeys/j-02-cancel.md'
assert_contains "$OUTPUT" 'use --apply'
assert_file specs/SPEC.md

it 'several journeys keep distinct anchors and project-owned titles'
sed 's/#hosts/#j-02-hosts/; s/### Guests/### J-01 Guests/; s/### Hosts/### J-02 Hosts/
/^- \*\*J-02/a\
#### Cancellation proof\
The original slot is free.\

' .git/audiences > specs/SPEC.md
echo '[Who may cancel?](../SPEC.md#j-02-hosts)' >> specs/changes/001-book.md
printf '\n[Second journey](specs/SPEC.md#cancellation-proof)\n' >> README.md
printf '# <Product> — service overview\n' > .prdkit/templates/architecture-template.md
save 'multiple journeys'
run split
assert_eq 0 "$STATUS" "$OUTPUT"
assert_contains "$OUTPUT" 'J-02 Hosts -> specs/product/journeys/j-02-cancel.md'
assert_contains "$OUTPUT" '../product/journeys/j-02-cancel.md#j-02-hosts'
run split --apply "${OUTPUT##* }"
assert_eq 0 "$STATUS" "$OUTPUT"
assert_contains "$(cat specs/architecture.md)" '# Booking — service overview'
assert_contains "$(cat README.md)" 'specs/product/journeys/j-02-cancel.md#cancellation-proof'
journeys=$(awk '/^## / {show=($0=="## Journeys")} show' specs/product.md)
assert_contains "$journeys" 'product/journeys/j-02-cancel.md'
assert_contains "$journeys" 'product/journeys/j-01-reschedule.md'
assert_contains "$(cat specs/changes/001-book.md)" '../product.md#journeys'
cancel=product/journeys/j-02-cancel.md
assert_contains "$(cat specs/product.md)" "[Proof]($cancel#j-02-hosts)"
assert_contains "$(cat specs/changes/001-book.md)" "[Who may cancel?](../$cancel#j-02-hosts)"
assert_contains "$(cat "specs/$cancel")" 'Only account owners can use this journey.'
assert_contains "$(cat "specs/$cancel")" 'J-02 Cancel** (hypothesis)'
assert_not_contains "$(cat "specs/$journey")" 'Only account owners'
assert_contains "$(cat "specs/$journey")" 'Guests can change their own time.'
run doctor
assert_eq 0 "$STATUS" "$OUTPUT"
git add -A
run git diff --cached --check
assert_eq 0 "$STATUS" "$OUTPUT"
finish
