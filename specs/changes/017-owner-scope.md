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

- [ ] T002 Withhold unresolved obligations on skipped decision checks; A2 and standalone parity.

## Checks

R-02, R-11, R-12: inspect the owner tradeoff, same-path deviation and unchanged gate.

## Acceptance

| Item | Proves | Check | Attempts | Result |
|------|--------|-------|----------|--------|
| A1 | P3.B-03, P5.I-01 | Two deliveries, same-path deviation and launcher refusal diagnostics | 3 | PASS |
| A2 | P6.I-01 | Structural JSON, policy resolution and delegated gate regressions | 4 | FAIL |
| A3 | R-05 | Trusted 4f78073 installation probe | 1 | PASS |

Offline Linux: 2,656 assertions at `f519172`. At `49e941c`, 1,938 assertions
including linked-spec controls, structural T3 and both trusted installs passed.
See `correction-2.md` and `correction-3.md` in the review evidence.

## Alternatives

Owner, conversation reply to IN-02d8586ebb50 r1, 2026-12-18:
“yeah authorizing additional corrective attempts - 3”. A2 limit raised from 3 to 6.
Owner, conversation selection for IN-b35407eb30ad r1, 2026-12-18:
“Align limits (Recommended)”. Allow up to two further A2 review fixes
(review limit 5, A2 limit 6) for skipped evaluations and parity.

At `6dafb58` independent review confirmed the linked-spec fix. An executable
record or log can still skip decision checks and suggest T1 instead of T3.
The gate refuses. Prefer reporting unknown until required checks complete;
verify all early returns and update standalone expectations. Alternatively
use GitHub required reviews and the existing gate, or defer the advisory and
use the brief alone. Neither alternative proves prior coverage.

## State

**Step**: Verify the skipped-check and parity correction (T002).
**Waiting on**: none
**Next**: Verify skipped and completed decision paths, then request independent review.
Review fixes 4/5; A1 3/3, A2 4/6, A3 1/3. Linked-spec fix 1; metadata baseline: three false T1 summaries.
017-owner-scope, LOCAL_ONLY, no PR or holds.
