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
- [ ] T002 Surface source changes and milestone signals without changing intent; T001; A2, A4–A6.
- [ ] T003 Reserve up to 20 additional reading lines for split Direction only; T001; A3, A4.

## Checks

Compare J-01 and J-03 with P1.I-02 and R-08. Unrelated work must still be possible.
No new invariant or quality. Check both layouts, limits and local installation.

## Acceptance

| Item | Proves | Check | Attempts | Result |
|------|--------|-------|----------|--------|
| A1 | R-08, Q-01 | Two-proposal walkthrough against governing sources, strict doctor and focused status | 2 | PASS |
| A2 | P2.B-06, Q-02 | Direction suite: changes, milestones, anchors, linked stages and legacy | 3 | PASS |
| A3 | Q-01 | Direction suite: split limits, wrapping and snapshot ratchet | 3 | PASS |
| A4 | Q-01, P2.B-06 | Legacy Basis prose: no projection, advisory or bonus | 1 | PASS |
| A5 | P2.B-06 | Annotated stages: both layouts accept matches and report conflicts | 1 | PASS |
| A6 | P2.B-06 | Last linked section: ignore only validated navigation | 1 | PASS |

Local evidence at 8eb3b13428d86cb69cd345dcc975b359ff26f141, Linux x86_64,
Bash 5.2.21, Git 2.43.0, GNU awk 5.2.1 (all exit 0):

- A1: The initial maker walkthrough missed the conflict between the example's
  deferral and N-01. Its conclusion is superseded.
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

Independent review 1 at 906b7c8da925979c100c3592c401876586b9008d: FAIL.
Baseline: A1 used the architecture trigger for routing. New cases A4–A6 exposed
false positives on legacy prose, stage notes and unrelated tracking changes.
See `independent-1-findings.md` in the follow-up package for the relayed findings.

Correction 1 at 246bcd41500069759677cdb7b91585ddecdbc501, same environment:

- A1: [Request service](../../examples/request-service/specs/product.md#direction):
  walk through checking progress before adding routing. J-01 and R-01 address
  missing updates. At Idea the owner confirms the journey and bet; fewer update
  requests is the MVP measure. C-01 defers routing; [N-01](../../examples/request-service/specs/product/non-goals.md#routing-and-analytics)
  says revisit when operators ask for it. Multiple teams trigger reconsideration
  of the service architecture (D-01) only. Maker walkthrough, not user research.
  Strict doctor passed; focused status linked the block.
- A4–A6 and regression controls: `bash tests/test_direction.sh` passed 116
  assertions, including a change to N-01 alone, legacy prose at 80 and 81 lines,
  genuine stage conflicts and malformed navigation. Navigation (830), lifecycle
  (166), script safety (99), context budget (102) and ShellCheck 0.11.0
  (`--exclude=SC1091`, all changed shell files) passed, exit 0.

## State

**Step**: review
**Waiting on**: independent design review and owner
**Next**: Recheck the corrections and full T3 change against #446.

014-current-direction, LOCAL_ONLY. User authorized local work and commits; leave open.
One of three corrective rounds used. Each of the four findings has one local fix attempt.
No holds or PR. Initial strict doctor found only the unfilled change scaffold.
Full suite, native macOS and independent reader outcomes unverified.
