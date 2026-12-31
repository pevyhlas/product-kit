#!/usr/bin/env bash
source "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
set -o pipefail
use_gh_stub || exit 1

# origin/main at the standalone parity review. Pin the oracle so unrelated
# changes to main do not silently change the contract under test.
oracle_ref=a7754de2e22a362fece598edc254f5eabf71f229
scratch="$(mktemp -d)" || exit 1
track_tmp "$scratch"
# Keep the GitHub adapter installed so the legacy default and explicit GitHub
# cases can exercise the gate too. All GitHub requests use the local stub.
project="$(make_inited_project --host github)" || exit 1
track_tmp "$project"
manifest="$project/.prdkit/.manifest"
installed="$project/.prdkit/scripts/bash"
oracle="$scratch/oracle"
candidate="$scratch/candidate"
mkdir "$oracle" || exit 1

if ! oracle_files="$(git -C "$PK_ROOT" ls-tree --name-only "$oracle_ref:scripts")"; then
    _no "Standalone oracle $oracle_ref is unavailable; fetch origin/main history"
    finish
fi
while IFS= read -r file; do
    [ -f "$installed/$file" ] || continue
    git -C "$PK_ROOT" show "$oracle_ref:scripts/$file" > "$oracle/$file" || exit 1
    if [ -x "$installed/$file" ]; then chmod +x "$oracle/$file" || exit 1; fi
done <<< "$oracle_files"

# Install payloads differ. Give doctor the correct script digest rows for each,
# leaving all project files and the committed history identical.
source "$installed/common.sh"
source "$installed/install-lib.sh"
while IFS= read -r line; do
    case "$line" in
        host:\ *) continue ;;
    esac
    printf '%s\n' "$line" >> "$scratch/candidate.manifest"
    case "$line" in
        *'  .prdkit/scripts/bash/'*)
            path="${line#*  }"
            [ -f "$oracle/${path##*/}" ] || continue
            digest="$(install_hash_stream < "$oracle/${path##*/}")" || exit 1
            line="$digest  $path"
            ;;
    esac
    printf '%s\n' "$line" >> "$scratch/oracle.manifest"
done < "$manifest"

cd "$project" || exit 1
git branch -M main &&
    fill_seeded_policy "$project" &&
    mkdir -p specs &&
    printf '\n/.prdkit/scripts/bash/\n' >> .git/info/exclude &&
    printf '# Product\n\n- **C-01 Sample constraint** Scope: P1\n' > specs/product.md &&
    git add -A && git commit -qm 'standalone installed policy' || exit 1
change=001-preview

write_manifest() { # payload, fixture shape, host header
    local payload="$1" shape="$2" host="$3"
    case "$shape" in
        regular|symlink|nul)
            {
                [ "$host" = absent ] || printf 'host: %s\n' "$host"
                cat "$scratch/$payload.manifest"
                if [ "$shape" = nul ]; then printf 'other\0data\n'; fi
            } > "$manifest"
            ;;
        *) return 0 ;;
    esac
}

setup_case() {
    local shape="$1" host="$2"
    git switch -q main &&
        git rm -qr --ignore-unmatch -- .prdkit/.manifest &&
        rm -f "$manifest" .prdkit/manifest-values || exit 1
    case "$shape" in
        empty) : > "$manifest" ;;
        symlink) ln -s manifest-values "$manifest" || exit 1 ;;
        dangling) ln -s missing-values "$manifest" || exit 1 ;;
        directory) mkdir "$manifest" && touch "$manifest/.keep" || exit 1 ;;
    esac
    write_manifest candidate "$shape" "$host" || exit 1
    if [ "$#" -gt 2 ]; then printf '%s\n' "$3" >> "$manifest" || exit 1; fi
    git add -A && git commit -qm "manifest: $shape/$host" &&
        git update-ref refs/remotes/origin/main HEAD &&
        git symbolic-ref refs/remotes/origin/HEAD refs/remotes/origin/main &&
        git switch -qC parity || exit 1
    mkdir -p specs/changes &&
        printf '# Standalone change\n\n**Tier**: T0 · **Parts**: P1\n\n## State\n\n**Step**: review\n' \
            > "specs/changes/$change.md" &&
        git add "specs/changes/$change.md" && git commit -qm 'standalone change record' || exit 1
}

