#!/usr/bin/env bash
# Product-Kit covers: R-12
# shellcheck disable=SC2016 # GitHub expressions and fixture shell scripts are literal data.
source "$(dirname "${BASH_SOURCE[0]}")/lib.sh"

it "the shard planner uses largest-first balancing and never drops untimed suites"
fixture_root="$(mktemp -d)" || exit 1
track_tmp "$fixture_root"
fixture="$fixture_root/tests"
fixture_runner() {
    mkdir -p "$1/lib" || exit 1
    cp "$TESTS_DIR/run.sh" "$1/run.sh" &&
        cp "$TESTS_DIR/lib/native_surface.py" "$1/lib/native_surface.py" || exit 1
    : > "$1/linux-only-suites.txt"
    : > "$1/native-pr-depth.txt"
}
fixture_roster() {
    local directory="$1" suite first=""
    : > "$directory/native-suites.txt"
    for suite in "$directory"/test_*.sh; do
        suite="${suite##*/}"
        printf '%s\n' "$suite" >> "$directory/native-suites.txt"
        first="${first:-$suite}"
    done
    printf '%s | tests/%s | fixture anchor\n' "$first" "$first" > "$directory/native-required.txt"
}
fixture_runner "$fixture"
cat > "$fixture/suite-weights.txt" <<'WEIGHTS'
test_a.sh 100   1
test_b.sh  70 100
test_c.sh  45  70
WEIGHTS
for name in a b c new; do
    cat > "$fixture/test_$name.sh" <<'SUITE'
name="${0##*/}"
printf '%s:%s\n' "$name" "${1:-}" >> "$CALLS"
[ "$name" != test_a.sh ]
SUITE
done
fixture_roster "$fixture"
printf 'test_new.sh | test_b.sh | fixture depth\n' > "$fixture/native-pr-depth.txt"

run bash "$fixture/run.sh" --shard 1/2 --list
assert_eq 0 "$STATUS" "planning succeeds without executing the suites"
assert_eq $'test_a.sh\ntest_new.sh' "$OUTPUT" "Linux shard 1 gets the untimed suite"
# Stop here against a runner without --list, so real planning below cannot launch real suites.
[ "$OUTPUT" = $'test_a.sh\ntest_new.sh' ] || finish
run bash "$fixture/run.sh" --shard 2/2 --list
assert_eq 0 "$STATUS" "Linux shard 2 planning succeeds"
assert_eq $'test_b.sh\ntest_c.sh' "$OUTPUT" "largest remaining weights go to the lightest bin"
run bash "$fixture/run.sh" --native --shard 1/2 --list
assert_eq 0 "$STATUS" "native shard planning succeeds"
assert_eq $'test_b.sh\ntest_a.sh' "$OUTPUT" "native weights and native fallback change assignment"
run bash "$fixture/run.sh" --native-pr --list
assert_eq 0 "$STATUS" "PR native listing succeeds"
assert_eq $'test_a.sh\ntest_b.sh\ntest_c.sh' "$OUTPUT" "only the documented depth suite is omitted"
run bash "$fixture/run.sh" --native --native-pr --list
assert_eq 2 "$STATUS" "full and PR native flags are exclusive"

run env CALLS="$fixture/calls" bash "$fixture/run.sh" --shard 1/2 -v
assert_eq 1 "$STATUS" "a failing suite fails the shard"
assert_eq $'test_a.sh:-v\ntest_new.sh:-v' "$(cat "$fixture/calls")" "only selected suites run, including those after failure"
elapsed="$(printf '%s\n' "$OUTPUT" | sed -nE 's/^Elapsed: (test_[a-z]+\.sh) [0-9]+s$/\1/p')"
assert_eq $'test_a.sh\ntest_new.sh' "$elapsed" "elapsed seconds appear for failing and passing suites"
run env CALLS="$fixture/calls" bash "$fixture/run.sh"
assert_eq 1 "$STATUS" "the unsharded run still reports failure"
assert_eq $'test_a.sh:-v\ntest_new.sh:-v\ntest_a.sh:\ntest_b.sh:\ntest_c.sh:\ntest_new.sh:' \
    "$(cat "$fixture/calls")" "the default runs every discovered suite in glob order"

it "a suite that drains stdin cannot hide a later suite's failure"
cat > "$fixture/test_a.sh" <<'SUITE'
cat >/dev/null
SUITE
cat > "$fixture/test_new.sh" <<'SUITE'
exit 1
SUITE
run "$BASH" "$fixture/run.sh" --shard 1/2 </dev/null
assert_eq 1 "$STATUS" "the later suite still fails the shard"
assert_contains "$OUTPUT" "1 of 2 test file(s) FAILED" "both planned suites ran"

it "a premature end of the execution list fails even if all executed suites pass"
printf ':\n' > "$fixture/test_a.sh"
# Simulate EOF after the first suite without changing the computed shard plan.
cat > "$fixture/early-eof.sh" <<'ENV'
case "$0" in
    */run.sh)
        read() {
            [ "$total_files" -eq 0 ] || return 1
            builtin read "$@"
        }
        ;;
