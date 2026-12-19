#!/usr/bin/env bash
source "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
PROJ="$(make_inited_project)"; track_tmp "$PROJ"
use_gh_stub
PR_STATE="$PROJ/.prdkit/scripts/bash/pr-state.sh"
CI_WAIT="$PROJ/.prdkit/scripts/bash/ci-wait.sh"
ROUTES="$GH_STUB_DIR/routes"
HEAD_SHA=1111111111111111111111111111111111111111
OTHER=2222222222222222222222222222222222222222
CHECK='suite "quotes" / café'
JOB_LINK='https://github.com/owner/repo/actions/runs/91/job/71'
fx_pr 7 "$HEAD_SHA"

pr_metadata() {
    jq -n --arg head "$1" --arg base "$OTHER" '{
      data: {repository:{nameWithOwner:"owner/repo",pullRequest:{
        number:7, state:"OPEN", isDraft:true, headRefOid:$head, baseRefOid:$base, baseRefName:"main",
        mergeable:"UNKNOWN", mergeStateStatus:"BLOCKED", baseRef:{name:"main",branchProtectionRule:null}
      }}}}'
}
pr_metadata "$HEAD_SHA" > "$ROUTES/graphql_PrdkitPRFacts.json"
legacy_rule_file="$ROUTES/rules_branches_main_per_page_100.json"
rule_file="$ROUTES/rules_branches_main_per_page_100_page_1.json"
rule_page_two="$ROUTES/rules_branches_main_per_page_100_page_2.json"
required_rules() {
    jq -n --arg name "${1:-$CHECK}" '[{type:"required_status_checks",parameters:{
        required_status_checks:[{context:$name,integration_id:15368}]}}]'
}
required_rules > "$rule_file"
jq -s . "$rule_file" > "$legacy_rule_file"

check_run() { # status conclusion [opaque id] [url]
    jq -n --arg name "$CHECK" --arg status "$1" --arg conclusion "$2" --arg id "${3:-job-71}" \
        --arg url "${4:-$JOB_LINK}" '{
          __typename:"CheckRun", id:$id,name:$name,status:$status,
          conclusion:(if $conclusion=="" then null else $conclusion end),
          detailsUrl:$url, permalink:$url, checkSuite:{app:{databaseId:15368}}, isRequired:true}'
}
check_page() { # total more cursor [commit]; reads check objects from stdin
    jq -s --arg head "$HEAD_SHA" --arg commit "${4:-$HEAD_SHA}" --arg cursor "$3" \
        --argjson total "$1" --argjson more "$2" '{
          data:{repository:{nameWithOwner:"owner/repo",pullRequest:{
            number:7, headRefOid:$head, baseRefName:"main", commits:{nodes:[{commit:{
              oid:$commit,statusCheckRollup:{contexts:{totalCount:$total,nodes:.,pageInfo:{
                hasNextPage:$more,endCursor:(if $cursor=="" then null else $cursor end)
              }}}}}]}
          }}}}'
}
check_file="$ROUTES/graphql_PrdkitCheckFacts.json"
check_run COMPLETED SUCCESS | check_page 1 false '' > "$check_file"

it 'both installed helpers expose help without reading GitHub'
for helper in "$PR_STATE" "$CI_WAIT"; do
    run bash "$helper" --help
    assert_eq 0 "$STATUS"
    assert_contains "$OUTPUT" 'never a merge verdict'
done
assert_eq '' "$(cat "$GH_STUB_DIR/requests")"

