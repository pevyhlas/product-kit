#!/usr/bin/env bash
# Two real launcher paths with a trusted topology: external carrier and linked queue member.
# The API stub and local Git transport are the only replacements.
source "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
use_gh_stub || exit 1
fx_repo_set --topology kit/canon=missing kit/linked=missing || exit 1
canon="$GH_STUB_DIR/clones/kit/canon"
worker="$GH_STUB_DIR/clones/kit/linked"
linked="$GH_STUB_DIR/repos/kit/linked"
base="$(git -C "$worker" rev-parse HEAD)" || exit 1
pr=17

tools="$GH_STUB_DIR/trusted-bin"
launcher="$GH_STUB_DIR/launcher"
event="$GH_STUB_DIR/event.json"
real_git="$(command -v git)" || exit 1
python="$(command -v python3)" || exit 1
json="$(command -v jq)" || exit 1
mkdir "$tools" && mkdir -p "$linked"/{pulls,reviews,check-suites} &&
    cp "$GH_STUB_DIR/publisher.json" "$linked/publisher.json" &&
    ln -s "$python" "$tools/python3" && ln -s "$json" "$tools/jq" || exit 1
printf '#!/bin/bash\nexport GH_STUB_DIR=%q\nexec %q "$@"\n' \
    "$GH_STUB_DIR" "$GH_STUB_DIR/bin/gh" > "$tools/gh" || exit 1
# shellcheck disable=SC2016 # Literal variables in the offline Git transport.
{
    printf '#!/bin/bash\nexport GIT_ALLOW_PROTOCOL=file\n'
    printf '%s\n' 'args=(); for arg in "$@"; do case "$arg" in'
    printf 'https://github.com/kit/linked.git) arg=%q ;;\n' "$linked/repo.git"
    printf '%s\n' 'esac; args+=("$arg"); done'
    printf 'exec %q "${args[@]}"\n' "$real_git"
} > "$tools/git" || exit 1
chmod +x "$tools/gh" "$tools/git" || exit 1
# shellcheck disable=SC2016 # Expand the fixture path in the disposable launcher.
sed 's|^PATH=|PATH="$TEST_TOOLS":|' "$PK_ROOT/scripts/check-pr-review.sh" > "$launcher" || exit 1
# Refuse before invoking the launcher if the fixed PATH was not instrumented.
# shellcheck disable=SC2016
grep -q '^PATH="\$TEST_TOOLS":/usr/bin:' "$launcher" || exit 1
cp "$PK_ROOT/scripts/merge_queue.py" "$GH_STUB_DIR/merge_queue.py" || exit 1
cp "$PK_ROOT/scripts/review_merge_equivalence.py" "$GH_STUB_DIR/" || exit 1

seed_pr() { # branch head [body]
    local GH_STUB_DIR="$linked" head="$2" payload
    payload="$(jq -cn --arg ref "$1" --arg base "$base" --arg body "${3:-}" '
        {node_id:"pr-linked-17",merged:false,draft:false,body:$body,
         head:{ref:$ref,repo:{id:42,full_name:"kit/linked"}},
         base:{ref:"main",sha:$base,repo:{id:42,full_name:"kit/linked"}}}')" || return 1
    git --git-dir="$linked/repo.git" fetch -q "$worker" "+$head:refs/pull/$pr/head" &&
        fx_pr "$pr" "$head" "$payload" &&
        printf '[]\n' > "$linked/reviews/$pr.json" &&
        printf '{}\n' > "$linked/check-suites/$head.json" &&
        fx_review "$pr" 'review fixture' '{"state":"APPROVED","fullDatabaseId":"1101"}' &&
        fx_check_run "$head" "linked-$head" 321 100 'Review fixture' COMPLETED SUCCESS
}

launch() {
    env -i TEST_TOOLS="$tools" GIT_ALLOW_PROTOCOL=file GIT_CONFIG_NOSYSTEM=1 GIT_CONFIG_GLOBAL=/dev/null \
        GH_TOKEN=receiving-token PRDKIT_CROSS_REPO_READ_TOKEN=fixture-token \
        GITHUB_REPOSITORY=kit/linked GITHUB_REPOSITORY_ID=42 "$@" \
        /bin/bash "$launcher" --repository kit/linked --event "$event" --policy-ref main
}

