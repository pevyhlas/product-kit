# Change: Recheck the sealed review request at session launch (#470)

**Opened**: 2026-12-27

**Parts**: P5

**Journeys**: J-06

**Tags**: review

**Tier**: T3

**Parent**: none

## Intent

Let a coordinator recheck the prepared checkout and assignment after a pause
without relying on a remembered conversation or a particular provider.

## Spec edits

| Level | ID | Edit | Note |
|-------|----|------|------|
| L2 | P5.B-03 | Recheck launch inputs | No approval or session permission |

## Bounds

- C-01, C-02, Q-02: hold. Optional GitHub checks; preserve local review.
- C-03: holds. Recheck the original binding and independent worker history.
- Q-01, Q-03: hold. Return the assignment and revision in a small receipt.
- Others in scope: hold.

## Approach

Reuse setup and delivery checks. Compare the prepared directory with the
registered detached worktrees and verify content and permissions. Leave all
provider integrations optional. The coordinator maintains the access boundary.

## Tasks

## Checks

Repeat the check, then vary worker, worktree, head, modes and contents.
The installed fixture uses simulated host responses and local Git.

## Acceptance

| Item | Proves | Check | Attempts | Result |
|------|--------|-------|----------|--------|
| A1 | P5.B-03 | Dispatch, launch and handoff | 1 | PASS |

Linux candidate based on 4a964bb: `tests/test_review_lenses.sh` passed 391
assertions including repeated checks and rejection of an unchecked index
entry. No hosted review or live provider session was used.

## State

**Step**: review
**Waiting on**: independent review and branch publication
**Next**: Verify the committed candidate and supply evidence for #470.
