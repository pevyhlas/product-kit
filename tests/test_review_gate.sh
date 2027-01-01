#!/usr/bin/env bash
# Real gate modes. No recipe bridge: host evidence and record text vary independently here.
source "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
source "$PK_ROOT/scripts/common.sh"
source "$PK_ROOT/scripts/spec-lib.sh"
it 'the shared merge proof checks real Git histories in isolation'
run python3 -IB -X utf8 "$TESTS_DIR/review_merge_equivalence_cases.py"
assert_eq 0 "$STATUS" "$OUTPUT"
STATUS=0
PROJ="$(make_inited_project)"; track_tmp "$PROJ"
cd "$PROJ" || exit 1
CHECK="${TEST_REVIEW_GATE:-$PROJ/.prdkit/scripts/bash/check-review.sh}"
cat > .prdkit/memory/config.md <<'EOF'

## Configuration
- review-host: github
- review-publishers: bot:1001, user:1002, user:1003, user:1004
- review-owner: user:1003, user:1005
- review-t0-paths: docs/
EOF
printf '\n## Review registry\n| Identity | Role |\n|---|---|\n| code | reviewer |\n| second | reviewer |\n' >> .prdkit/memory/agents.md
mkdir -p .prdkit/history
printf -- '- 2026-01-02 002-earlier: completed\n' > .prdkit/history/log.md
git add -A; git commit -qm baseline
BASE="$(git rev-parse HEAD)"
git update-ref refs/remotes/origin/main HEAD
git symbolic-ref refs/remotes/origin/HEAD refs/remotes/origin/main
git checkout -qb 001-reviewed
mkdir -p specs/changes
printf '# Change: reviewed\n**Tier**: T1\n## State\n' > specs/changes/001-reviewed.md
printf 'implementation\n' > source.txt
git add -A; git commit -qm implementation
HEAD_SHA="$(git rev-parse HEAD)"
PR=https://github.com/owner/repo/pull/7
use_gh_stub
fx_pr 7 "$HEAD_SHA"
online() { run bash "$CHECK" --json --pr "$PR" 001-reviewed; }

publisher_review() { # state commit [override object]
    fx_review 7 'Independent review.' "$(jq -cn --arg state "$1" --arg head "$2" --argjson extra "${3:-null}" '{state:$state,commit:{oid:$head}} * ($extra // {})')"
}
dismiss_review() { # GitHub updates the original review, not a separate timeline entry.
    local f="$GH_STUB_DIR/reviews/7.json"
    jq --arg id "$1" 'map(if (.fullDatabaseId|tostring)==$id then .state="DISMISSED" else . end)' "$f" > "$f.new" && mv "$f.new" "$f"
}
# Product-Kit covers: P3.B-04, P5.I-01
it 'only native approvals from an allowed non-author account count'
fx_review 7 'Verdict: PASS'
online; assert_eq 1 "$STATUS" 'review body is not approval'
fx_owner_review 7 APPROVED "$HEAD_SHA" '{"author":{"databaseId":1009}}'
fx_owner_review 7 APPROVED "$HEAD_SHA" '{"author":{"databaseId":1002}}'
online; assert_eq 1 "$STATUS" 'even an allowlisted PR author never counts'
fx_review 7 'reviewed' '{"state":"APPROVED"}'
online; assert_eq 0 "$STATUS" "eligible publisher: $OUTPUT"
assert_eq true "$(jq '. as $gate | .approval_obligations.items == [
    {role:"publisher",lens:null,any_of:[],status:"satisfied",reason:"exact-head",
     evidence:{reviewer:1001,review:$gate.reviews[0].review,given_on:$gate.head,kind:"exact-head"}}]' <<< "$OUTPUT")"
git show "$BASE:.prdkit/memory/config.md" | { cat; echo '- review-publisher-isolation: shared'; } |
    trusted_edit refs/remotes/origin/main .prdkit/memory/config.md
online; assert_eq 1 "$STATUS" 'retired receipt policy fails closed'
assert_contains "$OUTPUT" 'review-publisher-isolation is unsupported'
git update-ref refs/remotes/origin/main "$BASE"; online
assert_contains "$OUTPUT" '"authority":"host"'
assert_contains "$OUTPUT" '"reviewer":1001'

it 'only the latest submitted review by that account on the exact head decides'
for state in CHANGES_REQUESTED DISMISSED COMMENTED; do
    printf '[]\n' > "$GH_STUB_DIR/reviews/7.json"
    publisher_review APPROVED "$HEAD_SHA"; online; assert_eq 0 "$STATUS" 'publisher qualifies at T1'
    publisher_review "$state" "$BASE"; online
    if [ "$state" = CHANGES_REQUESTED ]; then assert_eq 1 "$STATUS" 'later objection on another SHA blocks'
    else assert_eq 0 "$STATUS" 'other commits cannot revoke a positive approval'; fi
    publisher_review "$state" "$HEAD_SHA" '{"submittedAt":"2026-02-01T00:00:00Z"}'
    publisher_review APPROVED "$HEAD_SHA" # earlier submission time, despite appearing last
    online; assert_eq 1 "$STATUS" "$state overrides earlier approval"
done
publisher_review APPROVED "$HEAD_SHA" '{"submittedAt":"2026-02-02T00:00:00Z"}'; online; assert_eq 0 "$STATUS" 'independent approved publisher still counts'
fx_review 7 draft '{"state":"PENDING","submittedAt":null}'; online; assert_eq 0 "$STATUS" 'draft is not submitted'

it 'one publisher cannot outvote another publisher on the same head'
second='{"author":{"databaseId":1004}}'
publisher_review CHANGES_REQUESTED "$HEAD_SHA" "$second"
GH_STUB_PAGE_SIZE=1 online; assert_eq 1 "$STATUS" 'T1 objection blocks despite an independent approval'
assert_contains "$OUTPUT" '"blocking":[{"reviewer":1004,'
run bash "$CHECK" --pr "$PR" 001-reviewed
block_id="$(jq -r 'last.fullDatabaseId' "$GH_STUB_DIR/reviews/7.json")"
assert_contains "$OUTPUT" "publisher 1004 (review $block_id on $HEAD_SHA)"
publisher_review APPROVED "$HEAD_SHA" "$second"; online; assert_eq 0 "$STATUS" 'objector later approves'
assert_contains "$OUTPUT" '"blocking":[]'

it 'pushing even a metadata-only commit requires fresh approval'
git commit -q --allow-empty -m 'new exact head'; online; assert_eq 1 "$STATUS" 'unpublished descendant cannot pass'
assert_eq unknown "$(jq -r '.approval_obligations.coverage' <<< "$OUTPUT")"
HEAD_SHA="$(git rev-parse HEAD)"; fx_pr 7 "$HEAD_SHA"; online; assert_eq 1 "$STATUS" 'old commit cannot approve new head'
fx_pr 7 ''; online; assert_eq 1 "$STATUS" 'empty PR head is an error'; assert_contains "$OUTPUT" '"authority":"unavailable"'
fx_pr 7 "$HEAD_SHA"

it 'every page must be complete and advance even after an eligible approval'
printf '[]\n' > "$GH_STUB_DIR/reviews/7.json"
publisher_review APPROVED "$HEAD_SHA"
publisher_review CHANGES_REQUESTED "$HEAD_SHA" '{"submittedAt":"2026-02-01T00:00:00Z"}'
GH_STUB_PAGE_SIZE=1 online; assert_eq 1 "$STATUS" 'second page revokes'
assert_contains "$(cat "$GH_STUB_DIR/requests")" 'after=cursor-1'
publisher_review APPROVED "$HEAD_SHA" '{"submittedAt":"2026-02-02T00:00:00Z"}'
GH_STUB_PAGE_SIZE=1 online; assert_eq 0 "$STATUS" 'last page restores approval'
GH_STUB_FAIL=graphql:PrdkitReviews online; assert_eq 1 "$STATUS" 'API failure'; assert_contains "$OUTPUT" '"authority":"unavailable"'
assert_eq '["unknown","host-unavailable",null]' "$(jq -c \
    '.approval_obligations.items[0]|[.status,.reason,.evidence]' <<< "${OUTPUT##*$'\n'}")"
query='query PrdkitReviews { fixture }'
route="$GH_STUB_DIR/routes/graphql_PrdkitReviews-7.json"
GH_STUB_PAGE_SIZE=1 gh api graphql -f query="$query" -F number=7 > "$GH_STUB_DIR/first"
for edit in '.' '.data.repository.pullRequest.reviews.pageInfo.hasNextPage=false' \
    '.data.repository.pullRequest.reviews.pageInfo.endCursor=null' \
    '.data.repository.pullRequest.reviews.nodes[0].author.databaseId=null' \
    '.errors=[{"message":"partial"}]'; do
    jq "$edit" "$GH_STUB_DIR/first" > "$route"
    online; assert_eq 1 "$STATUS" 'non-advancing cursor, partial count or API errors fail closed'
    assert_contains "$OUTPUT" '"authority":"unavailable"'
done
rm "$route"
it 'change-local configuration cannot grant the PR reviewer permission'
git show "$BASE:.prdkit/memory/config.md" | sed 's/bot:1001, user:1002, user:1003/bot:1009/' |
    trusted_edit refs/remotes/origin/main .prdkit/memory/config.md
printf '[]\n' > "$GH_STUB_DIR/reviews/7.json"; fx_review 7 'Reviewed.' '{"state":"APPROVED"}'
online; assert_eq 1 "$STATUS" 'publisher removed at the trusted tip'
assert_contains "$OUTPUT" 'requires an independent review-publishers'
git update-ref refs/remotes/origin/main "$BASE"

TOOLS="$(mktemp -d)"; track_tmp "$TOOLS"
sha_tool=sha256sum; command -v sha256sum >/dev/null 2>&1 || sha_tool=shasum
for cmd in bash dirname basename git sed awk tr head tail grep cat mktemp rm mv mkdir wc od sort "$sha_tool"; do
    ln -s "$(command -v "$cmd")" "$TOOLS/$cmd"
done
: > "$GH_STUB_DIR/requests"
for missing in gh jq; do
    if [ "$missing" = gh ]; then ln -s "$(command -v jq)" "$TOOLS/jq"
    else rm -f "$TOOLS/jq"; ln -s "$GH_STUB_DIR/bin/gh" "$TOOLS/gh"; fi
    run env PATH="$TOOLS" bash "$CHECK" --json --pr "$PR" 001-reviewed
    assert_eq 1 "$STATUS" "missing $missing cannot pass"
    assert_contains "$OUTPUT" '"authority":"unavailable"'
    assert_contains "$OUTPUT" '"result":"preview"' 'unavailable is never a JSON pass or fail verdict'
    assert_eq '["unknown","unknown",null]' "$(jq -c \
        '.approval_obligations|[.coverage,.items[0].status,.items[0].evidence]' <<< "$OUTPUT")"
    assert_eq '' "$(cat "$GH_STUB_DIR/requests")"
done

it 'offline structure is a preview and cannot approve'
run bash "$CHECK" --json 001-reviewed
assert_eq 3 "$STATUS" "$OUTPUT"
assert_eq '["unknown","publisher","unknown","preview"]' "$(jq -c \
    '.approval_obligations|[.coverage,(.items[0]|.role,.status,.reason)]' <<< "$OUTPUT")"
assert_contains "$OUTPUT" '"result":"preview"'
for retired in --receipts --save-receipts; do
    run bash "$CHECK" "$retired" snapshot 001-reviewed
    assert_eq 2 "$STATUS"
    assert_contains "$OUTPUT" "Unknown option: $retired"
done

it 'the direct gate refuses two best merge bases even with an eligible approval'
other="$(git commit-tree "$BASE^{tree}" -p "$BASE" -m 'independent target commit')"
target_tip="$(git commit-tree "$HEAD_SHA^{tree}" -p "$other" -p "$HEAD_SHA" -m 'target merges feature')"
feature_tip="$(git commit-tree "$HEAD_SHA^{tree}" -p "$HEAD_SHA" -p "$other" -m 'feature merges target')"
git update-ref refs/remotes/origin/main "$target_tip"
git checkout -q --detach "$feature_tip"
assert_eq 2 "$(git merge-base --all origin/main HEAD | wc -l | tr -d ' ')" 'fixture has two best ancestors'
fx_pr 7 "$feature_tip"; publisher_review APPROVED "$feature_tip"
online; assert_eq 1 "$STATUS" 'approval does not resolve an ambiguous review range'
assert_contains "$OUTPUT" 'multiple merge bases'
run bash "$CHECK" --json 001-reviewed
assert_eq 1 "$STATUS" 'ambiguous structure cannot pass preview either'
assert_contains "$OUTPUT" 'multiple merge bases'
it 'each effective tier enforces its own minimum; an overlapping account is owner only'
git update-ref refs/remotes/origin/main "$BASE"
for level in T0 T1 T2 T3; do
    git checkout -q --detach "$BASE"
    mkdir -p specs/changes docs
    printf '# Change\n**Tier**: %s\n## State\n' "$level" > specs/changes/001-reviewed.md
    echo doc > docs/page.md
    git add -A; git commit -qm "$level"
    h="$(git rev-parse HEAD)"; fx_pr 7 "$h"
    printf '[]\n' > "$GH_STUB_DIR/reviews/7.json"
    online
    if [ "$level" = T0 ]; then
        assert_eq 0 "$STATUS" 'T0 needs no positive approval'
        assert_contains "$OUTPUT" '"reviews":[]'
        GH_STUB_FAIL=graphql:PrdkitReviews online; assert_eq 1 "$STATUS" 'T0 still requires a complete host read'
        publisher_review CHANGES_REQUESTED "$h" '{"author":{"databaseId":1002}}'
        publisher_review CHANGES_REQUESTED "$h" '{"author":{"databaseId":1009}}'
        online; assert_eq 0 "$STATUS" 'author and unlisted objections do not block T0'
        publisher_review CHANGES_REQUESTED "$h"; online; assert_eq 1 "$STATUS" 'eligible objection blocks T0'
        assert_contains "$OUTPUT" '"blocking":[{"reviewer":1001,'
        dismiss_review "$(jq -r 'last.fullDatabaseId' "$GH_STUB_DIR/reviews/7.json")"
        online; assert_eq 0 "$STATUS" 'dismissed objection no longer blocks T0'
        assert_contains "$OUTPUT" '"reviews":[]'
        assert_contains "$OUTPUT" '"blocking":[]'
        echo 'unrelated rewrite' > .prdkit/history/log.md; git commit -qam 'shared log is not automatically exempt'
        fx_pr 7 "$(git rev-parse HEAD)"; online; assert_eq 1 "$STATUS" 'T0 must qualify structurally'
        assert_contains "$OUTPUT" 'T0 is docs only'
        continue
    fi
    assert_eq 1 "$STATUS" "$level without approval fails"
    fx_owner_review 7 APPROVED "$h"; online
    assert_eq 1 "$STATUS" "$level owner-only approval is not independent"
    assert_contains "$OUTPUT" 'requires an independent review-publishers'
    printf '[]\n' > "$GH_STUB_DIR/reviews/7.json"
    publisher_review APPROVED "$h"; online
    if [ "$level" != T3 ]; then assert_eq 0 "$STATUS" "$level independent approval suffices"; continue; fi
    assert_eq 1 "$STATUS" 'publisher alone cannot approve T3'
    assert_contains "$OUTPUT" 'also requires a review-owner'
    fx_owner_review 7 APPROVED "$BASE"; online; assert_eq 1 "$STATUS" 'older owner approval cannot qualify'
    fx_owner_review 7 APPROVED "$h"; online; assert_eq 0 "$STATUS" 'distinct publisher and owner approve T3'
    fx_owner_review 7 CHANGES_REQUESTED "$h" '{"author":{"databaseId":1005}}'
    online; assert_eq 1 "$STATUS" 'another owner objects despite both T3 approvals'
    assert_contains "$OUTPUT" '"blocking":[{"reviewer":1005,'
    dismiss_review "$(jq -r 'last.fullDatabaseId' "$GH_STUB_DIR/reviews/7.json")"
    fx_pr 7 "$h" '{"author":{"databaseId":1003}}'; online; assert_eq 1 "$STATUS" 'PR author cannot approve as owner'
    fx_pr 7 "$h"
    fx_owner_review 7 DISMISSED "$h"; online; assert_eq 1 "$STATUS" 'dismissal removes the owner approval'
    fx_owner_review 7 APPROVED "$h"; publisher_review CHANGES_REQUESTED "$h"
    online; assert_eq 1 "$STATUS" 'owner cannot compensate for publisher revocation'
done
it 'objections survive a push until their own dismissal or the objector approves the new head'
for level in T0 T1; do
    git checkout -q --detach "$BASE"
    mkdir -p specs/changes
    printf '# Change\n**Tier**: %s\n## State\n' "$level" > specs/changes/001-reviewed.md
    git add -A; git commit -qm "$level record"
    old="$(git rev-parse HEAD)"; fx_pr 7 "$old"
    f="$GH_STUB_DIR/reviews/7.json"; printf '[]\n' > "$f"
    publisher_review CHANGES_REQUESTED "$old"; objection="$(jq -r 'last.fullDatabaseId' "$f")"
    git commit -q --allow-empty -m 'new PR head'; h="$(git rev-parse HEAD)"; fx_pr 7 "$h"
    online; assert_eq 1 "$STATUS" "$level push alone cannot clear an objection"
    assert_contains "$OUTPUT" "\"blocking\":[{\"reviewer\":1001,\"review\":\"$objection\",\"role\":\"publisher\",\"commit\":\"$old\"}]"
    publisher_review APPROVED "$h" "$second"; online; assert_eq 1 "$STATUS" "$level another publisher cannot clear it"
    publisher_review APPROVED "$old"; publisher_review COMMENTED "$h"; online
    assert_eq 1 "$STATUS" "$level old-head approval and new-head comment cannot clear it"
    publisher_review DISMISSED "$h"; online; assert_eq 1 "$STATUS" "$level unrelated dismissal cannot clear it"
    publisher_review CHANGES_REQUESTED "$h"; newer="$(jq -r 'last.fullDatabaseId' "$f")"
    dismiss_review "$newer"; online; assert_eq 1 "$STATUS" "$level dismissing only the newer objection leaves the original"
    cp "$f" "$f.before"
    dismiss_review "$objection"; online; assert_eq 0 "$STATUS" "$level dismissal of the objection itself clears it"
    mv "$f.before" "$f"
    publisher_review APPROVED "$h"; GH_STUB_PAGE_SIZE=1 online
    assert_eq 0 "$STATUS" "$level later exact-head approval by the objector clears it across pages"
    assert_contains "$OUTPUT" '"blocking":[]'
done

owner_policy() {
    { git show "$BASE:.prdkit/memory/config.md"; printf '%s\n' "$@"; } |
        trusted_edit refs/remotes/origin/main .prdkit/memory/config.md
}

assert_no_owner_carry() {
    # Carry evidence is top-level; review_tier.owner_approval_required describes policy.
    assert_eq true "$(jq -s 'length == 1 and (.[0] | type == "object" and
        all(keys[]; startswith("owner_approval") | not))' <<< "$OUTPUT")" "$OUTPUT"
}

