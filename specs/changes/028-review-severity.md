# Change: Explain trusted severity rules before independent review (#468)

**Opened**: 2026-12-27

**Parts**: P5, P3

**Journeys**: J-06

**Tags**: review

**Tier**: T3

**Parent**: none

## Intent

Coordinators need to catch a reviewer assignment that assumes a different
blocking threshold before sending work. Reviewers need the same rule as lint.

## Spec edits

| Level | ID | Edit | Note |
|-------|----|------|------|
| L2 | P5.B-03 | Compare optional rigor expectations and name blocking severities | Trusted policy decides |

## Bounds

- C-01, C-02, Q-02: hold. Use the existing optional GitHub adapter and offline lint.
- C-03: holds. An assignment cannot lower rigor or grant approval.
- Q-01, Q-03: hold. One brief line gives the threshold and lint flags.
- Others in scope: hold.

## Approach

Use the trusted preview's Rigor. Check an optional assertion per lens before
package allocation. Keep prose reconciliation with the coordinator. Report
lint, live checks and owner authority retain their existing roles.

## Tasks

## Checks

Exercise both rigor settings, all severities, conflicting and malformed
expectations and the trusted constitution. Preserve assignments without hints.

## Acceptance

| Item | Proves | Check | Attempts | Result |
|------|--------|-------|----------|--------|
| A1 | P5.B-03 | Dispatch and trusted assignment checks | 1 | PASS |
| A2 | P3.I-01 | Report lint and structural checks | 1 | PASS |

Linux candidate based on 4a964bb: `tests/test_review_lenses.sh` passed 391
assertions, `tests/test_review_report.sh` 335 and `tests/test_check_review.sh`
644. Host inputs were simulated. No live approval was requested.

## State

**Step**: review
**Waiting on**: independent review and branch publication
**Next**: Verify the committed candidate and supply evidence for #468.
