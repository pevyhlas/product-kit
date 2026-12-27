# Change: Locate journey promises for affected parts during review (#469)

**Opened**: 2026-12-27

**Parts**: P3

**Journeys**: J-02, J-06

**Tags**: navigation

**Tier**: T3

**Parent**: none

## Intent

Show a reviewer where a part's changed behavior can affect an unchanged
caller through a shared customer journey.

## Spec edits

| Level | ID | Edit | Note |
|-------|----|------|------|
| L2 | P3.B-02 | Follow explicit links from parts to journeys | Preserve wider context |

## Bounds

- C-01, C-02, Q-02: hold. Use local captured parts and canonical IDs.
- C-03: holds. Navigation cannot change authority or required review.
- Q-01, Q-03: hold. Show one hop in the existing bounded starting view.
- Others in scope: hold.

## Approach

Follow journey IDs from relevant part files and architecture table rows.
Retain both revisions, mark related parts separately from owners and expose
unresolved citations. Avoid transitive expansion through unrelated journeys.

## Tasks

## Checks

Exercise changed and unchanged parts, a renamed journey, missing links,
corrective reads, overlapping owners and similarly numbered parts.

## Acceptance

| Item | Proves | Check | Attempts | Result |
|------|--------|-------|----------|--------|
| A1 | P3.B-02 | Package entries and overflow inventory | 1 | PASS |

Linux candidate based on 4a964bb: `tests/test_review_package.sh` passed 194
assertions. Reader effort and independent judgment remain unmeasured.

## State

**Step**: review
**Waiting on**: independent review and branch publication
**Next**: Verify the committed candidate and supply evidence for #469.
