# Developing Product-Kit

Read [CONTRIBUTING.md](CONTRIBUTING.md), the [constitution](memory/constitution.md),
[product](specs/product.md) and [architecture](specs/architecture.md). Follow links for
the journeys and constraints affected by the request. Start from the repository root:

```bash
bash scripts/maintainer/dev.sh status
bash scripts/maintainer/dev.sh doctor --checkout-only --strict
bash scripts/maintainer/dev.sh bounds --all
```

For substantive work, start with an issue. Resume the matching change if one exists;
otherwise [open a change](docs/self-hosting.md) and work in its reported worktree.
Follow the [protocol](workflows/protocol.md) using the source path mapping in that guide.
Keep product intent, implementation, tests and the Unreleased entry together. Use
`# Product-Kit covers: R-06` style comments to distinguish coverage from fixture IDs.

Run the [validation commands](CLAUDE.md#validate-before-any-pr). Check and close the record
on the change branch. Open a draft PR linking the issue, with the change ID and evidence.
Only the maintainer merges. A local pass cannot grant approval or release authority.
