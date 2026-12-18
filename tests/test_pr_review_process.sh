#!/usr/bin/env bash
# Launcher output, cancellation, deadlines and owned process groups.
# shellcheck disable=SC2016,SC2034 # Generated scripts and shared fixture inputs.
source "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
source "$TESTS_DIR/pr-review-launcher-fixture.sh" || exit 1

printf 'launcher interpreter: %s %s (%s)\n' "$REAL_BASH" "$EXPECTED_BASH" "$(uname -s)"
if [ "$(uname -s)" = Darwin ]; then
    case "$EXPECTED_BASH" in 3.2.*) _ok 'native macOS supervisor is Bash 3.2' ;; *) _no 'native system Bash 3.2 required' "$EXPECTED_BASH" ;; esac
fi

it 'the real native gate preserves unknown fields; malformed/inconsistent output cannot pass'
git checkout -q --detach "$BASE"
sed 's/printf '\''}\\n'\''/printf '\'' , "extension": {"keep":[null,17,true]}}\\n'\''/' \
    .prdkit/scripts/bash/check-review.sh > "$FIX/gate"
cp "$FIX/gate" .prdkit/scripts/bash/check-review.sh
git add -A; git commit -qm 'future native diagnostic field'
git branch -f main HEAD
# Bash can report a job-control error before the new job runs any of its
# redirections. Exercise the inherited stream without racing the scheduler.
awk -v dir="$FIX" '
    /^    start_guard / { print "    echo spawn-" $3 " >&2" }
    /^    if ! \$groups_verified \|\| ! remove_scratch; then/ {
        print "    cp \"$root/guard.err\" \"" dir "/spawn-private\""
    }
    { print }
' "$FIX/launcher" > "$FIX/injected" || exit 1
mv "$FIX/injected" "$FIX/launcher" || exit 1
bindings "$HEAD_SHA"; launch
assert_eq 0 "$STATUS" "$OUTPUT"
assert_eq '[null,17,true]' "$(printf '%s' "$OUTPUT" | jq -c .native.extension.keep)"
assert_eq '' "$(cat "$FIX/stderr")" 'guard spawn diagnostics stay off public stderr'
assert_eq $'spawn-err\nspawn-out\nspawn-work' "$(grep '^spawn-' "$FIX/spawn-private" | LC_ALL=C sort -u)" \
    'all three guard spawn diagnostics retained privately'
