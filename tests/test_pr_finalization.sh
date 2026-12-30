#!/usr/bin/env bash
# A final disposition needs exact approvals even under a carry policy.
source "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
source "$TESTS_DIR/review-fixtures.sh"
PROJ="$(make_inited_project)"; track_tmp "$PROJ"
cd "$PROJ" || exit 1
printf '\n## Review registry\n| Identity | Role |\n|---|---|\n| integration | reviewer |\n| design | reviewer |\n' >> .prdkit/memory/agents.md
review_policy "$PROJ"
sed 's/^- owner-approval:.*/- owner-approval: per-pr/' .prdkit/memory/config.md > config.new &&
    mv config.new .prdkit/memory/config.md || exit 1
grep -Fxq -- '- owner-approval: per-pr' .prdkit/memory/config.md || exit 1
CHECK="$PROJ/.prdkit/scripts/bash/check-review.sh"
CLOSE="$PROJ/.prdkit/scripts/bash/close-change.sh"
mkdir -p specs/changes src
cat > specs/changes/001-programme.md <<'EOF'
# Change: programme
**Opened**: 2026-10-25 · **Parts**: P1 P2 · **Tier**: T3 · **Parent**: none
## Acceptance
| Item | Proves | Check | Attempts | Result |
|------|--------|-------|----------|--------|
| A1 | R-01 | integrated outcome | 1 | FAIL |
## State
**Step**: waiting on final child
EOF
git add -A; git commit -qm baseline
git update-ref refs/remotes/origin/main HEAD
git symbolic-ref refs/remotes/origin/HEAD refs/remotes/origin/main
git checkout -qb 002-final-child
printf 'delivered\n' > src/app.txt
cat > specs/changes/002-final-child.md <<'EOF'
# Change: final child and programme disposition
**Opened**: 2026-10-25 · **Parts**: P1 P2 · **Tier**: T3 · **Parent**: 001-programme
## Intent
Final child carries the programme's integrated outcome, review concerns and owner gate.
## Acceptance
| Item | Proves | Check | Attempts | Result |
|------|--------|-------|----------|--------|
| A1 | R-01 | inherited 001-programme/A1 integrated outcome | 2 | PASS |
## State
**Step**: combined review
EOF
git add -A; git commit -qm 'child with inherited scope'

use_gh_stub
pr=https://github.com/owner/repo/pull/7

it "prepare both dispositions without approving an intermediate head"
review_head
run bash "$CLOSE" --ride-along --before-review --pr malformed 001-programme 'invalid locator'
assert_eq 2 "$STATUS" "structural close still requires a valid PR locator"
run bash "$CLOSE" --ride-along --before-review --pr "$pr" --date 2026-10-25 001-programme \
    'integrated outcome — R-01 — delivered; runtime unverified — PR 1'
assert_eq 0 "$STATUS" "the unchanged parent closes under the child: $OUTPUT"
assert_contains "$OUTPUT" 'fresh approvals'
run bash "$CLOSE" --before-review --pr "$pr" --date 2026-10-25 002-final-child \
    'final implementation — R-01 — delivered; runtime unverified — PR 1'
assert_eq 0 "$STATUS" "the child closes before the same review: $OUTPUT"

it "one exact-head gate covers the child and the parent deletion"
parent="$(git rev-parse HEAD^)"
head="$(git rev-parse HEAD)"
fx_pr 7 "$head" "$(jq -cn --arg parent "$parent" --arg head "$head" '
    {pushes:[{before:("0"*40), after:$parent, timestamp:"2026-01-01T00:00:00Z"},
             {before:$parent, after:$head, timestamp:"2026-01-03T00:00:00Z"}]}')"
