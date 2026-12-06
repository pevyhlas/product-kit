#!/usr/bin/env bash
# Inbox identity, pending-answer projection and reconciliation diagnostics, through installed helpers.
source "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
PROJ="$(make_inited_project)"; track_tmp "$PROJ"
cd "$PROJ" || exit 1
mkdir -p specs
STATUS_SH="$PROJ/.prdkit/scripts/bash/status.sh"
DOCTOR="$PROJ/.prdkit/scripts/bash/doctor.sh"
export PRDKIT_TODAY=2026-10-31

it "format examples never become pending questions or answers"
cp .prdkit/templates/inbox-template.md specs/inbox.md
run bash "$STATUS_SH" --json
run jq -e '.inbox == []' <<< "$OUTPUT"
assert_eq 0 "$STATUS" "commented template is empty"

cat > specs/inbox.md <<'MD'
# Owner inbox

## Waiting for you

### Which punctuation?
*2026-10-29 · agent · open*

**ID**: IN-111111111111
**Revision**: 2
**Kind**: decision
**Tags**: copy,ux

1. **none — No punctuation (Recommended)**: keep the greeting short.
2. **period — Add a period**: use a complete sentence.

**Answer**:
**Answer date**:
**Answer source**:
**Answer revision**:

<!-- **Answer**: a sample, not an answer -->
```markdown
**Answer**: period
```

### Greeting wording
*2026-10-28 · agent · open*

**ID**: IN-222222222222
**Revision**: 3
**Kind**: decision
**Tags**: copy, ux

1. **keep — Keep Welcome**: leave the greeting alone.
2. **hello — Use Hello (Recommended)**: replace Welcome.

**Answer**:
> hello — "Hello", in English.
> Record it now, implement later.
2026-10-30 owner requested that we hold checkout.
**Answer date**: 2026-10-30
**Answer source**: owner-message-1
**Answer revision**: 3

## To incorporate

### Release hold
*2026-10-30 · owner · processing*

**ID**: IN-333333333333
**Revision**: 1
**Kind**: direction
**Tags**: release
**Answer**: Do not release until I lift this hold.
**Answer date**: 2026-10-30
**Answer source**: owner-message-3
**Answer revision**: 1

MD
before="$(git status --porcelain; cat specs/inbox.md)"

it "status separates recorded answers and direction from questions, with identity and tags"
run bash "$STATUS_SH" --json
json="$OUTPUT"
assert_eq 0 "$STATUS" "status succeeds"
run jq -e '.inbox | length == 3' <<< "$json"
assert_eq 0 "$STATUS" "all headed items are visible"
run jq -e '[.inbox[] | select(.state == "open") | .id] == ["IN-111111111111"]' <<< "$json"
assert_eq 0 "$STATUS" "empty answer and sample fields stay unanswered"
run jq -e '[.inbox[] | select(.state == "processing")] | length == 2' <<< "$json"
assert_eq 0 "$STATUS" "recorded answers and owner direction await processing"
run jq -e '.inbox[0] | .revision == "2" and .tags == "copy, ux" and .kind == "decision"' <<< "$json"
assert_eq 0 "$STATUS" "metadata is projected without deriving identity from title"
run jq -e '.inbox[1].answer == "hello — \"Hello\", in English. Record it now, implement later. 2026-10-30 owner requested that we hold checkout."' <<< "$json"
assert_eq 0 "$STATUS" "multiline quoted answer preserves qualifications and JSON escaping"
run jq -e '.longest_pole.item | contains("Which punctuation?")' <<< "$json"
assert_eq 0 "$STATUS" "the actual unanswered question is the owner blocker"
run bash "$STATUS_SH"
owner_queue="$(printf '%s\n' "$OUTPUT" | sed -n '/^Owner queue$/,/^Inbox awaiting agent processing$/p')"
assert_contains "$owner_queue" "Which punctuation?" "question is in owner queue"
assert_not_contains "$owner_queue" "Greeting wording" "answered question is not re-presented as owner work"
assert_contains "$OUTPUT" "Inbox awaiting agent processing" "processing is visible, not silently hidden"

