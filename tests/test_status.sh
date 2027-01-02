#!/usr/bin/env bash
# status.sh derives the owner's view from spec markers, open change records, the inbox,
# records and local git. It is read-only, answers with the longest pole, keeps merged and live
# distinct, and never reads the network.
source "$(dirname "${BASH_SOURCE[0]}")/lib.sh"

PROJ="$(make_inited_project)"; track_tmp "$PROJ"
PROJ="$(cd "$PROJ" && pwd -P)"
STATUS_SH="$PROJ/.prdkit/scripts/bash/status.sh"
export PRDKIT_TODAY=2026-10-17
# Product-Kit covers: P2.B-03, Q-02
source "$PK_ROOT/tests/lib/record_reader.sh"
for host in none github; do
    reader_project="$(make_inited_project --host "$host" --harness agents)"
    track_tmp "$reader_project"
    run record_reader_cases "$reader_project"
    assert_eq 0 "$STATUS" "shared record facts ($host): $OUTPUT"
done
cd "$PROJ" || exit 1

it "an empty project says there is no spec yet"
run bash "$STATUS_SH"
assert_eq 0 "$STATUS" "status runs on a fresh install"
assert_contains "$OUTPUT" "No spec yet" "missing spec named"
assert_contains "$OUTPUT" "No open changes." "no changes"
assert_contains "$OUTPUT" "No DEPLOY records — what is live is unknown." "live state unknown, not assumed"
assert_contains "$OUTPUT" "None: no open changes, holds or owner questions." "no longest pole"
run bash "$STATUS_SH" --json
assert_eq 'null' "$(jq -c '.part_parents' <<< "$OUTPUT")" "unstated parents are null"

it "specified changes are grouped separately with age and open tasks"
mkdir -p specs/changes
cat > specs/changes/001-plan.md <<'MD'
# Change: Delivery plan
**Opened**: 2026-10-10

## State
**Step**: specified
**Waiting on**: nothing
**Next**: deliver

## Tasks
- [ ] First
  * [ ] Second
- [ ] (P9) Still open even with an invalid part
- [x] Done
<!-- Example:
- [ ] Comment
-->
~~~~
~~~
- [ ] Fenced
~~~~

## Notes
- [ ] Outside Tasks
MD
printf '# Change: Ordinary\n\n## State\n**Step**: building\n' > specs/changes/002-ordinary.md
run bash "$STATUS_SH"
assert_eq 0 "$STATUS"
assert_eq '  002-ordinary — Ordinary' "$(awk '/^In flight$/{getline; print}' <<< "$OUTPUT")"
assert_eq '  001-plan — Delivery plan' "$(awk '/^Specified changes$/{getline; print}' <<< "$OUTPUT")"
assert_contains "$OUTPUT" '6 open tasks, opened 7 days ago'
run bash "$STATUS_SH" --json
assert_eq 0 "$STATUS"
assert_eq '["specified",6,7]' "$(jq -c '.changes[] | select(.id == "001-plan") | [.step,.open_tasks,.age_days]' <<< "$OUTPUT")"
assert_eq 'false' "$(jq -c '.changes[] | select(.id == "002-ordinary") | has("open_tasks")' <<< "$OUTPUT")"
rm specs/changes/{001-plan,002-ordinary}.md

it "only a literal, unambiguous Step line counts as specified"
# shellcheck disable=SC2016 # literal Markdown code span
for step in specified-ish Specified '`specified`' 'specified · note' 'specified '; do
    printf '# Change: Not specified\n\n## State\n**Step**: %s\n' "$step" > specs/changes/001-plan.md
    run bash "$STATUS_SH"
    assert_not_contains "$OUTPUT" 'Specified changes' "$step does not activate the state"
done
for example in notes comment fence; do
    {
        printf '# Change: Examples\n\n## State\n**Step**: specified\n\n'
        case "$example" in
            notes) printf '## Notes\n **Step**: review\n' ;;
            comment) printf 'Example: <!--\n**Step**: review\n-->\n' ;;
            fence)
                # shellcheck disable=SC2016 # literal Markdown fence
                printf '%s\n' '````md' '```' '**Step**: review' '````' ;;
        esac
    } > specs/changes/001-plan.md
    run bash "$STATUS_SH" --json
    assert_eq 'false' "$(jq -c '.changes[0] | has("open_tasks")' <<< "$OUTPUT")" "an extra Step line in $example prevents opt-in"
done
printf '# Change: Ambiguous\n\n## State\n**Step**: specified\n**Step**: review\n' > specs/changes/001-plan.md
run bash "$STATUS_SH"
assert_not_contains "$OUTPUT" 'Specified changes' "ambiguous State does not activate the state"
printf '# Change: Literal\n\n## Notes\n**Step**: specified\n' > specs/changes/001-plan.md
run bash "$STATUS_SH" --json
assert_eq '["specified",0]' "$(jq -c '.changes[0] | [.step,.open_tasks]' <<< "$OUTPUT")" "the literal rule does not parse sections"
rm specs/changes/001-plan.md

it "a replacement blob cannot exempt a merged legacy record"
printf '# Change: Merged plan\n\n## State\n**Step**: review\n' > specs/changes/001-plan.md
default_ref=refs/remotes/origin/spec-test
git update-ref "$default_ref" HEAD &&
    git symbolic-ref refs/remotes/origin/HEAD "$default_ref" || exit 1
# shellcheck disable=SC2094 # trusted_edit changes only Git objects and the remote ref
trusted_edit "$default_ref" specs/changes/001-plan.md < specs/changes/001-plan.md || exit 1
legacy_oid="$(git rev-parse "$default_ref:specs/changes/001-plan.md")" || exit 1
replacement_oid="$(printf '# Change: Merged plan\n\n## State\n**Step**: specified\n' | git hash-object -w --stdin)" || exit 1
git replace "$legacy_oid" "$replacement_oid" || exit 1
run bash "$STATUS_SH" --json
assert_eq 0 "$STATUS"
assert_eq '[true]' "$(jq -c '[.changes[] | select(.id == "001-plan") | .merged_unclosed]' <<< "$OUTPUT")"
git replace -d "$legacy_oid" >/dev/null || exit 1
# Without an opt-in, legacy reads still honour local replacements, as before.
replacement_oid="$(printf '# Change: Merged plan\n\n## State\n**Step**: review\n\n### Outcome checkpoint\n' | git hash-object -w --stdin)" || exit 1
git replace "$legacy_oid" "$replacement_oid" || exit 1
run bash "$STATUS_SH" --json
assert_eq 0 "$STATUS"
assert_eq '[false]' "$(jq -c '[.changes[] | select(.id == "001-plan") | .merged_unclosed]' <<< "$OUTPUT")" \
    "a legacy replacement read is unchanged"
run bash "$STATUS_SH" --local-only --focus plan
assert_eq 0 "$STATUS" "$OUTPUT"
assert_eq true "$(jq -r '.change.merged_unclosed' <<< "$OUTPUT")" "local lookup ignores the replacement checkpoint"
git replace -d "$legacy_oid" >/dev/null || exit 1
# A committed opt-in holds even when a local replacement hides it.
printf '# Change: Merged plan\n\n## State\n**Step**: specified\n\n- [ ] Deliver\n' > specs/changes/001-plan.md
# shellcheck disable=SC2094 # trusted_edit changes only Git objects and the remote ref
trusted_edit "$default_ref" specs/changes/001-plan.md < specs/changes/001-plan.md || exit 1
specified_oid="$(git rev-parse "$default_ref:specs/changes/001-plan.md")" || exit 1
replacement_oid="$(printf '# Change: Merged plan\n\n## State\n**Step**: review\n' | git hash-object -w --stdin)" || exit 1
git replace "$specified_oid" "$replacement_oid" || exit 1
run bash "$STATUS_SH" --json
assert_eq 0 "$STATUS"
assert_eq '[false]' "$(jq -c '[.changes[] | select(.id == "001-plan") | .merged_unclosed]' <<< "$OUTPUT")" \
    "a replacement cannot hide a committed opt-in"
run bash "$STATUS_SH" --local-only --focus plan
assert_eq 0 "$STATUS" "$OUTPUT"
assert_eq false "$(jq -r '.change.merged_unclosed' <<< "$OUTPUT")" "local lookup uses the original specified blob"
git replace -d "$specified_oid" >/dev/null &&
    git symbolic-ref --delete refs/remotes/origin/HEAD &&
    git update-ref -d "$default_ref" || exit 1
rm specs/changes/001-plan.md

it "the retired one-digit journey bullet is not a live spec item"
mkdir -p specs
printf '# Product\n\n- **J-1 Search** (hypothesis): Locate a result.\n' > specs/product.md
run bash "$STATUS_SH" --json
assert_eq 1 "$STATUS"
assert_contains "$OUTPUT" 'specs/product.md:3'
assert_contains "$OUTPUT" 'J-01'
rm -f specs/product.md

it "optional change metadata reports assignments separately from acceptance"
mkdir -p specs/changes specs/parts
cat > specs/changes/001-metadata.md <<'MD'
# Change: Metadata

**Opened**: 2026-10-16
**Parts**: P2, P2.1, P3
**Tags**: cleanup,small batch, cli-v2_1.0
**Tier**: T1
**Parent**: none

## Intent
**Tags**: not the header
- [x] (P2) Not in Tasks

## Tasks
- [x] (P2.1) First
- [ ] (P2.1) Second
  - [X] (P2) Third
- [ ] Unassigned
<!--
- [x] (P2) Example
-->
~~~~
~~~
- [x] (P2) Another example
~~~~