fx_review 7 'Parent only.' "{\"state\":\"APPROVED\",\"commit\":{\"oid\":\"$parent\"}}"
fx_owner_review 7 APPROVED "$parent"
run bash "$CHECK" --pr "$pr" --json 002-final-child
assert_eq 1 "$STATUS" "approval of the closing parent does not satisfy this carrier"
assert_eq '[]' "$(jq -c '.reviews' <<< "$OUTPUT")" 'neither approval carried'
printf '[]\n' > "$GH_STUB_DIR/reviews/7.json"
review_head
run bash "$CHECK" --pr "$pr" 002-final-child
assert_eq 1 "$STATUS" "closing head still needs exact-head owner approval"
assert_contains "$OUTPUT" 'requires a review-owner APPROVED review on the exact PR head'
approve_head
run bash "$CHECK" --pr "$pr" 002-final-child
assert_eq 1 "$STATUS" "independent approval alone does not clear the T3 gate"
fx_owner_review 7 APPROVED "$(git rev-parse HEAD)"
run bash "$CHECK" --pr "$pr" --json --base origin/main --head HEAD 002-final-child
assert_eq 0 "$STATUS" "same-PR multi-record finalization passes"
assert_contains "$OUTPUT" '"record_only":false' "real source scope, not a cleanup exemption"
assert_contains "$OUTPUT" '"tier":"T3"' "combined tier retained"
assert_eq '' "$(git ls-tree -r --name-only HEAD specs/changes)" "no cleanup records remain"
assert_eq 2 "$(cat .prdkit/history/log/*.md | grep -c '^-' )" "both dispositions retained"

it "changes outside carrier metadata still need review"
printf 'unreviewed change\n' >> src/app.txt
git add src/app.txt; git commit -qm 'unreviewed post-pass edit'
review_head
run bash "$CHECK" --pr "$pr" --base origin/main 002-final-child
assert_eq 1 "$STATUS" "no broad finalization exemption"
assert_contains "$OUTPUT" 'exact PR head' "missing current approval identified"

it "a dedicated sweep closes two merged records without a dummy source edit"
git checkout -q --detach origin/main || exit 1
for id in 003-delivered 004-superseded; do
    printf '# Change: %s\n**Tier**: T3\n## Bounds\nC-01 holds.\n## State\n**Step**: delivered\n' "$id" \
        > "specs/changes/$id.md"
done
printf '# Plan\n**Tier**: T3\n## Tasks\n- [ ] T001 Pending\n## State\n**Step**: specified\n' > specs/changes/006-planned.md
printf '# Distributed\n**Tier**: T2\n**Delivery**: cross-repo\n## State\n**Step**: specified\n' > specs/changes/007-remote.md
printf '# Plan\n**Tier**: T3\n## State\n**Step**: specified\n**Step**: delivered\n' > specs/changes/008-ambiguous.md
git add specs/changes && git commit -qm 'Two merged records' || exit 1
git update-ref refs/remotes/origin/main HEAD
git checkout -qb 005-sweep || exit 1
printf '# Change: cleanup\n**Tier**: T2\n## State\n**Step**: review\n' > specs/changes/005-sweep.md
git add specs/changes && git commit -qm 'Open cleanup carrier' || exit 1
sweep_start="$(git rev-parse HEAD)"
for id in 006-planned 007-remote 008-ambiguous; do
    run bash "$CLOSE" --sweep --pr "$pr" "$id" 'not eligible'
    assert_eq 1 "$STATUS" "cannot sweep $id"
    assert_file "specs/changes/$id.md"
done
run bash "$CLOSE" --ride-along --before-review --pr "$pr" 007-remote 'not eligible'
assert_eq 1 "$STATUS" 'distributed readiness still requires a host pass'
assert_contains "$OUTPUT" 'requires host verification'
assert_eq "$sweep_start" "$(git rev-parse HEAD)"
run bash "$CLOSE" --ride-along --before-review --pr "$pr" 003-delivered 'ordinary carrier'
assert_eq 1 "$STATUS" "ordinary carrier still needs a non-record change"
assert_contains "$OUTPUT" 'apart from records and history'
for id in 003-delivered 004-superseded; do
    run bash "$CLOSE" --sweep --pr "$pr" "$id" "archived — R-01 — $id"
    assert_eq 0 "$STATUS" "$id: $OUTPUT"
    assert_file ".prdkit/history/log/$id.md"
