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

## Checks

At `2aad55d` on Linux, all nine rows matched the original closes byte for
byte. Each linked record on GitHub matched Git. In disposable clones, adding
the same pending 029 entry triggered the ten-close diagnostic on `dad164d`
and passed strict Doctor after the fold. No simulated row belongs in this PR.
Check the fold directly: the advisory reader expects one change's history.

## Acceptance

| Item | Proves | Check | Attempts | Result |
|------|--------|-------|----------|--------|
| A1 | P2.I-02 | All 27 rows once, nine records recoverable, prior log intact | 1 | PASS |
| A2 | P2.B-02, P4.B-02 | Strict Doctor, 91 self-host assertions, reject 028 and allocate 034 | 1 | PASS |

## State

**Step**: review
**Waiting on**: independent review
**Next**: Review the fold, then close and recheck the maintenance entry.
