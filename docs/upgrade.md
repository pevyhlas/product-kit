# Should we upgrade?

Stay pinned until a benefit or fix justifies the work. You can skip releases.
From a trusted Product-Kit checkout containing this guide, name the destination:

```bash
bash scripts/maintainer/upgrade-impact.sh --target /path/to/project --to 3.15.0
bash scripts/maintainer/upgrade-impact.sh --from 3.10.0 --to 3.12.1
```

`--target` reads the installed manifest and checks the starting installation for
drift before a jump. `--from` compares notes only. Neither contacts a host, changes
files or checks for a newer version. Exit 0 means the comparison completed, 1 means
stop and inspect the gap, 2 means usage error. The preview cannot see the trusted
branch’s policy, active reviews or registered checks. Verify those separately.

## What you take on

Read only the rows **after** your pin through your choice, including skipped fixes.
See the [changelog](../CHANGELOG.md) for full breaking changes and adoption steps.

| Release | Benefit or prompt fix | Prerequisite or migration |
|---|---|---|
| 3.8.1 | GitHub: prioritize if squash queues are blocked; change-ID branches can pass review again. | Squash proof needs Git 2.38+. Close distributed records outside the queue. |
| 3.9.0 | GitHub: trace required checks to producers. Prioritize launcher fixes if checks stall. | No record migration. Before v2, upgrade the trusted gate and launcher, declare producers and pilot enforcement. |
| 3.10.0 | CI: check only changed records for hygiene. | Python 3.11+ for the diff helper. Compare pass and refusal cases before retiring local checks. |
| 3.11.0 | GitHub: reuse review across proven base merges. | For diff-carry, update the trusted checker and launcher together; need Python 3.11+ and complete history or fresh review. |
| 3.12.0 | Optional topic-first IDs and checkout diagnostics. | Keep numbers until all readers and trusted workflows support codes. Strict doctor: check IN- plus 12 lowercase hex digits and the 150-line constitution budget; inbox counts move to information. |
| 3.12.1 | Focus resume on one change and verify paired review evidence. | Recollect facts; compare custom prompts and refresh any local resume skill. |
| 3.13.0 | Pin binding documents and detect policy drift. | First rename any existing level-two Binding policies heading (including variants) to Project rules on the trusted branch under the old kit. Keep rules intact. Use LF and a final newline if mentioned. Refresh any resume skill. |
| 3.14.0 | Start with one spec, show direction and read live GitHub facts. | Refresh any resume skill. GitHub: resolve merge-mode collisions. Version 1 protected_paths now restrict owner carry; recheck open PRs and get fresh exact-head approval if needed. Upgrade the trusted checker and re-pin the queue workflow with both group helpers before switching to direct. |
| 3.14.1 | Keep Direction stable across stages. | Standard summaries need no edits. Run strict doctor on custom labels and compare templates: mixed or incomplete forms can now trigger diagnostics. For durable Direction, check the stage proof manually. |
| 3.15.0 | Reviewers can trace shared journeys and recheck worktrees. | Breaking for automated reviewer setup: in prepared reviewer worktrees, keep submodule directories empty even at the correct pin. Prevent checkout hooks from creating ignored files or marking entries assume-unchanged. Run `review-check` before launch or restart. Ordinary project checkouts can keep populated submodules. No record migration from 3.14.1. |

**Tested jumps:** 3.8.1 → 3.13.0, 3.10.0 → 3.12.1, 3.12.1 → 3.14.0, 3.13.0 → 3.14.0, 3.14.0 → 3.14.1 and 3.14.1 → 3.15.0 (local and GitHub copy installs, offline).
Replay the first two with `bash tests/test_upgrade_impact.sh --releases` in a
trusted clone with those tags. The [3.14.0 checks](https://github.com/pevyhlas/product-kit/issues/455)
also cover local overrides. No intermediate pin for these jumps.
Other pairs need their own rehearsal. Before 3.8.0, review the intervening
releases manually; old formats can require staged cutovers (for example 0.x
must complete 1.x before the 2.0.0 review migration).

## If you choose to move

1. Rehearse on a disposable checkout. Save the working revision, local overrides
   and any host settings. Land prerequisites under existing protections first.
2. [Pin the selected source and run `init.sh --check`](../README.md#quick-start).
   Exit 1 can mean expected drift **or** an error. Reconcile kit edits and review
   [preserved templates and memory](customization.md#ownership-on-upgrade).
   Apply `--upgrade` only from a clean, committed checkout. Review any frozen
   `adoption-pin` and `adoption-manifest-sha256` together with the new files.
3. Verify with a [trusted checker](ci-gates.md#strict-pinned-source-installation-proof).
   Update and verify any registered launcher before using new formats or gates.
   For [direct-only review](ci-gates.md#direct-required-workflow-recipe), establish
   the queue-capable trusted checker before removing the worker.

**Recovery:** a pin revert alone cannot restore copied files, converted records
or host rules. Restore the matching project revision and settings together.
For an [interrupted upgrade](customization.md#interrupted-upgrades), preserve
the marker and retry with the same source first.
