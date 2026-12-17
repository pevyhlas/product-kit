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

T001–T004 delivered. At `7c92234`, trusted `50d7197` verified a fresh GitHub
consumer. Switching to direct retired only the queue worker and its manifest
entry. The upgraded checker verified the commit; the old checker refused it.

Review caught a missed custom pin, sparse config loss and the upgrade order.
Fixed all three and the four advisories. The initial gate run also exposed
a fault fixture that depended on an inherited Git path; it now embeds that path.

## Acceptance

| Item | Proves | Check | Attempts | Result |
|------|--------|-------|----------|--------|
| A1 | P4.B-01 | Pinned source 133 assertions; host modes 240 | 2 | PASS |
| A2 | P5.B-05 | PR launcher 225 assertions; queue 983 | 2 | PASS |
| A3 | P5.B-04, P5.I-01 | Review gate 1,251 assertions; equivalence 23 cases | 3 | PASS |
| A4 | P7.B-01 | Strict doctor; workflow contracts 158 and doc links 196 assertions; migration above | 2 | PASS |

## State

**Step**: review
**Waiting on**: none
**Next**: Independent review and exact-head checks.
**Authority**: Owner request 2026-12-17 and standing delivery policy. No host activation.
