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

it 'topology is an explicit install setting, independent of host access'
empty="$GH_STUB_DIR/topology-incompatible"
mkdir "$empty" || exit 1
install_requests="$(wc -l < "$GH_STUB_DIR/requests")"
for selector in self owner/root; do
    run bash "$PK_ROOT/scripts/init.sh" --target "$empty" --host none --spec-root "$selector"
    # shellcheck disable=SC2016 # Literal diagnostic.
    assert_contains "$OUTPUT" 'Multi-repository spec mode requires `host: github`'
    assert_eq '' "$(ls -A "$empty")" 'incompatible options write nothing'
done

it 'offline writers reject a topology selector before changing the checkout'
offline="$(make_inited_project --host none)" || exit 1
track_tmp "$offline"
git -C "$offline" branch -M main && fill_seeded_policy "$offline" && snapshot_upgrade_fixture "$offline" || exit 1
# shellcheck disable=SC2016 # Literal diagnostic.
offline_error='Multi-repository spec mode requires `host: github`; remove `spec-root` to use the offline single-repository lifecycle.'
for selector in self owner/root; do
    printf 'spec-root: %s\n' "$selector" >> "$offline/.prdkit/.manifest"
    git -C "$offline" commit -qam 'incompatible installed selector' || exit 1
    before="$(git -C "$offline" rev-parse HEAD)"
    run in_checkout "$offline" bash .prdkit/scripts/bash/new-change.sh --json --no-branch --short-name offline-probe 'Check offline topology'
    assert_eq 2 "$STATUS" "$selector refuses before generating a record"
    assert_eq "$offline_error" "$OUTPUT"
    assert_eq '' "$(git -C "$offline" status --porcelain)" 'no record is written'
    assert_eq "$before" "$(git -C "$offline" rev-parse HEAD)"
    for writer in close-change cleanup-change build-review-package facts; do
        case "$writer" in
            close-change) args=(001-example 'Example close') ;;
            cleanup-change) args=(--prune) ;;
            build-review-package) args=(001-example HEAD HEAD) ;;
            facts) args=(001-example --base HEAD --head HEAD) ;;
        esac
        run in_checkout "$offline" bash ".prdkit/scripts/bash/$writer.sh" "${args[@]}"
        assert_eq 2 "$STATUS" "$selector: $writer refuses the installed selector"
        assert_eq "$offline_error" "$OUTPUT"
    done
    sed '/^spec-root:/d' "$offline/.prdkit/.manifest" > "$offline/manifest.new"
    mv "$offline/manifest.new" "$offline/.prdkit/.manifest"
    git -C "$offline" commit -qam 'remove the incompatible selector' || exit 1
    # On a failing regression run, remove only the record written by this fixture.
    find "$offline/specs/changes" -name '*-offline-probe.md' -exec rm {} \; 2>/dev/null || :
done
run in_checkout "$offline" bash .prdkit/scripts/bash/new-change.sh --json --no-branch --short-name offline-probe 'Check offline topology'
assert_eq 0 "$STATUS" "$OUTPUT"

it 'topology can still be changed by an explicit upgrade'
install_target="$(make_project)" || exit 1
track_tmp "$install_target"
installer="$install_target/.product-kit/scripts/init.sh"
run bash "$installer" --target "$install_target" --spec-root owner/root
assert_eq 0 "$STATUS" "$OUTPUT"
manifest="$install_target/.prdkit/.manifest"
assert_eq 'spec-root: owner/root' "$(grep '^spec-root:' "$manifest")"
assert_file "$install_target/.prdkit/scripts/bash/spec_topology.py"
assert_file "$install_target/.prdkit/scripts/bash/multi_repo_github.py"
before="$(cksum < "$manifest")"
snapshot_upgrade_fixture "$install_target" || exit 1
run bash "$installer" --target "$install_target" --check --spec-root self
assert_contains "$OUTPUT" '--upgrade --spec-root self'
assert_eq "$before" "$(cksum < "$manifest")" 'preview preserves the installed selector'
run bash "$installer" --target "$install_target" --upgrade
assert_eq 0 "$STATUS" "$OUTPUT"
assert_eq 'spec-root: owner/root' "$(grep '^spec-root:' "$manifest")"
snapshot_upgrade_fixture "$install_target" || exit 1
run bash "$installer" --target "$install_target" --upgrade --spec-root none --host none
assert_eq 0 "$STATUS" "$OUTPUT"
assert_eq '' "$(grep '^spec-root:' "$manifest")"
assert_eq false "$(test -e "$install_target/.prdkit/scripts/bash/multi_repo_github.py" && echo true || echo false)"
assert_eq "$install_requests" "$(wc -l < "$GH_STUB_DIR/requests")" 'installation and previews make no host reads'

it 'the installed gate verifies root canon and the linked PR independently'
if ! python3 -I -B -X utf8 -c 'import sys; sys.exit(sys.version_info < (3, 11))'; then
    _no 'Python 3.11+ is required for the positive topology fixtures'
    finish
fi
fx_repo_set --topology kit/canon=missing kit/linked=missing kit/decoy=missing || exit 1
canon="$GH_STUB_DIR/clones/kit/canon"
worker="$GH_STUB_DIR/clones/kit/linked"
canon_sha="$(git -C "$canon" rev-parse HEAD)" || exit 1
worker_base="$(git -C "$worker" rev-parse HEAD)" || exit 1
pr=17
change=002-linked
record="specs/changes/$change.md"
mkdir -p "$worker/${record%/*}" || exit 1
git -C "$worker" checkout -qb "$change" || exit 1
printf '# Linked delivery\n\n**Tier**: T1 · **Parts**: P2\n\n## State\n\n**Step**: review\n' > "$worker/$record"
printf 'linked code\n' > "$worker/implementation.txt"
printf '\nMore part details.\n' >> "$worker/specs/parts/part-2.md"
git -C "$worker" add -A && git -C "$worker" commit -qm 'linked code and part' || exit 1
worker_head="$(git -C "$worker" rev-parse HEAD)" || exit 1
seed_review() {
    local publisher="$GH_STUB_DIR/publisher.json"
    local GH_STUB_DIR="$fixtures/$1"
    mkdir -p "$GH_STUB_DIR/pulls" "$GH_STUB_DIR/reviews" "$GH_STUB_DIR/check-suites"
    cp "$publisher" "$GH_STUB_DIR/publisher.json"
    fx_pr "$pr" "$worker_head" "$(jq -cn --arg repo "$1" --arg branch "$change" --arg base "$worker_base" \
        --arg body "${pr_body-}" '{head:{ref:$branch,repo:{id:42,full_name:$repo}},base:{ref:"main",sha:$base,repo:{id:42,full_name:$repo}}}
        + (if $body == "" then {} else {body:$body} end)')"
    printf '[]\n' > "$GH_STUB_DIR/reviews/$pr.json"
    printf '{}\n' > "$GH_STUB_DIR/check-suites/$worker_head.json"
    fx_review "$pr" 'review fixture' "$2" &&
        fx_check_run "$worker_head" "${1##*/}-$worker_head" 321 100 'Review fixture' COMPLETED "$3"
}
seed_review kit/canon '{"state":"CHANGES_REQUESTED"}' FAILURE || exit 1
seed_review kit/decoy '{"state":"CHANGES_REQUESTED"}' FAILURE || exit 1
seed_review kit/linked '{"state":"APPROVED"}' SUCCESS || exit 1
mkdir "$GH_STUB_DIR/trusted-bin" || exit 1
{
    printf '#!/bin/bash\nexport GH_STUB_DIR=%q\n' "$GH_STUB_DIR"
    printf 'if [ -f %q ]; then read -r GH_STUB_FAIL < %q; export GH_STUB_FAIL; fi\n' \
        "$GH_STUB_DIR/failing-route" "$GH_STUB_DIR/failing-route"
    # shellcheck disable=SC2016 # Literal variables in the fixture transport script.
    printf '%s\n' 'if [ -n "${PRDKIT_CROSS_REPO_READ_TOKEN:-}" ]; then exit 71; fi'
    # shellcheck disable=SC2016
    printf '%s\n' 'if [[ "$*" == *" repos/kit/canon"* || "$*" == *" repos/kit/decoy"* ]]; then
    [[ "$*" == *"--hostname github.com"* ]] || exit 72
    [ "${GH_TOKEN:-}" = fixture-token ] || exit 72
elif [ "${GH_TOKEN:-}" = fixture-token ]; then
    exit 73
fi'
    printf 'if [ -e %q ] && [[ "$*" == *"repos/kit/canon/git/ref/heads/"* ]]; then\n' "$GH_STUB_DIR/move-default"
    printf '  if [ -e %q ]; then cat %q; exit; fi\n' "$GH_STUB_DIR/first-bind" "$GH_STUB_DIR/move-default"
    printf '  : > %q\nfi\n' "$GH_STUB_DIR/first-bind"
    printf 'exec %q "$@"\n' "$GH_STUB_DIR/bin/gh"
} > "$GH_STUB_DIR/trusted-bin/gh"
chmod +x "$GH_STUB_DIR/trusted-bin/gh"
export PATH="$GH_STUB_DIR/trusted-bin:$PATH"
printf 'uncommitted and deliberately invalid\n' > "$canon/specs/architecture.md"
gate() {
    env PRDKIT_CROSS_REPO_READ_TOKEN="${read_token-fixture-token}" bash "$worker/.prdkit/scripts/bash/check-review.sh" \
        --repo "$worker" --pr "https://github.com/kit/linked/pull/$pr" "$@" "$change"
}
assert_unresolved_tier() {
    assert_eq true "$(jq '.review_tier=={tier:null,required_lenses:null,owner_approval_required:null} and
        .owner_decision=={advisory:true,status:"unproven",reason:"unresolved-review-tier"}' <<< "$OUTPUT")" "$OUTPUT"
}
: > "$GH_STUB_DIR/file-reads"
run gate --json
assert_eq 0 "$STATUS" "$OUTPUT $(grep '^api.*repos/kit/canon' "$GH_STUB_DIR/requests")"
assert_eq "kit/canon refs/heads/product/canon $canon_sha" \
    "$(jq -r '.multi_repo.root | [.repository,.ref,.sha] | join(" ")' <<< "$OUTPUT")"
assert_eq P2 "$(jq -r '.multi_repo.owned_scope[]' <<< "$OUTPUT")"
assert_eq success "$(jq -r '.path_checks[0].state' <<< "$OUTPUT")"
assert_eq '' "$(awk -F '\t' -v sha="$canon_sha" '$1 != "kit/canon" || $2 != sha' "$GH_STUB_DIR/file-reads")"
assert_eq $'specs/architecture.md\nspecs/product.md' \
    "$(awk -F '\t' '$3 ~ /^specs\// {print $3}' "$GH_STUB_DIR/file-reads" | LC_ALL=C sort)"
seed_review kit/linked '{"state":"APPROVED"}' FAILURE || exit 1
run gate --json
assert_eq 1 "$STATUS" "$OUTPUT"
assert_eq failed "$(jq -r '.path_checks[0].state' <<< "$OUTPUT")"
seed_review kit/linked '{"state":"CHANGES_REQUESTED"}' SUCCESS || exit 1
run gate --json
assert_eq 1 "$STATUS" "$OUTPUT"
assert_eq 1001 "$(jq -r '.blocking[0].reviewer' <<< "$OUTPUT")"
seed_review kit/linked '{"state":"APPROVED"}' SUCCESS || exit 1

it 'unavailable remote inputs fail closed even with a qualifying linked review'
for route in 'repos/kit/canon' git/ref/heads/product%2Fcanon 'contents/specs/product.md' 'contents/specs/architecture.md'; do
    printf '%s\n' "$route" > "$GH_STUB_DIR/failing-route"
    run gate --json
    assert_eq 1 "$STATUS" "$route: $OUTPUT"
    assert_eq unavailable "$(jq -r '.multi_repo.status' <<< "$OUTPUT")"
done
rm "$GH_STUB_DIR/failing-route"

it 'metadata contradictions and incomplete content cannot substitute for the pinned root'
root_fixture="$fixtures/kit/canon"
root_git="$root_fixture/repo.git"
root_routes="$root_fixture/routes"
mkdir -p "$root_routes" || exit 1
root_tree="$(git --git-dir="$root_git" rev-parse "$canon_sha^{tree}")"
for case_name in wrong-repo wrong-default wrong-ref wrong-commit truncated short-read; do
    case "$case_name" in
        wrong-repo|wrong-default)
            route="$root_routes/repos_kit_canon.json"
            name=kit/canon; default=product/canon
            if [ "$case_name" = wrong-repo ]; then name=kit/decoy; else default=HEAD; fi
            jq -cn --arg repo "$name" --arg branch "$default"  \
                '{id:41,full_name:$repo,default_branch:$branch}' > "$route" ;;
        wrong-ref)
            route="$root_routes/git_ref_heads_product%2Fcanon.json"
            jq -cn --arg sha "$canon_sha" '{ref:"refs/heads/main",object:{type:"commit",sha:$sha}}' > "$route" ;;
        wrong-commit)
            route="$root_routes/git_commits_$canon_sha.json"
            jq -cn --arg sha "$worker_base" --arg tree "$root_tree" '{sha:$sha,tree:{sha:$tree}}' > "$route" ;;
        truncated)
            route="$root_routes/git_trees_${root_tree}_recursive_1.json"
            jq -cn --arg sha "$root_tree" '{sha:$sha,truncated:true,tree:[]}' > "$route" ;;
        short-read)
            route="$root_routes/contents_specs_product.md_ref_$canon_sha.json"
            printf '# Product\n' > "$route" ;;
    esac
    run gate --json
    assert_eq 1 "$STATUS" "$case_name: $OUTPUT"
    assert_eq unavailable "$(jq -r '.multi_repo.status' <<< "$OUTPUT")" "$case_name"
    rm "$route"
done
run env -u PRDKIT_CROSS_REPO_READ_TOKEN bash "$worker/.prdkit/scripts/bash/check-review.sh" \
    --repo "$worker" --pr "https://github.com/kit/linked/pull/$pr" --json "$change"
assert_eq 1 "$STATUS" "$OUTPUT"
assert_contains "$OUTPUT" "Set PRDKIT_CROSS_REPO_READ_TOKEN"
jq -cn --arg sha "$worker_base" '{ref:"refs/heads/product/canon",object:{type:"commit",sha:$sha}}' \
    > "$GH_STUB_DIR/move-default"
run gate --json
assert_eq 1 "$STATUS" "$OUTPUT"
assert_contains "$OUTPUT" "default branch or commit moved"
rm "$GH_STUB_DIR/move-default" "$GH_STUB_DIR/first-bind"

