# Change: Share change-record reading across status, focused selection and offline handoffs (#504)

**Opened**: 2027-01-02

**Parts**: P2

**Journeys**: J-02, J-03

**Tags**:

**Tier**: T3

**Parent**: none

## Intent

Maintainers need consistent answers when they select a section and check
progress. An empty table with column alignment currently counts as work.

## Spec edits

| Level | ID | Edit | Note |
|-------|----|------|------|
| L2 | P2.B-03 | Clarify | Shared reading of recorded work and its source. |

## Bounds

- C-01: holds: synthetic checks only.
- C-02: holds: Bash 3.2 and portable awk. Read snapshots offline.
- C-03: holds: facts alone grant no authority. Keep policy separate.
- Q-02: holds: use existing installed libraries in both host modes.
- Others in scope: hold.

## Approach

Use the existing spec library for source lines, headings, tables, metadata,
tasks, progress and holds. Share the focused selector and cell grammar.
Expose both carrier and decision facts where their established scopes differ.
Leave selection policy to each caller. Never execute input from the snapshot.

## Tasks

- [ ] T001 Share record facts and correct status counts.
- [ ] T002 Compare consumers on common installed examples.

## Checks

## Acceptance

| Item | Proves | Check | Attempts | Result |
|------|--------|-------|----------|--------|
| A1 | P2.B-03 | Installed status and focused reading agree on empty and real checks | 0 | NOT_RUN |
| A2 | Q-02 | Compare snapshot facts with the installed readers offline in both modes | 0 | NOT_RUN |

## State

**Step**: implementation
**Waiting on**: nothing
**Next**: Compare projections before integrating the task brief.

Owner requested the shared reader on 2027-01-02. Prerequisite for #484.
Its 18/18 failed attempts remain recorded separately. No release decision.
