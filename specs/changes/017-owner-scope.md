# Change: Distinguish technical review tier from outstanding owner choices with advisory decision proof (#446)

**Opened**: 2026-12-18

**Parts**: P3, P5, P6

**Journeys**: J-02, J-06

**Tags**:

**Tier**: T3

**Parent**: none

## Intent

Help owners see which effects they already chose and which need a decision.
Owner via session handoff, 2026-12-18: “intent aligned approvals with decisions that it would change this, this and this and this and those then don't require extra approvals”.
Pilot advice only; current approval rules govern every PR.

## Spec edits

| Level | ID | Edit | Note |
|-------|----|------|------|
| L2 | P3.B-03 | Separate fit from risk | Independent judgment on each implementation |
| L2 | P5.I-01 | Trace an earlier decision | Live review, target and task evidence |

## Bounds

- C-02: holds: optional host reads only; offline structure cannot prove approval.
- C-03: holds: trusted policy and host identities, no new authority or carry.
- Q-01, Q-03: hold: short brief links contracts; derive tasks from Git.
- Others in scope: hold.

## Approach

At 4f78073 the target record suffices for structural delegation. Reuse that proof,
then verify the original owner review and each independent fit on request (D-03, D-04).

## Tasks

- [ ] T001 Report unknown obligations when a linked spec cannot be verified; A2.

## Checks

R-02, R-11, R-12: inspect the owner tradeoff, same-path deviation and unchanged gate.

## Acceptance

| Item | Proves | Check | Attempts | Result |
|------|--------|-------|----------|--------|
| A1 | P3.B-03, P5.I-01 | Two deliveries, same-path deviation and launcher refusal diagnostics | 3 | PASS |
| A2 | P6.I-01 | Structural JSON, policy resolution and delegated gate regressions | 3 | FAIL |
| A3 | R-05 | Trusted 4f78073 installation probe | 1 | PASS |

Offline Linux: installation verified at 857f8b8 (round 3). At f519172,
2,656 assertions and structural T3 passed, including refusal and invalid
policy controls. See round 4 evidence `correction-2.md`.

## Alternatives

Independent review of `0e599d3` found a missing case: if a linked spec is
unavailable, the gate refuses but the summary can show T1 where T3 would apply.
Show unknown requirements until the linked spec is verified. Preserve the refusal
and diagnostics.
Alternatively keep GitHub required reviews and the existing gate, or defer the
summary and use the owner brief alone. Neither alternative proves prior coverage.

Owner, conversation reply to IN-02d8586ebb50 r1, 2026-12-18:
“yeah authorizing additional corrective attempts - 3”. A2 limit raised from 3 to 6.

## State

**Step**: Check the linked-spec correction (T001).
**Waiting on**: none
**Next**: Verify known and unresolved obligations, then request independent review.
Review fixes 3/3; A1 3/3, A2 3/6, A3 1/3. Linked-spec baseline: two false T1 summaries.
017-owner-scope, LOCAL_ONLY, no PR or holds.