## Acceptance
| A1 | behavior | the check | 1 | PASS |
MD
printf '# P2 Core\n' > specs/parts/p2-core.md
printf '# P2.1 Index\n\n**What it is**: a subpart · **Parent**: P2\n' > specs/parts/p2.1-index.md
printf '# Change: Legacy\n\n## Tasks\n- [ ] Untagged\n' > specs/changes/002-legacy.md
run bash "$STATUS_SH" --json
assert_eq 0 "$STATUS"
assert_eq '["cleanup","small batch","cli-v2_1.0"]' "$(jq -c '.changes[] | select(.id == "001-metadata") | .tags' <<< "$OUTPUT")"
assert_eq '[{"part":"P2.1","checked":1,"total":2},{"part":"P2","checked":1,"total":1}]' \
    "$(jq -c '.changes[] | select(.id == "001-metadata") | .tasks_by_part' <<< "$OUTPUT")"
assert_eq '{"checked":0,"total":1}' "$(jq -c '.changes[] | select(.id == "001-metadata") | .unassigned_tasks' <<< "$OUTPUT")"
assert_eq '1' "$(jq '.changes[] | select(.id == "001-metadata") | .acceptance.passed' <<< "$OUTPUT")"
assert_eq '[null,null,{"checked":0,"total":1}]' \
    "$(jq -c '.changes[] | select(.id == "002-legacy") | [.tags,.tasks_by_part,.unassigned_tasks]' <<< "$OUTPUT")"
assert_eq '[{"id":"P2.1","parent":"P2"}]' "$(jq -c '.part_parents' <<< "$OUTPUT")"
run bash "$STATUS_SH"
assert_contains "$OUTPUT" "tags: cleanup, small batch, cli-v2_1.0"
assert_contains "$OUTPUT" "tasks: P2.1 1/2 checked"
assert_not_contains "$OUTPUT" "tasks: P3"
assert_contains "$OUTPUT" "P2.1 (parent: P2)"
run bash .prdkit/scripts/bash/read-spec.sh specs/changes/001-metadata.md
assert_contains "$OUTPUT" "**Tags**: cleanup,small batch, cli-v2_1.0"
assert_contains "$OUTPUT" "- [x] (P2.1) First"
run bash .prdkit/scripts/bash/read-spec.sh specs/parts/p2.1-index.md
assert_contains "$OUTPUT" "**Parent**: P2"
it "status tallies a tooling sub-subpart and keeps its immediate parent"
printf '# Change: Release\n\n**Parts**: P2.1.3\n\n## Tasks\n- [x] (P2.1.3) Release it\n' > specs/changes/002-legacy.md
printf '# P2.1.3 Release\n\n**Parent**: P2.1 · **Kind**: tooling\n\n- **P2.1.3.B-01 Promote**: promote only verified artifacts.\n' > specs/parts/p2.1.3-release.md
run bash "$STATUS_SH" --json
assert_eq 0 "$STATUS"
assert_eq '[{"id":"P2.1","parent":"P2"},{"id":"P2.1.3","parent":"P2.1"}]' \
    "$(jq -c '.part_parents | sort_by(.id)' <<< "$OUTPUT")"
assert_eq '[{"part":"P2.1.3","checked":1,"total":1}]' \
    "$(jq -c '.changes[] | select(.id == "002-legacy") | .tasks_by_part' <<< "$OUTPUT")"
assert_eq '["P2.1.3.B-01"]' "$(jq -c '[.items[].id | select(startswith("P2.1.3"))]' <<< "$OUTPUT")"
run bash "$STATUS_SH"
assert_contains "$OUTPUT" 'P2.1.3 (parent: P2.1)'
assert_contains "$OUTPUT" 'Behaviors: 1'
rm specs/parts/p2.1.3-release.md
rm specs/changes/{001-metadata,002-legacy}.md specs/parts/{p2-core,p2.1-index}.md

it "tag prose cannot override change workflow fields"
cat > specs/changes/003-boundaries.md <<'MD'
# Change: Field boundaries
**Opened**: 2026-10-16 · **Tier**: T1 · **Parent**: none
**Tags**: cleanup **Parent**: 099-programme **Opened**: 2000-01-01
## Notes
Example note.
MD
run bash "$STATUS_SH" --json
assert_eq 0 "$STATUS"
assert_eq '["none","2026-10-16",null]' "$(jq -c '.changes[0] | [.parent,.opened,.tags]' <<< "$OUTPUT")"
assert_not_contains "$OUTPUT" '099-programme'
printf '**Parent**: 098-notes\n' >> specs/changes/003-boundaries.md
run bash "$STATUS_SH" --json
assert_eq '098-notes' "$(jq -r '.changes[0].parent' <<< "$OUTPUT")" "ordinary non-tag lines retain legacy behavior"
rm specs/changes/003-boundaries.md

it "inline tags preserve the programme link and opened date"
cat > specs/changes/099-programme.md <<'MD'
# Change: Programme
**Opened**: 2026-10-10
**Parent**: none

## State
**Waiting on**: nothing
**Next**: continue
MD
for variant in untagged parent-tight opened-tight spaced; do
    case "$variant" in
        untagged) header='**Opened**: 2026-10-16 · **Parent**: 099-programme · **Tier**: T1' ;;
        parent-tight) header='**Opened**: 2026-10-16 · **Parent**: 099-programme·**Tags**: batch · **Tier**: T1' ;;
        opened-tight) header='**Opened**: 2026-10-16·**Tags**: batch · **Parent**: 099-programme · **Tier**: T1' ;;
        spaced) header='**Opened**: 2026-10-16 · **Parent**: 099-programme · **Tags**: batch · **Tier**: T1' ;;
    esac
    tags='["batch"]'
    [ "$variant" != untagged ] || tags=null
    printf '# Change: Child\n\n%s\n' "$header" > specs/changes/004-child.md
    run bash "$STATUS_SH" --json
    if ! assert_eq 0 "$STATUS" "$variant: status succeeds"; then
        printf '       %s\n' "$OUTPUT"
        continue
    fi
    assert_eq "[\"099-programme\",\"2026-10-16\",1,$tags]" \
        "$(jq -c '.changes[] | select(.id == "004-child") | [.parent,.opened,.age_days,.tags]' <<< "$OUTPUT")" \
        "$variant: legacy fields and optional tags"
    assert_eq '["099-programme"]' "$(jq -c '[.outcome_progress[].id]' <<< "$OUTPUT")" \
        "$variant: programme outcome row remains visible"
done
rm specs/changes/{004-child,099-programme}.md

it "duplicate header fields are errors even when no tasks have assignments"
for label in Parts Journeys Tags; do
    printf '# Change: Ambiguous\n\n**%s**: first\n**%s**: second\n' "$label" "$label" > specs/changes/003-ambiguous.md
    run bash "$STATUS_SH" --json
    assert_eq 1 "$STATUS"
    assert_contains "$OUTPUT" "Duplicate $label field"
    run bash .prdkit/scripts/bash/doctor.sh --json
    assert_eq 1 "$STATUS"
    assert_contains "$(jq -r '.findings[]' <<< "$OUTPUT")" "Duplicate $label field"
done
rm specs/changes/003-ambiguous.md

mkdir -p specs/parts specs/changes specs/product
it "a past-date hold still blocks until the owner lifts that specific hold"
cat > specs/records.md <<'MD'
HOLD H-1 owner=alex scope=P1 since=2026-10-01 until=2026-10-05 — "pause P1" (owner meeting, 2026-10-01)
HOLD H-2 owner=alex scope=P2 since=2026-10-01 until=review complete — "pause P2" (owner meeting, 2026-10-01)
MD
run bash "$STATUS_SH"
assert_contains "$OUTPUT" "HOLD H-1 on P1 — waits on alex lifting it" "the due hold is still a blocker"
# Apply the owner's statement, “Lift H-1”: remove only that line from the current records.
sed -i.bak '/^HOLD H-1 /d' specs/records.md && rm specs/records.md.bak
run bash "$STATUS_SH"
assert_not_contains "$OUTPUT" "H-1" "lifted hold no longer listed"
assert_contains "$OUTPUT" "HOLD H-2 on P2 — waits on alex lifting it" "other hold still blocks"
rm specs/records.md

it "status reports the first hold even when the records exceed a pipe buffer"
{
    printf 'HOLD H-1 owner=alex scope=P1 since=2026-10-01 until=review complete — pause P1\n'
    # Keep individual lines short while putting over 1 MiB after the first match.
    awk 'BEGIN {
        reason = sprintf("%1800s", "x")
        gsub(/ /, "x", reason)
        for (i = 2; i <= 641; i++)
            printf "HOLD H-%d owner=alex scope=P2 since=2026-10-01 until=review complete — %s\n", i, reason
    }'
} > specs/records.md || exit 1
run bash "$STATUS_SH"
assert_eq 0 "$STATUS" "status succeeds with a large hold inventory"
assert_eq '  HOLD H-1 on P1 — waits on alex lifting it' "$(sed -n '/^Longest pole$/{n;p;}' <<< "$OUTPUT")" \
    "the first hold is still the longest pole"
rm specs/records.md

it "State diagnostics report missing, blank and duplicate fields at the open record"
for fields in 'missing present' 'present missing' 'missing missing' 'present present' 'blank duplicate'; do
    read -r ws ns <<< "$fields"
    waiting="\`nothing\`"
    probe=specs/changes/001-state.md
    cat > "$probe" <<'MD'
