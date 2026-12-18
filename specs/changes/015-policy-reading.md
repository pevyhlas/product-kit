# Change: Preview trusted operation-specific reading alongside full policy review (#446)

**Opened**: 2026-12-18

**Parts**: P3, P4, P7

**Journeys**: J-06, J-04

**Tier**: T3

**Parent**: none

## Intent

Owner direction (2026-12-18, #446 step 2 handoff): reduce mandatory reading,
especially for reviews. First compare a proposed reading order with full review.
Shorter mandatory reading needs a separate policy decision.

## Spec edits

| Level | ID | Edit | Note |
|-------|----|------|------|
| L2 | P3.B-02 | Change | Explain a whole-file comparison while preserving full obligations. |

## Bounds

- C-01, C-02, Q-02: hold; project-owned pins, local Git and optional Python.
- C-03: holds; trusted policy only, no approval or gate changes.
- Q-01, Q-03: hold; one optional package view with reasons and source pointers.
- N-01, N-02, N-03: hold; fixtures define mechanics, independent readers judge misses and value.

## Approach

At 4f78073 use the existing binding list and focused package rather than
working-tree keywords. Combine trusted path effects with the coordinator's
assessment of indirect effects and all assigned concerns. Default to full.

## Checks

P7.I-01, P3.I-01, P3.I-02 and P6.B-01 hold: same pins, tier routing,
independent verdicts and gate behavior. Check focused packages, adoption and dispatch.

## Acceptance

| Item | Proves | Check | Attempts | Result |
|------|--------|-------|----------|--------|
| A1 | P3.B-02 | Compare reasons, bytes, full sources and a planted blocker across changed triggers | 1 | PASS |
| A2 | P4.B-01 | Reject drift; use full policy for proposals and uncertain coverage | 2 | PASS |

At 674d383 on Linux x86_64, Bash 5.2, Git 2.43, Python 3.12, local `bash tests/`
suites exited 0: `test_review_package.sh` (183 assertions), `test_review_lenses.sh`
(350, simulated host), `test_binding_policies.sh` (172, disposable installs).
ShellCheck 0.11.0 passed on changed shell files. A2 includes an earlier
duplicate-key fixture correction.
The misplaced blocker was deferred in preview but required in full. Source
package at c3b3aa8, test lens, unknown effects: no trusted map, 6,039/6,039 bytes.
No independent trial or observed saving yet.

## State

**Step**: review
**Waiting on**: independent design review and owner approval
**Next**: Recheck all four findings against the follow-up package and attached verification.

LOCAL_ONLY on 015-policy-reading; user authorized implementation and local commits only.
No holds or PR. Initial strict doctor found the unfilled change scaffold.
Structural check at 0a598bd required T3 for the part edit without a delegated
delivery link. Raised to T3 for review (one classification correction).
Independent round 1 at 6d13650 found a candidate-selected host, missing
governance paths and report-dependent coverage of reverted parts. Fix round
1 of 3 addresses each and clarifies source validation limits.
