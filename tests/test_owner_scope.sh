#!/usr/bin/env bash
# Product-Kit covers: P3.B-03 P5.I-01 P6.I-01 R-02 R-11 R-12
# shellcheck disable=SC2016,SC2034 # jq expressions and shared launcher inputs
source "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
source "$TESTS_DIR/pr-review-launcher-fixture.sh" || exit 1

git checkout -q --detach "$BASE" || exit 1
sed '/^- review-publishers:/d' .prdkit/memory/config.md > "$FIX/config"
cp "$FIX/config" .prdkit/memory/config.md
cat >> .prdkit/memory/config.md <<'POLICY'
- review-lenses: spec-fit=bot:1001,design=bot:1004
- review-path-policy: {"paths":[{"glob":"**","min_tier":"T2","require":["design","spec-fit"]}]}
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
        mergedAt:(if $n==5 then "2026-01-03T00:00:00Z" else "2026-01-05T00:00:00Z" end),
        author:{__typename:"User",databaseId:1002},
        commits:{totalCount:1,nodes:[{commit:{oid:$h,tree:{oid:$tree},
          authors:{totalCount:1,nodes:[{user:{databaseId:1002}}]}}}]},
        reviews:{totalCount:1,nodes:[{state:"APPROVED",fullDatabaseId:($n|tostring),
          author:{__typename:$kind,databaseId:$reviewer},commit:{oid:$h},lastEditedAt:null,
          submittedAt:(if $n==5 then "2026-01-02T00:00:00Z" else "2026-01-04T00:00:00Z" end),
          body:$marker}]}}]}}'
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
fit_report() {
    cat <<'REPORT'
Lens: spec-fit
Mapped share: 100%
Acceptance evidence: 1/1
REPORT
    if [ "$1" = covered ]; then echo 'Deviations: 0'; else echo 'Deviations: 1'; fi
    cat <<'REPORT'
Unmapped change: none
Unsupported claim: none

Compared src/switch:1 with the original booking on conflict and collision example.

## Findings
REPORT
    if [ "$1" = covered ]; then
        printf 'Verdict: PASS\nCounts: 0 critical, 0 high, 0 medium, 0 low\n'
    else
        cat <<'REPORT'
- High: src/switch:1
  Scenario: A conflict loses the original booking.
  Evidence: The service releases before confirmation.
Verdict: FAIL
Counts: 0 critical, 1 high, 0 medium, 0 low
REPORT
    fi
}
observe() { # verdict
    h="$(git rev-parse HEAD)"
    t="$(git rev-parse main)"
    git update-ref refs/remotes/origin/main "$t"
    git symbolic-ref refs/remotes/origin/HEAD refs/remotes/origin/main
    bindings "$h" "$id"
    marker="Product-Kit fit: $1 004-switch $task $t $h
$(fit_report "$1")"
    state=APPROVED
    if [ "$1" != covered ]; then state=CHANGES_REQUESTED; fi
    printf '[]\n' > "$GH_STUB_DIR/reviews/7.json"
    when=2026-01-06T00:00:00Z
    if [ "$task" = T001 ]; then when=2026-01-04T00:00:00Z; fi
    fx_review 7 "$marker" "{\"state\":\"$state\",\"submittedAt\":\"$when\"}"
    fx_review 7 'Design approved' "{\"state\":\"APPROVED\",\"author\":{\"databaseId\":1004},\"submittedAt\":\"$when\"}"
    jq -n --arg parent "$parent" --arg h "$h" --arg t "$t" --arg branch "$id" --arg tree "$(git rev-parse 'HEAD^{tree}')" \
        --slurpfile m "$FIX/m0" --slurpfile r "$GH_STUB_DIR/reviews/7.json" '
      {data:{repository:{nameWithOwner:"owner/repo",defaultBranchRef:{name:"main",target:{oid:$t},
        branchProtectionRule:{requiresApprovingReviews:true,isAdminEnforced:true,allowsForcePushes:false,
          allowsDeletions:false,bypassPullRequestAllowances:{totalCount:0}}},
        open:{totalCount:1,nodes:[{number:7,headRefOid:$h,files:{totalCount:1,nodes:[{path:$parent,changeType:"MODIFIED"}]}}]},
        m0:$m[0],current:($m[0].associatedPullRequests.nodes[0] |
          .number=7 | .state="OPEN" | .headRefName=$branch | .headRefOid=$h |
          .mergedAt=null | .mergeCommit=null | .commits.nodes[0].commit.oid=$h |
          .commits.nodes[0].commit.tree.oid=$tree | .reviews={totalCount:2,nodes:$r[0]})}}}' > "$FIX/live"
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
    .review_tier=={tier:"T2",required_lenses:["design","spec-fit"],owner_approval_required:false}
    and .owner_decision.status=="covered" and .owner_decision.owner.head==$h and
    .owner_decision.owner.merge==$m and .owner_decision.remaining==["T001","T002"]' "$FIX/stdout")" "$OUTPUT"

it 'cancellation at the end of cleanup downgrades only the covered advice'
cp "$FIX/stdout" "$FIX/covered" || exit 1
awk '/^    trap .* INT TERM HUP USR1$/ { print "    kill -TERM \"$$\"" }
     { print }' "$FIX/launcher" > "$FIX/cancel" || exit 1
mv "$FIX/cancel" "$FIX/launcher" || exit 1
SCOPE_PILOT=on launch
assert_eq 1 "$STATUS" "$OUTPUT"
assert_eq true "$(jq --slurpfile prior "$FIX/covered" '
    .launcher=="refused" and .error=={stage:"cleanup",code:"interrupted"} and .native_exit==0 and
    .native.owner_decision=={advisory:true,status:"unproven",reason:"launcher-refused"} and
    (.native|del(.owner_decision))==($prior[0].native|del(.owner_decision))' "$FIX/stdout")" "$OUTPUT"
assert_not_contains "$(cat "$FIX/stderr")" 'json.err'
instrument || exit 1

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

it 'only the current PR has a known local diff; peer renames may hide the old path'
assert_contains "$(cat "$GH_STUB_DIR/requests")" 'files(first:100) { totalCount nodes { path changeType }' \
    'the observed query asks GitHub to classify renames'
jq '.data.repository.open |= (.nodes+=[(.nodes[0]|.number=8|.files.nodes[0].path="src/other")] | .totalCount=2)' \
    "$FIX/valid" > "$FIX/peer"
cp "$FIX/peer" "$route"
check 0 covered 'unrelated peer'
for type in RENAMED unknown; do
    jq --arg type "$type" '.data.repository.open.nodes[1].files.nodes[0].changeType=$type' "$FIX/peer" > "$route"
    check 0 unproven "$type"
    assert_eq uncertain-competing-paths "$(jq -r .owner_decision.reason "$FIX/result")"
done

it 'an approved marker cannot override a lint-valid failing report, past or current'
fit_report new-decision > "$FIX/fail.md"
run bash .prdkit/scripts/bash/review-report.sh lint --strict --rigor full "$FIX/fail.md"
assert_eq 0 "$STATUS" "$OUTPUT"
for slot in current m1.associatedPullRequests.nodes[0]; do
    jq --rawfile report "$FIX/fail.md" ".data.repository.$slot"'.reviews.nodes[0].body |= (split("\n")[0]+"\n"+$report)' \
        "$FIX/valid" > "$route" || exit 1
    check 0 unproven "$slot"
    assert_eq inconsistent-fit-verdict "$(jq -r .owner_decision.reason "$FIX/result")"
done

it 'an independent required design dismissal before both scope reads invalidates coverage'
jq '.data.repository.current.reviews.nodes[1].state="DISMISSED"' "$FIX/valid" > "$route"
check 0 unproven
assert_eq native-reviews-moved "$(jq -r .owner_decision.reason "$FIX/result")"
it 'every fit must follow decision admission and each preceding removal'
for slot in current m1.associatedPullRequests.nodes[0]; do
    jq ".data.repository.$slot.reviews.nodes[0].submittedAt=\"2026-01-01T06:00:00Z\"" "$FIX/valid" > "$route"
    check 0 unproven "$slot"
    assert_eq fit-before-admission "$(jq -r .owner_decision.reason "$FIX/result")"
done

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
.m1.associatedPullRequests.nodes[0].reviews.nodes[0].submittedAt="2026-01-03T00:00:00Z"
.current.reviews.nodes[0].submittedAt="2026-01-04T12:00:00Z"
.current.reviews.nodes[1].author.databaseId=1005
.current.reviews.nodes[1].commit.oid=.m0.oid
.current.headRefOid=.m0.oid
.current.reviews.nodes[0].body="Approved"
.current.reviews.nodes[0].body |= split("\n")[0]
.current.reviews.nodes[0].body |= sub("T002";"T001")
.current.reviews.nodes[0].body |= sub("Deviations: 0";"Deviations: 1")
.current.reviews.nodes[0].body |= sub("1/1";"0/1")
.current.reviews.nodes[0].body |= sub("spec-fit";"design")
.current.reviews.nodes[0].body |= sub("0 high";"1 high")
.current.reviews.nodes[0].lastEditedAt="2026-01-03T00:00:00Z"
.current.commits.nodes[0].commit.authors.nodes[0].user.databaseId=1001
.current.reviews.totalCount=3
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
it 'a trusted gate without the pilot still passes structural delegation but cannot attest owner scope'
git checkout -q --detach "$prior" || exit 1
git rm -q .prdkit/scripts/bash/review-owner-scope.sh || exit 1
# Emulate the pre-pilot interface, retaining the actual native gate.
awk '/^# Explain the already-final verdict/ {skip=1}
     /^if \$json; then/ {skip=0}
     /printf .*"review_tier":/ {skip=1}
     /if .*lenses.*printf .*"areas":/ {skip=0}
     !skip && !/--owner-scope\)/' .prdkit/scripts/bash/check-review.sh > "$FIX/legacy"