it "doctor warns on processing without claiming semantic incorporation"
run bash "$DOCTOR"
assert_contains "$OUTPUT" "Owner inbox: 2 item(s) awaiting agent processing" "processing backlog named"
assert_contains "$OUTPUT" "Owner inbox: 1 open item(s)" "only true unanswered metadata counted"
assert_not_contains "$OUTPUT" "duplicate" "distinct IDs and keys accepted"
assert_not_contains "$OUTPUT" "answer revision mismatch" "matching answer revisions accepted"
assert_eq "$before" "$(git status --porcelain; cat specs/inbox.md)" "status and doctor never write"

it "pending incorporation alone is never reported as waiting on the owner"
sed '/^### Which punctuation?$/,/^### Greeting wording$/ { /^### Greeting wording$/!d; }' specs/inbox.md > specs/next.md
mv specs/next.md specs/inbox.md
run bash "$STATUS_SH" --json
run jq -e '.longest_pole.waits_on == "the agent processing recorded direction"' <<< "$OUTPUT"
assert_eq 0 "$STATUS" "agent owns the pending answer"

it "stale answers, duplicate identities and reused option keys are actionable findings"
cat >> specs/inbox.md <<'MD'

### Conflicting identity
*2026-10-31 · agent · open*

**ID**: IN-222222222222
**Revision**: 4
**Kind**: decision
**Tags**: copy

1. **same — First**: one meaning.
2. **same — Second**: a different meaning.

**Answer**: 1
**Answer date**: 2026-10-30
**Answer source**: owner-message-4
**Answer revision**: 3
MD
run bash "$DOCTOR"
assert_eq 1 "$STATUS" "unsafe identity/selection fails diagnostics"
assert_contains "$OUTPUT" "duplicate ID IN-222222222222" "identity collision found"
assert_contains "$OUTPUT" "duplicate option key same" "option collision found"
assert_contains "$OUTPUT" "answer revision mismatch; clarify before incorporation" "stale positional answer is not silently accepted"

it "a known stale selection remains an owner clarification, not an incorporation task"
cat > specs/inbox.md <<'MD'
# Owner inbox

### Clarify the changed choice
*2026-10-31 · agent · processing*

**ID**: IN-555555555555
**Revision**: 2
**Kind**: decision
**Tags**: copy
1. **keep — Keep it (Recommended)**: retain the revised behavior.
2. **omit — Omit it**: remove it.
**Answer**: 1
**Answer date**: 2026-10-30
**Answer source**: original-selection
**Answer revision**: 1
MD
run bash "$STATUS_SH" --json
json="$OUTPUT"
run jq -e '.inbox[0] | .state == "open" and .answer == "1"' <<< "$json"
assert_eq 0 "$STATUS" "stale answer preserved while owner clarification stays visible"
run jq -e '.longest_pole.waits_on == "the owner"' <<< "$json"
assert_eq 0 "$STATUS" "stale choice waits on the owner even with old processing metadata"
run bash "$STATUS_SH"
owner_queue="$(printf '%s\n' "$OUTPUT" | sed -n '/^Owner queue$/,/^Inbox awaiting agent processing$/p')"
assert_contains "$owner_queue" "Clarify the changed choice" "owner view names the unresolved clarification"

