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

From the project root, follow the protocol. For example, to find `export-csv`:

```bash
bash .prdkit/scripts/bash/status.sh --focus export-csv
```

Substitute the supplied ID, slug or code. With no handle, use `status.sh` for
the overview. If ambiguous, show the candidates and resolve the choice before editing.
If lookup fails, report the error; don't open a replacement. Use the full ID thereafter.

Use the snapshot to find `specs/changes/<id>.md` and its parent checkpoint.
In the reported worktree check Git state, local policy and the relevant spec;
run `bash .prdkit/scripts/bash/bounds.sh <id>` there. Reuse the snapshot's
holds and inbox unless the checkout differs or inputs changed. Follow evidence
links rather than scanning the repository. Reconcile attempts, allocation and
dependency changes before relying on **Next**.

For a question, stop with the answer. Verification alone leaves Tasks unchanged,
including the task just verified. For authorized work, continue under
`.prdkit/workflows/change.md` or `.prdkit/workflows/review.md` as appropriate.
Neither lookup nor a handoff grants permission or resets a limit.
