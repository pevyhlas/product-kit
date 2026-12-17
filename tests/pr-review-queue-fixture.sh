#!/usr/bin/env bash
# The shared single-member queue graph and transport for queue and process suites.
# shellcheck disable=SC2034,SC2016 # Harness state and generated Git shim.

it 'prepare the queue graph and transport fixture'
instrument
cp "$PK_ROOT/scripts/merge_queue.py" "$FIX/merge_queue.py" || exit 1
cp "$PK_ROOT/scripts/review_merge_equivalence.py" "$FIX/" || exit 1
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
    extra="$(jq -cn --arg ref "$branch" --arg target "$group_branch" --arg tip "$queue_target" --argjson n "$number" '
        {node_id:("PR-"+($n|tostring)),draft:false,merged:false,
         head:{ref:$ref,repo:{id:42,full_name:"owner/repo"}},
         base:{ref:$target,sha:$tip,repo:{id:42,full_name:"owner/repo"}}}')" || return 1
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
group="$single_group"
first_step="$(queue_apply "$queue_target" "$close41")" || exit 1
two_group="$(queue_apply "$first_step" "$close42")" || exit 1
git checkout -q --detach "$head41"
git commit -qm 'same patch on a new head' --allow-empty
moved41="$(git rev-parse HEAD)"
carry_group="$(queue_apply "$queue_target" "$moved41")" || exit 1
target_advance="$queue_target"

group_branch="integration/review"
before_page="$queue_fixture/routes/queue-integration%2Freview-before-first.json"
after_page="$queue_fixture/routes/queue-integration%2Freview-after-first.json"
head41_record="$queue_fixture/pulls/41.json"
native_marker='query PrdkitReviews'

queue_transport_policy() { # preview, invalid or hanging
    local result="$1" message
    git checkout -q --detach "$queue_policy" || return 1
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
    } > .prdkit/scripts/bash/check-review.sh || return 1
    case "$result" in
        preview) message='native structural preview' ;;
        invalid) message='native capture is truncated' ;;
        hanging) message='native capture before supervisor interruption' ;;
    esac
    queue_commit "$message"
}

queue_event() {
    jq -n --arg ref "$queue_ref" --arg g "$group" --arg base "$queue_target" --arg target "$group_branch" '
        {action:"checks_requested",repository:{id:42,full_name:"owner/repo"},
         merge_group:{base_ref:("refs/heads/"+$target),base_sha:$base,head_ref:$ref,head_sha:$g}}' > "$FIX/event"
}

queue_publish() { # policy SHA, queue tail number, first and second member SHAs
    queue_ref="refs/heads/gh-readonly-queue/$group_branch/pr-$2-abcd"
    # Publish the same five fixture refs in one local fetch before invoking the launcher.
    git --git-dir="$queue_remote" fetch -q --atomic --no-tags "$PROJ" \
        "+$1:refs/heads/main" "+$queue_target:refs/heads/$group_branch" \
        "+$group:$queue_ref" "+$3:refs/pull/41/head" "+$4:refs/pull/42/head"
}

queue_member_reviews() { # first and second member SHAs, first member branch
    queue_pr 41 "$1" "$3" '{"state":"APPROVED","fullDatabaseId":"1101"}' &&
        queue_pr 42 "$2" 002-second '{"state":"APPROVED","fullDatabaseId":"1102"}' &&
        queue_pr 43 "$moved41" 003-later '{"state":"APPROVED","fullDatabaseId":"1103"}' &&
        queue_json_edit "$queue_fixture/pulls/43.json" '.queue_state="QUEUED"'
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
