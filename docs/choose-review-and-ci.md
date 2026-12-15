# How much review and CI do we need?

**Keep existing protections. Add only what’s missing.** Choose
[settings](../specs/parts/p7-settings.md#settings-by-decision) individually;
these combinations aren’t presets.

| If you need… | Choose | Setup | Effect on delivery |
|---|---|---|---|
| A shared spec without a host | [Local](getting-started.md#local-setup) | Low: Git and policy | No hosted jobs. Arrange reviews yourself. |
| Early drift warnings | [PR feedback](ci-gates.md#consumer-ci-example) | Low: one parallel job | Uses a runner. May finish before application tests. |
| Proof of who approved a revision | [Live GitHub review](ci-gates.md#review-check--check-reviewsh) | Medium: trusted accounts and access | New commits can require fresh approvals. |
| A merge blocked without that proof | [Protected workflow](ci-gates.md#direct-required-workflow-recipe) | High: registration and [pilot](github-setup.md) | Missing evidence blocks. [Refresh review](ci-gates.md#refresh-the-required-verdict) separately from builds. |
| Combined testing for busy branches | [Merge queue](ci-gates.md#github-merge-queue) | High: pilot and group CI | Adds queue time and group builds. Skip for occasional merges. |

**Compliance:** [Reviewers](../specs/product/journeys/j-06-compliance.md) judge
customer promises. Tests exercise behaviour. Gates verify recorded evidence.
None certifies external standards.

**Rigor is separate.** [Light and full](customization.md#rigor-and-proportion)
both follow [review tiers](../workflows/protocol.md#review-tiers). Full requires
independent review for every substantive change and blocks on medium findings.

**Measure before expanding.** An eight-minute build and a two-minute check in
parallel cost ten runner-minutes but can finish in eight. Track [throughput and cost](adoption.md#retiring-duplicate-ci-helpers)
separately. Before adding a queue, [avoid needless rebuilds](base-merges.md).
