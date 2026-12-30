# Change: Guide a growing project from one spec to linked files without losing intent or open work (#488)

**Opened**: 2026-12-29

**Parts**: P1, P2, P6

**Journeys**: J-01, J-02, J-04

**Tags**:

**Tier**: T3

**Parent**: none

## Intent

Maintainers outgrowing one file need to follow the same Direction and resume open
changes after moving the promises to linked pages. Keep the small form viable.

## Spec edits

| Level | ID | Edit | Note |
|-------|----|------|------|
| L2 | P1.B-04 | Add | Preview and verify a split under the existing R-01 and R-03 contracts. |

## Bounds

- C-01, C-02: holds: local project templates, Git and optional offline helper only.
- C-03: holds: explicit confirmation in a change; ordinary approvals remain.
- N-01, N-02, N-03: holds: move existing text; infer no new intent or delivery state.
- Q-01, Q-03: holds: linked summaries, preserved IDs and open-change links.
- Q-02: holds: native installed fixture with the shared readers.

<!-- For delegated delivery, see Delivery paths, Stays owner and Escalate if in workflows/review.md#approval-and-delegated-delivery. -->

## Approach

Use the existing product operation and Doctor budget hint. Map the single-file
template by heading and definition; compare the inventory and links before
retiring the original. Require a Git checkpoint for recovery. Keep independent
design review and the final owner gate for the new part contract.

## Tasks

## Checks

Installed split and spec-only fixtures: 93 and 55 assertions. Workflow contracts: 158.
Review correction 1: the first design review found misplaced groups, missed
links and incomplete cancellation recovery. Confirm refusals before writing,
placement of open questions, rollback on SIGTERM and clean generated pages.
Preserve the failed checks, resolutions and final validation with PR #489.

## Acceptance

| Item | Proves | Check | Attempts | Result |
|------|--------|-------|----------|--------|
| A1 | P1.B-04 | test_split_spec.sh: Direction, open work, sparse checkout, Doctor and repeat | 3 | PASS |
| A2 | P1.B-04 | test_split_spec.sh: small project, ambiguity, conflict and rollback | 2 | PASS |

## State

**Step**: review
**Waiting on**: nothing
**Next**: Verify the final revision in CI and obtain independent design and owner approval.
