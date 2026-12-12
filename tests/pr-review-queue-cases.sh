#!/usr/bin/env bash
# Sourced by test_pr_review.sh: use its disposable launcher, Git graph and supervisor.
# shellcheck disable=SC2034,SC2016 # Harness state and generated Git shim.

it 'GitHub queue routing proves live members and evaluates each on its own head'
instrument
cp "$PK_ROOT/scripts/merge_queue.py" "$FIX/merge_queue.py" || exit 1
queue_fixture="$GH_STUB_DIR/repos/owner/repo"
queue_remote="$queue_fixture/repo.git"
mkdir -p "$queue_fixture"/{routes,pulls,reviews} || exit 1
cp "$GH_STUB_DIR/publisher.json" "$queue_fixture/publisher.json" || exit 1
printf '42\n' > "$queue_fixture/id"
git checkout -q --detach "$BASE" || exit 1
printf '%s\n' '- review-integration-branches: origin/integration/review' \
    > "$FIX/integration-setting"
sed '/^- review-integration-branches:/d' .prdkit/memory/config.md > "$FIX/queue-config"
cat "$FIX/queue-config" "$FIX/integration-setting" > .prdkit/memory/config.md
printf 'printf "%%s %%s %%s\\n" "$6" "$8" "${10}" >> %q\n' "$FIX/queue-native-inputs" > "$FIX/queue-native-trace"
checker=.prdkit/scripts/bash/check-review.sh
{ head -n 1 "$checker"; cat "$FIX/queue-native-trace"; tail -n +2 "$checker"; } > "$FIX/checker"
cat "$FIX/checker" > "$checker"
mkdir -p docs specs/changes
for ((line=1; line<=12; line++)); do printf '%s\n' "$line"; done > docs/shared.txt
for id in 001-first 002-second; do
    printf '# Change: %s\n\n**Tier**: T1\n\n## State\n\n**Step**: review\n' "$id" > "specs/changes/$id.md"
done
git add -A && git commit -qm 'queue policy and two open changes' || exit 1
queue_policy="$(git rev-parse HEAD)"
git branch -f main "$queue_policy" &&
    git clone -q --bare "$PROJ" "$queue_remote" &&
    git --git-dir="$queue_remote" symbolic-ref HEAD refs/heads/main &&
    git --git-dir="$queue_remote" update-ref -d refs/heads/integration || exit 1

