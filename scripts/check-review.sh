#!/usr/bin/env bash
# Only an online, complete review collection can pass. Policy is read from origin/HEAD.
#
# Invariants:
# Use committed policy from the trusted default branch, even for other PR targets.
# Exit 0 requires host authority; a would-pass offline preview exits 3.
# Require the exact PR head, its effective tier's approvals and no eligible open objection.
# Independent publisher and lens approvals can carry from the parent of a validated close commit,
# or with an unchanged PR diff under trusted diff-carry policy.
# Only trusted policy (per-PR or that owner's opt-in) lets a T3 owner approval carry from an ancestor. Net
# changes on the policy surface must match the head's single merge base with the trusted target.
# With lenses, only a mapped independent publisher covers an area; T3 requires design.
# Trusted path-check bindings require the named App on the exact head and reject ambiguous required names.
# PR-authored record text does not grant approval.
#
# Threat model:
# Include candidate-controlled content and review text, unavailable or partial host reads,
# and revisions moving between runs. Trust the executing code and local Git context;
# this script does not authenticate its own invocation or exclude a hostile checkout writer.
set -euo pipefail
SCRIPT_DIR="$(CDPATH="" cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/common.sh"
source "$SCRIPT_DIR/spec-lib.sh"
source "$SCRIPT_DIR/review-policy-lib.sh"
source "$SCRIPT_DIR/github-reviews-lib.sh"
json=false; diagnostics=false; head_ref=HEAD; base_ref=""; repo=.; id=""
pr_url=""; online=false
usage='Usage: check-review.sh [--json [--diagnostics]] [--head <rev>] [--base <rev>] [--repo <dir>] [--pr <url>] [<change-id>]'
while [ "$#" -gt 0 ]; do
    case "$1" in
        --json) json=true ;;
        --diagnostics) diagnostics=true ;;
        --pr) shift; [ "$#" -gt 0 ] || { echo "$usage" >&2; exit 2; }; pr_url="$1"; online=true ;;
        --head) shift; [ "$#" -gt 0 ] || { echo "$usage" >&2; exit 2; }; head_ref="$1" ;;
        --base) shift; [ "$#" -gt 0 ] || { echo "$usage" >&2; exit 2; }; base_ref="$1" ;;
        --repo) shift; [ "$#" -gt 0 ] || { echo "$usage" >&2; exit 2; }; repo="$1" ;;
        --help|-h) echo "$usage"; exit 0 ;;
        -*) echo "Unknown option: $1" >&2; exit 2 ;;
        *) [ -z "$id" ] || { echo "$usage" >&2; exit 2; }; id="$1" ;;
    esac
    shift
done
root="$(git -C "$repo" rev-parse --show-toplevel 2>/dev/null)" || { echo "Not inside a Git checkout: $repo" >&2; exit 2; }
[ -n "$id" ] || id="$(git -C "$root" symbolic-ref --quiet --short HEAD 2>/dev/null || true)"
is_change_id "$id" || { echo "Expected a change id such as 004-export-csv (got: ${id:-none}); pass it explicitly" >&2; exit 2; }
head="$(git -C "$root" rev-parse --verify --quiet "$head_ref^{commit}")" || { echo "Not a commit here: $head_ref" >&2; exit 2; }
# Policy comes from the trusted default branch, never from the change or the caller. The policy
# snapshot is origin/HEAD's current tip: Rigor, eligible GitHub accounts and the T0 paths are read
# there, whatever --base says, so neither a branch nor the choice of base changes the rules, and a
# revoked privilege is not kept by an old merge base. --base only says where the change starts: it
# must be origin/HEAD's target or one of the review-integration-branches its committed config
# lists; any other --base is refused.
if [ -n "$base_ref" ]; then
    git -C "$root" rev-parse --verify --quiet "$base_ref^{commit}" >/dev/null || { echo "Not a commit here: $base_ref" >&2; exit 2; }
elif git -C "$root" rev-parse --verify --quiet "origin/HEAD^{commit}" >/dev/null; then
    base_ref=origin/HEAD
fi
approved_refs="$(spec_trusted_refs "$root")"
import_base=""
base_trusted=false
base_canonical=""
[ -z "$base_ref" ] || base_canonical="$(git -C "$root" rev-parse --symbolic-full-name "$base_ref" 2>/dev/null || true)"
if [ -n "$base_canonical" ] && printf '%s\n' "$approved_refs" | grep -qxF -- "$base_canonical"; then
    import_base="$(git -C "$root" rev-parse "$base_ref^{commit}")"; base_trusted=true
fi
if [ "${PRDKIT_CLOSE_CHECK_HISTORY:-}" = 1 ] && $base_trusted; then
    spec_require_history_tips "$root" "$import_base" || exit 1