it 'only trusted per-PR policy lets a T3 owner approval carry to a descendant'
git checkout -q --detach "$BASE"
mkdir -p specs/changes
printf '# Change\n**Tier**: T3\n## State\n' > specs/changes/001-reviewed.md
echo '- owner-approval: per-pr' >> .prdkit/memory/config.md
git add -A; git commit -qm 'T3 implementation'
approved="$(git rev-parse HEAD)"
printf 'ordinary follow-up\n' > source.txt
git add source.txt; git commit -qm 'fix "quoted" output'
git commit -q --allow-empty -m 'close review round'
h="$(git rev-parse HEAD)"; fx_pr 7 "$h"
f="$GH_STUB_DIR/reviews/7.json"; printf '[]\n' > "$f"
publisher_review APPROVED "$h"; fx_owner_review 7 APPROVED "$approved"
rid="$(jq -r 'last.fullDatabaseId' "$f")"
online; assert_eq 1 "$STATUS" 'missing key defaults to exact-head despite the candidate edit'
assert_contains "$OUTPUT" "requires a review-owner APPROVED review on the exact PR head $h"
assert_no_owner_carry
implicit="$(jq -c 'del(.policy_at)' <<< "$OUTPUT")"
owner_policy '- owner-approval: exact-head'
online; assert_eq 1 "$STATUS" 'explicit exact-head also refuses'
assert_eq "$implicit" "$(jq -c 'del(.policy_at)' <<< "$OUTPUT")" 'explicit and implicit exact-head have the same verdict'
owner_policy '- owner-approval: per-pr'
GH_STUB_PAGE_SIZE=1 online; assert_eq 0 "$STATUS" "$OUTPUT"
assert_eq "per-pr 1003 $rid $approved 0" \
    "$(jq -r '.owner_approval | [.mode,.reviewer,.review,.commit,.more] | join(" ")' <<< "$OUTPUT")"
assert_eq false "$(jq '.owner_approval | has("base")' <<< "$OUTPUT")"
assert_eq "publisher owner" "$(jq -r '[.reviews[].role]|join(" ")' <<< "$OUTPUT")"
commits="$(git log --format='%h %s' "$approved..$h")"
assert_eq "$commits" "$(jq -r '.owner_approval.commits_since[]' <<< "$OUTPUT")"
run bash "$CHECK" --pr "$PR" 001-reviewed
assert_eq 0 "$STATUS"; assert_contains "$OUTPUT" "owner approval is per-PR, given on $approved"
while IFS= read -r line; do assert_contains "$OUTPUT" "  $line"; done <<< "$commits"

it 'the latest deciding owner review is replayed across commits and pages'
fx_owner_review 7 COMMENTED "$h"; online; assert_eq 0 "$STATUS" 'comment is not a deciding review'
fx_review 7 draft '{"state":"PENDING","submittedAt":null}'; online; assert_eq 0 "$STATUS" 'pending is ignored'
fx_owner_review 7 CHANGES_REQUESTED "$approved" '{"submittedAt":"2026-02-01T00:00:00Z"}'
fx_owner_review 7 APPROVED "$h" # appears last, but submitted before the objection
GH_STUB_PAGE_SIZE=1 online; assert_eq 1 "$STATUS" 'later objection on an earlier SHA voids approval'
assert_contains "$OUTPUT" '"blocking":[{"reviewer":1003,'
fx_owner_review 7 APPROVED "$approved" '{"submittedAt":"2026-02-02T00:00:00Z"}'
rid="$(jq -r 'last.fullDatabaseId' "$f")"
online; assert_eq 0 "$STATUS" 'later qualifying approval from the objector restores it'
assert_contains "$OUTPUT" '"blocking":[]'
dismiss_review "$rid"; online; assert_eq 1 "$STATUS" 'the latest dismissed approval does not count or restore an older approval'
assert_not_contains "$OUTPUT" '"owner_approval"'
fx_owner_review 7 APPROVED "$h" '{"submittedAt":"2026-02-03T00:00:00Z"}'
run bash "$CHECK" --pr "$PR" 001-reviewed
assert_eq 0 "$STATUS"; exact_text="$OUTPUT"
assert_not_contains "$OUTPUT" 'per-PR'
online; assert_eq 0 "$STATUS"; exact_json="$(jq -c 'del(.policy_at)' <<< "$OUTPUT")"
assert_not_contains "$OUTPUT" '"owner_approval"'
owner_policy '- owner-approval: exact-head'
run bash "$CHECK" --pr "$PR" 001-reviewed
assert_eq "$exact_text" "$OUTPUT" 'clean exact-head approval prints the same in both modes'
online; assert_eq "$exact_json" "$(jq -c 'del(.policy_at)' <<< "$OUTPUT")"
owner_policy '- owner-approval: per-pr'

it 'per-PR does not credit old publisher, non-owner or rewritten approvals'
printf '[]\n' > "$f"
publisher_review APPROVED "$approved"; fx_owner_review 7 APPROVED "$approved"
online; assert_eq 1 "$STATUS"; assert_contains "$OUTPUT" 'requires an independent review-publishers APPROVED review'
printf '[]\n' > "$f"
publisher_review APPROVED "$h"; fx_owner_review 7 APPROVED "$approved" '{"author":{"databaseId":1009}}'
online; assert_eq 1 "$STATUS"; assert_contains "$OUTPUT" 'requires a review-owner APPROVED review under per-PR policy'
rewritten="$(git commit-tree "$approved^{tree}" -p "$BASE" -m 'old version of this PR')"
fx_owner_review 7 APPROVED "$approved"; fx_owner_review 7 APPROVED "$rewritten"
online; assert_eq 1 "$STATUS" 'latest approval on rewritten history cannot carry or restore the prior one'
assert_eq "$rewritten" "$(jq -r '.owner_approval_not_ancestors[]' <<< "$OUTPUT")"
assert_eq missing "$(jq -r '.approval_obligations.items[1].status' <<< "$OUTPUT")"
run bash "$CHECK" --pr "$PR" 001-reviewed
assert_contains "$OUTPUT" "approval on $rewritten does not carry over: not a verified ancestor of $h"
fx_owner_review 7 APPROVED "$approved" '{"author":{"databaseId":1005}}'
online; assert_eq 0 "$STATUS" 'a different eligible owner can still satisfy the minimum'
assert_eq 1005 "$(jq '.owner_approval.reviewer' <<< "$OUTPUT")"
fx_owner_review 7 CHANGES_REQUESTED "$approved"
online; assert_eq 1 "$STATUS" 'another owner approval cannot clear the objector'
assert_eq 1003 "$(jq '.blocking[].reviewer' <<< "$OUTPUT")"

it 'invalid or duplicate owner policy fails closed'
for value in '' sticky 'per-pr exact-head' Exact-head; do
    owner_policy "- owner-approval: $value"
    online; assert_eq 1 "$STATUS"; assert_contains "$OUTPUT" 'Expected one owner-approval value'
    assert_contains "$OUTPUT" '"authority":"unavailable"'
done
owner_policy '- owner-approval: per-pr' '- owner-approval: per-pr'
online; assert_eq 1 "$STATUS"; assert_contains "$OUTPUT" 'Expected one owner-approval value'
owner_policy '- owner-approval: per-pr' '- Owner-Approval: exact-head'
online; assert_eq 1 "$STATUS"; assert_contains "$OUTPUT" 'Invalid owner-approval key'
owner_policy '- **owner-approval**: per-pr'
online; assert_eq 1 "$STATUS"; assert_contains "$OUTPUT" 'Invalid owner-approval key'
for unrelated in '- owner-approval-note: keep approvals current' '- owner-approval_x: per-pr' \
    'Set owner-approval: per-pr only before production.' '- review-notes: owner-approval=per-pr is pre-production only'; do
    owner_policy "$unrelated"
    online; assert_not_contains "$OUTPUT" '"authority":"unavailable"'
    assert_not_contains "$OUTPUT" 'owner-approval key'
done
owner_policy '- owner-approval: per-pr'

it 'per-PR commit evidence lists the first 20 lines in git log order'
for i in {1..22}; do git commit -q --allow-empty -m "follow-up $i"; done
h="$(git rev-parse HEAD)"; fx_pr 7 "$h"
printf '[]\n' > "$f"
publisher_review APPROVED "$h"; fx_owner_review 7 APPROVED "$approved"
online; assert_eq 0 "$STATUS" "$OUTPUT"
assert_eq 20 "$(jq '.owner_approval.commits_since|length' <<< "$OUTPUT")"
assert_eq 4 "$(jq '.owner_approval.more' <<< "$OUTPUT")"
assert_eq "$(git log --format='%h %s' -20 "$approved..$h")" \
    "$(jq -r '.owner_approval.commits_since[]' <<< "$OUTPUT")"
run bash "$CHECK" --pr "$PR" 001-reviewed
assert_eq 0 "$STATUS"; assert_contains "$OUTPUT" '  +4 more'
assert_not_contains "$OUTPUT" 'fix "quoted" output'

carry_reviews() { # approval commit; publish the current fixture head and reset reviews
    h="$(git rev-parse HEAD)"; fx_pr 7 "$h"
    printf '[]\n' > "$f"
    publisher_review APPROVED "$h"; fx_owner_review 7 APPROVED "$1"
}
assert_policy_carry_refused() { # first policy commit and Git's displayed path
    online
    assert_eq 1 "$STATUS" "$_CURRENT"
    assert_eq "fail host publisher" \
        "$(jq -r '[.result,.authority,.reviews[].role] | join(" ")' <<< "$OUTPUT")"
    assert_eq "$1 $2" "$(jq -r '.owner_approval_policy_change | [.commit,.path] | join(" ")' <<< "$OUTPUT")"
    assert_not_contains "$OUTPUT" '"owner_approval":'
    run bash "$CHECK" --pr "$PR" 001-reviewed
    assert_eq 1 "$STATUS"
    assert_contains "$OUTPUT" "$1 ($2)"
    assert_contains "$OUTPUT" "fresh owner approval on the exact head $h"
}

it 'a carried owner approval stops at the oldest policy edit, not the latest edit'
git checkout -q --detach "$approved"
git commit -q --allow-empty -m 'ordinary follow-up before policy'
printf '\nPolicy update.\n' >> .prdkit/memory/config.md
git add .prdkit/memory/config.md; git commit -qm 'first policy edit'
first_policy="$(git rev-parse HEAD)"
printf '\nSecond update.\n' >> .prdkit/memory/config.md
git add .prdkit/memory/config.md; git commit -qm 'second policy edit'
carry_reviews "$approved"
assert_policy_carry_refused "$first_policy" .prdkit/memory/config.md

it 'an exact-head owner approval still counts with policy edits'
fx_owner_review 7 APPROVED "$h" '{"author":{"databaseId":1005}}'
online; assert_eq 0 "$STATUS" "$OUTPUT"
assert_eq 'publisher owner' "$(jq -r '[.reviews[].role] | join(" ")' <<< "$OUTPUT")"
assert_no_owner_carry

it 'a carried approval does not cover a kit gitlink update'
git checkout -q --detach "$approved"
git rm -qr .product-kit
git update-index --add --cacheinfo "160000,$BASE,.product-kit"
git commit -qm 'pin kit'
link_approved="$(git rev-parse HEAD)"
git update-index --cacheinfo "160000,$approved,.product-kit"
git commit -qm 'update kit pin'
carry_reviews "$link_approved"
git config diff.ignoreSubmodules all
assert_policy_carry_refused "$h" .product-kit
git config --unset diff.ignoreSubmodules

it 'a carried approval does not cover a workflow file, including spaces in its path'
git checkout -q --detach "$approved"
mkdir -p .github/workflows
printf 'name: example\n' > '.github/workflows/check changes.yml'
git add .github/workflows; git commit -qm 'add review workflow'
carry_reviews "$approved"
assert_policy_carry_refused "$h" '.github/workflows/check changes.yml'

it 'trusted governance extensions block owner carry on PR edits'
before_governance="$(git rev-parse refs/remotes/origin/main)"
printf '%s\n' '{"version":2,"policy_paths":["team rules"],"trust_paths":["gate"]}' |
    trusted_edit refs/remotes/origin/main .prdkit/memory/review-merge.json
for surface in 'team rules' gate; do
    git checkout -q --detach "$approved"
    mkdir -p "$surface"
    printf 'edit\n' > "$surface/example"
    git add "$surface" && git commit -qm 'edit declared surface' || exit 1
    carry_reviews "$approved"
    assert_policy_carry_refused "$h" "$surface/example"
done
printf '{"version":3}\n' | trusted_edit refs/remotes/origin/main .prdkit/memory/review-merge.json
online
assert_eq 1 "$STATUS" "$OUTPUT"
assert_contains "$OUTPUT" 'Cannot determine trusted governance paths'
assert_not_contains "$OUTPUT" 'fetch the complete local history'
git update-ref refs/remotes/origin/main "$before_governance"

it 'a carried approval treats a quoted raw path as policy'
git checkout -q --detach "$approved"
odd_path="$(printf 'odd-\303\251.txt')"
printf 'follow-up\n' > "$odd_path"
git add "$odd_path"; git commit -qm 'add file with an odd path'
carry_reviews "$approved"
git config core.quotePath false
assert_policy_carry_refused "$h" '"odd-\303\251.txt"'
git config --unset core.quotePath

stage_close_reviewed() { # stage the two paths that close-change.sh commits
    mkdir -p .prdkit/history/log
    printf -- '- 2026-01-03 001-reviewed: reviewed — delivered — %s\n' "$PR" > .prdkit/history/log/001-reviewed.md
    git rm -q specs/changes/001-reviewed.md
    git add .prdkit/history/log/001-reviewed.md
}
close_reviewed() {
    stage_close_reviewed && git commit -qm '001-reviewed: close (log entry, record deleted)'
}

it 'a carried approval survives review fixes and closing the change'
git checkout -q --detach "$approved"
printf 'fix a review finding\n' > source.txt
git add source.txt; git commit -qm 'fix review finding'
close_reviewed
carry_reviews "$approved"
online; assert_eq 0 "$STATUS" "$OUTPUT"
assert_eq "per-pr $approved 2" \
    "$(jq -r '.owner_approval | [.mode,.commit,(.commits_since|length)] | join(" ")' <<< "$OUTPUT")"
assert_not_contains "$OUTPUT" '"owner_approval_policy_change"'

it 'closing the change does not exempt other history paths'
git checkout -q --detach "$approved"
close_reviewed
printf -- '- 2026-01-03 003-other: completed\n' > .prdkit/history/log/003-other.md
git add .prdkit/history/log/003-other.md; git commit -qm 'record another change'
carry_reviews "$approved"
assert_policy_carry_refused "$h" .prdkit/history/log/003-other.md
git checkout -q --detach "$approved"
close_reviewed
closed="$(git rev-parse HEAD)"
printf -- '- 2026-01-03 003-other: completed\n' >> .prdkit/history/log.md
git add .prdkit/history/log.md; git commit -qm 'edit the shared log'
carry_reviews "$approved"
assert_policy_carry_refused "$h" .prdkit/history/log.md
git checkout -q --detach "$closed"
printf -- '- 2026-01-03 001-reviewed: reviewed\n' > .prdkit/history/log/001-reviewed.md
git add .prdkit/history/log/001-reviewed.md; git commit -qm 'edit own entry'
carry_reviews "$approved"
online; assert_eq 0 "$STATUS" "an edit to the change's own entry stays bookkeeping: $OUTPUT"

it 'a carried approval accepts policy changes that match the merged trusted base, not its tip'
per_pr_base="$(git rev-parse origin/main)"
git checkout -q --detach "$per_pr_base"
mkdir -p .github/workflows
printf 'name: old check\n' > .github/workflows/old.yml
git add .github/workflows; git commit -qm 'baseline workflow'
merge_fork="$(git rev-parse HEAD)"
git checkout "$approved" -- specs/changes/001-reviewed.md
git commit -qm 'implement change'
merge_approved="$(git rev-parse HEAD)"

