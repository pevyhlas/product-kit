# Change: Preserve reviewer identity when selecting a reading order

**Opened**: 2026-12-27

**Parts**: P3

**Journeys**: J-02

**Tags**: review, navigation

**Tier**: T3

**Parent**: none

## Intent

Two independent reviewers can use the same test-first reading order without
renaming either assignment or confusing their prior findings (#466).

## Spec edits

| Level | ID | Edit | Note |
|-------|----|------|------|
| L2 | P3.B-02 | Separate reading order from assignment | Preserve full evidence |

## Bounds

- C-01, C-02: holds. Generic caller options work locally with existing tools.
- C-03: holds. Only the original assignment can match a prior report.
- Q-01, Q-03: holds. Explain the chosen order within the existing view.
- Q-02: holds. Keep portable shell arrays and the existing Python helper.
- Others in scope: hold.

## Approach

Validate mappings before allocation. Rank suggestions with the selected
profile. Keep lens names unchanged in artifacts, events and policy inputs.

## Tasks

## Checks

Run the package suite, source checks and an installed consumer probe. Verify
the default route still works and two assigned views cannot share prior proof.

## Acceptance

| Item | Proves | Check | Attempts | Result |
|------|--------|-------|----------|--------|
| A1 | P3.B-02 | Shared ordering, retained sections and refusal before allocation | 1 | PASS |
| A2 | P3.B-01, P3.I-01 | Full patch and scoped prior matching | 1 | PASS |

Local Linux, source candidate based on 4a964bb: `bash tests/test_review_package.sh`
passed 214 assertions. Independent review and hosted checks remain outstanding.

## State

**Step**: review
**Waiting on**: independent review and branch publication
**Next**: Verify the committed candidate and supply evidence for #466.
