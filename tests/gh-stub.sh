#!/usr/bin/env bash
# Fixture-only GitHub host. Never delegates to a real gh or makes a network request.
# See use_gh_stub and fx_* in lib.sh. Routes may be replaced by files under routes/.
# Each repos/<owner>/<repo> directory has its own routes; organization ruleset routes are top-level.
# Without repos/, owner/repo also uses the top level.
# Contents reads return raw bytes from repo.git and append repo, ref and path to file-reads.
# A pulls/N.next.json snapshot replaces pulls/N.json after pulls/N.keep reads (a live PR edit).
# comments/N.json holds PR N's issue comments; issues/comments/ID finds one across them
# (comments/edited/ID.json is that comment edited after the list read).
set -euo pipefail
: "${GH_STUB_DIR:?use_gh_stub must select a fixture directory}"
printf '%s\n' "$*" >> "$GH_STUB_DIR/requests"
[ "${GH_STUB_OFFLINE:-false}" != true ] || exit 1
case "${1:-}:${2:-}" in
    api:*) command=api; shift ;;
    repo:view) command='repo-view'; shift 2 ;;
    *) echo 'gh stub: expected api or repo view' >&2; exit 2 ;;
esac
endpoint=""; query=""; filter=""; paginate=false; method=GET; include=false; slurp=false; escapes=false; hostname=""
owner=owner; name=repo; number=1; after=""; head=""; suite=""
fields=""; content_ref=""; queue_branch=""; queue_size=""; operation_name=""
multi_repo=false
if [ -d "$GH_STUB_DIR/repos" ]; then
    multi_repo=true
    unset owner name
fi
while [ "$#" -gt 0 ]; do
    case "$1" in
        graphql) endpoint=graphql ;;
        --paginate) paginate=true ;;
        --slurp) slurp=true ;;
        --include) include=true ;;
        --allow-escape-sequences) escapes=true ;;
        --method) shift; method="$1" ;;
        --json) shift; fields="$1" ;;
        --jq|-q) shift; filter="$1" ;;
        --header|-H) shift ;;
        --hostname) shift; [ "$1" = github.com ] || exit 1; hostname="$1" ;;
        --field|-F|--raw-field|-f)
            shift
            key="${1%%=*}"; value="${1#*=}"
            case "$key" in
                query) query="$value" ;;
                owner) owner="$value" ;; name) name="$value" ;;
                number|pr) number="$value" ;; endCursor|after) after="$value" ;;
                head) head="$value" ;; suite) suite="$value" ;;
                ref) content_ref="$value" ;;
                branch) queue_branch="$value" ;; cursor) after="$value" ;;
                size) queue_size="$value" ;; operationName) operation_name="$value" ;;
                *) echo "gh stub: unknown field $key" >&2; exit 2 ;;
            esac ;;
        --*) echo "gh stub: unknown option $1" >&2; exit 2 ;;
        *) [ -z "$endpoint" ] || { echo 'gh stub: extra endpoint' >&2; exit 2; }
           endpoint="${1#https://api.github.com/}"; endpoint="${endpoint#/}" ;;
    esac
    shift
done
emit() { if [ -n "$filter" ]; then jq -r "$filter"; else cat; fi; }
valid_repo() {
    [[ "$1" =~ ^[A-Za-z0-9-]+/[A-Za-z0-9_.-]+$ && "$1" != */. && "$1" != */.. ]]
}
checkout_repo() {
    local origin checkout candidate name match=""
    origin="$(git remote get-url origin 2>/dev/null)" || origin=""
    case "$origin" in
        ''|/*) ;;
        *) checkout="$(git rev-parse --show-toplevel)" || return 1
           origin="$checkout/$origin" ;;
    esac
    for candidate in "$GH_STUB_DIR"/repos/*/*; do
        name="${candidate#"$GH_STUB_DIR/repos/"}"
        valid_repo "$name" && [ "$origin" -ef "$candidate/repo.git" ] || continue
        [ -z "$match" ] || { echo 'gh stub: several fixtures match the checkout origin' >&2; return 1; }
        match="$name"
    done
    [ -n "$match" ] || { echo 'gh stub: no fixture for the checkout origin' >&2; return 1; }
    printf '%s\n' "$match"
}
select_suite_fixture() {
    local check_file candidate
    for check_file in "$GH_STUB_DIR"/repos/*/*/check-suites/*.json; do
        candidate="${check_file#"$GH_STUB_DIR/repos/"}"; candidate="${candidate%/check-suites/*}"
        valid_repo "$candidate" && [ -f "$check_file" ] || continue
        jq -e --arg suite "$suite" 'has($suite)' "$check_file" >/dev/null || continue
        [ -z "$suite_file" ] || { echo "gh stub: several matches for suite $suite" >&2; exit 1; }
        suite_file="$check_file"
        repo="$candidate"
    done
    [ -n "$suite_file" ] || { echo "gh stub: no fixture for suite $suite" >&2; exit 1; }
    head="${suite_file##*/}"; head="${head%.json}"
}
select_fixture() {
    if "$multi_repo"; then
        [ -n "$repo" ] || repo="$(checkout_repo)" || exit 1
        if valid_repo "$repo" && [ -d "$GH_STUB_DIR/repos/$repo" ]; then
            fixture="$GH_STUB_DIR/repos/$repo"
            return
        fi
    else
        repo="${repo:-owner/repo}"
        [ "$repo" != owner/repo ] || return 0
        # Activity is matched by head repository against the base repository's PR fixtures.
        case "$route" in activity\?ref=*\&per_page=100) valid_repo "$repo" && return 0 ;; esac
    fi
    echo "gh stub: no fixture for repository $repo" >&2
    exit 1
}
default_ref() { git --git-dir="$fixture/repo.git" symbolic-ref HEAD; }
fixture_git() { git --git-dir="$fixture/repo.git" "$@"; }
decode_uri() { # GitHub contents paths and ref query values may be URL-encoded.
    local text="${1//\\/\\\\}"
    printf '%b' "${text//%/\\x}"
}