esac
ENV
run env BASH_ENV="$fixture/early-eof.sh" "$BASH" "$fixture/run.sh" --shard 1/2 </dev/null
assert_eq 1 "$STATUS" "an incomplete shard fails"
assert_contains "$OUTPUT" "Suite count mismatch: ran 1 of 2 planned test files" "the mismatch is reported"
assert_not_contains "$OUTPUT" "ALL GREEN" "an incomplete shard cannot report success"

it "an empty shard matches its zero-suite plan"
run "$BASH" "$fixture/run.sh" --shard 5/5
assert_eq 0 "$STATUS" "an empty shard succeeds"
assert_contains "$OUTPUT" "0 test file(s) passed" "the empty plan has no suites to run"

it "parallel shards balance worker load and execute the same suites they list"
balance="$fixture_root/balance/tests"
fixture_runner "$balance"
cat > "$balance/suite-weights.txt" <<'WEIGHTS'
test_a.sh        80 160
test_c.sh        60 120
test_b.sh        60 120
test_d.sh        50 100
test_e.sh        10  20
test_untimed.sh   -   -
WEIGHTS
for name in a b c d e untimed; do
    printf ':\n' > "$balance/test_$name.sh"
done
fixture_roster "$balance"
run "$BASH" "$balance/run.sh" --jobs 1 --shard 2/2 --list
assert_eq 0 "$STATUS" "serial planning succeeds on the skewed weights"
assert_eq $'test_b.sh\ntest_c.sh\ntest_untimed.sh' "$OUTPUT" "one worker keeps the serial assignment"
# The serial split would take 90 weight units on two workers. The parallel split
# takes 80: a and b start one shard; c and d start the other, where untimed fits behind d.
for flag in '' --native; do
    for leg in 1 2 all; do
        shard_args=()
        case "$leg" in
            1) expected=$'test_a.sh\ntest_b.sh\ntest_e.sh' ;;
            2) expected=$'test_c.sh\ntest_d.sh\ntest_untimed.sh' ;;
            all) expected=$'test_a.sh\ntest_b.sh\ntest_c.sh\ntest_d.sh\ntest_untimed.sh\ntest_e.sh' ;;
        esac
        if [ "$leg" != all ]; then shard_args=(--shard "$leg/2"); fi
        run "$BASH" "$balance/run.sh" ${flag:+"$flag"} --jobs 2 ${shard_args[@]+"${shard_args[@]}"} --list
        assert_eq 0 "$STATUS" "${flag:-Linux} $leg parallel listing succeeds"
        assert_eq "$expected" "$OUTPUT" "${flag:-Linux} $leg balances workers with stable ties and untimed weights"
        planned="$(printf '%s\n' "$OUTPUT" | LC_ALL=C sort)"
        run "$BASH" "$balance/run.sh" ${flag:+"$flag"} --jobs 2 ${shard_args[@]+"${shard_args[@]}"} </dev/null
        assert_eq 0 "$STATUS" "${flag:-Linux} $leg parallel execution succeeds"
        elapsed="$(printf '%s\n' "$OUTPUT" | sed -nE 's/^Elapsed: (test_[a-z]+\.sh) [0-9]+s$/\1/p' | LC_ALL=C sort)"
        assert_eq "$planned" "$elapsed" "${flag:-Linux} $leg runs exactly the listed suites"
    done
done

it "--jobs runs each suite exactly once, whole, and still reports every failure"
pfix_root="$(mktemp -d)" || exit 1
track_tmp "$pfix_root"
pfix="$pfix_root/tests"
fixture_runner "$pfix"
printf '# empty\n' > "$pfix/suite-weights.txt"
for n in 01 02 03 04 05 06 07 08 09 10 11 12; do
    cat > "$pfix/test_$n.sh" <<'SUITE'
name="${0##*/}"
printf '%s\n' "$name" >> "$CALLS"
[ -z "${GITHUB_STEP_SUMMARY:-}" ] || printf 'suite saw the job summary\n' >> "$CALLS"
for i in 1 2 3 4 5 6; do printf '%s line %s\n' "$name" "$i"; done
[ "$name" != test_07.sh ]
SUITE
done
fixture_roster "$pfix"
: > "$pfix/calls"
run env CALLS="$pfix/calls" GITHUB_STEP_SUMMARY="$pfix/summary" bash "$pfix/run.sh" --jobs 4
assert_eq 1 "$STATUS" "a failing suite fails a parallel run"
assert_contains "$OUTPUT" "1 of 12 test file(s) FAILED" "all twelve ran and exactly one failed"
assert_eq "test_01.sh test_02.sh test_03.sh test_04.sh test_05.sh test_06.sh test_07.sh test_08.sh test_09.sh test_10.sh test_11.sh test_12.sh" \
    "$(sort "$pfix/calls" | tr '\n' ' ' | sed 's/ $//')" "every suite ran exactly once and none saw GITHUB_STEP_SUMMARY"
