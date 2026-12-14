# J-01 Establish direction (hypothesis)

**Who**: product owner and team · **Area**: discovery · **Surfaces**: agent and product spec

## Intent

Explain what makes this product useful well enough to choose between two ways forward.

## Scenario

1. Start with a customer in a specific situation. What goes wrong today? What
   would they be able to do if the product worked for them?
2. Walk through success and a meaningful failure. The agent draws out the promises
   that distinguish an acceptable result from one that merely looks successful.
3. Follow those promises into the design. Which parts contribute, what must each
   guarantee and where must they agree? Identify any promise with no clear owner.
4. Compare possible next changes against the intended outcome, constraints and
   exclusions. The agent recommends a choice and surfaces consequential uncertainty.
5. The owner corrects the summary. Keep the decision in the owner’s words, the
   reason for it, what remains an assumption and what would justify revisiting it.

## Example

A booking service helps customers move appointments without losing the one they
have. Today they must call to find out whether a better time is available.

- **Journey:** a customer selects a new time. If someone else takes it first, the
  customer still has the original appointment and can try again.
- **Parts:** the calendar shows alternatives. The reservation service owns the
  booking. Showing an available time does not guarantee a replacement. Only a
  confirmed switch releases the old time during rescheduling.
- **Direction:** make rescheduling self-service. Let customers compare times while
  booked. A simpler cancel-then-search flow would transfer the risk to the customer.
- **Learn:** if customers still call because they cannot tell which time is confirmed,
  revisit how the result is communicated before adding more ways to search.

## Variations

For an existing product, start from observed behaviour and tests. A cancellation
before search might be a limitation, not a requirement. Ask which behaviour should
endure. For a new product, label untested assumptions. Exploration can end without
editing anything. Open decisions stay visible and block only dependent work.

## Success

A different contributor can explain the intended outcome, trace it to the parts
involved and name a plausible change that would violate it. The owner recognizes
their decision in the spec.
