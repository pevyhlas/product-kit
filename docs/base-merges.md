# When a reviewed PR needs a base update

**Keep the reviewed head if it can still land.** Check the host's merge rule,
the named producer inputs and the review verdict first. If the read raced a
target advance, read again. Request missing approvals on the current SHA.
For a changed review, [refresh the registered verdict](ci-gates.md#refresh-the-required-verdict).
None of these actions needs a sync commit.

If a branch update is required, record the rule or changed input that requires it.
A conflict resolution or a pending code fix is authored work. Combine it with
the update and review the result. The commands below are for a **clean base
merge only**. Never use them to refresh a stale check.

## Check an existing merge

Use Python 3.11+, Git with `merge-tree --write-tree` and `show --remerge-diff`,
and a trusted, complete GitHub-mode checkout of the target repository. Use its
installed scripts, Git configuration and verified `origin`, not code from the PR.
Fetch the branches first. `origin/HEAD` must track the remote default branch.
Use short branch names and full lowercase commit IDs.

```bash
git fetch origin
python3 -IB -X utf8 .prdkit/scripts/bash/review_merge.py merge-main-equivalence \
  "$reviewed" "$merge" --pr-branch "$branch" --base main
```

The read-only command checks the live PR branch tip against `$merge`. It compares
remote and tracking refs before and after the proof. A stale ref needs another
fetch and evaluation, not a push. Omit `--base` to use the default branch.

`PASS` identifies the reviewed SHA, the merge, its second parent and the counts
of imported commits and protected roots. Where policy permits, request a
confirmation round at that merge, keeping all required approvals and checks
bound as specified by the gate. If proof fails, request full review at the
current head. **A passing proof never transfers a build to another SHA.**

## Create one required merge

Only the authorized lead should run this command. Verify the PR is open in this
repository and the source and target names match the live PR. Coordinate with
other writers. Use a single `origin` fetch and push URL and a checkout without
an existing `pre-push` or `reference-transaction` hook. With either hook,
follow the project's normal guarded update procedure instead.

Set the lead's identity in `.prdkit/memory/review-merge.json` on the trusted
default branch. For example:

```json
{
  "version": 1,
  "agent": {"name": "Integration Lead", "email": "lead@example.org"},
  "protected_paths": ["governance", "OWNERS"]
}
```

The file is optional for verification. The lead command requires `agent`;
there is no fallback to the user's Git identity. Optional `protected_paths`
adds up to 128 distinct literal file or directory paths to `.prdkit`,
`.product-kit` and `.github/workflows`. These roots include history records.
Use a regular UTF-8 JSON file no larger than 64 KiB with unique keys.

```bash
python3 -IB -X utf8 .prdkit/scripts/bash/review_merge.py lead-merge-main \
  "$change_id" "$branch" "$reviewed" main --reason strict-base
```

This **pushes**. Choose `strict-base`, `producer-input` or `project-requirement`
for the confirmed blocker. The command checks the expected head, constructs the
merge with Git objects, sets both identities and writes only the subject
`<change-id>: Merge <base> <8-hex> into <pr-branch>`. It verifies the merge
before one fast-forward push. A temporary pre-push check compares the negotiated
old value with the reviewed SHA. The remote still checks the advertised value
when applying the update. The base and policy reads are not atomic with the
push. Recheck the live PR, target and requirements afterwards.

If the response is lost, the helper reads the branch back. A matching remote
tip alone cannot identify who pushed it. If attribution is unknown, do not
repeat the push. If readback failed, compare the reported candidate SHA with
`git ls-remote --refs origin "refs/heads/$branch"` before any further action.

## What the proof establishes

The merge must have exactly two ordered parents: the reviewed head and a commit
on the target's first-parent chain. The parents must diverge from a unique common
ancestor. Their paths must be disjoint, including deletions and both sides of
renames. Each imported parent edge, including side history, is checked for
temporarily changed topic paths and protected policy. Protected entries at the
merge must equal the second parent's entries. The remerge diff must be empty,
the clean merge tree must match exactly, and the incoming stable patch ID
(common ancestor to second parent) must equal the applied one (reviewed head to
merge). An empty patch does not qualify.

This proves what the merge imported. It cannot identify the push actor, a
particular host operation or the target tip at the time of review. The
[review gate](ci-gates.md#review-check--check-reviewsh) separately checks
submission history, the full endpoint diffs and current obligations.

Missing objects, unsupported file/directory transitions, shallow history or
exceeded proof budgets require fresh review. The proof uses a private object
store, SHA-1 history, up to 256 target entries, 256 imported commits and 512
parent edges. Git reads share a 10-second proof deadline; streamed inventories
and patches are capped at 8 MiB each and the object budget is 128 MiB.
The publisher gate also limits linear carry to 256 first-parent commits.