done
run bash "$CLOSE" --before-review --pr "$pr" 005-sweep 'two merged records — R-01 — archived'
assert_eq 0 "$STATUS" "close sweep carrier: $OUTPUT"
printf '[]\n' > "$GH_STUB_DIR/reviews/7.json"
review_head
run bash "$CHECK" --json --pr "$pr" 005-sweep
assert_eq 1 "$STATUS" "a sweep still requires independent approval"
approve_head
run bash "$CHECK" --json --pr "$pr" 005-sweep
assert_eq 0 "$STATUS" "fresh publisher approval covers the verified sweep: $OUTPUT"
assert_eq T2 "$(jq -r '.tier' <<< "$OUTPUT")" 'only verified deletions lose the inherited floor'
assert_eq 3 "$(git ls-tree -r --name-only HEAD .prdkit/history/log | wc -l | tr -d ' ')" 'one entry for each record'
sweep_head="$(git rev-parse HEAD)"
tip="$(git rev-parse origin/main)"

it "compaction cannot make an old carrier ID available for another sweep"
ref=refs/remotes/origin/main
printf -- '- 2026-01-01 005-sweep: earlier cleanup\n' |
    trusted_edit "$ref" .prdkit/history/log.md || exit 1
folded="$(git rev-parse "$ref")"
run bash "$CHECK" --json --pr "$pr" 005-sweep
assert_eq 1 "$STATUS" 'a close folded on the advanced default reserves the ID'
assert_contains "$OUTPUT" 'new carrier'
printf -- '- 2026-01-01 0005-previous: closed under another slug\n' |
    trusted_edit "$ref" .prdkit/history/log.md || exit 1
run bash "$CHECK" --json --pr "$pr" 005-sweep
assert_eq 1 "$STATUS" 'changing the slug and padding does not free the number'
assert_contains "$OUTPUT" 'new carrier'
printf '# Incomplete log' | trusted_edit "$ref" .prdkit/history/log.md || exit 1
run bash "$CHECK" --json --pr "$pr" 005-sweep
assert_eq 1 "$STATUS" 'a truncated history cannot prove a fresh carrier'
assert_contains "$OUTPUT" 'Cannot verify sweep carrier'
printf '# History\n' | trusted_edit "$ref" .prdkit/history/log.md || exit 1
printf "**Log condensed through**: none; also 005; those entries: \`git show %s:.prdkit/history/log.md\`.\n**Allocated through**: 008\n" "$folded" |
    trusted_edit "$ref" .prdkit/history/archive.md || exit 1
run bash "$CHECK" --json --pr "$pr" 005-sweep
assert_eq 1 "$STATUS" 'the archive alone reserves the carrier number'
assert_contains "$OUTPUT" 'new carrier'
printf '**Log condensed through**: none\n**Allocated through**: 008\n' |
    trusted_edit "$ref" .prdkit/history/archive.md || exit 1
run bash "$CHECK" --json --pr "$pr" 005-sweep
assert_eq 0 "$STATUS" "an allocation ceiling alone is not a close: $OUTPUT"

# A later target edit cannot erase the claim at the merge base. Replay
# the prepared commits directly so the gate must check independently.
git checkout -q -B 005-sweep "$folded" || exit 1
git cherry-pick "$sweep_start" >/dev/null || exit 1
run bash "$CLOSE" --sweep --pr "$pr" 003-delivered 'archive'
assert_eq 1 "$STATUS" 'preflight checks the carrier against the merge base'
assert_contains "$OUTPUT" 'new carrier'
assert_file specs/changes/003-delivered.md
git checkout -q -B 005-sweep "$folded" || exit 1
git cherry-pick "$tip..$sweep_head" >/dev/null || exit 1
approve_head
run bash "$CHECK" --json --pr "$pr" 005-sweep
assert_eq 1 "$STATUS" 'the gate checks the original base even for prepared commits'
assert_contains "$OUTPUT" 'new carrier'
git update-ref "$ref" "$tip" || exit 1
git checkout -q -B 005-sweep "$sweep_head" || exit 1
approve_head

