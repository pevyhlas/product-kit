# Targeted review packages

`build-review-package.sh CHANGE BASE [HEAD]` retains the full BASE..HEAD commits, diffstat and
binary diff. `--since REV` adds a focused delta using the existing trusted merge-base and
automatic-merge/fallback rules; it never replaces the full diff. `--context PATH` snapshots a
whole tracked regular file at HEAD; `--evidence PATH` copies stable local evidence to
`evidence/<basename>` without certifying its revision, completion or applicability. Duplicate
source paths are copied once. Basename collisions (including ASCII case variants) get the next
available numeric suffix (`ci.md`, `ci-2.md`, etc.) in attachment order. If the name would
exceed the destination's filename limit, a short hashed name with a suffix is used instead.
Use `manifest.tsv` for the exact name, repo-relative source, and copied blob. `--facts` copies the exact change's
cached pair to `evidence/facts/{summary.md,index.json}` without certifying its binding.
All input paths are repository-relative. Ordinary `--evidence` cannot use the source paths
`facts` or `facts/*`, or a file whose basename is `facts`, including ASCII case variants,
even in a package without `--facts`.

## Lens views

For several reviewers on a large spec, add `--lens NAME` per assignment
(lowercase, up to 64 characters; Python 3.11+). For example:

```bash
bin=.prdkit/scripts/bash
bash "$bin/build-review-package.sh" "$id" "$base" "$head" --lens security --lens test
```

Send `focus/core.md` and `focus/lens-NAME.md` first (8 KiB each).
Read the listed mandatory sources, including `focus/required.md` when present
(another 8 KiB maximum). Full patches, policy, evidence and source reads are
separate. Only unchanged general overviews and whole-part discovery move off
the default path. A citation still requires its target. Follow the standard
route if the core says so.

Use literal paths or directory prefixes in a part's **Code** field, for example
`` **Code**: `src/labels/`, `tests/labels/` ``. Both revisions contribute.
Views prioritize edited sections, owning parts, cited decisions and constraints.
Security and test emphasize relevant sections; design, architecture and other
lenses see broader part context. Check `focus/sections.tsv` (`focus/delta-sections.tsv`
for a follow-up) for overflow, ambiguous ownership, unmapped paths and unresolved citations.
Expand for dependencies and missing coverage. Ranking cannot waive an obligation.

For custom assignments, the manual builder accepts `--rank-as NAME=PROFILE`
once per declared lens. Choose `test`, `security`, `architecture` or `design`.
For example, to put test changes first for two independent reviewers:

```bash
bash "$bin/build-review-package.sh" "$id" "$base" "$head" \
  --lens qa-client --rank-as qa-client=test --lens qa-service --rank-as qa-service=test
```

Each view retains its own name, prior reports and policy triggers. The profile
orders suggestions and can add test-path hints. It cannot narrow required reads.
Use the assignment name for evidence and events. Without the option, existing
views keep their usual order.

Follow `Journey link: P1 → J-01` from an affected part to the customer promise.
`J-01 → P4` suggests another part to inspect, even if its code did not change.
Check the `shared-journey` spans for interfaces and compare the promise with the
record's acceptance evidence. The hints combine explicit journey IDs in part
files and architecture table rows on either side. They stop after one shared
journey. For a gap, request the indexed revision and section. With that revision
checked out, use `read-spec.sh --index PATH` and `read-spec.sh --section 'Success' PATH`.

