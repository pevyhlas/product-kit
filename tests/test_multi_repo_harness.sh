#!/usr/bin/env bash
source "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
use_gh_stub || exit 1
fixtures="$GH_STUB_DIR/repos"

it 'the legacy owner/repo fixture still works without a repository directory'
legacy_head=1111111111111111111111111111111111111111
fx_pr 7 "$legacy_head"
run gh api repos/owner/repo/pulls/7 --jq '.head.sha'
assert_eq 0 "$STATUS"
assert_eq "$legacy_head" "$OUTPUT"
run gh repo view --json nameWithOwner,url
assert_eq '{"nameWithOwner":"owner/repo","url":"https://github.com/owner/repo"}' "$OUTPUT"

it 'fixtures for the same route differ by both owner and repository'
for repo in owner/repo owner/linked other/repo; do
    mkdir -p "$fixtures/$repo/routes"
    printf '{"source":"%s"}\n' "$repo" > "$fixtures/$repo/routes/pulls_7.json"
    printf '{"source":"%s"}\n' "$repo" > "$fixtures/$repo/routes/graphql_PrdkitReviews.json"
    run gh api "/repos/$repo/pulls/7" --jq .source
    assert_eq 0 "$STATUS" "$repo REST fixture exists"
    assert_eq "$repo" "$OUTPUT" "$repo REST route uses its own fixture"
    run gh repo view "$repo" --json nameWithOwner --jq .nameWithOwner
    assert_eq "$repo" "$OUTPUT" "$repo view uses its own identity"
    run gh api graphql -f 'query=query PrdkitReviews { viewer { login } }' \
        -F "owner=${repo%/*}" -F "name=${repo#*/}" --jq .source
    assert_eq "$repo" "$OUTPUT" "$repo GraphQL override uses its own fixture"
done
fx_pr 8 "$legacy_head"
run gh api repos/owner/linked/pulls/8
assert_eq 1 "$STATUS" 'a known repository never borrows a route from the legacy fixtures'

it 'an unknown repository fails without using an otherwise matching fixture'
run gh api repos/unknown/repo/pulls/7
assert_eq 1 "$STATUS"
assert_contains "$OUTPUT" 'no fixture for repository unknown/repo'
run gh repo view unknown/repo --json nameWithOwner,url
assert_eq 1 "$STATUS"
assert_contains "$OUTPUT" 'no fixture for repository unknown/repo'
run gh api graphql -f 'query=query PrdkitReviews { viewer { login } }' \
    -F owner=unknown -F name=repo
assert_eq 1 "$STATUS"
assert_contains "$OUTPUT" 'no fixture for repository unknown/repo'

it 'each installed checkout tracks its own local bare origin'
if ! fx_repo_set owner/repo=specified owner/linked=open other/repo=closed other/missing=missing; then
    _no 'fx_repo_set could not build the root and linked repositories'
    finish
fi
for repo in owner/repo owner/linked other/repo other/missing; do
    clone="$GH_STUB_DIR/clones/$repo"
    bare="$fixtures/$repo/repo.git"
    assert_eq true "$(git --git-dir="$bare" rev-parse --is-bare-repository)" "$repo has a bare remote"
    assert_eq "$bare" "$(git -C "$clone" remote get-url origin)" "$repo clone uses its own remote"
    assert_eq origin/main "$(git -C "$clone" symbolic-ref --short refs/remotes/origin/HEAD)"
    assert_file "$clone/.prdkit/.manifest" "$repo has an installed manifest"
    assert_file "$clone/.prdkit/scripts/bash/check-review.sh" "$repo has the installed review gate"
done
run gh repo view clones/owner --json nameWithOwner
assert_eq 1 "$STATUS" 'checkout storage does not register a repository fixture'
assert_contains "$OUTPUT" 'no fixture for repository clones/owner'

