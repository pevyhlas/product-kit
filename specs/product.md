# Product-Kit

An owner and a coding agent keep one short account of what their product must do.
It lives beside the code, changes with it and makes sense to the next person or agent.

## Problem

Code shows what happens today. It rarely tells a new contributor which behaviour is a
promise, which is an accident, what was ruled out or why. When the answer is spread across
chats and tickets, every handoff costs another explanation. A plausible implementation can
pass every test and still solve the wrong problem.

## Who it is for

An owner sets direction without supervising each edit. A contributor or agent needs enough
context to act within that direction. A reviewer needs to tell what changed, what was
checked and what still needs a decision. A maintainer needs adoption to be reversible.

## Journeys

The core loop is **decide → change → check → learn**. A new session can join at any step.

- [J-01 Establish direction](product/journeys/j-01-direction.md): start with an idea or
  existing code, settle the choices that matter and leave a readable product description.
- [J-02 Deliver a change](product/journeys/j-02-delivery.md): resume a bounded outcome,
  update the spec with code and tests, then review and close it.
- [J-03 Check progress and learn](product/journeys/j-03-learning.md): distinguish shipped
  work from an outcome a user has actually experienced.
- [J-04 Adopt and maintain](product/journeys/j-04-adoption.md): use the kit in a project,
  upgrade it safely, or contribute to the kit itself.

## What must be true

- Owners decide intent. An agent knows what it can do and where to stop (R-01, R-02).
- A fresh session can find the next action and its limits without a transcript (R-03).
- Acceptance names evidence. A missing result stays unknown (R-04).
- Each project owns its decisions, including Product-Kit itself (R-05, R-06).

See [requirements](product/requirements.md), [qualities](product/qualities.md),
[constraints](product/constraints.md), [non-goals](product/non-goals.md) and
[owner questions](inbox.md). The [architecture](architecture.md) explains how these fit.

## The bet

Keeping intent current in the same change costs less than reconstructing it later.
Compare similar handoffs: time to the first correct change, owner questions that repeat
settled decisions, and rework caused by misunderstood intent. Count the cost of maintaining
the spec too. If handoffs still need the old chat or total effort rises, simplify the loop.
The effect across projects is still unmeasured.
