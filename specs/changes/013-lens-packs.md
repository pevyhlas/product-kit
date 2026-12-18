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

- [ ] T001 Bound lens reading by changed paths and cited decisions; package fixtures.
- [ ] T002 Relate corrections to earlier reviews without transferring verdicts; delta fixtures.
- [ ] T003 Support dispatch, section requests and timing; handoff checks.

## Checks

Preserve required lenses, independent judgment, severity and exact revision.
Compare input bytes separately from reviewer latency and finding quality.

## Acceptance

| Item | Proves | Check | Attempts | Result |
|------|--------|-------|----------|--------|
| A1 | P3.B-02 | Scope, cap, removed obligations and gap fixtures | 0 | NOT_RUN |
| A2 | P3.B-01 | Resolution and stale prior report fixtures | 0 | NOT_RUN |
| A3 | P3.I-01, P5.B-03 | Dispatch, timing, expansion and installation checks | 0 | NOT_RUN |

## State

**Step**: implementation
**Waiting on**: nothing
**Next**: Build and verify the focused path on 013-lens-packs for #444.
Owner requested issue work. Reviewed green integration only. No release.
