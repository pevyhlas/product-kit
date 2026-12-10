# Self-development with Product-Kit

Product-Kit develops itself through an ordinary consumer probe rather than installing a duplicate copy of the toolkit into its source checkout.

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

## Control and probe repositories

Recommended development roles are:

- a private control repository: Product-Kit product intent, policy, bounded changes, owner questions, and closure records;
- the public Product-Kit source repository: source CI, independent review, and release;
- a private consumer probe repository: ordinary-consumer canary and upgrade evidence.

A control record may add tier/lens obligations to a source PR, but source approvals, checks, release authority, and merge authority remain local to the source repository. A probe result is compatibility evidence, never source approval.

## Future activation work

This maintainer probe is the P0 self-development primitive. A later change can bind Product-Kit's protected GitHub review launcher to P, candidate PR H, and control-repository carrier evidence, then publish a separately authenticated required status. Do not activate a candidate-installed evaluator on the same PR: protected-source registration, spoof rejection, review-event freshness, and recovery must be proven first.
