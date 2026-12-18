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
| A1 | R-08, Q-01 | Two-proposal walkthrough, strict doctor and focused status | 1 | PASS |
| A2 | P2.B-06, Q-02 | Direction suite: changes, milestones, anchors, linked stages and legacy | 3 | PASS |
| A3 | Q-01 | Direction suite: split limits, wrapping and snapshot ratchet | 3 | PASS |

Local evidence at 8eb3b13428d86cb69cd345dcc975b359ff26f141, Linux x86_64,
Bash 5.2.21, Git 2.43.0, GNU awk 5.2.1 (all exit 0):

- A1: [Request service](../../examples/request-service/specs/product.md#direction):
  walk through checking progress before adding routing. Requesters lack updates;
  revisit routing when multiple teams handle requests. Maker walkthrough only.
  `dev status --checkout-only` led with Direction, inputs unchanged since this commit;
  `--focus 014-current-direction` linked the block. `dev doctor --checkout-only --strict`
  passed with zero excess.
- A2/A3: `bash tests/test_direction.sh` passed 76 assertions including source/installed
  parity, missing history, controls for literal and duplicate headings, and ratchet deltas.
  Initial fixture setup deleted a tracked record and combined incompatible doctor options;
  corrected the fixture before measuring.

Coordinator follow-up before independent review, same environment: linked stage labels
were read with brackets, costing the Direction allowance; two literal fences raised
SC2016. The first correction exposed an unknown baseline when restoring a split summary.
At f4b48ccfa7ce905f5d93325fe5eeb717cdcdaae6 the direction suite passed 87 assertions,
including custom linked labels, mismatches and 80 + 20 reading lines. Lifecycle (166),
script safety (99) and ShellCheck 0.11.0 on changed shell files also passed (exit 0).

## State

**Step**: review
**Waiting on**: independent design review and owner
**Next**: Review the open T3 change at the handoff head against #446.

014-current-direction, LOCAL_ONLY. User authorized local work and commits; leave open.
No holds or PR. Initial strict doctor found only the unfilled change scaffold.
Full suite, native macOS and independent reader outcomes unverified.
