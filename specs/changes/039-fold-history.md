# Change: Fold nine source history entries before the split-spec change lands (#492)

**Opened**: 2026-12-30

**Parts**: P2, P4

**Journeys**: J-02, J-03, J-04

**Tier**: T3

**Parent**: none

## Intent

Maintainers need room to close the split-spec change. Strict Doctor reports
compaction due at ten pending entries. Nine have already landed.

## Spec edits

| Level | ID | Edit | Note |
|-------|----|------|------|
| None | P2.I-02 | Maintain source history | Existing promises hold |

## Bounds

- C-01, C-02, C-03 hold: source history stays in Git. Review and approval stay separate.
- N-01, N-02, N-03 hold: no new procedure, task ledger or outcome claim.
- Q-01, Q-02, Q-03 hold: one portable Markdown log retains each original locator.

## Approach

Fold 029–036 and 038 on `62a36567` by date and full ID. Preserve earlier
rows and reserve numbers through 039. Keep 018 and 037 out of the log.
The split-spec PR owns 037. Leave the startup investigation in #363 open.

## Tasks

## Checks

On Linux at `ed0052f`, the nine rows matched their original closes and all
nine GitHub records matched Git. In isolated copies, adding the same 037
entry from #489 triggered the ten-close warning at `62a36567` and passed
strict Doctor after the fold. Reuse of 018 and 037–039 failed. The next
number was 040. The advisory reader reports `change-conflict` for a fold
across several entries. Review the history directly.

## Acceptance

| Item | Proves | Check | Attempts | Result |
|------|--------|-------|----------|--------|
| A1 | P2.I-02 | All 36 rows once, nine records recoverable, prior log intact | 1 | PASS |
| A2 | P2.B-02, P4.B-02 | Strict Doctor with and without 037, 91 self-host assertions, refuse reuse and allocate 040 | 1 | PASS |

[Recovery, Doctor, allocation and self-host results](https://github.com/pevyhlas/product-kit/issues/492#issuecomment-8232705451)

## State

**Step**: review
**Waiting on**: independent review
**Next**: Review the fold, then close and recheck the maintenance entry.