instrument || exit 1
NATIVE="$(printf '%s' "$OUTPUT" | jq -c .native)"
# Synthetic NEGATIVE output-contract tests, not replacements for the real-native positive control.
for fault in multiple malformed nul binding wrong-policy-ref preview structural wrong-type missing-publisher missing-owner same-account outstanding-objection wrong-area-review missing-design exit-result overflow timeout; do
    git checkout -q --detach "$BASE"
    case "$fault" in
        multiple) printf '#!/bin/bash\nprintf '\''{}\\n{}\\n'\''\n' > "$FIX/gate" ;;
        malformed) printf '#!/bin/bash\nprintf '\''{"result":'\''\n' > "$FIX/gate" ;;
        nul) printf '#!/bin/bash\nprintf '\''{}\\000'\''\n' > "$FIX/gate" ;;
        overflow) printf '#!/bin/bash\nyes x\n' > "$FIX/gate" ;;
        timeout) printf '#!/bin/bash\nsleep 60 &\necho $! > %q\nwait\n' "$FIX/native-descendant" > "$FIX/gate" ;;
        *)
            filter=.; rc=0
            case "$fault" in
                binding) filter='.head="aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa"' ;;
                wrong-policy-ref) filter='.diagnostics.policy_ref="refs/remotes/origin/other"' ;;
                preview) filter='.result="preview"|.authority="snapshot"'; rc=3 ;;
                structural) filter='.authority="structural"' ;;
                wrong-type) filter='.head_is_pr_head="true"' ;;
                missing-publisher) filter='.tier="T1"|.reviews[0].role="owner"' ;;
                missing-owner) filter='.tier="T3"|.reviews[0].role="publisher"' ;;
                same-account) filter='.tier="T3"|.reviews=[(.reviews[0]+{role:"publisher"}),(.reviews[0]+{role:"owner"})]' ;;
                outstanding-objection) filter='.blocking=[{reviewer:1003,review:"42",role:"owner"}]' ;;
                wrong-area-review) filter='.areas=[(.reviews[0]|{area:"code",reviewer,review:"999999"})]' ;;
                missing-design) filter='.tier="T3"|.areas=[(.reviews[0]|{area:"code",reviewer,review})]|.reviews += [{role:"owner",reviewer:1003,review:"42"}]' ;;
                exit-result) rc=1 ;;
            esac
            {
                printf '#!/bin/bash\nrepo=""; while [ "$#" -gt 0 ]; do\n'
                printf '  case "$1" in --repo) shift; repo="$1" ;; esac; shift; done\n'
                printf 'p="$(git -C "$repo" rev-parse origin/HEAD)"\nt="$(git -C "$repo" rev-parse refs/remotes/origin/main)"\n'
                printf 'jq --arg p "$p" --arg t "$t" '\''.policy_at=$p|.diagnostics.policy_at=$p|.diagnostics.base_at=$t'\'' <<'\''JSON'\''\n%s\nJSON\nexit %s\n' \
                    "$(printf '%s' "$NATIVE" | jq -c "$filter")" "$rc"
            } > "$FIX/gate" ;;
    esac
    cp "$FIX/gate" .prdkit/scripts/bash/check-review.sh
    git add -A; git commit -qm "negative $fault output"
    git branch -f main HEAD
    bindings "$HEAD_SHA"
    if [ "$fault" = timeout ]; then
        arm_fixture_deadline native.json native-descendant end
    fi
    launch
    instrument
    assert_eq 1 "$STATUS" "$fault cannot authorize"
    if [ "$fault" = preview ]; then
        assert_eq 3 "$(printf '%s' "$OUTPUT" | jq -r .native_exit)"
        assert_eq snapshot "$(printf '%s' "$OUTPUT" | jq -r .native.authority)"
        assert_eq complete "$(printf '%s' "$OUTPUT" | jq -r .launcher)"
    else assert_eq refused "$(printf '%s' "$OUTPUT" | jq -r .launcher)"; fi
    if [ "$fault" = timeout ]; then
        assert_eq execution-limit "$(printf '%s' "$OUTPUT" | jq -r .error.code)"
        case "$(printf '%s' "$OUTPUT" | jq -r .native_exit)" in
            143|137) _ok 'actual signalled native exit preserved, not synthetic watchdog 124' ;;
            *) _no 'actual native timeout exit lost' "$OUTPUT" ;;
        esac
        assert_terminated "$(cat "$FIX/native-descendant")" 'native descendant terminated'
    fi
done
git branch -f main "$BASE"
bindings "$HEAD_SHA"

it 'cancellation after complete native output retains object and actual child exit'
rm -f "$FIX/native-ready" "$FIX/native-descendant"
git checkout -q --detach "$BASE"
{
    # Synthetic NEGATIVE transport: a valid diagnostic object then an intentional hang.
    printf '#!/bin/bash\ncat <<'\''JSON'\''\n%s\nJSON\n' "$NATIVE"
    printf 'sleep 60 &\necho $! > %q\necho ready > %q\nwait\n' "$FIX/native-descendant" "$FIX/native-ready"
} > .prdkit/scripts/bash/check-review.sh
git add -A; git commit -qm 'negative interrupted native transport'
git branch -f main HEAD
bindings "$HEAD_SHA"
SCRATCH_BEFORE="$(scratch_entries)"
env -i PATH="$ORIGINAL_PATH" GH_TOKEN=synthetic GITHUB_EVENT_NAME=pull_request \
    GITHUB_REPOSITORY=owner/repo GITHUB_REPOSITORY_ID=42 \
    "$REAL_BASH" "$FIX/launcher" --repository owner/repo --event "$FIX/event" --policy-ref main --owner-scope \
    > "$FIX/stdout" 2>"$FIX/stderr" &
LAUNCHER_PID=$!
await_fixture "$LAUNCHER_PID" "$FIX/native-ready" "$FIX/native-descendant" || :
assert_file "$FIX/native-ready"
kill -TERM "$LAUNCHER_PID" 2>/dev/null || :
if wait "$LAUNCHER_PID"; then STATUS=0; else STATUS=$?; fi
assert_eq 1 "$STATUS"
assert_eq refused "$(jq -r .launcher "$FIX/stdout")"
assert_eq interrupted "$(jq -r .error.code "$FIX/stdout")"
assert_eq pass "$(jq -r .native.result "$FIX/stdout")" 'native diagnostic object survives cancellation'
assert_eq true "$(jq --argjson before "$NATIVE" '.native==($before |
    .owner_decision={advisory:true,status:"unproven",reason:"launcher-refused"})' "$FIX/stdout")" \
    'cancellation preserves all other fields, including unknown extensions'