whole="$(printf '%s\n' "$OUTPUT" | awk '
    /^▶ / { name = $2; held = 1; next }
    /^Elapsed: / { held = 0; next }
    held && $1 != name { bad++ }
    END { print bad + 0 }')"
assert_eq 0 "$whole" "each suite's lines stay together between its header and Elapsed line"
assert_eq 12 "$(printf '%s\n' "$OUTPUT" | grep -c '^Elapsed: test_')" "an Elapsed line per suite"
assert_contains "$(cat "$pfix/summary")" "| Seconds | Suite |" "the job summary gets a per-suite timing table"
assert_eq 12 "$(grep -c '^| [0-9]* | test_' "$pfix/summary")" "the table lists every suite"
assert_contains "$OUTPUT" "Suite wall time, slowest first" "the log prints the same table"
for invalid in '' 0 100 -1 x 1.5; do
    run bash "$pfix/run.sh" --jobs "$invalid" --list
    assert_eq 2 "$STATUS" "reject invalid --jobs: '$invalid'"
done
run bash "$pfix/run.sh" --jobs
assert_eq 2 "$STATUS" "--jobs needs a value"
run bash "$pfix/run.sh" --jobs 3 --shard 13/13
assert_eq 0 "$STATUS" "an empty parallel shard succeeds"
assert_contains "$OUTPUT" "0 test file(s) passed" "an empty parallel shard has nothing to run"

it "--jobs really overlaps suites; the serial default does not (rendezvous, not timing)"
rm -f "$pfix"/test_*.sh
for pair in a:b b:a; do
    me="${pair%%:*}"; other="${pair##*:}"
    cat > "$pfix/test_$me.sh" <<SUITE