it 'an external carrier passes only for a readable, specified, external record (40 generated cases)'
local_change="$change"; local_head="$worker_head"
carrier_source="$GH_STUB_DIR/carrier-source"
carrier_record=specs/changes/003-carrier.md
carrier_task='- [ ] (P2) T001 Deliver the linked part — PR: https://github.com/kit/linked/pull/17'
carrier_header='**Opened**: 2026-01-01 · **Tier**: T1 · **Parts**: P2 · **Delivery**: cross-repo · **Lenses**: none'
carrier_format() { # [header [task line]]
    printf '# Change: Linked carrier\n\n%s\n\n## Tasks\n\n%s\n\n## State\n\n**Step**: %%s\\n' \
        "${1:-$carrier_header}" "${2:-$carrier_task}"
}
git clone -q "$root_git" "$carrier_source" &&
    git -C "$carrier_source" config user.email t@example.com &&
    git -C "$carrier_source" config user.name test || exit 1
source_state() { # state [printf format]: commit one source record state at the root's default branch
    git -C "$carrier_source" checkout -q product/canon &&
        git -C "$carrier_source" reset -q --hard "$canon_sha" &&
        { git -C "$carrier_source" branch -q -D topic/spec 2>/dev/null || true; } &&
        { git --git-dir="$root_git" update-ref -d refs/heads/topic/spec 2>/dev/null || true; } &&
        fx_record_state "$carrier_source" "$1" "$carrier_record" "${2:-$(carrier_format)}" &&
        git -C "$carrier_source" push -q -f origin product/canon &&
        if git -C "$carrier_source" rev-parse -q --verify topic/spec >/dev/null; then
            git -C "$carrier_source" push -q -f origin topic/spec
        fi
}
git -C "$worker" checkout -q -b carrier-delivery "$worker_base" || exit 1
printf 'carrier code\n' > "$worker/implementation.txt"
printf '\nCarrier part details.\n' >> "$worker/specs/parts/part-2.md"
git -C "$worker" add -A && git -C "$worker" commit -qm 'deliver the external task' || exit 1
worker_head="$(git -C "$worker" rev-parse HEAD)"; carrier_head="$worker_head"; change=carrier-delivery
carrier_gate() { # locator [check-review options...]
    local locator="$1"; shift
    env PRDKIT_CROSS_REPO_READ_TOKEN=fixture-token bash "$worker/.prdkit/scripts/bash/check-review.sh" \
        --repo "$worker" --pr "https://github.com/kit/linked/pull/$pr" --json "$@" "$locator"
}
declare_carrier() { # PR body
    pr_body="$1"; seed_review kit/linked '{"state":"APPROVED"}' SUCCESS
}
mismatches=""; rows=0; current=""
while IFS=$'\t' read -r root_state record_state reference expected; do
    rows=$((rows + 1))
    if [ "$record_state" != "$current" ]; then source_state "$record_state" || exit 1; current="$record_state"; fi
    case "$reference" in
        external) locator=kit/canon:3 ;;
        malformed) locator=kit/canon:03 ;;
        self) locator=Kit/Linked:3 ;;
        unknown) locator=kit/stranger:3 ;;
    esac
    declare_carrier "$(printf 'Delivers the linked part.\n\nChange: %s\n' "$locator")" || exit 1
    rm -f "$GH_STUB_DIR/failing-route"
    [ "$root_state" = readable ] || printf '%s\n' 'contents/specs/product.md' > "$GH_STUB_DIR/failing-route"
    run carrier_gate "$locator"
    observed=refuse
    if [ "$STATUS" -eq 0 ] && [ "$(jq -r .result <<< "$OUTPUT" 2>/dev/null)" = pass ]; then observed=pass; fi
    [ "$observed" = "$expected" ] ||
        mismatches="$mismatches$root_state/$record_state/$reference: expected $expected, got $observed ($STATUS) $OUTPUT"$'\n'
done < <(python3 -I "$TESTS_DIR/lib/multi_repo_cases.py")
rm -f "$GH_STUB_DIR/failing-route"
assert_eq 40 "$rows" 'every generated case ran through the installed gate'
assert_eq '' "$mismatches"

it 'the installed PR selector and gate accept only positive numbers and full coded keys'
while IFS=$'\t' read -r name key; do
    locator="kit/canon:$name"
    if [ "$key" = "$name" ] || [[ "$name" =~ ^[1-9][0-9]*$ ]]; then
        expected=external; message='needs host: github and --pr'
    else
        expected=invalid; message='Expected a change id'
    fi
    jq -cn --arg body "Change: $locator" --arg head "$worker_head" \
        '{number:17,base:{repo:{full_name:"kit/linked"}},head:{sha:$head},body:$body}' > "$GH_STUB_DIR/selector-pr" || exit 1
    run python3 -IB -X utf8 "$worker/.prdkit/scripts/bash/spec_topology.py" selector \
        "$GH_STUB_DIR/selector-pr" kit/linked "$pr" "$worker_head"
    assert_eq "$expected" "${OUTPUT%% *}" "PR declaration $locator: $OUTPUT"
    run bash "$worker/.prdkit/scripts/bash/check-review.sh" --repo "$worker" "$locator"
    assert_eq 2 "$STATUS" "no receiving PR for $locator"
    assert_contains "$OUTPUT" "$message" "gate argument $locator"
done < "$TESTS_DIR/fixtures/change-ids.tsv"

it 'mixed carrier records bind by full coded ID or legacy number, including numeric-looking slugs'
source_state specified || exit 1
for name in 001-first 123-page-k4 1-x2 12-report-k4 123b-x1 export-csv-k4m 003b-malformed; do
    fx_record_state "$carrier_source" specified "specs/changes/$name.md" "$(carrier_format)" || exit 1
done
fx_record_state "$carrier_source" specified specs/changes/other-k4m.md \
    "$(carrier_format "${carrier_header/Tier\*\*: T1/Tier**: T3}")" &&
    fx_record_state "$carrier_source" closed specs/changes/19-report-k4.md &&
    git -C "$carrier_source" push -q origin product/canon || exit 1
for pair in 1:001-first 123:123-page-k4 1-x2:1-x2 12-report-k4:12-report-k4 123b-x1:123b-x1 export-csv-k4m:export-csv-k4m; do
    locator="kit/canon:${pair%:*}"
    declare_carrier "Change: $locator" || exit 1
    run carrier_gate "$locator"
    assert_eq 0 "$STATUS" "$locator: $OUTPUT"
    assert_eq "$locator $locator specs/changes/${pair#*:}.md T1 17" "$(jq -r '
        [.change,.multi_repo.carrier.locator,.multi_repo.carrier.record,.tier,.multi_repo.carrier.receiving.pr] | join(" ")
    ' <<< "$OUTPUT")" "$locator"
done
declare_carrier 'Change: kit/canon:other-k4m' || exit 1
run carrier_gate kit/canon:other-k4m
assert_eq 1 "$STATUS" "$OUTPUT"
assert_contains "$OUTPUT" 'T3 also requires a review-owner APPROVED review'
run carrier_gate kit/canon:export-csv-k4m
assert_contains "$OUTPUT" 'declares kit/canon:other-k4m but the check names kit/canon:export-csv-k4m'
while IFS='|' read -r key message; do
    declare_carrier "Change: kit/canon:$key" || exit 1
    run carrier_gate "kit/canon:$key"
    assert_eq 1 "$STATUS" "$key: $OUTPUT"
    assert_contains "$OUTPUT" "$message" "$key"
done <<'MISSING'
3|expected one regular change record
12|has no record
19|has no record
19-report-k4|is closed
missing-k4m|has no record
MISSING

it 'an external carrier binds the pinned source record and the receiving PR, without source credit'
source_state specified || exit 1
source_sha="$(git --git-dir="$root_git" rev-parse refs/heads/product/canon)" || exit 1
declare_carrier 'Change: kit/canon:3' || exit 1
seed_review kit/canon '{"state":"APPROVED"}' SUCCESS || exit 1
: > "$GH_STUB_DIR/file-reads"
run carrier_gate kit/canon:3
assert_eq 0 "$STATUS" "$OUTPUT"
assert_eq "pass kit/canon:3 T1  verified" \
    "$(jq -r '[.result,.change,.tier,.record_at,.multi_repo.status] | join(" ")' <<< "$OUTPUT")"
assert_eq "kit/canon $source_sha $carrier_record T001 P2 17" "$(jq -r '.multi_repo.carrier |
    [.source.repository,.source.sha,.record,.receiving.tasks[],.receiving.parts[],.receiving.pr] | join(" ")' <<< "$OUTPUT")"
assert_eq P2 "$(jq -r '.multi_repo.owned_scope[]' <<< "$OUTPUT")"
assert_eq '' "$(awk -F '\t' -v sha="$source_sha" '$1 != "kit/canon" || $2 != sha' "$GH_STUB_DIR/file-reads")" \
    'every source read is repository-qualified and pinned to the bound commit'
assert_contains "$(cut -f3 "$GH_STUB_DIR/file-reads")" "$carrier_record"
seed_review kit/linked '{"state":"CHANGES_REQUESTED"}' FAILURE || exit 1
run carrier_gate kit/canon:3
assert_eq 1 "$STATUS" 'the source repository review and checks grant the receiving PR no credit'
assert_eq failed "$(jq -r '.path_checks[0].state' <<< "$OUTPUT")"
assert_eq 1001 "$(jq -r '.blocking[0].reviewer' <<< "$OUTPUT")"
seed_review kit/canon '{"state":"CHANGES_REQUESTED"}' FAILURE || exit 1
declare_carrier 'Change: kit/canon:3' || exit 1
jq -cn --arg sha "$canon_sha" '{ref:"refs/heads/product/canon",object:{type:"commit",sha:$sha}}' \
    > "$GH_STUB_DIR/move-default"
run carrier_gate kit/canon:3
assert_eq 1 "$STATUS" "$OUTPUT"
assert_contains "$OUTPUT" "default branch or commit moved"
rm "$GH_STUB_DIR/move-default" "$GH_STUB_DIR/first-bind"
run env PRDKIT_CROSS_REPO_READ_TOKEN=fixture-token bash "$worker/.prdkit/scripts/bash/check-review.sh" \
    --repo "$worker" --json kit/canon:3
assert_eq 2 "$STATUS" "$OUTPUT"
assert_contains "$OUTPUT" 'needs host: github and --pr'

it 'an external carrier refuses an incomplete or contradictory source record'
lensed_header="${carrier_header/Lenses\*\*: none/Lenses**: security}"
for variant in no-delivery no-lenses bad-lenses duplicate-lens no-parts two-tiers no-locator other-pr decoy-part \
    outside-parts done-task same-number; do
    header="$carrier_header"; task="$carrier_task"
    case "$variant" in
        no-delivery) header="${header/ · \*\*Delivery\*\*: cross-repo/}"; message='expected **Delivery**: cross-repo' ;;
        no-lenses) header="${header/ · \*\*Lenses\*\*: none/}"; message='expected **Lenses**' ;;
        bad-lenses) header="${header/Lenses\*\*: none/Lenses**: Security!}"; message='expected **Lenses**' ;;
        duplicate-lens) header="${header/Lenses\*\*: none/Lenses**: code, code}"; message='expected **Lenses**' ;;
        no-parts) header="${header/ · \*\*Parts\*\*: P2/}"; message='expected a **Parts** field' ;;
        two-tiers) header="$header · **Tier**: T2"; message='expected exactly one **Tier**' ;;
        no-locator) task='- [ ] (P2) T001 Deliver the linked part'; message='expected a unique task key' ;;
        other-pr) task="${task%/17}/18"; message='must name this PR, #17' ;;
        decoy-part) header="${header/Parts\*\*: P2/Parts**: P2, P3}"; task="${task/(P2)/(P3)}"
            message='allocated to kit/linked' ;;
        outside-parts) header="${header/Parts\*\*: P2/Parts**: P1}"; message='allocated to kit/linked' ;;
        done-task) task="${task/\[ \]/[x]}"; message='must be open' ;;
        same-number) message='expected one regular change record' ;;
    esac
    source_state specified "$(carrier_format "$header" "$task")" || exit 1
    if [ "$variant" = same-number ]; then
        git -C "$carrier_source" show "HEAD:$carrier_record" > "$carrier_source/specs/changes/003-decoy.md" &&
            git -C "$carrier_source" add -A && git -C "$carrier_source" commit -qm decoy &&
            git -C "$carrier_source" push -q -f origin product/canon || exit 1
    fi
    run carrier_gate kit/canon:3
    assert_eq 1 "$STATUS" "$variant: $OUTPUT"
    assert_contains "$OUTPUT" "$message" "$variant"
    assert_eq unavailable "$(jq -r '.multi_repo.status' <<< "$OUTPUT")" "$variant"
done
source_state specified "$(carrier_format "$lensed_header")" || exit 1
run carrier_gate kit/canon:3
assert_eq 1 "$STATUS" "$OUTPUT"
assert_contains "$OUTPUT" "the external carrier requires lens 'security'"
assert_eq '[{"kind":"carrier","detail":"the external carrier record requires it"}]' \
    "$(jq -c '.review_path_policy.required_lenses[] | select(.lens == "security") | .reasons' <<< "$OUTPUT")"
source_state specified || exit 1

it 'the receiving PR body selects exactly one carrier'
while IFS='|' read -r body message; do
    declare_carrier "$(printf '%b' "$body")" || exit 1
    run carrier_gate kit/canon:3
    assert_eq 1 "$STATUS" "$body: $OUTPUT"
    assert_contains "$(jq -r '.problems[]' <<< "$OUTPUT")" "$message" "$body"
done <<'BODIES'
Delivers the linked part.|The PR body does not declare Change: kit/canon:3
Change: kit/canon:3\nChange: kit/canon:3|more than one Change: line
 Change: kit/canon:3|Malformed Change: line
Change: kit/canon:3 |Malformed Change: line
Change: kit/canon:03|Malformed Change: line
Change: kit/canon:0|Malformed Change: line
Change: kit/canon:123-page-k4|Malformed Change: line
Change: kit/canon:export-csv|Malformed Change: line
Change: kit/canon:k4m|Malformed Change: line
Change: kit/canon:3\nChange: kit/canon:export-csv-k4m|more than one Change: line
Change: kit/canon:3\n\tChange: kit/canon:4|more than one Change: line
Change: kit/decoy:3|but the check names kit/canon:3
BODIES
declare_carrier $'Change: kit/canon:3\r\nDelivers the linked part.\r\n' || exit 1
: > "$GH_STUB_DIR/requests"
run carrier_gate kit/canon:3
assert_eq 0 "$STATUS" "a CRLF body edit keeps its one Change: line: $OUTPUT"
live_pr="$fixtures/kit/linked/pulls/$pr"
jq '.body = "Delivers the linked part."' "$live_pr.json" > "$live_pr.next.json" &&
    printf '%s\n' "$(($(grep -c "repos/kit/linked/pulls/$pr\$" "$GH_STUB_DIR/requests") - 1))" > "$live_pr.keep" || exit 1