fi
trusted_default="$(printf '%s\n' "$approved_refs" | sed -n 1p)"
policy_at=""
[ -z "$trusted_default" ] || policy_at="$(git -C "$root" rev-parse --verify --quiet "$trusted_default^{commit}" || true)"
$base_trusted || import_base=""

problems=(); tier=""; record_at=""; record_only=false; start=""
authority=none; pr_head=""; approvals='[]'; blocking='[]'; head_is_pr_head=false
lenses=""; areas='[]'; reviews_fetched=false
owner_approval=exact-head; owner_evidence=""; carried_owner=null; rejected_owner_commits='[]'; repointed='[]'
publisher_approval=""; reviews_carried='[]'; close_parent=""
owner_policy_change=""; owner_policy_problem=""; owner_policy_base=""
owner_opt_in='{}'; owner_opt_in_unavailable=false
work="$(mktemp -d)"; trap 'rm -rf "$work"' EXIT
if [ -z "$policy_at" ]; then
    problems+=("No trusted integration base: origin/HEAD does not resolve here, so there is no policy to check against; establish it (git remote set-head origin --auto) with its history fetched")
elif [ -z "$base_ref" ]; then
    problems+=("No base to find the change's start; pass --base <a trusted integration branch>")
elif ! $base_trusted; then
    problems+=("--base $base_ref is not a trusted integration branch (origin/HEAD's target, or one named by review-integration-branches in its committed config); pass the branch this change merges into")
fi
# Rigor: exactly one Rigor line, an empty one included, whose value is light or full followed by
# nothing or a space; anything else (none, two, light/full, light1) is unknown, which fails.
rigor=unknown
if [ -n "$policy_at" ]; then
    rigor="$(read_rigor "$policy_at")"
    [ "$rigor" != unknown ] ||
        problems+=("The trusted base's constitution must name exactly one Rigor, light or full (- **Rigor**: light); fix .prdkit/memory/constitution.md on the integration branch")
fi
if $online; then authority=unavailable; fi
if github_review_policy "$root" "$policy_at"; then
    lenses="$REVIEW_LENSES"
    owner_approval="$REVIEW_OWNER_APPROVAL"
    publisher_approval="$REVIEW_PUBLISHER_APPROVAL"
    if $online; then
        if github_review_fetch "$pr_url" "$work" "$head" "${base_canonical#refs/remotes/origin/}" &&
            github_review_publisher_diffs "$root" "$work" "$head" "$import_base"; then
            reviews_fetched=true
        else problems+=("$RC_ERROR"); fi
    fi
else problems+=("$RC_ERROR")
fi
record_history_available=false
if $base_trusted; then
    history_status=0
    record_problem="$(review_record_history "$root" "$id" "$import_base" "$head" "$work")" || history_status=$?
    case "$history_status" in
        0) record_history_available=true ;;
        2) record_history_available=true; problems+=("$record_problem") ;;
        *) problems+=("Cannot validate the change record format: fetch the complete local history, trees and record blobs") ;;
    esac
