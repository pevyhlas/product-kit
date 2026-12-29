#!/usr/bin/env bash
# Context-budget diagnostics: doctor reports oversized agent context files as advisories that
# never fail by default; --strict promotes them to failing findings. Doctor stays read-only.
source "$(dirname "${BASH_SOURCE[0]}")/lib.sh"

PROJ="$(make_inited_project)"; track_tmp "$PROJ"
DOCTOR="$PROJ/.prdkit/scripts/bash/doctor.sh"
CONFIG="$PROJ/.prdkit/memory/config.md"
cd "$PROJ" || exit 1
set_config() { # key value
    sed -i.bak "s|^- $1:.*|- $1: $2|" "$CONFIG" && rm -f "$CONFIG.bak"
}
filler() { head -c "$1" /dev/zero | tr '\0' 'x' | fold -w 100; }

it "a fresh install has no context-budget advisories"
run bash "$DOCTOR" --json
assert_eq 0 "$STATUS" "fresh install passes doctor"
assert_not_contains "$OUTPUT" 'Context budget:' "no budget advisories on a fresh install"
assert_contains "$OUTPUT" '"strict":false' "strict mode is off by default"
assert_contains "$(cat "$CONFIG")" "context-budget-bytes: 16384" "budget key seeded with its default"
fill_seeded_policy "$PROJ" || exit 1

it "inventory shows supporting files independently of authoritative budgets"
folder=specs/changes/001-labels
mkdir -p "$folder/notes"
printf '%0101d\n' 0 > "$folder/approach.md"
cp "$folder/approach.md" "$folder/notes/copy.md"
awk 'BEGIN {for (i=0;i<152;i++) print "Check."}' > "$folder/notes/check results.md"
ln -s .. "$folder/notes/link"
run bash "$DOCTOR" --json
assert_not_contains "$OUTPUT" 'Change support:'
run bash "$DOCTOR" --inventory --json
assert_eq 0 "$STATUS" "inventory command succeeds"
OUTPUT="$(jq 'del(.configuration)' <<< "$OUTPUT")"
assert_contains "$OUTPUT" 'Change support: specs/changes/001-labels/approach.md: 2 reading lines'
assert_contains "$OUTPUT" 'notes/check results.md: 152 reading lines'
assert_contains "$OUTPUT" 'notes/copy.md: 2 reading lines (duplicate'
assert_contains "$OUTPUT" '001-labels: 154 distinct reading lines'
assert_contains "$OUTPUT" 'notes/link: skipped symlink'
assert_eq 0 "$(jq .budget_excess_reading_lines <<< "$OUTPUT")" 'no new budget'
run bash "$DOCTOR" --budget-snapshot
assert_eq 'prdkit-reading-excess-v1' "$OUTPUT"
printf '%s\n' "$OUTPUT" > .git/prior-budget
mv "$folder/notes/check results.md" "$folder/moved.md"
rm "$folder/notes/copy.md"
printf 'extra\n' >> "$folder/approach.md"
run bash "$DOCTOR" --inventory --budget-baseline .git/prior-budget
assert_eq 0 "$STATUS" "inventory accepts prior baseline"
OUTPUT="${OUTPUT%%Effective configuration*}"
assert_contains "$OUTPUT" 'approach.md: 3 reading lines'
assert_contains "$OUTPUT" 'moved.md: 152 reading lines'
assert_not_contains "$OUTPUT" 'copy.md:'
printf 'unterminated' > "$folder/moved.md"
run bash "$DOCTOR" --inventory
OUTPUT="${OUTPUT%%Effective configuration*}"
assert_contains "$OUTPUT" 'moved.md: unverified'
assert_contains "$OUTPUT" '001-labels: incomplete'
rm -rf "$folder"

