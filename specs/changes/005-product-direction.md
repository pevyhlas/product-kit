# Change: Clarify the consumer product, its parts, customer problems and direction (#428)

**Opened**: 2026-12-14

**Parts**: P1, P2, P3, P4

**Journeys**: J-01, J-02, J-03, J-04

**Tags**:

**Tier**: T3

**Parent**: none

## Intent

Help a software team explain the product it is building and decide what belongs next.
At `82ee710` the kit's own spec describes collaboration and delivery in more detail
than the product understanding those workflows should preserve.

## Spec edits

| Level | ID | Edit | Note |
|-------|----|------|------|
| L0 | J-01, J-02, J-03, R-01, R-07, R-08 | Center the customer's problem, the solution and its direction | Explain existing supported use; keep hypotheses |
| L1 | P1, P2, P3, P4 | Link responsibilities to journeys and show interactions | Keep existing boundaries |
| L2 | P1, P2, P3, P4 | Describe part guarantees and failure meanings | Cite existing contracts and checks |

Source: owner, 2026-12-14, product direction clarification for #428:
“Core feature is that it helps to clarify and keep spec about what consumer product is, what parts it has, how it solves customer issues and what are intentions behind it. Which direction is consumer project supposed to go with.”

## Bounds

- C-01: holds: use a fictional example and keep kit-specific intent in source.
- C-02, C-03: hold: keep optional hosting and independent authority explicit.
- N-01, N-02, N-03: hold: explain durable promises, not code internals, a second
  work ledger or an automatic decision about product value.
- Q-01, Q-03: hold: short summaries link to details and illustrate a decision.
- Others in scope: hold.

## Approach

Show the questions a product spec answers and work through one decision across the
levels in `workflows/spec.md`. A tagline alone cannot show where the answers live.
Use the existing planning and learning contracts; no new runtime or consumer format.

## Tasks

- [ ] T001 State the product purpose and demonstrate a decision; owner direction; A1
- [ ] T002 Trace the supporting parts and their limits; T001; A2

## Checks

Read both directions from problem to solution; distinguish purpose from operating
policy. Check linked details against existing workflows, strict doctor and bounds.

## Acceptance

| Item | Proves | Check | Attempts | Result |
|------|--------|-------|----------|--------|
| A1 | R-01, R-07, R-08 | Walk from a customer's problem to a promise, its parts and a choice between alternatives; identify what could change the choice | 0 | NOT_RUN |
| A2 | Q-01, R-03, R-04, R-05, R-06 | Trace the kit's own parts back to journeys, check interfaces and limits against source; strict doctor and bounds | 0 | NOT_RUN |

## State

**Step**: implementing
**Waiting on**: nothing
**Next**: Check the spec against #428 before independent design review.
**Branch**: 005-product-direction; no PR yet. Owner direction for the spec;
standing coordination for validation and draft publication. Maintainer integration only.
No holds or blockers. A1 and A2 unattempted.
