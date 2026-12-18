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
| A1 | P2.B-03, P5.B-02 | tests/test_pr_state.sh: explicit PR, stale, unavailable and offline | 0 | PASS |
| A2 | P3.B-02 | tests/test_facts.sh: offline bound export and bad pair refusal | 0 | PASS |

41aee9eff451b95e3bde45bf7df89e67304e0759, Linux, Git 2.43.0, Python 3.12.3,
fixture host only: `bash tests/test_pr_state.sh` (110 assertions) and
`bash tests/test_facts.sh` (695) exited 0. The latter supersedes a run
interrupted during test edits. No live GitHub or native macOS observation.

## State

**Step**: review
**Waiting on**: independent design and owner review
**Next**: Review the full range against main, including offline behavior and evidence binding.

016-delivery-facts, LOCAL_ONLY. Authorized for local implementation, targeted
fixtures and commit only. No PR. Structural check at 41aee9e required T3
for part edits without delegated delivery; raised from T2 (one correction).
