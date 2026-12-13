# GitHub: paused setup for direct landing

Use the [effective-registration preview](ci-gates.md#project-a-github-protection-policy-version-2)
from a trusted install to prepare a direct cutover or re-pin on the default branch. The
owner provisions the Apps and credentials, changes settings in GitHub, and controls
admission. The helper uses GitHub CLI for readback and does not store credentials.

## Plan one change

1. Establish an operational hold: disable auto-merge and merge queue, drain the target's
   open PRs, and hold every other writer, including owners, Apps and automation. Keep
   existing protection in place. Record the hold in a private, canonical `hold.json`:

   ```json
   {"branch":"main","id":"unique-operation-id","kind":"hold","open_cohort":false,"repository":"owner/repo","version":1,"writers_held":true}
   ```

   This is the owner's attestation that other writers are held. The helper independently
   reads the repository's auto-merge setting, effective queue rule and open PR inventory.
   Keep the hold active through readback and the pilot.
2. The committed v2 policy must declare the exact protected review workflow. Every
   unconditional aggregate check and every check routed through the version 2 path
   map to GitHub Actions must have an explicit `head` producer with an Actions App
   binding (`15368`). Declare producers only for these checks. Other Apps can supply path
   checks enforced by the review workflow; they cannot supply unconditional aggregates or
   declared producers in owner setup.
   `owner plan` and `check --phase before` refuse these unsupported configurations.
   Add `sha` to each producer: the reviewed commit in the target repository containing
   that producer's workflow file. Each file is compared
   with its own pin on the trusted policy tip and in the proven pilot result. Also declare
   local source dependencies in `paths`; those files must match the approved policy commit
   in the pilot.
   GitHub status rules supply check names and App IDs; they do not supply these source
   pins. The workflow source and pins need Contents read access. Retain the
   [ruleset detail access](ci-gates.md#project-a-github-protection-policy-version-2)
   needed for bypass and targeting; the pilot also reads Pull requests, Actions and Checks.
3. Use a dedicated, exact branch target and no bypass. An organization workflow ruleset
   must select only the target repository and branch for a change to that ruleset.
   Get a fresh `observed.snapshot_sha256` from the v2 preview, then plan one change:

   ```bash
   onboarding=.prdkit/scripts/bash/review-onboarding.sh
   target=(--policy-ref main --repo owner/repo)
   bash "$onboarding" owner plan "${target[@]}" --hold hold.json \
     --prestate PREVIEW_SNAPSHOT_SHA256 --activate branch > plan.json
   ```

   Use `--activate recorded_review` for the staged organization rule, `--repin COMMIT`
   for a workflow rule GitHub reports as active and effective on the target branch, or
   `--create UNIQUE_NAME` for a new repository branch ruleset. For creation, set
   `github.rulesets.branch` to `null` until GitHub allocates
   the ID; keep the organization workflow rule effective. Activation changes one staged
   rule from Disabled or Evaluate to Active; re-pin leaves the rule active. The resulting
   protection must match the GitHub registration in the v2 projection. The preview
   still reports that GitHub cannot show a branch-rule binding for a path-only
   producer. The owner checks allow that finding for explicitly declared Actions
   producers routed by the committed path map; the pilot must prove those that apply.

Review the plan's prior and intended settings, then independently retain the SHA-256
of `plan.json` (including its final LF). Storage for the owner artifacts should be
private and durable. Use sorted, compact JSON with ASCII escapes and one final LF
for hand-entered inputs (`python3 -m json.tool --sort-keys --compact INPUT OUTPUT`).

## Apply, reconcile, or restore

```bash
approved=(--hold hold.json --plan plan.json --approved PLAN_FILE_SHA256)
bash "$onboarding" owner check "${target[@]}" "${approved[@]}" --phase before
# The owner records the intended write in their journal, then applies it once in GitHub.
bash "$onboarding" owner check "${target[@]}" "${approved[@]}" --phase after > applied.json
```

The commands report JSON and exit nonzero when evidence is invalid or cannot be verified.
After a timeout, lost response, or interruption, keep the hold and use `after` readback
only. A uniquely matching create binds the ID GitHub assigned; ambiguous names, mixed
state, drift, and an apparently unchanged prestate leave the outcome unresolved. An
earlier `before` pass is single-use owner evidence; do not use it to retry the write.
Two stable reads help detect drift but do not lock GitHub settings. If a previously
approved operation now fails the producer requirements for a new write, its approved
artifacts can still be used for `after` readback and authorized restoration.

Retain the digest of the accepted `applied.json` independently. If the owner separately
approves restoration, run `--phase restore` with the original arguments plus
`--applied applied.json --post-approved APPLIED_FILE_SHA256`. With an empty cohort,
a matching applied generation allows the owner to restore the single touched rule from
`plan.json` (for a create, remove only the identified new rule). Use the same arguments
with `--phase restored` to verify the result. If the rules or source drifted, keep the
hold for owner resolution.

## Protected pilot and receipts

While normal admission is still paused, open one pilot PR at a time. In GitHub's protected
PR details, verify the registered workflow's source and which run and attempt the PR
actually consumes on the current head. Test a passing PR and one blocked by the required
review workflow (for example, revoke an approval and rerun all jobs on the same head).
Check that a stale green attempt cannot satisfy the PR, and that recovery uses a fresh
attempt. Record the consumed source and attempt.

In the PR's **Checks** view for the current head, record the check-run ID of each
unconditional aggregate and each Actions producer required for the pilot by the landing
gate's path and source rules. Include exactly this set of check names in `checks`.
Every selected check must succeed in both pilots. For the blocked pilot, GitHub must
report the PR as blocked and the consumed review attempt as failed.
Use a trusted, non-shallow clone with the exact pilot head and protected target history
available locally. Readback does not fetch objects. The receipt uses the
[shared producer proof](ci-gates.md#verify-the-producer-for-a-reviewed-head-or-group)
to bind the selected check IDs to their workflow, job, run, attempt and source files.
The producer runs and the consumed review run must have been created at or after the
pilot PR opened. A later rerun cannot qualify a run created before the PR.
If GitHub's views cannot establish which review attempt or source the PR consumed, or
the producer evidence is incomplete or changes during readback, keep the hold.

For each pilot, save the observation as canonical JSON. This is its shape in editable form
(replace all sample IDs, paths and SHA values):

```json
{
  "kind": "pilot", "version": 2, "pr": 42, "head": "PR_HEAD_SHA", "outcome": "pass",
  "review": {
    "repository": "owner/workflows", "path": ".github/workflows/review.yml",
    "sha": "REGISTERED_REVIEW_SHA", "run": 4242, "attempt": 2
  },
  "checks": {"Verification": 151022415101}
}
```

Use `"outcome": "blocked"` for the negative pilot. Read back the live PR, latest attempt,
check results and protection before writing its receipt:

```bash
bash "$onboarding" owner receipt "${target[@]}" "${approved[@]}" \
  --applied applied.json --post-approved APPLIED_FILE_SHA256 --pilot pilot.json > receipt.json
bash "$onboarding" owner verify-receipt receipt.json --sha256 RECEIPT_FILE_SHA256
```

`verify-receipt` checks the canonical version 2 bytes against an independently retained
digest. It does not repeat host reads or establish who supplied an observation. The
receipt retains the owner's observation of which review attempt the protected PR consumed.
`source.producers` records the separately proven check identities, source files and
approved workflow pins for that subject and time. Version 1 receipts contain owner
attestations for the producers; they cannot establish this binding.

After a create or re-pin, reconcile the allocated ID or new pin into the committed v2
policy under the hold. A new policy tip requires fresh readback; use the protected PR
procedure to prove current consumption on the new tip before opening normal admission.
The owner reviews the pilot receipts and explicitly releases the hold.
