#!/usr/bin/env bash
# Product-Kit covers: P3.B-03 P5.I-01 P6.I-01 R-02 R-11 R-12
# shellcheck disable=SC2016,SC2034 # jq expressions and shared launcher inputs
source "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
source "$TESTS_DIR/pr-review-launcher-fixture.sh" || exit 1

git checkout -q --detach "$BASE" || exit 1
cat >> .prdkit/memory/config.md <<'POLICY'
- review-lenses: spec-fit=bot:1001,design=bot:1001
- review-path-policy: {"paths":[{"glob":"**","min_tier":"T2","require":["spec-fit"]}]}
POLICY
printf '| spec-fit | reviewer |\n| design | reviewer |\n' >> .prdkit/memory/agents.md
git add -A && git commit -qm 'trusted reviewers' || exit 1
mkdir -p specs/changes src
parent=specs/changes/004-switch.md
cat > "$parent" <<'DECISION'
# Change: Switch a booking without losing the original
**Tier**: T3

## Intent
Customers may compare times before confirming. Preserve the booking on conflict.

## Bounds
- Delivery paths: ["src/**"]

## Stays owner
- Cancellation fees.

## Escalate if
- The booking is released before confirmation.

## Tasks
- [ ] T001 Compare while booked; comparison.
- [ ] T002 Preserve on conflict; collision.

## State
**Step**: specified
**Feature status**: pending
DECISION
git add -A && git commit -qm 'final proposal' || exit 1
proposal="$(git rev-parse HEAD)"
admitted="$(git commit-tree 'HEAD^{tree}' -p HEAD^ -m squash)" || exit 1
git checkout -q --detach "$admitted" || exit 1
route="$GH_STUB_DIR/routes/graphql_PrdkitOwnerScope.json"