run carrier_gate kit/canon:3
assert_eq 1 "$STATUS" "$OUTPUT"
assert_contains "$(jq -r '.problems[]' <<< "$OUTPUT")" "Change: line changed while checking $carrier_head"
rm "$live_pr.next.json" "$live_pr.keep" "$live_pr.served"
declare_carrier 'Change: kit/canon:3' || exit 1
mkdir -p "$worker/specs/changes" && printf 'local record\n' > "$worker/specs/changes/009-local.md"
git -C "$worker" add -A && git -C "$worker" commit -qm 'compete with a local record' || exit 1
worker_head="$(git -C "$worker" rev-parse HEAD)"
declare_carrier 'Change: kit/canon:3' || exit 1
run carrier_gate kit/canon:3
assert_eq 1 "$STATUS" "$OUTPUT"
assert_contains "$OUTPUT" 'competes with local record changes (specs/changes/009-local.md)'
git -C "$worker" reset -q --hard "$carrier_head" || exit 1
worker_head="$carrier_head"
git -C "$worker" checkout -q "$local_change" || exit 1
change="$local_change"; worker_head="$local_head"
declare_carrier 'Change: kit/canon:3' || exit 1
run gate --json
assert_eq 1 "$STATUS" 'a local carrier with a Change: line refuses'
assert_contains "$OUTPUT" 'competes with the local record 002-linked'
unset pr_body
seed_review kit/linked '{"state":"APPROVED"}' SUCCESS || exit 1
run gate --json
assert_eq 0 "$STATUS" "without a Change: line the local carrier is unchanged: $OUTPUT"
assert_eq false "$(jq '.multi_repo | has("carrier")' <<< "$OUTPUT")"

it 'a committed distributed record keeps its file and delivery markup'
shared=specs/changes/006-shared.md
git -C "$worker" checkout -q -b distributed-base "$worker_base" && mkdir -p "$worker/specs/changes" || exit 1
printf '# Change: Shared\n\n**Tier**: T1 · **Parts**: P2 · **Delivery**: cross-repo · **Lenses**: none\n\n## State\n\n**Step**: specified\n' \
    > "$worker/$shared"
git -C "$worker" add -A && git -C "$worker" commit -qm 'distributed record' || exit 1
distributed_base="$(git -C "$worker" rev-parse HEAD)"
git -C "$worker" update-ref refs/remotes/origin/main "$distributed_base" || exit 1
for edit in delete unmark keep; do
    git -C "$worker" checkout -q -B "007-$edit" "$distributed_base" || exit 1
    printf '# Change: Edit\n\n**Tier**: T1 · **Parts**: P2\n\n## State\n\n**Step**: review\n' > "$worker/specs/changes/007-$edit.md"
    case "$edit" in
        delete) git -C "$worker" rm -q "$shared" ;;
        unmark) sed 's/ · \*\*Delivery\*\*: cross-repo//' "$worker/$shared" > "$worker/shared.new" &&
            mv "$worker/shared.new" "$worker/$shared" ;;
        keep) printf '\nMore context.\n' >> "$worker/$shared" ;;
    esac
    git -C "$worker" add -A && git -C "$worker" commit -qm "$edit the distributed record" || exit 1
    run env PRDKIT_CROSS_REPO_READ_TOKEN=fixture-token bash "$worker/.prdkit/scripts/bash/check-review.sh" \
        --repo "$worker" --json "007-$edit"
    if [ "$edit" = keep ]; then
        assert_not_contains "$OUTPUT" 'is a distributed record' "$edit"
    else
        assert_contains "$OUTPUT" "$shared is a distributed record" "$edit: $OUTPUT"
    fi
done
git -C "$worker" update-ref refs/remotes/origin/main "$worker_base" &&
    git -C "$worker" checkout -q "$local_change" || exit 1
source_state missing || exit 1
assert_eq "$canon_sha" "$(git --git-dir="$root_git" rev-parse refs/heads/product/canon)"

it "an external carrier keeps the receiver's layer floors (linked L2 edit, root L1 edit)"
saved_base="$worker_base"; saved_head="$worker_head"; saved_change="$change"
linked_git="$fixtures/kit/linked/repo.git"
git -C "$worker" checkout -q -b floors-base "$worker_base" &&
    printf '%s\n' '- review-layer-floors: on' >> "$worker/.prdkit/memory/config.md" &&
    git -C "$worker" commit -qam 'turn on layer floors' || exit 1
worker_base="$(git -C "$worker" rev-parse HEAD)"
git -C "$worker" update-ref refs/remotes/origin/main "$worker_base" &&
    git --git-dir="$linked_git" fetch -q "$worker" +floors-base:refs/heads/main || exit 1
for carrier_kind in external local; do
    git -C "$worker" checkout -q -B "floors-$carrier_kind" "$worker_base" || exit 1
    if [ "$carrier_kind" = local ]; then
        mkdir -p "$worker/specs/changes" &&
            printf '# Change: Local\n\n**Tier**: T1 · **Parts**: P2\n\n## State\n\n**Step**: review\n' \
                > "$worker/specs/changes/008-local.md" || exit 1
    fi
    printf 'floor code\n' > "$worker/implementation.txt"
    printf '\nFloor part details.\n' >> "$worker/specs/parts/part-2.md"
    git -C "$worker" add -A && git -C "$worker" commit -qm "L2 edit under a $carrier_kind carrier" || exit 1
    worker_head="$(git -C "$worker" rev-parse HEAD)"; change="floors-$carrier_kind"
    locator=kit/canon:3; body='Change: kit/canon:3'
    if [ "$carrier_kind" = local ]; then locator=008-local; body='Delivers the linked part.'; fi
    source_state specified && declare_carrier "$body" || exit 1
    run carrier_gate "$locator"
    assert_eq 1 "$STATUS" "$carrier_kind L2 edit at T1: $OUTPUT"
    assert_eq 'T3 refused link-required' "$(jq -r '[.tier,.decision_delivery.status,.decision_delivery.reason] | join(" ")' \
        <<< "$OUTPUT")" "$carrier_kind L2 edit at T1"
    assert_contains "$(jq -r '.problems[]' <<< "$OUTPUT")" 'Decision delivery refused (link-required): specs/parts/part-2.md' \
        "$carrier_kind L2 edit at T1"
    assert_eq true "$(jq '.multi_repo.status=="verified" and
        .review_tier=={tier:"T3",required_lenses:[],owner_approval_required:true}' <<< "$OUTPUT")" "$OUTPUT"

    [ "$carrier_kind" = local ] || continue
    # Local T1 cannot resolve linked L2 obligations if the root is unavailable or evaluation is skipped.
    printf '%s\n' 'contents/specs/product.md' > "$GH_STUB_DIR/failing-route"
    run carrier_gate "$locator"
    rm "$GH_STUB_DIR/failing-route"
    assert_eq 1 "$STATUS" "$OUTPUT"
    assert_eq true "$(jq '.result=="fail" and .tier=="T1" and .multi_repo.status=="unavailable" and
        .problems==["kit/canon: Required read unavailable."]' <<< "$OUTPUT")" "$OUTPUT"
    assert_unresolved_tier

    declare_carrier 'Change: kit/canon:3' || exit 1
    run carrier_gate "$locator"
    assert_eq 1 "$STATUS" "$OUTPUT"
    assert_eq true "$(jq '.result=="fail" and .tier=="T1" and (has("multi_repo")|not)' <<< "$OUTPUT")" "$OUTPUT"
    assert_contains "$OUTPUT" 'competes with the local record 008-local'
    assert_unresolved_tier
done

it 'a T3 source record requires owner approval for the linked L2 edit'
source_state specified "$(carrier_format "${carrier_header/Tier\*\*: T1/Tier**: T3}")" || exit 1
git -C "$worker" checkout -q floors-external && worker_head="$(git -C "$worker" rev-parse HEAD)" || exit 1
change=floors-external; declare_carrier 'Change: kit/canon:3' || exit 1
run carrier_gate kit/canon:3
assert_eq 1 "$STATUS" "$OUTPUT"
assert_eq 'T3 null' "$(jq -r '[.tier,(.decision_delivery|tostring)] | join(" ")' <<< "$OUTPUT")" \
    'a T3 source record is the deviation path for an L2 edit'
assert_contains "$OUTPUT" 'T3 also requires a review-owner APPROVED review'
source_state missing || exit 1

root_bin="$GH_STUB_DIR/root-bin"
mkdir "$root_bin" || exit 1
{
    printf '#!/bin/bash\nexport GH_STUB_DIR=%q\n' "$GH_STUB_DIR"
    # shellcheck disable=SC2016 # Literal variables in the fixture transport script.
    printf '%s\n' 'if [ -n "${PRDKIT_CROSS_REPO_READ_TOKEN:-}" ]; then exit 71; fi'
    # shellcheck disable=SC2016
    printf '%s\n' 'if [[ "$*" == *" repos/kit/linked"* ]]; then
    [[ "$*" == *"--hostname github.com"* ]] || exit 72
    [ "${GH_TOKEN:-}" = fixture-token ] || exit 72
elif [ "${GH_TOKEN:-}" = fixture-token ]; then
    exit 73
fi'
    printf 'exec %q "$@"\n' "$GH_STUB_DIR/bin/gh"
} > "$root_bin/gh"
chmod +x "$root_bin/gh"
git -C "$worker" checkout -q floors-base && mkdir -p "$worker/specs/changes" || exit 1
printf '# Change: Root carrier\n\n%s\n\n## Tasks\n\n%s\n\n## State\n\n**Step**: specified\n' \
    '**Opened**: 2026-01-01 · **Tier**: T1 · **Parts**: P1 · **Delivery**: cross-repo · **Lenses**: none' \
    '- [ ] (P1) T001 Deliver the root part — PR: https://github.com/kit/canon/pull/17' \
    > "$worker/specs/changes/003-root-carrier.md"
git -C "$worker" add -A && git -C "$worker" commit -qm 'cross-repo record for the root' &&
    git --git-dir="$linked_git" fetch -q "$worker" +floors-base:refs/heads/main || exit 1
git -C "$canon" checkout -q -- specs/architecture.md &&
    git -C "$canon" checkout -q -b floors-root "$canon_sha" &&
    printf '%s\n' '- review-layer-floors: on' >> "$canon/.prdkit/memory/config.md" &&
    git -C "$canon" commit -qam 'turn on layer floors' || exit 1
root_base="$(git -C "$canon" rev-parse HEAD)"
git --git-dir="$root_git" fetch -q "$canon" +floors-root:refs/heads/product/canon &&
    git -C "$canon" update-ref refs/remotes/origin/product/canon "$root_base" || exit 1
root_gate() { # locator PR body
    local publisher="$GH_STUB_DIR/publisher.json"
    local GH_STUB_DIR="$fixtures/kit/canon"
    cp "$publisher" "$GH_STUB_DIR/publisher.json"
    fx_pr "$pr" "$root_head" "$(jq -cn --arg branch "$change" --arg base "$root_base" --arg body "$2" \
        '{head:{ref:$branch,repo:{id:41,full_name:"kit/canon"}},base:{ref:"product/canon",sha:$base,repo:{id:41,full_name:"kit/canon"}},body:$body}')"
    printf '[]\n' > "$GH_STUB_DIR/reviews/$pr.json"
    printf '{}\n' > "$GH_STUB_DIR/check-suites/$root_head.json"
    fx_review "$pr" 'review fixture' '{"state":"APPROVED"}' &&
        fx_check_run "$root_head" "canon-$root_head" 321 100 'Review fixture' COMPLETED SUCCESS || return 1
    run env PATH="$root_bin:$PATH" PRDKIT_CROSS_REPO_READ_TOKEN=fixture-token \
        bash "$canon/.prdkit/scripts/bash/check-review.sh" --repo "$canon" --pr "https://github.com/kit/canon/pull/$pr" --json "$1"
}
for carrier_kind in external local; do
    git -C "$canon" checkout -q -B "root-$carrier_kind" "$root_base" || exit 1
    if [ "$carrier_kind" = local ]; then
        mkdir -p "$canon/specs/changes" &&
            printf '# Change: Local\n\n**Tier**: T1 · **Parts**: P1\n\n## State\n\n**Step**: review\n' \
                > "$canon/specs/changes/005-local.md" || exit 1
    fi
    printf '\n## Notes\n\nRevised architecture prose.\n' >> "$canon/specs/architecture.md"
    printf 'root code\n' > "$canon/implementation.txt"
    git -C "$canon" add -A && git -C "$canon" commit -qm "L1 edit under a $carrier_kind carrier" || exit 1
    root_head="$(git -C "$canon" rev-parse HEAD)"; change="root-$carrier_kind"
    if [ "$carrier_kind" = external ]; then root_gate kit/linked:3 'Change: kit/linked:3' || exit 1
    else root_gate 005-local 'Delivers the root part.' || exit 1; fi
    assert_eq 1 "$STATUS" "$carrier_kind L1 edit at T1: $OUTPUT"
    assert_eq 'T3 root' "$(jq -r '[.tier,.multi_repo.mode] | join(" ")' <<< "$OUTPUT")" "$carrier_kind L1 edit at T1"
    assert_contains "$(jq -r '.problems[]' <<< "$OUTPUT")" 'its floor is T3, from its L1 edit (specs/architecture.md)' \
        "$carrier_kind L1 edit at T1"
done
git -C "$canon" checkout -q product/canon &&
    git --git-dir="$root_git" update-ref refs/heads/product/canon "$canon_sha" &&
    git -C "$canon" update-ref refs/remotes/origin/product/canon "$canon_sha" &&
    git --git-dir="$linked_git" update-ref refs/heads/main "$saved_base" &&
    git -C "$worker" update-ref refs/remotes/origin/main "$saved_base" &&
    git -C "$worker" checkout -q "$local_change" || exit 1
printf 'uncommitted and deliberately invalid\n' > "$canon/specs/architecture.md"
worker_base="$saved_base"; worker_head="$saved_head"; change="$saved_change"; unset pr_body
seed_review kit/canon '{"state":"CHANGES_REQUESTED"}' FAILURE &&
    seed_review kit/linked '{"state":"APPROVED"}' SUCCESS || exit 1