# State probe
**Next**: header
## State
> **Waiting on**: quote
Unmatched tick before a comment: `
<!--
`
**Waiting on**: comment
**Next**: comment
-->
~~~~
**Waiting on**: example
~~~~
```
**Next**: example
```
An unmatched tick before a thematic break: `
***
MD
    case "$ws" in present) printf '**Waiting on**: %s\n' "$waiting" >> "$probe" ;; blank) echo '**Waiting on**:' >> "$probe" ;; esac
    case "$ns" in present) echo '**Next**: review' >> "$probe" ;; duplicate) printf '**Next**: one\n**Next**: two\n' >> "$probe" ;; esac
    printf '## Notes\n**Waiting on**: note\n**Next**: note\n' >> "$probe"
    printf '## Acceptance\n| ok | description | note | 1 | PASS |\n' >> "$probe"
    run bash "$STATUS_SH" --json
    assert_eq "$ws $ns" "$(jq -r '.changes[0].state_fields | .waiting_on+" "+.next' <<< "$OUTPUT")"
    [ "$ns" = present ] || assert_eq '' "$(jq -r '.changes[0].next' <<< "$OUTPUT")"
    [ "$ws" = present ] || assert_eq '' "$(jq -r '.changes[0].waiting_on' <<< "$OUTPUT")"
    assert_eq 1 "$(jq '.changes[0].acceptance.passed' <<< "$OUTPUT")"
    if [ "$ws $ns" = 'present present' ]; then
        assert_eq "$waiting/review" "$(jq -r '.changes[0]|.waiting_on+"/"+.next' <<< "$OUTPUT")"
    fi
    run bash "$STATUS_SH"
    [ "$ws" = present ] || assert_contains "$OUTPUT" "State: Waiting on is $ws"
    [ "$ns" = present ] || assert_contains "$OUTPUT" "State: Next is $ns"
    run bash .prdkit/scripts/bash/doctor.sh --json
    assert_eq 0 "$STATUS" 'ordinary doctor remains advisory'
    advises="$(jq -r '.advisories[]' <<< "$OUTPUT")"
    for item in "Waiting on is $ws" "Next is $ns"; do
        if [[ "$item" == *' is present' ]]; then assert_not_contains "$advises" "$probe (## State): ${item% present} "
        else assert_contains "$advises" "$probe (## State): $item"; fi
    done
done
rm "$probe"
printf '# Demo — lifecycle\n\n**Now**: MVP since 2026-10-01 · **Next**: Private preview\n' > specs/product/lifecycle.md
cat > specs/product.md <<'MD'
# Demo — product

## Requirements

- **R-01 Greet users** (validated, from: mvp): the user sees a greeting.
- **R-02 Export CSV** (hypothesis, from: ga): planned: 004-export. Users export their data.
- **R-03 Old greeting** (validated): retired: replaced by R-01.
- **R-04 Import CSV** (validated, planned: 007-import): users import their data.
- **R-05 Legacy greeting** (hypothesis, from: ga): Retired: replaced by R-01.

## Qualities

- **Q-01 Fast greeting** (hypothesis): p95 under 1 s. Enforced by: unenforced.
- **Q-02 Small pages** (hypothesis): under 100 KB per page on a slow network. Enforced by:
  unenforced.
- **Q-03 Readable pages** (hypothesis): body text at 16 px or more. Enforced by: test_pages.
- **Q-04 Quiet errors** (hypothesis): no stack traces shown to users. Enforced by: Unenforced.
- **Q-05 Calm pages** (hypothesis): no pop-ups.
- **Q-06 Short pages** (hypothesis): under 50 KB a page. Enforced
  by: test_pages.
- **Q-07 Fast search** (hypothesis): p95 under 1 s.
  - Enforced by: test_search.
- **Q-08 Small icons** (hypothesis): under 2 KB. ENFORCED BY: test_icons.
- **Q-09 Steady pages** (hypothesis): no layout shift. Enforced by: test_layout.
  - Was unenforced until the layout test landed.
- **Q-10 Light fonts** (hypothesis): under 100 KB of fonts. Enforced by:
  - unenforced.
MD
mkdir -p specs/decisions
printf '# D-01 Use server rendering\n\nWhy: pages work without scripts.\n' > specs/decisions/D-01.md
cat > specs/architecture.md <<'MD'
# Demo — architecture

## Parts

| Part | Purpose | Maturity | Owns data | Serves | Spec |
|------|---------|----------|-----------|--------|------|
| P1 Web | serves pages; offline planned: 009-offline | validated | none | R-01 | parts/p1-web.md |
| P2 Export | exports data | hypothesis, planned: 004-export | files | R-02 | note below |

## Data

- P1 Web keeps no data; its page cache was retired: the CDN serves pages.

## Retired

- P3 Mailer: retired: now a component of P1.
- **P3.B-01 Send receipt**: retired: now P1.B-02.
MD
cat > specs/parts/p1-web.md <<'MD'
# P1 Web

## Invariants

- **P1.I-01 No names in logs**: never logs user names. Enforced by: unenforced.
- **P1.I-02 Escaped output**: every page escapes user text.
- **P1.I-03 Short links**: under 80 characters. Test: test_links.
MD
cat > specs/changes/004-export.md <<'MD'
# Change: Export CSV for users

**Opened**: 2026-10-10 · **Parts**: P2 · **Tier**: T1 · **Parent**: none

## Acceptance

| Item | Proves | Check | Attempts | Result |
|------|--------|-------|----------|--------|
| A1 | R-02 | export test | 1 | PASS |
| A2 | R-02 | live export | 3 | FAIL |

## State

**Step**: building
**Waiting on**: owner: pick an export library
**Next**: write the alternatives note
MD
cat > specs/changes/005-copy.md <<'MD'
# Change: Copy edits

**Opened**: 2026-10-16 · **Parts**: P1 · **Tier**: T0 · **Parent**: none

## State

**Step**: review
**Waiting on**: nothing
**Next**: merge
MD
cat > specs/inbox.md <<'MD'
# Owner inbox

<!-- <date> <owner|agent> "<words>" → open
2020-01-01 owner "a format example, never parsed" → open -->

Notes that are not an inbox line

## Waiting for you

### Add CSV export
*2026-10-01 · owner · folded: 004-export*

### Managed export service or library?
*2026-10-05 · agent · open*

### Ship before the fair
*2026-10-06 · agent*

### Go ahead with the export
*2026-10-16T09:10Z · owner · processing*

### Keep the CSV header row?
*2026-10-08 · agent · open*

1. **Keep it (Recommended)**: spreadsheets read it.
2. **Drop it**: smaller files.
MD
cat > specs/records.md <<'MD'
# Records

<!-- HOLD <id> owner=<name> scope=<...> since=<date> until=<date|condition> — <reason> -->
HOLD H-1 owner=alex scope=P2 since=2026-10-01 until=2026-10-05 — "pause export" (owner, 2026-10-01)
HOLD H-2 owner=alex scope=env:TEST since=2026-10-01 until=v2 and the security review — "synthetic until v2" (owner)
WAIVER W-1 owner=alex check=A2 scope=004-export expires=2026-12-01 — "skip live" (owner, 2026-10-02)
WAIVER W-2 owner=alex check=A1 scope=004-export expires=2026-10-05 — "skip preview" (owner, 2026-10-02)
DEPLOY web env=prod rev=HEADREV date=2026-10-11 by=https://example.invalid/run/2
DEPLOY web env=prod rev=0000000 date=2026-10-09 by=https://example.invalid/run/1
DEPLOY web env=test rev=none date=2026-10-12 by=agent — test environment torn down
MD
git add -A >/dev/null; git commit -qm spec >/dev/null
DEPLOYED="$(git rev-parse HEAD)"
sed -i.bak "s/HEADREV/$DEPLOYED/" specs/records.md && rm -f specs/records.md.bak
echo more > more.txt; git add -A >/dev/null; git commit -qm "after deploy" >/dev/null
git branch 006-stale "$DEPLOYED"; git checkout -q 006-stale; echo s > s.txt; git add s.txt; git commit -qm stale >/dev/null; git checkout -q -
# A squash merge: the default branch already has the branch's version of every file it changed.
git branch 008-squashed "$DEPLOYED"; git checkout -q 008-squashed; echo more > more.txt; git add more.txt; git commit -qm squashed >/dev/null; git checkout -q -
before="$(git status --porcelain; git show-ref; cat specs/*.md specs/changes/*.md)"

it "true now: maturity, planned, retired and unenforced items with titles"
run bash "$STATUS_SH"
assert_eq 0 "$STATUS" "status exits 0"
assert_contains "$OUTPUT" "Requirements: 3 (1 hypothesis, 2 validated), 2 retired" "requirement counts; a capitalized Retired: counts"
assert_contains "$OUTPUT" "R-04 Import CSV (planned: 007-import)" "maturity and planned share parentheses"
assert_contains "$OUTPUT" "Q-02 Small pages" "a flag on a continuation line counts"
assert_not_contains "$OUTPUT" "Q-03 Readable pages" "an enforced quality is not unenforced"
assert_contains "$OUTPUT" "Decisions: 1" "decision files counted"
assert_contains "$OUTPUT" "Parts: 2 (1 hypothesis, 1 validated), 1 retired" "parts from the architecture table and the Retired list, not from a bullet elsewhere"
assert_contains "$OUTPUT" "R-02 Export CSV (planned: 004-export)" "planned item with its change"
assert_contains "$OUTPUT" "  Stage: MVP; next: Private preview" "the current and next stage"
assert_contains "$OUTPUT" "For later stages, not needed now: R-02 (ga)" "a later-stage item; a retired one is not listed"
assert_contains "$OUTPUT" "P2 Export (planned: 004-export)" "a part is planned from its Maturity cell"
assert_not_contains "$OUTPUT" "P1 Web (planned" "planned: in another cell does not mark the part"
assert_contains "$OUTPUT" "Q-01 Fast greeting" "unenforced quality listed"
assert_contains "$OUTPUT" "Q-04 Quiet errors" "a capitalized Unenforced counts"
assert_contains "$OUTPUT" "P1.I-01 No names in logs" "unenforced invariant listed"
assert_contains "$OUTPUT" "Q-05 Calm pages" "a quality naming nothing that keeps it true is unenforced"
assert_contains "$OUTPUT" "P1.I-02 Escaped output" "so is such an invariant"
assert_not_contains "$OUTPUT" "Q-06 Short pages" "Enforced by wrapped across lines names its check"
assert_not_contains "$OUTPUT" "Q-07 Fast search" "so does Enforced by in a sub-bullet"
assert_not_contains "$OUTPUT" "Q-08 Small icons" "in any case"
assert_not_contains "$OUTPUT" "Q-09 Steady pages" "the label's own value decides, not unenforced elsewhere in the item"
assert_contains "$OUTPUT" "Q-10 Light fonts" "even when that value opens the next sub-bullet"
assert_contains "$OUTPUT" "P1.I-03 Short links" "an invariant names its check after Enforced by, not Test"

it "in flight: step, age, acceptance, attempts, stalls and what each waits on"
assert_contains "$OUTPUT" "004-export — Export CSV for users" "change with its title"
assert_contains "$OUTPUT" "step building, opened 7 days ago; acceptance 1/2 passed, 1 failing or blocked, up to 3 attempts" "progress line"
assert_contains "$OUTPUT" "stalled: A2" "stall budget reached"
assert_contains "$OUTPUT" "waiting on: owner: pick an export library" "waiting on"
assert_contains "$OUTPUT" "006-stale (last commit" "unmerged branch listed"
assert_contains "$OUTPUT" ", possibly squash-merged)" "squash-merged branch labelled"
assert_eq 1 "$(printf '%s\n' "$OUTPUT" | grep -c 'possibly squash-merged')" "only the squash-merged branch is labelled"

it "live: latest deploy per app and environment, and what is merged but not deployed"
assert_contains "$OUTPUT" "web prod: $DEPLOYED on 2026-10-11 (1 commit(s) on" "newest deploy wins and the gap is counted"
assert_not_contains "$OUTPUT" "0000000 on" "older deploy superseded"
assert_contains "$OUTPUT" "web test: nothing deployed since 2026-10-12" "known-empty environment"

it "hold reminders and waiver expiry, owner queue with age and missing dispositions"
assert_contains "$OUTPUT" "HOLD H-1 on P2 by alex, until 2026-10-05 — DUE, still applies; owner to confirm or lift" "due hold flagged"
assert_contains "$OUTPUT" "HOLD H-2 on env:TEST by alex, until v2 and the security review" "a condition keeps all its words"
assert_contains "$OUTPUT" "WAIVER W-1 on 004-export (check A2) by alex, until 2026-12-01" "active waiver"
assert_contains "$OUTPUT" "WAIVER W-2 on 004-export (check A1) by alex, until 2026-10-05 — EXPIRED, no longer applies" "expired waiver"
assert_contains "$OUTPUT" "2026-10-05 agent, 12 days:" "open question with age"
assert_contains "$OUTPUT" "(no disposition)" "line without a disposition surfaced"
assert_not_contains "$OUTPUT" "Add CSV export" "folded line is not queued"
assert_not_contains "$OUTPUT" "format example" "comment lines are never parsed"
assert_contains "$OUTPUT" "Go ahead with the export" "timestamped owner direction is visible"
assert_contains "$OUTPUT" "2026-10-08 agent, 9 days: Keep the CSV header row?" "a headed item is queued by its title"
assert_not_contains "$OUTPUT" "Notes that are not" "an unparsed line is not queued"

it "the longest pole is the stalled item and what it waits on"
assert_contains "$OUTPUT" "004-export acceptance A2 (stalled, up to 3 attempts) — waits on owner: pick an export library" "longest pole named"
assert_contains "$OUTPUT" "Merged, live and validated are distinct" "claims kept distinct"

it "JSON carries the same derived state and parses"
run bash "$STATUS_SH" --json
assert_eq 0 "$STATUS" "json exits 0"
assert_eq 'H-1:due H-2:active W-1:active W-2:expired' "$(jq -r '[.holds[] | .id+":"+.state] | join(" ")' <<< "$OUTPUT")" "only the past-date hold changes state"
assert_contains "$OUTPUT" '"layout":"1.0"' "layout"
assert_contains "$OUTPUT" '"stage":{"now":"MVP","next":"Private preview","later":"R-02 (ga)"}' "the stage"
assert_contains "$OUTPUT" '"id":"R-02","title":"Export CSV","maturity":"hypothesis","planned":"004-export"' "item"
assert_contains "$OUTPUT" '"max_attempts":3,"stalled":"A2"' "acceptance summary"
assert_contains "$OUTPUT" '"commits_behind_default":"1"' "deploy gap"
assert_contains "$OUTPUT" '"env":"test","rev":"none","live":false' "known-empty environment"
assert_contains "$OUTPUT" '"id":"D-01","title":"Use server rendering","maturity":"","planned":"","retired":false,"unenforced":false,"at":"specs/decisions/D-01.md:1"' "decision row fields"
assert_contains "$OUTPUT" '"branch":"008-squashed","last_commit":' "squashed branch in JSON"
assert_contains "$OUTPUT" '"possibly_squash_merged":true' "squash flag in JSON"
assert_contains "$OUTPUT" '"longest_pole":{"item":"004-export acceptance A2' "longest pole"
assert_contains "$OUTPUT" '"readiness":"requires-evidence-review"' "never a readiness claim"
if command -v python3 >/dev/null 2>&1; then
    if printf '%s' "$OUTPUT" | python3 -c 'import json,sys; json.load(sys.stdin)' 2>/dev/null; then _ok "valid JSON"; else _no "valid JSON" "$OUTPUT"; fi
fi

it "without stalls, the oldest waiting change is the longest pole"
sed -i.bak 's/| 3 | FAIL |/| 1 | FAIL |/' specs/changes/004-export.md && rm -f specs/changes/004-export.md.bak
run bash "$STATUS_SH"
assert_contains "$OUTPUT" "004-export — waits on owner: pick an export library" "waiting change named"
git checkout -q -- specs/changes/004-export.md

it "status is read-only"
assert_eq "$before" "$(git status --porcelain; git show-ref; cat specs/*.md specs/changes/*.md)" "no file, index or ref changes"

it "compaction is due after ten closed changes since the last pass, and only then"
mkdir -p .prdkit/history
{ i=1; while [ "$i" -le 9 ]; do printf -- '- 2026-10-%02d %03d-c: done — R-01 — #%d\n' "$i" "$((i + 100))" "$i"; i=$((i + 1)); done; } > .prdkit/history/log.md
run bash "$STATUS_SH"
assert_not_contains "$OUTPUT" "Compaction due" "nine closed changes are not yet due"
printf -- '- 2026-10-10 110-c: done — R-01 — #10\n' >> .prdkit/history/log.md
run bash "$STATUS_SH"
assert_contains "$OUTPUT" "Compaction due: 10 changes closed and no pass recorded in .prdkit/history/log.md" "ten with no pass on record"
printf -- '- 2026-10-10 compaction: tightened P1\n' >> .prdkit/history/log.md
run bash "$STATUS_SH"
assert_not_contains "$OUTPUT" "Compaction due" "a pass resets the count"
{ i=1; while [ "$i" -le 10 ]; do printf -- '- 2026-10-%d %03d-c: done — R-01 — #%d\n' "$((i < 2 ? 10 : i))" "$((i + 110))" "$i"; i=$((i + 1)); done; } >> .prdkit/history/log.md
run bash "$STATUS_SH"
assert_contains "$OUTPUT" "Compaction due: 10 changes closed since the last pass (2026-10-10)" "entries after the pass count, by line order: same-day and unpadded dates too"
run bash "$STATUS_SH" --json
assert_contains "$OUTPUT" '"compaction":{"closed_since_last":10,"last":"2026-10-10","due":true}' "JSON carries it"
printf -- '- 2026-10-11 compaction: split P2\n' >> .prdkit/history/log.md
{ i=1; while [ "$i" -le 9 ]; do printf -- '- 2026-10-11 %03d-c: done — R-01 — #%d\n' "$((i + 120))" "$i"; i=$((i + 1)); done; } >> .prdkit/history/log.md
run bash "$STATUS_SH" --json
assert_contains "$OUTPUT" '"compaction":{"closed_since_last":9,"last":"2026-10-11","due":false}' "oldest first: the entries below the latest of several passes"
rm .prdkit/history/log.md

it "in a newest-first log, the changes above the latest compaction line count"
newest_log() { # first change number, last, day of month: entries from the newest down
    i="$1"; while [ "$i" -ge "$2" ]; do printf -- '- 2026-10-%02d %03d-c: done — R-01 — #%d\n' "$3" "$i" "$i"; i=$((i - 1)); done
}
{ printf '# Closed changes\n\n'; newest_log 176 101 20; printf -- '- 2026-10-01 100-c: first — R-01 — #1\n'; } > .prdkit/history/log.md
run bash "$STATUS_SH"
assert_contains "$OUTPUT" "Compaction due: 77 changes closed and no pass recorded in .prdkit/history/log.md" "no pass: every entry counts"
{ printf '# Closed changes\n\n- 2026-10-21 compaction: tightened P1\n'; sed -n '3,$p' .prdkit/history/log.md; } > .prdkit/history/log.next
mv .prdkit/history/log.next .prdkit/history/log.md
run bash "$STATUS_SH" --json
assert_contains "$OUTPUT" '"compaction":{"closed_since_last":0,"last":"2026-10-21","due":false}' "a pass on top counts nothing below it"
{ printf '# Closed changes\n\n'; newest_log 186 177 22; printf -- '- 2026-10-22 compaction: split P2\n'; sed -n '3,$p' .prdkit/history/log.md; } > .prdkit/history/log.next
mv .prdkit/history/log.next .prdkit/history/log.md
run bash "$STATUS_SH"
assert_contains "$OUTPUT" "Compaction due: 10 changes closed since the last pass (2026-10-22)" "only the entries above the latest of several passes, same-day ones too"
{ printf '# Closed changes\n\n'; newest_log 187 187 23; sed -n '3,$p' .prdkit/history/log.md; } > .prdkit/history/log.next
mv .prdkit/history/log.next .prdkit/history/log.md
run bash "$STATUS_SH" --json
assert_contains "$OUTPUT" '"compaction":{"closed_since_last":11,"last":"2026-10-22","due":true}' "a new entry on top adds to the count"
rm .prdkit/history/log.md

it "an unreadable tracked folded log refuses status and produces a structured doctor finding"
awk 'BEGIN { for (i = 101; i <= 110; i++) printf "- 2026-10-17 %d-c: done\n", i }' > .prdkit/history/log.md
git add -- .prdkit/history/log.md
run bash "$STATUS_SH" --json
assert_eq 0 "$STATUS" "status succeeds while the folded log is readable"
assert_contains "$OUTPUT" '"compaction":{"closed_since_last":10,"last":null,"due":true}' "ten readable closes make compaction due"
chmod 000 .prdkit/history/log.md || exit 1
if cat .prdkit/history/log.md >/dev/null 2>&1; then
    _ok "skipped unreadable-log checks: this user can read mode-000 files"
else
    run env LC_ALL=C awk 1 .prdkit/history/log.md
    log_read_status="$STATUS"
    run bash -c 'bash "$1" --json 2> status.stderr' _ "$STATUS_SH"
    assert_eq "$log_read_status" "$STATUS" "status preserves the native read failure"
    assert_eq '' "$OUTPUT" "status emits no JSON rather than due:false"
    assert_contains "$(cat status.stderr)" ".prdkit/history/log.md" "status names the unreadable log on stderr"
    run bash -c 'bash "$1" --json 2> doctor.stderr' _ "$PROJ/.prdkit/scripts/bash/doctor.sh"
    assert_eq 1 "$STATUS" "doctor exits with a finding rather than the raw read error"
    assert_eq fail "$(jq -r '.result' <<< "$OUTPUT")" "doctor emits valid failure JSON"
    assert_contains "$(jq -r '.findings[]' <<< "$OUTPUT")" "Compaction reader failed:" "doctor reports unverified compaction"
    assert_not_contains "$OUTPUT" "Compaction due" "doctor does not infer a compaction count"
    rm status.stderr doctor.stderr
fi
chmod 600 .prdkit/history/log.md
git rm -fq -- .prdkit/history/log.md

it "unsupported spec layouts stop status"
mkdir -p specs/targets/t1; : > specs/targets/t1/target.md
run bash "$STATUS_SH" --json
assert_eq 1 "$STATUS" "status fails rather than reporting incomplete state"
assert_contains "$OUTPUT" "specs/changes/<id>.md records" "current layout named"
rm specs/targets/t1/target.md

it "the parts table's Maturity column is found by its header"
P11="$(make_inited_project)"; track_tmp "$P11"
mkdir -p "$P11/specs"
cat > "$P11/specs/architecture.md" <<'MD'
# Demo — architecture

| Part | What it is | Why it exists | Components | Owns data | Maturity | Spec |
|------|------------|---------------|------------|-----------|----------|------|
| P1 Web | pages | J-01 | render | none | validated | none yet |
| P2 Store | database | J-01 | tables | rows | hypothesis | none yet |
MD
run bash -c "cd '$P11' && bash .prdkit/scripts/bash/status.sh"
assert_contains "$OUTPUT" "Parts: 2 (1 hypothesis, 1 validated)" "maturity read from the sixth column"

it "unknown options are usage errors"
run bash "$STATUS_SH" --target T-1
assert_eq 2 "$STATUS" "0.x filters are gone"

# --- A second project: worktrees, passes on a late attempt, deploys ahead of the default branch.
P2="$(make_inited_project)"; track_tmp "$P2"
P2="$(cd "$P2" && pwd -P)"
cd "$P2" || exit 1
mkdir -p specs; printf '# Demo\n\n## Requirements\n\n- **R-01 Greet** (validated): a greeting.\n' > specs/product.md
git add -A >/dev/null; git commit -qm spec >/dev/null
MAIN_BRANCH="$(git symbolic-ref --short HEAD)"

it "an open change in a worktree shows from the main checkout, with where it lives"
run bash "$P2/.prdkit/scripts/bash/new-change.sh" --json --short-name greet "Warmer greeting"
assert_eq 0 "$STATUS" "change created in a worktree"
run bash "$P2/.prdkit/scripts/bash/status.sh"
assert_contains "$OUTPUT" "001-greet — Warmer greeting" "worktree change listed from main"
assert_contains "$OUTPUT" "in .worktrees/001-greet" "its location shown"
assert_not_contains "$OUTPUT" "No open changes." "main does not claim no open changes"
run bash "$P2/.prdkit/scripts/bash/status.sh" --json
assert_contains "$OUTPUT" '"location":".worktrees/001-greet"' "location in JSON"

run bash "$P2/.prdkit/scripts/bash/status.sh" --checkout-only --json
assert_eq 0 "$STATUS" "$OUTPUT"
assert_eq '[]' "$(jq -c .changes <<< "$OUTPUT")" "qualification ignores the sibling"
run bash "$P2/.prdkit/scripts/bash/status.sh" --focus greet
assert_eq 0 "$STATUS" "$OUTPUT"
assert_eq "001-greet" "$(jq -r '.change.id' <<< "$OUTPUT")" "focus locates sibling work"
assert_contains "$(jq -r '.change.location' <<< "$OUTPUT")" "001-greet"
run bash "$P2/.prdkit/scripts/bash/status.sh" --focus greet --checkout-only
assert_eq 1 "$STATUS" "qualification cannot select a sibling"
assert_contains "$OUTPUT" "no open change matches"

it "each checkout sees its own version of the same record"
mkdir -p specs/changes
sed 's/^\*\*Step\*\*: .*/**Step**: local copy/' .worktrees/001-greet/specs/changes/001-greet.md > specs/changes/001-greet.md
run bash "$P2/.prdkit/scripts/bash/status.sh"
assert_eq 1 "$(printf '%s\n' "$OUTPUT" | sed -n '/^In flight$/,/^Live$/p' | grep -c '001-greet — Warmer greeting')" "one in-flight row for the id"
assert_contains "$OUTPUT" "local copy" "main shows its own copy"
printf 'HOLD H-9 owner=alex scope=001-greet since=2026-10-01 until=review — pause greeting\n' > .worktrees/001-greet/specs/records.md
use_gh_stub
git remote add origin https://github.com/owner/example.git || exit 1
run bash "$P2/.prdkit/scripts/bash/status.sh" --focus greet --local-only
assert_eq 0 "$STATUS" "$OUTPUT"
assert_eq '' "$(cat "$GH_STUB_DIR/requests")" 'local-only skips the configured host'
assert_eq '[".",[],[".",".worktrees/001-greet"],"001-greet"]' \
    "$(jq -c '[.change.location,.holds,[.matching_checkouts[].location],.matching_checkouts[1].branch]' <<< "$OUTPUT")" \
    'focus discloses the named delivery branch even when this checkout wins'
run bash "$P2/.prdkit/scripts/bash/status.sh" --focus greet --checkout-only
assert_eq '["checkout",["."]]' "$(jq -c '[.checkout_scope,[.matching_checkouts[].location]]' <<< "$OUTPUT")"
assert_contains "$(cat "$GH_STUB_DIR/requests")" 'graphql' 'ordinary status can query merged PR counts'
git remote remove origin || exit 1
run bash -c 'cd .worktrees/001-greet && bash .prdkit/scripts/bash/status.sh --focus 001-greet --checkout-only'
assert_eq '[".","001-greet","H-9"]' "$(jq -c '[.change.location,.matching_checkouts[0].branch,.holds[0].id]' <<< "$OUTPUT")" \
    'delivery recheck keeps its own branch and hold without scanning siblings'
rm .worktrees/001-greet/specs/records.md
run bash -c 'cd .worktrees/001-greet && bash .prdkit/scripts/bash/status.sh --json'
assert_eq 0 "$STATUS" "$OUTPUT"
assert_eq . "$(jq -r '.changes[0].location' <<< "$OUTPUT")" "linked checkout sees its own copy"
assert_not_contains "$OUTPUT" "local copy"
mv .worktrees/001-greet/specs/changes/001-greet.md "$_SCRATCH_CWD/linked"
run bash "$P2/.prdkit/scripts/bash/status.sh" --focus greet --local-only
assert_eq '[true,false]' "$(jq -c '[.matching_checkouts[].has_record]' <<< "$OUTPUT")" \
    'focus still lists the named delivery branch when only the invoking checkout has a record'
printf 'unterminated' > .worktrees/001-greet/specs/changes/001-greet.md
run bash "$P2/.prdkit/scripts/bash/status.sh" --json
assert_eq 0 "$STATUS" "a shadowed sibling record is not parsed"
mv "$_SCRATCH_CWD/linked" .worktrees/001-greet/specs/changes/001-greet.md
rm -f specs/changes/001-greet.md

it "task parts use the inventory of the checkout containing the winning record"
mkdir -p specs/parts .worktrees/001-greet/specs/parts
printf '# P9 Root only\n' > specs/parts/p9-root.md
printf '# P8 Child only\n' > .worktrees/001-greet/specs/parts/p8-child.md
probe=.worktrees/001-greet/specs/changes/001-greet.md
cp "$probe" "$_SCRATCH_CWD/original-change"
cat > "$probe" <<'MD'
# Change: Warmer greeting
**Parts**: P8, P9
## Tasks
- [x] (P8) Known in the worktree
- [x] (P9) Not known in the worktree
MD
run bash "$P2/.prdkit/scripts/bash/status.sh" --json
assert_eq 0 "$STATUS"
assert_eq '[{"part":"P8","checked":1,"total":1}]' "$(jq -c '.changes[0].tasks_by_part' <<< "$OUTPUT")"
assert_eq '[{"part":"P9","line":5,"reason":"unknown"}]' "$(jq -c '.changes[0].invalid_task_parts' <<< "$OUTPUT")"
run bash "$P2/.prdkit/scripts/bash/status.sh"
assert_contains "$OUTPUT" "unknown task part P9"
assert_not_contains "$OUTPUT" "tasks: P9"
mv "$_SCRATCH_CWD/original-change" "$probe"
rm specs/parts/p9-root.md .worktrees/001-greet/specs/parts/p8-child.md

it "a change the root's log records as closed is not open, though an older worktree carries it"
mkdir -p .prdkit/history
printf -- '- 2026-10-19 001-greet: warmer greeting — R-01 — #1\n' > .prdkit/history/log.md
run bash "$P2/.prdkit/scripts/bash/status.sh"
assert_not_contains "$OUTPUT" "001-greet — Warmer greeting" "closed on the default branch"
rm -f .prdkit/history/log.md

it "an item passed on its third attempt is not stalled"
cat > .worktrees/001-greet/specs/changes/001-greet.md <<'MD'
# Change: Warmer greeting

**Opened**: 2026-10-15 · **Parts**: P1 · **Tier**: T1 · **Parent**: none

## Acceptance

| Item | Proves | Check | Attempts | Result |
|------|--------|-------|----------|--------|
| A1 | R-01 | greeting test | 3 | PASS |
| A2 | R-01 | live greeting | 3 | NOT_APPLICABLE |
| A3 | R-01 | owner trial | 2 | BLOCKED |

## State

**Step**: review
**Waiting on**: nothing
**Next**: merge
MD
run bash "$P2/.prdkit/scripts/bash/status.sh"
assert_contains "$OUTPUT" "stalled: A3 (" "only the unpassed item is stalled"
assert_not_contains "$OUTPUT" "stalled: A1" "a late pass is not a stall"
run bash "$P2/.prdkit/scripts/bash/status.sh" --json
assert_contains "$OUTPUT" '"max_attempts":3,"stalled":"A3"' "JSON agrees"

it "a deploy ahead of the default branch never reads as matching it"
git checkout -q -b hotfix; echo fix > fix.txt; git add fix.txt; git commit -qm hotfix >/dev/null
AHEAD="$(git rev-parse HEAD)"; git checkout -q "$MAIN_BRANCH"
printf '# Records\n\nDEPLOY web env=prod rev=%s date=2026-10-16 by=agent\n' "$AHEAD" > specs/records.md
run bash "$P2/.prdkit/scripts/bash/status.sh"
assert_contains "$OUTPUT" "(1 deployed commit(s) not on $MAIN_BRANCH)" "ahead is named"
assert_not_contains "$OUTPUT" "matches $MAIN_BRANCH" "no false match"
echo more > more.txt; git add more.txt; git commit -qm more >/dev/null
run bash "$P2/.prdkit/scripts/bash/status.sh"
assert_contains "$OUTPUT" "(1 commit(s) on $MAIN_BRANCH not deployed, 1 deployed commit(s) not on $MAIN_BRANCH)" "diverged both ways"
run bash "$P2/.prdkit/scripts/bash/status.sh" --json
assert_contains "$OUTPUT" '"commits_behind_default":"1","commits_not_on_default":"1"' "JSON counts both ways"

it "status never fetches a missing object in a partial clone"
ORIGIN="$(mktemp -d)"; track_tmp "$ORIGIN"
git -C "$ORIGIN" init -q; git -C "$ORIGIN" config uploadpack.allowfilter true
cp -R "$P2/.product-kit" "$ORIGIN/"; : > "$ORIGIN/a.txt"
git -C "$ORIGIN" add -A >/dev/null; git -C "$ORIGIN" -c user.name=t -c user.email=t@e commit -qm one >/dev/null
CLONE="$(mktemp -d)"; track_tmp "$CLONE"; rmdir "$CLONE"
if git clone -q --filter=blob:none "file://$ORIGIN" "$CLONE" 2>/dev/null; then
    ( cd "$CLONE" && bash .product-kit/scripts/init.sh ) >/dev/null 2>&1
    : > "$ORIGIN/b.txt"; git -C "$ORIGIN" add b.txt; git -C "$ORIGIN" -c user.name=t -c user.email=t@e commit -qm two >/dev/null
    mkdir -p "$CLONE/specs"
    printf 'DEPLOY web env=prod rev=%s date=2026-10-16 by=agent\n' "$(git -C "$ORIGIN" rev-parse HEAD)" > "$CLONE/specs/records.md"
    objects_before="$(find "$CLONE/.git/objects" -type f | wc -l)"
    run bash -c "cd '$CLONE' && bash .prdkit/scripts/bash/status.sh"
    assert_eq "$objects_before" "$(find "$CLONE/.git/objects" -type f | wc -l)" "no object fetched"
    case "$OUTPUT" in
        *"revision not resolvable here"*|*"Git is older than 2.45"*) _ok "the missing revision stays unknown" ;;
        *) _no "the missing revision stays unknown" "$OUTPUT" ;;
    esac
    # Git without GIT_NO_LAZY_FETCH would fetch: a partial clone is spotted by its promisor remote
    # (git clone --filter sets no extensions.partialclone) and the object reads are skipped.
    FAKE="$(mktemp -d)"; track_tmp "$FAKE"
    # shellcheck disable=SC2016  # the stub's own $1 and $@, expanded when it runs
    printf '#!/bin/sh\nif [ "$1" = version ]; then echo "git version 2.39.3"; exit 0; fi\nexec "%s" "$@"\n' "$(command -v git)" > "$FAKE/git"
    chmod +x "$FAKE/git"
    printf 'DEPLOY web env=prod rev=%s date=2026-10-16 by=agent\n' "$(git -C "$CLONE" rev-parse HEAD)" > "$CLONE/specs/records.md"
    run bash -c "cd '$CLONE' && PATH='$FAKE':\"\$PATH\" bash .prdkit/scripts/bash/status.sh"
    assert_contains "$OUTPUT" "distance unknown: this partial clone's Git is older than 2.45" "older Git skips the object reads"
    assert_eq "$objects_before" "$(find "$CLONE/.git/objects" -type f | wc -l)" "still no object fetched"
else
    _ok "partial clone unavailable here; skipped"
fi

it "a squash-merged branch stays labelled after the default branch changes its files again"
SQ="$(mktemp -d)"; track_tmp "$SQ"
sq() { git -C "$SQ" -c user.name=t -c user.email=t@e "$@"; }
git -C "$SQ" init -q; git -C "$SQ" symbolic-ref HEAD refs/heads/main
cp -R "$P2/.product-kit" "$SQ/"; : > "$SQ/a.txt"; sq add -A >/dev/null; sq commit -qm one >/dev/null
( cd "$SQ" && bash .product-kit/scripts/init.sh ) >/dev/null 2>&1
sq checkout -q -b feat; echo v1 > "$SQ/x.txt"; echo y > "$SQ/y.txt"; sq add x.txt y.txt; sq commit -qm feat >/dev/null
sq checkout -q main; echo m > "$SQ/m.txt"; sq add m.txt; sq commit -qm work >/dev/null
# An open branch editing a file the default branch changes later: the scan runs and finds no match.
sq checkout -q -b edit-x; echo mine > "$SQ/x.txt"; sq add x.txt; sq commit -qm mine >/dev/null; sq checkout -q main
# GitHub's update-branch merges the default branch in; then the PR is squash-merged.
sq checkout -q feat; sq merge -q --no-edit main >/dev/null; sq checkout -q main
echo v1 > "$SQ/x.txt"; echo y > "$SQ/y.txt"; sq add x.txt y.txt; sq commit -qm "feat (#1)" >/dev/null
echo v2 > "$SQ/x.txt"; sq add x.txt; sq commit -qm later >/dev/null
sq checkout -q -b open-work; echo n > "$SQ/n.txt"; sq add n.txt; sq commit -qm open >/dev/null; sq checkout -q main
run bash -c "cd '$SQ' && bash .prdkit/scripts/bash/status.sh"
assert_contains "$OUTPUT" "feat (last commit" "the squashed branch is listed"
assert_eq 1 "$(printf '%s\n' "$OUTPUT" | grep -c 'possibly squash-merged')" "only one branch is labelled"
assert_eq 1 "$(printf '%s\n' "$OUTPUT" | grep 'feat (last commit' | grep -c 'possibly squash-merged')" "the squashed branch is labelled"
assert_contains "$OUTPUT" "edit-x (last commit" "the open branch is listed"

it "a branch whose objects a tree-filtered clone lacks is not called squash-merged"
git -C "$ORIGIN" checkout -q -b feat HEAD~1; : > "$ORIGIN/c.txt"; git -C "$ORIGIN" add c.txt
git -C "$ORIGIN" -c user.name=t -c user.email=t@e commit -qm feat >/dev/null; git -C "$ORIGIN" checkout -q -
TREE0="$(mktemp -d)"; track_tmp "$TREE0"; rmdir "$TREE0"
if git clone -q --filter=tree:0 "file://$ORIGIN" "$TREE0" 2>/dev/null; then
    ( cd "$TREE0" && bash .product-kit/scripts/init.sh ) >/dev/null 2>&1
    git -C "$TREE0" branch -q feat origin/feat
    run bash -c "cd '$TREE0' && bash .prdkit/scripts/bash/status.sh"
    assert_contains "$OUTPUT" "feat (last commit" "the branch is listed"
    assert_not_contains "$OUTPUT" "possibly squash-merged" "an unreadable diff is no squash evidence"
else
    _ok "tree-filtered clone unavailable here; skipped"
fi

it "every spec reader skips what Markdown renders as an example, and reads parts only from Parts tables"
# Generated cases: each form wraps one payload line that is hidden or live by its family's rule,
# the subset workflows/spec.md states (checked against a CommonMark/GFM renderer when written).
EX="$(make_inited_project)"; track_tmp "$EX"; mkdir -p "$EX/specs/changes"
hidden_forms="backtick tilde inner-fence tilde-info list-fence indent-blank indent-heading indent-tab"
hidden_forms="$hidden_forms block-comment inline-comment after-close after-table"
# A comment opened after prose and not closed on its line is literal, so what follows stays live.
live_forms="list-text paragraph-text code-span escaped tick-info trailing-closer longer-closer"
live_forms="$live_forms prose-open heading-open prose-comment"
# shellcheck disable=SC2016 # Markdown examples are literal text
example_case() { # form payload: lines that follow a heading
    case "$1" in indent-heading) ;; *) printf '\n' ;; esac
    case "$1" in
        backtick) printf '```\n%s\n```\n' "$2" ;;
        tilde) printf '~~~\n%s\n~~~\n' "$2" ;;
        inner-fence) printf '````md\n```\n%s\n```\n````\n' "$2" ;;
        tilde-info) printf '~~~ text\n%s\n~~~\n' "$2" ;;
        list-fence) printf -- '- example:\n\n  ```\n  %s\n  ```\n' "$2" ;;
        indent-blank) printf 'Example:\n\n    %s\n' "$2" ;;
        indent-heading) printf '    %s\n' "$2" ;;
        indent-tab) printf 'Example:\n\n\t%s\n' "$2" ;;
        block-comment) printf '<!--\n%s\n-->\n' "$2" ;;
        prose-comment) printf 'Prose <!-- note\nand %s\n-->\n' "$2" ;;
        inline-comment) printf 'Prose <!-- %s --> end.\n' "$2" ;;
        after-table) printf '| a | b |\n|---|---|\n| c | d |\n    %s\n' "$2" ;;
        list-text) printf -- '- item\n\n    %s\n' "$2" ;;
        paragraph-text) printf 'Prose\n    %s\n' "$2" ;;
        after-close) printf '<!-- note --> %s\n' "$2" ;;
        prose-open) printf 'Guidance lines start with <!-- and are ignored.\n\n%s\n' "$2" ;;
        heading-open) printf '### Notes <!-- keep sorted\n\n%s\n' "$2" ;;
        code-span) printf 'Use `<!--` then %s\n' "$2" ;;
        escaped) printf 'Use \\<!-- then %s\n' "$2" ;;
        tick-info) printf '```a`b\n%s\n' "$2" ;;
        trailing-closer) printf '```\nx\n``` not\n```\n%s\n' "$2" ;;
        longer-closer) printf '~~~\nx\n~~~~\n%s\n' "$2" ;;
    esac
    printf '\n'
}
n=10; want_planned=" 199-case"; want_items=" R-99"
{
    printf '# Demo — product\n\n'
    for form in $hidden_forms $live_forms; do
        printf '## Case %s\n' "$n"
        example_case "$form" "- **R-$n Case $n** (hypothesis, planned: 1$n-case): text."
        case " $live_forms " in *" $form "*)
            want_planned="$want_planned 1$n-case"
            # A bullet item starts its line; mid-line payloads are planned markers only.
            case "$form" in code-span|escaped|prose-comment) ;; *) want_items="$want_items R-$n" ;; esac ;;
        esac
        n=$((n + 1))
    done
    # Part rows count only in a table that a Part header starts, as GFM draws tables, except that a
    # Part header directly under another table still starts its own (legacy layout).
    printf '## Tables\n\n| Part | Kind | Maturity |\n|---|---|---|\n| P1 Live | app | hypothesis |\n'
    printf '<!-- the comment ends the table -->\n| P2 After comment | app | hypothesis |\n\n'
    printf '| Release | Compatibility |\n|---|---|\n| P3.2 stable | supported |\n| P9.1.1.1 deep | old |\n\n'
    printf '| Release | Compatibility |\n|---|---|\n| x | y |\n| Part | Kind | Maturity |\n|---|---|---|\n| P4 Adjacent | app | hypothesis |\n| P8 No closing pipe | app | hypothesis\n\n'
    printf '| Part | Kind | Maturity |\n---|---|---\n| P5 Live | app | hypothesis |\n\n| P6 After blank | app | hypothesis |\n\n'
    # A table row is one line, so a comment it opens and does not close is literal.
    printf '| Topic | Notes |\n|---|---|\n| First | <!-- open |\n| P9 Data | text |\n\n- **R-99 After table** (hypothesis, planned: 199-case): text.\n\n'
    printf '~~~\n| Part | Kind | Maturity |\n|---|---|---|\n| P7 Fenced | app | hypothesis |\n~~~\n'
} > "$EX/specs/product.md"
printf '# Change: Example\n\n**Opened**: 2026-10-10 · **Parts**: P1 P2 P3.2 P4 P5 P6 P7 · **Tier**: T1 · **Parent**: none\n\n## State\n\n**Step**: building\n' > "$EX/specs/changes/001-example.md"
words() { tr ' ' '\n' | sed '/^$/d' | sort -u | tr '\n' ' '; }
run bash -c 'cd "$1" && source .prdkit/scripts/bash/common.sh && source .prdkit/scripts/bash/spec-lib.sh && spec_planned_changes .' _ "$EX"
assert_eq "$(words <<< "$want_planned")" "$(words <<< "$OUTPUT")" "planned markers: exactly the live cases"
run bash -c 'cd "$1" && bash .prdkit/scripts/bash/status.sh --json' _ "$EX"
assert_eq "$(words <<< "P1 P4 P5 P8$want_items")" "$(jq -r '[.items[].id] | join(" ")' <<< "$OUTPUT" | words)" "status items and parts: exactly the live ones"
run bash -c 'cd "$1" && bash .prdkit/scripts/bash/bounds.sh 001-example' _ "$EX"
assert_contains "$OUTPUT" "Not in the parts table, so not in scope: P2 P3.2 P6 P7" "bounds scopes only Parts-table rows"
run bash -c 'cd "$1" && bash .prdkit/scripts/bash/doctor.sh' _ "$EX"
assert_contains "$OUTPUT" "Planned for no open change ($(words <<< "$want_planned" | wc -w | tr -d ' ')):" "doctor counts only the live planned markers"
assert_not_contains "$OUTPUT" "P9.1.1.1" "doctor: an ID-shaped first cell of another table is no part"
for form in $hidden_forms; do
    { printf '# Change: Example\n\n## State\n'; example_case "$form" '### Outcome checkpoint'; printf '**Outcome**: x\n'; } > "$EX/progress.md"
    run bash -c 'source "$1/.prdkit/scripts/bash/common.sh" && source "$1/.prdkit/scripts/bash/spec-lib.sh" && spec_change_progress "$1/progress.md"' _ "$EX"
    assert_eq "0:" "$STATUS:$OUTPUT" "an Outcome checkpoint heading in a $form example opens no checkpoint"