it 'PR snapshot round-trips JSON and retains only the latest submitted review per account'
fx_review 7 old-request '{"state":"CHANGES_REQUESTED","submittedAt":"2026-01-02T00:01:00Z"}'
fx_review 7 approval '{"state":"APPROVED","submittedAt":"2026-01-02T00:02:00Z"}'
fx_review 7 newer-pending '{"state":"PENDING","submittedAt":null,"author":null}'
fx_owner_review 7 APPROVED "$HEAD_SHA"
fx_owner_review 7 CHANGES_REQUESTED "$OTHER" # same timestamp; GitHub page order breaks the tie
fx_review 7 old-timestamp '{"state":"COMMENTED","submittedAt":"2026-01-01T23:59:00Z"}'
run env GH_STUB_PAGE_SIZE=2 bash "$PR_STATE" 7
assert_eq 0 "$STATUS"
assert_eq true "$(jq -s --arg name "$CHECK" --arg url "$JOB_LINK" --arg head "$HEAD_SHA" --arg base "$OTHER" '
    length == 1 and (.[0] |
      .repo == "owner/repo" and .number == 7 and .state == "OPEN" and .draft == true and
      .head_sha == $head and .base_ref == "main" and .base_sha == $base and
      .mergeable == "UNKNOWN" and .merge_state == "BLOCKED" and
      .required_checks == [{name:$name,status:"COMPLETED",conclusion:"SUCCESS",link:$url}] and
      .reviews.latest_by_account == [
        {account_id:1001,review_id:"1002",state:"APPROVED",submitted_at:"2026-01-02T00:02:00Z",commit_sha:$head},
        {account_id:1003,review_id:"1005",state:"CHANGES_REQUESTED",submitted_at:"2026-01-02T00:00:00Z",commit_sha:$base}
      ] and .reviews.blocking == [.reviews.latest_by_account[1]] and
      (.fetched_at | type == "string" and endswith("Z")))' <<< "$OUTPUT")"
assert_contains "$(cat "$GH_STUB_DIR/requests")" 'after=cursor-4'

# Product-Kit covers: P2.B-03, P5.B-02, R-03, R-12
it 'only an explicit GitHub PR supplies a delivery observation; offline and invalid requests never call gh'
status_sh="$PROJ/.prdkit/scripts/bash/status.sh"
pr=https://github.com/owner/repo/pull/7
offline="$(make_inited_project --host none)"; track_tmp "$offline"
: > "$GH_STUB_DIR/requests"
run bash "$offline/.prdkit/scripts/bash/status.sh" --pr "$pr"
assert_eq 2 "$STATUS"
run bash "$status_sh" --pr "$pr" --local-only
assert_eq 2 "$STATUS"
run bash "$status_sh" --pr "$pr/files"
assert_eq 2 "$STATUS"
run bash "$status_sh" --pr "$pr" --pr "$pr"
assert_eq 2 "$STATUS"
assert_eq '' "$(cat "$GH_STUB_DIR/requests")"

it 'GitHub DRAFT is an observable merge state, not an unavailable snapshot'
pr_metadata "$HEAD_SHA" | jq '.data.repository.pullRequest.mergeStateStatus="DRAFT"' \
    > "$ROUTES/graphql_PrdkitPRFacts.json"
run bash "$status_sh" --pr "$pr"
assert_eq 0 "$STATUS" "$OUTPUT"
assert_eq true "$(jq '.delivery | .status == "observed" and .draft and .merge_state == "DRAFT"
    and .state == "OPEN" and .authority == "none"' <<< "$OUTPUT")" "$OUTPUT"
pr_metadata "$HEAD_SHA" > "$ROUTES/graphql_PrdkitPRFacts.json"

it 'a dismissal during the read invalidates an approval even when the head has not moved'
gh api graphql -f 'query=query PrdkitReviews { repository }' -F number=7 > "$GH_STUB_DIR/reviews-response.json" || exit 1
jq '.data.repository.pullRequest.reviews.nodes[1].state="DISMISSED"' \
    "$GH_STUB_DIR/reviews-response.json" > "$ROUTES/graphql_PrdkitReviews-later.json"
run bash "$PR_STATE" --repo owner/repo --delivery 7
assert_eq 2 "$STATUS"
assert_contains "$OUTPUT" 'reviews changed'
assert_not_contains "$OUTPUT" APPROVED
rm "$GH_STUB_DIR/read-reviews" "$ROUTES/graphql_PrdkitReviews-later.json"

