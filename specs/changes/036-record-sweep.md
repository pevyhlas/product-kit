# Change: Prepare merged record closes before final review and verify dedicated cleanup PRs (#459, #464)

**Opened**: 2026-12-29

**Parts**: P2, P3

**Journeys**: J-02, J-06

**Tier**: T3

**Parent**: none

## Intent

Maintainers need one final review when closing merged records. A dedicated
cleanup PR should prove each deletion without inventing a code change.

## Spec edits

P2.B-02 and P3.I-02: define the supported preparation and final review.

## Bounds

- C-01, C-02: hold. GitHub only. Preserve offline local closure.
- C-03: holds. Structural checks cannot authorize integration.
- N-01, N-02, N-03: hold. Keep owner dispositions and live CI separate.
- Q-01, Q-02, Q-03: hold. Use existing Git, Bash and Python readers.

## Approach

Keep ordinary carriers and distributed readiness intact. Let the caller
request a structural pass for a same-repo ride-along. Require exact final
reviews for that path. Bind a dedicated sweep to a new carrier and verify
each close and the whole range independently. Keep policy, path and lens
requirements. On 2026-12-29 the owner approved replacing only the verified
deletions' inherited floors with T2. No exception for ordinary carriers,
existing record edits or unverified history.

## Checks

T001: five assertions failed before the change. The T3 scenario then
passed, including refusal of both approvals on the closing parent.
T002: the old command rejected --sweep. The first implementation passed
38 checks. The expanded fixture initially duplicated owner-approval.
Replacing the existing value fixed the fixture. The 56 checks then
passed, followed by 64 with ambiguous Step and manual binding controls.
T003: trusted launcher 361, close 393, path policy 126, links 219 and
workflow contracts 158 passed on Linux. Upgrade trusted tools before use.

Review correction: nine assertions reproduced reuse of a numbered
carrier after compaction. Check the allocator's live and historical
claims at both pinned revisions. All 78 finalization assertions
passed on Linux. Both workflows are now in the native PR plan.

Second correction: 12 assertions failed on legacy reservations
and previously closed sweep targets. Check every identity at
both revisions. Finalization passed 93 assertions, the installed
six-record sweep 19 and documentation links 219 on Linux.

## Acceptance

<!-- Result: NOT_RUN, PASS, FAIL, BLOCKED or NOT_APPLICABLE; evidence in Check or below. -->

| Item | Proves | Check | Attempts | Result |
|------|--------|-------|----------|--------|
| A1 | P2.B-02 | Finalize a T3 carrier with one approval round | 2 | PASS |
| A2 | P3.I-02 | Bound sweep scope, floors and final reviews | 5 | PASS |
| A3 | P3.I-02 | Reject carrier reuse after compaction | 2 | PASS |
| A4 | P3.I-02 | Honor legacy reservations and prior dispositions | 2 | PASS |

## State

**Step**: review
**Waiting on**: independent review and hosted checks
**Next**: Review the final diff and verify hosted gates before integration.
<!-- Keep remaining obligations here. Link evidence; don't transcribe the PR timeline. -->
<!-- Set Step to specified for a spec-only PR that leaves delivery tasks open (workflows/change.md). -->
<!-- For a T3 spec record newly delegating delivery: **Feature status**: pending -->
<!-- Outcome checkpoint format: .prdkit/scripts/bash/outcome-checkpoint.md -->
<!-- Verdicts live in publisher-authored PR reviews, never in this record (workflows/review.md). -->