fi
tier_expected() { # malformed parse result -> diagnostic hint
    printf '%s' 'expected **Tier**: T0–T3 (for example **Tier**: T1 — reason)'
    if [[ "$1" == '? '* ]]; then
        printf '; the reason names a different tier (%s)' "${1:2}"
    fi
}
highest_tier() { grep -x 'T[0-3]' | sort | tail -n 1; } # tiers on stdin -> the highest
tier_floor_of() { # rev -> the highest tier the record names there, if any
    { git -C "$root" show "$1:$path" 2>/dev/null || true; } | record_tiers --floor | highest_tier || true
}
raise_floor() { # tier where
    if [ -n "$1" ] && { [ -z "$floor" ] || [[ "$1" > "$floor" ]]; }; then floor="$1"; floor_at="$2"; fi
}
trusted_floor() { # rev where file: absence is fine; a record there must name exactly one tier
    local entry named shown blob
    if ! entry="$(GIT_NO_REPLACE_OBJECTS=1 GIT_NO_LAZY_FETCH=1 git --literal-pathspecs -C "$root" \
        -c core.quotePath=true ls-tree --full-tree "$1" -- "$3" 2>/dev/null)"; then
        problems+=("Cannot read $(LC_ALL=C printf '%q' "$3") at $2: fetch the complete local history, trees and record blobs")
        return 0
    fi
    [ -n "$entry" ] || return 0
    shown="${entry#*$'\t'}"
    case "$entry" in
        '100644 blob '*|'100755 blob '*)
            blob="${entry%%$'\t'*}"; blob="${blob##* }"
            if ! GIT_NO_REPLACE_OBJECTS=1 GIT_NO_LAZY_FETCH=1 git -C "$root" cat-file blob "$blob" > "$work/floor-record" 2>/dev/null; then
                problems+=("Cannot read $shown at $2: fetch the complete local history, trees and record blobs")
                return 0
            fi
            if verify_lf_file "$work/floor-record" && named="$(record_tiers < "$work/floor-record")"; then
                case "$named" in
                    T[0-3]) raise_floor "$named" "$2 ($shown)"; return 0 ;;
                    \?*) problems+=("The record at $2 has a malformed **Tier** value ($shown): $(tier_expected "$named"); fix it there first")
                        return 0 ;;
                esac
            fi ;;
    esac
    problems+=("The record at $2 names no readable tier ($shown), so the trusted minimum is unknown; fix it there first")
}
trusted_floors() { # file
    [ -z "$policy_at" ] || trusted_floor "$policy_at" "the trusted base (${trusted_default#refs/remotes/})" "$1"
    if [ -n "$import_base" ] && [ "$import_base" != "$policy_at" ]; then
        trusted_floor "$import_base" "the base ($base_ref)" "$1"
    fi
    if [ -n "$start" ] && [ "$start" != "$policy_at" ] && [ "$start" != "$import_base" ]; then
        trusted_floor "$start" "the change's start ${start:0:12}" "$1"
    fi
}
touched_record_floors() {
    local file
    if ! review_touched_paths "$root" "$start" "$head" "$work" > "$work/tier-paths" ||
        ! verify_lf_file "$work/tier-paths" allow-empty; then
        problems+=("Cannot determine which records changed: fetch the complete local history and trees")
        return 0
    fi
    while IFS= read -r file; do
        file="${file//%0D/$'\r'}"
        file="${file//%0A/$'\n'}"
        file="${file//%25/%}"
        [ "$file" = "$path" ] || trusted_floors "$file"
    done < "$work/tier-paths"
}
# T0 is docs only: every changed path outside the record and closing metadata must be a regular,
# non-executable file under a path the trusted config lists in review-t0-paths (literal paths;
# a trailing / names a directory), and never the kit's policy, another change record or the L0/L1
# spec. Prints the paths that do not qualify; fails when the diff cannot be read.
t0_paths() { # rev -> configured entries, one per line
    { git -C "$root" show "$1:.prdkit/memory/config.md" 2>/dev/null || true; } | spec_review_config_section 2>/dev/null | awk '
        /^- review-t0-paths:/ {
            n++; value = $0; sub(/^- review-t0-paths:[[:space:]]*/, "", value)
        }
        END { if (n == 1) { gsub(/,/, " ", value); print value } }' | tr -s ' \t\r' '\n' |
        grep -v -e '^$' -e '^/' -e '[][*?\\"]' -e '^\.\./' -e '/\.\./' -e '/\.\.$' -e '^\.\.$' || true
}
metadata_mode_problems() { # rev -> the record or log path when it is there but not a regular file
    local file entry
    for file in "$path" .prdkit/history/log.md "$close_entry_path"; do
        entry="$(GIT_NO_REPLACE_OBJECTS=1 git -C "$root" ls-tree "$1" -- "$file")" || return 1
        case "$entry" in ""|"100644 blob "*) ;; *) printf '%s\n' "$file" ;; esac
    done
}
review_raw_diff() { # Git diff command, then options/revisions/pathspecs
    local command="$1"; shift
    LC_ALL=C GIT_NO_REPLACE_OBJECTS=1 git -C "$root" -c core.quotepath=true "$command" --raw --no-abbrev \
        --no-renames --no-ext-diff --no-textconv --no-color --no-relative --ignore-submodules=none "$@"
}
review_close_parent() { # the validated closing head -> parent if only the two close paths changed
    local parents parent raw meta file deleted=false added=false
    local GIT_NO_REPLACE_OBJECTS=1 GIT_NO_LAZY_FETCH=1
    export GIT_NO_REPLACE_OBJECTS GIT_NO_LAZY_FETCH
    parents="$(git -C "$root" rev-list --parents -n 1 "$head" --)" || return 1
    parent="${parents#"$head "}"
    [[ "$parents" == "$head "* && "$parent" =~ ^[0-9a-f]{40}([0-9a-f]{24})?$ ]] || return 1
    raw="$(review_raw_diff diff "$parent" "$head" --)" || return 1
    while IFS=$'\t' read -r meta file; do
        case "$meta" in
            ':100644 000000 '*" D") [ "$file" = "$path" ] && ! $deleted || return 1; deleted=true ;;
            ':000000 100644 '*" A") [ "$file" = "$close_entry_path" ] && ! $added || return 1; added=true ;;
            *) return 1 ;;
        esac
    done <<< "$raw"
    $deleted && $added && printf '%s\n' "$parent"
}
kit_policy_path() { # raw path; a quoted path cannot be classified safely
    case "$1" in .prdkit|.prdkit/*|.product-kit|.product-kit/*|\"*) return 0 ;; *) return 1 ;; esac
}
t0_violations() { # from to
    local allowed raw meta file old new entry ok
    allowed="$(t0_paths "$policy_at")"
    raw="$(review_raw_diff diff "$1" "$2" -- . \
        ":(top,literal,exclude)$path" ":(top,literal,exclude)$close_entry_path")" || return 1
    while IFS="$(printf '\t')" read -r meta file; do
        [ -n "$meta" ] || continue
        old="${meta%% *}"; old="${old#:}"; new="${meta#* }"; new="${new%% *}"
        ok=false
        case "$old:$new" in 000000:100644|100644:100644|100644:000000) ok=true ;; esac
        if kit_policy_path "$file" || review_is_record_path "$file"; then ok=false; fi
        for entry in "${spec_l01[@]}"; do
            case "$file" in "$entry"|"$entry"/*) ok=false ;; esac
        done
        if $ok; then
            ok=false
            while IFS= read -r entry; do
                [ -n "$entry" ] || continue
                case "$entry" in
                    */) case "$file" in "$entry"*) ok=true ;; esac ;;
                    *) [ "$file" != "$entry" ] || ok=true ;;
                esac
            done <<< "$allowed"
        fi
        $ok || printf '%s\n' "$file"
    done <<< "$raw"
}
first_owner_policy_path() { # newline-delimited failing paths; raw diff on stdin
    local meta file
    while IFS=$'\t' read -r meta file; do
        [ -n "$meta" ] || continue
        if [[ "$1" == *$'\n'"$file"$'\n'* ]]; then
            printf '%s\n' "$file"
            return
        fi
    done
}
owner_policy_tree_entry() { # revision and literal path -> raw entry, or empty for absence
    GIT_NO_REPLACE_OBJECTS=1 git -C "$root" --literal-pathspecs ls-tree --full-tree "$1" -- "$2"
}
owner_policy_change_since() { # approved head merge-base (empty: no base) -> set owner_policy_change or owner_policy_base
    local approved="$1" tip="$2" merge_base="$3" raw commits commit meta file head_entry base_entry
    local policy_diff=false failing=$'\n'
    local GIT_NO_LAZY_FETCH=1
    export GIT_NO_LAZY_FETCH
    raw="$(review_raw_diff diff "$approved" "$tip" --)" || return 1
    while IFS=$'\t' read -r meta file; do
        [ -n "$meta" ] || continue
        # The change's own log entry is bookkeeping the gate validates at the head, not policy.
        [ "$file" != "$close_entry_path" ] || continue
        if kit_policy_path "$file" || [[ "$file" == .github/workflows/* ]]; then
            policy_diff=true
            # Git-quoted paths are never exempt. For everything else, a failed read is
            # not absence; successful reads include the mode and object ID.
            if [[ "$file" == \"* ]] || [ -z "$merge_base" ] ||
                ! head_entry="$(owner_policy_tree_entry "$tip" "$file")" ||
                ! base_entry="$(owner_policy_tree_entry "$merge_base" "$file")" ||
                [ "$head_entry" != "$base_entry" ]; then
                failing+="$file"$'\n'
            fi
        fi
    done <<< "$raw"
    if ! $policy_diff; then
        # Even without a policy difference, the merge base tree must be available.
        GIT_NO_REPLACE_OBJECTS=1 git -C "$root" ls-tree "$merge_base" >/dev/null || return 1
        return 0
    elif [ "$failing" = $'\n' ]; then
        owner_policy_base="$merge_base"
        return 0
    fi

    # Only failing net paths count. Walk ancestors first for the diagnostic, including
    # merges (diff against each parent) and roots of merged unrelated history.
    commits="$(GIT_NO_REPLACE_OBJECTS=1 git -C "$root" rev-list --date-order --reverse "$approved..$tip" --)" || return 1
    while IFS= read -r commit; do
        [ -n "$commit" ] || continue
        raw="$(review_raw_diff diff-tree -r -m --root --no-commit-id "$commit" --)" || return 1
        file="$(first_owner_policy_path "$failing" <<< "$raw")"
        if [ -n "$file" ]; then
            owner_policy_change="$(jq -cn --arg commit "$commit" --arg path "$file" '{$commit,$path}')"
            return
        fi
    done <<< "$commits"
    return 1
}
path="specs/changes/$id.md"
close_entry_path=".prdkit/history/log/$id.md"
spec_l01=(specs/product.md specs/product specs/architecture.md specs/architecture specs/design.md specs/SPEC.md specs/decisions)
changed_since() { # sha [pathspec...] -> paths changed from sha to head, including edits to the folded log
    local sha="$1"; shift
    [ "$#" -gt 0 ] || set -- . ":(exclude)$path" ":(exclude)$close_entry_path"
    git -C "$root" diff --name-only --no-renames --ignore-submodules=none "$sha" "$head" -- "$@" | tr '\n' ' ' | sed 's/ $//'
}

if git -C "$root" cat-file -e "$head:$path" 2>/dev/null; then
    record_at="$head"
elif last="$(git -C "$root" log -1 --format=%H "$head" -- "$path" 2>/dev/null)" && [ -n "$last" ] &&
    git -C "$root" cat-file -e "$last^:$path" 2>/dev/null; then
    record_at="$last^"
fi
if [ -z "$record_at" ]; then
    hint=" (a shallow clone needs the branch history)"
    problems+=("No change record $path at $head or in its history$hint")
elif ! GIT_NO_REPLACE_OBJECTS=1 GIT_NO_LAZY_FETCH=1 git -C "$root" cat-file blob "$record_at:$path" > "$work/selected-record" ||
    ! verify_lf_file "$work/selected-record"; then
    problems+=("$path at $record_at must be readable LF-terminated Markdown")
else
    # Closing a change deletes its record; the same history must add its log entry.
    if [ "$record_at" = "$head" ]; then :
    elif ! log="$(spec_log_entries_at "$root" "$head")"; then
        problems+=("$id is closed (its record is deleted), but the log at $head cannot be read without fetching from the promisor remote (a partial clone with Git older than 2.45): fetch the branch's blobs or use Git 2.45+")
    elif ! grep -q "^- [0-9-]* $id:" <<< "$log"; then
        problems+=("$id is closed (its record is deleted) but the log at $head has no '- <date> $id: <what changed>' entry (.prdkit/history/log/$id.md, as close-change.sh writes it, or its compacted line in .prdkit/history/log.md)")
    elif ! log_mode="$(GIT_NO_REPLACE_OBJECTS=1 GIT_NO_LAZY_FETCH=1 git -C "$root" ls-tree "$last" -- "$close_entry_path")" ||
        [[ "$log_mode" != '100644 blob '* ]] ||
        ! GIT_NO_REPLACE_OBJECTS=1 GIT_NO_LAZY_FETCH=1 git -C "$root" cat-file blob "$last:$close_entry_path" > "$work/close-entry" ||
        ! spec_log_entry_valid "$work/close-entry" "$id"; then
        problems+=("$id was closed without .prdkit/history/log/$id.md at the closing commit; use the current per-change entry format from close-change.sh, not a direct edit to .prdkit/history/log.md")
    fi
    # Each log path must be a plain file. The per-change entry is exactly one line.
    while read -r log_mode log_type log_sha log_path; do
        case "$log_mode $log_type" in
            "100644 blob"|"100755 blob")
                [ "$log_path" != .prdkit/history/log.md ] || continue
                if ! spec_objects_local "$root"; then
                    problems+=("$log_path at $head cannot be checked without fetching from the promisor remote (a partial clone with Git older than 2.45): fetch the branch's blobs or use Git 2.45+")
                    continue
                fi
                if ! GIT_NO_LAZY_FETCH=1 git -C "$root" cat-file blob "$log_sha" > "$work/head-close-entry" 2>/dev/null ||
                    ! spec_log_entry_valid "$work/head-close-entry" "$id"; then
                    problems+=("$log_path at $head must hold one line, '- <date> $id: <what changed>', ending in LF")
                fi ;;
            *) problems+=("$log_path at $head is not a regular file; the log and the change's entry are plain files") ;;
        esac
    done < <(GIT_NO_LAZY_FETCH=1 git -C "$root" ls-tree "$head" -- .prdkit/history/log.md "$close_entry_path" 2>/dev/null)
    # The tier is the record's single **Tier** field; a second one, even in a comment, is refused.
    claims="$(record_tiers < "$work/selected-record")"
    case "$claims" in
        T[0-3]) tier="$claims" ;;
        *$'\n'*) problems+=("The record names more than one review tier ($(printf '%s' "$claims" | tr '\n' ' ')); keep exactly one **Tier** field") ;;
        \?*) problems+=("The record has a malformed **Tier** value: $(tier_expected "$claims")") ;;
        *) problems+=("The record names no review tier (**Tier**: T0–T3)") ;;
    esac
    # Use the same pinned import commit as the history scan for the effective tier and path checks.
    if [ -n "$base_ref" ] &&
        bases="$(GIT_NO_REPLACE_OBJECTS=1 git -C "$root" merge-base --all "${import_base:-$base_ref}" "$head" 2>/dev/null)"; then
        if [[ "$bases" == *$'\n'* ]]; then
            problems+=("$base_ref and $head have multiple merge bases; merge the target into the branch to establish one change start")
        elif [[ "$bases" =~ ^([0-9a-f]{40}|[0-9a-f]{64})$ ]]; then
            start="$bases"
        fi
    fi
    # A branch may raise its tier, never lower it. Every touched record contributes its tier on
    # the trusted default branch, the import base and the change's start. Only the carrier also
    # contributes tiers from branch commits. An L0 edit (specs/product.md, specs/product/) is T3.
    floor=""; floor_at=""
    trusted_floors "$path"
    if [ -n "$start" ]; then
        while IFS= read -r commit; do
            [ -n "$commit" ] || continue
            raise_floor "$(tier_floor_of "$commit")" "commit ${commit:0:12} ($path)"
        done < <(git -C "$root" rev-list --full-history "$start..$head" -- "$path" 2>/dev/null || true)
        if $record_history_available; then touched_record_floors; fi
        if [ "$start" != "$head" ] && [ -n "$(changed_since "$start" specs/product.md specs/product)" ]; then
            raise_floor T3 "its L0 edit ($(changed_since "$start" specs/product.md specs/product))"
        fi
    fi
    if [ -n "$tier" ] && [ -n "$floor" ] && [[ "$tier" < "$floor" ]]; then
        problems+=("The record claims $tier, but its floor is $floor, from $floor_at: a branch may raise its tier, never lower it; claim **Tier**: $floor")
        tier="$floor"
    fi
    # The record and the log are valid only as regular, non-executable files, where
    # the change starts and at its head: a directory there would exempt everything inside it, and
    # converting or deleting an unsafe entry would hide that transition.
    metadata_ends=("$head"); [ -z "$start" ] || [ "$start" = "$head" ] || metadata_ends=("$start" "$head")
    for at in "${metadata_ends[@]}"; do
        where="$head"; [ "$at" = "$head" ] || where="the change's start ${start:0:12}"
        if ! odd="$(metadata_mode_problems "$at")"; then
            problems+=("The tree at $where cannot be read to check the record and the log")
        elif [ -n "$odd" ] && [ "$at" = "$head" ]; then
            problems+=("$(printf '%s' "$odd" | tr '\n' ' ' | sed 's/ $//') must stay a regular, non-executable file")
        elif [ -n "$odd" ]; then
            problems+=("$(printf '%s' "$odd" | tr '\n' ' ' | sed 's/ $//') is not a regular, non-executable file at $where, so changing it cannot be exempt from review; fix it on the base first")
        fi
    done
    if $base_trusted && [ -n "$start" ] && [ "$start" != "$head" ] &&
        [ -z "$(changed_since "$start")" ]; then
        record_only=true
    fi
    if [ "$tier" = T0 ] && ! $record_only && [ -n "$policy_at" ] && [ -n "$start" ]; then
        # The tier is checked, not taken as the record's claim.
        if ! t0_bad="$(t0_violations "$start" "$head")"; then
            problems+=("T0: the change's diff from ${start:0:12} cannot be read, so it cannot be shown to be docs only")
        elif [ -n "$t0_bad" ]; then
            n_bad="$(printf '%s\n' "$t0_bad" | wc -l | tr -d ' ')"
            shown="$(printf '%s\n' "$t0_bad" | head -n 10 | tr '\n' ' ' | sed 's/ $//')"
            [ "$n_bad" -le 10 ] || shown="$shown and $((n_bad - 10)) more"
            if [ -z "$(t0_paths "$policy_at")" ]; then
                problems+=("T0 is docs only, and the trusted base's .prdkit/memory/config.md lists no review-t0-paths, so T0 covers only the record and its validated closing metadata; this change also touches: $shown. Claim T1 or higher")
            else
                problems+=("T0 is docs only: these changed paths are not regular files under the trusted base's review-t0-paths (or are policy, another change record or the L0/L1 spec): $shown. Claim T1 or higher")
            fi
        fi
    fi
    if [ -z "$start" ] || [ "$start" = "$head" ]; then
        problems+=("No change range from $base_ref to $head")
    fi
fi
# Apply the minimum to the effective tier, after trusted floor and path validation.
if [ -n "$lenses" ] && [ "$tier" = T3 ] && [[ ",$lenses," != *,design=* ]]; then
    problems+=("T3 requires a review-lenses mapping for design")
fi
if $reviews_fetched; then
    # The record lookup uses <deletion commit>^ for a closed record.
    if [ "$record_at" = "$head^" ] && [ "${#problems[@]}" -eq 0 ]; then
        close_parent="$(review_close_parent 2>/dev/null)" || close_parent=""
    fi
    if [ "$tier" = T3 ] && [ "$owner_approval" = exact-head-opt-in ]; then
        if ! owner_opt_in="$(github_review_owner_opt_in "$work" 2>/dev/null)"; then
            owner_opt_in='{}'; owner_opt_in_unavailable=true
        fi
    fi
    if [ "$tier" = T3 ] && { [ "$owner_approval" = per-pr ] || [ "$owner_opt_in" != '{}' ]; }; then
        if github_review_per_pr_owners "$root" "$work" "$head" "$close_parent"; then
            authority=host; head_is_pr_head=true
            if [ "$carried_owner" != null ]; then
                approved="$(jq -r .commit <<< "$carried_owner")"
                if ! $base_trusted || [ -z "$start" ]; then
                    owner_policy_problem="Cannot establish a single trusted merge base for the carried T3 owner approval on $approved: obtain a fresh owner approval on the exact head $head"
                    # Without a base every net policy path fails; name the oldest one when readable.
                    if owner_policy_change_since "$approved" "$head" "" 2>/dev/null && [ -n "$owner_policy_change" ]; then
                        changed_at="$(jq -r '"\(.commit) (\(.path))"' <<< "$owner_policy_change")"
                        owner_policy_problem="Cannot establish a single trusted merge base for the carried T3 owner approval on $approved, and $changed_at touches the policy surface: obtain a fresh owner approval on the exact head $head"
                    fi
                elif ! owner_policy_change_since "$approved" "$head" "$start"; then
                    owner_policy_problem="Cannot read the policy diff for the carried T3 owner approval on $approved: fetch the complete local history and trees or obtain a fresh owner approval on the exact head $head"
                elif [ -n "$owner_policy_change" ]; then
                    changed_at="$(jq -r '"\(.commit) (\(.path))"' <<< "$owner_policy_change")"
                    owner_policy_problem="T3 owner approval on $approved does not carry over: $changed_at touches the policy surface; obtain a fresh owner approval on the exact head $head"
                elif owner_evidence="$(github_review_owner_evidence "$root" "$head" "$carried_owner")" &&
                    { [ -z "$owner_policy_base" ] ||
                        owner_evidence="$(jq -c --arg base "$owner_policy_base" '. + {$base}' <<< "$owner_evidence")"; }; then
                    # Keep the reviews entry shape used by the trusted launcher.
                    approvals="$(jq -c --argjson owner "$carried_owner" '. + [$owner | del(.commit)] | sort_by(.reviewer)' <<< "$approvals")"
                else
                    problems+=("Cannot list the commits since the per-PR owner approval: fetch the complete local history")
                fi
            fi
        else problems+=("Cannot evaluate per-PR owner reviews"); fi
    elif github_review_decide "$work" "$head" "$close_parent"; then
        authority=host; head_is_pr_head=true
    else problems+=("$RC_ERROR")
    fi
fi
if [ "$authority" = host ]; then
    if [ -n "$lenses" ]; then
        areas="$(jq -c --arg lenses "$lenses" '
            [.[] | select(.role=="publisher")] as $pub |
            $lenses | split(",") | map(split("=") |
                .[0] as $area | (.[1]|split("|")) as $ids |
                (first($pub[] | select((.reviewer|tostring) as $r | $ids|index($r)!=null)) // {}) |
                {area:$area, reviewer, review})' <<< "$approvals")"
    fi
    if [ "$blocking" != '[]' ]; then
        problems+=("Outstanding CHANGES_REQUESTED: $(jq -r 'map("\(.role) \(.reviewer) (review \(.review) on \(.commit))") | join(", ")' <<< "$blocking")")
    fi
    case "$tier" in T1|T2|T3)
        if [ -n "$lenses" ]; then
            case "$tier" in
                T1|T2) jq -e 'any(.[]; .review!=null)' <<< "$areas" >/dev/null ||
                    problems+=("$tier requires an independent approval for at least one mapped area") ;;
                T3) if [[ ",$lenses," == *,design=* ]]; then
                        jq -e 'any(.[]; .area=="design" and .review!=null)' <<< "$areas" >/dev/null ||
                            problems+=("T3 requires an independent approval for the design area")
                    fi ;;
            esac
        else jq -e 'any(.[]; .role=="publisher")' <<< "$approvals" >/dev/null ||
            problems+=("$tier requires an independent review-publishers APPROVED review on the exact PR head $head")
        fi
        if [ "$tier" = T3 ]; then
            if [ -n "$owner_policy_problem" ]; then
                problems+=("$owner_policy_problem")
            elif ! jq -e 'any(.[]; .role=="owner")' <<< "$approvals" >/dev/null; then
                if [ "$owner_approval" = per-pr ]; then
                    problems+=("T3 also requires a review-owner APPROVED review under per-PR policy (on $head or an ancestor)")
                else
                    owner_required="T3 also requires a review-owner APPROVED review on the exact PR head $head"
                    if $owner_opt_in_unavailable; then
                        problems+=("$owner_required; the owner approval opt-in could not be read")
                    else
                        problems+=("$owner_required")
                        if [ "$owner_approval" = exact-head-opt-in ] && [ "$owner_opt_in" = '{}' ]; then
                            problems+=("This repository allows owner-approval: carry in a review-owner's unedited PR conversation comment")
                        fi
                    fi
                fi
            fi
        fi ;;
    esac
fi
github_review_path_checks "$root" "$policy_at" "$start" "$head" "$work" "$base_trusted" "$authority" ||
    problems+=("$RC_ERROR")
result=pass; [ "${#problems[@]}" -eq 0 ] || result=fail
# Advisory: a reviewed PR-scoped record still at this head would merge open (review.md, Closing).
record_open=false
if [ "$result" = pass ] && [ "$record_at" = "$head" ]; then
    case $'\n'"$(spec_unclosed_changes "$root" "$head")"$'\n' in *$'\n'"$id"$'\n'*) record_open=true ;; esac
fi
if $json; then
    json_result="$result"; [ "$authority" = host ] || json_result=preview
    printf '{"result":"%s","change":"%s","head":"%s","base":"%s","base_trusted":%s,"policy_at":"%s","record_only":%s,"record_open":%s,"tier":"%s","rigor":"%s","record_at":"%s","reviews":%s,' \
        "$json_result" "$id" "$head" "$(json_escape "$base_ref")" "$base_trusted" "$policy_at" "$record_only" "$record_open" "$tier" "$rigor" "$(json_escape "$record_at")" "$approvals"
    printf '"blocking":%s,"authority":"%s","pr":"%s","pr_head":"%s","head_is_pr_head":%s,"problems":%s' \
        "$blocking" "$authority" "$(json_escape "$pr_url")" "$pr_head" "$head_is_pr_head" "$(json_array ${problems[@]+"${problems[@]}"})"
    if [ -n "$lenses" ]; then printf ',"areas":%s' "$areas"; fi
    if [ -n "$path_checks" ]; then printf ',"path_checks":%s' "$path_checks"; fi
    if [ -n "$owner_evidence" ]; then printf ',"owner_approval":%s' "$owner_evidence"; fi
    if [ -n "$owner_policy_change" ]; then printf ',"owner_approval_policy_change":%s' "$owner_policy_change"; fi
    if [ "$rejected_owner_commits" != '[]' ]; then
        printf ',"owner_approval_not_ancestors":%s' "$rejected_owner_commits"
    fi
    if [ "$repointed" != '[]' ]; then printf ',"reviews_repointed":%s' "$repointed"; fi
    if [ "$publisher_approval" = diff-carry ]; then
        printf ',"publisher_approval":{"mode":"%s"},"reviews_carried":%s' "$publisher_approval" "$reviews_carried"
    fi
    if $diagnostics; then
        printf ',"diagnostics":{"base_ref":"%s","base_at":"%s","policy_ref":"%s","policy_at":"%s","head":"%s"}' \
            "$(json_escape "$base_canonical")" "$import_base" "$(json_escape "$trusted_default")" "$policy_at" "$head"
    fi
    printf '}\n'
elif [ "$result" = pass ]; then
    if $online; then printf 'PASS %s: %s review minimum met on %s.\n' "$id" "$tier" "$head"
    else printf 'PREVIEW %s: local structure checked; use --pr for approval.\n' "$id"; fi
    ! $record_open || printf 'Note: %s is still at this head.\n' "$path"
else
    printf 'FAIL %s at %s:\n' "$id" "$head"
    printf '  %s\n' "${problems[@]}"
fi
if ! $json; then
    if [ -s "$work/path-checks-text" ]; then cat "$work/path-checks-text"; fi
    if [ -n "$owner_evidence" ]; then
        jq -r '(if .mode=="exact-head-opt-in" then
                    "T3 owner approval opted in via \(.opt_in.kind) \(.opt_in.url), given on \(.commit). Commits since approval:"
                else "T3 owner approval is per-PR, given on \(.commit). Commits since approval:" end),
            (.commits_since[] | "  " + .), (select(.more > 0) | "  +\(.more) more")' <<< "$owner_evidence"
    fi
    if [ "$rejected_owner_commits" != '[]' ]; then
        jq -r --arg head "$head" '.[] |
            "Per-PR owner approval on \(.) does not carry over: not a verified ancestor of \($head) (history may have been rewritten or be incomplete)."' \
            <<< "$rejected_owner_commits"
    fi
    if [ "$repointed" != '[]' ]; then
        jq -r --arg mode "$publisher_approval" '
            .[] | "GitHub reports review \(.review) by \(.reviewer) on \(.reported), which was pushed after the review; " +
            (if $mode=="diff-carry" then
                if .given_on=="unknown" then "the commit it was given on is unknown." else "it was given on \(.given_on)." end
             elif .given_on=="unknown" then "it counts on no commit." else "it counts on \(.given_on)." end)' <<< "$repointed"
    fi
    if [ "$publisher_approval" = diff-carry ]; then
        printf 'Publisher approval mode: %s\n' "$publisher_approval"
        if [ "$reviews_carried" != '[]' ]; then
            jq -r '.[] | "Publisher review \(.review) by \(.reviewer), given on \(.given_on), counts at \(.head)."' <<< "$reviews_carried"
        fi
    fi
fi
[ "$result" = pass ] || exit 1
[ "$authority" = host ] || exit 3