it 'squash evidence and dismissed or stale reviews do not dispose of a specified task'
fx_record_state "$PROJ" specified specs/changes/001-example.md \
    $'# Change: Example\n\n**Opened**: 2026-01-01\n\n## Tasks\n\n- [ ] T001 Deliver; check\n\n## State\n\n**Step**: %s\n**Feature status**: pending\n**Next**: Deliver\n' || exit 1
snapshot_upgrade_fixture "$PROJ" || exit 1
tip="$(git -C "$PROJ" rev-parse HEAD)"
fx_pr 7 "$HEAD_SHA" '{"merged_at":"2026-01-03T00:00:00Z"}'
pr_metadata "$HEAD_SHA" | jq --arg tip "$tip" \
    '.data.repository.pullRequest += {state:"MERGED",isDraft:false,mergeCommit:{oid:$tip}}' \
    > "$ROUTES/graphql_PrdkitPRFacts.json"
fx_review 7 private-body '{"state":"DISMISSED","submittedAt":"2026-01-02T00:03:00Z"}'
run bash "$status_sh" --focus example --pr "$pr"
assert_eq 0 "$STATUS" "$OUTPUT"
assert_eq true "$(jq --arg pr "$pr" --arg tip "$tip" --arg head "$HEAD_SHA" --arg base "$OTHER" '
    .change.open_tasks == 1 and .change.feature_status == "pending" and .change.next == "Deliver"
    and .change.merged_prs == "unknown" and .readiness == "requires-evidence-review"
    and (.delivery | .status == "observed" and .source == $pr and .authority == "none"
        and .state == "MERGED" and .head_sha == $head and .base_ref == "main" and .base_sha == $base
        and .merge_sha == $tip and .checkout_relation == "merge_commit" and (.fetched_at | endswith("Z"))
        and .required_checks[0].id == "job-71" and .required_checks[0].app_id == 15368
        and .latest_by_account[0].state == "DISMISSED" and .latest_by_account[1].revision == "stale"
        and .latest_by_account[1].state == "CHANGES_REQUESTED")' <<< "$OUTPUT")" "$OUTPUT"
assert_not_contains "$OUTPUT" private-body
assert_not_contains "$OUTPUT" "$JOB_LINK"
assert_not_contains "$(cat "$GH_STUB_DIR/requests")" 'PrdkitMergedChangePRs'
assert_not_contains "$(cat "$GH_STUB_DIR/requests")" '--method POST'
assert_eq '' "$(git -C "$PROJ" status --porcelain)"

it 'only delivery keeps stable PR and review evidence when workflow rules prevent a complete check inventory'
required_rules | jq '[
    {type:"deletion"}, {type:"non_fast_forward"}, {type:"required_linear_history"},
    {type:"pull_request",parameters:{required_approving_review_count:1}},
    {type:"workflows",ruleset_id:41,parameters:{do_not_enforce_on_create:false,
      workflows:[{path:".github/workflows/test.yml",repository_id:101,ref:"refs/heads/main"}]}},
    {type:"workflows",ruleset_id:42,parameters:{do_not_enforce_on_create:true,
      workflows:[{path:".github/workflows/review.yml",repository_id:102,sha:("a"*40)}]}}
] + .' > "$rule_file"
: > "$GH_STUB_DIR/requests"
run bash "$status_sh" --focus example --pr "$pr"
assert_eq 0 "$STATUS" "$OUTPUT"
assert_eq true "$(jq --arg tip "$tip" --arg head "$HEAD_SHA" '.delivery |
    .status == "incomplete" and .incomplete_reasons == ["required_workflows"]
    and .authority == "none" and has("required_checks") and .required_checks == null
    and .head_sha == $head and .state == "MERGED" and .merge_sha == $tip and .checkout_relation == "merge_commit"
    and .latest_by_account[0].state == "DISMISSED" and .latest_by_account[1].revision == "stale"' <<< "$OUTPUT")" "$OUTPUT"
