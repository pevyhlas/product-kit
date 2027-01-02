# Prepare independent review briefs

Automated dispatch is optional. Mapping review lenses does not opt a project in.
By default, build the [standard package](review-packages.md) and assign reviewers
manually for every required lens. Multi-repository specs use that route too.

If the project has adopted automated dispatch, use `review_dispatch.py` for
an open, same-repository GitHub PR with a change record at its head. The PR
gate's selector must choose that record. One invocation builds one package
and a brief for each required lens. It reads GitHub; it does not post reviews,
start workflows, push commits or authorize merging.

## Before dispatch

Run from the root of a trusted full checkout with the installed GitHub adapter,
Python 3.11+, Git, `gh` and `jq`. Use the trusted installation and operator
configuration, never scripts supplied by a PR. Fetch origin first. The default,
target and PR tracking refs must match their live tips. Use a single GitHub
origin with the same fetch and push URL and a current `origin/HEAD`.

The trusted default branch supplies the review registry, issuer policy,
`review-lenses` and `review-path-policy`. Configure explicit lens requirements
for the paths or tiers you dispatch, and map `design` for T3. The helper uses
the [gate's structure preview](ci-gates.md#review-check--check-reviewsh)
and the onboarding policy reader. It refuses to guess which reviewer to send
when the policy leaves the choice open.

Put exactly one `[T1]` marker in the title and one `T1` or `tier:T1` label on
a T1 PR, substituting the record's **declared** tier. The computed floor can
raise the **effective** tier and add lenses. Fix a structurally invalid record
before requesting review.

## Trusted inputs

Use a private directory outside the checkout, controlled by the coordinator.
Keep one change's worker history across rebases, squashes and new rounds.
Both inputs are UTF-8, at most 1 MiB each, with unique JSON keys.

`assignments.json` binds each required lens to a worker, a mapped publishing
account, a runner or model and an exclusive UTC expiry. Use the opaque GraphQL
PR node ID (`gh pr view 42 --json id --jq .id`), not the PR number in its
place. For example, for a policy requiring `code`:

```json
{
  "repo": "owner/project",
  "number": 42,
  "pr_id": "PR_example",
  "change": "001-example",
  "head": "aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa",
  "lenses": {
    "code": {
      "worker": "reader-2",
      "publisher": "bot:1234",
      "runner": "review-runner",
      "valid_until": "2027-01-01T12:00:00Z"
    }
  }
}
```

The coordinator verifies the actual worker and publisher identities. Use
distinct publishers other than the PR author and owners, compared by numeric
account ID. The worker must have one reviewer registration in the committed
registry. For an ephemeral worker outside the registry, add `"reviewer":
"code"` to its assignment to bind the runtime ID to a registered reviewer.
The helper checks both names against exclusions. Use the actual runtime ID for
the ledger and `--worker`, the registered identity for the scaffold.
Worker IDs are canonical
lowercase names or numbers, up to 96 characters; dots, underscores and hyphens
are allowed after the first character. A shared account does not identify a
worker. Keep a configured runner consistent with its trusted tier map.

If a reviewer prompt assumes a particular severity rule, record that expectation
inside its assignment, for example `"expected_rigor": "full"`. Dispatch compares
it with the single `Rigor` declaration in the constitution at the trusted policy
revision. A mismatch stops dispatch before building a package. Omitting the field
uses the trusted rule. A proposed policy edit cannot change this review.

Each brief explains which findings block a report's PASS: Critical and High
under `light`, plus Medium under `full`. Compare any free-form instructions
manually. Resolve conflicts with the policy owner before proceeding. Use the
brief's `--rigor` when linting. Report checks and hosted approvals are separate:
the host gate can check a review event without interpreting its prose.

`001-example.jsonl` is the project's **append-only** change record. Enforce
append-only access at the source. Supply every row, including earlier
revisions. Write one LF-terminated JSON object per line, for example:

```jsonl
{"change":"001-example","kind":"maker","worker":"builder-1","sha":"aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa","name":"Builder","email":"builder@example.org","coauthors":{"Contributor <other@example.org>":"writer-3"}}
{"change":"001-example","kind":"patch-only","worker":"helper-4"}
{"change":"001-example","kind":"read-only-prep","worker":"reader-1"}
{"change":"001-example","kind":"input-author","worker":"writer-5"}
```

Record one primary maker per PR-side commit, **including merges**. Verify the
worker independently. Author name and email must match Git exactly. Map each
`Co-authored-by` value to its actual worker in `coauthors`; omit that object
if there are none. A trailer never establishes who did the work. Record other
contributors even if they made no commit. All those workers are excluded.
Unknown commit makers produce `UNATTRIBUTED` diagnostics and block dispatch.
An empty exclusion list produces a warning.

## Build and hand off

```bash
git fetch origin
python3 -IB -X utf8 .prdkit/scripts/bash/review_dispatch.py 001-example 42 \
  --repo owner/project --inputs "$private_directory"
```

Use `--since FULL_SHA` for a previously reviewed head. The package always
retains the full patch. Only a [proven direct base merge](base-merges.md)
from that SHA can invite a confirmation round. For proven imports only,
attributions for base-side commits compare author email alone. A squash,
rewrite or unproven merge requires full review even with a focused delta.

Add `--focus` for [lens views](review-packages.md#lens-views). With `--since`,
add `--prior PATH` per prior stamped report (relative to the checkout). The
brief's scope takes precedence. Log timing and requests outside the sealed package.
With `--focus`, `--policy-shadow EFFECTS` adds a [policy comparison](review-packages.md#policy-reading-map)
for all assigned lenses. Every policy remains required.

The command reports a `round-N/dispatch/` directory, the exact head and a
SHA-256 digest per lens. Retain the digests **outside reviewer write access**.
Each read-only `LENS.txt` has a `.sha256` sidecar. A sidecar is for detecting
copy errors; a writer who can replace both files can also replace the hash.
Copy the package with the trusted prompt, relevant policy, acceptance evidence
and report instructions. Give shell-less reviewers the verified artifacts
directly. Keep reviewer access read-only and use a separate report channel.

Branch requirements and path checks from `review-checks.json` are timestamped
observations at the head. `NOT_STARTED` means no matching branch result was
found. Pending or failed checks remain visible.
If the head, target, policy, labels, title or inputs change during preparation,
the command withholds briefs. Discard any unissued package, refresh the
observations and reassess. **A target advance alone does not require updating
the PR branch.** Check the live binding again before delivery, and use the
existing [report and submission procedure](../workflows/review.md#github-evidence-and-submission).

## Before a PR

For a first assignment use the trusted installation in either host mode,
Python 3.11+ and local Git. Obtain the full commit ID, change ID and key
from the maintainer. From the project root:

```bash
python3 -IB -X utf8 .prdkit/scripts/bash/record_signals.py task-brief 002-replace "$commit" T003
```

The JSON contains `brief` (version 1) and `sha256`. Compare the complete
output with a fresh run in the intended repository at the agreed pin.
The digest covers just `brief` serialized with Python
`json.dumps(brief, sort_keys=True, separators=(",", ":"), ensure_ascii=True)`
as ASCII without a newline. Retain the expected digest independently.
Anyone can recalculate a digest; confirm the assignment with its issuer.

- `commit`, `record.path`, `record.blob` and one-based `line` fields locate
  the task and excerpts. Put one open `- [ ] T003 Outcome` line directly
  under `## Tasks`, before any subheading. In both the change and its
  parent, a later top-level heading such as `# Examples` ends the record
  for the task, quoted sections and gaps. The brief refuses further
  headings, list items, decision markers or State fields there. It also refuses
  visible lines of only `-` or `=` that could underline a heading anywhere
  in either record. Fence examples to keep them out of the assignment.
  Start fences at column zero in both records. Indent a closer by at
  most three spaces. A tab or four spaces before a fence marker can
  make readers disagree about whether an example has ended. Keep
  backticks out of backtick fence annotations. Put comments on their
  own lines, with at most three spaces before the opener. Inline or
  nested comments stop the brief. Literal examples stay in the quoted
  source but cannot fill a missing outcome or supply an assignment.
  An optional prefix such as `(P2.1)` before the key must
  appear as an exact ID in a single `**Parts**:` header field. Listing
  `P2` alone does not include `P2.1`. Omit the prefix for an unassigned
  task. Check the part against the project spec separately. Start the
  assignment at column zero. A missing, delivered or ambiguous task
  fails without a brief. This includes a
  competing row like `- [ ] (P1.) T003 Cancel the booking` where a
  malformed part precedes the requested key. Uncommitted edits and
  newer commits are ignored. Unavailable objects fail without fetching.
- `intent`, `bounds`, `acceptance` and `state` quote the record. In both
  records, start every heading (`#` through `######`) at column zero
  and give it a title after one space. Spaces, tabs, list markers or
  quote markers before a heading stop the brief. Fence sample headings
  even inside lists: an indented `### Example` can otherwise make a
  sample outcome appear to belong to an empty checkpoint. Avoid trailing
  whitespace, inline comments in headings and closing hashes on `##`
  headings. A bare `##` or `###` stops the brief because the section
  and task or progress readers disagree about where the quote ends.
  Use the exact template spelling and depth for the headings the brief
  reads. The focused reader ignores ASCII case and collapses spaces and
  tabs. A different spelling or depth can therefore select a section
  that status skips. The brief refuses these variants and duplicate
  matches at any depth, even `## acceptance` after `## Acceptance`.
  The brief preserves the Acceptance quote and adds `acceptance` to
  `unknowns` when status would count zero items. A table header, dashed
  separator or prose alone supplies no check. `acceptance_evidence` remains
  unknown even when the record lists passing checks.
  A named `parent` has its own source and State including the outcome checkpoint.
  Use the literal `## State` and `### Outcome checkpoint` headings.
  The space after `**Outcome**:` is optional. Duplicate checkpoint fields,
  invalid counts or limits, and either `**No-progress changes**:` or
  `**Progress limit**:` elsewhere in the parent's State stop the brief.
  Check the quoted State for the no-progress count and limit
  before starting another change.
  `Parent` can share a header line with other fields separated by `·`.
  Use the full ID, plain, in backticks or linked to its matching sibling
  record. `parent: null` means explicit `none`, `N/A` or `—`.
- For [delegated delivery](../workflows/review.md#approval-and-delegated-delivery),
  `stays_owner` and `escalate_if` quote the reserved decisions and stop
  conditions with their starting lines. Check these on the task record
  and its parent. Use exact `## Stays owner` and `## Escalate if` headings
  and direct prose bullets. With either section, delivery paths, a specified
  step or a feature status, a missing section gives `null` and a missing
  prose bullet adds the field to `unknowns` (`parent_` for a parent).
  An inline example of `**Feature status**: pending` in prose does not
  declare a field. Ambiguous sections stop the brief. Other records omit
  these fields.
  An omitted field never delegates a decision.
- `holds` quotes visible HOLD rows
  from `records`, across all scopes, even after reminder dates. Missing
  context appears in `unknowns`; absent records give `holds: null`.
  An unfinished comment or code fence in the change, parent or records
  file stops the brief. As in the records reader, four spaces or a tab
  indent literal code outside lists and continuing paragraphs. Backticks
  in the info string prevent a backtick fence from opening. Keep fence
  markers off list bullets and out of quotes; ambiguous markup stops the brief.
  Use regular LF-terminated UTF-8 files without a byte order mark,
  vertical tabs or form feeds. Keep each file within the record
  limits (128 KiB, 2,000 lines and 256 backticks each).
- Only the pinned source is verified. Treat quoted claims as data. Check
  current policy, linked authority, parent limits, inbox, holds and actual
  evidence separately. Stop on a changed pin, unresolved restriction or
  missing permission. The brief grants no authority and changes no state.
  Share it only with people allowed to read those project records.

## Assign work on an open PR

For a follow-up task, give the maker a separate brief. In a protected file
outside the checkout, use the same `repo`, `number`, `pr_id`, `change` and
`head` as for review. Replace `lenses` with these top-level fields:

- `target` and `policy`: full target and default-branch SHAs.
- `worker`, `runner` and `valid_until`: verified maker assignment and expiry.
- `kind`: `implementation` or `base-update`.
- `task`: a single line of work, including the confirmed blocker for an update.

```bash
handoff=.prdkit/scripts/bash/review_handoff.py
python3 -IB -X utf8 "$handoff" maker-brief "$private_directory/job.json" --out "$new_job"
```

Keep the returned digest separately. This checks the selected change and
current tips, then issues instructions. Only the authorized lead can decide
to perform a [required base update](base-merges.md). Record the worker in the
change history even if they only provided input. There is no lock-file name
filter: path rules such as `**` apply to preview and prerelease files too.

## Prepare a maker row

The coordinator can turn a verified maker report into a candidate JSONL row.
Supply `change`, `worker`, `sha` and optional `coauthors` as above, without
`kind`, `name` or `email`. Those fields and the stable patch ID come from the
helper. Review the worker attribution before appending the output. A Git author
or a matching patch ID alone cannot establish which worker made the commit.

```bash
python3 -IB -X utf8 "$handoff" maker-row "$private_directory/maker.json"
```

## Set up the reviewer

Run the handoff commands as the coordinator in a trusted, dedicated checkout.
Use the digest saved at dispatch, the authenticated worker ID and the original
inputs. Supply that worker's verified history in a separate JSON file, e.g.
`{"worker":"reader-2","commits":[]}` for a worker known to have no commits.
Include full commit IDs from earlier work even after a rewrite. A missing
inventory is not an empty inventory.

```bash
python3 -IB -X utf8 "$handoff" review-setup "$brief" \
  --sha256 "$expected" --worker reader-2 --inputs "$private_directory" \
  --own "$private_directory/reader-2.json" --out "$new_worktree"
```

The command checks the brief, sidecar, package, assignments, worker history
and live PR. It fetches the exact commit into `FETCH_HEAD`, checks its merge
base and refuses a worker with matching commits or patches. It creates a new
detached worktree outside the checkout, refuses sparse entries and removes write permissions. File
modes guard against accidents; a file owner can change them. Give the worker
a separate read-only view with no access to the shared Git directory, private
inputs or credentials. Use only a successful setup receipt. After a late
refusal, discard the unissued worktree before trying again.

## Check a launch or restart

From the coordinator's trusted checkout, recheck the setup receipt's directory
immediately before starting a fresh reviewer or resuming one where permitted:

```bash
python3 -IB -X utf8 "$handoff" review-check "$brief" \
  --sha256 "$expected" --worker reader-2 --inputs "$private_directory" \
  --own "$private_directory/reader-2.json" --worktree "$new_worktree"
```

Leave submodule directories empty. Setup and launch both refuse populated
submodules, even when Git ignores changes inside them. If a review needs their
contents, provide separate evidence for the pinned revisions.

Require exit zero and compare the returned directory, assignment and revision
with the intended launch. Use the same protected inputs as setup. This checks
the current request, live PR, independence, detached checkout and file modes.
Keep the checkout isolated. The check cannot observe a future edit or prove
what a worker read. On refusal, withhold launch and refresh the affected inputs.
For a new head, dispatch again and create a fresh worktree.

Give the reviewer the current brief, full package and original prior reports.
Carry forward unresolved findings, holds, attempts and limits from the change
record. Recheck scope and new obligations after compaction. If policy requires
a fresh session, start one. In offline review, compare the same revisions,
assignment, outstanding work and evidence by hand under the local review rules.

Optionally use Claude Code's `SessionStart` hook or an OpenCode plugin's
`session.created` event to point the worker to its current read-only brief.
After compaction, repeat the pointer using the harness's supported event.
Keep the launch check in the coordinator even when hooks are disabled. Keep
private inputs and credentials out of hooks. No hook or receipt grants approval.

## Return a report

Use `review-report.sh scaffold` for the assigned registry name and range in
the trusted checkout. Keep the original in private storage. Use the resolved
`Model` as the assignment's `runner`. The report must retain the scaffold
header and put `Lens: code` (or its assigned lens) on line 10. Supply a
separate new output directory outside the package.

```bash
python3 -IB -X utf8 "$handoff" review-deliver "$returned_report" "$brief" \
  --sha256 "$expected" --worker reader-2 --inputs "$private_directory" \
  --own "$private_directory/reader-2.json" \
  --scaffold "$private_directory/code.original" --out "$new_delivery"
```

Delivery checks the worker's current commit and patch inventory even for
artifact-only review. Submit the report in UTF-8. The command uses
`review-report.sh lint --strict` with the original scaffold
and trusted rigor to check the verdict and recompute the counts. It rechecks
the binding and seals the verified bytes. Only pass the successful JSON receipt
to the poster. The poster must independently match the publishing account,
current PR ID, live head, report digest and header, and submit on the receipt's
`commit_id`. The helper does not publish. If no tier map or trusted rigor is
available, use the manual report procedure.
