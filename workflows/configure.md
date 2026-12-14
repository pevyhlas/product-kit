# Configuration

To change installation mode, preview `init.sh --check --host <mode>` and, with project
authorization, run `init.sh --upgrade --host <mode>` from a clean checkout. The mode is
`none` or `github`; `review-host:` in project policy is a GitHub gate setting, not the installer selector.

**Inputs**: the requested policy or capability change, existing project files.
**Writes**: files under `.prdkit/memory/`, optional `.prdkit/agents/` definitions.
**Result**: the applied change and its effect on open changes.

Edit `.prdkit/memory/constitution.md` as the owner directs, explaining a material change's effect
on open changes first; a configuration edit never grants itself authority. `agents.md` maps
capabilities to agents or humans. Optional neutral definitions
(`.prdkit/templates/agent-definition-template.md`) name a tier, never a model; render projections
with `.prdkit/scripts/bash/render-agents.sh` and `--check`, never by hand. Both install with
`init.sh --upgrade --with agent-tiers`; propose that to the owner first when they are missing. `config.md` holds
optional settings. Run doctor afterward.

## Change IDs

When setting up a project, show the owner the current naming mode and the proposed
`change-code-length` in the configuration choices. Leave it unset for numbered changes.
For independent clones, suggest **2** for a small project, **3** for medium and **4** for
large. Longer codes make short lookups less ambiguous; the whole ID identifies a change.

Upgrade every reader first, including any receiving repositories, pinned launchers and
local title or history parsers. To enable topic-first IDs, commit one line such as
`- change-code-length: 3` in `## Configuration` of `.prdkit/memory/config.md` on the
default branch. GitHub installations read the local `origin/HEAD` mapping; `host: none`
uses local `main` or `master`. Without a mapped default, allocation stays numbered.
Changing the length (2–6) or removing the setting affects only new changes.
