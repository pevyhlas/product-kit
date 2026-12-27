# Change: Inventory reading effort in nested change documents (#471)

**Opened**: 2026-12-27

**Parts**: P6

**Journeys**: J-06

**Tags**: diagnostics

**Tier**: T3

**Parent**: none

## Intent

Show when a shorter record moves material into supporting files. Keep those
files separate from the authoritative change inventory and existing baselines.

## Spec edits

| Level | ID | Edit | Note |
|-------|----|------|------|
| L2 | P6.B-01 | Account for supporting documents on request | Information only |

## Bounds

- C-01, C-02, Q-02: hold. Use the existing local reading measure and Git.
- C-03: holds. Do not change project settings, baseline or approval.
- Q-01, Q-03: hold. Emit per-path data only for an inventory request.
- Others in scope: hold.

## Approach

Walk visible change directories without following links. Show each Markdown
file and count identical contents once in the folder total. Distinguish an
incomplete measurement from zero.

## Tasks

## Checks

Compare ordinary doctor and snapshot results before and after splitting
material. Cover wrapped lines, copies, moves, deletion and unreadable text.

## Acceptance

| Item | Proves | Check | Attempts | Result |
|------|--------|-------|----------|--------|
| A1 | P6.B-01 | Nested inventory and existing budget behavior | 1 | PASS |

Linux candidate based on 4a964bb: `tests/test_context_budget.sh` passed 117
assertions and `tests/test_diagnostics_inventory.sh` passed 16. An earlier
run interrupted by editing the test file was discarded.

## State

**Step**: review
**Waiting on**: independent review and branch publication
**Next**: Verify the committed candidate and supply evidence for #471.
