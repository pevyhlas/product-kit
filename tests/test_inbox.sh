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

it "inbox disposition, answer revision and Blocks determine the active links and diagnostics"
mkdir -p specs/changes
export LC_ALL=C
matrix="$(mktemp -d)" || exit 1
track_tmp "$matrix"
other_checkout="$(mktemp -d)" || exit 1
track_tmp "$other_checkout"
git worktree add -qb 002-other "$other_checkout" || exit 1
mkdir -p "$other_checkout/specs/changes"
delivery=specs/changes/001-delivery.md
other_record="$other_checkout/specs/changes/002-other.md"
config=.prdkit/memory/config.md
cp "$config" "$matrix/config" || exit 1
# Keep a large generated inbox from introducing unrelated budget diagnostics.
awk '!/^- inbox(-item)?-budget-lines:/ {print}
    /^## Configuration$/ { print "- inbox-budget-lines: 0\n- inbox-item-budget-lines: 0" }' \
    "$matrix/config" > "$config" || exit 1

for kind in escalation feedback; do
    for disposition in open processing folded declined deferred; do
        for answer in blank current stale; do
            for target in valid malformed missing-record closed-task; do
                printf '%s %s %s %s\n' "$kind" "$disposition" "$answer" "$target"
            done
        done
    done
done > "$matrix/rows"

