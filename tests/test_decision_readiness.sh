#!/usr/bin/env bash
# doctor.sh advises, informationally, what an open decision with delegated delivery tasks lacks:
# the L0/L1 Intent, a Spec edits row, the gate's Bounds/owner/escalation controls and a check per
# task. Each row of a generated table is compared with an oracle derived only from its labels,
# and with doctor at a pinned origin/main: ordinary records match byte for byte, opted-in ones
# differ only by the readiness rows, and the --strict exit never changes.
source "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
set -o pipefail

# origin/main before decision readiness. Pinned so unrelated changes to main do not silently
# change the contract under test.
oracle_ref=1fc8676af6b3b19dc0a0b7cf28ec25a782bdf15e
export PRDKIT_TODAY=2026-12-07 TZ=UTC

PROJ="$(make_inited_project --host none)" || exit 1
track_tmp "$PROJ"
PROJ="$(cd "$PROJ" && pwd -P)"
fill_seeded_policy "$PROJ" || exit 1
git -C "$PROJ" add -A && git -C "$PROJ" commit -qm 'adopted policy' || exit 1
ORACLE="$(mktemp -d)" || exit 1
track_tmp "$ORACLE"
ORACLE="$(cd "$ORACLE" && pwd -P)"
cp -R "$PROJ/." "$ORACLE/" || exit 1

# The oracle project runs every installed script as the pinned commit ships it, with matching
# manifest digests, so installation drift cannot explain a difference.
installed="$ORACLE/.prdkit/scripts/bash"
if ! oracle_files="$(git -C "$PK_ROOT" ls-tree --name-only "$oracle_ref:scripts")"; then
    _no "Pinned origin/main $oracle_ref is unavailable; fetch origin/main history"
    finish
fi
while IFS= read -r file; do
    [ -f "$installed/$file" ] || continue
    git -C "$PK_ROOT" show "$oracle_ref:scripts/$file" > "$installed/$file.pinned" || exit 1
    cat "$installed/$file.pinned" > "$installed/$file" && rm "$installed/$file.pinned" || exit 1
done <<< "$oracle_files"
(
    source "$installed/common.sh" && source "$installed/install-lib.sh" || exit 1
    while IFS= read -r line; do
        case "$line" in
            *'  .prdkit/scripts/bash/'*)
                path="${line#*  }"
                digest="$(install_hash_stream < "$ORACLE/$path")" || exit 1
                line="$digest  $path" ;;
        esac
        printf '%s\n' "$line"
    done < "$ORACLE/.prdkit/.manifest" > "$ORACLE/manifest.next" &&
        mv "$ORACLE/manifest.next" "$ORACLE/.prdkit/.manifest"
) || exit 1
if cmp -s "$PROJ/.prdkit/scripts/bash/doctor.sh" "$installed/doctor.sh"; then
    _no "the oracle installs the pinned doctor" "doctor.sh is identical to the candidate"
fi

