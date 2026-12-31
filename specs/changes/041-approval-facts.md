# Change: Show the gate’s approval obligations and evidence in review JSON (#485)

**Opened**: 2026-12-31

**Parts**: P3 P5

**Journeys**: J-06

**Tags**:

**Tier**: T3

**Parent**: none

## Intent

Maintainers need to distinguish a missing approval from missing evidence
without duplicating trusted review policy in a client.

## Spec edits

| Level | ID | Edit | Note |
|-------|----|------|------|
| L2 | P3.B-04 | Add | Explain each approval requirement for the observed revision. |

## Bounds

- C-01: holds: use only synthetic review fixtures.
- C-02: holds: previews and local projects keep existing tool requirements.
- C-03: holds: report existing gate decisions after the final binding check.
- Others in scope: hold.

## Approach

Keep the gate and approval replay authoritative. Preserve their evidence and
project the tier minimum, any-of groups, path requirements and owner separately.

## Tasks

## Checks

The explanation supports J-06 and preserves P5.I-01. No new quality or invariant.

## Acceptance

| Item | Proves | Check | Attempts | Result |
|------|--------|-------|----------|--------|
| A1 | P3.B-04 | Review lenses and gate: role, alternatives, paths and carry | 2 | PASS |
| A2 | P5.I-01 | Owner scope, preview, objections and incomplete evidence | 2 | PASS |

## State

**Step**: review
**Waiting on**: hosted checks and independent design review
**Next**: Verify the closing head of 041-approval-facts.

The baseline missed 31 lens assertions. Initial gate and lens runs were
interrupted by edits to the running test files. The missing-tool fixture
also omitted od, which prevented reading the record. Counting those runs
as attempt one, the full reruns passed on 7bf9217: 1,264 gate assertions
and 424 lens assertions. The owner scope suite passed 96 assertions.

On Linux, 12 paired synthetic observations against 1524284 had identical
exit codes, text, diagnostics and prior JSON fields. A design review filled
the alternatives group but left code missing. An objection still blocked
after both T3 approvals. The preview, failed read and moved head all left
coverage unknown. No live consumer trial.

Owner approved #485 design and source delivery within scope subject to green
CI and independent review. No holds recorded. No release or rollout.
