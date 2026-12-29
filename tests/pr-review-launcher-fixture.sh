#!/usr/bin/env bash
# Shared disposable Git repository and synthetic transport for the real native gate.
# Instrumentation is confined to disposable source/tools; production has no override interface.
# shellcheck disable=SC2016,SC2034 # Generated scripts and state consumed by the suites.

it 'prepare the isolated PR launcher fixture'
STATUS=0
PROJ="$(make_inited_project)" || exit 1
track_tmp "$PROJ"
cd "$PROJ" || exit 1
cat > .prdkit/memory/config.md <<'EOF'

## Configuration
- review-host: github
- review-publishers: bot:1001
- review-owner: user:1003
- review-t0-paths: docs/
- review-integration-branches: origin/integration
EOF
printf '\n## Review registry\n| Identity | Role |\n|---|---|\n| code | reviewer |\n' >> .prdkit/memory/agents.md
git add -A && git commit -qm policy || exit 1
BASE="$(git rev-parse HEAD)" || exit 1
git branch -f main "$BASE" && git branch integration "$BASE" && git checkout -qb feat/carrier || exit 1
mkdir -p specs/changes docs || exit 1
printf '# Carrier\n**Tier**: T0\n## State\n' > specs/changes/001-carrier.md
printf 'guide\n' > docs/guide.md
git add -A && git commit -qm carrier || exit 1
HEAD_SHA="$(git rev-parse HEAD)" || exit 1
use_gh_stub || exit 1
FIX="$(mktemp -d)" || exit 1
track_tmp "$FIX"
mkdir "$FIX/bin" "$FIX/scratch" || exit 1
producer_helper="$PK_ROOT/scripts/review_producers.py"
if [ -f "$producer_helper" ]; then cp "$producer_helper" "$FIX/review_producers.py" || exit 1; fi
REAL_GIT="$(command -v git)"
REAL_RM="$(command -v rm)"
REAL_BASH=/bin/bash
EXPECTED_BASH="$("$REAL_BASH" --noprofile --norc -c 'printf "%s" "$BASH_VERSION"')"
ORIGINAL_PATH="$PATH"
# The fake gh embeds its own fixture custody, rather than exposing a production environment knob.
{
    printf '#!/bin/bash\nexport GH_STUB_DIR=%q\n' "$GH_STUB_DIR"
    printf 'exec %q "$@"\n' "$GH_STUB_DIR/bin/gh"
} > "$FIX/bin/gh"
# Only the HTTPS fetch is routed to an owned synthetic repository. All object reads, full-history
# selection, trusted extraction, review pagination and native evaluation are real.
{
    printf '#!/bin/bash\n'
    printf 'if [ -f %q ] && [ "${3:-}" = config ] && [ "${4:-}" = core.hooksPath ]; then exit 78; fi\n' \
        "$FIX/git-config-fail"
    printf 'for a in "$@"; do\n'
    printf '  if [ "$a" = fetch ]; then\n'
    printf '    [ ! -e %q ] || { sleep 60 & echo $! > %q; wait; }\n' "$FIX/hang" "$FIX/descendant"
    printf '    [ ! -e %q ] || exit 1\n' "$FIX/fetch-fail"
    printf '    args=(); for arg in "$@"; do\n'
    printf '      case "$arg" in https://github.com/owner/repo.git) arg=%q ;; esac\n' "$PROJ"
    printf '      args+=("$arg"); done\n'
    printf '    exec %q -c protocol.file.allow=always "${args[@]}"\n' "$REAL_GIT"
    printf '  fi\n'
    printf 'done\n'
    printf 'exec %q "$@"\n' "$REAL_GIT"
} > "$FIX/bin/git"
{
    printf '#!/bin/bash\n'
    printf 'if [ -f %q ] && [ "$#" = 3 ] && [ "$1" = -rf ] && [ "$2" = -- ]; then\n' "$FIX/cleanup-fail"
    printf '  case "$3" in %q/prdkit-pr.*) exit 1 ;; esac\nfi\n' "$FIX/scratch"
    printf 'exec %q "$@"\n' "$REAL_RM"
} > "$FIX/bin/rm"
chmod +x "$FIX/bin/"* || exit 1
ln -s "$(command -v python3)" "$FIX/bin/python3" || exit 1
instrument() {
    # Fixed source substitutions, never installed or committed as production options.
    sed -e "s|^PATH=.*|PATH=$FIX/bin:/usr/bin:/bin:/usr/sbin:/sbin:/usr/local/bin:/opt/homebrew/bin|" \
        -e "s|mktemp -d /tmp/prdkit-pr.XXXXXXXX|mktemp -d $FIX/scratch/prdkit-pr.XXXXXXXX|" \
        -e "/^set -euo pipefail/a\\
printf '%s\\\\n' \"\\\$BASH_VERSION\" > \"$FIX/interpreter\"
" \
        -e "/^set -euo pipefail/a\\
: > \"$FIX/guard-startup.diag\"
" \
        -e '/^probe_group() {/a\
    export phase operation role work
' \
        -e "/^ *capture_error=guard-startup\$/a\\
{ printf 'startup op=%s\\\\n' \"\\\${operation##*/}\"; cat \"\\\$root/guard.err\"; ls -l \"\\\$operation\"; } >> \"$FIX/guard-startup.diag\" 2>/dev/null || :
" \
        -e "s~capture_error=\"\\\${capture_error:-guard-startup}\"; fi~capture_error=\"\\\${capture_error:-guard-startup}\"; { printf 'missing-ready op=%s role=%s\\\\n' \"\\\${operation##*/}\" \"\\\$role\"; cat \"\\\$root/guard.err\"; ls -l \"\\\$operation\"; } >> \"$FIX/guard-startup.diag\" 2>/dev/null || :; fi~" \
        "$PK_ROOT/scripts/check-pr-review.sh" > "$FIX/launcher"
}
instrument || exit 1
bindings() { # head [branch] [target] [policy branch]
    local h="$1" b="${2:-feat/carrier}" t="${3:-main}" policy_branch="${4:-main}" p tip p_route t_route
    p="$(git rev-parse "$policy_branch")"; tip="$(git rev-parse "$t")"
    p_route="$(printf '%s' "$policy_branch" | jq -sRr @uri)"
    t_route="$(printf '%s' "$t" | jq -sRr @uri)"
    fx_pr 7 "$h" "$(jq -cn --arg branch "$b" --arg target "$t" --arg tip "$tip" '
        {head:{ref:$branch,repo:{id:42}},base:{ref:$target,sha:$tip,repo:{id:42,full_name:"owner/repo"}}}')"
    printf '[]\n' > "$GH_STUB_DIR/reviews/7.json"
    fx_review 7 'Independent review.' '{"state":"APPROVED"}'
    git update-ref refs/pull/7/head "$h"
    jq -n --slurpfile pr "$GH_STUB_DIR/pulls/7.json" \
        '{action:"synchronize",number:7,repository:{id:42,full_name:"owner/repo"},pull_request:$pr[0]}' > "$FIX/event"
    jq -n --arg policy "$policy_branch" '{id:42,full_name:"owner/repo",default_branch:$policy}' \
        > "$GH_STUB_DIR/routes/repos_owner_repo.json"
    jq -n --arg sha "$p" --arg ref "refs/heads/$policy_branch" '{ref:$ref,object:{type:"commit",sha:$sha}}' \
        > "$GH_STUB_DIR/routes/git_ref_heads_${p_route}.json"
    jq -n --arg sha "$tip" --arg ref "refs/heads/$t" '{ref:$ref,object:{type:"commit",sha:$sha}}' \
        > "$GH_STUB_DIR/routes/git_ref_heads_${t_route}.json"
}
report_guard_startup() {
    # Keep raw guard stderr and directory listings private. Print only the
    # fixture's markers and the guard's structured exit records, once each.
    [ -s "$FIX/guard-startup.diag" ] || return 0
    awk '
        /^startup op=op\.[[:alnum:]]+$/ ||
        /^missing-ready op=op\.[[:alnum:]]+ role=(work|out|err)$/ ||
        /^role=(work|out|err) step=[a-z-]+ (status=[0-9]+ )?op=op\.[[:alnum:]]+$/ {
            if (!seen[$0]++) print
        }
    ' "$FIX/guard-startup.diag"
}
invoke_launcher() {
    local policy_args=()
    if [ -n "${POLICY_REF-main}" ]; then policy_args=(--policy-ref "${POLICY_REF-main}"); fi
    if [ "${SCOPE_PILOT:-}" = on ]; then policy_args+=(--owner-scope); fi
    if env -i PATH="$ORIGINAL_PATH" GH_TOKEN=synthetic-read-token GITHUB_EVENT_NAME=pull_request \
        GITHUB_REPOSITORY=owner/repo GITHUB_REPOSITORY_ID=42 \
        "$@" \
        "$REAL_BASH" --noprofile --norc "$FIX/launcher" --repository owner/repo --event "$FIX/event" \
        ${policy_args[@]+"${policy_args[@]}"} \
        > "$FIX/stdout" 2>"$FIX/stderr"; then STATUS=0; else STATUS=$?; fi
    OUTPUT="$(cat "$FIX/stdout")"
    report_guard_startup
}
scratch_entries() {
    local entry
    for entry in "$FIX/scratch"/prdkit-pr.*; do
        if [ -e "$entry" ] || [ -L "$entry" ]; then printf '%s\n' "$entry"; fi
    done
}
new_scratch() {
    local before=$'\n'"$1"$'\n' entry
    while IFS= read -r entry; do
        case "$before" in *$'\n'"$entry"$'\n'*) ;; *) printf '%s\n' "$entry" ;; esac
    done < <(scratch_entries)
}
assert_scratch_clean() {
    local leaked entry
    leaked="$(new_scratch "$1")"
    if [ -z "$leaked" ]; then
        _ok 'owned scratch cleaned'
    else
        _no "$_CURRENT: owned scratch cleaned" "$leaked
$(jq -cs 'last | {launcher,error,native_exit}' "$FIX/stdout")
$(while IFS= read -r entry; do
    find "$entry" \( -name '*.ready' -o -name '*.status' -o -name '*.sealed' -o -name '*.grace' \) -print
done <<< "$leaked")"
    fi
}
launch() {
    local before
    before="$(scratch_entries)"
    invoke_launcher "$@"
    assert_eq "$EXPECTED_BASH" "$(cat "$FIX/interpreter")" 'actual nested supervisor interpreter'
    assert_eq 1 "$(printf '%s' "$OUTPUT" | jq -s length)" 'one structured stdout object'
    assert_scratch_clean "$before"
}
assert_terminated() {
    local state
    if [[ ! "$1" =~ ^[1-9][0-9]*$ ]]; then _no "$2" "missing or invalid fixture PID"; return; fi
    state="$(ps -o stat= -p "$1" 2>/dev/null || true)"
    state="${state//[[:space:]]/}"
    if [[ -z "$state" || "$state" =~ ^Z[+\<NsL]*$ ]]; then _ok "$2"; else _no "$2" "$state"; fi
}
await_fixture() { # launcher PID followed by one or more nonempty readiness markers
    local pid="$1" marker ready end=$((SECONDS+120))
    shift
    [ "$#" -gt 0 ] || return 1
    while [ "$SECONDS" -lt "$end" ]; do
        ready=true
        for marker in "$@"; do
            if [ ! -s "$marker" ]; then ready=false; break; fi
        done
        if $ready; then return 0; fi
        kill -0 "$pid" 2>/dev/null || return 1
        sleep 0.1
    done
    return 1
}
arm_fixture_deadline() { # capture basename, readiness file, bounded's deadline variable
    # Keep the normal deadline as a fallback if the fixture never starts. Once
    # ready, shorten only the selected clock and let the real check expire it.
    awk -v capture="$1" -v ready="$FIX/$2" -v clock="$3" '
        { print }
        /^    while \[ ! -f "\$operation\/work.status" \]/ {
            print "        if [ \"$out\" = \"$root/" capture "\" ] && [ -s \"" ready "\" ] && [ -z \"${fixture_armed:-}\" ]; then"
            print "            local fixture_armed=1; " clock "=$((SECONDS+2))"
            print "        fi"
        }
    ' "$FIX/launcher" > "$FIX/short"
    mv "$FIX/short" "$FIX/launcher"
}
