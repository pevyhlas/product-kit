#!/usr/bin/env bash
# Product-Kit test runner. Runs each selected suite in its own Bash process.
# The default selection is every tests/test_*.sh file, including the offline host lifecycle.
#
# Usage: bash tests/run.sh [-v] [--native] [--shard K/N] [--jobs J] [--list]
# --native uses the macOS allowlist and weights; --list prints the plan without running it.
# --jobs J runs up to J suites at once (default 1, serial). Suites own private temp directories,
# so they are parallel-safe; each suite's output is buffered and printed whole when it ends.
# After the run, a per-suite wall-time table (slowest first) is printed and, when
# GITHUB_STEP_SUMMARY is set, appended to it so speed regressions are visible in CI.

set -uo pipefail
TESTS_DIR="$(CDPATH="" cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)" || exit 1
# Suites (and fixtures that run this runner) must never write to the job summary themselves.
summary_file="${GITHUB_STEP_SUMMARY:-}"; unset GITHUB_STEP_SUMMARY
VFLAG=""
native=false; list=false; shard=""; shards=""; jobs=1
usage() {
    echo 'Usage: bash tests/run.sh [-v] [--native] [--shard K/N] [--jobs J] [--list]' >&2
    exit 2
}
# Limit each number to nine digits so arithmetic is exact on every supported Bash.
shard_format='^([1-9][0-9]{0,8})/([1-9][0-9]{0,8})$'
while [ "$#" -gt 0 ]; do
    case "$1" in
        -v) VFLAG="-v" ;;
        --native) native=true ;;
        --list) list=true ;;
        --shard)
            [ -z "$shard" ] && [[ "${2:-}" =~ $shard_format ]] || usage
            shard="${BASH_REMATCH[1]}"; shards="${BASH_REMATCH[2]}"
            [ "$shard" -le "$shards" ] || usage
            shift
            ;;
        --jobs)
            [[ "${2:-}" =~ ^[1-9][0-9]?$ ]] || usage
            jobs="$2"
            shift
            ;;
        *) usage ;;
    esac
    shift
done

