# P5 GitHub adapter

**What it is**: Optional integration with GitHub pull requests, reviews, checks and branch rules
**Maturity**: hypothesis
**Code**: `scripts/install-lib.sh`, `scripts/check-pr-review.sh`, `scripts/review-delivery.sh`

## Why it exists

A maintainer needs to know whether the change on screen is the one reviewers
approved and CI tested. A review can be dismissed while the code remains unchanged.
An unrelated merge can advance the target without requiring another build.
See [checking a change](../product/journeys/j-06-compliance.md).

## Components

### Setup and live evidence

- **P5.B-01 Compare intended and effective protection**: [onboarding](../../docs/ci-gates.md#review-onboarding)
  compares committed policy with observable host settings. The owner can plan a
  [paused direct cutover](../../docs/github-setup.md), check the result and retain
  recovery evidence. The owner applies host changes. Test: `tests/test_review_onboarding.sh`.
- **P5.B-02 Explain a blocked PR**: [PR state and CI waiting](../../docs/ci-gates.md#pr-and-ci-evidence)
  distinguish pending, missing and failed required results on the named head
  from a stale or unreadable snapshot. On request, [status](../../workflows/status.md)
  compares an explicit PR with the checkout, distinguishing the proposed head
  from the merge commit and dismissed or older reviews from current submissions.
  These observations cannot establish eligibility. Test: `tests/test_pr_state.sh`.

### Review

- **P5.B-03 Prepare independent work**: [dispatch](../../docs/review-dispatch.md)
  prepares a shared package and separate briefs for explicitly required review
  perspectives (lenses) on an eligible same-repository PR with an open record.
  Each brief names the blocking severities. A conflicting assignment expectation
  stops dispatch under the trusted policy. Optional lens views share the package
  binding. Handoff checks assignment,
  independence, revision and report identity. Before launch or restart the
  coordinator can recheck the prepared worktree against the current request.
  Publishing under the right account remains a separate action.
  Test: `tests/test_review_lenses.sh` runs the dispatch and provenance cases.
- **P5.I-01 Bind approval to the reviewed work**: the
  [live gate](../../docs/ci-gates.md#review-check--check-reviewsh) checks reviewer
  eligibility, objections and the revision actually reviewed, including reviews
  moved by the host. A qualified closing parent or allowed approval carry never
  transfers a build result to another revision. Optional [owner scope](../../docs/ci-gates.md#owner-scope)
  traces the original approved revision through delivery to an independent fit review
  on this head. Each report must agree with the review and follow admission. Gaps or
  moving evidence leave scope unproven; advice never grants approval. Enforced by:
  `tests/test_owner_scope.sh`,
  `tests/test_review_gate.sh` and `tests/test_review_lenses.sh`.

The [minimums](../../docs/ci-gates.md#review-check--check-reviewsh) explain
what a green gate means. T1 and T2 need an independent publisher; T3 also
needs an owner. A project may require more perspectives than that minimum.
An eligible reviewer’s unresolved request for changes blocks even T0. A new
push cannot clear it.

### Integration

- **P5.B-04 Preserve applicable work**: [base comparison](../../docs/base-merges.md)
  can prove a clean integration against the reviewed tip or prepare a necessary
  base merge. Under split governance, target trust changes require an update;
  policy text alone requires one only on overlap. Keep a qualifying head. If updating is
  necessary and equivalence is unproved, review the new head in full. See
  [settings](p7-settings.md#settings-by-decision) for protected paths and lead identity.
  Test: `tests/test_review_gate.sh`.
- **P5.B-05 Land under the chosen rules**: [direct delivery](../../workflows/review.md#github-required-workflow-refresh-and-land)
  supports an authorized squash against the expected head on a verified registration
  without bypass or queue. A direct-only recipe accepts PR events alone.
  [Queue delivery](../../docs/ci-gates.md#github-merge-queue)
  instead verifies the ordered group and each member against the live target.
  A group result belongs to the group commit. Test: `tests/test_review_delivery.sh`
  and `tests/test_pr_review_queue.sh`.
- **P5.B-06 Check distributed scope**: [linked checks](../../docs/ci-gates.md#linked-spec-gates)
  resolve the shared spec and any external change record at pinned snapshots.
  Apply both inherited obligations and receiving policy. Recheck consulted refs
  before passing. Test: `tests/test_pr_review_topology.sh` and
  `tests/test_multi_repo_parity.sh`.

## Interfaces

[P4](p4-adoption.md) installs this adapter in GitHub mode. [P7](p7-settings.md)
supplies policy. [P3](p3-review.md) supplies the review scope; [P6](p6-compliance.md)
relates required checks to their producers. The project supplies authorized access,
registered workflows and reviewers. Linked reads need separate access.

## Failure

Missing approval calls for the appropriate reviewer. A moving target calls for a
fresh observation. A real conflict requires resolution. Unproved bindings block
the affected verdict. CI waiting does not rerun jobs by default. An operator can
authorize a [bounded retry for a known failure](../../docs/ci-gates.md#pr-and-ci-evidence).
After an ambiguous write, inspect the live state before acting again. Never
infer merge permission from a successful read.

## Left open

Projects can use read-only observations without adopting protected delivery.
Choose manual review coordination where automated dispatch cannot establish scope.
