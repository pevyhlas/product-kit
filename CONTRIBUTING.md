# Contributing to Product-Kit

Product-Kit is experimental and has one maintainer. Issues and draft pull requests are welcome;
the maintainer reviews them as time allows and is the only person who merges.

The Markdown commands/workflows/templates and portable Bash helpers are the product.
Start significant changes with a product outcome and a bounded change. Keep public entry
points small, operational contracts explicit, and examples generic.

## Before you start

- **Open an issue first** for anything beyond a small fix such as a typo, a broken link or an
  obvious one-line bug. Use the bug report or proposal template, and agree on the problem and
  the smallest useful change before you build it.
- **Never report a vulnerability in an issue or pull request.** Report it privately as
  [SECURITY.md](SECURITY.md) describes.
- Everyone taking part follows the [code of conduct](CODE_OF_CONDUCT.md).
- Read the [product](specs/product.md) and [architecture](specs/architecture.md).
  For substantive changes, use the [source workflow](docs/self-hosting.md) from a
  standalone clone. Keep the spec, code and tests in the same pull request.

## Pull requests

- **Open the pull request as a draft** and link its issue. Mark it ready for review when CI
  passes and you consider it done. Only the maintainer merges, and may close a pull request that
  does not fit the kit's direction, with a reason.
- **One concern per pull request.** Don't stack unrelated work onto an open branch.
- **Check script invariants.** When changing a script with `# Invariants:` and
  `# Threat model:` headers, quote the invariants in the PR and say which ones the
  change affects. The independent review checks the change against both blocks.
  A finding outside the stated threat model is at most Low unless the reviewer
  shows a non-hostile sequence that triggers it.
  A defect that can only cause a spurious failure (never a false pass) of a maintainer CI check is at most Low.
  Follow [SECURITY.md](SECURITY.md) for private vulnerability reporting.
- Note user-visible changes under `## [Unreleased]` in [CHANGELOG.md](CHANGELOG.md). Leave
  `VERSION` alone: the maintainer decides when a change is released, and as which version
  (see Releases).
- No secrets, private paths or private project data in code, docs, examples or tests.
- [CLAUDE.md](CLAUDE.md) carries the same guidance for Claude Code. You are responsible for an
  agent-written contribution as for any other.

## Sources of truth

- `commands/`: nine public entry points, indexed in README and docs/commands.md.
- `workflows/`: agent protocol, spec and change contracts, and operational behavior.
- `templates/`: project-owned spec, change and policy scaffolds installed into consumers.
- `scripts/`: deterministic helpers and the installer mapping. `scripts/maintainer/` holds
  kit-only tooling that the installer never ships to consumers.

