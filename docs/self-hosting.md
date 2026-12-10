# Self-development with Product-Kit

Product-Kit develops itself through an ordinary consumer probe rather than installing a duplicate copy of the toolkit into its source checkout.

The maintainer-only probe separates three revisions:

- **P — trusted Product-Kit**: the protected checkout that supplies `scripts/maintainer/self-host.sh` and the adoption verifier.
- **H — candidate implementation**: one clean Product-Kit commit containing the installer, workflows, templates, scripts, and tests proposed by a PR.
- **C — consumer probe**: a disposable ordinary consumer that commits H as `.product-kit`, runs H's installer, and commits the resulting installation.

P verifies C against H. It never runs C's installed `check-adoption.sh` for the result. This protects the verdict from a candidate that changes or replaces its own checker.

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

- be the physical Git root, not a nested or aliased directory;
- be clean, including untracked files;
- have `HEAD` equal to the supplied full 40-hex commit;
- retain the Product-Kit source layout;
- contain no committed `.prdkit/` installation.

The consumer path must not exist. An omitted `--consumer` creates and removes a temporary consumer after the probe. `--keep` retains a generated temporary consumer; an explicit `--consumer` is always retained for evidence and recovery.

## What the probe proves

The probe proves that:

1. C commits H as an exact `.product-kit` gitlink.
2. H's documented `init.sh` creates a normal consumer installation in C.
3. P's committed-source adoption verifier can prove every installed file came from that exact H.
4. H's own installed adoption checker was not executed to obtain the verdict.
5. The source candidate remains source-only; it gains no duplicate `.prdkit` installation.

The probe does not prove that:

- a Product-Kit PR is approved;
- the candidate review gate is registered or active on GitHub;
- Product-Kit should be released;
- a consumer-specific build, deployment, or runtime works;
- a missing host read or authorization is green.

## Trust and credential boundary

Candidate installation code is untrusted implementation evidence. It runs in a private HOME and TMPDIR with an allowlisted environment and no inherited GitHub token, but it is still code. Do not run a probe from an unreviewed, hostile candidate on a machine that is trusted to hold secrets or host-policy credentials.

The P verifier runs separately with the same sanitized runtime inputs. It reads committed C and H objects and does not fetch. A lost or ambiguous host operation is not part of this probe and must not be repaired by replaying a privileged action.

## Control and probe repositories

Recommended development roles are:

- `pevyhlas/product-kit-control`: private Product-Kit product intent, policy, bounded changes, owner questions, and closure records;
- `pevyhlas/product-kit`: public source, source CI, independent review, and release;
- `pevyhlas/product-kit-probe`: private ordinary-consumer canary and upgrade evidence.

A control record may add tier/lens obligations to a source PR, but source approvals, checks, release authority, and merge authority remain local to `pevyhlas/product-kit`. A probe result is compatibility evidence, never source approval.

## Future activation work

This maintainer probe is the P0 self-development primitive. A later change can bind Product-Kit's protected GitHub review launcher to P, candidate PR H, and control-repository carrier evidence, then publish a separately authenticated required status. Do not activate a candidate-installed evaluator on the same PR: protected-source registration, spoof rejection, review-event freshness, and recovery must be proven first.
