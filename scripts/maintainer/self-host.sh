#!/usr/bin/env bash
# Product-Kit developer-mode probe: install candidate H as an ordinary consumer C,
# then verify C with the trusted checker from P (this script's repository).
#
# This is maintainer evidence, not merge/release authority. It never executes an
# H-installed checker for the verdict and delivers no credential to candidate code.
set -euo pipefail

SCRIPT_DIR="$(CDPATH='' cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)"
PK_ROOT="$(CDPATH='' cd "$SCRIPT_DIR/../.." && pwd -P)"
usage='Usage: self-host.sh probe --implementation <source-checkout> --head <40-hex> [--consumer <new-dir>] [--harness LIST] [--host github|none] [--keep] [--json]'

command=''; implementation=''; implementation_head=''; consumer=''; harness='claude,opencode,agents'
host=github; keep=false; json=false
[ "$#" -gt 0 ] || { printf '%s\n' "$usage" >&2; exit 2; }
command="$1"; shift
[ "$command" = probe ] || { printf '%s\n' "$usage" >&2; exit 2; }
while [ "$#" -gt 0 ]; do
    case "$1" in
        --implementation)
            shift; [ -n "${1:-}" ] || { echo '--implementation requires a source checkout' >&2; exit 2; }
            implementation="$1" ;;
        --head)
            shift; [ -n "${1:-}" ] || { echo '--head requires a candidate commit' >&2; exit 2; }
            implementation_head="$1" ;;
        --consumer)
            shift; [ -n "${1:-}" ] || { echo '--consumer requires a new directory path' >&2; exit 2; }
            consumer="$1" ;;
        --harness)
            shift; [ -n "${1:-}" ] || { echo '--harness requires a comma/space list' >&2; exit 2; }
            harness="$1" ;;
        --host)
            shift; [ -n "${1:-}" ] || { echo '--host requires github or none' >&2; exit 2; }
            host="$1" ;;
        --keep) keep=true ;;
        --json) json=true ;;
        --help|-h) printf '%s\n' "$usage"; exit 0 ;;
        *) echo "Unknown option: $1" >&2; exit 2 ;;
    esac
    shift
done

[ -n "$implementation" ] || { echo '--implementation is required' >&2; exit 2; }
[[ "$implementation_head" =~ ^[0-9a-f]{40}$ ]] || { echo '--head must be 40 lowercase hexadecimal characters' >&2; exit 2; }
case "$host" in github|none) ;; *) echo '--host must be github or none' >&2; exit 2 ;; esac
command -v jq >/dev/null 2>&1 || { echo 'self-host.sh needs jq' >&2; exit 2; }

implementation_arg="$implementation"
implementation="$(CDPATH='' cd "$implementation_arg" 2>/dev/null && git rev-parse --show-toplevel 2>/dev/null)" || {
    echo '--implementation is not a Git checkout' >&2; exit 2;
}
[ "$(CDPATH='' cd "$implementation_arg" && pwd -P)" = "$implementation" ] || {
    echo '--implementation must name the physical source root, not a nested or aliased directory' >&2; exit 2;
}
actual_head="$(git -C "$implementation" rev-parse --verify --quiet 'HEAD^{commit}')" || {
    echo 'Cannot read implementation HEAD' >&2; exit 2;
}
[ "$actual_head" = "$implementation_head" ] || {
    echo "Implementation HEAD is $actual_head, expected $implementation_head" >&2; exit 2;
}
git -C "$implementation" rev-parse --verify --quiet "$implementation_head^{commit}" >/dev/null || {
    echo "Implementation commit $implementation_head is absent" >&2; exit 2;
}
[ -z "$(git -C "$implementation" status --porcelain=v1 --untracked-files=all)" ] || {
    echo 'Implementation checkout must be clean, including untracked files' >&2; exit 2;
}
[ "$(git -C "$implementation" ls-tree "$implementation_head" -- .prdkit)" = '' ] || {
    echo 'Implementation is not a Product-Kit source-only checkout: H contains .prdkit/' >&2; exit 2;
}
for source_dir in commands workflows templates scripts tests; do
    [ -d "$implementation/$source_dir" ] || { echo "Implementation lacks source directory $source_dir" >&2; exit 2; }
done

explicit_consumer=false
if [ -n "$consumer" ]; then
    explicit_consumer=true
    [ ! -e "$consumer" ] && [ ! -L "$consumer" ] || { echo '--consumer must name a nonexistent path' >&2; exit 2; }
    mkdir -p "$(dirname "$consumer")" || exit 2
else
    consumer="$(mktemp -d "${TMPDIR:-/tmp}/prdkit-self-host.XXXXXX")" || exit 2
    rmdir "$consumer" || exit 2