assert_not_contains "$OUTPUT" private-body
assert_not_contains "$(cat "$GH_STUB_DIR/requests")" 'PrdkitCheckFacts'
run bash "$PR_STATE" --repo owner/repo 7
assert_eq 2 "$STATUS"
assert_contains "$OUTPUT" "unsupported base branch rule 'workflows'"
run bash "$CI_WAIT" --repo owner/repo 7 --head "$HEAD_SHA" --timeout 10
assert_eq 2 "$STATUS"
assert_contains "$OUTPUT" "unsupported base branch rule 'workflows'"

it 'even partial delivery refuses moving rules, merge commits or reviews and failed or malformed evidence'
delivery_refuses() {
    run env "$@" bash "$PR_STATE" --repo owner/repo --delivery 7
    assert_eq 2 "$STATUS" "$OUTPUT"
    assert_not_contains "$OUTPUT" '"fetched_at"'
}
later_rules="${rule_file%.json}-later.json"
jq '.[4].parameters.workflows[0].ref="refs/heads/changed"' "$rule_file" > "$later_rules"
delivery_refuses
assert_contains "$OUTPUT" 'requirements changed'
rm "$later_rules" "$GH_STUB_DIR/read-branch-rules"
jq --arg sha "$OTHER" '.data.repository.pullRequest.mergeCommit.oid=$sha' \
    "$ROUTES/graphql_PrdkitPRFacts.json" > "$ROUTES/graphql_PrdkitPRFacts-later.json"
delivery_refuses
assert_contains "$OUTPUT" 'merge_sha changed'
rm "$ROUTES/graphql_PrdkitPRFacts-later.json" "$GH_STUB_DIR/read-pr-facts"
gh api graphql -f 'query=query PrdkitReviews { repository }' -F number=7 > "$GH_STUB_DIR/reviews-response.json" || exit 1
jq '.data.repository.pullRequest.reviews.nodes[1].state="DISMISSED"' \
    "$GH_STUB_DIR/reviews-response.json" > "$ROUTES/graphql_PrdkitReviews-later.json"
delivery_refuses
assert_contains "$OUTPUT" 'reviews changed'
rm "$GH_STUB_DIR/read-reviews" "$ROUTES/graphql_PrdkitReviews-later.json"
delivery_refuses GH_STUB_FAIL=graphql:PrdkitReviews
cp "$rule_file" "$GH_STUB_DIR/mixed.json"
for malformed in '. + [{type:"unknown"}]' '.[5].parameters.workflows=[]' \
    '.[5].parameters.do_not_enforce_on_create=1' 'del(.[5].parameters.workflows[0].path)' \
    '.[6].parameters.required_status_checks=[]'; do
    jq "$malformed" "$GH_STUB_DIR/mixed.json" > "$rule_file" || exit 1
    delivery_refuses
done
required_rules > "$rule_file"

it 'missing merge history, force-push and offline reads never reuse an old result'
pr_metadata "$HEAD_SHA" | jq '.data.repository.pullRequest += {state:"MERGED",isDraft:false,mergeCommit:null}' \
    > "$ROUTES/graphql_PrdkitPRFacts.json"
