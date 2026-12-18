# Change: Make current direction visible and prompt reconsideration when its basis changes (#446)

**Opened**: 2026-12-18

**Parts**: P1, P2

**Journeys**: J-01, J-03

**Tier**: T3

**Parent**: none

## Intent

Help a new contributor choose the next proposal and notice a reason to reconsider it.
Source: owner, 2026-12-18, #446 direction conversation (verbatim session relay):
“New change is to add direction visible directly - this needs to be then kept current.”
Additional #446 request, 2026-12-18: reserve up to 20 reading lines for Direction
alone in split product summaries; preserve the 80-line allowance for everything else.

## Spec edits

| Level | ID | Edit | Note |
|-------|----|------|------|
| L0 | R-08 | clarify | Show the current choice, reason and next proof together. |
| L2 | P2.B-06 | add | Distinguish changed basis, missing evidence and judgment. |

## Bounds

- C-01, C-02: hold: project-owned summary and offline local references only.
- C-03, N-03: hold: signals prompt review, never grant authority or choose priorities.
- N-01, N-02: hold: cite sources; no second plan or execution ledger.
- Q-01, Q-03: hold: short overview, focused link, no periodic reconfirmation.
- Q-02: holds: shared portable readers and native suite coverage.
- Others in scope: hold.

## Approach

At 4f7807385e52a7b56434da3432df82461ed92d52, R-08 spans several pages.
Use D-01, D-02 and D-04: compare linked sections with local Git instead of dating
reviews or treating unrelated edits as priority changes. No migration for existing specs.

## Tasks

- [ ] T001 Expose the owner's choice and reconciliation triggers; A1.
- [ ] T002 Surface source changes and milestone signals without changing intent; T001; A2.
- [ ] T003 Reserve up to 20 additional reading lines for split Direction only; T001; A3.

## Checks

Compare J-01 and J-03 with P1.I-02 and R-08. Unrelated work must still be possible.
No new invariant or quality. Check both layouts, limits and local installation.

## Acceptance

| Item | Proves | Check | Attempts | Result |
|------|--------|-------|----------|--------|
| A1 | R-08, Q-01 | Two-proposal walkthrough, strict doctor and focused status | 0 | NOT_RUN |
| A2 | P2.B-06, Q-02 | Direction suite: reversal, completion, expiry, moved anchors, unrelated edits and legacy | 0 | NOT_RUN |
| A3 | Q-01 | Direction suite: split limits, wrapping and snapshot ratchet | 0 | NOT_RUN |

## State

**Step**: build
**Waiting on**: nothing
**Next**: Implement and verify the direction summary before independent review.

014-current-direction, LOCAL_ONLY. User authorized local work and commits; leave open.
No holds or PR. Initial strict doctor found only the unfilled change scaffold.
