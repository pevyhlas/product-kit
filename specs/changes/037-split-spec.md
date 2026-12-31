# Change: Guide a growing project from one spec to linked files without losing intent or open work (#488)

**Opened**: 2026-12-29

**Parts**: P1, P2, P6

**Journeys**: J-01, J-02, J-04

**Tags**:

**Tier**: T3

**Parent**: none

## Intent

Maintainers outgrowing one file need to follow the same Direction and resume open
changes after moving the promises to linked pages. Keep the small form viable.

IN-897936c4b65e rev 1: owner selected “One correction (Recommended)” in
the maintainer conversation on 2026-12-31. Stop on ambiguous groups and
check references before confirmation. One extra A1 attempt (four total),
alongside A2's third. No change to Direction or approval requirements.

## Spec edits

| Level | ID | Edit | Note |
|-------|----|------|------|
| L2 | P1.B-04 | Add | Preview and verify a split under the existing R-01 and R-03 contracts. |

## Bounds

- C-01, C-02: holds: local project templates, Git and optional offline helper only.
- C-03: holds: explicit confirmation in a change; ordinary approvals remain.
- N-01, N-02, N-03: holds: move existing text; infer no new intent or delivery state.
- Q-01, Q-03: holds: linked summaries, preserved IDs and open-change links.
- Q-02: holds: native installed fixture with the shared readers.

<!-- For delegated delivery, see Delivery paths, Stays owner and Escalate if in workflows/review.md#approval-and-delegated-delivery. -->

## Approach

Use the existing product operation and Doctor budget hint. Map the single-file
template by heading and definition; compare the inventory and links before
retiring the original. Require a Git checkpoint for recovery. Keep independent
design review and the final owner gate for the new part contract.

## Tasks

### Alternatives for T001

The [review examples](https://github.com/pevyhlas/product-kit/pull/489#pullrequestreview-6567342651)
show that links can resolve to the wrong audience. A shared condition can
also become detached from a quality. Preview can miss a cross-page reference
that apply rejects. Which items a free-standing paragraph governs is unknown.

Prefer stopping before confirmation for ambiguous groups and checking link
coverage in preview. An existing Markdown parser can identify structure but
cannot infer who a rule applies to and would need a dependency decision.
Alternatively drop automatic application and guide a manual move instead;
this requires revisiting the proposed contract.

## Checks

Linux installed fixtures on the correction for ab67c651: 151 split and 55
spec-only assertions passed. The added cases first reproduced 26 failures.
Check explicit journey groups, rejection of shared prose, reference coverage
in memory, whitespace and cancellation rollback. Keep the prior failures
and validation of the closing revision with PR #489.

## Acceptance

| Item | Proves | Check | Attempts | Result |
|------|--------|-------|----------|--------|
| A1 | P1.B-04 | test_split_spec.sh: Direction and open work reach the right audience; sparse checkout, Doctor, repeat | 4 | PASS |
| A2 | P1.B-04 | test_split_spec.sh: small project, ambiguous group, separated reference, conflict and rollback | 3 | PASS |

## State

**Step**: review
**Waiting on**: nothing
**Next**: Verify the closing revision in CI and obtain design review and owner approval.

037-split-spec, [draft #489](https://github.com/pevyhlas/product-kit/pull/489).
T001: review fixes 2/3; A1 4/4, A2 3/3. No further attempts authorized.
Source delivery authorized subject to validation. Fresh independent
review and separate T3 owner approval required before merge. No release.