run bash "$status_sh" --pr "$pr"
assert_eq true "$(jq '.delivery | .status == "incomplete" and .merge_sha == null' <<< "$OUTPUT")"
pr_metadata "$OTHER" > "$ROUTES/graphql_PrdkitPRFacts-later.json"
bash "$status_sh" --pr "$pr" > "$GH_STUB_DIR/out" 2> "$GH_STUB_DIR/err" || exit 1
assert_contains "$(cat "$GH_STUB_DIR/err")" 'stale head'
assert_eq true "$(jq '.delivery.status == "unavailable" and (.delivery | has("required_checks") | not)' "$GH_STUB_DIR/out")"
rm "$GH_STUB_DIR/read-pr-facts" "$ROUTES/graphql_PrdkitPRFacts-later.json"
GH_STUB_OFFLINE=true bash "$status_sh" --focus example --pr "$pr" > "$GH_STUB_DIR/out" 2> "$GH_STUB_DIR/err" || exit 1
assert_eq true "$(jq '.change.next == "Deliver" and .delivery.status == "unavailable"' "$GH_STUB_DIR/out")"
assert_contains "$(cat "$GH_STUB_DIR/err")" 'check gh access'
fx_pr 7 "$HEAD_SHA"
pr_metadata "$HEAD_SHA" > "$ROUTES/graphql_PrdkitPRFacts.json"

it 'only completed SUCCESS passes, including when the exact head has multiple pages'
check_run COMPLETED SUCCESS | check_page 2 true cursor-1 > "$check_file"
check_run QUEUED '' | jq '.id="optional" | .name="optional" | .isRequired=false' |
    check_page 2 false '' > "$ROUTES/graphql_PrdkitCheckFacts-cursor-1.json"
wait_for_ci() { run bash "$CI_WAIT" --repo owner/repo --timeout "${1:-30}" --interval 1 7 --head "$HEAD_SHA" "${@:2}"; }
wait_for_ci
assert_eq 0 "$STATUS"
assert_eq '' "$OUTPUT"
assert_contains "$(cat "$GH_STUB_DIR/requests")" 'endCursor=cursor-1'

it 'a full first rules page is not proof of the entire requirement inventory'
required_rules | jq '. + [range(99) | {type:"deletion",ruleset_id:(.+1)}]' > "$rule_file"
required_rules 'second-page check' > "$rule_page_two"
check_run COMPLETED SUCCESS | check_page 1 false '' > "$check_file"
wait_for_ci 1
assert_eq 3 "$STATUS" 'A succeeded but B has never appeared'
assert_contains "$(cat "$GH_STUB_DIR/requests")" '?per_page=100&page=2'
rm "$rule_page_two"
# Recreate the formerly accepted gh --paginate response when the next Link is lost.
jq -s . "$rule_file" > "$legacy_rule_file"
wait_for_ci
assert_eq 2 "$STATUS" 'dropping the whole second page cannot reach exit 0'
assert_contains "$OUTPUT" 'active base branch rules page 2'
rm "$legacy_rule_file"
cp "$rule_file" "$rule_page_two"
wait_for_ci
assert_eq 2 "$STATUS" 'a repeated full page is not progress'
assert_contains "$OUTPUT" 'repeated'
printf '[]\n' > "$rule_page_two"
wait_for_ci
assert_eq 0 "$STATUS" 'a full final page is complete only after an explicit empty next page'
rm "$rule_page_two"

it 'distinct full rules pages are bounded even when the host never returns a short page'
rm "$rule_file"
bounded_rules_feed() {
    # Keep the regression itself bounded on a build without the application limit.
    run env GH_STUB_FULL_RULE_PAGES=true python3 -I -B -c '
import subprocess
import sys
try:
    sys.exit(subprocess.call(sys.argv[1:], timeout=8))
except subprocess.TimeoutExpired:
    sys.exit(124)
' "$@"
}
for helper in "$PR_STATE" "$CI_WAIT"; do
    : > "$GH_STUB_DIR/requests"
    args=(--repo owner/repo 7)
    if [ "$helper" = "$CI_WAIT" ]; then args+=(--head "$HEAD_SHA" --timeout 30); fi
    bounded_rules_feed bash "$helper" "${args[@]}"
    assert_eq 2 "$STATUS" "${helper##*/} refuses the unterminated list before the watchdog or deadline"
    assert_contains "$OUTPUT" 'branch rules page budget exhausted (10 pages of 100)'
    assert_eq 10 "$(grep -cF 'rules/branches/main?per_page=100&page=' "$GH_STUB_DIR/requests")"
    assert_not_contains "$OUTPUT" '"fetched_at"'
