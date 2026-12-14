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

## Checks

Exercise actual committed ranges, distinct policy and merge base, corrections,
missing evidence and stale declarations. No live dispatch or publication.

## Acceptance

| Item | Proves | Check | Attempts | Result |
|------|--------|-------|----------|--------|
| A1 | R-06 | Real Git fixtures and retrospective #422 range replay below | 3 | PASS |
| A2 | R-04 | Shadow binding, freshness and separate evidence fixtures below | 3 | PASS |

At `97d5f83` on Linux, Git 2.43.0 and Python 3.12.3:

- `bash tests/test_source_gate_shadow.sh`: exit 0, 54 assertions and 46 Python cases.
  The first run had a duplicate fixture argument in the stale-range case. After
  correction 45 cases passed, then 46 including malformed host responses.
- Local replay with this evaluator and historical policy `fbb6a79` over the PR
  commits through `bd02741`: T3/full, close `eb5ab98`, record at `b8dc2b7`,
  blob `5a723497340be92ab80e121d4ee7a01777eca5fb`. No live PR reads.
- `dev check-review --json --diagnostics 004-source-review`: structural pass,
  T3/full against `38b8bc5`; no verified approvals.

The script safety suite passed 99 assertions during implementation. Docker smoke,
live Actions, full-suite validation and independent review remain unverified here.
ShellCheck was unavailable on PATH.

## State

**Step**: review
**Waiting on**: independent review
**Next**: Review the trusted adapter and workflow, run full validation, and resolve findings before closing.
**Branch**: 004-source-review, LOCAL_ONLY, no PR.
**Authority**: #356 maker assignment: local implementation, targeted checks and commits only.