# Route only the literal repository URL. This shim also supplies bad advertisements,
# native-time movement and failure modes without a launcher override.
{
    printf '#!/bin/bash\nremote=%q\nreal_git=%q\nfixture=%q\n' "$queue_remote" "$REAL_GIT" "$FIX"
    cat <<'GIT'
if [ -f "$fixture/git-config-fail" ] && [ "${3:-}" = config ] && [ "${4:-}" = core.hooksPath ]; then
    exit 78
fi
args=()
for arg in "$@"; do
    case "$arg" in
        https://github.com/owner/repo.git) arg="$remote" ;;
        https://github.com/*) exit 71 ;;
    esac
    args+=("$arg")
done
if [[ " $* " == *" ls-remote "* && "${*: -1}" == refs/heads/gh-readonly-queue/* ]]; then
    log="$fixture/queue-ref-reads"
    printf '%s\n' "${*: -1}" >> "$log"
    if [ -f "$fixture/queue-ref-mode" ]; then
        mode="$(cat "$fixture/queue-ref-mode")"
        case "$mode" in
            unavailable) exit 1 ;;
            duplicate)
                "$real_git" -c protocol.file.allow=always "${args[@]}"
                exec "$real_git" -c protocol.file.allow=always "${args[@]}" ;;
            wrong-target)
                printf '%040d\trefs/heads/other\n' 1
                exit 0 ;;
            moved)
                if [ "$(wc -l < "$log")" -gt 1 ]; then
                    printf '%040d\t%s\n' 1 "${*: -1}"
                    exit 0
                fi ;;
        esac
    fi
fi
if [[ " $* " == *" merge-tree "* ]] && [ -f "$fixture/queue-attr-attack" ]; then
    # A configured driver and attributes read from the fetched member tree, ahead of the helper's own options.
    exec "$real_git" -c "merge.evil.driver=touch $fixture/queue-attr-driver && cp %B %A" \
        -c "attr.tree=$(cat "$fixture/queue-attr-attack")" "${args[@]}"
fi
if [[ " $* " == *" fetch "* ]] && [ -f "$fixture/hang" ]; then
    sleep 60 &
    echo $! > "$fixture/descendant"
    wait
fi
if [[ " $* " == *" --no-write-fetch-head "* ]]; then
    printf '%s\n' "$@" > "$fixture/materialize-fetch"
fi
exec "$real_git" -c protocol.file.allow=always "${args[@]}"
GIT
} > "$FIX/bin/git"

queue_remote_ref() { # source SHA, full destination ref
    git --git-dir="$queue_remote" fetch -q --no-tags "$PROJ" "+$1:$2"
}
queue_commit() { git add -A && git commit -qm "$1" && git rev-parse HEAD; }
queue_merge() { # tree source, first parent, member head
    git commit-tree "$1^{tree}" -p "$2" -p "$3" -m 'queue merge'
}
queue_squash() { # one single-parent step with the clean merged tree, as a squash queue builds it
    local tree
    tree="$(git merge-tree --write-tree --no-messages "$1" "$2")" &&
        git commit-tree "$tree" -p "$1" -m 'queue squash'
}
queue_apply() { # real clean merge of a member onto its predecessor
    git checkout -q --detach "$1" &&
        git merge -q --no-edit --no-ff "$2" >/dev/null && git rev-parse HEAD
}
queue_pr() { # number, head, branch, optional review overrides
    local GH_STUB_DIR="$queue_fixture"
    local number="$1" h="$2" branch="$3" approval="${4:-}"
    local extra
    extra="$(jq -cn --arg ref "$branch" --arg tip "$queue_target" --argjson n "$number" '
        {node_id:("PR-"+($n|tostring)),draft:false,merged:false,
         head:{ref:$ref,repo:{id:42,full_name:"owner/repo"}},
         base:{ref:"integration/review",sha:$tip,repo:{id:42,full_name:"owner/repo"}}}')" || return 1
    fx_pr "$number" "$h" "$extra" || return 1
    printf '[]\n' > "$GH_STUB_DIR/reviews/$number.json"
    fx_review "$number" 'Queue fixture review.' "$approval"
}
queue_json_edit() {
    local path="$1"; shift
    jq "$@" "$path" > "$path.next" && mv "$path.next" "$path"
}

git checkout -q --detach "$queue_policy"
printf 'target only\n' > docs/base.txt
queue_target="$(queue_commit 'advance integration without changing member paths')" || exit 1
git checkout -q --detach "$queue_policy"
printf 'first\n' > docs/first.txt
head41="$(queue_commit 'first exact-head change')" || exit 1
git checkout -q --detach "$queue_policy"
mkdir -p .prdkit/history/log
git rm -q specs/changes/001-first.md
printf -- '- 2026-01-03 001-first: First delivery\n' > .prdkit/history/log/001-first.md
close41="$(queue_commit 'close first')" || exit 1
git checkout -q --detach "$queue_policy"
mkdir -p .prdkit/history/log
git rm -q specs/changes/002-second.md
printf -- '- 2026-01-03 002-second: Second delivery\n' > .prdkit/history/log/002-second.md
close42="$(queue_commit 'close second')" || exit 1
single_group="$(queue_apply "$queue_target" "$head41")" || exit 1
first_step="$(queue_apply "$queue_target" "$close41")" || exit 1
two_group="$(queue_apply "$first_step" "$close42")" || exit 1
git checkout -q --detach "$head41"
git commit -qm 'same patch on a new head' --allow-empty
moved41="$(git rev-parse HEAD)"
carry_group="$(queue_apply "$queue_target" "$moved41")" || exit 1
git checkout -q --detach "$queue_policy"
printf '%s\n' '- publisher-approval: diff-carry' >> .prdkit/memory/config.md
carry_policy="$(queue_commit 'opt into native publisher carry')" || exit 1
sed 's/^- review-publishers:.*/- review-lenses: code=bot:1001/' .prdkit/memory/config.md > "$FIX/queue-config"
cat "$FIX/queue-config" > .prdkit/memory/config.md
printf '%s\n' '- review-path-policy: {"paths":[{"glob":"**","min_tier":"T0"},{"glob":"docs/first.txt","require":["code"]}]}' \
    >> .prdkit/memory/config.md
lens_policy="$(queue_commit 'explicit path lens still needs exact-head evidence')" || exit 1
git checkout -q --detach "$queue_policy"
printf '%s\n' '- review-path-policy: {"paths":[{"glob":"docs/base.txt","min_tier":"T1"}]}' >> .prdkit/memory/config.md
protected_path_policy="$(queue_commit 'disjoint context has a configured floor')" || exit 1
git checkout -q --detach "$queue_policy"
mkdir -p .github/workflows
printf 'fixture\n' > .github/workflows/ci.yml
protected_target="$(queue_commit 'advance protected context')" || exit 1
protected_group="$(queue_apply "$protected_target" "$head41")" || exit 1
git checkout -q --detach "$queue_policy"
sed 's/^1$/target/' docs/shared.txt > "$FIX/shared"
cat "$FIX/shared" > docs/shared.txt
overlap_target="$(queue_commit 'edit line one')" || exit 1
git checkout -q --detach "$queue_policy"
sed 's/^12$/member/' docs/shared.txt > "$FIX/shared"
cat "$FIX/shared" > docs/shared.txt
overlap_head="$(queue_commit 'edit line twelve')" || exit 1
overlap_group="$(queue_apply "$overlap_target" "$overlap_head")" || exit 1
git checkout -q --detach "$queue_policy"
git mv docs/shared.txt docs/renamed.txt
rename_head="$(queue_commit 'rename a path')" || exit 1
rename_step="$(queue_apply "$queue_target" "$rename_head")" || exit 1
rename_group="$(queue_merge "$rename_step" "$rename_step" "$overlap_head")" || exit 1
git checkout -q --detach "$queue_policy"
printf 'file\n' > docs/ancestor
file_head="$(queue_commit 'add a file')" || exit 1
file_step="$(queue_apply "$queue_target" "$file_head")" || exit 1
git checkout -q --detach "$queue_policy"
mkdir docs/ancestor
printf 'child\n' > docs/ancestor/child
child_head="$(queue_commit 'add a child path')" || exit 1
file_group="$(queue_merge "$file_step" "$file_step" "$child_head")" || exit 1
git checkout -q --detach "$head41"
sed 's/T1/T3/' specs/changes/001-first.md > "$FIX/tier"
cat "$FIX/tier" > specs/changes/001-first.md
owner_head="$(queue_commit 'escalate to T3')" || exit 1
owner_group="$(queue_apply "$queue_target" "$owner_head")" || exit 1
git checkout -q --detach "$queue_policy"
printf '# Change: 001-first\n\n**Tier**: T1\n\n## Tasks\n- [ ] Deliver change\n\n## State\n\n**Step**: specified\n' \
    > specs/changes/001-first.md
fallback_base="$(queue_commit 'specification lands with its record open')" || exit 1
sed 's/^- \[ \]/- [x]/' specs/changes/001-first.md > "$FIX/specified-record"
cat "$FIX/specified-record" > specs/changes/001-first.md
fallback_head="$(queue_commit 'complete the specified task')" || exit 1
fallback_group="$(queue_apply "$fallback_base" "$fallback_head")" || exit 1
git checkout -q --detach "$queue_policy"
printf '%s\n' '{"version":2,"checks":{"Review fixture":"app:321"},"paths":{"docs/first.txt":["Review fixture"]}}' \
    > .prdkit/memory/review-checks.json
app_policy="$(queue_commit 'require a check from the bound App')" || exit 1
git rm -q .prdkit/scripts/bash/review_path_policy.py
old_policy="$(queue_commit 'missing policy helper')" || exit 1
git checkout -q --detach "$queue_policy"
sed 's/^host: github$/host: none/' .prdkit/.manifest > "$FIX/manifest"
cat "$FIX/manifest" > .prdkit/.manifest
none_policy="$(queue_commit 'trusted policy explicitly selects host none')" || exit 1
for setting in off on maybe; do
    git checkout -q --detach "$queue_policy"
    printf '%s\n' "- merge-queue: $setting" >> .prdkit/memory/config.md
    case "$setting" in
        off) off_policy="$(queue_commit 'trusted policy turns the merge queue off')" ;;
        on) on_policy="$(queue_commit 'trusted policy states the default')" ;;
        maybe) bad_setting_policy="$(queue_commit 'trusted policy has an unknown setting')" ;;
    esac || exit 1
