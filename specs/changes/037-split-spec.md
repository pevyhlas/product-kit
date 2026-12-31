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

IN-6b259223dcdd rev 1: owner selected “One final correction (Recommended)”
in the maintainer conversation on 2026-12-31. Link separated pages under
the original heading, check rendered anchors before confirmation and repeat
validation and independent review. A1 five total, A2 four total, fix 3/3.

IN-1c6ace4ba9b8 rev 1: owner selected “Repair invocation (Recommended)”
in the maintainer conversation on 2026-12-31. One additional correction
limited to passing a valid directory to the reader. A1 six total, A2 five
total, fix 4/4. Repeat validation and independent review.

IN-7de2fa8da310 rev 1: owner selected “Guard ambiguous headings (Recommended)”
in the maintainer conversation on 2026-12-31. Grant one more correction
(five total, A1 seven total, A2 six total). Stop before confirmation when
anchors are uncertain, keep manual mapping, add regression tests, and repeat
validation and independent review. No new runtime dependency.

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

The [review of 79342ad](https://github.com/pevyhlas/product-kit/pull/489#pullrequestreview-6574001026)
found a custom title containing `&#83;upport` renders as `Support`. It takes
the moved rule's anchor. Doctor passes but the link opens the page title.
The installed tests passed without this case. Which other forms of inline
markup change the rendered destination is unknown.

The helper now requires plain headings before confirmation, including
generated titles. Manual mapping remains available. A full
Markdown renderer would add a dependency and still need platform-specific
anchor rules. Alternatively pause automatic splitting and keep single-file
specs until the owner revisits the supported heading syntax.

The third correction printed both new links but passed a missing root to
the heading reader's subprocess. The installed suite stopped with 11 failed
assertions and 101 passes. The authorized repair supplies a valid working
directory for the stdin reader.
The installed Markdown reader already handles stdin. A separate rendering
library would add a dependency and still need a working invocation.
Alternatively leave automatic migration blocked and proceed with #494.

The [next review](https://github.com/pevyhlas/product-kit/pull/489#pullrequestreview-6568361860)
confirmed the prior fixes. A link to a combined section can still lose access
to the quality it described. A generated title can collide with an existing
anchor after preview. A link label alone cannot identify the intended item.

Prefer linking every separated destination from the original heading and
checking rendered anchors before confirmation. A Markdown renderer could
detect duplicate anchors but cannot infer link intent. Alternatively decline
these combined-section links and require manual mapping before migration.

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

The installed cases reproduced 12 failures on the previous implementation.
After the reader repair, Linux passed 174 split and 55 spec-only assertions.
Check both combined headings, journey and index collisions, reference coverage,
whitespace and cancellation rollback. Retain all previous failures with PR #489.

The first template fixture stopped at a malformed table boundary. Moving
the rule below the table reproduced the unsafe plan on 79342ad (28 failed,
217 passed). The corrected helper passed all 245 assertions, including the
open change, entities, links, comments, HTML, nested headings and generated
journey titles. Spec-only passed 55 assertions. No live consumer trial.

## Acceptance

| Item | Proves | Check | Attempts | Result |
|------|--------|-------|----------|--------|
| A1 | P1.B-04 | test_split_spec.sh: open changes reach journeys and both halves of combined sections, Doctor, repeat | 7 | PASS |
| A2 | P1.B-04 | test_split_spec.sh: small project, ambiguity, duplicate headings, references, conflict and rollback | 6 | PASS |

## State

**Step**: review
**Waiting on**: nothing
**Next**: Repeat full validation and independent design review on the closing revision.

037-split-spec, [draft #489](https://github.com/pevyhlas/product-kit/pull/489).
T001: review fixes 5/5; A1 7/7, A2 6/6. No further corrections authorized.
The owner approved the planned T3 scope subject to green CI and independent
review. Prior review failed on 69f4a755 and 79342ad. No release.