it 'implicit requests use the checkout origin, including exact-head CI'
in_checkout() { ( cd "$1" && shift && "$@" ); }
root="$GH_STUB_DIR/clones/owner/repo"
linked="$GH_STUB_DIR/clones/owner/linked"
head="$(git -C "$linked" rev-parse HEAD)" || exit 1
for repo in owner/repo owner/linked; do
    routes="$fixtures/$repo/routes"
    conclusion=SUCCESS
    [ "$repo" != owner/linked ] || conclusion=FAILURE
    jq -n --arg repo "$repo" --arg head "$head" '
        {data:{repository:{nameWithOwner:$repo,pullRequest:{
            number:7,headRefOid:$head,baseRefOid:$head,baseRefName:"main",
            state:"OPEN",isDraft:false,mergeable:"UNKNOWN",mergeStateStatus:"BLOCKED",
            baseRef:{name:"main",branchProtectionRule:null}}}}}
    ' > "$routes/graphql_PrdkitPRFacts.json" || exit 1
    jq -n --arg repo "$repo" --arg head "$head" --arg conclusion "$conclusion" '
        {data:{repository:{nameWithOwner:$repo,pullRequest:{
            number:7,headRefOid:$head,baseRefName:"main",
            commits:{nodes:[{commit:{oid:$head,statusCheckRollup:{contexts:{
                totalCount:1,pageInfo:{hasNextPage:false,endCursor:null},
                nodes:[{__typename:"CheckRun",id:"ci",name:"CI",status:"COMPLETED",
                        conclusion:$conclusion,detailsUrl:null,permalink:null,
                        checkSuite:{app:null},isRequired:true}]
            }}}}]}}}}}
    ' > "$routes/graphql_PrdkitCheckFacts.json" || exit 1
    printf '%s\n' '[{"type":"required_status_checks","parameters":{"required_status_checks":[{"context":"CI"}]}}]' \
        > "$routes/rules_branches_main_per_page_100_page_1.json" || exit 1
done
run in_checkout "$root" bash .prdkit/scripts/bash/ci-wait.sh 7 --head "$head"
assert_eq 0 "$STATUS" "root CI passes: $OUTPUT"
run in_checkout "$linked" bash .prdkit/scripts/bash/ci-wait.sh 7 --head "$head"
assert_eq 1 "$STATUS" 'implicit linked CI fails'
assert_contains "$OUTPUT" $'CI\tFAILURE\t-' 'implicit CI reports the linked check result'

run in_checkout "$linked" gh api pulls/7 --jq .source
assert_eq 0 "$STATUS"
assert_eq owner/linked "$OUTPUT" 'implicit REST uses the linked fixture'
run in_checkout "$linked" gh api graphql -f 'query=query PrdkitReviews { viewer { login } }' --jq .source
assert_eq 0 "$STATUS"
assert_eq owner/linked "$OUTPUT" 'implicit GraphQL uses the linked fixture'

it 'implicit checkout lookups refuse an unregistered or ambiguous origin'
unregistered="$GH_STUB_DIR/unregistered"
git init -q "$unregistered" &&
    git -C "$unregistered" remote add origin "$GH_STUB_DIR/unregistered.git" || exit 1
run in_checkout "$unregistered" gh repo view --json nameWithOwner
assert_eq 1 "$STATUS" 'an unregistered origin fails'
ln -s "$fixtures/owner/linked" "$fixtures/owner/alias" || exit 1
run in_checkout "$linked" gh repo view --json nameWithOwner
assert_eq 1 "$STATUS" 'an origin shared by two registered fixtures fails'
rm "$fixtures/owner/alias" || exit 1

it 'suite-only GraphQL lookups require exactly one registered match'
suite_dir="$fixtures/owner/linked/check-suites"
mkdir -p "$suite_dir" "$fixtures/other/repo/check-suites" || exit 1
printf '%s\n' '{"suite-linked":{"app":{"databaseId":1},"runs":[],"workflowRun":{"databaseId":42}}}' \
    > "$suite_dir/$head.json" || exit 1
run gh api graphql -f 'query=query PrdkitPathCheckSuites { fixture }' \
    -F owner=owner -F name=linked -f head="$head" --jq .data.repository.object.checkSuites.nodes[0].id
assert_eq 0 "$STATUS"
assert_eq suite-linked "$OUTPUT"
for operation in PrdkitPathCheckRuns PrdkitPathCheckWorkflow; do
    case "$operation" in
        PrdkitPathCheckRuns) filter=.data.node.repository.nameWithOwner; expected=owner/linked ;;
        PrdkitPathCheckWorkflow) filter=.data.node.workflowRun.databaseId; expected=42 ;;
    esac
    run gh api graphql -f "query=query $operation { fixture }" -f suite=suite-linked --jq "$filter"
    assert_eq 0 "$STATUS" "$operation finds the linked suite"
    assert_eq "$expected" "$OUTPUT" "$operation returns the linked suite's data"
    run gh api graphql -f "query=query $operation { fixture }" -f suite=suite-missing
    assert_eq 1 "$STATUS" "$operation refuses a missing suite"
done
cp "$suite_dir/$head.json" "$fixtures/other/repo/check-suites/" || exit 1
for operation in PrdkitPathCheckRuns PrdkitPathCheckWorkflow; do
    run gh api graphql -f "query=query $operation { fixture }" -f suite=suite-linked
    assert_eq 1 "$STATUS" "$operation refuses a suite shared by two fixtures"
done

