#!/usr/bin/env bash
# Reviewer eligibility from committed policy. Source spec-lib.sh first. No network/dependencies.
# shellcheck disable=SC2154 # root is supplied by the gate.
read_rigor() { # rev -> light|full|unknown; caller supplies root
    { git -C "$root" show "$1:.prdkit/memory/constitution.md" 2>/dev/null || true; } | read_rigor_text
}

read_rigor_text() { # validated constitution bytes on stdin; the same strict grammar
    tr -d '\r' | awk '
        { line = $0 }
        sub(/^[-*[:space:]]*[Rr]igor\**:\**[[:space:]]*/, "", line) { n++; value = tolower(line) }
        END {
            if (n == 1 && value ~ /^(light|full)([[:space:]]|$)/) { sub(/[[:space:]].*/, "", value); print value }
            else print "unknown"
        }'
}

review_registry() { # agents.md on stdin -> identity, role, policy line
    awk "$SPEC_SKIP_AWK"'
        function trim(s) { gsub(/^[[:space:]`]+|[[:space:]`]+$/, "", s); return tolower(s) }
        { if (spec_skip($0)) next }
        /^## / { section = $0; identity = role = 0; next }
        /^\|/ {
            n = split($0, c, "|")
            if (section == "## Review registry" && trim(c[2]) == "identity" && trim(c[3]) == "role") {
                identity = 2; role = 3; next
            }
            if (!identity || c[2] ~ /^[[:space:]:-]+$/) next
            id = trim(c[identity]); kind = trim(c[role])
            if (id !~ /^[a-z0-9][a-z0-9_.-]*$/) next
            if (kind != "reviewer" && kind != "maker") kind = "invalid"
            print id "\037" kind "\037" NR
            next
        }
        /^[[:space:]]*$/ { next }
        { identity = role = 0 }
    '
}

review_eligibility() { # registry identity -> reviewer|maker|ambiguous|unregistered
    printf '%s\n' "$1" | awk -F '\037' -v id="$2" '
        $1 == id { n++; if ($2 == "maker") maker = 1; if ($2 != "reviewer") invalid = 1 }
        END {
            if (maker) print "maker"
            else if (n > 1 || invalid) print "ambiguous"
            else if (n == 1) print "reviewer"
            else print "unregistered"
        }'
}