no_python="$matrix/no-python"
mkdir "$no_python" "$matrix/lookup-bin" || exit 1
# Drain stdin like the real reader: a stub that exits first makes the producer's printf race a closed pipe.
printf '#!/bin/sh\ncat >/dev/null\nprintf yes\n' > "$matrix/lookup-bin/python3" || exit 1
chmod +x "$matrix/lookup-bin/python3" || exit 1
IFS=: read -r -a path_dirs <<< "$PATH"
for dir in "${path_dirs[@]}"; do
    for tool in "$dir"/*; do
        name="${tool##*/}"
        [[ "$dir" = /* && "$name" != python3* && -x "$tool" && ! -d "$tool" && ! -e "$no_python/$name" ]] || continue
        ln -s "$tool" "$no_python/$name" || exit 1
    done
done
run env PATH="$no_python" bash -c 'command -v python3'
assert_eq 1 "$STATUS" "the compatibility PATH has no python3"

# Optional differential run: shallow CI checkouts need no locally fetched origin/main.
if [ "${PRDKIT_INBOX_COMPARE_MAIN:-0}" = 1 ]; then
    main_scripts="$PROJ/.prdkit/scripts/origin-main"
    mkdir -p "$main_scripts" || exit 1
    main_paths="$(git -C "$PK_ROOT" ls-tree --name-only origin/main:scripts)" || exit 1
    while IFS= read -r path; do
        case "$path" in
            *.sh|*.py|*.tsv)
                git -C "$PK_ROOT" show "origin/main:scripts/$path" > "$main_scripts/$path" || exit 1
                chmod +x "$main_scripts/$path" || exit 1 ;;
        esac
    done <<< "$main_paths"
    printf 'Comparing with origin/main %s\n' "$(git -C "$PK_ROOT" rev-parse origin/main)"
fi

lookup_calls() ( # parsed inbox lines; report one call marker (yes/no) per row and mode
    source "${STATUS_SH%/*}/common.sh"
    source "${STATUS_SH%/*}/spec-lib.sh"
    source "${STATUS_SH%/*}/diagnostics-lib.sh"
    local row mode called index=0
    while IFS= read -r row; do
        index=$((index + 1))
        for mode in status doctor; do
            called="$(PATH="$matrix/lookup-bin:$PATH" diagnostic_inbox_escalations "$PROJ" "$row" "" "$mode")" || exit 1
            printf 'IN-%012x\t%s\t%s\n' "$index" "$mode" "${called:-no}"
        done
    done <<< "$1"
)

compare_without_python() { # run both script sets against the same project and compare all streams
    local reader here_rc base_rc
    reader="$1"; shift
    here_rc=0; base_rc=0
    PATH="$no_python" bash "${STATUS_SH%/*}/$reader" "$@" > "$matrix/here.out" 2> "$matrix/here.err" || here_rc=$?
    PATH="$no_python" bash "$main_scripts/$reader" "$@" > "$matrix/base.out" 2> "$matrix/base.err" || base_rc=$?
    assert_eq "$base_rc" "$here_rc" "$reader $*: no-Python exit status matches origin/main"
    run cmp "$matrix/base.out" "$matrix/here.out"
    assert_eq 0 "$STATUS" "$reader $*: no-Python stdout matches origin/main ($OUTPUT)"
    run diff -u "$matrix/base.err" "$matrix/here.err"
    assert_eq 0 "$STATUS" "$reader $*: no-Python stderr matches origin/main ($OUTPUT)"
}

for fixture_kind in escalation feedback; do
    printf '# Change: Delivery\n\n## Tasks\n' > "$delivery"
    printf '# Change: Other\n\n## Tasks\n' > "$other_record"
    printf '# Owner inbox\n' > specs/inbox.md
    : > "$matrix/outside"
    for expected in inbox tasks findings blocks dangling waiting calls; do : > "$matrix/$expected"; done
    n=0; waiting=""; shared_task=""; runtime="$PATH"
    [ "$fixture_kind" != feedback ] || runtime="$no_python"
    while read -r kind disposition answer target; do
        [ "$kind" = "$fixture_kind" ] || continue
        n=$((n + 1))
        id="$(printf 'IN-%012x' "$n")"; task="$(printf 'T%03d' "$n")"
        record=001-delivery; actor=owner
        [ "$disposition" != open ] || actor=agent
        case "$target" in
            valid)
                case "$disposition:$answer" in
                    processing:blank) task="$shared_task" ;; # a second link to the same task
                    declined:*)
                        record=002-other
                        printf '* [ ] (P1) **%s** Worktree task\n' "$task" >> "$other_record" ;;
                    *)
                        [ "$disposition:$answer" != open:blank ] || shared_task="$task"
                        printf -- '- [ ] %s Open task\n' "$task" >> "$delivery" ;;
                esac ;;
            missing-record) record=003-gone ;;
            closed-task)
                case "$disposition" in
                    open) printf -- '- [x] %s Checked\n' "$task" >> "$delivery" ;;
                    processing) printf -- '- [ ] %s — delivered in PR #1\n' "$task" >> "$delivery" ;;
                    folded) printf '<!--\n- [ ] %s Comment\n-->\n' "$task" >> "$delivery" ;;
                    declined) printf '~~~md\n- [ ] %s Example\n~~~\n' "$task" >> "$delivery" ;;
                    deferred) printf -- '- [ ] %s Outside Tasks\n' "$task" >> "$matrix/outside" ;;
                esac ;;
        esac
        link="$record $task"; blocks="$link"
        [ "$target" != malformed ] || blocks="$record / $task"
        # "Keep open ... Tags: escalation" used to match across unrelated columns.
        title="$disposition $answer $target: Keep open"
        line=$((2 + (n - 1) * 11))
        {
            printf '### %s\n*2026-10-29 · %s · %s*\n' "$title" "$actor" "$disposition"
            printf '**ID**: %s\n**Revision**: 2\n**Kind**: %s\n**Tags**: escalation\n**Blocks**: %s\n' "$id" "$kind" "$blocks"
            case "$answer" in
                blank) printf '**Answer**:\n**Answer date**:\n**Answer source**:\n**Answer revision**:\n' ;;
                current|stale)
                    answer_revision=2; [ "$answer" != stale ] || answer_revision=1
                    printf '**Answer**: Proceed\n**Answer date**: 2026-10-30\n**Answer source**: owner-message\n**Answer revision**: %s\n' "$answer_revision" ;;
            esac
        } >> specs/inbox.md

        # Oracle: a blank or stale escalation is active regardless of disposition.
        state="$disposition"; needs_python=no; problem=""
        case "$disposition:$answer" in
            open:current) state=processing ;;
            processing:stale) state=open ;;
        esac
        if [ "$kind" = escalation ] && [ "$answer" != current ]; then
            state=open; needs_python=yes
        fi
        if [ "$kind" = escalation ] && [ "$target" = malformed ]; then
            link=""
            problem="missing or invalid Blocks; name a change and task as <record> T###"
        elif [ "$kind" != escalation ]; then
            link=""
        fi
        case "$state" in
            open|processing)
                printf '%s\t%s\t%s\n' "$id" "$state" "$link" >> "$matrix/inbox"
                if [ "$answer" = stale ]; then
                    printf 'Owner inbox specs/inbox.md:%s: %sanswer revision mismatch; clarify before incorporation\n' \
                        "$line" "${problem:+$problem; }" >> "$matrix/findings"
                elif [ -n "$problem" ]; then
                    printf 'Owner inbox specs/inbox.md:%s: %s; reconcile with /prdkit-inbox\n' \
                        "$line" "$problem" >> "$matrix/blocks"
                fi ;;
        esac
        for mode in status doctor; do printf '%s\t%s\t%s\n' "$id" "$mode" "$needs_python"; done >> "$matrix/calls"
        if [ "$needs_python" = yes ]; then
            case "$target" in
                valid) printf '%s\t%s\n' "$record" "$task" >> "$matrix/tasks" ;;
                missing-record|closed-task)
                    printf 'Owner inbox specs/inbox.md:%s: %s blocks %s, which is not an open task; update Blocks or reconcile the escalation\n' \
                        "$line" "$title" "$link" >> "$matrix/dangling" ;;
            esac
        fi
        if [ "$kind:$target:$record" = escalation:valid:001-delivery ]; then
            waiting="${waiting:+$waiting, }$task"
            [ "$needs_python" = yes ] || printf '%s\n' "$task" >> "$matrix/waiting"
        fi
    done < "$matrix/rows"
    waiting="${waiting:+owner: $waiting}"
    {
        printf '\n## Notes\n'
        cat "$matrix/outside"
        printf '\n## State\n**Step**: building\n**Waiting on**: %s\n**Next**: deliver\n' "${waiting:-scheduling}"
    } >> "$delivery"

    run bash -c 'source "$1/common.sh"; source "$1/spec-lib.sh"; spec_inbox "$2"' _ "${STATUS_SH%/*}" "$PROJ"
    assert_eq 0 "$STATUS" "$fixture_kind: matrix input parses"
    run lookup_calls "$OUTPUT"
    assert_eq 0 "$STATUS" "$fixture_kind: row-by-row lookup probe succeeds"
    assert_eq "$(cat "$matrix/calls")" "$OUTPUT" "$fixture_kind: only active escalations need Python"
    run env PATH="$runtime" bash "$STATUS_SH" --json
    assert_eq 0 "$STATUS" "$fixture_kind: status exit"
    assert_eq "$(cat "$matrix/inbox")" "$(jq -r '.inbox[] | [.id, .state, (.blocks // "")] | @tsv' <<< "$OUTPUT")" \
        "$fixture_kind: projected states and Blocks links"
    assert_eq "$(sort -u "$matrix/tasks")" "$(jq -r '.changes[] | .id as $id | .owner_blocked_tasks[]? | [$id, .] | @tsv' <<< "$OUTPUT" | sort)" \
        "$fixture_kind: owner_blocked_tasks once per task, across worktrees"
    if [ "$fixture_kind" = escalation ]; then
        assert_eq 'true' "$(jq 'all(.changes[]; .waiting_on == "the owner")' <<< "$OUTPUT")" \
            "both changes wait on the owner"
        run bash "$STATUS_SH"
        assert_contains "$OUTPUT" 'waiting on: the owner (tasks: '
        assert_contains "$OUTPUT" 'folded stale valid: Keep open (blocks 001-delivery '
    fi
    run env PATH="$runtime" bash "$DOCTOR" --json
    assert_eq 1 "$STATUS" "$fixture_kind: doctor fails on known stale answers"
    assert_eq "$(cat "$matrix/findings")" "$(jq -r '.findings[] | select(startswith("Owner inbox"))' <<< "$OUTPUT")" \
        "$fixture_kind: exact inbox findings, including stale answers"
    assert_eq "$(cat "$matrix/blocks")" "$(jq -r '.advisories[] | select(contains("invalid Blocks"))' <<< "$OUTPUT")" \
        "$fixture_kind: malformed links advised when open or processing"
    assert_eq "$(sort "$matrix/dangling")" "$(jq -r '.advisories[] | select(endswith("or reconcile the escalation"))' <<< "$OUTPUT" | sort)" \
        "$fixture_kind: exact dangling-link advisories"
    assert_eq "$(cat "$matrix/waiting")" "$(jq -r '.advisories[] | select(contains("with no open escalation")) | split(" ")[1]' <<< "$OUTPUT")" \
        "$fixture_kind: open tasks marked waiting without an active link"

    if [ "$fixture_kind" = feedback ] && [ -n "${main_scripts:-}" ]; then
        for format in text json; do
            args=(); [ "$format" != json ] || args=(--json)
            compare_without_python status.sh ${args[@]+"${args[@]}"}
            compare_without_python doctor.sh ${args[@]+"${args[@]}"}
            compare_without_python doctor.sh --strict ${args[@]+"${args[@]}"}
        done
    fi
done
mv "$matrix/config" "$config"
rm "$delivery" "$other_record"
git worktree remove "$other_checkout" || exit 1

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
sed 's/owner: T001$/owner: T001 pending a reply/; s/Next\*\*: deliver$/Next**: owner: T001/' \
    specs/changes/001-delivery.md > "$matrix/prose"
cp "$matrix/prose" specs/changes/001-delivery.md || exit 1
run env PATH="$no_python" bash "$DOCTOR" --strict --json
assert_eq 0 "$STATUS" "prose in Waiting on and a marker in Next do not need Python"
if [ -n "${main_scripts:-}" ]; then compare_without_python doctor.sh --strict --json; fi
rm specs/changes/001-delivery.md

it "a well-formed open question is information even under strict qualification"
cat > specs/inbox.md <<'MD'
# Owner inbox

### Which punctuation?
*2026-10-01 · agent · open*

**ID**: IN-111111111111
**Revision**: 1
**Kind**: decision
**Tags**: copy

1. **none — No punctuation (Recommended)**: keep the greeting short.
2. **period — Add a period**: use a complete sentence.
MD
run bash "$DOCTOR" --strict --json
assert_eq 0 "$STATUS" "$OUTPUT"
assert_contains "$(jq -r '.information[]?' <<< "$OUTPUT")" "Owner inbox: 1 open item(s), oldest from 2026-10-01 (30 days)"
run bash "$DOCTOR" --checkout-only --strict
assert_eq 0 "$STATUS" "$OUTPUT"
assert_contains "$OUTPUT" "info: Owner inbox: 1 open item(s)"

it "only real questions with calendar dates qualify"
cp specs/inbox.md .git/question
sed 's/decision/clarification/' .git/question > specs/inbox.md
run bash "$DOCTOR" --checkout-only --strict --json
assert_eq 0 "$STATUS" "$OUTPUT"
sed 's/decision/direction/' .git/question > specs/inbox.md
run bash "$DOCTOR" --checkout-only --strict --json
assert_eq 1 "$STATUS" "a relayed instruction is not an unanswered question"
assert_contains "$OUTPUT" "direction needs an Answer"
assert_not_contains "$OUTPUT" "1 open item(s)"
run bash "$STATUS_SH" --checkout-only --json
assert_eq 'processing' "$(jq -r '.inbox[0].state' <<< "$OUTPUT")"
assert_eq '' "$(jq -r '.inbox[0].answer' <<< "$OUTPUT")" "do not invent an answer"
assert_eq 'the agent processing recorded direction' "$(jq -r '.longest_pole.waits_on' <<< "$OUTPUT")"
sed 's/IN-111111111111/TBD/' .git/question > specs/inbox.md
run bash "$DOCTOR" --strict --json
assert_eq 1 "$STATUS" "a placeholder ID needs attention"
assert_contains "$OUTPUT" "IN- followed by 12 lowercase hexadecimal characters"
run bash "$STATUS_SH" --json
assert_eq 'TBD' "$(jq -r '.inbox[0].id' <<< "$OUTPUT")" "preserve noncanonical IDs for reconciliation"
sed 's/^### Which punctuation?/### /' .git/question > specs/inbox.md
run bash "$DOCTOR" --strict --json
assert_eq 1 "$STATUS" "empty title"
assert_contains "$OUTPUT" "missing title"
for invalid in 2026-02-31 1900-02-29 2026-00-01 2026-11-31 2026-10-01T25:00Z; do
    sed "s/2026-10-01/$invalid/" .git/question > specs/inbox.md
    run bash "$DOCTOR" --strict --checkout-only --json
    assert_eq 1 "$STATUS" "invalid date: $invalid"
    assert_contains "$OUTPUT" "invalid inbox date"
    assert_not_contains "$OUTPUT" "oldest from"
done
sed 's/2026-10-01/2000-02-29T23:59:59Z/' .git/question > specs/inbox.md
run bash "$DOCTOR" --strict --json
assert_eq 0 "$STATUS" "$OUTPUT"
assert_contains "$OUTPUT" "oldest from 2000-02-29"

it "bad dates do not erase answer or escalation evidence"
sed 's/2026-10-01/2026-02-31/; s/decision/escalation/; s/Revision\*\*: 1/Revision**: 2/' .git/question > specs/inbox.md
cat >> specs/inbox.md <<'MD'
**Blocks**: 004-export T001
**Answer**: yes
**Answer date**: 2026-10-07
**Answer source**: owner
**Answer revision**: 1
MD
mkdir -p specs/changes
cat > specs/changes/004-export.md <<'MD'
# Change: Export
## Tasks
- [ ] T001 Real task
## State
**Waiting on**: owner: T001
**Next**: deliver
MD
cp specs/inbox.md .git/stale-escalation
sed 's/2026-02-31/2026-10-01/; /^\*\*Answer/,$d' .git/stale-escalation > specs/inbox.md
run bash "$DOCTOR" --checkout-only --json
assert_eq 0 "$STATUS" "a real owner blocker is advisory"
assert_contains "$(jq -r '.advisories[]' <<< "$OUTPUT")" 'unanswered escalation blocks 004-export T001'
assert_contains "$(jq -r '.information[]' <<< "$OUTPUT")" 'Owner inbox: 1 open item(s)'
run bash "$DOCTOR" --checkout-only --strict --json
assert_eq 1 "$STATUS" "strict gates a blocked task, not the open count"
assert_contains "$(jq -r '.findings[]' <<< "$OUTPUT")" 'unanswered escalation blocks 004-export T001'
mv .git/stale-escalation specs/inbox.md
run bash "$DOCTOR" --json
assert_eq 1 "$STATUS" "stale answer is still an error without --strict"
assert_contains "$OUTPUT" "answer revision mismatch"
assert_not_contains "$OUTPUT" "no open escalation"
run bash "$STATUS_SH" --json
assert_eq '["T001"]' "$(jq -c '.changes[] | select(.id=="004-export").owner_blocked_tasks' <<< "$OUTPUT")"
assert_eq '[null]' "$(jq -c '[.inbox[].age_days]' <<< "$OUTPUT")"
rm specs/changes/004-export.md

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
