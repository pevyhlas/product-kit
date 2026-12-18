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

## Checks

At `97b3419` on Linux, all nine rows matched the original closes and all
nine GitHub records matched local Git. A disposable clone passed the checks
below. Review the fold directly: the advisory gate expects one record (#356).

## Acceptance

| Item | Proves | Check | Attempts | Result |
|------|--------|-------|----------|--------|
| A1 | P2.I-02 | Nine exact rows and locators, prior log intact, GitHub records match Git | 1 | PASS |
| A2 | P2.B-02, P4.B-02 | Strict doctor, zero pending before close, reject 021 and allocate 023 | 1 | PASS |

## State

**Step**: review
**Waiting on**: independent review
**Next**: Verify the fold, then close and check the new entry.
