#!/usr/bin/env bash
# Synthetic transport around the REAL integrated native gate. Nothing contacts a live host.
# Instrumentation is confined to disposable source/tools; production has no override interface.
# shellcheck disable=SC2016,SC2034 # generated fixture scripts and extracted selector inputs
source "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
source "$PK_ROOT/scripts/common.sh"
source "$PK_ROOT/scripts/spec-lib.sh"
STATUS=0
PROJ="$(make_inited_project)"; track_tmp "$PROJ"
cd "$PROJ" || exit 1
cat > .prdkit/memory/config.md <<'EOF'

## Configuration
- review-host: github
- review-publishers: bot:1001
- review-owner: user:1003
- review-t0-paths: docs/
- review-integration-branches: origin/integration
EOF
printf '\n## Review registry\n| Identity | Role |\n|---|---|\n| code | reviewer |\n' >> .prdkit/memory/agents.md
git add -A; git commit -qm policy
BASE="$(git rev-parse HEAD)"
git branch -f main "$BASE"
git branch integration "$BASE"
git checkout -qb feat/carrier
mkdir -p specs/changes docs
printf '# Carrier\n**Tier**: T0\n## State\n' > specs/changes/001-carrier.md
printf 'guide\n' > docs/guide.md
git add -A; git commit -qm carrier
HEAD_SHA="$(git rev-parse HEAD)"
use_gh_stub
FIX="$(mktemp -d)"; track_tmp "$FIX"
mkdir "$FIX/bin" "$FIX/scratch"
REAL_GIT="$(command -v git)"
REAL_RM="$(command -v rm)"
REAL_BASH=/bin/bash
EXPECTED_BASH="$("$REAL_BASH" --noprofile --norc -c 'printf "%s" "$BASH_VERSION"')"
printf 'launcher interpreter: %s %s (%s)\n' "$REAL_BASH" "$EXPECTED_BASH" "$(uname -s)"
if [ "$(uname -s)" = Darwin ]; then
    case "$EXPECTED_BASH" in 3.2.*) _ok 'native macOS supervisor is Bash 3.2' ;; *) _no 'native system Bash 3.2 required' "$EXPECTED_BASH" ;; esac
fi
ORIGINAL_PATH="$PATH"
# The fake gh embeds its own fixture custody, rather than exposing a production environment knob.
{
    printf '#!/bin/bash\nexport GH_STUB_DIR=%q\n' "$GH_STUB_DIR"
    printf 'exec %q "$@"\n' "$GH_STUB_DIR/bin/gh"
} > "$FIX/bin/gh"
# Only the HTTPS fetch is routed to an owned synthetic repository. All object reads, full-history
# selection, trusted extraction, review pagination and native evaluation are real.
{
    printf '#!/bin/bash\n'
    printf 'if [ -f %q ] && [ "${3:-}" = config ] && [ "${4:-}" = core.hooksPath ]; then exit 78; fi\n' \
        "$FIX/git-config-fail"
    printf 'for a in "$@"; do\n'
    printf '  if [ "$a" = fetch ]; then\n'
    printf '    [ ! -e %q ] || { sleep 60 & echo $! > %q; wait; }\n' "$FIX/hang" "$FIX/descendant"
    printf '    [ ! -e %q ] || exit 1\n' "$FIX/fetch-fail"
    printf '    args=(); for arg in "$@"; do\n'
    printf '      case "$arg" in https://github.com/owner/repo.git) arg=%q ;; esac\n' "$PROJ"
    printf '      args+=("$arg"); done\n'
    printf '    exec %q -c protocol.file.allow=always "${args[@]}"\n' "$REAL_GIT"
    printf '  fi\n'
    printf 'done\n'
    printf 'exec %q "$@"\n' "$REAL_GIT"
} > "$FIX/bin/git"
{
    printf '#!/bin/bash\n'
    printf 'if [ -f %q ] && [ "$#" = 3 ] && [ "$1" = -rf ] && [ "$2" = -- ]; then\n' "$FIX/cleanup-fail"
    printf '  case "$3" in %q/prdkit-pr.*) exit 1 ;; esac\nfi\n' "$FIX/scratch"
    printf 'exec %q "$@"\n' "$REAL_RM"
} > "$FIX/bin/rm"
chmod +x "$FIX/bin/"*
ln -s "$(command -v python3)" "$FIX/bin/python3"
instrument() {
    # Fixed source substitutions, never installed or committed as production options.
    sed -e "s|^PATH=.*|PATH=$FIX/bin:/usr/bin:/bin:/usr/sbin:/sbin:/usr/local/bin:/opt/homebrew/bin|" \
        -e "s|mktemp -d /tmp/prdkit-pr.XXXXXXXX|mktemp -d $FIX/scratch/prdkit-pr.XXXXXXXX|" \
        -e "/^set -euo pipefail/a\\
printf '%s\\\\n' \"\\\$BASH_VERSION\" > \"$FIX/interpreter\"
" \
        -e "/^ *capture_error=guard-startup\$/a\\
{ printf 'startup op=%s\\\\n' \"\\\${operation##*/}\"; cat \"\\\$root/guard.err\"; ls -l \"\\\$operation\"; } >> \"$FIX/guard-startup.diag\" 2>/dev/null || :
" \
        -e "s~capture_error=\"\\\${capture_error:-guard-startup}\"; fi~capture_error=\"\\\${capture_error:-guard-startup}\"; { printf 'missing-ready op=%s role=%s\\\\n' \"\\\${operation##*/}\" \"\\\$role\"; cat \"\\\$root/guard.err\"; ls -l \"\\\$operation\"; } >> \"$FIX/guard-startup.diag\" 2>/dev/null || :; fi~" \
        "$PK_ROOT/scripts/check-pr-review.sh" > "$FIX/launcher"
}
instrument
bindings() { # head [branch] [target] [policy branch]
    local h="$1" b="${2:-feat/carrier}" t="${3:-main}" policy_branch="${4:-main}" p tip p_route t_route
    p="$(git rev-parse "$policy_branch")"; tip="$(git rev-parse "$t")"
    p_route="$(printf '%s' "$policy_branch" | jq -sRr @uri)"
    t_route="$(printf '%s' "$t" | jq -sRr @uri)"
    fx_pr 7 "$h" "$(jq -cn --arg branch "$b" --arg target "$t" --arg tip "$tip" '
        {head:{ref:$branch,repo:{id:42}},base:{ref:$target,sha:$tip,repo:{id:42,full_name:"owner/repo"}}}')"
    printf '[]\n' > "$GH_STUB_DIR/reviews/7.json"
    fx_review 7 'Independent review.' '{"state":"APPROVED"}'
    git update-ref refs/pull/7/head "$h"
    jq -n --slurpfile pr "$GH_STUB_DIR/pulls/7.json" \
        '{action:"synchronize",number:7,repository:{id:42,full_name:"owner/repo"},pull_request:$pr[0]}' > "$FIX/event"
    jq -n --arg policy "$policy_branch" '{id:42,full_name:"owner/repo",default_branch:$policy}' \
        > "$GH_STUB_DIR/routes/repos_owner_repo.json"
    jq -n --arg sha "$p" --arg ref "refs/heads/$policy_branch" '{ref:$ref,object:{type:"commit",sha:$sha}}' \
        > "$GH_STUB_DIR/routes/git_ref_heads_${p_route}.json"
    jq -n --arg sha "$tip" --arg ref "refs/heads/$t" '{ref:$ref,object:{type:"commit",sha:$sha}}' \
        > "$GH_STUB_DIR/routes/git_ref_heads_${t_route}.json"
}
invoke_launcher() {
    local policy_args=()
    if [ -n "${POLICY_REF-main}" ]; then policy_args=(--policy-ref "${POLICY_REF-main}"); fi
    if env -i PATH="$ORIGINAL_PATH" GH_TOKEN=synthetic-read-token GITHUB_EVENT_NAME=pull_request \
        GITHUB_REPOSITORY=owner/repo GITHUB_REPOSITORY_ID=42 \
        "$@" \
        "$REAL_BASH" --noprofile --norc "$FIX/launcher" --repository owner/repo --event "$FIX/event" \
        ${policy_args[@]+"${policy_args[@]}"} \
        > "$FIX/stdout" 2>"$FIX/stderr"; then STATUS=0; else STATUS=$?; fi
    OUTPUT="$(cat "$FIX/stdout")"
}
scratch_entries() {
    local entry
    for entry in "$FIX/scratch"/prdkit-pr.*; do
        if [ -e "$entry" ] || [ -L "$entry" ]; then printf '%s\n' "$entry"; fi
    done
}
new_scratch() {
    local before=$'\n'"$1"$'\n' entry
    while IFS= read -r entry; do
        case "$before" in *$'\n'"$entry"$'\n'*) ;; *) printf '%s\n' "$entry" ;; esac
    done < <(scratch_entries)
}
assert_scratch_clean() {
    local leaked entry
    leaked="$(new_scratch "$1")"
    if [ -z "$leaked" ]; then
        _ok 'owned scratch cleaned'
    else
        _no "$_CURRENT: owned scratch cleaned" "$leaked
$(jq -cs 'last | {launcher,error,native_exit}' "$FIX/stdout")
$(while IFS= read -r entry; do
    find "$entry" \( -name '*.ready' -o -name '*.status' -o -name '*.sealed' -o -name '*.grace' \) -print
done <<< "$leaked")"
    fi
}
launch() {
    local before
    before="$(scratch_entries)"
    invoke_launcher "$@"
    assert_eq "$EXPECTED_BASH" "$(cat "$FIX/interpreter")" 'actual nested supervisor interpreter'
    assert_eq 1 "$(printf '%s' "$OUTPUT" | jq -s length)" 'one structured stdout object'
    assert_scratch_clean "$before"
}
assert_terminated() {
    local state
    if [[ ! "$1" =~ ^[1-9][0-9]*$ ]]; then _no "$2" "missing or invalid fixture PID"; return; fi
    state="$(ps -o stat= -p "$1" 2>/dev/null || true)"
    state="${state//[[:space:]]/}"
    if [[ -z "$state" || "$state" =~ ^Z[+\<NsL]*$ ]]; then _ok "$2"; else _no "$2" "$state"; fi
}
await_fixture() { # explicit fixture readiness, including on a loaded runner
    local pid="$1" first="$2" second="${3:-$2}" end=$((SECONDS+120))
    while [ "$SECONDS" -lt "$end" ]; do
        if [ -s "$first" ] && [ -s "$second" ]; then return 0; fi
        kill -0 "$pid" 2>/dev/null || return 1
        sleep 0.1
    done
    return 1
}
arm_fixture_deadline() { # capture basename, readiness file, bounded's deadline variable
    # Keep the normal deadline as a fallback if the fixture never starts. Once
    # ready, shorten only the selected clock and let the real check expire it.
    awk -v capture="$1" -v ready="$FIX/$2" -v clock="$3" '
        { print }
        /^    while \[ ! -f "\$operation\/work.status" \]/ {
            print "        if [ \"$out\" = \"$root/" capture "\" ] && [ -s \"" ready "\" ] && [ -z \"${fixture_armed:-}\" ]; then"
            print "            local fixture_armed=1; " clock "=$((SECONDS+2))"
            print "        fi"
        }
    ' "$FIX/launcher" > "$FIX/short"
    mv "$FIX/short" "$FIX/launcher"
}
bindings "$HEAD_SHA"

