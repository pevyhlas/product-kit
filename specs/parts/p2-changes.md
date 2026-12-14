# P2 Change lifecycle

**What it is**: Local spec and worktree helpers · **Maturity**: hypothesis
**Code**: [bounds](../../scripts/bounds.sh), [status](../../scripts/status.sh),
[closure](../../scripts/close-change.sh)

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

### Change history

- **P2.B-02 Close without losing intent**: keep the current promises in the spec.
  Replace the temporary change record with a short history entry on the delivery
  branch. Test: `tests/test_close_change.sh`.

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
