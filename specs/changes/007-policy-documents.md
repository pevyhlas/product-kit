# Change: Bind project policy documents through the constitution (#432)

**Opened**: 2026-12-15

**Parts**: P3, P4, P6, P7

**Journeys**: J-04, J-06

**Tags**:

**Tier**: T2

**Parent**: none

## Intent

Let maintainers move detailed rules out of a long constitution without making
them optional, losing review context or creating another policy registry.

## Spec edits

| Level | ID | Edit | Note |
|-------|----|------|------|
| Part | P7.I-01 | clarify | One authority with pinned detail |
| Part | P3.B-02 | extend | Trusted policy in reviewer context |
| Part | P4.B-01 | extend | Check pins in both adoption lanes |
| Part | P6.B-01 | extend | Diagnose missing or drifted policy |

## Bounds

- C-01: holds: consumer owns paths, bytes and pins.
- C-02: holds: portable local checks, no network or new runtime.
- C-03: holds: verify proposed bytes separately from trusted policy.
- Others in scope: hold. Short manifest in the constitution; no recursive loads.

## Approach

Put each SHA-256 next to the repository path. The install manifest intentionally
allows customized memory, so a separate install-time lock would be misleading.
Require edits and re-pins together under existing constitution review rules.

## Tasks

- [ ] (P7) T001 Define and verify declarations and guide agents.
- [ ] (P3) T002 Bind package and gate inputs to the right revisions.
- [ ] (P4) T003 Check both adoption lanes and diagnostics.

## Checks

## Acceptance

| Item | Proves | Check | Attempts | Result |
|------|--------|-------|----------|--------|
| A1 | P4.B-01, P6.B-01 | Two documents, drift and malformed input | 0 | NOT_RUN |
| A2 | P3.B-02, P3.I-02 | Trusted snapshots and re-pin tier | 0 | NOT_RUN |
| A3 | P7.I-01 | Installed agent load order and refusal | 0 | NOT_RUN |

## State

**Step**: implementing
**Waiting on**: nothing
**Next**: Verify installed and committed fixtures.