it 'v2 binds reviewed CI bytes to the exact attempt even after a non-producer target update'
producer_fixture="$TESTS_DIR/pr-review-producer-cases.py"
producer_helper="$PK_ROOT/scripts/review_producers.py"
if [ -f "$producer_helper" ]; then cp "$producer_helper" "$FIX/review_producers.py" || exit 1; fi
git checkout -q --detach "$BASE" || exit 1
mkdir -p .github/{workflows,actions/verify} || exit 1
printf 'original\n' > .github/workflows/verify.yml
printf 'local source\n' > .github/actions/verify/action.yml
python3 -IB "$producer_fixture" policy > .prdkit/memory/review-onboarding.json || exit 1
printf '%s\n' '{"version":2,"checks":{"Verification":"app:15368"},"paths":{}}' > .prdkit/memory/review-checks.json
git add -A && git commit -qm 'protect the v2 producer policy' || exit 1
producer_base="$(git rev-parse HEAD)"
printf 'target only\n' > target-only.txt
git add target-only.txt && git commit -qm 'advance only a non-producer path' || exit 1
git branch -f main HEAD || exit 1
git checkout -q --detach "$producer_base" || exit 1
printf 'reviewed\n' > .github/workflows/verify.yml
mkdir -p specs/changes
printf '# Change: 001-carrier\n\n**Tier**: T1\n\n## State\n\n**Step**: review\n' > specs/changes/001-carrier.md
git add -A && git commit -qm 'reviewed workflow edit' || exit 1
producer_head="$(git rev-parse HEAD)"
bindings "$producer_head" feat/producer
for producer_control in substituted wrong-pr missing-association valid; do
    python3 -IB "$producer_fixture" stub "$GH_STUB_DIR" "$producer_head" head feat/producer "$producer_control" || exit 1
    launch
    assert_eq pass "$(jq -r .native.result "$FIX/stdout")" "old-policy approvals pass for $producer_control"
    if [ "$producer_control" = valid ]; then
        assert_eq 0 "$STATUS" "$OUTPUT"
        assert_eq '["pass",101,3,151022415101]' "$(jq -c '[.producers.result,.producers.checks[0].run,.producers.checks[0].attempt,.producers.checks[0].check]' "$FIX/stdout")"
    else
        assert_eq 1 "$STATUS" "$producer_control is held: $OUTPUT"
        assert_eq '["producer-proof","hold"]' "$(jq -c '[.error.code,.producers.result]' "$FIX/stdout")"
        if [ "$producer_control" = missing-association ]; then
            assert_contains "$(jq -r '.producers.reason' "$FIX/stdout")" 'GitHub did not report a PR association'
        fi
    fi
done
git checkout -q --detach main || exit 1
printf 'target changed producer input\n' > .github/actions/verify/action.yml
git add .github/actions/verify/action.yml && git commit -qm 'advance a declared source on the target' || exit 1
git branch -f main HEAD || exit 1
bindings "$producer_head" feat/producer
launch
assert_eq 1 "$STATUS" "target producer drift: $OUTPUT"
assert_contains "$(jq -r '.producers.reason' "$FIX/stdout")" 'update the branch and re-run'
git branch -f main "$BASE" && git checkout -q feat/carrier || exit 1
bindings "$HEAD_SHA"

it 'one pure replay accepts reviewed producer edits and refuses incomplete or substituted head/group evidence'
run python3 -IB "$producer_fixture" replay "$PK_ROOT/scripts"
assert_eq 0 "$STATUS" "$OUTPUT"

it 'the registered workflow must supply a valid policy branch'
POLICY_REF='' launch
assert_eq 2 "$STATUS"
assert_eq bootstrap "$(jq -r .error.stage "$FIX/stdout")"
assert_eq policy-ref-required "$(jq -r .error.code "$FIX/stdout")"
assert_contains "$(cat "$FIX/stderr")" '3.1 requires --policy-ref <protected branch> in the registered required workflow'
assert_eq null "$(jq .native_exit "$FIX/stdout")"
for flag_first in --repository --event; do # omitted value: the next flag is not taken as the pin
    SCRATCH_BEFORE="$(scratch_entries)"
    if env -i PATH="$ORIGINAL_PATH" GH_TOKEN=synthetic-read-token GITHUB_EVENT_NAME=pull_request \
        GITHUB_REPOSITORY=owner/repo GITHUB_REPOSITORY_ID=42 \
        "$REAL_BASH" --noprofile --norc "$FIX/launcher" --policy-ref "$flag_first" \
        "$([ "$flag_first" = --repository ] && printf owner/repo || printf '%s' "$FIX/event")" \
        > "$FIX/stdout" 2>"$FIX/stderr"; then STATUS=0; else STATUS=$?; fi
    assert_eq 2 "$STATUS"
    assert_eq policy-ref-required "$(jq -r .error.code "$FIX/stdout")"
    assert_contains "$(cat "$FIX/stderr")" '3.1 requires --policy-ref <protected branch> in the registered required workflow'
    assert_eq null "$(jq .native_exit "$FIX/stdout")"
    assert_scratch_clean "$SCRATCH_BEFORE"
done
for invalid_ref in HEAD 'bad..ref' $'main\n'; do
    POLICY_REF="$invalid_ref" launch
    assert_eq 2 "$STATUS"
    assert_eq invalid-policy-ref "$(jq -r .error.code "$FIX/stdout")"
    assert_eq null "$(jq .native_exit "$FIX/stdout")"
done

it 'installed entrypoint and valid real integrated native T0 host control'
assert_file .prdkit/scripts/bash/check-pr-review.sh
printf '[]\n' > "$GH_STUB_DIR/reviews/7.json"
launch
assert_eq 0 "$STATUS" "$OUTPUT $(cat "$FIX/stderr")"
assert_eq complete "$(printf '%s' "$OUTPUT" | jq -r .launcher)"
assert_eq host "$(printf '%s' "$OUTPUT" | jq -r .native.authority)"
assert_eq "$HEAD_SHA" "$(printf '%s' "$OUTPUT" | jq -r .native.diagnostics.head)"
assert_eq "$BASE" "$(printf '%s' "$OUTPUT" | jq -r .native.diagnostics.policy_at)"
assert_eq '[]' "$(jq -c .native.reviews "$FIX/stdout")" 'complete T0 check accepts an empty review list'
fx_review 7 'Needs a correction.' "$(jq -cn --arg old "$BASE" '{state:"CHANGES_REQUESTED",commit:{oid:$old}}')"
launch
assert_eq 1 "$STATUS" 'an eligible objection fails the native T0 check'
assert_eq complete "$(jq -r .launcher "$FIX/stdout")"
assert_eq "[[1001,\"1001\",\"$BASE\"]]" "$(jq -c '[.native.blocking[] | [.reviewer,.review,.commit]]' "$FIX/stdout")"

