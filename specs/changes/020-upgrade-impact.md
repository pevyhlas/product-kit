# Change: Show cumulative upgrade impact and prerequisites for selective uptake (#446)

**Opened**: 2026-12-18

**Parts**: P4

**Journeys**: J-04

**Tags**:

**Tier**: T3

**Parent**: none

## Intent

Maintainers weighing upkeep against benefit need to see what they would take on
by skipping releases, before disturbing a working installation (#446).

## Spec edits

| Level | ID | Edit | Note |
|-------|----|------|------|
| L2 | P4.B-07 | Add | Compare selected releases without changing the pin (R-05, R-13). |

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

P4.B-07 narrows the pre-upgrade choice in J-04. Check range boundaries, missing
evidence, both hosts and the existing installer’s ownership and recovery rules.

## Acceptance

| Item | Proves | Check | Attempts | Result |
|------|--------|-------|----------|--------|
| A1 | P4.B-07, R-13 | Source comparison, staying pinned, skipped releases and refusals | 2 | PASS |
| A2 | P4.B-07, P4.I-01, R-05 | Local and GitHub install jumps, overrides and interrupted recovery | 2 | PASS |

48aa739dd56c8a2288a4482353b5a94cba6330ef · Linux x86_64, Bash 5.2.21,
Git 2.43.0, offline, exit 0:

- A1/A2: `bash tests/test_upgrade_impact.sh` — PASS 51 assertions; includes a
  missing summary, a reserved heading, managed drift and an interrupted install.
- A2: `bash tests/test_upgrade_impact.sh --releases` — PASS 44 assertions.
  3.8.1 → 3.13.0 and 3.10.0 → 3.12.1 in both copy profiles. Installer drift
  preview followed by upgrade, local edits preserved, committed pin verified.
- `bash tests/test_doc_links.sh` — PASS 206; `bash tests/test_script_safety.sh` — PASS 99.
  No live host, native macOS, full suite or owner trial.

A1/A2 baseline: at 5d80c0e the added cases reproduced exit 0
for empty and CRLF adoption configuration in both profiles (3.10.0 → 3.12.1).
Correction at 9d4c537501c5ceeb304d94bb0ffb3fbba97e32cf, same environment:
validate present configuration with `verify_lf_file` before reading settings.
`bash tests/test_upgrade_impact.sh` — PASS 71, exit 0. All four cases now
refuse with repair guidance and preserve file bytes.

## State

**Step**: review
**Waiting on**: independent design review and owner
**Next**: Recheck the configuration refusal and jump evidence at this head.
LOCAL_ONLY on 020-upgrade-impact; local commits authorized, no PR or holds.
Initial structural check at 48aa739 required T3 for the standalone L2 change.
Raised the tier; no delegation claimed.
Configuration blocker: one fix attempt; independent recheck pending.