done
required_rules > "$ROUTES/rules_branches_main_per_page_100_page_10.json"
bounded_rules_feed bash "$CI_WAIT" --repo owner/repo 7 --head "$HEAD_SHA" --timeout 30
assert_eq 0 "$STATUS" 'a short tenth page completes the list within budget'
rm "$ROUTES/rules_branches_main_per_page_100_page_10.json"
required_rules > "$rule_file"
jq -s . "$rule_file" > "$legacy_rule_file"

it 'a replacement check invalidates terminal wait results and PR snapshots'
later_check="$ROUTES/graphql_PrdkitCheckFacts-later.json"
check_run IN_PROGRESS '' job-new | check_page 1 false '' > "$later_check"
wait_for_ci 2
assert_eq 3 "$STATUS" 'initial success cannot pass while its replacement is running'
assert_contains "$OUTPUT" 'timed out'
rm -f "$GH_STUB_DIR/read-check-facts"
run bash "$PR_STATE" --repo owner/repo 7
assert_eq 2 "$STATUS" 'a snapshot cannot return an inventory superseded during confirmation'
assert_contains "$OUTPUT" 'required checks changed during the read'
assert_not_contains "$OUTPUT" '"fetched_at"'
rm -f "$GH_STUB_DIR/read-check-facts"
check_run COMPLETED SUCCESS job-new | check_page 1 false '' > "$later_check"
run bash "$PR_STATE" --repo owner/repo 7
assert_eq 2 "$STATUS" 'identical statuses and conclusions do not hide a replaced check identity'
assert_contains "$OUTPUT" 'required checks changed during the read'
rm -f "$GH_STUB_DIR/read-check-facts" "$later_check"

it 'a partial or duplicate check inventory cannot pass and never produces a snapshot'
check_run COMPLETED SUCCESS | check_page 2 true cursor-1 > "$check_file"
printf '%s\n' '' | check_page 2 false '' > "$ROUTES/graphql_PrdkitCheckFacts-cursor-1.json"
wait_for_ci
assert_eq 2 "$STATUS"
assert_contains "$OUTPUT" 'incomplete GitHub pagination'
check_run COMPLETED SUCCESS | check_page 2 false '' > "$ROUTES/graphql_PrdkitCheckFacts-cursor-1.json"
wait_for_ci
assert_eq 2 "$STATUS"
assert_contains "$OUTPUT" 'duplicated check page entry'
run env GH_STUB_PAGE_SIZE=2 GH_STUB_PARTIAL=graphql:PrdkitReviews bash "$PR_STATE" --repo owner/repo 7
assert_eq 2 "$STATUS"
assert_not_contains "$OUTPUT" '"fetched_at"'

