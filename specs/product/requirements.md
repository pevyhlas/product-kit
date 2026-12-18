# Requirements

## Understanding the product

- **R-07 Connect problems to parts** (hypothesis): a reader can follow a customer’s
  problem through a journey and its promises to the parts that fulfil them. Starting
  from a part, a reader can explain which journeys would suffer if it changed.
  Flag missing connections for investigation rather than inventing a purpose.
  Journeys: J-01, J-02, J-05.
- **R-01 Preserve intent** (hypothesis): distinguish an owner decision from an inferred
  behaviour, an agent default and a hypothesis. Keep the reason for consequential
  decisions, including why a plausible alternative was rejected.
  Journeys: J-01, J-03, J-05.
- **R-08 Guide the next choice** (hypothesis): show the current priority, why, next
  proof and deferrals together. Keep them aligned with the decisions they cite.
  Explain why a proposal fits, conflicts or needs a decision and what would change that.
  Journeys: J-01, J-02, J-03.
  Source: owner, 2026-12-18, #446 direction conversation (verbatim relay):
  “New change is to add direction visible directly - this needs to be then kept current.”

Source for R-01, R-07 and R-08: owner, 2026-12-14, product direction conversation
([#428](https://github.com/pevyhlas/product-kit/issues/428)):
“Core feature is that it helps to clarify and keep spec about what consumer product is,
what parts it has, how it solves customer issues and what are intentions behind it.
Which direction is consumer project supposed to go with.”

## Maintaining the spec as the product changes

- **R-13 Decide whether to adopt** (hypothesis): short, linked summaries let
  owners weigh benefits, upkeep and reasons to decline before setup. Choosing
  the product workflow does not require adopting review automation.
  Journeys: J-04, J-06.
  Source: owner, 2026-12-15 ([#436](https://github.com/pevyhlas/product-kit/issues/436)):
  “when to and when not to adopt and what it provides”; “succint and to the point, no bloat text”.
- **R-02 Respect authority** (hypothesis): ask when the choice affects the outcome or exceeds delegated
  scope. A recommendation, plan or green check cannot grant new permissions.
  Journeys: J-01, J-02, J-04, J-06.
- **R-03 Resume bounded work** (hypothesis): show current work, dependencies, applicable constraints
  and the next action. Keep promises and implementation together; after closure keep
  one short entry and recover the details from Git and review. Journeys: J-02, J-03.
- **R-04 State what was proved** (hypothesis): bind a result to the revision, environment and run.
  Separate local structure, independent review, integration, release and observed value.
  Journeys: J-02, J-03, J-04, J-06.
- **R-05 Preserve project ownership** (hypothesis): distinguish kit-managed assets from local
  decisions on install and upgrade. Report conflicts and incomplete evidence.
  Journeys: J-04.
- **R-06 Develop from source** (hypothesis): a standalone clone supports reading, opening, reviewing
  and closing a change using source assets. Neither a self-installation nor access to
  another project's records is required. Journeys: J-02, J-04.

## Designing and checking the solution

- **R-09 Keep the experience consistent** (hypothesis): relate what the customer
  sees to what the product can guarantee. Where a user interface matters, retain
  decisions about emphasis, wording and behaviour across redesigns. Journeys: J-05.
- **R-10 Fit the project** (hypothesis): a maintainer can tell which settings
  govern the work, who may change them, when they apply and where the installed
  setup differs from the intended one. Journeys: J-04, J-06.
- **R-11 Explain compliance** (hypothesis): identify the applicable promises,
  limits, reviews and checks. Show deviations, unresolved decisions and missing
  proof, even if the implementation passes its tests. Journeys: J-02, J-06.
- **R-12 Check the proposed revision** (hypothesis): on a connected project,
  relate approvals and required checks to the change actually under consideration.
  Distinguish an outstanding review, a stale observation and a failed check so
  the team can take the right next action. Journeys: J-06.

Scope for R-09 through R-12: owner, 2026-12-14, capability coverage conversation
([#428](https://github.com/pevyhlas/product-kit/issues/428#issuecomment-7713383089)):
“we want to fully cover product-kit capabilities in the spec otherwise we are missing
what it is good for”. The specific promises describe existing supported workflows.