record_tiers() { # stdin -> one line per **Tier** field; '?' for malformed, with any conflicting tier
    awk -v mode="${1:-}" "$SPEC_CHANGE_TAG_AWK"'
        BEGIN {
            token = "(`T[0-3]`|T[0-3])"
            separator = "([[:space:]:;(),.-]|—|–|·)"
        }
        function parse_tier(value,    tier, tail, other) {
            sub(/^[[:space:]]+/, "", value)
            if (!match(value, "^" token)) return "?"
            tier = substr(value, 1, RLENGTH); tail = substr(value, RLENGTH + 1)
            if (tail != "" && !sub("^" separator "+", "", tail)) return "?"
            gsub(/`/, "", tier)
            while (match(tail, /T[0-3]/)) {
                other = substr(tail, RSTART, RLENGTH)
                if (other != tier) return "? " other
                tail = substr(tail, RSTART + RLENGTH)
            }
            return tier
        }
        { s = change_without_tags($0); sub(/\r$/, "", s)
          while ((i = index(s, "**Tier**:")) > 0) {
              # The value ends where a "·" introduces another field; a "·" reason stays in it.
              s = substr(s, i + 9); v = s
              if (match(v, /·[[:space:]]*\*\*[^*]+\*\*:/)) v = substr(v, 1, RSTART - 1)
              if (mode != "--floor") print parse_tier(v)
              else {
                  # History keeps every tier it names, so no grammar can lower a later floor.
                  while (match(v, /T[0-3]/)) { print substr(v, RSTART, 2); v = substr(v, RSTART + 2) }
              }
          }
        }'
}

review_is_record_path() {
    case "$1" in
        specs/changes/*/*) return 1 ;;
        specs/changes/*.md) return 0 ;;
        *) return 1 ;;
    esac
}

# Keep the net diff and every branch-side commit. With a single merge base,
# boundary parents are exactly the parents also reachable from the target.
# Compare syncs to those parents only. For other merges, a combined diff
# selects resolutions differing from every parent, including octopus merges.
review_record_diff() { # root start head work, then diff format options -> NUL-delimited diff
    local root="$1" start="$2" head="$3" work="$4"; shift 4
    git -C "$root" rev-list --boundary --parents "$start..$head" > "$work/record-commits" &&
        verify_lf_file "$work/record-commits" allow-empty || return 1
    awk '
        FNR == NR { if ($1 ~ /^-/) boundary[substr($1, 2)] = 1; next }
        $1 !~ /^-/ {
            parents = ""
            if (NF > 2)
                for (i = 2; i <= NF; i++)
                    if ($i in boundary) parents = parents " " $i
            if (parents != "") print $1 parents; else print
        }
    ' "$work/record-commits" "$work/record-commits" > "$work/record-parent-diffs" || return 1
    git -C "$root" diff-tree --no-commit-id --no-renames --ignore-submodules=none -r -z "$@" \
        "$start" "$head" -- specs/changes/ &&
        git -C "$root" diff-tree --stdin --root --no-commit-id --no-renames --ignore-submodules=none -c -r -z "$@" \
            -- specs/changes/ < "$work/record-parent-diffs"
}

# Review text in State is not an authority in the current record format.
review_record_format() { # record file -> 0 current, 1 unreadable, 2 unsupported review field
    verify_lf_file "$1" || return 1
    local found
    found="$(LC_ALL=C awk "$SPEC_SKIP_AWK"'
        { gsub(/[\035-\037]/, " "); if (spec_skip($0)) next }
        /^ ? ? ?##([[:space:]]|$)/ { state = ($0 ~ /^ ? ? ?##[[:space:]]+State([[:space:]]*|[[:space:]]+#+[[:space:]]*)$/) }
        state && /(^[[:space:]]*|·[[:space:]]*)\*\*Review\*\*:/ { print NR; exit }
    ' "$1")" || return 1
    [ -z "$found" ] || return 2
}

# Check the inherited carrier and all sides of records in the branch-side and
# net diffs. Deleting, moving or merging away a branch edit cannot hide it.
# Return 0 for clean history, 1 for unreadable history, or 2 with the first
# format diagnostic on stdout. No verdict parsing or clearance.
review_record_history() ( # root id base head work
    local root="$1" id="$2" base="$3" head="$4" work="$5" start entry meta blob expected checked=0
    local parents statuses modes blobs i
    # Object-read settings are intentionally local to this scan.
    # shellcheck disable=SC2030
    export GIT_NO_REPLACE_OBJECTS=1 GIT_NO_LAZY_FETCH=1
    set -o pipefail
    spec_objects_local "$root" &&
        [ "$(git -C "$root" rev-parse --is-shallow-repository)" = false ] &&
        start="$(git -C "$root" merge-base --all "$base" "$head")" &&
        [[ -n "$start" && "$start" != *$'\n'* ]] || return 1
    entry="$(git -C "$root" ls-tree "$start" -- "specs/changes/$id.md")" || return 1
    : > "$work/record-blobs" || return 1
    case "$entry" in
        '100644 blob '*|'100755 blob '*)
            meta="${entry%%$'\t'*}"
            printf '%s\n' "${meta##* }" >> "$work/record-blobs" || return 1 ;;
    esac
    review_record_diff "$root" "$start" "$head" "$work" --raw --no-abbrev > "$work/record-diff" || return 1
    expected="$(verify_nul_count "$work/record-diff")" || return 1
    while IFS= read -r -d '' meta; do
        # Combined raw output has one colon and status per parent, followed by
        # one mode and one object ID per parent and one more for the result.
        [[ "$meta" =~ ^(:+)(([0-7]{6}\ )+)(([0-9a-f]+\ )+)([AMDT]+)$ ]] || return 1
        parents="${BASH_REMATCH[1]}"; statuses="${BASH_REMATCH[6]}"
        [ "${#parents}" -eq "${#statuses}" ] || return 1
        IFS=' ' read -r -a modes <<< "${BASH_REMATCH[2]}"
        IFS=' ' read -r -a blobs <<< "${BASH_REMATCH[4]}"
        [ "${#modes[@]}" -eq "$((${#parents} + 1))" ] && [ "${#blobs[@]}" -eq "${#modes[@]}" ] || return 1
        IFS= read -r -d '' entry || return 1
        [ -n "$entry" ] || return 1
        checked=$((checked + 2))
        review_is_record_path "$entry" || continue
        for ((i = 0; i < ${#modes[@]}; i++)); do
            case "${modes[i]}" in
                100644|100755) printf '%s\n' "${blobs[i]}" >> "$work/record-blobs" || return 1 ;;
            esac
        done
    done < "$work/record-diff"
    [ "$checked" -eq "$expected" ] || return 1
    LC_ALL=C sort -u "$work/record-blobs" > "$work/record-unique" || return 1
    while IFS= read -r blob; do
        git -C "$root" cat-file blob "$blob" > "$work/record-text" || return 1
        if review_record_format "$work/record-text"; then continue
        elif [ "$?" -eq 2 ]; then
            printf 'Unsupported **Review** field in change record history (blob %s): current reviews are native GitHub reviews, not State text.\n' "$blob" || return 1
        else
            printf 'Invalid change record text in history (blob %s): expected LF-terminated Markdown.\n' "$blob" || return 1
        fi
        return 2
    done < "$work/record-unique"
)

# Convert NUL-delimited Git paths to an injective line format for portable awk.
# Escape '%' first; tabs, spaces and non-ASCII bytes can be kept verbatim.
review_encode_record_paths() { # file -> paths with %, LF and CR escaped
    local file
    while IFS= read -r -d '' file; do
        [ -n "$file" ] || return 1
        review_is_record_path "$file" || continue
        file="${file//%/%25}"
        file="${file//$'\n'/%0A}"
        file="${file//$'\r'/%0D}"
        printf '%s\n' "$file" || return 1
    done < "$1" || return 1
    [ -z "$file" ]
}

review_touched_paths() ( # root start head work -> escaped paths, one per line
    local root="$1" start="$2" head="$3" work="$4"
    # Set object-read settings independently of the format scan.
    # shellcheck disable=SC2031
    export GIT_NO_REPLACE_OBJECTS=1 GIT_NO_LAZY_FETCH=1 LC_ALL=C
    set -o pipefail
    review_record_diff "$root" "$start" "$head" "$work" --name-only > "$work/tier-diff" || return 1
    review_encode_record_paths "$work/tier-diff" | awk '!seen[$0]++'
)
