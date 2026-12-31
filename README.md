<div align="center">

# Product-Kit

### A living spec of what your software does for customers,<br>how its parts fit together and where it’s headed.

[![License: MIT](https://img.shields.io/badge/license-MIT-blue.svg)](LICENSE)
[![Version](https://img.shields.io/github/v/tag/pevyhlas/product-kit?label=version&color=informational)](CHANGELOG.md)
[![Status: experimental](https://img.shields.io/badge/status-experimental-orange.svg)](#status)

[Should we adopt it?](specs/product/journeys/j-04-adoption.md) · [Review and CI choices](docs/choose-review-and-ci.md) · [Quick start](#quick-start) · [Commands](#all-commands)

</div>

**Can we cancel a booking before searching for a better time?** It would simplify
the code. It would also leave the customer with nothing if the new slot disappears.

Product-Kit helps teams working with coding agents keep decisions like this in
the repository. The owner explains the promise. The agent connects it to the
design, updates the spec with the code and flags changes that put it at risk.

## Works for you?

**Try it** if you keep explaining the same decisions or different parts of the
product disagree. **Skip it** if a short brief and tests already do the job.
Budget time to correct the agent’s assumptions and review changes.

[Test one decision before committing](specs/product/journeys/j-04-adoption.md#try-one-decision)

## How it works

| Question | What the spec tells you |
|---|---|
| [What must customers be able to do?](specs/product/journeys/j-01-direction.md#example) | Compare times without losing their booking. |
| [Which parts make that possible?](specs/product/journeys/j-05-design.md) | The calendar offers alternatives. The reservation service confirms the switch. |
| [What should review catch?](specs/product/journeys/j-06-compliance.md) | A test for a successful switch misses the case where the new slot disappears. |
| [What should we build next?](specs/product/journeys/j-03-learning.md) | If customers still call to check their booking, clarify the confirmation before adding more search options. |

You keep one current [Markdown spec](#the-spec). Each [change](docs/feature-delivery.md)
puts the affected promises, implementation and tests in the same review.
Git keeps the history. Your team decides whether the result helped customers.

## Modes

- **[Spec only](docs/adoption.md#spec-only)**: draft and check one Markdown file
  without installation. Add tracked delivery later with either mode below.
- **Local** (`--host none`): track changes in Git without a code host. The kit checks
  structure and history; the project supplies approval evidence.
- **GitHub** (`--host github`, default): also verify reviews and checks for a
  specific PR revision. [Enforcement needs separate setup](docs/ci-gates.md#review-onboarding).

Keep your application tests. [Compare review costs](docs/choose-review-and-ci.md)
or see a [consumer CI example](docs/ci-gates.md#consumer-ci-example).

## Quick start

You need Git, Bash and an owner who can resolve product questions.
From your project root, ask your coding agent:

```text
Add https://github.com/pevyhlas/product-kit as a Git submodule at .product-kit,
pin it to v3.13.0 and run bash .product-kit/scripts/init.sh --host none.
Follow .prdkit/workflows/init.md to draft the spec from this project.
```

For GitHub, use `--host github` instead. For a fresh OpenCode-only install,
add `--harness opencode` to the installer command.

<details>
<summary>Install manually</summary>

```bash
git submodule add https://github.com/pevyhlas/product-kit .product-kit
git -C .product-kit checkout v3.13.0
bash .product-kit/scripts/init.sh --host none
```

Run `/prdkit-init`. See [offline setup](docs/getting-started.md#local-setup),
[agent options](docs/harnesses.md) and [optional agent tiers](docs/agent-lifecycle.md).

</details>

1. Answer `/prdkit-inbox` questions. Correct the draft, confirm who may act,
   then commit the installation, policy and spec before opening a change.
2. Try `/prdkit --explore Could we simplify rescheduling?` to compare options
   without edits. Use `/prdkit` with the outcome you choose.
3. Check `/prdkit-status` for blockers. Resume with `/prdkit continue`.

Use slash commands in Claude Code or OpenCode. With Codex or another
`AGENTS.md` reader, ask the agent to follow `.prdkit/workflows/protocol.md`.

<details>
<summary>What gets installed?</summary>

The installer adds commands or managed agent instructions, playbooks, templates,
helpers, project settings and an installation manifest. It leaves `specs/` to
your project. [Installer options](docs/harnesses.md) · [What upgrades preserve](docs/customization.md#ownership-on-upgrade)

</details>

<details>
<summary>Upgrade</summary>

Stay pinned or [preview a jump across releases](docs/upgrade.md) offline.
Read [breaking changes](CHANGELOG.md) for every intervening minor release first.
Before upgrading to 3.13.0, rename any `## Binding policies` heading used for
inline rules on the trusted branch. Keep the rules intact.

On a clean upgrade branch, replace `vX.Y.Z` with the selected tag:

```bash
git -C .product-kit fetch --tags && git -C .product-kit checkout vX.Y.Z
git add -- .product-kit
git commit -m "Pin Product-Kit vX.Y.Z"
bash .product-kit/scripts/init.sh --check
```

Expected drift can exit 1. [Inspect it](docs/customization.md#ownership-on-upgrade),
then run `bash .product-kit/scripts/init.sh --upgrade` from a clean, committed
checkout. For a gated upgrade PR, add the review record **after** installation.

</details>

## The spec

Start with `specs/SPEC.md` for a small product. As it grows, use
[`/prdkit-product split`](workflows/spec.md#split-a-growing-spec) to preview
short summaries linked to the detail each decision needs:

| Where | What belongs there |
|---|---|
| `specs/product.md` | Customers, journeys, promises, limits and direction |
| `specs/architecture.md` and optional `specs/design.md` | Parts, interactions, user experience and tradeoffs |
| `specs/parts/` | What each part guarantees, including failure cases |

[Example product](examples/request-service/specs/product.md) · [Example journey](examples/request-service/specs/product/journeys/j-01-get-a-request-handled.md) · [Spec layout](workflows/spec.md#layout) · [Several repositories](docs/getting-started.md#one-spec-across-repositories)

## All commands

| Command | Purpose |
|---|---|
| `/prdkit` | Ask a question, explore, plan, execute or resume a change |
| `/prdkit-init` | Adopt the kit and draft the first spec |
| `/prdkit-product` | Define or revise product direction in the owner’s words |
| `/prdkit-inbox` | Resolve open decisions and update the spec |
| `/prdkit-target` | Identify missing work and dependencies |
| `/prdkit-status` | Find progress, blockers and the next action |
| `/prdkit-learn` | Compare outcomes with expectations |
| `/prdkit-configure` | Set policy, capabilities and project settings |
| `/prdkit-doctor` | Diagnose installation and spec problems |

[Command reference](docs/commands.md) · [Capability map](specs/architecture/operations.md) · [Agent playbooks](workflows/README.md)

## FAQ

**Who writes the spec?** The agent drafts and maintains it. The owner corrects
intent. Anyone can edit the Markdown; without an agent, upkeep is yours.

**Can I pause a change?** Ask for a hold. It stays in force until the owner lifts it.

**What if my agent already manages worktrees?** Choose one tool to create them.
See [worktrees across harnesses](docs/harnesses.md#worktrees-across-harnesses).

## Learn more

[Getting started](docs/getting-started.md) · [Owner workflow](docs/human-workflow.md) · [Agent workflow](docs/agent-workflow.md) · [Customization](docs/customization.md) · [CI gates](docs/ci-gates.md) · [Adoption](docs/adoption.md)

## Status

**Experimental.** One maintainer, limited use across projects.
Read the [changelog](CHANGELOG.md) before upgrading.

## Contributing

Issues and draft PRs are welcome. Only the maintainer merges.
Run `bash tests/run.sh` with jq 1.6+ and Python 3.11+.

[Contributing](CONTRIBUTING.md) · [Agent evaluations](tests/evals/README.md) · [Security](SECURITY.md) · [Code of conduct](CODE_OF_CONDUCT.md)

## License

[MIT](LICENSE). Product-Kit originates from GitHub’s [Spec Kit](https://github.com/github/spec-kit).
See [third-party notices](THIRD_PARTY_NOTICES.md).