suite_list() {
    local f name seen=$'\n'
    if ! "$native"; then
        for f in "$TESTS_DIR"/test_*.sh; do
            [ -e "$f" ] || continue
            printf '%s\n' "${f##*/}"
        done
        return 0
    fi
    while IFS= read -r name || [ -n "$name" ]; do
        case "$name" in
            ''|\#*) continue ;;
            */*|*[!a-zA-Z0-9_.-]*) echo "Invalid native suite: $name" >&2; return 1 ;;
            test_*.sh) ;;
            *) echo "Invalid native suite: $name" >&2; return 1 ;;
        esac
        case "$seen" in
            *$'\n'"$name"$'\n'*) echo "Duplicate native suite: $name" >&2; return 1 ;;
        esac
        if [ ! -f "$TESTS_DIR/$name" ]; then
            echo "Missing native suite: $name" >&2
            return 1
        fi
        seen="$seen$name"$'\n'
        printf '%s\n' "$name"
    done < "$TESTS_DIR/native-suites.txt"
    [ "$seen" != $'\n' ] || { echo 'No native suites listed' >&2; return 1; }
}

# Suites on stdin as "weight<TAB>name", heaviest first (C-locale name breaks ties).
weighted_order() {
    local column=2 default_weight=30 LC_ALL=C
    export LC_ALL
    if "$native"; then column=3; default_weight=60; fi
    awk -v column="$column" -v fallback="$default_weight" '
        FILENAME != "-" {
            if (NF && $1 !~ /^#/ && $column ~ /^[0-9]+$/) weight[$1] = $column
            next
        }
        NF { printf "%d\t%s\n", ($0 in weight ? weight[$0] : fallback), $0 }
    ' "$TESTS_DIR/suite-weights.txt" - |
        sort -k1,1nr -k2
}

shard_plan() {
    # Assign to the lowest-index lightest bin; unvisited bins are empty, so only the first
    # of them can win a tie.
    weighted_order |
        awk -v wanted="$shard" -v bins="$shards" '
            {
                best = 1
                for (i = 2; i <= bins && i <= used + 1; i++)
                    if (load[i] < load[best]) best = i
                if (best > used) used = best
                load[best] += $1
                if (best == wanted) print substr($0, index($0, "\t") + 1)
            }
        '
}

suites="$(suite_list)" || exit 1
if [ -n "$shard" ]; then
    suites="$(printf '%s\n' "$suites" | shard_plan)" || exit 1
fi
if "$list"; then
    [ -z "$suites" ] || printf '%s\n' "$suites"
    exit 0
fi

if [ -t 1 ]; then G=$'\033[32m'; R=$'\033[31m'; B=$'\033[1m'; Z=$'\033[0m'; else G=; R=; B=; Z=; fi

suite_bash=bash
if "$native"; then suite_bash="$BASH"; fi
planned_files="$(printf '%s\n' "$suites" | awk 'length($0) { count++ } END { print count+0 }')" || exit 1
total_files=0; failed_files=0
timings="$(mktemp "${TMPDIR:-/tmp}/prdkit-timings.XXXXXX")" || exit 1
state=""
# shellcheck disable=SC2329 # invoked by the EXIT trap
cleanup_state() { rm -f "$timings"; if [ -n "$state" ]; then rm -rf "$state"; fi; }
trap cleanup_state EXIT
echo "${B}Product-Kit test suite${shard:+ — shard $shard/$shards}${Z}"
echo

if [ "$jobs" -le 1 ]; then
    while IFS= read -r name; do
        [ -n "$name" ] || continue
        total_files=$((total_files+1))
        echo "${B}▶ $name${Z}"
        started=$SECONDS
        # The loop's stdin is the suite plan, not input for suites or their children.
        if "$suite_bash" "$TESTS_DIR/$name" ${VFLAG:+"$VFLAG"} </dev/null; then
            :
        else
            failed_files=$((failed_files+1))
        fi
        echo "Elapsed: $name $((SECONDS - started))s"
        printf '%s %s\n' "$((SECONDS - started))" "$name" >> "$timings"
        echo
    done <<< "$suites"
else
    # Worker pool without `wait -n` (Bash 3.2): every worker walks the same heaviest-first
    # order and claims a suite with an exclusive create (noclobber redirection: O_EXCL, unlike
    # mkdir on some userlands), so the heaviest suites start first and the pool balances
    # itself. The parent owns everything else: workers only run suites and publish an atomic
    # done record; the parent prints each suite's output whole, so a dead worker can block
    # nothing, and it stops every worker's process group on TERM or INT.
    state="$(mktemp -d "${TMPDIR:-/tmp}/prdkit-run.XXXXXX")" || exit 1
    printf '%s\n' "$suites" | weighted_order | awk -F'\t' 'NF > 1 { print $2 }' > "$state/order"
    exclusive_create() { ( set -C; : > "$1" ) 2>/dev/null; }
    worker() {
        local name idx=0 rc started elapsed
        set +m # the suite stays in the worker's process group so one signal reaches both
        while IFS= read -r name; do
            idx=$((idx+1))
            exclusive_create "$state/claim.$idx" || continue
            started=$SECONDS
            if "$suite_bash" "$TESTS_DIR/$name" ${VFLAG:+"$VFLAG"} </dev/null > "$state/out.$idx" 2>&1; then rc=0; else rc=$?; fi
            elapsed=$((SECONDS - started))
            printf '%s %s %s\n' "$rc" "$elapsed" "$name" > "$state/tmp.$idx"
            mv "$state/tmp.$idx" "$state/done.$idx"
        done < "$state/order"
    }
    pids=""
    # shellcheck disable=SC2329 # invoked by cancel_workers
    signal_group() { # signal pid: the worker's group when it leads one, else the worker alone
        kill "-$1" -- "-$2" 2>/dev/null || kill "-$1" "$2" 2>/dev/null || :
    }
    live_workers() {
        local pid
        for pid in $pids; do if kill -0 "$pid" 2>/dev/null; then return 0; fi; done
        return 1
    }
    # shellcheck disable=SC2329 # invoked by the signal traps
    cancel_workers() {
        local pid n=0
        trap '' TERM INT
        for pid in $pids; do signal_group TERM "$pid"; done
        while live_workers && [ "$n" -lt 100 ]; do sleep 0.1; n=$((n+1)); done
        for pid in $pids; do signal_group KILL "$pid"; done
        for pid in $pids; do wait "$pid" 2>/dev/null || :; done
        echo "Interrupted: stopped the running suites" >&2
    }
    trap 'cancel_workers; exit 143' TERM
    trap 'cancel_workers; exit 130' INT
    print_done() { # print every published suite record, oldest claim first
        local done_file idx rc elapsed name
        for done_file in "$state"/done.*; do
            [ -f "$done_file" ] || continue
            idx="${done_file##*.}"
            read -r rc elapsed name < "$done_file"
            echo "${B}▶ $name${Z}"; cat "$state/out.$idx"; echo "Elapsed: $name ${elapsed}s"; echo
            total_files=$((total_files+1))
            [ "$rc" -eq 0 ] || failed_files=$((failed_files+1))
            printf '%s %s\n' "$elapsed" "$name" >> "$timings"
            mv "$done_file" "$state/printed.$idx"
        done
    }
    set -m # one process group per worker
    n=0
    while [ "$n" -lt "$jobs" ]; do
        worker </dev/null &
        pids="$pids $!"
        n=$((n+1))
    done
    set +m
    while live_workers; do print_done; sleep 0.2; done
    print_done
fi

# Per-suite wall time, slowest first. Printed always; appended to the job summary in CI.
if [ -s "$timings" ]; then
    sorted="$(LC_ALL=C sort -k1,1nr -k2 "$timings")"
    total_seconds="$(printf '%s\n' "$sorted" | awk '{ t += $1 } END { print t + 0 }')"
    echo "Suite wall time, slowest first (sum ${total_seconds}s)"
    printf '%s\n' "$sorted" | awk '{ printf "  %5ss  %s\n", $1, $2 }'
    if [ -n "$summary_file" ]; then
        {
            printf '### Suite wall time%s, slowest first\n\n' "${shard:+ (shard $shard/$shards)}"
            printf 'Sum %ss across %s suite(s); jobs %s.\n\n| Seconds | Suite |\n|---:|---|\n' "$total_seconds" "$total_files" "$jobs"
            printf '%s\n' "$sorted" | awk '{ printf "| %s | %s |\n", $1, $2 }'
            printf '\n'
        } >> "$summary_file" 2>/dev/null || :
    fi
fi

echo "────────────────────────────────────────"
if [ "$total_files" -ne "$planned_files" ]; then
    echo "Suite count mismatch: ran $total_files of $planned_files planned test files" >&2
    exit 1
fi
if [ "$failed_files" -eq 0 ]; then
    echo "${G}ALL GREEN${Z} — $total_files test file(s) passed"
    exit 0
else
    echo "${R}$failed_files of $total_files test file(s) FAILED${Z}"
    exit 1
fi