it "stale question classification follows its kind, not the metadata actor"
sed 's/· agent · processing/· owner · processing/' specs/inbox.md > specs/next.md
mv specs/next.md specs/inbox.md
run bash "$STATUS_SH" --json
json="$OUTPUT"
run jq -e '.inbox[0] | .from == "owner" and .kind == "decision" and .state == "open"' <<< "$json"
assert_eq 0 "$STATUS" "owner-authored processing metadata cannot hide a stale decision"
run jq -e '.longest_pole.waits_on == "the owner"' <<< "$json"
assert_eq 0 "$STATUS" "owner-authored stale question still waits on owner clarification"
sed 's/\*\*Kind\*\*: decision/**Kind**: direction/' specs/inbox.md > specs/next.md
mv specs/next.md specs/inbox.md
run bash "$STATUS_SH" --json
run jq -e '.inbox[0] | .kind == "direction" and .state == "processing"' <<< "$OUTPUT"
assert_eq 0 "$STATUS" "incoming owner direction remains agent processing"
sed 's/· owner · processing/· agent · processing/' specs/inbox.md > specs/next.md
mv specs/next.md specs/inbox.md
run bash "$STATUS_SH" --json
run jq -e '.inbox[0] | .from == "agent" and .kind == "direction" and .state == "processing"' <<< "$OUTPUT"
assert_eq 0 "$STATUS" "relayed incoming direction also remains agent processing"

it "an answer without a source stays processing and does not acquire invented provenance"
cat > specs/inbox.md <<'MD'
# Owner inbox

### Imported answer
*2026-10-31 · agent · open*

**ID**: IN-444444444444
**Revision**: 1
**Kind**: feedback
**Tags**: ux
**Answer**: It worked with enlarged text.
MD
run bash "$DOCTOR"
assert_contains "$OUTPUT" "missing Answer source" "source gap named"
assert_contains "$OUTPUT" "missing or invalid Answer date" "date gap named"
assert_contains "$OUTPUT" "missing or invalid Answer revision" "revision gap named"
assert_contains "$OUTPUT" "awaiting agent processing" "missing provenance does not become a fresh owner question"

it "superseded inbox fields fail with the current format"
cat > specs/inbox.md <<'MD'
# Owner inbox

### Existing question identity
*2026-10-31 · agent · open*

**ID**: IN-444444444444
**Revision**: 1
**Kind**: feedback
**Tags**: ux
**Owner answer**: Not readable.
MD
run bash "$DOCTOR"
assert_eq 1 "$STATUS"
assert_contains "$OUTPUT" "**Answer**"
run bash "$STATUS_SH" --json
assert_eq 1 "$STATUS"
assert_contains "$OUTPUT" "**Answer**"

it "quoted and unquoted one-line owner items below a heading are not mistaken for metadata"
for hold in '- 2026-10-30 owner "Do not release." → open' '- 2026-10-30 owner Do not release. -> open'; do
    printf '# Owner inbox\n\n### Release hold\n%s\n' "$hold" > specs/inbox.md
    for reader in "$DOCTOR" "$STATUS_SH"; do
        run bash "$reader" --json
        assert_eq 1 "$STATUS"
        assert_contains "$OUTPUT" 'specs/inbox.md:4'
        assert_contains "$OUTPUT" 'structured **Answer** fields'
    done
done

it "only open escalations to open numbered tasks make status wait on the owner"
mkdir -p specs/changes
export LC_ALL=C
cat > specs/changes/001-delivery.md <<'MD'
# Change: Delivery

## Tasks
- [ ] T001 Plain
* [ ] (P1) **T002** Assigned
- [x] T003 Checked
- [ ] T004 — delivered in PR #1
<!--
- [ ] T005 Comment
-->
~~~md
- [ ] T006 Example
~~~
- [ ] T009 Needs owner with no question
- [ ] T010 Already answered
- [ ] T011 Needs owner with a stale answer
- [ ] T012 Has an unrelated question
- [ ] T015 Still open despite the disposition

## Notes
- [ ] T007 Outside Tasks

## State
**Step**: building
**Waiting on**: owner: T001, T009, T010, T011, T012
**Next**: deliver
MD
other_checkout="$(mktemp -d)" || exit 1
track_tmp "$other_checkout"
git worktree add -qb 002-other "$other_checkout" || exit 1
mkdir -p "$other_checkout/specs/changes"
printf '# Change: Other\n\n## Tasks\n- [ ] T008 Worktree task\n' > "$other_checkout/specs/changes/002-other.md"