: > "\$RV/$me"
for ((n = 0; n < \$WAIT; n++)); do [ ! -e "\$RV/$other" ] || exit 0; sleep 0.05; done
exit 1
SUITE
done
fixture_roster "$pfix"
mkdir "$pfix/rv"
run env RV="$pfix/rv" WAIT=600 bash "$pfix/run.sh" --jobs 2
assert_eq 0 "$STATUS" "two suites that wait for each other both finish only if they run at once"
rm -f "$pfix/rv"/*
run env RV="$pfix/rv" WAIT=10 bash "$pfix/run.sh"
assert_eq 1 "$STATUS" "the same pair cannot rendezvous serially"

# Names of the pid files under $1 whose process is still alive after up to 10 s.
survivors() {
    local dir=$1 f n alive=""
    shift
    for ((n = 0; n < 100; n++)); do
        alive=""
        for f in "$@"; do
            if kill -0 "$(cat "$dir/$f")" 2>/dev/null; then alive="$alive $f"; fi
        done
        [ -z "$alive" ] && break; sleep 0.1
    done
    printf '%s' "$alive"
}
wait_for_files() { # dir file...: up to 60 s
    local dir=$1 f n ready
    shift
    for ((n = 0; n < 600; n++)); do
        ready=true
        for f in "$@"; do [ -s "$dir/$f" ] || ready=false; done
        "$ready" && return 0; sleep 0.1
    done
    return 1
}

it "--jobs: TERM gives a suite time to clean up a child in its own process group"
rm -f "$pfix"/test_*.sh; rm -rf "$pfix/rv" "$pfix/tmp"; mkdir "$pfix/rv" "$pfix/tmp"
cat > "$pfix/test_a.sh" <<'SUITE'
set -m
sleep 600 &
child=$!
printf '%s\n' "$$" > "$RV/a.suite"
printf '%s\n' "$child" > "$RV/a.child"
trap 'sleep 0.7; kill "$child"; : > "$RV/cleaned"; exit 0' TERM
while :; do wait; done
SUITE
fixture_roster "$pfix"
env RV="$pfix/rv" TMPDIR="$pfix/tmp" bash "$pfix/run.sh" --jobs 2 > "$pfix/term.out" 2>&1 &
runner=$!
if wait_for_files "$pfix/rv" a.suite a.child; then _ok "the suite is active"; else _no "the suite is active" "not started in 60 s"; fi
kill -TERM "$runner"
runner_status=0; wait "$runner" || runner_status=$?
assert_eq 143 "$runner_status" "an interrupted runner exits 143"
assert_file "$pfix/rv/cleaned" "the suite finished its own cleanup before any KILL"
assert_eq "" "$(survivors "$pfix/rv" a.suite a.child)" "nothing from the suite survives the runner"
assert_eq "" "$(ls -A "$pfix/tmp")" "the runner removed its state directory and timing file"
assert_contains "$(cat "$pfix/term.out")" "Interrupted" "the interruption is reported"
assert_not_contains "$(cat "$pfix/term.out")" "ALL GREEN" "an interrupted runner cannot report success"

it "--jobs: a suite that exits leaves nothing behind in its process group"
rm -f "$pfix"/test_*.sh; rm -rf "$pfix/rv"; mkdir "$pfix/rv"
cat > "$pfix/test_a.sh" <<'SUITE'
sleep 600 &
printf '%s\n' "$!" > "$RV/a.child"
exit 0
SUITE
echo 'echo b ran' > "$pfix/test_b.sh"
fixture_roster "$pfix"
run env RV="$pfix/rv" bash "$pfix/run.sh" --jobs 2
assert_eq 0 "$STATUS" "a clean suite that left a child still passes"
assert_eq "" "$(survivors "$pfix/rv" a.child)" "the runner retired the child before it exited"

it "--jobs: a suite killed from outside is a failure and its child is retired"
rm -f "$pfix"/test_*.sh; rm -rf "$pfix/rv"; mkdir "$pfix/rv"
cat > "$pfix/test_a.sh" <<'SUITE'
sleep 600 &
printf '%s\n' "$!" > "$RV/a.child"
printf '%s\n' "$$" > "$RV/a.suite"
wait
SUITE
echo 'echo b ran' > "$pfix/test_b.sh"
fixture_roster "$pfix"
env RV="$pfix/rv" bash "$pfix/run.sh" --jobs 2 > "$pfix/kill.out" 2>&1 &
runner=$!
if wait_for_files "$pfix/rv" a.suite a.child; then _ok "the suite is active"; else _no "the suite is active" "not started in 60 s"; fi
kill -KILL "$(cat "$pfix/rv/a.suite")"
runner_status=0; wait "$runner" || runner_status=$?
assert_eq 1 "$runner_status" "a suite killed by a signal fails the shard"
assert_contains "$(cat "$pfix/kill.out")" "1 of 2 test file(s) FAILED" "the signalled suite is counted, not skipped"
assert_eq "" "$(survivors "$pfix/rv" a.suite a.child)" "nothing from the killed suite survives the runner"

it "invalid plans and broken allowlists cannot silently pass"
for invalid in '' 0/2 3/2 1/0 01/2 1//2 1/99999999999999999999; do
    run bash "$fixture/run.sh" --shard "$invalid" --list
    assert_eq 2 "$STATUS" "reject invalid shard: '$invalid'"
done
printf '%s\n' test_b.sh >> "$fixture/native-suites.txt"
run bash "$fixture/run.sh" --native --shard 1/4 --list
assert_eq 1 "$STATUS" "reject duplicate allowlist entries"
printf '%s\n' test_missing.sh > "$fixture/native-suites.txt"
run bash "$fixture/run.sh" --native --shard 1/4 --list
assert_eq 1 "$STATUS" "reject missing allowlist entries"
fixture_roster "$fixture"
printf 'exit 77\n' > "$fixture/test_unclassified.sh"
for flag in '' --native --native-pr; do
    run bash "$fixture/run.sh" ${flag:+"$flag"}
    assert_eq 1 "$STATUS" "unclassified entries fail planning for ${flag:-Linux}"
    assert_contains "$OUTPUT" "Unclassified suite: test_unclassified.sh" "drift is named"
    assert_not_contains "$OUTPUT" "Product-Kit test suite" "no tests run with invalid rosters"
done

it "the actual suite lists are each partitioned exactly once for serial and CI jobs"
LC_ALL=C
export LC_ALL
linux_suites="$(for suite in "$TESTS_DIR"/test_*.sh; do printf '%s\n' "${suite##*/}"; done)"
native_suites="$(grep -vE '^(#|$)' "$TESTS_DIR/native-suites.txt" | sort)"
pr_suites="$(comm -23 <(printf '%s\n' "$native_suites") \
    <(awk '!/^#/ && NF { print $1 }' "$TESTS_DIR/native-pr-depth.txt" | sort))"
for platform in linux native native-pr; do
    flags=()
    case "$platform" in
        linux) expected="$linux_suites"; ci_plan=4/2 ;;
        native) flags=(--native); expected="$native_suites"; ci_plan=3/4 ;;
        native-pr) flags=(--native-pr); expected="$pr_suites"; ci_plan=3/2 ;;
    esac
    run "$BASH" "$TESTS_DIR/run.sh" ${flags[@]+"${flags[@]}"} --list
    assert_eq 0 "$STATUS" "$platform unsharded listing succeeds"
    assert_eq "$expected" "$(printf '%s\n' "$OUTPUT" | sort)" "$platform unsharded listing matches its source"
    for plan in 1/2 1/4 "$ci_plan"; do
        jobs="${plan%/*}"; count="${plan#*/}"
        all="$fixture/$platform-$jobs-$count"
        : > "$all"
        for ((leg = 1; leg <= count; leg++)); do
            run "$BASH" "$TESTS_DIR/run.sh" ${flags[@]+"${flags[@]}"} --list --jobs "$jobs" --shard "$leg/$count"
            assert_eq 0 "$STATUS" "$platform $leg/$count with $jobs jobs planning succeeds"
            [ -z "$OUTPUT" ] || printf '%s\n' "$OUTPUT" >> "$all"
        done
        assert_eq "" "$(sort "$all" | uniq -d)" "$platform $count shards with $jobs jobs are pairwise disjoint"
        assert_eq "$expected" "$(sort "$all")" "$platform $count shards with $jobs jobs cover every suite"
    done
