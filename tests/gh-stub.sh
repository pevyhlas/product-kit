#!/usr/bin/env bash
# Fixture-only GitHub host. Never delegates to a real gh or makes a network request.
# See use_gh_stub and fx_* in lib.sh. Routes may be replaced by files under routes/.
# Each repos/<owner>/<repo> directory has its own routes; owner/repo can use the legacy top level.
# Contents reads return raw bytes from repo.git and append repo, ref and path to file-reads.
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
fields=""; content_ref=""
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
                *) echo "gh stub: unknown field $key" >&2; exit 2 ;;
            esac ;;
        --*) echo "gh stub: unknown option $1" >&2; exit 2 ;;
        *) [ -z "$endpoint" ] || { echo 'gh stub: extra endpoint' >&2; exit 2; }; endpoint="${1#/}" ;;
    esac
    shift
done
emit() { if [ -n "$filter" ]; then jq -r "$filter"; else cat; fi; }
select_fixture() {
    if [[ "$repo" =~ ^[A-Za-z0-9-]+/[A-Za-z0-9_.-]+$ ]] && [[ "$repo" != */. && "$repo" != */.. ]]; then
        if [ -d "$GH_STUB_DIR/repos/$repo" ]; then
            fixture="$GH_STUB_DIR/repos/$repo"
            return
        fi
        [ "$repo" != owner/repo ] || return 0
    fi
    echo "gh stub: no fixture for repository $repo" >&2
    exit 1
}
default_ref() { git --git-dir="$fixture/repo.git" symbolic-ref HEAD; }
decode_uri() { # GitHub contents paths and ref query values may be URL-encoded.
    local text="${1//\\/\\\\}"
    printf '%b' "${text//%/\\x}"
}

fixture="$GH_STUB_DIR"
if [ "$command" = repo-view ]; then
    repo="${endpoint:-owner/repo}"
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

repo="$owner/$name"
route="$endpoint"
case "${endpoint%%\?*}" in
    repos/*/*)
        rest="${endpoint#repos/}"
        owner="${rest%%/*}"; rest="${rest#*/}"
        repo="$owner/${rest%%[/?]*}"
        route="${endpoint#"repos/$repo/"}"
        select_fixture ;;
    graphql) select_fixture ;;
esac
alias_route="${route%%\?*}"
operation=""
if [ "$endpoint" = graphql ]; then
    operation="$(printf '%s\n' "$query" | awk '
        !found && /^[[:space:]]*(query|mutation)[[:space:]]+[A-Za-z_]/ {
            sub(/^[[:space:]]*(query|mutation)[[:space:]]+/, "")
            sub(/[^A-Za-z_0-9].*/, ""); operation=$0; found=1
        }
        END { if (found) print operation }')"
    [ -n "$operation" ] || { echo 'gh stub: a named GraphQL operation is required' >&2; exit 2; }
    route="graphql:$operation"
fi
case "${GH_STUB_FAIL:-}" in
    "$route"|"$endpoint"|"$alias_route"|"$route:$after") echo "gh stub: injected failure: $route" >&2; exit 1 ;;
esac
override="$fixture/routes/$(printf '%s' "$route" | tr '/?&=:' '_____').json"
if [ "$operation" = PrdkitReviews ] && [ -f "$fixture/routes/graphql_PrdkitReviews-$number.json" ]; then
    override="$fixture/routes/graphql_PrdkitReviews-$number.json"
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
    rules/branches/*\&page=*) ;;
    rules/branches/*)
        $paginate && $slurp || exit 2 ;;
esac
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
            if [ -n "$suite" ]; then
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
        jq -cn --arg repo "$repo" --arg branch "${ref#refs/heads/}" \
            '{full_name:$repo,default_branch:$branch}' | emit ;;
    contents/*)
        [ "$method" = GET ] || exit 2
        path="$(decode_uri "${alias_route#contents/}")"
        case "$route" in
            *\?ref=*) ref="$(decode_uri "${route#*\?ref=}")" ;;
            *) ref="${content_ref:-$(default_ref)}" ;;
        esac
        printf '%s\t%s\t%s\n' "$repo" "$ref" "$path" >> "$GH_STUB_DIR/file-reads"
        git --git-dir="$fixture/repo.git" show --end-of-options "$ref:$path" ;;
    pulls/[0-9]*) emit < "$fixture/$route.json" ;;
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
    *) echo "gh stub: no fixture route $route" >&2; exit 1 ;;
esac
