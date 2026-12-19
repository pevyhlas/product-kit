# Change: Keep long-term product direction stable as stage work advances (#460)

**Opened**: 2026-12-19

**Parts**: P1, P2

**Journeys**: J-01, J-02, J-03

**Tier**: T2

**Parent**: none

## Intent

An owner should be able to set direction once across stages. Completing a
small proof should not by itself require a new L0 edit and owner approval.

## Spec edits

P1.B-03 and P2.B-06: keep the current priority, reason, next proof and
deferrals together at the stage when Direction spans stages. R-08 still
applies. Preserve the existing stage form and all review floors.

## Bounds

- C-01, C-02, Q-02: hold: generic Markdown, portable offline readers.
- C-03, N-03: hold: no authority or automatic judgment of the owner's intent.
- Q-01, Q-03, N-01, N-02: hold: one summary, same limits, no progress copy.

## Approach

At 4718b6e only Next proof with Basis opts in. Recognize an alternative
five-field form in the same parser. Keep stage agreement separate from
proof placement. Show where to look for stage evidence without inferring it.

## Tasks

- [ ] T001 Support durable direction across authoring, doctor and status.

## Checks

Run installed Direction fixtures against both versions. Compare old stage
output and review the split and single-file guidance.

Pre-fix Linux at 4718b6e with new tests: 19 failed, 133 passed. The six
durable lines all counted as excess; status omitted the choice.

## Acceptance

| Item | Proves | Check | Attempts | Result |
|------|--------|-------|----------|--------|
| A1 | P2.B-06, Q-01 | Both forms, mixed and partial blocks, links and budgets | 0 | NOT_RUN |
| A2 | R-08, P1.B-03 | Stage evidence advances without editing Direction; basis changes still signal | 0 | NOT_RUN |
| A3 | Q-02, Q-03 | Compare stage output, focus, legacy text and installed guidance | 0 | NOT_RUN |

## State

**Step**: implementation
**Waiting on**: nothing
**Next**: Extend the shared parser and verify both forms.
**Authority**: Owner requested the Direction fix on 2026-12-19. No consumer policy change.
