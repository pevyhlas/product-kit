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

Reconciled on 1524284 after the release. Use the existing product operation and Doctor budget hint. Map the
single-file template by heading and definition; compare the inventory and links
before retiring the original. Require a Git checkpoint for recovery.
The initial T2 structural check required T3 for the new part contract without
a delegated decision. Keep independent design review and the final owner gate.

## Tasks

## Checks

Installed split and spec-only fixtures: 61 and 55 assertions. Workflow contracts: 158.
Initial test found lifecycle fields hidden below the moved heading; promote the
heading and compare stages in the staged copy. Correct the fixture's branch and
design sections. Use the existing workflow vocabulary. All targeted checks passed.
An installed trial showed a sparse checkout could hide a live reference. Five
regression assertions failed before the correction. Stop on missing Markdown
and put the journey links under their original heading for multiple journeys.
Full suite, ShellCheck, whitespace, source checks and review evidence follow in the PR.

## Acceptance

| Item | Proves | Check | Attempts | Result |
|------|--------|-------|----------|--------|
| A1 | P1.B-04 | test_split_spec.sh: Direction, open work, sparse checkout, Doctor and repeat | 2 | PASS |
| A2 | P1.B-04 | test_split_spec.sh: small project, ambiguity, conflict and rollback | 1 | PASS |

## State

**Step**: review
**Waiting on**: nothing
**Next**: Verify the final revision in CI and obtain independent design and owner approval.
