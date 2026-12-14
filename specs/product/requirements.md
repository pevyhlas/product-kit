# Requirements

## Understanding the product

- **R-07 Connect problems to parts** (hypothesis): a reader can follow a customer’s
  problem through a journey and its promises to the parts that fulfil them. Starting
  from a part, a reader can explain which journeys would suffer if it changed.
  Flag missing connections for investigation rather than inventing a purpose.
  Journeys: J-01, J-02.
- **R-01 Preserve intent** (hypothesis): distinguish an owner decision from an inferred
  behaviour, an agent default and a hypothesis. Keep the reason for consequential
  decisions, including why a plausible alternative was rejected.
  Journeys: J-01, J-03.
- **R-08 Guide the next choice** (hypothesis): use the intended outcome, current
  commitments and exclusions to explain why a proposed change fits, conflicts or
  needs a decision. Identify evidence that would call the direction into question.
  Journeys: J-01, J-02, J-03.

Source for R-01, R-07 and R-08: owner, 2026-12-14, product direction conversation
([#428](https://github.com/pevyhlas/product-kit/issues/428)):
“Core feature is that it helps to clarify and keep spec about what consumer product is,
what parts it has, how it solves customer issues and what are intentions behind it.
Which direction is consumer project supposed to go with.”

## Maintaining the spec as the product changes

- **R-02 Respect authority** (hypothesis): ask when the choice affects the outcome or exceeds delegated
  scope. A recommendation, plan or green check cannot grant new permissions.
  Journeys: J-01, J-02.
- **R-03 Resume bounded work** (hypothesis): show current work, dependencies, applicable constraints
  and the next action. Keep promises and implementation together; after closure keep
  one short entry and recover the details from Git and review. Journeys: J-02, J-03.
- **R-04 State what was proved** (hypothesis): bind a result to the revision, environment and run.
  Separate local structure, independent review, integration, release and observed value.
  Journeys: J-02, J-03, J-04.
- **R-05 Preserve project ownership** (hypothesis): distinguish kit-managed assets from local
  decisions on install and upgrade. Report conflicts and incomplete evidence.
  Journeys: J-04.
- **R-06 Develop from source** (hypothesis): a standalone clone supports reading, opening, reviewing
  and closing a change using source assets. Neither a self-installation nor access to
  another project's records is required. Journeys: J-02, J-04.