it "an over-budget agent context file is an advisory, not a failure"
{ printf '# Project\n\n'; filler 20000; } > "$PROJ/CLAUDE.md"
BEFORE="$(cat "$PROJ/CLAUDE.md")"
run bash "$DOCTOR"
assert_eq 0 "$STATUS" "advisory does not fail doctor"
assert_contains "$OUTPUT" "advisory: Context budget: CLAUDE.md is" "over-budget file reported"
assert_contains "$OUTPUT" "over context-budget-bytes 16384" "default budget named"
assert_contains "$OUTPUT" "--strict" "strict mode explained"
assert_eq "$BEFORE" "$(cat "$PROJ/CLAUDE.md")" "doctor leaves the context file unchanged"

it "context bytes do not contribute to reading-line excess"
run bash "$DOCTOR" --json
assert_contains "$OUTPUT" "Context budget: CLAUDE.md" "oversized context remains advisory"
assert_eq 0 "$(printf '%s\n' "$OUTPUT" | jq '.budget_excess_reading_lines')" "context overflow alone contributes zero"
mkdir -p specs
awk 'BEGIN { for (i = 0; i < 153; i++) print "Spec notes." }' > specs/observed.md
run bash "$DOCTOR" --json
assert_contains "$OUTPUT" "Context budget: CLAUDE.md" "both checks run together"
assert_eq 3 "$(printf '%s\n' "$OUTPUT" | jq '.budget_excess_reading_lines')" "only the spec's three excess lines count"
rm specs/observed.md

it "constitution policy has a separate 150 reading line budget"
constitution=.prdkit/memory/constitution.md
cp "$constitution" .git/constitution.before
awk 'BEGIN { print "# Policy"; print "- **Rigor**: light"; for (i=0;i<148;i++) print "Policy." }' > "$constitution"
run bash "$DOCTOR" --budget-snapshot
assert_eq 'prdkit-reading-excess-v1' "$OUTPUT" "empty snapshot at the limit, no context bytes"
printf '%0101d\n' 0 >> "$constitution"
run bash "$DOCTOR" --json
assert_eq 0 "$STATUS" "constitution overflow stays advisory"
assert_contains "$OUTPUT" "Budget: .prdkit/memory/constitution.md has 151 lines that read as 152"
assert_contains "$OUTPUT" "link procedures"
assert_eq 2 "$(jq .budget_excess_reading_lines <<< "$OUTPUT")" "wrapped policy lines count"

it "compare each file with a reviewed snapshot, never offset growth with reductions"
baseline=".git/reading budget.tsv"
awk 'BEGIN { for (i=0;i<160;i++) print "Notes." }' > specs/observed.md
run bash "$DOCTOR" --budget-snapshot
assert_eq 0 "$STATUS" "$OUTPUT"
assert_eq $'prdkit-reading-excess-v1\n2\t.prdkit/memory/constitution.md\n10\tspecs/observed.md' "$OUTPUT" "only per-file excess, ordered by path"
printf '%s\n' "$OUTPUT" > "$baseline"
run bash "$DOCTOR" --budget-baseline "$baseline"
assert_eq 0 "$STATUS" "unchanged excess passes despite other advisories"
printf 'Policy.\n' >> "$constitution"
rm specs/observed.md
run bash "$DOCTOR" --budget-baseline "$baseline" --json
assert_eq 1 "$STATUS" "the total shrank but a file grew"
assert_contains "$(jq -r '.findings[]' <<< "$OUTPUT")" 'constitution.md: +1 reading line' "one line of growth fails"
assert_contains "$(jq -r '.information[]' <<< "$OUTPUT")" 'observed.md: -10 reading lines' "removed excess is reported"
cp .git/constitution.before "$constitution"
run bash "$DOCTOR" --budget-baseline "$baseline"
assert_eq 0 "$STATUS" "shrinking passes"
assert_contains "$OUTPUT" 'constitution.md: -2 reading lines'
run bash "$DOCTOR" --budget-snapshot
assert_eq 'prdkit-reading-excess-v1' "$OUTPUT" "a separate snapshot can ratchet down to zero"
printf '%s\n' "$OUTPUT" > "$baseline"
awk 'BEGIN { for (i=0;i<151;i++) print "Notes." }' > specs/observed.md
run bash "$DOCTOR" --budget-baseline "$baseline"
assert_eq 1 "$STATUS" "new excess fails"
assert_contains "$OUTPUT" 'observed.md: +1 reading line'
run bash "$DOCTOR" --budget-snapshot
printf '%s\n' "$OUTPUT" > "$baseline"
mkdir -p .git/budget-bin
cat > .git/budget-bin/awk <<'SH'
#!/usr/bin/env bash
case "$*" in *"$FAIL_MATCH"*) exit 2 ;; esac
exec "$REAL_AWK" "$@"
SH
chmod +x .git/budget-bin/awk
cp "$CONFIG" .git/config.before-budget
printf '## Configuration\n- inbox-budget-lines: 200\n' > "$CONFIG"
cp specs/observed.md specs/inbox.md
for fault in key=inbox-budget-lines 'mode=budget'; do
    run env REAL_AWK="$(command -v awk)" FAIL_MATCH="$fault" PATH="$PWD/.git/budget-bin:$PATH" \
        bash "$DOCTOR" --budget-baseline "$baseline"
    assert_eq 1 "$STATUS" "failed budget input: $fault"
    assert_contains "$OUTPUT" 'reading budget is unverified'
    assert_not_contains "$OUTPUT" 'Reading budget decreased'
    assert_not_contains "$OUTPUT" 'Reading budget grew: specs/inbox.md'
    run env REAL_AWK="$(command -v awk)" FAIL_MATCH="$fault" PATH="$PWD/.git/budget-bin:$PATH" \
        bash "$DOCTOR" --budget-snapshot
    assert_eq 1 "$STATUS" "cannot certify an incomplete snapshot"
    assert_not_contains "$OUTPUT" 'prdkit-reading-excess-v1'