done

# Read the checked-in workflow shape and execute its actual shard and aggregate run blocks.
job_body() { # workflow job
    awk -v job="$2" '
        $0 == "  " job ":" { wanted = 1; next }
        wanted && /^  [^ ]/ { exit }
        wanted { print }
    ' "$1"
}
step_run() { # optional step id; without one, extract the job's first run block
    awk -v id="${1:-}" '
        body && /^[[:space:]]*$/ { print ""; next }
        body && /^          / { sub(/^          /, ""); print; next }
        body { exit }
        /^      - / { selected = (id == ""); next }
        $0 == "        id: " id { selected = 1; next }
        selected && /^        run: \|$/ { body = 1 }
    '
}
shard_step() ( # run the rendered step with GitHub Actions' default bash -e
    cd "$shard_workspace" || exit 1
    env -i PATH="$PATH" RUNNER_TEMP="$shard_workspace/runner temp" \
        EVENT_NAME="${2:-}" \
        RUNNER_TRACE="$shard_workspace/calls" RUNNER_EXIT="$1" bash -e step.sh
)
aggregate() {
    run env -i PATH="$PATH" "$@" bash --noprofile --norc -eo pipefail -c "$gate_script"
}

shard_workspace="$fixture/workspace"
mkdir -p "$shard_workspace/tests" "$shard_workspace/runner temp" || exit 1
cat > "$shard_workspace/tests/run.sh" <<'RECORDER'
{
    printf 'invocation'
    printf ' %q' "$@"
    printf '\n'
} >> "$RUNNER_TRACE" || exit 1
exit "$RUNNER_EXIT"
RECORDER