it 'topology refuses unsafe canon and malformed ownership without falling back'
git -C "$canon" show "$canon_sha:specs/architecture.md" > "$canon/specs/architecture.md"
for invalid in not-member chained self-linked duplicate-column duplicate-locator mode utf8 nul cr no-lf; do
    git -C "$canon" checkout -q --detach "$canon_sha" || exit 1
    case "$invalid" in
        not-member)
            sed 's@kit/linked@kit/other@g' "$canon/specs/architecture.md" > "$canon/replacement"
            mv "$canon/replacement" "$canon/specs/architecture.md" ;;
        chained|self-linked)
            replacement=kit/decoy; [ "$invalid" != self-linked ] || replacement=kit/canon
            sed "s@^spec-root: self\$@spec-root: $replacement@" "$canon/.prdkit/.manifest" > "$canon/replacement"
            mv "$canon/replacement" "$canon/.prdkit/.manifest" ;;
        duplicate-column)
            sed 's/| Why it exists |/| Repository |/' "$canon/specs/architecture.md" > "$canon/replacement"
            mv "$canon/replacement" "$canon/specs/architecture.md" ;;
        duplicate-locator)
            # shellcheck disable=SC2016 # Literal locator case alias.
            printf '%s\n' '| P4 Duplicate | `specs/parts/Part-2.md` | no journeys | KIT/linked |' >> "$canon/specs/architecture.md" ;;
        mode)
            rm "$canon/specs/product.md"
            ln -s architecture.md "$canon/specs/product.md" ;;
        utf8) printf '\377\n' >> "$canon/specs/product.md" ;;
        nul) printf '\000\n' >> "$canon/specs/product.md" ;;
        cr) printf 'invalid\r\n' >> "$canon/specs/product.md" ;;
        no-lf) printf 'unterminated' >> "$canon/specs/product.md" ;;
    esac
    git -C "$canon" add -A && git -C "$canon" commit -qm "$invalid" &&
        git --git-dir="$root_git" fetch -q "$canon" +HEAD:refs/heads/product/canon || exit 1
    run gate --json
    assert_eq 1 "$STATUS" "$invalid: $OUTPUT"
    assert_eq unavailable "$(jq -r '.multi_repo.status' <<< "$OUTPUT")" "$invalid"
    assert_eq false "$(jq '.multi_repo | has("bounds")' <<< "$OUTPUT")" "$invalid cannot publish partial bounds"
    case "$invalid" in
        not-member) expected='not registered in the root parts table' ;;
        chained|self-linked) expected='must commit spec-root: self' ;;
        duplicate-column) expected='expected one Repository and one Spec column' ;;
        duplicate-locator) expected='duplicate part ownership locator' ;;
        mode) expected='missing or unsafe required file' ;;
        utf8) expected='Expected UTF-8' ;;
        nul|cr|no-lf) expected='LF-terminated verification text' ;;
    esac
    assert_contains "$OUTPUT" "$expected"
done
git --git-dir="$root_git" update-ref refs/heads/product/canon "$canon_sha" &&
    git -C "$canon" checkout -q product/canon || exit 1
(
    cd "$worker" || exit 1
    sed 's@^spec-root:.*@spec-root: kit/linked@' .prdkit/.manifest | trusted_edit refs/remotes/origin/main .prdkit/.manifest
) || exit 1
run gate --json
assert_eq 1 "$STATUS" "$OUTPUT"
assert_contains "$OUTPUT" 'cannot name itself'
git -C "$worker" update-ref refs/remotes/origin/main "$worker_base" || exit 1

it 'linked readers distinguish local observations, a composite snapshot and unavailable bounds'
git -C "$worker" config local.fixture-origin "$(git -C "$worker" remote get-url origin)"
git -C "$worker" config remote.origin.url https://github.com/kit/linked.git
diagnostic() (
    script="$1"; shift
    cd "$worker" || exit 1
    PRDKIT_CROSS_REPO_READ_TOKEN=fixture-token bash ".prdkit/scripts/bash/$script" "$@"
)
# Status may count the checkout's own merged PRs; only canon reads are out of bounds here.
canon_requests="$(grep -cE 'kit/canon|name=canon' "$GH_STUB_DIR/requests")"
run diagnostic status.sh --json
assert_eq unresolved "$(jq -r '.multi_repo.status' <<< "$OUTPUT")"
assert_eq "kit/linked" "$(jq -r '.multi_repo.parts[] | select(.id=="P2") | .repository' <<< "$OUTPUT")"
git -C "$worker" show "$worker_head:$record" | sed 's/P2$/P2, P1, P9/' > "$worker/$record"
printf '\n## Tasks\n\n- [ ] (P1) Check N-01\n- [ ] (P9) Check another task\n' >> "$worker/$record"
run diagnostic doctor.sh --json
assert_eq unresolved "$(jq -r '.multi_repo.status' <<< "$OUTPUT")"
assert_not_contains "$OUTPUT" 'Unknown task part'
assert_not_contains "$OUTPUT" 'change-undefined'
run diagnostic build-review-package.sh "$change" "$worker_base" "$worker_head"
assert_eq 0 "$STATUS" "$OUTPUT"
package="$(jq -er .PACKAGE_DIR <<< "$OUTPUT")"
assert_eq unavailable "$(cat "$package/bounds-status.txt")"
run diagnostic facts.sh "$change" --base "$worker_base" --head "$worker_head"
assert_eq 0 "$STATUS" "$OUTPUT"
assert_eq unavailable "$(jq -r .facts.bounds.state "$worker/.prdkit/cache/evidence/$change/facts/index.json")"
assert_eq "$canon_requests" "$(grep -cE 'kit/canon|name=canon' "$GH_STUB_DIR/requests")" 'unresolved readers make no canon reads'
run diagnostic doctor.sh --json --resolve-linked
assert_eq verified "$(jq -r '.multi_repo.status' <<< "$OUTPUT")"
assert_contains "$OUTPUT" 'Unknown task part P9'
assert_not_contains "$OUTPUT" 'Unknown task part P1'
run diagnostic status.sh --json
assert_eq unresolved "$(jq -r '.changes[] | .invalid_task_parts[] | select(.part=="P1") | .reason' <<< "$OUTPUT")"
run diagnostic status.sh --json --resolve-linked
assert_eq P1 "$(jq -r '.changes[] | .tasks_by_part[]? | .part' <<< "$OUTPUT")"
assert_eq 'P9:unknown' "$(jq -r '.changes[] | .invalid_task_parts[] | .part + ":" + .reason' <<< "$OUTPUT")"
git -C "$worker" show "$worker_head:$record" > "$worker/$record"
run diagnostic status.sh --json --resolve-linked
assert_eq verified "$(jq -r '.multi_repo.status' <<< "$OUTPUT")" "$OUTPUT"
run diagnostic bounds.sh "$change"
assert_eq 0 "$STATUS" "$OUTPUT"
assert_contains "$OUTPUT" N-01
run env PRDKIT_CROSS_REPO_READ_TOKEN=fixture-token bash "$worker/.prdkit/scripts/bash/check-review.sh" \
    --repo "$worker" --json "$change"
assert_eq 3 "$STATUS" "$OUTPUT"
assert_eq verified "$(jq -r '.multi_repo.status' <<< "$OUTPUT")"
git -C "$worker" config remote.origin.url "$(git -C "$worker" config local.fixture-origin)"

it 'root mode keeps removed bounds visible beside proposed replacement bounds'
git -C "$canon" config remote.origin.url https://github.com/kit/canon.git
git -C "$canon" show "$canon_sha:specs/architecture.md" > "$canon/specs/architecture.md"
git -C "$canon" checkout -qb 003-root-change
mkdir -p "$canon/specs/changes"
printf '# Update product\n\n**Tier**: T3\n\n## State\n\n**Step**: review\n' > "$canon/specs/changes/003-root-change.md"
printf '# Product\n\n- **N-02 New non-goal** Stay local.\n' > "$canon/specs/product.md"
git -C "$canon" add -A && git -C "$canon" commit -qm 'edit root canon' || exit 1
run bash "$canon/.prdkit/scripts/bash/check-review.sh" --repo "$canon" --json 003-root-change
assert_eq 3 "$STATUS" "$OUTPUT"
assert_eq root "$(jq -r '.multi_repo.mode' <<< "$OUTPUT")"
assert_eq "$canon_sha" "$(jq -r '.multi_repo.root.sha' <<< "$OUTPUT")"
assert_contains "$(jq -r '.multi_repo.bounds.baseline' <<< "$OUTPUT")" N-01
assert_contains "$(jq -r '.multi_repo.bounds.candidate' <<< "$OUTPUT")" N-02
git -C "$canon" checkout -q product/canon || exit 1

it 'the gate and bounds reader apply the same checked scope across explicit and inferred parts'
scope_arch="$canon/specs/architecture.md"
sed 's/| J-01 | kit\/canon/| J-02 | kit\/canon/' "$scope_arch" > "$canon/scope-arch"
mv "$canon/scope-arch" "$scope_arch"
# shellcheck disable=SC2016 # Literal locator cell.
printf '%s\n' '| P4 New | `specs/parts/part-4.md` | no journeys | kit/linked |' >> "$scope_arch"
printf '\n- **J-02 Remote journey**\n- **J-04 Independent journey**\n\n' >> "$canon/specs/product.md"
for number in 1 2 3 4; do
    printf -- '- **C-0%s Part constraint** Scope: P%s\n' "$number" "$number" >> "$canon/specs/product.md"
done
git -C "$canon" commit -qam 'allocate a new part and scope the bounds' &&
    git --git-dir="$root_git" fetch -q "$canon" +HEAD:refs/heads/product/canon || exit 1
git -C "$worker" config remote.origin.url https://github.com/kit/linked.git
for naming in explicit implicit; do
    for location in local remote new; do
        case "$location" in
            local) part=2; inferred=J-01 ;;
            remote) part=1; inferred=J-02 ;;
            new) part=4; inferred='' ;;
        esac
        for syntax in valid malformed-journey malformed-part; do
            label="$naming/$location/$syntax"
            git -C "$worker" checkout -q --detach "$worker_base" || exit 1
            mkdir -p "$worker/${record%/*}" || exit 1
            header='**Tier**: T1 · **Journeys**: J-04'
            if [ "$naming" = explicit ]; then
                header="$header · **Parts**: P$part"
            elif [ "$location" = remote ]; then
                header='**Tier**: T1 · **Journeys**: J-04, J-02'
            fi
            case "$syntax" in
                malformed-journey) header="${header/J-04/J-04, J-1}"; expected_problem='Malformed Journeys scope' ;;
                malformed-part)
                    if [[ "$header" == *'**Parts**:'* ]]; then header="$header, P2.1.1.1"
                    else header="$header · **Parts**: P2.1.1.1"; fi
                    expected_problem='Malformed Parts scope' ;;
            esac
            printf '# Scoped change\n\n%s\n\n## State\n\n**Step**: review\n' "$header" > "$worker/$record"
            printf '%s\n' "$label" > "$worker/implementation.txt"
            if [ "$location" != remote ]; then
                printf '# P%s Part\n\nChanged part.\n' "$part" > "$worker/specs/parts/part-$part.md"
            fi
            git -C "$worker" add -A && git -C "$worker" commit -qm "$label" || exit 1
            run env PRDKIT_CROSS_REPO_READ_TOKEN=fixture-token bash "$worker/.prdkit/scripts/bash/check-review.sh" \
                --repo "$worker" --json "$change"
            if [ "$syntax" = valid ]; then
                # All valid cases name the independent journey and cover exactly the
                # selected part, regardless of how it enters scope.
                expected_scope="$(printf '%s\n' J-04 "P$part" "$inferred" | awk 'NF' | LC_ALL=C sort | paste -sd ' ' -)"
                assert_eq 3 "$STATUS" "$label: would pass"
                assert_eq "$expected_scope" "$(jq -r '.multi_repo.scope | join(" ")' <<< "$OUTPUT")" "$label: accepted scope"
                for side in baseline candidate; do
                    assert_eq "C-0$part" "$(jq -r --arg side "$side" '.multi_repo.bounds[$side]' <<< "$OUTPUT" | awk '/^- C-/ {print $2}')" "$label: $side constraints"
                done
            else
                assert_eq 1 "$STATUS" "$label: refuses malformed explicit scope"
                assert_contains "$OUTPUT" "$expected_problem" "$label: gate diagnostic"
            fi
            run diagnostic bounds.sh "$change"
            if [ "$syntax" = valid ]; then
                assert_eq 0 "$STATUS" "$label: bounds available"
                assert_eq "C-0$part" "$(awk '/^- C-/ {print $2}' <<< "$OUTPUT")" "$label: reader constraints"
            else
                assert_eq 1 "$STATUS" "$label: bounds refuse malformed scope"
                assert_contains "$OUTPUT" "$expected_problem" "$label: reader diagnostic"
            fi
        done
    done
done
git -C "$worker" checkout -q --detach "$worker_base" || exit 1
mkdir -p "$worker/${record%/*}" || exit 1
printf '# Open scope\n\n**Tier**: T1\n\n## State\n\n**Step**: review\n' > "$worker/$record"
printf '\nA changed part under an open scope.\n' >> "$worker/specs/parts/part-2.md"
git -C "$worker" add -A && git -C "$worker" commit -qm 'change a part with no explicit scope' || exit 1
run diagnostic bounds.sh "$change"
assert_eq 0 "$STATUS" "$OUTPUT"
assert_eq 'C-01 C-02 C-03 C-04' "$(awk '/^- C-/ {print $2}' <<< "$OUTPUT" | paste -sd ' ' -)"
git -C "$worker" checkout -q "$change" &&
    git -C "$worker" config remote.origin.url "$(git -C "$worker" config local.fixture-origin)" &&
    git -C "$canon" checkout -q --detach "$canon_sha" &&
    git --git-dir="$root_git" update-ref refs/heads/product/canon "$canon_sha" || exit 1

it 'a root PR may name its new remote allocation before the remote file lands'
printf '\n- **C-03 Shared constraint** Scope: P3, P5\n' >> "$canon/specs/product.md"
git -C "$canon" commit -qam 'add a root bound referring to the planned allocation' &&
    git -C "$canon" update-ref refs/remotes/origin/product/canon HEAD || exit 1
git -C "$canon" checkout -qb 003-allocation || exit 1
mkdir -p "$canon/specs/changes" || exit 1
printf '# New allocation\n\n**Tier**: T1 · **Parts**: P5\n\n## State\n\n**Step**: review\n' > "$canon/specs/changes/003-allocation.md"
# shellcheck disable=SC2016 # Literal locator cell.
printf '%s\n' '| P5 New | `specs/parts/part-5.md` | no journeys | kit/decoy |' >> "$scope_arch"
git -C "$canon" add -A && git -C "$canon" commit -qm 'declare a new remote allocation' || exit 1
allocation_gate() {
    env PRDKIT_CROSS_REPO_READ_TOKEN=fixture-token bash "$canon/.prdkit/scripts/bash/check-review.sh" \
        --repo "$canon" --json 003-allocation
}
run allocation_gate
assert_eq 3 "$STATUS" "$OUTPUT"
assert_eq '["P5"]' "$(jq -c '.multi_repo.scope' <<< "$OUTPUT")"
assert_contains "$(jq -r '.multi_repo.bounds.baseline' <<< "$OUTPUT")" 'C-03 Shared constraint'
printf '\n- **C-01 Local constraint** Scope: P1\n- **C-02 Unrelated constraint** Scope: P3\n' >> "$canon/specs/product.md"
printf '\nUnstaged root part edit.\n' >> "$canon/specs/parts/part-1.md"
run in_checkout "$canon" bash .prdkit/scripts/bash/bounds.sh 003-allocation
assert_eq 0 "$STATUS" "$OUTPUT"
assert_eq $'C-03\nC-01' "$(awk '/^- C-/ {print $2}' <<< "$OUTPUT")" 'root bounds include the edited part from the local diff'
git -C "$canon" restore -- specs/product.md specs/parts/part-1.md || exit 1
decoy="$GH_STUB_DIR/clones/kit/decoy"
decoy_git="$fixtures/kit/decoy/repo.git"
decoy_base="$(git -C "$decoy" rev-parse HEAD)"
printf '# P5 Part\n' > "$decoy/specs/parts/part-5.md"
git -C "$decoy" add -A && git -C "$decoy" commit -qm 'publish the allocated part' &&
    git --git-dir="$decoy_git" fetch -q "$decoy" +HEAD:refs/heads/main || exit 1