git checkout -q --detach "$merge_fork"
mkdir -p .prdkit/history/log
history_path='.prdkit/history/log/002-[closed].md'
printf -- '- 2026-01-02 002-earlier: completed\n' > "$history_path"
git add -- "$history_path"; git commit -qm 'record a completed change'
printf '\nBase policy update.\n' >> .prdkit/memory/config.md
git rm -q .github/workflows/old.yml
git add .prdkit/memory/config.md; git commit -qm 'update base policy'
merged_base="$(git rev-parse HEAD)"
git update-ref refs/remotes/origin/main "$merged_base"
{ git show "$merged_base:.prdkit/memory/config.md"; printf '\nNot merged yet.\n'; } |
    trusted_edit refs/remotes/origin/main .prdkit/memory/config.md

git checkout -q --detach "$merge_approved"
git merge -q --no-ff -m 'update from trusted base' "$merged_base"
printf 'ordinary follow-up after updating\n' > source.txt
git add source.txt; git commit -qm 'follow up after update'
merged_head="$(git rev-parse HEAD)"
assert_eq "$merged_base" "$(git merge-base origin/main "$merged_head")"
carry_reviews "$merge_approved"
online; assert_eq 0 "$STATUS" "$OUTPUT"
assert_eq "$merge_approved $merged_base" \
    "$(jq -r '.owner_approval | [.commit,.base] | join(" ")' <<< "$OUTPUT")"
assert_not_contains "$OUTPUT" '"owner_approval_policy_change"'

it 'a PR policy change introduced by merging the base is attributed to the merge commit'
git checkout -q --detach "$merge_approved"
git merge -q --no-ff --no-commit "$merged_base"
mkdir -p .github/workflows
printf 'name: new check\n' > .github/workflows/new.yml
git add .github/workflows; git commit -qm 'merge with a PR workflow edit'
carry_reviews "$merge_approved"
assert_policy_carry_refused "$h" .github/workflows/new.yml

it 'a merge resolution that differs from the trusted base voids carry'
git checkout -q --detach "$merge_approved"
git merge -q --no-ff --no-commit "$merged_base"
printf '\nDifferent resolution.\n' >> .prdkit/memory/config.md
git add .prdkit/memory/config.md; git commit -qm 'merge with a different policy resolution'
carry_reviews "$merge_approved"
assert_policy_carry_refused "$merged_base" .prdkit/memory/config.md

it 'a clean merge of approved PR and base edits to the same path still needs fresh approval'
git checkout -q --detach "$merge_approved"
{ printf '# PR policy notes\n'; git show HEAD:.prdkit/memory/config.md; } > .prdkit/memory/config.md
git add .prdkit/memory/config.md; git commit -qm 'document PR policy changes'
same_path_approved="$(git rev-parse HEAD)"
git merge -q --no-ff -m 'combine two policy edits' "$merged_base"
carry_reviews "$same_path_approved"
assert_policy_carry_refused "$merged_base" .prdkit/memory/config.md

it 'a mode difference from the trusted base voids carry even with identical blob content'
git checkout -q --detach "$merged_head"
chmod +x "$history_path"
git update-index --chmod=+x -- "$history_path"
git commit -qm 'change mode only'
carry_reviews "$merge_approved"
assert_policy_carry_refused "$(git rev-parse "$merged_base^")" "$history_path"

it 'a carried owner approval needs one trusted merge base even without a net policy change'
feature_tip="$(git commit-tree "$merge_approved^{tree}" -p "$merge_approved" -p "$merged_base" -m 'feature integrates target')"
target_tip="$(git commit-tree "$merged_base^{tree}" -p "$merged_base" -p "$merge_approved" -m 'target integrates feature')"
git update-ref refs/remotes/origin/main "$target_tip"
git checkout -q --detach "$feature_tip"
carry_reviews "$merge_approved"
online; assert_eq 1 "$STATUS"
assert_contains "$OUTPUT" 'multiple merge bases'
assert_contains "$OUTPUT" "fresh owner approval on the exact head $h"
assert_not_contains "$OUTPUT" '"owner_approval"'
assert_not_contains "$OUTPUT" '"owner_approval_policy_change"'
assert_not_contains "$OUTPUT" 'touches the policy surface'
mkdir -p .github/workflows
printf 'on: push\n' > .github/workflows/ambiguous.yml
git add .github/workflows/ambiguous.yml; git commit -qm 'add workflow after integration'
ambiguous_policy="$(git rev-parse HEAD)"
carry_reviews "$merge_approved"
online; assert_eq 1 "$STATUS"
assert_contains "$OUTPUT" 'multiple merge bases'
assert_eq "$ambiguous_policy .github/workflows/ambiguous.yml" \
    "$(jq -r '.owner_approval_policy_change | [.commit,.path] | join(" ")' <<< "$OUTPUT")"
assert_not_contains "$OUTPUT" '"owner_approval":'
run bash "$CHECK" --pr "$PR" 001-reviewed
assert_eq 1 "$STATUS"
assert_contains "$OUTPUT" "single trusted merge base for the carried T3 owner approval on $merge_approved, and $ambiguous_policy (.github/workflows/ambiguous.yml) touches the policy surface"
git update-ref refs/remotes/origin/main "$per_pr_base"

it 'only net policy changes under the exact prefixes stop a carry'
git checkout -q --detach "$first_policy"
git revert --no-edit "$first_policy" >/dev/null
mkdir -p .github/workflows-notes
printf 'Notes\n' > .github/workflows-notes/review.md
git add .github/workflows-notes; git commit -qm 'add workflow notes outside the policy surface'
carry_reviews "$approved"
online; assert_eq 0 "$STATUS" "$OUTPUT"
assert_eq "$approved" "$(jq -r '.owner_approval.commit' <<< "$OUTPUT")"
assert_not_contains "$OUTPUT" '"owner_approval_policy_change"'

it 'an unreadable carry diff fails closed, even when Git produced output'
real_git="$(command -v git)"
mkdir "$_SCRATCH_CWD/git-fault"
# The isolated governance reader keeps PATH but drops the fixture environment.
printf '#!/usr/bin/env bash\nREAL_GIT=%q\n' "$real_git" > "$_SCRATCH_CWD/git-fault/git"
cat >> "$_SCRATCH_CWD/git-fault/git" <<'SH'
case "$REVIEW_DIFF_FAULT:$*" in
    'diff:'*' diff --raw '*|'diff-tree:'*' diff-tree --raw '*)
        "$REAL_GIT" "$@"
        exit 5 ;;
esac
case "$*" in
    *" ls-tree "*" $REVIEW_TREE_FAULT -- .github/workflows/old.yml"|*" ls-tree $REVIEW_TREE_FAULT")
        if [ -n "$REVIEW_TREE_FAULT" ]; then
            "$REAL_GIT" "$@"
            exit 5
        fi ;;
esac
exec "$REAL_GIT" "$@"
SH
chmod +x "$_SCRATCH_CWD/git-fault/git"
for fault in diff diff-tree; do
    if [ "$fault" = diff ]; then target="$first_policy^"; else target="$first_policy"; fi
    git checkout -q --detach "$target"
    carry_reviews "$approved"
    REAL_GIT="$real_git" REVIEW_DIFF_FAULT="$fault" PATH="$_SCRATCH_CWD/git-fault:$PATH" online
    assert_eq 1 "$STATUS" "$fault read failure must prevent carry"
    assert_eq "fail host publisher" \
        "$(jq -r '[.result,.authority,.reviews[].role] | join(" ")' <<< "$OUTPUT")"
    assert_contains "$OUTPUT" 'Cannot read the policy diff for the carried T3 owner approval'
    assert_contains "$OUTPUT" "fresh owner approval on the exact head $h"
    assert_no_owner_carry
done

it 'an unreadable tree entry is not evidence of a matching policy deletion'
git update-ref refs/remotes/origin/main "$merged_base"
git checkout -q --detach "$merged_head"
carry_reviews "$merge_approved"
for unreadable in "$h" "$merged_base"; do
    REAL_GIT="$real_git" REVIEW_TREE_FAULT="$unreadable" PATH="$_SCRATCH_CWD/git-fault:$PATH" \
        assert_policy_carry_refused "$merged_base" .github/workflows/old.yml
done
git update-ref refs/remotes/origin/main "$per_pr_base"

it 'an unreadable merge base tree voids carry even without policy changes'
git checkout -q --detach "$first_policy^"
carry_reviews "$approved"
REAL_GIT="$real_git" REVIEW_TREE_FAULT="$(git merge-base origin/main "$h")" \
    PATH="$_SCRATCH_CWD/git-fault:$PATH" online
assert_eq 1 "$STATUS"
assert_contains "$OUTPUT" "fresh owner approval on the exact head $h"
assert_not_contains "$OUTPUT" '"owner_approval"'

it 'per-PR policy does not change owner objections at T1 or T2'
for level in T1 T2; do
    git checkout -q --detach "$BASE"
    mkdir -p specs/changes
    printf '# Change\n**Tier**: %s\n## State\n' "$level" > specs/changes/001-reviewed.md
    git add -A; git commit -qm "$level record"
    approved="$(git rev-parse HEAD)"
    git commit -q --allow-empty -m 'new exact head'
    h="$(git rev-parse HEAD)"; fx_pr 7 "$h"; printf '[]\n' > "$f"
    publisher_review APPROVED "$h"
    fx_owner_review 7 CHANGES_REQUESTED "$approved"; fx_owner_review 7 APPROVED "$approved"
    online; assert_eq 1 "$STATUS" "$level requires an exact-head approval to clear the owner's objection"
    assert_contains "$OUTPUT" '"blocking":[{"reviewer":1003,'
    fx_owner_review 7 APPROVED "$h"; online; assert_eq 0 "$STATUS" "$OUTPUT"
done