it "supersede runs per workflow and PR without cancelling main pushes or manual runs"
metadata="github.event.action == 'edited' && !github.event.changes.base && (github.event.changes.title || github.event.changes.body)"
for workflow in "$PK_ROOT"/.github/workflows/ci{,-macos}.yml; do
    assert_eq 'concurrency:' "$(grep -E '^[[:space:]]*concurrency:' "$workflow" || true)" \
        "${workflow##*/}: only workflow-level concurrency"
    suffix=""
    if [ "${workflow##*/}" = ci.yml ]; then suffix="\${{ $metadata && '-metadata' || '' }}"; fi
    assert_eq "  group: \${{ github.workflow }}-\${{ github.event_name }}-\${{ github.event.pull_request.number || github.run_id }}$suffix
  cancel-in-progress: \${{ github.event_name == 'pull_request' }}" \
        "$(awk '/^concurrency:$/ { found = 1; next }
            found && /^  / { if ($0 !~ /^  *#/) print; next }
            found { exit }' "$workflow")" \
        "${workflow##*/}: PR heads share a workflow-specific group; other runs have distinct IDs and are never cancelled"
done

it "the workflows execute each matrix leg once, preserve check names, and fail closed"
shard_expression='${{ matrix.shard }}'
for platform in linux native-pr native-schedule native-manual; do
    gate_event=()
    event=""
    condition='${{ always() }}'
    if [ "$platform" = linux ]; then
        workflow="$PK_ROOT/.github/workflows/ci.yml"
        matrix=test-shards; ids='[1, 2]'; count=2; image=ubuntu-24.04; ceiling=45
        gate=linux-gate; check_name='test'; deps='[test-shards, checks]'
        jobs=4; suite_command='bash tests/run.sh --jobs 4 --shard "${{ matrix.shard }}/2"'
    else
        workflow="$PK_ROOT/.github/workflows/ci-macos.yml"
        matrix=native-shards; image=macos-15; ceiling=90
        ids='${{ fromJSON(github.event_name == '\''pull_request'\'' && '\''[1,2]'\'' || '\''[1,2,3,4]'\'') }}'
        gate=portable-helpers-macos; check_name='portable helpers (macOS)'; deps='[classify, native-shards]'
        jobs=3; suite_command='/bin/bash tests/run.sh "$plan" --jobs 3 --shard "${{ matrix.shard }}/$total"'
        case "$platform" in
            native-pr) mode=--native-pr; count=2; event=pull_request ;;
            native-schedule) mode=--native; count=4; event=schedule ;;
            native-manual) mode=--native; count=4; event=workflow_dispatch ;;
        esac
        gate_event=("EVENT_NAME=$event")
    fi
    matrix_body="$(job_body "$workflow" "$matrix")"
    gate_body="$(job_body "$workflow" "$gate")"
    assert_eq "    name: $check_name" "$(printf '%s\n' "$gate_body" | grep '^    name:')" "$platform required check name"
    assert_eq "    needs: $deps" "$(printf '%s\n' "$gate_body" | grep '^    needs:')" "$platform aggregate needs every lane"
    assert_eq "    if: $condition" "$(printf '%s\n' "$gate_body" | grep -E '^[[:space:]]*(- )?if:' || true)" "$platform aggregate always runs for validation"
    if [ "$platform" != linux ]; then
        # A classifier that published true and then failed must still run every shard.
        assert_eq "    if: \${{ !cancelled() && !(needs.classify.result == 'success' && needs.classify.outputs.docs-only == 'true') }}" \
            "$(printf '%s\n' "$matrix_body" | grep '^    if:')" "native shards skip only when classify succeeded and said docs-only"
        assert_contains "$matrix_body" '    needs: [classify]' "native shards wait for the classifier"
    else
        assert_eq "" "$(printf '%s\n' "$matrix_body" | grep -E '^[[:space:]]*(- )?if:' || true)" \
            "every Linux suite runs both shards, including PR edits"
    fi
    assert_contains "$matrix_body" "    runs-on: $image" "$platform uses its native hosted image"
    assert_contains "$matrix_body" "    timeout-minutes: $ceiling" "$platform retains its timeout ceiling"
    assert_contains "$matrix_body" "      fail-fast: false" "$platform does not cancel siblings after a failure"
    assert_contains "$matrix_body" "        shard: $ids" "$platform declares every shard"
    if [ "$platform" = linux ]; then
        assert_not_contains "$matrix_body" '    needs:' "$platform matrix has no prerequisite"
    fi
    assert_contains "$matrix_body" "$suite_command" "$platform calls the correct runner and shard"
    assert_contains "$matrix_body" '        id: suite' "$platform identifies the suite step"
    assert_contains "$matrix_body" 'export HOME="$scratch/home" TMPDIR="$scratch/tmp"' "$platform sets isolated shard fixture paths"
    shard_script="$(printf '%s\n' "$matrix_body" | step_run suite)"
    [ -n "$shard_script" ] || _no "$platform suite step must have a run block"
    assert_contains "$gate_body" 'MATRIX_RESULT: ${{ needs.'"$matrix"'.result }}' "$platform checks the matrix outcome"
    keys=(MATRIX_RESULT)
    if [ "$platform" = linux ]; then
        checks_body="$(job_body "$workflow" checks)"
        assert_contains "$checks_body" '    runs-on: ubuntu-24.04' "Linux checks run on the hosted Linux image"
        assert_not_contains "$checks_body" '    needs:' "Linux checks run in parallel"
        assert_eq "" "$(printf '%s\n' "$checks_body" | grep -E '^[[:space:]]*(- )?if:' || true)" \
            "every Linux suite runs lint and compatibility, including PR edits"
        for legacy in adoption_gate doctor lifecycle spec_navigation; do
            assert_contains "$checks_body" "bash tests/test_$legacy.sh" "legacy mawk: $legacy still runs"
        done
        assert_contains "$checks_body" 'run: jq --version' "Linux checks verify jq"
        assert_contains "$checks_body" 'xargs -0 shellcheck --exclude=SC1091' "Linux checks lint all scripts"
        assert_contains "$checks_body" 'git diff --check 4b825dc642cb6eb9a060e54bf8d69288fbee4904 HEAD' "Linux checks cumulative whitespace"
        assert_contains "$gate_body" 'CHECKS_RESULT: ${{ needs.checks.result }}' "Linux aggregate checks the compatibility and lint outcome"
        keys+=(CHECKS_RESULT)
    else
        assert_contains "$matrix_body" "PRDKIT_EXTRA_STATES: \${{ github.event_name == 'workflow_dispatch' && '12' || '0' }}" \
            "native manual runs still exercise extra generated states"
        assert_contains "$matrix_body" 'python3 -I tests/lib/native_surface.py compare tests/native-surface.tsv "$surface"' \
            "native runs compare measured rows after the unshimmed suite"
        assert_contains "$matrix_body" 'if-no-files-found: error' "missing artifact fails the lane"
        assert_eq 2 "$(printf '%s\n' "$matrix_body" | grep -cxF '        if: ${{ matrix.shard == 1 }}')" \
            "only one shard measures and uploads the surface"
    fi
    for ((leg = 1; leg <= count; leg++)); do
        assert_contains "$matrix_body" "shard-$leg: \${{ matrix.shard == $leg && steps.suite.outcome == 'success' && 'success' || '' }}" \
            "$platform leg $leg publishes its own success marker only"
        assert_contains "$gate_body" "SHARD_$leg: \${{ needs.$matrix.outputs.shard-$leg }}" "$platform aggregate reads the marker from leg $leg"
        keys+=("SHARD_$leg")

        printf '%s\n' "${shard_script//"$shard_expression"/$leg}" > "$shard_workspace/step.sh"
        expected="invocation --jobs $jobs --shard $leg/$count"
        if [ "$platform" != linux ]; then expected="invocation $mode --jobs $jobs --shard $leg/$count"; fi
        for runner_exit in 0 17; do
            : > "$shard_workspace/calls"
            run shard_step "$runner_exit" "$event"
            assert_eq "$expected" "$(cat "$shard_workspace/calls")" \
                "$platform $leg/$count invokes its runner exactly once with execution args (runner exit $runner_exit)"
            if [ "$runner_exit" -eq 0 ]; then
                assert_eq 0 "$STATUS" "$platform $leg/$count step passes with a successful runner"
            elif [ "$STATUS" -eq 0 ]; then
                _no "$platform $leg/$count step must fail when the runner fails"
            else
                _ok "$platform $leg/$count step fails with the runner"
            fi
        done
    done

    gate_script="$(printf '%s\n' "$gate_body" | step_run)"
    [ -n "$gate_script" ] || _no "$platform aggregate must have a run block"
    passing=()
    for key in "${keys[@]}"; do passing+=("$key=success"); done
    aggregate ${gate_event[@]+"${gate_event[@]}"} "${passing[@]}"
    assert_eq 0 "$STATUS" "$platform aggregate passes when all work succeeded"
    for i in "${!keys[@]}"; do
        for rejected in failure cancelled timed_out skipped ''; do
            altered=("${passing[@]}")
            altered[i]="${keys[i]}=$rejected"
            aggregate ${gate_event[@]+"${gate_event[@]}"} "${altered[@]}"
            assert_eq 1 "$STATUS" "$platform aggregate rejects ${keys[i]}='$rejected'"
        done
    done
