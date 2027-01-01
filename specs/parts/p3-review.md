# P3 Review and evidence

**What it is**: Review packages, local checks and optional host integration · **Maturity**: hypothesis
**Code**: `scripts/build-review-package.sh`, `scripts/check-review.sh`

## Why it exists

Changing the spec and code together makes it possible to delete a customer promise
and its test together. A reviewer needs the starting promise as well as the proposal.
See [parts and journeys](../architecture.md#parts).

## Components

### Review context

- **P3.B-01 Show the whole change**: a reviewer can compare the full proposed
  range with its base even when starting with a correction or merge resolution.
  Each assigned view explains why it starts at the full patch or the delta.
  Prior findings inform confirmation; only current evidence can justify a verdict.
  Test: `tests/test_review_package.sh`.
- **P3.B-02 Deliver relevant context**: [review packages](../../docs/review-packages.md)
  expose scope, the original and proposed bounds, evidence and gaps. Include
  all binding policies at the trusted revision and distinguish proposed rules
  even when the new declaration names an unchanged file. A reviewer can start
  with bounded excerpts for the affected parts, request a named section and
  measure the round. Custom assignments can share a reading order while retaining
  independent identities, evidence and obligations. Follow a part to its journeys
  and other parts sharing those journeys, including unchanged callers. Missing
  context stays visible. Role digests locate excerpts.
  An optional [reading map](../../docs/review-packages.md#policy-reading-map)
  compares trusted whole-file suggestions with mandatory full reading. Uncertain
  coverage or changed policy calls for all files; broken pins stop comparison.
  Compare the visibility of known obligations before and after expansion,
  separately from a reader's judgment.
  A verified facts pack binds the summary and evidence
  index to the change and range; it cannot judge compliance.
  Exporting locators preserves that binding, not the evidence or authority to act.
  Test: `tests/test_role_digest.sh`, `tests/test_binding_policies.sh` and `tests/test_facts.sh`.

### Independent judgment

- **P3.B-03 Challenge scope and proof**: compare the proposal to the starting
  promises, acceptance and applicable bounds. The optional
  [spec-fit review](../../templates/spec-fit-prompt-template.md) maps edits to
  approved work and reports unsupported claims separately from deviations.
  For example, [data evolution](../../docs/data-migration-review.md) can require
  recovery evidence beyond a successful migration. Test: independent review.
- **P3.I-02 Keep review proportional**: the [tier](../../workflows/protocol.md#review-tiers)
  ranges from eligible documentation (T0), through one part (T1) and cross-part
  concerns (T2), to design and owner review (T3). Apply the effective minimum
  and all applicable concerns. Enforced by: owner review and
  `tests/test_check_review.sh` for mechanical checks. Only a verified
  [sweep](../../docs/ci-gates.md#closing-merged-records) replaces the inherited
  tiers of unchanged archived records with a T2 minimum. All required roles
  review the final head. Test: `tests/test_pr_finalization.sh`.

An approved decision can precede implementation. A
[delegated delivery](../../docs/ci-gates.md#decision-delivery) has to prove that
the work stays within the approved task and paths to claim a lower tier. Independent
obligations still apply. Show owners the final set of effects, exclusions and failure
examples together. Separate review risk from the choice still open: even on an allowed
path, releasing the original booking early changes the promise. A deviation goes back
for T3 review.

### Evidence

- **P3.B-04 Explain outstanding approvals**: [review JSON](../../docs/ci-gates.md#approval-obligations)
  identifies the required roles, alternative and mandatory lenses, and which
  have evidence on this revision. When the gate does not credit an earlier
  approval, the summary can leave carry unknown and refer to gate diagnostics.
  Objections stay separate. Tests: `tests/test_review_gate.sh` and `tests/test_review_lenses.sh`.
- **P3.I-01 Separate authority from evidence**: a local structural pass never
  establishes independent approval. Enforced by: `tests/test_self_host.sh`
  for source mode and owner review of the project’s integration policy.

## Interfaces

[P2](p2-changes.md) supplies a change identity and history. The
[review contract](../../workflows/review.md#review) requires reviewers to reconcile
promises changed or removed since the base. A [report](../../scripts/review-report.sh)
records findings and a verdict. Format checks cannot stand in for the review.
[P5](p5-github.md) verifies hosted approvals; [P6](p6-compliance.md) checks
the applicable automation. [P1](p1-intent.md) needs separate
observations to judge whether the result worked for customers.

## Failure

When required evidence is missing, name the gap. A passing result on another
revision needs a demonstrated basis for reuse. The proposal cannot authorize
its own exceptions. See [D-03](../architecture/decisions.md#d-03-evaluate-each-claim-independently).

## Left open

Choose which additional examples will expose a mistaken assumption in the change.