fixture="$GH_STUB_DIR"
if [ "$command" = repo-view ]; then
    repo="$endpoint"
    select_fixture
    branch=""
    if [ -d "$fixture/repo.git" ]; then
        ref="$(default_ref)"
        branch="${ref#refs/heads/}"
    fi
    jq -cn --arg repo "$repo" --arg branch "$branch" --arg fields "$fields" '
        {nameWithOwner:$repo,url:("https://github.com/"+$repo),
         defaultBranchRef:(if $branch=="" then null else {name:$branch} end)}
        | with_entries(select(.key as $key | $fields | split(",") | index($key)))' | emit
    exit
fi

repo=""
route="$endpoint"
case "${endpoint%%\?*}" in
    repos/*/*)
        rest="${endpoint#repos/}"
        owner="${rest%%/*}"; rest="${rest#*/}"
        repo="$owner/${rest%%[/?]*}"
        route="${endpoint#"repos/$repo/"}" ;;
    graphql)
        if [ -n "${owner+x}${name+x}" ]; then repo="${owner-}/${name-}"; fi ;;
esac
alias_route="${route%%\?*}"
operation=""; suite_file=""
if [ "$endpoint" = graphql ]; then
    operation="$(printf '%s\n' "$query" | awk '
        !found && /^[[:space:]]*(query|mutation)[[:space:]]+[A-Za-z_]/ {
            sub(/^[[:space:]]*(query|mutation)[[:space:]]+/, "")
            sub(/[^A-Za-z_0-9].*/, ""); operation=$0; found=1
        }
        END { if (found) print operation }')"
    [ -n "$operation" ] || { echo 'gh stub: a named GraphQL operation is required' >&2; exit 2; }
    route="graphql:$operation"
    if "$multi_repo" && [ -z "$repo" ]; then
        case "$operation" in
            PrdkitPathCheckRuns|PrdkitPathCheckWorkflow)
                [ -n "$suite" ] || exit 1
                select_suite_fixture ;;
        esac
    fi
