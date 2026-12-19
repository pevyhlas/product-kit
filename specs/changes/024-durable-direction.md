# Change: Keep long-term product direction stable as stage work advances (#460)

**Opened**: 2026-12-19

**Parts**: P1, P2, P6

**Journeys**: J-01, J-02, J-03

**Tier**: T3

**Parent**: none

## Intent

An owner should be able to set direction once across stages. Completing a
small proof should not by itself require a new L0 edit and owner approval.

## Spec edits

P1.B-03 and P2.B-06: keep the current priority, reason, next proof and
deferrals together at the stage when Direction spans stages. R-08 still
applies. Preserve the existing stage form and all review floors.
P6.B-01 still applies to unfilled template prompts in either layout.

## Bounds

- C-01, C-02, Q-02: hold: generic Markdown, portable offline readers.
- C-03, N-03: hold: no authority or automatic judgment of the owner's intent.
- Q-01, Q-03, N-01, N-02: hold: one summary, same limits, no progress copy.

## Approach

At 4718b6e only Next proof with Basis opts in. Recognize an alternative
five-field form in the same parser. Keep stage agreement separate from
proof placement. Show where to look for stage evidence without inferring it.

## Tasks

No remaining implementation tasks.

## Checks

Pre-fix Linux at 4718b6e with new tests: 19 failed, 133 passed. The six
durable lines all counted as excess; status omitted the choice.

Linux at 7f9d0c4: 164 Direction assertions passed. The split template
offers durable choices; the combined template retains the stage example.
Both readers accept either form. With the new readers on a clean 4718b6e
fixture, text and JSON for both doctor and status matched byte for byte.
Strict doctor passed. Structural review raised T2 to T3 for part edits
without a delegated decision; the record now claims that floor.

Review found the generated placeholder catalog stale at e765167. The new
installed fixture reproduced four failures. Linux at 2e34aa5: the restored
lifecycle prompt and shared Direction catalog passed 1,070 doctor and 172
Direction assertions. Regeneration matches. Both templates are checked in
both layouts; the original stage example still gives identical output.

## Acceptance

| Item | Proves | Check | Attempts | Result |
|------|--------|-------|----------|--------|
| A1 | P2.B-06, Q-01 | Both forms, mixed and partial blocks, links and budgets above | 1 | PASS |
| A2 | R-08, P1.B-03 | Stage proof changes without editing Direction; basis changes still signal | 1 | PASS |
| A3 | Q-02, Q-03, P6.B-01 | Stage comparison, focus, legacy text and installed template checks | 2 | PASS |

## State

**Step**: review
**Waiting on**: independent re-review
**Next**: Verify the final revision and both installation profiles before publishing.
**Review fixes**: 1
**Authority**: Owner requested the Direction fix on 2026-12-19. No consumer policy change.
