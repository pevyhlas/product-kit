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
| A1 | P3.B-03, P5.I-01 | `tests/test_owner_scope.sh`: two deliveries, same-path deviation, refusal controls | 2 | PASS |
| A2 | P6.I-01 | Local structural JSON and delegated gate regressions | 2 | PASS |
| A3 | R-05 | Trusted 4f78073 installation probe | 1 | PASS |

Initial T2 refusal corrected to T3 at aca8de2. Independent review of 00f50d4
found missing legacy advice (High), contradictory reports, missed dismissals,
early attestations, peer renames and misleading unresolved tiers (Medium),
and an incompatible installation path (Low). No live host or owner trial.

37fe370, offline Linux: eight suites passed (2,230 assertions), ShellCheck
0.11.0, strict doctor and structural T3 check passed. One preview mismatch
before timeout passed alone and on rerun. Original 4f78073 verified the install
(consumer 925f27e); the launcher preserved native pass and verified delegation
while reporting unproven scope. See package evidence `correction-1.md`.

## State

**Step**: review
**Waiting on**: independent design review and owner
**Next**: Independently recheck the seven corrections against #446.
First fix round after review failure; two further rounds available.
017-owner-scope, LOCAL_ONLY by request; no holds, PR or publish authority.