done

# A fence or line-start comment left open hides the rest of the file, so doctor names its opener.
# shellcheck disable=SC2016 # Markdown examples are literal text
for open_form in list-fence comment; do
    case "$open_form" in
        list-fence) printf -- '# Demo — product\n\n## Notes\n\n- A record looks like this:\n\n  ````md\n  **Outcome**: x\n  ```\n\n## Requirements\n\n- **R-01 Export** (hypothesis, planned: 099-export): text.\n' ;;
        comment) printf -- '# Demo — product\n\n## Notes\n\n<!-- drafting notes\n\n## Requirements\n\n- **R-01 Export** (hypothesis, planned: 099-export): text.\n' ;;
    esac > "$EX/specs/product.md"
    run bash -c 'cd "$1" && bash .prdkit/scripts/bash/doctor.sh --strict' _ "$EX"
    assert_eq 1 "$STATUS" "doctor fails on a $open_form left open"
    case "$open_form" in list-fence) at=7 ;; comment) at=5 ;; esac
    assert_contains "$OUTPUT" "Unclosed example at specs/product.md:$at:" "doctor names the $open_form opener"
done

it "coded changes use their full identity, not a shared slug, code or numeric prefix"
mixed="$(make_inited_project --host none)" || exit 1
track_tmp "$mixed"
mkdir -p "$mixed/specs/changes"
while read -r change date; do
    printf '# Change: Example\n\n**Opened**: %s\n\n## State\n\n**Step**: building\n**Waiting on**: nothing\n**Next**: deliver\n' \
        "$date" > "$mixed/specs/changes/$change.md"
