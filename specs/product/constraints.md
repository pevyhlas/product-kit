# Constraints

- **C-01 Keep projects separate**: only generic tools and scaffolds ship to consumers.
  The kit's own spec, policy, evidence and change history stay with the source.
  - Scope: all.
  - Source: the [constitution](../../memory/constitution.md), principles I, II and IV.
- **C-02 Keep local work possible**: the single-repository change loop can run in local
  Git without a code host. Optional integrations must say when they are unavailable.
  - Scope: all.
  - Source: [operating modes](../../README.md#modes).
- **C-03 Separate proposals from approval**: the change under review cannot choose
  the policy that authorizes it. A consumer compatibility result grants no merge authority.
  - Scope: all.
  - Source: [review](../../workflows/review.md) and [source checks](../../docs/self-hosting.md).
