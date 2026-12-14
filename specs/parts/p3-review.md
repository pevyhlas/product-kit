# P3 Review and evidence

**What it is**: Review packages, local checks and optional host integration · **Maturity**: hypothesis
**Code**: [packager](../../scripts/build-review-package.sh), [checks](../../scripts/check-review.sh)

## Why it exists

Changing the spec and code together makes it possible to delete a customer promise
and its test together. A reviewer needs the starting promise as well as the proposal.
See [parts and journeys](../architecture.md#parts).

## Components

### Review context

- **P3.B-01 Show the whole change**: a reviewer can compare the full proposed
  range with its base even when a smaller follow-up diff is available.
  Test: `tests/test_review_package.sh`.

### Evidence

- **P3.I-01 Separate authority from evidence**: a local structural pass never
  establishes independent approval. Enforced by: `tests/test_self_host.sh`
  for source mode and owner review of the project’s integration policy.

## Interfaces

[P2](p2-changes.md) supplies a change identity and history. The
[review contract](../../workflows/review.md#review) requires reviewers to reconcile
promises changed or removed since the base. [P1](p1-intent.md) needs separate
observations to judge whether the result worked for customers.

## Failure

When required evidence is missing, name the gap. A passing result on another
revision needs a demonstrated basis for reuse. The proposal cannot authorize
its own exceptions. See [D-03](../architecture/decisions.md#d-03-evaluate-each-claim-independently).

## Left open

Choose which additional examples will expose a mistaken assumption in the change.
