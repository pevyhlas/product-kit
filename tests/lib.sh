#!/usr/bin/env bash
# Tiny dependency-free test harness for Product-Kit.
# Source this from a test_*.sh file. It provides assertions, counters, and
# helpers to build a throwaway initialized project. No bats/npm required.

# Resolve the Product-Kit repo root (parent of the tests/ dir).
TESTS_DIR="$(CDPATH="" cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PK_ROOT="$(CDPATH="" cd "$TESTS_DIR/.." && pwd)"

# Fail before any fixture Git command if temporary storage is unavailable. Several suites
# intentionally aggregate assertions without errexit; an empty fixture path would run Git
# in the caller's real checkout. Probe allocation, not just directory existence/permissions.
if ! _TMP_PROBE="$(mktemp -d)" || [ -z "$_TMP_PROBE" ] || [ ! -d "$_TMP_PROBE" ]; then
    echo 'Cannot allocate test fixture storage; check TMPDIR. No tests were started.' >&2
    exit 1
fi
# Allocation can also fail later (a full or cleaned TMPDIR), leaving a fixture path empty, and
# `git -C ""` or a helper's repo-root fallback then acts on the current directory. Run every suite
# from this empty scratch directory and stop Git discovery at its parent, so such a fall-through
# meets "not a git repository" instead of the caller's checkout.
GIT_CEILING_DIRECTORIES="$(dirname "$_TMP_PROBE")"; export GIT_CEILING_DIRECTORIES
export GIT_CONFIG_NOSYSTEM=1 GIT_CONFIG_GLOBAL=/dev/null
unset GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES \
    GIT_COMMON_DIR GIT_NAMESPACE GIT_IMPLICIT_WORK_TREE GIT_GRAFT_FILE GIT_REPLACE_REF_BASE \
    GIT_NO_REPLACE_OBJECTS GIT_SHALLOW_FILE GIT_PREFIX GIT_CONFIG GIT_CONFIG_COUNT GIT_CONFIG_PARAMETERS \
    GIT_QUARANTINE_PATH GIT_TEMPLATE_DIR
cd "$_TMP_PROBE" || exit 1
_SCRATCH_CWD="$_TMP_PROBE"
unset _TMP_PROBE

VERBOSE="${VERBOSE:-false}"
[ "${1:-}" = "-v" ] && VERBOSE=true

_PASS=0
_FAIL=0
_CURRENT="(none)"

# Colors only when stdout is a terminal.
if [ -t 1 ]; then _G=$'\033[32m'; _R=$'\033[31m'; _Y=$'\033[33m'; _0=$'\033[0m'; else _G=; _R=; _Y=; _0=; fi

# Name the current assertion group. With PRDKIT_TEST_PROFILE set, each group's wall seconds go to
# stderr when the next group starts (or the suite finishes), to find where a slow suite spends time.
_GROUP_AT=$SECONDS
_group_profile() {
    [ -z "${PRDKIT_TEST_PROFILE:-}" ] || printf 'profile %4ss  %s\n' "$((SECONDS - _GROUP_AT))" "$_CURRENT" >&2
    _GROUP_AT=$SECONDS
}
it() { _group_profile; _CURRENT="$1"; }

_ok()  { _PASS=$((_PASS+1)); $VERBOSE && echo "  ${_G}ok${_0}   $1"; return 0; }
_no()  { _FAIL=$((_FAIL+1)); echo "  ${_R}FAIL${_0} $1"; [ -n "${2:-}" ] && echo "       $2"; return 1; }

assert_eq() { # expected actual [msg]
    if [ "$1" = "$2" ]; then _ok "${3:-$_CURRENT}"; else
        _no "${3:-$_CURRENT}" "expected: [$1]  actual: [$2]"; fi
}
assert_contains() { # haystack needle [msg]
    case "$1" in *"$2"*) _ok "${3:-$_CURRENT}";; *) _no "${3:-$_CURRENT}" "[$1] does not contain [$2]";; esac
}
assert_not_contains() { # haystack needle [msg]
    case "$1" in *"$2"*) _no "${3:-$_CURRENT}" "[$1] unexpectedly contains [$2]";; *) _ok "${3:-$_CURRENT}";; esac
}
assert_file() { # path [msg]
    if [ -f "$1" ]; then _ok "${2:-file exists: $1}"; else _no "${2:-file exists: $1}" "missing: $1"; fi
}
assert_symlink() { # path [msg]
    if [ -L "$1" ]; then _ok "${2:-symlink: $1}"; else _no "${2:-symlink: $1}" "not a symlink: $1"; fi
}
# Run a command, capture combined output into $OUTPUT and status into $STATUS.
# shellcheck disable=SC2034 # OUTPUT and STATUS are consumed by the test files that source this lib
run() {
    if OUTPUT="$("$@" 2>&1)"; then STATUS=0; else STATUS=$?; fi
    return 0
}

