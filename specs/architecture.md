# Product-Kit architecture

**Inherits**: none

The durable output is the software project’s own specification. Product-Kit supplies
agent workflows to develop it and local tools to read, check and change it with the code.

## Shape

```mermaid
flowchart LR
  Team([Product team]) -->|problems and decisions| P1["P1 Intent and planning"]
  P1 <-->|clarify and revise| Spec[(Project spec)]
  P1 --> D["P1.1 Design"]
  D -->|journeys and contracts| P2["P2 Change lifecycle"]
  P2 -->|spec and code together| P3["P3 Review and evidence"]
  Spec -->|original promises| P3
  P3 -->|findings and gaps| Team
  P4["P4 Adoption"] -->|project defaults| P7["P7 Settings"]
  P7 -->|policy| P3
  P7 -->|project checks| P6["P6 CI and compliance"]
  P6 -->|check results| P3
  P5["P5 GitHub adapter"] <-->|optional host evidence| P6
  P5 <--> GH([GitHub])
```

The [spec and ownership model](architecture/data.md) connects product, design
and part guarantees. The [capability map](architecture/operations.md) shows which
workflows use them, from local planning to protected delivery.

## Parts

| Part | What it is | Why it exists | Components | Maturity | Spec |
|------|------------|---------------|------------|----------|------|
| P1 Intent and planning | Agent operations | J-01, J-02, J-03: choose direction (R-01, R-02, R-07, R-08, Q-01) | discovery, planning, learning | hypothesis | [Intent](parts/p1-intent.md) |
| P1.1 Design | Design specs | J-01, J-05: connect experience to parts (R-01, R-07, R-09) | architecture, UI, decisions | hypothesis | [Design](parts/p1.1-design.md) |
| P2 Change lifecycle | Local helpers | J-02, J-03: keep promises and work in sync (R-03, R-07, Q-03) | readers, worktrees, doctor, history | hypothesis | [Changes](parts/p2-changes.md) |
| P3 Review and evidence | Review tools | J-02, J-03, J-06: check fit (R-04, R-07, R-11) | packages, reports, policy | hypothesis | [Review](parts/p3-review.md) |
| P4 Adoption | Owner guidance and installer | J-04: assess fit and preserve project decisions (R-05, R-06, R-13, Q-01, Q-02) | choices, mapping, manifest, upgrades, probes | hypothesis | [Adoption](parts/p4-adoption.md) |
| P5 GitHub adapter | Optional host integration | J-04, J-06: verify live evidence (R-10, R-12) | onboarding, reviews, landing | hypothesis | [GitHub](parts/p5-github.md) |
| P6 CI and compliance | Checks and workflows | J-02, J-04, J-06: explain gate results (R-04, R-11, R-12) | diagnostics, gates, CI | hypothesis | [Checks](parts/p6-compliance.md) |
| P7 Settings | Project policy and capabilities | J-04, J-06: adapt to the team (R-02, R-05, R-10) | memory, projections | hypothesis | [Settings](parts/p7-settings.md) |

## Core loop

```mermaid
sequenceDiagram
  actor T as Product team
  T->>P1: Which customer problem should we solve next?
  P1-->>T: Journeys, affected parts, alternatives and unknowns
  T->>P1: Choose direction
  P1->>P2: Scope work against the design and name success criteria
  P2->>P3: Propose spec, code and tests
  P3->>P6: Which obligations have evidence?
  opt GitHub integration
    P6->>P5: Verify the current revision, reviews and checks
    P5-->>P6: Live evidence or gaps
  end
  P6-->>P3: Results under project policy
  P3-->>T: Evidence and unresolved risks
  T->>P1: What did customers experience after delivery?
  P1-->>T: Keep the direction, reconsider it or seek more evidence
```

The arrows show responsibility and information flow. Agents follow Markdown
playbooks and invoke helpers; the parts need no running Product-Kit service.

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
