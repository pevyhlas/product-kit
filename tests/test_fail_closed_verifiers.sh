#!/usr/bin/env bash
source "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
source "$TESTS_DIR/install-fixture.sh"

# Faults are scoped to a single producer; all other invocations use the real tools.
mkdir "$_SCRATCH_CWD/bin"
REAL_GIT="$(command -v git)" || exit 1
REAL_FIND="$(command -v find)" || exit 1
REAL_CAT="$(command -v cat)" || exit 1
REAL_WC="$(command -v wc)" || exit 1
REAL_AWK="$(command -v awk)" || exit 1
export REAL_GIT REAL_FIND REAL_CAT REAL_WC REAL_AWK
cat > "$_SCRATCH_CWD/bin/git" <<'SH'
#!/usr/bin/env bash
case "$VERIFY_FAULT:$*" in
    install-index:*'ls-files '*'.prdkit/.install-state'*) exit 5 ;;
    worktrees-fail:*'worktree list --porcelain')
        "$REAL_GIT" "$@"; exit 5 ;;
    worktrees-empty:*'worktree list --porcelain') exit 0 ;;
    worktrees-eof:*'worktree list --porcelain')
        printf 'worktree %s\nHEAD %s\ndetached\n' "$VERIFY_PROJECT" "$VERIFY_HEAD"; exit 0 ;;
    worktrees-crlf:*'worktree list --porcelain')
        printf 'worktree %s\r\nHEAD %s\r\ndetached\r\n\r\n' "$VERIFY_PROJECT" "$VERIFY_HEAD"; exit 0 ;;
    source-tree-fail:*'ls-tree -r '*)
        "$REAL_GIT" "$@"; exit 5 ;;
    source-tree-eof:*'ls-tree -r '*)
        "$REAL_GIT" "$@" | awk 'NR>1 {print row} {row=$0} END {printf "%s",row}'; exit 0 ;;
    config-fail-commit:*"cat-file blob $VERIFY_CONFIG_OID")
        "$REAL_GIT" "$@" | sed -n '1p'; exit 5 ;;
    installed-empty:*'ls-tree -r -z --name-only '*) exit 0 ;;
    installed-eof:*'ls-tree -r -z --name-only '*)
        printf '.prdkit/scripts/bash/common.sh'; exit 0 ;;
    remote-*:*'ls-remote '*)
        case "$VERIFY_FAULT" in
            remote-fail) "$REAL_GIT" "$@"; exit 5 ;;
            remote-empty) exit 0 ;;
            remote-eof) printf '%s\trefs/heads/feature' "$VERIFY_HEAD" ;;
            remote-crlf) printf '%s\trefs/heads/feature\r\n' "$VERIFY_HEAD" ;;
            remote-duplicate) printf '%s\trefs/heads/feature\n%s\trefs/heads/feature\n' "$VERIFY_HEAD" "$VERIFY_HEAD" ;;
            remote-nul) printf '%s\trefs/heads/fea\000ture\n' "$VERIFY_HEAD" ;;
            remote-partial) printf '%s\trefs/heads/feature\nrecord without a terminator' "$VERIFY_HEAD" ;;
        esac
        exit 0 ;;
    local-status-fail:*'status --porcelain=v1 '*) exit 5 ;;
    doc-history-fail:*'log -M --diff-filter=D '*) exit 5 ;;
    doc-index-eof:*'ls-files -z -- specs') printf 'specs/results/pending.log'; exit 0 ;;
    squash-empty:*'diff --no-renames --name-only -z '*) exit 0 ;;
    squash-eof:*'diff --no-renames --name-only -z '*) printf 'one.txt'; exit 0 ;;
    close-default-fail:*'ls-tree main -- :(literal)specs/changes/'*)
        exit 5 ;;
    specified-blob-fail:*"cat-file blob $VERIFY_SPECIFIED_OID")
        "$REAL_GIT" "$@"; exit 5 ;;
    close-log-fail:*"ls-tree $VERIFY_CLOSE_OID -- :(literal).prdkit/history/log.md") exit 5 ;;
esac
exec "$REAL_GIT" "$@"
SH
cat > "$_SCRATCH_CWD/bin/find" <<'SH'
#!/usr/bin/env bash
case "$VERIFY_FAULT:$*" in
    find-fail:*'.prdkit/workflows '*'-print0') exit 5 ;;
    find-empty:*'.prdkit/workflows '*'-print0') exit 0 ;;
    find-eof:*'.prdkit/workflows '*'-print0') printf '%s' "$1/work.md"; exit 0 ;;