# Build a fresh git project with an initial commit. Echoes the project dir.
make_project() {
    local d; d="$(mktemp -d)" || return 1
    [ -n "$d" ] && [ -d "$d" ] || return 1
    git -C "$d" init -q
    git -C "$d" config user.email t@example.com
    git -C "$d" config user.name test
    # Product-Kit must be reachable as if it were the .product-kit submodule.
    mkdir -p "$d/.product-kit"
    cp -r "$PK_ROOT/commands" "$PK_ROOT/workflows" "$PK_ROOT/scripts" "$PK_ROOT/templates" "$d/.product-kit/"
    [ -f "$PK_ROOT/VERSION" ] && cp "$PK_ROOT/VERSION" "$d/.product-kit/"
    : > "$d/.gitkeep"
    git -C "$d" add -A >/dev/null 2>&1
    git -C "$d" commit -q -m "init" >/dev/null 2>&1
    echo "$d"
}

# Build a project AND run init.sh into it. Echoes the project dir.
make_inited_project() {
    local d; d="$(make_project)" || return 1
    ( cd "$d" && bash .product-kit/scripts/init.sh "$@" ) >/dev/null 2>&1
    echo "$d"
}

# Copy a self-contained fixture into the suite's scratch dir, which the EXIT trap cleans.
# Preserve .git, dotfiles and file modes; copy symlinks as links.
copy_fixture() {
    local copy
    [ -n "${1:-}" ] && [ -d "$1" ] || return 1
    copy="$(mktemp -d "$_SCRATCH_CWD/fixture.XXXXXXXX")" || return 1
    [ -d "$copy" ] || return 1
    cp -pPR "$1/." "$copy/" || return 1
    printf '%s\n' "$copy"
}

# For fixtures testing a clean, adopted project rather than a fresh install.
fill_seeded_policy() { # project root
    printf '# Demo constitution\n\n- **Name**: Demo\n- **Intent owner**: owner\n- **Rigor**: light\n' \
        > "$1/.prdkit/memory/constitution.md" &&
        printf '# Capabilities\n\n| Intent owner | Owner | Product direction |\n' > "$1/.prdkit/memory/agents.md"
}

# An upgrade reads a committed installation.
# Only for disposable fixtures: stage the prepared state and point origin/HEAD at it.
snapshot_upgrade_fixture() {
    local project="${1:-}"
    [ -n "$project" ] && [ -d "$project/.git" ] || return 1
    git -C "$project" add -A &&
        git -C "$project" commit -q --allow-empty -m 'prepare upgrade fixture' &&
        git -C "$project" update-ref refs/remotes/origin/main HEAD &&
        git -C "$project" symbolic-ref refs/remotes/origin/HEAD refs/remotes/origin/main
}

# Commit stdin as <path> on top of a trusted remote-tracking ref and move the ref there, as a
# policy change landing on the integration branch would, without touching the checkout or branch.
trusted_edit() { # ref path < content
    local idx blob tree commit
    idx="$(mktemp)" || return 1; rm -f "$idx"
    GIT_INDEX_FILE="$idx" git read-tree "$1" &&
        blob="$(git hash-object -w --stdin)" &&
        GIT_INDEX_FILE="$idx" git update-index --add --cacheinfo "100644,$blob,$2" &&
        tree="$(GIT_INDEX_FILE="$idx" git write-tree)" &&
        commit="$(git commit-tree "$tree" -p "$1" -m "trusted policy: $2")" &&
        git update-ref "$1" "$commit"
    local status=$?; rm -f "$idx"; return "$status"
}

# Per-test host fixtures. The executable is always this repository's stub, never a real gh.
use_gh_stub() { # [fixture directory]
    GH_STUB_DIR="${1:-$(mktemp -d)}"; export GH_STUB_DIR
    [ -n "$GH_STUB_DIR" ] || return 1
    mkdir -p "$GH_STUB_DIR/bin" "$GH_STUB_DIR/pulls" "$GH_STUB_DIR/reviews" \
        "$GH_STUB_DIR/routes"
    cp "$TESTS_DIR/gh-stub.sh" "$GH_STUB_DIR/bin/gh"
    chmod +x "$GH_STUB_DIR/bin/gh"
    : > "$GH_STUB_DIR/requests"
    printf '%s\n' '{"__typename":"Bot","login":"publisher[bot]","databaseId":1001}' > "$GH_STUB_DIR/publisher.json"
    export PATH="$GH_STUB_DIR/bin:$PATH"
    track_tmp "$GH_STUB_DIR"
}