it 'the launcher extracts the path-check evaluator from trusted policy and transports its decision'
trusted_edit refs/heads/main .prdkit/memory/review-checks.json <<'JSON'
{"version":2,"checks":{"Guide":"app:321"},"paths":{"docs/**":["Guide"]}}
JSON
bindings "$HEAD_SHA"
launch
assert_eq 1 "$STATUS" 'missing conditional check refuses even at T0'
assert_eq complete "$(jq -r .launcher "$FIX/stdout")"
assert_eq 'not started' "$(jq -r '.native.path_checks[0].state' "$FIX/stdout")"
fx_check_run "$HEAD_SHA" guide 321 100 Guide COMPLETED SUCCESS
launch
assert_eq 0 "$STATUS" "$OUTPUT"
assert_eq true "$(jq '.native.path_checks == [{name:"Guide",app:321,state:"success",paths:["docs/guide.md"]}]' "$FIX/stdout")"
git branch -f main "$BASE"

it 'trusted decision proof leaves exact-head publisher, lens, App and objection checks in force'
git checkout -q --detach "$BASE" || exit 1
cat >> .prdkit/memory/config.md <<'POLICY'
- review-lenses: code=bot:1001, design=bot:1001
- review-path-policy: {"paths":[{"glob":"**","min_tier":"T0"},{"glob":"src/**","min_tier":"T2","require":["code"]}]}
POLICY
printf '| design | reviewer |\n' >> .prdkit/memory/agents.md
printf '%s\n' '{"version":2,"checks":{"Delivery":"app:321"},"paths":{"src/**":["Delivery"]}}' \
    > .prdkit/memory/review-checks.json
git add -A && git commit -qm 'trusted decision policy' || exit 1
DECISION_POLICY="$(git rev-parse HEAD)"
git branch -f main "$DECISION_POLICY"
git checkout -q --detach "$BASE"
DECISION_PARENT=specs/changes/004-decision.md
DELIVERY_ID=005-delivery
mkdir -p specs/changes src
cat > "$DECISION_PARENT" <<'RECORD'
# Change: Decision
**Tier**: T3

## Bounds
- Delivery paths: ["src/**"]

## Stays owner
- Keep the public contract.

## Escalate if
- The contract needs to change.

## Tasks
- [ ] T004 Implement the approved behavior.

## State
**Step**: specified
**Feature status**: pending
RECORD
git add "$DECISION_PARENT" && git commit -qm 'admitted trusted target decision' || exit 1
DECISION_TARGET="$(git rev-parse HEAD)"
git branch -f integration "$DECISION_TARGET"
DECISION_BLOB="$(git rev-parse "$DECISION_TARGET:$DECISION_PARENT")"
printf '# Change: Delivery\n**Tier**: T1\n**Implements**: %s#Tasks T004\n\n## State\n**Step**: review\n' \
    "$DECISION_PARENT" > "specs/changes/$DELIVERY_ID.md"
sed -e '/^- \[ \] T004 /d' -e 's/Feature status\*\*: pending/Feature status**: complete/' \
    "$DECISION_PARENT" > decision.tmp && mv decision.tmp "$DECISION_PARENT"
printf 'delivery\n' > src/delivery.txt
git add -A && git commit -qm 'deliver decision task' || exit 1
DELIVERY_HEAD="$(git rev-parse HEAD)"
fx_check_run "$DECISION_TARGET" stale 321 200 Delivery COMPLETED SUCCESS
for head_approval in exact stale; do
    for head_check in exact absent; do
        bindings "$DELIVERY_HEAD" "$DELIVERY_ID" integration
        if [ "$head_approval" = stale ]; then
            jq --arg old "$DECISION_TARGET" '.[0].commit.oid=$old' "$GH_STUB_DIR/reviews/7.json" > "$FIX/review"
            mv "$FIX/review" "$GH_STUB_DIR/reviews/7.json"
        fi
        if [ "$head_check" = exact ]; then
            fx_check_run "$DELIVERY_HEAD" delivery 321 201 Delivery COMPLETED SUCCESS
        else rm -f "$GH_STUB_DIR/check-suites/$DELIVERY_HEAD.json"; fi
        : > "$GH_STUB_DIR/requests"
        launch
        online_expected=1
        if [ "$head_approval:$head_check" = exact:exact ]; then online_expected=0; fi
        assert_eq "$online_expected" "$STATUS" "$head_approval publisher, $head_check App: $OUTPUT"
        assert_eq true "$(jq --arg head "$DELIVERY_HEAD" --arg target "$DECISION_TARGET" --arg blob "$DECISION_BLOB" \
            --arg parent "$DECISION_PARENT" '.native | .tier=="T2" and .authority=="host" and
            .decision_delivery=={status:"verified",reason:null,parent:$parent,task:"T004",head:$head,target:$target,parent_blob:$blob}' \
            "$FIX/stdout")" "proof and path-policy lift still apply"
        assert_not_contains "$(cat "$GH_STUB_DIR/requests")" "$DECISION_PARENT" 'no parent host lookup'
        assert_eq 1 "$(grep -c 'query PrdkitReviews' "$GH_STUB_DIR/requests")" 'only the delivery PR reviews are requested'
    done
done
bindings "$DELIVERY_HEAD" "$DELIVERY_ID" integration
fx_check_run "$DELIVERY_HEAD" delivery 321 201 Delivery COMPLETED SUCCESS
fx_owner_review 7 CHANGES_REQUESTED "$DELIVERY_HEAD"
launch
assert_eq 1 "$STATUS" 'owner objection blocks a verified delivery'
assert_eq verified "$(jq -r '.native.decision_delivery.status' "$FIX/stdout")"
assert_eq 1 "$(jq '.native.blocking | length' "$FIX/stdout")"

git update-ref refs/remotes/origin/main "$DECISION_POLICY"
git update-ref refs/remotes/origin/integration "$DECISION_TARGET"
git symbolic-ref refs/remotes/origin/HEAD refs/remotes/origin/main
run bash .prdkit/scripts/bash/check-review.sh --json --base origin/integration "$DELIVERY_ID"
assert_eq 3 "$STATUS" "$OUTPUT"
assert_eq '["preview","verified"]' "$(jq -c '[.result,.decision_delivery.status]' <<< "$OUTPUT")"

mkdir -p .prdkit/history/log
printf '%s\n' "- 2026-01-02 $DELIVERY_ID: Deliver decision task" > ".prdkit/history/log/$DELIVERY_ID.md"
git rm -q "specs/changes/$DELIVERY_ID.md" && git add -A && git commit -qm 'close delivery carrier' || exit 1
DELIVERY_CLOSED="$(git rev-parse HEAD)"
bindings "$DELIVERY_CLOSED" "$DELIVERY_ID" integration
fx_check_run "$DELIVERY_CLOSED" closing 321 202 Delivery COMPLETED SUCCESS
launch
assert_eq 0 "$STATUS" "closed carrier: $OUTPUT"
assert_eq verified "$(jq -r '.native.decision_delivery.status' "$FIX/stdout")"

git checkout -q --detach "$DECISION_TARGET"
git show "$DELIVERY_HEAD:$DECISION_PARENT" > "$DECISION_PARENT"
git add "$DECISION_PARENT" && git commit -qm 'another delivery takes the final task' || exit 1
git branch -f integration HEAD
bindings "$DELIVERY_HEAD" "$DELIVERY_ID" integration
launch
assert_eq 1 "$STATUS" 'the same head must recheck after another delivery changes the target'
assert_eq parent-baseline "$(jq -r '.native.decision_delivery.reason' "$FIX/stdout")"
git branch -f integration "$DECISION_TARGET"

# A targeted P policy may omit the parent, but a different inherited copy
# contributes a separate trusted floor.
for policy_parent in identical different; do
    git branch -f main "$DECISION_POLICY"
    {
        git show "$DECISION_TARGET:$DECISION_PARENT"
        if [ "$policy_parent" = different ]; then printf '\nDifferent decision on the policy branch.\n'; fi
    } | trusted_edit refs/heads/main "$DECISION_PARENT" || exit 1
    bindings "$DELIVERY_HEAD" "$DELIVERY_ID" integration
    launch
    if [ "$policy_parent" = identical ]; then
        assert_eq 0 "$STATUS" "$OUTPUT"
        assert_eq verified "$(jq -r '.native.decision_delivery.status' "$FIX/stdout")"
    else
        assert_eq 1 "$STATUS" "$OUTPUT"
        assert_eq parent-baseline "$(jq -r '.native.decision_delivery.reason' "$FIX/stdout")"
    fi
done
git checkout -q --detach "$DECISION_POLICY"
git rm -q .prdkit/scripts/bash/record_signals.py && git commit -qm 'older trusted closure' || exit 1
git branch -f main HEAD
bindings "$DELIVERY_HEAD" "$DELIVERY_ID" integration
launch
assert_eq 1 "$STATUS" 'the helper in H cannot stand in for a missing trusted helper'
assert_eq proof-unavailable "$(jq -r '.native.decision_delivery.reason' "$FIX/stdout")"
git branch -f main "$DECISION_POLICY"

