# Which checks depend on this export?

A booking screen uses an icon from another project. A new exporter can change
the screen even if the booking code stays the same. Compare the inputs at
the last observation with the proposed inputs before selecting checks.

## What the consumer supplies

Keep a reviewed `dependencies.json` with the consumer. Use the same literal
artifact ID across renames. Include every check in scope, even those with no
dependency (`[]`) or unknown dependencies (`null`). An omitted check gets no
assessment. Verify this list independently of the proposed change.

```json
{"scope":"booking.preview","checks":{"export":["icons"],"integration":["icons"],"screenshot":["icons"],"simulation":[],"contrast":null}}
```

Keep two snapshots outside the spec. Record `observed.json` with the original
run and `candidate.json` with the proposed installation. Use each snapshot
only for observations that shared these inputs. At collection, capture the
SHA-256 of the exact dependency list bytes including the final newline. Never
update the old digest to match a new list. Replace the illustrative values:

```json
{
  "scope": "booking.preview",
  "dependencies_sha256": "aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa",
  "artifacts": {
    "icons": {
      "producer": "icons",
      "revision": "0123456789abcdef0123456789abcdef01234567",
      "package_sha256": "bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb",
      "recipe": "export@7",
      "tool": "builder@3",
      "platform": "linux-x64",
      "output": "confirm.svg",
      "output_sha256": "cccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccc",
      "installed": "assets/ok.svg",
      "installed_sha256": "cccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccc",
      "transform": "copy"
    }
  }
}
```

Use the producer's full commit ID, immutable recipe and tool revisions,
the measured package digest and the digest of each actual file. A copy may
have another name but must have the same bytes. For a conversion, replace
`"copy"` with a record like this, including the tool pin in the recipe.
Its input must match the export and its output must match the installation.

```json
{
  "recipe": "resize@4+renderer@9",
  "input_sha256": "cccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccc",
  "output_sha256": "dddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddd"
}
```

Use `null` for unavailable measurements. Use lowercase hex for revisions
and SHA-256, printable labels up to 512 characters without surrounding
whitespace, and IDs (including scope) of 1–128 ASCII letters, digits or
`_.:-` starting with a letter or digit. `unknown` is reserved. Files must be
regular LF-terminated UTF-8 JSON, at most 1 MiB each, with unique keys.

## Compare offline

With Python 3.11+ in either host mode:

```bash
bash .prdkit/scripts/bash/dependency-evidence.sh dependencies.json observed.json candidate.json
```

Read `checks` first. For `refresh`, repeat the affected observations.
Follow `affected` to the artifact's `changed` fields. A new tool pin or
installation name counts even with identical bytes. Resolve `unresolved`
artifacts too: their `gaps` identify missing values or inconsistent digests
on each side. Recover the measurements before relying on any comparison.
`unknown` requires investigation. A missing or mismatched scope or dependency
digest makes every decision unknown; inspect the top-level `gaps` first.

`independent` means this check explicitly uses none of these artifacts.
`unchanged` means its declared inputs match. In either case verify the
original evidence, other inputs, current policy and required approvals.
Exit 0 means no refresh or unknowns in the declared checks, 1 means at least
one, and 2 means invalid input or invocation.

The helper reads only the supplied metadata. It never follows names, reads a
producer checkout or changes an installation or pin. Verify authorship, actual
bytes, transformation and run results at their sources. `authority: none`
applies even when all digests match.
