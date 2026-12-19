#!/usr/bin/env bash
# Trusted PR policy, event and target bindings against the real native gate.
# shellcheck disable=SC2016,SC2034 # Generated scripts and shared fixture inputs.
source "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
source "$TESTS_DIR/pr-review-launcher-fixture.sh" || exit 1

bindings "$HEAD_SHA"

check_scope_refusal() {
    cp "$FIX/stdout" "$FIX/refusal" || exit 1
    SCOPE_PILOT=on launch
    assert_eq 1 "$STATUS" "$OUTPUT"
    assert_eq true "$(jq --slurpfile prior "$FIX/refusal" '
        .launcher=="refused" and .native_exit==0 and .native.result=="pass" and
        .native.owner_decision=={advisory:true,status:"unproven",reason:"launcher-refused"} and
        del(.native.owner_decision)==($prior[0]|del(.native.owner_decision))' "$FIX/stdout")" "$OUTPUT"
    assert_not_contains "$(cat "$FIX/stderr")" 'json.err'
}

it 'v2 launcher binds the fetched head and target to the reviewed workflow blob and exact attempt'
producer_fixture="$TESTS_DIR/pr-review-producer-cases.py"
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
python3 -IB "$producer_fixture" stub "$GH_STUB_DIR" "$producer_head" head feat/producer valid || exit 1
launch
assert_eq pass "$(jq -r .native.result "$FIX/stdout")" 'old-policy approvals pass'
assert_eq 0 "$STATUS" "$OUTPUT"
assert_eq '["pass",101,3,151022415101]' "$(jq -c '[.producers.result,.producers.checks[0].run,.producers.checks[0].attempt,.producers.checks[0].check]' "$FIX/stdout")"
assert_eq "$(git rev-parse "$producer_head:.github/workflows/verify.yml")" \
    "$(jq -r '.producers.checks[0].sources[".github/workflows/verify.yml"][1]' "$FIX/stdout")"

it 'v2 launcher rejects a run predating the PR even after reassociation'
python3 -IB "$producer_fixture" stub "$GH_STUB_DIR" "$producer_head" head feat/producer earlier-run || exit 1
launch
assert_eq 1 "$STATUS" "earlier run: $OUTPUT"
assert_eq '["pass","producer-proof","hold"]' "$(jq -c '[.native.result,.error.code,.producers.result]' "$FIX/stdout")"
assert_contains "$(jq -r '.producers.reason' "$FIX/stdout")" 'created before this PR opened'
check_scope_refusal
python3 -IB "$producer_fixture" stub "$GH_STUB_DIR" "$producer_head" head feat/producer valid || exit 1

it 'v2 launcher propagates producer hold when the fetched target advances a producer path'
git checkout -q --detach main || exit 1
printf 'target changed producer input\n' > .github/actions/verify/action.yml
git add .github/actions/verify/action.yml && git commit -qm 'advance a declared source on the target' || exit 1
git branch -f main HEAD || exit 1
bindings "$producer_head" feat/producer
launch
assert_eq 1 "$STATUS" "target producer drift: $OUTPUT"
assert_eq '["pass","producer-proof","hold"]' "$(jq -c '[.native.result,.error.code,.producers.result]' "$FIX/stdout")"
assert_contains "$(jq -r '.producers.reason' "$FIX/stdout")" 'update the branch and re-run'
git branch -f main "$BASE" && git checkout -q feat/carrier || exit 1
bindings "$HEAD_SHA"

it 'producer replay covers host decisions; real Git proves rename, tree, delta and merge-base observations'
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


it 'fresh final host bindings refuse a default movement after a useful native result'
bindings "$HEAD_SHA"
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
rm "$FIX/reads"
check_scope_refusal
cp "$FIX/gh.original" "$FIX/bin/gh"

finish
