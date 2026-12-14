---
name: product-kit-resume
description: Recover an open Product-Kit change when asked to continue work, resume after a handoff, or explain what can proceed on a particular change. Use only in projects with Product-Kit installed.
metadata:
  prdkit/needs: "bash git python3"
---

# Resume an open change

**Inputs**: request, optional change handle, installed `.prdkit/workflows/protocol.md` and project policy.
**Writes**: none during lookup.
**Result**: the right worktree, what changed since handoff and the next eligible action or blocker.

From the project root, follow the protocol. For example, to find `export-csv`
without a host read (ordinary GitHub status may query merged PR counts):

```bash
bash .prdkit/scripts/bash/status.sh --local-only --focus export-csv
```

Substitute the supplied ID, slug or code. With no handle, use `status.sh --local-only` for
the overview. If ambiguous, show the candidates and resolve the choice before editing.
If lookup fails, report the error; don't open a replacement. For a known PR
already closed on its branch, check `.prdkit/workflows/review.md` for the
closing-head review. Use the full ID thereafter.

**A unique ID can have several checkouts.** Status prefers its local copy, even
on main. Reconcile `matching_checkouts` with the delivery branch and handoff.
Before edits or retries, stop if the active checkout is unclear. In a different
worktree rerun focused status there with `--checkout-only`; holds and inbox
come from the invoking checkout. Respect restrictions from either copy.

Check `specs/changes/<id>.md`, parent checkpoint, Git state, policy and relevant
spec in the delivery worktree. Run `bash .prdkit/scripts/bash/bounds.sh <id>`
there. Follow evidence links. Reconcile attempts, allocation and dependency
changes before relying on **Next**.

For a question, stop with the answer. Verification alone leaves Tasks unchanged,
including the task just verified. For authorized work, continue under
`.prdkit/workflows/change.md` or `.prdkit/workflows/review.md` as appropriate.
Neither lookup nor a handoff grants permission or resets a limit.