expected_missing=""
{
    printf '# Owner inbox\n'
    for spec in \
        '1 001-delivery T001 live' '2 001-delivery T002 live' '3 001-delivery T003 missing' \
        '4 001-delivery T004 missing' '5 001-delivery T005 missing' '6 001-delivery T006 missing' \
        '7 001-delivery T007 missing' '8 002-other T008 live' '10 001-delivery T010 answered' \
        '11 001-delivery T011 stale' '12 001-delivery T012 unrelated' '13 003-gone T013 missing' \
        '14 001-delivery T001 live' '15 001-delivery T015 blank'; do
        read -r n record task outcome <<< "$spec"
        kind=escalation; [ "$outcome" != unrelated ] || kind=feedback
        disposition='agent · open'; [ "$outcome" != blank ] || disposition='owner · processing'
        printf '### Question %s\n*2026-10-29 · %s*\n' "$n" "$disposition"
        printf '**ID**: IN-%012x\n**Revision**: 2\n**Kind**: %s\n**Tags**: copy\n**Blocks**: %s %s\n' "$n" "$kind" "$record" "$task"
        case "$outcome" in
            answered|stale)
                answer_revision=2; [ "$outcome" != stale ] || answer_revision=1
                printf '**Answer**: Proceed\n**Answer date**: 2026-10-30\n**Answer source**: owner-message\n**Answer revision**: %s\n' "$answer_revision" ;;
            *) printf '**Answer**:\n**Answer date**:\n**Answer source**:\n**Answer revision**:\n' ;;
        esac
        [ "$outcome" != missing ] || expected_missing="${expected_missing:+$expected_missing }$task"
    done
} > specs/inbox.md
run bash "$STATUS_SH" --json
assert_eq 0 "$STATUS"
assert_eq '[["001-delivery","the owner",["T001","T002","T011","T015"]],["002-other","the owner",["T008"]]]' \
    "$(jq -c '[.changes[] | [.id, .waiting_on, .owner_blocked_tasks]] | sort' <<< "$OUTPUT")" "only live links, once per task, including across worktrees"
assert_eq '[["open","001-delivery T001"],["processing","001-delivery T010"],["open","001-delivery T011"],["open",null],["open","001-delivery T015"]]' \
    "$(jq -c '[.inbox[0,8,9,10,13] | [.state,.blocks]]' <<< "$OUTPUT")" "recorded answers drive escalation state, including stale and blank answers"
run bash "$STATUS_SH"
assert_contains "$OUTPUT" 'waiting on: the owner (tasks: T001 T002 T011 T015)'
assert_contains "$OUTPUT" 'Question 2 (blocks 001-delivery T002)'
run bash "$DOCTOR" --json
assert_eq 1 "$STATUS" "the stale answer revision is still a finding"
assert_eq "$expected_missing" "$(jq -r '.advisories[] | select(endswith("or reconcile the escalation")) | capture("blocks [^ ]+ (?<task>T[0-9]+),").task' <<< "$OUTPUT" | sort | paste -sd ' ' -)" \
    "doctor names exactly the absent or inactive targets"
assert_eq 'T009 T010 T012' "$(jq -r '.advisories[] | select(contains("with no open escalation")) | split(" ")[1]' <<< "$OUTPUT" | paste -sd ' ' -)" \
    "only explicitly marked open tasks without open questions are advised"
git worktree remove --force "$other_checkout" || exit 1
rm specs/changes/001-delivery.md

it "strict doctor rejects an open task explicitly waiting on an owner without an escalation"
fill_seeded_policy "$PROJ" || exit 1
rm specs/inbox.md
cat > specs/changes/001-delivery.md <<'MD'
# Change: Delivery

## Tasks
- [ ] T001 Plain

## State
**Step**: building
**Waiting on**: owner: T001
**Next**: deliver
MD
run bash "$DOCTOR" --strict --json
assert_eq 1 "$STATUS" "strict used to pass this otherwise clean project"
assert_eq '1' "$(jq '.findings | length' <<< "$OUTPUT")" "only the missing escalation fails strict doctor"
assert_contains "$OUTPUT" 'T001 is waiting on the owner with no open escalation'
rm specs/changes/001-delivery.md