esac
exec "$REAL_FIND" "$@"
SH
cat > "$_SCRATCH_CWD/bin/cat" <<'SH'
#!/usr/bin/env bash
case "$VERIFY_FAULT:${1:-}" in
    spec-short:*/specs/SPEC.md) sed -n '1p' "$1"; exit 0 ;;
    spec-fail:*/specs/SPEC.md) sed -n '1p' "$1"; exit 5 ;;
    config-short-worktree:*/.prdkit/memory/config.md) sed -n '1p' "$1"; exit 0 ;;
esac
exec "$REAL_CAT" "$@"
SH
cat > "$_SCRATCH_CWD/bin/wc" <<'SH'
#!/usr/bin/env bash
if [ "$VERIFY_FAULT" = line-count ] && [ "$*" = -l ]; then
    # Match only the two-line fixture; other counts must use the real input.
    spool="$(mktemp)" || exit 1
    trap 'rm -f "$spool"' EXIT
    cat > "$spool" || exit 1
    if cmp -s "$spool" "$COUNT_TARGET"; then
        : > "$COUNT_HIT"
        printf '1\n'; exit 5
    fi
    "$REAL_WC" -l < "$spool"; exit $?
fi
exec "$REAL_WC" "$@"
SH
cat > "$_SCRATCH_CWD/bin/awk" <<'SH'
#!/usr/bin/env bash
if [ "$VERIFY_FAULT" = version-reader ] && [ "${2:-}" = 'key=version' ]; then
    "$REAL_AWK" "$@"; exit 5
fi
if [ "$VERIFY_FAULT" = metadata-short ]; then
    case "$*" in *'function metadata_header'*'specs/changes/001-example.md')
        printf 'task\037P1\0370\0371\037\n'; exit 0 ;;
    esac
fi
case "$VERIFY_FAULT:$*" in
    part-short:*'function metadata_header'*'specs/parts/p1.1-truncated.md')
        printf 'specs/parts/p1.1-truncated.md\037P1.1\n'; exit 0 ;;
    part-extra:*'function metadata_header'*'specs/parts/p1.1-truncated.md')
        printf 'specs/parts/p1.1-truncated.md\037P1.1\037\037\037\037extra\n'; exit 0 ;;
