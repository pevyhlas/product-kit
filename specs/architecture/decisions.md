# Architecture decisions

## D-01 Keep the current spec beside the code

A contributor should be able to change a promise and its implementation in one review.
A separate everyday spec repository needs coordination across two histories. A permanent
folder for each finished change makes it hard to find which promise applies today.
Keep current intent in the source tree and use Git for older versions. Revisit if ownership
of a contract genuinely spans repositories.

## D-02 Resolve source assets directly

Use an explicit maintainer command in a standalone checkout. A self-submodule would have
to pin an earlier revision; a second installation could silently test old helpers.
Keep the ordinary history format so allocation and closure have a single implementation.
Revisit if source and installed behaviour diverge beyond asset paths and host selection.

## D-03 Evaluate each claim independently

Local checks use the integration branch's constitution. For a source PR, trusted integration
policy determines review obligations over the final change range. A closed record comes
from the verified close's parent; later corrections still need review. Independent review
and source CI decide whether the proposal is fit to merge. A separate trusted revision verifies
a candidate installed into a disposable consumer. Letting a candidate supply its own verdict would make
changes to the evaluator self-approving. Revisit automated enforcement only with a protected
evaluator and reliable evidence for the exact revision.

## D-04 Compute facts once and leave judgment to the agent

When two agents should get the same answer from the same inputs, put that work in
a tested local helper. Expose the helper through a short operation that can also
serve as a skill. For example, a tool can identify an open change and its recorded
holds; only the agent can reconcile them with a new request and explain what can
proceed. The owner still decides intent and grants authority.

Discovery is optional when the operation is known. A native skill can stand in for
the installed operation only if its content is demonstrably the same in this
checkout. Reusing instructions never replaces checking current project state.

Keep an explicit sequence where doing things out of order could lose evidence,
apply the wrong policy or cause an unintended action. Otherwise describe the outcome
and limits. Share operations across models. A protocol server would add setup and
availability requirements to local Git reads; revisit it when an operation needs
shared state or a remote capability that the local tools cannot supply.
