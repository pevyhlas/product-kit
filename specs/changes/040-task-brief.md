# Change: Prepare an offline brief for a pinned implementation task before a PR exists (#484)

**Opened**: 2026-12-31

**Parts**: P2

**Journeys**: J-02

**Tags**:

**Tier**: T3

**Parent**: none

## Intent

Before a PR exists, a contributor needs to recover one assignment, its limits
and its evidence gaps from the same commit as the maintainer.

## Spec edits

| Level | ID | Edit | Note |
|-------|----|------|------|
| L2 | P2.B-07 | Add | Offline task brief for R-03; preserve hosted assignments. |

## Bounds

- C-01: holds: synthetic fixtures and project-relative sources only.
- C-02: holds: local object reads with the existing optional Python reader.
- C-03: holds: quote recorded claims; never infer permission from them.
- Q-03: holds: one digest covers the task and its source context.
- Others in scope: hold.

## Approach

Use the shared record grammar and a full commit ID. Bind the selected line,
record sections, parent and recorded stops to the same tree. Keep gaps visible.

## Tasks

## Checks

The new behavior supports J-02 and R-03. No new quality or invariant.

## Acceptance

| Item | Proves | Check | Attempts | Result |
|------|--------|-------|----------|--------|
| A1 | P2.B-07 | Installed record signals: repeatability, selection, pins and stops | 1 | PASS |
| A2 | R-03 | Recover the assignment and limits from the brief; existing PR route | 1 | PASS |

## State

**Step**: review
**Waiting on**: nothing
**Next**: Full validation and fresh independent design review on the closing revision.

Linux, reader blob a937b30a9f65c07ddabdef2801efaf887b7db52a:
test_record_signals.sh passed 54 assertions. The baseline lacked task-brief.
At c49dacd, a clean host-none installation reproduced the synthetic brief
byte for byte. It shows T003 after T002, H-1 still in force and two attempts
with a failed check. Existing test_review_lenses.sh passed 391 assertions.
Verify fresh-reader understanding during independent review. Live use unknown.

Owner approved #484 design and source delivery, conditional on additive scope,
green CI and independent review. No holds recorded. No release or rollout.