run allocation_gate
assert_eq 3 "$STATUS" "$OUTPUT"
printf 'contents/specs/parts/part-5.md\n' > "$GH_STUB_DIR/failing-route"
run allocation_gate
assert_eq 1 "$STATUS" 'an existing remote file must still be readable'
assert_eq unavailable "$(jq -r '.multi_repo.status' <<< "$OUTPUT")"
rm "$GH_STUB_DIR/failing-route"
git -C "$decoy" checkout -q --detach "$decoy_base" &&
    git --git-dir="$decoy_git" update-ref refs/heads/main "$decoy_base" &&
    git -C "$canon" checkout -q --detach "$canon_sha" &&
    git -C "$canon" update-ref refs/remotes/origin/product/canon "$canon_sha" || exit 1

it 'explicit three-level tooling ancestry is resolved through each owning repository'
open_head="$worker_head"
decoy="$GH_STUB_DIR/clones/kit/decoy"
decoy_git="$fixtures/kit/decoy/repo.git"
decoy_base="$(git -C "$decoy" rev-parse HEAD)"
git -C "$canon" show "$canon_sha:specs/architecture.md" > "$canon/specs/architecture.md"
# shellcheck disable=SC2016 # Literal locator cells.
printf '%s\n' '| P1.1 Area | `specs/parts/J-99.md` | no journeys | kit/decoy |' \
    '| P1.1.1 Runner | `specs/parts/J-98.md` | no journeys | kit/linked |' >> "$canon/specs/architecture.md"
git -C "$canon" commit -qam 'allocate a cross-repository hierarchy' &&
    git --git-dir="$root_git" fetch -q "$canon" +HEAD:refs/heads/product/canon || exit 1
printf '# P1.1 Area\n\n**Parent**: P1\n' > "$decoy/specs/parts/J-99.md"
git -C "$decoy" add -A && git -C "$decoy" commit -qm 'publish the intermediate part' &&
    git --git-dir="$decoy_git" fetch -q "$decoy" +HEAD:refs/heads/main || exit 1
git -C "$worker" checkout -qb topology-ancestry || exit 1
printf '# Linked delivery\n\n**Tier**: T1 · **Parts**: P1.1.1\n\n## State\n\n**Step**: review\n' > "$worker/$record"
printf '# P1.1.1 Runner\n\n**Parent**: P1.1\n\n**Kind**: tooling\n\n- **P1.1.1.B-07 Runs**\n' > "$worker/specs/parts/J-98.md"
git -C "$worker" add -A && git -C "$worker" commit -qm 'implement the tooling part' || exit 1
ancestry_head="$(git -C "$worker" rev-parse HEAD)"
worker_head="$ancestry_head"
seed_review kit/linked '{"state":"APPROVED"}' SUCCESS || exit 1
run gate --json
assert_eq 0 "$STATUS" "$OUTPUT"
assert_eq '["J-01","P1.1.1","P2"]' "$(jq -c '.multi_repo.scope' <<< "$OUTPUT")" 'only the owned edit, not the file locator, adds a journey'
assert_eq 1 "$(awk -F '\t' '$1=="kit/decoy" && $3=="specs/parts/J-99.md" {n++} END {print n+0}' "$GH_STUB_DIR/file-reads")"
for invalid in wrong-parent bad-kind depth-four shadow wrong-owner; do
    git -C "$worker" checkout -q --detach "$ancestry_head" || exit 1
    case "$invalid" in
        wrong-parent) printf '# P1.1.1 Runner\n\n**Parent**: P9\n' > "$worker/specs/parts/J-98.md" ;;
        bad-kind) printf '# P1.1.1 Runner\n\n**Parent**: P1.1\n\n**Kind**: application\n' > "$worker/specs/parts/J-98.md" ;;
        depth-four) printf '# P1.1.1.1 Runner\n\n**Parent**: P1.1.1\n' > "$worker/specs/parts/J-98.md" ;;
        shadow) printf '# Substitute product\n' > "$worker/specs/SPEC.md" ;;
        wrong-owner) printf '# P1 Root part\n' > "$worker/specs/parts/part-1.md" ;;
    esac
    git -C "$worker" add -A && git -C "$worker" commit -qm "$invalid" || exit 1
    worker_head="$(git -C "$worker" rev-parse HEAD)"
    seed_review kit/linked '{"state":"APPROVED"}' SUCCESS || exit 1
    run gate --json
    assert_eq 1 "$STATUS" "$invalid: $OUTPUT"
    assert_eq unavailable "$(jq -r '.multi_repo.status' <<< "$OUTPUT")" "$invalid"
done
git -C "$worker" checkout -q "$change" &&
    git --git-dir="$root_git" update-ref refs/heads/product/canon "$canon_sha" &&
    git --git-dir="$decoy_git" update-ref refs/heads/main "$decoy_base" || exit 1
worker_head="$open_head"

it 'the all-PR launcher uses the trusted selector and validates composite evidence'
launcher="$GH_STUB_DIR/launcher"
event="$GH_STUB_DIR/event.json"
real_git="$(command -v git)"
ln -s "$(command -v python3)" "$GH_STUB_DIR/trusted-bin/python3"
# shellcheck disable=SC2016 # Write fixture script with literal positional arguments.
{
    printf '#!/bin/bash\n'
    printf '%s\n' 'args=(); for arg in "$@"; do case "$arg" in'
    printf 'https://github.com/kit/linked.git) arg=%q ;;\n' "$fixtures/kit/linked/repo.git"
    printf '%s\n' 'esac; args+=("$arg"); done'
    printf 'exec %q -c protocol.file.allow=always "${args[@]}"\n' "$real_git"
} > "$GH_STUB_DIR/trusted-bin/git"
chmod +x "$GH_STUB_DIR/trusted-bin/git"
sed "s|^PATH=.*|PATH=$GH_STUB_DIR/trusted-bin:/usr/bin:/bin:/usr/sbin:/sbin:/usr/local/bin:/opt/homebrew/bin|" \
    "$PK_ROOT/scripts/check-pr-review.sh" > "$launcher"
launch() {
    git -C "$worker" update-ref "refs/pull/$pr/head" "$worker_head" &&
        git --git-dir="$fixtures/kit/linked/repo.git" fetch -q "$worker" "+refs/pull/$pr/head:refs/pull/$pr/head" &&
        seed_review kit/linked '{"state":"APPROVED"}' SUCCESS &&
        jq -n --argjson pr "$pr" --slurpfile record "$fixtures/kit/linked/pulls/$pr.json" \
            '{action:"synchronize",number:$pr,repository:{id:42,full_name:"kit/linked"},pull_request:$record[0]}' > "$event" || return 2
    env -i GH_TOKEN=receiving-token PRDKIT_CROSS_REPO_READ_TOKEN=fixture-token GITHUB_EVENT_NAME=pull_request \
        GITHUB_REPOSITORY=kit/linked GITHUB_REPOSITORY_ID=42 /bin/bash "$launcher" \
        --repository kit/linked --event "$event" --policy-ref main
}
run launch
assert_eq 0 "$STATUS" "$OUTPUT"
assert_eq verified "$(jq -r '.native.multi_repo.status' <<< "$OUTPUT")"

it 'the launcher selects a declared external carrier and refuses a competing or edited declaration'
saved_change="$change"; saved_head="$worker_head"
source_state specified || exit 1
git -C "$worker" checkout -q carrier-delivery || exit 1
change=carrier-delivery; worker_head="$carrier_head"; pr_body='Change: kit/canon:3'
: > "$GH_STUB_DIR/requests"
run launch
assert_eq 0 "$STATUS" "$OUTPUT"
assert_eq 'kit/canon:3 kit/canon:3 verified' \
    "$(jq -r '.native | [.change,.multi_repo.carrier.locator,.multi_repo.status] | join(" ")' <<< "$OUTPUT")"
live_pr="$fixtures/kit/linked/pulls/$pr"
jq '.body = "Delivers the linked part."' "$live_pr.json" > "$live_pr.next.json" &&
    printf '%s\n' "$(($(grep -c "repos/kit/linked/pulls/$pr\$" "$GH_STUB_DIR/requests") - 1))" > "$live_pr.keep" || exit 1
run launch
assert_eq 1 "$STATUS" "$OUTPUT"
assert_eq 'binding context-moved' "$(tail -n 1 <<< "$OUTPUT" | jq -r '.error | "\(.stage) \(.code)"')"
rm "$live_pr.next.json" "$live_pr.keep" "$live_pr.served"
pr_body='Change: kit/canon:03'
run launch
assert_eq 1 "$STATUS" "$OUTPUT"
assert_eq 'select carrier-declaration' "$(tail -n 1 <<< "$OUTPUT" | jq -r '.error | "\(.stage) \(.code)"')"
carrier_record=specs/changes/export-csv-k4m.md source_state specified || exit 1
pr_body='Change: kit/canon:export-csv-k4m'
run launch
assert_eq 0 "$STATUS" "$OUTPUT"
assert_eq 'kit/canon:export-csv-k4m specs/changes/export-csv-k4m.md' \
    "$(jq -r '.native | [.change,.multi_repo.carrier.record] | join(" ")' <<< "$OUTPUT")"
git -C "$worker" checkout -q "$saved_change" || exit 1
change="$saved_change"; worker_head="$saved_head"; pr_body='Change: kit/canon:3'
run launch
assert_eq 1 "$STATUS" "$OUTPUT"
assert_eq 'select competing-carrier' "$(tail -n 1 <<< "$OUTPUT" | jq -r '.error | "\(.stage) \(.code)"')"
unset pr_body
source_state missing || exit 1

it 'candidate topology changes do not become policy'
open_head="$worker_head"
git -C "$worker" checkout -qb topology-proposal
sed 's/^spec-root:.*/spec-root: self/' "$worker/.prdkit/.manifest" > "$worker/manifest.new"
mv "$worker/manifest.new" "$worker/.prdkit/.manifest"
git -C "$worker" add .prdkit/.manifest && git -C "$worker" commit -qm 'propose a different selector' || exit 1
worker_head="$(git -C "$worker" rev-parse HEAD)"
run launch
assert_eq 0 "$STATUS" "$OUTPUT"
assert_eq linked "$(jq -r '.native.multi_repo.mode' <<< "$OUTPUT")"
git -C "$worker" checkout -q "$change" || exit 1
worker_head="$open_head"

it 'an enabled selector refuses a missing or outdated Python runtime'
mv "$GH_STUB_DIR/trusted-bin/python3" "$GH_STUB_DIR/trusted-bin/real-python3"
printf '#!/bin/sh\nexit 127\n' > "$GH_STUB_DIR/trusted-bin/python3"
chmod +x "$GH_STUB_DIR/trusted-bin/python3"
run launch
assert_eq 1 "$STATUS" "$OUTPUT"
assert_contains "$OUTPUT" 'Python 3.11 or newer'
rm "$GH_STUB_DIR/trusted-bin/python3"
mv "$GH_STUB_DIR/trusted-bin/real-python3" "$GH_STUB_DIR/trusted-bin/python3"

it 'an inline close uses the receiving repository pre-close scope and local history'
mkdir -p "$worker/.prdkit/history/log"
git -C "$worker" rm -q "$record"
printf -- '- 2026-01-01 %s: linked delivery\n' "$change" > "$worker/.prdkit/history/log/$change.md"
git -C "$worker" add -A && git -C "$worker" commit -qm close || exit 1
worker_head="$(git -C "$worker" rev-parse HEAD)"
run launch
assert_eq 0 "$STATUS" "$OUTPUT"
assert_eq P2 "$(jq -r '.native.multi_repo.owned_scope[]?' <<< "$OUTPUT")"
assert_eq "$worker_head^" "$(jq -r '.native.record_at' <<< "$OUTPUT")"
assert_eq "$canon_sha" "$(git --git-dir="$root_git" rev-parse HEAD)"
assert_eq '' "$(git --git-dir="$root_git" ls-tree -r --name-only HEAD -- specs/changes .prdkit/history/log)"

it 'a queue member keeps the linked spec verdict and the local head-bound approval'
cp "$PK_ROOT/scripts/merge_queue.py" "$GH_STUB_DIR/merge_queue.py" || exit 1
cp "$PK_ROOT/scripts/review_merge_equivalence.py" "$GH_STUB_DIR/" || exit 1
queue_launcher="$launcher"
if [ -n "${TEST_MERGE_QUEUE_BASELINE:-}" ]; then
    queue_launcher="$GH_STUB_DIR/baseline-launcher"
    sed "s|^PATH=.*|PATH=$GH_STUB_DIR/trusted-bin:/usr/bin:/bin:/usr/sbin:/sbin:/usr/local/bin:/opt/homebrew/bin|" \
        "$TEST_MERGE_QUEUE_BASELINE" > "$queue_launcher" || exit 1
fi
queue_ref="refs/heads/gh-readonly-queue/main/pr-$pr-abcd"
group="$(git -C "$worker" commit-tree "$worker_head^{tree}" -p "$worker_base" -p "$worker_head" -m 'queue merge')" || exit 1
git -C "$worker" update-ref "$queue_ref" "$group" &&
    git --git-dir="$fixtures/kit/linked/repo.git" fetch -q "$worker" "$queue_ref:$queue_ref" || exit 1
for repo in kit/linked kit/decoy; do
    seed_review "$repo" '{"state":"APPROVED","fullDatabaseId":"1101"}' SUCCESS || exit 1
    source_pr="$fixtures/$repo/pulls/$pr.json"
    jq --arg node "pr-$repo-$pr" '. + {node_id:$node,merged:false,draft:false}' "$source_pr" > "$source_pr.next" &&
        mv "$source_pr.next" "$source_pr" &&
        fx_queue_snapshot "$repo" main before "$pr" || exit 1
done
jq -n --arg ref "$queue_ref" --arg g "$group" --arg base "$worker_base" '
    {action:"checks_requested",repository:{id:42,full_name:"kit/linked"},
     merge_group:{base_ref:"refs/heads/main",base_sha:$base,head_ref:$ref,head_sha:$g}}' > "$event"
: > "$GH_STUB_DIR/requests"
run env -i GH_TOKEN=receiving-token PRDKIT_CROSS_REPO_READ_TOKEN=fixture-token GITHUB_EVENT_NAME=merge_group \
    GITHUB_REPOSITORY=kit/linked GITHUB_REPOSITORY_ID=42 GITHUB_SHA="$group" GITHUB_REF="$queue_ref" \
    /bin/bash "$queue_launcher" --repository kit/linked --event "$event" --policy-ref main
