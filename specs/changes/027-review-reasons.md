# Change: Explain where to start each corrective review (#467)

**Opened**: 2026-12-27

**Parts**: P3, P5

**Journeys**: J-06

**Tags**: review

**Tier**: T3

**Parent**: none

## Intent

Reviewers should be able to tell why a correction needs the full patch and
which evidence the coordinator should check before asking for another review.

## Spec edits

| Level | ID | Edit | Note |
|-------|----|------|------|
| L2 | P3.B-01 | Explain the starting point for each lens | Keep the prior verdict visible |

## Bounds

- C-01, C-02, Q-02: hold. Use package inputs and the existing offline helper.
- C-03: holds. The trusted scope controls confirmation and approval.
- Q-01, Q-03: hold. Put a short reason inside each bounded view.
- Others in scope: hold.

## Approach

Distinguish a missing comparison, incomplete context and report problems.
Preserve the previous lens and range matching rules. Show one actionable reason
without copying arbitrary text from an invalid report.

## Tasks

## Checks

Run the package and installed dispatch fixtures. Retain the full patch,
resolution hunks and scope instructions for both matching PASS and FAIL.

## Acceptance

| Item | Proves | Check | Attempts | Result |
|------|--------|-------|----------|--------|
| A1 | P3.B-01 | Review package routes and evidence | 1 | PASS |
| A2 | P5.B-03 | Dispatch scope and sealed lens views | 1 | PASS |

Linux candidate based on 4a964bb: `tests/test_review_package.sh` passed 200
assertions and `tests/test_review_lenses.sh` passed 391. The latter uses a
local host fixture. Independent review and hosted checks are outstanding.

## State

**Step**: review
**Waiting on**: independent review and branch publication
**Next**: Verify the committed candidate and supply evidence for #467.
