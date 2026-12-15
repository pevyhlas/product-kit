<div align="center">

# Product-Kit

### A living spec of what your software does for customers,<br>how its parts fit together and where it’s headed.

[![License: MIT](https://img.shields.io/badge/license-MIT-blue.svg)](LICENSE)
[![Version](https://img.shields.io/github/v/tag/pevyhlas/product-kit?label=version&color=informational)](CHANGELOG.md)
[![Status: experimental](https://img.shields.io/badge/status-experimental-orange.svg)](#status)

<sub>Written for people. Kept current by agents.</sub>

<br>

[Compared](#compared) · [What each area gets](#what-each-area-gets) · [How it works](#how-it-works) · [Works for you?](#works-for-you) · [Quick start](#quick-start) · [FAQ](#faq)

</div>

<br>

Why does a booking service keep the original appointment until a replacement is confirmed? The code may tell you when it releases a slot. To decide whether to simplify that flow, you need to know why it exists: customers need to be able to look for a better time without risking the booking they have.

Product-Kit helps you clarify and maintain that kind of product knowledge. One spec in your repository connects customer problems to user journeys, the promises each part of the system must keep and the reasons behind your choices. Use it to decide what to build next. Your coding agent works from the spec and updates it alongside the code when those choices change.

See the [capability map](specs/architecture/operations.md) for design, delivery workflows, project settings, compliance checks and optional GitHub integration.

## Compared

|                          | No shared spec                        | [Spec Kit](https://github.com/github/spec-kit) (spec-driven development)            | Product-Kit                                                                  |
| ------------------------ | ------------------------------------- | ------------------------------------------------------------------------------------ | ---------------------------------------------------------------------------- |
| **The spec's job**       | —                                     | Drive the build: spec → plan → tasks → code                                          | Give direction; code and tests stay the exact implementation                 |
| **Scope**                | —                                     | One feature at a time, under a project constitution                                  | The whole product, from user journeys to the system's parts                  |
| **After a change ships** | Docs get updated if someone remembers | The team's choice: keep the feature folder as history, or edit the spec and regenerate plan and tasks | The spec changes in the same pull request; the change leaves one log line |
| **Finished means**       | The team's judgment                   | Converge reports no gaps against the feature's spec                                  | Evidence: a version, an environment and a run                                |
| **Your role**            | Explain the context to each session   | Review each step's output before the next                                            | Answer the questions that change the outcome                                 |

<sub>Spec Kit compared as of 2026-10-22.</sub>

## What each area gets

|                 |                                                                                                                          |
| --------------- | ------------------------------------------------------------------------------------------------------------------------ |
| **Leadership**  | ✅ One page on what the product is, who it's for and the bet behind it, including the signal that would prove the bet wrong. |
| **Product**     | ✅ Direction kept in your own words. Questions come back only when the answer changes the outcome, each with options and a recommendation. After release, outcomes can be checked against the bet. |
| **Engineering** | ✅ Architecture and decisions, with the alternatives that were rejected, in one place. Spec, code and tests change in one pull request, with review sized to risk. |
| **QA**          | ✅ User journeys with scenarios, variations and success criteria. Tests cite the IDs they prove; done needs evidence.     |
| **Agents**      | ✅ Short, current context to work from, and written rules on what they may do.                                           |
| **Design**      | ✅ Optional one-page UI spec for the owner's direction, composition, copy and lasting decisions.                          |

## How it works

Product/programme planning discovers features from intent **and** architecture/design together.
Ready work follows a temporary plan → tasks → analyze → implement → verify flow. Useful context
and evidence stay on the same PR; execution scratch is discarded. Later runtime findings become
ordinary fix work, not cleanup PRs. See [feature delivery](docs/feature-delivery.md).

```mermaid
flowchart LR
    Y([Product owner]) -->|direction| A{"Agent reads<br/>spec + code"}
    A -->|decision that matters| Q["Question with options,<br/>a recommendation<br/>and a default"]
    Q --> Y
    A -->|bounded work| C["Change, in its own<br/>workspace"]
    C --> P["One pull request:<br/>spec + code + tests"]
    P --> R["Independent review,<br/>sized to risk"]
    R --> E["Acceptance<br/>with evidence"]
    E --> L["Change closes,<br/>one line in the log"]
```

```text
You:    Users need to see which requests need their attention.
Agent:  Individual users or team coordinators? I recommend individuals and will assume that
        if you don't answer.
You:    Individuals.
Agent:  Change 012 adds requirement R-04 with the code. Acceptance A1 passes on staging
        (rev 3f2c1ab, run link); live usefulness is still unmeasured.
```

1. **Narrow, don't compile.** The spec rules out expensive wrong choices and never aims to be complete; code and tests are the exact implementation.
2. **Journeys first.** Every requirement and every part of the architecture names the user journeys it serves.
3. **People own intent.** The agent asks with a recommendation and a default, keeps answers verbatim, and never grants itself more scope, attempts or permission.
4. **Evidence or unknown.** "Done" names a revision, an environment and a run; without them a claim stays unknown.
5. **Short by design.** Every file has a reading budget and a place to grow. The spec explains the system; git, pull requests and CI explain the work.

## Works for you?

|                            |                                                                                                       |
| -------------------------- | ----------------------------------------------------------------------------------------------------- |
| **Cost**                   | ✅ Free (MIT)                                                                                         |
| **Setup**                  | ✅ Git, Bash and a named product owner                                                                |
| **Existing code**          | ✅ Starts from what's true today                                                                      |
| **Parallel work**          | ✅ Each change in its own worktree                                                                    |
| **Control**                | ✅ Written policy for merge, release, deploy and spend; review can be checked in CI                   |
| **Data**                   | ✅ Spec, changes, status and history stay in Git; no code-host account is required. GitHub can verify review and check evidence. |
| **Lock-in**                | ✅ Low: plain Markdown                                                                                |
| **Large products**         | ⚠️ Designed for it (layered spec, agents read only what a change touches), but proven on only a handful of projects |
| **Agents**                 | ⚠️ Installs for Claude Code, OpenCode, Codex and other `AGENTS.md` readers; [real-agent testing](docs/harnesses.md) is still limited |
| **Many repos**             | ⚠️ One spec per repo; a shared interface belongs to the repo that provides it                         |
| **Maturity**               | ⚠️ Experimental: 3.13.0, one maintainer                                                               |
| **Roadmap**                | ⚠️ Lifecycle stages (Idea → MVP → GA) and which journeys belong to each; no dates or timelines        |
| **Ticketing**              | ❌ Not a ticket tracker; the work itself lives in git, pull requests and CI                           |
| **One-off scripts**        | ❌ A spec costs more than it saves                                                                    |

**Try it:** pick one product and give it a few weeks. Install the kit, let the agent draft the spec, and have the owner correct it.

### Modes

- **Local (`--host none`)** works from prototypes onward. Open, review and close changes in
  local Git worktrees. Product-Kit checks committed structure, tier rules and history; the
  project owns acceptance and approval. No code host or network is needed for the kit's local loop.
- **GitHub (`--host github`, the default)** adds production-grade, host-verified review
  authority: exact-head check-run and App binding, approval origin and carry, and the trusted
  all-PR launcher. Use it when your integration policy depends on verified GitHub evidence.
  Products with code in several repositories can [share one spec](docs/getting-started.md#one-spec-across-repositories).

<br>

---

<div align="center">

### Setup and reference

</div>

## Quick start

**Requires** Git and Bash.

At install, choose `bash .product-kit/scripts/init.sh --host github` for hosted review
or `bash .product-kit/scripts/init.sh --host none` for local work. For a kit source already
available on disk, see [local setup](docs/getting-started.md#local-setup).

**1. Ask your agent to set it up.** From your project root, give your coding agent this:

```text
Add Product-Kit (https://github.com/pevyhlas/product-kit) to this repository as a git
submodule at .product-kit, pinned to tag v3.13.0, and run .product-kit/scripts/init.sh.
Then adopt it by following .prdkit/workflows/init.md.
```

The agent installs the kit, reads your repository, fills in the project constitution and writes a first spec of what is true now. Anything it inferred is marked `hypothesis`.

**2. Answer the inbox.** Run `/prdkit-inbox` to review questions one at a time, optionally by topic tag. Select an option or answer in your own words; you can also fill the answer field in `specs/inbox.md`. The agent incorporates the decision into the governing spec and gives you its destination before removing the question. Then read `specs/product.md` and `specs/architecture.md`, correct what's wrong, and commit. Changes start from the current commit, so commit before the first one.

**3. Work.**

| You type                      | The agent                                                              |
| ----------------------------- | ---------------------------------------------------------------------- |
| `/prdkit <outcome>`           | Routes it: answers from the spec, records direction, or opens a change |
| `/prdkit --explore <idea>`    | Discusses options; edits nothing                                       |
| `/prdkit --plan <outcome>`    | Records ready scope and a proportional execution plan, no code         |
| `/prdkit --execute <outcome>` | Runs the bounded change                                                |
| `/prdkit continue`            | Resumes from the change's State and the actual repository              |
| `/prdkit-status`              | Shows what's true now, in flight, live, held and waiting on the owner  |
| `/prdkit-inbox`               | Reviews questions by ID/tag and incorporates answers into the spec    |

```text
/prdkit Help define the first useful release of this product.
/prdkit --explore Would collaboration actually help our current users?
/prdkit Let users see their unresolved requests.
```

<details>
<summary><b>Install manually</b></summary>

<br>

```bash
git submodule add https://github.com/pevyhlas/product-kit .product-kit
git -C .product-kit checkout v3.13.0
bash .product-kit/scripts/init.sh
```

Then run `/prdkit-init` in your agent session.

</details>

<details>
<summary><b>Choose your agent harness</b></summary>

<br>

```bash
bash .product-kit/scripts/init.sh --harness claude,opencode
```

| `--harness`        | Installs                                                |
| ------------------ | ------------------------------------------------------- |
| `claude`           | `/prdkit-*` commands in `.claude/commands/`             |
| `opencode`         | `/prdkit-*` commands in `.opencode/commands/`           |
| `codex` / `agents` | A managed `AGENTS.md` section pointing to the playbooks |
| `all`              | All of the above                                        |

A fresh install defaults to `claude` + `agents`, and adds `opencode` or `codex` when the project already uses them. With no slash commands at all, ask the agent to read `.prdkit/workflows/protocol.md`. See [harness support](docs/harnesses.md) for what is tested.

Optional subsystems install only on request. `--with agent-tiers` adds tier-based agent definitions and their renderer ([agent lifecycle](docs/agent-lifecycle.md)); later upgrades keep the choice, and a project that already has agent definitions keeps them without the flag. `--without agent-tiers` drops them.

</details>

<details>
<summary><b>What the installer adds to your repo</b></summary>

<br>

| Path | Contents |
| --- | --- |
| `.claude/commands/`, `.opencode/commands/` | `/prdkit-*` commands (copied; `--symlink` to link them into the kit instead) |
| `AGENTS.md` | A section between markers; your own text is never touched |
| `.prdkit/workflows/` | Neutral playbooks every agent can follow |
| `.prdkit/templates/`, `.prdkit/scripts/bash/` | Spec templates and helper scripts |
| `.prdkit/memory/` | Your settings: `constitution.md`, `agents.md`, `config.md` |
| `.prdkit/.manifest` | Version, harnesses, optional subsystems and file hashes, so upgrades know what you edited |
| `.gitignore` | `.prdkit/cache/` and `.worktrees/` for local data |

`specs/` is yours. The installer never creates or edits anything there.

</details>

<details>
<summary><b>CI gates and review tiers</b></summary>

<br>

```bash
bash .prdkit/scripts/bash/check-adoption.sh    # pinned kit version and install integrity
bash .prdkit/scripts/bash/doctor.sh --strict   # spec integrity, reading budgets, agent context size
```

`check-review.sh --pr <url>` checks the exact PR head: no approval at T0, an independent
publisher at T1–T3, and a separate owner approval at T3. The online gate requires `gh` and `jq` at every
tier. Local structure is only a preview. T3 owners approve the `exact-head` by default.
Trusted default-branch policy can also allow [approval carry](docs/ci-gates.md#per-pr-owner-approval):
`exact-head-opt-in` lets an owner carry approval on one PR with an unedited `owner-approval: carry`
conversation comment. Editing or deleting the comment removes that opt-in; a later change request
or dismissed review by that owner also ends it.
`per-pr` allows carry on every PR for pre-production stages. Separately, `publisher-approval: diff-carry`
lets publisher and lens approvals carry when the gate verifies that the PR diff is unchanged.
If the range includes a merge, only a [proven base merge](docs/base-merges.md) directly
on the reviewed commit qualifies. A later commit requires fresh approval.
See [CI gates](docs/ci-gates.md), including the optional
[review onboarding plan and GitHub settings readback](docs/ci-gates.md#review-onboarding).
If your project already runs these checks, see [Retiring duplicate CI helpers](docs/adoption.md#retiring-duplicate-ci-helpers).
The tier governs the review work in addition to this host check:

| Tier | When                                           | Independent reviewers        |
| ---- | ---------------------------------------------- | ---------------------------- |
| T0   | Docs only (trusted `review-t0-paths`)          | None                         |
| T1   | Inside one part, no interface change           | 1                            |
| T2   | Several parts, an interface, security or data  | 1 per applicable concern     |
| T3   | Product (L0) edit or architecture one-way door | Design review plus the owner |

</details>

<details>
<summary><b>Upgrade</b></summary>

<br>

Read the [breaking changes](CHANGELOG.md) for every intervening minor release
before changing the pin. For 3.13.0, first rename any `## Binding policies`
heading used for inline rules on the trusted branch. Keep the rules intact.

On a clean upgrade branch in the consumer repo:

```bash
git -C .product-kit fetch --tags && git -C .product-kit checkout vX.Y.Z
git add -- .product-kit
git commit -m "Pin Product-Kit vX.Y.Z"
bash .product-kit/scripts/init.sh --check     # read-only; expected drift can exit 1
```

Replace `vX.Y.Z` with the selected tag. Inspect the drift, then run
`bash .product-kit/scripts/init.sh --upgrade` from a clean, committed checkout.
Retired files whose contents still match the install manifest are removed. Retired files with
content edits, foreign symlinks, directories, and retired memory files are kept and listed for
manual follow-up. If sparse checkout excludes retired tracked paths, include them before upgrading.
Review any warnings about tracked references to removed files. Unsupported manifest formats still
need manual reconciliation. Kit-owned commands and scripts that the kit still ships are refreshed
if unmodified; customized managed files that would be overwritten block the upgrade. Project-owned
edits are kept and the installer never touches `specs/`. For a gated upgrade PR, add its numbered
review record **after** installation.
Each [CHANGELOG](CHANGELOG.md) entry says what else to do.

</details>

## The spec

One spec in three levels, each opening with a one-page summary that links its detail:

```text
L0  specs/product.md            one page: stage, pains, personas, core loop, journeys, the bet
    specs/product/journeys/     one file per journey (J): who, intent, scenario, variations
    specs/product/*.md          requirements (R), qualities (Q), constraints (C), non-goals (N)
    specs/product/lifecycle.md  the stage now: Idea, Demo, MVP, previews, GA, Sunset, Retired
L1  specs/architecture.md       one page: diagram, parts and why, core loop, key decisions
    specs/architecture/         decisions (D) and topics: security, observability, data, ...
    specs/design.md             optional UI spec: direction, composition, copy, decisions
L2  specs/parts/<part>.md       one box: why it exists, components, behaviors, invariants
    code and tests              the exact implementation; tests cite the IDs they prove
```

Open changes live in `specs/changes/`, owner direction and open questions in `specs/inbox.md`,
and holds, waivers and deployments in `specs/records.md`. A small project can keep its canon
in one `specs/SPEC.md`. Closed changes go in tracked `.prdkit/history/log/<id>.md`, one line
each, folded into `.prdkit/history/log.md` at compaction. The spec never cites history.

<details>
<summary><b>Example: a product page and a journey</b> (from <a href="examples/request-service"><code>examples/request-service</code></a>)</summary>

<br>

`specs/product.md`, trimmed:

```markdown
# Request service

Requesters in one organization see their request's status and resolution
without chasing an operator.

**Stage**: Idea · next: MVP

## Problem

| Pain today                                 | Evidence | Solved by |
|--------------------------------------------|----------|-----------|
| No status after submitting                 | assumed  | J-01      |
| Operators answer the same update questions | assumed  | J-01      |

## What must be true

- A requester submits once and always sees the current status (R-01, Q-01).
- Only the requester and operators see the resolution (R-02).
- Sign-in is the organization's own (C-01); no routing rules or analytics yet (N-01).

## The bet

Requesters who can see status stop asking operators for updates.
Wrong if update requests do not fall after release.
```

`specs/product/journeys/j-01-get-a-request-handled.md`, trimmed:

```markdown
# J-01 Get a request handled (hypothesis, from: mvp)

**Who**: requester · **Area**: requests · **Surfaces**: web page

## Scenario
1. Submits a request: what they need and by when.
2. Sees it listed as received.
3. Checks back later and sees its status; an operator is on it.
4. Reads the resolution when it is resolved.

## Variations
- **Signed out**: signs in with the organization's account and lands back on the request.
- **Another requester's request**: sees nothing of it.

## Success
The requester gets the resolution without asking for an update.
```

</details>

## All commands

| Command             | Purpose                                                                        |
| ------------------- | ------------------------------------------------------------------------------ |
| `/prdkit`           | Turn a request into a change, continue an open change, or answer from the spec |
| `/prdkit-status`    | Generated view: true now, in flight, live, held, owner queue, longest pole     |
| `/prdkit-product`   | Shape or edit product intent (L0), with the owner's words quoted               |
| `/prdkit-target`    | Discover and plan work across product intent and design, with dependencies and gates |
| `/prdkit-learn`     | Evaluate outcomes against the thesis, qualities and hypotheses                 |
| `/prdkit-init`      | Adopt the kit in a project                     |
| `/prdkit-configure` | Constitution, action policy, capabilities and settings                         |
| `/prdkit-doctor`    | Read-only diagnosis of layout, budgets, IDs, records and agent context         |

Behind each command the agent follows a [playbook](workflows/README.md). See the [command reference](docs/commands.md) and the [agent workflow](docs/agent-workflow.md).

## FAQ

<details>
<summary><b>Do we need coding agents to use it?</b></summary>

<br>

The spec is plain Markdown that anyone can read and edit, and it's useful on its own. Keeping it current is the hard part, and Product-Kit is designed for agents to do that with every change. Without an agent you can still use the templates and the `status` and `doctor` scripts, but the upkeep is on you.

</details>

<details>
<summary><b>Does anyone have to write the spec by hand?</b></summary>

<br>

No. The agent drafts and maintains it; people answer questions and review the one-page summaries. Product-level edits quote the owner's own words.

</details>

<details>
<summary><b>Can we pause an agent mid-change?</b></summary>

<br>

Yes. Ask for a hold; it's recorded in `specs/records.md` and stays in force until the owner lifts it. `/prdkit continue` resumes later from the change's recorded state.

</details>

<details>
<summary><b>Our agents already manage worktrees (Claude Code, Codex, Cursor).</b></summary>

<br>

Pick one owner per change: the kit creates the worktree, or open changes with `--no-worktree` and let the agent tool handle isolation. See [worktrees across harnesses](docs/harnesses.md#worktrees-across-harnesses).

</details>

## Learn more

[Getting started](docs/getting-started.md) · [Human workflow](docs/human-workflow.md) · [Agent workflow](docs/agent-workflow.md) · [Commands](docs/commands.md) · [CI gates](docs/ci-gates.md) · [Harnesses](docs/harnesses.md) · [Customization](docs/customization.md) · [Adoption](docs/adoption.md) · [Example project](examples/request-service)

## Status

⚠️ **Experimental.** One maintainer builds Product-Kit and uses it on a handful of projects. Interfaces can change between releases; see the [CHANGELOG](CHANGELOG.md) for upgrade notes.

## Contributing

```bash
bash tests/run.sh
```

The tests need jq 1.6+; CI adds ShellCheck. [Behavioral evals](tests/evals/README.md) run real agents locally.

Issues and draft pull requests are welcome; only the maintainer merges. See [CONTRIBUTING.md](CONTRIBUTING.md), [SECURITY.md](SECURITY.md) and the [code of conduct](CODE_OF_CONDUCT.md).

## License

[MIT](LICENSE). Product-Kit originates from GitHub's [Spec Kit](https://github.com/github/spec-kit); its notice is in [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md).