it "the inbox item budget validates like the total budget and counts reading lines for open items only"
config=.prdkit/memory/config.md
cp "$config" "$config.bak" || exit 1
sed '/^- inbox-item-budget-lines:/d' "$config.bak" > "$config.base"
# Use the total-budget suite's value sets, plus both forms of the item default.
# Each case gives the configured value, fixture boundary, effective limit and doctor exit.
for spec in \
    'absent 30 30 0' 'empty 30 30 0' '150 150 150 0' '20 20 20 0' '160 160 160 0' \
    '0 30 0 0' '999999999 160 999999999 0' \
    '-1 30 30 1' '007 30 30 1' '1e3 30 30 1' '1000000000 30 30 1' '100000000000000000000 30 30 1'; do
    read -r configured boundary limit expected_status <<< "$spec"
    if [ "$configured" = absent ]; then
        cp "$config.base" "$config" || exit 1
    else
        value="$configured"
        [ "$configured" != empty ] || value=""
        awk -v value="$value" '{print} /^## Configuration$/ {print "- inbox-item-budget-lines: " value}' \
            "$config.base" > "$config"
    fi
    printf '\n## Example elsewhere\n- inbox-item-budget-lines: 1\n' >> "$config"

    above=$((boundary + 1))
    {
        printf '# Owner inbox\n'
        id=0
        for item in "processing $above" "folded $above" "open $((boundary - 1))" "open $boundary" "open $above"; do
            read -r state size <<< "$item"
            id=$((id + 1))
            printf '### %s item reading %s\n*2026-10-29 · agent · %s*\n' "$state" "$size" "$state"
            printf '**ID**: IN-%012x\n**Revision**: 1\n**Kind**: feedback\n**Tags**: copy\n' "$id"
            # Six ordinary lines and, in the last item, one Tracking link but no footer weight.
            weight=$((size - 6))
            if [ "$id" -eq 5 ]; then weight=$((weight - 1)); fi
            printf '%0*d\n' "$((weight * 100))" 0
        done
        printf 'Tracking: [details.md][nav-inbox]\n<!-- prdkit:navigation:v1 begin -->\n[nav-inbox]: https://example.invalid/details\n<!-- prdkit:navigation:v1 end -->\n'
    } > specs/inbox.md
    run bash "$DOCTOR" --json
    assert_eq "$expected_status" "$STATUS" "item budget $configured: doctor exit"
    findings="$(jq -r '.findings[] | select(contains("inbox-item-budget-lines:"))' <<< "$OUTPUT")"
    expected_finding=""
    if [ "$expected_status" -eq 1 ]; then
        expected_finding=".prdkit/memory/config.md: inbox-item-budget-lines: expected 0 or a positive integer of at most nine digits without leading zeros"
    fi
    assert_eq "$expected_finding" "$findings" "item budget $configured: value finding"
    expected_advisory=""
    if [ "$limit" -ne 0 ] && [ "$above" -gt "$limit" ]; then
        expected_advisory="Budget: specs/inbox.md:30: open item reading $above has $above reading lines, over its $limit-line item budget; link background instead of inlining it"
    fi
    assert_eq "$expected_advisory" "$(jq -r '.advisories[] | select(contains("item budget"))' <<< "$OUTPUT")" \
        "item budget $configured: only an oversized open item is advised"
    if [ "$configured" = empty ]; then
        run bash "$DOCTOR" --strict --json
        assert_eq 1 "$STATUS" "strict doctor promotes the item budget advisory"
        assert_contains "$(jq -r '.findings[]' <<< "$OUTPUT")" 'open item reading 31 has 31 reading lines'
    fi
done
rm specs/inbox.md
run bash "$DOCTOR" --json
assert_eq 1 "$STATUS" "an invalid item budget is a finding even without an inbox"
assert_contains "$(jq -r '.findings[]' <<< "$OUTPUT")" 'inbox-item-budget-lines: expected 0 or a positive integer'
mv "$config.bak" "$config"
rm "$config.base"

finish