done

it "unknown native events refuse to start a plan"
matrix_body="$(job_body "$PK_ROOT/.github/workflows/ci-macos.yml" native-shards)"
shard_script="$(printf '%s\n' "$matrix_body" | step_run suite)"
printf '%s\n' "${shard_script//"$shard_expression"/1}" > "$shard_workspace/step.sh"
: > "$shard_workspace/calls"
run shard_step 0 unexpected
assert_eq 1 "$STATUS" "an unknown event cannot start a native plan"
assert_eq "" "$(cat "$shard_workspace/calls")" "an unknown event did not start the runner"

it "the macOS aggregate accepts skipped shards only for a successful docs-only classification"
gate_body="$(job_body "$PK_ROOT/.github/workflows/ci-macos.yml" portable-helpers-macos)"
gate_script="$(printf '%s\n' "$gate_body" | step_run)"
skipped_ok() { # classify result, docs-only output, matrix result, optional event and stray outcome
    aggregate EVENT_NAME="${4:-pull_request}" CLASSIFY_RESULT="$1" DOCS_ONLY="$2" MATRIX_RESULT="$3" \
        SHARD_1="${5:-}" SHARD_2= SHARD_3= SHARD_4=
}
skipped_ok success true skipped
assert_eq 0 "$STATUS" "docs-only skips pass"
for row in success:false:skipped success::skipped failure:true:skipped cancelled:true:skipped skipped:true:skipped \
    success:true:failure success:true:cancelled success:true:success ::skipped; do
    IFS=: read -r c d m <<< "$row"
    skipped_ok "$c" "$d" "$m"
    assert_eq 1 "$STATUS" "skipped shards rejected (classify='$c' docs-only='$d' matrix='$m')"
done
for event in schedule workflow_dispatch unexpected; do
    skipped_ok success true skipped "$event"
    assert_eq 1 "$STATUS" "$event cannot accept a docs-only skip"
done
skipped_ok success true skipped pull_request success
assert_eq 1 "$STATUS" "a skipped matrix cannot have a published shard outcome"
aggregate EVENT_NAME=pull_request CLASSIFY_RESULT=failure DOCS_ONLY=true MATRIX_RESULT=success SHARD_1=success SHARD_2=success
assert_eq 0 "$STATUS" "a failed classify still passes when both PR shards ran green"
aggregate EVENT_NAME=pull_request CLASSIFY_RESULT=success DOCS_ONLY=true MATRIX_RESULT=success SHARD_1=success SHARD_2=success
assert_eq 1 "$STATUS" "a successful docs-only classification requires the skip"
aggregate EVENT_NAME=pull_request CLASSIFY_RESULT=success DOCS_ONLY=false MATRIX_RESULT=success SHARD_1=success SHARD_2=success SHARD_3=success
assert_eq 1 "$STATUS" "a PR cannot silently accept an extra shard"

