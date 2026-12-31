# P1 Intent and planning

**What it is**: Agent operations for shaping a software product’s spec · **Maturity**: hypothesis
**Code**: `commands/`, `workflows/`, `templates/`, `scripts/split-spec.sh`

## Why it exists

A team deciding what to build needs to see how a customer benefits and why the
design supports that outcome. A list of features or a catalog of code cannot
answer either question on its own. See [parts and journeys](../architecture.md#parts).

## Components

### Product and design

- **P1.B-01 Explain the solution**: start with a customer’s situation. Follow the
  success and failure cases to the promises they require, then to the responsibilities
  and interactions that make those promises possible. Test: owner review of the
  [journey](../product/journeys/j-01-direction.md#success).
- **P1.I-01 Preserve the distinction between fact and intent**: observed behaviour
  alone never makes a requirement. Keep assumptions distinguishable from decisions
  and retain the owner’s words for product intent. Enforced by: owner review.
- **P1.B-04 Split a growing spec**: preview section, ID and link destinations.
  Leave the choice to the maintainer. On confirmation, preserve existing promises,
  decisions, maturity and live references in one change. Stop for ambiguous content
  or competing files. Test: `tests/test_split_spec.sh`.

### Planning and learning

- **P1.B-02 Challenge a proposal**: check for both a promise with no design to
  support it and work with no customer or design reason. Explain the gap and
  alternatives. Test: owner review against [planning](../../workflows/planning.md).
- **P1.I-02 Keep direction with the owner**: evidence can challenge a hypothesis.
  An agent recommendation cannot promote it. Enforced by: owner review.
- **P1.B-03 Sequence outcomes**: use the [lifecycle](../../templates/lifecycle-template.md)
  to distinguish current commitments from later stages. When direction spans
  stages, keep the next proof with the stage and progress with delivery. A programme connects
  dependent changes to a milestone, available effort and a measurable advance.
  A completed child alone cannot prove the parent outcome.
  Test: `tests/test_outcome_progress.sh` for checkpoint reporting; owner review for value.

## Interfaces

The [spec model](../../workflows/spec.md#levels) connects summaries to detail by
stable IDs. [Design](p1.1-design.md) relates those promises to the system and
user experience. [P2](p2-changes.md) uses journey and part references to scope work.
[Learning](../../workflows/learn.md) brings observations back to the product bet.

## Failure

If two promises conflict, surface the choice and its consequences. Record unresolved
questions in the [inbox](../../workflows/inbox.md); unrelated work can continue.

## Left open

Start from an existing journey, observed use or a new idea. Choose the most
revealing example rather than trying to enumerate every possible interaction.