assert_eq 0 "$STATUS" "$OUTPUT"
assert_eq "kit/canon $worker_head 1101" "$(printf '%s\n' "$OUTPUT" | jq -Rr 'fromjson? | .group.members[0] |
    [.native.multi_repo.root.repository,.native.head,.native.reviews[0].review] | join(" ")')"
assert_eq $'queue repo=kit/linked branch=main snapshot=before cursor=first\nqueue repo=kit/linked branch=main snapshot=after cursor=first' \
    "$(grep '^queue repo=' "$GH_STUB_DIR/requests")"
assert_not_contains "$(cat "$GH_STUB_DIR/requests")" 'kit/decoy' 'queue membership never queries the colliding repository'

it 'a queue member that declares an external carrier refuses with a stable code'
member_pr="$fixtures/kit/linked/pulls/$pr.json"
cp "$member_pr" "$GH_STUB_DIR/member-pr.json" || exit 1
for body in 'Change: kit/canon:3' 'Change: kit/canon:03' 'Change: kit/canon:export-csv-k4m'; do
    jq --arg body "$body" '.body = $body' "$GH_STUB_DIR/member-pr.json" > "$member_pr" || exit 1
    run env -i GH_TOKEN=receiving-token PRDKIT_CROSS_REPO_READ_TOKEN=fixture-token GITHUB_EVENT_NAME=merge_group \
        GITHUB_REPOSITORY=kit/linked GITHUB_REPOSITORY_ID=42 GITHUB_SHA="$group" GITHUB_REF="$queue_ref" \
        /bin/bash "$queue_launcher" --repository kit/linked --event "$event" --policy-ref main
    assert_eq 1 "$STATUS" "$body: $OUTPUT"
    assert_eq 'select external-carrier' "$(tail -n 1 <<< "$OUTPUT" | jq -r '.error | "\(.stage) \(.code)"')" "$body"
done
cp "$GH_STUB_DIR/member-pr.json" "$member_pr" || exit 1

it 'a selector at H cannot activate topology when the trusted manifest has no marker'
full_base="$worker_base"
git -C "$worker" checkout -q main || exit 1
sed '/^spec-root:/d' "$worker/.prdkit/.manifest" > "$worker/manifest.new"
mv "$worker/manifest.new" "$worker/.prdkit/.manifest"
git -C "$worker" add .prdkit/.manifest && git -C "$worker" commit -qm 'no trusted selector' &&
    git -C "$fixtures/kit/linked/repo.git" fetch -q "$worker" +refs/heads/main:refs/heads/main || exit 1
worker_base="$(git -C "$worker" rev-parse HEAD)"
root_requests="$(grep -c 'repos/kit/canon' "$GH_STUB_DIR/requests")"
run launch
assert_eq 0 "$STATUS" "$OUTPUT"
assert_eq false "$(jq '.native | has("multi_repo")' <<< "$OUTPUT")"
assert_eq "$root_requests" "$(grep -c 'repos/kit/canon' "$GH_STUB_DIR/requests")"
tracked_main="$(git -C "$worker" rev-parse refs/remotes/origin/main)" &&
    git -C "$worker" update-ref refs/remotes/origin/main "$worker_base" || exit 1
run env PRDKIT_CROSS_REPO_READ_TOKEN=fixture-token bash "$worker/.prdkit/scripts/bash/check-review.sh" \
    --repo "$worker" --pr "https://github.com/kit/linked/pull/$pr" --json kit/canon:3
assert_eq 2 "$STATUS" "$OUTPUT"
assert_eq 'Expected a change id such as 004-export-csv (got: kit/canon:3); pass it explicitly' "$OUTPUT" \
    'without a committed spec-root an external carrier is not a change id'
git -C "$worker" update-ref refs/remotes/origin/main "$tracked_main" || exit 1
git -C "$worker" show "$full_base:.prdkit/.manifest" > "$worker/.prdkit/.manifest"

it 'HEAD cannot supply a missing trusted topology helper'
git -C "$worker" add .prdkit/.manifest && git -C "$worker" rm -q --ignore-unmatch .prdkit/scripts/bash/spec_topology.py &&
    git -C "$worker" commit -qm 'incomplete policy closure' &&
    git -C "$fixtures/kit/linked/repo.git" fetch -q "$worker" +refs/heads/main:refs/heads/main || exit 1
worker_base="$(git -C "$worker" rev-parse HEAD)"
run launch
assert_eq 1 "$STATUS" "$OUTPUT"
assert_eq closure "$(tail -n 1 <<< "$OUTPUT" | jq -r '.error.code')"

it 'bounded delivery uses the receiving target and requires verified topology'
parent_record=specs/changes/004-decision.md
change=005-delivery
record="specs/changes/$change.md"
git -C "$worker" checkout -q --detach "$full_base" || exit 1
mkdir -p "$worker/${record%/*}" || exit 1
cat > "$worker/$parent_record" <<'MD'
# Change: Linked decision

**Tier**: T3

## Bounds
- Delivery paths: ["implementation.txt", "specs/parts/part-2.md"]

## Stays owner
- Changes to the product promise.

## Escalate if
- The product promise needs to change.

## Tasks
- [ ] T001 Deliver the linked behavior.

## State
**Step**: specified
**Feature status**: pending
MD
printf '%s\n' '- review-layer-floors: on' >> "$worker/.prdkit/memory/config.md"
git -C "$worker" add -A && git -C "$worker" commit -qm 'approve the receiving decision' || exit 1
worker_base="$(git -C "$worker" rev-parse HEAD)"
git -C "$worker" update-ref refs/heads/main "$worker_base" &&
    git -C "$worker" update-ref refs/remotes/origin/main "$worker_base" &&
    git --git-dir="$fixtures/kit/linked/repo.git" fetch -q "$worker" +refs/heads/main:refs/heads/main &&
    git -C "$worker" checkout -qb "$change" || exit 1
cat > "$worker/$record" <<'MD'
# Change: Deliver linked behavior

**Tier**: T1 · **Parts**: P2
**Implements**: specs/changes/004-decision.md#Tasks T001

## State
**Step**: review
MD
sed '/^- \[ \] T001 /d; s/^\*\*Feature status\*\*: pending$/**Feature status**: complete/' \
    "$worker/$parent_record" > "$worker/progress"
mv "$worker/progress" "$worker/$parent_record"
printf 'linked behavior\n' > "$worker/implementation.txt"
printf '\nMore part details.\n' >> "$worker/specs/parts/part-2.md"
git -C "$worker" add -A && git -C "$worker" commit -qm 'deliver the receiving task' || exit 1
worker_head="$(git -C "$worker" rev-parse HEAD)"
: > "$GH_STUB_DIR/file-reads"
run launch
assert_eq 0 "$STATUS" "$OUTPUT"
assert_eq "verified T1 verified $worker_base" "$(jq -r \
    '.native | [.multi_repo.status,.tier,.decision_delivery.status,.decision_delivery.target] | join(" ")' <<< "$OUTPUT")"
assert_eq '' "$(awk -F '\t' -v path="$parent_record" '$3 == path' "$GH_STUB_DIR/file-reads")"
printf '%s\n' 'contents/specs/product.md' > "$GH_STUB_DIR/failing-route"
run gate --json
assert_eq 1 "$STATUS" "$OUTPUT"
assert_eq 'unavailable T3 false' "$(jq -r \
    '[.multi_repo.status,.tier,has("decision_delivery")] | join(" ")' <<< "$OUTPUT")"
rm "$GH_STUB_DIR/failing-route"
jq -cn --arg sha "$worker_base" '{ref:"refs/heads/product/canon",object:{type:"commit",sha:$sha}}' \
    > "$GH_STUB_DIR/move-default"
run gate --json
assert_eq 1 "$STATUS" "$OUTPUT"
assert_contains "$OUTPUT" "default branch or commit moved"
assert_eq 'unavailable T3 false' "$(jq -r \
    '[.multi_repo.status,.tier,has("decision_delivery")] | join(" ")' <<< "$OUTPUT")"
assert_unresolved_tier
rm "$GH_STUB_DIR/move-default" "$GH_STUB_DIR/first-bind"

it 'a code change in two repositories: the record merges with the first root PR and the linked PR passes'
fx_repo_set --topology acme/root=missing acme/app=missing || exit 1
ride_root="$GH_STUB_DIR/clones/acme/root"; ride_app="$GH_STUB_DIR/clones/acme/app"
ride_root_git="$fixtures/acme/root/repo.git"; ride_app_git="$fixtures/acme/app/repo.git"
ride_bin="$GH_STUB_DIR/ride-bin"
mkdir "$ride_bin" || exit 1
{
    printf '#!/bin/bash\nexport GH_STUB_DIR=%q\n' "$GH_STUB_DIR"
    printf 'if [ -f %q ]; then read -r GH_STUB_FAIL < %q; export GH_STUB_FAIL; fi\n' \
        "$GH_STUB_DIR/ride-failing-route" "$GH_STUB_DIR/ride-failing-route"
    # shellcheck disable=SC2016 # Literal variables in the fixture transport script.
    printf '%s\n' 'if [ -n "${PRDKIT_CROSS_REPO_READ_TOKEN:-}" ]; then exit 71; fi'
    # shellcheck disable=SC2016
    printf '%s\n' 'if [[ "$*" == *" repos/acme/"* ]] && [ "${GH_TOKEN:-}" = fixture-token ]; then
    [[ "$*" == *"--hostname github.com"* ]] || exit 72
elif [ "${GH_TOKEN:-}" = fixture-token ]; then
    exit 73
fi'
    printf 'exec %q "$@"\n' "$GH_STUB_DIR/bin/gh"
} > "$ride_bin/gh"
chmod +x "$ride_bin/gh"
ride_in() { # repo command [args]: run a fixture helper against that repository's stub state
    local GH_STUB_DIR="$fixtures/$1"
    shift
    "$@"
}
ride_pr() { # repo number head branch base-sha [JSON overrides]: the PR's live record
    local GH_STUB_DIR="$fixtures/$1" id ref=main overrides="${6:-}"
    [ -n "$overrides" ] || overrides='{}'
    [ "$1" != acme/root ] || ref=product/canon
    id="$(cat "$GH_STUB_DIR/id")" || return 1
    mkdir -p "$GH_STUB_DIR/pulls" "$GH_STUB_DIR/reviews" "$GH_STUB_DIR/check-suites" || return 1
    fx_pr "$2" "$3" "$(jq -cn --arg repo "$1" --argjson id "$id" --arg branch "$4" --arg base "$5" \
        --arg ref "$ref" --argjson overrides "$overrides" '
        {head:{ref:$branch,repo:{id:$id,full_name:$repo}},
         base:{ref:$ref,sha:$base,repo:{id:$id,full_name:$repo}},merged:false} * $overrides')"
}
ride_terminal() { # repo number merged|closed|open
    local file="$fixtures/$1/pulls/$2.json"
    case "$3" in
        merged) jq '. + {state:"closed",merged:true,merged_at:"2026-01-04T00:00:00Z"}' "$file" ;;
        closed) jq '. + {state:"closed",merged:false,merged_at:null}' "$file" ;;
        open) jq '. + {state:"open",merged:false,merged_at:null}' "$file" ;;
    esac > "$file.next" && mv "$file.next" "$file"
}
ride_approve() { # repo number: one publisher approval and a passing check on the PR's current head
    local publisher="$GH_STUB_DIR/publisher.json" GH_STUB_DIR="$fixtures/$1" head
    cp "$publisher" "$GH_STUB_DIR/publisher.json" || return 1
    head="$(jq -r .head.sha "$GH_STUB_DIR/pulls/$2.json")" || return 1
    printf '{}\n' > "$GH_STUB_DIR/check-suites/$head.json"
    fx_review "$2" 'review fixture' '{"state":"APPROVED"}' &&
        fx_check_run "$head" "${1//\//-}-$head" 321 100 'Review fixture' COMPLETED SUCCESS
}
ride_gate() { # repo checkout PR change
    run env PATH="$ride_bin:$PATH" PRDKIT_CROSS_REPO_READ_TOKEN=fixture-token \
        bash "$2/.prdkit/scripts/bash/check-review.sh" --repo "$2" --pr "https://github.com/$1/pull/$3" --json "$4"
}
ride_root_base="$(git -C "$ride_root" rev-parse HEAD)" || exit 1
git -C "$ride_root" checkout -qb 003-shared &&
    mkdir -p "$ride_root/specs/changes" &&
    printf '# Change: Shared delivery\n\n%s\n\n## Tasks\n\n%s\n%s\n\n## State\n\n**Step**: specified\n' \
        '**Opened**: 2026-01-01 · **Tier**: T1 · **Parts**: P1, P2 · **Delivery**: cross-repo · **Lenses**: none' \
        '- [ ] (P2) T001 Deliver the app part — PR: https://github.com/acme/app/pull/21' \
        '- [ ] (P1) T002 Deliver the root follow-up — PR: https://github.com/acme/root/pull/19' \
        > "$ride_root/specs/changes/003-shared.md" &&
    printf 'root code\n' > "$ride_root/implementation.txt" &&
    git -C "$ride_root" add -A && git -C "$ride_root" commit -qm 'shared record and root code' || exit 1
ride_head="$(git -C "$ride_root" rev-parse HEAD)"
ride_pr acme/root 17 "$ride_head" 003-shared "$ride_root_base" && ride_approve acme/root 17 || exit 1
ride_gate acme/root "$ride_root" 17 003-shared
assert_eq 0 "$STATUS" "first root PR: $OUTPUT"
git --git-dir="$ride_root_git" fetch -q "$ride_root" +003-shared:refs/heads/product/canon &&
    git -C "$ride_root" fetch -q origin && ride_terminal acme/root 17 merged || exit 1
ride_app_base="$(git -C "$ride_app" rev-parse HEAD)" || exit 1
git -C "$ride_app" checkout -qb app-delivery &&
    printf 'app code\n' > "$ride_app/implementation.txt" &&
    git -C "$ride_app" add -A && git -C "$ride_app" commit -qm 'app code' || exit 1
ride_pr acme/app 21 "$(git -C "$ride_app" rev-parse HEAD)" app-delivery "$ride_app_base" \
    '{"body":"Delivers the app part.\nChange: acme/root:3"}' && ride_approve acme/app 21 || exit 1
ride_gate acme/app "$ride_app" 21 acme/root:3
assert_eq 0 "$STATUS" "linked PR: $OUTPUT"
assert_eq 'acme/root:3 T001' "$(jq -r '.multi_repo.carrier | [.locator,(.receiving.tasks|join(","))] | join(" ")' <<< "$OUTPUT")"
git --git-dir="$ride_app_git" fetch -q "$ride_app" +app-delivery:refs/heads/main &&
    ride_terminal acme/app 21 merged || exit 1

