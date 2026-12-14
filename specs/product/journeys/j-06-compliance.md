# J-06 Check a change (hypothesis)

**Who**: reviewer and maintainer · **Area**: delivery · **Surfaces**: change, review and check results

## Intent

Decide whether a proposed change meets the product’s promises and the project’s
rules. Know what still prevents integration and who can resolve it.

## Scenario

1. Start from the agreed outcome, original requirements, design and applicable
   limits. Identify the work delivered and the independent review it needs.
2. Compare the change with those obligations, including anything it removes.
   In the [booking design](j-05-design.md), a successful switch test alone misses
   what happens to the original appointment if the new time disappears.
3. Ask for the missing case. If the original appointment survives and the customer
   sees that result, cite the revision, environment and run. If it disappears,
   report a broken promise even when every existing check is green.
4. Check for unresolved objections, owner restrictions and required results on the
   proposed revision. Report what is satisfied, missing, stale or failed and why.
   The authorized maintainer decides whether to proceed.

## Variations

- A local project supplies its own review and approval evidence. A connected
  project can also verify who approved which revision and which checks ran.
- A new review can change the verdict without changing the product. Refresh that
  evidence. A changed implementation needs evidence for the new revision.
- A scoped exception covers only what the owner explicitly allowed. An expired
  exception or an unresolved stop still prevents the affected action.

## Success

The team can distinguish a product defect from a missing test, an outstanding
approval or an unavailable result. It can name the next action without treating
any of them as proof that customers benefited.