done <<'ROWS'
001-export 2026-10-12
export-csv-k4m 2026-10-10
export-csv-p7 2026-10-11
1-k4m 2026-10-11
ROWS
cat > "$mixed/specs/product.md" <<'MD'
# Example

## Requirements

- **R-01 Export** (hypothesis, _planned: export-csv-k4m_): Export.
- **R-02 Preview** (hypothesis, planned: `1-k4m`): Preview.
- **R-03 Existing** (hypothesis, _planned: 001-export_): Existing.
- **R-04 Another** (hypothesis, _planned: export-csv-h6_): Another.
- **R-05 External** (hypothesis, planned: org-k4m/project#2): External.
MD
run bash "$mixed/.prdkit/scripts/bash/status.sh" --json
assert_eq 0 "$STATUS" "mixed status succeeds: $OUTPUT"
assert_eq '[["export-csv-k4m",1],["1-k4m",1],["export-csv-p7",0],["001-export",1]]' \
    "$(jq -c '[.changes[] | [.id,.planned_markers]]' <<< "$OUTPUT")" "chronology, full IDs and legacy number"
snapshot="$OUTPUT"
resolve() { run python3 -IB -X utf8 "$mixed/.prdkit/scripts/bash/record_signals.py" resolve "$1" <<< "$snapshot"; }
resolve export-csv-k4m
assert_eq '0:export-csv-k4m' "$STATUS:$OUTPUT" "exact full ID wins"
resolve p7
assert_eq '0:export-csv-p7' "$STATUS:$OUTPUT" "a two-character code must match exactly"
resolve export
assert_eq '0:001-export' "$STATUS:$OUTPUT" "exact slug before prefixes"
for handle in k4m export-csv; do
    resolve "$handle"
    assert_eq 1 "$STATUS" "ambiguous $handle"
    assert_contains "$OUTPUT" "export-csv-k4m (step 'building', opened '2026-10-10')" "show the candidates"
done
resolve k4
assert_eq 1 "$STATUS" "a short prefix does not select a code"
run bash "$mixed/.prdkit/scripts/bash/status.sh" --focus k4m
assert_eq 1 "$STATUS" "focus never guesses between two identical codes"
assert_contains "$OUTPUT" 'ambiguous change'
assert_contains "$OUTPUT" "export-csv-k4m (step 'building', opened '2026-10-10')"
assert_contains "$OUTPUT" "1-k4m (step 'building', opened '2026-10-11')"
run bash "$mixed/.prdkit/scripts/bash/status.sh" --focus
assert_eq 2 "$STATUS" "an empty focus must not silently return all changes"
run bash "$mixed/.prdkit/scripts/bash/status.sh" --focus export --focus p7
assert_eq 2 "$STATUS" "conflicting selection"
run bash "$mixed/.prdkit/scripts/bash/doctor.sh" --json
assert_eq 1 "$(jq '.trace["planned-unknown"]' <<< "$OUTPUT")" "only the absent code is unknown"
assert_contains "$OUTPUT" "export-csv-h6 at specs/product.md:" "missing sibling has an actionable location"
mkdir -p "$mixed/.prdkit/history"
printf -- '- 2026-10-11 export-csv-p7: other work\n' > "$mixed/.prdkit/history/log.md"
run bash "$mixed/.prdkit/scripts/bash/doctor.sh" --json
assert_contains "$OUTPUT" "export-csv-p7.md is open but the same ID is already in the closed log"
assert_not_contains "$OUTPUT" "export-csv-k4m.md is open" "sharing a slug is fine"

it "retained coded closes can exceed the platform argument limit"
awk 'BEGIN {
    for (i=1; i<=3600; i++) printf "- 2026-01-01 export-weekly-inventory-report-%04d-k4: done\n", i
    print "- 2026-01-02 compaction: folded"
}' > "$mixed/.prdkit/history/log.md"
run bash "$mixed/.prdkit/scripts/bash/status.sh" --json
assert_eq 0 "$STATUS" "read a large folded log: $OUTPUT"
assert_eq 4 "$(jq '.changes | length' <<< "$OUTPUT")" "all open siblings remain visible"
run bash "$mixed/.prdkit/scripts/bash/doctor.sh" --json
assert_contains "$OUTPUT" 'retain coded closes' "the archive only represents numbers"
rm "$mixed/.prdkit/history/log.md"