owner_comment() { # body timestamp [author ID] [extra host fields]
    local extra="${4:-}"
    jq --arg body "$1" --arg at "$2" --argjson author "${3:-1003}" --argjson extra "${extra:-null}" '
        ((last.fullDatabaseId // "2000" | tonumber) + 1 | tostring) as $id |
        . + [({fullDatabaseId:$id,body:$body,createdAt:$at,updatedAt:$at,lastEditedAt:null,
            author:{__typename:"User",databaseId:$author},url:("https://github.com/owner/repo/pull/7#issuecomment-"+$id)} * ($extra // {}))]
    ' "$comments" > "$comments.next" && mv "$comments.next" "$comments"
}
reset_opt_in() {
    printf '[]\n' > "$comments"
    carry_reviews "$1"
}
assert_opt_in_exact_required() {
    online
    assert_eq 1 "$STATUS" "$_CURRENT"
    assert_contains "$OUTPUT" '"authority":"host"'
    assert_contains "$OUTPUT" "requires a review-owner APPROVED review on the exact PR head $h"
    assert_not_contains "$OUTPUT" '"owner_approval":'
}

it 'only the trusted config enables exact-head-opt-in; all three values parse'
mkdir "$GH_STUB_DIR/comments"; comments="$GH_STUB_DIR/comments/7.json"
carry='owner-approval: carry'; exact_line='owner-approval: exact-head'
hint='This repository allows owner-approval: carry'
t1='2026-01-03T00:00:00Z'; t2='2026-01-04T00:00:00Z'; t3='2026-01-05T00:00:00Z'
owner_policy '- owner-approval: exact-head-opt-in'
git checkout -q --detach origin/main
git checkout "$merge_approved" -- specs/changes/001-reviewed.md
git commit -qm 'implement T3 change'; opt_approved="$(git rev-parse HEAD)"
git commit -q --allow-empty -m "$carry"
opt_head="$(git rev-parse HEAD)"
reset_opt_in "$opt_approved"
for mode in exact-head exact-head-opt-in per-pr; do
    owner_policy "- owner-approval: $mode"
    online
    assert_contains "$OUTPUT" '"authority":"host"' "$mode parses"
done
owner_policy '- owner-approval: sticky'
online; assert_eq 1 "$STATUS"
assert_contains "$OUTPUT" 'exact-head, exact-head-opt-in or per-pr'
git update-ref refs/remotes/origin/main "$BASE"
: > "$GH_STUB_DIR/requests"
owner_comment "$carry" "$t1"
assert_opt_in_exact_required
assert_not_contains "$OUTPUT" "$hint"
assert_not_contains "$(cat "$GH_STUB_DIR/requests")" PrdkitOwnerComments
owner_policy '- owner-approval: exact-head-opt-in'

it 'an owner comment on a later page enables carry with its provenance'
reset_opt_in "$opt_approved"
owner_comment 'Earlier discussion.' "$t1"
owner_comment $'I expect follow-ups.\r\nowner-approval: carry  \r\nThanks.' "$t2"
: > "$GH_STUB_DIR/requests"
GH_STUB_PAGE_SIZE=1 online; assert_eq 0 "$STATUS" "$_CURRENT"
assert_contains "$(cat "$GH_STUB_DIR/requests")" 'page PrdkitOwnerComments pr=7 after=cursor-1'
assert_contains "$(cat "$GH_STUB_DIR/requests")" 'body createdAt updatedAt lastEditedAt url'
assert_contains "$(cat "$GH_STUB_DIR/requests")" 'state submittedAt commit { oid } author { __typename'
assert_eq "exact-head-opt-in $opt_approved 0 comment 2002 https://github.com/owner/repo/pull/7#issuecomment-2002 1003 $t2" \
    "$(jq -r '.owner_approval | [.mode,.commit,.more, (.opt_in | .kind,.id,.url,.author,.at)] | join(" ")' <<< "$OUTPUT")"
assert_eq 'at author id kind url' "$(jq -r '.owner_approval.opt_in | keys | join(" ")' <<< "$OUTPUT")"
assert_eq "$(git log --format='%h %s' "$opt_approved..$h")" "$(jq -r '.owner_approval.commits_since[]' <<< "$OUTPUT")"
assert_eq 'review reviewer role' "$(jq -r '.reviews[]|select(.role=="owner") | keys | join(" ")' <<< "$OUTPUT")"

it 'owner review bodies do not opt in, whether submitted or pending'
reset_opt_in "$opt_approved"
fx_owner_review 7 COMMENTED "$h" "{\"body\":\"$carry\",\"submittedAt\":\"$t1\"}"
assert_opt_in_exact_required
fx_owner_review 7 PENDING "$h" "{\"body\":\"$carry\",\"submittedAt\":null,\"createdAt\":\"$t2\"}"
assert_opt_in_exact_required
jq 'map(del(.body,.url,.createdAt))' "$f" > "$f.next" && mv "$f.next" "$f"
owner_comment "$carry" "$t1"
online; assert_eq 0 "$STATUS" 'the pending review does not interfere with the valid comment'
assert_eq "$t1" "$(jq -r '.owner_approval.opt_in.at' <<< "$OUTPUT")"

it 'untrusted authors, PR text and decorated lines do not opt in'
reset_opt_in "$opt_approved"
fx_pr 7 "$h" "{\"body\":\"$carry\"}"
owner_comment "$carry" "$t1" 1009 '{"author":{"login":"owner"}}'
fx_review 7 "$carry" '{"author":{"__typename":"Bot","databaseId":1003}}'
owner_comment "Please use $carry" "$t1"
owner_comment "$carry today" "$t1"
owner_comment $'> owner-approval: carry\n`owner-approval: carry`\n    owner-approval: carry\nowner-approval: carry\t' "$t1"
assert_opt_in_exact_required
assert_contains "$OUTPUT" "$hint"
assert_eq 2 "$(jq -r '.problems|length' <<< "$OUTPUT")" 'one problem and one hint'

it 'a marker only permits carry for its author'
reset_opt_in "$opt_approved"
printf '[]\n' > "$f"; publisher_review APPROVED "$h"
fx_owner_review 7 APPROVED "$opt_approved" '{"author":{"__typename":"User","databaseId":1005}}'
owner_comment "$carry" "$t1"
assert_opt_in_exact_required
owner_comment "$carry" "$t2" 1005
online; assert_eq 0 "$STATUS" "$_CURRENT"
assert_eq '1005 1005' "$(jq -r '.owner_approval | [.reviewer,.opt_in.author] | join(" ")' <<< "$OUTPUT")"

it 'an edited owner comment cannot opt in, even if it is newest or edited in the same second'
reset_opt_in "$opt_approved"
owner_comment 'Earlier discussion.' "$t1"
owner_comment "$carry" "$t2" 1003 "{\"updatedAt\":\"$t3\"}"
assert_opt_in_exact_required
owner_comment "$carry" "$t3" 1003 "{\"lastEditedAt\":\"$t3\"}"
assert_opt_in_exact_required

it 'edited comments neither replace nor revoke an earlier unedited carry'
reset_opt_in "$opt_approved"
owner_comment "$carry" "$t1"
owner_comment "$carry" "$t2" 1003 "{\"updatedAt\":\"$t3\"}"
online; assert_eq 0 "$STATUS" "$_CURRENT"
assert_eq 2001 "$(jq -r '.owner_approval.opt_in.id' <<< "$OUTPUT")"
owner_comment "$exact_line" "$t2" 1003 "{\"updatedAt\":\"$t3\"}"
online; assert_eq 0 "$STATUS" "$_CURRENT"
assert_eq 2001 "$(jq -r '.owner_approval.opt_in.id' <<< "$OUTPUT")"

it 'missing or invalid comment timestamps cannot opt in and do not invalidate other comments'
for edit in 'del(.[0].createdAt)' 'del(.[0].updatedAt)' \
    '.[0].createdAt="invalid"' '.[0].updatedAt="invalid"' \
    '.[0] |= (.createdAt="2026-02-30T00:00:00Z" | .updatedAt=.createdAt)'; do
    reset_opt_in "$opt_approved"
    owner_comment "$carry" "$t2"
    jq "$edit" "$comments" > "$comments.next" && mv "$comments.next" "$comments"
    assert_opt_in_exact_required
    assert_contains "$OUTPUT" "$hint"
    owner_comment "$carry" "$t1"
    online; assert_eq 0 "$STATUS" "$edit does not invalidate a separate qualifying comment"
    assert_eq 2002 "$(jq -r '.owner_approval.opt_in.id' <<< "$OUTPUT")"
done

it 'exact-head in a comment has no special effect and a deleted carry no longer counts'
reset_opt_in "$opt_approved"
owner_comment "$exact_line" "$t1"
assert_opt_in_exact_required
owner_comment "$carry"$'\n'"$exact_line" "$t2"
owner_comment "$exact_line" "$t3"
online; assert_eq 0 "$STATUS" "$_CURRENT"
assert_eq 2002 "$(jq -r '.owner_approval.opt_in.id' <<< "$OUTPUT")"
jq 'del(.[1])' "$comments" > "$comments.next" && mv "$comments.next" "$comments"
assert_opt_in_exact_required

it 'a later or tied objection or dismissal revokes carry until a newer eligible comment'
after='2026-01-06T00:00:00Z'
for state in CHANGES_REQUESTED DISMISSED; do
    reset_opt_in "$opt_approved"
    owner_comment "$carry" "$t1"
    fx_owner_review 7 "$state" "$opt_approved" "{\"body\":\"$carry\",\"submittedAt\":\"$t2\"}"
    assert_opt_in_exact_required
    if [ "$state" = CHANGES_REQUESTED ]; then
        assert_eq 1003 "$(jq '.blocking[].reviewer' <<< "$OUTPUT")"
    fi
    fx_owner_review 7 APPROVED "$opt_approved" "{\"submittedAt\":\"$t3\"}"
    assert_opt_in_exact_required
    assert_contains "$OUTPUT" "$hint"
    owner_comment "$carry" "$t2"
    assert_opt_in_exact_required
    owner_comment "$carry" "$after" 1003 '{"updatedAt":"2026-01-07T00:00:00Z"}'
    assert_opt_in_exact_required
    owner_comment "$carry" "$after"
    owner_comment "$carry" "$t1"
    online; assert_eq 0 "$STATUS" 'a new marker and qualifying approval restore carry'
    assert_eq "2004 $after" "$(jq -r '.owner_approval.opt_in | [.id,.at] | join(" ")' <<< "$OUTPUT")"
done

it 'unreadable markers cannot supply a missing or revoked owner approval'
printf '[]\n' > "$f"
publisher_review APPROVED "$h"
for state in absent CHANGES_REQUESTED DISMISSED; do
    if [ "$state" != absent ]; then
        fx_owner_review 7 APPROVED "$opt_approved"
        fx_owner_review 7 "$state" "$opt_approved"
    fi
    GH_STUB_FAIL=graphql:PrdkitOwnerComments assert_opt_in_exact_required
    assert_contains "$OUTPUT" 'owner approval opt-in could not be read'
    assert_eq '["complete","satisfied","missing","no-qualifying-review"]' "$(jq -c '.approval_obligations |
        [.coverage,.items[0].status,.items[1].status,.items[1].reason]' <<< "$OUTPUT")" "$state"
done

it 'an unreadable marker matters only for approvals that local history has not ruled out'
owner_facts() {
    jq -c '.approval_obligations |
        [.coverage,.items[0].status,.items[1].status,.items[1].reason,.items[1].evidence]' <<< "$OUTPUT"
}
obsolete='["complete","satisfied","missing","no-qualifying-review",null]'
uncertain='["partial","satisfied","unknown","carry-unavailable",null]'
prior_tip="$(git commit-tree "$h^{tree}" -p "$opt_approved" -m 'before amending the tip')"
run git merge-base --is-ancestor "$prior_tip" "$h"
assert_eq 1 "$STATUS" 'both tips exist but the approved tip is off the branch'
reset_opt_in "$opt_approved"
fx_owner_review 7 APPROVED "$prior_tip"
fx_owner_review 7 COMMENTED "$h"
owner_comment "$carry" "$t1"
assert_opt_in_exact_required
assert_eq "$obsolete" "$(owner_facts)" 'readable marker'
GH_STUB_FAIL=graphql:PrdkitOwnerComments assert_opt_in_exact_required
assert_eq "$obsolete" "$(owner_facts)" 'unreadable marker after rewrite'
assert_not_contains "$OUTPUT" '"owner_approval_not_ancestors"'
fx_owner_review 7 APPROVED "$opt_approved" '{"author":{"databaseId":1005}}'
GH_STUB_FAIL=graphql:PrdkitOwnerComments assert_opt_in_exact_required
assert_eq "$uncertain" "$(owner_facts)" 'a different owner could carry'
reset_opt_in 1111111111111111111111111111111111111111
owner_comment "$carry" "$t1"
assert_opt_in_exact_required
assert_eq "$uncertain" "$(owner_facts)" 'missing object with marker'
GH_STUB_FAIL=graphql:PrdkitOwnerComments assert_opt_in_exact_required
assert_eq "$uncertain" "$(owner_facts)" 'missing object and unreadable marker'

it 'unavailable or incomplete comment pages discard even a valid marker'
reset_opt_in "$opt_approved"
owner_comment "$carry" "$t1"
owner_comment 'A second page.' "$t2"
for fault in graphql:PrdkitOwnerComments graphql:PrdkitOwnerComments:cursor-1; do
    : > "$GH_STUB_DIR/requests"
    GH_STUB_FAIL="$fault" GH_STUB_PAGE_SIZE=1 assert_opt_in_exact_required
    assert_contains "$OUTPUT" 'owner approval opt-in could not be read'
    assert_eq unknown "$(jq -r '.approval_obligations.items[]|select(.role=="owner").status' <<< "$OUTPUT")"
    assert_eq '["partial","satisfied","exact-head","carry-unavailable"]' "$(jq -c '.approval_obligations |
        [.coverage,.items[0].status,.items[0].reason,.items[1].reason]' <<< "$OUTPUT")"
    assert_not_contains "$OUTPUT" "$hint"
    if [[ "$fault" == *cursor-1 ]]; then
        assert_contains "$(cat "$GH_STUB_DIR/requests")" 'endCursor=cursor-1'
    fi
done
query='query PrdkitOwnerComments { fixture }'
route="$GH_STUB_DIR/routes/graphql_PrdkitOwnerComments.json"
GH_STUB_PAGE_SIZE=1 gh api graphql -f query="$query" -F number=7 > "$GH_STUB_DIR/first-comment"
for edit in '.data.repository.pullRequest.comments.pageInfo.hasNextPage=false' \
    '.data.repository.pullRequest.headRefOid="1111111111111111111111111111111111111111"' '.errors=[{"message":"partial"}]'; do
    jq "$edit" "$GH_STUB_DIR/first-comment" > "$route"
    assert_opt_in_exact_required
    assert_contains "$OUTPUT" 'owner approval opt-in could not be read'
done
rm "$route"
fx_owner_review 7 APPROVED "$h"
GH_STUB_FAIL=graphql:PrdkitOwnerComments online
assert_eq 0 "$STATUS" 'comment failure cannot invalidate an exact-head approval'
assert_eq true "$(jq '. as $gate | .approval_obligations |
    .coverage=="complete" and (.items|length)==2 and all(.items[];
        .status=="satisfied" and .reason=="exact-head" and .evidence.given_on==$gate.head and
        (.evidence.review as $id | any($gate.reviews[]; .review==$id)))' <<< "$OUTPUT")"
assert_not_contains "$OUTPUT" '"owner_approval"'
assert_not_contains "$OUTPUT" 'could not be read'

it 'opt-in reuses the merge-aware policy-surface guard'
git update-ref refs/remotes/origin/main "$merged_base"
{ git show "$merged_base:.prdkit/memory/config.md" | sed 's/^- owner-approval: per-pr$/- owner-approval: exact-head-opt-in/'; } |
    trusted_edit refs/remotes/origin/main .prdkit/memory/config.md
git checkout -q --detach "$merged_head"
reset_opt_in "$merge_approved"; owner_comment "$carry" "$t1"
online; assert_eq 0 "$STATUS" "$_CURRENT"
assert_eq "exact-head-opt-in $merge_approved $merged_base" \
    "$(jq -r '.owner_approval|[.mode,.commit,.base]|join(" ")' <<< "$OUTPUT")"
mkdir -p .github/workflows
printf 'name: PR workflow change\n' > .github/workflows/new.yml
git add .github/workflows/new.yml; git commit -qm 'edit review policy'
carry_reviews "$merge_approved"
assert_policy_carry_refused "$h" .github/workflows/new.yml
GH_STUB_FAIL=graphql:PrdkitOwnerComments assert_opt_in_exact_required
assert_eq "$obsolete" "$(owner_facts)" 'a marker cannot override a proven policy change'
assert_not_contains "$OUTPUT" '"owner_approval_policy_change"'
git checkout -q --detach "$merged_head"
printf 'fix a review finding\n' > source.txt
git add source.txt; git commit -qm 'fix review finding'
close_reviewed
reset_opt_in "$merge_approved"; owner_comment "$carry" "$t1"
online; assert_eq 0 "$STATUS" "an opted-in carry survives review fixes and closing the change: $OUTPUT"
assert_eq "exact-head-opt-in $merge_approved" "$(jq -r '.owner_approval|[.mode,.commit]|join(" ")' <<< "$OUTPUT")"

it 'opt-in does not let an older owner approval clear an objection at T2'
owner_policy '- owner-approval: exact-head-opt-in'
git checkout -q --detach origin/main
mkdir -p specs/changes
printf '# Change\n**Tier**: T2\n## State\n' > specs/changes/001-reviewed.md
git add specs; git commit -qm 'implement T2 change'; t2_old="$(git rev-parse HEAD)"
git commit -q --allow-empty -m 'new exact head'
reset_opt_in "$t2_old"
owner_comment "$carry" "$t1"
fx_owner_review 7 CHANGES_REQUESTED "$t2_old" "{\"submittedAt\":\"$t2\"}"
fx_owner_review 7 APPROVED "$t2_old" "{\"body\":\"$carry\",\"submittedAt\":\"$t3\"}"
: > "$GH_STUB_DIR/requests"
online; assert_eq 1 "$STATUS" "$_CURRENT"
assert_eq 1003 "$(jq '.blocking[].reviewer' <<< "$OUTPUT")"
assert_not_contains "$(cat "$GH_STUB_DIR/requests")" PrdkitOwnerComments
fx_owner_review 7 APPROVED "$h" '{"submittedAt":"2026-01-06T00:00:00Z"}'
online; assert_eq 0 "$STATUS" "exact-head approval still clears the objection: $OUTPUT"

it 'legacy modes ignore comment and review-body markers without a comments request'
git checkout -q --detach "$opt_head"
for mode in exact-head per-pr; do
    owner_policy "- owner-approval: $mode"
    reset_opt_in "$opt_approved"
    : > "$GH_STUB_DIR/requests"
    online; before="$OUTPUT"; before_status="$STATUS"
    requests_before="$(cat "$GH_STUB_DIR/requests")"
    : > "$GH_STUB_DIR/requests"
    if [ "$mode" = per-pr ]; then marker="$exact_line"; else marker="$carry"; fi
    owner_comment "$marker" "$t1"
    body_changed="$(jq --arg body "$marker" 'last.body=$body' "$f")"
    printf '%s\n' "$body_changed" > "$f"
    online
    assert_eq "$before_status" "$STATUS" "$mode exit code is unchanged"
    assert_eq "$before" "$OUTPUT" "$mode JSON is unchanged"
    assert_eq "$requests_before" "$(cat "$GH_STUB_DIR/requests")" "$mode requests are unchanged"
    assert_not_contains "$requests_before" PrdkitOwnerComments
    assert_not_contains "$requests_before" 'body createdAt url'
done

it 'a review GitHub moved to a later head counts on the commit it was given on'
git checkout -q --detach "$BASE"; git update-ref refs/remotes/origin/main "$BASE"; owner_policy
git checkout -q --detach refs/remotes/origin/main
mkdir -p specs/changes
printf '# Change\n**Tier**: T3\n## State\n' > specs/changes/001-reviewed.md
git add -A; git commit -qm 'T3 implementation'
given="$(git rev-parse HEAD)"
printf 'later base work\n' | trusted_edit refs/remotes/origin/main base-notes.txt
git merge -q --no-edit refs/remotes/origin/main # update-branch: the PR diff against the base is unchanged
moved="$(git rev-parse HEAD)"
push_activity() { # publish the given activity for the fixture head
    fx_pr 7 "$moved" "$(jq -cn --argjson pushes "$1" '{head:{ref:"update/moved"},pushes:$pushes}')"
}
pushed() { # PR head pushes as "commit at" pairs, oldest first
    local pushes='[]' before
    printf -v before '%040d' 0
    while [ "$#" -gt 0 ]; do
        pushes="$(jq -c --arg before "$before" --arg after "$1" --arg at "$2" \
            '. + [{$before,$after,timestamp:$at}]' <<< "$pushes")"
        before="$1"; shift 2
    done
    push_activity "$pushes"
}
pushed "$given" 2026-01-01T00:00:00Z "$moved" 2026-01-03T00:00:00Z
printf '[]\n' > "$f"
publisher_review APPROVED "$moved" '{"submittedAt":"2026-01-04T00:00:00Z"}'
fx_owner_review 7 APPROVED "$moved" '{"submittedAt":"2026-01-04T00:00:00Z"}'
online; assert_eq 0 "$STATUS" "reviews submitted after the head arrived count: $OUTPUT"
assert_not_contains "$OUTPUT" reviews_repointed
printf '[]\n' > "$f" # GitHub re-points both approvals of the given head to the merge
publisher_review APPROVED "$moved" '{"submittedAt":"2026-01-02T00:00:00Z"}'
fx_owner_review 7 APPROVED "$moved" '{"submittedAt":"2026-01-02T00:00:00Z"}'
online; assert_eq 1 "$STATUS" 'moved reviews do not count at a head nobody reviewed'
assert_contains "$OUTPUT" "requires a review-owner APPROVED review on the exact PR head $moved"
assert_contains "$OUTPUT" 'requires an independent review-publishers APPROVED review'
assert_eq "1001 $moved $given|1003 $moved $given" \
    "$(jq -r '[.reviews_repointed[] | "\(.reviewer) \(.reported) \(.given_on)"] | join("|")' <<< "$OUTPUT")"
run bash "$CHECK" --pr "$PR" 001-reviewed
assert_contains "$OUTPUT" "on $moved, which was pushed after the review; it counts on $given."
owner_policy '- owner-approval: per-pr'
publisher_review APPROVED "$moved" '{"submittedAt":"2026-01-05T00:00:00Z"}'
online; assert_eq 0 "$STATUS" "a moved owner approval carries from the commit it was given on: $OUTPUT"
assert_eq "per-pr $given" "$(jq -r '.owner_approval | "\(.mode) \(.commit)"' <<< "$OUTPUT")"
pushed "$given" 2026-01-01T00:00:00Z "$moved" 2026-01-02T00:00:00Z # a push in the submission second
online; assert_eq 1 "$STATUS" 'a review from the second of a push counts on no commit, not the earlier tip'
assert_eq "unknown unknown" "$(jq -r '[.reviews_repointed[].given_on] | join(" ")' <<< "$OUTPUT")"
assert_eq '["partial","satisfied","unknown","carry-unavailable"]' "$(jq -c \
    '.approval_obligations | [.coverage,.items[0].status,.items[1].status,.items[1].reason]' <<< "$OUTPUT")"
pushed "$moved" 2026-01-02T00:00:00Z # the activity no longer shows the given head; a tie is not later
online; assert_eq 1 "$STATUS" 'a review from the same second as the push is moved, to an unknown commit'
assert_eq "unknown unknown" "$(jq -r '[.reviews_repointed[].given_on] | join(" ")' <<< "$OUTPUT")"
assert_not_contains "$OUTPUT" owner_approval_not_ancestors
assert_contains "$OUTPUT" 'T3 also requires a review-owner APPROVED review under per-PR policy'

it 'the push activity of the head ref is required once a review is submitted'
pushed "$given" 2026-01-01T00:00:00Z
online; assert_eq 1 "$STATUS" 'activity that never shows the head fails closed'
assert_contains "$OUTPUT" 'Cannot read the push activity of owner/repo update/moved'
pushed "$given" 2026-01-01T00:00:00Z "$moved" 2026-02-30T00:00:00Z
online; assert_eq 1 "$STATUS" 'an impossible activity date fails closed'
assert_contains "$OUTPUT" 'Cannot read the push activity of owner/repo update/moved'
pushed "$given" 2026-01-01T00:00:00Z "$moved" 2026-01-01T00:00:00Z
GH_STUB_FAIL='activity?ref=refs%2Fheads%2Fupdate%2Fmoved&per_page=100' online
assert_eq 1 "$STATUS" 'unavailable activity fails closed'
assert_contains "$OUTPUT" 'Cannot read the push activity of owner/repo update/moved'
fx_pr 7 "$moved" '{"head":{"ref":"update/moved","repo":null}}'
online; assert_eq 1 "$STATUS" 'a deleted head repository fails closed'
assert_contains "$OUTPUT" "the PR's head repository is unavailable"
printf '[]\n' > "$f"; fx_review 7 draft '{"state":"PENDING","submittedAt":null}'
online; assert_eq 1 "$STATUS"; assert_not_contains "$OUTPUT" 'head repository'

it 'a T1 publisher approval on the open head still counts after close-change.sh'
git update-ref refs/remotes/origin/main "$BASE"
git checkout -q --detach "$HEAD_SHA"
close_approved="$(git rev-parse HEAD)"
fx_pr 7 "$close_approved"
printf '[]\n' > "$f"
publisher_review APPROVED "$close_approved"
online; assert_eq 0 "$STATUS" "pre-close approval: $OUTPUT"
run bash .prdkit/scripts/bash/close-change.sh --pr "$PR" --date 2026-01-03 001-reviewed "Reviewed — delivered — $PR"
assert_eq 0 "$STATUS" "close writes the bookkeeping commit: $OUTPUT"
close_head="$(git rev-parse HEAD)"
assert_eq "$close_approved" "$(git rev-parse HEAD^)"
moved="$close_head"
pushed "$close_approved" 2026-01-01T00:00:00Z "$close_head" "$t3"
online; assert_eq 0 "$STATUS" "same approval meets the closed head's minimum: $OUTPUT"
assert_eq 'pass T1 false publisher' "$(jq -r '[.result,.tier,.record_open,.reviews[].role]|join(" ")' <<< "$OUTPUT")"

it 'only the validated, two-path close at the last commit can use its parent approval'
record=specs/changes/001-reviewed.md
entry=.prdkit/history/log/001-reviewed.md
git config diff.ignoreSubmodules all
for shape in clean extra-path edited-entry other-id record-edit extra-commit merge mode-change \
    executable-entry executable-record gitlink malformed-entry malformed-record; do
    git checkout -q --detach "$close_approved"
    reviewed="$close_approved"
    case "$shape" in
        edited-entry)
            mkdir -p "$(dirname "$entry")"
            printf -- '- 2026-01-02 001-reviewed: pre-existing entry\n' > "$entry"
            git add -- "$entry"; git commit -qm 'add entry before closing'
            reviewed="$(git rev-parse HEAD)" ;;
        record-edit)
            printf '\nChanged since approval.\n' >> "$record"
            git commit -qam 'edit the record after approval' ;;
        executable-record)
            chmod +x "$record"
            git update-index --chmod=+x -- "$record"
            git commit -qm 'make record executable'
            reviewed="$(git rev-parse HEAD)" ;;
        malformed-record)
            printf '\n**Tier**: T3\n' >> "$record"
            git commit -qam 'give the record a second tier'
            reviewed="$(git rev-parse HEAD)" ;;
    esac
    stage_close_reviewed
    case "$shape" in
        extra-path) printf 'unreviewed\n' >> source.txt; git add source.txt ;;
        other-id) git mv -- "$entry" .prdkit/history/log/003-other.md ;;
        mode-change) chmod +x source.txt; git update-index --chmod=+x -- source.txt ;;
        executable-entry) chmod +x "$entry"; git update-index --chmod=+x -- "$entry" ;;
        gitlink) git update-index --add --cacheinfo "160000,$BASE,dependency" ;;
        malformed-entry) printf 'Second line.\n' >> "$entry"; git add -- "$entry" ;;
    esac
    git commit -qm "close: $shape"
    case "$shape" in
        extra-commit) git commit -q --allow-empty -m 'commit after close' ;;
        merge)
            peer="$(git commit-tree "$reviewed^{tree}" -p "$reviewed" -m 'parallel tip before close')"
            git checkout -q --detach "$(git commit-tree 'HEAD^{tree}' -p "$reviewed" -p "$peer" -m 'close in a merge')" ;;
    esac
    moved="$(git rev-parse HEAD)"
    pushed "$reviewed" "$t1" "$moved" "$t3"
    printf '[]\n' > "$f"
    publisher_review APPROVED "$reviewed" "{\"submittedAt\":\"$t2\"}"
    expected=0; [ "$shape" = clean ] || expected=1
    online; assert_eq "$expected" "$STATUS" "$shape: $OUTPUT"
    assert_eq "$((1 - expected))" "$(jq '.reviews | length' <<< "$OUTPUT")" "$shape: qualifying approval count"
    if [ "$shape" = extra-path ]; then
        publisher_review APPROVED "$moved" '{"submittedAt":"2026-01-06T00:00:00Z"}'
        online; assert_eq 0 "$STATUS" 'a close with extra changes passes with fresh exact-head approval'
    fi