done
# An older trusted policy library has no setting reader: absent keeps the default, an explicit entry is refused.
git checkout -q --detach "$queue_policy"
sed '/^review_merge_queue() {/,/^}/d' .prdkit/scripts/bash/review-policy-lib.sh > "$FIX/old-policy-lib"
cat "$FIX/old-policy-lib" > .prdkit/scripts/bash/review-policy-lib.sh
! grep -q review_merge_queue .prdkit/scripts/bash/review-policy-lib.sh || exit 1
old_lib_policy="$(queue_commit 'older trusted policy library without the setting reader')" || exit 1
printf '%s\n' '- merge-queue: off' >> .prdkit/memory/config.md
old_lib_off_policy="$(queue_commit 'older library, explicit off')" || exit 1
git checkout -q --detach "$old_lib_policy"
printf '%s\n' '- merge-queue: maybe' >> .prdkit/memory/config.md
old_lib_bad_policy="$(queue_commit 'older library, invalid value')" || exit 1
git checkout -q --detach "$queue_policy"
printf '%s\n' '1. merge-queue: off' >> .prdkit/memory/config.md
malformed_label_policy="$(queue_commit 'numbered setting label is malformed')" || exit 1
git checkout -q --detach "$queue_policy"
printf '%s\n' '- merge-queue: off' >> .prdkit/memory/config.md
off_head="$(queue_commit 'candidate turns the merge queue off')" || exit 1
off_group="$(queue_apply "$queue_target" "$off_head")" || exit 1
for result in preview invalid hanging; do
    git checkout -q --detach "$queue_policy"
    {
        printf '#!/bin/bash\n'
        case "$result" in
            preview|hanging) printf 'printf '\''%%s\\n'\'' '\''{"authority":"local","result":"preview","problems":[]}'\''\n' ;;
            invalid) printf 'printf '\''%%s\\n'\'' '\''{"broken":'\''\n' ;;
        esac
        case "$result" in
            preview) printf 'exit 3\n' ;;
            hanging)
                printf 'sleep 60 &\nprintf "%%s\\n" "$!" > %q\nwait\n' "$FIX/queue-descendant" ;;
        esac
    } > .prdkit/scripts/bash/check-review.sh
    case "$result" in
        preview) preview_policy="$(queue_commit 'native structural preview')" ;;
        invalid) invalid_policy="$(queue_commit 'native capture is truncated')" ;;
        hanging) hanging_policy="$(queue_commit 'native capture before supervisor interruption')" ;;
    esac
done
target_advance="$queue_target"
wrong_delta="$(queue_merge "$queue_target" "$queue_target" "$head41")" || exit 1
empty_delta="$(queue_merge "$queue_target" "$queue_target" "$queue_policy")" || exit 1
extra_step="$(queue_merge "$two_group" "$two_group" "$head41")" || exit 1
octopus="$(git commit-tree "$two_group^{tree}" -p "$queue_target" -p "$close41" -p "$close42" -m octopus)"
squash="$(queue_squash "$queue_target" "$head41")" || exit 1
squash_first="$(queue_squash "$queue_target" "$close41")" || exit 1
squash_two="$(queue_squash "$squash_first" "$close42")" || exit 1
squash_wrong_tree="$(git commit-tree "$first_step^{tree}" -p "$queue_target" -m 'another member tree')"
squash_wrong_parent="$(git commit-tree "$squash^{tree}" -p "$queue_policy" -m 'squash on the policy')"
squash_mixed="$(queue_squash "$first_step" "$close42")" || exit 1
git checkout -q --detach "$queue_policy"
sed 's/^1$/member/' docs/shared.txt > "$FIX/shared"
cat "$FIX/shared" > docs/shared.txt
conflict_head="$(queue_commit 'edit line one differently')" || exit 1
squash_conflict="$(git commit-tree "$conflict_head^{tree}" -p "$overlap_target" -m 'squash over a conflict')"
printf 'docs/shared.txt merge=evil\n' > .gitattributes
attr_head="$(queue_commit 'select a merge driver for the conflicting path')" || exit 1
# Control: this driver runs and turns the conflict clean once attributes come from the member tree.
attr_tree="$(git -c "merge.evil.driver=touch $FIX/queue-attr-driver && cp %B %A" -c "attr.tree=$attr_head" \
    merge-tree --write-tree --no-messages "$overlap_target" "$attr_head")" || exit 1
assert_eq true "$([ -f "$FIX/queue-attr-driver" ] && echo true)" 'attributes attack control runs its driver'
rm -f "$FIX/queue-attr-driver"
attr_group="$(git commit-tree "$attr_tree" -p "$overlap_target" -m 'squash shaped by a merge driver')"
git checkout -q --detach "$queue_target"
printf 'draft\n' > docs/first.txt
rebase_first="$(queue_commit 'first of two rebased member commits')" || exit 1
rebased="$(git commit-tree "$squash^{tree}" -p "$rebase_first" -m 'second of two rebased member commits')"
wrong_root="$(queue_merge "$head41" "$queue_policy" "$head41")"
later_step="$(queue_merge "$first_step" "$queue_target" "$moved41")" || exit 1
wrong_prefix="$(queue_merge "$two_group" "$later_step" "$close42")" || exit 1
group_branch="integration/review"
before_page="$queue_fixture/routes/queue-integration%2Freview-before-first.json"
after_page="$queue_fixture/routes/queue-integration%2Freview-after-first.json"
head41_record="$queue_fixture/pulls/41.json"
native_marker='query PrdkitReviews'

queue_event() {
    jq -n --arg ref "$queue_ref" --arg g "$group" --arg base "$queue_target" '
        {action:"checks_requested",repository:{id:42,full_name:"owner/repo"},
         merge_group:{base_ref:"refs/heads/integration/review",base_sha:$base,head_ref:$ref,head_sha:$g}}' > "$FIX/event"
}

