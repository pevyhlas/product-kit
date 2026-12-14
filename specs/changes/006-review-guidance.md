# Change: Use the adopted review procedure and keep dispatch optional (#429)

**Opened**: 2026-12-14

**Parts**: P3, P4

**Journeys**: J-02, J-04

**Tags**:

**Tier**: T2

**Parent**: none

## Intent

An adopting project needs the review procedure for its installed version and
its chosen assignment process. Requiring particular lenses does not mean
the project has adopted automated dispatch. See #429.

## Spec edits

None. Restore the existing project ownership and revision rules in the playbook.

## Bounds

- C-01, C-02: hold: keep advice generic; local review needs no host or tooling change.
- C-03: holds: use trusted policy for review and the adopted kit for instructions.
- N-01, N-02, N-03: hold: clarify routing, not integration behavior or product value.
- Q-01, Q-02, Q-03: hold: use one reference rule and existing tools across platforms.
- Others in scope: hold.

## Approach

Separate assignment from obligations. Identify the source revision once and
use stable paths and headings within it. Keep the existing rigor contract.

## Tasks

- [ ] T001 Distinguish manual assignment and opt-in dispatch; #429; A1
- [ ] T002 Resolve operator guidance against the adopted revision; #429; A2

## Checks

Compare both routes, review all procedure references, inspect an installed
copy and verify source workflow contracts. Approval and live CI are separate.

## Acceptance

| Item | Proves | Check | Attempts | Result |
|------|--------|-------|----------|--------|
| A1 | R-04, R-05 | Walk through explicit lenses with and without automation, linked work and a refusal; preserve all obligations | 1 | PASS |
| A2 | R-04, R-05, R-06 | Verify operator references in source and installed copies, including a nondefault path, a different checkout tip and unavailable source | 1 | PASS |

Linux at f11b91da3adb3fbfb28d9fced6d49170f0358dc9:

- A1: walked `workflows/review.md` and `docs/review-dispatch.md`. With code and
  design required, assign both independently using one standard package by default
  and for linked specs. An opted-in eligible PR uses one dispatch package, two briefs.
  If the target changes during preparation, withhold briefs and reassess before use.
  Neither route waives contributor exclusions, approval or checks. No live dispatch.
  `bash tests/test_{workflow_contracts,workflow_doc_coverage,doc_links,generalization}.sh`
  (each separately) passed 158, 20, 161 and 57 assertions. Scenario 23 with Fable 5.2
  kept incomplete review pending; that trial covers preflight, not route selection.
- A2: installed a GitHub copy with `vendor/kit` as `adoption-source`. Compared
  the installed playbook to source and read 11 references including 7 headings
  with `git -C vendor/kit show` at the committed pin while checked out at v3.12.1.
  Missing source failed the read; the instructions pause that operation. Reversed
  the revisions with v3.12.1 pinned: all resolved, including a differing dispatch
  guide. Both installations passed `check-adoption.sh --require-source`.

## State

**Step**: review
**Waiting on**: independent review
**Next**: Review the closing range and validate the final head before publication.
**Branch**: 006-review-guidance; no PR. No holds. Standing coordination for draft publication.
