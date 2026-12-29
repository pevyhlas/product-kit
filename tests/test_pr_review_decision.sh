#!/usr/bin/env bash
# Integrated native decisions and direct carrier selection against real Git history.
# shellcheck disable=SC2016,SC2034 # Generated scripts and shared fixture inputs.
source "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
source "$TESTS_DIR/pr-review-launcher-fixture.sh" || exit 1

source "$PK_ROOT/scripts/common.sh"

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

it 'trusted publisher carry uses the integration target and the default branch proof and policy'
{ git show "$BASE:.prdkit/memory/config.md"; echo '- publisher-approval: diff-carry'; } |
    trusted_edit refs/heads/main .prdkit/memory/config.md || exit 1
printf 'base work\n' | trusted_edit refs/heads/integration notes.txt || exit 1
merged_tree="$(git merge-tree --write-tree "$HEAD_SHA" integration)" || exit 1
merged_head="$(git commit-tree "$merged_tree" -p "$HEAD_SHA" -p integration -m 'merge integration')" || exit 1
for protected in false true; do
    if $protected; then
        printf '%s\n' '{"version":1,"protected_paths":["notes.txt"]}' |
            trusted_edit refs/heads/main .prdkit/memory/review-merge.json || exit 1
    fi
    bindings "$merged_head" feat/carrier integration
    jq --arg old "$HEAD_SHA" '.pushes=[{after:$old,timestamp:"2026-01-01T00:00:00Z"},
        {before:$old,after:.head.sha,timestamp:"2026-01-03T00:00:00Z"}]' \
        "$GH_STUB_DIR/pulls/7.json" > "$FIX/pr" && mv "$FIX/pr" "$GH_STUB_DIR/pulls/7.json" || exit 1
    launch
    assert_eq 0 "$STATUS" "a refused carry alone cannot fail T0: $OUTPUT"
    if $protected; then
        assert_eq '["host",[],[],[]]' "$(jq -c '.native | [.authority,.reviews_carried,.reviews,.problems]' "$FIX/stdout")"
        assert_contains "$(jq -r '.native.warnings[]' "$FIX/stdout")" 'Imported policy drift'
    else
        assert_eq "$HEAD_SHA" "$(jq -r '.native.reviews_carried[].given_on' "$FIX/stdout")" "$OUTPUT"
    fi
done
git branch -f main "$BASE"
git branch -f integration "$BASE"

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

it 'trusted launcher selects a closed sweep carrier and verifies its isolated T3 deletion'
git checkout -q --detach "$BASE" || exit 1
mkdir -p specs/changes
printf '# Older\n**Tier**: T3\n## State\n**Step**: delivered\n' > specs/changes/019-older.md
git add specs/changes && git commit -qm 'Already delivered' && git branch -f main HEAD || exit 1
printf '# Cleanup\n**Tier**: T2\n## State\n**Step**: review\n' > specs/changes/001-carrier.md
git add specs && git commit -qm 'New carrier' || exit 1
git rm -q specs/changes/019-older.md && mkdir -p .prdkit/history/log || exit 1
printf -- '- 2026-01-01 019-older: delivered\n' > .prdkit/history/log/019-older.md
git add .prdkit/history/log && git commit -qm close --trailer 'Prdkit-Close-Carrier: 001-carrier 019-older sweep' || exit 1
git rm -q specs/changes/001-carrier.md || exit 1
printf -- '- 2026-01-01 001-carrier: archived one record\n' > .prdkit/history/log/001-carrier.md
git add .prdkit/history/log && git commit -qm 'Close carrier' || exit 1
bindings "$(git rev-parse HEAD)" 001-carrier; launch
assert_eq 0 "$STATUS" "$OUTPUT"
assert_eq '["001-carrier","T2",false,"host"]' "$(jq -c '.native | [.change,.tier,.record_open,.authority]' "$FIX/stdout")"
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

# Exercise complete-history selection directly from the exact production function. This avoids
# pretending fixture host registration is real and makes the graph matrix fast on native macOS.
it 'complete selector histories use real Git, NUL paths and the production function'
sed -n '/^select_carrier() {/,/^}/p' "$PK_ROOT/scripts/check-pr-review.sh" > "$FIX/selector"
sed -n '/^capture_file() {/,/^}/p' "$PK_ROOT/scripts/check-pr-review.sh" > "$FIX/capture-helper"
source "$FIX/capture-helper"
source "$FIX/selector"
ln -s "$PK_ROOT/scripts" "$FIX/trusted"
objects="$PROJ"; root="$FIX"; topology=''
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

finish
