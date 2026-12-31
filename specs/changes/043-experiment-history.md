# Change: Keep iterative changes short and recover the next action after experiments (#495)

**Opened**: 2026-12-31

**Parts**: P2

**Journeys**: J-02 J-03

**Tags**:

**Tier**: T3

**Parent**: none

## Intent

Help a returning contributor see the selected approach and remaining work
after a series of trials without replaying the conversation.

## Spec edits

| Level | ID | Edit | Note |
|-------|----|------|------|
| L2 | P2.B-03 | Edit | Recover the latest result and explain a reversal. |

## Bounds

- C-01: holds: use synthetic experiments for the local reading trial.
- C-02: holds: keep durable local evidence available without a host.
- C-03: holds: a reversal preserves attempts and owner restrictions.
- Q-01: holds: put the experiment history outside the active record.
- Q-03: holds: count the extra reading needed to resume.
- Others in scope: hold.

## Approach

Use the existing State and evidence links. Keep the outcome, unresolved
questions and constraints live. No new required file or parser.

## Tasks

- [ ] T001 Recover the selected approach after a reversal; local reading trial

## Checks

P2.B-03 serves R-03 and R-04. Preserve P2.I-02 and authority. No new invariant.

## Acceptance

| Item | Proves | Check | Attempts | Result |
|------|--------|-------|----------|--------|
| A1 | P2.B-03 | Installed playbooks and local focused status after three trials | 1 | PASS |
| A2 | P2.I-02 | Fresh reader compares obligations, reversal and reading cost | 1 | FAIL |

## State

**Step**: build
**Waiting on**: nothing
**Next**: Repeat the trial with controls and the original decision preserved.

On Linux at f0d439b, 167 workflow assertions passed. In a host-none trial
the fresh reader recovered both tasks, the failed check, one remaining
attempt, the reversal and the pilot hold from 30 lines including expansion.
The history omitted the original allocation, dates and some controls.
Keep those details and direct run links in the next comparison.

The owner approved #495 within the plan, subject to independent review
and green CI. No release or adoption change.
