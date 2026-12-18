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
| A1 | P4.B-06, R-13 | `tests/test_spec_only.sh`: seed offline and require a current journey | 2 | PASS |
| A2 | P4.B-06, R-05 | `tests/test_spec_only.sh`: preserve knowledge, verify pin and reject downgrades | 2 | PASS |

Linux x86_64, Bash 5.2.21, Git 2.43.0. At 4f4553c, `bash tests/test_spec_only.sh -v`
passed 54 assertions, up from 36 at a27e74d. No fetch in Git trace or scaffold
with missing HEAD tree; future-only and retired journeys refused, mixed, custom
and unstaged cases classified correctly. Same spec blob after adoption and in
the first local change, committed pin verified, drift rejected. ShellCheck 0.11.0
with SC1091 excluded passed on the helper and suite. At a27e74d,
`bash tests/test_ci_shards.sh` passed 462. At 7db4c51, `bash tests/test_init.sh`
passed 363 and `bash tests/test_generalization.sh` passed 58. All exited 0.
No live host, native macOS, full suite or owner trial.

## State

**Step**: review
**Waiting on**: independent design review and owner
**Next**: Recheck both findings against the follow-up package and full range.
LOCAL_ONLY on 019-spec-only; local implementation and commits requested. No PR or holds.
Baseline 7db4c51: disposable exit clone lacked Git author configuration; set fixture
identity locally. Structural review requires T3 for the part spec; raised from T2.
A1 failures at 04166f6: missing HEAD tree triggered a promisor fetch on older Git;
future-only journey passed at Demo. One corrective attempt each at 4f4553c
(limit three); independent confirmation pending.