done
git config --unset diff.ignoreSubmodules

it 'the latest submission decides whether a publisher approval counts through close'
git checkout -q --detach "$close_head"
moved="$close_head"
pushed "$close_approved" "$t1" "$close_head" "$t3"
for state in COMMENTED CHANGES_REQUESTED DISMISSED; do
    printf '[]\n' > "$f"
    publisher_review APPROVED "$close_head" "{\"submittedAt\":\"$t2\"}" # repointed to the close
    publisher_review "$state" "$BASE" '{"submittedAt":"2026-01-06T00:00:00Z"}'
    GH_STUB_PAGE_SIZE=1 online; assert_eq 1 "$STATUS" "later $state on another commit defeats carry"
    assert_eq 0 "$(jq '.reviews | length' <<< "$OUTPUT")"
    assert_eq "$close_approved" "$(jq -r '.reviews_repointed[0].given_on' <<< "$OUTPUT")"
    if [ "$state" = CHANGES_REQUESTED ]; then
        assert_eq 1001 "$(jq '.blocking[].reviewer' <<< "$OUTPUT")"
    fi
done
publisher_review APPROVED "$close_head" '{"submittedAt":"2026-01-07T00:00:00Z"}'
online; assert_eq 0 "$STATUS" 'a new exact-head approval still qualifies'

it 'a parent approval carries through close only if the parent was the tip at submission'
printf '[]\n' > "$f"
publisher_review APPROVED "$close_approved" "{\"submittedAt\":\"$t2\"}"
# The branch left the parent before the review and returned to it afterwards.
pushed "$close_approved" 2026-01-02T00:00:00Z "$BASE" "$t1" "$close_approved" 2026-01-04T12:00:00Z "$close_head" "$t3"
online; assert_eq 1 "$STATUS" 'first arrival alone cannot establish the close carry origin'
assert_eq 0 "$(jq '.reviews | length' <<< "$OUTPUT")"
pushed "$close_approved" "$t2" "$close_head" "$t3"
online; assert_eq 1 "$STATUS" 'a push in the submission second leaves the origin unknown'
assert_eq unknown "$(jq -r '.approval_obligations.items[0].status' <<< "$OUTPUT")"
pushed "$close_approved" "$t1" "$close_head" "$t3"
online; assert_eq 0 "$STATUS" "control: the parent was the tip at submission: $OUTPUT"

it 'a close carries mapped design approval but leaves T3 owner rules unchanged'
git show "$BASE:.prdkit/memory/agents.md" | { cat; printf '| design | reviewer |\n'; } |
    trusted_edit refs/remotes/origin/main .prdkit/memory/agents.md
lens_base="$(git rev-parse origin/main)"
git show "$lens_base:.prdkit/memory/config.md" | sed 's/^- review-publishers:.*/- review-lenses: design=bot:1001/' |
    trusted_edit refs/remotes/origin/main .prdkit/memory/config.md
lens_base="$(git rev-parse origin/main)"
git checkout -q --detach "$close_approved"
printf '# Change\n**Tier**: T3\n## State\n' > "$record"
git commit -qam 'raise to T3 before review'
lens_parent="$(git rev-parse HEAD)"
close_reviewed
moved="$(git rev-parse HEAD)"
pushed "$lens_parent" "$t1" "$moved" "$t3"
printf '[]\n' > "$f"
publisher_review APPROVED "$lens_parent" "{\"submittedAt\":\"$t2\"}"
fx_owner_review 7 APPROVED "$lens_parent" "{\"submittedAt\":\"$t2\"}"
online; assert_eq 1 "$STATUS" 'the closing commit still needs an exact-head owner approval by default'
assert_contains "$OUTPUT" "requires a review-owner APPROVED review on the exact PR head $moved"
assert_eq 'design:1001 publisher' "$(jq -r '[.areas[]|"\(.area):\(.reviewer)"] + [.reviews[].role] | join(" ")' <<< "$OUTPUT")"
git show "$lens_base:.prdkit/memory/config.md" | { cat; printf '%s\n' '- owner-approval: per-pr'; } |
    trusted_edit refs/remotes/origin/main .prdkit/memory/config.md
online; assert_eq 0 "$STATUS" "T3 design and owner approvals can both carry: $OUTPUT"
assert_eq "close-parent:$lens_parent per-pr:$lens_parent" "$(jq -r \
    '[.approval_obligations.items[].evidence|"\(.kind):\(.given_on)"]|join(" ")' <<< "$OUTPUT")"
assert_eq "per-pr $lens_parent 1" \
    "$(jq -r '.owner_approval | [.mode,.commit,(.commits_since|length)] | join(" ")' <<< "$OUTPUT")"

it 'a missing push to the closing parent leaves the submission tip unresolved'
push_activity "$(jq -cn --arg earlier "$close_approved" --arg parent "$lens_parent" --arg head "$moved" \
    --arg t1 "$t1" --arg t3 "$t3" '
    [{before:("0"*40),after:$earlier,timestamp:$t1},{before:$parent,after:$head,timestamp:$t3}]')"
online; assert_eq 1 "$STATUS"
assert_eq '["partial","unknown","carry-unavailable","satisfied"]' "$(jq -c \
    '.approval_obligations | [.coverage,.items[0].status,.items[0].reason,.items[1].status]' <<< "$OUTPUT")"
pushed "$lens_parent" "$t1" "$moved" "$t3"

it 'only the built-in T3 lens can carry from the closing parent'
close_config="$(git rev-parse origin/main)"
for explicit in false true; do
    {
        git show "$close_config:.prdkit/memory/config.md"
        if $explicit; then
            printf '%s\n' '- review-path-policy: {"paths":[{"glob":"**","min_tier":"T0"},{"glob":".prdkit/history/log/**","require":["design"]}]}'
        else
            printf '%s\n' '- review-path-policy: {"paths":[{"glob":"**","min_tier":"T0"}]}'
        fi
    } | trusted_edit refs/remotes/origin/main .prdkit/memory/config.md
    online
    if $explicit; then
        assert_eq 1 "$STATUS"; assert_contains "$OUTPUT" 'Missing required lens design'
        assert_eq '["design","missing","exact-head-required",null]' "$(jq -c \
            '.approval_obligations.items[0]|[.lens,.status,.reason,.evidence]' <<< "$OUTPUT")"
        assert_eq '["missing",["builtin-tier","path"],null]' "$(jq -c \
            '.review_path_policy.required_lenses[0]|[.state,[.reasons[].kind],.approval]' <<< "$OUTPUT")"
    else
        assert_eq 0 "$STATUS" "$OUTPUT"
        assert_eq "close-parent $lens_parent" "$(jq -r \
            '.review_path_policy.required_lenses[0].approval|[.kind,.given_on]|join(" ")' <<< "$OUTPUT")"
    fi
    assert_eq 1001 "$(jq '.areas[0].reviewer' <<< "$OUTPUT")" 'ordinary area credit still carries'
done
publisher_review APPROVED "$moved" '{"submittedAt":"2026-01-06T00:00:00Z"}'
online; assert_eq 0 "$STATUS" "$OUTPUT"
assert_eq exact-head "$(jq -r '.review_path_policy.required_lenses[0].approval.kind' <<< "$OUTPUT")"

it 'trusted diff-carry credits the latest publisher approval across a pure base update'
git checkout -q --detach "$BASE"; git update-ref refs/remotes/origin/main "$BASE"
printf '%s\n' {1..12} | trusted_edit refs/remotes/origin/main source.txt
carry_base="$(git rev-parse origin/main)"
git checkout -q --detach "$carry_base"
mkdir -p specs/changes
printf '# Change\n**Tier**: T3\n## State\n' > specs/changes/001-reviewed.md
sed 's/^1$/PR edit/' source.txt > source.new; mv source.new source.txt
git add -A; git commit -qm 'edit source'
given="$(git rev-parse HEAD)"
printf 'unrelated base work\n' | trusted_edit refs/remotes/origin/main base-notes.txt
unchanged_base="$(git rev-parse origin/main)"
git merge -q --no-edit origin/main
moved="$(git rev-parse HEAD)"
pushed "$given" "$t1" "$moved" "$t3"
printf '[]\n' > "$f"
publisher_review APPROVED "$moved" "{\"submittedAt\":\"$t2\"}"
fx_owner_review 7 APPROVED "$moved" '{"submittedAt":"2026-01-06T00:00:00Z"}'
cp "$f" "$f.diff-carry"

: > "$GH_STUB_DIR/requests"
printf '%s\n' '- publisher-approval: diff-carry' >> .prdkit/memory/config.md
online; assert_eq 1 "$STATUS" 'unset policy still requires a fresh publisher approval'
git restore -- .prdkit/memory/config.md
publisher_policy() { # replace the trusted policy snapshot on top of the pure update base
    git update-ref refs/remotes/origin/main "$unchanged_base"
    { git show "$unchanged_base:.prdkit/memory/config.md"; printf '%s\n' "$@"; } |
        trusted_edit refs/remotes/origin/main .prdkit/memory/config.md
}

it 'unset and explicit exact-head preserve the main gate interface'
# To replay against main, set TEST_REVIEW_GATE_BASELINE to the absolute path to
# check-review.sh in a pre-carry main snapshot, with its libraries alongside it.
compat_dir="$(mktemp -d)"; track_tmp "$compat_dir"
capture_gate() {
    local gate="$1" capture="$2" status=0
    shift 2
    : > "$GH_STUB_DIR/requests"
    bash "$gate" "$@" 001-reviewed > "$capture.stdout" 2> "$capture.stderr" || status=$?
    cp "$GH_STUB_DIR/requests" "$capture.requests"
    printf '%s\n' "$status" > "$capture.status"
}
for mode in unset exact-head; do
    if [ "$mode" = exact-head ]; then publisher_policy '- publisher-approval: exact-head'; fi
    for fixture in clean objection stale host-error offline; do
        cp "$f.diff-carry" "$f"
        case "$fixture" in
            clean) publisher_review APPROVED "$moved" '{"submittedAt":"2026-01-06T00:00:00Z"}'; expected=0 ;;
            objection) publisher_review CHANGES_REQUESTED "$moved" '{"submittedAt":"2026-01-06T00:00:00Z"}'; expected=1 ;;
            stale|host-error) expected=1 ;;
            offline) expected=3 ;;
        esac
        for format in json text; do
            args=()
            if [ "$format" = json ]; then args=(--json); fi
            if [ "$fixture" != offline ]; then args+=("--pr" "$PR"); fi
            fault=""
            if [ "$fixture" = host-error ]; then fault=graphql:PrdkitReviews; fi
            label="$mode $fixture $format"
            GH_STUB_FAIL="$fault" capture_gate "$CHECK" "$compat_dir/head" ${args[@]+"${args[@]}"}
            assert_eq "$expected" "$(cat "$compat_dir/head.status")" "$label exit"
            assert_not_contains "$(cat "$compat_dir/head.stdout")" '"publisher_approval"' "$label"
            assert_not_contains "$(cat "$compat_dir/head.stdout")" '"reviews_carried"' "$label"
            assert_not_contains "$(cat "$compat_dir/head.stdout")" 'Publisher approval mode:' "$label"
            if [ -n "${TEST_REVIEW_GATE_BASELINE:-}" ]; then
                GH_STUB_FAIL="$fault" capture_gate "$TEST_REVIEW_GATE_BASELINE" "$compat_dir/main" ${args[@]+"${args[@]}"}
                for stream in stdout stderr requests status; do
                    if cmp -s "$compat_dir/main.$stream" "$compat_dir/head.$stream"; then
                        _ok "$label: $stream matches main"
                    else
                        _no "$label: $stream differs from main"
                    fi
                done
            fi
        done
    done
done
cp "$f.diff-carry" "$f"

diff_carry='- publisher-approval: diff-carry'
publisher_policy "$diff_carry"
enabled_base="$(git rev-parse origin/main)"
online; assert_eq 0 "$STATUS" 'the repointed publisher approval carries from its original commit'
assert_eq "diff-carry:$given" "$(jq -r \
    '.approval_obligations.items[0].evidence|"\(.kind):\(.given_on)"' <<< "$OUTPUT")"
assert_eq true "$(jq --arg given "$given" --arg head "$moved" '
    .publisher_approval.mode == "diff-carry" and
    .reviews_carried == [{review:"1001",reviewer:1001,given_on:$given,head:$head}] and
    .reviews[0] == {review:"1001",reviewer:1001,role:"publisher"} and
    .reviews_repointed[0].given_on == $given' <<< "$OUTPUT")"
run bash "$CHECK" --pr "$PR" 001-reviewed
assert_contains "$OUTPUT" 'Publisher approval mode: diff-carry'
assert_contains "$OUTPUT" "GitHub reports review 1001 by 1001 on $moved, which was pushed after the review; it was given on $given."
assert_contains "$OUTPUT" "Publisher review 1001 by 1001, given on $given, counts at $moved."

it 'a repointed diff-carry approval keeps ordinary credit but cannot satisfy an explicit lens'
{
    git show "$enabled_base:.prdkit/memory/config.md" | sed 's/^- review-publishers:.*/- review-lenses: design=bot:1001/'
    printf '%s\n' '- review-path-policy: {"paths":[{"glob":"**","min_tier":"T0"}],"tiers":{"T3":["design"]}}'
} | trusted_edit refs/remotes/origin/main .prdkit/memory/config.md
git show "$lens_base:.prdkit/memory/agents.md" |
    trusted_edit refs/remotes/origin/main .prdkit/memory/agents.md
online; assert_eq 1 "$STATUS"; assert_contains "$OUTPUT" 'Missing required lens design'
assert_eq '["host","missing",1001,1001]' "$(jq -c \
    '[.authority,.review_path_policy.required_lenses[0].state,.areas[0].reviewer,.reviews_carried[0].reviewer]' <<< "$OUTPUT")"
