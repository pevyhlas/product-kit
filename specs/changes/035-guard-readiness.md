# Change: Stabilize macOS review launcher fixtures and expose startup failures (#363)

**Opened**: 2026-12-29

**Parts**: P5

**Journeys**: J-06

**Tier**: T1

**Parent**: none

## Intent

Make the shutdown test start from a known ready state. Give maintainers
enough evidence to tell a queue startup failure from a queue verdict.

## Spec edits

P5.I-01 unchanged. Fixture work only.

## Bounds

- C-01, C-02: hold. Local disposable fixture and synthetic inputs only.
- C-03: holds. Leave refusal, review and CI rules intact.
- N-01, N-02, N-03: hold. Test existing behavior in the current suites.
- Q-01, Q-02, Q-03: hold. Short filtered output and portable shell.

## Approach

Wait for the launcher to observe all three guards before the shutdown
test sends TERM. Keep separate cancellation tests for early signals.
Force a pre-ready exit during queue bootstrap. Preserve the public error
and report only this invocation's guard markers in the test log.
No retry or change to production time limits.

## Checks

Baseline: #479 at 86c6f30 failed four queue assertions on macOS. Guard
state was missing. No evidence yet identifies the cause of that exit.

T001: injecting exit 42 reproduced two missing diagnostics on the base.
The first fixture edit had an invalid sed append. Separate directives
fixed it. Nine focused checks then passed. On Linux the launcher passed
237 assertions, the queue 991 and the process suite 605. The clean case
forced both PID files to precede work readiness. CI must check macOS.

## Acceptance

<!-- Result: NOT_RUN, PASS, FAIL, BLOCKED or NOT_APPLICABLE; evidence in Check or below. -->

| Item | Proves | Check | Attempts | Result |
|------|--------|-------|----------|--------|
| A1 | P5.I-01 | Queue bootstrap refusal and diagnostic isolation on Linux | 3 | PASS |
| A2 | Q-02 | Process readiness, signaling and cleanup on Linux | 1 | PASS |

## State

**Step**: review
**Waiting on**: independent review and hosted checks
**Next**: Verify the native process and queue suites. Keep #363 open for the unexplained startup failure.
<!-- Keep remaining obligations here. Link evidence; don't transcribe the PR timeline. -->
<!-- Set Step to specified for a spec-only PR that leaves delivery tasks open (workflows/change.md). -->
<!-- For a T3 spec record newly delegating delivery: **Feature status**: pending -->
<!-- Outcome checkpoint format: .prdkit/scripts/bash/outcome-checkpoint.md -->
<!-- Verdicts live in publisher-authored PR reviews, never in this record (workflows/review.md). -->
