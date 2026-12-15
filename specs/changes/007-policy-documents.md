# Change: Bind project policy documents through the constitution (#432)

**Opened**: 2026-12-15

**Parts**: P3, P4, P6, P7

**Journeys**: J-04, J-06

**Tags**:

**Tier**: T3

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


## Checks

T001–T003 delivered at 83e5877. The source layer floor requires T3 for part
edits; raised from the initial cross-part T2 estimate.
The installed fixture checks list ordering, role digest, both adoption lanes,
doctor, trusted/candidate separation, path tiers and package provenance.
Initial fixture omitted GitHub issuer settings. With those supplied, gawk and
mawk passed 77 assertions each. No live hosted approvals exercised.

## Acceptance

| Item | Proves | Check | Attempts | Result |
|------|--------|-------|----------|--------|
| A1 | P4.B-01, P6.B-01 | tests/test_binding_policies.sh | 1 | PASS |
| A2 | P3.B-02, P3.I-02 | tests/test_binding_policies.sh | 2 | PASS |
| A3 | P7.I-01 | Installed agent load order and refusal | 0 | NOT_RUN |

## State

**Step**: verification
**Waiting on**: nothing
**Next**: Verify installed agent behavior.