# The first repository is the root; the rest are linked test repositories.
# Each uses the same record ID, a bare origin under repos/ and a checkout under clones/.
# The default fixture record; its one %s is the record's step.
FX_RECORD_FORMAT='# Change: Example\n\n**Opened**: 2026-01-01 · **Tier**: T1 · **Parent**: none\n\n## State\n\n**Step**: %s\n'

fx_record_state() { # work-tree state [record [printf format]]: commit one record state on the current branch
    local tree="$1" state="$2" record="${3:-specs/changes/001-example.md}" format="${4:-$FX_RECORD_FORMAT}"
    local step branch="" id history
    id="${record##*/}"; id="${id%.md}"; history=".prdkit/history/log/$id.md"
    case "$state" in
        open) step=building ;;
        specified) step=specified ;;
        closed) step=review ;;
        branch-only) step=specified; branch="$(git -C "$tree" symbolic-ref --short HEAD)" || return 1 ;;
        missing) return 0 ;;
        *) echo "Invalid fixture record state: $state" >&2; return 1 ;;
    esac
    # A branch-only record is committed on topic/spec and never reaches the current branch.
    if [ -n "$branch" ]; then git -C "$tree" checkout -qb topic/spec || return 1; fi
    # shellcheck disable=SC2059 # The caller supplies the record format.
    mkdir -p "$tree/${record%/*}" &&
        printf "$format" "$step" > "$tree/$record" &&
        git -C "$tree" add -- "$record" &&
        git -C "$tree" commit -qm 'prepare record' || return 1
    if [ "$state" = closed ]; then
        mkdir -p "$tree/${history%/*}" &&
            printf -- '- 2026-01-02 %s: Example\n' "$id" > "$tree/$history" &&
            git -C "$tree" rm -q -- "$record" &&
            git -C "$tree" add -- "$history" &&
            git -C "$tree" commit -qm 'close record' || return 1
    fi
    if [ -n "$branch" ]; then git -C "$tree" checkout -q "$branch" || return 1; fi
}

fx_repo_set() { # [--topology] owner/root=state [owner/linked=state ...]; call use_gh_stub first
    local entry repo state seed fixture checkout topology=false root="" selector id=40 part default=main allocation
    if [ "${1:-}" = --topology ]; then topology=true; shift; fi
    [ "$#" -gt 0 ] && [ -n "${GH_STUB_DIR:-}" ] || return 1
    for entry in "$@"; do
        repo="${entry%%=*}"; state="${entry#*=}"
        if ! [[ "$repo" =~ ^[A-Za-z0-9-]+/[A-Za-z0-9_.-]+$ ]] || [[ "$repo" = */. || "$repo" = */.. ]]; then
            echo "Invalid fixture repository: $repo" >&2
            return 1
        fi
        case "$state" in
            open|specified|closed|branch-only|missing) ;;
            *) echo "Invalid fixture record state: $state" >&2; return 1 ;;
        esac
        fixture="$GH_STUB_DIR/repos/$repo"
        checkout="$GH_STUB_DIR/clones/$repo"
        id=$((id + 1))
        if $topology; then
            if [ -z "$root" ]; then root="$repo"; selector=self; default=product/canon
            else selector="$root"; default=main; fi
        fi
        seed="$(make_inited_project --host github)" || return 1
        track_tmp "$seed"
        [ -f "$seed/.prdkit/.manifest" ] || return 1
        if $topology; then
            # Seed the policy independently of flag parsing so the gate assertions can
            # run against a baseline installer as well.
            printf 'spec-root: %s\n' "$selector" >> "$seed/.prdkit/.manifest" || return 1
            mkdir -p "$seed/specs/parts" || return 1
            part="P$((id - 40))"
            printf '# %s Part\n\n## Behaviors\n\n- **%s.B-01 Example**\n' "$part" "$part" \
                > "$seed/specs/parts/part-$((id - 40)).md" &&
            fill_seeded_policy "$seed" &&
            printf '## Configuration\n\n- review-host: github\n- review-publishers: bot:1001\n- review-owner: user:1003\n- review-path-policy: {"paths":[{"glob":"**","min_tier":"T1"}]}\n' \
                > "$seed/.prdkit/memory/config.md" || return 1
            printf '%s\n' '{"version":2,"checks":{"Review fixture":"app:321"},"paths":{"implementation.txt":["Review fixture"]}}' \
                > "$seed/.prdkit/memory/review-checks.json" || return 1
            if [ "$selector" = self ]; then
                printf '# Product\n\n- **N-01 Product non-goal** No substitute root.\n' > "$seed/specs/product.md"
                {
                    printf '# Architecture\n\n## Parts\n\n| Part | Spec | Why it exists | Repository |\n'
                    printf '|---|---|---|---|\n'
                    part=0
                    for allocation in "$@"; do
                        part=$((part + 1))
                        # shellcheck disable=SC2016 # Literal Markdown code span.
                        printf '| P%s Part | `specs/parts/part-%s.md` | J-01 | %s |\n' "$part" "$part" "${allocation%%=*}"
                    done
                } > "$seed/specs/architecture.md" || return 1
            fi
        fi
        git -C "$seed" branch -M "$default" &&
            git -C "$seed" add -A &&
            git -C "$seed" commit -qm installed &&
            fx_record_state "$seed" "$state" || return 1
        mkdir -p "$fixture" "${checkout%/*}" &&
            { ! $topology || printf '%s\n' "$id" > "$fixture/id"; } &&
            git clone -q --bare "$seed" "$fixture/repo.git" &&
            git clone -q "$fixture/repo.git" "$checkout" &&
            git -C "$checkout" config user.email t@example.com &&
            git -C "$checkout" config user.name test &&
            git -C "$checkout" config local.fixture-origin "$fixture/repo.git" &&
            git -C "$checkout" config local.github-origin "https://github.com/$repo.git" || return 1
    done
}

