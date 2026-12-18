# Change: Show optional live delivery facts and evidence provenance without mirroring GitHub state (#446)

**Opened**: 2026-12-18

**Parts**: P2, P3, P5

**Journeys**: J-02, J-03, J-06

**Tags**:

**Tier**: T3

**Parent**: none

## Intent

Resume from the original evidence without maintaining a second account of delivery.
Owner via #446 maker handoff, 2026-12-18: “ideally we don't duplicate anything”.

## Spec edits

| Level | ID | Edit | Note |
|-------|----|------|------|
| L2 | P2.B-03, P5.B-02 | change | Optional explicit PR alongside local obligations |
| L2 | P3.B-02 | change | Export locators from checked facts |

## Bounds

- C-01, C-02: holds: generic fixtures; local lookup and pair export need no host.
- C-03, N-02, N-03: holds: no ledger, approval, delivery or value inference.
- Q-01, Q-02, Q-03: holds: short handoff, existing portable readers, gaps visible.
- Others in scope: hold.

## Approach

At 4f78073 use D-01, D-03 and D-04: project the existing PR snapshot and
checked facts pair on demand rather than adding a cache, record fields or gate.

## Tasks

- [ ] T001 Distinguish PR observations from local work; no dependency; A1
- [ ] T002 Export compact bound locators; no dependency; A2

## Checks

Keep R-03, R-04 and R-12 separate: lookup identifies work, evidence identifies
its subject, and policy still decides which gates apply.

## Acceptance

| Item | Proves | Check | Attempts | Result |
|------|--------|-------|----------|--------|
| A1 | P2.B-03, P5.B-02 | tests/test_pr_state.sh: draft, stale, workflows, unavailable and offline | 2 | PASS |
| A2 | P3.B-02 | tests/test_facts.sh: offline export, contradictory result even with matching digest | 1 | PASS |

Linux, Git 2.43.0, Python 3.12.3, fixture host only. Baseline 41aee9e
passed 110 PR and 695 facts assertions but missed both round-one cases.
At c60f0eb14a5f704d27d259b96507497479ec57c5 `bash tests/test_pr_state.sh`
(112 assertions), `bash tests/test_facts.sh` (714) and ShellCheck 0.11.0
on the changed shell files exited 0.

At 7a2f62c852a7010c4e95e16a2f180d81d0bf0cfc, `bash tests/test_pr_state.sh`
(141 assertions), `bash tests/test_status.sh` (367), `bash tests/test_gh_stub.sh`
(17) and ShellCheck 0.11.0 exited 0. Fixture evidence only; hosted replay
belongs to the coordinator. No native macOS observation.

## State

**Step**: review
**Waiting on**: independent review and coordinator replay
**Next**: Confirm partial observations against live rules; review the delta since cb0e0f7 and the full range.

Independent round 1 at a221e4b found two Medium blockers. Fix round 1 of 3:
A1 accepts DRAFT; A2 checks and derives the diff result from the exit status.
One corrective attempt per blocker. Independent round 2 passed at cb0e0f7.
New A1 baseline at that revision: coordinator replay on two merged PRs
reported unsupported `workflows`, losing otherwise available PR and review facts.
One further A1 correction: only the delivery view can retain stable evidence
with unknown required checks. Ordinary snapshots and waiting still refuse.

016-delivery-facts, LOCAL_ONLY. Authorized for local implementation, targeted
fixtures and commit only. No PR. Structural check at 41aee9e required T3
for part edits without delegated delivery; raised from T2 (one correction).