git checkout -q --detach "$DELIVERY_HEAD"
sed -e 's/\*\*Tier\*\*: T1/**Tier**: T3/' "specs/changes/$DELIVERY_ID.md" > decision.tmp
mv decision.tmp "specs/changes/$DELIVERY_ID.md"
printf 'A reviewed decision deviation.\n' >> "$DECISION_PARENT"
git add -A && git commit -qm 'declare deviation at T3' || exit 1
DEVIATION="$(git rev-parse HEAD)"
bindings "$DEVIATION" "$DELIVERY_ID" integration
fx_check_run "$DEVIATION" deviation 321 203 Delivery COMPLETED SUCCESS
fx_owner_review 7 APPROVED "$DELIVERY_HEAD"
launch
assert_eq 1 "$STATUS" 'T3 deviation needs the current head owner approval'
assert_eq null "$(jq -r '.native.decision_delivery' "$FIX/stdout")"
fx_owner_review 7 APPROVED "$DEVIATION"
launch
assert_eq 0 "$STATUS" "fresh owner approval: $OUTPUT"
git branch -f main "$BASE"
git branch -f integration "$BASE"
git symbolic-ref --delete refs/remotes/origin/HEAD
git update-ref -d refs/remotes/origin/main
git update-ref -d refs/remotes/origin/integration
git checkout -q --detach "$HEAD_SHA"
bindings "$HEAD_SHA"

it 'review events re-evaluate live approvals without a push or a top-level PR number'
git checkout -q --detach "$HEAD_SHA"
sed 's/T0/T1/' specs/changes/001-carrier.md > record.new; mv record.new specs/changes/001-carrier.md
git commit -qam 'opt in to independent review'; reviewed_head="$(git rev-parse HEAD)"
bindings "$reviewed_head"
for action in submitted dismissed; do
    jq --arg a "$action" 'del(.number) | .action=$a | .review={state:"approved"}' "$FIX/event" > "$FIX/review-event"
    mv "$FIX/review-event" "$FIX/event"
    if [ "$action" = dismissed ]; then
        jq '.[0].state="DISMISSED"' "$GH_STUB_DIR/reviews/7.json" > "$FIX/reviews"
        mv "$FIX/reviews" "$GH_STUB_DIR/reviews/7.json"
    fi
    launch GITHUB_EVENT_NAME=pull_request_review
    if [ "$action" = submitted ]; then assert_eq 0 "$STATUS" 'live eligible approval passes'
    else assert_eq 1 "$STATUS" 'dismissal on the same head fails'; fi
    assert_eq complete "$(jq -r .launcher "$FIX/stdout")" 'real gate ran for the review event'
    assert_eq "$reviewed_head" "$(jq -r .native.pr_head "$FIX/stdout")"
done
launch
assert_eq refused "$(jq -r .launcher "$FIX/stdout")" 'review action cannot masquerade as a PR action'
git checkout -q --detach "$HEAD_SHA"

bind_fork_draft() {
    jq '.head.repo |= (.id=77|.full_name="fork/contribution"|.clone_url="https://untrusted.invalid/source") | .draft=true' \
        "$GH_STUB_DIR/pulls/7.json" > "$FIX/pr"
    mv "$FIX/pr" "$GH_STUB_DIR/pulls/7.json"
    jq --slurpfile p "$GH_STUB_DIR/pulls/7.json" --arg action "$1" \
        '.pull_request=$p[0]|.action=$action' "$FIX/event" > "$FIX/new-event"
    mv "$FIX/new-event" "$FIX/event"
}
it 'forks and drafts use the base repository numeric PR ref, never candidate clone URLs'
bindings "$HEAD_SHA"
bind_fork_draft converted_to_draft
launch; assert_eq 0 "$STATUS" "$OUTPUT"
bindings "$HEAD_SHA"

it 'pre-shell constructor removes shell injection; launcher drops inherited Git/config/proxy state'
printf 'touch %q\n' "$FIX/sentinel" > "$FIX/startup"
env BASH_ENV="$FIX/startup" "$REAL_BASH" -c ':'
assert_file "$FIX/sentinel" 'startup poison is armed without the clean constructor'
rm "$FIX/sentinel"
mkdir -p "$FIX/hooks" "$FIX/hook-control"
printf '#!/bin/sh\nprintf "%%s\\n" "$1" >> %q\n' "$FIX/hook-sentinel" > "$FIX/hooks/reference-transaction"
chmod +x "$FIX/hooks/reference-transaction"
printf '[core]\n hooksPath = %s\n' "$FIX/hooks" > "$FIX/gitconfig"
"$REAL_GIT" -C "$FIX/hook-control" init -q
env GIT_CONFIG_GLOBAL="$FIX/gitconfig" "$REAL_GIT" -C "$FIX/hook-control" fetch -q --no-tags \
    "$PROJ" '+refs/pull/7/head:refs/prdkit/control'
assert_file "$FIX/hook-sentinel" 'global configuration arms a hook on the actual fetch/ref-update operation'
rm "$FIX/hook-sentinel"
env GIT_CONFIG_COUNT=1 GIT_CONFIG_KEY_0=core.hooksPath GIT_CONFIG_VALUE_0="$FIX/hooks" \
    "$REAL_GIT" -C "$FIX/hook-control" update-ref refs/prdkit/second "$HEAD_SHA"
assert_file "$FIX/hook-sentinel" 'injected configuration also arms the ref-update hook'
rm "$FIX/hook-sentinel"
export BASH_ENV="$FIX/startup"
launch GIT_CONFIG_GLOBAL="$FIX/gitconfig" GIT_CONFIG_COUNT=1 GIT_CONFIG_KEY_0=core.hooksPath \
    GIT_CONFIG_VALUE_0="$FIX/hooks" GIT_OBJECT_DIRECTORY="$FIX/missing" GIT_ALTERNATE_OBJECT_DIRECTORIES="$PROJ/.git/objects" \
    GIT_DIR="$PROJ/.git" GIT_WORK_TREE="$PROJ" GIT_REPLACE_REF_BASE=refs/spoof/ HTTPS_PROXY=http://127.0.0.1:1
unset BASH_ENV
assert_eq 0 "$STATUS" "$OUTPUT"
assert_eq absent "$([ -e "$FIX/sentinel" ] && echo present || echo absent)"
assert_eq absent "$([ -e "$FIX/hook-sentinel" ] && echo present || echo absent)"

it 'a pinned slash-named policy approves a separate authenticated target'
git checkout -q --detach "$BASE"
printf 'integration work\n' > target.txt; git add target.txt; git commit -qm 'target only'
TARGET="$(git rev-parse HEAD)"
git branch -f integration "$TARGET"
git checkout -q --detach "$BASE"
# Test-only trusted P bytes record both early parser and native-gate sourcing. H/T retain the
# unmodified real helper, so neither can manufacture this marker or the native decision.
printf '\nprintf "loaded\\n" >> %q\n' "$FIX/p-navigation" >> .prdkit/scripts/bash/spec-navigation-lib.sh
cat > .prdkit/memory/review-checks.json <<'JSON'
{"version":2,"checks":{"Recipe guide":"app:15368"},"paths":{"docs/**":["Recipe guide"]}}
JSON
git add -A; git commit -qm 'trusted policy with navigation witness and version 2 check map'
git branch policy/review HEAD
POLICY="$(git rev-parse HEAD)"
fx_check_run "$HEAD_SHA" recipe-guide 15368 190 'Recipe guide' COMPLETED FAILURE
fx_check_run "$HEAD_SHA" recipe-guide 15368 191 'Recipe guide' COMPLETED SUCCESS
check_fixture="$GH_STUB_DIR/check-suites/$HEAD_SHA.json"
jq '."recipe-guide".workflowRun.resourcePath="/owner/repo/actions/runs/12345"' \
    "$check_fixture" > "$check_fixture.next" && mv "$check_fixture.next" "$check_fixture"
cat > "$GH_STUB_DIR/routes/actions_runs_12345_jobs_filter_all_per_page_100.json" <<'JSON'
[{"total_count":2,"jobs":[
  {"id":601,"run_id":12345,"run_attempt":1,"check_run_url":"https://api.github.com/repos/owner/repo/check-runs/190"},
  {"id":602,"run_id":12345,"run_attempt":2,"check_run_url":"https://api.github.com/repos/owner/repo/check-runs/191"}
]}]
JSON
git checkout -q feat/carrier
bindings "$HEAD_SHA" feat/carrier integration policy/review
rm -f "$FIX/guard-startup.diag"
POLICY_REF=policy/review launch
assert_eq 0 "$STATUS" "$OUTPUT $(cat "$FIX/guard-startup.diag" 2>/dev/null)"
assert_eq "$TARGET" "$(printf '%s' "$OUTPUT" | jq -r .native.diagnostics.base_at)"
assert_eq "$POLICY" "$(printf '%s' "$OUTPUT" | jq -r .native.policy_at)"
assert_eq "$POLICY" "$(printf '%s' "$OUTPUT" | jq -r .native.diagnostics.policy_at)"
assert_eq refs/remotes/origin/policy/review "$(jq -r .native.diagnostics.policy_ref "$FIX/stdout")"
assert_eq $'loaded\nloaded' "$(cat "$FIX/p-navigation")" 'both parser and native gate source navigation only from P'

it 'the rendered required workflow runs its pinned launcher on a fork draft with separate v2 policy and target'
bind_fork_draft opened
run python3 -ISB "$PK_ROOT/tests/pr-review-workflow-cases.py" "$PK_ROOT" "$FIX" pr "$HEAD_SHA" "$TARGET" "$POLICY"
assert_eq 0 "$STATUS" "$OUTPUT"

