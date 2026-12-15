# Product-Kit capability map

[Should we adopt?](../product/journeys/j-04-adoption.md) · [Compare review and CI](../../docs/choose-review-and-ci.md)

Choose by the question the team is asking. Each row links to the operation that
owns the details. The [command reference](../../docs/commands.md) gives invocation
options. The same [protocol](../../workflows/protocol.md) applies when the coding
agent reads the playbook directly.

## Define and evolve the product

| Team question | Entry and workflow | What the team gets |
|---------------|--------------------|--------------------|
| What does our existing product do? | `/prdkit-init` · [adoption](../../workflows/init.md) | A starting spec with inferred behaviour separate from owner intent. |
| What should it become? | `/prdkit-product` · [spec](../../workflows/spec.md) | Customer journeys, success criteria, limits, exclusions and the bet. |
| How should it work and feel? | `/prdkit` · [design](../parts/p1.1-design.md) | Responsibilities, alternatives and optional UI decisions that explain the experience. |
| Which questions need an answer? | `/prdkit-inbox` · [decisions](../../workflows/inbox.md) | Consequential choices with a recommendation and a way to incorporate answers. |
| What is missing? | `/prdkit-target` · [planning](../../workflows/planning.md) | Work justified by intent and design, with dependency outcomes and owner decisions. |
| Did this help? | `/prdkit-learn` · [learning](../../workflows/learn.md) | Evidence for keeping or revising a hypothesis, or a specific next observation. |

## Deliver an outcome

| Team question | Entry and workflow | What the team gets |
|---------------|--------------------|--------------------|
| Is this worth doing? | `/prdkit --explore` · [request routing](../../commands/prdkit.md) | An assessment without edits. |
| What will we change? | `/prdkit --plan` · [change](../../workflows/change.md) | Scope, design references, tasks and acceptance without implementation. |
| What can we deliver now? | `/prdkit --execute` · [implementation](../../workflows/implementation.md) | A bounded change and verification against actual project commands. |
| Where do we pick up? | `/prdkit continue` · [resume](../../workflows/resume.md) | The next eligible action after reconciling the active checkout and restrictions. |
| What is holding us up? | `/prdkit-status` · [status](../../workflows/status.md) | Progress toward the outcome, the limiting step, open decisions and known deployments. |
| Does it fit? | [Review and close](../../workflows/review.md) | Independent judgment against the starting contract, evidence gaps and recoverable history. |
| How do we keep it readable? | [Compaction](../../workflows/compact.md) | Short current summaries without losing live obligations, reasons or past references. |

## Set up the project and check compliance

- **Customization:** `/prdkit-configure` uses [configuration](../../workflows/configure.md)
  to adapt policy and capabilities. [Settings](../parts/p7-settings.md) maps each
  family of options to its effect. [Adoption](../parts/p4-adoption.md) covers
  installation, upgrades and recovery.
- **Local checks:** `/prdkit-doctor` runs [diagnostics](../../workflows/doctor.md).
  Check scope, spec links, installation and record integrity locally. The
  [reviewer](../parts/p3-review.md) judges whether the actual change complies.
- **Continuous integration:** [CI and compliance](../parts/p6-compliance.md)
  connects project checks to the work they prove and distinguishes consumer
  workflows from the kit’s own build and release checks.
- **Connected delivery:** the [GitHub adapter](../parts/p5-github.md) adds live PR
  evidence, policy checks, review dispatch and optional protected delivery.
  [Linked repositories](data.md#one-product-across-repositories) can share intent
  while retaining separate approval authority.

## One decision across the workflows

Consider [rescheduling](../product/journeys/j-05-design.md). Discovery exposes a
gap: the calendar shows alternatives but nobody owns confirmation. Planning makes
the reservation contract a prerequisite for the new screen. The project can require
an independent design review and a test for a lost slot. A reviewer can still reject
a misleading confirmation message even if that test passes. After delivery, calls
about uncertain bookings test the product assumption rather than the build.