git update-ref refs/remotes/origin/main "$enabled_base"

it 'push activity cannot promote an approval reported on another commit to the current head'
later="$(git commit-tree "$moved^{tree}" -p "$moved" -m 'temporary head')"
pushed "$moved" "$t1" "$later" "$t3" "$moved" 2026-01-06T00:00:00Z
for mode in exact-head diff-carry; do
    publisher_policy "- publisher-approval: $mode"
    printf '[]\n' > "$f"
    publisher_review APPROVED "$later" "{\"submittedAt\":\"$t2\"}"
    fx_owner_review 7 APPROVED "$later" "{\"submittedAt\":\"$t2\"}"
    online
    assert_eq 1 "$STATUS" "$mode: moved approvals do not pass"
    assert_contains "$OUTPUT" 'requires an independent review-publishers APPROVED review' "$mode: publisher is missing"
    assert_contains "$OUTPUT" "requires a review-owner APPROVED review on the exact PR head $moved" "$mode: T3 owner is missing"
    assert_eq true "$(jq --arg head "$moved" --arg later "$later" '
        .reviews == [] and (.reviews_carried // []) == [] and
        [.reviews_repointed[] | [.reviewer,.reported,.given_on]] ==
        [[1001,$later,$head],[1003,$later,$head]]' <<< "$OUTPUT")" "$mode: moved reviews remain evidence only"
    run bash "$CHECK" --pr "$PR" 001-reviewed
    assert_contains "$OUTPUT" "on $later, which was pushed after the review; it was given on $moved but counts on no commit." \
        "$mode: the text says the moved approval counts on no commit"

    printf '[]\n' > "$f"
    publisher_review APPROVED "$moved" "{\"submittedAt\":\"$t2\"}"
    fx_owner_review 7 APPROVED "$moved" "{\"submittedAt\":\"$t2\"}"
    online
    assert_eq 0 "$STATUS" "$mode: reviews reported on the head still count"
    assert_eq true "$(jq '[.reviews[].role] == ["publisher","owner"] and (.reviews_repointed | not)' <<< "$OUTPUT")"
done

it "a moved review given on the head still withdraws that account's head approval"
publisher_policy '- publisher-approval: exact-head'
printf '[]\n' > "$f"
publisher_review APPROVED "$moved" '{"submittedAt":"2026-01-03T00:00:10Z"}'
fx_owner_review 7 APPROVED "$moved" '{"submittedAt":"2026-01-03T00:00:10Z"}'
publisher_review COMMENTED "$later" '{"submittedAt":"2026-01-03T00:00:20Z"}'
fx_owner_review 7 DISMISSED "$later" '{"submittedAt":"2026-01-03T00:00:20Z"}' # a later approval, dismissed
online; assert_eq 1 "$STATUS" 'a moved comment and a moved dismissed approval clear the head approvals'
assert_contains "$OUTPUT" 'requires an independent review-publishers APPROVED review'
assert_contains "$OUTPUT" "requires a review-owner APPROVED review on the exact PR head $moved"
run bash "$CHECK" --pr "$PR" 001-reviewed
assert_contains "$OUTPUT" "on $later, which was pushed after the review; it counts on $moved."

it 'moved reviews agree with the given-on oracle across generated push activity and reviews'
moved_fixtures="$(jq -cn --arg head "$moved" --arg later "$later" --arg t1 "$t1" --arg t3 "$t3" '
    def at($second): "2026-01-03T00:00:\($second)Z";
    def push($before; $after; $at): {$before,$after,timestamp:$at};
    ("0"*40) as $none | "2026-01-06T00:00:00Z" as $back |
    [{label:"returned head", events:[push($none;$head;$t1), push($head;$later;$t3), push($later;$head;$back)]},
     {label:"feed gap", events:[push($none;$head;$t1), push($head;$later;$t3)]},
     {label:"push in a submission second",
      events:[push($none;$head;$t1), push($head;$later;at("20")), push($later;$head;$back)]}] as $feeds |
    {reported:$head,state:"APPROVED"} as $approval |
    [[], [$approval], (("APPROVED","COMMENTED","DISMISSED","CHANGES_REQUESTED") as $state |
        {reported:$later,$state} | [.], [$approval,.], [.,$approval])] |
    map(to_entries | map(.value + {at:at(["10","20"][.key])})) as $sequences |
    $feeds[] as $feed | range(0; $sequences|length) as $i |
    {label:"\($feed.label) \($i)", events:$feed.events,
     publisher:$sequences[$i], owner:$sequences[($i + 5) % ($sequences|length)]}')" || exit 1
for mode in exact-head diff-carry; do
    publisher_policy "- publisher-approval: $mode"
    while IFS= read -r fixture; do
        label="$mode $(jq -r .label <<< "$fixture")"
        push_activity "$(jq -c .events <<< "$fixture")"
        printf '[]\n' > "$f"
        while IFS=' ' read -r state reported at; do
            publisher_review "$state" "$reported" "{\"submittedAt\":\"$at\"}"
        done < <(jq -r '.publisher[] | "\(.state) \(.reported) \(.at)"' <<< "$fixture")
        while IFS=' ' read -r state reported at; do
            fx_owner_review 7 "$state" "$reported" "{\"submittedAt\":\"$at\"}"
        done < <(jq -r '.owner[] | "\(.state) \(.reported) \(.at)"' <<< "$fixture")
        # A review counts on the commit it was given on, but a moved approval never counts on the head.
        # A change request on any commit blocks until a later approval counts.
        expected="$(jq -c --arg head "$moved" '
            (.events | sort_by(.timestamp)) as $pushes |
            ($pushes | group_by(.after) | map({key:.[0].after, value:(map(.timestamp)|min)}) | from_entries) as $arrived |
            def decide: reduce .[] as $r ({approved:false, blocked:false};
                ($arrived[$r.reported] >= $r.at) as $moved |
                (if $moved|not then $r.reported
                 elif any($pushes[]; .timestamp==$r.at) then "unknown"
                 else [$pushes[] | select(.timestamp < $r.at)] | last | .after end) as $given |
                (if $r.state=="CHANGES_REQUESTED" then .blocked=true else . end) |
                if $given!=$head then .
                elif $r.state!="APPROVED" then .approved=false
                elif $moved then .
                else {approved:true, blocked:false} end);
            (.publisher|decide) as $publisher | (.owner|decide) as $owner |
            {roles:[(select($publisher.approved) | "publisher"), (select($owner.approved) | "owner")],
             status:(if $publisher.approved and $owner.approved and ($publisher.blocked or $owner.blocked | not)
                     then 0 else 1 end)}' <<< "$fixture")" || exit 1
        online
        assert_eq "$(jq .status <<< "$expected")" "$STATUS" "$label: exit"
        assert_eq "$(jq -c .roles <<< "$expected")" "$(jq -c '[.reviews[].role]' <<< "$OUTPUT")" "$label: credited roles"
        assert_eq '[]' "$(jq -c '.reviews_carried // []' <<< "$OUTPUT")" "$label: nothing carried"
    done <<< "$moved_fixtures"
done
git update-ref refs/remotes/origin/main "$enabled_base"
pushed "$given" "$t1" "$moved" "$t3"
cp "$f.diff-carry" "$f"

it 'the close exception and diff-carry are independent'
before_close="$moved"
close_reviewed
moved="$(git rev-parse HEAD)"
pushed "$given" "$t1" "$before_close" "$t3" "$moved" 2026-01-07T00:00:00Z
fx_owner_review 7 APPROVED "$moved" '{"submittedAt":"2026-01-08T00:00:00Z"}'
online; assert_eq 1 "$STATUS" 'an older diff-carried approval does not stack with the close exception'
assert_contains "$OUTPUT" 'requires an independent review-publishers APPROVED review'
publisher_review APPROVED "$before_close" '{"submittedAt":"2026-01-06T00:00:00Z"}'
online; assert_eq 0 "$STATUS" "approval given on the close parent counts under diff-carry policy: $OUTPUT"
assert_eq true "$(jq '.reviews_carried == [] and [.reviews[].role] == ["publisher","owner"]' <<< "$OUTPUT")"
git checkout -q --detach "$before_close"
moved="$before_close"
pushed "$given" "$t1" "$moved" "$t3"
cp "$f.diff-carry" "$f"

it 'publisher carry does not alter exact-head owner approval'
printf '[]\n' > "$f"
publisher_review APPROVED "$moved" "{\"submittedAt\":\"$t2\"}"
fx_owner_review 7 APPROVED "$moved" "{\"submittedAt\":\"$t2\"}"
publisher_policy "$diff_carry" '- owner-approval: exact-head'
online; assert_eq 1 "$STATUS"
assert_contains "$OUTPUT" "requires a review-owner APPROVED review on the exact PR head $moved"
assert_eq true "$(jq '[.reviews_carried[].reviewer] == [1001] and [.reviews[].role] == ["publisher"]' <<< "$OUTPUT")"
publisher_policy "$diff_carry" '- owner-approval: per-pr'
online; assert_eq 0 "$STATUS" 'publisher carry also works alongside per-PR owner carry'
assert_eq true "$(jq --arg given "$given" '
    .owner_approval.mode == "per-pr" and .owner_approval.commit == $given and [.reviews_carried[].reviewer] == [1001]' <<< "$OUTPUT")"
git update-ref refs/remotes/origin/main "$enabled_base"
cp "$f.diff-carry" "$f"

assert_publisher_carry_refused() {
    online
    assert_eq 1 "$STATUS" "$1"
    assert_eq true "$(jq '.authority == "host" and .reviews_carried == [] and
        [.reviews[].role] == ["owner"]' <<< "$OUTPUT")" "$1: only the fresh owner approval qualifies"
}
it 'a clean merge needs the trusted proof and valid policy, but a fresh approval needs neither'
entry=.prdkit/scripts/bash/review_merge.py
if [ -f "$entry" ]; then mv "$entry" "$compat_dir/entry" || exit 1; fi
assert_publisher_carry_refused 'the installed carry entry is missing'
assert_eq '["partial","unknown","carry-unavailable","satisfied"]' "$(jq -c \
    '.approval_obligations | [.coverage,.items[0].status,.items[0].reason,.items[1].status]' <<< "$OUTPUT")"
assert_contains "$(jq -r '.warnings[]' <<< "$OUTPUT")" 'Publisher diff-carry unavailable'
printf 'pass\n' > "$entry"
assert_publisher_carry_refused 'zero exit with no history response cannot establish carry'
rm "$entry"
if [ -f "$compat_dir/entry" ]; then mv "$compat_dir/entry" "$entry" || exit 1; fi
proof=.prdkit/scripts/bash/review_merge_equivalence.py
if [ -f "$proof" ]; then mv "$proof" "$compat_dir/proof" || exit 1; fi
assert_publisher_carry_refused 'the installed proof is missing'
assert_contains "$(jq -r '.warnings[]' <<< "$OUTPUT")" "Publisher diff-carry from $given refused"
assert_not_contains "$OUTPUT" 'Traceback'
publisher_review APPROVED "$moved" '{"submittedAt":"2026-01-06T00:00:00Z"}'
online; assert_eq 0 "$STATUS" "$OUTPUT"
assert_eq true "$(jq '.reviews_carried == [] and (.warnings // []) == []' <<< "$OUTPUT")"
if [ -f "$compat_dir/proof" ]; then mv "$compat_dir/proof" "$proof" || exit 1; fi
cp "$f.diff-carry" "$f"
printf 'not JSON\n' | trusted_edit refs/remotes/origin/main .prdkit/memory/review-merge.json
assert_publisher_carry_refused 'the trusted merge policy is malformed'
assert_contains "$(jq -r '.warnings[]' <<< "$OUTPUT")" '.prdkit/memory/review-merge.json'
assert_eq unknown "$(jq -r '.approval_obligations.items[0].status' <<< "$OUTPUT")"

it 'even identical endpoint trees cannot hide imported edits or a merge behind an empty commit'
assert_publisher_history_refusal() {
    assert_eq '["complete","missing","no-qualifying-review","satisfied"]' "$(jq -c '.approval_obligations |
        [.coverage,.items[0].status,.items[0].reason,.items[1].status]' <<< "$OUTPUT")" "$1"
}
pure_update="$moved"
for touched in source.txt .prdkit/memory/config.md; do
    git update-ref refs/remotes/origin/main "$unchanged_base"
    printf 'temporary edit\n' | trusted_edit refs/remotes/origin/main "$touched"
    git show "$unchanged_base:$touched" | trusted_edit refs/remotes/origin/main "$touched"
    restored="$(git rev-parse origin/main)"
    assert_eq "$(git rev-parse "$unchanged_base^{tree}")" "$(git rev-parse "$restored^{tree}")"
    # Same reviewed parent, merged tree and target tree as the successful control.
    moved="$(git commit-tree "$pure_update^{tree}" -p "$given" -p "$restored" -m 'merge restored target')"
    git show "$enabled_base:.prdkit/memory/config.md" | trusted_edit refs/remotes/origin/main .prdkit/memory/config.md
    git checkout -q --detach "$moved" || exit 1
    pushed "$given" "$t1" "$moved" "$t3"
    printf '[]\n' > "$f"
    publisher_review APPROVED "$moved" "{\"submittedAt\":\"$t2\"}"
    fx_owner_review 7 APPROVED "$moved" '{"submittedAt":"2026-01-06T00:00:00Z"}'
    assert_publisher_carry_refused "imported and reverted $touched"
    assert_publisher_history_refusal "$touched"
    case "$touched" in
        source.txt) reason='Imported path overlap' ;;
        *) reason='Imported policy drift' ;;
    esac
    assert_contains "$(jq -r '.warnings[]' <<< "$OUTPUT")" "$reason"
done
run bash "$CHECK" --pr "$PR" 001-reviewed
assert_contains "$OUTPUT" "Warning: Publisher diff-carry from $given refused: $reason"
refused_merge="$moved"
git commit -qm 'empty follow-up' --allow-empty
moved="$(git rev-parse HEAD)"
pushed "$given" "$t1" "$refused_merge" "$t3" "$moved" 2026-01-07T00:00:00Z
fx_owner_review 7 APPROVED "$moved" '{"submittedAt":"2026-01-08T00:00:00Z"}'
assert_publisher_carry_refused 'an empty follow-up cannot bypass the refused merge'
assert_publisher_history_refusal 'empty follow-up'
assert_contains "$(jq -r '.warnings[]' <<< "$OUTPUT")" 'direct base merge'

it 'a missing push cannot rescue an explicit approval already ruled out by local history'
printf '[]\n' > "$f"
publisher_review APPROVED "$given" "{\"submittedAt\":\"$t2\"}"
fx_owner_review 7 APPROVED "$moved" '{"submittedAt":"2026-01-08T00:00:00Z"}'
assert_publisher_carry_refused 'explicit approval with a complete feed'
assert_publisher_history_refusal 'complete feed'
partial_feed() {
    push_activity "$(jq -cn --arg origin "$1" --arg before "$2" --arg head "$moved" --arg t1 "$t1" '
        [{before:("0"*40),after:$origin,timestamp:$t1},
         {before:$before,after:$head,timestamp:"2026-01-07T00:00:00Z"}]')"
}
partial_feed "$given" "$refused_merge"
assert_publisher_carry_refused 'explicit approval with the intermediate push missing'
assert_publisher_history_refusal 'missing push after approval'
assert_not_contains "$OUTPUT" 'direct base merge' 'hypothetical proof does not add gate diagnostics'
partial_feed "$carry_base" "$given"
assert_publisher_carry_refused 'the push to the approved commit is absent'
assert_publisher_history_refusal 'missing push before approval cannot undo a proven refusal'
partial_feed "$given" "$refused_merge"
mv "$entry" "$compat_dir/entry" || exit 1
assert_publisher_carry_refused 'missing push and unavailable proof'
assert_eq unknown "$(jq -r '.approval_obligations.items[0].status' <<< "$OUTPUT")"
assert_not_contains "$OUTPUT" 'Publisher diff-carry unavailable'
mv "$compat_dir/entry" "$entry" || exit 1
git checkout -q --detach "$pure_update"; moved="$pure_update"
git update-ref refs/remotes/origin/main "$enabled_base"
partial_feed "$given" "$refused_merge"
printf '[]\n' > "$f"
publisher_review APPROVED "$given" "{\"submittedAt\":\"$t2\"}"
fx_owner_review 7 APPROVED "$moved" '{"submittedAt":"2026-01-08T00:00:00Z"}'
assert_publisher_carry_refused 'local proof alone cannot grant carry across a gap'
assert_eq '["partial","unknown","carry-unavailable",null]' "$(jq -c \
    '.approval_obligations | [.coverage,(.items[0]|.status,.reason,.evidence)]' <<< "$OUTPUT")"
pushed "$given" "$t1" "$moved" "$t3"
online; assert_eq 0 "$STATUS" 'complete evidence for the same clean merge grants carry'
assert_eq diff-carry "$(jq -r '.approval_obligations.items[0].reason' <<< "$OUTPUT")"

