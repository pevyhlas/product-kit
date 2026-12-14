<!--
SYNC IMPACT REPORT
- Version change: 1.3.0 → 1.4.0 (2026-12-14): source-owned product intent,
  full review rigor and current runtime requirements. Supersedes the private layout.
- Prior (1.1.5 → 1.2.0, 2026-11-12):
- Principle III loses its retrospective-enrichment jq exception: the kit removes the execution
  ledger and the retrospective. The gh and jq exception for GitHub report checks is unchanged;
  the full test suite still requires jq.
- Prior (1.1.4 → 1.1.5, 2026-10-31):
- Owner-directed release versioning: small backward-compatible additions can use a patch;
  reserve minor bumps for larger compatible changes (issue #63).
- Prior (1.1.3 → 1.1.4, 2026-10-30):
- Extend Principle III's optional-tool exception to explicit GitHub report consistency checks
  using gh and jq. Core offline review checking retains Bash/Git-only operation.
- Prior (1.1.2 → 1.1.3, 2026-10-20):
- Clarification only: the kit's own `specs/` records are kept privately and are not part of
  this repository; Product Direction says so and the Product-Spec Structure section is removed.
  No principle changed.
- Prior (1.1.1 → 1.1.2, 2026-09-30): recorded the status of the kit's own targets. No
  principle changed.
- Prior (1.1.0 → 1.1.1, 2026-09-29): aligned the post-0.9.0 specs/ layout. No principle changed.
- Prior (1.0.0 → 1.1.0, 2026-09-12): owner-approved exception to Principle III — jq 1.6+
  for optional retrospective enrichment; full tests require jq.
-->

# Product-Kit Constitution

**Version**: 1.4.0
**Ratified**: 2026-06-02
**Last Amended**: 2026-12-14

> This is Product-Kit's *own* constitution — the principles governing the toolkit itself.
> It is meta: Product-Kit ships a generic `templates/constitution-template.md` for projects
> that adopt it. This file governs how Product-Kit is built and maintained.

## Project Identity

- **Name**: Product-Kit
- **Rigor**: full
- **Description**: A reusable, project-agnostic spec-driven-development command toolkit (`/prdkit-*`) installable into any software project.
- **Type**: Developer tooling (commands + templates + bootstrap scripts)
- **Mode**: developer tooling. Check both the scripts and the experience of people using them.

## Product Direction

The [product spec](../specs/product.md) and [architecture](../specs/architecture.md)
govern Product-Kit. Update them with the implementation when a promise changes.
Use [source development](../docs/self-hosting.md) for ordinary changes. Source review,
merge and release follow [CONTRIBUTING.md](../CONTRIBUTING.md).

## Tech Stack

<!-- Tech-stack summary. The internal plan operation preserves these managed markers. -->
<!-- PRDKIT-MANAGED:TECH-STACK:BEGIN -->
- **Languages**: Bash, Markdown, Python standard library
- **Frameworks/Runtimes**: Git and Bash, Python 3.11+ for selected helpers
- **Optional tools**: gh and jq for GitHub integration
- **Storage**: files on disk
- **Platform/Deploy**: consumed as a git submodule (`.product-kit`) on macOS and Linux
<!-- PRDKIT-MANAGED:TECH-STACK:END -->

## Commands

```bash
# Build
# (none — Product-Kit is not compiled)

# Tests
bash tests/run.sh        # bash test runner; requires jq 1.6+
```

## Test Personas

Owner, contributor, reviewer and maintainer. Automated fixtures verify mechanics;
real-agent trials and observed outcomes answer different questions.

## Principles

### Principle I — Project-agnostic by default

Commands, templates, and docs MUST NOT assume any specific language, framework, or domain.
Anything project-specific is read from the consuming project's `.prdkit/memory/constitution.md`
and `.prdkit/memory/agents.md`. Generic defaults apply when those are absent.

### Principle II — No project-private leakage

Source material may be harvested from real projects, but only ABSTRACTED patterns ship.
No proprietary domain content, secrets, internal URLs, or project-specific names appear in
Product-Kit. Examples MUST use neutral, generic subjects.

### Principle III — Minimal dependencies and portability

Keep the core offline change and structural review loop portable across macOS and Linux
with Bash, standard utilities and Git. Specialized evidence, diagnostics and integration
helpers may use the Python standard library. Offline checks must not depend on a network.
Missing optional tools MUST fail clearly when their mode is requested, and unavailable report
checks MUST NOT claim verified links.
No runtime package manager or compile step; the generator never installs dependencies.
The full test suite requires jq and Python.

### Principle IV — Project-owned customization

Installed projects own their copies of templates and memory files. Product-Kit upgrades
re-link commands but MUST NOT overwrite a project's templates, constitution, or agent registry.

### Principle V — Pluggable verification

Acceptance/walkthrough handling MUST support multiple backends (interactive, automated,
contract, golden-file) and MUST be skippable for non-user-facing projects, where the
constitution's principles serve as the acceptance criteria.

## Non-Negotiables

- **No leakage**: every shipped file passes a project-private content sweep.
- **Tests green before push**: the test runner and any validation scripts pass before pushing.
- **Generality**: a change that only makes sense for one project does not belong in Product-Kit.

## Governance

- **Amendment procedure**: edit this file directly (Product-Kit develops itself); version per below.
- **Versioning policy**: from 3.0.0 the kit stays on 3.x.y. MINOR = any breaking (incompatible
  workflow, command, policy or install) change; PATCH = everything else, including fixes,
  clarifications and backward-compatible additions. MAJOR moves only when the owner names a
  major reason, never for a routine breaking change. Owner direction, 2026-11-22. The release
  mechanics are in CONTRIBUTING.md, "Releases".
- **Compliance review**: changes are reviewed against these principles before merge.