fi
case "$endpoint" in
    orgs/*/rulesets/*) ;; # Read the top-level route without a checkout repository.
    *) select_fixture ;;
esac
case "${GH_STUB_FAIL:-}" in
    "$route"|"$endpoint"|"$alias_route"|"$route:$after") echo "gh stub: injected failure: $route" >&2; exit 1 ;;
esac
override="$fixture/routes/$(printf '%s' "$route" | tr '/?&=:' '_____').json"
if [ "$operation" = PrdkitOwnerScope ] && [ -f "$override.next" ]; then
    emit < "$override"
    mv "$override.next" "$override"
    exit
fi
if [ "$operation" = ProductKitMergeQueue ]; then
    [ "$operation_name" = "$operation" ] && [ "$hostname" = github.com ] &&
        [ "$queue_size" = 50 ] && git check-ref-format "refs/heads/$queue_branch" || exit 2
    case "$after" in ""|cursor-50) ;; *) exit 2 ;; esac
    branch_route="$(jq -nr --arg branch "$queue_branch" '$branch | @uri')"
    snapshot=before
    if [ -f "$fixture/read-merge-queue" ]; then snapshot=after; fi
    override="$fixture/routes/queue-$branch_route-$snapshot-${after:-first}.json"
    if [ ! -f "$override" ] && [ "$snapshot" = after ]; then
        override="$fixture/routes/queue-$branch_route-before-${after:-first}.json"
    fi
    [ -f "$override" ] || exit 1
    printf 'queue repo=%s branch=%s snapshot=%s cursor=%s\n' "$repo" "$queue_branch" "$snapshot" "${after:-first}" \
        >> "$GH_STUB_DIR/requests"
    if jq -e '.data.repository.mergeQueue.entries.pageInfo.hasNextPage == false' "$override" >/dev/null; then
        : > "$fixture/read-merge-queue"
    fi
    emit < "$override"
    exit
fi
if [ "$operation" = PrdkitReviews ] && [ -f "$fixture/routes/graphql_PrdkitReviews-$number.json" ]; then
    override="$fixture/routes/graphql_PrdkitReviews-$number.json"
fi
if [ "$operation" = PrdkitReviews ] && [ -f "$fixture/routes/graphql_PrdkitReviews-later.json" ]; then
    if [ -f "$fixture/read-reviews" ]; then override="$fixture/routes/graphql_PrdkitReviews-later.json"; fi
    : > "$fixture/read-reviews"
fi
if [ "$operation" = PrdkitCheckFacts ]; then
    if [ -f "$fixture/rerun" ] && [ -f "$fixture/routes/graphql_PrdkitCheckFacts-rerun.json" ]; then
        override="$fixture/routes/graphql_PrdkitCheckFacts-rerun.json"
    elif [ -n "$after" ]; then
        case "$after" in cursor-[0-9]*) override="$fixture/routes/graphql_PrdkitCheckFacts-$after.json" ;; *) exit 2 ;; esac
    elif [ -f "$fixture/routes/graphql_PrdkitCheckFacts-later.json" ]; then
        if [ -f "$fixture/read-check-facts" ]; then
            override="$fixture/routes/graphql_PrdkitCheckFacts-later.json"
        fi
        : > "$fixture/read-check-facts"
    fi
fi
if [ "$operation" = PrdkitPRFacts ] && [ -f "$fixture/routes/graphql_PrdkitPRFacts-later.json" ]; then
    if [ -f "$fixture/read-pr-facts" ]; then
        override="$fixture/routes/graphql_PrdkitPRFacts-later.json"
    fi
    : > "$fixture/read-pr-facts"
fi
case "$route" in
    actions/runs/*/jobs\?filter=all\&per_page=100)
        $paginate && $slurp && [ "$hostname" = github.com ] && [ -f "$override" ] || exit 2 ;;
    actions/jobs/*/rerun)
        [ "$method" = POST ] && $include && [ -f "$override" ] || exit 2
        printf '%s\n' "$route" >> "$fixture/rerun"
        cat "$override"; exit ;;
    actions/jobs/*/logs)
        [ "$method" = GET ] && $include && $escapes && [ -f "${override%.json}.txt" ] || exit 2
        cat "${override%.json}.txt"; exit ;;
    rules/branches/*\&page=*)
        if [ -f "${override%.json}-later.json" ]; then
            if [ -f "$fixture/read-branch-rules" ]; then override="${override%.json}-later.json"; fi
            : > "$fixture/read-branch-rules"
        fi ;;
    rules/branches/*)
        $paginate && $slurp || exit 2 ;;
esac
if $include && [ -f "${override%.json}.http" ]; then cat "${override%.json}.http"; exit; fi
if [ -f "$override" ]; then emit < "$override"; exit; fi
if [ "${GH_STUB_FULL_RULE_PAGES:-false}" = true ] && [[ "$route" == rules/branches/*\?per_page=100\&page=* ]]; then
    page="${route##*=}"
    [[ "$page" =~ ^[1-9][0-9]*$ ]] || exit 2
    jq -n --argjson page "$page" '[range(100) | {type:"deletion", ruleset_id:(($page - 1) * 100 + . + 1)}]'
    exit
fi
if [ "$endpoint" = graphql ]; then
    case "$operation" in
        PrdkitPathCheckSuites|PrdkitPathCheckRuns|PrdkitPathCheckWorkflow)
            if [ -n "$suite" ] && [ -z "$suite_file" ]; then
                for check_file in "$fixture/check-suites/"*.json; do
                    if jq -e --arg suite "$suite" 'has($suite)' "$check_file" >/dev/null; then
                        head="${check_file##*/}"; head="${head%.json}"
                        break
                    fi
                done
            fi
            [[ "$head" =~ ^[0-9a-f]{40}$ ]] || exit 1
            page_size="${GH_STUB_PAGE_SIZE:-100}"; offset=0
            if [ -n "$after" ]; then
                [[ "$after" =~ ^cursor-([1-9][0-9]*)$ ]] || exit 1
                offset="${BASH_REMATCH[1]}"
            fi
            items="$fixture/check-suites/$head.json"
            [ -f "$items" ] || items=/dev/null
            printf 'page %s head=%s suite=%s after=%s\n' "$operation" "$head" "$suite" "$after" >> "$GH_STUB_DIR/requests"
            jq -n --slurpfile fixture "$items" --arg repo "$repo" --arg head "$head" --arg suite "$suite" --arg operation "$operation" \
                --argjson offset "$offset" --argjson size "$page_size" '
                def page:
                    length as $total | ($offset + $size) as $next |
                    {totalCount:$total, nodes:.[$offset:$next],
                     pageInfo:{hasNextPage:($next < $total),
                               endCursor:(if length > $offset then "cursor-\($next)" else null end)}};
                ($fixture[0] // {}) |
                if $suite == "" then
                     {data:{repository:{nameWithOwner:$repo,object:{
                        oid:$head,checkSuites:(to_entries | map({id:.key,app:.value.app}) | page)}}}}
                elif $operation == "PrdkitPathCheckWorkflow" then
                    {data:{node:{id:$suite,workflowRun:.[$suite].workflowRun}}}
                else
                    .[$suite] | {data:{node:{
                         id:$suite,commit:{oid:$head},repository:{nameWithOwner:$repo},app,
                        checkRuns:((.runs // []) | page)}}}
                end' | emit ;;
        PrdkitReviews|PrdkitOwnerComments)
            pr="$fixture/pulls/$number.json"
            connection=reviews
            if [ "$operation" = PrdkitOwnerComments ]; then connection=comments; fi
            items="$fixture/$connection/$number.json"
            [ -f "$pr" ] && [ -f "$items" ] || exit 1
            page_size="${GH_STUB_PAGE_SIZE:-100}"; offset=0
            if [ -n "$after" ]; then
                case "$after" in cursor-*) offset="${after#cursor-}" ;; *) exit 1 ;; esac
                case "$offset" in ''|*[!0-9]*) exit 1 ;; esac
                [ "$offset" -gt 0 ] && [ $((offset % page_size)) -eq 0 ] || exit 1
            fi
            total="$(jq length "$items")"
            [ "$offset" -le "$total" ] || exit 1
            while :; do
                printf 'page %s pr=%s after=%s\n' "$operation" "$number" "$after" >> "$GH_STUB_DIR/requests"
                next=$((offset + page_size)); more=false
                [ "$next" -ge "$total" ] || more=true
                jq -n --slurpfile pr "$pr" --slurpfile items "$items" --arg repo "$repo" --arg connection "$connection" \
                    --argjson offset "$offset" --argjson size "$page_size" --argjson more "$more" --arg cursor "cursor-$next" '
                    $pr[0] as $p | {data:{repository:{nameWithOwner:$repo,pullRequest:{
                        number:$p.number, author:$p.author,
                        state:(if $p.merged_at!=null then "MERGED" else ($p.state|ascii_upcase) end),
                        headRefOid:$p.head.sha, headRefName:$p.head.ref, baseRefName:$p.base.ref,
                        headRepository:(if $p.head.repo==null then null else {nameWithOwner:$p.head.repo.full_name} end),
                        createdAt:$p.created_at, merged:($p.merged_at != null),
                         ($connection):{totalCount:($items[0]|length),nodes:$items[0][$offset:($offset+$size)],
                            pageInfo:{hasNextPage:$more,endCursor:$cursor}}}}}}' | emit
                if [ "${GH_STUB_PARTIAL:-}" = "$route" ] || [ "${GH_STUB_PARTIAL:-}" = "$endpoint" ]; then break; fi
                if ! $paginate || ! $more; then break; fi
                after="cursor-$next"; offset="$next"
            done ;;
        *) echo "gh stub: unknown operation $operation" >&2; exit 1 ;;
    esac
    exit
fi
case "${GH_STUB_PARTIAL:-}" in
    "$route"|"$endpoint"|"$alias_route") printf '%s\n' '{"incomplete":'; exit ;;
