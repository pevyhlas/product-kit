# Product-Kit — contributor guidance

Product-Kit is a spec-driven development toolkit: the `/prdkit-*` slash-command
definitions, markdown templates, and portable bash scripts that install
into consumer projects via `scripts/init.sh`. There is no application code here —
the docs, templates, and scripts *are* the product.

Start with [the source workflow](AGENTS.md), [product](specs/product.md) and
[architecture](specs/architecture.md). Use `bash scripts/maintainer/dev.sh` here;
installed paths in the playbooks refer to consumer projects.

## Validate before any PR

```bash
bash tests/run.sh                                                  # full suite; requires jq 1.6+ and Python 3.11+
git diff --check 4b825dc642cb6eb9a060e54bf8d69288fbee4904 HEAD      # no whitespace errors in any tracked file
find scripts tests -name '*.sh' -print0 | xargs -0 shellcheck --exclude=SC1091   # ShellCheck 0.11.0, as in CI
```

CI runs exactly these three on a GitHub-hosted Ubuntu 24.04 runner, with a pinned,
checksum-verified ShellCheck 0.11.0. CI also checks jq availability (the tests use it).
Online review gating requires gh and jq. A GitHub-mode offline preview passes with exit 3.
Source mode uses local structural checks (pass: exit 0); neither authorizes merging.
Linux CI additionally runs the adoption-gate and doctor suites with checksum-pinned Debian 12
mawk (1.3.4 20200120), whose regex engine lacks interval-expression support.
Installer, upgrade, change, status, doctor and adoption-gate suites
also run on macOS (system bash 3.2 + BSD userland — keep those scripts portable) in the
separate `CI (macOS)` workflow. Pull requests run two portability shards (regular `*.md` changes outside `.github/` can skip them); weekly and manual runs use the full native plan. Pushes to main start no native run. Both checks must pass
before a merge; only `CI` gates releases (CONTRIBUTING.md, "CI and the merge rule").

## Invariants the tests enforce (and how to not fight them)

- **`commands/` owns public entry points; `workflows/` owns agent operations.** Public
  wrappers reference the installed playbooks; human docs explain rather than duplicate rules.
- **Adding or renaming a command** touches all of: `commands/`, the index
  `docs/commands.md`, the README command table, the `EXPECTED` list in
  `tests/test_generalization.sh`, and `CHANGELOG.md`.
- **Stay generic.** No project-, game-, or stack-specific vocabulary or
  hardcoded build commands in `commands/`, `workflows/`, or `templates/` — they must defer to
  the consumer's constitution (`.prdkit/memory/constitution.md`).
- **Consumer paths vs. repo paths.** Command files reference installed paths
  (`.prdkit/scripts/bash/…`, `.prdkit/templates/…`, `.prdkit/workflows/…`).
  The mapping from this repo's `scripts/`, `templates/`, `commands/`, `workflows/` to those
  locations lives in `scripts/install-lib.sh`, shared by `scripts/init.sh` and the
  pinned-source verifier — keep it in sync when adding files.

## Repo conventions

- Never push to `main` directly. Open an issue first for anything beyond a small fix, then a
  **draft** PR that links it; only the maintainer merges. CI runs the same validation commands
  above.
- One concern per branch/PR — don't stack unrelated work onto an open PR branch.
- Note user-visible changes under `## [Unreleased]` in `CHANGELOG.md` and leave `VERSION`
  alone; the maintainer cuts releases.
- Releases are automatic: after CI passes on `main` for a merged PR that bumps `VERSION` and
  adds its `## [X.Y.Z] — YYYY-MM-DD — subtitle` CHANGELOG section, `.github/workflows/release.yml`
  tags and releases that exact commit. Never tag or release by hand; recovery is in
  CONTRIBUTING.md ("Releases"). `scripts/maintainer/` is kit-only tooling init.sh never installs.
- Workflows run on GitHub-hosted runners only, with actions pinned by full commit SHA plus a
  version comment, least-privilege permissions and no `pull_request_target`
  (`tests/test_release.sh` enforces this).
- Vulnerabilities are reported privately (SECURITY.md), never in an issue or PR.
- Contributions are licensed under the repository's MIT License (inbound = outbound).
- No secrets or private operational details in docs, comments, or templates.
