# Change: Show which acceptance evidence needs a rerun on a candidate revision (#494)

**Opened**: 2026-12-31

**Parts**: P6 P3

**Journeys**: J-06

**Tags**:

**Tier**: T3

**Parent**: none

## Intent

After an edit the maintainer needs to see which checks still describe the
candidate and which results, including human observations, remain outstanding.

## Spec edits

| Level | ID | Edit | Note |
|-------|----|------|------|
| L2 | P6.B-05 | Add | Explain changes to the inputs behind an observation. |

## Bounds

- C-01: holds: keep run metadata local and use synthetic fixtures.
- C-02: holds: read committed inputs offline; no service or new runtime.
- C-03: holds: preserve the exact-revision check and all approval rules.
- Q-03: holds: keep failed, inconclusive and missing results in one view.
- Others in scope: hold.

## Approach

Read the pinned acceptance table. Compare optional project observations
with declared inputs and the candidate check context. Keep the outcome
independent of input changes. Do not select a winning run.

## Tasks

- [ ] T001 Show affected checks and preserve unresolved observations; installed evidence trials

## Checks

P6.B-05 supports J-06, R-04 and R-11. No new quality or invariant.

## Acceptance

| Item | Proves | Check | Attempts | Result |
|------|--------|-------|----------|--------|
| A1 | P6.B-05 | Synthetic Git revisions, input changes and missing evidence | 0 | NOT_RUN |
| A2 | R-11 | Mixed outcomes, local-only operation and fresh-reader comparison | 0 | NOT_RUN |

## State

**Step**: build
**Waiting on**: nothing
**Next**: Exercise an installed comparison on synthetic histories.

042-evidence-freshness. Approved #494 design within the plan, subject to
independent design review and green CI. No release or consumer action.
