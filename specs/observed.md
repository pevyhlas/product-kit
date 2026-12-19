# Observed facts

| Date | Fact | Source (sample path, command or contract) | Used by |
|------|------|-------------------------------------------|---------|
| 2026-12-18 | Commit associations, PR head, reviews, changed files and branch rules | [GitHub GraphQL objects](https://docs.github.com/en/graphql/reference/objects#pullrequest) (contract; offline fixtures) | Owner scope |
| 2026-12-14 | The pull request response includes its description in `body`. | [GitHub REST: Get a pull request](https://docs.github.com/en/rest/pulls/pulls#get-a-pull-request) | Source review declaration and final recheck |
| 2026-12-18 | `mergeCommit` is nullable and distinct from `headRefOid`. | [GitHub GraphQL: PullRequest](https://docs.github.com/en/graphql/reference/objects#pullrequest) | Delivery observation |
| 2026-12-18 | A draft PR can report `DRAFT` for `mergeStateStatus`. | [GitHub GraphQL: MergeStateStatus](https://docs.github.com/en/graphql/reference/enums#mergestatestatus) | PR state and delivery observation |
| 2026-12-18 | Active `workflows` rules reference workflow files separately from named status checks. | [GitHub REST: Get rules for a branch](https://docs.github.com/en/rest/repos/rules#get-rules-for-a-branch) | Incomplete delivery observation |