it 'malformed policy reports its source lines when checking an additional target'
git checkout -q --detach "$BASE"
printf '## Configuration\n' >> .prdkit/memory/config.md
git commit -qam 'duplicate policy heading'; git branch -f main HEAD
git checkout -q feat/carrier
bindings "$HEAD_SHA" feat/carrier integration
launch; assert_eq 1 "$STATUS"
assert_eq 'invalid-policy' "$(jq -r .error.code "$FIX/stdout")"
assert_contains "$(cat "$FIX/stderr")" 'Duplicate Configuration headings at config.md lines 2 and 8'
assert_eq null "$(jq -c .native "$FIX/stdout")"
git branch -f main "$BASE"
bindings "$HEAD_SHA"

it 'candidate gate, library and workflow spoof bytes are never executed'
mkdir -p .github/workflows
printf '#!/bin/bash\ntouch %q\nexit 0\n' "$FIX/sentinel" > .prdkit/scripts/bash/check-review.sh
printf 'touch %q\n' "$FIX/sentinel" > .prdkit/scripts/bash/common.sh
printf 'touch %q\n' "$FIX/sentinel" > .prdkit/scripts/bash/spec-navigation-lib.sh
"$REAL_BASH" --noprofile --norc -c 'source "$1"' _ .prdkit/scripts/bash/spec-navigation-lib.sh
assert_file "$FIX/sentinel" 'candidate navigation spoof is armed'
rm "$FIX/sentinel"
printf 'spoof\n' > .github/workflows/spoof.yml
git add -A; git commit -qm 'candidate spoof'
SPOOF="$(git rev-parse HEAD)"
bindings "$SPOOF"; launch
assert_eq 1 "$STATUS"
assert_eq complete "$(printf '%s' "$OUTPUT" | jq -r .launcher)"
assert_contains "$OUTPUT" 'T0 is docs only'
assert_eq absent "$([ -e "$FIX/sentinel" ] && echo present || echo absent)"
git checkout -q --detach "$HEAD_SHA"

it 'closed unnumbered carrier is recovered by the native gate, including its log'
git rm -q specs/changes/001-carrier.md
mkdir -p .prdkit/history/log
printf -- '- 2026-01-01 001-carrier: closed\n' > .prdkit/history/log/001-carrier.md
git add -A; git commit -qm close
CLOSED="$(git rev-parse HEAD)"
bindings "$CLOSED"; launch
assert_eq 0 "$STATUS" "$OUTPUT"
assert_eq 001-carrier "$(printf '%s' "$OUTPUT" | jq -r .native.change)"
git checkout -q --detach "$HEAD_SHA"
git rm -q specs/changes/001-carrier.md
git commit -qm 'close without log'
bindings "$(git rev-parse HEAD)"; launch
assert_eq 1 "$STATUS"
assert_contains "$OUTPUT" 'has no'

it 'trusted launcher verifies a carried close in a docs-only PR without spec-root'
git checkout -q --detach "$BASE" || exit 1
mkdir -p specs/changes
printf '# Older\n**Tier**: T0\n\n## State\n**Step**: verification\n' > specs/changes/019-older.md
git add specs/changes && git commit -qm 'Merge an older record open' && git branch -f main HEAD || exit 1
mkdir -p docs
printf 'guide\n' > docs/guide.md
git show "$HEAD_SHA:specs/changes/001-carrier.md" > specs/changes/001-carrier.md
git add docs specs && git commit -qm 'Document the next change' || exit 1
git rm -q specs/changes/019-older.md && mkdir -p .prdkit/history/log || exit 1
printf -- '- 2026-01-01 019-older: closed in the next PR\n' > .prdkit/history/log/019-older.md
git add .prdkit/history/log && git commit -qm close --trailer 'Prdkit-Close-Carrier: 001-carrier 019-older' || exit 1
bindings "$(git rev-parse HEAD)" 001-carrier; launch
assert_eq 0 "$STATUS" "$OUTPUT"
assert_eq 001-carrier "$(jq -r .native.change "$FIX/stdout")"
git rm -q .prdkit/history/log/019-older.md && git commit --amend --no-edit -q || exit 1
bindings "$(git rev-parse HEAD)" 001-carrier; launch
assert_eq 1 "$STATUS" 'native verification must refuse a carried deletion without its log'
assert_contains "$OUTPUT" 'must hold exactly the deletion'
git branch -f main "$BASE" || exit 1

it 'trusted launcher refuses an unbound ancillary deletion in an otherwise approved T1 PR'
git checkout -q --detach "$BASE" || exit 1
mkdir -p specs/changes
printf '# Older\n**Tier**: T1\n\n## State\n**Step**: verification\n' > specs/changes/019-older.md
git add specs/changes && git commit -qm 'Merge an older record open' && git branch -f main HEAD || exit 1
printf '# Next\n**Tier**: T1\n\n## State\n**Step**: review\n' > specs/changes/001-carrier.md
printf 'Implement the next change.\n' > implementation.txt
git add implementation.txt specs/changes && git commit -qm 'Implement the next change' || exit 1
bindings "$(git rev-parse HEAD)" 001-carrier; launch
assert_eq 0 "$STATUS" "$OUTPUT"
assert_eq T1 "$(jq -r .native.tier "$FIX/stdout")"
git rm -q specs/changes/019-older.md && mkdir -p .prdkit/history/log || exit 1
printf -- '- 2026-01-01 019-older: closed in the next PR\n' > .prdkit/history/log/019-older.md
git add .prdkit/history/log && git commit -qm 'Delete another record without binding the close' || exit 1
bindings "$(git rev-parse HEAD)" 001-carrier; launch
assert_eq 1 "$STATUS" "an unrelated log row alone cannot prove this close"
assert_eq complete "$(jq -r .launcher "$FIX/stdout")" "the trusted native checker ran"
assert_eq T1 "$(jq -r .native.tier "$FIX/stdout")"
assert_contains "$OUTPUT" 'deleted specs/changes/019-older.md without a carrier binding or a verified distributed close'
git branch -f main "$BASE" || exit 1

it 'numbered branch selects its exact carrier, not a prefix-stripped ID'
bindings "$HEAD_SHA" 001-carrier; launch
assert_eq 0 "$STATUS" "$OUTPUT"
bindings "$HEAD_SHA" 001-carrier-closeout; launch
assert_eq 0 "$STATUS" "$OUTPUT $(cat "$FIX/stderr")"
assert_eq 001-carrier "$(printf '%s' "$OUTPUT" | jq -r .native.change)" \
    'a numbered branch without its own record gates the record the PR introduces'
bindings "$HEAD_SHA" feat/001-carrier; launch
assert_eq 0 "$STATUS" "$OUTPUT"
assert_eq 001-carrier "$(printf '%s' "$OUTPUT" | jq -r .native.change)"

it 'an implementing PR on an ordinary branch selects the existing specified record'
git checkout -q --detach "$BASE"
mkdir -p specs/changes
printf '# Delivery\n**Tier**: T1\n## Tasks\n- [ ] Deliver change\n## State\n**Step**: specified\n' \
    > specs/changes/002-delivery.md
git add -A; git commit -qm 'specification lands with its record open'
git branch -f main HEAD
printf '# Delivery\n**Tier**: T1\n## Tasks\n## State\n**Step**: specified\n' > specs/changes/002-delivery.md
printf 'exit 0\n' > deliver.sh
git add -A; git commit -qm 'deliver the specified task'
bindings "$(git rev-parse HEAD)" impl-x; launch
assert_eq 0 "$STATUS" "$OUTPUT"
assert_eq 002-delivery "$(jq -r .native.change "$FIX/stdout")" 'selected record reaches the native gate'
git branch -f main "$BASE"

it 'event/head/repository/base binding mismatches refuse, never fall back offline'
bindings "$HEAD_SHA"
for mutation in '.repository.id=43' '.pull_request.head.sha="aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa"' \
    '.pull_request.base.ref="other"' '.pull_request.head.ref="feature\u0000"' '.action="closed"' '.number=0'; do
    cp "$FIX/event" "$FIX/event.save"
    jq "$mutation" "$FIX/event.save" > "$FIX/event"
    launch; assert_eq 1 "$STATUS"
    assert_eq refused "$(printf '%s' "$OUTPUT" | jq -r .launcher)"
    mv "$FIX/event.save" "$FIX/event"
done
printf '{"id":43,"full_name":"owner/repo","default_branch":"main"}\n' > "$GH_STUB_DIR/routes/repos_owner_repo.json"
launch; assert_eq 1 "$STATUS"
assert_eq binding "$(jq -r .error.stage "$FIX/stdout")"
assert_eq repository "$(jq -r .error.code "$FIX/stdout")"
assert_eq null "$(jq .native_exit "$FIX/stdout")"

it 'a different live default branch cannot select policy'
bindings "$HEAD_SHA" feat/carrier main policy/review
launch; assert_eq 1 "$STATUS"
assert_eq binding "$(jq -r .error.stage "$FIX/stdout")"
assert_eq policy-ref-mismatch "$(jq -r .error.code "$FIX/stdout")"
assert_eq null "$(jq .native_exit "$FIX/stdout")"

it 'a distinct fetched policy tip must match its API binding'
bindings "$HEAD_SHA" feat/carrier integration
jq --arg tip "$TARGET" '.object.sha=$tip' "$GH_STUB_DIR/routes/git_ref_heads_main.json" > "$FIX/route"
mv "$FIX/route" "$GH_STUB_DIR/routes/git_ref_heads_main.json"
launch; assert_eq 1 "$STATUS"
assert_eq binding "$(jq -r .error.stage "$FIX/stdout")"
assert_eq policy-commit-mismatch "$(jq -r .error.code "$FIX/stdout")"
assert_eq null "$(jq .native_exit "$FIX/stdout")"
bindings "$HEAD_SHA"

