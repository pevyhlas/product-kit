# J-04 Adopt and maintain (hypothesis)

**Who**: project maintainer · **Area**: tooling · **Surfaces**: checkout and agent harness

## Intent

Use the workflow in a real project without surrendering local policy or product knowledge.

## Scenario

1. Select a kit revision, harnesses and local or GitHub mode. Inspect the installation diff.
2. Set the project's owner, operating rules and verification commands. Start with one
   journey and check that the agent can find it.
3. On upgrade, inspect proposed changes and resolve drift without overwriting local
   decisions. Verify the committed installation against the selected source.

## Variations

Contributors to Product-Kit read this checkout's own spec and use its source helpers
directly. A separate disposable project exercises the ordinary consumer path.
An unavailable source or unsupported setup calls for a diagnosis, not a success claim.

## Success

Another checkout can recover the chosen implementation and read the same project intent.
The project can keep its Markdown and history even if it stops using the toolkit.
