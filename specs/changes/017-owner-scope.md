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

## Checks

R-02, R-11, R-12: inspect the owner tradeoff, same-path deviation and unchanged gate.

## Acceptance

| Item | Proves | Check | Attempts | Result |
|------|--------|-------|----------|--------|
| A1 | P3.B-03, P5.I-01 | Two deliveries, same-path deviation and launcher refusal diagnostics | 3 | PASS |
| A2 | P6.I-01 | Structural JSON, policy resolution and delegated gate regressions | 3 | PASS |
| A3 | R-05 | Trusted 4f78073 installation probe | 1 | PASS |

Offline Linux: installation verified at 857f8b8 (round 3). At f519172,
2,656 assertions and structural T3 passed, including refusal and invalid
policy controls. See round 4 evidence `correction-2.md`.

## State

**Step**: review
**Waiting on**: independent design review, coordinator verification and owner
**Next**: Recheck both fixes and the full range; refresh the probe and suite.
Review fixes 2/3; A1/A2 each 3/3, further attempts need owner direction.
017-owner-scope, LOCAL_ONLY by request; no holds, PR or publish authority.
