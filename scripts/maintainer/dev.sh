#!/usr/bin/env bash
# Local source development only. This entry point is not installed.
#
# Invariants:
# Use the current standalone worktree's own assets, never a consumer's installation.
# Review checks here are local structure checks; they cannot authorize a merge.
#
# Threat model:
# Catch wrong working directories, submodule invocations and mixed layouts. As with
# running the test suite, use only a checkout whose scripts you trust to run locally.
set -euo pipefail

refuse_dev() { echo "dev.sh: $*" >&2; exit 2; }
dev_root="$(CDPATH='' cd -P "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
[[ "$(pwd -P)" == "$dev_root" && "$(git rev-parse --show-toplevel)" == "$dev_root" ]] ||
    refuse_dev "run from the Product-Kit source worktree root"
superproject="$(git rev-parse --show-superproject-working-tree)" || exit 2
[[ -z "$superproject" && "${dev_root##*/}" != .product-kit ]] ||
    refuse_dev "do not run inside a consumer's submodule"
[[ ! -L .prdkit && ! -e .product-kit && ! -L .product-kit ]] || refuse_dev "mixed source and consumer layout"
if [[ -e .prdkit && ( ! -d .prdkit || ! -r .prdkit || ! -x .prdkit ) ]]; then
    refuse_dev "cannot inventory .prdkit"
fi
shopt -s nullglob dotglob
for node in .prdkit/*; do
    case "$node" in
        .prdkit/history|.prdkit/cache) [[ -d "$node" && ! -L "$node" ]] || refuse_dev "invalid $node" ;;
        *) refuse_dev "unexpected installation path: $node" ;;
    esac
done
shopt -u nullglob dotglob
for node in scripts scripts/maintainer commands workflows templates memory tests; do
    [[ -d "$node" && ! -L "$node" ]] || refuse_dev "expected source directory: $node"
done
for node in scripts/maintainer/dev.sh scripts/init.sh memory/constitution.md \
    workflows/protocol.md workflows/change.md workflows/review.md templates/change-template.md scripts/outcome-checkpoint.md; do
    [[ -f "$node" && ! -L "$node" ]] || refuse_dev "expected source file: $node"
done
[[ ! -L specs && ! -L specs/changes && ! -L .worktrees ]] || refuse_dev "symlinked spec or worktree directory"

export GIT_NO_REPLACE_OBJECTS=1 GIT_NO_LAZY_FETCH=1 GIT_ALLOW_PROTOCOL=""
case "${1:-}" in
    binding-policies)
        [[ $# == 1 ]] || refuse_dev "binding-policies takes no arguments"
        source "$dev_root/scripts/spec-lib.sh"
        source "$dev_root/scripts/review-policy-lib.sh"
        binding_documents "$dev_root" '' memory/constitution.md
        exit ;;
    read-spec|status|doctor|bounds|new-change|build-review-package|check-review|close-change) dev_command=$1 ;;
    *) refuse_dev "usage: bash scripts/maintainer/dev.sh {read-spec|status|doctor|bounds|binding-policies|new-change|build-review-package|check-review|close-change} [arguments]" ;;
esac
shift
if [[ "$dev_command" == check-review || "$dev_command" == close-change ]]; then
    for arg in "$@"; do
        case "$arg" in --repo|--pr|--base) refuse_dev "source review checks local structure against the local default only" ;; esac
    done
fi
# Called by allocation, review and packaging at their own pinned integration
# revision. Refuse settings the source workflow cannot enforce. Never read a
# proposed configuration as the policy for its own change.
dev_policy_blob() (
    local blob file
    blob="$(_spec_regular_blob_at "$dev_root" "$1" memory/config.md)" || return 1
    [ -n "$blob" ] || return 0
    file="$(mktemp)" || return 1
    trap 'rm -f "$file"' EXIT
    if ! _spec_history_git "$dev_root" cat-file blob "$blob" > "$file" ||
        ! verify_lf_file "$file" ||
        ! LC_ALL=C awk '
            /^$/ { next }
            /^## Configuration$/ && !section { section=1; next }
            section && /^- change-code-length: [2-6]$/ && !code++ { next }
            section && /^- review-layer-floors: (on|off)$/ && !layers++ { next }
            section && /^- review-t0-paths: [^[:space:]]/ && !paths++ { next }
            { exit 1 }
            END { if (!section) exit 1 }
        ' "$file"; then
            echo "Unsupported or malformed source policy in memory/config.md at $1; see docs/self-hosting.md" >&2
            return 1
    fi
    printf '%s\n' "$blob"
)
# Source in this process: no inherited environment switch can select this mode.
readonly dev_root dev_command
# shellcheck disable=SC1090 # command names are enumerated above
source "$dev_root/scripts/$dev_command.sh" "$@"
