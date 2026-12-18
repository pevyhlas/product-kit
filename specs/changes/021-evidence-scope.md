# Change: Reuse scoped proof across obligations (#446)

**Opened**: 2026-12-18
**Parts**: P3, P6
**Journeys**: J-06
**Tags**: evidence
**Tier**: T3
**Parent**: none

## Intent

Projects with several obligations for one control need to find the original
proof once and see when its context no longer matches.

## Spec edits

| Level | ID | Edit | Note |
|-------|----|------|------|
| L2 | P6.B-04 | Compare evidence scope under R-11 | No change to owner authority |

## Bounds

- C-01: holds: project-specific duties and retention stay with the consumer.
- C-02: holds: optional local diagnostic, no host access.
- C-03: holds: report gaps only; no clearance, review or approval.
- Q-01, Q-03: holds: group by control, no second manual ledger.
- Others in scope: hold.

## Approach

Compare the consumer's approved applicability map with exported evidence
references, one scope and revision at a time. Never interpret a missing
scope as an empty obligation set. References are inert, not proof by themselves.

## Tasks

- [ ] T001 Find shared evidence and surface missing, changed and stale context.

## Checks

Compare exact, missing and conflicting inputs in a local installation. Verify
that neither an expiry nor an unrecognized scope can silently reuse evidence.

## Acceptance

| Item | Proves | Check | Attempts | Result |
|------|--------|-------|----------|--------|
| A1 | P6.B-04, R-11 | `tests/test_evidence_scope.sh` | 1 | PASS |

At a2c00aa, local Linux fixtures passed (25 assertions). One switch test
covers two promises; changing scope, head, date or policy prevents reuse.
CI planning passed 462 assertions. Live source retrieval is the project's job.
Review follow-up: isolated an unlisted scope matching its own index, still
rejected. All 27 assertions passed with the additional regression.

## State

**Step**: review
**Waiting on**: independent review
**Next**: compare scope boundaries with the acceptance examples before close.