# Real Git commit/tree identity; the host supplies the final PR head, not the
# (different) squash commit. Simulate exactly one associated PR per merge.
merged() { # PR, approved head, squash, reviewer type/id, marker
    jq -cn --argjson n "$1" --arg h "$2" --arg m "$3" --arg tree "$(git rev-parse "$3^{tree}")" \
        --arg kind "$4" --argjson reviewer "$5" --arg marker "$6" '
      {oid:$m,associatedPullRequests:{totalCount:1,nodes:[{
        number:$n,state:"MERGED",baseRefName:"main",headRefName:"proposal",headRefOid:$h,
        body:"",headRepository:{nameWithOwner:"owner/repo"},mergeCommit:{oid:$m},
        mergedAt:"2026-01-03T00:00:00Z",author:{__typename:"User",databaseId:1002},
        commits:{totalCount:1,nodes:[{commit:{oid:$h,tree:{oid:$tree},
          authors:{totalCount:1,nodes:[{user:{databaseId:1002}}]}}}]},
        reviews:{totalCount:1,nodes:[{state:"APPROVED",fullDatabaseId:($n|tostring),
          author:{__typename:$kind,databaseId:$reviewer},commit:{oid:$h},lastEditedAt:null,
          submittedAt:"2026-01-02T00:00:00Z",body:$marker}]}}]}}'
}
merged 5 "$proposal" "$admitted" User 1003 "Product-Kit decision: 004-switch $proposal expires=2099-12-31" > "$FIX/m0"
make_delivery() { # carrier task status content
    id="$1"; task="$2"
    sed "/^- \\[ \\] $task /d;s/Feature status\\*\\*: .*/Feature status**: $3/" "$parent" > "$FIX/parent"
    cp "$FIX/parent" "$parent"
    printf '# Change: Delivery\n**Tier**: T2\n**Implements**: %s#Tasks %s\n\n## State\n**Step**: review\n' \
        "$parent" "$task" > "specs/changes/$id.md"
    mkdir -p src
    printf '%s\n' "$4" > src/switch
    git add -A && git commit -qm "$id" || exit 1
}
observe() { # verdict
    h="$(git rev-parse HEAD)"
    t="$(git rev-parse main)"
    git update-ref refs/remotes/origin/main "$t"
    git symbolic-ref refs/remotes/origin/HEAD refs/remotes/origin/main
    bindings "$h" "$id"
    marker="Product-Kit fit: $1 004-switch $task $t $h
Compared the original booking on conflict against the decision and collision example: $1."
    state=APPROVED
    if [ "$1" != covered ]; then state=CHANGES_REQUESTED; fi
    printf '[]\n' > "$GH_STUB_DIR/reviews/7.json"
    fx_review 7 "$marker" "{\"state\":\"$state\"}"
    jq -n --arg parent "$parent" --arg h "$h" --arg t "$t" --arg branch "$id" --arg tree "$(git rev-parse 'HEAD^{tree}')" \
        --slurpfile m "$FIX/m0" --slurpfile r "$GH_STUB_DIR/reviews/7.json" '
      {data:{repository:{nameWithOwner:"owner/repo",defaultBranchRef:{name:"main",target:{oid:$t},
        branchProtectionRule:{requiresApprovingReviews:true,isAdminEnforced:true,allowsForcePushes:false,
          allowsDeletions:false,bypassPullRequestAllowances:{totalCount:0}}},
        open:{totalCount:1,nodes:[{number:7,files:{totalCount:1,nodes:[{path:$parent}]}}]},
        m0:$m[0],current:($m[0].associatedPullRequests.nodes[0] |
          .number=7 | .state="OPEN" | .headRefName=$branch | .headRefOid=$h |
          .commits.nodes[0].commit.oid=$h | .commits.nodes[0].commit.tree.oid=$tree | .reviews.nodes=$r[0])}}}' > "$FIX/live"
    if [ -f "$FIX/m1" ]; then
        jq --slurpfile prior "$FIX/m1" '.data.repository.m1=$prior[0]' "$FIX/live" > "$route"
    else cp "$FIX/live" "$route"; fi
}
check() {
    if bash .prdkit/scripts/bash/check-review.sh --owner-scope --json \
        --pr https://github.com/owner/repo/pull/7 "$id" > "$FIX/result"; then rc=0; else rc=$?; fi
    assert_eq "$1:$2" "$rc:$(jq -r '.owner_decision.status' "$FIX/result")" "${3:-$id}: $(cat "$FIX/result")"
}
it 'trusted launcher separates advisory scope from the T2 gate on a squashed decision'
git branch -f main "$admitted"
make_delivery 005-compare T001 in-progress 'compare while booked'
observe covered
run bash .prdkit/scripts/bash/check-review.sh --owner-scope --json "$id"
assert_eq 3 "$STATUS" "$OUTPUT"
assert_eq unproven "$(jq -r '.owner_decision.status' <<< "$OUTPUT")" 'preview is structural only'
assert_not_contains "$(cat "$GH_STUB_DIR/requests")" 'PrdkitOwnerScope' 'preview stays offline'
SCOPE_PILOT=on launch
assert_eq 0 "$STATUS" "$OUTPUT $(cat "$FIX/stderr")"
assert_eq true "$(jq --arg h "$proposal" --arg m "$admitted" '.native |
    .review_tier=={tier:"T2",required_lenses:["spec-fit"],owner_approval_required:false}
    and .owner_decision.status=="covered" and .owner_decision.owner.head==$h and
    .owner_decision.owner.merge==$m and .owner_decision.remaining==["T001","T002"]' "$FIX/stdout")" "$OUTPUT"

it 'the next delivery replays the prior removal and its fit; final task remains until integration'
first="$(git rev-parse HEAD)"
prior="$(git commit-tree 'HEAD^{tree}' -p "$admitted" -m 'first delivery squash')" || exit 1
merged 6 "$first" "$prior" Bot 1001 "$marker" > "$FIX/m1"
git branch -f main "$prior"
git checkout -q --detach "$prior" || exit 1
make_delivery 006-conflict T002 complete 'preserve on collision'
observe covered
check 0 covered
assert_eq '["T001",["T002"]]' "$(jq -c '.owner_decision|[.deliveries[0].task,.remaining]' "$FIX/result")"
cp "$route" "$FIX/valid"

it 'bad scope evidence never substitutes for an approval or changes the live gate'
while IFS= read -r mutation; do
    jq ".data.repository |= ($mutation)" "$FIX/valid" > "$route" || exit 1
    check 0 unproven "$mutation"