it 'unapproved target and failed acquisition refuse before native evaluation'
git branch other "$BASE"
bindings "$HEAD_SHA" feat/carrier other
launch; assert_eq 1 "$STATUS"
assert_eq unapproved-target "$(jq -r .error.code "$FIX/stdout")"
assert_eq null "$(jq .native_exit "$FIX/stdout")"
bindings "$HEAD_SHA"
touch "$FIX/fetch-fail"; launch; rm "$FIX/fetch-fail"
assert_eq acquisition "$(printf '%s' "$OUTPUT" | jq -r .error.code)"

it 'PR and review events preserve the command failure diagnostic for scratch Git setup'
# Expected exit, error and stderr from origin/main with core.hooksPath config exiting 78.
touch "$FIX/git-config-fail"
for event_name in pull_request pull_request_review; do
    bindings "$HEAD_SHA"
    if [ "$event_name" = pull_request_review ]; then
        jq '.action="submitted"' "$FIX/event" > "$FIX/new-event" &&
            mv "$FIX/new-event" "$FIX/event" || exit 1
    fi
    launch "GITHUB_EVENT_NAME=$event_name"
    assert_eq 1 "$STATUS" "$event_name exit"
    assert_eq '{"stage":"fetch","code":"command-failed"}' "$(jq -c .error "$FIX/stdout")" "$event_name JSON error"
    assert_eq 'check-pr-review: fetch/command-failed' "$(cat "$FIX/stderr")" "$event_name stderr"
done
rm "$FIX/git-config-fail"
bindings "$HEAD_SHA"

it 'partial native pagination is unavailable, not an empty successful host response'
printf '{"incomplete":' > "$GH_STUB_DIR/routes/graphql_PrdkitReviews-7.json"
launch
assert_eq 1 "$STATUS"
assert_eq unavailable "$(printf '%s' "$OUTPUT" | jq -r .native.authority)"
assert_eq complete "$(printf '%s' "$OUTPUT" | jq -r .launcher)"
rm "$GH_STUB_DIR/routes/graphql_PrdkitReviews-7.json"

it 'unsafe and missing review/navigation closure entries refuse; both regular modes are accepted'
for helper in github-reviews-lib.sh spec-navigation-lib.sh; do
for mode in missing symlink gitlink regular; do
    git checkout -q --detach "$BASE"
    case "$mode" in
        missing) git rm -q ".prdkit/scripts/bash/$helper" ;;
        symlink) rm ".prdkit/scripts/bash/$helper"; ln -s common.sh ".prdkit/scripts/bash/$helper"; git add -A ;;
        gitlink)
            git rm -q ".prdkit/scripts/bash/$helper"
            git update-index --add --cacheinfo "160000,$BASE,.prdkit/scripts/bash/$helper" ;;
        regular) chmod -x ".prdkit/scripts/bash/$helper"; git add -A ;;
    esac
    git commit -qm "$mode $helper closure"
    git branch -f main HEAD
    bindings "$HEAD_SHA"; launch
    if [ "$mode" = regular ]; then assert_eq 0 "$STATUS" "$helper mode100644 real-native control: $OUTPUT"
    else
        assert_eq 1 "$STATUS" "$mode $helper refuses"
        assert_eq refused "$(jq -r .launcher "$FIX/stdout")"
        assert_eq extract "$(jq -r .error.stage "$FIX/stdout")"
        assert_eq closure "$(printf '%s' "$OUTPUT" | jq -r .error.code)"
        assert_eq null "$(jq .native_exit "$FIX/stdout")" 'unsafe closure refuses before native execution'
    fi
done
done
git branch -f main "$BASE"

it 'a new checker refuses when its shared path-check reader is missing from policy'
if [ -f .prdkit/scripts/bash/review_check_map.py ]; then
    git checkout -q --detach "$BASE"
    git rm -q .prdkit/scripts/bash/review_check_map.py
    git commit -qm 'missing shared path-check reader'
    git branch -f main HEAD
    bindings "$HEAD_SHA"; launch
    assert_eq 1 "$STATUS" "$OUTPUT"
    assert_contains "$OUTPUT" 'Incomplete GitHub adapter'
    git branch -f main "$BASE"
fi

it 'trusted closures without a policy router or evaluator require the key to be absent'
git checkout -q --detach "$BASE"
helper=.prdkit/scripts/bash/review-policy-lib.sh
checker=.prdkit/scripts/bash/check-review.sh
# Hide the router from the launcher while keeping the real native checker runnable.
sed -n '/^review_path_config() (/,/^)$/p' "$helper" > "$FIX/native-router"
sed '/^source .*review-policy-lib\.sh"/r '"$FIX/native-router" "$checker" > "$FIX/legacy-checker"
cp "$FIX/legacy-checker" "$checker"
sed '/^review_path_config() (/,/^)$/d' "$helper" > "$FIX/legacy-policy-lib"
cp "$FIX/legacy-policy-lib" "$helper"
git rm -q .prdkit/scripts/bash/review_path_policy.py
git add "$helper" "$checker" && git commit -qm 'trusted closure lacks a launcher-visible path router' || exit 1
git branch -f main HEAD
bindings "$HEAD_SHA"; launch
assert_eq 0 "$STATUS" "$OUTPUT"
assert_eq complete "$(jq -r .launcher "$FIX/stdout")"
printf '%s\n' '- review-path-policy: {"paths":[{"glob":"**","min_tier":"T0"}]}' >> .prdkit/memory/config.md
git commit -qam 'opt in before upgrading the trusted closure' || exit 1
git branch -f main HEAD
bindings "$HEAD_SHA"; launch
assert_eq 1 "$STATUS" "$OUTPUT"
assert_eq '[null,"extract","closure"]' "$(jq -c '[.native_exit,.error.stage,.error.code]' "$FIX/stdout")"
git branch -f main "$BASE"

it 'trusted opt-in requires the extracted evaluator and a bound successful lens result'
git checkout -q --detach "$BASE"
printf '%s\n' '- review-lenses: code=bot:1001' \
    '- review-path-policy: {"paths":[{"glob":"**","min_tier":"T0"},{"glob":"docs/**","require":["code"]}]}' \
    >> .prdkit/memory/config.md
git add .prdkit/memory/config.md && git commit -qm 'trusted path policy' || exit 1
PATH_POLICY_BASE="$(git rev-parse HEAD)"
git branch -f main "$PATH_POLICY_BASE"
bindings "$HEAD_SHA"; launch
assert_eq 0 "$STATUS" "$OUTPUT"
assert_eq '["complete","host","T0","satisfied","exact-head"]' "$(jq -c \
    '[.launcher,.native.authority,.native.tier,.native.review_path_policy.required_lenses[0]| if type=="object" then .state,.approval.kind else . end]' \
    "$FIX/stdout")"
PATH_NATIVE="$(jq -c .native "$FIX/stdout")"
printf '[]\n' > "$GH_STUB_DIR/reviews/7.json"; launch
assert_eq 1 "$STATUS"; assert_eq missing "$(jq -r '.native.review_path_policy.required_lenses[0].state' "$FIX/stdout")"
for mutation in missing-helper symlink-helper missing-result missing-lens wrong-reason wrong-sha wrong-review inconsistent-tier; do
    git checkout -q --detach "$PATH_POLICY_BASE"
    helper=.prdkit/scripts/bash/review_path_policy.py
    case "$mutation" in
        missing-helper) git rm -q "$helper" ;;
        symlink-helper) rm "$helper"; ln -s review_check_map.py "$helper" ;;
        *)
            case "$mutation" in
                missing-result) filter='del(.review_path_policy)' ;;
                missing-lens) filter='.review_path_policy.required_lenses[0] |= (.state="missing" | .approval=null)' ;;
                wrong-reason) filter='.review_path_policy.required_lenses[0].reasons[0].kind="unknown"' ;;
                wrong-sha) filter='.review_path_policy.required_lenses[0].approval.given_on="aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa"' ;;
                wrong-review) filter='.review_path_policy.required_lenses[0].approval.review="42"' ;;
                inconsistent-tier) filter='.review_path_policy.effective_tier="T1"' ;;
            esac
            # Keep frozen-policy binding otherwise consistent: the fixture prints the fetched tip.
            printf '#!/bin/bash\nnative=%q\n' "$(jq -c "$filter" <<< "$PATH_NATIVE")" > "$FIX/path-native"
            cat >> "$FIX/path-native" <<'EOF'
while [ "$#" -gt 0 ] && [ "$1" != --repo ]; do shift; done
at="$(git -C "$2" rev-parse origin/HEAD)"
jq -c --arg at "$at" '.policy_at=$at | .diagnostics.policy_at=$at | .diagnostics.base_at=$at' <<< "$native"
EOF
            cp "$FIX/path-native" .prdkit/scripts/bash/check-review.sh ;;
    esac
    git add -A && git commit -qm "$mutation" || exit 1
    git branch -f main HEAD
    bindings "$HEAD_SHA"; launch
    assert_eq 1 "$STATUS" "$mutation"
    assert_eq refused "$(jq -r .launcher "$FIX/stdout")"
    case "$mutation" in
        *-helper) assert_eq '[null,"extract","closure"]' "$(jq -c '[.native_exit,.error.stage,.error.code]' "$FIX/stdout")" ;;
        *) assert_eq '[0,"native","inconsistent-result"]' "$(jq -c '[.native_exit,.error.stage,.error.code]' "$FIX/stdout")" ;;
    esac
