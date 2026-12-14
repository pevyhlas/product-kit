# Product-Kit architecture

**Inherits**: none

The project repository holds the current product description, operating policy and work.
Agents read Markdown playbooks. Portable helpers derive status and check the parts that
can be verified mechanically. Git connects those decisions to the implementation.

## Parts

| Part | What it is | Why it exists | Components | Maturity | Spec |
|------|------------|---------------|------------|----------|------|
| P1 Intent and planning | Agent operations | J-01, J-03: record direction and resolve uncertainty (R-01, R-02, Q-01) | commands, workflows, templates | hypothesis | none yet |
| P2 Change lifecycle | Git and Markdown helpers | J-02, J-03: isolate and resume bounded work (R-03, Q-03) | readers, worktrees, doctor, history | hypothesis | none yet |
| P3 Review and evidence | Local checks and optional host integration | J-02, J-03: check the right revision under the right policy (R-04) | packages, checks, review adapters | hypothesis | none yet |
| P4 Adoption | Installer and verification | J-04: separate kit files and project decisions (R-05, R-06, Q-02) | mapping, manifest, upgrades, probes | hypothesis | none yet |

## Core loop

P1 turns direction into a bounded outcome. P2 creates an isolated worktree and a temporary
record in `specs/changes/`. The contributor edits the spec, code and tests together.
P3 reads committed inputs and collects review context. P2 replaces the finished record with
one history entry. P1 uses later observations to propose changes to direction.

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