done
mv .git/config.before-budget "$CONFIG"
rm specs/inbox.md
mkdir -p specs/observed
bad_note=$'specs/observed/extra\tpart.md'
cp specs/observed.md "$bad_note"
run bash "$DOCTOR" --budget-baseline "$baseline"
assert_eq 1 "$STATUS" "unsafe observed path cannot disappear"
assert_contains "$OUTPUT" 'observed path containing control characters'
run bash "$DOCTOR" --budget-snapshot
assert_eq 1 "$STATUS" "unsafe observed path prevents snapshot"
rm "$bad_note"
rm specs/observed.md

it "an inaccessible directory is not an empty checkout or a budget reduction"
if [ "$(id -u)" -ne 0 ]; then
    mkdir -p specs/changes specs/architecture/storage
    {
        printf '%s\n' '# Change: Import' '## State' '**Waiting on**: none' '**Next**: do it'
        awk 'BEGIN { for (i=0;i<156;i++) print "Notes." }'
    } > specs/changes/import-k4m.md
    run bash "$DOCTOR" --budget-snapshot
    assert_eq 0 "$STATUS" "$OUTPUT"
    assert_contains "$OUTPUT" $'10\tspecs/changes/import-k4m.md'
    printf '%s\n' "$OUTPUT" > "$baseline"
    for denied in specs/changes specs specs/architecture/storage; do
        mode=111; [ "$denied" != specs ] || mode=600
        chmod "$mode" "$denied" || exit 1
        run bash "$DOCTOR" --budget-baseline "$baseline" --checkout-only --json
        assert_eq 1 "$STATUS" "incomplete inventory at $denied"
        assert_contains "$(jq -r '.findings[]' <<< "$OUTPUT")" "Cannot inventory $denied:"
        assert_eq null "$(jq .budget_excess_reading_lines <<< "$OUTPUT")" "unknown excess is not zero"
        assert_not_contains "$OUTPUT" 'Reading budget decreased'
        run bash "$DOCTOR" --budget-snapshot
        assert_eq 1 "$STATUS" "no snapshot without $denied"
        assert_not_contains "$OUTPUT" 'prdkit-reading-excess-v1'
        run bash "${DOCTOR%/*}/status.sh" --checkout-only --json
        chmod 755 "$denied" || exit 1
        assert_eq 1 "$STATUS" "status refuses an incomplete checkout"
        assert_contains "$OUTPUT" "Cannot inventory $denied:"
    done
    rm specs/changes/import-k4m.md
    rmdir specs/architecture/storage