assert_publisher_origin_unknown() {
    assert_eq '["partial","unknown","carry-unavailable",null,"satisfied","exact-head"]' "$(jq -c \
        '.approval_obligations | [.coverage,(.items[0]|.status,.reason,.evidence),(.items[1]|.status,.reason)]' <<< "$OUTPUT")"
}
it 'distinguish a missing push to the reviewed commit from a known different tip'
pushed "$carry_base" 2026-01-02T00:00:00Z "$given" "$t1" "$moved" "$t3"
online; assert_eq 0 "$STATUS" 'control: the approved commit arrived before submission'
assert_eq diff-carry "$(jq -r '.approval_obligations.items[0].reason' <<< "$OUTPUT")"
partial_feed "$carry_base" "$given"
assert_publisher_carry_refused 'missing arrival of the approved commit'
assert_publisher_origin_unknown
assert_not_contains "$OUTPUT" 'reviews_repointed'
mv "$entry" "$compat_dir/entry" || exit 1
assert_publisher_carry_refused 'missing arrival and unavailable proof'
assert_publisher_origin_unknown
mv "$compat_dir/entry" "$entry" || exit 1
partial_feed "$carry_base" "$carry_base"
assert_publisher_carry_refused 'continuous history proves the explicit approval was off-tip'
assert_publisher_history_refusal 'known different submission tip'
cp "$f.diff-carry" "$f"
push_activity "$(jq -cn --arg earlier "$carry_base" --arg reviewed "$given" --arg head "$moved" \
    --arg t1 "$t1" --arg t3 "$t3" '
    [{before:("0"*40),after:$earlier,timestamp:$t1},{before:$reviewed,after:$head,timestamp:$t3}]')"
assert_publisher_carry_refused 'a repointed review cannot establish the omitted submission tip'
assert_eq "$carry_base" "$(jq -r '.reviews_repointed[0].given_on' <<< "$OUTPUT")"
assert_publisher_origin_unknown

it 'an unknown or non-ancestor given-on commit cannot carry a publisher approval'
pushed "$given" "$t1" "$moved" "$t2"
assert_publisher_carry_refused 'the ref moved in the submission second'
assert_eq unknown "$(jq -r '.reviews_repointed[0].given_on' <<< "$OUTPUT")"
assert_publisher_origin_unknown
pushed "$moved" "$t3"
assert_publisher_carry_refused 'activity has no tip from before the moved review was submitted'
assert_eq unknown "$(jq -r '.reviews_repointed[0].given_on' <<< "$OUTPUT")"
assert_publisher_origin_unknown
other="$(git commit-tree "$given^{tree}" -p "$carry_base" -m 'same diff on a rewritten branch')"
pushed "$other" "$t1" "$moved" "$t3"
assert_publisher_carry_refused 'same diff on a non-ancestor'
assert_eq "$other" "$(jq -r '.reviews_repointed[0].given_on' <<< "$OUTPUT")"
assert_eq missing "$(jq -r '.approval_obligations.items[0].status' <<< "$OUTPUT")"
pushed "$given" "$t1" "$moved" "$t3"

it 'publisher carry needs the submission tip even when the reported SHA arrived earlier'
reported="$moved"
printf 'temporary branch edit\n' > temporary.txt
git add temporary.txt; git commit -qm 'add a temporary change'
changed="$(git rev-parse HEAD)"
git rm -q temporary.txt; git commit -qm 'remove the temporary change'
moved="$(git rev-parse HEAD)"
printf '[]\n' > "$f"
publisher_review APPROVED "$reported" "{\"submittedAt\":\"$t2\"}"
fx_owner_review 7 APPROVED "$moved" '{"submittedAt":"2026-01-07T00:00:00Z"}'
# The branch returned to the already-seen base merge after the review on given.
# GitHub now reports that merge, but its first arrival predates submission.
pushed "$reported" 2026-01-02T00:00:00Z "$given" "$t1" "$reported" "$t3" \
    "$changed" 2026-01-05T01:00:00Z "$moved" 2026-01-06T00:00:00Z
assert_publisher_carry_refused 'first arrival alone cannot establish the carry origin'
assert_not_contains "$OUTPUT" '"reviews_repointed"'

# Control: the same reported SHA really was the tip when the review was submitted.
pushed "$given" 2026-01-02T00:00:00Z "$reported" "$t1" \
    "$changed" 2026-01-05T01:00:00Z "$moved" 2026-01-06T00:00:00Z
online; assert_eq 0 "$STATUS" 'an explicitly reviewed ancestor can carry with a verified submission tip'
assert_eq "$reported" "$(jq -r '.reviews_carried[].given_on' <<< "$OUTPUT")"
assert_not_contains "$OUTPUT" '"reviews_repointed"'

it 'publisher carry agrees with the push-chain oracle across generated histories'
side="$(git commit-tree "$changed^{tree}" -p "$given" -m 'divergent branch')"
submission='2026-01-04T00:00:20Z'
assert_eq "$(git diff "$unchanged_base" "$reported")" "$(git diff "$unchanged_base" "$moved")"
printf '[]\n' > "$f"
publisher_review APPROVED "$reported" "{\"submittedAt\":\"$submission\"}"
fx_owner_review 7 APPROVED "$moved" '{"submittedAt":"2026-01-07T00:00:00Z"}'
chain_fixtures="$(jq -cn --arg given "$given" --arg reviewed "$reported" --arg changed "$changed" \
    --arg side "$side" --arg head "$moved" '
    def push($second; $before; $after):
        {$before,$after,timestamp:("2026-01-04T00:00:" + $second + "Z")};
    [push("01"; "0"*40; $given), push("10"; $given; $reviewed),
     push("30"; $reviewed; $changed), push("40"; $changed; $head)] as $chain |
    {label:"transition after submission", events:$chain},
    {label:"transition before submission", events:($chain | .[2].timestamp |= sub("30Z"; "18Z"))},
    {label:"missing arrival before submission", events:($chain | del(.[1]))},
    {label:"missing transition across submission", events:($chain | del(.[2]))},
    {label:"gap before the submission-tip event", events:($chain | .[0].after = $side)},
    {label:"gap after the first post-submission event", events:($chain | .[3].before = $given)},
    {label:"unreadable submission-tip event", events:($chain | .[1].before = null)},
    {label:"out-of-order feed", events:($chain[0:2] + [$chain[3],$chain[2]])},
    {label:"duplicate submission-tip timestamp", events:($chain | .[0].timestamp = .[1].timestamp)},
    {label:"duplicate post-submission timestamp", events:($chain | .[3].timestamp = .[2].timestamp)},
    {label:"push in the submission second", events:($chain | .[2].timestamp |= sub("30Z"; "20Z"))},
    {label:"feed does not reach head", events:$chain[0:3]},
    {label:"feed no longer ends at head", events:($chain + [push("45"; $head; $changed)])},
    (["15","18"], ["15","25"], ["25","28"]) as [$away,$back] |
    ({kind:"rewind", tip:$given}, {kind:"force-push", tip:$side}) as $visit |
    {label:"\($visit.kind) away at \($away) and back at \($back)",
     events:($chain[0:2] + [push($away; $reviewed; $visit.tip), push($back; $visit.tip; $reviewed)] + $chain[2:])}
')" || exit 1
while IFS= read -r fixture; do
    label="$(jq -r .label <<< "$fixture")"
    events="$(jq -c .events <<< "$fixture")"
    expected="$(jq -r --arg at "$submission" --arg review "$reported" --arg head "$moved" '
        map(.timestamp) as $times |
        ([$times[] | select(. < $at)] | max) as $start |
        map(select(.timestamp >= $start)) as $window |
        ($window | map(.timestamp)) as $seconds |
        $start!=null and $times==($times|sort) and ($times|index($at))==null and
        ($seconds|length)==($seconds|unique|length) and
        all($window[]; .before | type=="string" and test("^[0-9a-f]{40}$")) and
        $window[0].after==$review and $window[-1].after==$head and
        ($window[1:]|map(.before))==($window[:-1]|map(.after))' <<< "$events")" || exit 1
    push_activity "$events"
    if [ "$expected" = true ]; then
        online; assert_eq 0 "$STATUS" "$label"
        assert_eq "$reported" "$(jq -r '.reviews_carried[].given_on' <<< "$OUTPUT")" "$label: carry origin"
    elif jq -e --arg head "$moved" 'any(.[]; .after==$head)' <<< "$events" >/dev/null; then
        assert_publisher_carry_refused "$label"
        case "$label" in
            'missing arrival before submission'|'missing transition across submission'|'push in the submission second')
                assert_publisher_origin_unknown ;;
            'transition before submission') assert_publisher_history_refusal "$label" ;;
        esac
    else
        online; assert_eq 1 "$STATUS" "$label"
        assert_contains "$OUTPUT" 'Cannot read the push activity' "$label"
    fi
done <<< "$chain_fixtures"

it 'a fresh exact-head approval still qualifies when the publisher carry chain has a gap'
push_activity "$(jq -c 'select(.label=="missing transition across submission") | .events' <<< "$chain_fixtures")"
publisher_review APPROVED "$moved" '{"submittedAt":"2026-01-07T00:00:00Z"}'
online; assert_eq 0 "$STATUS"
assert_eq true "$(jq '.reviews_carried == [] and [.reviews[].role] == ["publisher","owner"]' <<< "$OUTPUT")"
assert_eq complete "$(jq -r '.approval_obligations.coverage' <<< "$OUTPUT")"

git checkout -q --detach "$reported"; moved="$reported"
pushed "$given" "$t1" "$moved" "$t3"
cp "$f.diff-carry" "$f"

it 'an ambiguous merge base for the reviewed commit prevents carry'
left="$(git commit-tree "$unchanged_base^{tree}" -p "$unchanged_base" -m 'left base')"
right="$(git commit-tree "$unchanged_base^{tree}" -p "$unchanged_base" -m 'right base')"
target="$(git commit-tree "$enabled_base^{tree}" -p "$left" -p "$right" -m 'merge base branches on target')"
ambiguous="$(git commit-tree "$moved^{tree}" -p "$right" -p "$left" -m 'merge base branches on PR')"
git update-ref refs/remotes/origin/main "$target"
git checkout -q --detach "$ambiguous"
git merge -q --no-edit origin/main
pure_update="$moved"; moved="$(git rev-parse HEAD)"
assert_eq 2 "$(git merge-base --all origin/main "$ambiguous" | wc -l | tr -d ' ')" 'reviewed commit has two best ancestors'
assert_eq "$target" "$(git merge-base --all origin/main "$moved")" 'current head has a unique merge base'
pushed "$ambiguous" "$t1" "$moved" "$t3"
printf '[]\n' > "$f"
publisher_review APPROVED "$moved" "{\"submittedAt\":\"$t2\"}"
fx_owner_review 7 APPROVED "$moved" '{"submittedAt":"2026-01-06T00:00:00Z"}'
assert_publisher_carry_refused 'the reviewed commit has two equally good merge bases'
git checkout -q --detach "$pure_update"; moved="$pure_update"
git update-ref refs/remotes/origin/main "$enabled_base"
pushed "$given" "$t1" "$moved" "$t3"
cp "$f.diff-carry" "$f"

it 'a later objection, dismissal or comment prevents publisher carry'
for state in CHANGES_REQUESTED DISMISSED COMMENTED; do
    cp "$f.diff-carry" "$f"
    publisher_review "$state" "$given" "{\"submittedAt\":\"$t3\"}"
    assert_publisher_carry_refused "latest submission is $state"
    if [ "$state" = CHANGES_REQUESTED ]; then
        assert_eq 1001 "$(jq '.blocking[].reviewer' <<< "$OUTPUT")"
    fi
done
cp "$f.diff-carry" "$f"
publisher_review CHANGES_REQUESTED "$given" "{\"submittedAt\":\"$t2\"}"
publisher_review APPROVED "$given" '{"submittedAt":"2026-01-04T00:00:01Z"}'
GH_STUB_PAGE_SIZE=1 online; assert_eq 0 "$STATUS" 'a later qualifying approval clears the same account objection'
assert_eq true "$(jq '.blocking == [] and [.reviews_carried[].review] == ["1004"]' <<< "$OUTPUT")"
cp "$f.diff-carry" "$f"

it 'a base edit outside the PR hunk still prevents carry on the same file'
git checkout -q --detach "$given"
git show "$enabled_base:source.txt" | sed 's/^12$/base edit/' |
    trusted_edit refs/remotes/origin/main source.txt
edited_base="$(git rev-parse origin/main)"
git merge -q --no-edit origin/main
pure_update="$moved"; moved="$(git rev-parse HEAD)"
pushed "$given" "$t1" "$moved" "$t3"
printf '[]\n' > "$f"
publisher_review APPROVED "$moved" "{\"submittedAt\":\"$t2\"}"
fx_owner_review 7 APPROVED "$moved" '{"submittedAt":"2026-01-06T00:00:00Z"}'
assert_eq "$(git diff --no-renames --full-index --binary "$carry_base" "$given" | sed '/^index /d')" \
    "$(git diff --no-renames --full-index --binary origin/main "$moved" | sed '/^index /d')" 'only the blob IDs differ'
assert_publisher_carry_refused 'the base changed a file the PR touches'

it 'a base blob edit prevents carry across a mode-only PR edit to the same file'
git checkout -q --detach "$carry_base"
git checkout "$given" -- specs/changes/001-reviewed.md
chmod +x source.txt
git update-index --chmod=+x source.txt
git commit -qm 'make source executable'
mode_given="$(git rev-parse HEAD)"
git merge -q --no-edit "$edited_base"
moved="$(git rev-parse HEAD)"
pushed "$mode_given" "$t1" "$moved" "$t3"
printf '[]\n' > "$f"
publisher_review APPROVED "$moved" "{\"submittedAt\":\"$t2\"}"
fx_owner_review 7 APPROVED "$moved" '{"submittedAt":"2026-01-06T00:00:00Z"}'
assert_eq "$(git diff --no-renames --full-index --binary "$carry_base" "$mode_given")" \
    "$(git diff --no-renames --full-index --binary origin/main "$moved")" 'the patch alone omits the mode-only edit blob IDs'
assert_publisher_carry_refused 'the base changed a blob on a path with a mode-only PR edit'
git checkout -q --detach "$pure_update"; moved="$pure_update"
git update-ref refs/remotes/origin/main "$enabled_base"
pushed "$given" "$t1" "$moved" "$t3"
cp "$f.diff-carry" "$f"

it 'malformed trusted publisher-approval assignments refuse before requesting reviews'
for value in '' Diff-Carry per-pr 'diff-carry extra' "\`diff-carry\`"; do
    publisher_policy "- publisher-approval: $value"
    : > "$GH_STUB_DIR/requests"
    online; assert_eq 1 "$STATUS"
    assert_contains "$OUTPUT" 'Expected one publisher-approval value'
    assert_eq '' "$(cat "$GH_STUB_DIR/requests")"
done
publisher_policy "$diff_carry" "$diff_carry"
online; assert_eq 1 "$STATUS"; assert_contains "$OUTPUT" 'Expected one publisher-approval value'
for key in '- Publisher-Approval: diff-carry' '- **publisher-approval**: diff-carry' '- publisher-approval = diff-carry'; do
    publisher_policy "$diff_carry" "$key"
    online; assert_eq 1 "$STATUS"; assert_contains "$OUTPUT" 'Invalid publisher-approval key'
done
publisher_policy "$diff_carry" '- publisher-approval-note: exact-head' '- notes: publisher-approval=exact-head'
online; assert_eq 0 "$STATUS" 'unrelated keys and values do not assign publisher-approval'

it 'a carried lens approval supplies T3 design coverage'
git update-ref refs/remotes/origin/main "$enabled_base"
git show "$enabled_base:.prdkit/memory/agents.md" | { cat; printf '| design | reviewer |\n'; } |
    trusted_edit refs/remotes/origin/main .prdkit/memory/agents.md
git show "$enabled_base:.prdkit/memory/config.md" | sed 's/^- review-publishers:.*/- review-lenses: code=bot:1001, design=user:1004/' |
    trusted_edit refs/remotes/origin/main .prdkit/memory/config.md
printf '[]\n' > "$f"
publisher_review APPROVED "$moved" "{\"submittedAt\":\"$t2\",\"author\":{\"databaseId\":1004}}"
fx_owner_review 7 APPROVED "$moved" '{"submittedAt":"2026-01-06T00:00:00Z"}'
online; assert_eq 0 "$STATUS" 'a carried mapped approval satisfies design'
assert_eq true "$(jq '.areas == [{area:"code",reviewer:null,review:null},{area:"design",reviewer:1004,review:"1001"}] and
    [.reviews_carried[].reviewer] == [1004]' <<< "$OUTPUT")"

it 'a trusted version 2 path map requires an exact-head check from the configured App'
git checkout -q --detach "$BASE"
mkdir -p src/nested
printf 'renamed\n' > src/nested/old.txt
printf 'deleted\n' > src/deleted.txt
printf 'copied\n' > src/copied.txt
git add -A && git commit -qm 'baseline inputs' || exit 1
path_base="$(git rev-parse HEAD)"
git update-ref refs/remotes/origin/main "$path_base"
map=.prdkit/memory/review-checks.json
trusted_edit refs/remotes/origin/main "$map" <<'JSON'
{
    "version": 2,
    "checks": {"Old": "app:15368", "New": "app:15368", "Delete": "app:13", "Other": "app:15368", "Copy": "app:15368"},
    "paths": {"src/**/o?d.[t]xt": ["Old"], "dest/*": ["New"], "src/*.txt": ["Delete"],
              "src/copied.txt": ["Copy"]}
}
JSON
path_policy="$(git rev-parse origin/main)"
mkdir -p specs/changes dest
printf '# Change\n**Tier**: T1\n## State\n' > specs/changes/001-reviewed.md
git mv src/nested/old.txt dest/new.txt
git rm -q src/deleted.txt
cp src/copied.txt dest/copy.txt
printf '%s\n' '{"version":2,"checks":{},"paths":{}}' > "$map"
git add -A && git commit -qm 'rename, delete, copy, and propose map removal' || exit 1
h="$(git rev-parse HEAD)"
fx_pr 7 "$h"
printf '[]\n' > "$GH_STUB_DIR/reviews/7.json"
publisher_review APPROVED "$h"
fx_check_run "$path_base" suite-old 15368 100 Old COMPLETED SUCCESS
: > "$GH_STUB_DIR/requests"
online
assert_eq 1 "$STATUS" 'approval and candidate map cannot bypass trusted checks'
assert_eq true "$(jq '.result == "fail" and .authority == "host" and .path_checks == [
    {name:"Delete",app:13,state:"not started",paths:["src/deleted.txt"]},
    {name:"New",app:15368,state:"not started",paths:["dest/copy.txt","dest/new.txt"]},
    {name:"Old",app:15368,state:"not started",paths:["src/nested/old.txt"]}]' <<< "$OUTPUT")" 'net paths explain each obligation; an old-head pass supplies no evidence'

