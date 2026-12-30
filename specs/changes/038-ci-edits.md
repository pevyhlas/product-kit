# Change: Keep the required Linux test visible to branch protection after PR edits (#490)

**Opened**: 2026-12-30

**Parts**: P6

**Journeys**: J-06

**Tier**: T3

**Parent**: none

## Intent

Maintainers updating a PR need the newest Linux suite to report the required
`test` result. A successful job in an older suite can leave merging blocked.

## Spec edits

P6 source CI: explain how edits preserve the required check. No consumer change.

## Bounds

- C-01, C-02: hold. Source workflow only; tests use local fixtures.
- C-03: holds. Leave required results, review and permissions intact.
- N-01, N-02, N-03: hold. Keep validation in the existing CI workflow.
- Q-01, Q-02, Q-03: hold. Document the cost and use portable workflow tests.

## Approach

The owner chose complete Linux validation on edits on 2026-12-30. This
changes the cost tradeoff in #406. Keep title and description edits in their
own concurrency group so they cannot cancel the original validation. Retain
full checks on retargets and independent runs for each push to main.

## Checks

Baseline: #483 had a passing `test` on the reviewed head, then skipped CI
run 52571493660 after a description edit. Retrying the older aggregate still
left `test` expected. A skipped duplicate could incorrectly satisfy protection.

T001: the new shard tests failed four assertions and the release suite one
against the original workflow at f3b269c. On Linux the changed workflow
passed both suites (462 and 382 assertions) and 218 document link checks.
The aggregate rejected failures, cancellations, timeouts, skips and missing
markers. Quoted the literal check name after ShellCheck SC2209 and reran
the shard suite and lint successfully.

The initial structural check required T3 for the P6 contract edit without
a delegated task. Require independent design review and owner approval.

## Acceptance

<!-- Result: NOT_RUN, PASS, FAIL, BLOCKED or NOT_APPLICABLE; evidence in Check or below. -->

| Item | Proves | Check | Attempts | Result |
|------|--------|-------|----------|--------|
| A1 | R-12 | Workflow triggers, isolation and actual gate script | 2 | PASS |
| A2 | R-04 | Check the newest Linux suite on a hosted description edit | 0 | NOT_RUN |

## State

**Step**: review
**Waiting on**: final design review, T3 approval and hosted checks
**Next**: After initial CI, edit only the draft description. On the same head
and base, verify both shards and lint pass and branch protection recognizes
`test` from the newest suite. Record the merge state and any separate blockers
on the PR for A2. A draft can still report `DRAFT`.