esac
case "$route" in
    "repos/$repo"|"repos/$repo"\?*)
        [ -d "$fixture/repo.git" ] || { echo "gh stub: no fixture route $route" >&2; exit 1; }
        ref="$(default_ref)"
        id=null; [ ! -f "$fixture/id" ] || id="$(cat "$fixture/id")"
        jq -cn --arg repo "$repo" --arg branch "${ref#refs/heads/}" --argjson id "$id" \
            '{full_name:$repo,default_branch:$branch} + (if $id==null then {} else {id:$id,node_id:("repo-"+($id|tostring))} end)' | emit ;;
    git/ref/heads/*)
        ref="refs/heads/$(decode_uri "${route#git/ref/heads/}")"
        sha="$(fixture_git show-ref --verify --hash "$ref")"
        jq -cn --arg ref "$ref" --arg sha "$sha" '{ref:$ref,object:{type:"commit",sha:$sha}}' | emit ;;
    git/commits/*)
        sha="${route#git/commits/}"
        [[ "$sha" =~ ^[0-9a-f]{40}$ ]] || exit 1
        tree="$(fixture_git rev-parse "$sha^{tree}")"
        jq -cn --arg sha "$sha" --arg tree "$tree" '{sha:$sha,tree:{sha:$tree}}' | emit ;;
    git/trees/*\?recursive=1)
        sha="${alias_route#git/trees/}"
        [[ "$sha" =~ ^[0-9a-f]{40}$ ]] || exit 1
        fixture_git ls-tree -r -t -l -z "$sha" | jq -Rs --arg sha "$sha" '
            {sha:$sha,truncated:false,tree:(split("\u0000") | map(select(length>0) |
              capture("^(?<mode>[^ ]+) (?<type>[^ ]+) (?<sha>[^ ]+) +(?<size>[^\\t]+)\\t(?<path>.*)$") |
              if .type=="blob" then .size |= tonumber else del(.size) end))}' | emit ;;
    contents/*)
        [ "$method" = GET ] || exit 2
        path="$(decode_uri "${alias_route#contents/}")"
        case "$route" in
            *\?ref=*) ref="$(decode_uri "${route#*\?ref=}")" ;;
            *) ref="${content_ref:-$(default_ref)}" ;;
        esac
        printf '%s\t%s\t%s\n' "$repo" "$ref" "$path" >> "$GH_STUB_DIR/file-reads"
        git --git-dir="$fixture/repo.git" show --end-of-options "$ref:$path" ;;
    pulls/[0-9]*)
        # With pulls/N.next.json, the first pulls/N.keep reads see pulls/N.json and later reads the next one.
        if [ -f "$fixture/$route.next.json" ]; then
            served=0; [ ! -f "$fixture/$route.served" ] || served="$(cat "$fixture/$route.served")"
            served=$((served + 1)); printf '%s\n' "$served" > "$fixture/$route.served"
            if [ "$served" -gt "$(cat "$fixture/$route.keep")" ]; then emit < "$fixture/$route.next.json"; exit; fi
        fi
        emit < "$fixture/$route.json" ;;
    activity\?ref=*\&per_page=100)
        # Push activity of a head ref: each matching PR's pushes, or its head pushed before any review.
        $paginate && $slurp && [ "$hostname" = github.com ] || exit 2
        ref="${route#activity?ref=}"; ref="${ref%%&*}"
        jq -s --arg ref "$ref" --arg repo "$repo" '
            [.[] | select(.head.repo.full_name==$repo and ("refs/heads/" + .head.ref | @uri)==$ref) |
             ("refs/heads/" + .head.ref) as $name |
             (.pushes // [{after:.head.sha, timestamp:"2026-01-01T00:00:00Z"}])[] |
             {activity_type:"push", ref:$name, before:("0" * 40)} + .] |
             to_entries | map(.value + {id:(.key + 1)}) | reverse | [.]' "$fixture"/pulls/*.json | emit ;;
    issues/[0-9]*/comments\?per_page=100)
        # A PR's issue comments: comments/N.json (an array, written by fx_comment) or none.
        comments="${alias_route#issues/}"; comments="$fixture/comments/${comments%/comments}.json"
        if [ -f "$comments" ]; then emit < "$comments"; else printf '[]\n' | emit; fi ;;
    issues/comments/[0-9]*)
        # comments/edited/ID.json, when present, is the comment as edited after the list read.
        comment="${route#issues/comments/}"
        [[ "$comment" =~ ^[1-9][0-9]*$ ]] || exit 1
        if [ -f "$fixture/comments/edited/$comment.json" ]; then emit < "$fixture/comments/edited/$comment.json"; exit; fi
        jq -n --argjson id "$comment" '[inputs[] | select(.id == $id)] |
            if length == 1 then .[0] else error("gh stub: no comment \($id)") end' \
            "$fixture"/comments/*.json | emit ;;
    *) echo "gh stub: no fixture route $route" >&2; exit 1 ;;
esac