fx_origin() { # checkout github|fixture: origin is the host URL (live diagnostics) or the local bare repository
    local url
    url="$(git -C "$1" config "local.$2-origin")" && git -C "$1" config remote.origin.url "$url"
}

fx_pr() { # number head [JSON overrides, including head/base/author]
    local overrides="${3:-}"
    [ -n "$overrides" ] || overrides='{}'
    jq -n --argjson number "$1" --arg head "$2" --argjson overrides "$overrides" '
        {number:$number,html_url:("https://github.com/owner/repo/pull/"+($number|tostring)),
         state:"open",merged_at:null,created_at:"2026-01-01T00:00:00Z",
         author:{__typename:"User",login:"maker",databaseId:1002},user:{id:1002,login:"maker",type:"User"},
         head:{sha:$head,ref:"feature",label:"owner:feature",repo:{full_name:"owner/repo",owner:{login:"owner"}}},
         base:{ref:"main"}} * $overrides' > "$GH_STUB_DIR/pulls/$1.json"
    [ -f "$GH_STUB_DIR/reviews/$1.json" ] || printf '%s\n' '[]' > "$GH_STUB_DIR/reviews/$1.json"
}

fx_queue_snapshot() { # repo branch before|after ordered PR numbers
    local repo="$1" branch="$2" snapshot="$3" fixture encoded id pr offset cursor
    local files=(/dev/null)
    shift 3
    fixture="$GH_STUB_DIR/repos/$repo"
    id="$(cat "$fixture/id")" || return 1
    mkdir -p "$fixture/routes" || return 1
    encoded="$(jq -nr --arg branch "$branch" '$branch | @uri')" || return 1
    for pr in "$@"; do files+=("$fixture/pulls/$pr.json"); done
    for offset in 0 50; do
        if [ "$offset" -ne 0 ] && [ "$#" -le "$offset" ]; then break; fi
        cursor=first
        if [ "$offset" -ne 0 ]; then cursor="cursor-$offset"; fi
        jq -s --arg repo "$repo" --arg id "repo-$id" --arg queue "queue-$id-$branch" \
            --argjson offset "$offset" '
            {id:$id,nameWithOwner:$repo} as $repository |
            length as $total |
            to_entries[$offset:$offset+50] |
            map(.key as $position | .value as $pr | ("entry-"+($pr.number|tostring)) as $entry |
                {cursor:("cursor-"+(($position+1)|tostring)),node:{id:$entry,position:($position+1),
                 enqueuedAt:"2026-01-03T00:00:00Z",state:($pr.queue_state // "AWAITING_CHECKS"),
                 mergeQueue:{id:$queue},pullRequest:{id:$pr.node_id,number:$pr.number,headRefOid:$pr.head.sha,
                     isInMergeQueue:true,mergeQueueEntry:{id:$entry}}}}) |
            {data:{repository:($repository + {mergeQueue:{id:$queue,repository:$repository,
                entries:{totalCount:$total,edges:.,pageInfo:{startCursor:.[0].cursor,endCursor:.[-1].cursor,
                          hasNextPage:($total>$offset+50),hasPreviousPage:($offset>0)}}}})}}
        ' "${files[@]}" > "$fixture/routes/queue-$encoded-$snapshot-$cursor.json" || return 1
    done
}

fx_review() { # PR body [GraphQL review JSON overrides]
    local overrides="${3:-}" next next_id
    [ -n "$overrides" ] || overrides='{}'
    next="$GH_STUB_DIR/reviews/$1.next"
    next_id="$(jq -s '[.[][] | .fullDatabaseId | tonumber] | (max // 1000) + 1' "$GH_STUB_DIR"/reviews/*.json)" || return 1
    jq --arg body "$2" --argjson number "$1" --argjson overrides "$overrides" \
        --argjson id "$next_id" \
        --slurpfile pr "$GH_STUB_DIR/pulls/$1.json" --slurpfile author "$GH_STUB_DIR/publisher.json" '
        . + [({fullDatabaseId:($id|tostring),url:("https://github.com/owner/repo/pull/"+($number|tostring)+"#pullrequestreview-"+($id|tostring)),
               body:$body,state:"COMMENTED",submittedAt:"2026-01-02T00:00:00Z",lastEditedAt:null,editor:null,
               author:$author[0],commit:{oid:$pr[0].head.sha}} * $overrides)]' "$GH_STUB_DIR/reviews/$1.json" > "$next" &&
        mv "$next" "$GH_STUB_DIR/reviews/$1.json"
}

fx_comment() { # PR author-id body [REST issue comment JSON overrides]; appends to comments/PR.json
    local file="$GH_STUB_DIR/comments/$1.json" overrides="${4:-}" repo=owner/repo next_id
    [ -n "$overrides" ] || overrides='{}'
    case "$GH_STUB_DIR" in */repos/*/*) repo="${GH_STUB_DIR#*/repos/}" ;; esac
    mkdir -p "$GH_STUB_DIR/comments" || return 1
    [ -f "$file" ] || printf '[]\n' > "$file"
    next_id="$(jq -n '[inputs[].id] | (max // 5000) + 1' "$GH_STUB_DIR"/comments/*.json)" || return 1
    jq --argjson id "$next_id" --argjson number "$1" --argjson author "$2" --arg body "$3" \
        --arg repo "$repo" --argjson overrides "$overrides" '
        . + [({id:$id,body:$body,
               issue_url:("https://api.github.com/repos/"+$repo+"/issues/"+($number|tostring)),
               user:{id:$author,login:("user-"+($author|tostring)),type:"User"},
               created_at:"2026-01-03T00:00:00Z",updated_at:"2026-01-03T00:00:00Z",
               performed_via_github_app:null} * $overrides)]' "$file" > "$file.next" &&
        mv "$file.next" "$file"
}