done <<'MUTATIONS'
.m0.associatedPullRequests.nodes[0].reviews.nodes[0].state="DISMISSED"
.m0.associatedPullRequests.nodes[0].reviews.nodes[0].author.databaseId=333
.m0.associatedPullRequests.nodes[0].reviews.nodes[0].author.__typename="Bot"
.m0.associatedPullRequests.nodes[0].reviews |= (.totalCount=2 | .nodes+=[(.nodes[0]|.fullDatabaseId="42")])
.m0.associatedPullRequests.nodes[0].reviews.nodes[0].commit.oid=.current.headRefOid
.m0.associatedPullRequests.nodes[0].reviews.nodes[0].body |= sub("2099";"2020")
.m0.associatedPullRequests.nodes[0].commits.nodes[0].commit.tree.oid=.m0.oid
.m0.associatedPullRequests.totalCount=2
.m1.associatedPullRequests.nodes[0].body="Drops: 004-switch T001"
.m1.associatedPullRequests.nodes[0].reviews.nodes[0].body=""
.current.headRefOid=.m0.oid
.current.reviews.nodes[0].body="Approved"
.current.reviews.nodes[0].body |= split("\n")[0]
.current.reviews.nodes[0].body |= sub("T002";"T001")
.current.reviews.nodes[0].lastEditedAt="2026-01-03T00:00:00Z"
.current.commits.nodes[0].commit.authors.nodes[0].user.databaseId=1001
.current.reviews.totalCount=2
.defaultBranchRef.target.oid=.m0.oid
.defaultBranchRef.branchProtectionRule.allowsForcePushes=true
.nameWithOwner="wrong/repository"
.open.nodes+=[(.open.nodes[0]|.number=8)] | .open.totalCount=2
MUTATIONS

it 'a dismissal during observation invalidates the apparent positive'
cp "$FIX/valid" "$route"
jq '.data.repository.m0.associatedPullRequests.nodes[0].reviews.nodes[0].state="DISMISSED"' \
    "$FIX/valid" > "$route.next"
check 0 unproven
assert_eq host-evidence-moved "$(jq -r .owner_decision.reason "$FIX/result")"

it 'a same-path change needs a new choice or separate owner act; the objection still blocks'
printf 'release before confirming\n' > src/switch
git commit -qam 'break the promise on the same path'
observe new-decision
check 1 new-decision
assert_eq '["T2","verified",1]' "$(jq -c '[.tier,.decision_delivery.status,(.blocking|length)]' "$FIX/result")"
observe reserved
check 1 reserved
git checkout -q --detach "$prior" || exit 1
make_delivery 006-conflict T002 complete 'preserve on collision'
sed 's/Tier\*\*: T2/Tier**: T3/' "specs/changes/$id.md" > "$FIX/t3"
cp "$FIX/t3" "specs/changes/$id.md"
git commit -qam 'require separate owner approval'
observe covered
check 1 reserved
assert_eq true "$(jq '.review_tier.owner_approval_required and (.problems|any(contains("review-owner")))' "$FIX/result")"

it 'altered scope, restored policy, lost tasks and holds cannot be grandfathered'
for edit in wording policy hold revert missing duplicate extra; do
    git checkout -q --detach "$prior" || exit 1
    case "$edit" in
        wording) printf '\nAlso allow release.\n' >> "$parent" ;;
        policy) printf '\n' >> .prdkit/memory/config.md ;;
        revert) git rm -q src/switch ;;
        hold) echo 'HOLD H-1 owner=human scope=all since=2026-01-01 until=lifted — stop' > specs/records.md ;;
        missing) sed '/T002 /d' "$parent" > "$FIX/edit"; cp "$FIX/edit" "$parent" ;;
        duplicate) sed '/T002 /p' "$parent" > "$FIX/edit"; cp "$FIX/edit" "$parent" ;;
        extra) sed '/T002 /a\
- [ ] T003 Unapproved extra; more.
' "$parent" > "$FIX/edit"; cp "$FIX/edit" "$parent" ;;
    esac
    git add -A && git commit -qm "$edit" || exit 1
    if [ "$edit" = policy ]; then git revert --no-edit HEAD >/dev/null || exit 1; fi
    git branch -f main HEAD
    make_delivery 006-conflict T002 complete 'preserve on collision'
    observe covered
    case "$edit" in
        duplicate|missing|extra) check 1 unproven "$edit" ;;
        *) check 0 unproven "$edit" ;;
    esac
done
finish
