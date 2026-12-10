# Self-development with Product-Kit

Product-Kit develops itself through an ordinary consumer probe rather than installing a duplicate copy of the toolkit into its source checkout.

The maintainer-only probe separates three revisions:

- **P — trusted Product-Kit**: the maintainer checkout that supplies `scripts/maintainer/self-host.sh` and the adoption verifier.
- **H — candidate implementation**: one clean Product-Kit commit containing the installer, workflows, templates, scripts, and tests proposed by a PR.
- **C — consumer probe**: a disposable ordinary consumer that commits H as `.product-kit`, runs H's installer, and commits the resulting installation.

P verifies C against H. H's installed `check-adoption.sh` is never executed for the verdict.

**Not a sandbox.** This is a local compatibility probe for a candidate already under review. H's installer runs as the maintainer and can access files writable by that account, including P and the verdict files. Future isolation would run H in a separate CI job and pass C to a trusted verifier job as Git objects (for example, in a bundle).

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

## Local execution

The installer, launcher Git commands and P verifier use an allowlisted environment with temporary `HOME` and `TMPDIR`; they do not inherit token or SSH-agent variables or user/system Git configuration. Launcher Git commands disable hooks, fsmonitor and credential helpers and use empty templates for init and clone. P reads committed C and H objects without fetching.

## Control and probe repositories

Recommended development roles are:

- a private control repository: Product-Kit product intent, policy, bounded changes, owner questions, and closure records;
- the public Product-Kit source repository: source CI, independent review, and release;
- a private consumer probe repository: ordinary-consumer canary and upgrade evidence.

A control record may add tier/lens obligations to a source PR, but source approvals, checks, release authority, and merge authority remain local to the source repository. A probe result is compatibility evidence, never source approval.

## Future activation work

This maintainer probe is the P0 self-development primitive. A later change can bind Product-Kit's protected GitHub review launcher to P, candidate PR H, and control-repository carrier evidence, then publish a separately authenticated required status. Do not activate a candidate-installed evaluator on the same PR: protected-source registration, spoof rejection, review-event freshness, and recovery must be proven first.