it 'a failure prints a bounded excerpt from a verified exact-head job'
signature='runner lost [temporary].'
job_fixture() { # id, URL
    jq -n --argjson id "$1" --arg head "$HEAD_SHA" --arg name "$CHECK" --arg url "$2" '{
        id:$id,run_id:91,head_sha:$head,name:$name,html_url:$url,status:"completed",conclusion:"failure"
    }' > "$ROUTES/actions_jobs_$1.json"
    {
        printf 'HTTP/1.1 200 OK\nContent-Type: text/plain\r\n\r\n'
        printf '%s\n' "$signature"
        awk 'BEGIN { for (i=1; i<=100; i++) print "background line " i }'
        printf '\033[31m##[error]example failure\033[0m\n'
        awk 'BEGIN { for (i=1; i<=15; i++) print "cleanup line " i }'
    } > "$ROUTES/actions_jobs_${1}_logs.txt"
}
job_fixture 71 "$JOB_LINK"
printf 'HTTP/2.0 201 Created\r\n\r\n' > "$ROUTES/actions_jobs_71_rerun.json"
check_run COMPLETED FAILURE | check_page 1 false '' > "$check_file"
wait_for_ci
assert_eq 1 "$STATUS"
assert_contains "$OUTPUT" "$CHECK"$'\tFAILURE\t'"$JOB_LINK"
assert_contains "$OUTPUT" '##[error]example failure'
assert_not_contains "$OUTPUT" 'cleanup line 15'
assert_not_contains "$OUTPUT" $'\033'
assert_eq true "$([ "$(grep -c '^  |' <<< "$OUTPUT")" -le 12 ] && echo true)"
assert_not_contains "$(cat "$GH_STUB_DIR/requests")" '--method POST'
printf 'HTTP/1.1 200 OK\nContent-Type: text/html\r\n\r\n%s\n' "$signature" > "$ROUTES/actions_jobs_71_logs.txt"
wait_for_ci
assert_eq 2 "$STATUS" 'an unexpected log response is not a valid failure excerpt or retry signal'
assert_contains "$OUTPUT" 'expected a nonempty plain-text Actions job log'
job_fixture 71 "$JOB_LINK"

it 'reruns require a literal match on an explicitly supplied file, and are attempted only once'
printf '%s\n' 'runner lost .*[temporary].' > "$GH_STUB_DIR/signatures"
wait_for_ci 30 --rerun-on "$GH_STUB_DIR/signatures"
assert_eq 1 "$STATUS"
assert_not_contains "$(cat "$GH_STUB_DIR/requests")" '--method POST'
printf '%s\n' "$signature" > "$GH_STUB_DIR/signatures"
it 'a superseded failure cannot cause a rerun even when its log matches'
check_run IN_PROGRESS '' job-new | check_page 1 false '' > "$later_check"
wait_for_ci 2 --rerun-on "$GH_STUB_DIR/signatures"
assert_eq 3 "$STATUS"
assert_not_contains "$(cat "$GH_STUB_DIR/requests")" '--method POST'
rm -f "$GH_STUB_DIR/read-check-facts" "$later_check"
rm "$legacy_rule_file"

it 'a verified rerun can only happen once even when the replacement also matches'
job2='https://github.com/owner/repo/actions/runs/91/job/72'
job_fixture 72 "$job2"
check_run COMPLETED FAILURE job-72 "$job2" | check_page 1 false '' > "$ROUTES/graphql_PrdkitCheckFacts-rerun.json"
wait_for_ci 30 --rerun-on "$GH_STUB_DIR/signatures"
assert_eq 1 "$STATUS" 'a rerun failure is still a failure'
assert_contains "$OUTPUT" "Rerun requested: $CHECK [$HEAD_SHA] $JOB_LINK"
assert_contains "$OUTPUT" "$CHECK"$'\tFAILURE\t'"$job2"
assert_eq 'actions/jobs/71/rerun' "$(cat "$GH_STUB_DIR/rerun")"
rm "$GH_STUB_DIR/rerun"

it 'absent required and queued checks time out; non-success conclusions fail'
check_page 0 false '' </dev/null > "$check_file"
run bash "$PR_STATE" --repo owner/repo 7
assert_eq 0 "$STATUS"
assert_eq NOT_STARTED "$(jq -r '.required_checks[0].status' <<< "$OUTPUT")"
wait_for_ci 1
assert_eq 3 "$STATUS"
assert_contains "$OUTPUT" 'timed out'
check_run QUEUED '' | check_page 1 false '' > "$check_file"
wait_for_ci 1
assert_eq 3 "$STATUS"
for conclusion in SKIPPED CANCELLED STALE NEUTRAL TIMED_OUT; do
    # Third-party check links must not be dereferenced or treated as Actions jobs.
    check_run COMPLETED "$conclusion" job-71 https://example.com/check |
        check_page 1 false '' > "$check_file"
    wait_for_ci
    assert_eq 1 "$STATUS" "$conclusion is never success"
    assert_contains "$OUTPUT" "$CHECK"$'\t'"$conclusion"$'\thttps://example.com/check'