done
git branch -f main "$BASE"

it 'only the manifest at trusted P selects the host'
git checkout -q --detach "$BASE"
sed 's/^host: github$/host: none/' .prdkit/.manifest > "$FIX/manifest"
cp "$FIX/manifest" .prdkit/.manifest
git add .prdkit/.manifest; git commit -qm 'local mode in policy'
git branch -f main HEAD
bindings "$HEAD_SHA"; launch
assert_eq 1 "$STATUS"
assert_eq invalid-policy "$(jq -r .error.code "$FIX/stdout")"
assert_contains "$(cat "$FIX/stderr")" 'Trusted Product-Kit policy selects host: none'
assert_eq null "$(jq -r .native_exit "$FIX/stdout")"
git branch -f main "$BASE"

git checkout -q --detach "$HEAD_SHA"
cp "$FIX/manifest" .prdkit/.manifest
git add .prdkit/.manifest; git commit -qm 'candidate requests local mode'
bindings "$(git rev-parse HEAD)"; launch
assert_eq 1 "$STATUS" 'candidate changed metadata forbidden at T0'
assert_eq host "$(jq -r .native.authority "$FIX/stdout")"

it 'the real native gate preserves unknown fields; malformed/inconsistent output cannot pass'
git checkout -q --detach "$BASE"
sed 's/printf '\''}\\n'\''/printf '\'' , "extension": {"keep":[null,17,true]}}\\n'\''/' \
    .prdkit/scripts/bash/check-review.sh > "$FIX/gate"
cp "$FIX/gate" .prdkit/scripts/bash/check-review.sh
git add -A; git commit -qm 'future native diagnostic field'
git branch -f main HEAD
bindings "$HEAD_SHA"; launch
assert_eq 0 "$STATUS" "$OUTPUT"
assert_eq '[null,17,true]' "$(printf '%s' "$OUTPUT" | jq -c .native.extension.keep)"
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
    "$REAL_BASH" "$FIX/launcher" --repository owner/repo --event "$FIX/event" --policy-ref main \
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
case "$(jq -r .native_exit "$FIX/stdout")" in
    143|137) _ok 'actual native cancellation exit preserved' ;;
    *) _no 'actual native cancellation exit lost' "$(cat "$FIX/stdout")" ;;
esac
assert_file "$FIX/native-descendant"
assert_terminated "$(cat "$FIX/native-descendant")" 'native cancellation terminates descendant'
assert_scratch_clean "$SCRATCH_BEFORE"
git branch -f main "$BASE"
bindings "$HEAD_SHA"

it 'fresh final host bindings refuse a default movement after a useful native result'
cp "$FIX/bin/gh" "$FIX/gh.original"
{
    printf '#!/bin/bash\n'
    printf 'if [ "${*: -1}" = repos/owner/repo ]; then\n'
    printf '  n=0; [ ! -e %q ] || n="$(cat %q)"; n=$((n+1)); echo "$n" > %q\n' \
        "$FIX/reads" "$FIX/reads" "$FIX/reads"
    printf '  if [ "$n" -gt 1 ]; then printf '\''{"id":42,"full_name":"owner/repo","default_branch":"other"}\\n'\''; exit; fi\nfi\n'
    printf 'exec %q "$@"\n' "$FIX/gh.original"
} > "$FIX/bin/gh"
launch
assert_eq 1 "$STATUS"
assert_eq refused "$(printf '%s' "$OUTPUT" | jq -r .launcher)"
assert_eq policy-ref-mismatch "$(jq -r .error.code "$FIX/stdout")"
assert_eq 0 "$(jq .native_exit "$FIX/stdout")"
assert_eq pass "$(printf '%s' "$OUTPUT" | jq -r .native.result)"
cp "$FIX/gh.original" "$FIX/bin/gh"

# Exercise complete-history selection directly from the exact production function. This avoids
# pretending fixture host registration is real and makes the graph matrix fast on native macOS.
it 'complete selector histories use real Git, NUL paths and the production function'
sed -n '/^select_carrier() {/,/^}/p' "$PK_ROOT/scripts/check-pr-review.sh" > "$FIX/selector"
sed -n '/^capture_file() {/,/^}/p' "$PK_ROOT/scripts/check-pr-review.sh" > "$FIX/capture-helper"
source "$FIX/capture-helper"
source "$FIX/selector"
ln -s "$PK_ROOT/scripts" "$FIX/trusted"
objects="$PROJ"; root="$FIX"
sha() { [[ "$1" =~ ^[0-9a-f]{40}$ ]]; }
head_branch=feat/carrier
select_at() {
    head="$1"; target="${2:-$BASE}"
    if OUTPUT="$(select_carrier "$FIX/trusted" 2>"$FIX/select.err")"; then STATUS=0; else STATUS=$?; fi
}
select_at "$HEAD_SHA"; assert_eq 001-carrier "$OUTPUT"
select_at "$CLOSED"; assert_eq 001-carrier "$OUTPUT"
select_at "$BASE"; assert_eq 1 "$STATUS" 'no assignment refuses'
git checkout -q --detach "$BASE"
mkdir -p specs/changes/nested
printf decoy > "specs/changes/008-not-carrier"$'\n'".md"
printf decoy > specs/changes/nested/009-also-not.md
git add -A; git commit -qm 'non-record paths'
select_at "$(git rev-parse HEAD)"; assert_eq 1 "$STATUS" 'NUL framing excludes newline/nested decoy IDs'
git checkout -q --detach "$HEAD_SHA"
printf '# Other\n' > specs/changes/002-other.md; git add -A; git commit -qm other
select_at "$(git rev-parse HEAD)"; assert_eq 1 "$STATUS" 'two surviving records refuse'
git rm -q specs/changes/002-other.md; git commit -qm delete
select_at "$(git rev-parse HEAD)"; assert_eq 1 "$STATUS" 'closed plus open remains ambiguous'
git checkout -q --detach "$HEAD_SHA"
git rm -q specs/changes/001-carrier.md; git commit -qm delete
mkdir -p specs/changes; printf '# Again\n' > specs/changes/001-carrier.md
git add -A; git commit -qm readd
select_at "$(git rev-parse HEAD)"; assert_eq 001-carrier "$OUTPUT" 'same ID deduplicates'
git checkout -q --detach "$BASE"
mkdir -p specs/changes; printf '# Old\n' > specs/changes/997-old.md
git add -A; git commit -qm old
OLD="$(git rev-parse HEAD)"
git rm -q specs/changes/997-old.md; git commit -qm delete
mkdir -p specs/changes; printf '# Old\n' > specs/changes/997-old.md
git add -A; git commit -qm readd
select_at "$(git rev-parse HEAD)" "$OLD"; assert_eq 1 "$STATUS" 'baseline re-add is not introduced'
git rm -q specs/changes/997-old.md
mkdir -p specs/changes
printf '# Own\n' > specs/changes/001-carrier.md; git add -A; git commit -qm sibling
select_at "$(git rev-parse HEAD)" "$OLD"; assert_eq 001-carrier "$OUTPUT" 'sibling closure is not the carrier'
git checkout -q --detach "$BASE"
mkdir -p specs/changes; printf '# Decoy\n' > specs/changes/998-decoy.md
git add -A; git commit -qm side
git rm -q specs/changes/998-decoy.md; git commit -qm delete
SIDE="$(git rev-parse HEAD)"
git checkout -q --detach "$HEAD_SHA"
git merge -q --no-ff --no-edit "$SIDE"
select_at "$(git rev-parse HEAD)"; assert_eq 1 "$STATUS" 'side-branch add/delete is included'
git checkout -q --detach "$BASE"
printf 'side\n' > side.txt; git add -A; git commit -qm side
SIDE="$(git rev-parse HEAD)"
git checkout -q --detach "$HEAD_SHA"
git merge -q --no-ff --no-commit "$SIDE" 2>/dev/null
printf '# Merge-created\n' > specs/changes/998-decoy.md
git add -A; git commit -qm merge
git rm -q specs/changes/998-decoy.md; git commit -qm delete
select_at "$(git rev-parse HEAD)"; assert_eq 1 "$STATUS" 'merge-created add/delete is included'
for disposition in closure rename; do
    git checkout -q --detach "$BASE"
    mkdir -p specs/changes; printf '# Imported\n' > specs/changes/995-import.md
    git add -A; git commit -qm imported
    FIRST="$(git rev-parse HEAD)"
    git checkout -q --detach "$HEAD_SHA"
    git merge -q --no-ff --no-edit "$FIRST"
    OWN="$(git rev-parse HEAD)"
    git checkout -q --detach "$FIRST"
    if [ "$disposition" = closure ]; then git rm -q specs/changes/995-import.md
    else git mv specs/changes/995-import.md specs/changes/994-renamed.md; fi
    git commit -qm "$disposition"
    SECOND="$(git rev-parse HEAD)"
    git checkout -q --detach "$OWN"
    git merge -q --no-ff --no-edit "$SECOND"
    select_at "$(git rev-parse HEAD)" "$SECOND"
    assert_eq 001-carrier "$OUTPUT" "repeated main imports across $disposition are not introduced"