For a correction add `--since "$previous"` and `--evidence PATH` per prior
stamped lens report (up to 1 MiB). Verify copies against the originals and prior
policy. A matching base, head and lens locate a verdict; they cannot authenticate it. Inspect
`delta.patch` and any resolutions first only with verified prior coverage.
Follow the [merge rules](../workflows/review.md#merge) and brief. On a rewrite,
incomplete delta, ambiguous evidence or changed scope, review the full range.

The `Reason:` line in each lens view explains the starting point. Check the
comparison and required context first. If the range differs, check the stamped
base and head. For a missing match, check the lens, size and original header.
Keep the completed `review-report.sh` scaffold intact and attach any local
summary as separate evidence. Reconcile duplicates and lint invalid reports.
One matching PASS or FAIL can locate a correction. Recheck every finding;
the brief can still require the whole patch.

### Measure a round

Use the returned package directory for `pkg`. Append events outside the package:

```bash
bash "$bin/review-focus.sh" "$pkg" test start >> "$log"
bash "$bin/review-focus.sh" "$pkg" test request "$base:specs/parts/p1-labels.md#Interfaces" >> "$log"
```

Supply requested text at that revision with its source. Record `written` when
the report arrives and `posted` after actual publication. Each JSON line includes
the build time, round, range and lens. Compare start-to-written time, posting
delay, requests, actual token use and missed blockers on comparable reviews.

## Policy reading map

**Shadow only.** Could a reviewer safely defer a procedure? Compare the suggestion
with independent full reading. Read every policy in order, even a deferral.
Keep authority, holds, escalation, severity, review duties and cross-cutting
constraints in the constitution or `always` files. Split mixed files first.

With maintainer approval, [pin](customization.md#binding-policies) this file as
`.prdkit/memory/policies/review-reading.md` (`memory/policies/review-reading.md`
in source). Its entire content is one fenced JSON block, including the fences:

````markdown
```json
{
  "version": 1, "lenses": ["test", "security"],
  "effects": {"edit": ["public"], "record": [], "export": []},
  "paths": {"src/": ["edit"], "specs/changes/": ["record"]},
  "policies": {
    "docs/review.md": "always",
    "docs/export.md": ["effect:export", "lens:security"],
    "docs/clients.md": ["interface:public", "operation:follow-up"]
  }
}
```
````

Classify every other pin once. Literal files and directory prefixes ending
in `/` add effects; each effect names all affected interfaces. Use lowercase
lens-style names. A procedure matches **any** listed trigger, including
`operation:review` on every round, `operation:follow-up` with `--since`,
`path:src/` for that path key and any assigned lens. Lens-only lists are invalid.
In an installed consumer, check the proposed worktree map before ordinary
constitution review. Source mode has no `--reading-map` check: use
`dev binding-policies` for pins and inspect the proposed classifications manually.

```bash
bash "$bin/check-adoption.sh" --reading-map
# After adoption on the trusted branch, supply assessed effects including indirect ones:
bash "$bin/build-review-package.sh" "$id" "$base" "$head" --lens test --policy-shadow edit,export
```

Use trusted tooling. Pass `unknown` for uncertainty or policy impact.
`focus/policy.json` explains the comparison across the full diff and follow-up
(both rename paths and deletions), with proposed pins separate. Missing maps,
unknown assignments or effects, uncovered paths, policy changes and context
gaps mean full reading. Failed pin checks stop comparison. Only a separate
policy decision could reduce mandatory reads.
Consumer comparisons refuse unresolved host switches between the checkout,
range and committed defaults. [Governance paths](base-merges.md#governance-paths)
count as policy; unavailable classification means full reading.

Compare `preview_bytes` plus expansions with `full_bytes` (trusted policy
artifacts once; full cost on fallback). Log each simulated extra read with
`bash "$bin/review-focus.sh" "$pkg" test expand docs/export.md >> "$log"`.
Measure actual reads, repeats and tokens separately. Check for blockers hidden
in deferred files; report misses and stop the pilot before relying on it.

### Compare two reading maps

Run `bash tests/test_binding_policies.sh -v` in the source checkout. Each
`policy trial` line shows rule visibility, distinct bytes opened in the
simulation and total policy bytes. The mixed preview's `STOP: missed rule`
is the expected warning: relying on that preview alone would miss a blocker.

The paired fixture removes an original key. The same blocking rule appears first in an
export procedure, then in the universal rules. The expected decision is to
block both edits. The test checks whether the rule is visible, including after
a simulated expansion, on a follow-up and under full fallback. It records an
initial miss even if an expansion later recovers the rule.

For a reader trial, freeze the obligations, expected decisions and acceptable
evidence before generating either package. Have independent reviewers log
which rules they would consult, then read all required originals. Record one
row per revision, assignment and layout: expected and found obligations,
decision, fallback reason, preview bytes, unique extra bytes, repeated reads,
full bytes and elapsed time. Keep transcripts private. Stop on any omission
or incorrect decision. A fixture showing the right text cannot establish
reader comprehension or authorize a shorter review.

## Read order

In an opted-in repository, a package or facts pack collected from local objects alone
reports composite bounds as unavailable. Use the root/ref/commit and owned scope from the
[linked spec gate](ci-gates.md#linked-spec-gates) to identify the verified snapshot.

On the standard route, `index.md` and the [review prompt](../templates/review-prompt-template.md) direct
reviewers to open `diff.patch` first, then `evidence/facts/summary.md` if the coordinator verified
the attached pair, then the **Review obligations** section of `index.md`. Read `obligations.md`
next if linked there as required. This keeps the normal path to at most four package reads.
The index shows a compact obligation list inline when it fits; the companion holds the same
text when it doesn't. It includes binding BASE text and trusted default-branch policy with
source pointers. Unchanged obligations
appear once. Comparisons ignore leading and trailing blank lines, but leave captured bytes
untouched and preserve every other whitespace difference. Changed text appears directly below
its BASE counterpart, marked proposed; new text is proposed only, and removals retain the
BASE text marked for review. Reviewers reconcile the proposals against BASE, as described
in the [review workflow](../workflows/review.md#review). Facts don't set obligations or grant
approval, and their bounds inventory does not show full bound bodies.

The index shows at most 2 KiB of excerpts. The excerpt budget for the obligation list as a
whole is 16 KiB, including source labels and formatting. If the captured material would
exceed that budget, is not valid UTF-8 text, a BASE obligation cannot be resolved, or a
selected full or collapsed reference has no definition, the index shows no partial list and
explicitly requires reading `context-manifest.tsv`, the relevant packaged context, the bounds
inventories with their input bindings if present, and `context-gaps.txt`. Inline text permits
tab and LF but no other C0, DEL or C1 control characters. This includes rejecting CR even in
CRLF; the original artifact stays byte-for-byte. Otherwise, reviewers open
other files only to investigate a finding or resolve an obligation. The dispatcher still supplies
mandatory obligations and unresolved questions that automatic capture missed.

The package records the bounds state in `bounds-status.txt`: `absent`, `collected`,
or `unavailable`. Before writing spec files, both collectors check the BASE and HEAD trees
for ASCII case-folded aliases at or under `specs/`, including ASCII case variants of that root.
Unicode case-folding and normalization aliases are outside the threat model.
Within that namespace, non-ASCII paths and unsafe entries (including symlinks and gitlinks)
also make the result unavailable at either revision. Confirmed absence requires a checked inventory
with no applicable spec inputs and a valid scope record. The usual HEAD-ancestry lookup can supply a historical
record (including a follow-up to a record closed at or before BASE), but not binding BASE
acceptance. Missing or invalid scope, malformed headers and unsafe or unreadable inputs do
not establish absence. A missing child and its HEAD bounds gap alone do not trigger the
full-context fallback. Unresolved references remain separate gaps. First specs are proposed;
removed BASE specs remain binding evidence.

## What is automatic

The four-column `manifest.tsv` inventories artifacts. `context-manifest.tsv` adds
`artifact, source_rev, source_path, source_blob, first_line, last_line, obligation, reason`
(tab-separated). It includes:

- the full change record at BASE and HEAD when they differ, plus recovered historical scope on a
  closing head when not already represented;
- the union of the BASE and HEAD parents' headers, outcome checkpoints, actual child rows, and
  dependency/hold/limit sections, not whole parent records;
- spec IDs and heading links cited by the child and selected parent text, resolved at each
  source revision and including nested item bodies. Full, collapsed, and shortcut Markdown
  reference links use definitions in the same document, even outside the selected excerpt.
  Label matching folds case and collapses whitespace. Bare brackets without a matching
  definition are literal text; task-list markers are never references. Undefined full or
  collapsed references name their usage in `context-gaps.txt`. Dropping a citation or
  parent reference does not drop the BASE target; a closing record's historical context
  is labeled separately;
- the **actual** installed `bounds.sh` output on materialized HEAD canon and the actual child's
  scope when bounds inputs exist (a recovered scope record keeps its historical binding). When
  relevant inputs differ, `bounds-base.txt` and `bounds-base-inputs.tsv` capture the BASE scope
  independently. With no BASE child record, all BASE bounds are considered conservatively.
   If BASE bounds are unavailable, the package keeps the gap and can still excerpt verified BASE
   bodies, but may omit all BASE bodies when the input tree fails preflight. The package
   compares bound bodies by ID across both revisions, including IDs that dropped out of
   candidate scope;
- trusted constitution, its [binding policies](customization.md#binding-policies)
  and any registry/config at `policy_at`. New or re-pinned documents are also
  captured at HEAD as `policy-proposed`, never as authority. The config runs only through its
  `## Configuration` section when the adoption gate and doctor also read no rows after it
  (otherwise, or when that section is absent or invalid, the whole file); BASE and HEAD
  product/architecture canon and `specs/design.md` where present, and conservative
  part/cross-interface context. The full diff remains authoritative for what changed. Absent
  conventional canon and optional registry/config files are not gaps, even if other specs exist.

Ambiguous IDs/headings, missing/unsafe objects, unsupported links and unverified verification
are recorded in `context-gaps.txt`, not silently discarded. Explicit snapshots keep their
HEAD bytes; when different, the BASE counterpart is also packaged. Selections are structural
context, not a recursive link crawl or proof of semantic completeness.
The reviewer needs no shell or network when the package is inside its allowed read boundary.
The builder does not render the review prompt. The dispatcher sends it and makes the
[spec review rules](../workflows/review.md#review) readable when reviewing spec edits.

Explicit whole-file snapshots remain under `context/<repo-relative-path>`; generated spans
use the disjoint `context-sections/` namespace. Repeated exact spans share an artifact while
retaining each obligation's provenance. Final artifact bytes/hashes are checked before completion.
Spec enumeration uses literal NUL-delimited Git paths; rejected entries remain named gaps.

A clean full package can be reused only for the same head, range, trusted base and policy
after checking its artifact inventory. This builder can create a fresh round for a head
packaged with the older format. Old rounds and evidence are preserved; no migration is
needed, and rebuilding is not an approval. Extra context, evidence or a focused delta needs
a fresh package. A different head can be packaged even if only the record changed.
Interrupted rounds retain their number and evidence. A completion binding is written last
by same-directory rename.

All existing guard leaves (regular, directory, FIFO or symlink, including dangling/nonregular
targets) refuse without opening or reclaiming them. Directory creation and a same-filesystem
hard-linked private claim establish ownership; a leaf type precheck alone does not. Cleanup
is unarmed until claim confirmation and verifies the owned inode before release. Interrupted
or unsupported claims can remain stale for explicit reconciliation; no automatic lock repair,
new runtime dependency or implicit host operation is attempted.

## Role digests

```bash
bash .prdkit/scripts/bash/role-digest.sh [--extra FILE]... [--config FILE] <role>
```

The digest reads the consumer's working tree, not HEAD or the trusted integration branch. It
reads `.prdkit/memory/constitution.md`, its verified binding policies in order,
then optional `.prdkit/memory/agents.md`
(not the root `AGENTS.md`). Then it reads the files listed in optional
`.prdkit/memory/role-digest.conf`, or in `--config FILE` if supplied, followed by `--extra` files
in flag order. The config is plain text: one literal path per line, with empty lines and lines
starting with `#` ignored. No quoting, globbing or shell expansion is applied. All paths are
relative to the consumer root; spaces are allowed, but dot components, control characters and
symlinks are not. No config is created by the installer.

Sections use the same [focused Markdown grammar](../workflows/spec.md#generated-tracking-navigation)
as `read-spec.sh`. The digest checks each entire file and assigns each line to its nearest
recognized heading: each span starts at its heading and ends before the next heading of any
level, or at EOF. Text before the first heading is not a section. The heading and body are
searched literally, line by line (including comments and code within a section). Case folding
and word boundaries are ASCII: letters, digits and `_` are word characters. Quote a multiword
role. Headings inside literal blocks do not start sections.

Each match has a `Section: path:first-last | heading | content_blob=HASH` header followed by the
exact bytes in that inclusive line range and a separating newline. The footer lists the
unfiltered Git blob ID and path of every input, including the config, or `absent` for a missing
optional file. An inaccessible path or a lookup that cannot confirm absence is refused, not
listed as `absent`. Section hashes also use Git's blob format. The digest contains no timestamps.

Exit `0` means a complete digest, including an explicit empty notice when no sections match.
Exit `2` means bad usage, missing constitution, or a refused input. Unsupported Markdown names
the file and gives a `--raw` hint: use `read-spec.sh --raw` for a spec or open other files
directly. A refusal emits no partial digest. This evidence does not decide approval or change
any gate. It needs Git and standard tools, not jq or network access.

## Exact-head facts pack

`facts.sh` collects evidence from a Git checkout at the intended commit. The live index and
working tree do not need to be clean. The [review workflow](../workflows/review.md#review)
specifies when the pack is collected, verified and attached.

Without `--head`, the current `HEAD` is used. Pass `--base` to use the same base as the package
builder; otherwise the helper uses the unique merge base with local `main` or `master` in
`host: none`, or the locally available `origin/HEAD` in GitHub mode.
It never fetches. Python 3.11+ (stdlib only) is needed;
`jq` isn't. Local mode uses no host evidence, even with `--pr`; it reports
`not collected: host is none`. In GitHub mode, only `--pr` with `gh` available triggers a
host read through `pr-state.sh`. A missing,
failed or mismatched PR snapshot is **not collected**, never green. Check names and links from
the snapshot are preserved exactly. The PR's base tip can differ from the local diff's merge base.
With verified facts, that summary is the place to read the collected status; without facts the
package index states that it did not collect exact-head CI. Do not investigate missing optional
CI evidence by default. When policy requires that evidence, it still must be verified.

The local collectors run against a private, detached snapshot of committed `HEAD`, with its own
Git index, metadata and object store. They see only objects reachable from `HEAD` within the
repository's recorded shallow boundaries. That history must be available locally. Doctor's
sparse-archive proof lookup uses only those objects, so a proof commit elsewhere in the live
repository cannot affect the pack. Use standalone `doctor.sh` for live diagnostics, including
stale-worktree and default-branch advisories.

The snapshot uses raw committed bytes, not checkout filters, and does not register a worktree
or initialize submodules. Ignored files, generated link targets, live edits, local Git
configuration and other worktrees do not enter the facts. Diff whitespace uses Git defaults
and the committed attributes at `HEAD`. Symlinks must stay within the snapshot; a target not
in the snapshot stays absent.

Before creating scratch, collection and `--verify` sum the expanded size of all committed
`HEAD` blobs once per path, including symlink blobs. The default budget is 256 MiB: it limits
the raw checkout while leaving room for ordinary source and assets beyond the separate 16 MiB
bounds budget. Set `PRDKIT_FACTS_SNAPSHOT_MAX_BYTES` to a positive decimal byte count (at most
18 digits, no leading zero) to override it. A tree larger than the budget reports
`not collected: snapshot over budget` and exits 2 without creating scratch or writing a facts
pack. An invalid override also exits 2. On refusal, omit the facts from the review package.

Within the budget, each run builds a fresh snapshot in Python's temporary directory (`TMPDIR`
on Unix when set to a usable directory). Allow room for the raw checkout, Git's index and
other temporary files, and a new compressed pack of the reachable history. The budget does not
cap that history pack, which can differ in size from the consumer's existing packs.

The cache contains a `summary.md` of at most 60 lines and the full `index.json`; excess detail
is linked from the summary. The key is facts script version, base SHA, and head SHA. The index
records commands as provenance, each marked `"audience": "maintainer-rerun-only"`. Shell-less
reviewers must not try to run them. The index also records exit statuses and results, base/head
tree IDs (which bind the committed files), and hashes of the path map, collector, local tools,
shallow boundaries if present, and CI observation. Doctor evaluates the snapshot on the effective
UTC date (`PRDKIT_TODAY` can override it); the date is hashed as an input. Unchanged inputs
produce byte-identical output; no collection timestamp is stored. The SHA-256 of the raw index
bytes in the summary detects a mixed pair. Collect and check the pair, attach it with `--facts`,
then check the copied pair at `evidence/facts/summary.md` and `evidence/facts/index.json` before
dispatch. The builder checks copy integrity, not the pair's binding or review readiness.

Use the full commit IDs. After successful collection, run the following against the
returned facts directory. Only on success, attach with `--facts` and check its copy:

```bash
stamp=$(bash .prdkit/scripts/bash/facts.sh "$id" --base "$base" --head "$head" --check-pair "$dir")
# After attachment, with pkg set to the resulting package directory:
bash .prdkit/scripts/bash/facts.sh "$id" --base "$base" --head "$head" \
  --check-pair "$pkg/evidence/facts" --expect-index "$stamp"
```

Both invocations must succeed and print the same index SHA-256. The helper checks
the change and range and regenerates the entire summary from the canonical index.
It neither collects evidence nor authenticates its source. A consistent old pair can
still be stale. After failed collection, omit the facts even if an old pair checks out.

For a compact handoff, add `--locators` to the second `--check-pair` invocation.
It prints JSON instead of the bare digest, without recollecting: change, range, facts
version, collector role and digest, index SHA-256, results and pointers within
`index.json`. Policy version and expiry are unknown (`null`). Keep the original
evidence under your own retention policy. A link or hash cannot restore deleted
content; an archive cannot authorize a merge.

Regenerate older facts packs and review packages when preparing a package in the new layout;
no migration is needed. The collector hash also changes whenever a kit upgrade changes the
collector, so a pair collected before the upgrade fails `--verify` with `inputs changed`:
collect it again.

The summary covers captured collector results. The bounds collector lists constraints, non-goals
and qualities; it does not assess compliance, spec or design fit, or correctness.
Facts run the same bounds helper as the package against the snapshot's committed objects.
They compare the helper and all its shell dependencies with the SHA-256 entries in the install
manifest committed at `HEAD`, then execute the checked bytes from scratch. The index records
the manifest blob, expected hashes and comparison result. If the manifest pin is unavailable
or the bytes differ, bounds are unavailable. This comparison does not establish
[pinned-source installation proof](ci-gates.md#adoption-gate--check-adoptionsh).
The index also records the state
(`absent`, `collected`, or `unavailable`) and the selected scope revision when resolved.
Bounds checks the expanded blob sizes of every file it stages under `specs/` before
materializing any of them. The 16 MiB budget per revision counts each path separately,
even when several paths reference one blob. Exceeding it makes bounds unavailable.
The selected scope record must be a regular, non-executable, LF-terminated record with one
valid tier and no unsupported State review field;
the bounds collector also validates the scope fields. Missing scope or incomplete capture
is unavailable, not absent. No HEAD state waives binding BASE bounds.
Collector failures are recorded in a successfully written pack. If spec preflight fails, facts
skips its Python worktree snapshot and records the gap in the pack. A snapshot collision outside
the spec namespace leaves the checked bounds result intact and records affected collectors as
not collected. Exit 2 is a refusal (such as
bad inputs, head mismatch, unsafe links outside the spec inputs, changed inputs during collection
or unsafe cache).

Use `facts.sh --verify "$id"` with the original options to recompute and compare without writing.
It exits 0 if both files match, 1 on drift (including a missing pack), or 2 on refusal. CI may
run it with a restored pack; it is advisory unless the consumer makes it a required check.
A different toolchain, evaluation date or CI state can legitimately cause drift. Packs made
before snapshot-based collection use an older version key and should be regenerated.

### Path-to-check map

Optionally commit `.prdkit/memory/review-checks.json` (a UTF-8 JSON object). The kit doesn't
install a default map or name any checks. A plain glob-to-names map is evidence only:

```json
{
  "docs/**": ["Documentation"],
  "src/**/*.py": ["Unit tests"],
  "src/public/*": ["Interface compatibility"]
}
```

To also enforce these checks in the [review gate](ci-gates.md#path-conditional-check-runs),
commit a version 2 map to the trusted policy branch:

```json
{
  "version": 2,
  "checks": {
    "Documentation": "app:12345",
    "Interface compatibility": "app:67890"
  },
  "paths": {
    "docs/**": ["Documentation"],
    "src/public/*": ["Interface compatibility"]
  }
}
```

In version 2, bind every name in `paths` to the numeric GitHub App ID in `checks` (the App ID,
not the installation ID or bot account ID). Check names are exact, nonempty strings; duplicate
keys, case variants of the same bound name, unknown version 2 fields and unbound names are invalid.
For GitHub Actions, the App ID filters out other Apps and commit statuses; it does not identify
the workflow. Any workflow, including one the PR adds or edits, can publish the bound name.
If a changed path requires the name, matching runs from the bound App in multiple check suites
at the same head make the binding ambiguous and fail the gate. Verified retries within one
GitHub Actions workflow run count once, using the latest attempt. Same-named jobs in one
attempt or duplicates without verified retry evidence are ambiguous. Use job names unique
within and across workflows, and protect workflow files with code owners or a ruleset.

The [version 2 onboarding projection](ci-gates.md#project-a-github-protection-policy-version-2)
uses these same check names to describe their producers. The App binding stays in the check map.

Both formats use case-sensitive, repository-relative globs that match the entire path. `*`, `?`
and `[abc]` match within one component; a whole `**` component matches zero or more components.
Matching rules are combined with duplicates removed. The net diff includes deletions and both
paths of a rename. A copy adds its destination; the source is included if it also changed.

The facts pack reads either format from the collected head and uses version 2's `paths` as
the evidence map. Each changed path is listed in the index even if no rule matches. A mapped check
absent from the PR's required inventory is marked **not reported as required**, with no inferred
result. With no map the pack reports that it is absent.
