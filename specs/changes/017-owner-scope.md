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

- [ ] T003 Withhold stale review requirements when the evaluated range moves (A2).

## Checks

R-02, R-11, R-12: inspect the owner tradeoff, same-path deviation and unchanged gate.

## Acceptance

| Item | Proves | Check | Attempts | Result |
|------|--------|-------|----------|--------|
| A1 | P3.B-03, P5.I-01 | Two deliveries, same-path deviation and launcher refusal diagnostics | 3 | PASS |
| A2 | P6.I-01 | Structural JSON, policy resolution and delegated gate regressions | 5 | FAIL |
| A3 | R-05 | Trusted 4f78073 installation probe | 1 | PASS |

At `c674795`, 2,591 offline Linux assertions, structural T3 and both trusted
installs passed. See `correction-4.md` for the skipped checks and parity.

## Alternatives

Owner, conversation reply to IN-02d8586ebb50 r1, 2026-12-18:
“yeah authorizing additional corrective attempts - 3”. A2 limit raised from 3 to 6.
Owner, conversation selection for IN-b35407eb30ad r1, 2026-12-18:
“Align limits (Recommended)”. Allow up to two further A2 review fixes
(review limit 5, A2 limit 6) for skipped evaluations and parity.

At `6dafb58` an executable record or log could skip a decision check and
suggest T1 instead of T3. Report unknown when evaluation is incomplete.
Alternatively keep GitHub required reviews and the existing gate alone, or
use only the brief. Neither alternative proves prior coverage.

## State

**Step**: T003 · verify the final binding of the whole advisory.
**Waiting on**: none
**Next**: Check stable and moved targets before independent re-review.
Review fixes 5/5; A1 3/3, A2 5/6, A3 1/3. Linked-spec fix 1; metadata fix 1.
Late rebind baseline: stale T2 lenses during review and scope reads.
017-owner-scope, LOCAL_ONLY, no PR or holds.