done
select_at "$HEAD_SHA" aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa
assert_eq 1 "$STATUS" 'missing history refuses'
# Criss-cross merges with two best common ancestors, without depending on working tree merges.
A="$(git commit-tree "$(git rev-parse "$BASE^{tree}")" -p "$BASE" -m A)"
B="$(git commit-tree "$(git rev-parse "$BASE^{tree}")" -p "$BASE" -m B)"
AA="$(git commit-tree "$(git rev-parse "$BASE^{tree}")" -p "$A" -p "$B" -m AA)"
BB="$(git commit-tree "$(git rev-parse "$BASE^{tree}")" -p "$B" -p "$A" -m BB)"
select_at "$AA" "$BB"; assert_eq 1 "$STATUS" 'multiple merge bases refuse'

it 'selector precedence across pairs of introduced, modified, deleted and untouched records'
# Build the fork and head from abstract states. Score the same states without reading Git or
# the record text: one introduction wins; otherwise exactly one modification must be specified.
matrix_states=(untouched:specified {introduced,modified,deleted}:{specified,review})
for first in "${matrix_states[@]}"; do
for second in "${matrix_states[@]}"; do
    git checkout -q --detach "$BASE"
    mkdir -p specs/changes
    states=("$first" "$second")
    introduced=(); modified=(); specified=""
    for i in 0 1; do
        id="00$((i+1))-record"; state="${states[i]}"; step="${state#*:}"
        case "$state" in
            introduced:*) introduced+=("$id") ;;
            *)
                printf '# Record %s\n## State\n**Step**: %s\n' "$id" "$step" > "specs/changes/$id.md" ;;
        esac
        case "$state" in
            modified:*) modified+=("$id"); if [ "$step" = specified ]; then specified="$id"; fi ;;
        esac
    done
    git add -A; git commit -q --allow-empty -m 'matrix fork'
    fork="$(git rev-parse HEAD)"
    for i in 0 1; do
        id="00$((i+1))-record"; state="${states[i]}"; step="${state#*:}"
        case "$state" in
            introduced:*)
                mkdir -p specs/changes
                printf '# New record\n## State\n**Step**: %s\n' "$step" > "specs/changes/$id.md" ;;
            # Flip Step at H so the selector cannot treat candidate text as the trusted opt-in.
            modified:specified) printf '# Modified\n## State\n**Step**: review\n' > "specs/changes/$id.md" ;;
            modified:review) printf '# Modified\n## State\n**Step**: specified\n' > "specs/changes/$id.md" ;;
            deleted:*) git rm -q "specs/changes/$id.md" ;;
        esac
    done
    git add -A; git commit -q --allow-empty -m 'matrix head'
    expected=""
    if [ "${#introduced[@]}" -eq 1 ]; then expected="${introduced[0]}"
    elif [ "${#modified[@]}" -eq 1 ]; then expected="$specified"; fi
    select_at "$(git rev-parse HEAD)" "$fork"
    if [ -n "$expected" ]; then
        assert_eq "0:$expected" "$STATUS:$OUTPUT" "$first + $second"
    else
        assert_eq "1:" "$STATUS:$OUTPUT" "$first + $second"
    fi
done
done

it 'fallback uses the net diff and merge-base record, and preserves exact-branch precedence'
git checkout -q --detach "$BASE"
mkdir -p specs/changes
printf '# Existing\n## State\n**Step**: specified\n' > specs/changes/001-existing.md
git add -A; git commit -qm 'specified fork'
fork="$(git rev-parse HEAD)"
printf '# Target\n## State\n**Step**: review\n' > specs/changes/001-existing.md
git commit -qam 'target changes Step'
target_tip="$(git rev-parse HEAD)"
git checkout -q --detach "$fork"
printf 'Implementation progress\n' >> specs/changes/001-existing.md
git commit -qam 'modify record'
select_at "$(git rev-parse HEAD)" "$target_tip"
assert_eq '0:001-existing' "$STATUS:$OUTPUT" 'uses Step from the fork even when target has since changed it'
head_branch=999-exact
select_at "$(git rev-parse HEAD)" "$target_tip"
assert_eq '0:001-existing' "$STATUS:$OUTPUT" 'a numbered branch without its own record selects like any branch'
head_branch=001-existing/task
git checkout -q "$fork" -- specs/changes/001-existing.md
git commit -qm 'restore original record'
select_at "$(git rev-parse HEAD)" "$target_tip"
assert_eq '1:' "$STATUS:$OUTPUT" 'a suffix branch and a history-only modification cannot select'
head_branch=feat/carrier
git mv specs/changes/001-existing.md moved.md
git commit -qm 'rename out of the records directory'
select_at "$(git rev-parse HEAD)" "$target_tip"
assert_eq '1:' "$STATUS:$OUTPUT" 'renaming the only record out of the directory cannot select'
git checkout -q --detach "$fork"
printf 'Implementation progress\n' >> specs/changes/001-existing.md
printf '# New record\n' > specs/changes/002-new.md
printf '# Another record\n' > specs/changes/003-new.md
git add -A; git commit -qm 'edit an existing record and introduce two others'
select_at "$(git rev-parse HEAD)" "$target_tip"
assert_eq '0:001-existing' "$STATUS:$OUTPUT" 'fallback applies when there is no unique introduced record'
git checkout -q --detach "$fork"
chmod +x specs/changes/001-existing.md && git update-index --chmod=+x specs/changes/001-existing.md
git commit -qm 'mode-only change to the specified record'
mode_only="$(git rev-parse HEAD)"
select_at "$mode_only" "$target_tip"
assert_eq '1:' "$STATUS:$OUTPUT" 'a mode-only change is not a modification'
printf '# Second\n## State\n**Step**: specified\n' > specs/changes/002-second.md
git add -A; git commit -qm 'add a second specified record'
second_fork="$(git rev-parse HEAD)"
chmod +x specs/changes/002-second.md && git update-index --chmod=+x specs/changes/002-second.md
printf 'Implementation progress\n' >> specs/changes/001-existing.md
git add specs/changes/001-existing.md; git commit -qm 'edit one record, change only the mode of the other'
select_at "$(git rev-parse HEAD)" "$second_fork"
assert_eq '0:001-existing' "$STATUS:$OUTPUT" 'a mode-only change does not make a real edit ambiguous'

it 'a change-ID branch selects its own record only when that record exists'
# Each head is scored as the numbered branch and as a non-ID branch with the same diff: without a
# branch-named record at H or S, or added in S..H, the branch name changes nothing.
branch_case() { # expected-for-050-followup expected-for-feat/closeout message
    local h
    h="$(git rev-parse HEAD)"
    head_branch=050-followup; select_at "$h" "$fork"
    assert_eq "$1" "$STATUS:$OUTPUT" "$3 (numbered branch)"
    head_branch=feat/closeout; select_at "$h" "$fork"
    assert_eq "$2" "$STATUS:$OUTPUT" "$3 (non-ID branch)"
}
git checkout -q --detach "$fork"
printf 'Follow-up progress\n' >> specs/changes/001-existing.md
git commit -qam 'follow-up edits the specified record'
branch_case '0:001-existing' '0:001-existing' 'no branch-named record: the only modified specified record'
git checkout -q --detach "$fork"
printf '# New record\n' > specs/changes/002-new.md
git add -A; git commit -qm 'introduce one record'
branch_case '0:002-new' '0:002-new' 'no branch-named record: the only introduced record'
git checkout -q --detach "$fork"
printf 'notes\n' > notes.txt
git add -A; git commit -qm 'no record touched'
branch_case '1:' '1:' 'no branch-named record and no candidate refuses'
git checkout -q --detach "$fork"
printf '# New record\n' > specs/changes/002-new.md
printf '# Another record\n' > specs/changes/003-new.md
git add -A; git commit -qm 'introduce two records'
branch_case '1:' '1:' 'no branch-named record and several candidates refuses'
git checkout -q --detach "$fork"
printf '# Own\n' > specs/changes/050-followup.md
printf '# New record\n' > specs/changes/002-new.md
git add -A; git commit -qm 'own record and another'
branch_case '0:050-followup' '1:' 'a branch-named record at H keeps exact-branch precedence'
git checkout -q --detach "$fork"
printf '# Own\n' > specs/changes/050-followup.md
git add -A; git commit -qm 'own record merged at the fork'
fork_with_own="$(git rev-parse HEAD)"
git rm -q specs/changes/050-followup.md
printf '# New record\n' > specs/changes/002-new.md
git add -A; git commit -qm 'close the merged record and introduce another'
h="$(git rev-parse HEAD)"
head_branch=050-followup; select_at "$h" "$fork_with_own"
assert_eq '0:050-followup' "$STATUS:$OUTPUT" 'a branch-named record deleted on the branch (at S only) stays selected'
git checkout -q --detach "$fork"
printf '# Own\n' > specs/changes/050-followup.md
printf '# New record\n' > specs/changes/002-new.md
git add -A; git commit -qm 'own record and a follow-up record'
git rm -q specs/changes/050-followup.md; git commit -qm 'close own record on the branch'
branch_case '0:050-followup' '1:' 'a branch-named record added and closed in S..H stays selected'
head_branch=feat/carrier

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
source "$TESTS_DIR/pr-review-process-cases.sh"
source "$TESTS_DIR/pr-review-queue-cases.sh"
finish
