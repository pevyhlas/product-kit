# Change: Bind source review obligations to the actual pull request and trusted policy in advisory mode

**Opened**: 2026-12-14

**Parts**: P3, P4

**Journeys**: J-02, J-04

**Tags**:

**Tier**: T3 — source review boundary and architecture decision

**Parent**: none

## Intent

For #356, tell a maintainer what review the actual source PR needs. A successful
consumer install cannot answer that, and a correction after closing can raise the tier.

## Spec edits

| Level | ID | Edit | Note |
|-------|----|------|------|
| L1 | D-03 | Clarify | Keep the record locator separate from final-head obligations. |

## Bounds

- C-01: holds: keep the source adapter in maintainer tooling.
- C-02: holds: use offline review rules; host reads stay in the shadow workflow.
- C-03: holds: only trusted integration code and policy evaluate PR data; no approval.
- Others in scope: hold.

## Approach

Bind one source-local declaration with the PR. Verify its history separately from
the final range. Run the existing structural check from P over a fresh Git object
database, independently of the consumer artifact. Recheck live inputs before reporting.

## Tasks

- [ ] T001 Bind source record and receiving obligations; Git history fixtures
- [ ] T002 Report independent, current observations after T001; shadow workflow fixtures

## Checks

Exercise actual committed ranges, distinct policy and merge base, corrections,
missing evidence and stale declarations. No live dispatch or publication.

## Acceptance

| Item | Proves | Check | Attempts | Result |
|------|--------|-------|----------|--------|
| A1 | R-06 | Source review on real Git ranges, including post-close edits | 0 | NOT_RUN |
| A2 | R-04 | Shadow adapter fixtures for binding, freshness and separate evidence | 0 | NOT_RUN |

## State

**Step**: implementation
**Waiting on**: nothing
**Next**: Implement and check the advisory adapter locally.
**Branch**: 004-source-review, LOCAL_ONLY, no PR.
**Authority**: #356 maker assignment: local implementation, targeted checks and commits only.
