# P4 Adoption

**What it is**: Installer and compatibility checks · **Maturity**: hypothesis
**Code**: `scripts/start/spec-only.sh`, `scripts/install-lib.sh`, `scripts/check-adoption.sh`, `scripts/maintainer/`

## Why it exists

The project’s knowledge must outlive the particular version of the kit used to
write it. See [parts and journeys](../architecture.md#parts).

## Components

### Before installation

- **P4.B-05 Explain the adoption choice**: lead with [fit and cost](../product/journeys/j-04-adoption.md)
  and [review tradeoffs](../../docs/choose-review-and-ci.md). Link setup details
  instead of repeating them. Test: owner walkthrough of a one-off task, a
  recurring decision and a team that needs verified approvals.
- **P4.B-06 Start with the spec alone**: [check a single spec](../../docs/adoption.md#spec-only)
  offline without installing delivery tools. Keep it when leaving or adding tracking.
  This route cannot replace an installation, open work or a required check.
  Test: `tests/test_spec_only.sh`.

### Installation and upgrade

- **P4.B-07 Choose when to upgrade**: before moving a pin, compare the benefits,
  prerequisites and recovery limits across [skipped releases](../../docs/upgrade.md).
  Staying pinned needs no update check. Flag blockers and gaps in coverage.
  Test: `tests/test_upgrade_impact.sh`.
- **P4.B-03 Start with the project as it is**: [guided adoption](../../docs/adoption.md)
  can use existing behaviour and documents as a baseline. Each part keeps one
  authority, including a linked legacy description until replaced. Conflicting
  descriptions need a decision. Test: owner review.
- **P4.B-04 Fit the working environment**: select local or GitHub mode and
  [supported harnesses](../../docs/harnesses.md). Claude Code and OpenCode can
  use installed commands; other readers can use managed instructions and the
  same playbooks. Direct-only GitHub installs omit the queue worker. Copied and
  linked commands must resolve to the intended assets.
  Test: `tests/test_host_modes.sh` and `tests/test_init.sh`.

- **P4.I-01 Keep customization local**: upgrades must preserve project edits to
  templates, constitution and agent registry. Enforced by: `tests/test_init.sh`
  for templates and constitution; owner review against
  [project policy](../../memory/constitution.md#principle-iv--project-owned-customization).
- **P4.B-01 Check the installation**: distinguish surface checks from comparison
  against a specific source revision. Both check documents against the pins
  in the project's constitution. Test: `tests/test_binding_policies.sh`, `tests/test_adoption_gate.sh` and
  `tests/test_pinned_source.sh`.

### Source development

- **P4.B-02 Use source assets directly**: maintainers can exercise the change
  lifecycle in the kit’s own checkout without installing the kit into itself.
  Test: `tests/test_self_host.sh`.

## Interfaces

The installer maps generic operations and helpers into a project. Its manifest
describes the installation. The project owns its spec and policy. A separate
[consumer probe](../../docs/self-hosting.md#run-a-probe) checks what a candidate
actually installs, independently of source development.

## Failure

Preview drift before changing an installation. If an upgrade stops midway, retain
the recovery state and use the [same-source recovery procedure](../../docs/customization.md#interrupted-upgrades).
When source verification is required, unavailable source cannot establish a match.
See [adoption](../product/journeys/j-04-adoption.md).

## Left open

Choose a supported harness and operating mode that fit the project’s environment.