it "parent selection consumes the entire field across working and committed records"
child="$mixed/specs/changes/child-k4.md"
span="\`export-k4\`"
for value in 'export-k4' "$span" '[export-k4](export-k4.md)' 'export-k4 <!-- still active -->'; do
    printf '# Change: Child\n\n**Parent**: %s\n' "$value" > "$child"
    run bash "$mixed/.prdkit/scripts/bash/status.sh" --json
    assert_eq '["export-k4"]' "$(jq -c '[.outcome_progress[].id]' <<< "$OUTPUT")" "$value"
done
it "focus shows the missing parent and retains project-wide restrictions"
# Product-Kit covers: R-03
printf 'HOLD H-1 owner=alex scope=P1 since=2026-10-01 until=2026-10-02 — pause P1\n' > "$mixed/specs/records.md"
printf '## Waiting for you\n\n### Which scope?\n*2026-10-02 · agent · open*\n' > "$mixed/specs/inbox.md"
run bash "$mixed/.prdkit/scripts/bash/status.sh" --json --focus child
assert_eq 0 "$STATUS" "$OUTPUT"
assert_eq '["child-k4","export-k4",null,"H-1","requires-evidence-review",false,false]' \
    "$(jq -c '[.change.id,.outcome_progress[0].id,.outcome_progress[0].no_progress_changes,.holds[0].id,.readiness,has("changes"),has("items")]' <<< "$OUTPUT")"