cp "$FIX/legacy" .prdkit/scripts/bash/check-review.sh
git commit -qam 'legacy trusted gate' || exit 1
git branch -f main HEAD
make_delivery 006-conflict T002 complete 'preserve on collision'
observe covered
SCOPE_PILOT=off launch
assert_eq 0 "$STATUS" "$OUTPUT"
jq '.native' "$FIX/stdout" > "$FIX/legacy-native"
SCOPE_PILOT=on launch
assert_eq 0 "$STATUS" "$OUTPUT"
assert_eq true "$(jq --slurpfile legacy "$FIX/legacy-native" '.launcher=="complete" and .native_exit==0 and
    .native.decision_delivery.status=="verified" and (.native|del(.owner_decision))==$legacy[0] and
    .native.owner_decision=={advisory:true,status:"unproven",reason:"upgrade-trusted-owner-scope"}' "$FIX/stdout")" "$OUTPUT"

it 'a moved target cannot pair an earlier lens list with a later tier or proof'
git checkout -q --detach "$proposal^" || exit 1
sed 's/"design","spec-fit"/"spec-fit"/' .prdkit/memory/config.md > "$FIX/config"
cp "$FIX/config" .prdkit/memory/config.md
git commit -qam 'require spec-fit at T2; design only at T3' || exit 1
git checkout "$proposal" -- "$parent" && git commit -qm decision || exit 1
proposal="$(git rev-parse HEAD)"
admitted="$(git commit-tree 'HEAD^{tree}' -p HEAD^ -m squash)" || exit 1
git checkout -q --detach "$admitted" && git branch -f main HEAD || exit 1
rm "$FIX/m1"
merged 5 "$proposal" "$admitted" User 1003 "Product-Kit decision: 004-switch $proposal expires=2099-12-31" > "$FIX/m0"
make_delivery 005-compare T001 in-progress 'compare while booked'
observe covered
check 0 covered
assert_eq '["T2",["spec-fit"],false]' "$(jq -c '.review_tier|[.tier,.required_lenses,.owner_approval_required]' "$FIX/result")"
advanced="$(git commit-tree 'main^{tree}' -p main -m advance)" || exit 1
mkdir "$FIX/move"
cat > "$FIX/move/gh" <<'STUB'
#!/bin/bash
case "$*" in *"query $MOVE_QUERY("*) git -C "$MOVE_REPO" update-ref refs/remotes/origin/main "$MOVE_TO" || exit 1 ;; esac
exec "$GH_STUB_DIR/bin/gh" "$@"
STUB
chmod +x "$FIX/move/gh"
for query in PrdkitReviews PrdkitOwnerScope; do
    git update-ref refs/remotes/origin/main "$admitted" || exit 1
    rc=1; [ "$query" != PrdkitOwnerScope ] || rc=0
    PATH="$FIX/move:$PATH" MOVE_REPO="$PROJ" MOVE_QUERY="$query" MOVE_TO="$advanced" check "$rc" unproven
    assert_eq "$advanced" "$(git rev-parse origin/main)"
    assert_eq '["unknown",null]' "$(jq -c '.approval_obligations|[.coverage,.items]' "$FIX/result")"
    if [ "$query" = PrdkitReviews ]; then
        assert_eq '["T3","unbound-range","T2"]' \
            "$(jq -c '[.tier,.decision_delivery.reason,.review_path_policy.effective_tier]' "$FIX/result")"
    fi
    assert_eq true "$(jq '.review_tier=={tier:null,required_lenses:null,owner_approval_required:null} and
        .owner_decision=={advisory:true,status:"unproven",reason:"unresolved-review-tier"}' "$FIX/result")" "$(cat "$FIX/result")"
done
finish
