# What the project keeps

The project owns one current specification in Git. Small products can use one
file. Larger ones keep short summaries and link to detail. [The layout](../../workflows/spec.md#layout)
defines both forms. Splitting changes where to read, not what the team promises.

| View | What it owns | Connection |
|------|--------------|------------|
| Product (L0) | Customers, journeys, promises, limits and direction | A requirement names the journeys it serves. |
| Architecture and design (L1) | Parts, interactions, experience and reasons for choices | Each part names the journeys and promises it supports. |
| Part (L2) | Behaviour, interfaces, failure and what must always hold | Each guarantee has an owner; tests can cite its ID. |

For example, the [booking journey](../product/journeys/j-01-direction.md#example)
expresses what a customer must retain. The design assigns responsibility for the
switch. The reservation service’s contract explains what survives a failed switch.
The team can replace its storage without rewriting the customer promise.

## What survives a change

| Information | Home and lifetime |
|-------------|-------------------|
| Intent and design | Edit the governing item in place. Stable IDs preserve citations; retire rather than reuse an old identity. |
| Questions | The inbox separates decisions still needed from answers awaiting incorporation. Resolve into the spec or policy before removal. |
| Observations | Keep the source, date and limits of an observation distinct from what the team concludes. |
| Project rules | [Settings](../parts/p7-settings.md) govern action and review. A spec change cannot grant itself permission. |
| Work | A temporary change record carries scope, tasks, acceptance and next action. See [change lifecycle](../parts/p2-changes.md). |
| Evidence | Keep results with the reviewed change or in durable local evidence. A disposable package or scratch plan cannot be the only copy. |
| Operational facts | [Records](../../templates/records-template.md) distinguish owner restrictions and exceptions from attestations and deployments. Status derives the current view. |

## One product across repositories

The ordinary case needs only one repository. A separate product that consumes a
published interface refers to the provider’s contract and pins the dependency.
It need not adopt the provider’s product spec.

In an explicitly [linked product](../../workflows/spec.md#ownership-across-repositories),
one root owns product and architecture. Its parts table allocates each part to a
repository. That repository owns its part spec, implementation and local review.
An interface belongs to the provider; consumers cite it rather than copying schemas.
Land changes to shared direction before dependent implementation.

Repositories normally track their changes separately. When one change spans
several, a committed record can name the receiving PRs and their assigned parts.
The [host adapter](../parts/p5-github.md) checks those links. A remote task
does not replace local approval. Each receiving PR must merge or be closed
unmerged with an explicit owner drop for each affected task. Close the record
with the next eligible change in its repository and obtain fresh approvals on
the final revision. An unresolved link cannot establish completion.