FILE=specs/changes/004-readiness.md
# Writes one record from its labels and prints the line numbers the oracle needs.
write_record() { # project opted intent edits paths owner escalate task step open
    local project="$1" opted="$2" intent="$3" edits="$4" paths="$5" owner="$6" escalate="$7"
    local task="$8" step="$9" open="${10}" n=0 out="$1/$FILE" at_intent=0 at_edits=0 at_owner=0
    local at_escalate=0 at_task=0
    emit() { n=$((n + 1)); printf '%s\n' "$1" >> "$out"; }
    mkdir -p "$project/specs/changes" && : > "$out" || return 1
    emit '# Change: Readiness case'; emit ''; emit '**Opened**: 2026-12-01'; emit ''
    emit '**Tier**: T3'; emit ''; emit '**Parent**: none'; emit ''
    case "$intent" in
        present) emit '## Intent'; at_intent=$n; emit ''; emit 'Show readers how fresh a report is.'; emit '' ;;
        placeholder) emit '## Intent'; at_intent=$n; emit ''; emit '<Why now, for whom?>'; emit '' ;;
        hidden) emit '<!--'; emit '## Intent'; emit ''; emit 'Show readers how fresh a report is.'; emit '-->'; emit '' ;;
    esac
    case "$edits" in
        row|empty)
            emit '## Spec edits'; at_edits=$n; emit ''
            emit '| Level | ID | Edit | Note |'; emit '|-------|----|------|------|'
            if [ "$edits" = row ]; then emit '| L2 | P1 | Show the report timestamp | |'; fi
            emit '' ;;
    esac
    emit '## Bounds'; emit ''
    if [ "$opted" = yes ] && [ "$paths" = present ]; then emit '- Delivery paths: ["src/reporting/**"]'; fi
    emit '- Keep the existing retention limit.'; emit ''
    case "$owner" in
        bullet) emit '## Stays owner'; at_owner=$n; emit ''; emit '- Changes to the retention limit.'; emit '' ;;
        empty) emit '## Stays owner'; at_owner=$n; emit '' ;;
    esac
    case "$escalate" in
        bullet) emit '## Escalate if'; at_escalate=$n; emit ''; emit '- Delivery needs another guarantee.'; emit '' ;;
        empty) emit '## Escalate if'; at_escalate=$n; emit '' ;;
    esac
    emit '## Tasks'; emit ''
    if [ "$open" = yes ]; then
        emit '- [ ] T001 Show the report timestamp; none; reporting checks.'
        if [ "$task" = named ]; then emit '- [ ] T002 Show the report author; T001; reporting checks.'
        else emit '- [ ] T002 Show the report author.'; at_task=$n; fi
    fi
    emit ''; emit '## State'; emit ''; emit "**Step**: $step"
    if [ "$opted" = yes ]; then
        if [ "$open" = yes ]; then emit '**Feature status**: pending'; else emit '**Feature status**: complete'; fi
    fi
    emit '**Waiting on**: nothing'; emit '**Next**: deliver T001'
    printf '%s %s %s %s %s\n' "$at_intent" "$at_edits" "$at_owner" "$at_escalate" "$at_task"
}

# The expected readiness rows, from the labels alone.
oracle_rows() { # opted intent edits paths owner escalate task step open at_intent at_edits at_owner at_escalate at_task
    local opted="$1" intent="$2" edits="$3" paths="$4" owner="$5" escalate="$6" task="$7" step="$8"
    local open="$9" at_intent="${10}" at_edits="${11}" at_owner="${12}" at_escalate="${13}" at_task="${14}"
    local p="$FILE" gate='Decision readiness: the delivery gate refuses it'
    [ "$opted" = yes ] && [ "$step" = specified ] && [ "$open" = yes ] || return 0
    case "$intent" in
        placeholder) echo "$p:$at_intent: Decision readiness: ## Intent is empty or the template placeholder (the L0/L1 summary)" ;;
        absent|hidden) echo "$p: Decision readiness: no ## Intent section (the L0/L1 summary)" ;;
    esac
    case "$edits" in
        empty) echo "$p:$at_edits: Decision readiness: ## Spec edits has no table row" ;;
        absent) echo "$p: Decision readiness: no ## Spec edits section" ;;
    esac
    [ "$paths" = present ] ||
        echo "$p: $gate (invalid-bounds): expected one standalone - Delivery paths: <JSON> directly in ## Bounds"
    case "$owner" in
        empty) echo "$p:$at_owner: $gate (parent-ineligible): ## Stays owner needs a nonempty prose bullet" ;;
        absent) echo "$p: $gate (parent-ineligible): expected one exact ## Stays owner section" ;;
    esac
    case "$escalate" in
        empty) echo "$p:$at_escalate: $gate (parent-ineligible): ## Escalate if needs a nonempty prose bullet" ;;
        absent) echo "$p: $gate (parent-ineligible): expected one exact ## Escalate if section" ;;
    esac
    [ "$task" = named ] || echo "$p:$at_task: Decision readiness: task T002 names no check (end it with ; <check name>)"
}

capture() { # project label [PATH]
    local rc=0
    (cd "$1" && PATH="${3:-$PATH}" bash .prdkit/scripts/bash/doctor.sh --strict --json) \
        > "$_SCRATCH_CWD/$2.json" 2> "$_SCRATCH_CWD/$2.err" || rc=$?
    printf '%s\n' "$rc" > "$_SCRATCH_CWD/$2.exit"
}
without_readiness() { # json file
    jq -S '.information |= ((. // []) | map(select(contains(": Decision readiness") | not)))
        | if .information == [] then del(.information) else . end' "$1"
}

