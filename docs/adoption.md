# Adopting an existing product

[Check fit](../specs/product/journeys/j-04-adoption.md) · [Choose review and CI](choose-review-and-ci.md)

## Spec only

Try one decision before tracking changes. From your project’s Git root (at least
one commit, no `specs/` or `.prdkit/`), use a separate, trusted checkout of this
revision. You need Bash and Git, no agent, host account or CI.

```bash
kit=/path/to/product-kit
bash "$kit/scripts/start/spec-only.sh" init
# Edit specs/SPEC.md, then:
bash "$kit/scripts/start/spec-only.sh" check
```

Replace the prompts and remove the template instructions. Name a journey,
what must survive failure, the responsible part and why you rejected an
alternative. Keep assumptions distinct from owner decisions. For example:

```markdown
- **J-01 Reschedule** (hypothesis): A customer compares times while still booked.
- **R-01 Keep the booking** (hypothesis): If the new slot goes, keep the old one (J-01).
```

`check` reads the single file for leftover prompts, a current journey, duplicate
or undefined IDs, lifecycle conflicts and the [reading budget](../workflows/spec.md#budgets).
Review the meaning yourself. Commit the spec in your project. To stop, simply
stop using the external checkout; your Markdown and its history stay put.

## Add tracked delivery

When you need bounded changes and handoffs, keep `specs/SPEC.md` and follow
[local setup](getting-started.md#local-setup) (`--host none`) or
[GitHub setup](getting-started.md#github-setup) (`--host github`). This is a
first install. Review the diff for preserved decisions and IDs. Use installed
doctor from then on. With a committed submodule pin and installation, verify
[against that source](ci-gates.md#strict-pinned-source-installation-proof).
Host integration and required gates are separate choices. Spec-only checks
never replace a gate or switch an installed project back.

Install the kit and run `/prdkit-init`. Existing code is a baseline, not a request to rewrite
the product. The agent infers commands, structure and present behavior; it asks for purpose,
authority and uncertain product choices, and preserves the project's own policy and documents.

Start thin. The first `specs/product.md` states what is true now; inferred intent is
`hypothesis`, and code establishes observed behavior, not product purpose. `specs/architecture.md`
lists every part, but a part file is written only where real obligations exist; other parts
link their existing document as `legacy` until a change first touches them. A part has one
authority: its part file or its legacy document. Where existing documents contradict each
other or the code, the agent does not pick: it adds an inbox question citing both sources.

Then work in changes against what already works. Spec lines are added in the PR whose code
and tests realize them, so the spec grows only where it narrows real choices.

Long-lived consumers can check the adoption contract mechanically with the installed
[CI gates](ci-gates.md): the pinned kit revision, manifest and command surface
(`check-adoption.sh`), and optionally `doctor.sh --strict`.

Land the initial review policy under your existing protections before requiring the
[review gate](ci-gates.md#review-check--check-reviewsh), which fails if the default branch
has no valid policy. Later policy-changing PRs must pass under the current default-branch
policy; the new policy applies only after it lands there. A `--policy-ref` change takes
effect through the updated registered workflow, not from the PR diff.

## Retiring duplicate CI helpers

Start with the slowest job that other jobs wait for. Pick one responsibility in that
job and compare its **pass and refusal** cases with the pinned kit on the same inputs.
For example, a review workflow should accept the approved head and block that same
head after dismissal. A matching green result alone would miss the second case.

| Local helper to replace | Kit support | Keep in the project |
|---|---|---|
| Verify installed files and command links | [Pinned-source proof](ci-gates.md#strict-pinned-source-installation-proof): from a trusted checkout, use `check-adoption.sh --head SHA --json` to check committed blobs, Git modes and link text. Use `check-adoption.sh --require-source --json` without `--head` to verify worktree files and the bytes live command links serve. | Make the pinned objects available. Check customized content, permitted models and project policy. Run the default adoption check too if you rely on its tier checks. |
| Check changed records for review notes, completed tasks and oversized State sections | [Changed-record check](ci-gates.md#check-changed-records) with `record_signals.py diff BASE HEAD` | Choose the commits, State budget and task pointer policy. Check local record types outside `specs/changes/*.md` separately. |
| Describe GitHub protections, plan a re-pin and check the result | [Review onboarding](ci-gates.md#review-onboarding) and [paused direct setup](github-setup.md) | The owner controls access, pauses writers, applies or restores settings and retains the receipts. Keep queue-specific procedures. |
| Evaluate reviews and identify the workflow and job behind a check | [Trusted review launcher](ci-gates.md#trusted-all-pr-execution--check-pr-reviewsh) and [v2 producer proof](ci-gates.md#verify-the-producer-for-a-reviewed-head-or-group) | Declare producer inputs, run builds and data verifiers, and publish results. Keep project-specific dependency discovery and independent review submission. |
| Reconstruct a queue group for CI | [Bind, materialize and recheck](ci-gates.md#share-the-group-binding-with-ci-producers) with `merge_queue.py` | Run the jobs for that group, require the final recheck, and manage queue admission and recovery. |
| Refresh review and submit a direct squash | [Review refresh and direct landing](../workflows/review.md#github-required-workflow-refresh-and-land) with `review-delivery.sh` | Prove consumption on a protected pilot before enabling the worker. Keep the final manual refresh and merge authorization. Use direct landing only on a verified registration with no bypass or queue. |

Keep native builds, releases, deployments and product-specific checks. For example,
`doctor.sh --strict` reports current findings; it cannot replace a policy that compares
two revisions and allows only previously recorded exceptions.

**Switch the caller first.** Compare read-only results while the existing gate still
protects the branch. Keep one writer for each operation. Once the replacement is
required and both outcomes have been verified, remove the old caller, its copied
implementation and the tests that only repeat the kit's decision cases. Keep a small
integration test for your policy and wiring. Check scheduled jobs and recovery
instructions for other callers before deleting a helper.

**When another PR lands**, re-read the target and required checks on the reviewed
head. If the branch is still mergeable and the evidence is valid, keep that head.
Request a missing approval on its SHA. For a changed review, [refresh the registered
review workflow](ci-gates.md#refresh-the-required-verdict) rather than rebuilding the
product. Update the branch when a conflict, an enforced up-to-date rule or invalidated
source evidence requires it. A new head needs fresh evidence.

Compare similar PRs before and after the switch. Track time to the last required
check, time to merge, and total job minutes per merged PR. Count reruns on the same
head separately from builds on new sync commits. Count only jobs that actually ran:
a retry can display earlier successful jobs again. Record queue time separately so
a shorter wait for a runner does not look like a faster test.
