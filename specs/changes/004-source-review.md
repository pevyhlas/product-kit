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
| A1 | R-06 | Real Git fixtures and retrospective #422 range replay below | 2 | PASS |
| A2 | R-04 | Shadow binding, freshness and separate evidence fixtures below | 1 | PASS |

At `97d5f83` on Linux, Git 2.43.0 and Python 3.12.3:

- `bash tests/test_source_gate_shadow.sh`: exit 0, 54 assertions and 46 Python cases.
  The first run had a duplicate fixture argument in the stale-range case. After
  correction 45 cases passed, then 46 including malformed host responses.
- Local replay with this evaluator and historical policy `fbb6a79` over the PR
  commits through `bd02741`: T3/full, close `eb5ab98`, record at `b8dc2b7`,
  blob `5a723497340be92ab80e121d4ee7a01777eca5fb`. No live PR reads.
- `dev check-review --json --diagnostics 004-source-review`: structural pass,
  T3/full against `38b8bc5`; no verified approvals.

The script safety suite passed 99 assertions during implementation. ShellCheck
was unavailable on PATH then.

### Review fix round 1

Independent review of `d6ee6c4` found an incorrect T0 recommendation (medium)
and indistinguishable invalid PR and main revisions (low). New regressions
reproduced both before correction. At `2752883` on the same Linux setup:

- A1: split source T0 paths only on commas. Literal spaced file and directory
  paths qualify; a post-close edit under `tests/` no longer qualifies through
  `docs/Integration tests/`. A disposable installed local check retained T0
  for `docs/ README.md, guide/` with edits to all three paths.
- A2: null PR and main SHAs refuse with distinct endpoint-specific reasons.
- `bash tests/test_source_gate_shadow.sh`: exit 0, 54 assertions and 49 Python
  cases. ShellCheck 0.11.0 with `--exclude=SC1091` passed all changed shell files.

Attempts count the original stale-range fixture correction for A1 and one
review correction for each item. Added coverage and baseline runs do not count.
On the `1edfe68` base, `97d5f83` maps to `017af1f` and `2752883` to `62f434c`.
The helper, workflow and test files are unchanged. At `c7a227b`, the shadow
suite passed 54 assertions and 49 Python cases. Local replay returned T3/full
for #422, #425 and the open `003-agent-read-cost` record at `4cdf7d7`.
Docker smoke, live Actions and full-suite validation remain unverified here.

## State

**Step**: review
**Waiting on**: nothing
**Next**: Close the record, run full validation and review the closing head.
**Branch**: 004-source-review, no PR yet.

Only the maintainer may integrate. Publishing checks and activating protection
remain separate from this advisory change.
