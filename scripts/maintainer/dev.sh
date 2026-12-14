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

case "${1:-}" in
    read-spec|status|doctor|bounds|new-change|build-review-package|check-review|close-change) dev_command=$1 ;;
    *) refuse_dev "usage: bash scripts/maintainer/dev.sh {read-spec|status|doctor|bounds|new-change|build-review-package|check-review|close-change} [arguments]" ;;
esac
shift
if [[ "$dev_command" == check-review || "$dev_command" == close-change ]]; then
    for arg in "$@"; do
        case "$arg" in --repo|--pr) refuse_dev "source review checks local structure only" ;; esac
    done
fi
export GIT_NO_REPLACE_OBJECTS=1 GIT_NO_LAZY_FETCH=1 GIT_ALLOW_PROTOCOL=""
# Source in this process: no inherited environment switch can select this mode.
readonly dev_root dev_command
# shellcheck disable=SC1090 # command names are enumerated above
source "$dev_root/scripts/$dev_command.sh" "$@"
