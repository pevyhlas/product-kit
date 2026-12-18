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
| A1 | P3.B-03, P5.I-01 | `tests/test_owner_scope.sh`: two deliveries, same-path deviation, refusal controls | 1 | PASS |
| A2 | P6.I-01 | Local structural JSON and delegated gate regressions | 1 | PASS |

58a2a96, Linux Bash 5.2 / Python 3.12, offline: scope 45 assertions,
`test_pr_review_decision.sh` 356, `test_review_path_policy.sh` 120,
`test_check_review.sh` 644 and `test_decision_delivery.sh` matrix passed.
Strict doctor passed. Initial structural check refused T2 (`link-required` for
part edits). At aca8de2 strict doctor and `dev check-review --json 017-owner-scope`
passed: T3, structural only, owner reserved. No live host or owner trial.

## State

**Step**: review
**Waiting on**: independent design review and owner
**Next**: Review the proof and brief against #446, including the GitHub query contract.
017-owner-scope, LOCAL_ONLY by request; no holds, PR or publish authority.
