# Review, merge and closing

**Inputs**: a change with its acceptance results, record and diff, a PR in GitHub mode, the spec it
touches, the reviewers registered in `.prdkit/memory/agents.md`, and project policy.
**Writes**: the review package, reports, durable change evidence, any GitHub reviews and PR
context, the log entry (`.prdkit/history/log/<id>.md`) and the record's deletion.
**Result**: a closed change ready for authorized integration, review pending, or a recorded blocker.

Read this before dispatching review, merging or closing. [change.md](change.md) opens and builds
the change; the tier is in [protocol.md](protocol.md).

## Review

Check the gate's effective tier before dispatch. If the floor comes from an earlier revision
of another change record, inspect the named revision, raise the carrier's declaration if
needed and obtain the resulting tier's reviews.

For a GitHub change with explicit lens requirements, use the
[review dispatch procedure](https://github.com/pevyhlas/product-kit/blob/main/docs/review-dispatch.md)
to build the package and per-lens briefs together. Resolve every `UNATTRIBUTED`
commit and exclude all contributors before assigning a reviewer. Keep each
brief's expected digest outside reviewer write access.

Check task deletions against the delivery. A deleted task is delivered unless the PR description
or durable local change evidence lists it on a `Drops: <change-id> T004, T005` line. Do not check off, annotate
or log delivered tasks.

The reviewer is a fresh context that did not implement the change. Reviews are run by the worker,
not CI. Send `.prdkit/templates/review-prompt-template.md` with the full `diff.patch` first and
the verified `evidence/facts/summary.md` second, if available, then `index.md` under
**Review obligations**. If the index marks `obligations.md` required, read it next. The reviewer must check every listed obligation,
including full bound text, trusted policy and acceptance. A bounds inventory alone is not enough.
Judge the change against BASE's obligations and trusted default-branch policy. Check each proposed
or removed rule against the binding text, including BASE parent holds and cited obligations even
when HEAD drops those references. A proposed relaxation, including removal, is a finding
unless the change record justifies it and the owner approved it through the existing process:
see [Spec edits and Bounds](change.md#the-record) for owner quotes and conflict disposition. Do not
treat proposed acceptance or a candidate bounds inventory as an approved disposition.
If the index requires full context, the reviewer must read the indicated artifacts before a
verdict; otherwise open supporting files only to investigate a finding or resolve an obligation.
Make `specs/` readable at the head for targeted searches when possible. Never send only the
implementer's summary.
For a `spec-fit` review, add `.prdkit/templates/spec-fit-prompt-template.md` to the standard
prompt. Supply the approved record and any named parent's tasks and acceptance, including
earlier versions needed to review deleted work. Check that the returned header names
`Lens: spec-fit` before linting it.
Before dispatch, confirm the reviewer's allowed read paths, shell/network access and report channel;
without shell access, supply the captured `bounds.sh` output with its input revision/hashes.

For focused policy context, `.prdkit/scripts/bash/role-digest.sh <role>` extracts sections that
cite the role from working-tree policy and lists the input blobs. Use it as reading evidence,
not instead of trusted policy, the full source, or review approval.

Once per round at the exact head, run
`.prdkit/scripts/bash/facts.sh <change-id>` with the package's `--base` and `--head`.
In GitHub mode add `--pr <number>` when the PR number and host access are available. Use the verified facts
summary for the exact-head CI observation, including failures or **not collected**. Without
facts the index states that the package did not collect it. Do not turn missing optional CI
into a reviewer research question or infer a pass. Verify any required CI before relying on it.
Only after collection exits 0, verify the pair before attaching: `index.json` fields `change_id`,
`key.base` and `key.head` must match this round's ID and full base and head SHAs, and the SHA-256
of the raw index bytes must match the hash in `summary.md`. If they match, attach both files via
`--facts`. Before dispatch, repeat the change/range and SHA-256 checks on the copies at
`evidence/facts/summary.md` and `evidence/facts/index.json`. On refusal or mismatch, omit the facts,
never reuse the old cache, and use verified fallback evidence; rebuild without the facts if the
copied pair fails the check. Reviewers use the bound summary as authoritative for its captured
answers, not as a source of binding obligations. Open the verified index only for needed
detail. Commands marked `maintainer-rerun-only` record provenance; shell-less reviewers must
not try to run them. Facts are evidence, never a gate decision.
Rerun collection under the current mode before dispatch; an old hosted pair is not current
local evidence after a switch. CI may optionally recompute them with `facts.sh --verify`.
See `docs/review-packages.md` in the kit
source for details and `facts.sh --help` for attachment syntax.

For committed work run `.prdkit/scripts/bash/build-review-package.sh <change-id> <base> [head]`,
adding `--context <path>` for selected tracked canon/policy/record files and `--evidence <path>`
for completed local results. Ordinary attachments go directly under `evidence/`; locate their
final names and sources in `manifest.tsv`. `evidence/facts/` remains reserved. The helper checks
structural accessibility, not semantic completeness. Before dispatch, check the captured obligations
against any BASE and HEAD change records, relevant canon (including full bound bodies), and the
parents, citations, and dependencies at both revisions. Treat HEAD bounds as absent only when
the checked inventory is complete and a valid scope record exists or is recovered. Unavailable
bounds are a gap, not absence. If specs are added or removed, reconcile them against the other
revision.
Check trusted policy separately, along with required verification and prior findings. Put any
missing mandatory obligation or unresolved question inline in the dispatch prompt with its source
path.
For a claimed decision delivery below T3, attach the gate output and the exact trusted target
parent blob named by `decision_delivery` to **Review obligations**, with the bound task and its
cited acceptance evidence. Verify against the exact-head diff that the removed task was delivered,
no requirement or owner decision changed, and no escalation condition applies. Read the full Bounds,
Stays owner and Escalate if. A verified path envelope does not establish semantic fit. Block on an
unjustified lower tier or a deviation: cite the path or obligation and require a T3 declaration.
If required evidence is unavailable, name the gap and leave review pending. A raised Tier uses
ordinary T3 review.
Every result names its command, revision, environment, completion/exit status and limits; running
logs are not completed evidence. Copy required sibling/remote evidence into the
checkout first with original source provenance, then attach or place the package inside the
reviewer's actual access boundary. Verify access before a costly review round. For uncommitted
work send the tracked diff plus the untracked file contents, with their hashes, and include the
same obligation text and gaps inline in the prompt. Without a trustworthy package, review is
pending.

For spec edits, judge each line at its edited level: [Levels](spec.md#levels),
[What earns a line](spec.md#what-earns-a-line) and Left open ([Elements](spec.md#elements)).
Send those rules with the prompt. Snapshot the installed prompt and `.prdkit/workflows/spec.md`
with `--context` if the trusted copies are tracked at the reviewed head; otherwise attach both
at dispatch.
Use the `level` category for detail the edit adds at the wrong level or over budget.

In a spec-only change, apply the existing severities to contradictions with constraints, decisions
or non-goals; wrong or owner-unauthorized one-way doors; unobservable acceptance outcomes; missing
bounds; and facts given a second home. Requests for step logic, field-level schemas or test
procedures in L0–L2 or the change record are low (advisory); tag them `defer: implementing PR`.

Critical and high findings block, medium blocks under `Rigor: full`, low is advisory.
Record hygiene is non-blocking by default; only a contradiction with the live spec is a finding
against that spec obligation.

A failed tool run is not a product FAIL and an absent reviewer is not approval. Preserve each report
verbatim in the project's durable evidence location (on the PR in GitHub mode); the change record
will be deleted on close and the local cache is not its
durable public home. When the reviewer is configured in the tier map, prepare the header with
`.prdkit/scripts/bash/review-report.sh scaffold`. Keep the original scaffold and send a copy
and the format from `review-report.sh --help` with the prompt. Before publication, use
`review-report.sh lint --strict` with the trusted policy's `--rigor` and `--scaffold` pointing to
the saved original. If there is no tier map, send the format and lint without `--scaffold`.
Only the opening scaffold header supplies authoritative stamps; treat everything after it as
reviewer content, not as stamp metadata. Neither an optional standalone header nor a `lint` pass
without `--scaffold` verifies stamp values; only `--scaffold` against the coordinator's saved
original does.
Report lint is formatting evidence, not approval.

### GitHub evidence and submission

In GitHub mode, `.prdkit/scripts/bash/pr-state.sh` snapshots the PR and
`.prdkit/scripts/bash/ci-wait.sh <pr-number> --head <sha>` waits for that head's required
checks. Neither substitutes for the trusted review gate or confers merge authority. Reruns
are off by default; only opt in with operator-approved failure signatures.

Submit a normal GitHub pull request review under the reviewer’s own identity. Approve the
commit actually inspected, or request changes with the findings. When using the API, bind
`commit_id` to the reviewed SHA. Never pass credentials through the kit. For a focused
re-review, use `--since <previously-reviewed-head>` with the current trusted merge base;
inspect the fixes, prior findings and affected obligations with the full diff available.
Never dispatch a round with no source change just to regenerate a package. If a closing commit
needs a fresh approval, the reviewer can inspect the closing delta and approve the new SHA.

## Local review, closing and integration

When `.prdkit/.manifest` selects `host: none`, use the same review obligations and the
constitution's independent review and acceptance requirements. Keep reports, decisions, checks
and runtime unknowns in durable project evidence, bound to the exact reviewed commit and
environment. A structural pass verifies neither project approval nor acceptance.

Run `.prdkit/scripts/bash/check-review.sh <id>` and, after required acceptance and review pass
or the owner disposes of the change, `.prdkit/scripts/bash/close-change.sh <id> "<intent> — <IDs> — <disposition>"`.
For a custom local integration branch, pass `--base <branch>` to both. The close entry adds
the full reviewed pre-close commit; keep that commit reachable if the project needs the locator
to resolve. An optional `--pr` is display text only. T1–T3 report that the review minimum
was not host-verified. Use the effective tier and surface any path-policy warnings and
their reasons with project-owned review evidence. Follow the same task and change-level
disposition rules as below.

After authorized local integration, `cleanup-change.sh --closed` can remove eligible closed
worktrees. Run `check-delivery.sh --local-only --json` for a local handover and name the
preserved branch and commit. Any separate publishing, release or deployment needs its own authority.

## Approval and delegated delivery

Review spec edits at their edited level. The [tier policy](protocol.md#review-tiers) sets PR approval.
An approved T3 [spec-first record](change.md#spec-first-delivery-later) can delegate tasks to T1/T2
carriers under the [trusted gate and launcher](https://github.com/pevyhlas/product-kit/blob/main/docs/ci-gates.md#decision-delivery).
Merge it with `**Step**: specified` and `**Feature status**: pending` directly under `## State`, plus these sections once each:

```markdown
## Bounds

- Delivery paths: ["src/reporting/**","specs/parts/p2-reporting.md","tests/reporting/**"]
- Keep the existing retention limit.

## Stays owner

- Changes to the retention limit or the public contract.

## Escalate if

- Delivery requires a different retention guarantee.

## Tasks

- [ ] T003 Show the report timestamp; reporting checks.
```

Keep the prose constraints in Bounds alongside the JSON array. Each
[glob](https://github.com/pevyhlas/product-kit/blob/main/docs/ci-gates.md#trusted-path-policy) delegates every path it matches. Use visible,
top-level, unchecked task bullets with unique `T###` keys (optional scoped part prefix);
never reuse a key. Give each owner and escalation section a real bullet (`- None.` if applicable).

For each task, open a numbered T1/T2 carrier and use its ID for the branch and gate. Add one
exact header line such as `**Implements**: specs/changes/004-reporting.md#Tasks T003`, naming
the record on the same repository's target. Delete only that task row and set Feature status to
`in-progress` if tasks remain or `complete` if none do. Close the carrier normally; the
delegating record stays open at `complete` until a suitable T3 PR closes it. Any other edit,
including changing Step or setting status to `dropped` after owner disposition, needs separate
review at the record's tier. Deviations from the approved paths or decision require T3 review.
Feature status tracks progress; review and acceptance still need their own evidence.

While tasks remain, `doctor.sh` lists advisory readiness rows even under `--strict`: reasons the
gate would refuse the record, a missing or placeholder Intent, a Spec edits table without a row,
or a task with no check after its last semicolon. Missing or invalid Feature status is also
informational. Review decides whether more spec decisions are needed. Recheck against the
intended target before integration; if progress changed, sync and recalculate the deletion and status.

## Merge

The remaining merge and PR steps apply in GitHub mode.

Apply the same tier minimums as 2.x to the current PR head. T0 needs no positive review;
the live gate must still pass. At T1–T3 obtain an `APPROVED` review from at least one
independent `review-publishers` account on the exact head by default. At T3 also obtain `APPROVED`
from a `review-owner` on the exact head by default (`owner-approval: exact-head`, also
when unset).
An account in both lists counts only as owner, and the PR author counts for neither role.
At every tier, the live gate also requires successful exact-head check runs from the bound
GitHub Apps when the trusted policy commit enables a version 2 `.prdkit/memory/review-checks.json`.
Inspect `path_checks` in the gate output for the run state and the paths requiring it.
These are minimums; cover every applicable concern in the review. For exact-head approval,
only the latest submitted review by that account on the current SHA counts. A review that GitHub
moved to a new head after a base update counts on the commit it was given on (`reviews_repointed`).
Ask for a fresh review at the current head unless the live gate verifies carry. As in 2.x, a push does
not clear objections: stop at every tier for an outstanding `CHANGES_REQUESTED` on any
commit of this PR. Address the finding and ask the same reviewer for a later qualifying
approval. A comment or someone else’s approval cannot clear it. If an owner/maintainer
dismisses the objection on GitHub, they must dismiss that specific review. Use `blocking`
to find its review ID and commit.

With `owner-approval: exact-head-opt-in`, still require the exact head unless a T3 owner opts
in by posting `owner-approval: carry` on its own line in a PR conversation comment and leaving
it unedited. Only that owner's approval can carry. Editing or deleting the comment removes
that marker. To revoke carry, the owner must have a `CHANGES_REQUESTED` or `DISMISSED` review
with a submission time at or after the latest eligible comment's creation time. If comments
cannot be read completely, require exact-head approval. `owner-approval: per-pr` allows carry
without markers.

Where carry is allowed, the T3 owner's latest `APPROVED`, `CHANGES_REQUESTED` or `DISMISSED`
review decides. Approval can carry on this PR only from an ancestor of the current head,
with a readable diff and one readable merge base with the trusted target.
Each net change to the policy surface (`.prdkit`, `.product-kit`,
their descendants, or paths under `.github/workflows/`) must leave the same tree entry
as that merge base (mode and object ID, or absent in both); the change's own log entry
`.prdkit/history/log/<id>.md` is exempt, so closing the change keeps carry. A Git-quoted path or an unreadable
entry stops carry. Obtain fresh exact-head owner approval if the merged result differs
from the base, even when the approved PR and base edited the same path and merged cleanly.
When approval carries, the live gate names the approved commit and lists what followed it.
For an opt-in, it also identifies the marker that enabled carry.
Use `per-pr` only for pre-production stages; set it back to `exact-head` before production.
Changing this setting is an owner-reviewed policy change read from the trusted default branch.

Publisher and lens reviews need the exact head by default. The gate can also count an approval
given on the parent of a validated closing commit. When the trusted default branch sets
`publisher-approval: diff-carry`, use `reviews_carried` in the live gate output to see which
approvals count from an earlier commit with the same PR diff. Agent reviews stay exact-head.

If trusted policy sets `review-lenses`, dispatch each applicable concern to an account
mapped to its registered reviewer name. One account can cover several concerns with
one approval. Check `areas` in the live gate JSON for the account and review that covered
each concern. T1 and T2 need at least one mapped approval; the worker still verifies
all applicable T2 concerns. T3 needs a mapped `design` approval and the separate owner.

With [trusted path policy](https://github.com/pevyhlas/product-kit/blob/main/docs/ci-gates.md#trusted-path-policy),
use the gate's effective tier, including any path floor. Dispatch each named required lens with the reasons in
`review_path_policy.required_lenses`, and address each missing lens. Configured lenses
need approvals given on the checked SHA, including at T0.

Run `.prdkit/scripts/bash/check-review.sh --pr <url> --head <sha> <change-id>` and the
required checks. A receiving PR passes its declared `Change:` locator as the ID:
`org/repo:N` for a numbered change or `org/repo:export-csv-k4m` for a coded change
([linked spec gates](../docs/ci-gates.md#linked-spec-gates)). With merge authority, merge only
the checked SHA (`--match-head-commit`).
Without `--pr` a successful structural preview exits 3 and cannot authorize merge.

### GitHub required workflow: refresh and land

Keep the PR head when another PR lands and the active gates still accept it. If the
target tip moved during a read, discard that snapshot and re-read. A new head or a
different target branch needs its own binding. Act on the actual blocker:

| What the PR or gate reports | Next action |
|---|---|
| Draft | Ask the owner whether to mark it ready. |
| Required owner approval missing | Ask the configured owner to approve the exact current SHA. |
| Independent approval or required lens missing | Ask an independent publisher to review the current SHA. For a required lens, choose a publisher mapped to that area. An owner approval cannot fill this role. |
| Required check pending | Wait for that check on the current SHA. |
| Review changed | Refresh only the registered review workflow as described below. |
| Conflict, strict host rule or invalidated evidence | Resolve the named conflict or follow the named rule, producer or policy diagnostic. |
| Evidence unavailable | Inspect the named binding or attempt before proceeding. |

If a specific rule requires a base update, record the reason. For a clean
base merge, use the [base merge procedure](https://github.com/pevyhlas/product-kit/blob/main/docs/base-merges.md).
Only a proven equivalent merge is eligible for a confirmation round where
policy allows it. Otherwise review the new head in full. Every new SHA needs
its own build evidence.

After review submission, edit or dismissal, use **Re-run all jobs** on the latest
registered review run for this PR, target branch and head. Check the original event:
GitHub can associate an older run with a later PR that reuses a branch. If you cannot
verify the binding, hold the merge. Keep this manual path
for forks, any retarget (even back to the original branch), missing or ambiguous
bindings and unavailable automation. The optional
[signal](https://github.com/pevyhlas/product-kit/blob/main/examples/prdkit-review-signal.yml)
and [trusted refresh](https://github.com/pevyhlas/product-kit/blob/main/examples/prdkit-review-refresh.yml)
recipes use the v2 declaration and the protected default branch. Before adopting
them, verify on a protected pilot that the signal and required run bind to their
original PR events and that the merge box consumes the refreshed attempt.
See [Refresh the required verdict](https://github.com/pevyhlas/product-kit/blob/main/docs/ci-gates.md#refresh-the-required-verdict).

Immediately before landing, repeat the full review rerun, wait for the new attempt
and verify the PR's merge box consumes that attempt on the current head and target.
A run is a snapshot; concurrent dismissal can make it stale. With explicit merge
authority, the operator can then run this from a trusted checkout with the current
`origin` policy ref and the same GitHub access used for v2 registration readback:

```bash
bash .prdkit/scripts/bash/review-delivery.sh --repo OWNER/REPO --policy-ref main land PR_NUMBER --head SHA
```

The helper requires a live v2 registration match with no bypass and no queue.
It relies on GitHub's required gates and submits one squash of that SHA with the
PR title and body. Coordinate with anyone who can retarget the PR: GitHub's
squash request guards the head SHA, and the target binding is a read.

The public preview cannot verify registration for a producer required only by path
(`producer-binding-unobservable`), even if the owner has separate protected pilot
proof. For that or another registration the helper cannot verify, use the manual
pre-merge recheck on an owner-verified lane. Hold if the latest consumed attempt
or applicable producer evidence cannot be proven. If landing is ambiguous, read
the PR and merge commit in GitHub before taking another action.

## Closing

A PR-scoped change closes in that same PR when its required acceptance and review pass, or by
explicit owner disposition. For a single-PR change, deleting the record delivers its tasks with
the change, except tasks marked as dropped in the PR description. Whatever deletes a record,
an owner-disposed cancellation included, adds its change-level log entry in the same PR.
Required live gates still block. Non-gating runtime observations need no cleanup PR.

A non-final delivery PR must [delete its delivered tasks](change.md#while-building) from the
open record or belong to a child change.

When closing a [spec-first record](change.md#spec-first-delivery-later) without a new review
carrier, name the branch exactly the change ID. Without `--ride-along`, `close-change.sh`
accepts an already-merged record only when its committed default-branch copy is specified.
If the current head still says `specified`, resolve all open task lines before closing. For an
explicit owner disposition with remaining tasks, change Step in a reviewed edit and withdraw,
defer or rebind unfinished intent before closing.

Before final review: reconcile the approved spec delta with actual behavior and use the optional
[decision disposition checklist](spec.md#decision-disposition) when relevant. Remove only built
`planned` markers; preserve unbuilt intent and hypotheses. Known unmet required work needs an
explicit disposition and durable follow-up reference; never erase it with the plan. Cancellation
withdraws, defers or rebinds unfinished planned intent instead of making it look built. If the
project uses `specs/design.md`, fold durable owner UI decisions and corrections into **Decisions**
as dated, sourced one-liners. Replace superseded decisions so the list holds only those in force.
Post scope/design references, useful implementation context, actual verification/review evidence and
unknowns on the same PR using `.prdkit/templates/pr-summary-template.md`; do not depend on
intermediate commits surviving squash. Remove any tracked auxiliary execution files before this
review; ordinary review coverage applies to their changes/deletions. Ignored scratch may be
discarded after useful context is durable. A child PR updates only its row and the checkpoint in
its parent, and never copies its plan, findings or evidence there.

Close a single-PR change before its final review: run `.prdkit/scripts/bash/close-change.sh --before-review --pr <url> <id> "<intent> — <IDs> — <disposition;
runtime unknown if relevant> — <PR>"`, which writes the log entry `.prdkit/history/log/<id>.md` and deletes
the record after the structural checks. This checks the GitHub PR URL's syntax, not live approvals.
The final head must pass CI and the review gate. Early close adds no approval carry. After a fix,
the gate reads the record at the close's parent and may require fresh approvals or a higher tier.
Without `--before-review`, run the same
command after the current head passes, when the log text depends on the review; it needs `check-review.sh` to pass
first and a fresh gate run on the closing head. Keep the full row within 200 characters, including
date, change ID and any tags. Carried findings and follow-ups go to the parent's row or the
spec; evidence stays on the PR. One file per closed
change means two branches that each close a change never conflict in the log; compaction folds
the entries into `.prdkit/history/log.md` ([compact.md](compact.md)).

A distributed record (`**Delivery**: cross-repo`, [spec.md](spec.md#ownership-across-repositories))
closes by riding along: on the branch of the next PR for another change in its repository, after
that head passes, run `close-change.sh --ride-along --pr <url> <record-id> "<log text>"`. It
needs the record unchanged from the trusted default copy and every listed PR merged or dropped
by the owner. The gate then needs one single-parent commit that only deletes that record and adds
its log entry, a net change of the carrier's own, the closed record's tier (the carrier's record
claims at least it) and lenses (with an active `review-path-policy`), and approvals on the final head from every role: no carry. A merge
queue member with a ride-along close refuses (`native ride-along-close`); merge it outside the queue.

The closing commit uses the checkout's ambient Git identity. To use an agent identity, set
`GIT_AUTHOR_NAME`, `GIT_AUTHOR_EMAIL`, `GIT_COMMITTER_NAME` and `GIT_COMMITTER_EMAIL` for the
helper invocation:

```bash
GIT_AUTHOR_NAME='Agent' GIT_AUTHOR_EMAIL=agent@example.com GIT_COMMITTER_NAME='Agent' GIT_COMMITTER_EMAIL=agent@example.com bash .prdkit/scripts/bash/close-change.sh --pr https://github.com/owner/repo/pull/1 001-example 'Update behavior — R-01 — complete — #1'
```

Any new commit, including the closing commit, voids an exact-head owner approval or an
exception bound to that head. Since 3.3.4, use per-PR carry to keep a T3 owner approval
through closing: the owner opts in on this PR under `owner-approval: exact-head-opt-in`,
or trusted policy allows carry under `owner-approval: per-pr`. A head-bound exception
still needs a fresh decision for the new head.

Push the closing commit and rerun the gate on that SHA. Obtain any fresh approvals the gate
requires after applying the publisher, lens and owner rules above. The closing log entry
can itself trigger a path floor or lens; configured lenses on the closing SHA need fresh approval.
The PR, not the record,
carries any handoff to whoever merges. Do not change scope,
acceptance or policy after review without reviewing the affected changes. Later defects use
ordinary linked fix changes, which inherit the failing outcome's attempts, limits and holds
([protocol.md](protocol.md)); they never retroactively turn an unknown into a PASS or erase a
known unmet obligation. Never reopen a completed transaction merely to clear working files. A
non-specified, non-distributed record flagged as merged without closing closes in the next
relevant PR, whose record is its review carrier. Writing and verifying this same-repository close
in GitHub mode requires Python 3.11 or newer. On the branch named for the carrier, run
`.prdkit/scripts/bash/close-change.sh --ride-along --pr <url> <record-id> "<log text>"`
after the carrier head passes at or above the old record's tier and before final review. Leave
the old record unchanged from the trusted default; put any remaining acceptance and disposition
in the carrier. The helper adds the old record's per-ID log entry and deletes the record in one
commit. Clean default-branch syncs can follow it if they preserve both close paths.
`check-review.sh --pr <url> <carrier-id>` verifies the close at the final head under the
carrier's review requirements, including the closed record's tier floor. Never fabricate
acceptance or open a cleanup-only PR. After merge
run `.prdkit/scripts/bash/cleanup-change.sh <id>` from the main checkout; it keeps the worktree's
evidence before moving the checkout and its Git registration into the reported quarantine.
A clean worktree with supported submodules needs no `--force`. Inspect and recover any needed
work before manually purging its retention refs and quarantine slot.
`cleanup-change.sh --closed` sweeps every `.worktrees/<id>` on branch `<id>` whose change is closed
on the trusted integration branch (record gone, log entry present), skipping dirty or locked ones
and leaving branches alone; run it after merges so finished worktrees do not pile up.

A `--no-branch` record closes the same way, through the project's authorized delivery route; its
shared checkout stays, so skip `cleanup-change.sh`. A detached HEAD can hold a record, but
publishing needs an authorized named branch.

## Review carrier

Finalize a programme parent in the last relevant PR when its required outcomes pass or the owner
disposes of it, keeping non-gating observations explicit; no separate cleanup PR. When one PR also
finalizes a parent or older change, its implementation record is the **review carrier**. Before
final review, bring the other record's remaining required acceptance, unresolved findings, attempts,
holds and disposition into the carrier, labelled with their origin. Preserve verdict/report
history; unresolved FAILs need a clean later verdict from the same registered reviewer, not
disappearance during transfer. The carrier takes the combined scope's highest applicable tier and
all required reviewer concerns, including owner approval where required. Post the other record's
useful context/evidence on this PR, add its log disposition and delete it **before** the carrier's
final review. That review covers the combined diff and integrated outcomes, including these
deletions. Push the carrier’s closing commit and obtain any fresh approvals it needs. Run
`check-review.sh --pr <url>` for the carrier at the exact final head; do not start mutually dependent
post-review updates to two records. An inherited approval is not fresh coverage for changed work.