The [constitution](memory/constitution.md) governs contributions. Open records live in
`specs/changes/`; closing leaves a short history entry. Put one unindented `Change: 007-export`
line in the PR description, replacing the example with the full source ID for
[advisory review](docs/self-hosting.md#shadow-source-gate). Include acceptance evidence.
Local structural review and the [consumer probe](docs/self-hosting.md#run-a-probe)
are evidence for reviewers. Source CI, independent review and release decisions remain separate.

Rules the tests enforce:

- **Stay generic.** No project-, product- or stack-specific vocabulary or hard-coded build
  commands in `commands/`, `workflows/` or `templates/`; they defer to the consumer's
  constitution (`.prdkit/memory/constitution.md`).
- **Consumer paths vs. repo paths.** Command files and workflows reference installed paths
  (`.prdkit/scripts/bash/…`, `.prdkit/templates/…`, `.prdkit/workflows/…`).
  `scripts/install-lib.sh` shares the mapping between `scripts/init.sh` and pinned-source
  verification; keep it in sync when you add a file.
- **Adding or renaming a command** touches `commands/`, `docs/commands.md`, the README command
  table, the `EXPECTED` list in `tests/test_generalization.sh` and `CHANGELOG.md`.

Update affected installation mappings, catalog/wiring tests, examples, and changelog together.
Prefer behavioral assertions over tests that merely require a sentence to appear in a prompt.
Preserve license and upstream attribution.

## Validation

**Verifier threat model.** Git and `gh` are trusted producers: a successful command's
output is taken as complete. Check its exit status before consuming the result, including
in pipelines; a failed lookup is not evidence of absence. A verifier must not pass on
missing or unreadable required input, malformed records, or truncated, unterminated or
CRLF on-disk verification text. Sparse and partial checkouts are in scope: read committed
evidence from the tree when required, and report unavailable objects rather than assuming
they are absent. There is no need to reconstruct successful Git or `gh` inventories.

```bash
bash tests/run.sh
git diff --check 4b825dc642cb6eb9a060e54bf8d69288fbee4904 HEAD
find scripts tests -name '*.sh' -print0 | xargs -0 shellcheck --exclude=SC1091
```

The suite needs Bash, Git, standard utilities, jq 1.6+, and Python 3.11+ (standard library only).
Online review gating requires gh and jq; local gate previews remain jq-free. CI lints with ShellCheck
0.11.0, so use that version locally. Helpers that run on
macOS stay portable to its `/bin/bash` 3.2 and BSD userland. Run relevant real-agent scenarios
locally for behavioral changes, recording driver/version and limitations. Mock-driver success
only establishes evaluation plumbing. See [test docs](tests/README.md).

**CI and the merge rule.** `CI` ([`ci.yml`](.github/workflows/ci.yml)) runs for every pull
request and push to main. Two GitHub-hosted Ubuntu 24.04 jobs split the complete shell suite.
A parallel checks job runs ShellCheck, the whitespace and jq checks, and reruns adoption gate,
doctor, lifecycle and spec navigation with checksum-pinned legacy mawk (1.3.4 20200120), which
lacks regex intervals.
`CI (macOS)` ([`ci-macos.yml`](.github/workflows/ci-macos.yml)) runs the
[portability plan](tests/native-pr-depth.txt) in two macOS jobs with Bash 3.2 and BSD
userland on pull requests. Weekly and manual runs use the
[full native plan](tests/native-suites.txt) in four jobs; pushes start no native run.
A small Linux `classify` job skips the native shards when every changed path is a Markdown file
(`*.md`, regular non-executable files, at most 500 entries) and none is under `.github/`; `portable helpers (macOS)` then reports success because
the classifier said docs-only, never because shards were merely skipped or cancelled. Any
other change, a classifier failure or an unreadable diff runs both PR shards. The shard planner
uses [recorded suite timings](tests/suite-weights.txt) to balance the longest-first queue across
`--jobs` worker slots per shard. Untimed suites still get a default weight. Each shard runs its
queue with up to that many suites at once (suites use private temporary directories). Refresh
the weights from the per-suite wall-time table in the log or job summary.
Locally, `bash tests/run.sh` still runs everything, one suite at a time.
Use `bash tests/run.sh --jobs 4 --shard 1/2 --list` to preview a Linux CI shard,
or use `--jobs 3` with `--native-pr --shard 1/2` or `--native --shard 1/4` for macOS.
Use the same worker count for every shard and for both listing and running its plan.
When macOS runner slots are busy, shards start in waves, so total workflow time can exceed the
longest shard's run time.

Pushing a new commit supersedes earlier runs in the PR's main Linux concurrency
group. Retargets and edits with unknown changes use that same group.
Title and description edits run **full Linux validation** in a separate group:
they can cancel earlier edits but leave the original validation running.
A push can leave an older edit run active. Only results for the current
revision can satisfy branch protection.
Other PRs, pushes to main and manual runs remain independent.

GitHub [evaluates the latest suite for each workflow](https://docs.github.com/en/pull-requests/how-tos/merge-and-close-pull-requests/troubleshooting-required-status-checks#check-runs-created-with-github_token-stay-expected).
Even on the same commit, a later suite without `test` can leave the required
check waiting. Use comments for routine updates to avoid another Linux run.
Check the newest run on the current revision before merging.

The required checks, `test` and `portable helpers (macOS)`, pass only when their expected
shards (and the Linux checks job) all succeed; the one exception is the Markdown-only skip
described above, which `portable helpers (macOS)` accepts only on the classifier's explicit
docs-only result. Both must pass before a merge. Only `CI`
decides releases: `CI (macOS)` neither triggers nor gates one. Pull-request runs get a
read-only token and no secrets, and a run from an outside contributor waits for the
maintainer's approval.

The Linux-only **Fails before the fix** job runs in
[Regression replay](.github/workflows/replay.yml) on pull requests. A title
edit supersedes the previous replay. A description-only edit leaves replay
alone. Check the replay result separately before merging.
It runs each added or changed `tests/test_*.sh` suite at the exact PR head and at the
merge base with the PR head's entire `tests/` directory. Everything outside `tests/`,
including scripts, templates, workflows and commands, stays at the merge base for the
base run. The job summary shows both results and includes failure output; a missing
base dependency can make the suite fail. **Isolation invariant:** base and head run on
separate GitHub-hosted runners, so no process or local service from one snapshot can
serve the other. Each snapshot job has a 40-minute limit. Its log shows each suite’s
start, elapsed seconds and exit status in plan order. A third job compares both
one-day result artifacts against the planned suites. A missing job, timeout, or
incomplete result fails the check as `INCONCLUSIVE`, even for advisory titles.
With no changed suites, neither snapshot runs and the final check succeeds.
Titles such as `fix:`, `fix(scope):`, `fix!:` and `fix(scope)!:` need at least one suite that
fails on base and passes on head.
For other titles the comparison is advisory. The new job does not change branch protection
or gate releases. To replay locally, use two separate checkouts. For suites that start
services, put the checkouts on separate machines or VMs to reproduce CI isolation.
Given `base` (the merge base) and `head` (the PR SHA), prepare a common plan:

```bash
git diff --no-renames --name-only -z --diff-filter=AMT "$base" "$head" \
  -- ':(top,glob)tests/test_*.sh' > suites.z
```

In the base checkout restore the head's tests with
`git restore --source="$head" --staged --worktree -- tests/`. Leave the exact head
checkout intact. In each checkout, run the **head version** of the driver with
`bash /path/to/fails-on-base.sh run /path/to/suites.z /path/to/result.json`.
Bring both results and the plan together and run
`bash /path/to/fails-on-base.sh compare suites.z base.json head.json 'fix: title'`.

## License

Product-Kit is released under the [MIT License](LICENSE). By contributing, you agree that your
contribution is licensed under the same license (inbound = outbound). Keep LICENSE the plain MIT
text, and the upstream Spec Kit notice in [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md) intact.

## Releases

Versions stay on 3.x.y. A release with a breaking change bumps the minor number (3.1.0) and
records it under `Changed (breaking)` or `Removed (breaking)`; any other release bumps the patch
(3.0.1). The major number moves only when the owner names a major reason, never for a
routine breaking change. The release tooling only requires the numeric `X.Y.Z` tuple to increase.

Releases are automatic and come only from main. The maintainer makes the release pull request;
merging one that bumps `VERSION` is the release decision. Do not create release tags or GitHub
releases by hand.

1. The release PR bumps `VERSION` and adds the matching section directly below
   `## [Unreleased]`, headed `## [X.Y.Z] — YYYY-MM-DD — subtitle`. That section becomes the
   release body, so consumer adoption notes belong in it (for example under `### Adoption`).
   Add one [upgrade summary](docs/upgrade.md#what-you-take-on) row for the release:
   affected users, benefit, urgent fixes, migrations and prerequisites. Record tested
   jumps and make the preview refuse any jump requiring an intermediate pin.
   `tests/test_version.sh` and `tests/test_release.sh` fail the PR when VERSION, section and
   heading disagree. Merge it as its own push to main: only the commit CI ran for is evaluated.
2. `CI` runs for the push to main (`ci.yml`; `CI (macOS)` neither triggers nor
   gates a release). When that run succeeds,
   [`.github/workflows/release.yml`](.github/workflows/release.yml) evaluates exactly the
   commit CI verified, never whatever main points at by then. If that commit changed `VERSION`
   against its first parent and tag `vX.Y.Z` does not exist, the workflow creates the annotated
   tag `vX.Y.Z` on that commit, with message `Product Kit - vX.Y.Z`, and a GitHub release with
   the same title. The body is the CHANGELOG section plus a generated Verification block: merged
   commit, gating CI run, release PR and publishing run. The release is marked latest only if
   it is the numerically highest `vX.Y.Z` tag.
3. Any other push to main (docs, CI, a fix without a version bump) releases nothing. An
   existing tag is never moved or recreated. A release commit whose tag already points
   elsewhere fails the workflow; release a new version instead. A release commit whose version
   is lower than the newest `vX.Y.Z` tag is a backfill, which happens when a newer release
   overtakes it (for example, two release merges whose CI finishes out of order). The workflow
   then fails, instead of skipping, for an older release commit whose CHANGELOG section can make
   release notes and that is either untagged or tagged without its GitHub release (for example,
   its publication failed and a newer release landed before the re-run). The error names the
   only way to release it: a dispatch with `allow_backfill` (see Recovery). An older tagged
   commit stays green when its release exists or its section cannot make notes. A backfill is
   never marked latest.

The tagger and release author are `github-actions[bot]`, not the owner.

**Jobs.** Both jobs run on fresh GitHub-hosted Ubuntu 24.04 runners. The `gate` job holds a
read-only token (contents, actions, pull-requests). It verifies the CI run, plans, and decides
whether the `release` job starts. The `release` job is the only one with `contents: write`. It
takes the SHA and CI run from the triggering event and re-verifies the CI run, pull request and
plan itself rather than trusting the gate. Neither job persists the token: there is no
`gh auth login` and no Git credential configuration, `GH_TOKEN` is set only in the two script
steps' environment, and the checkouts use `persist-credentials: false`.

`workflow_run` also fires when CI finishes for a pull request, forks included. GitHub always
runs `release.yml` from the default branch, and the gate starts only for a successful CI push
run on main in this repository, so pull-request code never reaches a job with a write token. A
dispatch needs write access and runs only main's copy.

**Recovery.** If CI on main failed or was blocked, re-run it (`gh run rerun <run-id>`); its
success triggers the release while that version is still the newest. Otherwise run the workflow
from main for one commit: `gh workflow run release.yml -f sha=<full merge SHA>` (add
`-f dry_run=true` to only report the decision). A dispatch first requires a successful CI push
run on main for that SHA. Re-running is safe: if the tag is on that SHA but the release is
missing, only the release is created (for a version older than the newest tag, only with
`allow_backfill`).

Once a newer `vX.Y.Z` tag exists, an older release commit that is untagged, or tagged without
its GitHub release, is released only by
`gh workflow run release.yml -f sha=<full merge SHA> -f allow_backfill=true`, and not as
latest. A CI re-run, a plain dispatch or a re-run of its release run fails with that
instruction when the commit's CHANGELOG section can make release notes; otherwise it stays
green. This also recovers a release job cancelled by the concurrency group: the group
keeps one pending job, so a third queued release cancels the pending one. That run shows
"cancelled" rather than failed; re-running it fails and names the dispatch, because the release
that ran instead is normally the newer version.

**Preview locally.** `bash scripts/maintainer/release-plan.sh --sha <sha>` prints the decision
and, with `--notes-file <path>`, the notes, from a clone with `origin/main` and tags fetched.
`release-github.sh` performs the GitHub side with `gh`.