assert_contains "$OUTPUT" "Which scope?"
rm "$mixed/specs/records.md" "$mixed/specs/inbox.md"

it "focus enriches the requested change without processing the backlog's task metadata"
# Product-Kit covers: R-02, R-03, Q-03
cat > "$mixed/specs/changes/export-k4.md" <<'MD'
# Change: Export
## State
### Outcome checkpoint
**Outcome**: Share a file
**Progress**: Preview is ready
**No-progress changes**: 3
MD
printf '\n## Tasks\n- [ ] T001 Confirm the format\n' >> "$child"
cat > "$mixed/specs/inbox.md" <<'MD'
### Which format?
*2026-10-01 · agent · open*

**ID**: IN-111111111111
**Revision**: 1
**Kind**: escalation
**Blocks**: child-k4 T001
MD
run bash "$mixed/.prdkit/scripts/bash/status.sh" --local-only --json
assert_eq 0 "$STATUS" "$OUTPUT"
expected="$(jq -c '[.changes[] | select(.id == "child-k4")] + [.outcome_progress,.inbox]' <<< "$OUTPUT")"
# Observe calls to the real reader rather than asserting elapsed time.
mkdir "$_SCRATCH_CWD/trace"
cat > "$_SCRATCH_CWD/trace/awk" <<'SH'
#!/usr/bin/env bash
file="${!#}"
case "$*" in *'mode=status '*'/specs/changes/'*.md) printf '%s\n' "${file##*/}" >> "$READS" ;; esac
exec "$REAL_AWK" "$@"
SH
chmod +x "$_SCRATCH_CWD/trace/awk"
reads="$_SCRATCH_CWD/metadata"
run env REAL_AWK="$(command -v awk)" READS="$reads" PATH="$_SCRATCH_CWD/trace:$PATH" \
    bash "$mixed/.prdkit/scripts/bash/status.sh" --local-only --focus child
