# P7 Settings

**What it is**: Project-owned configuration and optional agent definitions · **Maturity**: hypothesis
**Code**: `workflows/configure.md`, `templates/`, `scripts/render-agents.sh`

## Why it exists

Two teams can use the same product model while requiring different reviews,
working in different environments and granting different permissions. A maintainer
needs to know which rule won and what a proposed change to it would affect.
See [adoption](../product/journeys/j-04-adoption.md).

## Components

### Project policy

- **P7.I-01 Keep authority explicit**: the [constitution](../../templates/constitution-template.md)
  names the intent owner, action permissions, principles, rigor, commands and
  additional checks. The owner chooses `light` or `full`. Full rigor requires
  independent review for substantive changes and makes medium findings blocking.
  Assigning a capability never grants authority to use it. Enforced by: owner review.
  The constitution can [pin detailed rules](../../docs/customization.md#binding-policies)
  by path and hash. They have equal authority, unlike ordinary links. Conflicts
  go to the owner. Every change to a rule needs constitution review. Enforced by:
  `tests/test_binding_policies.sh` for pins and tier routing; owner review for intent.
- **P7.B-01 Explain a configuration change**: identify affected open work,
  the source of the effective rule and when it changes. Check for drift after
  authorized edits. Test: `tests/test_diagnostics_inventory.sh` for reported
  settings; owner review for consequences.

### Settings by decision

In an installed project, `.prdkit/memory/` holds `constitution.md` for policy,
`agents.md` for capabilities and `config.md` for [optional settings](../../templates/config-template.md).
New installations default to the GitHub adapter. This does not select reviewers:
the online gate needs explicit trusted identities. Choose `--host none` for local work.
The [source workflow](../../docs/self-hosting.md#develop-in-a-standalone-clone)
supports only ID length, layer floors and T0 paths in `memory/config.md`.

| Decision | Settings and effect |
|----------|---------------------|
| How do we identify work? | Numbered by default. `change-code-length` opts new changes into topic-first IDs after the default branch adopts it. Existing IDs remain valid. |
| What needs shortening? | `context-budget-bytes`, `inbox-budget-lines` and `inbox-item-budget-lines` govern context, queue and individual question budgets. |
| When should we revisit an open record? | `record-max-age-days` and `record-max-merged-prs` enable threshold advisories, not automatic closure. |
| Which kit should be installed? | `adoption-pin`, `adoption-manifest-sha256` and `adoption-source` describe the expected revision, manifest and source location. |
| Do we need merge groups? | `merge-mode: direct` omits the queue worker; `queue` is the default. [Render and re-pin](../../docs/ci-gates.md#direct-required-workflow-recipe) the matching workflow. |
| Where is review policy applied? | `review-host` selects gate policy, not the installed adapter. `review-integration-branches` allows additional trusted integration targets. |
| Who counts as a reviewer? | `review-owner`, `review-publishers` and `review-lenses` identify eligible accounts and map named perspectives. One account may cover several lenses. The PR author cannot count; an owner cannot double as the independent publisher. |
| How much review is required? | `review-t0-paths` limits documentation eligibility. `review-layer-floors` and `review-path-policy` can raise minimum tiers or require particular lenses. |
| Can an earlier approval count? | `owner-approval` and `publisher-approval` default to `exact-head`. See [exceptions and opt-ins](../../workflows/review.md#approval-carry), including the closing-parent rule. |

Three optional files in `.prdkit/memory/` govern hosted checks and integration:

- [`review-checks.json`](../../docs/review-packages.md#path-to-check-map) maps
  changed paths to checks. The legacy map supplies evidence; the trusted v2 map
  binds check names to Apps for enforcement.
- [`review-onboarding.json`](../../docs/ci-gates.md#review-onboarding) describes
  unconditional required checks. Version 2 can also declare rulesets, target,
  bypass expectations, registered workflow and producers for host comparison.
- [`review-merge.json`](../../docs/base-merges.md#governance-paths) on the trusted
  default branch defines governance paths for base comparison and approval carry.
  Version 2 separates trust from policy. Doctor checks proposed settings.
  Creating a required merge with the kit needs an explicit lead identity in it;
  the helper never falls back to the operator’s Git identity.

### Agents and harnesses

- **P7.B-02 Adapt a role to a harness**: the [registry](../../templates/agents-template.md)
  assigns capabilities and reviewer roles. With `agent-tiers`, [neutral definitions](../../templates/agent-definition-template.md)
  name tiers and skills. The [renderer](../../docs/agent-lifecycle.md) resolves the
  tier map, shared baseline and local overrides into Claude Code and OpenCode files.
  It can explain resolution and check generated fields for drift.
  Test: `tests/test_agent_tiers.sh` and `tests/test_agent_skills.sh`.

[Tier policy](../../docs/customization.md#agent-tier-map) can exclude models.
[Projection settings](../../docs/customization.md#optional-projection-settings)
cover effort, tools, permissions and prompt additions.
[Skill settings](../../docs/customization.md#optional-skill-projection) locate
definitions and check declared needs. A generated file does not establish that
the harness loaded it or a capability is available at runtime.

## Interfaces

[P4](p4-adoption.md) records the host, harnesses, copy or link mode, optional
subsystems and linked spec root in the installation manifest. Project templates
can change presentation while preserving the record and ID contracts. [P3](p3-review.md)
and [P6](p6-compliance.md) evaluate under trusted committed policy, not proposed
replacement rules. [P5](p5-github.md) compares host configuration separately.

## Failure

Report invalid or ambiguous settings rather than inferring approval. Changing a
setting in a PR cannot lower the obligations of that same PR. An installed version
or a rendered agent file cannot establish effective host protection.

## Left open

Choose optional settings to fit the project. Document overrides where they are
made and confirm material choices with the owner.
