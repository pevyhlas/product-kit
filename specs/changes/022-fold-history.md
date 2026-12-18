# Change: Fold nine source history entries before the tenth close (#448)

**Opened**: 2026-12-18

**Parts**: P2, P4

**Journeys**: J-02, J-03, J-04

**Tier**: T3

**Parent**: none

## Intent

The next close would fail strict validation. Keep every earlier review
recoverable for maintainers while making room for the remaining changes.

## Spec edits

| Level | ID | Edit | Note |
|-------|----|------|------|
| None | P2.I-02 | Scheduled history maintenance | No promise changes |

## Bounds

- C-01, C-02, C-03: hold: source history only; Git retains provenance, not approval.
- N-01, N-02, N-03: hold: no new process or claims about product value.
- Q-01, Q-02, Q-03: hold: one portable log preserves each row and review link.

## Approach

At `348e743`, fold 010–015 and 019–021 by date and ID. Keep all rows live.
Reserve numbers through 022 without marking 016–018 closed.

## Tasks

- [ ] T001 Consolidate the nine entries and preserve allocation and recovery (A1, A2).

## Checks

Compare original closes, reviewed records and the full log. Check allocation
in a disposable clone. The advisory source gate only supports one record's
history; review the fold directly (#356).

## Acceptance

| Item | Proves | Check | Attempts | Result |
|------|--------|-------|----------|--------|
| A1 | P2.I-02 | Nine exact rows and locators, prior log intact, GitHub records match Git | 0 | NOT_RUN |
| A2 | P2.B-02, P4.B-02 | Strict doctor, zero pending before close, reject 021 and allocate 023 | 0 | NOT_RUN |

## State

**Step**: T001
**Waiting on**: nothing
**Next**: Fold and verify before the tenth close.