assert_eq 0 "$STATUS" "$OUTPUT"
assert_eq "$expected" "$(jq -c '[.change,.outcome_progress,.inbox]' <<< "$OUTPUT")" "same change, parent and escalation as overview"
assert_eq '["the owner",["T001"],"reassess"]' "$(jq -c '[.change.waiting_on,.change.owner_blocked_tasks,.outcome_progress[0].count_signal]' <<< "$OUTPUT")"
assert_eq 'child-k4.md' "$(cat "$reads")" "only the selected record needs task metadata"
run bash "$mixed/.prdkit/scripts/bash/status.sh" --local-only --focus export-k4
assert_eq '["export-k4","reassess"]' "$(jq -c '.outcome_progress[0] | [.id,.count_signal]' <<< "$OUTPUT")" "the focused parent keeps its own checkpoint"
printf '# Change: Export\n' > "$mixed/specs/changes/export-k4.md"
run bash "$mixed/.prdkit/scripts/bash/status.sh" --local-only --focus export-k4
assert_eq '["export-k4","unknown"]' "$(jq -c '.outcome_progress[0] | [.id,.count_signal]' <<< "$OUTPUT")" "an unselected child still requires its parent checkpoint"
rm "$mixed/specs/inbox.md" "$mixed/specs/changes/export-k4.md"

it "focus cannot hide a failed inventory, duplicate header or misplaced outcome fields"
other="$mixed/specs/changes/other-p9.md"
printf 'unterminated' > "$other"
run bash "$mixed/.prdkit/scripts/bash/status.sh" --focus child
assert_eq 1 "$STATUS"
assert_contains "$OUTPUT" 'Invalid change record text'
printf '# Change: Other\n**Parts**: P1 · **Parts**: P2\n' > "$other"
run bash "$mixed/.prdkit/scripts/bash/status.sh" --focus child
assert_eq 1 "$STATUS"
assert_contains "$OUTPUT" 'Duplicate Parts field'
# Row encoding must not turn a separator into Markdown indentation. Inline
# comments inside a key disappear from the visible text in both modes.
for fields in '**No-progress changes**: 1' \
    $'\037<!-- example\n**No-progress changes**: 3\n-->' \
    '**No-progress<!-- x --> changes**: 3' \
    $'\037<!-- example\n**Progress<!-- note --> limit**: 2\n-->' \
    $'**Out<!-- todo -->come**: Ship\n**Milestone**: First\n**Progress**: Ready'; do
    printf '# Change: Other\n## State\n%s\n' "$fields" > "$other"
    for mode in overview focus; do
        args=(--json)
        if [ "$mode" = focus ]; then args=(--focus child); fi
        run bash -c 'out=$1; shift; bash "$@" > "$out"' _ "$_SCRATCH_CWD/status-out" \
            "$mixed/.prdkit/scripts/bash/status.sh" --local-only "${args[@]}"
        assert_eq 1 "$STATUS" "$mode rejects misplaced checkpoint fields"
        assert_contains "$OUTPUT" 'expected programme checkpoint fields'
        assert_eq 0 "$(wc -c < "$_SCRATCH_CWD/status-out" | tr -d '[:space:]')" "$mode emitted no JSON"
    done
done
rm "$other"

printf '# Change: Child\n\n**Opened**: 2026-01-02 <!-- · **Parent**: export-k4 · **Note**: example -->\n' > "$child"
run bash "$mixed/.prdkit/scripts/bash/status.sh" --json
assert_eq '[]' "$(jq -c .outcome_progress <<< "$OUTPUT")" "a commented Parent does not create an outcome"
printf '# Change: Parent\n' > "$mixed/specs/changes/export-k4.md"
for value in '../export-k4' export-k4M export-k4/other export-k4_other '[export-k4](other-k4.md)' $'export-k4\n**Parent**: other-k4' "$span"; do
    printf '# Change: Child\n\n**Parent**: %s\n' "$value" > "$child"
    git -C "$mixed" add specs/changes || exit 1
    tree="$(git -C "$mixed" write-tree)" || exit 1
    run bash -c 'source "$1/.prdkit/scripts/bash/spec-lib.sh"; spec_unclosed_changes "$1" "$2" --rows' _ "$mixed" "$tree"
    assert_eq 0 "$STATUS" "$OUTPUT"
    if [ "$value" = "$span" ]; then
        assert_not_contains "$OUTPUT" $'unclosed\037export-k4' "$value"
    else
        assert_contains "$OUTPUT" $'unclosed\037export-k4' "$value does not hide a record"
    fi
done

finish
