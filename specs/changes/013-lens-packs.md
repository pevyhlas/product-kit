# Change: Focus independent reviews on affected parts and follow-up changes (#444)

**Opened**: 2026-12-18

**Parts**: P3, P5

**Journeys**: J-06

**Tags**:

**Tier**: T3

**Parent**: none

## Intent

Fresh reviewers need a short route to affected promises, especially after a
small correction. Rebuilding the whole product context per lens delays feedback.

## Spec edits

| Level | ID | Edit | Note |
|-------|----|------|------|
| L2 | P3.B-01, P3.B-02 | Focus initial reads and repeat reviews | Retain complete evidence |
| L2 | P5.B-03 | Bind assigned views to the handoff | Check package integrity |

## Bounds

- C-01, C-02: committed local inputs, no service or external project data.
- C-03: prior reports and relevant excerpts cannot establish approval.
- Q-01, Q-03: cap the starting view and record expansion requests.
- Q-02: keep the standard Bash path; optional helper uses Python standard library.
- Others in scope: hold.

## Approach

Extend 6fe08fd's existing package, not the gate. Index both sides of the diff
once per round. Share mandatory sources, rank whole excerpts per lens, expose
omissions and retain fallback. Keep operator timing outside sealed evidence.

## Tasks

## Checks

T001–T003 delivered at `dd3fa33`. All 77 suites passed. Design re-review
confirmed fixes for nested decisions, prior-side deletions, split components
and mixed assignments. The gate still decides review requirements.

One synthetic follow-up supplied 44,130 bytes normally and 7,809 with focus.
Four models found the High conflict on both routes. Live latency and broader
finding parity remain unverified.

## Acceptance

| Item | Proves | Check | Attempts | Result |
|------|--------|-------|----------|--------|
| A1 | P3.B-02 | Scoped views, cap and removed bounds; package inputs 1,135 assertions | 2 | PASS |
| A2 | P3.B-01 | Resolution, deletion and stale prior reports; package 183 assertions | 2 | PASS |
| A3 | P3.I-01, P5.B-03 | Dispatch 350 assertions; timing, expansion and trusted consumer probe | 1 | PASS |

## State

**Step**: review
**Waiting on**: nothing
**Next**: Review the closing commit and verify exact-head CI.
Owner requested issue work. Reviewed green integration only. No release.