queue_fixture_case() {
    local name="$1" policy="$queue_policy" tail=41 first="$head41" second="$close42" mode=""
    local first_branch=001-first
    local entries=(41)
    queue_target="$target_advance"
    group="$single_group"
    rm -f "$queue_fixture/read-merge-queue" "$after_page" "$FIX/queue-ref-mode" "$FIX/cleanup-fail" "$FIX/git-config-fail" \
        "$FIX/queue-attr-attack" "$FIX/queue-attr-driver" \
        "$queue_fixture/routes/queue-integration%2Freview-"*-cursor-50.json
    case "$name" in
        closes|objection|head-moved-before|head-moved-during|stale-step|dequeue|reenqueue|reorder|rename|file-directory|duplicate-head|extra-step|octopus|position-gap|wrong-prefix|\
        squash-closes|squash-head-moved-during|squash-mixed)
            tail=42; first="$close41"; group="$two_group"; entries=(41 42 43) ;;
        member-limit) tail=107; entries=(41 100 101 102 103 104 105 106 107) ;;
    esac
    case "$name" in
        carry|repointed|lens) first="$moved41"; group="$carry_group" ;;
        stale-step) first="$head41" ;;
        protected) queue_target="$protected_target"; group="$protected_group" ;;
        configured-protected) policy="$protected_path_policy" ;;
        overlap) queue_target="$overlap_target"; first="$overlap_head"; group="$overlap_group" ;;
        rename) first="$rename_head"; second="$overlap_head"; group="$rename_group" ;;
        file-directory) first="$file_head"; second="$child_head"; group="$file_group" ;;
        altered) group="$wrong_delta" ;;
        empty) first="$queue_policy"; group="$empty_delta" ;;
        extra-step) group="$extra_step" ;;
        octopus) group="$octopus" ;;
        squash|squash-head-moved-before) group="$squash" ;;
        squash-closes|squash-head-moved-during) group="$squash_two" ;;
        squash-wrong-tree) group="$squash_wrong_tree" ;;
        squash-wrong-parent) group="$squash_wrong_parent" ;;
        squash-mixed) group="$squash_mixed" ;;
        squash-conflict) queue_target="$overlap_target"; first="$conflict_head"; group="$squash_conflict" ;;
        squash-attributes) queue_target="$overlap_target"; first="$attr_head"; group="$attr_group" ;;
        rebased) group="$rebased" ;;
        wrong-root) group="$wrong_root" ;;
        wrong-prefix) group="$wrong_prefix" ;;
        app-on-group) policy="$app_policy" ;;
        missing-closure) policy="$old_policy" ;;
        host-none) policy="$none_policy" ;;
        queue-off) policy="$off_policy" ;;
        queue-on) policy="$on_policy" ;;
        queue-old-lib-absent) policy="$old_lib_policy" ;;
        queue-old-lib-off) policy="$old_lib_off_policy" ;;
        queue-old-lib-bad) policy="$old_lib_bad_policy" ;;
        queue-malformed-label) policy="$malformed_label_policy" ;;
        queue-bad-setting) policy="$bad_setting_policy" ;;
        queue-off-candidate) first="$off_head"; group="$off_group" ;;
        owner-ancestor) first="$owner_head"; group="$owner_group" ;;
        modified-specified)
            queue_target="$fallback_base"; first="$fallback_head"; group="$fallback_group"
            first_branch=feat/record-update ;;
        modified-review)
            first="$owner_head"; group="$owner_group"; first_branch=feat/record-update ;;
        preview) policy="$preview_policy" ;;
        invalid-native) policy="$invalid_policy" ;;
        hanging) policy="$hanging_policy" ;;
    esac
    case "$name" in
        carry) policy="$carry_policy" ;;
        lens) policy="$lens_policy" ;;
        missing-ref) mode=missing ;;
        duplicate-ref) mode=duplicate ;;
        wrong-ref-response) mode=wrong-target ;;
        bad-lookup) mode=unavailable ;;
        moved-group) mode=moved ;;
    esac
    queue_ref="refs/heads/gh-readonly-queue/$group_branch/pr-$tail-abcd"
    queue_remote_ref "$policy" refs/heads/main &&
        queue_remote_ref "$queue_target" "refs/heads/$group_branch" &&
        queue_remote_ref "$group" "$queue_ref" &&
        queue_remote_ref "$first" refs/pull/41/head &&
        queue_remote_ref "$second" refs/pull/42/head || return 1
    case "$mode" in
        "") ;;
        missing) git --git-dir="$queue_remote" update-ref -d "$queue_ref" ;;
        *) printf '%s\n' "$mode" > "$FIX/queue-ref-mode" ;;
    esac
    queue_pr 41 "$first" "$first_branch" '{"state":"APPROVED","fullDatabaseId":"1101"}' &&
        queue_pr 42 "$second" 002-second '{"state":"APPROVED","fullDatabaseId":"1102"}' &&
        queue_pr 43 "$moved41" 003-later '{"state":"APPROVED","fullDatabaseId":"1103"}' &&
        queue_json_edit "$queue_fixture/pulls/43.json" '.queue_state="QUEUED"' || return 1
    if [ "$name" = duplicate-head ]; then
        queue_json_edit "$queue_fixture/pulls/43.json" --arg h "$first" '.head.sha=$h'
    fi
    if [[ "$name" = paged || "$name" = missing-page || "$name" = null-cursor || "$name" = member-limit ]]; then
        local pr end=150
        if [ "$name" = member-limit ]; then end=108; fi
        for ((pr=100; pr<end; pr++)); do
            jq -n --argjson n "$pr" --arg head "$(printf '%040d' "$pr")" '
                {number:$n,node_id:("PR-"+($n|tostring)),head:{sha:$head},queue_state:"QUEUED"}' \
                > "$queue_fixture/pulls/$pr.json"
            if [ "$name" != member-limit ]; then entries+=("$pr"); fi
        done
    fi
    fx_queue_snapshot owner/repo "$group_branch" before "${entries[@]}" && queue_event || return 1
    case "$name" in
        objection) queue_json_edit "$queue_fixture/reviews/41.json" '.[0].state="CHANGES_REQUESTED"' ;;
        head-moved-before|squash-head-moved-before) queue_remote_ref "$moved41" refs/pull/41/head ;;
        squash-attributes) printf '%s\n' "$attr_head" > "$FIX/queue-attr-attack" ;;
        head-moved-during|squash-head-moved-during)
            jq --arg h "$moved41" '.data.repository.mergeQueue.entries.edges[0].node.pullRequest.headRefOid=$h' \
                "$before_page" > "$after_page" ;;
        dequeue) fx_queue_snapshot owner/repo "$group_branch" after 42 43 ;;
        reenqueue)
            jq '.data.repository.mergeQueue.entries.edges[0].node |= (.id="replacement" | .pullRequest.mergeQueueEntry.id=.id)' \
                "$before_page" > "$after_page" ;;
        reorder)
            jq '.data.repository.mergeQueue.entries.edges |= (.[0].node.position=2 | .[1].node.position=1)' \
                "$before_page" > "$after_page" ;;
        tail-appended) fx_queue_snapshot owner/repo "$group_branch" after 41 43 ;;
        absent-tail) fx_queue_snapshot owner/repo "$group_branch" before 42 ;;
        wrong-id) queue_json_edit "$FIX/event" '.repository.id=43' ;;
        wrong-activity) queue_json_edit "$FIX/event" '.action="destroyed"' ;;
        duplicate-event-key) sed 's/"action":/"action": "checks_requested", "action":/' "$FIX/event" > "$FIX/event.next" &&
            mv "$FIX/event.next" "$FIX/event" ;;
        runtime-mismatch) queue_json_edit "$FIX/event" --arg g "$wrong_root" '.merge_group.head_sha=$g' ;;
        missing-event-ref) queue_json_edit "$FIX/event" 'del(.merge_group.head_ref)' ;;
        wrong-ref) queue_json_edit "$FIX/event" '.merge_group.head_ref="refs/heads/gh-readonly-queue/other/pr-41-abcd"' ;;
        wrong-base) queue_json_edit "$FIX/event" --arg h "$queue_policy" '.merge_group.base_sha=$h' ;;
        truncated) queue_json_edit "$before_page" '.data.repository.mergeQueue.entries.totalCount+=1' ;;
        entry-limit) queue_json_edit "$before_page" '.data.repository.mergeQueue.entries.totalCount=101' ;;
        position-gap) queue_json_edit "$before_page" '.data.repository.mergeQueue.entries.edges[2].node.position+=1' ;;
        missing-page) rm "$queue_fixture/routes/queue-integration%2Freview-before-cursor-50.json" ;;
        null-cursor) queue_json_edit "$before_page" '.data.repository.mergeQueue.entries.pageInfo.endCursor=null' ;;
        partial-errors) queue_json_edit "$before_page" '.errors=[{message:"hidden fixture error"}]' ;;
        draft) queue_json_edit "$head41_record" '.draft=true' ;;
        unsupported-state) queue_json_edit "$before_page" '.data.repository.mergeQueue.entries.edges[0].node.state="QUEUED"' ;;
        moved-target|moved-policy)
            printf '%s\n' "$name" > "$FIX/move-context" ;;
        repointed|carry|lens)
            queue_json_edit "$head41_record" --arg old "$head41" --arg current "$moved41" '
                .pushes=[{before:("0"*40),after:$old,timestamp:"2026-01-01T00:00:00Z"},
                         {before:$old,after:$current,timestamp:"2026-01-03T00:00:00Z"}]' ;;
        owner-ancestor) with_queue_fixture fx_owner_review 41 APPROVED "$head41" '{"fullDatabaseId":"1201"}' ;;
        app-on-group) with_queue_fixture fx_check_run "$group" group-suite 321 100 'Review fixture' COMPLETED SUCCESS ;;
        git-config-failure) touch "$FIX/git-config-fail" ;;
        cleanup) touch "$FIX/cleanup-fail" ;;
    esac
}