# Labels: opted intent edits paths owner escalate task step open
cases='present row present bullet bullet named specified yes
placeholder row present bullet bullet named specified yes
absent row present bullet bullet named specified yes
hidden row present bullet bullet named specified yes
present empty present bullet bullet named specified yes
present absent present bullet bullet named specified yes
present row absent bullet bullet named specified yes
present row present empty bullet named specified yes
present row present absent bullet named specified yes
present row present bullet empty named specified yes
present row present bullet absent named specified yes
present row present bullet bullet unnamed specified yes
absent absent absent absent absent unnamed specified yes
placeholder empty present empty empty unnamed specified yes
absent absent absent absent absent unnamed review yes
absent absent absent absent absent unnamed specified no'

it "each generated row matches its label oracle and pinned origin/main, with the same --strict exit"
rows=0; readiness_rows=0
while read -r intent edits paths owner escalate task step open; do
    for opted in yes no; do
        rows=$((rows + 1))
        name="$opted/$intent/$edits/$paths/$owner/$escalate/$task/$step/$open"
        at="$(write_record "$PROJ" "$opted" "$intent" "$edits" "$paths" "$owner" "$escalate" "$task" "$step" "$open")" || exit 1
        write_record "$ORACLE" "$opted" "$intent" "$edits" "$paths" "$owner" "$escalate" "$task" "$step" "$open" > /dev/null || exit 1
        # shellcheck disable=SC2086 # five line numbers
        oracle_rows "$opted" "$intent" "$edits" "$paths" "$owner" "$escalate" "$task" "$step" "$open" $at |
            LC_ALL=C sort > "$_SCRATCH_CWD/expected"
        # Independent projects and output files: run both doctors at once, and wait for both.
        capture "$PROJ" candidate & candidate_pid=$!
        capture "$ORACLE" pinned
        wait "$candidate_pid"
        jq -r '.information[]? | select(contains(": Decision readiness"))' "$_SCRATCH_CWD/candidate.json" |
            LC_ALL=C sort > "$_SCRATCH_CWD/actual"
        readiness_rows=$((readiness_rows + $(wc -l < "$_SCRATCH_CWD/actual")))
        assert_eq "$(cat "$_SCRATCH_CWD/expected")" "$(cat "$_SCRATCH_CWD/actual")" "$name: readiness rows"
        assert_eq "$(cat "$_SCRATCH_CWD/pinned.exit")" "$(cat "$_SCRATCH_CWD/candidate.exit")" "$name: --strict exit"
        if [ -s "$_SCRATCH_CWD/expected" ]; then
            assert_eq "$(without_readiness "$_SCRATCH_CWD/pinned.json")" \
                "$(without_readiness "$_SCRATCH_CWD/candidate.json")" "$name: only readiness rows differ"
        else
            if cmp -s "$_SCRATCH_CWD/pinned.json" "$_SCRATCH_CWD/candidate.json"; then
                _ok "$name: byte-identical doctor JSON"
            else
                _no "$name: byte-identical doctor JSON" "$(diff "$_SCRATCH_CWD/pinned.json" "$_SCRATCH_CWD/candidate.json")"
            fi
        fi
    done
done <<< "$cases"
assert_eq 32 "$rows" "the table covers every row"
assert_eq 22 "$readiness_rows" "the opted-in rows produce every expected readiness row"

it "only a distributed decision takes its check from the receiving PR"
for delivery in distributed suffix invalid-repo ordinary example; do
    write_record "$PROJ" yes present row present bullet bullet unnamed specified yes >/dev/null || exit 1
    awk -v delivery="$delivery" '
        /^\*\*Tier\*\*/ {
            print "**Parts**: P2"
            print "**Lenses**: none"
            if (delivery != "ordinary" && delivery != "example") print "**Delivery**: cross-repo"
            if (delivery == "example") print "<!-- **Delivery**: cross-repo -->"
        }
        /^- \[ \] T001 / {
            repo = delivery == "invalid-repo" ? "org/repo.git" : "org/repo"
            print "- [ ] (P2) T001 Show the report timestamp — PR: https://github.com/" repo "/pull/42" \
                (delivery == "suffix" ? "; reporting checks" : "")
            next
        }
        /^- \[ \] T002 / { next }
        { print }
    ' "$PROJ/$FILE" > "$_SCRATCH_CWD/task-record" || exit 1
    cp "$_SCRATCH_CWD/task-record" "$PROJ/$FILE" || exit 1
    capture "$PROJ" "$delivery"
    notes="$(jq -r '.information[]? | select(contains(": Decision readiness"))' "$_SCRATCH_CWD/$delivery.json")" || exit 1
    if [ "$delivery" = distributed ]; then
        assert_eq "" "$notes" "a receiving PR is the check, with no trailing text"
    elif [ "$delivery" = suffix ] || [ "$delivery" = invalid-repo ]; then
        assert_contains "$notes" "task T001 must end with — PR:" "guide malformed tasks back to the carrier format"
    else
        assert_contains "$notes" "task T001 names no check" "$delivery: the URL alone cannot opt in"
    fi