fi
run_scratch="$(mktemp -d "${TMPDIR:-/tmp}/prdkit-self-host-run.XXXXXX")" || exit 2
cleanup() {
    rm -rf -- "$run_scratch"
    if ! $explicit_consumer && ! $keep; then rm -rf -- "$consumer"; fi
}
trap cleanup EXIT HUP INT TERM

mkdir -m 700 "$consumer" || exit 2
home="$run_scratch/home"; tmp="$run_scratch/tmp"
mkdir -m 700 "$home" "$tmp" || exit 2

git -C "$consumer" init -q -b main || exit 2
git -C "$consumer" config user.name 'Product-Kit self-host probe' || exit 2
git -C "$consumer" config user.email 'product-kit-self-host@localhost' || exit 2
git -c protocol.file.allow=always -C "$consumer" submodule add -q "$implementation" .product-kit || exit 2
git -C "$consumer/.product-kit" checkout -q --detach "$implementation_head" || exit 2
git -C "$consumer" add .gitmodules .product-kit || exit 2
git -C "$consumer" commit -qm "Pin Product-Kit candidate $implementation_head" || exit 2

candidate_env=(
    /usr/bin/env -i
    PATH=/usr/bin:/bin:/usr/sbin:/sbin
    HOME="$home"
    TMPDIR="$tmp"
    LC_ALL=C
    LANG=C
    GIT_CONFIG_NOSYSTEM=1
    GIT_CONFIG_GLOBAL=/dev/null
    GIT_TERMINAL_PROMPT=0
    GIT_NO_REPLACE_OBJECTS=1
    GIT_NO_LAZY_FETCH=1
)
"${candidate_env[@]}" /bin/bash --noprofile --norc "$consumer/.product-kit/scripts/init.sh" \
    --target "$consumer" --host "$host" --harness "$harness" --copy \
    > "$run_scratch/candidate-install.out" 2> "$run_scratch/candidate-install.err" || {
        echo 'Candidate init.sh failed; no installed checker was trusted for a verdict.' >&2
        cat "$run_scratch/candidate-install.err" >&2
        exit 1
    }
[ -d "$consumer/.prdkit" ] && [ -f "$consumer/.prdkit/.manifest" ] || {
    echo 'Candidate installer produced no complete consumer layout' >&2; exit 1;
}
git -C "$consumer" add -A || exit 2
git -C "$consumer" commit -qm "Install Product-Kit candidate" || exit 2
consumer_head="$(git -C "$consumer" rev-parse HEAD)" || exit 2

adoption="$run_scratch/adoption.json"
verifier="$PK_ROOT/scripts/check-adoption.sh"
if ! /usr/bin/env -i PATH=/usr/bin:/bin:/usr/sbin:/sbin HOME="$home" TMPDIR="$tmp" \
    LC_ALL=C LANG=C GIT_CONFIG_NOSYSTEM=1 GIT_CONFIG_GLOBAL=/dev/null \
    GIT_TERMINAL_PROMPT=0 GIT_NO_REPLACE_OBJECTS=1 GIT_NO_LAZY_FETCH=1 \
    /bin/bash --noprofile --norc "$verifier" \
        --repo "$consumer" --head "$consumer_head" --require-source --json > "$adoption"; then
    echo 'Trusted P rejected the candidate installation evidence.' >&2
    [ ! -s "$adoption" ] || cat "$adoption" >&2
    exit 1
fi
jq -e -s 'length == 1 and .[0].result == "pass" and .[0].source_verification == "verified"
    and (.[0].source_revision == $h) and (.[0].consumer_revision == $c)' \
    --arg h "$implementation_head" --arg c "$consumer_head" "$adoption" >/dev/null || {
    echo 'Trusted adoption result is incomplete or bound to the wrong revisions' >&2; exit 1;
}

if $json; then
    jq -cn --arg trusted "$PK_ROOT" --arg implementation "$implementation_head" \
        --arg consumer "$consumer" --arg consumer_revision "$consumer_head" \
        --arg host "$host" --arg harness "$harness" \
        --slurpfile adoption "$adoption" \
        '{result:"pass", trusted_root:$trusted, candidate_revision:$implementation,
          consumer_root:$consumer, consumer_revision:$consumer_revision, host:$host, harness:$harness,
          adoption:$adoption[0]}'
else
    printf 'Self-development probe PASS\n'
    printf 'Trusted P: %s\n' "$PK_ROOT"
    printf 'Candidate H: %s\n' "$implementation_head"
    printf 'Consumer C: %s at %s\n' "$consumer" "$consumer_head"
    printf 'Host: %s; harnesses: %s\n' "$host" "$harness"
    cat "$adoption"
fi
