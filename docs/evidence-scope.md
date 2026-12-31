# Can this evidence be reused?

One failed-switch test can inform two booking promises: preserve the old
appointment and show its confirmed time. The same test run on a different
service, revision or release lane may prove neither.

Use the optional `evidence-scope.sh` diagnostic (Python 3.11+) when several
obligations share evidence. Supply **trusted** project policy, never a proposal
that drops a duty. Each literal scope identifies the applicable combination of
service, use, operating role and environment. Define separate scopes where the
rules differ. Unknown scopes have no default.

Use LF-terminated UTF-8 JSON files. `policy.json` maps scope → control →
obligation IDs. Use up to 128 ASCII letters, digits or `_.:-` per ID, starting
with a letter or digit.

```json
{"booking.pilot":{"switch-conflict":["R-01","P1.B-02"]}}
```

Export one `index.json` per scope and tested revision from existing evidence,
outside the spec. Record the SHA-256 of the exact policy bytes at collection,
not a new digest at comparison. Replace the illustrative values below.

```json
{
  "scope": "booking.pilot",
  "head": "0123456789abcdef0123456789abcdef01234567",
  "policy_sha256": "0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef",
  "controls": {
    "switch-conflict": {
      "source": "build/502/attempt/2/test/conflict",
      "result": "pass",
      "observed": "2026-04-03",
      "expires": "2026-05-01"
    }
  }
}
```

```bash
bash .prdkit/scripts/bash/evidence-scope.sh policy.json index.json \
  --scope booking.pilot --head "$(git rev-parse HEAD)"
```

Dates are UTC, observation inclusive and expiry exclusive. Use `--as-of YYYY-MM-DD`
for a historical comparison. Choose expiry from the earliest required recheck
or source expiry. Unknown result or validity? Export `unknown` with known dates
or omit the control. Use `fail` for a failed result.

Exit 1 reports binding gaps or missing, future, expired, failed or unknown
required entries. Exit 2 means invalid input. Exit 0 means every requested
control has a reference to inspect. Extra controls cannot satisfy missing ones.
The helper never opens a locator, verifies a producer or grants clearance.
Reviewers still check the original evidence, applicability and qualifications.
If the use changes, reconsider scope before relying on any earlier result.

## Which checks need repeating?

From the project root, compare **declared** inputs offline with Python 3.11+.
Supply a full candidate commit. Omit `runs.json` to list the committed
acceptance rows and their recorded results without any run claims.
Keep the header, separator and rows together in one uninterrupted table.
Put evidence below it as prose or links. A detached row makes the table
ambiguous, so the helper reports unknown inputs for that revision.

```bash
bash .prdkit/scripts/bash/evidence-freshness.sh 001-book "$(git rev-parse HEAD)" runs.json
```

Look at `problems`, `unmapped` acceptance IDs and **every** check. An empty
`runs` list calls for collection. A failure calls for investigation, even if a
later run passes. Repeat changed checks and inconclusive runs (interrupted,
empty, skipped or unknown). Resolve unknown inputs first. Inspect the sources
yourself: `current` means matching inputs on this revision; `unchanged` means
matching declared inputs **on another revision**. Neither grants clearance.
The exact-revision diagnostic above still reports `different-head`.

Export LF-terminated UTF-8 JSON outside the spec. Replace both example commits
and use the inputs **as observed** for each run. Give each check a unique ID,
one acceptance ID and one kind. Keep human trials separate from automation.

```json
{
  "version": 1, "change": "001-book", "head": "aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa",
  "checks": [
    {"id": "conflict", "item": "A1", "kind": "automation",
     "inputs": {"paths": ["requirements.md", "booking.py", "fixtures/times"],
                "tool": "runner/2", "config": "pilot", "environment": "local",
                "selection": "switch", "seed": "12", "complete": true},
     "runs": [
       {"head": "bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb",
        "inputs": {"paths": ["requirements.md", "booking.py", "fixtures/times"],
                   "tool": "runner/1", "config": "pilot", "environment": "local",
                   "selection": "switch", "seed": "12", "complete": true},
        "result": "pass", "executed": 1, "skipped": 0,
        "observed": "2026-04-03T12:00:00Z", "source": "build/502/conflict"}
     ]},
    {"id": "unaided", "item": "A2", "kind": "human", "inputs": null, "runs": []}
  ]
}
```

Here the tool changed: repeat `conflict`. The unaided trial remains open.
Use `pass`, `fail`, `interrupted` or `unknown`, nonnegative integer counts and
UTC timestamps as shown. Include all relevant regular files by literal path
from the repository root. The helper compares Git modes and blob IDs, the
item’s Proves and Check cells, and the five context strings. Use `"n/a"` for
an inapplicable dimension, `null` for unknown inputs or context values, and
`complete: false` for insufficient scope. The project verifies those claims.

Exit 0 returns advice (`authority: none`), including gaps. Restore missing
objects locally or check the standard five-column Acceptance table at both
commits if history is unavailable. Unsupported records stay unknown. Exit 2
means invalid arguments or metadata. Limits: 256 KiB, 128 checks, 64 paths per
input list, 1,024 paths across paired comparisons. Keep raw logs local. The
helper never opens `source`, fetches history or runs a project check.
