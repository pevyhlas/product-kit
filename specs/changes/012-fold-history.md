# Change: Fold completed source changes before the tenth close (#440)

**Opened**: 2026-12-17

**Parts**: P2, P4

**Journeys**: J-02, J-03

**Tier**: T3

**Parent**: none

## Intent

The next close triggers the ten-change advisory and fails strict source
validation. Fold the nine integrated entries before concurrent deliveries.

## Spec edits

| Level | ID | Edit | Note |
|-------|----|------|------|
| None | P2.I-02 | Scheduled history maintenance | No promise changes |

## Bounds

- C-01, C-02, C-03: hold: source history only; local checks cannot approve it.
- N-01, N-02, N-03: hold: record outcomes without judging value.
- Q-01, Q-02, Q-03: hold: one portable log, original rows and review locators.

## Approach

Keep every row live. Reserve allocated numbers through 012. Changes 010 and
011 are independent and still unmerged. Do not mark them closed.

## Tasks

- [ ] T001 Fold integrated rows and verify recovery, allocation and strict doctor.

## Checks

## Acceptance

| Item | Proves | Check | Attempts | Result |
|------|--------|-------|----------|--------|
| A1 | P2.I-02 | Compare all rows with main and recover original records | 0 | NOT_RUN |
| A2 | P2.B-02 | Check compaction count, allocation and strict doctor | 0 | NOT_RUN |

## State

**Step**: delivery
**Waiting on**: nothing
**Next**: Verify the fold.