it "the classifier fails closed and accepts only Markdown outside .github/"
classify_script="$(job_body "$PK_ROOT/.github/workflows/ci-macos.yml" classify | step_run classify)"
[ -n "$classify_script" ] || _no "the classifier must have a run block"
origin="$fixture/classify-origin"
git init -q "$origin" || exit 1
(
    cd "$origin" || exit 1
    git config user.email t@example.com; git config user.name t
    mkdir -p docs .github scripts
    echo a > README.md; echo a > docs/a.md; echo a > scripts/a.sh; echo a > .github/a.md; echo a > b.mdx
    git add -A; git commit -q -m base
)
base_sha="$(git -C "$origin" rev-parse HEAD)"
classify_case() { # label expected [-x setup-command] path... ; edits each path in a clone, then classifies it
    local label="$1" expected="$2" setup="" work out; shift 2
    if [ "${1:-}" = -x ]; then setup="$2"; shift 2; fi
    work="$fixture/classify-$label"
    git clone -q "$origin" "$work" || exit 1
    for f in "$@"; do mkdir -p "$work/$(dirname "$f")"; echo "$label" >> "$work/$f"; done
    (cd "$work" && git config user.email t@example.com && git config user.name t \
        && { [ -z "$setup" ] || eval "$setup"; } && git add -A && git commit -q --allow-empty -m change) || exit 1
    out="$fixture/classify-$label.out"; : > "$out"
    printf '%s\n' "$classify_script" > "$work/step.sh"
    (cd "$work" && env -i PATH="${CLASSIFY_PATH:-$PATH}" BASE_SHA="${CLASSIFY_BASE:-$base_sha}" GITHUB_SHA="$(git rev-parse HEAD)" \
        GITHUB_OUTPUT="$out" SHIM_MODE="${SHIM_MODE:-}" SHIM_RAW="${SHIM_RAW:-}" TMPDIR="$fixture" bash -e step.sh > "$out.log" 2>&1) || true
    assert_eq "$expected" "$(cat "$out")" "classify $label"
    assert_contains "$(cat "$out.log")" "changed-paths=" "classify $label logs its decision"
}
classify_case md docs-only=true README.md docs/a.md docs/new.md
classify_case spaces docs-only=true "docs/with space.md"
classify_case newline-md docs-only=true -x 'printf x > "$(printf "docs/a\nb.md")"'
classify_case newline-other docs-only=false -x 'printf x > "$(printf "docs/a.md\nb")"'
classify_case code docs-only=false README.md scripts/a.sh
classify_case mdx docs-only=false b.mdx
classify_case github-md docs-only=false README.md .github/a.md
classify_case workflow docs-only=false .github/workflows/ci-macos.yml
classify_case empty docs-only=false
classify_case symlink docs-only=false -x 'ln -s README.md docs/link.md'
classify_case gitlink docs-only=false -x 'git update-index --add --cacheinfo 160000,'"$base_sha"',docs/sub.md'
classify_case exec-mode docs-only=false -x 'chmod +x README.md'
classify_case overlimit docs-only=false -x 'mkdir -p many; for n in $(seq 1 501); do : > many/f$n.md; done'
classify_case atlimit docs-only=true -x 'mkdir -p many; for n in $(seq 1 500); do : > many/f$n.md; done'
CLASSIFY_BASE=0000000000000000000000000000000000000000 classify_case badbase docs-only=false README.md
# A diff that cannot be parsed or read must fail closed: git is shimmed for the diff step only.
shim="$fixture/shim"; mkdir -p "$shim"
real_git="$(command -v git)"
cat > "$shim/git" <<SHIM
#!/bin/sh
case "\$1" in
    diff) case "\$SHIM_MODE" in garbage) printf 'garbage' ;; truncated) printf ':100644 100644 a b M\0' ;; raw) printf "\$SHIM_RAW" ;; *) exit 3 ;; esac; exit \${SHIM_EXIT:-0} ;;
    *) exec "$real_git" "\$@" ;;
esac
SHIM
chmod +x "$shim/git"
# Exact status and mode pairs only: the allowlist is A 000000>100644, D 100644>000000, M 100644>100644.
raw_case() { SHIM_MODE=raw SHIM_RAW="$3" CLASSIFY_PATH="$shim:$PATH" classify_case "raw-$1" "$2" README.md; }
Z='\0'
raw_case ok-m docs-only=true ":100644 100644 a b M${Z}x.md${Z}"
raw_case ok-a docs-only=true ":000000 100644 a b A${Z}x.md${Z}"
raw_case ok-d docs-only=true ":100644 000000 a b D${Z}x.md${Z}"
raw_case status-x docs-only=false ":100644 100644 a b X${Z}x.md${Z}"
raw_case status-t docs-only=false ":100644 100644 a b T${Z}x.md${Z}"
raw_case status-u docs-only=false ":100644 100644 a b U${Z}x.md${Z}"
raw_case status-r docs-only=false ":100644 100644 a b R100${Z}x.md${Z}"
raw_case m-absent docs-only=false ":000000 000000 a b M${Z}x.md${Z}"
raw_case a-wrong-modes docs-only=false ":100644 100644 a b A${Z}x.md${Z}"
raw_case d-wrong-modes docs-only=false ":000000 100644 a b D${Z}x.md${Z}"
for mode in garbage truncated readerror; do
    SHIM_MODE=$mode CLASSIFY_PATH="$shim:$PATH" classify_case "parse-$mode" docs-only=false README.md
done

finish
