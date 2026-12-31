# Change: Trace installed artifacts to downstream checks offline (#497)

**Opened**: 2026-12-31

**Parts**: P6

**Journeys**: J-03 J-06

**Tags**:

**Tier**: T3

**Parent**: none

## Intent

Help a consumer decide which checks to repeat after a producer, tool,
platform or installed artifact changes. Preserve unrelated observations.

## Spec edits

| Level | ID | Edit | Note |
|-------|----|------|------|
| L2 | P6.B-06 | Add | Compare declared artifact dependencies offline. |

## Bounds

- C-01: holds: the consumer supplies exported metadata and its own dependency list.
- C-02: holds: read only explicit local JSON inputs.
- C-03: holds: never establish provenance, acceptance or authority from equality.
- Q-03: holds: show each affected check and the reason for repeating it.
- Others in scope: hold.

## Approach

Compare two snapshots against a trusted inventory of checks and dependencies.
Keep producer and installed identity separate; require explicit transformations
to bind input and output. Missing information leaves scope unresolved.

## Tasks

- [ ] T001 Distinguish changed, unknown and unrelated inputs; installed tests
- [ ] T002 Trace affected checks in a fresh offline reading after T001

## Checks

Preserve P6.I-01. No pin, installation, host, review or release action.

## Acceptance

| Item | Proves | Check | Attempts | Result |
|------|--------|-------|----------|--------|
| A1 | P6.B-06 | Installed synthetic artifact comparisons | 0 | NOT_RUN |
| A2 | P6.I-01 | Fresh reading of the offline report | 0 | NOT_RUN |

## State

**Step**: build
**Waiting on**: nothing
**Next**: Test exact, renamed, missing, transformed and divergent outputs.

Owner approved the plan within #497, subject to independent review and CI.
