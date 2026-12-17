# Self-development with Product-Kit

## Develop in a standalone clone

Start with the [product](../specs/product.md), [architecture](../specs/architecture.md)
and [constitution](../memory/constitution.md). Use a full clone with a local `main`.
From its root, run the source driver. It needs no initialization, self-link or private
repository. Run it only in a checkout whose scripts you trust.

```bash
dev() { bash scripts/maintainer/dev.sh "$@"; }
dev status
dev doctor --checkout-only --strict
dev read-spec --index specs/product.md
dev bounds --all
```

Resume matching work in the reported worktree. Otherwise, after agreeing the issue,
open a change from `main`. For example:

```bash
dev new-change --short-name resume-status 'Show the next action when resuming a change'
```

Enter the reported worktree. Follow [change](../workflows/change.md) and
[review](../workflows/review.md). Where an installed playbook names `.prdkit/workflows/`,
`.prdkit/templates/` or `.prdkit/memory/`, use `workflows/`, `templates/` or `memory/`
here. Use `dev` for the supported helpers instead of `.prdkit/scripts/bash/`.
If `memory/constitution.md` declares [binding policies](customization.md#binding-policies),
use `dev binding-policies` in place of `check-adoption.sh --binding-policies`.
Read every verified file before acting. Paths start at this source checkout's root.
Open records live in `specs/changes/`. Replace template prompts with actual decisions,
checks and state. Commit the record and implementation before checking them.

```bash
id=$(git branch --show-current)
dev status --checkout-only
dev check-review --json "$id"
dev build-review-package "$id" "$(git merge-base main HEAD)"
```

Provide the package and acceptance evidence for independent review. Resolve findings
and recheck changed inputs. When the record is ready to close, supply a short description:

```bash
dev close-change "$id" 'Show next action on resume — R-03 — implemented'
dev check-review --json "$id"
dev doctor --checkout-only --strict
```

Close commits the deletion and `.prdkit/history/log/<id>.md` referencing the preceding
commit. Review packages stay in ignored `.prdkit/cache/`. These are data only. There is
no installed manifest or second copy of the scripts. A consumer submodule refuses source
mode. Test fixtures embed whole example products; only lines beginning with
`# Product-Kit covers: ` in tests cite this product's IDs. Spec citations work as usual.

Local `main` (fallback: `master`) supplies the committed constitution and optional
`memory/config.md`. Source configuration is one `## Configuration` heading with
one line per setting: `- change-code-length: 3` (2–6), `- review-layer-floors: on`
(`on` or `off`) and `- review-t0-paths: docs/Integration tests/, User guide.md`.
Separate literal paths with commas. A trailing `/` names a directory; internal
spaces belong to the path. Omit any setting for the normal default. Other settings
are unsupported in this local workflow.
`authority: structural` checks the record
and history; it cannot grant approval. Follow [contribution rules](../CONTRIBUTING.md)
for validation, the draft PR, independent review and CI on the final head.
Historical operational evidence stays with its original project.

## Check consumer compatibility

The maintainer-only probe separates three revisions:

- **P — trusted Product-Kit**: the maintainer checkout that supplies `scripts/maintainer/self-host.sh` and the adoption verifier.
- **H — candidate implementation**: one clean Product-Kit commit containing the installer, workflows, templates, scripts, and tests proposed by a PR.
- **C — consumer probe**: a disposable ordinary consumer that commits H as `.product-kit`, runs H's installer, and commits the resulting installation.

P verifies C against H. H's installed `check-adoption.sh` is never executed for the verdict.

**Not a sandbox.** This is a local compatibility probe for a candidate already under review. H's installer runs as the maintainer and can access files writable by that account, including P and the verdict files.

## Run a probe

From a trusted Product-Kit checkout P:

```bash
bash scripts/maintainer/self-host.sh probe \
  --implementation /path/to/clean/product-kit-checkout \
  --head 0123456789abcdef0123456789abcdef01234567 \
  --consumer /path/to/new/probe-consumer \
  --host github \
  --harness claude,opencode,agents \
  --json
```

The implementation checkout must:

- name the Git checkout root rather than a nested directory;
- be clean, including untracked files;
- have `HEAD` equal to the supplied full 40-hex commit;
- retain the Product-Kit source layout, with `scripts/init.sh` committed as a regular file;
- contain no committed `.prdkit/` installation.

The consumer path must not exist. An omitted `--consumer` creates and removes a temporary consumer after the probe. `--keep` retains a generated temporary consumer; an explicit `--consumer` is always retained for evidence and recovery.

To recover the exact H pinned by a retained consumer, clone the consumer and set the submodule URL in the clone's local Git config. Use an absolute path to the local Product-Kit checkout that supplies H:

```bash
GIT_ALLOW_PROTOCOL='file' git clone -- /path/to/retained/probe-consumer recovered-consumer
cd recovered-consumer
git config --local submodule..product-kit.url /path/to/product-kit-checkout
GIT_ALLOW_PROTOCOL='file' git submodule update --init -- .product-kit
```

The committed `.gitmodules` keeps its inert URL; the override applies only to the recovery clone.

## What the probe proves

The probe proves that:

1. C commits H as an exact `.product-kit` gitlink.
2. H's `init.sh` creates a consumer installation with the requested host and harnesses in copy mode.
3. P's committed-source adoption verifier checks kit-owned files and the managed AGENTS section against H. Project-owned templates and memory are checked for presence and type.
4. H's own installed adoption checker was not executed to obtain the verdict.
5. The source candidate remains source-only; it gains no duplicate `.prdkit` installation.

The probe does not prove that:

- a Product-Kit PR is approved;
- the candidate review gate is registered or active on GitHub;
- Product-Kit should be released;
- a consumer-specific build, deployment, or runtime works;
- a missing host read or authorization is green.

## Bundle handoff

The probe uses Python 3.11+ to run two phases. `source_probe.py produce` exports C as one self-contained Git bundle with a single consumer ref. `source_probe.py verify` bounds the bundle's size, expanded object data, object count and processing time. It checks the two-commit history, fixed `.gitmodules`, exact gitlink, and paths expected from a fresh install using P's installer mapping.

The verifier imports C into a fresh Git repository without checking out its files. It supplies H from a separate local source repository and runs P's committed-source adoption checker. The local probe uses the supplied candidate checkout as its local source repository; callers running the phases separately must prepare H independently of the producer. Git runs with a temporary home, empty templates, disabled hooks, fsmonitor and credential helpers, and file-only transport. The verifier never follows C's submodule URL.

The bundle carries installation evidence only. A separate sandbox and job boundary are needed to run an untrusted installer in CI.

## Shadow source gate

The **Shadow source gate** workflow evaluates one open PR targeting `main`. A completed PR
`CI` run is a wake-up regardless of conclusion; `CI` runs for pushes skip the workflow. If
GitHub supplies no unique PR association (which can happen for forks), dispatch the workflow from `main` with the PR number. An ambiguous,
moved or unavailable subject produces no evidence. Use a new dispatch or rerun **all** jobs:
artifacts from earlier attempts cannot be reused.

### Receiving review

Put exactly one unindented line in the PR description with the full source change ID:

```text
Change: 007-export
```

Use the allocated ID, including any code. The branch name, issue number and external
record locators cannot supply it. Keep the acceptance summary and independent review
on the PR: a squash on `main` need not preserve the intermediate commits.

The **review** job runs independently of installation. It fetches the PR and `main`
into a fresh Git object store. The only checkout on that runner is trusted `main` (P).
It checks the declaration against the commits from the unique merge base S to the
bound head H. For an open record, read it at H. For a closed one, verify the single
deletion and matching new log entry in a two-path commit, including the full parent
SHA in the log. The summary identifies the record commit and blob separately from H.

P runs its own `dev.sh check-review` over **S to H**, even after a post-close fix.
Read the declared and effective tiers, rigor and reviewer minimum against
[review tiers](../workflows/protocol.md#review-tiers). An earlier record or a spec
edit can raise the minimum; a T0 change outside trusted documentation paths needs
reclassification. H cannot relax P's constitution, layer floors or T0 paths.
The [source settings](#develop-in-a-standalone-clone) apply; unsupported settings
such as installed-project lens and check mappings refuse rather than being ignored.

This pilot supports one newly opened source record on a linear PR of at most 500
commits. A reused ID, competing record or history edit, merge, log rewrite, missing
object or malformed policy leaves review unresolved. Check the `Change:` line, PR
commits and policy at P. Do not treat refusal as T0 or as a failed installation.

### Consumer compatibility

The install job fetches the PR's exact head H anonymously and runs its ordinary installer as a
non-root user in a network-disabled Docker container. The container has a read-only root and
source, bounded scratch, CPU, memory, process count and output, and no runner credentials,
command files or Docker socket. It uses the official `python:3.13-bookworm` Linux amd64 image
manifest pinned to `sha256:f481e1001ca552255d1ce3c39ecda716b6fd2e4787e2f31ff01253a445dbbf3f`.
Docker shares the runner kernel; this boundary depends on Docker and the hosted runner's
isolation. It does not certify candidate code as safe.

The install runner uploads one raw bundle after the container stops. A separate runner accepts
only the install job's artifact ID and digest for that run attempt. It fetches H independently
and uses the bound `main` revision P to verify the committed consumer C for the fixed GitHub
copy profile (`claude,opencode,agents`). The summary records the revisions, artifact digest and
verdict when available. A pass establishes compatibility for that installation and those
revisions. A proposed change to the install map cannot update P's verifier.

### Freshness and recovery

Review and verification each reread the live PR and `main` with their own
read-only job token. Review also rechecks the declaration. The installer
receives no GitHub token. `missing-read-token`, `pr-github-*` and `main-github-*`
identify missing access or an unavailable read. Even after a successful evaluation,
a failed read or moved subject leaves **no final evidence** for that observation.
Rebind with a new dispatch from `main` after correcting the input or restoring
access. GitHub refs and descriptions can move again after the last read.

## Future activation work

Both summaries are advisory. They do not check actual approvals, acceptance or CI,
publish an authenticated result on H, or register a required check. Enforcement needs
owner action and proof of protected-source registration, review-event freshness and
recovery. The candidate must never evaluate its own approval.
