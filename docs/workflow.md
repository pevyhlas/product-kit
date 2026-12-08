# Product-Kit workflow

Product-Kit has two views of one protocol:

- [Human workflow](human-workflow.md): direction, decisions, outcomes and learning.
- [Agent workflow](agent-workflow.md): context, changes, evidence and resumption.

```text
owner direction ──► specs/inbox.md ──► spec edit (L0 / L1 / L2) ─┐
                                                                  ▼
bounded request ──► change opened ──► build + check ──► review ──► acceptance ──► close
                     specs/changes/<id>.md                         (live where   log line,
                                                                    it matters)  record deleted
                                                                  │
outcomes ──► /prdkit-learn ──► inbox proposals ◄──────────────────┘
```

Use `/prdkit` to enter the loop, `/prdkit-inbox` to answer pending questions and incorporate
recorded direction, and `/prdkit-status` for the generated view. `/prdkit-product`
edits product intent, `/prdkit-target` plans a programme of changes and `/prdkit-learn` reviews
outcomes. `/prdkit-init`, `/prdkit-configure` and `/prdkit-doctor` handle setup, policy and
diagnostics.

The playbooks are internal agent operations, not human checkpoints. Consequential questions
come before a change opens; ordinary building continues within authorized scope. Every
acceptance item still needs actual evidence. See [spec.md](../workflows/spec.md),
[change.md](../workflows/change.md) and [review.md](../workflows/review.md).

## Spec shared across repositories

Each linked repository delivers changes with its own local record, numbering, review and
close, or delivers tasks of another repository's cross-repo record named by a `Change:` line.
A change with code in several repositories lands its `**Delivery**: cross-repo` record with
the first PR in its repository; the other repositories' PRs cite it. Once every named PR is
merged or dropped by the owner, the record's close rides along with the next PR for another
change in that repository; no close-only PR.
The root keeps product and architecture canon; each repository owns the parts allocated to it. See [installation](getting-started.md#one-spec-across-repositories) and
[spec ownership](../workflows/spec.md#ownership-across-repositories).