it "legacy number reservations and valid digit-leading codes stay distinct"
printf '# Coded\n**Tier**: T1\n' | trusted_edit "$ref" specs/changes/005b-x1.md || exit 1
run bash "$CHECK" --json --pr "$pr" 005-sweep
assert_eq 0 "$STATUS" "a valid coded ID reserves only its full name: $OUTPUT"
printf '# Legacy\n' | trusted_edit "$ref" specs/changes/005b-x.md || exit 1
run bash "$CHECK" --json --pr "$pr" 005-sweep
assert_eq 1 "$STATUS" 'a malformed legacy claim still reserves the leading number'
assert_contains "$OUTPUT" 'new carrier'
git update-ref "$ref" "$tip" || exit 1

it "each archived record must still be open in both committed histories"
printf -- '- 2026-01-01 004-superseded: previous disposition\n' |
    trusted_edit "$ref" .prdkit/history/log.md || exit 1
run bash "$CHECK" --json --pr "$pr" 005-sweep
assert_eq 1 "$STATUS" 'the second sweep target already has a folded disposition'
assert_contains "$OUTPUT" '004-superseded'
git checkout -q -B 005-sweep "$sweep_start" || exit 1
run bash "$CLOSE" --sweep --pr "$pr" 004-superseded 'archive'
assert_eq 1 "$STATUS" 'preparation also checks the advanced default log'
assert_eq "$sweep_start" "$(git rev-parse HEAD)"
git checkout -q -B 005-sweep "$sweep_head" || exit 1
git update-ref "$ref" "$tip" || exit 1
printf -- '- 2026-01-01 0003-earlier: previous disposition\n' |
    trusted_edit "$ref" .prdkit/history/log/0003-earlier.md || exit 1
run bash "$CHECK" --json --pr "$pr" 005-sweep
assert_eq 1 "$STATUS" 'a separate entry already reserves the target number'
assert_contains "$OUTPUT" '003-delivered'
git update-ref "$ref" "$tip" || exit 1
printf '**Log condensed through**: 003\n' | trusted_edit "$ref" .prdkit/history/archive.md || exit 1
archived="$(git rev-parse "$ref")"
run bash "$CHECK" --json --pr "$pr" 005-sweep
assert_eq 1 "$STATUS" 'a stale record cannot reopen a condensed change'
assert_contains "$OUTPUT" '003-delivered'
git checkout -q -B 005-sweep "$sweep_start" || exit 1
run bash "$CLOSE" --sweep --pr "$pr" 003-delivered 'archive'
assert_eq 1 "$STATUS" 'the writer refuses the same condensed record'
assert_contains "$OUTPUT" 'already closed'
printf '**Log condensed through**: none\n' | trusted_edit "$ref" .prdkit/history/archive.md || exit 1
git checkout -q -B 005-sweep "$archived" || exit 1
git cherry-pick "$tip..$sweep_head" >/dev/null || exit 1
approve_head
run bash "$CHECK" --json --pr "$pr" 005-sweep
assert_eq 1 "$STATUS" 'the merge base alone still rules out a second disposition'
assert_contains "$OUTPUT" '003-delivered'
git update-ref "$ref" "$tip" || exit 1
git checkout -q -B 005-sweep "$sweep_head" || exit 1
approve_head

it "trusted paths and lens requirements still apply to the entire sweep"
printf '%s\n' '## Configuration' '- review-host: github' '- review-owner: user:1003' \
    '- review-lenses: integration=bot:1001, design=user:1004' \
    '- review-path-policy: {"paths":[{"glob":"**","min_tier":"T0"},{"glob":"specs/changes/003-delivered.md","min_tier":"T3","require":["design"]}]}' |
    trusted_edit refs/remotes/origin/main .prdkit/memory/config.md || exit 1
run bash "$CHECK" --json --pr "$pr" 005-sweep
assert_eq 1 "$STATUS" 'publisher alone cannot satisfy the path policy'
assert_eq T3 "$(jq -r '.tier' <<< "$OUTPUT")" "$OUTPUT"
assert_contains "$OUTPUT" 'Missing required lens design'
fx_owner_review 7 APPROVED "$sweep_head"
fx_review 7 'Design.' '{"state":"APPROVED","author":{"__typename":"User","login":"designer","databaseId":1004}}'
run bash "$CHECK" --json --pr "$pr" 005-sweep
assert_eq 0 "$STATUS" "path, design and owner obligations met: $OUTPUT"
git update-ref refs/remotes/origin/main "$tip"

