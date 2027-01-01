# CI gates for consumer repositories

[Compare setups and costs](choose-review-and-ci.md) · [Consumer CI example](#consumer-ci-example)

Three installed helpers provide read-only CI checks: adoption validates the installed kit,
review validates eligible GitHub reviews for the current PR head, and strict doctor checks the spec and
agent context. Online review gating needs `gh`, `jq` and host access in every tier. Adoption,
doctor and offline review previews need no host credential; no helper needs a model credential.
Doctor evaluates [opt-in change-record thresholds](#change-record-thresholds) only when
the merged PR count is known.

[Compare evidence scope](evidence-scope.md) offline when several obligations
share a check. A reference is not approval.

## Local structural gate

Install with `init.sh --host none` to open, review and close changes without a code host.
The installed gate uses committed policy on local `main`, or `master` when `main` is absent.
`--base <local-integration-branch>` selects a different local branch for review and close.
With `--json`, these are the successful outcomes:

| Mode | Result | Authority | Exit |
| --- | --- | --- | --- |
| Local structural check | `pass` | `structural` | 0 |
| GitHub preview without `--pr` | `preview` | `none` | 3 |
| GitHub gate with verified PR evidence | `pass` | `host` | 0 |

Local success means structure passed; T1–T3 warn that the review minimum was not
host-verified. Keep acceptance and review evidence under project policy. `close-change.sh`
records the full reviewed pre-close commit and accepts an optional inert `--pr` locator.
`facts.sh` can collect local evidence, but reports CI as `not collected: host is none`.

The GitHub launcher is not installed locally. When registered, the launcher selects the
adapter from the manifest at its trusted policy commit and refuses `host: none`. Its exact
PR binding requires `authority: host`; a direct `check-review.sh` reads the local installation's
manifest. After switching modes, review the workflow registration separately.

## Consumer CI example

For a GitHub **copy** installation with a tracked `.product-kit` submodule,
save this as `.github/workflows/feedback.yml`. Replace the sample Python test
with your application command, or add only `project` alongside existing tests.

```yaml
name: PR feedback
on: pull_request
permissions:
  contents: read
jobs:
  application:
    runs-on: ubuntu-24.04
    steps:
      - uses: actions/checkout@3d3c42e5aac5ba805825da76410c181273ba90b1
        with:
          ref: ${{ github.event.pull_request.head.sha }}
          persist-credentials: false
      - run: python3 -m unittest tests.test_booking
  project:
    runs-on: ubuntu-24.04
    steps:
      - uses: actions/checkout@3d3c42e5aac5ba805825da76410c181273ba90b1
        with:
          ref: ${{ github.event.pull_request.head.sha }}
          fetch-depth: 0
          persist-credentials: false
      - run: git remote set-head origin "$DEFAULT_BRANCH"
        env:
          DEFAULT_BRANCH: ${{ github.event.repository.default_branch }}
      - run: bash .prdkit/scripts/bash/check-adoption.sh
      - run: bash .prdkit/scripts/bash/doctor.sh --checkout-only
```

Both jobs run PR code. This gives feedback on the proposed head, not
[trusted enforcement](#direct-required-workflow-recipe) or a merge-group result.
The [manifest check](#adoption-gate--check-adoptionsh) skips source proof;
[doctor](#checkout-qualification) reports advisories without blocking on them.
Add `--strict` when the team is ready to resolve those advisories.

## Product-Kit self-development probe

The Product-Kit source repository is a kit source repository, not an ordinary installed consumer, so `init.sh`
continues to refuse that target. Maintainers can still exercise the consumer contract from a
trusted checkout P with `scripts/maintainer/self-host.sh probe`: P creates a disposable consumer C,
commits candidate H as C's `.product-kit` gitlink, runs H's documented installer, and uses P's
`check-adoption.sh --repo C --head <C-sha> --require-source` for the verdict. H's installed
checker is never executed for the verdict. This compatibility probe runs an already-under-review
candidate as the maintainer; it is not a sandbox. See [self-development](self-hosting.md).

## Review onboarding

The optional installed `review-onboarding.sh` (Python 3.11+, standard library only) renders
the committed review policy and can compare it with the GitHub default branch's current
settings. It is read-only. There is no apply mode.

### Version 1 setup (repository controls)

For version 2, replace the declaration and settings expectations below with the
[protection policy](#project-a-github-protection-policy-version-2). Both versions use the same
trusted-ref selection and reviewed-digest argument.

1. Upgrade the trusted gate and, if used, the [registered launcher](#launcher-contract).
   Have the owner review the declaration and any policy changes as a diff under the previous
   trusted policy. A candidate checkout is not trusted readback policy.
2. Commit `.prdkit/memory/review-onboarding.json` on that branch. For example:

   ```json
   {
     "version": 1,
     "required_checks": {
       "CI / test": "app:12345",
       "CI / analysis": "app:67890"
     }
   }
   ```

   List every unconditional required status check by exact context and GitHub App ID.
   At least one App-bound check is required. The App ID is separate from owner and publisher
   account IDs. The [path-conditional map](#path-conditional-check-runs) is shown separately
   (a legacy map is evidence only). If a check is in both maps, its spelling and App ID must
   agree. The file is unseeded; leaving it absent opts out.
3. After the reviewed change lands, run from the consumer repository. Use the same literal
   short policy branch as the launcher. GitHub mode takes the commit from
   `refs/remotes/origin/<branch>`, which `refs/remotes/origin/HEAD` must name. The single
   github.com `origin` fetch URL must agree with `--repo`. Prepare those refs yourself; the
   helper never fetches. In `host: none`, commit the host selector in `.prdkit/.manifest`
   and omit `--repo`; the named local branch supplies the committed plan.

   ```bash
   bash .prdkit/scripts/bash/review-onboarding.sh --policy-ref main --repo OWNER/NAME
   ```

   Review the plan and retain its SHA-256 digest. The [trusted path policy](#trusted-path-policy)
   owns the tier floors and lens obligations. A T3 `**` default overlaps every lower row;
   one T3 path raises the whole PR. For a narrow exemption, explicitly describe the owned
   and exempt zones without an overlapping T3 catch-all. Uncovered paths fail the gate.
4. Make any approved GitHub settings changes manually under the owner's separate authorization.
   The plan expects an active PR requirement and no bypass actors on any applicable source,
   including implicit admin bypass. Verify the settings using the reviewed digest:

   ```bash
   bash .prdkit/scripts/bash/review-onboarding.sh --policy-ref main --repo OWNER/NAME \
     --readback REVIEWED_PLAN_SHA256
   ```

   The digest is checked before any API call. Readback requires authenticated `gh` and binds
   the live default branch and tip to the plan. If the branch or tip changed, review a new plan.
   Requests start at `https://api.github.com`; `gh` can follow redirects. Readback refuses
   a different repository name, changed repository ID, or a different branch name.

Use the narrowest operator credential that can see the required evidence: repository
**Metadata: read** for repository metadata, active branch rules, and the repository ruleset
index and detail endpoints; **Contents: read** for the branch tip; **Administration: read**
for classic protection.
GitHub omits ruleset bypass actors unless the caller has write access at that level.
Repository rulesets may need repository **Administration: write**; inherited organization
rulesets need write access at the owner and the organization detail endpoint requires
organization **Administration: write**. Keep this credential separate from required workflows.
Hidden actors, unsupported shapes and incomplete or changing inventories cannot be verified.

`--json` returns one object with `version`, `plan`, `plan_sha256` and `readback` (`state`,
`findings`, `observed`). The digest hashes the plan alone as compact UTF-8 JSON with sorted
keys, ASCII escapes and no trailing newline. A complete observation shows the source of each
check and bypass actor, the PR requirement, and any separate workflow rules.

| Exit | State | Meaning |
|---|---|---|
| 0 | `not-requested` | Valid GitHub plan; readback was not requested. |
| 0 | `match` | A complete, stable GitHub inventory matches the reviewed plan. |
| 1 | `mismatch` | Complete evidence shows a difference from the reviewed policy. |
| 2 | `invalid` | Invalid options, configuration, runtime or reviewed digest. |
| 3 | `cannot-verify` | Live binding or a complete, stable inventory could not be established. |
| 4 | `unavailable-no-host` | Valid `host: none` plan, with or without readback; no host was contacted. |
| 5 | `not-configured` | No committed opt-in declaration. |

Two reads narrow the race window; they are not an atomic settings snapshot. Version 1
inventories workflow rules without verifying their identity. A match on either version does
not verify exact-head checks or approvals, CODEOWNERS coverage, or the workflow run consumed
by GitHub. No verdict grants merge authority.

### Project a GitHub protection policy (version 2)

For hosted setup, the same committed file can also declare the repository, target, rulesets,
registered review workflow, expected bypass actors, and check producers. The reader binds the
repository and target to the origin and policy branch selected above. Here is an example in
editable form:

```json
{
  "version": 2,
  "required_checks": {"Verification": "app:15368"},
  "github": {
    "repository": "OWNER/NAME",
    "repository_id": 1001,
    "target": "refs/heads/main",
    "rulesets": {"branch": 2001, "recorded_review": 2002},
    "recorded_review": {
      "source_repository": "self",
      "path": ".github/workflows/recorded-review.yml",
      "sha": "0123456789abcdef0123456789abcdef01234567"
    },
    "expected_bypass_actors": []
  },
  "producers": {
    "Verification": {
      "workflow": ".github/workflows/verify.yml",
      "job": "Verification",
      "subjects": ["head"],
      "source": "reviewed-delta"
    }
  }
}
```

Replace the example IDs and pin with the repository's values. `self` resolves to the protected
repository; use `OWNER/NAME` for a separate workflow source. A pin is a full lowercase
40-digit commit SHA; repeated-digit placeholders such as all zeros are invalid. An empty
bypass array declares no bypass. When enabled, add `github.queue` with `method`, `strategy`
and `max_members`, for example `{"method":"SQUASH","strategy":"ALLGREEN","max_members":1}`.
Omitting it projects `queue: null`. Use `group` as a producer subject when the workflow also
produces the check for merge groups. Version 2 requires a committed
`.prdkit/memory/review-checks.json` **version 2** with an exact name and
[App binding](review-packages.md#path-to-check-map) for every named producer. Use `15368` for
GitHub Actions. In the example, both the job display name and its check run name are
`Verification`. Optional producer `paths` list additional repository-relative source files,
such as local reusable workflows and local actions. The proof covers the workflow and the
files declared there.

Write the declaration as sorted, compact JSON with ASCII escapes and one final LF:

```bash
python3 -m json.tool --sort-keys --compact review-onboarding.draft.json \
  .prdkit/memory/review-onboarding.json
bash .prdkit/scripts/bash/review-onboarding.sh --policy-ref main --repo OWNER/NAME --require-v2 --json
```

Run the reader after the declaration lands on the trusted policy ref. `--require-v2` makes
missing and older GitHub declarations an error for callers that need the protection projection.
The output includes `plan.github`, `plan.producers` and normalized `plan.expected_bypass_actors`.
Projection works offline. To preview live registrations, repeat the command with
`--readback REVIEWED_PLAN_SHA256`. GitHub's effective-rules response determines what applies
to the branch; the reader does not evaluate targeting. It reads each applied ruleset's
detail at its source to verify bypass actors. The branch ruleset must supply the PR and
App-bound status rules and any declared queue; the organization ruleset must require the
pinned workflow. The reader checks the configured source repository,
path, and commit and confirms that the pin names a commit containing a regular workflow file.
Use **Contents: read** on the workflow source as well as read access to the target.
The v2 preview needs the same ruleset write-access credential described under readback
above, because GitHub omits `bypass_actors` from ruleset details without it; without those
actors the preview reports `cannot-verify`.

The v2 baseline expects the declared bypass list on each named ruleset, zero additional
native approvals, and no extra approval, review, or up-to-date-branch requirement. Additional
effective rules (including classic protection and stricter inherited rules) show up as drift,
as do missing rules. An omitted queue means the direct route. The registration preview reads
status contexts and App bindings. A producer whose binding is only path-conditional has no
equivalent branch-rules registration and yields `cannot-verify`.

The v2 result includes the effective rules and, for complete stable reads, a snapshot SHA-256
alongside the reviewed plan SHA-256. Differences show their source; unavailable or changing
evidence reports a UTC timestamp and `cannot-verify`. Version 1 readback and `host: none`
onboarding continue without hosted projection fields.

For direct protection changes and producer `sha` pins, see
[paused owner setup and pilot receipts](github-setup.md).

### Verify the producer for a reviewed head or group

The trusted review launcher uses the committed v2 projection after the existing native review
passes. It binds required Actions results to the declared workflow path, unique job, check
suite, run, current attempt and event. A producer edit must satisfy the old policy, including
its approvals and checks. A group must contain the exact reviewed member deltas; land a
producer or policy edit in its own group. The launcher reports the proven source entries and
host identities with the verdict.

**Trust assumption:** the protected target is never force-pushed. GitHub records the PR head
on a `pull_request` attempt but does not record its synthetic execution merge commit. The
launcher uses Git to verify the declared source files across possible target tips and their
merge bases with the PR head. If a target commit changed, added or deleted a source, update
the branch from the protected target and re-run. If a rename could bring unrelated target
changes into a newly added source or move it to another path, the verdict holds and names
the affected paths. The live merge ref and both nested PR association SHAs (`head.sha`
and `base.sha`) are mutable. Direct proof uses the attempt's recorded top-level `head_sha`.
A `merge_group` attempt uses the recorded group commit from the shared binding directly.

Direct proof also requires GitHub to report one matching PR association on the attempt,
including the head repository and branch and the target repository and branch. GitHub can
omit this association for forks or change it when a branch is reused. The workflow run's
original `created_at` must be at or after the PR's `created_at`; a later rerun does not
change that bound. The timestamp rules out older runs, and the other identity checks still
apply. Missing or invalid evidence holds the verdict. The launcher takes a single snapshot.
If it ran before the producer jobs finished, re-run the required review after they complete.

Without trusted project input coverage, the launcher requires every applicable old-policy
check. Projects can pin an input coverage adapter with `coverage_adapter` (`version: 1`,
`sha256` of the reviewed adapter). Trusted integrations can supply its version- and
digest-bound output for the exact subject to the same evaluator. The stock launcher does not
execute project adapters or accept coverage from candidate code or artifacts.

## PR and CI evidence

```bash
bash .prdkit/scripts/bash/pr-state.sh [--repo OWNER/NAME] <pr-number>
bash .prdkit/scripts/bash/ci-wait.sh [--repo OWNER/NAME] [--timeout SECONDS] [--interval SECONDS] <pr-number> --head <sha>
```

These optional helpers need Python 3.11+ (standard library only) and an authenticated
GitHub CLI with `gh api --allow-escape-sequences` support. They do not need `jq`. `--repo` defaults
to the current repository as resolved by `gh` on github.com; pass it explicitly to avoid
remote ambiguity. The helpers report observations, not gate decisions or merge authorization.

`pr-state.sh` exits 0 with one JSON object on stdout, or exits 2 on a refusal. It reports:

- `repo`, `number`, `state` (`OPEN`, `CLOSED`, or `MERGED`), `draft` (boolean), `head_sha`,
  `base_ref`, `base_sha`, `mergeable`, `merge_state` (GitHub's enums, including `UNKNOWN`),
  and `fetched_at` (UTC timestamp).
- `required_checks`, sorted by name: `{name, status, conclusion, link}`. An unobserved
  required check is `NOT_STARTED` with null conclusion and link; pending checks have null
  conclusion. The links are evidence, not destinations the scripts visit.
- `reviews.latest_by_account`, sorted by numeric ID: `{account_id, review_id, state,
  submitted_at, commit_sha}`. Only submitted reviews are included; later host order breaks
  timestamp ties. `reviews.blocking` is the subset whose latest state is `CHANGES_REQUESTED`,
  including requests on older commits. This is not trusted-policy eligibility or the review
  gate's objection replay.

For handoff, `status.sh --pr https://github.com/OWNER/REPO/pull/42` adds `delivery`
to overview or focused JSON. It uses `pr-state.sh --delivery --repo OWNER/REPO 42`
without enabling a gate. The URL selects the PR, not the change: confirm that link
yourself. It compares the invoking checkout's HEAD by equality only (`pr_head`,
`merge_commit`, `different` or `unknown`). A squash can have a distinct `merge_sha`;
a missing merge SHA leaves a merged observation `incomplete`. Neither proves deployment.

This view gives check IDs, app IDs and results, and reports the latest submitted
review per account. `stale` means a different reported commit; `reported_head`
doesn't establish the submission-time tip or undo dismissal. Missing history needs
original evidence. On a failed or moving read, status keeps local results with
`delivery.status: unavailable` and a diagnostic on stderr. Retry from the exact URL.
`observed` describes a read, never a pass. Saved observations can immediately age.

Only `--delivery` can report a partial view when [active branch rules](https://docs.github.com/en/rest/repos/rules#get-rules-for-a-branch)
include `workflows`. Workflow files do not enumerate required check names.
After rechecking the rules, PR and reviews, it returns `status: incomplete`,
`required_workflows` in `incomplete_reasons`, `required_checks: null` and
`authority: none`. Inspect required workflows and checks on GitHub. Ordinary
`pr-state.sh` and `ci-wait.sh` still refuse these rules.

`ci-wait.sh` accepts a full lowercase head SHA. It waits for every required check to conclude
and returns 0 only if all concluded `SUCCESS`. Exit 1 prints each non-success result as
tab-separated name, conclusion and link (or `-`), with up to 12 lines of log excerpt per
result. Logs are retrieved only for verifiable GitHub Actions `FAILURE` or `TIMED_OUT` jobs;
other results include a note that no supported excerpt is available. Exit 2 means bad
arguments, no required checks, a stale head, or unavailable, malformed or ambiguous
evidence. Exit 3 means timeout, including when a required check never appears. The
defaults are 600 seconds overall and 10 seconds between polls.

Both helpers match named requirements from the current base branch's classic protection
and active rulesets to the PR's exact head, not a synthetic merge commit or an older head.
They read up to 10 numbered ruleset pages of 100 entries and exit 2 if no short (possibly
empty) page confirms the end within that budget. They refuse missing or repeated pages,
unsupported required workflow rules (except for the partial view above), and ambiguous
duplicate contexts. Before reporting evidence or rerunning a job, they recheck the PR
binding, requirements, and exact-head check identities, statuses, and conclusions.
If a check changes during confirmation, `ci-wait.sh` keeps waiting and `pr-state.sh`
refuses the snapshot. This narrows the race window; it is not an atomic GitHub snapshot.

There is no rerun by default. With `--rerun-on FILE` and Actions write access, each failed
check may be rerun at most once per invocation. Put one literal UTF-8 substring per line
(blank lines are ignored). A match in the verified job log can trigger the job rerun, which
GitHub may extend to dependent jobs. The helper announces the request on stderr and waits
for a replacement check result on the same head. Use only operator-approved signatures;
logs are untrusted evidence.

CI can also run `bash .prdkit/scripts/bash/facts.sh --verify "$id" --base "$base" --head "$head"`
after restoring the saved [review facts pack](review-packages.md#exact-head-facts-pack). Use the
original options, including `--pr` if it was used to collect CI. This is an advisory drift check,
not a new gate; it is required only if the consumer configures it as a required check.

## Adoption gate — `check-adoption.sh`

```
bash .prdkit/scripts/bash/check-adoption.sh
```

Both adoption lanes and doctor verify [binding policies](customization.md#binding-policies)
against the project's own constitution. `--head` checks the committed files together,
ignoring local substitutes. An unpinned declaration, missing document or hash mismatch
fails. The review gate checks both the trusted policy revision and the proposed head.
Only the trusted rules govern this review. If one branch pins a file while the other
edits it, reconcile the pin and contents before landing, even when Git can merge the
two cleanly. Unrelated target changes do not require a branch update.

The default lane checks copy integrity against the install manifest and the configured
adoption restrictions on every PR. It is **not pinned-source proof**:

- the tracked kit submodule commit matches the recorded `adoption-pin`;
- `.prdkit/.manifest` exists, its `version:` matches the kit source `VERSION`, and its
  hash matches the recorded `adoption-manifest-sha256`;
- each configured harness carries exactly the kit's public commands, as regular
  copies under `mode: copy` or resolving symlinks under `mode: symlink`;
- no kit-internal bootstrap leaked into the install.
- every manifest-listed file exists, and kit-owned command/workflow/helper content matches
  its recorded hash; project-owned templates and policy may be customized;
- selected AGENTS.md/Codex targets have one intact managed entry section, whose hash is
  recorded separately so consumer text outside it remains project-owned;
- the agent tier map has no banned ids, reasonless overrides, or literal ids beside a
  shared baseline, and its vendored snapshot matches its recorded provenance (sha256 and
  library commit: this catches hand edits and baseline mismatch, not upstream origin). Once the map
  declares a `Tier baseline:`, every agent projection must exist and match the resolved
  model/variant and neutral body (`render-agents.sh --check` checks the same projection rules).

Consumers may impose additional restrictions in the `## Configuration` section of
`.prdkit/memory/config.md`:

```
- adoption-pin: <full 40-hex kit commit>
- adoption-manifest-sha256: <sha256 of .prdkit/.manifest>
```

Unset keys skip their restriction (the gate then still validates the manifest and command
surface). The gate is manifest-driven: the pin is read from the tracked gitlink and the
expected surface from the manifest, so a `mode: copy` install passes CI with no submodule
checkout at all (a `mode: symlink` install still needs the source present for its links
to resolve). When the kit source is readable, its VERSION and shipped command set are
cross-checked as well. `--json` includes `source_verification:"not-requested"` alongside
`result`, `checks` and `findings`; a pass in this lane must not be treated as source proof.
Both adoption lanes expect a non-empty LF-terminated manifest and, when present, adoption
configuration. A failed or incomplete inventory is not a clean result.

### Strict pinned-source installation proof

```bash
bash .prdkit/scripts/bash/check-adoption.sh --require-source --json
bash .prdkit/scripts/bash/check-adoption.sh --head HEAD --json
```

These select the **installation-only** proof lane, not the default agent-tier/projection
checks. Run the default lane too when those checks are required. The source path defaults to
`.product-kit` (`adoption-source` can name another normalized repo-relative path). The exact
source revision comes from that path's gitlink in the consumer's committed `HEAD`, never its
index or the source checkout's current revision. `--head <commit>` instead reads that
consumer commit's gitlink, manifest, configuration, installed blobs, Git modes and link text.
It ignores unrelated index and working-tree substitutions; it does not certify dirty bytes.
Without `--head`, installed files and restrictions come from the working tree.

The verifier uses only local Git objects from the initialized source repository at that path:
it does not fetch, initialize a submodule, install anything, or edit config, records or the
index. Missing source repositories, commits, trees or required blobs fail strict verification.
Git replacements are disabled. On Git versions that cannot suppress partial-clone lazy
fetches, partial-clone object reads are refused.

The shared installer mapping selects the expected paths from the pinned source tree, honoring
harnesses and `agent-tiers`. Kit-owned helpers, workflows, commands and managed-section data
must match those source blobs, independently of manifest hashes. Missing/extra kit paths,
wrong Git executable modes, duplicate/missing manifest entries and wrong command links fail.
Command symlinks must name the canonical relative source path; worktree proof also checks the
bytes the links actually serve. Committed proof checks link text, not a mutable source checkout.
The AGENTS.md managed section is compared with pinned data without executing source code;
in-repository aliases work, and bytes outside the section remain project-owned.

Customized memory/templates remain project-owned. Expected
conffiles must still exist, but their bytes, modes and prior pristine hashes need not match
the new source. Kit-owned paths outside the pinned mapping are rejected. Explicit
`adoption-pin` and `adoption-manifest-sha256` restrictions still reject drift; the installer
does not silently rewrite or ignore them.

Only exit **0** with `source_verification:"verified"` establishes this source proof.
JSON also reports `scope:"installation"`, `source_revision`, `consumer_revision`, and the parsed
installation profile (`host`, `harnesses` as an array, and `mode`).
Failure reports `source_verification:"failed"` with findings. This establishes byte/mode/link
equality to the committed pin, **not** source provenance, publisher trust, review eligibility,
release approval or permission to merge. Execute the checker and its libraries from a trusted
installation when relying on its result; candidate-controlled verification code can lie.

Once policy, reviewer accounts, release/source and committed-record prerequisites are prepared, a
consumer without additional frozen pin/hash restrictions can apply an upgrade with one
`bash .product-kit/scripts/init.sh --upgrade` command and verify it without copying hashes.
This proof alone does not make the upgrade review-free or complete the release prerequisites.

## Review check — `check-review.sh`

```bash
bash .prdkit/scripts/bash/check-review.sh --pr <url> [--head <rev>] [--base <trusted-ref>] [--json] <change-id>
```

The **2.x tier minimums are unchanged**. The gate uses the effective record tier after
checking trusted policy, the tier floor and T0 paths. It enforces these minimums for the current PR head:

| Tier | Qualifying `APPROVED` reviews |
| --- | --- |
| T0 | None required. The structural checks and complete live host read must still pass. |
| T1, T2 | At least one independent `review-publishers` account. |
| T3 | At least one independent `review-publishers` account **and** one `review-owner` account. The owner needs the exact head by default; see [Per-PR owner approval](#per-pr-owner-approval) for carry options. |

The PR author counts for neither role. An account listed in both keys counts **only as owner**;
commit authorship is irrelevant. By default, only the account’s latest submitted review
on the exact current head counts. A new SHA needs fresh approvals unless it qualifies for
[closing-commit approval](#closing-commit-approval), publisher diff-carry (below), or
[owner carry](#per-pr-owner-approval).

A review counts on the commit it was given on. When an update from the base leaves the PR diff
unchanged, GitHub moves existing reviews to the new head and reports that head as their commit. The
gate reads the head ref's push activity (`repos/<head repo>/activity`; the token needs read access to
the head repository) and finds when each commit arrived. A review reported on a commit that arrived
only after the review was submitted (or in the same second) can count on the branch tip at
submission. It counts on no commit if the activity does not show the tip or the ref moved in the
submission second, and an approval also counts on no commit if that tip is the current PR head. A
moved comment, change request or dismissed approval given on the head still withdraws that
account's earlier head approval. The `--json` result's `reviews_repointed` (`review`, `reviewer`,
`reported`, `given_on`) and the corresponding text line report the inferred tip, or `unknown` in
JSON when the tip could not be determined; the text line also says when the review counts on no
commit. If the activity cannot be read, has an invalid entry or does not show the head, or the
head repository is gone, the check fails.

Trusted `.prdkit/memory/config.md` on the default branch can set `publisher-approval: diff-carry`.
An independent publisher's or mapped lens reviewer's latest submitted approval can then count
from an ancestor that push activity confirms was the branch tip at submission. The last push
strictly before submission must start a continuous, timestamp-ordered chain ending at the current
head, with each later push starting from the previous push's tip. A gap, unreadable or out-of-order
activity, a timestamp tie in the chain, or a push in the submission second prevents carry. The reviewed
commit and the current head must each have one readable merge base with the trusted target.
Their net PR diffs must be byte-identical, including binary patches, file modes and full object IDs.

- **Linear history:** the gate compares the endpoints. Adding and then removing a temporary
  file between the reviewed commit and the head does not change that comparison.
- **History containing a merge:** the head itself must be a clean two-parent merge with the
  reviewed commit first and a commit on the trusted target's first-parent chain second. The
  gate checks the exact merge tree, an empty remerge diff and matching stable patch IDs for
  the incoming and applied changes. It checks every imported commit against each parent,
  including side histories and both sides of renames. Touching a reviewed or [trust path](base-merges.md#governance-paths)
  prevents carry even if the change was reverted. Protected paths at the merge must match
  the second parent. An intermediate merge, even one followed only by an empty commit,
  cannot qualify through the linear rule.

The merge base is inferred from Git history. It does not establish the target tip at review
time, who pushed, or whether GitHub's update-branch operation made the push. Policy comes from
the current trusted default branch. Carry requires the installed GitHub helpers, Python 3.11+
and complete local history. Upgrade the pinned workflow launcher together with the trusted
installation: older launchers omit the new helpers, disabling even linear carry with the
new gate. See [base merges](base-merges.md) for proof limits and
additional protected paths. If the proof fails or exceeds its limits, check the gate warning
and obtain approval on the current head. Owner and agent approvals keep their own rules.
Explicitly required lenses and required checks still apply to the current head. To bind
publisher approvals to the reviewed commit, keep `exact-head`: it disables diff-carry, leaving only the
[closing-commit approval](#closing-commit-approval) exception.

The default is `exact-head`; setting it explicitly or omitting the key adds no output fields
or lines. Only `diff-carry` echoes the mode as `publisher_approval.mode` in `--json` and in
text, and reports carried approvals in `reviews_carried` (`review`, `reviewer`, `given_on`,
`head`) and on their own text lines. `reviews_repointed` still reports where GitHub moved a
review, even when the approval cannot carry.

With optional `review-lenses`, the publishers are the union of the accounts mapped to
reviewer identities in trusted `agents.md`. For example, `code=bot:1001, design=bot:1004`
lets either App meet the T1 or T2 minimum, but only `1004` can supply the T3 design
approval. Without a `design` mapping T3 fails even if the owner approves. Mapping both
names to `bot:1001` lets one approval cover both areas. An objection from either App
still blocks at every tier, whether its area supplied a required approval or not.

As in 2.x, the worker must cover **every applicable T2 concern**; the gate can verify
at least one, because there is no authoritative list of required areas in the change
record. With lenses, the live `--json` result adds `areas`: one row per configured area
with `area`, `reviewer` (numeric account ID) and `review` (GitHub review ID). The last
two are null if no mapped independent publisher approved. `reviews` retains all qualifying
approvals even if more than one covers an area; `blocking` lists open objections separately.

**As in 2.x, a push does not clear an objection.** An eligible account’s `CHANGES_REQUESTED`
on **any commit of this PR** blocks every tier, including T0. The gate reads all review pages
in submission order. The objector must submit a later qualifying `APPROVED` (on the exact
current head unless eligible to carry), or an owner/maintainer must dismiss the
**objecting review itself** on GitHub. A comment,
approval from another account, or dismissal of a different review cannot clear it.
Pending reviews have no effect.

The checked head must match the open PR and its base must match the trusted target. Incomplete
or inconsistent pages, missing `gh`/`jq`, or an API error fail the check. With `--json`, only
`result: pass`, `authority: host` and exit 0 mean success. A structural preview without `--pr`
needs no host tools; it exits 3 if it would otherwise pass, 1 on problems. `reviews` lists
qualifying approvals; `blocking` lists outstanding objections. Both identify the account,
review ID and policy role; each blocker also records the SHA on which it was submitted
in `commit`. Project review obligations and required checks still apply.

Policy comes from the current `origin/HEAD`, never the candidate or its merge base. Configure
`review-host: github`, numeric `review-publishers` or `review-lenses`, and `review-owner` on the default branch.
`--base` must resolve to the default target or a listed `review-integration-branches` ref.
The gate checks the change record, closure log, trusted Rigor, tier floor and T0 path rules.
Use one `**Tier**:` field beginning with `T0`–`T3`, optionally in backticks. A reason can
follow after whitespace or a separator such as `·` or `—` and can repeat the leading tier.
The gate reports a different tier in the reason as malformed and names the conflicting tier.
The value runs to the end of the line or to a `·` that starts another `**Field**:`.
A malformed field is reported separately from a missing one. In history, the floor keeps
every tier a field names. If the gate names an earlier revision of another change record,
inspect that revision before amending the carrier's declaration and requesting reviews.
A rename or deletion can leave that earlier tier binding even when the record is gone at the head.
Only top-level `specs/changes/<id>.md` files are change records. The gate rejects a
`**Review**:` field in the State of the carrier record at the fork or of a record affected
by the branch-side history or net diff, even if a later commit removes the field. Records
imported unchanged by an adoption or target sync do not count as branch edits. A close
must have its own per-change entry at the closing commit; the shared log alone cannot
establish a close.
See [the configuration template](../templates/config-template.md) for key syntax.

### Closing merged records

Install the updated trusted gate and launcher before using the new
[carrier options](../workflows/review.md#review-carrier). Older gates refuse the new
commit trailers. GitHub `--ride-along --before-review` keeps the ordinary carrier's
non-record change and tier requirements. `--sweep` instead prepares a dedicated
cleanup PR targeting the trusted default. Both prepare locally without host approval.
At the final head every required reviewer must approve again, including an owner where
required. Neither a close-parent approval nor a carry policy satisfies that check.

For a sweep the gate walks the linear history from the merge base. The first commit
adds only a new carrier. At both the merge base and trusted default the gate checks
the carrier and each record to be closed against open records, individual and folded
log entries and condensed numbers. Legacy number reservations still apply. Each
record to be closed must have a single open identity and no prior disposition.
Later commits may update the carrier, archive one merged
record apiece, or close the carrier last. Each archive commit binds both IDs with
`Prdkit-Close-Carrier: <carrier> <id> sweep`, deletes the unchanged regular file and
adds exactly one new, valid entry. The old file must match both the merge base and
the trusted default. Specified or distributed records, edits to prior records, extra
paths, merges and mixed closure modes disqualify the sweep.

Only those proven deletions contribute T2 in place of their former tiers. The gate
still checks identities, the new carrier's entire tier history, path floors, required
lenses and checks. Reviewers verify delivery or supersession and the preservation of
obligations. Git history alone cannot prove those judgments.

### Decision delivery

For [delegated delivery](../workflows/review.md#approval-and-delegated-delivery), the gate binds
the open T3 record to the committed target T and verifies the carrier's task deletion, status
update and `Delivery paths`. A verified edit removes only that parent record's tier contribution;
other records, requirements and approvals still apply. L0, L1, combined-spec and kit policy
edits cannot use the exception.

**Trust contract.** Install the updated trusted gate and registered launcher before using
this flow. On every eligible target, require the gate for integration and prevent direct
pushes, force pushes and bypasses. The gate treats a qualifying T3 record on that protected
target as the trusted target decision. By default it does not query the original approval.
Re-approve older or imported decisions at T3 when their approval under an enforcing gate
cannot be established. In `host: none`, maintain equivalent owner discipline on the committed
local target; the gate checks structure and does not attest who approved it. To revoke or amend
a decision, update each target that authorizes it. Bind or serialize integration so a green
result against an earlier target cannot authorize a merge against the new one; recheck the
actual target, policy and head under the [launcher contract](#trusted-all-pr-execution--check-pr-reviewsh).

Only an attempted lower-tier delivery needs Python 3.11+ for this proof. A failed proof
refuses the lower claim; declare T3 for a deviation. The optional JSON `decision_delivery`
reports `verified` or `refused`, a refusal reason, and the bound parent, task, target, head and
parent blob when available. It carries no approval. Status shows the recorded Feature status.

Projects that want T3 for standalone L1, split parts and `specs/SPEC.md` can opt in with
`- review-layer-floors: on` at the trusted policy tip P. Split parts can still use verified
decision delivery when covered by Bounds. Use the split layout to delegate L2 edits; the
combined spec always requires T3 when opted in. `off` (also used when the key is absent)
preserves existing tiers for ordinary spec edits. L0 stays at T3 in either setting.
The gate refuses a malformed trusted `review-layer-floors` setting in `## Configuration`,
including a missing `:`, a blank or unsupported value, or a duplicate setting.

### Approval obligations

Use `check-review.sh --json` to show who still needs to act. Read
`approval_obligations` together with the top-level `pr`, `head`, `pr_head`,
`authority`, `base_trusted` and `policy_at`. The view describes the gate's
approval minimum at that observation. Refresh it when reviews or refs change.

- `coverage` is `complete`, `partial` or `unknown`. A complete assessment
  can include missing approvals. If the tier or range is unresolved, `items`
  is null (`unresolved-review-tier`). A local check, preview or failed review
  lookup can list known requirements but leaves their status `unknown`.
  Treat an absent field from an older installation as unknown too.
- Each item names `role` (`owner` or independent `publisher`). A nonempty
  `any_of` lists alternative lenses for **one** requirement. A named `lens`
  is mandatory in its own right. For example, approving design can satisfy a
  code-or-design group while a separate code requirement remains missing.
  At T0 the list can be empty, or contain mandatory lenses.
- `status` is `satisfied`, `missing` or `unknown`. A satisfied item's
  `evidence` identifies `reviewer`, `review`, `given_on` and `kind`; `reason`
  gives the same kind (`exact-head`, `close-parent`, `diff-carry`, `per-pr`
  or `exact-head-opt-in`). Otherwise evidence is null. Missing means
  `no-qualifying-review` or `exact-head-required` for an explicit lens.
  Unknown reasons include `preview`, `host-unavailable` and `carry-unavailable`.
  For example, if push activity cannot establish the tip when a review
  was submitted, an approval that depends on carrying that review can be
  `unknown` only for requirements that reviewer could satisfy. An unreadable
  opt-in matters only if an owner approval could carry. For example, if
  local history proves the only approved commit is no longer an ancestor
  after a rewrite, the owner requirement is `missing` even when comments
  are unavailable. A missing commit object leaves carry `unknown`. A publisher
  approval is also `missing` when verified history rules out carry from
  the known review commit, for example after an extra commit on top of a
  base merge. A missing push cannot undo that refusal.
  If the last push before submission ends at A and the next starts at B,
  the feed cannot establish which commit was current at submission.
  If the review could carry or local proof is unavailable, check the
  missing activity before requesting another review. The requirement
  stays `unknown`. Local history alone cannot grant
  approval. Verified exact-head approvals still count.

For example, list the outstanding actions without interpreting messages:

```bash
jq '.approval_obligations | {coverage, reason,
    outstanding: [.items[]? | select(.status != "satisfied")]}' result.json
```

Inspect `blocking` separately even when every approval is satisfied. Check
the verdict, exit code, required checks and any additional project reviews
before integration. The explanation cannot authorize it.

### Owner scope

Use the [owner brief](../templates/pr-summary-template.md#owner-brief) on the decision PR
and its deliveries. For example, approve comparing appointments, switching only on
confirmation, keeping the original on conflict and showing the confirmed result. Split
or reject individual effects **before** approving the final set. A fee or early release
is a new choice even in the same file.

`review_tier` shows the effective tier, mandatory mapped lenses and T3 owner requirement.
Null means unresolved, never an exemption. Recheck an unverified linked spec,
invalid record or moved target, policy or head before relying on the summary.
Still cover all applicable concerns. `owner_decision` is advisory; the actual `result`,
approvals, objections, required checks and exit code govern. Local and preview checks
cannot establish coverage.

The pilot can see only classic branch protection. A v2 installation using rulesets
alone is incompatible: scope stays `unproven`. To trace a T1/T2 delivery from a
trusted GitHub installation:

```bash
bash .prdkit/scripts/bash/check-review.sh --owner-scope --json --pr "$url" --head "$sha" "$id"
```

The same optional flag works on direct `check-pr-review.sh` with an upgraded trusted
installation (`native.owner_decision`). `upgrade-trusted-owner-scope` means the trusted
installation lacks this proof; the native gate still runs. Use a separate observation, outside required CI.
Before integration repeat against the current protected default, policy, reviews and
delivery head. Check holds and revocations from all sources. Never act on stale advice.

For this pilot start the **unedited review body** with one of these exact lines,
substituting the full decision change ID, task, full commit IDs and exclusive UTC expiry:

```text
Product-Kit decision: 004-switch DECISION_HEAD expires=2027-03-01
Product-Kit fit: covered 004-switch T002 TARGET DELIVERY_HEAD
```

The `review-owner` approves the complete T3 revision. A separate mapped `spec-fit`
publisher must check the actual effects (including indirect behaviour), task evidence,
exclusions and escalation triggers against the original and current contracts. On the
next line append the [spec-fit report](../templates/spec-fit-prompt-template.md).
It must pass strict lint at trusted rigor. `covered` needs PASS, complete mapping and
evidence, no deviations or unresolved claims. The other fit markers need FAIL.
Submit only after admission and all preceding deliveries. Never infer fit from paths,
a general approval or a prior review.

| Advice | Response |
|---|---|
| `covered` | Independent fit **APPROVED** on this exact head. Cite the proof; do not reopen the same choice. Obtain every approval required today. |
| `new-decision` | For a changed promise request changes with `new-decision` instead of `covered`. Show only the delta, consequence, options and recommendation; return to T3. |
| `reserved` | For a separate owner act request changes with `reserved`. T3 always requires owner approval under existing policy. |
| `unproven` | Resolve the named gap or use ordinary review, escalating uncertain delegation to T3. |

The trace follows the record's first-parent history. Each admission or removal needs a
unique merged PR whose final tree equals the landed tree (including a squash). It checks
the original keys against single removals, live reviews, policy continuity and open PRs
touching the record. A changed native review inventory or a peer rename with unknown
source leaves scope unproven. `remaining` is at the target, **including** the proposed task. A
complete parent still closes separately at T3. A changed decision needs fresh proof.

Conservative pilot limits: same-repo PRs on the current default with observable classic
protection, at most eight record revisions in 64 target commits, 20 open PRs with up to
100 files each, 25 commits per reviewed PR, five attributed authors per commit and 50
reviews. Ambiguous history, competing work, drops, changed policy or unrelated spec edits
can leave scope unproven. Verify historical protection and off-host direction separately.

### Trusted path policy

The optional `review-path-policy` assignment is a single-line JSON object in trusted
`.prdkit/memory/config.md`. It requires Python 3.11+ (standard library only). With the
key absent, the gate retains its existing requirements and output.

For example, after registering `spec-fit` as a reviewer in trusted `agents.md`, require the
kit's [spec-fit prompt](../templates/spec-fit-prompt-template.md) for changes to `src/`:

```text
- review-lenses: code=bot:1001, design=bot:1004, spec-fit=bot:1005
- review-path-policy: {"paths":[{"glob":"**","min_tier":"T0"},{"glob":"src/**","require":["spec-fit"]}]}
```

Keep the project's other reviewer mappings. The gate checks the mapped account's review
state; `review-report.sh lint` separately checks the fit fields for reporting.

The key, `review-lenses` bindings and `agents.md` registry come from the committed
policy tip (**P**): `origin/HEAD` in GitHub mode. The gate finds the single merge base
(**S**) of the pinned, trusted integration target (**T**) and checked head (**H**).
Rules apply to the net diff from **S** to **H**. Deletions, both sides of renames,
mode and type changes, gitlinks, change records and closing log entries count. Copies
count only at the destination if the source is unchanged. Target-only changes and
working-tree or index changes do not count. In `host: none`, P and T are the same
committed local integration tip (`main`, `master` fallback, or a local `--base`).

- `paths` is a nonempty array. Each row has a unique `glob` and one or both of
  `min_tier` (`T0`–`T3`) and `require` (a list of lenses). Every changed path
  must match at least one row with a `min_tier`. For a catch-all or tier-only policy,
  add `{"glob":"**","min_tier":"T0"}`. Overlapping rows take the highest floor and
  combine their lens requirements.
- Optional `tiers` maps individual tier tokens to lists of lenses. Only the effective
  tier's list applies. Lists are nonempty and contain distinct lowercase names bound
  to typed numeric accounts in `review-lenses` and eligible reviewers in `agents.md`.
  Unused rules are validated too. Duplicate JSON members and unknown fields are refused.
- Globs match the entire repository-relative path, case-sensitively and without Unicode
  normalization. `*` and `?` match zero or more characters and one character respectively
  within a component; a whole `**` spans zero or more components (`**/*.md` includes
  root files; `src/**` includes a leaf named `src`). Leading dots and spaces are literal.
  Patterns must be printable with no empty, `.` or `..` component, leading `!`, brackets,
  backslashes, consecutive `**` components, or `**` embedded in a component. There is
  no negation, character class, brace expansion or basename search. Use JSON `\u003c`
  or `\u003e` to avoid literal Markdown comment markers in a value.

The effective tier is the maximum of the declaration, applicable record and built-in floors,
and matching path floors. A new path floor raises the approval minimum without requiring
a record edit. The existing refusal for lowering a legacy floor and the structural T0
docs-only check still apply. T0 can require a lens even with no base approval minimum.
At T3 with a lens mapping, `design` is required as before.

GitHub satisfies explicitly configured lenses only with independent mapped publisher
reviews given on H, after push-activity correction and submission replay. An owner
or the PR author cannot satisfy a lens. One account may cover several lenses. The
lowest numeric eligible account is reported for each lens. Publisher diff-carry
and closing-parent carry still count for ordinary approvals and a solely built-in
`design` requirement. Recheck the closing SHA for new requirements and obtain fresh
explicit lens approvals there. Owner carry and [App check bindings](#path-conditional-check-runs)
are separate. Missing or invalid issuer policy is reported by configuration key,
including seeded placeholders; the gate does not report missing reviews when it could
not load evidence.

With the key present, `--json` adds `review_path_policy`:

| Field | Meaning |
|---|---|
| `status` | `evaluated`, `invalid`, or `unavailable`; an evaluated result can still fail issuer, review or structural checks. |
| `declared_tier`, `effective_tier` | The record's declaration and calculated tier, or `null` when unknown. Top-level `tier` uses the effective tier when known. |
| `floor` | Highest floor independent of the declaration, with its winning `sources` (`path` with glob and path, or `record`, `l0`, `layer` for the opt-in L1 floor, or `decision` for refused delivery, each with detail); `null` when unknown. |
| `required_lenses` | Each lens, all its `path`, `tier` or `builtin-tier` reasons, its state (`satisfied`, `missing` or `not-checked`), and its approval or `null`. Approval records give `reviewer`, `review`, `given_on` and `kind`. |
| `issuer_policy` | `configured`, `missing`, `invalid`, `not-checked` or `not-applicable`, and affected keys with their states. |
| `errors`, `warnings` | Named configuration or range errors and local advisories. Git paths with undecodable bytes include `path_bytes_hex` and an escaped display `path`. |

A would-pass GitHub preview exits 3 with obligations `not-checked`. In `host: none`,
valid structure still exits 0: a lifted floor and required lenses are advisory, with
their reasons and the existing unverified-minimum warning for effective T1–T3. Policy
errors still exit 1 in both modes. Upgrade the gate and any registered launcher before
enabling the key; have the owner review activation under the previous policy.

### Closing-commit approval

A publisher or lens reviewer's latest submitted `APPROVED` review can count from the parent
of the current PR head. The head must have exactly one parent, and the diff from that parent
must only delete `specs/changes/<id>.md` and add `.prdkit/history/log/<id>.md` for the selected
change, both as plain non-executable files. The gate must validate the closed record and log.
The head ref's push activity must show the parent as the tip when the review was submitted;
when it shows another tip or cannot tell, fresh approval is needed. A later comment,
dismissal or change request by the same reviewer on any commit defeats the carried approval.
Required checks still run on the closing SHA.

This works under both publisher policies. `diff-carry` still compares the reviewed PR diff
against the actual head's PR diff; approval carried to the parent by `diff-carry` does not
become approval given on the parent. Qualifying close approvals appear in `reviews` (and cover
their mapped `areas`), using the existing output shape. `reviews_carried` is diff-carry evidence.

### Path-conditional check runs

Every tier enforces a [version 2 `review-checks.json`](review-packages.md#path-to-check-map)
if present in the same trusted policy commit as `config.md`. The commit pins the map's
blob; edits in the candidate PR cannot change this decision. The legacy plain map is
for evidence only. Without a trusted map the gate makes no check-run requests.

The gate matches paths in the net diff from the trusted target's merge base to the exact
head, including deletions and both sides of renames. A copy counts only its destination:
Git records no copy source, so an unchanged source path never requires a check. A name
required by a changed path is ambiguous if its bound App publishes matching runs in more
than one check suite at the exact head. In one suite, GitHub Actions retries count once
only if every matching check run maps to a job in a distinct attempt of the same workflow
run. The highest attempt counts; its check run must be `COMPLETED` with conclusion `SUCCESS`.
Same-named jobs in one attempt and duplicates without verified retry evidence are ambiguous.
When no changed path requires the name, the latest run from its bound App still has to
succeed if it exists, even if there are matching runs in other suites.
An older head's run, or a status or check from another publisher, cannot satisfy a binding.
Unreadable policy or diffs and incomplete or inconsistent host pages fail the gate.

For GitHub Actions, the App ID filters out other Apps and commit statuses; it does not identify
the workflow. Any workflow, including one the PR adds or edits, can publish the bound name.
Use job names unique within and across workflows, and protect workflow files with code owners
or a ruleset.

With `--json`, version 2 adds `path_checks`: each row lists `name`, `app` (numeric App ID),
`state` and the `paths` that required the check. Failure states include `not started`,
`not finished`, `wrong publisher`, `ambiguous binding` and `failed`; they also appear in
`problems`. For an ambiguous binding, the diagnostic gives the number of matching runs and
check suites. A local preview reports mapped checks as `not checked`.

Any trusted map must be a readable, regular Git blob. With the installed `review_checks.py`
evaluator and Python 3.11+ (standard library only), the gate validates JSON and schema for
both formats. If either is unavailable, the gate ignores maps it recognizes by shape as
legacy evidence, without validating them. It refuses version 2 and any input the fallback
cannot recognize as legacy.

Before enabling version 2, upgrade the kit on the trusted policy branch. If you use the trusted
all-PR launcher, upgrade its registered copy too. Its read-scoped token needs access to checks
and to Actions jobs to verify retries (`checks: read` and `actions: read` for a GitHub Actions token).

#### Generated input sets

The gate never runs repository code: it reads the committed map and evaluates it with the
kit's own code. A generator script would run on files the PR author controls, and build
tooling it calls can execute code from those files. If a check's inputs come from a generator
(a dependency graph, a build manifest), use one of these patterns instead:

- **Commit the generated map.** Run the generator on the trusted policy branch and commit its
  output as `review-checks.json`. A PR cannot change the map the gate reads, so regenerate it on
  that branch whenever the inputs change.
- **Let CI decide.** Run a job on every PR that works out whether the check applies and always
  publishes a check run with a fixed name, succeeding when nothing applies. Make that fixed
  name a required check in branch protection, or bind the name to its numeric App ID in the
  map and list it for the paths that can change the generator's answer. With the map, a
  missing run does not block the gate if no changed path maps to it. Protect the workflow and
  generator as you would other required CI code.

### Per-PR owner approval

Any new commit, including the closing commit, voids an exact-head owner approval or an
exception bound to that head. Since 3.3.4, an owner who wants their T3 approval to survive
closing can use per-PR carry: opt in on this PR under `owner-approval: exact-head-opt-in`,
or use the trusted `owner-approval: per-pr` policy. A head-bound exception still needs a
fresh decision for the new head; carry applies to the approval.

The gate reads `owner-approval` from `.prdkit/memory/config.md` on the trusted default
branch, never from the PR. Changing it requires owner review.

| Mode | T3 owner approval |
| --- | --- |
| `exact-head` (also when unset) | Approve the current head. Markers have no effect. |
| `exact-head-opt-in` | Approve the current head unless that owner has opted in to carry their own approval on this PR. |
| `per-pr` | Allow carry on every PR without a marker. Use only for pre-production stages; set it back to `exact-head` before production. |

To opt in under `exact-head-opt-in`, a configured `review-owner` posts `owner-approval: carry`
on its own line in a PR conversation comment and leaves it unedited. The gate matches raw lines
exactly after removing trailing spaces and a trailing carriage return. It uses the account GitHub
reports, not any name in the text. Review bodies, PR descriptions, commit messages, change
records and other accounts cannot opt an owner in.

An edited or deleted comment no longer counts; post a new one to opt in again. GitHub must
report valid and equal creation and update timestamps and no edit for the comment to count.
For each owner, the latest eligible comment must be newer than that owner's latest
`CHANGES_REQUESTED` or `DISMISSED` review, using the review's submission time. On a timestamp
tie, carry is off. No comment can revoke carry. A marker is not an approval. If comment pages
are incomplete or do not match the checked PR, the gate requires exact-head approval.

When carry is allowed for an owner, that owner's latest `APPROVED`, `CHANGES_REQUESTED` or
`DISMISSED` review decides; comments and pending reviews are not approval decisions. Approval
carries only on the same PR and only from a commit that is still an ancestor of the current
head. An objection from that owner voids approval until a later qualifying approval.
Publisher and lens approvals follow their own carry rules above. Agent reviews still need the exact head.

The gate needs a single readable merge base between the trusted `--base` and the PR head
(the change start, not the target branch's current tip). For each net change since approval
to a [trust or policy path](base-merges.md#governance-paths), the head's tree entry
must match that merge base: same mode and Git
object ID, or absent in both. For owner carry, the change's own `.prdkit/history/log/<id>.md`
is exempt from this policy-surface comparison: the gate checks the entry as closing
bookkeeping. Paths Git quotes in the raw diff, an unreadable diff, and an
unreadable tree entry also stop carry. If the approved PR and the base edit the same path
and the merged result differs from the base, the owner must approve the exact head again,
even if the merge was clean. For a path that stops carry, the gate reports the oldest
commit since approval that touches a failing path (`owner_approval_policy_change: {commit, path}`
in JSON). An exact-head owner approval is unaffected.

If the gate uses a carried approval, it names the approved commit and lists up to 20
commits since then, with a `+N more` line if needed. JSON includes the qualifying owner in `reviews`
and adds `owner_approval` with `mode`, `reviewer`, `review`, `commit`, `commits_since`
and `more` (the number omitted). In `exact-head-opt-in` mode, `owner_approval.opt_in`
identifies the unedited comment: `kind` (`comment`), `id` (string), `url`,
`author` (numeric account ID) and `at` (creation timestamp).
If carry survives a policy change that matches the merge base, `owner_approval.base`
contains that commit SHA; the field is omitted when
no policy path changed. If the gate cannot verify ancestry for an otherwise deciding approval,
it reports the rejected SHA in `owner_approval_not_ancestors`.

### Trusted all-PR execution — `check-pr-review.sh`

The launcher binds host inputs and transports the native evaluation for each bound PR; it does not review
or grant permission to merge. An ordinary candidate-controlled workflow or same-name successful
check is not enforcement. The consumer must register an authenticated required workflow with an
immutable repository/path/source identity, protect it without bypass, and verify registration and
source-spoof rejection on the actual host. An environment assertion, event file, arbitrary SHA or
this documentation cannot establish that registration. Without it enforcement is **BLOCKED**.

#### Direct required-workflow recipe

The [recipe](../examples/prdkit-review.yml) is
for GitHub.com PRs and, with the same registration, merge groups. It lives outside the installer because the workflow belongs in
the owner's protected workflow source, alongside a reviewed copy of the launcher. Keep
builds and baseline CI in their own workflows.

1. From a reviewed Product-Kit checkout run
   `python3 scripts/review_workflow.py --render --merge-mode direct` for PRs alone.
   Use `queue` (default) for PRs and groups. Save the output at
   `.github/workflows/prdkit-review.yml` in the workflow source repository.
   Copy `scripts/check-pr-review.sh` and `scripts/review_producers.py` into its
   `scripts/`. **Queue only:** also copy `merge_queue.py` and `review_merge_equivalence.py`.
2. In the generated YAML, set `WORKFLOW_SOURCE` to the public GitHub workflow repository,
   `REVIEW_REPOSITORY` to the repository whose PRs it gates, and `POLICY_BRANCH` to that
   repository's protected default branch. Set `LAUNCHER_BLOB` to the reviewed launcher's
   full Git blob ID (`git rev-parse HEAD:scripts/check-pr-review.sh` in the reviewed kit checkout).
3. Review the resulting source commit. The owner registers its repository ID, workflow
   path and full commit SHA as the required workflow. Verify the registration and the
   actual protected PR lanes, including forks and drafts, before relying on it. For v2
   checks on direct PRs, verify that GitHub reports the producer attempt's PR association.

The direct recipe accepts only `pull_request`. Queue mode also accepts
`merge_group: checks_requested` and loads both group helpers on that event.
Any other event is a `HOLD`.

**Switching to direct:** if your gate verifies committed installations,
first land the queue-capable upgrade and establish its trusted checker.
Older checkers require the queue worker. Then [pause landing and drain the queue](github-setup.md).
Commit `- merge-mode: direct` under `## Configuration` in `.prdkit/memory/config.md`.
Preview with `bash .product-kit/scripts/init.sh --check`, then run
`bash .product-kit/scripts/init.sh --upgrade` from a clean checkout. It retires
the managed `merge_queue.py`; inspect any retained local edits. Refresh adoption
pins. Remove group-only copies from the workflow source, render as above and
**re-pin the reviewed workflow commit** before relying on the upgraded gate.
Verify direct protection and the current PR head before resuming. To restore
queue support, repeat with `queue` and both group helpers before enabling groups.
Installation never changes GitHub rules.

The job starts the embedded Python constructor directly with the hosted runner's system
Python (3.11+). It fetches the workflow commit into a private, checkout-free object store
over anonymous HTTPS. It requires the host's workflow source path and exact SHA to agree
and checks the launcher blob against the reviewed pin. An unavailable source, a mutable
source reference, or a mismatch is a failed job (`HOLD`). If the host never dispatches a
required run or the run awaits approval, the missing verdict holds the PR. This recipe
uses only the ephemeral PR token. Workflow-level permissions are empty; the review job
grants these read scopes:

| Scope | Used for |
| --- | --- |
| `contents: read` | Fetching the reviewed repository's bound commits and reading the head ref's push activity where the token has access. |
| `pull-requests: read` | Reading PR identity, state, and submitted reviews. |
| `checks: read` | Enumerating suites and check runs for version 2 path checks and producer proof. |
| `actions: read` | Reading workflow runs, their current attempts and jobs for verification. |

The recipe includes the path-check scopes so enabling a version 2 check map on the
protected policy branch does not require rendering and registering a new workflow.
Linked specs that require a separate read credential remain subject to
[the linked-spec contract](#linked-spec-gates).

The integration contract for trusted launchers follows. Omit `merge_group` in direct mode.

```text
host-registered immutable required workflow W
  pull_request: opened, synchronize, reopened
  merge_group: checks_requested
  every applicable PR, forks and drafts included; no path/numbered-branch skips
  fresh GitHub-hosted ubuntu-24.04 job; finite job timeout (at least 11 minutes)
  permissions: {} by default; the recipe's review job has the read scopes above
  trusted pre-shell constructor -> absolute trusted /bin/bash --noprofile --norc
    W's validated regular-blob launcher:
    check-pr-review.sh --repository <fixed-owner/name> --event <private-host-event-path> --policy-ref <protected branch>
```

**3.1 workflow migration:** Make a one-time edit to the registered required workflow to pass
`--policy-ref` with the literal name of the protected default branch (for example, `main`,
not `refs/heads/main`). Pin that value in W itself; do not derive it from the event, PR target,
or live default setting. Roll the updated W source and launcher out together and verify that
the registry requires the updated workflow before resuming merges. A branch rename or a
deliberate change of policy branch requires a reviewed workflow update, not a fallback.

[GitHub ruleset workflows][events] support only `pull_request`, `pull_request_target` and
`merge_group`, using their default activity types. This integration uses `pull_request` and
optionally [`merge_group`](#github-merge-queue).
A **required workflow** identifies W; a **required status check** is a different
[ruleset rule][rules]. An ordinary Actions run on `pull_request_review` is not a new
attempt of W. The launcher can consume review events in other trusted integrations;
that capability does not make GitHub dispatch them to W.

#### Refresh the required verdict

1. After **any submitted, edited or dismissed review**, the reviewer alerts the
   merge owner and requests a **full rerun** of W. If they lack repository write
   access, the owner does it. Use the PR's required workflow details to select
   the **latest run of W for this PR, target and current head H**. Check W's trusted
   source and its recorded event `pull_request.number`, `pull_request.head.sha`
   and `pull_request.base.ref` against the live PR. Do not select a run by job name or branch alone.
2. With the operator's existing access, use **Re-run all jobs** on that run or
   `gh run rerun RUN_ID --repo OWNER/REPO` ([GitHub instructions][rerun]).
   A rerun uses the original event SHA/ref and original actor's privileges. W
   rechecks the event bindings and fetches the **live** reviews. This works for a
   previously green run too; do not use `--failed`, start a separate workflow or
   give a write credential to the launcher. Serialize attempts. If a review changes
   during a run, discard its result and rerun once the change is visible.
3. Immediately before each merge the owner repeats the full rerun, waits for its
   new attempt, and verifies the protected PR consumes **that attempt** with a
   host pass on the still-current H and target. If the head/target changed, the
   event no longer binds, the run cannot be rerun, or the ruleset still accepts an
   earlier green result, **hold the merge**. Never waive a failed or missing run.

The [review playbook](../workflows/review.md#github-required-workflow-refresh-and-land)
lists the paths for the optional [`pull_request_review` signal](../examples/prdkit-review-signal.yml)
and [trusted `workflow_run` pilot](../examples/prdkit-review-refresh.yml).
The signal has no write access. The worker runs from the protected default branch, binds the
signal to one same-repository PR/head/target, then matches the active immutable review
registration to the executed workflow file and latest attempt. GitHub may update a
run's PR association, even when a new PR reuses the same branch and head SHA. The
worker requires the signal and review run to have been created after the live PR.
An attempt's later start time cannot qualify an older run. If timestamps are
missing, disagree, or leave the order unclear, use the manual review procedure.
This check establishes chronology only. The worker also checks the run's own head SHA and requires
the current PR binding and a complete, empty base-ref-change timeline. A retarget or
unavailable history requires manual review; an advance of the same target branch
does not. If the protected tip moves during a read, the worker can update its local
view of that one ref and re-read the policy using the initial checkout's code.
It reads no signal artifacts and does not rerun application CI.

On the protected pilot, compare both runs to their original events with the worker's
token and check that GitHub exposes retarget history. Duplicate coverage requires the
kit recipe's one `review` job to succeed in the newer attempt, after the signal.
Verify that the PR consumes the refreshed attempt. An unavailable or failed attempt
is a hold.
If a review arrives during an older attempt, wait for that attempt to stop and
refresh manually. Coordinate manual reruns with the worker: GitHub's rerun endpoint
identifies the run, and the worker's attempt check is a read. A lost signal still
requires the pre-merge refresh above.

**Threat model: a pass is a snapshot.** Dismissal after the last live review read
(even before the job finishes) can leave a stale green check until a rerun.
Owner-coordinated merges narrow that window; they do not make review and merge
atomic. Do not use unattended auto-merge with this procedure. Consumers requiring
protection against a concurrent dismissal need a separately verified merge-time control. Prove the
rerun behavior on a protected pilot PR: dismiss its approval and verify that the rerun blocks
the same head, then approve it again and verify that a fresh run passes.

**Threat model: the default-branch setting cannot select policy.** Changing it cannot redirect
the launcher to a different branch's policy or checker. W must name a protected branch with
no bypass: anyone able to change its tip can change the policy and checker used for future
runs. The pin fixes the branch identity, not its commit across runs.

[events]: https://docs.github.com/en/enterprise-cloud@latest/repositories/configuring-branches-and-merges-in-your-repository/managing-rulesets/troubleshooting-rules#supported-ruleset-workflow-events
[rules]: https://docs.github.com/en/enterprise-cloud@latest/repositories/configuring-branches-and-merges-in-your-repository/managing-rulesets/available-rules-for-rulesets
[rerun]: https://docs.github.com/en/actions/how-tos/manage-workflow-runs/re-run-workflows-and-jobs
[queue]: https://docs.github.com/en/repositories/configuring-branches-and-merges-in-your-repository/configuring-pull-request-merges/managing-a-merge-queue

#### Launcher contract

**Before any shell starts**, W's trusted parent must construct an allowlisted environment with a
fixed fresh-host tool PATH, C locale, private HOME/GH_CONFIG_DIR/XDG_CONFIG_HOME/TMPDIR and umask
077. Preserve only authenticated host invocation values (including GITHUB_EVENT_NAME,
GITHUB_REPOSITORY, GITHUB_REPOSITORY_ID), the read-scoped GH_TOKEN, the separate
PRDKIT_CROSS_REPO_READ_TOKEN for an opted-in spec topology, and necessary trusted platform values.
Retain W's immutable source, workflow/run/event identity and event in trusted run evidence.
Never infer W's authenticity from these environment variables. Validate launcher bytes as a
contained regular Git blob (100644 or 100755) from W; no symlink/gitlink or candidate copy.

Exclude BASH_ENV, ENV, SHELLOPTS, BASHOPTS, exported BASH_FUNC_* functions, loader/language injection,
caller proxies, credential helpers and **all** inherited GIT_* variables. Unsetting them in an
already-started poisoned shell is too late. The launcher's later defensive sanitization is not
this constructor. Install gh, jq, Git, and core tools in trusted host tool
locations, not the workspace, caller bin directory, user configuration or gh extensions. Deliver
the credential only ephemerally; never a publisher write token, persisted login or credential-bearing
URL.

No candidate checkout/build/artifact execution, self-hosted runner, mutable W source or
`pull_request_target`. Any bootstrap action must be pinned to its reviewed full commit SHA with a
version comment. Target edits require a new evaluation. The consumer retains stronger content
policy, deployment evidence and no-bypass controls; this entrypoint does not authorize wrapper,
test or ruleset removal.

The launcher checks the event/live repository IDs, PR number, open state, fork/head repository,
branch and exact commit H. It separately resolves current target T from the bound PR's target
branch and policy commit P from `refs/heads/<policy-ref>`, fetches their complete histories into
new fetch-only objects, checks exact tips, and rechecks live bindings before accepting a result.
The live default branch is read twice, before native evaluation and in the final binding recheck.
Each read is a snapshot: a value different from `--policy-ref` on either read refuses
(`policy-ref-mismatch`), which does not prove the setting never changed in between. The live
default never supplies the ref to resolve, so a change neither read observes cannot redirect the
policy or checker.
A live repository identity mismatch (`repository`) or a fetched policy tip different from P
(`policy-commit-mismatch`) also refuses in the binding stage. Event base SHA remains evidence,
not current T. Candidate clone URLs, local Git state, hooks, config, replacements, alternates and
credentials are never copied. Fetch is restricted to the bound github.com HTTPS repository;
no tags, filters, submodules, shallow history or implicit object acquisition.

#### Linked spec gates

Upgrade the registered launcher and verify it on a protected pilot before enabling
`spec-root`. The gate selects topology from the installed manifest committed at the trusted
local policy tip. It keeps this repository's PR and review authority, even when the spec
root is in another repository. Protect participating default branches and who can change
their default branch settings. The remote default setting selects the root snapshot.

Supply a short-lived `PRDKIT_CROSS_REPO_READ_TOKEN` with repository metadata and Contents
read on the root and any consulted parent repository. The GitHub adapter maps it to
`GH_TOKEN` only for these reads, using private configuration. Keep the receiving PR's
existing credential separate. The trusted workflow must be able to supply read access in
the required context; a secrets-restricted fork without it fails the gate. Do not make
fork runs privileged or relax workflow registration to supply it.

The opted-in gate requires Python 3.11+. It checks scope against immutable spec bytes
and rechecks consulted repository identities, default refs and tips before a pass.
Use a fresh required-workflow run before merge. A standalone preview with a read credential
can inspect remote canon; it still cannot grant host approval. Text names the root
repository, ref, commit and owned scope; opted-in JSON reports `multi_repo` evidence.

An external carrier is selected only by one unindented `Change:` line in the receiving PR's
live description. Use `Change: org/repo:N` for a numbered change, or the full ID for a
coded change, for example `Change: org/repo:export-csv-k4m`. Other lines starting `Change:`
refuse. Run the gate with `--pr <receiving PR URL> <locator>` using the same locator after
`Change: ` (host `github`, `review-path-policy` active). The record
must be the single `specs/changes/` record with that number or exact ID at the source repository's
pinned default branch, `specified`, `**Delivery**: cross-repo`, with open tasks naming this PR
on parts allocated here. Its tier and lenses add to local obligations; this repository's path,
L0 and layer floors still apply (with `review-layer-floors: on`, an L1 edit raises T3 and an L2
edit below T3 refuses as `link-required`, since a carrier cannot link a decision). Source PR
reviews and checks grant nothing. The PR then may not add or edit local records or history, and the
description is reread before a pass. `multi_repo.carrier` reports the source commit, record
and receiving tasks. A merge queue member with a `Change:` line refuses as
`select external-carrier`; a local record with one refuses as `select competing-carrier`.

A distributed record closes by riding along with the next PR for another change in its own
repository (`close-change.sh --ride-along --pr <url> <record-id> "<log text>"` on that PR's
branch). The gate accepts the close only when one single-parent commit deletes the record,
unchanged from the trusted default copy, and adds its one-line `.prdkit/history/log/<id>.md`,
the PR also has its own change, and every PR the record's tasks name is merged or closed
unmerged with an unedited `Drops: org/repo:N T003` comment by a numeric `review-owner` of the
record's repository. Each PR state and drop comment is read again before a pass. The closed
record's tier raises the floor and its lenses are required, and every role approves the final
head: no carry and no close parent. A branch or PR named after the record cannot close it.
`multi_repo.closes` reports each close's commit, tier, lenses and PR evidence. A merge queue
member with a ride-along close refuses as `native ride-along-close`; merge it outside the queue.

The exact native gate/helper closure is extracted as regular blobs from P's installed
`.prdkit/scripts/bash/`, not from H or the old merge base: `check-review.sh`, `common.sh`,
`spec-lib.sh`, its required `spec-navigation-lib.sh`, the `review-policy-lib.sh` and
`github-reviews-lib.sh` helpers, the path-check evaluator `review_checks.py` and the
publisher carry modules `review_merge.py` and `review_merge_equivalence.py`.
Every extracted entry must be a contained regular Git blob (mode 100644 or 100755).
Missing required helpers, symlinks and gitlinks refuse before sourcing. Older installations
can omit the evaluator or carry modules. A gate that needs the evaluator for a version 2
map then refuses. Missing carry modules deny carry in the new gate; exact-head reviews
can still count.
The navigation parser is required even for the launcher's early policy-ref parsing; it is not
loaded from adjacent candidate or workspace files. Native `spec_trusted_refs` at P must
approve the actual target's origin ref; a non-origin/unresolved mapping cannot alias another SHA
into trust. Unique merge base S stays distinct from T and P. A branch named exactly a change ID
selects that ID when its record is at H or S or S..H adds it, so closing it on the branch keeps
it selected. Without such a record the name grants nothing, as for any other branch name.
Otherwise, a single ID introduced by the union of net additions
and **complete** S..H history (side branches and merge-created additions included), minus IDs
present at S, is selected. If neither rule selects an ID, the net diff must modify exactly one
existing open change record, and that record must have `**Step**: specified` at S. Deletions,
renames and mode-only changes do not count as modifications. Git 2.31+ combined-diff
capability is required.
The launcher refuses if the history is incomplete, the merge base is not unique, or no rule
selects an ID. The native gate owns record recovery, closure, tier and native review evaluation.

The launcher checks a 600-second overall budget, with up to 120 seconds per acquisition,
selection or extraction and 180 seconds for the native gate before cleanup. FIFO readers cap
stdout and stderr at 4 MiB each; native output at the ceiling refuses with `capture-limit`, never
truncated success. Selector history streams are separately capped. These limits do **not** cap
Git objects or native working files.

The launcher queues catchable cancellation, including during startup and cleanup. Only a group’s
own guard leader may signal it; the launcher sends private FIFO requests, never signals to a
remembered process-group ID. If required, the guard sends TERM, allows five seconds, and sends
KILL at most once, ending the guard itself. After release or KILL, the launcher only observes.
It polls the process table without calling `wait` on a leader, and treats ambiguous states
(including Linux `Zl`) as live. It allows readers a separate five-second drain window.
If the launcher confirms that a guard PID is absent (`ESRCH`) and no ready marker exists, it
stops waiting for the operation and refuses with `guard-startup`. If an unreaped zombie or a
reused PID prevents confirming absence, the normal deadline still applies. A failed capture
status write refuses with `capture-failed`. Neither refusal returns a native result or exit
code; startup details stay in private diagnostics while scratch exists.
Before deleting scratch, it checks that the kernel reports every recorded group absent,
since a process-table scan can miss a fork/exit handoff. An existing group (even a reused
ID) or any other probe error prevents deletion. If shutdown or deletion cannot be verified,
it refuses with `cleanup-failed` and retains scratch. This overrides a startup or capture
error code. A startup or capture failure alone does not prevent deletion once shutdown is verified.
If KILL prevents reporting the native exit, `native_exit` is null. This checks supervised
process groups; it does not contain processes that leave them. Uncatchable runner termination
can leave no complete result and is not PASS. stdout is one buffered JSON object,
newline-terminated:

```json
{"launcher":"complete","error":null,"native_exit":0,"native":{}}
```

`native` is the **entire** native object, including unknown fields/diagnostics, not the empty
illustration above. Current native diagnostics include `policy_ref` (the local
`refs/remotes/origin/<policy-ref>` mapped from W's pin) alongside `policy_at`. `complete` means
transport completed, not approval: native failures and preview exit 3 remain nonzero.
A transport refusal uses `launcher:"refused"`,
`error:{"stage":"binding","code":"context-moved"}` (for example), actual `native_exit` or null, and
any valid captured native object or null. Error classes/phases on stderr are sanitized; raw
host/tool stderr stays private to the invocation, never printed as workflow commands.

Only native exit 0, host pass, empty problems and matching change/PR/H/T/P/canonical target plus
the qualifying approvals required for that tier can exit 0. Usage exits 2; all other refusals/failures exit 1.
Missing/partial host data never falls back to offline success. Final CI certifies the actual remote H.

#### GitHub merge queue

Opt in on a protected pilot before relying on [GitHub merge queues][queue]. Upgrade the
protected policy installation and W together, updating any adoption pins through the usual
reviewed upgrade. The `queue` [recipe](#direct-required-workflow-recipe) carries both
triggers, so the one registered W serves direct and queue landing; a custom workflow needs
`pull_request` and `merge_group: {types: [checks_requested]}`.

The gate's correctness does not depend on the landing mode: the required checks and the
review workflow judge the same exact heads and policy in both, and the merge step carries
no safety of its own. Whether the queue is enabled is governed by the repository's branch rules
on GitHub: a direct-merge repository never receives `merge_group` events, so it needs nothing
extra.

For group events, the trusted pre-shell constructor also preserves the host's `GITHUB_REF`
and `GITHUB_SHA` and installs validated `merge_queue.py` and `review_merge_equivalence.py` beside the launcher
from the same immutable source. The queue path needs trusted Python 3.11+ and the current
native policy helper closure. Keep the fixed repository and protected policy ref, isolated
runner and read-only job. Verify that its credential can read the complete queue and the
exact refs; a same-name status check does not substitute for W.

A group result is reported on the synthetic commit. The launcher proves an ordered prefix of
the live queue against Git, evaluates each PR on its own exact head against the live target
and protected policy, and rechecks the binding before returning. It accepts one step per
member and an event base equal to the live target. The proof is limited to eight members and
100 live entries over two pages. Keep member-head checks on PR events and run required
integration checks on the group SHA too.

Use the `MERGE` or `SQUASH` merge method. A `MERGE` step has two parents, the previous step and
the member's queued head. A `SQUASH` step has one parent, the previous step, and must carry
exactly the tree of a clean `git merge-tree --write-tree` of that head onto it (Git 2.38 or
later); merge drivers and other attributes from the fetched trees are ignored. A group mixing
the two shapes, a conflicting or different tree, and a `REBASE` queue that writes several commits
for one member refuse `queue-group-unproven`.

An unchanged head can retain exact-head approvals when the group applies the identical net
delta. Edits to the same file or an ancestor path, or drift in protected context, refuse reuse.
Protected context includes `.prdkit`, `.product-kit`, `.github/workflows` and current path-policy
floors above T0 or explicit path lenses. Distinct regular per-ID close additions are exempt
from the intrinsic directory guard, subject to overlap, configured path rules and native close
validation. Keep shared close indexes and compaction in separate maintenance changes, and
obtain any required exact-head approvals on the final close commit. Refresh the member
against the updated target, or land the conflicting earlier member first and then refresh
and requeue. A fresh approval alone does not clear a drift refusal.

Group JSON adds `group` (null until identity is bound), with the event ref and base, group SHA,
live target and policy tips, and ordered proven members with their own `pr_head`, `step_head`
and native result/exit. The top-level `native` and `native_exit` are null. A complete run with
a native block or preview exits 1; only all passes, a successful rebind and verified cleanup
exit 0. `host: none` has no queue path.

On the protected pilot, verify real single- and multi-member payloads, ref visibility,
pagination, topology, event base and supported states. Verify that GitHub consumes the fresh
required group attempt and blocks missing, failed, cancelled or stale attempts, including
dequeue/re-enqueue, head movement, and dismissal and reapproval on the same head. Exercise
same-name workflow spoof rejection, a clean pair of per-ID closes and overlap/protected-context
refusals. Keep the existing protected merge process if these checks cannot be established.
Review and check reads remain snapshots: use the existing refresh/hold procedure where
enforceable, and verify that a rerun or requeue actually supersedes any previous success.

#### Share the group binding with CI producers

On `merge_group: checks_requested`, CI producers can use the same membership and exact-delta
proof without running the native review gate. Run `merge_queue.py` from a reviewed, immutable
Product-Kit source (or installed `.prdkit/scripts/bash/merge_queue.py` at a reviewed commit).
Use trusted Git, `gh` and Python 3.11+, the host's `GITHUB_*` job context, and a read-only
`GH_TOKEN` that can read the queue, PRs and Git objects. Keep the helper and its credential
separate from candidate code.

```bash
python3 -I -B "$helper" bind --repository "$GITHUB_REPOSITORY" --policy-ref main
python3 -I -B "$helper" materialize --repository "$GITHUB_REPOSITORY" --policy-ref main \
    --objects "$RUNNER_TEMP/queue-objects"
python3 -I -B "$helper" recheck --repository "$GITHUB_REPOSITORY" --policy-ref main
```

1. **Bind before the jobs.** `--policy-ref` names the protected default branch. Run `bind`
   in a trusted job before any producer runs. Export the step's `binding` and `binding_digest`
   as job outputs. The JSON binds the repository, target and policy tips, synthetic group
   commit, ordered member heads and steps, run ID and attempt. The SHA-256 digest covers
   the exact JSON bytes, including the run ID and attempt.
2. **Materialize in each producer before running candidate code.** Map `binding` directly
   from the trusted bind job's `needs` output to `PRDKIT_QUEUE_BINDING` and `binding_digest`
   to `PRDKIT_QUEUE_BINDING_DIGEST`. Pass the outputs unchanged as environment variables.
   The helper checks the digest and run/attempt, then proves the live binding in a temporary
   Git store. Only if it matches does the helper fetch the exact commits into the new
   destination directory, without a checkout or stored credentials. The job can check out
   binding `head` detached for an integration build. For range-based checks, each member has
   `start` and `head`; its applied range runs from the preceding member's `step` (or `target`
   for the first member) to its own `step`.
3. **Recheck after the jobs.** In a trusted job that depends on both the bind job and the
   producers, pass the same two outputs directly from the bind job. `recheck` verifies the
   digest, run/attempt and live binding again. A failure exits nonzero; success emits `attempt`
   along with the matched binding and digest. Require the producer results and recheck from
   the current attempt. Rerun the whole chain when an earlier attempt's outputs would be reused.

The trusted bind job's direct outputs in the same run and attempt are the required source
of provenance. Never take the binding or digest from an artifact, cache or input the
candidate controls. A digest checks that the JSON matches the trusted output; anyone who
can replace both can calculate a new digest. Keep candidate code out of the bind and
recheck jobs.

These are snapshots: they prove matching observed membership and commit identities at the
checks. They cannot prove that the queue stayed unchanged between observations, that a
producer used those commits or ran the intended checks, or that the group will still be
current at merge time. The required review workflow supplies the review verdict independently.

## Spec and context advisories — `doctor.sh --strict`

```
bash .prdkit/scripts/bash/doctor.sh --strict
```

Doctor always fails on malformed or duplicate IDs, malformed records, installation drift,
agent definition or tier-map findings, old history paths, malformed or overlong close rows,
spec links to history, and a change record
deleted in history without its log entry (`check-review.sh` fails the same at close).
It reports unsupported kit layouts and formats as findings. Advisories include spec files over their reading budgets,
cited IDs that are undefined or retired (in spec files and tests), a change record still
on the default branch and in the checkout with no child, committed `specified` step or
outcome checkpoint (merged without closing, including T0 and records with no verdict), trace
drift (`Code:` paths not in the repository, stale `planned:` markers, unallocated R/Q items and
parts, change records restating or citing undefined IDs), past-due hold reminders and expired waivers,
retained resolved inbox items, local machine paths in
specs and agent context, links to missing files in the spec and `.prdkit/history/archive.md`, spec files
that no chain of links from
`product.md`, `architecture.md` or the optional `design.md` reaches (1.1 layout; retired files exempt) and `observed.md`
pieces it does not link, a lifecycle stage naming no environment that
`specs/architecture/environments.md` lists, raw evidence under `specs/`, a stale worktree
registration, and
agent context files (`CLAUDE.md`, `AGENTS.md`, ...) over `context-budget-bytes` (default
16384; 0 disables) in the `## Configuration` section of `.prdkit/memory/config.md`.
`--strict` promotes advisories to failing findings, which makes it an opt-in CI gate; `--json`
reports `{result, findings, advisories, trace, strict, ...}`, where `trace` counts each trace
check by a stable code, so CI can ratchet a count down without failing on every advisory.
Doctor lists merged records held open only by an outcome checkpoint separately (under
`information` in JSON). This row is informational even with `--strict`.

`trace.record` counts individual change-record hygiene advisories, including delivered task lines,
review narrative and task-level headings. Each advisory names its file and line. The separate
`trace["record-state"]` counts State sections over 50 reading lines. Fenced and indented code and HTML
comments are excluded. Each remaining physical line from the heading through the end of the section
counts once per 100 Unicode characters, rounded up, with at least one reading line for a blank
line. The whole-record budget is independent. The record checks use Python 3 when available.

`trace["template-placeholder"]` counts literal fill-in slots left in the project files those
templates seed, including constitution and agent policy, active configuration and spec files.
It ignores installed templates, explanatory examples and owner quotes.
`trace["template-residue-skipped"]` counts skipped symlinked or unsafe paths and inputs that
would exceed the scanner's limits of 1 MiB per file or 8 MiB total. The scan only opens
regular files under the physical checkout root.
`trace["unconfirmed-default"]` counts seeded Rigor lines still marked `[prdkit:unconfirmed]`.
A fresh install passes ordinary doctor but fails `--strict` until the project fills the
seeded slots and the owner chooses `light` or `full` and removes the marker. Unmarked
Rigor values, including existing `light` values, are not diagnosed as defaults.

Text and JSON also report total reading lines over budget (`budget_excess_reading_lines`):
the sum of each reading-budget file's excess, not its whole size or the advisory count.
The total uses the same reading-line count as the advisories: validated generated
navigation is excluded, and a reader failure makes the total incomplete and fails doctor.
If doctor cannot inventory the checkout before measuring, the total is `null` in JSON
and no snapshot is produced. Status also fails on inaccessible local record directories.
Byte-based agent context budgets are separate. Compaction due is an advisory at ten closes
since the latest compaction line in either log order, including pending `.prdkit/history/log/<id>.md`
files.

Doctor also flags [specified records with no open tasks](troubleshooting.md), whether in the
checkout or on the committed default branch.
The default-branch checks need the ref and its tree and blob objects locally; they do not
need branch ancestry. Fetch full history (for example, use
`actions/checkout` with `fetch-depth: 0`) for the separate history-based "Closed without
a log entry" check.

### Checkout qualification

Use `doctor.sh --checkout-only --strict` and `status.sh --checkout-only --json` from
`.prdkit/scripts/bash/` to qualify one worktree. This skips sibling records and stale worktree
registrations. The committed integration branch and history checks still apply. Plans and
inbox escalations must resolve within the selected scope.

By default, status includes all registered worktrees. This checkout's record always wins;
for a sibling-only change, the branch with the same name wins. Doctor checks local records
and can resolve explicit references to sibling changes. A well-formed open inbox question
and its age are information, including under `--strict`. An unanswered escalation that
blocks an open task is still an advisory. Malformed items, pending processing and
missing escalations still need attention.

### Reading budget baseline

Doctor advises when the constitution exceeds 150 reading lines. Pin binding detail,
link procedures, and replace superseded rules in place. The separate byte limit for agent
context files is unaffected.

To allow existing reading overages while blocking new ones, capture the installed doctor's
output on a reviewed starting revision:

```bash
bash .prdkit/scripts/bash/doctor.sh --budget-snapshot > reading-budget.tsv
```

Check the exit status before accepting the file. The first line is `prdkit-reading-excess-v1`.
Each following line gives positive excess in reading lines, a tab, and the repository-relative
path. A header alone means no excess. Review the file and commit it. For CI, read the
baseline from the trusted target revision, then compare the proposed checkout:

```bash
set -e
baseline=$(mktemp)
trap 'rm -f "$baseline"' EXIT
git show "$base:reading-budget.tsv" > "$baseline"
bash .prdkit/scripts/bash/doctor.sh --budget-baseline "$baseline" --json
```

Each increase is a finding, including a new over-budget path. Shrinking or removing a file's
excess is informational and cannot offset another file's growth. A rename counts as a new
path. Other findings still fail; `--strict` still promotes all advisories. A missing or
malformed baseline fails. To lower allowances, capture a new snapshot separately and review
the reductions. Doctor never edits the baseline.

Use `doctor.sh --inventory --json` on both checkouts to see supporting files
separately. Compare the `Change support:` rows in `information` by path.
Each visible subdirectory of `specs/changes/` gets a total for its nested
Markdown files, counting identical file contents once per directory tree.
All copies retain their own rows. Hidden paths and symlinks are excluded.
Investigate incomplete measurements before comparing totals. These files
neither open changes nor contribute to the snapshot or strict budget checks.

### Check changed records

Run the installed checker with Python 3.11 or newer and two commits available in the local repository:

```bash
python3 -I -B -X utf8 .prdkit/scripts/bash/record_signals.py diff "$base" "$head"
```

Choose the exact commit IDs or refs to compare (for a topic branch, typically its merge base and
proposed head). `--repo DIR` selects a different repository. The check reads the committed postimages of
added, modified and type-changed `specs/changes/*.md` records. A rename is a deletion and an
addition. Unchanged records, nested files, and deletions are out of scope, so a delete-only range
passes. Staged and worktree contents do not enter the check; Git does not fetch missing objects.

The check reuses Doctor's task, review narrative, task heading and State rules. Set
`--state-limit N` in the invocation to change the default 50 reading lines (`0` disables this
budget). `--task-pointers` also flags hexadecimal commit IDs of 7–64 characters and review
references such as `#12` and `/pull/12` on checkbox or numbered task bullets in `## Tasks`. This
option is off by default. Keep the task outcome on the line and move review and delivery evidence
to its own home.

An edited legacy record can now fail for content that Doctor skips or does not recognize: a NUL
byte, a bare CR, a code fence, an HTML block opener or a multiline comment opened away from column
zero. The check treats fence markers and block-looking HTML conservatively, including after list
and quote markers and at indentation used for code. Use plain record text and put examples in
the evidence. Column-zero comments and single-line inline comments are allowed. On a column-zero
comment's closing line, only spaces or tabs may follow the first `-->`; put other text on a
separate line. LF and CRLF both preserve physical finding line numbers.

A clean check is silent and exits `0`. Findings and read failures print a reason and exit `1`;
invalid arguments exit `2`. For each range, Git reads share a 10-second deadline and the raw record
inventory is capped at 512 KiB and 128 postimages. Each record must be a regular UTF-8 blob within
128 KiB, 2,000 physical lines and 256 backtick characters. If a limit is exceeded, shorten the
record or check a smaller range. A missing commit or blob must be made available locally before
retrying.

### Change-record thresholds

The optional `record-max-age-days` and `record-max-merged-prs` settings in `.prdkit/memory/config.md`
add `record` advisories when exceeded. They apply only to open records without open children or an
outcome checkpoint, and only when the [merged PR count](commands.md#public-command-reference) is known.