fx_check_run "$h" suite-other 99 101 New COMPLETED SUCCESS
fx_check_run "$h" suite-b 15368 103 Old COMPLETED FAILURE
fx_check_run "$h" suite-c 13 104 Delete IN_PROGRESS ''
GH_STUB_PAGE_SIZE=1 online
assert_eq 1 "$STATUS" "$OUTPUT"
assert_contains "$OUTPUT" 'Old (app:15368): failed'
assert_contains "$OUTPUT" 'New (app:15368): wrong publisher'
assert_contains "$OUTPUT" 'Delete (app:13): not finished'
assert_contains "$(cat "$GH_STUB_DIR/requests")" 'suite= after=cursor-1'
assert_not_contains "$(cat "$GH_STUB_DIR/requests")" '/actions/runs/'

it 'only the latest verified attempt of one workflow run counts'
fx_check_run "$h" suite-b 15368 107 Old COMPLETED SUCCESS
fx_check_run "$h" suite-b 15368 106 New COMPLETED SUCCESS
fx_check_run "$h" suite-other 99 108 Other COMPLETED FAILURE
fx_check_run "$h" suite-other 99 113 Old COMPLETED FAILURE
check_fixture="$GH_STUB_DIR/check-suites/$h.json"
workflow_run=47345217211
jobs_endpoint="actions/runs/$workflow_run/jobs?filter=all&per_page=100"
jobs_route="$GH_STUB_DIR/routes/actions_runs_${workflow_run}_jobs_filter_all_per_page_100.json"
jq --arg run "$workflow_run" '
    ."suite-b".workflowRun.resourcePath = "/owner/repo/actions/runs/\($run)" |
    ."suite-c".runs[0] |= (.status = "COMPLETED" | .conclusion = "SUCCESS")' \
    "$check_fixture" > "$check_fixture.next" && mv "$check_fixture.next" "$check_fixture"
retry_jobs() {
    jq -n --argjson run "$workflow_run" --argjson a "$1" --argjson b "$2" '
        def page($job; $check; $attempt):
            {total_count:2,jobs:[{id:$job,run_id:$run,run_attempt:$attempt,
              check_run_url:"https://api.github.com/repos/owner/repo/check-runs/\($check)"}]};
        [page(70; 103; $a), page(71; 107; $b)]' > "$jobs_route"
}
retry_jobs 1 2
: > "$GH_STUB_DIR/requests"
GH_STUB_PAGE_SIZE=1 online
assert_eq 0 "$STATUS" "$OUTPUT"
assert_eq true "$(jq '.path_checks | length == 3 and all(.state == "success")' <<< "$OUTPUT")"
assert_contains "$(cat "$GH_STUB_DIR/requests")" 'suite=suite-b after=cursor-1'
assert_contains "$(cat "$GH_STUB_DIR/requests")" "$jobs_endpoint"
run bash "$CHECK" --pr "$PR" 001-reviewed
assert_contains "$OUTPUT" 'Path check Old (app:15368): success'
retry_jobs 2 1
online
assert_eq 1 "$STATUS" 'a later failed attempt overrides a success with a higher check-run ID'
assert_contains "$OUTPUT" 'Old (app:15368): failed'
retry_jobs 1 2
run bash "$CHECK" --json 001-reviewed
assert_eq 3 "$STATUS" 'offline is a preview, with no check result'
assert_eq true "$(jq '.path_checks | length == 3 and all(.state == "not checked")' <<< "$OUTPUT")"

it 'same-suite duplicates are ambiguous unless every run maps to a distinct attempt'
assert_ambiguous_retry() {
    assert_eq 1 "$STATUS" "$1"
    assert_eq true "$(jq 'any(.path_checks[]; .name == "Old" and .state == "ambiguous binding")' <<< "$OUTPUT")" "$1"
    assert_contains "$OUTPUT" 'Old (app:15368): ambiguous binding (2 check runs in one check suite)'
}
cp "$jobs_route" "$jobs_route.saved"
for edit in '.[1].jobs[0].run_attempt = 1' \
    'del(.[1].jobs[0].run_attempt)' \
    '.[1].jobs[0].check_run_url |= sub("/107$"; "/109")' \
    '.[1].jobs[0].check_run_url |= sub("owner/repo"; "owner/other")' \
    '.[1].jobs[0].run_id += 1' \
    'map(.total_count += 1)'; do
    jq "$edit" "$jobs_route.saved" > "$jobs_route"
    online
    assert_ambiguous_retry "$edit"
done
mv "$jobs_route.saved" "$jobs_route"
GH_STUB_FAIL="$jobs_endpoint" online
assert_ambiguous_retry 'failed jobs request'

cp "$check_fixture" "$check_fixture.saved"
for edit in 'del(."suite-b".workflowRun)' \
    '."suite-b".workflowRun.resourcePath |= sub("owner/repo"; "owner/other")'; do
    jq "$edit" "$check_fixture.saved" > "$check_fixture"
    : > "$GH_STUB_DIR/requests"
    online
    assert_ambiguous_retry "$edit"
    assert_not_contains "$(cat "$GH_STUB_DIR/requests")" "$jobs_endpoint"
done
jq '."suite-b".app.databaseId = 12' "$check_fixture.saved" > "$check_fixture"
git show "$path_policy:$map" | sed 's/app:15368/app:12/g' | trusted_edit refs/remotes/origin/main "$map"
: > "$GH_STUB_DIR/requests"
online
assert_eq 1 "$STATUS" 'a non-Actions App cannot prove retries'
assert_contains "$OUTPUT" 'Old (app:12): ambiguous binding (2 check runs in one check suite)'
assert_not_contains "$(cat "$GH_STUB_DIR/requests")" "$jobs_endpoint"
git update-ref refs/remotes/origin/main "$path_policy"
mv "$check_fixture.saved" "$check_fixture"

it 'a required check bound to multiple exact-head suites from the same App is ambiguous'
cp "$check_fixture" "$check_fixture.saved"
fx_check_run "$h" suite-d 15368 114 Old COMPLETED SUCCESS
: > "$GH_STUB_DIR/requests"
GH_STUB_PAGE_SIZE=1 online
assert_eq 1 "$STATUS" 'a later success in a different suite cannot satisfy a required binding'
assert_eq true "$(jq 'any(.path_checks[]; .name == "Old" and .state == "ambiguous binding")' <<< "$OUTPUT")"
assert_contains "$OUTPUT" 'Old (app:15368): ambiguous binding (3 check runs across 2 check suites)'
assert_not_contains "$(cat "$GH_STUB_DIR/requests")" "$jobs_endpoint"
jq '."suite-b".runs |= map(select(.databaseId != 103))' "$check_fixture.saved" > "$check_fixture"
rm "$check_fixture.saved"

it 'an unmapped run from its bound App must be green, including on retry'
fx_check_run "$h" suite-b 15368 109 Other COMPLETED NEUTRAL
online
assert_eq 1 "$STATUS" "$OUTPUT"
assert_contains "$OUTPUT" 'Other (app:15368): failed'
assert_eq true "$(jq 'any(.path_checks[]; .name == "Other" and .paths == [])' <<< "$OUTPUT")"
fx_check_run "$h" suite-b 15368 110 Other COMPLETED SUCCESS
fx_check_run "$h" suite-b 15368 111 Other QUEUED ''
online
assert_eq 1 "$STATUS" "$OUTPUT"
assert_contains "$OUTPUT" 'Other (app:15368): not finished'
fx_check_run "$h" suite-b 15368 112 Other COMPLETED SUCCESS

it 'duplicates of a name with no matching path keep the latest-run behavior'
fx_check_run "$h" suite-d 15368 98 Other COMPLETED FAILURE
: > "$GH_STUB_DIR/requests"
online
assert_eq 0 "$STATUS" "$OUTPUT"
assert_eq true "$(jq 'any(.path_checks[]; .name == "Other" and .state == "success" and .paths == [])' <<< "$OUTPUT")"
assert_not_contains "$(cat "$GH_STUB_DIR/requests")" '/actions/runs/'

it 'incomplete, inconsistent or stale check pages cannot authorize a pass'
GH_STUB_FAIL=graphql:PrdkitPathCheckRuns:cursor-1 GH_STUB_PAGE_SIZE=1 online
assert_eq 1 "$STATUS"
assert_contains "$OUTPUT" 'Incomplete or inconsistent GitHub check pages'
route="$GH_STUB_DIR/routes/graphql_PrdkitPathCheckSuites.json"
gh api graphql -f query='query PrdkitPathCheckSuites { fixture }' -f head="$h" > "$GH_STUB_DIR/check-page"
for edit in '.data.repository.object.checkSuites.totalCount += 1' \
    'del(.data.repository.object.checkSuites.nodes[0].id)' \
    '.data.repository.object.checkSuites.nodes[0].id = null' \
    '.data.repository.object.checkSuites.nodes[0].app.databaseId = null' \
    '.data.repository.object.checkSuites.nodes += [.data.repository.object.checkSuites.nodes[0]]' \
    '.data.repository.object.checkSuites.pageInfo |= {hasNextPage:true,endCursor:null}' \
    '.errors=[{"message":"partial"}]'; do
    jq "$edit" "$GH_STUB_DIR/check-page" > "$route"
    online
    assert_eq 1 "$STATUS" "$edit"
    assert_contains "$OUTPUT" 'Incomplete or inconsistent GitHub check pages'
done
jq --arg sha "$path_base" '.data.repository.object.oid = $sha' "$GH_STUB_DIR/check-page" > "$route"
online
assert_eq 1 "$STATUS"
assert_contains "$OUTPUT" 'stale head'
rm "$route"
route="$GH_STUB_DIR/routes/graphql_PrdkitPathCheckRuns.json"
gh api graphql -f query='query PrdkitPathCheckRuns { fixture }' -f suite=suite-other > "$GH_STUB_DIR/check-page"
jq '.data.node.id = "suite-mismatch"' "$GH_STUB_DIR/check-page" > "$route"
online
assert_eq 1 "$STATUS"
assert_contains "$OUTPUT" 'check suite identity or publisher changed'
rm "$route"

it 'unreadable or unrecognized net diff evidence refuses before querying check runs'
git_tool="$(command -v git)"
diff_tools="$(mktemp -d)"; track_tmp "$diff_tools"
{
    printf '#!/usr/bin/env bash\n'
    cat <<'BASH'
case "$*" in
    *' diff --name-status -z --no-renames --no-ext-diff '*)
        if [ "$BAD_DIFF" = unreadable ]; then exit 1; fi
        printf 'X\000some-path\000'
        exit 0 ;;
esac
BASH
    printf 'exec %q "$@"\n' "$git_tool"
} > "$diff_tools/git"
chmod +x "$diff_tools/git"
for bad in unreadable unknown; do
    : > "$GH_STUB_DIR/requests"
    BAD_DIFF="$bad" PATH="$diff_tools:$PATH" online
    assert_eq 1 "$STATUS" "$bad net diff"
    assert_contains "$OUTPUT" 'net diff for path checks'
    assert_not_contains "$(cat "$GH_STUB_DIR/requests")" PrdkitPathCheck
done

it 'a malformed trusted map refuses before requesting check runs'
for invalid in '{' '{"version":1,"checks":{},"paths":{}}' \
    '{"version":2,"checks":{},"paths":{},"extra":[]}' \
    '{"version":2,"checks":{"One":"app:0"},"paths":{}}' \
    '{"version":2,"checks":{"One":"app:2147483648"},"paths":{}}' \
    '{"version":2,"checks":{"One":"app:12","One":"app:13"},"paths":{}}' \
    '{"version":2,"checks":{"One":"app:12","one":"app:13"},"paths":{}}' \
    '{"version":2,"checks":{},"paths":{"src/**":["One"]}}'; do
    git update-ref refs/remotes/origin/main "$path_policy"
    printf '%s\n' "$invalid" | trusted_edit refs/remotes/origin/main "$map"
    : > "$GH_STUB_DIR/requests"
    online
    assert_eq 1 "$STATUS" "$invalid"
    assert_contains "$OUTPUT" 'review-checks.json'
    assert_not_contains "$(cat "$GH_STUB_DIR/requests")" PrdkitPathCheck
done

it 'no trusted map and a legacy evidence map make no check requests and add no output fields'
# A PATH with every tool but python3: the gate reads a legacy map without the Python helper.
no_python="$(mktemp -d)"; track_tmp "$no_python"
IFS=: read -r -a path_dirs <<< "$PATH"
for dir in "${path_dirs[@]}"; do
    for tool in "$dir"/*; do
        name="${tool##*/}"
        [[ "$name" != python3* && -x "$tool" && ! -d "$tool" && ! -e "$no_python/$name" ]] || continue
        ln -s "$tool" "$no_python/$name"
    done
done
for version in absent legacy legacy-without-python; do
    git update-ref refs/remotes/origin/main "$path_base"
    if [ "$version" != absent ]; then
        printf '%s\n' '{"src/**":["No such run"],"version":["A literal glob"]}' |
            trusted_edit refs/remotes/origin/main "$map"
    fi
    : > "$GH_STUB_DIR/requests"
    if [ "$version" = legacy-without-python ]; then PATH="$no_python" online; else online; fi
    assert_eq 0 "$STATUS" "$OUTPUT"
    assert_not_contains "$OUTPUT" '"path_checks"'
    assert_not_contains "$(cat "$GH_STUB_DIR/requests")" PrdkitPathCheck
    if [ "$version" = absent ]; then
        before="$(jq -c 'del(.policy_at)' <<< "$OUTPUT")"
        requests_before="$(cat "$GH_STUB_DIR/requests")"
    else
        assert_eq "$before" "$(jq -c 'del(.policy_at)' <<< "$OUTPUT")"
        assert_eq "$requests_before" "$(cat "$GH_STUB_DIR/requests")"
    fi
done
# A python3 older than 3.11 counts as no evaluator.
old_python="$(mktemp -d)"; track_tmp "$old_python"
cp -P "$no_python"/* "$old_python"/
printf '#!/bin/sh\nexit 1\n' > "$old_python/python3"; chmod +x "$old_python/python3"
for runtime in "$no_python" "$old_python"; do
    git update-ref refs/remotes/origin/main "$path_policy"
    PATH="$runtime" online
    assert_eq 1 "$STATUS" 'a version 2 map without Python 3.11 fails closed'
    assert_contains "$OUTPUT" 'requires the installed review_checks.py and Python 3.11 or newer'
done

it 'the evaluator refuses a malformed map of arrays; without it the gate reads none, as before'
for invalid in '{"src/**":["One"] "docs/**":["One"]}' '{"src/**":[]}' '{"src/**":["One","One"]}'; do
    git update-ref refs/remotes/origin/main "$path_base"
    printf '%s\n' "$invalid" | trusted_edit refs/remotes/origin/main "$map"
    : > "$GH_STUB_DIR/requests"
    online
    assert_eq 1 "$STATUS" "$invalid"
    assert_contains "$OUTPUT" 'review-checks.json'
    assert_not_contains "$(cat "$GH_STUB_DIR/requests")" PrdkitPathCheck
    PATH="$no_python" online
    assert_eq 0 "$STATUS" "without Python: $invalid"
    assert_not_contains "$OUTPUT" '"path_checks"'
done

it 'only a map the evaluator reads as legacy skips evaluation'
# The Python parser is the oracle: the shape check may send a legacy map on to it, never the reverse.
shape="$(mktemp -d)"; track_tmp "$shape"
while IFS= read -r candidate; do
    printf '%s\n' "$candidate" > "$shape/map.json"
    if (source "$PK_ROOT/scripts/github-reviews-lib.sh"; github_review_legacy_map "$shape/map.json"); then
        run python3 -I -B -c 'import sys; sys.path.insert(0, sys.argv[1]); import review_checks
try: rules, apps = review_checks.parse_map(open(sys.argv[2], "rb").read())
except ValueError: sys.exit(0)
sys.exit(apps is not None)' "$PK_ROOT/scripts" "$shape/map.json"
        assert_eq 0 "$STATUS" "skipped only as legacy: $candidate"
    fi
done <<'MAPS'
{"src/**":["One"],"version":["A literal glob"]}
{"a":[],"b":["x","y"]}
{ "a" : [ "{" , "}" ] , "b\"" : ["\\"] }
{"version":2,"checks":{"One":"app:12"},"paths":{"src/**":["One"]}}
{"version":2,"checks":[],"paths":[]}
{"version":"2","checks":["x"],"paths":["y"]}
{"checks":{},"paths":{}}
{"a":["x"]}{"b":["y"]}
{"a":["x"]]
["a"]
{"a":"x"}
{"a":[{"b":1}]}
MAPS
assert_eq 1 "$( (source "$PK_ROOT/scripts/github-reviews-lib.sh"
    printf '%s\n' '{"version":2,"checks":{"One":"app:12"},"paths":{"src/**":["One"]}}' > "$shape/v2.json"
    github_review_legacy_map "$shape/v2.json"); echo $?)" 'a version 2 map is never treated as legacy'
finish
