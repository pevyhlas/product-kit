# J-04 Adopt and maintain (hypothesis)

**Who**: project maintainer · **Area**: tooling · **Surfaces**: checkout and agent harness

## Intent

Use the workflow in a real project without surrendering local policy or product knowledge.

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

Another checkout can recover the chosen implementation and read the same project intent.
The project can keep its Markdown and history even if it stops using the toolkit.
