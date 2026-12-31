# Can this evidence be reused?

One failed-switch test can inform two booking promises: preserve the old
appointment and show its confirmed time. The same test run on a different
service, revision or release lane may prove neither.

For checks that use another project's output, [compare installed inputs](dependency-evidence.md)
to see which observations a new export, tool or platform could affect.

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