esac
exec "$REAL_AWK" "$@"
SH
chmod +x "$_SCRATCH_CWD"/bin/*
fault() { run env VERIFY_FAULT="$1" PATH="$_SCRATCH_CWD/bin:$PATH" "${@:2}"; }
failed() {
    if [ "$STATUS" -ne 0 ]; then _ok "$1"; else _no "$1" "unexpected success: $OUTPUT"; fi
}

it 'only legacy IDs can be covered by an archive; folded coded closes survive a numeric cutoff'
history_root="$_SCRATCH_CWD/history"
history="$history_root/.prdkit/history"
mkdir -p "$history/log" "$history_root/specs/changes" || exit 1
coded=0
while IFS=$'\t' read -r id key; do
    printf -- '- 2026-11-22 %s: done\n' "$id" > "$history_root/entry"
    run spec_log_entry_valid "$history_root/entry" "$id"
    if [ "$key" = - ]; then
        assert_eq 1 "$STATUS" "invalid entry ID: $id"
    else
        assert_eq 0 "$STATUS" "entry ID: $id"
        run spec_archive_log_covers 999999999 "$id"
        if [ "$key" = "$id" ]; then
            assert_eq 1 "$STATUS" "never archived numerically: $id"
            coded=$((coded + 1))
        else
            assert_eq 0 "$STATUS" "legacy cutoff: $id"
        fi
    fi
    cat "$history_root/entry" >> "$history/log.md"
done < "$TESTS_DIR/fixtures/change-ids.tsv"
run spec_compaction "$history_root" 999999999
assert_eq "$coded " "$OUTPUT" 'every valid coded row counts, including both slugs sharing a code'

it 'mixed folded and per-change rows keep their IDs, archive coverage and positional order'
printf '%s\n' '- 2026-11-23 1-k4: done' '- 2026-11-22 012-archived: done' \
    '- 2026-11-22 123b-x1: done' '- 2026-11-21 compaction: folded' \
    '<!--' '- 2026-11-20 earlier-k4: done' '-->' > "$history/log.md"
for id in 001-first 12-report-k4 longdescription-k4mz7q; do
    printf -- '- 2026-11-01 %s: done\n' "$id" > "$history/log/$id.md"
done
archive='1 12-12 123-123'
run spec_archive_log_covers "$archive" 12
assert_eq 0 "$STATUS" 'bare decimal locators still match sparse ranges'
run spec_archive_log_covers "$archive" 12-report-k4
assert_eq 1 "$STATUS" 'a short leading segment never matches a sparse range'
run spec_compaction "$history_root" "$archive"
assert_eq '4 2026-11-21' "$OUTPUT" 'two new folded and two pending coded closes count'
entries="$(spec_log_entries "$history_root")" || exit 1
assert_eq $'1-k4\n012-archived\n123b-x1\nearlier-k4\n001-first\n12-report-k4\nlongdescription-k4mz7q' \
    "$(spec_log_claim_ids <<< "$entries")" 'current folded claims include commented rows'
assert_eq $'123b-x\n000000000123-long\n001--bad' \
    "$(printf -- '- 2026-11-20 %s: done\n' 123b-x 000000000123-long 001--bad bad-1i | spec_log_claim_ids)" \
    'malformed number reservations are retained'

it 'frozen history and old-layout numbering see coded names even when missing in the checkout'
git -C "$history_root" init -q || exit 1
for id in export-v2 123b-x 123b-x1; do : > "$history_root/specs/changes/$id.md"; done
git -C "$history_root" add .prdkit specs || exit 1
history_tree="$(git -C "$history_root" write-tree)" || exit 1
rm "$history_root/specs/changes/export-v2.md" "$history/log/longdescription-k4mz7q.md"
run spec_log_entries_at "$history_root" "$history_tree" longdescription-k4mz7q
assert_eq "$(cat "$history/log.md")"$'\n- 2026-11-01 longdescription-k4mz7q: done' "$OUTPUT" \
    'frozen entries include only the folded log and the requested per-change row'
run spec_number_claims_at "$history_root" "$history_tree"
assert_eq 0 "$STATUS" 'frozen claim read succeeds'
for claim in 'changes export-v2' 'changes 123b-x' 'changes 123b-x1' 'log longdescription-k4mz7q' 'log 1-k4' 'log earlier-k4'; do
    assert_contains "$OUTPUT"$'\n' "committed $claim"$'\n' "frozen $claim"
done
printf -- '- 2026-11-11 old-k4: done\n' > "$history_root/specs/log.md"
run spec_legacy_numbering "$history_root" --git
assert_eq 0 "$STATUS" 'old-layout snapshots accept mixed history'
for claim in 'change record export-v2' 'closed change longdescription-k4mz7q' 'closed change 123b-x1' 'closed change old-k4'; do
    assert_contains "$OUTPUT"$'\n' "$claim"$'\n' "old layout: $claim"
done
assert_not_contains "$OUTPUT" 'earlier-k4' 'old layout still ignores commented rows'

it 'a per-change file cannot close a different slug sharing its code'
printf -- '- 2026-11-23 another-k4: done\n' > "$history/log/first-k4.md"
run spec_log_files "$history_root"
failed 'mismatched coded checkout row'
run spec_compaction "$history_root" "$archive"
failed 'compaction cannot report a partial count after a mismatched entry'
git -C "$history_root" add .prdkit/history/log/first-k4.md || exit 1
history_tree="$(git -C "$history_root" write-tree)" || exit 1
for id in first-k4 another-k4; do
    run spec_log_entries_at "$history_root" "$history_tree" "$id"
    assert_eq "$(cat "$history/log.md")" "$OUTPUT" 'mismatched frozen row supplies no close evidence'
done

it 'archive summaries may mention coded IDs, but numeric fields cannot absorb their leading digits'
printf '%s\n' '**Log condensed through**: 001' '- 12-report-k4: done' '**Allocated through**: 013' > "$history/archive.md"
run spec_archive_log_details "$history_root"
assert_eq "1${SPEC_SEP}-${SPEC_SEP}1${SPEC_SEP}13${SPEC_SEP}3" "$OUTPUT" 'a summary is not a split range'
for id in 1-k4 12-report-k4 123b-x1; do
    printf '**Last 0.x feature**: %s\n' "$id" > "$history/archive.md"
    assert_eq '1 ' "$(_spec_feature_counter "$history/archive.md")" "$id is not a retired allocation floor"
    # shellcheck disable=SC2016 # Markdown code span
    printf '**Log condensed through**: none; also %s; those entries: `git show abc1234:.prdkit/history/log.md`.\n' "$id" > "$history/archive.md"
    run spec_archive_log_index "$history_root"
    failed "coded sparse range: $id"
done
printf '**Last 0.x feature**: 014-legacy\n' > "$history/archive.md"
assert_eq '1 14' "$(_spec_feature_counter "$history/archive.md")" 'annotated legacy counter still sets a floor'

source_fixture
manifest="$FIXTURE/.prdkit/.manifest"
cp "$manifest" "$_SCRATCH_CWD/clean-manifest"

it 'manifest-based adoption rejects a missing final LF, even after valid required rows'
size="$(wc -c < "$manifest")"
head -c "$((size - 1))" "$_SCRATCH_CWD/clean-manifest" > "$manifest"
run bash "$CHECKER" --json
failed "$_CURRENT"
assert_contains "$OUTPUT" 'LF-terminated'

it 'all adoption lanes reject empty, CRLF and unterminated manifests'
for format in empty crlf eof truncated; do
    case "$format" in
        empty) : > "$manifest" ;;
        crlf) awk '{printf "%s\r\n",$0}' "$_SCRATCH_CWD/clean-manifest" > "$manifest" ;;
        eof) head -c "$((size - 1))" "$_SCRATCH_CWD/clean-manifest" > "$manifest" ;;
        truncated) cp "$_SCRATCH_CWD/clean-manifest" "$manifest"; printf 'unparsed final entry' >> "$manifest" ;;
    esac
    fixture_commit
    run bash "$CHECKER" --json; failed "manifest lane: $format"
    fixture_reject; fixture_reject --head HEAD
done
cp "$_SCRATCH_CWD/clean-manifest" "$manifest"; fixture_commit

it 'manifest verification does not invent the managed AGENTS.md section terminator'
cp "$FIXTURE/AGENTS.md" "$_SCRATCH_CWD/clean-agents"
size="$(wc -c < "$FIXTURE/AGENTS.md")"
head -c "$((size - 1))" "$_SCRATCH_CWD/clean-agents" > "$FIXTURE/AGENTS.md"
run bash "$CHECKER" --json
failed "$_CURRENT"
assert_contains "$OUTPUT" 'managed section drift'
cp "$_SCRATCH_CWD/clean-agents" "$FIXTURE/AGENTS.md"

it 'adoption cannot approve a failed or short installation inventory'
fault install-index bash "$CHECKER" --json
failed "$_CURRENT"
assert_contains "$OUTPUT" 'Installation inventory did not complete'
for mode in find-fail find-empty find-eof; do
    fault "$mode" bash "$CHECKER" --json --require-source
    failed "worktree proof: $mode"
    assert_contains "$OUTPUT" '"source_verification":"failed"'
done
for mode in installed-empty installed-eof; do
    fault "$mode" bash "$CHECKER" --json --head HEAD
    failed "committed proof: $mode"
    assert_contains "$OUTPUT" '"source_verification":"failed"'
done
for mode in source-tree-fail source-tree-eof; do
    for lane in worktree committed; do
        args=(--require-source)
        [ "$lane" != committed ] || args=(--head HEAD)
        fault "$mode" bash "$CHECKER" --json "${args[@]}"
        failed "$lane: $mode"
    done
done
fixture_check; assert_eq 0 "$STATUS" 'healthy worktree proof'
fixture_check --head HEAD; assert_eq 0 "$STATUS" 'healthy committed proof'

it 'pinned-source proof refuses a short worktree snapshot or failed committed config read'
VERIFY_CONFIG_OID="$(git -C "$FIXTURE" rev-parse HEAD:.prdkit/memory/config.md)" || exit 1
export VERIFY_CONFIG_OID
fault config-short-worktree bash "$CHECKER" --json --require-source
failed 'short worktree config'
assert_contains "$OUTPUT" '"source_verification":"failed"'
fault config-fail-commit bash "$CHECKER" --json --head HEAD
failed 'failed committed config read'
assert_contains "$OUTPUT" '"source_verification":"failed"'

it 'truncated VERSION is not adoption evidence'
printf '1.5.0' > "$KIT/VERSION"
run bash "$CHECKER" --json; failed 'manifest lane VERSION without LF'
printf '1.5.0\n' > "$KIT/VERSION"

it 'adoption refuses a plausible count from a failed VERSION line counter'
COUNT_TARGET="$KIT/VERSION"; COUNT_HIT="$_SCRATCH_CWD/count-hit"
export COUNT_TARGET COUNT_HIT
printf 'stale second line\n' >> "$COUNT_TARGET"
fault line-count bash "$CHECKER" --json
failed 'failed VERSION line count'
assert_file "$COUNT_HIT"
assert_contains "$OUTPUT" 'Invalid kit source VERSION'
rm -f "$COUNT_HIT"
printf '1.5.0\n' > "$KIT/VERSION"

it 'pinned-source proof refuses a manifest version emitted by a failed reader'
for lane in worktree committed; do
    args=(--require-source)
    [ "$lane" != committed ] || args=(--head HEAD)
    fault version-reader bash "$CHECKER" --json "${args[@]}"
    failed "$lane: failed manifest version reader"
    assert_contains "$OUTPUT" 'Manifest must record exactly one readable version'
done

it 'both pinned-source lanes reject a required workflow missing after a pin change'
printf '# New Workflow\n' > "$KIT/workflows/zzz.md"
git -C "$KIT" add workflows/zzz.md && git -C "$KIT" commit -qm 'new required workflow' || exit 1
new_pin="$(git -C "$KIT" rev-parse HEAD)" || exit 1
git -C "$FIXTURE" update-index --cacheinfo "160000,$new_pin,.product-kit" || exit 1
fixture_commit
fixture_reject; fixture_reject --head HEAD

project="$(make_inited_project)" || exit 1
track_tmp "$project"
cd "$project" || exit 1
VERIFY_PROJECT="$(pwd -P)" || exit 1
export VERIFY_PROJECT
B="$VERIFY_PROJECT/.prdkit/scripts/bash"
mkdir -p specs/changes
git branch -M main
git add -A && git commit -qm installed || exit 1
git checkout -qb feature || exit 1
printf 'one\n' > one.txt
git add one.txt && git commit -qm example || exit 1
VERIFY_HEAD="$(git rev-parse HEAD)" || exit 1
export VERIFY_HEAD

it 'allocation refuses an unreadable committed integration config instead of dropping trusted tips'
git update-ref refs/remotes/origin/main main &&
    git symbolic-ref refs/remotes/origin/HEAD refs/remotes/origin/main || exit 1
VERIFY_CONFIG_OID="$(git rev-parse main:.prdkit/memory/config.md)" || exit 1
fault config-fail-commit bash "$B/new-change.sh" --json --no-branch --short-name lost-policy desc
failed 'allocation: truncated config producer'
assert_contains "$OUTPUT" 'could not identify local integration tips'
assert_eq '' "$(git status --porcelain)" 'no record allocated'
git symbolic-ref --delete refs/remotes/origin/HEAD &&
    git update-ref -d refs/remotes/origin/main || exit 1

it 'status and doctor refuse incomplete worktree inventories'
for mode in worktrees-fail worktrees-empty worktrees-eof worktrees-crlf; do
    for verifier in status doctor; do
        fault "$mode" bash "$B/$verifier.sh" --json
        failed "$verifier: $mode"
    done
done

it 'status and doctor refuse malformed canonical specs instead of reporting no findings'
for format in empty crlf eof truncated; do
    case "$format" in
        empty) : > specs/SPEC.md ;;
        crlf) printf '# Example\r\n- **R-01 First**: example.\r\n' > specs/SPEC.md ;;
        eof) printf '# Example\n- **R-01 First**: example.' > specs/SPEC.md ;;
        truncated) printf '# Example\n- **R-' > specs/SPEC.md ;;
    esac
    for verifier in status doctor; do
        run bash "$B/$verifier.sh" --json; failed "$verifier: $format"
    done
    for view in --stats compact --index --section; do
        args=()
        case "$view" in
            --section) args=(--section Example) ;;
            --*) args=("$view") ;;
        esac
        run bash "$B/read-spec.sh" ${args[@]+"${args[@]}"} specs/SPEC.md
        failed "reader $view: $format"
        assert_contains "$OUTPUT" 'Invalid spec text'
    done
    bash "$B/read-spec.sh" --raw specs/SPEC.md > "$_SCRATCH_CWD/raw"
    run cmp -s specs/SPEC.md "$_SCRATCH_CWD/raw"
    assert_eq 0 "$STATUS" "raw preserves $format bytes"
done
printf '# Example\n- **R-01 First**: example.\n' > specs/SPEC.md

it 'status and doctor reject incomplete or overlong part metadata rows'
mkdir -p specs/parts
printf '# P1.1 Truncated\n\n**Parent**: P9\n' > specs/parts/p1.1-truncated.md
for mode in part-short part-extra; do
    for verifier in status doctor; do
        fault "$mode" bash "$B/$verifier.sh" --json
        failed "$verifier: $mode"
        assert_contains "$OUTPUT" 'Invalid part metadata row'
    done
done
rm specs/parts/p1.1-truncated.md

it 'target lookup refuses damaged text even when the navigation target itself is intact'
target_file=specs/navigation.md
printf '%s\n' '# Example' 'Tracking: [X][nav-x]' '<!-- prdkit:navigation:v1 begin -->' \
    '[nav-x]: https://example.test/items/X' '<!-- prdkit:navigation:v1 end -->' > "$target_file"
run bash "$B/read-spec.sh" --target nav-x "$target_file"
assert_eq 0 "$STATUS" 'intact target resolves'
assert_contains "$OUTPUT" '[nav-x]: https://example.test/items/X'
size="$(wc -c < "$target_file")"
head -c "$((size - 1))" "$target_file" > "$_SCRATCH_CWD/target-eof"
mv "$_SCRATCH_CWD/target-eof" "$target_file"
run bash "$B/read-spec.sh" --target nav-x "$target_file"
failed 'reader target: eof'
assert_contains "$OUTPUT" 'Invalid spec text'
rm "$target_file"

it 'doctor rejects CRLF budget config and status refuses a description-less log entry'
config=.prdkit/memory/config.md
cp "$config" "$_SCRATCH_CWD/clean-config"
awk '{printf "%s\r\n",$0}' "$_SCRATCH_CWD/clean-config" > "$config"
run bash "$B/doctor.sh" --json; failed 'doctor CRLF config'
cp "$_SCRATCH_CWD/clean-config" "$config"
mkdir -p .prdkit/history/log
printf -- '- 2026-11-22 001-example:\n' > .prdkit/history/log/001-example.md
run bash "$B/status.sh" --json; failed 'status malformed log entry'
it 'status refuses a plausible count from a failed log-entry line counter'
COUNT_TARGET="$VERIFY_PROJECT/.prdkit/history/log/001-example.md"
printf '%s\n' '- 2026-11-22 001-example: done' 'stale second line' > "$COUNT_TARGET"
fault line-count bash "$B/status.sh" --json
failed 'failed log-entry line count'
assert_file "$COUNT_HIT"
assert_contains "$OUTPUT" 'Malformed log entry'
rm .prdkit/history/log/001-example.md

it 'read-spec detects a failed or short snapshot producer'
for mode in spec-fail spec-short; do
    fault "$mode" bash "$B/read-spec.sh" --stats specs/SPEC.md
    failed "$mode"
done
run bash "$B/read-spec.sh" --stats specs/SPEC.md
assert_eq 0 "$STATUS" 'complete snapshot parses'

it 'doctor fails if the deleted-record history producer fails or the tracked path list is short'
for mode in doc-history-fail doc-index-eof; do
    fault "$mode" bash "$B/doctor.sh" --json; failed "$mode"
done
run bash "$B/doctor.sh" --json
assert_eq 0 "$STATUS" "healthy doctor inventory: $OUTPUT"

it 'status cannot infer a squash from an incomplete changed-path list'
for mode in squash-empty squash-eof; do
    fault "$mode" bash "$B/status.sh" --json; failed "$mode"
done
run bash "$B/status.sh" --json
assert_eq 0 "$STATUS" "healthy status inventory: $OUTPUT"

it 'delivery requires exactly one complete remote-head record and no partial local observation'
git add specs && git commit -qm spec || exit 1
VERIFY_HEAD="$(git rev-parse HEAD)" || exit 1
for mode in remote-fail remote-empty remote-eof remote-crlf remote-duplicate remote-nul remote-partial; do
    fault "$mode" bash "$B/check-delivery.sh" --json "$project"
    failed "$mode"
    assert_contains "$OUTPUT" '"transport":"BLOCKED"'
done
fault local-status-fail bash "$B/check-delivery.sh" --local-only --json "$project"
failed 'local producer failure'

it 'close preflight refuses an incomplete duplicate scan without changing HEAD, index or record'
# A gate stub isolates preflight; the real host-review integration is covered in test_close_change.
cat > "$B/check-review.sh" <<'SH'
#!/usr/bin/env bash
case "${VERIFY_FAULT:-}" in
    gate-refused) printf 'FAIL: blocked\n  missing issuer policy\n'; exit 1 ;;
    gate-preview) printf 'preview only\n'; exit 3 ;;
    gate-short) printf 'truncated verdict' ;;
    gate-nul) printf 'truncated verdict\000\n' ;;
    gate-cr) printf 'truncated verdict\r\n' ;;
    gate-empty) exit 0 ;;
    *) printf 'review passed\n' ;;
esac
SH
git add "$B/check-review.sh" && git commit -qm 'stub delegated review' || exit 1
record=specs/changes/001-example.md
printf '# Change: Example\n\n**Tags**: sample\n' > "$record"
git add "$record" && git commit -qm 'open record' || exit 1
before_head="$(git rev-parse HEAD)"; before_index="$(git hash-object .git/index)"
close_args=(--pr https://example.test/pull/1 001-example 'Update behavior — R-01 — complete — #1')
it 'hosted close reports complete review failures on stderr and still rejects broken streams'
for format in refused preview short nul cr empty; do
    rc=0
    VERIFY_FAULT="gate-$format" bash "$B/close-change.sh" "${close_args[@]}" \
        > "$_SCRATCH_CWD/close.out" 2> "$_SCRATCH_CWD/close.err" || rc=$?
    assert_eq 1 "$rc" "gate $format: refused"
    assert_eq "" "$(cat "$_SCRATCH_CWD/close.out")" "gate $format: no success output"
    err="$(cat "$_SCRATCH_CWD/close.err")"
    assert_contains "$err" 'check-review.sh does not pass' "gate $format: reached the check"
    if [ "$format" = refused ]; then
        assert_contains "$err" $'FAIL: blocked\n  missing issuer policy' 'reports the original problems'
    fi
    assert_not_contains "$err" 'truncated verdict' "gate $format: malformed output withheld"
    assert_eq "$before_head" "$(git rev-parse HEAD)" "gate $format: HEAD unchanged"
    assert_eq "$before_index" "$(git hash-object .git/index)" "gate $format: index unchanged"
    assert_file "$record"
done
it 'status, doctor and close reject a short optional metadata inventory'
for verifier in status doctor; do
    fault metadata-short bash "$B/$verifier.sh" --json
    failed "$verifier: missing metadata footer"
done
fault metadata-short bash "$B/close-change.sh" "${close_args[@]}"
failed 'close: missing metadata footer'
assert_contains "$OUTPUT" 'cannot read tags'
assert_eq "$before_head" "$(git rev-parse HEAD)" 'HEAD unchanged'
assert_eq "$before_index" "$(git hash-object .git/index)" 'index bytes unchanged'
assert_file "$record"
[ ! -e .prdkit/history/log/001-example.md ] || _no 'no entry written'
if [ "$(git rev-parse HEAD)" != "$before_head" ]; then git checkout -qb retry-metadata "$before_head" || exit 1; fi

it 'close preflight rejects invalid folded logs before writing an entry'
for format in empty crlf eof; do
    case "$format" in
        empty) : > .prdkit/history/log.md ;;
        crlf) printf '# Closed changes\r\n' > .prdkit/history/log.md ;;
        eof) printf '# Closed changes' > .prdkit/history/log.md ;;
    esac
    fault none bash "$B/close-change.sh" "${close_args[@]}"
    failed "close $format"
    assert_contains "$OUTPUT" 'invalid .prdkit/history/log.md'
    assert_eq "$before_head" "$(git rev-parse HEAD)" 'HEAD unchanged'
    assert_eq "$before_index" "$(git hash-object .git/index)" 'index bytes unchanged'
    assert_file "$record"
    [ ! -e .prdkit/history/log/001-example.md ] || _no 'no entry written'
    # Restore only this disposable fixture if the base accepted the malformed input.
    if [ "$(git rev-parse HEAD)" != "$before_head" ]; then git checkout -q -b "retry-$format" "$before_head" || exit 1; fi
done
printf '# Closed changes\n' > .prdkit/history/log.md
fault close-default-fail bash "$B/close-change.sh" "${close_args[@]}"
failed 'close default tree producer failed'
assert_contains "$OUTPUT" 'could not check for specs/changes/001-example.md on main'
assert_eq "$before_head" "$(git rev-parse HEAD)" 'HEAD unchanged after producer failure'
assert_file "$record"
if [ "$(git rev-parse HEAD)" != "$before_head" ]; then git checkout -qb retry-default "$before_head" || exit 1; fi

it 'default-branch Step is not trusted when the committed object read fails'
specified_ref=refs/remotes/origin/main
git update-ref "$specified_ref" main &&
    git symbolic-ref refs/remotes/origin/HEAD "$specified_ref" || exit 1
printf '# Change: Example\n\n## State\n**Step**: specified\n' |
    trusted_edit "$specified_ref" "$record" || exit 1
VERIFY_SPECIFIED_OID="$(git rev-parse "$specified_ref:$record")" || exit 1
export VERIFY_SPECIFIED_OID
for verifier in status doctor; do
    fault specified-blob-fail bash "$B/$verifier.sh" --json
    failed "$verifier must not accept the output of a failed object read"
    assert_contains "$OUTPUT" 'Incomplete output from git'
done
fault specified-blob-fail bash "$B/close-change.sh" "${close_args[@]}"
assert_eq 1 "$STATUS"
assert_contains "$OUTPUT" "$record is already on origin/main"
assert_eq "$before_head" "$(git rev-parse HEAD)" 'cannot close without proof of default Step'
assert_file "$record"
git symbolic-ref --delete refs/remotes/origin/HEAD &&
    git update-ref -d "$specified_ref" || exit 1

it 'a default-branch change gitlink preserves legacy failure bytes in text and JSON'
gitlink_index="$_SCRATCH_CWD/gitlink-index"
GIT_INDEX_FILE="$gitlink_index" git read-tree main &&
    GIT_INDEX_FILE="$gitlink_index" git update-index --add --cacheinfo "160000,$before_head,$record" &&
    gitlink_tree="$(GIT_INDEX_FILE="$gitlink_index" git write-tree)" &&
    gitlink_commit="$(git commit-tree "$gitlink_tree" -p main -m 'Default record is a gitlink')" &&
    git update-ref "$specified_ref" "$gitlink_commit" &&
    git symbolic-ref refs/remotes/origin/HEAD "$specified_ref" || exit 1
# Reproduce main's stderr using the native Git diagnostic for this Git version.
expected_err="$_SCRATCH_CWD/gitlink-expected.err"
if git cat-file blob "origin/main:$record" >/dev/null 2>"$expected_err"; then exit 1; fi
printf '%s\n' 'Incomplete output from git: producer or reader failed' >> "$expected_err"
: > "$_SCRATCH_CWD/gitlink-expected.out"
printf '1\n' > "$_SCRATCH_CWD/gitlink-expected.exit"
for verifier in status doctor; do
    if [ "$verifier" = doctor ]; then
        printf '%s\n' 'Incomplete output from spec_unclosed_changes: producer or reader failed' >> "$expected_err"
    fi
    for format in text json; do
        args=()
        [ "$format" != json ] || args=(--json)
        rc=0
        bash "$B/$verifier.sh" ${args[@]+"${args[@]}"} >"$_SCRATCH_CWD/gitlink.out" 2>"$_SCRATCH_CWD/gitlink.err" || rc=$?
        printf '%s\n' "$rc" > "$_SCRATCH_CWD/gitlink.exit"
        for stream in out err exit; do
            run cmp "$_SCRATCH_CWD/gitlink-expected.$stream" "$_SCRATCH_CWD/gitlink.$stream"
            assert_eq 0 "$STATUS" "$verifier $format $stream matches legacy: $OUTPUT"
        done
    done
done
git symbolic-ref --delete refs/remotes/origin/HEAD &&
    git update-ref -d "$specified_ref" || exit 1

it 'a failed folded-log lookup is not a successful absence'
before_index="$(git hash-object .git/index)"
VERIFY_CLOSE_OID="$before_head" fault close-log-fail bash "$B/close-change.sh" "${close_args[@]}"
failed 'close folded log lookup failed'
assert_contains "$OUTPUT" 'could not check for .prdkit/history/log.md at HEAD'
assert_eq "$before_head" "$(git rev-parse HEAD)" 'HEAD unchanged after failed lookup'
assert_eq "$before_index" "$(git hash-object .git/index)" 'index unchanged after failed lookup'
assert_file "$record"
[ ! -e .prdkit/history/log/001-example.md ] || _no 'no duplicate entry written'
if [ "$(git rev-parse HEAD)" != "$before_head" ]; then git checkout -qb retry-log-fail "$before_head" || exit 1; fi

it 'close checks the committed folded log when sparse checkout omits it'
printf '# Closed changes\n\n- 2026-11-22 001-example: Already closed\n' > .prdkit/history/log.md
git add .prdkit/history/log.md && git commit -qm 'fold the existing entry' || exit 1
git sparse-checkout set --no-cone '/*' '!/.prdkit/history/log.md' || exit 1
[ ! -e .prdkit/history/log.md ] && git cat-file -e HEAD:.prdkit/history/log.md || exit 1
before_head="$(git rev-parse HEAD)"; before_index="$(git hash-object .git/index)"
run bash "$B/close-change.sh" "${close_args[@]}"
failed 'close sparse folded log'
assert_contains "$OUTPUT" 'the log already has an entry for 001-example'
assert_eq "$before_head" "$(git rev-parse HEAD)" 'HEAD unchanged with sparse folded log'
assert_eq "$before_index" "$(git hash-object .git/index)" 'index unchanged with sparse folded log'
assert_file "$record"
[ ! -e .prdkit/history/log/001-example.md ] || _no 'no entry written with sparse folded log'
finish