done

it 'stale head and differently bound check payloads are refused without reporting results'
: > "$GH_STUB_DIR/requests"
pr_metadata "$OTHER" > "$ROUTES/graphql_PrdkitPRFacts.json"
wait_for_ci
assert_eq 2 "$STATUS"
assert_contains "$OUTPUT" 'stale head'
assert_not_contains "$(cat "$GH_STUB_DIR/requests")" 'PrdkitCheckFacts'
pr_metadata "$HEAD_SHA" > "$ROUTES/graphql_PrdkitPRFacts.json"
check_run COMPLETED SUCCESS | check_page 1 false '' "$OTHER" > "$check_file"
wait_for_ci
assert_eq 2 "$STATUS"
assert_contains "$OUTPUT" 'refusing alternate commit checks'
check_run COMPLETED FAILURE | check_page 1 false '' > "$check_file"
pr_metadata "$OTHER" > "$ROUTES/graphql_PrdkitPRFacts-later.json"
wait_for_ci
assert_eq 2 "$STATUS"
assert_contains "$OUTPUT" 'stale head'
assert_not_contains "$OUTPUT" "$JOB_LINK"
rm "$ROUTES/graphql_PrdkitPRFacts-later.json"

it 'classic protection and legacy statuses work without an installed jq binary'
pr_metadata "$HEAD_SHA" | jq --arg name "$CHECK" '.data.repository.pullRequest.baseRef.branchProtectionRule={
    requiresStatusChecks:true,requiredStatusCheckContexts:[$name],requiredStatusChecks:[{context:$name,app:null}]
}' > "$ROUTES/graphql_PrdkitPRFacts.json"
printf '[]\n' > "$rule_file"
jq -n --arg name "$CHECK" '{__typename:"StatusContext",id:"status-1",context:$name,state:"SUCCESS",
    targetUrl:null,isRequired:true}' | check_page 1 false '' > "$check_file"
gh api graphql -f 'query=query PrdkitReviews { repository }' -F number=7 > "$GH_STUB_DIR/reviews-response.json" || exit 1
mv "$GH_STUB_DIR/reviews-response.json" "$ROUTES/graphql_PrdkitReviews.json"
cat > "$GH_STUB_DIR/bin/jq" <<'NO_JQ'
#!/usr/bin/env bash
echo "jq must not be invoked" >&2
exit 99
NO_JQ
chmod +x "$GH_STUB_DIR/bin/jq"
wait_for_ci
assert_eq 0 "$STATUS"
run bash "$PR_STATE" --repo owner/repo 7
assert_eq 0 "$STATUS"
assert_contains "$OUTPUT" '"status": "COMPLETED", "conclusion": "SUCCESS", "link": null'
rm "$GH_STUB_DIR/bin/jq" "$ROUTES/graphql_PrdkitReviews.json"
pr_metadata "$HEAD_SHA" > "$ROUTES/graphql_PrdkitPRFacts.json"

it 'an empty requirement inventory and corrupt gh output never pass'
printf '[]\n' > "$rule_file"
wait_for_ci
assert_eq 2 "$STATUS"
assert_contains "$OUTPUT" 'no required status checks'
required_rules > "$rule_file"
printf '{"data":' > "$check_file"
wait_for_ci
assert_eq 2 "$STATUS"
assert_contains "$OUTPUT" 'expected complete JSON from gh'
printf '[{"type":"required_status_checks"}]\n' > "$rule_file"
wait_for_ci
assert_eq 2 "$STATUS"
assert_contains "$OUTPUT" 'missing parameters'
run bash "$CI_WAIT" --repo owner/repo --timeout 0 7 --head "$HEAD_SHA"
assert_eq 2 "$STATUS"
finish
