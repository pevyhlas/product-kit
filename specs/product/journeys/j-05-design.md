# J-05 Design the experience (hypothesis)

**Who**: product owner, designer and engineer · **Area**: design · **Surfaces**: spec and prototype

## Intent

Decide what the customer should understand and be able to do, including when a
part of the product cannot finish its work.

## Scenario

1. Revisit the [booking example](j-01-direction.md#example). A customer selects a
   time just as it becomes unavailable. What should they believe is booked?
2. The designer places the confirmed appointment first. Suggested times are
   alternatives, and the message after a failed switch explains what is still
   booked. The team checks that the design can distinguish these states.
3. If confirmation is delayed, the product must not announce success prematurely.
   The team traces who knows the result and which parts need to communicate.
4. Record the owner’s lasting design choices and reasons. A later redesign can
   change the layout while preserving the distinction between offered and booked.

## Variations

For a product without a visual interface, describe the result its caller observes
and the recovery it permits. When a design exposes a missing product decision,
return it to the owner rather than settling it in a mockup.

## Success

A reviewer can point to a plausible but misleading design, explain the customer
harm and identify the promise and responsible part without prescribing pixels.
