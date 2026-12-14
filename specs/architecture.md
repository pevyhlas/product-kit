# Product-Kit architecture

**Inherits**: none

The durable output is the software project’s own specification. Product-Kit supplies
agent workflows to develop it and local tools to read, check and change it with the code.

## Shape

```mermaid
flowchart LR
  Team([Product team]) -->|problems and decisions| P1["P1 Intent and planning"]
  P1 <-->|clarify and revise| Spec[(Project spec)]
  P1 -->|proposed outcome| P2["P2 Change lifecycle"]
  P2 -->|spec and code together| Git[(Project history)]
  Git -->|committed range| P3["P3 Review and evidence"]
  Spec -->|promises at stake| P3
  P3 -->|findings and gaps| Team
  P4["P4 Adoption"] -->|install workflows| P1
  P4 -->|install helpers| P2
  P4 -->|install checks| P3
```

The spec is part of the project’s Git history. Its three views answer different
questions about the same product, whether kept in one file or split for reading:

| View | What it owns | Connection |
|------|--------------|------------|
| Product (L0) | Customers, journeys, promises, limits and direction | A requirement names the journeys it serves. |
| Architecture (L1) | Parts, interactions and reasons for design choices | Each part names the journeys and promises it supports. |
| Part (L2) | Behaviour, interfaces, failure and what must always hold | Each guarantee has an owner; tests can cite its ID. |

For example, the [booking journey](product/journeys/j-01-direction.md#example)
expresses what a customer must retain. The design assigns responsibility for the
switch. The reservation service’s contract explains what survives a failed switch.
The team can replace its storage without rewriting the customer promise.

## Parts

| Part | What it is | Why it exists | Components | Maturity | Spec |
|------|------------|---------------|------------|----------|------|
| P1 Intent and planning | Agent operations | J-01, J-02, J-03: explain the product and guide choices (R-01, R-02, R-07, R-08, Q-01) | commands, workflows, templates | hypothesis | [Intent](parts/p1-intent.md) |
| P2 Change lifecycle | Local helpers | J-02, J-03: keep promises and work in sync (R-03, R-07, Q-03) | readers, worktrees, doctor, history | hypothesis | [Changes](parts/p2-changes.md) |
| P3 Review and evidence | Local checks and optional host integration | J-02, J-03: compare proposed behaviour with promises (R-04, R-07) | packages, checks, review adapters | hypothesis | [Review](parts/p3-review.md) |
| P4 Adoption | Installer and verification | J-04: separate kit files and project decisions (R-05, R-06, Q-02) | mapping, manifest, upgrades, probes | hypothesis | [Adoption](parts/p4-adoption.md) |

## Core loop

```mermaid
sequenceDiagram
  actor T as Product team
  T->>P1: Which customer problem should we solve next?
  P1-->>T: Journeys, affected parts, alternatives and unknowns
  T->>P1: Choose direction
  P1->>P2: Scope the change and how to recognize success
  P2->>P3: Compare proposed spec, code and tests with the starting promises
  P3-->>T: Evidence and unresolved risks
  T->>P1: What did customers experience after delivery?
  P1-->>T: Keep the direction, reconsider it or seek more evidence
```

These are responsibilities, not services calling one another. The agent follows
Markdown playbooks and invokes helpers. The project owns decisions and policy.

## Key decisions

- D-01: store intent with the implementation; retain execution detail in Git and review.
- D-02: reuse the same operations in a source checkout and an installed project.
- D-03: keep compatibility, structural checks and approval independent.
- D-04: tools derive facts; agents judge what those facts mean for the requested outcome.

See [decisions and alternatives](architecture/decisions.md).

## Boundaries and risks

P4 maps generic assets into `.prdkit/` in a consumer. The source checkout reads its own
`scripts/`, `templates/`, `workflows/` and `memory/` directly. Both keep intent in `specs/`.
The [source workflow](../docs/self-hosting.md) exercises the installed path separately.

Fixture products can resemble live requirements. Source tests label their own coverage
explicitly. A spec that passes structural checks can still describe the wrong product:
compare the journey with real behaviour and take consequential discrepancies to the owner.

## Left open

Choose how much detail to expose in a summary and where to split it within the
reading budgets. Preserve a single home for each promise and links to its dependants.
