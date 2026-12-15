# J-04 Adopt and maintain (hypothesis)

**Who**: product owner and maintainer · **Area**: adoption · **Surfaces**: spec and agent

## Should we adopt Product-Kit?

- **Try it** if new contributors or agents keep reopening settled decisions.
- **Skip it** for one-off work or when a brief and tests already suffice.
- **Wait** if nobody can resolve conflicting goals.

| Problem | What you get | What it costs |
|---|---|---|
| Repeated explanations | [Customer promises and reasons](j-01-direction.md) | Owner corrects assumptions |
| Parts disagree | [A design showing who owns each outcome](j-05-design.md) | Teams resolve gaps |
| Handoffs lose context | [Next action and evidence](j-02-delivery.md) | Contributors update and review the spec |
| Unclear payoff | [A decision to revisit](j-03-learning.md) | Someone observes real use |

## Try one decision

Ask two new readers, one with today’s notes and one with the proposed spec:
“[Can we cancel the old booking before finding a replacement?](j-01-direction.md#example)”
Who spots the risk without help? Keep the kit if the time saved on explanations
and rework justifies the cost of upkeep, review and agent use.

[Start small](../../../docs/adoption.md) · [Choose review and CI separately](../../../docs/choose-review-and-ci.md)

## Scenario

1. Start with an idea or an existing product. Keep useful existing documents and
   identify gaps or contradictory descriptions. Choose the tools the team uses
   and whether it needs hosted review. Inspect what installation would change.
2. Name the owner, permitted actions, available skills and reviewers. Choose how
   much review is required, which checks matter and what would block delivery.
3. Try one journey. Can the team find the relevant design, tell which rules apply
   and explain what would happen if a required check were missing?
4. Before changing settings or upgrading, assess the effect on work in progress.
   Resolve drift without overwriting local decisions. Verify the committed
   installation against the selected source.

## Variations

In a distributed project the team needs one answer about product direction and
an explicit owner for each part. Each participating project keeps its own approval
rules. Product-Kit contributors use the kit directly from source and check the
ordinary installation separately. An unavailable source or unsupported setup
calls for a diagnosis, not a success claim.

## Success

The owner can explain the choice to adopt, defer or decline and what would change it.
After adoption, another checkout can recover the implementation and the same intent.
The project can keep its Markdown and history even if it stops using the toolkit.