done

it "readiness rows are informational text, never findings or advisories"
write_record "$PROJ" yes absent absent absent absent absent unnamed specified yes > /dev/null || exit 1
run bash -c 'cd "$1" && bash .prdkit/scripts/bash/doctor.sh' _ "$PROJ"
assert_contains "$OUTPUT" "  info: $FILE: Decision readiness: no ## Intent section (the L0/L1 summary)"
assert_not_contains "$OUTPUT" "advisory: $FILE: Decision readiness"

it "a non-opted project with every ordinary row at once is byte-identical to pinned origin/main"
for project in "$PROJ" "$ORACLE"; do
    rm -f "$project/$FILE"
    n=10
    while read -r intent edits paths owner escalate task step open; do
        n=$((n + 1))
        write_record "$project" no "$intent" "$edits" "$paths" "$owner" "$escalate" "$task" "$step" "$open" > /dev/null || exit 1
        mv "$project/$FILE" "$project/specs/changes/0$n-ordinary.md" || exit 1
    done <<< "$cases"
done
for args in "" "--json" "--strict" "--strict --json"; do
    # shellcheck disable=SC2086 # fixed flags
    run bash -c 'cd "$1" && shift && bash .prdkit/scripts/bash/doctor.sh "$@"; echo "exit $?"' _ "$PROJ" $args
    candidate="$OUTPUT"
    # shellcheck disable=SC2086 # fixed flags
    run bash -c 'cd "$1" && shift && bash .prdkit/scripts/bash/doctor.sh "$@"; echo "exit $?"' _ "$ORACLE" $args
    assert_eq "$OUTPUT" "$candidate" "doctor ${args:-(text)}"
done
rm -f "$PROJ"/specs/changes/0*-ordinary.md "$ORACLE"/specs/changes/0*-ordinary.md

# Ordinary records made from the shipped change template keep its comments, which name both
# Feature status and Delivery paths; only the comment-masked projection decides opt-in.
TEMPLATE="$PK_ROOT/templates/change-template.md"
template_record() { # variant (raw keeps every placeholder) tier
    awk -v variant="$1" -v tier="$2" '
        function starts(prefix) { return index($0, prefix) == 1 }
        starts("**Step**: ") { print "**Step**: specified"; next }
        $0 == "## Tasks" {
            print; print ""
            print "- [ ] T001 Show the report age; none; reporting checks"
            if (variant == "spec-only") print "- [ ] T002 Warn on a stale report; T001; reporting checks"
            next
        }
        variant == "raw" { print; next }
        starts("# Change: ") { print "# Change: Report age"; next }
        starts("**Opened**: ") { print "**Opened**: 2026-12-01"; next }
        starts("**Tier**: ") { print "**Tier**: " tier; next }
        $0 == "<Why now, for whom?>" { print "Readers cannot tell how fresh a report is."; next }
        $0 == "|-------|----|------|------|" {
            print
            print "| L2 | P1 | Show the report age | " (variant == "spec-only" ? "delivered later" : "") " |"
            next
        }
        starts("**Next**: ") {
            print "**Next**: deliver T001" (variant == "spec-only" ? " in an implementing PR" : "")
            next
        }
        { print }' "$TEMPLATE"
}

it "template-derived ordinary records at Step specified with open tasks are byte-identical to pinned origin/main"
if LC_ALL=C grep -q '<!--.*Delivery paths' "$TEMPLATE" && LC_ALL=C grep -q '<!--.*Feature status' "$TEMPLATE"; then
    _ok "the change template names Delivery paths and Feature status inside comments"
else
    _no "the change template names Delivery paths and Feature status inside comments"
