# Change: Fold nine source history entries before the next review change (#480)

**Opened**: 2026-12-28

**Parts**: P2, P4

**Journeys**: J-02, J-03, J-04

**Tier**: T3

**Parent**: none

## Intent

Maintainers need room for the next close without losing the history of the
nine changes already integrated. A tenth pending close fails strict Doctor.

## Spec edits

| Level | ID | Edit | Note |
|-------|----|------|------|
| None | P2.I-02 | Scheduled history maintenance | No promise changes |

## Bounds

- C-01, C-02, C-03: hold. Only source history changes. Git preserves records locally, independently of approval.
- N-01, N-02, N-03: hold. No new procedures, tracker or outcome claims.
- Q-01, Q-02, Q-03: hold. Keep one readable log with every original locator.

## Approach

Fold 016, 017 and 022–028 at `dad164d` by date and ID. Keep the prior log
intact and reserve through 033. Leave 018 and the active 029–032 out of the log.

## Tasks

- [ ] T001 Fold the nine entries and verify recovery and allocation.

## Checks

Compare every moved row with the original close and each referenced record
with GitHub. Test allocation in a disposable clone. Run the self-host suite.

## Acceptance

| Item | Proves | Check | Attempts | Result |
|------|--------|-------|----------|--------|
| A1 | P2.I-02 | All 27 rows once, nine records recoverable, prior log intact | 0 | NOT_RUN |
| A2 | P2.B-02, P4.B-02 | Strict Doctor, self-host, reject reuse of 028 and allocate 034 | 0 | NOT_RUN |

## State

**Step**: implement
**Waiting on**: nothing
**Next**: Verify the fold before closing the maintenance record.
