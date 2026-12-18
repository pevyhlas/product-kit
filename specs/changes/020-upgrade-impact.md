# Change: Show cumulative upgrade impact and prerequisites for selective uptake (#446)

**Opened**: 2026-12-18

**Parts**: P4

**Journeys**: J-04

**Tags**:

**Tier**: T2

**Parent**: none

## Intent

Maintainers weighing upkeep against benefit need to see what they would take on
by skipping releases, before disturbing a working installation (#446).

## Spec edits

| Level | ID | Edit | Note |
|-------|----|------|------|
| L2 | P4.B-06 | Add | Compare selected releases without changing the pin (R-05, R-13). |

## Bounds

- C-01, C-02: hold. Use generic local release notes and the project's manifest, offline.
- C-03, N-03: hold. A preview grants no approval; the owner chooses whether to move.
- N-01, N-02: hold. Keep mechanics in tests, release detail in the changelog.
- Q-01, Q-03: hold. Show only crossed releases and the next checks or blocker.
- Q-02: holds. Use the existing portable installer readers and native test plan.

## Approach

At 4f78073 the installer compares files, not release consequences. Keep that
preview for the chosen source. Offer a separate read-only comparison from a
trusted kit checkout so even projects on older pins can plan without installing.

## Tasks

- [ ] T001 Compare selected pins, identify prerequisites and preserve local choices; upgrade impact checks.

## Checks

P4.B-06 narrows the pre-upgrade choice in J-04. Check range boundaries, missing
evidence, both hosts and the existing installer’s ownership and recovery rules.
## Acceptance

| Item | Proves | Check | Attempts | Result |
|------|--------|-------|----------|--------|
| A1 | P4.B-06, R-13 | Source comparison, staying pinned, skipped releases and refusals | 0 | NOT_RUN |
| A2 | P4.B-06, P4.I-01, R-05 | Local and GitHub install jumps, overrides and interrupted recovery | 0 | NOT_RUN |

## State

**Step**: building
**Waiting on**: nothing
**Next**: Exercise the comparison and selected upgrades before independent review.
Local changes and commits only on 020-upgrade-impact; no PR or holds.