it 'record states are committed independently and closed is distinguishable from missing'
record=specs/changes/001-example.md
history=.prdkit/history/log/001-example.md
run git -C "$GH_STUB_DIR/clones/owner/repo" show "HEAD:$record"
assert_contains "$OUTPUT" '**Step**: specified'
run git -C "$GH_STUB_DIR/clones/owner/linked" show "HEAD:$record"
assert_contains "$OUTPUT" '**Step**: building'
closed="$GH_STUB_DIR/clones/other/repo"
run git -C "$closed" show "HEAD:$record"
assert_eq 128 "$STATUS" 'closed record removed from the default branch'
run git -C "$closed" show "HEAD^:$record"
assert_contains "$OUTPUT" '**Step**: review' 'closed record existed before the close'
run git -C "$closed" show "HEAD:$history"
assert_eq '- 2026-01-02 001-example: Example' "$OUTPUT" 'closed record has a history entry'
missing="$GH_STUB_DIR/clones/other/missing"
run git -C "$missing" log --format=%H -- "$record" "$history"
assert_eq 0 "$STATUS"
assert_eq '' "$OUTPUT" 'missing record was never present or closed'

it 'file reads use committed bytes from the selected bare repository and ref'
contents() { # repository path[?ref=...]
    gh api -H 'Accept: application/vnd.github.raw+json' "repos/$1/contents/$2"
}
printf 'uncommitted local copy\n' > "$GH_STUB_DIR/clones/owner/repo/$record"
run contents owner/repo "$record"
assert_eq 0 "$STATUS"
assert_contains "$OUTPUT" '**Step**: specified' 'default read ignores the modified checkout'
run contents owner/linked "$record"
assert_eq 0 "$STATUS"
assert_contains "$OUTPUT" '**Step**: building' 'same record path returns the linked record'

git -C "$missing" checkout -qb topic/spec &&
    mkdir -p "$missing/${record%/*}" &&
    printf 'branch-only record\n' > "$missing/$record" &&
    git -C "$missing" add -- "$record" &&
    git -C "$missing" commit -qm 'branch-only record' &&
    git -C "$missing" push -q origin topic/spec || exit 1
run contents other/missing "$record"
assert_eq 128 "$STATUS" 'a record on a named branch is missing from the default branch'
run contents other/missing "$record?ref=topic%2Fspec"
assert_eq 0 "$STATUS"
assert_eq 'branch-only record' "$OUTPUT"
run gh api --method GET -f ref=topic/spec "repos/other/missing/contents/$record"
assert_eq 0 "$STATUS"
assert_eq 'branch-only record' "$OUTPUT"
git --git-dir="$fixtures/other/missing/repo.git" symbolic-ref HEAD refs/heads/topic/spec || exit 1
run contents other/missing "$record"
assert_eq 0 "$STATUS"
assert_eq 'branch-only record' "$OUTPUT" 'default read follows the bare origin HEAD'
run gh api repos/other/missing --jq .default_branch
assert_eq 'topic/spec' "$OUTPUT"
run gh repo view other/missing --json defaultBranchRef --jq .defaultBranchRef.name
assert_eq 'topic/spec' "$OUTPUT"

it 'the file-read log records repository, selected ref and path in order'
expected="$(printf '%s\t%s\t%s\n' \
    owner/repo refs/heads/main "$record" \
    owner/linked refs/heads/main "$record" \
    other/missing refs/heads/main "$record" \
    other/missing topic/spec "$record" \
    other/missing topic/spec "$record" \
    other/missing refs/heads/topic/spec "$record")"
assert_eq "$expected" "$(cat "$GH_STUB_DIR/file-reads")"

it 'the generated case data covers each combination and refuses every unreadable root'
run python3 -I "$TESTS_DIR/lib/multi_repo_cases.py"
assert_eq 0 "$STATUS"
assert_eq 40 "$(printf '%s\n' "$OUTPUT" | cut -f1-3 | sort -u | awk 'END {print NR}')"
assert_eq 'readable unreadable' "$(printf '%s\n' "$OUTPUT" | cut -f1 | LC_ALL=C sort -u | paste -sd ' ' -)"
assert_eq 'branch-only closed missing open specified' "$(printf '%s\n' "$OUTPUT" | cut -f2 | LC_ALL=C sort -u | paste -sd ' ' -)"
assert_eq 'external malformed self unknown' "$(printf '%s\n' "$OUTPUT" | cut -f3 | LC_ALL=C sort -u | paste -sd ' ' -)"
assert_eq "$(printf 'readable\tspecified\texternal\tpass')" "$(printf '%s\n' "$OUTPUT" | awk -F '\t' '$4 != "refuse"')"
finish
