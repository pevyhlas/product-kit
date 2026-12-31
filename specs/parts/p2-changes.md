# P2 Change lifecycle

**What it is**: Local spec and worktree helpers · **Maturity**: hypothesis
**Code**: `scripts/bounds.sh`, `scripts/status.sh`, `scripts/close-change.sh`

## Why it exists

Keep the product understandable when several changes touch it. A reader needs
today’s promises without having to reconcile yesterday’s plans.
See [parts and journeys](../architecture.md#parts).

## Components

### Scope and state

- **P2.B-01 Locate affected promises**: use the change’s declared scope and
  architecture links to find applicable constraints, exclusions and qualities.
  Test: `tests/test_bounds.sh`.
- **P2.I-01 Keep restrictions visible**: focusing on one change must not hide
  project-wide holds or owner questions. Enforced by: `tests/test_status.sh`.
- **P2.B-03 Resume the right work**: isolate concurrent changes in separate
  worktrees by default. Report competing checkouts, dependencies and the recorded
  next step. A short handle can locate work; writes need the full ID. An optional
  [PR observation](p5-github.md) sits alongside the record: a merged decision can
  still have delivery tasks.
  Test: `tests/test_new_change.sh` and `tests/test_status.sh`.
- **P2.B-06 Prompt reconsideration**: show direction first and link it from focused work.
  Show either durable choices or the stage priority. Flag changed sources and
  completed or expired proofs linked from Basis. Distinguish missing evidence
  from unchanged inputs; only people judge intent. Test: `tests/test_direction.sh`.

Focused status locates the change without reading the whole project. For a
large spec, a [section lookup](../../workflows/spec.md#generated-tracking-navigation)
can find one promise by ID. Use the original files for a review. A harness can
reuse a [resume skill](../../docs/harnesses.md#resume-skill) only if it matches
the current playbook; otherwise read the installed operation.

### Execution

- **P2.B-04 Keep plans proportional**: connect tasks to acceptance and dependency
  outcomes. A small fix can stay inline; an optional
  [execution plan](../../templates/implementation-plan-template.md) can hold
  disposable detail. Verification alone leaves tasks intact. Delivery removes
  them. Test: independent review of the [delivery range](../../docs/feature-delivery.md).
- **P2.B-05 Show recoverability**: a [delivery check](../../scripts/check-delivery.sh)
  distinguishes a local checkpoint from work available remotely. It cannot say
  whether the outcome passed. Test: `tests/test_delivery_checkpoint.sh`.
- **P2.B-07 Prepare a task before a PR**: reproduce an [offline brief](../../docs/review-dispatch.md#before-a-pr)
  and digest for one unambiguous open task at a commit. Show sources, parent outcome,
  bounds, acceptance, recorded stops and gaps. The brief grants no authority.
  Test: `tests/test_record_signals.sh`.

### Change history

- **P2.B-02 Close without losing intent**: keep the current promises in the spec.
  Replace the temporary change record with a short history entry on the delivery
  branch. A same-repository carrier can prepare an unchanged merged record's
  close before final review. Tests: `tests/test_close_change.sh` and
  `tests/test_pr_finalization.sh`.
- **P2.I-02 Preserve active obligations**: [compaction](../../workflows/compact.md)
  can fold past work into history but cannot discard open tasks, attempts,
  restrictions or unresolved decisions. Enforced by: owner review.

A shared [programme or review carrier](../../workflows/review.md#closing)
retains each record’s obligations through closure. [Workspace cleanup](../../scripts/cleanup-change.sh)
quarantines a retired checkout and its registration so recovery remains possible.

## Interfaces

The [change record](../../workflows/change.md#the-record) connects the outcome
from [P1](p1-intent.md) to affected journeys, parts and acceptance checks.
[P3](p3-review.md) needs the committed record even when it has since closed.

## Failure

If checkouts disagree, reconcile the delivery checkout before acting. An
ambiguous change name cannot select a target for a write. See
[resuming work](../../workflows/resume.md).

## Left open

Choose a work breakdown that leaves each outcome independently checkable.