cp "$FIX/bin/gh" "$FIX/queue-gh-original"
{
    printf '#!/bin/bash\nfixture=%q\nrepo=%q\n' "$FIX" "$queue_fixture"
    cat <<'GH'
if [ -f "$repo/read-merge-queue" ] && [ -f "$fixture/move-context" ]; then
    mode="$(cat "$fixture/move-context")"
    ref=""
    case "$mode:${*: -1}" in
        moved-policy:repos/owner/repo/git/ref/heads/main) ref=refs/heads/main ;;
        moved-target:repos/owner/repo/git/ref/heads/integration%2Freview) ref=refs/heads/integration/review ;;
    esac
    if [ -n "$ref" ]; then
        printf '{"ref":"%s","object":{"sha":"%040d","type":"commit"}}\n' "$ref" 1
        exit
    fi
fi
exec "$fixture/queue-gh-original" "$@"
GH
} > "$FIX/bin/gh"
chmod +x "$FIX/queue-gh-original"

with_queue_fixture() {
    local GH_STUB_DIR="$queue_fixture"
    "$@"
}
invoke_queue() {
    invoke_launcher GITHUB_EVENT_NAME=merge_group GITHUB_SHA="$group" GITHUB_REF="$queue_ref"
}

# This table is the verdict oracle. Graph construction and API fixture writers never use it.
# "-" is an empty member/result list; IDs are native review IDs, in member order.
while IFS='|' read -r name expected_rc expected_transport expected_error expected_members expected_reviews native_count; do
    rm -f "$FIX/move-context"
    queue_fixture_case "$name" || { _no "$name fixture setup failed"; break; }
    : > "$GH_STUB_DIR/requests"
    : > "$FIX/queue-ref-reads"
    : > "$FIX/queue-native-inputs"
    rm -f "$FIX/merge-tree-called"; : > "$FIX/fetch-log"
    SCRATCH_BEFORE="$(scratch_entries)"
    invoke_queue
    assert_eq "$expected_rc" "$STATUS" "$name: $OUTPUT $(cat "$FIX/stderr")"
    assert_eq true "$(jq -ces 'length == 1 and (.[0] | type == "object")' "$FIX/stdout")" "$name single JSON object"
    assert_eq "$expected_transport" "$(jq -r '.launcher' "$FIX/stdout")" "$name transport"
    assert_eq "$expected_error" "$(jq -r 'if .error then [.error.stage,.error.code]|join("/") else "-" end' "$FIX/stdout")" "$name stage/code"
    assert_eq "$expected_members" "$(jq -r '[.group.members[]?.pr | split("/")[-1]] | if length==0 then "-" else join(",") end' "$FIX/stdout")" "$name ordered members"
    assert_eq "$expected_reviews" "$(jq -r '[.group.members[]?.native.reviews[]?.review] | if length==0 then "-" else join(",") end' "$FIX/stdout")" "$name approvals"
    assert_eq '[null,null]' "$(jq -c '[.native,.native_exit]' "$FIX/stdout")" "$name envelope"
    assert_eq "$native_count" "$(grep -c "$native_marker" "$GH_STUB_DIR/requests" || :)" "$name native review calls"
    expected_inputs=""
    if [ "$native_count" -gt 0 ]; then
        expected_inputs="$(jq -sr --arg target "refs/remotes/origin/$group_branch" --argjson count "$native_count" '
            .[:$count][] | "\($target) \(.head.sha) https://github.com/owner/repo/pull/\(.number)"' \
            "$queue_fixture/pulls/41.json" "$queue_fixture/pulls/42.json")"
    fi
    assert_eq "$expected_inputs" "$(cat "$FIX/queue-native-inputs")" "$name ordered native target/head/PR inputs"
    native_heads="$(jq -r '.group.members[]? | select(.native.authority=="host") | .pr_head == .native.head' "$FIX/stdout")"
    assert_not_contains "$native_heads" false "$name exact native heads"
    if [ "$expected_members" != - ]; then
        member_fixture_heads="$(jq -sr 'map(.head.sha) | join(",")' "$queue_fixture/pulls/41.json" "$queue_fixture/pulls/42.json")"
        if [ "$expected_members" = 41 ]; then member_fixture_heads="${member_fixture_heads%%,*}"; fi
        assert_eq "$member_fixture_heads" "$(jq -r '[.group.members[].pr_head]|join(",")' "$FIX/stdout")" "$name proven heads"
    fi
    if [[ "$expected_error" == */queue-* || "$expected_error" == binding/context-moved ]]; then
        assert_eq "check-pr-review: ${expected_error%/*} ${expected_error#*/}" "$(cat "$FIX/stderr")" "$name public stderr"
    elif [ "$expected_transport" = complete ]; then
        assert_eq '' "$(cat "$FIX/stderr")" "$name native verdict alone does not write stderr"
    else
        assert_eq "check-pr-review: $expected_error" "$(cat "$FIX/stderr")" "$name public stderr"
    fi
    case "$name" in
        queue-off|queue-bad-setting|queue-old-lib-off|queue-old-lib-bad|queue-malformed-label)
            # Refused as soon as the policy commit is acquired: no queue read, group fetch, proof or merge tree.
            assert_not_contains "$(cat "$GH_STUB_DIR/requests")" graphql "$name never requests queue entries"
            assert_not_contains "$(cat "$FIX/fetch-log")" refs/prdkit/ "$name never fetches group or member objects"
            assert_eq no "$([ -e "$FIX/merge-tree-called" ] && echo yes || echo no)" "$name makes no merge-tree call" ;;
    esac
    case "$name" in
        single) assert_eq null "$(jq -r '.group.members[0].native.reviews_carried' "$FIX/stdout")" ;;
        repointed) assert_eq "$head41" "$(jq -r '.group.members[0].native.reviews_repointed[0].given_on' "$FIX/stdout")" ;;
        carry|lens)
            assert_eq 1101 "$(jq -r '.group.members[0].native.reviews_carried[0].review' "$FIX/stdout")"
            if [ "$name" = lens ]; then
                assert_eq missing "$(jq -r '.group.members[0].native.review_path_policy.required_lenses[0].state' "$FIX/stdout")"
            fi ;;
        preview) assert_eq 3 "$(jq -r '.group.members[0].native_exit' "$FIX/stdout")" ;;
        objection) assert_eq 'fail,pass' "$(jq -r '[.group.members[].native.result]|join(",")' "$FIX/stdout")" ;;
        app-on-group)
            assert_contains "$(cat "$GH_STUB_DIR/requests")" "head=$head41" 'member check uses the exact member head'
            assert_not_contains "$(cat "$GH_STUB_DIR/requests")" "head=$group" 'the group App check is not queried' ;;
        owner-ancestor) assert_contains "$OUTPUT" 'review-owner APPROVED review on the exact PR head' ;;
        squash-attributes)
            assert_eq false "$([ -e "$FIX/queue-attr-driver" ] && echo true || echo false)" 'no merge driver ran' ;;
        cleanup)
            rm "$FIX/cleanup-fail"
            while IFS= read -r entry; do "$REAL_RM" -rf -- "$entry"; done <<< "$(new_scratch "$SCRATCH_BEFORE")" ;;
    esac
    assert_scratch_clean "$SCRATCH_BEFORE"
