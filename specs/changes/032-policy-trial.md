# Change: Compare policy suggestions with full review obligations (#472)

**Opened**: 2026-12-27

**Parts**: P3

**Journeys**: J-06

**Tags**: review

**Tier**: T3

**Parent**: none

## Intent

Expose a misplaced blocking rule that a shorter reading suggestion could
hide. Compare two layouts while keeping every original mandatory.

## Spec edits

| Level | ID | Edit | Note |
|-------|----|------|------|
| L2 | P3.B-02 | Compare visibility and expansion cost | Keep human judgment separate |

## Bounds

- C-01, C-02, Q-02: hold. Generic offline fixture using existing test tools.
- C-03: holds. The trial cannot remove mandatory reading or permit integration.
- Q-01, Q-03: hold. Document a repeatable comparison without transcripts.
- Others in scope: hold.

## Approach

Fix the expected rule and edit in the test. Move the rule from a deferred
procedure to universal guidance, preserving full material. Compare distinct
bytes and omissions before expansion, after expansion and on fallback.

## Tasks

## Checks

Exercise the binding-policy suite, including changed lenses, a follow-up,
proposed rules and missing context. A reader trial requires separate evidence.

## Acceptance

| Item | Proves | Check | Attempts | Result |
|------|--------|-------|----------|--------|
| A1 | P3.B-02 | Paired reading map fixture | 1 | PASS |

Linux candidate based on 4a964bb: `tests/test_binding_policies.sh` passed
185 assertions. The mixed layout hid the planted rule in the simulation.
The separated layout exposed it with the same full byte count. This tests
rule visibility only. Actual reader decisions and effort remain unmeasured.

## State

**Step**: review
**Waiting on**: independent review and branch publication
**Next**: Verify the committed candidate and supply evidence for #472.
