# Change: Share governance paths and support direct-only review installations (#438, #439)

**Opened**: 2026-12-17

**Parts**: P3, P4, P5, P6, P7

**Journeys**: J-04, J-06

**Tier**: T3

**Parent**: none

## Intent

Direct-merge teams need one answer about base drift and a smaller workflow
to pin. Preserve queue support and existing approval rules by default.

## Spec edits

| Level | ID | Edit | Note |
|-------|----|------|------|
| L2 | P4, P5, P7 | Direct installation and policy | #438, #439 |

## Bounds

- C-01, C-02: hold: generic GitHub settings, local work stays offline.
- C-03: holds: trusted policy governs; proposed settings are diagnostic only.
- N-01, N-02, N-03: hold: provide evidence, keep host configuration with the owner.
- Q-01, Q-02, Q-03: hold: link one reference, preserve portable tools and defaults.

## Approach

Separate shared Git readers from queue-only dependencies. Reuse review-merge.json
for trusted classifications and expose a read-only comparison for adopter gates.

## Tasks

## Checks

T001–T004 delivered. Keep the existing module inventory so the previous trusted
source can check the default profile. Verify the new direct profile separately.

## Acceptance

| Item | Proves | Check | Attempts | Result |
|------|--------|-------|----------|--------|
| A1 | P4.B-01 | Direct/queue upgrade and committed proof | 0 | NOT_RUN |
| A2 | P5.B-05 | Rendered direct and queue fixtures | 0 | NOT_RUN |
| A3 | P5.B-04, P5.I-01 | Staleness, carry, invalid policy and owner rules | 0 | NOT_RUN |
| A4 | P7.B-01 | Settings, docs and migration | 0 | NOT_RUN |

## State

**Step**: delivery
**Waiting on**: none
**Next**: Confirm acceptance, independent review and consumer compatibility.
**Authority**: Owner request 2026-12-17 and standing delivery policy. No host activation.
