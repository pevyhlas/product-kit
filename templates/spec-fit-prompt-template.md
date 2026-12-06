# Spec-fit lens: {CHANGE_ID}

Use this lens with the standard review prompt for `{BASE_SHA}..{HEAD_SHA}`. Read the
full `diff.patch` and the change record's Tasks and Acceptance. If the record names
a parent, read its Tasks and Acceptance too. Use the approved revisions, including
the earlier record if the diff removes tasks or closes it. A task or acceptance
item introduced in this PR only counts if its approval is evidenced. Report missing
approval or inaccessible required inputs as gaps.

Map every hunk to the approved task or acceptance item it supports. Cite the record
and item ID (or source line) and the hunk location. Count each hunk once, even if it
supports several items; count a file change with no text hunks as one unit. Include
otherwise unmapped changes and explain why they do not fit. Report the mapped share
as the percentage of units mapped, rounded to the nearest whole percent (100% for
an empty diff).

Count distinct approved acceptance items applicable to the delivery, including
applicable parent items. Report how many have test evidence for this head over the
total; cite each result and identify gaps. A test name, a claimed PASS or a prior
head's result alone is not evidence. List tasks or acceptance items claimed done
without evidence, including deleted tasks treated as delivered under the standard
review prompt. Cite the item and explain the claim and the missing proof.

Identify each distinct deviation from approved scope or acceptance and cite the
approved item and actual change. For each deviation, require the author to raise
the declared Tier to T3 if it is lower; bring the deviation to T3 review. Explain
the deviations, unmapped changes and unsupported claims in the report, using the
standard findings and severity rules.

Keep the scaffold stamps. Immediately after the blank line following `Model:`
(or at line 1 without a scaffold), add this header with the actual results:

```text
Lens: spec-fit
Mapped share: 75%
Acceptance evidence: 2/3
Deviations: 1
Unmapped change: diff.patch:42
Unsupported claim: specs/changes/001-example.md:34
```

Use one `Unmapped change:` line per unmapped unit, locating it in `diff.patch`, and
one `Unsupported claim:` line per unsupported item, locating it in its record.
Use `none` on the corresponding field when a list is empty. Leave a blank line
before the mapping and evidence detail. Keep the standard Findings and verdict
trailer.