case "$(jq -r .native_exit "$FIX/stdout")" in
    143|137) _ok 'actual native cancellation exit preserved' ;;
    *) _no 'actual native cancellation exit lost' "$(cat "$FIX/stdout")" ;;
esac
assert_file "$FIX/native-descendant"
assert_terminated "$(cat "$FIX/native-descendant")" 'native cancellation terminates descendant'
assert_scratch_clean "$SCRATCH_BEFORE"
git branch -f main "$BASE"
bindings "$HEAD_SHA"

# Restore host control and short bounds only in disposable instrumentation.
it 'timeouts kill owned descendant groups and cleanup before emitting the result'
instrument
arm_fixture_deadline fetch.out descendant end
bindings "$HEAD_SHA"
rm -f "$FIX/descendant"
touch "$FIX/hang"; launch; rm "$FIX/hang"
assert_eq acquisition "$(printf '%s' "$OUTPUT" | jq -r .error.code)"
if [ -f "$FIX/descendant" ]; then
    PID="$(cat "$FIX/descendant")"
    # A zombie has terminated but can remain briefly until the host init reaps it.
    assert_terminated "$PID" 'descendant terminated'
else _no 'timeout reached owned descendant fixture'; fi

it 'the overall budget can cancel a subprocess before its per-operation limit'
instrument
arm_fixture_deadline fetch.out descendant deadline
rm -f "$FIX/descendant"
touch "$FIX/hang"; launch; rm "$FIX/hang"
assert_eq 1 "$STATUS"
assert_eq overall-timeout "$(printf '%s' "$OUTPUT" | jq -r .error.code)"
assert_file "$FIX/descendant" 'overall budget interrupted a running fetch'

it 'cancellation cleans owned groups before emitting refusal'
instrument
rm -f "$FIX/descendant"
touch "$FIX/hang"
SCRATCH_BEFORE="$(scratch_entries)"
env -i PATH="$ORIGINAL_PATH" GH_TOKEN=synthetic GITHUB_EVENT_NAME=pull_request \
    GITHUB_REPOSITORY=owner/repo GITHUB_REPOSITORY_ID=42 \
    "$REAL_BASH" "$FIX/launcher" --repository owner/repo --event "$FIX/event" --policy-ref main \
    > "$FIX/stdout" 2>"$FIX/stderr" &
LAUNCHER_PID=$!
await_fixture "$LAUNCHER_PID" "$FIX/descendant" || :
assert_file "$FIX/descendant" 'fetch descendant ready before cancellation'
kill -TERM "$LAUNCHER_PID" 2>/dev/null || :
if wait "$LAUNCHER_PID"; then STATUS=0; else STATUS=$?; fi
rm "$FIX/hang"
assert_eq 1 "$STATUS"
assert_eq refused "$(jq -r .launcher "$FIX/stdout")"
assert_eq interrupted "$(jq -r .error.code "$FIX/stdout")"
assert_terminated "$(cat "$FIX/descendant")" 'fetch cancellation terminates descendant'
assert_scratch_clean "$SCRATCH_BEFORE"

it 'a pre-existing scratch root does not fail a clean launch or mask a new leak'
instrument
SENTINEL="$FIX/scratch/prdkit-pr.sentinel"
mkdir "$SENTINEL"
launch
assert_eq 0 "$STATUS" 'clean launch succeeds beside a pre-existing root'
assert_eq complete "$(jq -r .launcher "$FIX/stdout")"
run test -d "$SENTINEL"
assert_eq 0 "$STATUS" 'clean launch leaves the pre-existing root alone'

