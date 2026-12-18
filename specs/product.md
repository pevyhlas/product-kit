# Product-Kit

Product-Kit is a toolkit for defining a software product and keeping its specification
current. It helps teams explain whose problems the product solves, how its parts work
together, why it works that way and where it should go next.

## Direction

- **Now**: Help a new contributor choose between proposals from the product spec (R-08).
- **Why**: Old tickets can point to decisions the owner has since reversed.
- **Next proof**: Can a fresh reader reject a tempting alternative and spot a reversed decision?
- **Later**: More detail on the first page. Revisit if readers still need the old conversation.
- **Basis**: [Journey](product/journeys/j-01-direction.md#success) [Owner choice](product/requirements.md#understanding-the-product) [Trial](#the-bet)

## Problem

A team can know exactly how its software works and still disagree about what it’s
supposed to do. A feature list loses the customer’s problem. A system diagram can
show which parts communicate without explaining what customers depend on them for.
Old tickets record past decisions, including ones the team has since reversed.

The cost shows up at the next choice. A team can remove a step that looks redundant,
pass every test and break the very promise that made the product useful.

## Who it is for

Product owners and teams working with coding agents. Owners set direction.
Contributors and reviewers see which customer outcomes a change puts at risk.

[Should we adopt it?](product/journeys/j-04-adoption.md) Weigh the benefit against upkeep (R-13).

## What the spec tells you

A journey shows success and failure through the customer’s eyes. Requirements
name the promises behind it. The design explains how the parts keep those promises,
which alternatives the team rejected and what would make it reconsider.

For example, should a booking service cancel an appointment before looking for a
replacement? [Follow that decision](product/journeys/j-01-direction.md#example)
from the customer’s risk to the responsibilities of two parts.

## Journeys

**Clarify the product → change it → learn from use.** Agents help maintain the
connections as the software evolves. The project keeps the spec beside its code.

- [J-01 Establish direction](product/journeys/j-01-direction.md): turn an idea or
  existing product into a spec that helps the team choose between real alternatives.
- [J-05 Design the experience](product/journeys/j-05-design.md): decide what the
  customer should see and which parts must agree to make it true.
- [J-02 Deliver a change](product/journeys/j-02-delivery.md): find missing work,
  plan across parts and keep the spec, code and tests in agreement.
- [J-06 Check a change](product/journeys/j-06-compliance.md): compare it with the
  promises, project rules, independent reviews and actual check results.
- [J-03 Check progress and learn](product/journeys/j-03-learning.md): compare what
  customers experienced with the intended outcome and reconsider the next choice.

[J-04 Adopt and maintain](product/journeys/j-04-adoption.md) supports this work:
choose how the kit fits the team, from a local project to several repositories
with hosted checks. The project keeps its knowledge through upgrades and removal.

See the [capability map](architecture/operations.md) for workflows, settings,
compliance checks, CI and GitHub integration.

## What must be true

- A reader can trace a customer need to the parts that meet it and back (R-07).
- The spec explains a choice, its limits and what would justify changing it (R-01, R-08).
- Experience and system design agree about success and failure (R-09).
- Owners decide intent, permissions and project settings (R-02, R-10).
- A fresh session can find the next action and its limits without a transcript (R-03).
- Evidence identifies what passed, what’s missing and what still blocks delivery
  (R-04, R-11, R-12).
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