fi

it "invalid baselines are never read as allowances"
for malformed in '' $'1\tspecs/observed.md\n' $'prdkit-reading-excess-v1\n01\tspecs/observed.md\n' \
    $'prdkit-reading-excess-v1\n1\tspecs/observed.md\n2\tspecs/observed.md\n' \
    $'prdkit-reading-excess-v1\n1\tspecs/../observed.md\n' $'prdkit-reading-excess-v1\n1\tspecs/observed.md'; do
    printf '%s' "$malformed" > "$baseline"
    run bash "$DOCTOR" --budget-baseline "$baseline" --json
    assert_eq 1 "$STATUS" "invalid baseline"
    assert_contains "$OUTPUT" "Invalid reading budget baseline"
done
printf 'not terminated' > specs/observed.md
run bash "$DOCTOR" --budget-snapshot
assert_eq 1 "$STATUS" "an unreadable measurement cannot mint a baseline"
assert_not_contains "$OUTPUT" 'prdkit-reading-excess-v1'
rm specs/observed.md

it "--strict turns context-budget advisories into failing findings"
run bash "$DOCTOR" --json --strict
assert_eq 1 "$STATUS" "strict doctor fails on an over-budget file"
assert_contains "$OUTPUT" '"result":"fail"' "strict result is fail"
assert_contains "$OUTPUT" '"findings":["Context budget: CLAUDE.md is' "advisory promoted to a finding"
assert_contains "$OUTPUT" '"strict":true' "strict flag reported"

it "the configured budget is honored and 0 disables the byte check"
set_config context-budget-bytes 65536
run bash "$DOCTOR" --json --strict
assert_eq 0 "$STATUS" "a file within a raised budget passes strict doctor"
set_config context-budget-bytes 0
{ printf '# Project\n\n'; filler 90000; } > "$PROJ/CLAUDE.md"
run bash "$DOCTOR" --json --strict
assert_eq 0 "$STATUS" "budget 0 disables the agent-file byte check"

it "strict checkout qualification cannot silently omit split observed notes"
if [ "$(id -u)" -ne 0 ]; then
    printf '# Observed\n\n[Extra](observed/extra.md)\n' > specs/observed.md
    awk 'BEGIN { for (i=0;i<160;i++) print "Notes." }' > specs/observed/extra.md
    run bash "$DOCTOR" --budget-snapshot
    assert_eq $'prdkit-reading-excess-v1\n10\tspecs/observed/extra.md' "$OUTPUT"
    printf '%s\n' "$OUTPUT" > "$baseline"
    chmod 111 specs/observed || exit 1
    run bash "$DOCTOR" --checkout-only --strict --json
    assert_eq 1 "$STATUS" "a working link cannot prove the directory is listable"
    assert_contains "$OUTPUT" "Cannot inventory observed notes"
    assert_eq null "$(jq .budget_excess_reading_lines <<< "$OUTPUT")"
    run bash "$DOCTOR" --budget-baseline "$baseline" --json
    assert_eq 1 "$STATUS" "unverified observed inventory"
    assert_eq null "$(jq .budget_excess_reading_lines <<< "$OUTPUT")"
    assert_not_contains "$OUTPUT" "Reading budget decreased"
    run bash "$DOCTOR" --budget-snapshot
    chmod 755 specs/observed || exit 1
    assert_eq 1 "$STATUS" "no incomplete snapshot"
    assert_not_contains "$OUTPUT" 'prdkit-reading-excess-v1'
    rm specs/observed.md specs/observed/extra.md
fi

it "an invalid budget falls back to the default with an advisory"
set_config context-budget-bytes lots
run bash "$DOCTOR"
assert_eq 0 "$STATUS" "invalid value does not fail doctor"
assert_contains "$OUTPUT" "invalid context-budget-bytes 'lots'" "invalid value reported"
assert_contains "$OUTPUT" "over context-budget-bytes 16384" "default budget applies"

finish
