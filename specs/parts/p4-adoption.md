# P4 Adoption

**What it is**: Installer and compatibility checks · **Maturity**: hypothesis
**Code**: [installer mapping](../../scripts/install-lib.sh),
[verification](../../scripts/check-adoption.sh), [source tools](../../scripts/maintainer/)

## Why it exists

The project’s knowledge must outlive the particular version of the kit used to
write it. See [parts and journeys](../architecture.md#parts).

## Components

### Installation and upgrade

- **P4.I-01 Keep customization local**: upgrades must preserve project edits to
  templates, constitution and agent registry. Enforced by: `tests/test_init.sh`
  for templates and constitution; owner review against
  [project policy](../../memory/constitution.md#principle-iv--project-owned-customization).
- **P4.B-01 Check the installation**: distinguish surface checks from comparison
  against a specific source revision. Test: `tests/test_adoption_gate.sh` and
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

Report drift for resolution. When source verification is required, unavailable
source cannot establish a match. See [adoption](../product/journeys/j-04-adoption.md).

## Left open

Choose a supported harness and operating mode that fit the project’s environment.
