# Product-Kit

Product-Kit is a toolkit for defining a software product and keeping its specification
current. It helps teams explain whose problems the product solves, how its parts work
together, why it works that way and where it should go next.

## Problem

A team can know exactly how its software works and still disagree about what it’s
supposed to do. A feature list loses the customer’s problem. A system diagram can
show which parts communicate without explaining what customers depend on them for.
Old tickets record past decisions, including ones the team has since reversed.

The cost shows up at the next choice. A team can remove a step that looks redundant,
pass every test and break the very promise that made the product useful.

## Who it is for

Product owners and teams developing software with coding agents. The owner needs to
recognize the intended product and correct its direction. Contributors and reviewers
need to see which customer outcome a proposed change serves or puts at risk.

## What the spec tells you

| Question | Where to look in the team’s spec |
|----------|----------------------------------|
| What is the product for? | A customer problem and a journey that shows success or failure. |
| How does it work? | The promises behind the journey and the parts that keep them. |
| Why this solution? | Constraints, alternatives and reasons for the choice. |
| What belongs next? | The goal, exclusions and evidence that could change the direction. |

For example, should a booking service cancel an appointment before looking for a
replacement? [Follow that decision](product/journeys/j-01-direction.md#example)
from the customer’s risk to the responsibilities of two parts.

For Product-Kit itself, this means helping teams find and resolve gaps in that
explanation. Generating a longer description of existing code won’t tell a team
which behaviour to preserve or which limitation to remove.

## Journeys

**Clarify the product → change it → learn from use.** Agents help maintain the
connections as the software evolves. The project keeps the spec beside its code.

- [J-01 Establish direction](product/journeys/j-01-direction.md): turn an idea or
  existing product into a spec that helps the team choose between real alternatives.
- [J-02 Deliver a change](product/journeys/j-02-delivery.md): trace its impact across
  parts and keep the promises, their implementation and tests in agreement.
- [J-03 Check progress and learn](product/journeys/j-03-learning.md): compare what
  customers experienced with the intended outcome and reconsider the next choice.

[J-04 Adopt and maintain](product/journeys/j-04-adoption.md) supports all three:
the team can install, upgrade or leave the kit while retaining its product knowledge.

## What must be true

- A reader can trace a customer need to the parts that meet it and back (R-07).
- The spec explains a choice, its limits and what would justify changing it (R-01, R-08).
- Owners decide intent and set the limits on action (R-02).
- A fresh session can find the next action and its limits without a transcript (R-03).
- Acceptance names evidence. A missing result stays unknown (R-04).
- Each project owns its decisions, including Product-Kit itself (R-05, R-06).

See [requirements](product/requirements.md), [qualities](product/qualities.md),
[constraints](product/constraints.md), [non-goals](product/non-goals.md) and
[owner questions](inbox.md). The [architecture](architecture.md) explains how these fit.

## The bet

Teams with a current spec will catch more changes that solve the wrong problem
before building them. Compare similar decisions: can someone explain the customer
impact, identify the affected parts and rule out a tempting mistake using the spec?
Track repeated questions, time to the first correct change and rework, including
the cost of keeping the spec current. If teams still need the old conversation or
total effort rises without better decisions, revisit the approach. This is unproven.