fi
rm -f "$PROJ/$FILE" "$ORACLE/$FILE"
template_cases='t1 T1
t2 T2
spec-only T2
raw T2'
while read -r variant tier; do
    record="specs/changes/021-template-$variant.md"
    template_record "$variant" "$tier" > "$PROJ/$record" || exit 1
    cp "$PROJ/$record" "$ORACLE/$record" || exit 1
    assert_eq "$(LC_ALL=C grep '<!--' "$TEMPLATE")" "$(LC_ALL=C grep '<!--' "$PROJ/$record")" \
        "$variant: the template comments are kept"
    assert_eq 1 "$(LC_ALL=C grep -c '^\*\*Step\*\*: specified$' "$PROJ/$record")" "$variant: Step specified"
    # shellcheck disable=SC1090,SC1091 # the installed libraries
    open="$(cd "$PROJ" && source .prdkit/scripts/bash/common.sh && source .prdkit/scripts/bash/spec-lib.sh &&
        spec_specified_tasks "$record")"
    if [[ "$open" =~ ^[1-9][0-9]*$ ]]; then _ok "$variant: open delivery tasks ($open)"
    else _no "$variant: open delivery tasks" "spec_specified_tasks printed '$open'"; fi
    for args in "" "--json" "--strict" "--strict --json"; do
        # shellcheck disable=SC2086 # fixed flags
        run bash -c 'cd "$1" && shift && bash .prdkit/scripts/bash/doctor.sh "$@"; echo "exit $?"' _ "$PROJ" $args
        candidate="$OUTPUT"
        # shellcheck disable=SC2086 # fixed flags
        run bash -c 'cd "$1" && shift && bash .prdkit/scripts/bash/doctor.sh "$@"; echo "exit $?"' _ "$ORACLE" $args
        assert_eq "$OUTPUT" "$candidate" "$variant: doctor ${args:-(text)}"
    done
    rm -f "$PROJ/$record" "$ORACLE/$record"
done <<< "$template_cases"

it "without Python, an opted-in record gets one unavailable row and the same --strict exit"
no_python="$_SCRATCH_CWD/no-python"
mkdir -p "$no_python" || exit 1
IFS=: read -r -a path_dirs <<< "$PATH"
for dir in "${path_dirs[@]}"; do
    for tool in "$dir"/*; do
        name="${tool##*/}"
        [[ "$dir" = /* && "$name" != python3* && -x "$tool" && ! -d "$tool" && ! -e "$no_python/$name" ]] || continue
        ln -s "$tool" "$no_python/$name" || exit 1
    done
done
for project in "$PROJ" "$ORACLE"; do
    write_record "$project" yes absent absent absent absent absent unnamed specified yes > /dev/null || exit 1
done
capture "$PROJ" candidate "$no_python"
capture "$ORACLE" pinned "$no_python"
assert_eq "$(cat "$_SCRATCH_CWD/pinned.exit")" "$(cat "$_SCRATCH_CWD/candidate.exit")" "no Python: --strict exit"
assert_eq "$FILE: Decision readiness unavailable; it needs Python 3.11 or newer" \
    "$(jq -r '.information[]? | select(contains(": Decision readiness"))' "$_SCRATCH_CWD/candidate.json")"
assert_eq "$(without_readiness "$_SCRATCH_CWD/pinned.json")" "$(without_readiness "$_SCRATCH_CWD/candidate.json")" \
    "no Python: only the unavailable row differs"

it "with Python 3.11+, a failed readiness call is not reported as a missing Python"
if python3 -I -c 'import sys; sys.exit(sys.version_info < (3, 11))' 2>/dev/null; then
    failing="$_SCRATCH_CWD/failing-readiness"
    mkdir -p "$failing" || exit 1
    # shellcheck disable=SC2016 # the shim expands its own arguments
    printf '#!/bin/sh\ncase "$*" in *review_path_policy.py\\ readiness*) exit 1 ;; esac\nexec %s "$@"\n' \
        "'$(command -v python3)'" > "$failing/python3" && chmod +x "$failing/python3" || exit 1
    capture "$PROJ" candidate "$failing:$PATH"
    assert_eq "$FILE: Decision readiness unavailable; the readiness check failed" \
        "$(jq -r '.information[]? | select(contains(": Decision readiness"))' "$_SCRATCH_CWD/candidate.json")"
else
    _ok "skipped: python3 is older than 3.11 here"
fi

finish