fx_owner_review() { # PR APPROVED|CHANGES_REQUESTED|DISMISSED commit [overrides]
    local overrides="${4:-}"
    [ -n "$overrides" ] || overrides='{}'
    overrides="$(jq -n --arg state "$2" --arg commit "$3" --argjson overrides "$overrides" '
        {state:$state,commit:{oid:$commit},author:{__typename:"User",login:"owner",databaseId:1003}} * $overrides')" || return 1
    fx_review "$1" 'Owner review.' "$overrides"
}

fx_check_run() { # head suite app database-id name status conclusion (or '' when pending)
    local file="$GH_STUB_DIR/check-suites/$1.json"
    mkdir -p "$GH_STUB_DIR/check-suites" || return 1
    [ -f "$file" ] || printf '{}\n' > "$file"
    jq --arg suite "$2" --argjson app "$3" --argjson id "$4" --arg name "$5" \
        --arg status "$6" --arg conclusion "$7" '
        .[$suite].app = {databaseId:$app} |
        .[$suite].runs += [{id:("run-"+($id|tostring)),databaseId:$id,$name,$status,
                           conclusion:($conclusion | select(length>0) // null)}]' "$file" > "$file.next" &&
        mv "$file.next" "$file"
}

# Register cleanup of temp dirs created during the run.
_TMPDIRS=()
track_tmp() { _TMPDIRS+=("$1"); }
_TMPDIRS+=("$_SCRATCH_CWD")
_cleanup() {
    local dir
    for dir in "${_TMPDIRS[@]:-}"; do
        if [ -n "$dir" ]; then rm -rf "$dir"; fi
    done
    return 0
}
trap _cleanup EXIT

finish() {
    _group_profile
    echo
    if [ "$_FAIL" -eq 0 ]; then
        echo "${_G}PASS${_0}: $_PASS assertion(s)"
        exit 0
    else
        echo "${_R}FAIL${_0}: $_FAIL failed, $_PASS passed"
        exit 1
    fi
}
