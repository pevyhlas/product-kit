# Change: Allow spec-only adoption and explicit progression to tracked delivery without losing project knowledge (#446)

**Opened**: 2026-12-18

**Parts**: P4

**Journeys**: J-04

**Tier**: T3

**Parent**: none

## Intent

Let a small team try one product decision before taking on delivery tracking.
Keep the same knowledge if it stops or later adopts the regular workflow.

## Spec edits

| Level | ID | Edit | Note |
|-------|----|------|------|
| L2 | P4.B-06 | Add a single-file entry and checks | Extends R-13 within R-05 |

## Bounds

- C-01: holds: seed only the generic small-product template.
- C-02, Q-02: hold: local Git, Bash and standard utilities.
- C-03, N-02: hold: no installation verdict, gate selection or tracking in the helper.
- Q-01, Q-03: hold: one spec and a short route to existing adoption instructions.
- Others in scope: hold.

## Approach

At 4f78073 the installer and trusted verifier agree on full installations.
Use a source-only entry with the existing single-file readers instead of a
reduced manifest that older verifiers cannot interpret. Progress by first
installation, never by switching an installed project to a weaker profile.

## Tasks

- [ ] T001 Start and check a project-owned spec offline; A1.
- [ ] T002 Keep that spec through exit or tracked delivery; depends on T001; A2.

## Checks

One reversible entry for J-04, no new quality or invariant. Check refusals
alongside the first successful tracked change and committed pin verification.

## Acceptance

| Item | Proves | Check | Attempts | Result |
|------|--------|-------|----------|--------|
| A1 | P4.B-06, R-13 | `tests/test_spec_only.sh`: seed offline and require a current journey | 1 | FAIL |
| A2 | P4.B-06, R-05 | `tests/test_spec_only.sh`: preserve knowledge, verify pin and reject downgrades | 1 | PASS |

Linux x86_64, Bash 5.2.21, Git 2.43.0. At a27e74d, `bash tests/test_spec_only.sh`
passed 36 assertions: one file, negative checks, independent clone without kit,
same spec blob in the first local change, committed pin verified, drift rejected.
`bash tests/test_ci_shards.sh` passed 462. At 7db4c51, `bash tests/test_init.sh`
passed 363 and `bash tests/test_generalization.sh` passed 58. All exited 0.
No live host, native macOS, full suite or owner trial.

## State

**Step**: building
**Waiting on**: nothing
**Next**: Verify the offline guard and lifecycle classification for follow-up review.
LOCAL_ONLY on 019-spec-only; local implementation and commits requested. No PR or holds.
Baseline 7db4c51: disposable exit clone lacked Git author configuration; set fixture
identity locally. Structural review requires T3 for the part spec; raised from T2.
Round 1 at 04166f6 exposed two A1 failures: a missing HEAD tree could trigger
a promisor fetch on older Git (High); a future-only journey passed at Demo (Medium).
Fix round 1 for both: refuse unsafe object reads before inventory, disable transports
and apply the shared stage order to live journeys.