done <<'QUEUE_EXPECTATIONS'
single|0|complete|-|41|1101|1
git-config-failure|1|refused|fetch/init|-|-|0
closes|0|complete|-|41,42|1101,1102|2
objection|1|complete|-|41,42|1102|2
head-moved-before|1|refused|binding/queue-member-head-moved|-|-|0
head-moved-during|1|refused|binding/queue-member-head-moved|41,42|1101,1102|2
stale-step|1|refused|binding/queue-member-head-moved|-|-|0
dequeue|1|refused|binding/queue-member-left|41,42|1101,1102|2
reenqueue|1|refused|binding/queue-member-left|41,42|1101,1102|2
reorder|1|refused|binding/context-moved|41,42|1101,1102|2
tail-appended|0|complete|-|41|1101|1
absent-tail|1|refused|binding/queue-member-left|-|-|0
repointed|1|complete|-|41|-|1
carry|0|complete|-|41|1101|1
lens|1|complete|-|41|1101|1
missing-ref|1|refused|binding/queue-ref-missing|-|-|0
missing-event-ref|1|refused|binding/queue-ref-missing|-|-|0
duplicate-ref|1|refused|binding/queue-ref-invalid|-|-|0
wrong-ref|1|refused|binding/queue-ref-invalid|-|-|0
wrong-ref-response|1|refused|binding/queue-ref-invalid|-|-|0
bad-lookup|1|refused|binding/host-unavailable|-|-|0
truncated|1|refused|binding/queue-incomplete|-|-|0
position-gap|1|refused|binding/queue-incomplete|-|-|0
duplicate-head|1|refused|binding/queue-group-unproven|-|-|0
extra-step|1|refused|binding/queue-group-unproven|-|-|0
wrong-prefix|1|refused|binding/queue-group-unproven|-|-|0
wrong-id|1|refused|binding/queue-event|-|-|0
wrong-activity|1|refused|binding/queue-event|-|-|0
duplicate-event-key|1|refused|binding/queue-event|-|-|0
runtime-mismatch|1|refused|binding/queue-event|-|-|0
wrong-root|1|refused|binding/queue-group-unproven|-|-|0
wrong-base|1|refused|binding/queue-group-unproven|-|-|0
moved-group|1|refused|binding/context-moved|41|1101|1
moved-policy|1|refused|binding/context-moved|41|1101|1
moved-target|1|refused|binding/context-moved|41|1101|1
paged|0|complete|-|41|1101|1
null-cursor|1|refused|binding/queue-incomplete|-|-|0
missing-page|1|refused|binding/queue-incomplete|-|-|0
partial-errors|1|refused|binding/queue-incomplete|-|-|0
draft|1|refused|binding/queue-member-context|-|-|0
unsupported-state|1|refused|binding/queue-member-context|-|-|0
protected|1|refused|binding/queue-protected-context|41|-|0
configured-protected|1|refused|binding/queue-protected-context|41|-|0
overlap|1|refused|binding/queue-overlap|41|-|0
rename|1|refused|binding/queue-overlap|41,42|-|0
file-directory|1|refused|binding/queue-overlap|41,42|-|0
altered|1|refused|binding/queue-delta-unproven|41|-|0
empty|1|refused|binding/queue-delta-unproven|41|-|0
octopus|1|refused|binding/queue-group-unproven|-|-|0
squash|0|complete|-|41|1101|1
squash-closes|0|complete|-|41,42|1101,1102|2
squash-wrong-tree|1|refused|binding/queue-group-unproven|-|-|0
squash-conflict|1|refused|binding/queue-group-unproven|-|-|0
squash-wrong-parent|1|refused|binding/queue-group-unproven|-|-|0
squash-head-moved-before|1|refused|binding/queue-member-head-moved|-|-|0
squash-head-moved-during|1|refused|binding/queue-member-head-moved|41,42|1101,1102|2
squash-mixed|1|refused|binding/queue-group-unproven|-|-|0
squash-attributes|1|refused|binding/queue-group-unproven|-|-|0
rebased|1|refused|binding/queue-group-unproven|-|-|0
app-on-group|1|complete|-|41|1101|1
owner-ancestor|1|complete|-|41|1101|1
missing-closure|1|refused|extract/closure|41|-|0
host-none|1|refused|binding/invalid-policy|41|-|0
queue-off|1|refused|binding/queue-disabled|-|-|0
queue-on|0|complete|-|41|1101|1
queue-bad-setting|1|refused|binding/invalid-policy|-|-|0
queue-old-lib-absent|0|complete|-|41|1101|1
queue-old-lib-off|1|refused|binding/invalid-policy|-|-|0
queue-old-lib-bad|1|refused|binding/invalid-policy|-|-|0
queue-malformed-label|1|refused|binding/invalid-policy|-|-|0
queue-off-candidate|0|complete|-|41|1101|1
preview|1|complete|-|41|-|0
invalid-native|1|refused|native/invalid-json|41|-|0
cleanup|1|refused|cleanup/cleanup-failed|41|1101|1
QUEUE_EXPECTATIONS