it "substantive changes cannot use a sweep even if reverted"
printf 'other\n' > other.txt
git add other.txt && git commit -qm 'Unrelated work' || exit 1
approve_head
run bash "$CHECK" --pr "$pr" 005-sweep
assert_eq 1 "$STATUS" 'mixed PR refused'
assert_contains "$OUTPUT" 'sweep'
git revert --no-edit HEAD >/dev/null || exit 1
approve_head
run bash "$CHECK" --pr "$pr" 005-sweep
assert_eq 1 "$STATUS" 'reverted non-record edit still disqualifies the range'
assert_contains "$OUTPUT" 'sweep'

it "the gate rejects edits to a closed entry and preflight rejects edited records"
git checkout -q --detach "$sweep_head" || exit 1
printf 'changed\n' >> .prdkit/history/log/003-delivered.md
git commit -qam 'Rewrite a closed entry' || exit 1
approve_head
run bash "$CHECK" --pr "$pr" 005-sweep
assert_eq 1 "$STATUS" 'rewritten log cannot pass'
assert_contains "$OUTPUT" '003-delivered'
git checkout -q -B 005-sweep "$sweep_start" || exit 1
printf 'Changed bounds.\n' >> specs/changes/004-superseded.md
git commit -qam 'Change a different merged record' || exit 1
run bash "$CLOSE" --sweep --pr "$pr" 003-delivered 'attempted cleanup'
assert_eq 1 "$STATUS" 'a sweep cannot edit a second record'
assert_contains "$OUTPUT" 'sweep'
assert_file specs/changes/003-delivered.md
run bash "$CLOSE" --sweep --pr "$pr" 004-superseded 'attempted cleanup'
assert_eq 1 "$STATUS" 'cannot close an edited record'
assert_contains "$OUTPUT" 'unchanged'

it "T2 is a minimum and the carrier retains its own history"
git checkout -q -B 005-sweep "$sweep_start" || exit 1
printf '# Cleanup\n**Tier**: T1\n' > specs/changes/005-sweep.md
git commit -qam 'Underclaim' || exit 1
run bash "$CLOSE" --sweep --pr "$pr" 003-delivered 'underclaimed'
assert_eq 1 "$STATUS"
assert_contains "$OUTPUT" 'requires T2'
printf '# Cleanup\n**Tier**: T3\n' > specs/changes/005-sweep.md
git commit -qam 'Owner-tier carrier' || exit 1
run bash "$CLOSE" --sweep --pr "$pr" 003-delivered 'archive'
assert_eq 0 "$STATUS" "$OUTPUT"
approve_head
run bash "$CHECK" --json --pr "$pr" 005-sweep
assert_eq 1 "$STATUS" 'the carrier still needs an owner'
assert_eq T3 "$(jq -r .tier <<< "$OUTPUT")"
printf '# Cleanup\n**Tier**: T2\n' > specs/changes/005-sweep.md
git commit -qam 'Lower carrier tier' || exit 1
approve_head
run bash "$CHECK" --pr "$pr" 005-sweep
assert_eq 1 "$STATUS"
assert_contains "$OUTPUT" 'floor is T3'

it "handwritten trailers cannot substitute for verifying the old record"
for id in 006-planned 007-remote 008-ambiguous; do
    git checkout -q --detach "$sweep_start" || exit 1
    git rm -q "specs/changes/$id.md" && mkdir -p .prdkit/history/log || exit 1
    printf -- '- 2026-01-01 %s: attempted archive\n' "$id" > ".prdkit/history/log/$id.md"
    git add .prdkit/history/log && git commit -qm close --trailer "Prdkit-Close-Carrier: 005-sweep $id sweep" || exit 1
    approve_head
    run bash "$CHECK" --pr "$pr" 005-sweep
    assert_eq 1 "$STATUS" "gate must reject $id"
    assert_contains "$OUTPUT" "Carrier close $id:"
done
finish
