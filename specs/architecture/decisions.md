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

Local checks use the integration branch's constitution. Independent review and source CI
decide whether the proposal is fit to merge. A separate trusted revision verifies a candidate
installed into a disposable consumer. Letting a candidate supply its own verdict would make
changes to the evaluator self-approving. Revisit automated enforcement only with a protected
evaluator and reliable evidence for the exact revision.