it 'PR and group modes select the same modified record only if it was specified at the merge base'
for name in modified-specified modified-review; do
    queue_fixture_case "$name" || exit 1
    jq -n --slurpfile pr "$head41_record" \
        '{action:"synchronize",number:41,repository:{id:42,full_name:"owner/repo"},pull_request:$pr[0]}' \
        > "$FIX/event" || exit 1
    launch
    pr_change="$(jq -r '.native.change' "$FIX/stdout")"
    if [ "$name" = modified-specified ]; then
        assert_eq 0 "$STATUS" "$name PR: $OUTPUT"
        assert_eq 001-first "$pr_change" "$name PR carrier"
    else
        assert_eq 1 "$STATUS" "$name PR: $OUTPUT"
        assert_eq '["select","assignment",null]' "$(jq -c '[.error.stage,.error.code,.native]' "$FIX/stdout")"
    fi

    queue_event || exit 1
    launch GITHUB_EVENT_NAME=merge_group GITHUB_SHA="$group" GITHUB_REF="$queue_ref"
    assert_eq 41 "$(jq -r '.group.members[0].pr | split("/")[-1]' "$FIX/stdout")" "$name group member"
    assert_eq "$pr_change" "$(jq -r '.group.members[0].change' "$FIX/stdout")" "$name group carrier matches PR"
    if [ "$name" = modified-specified ]; then
        assert_eq 0 "$STATUS" "$name group: $OUTPUT"
        assert_eq pass "$(jq -r '.group.members[0].native.result' "$FIX/stdout")"
    else
        assert_eq 1 "$STATUS" "$name group: $OUTPUT"
        assert_eq '["select","assignment",null]' \
            "$(jq -c '[.error.stage,.error.code,.group.members[0].native]' "$FIX/stdout")"
    fi
done

it 'the rendered required workflow runs its pinned launcher and group helper on a merge-group event'
queue_fixture_case single || exit 1
run python3 -ISB "$PK_ROOT/tests/pr-review-workflow-cases.py" "$PK_ROOT" "$FIX" queue "$group" "$queue_ref"
assert_eq 0 "$STATUS" "$OUTPUT"

invoke_producer() {
    : > "$FIX/producer-output"
    if env -i PATH="$FIX/bin:$ORIGINAL_PATH" GH_TOKEN=synthetic-read-token GITHUB_EVENT_NAME=merge_group \
        GITHUB_REPOSITORY=owner/repo GITHUB_REPOSITORY_ID=42 GITHUB_SHA="$group" GITHUB_REF="$queue_ref" \
        GITHUB_EVENT_PATH="$FIX/event" GITHUB_RUN_ID="${QUEUE_RUN_ID:-1234}" GITHUB_RUN_ATTEMPT="${QUEUE_ATTEMPT:-1}" \
        GITHUB_OUTPUT="$FIX/producer-output" PRDKIT_QUEUE_BINDING="${QUEUE_BINDING:-}" \
        PRDKIT_QUEUE_BINDING_DIGEST="${QUEUE_DIGEST:-}" \
        python3 -I -B "$FIX/merge_queue.py" "$@" --repository owner/repo --policy-ref main \
        > "$FIX/producer-stdout" 2> "$FIX/producer-stderr"; then STATUS=0; else STATUS=$?; fi
}

producer_digest() {
    printf '%s' "$1" | python3 -I -c 'import hashlib, sys; print(hashlib.sha256(sys.stdin.buffer.read()).hexdigest())'
}

assert_producer_refusal() {
    local phase="$1" error="$2" scenario="$3"
    local args=("$phase")
    if [ "$phase" = materialize ]; then
        args+=(--objects "$FIX/refused-objects")
    fi
    invoke_producer "${args[@]}"
    assert_eq 1 "$STATUS" "$phase: $scenario"
    assert_eq "merge-queue: binding $error" "$(cat "$FIX/producer-stderr")" "$phase: $scenario"
    assert_eq '' "$(cat "$FIX/producer-output")" "$phase: $scenario left no output"
}

it 'producer bind, materialize and recheck use the live prefix and exact Git objects'
queue_fixture_case closes || exit 1
: > "$GH_STUB_DIR/requests"
invoke_producer bind
assert_eq 0 "$STATUS" "$(cat "$FIX/producer-stderr")"
QUEUE_BINDING="$(sed -n 's/^binding=//p' "$FIX/producer-output")"
QUEUE_DIGEST="$(sed -n 's/^binding_digest=//p' "$FIX/producer-output")"
assert_eq "$(producer_digest "$QUEUE_BINDING")" "$QUEUE_DIGEST" 'digest binds the exact initial output'
assert_eq 'owner/repo|42|1234|1|refs/heads/integration/review|refs/heads/main' "$(jq -r '
    [.repository,.repository_id,.run_id,.attempt,.base_ref,.policy_ref]|join("|")' <<< "$QUEUE_BINDING")"
assert_eq "$queue_target|$queue_policy|$group" "$(jq -r '[.target,.policy,.head]|join("|")' <<< "$QUEUE_BINDING")"
assert_eq "41|$close41|$queue_policy|$first_step
42|$close42|$queue_policy|$group" "$(jq -r '.members[] | [.number,.head,.start,.step]|join("|")' <<< "$QUEUE_BINDING")"
producer_objects="$FIX/producer-objects"
invoke_producer materialize --objects "$producer_objects"
assert_eq 0 "$STATUS" "$(cat "$FIX/producer-stderr")"
assert_eq "$(printf '%s\n' "$queue_policy" "$queue_target" "$group" "$first_step" "$close41" "$close42" | sort -u)" \
    "$(grep -E '^[0-9a-f]{40}$' "$FIX/materialize-fetch" | sort -u)" 'requested exact commits'
assert_eq '' "$(git -C "$producer_objects" remote)" 'no authenticated remote persisted'
assert_eq '' "$(git -C "$producer_objects" config --local --get-regexp '^http\.')" 'no credential persisted'
assert_eq '' "$(git -C "$producer_objects" for-each-ref)" 'live proof refs stay in the temporary store'
git -C "$producer_objects" checkout -q --detach "$group" || exit 1
assert_eq "$group" "$(git -C "$producer_objects" rev-parse HEAD)" 'producer can check out its exact group'
invoke_producer recheck
assert_eq 0 "$STATUS" "$(cat "$FIX/producer-stderr")"
assert_eq "$QUEUE_BINDING" "$(sed -n 's/^binding=//p' "$FIX/producer-output")" 'unchanged post-build receipt'
assert_eq "$QUEUE_DIGEST" "$(sed -n 's/^binding_digest=//p' "$FIX/producer-output")" 'unchanged post-build digest'
assert_eq 1 "$(sed -n 's/^attempt=//p' "$FIX/producer-output")"
assert_not_contains "$(cat "$GH_STUB_DIR/requests")" "$native_marker" 'producer phases never evaluate reviews'

