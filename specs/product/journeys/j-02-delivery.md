# J-02 Deliver a change (hypothesis)

**Who**: contributor, agent and reviewer · **Area**: delivery · **Surfaces**: Git and review

## Intent

Deliver one useful outcome without silently dropping an earlier commitment.

## Scenario

1. Start with the proposed change. Follow the affected parts back to every journey
   they serve. Explain what improves for customers, what must still work and where
   the proposal conflicts with direction. Resolve conflicts before dependent work.
   The agent checks bounds and existing work, opens or resumes a change and states
   how to tell whether the outcome was achieved.
2. It updates the spec where promises change, implements the behaviour and checks it.
   The record gives the next session a concrete next step.
3. A reviewer compares proposed behaviour with the starting contract and examines
   evidence for the actual revision. Risk determines the review required.
4. The contributor closes the record in the delivery branch. One history entry points
   back to the work. The project applies its own approval and integration rules.

## Variations

A correction that restores a promise need not rewrite it. A larger outcome can split
into independently checkable changes. A failed check remains visible; a changed head
needs evidence applicable to that head. In local mode the project supplies approval.

## Success

The reviewer can explain the difference, reproduce the relevant check and identify
anything unverified. The next session finds current intent without reading old plans.