capture() { # payload, script, args...
    local payload="$1" script="$2" rc=0
    shift 2
    bash "$installed/$script" "$@" > "$scratch/$payload.stdout" 2> "$scratch/$payload.stderr" || rc=$?
    # Extend only the pinned expectations. Compare actual bytes and exit unchanged.
    if [ "$payload:$script" = oracle:check-review.sh ]; then
        # Local T0 is resolved; the GitHub fixture lacks trusted reviewer policy.
        sed -e '/^Usage: check-review\.sh /s/\[--pr <url>\]/[--pr <url> [--owner-scope]]/' \
            -e '/^{"result":"pass",/s/"problems":\[\]/&,"review_tier":{"tier":"T0","required_lenses":[],"owner_approval_required":false},"approval_obligations":{"coverage":"unknown","reason":"preview","items":[]},"owner_decision":{"advisory":true,"status":"unproven","reason":"no-delegated-decision"}/' \
            -e '/^{"result":"preview",/s/}$/,"review_tier":{"tier":null,"required_lenses":null,"owner_approval_required":null},"approval_obligations":{"coverage":"unknown","reason":"unresolved-review-tier","items":null},"owner_decision":{"advisory":true,"status":"unproven","reason":"unresolved-review-tier"}}/' \
            "$scratch/oracle.stdout" > "$scratch/expected" && mv "$scratch/expected" "$scratch/oracle.stdout" || exit 1
    elif [ "$payload:$script:$rc" = oracle:doctor.sh:2 ]; then
        sed 's/^Usage: doctor.sh \[--json\] \[--strict\] \[--inventory\]$/& [--checkout-only] [--budget-baseline FILE] | doctor.sh --budget-snapshot/' \
            "$scratch/oracle.stderr" > "$scratch/usage" && mv "$scratch/usage" "$scratch/oracle.stderr" || exit 1
    elif [ "$payload:$script:$rc" = oracle:status.sh:0 ] && [ "${1:-}" = --help ]; then
        sed 's/^Usage: status.sh \[--json\]$/& [--checkout-only] [--focus HANDLE] [--local-only | --pr URL (GitHub, implies JSON)]/' \
            "$scratch/oracle.stdout" > "$scratch/usage" &&
            mv "$scratch/usage" "$scratch/oracle.stdout" || exit 1
    fi
    printf '%s\n' "$rc" > "$scratch/$payload.exit"
    if [ "$script" = new-change.sh ]; then rm -f specs/changes/042-parity-created.md || exit 1; fi
}

compare() {
    local stream
    for stream in exit stdout stderr; do
        if cmp -s "$scratch/oracle.$stream" "$scratch/candidate.$stream"; then
            _ok "$*: $stream"
        else
            _no "$*: $stream"
            diff -u "$scratch/oracle.$stream" "$scratch/candidate.$stream"
        fi
    done
}

run_case() {
    local shape="$1" host="$2" command script live_shape argv
    local commands=(
        'check-review.sh --json 001-preview'
        'check-review.sh --help'
        'bounds.sh --all'
        'bounds.sh 001-preview'
        'bounds.sh --help'
        'status.sh'
        'status.sh --json'
        'status.sh --help'
        'status.sh --resolve-linked'
        'doctor.sh --json'
        'doctor.sh --help'
        'doctor.sh --resolve-linked'
        'new-change.sh --json --no-branch --number 42 --short-name parity-created Parity'
        'new-change.sh --help'
    )
    setup_case "$shape" "$host"
    for command in "${commands[@]}"; do
        # All fixture commands contain only fixed, space-delimited arguments.
        read -r -a argv <<< "$command"
        script="${argv[0]}"
        # Exercise the gate's committed selector scan independently of its legacy
        # working-manifest host read.
        live_shape="$shape"
        if [ "$shape" = nul ] && [ "$script" = check-review.sh ]; then live_shape=regular; fi
        mv "$installed" "$candidate" && mv "$oracle" "$installed" &&
            write_manifest oracle "$live_shape" "$host" || exit 1
        capture oracle "$script" "${argv[@]:1}"
        mv "$installed" "$oracle" && mv "$candidate" "$installed" &&
            write_manifest candidate "$live_shape" "$host" || exit 1
        capture candidate "$script" "${argv[@]:1}"
        compare "$shape/$host $command"
    done
    write_manifest candidate "$shape" "$host" || exit 1
}

export PRDKIT_TODAY=2026-12-06 TZ=UTC
it 'standalone installed commands match origin/main byte for byte'
for shape in regular symlink; do
    for host in github none invalid absent; do
        run_case "$shape" "$host"
    done
done
run_case missing absent
run_case empty absent
run_case dangling absent
run_case nul none
run_case directory absent

it 'a committed symlink cannot provide a selector'
setup_case symlink github 'spec-root: self'
run bash "$installed/check-review.sh" --json "$change"
assert_eq 1 "$STATUS"
assert_contains "$OUTPUT" 'expected a regular file'

it 'a selector still requires valid committed text, syntax and host'
setup_case nul github 'spec-root: self'
# Host selection reads the working file; the selector must come from the trusted commit.
write_manifest candidate regular github || exit 1
run bash "$installed/check-review.sh" --json "$change"
assert_eq 1 "$STATUS"
assert_contains "$OUTPUT" 'Invalid spec-root header'
git restore -- .prdkit/.manifest || exit 1

setup_case regular github 'SPEC-ROOT: self'
run bash "$installed/bounds.sh" --all
assert_eq 2 "$STATUS"
assert_contains "$OUTPUT" 'Invalid spec-root header'

setup_case regular invalid 'spec-root: self'
run bash "$installed/bounds.sh" --all
assert_eq 2 "$STATUS"
assert_contains "$OUTPUT" 'Unsupported Product-Kit host invalid'

finish