it 'the fixed-PATH direct launcher accepts a declared external carrier from trusted topology'
carrier_record=specs/changes/003-carrier.md
carrier_format='# Change: Linked carrier\n\n**Opened**: 2026-01-01 · **Tier**: T1 · **Parts**: P2 · **Delivery**: cross-repo · **Lenses**: none\n\n## Tasks\n\n- [ ] (P2) T001 Deliver the linked part — PR: https://github.com/kit/linked/pull/17\n\n## State\n\n**Step**: %s\n'
fx_record_state "$canon" specified "$carrier_record" "$carrier_format" &&
    git --git-dir="$GH_STUB_DIR/repos/kit/canon/repo.git" fetch -q "$canon" refs/heads/product/canon:refs/heads/product/canon &&
    git -C "$worker" checkout -qb carrier-delivery || exit 1
printf 'carrier code\n' > "$worker/implementation.txt" &&
    printf '\nCarrier part details.\n' >> "$worker/specs/parts/part-2.md" &&
    git -C "$worker" add -A && git -C "$worker" commit -qm 'deliver external task' || exit 1
head="$(git -C "$worker" rev-parse HEAD)" || exit 1
seed_pr carrier-delivery "$head" 'Change: kit/canon:3' &&
    jq -n --argjson pr "$pr" --slurpfile record "$linked/pulls/$pr.json" \
        '{action:"synchronize",number:$pr,repository:{id:42,full_name:"kit/linked"},pull_request:$record[0]}' > "$event" || exit 1
run launch GITHUB_EVENT_NAME=pull_request
assert_eq 0 "$STATUS" "$OUTPUT"
assert_eq 'kit/canon:3 kit/canon:3 verified' \
    "$(jq -r '.native | [.change,.multi_repo.carrier.locator,.multi_repo.status] | join(" ")' <<< "$OUTPUT")"

it 'the fixed-PATH queue launcher preserves the linked topology verdict and head-bound approval'
git -C "$worker" checkout -qb 002-linked && mkdir -p "$worker/specs/changes" || exit 1
printf '# Linked delivery\n\n**Tier**: T1 · **Parts**: P2\n\n## State\n\n**Step**: review\n' \
    > "$worker/specs/changes/002-linked.md" &&
    git -C "$worker" add -A && git -C "$worker" commit -qm 'record the linked change' || exit 1
head="$(git -C "$worker" rev-parse HEAD)" || exit 1
queue_ref="refs/heads/gh-readonly-queue/main/pr-$pr-abcd"
group="$(git -C "$worker" commit-tree "$head^{tree}" -p "$base" -p "$head" -m 'queue merge')" || exit 1
git -C "$worker" update-ref "$queue_ref" "$group" &&
    git --git-dir="$linked/repo.git" fetch -q "$worker" "$queue_ref:$queue_ref" &&
    seed_pr 002-linked "$head" &&
    fx_queue_snapshot kit/linked main before "$pr" &&
    jq -n --arg ref "$queue_ref" --arg g "$group" --arg base "$base" '
        {action:"checks_requested",repository:{id:42,full_name:"kit/linked"},
         merge_group:{base_ref:"refs/heads/main",base_sha:$base,head_ref:$ref,head_sha:$g}}' > "$event" || exit 1
: > "$GH_STUB_DIR/requests"
run launch GITHUB_EVENT_NAME=merge_group GITHUB_SHA="$group" GITHUB_REF="$queue_ref"
assert_eq 0 "$STATUS" "$OUTPUT"
assert_eq "kit/canon verified $head 1101" "$(printf '%s\n' "$OUTPUT" | jq -Rr 'fromjson? | .group.members[0].native |
    [.multi_repo.root.repository,.multi_repo.status,.head,.reviews[0].review] | join(" ")')"
assert_eq $'queue repo=kit/linked branch=main snapshot=before cursor=first\nqueue repo=kit/linked branch=main snapshot=after cursor=first' \
    "$(grep '^queue repo=' "$GH_STUB_DIR/requests")"

finish
