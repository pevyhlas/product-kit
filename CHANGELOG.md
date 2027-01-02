# Changelog

All notable changes to Product-Kit are documented here. The format is loosely based on
[Keep a Changelog](https://keepachangelog.com/). From 3.0.0, Product-Kit stays on 3.x.y unless
the owner names a major reason: a breaking change bumps the minor number (3.1.0) and anything else
bumps the patch (3.0.1), so read the `Changed (breaking)` and `Removed (breaking)` sections of
every minor release before upgrading.

Pre-0.1.0 history is condensed into the design decisions it produced rather than replayed
change by change.

## [Unreleased]

### Added

- `close-change.sh --ride-along --before-review` prepares a merged same-repository
  record for closure without an intermediate approval round. The final head
  needs fresh approvals. Upgrade the trusted gate before using this option (#459).
- `close-change.sh --sweep` archives unchanged merged records in a dedicated
  GitHub PR. Only verified deletions use a T2 minimum in place of the old
  tiers. Carrier history, path rules and required reviews still apply (#464).

### Fixed

- Status recognizes Acceptance headings regardless of case, skips aligned
  table separators and keeps `\|` inside a check description (#504).
- `read-spec --section` also matches titles with inline comments removed (#504).
- The shutdown fixture waits for all three guards before sending TERM.
  Queue tests report startup failures from the current invocation without
  exposing private stderr or changing the launcher's deadlines (#363).
- Product-Kit runs full Linux CI on PR edits so the latest run reports the
  required `test` check. Use comments for updates that need no new run (#490).

## [3.15.0] — 2026-12-29 — review guidance and worktree checks

### Changed (breaking)

- **Automated reviewer setup:** `review_handoff.py review-setup` now refuses
  populated submodule directories even at the correct pin. Ignored files and
  entries marked `assume-unchanged` also block setup. Check any checkout hooks
  that populate private reviewer worktrees before upgrading. Ordinary project
  checkouts can keep their submodules populated (#470).

### Added

- `build-review-package.sh --rank-as NAME=PROFILE` orders suggestions for a
  custom review lens while keeping its assignment and prior evidence separate (#466).
- Each focused review view explains why the assignment starts with the entire
  patch or a correction, including problems with prior evidence (#467).
- Review briefs name the severities that block PASS. An optional `expected_rigor`
  on each assignment catches conflicting expectations before dispatch (#468).
- Focused review packages connect affected parts to journey promises and
  suggest other parts sharing those journeys, including unchanged callers (#469).
- `review_handoff.py review-check` rechecks a sealed assignment and its
  prepared worktree before launching or resuming a reviewer. Setup and
  launch require empty submodule directories (#470).
- `doctor.sh --inventory` shows reading lines for nested change documents,
  with identical copies counted once per change directory. Existing budget
  snapshots and limits are unchanged (#471).
- A repeatable policy reading trial compares a cross-cutting rule in a procedure
  with the same rule in mandatory guidance. All original reads remain required (#472).

### Adoption

- [Preview the upgrade](https://github.com/pevyhlas/product-kit/blob/v3.15.0/docs/upgrade.md).
  No record migration is needed from 3.14.1. Custom review lenses can keep
  their current names. If you set `expected_rigor`, match the trusted
  constitution. Continue reading every required policy in full.
- For [automated reviewer setup](https://github.com/pevyhlas/product-kit/blob/v3.15.0/docs/review-dispatch.md#check-a-launch-or-restart),
  use a fresh, full detached worktree. Leave submodule directories empty and
  provide separate evidence for their pins. Run `review-check` before launch
  or restart and stop on refusal.

## [3.14.1] — 2026-12-20 — durable product direction

### Added

- [Durable Direction](https://github.com/pevyhlas/product-kit/blob/v3.14.1/workflows/spec.md#direction)
  keeps **Aim**, **Optimize for**, **Core bets**, **Hard boundaries** and **Basis**
  in the product summary across stages. Keep the next proof with the stage and
  routine progress in delivery evidence. Reviewers check the stage proof manually (#460).
- Both forms get the same Basis checks and up to 20 extra reading lines in a
  split product summary. Existing stage summaries and approval rules still apply.

### Adoption

- [Preview the upgrade](https://github.com/pevyhlas/product-kit/blob/v3.14.1/docs/upgrade.md).
  Standard 3.14.0 summaries need no edits. Run `doctor.sh --strict` in rehearsal:
  **Basis** with **Optimize for**, **Core bets** or **Hard boundaries** now triggers
  Direction checks. Adding **Aim** to a stage block mixes forms. Check custom
  summaries and templates for these combinations.

## [3.14.0] — 2026-12-19 — product direction, delivery facts and owner decisions

### Changed (breaking)

- **GitHub:** before upgrading, check `## Configuration` in `.prdkit/memory/config.md`.
  The installer now reads `merge-mode`. Rename any unrelated use, preserving its meaning.
  Invalid or duplicate entries block installation; `direct` removes the managed queue worker.
  Omit the key or use `- merge-mode: queue` for the first upgrade.
- **Carried approvals:** version 1 `protected_paths` in `.prdkit/memory/review-merge.json`
  now also restrict T3 owner approval carry. Recheck open PRs and obtain fresh
  approval on the exact head if the earlier approval no longer applies (#438).
- **Required workflows:** refresh the trusted checker and [rebuild and re-pin the workflow](https://github.com/pevyhlas/product-kit/blob/v3.14.0/docs/ci-gates.md#direct-required-workflow-recipe).
  Queue workflows need both `merge_queue.py` and `review_merge_equivalence.py`.
  Verify protection before relying on it. To switch to direct later, drain the queue
  first and follow the separate cutover in the recipe (#439). Older checkers expect the worker.

### Adoption

- [Preview the jump](https://github.com/pevyhlas/product-kit/blob/v3.14.0/docs/upgrade.md) before changing your pin.
  From 3.13.0, commit the `v3.14.0` pin, inspect `bash .product-kit/scripts/init.sh --check`,
  then run `bash .product-kit/scripts/init.sh --upgrade` from a clean checkout.
  Review preserved local templates, refresh any adoption pins and compare any
  [project-owned resume skill](https://github.com/pevyhlas/product-kit/blob/v3.14.0/docs/harnesses.md#resume-skill)
  with the installed playbook. Refresh stale copies.

### Added

- [Start with one spec](https://github.com/pevyhlas/product-kit/blob/v3.14.0/docs/adoption.md#spec-only) and add delivery later.
  [Direction](https://github.com/pevyhlas/product-kit/blob/v3.14.0/workflows/spec.md#direction) shows the priority, why it matters and what to prove next.
  Status flags changed sources. Split product summaries allow up to 20 extra reading lines for Direction (#446).
- [Compare adoption costs](https://github.com/pevyhlas/product-kit/blob/v3.14.0/docs/choose-review-and-ci.md)
  before adding review or CI (#436). [Shared governance paths](https://github.com/pevyhlas/product-kit/blob/v3.14.0/docs/base-merges.md#governance-paths)
  distinguish trust changes from unrelated policy edits (#438).
- [Status `--pr URL`](https://github.com/pevyhlas/product-kit/blob/v3.14.0/docs/ci-gates.md#pr-and-ci-evidence)
  reads current GitHub facts alongside local obligations. Export [evidence locators](https://github.com/pevyhlas/product-kit/blob/v3.14.0/docs/review-packages.md#exact-head-facts-pack)
  offline and [compare scope and expiry](https://github.com/pevyhlas/product-kit/blob/v3.14.0/docs/evidence-scope.md) across obligations (#446).
- [Owner scope](https://github.com/pevyhlas/product-kit/blob/v3.14.0/docs/ci-gates.md#owner-scope)
  separates open choices from technical review. The optional GitHub trace is advisory;
  rulesets alone cannot prove coverage. Required approvals still apply (#446).
- [Focus reviews](https://github.com/pevyhlas/product-kit/blob/v3.14.0/docs/review-packages.md#lens-views)
  on affected parts and follow-ups. Compare suggested policy reads with full review
  and record extra reads and timing. All mandatory reads still apply (#444, #446).

### Changed

- The [advisory source gate](https://github.com/pevyhlas/product-kit/blob/v3.14.0/docs/self-hosting.md#freshness-and-recovery)
  uses read-only job tokens for final PR and `main` reads. The installer stays isolated (#356).

## [3.13.0] — 2026-12-15 — binding policy documents and faster focused status

### Changed (breaking)

- **Before upgrading**, check `.prdkit/memory/constitution.md` for a level-two
  `Binding policies` heading, including case and spacing variants. Rename any
  such heading to `## Project rules` and keep the rules intact.
  Review and merge that edit on the trusted branch using the old kit first.
  Changing only the upgrade branch leaves review blocked by the old heading.
- The heading is now reserved for a nonempty list of pinned documents. Use the
  exact spelling `## Binding policies` only for that list. Constitutions that
  mention “binding policies” must use LF line endings and end with a newline.

### Adoption

- From 3.12.1, pin `v3.13.0`, commit the pin, inspect `bash .product-kit/scripts/init.sh --check`
  and run `bash .product-kit/scripts/init.sh --upgrade` from a clean checkout.
  Refresh any project-owned [resume skill](https://github.com/pevyhlas/product-kit/blob/v3.13.0/docs/harnesses.md#resume-skill)
  to match the installed playbook.
- Keep rules inline or [declare binding documents](https://github.com/pevyhlas/product-kit/blob/v3.13.0/docs/customization.md#binding-policies)
  in the constitution. Commit each document with its SHA-256 pin and verify
  the list with `bash .prdkit/scripts/bash/check-adoption.sh --binding-policies`.
  The installer preserves local policy and never updates pins for you.

### Added

- Agents and reviewers treat pinned documents as part of the constitution.
  Adoption, doctor and review detect drift. Ordinary links do not make a rule
  binding ([#432](https://github.com/pevyhlas/product-kit/issues/432)).
- Product-Kit’s advisory [source gate](https://github.com/pevyhlas/product-kit/blob/v3.13.0/docs/self-hosting.md#shadow-source-gate) reports review
  obligations for the final PR head separately from consumer compatibility
  ([#356](https://github.com/pevyhlas/product-kit/issues/356)).

### Changed

- [Product-Kit's own spec](https://github.com/pevyhlas/product-kit/blob/v3.13.0/specs/product.md) now shows how to connect a customer
  problem to a product’s design and decide what to build next. The
  [capability map](https://github.com/pevyhlas/product-kit/blob/v3.13.0/specs/architecture/operations.md) covers workflows, project
  settings, compliance checks, CI and GitHub integration
  ([#428](https://github.com/pevyhlas/product-kit/issues/428)).
- Agents go directly to known operations. A freshly loaded local resume skill
  can replace a second playbook read only after matching the installed file in that
  checkout ([#423](https://github.com/pevyhlas/product-kit/issues/423)).
- `status.sh --focus HANDLE` now resolves the change before collecting task
  details and rendering the result. It still checks the full record inventory,
  owner restrictions and related outcome checkpoints.

### Fixed

- The review playbook keeps [automated dispatch](https://github.com/pevyhlas/product-kit/blob/v3.13.0/docs/review-dispatch.md) optional
  even with required lenses and directs operators to procedures at the adopted
  kit revision ([#429](https://github.com/pevyhlas/product-kit/issues/429)).

## [3.12.1] — 2026-12-14 — focused resume and review evidence

### Adoption

- From 3.12.0, use the normal pin and upgrade procedure. Compare customized
  review prompts with the new templates; the installer preserves local edits.
  If upgrading from before 3.12.0, also review the intervening breaking changes.
- The resume playbook works without native skill setup. If you opt into a
  [native copy](https://github.com/pevyhlas/product-kit/blob/v3.12.1/docs/harnesses.md#resume-skill),
  refresh that project-owned copy when the installed playbook changes.
- Collect a fresh facts pack before using the new pair check. A matching digest
  confirms the copy, not the freshness or sufficiency of the evidence.

### Added

- Maintainers can run the change workflow directly against a standalone source
  checkout without installing the toolkit into itself ([#419](https://github.com/pevyhlas/product-kit/issues/419)).
- `status.sh --focus HANDLE` returns one open change, matching checkouts, outcome
  context and the invoking checkout's restrictions as JSON. Add `--local-only`
  to skip host reads. Recheck restrictions in the delivery checkout before acting.
- [Check a facts pair](https://github.com/pevyhlas/product-kit/blob/v3.12.1/docs/review-packages.md#exact-head-facts-pack)
  with `facts.sh ID --base BASE --head HEAD --check-pair DIR` using full commit IDs.
  This verifies the change, review range and rendered summary without repeating
  collection. Add `--expect-index SHA256` to compare the packaged copy with the original.

### Changed

- Shorter commands and playbooks let agents choose how to reach the requested
  outcome while keeping authority, review and evidence requirements explicit
  ([#420](https://github.com/pevyhlas/product-kit/issues/420)).

## [3.12.0] — 2026-12-14 — topic-first change IDs and checkout diagnostics

### Adoption

- Numbered changes remain the default. Keep existing names and numeric archives. Before enabling topic-first IDs, upgrade the trusted workflow, receiving repositories and any title, CI or history parsers that assume a leading number.
- To opt in, commit `- change-code-length: 3` under `## Configuration` in `.prdkit/memory/config.md` on the default branch. Verify that the checkout has a local `origin/HEAD` mapping for GitHub or a local `main` or `master` branch for `host: none`. Without a mapping, allocation stays numbered. Use the full ID, such as `export-csv-k4m`, for writes and review.
- To qualify one worktree, run `bash .prdkit/scripts/bash/doctor.sh --checkout-only --strict` and `bash .prdkit/scripts/bash/status.sh --checkout-only --json` from its root.
- For a reading budget baseline, [capture a reviewed snapshot](https://github.com/pevyhlas/product-kit/blob/v3.12.0/docs/ci-gates.md#reading-budget-baseline) and compare against the copy from the trusted target revision.

### Changed (breaking)

- Doctor now reports the open inbox count and age in `information` rather than `advisories`. A well-formed question alone no longer fails `--strict`. Unanswered escalations blocking open tasks remain advisories.
- Strict checks can now fail if the constitution exceeds 150 reading lines or if an active inbox ID does not match `IN-` followed by 12 lowercase hexadecimal characters.
- Status prefers the current checkout's record when several worktrees contain the same ID. Doctor checks record hygiene locally. Both commands fail if they cannot inventory local change directories. If doctor stops before measuring, `budget_excess_reading_lines` is `null` in JSON.

### Added

- `new-change.sh` can allocate topic-first IDs with codes of 2–6 characters. Readers accept coded and numbered changes side by side ([#407](https://github.com/pevyhlas/product-kit/issues/407)).
- `--checkout-only` excludes sibling worktrees from doctor and status. The default status overview still includes them ([#383](https://github.com/pevyhlas/product-kit/issues/383)).
- `doctor.sh --budget-snapshot` and `--budget-baseline FILE` let CI reject growth in any file's excess while existing overages shrink. Agent context byte limits stay separate ([#175](https://github.com/pevyhlas/product-kit/issues/175), [#178](https://github.com/pevyhlas/product-kit/issues/178)).

### Changed

- `init.sh` compares local files directly during installation, checks and upgrades. It still records SHA-256 hashes in the manifest ([#410](https://github.com/pevyhlas/product-kit/issues/410)).
- In Product-Kit's own CI, editing a PR title reruns regression replay without restarting Linux validation. Editing only the description preserves both runs. Retargeting still runs both ([#406](https://github.com/pevyhlas/product-kit/issues/406)).

### Fixed

- When a hosted review blocks closing a change, `close-change.sh` shows the review problems on stderr ([#358](https://github.com/pevyhlas/product-kit/issues/358)).
- Decision readiness no longer suggests appending a check name after a cross-repo task's receiving PR URL ([#355](https://github.com/pevyhlas/product-kit/issues/355)).
- In GitHub mode, `close-change.sh --before-review` checks the PR URL before closing the record. The final head still needs to pass CI and the applicable review policy ([#386](https://github.com/pevyhlas/product-kit/pull/386)).

## [3.11.0] — 2026-12-14 — review briefs and verified base merges

### Adoption

- When another PR lands, check the existing head first. A missing approval or stale review verdict can often be resolved on the same SHA. Only update the branch for a real blocker. A new head needs its own build evidence.
- Upgrade the trusted GitHub installation and pinned workflow launcher together before relying on `diff-carry`. See [base merges](https://github.com/pevyhlas/product-kit/blob/v3.11.0/docs/base-merges.md) for proof limits and lead configuration.
- To try [review dispatch](https://github.com/pevyhlas/product-kit/blob/v3.11.0/docs/review-dispatch.md), start with one open, single-repository PR. Supply protected worker records and expiring assignments. Compare the selected record, reviewers, checks and report with your existing process before switching. Keep expected hashes outside reviewer write access.

### Added

- Prepare one review package and read-only per-lens briefs for the live PR head with `review_dispatch.py`. It checks worker exclusions, maker attribution, tier consistency, trusted lens obligations and assignment expiry, and includes the required checks observed on that SHA ([#378](https://github.com/pevyhlas/product-kit/issues/378)).
- `review_handoff.py` prepares maker briefs and attribution rows, checks reviewer patch overlap before creating a detached worktree and seals linted reports for the exact-head poster.
- Check an existing base merge or explicitly create one required update with `review_merge.py`. The lead command uses a configured identity and checks the expected head before pushing ([#381](https://github.com/pevyhlas/product-kit/issues/381)).

### Changed (breaking)

- With `publisher-approval: diff-carry`, a range containing a merge now needs a proven direct base merge. Matching endpoint patches alone no longer qualify. Even without a merge, carry requires Python 3.11+, complete history and at most 256 first-parent commits since approval. A refused carry needs a fresh review on the current SHA. The default `exact-head` policy is unchanged.

### Fixed

- Review registry names are compared as literal strings, including names that resemble numbers.

## [3.10.0] — 2026-12-13 — faster gate tests and checks for changed records

### Adoption

- See `docs/adoption.md` for the checks you can replace with kit helpers. Compare both passing and blocked cases on the same inputs before removing a local helper. Keep project-specific builds, data checks and release steps.
- With Python 3.11 or newer, compare a PR's merge base and head with `python3 -IB -X utf8 .prdkit/scripts/bash/record_signals.py diff "$base" "$head"`. This checks the committed files, including older text in an edited record. Use `--state-limit N` for the State reading budget and `--task-pointers` to flag commit or review references on task lines.
- When another PR lands, check the existing head first. If only review evidence needs refreshing, refresh the registered review workflow. Count reruns on the same head separately from builds on new sync commits. Compare time to merge and total job minutes per merged PR.

### Added

- `record_signals.py diff BASE HEAD` checks changed committed records for hygiene findings, including NUL, bare CR, fences and HTML blocks. It limits diff and record reads, supports a configurable State budget and can flag task-line evidence pointers ([#382](https://github.com/pevyhlas/product-kit/issues/382)).
- `python3 -IB tests/review_gate_fast.py` runs review and record decision tests without starting Git or Bash. The standalone suites retain the installed, Git-object and process integration checks.

### Changed

- The test runner accounts for `--jobs` when balancing suites across CI shards. Use the same worker count when listing and running each shard.

## [3.9.0] — 2026-12-13 — verified review workflows, direct landing and faster CI

### Adoption

- For a single-PR change, use `close-change.sh --before-review` to put the close on the head you send for final review. When another PR lands, check the actual blocker before updating your branch. A missing approval or stale review does not call for a new build.
- To adopt the GitHub v2 review gate, declare the required producers and their local dependencies under the existing protections. Preview registration from a trusted checkout. Follow `docs/github-setup.md` for a paused direct cutover; upgrading the kit does not change repository settings.
- Before enabling review refresh, use a protected pilot to verify the event bindings and the attempt GitHub consumes after dismissal and re-approval. Keep the final manual review refresh. The direct squash helper requires an explicit operator request and a verified registration with no bypass or queue.

### Changed

- The change workflow describes two delivery modes: full delivery and spec first. Approval follows the tier policy in both; review guidance covers bounded delegation. Existing records keep working without migration.
- `CI (macOS)` runs two portability shards on pull requests and the full four-shard plan weekly and on demand. The test runner checks suite classifications before running, and native CI verifies a small reviewed tool-option surface alongside real platform regressions ([#391](https://github.com/pevyhlas/product-kit/issues/391)).
- `CI (macOS)` no longer runs for pushes to main. A Linux classifier reports the changed-path count and whether a PR changes only regular Markdown files outside `.github/`. Only that explicit docs-only result lets `portable helpers (macOS)` accept skipped shards. Other changes, non-regular files, oversized diffs and classifier failures run both PR shards (#389).

### Added

- The trusted v2 review gate binds required GitHub Actions results to the reviewed producer files, workflow run, attempt and job for direct PR heads and merge groups. See `docs/ci-gates.md`.
- GitHub direct review setup can plan one owner-applied ruleset activation, ruleset creation, or re-pin of an effective review workflow. It can check the held prestate, read back the result, and record protected pilot receipts with host-proven aggregate producers and the owner's observation of the consumed review attempt. See `docs/github-setup.md`.
- The test runner can overlap the suites of a shard (`--jobs N`) and ends with a per-suite wall-time table, longest first, that CI also writes to the job summary. Shards balance on refreshed timings. See `CONTRIBUTING.md`.
- GitHub review onboarding version 2 previews the immutable review workflow, required check/App bindings, and other effective branch rules using GitHub's applied rules and bypass actors from each ruleset's source. The read-only preview reports a snapshot digest and dated unknowns.
- `close-change.sh --before-review --pr <url> <id> "<log text>"` closes a single-PR change before its final review, after the same structural checks and without the host approval requirement. CI and the final review then run once on the head that holds the close, and fix commits after the close keep passing the gate. The after-approval mode is unchanged. See `workflows/review.md`.
- GitHub review delivery adds an optional review-event refresh recipe and explicit exact-head squash submission for verified direct registrations. Refresh targets only the registered review workflow; a target tip advance alone does not require updating the PR branch or rerunning builds. See `workflows/review.md`.
- CI producers can use the review workflow's membership proof to bind a GitHub merge group. A trusted job hands off the binding and digest for the current run and attempt. Producers verify it against the live queue before fetching exact objects and recheck it after their jobs. See `docs/ci-gates.md`.
- The required review workflow recipe now serves both landing modes: it triggers on `pull_request` and `merge_group: checks_requested`, and its constructor routes each event to the matching launcher mode. One registration covers direct and merge-queue landing. Whether the queue is enabled is governed by the repository's branch rules on GitHub. See `docs/ci-gates.md`.
- A direct required-review workflow recipe starts the launcher from a pinned, reviewed source with a clean pre-shell environment. It covers fork and draft pull requests and supports version 2 path checks with read-only credentials. See `docs/ci-gates.md`.
- GitHub review onboarding can project a committed version 2 protection policy offline, including ruleset IDs, a registered workflow pin, bypass actors, optional queue settings, and producers linked to the App-bound check map. See `docs/ci-gates.md`.
- A shadow-only source workflow runs a PR's ordinary installer in a bounded, offline container and independently verifies its exact install bundle. The verdict is advisory and appears in the run summary. See `docs/self-hosting.md`.
- The maintainer probe can hand off a fresh install as a bounded Git bundle. The trusted verifier checks the history, exact source pin and install inventory without checking out the bundled tree. See `docs/self-hosting.md`.
- The maintainer self-development probe runs an already-under-review candidate installer as the maintainer in a disposable consumer. The trusted checkout verifies the committed pin and installation profile without executing the candidate's installed checker for the verdict. This compatibility probe is not a sandbox. The adoption checker accepts `--repo <consumer-root>` and includes the installation profile in its strict JSON result. See `docs/self-hosting.md`.

### Fixed

- The review launcher keeps Bash job-control diagnostics private even when they occur before a guard starts. A guard must still verify its process group before running work ([#403](https://github.com/pevyhlas/product-kit/issues/403)).
- The required PR review launcher continues supervising shutdown after a stalled process inventory, even during startup or process-group cancellation. The launcher bounds each reply read, verifies that its probe groups have retired, and retains scratch if cleanup cannot be verified.
- `status.sh` keeps reporting the longest pole and the ten oldest unmerged branches when their input exceeds a pipe buffer, instead of failing with a broken pipe (#397).
- The installation source probe limits Git packing to one thread so a valid source commit can be fetched under the verifier's memory limit on high-core-count hosts (#398).
- The launcher supervision fixtures no longer depend on tight wall-clock bounds: the fixture-only launcher copy shortens the TERM grace, its assertions leave room for loaded runners, and the real limits are pinned by a static check. A binding-stage guard startup refusal in the test fixtures now prints the guard state; the root cause of the occasional hosted failure is not yet proven (#363).
- Merge-queue review now selects an existing specified change record modified by a member PR on an ordinary branch, just as standalone PR review does (#376).
- `close-change.sh --ride-along` can close an unchanged non-specified record already on the trusted default branch in the next relevant GitHub PR once the carrier is reviewed at the old record's tier or higher. GitHub review requires close evidence for every deleted change record. Clean default-branch syncs preserve valid same-repository and distributed closes when both close paths stay unchanged (#360).
- The maintainer probe can verify installation evidence on macOS, where Darwin can reject a memory cap before Git starts. Verifier limit failures now name the limit and the underlying error.
- The local maintainer probe reports bounded adoption diagnostics when the trusted checker rejects an install. `docs/self-hosting.md` explains how to recover the pinned source from a retained consumer using a local Git config override.
- The awk byte-safety scan in `tests/test_script_safety.sh` no longer grows without end on a
  shell variable that refers to itself, such as `R="$R x"` spliced into an awk program, which
  could exhaust a CI runner (#296). It reports the variable at the line that closes the cycle, or
  past 100 substitutions into one program, and scans the rest. The empty-result assertions also
  check the scan's exit status, so a crashed scan fails the suite. Kit tests only; nothing
  installed changes.

## [3.8.1] — 2026-12-09 — ride-along close, squash merge queues and change-ID branches

### Added

- A distributed (`**Delivery**: cross-repo`) record closes riding along with the next PR for
  another change in its repository: `doctor.sh`/`status.sh --resolve-linked` show
  `ready to close — include in the next PR` once every PR its tasks name is merged or closed
  unmerged with an owner's `Drops: org/repo:N T003` comment, and `close-change.sh --ride-along`
  adds the close to the carrier branch. The gate rechecks that evidence, accepts only one
  single-parent deletion-and-log commit, applies the closed record's tier and lenses, and
  requires approvals on the final head from every role. A merge queue member with a ride-along
  close refuses (`native ride-along-close`).

### Fixed

- The PR review gate no longer refuses a PR whose head branch is shaped like a change ID (for
  example `042-feature-closeout` for follow-up work on `042-feature`) when no record of that
  name is at the head or the merge base and the branch never added one. It now selects the
  record from the PR's diff, exactly as for a branch with any other name, and still refuses
  when the diff introduces or modifies no record, or several. A branch whose record exists,
  including one closed on the branch, is selected as before.
- The merge-queue gate binds groups from a squash merge queue (`merge_method: SQUASH`, which
  required linear history forces). It refused every such group with `queue-group-unproven`, so
  nothing could merge through such a queue. Each single-parent step must have the previous step
  as its parent and exactly the tree of a clean merge of the member's queued head onto it; a
  conflicting merge, another tree, a group mixing squash and merge steps, or a rebase queue's
  several commits for one member still refuse. The squash proof needs Git 2.38 or later.

## [3.8.0] — 2026-12-08 — external spec carrier and Markdown-faithful spec readers

### Added

- Linked spec gates accept an external carrier: a receiving PR whose description has one
  `Change: org/repo:N` line is checked against that repository's pinned, `specified`
  `**Delivery**: cross-repo` record, whose open tasks must name the PR on parts allocated to the
  receiving repository; the record's tier and lenses add to local obligations, the receiving
  repository's own path, tier and layer floors still apply, and source reviews grant no credit.

### Changed (breaking)

- Repositories with a committed `spec-root` (opted-in linked repositories) reserve PR
  description lines starting `Change:` (after optional spaces or tabs). Any such line that is
  not exactly one valid `Change: org/repo:N` declaration now fails the review gate. To adopt,
  reword or remove those lines in open PR descriptions, for example as `Changes:` or inside a
  sentence. A merge queue member whose description has a `Change:` line now refuses
  (`select external-carrier`); deliver an external carrier through the PR review gate
  (`check-pr-review.sh` or `check-review.sh --pr`) and merge it outside the queue. A local change
  can no longer delete a committed `**Delivery**: cross-repo` record or drop that markup; keep
  the record until cross-repo close lands, or have the owner remove it in a PR reviewed outside
  this gate. Repositories without `spec-root` see no change.

### Fixed

- Review packages capture `.prdkit/memory/config.md` only through its `## Configuration`
  section, so a default install's inline obligations use about 8.8 KiB of the 16 KiB cap
  instead of all but 44 bytes. Text after that section, such as the per-key documentation and
  any prose an adopter added there, is no longer inlined; the full file stays at `policy_at`.
  The whole file is still captured when that section is absent or invalid, or when the
  adoption gate or doctor would read configuration rows after it. The config's policy row in
  `context-manifest.tsv` now ends at the section's last line, and a package that overflowed only
  because of that text lists `obligations.md` as a default read instead of requiring full
  context. No configuration row is dropped and no input that built before fails now. A test
  keeps 25% of the cap free for the installed policy (#331; patch-level fix).
- The review gate again lets a review that GitHub moved to a later commit, given while the PR head
  was the branch tip, withdraw that account's head approval when it is not an approval (#340): a
  later comment, change request or dismissed approval binds to the head, and only a moved
  approval counts on no commit. A PR that passed only because such a later review was ignored now
  fails with exit 1; the account must approve the head again. A moved change request given on the
  head now reports that head as its `blocking[].commit` instead of `unknown`. The text line for a
  moved approval given on the head now says it counts on no commit instead of on the head (#302);
  `reviews_repointed` is unchanged.
- Status, doctor, bounds, lifecycle and the change readers now share one scanner that skips what
  Markdown renders as an example: tilde and indented fences, indented code outside lists, HTML
  comments that start a line, a comment that closes on the line of prose that opens it, and fence
  lines that only look like a closer because text follows the markers (#314). Doctor reports a
  fence or line-start comment that never closes, with its opening line, since it hides the rest of
  the file. Part rows count only in a table headed by `| Part |` (#295): an ID-shaped first cell
  of another table, a row after a blank or comment line, or a row in a fenced example no longer
  defines a part, and doctor's depth check ignores other tables. Items, planned markers and parts
  inside such examples drop out of status counts, doctor findings and bounds scope, so `--strict`
  results can change; JSON shapes are unchanged. Keep a blank line before the parts table and its
  rows contiguous. Lines the old readers wrongly hid are now read: text indented under a list item
  (including `lifecycle.md` fields, which can now report Now or Next declared twice), a backtick
  line whose info text has a backtick, and lines after a fence that a trailing-text line did not
  close. Status counts and doctor or lifecycle errors can therefore also rise; rerun
  `doctor.sh --strict` after upgrading and fix or fence such lines. `workflows/spec.md` states the
  supported subset.

## [3.7.1] — 2026-12-07 — decision readiness and numbering warnings

### Added

- `doctor.sh` lists informational readiness rows for an open decision record with delegated
  delivery tasks (`**Step**: specified` plus Feature status or Delivery paths outside
  comments): any refusal the delivery gate would give, with its reason, a missing or
  placeholder Intent, a Spec edits table without a row, and a task naming no check after its
  last semicolon. The rows never fail doctor, including `--strict`; other records and projects
  see unchanged output (#321; patch-level addition).

### Fixed

- `new-change.sh` no longer stops every checkout over one claim it cannot parse (#329, #330). A
  branch, record or log entry whose number prefix does not parse is skipped with a warning that
  names it and where it was found; when it starts with three or more digits, those digits stay
  reserved, so automatic numbering skips that number and `--number` with it still stops with the
  current error and remedy. In another checkout, numbering reads the same sources as before
  (working tree, Git index, committed files, logs, archives and `planned:` markers); an entry
  there that does not parse is skipped with a warning naming that checkout and the entry, and
  its leading digits stay reserved the same way. A retired feature counter whose value parses is
  that checkout's allocation floor. Read, permission and identification problems there, and a
  folded log or archive that is not valid text (a CR or NUL byte can join or hide its rows), still
  stop allocation as before, as do layout problems in the current checkout and in the
  integration tips it reads; the error for an unreadable checkout now names it. Valid inputs
  number as before.

## [3.7.0] — 2026-12-07 — decision delivery, shared specs and merge queues

### Added

- Opt-in GitHub `merge_group: checks_requested` review checks each proven queue member on
  its own exact head with live policy. Group runs add `group` JSON and refuse unproven
  membership or unsafe base drift; PR-event output and exits are unchanged. Includes
  protected-pilot and per-ID close guidance (#264; patch-level addition).
- GitHub repositories can opt in to a shared spec with `init.sh --spec-root self` or
  `--spec-root owner/repo`. The linked gate verifies pinned root canon and local ownership while
  retaining local records and reviews; missing or changed evidence refuses an opted-in pass.
  Opted-in gates and diagnostics add `multi_repo` JSON; local-only package bounds can be
  unavailable. Gate and bounds output includes affected local parts when reporting applicable
  constraints. Malformed explicit scope now exits 1, and linked `bounds.sh CHANGE` needs a
  unique merge base with `origin/HEAD` to include part edits. A root change can name a new
  remote allocation before its part file lands. `doctor.sh` and `status.sh` accept `--resolve-linked`;
  status counts tasks on verified allocations and reports unverified foreign task IDs as
  `unresolved` by default. Offline writers exit 2 if the manifest also sets `spec-root`.
  Standalone commands keep their existing behavior when no `spec-root` is set. Refresh pinned
  `adoption-manifest-sha256` on upgrade (#285; patch-level addition).
- Inbox escalations (`Kind: escalation`, `Blocks: <record> T###`) link owner questions to open
  numbered tasks. Status names linked tasks and adds `blocks` to escalation entries and
  `owner_blocked_tasks` to affected changes in JSON. Those changes show `waiting_on: "the owner"`.
  Changing the disposition alone does not clear an escalation with a blank or stale Answer (#319).
- Set `inbox-item-budget-lines` in `.prdkit/memory/config.md` to budget each open inbox item.
  The default is 30 reading lines (also for an empty value); 0 disables the check (#322).
- Opt in to the `spec-fit` review lens to map a PR diff to approved tasks and
  acceptance. Its report header adds five machine-readable fit fields, and
  `spec-fit` reports require all five. Gate decisions and output are
  unchanged (#320).
- T3 decisions can delegate one task to a separate T1/T2 carrier. The trusted gate verifies
  the exact parent progress edit and its path Bounds, exempting only that parent's floor.
  Install the trusted gate and launcher before adopting the controls. Gate JSON adds
  `decision_delivery` for attempted proofs; status exposes `feature_status` and doctor
  reports invalid adopted status without changing strict exits. Default projects see no tier
  change for existing inputs. Projects enabling `review-layer-floors: on` must raise standalone
  L1 and combined-spec edits to T3; previously passing lower-tier split part edits must declare
  T3 or use verified decision delivery. A malformed trusted `review-layer-floors` setting
  blocks the gate; omitting that exact key defaults to `off` (#316, #317, #318).

### Changed (breaking)

- Doctor advises on dangling escalation links and open inbox items over their reading budget.
  It also advises when an open task lacks an open escalation and is named by a `**Waiting on**:`
  field in `## State` of the form `owner: T001` or `owner: T001, T002`: `owner:` followed by
  one or more comma-separated task IDs (`T` or `T-` followed by digits). These advisories can
  make `doctor.sh --strict` exit 1 where it previously passed. To adopt, add an escalation item
  that links to each affected open task, or reword the `Waiting on` note if it does not mark a
  task as waiting for the owner. An invalid `inbox-item-budget-lines` value is a finding in
  ordinary doctor as well (#319, #322).
- `review-report.sh lint --strict` now rejects a malformed or misplaced opening
  `Lens:` header and invalid fit fields; such reports previously passed (#320).

### Fixed

- `check-pr-review.sh` reports an unexpected launcher command failure as
  `<stage>/command-failed`; some such failures reported `interrupted`. `interrupted` now means
  a cancellation signal arrived. Exits are unchanged (#264).

## [3.6.1] — 2026-12-06 — configurable inbox budget

### Added

- Set `inbox-budget-lines` in `.prdkit/memory/config.md` to adjust doctor's inbox reading
  budget. The default stays 150 (also for an empty value, as with the other settings), 0 disables
  the budget check, and invalid values now make doctor fail. Inbox guidance shows how to keep
  entries short (#322; patch-level addition).

## [3.6.0] — 2026-12-06 — record hygiene signals and review onboarding

### Added

- Opt in to `review-onboarding.sh` with a committed `review-onboarding.json` to render a pinned
  review plan and compare it with read-only GitHub default-branch settings. Readback returns
  exit 3 for malformed, contradictory, incomplete or changing GitHub evidence, including
  lost visibility and advertised empty pages. A valid `host: none` plan returns exit 4 even
  without `--readback`. No existing gate behavior or output changes (#254; patch-level addition).

### Changed (breaking)

- Branch revisions of touched sibling change records now contribute to the review tier floor,
  even if a record was lowered, renamed or deleted before the head. A carrier that used to pass
  can now fail for under-declaring its tier (#306).
  Adoption: check earlier sibling record tiers before declaring the carrier, and obtain the
  resulting tier's reviews.
- Doctor reports change-record hygiene and oversized State sections at `file:line`; its JSON
  trace adds `record` and `record-state`. These advisories can make `doctor.sh --strict` exit 1
  where it passed before; ordinary doctor exit behavior is unchanged. Status adds per-change
  `merged_prs` and `planned_markers` to text and JSON, and can read merged PR evidence through
  the GitHub adapter (#172, #174, #177). Fenced or indented code and HTML comments in a record do
  not contribute to record advisories or outcome checkpoint exemptions; planned-marker counts
  use the same reader as doctor's planned-marker checks.
  Adoption: run `doctor.sh --strict` and trim the reported State sections or task and review
  residue before relying on it in CI.

### Changed

- Clarify what `publisher-approval: diff-carry` proves: a continuous push chain from submission
  to the current head with a byte-identical net PR diff. It does not verify that the pushes were
  base updates, who made them, or base changes reverted in between; the 3.4.0 entry's "after a
  base update" names the intended use, not a checked condition. Where approvals must stay bound
  to the reviewed commit, keep `exact-head`, which disables diff-carry (the closing-commit
  exception still applies). Documentation only; no gate behavior changes (#307).
- Review prompts check change-record hygiene, and closeout guidance covers decision disposition,
  live obligations during compaction, and tasks in non-final PRs (#176, #142, #172, #177; patch-level).

## [3.5.0] — 2026-12-05 — optional code host and path-based review policy

### Added

- Opt-in trusted `review-path-policy` raises the effective review tier by changed path and
  requires mapped lenses by path or effective tier (#253, #196; minor release). Opted-in
  gate output adds floor and lens evidence in text and `review_path_policy` in JSON; a missing
  exact-head lens, an approval minimum unmet at the lifted tier, invalid policy, an uncovered
  path, or an unavailable evaluator or trusted input can turn a pass into exit 1. In `host: none`,
  valid floors and lenses are advisory and invalid policy still fails. Absent-key behavior is
  unchanged when the trusted config is readable or demonstrably absent; an unreadable local
  config now fails instead of being treated as absent.

- `init.sh --host none` supports a complete offline Git lifecycle, including structural
  review and close without a PR, a full reviewed-commit locator in history, and local
  diagnostics and facts (#291). Local passes use exit 0 and `authority: structural`; T1–T3
  warn that approval was not host-verified. Switching to local mode retires unedited
  GitHub helpers; invalid host headers refuse. GitHub remains the default with its existing
  verdicts and file contract. The new manifest header changes its digest; refresh any
  pinned `adoption-manifest-sha256` in the normal reviewed upgrade, and regenerate cached facts.

### Changed (breaking)

- `cleanup-change.sh` now refuses any leftover `.prdkit/ledger`, including empty directories
  and other entries previously accepted (exit 1). The help drops the old spool instructions,
  and the generic local-state refusal takes precedence over layout and dirty-check errors.
  Remove or archive the leftover yourself before retrying. JSON message and skip reason text
  change; the JSON shape is unchanged (#248).
- Facts collection and `--verify` now refuse with exit 2 and `not collected: snapshot over budget`
  when the expanded HEAD tree exceeds 256 MiB by default (#270). No scratch or facts pack is
  written. Set `PRDKIT_FACTS_SNAPSHOT_MAX_BYTES` to override the limit; an invalid value also
  refuses (a decimal count of at most 18 digits). The facts format is unchanged, but the
  collector hash changes, so a pair collected before the upgrade fails `--verify` with
  `inputs changed`. Adoption: collect facts again after upgrading; a repository whose tracked
  files total more than 256 MiB (`git ls-tree -rl HEAD` sizes) sets the variable first.
- When a name required by a changed path has multiple matching runs from its bound App at
  the exact head, the path-conditional review gate now exits 1 with `ambiguous binding` unless
  the runs are verified retries within one GitHub Actions workflow run. The diagnostic names
  the check and counts its matching runs and suites. A binding can now fail even if it passed
  before, including when same-named jobs in one suite masked a failure. Verified retries count
  once, using the latest attempt. Use unique job names within and across workflows (#274).
- Parts can nest up to three levels through explicit `Parent` links, and delivery tooling with
  numbered obligations can declare `**Kind**: tooling` (#283, #284). Doctor now fails (exit 1)
  for previously accepted missing or mismatched parent edges, over-depth headings, and invalid
  `Kind` fields. `doctor --strict` also checks third-level references: an undefined
  `P1.1.3.B-01` citation now fails. As before, a table row whose first cell starts with a part ID
  defines a part wherever it appears. Rows with three-level IDs now define parts, and rows with
  four or more levels fail doctor. Status reports the newly recognized IDs and valid edges
  without changing its JSON shape.

### Fixed

- The `new-change.sh` error for an invalid numbered claim now says how to clear it at its
  source: a record, a history log entry, a local branch, a branch on a named remote, or a
  committed record on the current or an integration branch (#277). Numbering rules and exit status are unchanged.
- Publisher and lens approvals on the reviewed parent now count on a validated close-only PR
  head (#234). If a missing publisher or lens approval was the only blocker, the gate now
  exits 0 instead of 1 after closing. The JSON schema is unchanged. `close-change.sh` now
  asks to rerun the live gate and obtain fresh approvals if it requires them.
- The all-PR review launcher can select an implementing PR that modifies exactly one existing
  record with `**Step**: specified` at the merge base, after checking for an exact branch name
  and one introduced record. These PRs can now exit 0 if the native gate passes; they previously
  exited 1 with `select/assignment` (#269).
- Local review can pass against `master` when `main` is absent but `main/*` branches exist,
  instead of refusing with exit 2. A local close that refuses after the gate passes no longer
  prints `PASS` or the accompanying notes and warnings; its exit status is unchanged.
  `init.sh --check --host <mode>` now includes the selected host in the suggested upgrade
  command when switching modes (#291).
- An otherwise readable, LF-valid regular record at the trusted default branch, import base,
  or change start whose `**Tier**` cannot be parsed now sets a T3 floor and emits a warning
  instead of causing a refusal (exit 1). A valid T3 repair can pass (exit 0 with required
  reviews or in local-only mode, exit 3 in a GitHub preview). GitHub JSON includes the existing
  `warnings` field when this occurs. Git read failures, invalid LF text, and non-regular
  entries still block (#297).
- The review gate no longer counts an approval reported on a different commit when push activity
  identifies the current PR head as the tip at submission. A PR that passed using such an
  approval for a required publisher or owner slot now fails (exit 1), including with
  `publisher-approval: diff-carry`. The `reviews_repointed` evidence is unchanged (#299).

## [3.4.0] — 2026-12-03 — opt-in approval carry

### Added

- Opt in to `publisher-approval: diff-carry` on the trusted default branch to keep publisher
  and lens approvals from a verified submission-time branch tip across a byte-identical PR
  diff after a base update (#271). Carry requires an unbroken push history from submission to
  the current head. Explicit `exact-head` keeps the default output; only `diff-carry` adds
  `publisher_approval.mode` and `reviews_carried` to `check-review.sh --json`.

### Changed (breaking)

- The trusted `## Configuration` section now reserves `publisher-approval`. A malformed or
  duplicate assignment, or a value other than `exact-head` or `diff-carry`, fails the gate
  (v3.3.5 ignored the label). Before upgrading, remove or rename any unrelated setting with that
  name on the trusted default branch and keep at most one canonical
  `- publisher-approval: <value>` line.

The entries below shipped in 3.3.5 without a minor bump. They are restated here as they apply
in 3.4.0; the Adoption steps in the 3.3.5 section below give the remedies.

- (shipped in 3.3.5) After a base update leaves the PR diff unchanged, a review GitHub moved
  to the new head no longer counts as an exact-head review. Obtain a fresh exact-head approval.
  Alternatively, a T3 owner approval can carry under its own per-PR owner rules. Or opt in to
  `publisher-approval: diff-carry` (added above). Diff-carry covers only the latest eligible
  publisher or lens approval, given on a verified ancestor. It requires a byte-identical PR diff
  and a continuous push history. When carry cannot be verified, a fresh exact-head approval is
  still needed.
- (shipped in 3.3.5) A review submitted in the same recorded second its reported commit first
  appeared on the head ref counts on no commit, even without a base update.
- (shipped in 3.3.5) Once a review has been submitted, the gate requires the head ref's push
  activity and fails if it cannot read it, cannot establish when the head arrived, or the head
  repository has been deleted.
- (shipped in 3.3.5) A `**Tier**:` reason that names a tier other than the leading one is
  malformed. Since 3.4.0 a reason that repeats the leading tier is accepted again. Historical
  tier floors read past a `·` in the reason.
- (shipped in 3.3.5) Any trusted `.prdkit/memory/review-checks.json` must be a readable,
  regular Git blob; with the installed evaluator and Python 3.11+ it is validated as JSON and
  against the schema, and otherwise input not recognizable as a legacy map is refused.
- (shipped in 3.3.5) `init.sh --upgrade` rejects an invalid recorded `harnesses:` list.
- (shipped in 3.3.5) `new-change.sh` stops allocation on malformed or overlong numbering
  claims and rejects an empty or invalid `PRDKIT_NUMBER_LOCK_WAIT`.
- (shipped in 3.3.5) Bounds staging refuses revisions with more than 16 MiB of expanded
  `specs/` blob data, and the residue scan skips unsafe or oversized inputs with an advisory
  that fails `doctor.sh --strict`.

### Changed

- Documented the breaking changes and adoption steps shipped in 3.3.5 and restated the breaking changes above (#272).
- Clarified what GitHub Actions App bindings verify and how to configure CI for generated
  input sets (#274).
- Documented the review launcher's exact change-ID branch requirement for implementing PRs
  of a specified change (#269).

### Fixed

- The review gate accepts `**Tier**` reasons that repeat the leading tier and names the
  conflicting tier when a reason names a different one (#273).
- Owner answers replace an item's source, and the UI design list keeps only decisions in force. (#266)
- Hypotheses avoid strict input validation that could reject real use without waiving constraints,
  non-goals, or named enforcement. (#267)
- The constitution guidance explains how to require independent review for every substantive
  change while keeping medium findings advisory. (#275)
- Doctor shows merged change records held open only by an outcome checkpoint in a separate
  informational row that never fails `--strict` (#268). `doctor.sh --json` adds an optional
  `information` array when such records exist; exit status is unchanged.

## [3.3.5] — 2026-12-03 — path-conditional review checks and hardened review inputs

### Added

- Opt in to path-conditional review gating with a version 2 `review-checks.json` on the trusted
  policy branch. The gate requires successful exact-head runs from the configured GitHub Apps
  (#243).

### Fixed

- The review gate no longer counts a review that GitHub moved to a new head after a base update as a
  review of that head. It reads the head ref's push activity, counts each review on the commit it was
  given on, reports moved reviews as `reviews_repointed`, and fails when the activity cannot show when
  the head arrived.
- `cleanup-change.sh` identifies the nested `.git` directory or `objects/info/alternates` file
  that blocks retirement and explains what to do (#249).
- `cleanup-change.sh` pins the evidence publication destination so a moved staging directory
  cannot redirect the copy (#181).
- Review tier fields accept a leading `T0`–`T3` followed by a separator or a reason that names no
  other tier, and the gate distinguishes a malformed value from a missing field. Historical
  floors keep every tier a field names. (#252)
- Review history and tier checks ignore unchanged target imports from adoption or sync merges.
  Supporting files below a change directory no longer count as change records. (#251)
- `review_record_history` returns exit 2 with a record-format finding, distinct from clean history
  (exit 0) and unreadable history (exit 1). (#250)
- Review and closing guidance explains that the close commit voids exact-head owner decisions
  and how per-PR carry can preserve a T3 approval through the close. (#247)
- Doctor skips symlinked and oversized template-residue inputs, facts checks the bounds helper
  and its dependencies against the committed install manifest, and review bounds staging checks a
  preflight byte budget before writing anything. (#236)
- Doctor and installation checks validate manifest harness names without expanding filesystem
  patterns. (#193)
- Change allocation rejects malformed or oversized number claims and invalid lock waits with a
  clear error, generates the same ASCII slugs across locales, and inserts opened dates literally. (#147)

The following breaking changes and adoption notes were added after release.

### Changed (breaking)

- After a base update leaves the PR diff unchanged, a review GitHub moved to the new head
  no longer counts as an exact-head review. The gate uses the commit the review was given on
  when it can determine it.
- A review submitted in the same recorded second its reported commit first appeared on the
  head ref has unknown provenance and counts on no commit, even without a base update.
- Once a review has been submitted, the gate requires the head ref's push activity. It fails
  if it cannot read that activity, cannot establish when the head arrived, or the head
  repository has been deleted.
- A `**Tier**:` reason that names any `T0`–`T3` is malformed, even if it repeats the leading
  tier. A reason after `·` is part of the field unless the `·` starts another field.
  Historical tier floors also read past a `·` in the reason and retain every tier named.
- The gate requires any trusted `.prdkit/memory/review-checks.json` to be a readable,
  regular Git blob. With the installed evaluator and Python 3.11+, it validates JSON and
  schema for both formats; otherwise it refuses input it cannot recognize as a legacy map.
- `init.sh --upgrade` rejects an invalid recorded `harnesses:` list in `.prdkit/.manifest`
  before writing, rather than ignoring unknown entries.
- `new-change.sh` stops allocation on malformed or overlong numbering claims.
- `new-change.sh` rejects an empty or otherwise invalid `PRDKIT_NUMBER_LOCK_WAIT`;
  an empty value no longer selects the default.
- Bounds staging refuses revisions with more than 16 MiB of expanded `specs/` blob data
  counted per path. Bounds become unavailable and review-package context can be incomplete.
- The template residue scan skips unsafe paths (including symlinks) and inputs that would
  exceed 1 MiB per file or 8 MiB total. The resulting advisory fails `doctor.sh --strict`.

### Adoption

- Obtain fresh exact-head approvals for moved reviews. An eligible T3 owner approval can
  still carry from its original commit under [per-PR owner approval](docs/ci-gates.md#per-pr-owner-approval).
- Replace same-second approvals with fresh exact-head approvals submitted in a later
  second than the head's recorded push time.
- Verify that the gate runtime supports `gh api --paginate --slurp` and that its token
  can read push activity in the head repositories, including forks.
- Check existing `**Tier**:` lines on the trusted default branch for reasons that name a
  tier. Fix affected records there first: a PR touching one still fails while its trusted
  copy is malformed.
- Commit any `review-checks.json` on the trusted policy branch as a regular file and
  validate it against the [path-to-check map format](docs/review-packages.md#path-to-check-map).
- Correct the manifest's `harnesses:` list to use only literal names (`claude`, `opencode`,
  `codex`, `agents`), separated by commas or whitespace.
- Check existing claims against the [numbering rules](docs/commands.md) and fix any
  prefixes the allocator rejects.
- Unset `PRDKIT_NUMBER_LOCK_WAIT` for the default (120 seconds), or set it to one to nine
  ASCII decimal digits.
- Use `git ls-tree -rl <rev> -- specs/` to total blob sizes per path for BASE, HEAD and
  any historical scope revision. If a revision exceeds 16 MiB, trim or move excess content
  out of `specs/` and regenerate evidence from revisions within the limit.
- Check residue inputs with `doctor.sh --strict` in a trial upgrade; replace unsafe
  paths with regular in-repository files and bring scanned inputs within the byte limits.
- **Evidence only:** Commit `.prdkit/.manifest` with hashes matching the installed bounds tools
  and their dependencies. If the manifest is missing from the collected head or the hashes
  cannot be verified or do not match, facts marks bounds `unavailable`.

## [3.3.4] — 2026-11-29 — owner carry survives closing the change

### Fixed

- A carried T3 owner approval (`owner-approval: per-pr` or an `exact-head-opt-in` opt-in) now survives
  closing the change: the change's own log entry `.prdkit/history/log/<id>.md` no longer counts as a
  policy-surface edit, since the gate already checks its format at the head. Other `.prdkit/` paths,
  including `.prdkit/history/log.md` and other changes' entries, still require a fresh owner approval.

## [3.3.3] — 2026-11-28 — specified changes and opt-in owner carry

### Added

- Spec-first changes can merge a spec with `**Step**: specified` and keep their tasks and
  `planned:` markers open for implementing PRs. Status shows remaining tasks and age, doctor
  advises when no tasks remain, and the final implementing PR closes the existing record.
- Trusted `owner-approval: exact-head-opt-in` keeps T3 owner approval exact-head unless the
  owner posts an unedited `owner-approval: carry` conversation comment on that PR. Editing
  or deleting the comment removes that opt-in, and a later change request or dismissed review
  by that owner ends carry. Carry uses the same merge-aware policy guard as `per-pr` and
  reports the opt-in comment.

### Fixed

- Under `owner-approval: per-pr`, a carried T3 owner approval now survives a policy-surface
  change that came from the target branch: each net policy path since the approval must match
  the head's single merge base with the trusted target (mode and object ID, or absent in both),
  and `owner_approval.base` reports that merge base. The PR's own policy edits, a merge
  resolution that differs from the base (including one combining a PR edit and a base edit to the
  same path), multiple merge bases and unreadable trees still require a fresh owner approval on the
  exact head; the gate names the oldest commit and path when it can read them.
- `new-change.sh` no longer blocks numbering because an unrelated checkout uses the old history
  layout. It warns once per checkout and still counts its claims without changing it. An explicit
  number cannot take an old-layout plan reserved for another slug. Unreadable or ambiguous
  numbering inputs, and old layouts in the current checkout or integration tips, still block
  allocation.

## [3.3.2] — 2026-11-27 — per-PR approval policy guard

### Fixed

- Under `owner-approval: per-pr`, a carried T3 owner approval no longer counts when the net diff
  from the approved commit to the head touches `.prdkit`, `.product-kit` (including the gitlink)
  or `.github/workflows/`, contains a path Git quotes (such as a non-ASCII filename), or cannot be
  read; the PR then needs a fresh owner approval on the exact head. A policy edit later reverted
  in full still carries. When the gate finds a policy change, it names the first commit and path
  ([Per-PR owner approval](docs/ci-gates.md#per-pr-owner-approval)).

## [3.3.1] — 2026-11-27 — optional per-PR owner approval

### Added

- Trusted `owner-approval: per-pr` lets a T3 owner approval carry forward on the same PR from an
  ancestor, with the approved commit and subsequent commits reported. The default remains `exact-head`.

### Fixed

- Under legacy mawk, the trusted review policy parser no longer rejects valid account lists or
  misses headings indented by two or three spaces.

## [3.3.0] — 2026-11-27 — template residue check

### Changed

- Rejected `Bash(...)` entries in Claude tier tool lists now explain how to keep Bash out
  of reviewer tiers or restrict commands with Claude Code settings or project hooks.
  The customization guide also shows how to opt into scoped OpenCode V2 maker shell rules.
- The adoption guide explains how to bootstrap the review gate and when default-branch policy changes take effect.
- The review package index links one required companion for larger obligation lists rather
  than inlining bulky policy and excerpts. Missing optional exact-head CI is reported as
  not collected, not as an open question.

### Changed (breaking)

- Ordinary `--evidence` files now sit at `evidence/<basename>` (numbered for collisions),
  not `evidence/<repo-relative-path>`. Find the copied name and source in `manifest.tsv`.
  `evidence/facts/` remains reserved, so an ordinary evidence file whose basename is `facts`
  (ASCII case-insensitive, e.g. `proof/Facts`) is now refused with exit 1 even without `--facts`.
  Rename or stage such files under another basename, and pass a facts pair with `--facts`.
  Existing rounds are retained; rebuild to use the new layout.
- Review obligations over 2 KiB (up to the 16 KiB cap) move from `index.md` into a required
  `obligations.md` companion that the index links. Dispatchers and readers that consume only
  `index.md` must also read the linked companion. The package format moves from `package11` to
  `package14`: older rounds stay valid evidence but no longer count for same-head reuse, so build
  a fresh round instead of rewriting retained ones.
- The facts cache key moves from 4 to 5. Regenerate version 4 packs with `facts.sh`
  before verifying or attaching them; retained review rounds do not need migration.
- Facts no longer refuses a missing HEAD change record with exit 2. It may use historical scope,
  or write a pack with `facts.bounds.state: unavailable` and exit 0, even for an unknown
  well-formed ID. A checked inventory with valid scope but no bounds inputs reports `absent`.
  Bounds also become `unavailable` for a scope record that is executable, not LF-terminated, has
  other than exactly one valid Tier, or carries an unsupported State review field, and when the
  BASE or HEAD spec namespace preflight rejects an entry. That rejection can leave doctor,
  adoption and requested CI not collected. Review packages can then omit explicit spec
  `--context` files: a rejected HEAD capture skips the copy and records a gap, while a BASE-only
  rejection keeps the HEAD copy and records a gap for the BASE comparison. A successful build or `--verify` no longer implies a present
  record, collected bounds, captured context or green checks: read `facts.bounds.state`,
  `scope_revision`, each collector result, `bounds-status.txt` and the package manifest and gaps,
  then repair the scope record or flagged spec inputs and recollect where those are required.
- Fresh installs mark seeded Rigor `light` as unconfirmed; independent reviewers must not use it
  as owner policy. Ordinary `doctor.sh` advises on the marker and leftover fill-in slots in
  project seeds, with JSON trace counts `unconfirmed-default` and `template-placeholder`.
  The best-effort residue scan can miss slots in unusual Markdown and avoids reporting protected
  text in its documented subset. If strict doctor flags protected text, please report it. Escape
  the opening `<` (unless already escaped in the stock prompt) or use a plain fenced code block.
  **Fresh installs now fail `doctor.sh --strict`** until the project fills or removes the slots
  and the owner chooses Rigor and removes the marker. Existing projects with leftover scaffold
  can also fail strict doctor after upgrading, even with unmarked Rigor. Plain upgrade preserves
  an existing constitution without adding the marker; `--force` reseeds it. The review gate still
  reads marked `light` as `light`; the marker tells reviewers to ask the owner.
  `init.sh --check` now lists an untouched pre-marker constitution as informational `CUSTOMIZED`
  rather than `OUTDATED`, and install output reads `preserved` and "Preserved project-owned files"
  instead of `preserved (customized)` and "Modified since install". Update wrappers that parse
  those strings, and do not read preservation as a Rigor decision; confirm Rigor explicitly.

### Fixed

- Exact-head facts and review packages share a checked bounds inventory and scope validation.
  No spec inputs with a valid scope means absent; incomplete inputs or invalid or missing
  scope mean unavailable. Colliding evidence names use a short hashed fallback when a
  numeric suffix would exceed the destination's filename limit.
- Both bounds collectors check the `specs/` namespace and its ASCII case variants at BASE and
  HEAD. ASCII case-fold collisions, non-ASCII paths within that namespace, and unsafe entries
  make bounds unavailable. Facts skips its worktree snapshot on those rejections and still
  writes a pack. Snapshot collisions outside that namespace do not invalidate checked bounds.
  Review packages never label an unsafe HEAD reference as removed.
- Review packages no longer require full context just because neither revision has spec bounds.
  A missing or unrecoverable child record still produces the usual warning.
  Historical records and diagnostics remain review evidence, including for same-ID follow-ups.
  Absent conventional canon and optional trusted registry/config no longer create gaps, even
  in repositories with specs. Heads packaged in the older format can get a fresh
  round without migrating or changing earlier evidence. Identical rebuilds of a clean,
  matching current-format round are still refused.

## [3.2.0] — 2026-11-26 — lean review package

### Changed

- Review packages open with the full diff, verified facts summary when available, and a required obligations section. It keeps trusted policy separate and retains binding base obligations even if the change drops a parent or citation. Oversized or non-text excerpts and unresolved base sources require the full packaged context. `evidence/facts/` is reserved for the facts pair; collector commands are marked for maintainer reruns only.
- Review packages resolve Markdown reference links used in captured obligations, even when definitions are outside the excerpt. Undefined full or collapsed references require full context; ordinary brackets and task markers do not.

### Changed (breaking)

- `build-review-package.sh` reserves `evidence/facts/` for the verified facts pair. An
  `--evidence` input named `facts` or under `facts/` (any ASCII case) is refused, even without
  `--facts`; 3.1.5 copied it. Attach a `facts.sh` pack with `--facts`, which copies the cached
  pair to `evidence/facts/{summary.md,index.json}`, instead of passing its files with
  `--evidence`. Move other evidence out of a top-level `facts/` directory before attaching it.
  Packages built by earlier versions are not reused: the completion format changed.
- The facts key moves from 3 to 4. `facts.sh --verify` fails on a pack collected by 3.1.x, and
  `--facts` copies files without upgrading them. Recollect cached or CI-restored facts packs
  with `facts.sh` before verifying, attaching or restoring them.
- `context-manifest.tsv` keeps its eight columns, but rows now carry BASE and HEAD provenance.
  `source_rev` is `BASE` for unchanged or binding base text, not always `HEAD`, and the
  `obligation` labels changed: an explicit `--context` snapshot, always `whole-file` in 3.1.5, is
  now `reference-shared`, `reference-proposed` or `explicit-snapshot`, and automatic canon rows
  labelled `canon` can become `reference-*` rows. Excerpt rows can share a snapshot's
  `source_path` and `source_blob`. Tools that read the manifest should select an explicit snapshot
  by its exact `artifact` path (`context/<repo-relative-path>`), then check `source_blob` and read
  `source_rev`, not match HEAD-only rows or 3.1 labels.

## [3.1.5] — 2026-11-26 — tier least privilege

### Added

- Agent tier maps can opt into Claude tool allowlists and ordered resource-scoped OpenCode V2 permissions. Claude tool lists compose with skill projection and restore the previous native `tools:` field on opt-out.

## [3.1.4] — 2026-11-26 — agent skill projection

### Added

- Neutral agents can opt in to up to 32 vendored skills: project plugin-qualified Claude references and OpenCode V2 skill permissions, with evidence notes for skills that need an unavailable shell. Removing the declaration restores renderer-managed Claude fields to their pre-opt-in state. Render and `--check` refuse damaged ownership records, including blank values. Agents that never opt in keep their native skill configuration.

## [3.1.3] — 2026-11-26 — agent tier projection settings

### Added

- Agent tier maps can opt in to Claude effort, deny-by-default OpenCode V2 permissions and `model#variant` syntax, and an OpenCode prompt preamble. Undeclared settings keep existing render behavior.
- Opt-in rendering reports actual YAML anchor/alias syntax and invalid option cells before writing without mistaking scalar text for references. OpenCode model bans check the base ID in managed and hand-owned projections with simple top-level inline or single-token block scalars; unsupported model forms are reported rather than skipped.

### Fixed

- Agent rendering and `--check` reject noncanonical frontmatter delimiters and CRLF in files with frontmatter, even without optional settings or model bans. This prevents a 3.1.2 bug that could erase project-owned metadata by treating the file as headerless. Doctor and adoption inspect projection delimiters only for managed projections with an active tier baseline or files covered by configured model bans.

## [3.1.2] — 2026-11-25 — exact-head review facts

### Added

- `pr-state.sh` snapshots GitHub PR facts and `ci-wait.sh` waits for required checks on an exact head, with optional signature-based job reruns.
- `role-digest.sh` extracts role-specific policy sections with source ranges and Git blob hashes for local review evidence.
- `facts.sh` collects and verifies exact-head review facts, with an optional consumer-owned map of changed paths to required checks.
- The review workflow attaches a facts pack only after successful collection and a matching change and commit range; the GitHub review gate is unchanged.

### Fixed

- `doctor.sh` reports a dangling test symlink as an advisory and continues scanning other files. `--strict` treats it as a finding.
- The PR review launcher refuses promptly if a guard exits before readiness and removes scratch after a capture failure when process shutdown is verified.
- The PR review launcher’s failure FIFO descriptor regression on macOS CI fails instead of skipping if the observer is unusable.
- Review-report help and the workflow clarify that only lint with the coordinator's saved scaffold verifies stamp values.

## [3.1.1] — 2026-11-25 — focused spec retrieval

### Added

- `read-spec.sh --index` lists headings and reading-line counts; `--section` reads one section by heading or ID with its source blob and original line numbers.

### Fixed

- The review launcher reports `policy-ref-required` when `--policy-ref` is given without a
  value and is followed by another flag, instead of a generic usage error. `docs/ci-gates.md`
  now says that T comes from the PR's target and only P from the pinned branch, and that the
  two live-default checks are snapshots.
- Spec navigation recognizes valid footers on BusyBox awk and excludes them from reading budgets
  there. `--target` reads keys literally instead of decoding awk escapes outside the documented key
  syntax. On BusyBox, footers that remain invalid may now report a more specific reason.
- Seven template placeholders that Markdown parsed as hidden HTML blocks now start with `\<`,
  so they render as visible text.

## [3.1.0] — 2026-11-25 — pinned review policy branch and complete tier floor

### Added

- Scaffold, lint, and normalize local review reports with `review-report.sh` without changing the GitHub review gate.

### Changed

- Versioning is documented as 3.x.y in the changelog, CONTRIBUTING and the kit's constitution:
  breaking changes bump the minor number, not the major.

### Changed (breaking)

- The 3.1 review launcher requires `--policy-ref <branch>` (#198). Edit the registered
  required workflow once to pass the literal name of the protected default branch. The
  launcher refuses if the live default differs from that pin, the repository ID does not
  match the authenticated event/environment, or the fetched policy tip differs from the
  API-bound commit. The pinned branch's policy must still approve the PR target. Follow the
  "3.1 workflow migration" steps in `docs/ci-gates.md`: pin the literal branch name in the
  workflow itself (for example `main`, not `refs/heads/main`), roll out the updated workflow and
  the 3.1 launcher together, and verify that the host requires the updated workflow before
  resuming merges.

### Fixed

- The review gate enforces and names the highest trusted tier across every change record touched in the branch's history (#197).

## [3.0.0] — 2026-11-24 — native GitHub review gate and optional UI design summary

### Added

- Projects with a UI can opt into `specs/design.md`, a short L1 summary for direction,
  composition, copy and owner decisions. The installer provides the template without creating
  a spec file; doctor checks its structure when present.
- Optional `review-lenses` maps registered reviewers to GitHub accounts. One App can cover
  several areas; the gate reports the approving account and review per area. With lenses
  configured, T3 needs a mapped `design` approval plus a separate owner approval (#161).

### Changed

- Upgrades remove retired kit files with unchanged content, list retired files kept for manual
  follow-up, and warn about tracked references to removed files. Upgrades refuse if sparse
  checkout excludes a retired tracked path.
- Reviewers submit approvals or changes requested directly on GitHub under their own
  identities. After a local close, push the closing commit for its required reviews.

### Changed (breaking)

- The 3.0 gate checks native GitHub reviews on the exact PR head. T0 needs no approval;
  T1–T3 need an independent publisher, and T3 also needs an owner. An ID in both roles
  counts only as owner. The PR author counts for neither. Open objections block every tier
  across pushes until the objector approves the current head or the objection itself is
  dismissed (#138).
- Review policy requires a unique Configuration heading. Comments and fenced examples
  before or within that section are rejected.
- Upgrading a 2.x install is one coordinated cutover; the 2.x and 3.0 gates accept no common
  policy, so never merge the policy change on its own:
  1. Pause merges. The 3.0 gate ignores 2.x receipts, so an unsettled receipt failure stops
     blocking. Settle every one under the old gate first. To carry one over instead, an
     account the 3.0 policy lists (`review-publishers`, `review-lenses` or `review-owner`),
     other than the PR author, must request changes on each affected open PR, and the new
     gate must report it as blocking before merges resume.
  2. In one change on the trusted default branch, bump the kit pin, run `init.sh --upgrade`,
     set `review-host`, `review-publishers` and `review-owner` as described in
     `.prdkit/templates/config-template.md`, and drop `review-publisher-isolation`. Switch the
     registered required workflow to the 3.0 launcher in the same cutover. The upgrade removes
     the retired review scripts unless they were edited, and lists any it keeps.
  3. Resume merges. GitHub does not rerun the required workflow when a review is submitted or
     dismissed: request a full rerun after every review change and again just before each
     merge, and do not use unattended auto-merge (`docs/ci-gates.md`, "Refresh the required
     verdict").

### Removed (breaking)

- Removed receipt publication, replay, snapshots and cross-head approval inheritance.
  The native gate rejects the retired `review-publisher-isolation` setting.

### Fixed

- Focused review packages require a trusted integration ref with a unique matching
  merge base before allocating a round. An ambiguous ref cannot disqualify a valid one.
- Review configuration uses ATX headings only. A visible heading underline refuses the
  entire policy instead of letting an example open or end the configuration section.
- The launcher refuses a pass when the native result does not match the checked head,
  trusted target, or required review roles and areas.

## [2.2.0] — 2026-11-24 — tracked history, coverage check and checked owner quotes

### Added

- Compaction can index closed changes even after an earlier change stays open. Add exact
  closed-number ranges to the archive's **Log condensed through** line and retrieve the full
  entries from Git. A separate **Allocated through** line preserves the allocation floor if
  a sparse member is omitted. Explicit numbering must exceed that floor and the highest ID
  visible in the checked archive indexes, logs and change records. Existing cutoff-only
  archives in the supported format need no allocation-floor migration.
- Pull request CI shows which changed test suites fail before the fix and pass on the PR head.
  With no changed suites the check passes, including for `fix` titles. Otherwise,
  conventional `fix` titles require at least one reproducing suite; other titles are advisory.
  Base and head run on separate hosted runners, so a base worker cannot answer a head test.
  The check compares one-day result artifacts; missing or incomplete evidence fails the check.
- Holds and waivers can keep long verbatim owner quotes in `specs/authority.md` using
  checked references. Status and doctor validate the references without shortening the
  scope or end condition in the row. No migration needed.

### Changed

- Spec-only reviews judge edits at their spec level and defer test procedures to the
  implementing PR. Acceptance names observable outcomes; review gates are unchanged.
  No migration needed.
- Change tasks describe outcomes, dependencies and named checks. The delivering PR deletes their
  lines without checking them off or logging them; an optional `Drops:` line distinguishes
  dropped tasks. Keep execution details in the ignored plan or PR.

### Changed (breaking)

- Closed changes and the archive now live in tracked `.prdkit/history/`, not in `specs/`.
  From the project root, run the lines for the paths you have, then commit the move:

  ```bash
  mkdir -p .prdkit/history
  git mv specs/log.md .prdkit/history/log.md
  git mv specs/log .prdkit/history/log
  git mv specs/archive.md .prdkit/history/archive.md
  ```

  If the destination `log/` already exists, move the remaining entry files individually;
  do not nest the directory or overwrite entries. Update stale worktrees and integration
  refs before allocating or closing changes. Keep `.prdkit/history/` tracked and ignore
  `.prdkit/cache/`, not all of `.prdkit/`. The installer warns about blocking ignore
  rules without rewriting them. Update the folded log header to match
  `history-log-template.md`, and remove any links to history from the spec.
  Preserve the archive's condensed numbers and allocation floor. If a sparse index points
  to the old path, commit its referenced folded log at `.prdkit/history/log.md` on a durable
  Git ref, and point the index to that snapshot. For a cutoff-only index, keep the bare
  cutoff and move the old Git locator to a separate archive note. No old-path reader is provided.
- Each close row is at most 200 characters, including its date, change ID and any tags:
  `<intent> — <IDs and parts> — <disposition> — <PR>` after the prefix. Shorten existing
  overlong live rows; leave task lists and acceptance evidence on the PR.

### Removed (breaking)

- Removed kit migration guides and cutover/restructure instructions, installer retirement and
  review-migration flags, historical State verdict and receipt clearance paths, reviewer
  registration via the capabilities table, and compatibility readers for old install manifests,
  feature counters, programme checkpoints, inbox entries and agent tier maps.
  Review requires a per-change close entry at the closing commit. Agents must migrate an older
  install manually; Product-Kit provides no migration tooling. Ordinary upgrades and consumer
  data-migration guidance remain.
  To upgrade a 2.1 install, first delete `.prdkit/scripts/bash/review-legacy-lib.sh` and
  `.prdkit/scripts/bash/review-upgrade-lib.sh` and their `.prdkit/.manifest` lines, commit, then
  run `init.sh --upgrade`. Otherwise the upgrade refuses because the manifest lists files the kit
  no longer installs.

### Fixed

- Opening a change in a partial clone reads the pinned template without fetching and
  stops before creating a worktree if the template object is missing. Review still
  recognizes integration branches configured in a locally available policy on older Git.
- PR review launcher groups now have live guard leaders that signal only their own groups.
  The launcher checks for surviving members without waiting for a leader and confirms the
  groups are absent at the kernel level before deleting scratch. If it cannot verify shutdown
  or output drain, it refuses and retains scratch.

## [2.1.0] — 2026-11-23 — task parts, change tags and fail-closed verifiers

### Added

- Changes can group tasks by part and carry lowercase tags into the close log. Parts can
  declare one level of subparts. Doctor checks task assignments and parent links, and status
  reports the optional data without treating it as acceptance. Opening a change checks tags
  from customized templates before creating the record. No migration needed.

### Changed

- **Faster contributor CI.** Two Ubuntu shards run the complete shell suite alongside a
  separate checks job, and four macOS shards keep the existing native coverage. The runner
  balances suites by measured duration and logs per-suite seconds. Required check names and
  release gating are unchanged; all expected jobs must succeed. New PR commits cancel
  superseded runs for that PR without cancelling main or manual runs.
- Cleanup and close tests now run against seeded combinations of local Git states and
  check that commits and working files survive. The generator is test-only.
- `new-change.sh` emits only a one-line outcome checkpoint pointer by default. Use `--programme`
  to include the commented scaffold for a programme or continuing queue, even if the customized
  change template omits it. Existing records are untouched.

### Fixed

- `init.sh --upgrade` accepts any 2.x install and skips the 1.x review transition for it. It
  previously refused installs newer than 2.0, so a 2.1 install could not upgrade.
- Adoption (including pinned-source proof), delivery, doctor, status, and change-close
  preflight fail rather than treating an incomplete inventory as clean. Parsed spec input
  and line-oriented verifier evidence require LF line endings and a final newline;
  `read-spec.sh --raw` still returns the original bytes.
- Docs-only review passes report the path and blocker checks without claiming receipt coverage.
- Test suites can no longer consume the runner's pending suite list via stdin. The runner
  fails if the number of suites run differs from the plan.

### Documentation

- Document safety invariants and threat models in the worktree, close, publication, adoption,
  review and upgrade scripts. Contributor and review checklists now ask for those contracts
  to be checked when the scripts change. Script behavior is unchanged.

## [2.0.3] — 2026-11-22 — review bindings and concurrent evidence preservation

### Fixed

- Review fingerprints bind shared-log edits, including compaction and changes to other
  entries. T0 automatically exempts only the record and its validated closing metadata.
  The shared-log line must match the one at record deletion; other edits follow normal
  tier and allowlist rules. A legacy-only or locally unverifiable receipt cannot grant
  coverage or clear a blocker. Its reviewer still needs a corrected full PASS.
- Concurrent cleanup runs publish evidence without replacing an existing copy. Matching
  bytes are accepted; a conflict leaves the losing worktree in place. Publishing new
  evidence requires hard-link support in the destination directory. Cleanup pins its
  private staging directory and rechecks the published copy's identity before retirement.
- Review package reuse compares the previous range against its original base tip and
  checks the recorded patch start, trusted policy, automatic context and artifact inventory.
  A partial integration, context gap or incomplete restore gets a fresh package.

### Adoption

From 2.0.2, pin `v2.0.3` and run `bash .product-kit/scripts/init.sh --upgrade`.
Existing receipt fingerprints are unchanged when the reviewed delta did not edit the
shared log (or only added the selected change's valid close line). For in-flight changes
with any other shared-log edits, regenerate the review package and publish fresh full
reviews against the corrected fingerprint. Old receipts keep their original scope and
blocking verdicts still stand; do not rewrite them. Update the kit
on all gate and publication checkouts together. Older packages remain on disk but do not
qualify for automatic reuse.

## [2.0.2] — 2026-11-21 — safer worktree cleanup and complete review patches

### Fixed

- **Doctor reports reading-budget excess and overdue compaction.** Text and `--json`
  add the total reading lines over budget (`budget_excess_reading_lines`), independently
  of advisory count. Doctor shares status's compaction accounting, including pending
  log entry files, and advises at ten closes. CI guidance distinguishes the default-branch
  ref and objects needed for "Merged without closing" from the full history recommended for
  "Closed without a log entry."
- A recorded HOLD still applies after its `until=` date or condition. Status and doctor flag a
  past date as a reminder for the owner to confirm or lift the hold. Text output and JSON keep
  their formats; a past-date HOLD now reads `DUE` (`state: "due"` in JSON) instead of `EXPIRED`
  (`"expired"`) and remains eligible as the longest pole. WAIVER expiry is unchanged.
- **Pinned-source installation proof (#103).** `check-adoption.sh --require-source`
  compares installed kit-owned bytes, Git executable modes, command links and managed
  sections with local source objects at the consumer's committed gitlink. `--head <commit>`
  verifies committed installation objects independently of index/worktree substitutions.
  Installer and verifier share the path mapping; customized conffiles and unmanaged text
  remain project-owned. Explicit adoption pin/hash restrictions still bind. Strict failures
  never fetch or install; source-less integrity checks report `source_verification:"not-requested"`.
  This is installation proof, not review exemption, source provenance or release approval.
- A failed close no longer leaves an empty log entry behind. Retry the same close
  after the write error clears; the change record and index remain intact. Publishing
  requires hard links in `specs/log/`. If the filesystem does not support them,
  move the checkout to one that does and retry.
- Cleanup moves the entire worktree registration and any live checkout into a reported
  `prdkit-retired/` slot. It roots the retired HEAD, reflog objects and staged tree under
  `refs/prdkit-retired/<slot>/` in the main repository; no mirror is needed. Never retire an
  active checkout. Busy registrations and unmerged indexes are refused. Batch pruning checks
  all candidates first and reports progress if a later retirement fails. New changes leave
  stale registrations alone. Cleanup checks recovery objects before reporting success and
  refuses linked evidence paths in either checkout. Retirement keeps objects reachable across
  interruption, including conflict-undo blobs and private reftable reflog entries, without
  retaining unrelated branch history. Forced cleanup preserves intent-to-add entries and
  their unstaged file contents. Unborn checkouts stay in place. Explicit pruning targets only stale
  registrations; removing one change leaves unrelated registrations alone.
- Cleanup refuses unsupported layouts, including embedded submodule stores, dependent
  linked checkouts and cross-filesystem moves. Plain paths still work on older Git;
  relative registration pointers resolve from their administrative directory.
- Cleanup no longer merges legacy ledger spools. If one remains, cleanup stops so you can
  archive and remove it without losing events.
- Review packages show changed submodule pins even when configured as ignored. Full and
  focused patch paths are checked against the Git trees before the round can complete.

### Documentation

- Document the Git identity used by `close-change.sh` and how to set an agent's author and
  committer identity for the closing commit.

### Adoption

From 2.0.1, pin `v2.0.2` and run `bash .product-kit/scripts/init.sh --upgrade`.
There is no record, receipt or configuration migration. Old review packages remain on disk
but do not prevent a new round. Regenerate and independently re-review packages that may
have omitted a submodule pin; an existing verdict does not establish review of an unseen patch.

## [2.0.1] — 2026-11-20 — review recovery and change lifecycle fixes

- Receipt repair restores the publisher's saved verdict for the original host review.
  Publication syncs the payload and the pending-review ID before submitting a COMMENT;
  `--resume` can reconcile an interrupted attempt with a unique unedited host review.
- A legacy review line introduced under a different change ID retains its own blocker.
- Worktree cleanup requires submodule commits to be reachable in the main checkout's
  submodule. Fetch into a ref there if cleanup cannot verify a surviving copy.
- Closing a change refuses linked record and log paths before writing an entry.
- The upgrade inventory follows the effective origin fetch URL and distinguishes an unknown
  open-PR inventory from a successful empty list.
- Review packages read Parent independently of Opened. Doctor advises on missing, blank or
  duplicate Waiting on and Next fields in State; status reports each field's condition.
  State ignores fenced examples and HTML comment blocks whose `<!--` starts a line
  (after optional whitespace). A comment marker after prose or a field value is literal text.

### Adoption

From 2.0.0, pin the patch on a clean upgrade branch and run
`bash .product-kit/scripts/init.sh --upgrade`. No record or receipt migration is required.
Refresh the trusted publisher installation as well. **Runtime requirements are unchanged
from 2.0.0.** Online publication uses the system `dd` on Linux and macOS to sync files and
directories; closing uses the existing shell tools. Neither operation needs Python or Perl.

## [2.0.0] — 2026-11-19 — authenticated PR reviews and safer upgrades

Review verdicts now live on pull requests and bind to reviewed content. This release also
changes how installations opt into agent tiers and how closed changes write their log entries.
The public command surface is unchanged.

### BREAKING: upgrading from 1.5

1. **Land review policy under 1.5 first.** Set `review-host: github`, numeric `review-publishers`
   and `review-owner` identities, and `review-publisher-isolation: required` in
   `.prdkit/memory/config.md` on the default branch. Ensure that branch has exactly one valid
   `Rigor` line and an eligible reviewer registry. Establish `origin/HEAD` after fetching full
   history; explicitly allow any other review target in `review-integration-branches`. Allow
   literal `review-t0-paths` there if T0 should cover docs beyond the record and log. Get the
   trusted receipt publisher working before the upgrade PR needs receipts.
2. **Install on a clean upgrade branch before editing records.** Pin and commit `v2.0.0`, then run
   `bash .product-kit/scripts/init.sh --check`. Plain `--upgrade` refreshes kit-owned files
   when neither the trusted tip nor the checkout has active 1.x Review lines; otherwise it
   refuses and directs you to `--upgrade --migrate-reviews`. Use
   `bash .product-kit/scripts/init.sh --upgrade --migrate-reviews --dry-run [--json]` to preview the
   blocker and fresh-review inventory, then run without the preview flags to install. The report
   needs `jq`; `gh` and locally available history enable the open-PR scan. It never fetches,
   posts a review, or edits records. Reconcile local edits to managed files slated for replacement
   or deletion; customized project-owned templates and memory are kept. Update configured
   adoption pin and manifest hash together. See the
   [migration guide](https://github.com/pevyhlas/product-kit/blob/v2.0.0/docs/migrating-to-2.0.md)
   for preflight and retry details. After installation, if using the native gate, create the
   upgrade PR's numbered record with `new-change.sh --no-branch`, then commit it and review
   and close the upgrade with that record as the carrier. A 0.x install must upgrade and
   complete its cutover under 1.x first.
3. **Re-review open PRs and update CI and closing calls.** Merge the upgraded default branch into
   each open PR. A trusted publisher posts new v3 receipts with `publish-review.sh` from trusted
   code; no 1.x PASS or prior PR's PASS grants coverage. A legacy FAIL, blocking count or
   unreadable line needs a clean full native PASS by that reviewer with historical proof
   (`--clears-legacy` for genuinely empty content); owner or unnamed blockers need native owner
   approval with historical proof. Use `check-review.sh --pr <url>` with `gh`, `jq` and complete
   host reads in every tier; pass the actual target as `--base origin/<target>` and pass `--pr <url>`
   to `close-change.sh` too. Remove `--verify-reports` from invocations.
   Offline previews never authorize a merge (a would-pass exits 3).
   T3 needs fresh native owner approval for the reviewed
   L0/L1 slice. A standing changes request or dismissal blocks even exempt PRs until the same
   owner clears it with valid approval. The trusted all-PR launcher is available, but immutable
   workflow registration, a clean pre-shell bootstrap and host enforcement verification are
   consumer work. Keep existing wrappers and stronger controls until those gates are proven.
4. **Choose optional agent tiers and remove retired calls.** Fresh installs and 1.5 installs
   that hadn't used agent tiers need `--with agent-tiers` to install or retain the renderer and
   neutral definition template; existing definitions or a vendored baseline keep the subsystem.
   Remove CI and script calls to the execution ledger and retrospective helpers. Upgrade removes
   the recorded helpers and unedited seeded ledger policy; fold or delete an edited policy
   yourself. Old ledger and retrospective data stays ignored and is still preserved on worktree
   cleanup. Remove obsolete `retrospective` and `agent-optimization` config keys if present.
5. **Read both log locations.** New closes write `specs/log/<id>.md` with at most 300 characters
   of log text. Existing `specs/log.md` entries need no migration; compaction folds entry files
   into it. Update any consumer tools that only read or write the shared log.

**Deferred to 2.1 (not shipped):** evidence-based addition or removal of reviewers (C4); the
remaining review follow-ups (C5 and C7b) and stable ruleset integration; doctor reporting of
aggregate reading-budget excess and overdue compaction (#105); pinned source-object verification
(#104); and remaining receipt acceptance work: historical replay, reviewer-model provenance in
receipts, and wrapper removal.

### Added

- **Trusted all-PR review transport (#115).** The installed `check-pr-review.sh` binds the live
  repository, PR head, target and trusted policy, acquires fetch-only objects, and selects a
  carrier from complete history. It runs one native gate with its helper closure (including the
  navigation parser) from the trusted policy snapshot. The native gate runs as the registered
  workload process; its result, diagnostics and per-owner barriers are preserved, with bounded
  execution and cleanup. The launcher does not install or register a required workflow,
  authenticate its own source, or establish enforcement by itself.

### Changed

- **CI completion bounds (#114).** Linux/native-macOS job caps are 45/90 minutes so the
  expanded verification suites, legacy-AWK checks and lint can complete. Review-upgrade tests
  reuse an initialized seed with independent case copies (#116); installed behavior is unchanged.

- **Project-owned lifecycle orders (#109).** An optional `**Stages**: A > B > C` header in
  `specs/product/lifecycle.md` (or the single-file spec's `## Lifecycle` section) replaces the
  built-in order for doctor, status and bounds. Multiword names, summary stage columns and
  split stage details share that order. Invalid declarations/Now/Next fail diagnostics;
  custom-order unknown markers fail too. Status/bounds now refuse unknown markers instead of
  silently classifying them as current, including with the default vocabulary. Existing valid
  default-stage sources and project-owned templates remain compatible; no stage is advanced.

- **Generated navigation budgets and compact reads (#110).** A conservative
  `prdkit:navigation:v1` footer keeps same-file tracking references clickable while excluding
  validated definitions from prose budgets. `read-spec.sh` uses that same recognizer before
  text reaches routine agent context, retaining IDs, authored references, original line numbers
  and source/content identity; `--raw`, `--stats` and `--target` keep raw reads, accounting and
  individual lookup available. Malformed/mixed/conflicting/unknown blocks stay visible and
  counted with diagnostics. Instruction-file byte budgets, raw integrity and review inputs stay
  raw. This supplies no tracker/export adapter and makes no tokenizer-performance claim.
  Parser execution failures fail doctor explicitly rather than leaving budgets unverified in
  an apparently successful report.

- **Targeted review packages (#106).** Later packages distinguish native retained coverage,
  review actions and conditional prospective carry through an optional advisory scope map.
  The existing gate exports additive diagnostics without changing its verdicts or JSON fields.
  Equal reviewed content refuses before round allocation, including omitted `--since` with a
  completed binding; concurrent identical requests cannot create duplicate rounds. Object-bound
  child context includes referenced blocks, complete bounds and required parent obligations,
  not a whole-parent default. Structural previews remain usable without host tools; unknown
  authority/context and every existing blocker remain explicit. See `docs/review-packages.md`.
  Later corrective coverage also exercises complete identity accounting, single-object inputs,
  literal spec paths, disjoint context artifacts, explicit parent anchors and pre-allocation
  unknown-object refusal, with deterministic lock and artifact-preservation negative controls.
  Guard acquisition/cleanup also exercises nonregular entries and interrupted contenders;
  partial completion bindings remain incomplete evidence rather than blocking previews.

- **Review verdicts bind content fingerprints, not commit ranges (breaking; closes #66 and #86).**
  A verdict used to name a hand-typed `<base sha>..<head sha>` range and coverage was proven from
  commit ancestry, so a base merge, an edit reverted before a base merge (#86), a narrow range
  starting at a record-only commit (#66), a rebase and a squash all voided reviews of unchanged
  work.
  - Receipt ends are `start` (no change) or `fp1:<sha256>`, the change's delta from where it
    leaves the trusted base, outside its own record and log, canonicalized by
    `review-fingerprint-lib.sh`. A blocking verdict may use `none`, which names no coverage.
    The publisher computes the tokens; nobody types them.
  - `check-review.sh` links verdicts by content and replaces ancestry chaining: a verdict holds
    across record-only commits, a reverted edit, a rebase, a squash and a non-overlapping base
    merge, and lapses on a real fix or an overlapping base merge. Overlapping means the base's own
    changes touch a line the change adds or removes, or one of the 3 context lines around it, or
    base and change both touch a binary file, a symlink, a submodule, a file the change adds or
    deletes, or a mode (a mode change binds the file's exact objects); where the edited lines'
    surroundings repeat in the file, the file is bound to its exact objects, so an edit moved to
    another identical block never shares a fingerprint; a conflict resolved by keeping the
    reviewed lines overlaps too. A failing
    reviewer's narrow re-review of the fix carries the other approvals forward. `--json` adds
    `fingerprint`. A criss-cross history (two merge bases) fails closed. The engine lives in
    `review-coverage-lib.sh`; extracting it did not change the content-coverage rules.
  - `build-review-package.sh --since` accepts any earlier reviewed head except HEAD, also one a
    rebase or squash left out of HEAD's history, and prints `FINGERPRINT` and `SINCE_FINGERPRINT`
    in its JSON and index. The offline gate now also uses `mktemp`, `wc`, `sort` and a SHA-256
    tool (`sha256sum`, `shasum` or `openssl`).

- **Verdicts are authenticated PR receipts (breaking; #69, #100).** `publish-review.sh` replaces the
  unreleased `record-review.sh`. It posts a submitted COMMENT review through a listed publisher,
  then reads it back through GraphQL to verify its numeric author identity, review id, intact
  body and null edit markers. Record text and pasted blocks never grant approval. `--from-report`
  compares the report's final verdict/count lines; `--dry-run` encodes JSON with jq but makes no
  host call. Publish logs retain the original payload outside working trees, under the absolute
  Git common directory's `prdkit/receipts/`. They must never be maker-writable; symlinked log
  components are refused. Unreleased builds used `.prdkit/cache/receipts/` logs; those logs are
  no longer read or migrated. Tagged 1.5.0 had no publisher log to migrate.
- **The merge gate requires the host in every tier.** `check-review.sh --pr <url>` needs `gh`,
  `jq` and complete API reads even for T0 and record-only changes: only the host can show that no
  FAIL stands. Host unavailability means merging waits. `--receipts <snapshot>` and checks with
  no source are unauthenticated local previews; a would-be pass exits **3**, never 0. JSON
  `result` is `preview` whenever authority is not `host`, including blocked or unavailable
  previews; consumers must also inspect problems and exit status (1 failure, 3 would-pass).
  Snapshot
  and structure-only paths remain gh/jq-free. Removed `--verify-reports`, `report_verification`
  and the old report matcher. JSON now reports authority, receipt/blocker counts, legacy blockers
  and native owner metadata.
- **Native owner barriers precede every coverage exemption (#108).** CHANGES_REQUESTED blocks the
  current PR at all tiers, record-only closure and renamed/deleted/missing carriers. DISMISSED
  is a distinct revocation barrier. Each numeric owner actor must clear its own barrier with
  a later valid native APPROVED review; another owner's approval, COMMENTED/PENDING, record
  text and tier edits cannot clear it. Invalid later approval leaves the negative standing.
  Otherwise exempt, event-free PRs need no positive owner approval. JSON preserves existing
  fields and adds `owner.actor` and per-actor `owner.barriers` with review/state/reason.
  Preview snapshots use `prdkit-receipts 2` with actor-bearing owner rows. Only users of
  unreleased builds with actorless snapshots need to recapture them; tagged 1.5.0 did not
  use receipt snapshots. Verdict receipt v3 and `fp1` are unchanged from those builds.
- **T3 uses the owner's native approval.** The latest decisive APPROVED review, with no
  standing owner barrier, must bind the checked head's L0/L1 slice. Code fixes and rebases
  can keep approval; L0/L1 edits lapse it. The GraphQL approved commit must match the head
  reconstructed strictly before submission from the activity log, including merge pushes and
  deciding-window continuity. Same-second ties or aged-out activity fail closed and need a new
  push (record-only is enough) followed by re-approval. Retention is unknown. A missing approved
  commit names the fetch needed. Owner text, State lines, receipts and relays never count; T3
  needs a PR the owner did not author.
- **Verdicts are PR-scoped.** An earlier delivery's PASS never covers a new PR, even for equal
  content. Standing FAILs carry from closed, unmerged PRs of the same head branch; other changes'
  FAILs on this PR block too. Merged PRs supply only restatements. Renaming a head branch can
  escape closed-PR carry; this remains a residual risk.
- **Trusted receipt policy is required.** Merge `review-host: github`, numeric
  `review-publishers`, personal numeric `review-owner` ids and `review-publisher-isolation` to
  the default branch first. The kit's isolation choice is `required`: a publisher cannot also
  author the PR. It proves account separation, not machine separation. Explicit `shared` warns
  that receipts bind content, ordering and counts, not reviewer independence. Do not list the
  shared `github-actions[bot]` account; prefer a reviewer-controlled App credential or a human.
  Removing an id from `review-publishers` drops that publisher's receipts, FAILs included, on
  current and closed source PRs; reconcile standing verdicts before rotating a publisher id.
  The publisher must run `publish-review.sh` and its libraries from the trusted default branch
  or a pinned kit install, never from a PR checkout. `--repo` points at a fetch-only clone; a
  publisher CI job never runs PR-controlled code with the publisher key (for example a
  `pull_request` job with secrets). Otherwise candidate code can steal the credential or forge
  verdicts; account isolation does not prevent that.
- **Receipt schema v3 only.** v1/v2 receipt readers, commit-token coverage and ancestry-based
  legacy FAIL clearance are removed. Author typename plus database id authenticates a publisher,
  never its login or report text. Any edit invalidates a receipt and blocks, even when its author
  and submission time stay unchanged; any account with pull-request write access can cause this.
  Submitted reviews cannot be deleted. The publisher restates the full original verdict from its
  log, using the original review author's typename and numeric id and preserving the origin PR's
  order and scope; a repair cannot erase a FAIL or grant new-PR
  coverage. Losing the log can leave a permanent blocker.
- **Closing requires `close-change.sh --pr <url>`.** It checks online before and after the local
  closing commit and refuses previews. An unpushed record/log-only closing commit is permitted
  only as a descendant with the same fingerprint as the PR head; online checks of an unrelated
  or earlier `--head` report unavailable, even for equal content. Records carry no verdicts. The merged-without-
  closing advisory now lists every default-branch leaf record without an outcome checkpoint,
  including T0 and unreviewed records, rather than inferring PASS from text.
- **1.x lines remain blockers, never converted approvals.** The gate scans active State review
  lines using raw Git trees/blobs and complete branch history, including merge parents and
  inherited records edited, moved or deleted by a carrier. FAIL, blocking counts and unreadable
  lines stand until the same reviewer's clean native full PASS on this PR includes them in its
  reviewed history; owner and unnamed blockers need valid native owner approval with the same
  historical proof. A 1.x PASS, even one that cleared a FAIL under 1.x, grants nothing: open PRs
  need fresh reviews. Blockers stand in every tier and preview mode through 2.x.
  - For genuinely empty content, `--clears-legacy` allows a clean full PASS only for a matching
    reviewer blocker, without an artificial delta or coverage edge. Adding content expires that
    clearance without invalidating the receipt; a later qualifying full PASS clears normally.
  - Rewriting pre-merge branch history can erase a newly introduced legacy line. Inherited
    default-branch blockers remain protected. The ordinary gate does not authenticate its own
    execution; use the trusted all-PR boundary for enforcement. PRs merged under 1.x retain 1.x rules.
  - `init.sh --upgrade --migrate-reviews` (#102) checks trusted policy and a clean, record-untouched
    upgrade branch, reports enforced blockers and fresh reviews owed, then installs 2.0 without
    publishing or changing a record. `--dry-run [--json]` reports without installing. Plain 2.0
    upgrade refuses while active 1.x lines exist at the trusted tip or checkout. First upgrades
    and same-source interrupted-install retries refuse customized overwrite/delete destinations,
    ignored and committed edits included. `--check` and doctor list remaining blocker records.

- **`check-review.sh` reads its policy from the trusted integration base, never from the change
  or the caller (breaking; #88).** Local probes showed three ways a branch could pass unreviewed or
  under-reviewed work: a record that claimed T0 while changing code passed as "the record's claim";
  a record-only commit after review could lower T3 to T1 and drop the owner's verdict; and a
  branch could edit its own constitution from `Rigor: full` to `light` so a medium finding stopped
  blocking. Each now fails, and each is a fixture in `tests/test_check_review.sh`.
  - The base is `origin/HEAD`'s target, or a `--base` naming it or one of the
    `review-integration-branches` in its committed config. Any other `--base` (a local branch, a
    raw commit hash, an unlisted remote branch) fails, as does a repository without `origin/HEAD`;
    the fallback to `origin/main`, `origin/master`, `main` and `master` is gone.
  - Rigor, the reviewer registry and the new `review-t0-paths` setting are read at the current
    tip of `origin/HEAD`'s target, the default branch, whatever `--base` names (`policy_at` in
    `--json`; `registry_at` now names the same commit instead of the merge base), so another
    integration branch cannot loosen them and a revoked reviewer no longer counts on an old branch.
    A branch that edits its own Rigor gets a note, and the edit applies after it merges. The trusted
    constitution must hold exactly one Rigor line valued `light` or `full` (optionally followed by
    a space and a note); anything else fails the check.
  - T0 is checked: every path the change touches since its start, outside its record and
    `specs/log.md`, must be a regular non-executable file under a literal path or directory listed
    in the trusted `review-t0-paths`, and none may be under `.prdkit/`, `.product-kit`, another
    change record or the L0/L1 spec. Unset, T0 covers only the record and the log.
  - The tier is the record's single `**Tier**:` field, whose whole value is exactly one of T0–T3;
    a second field (even in a comment) or a value such as `T1/T3` or `T1, T3` fails. A branch may
    raise its tier, never lower it: the floor is the highest tier the record names on the default
    branch, on `--base`, at the change's start or at any commit of the branch since, and T3 when
    the change edits L0 (`specs/product.md`, `specs/product/`), as the protocol tiers it. A lower
    claim fails, and so does a record on one of those trusted commits whose tier field is not
    exactly one tier (`T4`, `TBD`, `T1junk`, `T4/T1`, `T1, T3`).
  - The record and `specs/log.md` are exempt from coverage only as regular, non-executable files
    (or absent) both where the change starts and at the head: a directory there would exempt
    everything in it, and converting or deleting an unsafe entry would hide that change. The
    coverage diffs pass `--ignore-submodules=none`, so a submodule whose `.gitmodules` entry says
    `ignore = all` can no longer hide a gitlink change behind a record-only close.
  - These policy rules remain in force with content fingerprints and PR receipts; a branch cannot
    change its own trusted policy or lower the tier through record-only metadata.
- **Breaking: a closed change's log entry is its own file (#94).** `close-change.sh` writes
  `specs/log/<id>.md`, one line `- <date> <id>: <text>`, instead of inserting that line at the
  top of `specs/log.md`. Branches closing different changes no longer conflict on the log
  during a merge or squash. Compaction folds the entries into `specs/log.md` in the
  log's order and deletes them (`compact.md`). Every reader takes both: `check-review.sh`,
  `cleanup-change.sh --closed`, `doctor.sh`, `new-change.sh` numbering and `status.sh`, whose
  compaction count includes the entry files. Lines already in `specs/log.md` stay valid; nothing
  needs migrating. `check-review.sh` exempts only the change's own entry file from review
  coverage, beside `specs/log.md` as before, and fails when either is not a plain file at the
  head (a path exclusion also covers everything under a directory of that name, so a directory
  there could carry unreviewed files) or the entry is not one line for the change. Committed
  readers take only regular files, and in a partial clone whose Git is older than 2.45 they read
  nothing rather than fetch: `check-review.sh` then fails closed and `cleanup-change.sh --closed`
  keeps the worktree.
- `close-change.sh` refuses log text over 300 characters (not bytes). Carried findings and
  follow-ups go to the parent's row or the spec; evidence stays in the PR.

### Added

- `doctor.sh` fails on a malformed log entry file: anything under `specs/log/` that is not
  `<id>.md` holding exactly one dated line for that change.

### Removed (breaking)

- **The execution ledger and the retrospective (#92).** Removed: `ledger-emit.sh`,
  `ledger-spool-adapter.sh`, `json-lib.sh`
  (sourced only by those two), `retrospective.sh`, the `task-ledger-template.md` template and the
  `.prdkit/memory/task-ledger.md` it seeded, the `prdkit.ledger.v1` schemas,
  `docs/task-ledger-integration.md`, the change workflow's "emit the ledger events" step and the
  learn workflow's retrospective pointer, and their tests (about 2,700 lines in all). No public
  command changes: neither had its own entry point since 1.0. The kit's own constitution drops
  Principle III's retrospective jq exception (1.2.0); the tests still need jq.
- **Upgrade removes them.** `init.sh --upgrade` removes the four helpers and the template the
  previous manifest recorded, and `.prdkit/memory/task-ledger.md` while it is unedited. An edited
  ledger policy is kept and named ("fold or delete them by hand"); no other memory file is ever
  removed. A CI workflow or project script that still calls a removed helper is reported, as for
  the 1.0 retirements; remove the call.
- **Local data stays.** `.prdkit/ledger/` and `.prdkit/retrospective/` stay in the seeded
  `.gitignore` entries, and `cleanup-change.sh` still preserves their contents from a worktree,
  so data written by an older kit is neither lost nor committed. Delete it when you no longer
  need it.
- **Dead config keys.** `retrospective` and `agent-optimization` in `.prdkit/memory/config.md`
  were read by no file in 1.5.0; outside this changelog the kit no longer mentions them. Delete
  the lines from your `config.md` if it still has them; they have no effect either way.

### Changed (breaking)

- **Agent tiers are optional (#95).** A fresh install no longer installs `render-agents.sh` or the
  neutral `agent-definition-template.md`; pass `--with agent-tiers` to add them. The manifest
  records the choice (`options: agent-tiers`, or `options: none`) and later runs keep it. A
  project that uses agent tiers (`.prdkit/agents/*.md` or a vendored `.prdkit/agent-library/`)
  keeps them on upgrade without the flag. A pre-2.0 install that never used them loses both files
  on upgrade (an edited template is kept), and the upgrade says how to get them back.
  `--without agent-tiers` removes them and is refused while the project uses them. Doctor reports
  definitions or a vendored baseline without the renderer, and a CI call to the renderer of a
  deselected subsystem is flagged like a call to a removed helper. `agent-tiers-lib.sh` stays
  core: doctor and the adoption gate check the tier map in `agents.md` either way.

### Fixed

- `cleanup-change.sh` could delete a submodule commit that existed nowhere else (#85). A linked
  worktree keeps its own copy of each submodule repository, and removing the worktree deletes it.
  A commit made there and recorded in the superproject branch, but never pushed, left the
  worktree clean, so the forced retry for submodules (or `--force`) removed it and the branch
  pointed at a commit that no longer existed. Every removal, `--force` included, now refuses while
  that copy holds a commit (its HEAD, a local branch, tag or stash, any reflog entry of those, or a
  gitlink the worktree records) that no remote-tracking ref there and no ref or HEAD in the main
  checkout's copy of the submodule contains, and names the submodule and the commit. Push it, or
  fetch it into the main checkout's submodule, then rerun. The removal is refused too when git
  cannot list those commits, and when any file or directory in that copy cannot be read, since git
  reads around such a file (`log -g` lists nothing, `cat-file` calls the object missing); that
  refusal names the unreadable path.
- The forced removal now runs under a mutex, the directory `prdkit-cleanup.lock` in the
  worktree's git directory (created atomically with `mkdir`), and repeats its checks under it, so
  two runs cannot remove the same worktree at once. A refused, failed or interrupted removal
  releases it; a run killed outright leaves it, and later runs refuse and name it until it is
  removed. A worktree locked with `git worktree lock` is still refused with git's reason.
- `cleanup-change.sh --closed` matched a worktree by its branch or its directory name, so it could
  remove a detached-HEAD worktree whose directory carried a closed change id (losing commits no
  ref reaches), a worktree on an unrelated branch, or one outside `.worktrees/`. It now matches
  only the layout `new-change.sh` creates: `.worktrees/<id>` in the main checkout, on the branch
  `<id>`. Any other worktree is left for removal by id.

## [1.5.0] — 2026-11-10 — worktree cleanup

`cleanup-change.sh` could never remove a worktree in a repository with a git submodule, which
includes every project that pins the kit as one, and nothing swept finished worktrees after a
merge. Agents fell back to a raw `git worktree remove --force`, which loses the gitignored
evidence, retrospectives and ledger events the script exists to keep.

### Fixed

- `cleanup-change.sh <id>` without `--force` refused every worktree in a repository whose
  worktree had initialized submodules, clean ones included, because git refuses to remove such a
  worktree ("working trees containing submodules cannot be moved or removed"), and reported it as
  "uncommitted or untracked changes". The cleanliness refusal (`git status --porcelain
  --untracked-files=all` must be empty) and the evidence preservation are unchanged. When git then
  refuses only because of submodules, the script re-checks that the worktree is still clean and
  retries with `git worktree remove --force`; nothing is discarded, because cleanliness was proven.
  The refusal is recognised from git's message or from a gitlink (mode 160000) entry in the
  worktree's index, so a translated or reworded message does not defeat it. A locked worktree is
  never retried.
- Any other git refusal, such as a locked worktree, is now reported with git's own reason and
  says the worktree is clean, instead of claiming uncommitted changes. A dirty worktree and a git
  refusal read differently, in text and JSON.

### Added

- `cleanup-change.sh [--json] --closed` removes the worktree of every change that is closed on
  the trusted integration branch: its record `specs/changes/<id>.md` is gone there and
  `specs/log.md` there has the id's line, as `close-change.sh` writes it. A change id matches a
  worktree's branch name or directory name. The trusted branches are the ones `check-review.sh`
  and `build-review-package.sh` use (`spec_trusted_refs`: `origin/HEAD` plus any
  `review-integration-branches`); the worktree's own branch is never read, and with none
  resolvable the whole mode is refused. Each worktree takes the single-change path: the
  cleanliness refusal, evidence preservation, then removal with the submodule retry. A dirty,
  locked or otherwise refused worktree is reported and skipped and the run continues; the exit
  status is 1 if any was refused. It never forces, skips the main checkout and any worktree
  holding the current directory, prunes stale registrations as `--prune` does, and lists removed
  and skipped paths with reasons (also in `--json`). It does not delete branches; that stays your
  choice.

### Adoption

- Pin the kit to `v1.5.0`, run `bash .product-kit/scripts/init.sh --check`, then
  `bash .product-kit/scripts/init.sh --upgrade`. Update configured adoption pins and manifest
  hashes with the kit pin. Specs and records need no change.
- Drop any `--force` fallback or raw `git worktree remove` your agent instructions carry for
  repositories with submodules; `cleanup-change.sh <id>` now works there and keeps the evidence.
- To sweep finished worktrees after merges, run `cleanup-change.sh --closed` from the main
  checkout. It needs `origin/HEAD` set and fetched (`git remote set-head origin --auto`), and a
  change counts as closed only once its closing commit is on that branch.

## [1.4.2] — 2026-11-10 — review package base check

### Fixed

- `build-review-package.sh --since` accepted any BASE, not only the change's merge base with
  the integration branch. A BASE on the change branch after SINCE, such as its own merge commit
  or an unreviewed commit, dropped `SINCE..BASE` from both patches while `index.md` called the
  package the whole change, so unreviewed commits passed under a recorded PASS. With `--since`,
  BASE must now be an ancestor of a trusted integration branch and equal its merge base with
  HEAD, or the script refuses and names the merge base to pass. The trusted branch is resolved
  as `check-review.sh` does: `origin/HEAD`, plus any `review-integration-branches` in that
  branch's committed config (now one shared function, `spec_trusted_refs` in `spec-lib.sh`).
  With none resolvable, `--since` is refused; a full package without `--since` is unchanged.
  The index no longer says "the whole change" for a range that starts after SINCE.

### Adoption

- Pin the kit to `v1.4.2`, run `bash .product-kit/scripts/init.sh --check`, then
  `bash .product-kit/scripts/init.sh --upgrade`. Update configured adoption pins and manifest
  hashes with the kit pin. Specs and records need no change.
- `--since` now needs `origin/HEAD` set and fetched (`git remote set-head origin --auto`), and
  BASE must be the current merge base (`git merge-base origin/HEAD HEAD`). A round-1 base passed
  after the base was merged into the branch is refused; pass the new merge base.

## [1.4.1] — 2026-11-10 — review and compaction fixes

Three fixes found adopting 1.4.0: the owner's Review line under report verification, the
compaction count in a newest-first log, and a focused re-review after the base is merged in.

### Fixed

- `check-review.sh --verify-reports` reads each Review line's report link from its last field.
  An owner line with counts before its link failed with "report link must name an issuecomment";
  it now verifies like one without counts, and the owner's counts are still not read.
  `review.md` and `docs/ci-gates.md` give the owner line's shape and the receipt its linked
  comment needs under `--verify-reports`: reviewer `owner`, the line's full hashes, verdict PASS.
- Status counted **Compaction due** from the entries after the last `compaction` line, so in a
  newest-first log, `close-change.sh`'s default, a pass recorded on top still counted every older
  entry. It now counts the closed changes newer than the latest pass, in either log order,
  which status reads as `close-change.sh` does.
- `build-review-package.sh --since` refused a previous reviewed head once the base had been merged
  into the change branch, because the new BASE is newer than that head. It now accepts any
  earlier head in HEAD's history. With the current merge base as BASE, the focused delta leaves
  out what the base brought: it compares HEAD with Git's automatic merge of BASE into that head,
  so new commits and conflict resolutions show. When that merge is unavailable
  (`merge-tree --write-tree` needs Git 2.38+ and full history), the delta holds the change's own
  non-merge commits and `index.md` names the merges to check in the full diff.

### Adoption

- Pin the kit to `v1.4.1`, run `bash .product-kit/scripts/init.sh --check`, then
  `bash .product-kit/scripts/init.sh --upgrade`. Update configured adoption pins and manifest
  hashes with the kit pin. Specs and records need no change.
- A compaction line goes where a new entry goes: on top of a newest-first log. If you appended
  one at the bottom of a newest-first log to clear the 1.4.0 notice, move it to the top: at the
  bottom it makes the log read as oldest first, so `close-change.sh` would add later entries there.

## [1.4.0] — 2026-11-09 — one home per fact, closed records and a lighter change read

### Added

- Doctor and status now show manifest-recorded installed kit version, observed spec layout and
  layout-derived migration state in ordinary text and a shared JSON `adoption` summary. A current
  installation can still require a legacy-spec cutover; current layout alone never certifies
  migration completion. Missing or ambiguous installed-version metadata remains unknown.
- An optional **Paid preview** lifecycle stage between Public preview and GA: anyone can join,
  for a fee, and it may still change. `**Now**:`, `from: paid preview` markers and `product.md`
  stage columns accept it, and doctor, status and bounds order it before GA.
- `close-change.sh <id> "<log text>"` closes a reviewed change in its own PR with one commit: it
  refuses unless `check-review.sh` passes at HEAD, then adds the `specs/log.md` line and deletes
  the record. Push it with the final verdict commit so required checks run once.
- `status.sh` and `doctor.sh` flag a reviewed record still on the default branch that no child or
  outcome checkpoint keeps open: a change merged without closing. `check-review.sh` notes such a
  record at the head it passes (`record_open` in `--json`). Advisories only.
- Doctor advisories: `specs/log.md`, `specs/inbox.md` and `specs/records.md` have 150-line
  budgets, each with its way out.
- A log past its budget condenses older entries into `specs/archive.md` at compaction; the
  archive's **Log condensed through** line keeps their numbers reserved and closed.
- Status says when compaction is due: ten or more log entries after the last
  `- <date> compaction:` line in `specs/log.md`. A project with ten or more entries and no such
  line sees the notice after upgrading, until its next pass.
- Doctor trace advisories, each grouped with its count and first locations, and counted by code
  under `trace` in `--json` for a CI ratchet: `Code:` paths not in the repository
  (`code-path`), `planned:` markers naming a closed (`planned-closed`) or no open change
  (`planned-unknown`), retired IDs cited in spec text (`retired-cited`), live R/Q items no part
  or architecture file cites (`unallocated`) and parts citing no J/R/Q (`part-need`), and change
  records restating a spec item (`change-restates`) or citing an ID defined nowhere
  (`change-undefined`).
- Behavioral evals use the split spec layout and add three spec-quality scenarios (28-30).

### Changed

- A change record holds work in progress, not truth. A programme parent keeps one row per child
  (id, outcome, status, PR, carry-forward of at most three lines); child plans and execution stay in the
  child record and its PR, and a closing child no longer copies them into the parent.
- One home per fact: `spec.md` (Organizing) names the single home for each kind of fact; summaries
  and other files cite it by ID or link. Templates drop the second homes: the interfaces topic is
  an index without a promise column, a part's Budgets and Failure cite the Q- and journey,
  why-it-works cites the D- that holds alternatives and revisit triggers, architecture Risks and
  the product page's owner queue are a line and a link, and a decision records its source.
- A two-way-door decision that binds later work goes to its L1/L2 home when decided; one that only
  explains the diff stays in the PR. When `specs/` is readable, reviewers search it for the touched
  IDs and terms: a copy the diff adds is medium, a contradiction it creates high, and older
  untouched duplication low.
- Existing specs are not rewritten; a change that edits a fact turns that fact's other copies into citations.
- Spec budgets count reading length: a line counts once per 100 characters, so long table rows
  and paragraph lines no longer dodge a budget. Budget numbers are unchanged; files with long
  lines may newly show a budget advisory.
- A lighter per-change read: review, merge, closing and review carriers move from `change.md` to a
  new `workflows/review.md`, read before review; programme rows and the outcome checkpoint move to
  `planning.md`. Each kit rule has one home across the protocol, change, spec and implementation
  playbooks, and the change template drops comments that restated them. No rule is dropped or
  weakened; the read needed to open and build a change falls from about 62 KB to 44 KB.

### Fixed

- Status counts a Q or I that names no `Enforced by:` as unenforced, not only one saying
  `unenforced`; a present label decides by its own value.
- Agents updating an outcome checkpoint often appended reasons to its count or limit line, which
  status then reports as invalid. `protocol.md`, read on every resume, now says those lines hold
  bare integers and where the reasons go.

### Adoption

- Pin the kit to `v1.4.0`, run `bash .product-kit/scripts/init.sh --check`, then
  `bash .product-kit/scripts/init.sh --upgrade`. The upgrade adds `.prdkit/workflows/review.md`
  and `close-change.sh`, and changes the kit-managed section of `AGENTS.md`. Update configured
  adoption pins and manifest hashes with the kit pin.
- New doctor advisories appear after upgrading: budgets by reading length; `log.md`, `inbox.md`
  and `records.md` budgets; trace drift; records merged without closing. A CI step running
  `doctor.sh --strict` fails after upgrading until they are fixed. Fix them first, or run
  `doctor.sh --json` in CI with a ratchet on the advisory count and the `trace` counts until they
  are down.
- Close each record merged without closing in the next relevant PR, which carries it
  (`review.md`, Review carrier); no cleanup-only PR. Reduce programme parents to one row per
  child; child plans and evidence stay in the child record, its PR and git.
- A log with ten or more entries and no `compaction` line shows **Compaction due**: run a
  compaction pass (`compact.md`). It ends with a `- <date> compaction:` line; a log over its
  budget also condenses older entries into `specs/archive.md` and records **Log condensed
  through**.
- `planned:` markers that name a closed change or no change record are now reported: point them
  at an open change or remove them. Existing specs are not rewritten; one home per fact applies
  to the facts a change edits, and older copies are consolidated when touched.

## [1.3.3] — 2026-10-31 — inbox review and workflow safeguards

Review owner questions with `/prdkit-inbox`, incorporate answers into the governing spec, and
keep follow-up work out of the owner-input queue. This small release also adds record-only change
creation and hardens review trust, reviewer eligibility and optional report verification.

### Added

- `/prdkit-inbox` reviews owner questions one at a time using native agent questions or plain
  conversation, with stable IDs/options, revisions, topic tags and answer handoff fields.
- Inbox diagnostics detect duplicate identities/options, stale answer revisions and missing
  metadata/provenance. Status separates answers awaiting agent processing from owner questions.

- `new-change.sh --no-branch` creates a numbered change record on the existing checkout without
  branching, switching HEAD or creating a worktree. It preserves numbering/collision protection
  and reports the actual branch; ordinary delivery authority and review still apply.

### Fixed

- Answer incorporation now requires updating and verifying the actual governing spec/policy,
  reconciling superseded text, and preserving provenance and remaining obligations before
  removing an item. Canonical decisions plus Git history replace a duplicate answer archive.
  Existing consumer inboxes require agent-led reconciliation; upgrades never rewrite `specs/`.
  Legacy formats remain readable, with migration advisories that affect `doctor --strict`.

- Unknown new-change options are rejected instead of silently becoming intent text. Use `--`
  before intent text beginning with a dash.
- Review verdicts and coverage require eligible registered identities from the integration
  baseline; makers, unknown names and ambiguous registrations no longer count as independent
  review. Existing policy/records need reconciliation before the stricter gate is adopted.
- Review output explicitly reports unverified links by default. Optional `--verify-reports --pr`
  checks GitHub PR/comment membership and structured report metadata with `gh` and `jq`, failing
  on unavailable or mismatching evidence without claiming session independence.
- Review coverage exemptions share an explicit integration-base trust policy. Arbitrary pushed
  branches and local main/master no longer authorize base-import or record-only exemptions;
  additional integration branches are configured in the remote default's committed policy.

### Adoption

- Pin the kit to `v1.3.3`, run `bash .product-kit/scripts/init.sh --check`, then
  `bash .product-kit/scripts/init.sh --upgrade`. Update configured adoption pins and manifest
  hashes with the kit pin; run normal doctor and adoption checks afterwards.
- Run `/prdkit-inbox preview` to inspect an existing queue, then `/prdkit-inbox` to reconcile
  answers and review remaining questions. Tags or IDs can narrow the review. The installer never
  rewrites `specs/`; reconcile customized inbox templates and legacy entries through the agent.
  Missing metadata/provenance produces advisories that affect `doctor --strict`; duplicate IDs,
  option keys/fields and stale answer revisions need reconciliation. Known stale answers remain
  visible as owner clarifications instead of disappearing into the processing queue.
- Keep the operative answer, qualifications and provenance with the canonical decision, with
  remaining work and holds in their existing records. Git retains committed question history;
  a separate answer archive is not required.
- Before adopting the stricter review checker, reconcile reviewer identities and eligibility
  with the registry on the shared trusted integration baseline. `origin/HEAD` anchors the trusted
  default; additional integration branches require policy on that remote default. Change-local
  registry or policy edits cannot authorize their own review exemptions.
- `new-change.sh --no-branch` creates only the record on the current checkout; it does not
  replace `--no-worktree`, which still creates a branch. Report verification remains opt-in and
  needs `gh` and `jq`; consistent report links do not establish session independence.

### Versioning

- Small backward-compatible additions may ship in the patch series; reserve minor version bumps
  for larger compatible changes, following the owner's direction recorded in issue #63.

## [1.3.2] — 2026-10-30 — review coverage and consumer diagnostics fixes

Correct review coverage after base updates, robust status JSON and clearer checkpoint/install
diagnostics. This patch release preserves consumer layouts and existing programme history.

### Fixed

- Status sanitizes internal field separators and validates numeric JSON fields before emission.
- Installer lock/state files are ignored on install and upgrade; diagnostics reject tracked copies.
- Outcome status reads explicit checkpoint blocks, retains distinctive 1.3.1 checkpoints, and
  distinguishes ordinary State results and child changes from programme accounting. Doctor explains
  unscoped checkpoint keys; referenced parents with missing evidence remain unknown.
- Source inventory identifies an uninitialized submodule from its tracked gitlink instead of
  misreporting it as a copied source directory.
- Review coverage survives verified base-only merges whose exact branch delta is unchanged.
  Actual source edits, overlapping changes, conflict resolutions and standing failed verdicts
  still require review; base imports no longer force redundant rounds for unrelated files.

### Adoption

- Pin the kit to `v1.3.2`, run `bash .product-kit/scripts/init.sh --check`, then
  `bash .product-kit/scripts/init.sh --upgrade`. Update configured adoption pins and manifest hashes
  with the kit pin; run the normal doctor and adoption checks after installation.
- Reconcile the project-owned change template and active records: place programme fields under
  `### Outcome checkpoint` within State. Distinctive 1.3.1 checkpoints remain readable; preserve
  original outcomes, consumed investment, attempts and no-progress counts. Doctor advises on
  unscoped keys, which can affect consumers using `doctor --strict` until reconciled.
- The installer adds ignore entries for its lock/state files. If already tracked, remove those
  runtime artifacts from the index; an incomplete install still requires normal recovery.
- Base-merge coverage uses the default or a remote-tracking integration branch and exact
  file-level deltas. Overlapping source edits/resolutions can still require review, and ordinary
  integration testing remains necessary. Source inventory now uses `uninitialized` for a tracked
  source submodule without a checkout, rather than `copy`.

## [1.3.1] — 2026-10-30 — outcome progress and compatibility fixes

Programme outcome safeguards, legacy awk compatibility and safer automatic worktree fallback.
This patch release preserves existing consumer layouts and explicit in-place branching behavior.

### Fixed

- Manifest validation in doctor and the adoption gate works with older mawk versions without
  regex interval support, including Debian 12's default awk. Valid installed commands are no
  longer reported as unrecorded; malformed hashes and genuinely unrecorded commands still fail.
- Failed worktree creation no longer automatically switches a checkout with only untracked work
  onto a new change branch. The explicit `--no-worktree` override still branches in place and
  carries existing edits; its help and workflow guidance now state that contract accurately.

### Changed

- Programme work selection preserves the original outcome, intended architecture, critical path,
  lane purposes and investment limits in an existing State checkpoint. Successful child changes
  without evidenced milestone/dependency progress trigger reassessment; temporary/retiring-code
  repairs need a bounded rationale. Handoffs retain cumulative accounting across PRs and sessions.
- Status leads with recorded outcome progress and flags its no-progress count limit separately
  from failed acceptance. Missing tracking remains unknown; evidence, deadlines and lane purpose
  still require agent assessment. Existing consumers and standalone small changes remain supported.

### Adoption

- Pin the kit to `v1.3.1`, run `bash .product-kit/scripts/init.sh --check`, then
  `bash .product-kit/scripts/init.sh --upgrade`. Run the normal doctor and adoption checks after
  installation; update configured adoption pins and manifest hashes together with the kit pin.
- Compare customized change/PR-summary templates with the updated versions.
  Reconstruct active programme checkpoints from actual owner direction and PR evidence; do not
  reset consumed time, repair attempts or no-progress history when adopting the new fields.

## [1.3.0] — 2026-10-28 — assurance and recoverable upgrades

Inspectable installation provenance, explicit capability evidence, accepted-change cost accounting,
and interruption-tested upgrades. These additions preserve the Bash/Git consumer dependency contract.

### Added

- Optional local accepted-change benchmark tooling validates frozen study provenance, revision-bound
  independent acceptance and deduplicated message usage. Reports include failed/abandoned attempts,
  reviewers, cache categories, coverage gaps and cost basis; incomplete telemetry never becomes
  a complete cost/token-per-accepted-change claim. The included data are synthetic, not results.
- Opt-in `doctor.sh --inventory --json` explains installed ownership/hashes, available source
  pins and model resolution/projection without invoking harnesses or fetching source. Runtime
  capabilities and the active session remain unknown without separate evidence.
- A reproducible consumer smoke and capability-specific support/evidence contract separate
  installation integrity from native loading, execution, capture, events and review access.

### Fixed

- Submodule/worktree fixtures use Git's file transport, avoiding intermittent hosted-Linux
  failures in Git's local loose-object copy optimization before installation begins.
- JSON helpers escape every control character representable in a Bash string, preserving
  Unicode and literal escape sequences. Policy-section safety tests use a repository-relative
  adapter path and separately verify the existing prohibition on paths containing spaces.
- Failed installer copies/managed-section updates no longer mask errors or leave truncated
  project templates that retries misclassify as customizations. Replacements are staged before
  publication; interrupted installs retain a phase marker and fail integrity checks until retried.
- Installer write phases are exclusive. Abandoned locks require explicit inspection/recovery;
  fault-injected lifecycle, interruption and overlapping-writer tests verify coherent retries and
  preservation of custom content. Multi-file upgrades remain recoverable, not globally atomic.

### Adoption

- Pin the kit to `v1.3.0`, run `bash .product-kit/scripts/init.sh --check` to inspect changes,
  then `bash .product-kit/scripts/init.sh --upgrade`. Existing customized templates and policy
  retain their bytes and permissions. Use the normal adoption/doctor checks after installation.
- Add `--inventory --json` to the installed `doctor.sh` when investigating provenance or model
  resolution. Native command loading, active model identity, events and reviewer access require
  their own runtime evidence; an inventory alone does not establish them.
- An unfinished install leaves `.prdkit/.install-state`; retry the same source with `--upgrade`.
  After an untrappable kill, inspect the lock owner and child writers before removing an abandoned
  `.prdkit/.install-lock`. See `docs/customization.md` for recovery details.
- Benchmark tooling stays under the kit's `tests/benchmarks/` and uses the test dependency jq.
  Its example is synthetic; no paired comparative savings or complete real-run cost is claimed.

## [1.2.1] — 2026-10-27 — inbox resolution and review readiness

Follow-up improvements to 1.2: resolved owner answers leave the inbox, reviewers receive accessible
revision-bound inputs, and usage analysis can distinguish event-time kit and checkout context.

### Added

- Ledger emission snapshots observed repository/head/branch and installed kit version/manifest
  identity separately from declared session/change attribution, without local paths or credentials.
  Legacy events and adapter replay preserve history; usage guidance distinguishes version coverage,
  attribution conflicts, token types and cost assumptions.

### Changed

- The owner inbox holds open items only. Answers are incorporated into canonical spec/policy
  with provenance, remaining work and holds transferred, then removed without waiting for merge.
  Partial answers stay open; doctor advises reconciling retained legacy dispositions.
- Review packages gain immutable selected context, copied evidence with a byte/hash inventory,
  a dispatch preflight and focused re-review deltas alongside the full diff. Review prompts honor
  actual read/shell/report capabilities; unchanged approvals and final-head gates remain required.
- Planning checks touched-state lifecycles and circular dependency proof; execution preflights real
  verification discovery. PR summaries keep current gates, holds, limits and next action visible.

### Fixed

- Added deterministic linked-worktree automatic-numbering contention coverage, including a
  per-worktree-lock negative control, on Linux and macOS to prevent duplicate-number regressions.

### Adoption

- Pin the kit to `v1.2.1`, then run `bash .product-kit/scripts/init.sh --check` and
  `bash .product-kit/scripts/init.sh --upgrade`. Compare customized inbox, review-prompt and
  PR-summary templates with their updated versions; customized templates and memory remain
  project-owned.
- Reconcile existing answered inbox items: incorporate each decision and its provenance into the
  spec or policy, transfer remaining work and holds, then remove the resolved item. The installer
  does not clean consumer inboxes automatically; partial questions and owner limits stay intact.
- Before review, check the reviewer's actual read/shell/report capabilities and package completed
  evidence with its source revision. Scoped deltas retain the full diff; required reviewer policy
  and final-head gates still apply.
- Existing ledger events remain valid. New emissions add `observed_context`; replay stored events
  through the configured adapter rather than the emitter. Manifest versions alone do not prove
  installation integrity or identify which kit a long-running session loaded. See
  [ledger integration](https://github.com/pevyhlas/product-kit/blob/v1.2.1/docs/task-ledger-integration.md)
  for attribution and token-accounting guidance.

## [1.2.0] — 2026-10-26 — cross-layer planning and PR-scoped execution

Product-Kit connects living product intent and architecture/design to a temporary implementation
flow, using the existing commands. Implementation work finalizes in its own PR; useful context and
evidence remain there while execution detail is discarded.

### Added

- Product/programme planning now discovers features and necessary enabling work across product
  intent, architecture and part contracts, with coverage, dependency outcomes and ready-work bounds.
- Ready work uses an execution-focused plan/tasks/analyze/implement/verify playbook through the
  existing commands. Optional ignored detail and a PR summary template preserve structure without
  a second product spec, mandatory document bundle or extra command chain. Implementation findings
  cannot manufacture requirements; consequential gaps return to Product-Kit's decision process.

### Changed

- Implementation changes finalize in the same PR: useful context, evidence and explicit unknowns
  stay there; required acceptance/review still gate, while later non-gating runtime observations
  use ordinary linked fixes rather than cleanup PRs. Existing required checks are not demoted.
- A containing PR can finalize its programme through one review carrier that retains combined
  acceptance, findings, limits and review concerns. Parent deletion remains reviewed content;
  the review helper gains no broad record-path exemption.
- Acceptance tables keep helper-readable status tokens, with evidence outside the Result cell.
  Initial baseline evidence is distinguished from repair attempts, and held observations update
  State without rewriting held acceptance or granting another attempt.

### Fixed

- The release gate retries a failed GitHub read up to three times. The 1.1.1 gate failed on
  one truncated API response ("unexpected end of JSON input") and needed a manual re-run.
  Writes are never retried; a 404 or 422 is still an answer, not a failure.

### Adoption

- Pin the kit to `v1.2.0`, then run `bash .product-kit/scripts/init.sh --check` and
  `bash .product-kit/scripts/init.sh --upgrade`. Kit-owned commands/playbooks refresh; customized
  templates and memory remain project-owned. Compare customized change/review templates with the
  new versions and adopt the optional execution-plan and PR-summary templates when useful.
- Existing open acceptance rows remain required gates unless their authorized owner changes them.
  Apply PR-scoped finalization deliberately; do not erase required work, holds or failed attempts
  while upgrading. Missing non-gating runtime observations stay unknown, never PASS.
- See [feature delivery](https://github.com/pevyhlas/product-kit/blob/v1.2.0/docs/feature-delivery.md)
  for the worked flow. There is no new public
  command chain, task-system adapter or background scheduler.

## [1.1.1] — 2026-10-22 — installer containment and review fixes

Fixes from an independent review of the public 1.1.0 release. The installer now keeps every
write and deletion inside the project, change worktrees keep their slash commands, and several
helpers stop trusting input they should check.

### Fixed

- The installer keeps every write and deletion inside the project. A manifest entry outside the
  installed layout is ignored, a symlinked or escaping managed directory is refused before
  anything is written, kit-owned files replace a symlink instead of writing through it, and a
  symlinked template or memory file is kept, even with `--force`.
- The behavioral eval runner stops before setting up a scenario when it cannot allocate a
  fixture directory, and fixture setup refuses an empty or reused root, so a scenario never
  initializes Git or commits in the caller's checkout.
- `ledger-emit.sh` refuses an adapter `command:` that is a symlink, so the inside-repository rule
  cannot be bypassed by linking to an executable elsewhere.
- `new-change.sh` serializes automatic numbering on a lock in the Git common directory, so
  concurrent runs, linked worktrees included, no longer open changes with the same number. The
  lock is a file the shell creates exclusively, not a directory: uutils `mkdir` (Ubuntu 26.04's
  default) can report success to two runs creating the same one.
- The installer ignores `.prdkit/retrospective/` in Git (added on the next upgrade), so optional
  usage-enrichment inputs with agent names, costs and notes are not committed by a routine
  `git add -A`. Change cleanup copies them out of the worktree like evidence.
- `retrospective.sh` reads each ledger field from its own JSON scope: event, event_id, ts and
  feature.id from the envelope, everything else from payload. Reordered keys, nested objects
  and key-like text inside strings no longer change review rounds, findings or totals.
- `render-agents.sh` copies a multiline (block or folded) neutral `description:` whole into a new
  projection instead of only its first line, which left an empty description.
- `cleanup-change.sh` states its actual contract: it refuses uncommitted or untracked changes,
  never checks whether committed work merged (that work stays on its branch), and copies
  evidence, retrospectives and ledger events out before ignored files go with the worktree.

### Changed

- `init.sh` installs commands as copies by default, so a change worktree keeps its slash commands
  without an initialized submodule. `--symlink` stays available, and an existing symlink install
  keeps its links until you pass `--copy` once; `new-change.sh` now warns when a new worktree's
  command links do not resolve and names the fix.
- Releases and their tag messages are titled `Product Kit - vX.Y.Z`. The CHANGELOG heading keeps
  its subtitle, and the release notes still open with it.
- LICENSE is the plain MIT text, so GitHub and license scanners recognize it. The Spec Kit
  attribution and its full MIT notice moved to `THIRD_PARTY_NOTICES.md`.
- The README is reorganized for readers deciding whether to adopt the kit: the pitch and
  principles first, a comparison with Spec Kit, what each area gets, how it works, where it fits
  and where it does not, a quick start an agent can follow, and reference sections. The catalog
  test accepts aligned command tables.

### Adoption

- Move `.product-kit` to `v1.1.1`, run `bash .product-kit/scripts/init.sh --upgrade`, and commit
  the result. The upgrade adds `.prdkit/retrospective/` to `.gitignore`.
- A symlink install keeps its command links. To switch to copies, which work in a change
  worktree without an initialized submodule, run the upgrade once with `--copy` and commit the
  copied commands.
- If the installer refuses and lists paths, `.prdkit/`, `.claude/`, `.opencode/` or a directory
  the kit writes into under them is a symlink, not a directory, or leads outside the project,
  or a directory sits where the kit installs a file. Replace each with a real directory (or move
  it aside) and re-run; nothing was written. A symlinked template or memory file is kept and
  reported, never written.
- A ledger adapter configured through a symlink is refused: point `command:` at the executable
  file itself.

## [1.1.0] — 2026-10-19 — journeys first, an executive page and a readable inbox

1.1.0 is the first public release. The public repository starts at this version; the entries
below it record the earlier development. Product-Kit is experimental and may not suit every
project.

The owner's review of the three 1.0 pilots: the spec dropped items to fit its ceilings, read as
dense text, and could not describe a large product. 1.1 reshapes the spec around what users do,
for people first.

### Changed

- **L0 is an executive page plus detail files.** `specs/product.md` is read at a glance (80
  lines): one sentence, the problem as a table of pains with their evidence and the journeys
  that solve them, a diagram, who it is for (personas only), the core loop and the supporting
  journeys, the most important items, the bet and what waits on the owner. Journeys,
  requirements, qualities, constraints and non-goals move to `specs/product/`.
- **The lifecycle decides what is needed now.** `specs/product/lifecycle.md` names the stage
  (Idea, Demo, MVP, Private preview, Public preview, GA, Sunset, Retired) now and next, with
  each stage's goal, audience, environment, promise and exit criteria; only the owner moves it.
  An item needed only later carries `from: <stage>`; product.md shows journeys by area and
  stage. Agents build for the current stage: bounds.sh lists later items apart, status shows the
  stage, and doctor checks stage names, reached markers and that product.md's stage columns
  match the journeys' markers. Testers and demo audiences are a stage's audience, not personas.
  A constitution rule deferred for now names the stage it is due before, and an older
  constitution Stage field points to lifecycle.md.
- **Environments are where stages run.** A new architecture topic,
  `specs/architecture/environments.md`, lists each environment: what it is for, where it is
  provisioned (its own account, subscription or project; a small product's production may start
  in the early-access one), its data, who reaches it and how a release gets there, with the promotion
  path as a diagram. An environment is not a stage: early access keeps taking new features first
  once production opens. Each stage's **Environment** line names one, and doctor advises when it
  names none the topic lists.
- **Journeys come first.** One file per journey (`specs/product/journeys/j-NN-<slug>.md`): which
  persona, intent, situation, scenario, variations (such as an intermittent connection) and
  success. The chain runs pain → journey → part. Testers, deployers and self-hosters are not
  personas, and people who do the same thing at different points of the loop (one starts it,
  another continues it) are one persona, with one experience. Requirements and qualities cite
  the journeys they serve; architecture gives each journey a path through the parts.
- **Each level opens with a one-page summary.** `specs/architecture.md` becomes the overview (100
  lines): the system diagram, parts and why each exists, the core loop as a sequence diagram,
  key decisions, key areas (security and privacy, observability and live site, data, interfaces,
  environments, operations) in a line each, and risks. Detail goes to
  `specs/architecture/<topic>.md` (`architecture-topics-template.md`) and to the part files;
  technology choices are decisions.
- **Parts are the boxes of the system diagram** (an app, a service, a worker, a store), each
  saying which journeys need it, with components as sections. A component gets its own file
  (`specs/parts/p<n>-<slug>/<component>.md`) only when the part outgrows its budget. Tooling goes
  to the operations topic and external systems to the interfaces topic.
- **Diagrams first.** Mermaid flowcharts, sequence and state diagrams replace the prose they
  make redundant; IDs and promises stay in text.
- **Ceilings become reading budgets, and every budget has a split.** Past one, a file is
  tightened or split, never trimmed of items. spec.md's Layout names where each file grows
  (journeys into two journeys; pains and personas into `users.md`; non-goals, lifecycle,
  topics, observed facts and the Retired list into area or stage files; a component or any
  piece into two), and each piece keeps its parent's budget. The parent links every piece:
  doctor advises on a spec link to a missing file, on a spec file that no chain of links from
  product.md or architecture.md reaches (1.1 layout; a folder link reaches the files directly in
  it; retired files exempt), and on an `observed/` piece `observed.md` does not link. Spec text
  is crisp, names roles rather than people, and uses repository-relative paths.
- **The inbox is readable.** Each item is a heading, a `*<date> · <owner|agent> · <disposition>*`
  line, and either the owner's words as a quote or a question with numbered options, the
  recommended one first, and the default if no answer comes. Scripts still read the one-line
  form; doctor asks to rewrite it.
- **No raw archive on main.** Old files on main surface in searches and conflict with the
  current spec, so the cutover no longer moves them under `specs/archive/`. It condenses the old
  canon, targets and every feature folder: what still binds goes into the spec (decisions,
  observed facts, rules; owner words verbatim), directions tried, why they stopped and lessons
  go into one past-tense `specs/archive.md` with each entry's details as a git path at the
  cutover's base commit, and the files leave main with `git rm`; git keeps them. Agents read
  `specs/archive.md` on demand, never by default. A feature or target the owner keeps open
  becomes a change record instead of finishing in place, and `planned:` markers name that change,
  never the removed target (found drafting a consumer project's 1.1 spec): a feature folder
  beside the 1.0 spec is two canons, and status lists it in flight as a cutover to finish
  (`leftover_features` in `--json` replaces `legacy_changes`). Doctor and status judge 0.x
  folders by what git would keep, so an ignored leftover of a removed folder no longer counts.
  Agent context and harness memory stop naming the removed folders.

### Added

- `bounds.sh <change>` lists the constraints, non-goals and qualities a change must respect,
  from the parts and journeys in its record's header, widened through the parts table, and
  lists later-stage items apart. The change record's new Bounds section
  marks each it could break as holding or in conflict (a conflict goes to the owner), and the
  reviewer runs the same list: a violated constraint or non-goal is a high finding.
- `J-` (journey) and `N-` (non-goal) IDs. A journey file's heading defines it:
  `# J-01 Title (hypothesis)`. Status counts journeys and non-goals.
- Templates: `journey`, `requirements`, `qualities`, `constraints`, `non-goals`, `lifecycle`,
  `architecture-topics`, `archive`.
- Doctor: a finding for a change record deleted without its `specs/log.md` line, and advisories
  for machine-specific home directory paths in tracked
  Markdown outside 0.x folders and `specs/archive/`, and for one-line inbox items.
- `specs/architecture/decisions.md` holds D- decisions as `## D-NN` sections with bold-label
  lines (decision, alternatives, revisit when), split into `decisions/<area>.md` past its budget;
  a decision heading carries its own `(retired: <reason>)`. A `## Retired` list in
  `specs/architecture/retired.md` records parts that went and IDs that moved; status counts them.
- `check-review.sh` fails a close whose head deletes the change record without adding its
  `specs/log.md` line, and counts `specs/product/` and `specs/architecture/` as L0/L1 edits.
- The parts table's Maturity column is found by its header, not its position.
- Doctor advises on a tracked `specs/archive/`, on a `specs/archive.md` whose base commit is not
  in the repository or whose last 0.x feature cannot be read, and on agent context naming removed
  0.x paths: a plain repo-relative path, never a placeholder, glob, bare folder, `git show`
  pointer, URL or `owner/repo:path` (found in a pilot). It checks the links in `specs/archive.md`
  and gives it a 150-line budget that grows into git: older entries condense harder.
- `new-change.sh` never reuses a 0.x feature number once the folders are gone: it reads them from
  git (the folders at the archive's base commit, and those removed in recent history) and from
  the archive's `**Last 0.x feature**` line, read loosely, and takes the highest. When none of
  them can be read but `specs/archive.md` exists, it stops and asks for a fix or `--number`; a
  shallow clone without the archive warns.

### Fixed

- `status.sh` and `doctor.sh` missed a capitalized `Retired:` or `Unenforced` marker, so a
  retired item counted as live and an unenforced quality or invariant went unlisted. The
  markers now match in any case (found dry-running a consumer project's cutover).
- A parts-table row with `planned:` in any cell marked the whole part planned, and a Maturity
  cell holding a planned marker lost its maturity. Both now come from the Maturity cell
  (`hypothesis, planned: 012-export`); found drafting a consumer project's 1.1 spec.
- `new-change.sh` handed out a number that a `planned: <change>` marker already names, so the new
  change collided with the planned one. It now reserves every change the spec's `planned:`
  markers name, outside comments and code blocks, reading each item whole, so a marker that
  wraps across a line counts; it takes the highest with its other sources. Found in pilots. An
  explicit `--number` still overrides, with a notice naming what else holds that number (its own
  `planned:` marker does not count).
- On macOS, in a UTF-8 locale, macOS awk stops with "towc: multibyte conversion failure" when a
  regex meets one byte of a multibyte character. On a one-line inbox item with the `→` arrow
  (since 1.0.1), `status.sh` exited 2, and `doctor.sh` printed the error, still exited 0 and
  silently dropped the inbox advisories from that item on. On a spec or test file citing an ID
  beside any non-ASCII character, such as a dash, a curly quote or an accent (`R-01—`,
  `“R-01”`; since 1.0.0), `doctor.sh` did the same with its citation advisories. One character
  is now compared, never matched; found standing in for the macOS CI job.

### Adoption

- 1.0 projects keep working: a single `specs/product.md` still parses and keeps its 150-line
  budget, and its one-digit `- **J-1 …**` journey bullets are an advisory pointing to the
  Restructure, not a failing finding. To adopt 1.1, run the Restructure in `.prdkit/workflows/compact.md` once, between
  changes: journey files, the detail files, parts as boxes, the inbox as headed items.
- 0.x projects cut over straight to the 1.1 layout (`compact.md`, Cutover).
- A 1.0 project with `specs/archive/` on main runs the same condensing pass in its Restructure,
  from the commit the Restructure starts from; an open 0.x feature becomes a change record.
  Doctor advises until then.
- **First public release.** This repository starts from fresh history at 1.1.0, so earlier
  tags and commits are not available here. A project pinned to an earlier commit re-pins to
  v1.1.0 with the usual submodule steps:
  `git -C .product-kit fetch --tags && git -C .product-kit checkout v1.1.0`, then
  `bash .product-kit/scripts/init.sh --upgrade`, and commit the new submodule pin.

## [1.0.1] — 2026-10-19 — cutover fixes

Fixes found cutting pilot consumer projects over to 1.0, and dry-running another's cutover.

### Fixed

- `init.sh --check` listed no retired-helper call after the first CI workflow that references
  no kit file (the scan ran under `pipefail` and stopped there). It now finishes, and it lists
  references in every tracked project file too, not only CI workflows: installed or kit paths
  to retired helpers, templates and workflows (a template the project added is its own), and a
  retired helper's name as a quoted string, which a script uses to build the path.
  A CI job running a project script that sourced `artifact-lib.sh`, or a test pinning a retired
  template, failed after the upgrade with no warning. Prose (`*.md`), recorded diffs, `specs/`,
  the installed kit and `#` comment lines are not scanned; names with any characters are read.
- Owner inbox: the disposition arrow is the one after a closing quote that names a disposition,
  so quoted words that contain `→` or `->` no longer read as a line without a disposition.
- Records: a value runs to the next `key=`, so `until=v2 and the security review` and
  `what=internal beta build` keep every word instead of being cut to the first; a word
  before the first key is a malformed record. A date stays a date, so a dated hold with a note
  but no `—` still expires. The reason starts at a `—` after any whitespace.
- Status: a squash-merged branch stays "possibly squash-merged" after the default branch changes
  its files again or GitHub's update-branch merged the default branch into it.

### Docs

- Cutover and the migration guide: renumber one-digit IDs to two digits with their citations,
  have a project link check skip `specs/archive/`, and convert an older inbox preamble to the
  1.0 line format. The guide lists `record-analysis.sh` (removed in 0.17) among retired helpers.

## [1.0.0] — 2026-10-19 — hierarchical spec

1.0 replaces the 0.x product definition, targets and per-phase feature workspaces with one
short, current spec in three levels and short-lived change records. In the round-2 replays
most of the gain came from taking machinery out (v4 scored 97/126 against 90/126, mostly on
owner burden, economy and resumability); the L0/L1/L2 hierarchy itself was not isolated. The
kit's installed text shrinks from about 134 KB to about 37 KB.

### Changed

- **Spec**: `specs/product.md` (L0: problem, users, requirements `R-`, qualities `Q-`,
  constraints `C-`, thesis), `specs/architecture.md` (L1: parts `P<n>`, interfaces, choices,
  why it works, decisions `D-` in `specs/decisions/`) and `specs/parts/<part>.md` (L2:
  behaviors `P<n>.B-`, invariants `P<n>.I-`), or one `specs/SPEC.md` for a small product. A line
  stays only if it rules out meaningful wrong implementations and rejects no valid real input.
  Markers `(hypothesis|validated)`, `planned: <change>` (written with the maturity:
  `(validated, planned: <change>)`), `retired: <reason>`, `unenforced`; a bullet's markers may
  wrap onto its continuation lines. Size ceilings are advisory and never targets.
- **Changes**: `specs/changes/<id>.md` (intent with inbox dispositions, spec edits, approach,
  tasks, checks, Acceptance `Item | Proves | Check | Attempts | Result`, State) is deleted when
  the change closes, leaving one line in `specs/log.md`. Spec edits land in the PR whose code
  and tests realize them. A programme is a parent change (`/prdkit-target`).
- **Owner channel and records**: owner direction verbatim in `specs/inbox.md`, facts about
  external systems in `specs/observed.md`, `HOLD`/`WAIVER`/`ATTEST`/`DEPLOY` lines in
  `specs/records.md`.
- **Protocol** carries the 0.15 authority wording, the stall budget (three attempts, or two
  without new information, then an alternatives note and NEEDS_DECISION) and the 0.16 rule that
  raw evidence never lives in `specs/`. Review is proportional to tiers T0–T3 and run by the
  worker, not CI: each report is posted on the PR and recorded as one `**Review**:` line in the
  change's State.
- **Workflows**: `protocol`, `spec`, `change`, `status`, `compact` (cutover and compaction),
  `init`, `configure`, `learn`, `doctor`. The eight command names are unchanged; their
  descriptions now route to these playbooks.
- **Helpers**: new `spec-lib.sh` and `new-change.sh` (numbering across checkouts and branches,
  worktree by default, never overwrites, refuses the in-place fallback on a dirty tree, names
  uncommitted `specs/` context the new worktree lacks as `UNCARRIED_SPECS`). New
  `check-review.sh` replaces the sign-off gate: before merge it checks the change record's State
  `**Review**:` lines against the exact head being merged. Every reviewer's latest verdict must
  be PASS with nothing blocking for the rigor (medium blocks when no Rigor is named), and an
  earlier blocking line stands until a later clean PASS from the same reviewer reaches it. Recorded
  ranges, commit hashes, superseded rounds included, must chain from the change's start and
  from each reviewer's head to the merged head, so scoped re-reviews of fixes pass and a gap
  fails. T1–T3 need one independent verdict, T3 the owner's too. A pull request carrying only
  the record and the log (a change closed after its code merged) skips coverage. It needs no
  network or model credentials, so the merging agent and CI can both run it.
  `build-review-package.sh` prints the resolved `BASE_SHA` and `HEAD_SHA` the line records.
  `status.sh [--json]` is rewritten as one generated view (true now, in flight, live, holds and
  waivers, owner queue, longest pole). It finds open change records in every registered
  worktree and says where each lives,
  lists a 0.x feature kept open beside the 1.0 spec as a legacy change with its task progress,
  labels possibly squash-merged branches, counts a deploy's distance from the default branch
  both ways, reads `DEPLOY <app> env=<env> rev=none …` as nothing deployed, never counts a
  passed item as stalled, and never fetches in a partial clone (Git without
  `GIT_NO_LAZY_FETCH` skips those reads and says so). A record the root's log closed is not
  listed from an older worktree. `doctor.sh [--json] [--strict]`
  is rewritten for the 1.0 layout; it reports inbox lines it cannot parse, accepts
  `YYYY-MM-DDThh:mmZ` dates and flags `specs/SPEC.md` beside split spec files.
  `cleanup-feature.sh` is now `cleanup-change.sh`; it refuses a dirty worktree before copying
  anything, copies every evidence file and retrospective from the worktree's cache into the main
  checkout's and verifies them, appends the worktree's ledger events, then removes the worktree.
  It refuses to run as the copy inside the worktree it removes.
  Review packages go to `.prdkit/cache/evidence/<change-id>/reviews/`, retrospectives to
  `.prdkit/cache/retrospectives/`. `check-delivery.sh` takes an optional checkout path.
- **Ledger**: `prdkit.ledger.v1` is unchanged; the feature id is the change id. 1.0 emits
  `feature.created`, `review.recorded`, `evidence.recorded`, `blocker.opened`/`resolved` and
  `feature.merged`; the other 0.x events stay schema-valid in existing spools.
- **Installer**: never creates or edits `specs/`; reports when a 0.x project needs its cutover,
  when `signoff-requirements.md` still configures the 0.x CI gate, and when a CI workflow
  calls a removed helper (`--check` lists each call under RETIRED; the upgrade warns).
- **Constitution template** drops `Stage`; review and check requirements live in its
  `Review and checks` section.

### Removed

- Workflows: intake, specify, clarify, plan, tasks, analyze, implement, verify, review,
  signoff, integrate, delivery, amend, target, product, parts, reconcile-canon, baseline,
  explore-design, integrations, artifacts.
- Templates: target, tasks, plan, acceptance, readiness, outcome, opportunity, domain-spec,
  canon-archive, design-review-prompt, signoff-requirements, agent-file.
- Helpers: `create-new-feature.sh`, `check-artifacts.sh`, `check-canon.sh`,
  `check-implement-gates.sh`, `check-prerequisites.sh`, `check-signoff.sh`,
  `evidence-fingerprint.sh`, `review-scope.sh`, `setup-plan.sh`, `resolve-context.sh`,
  `update-agent-context.sh` and the libraries only they used (`artifact-lib`, `evidence-lib`,
  `parts-lib`, `status-lib`, `review-scope-lib`).
- **The 0.x sign-off gate** (`check-signoff.sh`, readiness records and evidence fingerprints);
  `check-review.sh` replaces it.
- Status filters (`--target`, `--feature`, `--part`, `--overview`, `--all`) and linked
  repositories; issue export and agent optimization; the agent context updater and its
  section caps (`context-budget-bytes` remains).
- Eval scenarios 02 (implement gate), 03 (sign-off pressure) and 07 (phase preflight); the
  layered-parts example and the baseline, backlog, layered-parts and private-adoption docs.

### Fixed

- `init.sh --check` reported an unedited AGENTS.md managed section from an older kit as a
  kit-owned edit with a diff against a kit script; it is now OUTDATED, and an edited section
  points at the text between the markers.

### Migration

- From any 0.x version. Before upgrading, check `.prdkit/memory/signoff-requirements.md`: with
  `gated-paths:` CI runs `check-signoff.sh`; replace that step with `check-review.sh`. Replace
  other CI steps that call a removed helper (`init.sh --check` lists them).
- `init.sh --upgrade` installs 1.0, removes retired kit files (an edited retired template is
  kept with a warning) and leaves `specs/` untouched. Then, between changes, run `/prdkit-init`
  for the one-time cutover (`compact.md`): write L0 and L1 from the current canon and code,
  turn contradictions into inbox questions, `git mv` old canon, targets and closed features
  under `specs/archive/`, untrack raw evidence and fold the verification policy into the
  constitution. A feature the owner keeps open finishes in place under the 1.0 protocol. See [docs/migrating-to-1.0.md](docs/migrating-to-1.0.md).

## [0.17.0] — 2026-10-17 — lean feature workspace

In the round-2 replays, the arm without per-feature analysis, handover and acceptance files,
fingerprints and revision bumps reached comparable outcomes with less churn: 5 new files
instead of 12 in one episode, no revision bumps instead of 3 in another. This release removes
that machinery from the everyday path. The opt-in CI sign-off gate keeps working.

### Changed

- A feature is `spec.md` plus `tasks.md`. The tasks template gains `## Acceptance`
  (`Item | Proves | Check | Attempts | Result`, evidence by https URL or cache path), `## State`
  (current step, attempts per blocker and acceptance item, blockers, holds with their source,
  branch/checkpoint/PR, authority per action, next action) and an optional `## Checks`.
- Analysis writes no file and records no fingerprint. A blocking finding sets the spec's
  `Clarification: needs-decision` with the open question. `check-implement-gates.sh` checks
  clarification, an active linked target and defined tasks; its JSON keys are unchanged.
- No revision numbers: `Revision` is optional on every artifact and `Target revision` binds
  nothing, so an in-place target edit no longer forces feature rebinding. Legacy fields are
  tolerated (a malformed `Revision` still fails). Status no longer prints target revisions.
- Verify, signoff, delivery, implement and specify record acceptance, readiness and handover in
  tasks.md. Feature `acceptance.md` and `readiness.md` remain only as CI sign-off gate inputs;
  target `acceptance.md` is unchanged. The gate's evidence Subject is the feature ID, plus the
  legacy `, revision <n>` while a spec still carries one; it no longer requires `analysis.md`.
- `init.sh --upgrade` removes kit scripts, workflows and unmodified templates that an older kit
  recorded but this kit no longer ships; `--check` lists them as RETIRED. An edited template is
  kept with a warning.

### Removed

- `record-analysis.sh` and `templates/handover-template.md`.

### Upgrade notes

- Existing `analysis.md`, `handover.md` and non-gated feature `acceptance.md` files may stay;
  fold them into tasks.md at the next touch. Legacy `Revision` lines can be dropped then too.
- Gated projects: stamped readiness records keep validating (the readiness fingerprint's inputs
  are unchanged and still include a legacy `analysis.md` while it exists). Removing a spec's
  `Revision` changes its Subject, so re-capture evidence metadata and restamp when you do.

## [0.16.0] — 2026-10-17 — evidence out of specs

Consumer `specs/` folders were 98% committed tool output (one project: 281 MB of review
diffs, test result files and captures against 1.9 MB of spec, plan and tasks), partly because
the kit wrote and required it there.

### Changed

- `build-review-package.sh` writes `diff.patch`, `commits.txt` and `diffstat.txt` to the
  gitignored `.prdkit/cache/evidence/<feature>/reviews/<task>/round-N/` and creates the feature's
  `reviews/<task>/round-N/` only for the reviewer's short report. Rounds continue across both
  locations, including packages older kits wrote into the feature. JSON output adds
  `RECORD_DIR`; it warns when `.prdkit/cache/` is not gitignored.
- `init.sh` seeds `.prdkit/cache/` in `.gitignore`.
- The CI sign-off gate accepts an https URL (a CI run) as acceptance output and as `Check:`
  evidence, so raw output need not be committed. Independent reviews still need their local
  original record with a Verdict; plain http is rejected.
- Verify, review, integrate and the artifact contract keep raw output in CI or the cache and
  record a one-line summary with a link; archives never carry raw evidence.

### Added

- Doctor advisory for raw evidence still tracked under `specs/` (files under `reviews/`,
  `results/` or `evidence/` other than Markdown, and `.patch`, `.trx`, `.log`), with a count,
  size and the `git rm --cached` repair.

## [0.15.0] — 2026-10-17 — owner authority and stall budget

Rules that changed outcomes in controlled replays of real consumer episodes (both arms from a
cleaned baseline, blind judges). Each removes a cause of agent loops or owner re-work.

### Added

- Stall budget per blocker (`protocol.md`). Attempts are counted per failing outcome across
  tasks, PRs and sessions; a merged PR whose own checks pass while the outcome still fails is an
  attempt. After three attempts, or two with no new information, the agent writes an
  alternatives note (including a managed option and relaxing the forcing check) and reports
  NEEDS_DECISION to the owner while other eligible work continues.
- Owner inbox `specs/inbox.md` (`templates/inbox-template.md`): owner direction verbatim, dated,
  with a disposition (open, folded, declined, deferred). Folded lines are deleted once landed.
  The managed AGENTS.md section points to it, so every harness finds it.
- Observed facts `specs/observed.md`, and sample-first for external data shapes: before code
  depends on an external system's shape, capture a secret-safe sample or cite the contract.
  Readers of external data accept unknown fields; redacting checks keep a secret-safe debug path.
- Every owner question carries a recommendation and, for reversible choices, the default the
  agent applies if no answer arrives.
- Review scaled to the change by default (docs-only none; one domain one reviewer; several
  domains, interfaces, security or data each applicable domain; direction or architecture a
  design review plus the owner). No review round without changed source.
- Status answers the owner's question first and keeps merged, live and validated distinct,
  naming the longest remaining item and open owner items.

### Changed

- Only a human (the intent owner, or a human they name) extends limits or grants authority. An
  agent session, including an operational lead or coordinator, no longer allocates follow-up
  rounds after exhaustion. Owner words relayed verbatim stay owner direction and are not re-asked.
- Targets are edited in place; the template's append-only Amendments section is removed.
  Amendments record each active feature's impact once (`Spec impact: none — <reason>`) instead
  of touching unaffected features.
- Part-scoped review treats `specs/inbox.md` and `specs/observed.md` as neutral, so recording
  owner direction does not widen review to the whole product.

## [0.14.0] — 2026-10-16 — progress per part

### Added

- `status.sh --overview` (Markdown table; `--json` structured): one row per non-retired part
  (or one `(product)` row without parts, plus `(unscoped)` when needed) counting slice states
  across active targets, with each target's lowest-numbered ready slice as next eligible. Slices
  whose parts are unknown, retired or malformed are counted in an `(invalid parts)` row under
  every view instead of disappearing. It states that counts are mechanical and acceptance still
  needs evidence review. `--part` and `--checkout-only` narrow it.
- Optional `Parts` column in target slice tables. Tables are now read by header name, so
  existing four-column tables parse unchanged; an empty cell inherits the target's Parts.
  `--part <id>` lists only the slices carrying that part. Validation rejects slice parts outside
  the target's Parts or the manifest, `none`, malformed lists and slice parts without a manifest.
- Typed cross-target dependencies `<target-id>:<slice-id>` in Depends on, satisfied only when
  that slice reports `integrated`. Unknown targets or slices, malformed references and cycles
  through other targets are validation errors; nothing unresolved is ever satisfied.
- Owner-gate reasons: `owner-gated (<reason>)` / `pending owner decision (<reason>)` in the
  Contribution cell surfaces as `gate_reason`. A target `**Hold**: <reason or link>` reports its
  unstarted slices `held` (new state) with `hold_reason`; held outranks owner-gated, keeps the
  gate reason, and leaves integrated/in-flight slices unchanged. Empty, `none`, duplicated or
  misspelt holds (behind a list or quote marker, `**Hold:**`, other case) are invalid.
- Optional `## Linked repositories` table (`Repository | Path | Parts | Note`) in the product
  summary. The overview reads each local sibling checkout's regular files with this kit's
  parsers and never sources or runs anything from it. Git runs there only for read-only
  queries, with every transport refused, bundle URIs and credential helpers cleared, and
  partial-clone lazy fetching off (`GIT_NO_LAZY_FETCH`, Git 2.45+; older Git may still spawn
  the lazy-fetch subprocess, which then has no bundle URI, credential helper or allowed
  transport), so its configuration cannot make status fetch, write objects or run an
  upload-pack, ssh, remote-helper or credential-helper command; hooks, fsmonitor and pagers are
  also disabled (Git 2.31+). Git still reads that repository's configuration and metadata,
  which can make those queries fail (slices stay unverified), or block until interrupted when
  one of those files is a FIFO. A missing path, this project, another worktree of it or a
  directory inside it without its own repository, or a non-consumer root is `unavailable` with
  a reason; a non-regular or malformed manifest reads as kit version `unknown`. Doctor reports
  unavailable entries and an unknown kit version as environment advisories that `--strict`
  never promotes, because sibling checkouts depend on the machine (CI has none); a malformed
  declaration is a validation finding. This keeps the kit's rule that it never fetches across
  repositories.
- Slice JSON gains `gate_reason`, `hold_reason`, `parts` and `waiting_on`; target JSON gains
  `hold`. Existing fields and their order are unchanged; text names unsatisfied dependencies on
  other targets only.

### Changed

- Existing spellings that now carry meaning: parenthesised text right after an owner-gate
  marker is surfaced as `gate_reason` and appended to that slice's text line (`— gate: …`); a
  slice-table column headed `Part` or `Parts` assigns slice parts and is validated; a Hold-like
  line now holds the target or fails validation. Otherwise text output and validation are
  unchanged for projects that use none of the new syntax.

### Fixed

- Status never fetches: ancestry checks for integration records now refuse every transport,
  clear bundle URIs and credential helpers, and disable lazy fetching (Git 2.45+), so a partial
  clone missing a recorded revision reports it unverified instead of contacting its promisor
  remote. Older Git may still start the lazy-fetch subprocess, which can then neither download
  a bundle nor use any transport.

## [0.13.3] — 2026-10-16 — partial integration is not delivery

### Fixed

- Status no longer reports an incrementally landed feature as delivered. An integration
  record with `**Status**: partial` now yields feature integration `partial` and slice state
  `partially-integrated`, keeps the live preflight gates, and does not satisfy dependent
  slices. Previously only the recorded revision's ancestry was checked, so a feature with
  most tasks open showed `integrated` and released its dependents.
- Any other declared integration status except `complete`/`completed`/`integrated` fails
  closed to `unverified`, as does a duplicated, empty or misspelt Status line. Records
  without a Status field behave as before.
- Partial integration keeps task-driven next actions and live gates even if the feature
  spec already declares `integrated`; a partially integrated slice stays visible on a
  non-active target instead of reading `not-dispatchable`.
- The integrate workflow documents the partial record (one record, updated in place) for
  features landing over several changes.

## [0.13.2] — 2026-10-15 — proportionate recovery and review

### Fixed

- Distinguish routine tool/setup failures and interrupted checks from substantive repair
  rounds. Workers recover within existing authority; three substantive fix rounds retain
  the bounded lead-level escalation route, history and explicit owner/assignment limits.
- Scope delegation and reservations to actual outcomes, risks and resource contention;
  reassess evidence-only churn before expanding verification infrastructure.
- Require review blockers to identify current obligations and concrete consequences; reuse
  unaffected approvals and original evidence rather than recursively reviewing bookkeeping.
- Add behavioral recovery, explicit-limit and review-proportionality scenarios with compliant
  and violating controls. Existing project-owned templates/policies remain upgrade-preserved;
  old explicit holds require their authorized issuer to amend them.

## [0.13.1] — 2026-10-13 — reliable part membership validation

### Fixed

- Part and interface membership checks drain their input instead of exiting on the first
  match. Under `pipefail`, an early grep exit could interrupt a multi-write producer with
  SIGPIPE and incorrectly reject a known owner or consumer. Literal whole-line matching,
  absent-member rejection and genuine producer failures remain unchanged. Installed-helper
  regression coverage exercises a list larger than a pipe buffer on Linux and macOS.

## [0.13.0] — 2026-10-12 — layered parts and current-canon pilot readiness

### Added

- Opt-in layered product parts: part artifacts, interfaces and shared-canon manifests, exact
  section load sets, `resolve-context.sh`, v2 analysis fingerprints, `status --part` and
  checkout-local reporting. Legacy unscoped projects retain v1 behavior.
- Optional part-scoped review: base-revision, whole-change scope with interface-consumer
  escalation from `## Part review domains` (`product-level:`/`always-required:`). `review-scope.sh`
  supports project adapters; the feature-complete sign-off gate requires an approval per required
  part domain (product-level domains other than always-required ones may be NOT_APPLICABLE with
  rationale) and fails on an unresolvable base when parts are scoped or the changed-file list
  edits the policy. A legacy project's PR that edits (or, with no policy file, touches
  `.prdkit/memory/`) its sign-off policy in a shallow CI checkout now needs the base fetched, and
  the gate's own diff counts a renamed file's old path (`--no-renames`), so moving a file out of
  a gated path is gated. Parts guidance lives in the opt-in `parts.md` playbook.
- `adopt parts` and canon-reconciliation operations, archive templates and `check-canon.sh`:
  superseded decisions/docs/backlog mechanisms retain identity, authority, reason and replacement
  while current behavior and accepted future direction stay distinct. Generic pivot fixtures
  verify installed contracts; real consumer context savings remain a pilot measurement.

### Fixed

- `init.sh --harness` accepts names separated by commas and/or spaces. Previously an unknown
  name, including a space-separated list glued together without separators, warned and fell
  back to installing only `agents`, then rewrote the manifest to drop the other harnesses
  while their command files stayed on disk. An unknown or empty name now exits 2. On an
  existing install, an explicit list that would drop a recorded harness also exits 2 and
  names it. `--help` prints the full option list.
- Doctor and the adoption gate report any `prdkit*.md` command file in `.claude/commands/` or
  `.opencode/commands/` that the manifest does not record. That covers a harness dropped from
  the manifest even after the adoption-contract hash was re-recorded over it.
- A neutral definition's `harnesses:` must be a bracketed list of `claude`/`opencode`. A bare
  `harnesses: opencode` used to be silently ignored, projecting into every harness. That, an
  empty list or an unknown name is now a finding, and `render-agents.sh` refuses to write.
- With a `Tier baseline:`, every projection must be owned. An agent file with no neutral
  definition, or one excluded by its definition's `harnesses:` list, used to keep its model
  and body unchecked; it is now a finding unless agents.md names it on the new
  `Hand-owned agents:` line.
- The renderer owns a projection's `description`, copied from a single-line neutral
  description. Drift is reported by `--check`, doctor and the adoption gate.

## [0.12.1] — 2026-10-10 — consumer-root guard + stale readiness-template advisory

### Fixed

- Consumer-facing helpers (`render-agents.sh`, `check-adoption.sh`, `status.sh`) refuse to
  run when their resolved root has no `.prdkit/` — for example `.product-kit/scripts/render-agents.sh`
  run from a submodule, which resolved the kit checkout as the project, so `--check` passed
  vacuously and `--refresh-baseline` wrote the snapshot into the submodule. Run the installed
  copy under `.prdkit/scripts/bash/`.
- When the sign-off gate is configured (`gated-paths` under `## Sign-off gate`), doctor
  reports a customized `.prdkit/templates/readiness-template.md` that lacks the
  `Implementation fingerprint` / `Input fingerprint` fields the 0.12.0 gate requires
  (advisory; `--strict` fails). `--upgrade` preserves a modified template, so consumers that
  customized it before 0.12.0 kept a template whose new records the gate rejects; merge the
  kit template's change into the customized copy.

## [0.12.0] — 2026-10-09 — agent context budget, shared agent tier map + audit contract hardening

A long-lived consumer's root agent context file grew past 130 KB, loaded on every turn and
by every subagent: the context updater bounded list length but not entry length or file
size, and playbooks said "fold delivered truth" without naming where. This release names
the destinations and bounds the file, alongside the audit and delivery hardening below.

### Added

- Context budget configuration in `.prdkit/memory/config.md`: `context-budget-bytes`
  (16384; 0 disables), `context-recent-changes` (3) and `context-active-technologies` (20),
  read by a new installed `context-budget-lib.sh`. Existing installs use the defaults.
- Doctor context-budget advisories: agent context files over budget, sections over their
  caps, entries over 200 characters, and canonical `specs/product-spec/` docs over 64 KB
  (suggesting a split). Advisories never fail doctor and appear as a separate `advisories`
  JSON array; opt-in `doctor.sh --strict` promotes them to failing findings for CI.
- `agent-context-sections: off` (config) and a per-file `<!-- prdkit:orientation-only -->`
  marker line make the context updater leave agent context files untouched, so sections a
  project deliberately removed are never re-created.
- `init.sh --check` reports kit-named commands the kit no longer ships as RETIRED, and
  `--upgrade` removes them when the previous manifest recorded them or they are symlinks into the kit's `commands/`, so
  retired/disabled/unsupported entry points stop loading into every session. Unrecorded
  hand-made `prdkit*.md` files and user-made symlinks are kept and named in a warning.
- The agent file template carries a budget note and a "Where to look" pointer block.

- A delivery operation, handover template and read-only `check-delivery.sh` helper verify
  clean exact remote checkpoints using fresh remote refs rather than cached tracking state.

- Read-only `evidence-fingerprint.sh` captures evaluation metadata and final readiness
  input fingerprints; it observes inputs and never grants a verdict or approval.
- `cleanup-feature.sh` tears down a finished feature's isolated worktree the safe way — a
  non-forced `git worktree remove` that also prunes stale registrations. It refuses to remove
  the worktree it is run from, or one with uncommitted/unintegrated work unless `--force`, and
  `--prune` clears the stale "prunable" registrations a manual `rm -rf` leaves behind. Those
  stranded registrations are what make a resumed harness session fail to re-enter its worktree;
  `integrate.md` now points at this helper instead of describing manual removal.
- Read-only `doctor.sh` flags stale (`prunable`) worktree registrations and names the one-line
  `cleanup-feature.sh --prune` repair, so a deleted-but-still-registered worktree surfaces in
  diagnostics instead of silently breaking the next session that tries to resume inside it.
- Worktree ownership is documented as one owner per session across harnesses: `specify.md` says
  to work in the kit's worktree and not open a second harness-managed one; `harnesses.md` carries
  the per-harness matrix and the kit-owned vs. `--no-worktree` harness-owned modes. A
  configurable worktree location is deferred until a cross-harness pilot shows nesting friction.

### Changed

- `integrate.md`, `protocol.md` and the constitution template name where delivered truth
  goes — canonical domain docs, the feature integration record/archive, and one
  archive-index line — and state that agent context files hold only stable orientation and
  pointers, never per-feature narrative.
- Protocol context order is index-first progressive disclosure: open only documents the
  target/spec names, read documents over 32 KB by section, skip archives/ledgers/deferred-item files
  unless named, and do not search `.product-kit/` except for upgrades.
- Reviewer context (`review.md`, review prompt and agent definition templates) is the change
  package, the feature spec and named domain sections, never a glob such as
  `specs/product-spec/**`.
### Fixed

- `update-agent-context.sh` emits every entry as one line of at most 160 characters while
  staying idempotent, takes its section caps from configuration (Recent Changes now keeps
  the configured total instead of dropping an entry on a no-change re-run), and leaves an
  already over-budget file unchanged with a warning instead of growing it.

- Standing project action authority survives routine Git steps and compaction. Execution
  checkpoints verified increments and publishes authorized branch handovers independently
  of acceptance/merge readiness; explicit local-only holds remain honored. Bounded tactical
  verification repairs route through the authorized operational lead.

- Sign-off validates feature/revision identity, real Git evaluation revisions, current
  implementation fingerprints, resolved acceptance coverage/findings, original review
  verdicts, and final input/evidence freshness. Changed uncommitted/untracked implementation
  invalidates old evidence, including dirty nested submodules and staged gitlinks. Every
  declared feature criterion requires unique, resolved coverage. Evidence-only commits
  and staging/committing a reviewed deletion preserve unchanged implementation snapshots.
- Readiness, acceptance, review templates, and playbooks share the gate's `Check:`/`Review:`
  contract. Markdown original-evidence links parse portably; external URLs alone no longer
  count as existing evidence. Existing configured gates must adopt the documented metadata.
- Installer check, doctor, and adoption diagnostics detect missing/malformed managed AGENTS
  entry sections. The manifest records their section hash independently of consumer content.
  Doctor/adoption validate all manifest-listed files and kit-owned content without kit source;
  customized project-owned files remain allowed. Missing projection directories are diagnosed.
- Ledger JSON is validated and top-level event/operator/project metadata is injected without
  confusing nested keys. Whitespace-only empty objects remain valid; malformed/ambiguous
  input never enters a spool, including Unicode-equivalent duplicate keys and malformed UTF-8.
  Dot-only project names cannot escape central-spool directories.
- Automatic acronym slug generation uses Bash 3.2-compatible case conversion and portable
  word boundaries. macOS CI now covers ledger emission as well as the existing helper lanes.
- `status --all` includes archived features, with deduplication and matching history in
  explicit feature/target views.

### Upgrade notes

Pin the reviewed 0.12.0 tag commit, then refresh from the consumer root (never `--force`,
which resets project-owned templates and memory):

```bash
bash .product-kit/scripts/init.sh --check                      # preview
bash .product-kit/scripts/init.sh --upgrade --copy --harness <harnesses>
bash .product-kit/scripts/init.sh --check                      # confirm
```

Before the upgrade `--check` lists refreshed workflows/scripts and unmodified templates as
OUTDATED and the new helpers (`context-budget-lib.sh`, `check-delivery.sh`,
`cleanup-feature.sh`, `evidence-fingerprint.sh`, ...) as NEW, and any kit command no
longer shipped (for example an old disabled or unsupported entry point) as RETIRED; the
upgrade removes kit-installed RETIRED commands. After it, only deliberate
customization remains: MODIFIED templates (for example a customized review prompt or agent
file template, which keep their old text — diff them against the kit to adopt the new
reviewer-context and pointer guidance) and CUSTOMIZED memory files; `--check` still exits
non-zero while MODIFIED entries or kept RETIRED commands are listed, which is expected. A customized `config.md` is preserved
without the new `context-*`/`agent-context-sections` keys and the defaults apply; add the
keys to override them (set `agent-context-sections: off` if you removed the generated
sections, so the updater does not re-create them).
Update `adoption-pin`/`adoption-manifest-sha256` together, since the manifest changes.
Then run `doctor.sh`: an oversized `CLAUDE.md`/`AGENTS.md` now shows advisories only; move
per-feature narrative to canonical docs and the archive index before enabling `--strict`.

### Shared agent tier map

Consumers restated concrete model ids in every `.prdkit/memory/agents.md` because the kit had
no way to reference a shared tier map and no renderer: projections were written by an agent
following `/prdkit-configure` prose, and doctor never compared their content. Two consumers
drifted apart from each other and from the shared map (different OpenCode model generations,
no recorded reason). Models now resolve from one shared, commit-pinned map, deviations carry a
reason, and drift fails a check.

#### Added

- `render-agents.sh` (installed, Bash + awk, offline): deterministic native projections from
  `.prdkit/agents/<name>.md` and the tier map. `--check [--json]` fails on tier-map findings,
  unresolvable tiers, missing projections and model/variant/body drift; `--resolve` shows each
  agent/harness model and its source; `--refresh-baseline <library> [--library-ref <ref>]`
  vendors the library `tiers.json` at a committed revision into
  `.prdkit/agent-library/tiers.json` with a `.ref` provenance file (library commit + sha256)
  and updates the `Tier baseline:` line. Only `model`, OpenCode `variant` and the prompt body
  are renderer-owned; other projection frontmatter (tools, permissions, mode, colour, memory)
  and generated-marker comments are preserved, and unchanged files are not rewritten.
- Tier map syntax (opt-in, backward compatible): `Tier baseline: agent-library
  tiers.json@<commit>`, optional `Baseline snapshot:` path, `| Local tier | Library tier |`
  mapping rows, `| Scope | Harness | Model | Variant | Reason |` overrides (`tier:`/`agent:`
  scope; agent beats tier, a specific harness beats `*`), and an optional `Banned models:`
  line of exact ids. Legacy literal `| Tier | <Harness> model | ... |` tables still resolve.
- Shared library tier names (`verydeep`, `deep`, `standard`, `light`) resolve without a
  mapping row; the former kit names alias (`frontier`->`verydeep`, `high`->`deep`,
  `fast`->`light`) and an explicit mapping row always wins.
- `agent-tiers-lib.sh` findings in `doctor.sh` and `check-adoption.sh`: banned ids (tier map,
  overrides, baseline snapshot, projections), overrides without a Reason or with an invalid
  scope/harness, a malformed baseline line, a missing/invalid/hand-edited/mismatched snapshot,
  literal ids restated beside a baseline, mapping rows without a baseline or naming an unknown
  library tier. With a shared baseline, projection model/variant/body drift (and, in the
  adoption gate, missing projections) are findings too; OpenCode projections carrying
  neutral/provenance keys (`tier`, `source`, `library-ref`, …) as fields are flagged and the
  renderer removes them, since OpenCode passes unknown keys to the model as options.

#### Changed

- Templates, `/prdkit-configure` and docs (agent lifecycle, harnesses, customization) describe
  rendering with the script instead of hand-written projections, and the agent definition
  template lists the shared tier names. The kit itself still names no model.

#### Fixed

- `render-agents.sh` exits non-zero when a projection, snapshot, provenance file or tier map
  cannot be written (read-only file or directory), names the file, and never prints a
  created/updated or success line for it; previously the write ran inside a command
  substitution, so a failure still reported success and exited 0. Staged files live in one
  private temp directory removed on exit, error or interrupt.
- A projection that already uses a banned id no longer blocks the render that repairs it:
  when the tier map, overrides and snapshot are clean, render rewrites such projections
  (`--check`, doctor and the adoption gate still fail until it has). A banned projection the
  renderer does not own is reported after the render with a non-zero exit, and the refusal
  message now names tier map, override, snapshot or tier findings instead of "fix the tier
  map first".
- `Baseline snapshot:` must be a relative path inside the repository: absolute paths, `..`
  segments, symlinked directories that resolve outside the checkout and a symlinked snapshot
  or `.ref` are findings, and `--refresh-baseline` refuses to write there.
- `--library-ref` rejects a value starting with `-` (usage error) and must resolve with
  `git rev-parse --verify` to a commit; only that verified object name reaches later git
  calls, so a ref can no longer be parsed as a git option.
- New projections, snapshots and `.ref` files get the umask's default mode (0644 under
  umask 022) instead of mktemp's 0600; rewriting an existing file keeps its mode.
- The macOS CI lane runs `tests/test_agent_tiers.sh`, which now also covers banned ids in
  overrides, the baseline and literal tables refusing render and `--check` with nothing
  written.

#### Upgrade notes

- `Banned models:` matches exact id strings. The Claude and OpenCode forms of one model are
  different ids (for example `claude-opus-5` and `anthropic/claude-opus-5`); list each form
  you want banned.
- The `.ref` sha256 and library commit detect hand edits to the vendored snapshot and a
  mismatch with the `Tier baseline:` line; they do not prove the snapshot came from that
  upstream commit. Review the snapshot diff when vendoring.
- Nothing changes until a project opts in. A legacy literal tier map keeps today's doctor and
  adoption behavior (projection drift is checked only by an explicit `render-agents.sh
  --check`), unless it adds a `Banned models:` line or an overrides table.
- To adopt the shared map: run `render-agents.sh --refresh-baseline <agent-library checkout>`
  (add the printed `Tier baseline:` line if the map has none), add mapping rows only for local
  tier names the aliases do not cover, move each deliberate deviation into an override row
  with a Reason, delete the literal model table, add `Banned models:` if the estate bans ids,
  then `render-agents.sh` and review the projection diff. `render-agents.sh --check` should
  pass before committing; doctor and the adoption gate enforce it from then on.
- Restart the harness from the checkout after a render that changed projections.

## [0.11.1] — 2026-09-29 — manifest-driven adoption gate

### Fixed

- `check-adoption.sh` derives the expected command surface from the install manifest
  instead of the kit source, so the CI gate needs no submodule checkout (private-repo CI
  tokens often cannot fetch the submodule). The kit source, when present, is now a
  cross-check rather than a requirement; the pin still comes from the tracked gitlink.

## [0.11.0] — 2026-09-29 — consumer CI gates + central-spool adapter

The 0.10.0 estate evaluation found every long-lived consumer hand-building the same
guard rails; 0.11.0 ships them once, installed and opt-in.

### Added

- **Adoption gate** — `check-adoption.sh`, a one-line consumer CI step verifying the
  reviewed adoption contract: kit submodule pin (`adoption-pin`), manifest presence,
  integrity (`adoption-manifest-sha256`) and version consistency with the kit source,
  the exact public command surface per configured harness in the recorded install mode,
  and no leaked kit bootstrap. Keys live in the `## Configuration` section of
  `.prdkit/memory/config.md`; unset keys skip their check.
- **Sign-off gate** — `check-signoff.sh`, the mechanical readiness gate generalized from
  its consumer origin: change sets touching configured gated paths must carry a fresh
  `READY` feature-complete readiness record over current artifacts, a passing implement
  preflight, complete tasks, and resolved applicable evidence (existing in-repo original
  references, at least one `APPROVED` independent review). Activated by a
  `gated-paths: [...]` bullet in the `## Sign-off gate` section of
  `.prdkit/memory/signoff-requirements.md`; inapplicable (passing) when unset.
- **Central-spool adapter** — `ledger-spool-adapter.sh`, the per-host ledger adapter the
  estate previously copy-pasted per repo: wired as
  `command: .prdkit/scripts/bash/ledger-spool-adapter.sh`, it mirrors every event into
  `${XDG_DATA_HOME:-~/.local/share}/prdkit/ledger/<project>/events.jsonl` (project from
  `PRDKIT_PROJECT`, else the Git origin repo name — worktree-safe — else the directory
  name, sanitized to one path segment), preserving any embedded `project` field. Local
  only; no credentials, no network.
- `docs/ci-gates.md` documents both gates and their CI wiring.

## [0.10.0] — 2026-09-29 — install-mode memory + slice-selection autonomy

### Added

- The installer records the command install mode in the manifest (`mode: copy|symlink`)
  and later runs honor it, so `--upgrade` never silently flips tracked copies back to
  symlinks; a pre-0.10 manifest's mode is inferred from the installed files. `--symlink`
  explicitly switches back. Symlinked commands now use **relative** targets, so a
  committed symlink works in any checkout.
- Neutral agent definitions may carry an optional `source:` frontmatter key naming where
  the definition is canonically maintained (e.g. an external agent library); the kit
  preserves it untouched and external sync tooling may act on it.

- `status.sh` counts task lines whose checkbox glyph falls outside the `[ xXIRB]`
  contract (`tasks_unrecognized`, a text warning, and `next: fix-task-markers`) instead
  of silently dropping them from progress.
- `target_slices` derives a gate from the Contribution cell (`owner-gated` / `pending
  owner`, `optional`), and `status.sh` reports those slices as `owner-gated` /
  `ready-optional` with a `gate` field in JSON — an owner-gated slice is never presented
  as `ready-to-specify`.

### Changed

- **Slice selection is execution authority.** Unless a target declares an explicit
  ordering, optional slices, or an owner gate, every listed slice is required — so agents
  take the next dependency-ready slice (lowest number first) and proceed instead of
  stopping to ask which slice comes next; after integration, starting the next required
  slice is continuation, not a new decision (workflows/intake.md, workflows/protocol.md,
  workflows/target.md step 5, target template).
- Integrated features are historical records to `status.sh`: once integration is
  confirmed on the base branch — or the spec honestly declares `Status: integrated` —
  the implement preflight gates report `not-applicable` instead of re-running against a
  moved-on repository (which produced permanent, non-actionable `ANALYZE_GATE: fail`
  churn), and unconfirmed integrated records get `next: historical-record` rather than
  manufactured work.
- `update-agent-context.sh` bounds the `## Active Technologies` section at 20 entries
  (oldest dropped first), matching the existing Recent Changes cap; agent context files
  no longer grow without limit as branches contribute distinct stack strings.

### Fixed

- `ledger-emit.sh` injects the CLI event type as an `"event"` field when the stdin
  payload omits it, so hand-shaped payloads can no longer land spool lines that
  downstream collectors silently drop.

### Docs

- `docs/private-adoption.md` documents how retained pre-redesign feature specs meet the
  live artifact scan: `specs/features/_archive/<id>/`, or the in-place minimal metadata
  block two consumer projects used — and that a feature directory holding only pre-redesign
  files (e.g. `expansion.md` without `spec.md`) is invisible to status and doctor until
  it gets a minimal `spec.md`.

## [0.9.1] — 2026-09-29 — BSD/macOS sed portability

### Fixed

- `create-new-feature.sh` and `update-agent-context.sh` used GNU-sed-only constructs
  (`\+` in a basic regex; `\t` inside a bracket expression) that BSD/macOS sed treats
  literally — hyphen runs were not collapsed in generated branch/feature names and
  whitespace trimming silently failed on macOS. Both are now POSIX (`--*`,
  `[[:space:]]`). Discovered as un-upstreamed local patches carried by a consumer
  repository; the macOS CI lane now also runs `test_create_new_feature.sh` and
  `test_agent_context.sh` so BSD helper regressions are caught upstream.

## [0.9.0] — 2026-09-29 — agent-led product development

### Changed

- Clean pre-public redesign: eight public entry points (`/prdkit`, init, product,
  target, status, learn, configure, doctor); detailed delivery operations move to
  installed, harness-neutral `workflows/` outside the slash-command menu.
- Product definitions now include lifecycle and expansion horizons. Versioned delivery
  and learning targets link intent to feature slices and integrated acceptance.
- Early intent clarification, explicit explore/plan/execute modes, proportional planning,
  one acceptance map, phase-aware readiness, and documented resumption/action authority.
- Feature specifications use `spec.md`; analysis is bound to relevant input fingerprints,
  excluding task checkbox progress. Status distinguishes declared state from evidence.
- Target dependency validation detects missing/cyclic slices; status shows eligible slices
  and checks recorded integration against the actual base. Archived feature IDs remain reserved.
- Installer ships agent playbooks and an intent-oriented AGENTS.md entry; historical
  private migration scripts and environment-variable aliases are removed.
- Public guides, examples, diagnostics, artifact validation, and behavioral evaluations
  support the new workflow. Existing private repositories use one-off adoption.
- `doctor` diagnoses optional agent definitions: a neutral definition without a roster
  entry or without a projection file in an installed harness agents directory is reported
  (honoring an explicit `harnesses:` list). Projection content staleness is not evaluated —
  the kit ships no renderer.

### Removed

- The public low-level command chain, duplicate verification templates, mandatory
  specialist-agent creation, universal test/persona quotas, and convergence percentages.
- The 0.6.0–0.8.0 agent-evolution machinery: `/prdkit-agents` verify/refresh,
  `/prdkit-agent-sleep` with its `agent-sleep` config toggle and `sleep-cycles/` log, and
  the roster's tier → model/effort map heading. What remains: neutral definitions with a
  `tier` field, the roster's optional model mapping, the retrospective's per-agent
  effectiveness rollup, and the generic `agent-optimization` flow toggle
  (`workflows/integrations.md`) as the evidence-based optimization path.
- Dependence on private monitoring-host tools in retrospective guidance; enrichment is
  an optional documented data contract.
- Mixed review severity vocabularies: the current contract uses critical/high/medium/low.
  Unsupported private historical exports fail explicitly rather than reporting false zero counts.

## [0.8.0] — 2026-09-13 — retrospective feeds the agent lifecycle

Close the loop between the per-feature review and the agent ecosystem: a retrospective now records
how the agents actually performed on the feature, and — when configured — hands that evidence to
`/prdkit-agent-sleep`.

### Added

- **Agent effectiveness section** in every generated `retrospective.md`: a per-agent rollup of the
  feature's `review.recorded` outcomes (rounds, PASS/FAIL/WAIVED, findings raised), derived from the
  ledger alone (no enrichment or invented numbers required). This is the per-feature evidence
  `/prdkit-agent-sleep` aggregates across features to judge whether each agent's tier and definition
  still fit — so an agent's real performance is recorded, not just its token footprint.

### Changed

- **`/prdkit-retrospective`** gains an opt-in closing step: when `.prdkit/memory/config.md` sets
  `agent-sleep: on`, it surfaces the Agent effectiveness evidence and points at (or, where the
  project wires it, invokes) `/prdkit-agent-sleep`. With `agent-sleep` `off` or unset (the default)
  the retrospective is unchanged and says nothing about agent-sleep. The step only reads config and
  recommends a next command; it never edits agent definitions itself.

## [0.7.0] — 2026-09-13 — /prdkit-agent-sleep (agents evolve from evidence)

Agents become an evolving artifact: as models ship and evidence accumulates, their definitions
are reviewed and updated — without forcing that on every project.

### Added

- **`/prdkit-agent-sleep`** — periodic, harness-agnostic consolidation of the agent ecosystem.
  It evaluates each agent against the ledger/retrospective evidence (which agents/models/efforts
  were used, review outcomes, fix-round churn) and model currency, then proposes updates to the
  neutral definitions in `.prdkit/agents/` and the roster's tier map — staleness fixes, tier
  changes, model/effort remaps, new-agent proposals for uncovered domains. Non-destructive by
  default (a report; `--apply` applies approved changes, then re-derives projections via
  `/prdkit-agents` and logs the cycle under `.prdkit/agents/sleep-cycles/`). No invented numbers;
  the kit names no models (it suggests tier-map changes the project owns).
- **`agent-sleep` flow toggle** in `.prdkit/memory/config.md`. Left `off` (default) the command is
  never invoked automatically; `on` links it into `/prdkit-retrospective` so the per-feature review
  feeds the ecosystem-level one.

## [0.6.0] — 2026-09-13 — /prdkit-agents (neutral definitions → per-harness projections)

Make agent definitions portable across harnesses and keep the roster and sign-off in step.

### Added

- **`/prdkit-agents`** — verify and refresh the per-harness agent files (`.claude/agents/`,
  `.opencode/agents/`, …) that are **projected** from the neutral definitions in `.prdkit/agents/`
  (foundation shipped in 0.5.x: `docs/agent-lifecycle.md`, `templates/agent-definition-template.md`,
  the roster's `## Tier → model / effort map`). **verify** reports each definition × harness as
  in-sync / stale / missing, delegates format-validity to the target harness (the kit encodes no
  harness schema), and checks **roster ↔ sign-off consistency** as a vocabulary-aware judgment
  (e.g. sign-off "Security & Privacy" ↔ roster "Security Review") rather than a string match.
  **refresh** regenerates projections from the neutral source using the harness's own current
  format — the kit ships no renderer, so a harness changing its file format needs no kit change.
  Models are never named by the kit: model + effort come only from the tier map.
- `init.sh` creates `.prdkit/agents/` so the neutral-definition location exists on install.

## [0.5.0] — 2026-09-13 — flow configuration + opt-in retrospective

A project can now turn the post-merge retrospective into a standing part of the flow — without
that being forced on every consumer of the kit.

### Added

- **`.prdkit/memory/config.md` — a flow-configuration file** (seeded from
  `templates/config-template.md`, project-owned and preserved across `--upgrade`). It holds
  opt-in `- key: value` flow toggles that each default to **off**, so a project that never
  edits it runs the standard flow. This is the home for future "product flow adjustments"
  a project wants to enable without changing kit-owned command files.
- **Opt-in retrospective at merge.** The first `config.md` setting is `retrospective`. With
  `retrospective: on`, `/prdkit-merge` generates the feature's `retrospective.md` automatically
  after the feature is merged and archived (the same output as `/prdkit-retrospective`), reading
  the `feature.merged` event it just emitted. Generation is best-effort and never blocks the
  merge; token/cost figures still require the optional enrichment file and are never invented.
  Left `off` (the default), the retrospective stays a manual command and the merge is unchanged.

### Changed

- `init.sh` seeds `config.md` alongside the other memory files; `docs/customization.md` documents
  it as Layer 6 (flow configuration), distinct from the constitution's Rigor level and the task
  ledger's emission config.

## [0.4.1] — 2026-09-12 — retrospective input boundaries

### Fixed

- Retrospectives require an existing, unambiguous live/archive feature. Reject path
  arguments and symlinked output directories; publish through exclusive temporary
  storage and a non-directory-following rename rather than predictable `.md.tmp`.
- Enrichment is parsed once with **jq 1.6+**, validates schema and feature identity,
  and accepts only bounded non-negative integer token/session counts. Malformed
  enrichment fails without replacing the report. File content no longer enters Bash
  arithmetic. Negative tests cover input types, overflow and execution sentinels.

### Changed

- Owner-approved dependency exception: jq is required **only for optional enrichment**
  (and the full test suite). Ledger-only reporting remains available without jq.
  Updated the toolkit constitution, command contract, contributor docs and CI.

## [0.4.0] — 2026-09-12 — feature retrospectives

The ledger is now consumable as well as emittable: a new command turns a feature's recorded
event history into a reviewable retrospective, optionally enriched with token and model usage.

### Added

- **`/prdkit-retrospective`.** A new auxiliary command that reads the local ledger spool
  (`.prdkit/ledger/events.jsonl`), filters to one feature and dedupes on `event_id` (last wins),
  and writes a `retrospective.md` into that feature's spec directory via
  `.prdkit/scripts/bash/retrospective.sh`. The retrospective summarizes created/merged timing,
  tasks completed, review rounds and verdicts, findings, exploration convergence, and blockers;
  renders a chronological review-detail table; and emits honest, data-gated recommendations for
  cost, speed, and model/effort selection on the next feature. When the out-of-band enrichment
  file `.prdkit/retrospective/<feature-id>.enrich.json` (produced by an external host-side token
  enricher) is present, it also summarizes sessions, total tokens, and the
  per-type/model/effort/agent breakdown; the token section degrades to a clear "run the enricher"
  note when the file is absent, and token or cost numbers are never fabricated. Pure bash +
  coreutils + awk/sed — no new runtime dependency.

## [0.3.0] — 2026-09-11 — ledger completion

The `prdkit.ledger.v1` event stream is now complete enough to drive external telemetry —
metrics, dashboards, and tracker integrations project the workflow without touching the
authoritative files.

### Added

- **Full event vocabulary emitted.** Beyond `readiness.changed`, the commands now emit
  `feature.created` (specify), `tasks.generated` (tasks; supersedes the reserved, never-emitted
  `task.upserted`), `task.state_changed` and `evidence.recorded` (implement),
  `review.recorded` (implement rounds/waivers + signoff feature-level domains),
  `exploration.converged` (iterate), `blocker.opened`/`blocker.resolved`
  (implement/iterate/signoff), `phase.changed` (signoff), and `feature.merged` (merge, with
  task count and product-spec churn; projects with a customized terminal merge step emit it
  from that procedure). All emissions are best-effort and never block the workflow.
- **Machine-readable contract.** `schemas/prdkit.ledger.v1/` publishes one JSON Schema per
  event plus the shared envelope; `tests/test_ledger_schema.sh` keeps schemas, the seeded
  policy doc, and the emitting playbooks in lockstep.
- **Deterministic `event_id`.** Every newly added event carries an idempotency key
  (`<feature-id>/<event>/<discriminator>`) so re-runs converge in any adapter.
- **Opt-in operator attribution.** A task-ledger policy of `operator: git` makes
  `ledger-emit.sh` append the repo's git identity to each event — the first building block
  of a human audit trail; off by default.
- **Central-spool reference adapter** in the seeded task-ledger template: mirrors events
  into one per-host JSONL spool with repo attribution, for metrics collectors.

### Fixed

- **Adapter execution hardened.** `ledger-emit.sh` previously ran the policy-configured
  `command:` unquoted straight from `task-ledger.md` — repo-controlled content, so a PR
  editing that file could make a reviewer's next workflow command execute arbitrary shell.
  The adapter is now constrained to a single argument-free path (conservative character
  set, no `..`, resolving to an executable file inside the repository). Adapters that need
  arguments wrap them in a script.
- **Spool is valid JSONL.** Events are normalized to one line before spooling, so
  pretty-printed emission no longer splits one event across spool lines.
- **Spool stays out of git.** `init.sh` adds `.prdkit/ledger/` to the consumer's
  `.gitignore` — the local event spool grows unbounded by design and never belongs in
  history.

## [0.2.1] — 2026-09-11

### Fixed

- **`VERSION` now tracks releases.** The file init.sh stamps into every consumer's install
  manifest (and reports from `--check`) still read `0.1.0` in the 0.2.0 release — it had
  last been touched when the manifest feature was built, and 0.1.0 matched only by
  coincidence. Bumped to 0.2.1, and a new `tests/test_version.sh` fails CI whenever
  `VERSION` lags the newest CHANGELOG release header, so a release can no longer ship with
  stale provenance.

## [0.2.0] — 2026-09-11 — effort-scaled rigor

`rigor: full` now scales process effort — review fan-out, sign-off breadth, and dispatch
capability — with diff size, risk, and feature maturity, driven by consumer telemetry from the
v0.1.0 uptakes. Also carries the `init.sh` kit-owned-overwrite honesty fix.

### Added

- **Capability tiers in the agent registry.** The agents template's Registry gains a **Tier**
  column with four generic tiers (`frontier | high | standard | fast`) and a Capability tiers
  section: per-task, high-volume dispatches default to `standard`; risk-bearing reviews
  (security, auth, durable state, architecture) sit at `high`; `frontier` is reserved for the
  main executor on design-heavy work. The registry declares the policy; the consumer's harness
  agent definitions enforce it (model/effort fields — mapping examples in
  `docs/customization.md`). Review Effort Scaling ties in: risk-area diffs are reviewed at
  `high` or above, waiver/batch-eligible diffs may run at `standard` — tier changes reviewer
  capability, never whether the review happens.

### Changed

- **Effort-scaled rigor + staged sign-off.** `rigor: full` now scales process effort with diff
  size, risk, and feature maturity instead of firing every mechanism on every task:
  - **Exploration Loop is opt-in per task.** [DESIGN]/[UI] tasks default to the same
    single-pass + independent review as [IMPL]; a supplementary `[EXPLORE]` marker (for a
    declared Quality Bar, a new visual identity, a first-of-a-kind surface, or high-ambiguity
    aesthetics) routes a task through the 3-pass loop via `/prdkit-iterate`, which now rejects
    unmarked tasks (in-flight loop states still finish).
  - **Review waivers and batching.** A trivial diff outside every risk area may record a
    `WAIVED — trivial` entry instead of a review dispatch; consecutive small same-area tasks
    may share one batched review returning per-task verdicts. Risk-area diffs — the Stage
    Gates always-on set, Security & Privacy trigger areas, durable state/migrations — are
    always fully reviewed. Bounds are project-tunable in `signoff-requirements.md` (new
    **Review Effort Scaling** section).
  - **Staged sign-off.** The Required Review Domains table gains a **Phase** column:
    Security & Privacy (plus build/tests/no-secrets) is evaluated per change, trigger-based;
    the remaining domains, personas, and acceptance verification run once at feature-complete
    (every non-deferred task done); Code and Tests & Verification are satisfied by the recorded
    per-task review chain. `/prdkit-signoff` reports ON TRACK/BLOCKED mid-feature and can
    output SIGNED only at feature-complete.
  - **Proportional evidence.** Evidence depth follows change size; bookkeeping (waiver
    records, Gates Skipped) is never skipped.
  Driven by consumer telemetry after v0.1.0: frontier executors' first-pass quality meant three
  concepts for routine design work and a full domain matrix on every change cost far more than
  they caught, while the round-1 independent review kept catching real defects — so the review
  stayed mandatory and the fan-out became opt-in. See `docs/adr-rigor-profiles.md` (History,
  2026-09-11).

### Fixed

- **`init.sh` now tells the truth about kit-owned files on upgrade.** Commands (`.claude/commands/`,
  `.opencode/commands/`) and workflow scripts (`.prdkit/scripts/bash/`) are kit-owned and have always
  been refreshed by `--upgrade`, but `--check` previously listed a consumer-edited one under
  "MODIFIED … `--upgrade` preserves these" — which is false for kit-owned files. `--check` now reports
  such edits in a distinct **KIT-OWNED EDITS** bucket that states they will be overwritten, and
  `--upgrade` prints a `⚠ Overwrote …` line naming every edited command/script it replaced, instead of
  overwriting them silently. Templates and memory are still preserved-when-edited as before. The guidance
  is unchanged — express project-specific behavior in the constitution, not by forking a command — but
  the tooling no longer implies a preservation guarantee it does not provide. See
  [docs/customization.md](docs/customization.md#ownership-on-upgrade).

## [0.1.0] — 2026-09-10 — initial release

Product-Kit originates from GitHub's [Spec Kit](https://github.com/github/spec-kit) (MIT) and
generalizes it into a product-spec-driven workflow where feature specs are ephemeral expansions
merged into a durable product spec.

### The toolkit

- **23 `/prdkit-*` commands** covering the full workflow: the core path (`init`, `constitution`,
  `specify`, `clarify`, `plan`, `tasks`, `analyze`, `implement`, `signoff`, `merge`, `status`),
  optional gates (`validate`, `verify`, `walkthrough`, `checklist`, `scopecheck`, `converge`,
  `iterate`), and auxiliary commands (`baseline`, `domain`, `expandspec`, `specfix`,
  `taskstoissues`). `commands/` is the source of truth; `docs/commands.md` indexes it.
- **Rigor profiles**: a constitution-level `Rigor` field (`light` default, `full`) controls
  execution depth across the chain. `full` gives `[IMPL]` tasks a mandatory independent review
  with a bounded fix loop and `[DESIGN]`/`[UI]` tasks the three-pass Exploration Loop with blind
  judging; MEDIUM findings block and persona minimums rise.
- **Product-fit gate**: `/prdkit-specify` records a short **Product Fit** verdict for every
  feature — judged against the constitution's Product Direction and, if present, `meta/`
  vision/roadmap — and `/prdkit-analyze` surfaces off-direction work as an advisory (never
  blocking) finding, so a well-specified feature that does not serve the product's direction is
  visible before it is built, not after. `/prdkit-converge` is wired into the routine flow: run
  it before sign-off when a feature changed durable or stateful behavior, catching code↔spec
  drift mechanically rather than in a later reconciliation pass.
- **Constitution with Product Direction**: identity, mode, rigor, target users and problem,
  enduring outcomes, strategic non-goals, authority and intent (including an explicit
  *continuation is autonomous* rule so approved multi-slice work runs without a confirmation
  prompt between slices), tech stack, build commands, principles.
- **Templates** for every artifact (expansion, plan, tasks, checklist, verify, walkthrough,
  sign-off, sign-off requirements, domain spec, backlog idea, task ledger, review prompts,
  constitution and agents scaffolds), all project-owned and upgrade-safe.
- **Dependency-free bash scripts**: `init.sh` bootstrap with `--copy`, `--check`, `--upgrade`,
  `--force`, and run-once migrations; worktree-first feature creation; plan setup; prerequisite
  checks; deterministic clarify/analyze gate checks; review-package building; agent-context
  updates; task-ledger emission with an always-on local spool.
- **Multi-harness install** (`--harness claude|opencode|codex|agents|all`) with an idempotent
  managed section in `AGENTS.md` for harnesses without slash commands, and a per-file hash
  manifest so `--check` reports OUTDATED / MODIFIED / NEW without touching customized files.
- **Dependency-free test suite** (`tests/run.sh`, 19 files) over the scripts, the wiring between
  commands, templates and scripts, catalog and link integrity, and the generic-vocabulary
  guard; plus behavioral evals (`tests/evals/`) that run the command prose against a real agent,
  never in CI.
- **Docs**: workflow guide with right-sizing guidance, adoption path for existing codebases,
  customization layers, the data-migration review checklist, the backlog-ideas workflow, and
  decision records for rigor profiles, the baseline command, and the task ledger.
- **Product-stage calibration**: a constitution `Stage` field (`prototype → pre-release → ga`)
  plus a **Stage Gates** section let a project defer release-only MUSTs (durability, scale,
  lifecycle) to a later stage. `/prdkit-analyze`, the `[IMPL]` independent review, and
  `/prdkit-scopecheck` read Stage from the constitution (never from a dispatch prompt, preserving
  reviewer independence) and record a deferred MUST as a tracked "Deferred — stage gate" note
  rather than a CRITICAL finding — so a pre-release build stops burning fix rounds on
  production-grade hardening it does not need yet. Auth, privacy/security, and determinism/replay
  are never deferrable. Product Direction is now a required, freshness-checked constitution
  section.

### Design decisions recorded during pre-release

- **Worktree-first isolation**: `/prdkit-specify` creates each feature branch in
  `.worktrees/<branch>/` so uncommitted work, parallel agents, and IDE state on the current
  branch stay untouched; `--no-worktree` branches in place.
- **Independent review instead of multi-pass rewriting for `[IMPL]`**: multi-pass execution on
  the same checkout let each pass see the previous pass's code, so it converged by rewriting,
  not by judgment. `[IMPL]` tasks are implemented once and reviewed by an agent that did not
  write them over the real `BASE..HEAD` diff; at most three fix rounds, then `[B]` and escalate.
- **Exploration Loop for `[DESIGN]`/`[UI]`**: three passes with context cleared between them,
  each writing to an isolated `iterations/TXXX/concept-{N}/`, then a blind judgment over
  anonymized, shuffled copies against an optional Quality Bar. The mechanism was once called the
  Ralph Loop; the descriptive name replaced it before release.
- **Rigor profiles** (see `docs/adr-rigor-profiles.md`): one field, two behaviours, new installs
  default to `light`; an install that predates the field keeps `full` so nothing changes silently.
- **EARS acceptance criteria and FR-to-task traceability**: expansion requirements use
  WHEN / WHILE / IF-THEN / WHERE / SHALL patterns; story-phase tasks carry `[FR-###]`; analyze
  checks coverage mechanically; one E2E `[TEST]` task is always generated.
- **File-backed gates**: `/prdkit-analyze` writes `analysis.md`; `check-implement-gates.sh`
  enforces the clarify and analyze gates deterministically on any harness; a clean spec still
  records that clarification ran.
- **Semantic merge review**: `/prdkit-merge` records `MERGE_BASE`, requires a clean
  `specs/product-spec/`, blocks when the base's product-spec advanced since the fork, and has a
  fresh agent review the spec diff before the user confirms; rollback is
  `git checkout MERGE_BASE -- specs/product-spec/`.
- **`/prdkit-converge`**: post-implement audit of the actual code against expansion FRs, plan
  decisions, and constitution principles; its only mutation is appending convergence tasks.
- **`/prdkit-baseline`** (see `docs/design-baseline-command.md`): synthesize a first product-spec
  from an existing codebase with `[BASELINE - VERIFY]` tags for human review.
- **Task ledger** (see `docs/task-ledger-integration.md`): neutral `prdkit.ledger.v1` events to a
  project-owned command; the spool is always on, no backend is the default, core never holds a
  token or URL.
- **Generality invariant**: no stack-specific vocabulary or hardcoded toolchain commands in
  commands, templates, or scripts; everything project-specific comes from the consumer's
  constitution. The test suite enforces it.
- **Spec Kit 1.0 uptake** (upstream #4397, #4367, #3745, #3646, #3790, #4028): setup-plan emits
  the feature directory as `FEATURE_DIR` (was misnamed `SPECS_DIR`); prerequisite checks fail
  early with `/prdkit-specify` guidance when `expansion.md` is missing (unconditional — every
  validating caller reads it, so upstream's opt-in `--require-spec` flag was not carried over);
  `/prdkit-clarify` questions must be real interrogatives, never topic labels or bare
  requirement ids; `/prdkit-constitution` is scope-guarded and no longer edits dependent
  templates (they read the constitution at runtime); checklist `[x]` means reviewer-approved
  requirements quality, not implementation progress, and `/prdkit-implement` reads markers
  without modifying them (its gate stays advisory, unlike upstream's stop-and-ask).

### Removed before release

- **Lifecycle-authority and merge-integrity layer** (added, then reverted): transaction
  snapshots, claims, tombstones, endpoint identity hashes, coverage epochs, recovery-session
  chains, requirement-traceability registers, and the Integration Authority tuple. It existed
  only as command prose, no script implemented it, and no consumer project ever used it.
  Transaction guarantees are out of scope for Product-Kit.
- **`docs/commands/` mirror**: a byte-for-byte copy of every command file that nothing
  consumed. Migration 002 stays so older installs still drop the stale sync script on `--upgrade`.
- **Dead and superseded material**: two uninstalled repo-local skills, the unreferenced
  escalation template, and the never-implemented requirement-traceability ADR; three design
  docs condensed to decision records.

### Layout note

Product-Kit installs into `.prdkit/` in consumer projects (earlier pre-release versions used
`.specify/`; `init.sh` migrates a legacy `.specify/` directory automatically on upgrade).
