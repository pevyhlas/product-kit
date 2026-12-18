# Change: Preview trusted operation-specific reading alongside full policy review (#446)

**Opened**: 2026-12-18

**Parts**: P3, P4, P7

**Journeys**: J-06, J-04

**Tier**: T2

**Parent**: none

## Intent

Owner direction (2026-12-18, #446 step 2 handoff): reduce mandatory reading,
especially for reviews. First compare a proposed reading order with full review.
Shorter mandatory reading needs a separate policy decision.

## Spec edits

| Level | ID | Edit | Note |
|-------|----|------|------|
| L2 | P3.B-02 | Change | Explain a whole-file comparison while preserving full obligations. |

## Bounds

- C-01, C-02, Q-02: hold; project-owned pins, local Git and optional Python.
- C-03: holds; trusted policy only, no approval or gate changes.
- Q-01, Q-03: hold; one optional package view with reasons and source pointers.
- N-01, N-02, N-03: hold; fixtures define mechanics, independent readers judge misses and value.

## Approach

At 4f78073 use the existing binding list and focused package rather than
working-tree keywords. Combine trusted path effects with the coordinator's
assessment of indirect effects and all assigned concerns. Default to full.

## Tasks

- [ ] T001 Compare full and suggested policy reads on initial and follow-up reviews; A1, A2

## Checks

P7.I-01, P3.I-01, P3.I-02 and P6.B-01 hold: same pins, tier routing,
independent verdicts and gate behavior. Check focused packages, adoption and dispatch.

## Acceptance

| Item | Proves | Check | Attempts | Result |
|------|--------|-------|----------|--------|
| A1 | P3.B-02 | Compare reasons, bytes, full sources and a planted blocker across changed triggers | 0 | NOT_RUN |
| A2 | P4.B-01 | Reject drift; use full policy for proposals and uncertain coverage | 0 | NOT_RUN |

## State

**Step**: implementation
**Waiting on**: nothing
**Next**: Exercise the comparison before independent review.

LOCAL_ONLY on 015-policy-reading; user authorized implementation and local commits only.
No holds or PR. Initial strict doctor found the unfilled change scaffold.