it 'scratch deletion failure prevents a valid native success'
SCRATCH_BEFORE="$(scratch_entries)"
touch "$FIX/cleanup-fail"
# The normal helper intentionally asserts cleanup; test the failure contract separately.
invoke_launcher
rm "$FIX/cleanup-fail"
assert_eq 1 "$STATUS"
assert_eq cleanup-failed "$(printf '%s' "$OUTPUT" | jq -r .error.code)"
assert_eq 0 "$(printf '%s' "$OUTPUT" | jq -r .native_exit)"
LEAKED="$(new_scratch "$SCRATCH_BEFORE")"
assert_eq 1 "$(printf '%s\n' "$LEAKED" | grep -c .)" 'one newly leaked root is detected beside the sentinel'
assert_not_contains "$LEAKED" "$SENTINEL" 'only the new root is reported'
run test -d "$SENTINEL"
assert_eq 0 "$STATUS" 'failed deletion also leaves the sentinel alone'
run jq -e --arg h "$HEAD_SHA" --arg p "$BASE" '
    .native.result == "pass" and .native.authority == "host" and .native.problems == [] and
    .native.change == "001-carrier" and .native.pr == "https://github.com/owner/repo/pull/7" and
    .native.head == $h and .native.pr_head == $h and .native.head_is_pr_head == true and
    .native.base == "refs/remotes/origin/main" and .native.base_trusted == true and
    .native.policy_at == $p and .native.diagnostics.base_at == $p and
    .native.diagnostics.base_ref == "refs/remotes/origin/main" and
    .native.diagnostics.policy_at == $p and .native.diagnostics.head == $h and
    (.native.reviews | length > 0)
' "$FIX/stdout"
assert_eq 0 "$STATUS" 'only final deletion fails after a fully bound real native success'
run assert_scratch_clean "$SCRATCH_BEFORE"
assert_eq 1 "$STATUS" 'the launch cleanup assertion rejects a new leak beside the sentinel'
assert_contains "$OUTPUT" 'cleanup-failed' 'scratch leak diagnostic includes the launcher outcome'
if [ -n "$LEAKED" ]; then
    while IFS= read -r entry; do "$REAL_RM" -rf -- "$entry"; done <<< "$LEAKED"
fi
rmdir "$SENTINEL"

source "$TESTS_DIR/pr-review-process-cases.sh" || exit 1

# shellcheck source-path=SCRIPTDIR source=pr-review-queue-fixture.sh
source "$TESTS_DIR/pr-review-queue-fixture.sh" || exit 1
hanging_policy="$(queue_transport_policy hanging)" || exit 1

it 'queue cancellation and timeout retire owned native descendants before publishing'
for interruption in signal timeout; do
    rm -f "$FIX/queue-descendant" "$queue_fixture/read-merge-queue"
    instrument
    queue_publish "$hanging_policy" 41 "$head41" "$close42" &&
        queue_member_reviews "$head41" "$close42" 001-first &&
        fx_queue_snapshot owner/repo "$group_branch" before 41 && queue_event || exit 1
    SCRATCH_BEFORE="$(scratch_entries)"
    if [ "$interruption" = timeout ]; then
        arm_fixture_deadline queue.out queue-descendant deadline
        invoke_queue
        expect=overall-timeout
    else
        env -i PATH="$ORIGINAL_PATH" GH_TOKEN=synthetic GITHUB_EVENT_NAME=merge_group \
            GITHUB_REPOSITORY=owner/repo GITHUB_REPOSITORY_ID=42 GITHUB_SHA="$group" GITHUB_REF="$queue_ref" \
            "$REAL_BASH" --noprofile --norc "$FIX/launcher" --repository owner/repo --event "$FIX/event" --policy-ref main \
            > "$FIX/stdout" 2> "$FIX/stderr" &
        LAUNCHER_PID=$!
        await_fixture "$LAUNCHER_PID" "$FIX/queue-descendant" || :
        kill -TERM "$LAUNCHER_PID" 2>/dev/null || :
        if wait "$LAUNCHER_PID"; then STATUS=0; else STATUS=$?; fi
        expect=interrupted
    fi
    assert_eq 1 "$STATUS" "$interruption"
    assert_eq "native/$expect" "$(jq -r '[.error.stage,.error.code]|join("/")' "$FIX/stdout")"
    assert_eq '[null,"preview"]' "$(jq -c '.group.members[0] | [.native_exit,.native.result]' "$FIX/stdout")"
    assert_terminated "$(cat "$FIX/queue-descendant")" "$interruption terminates descendant"
    assert_scratch_clean "$SCRATCH_BEFORE"
done

finish
