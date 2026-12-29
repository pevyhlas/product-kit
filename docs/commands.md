# Public command reference

Everyday use: describe an outcome with `/prdkit`, inspect progress with `/prdkit-status`.
Command definitions are thin public entry points; the [agent playbooks](../workflows/README.md)
own the operational behavior, starting with [protocol.md](../workflows/protocol.md).

- [`/prdkit`](../commands/prdkit.md) — route a request: owner direction to the inbox and the
  spec, bounded work into a new or open change, questions answered from the spec and code,
  overflow to compaction. `--explore` edits nothing, `--plan` writes a change
  record and proportional execution plan without code, `--execute` runs the bounded change;
  ready work consumes approved product/design intent. `continue` resumes from the
  change's State after checking actual repository state.
- [`/prdkit-status`](../commands/prdkit-status.md) — runs `status.sh` (`--json` for the derived
   form) and answers the question first, then outcome progress and the longest pole. Recorded
   milestone evidence and no-progress counts stay distinct from PR/test totals. The
   **Specified changes** group shows open task counts and age from `Opened`; JSON adds
   `open_tasks` to those entries in `changes`, alongside `age_days`. Read-only.
   Each open change shows `merged_prs` and `planned_markers` in JSON and their counts in text.
   The GitHub adapter counts merged PRs in `origin` whose head branch exactly equals the change
   ID, the review launcher's explicit branch selection. Missing or incomplete host evidence
   (including `host: none`, or missing `gh` or Python 3) yields `"unknown"` for `merged_prs`.
   `planned_markers` counts local spec markers naming the change ID or its number alone.
   `status.sh --focus HANDLE` returns JSON with `change`, relevant `outcome_progress`,
   and the invoking checkout's `date`, `stage`, `holds`, `inbox`, `readiness` and
   `multi_repo` when configured. Requires Python 3.11+. Lookup prefers full ID,
   exact code, code prefix (at least three characters), exact slug, then slug prefix.
   Ambiguity lists candidates and fails. Use full IDs for writes and review.
   `matching_checkouts` includes every checkout in scope with that record or branch,
   even when this checkout shadows another's copy. Reconcile the delivery worktree
   and recheck its policy, holds and evidence before acting. `--checkout-only` limits
   discovery to the current checkout. `--local-only` skips merged PR counts and
   cannot combine with `--resolve-linked` or `--pr`. In GitHub mode,
   `--pr https://github.com/OWNER/REPO/pull/42` adds a [single PR observation](ci-gates.md#pr-and-ci-evidence)
   to JSON instead of querying counts. See the [resume skill](harnesses.md#resume-skill).
- [`/prdkit-inbox`](../commands/prdkit-inbox.md) — reconcile recorded answers, then review owner
  questions one at a time through the agent. Select IDs or tags in ordinary words (for example,
  `tags ux, export`); `preview` requests a read-only review. Answers update the governing spec
  and provenance before the item is removed. Pending processing is distinct from waiting on you.
- [`/prdkit-product`](../commands/prdkit-product.md) — edit L0 (`specs/product.md` and
  `specs/product/`, or the L0 sections of `specs/SPEC.md`) inside a change, with the owner's words
  quoted. Use `/prdkit-product split` to [preview a move to linked pages](../workflows/spec.md#split-a-growing-spec)
  before or after the single file reaches its reading budget.
- [`/prdkit-target`](../commands/prdkit-target.md) — discover work from product intent and design
  together, then plan a programme: coverage, bounded children, dependency outcomes and owner gates.
- [`/prdkit-learn`](../commands/prdkit-learn.md) — compare observations with the thesis,
  qualities and hypotheses; proposals go to the owner through the inbox.
- [`/prdkit-init`](../commands/prdkit-init.md) — guided adoption.
- [`/prdkit-configure`](../commands/prdkit-configure.md) — constitution, action policy,
  capabilities and optional settings.
- [`/prdkit-doctor`](../commands/prdkit-doctor.md) — read-only diagnostics; `--json`, and
  `--strict` to fail on advisories.

On a harness without native slash commands, ask it to read `.prdkit/workflows/protocol.md` and
follow the matching installed operation. A command name does not grant extra action authority.

When using `new-change.sh` directly, pass `--programme` to include the commented outcome
checkpoint scaffold for a programme parent or continuing follow-up queue. Ordinary records get
only a pointer to the format. See [Running a change](../workflows/change.md).

`--number` takes one to nine ASCII decimal digits, with optional leading zeroes; the value
must exceed the allocated high-water mark. For numbering, a claim has three to nine ASCII
decimal digits immediately followed by a hyphen. A name starting with at least three digits
and containing a hyphen with a malformed or overlong number prefix is skipped with a warning.
Its leading digits, when they fit a change number, stay reserved: automatic numbering skips
that number, and `--number` with it stops. The warning and error name the claim's source and
how to clear it there: a record in its checkout, a closed entry in that checkout's history log,
a local branch, a branch on a named remote (then `git fetch --prune` for that remote), or a
committed claim on the current branch and each integration branch that carries it.
Automatic allocation stops at `999999999`. `PRDKIT_NUMBER_LOCK_WAIT` takes one to nine ASCII
decimal digits in seconds (default `120` when unset, `0` for no wait). Slugs contain only
lowercase ASCII letters, digits and hyphens, regardless of locale.

For projects with a UI, the optional L1 [design summary](../workflows/spec.md#layout) uses the
installed `design-template.md`; no separate command is needed.

In GitHub mode, the installed `pr-state.sh` and `ci-wait.sh` scripts collect
[GitHub PR and exact-head CI evidence](ci-gates.md#pr-and-ci-evidence). `facts.sh` produces a
[review facts pack](review-packages.md#exact-head-facts-pack). These helpers are not slash commands
or gates.
In local mode, use the [structural gate and close](ci-gates.md#local-structural-gate);
`facts.sh` remains available for local evidence.

The installed `role-digest.sh` script extracts [role-specific policy context](review-packages.md#role-digests)
as local evidence. It is not a slash command or a gate.

## Installed version and spec layout

Opted-in repositories also report their spec role, configured root and locally available
ownership evidence. `doctor.sh --resolve-linked` and `status.sh --resolve-linked` check
the GitHub snapshot using a [separate read credential](ci-gates.md#linked-spec-gates); the
default diagnostics are local and leave remote content unresolved. In a record's repository,
they list each distributed record on the trusted default as `ride-along close` information:
terminal state not checked (default), not ready, unavailable, or `ready to close — include in
the next PR`, the cue for `close-change.sh --ride-along` ([review.md](../workflows/review.md#closing)).

The `status.sh` and `doctor.sh` adoption summary distinguishes the recorded installation
version from the spec layout. In JSON, `adoption.installed_version` comes from
`.prdkit/.manifest` and is `null` if unknown. `adoption.spec_layout` is `1.0` for the current
layout family, `none` if no spec is recognized, or `unsupported` for an unsupported layout.
`adoption.mixed_spec_forms` flags competing single-file and split specs. The install version
does not certify the spec or the installed files.
Local installations also report `adoption.host: "none"` and the local integration ref when readable.