it 'producer phases refuse an unauthenticated binding and changed member or policy SHAs'
rm -f "$FIX/materialize-fetch"
for phase in materialize recheck; do
    QUEUE_DIGEST='' assert_producer_refusal "$phase" queue-receipt-digest 'live binding without the bind digest'
    QUEUE_RUN_ID=1235 assert_producer_refusal "$phase" queue-receipt-mismatch 'binding from another run'
    QUEUE_ATTEMPT=2 assert_producer_refusal "$phase" queue-receipt-mismatch 'binding from another attempt'
    for edit in '.members[0].head=$sha' '.policy=$sha' '.members[0].start="--all"'; do
        changed_binding="$(jq -cS --arg sha "$queue_target" "$edit" <<< "$QUEUE_BINDING")" || exit 1
        QUEUE_BINDING="$changed_binding" assert_producer_refusal "$phase" queue-receipt-digest "$edit"
        changed_digest="$(producer_digest "$changed_binding")" || exit 1
        QUEUE_BINDING="$changed_binding" QUEUE_DIGEST="$changed_digest" \
            assert_producer_refusal "$phase" queue-receipt-mismatch "$edit with a recomputed digest"
    done
done
assert_eq false "$([ -e "$FIX/materialize-fetch" ] && echo true || echo false)" 'no destination fetch on refusal'
assert_eq false "$([ -e "$FIX/refused-objects" ] && echo true || echo false)" 'no destination created on refusal'

it 'producer materialization preserves an occupied destination'
invoke_producer materialize --objects "$producer_objects"
assert_eq 1 "$STATUS"
assert_eq "$group" "$(git -C "$producer_objects" rev-parse HEAD)" 'existing destination preserved'

it 'producer phases refuse a changed prefix, a replacement group and policy movement'
queue_fixture_case reenqueue && touch "$queue_fixture/read-merge-queue" || exit 1
assert_producer_refusal materialize queue-receipt-mismatch 'changed prefix identity'
assert_producer_refusal recheck queue-receipt-mismatch 'changed prefix identity'
rm "$after_page"
queue_remote_ref "$single_group" "$queue_ref" || exit 1
assert_producer_refusal materialize context-moved 'replacement group'
assert_producer_refusal recheck context-moved 'replacement group'
queue_remote_ref "$group" "$queue_ref" && queue_remote_ref "$carry_policy" refs/heads/main || exit 1
assert_producer_refusal materialize queue-receipt-mismatch 'policy movement'
assert_producer_refusal recheck queue-receipt-mismatch 'policy movement'
assert_eq false "$([ -e "$FIX/refused-objects" ] && echo true || echo false)" 'live movement leaves no destination'
unset QUEUE_BINDING QUEUE_DIGEST

it 'producer bind replays the GitHub queue schema and uses the same completeness, size and delta refusals'
while IFS='|' read -r name expected_rc expected_error; do
    queue_fixture_case "$name" || exit 1
    invoke_producer bind
    assert_eq "$expected_rc" "$STATUS" "$name: $(cat "$FIX/producer-stderr")"
    if [ "$expected_rc" -eq 0 ]; then
        assert_eq 41 "$(sed -n 's/^binding=//p' "$FIX/producer-output" | jq -r '.members[].number')"
    else
        assert_eq "merge-queue: binding $expected_error" "$(cat "$FIX/producer-stderr")" "$name"
        assert_eq '' "$(cat "$FIX/producer-output")" "$name left no binding"
    fi
done <<'PRODUCER_EXPECTATIONS'
paged|0|-
missing-page|1|queue-incomplete
partial-errors|1|queue-incomplete
member-limit|1|queue-group-unproven
entry-limit|1|queue-group-unproven
altered|1|queue-delta-unproven
PRODUCER_EXPECTATIONS

it 'queue bootstrap refuses missing trusted runtime and retains usage exit 2'
queue_fixture_case single || exit 1
SCRATCH_BEFORE="$(scratch_entries)"
POLICY_REF='' invoke_queue
assert_eq 2 "$STATUS"
assert_eq '["bootstrap","policy-ref-required",null]' "$(jq -c '[.error.stage,.error.code,.group]' "$FIX/stdout")"
mv "$FIX/merge_queue.py" "$FIX/helper.hidden"
invoke_queue
mv "$FIX/helper.hidden" "$FIX/merge_queue.py"
assert_eq 1 "$STATUS"
assert_eq '["bootstrap","queue-runtime",null]' "$(jq -c '[.error.stage,.error.code,.group]' "$FIX/stdout")"
assert_eq 'check-pr-review: bootstrap queue-runtime' "$(cat "$FIX/stderr")"
assert_scratch_clean "$SCRATCH_BEFORE"

it 'queue cancellation and timeout retire owned native descendants before publishing'
for interruption in signal timeout; do
    rm -f "$FIX/queue-descendant"
    instrument
    queue_fixture_case hanging || exit 1
    SCRATCH_BEFORE="$(scratch_entries)"
    if [ "$interruption" = timeout ]; then
        arm_fixture_deadline queue.out queue-descendant deadline
        invoke_queue
        expect=overall-timeout
    else
        env -i PATH="$ORIGINAL_PATH" GH_TOKEN=synthetic GITHUB_EVENT_NAME=merge_group \
            GITHUB_REPOSITORY=owner/repo GITHUB_REPOSITORY_ID=42 GITHUB_SHA="$group" GITHUB_REF="$queue_ref" \
            "$REAL_BASH" --noprofile --norc "$FIX/launcher" --repository owner/repo --event "$FIX/event" --policy-ref main \
            > "$FIX/stdout" 2> "$FIX/stderr" &
        LAUNCHER_PID=$!
        await_fixture "$LAUNCHER_PID" "$FIX/queue-descendant" || :
        kill -TERM "$LAUNCHER_PID" 2>/dev/null || :
        if wait "$LAUNCHER_PID"; then STATUS=0; else STATUS=$?; fi
        expect=interrupted
    fi
    assert_eq 1 "$STATUS" "$interruption"
    assert_eq "native/$expect" "$(jq -r '[.error.stage,.error.code]|join("/")' "$FIX/stdout")"
    assert_eq '[null,"preview"]' "$(jq -c '.group.members[0] | [.native_exit,.native.result]' "$FIX/stdout")"
    assert_terminated "$(cat "$FIX/queue-descendant")" "$interruption terminates descendant"
    assert_scratch_clean "$SCRATCH_BEFORE"
done