it 'status and doctor report the distributed record as not checked, not ready, then ready to close'
fx_origin "$ride_root" github || exit 1
ride_diag() ( cd "$ride_root" && PATH="$ride_bin:$PATH" PRDKIT_CROSS_REPO_READ_TOKEN=fixture-token bash ".prdkit/scripts/bash/$1" "${@:2}" )
run ride_diag status.sh
assert_contains "$OUTPUT" 'ride-along close 003-shared: distributed record; terminal state not checked (use --resolve-linked)'
ride_pr acme/root 19 1111111111111111111111111111111111111111 root-follow-up "$ride_root_base" || exit 1
run ride_diag status.sh --resolve-linked
assert_contains "$OUTPUT" 'ride-along close 003-shared: not ready to close (acme/root#19 is open)'
ride_terminal acme/root 19 closed || exit 1
run ride_diag status.sh --resolve-linked --json
assert_eq not-ready "$(jq -r '.multi_repo.closes[0].state' <<< "$OUTPUT")" "$OUTPUT"
ride_in acme/root fx_comment 19 1003 $'Not needed after all.\nDrops: acme/root:19 T002' || exit 1
run ride_diag status.sh --resolve-linked --json
assert_eq ready "$(jq -r '.multi_repo.closes[0].state' <<< "$OUTPUT")" "$OUTPUT"
run ride_diag doctor.sh --resolve-linked --strict
assert_contains "$OUTPUT" 'ride-along close 003-shared: ready to close — include in the next PR (acme/app#21 merged, acme/root#19 dropped T002)'
fx_origin "$ride_root" fixture || exit 1

it 'the close rides along with the next root PR for another change'
git -C "$ride_root" checkout -q -b 004-next origin/product/canon &&
    printf '# Change: Next\n\n**Tier**: T1 · **Parts**: P1\n\n## State\n\n**Step**: review\n' \
        > "$ride_root/specs/changes/004-next.md" &&
    printf 'next root code\n' > "$ride_root/implementation.txt" &&
    git -C "$ride_root" add -A && git -C "$ride_root" commit -qm 'next root change' || exit 1
ride_carrier_base="$(git -C "$ride_root" rev-parse origin/product/canon)"
ride_reviewed="$(git -C "$ride_root" rev-parse HEAD)"
ride_pr acme/root 18 "$ride_reviewed" 004-next "$ride_carrier_base" && ride_approve acme/root 18 || exit 1
ride_gate acme/root "$ride_root" 18 004-next
assert_eq 0 "$STATUS" "the carrier passes before the close: $OUTPUT"
fx_origin "$ride_root" github || exit 1
run ride_diag close-change.sh --ride-along --pr https://github.com/acme/root/pull/18 \
    --date 2026-01-05 003-shared 'Shared delivery — T001, T002 — complete — acme/root#18'
fx_origin "$ride_root" fixture || exit 1
assert_eq 0 "$STATUS" "$OUTPUT"
assert_contains "$OUTPUT" 'riding along with 004-next'
ride_closed="$(git -C "$ride_root" rev-parse HEAD)"
ride_pr acme/root 18 "$ride_closed" 004-next "$ride_carrier_base" || exit 1
ride_gate acme/root "$ride_root" 18 004-next
assert_eq 1 "$STATUS" "earlier approvals do not carry: $OUTPUT"
ride_approve acme/root 18 || exit 1
ride_gate acme/root "$ride_root" 18 004-next
assert_eq 0 "$STATUS" "valid ride-along close: $OUTPUT"
assert_eq '003-shared T1 merged,dropped' "$(jq -r '.multi_repo.closes[0] | [.change,.tier,([.prs[].state]|join(","))] | join(" ")' <<< "$OUTPUT")"

it 'a distributed close retains its commit and terminal PR evidence after a default-branch sync'
git -C "$ride_root" checkout -qb canon-sync "$ride_carrier_base" || exit 1
printf 'Unrelated default change.\n' > "$ride_root/default-sync.txt"
git -C "$ride_root" add default-sync.txt && git -C "$ride_root" commit -qm 'Unrelated default change' || exit 1
ride_sync_base="$(git -C "$ride_root" rev-parse HEAD)"
git --git-dir="$ride_root_git" fetch -q "$ride_root" canon-sync:refs/heads/product/canon &&
    git -C "$ride_root" fetch -q origin && git -C "$ride_root" checkout -q 004-next &&
    git -C "$ride_root" merge -q --no-ff -m 'Sync the default branch' origin/product/canon || exit 1
ride_pr acme/root 18 "$(git -C "$ride_root" rev-parse HEAD)" 004-next "$ride_sync_base" &&
    ride_approve acme/root 18 || exit 1
ride_gate acme/root "$ride_root" 18 004-next
assert_eq 0 "$STATUS" "valid distributed close after the sync: $OUTPUT"
assert_eq "$ride_closed merged,dropped" "$(jq -r '.multi_repo.closes[0] | [.commit,([.prs[].state]|join(","))] | join(" ")' <<< "$OUTPUT")"
git --git-dir="$ride_root_git" update-ref refs/heads/product/canon "$ride_carrier_base" &&
    git -C "$ride_root" fetch -q origin || exit 1

it 'a ride-along close refuses without verified terminal evidence; the carrier alone still passes'
ride_record=specs/changes/003-shared.md; ride_log=.prdkit/history/log/003-shared.md
ride_comments="$fixtures/acme/root/comments/19.json"
cp "$ride_comments" "$GH_STUB_DIR/ride-comments.json" || exit 1
ride_at() { # commit: PR 18 at that head with fresh approvals, checked out on 004-next
    git -C "$ride_root" checkout -q -B 004-next "$1" &&
        ride_pr acme/root 18 "$1" 004-next "$ride_carrier_base" && ride_approve acme/root 18
}
ride_refuses() { # commit label expected-problem: refused at its approved head; the carrier alone passes
    ride_at "$1" || exit 1
    ride_gate acme/root "$ride_root" 18 004-next
    assert_eq 1 "$STATUS" "$2: $OUTPUT"
    assert_contains "$OUTPUT" "$3" "$2"
    ride_at "$ride_reviewed" || exit 1
    ride_gate acme/root "$ride_root" 18 004-next
    assert_eq 0 "$STATUS" "$2, without the close: $OUTPUT"
}
ride_terminal acme/app 21 open || exit 1
ride_refuses "$ride_closed" 'an open linked PR' 'Ride-along close 003-shared: not ready to close: acme/app#21 is open'
ride_terminal acme/app 21 merged || exit 1
printf '[]\n' > "$ride_comments"
ride_refuses "$ride_closed" 'a closed PR without drops' "acme/root#19 is closed unmerged without an owner's Drops: line for T002"
ride_in acme/root fx_comment 19 1004 'Drops: acme/root:19 T002' || exit 1
ride_refuses "$ride_closed" 'a drop by a non-owner' "acme/root#19 is closed unmerged without an owner's Drops: line for T002"
cp "$GH_STUB_DIR/ride-comments.json" "$ride_comments" && mkdir -p "$fixtures/acme/root/comments/edited" &&
    jq '.[0] | .body = "Drops: acme/root:19 T002"' "$ride_comments" > "$fixtures/acme/root/comments/edited/5001.json" || exit 1
ride_refuses "$ride_closed" 'a drop comment that moves' 'acme/root#19: drop evidence comment 5001 moved'
rm -r "$fixtures/acme/root/comments/edited"
ride_moving="$fixtures/acme/root/pulls/19"
jq '. + {state:"open"}' "$ride_moving.json" > "$ride_moving.next.json" && printf '1\n' > "$ride_moving.keep" || exit 1
ride_refuses "$ride_closed" 'a dropped PR that reopens' 'acme/root#19: the pull request state moved'
rm "$ride_moving.next.json" "$ride_moving.keep" "$ride_moving.served"
printf '%s\n' 'issues/19/comments?per_page=100' > "$GH_STUB_DIR/ride-failing-route"
ride_refuses "$ride_closed" 'unreadable drop evidence' 'acme/root: Required read unavailable'
rm "$GH_STUB_DIR/ride-failing-route"

it 'close-change.sh refuses a ride-along that is not ready or runs on the record branch'
ride_terminal acme/app 21 open || exit 1
git -C "$ride_root" checkout -q -B 004-next "$ride_reviewed" && fx_origin "$ride_root" github || exit 1
run ride_diag close-change.sh --ride-along --pr https://github.com/acme/root/pull/18 \
    --date 2026-01-05 003-shared 'Shared delivery — complete'
assert_eq 1 "$STATUS" "$OUTPUT"
assert_contains "$OUTPUT" 'cannot ride along: 003-shared: not ready to close (acme/app#21 is open).'
assert_eq "$ride_reviewed" "$(git -C "$ride_root" rev-parse HEAD)" 'a refused ride-along commits nothing'
ride_terminal acme/app 21 merged || exit 1
git -C "$ride_root" checkout -q -B 003-shared origin/product/canon || exit 1
run ride_diag close-change.sh --ride-along --pr https://github.com/acme/root/pull/22 \
    --date 2026-01-05 003-shared 'Shared delivery — complete'
assert_eq 1 "$STATUS" "$OUTPUT"
assert_contains "$OUTPUT" 'never on a branch named after 003-shared'
fx_origin "$ride_root" fixture || exit 1

it 'a close-only PR named after the distributed record refuses'
git -C "$ride_root" rm -q "$ride_record" && mkdir -p "$ride_root/.prdkit/history/log" &&
    printf -- '- 2026-01-05 003-shared: Shared delivery — complete\n' > "$ride_root/$ride_log" &&
    git -C "$ride_root" add -A && git -C "$ride_root" commit -qm 'close 003-shared' || exit 1
ride_pr acme/root 22 "$(git -C "$ride_root" rev-parse HEAD)" 003-shared "$ride_carrier_base" && ride_approve acme/root 22 || exit 1
ride_gate acme/root "$ride_root" 22 003-shared
assert_eq 1 "$STATUS" "$OUTPUT"
assert_contains "$OUTPUT" "$ride_record is a distributed record (**Delivery**: cross-repo); its close rides along with a PR for another change"

it 'only an exact single-parent deletion and log pair rides along (generated shapes against the oracle)'
ride_shape() { # shape: build the carrier head for one close shape from the reviewed carrier
    local tree
    git -C "$ride_root" checkout -q -B ride-shape "$ride_reviewed" || return 1
    mkdir -p "$ride_root/.prdkit/history/log"
    case "$1" in
        exact|extra|nolog|badlog|folded|merged)
            git -C "$ride_root" rm -q "$ride_record" || return 1 ;;
        split)
            git -C "$ride_root" rm -q "$ride_record" && git -C "$ride_root" commit -qm 'delete the record' || return 1 ;;
        edited)
            sed 's/^- \[ \] (P2) T001/- [x] (P2) T001/' "$ride_root/$ride_record" > "$ride_root/record.new" &&
                mv "$ride_root/record.new" "$ride_root/$ride_record" &&
                git -C "$ride_root" commit -qam 'tick the record' && git -C "$ride_root" rm -q "$ride_record" || return 1 ;;
    esac
    case "$1" in
        badlog) printf -- '- closed 003-shared\n' > "$ride_root/$ride_log" ;;
        folded) printf -- '- 2026-01-05 003-shared: Shared delivery — complete\n' >> "$ride_root/.prdkit/history/log.md" ;;
        nolog) ;;
        *) printf -- '- 2026-01-05 003-shared: Shared delivery — complete\n' > "$ride_root/$ride_log" ;;
    esac
    [ "$1" != extra ] || printf 'more root code\n' >> "$ride_root/implementation.txt"
    git -C "$ride_root" add -A || return 1
    if [ "$1" = merged ]; then
        tree="$(git -C "$ride_root" write-tree)" &&
            git -C "$ride_root" reset -q --hard "$ride_reviewed" && printf 'side\n' > "$ride_root/side.txt" &&
            git -C "$ride_root" add side.txt && git -C "$ride_root" commit -qm side &&
            git -C "$ride_root" reset -q --hard "$(git -C "$ride_root" commit-tree "$tree" -p "$ride_reviewed" -p HEAD -m 'merge the close')"
    else
        git -C "$ride_root" commit -qm "close shape $1"
    fi
}
ride_oracle() { # shape: the expected gate problem, or pass
    case "$1" in
        exact) echo pass ;;
        split|edited) echo 'expected exactly one branch commit that deletes' ;;
        merged) echo 'must have exactly one parent' ;;
        folded) echo 'the PR cannot also edit .prdkit/history/log.md' ;;
        badlog) echo "must hold one line, '- <date> 003-shared: <what changed>'" ;;
        *) echo 'must hold exactly the deletion of the unchanged' ;;
    esac
}
for shape in exact extra nolog badlog folded split edited merged; do
    ride_shape "$shape" || exit 1
    expected="$(ride_oracle "$shape")"
    if [ "$expected" = pass ]; then
        ride_at "$(git -C "$ride_root" rev-parse HEAD)" || exit 1
        ride_gate acme/root "$ride_root" 18 004-next
        assert_eq 0 "$STATUS" "$shape: $OUTPUT"
    else
        ride_refuses "$(git -C "$ride_root" rev-parse HEAD)" "$shape" "$expected"
    fi
done
it 'a pre-close record that differs from the trusted default refuses'
git -C "$ride_root" checkout -q -B canon-edit origin/product/canon &&
    printf '\nA later note.\n' >> "$ride_root/$ride_record" &&
    git -C "$ride_root" commit -qam 'edit the shared record on the default' &&
    git --git-dir="$ride_root_git" fetch -q "$ride_root" +canon-edit:refs/heads/product/canon &&
    git -C "$ride_root" fetch -q origin || exit 1
ride_refuses "$ride_closed" 'a stale pre-close record' "$ride_record differs from the trusted default copy; update the branch first"
git --git-dir="$ride_root_git" update-ref refs/heads/product/canon "$ride_carrier_base" &&
    git -C "$ride_root" fetch -q origin || exit 1

it 'only an unedited owner drop naming the PR and a listed task is evidence (generated shapes against the oracle)'
ride_drop_oracle() { # author type app edited url line: the record's expected readiness state
    [ "$5" = right ] || { echo unavailable; return; }
    [ "$1" = 1003 ] && [ "$2" = User ] && [ "$3" = none ] && [ "$4" = no ] || { echo not-ready; return; }
    case "$6" in
        'Drops: acme/root:19 T002'|'Drops: ACME/Root:19 T002') echo ready ;;
        'Drops: acme/root:19 T009') echo unavailable ;;
        *) echo not-ready ;;
    esac
}
ride_drop() { # author type app edited url line: PR 19's one comment
    jq -n --argjson author "$1" --arg type "$2" --arg app "$3" --arg edited "$4" --arg url "$5" --arg line "$6" '
        [{id:5001, body:("Not needed after all.\n" + $line),
          issue_url:("https://api.github.com/repos/" + (if $url == "right" then "acme/root" else "acme/app" end) + "/issues/19"),
          user:{id:$author, login:("user-" + ($author|tostring)), type:$type},
          created_at:"2026-01-03T00:00:00Z",
          updated_at:(if $edited == "yes" then "2026-01-03T00:05:00Z" else "2026-01-03T00:00:00Z" end),
          performed_via_github_app:(if $app == "none" then null else {id:9} end)}]' > "$ride_comments"
}
fx_origin "$ride_root" github && git -C "$ride_root" checkout -q -B 004-next "$ride_reviewed" || exit 1
ride_shapes=0
for author in 1003 1004; do for type in User Bot; do for app in none app; do for edited in no yes; do
    for line in 'Drops: acme/root:19 T002' 'Drops: acme/root:19 T009'; do
        printf '%s|%s|%s|%s|right|%s\n' "$author" "$type" "$app" "$edited" "$line"
    done
done; done; done; done > "$GH_STUB_DIR/ride-drop-shapes"
for line in 'Drops: ACME/Root:19 T002' 'Drops: acme/root:20 T002' 'Drops: acme/root:export-csv-k4m T002' \
    ' Drops: acme/root:19 T002' \
    'Drops: acme/root:19 T002 later' 'Drops: acme/root:19 T2' 'drops: acme/root:19 T002'; do
    printf '1003|User|none|no|right|%s\n' "$line"
done >> "$GH_STUB_DIR/ride-drop-shapes"
printf '%s\n' '1003|User|none|no|wrong|Drops: acme/root:19 T002' '1004|Bot|app|yes|wrong|Drops: acme/root:19 T002' \
    >> "$GH_STUB_DIR/ride-drop-shapes"
while IFS='|' read -r author type app edited url line; do
    ride_drop "$author" "$type" "$app" "$edited" "$url" "$line" || exit 1
    run ride_diag status.sh --resolve-linked --json
    assert_eq "$(ride_drop_oracle "$author" "$type" "$app" "$edited" "$url" "$line")" \
        "$(jq -r '.multi_repo.closes[0].state' <<< "$OUTPUT")" "$author $type $app $edited $url [$line]"
    ride_shapes=$((ride_shapes + 1))
done < "$GH_STUB_DIR/ride-drop-shapes"
assert_eq 41 "$ride_shapes"
ride_drop 1003 User none no right 'Drops: acme/root:19 T002' &&
    jq '. + [.[0] + {id:5002}]' "$ride_comments" > "$ride_comments.next" && mv "$ride_comments.next" "$ride_comments" || exit 1
run ride_diag status.sh --resolve-linked --json
assert_eq unavailable "$(jq -r '.multi_repo.closes[0].state' <<< "$OUTPUT")" 'two owner drops of one task conflict'
jq -n '[range(100) | {id:(6000 + .)}]' > "$ride_comments" || exit 1
run ride_diag status.sh --resolve-linked
assert_contains "$OUTPUT" 'ride-along close 003-shared: ready-to-close state unknown/unavailable (acme/root#19: more comments than one page; drop evidence is incomplete)'
run ride_diag doctor.sh --resolve-linked --strict
assert_contains "$OUTPUT" '  info: ride-along close 003-shared: ready-to-close state unknown/unavailable' \
    'an unavailable ride-along row is information, never a finding'
cp "$GH_STUB_DIR/ride-comments.json" "$ride_comments" && fx_origin "$ride_root" fixture || exit 1
it 'the all-PR launcher accepts the ride-along close; a merge-queue member refuses it with a stable code'
ride_trusted="$GH_STUB_DIR/ride-trusted"
cp "$PK_ROOT/scripts/merge_queue.py" "$GH_STUB_DIR/merge_queue.py" || exit 1
cp "$PK_ROOT/scripts/review_merge_equivalence.py" "$GH_STUB_DIR/" || exit 1
mkdir "$ride_trusted" && cp "$ride_bin/gh" "$ride_trusted/gh" && ln -s "$(command -v python3)" "$ride_trusted/python3" || exit 1
# shellcheck disable=SC2016 # Write fixture script with literal positional arguments.
{
    printf '#!/bin/bash\n'
    printf '%s\n' 'args=(); for arg in "$@"; do case "$arg" in'
    printf 'https://github.com/acme/root.git) arg=%q ;;\n' "$ride_root_git"
    printf '%s\n' 'esac; args+=("$arg"); done'
    printf 'exec %q -c protocol.file.allow=always "${args[@]}"\n' "$(command -v git)"
} > "$ride_trusted/git"
chmod +x "$ride_trusted/git"
ride_launcher="$GH_STUB_DIR/ride-launcher"
sed "s|^PATH=.*|PATH=$ride_trusted:/usr/bin:/bin:/usr/sbin:/sbin:/usr/local/bin:/opt/homebrew/bin|" \
    "$PK_ROOT/scripts/check-pr-review.sh" > "$ride_launcher" || exit 1
ride_id="$(cat "$fixtures/acme/root/id")" && ride_event="$GH_STUB_DIR/ride-event.json" || exit 1
ride_at "$ride_closed" &&
    git --git-dir="$ride_root_git" fetch -q "$ride_root" "+004-next:refs/pull/18/head" &&
    jq --slurpfile record "$fixtures/acme/root/pulls/18.json" --argjson id "$ride_id" -n \
        '{action:"synchronize",number:18,repository:{id:$id,full_name:"acme/root"},pull_request:$record[0]}' > "$ride_event" || exit 1
run env -i GH_TOKEN=receiving-token PRDKIT_CROSS_REPO_READ_TOKEN=fixture-token GITHUB_EVENT_NAME=pull_request \
    GITHUB_REPOSITORY=acme/root GITHUB_REPOSITORY_ID="$ride_id" /bin/bash "$ride_launcher" \
    --repository acme/root --event "$ride_event" --policy-ref product/canon
assert_eq 0 "$STATUS" "$OUTPUT"
assert_eq '003-shared 004-next' "$(jq -r '[.native.multi_repo.closes[0].change,.native.change] | join(" ")' <<< "$OUTPUT")"
ride_queue_ref=refs/heads/gh-readonly-queue/product/canon/pr-18-abcd
ride_group="$(git -C "$ride_root" commit-tree "$ride_closed^{tree}" -p "$ride_carrier_base" -p "$ride_closed" -m 'queue merge')" &&
    git -C "$ride_root" update-ref "$ride_queue_ref" "$ride_group" &&
    git --git-dir="$ride_root_git" fetch -q "$ride_root" "$ride_queue_ref:$ride_queue_ref" || exit 1
jq '. + {node_id:"pr-acme-root-18",merged:false,draft:false}' "$fixtures/acme/root/pulls/18.json" > "$GH_STUB_DIR/ride-member.json" &&
    mv "$GH_STUB_DIR/ride-member.json" "$fixtures/acme/root/pulls/18.json" &&
    fx_queue_snapshot acme/root product/canon before 18 || exit 1
jq -n --arg ref "$ride_queue_ref" --arg g "$ride_group" --arg base "$ride_carrier_base" --argjson id "$ride_id" '
    {action:"checks_requested",repository:{id:$id,full_name:"acme/root"},
     merge_group:{base_ref:"refs/heads/product/canon",base_sha:$base,head_ref:$ref,head_sha:$g}}' > "$ride_event" || exit 1
run env -i GH_TOKEN=receiving-token PRDKIT_CROSS_REPO_READ_TOKEN=fixture-token GITHUB_EVENT_NAME=merge_group \
    GITHUB_REPOSITORY=acme/root GITHUB_REPOSITORY_ID="$ride_id" GITHUB_SHA="$ride_group" GITHUB_REF="$ride_queue_ref" \
    /bin/bash "$ride_launcher" --repository acme/root --event "$ride_event" --policy-ref product/canon
assert_eq 1 "$STATUS" "$OUTPUT"
assert_eq 'native ride-along-close' "$(tail -n 1 <<< "$OUTPUT" | jq -r '.error | "\(.stage) \(.code)"')"

it 'a linked repository closes its own distributed record on its next PR, at the record tier'
ride_app_main="$(git -C "$ride_app" rev-parse origin/main)" || exit 1
git -C "$ride_app" checkout -q -B 005-app-shared "$ride_app_main" && mkdir -p "$ride_app/specs/changes" &&
    printf '# Change: App-owned delivery\n\n%s\n\n## Tasks\n\n%s\n%s\n\n## State\n\n**Step**: specified\n' \
        '**Opened**: 2026-01-01 · **Tier**: T3 · **Parts**: P1, P2 · **Delivery**: cross-repo · **Lenses**: none' \
        '- [ ] (P2) T001 Deliver the app part — PR: https://github.com/acme/app/pull/30' \
        '- [ ] (P1) T002 Deliver the root part — PR: https://github.com/acme/root/pull/32' \
        > "$ride_app/specs/changes/005-app-shared.md" &&
    printf 'app-owned code\n' > "$ride_app/implementation.txt" &&
    git -C "$ride_app" add -A && git -C "$ride_app" commit -qm 'app-owned record and code' &&
    git --git-dir="$ride_app_git" fetch -q "$ride_app" +005-app-shared:refs/heads/main &&
    git -C "$ride_app" fetch -q origin || exit 1
ride_pr acme/app 30 "$(git -C "$ride_app" rev-parse HEAD)" 005-app-shared "$ride_app_main" &&
    ride_terminal acme/app 30 merged &&
    ride_pr acme/root 32 2222222222222222222222222222222222222222 app-follow-up "$ride_carrier_base" &&
    ride_terminal acme/root 32 merged || exit 1
fx_origin "$ride_app" github || exit 1
ride_app_diag() ( cd "$ride_app" && PATH="$ride_bin:$PATH" PRDKIT_CROSS_REPO_READ_TOKEN=fixture-token bash ".prdkit/scripts/bash/$1" "${@:2}" )
run ride_app_diag status.sh --resolve-linked
assert_contains "$OUTPUT" 'ride-along close 005-app-shared: ready to close — include in the next PR (acme/app#30 merged, acme/root#32 merged)'
ride_app_base="$(git -C "$ride_app" rev-parse origin/main)"
git -C "$ride_app" checkout -q -b 006-app-next "$ride_app_base" &&
    printf '# Change: App next\n\n**Tier**: T1 · **Parts**: P2\n\n## State\n\n**Step**: review\n' \
        > "$ride_app/specs/changes/006-app-next.md" &&
    printf 'next app code\n' > "$ride_app/implementation.txt" &&
    git -C "$ride_app" add -A && git -C "$ride_app" commit -qm 'next app change' || exit 1
ride_pr acme/app 33 "$(git -C "$ride_app" rev-parse HEAD)" 006-app-next "$ride_app_base" && ride_approve acme/app 33 || exit 1
run ride_app_diag close-change.sh --ride-along --pr https://github.com/acme/app/pull/33 \
    --date 2026-01-06 005-app-shared 'App-owned delivery — complete'
assert_eq 0 "$STATUS" "$OUTPUT"
fx_origin "$ride_app" fixture || exit 1
ride_app_closed="$(git -C "$ride_app" rev-parse HEAD)"
ride_pr acme/app 33 "$ride_app_closed" 006-app-next "$ride_app_base" && ride_approve acme/app 33 || exit 1
ride_gate acme/app "$ride_app" 33 006-app-next
assert_eq 1 "$STATUS" "$OUTPUT"
assert_contains "$OUTPUT" 'The record claims T1, but its floor is T3, from ride-along close 005-app-shared' 'the closed record raises the floor'
assert_contains "$OUTPUT" 'T3 also requires a review-owner APPROVED review on the exact PR head'
sed 's/\*\*Tier\*\*: T1/**Tier**: T3/' "$ride_app/specs/changes/006-app-next.md" > "$ride_app/record.new" &&
    mv "$ride_app/record.new" "$ride_app/specs/changes/006-app-next.md" &&
    git -C "$ride_app" commit -qam 'claim the closed record tier' || exit 1
ride_app_closed="$(git -C "$ride_app" rev-parse HEAD)"
ride_pr acme/app 33 "$ride_app_closed" 006-app-next "$ride_app_base" && ride_approve acme/app 33 || exit 1
ride_in acme/app fx_owner_review 33 APPROVED "$ride_app_closed" || exit 1
ride_gate acme/app "$ride_app" 33 006-app-next
assert_eq 0 "$STATUS" "$OUTPUT"
assert_eq 'linked 005-app-shared T3 T3' "$(jq -r '[.multi_repo.mode,.multi_repo.closes[0].change,.multi_repo.closes[0].tier,.review_path_policy.effective_tier] | join(" ")' <<< "$OUTPUT")"
it 'the closed record requires its lenses on the carrier'
git -C "$ride_app" checkout -q -B 007-app-lensed origin/main &&
    printf '# Change: Lensed delivery\n\n%s\n\n## Tasks\n\n%s\n\n## State\n\n**Step**: specified\n' \
        '**Opened**: 2026-01-01 · **Tier**: T1 · **Parts**: P2 · **Delivery**: cross-repo · **Lenses**: security' \
        '- [ ] (P2) T001 Deliver the lensed part — PR: https://github.com/acme/app/pull/30' \
        > "$ride_app/specs/changes/007-app-lensed.md" &&
    git -C "$ride_app" add -A && git -C "$ride_app" commit -qm 'lensed record' &&
    git --git-dir="$ride_app_git" fetch -q "$ride_app" +007-app-lensed:refs/heads/main &&
    git -C "$ride_app" fetch -q origin || exit 1
ride_app_base="$(git -C "$ride_app" rev-parse origin/main)"
git -C "$ride_app" checkout -q -b 008-app-carrier "$ride_app_base" &&
    printf '# Change: App carrier\n\n**Tier**: T1 · **Parts**: P2\n\n## State\n\n**Step**: review\n' \
        > "$ride_app/specs/changes/008-app-carrier.md" &&
    printf 'carrier app code\n' > "$ride_app/implementation.txt" &&
    git -C "$ride_app" add -A && git -C "$ride_app" commit -qm 'app carrier' &&
    git -C "$ride_app" rm -q specs/changes/007-app-lensed.md && mkdir -p "$ride_app/.prdkit/history/log" &&
    printf -- '- 2026-01-07 007-app-lensed: Lensed delivery — complete\n' > "$ride_app/.prdkit/history/log/007-app-lensed.md" &&
    git -C "$ride_app" add -A && git -C "$ride_app" commit -qm 'close 007-app-lensed' || exit 1
ride_pr acme/app 34 "$(git -C "$ride_app" rev-parse HEAD)" 008-app-carrier "$ride_app_base" && ride_approve acme/app 34 || exit 1
ride_gate acme/app "$ride_app" 34 008-app-carrier
assert_eq 1 "$STATUS" "$OUTPUT"
assert_contains "$OUTPUT" "a ride-along closed record requires lens 'security'"
assert_eq '[{"kind":"close","detail":"a ride-along closed record requires it"}]' \
    "$(jq -c '.review_path_policy.required_lenses[] | select(.lens == "security") | .reasons' <<< "$OUTPUT")"
finish
