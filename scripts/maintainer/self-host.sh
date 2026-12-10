#!/usr/bin/env bash
# Product-Kit developer-mode probe: install candidate H as an ordinary consumer C,
# then verify C with the trusted checker from P (this script's repository).
#
# This compatibility probe runs a candidate under review as the maintainer.
# It is not a sandbox or merge/release authority. H's installed checker is never
# executed for the verdict.
set -euo pipefail

SCRIPT_DIR="$(CDPATH='' cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)"
PK_ROOT="$(CDPATH='' cd "$SCRIPT_DIR/../.." && pwd -P)"
usage='Usage: self-host.sh probe --implementation <source-checkout> --head <40-hex> [--consumer <new-dir>] [--harness LIST] [--host github|none] [--keep] [--json]
Compatibility probe for a candidate under review. Runs its installer as the maintainer; not a sandbox.
The probe never executes the candidate-installed checker for the verdict.'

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

# Compare harness selections as a set. As in init.sh, all expands to every
# supported harness and codex implies agents.
requested_harnesses="$(jq -cn --arg harness "$harness" '
    [$harness | splits("[, \\t\\n]+") | select(length > 0)] as $names
    | ["agents", "claude", "codex", "opencode"] as $supported
    | if ($names | length) == 0 or ($names - ($supported + ["all"]) | length) > 0 then
          error("--harness must name one or more of claude, opencode, codex, agents, all")
      elif ($names | index("all")) != null then $supported
      elif ($names | index("codex")) != null then ($names + ["agents"] | unique)
      else ($names | unique)
      end')" || exit 2

temp_root="$(CDPATH='' cd "${TMPDIR:-/tmp}" && pwd -P)" || exit 2
run_scratch="$(mktemp -d "$temp_root/prdkit-self-host-run.XXXXXX")" || exit 2
temporary_consumer=''
cleanup() {
    rm -rf -- "$run_scratch"
    if [ -n "$temporary_consumer" ] && ! $keep; then rm -rf -- "$temporary_consumer"; fi
}
trap cleanup EXIT
trap 'exit 1' HUP INT TERM
home="$run_scratch/home"; tmp="$run_scratch/tmp"
mkdir -m 700 "$home" "$tmp" || exit 2

probe_env=(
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
    GIT_ALLOW_PROTOCOL=file
)
probe_git() {
    "${probe_env[@]}" git -c core.hooksPath=/dev/null -c core.fsmonitor=false \
        -c credential.helper= "$@"
}

implementation="$(CDPATH='' cd "$implementation" 2>/dev/null && pwd -P)" || {
    echo '--implementation is not an accessible directory' >&2; exit 2;
}
implementation_root="$(probe_git -C "$implementation" rev-parse --show-toplevel 2>/dev/null)" || {
    echo '--implementation is not a Git checkout' >&2; exit 2;
}
[ "$implementation" = "$implementation_root" ] || {
    echo '--implementation must name the source checkout root, not a nested directory' >&2; exit 2;
}
actual_head="$(probe_git -C "$implementation" rev-parse --verify --quiet 'HEAD^{commit}')" || {
    echo 'Cannot read implementation HEAD' >&2; exit 2;
}
[ "$actual_head" = "$implementation_head" ] || {
    echo "Implementation HEAD is $actual_head, expected $implementation_head" >&2; exit 2;
}
implementation_status="$(probe_git -C "$implementation" status --porcelain=v1 --untracked-files=all)" || {
    echo 'Cannot read implementation checkout status' >&2; exit 2;
}
[ -z "$implementation_status" ] || {
    echo 'Implementation checkout must be clean, including untracked files' >&2; exit 2;
}
installed_tree="$(probe_git -C "$implementation" ls-tree "$implementation_head" -- .prdkit)" || {
    echo 'Cannot inspect H for a committed .prdkit' >&2; exit 2;
}
[ -z "$installed_tree" ] || {
    echo 'Implementation is not a Product-Kit source-only checkout: H contains .prdkit' >&2; exit 2;
}
installer_entry="$(probe_git -C "$implementation" ls-tree "$implementation_head" -- scripts/init.sh)" || {
    echo 'Cannot read the committed scripts/init.sh entry in H' >&2; exit 2;
}
case "$installer_entry" in
    100644\ blob\ *|100755\ blob\ *) ;;
    *) echo 'H must commit scripts/init.sh as a regular file' >&2; exit 2 ;;
esac
for source_dir in commands workflows templates scripts tests; do
    [ -d "$implementation/$source_dir" ] || { echo "Implementation lacks source directory $source_dir" >&2; exit 2; }
done

if [ -n "$consumer" ]; then
    [ ! -e "$consumer" ] && [ ! -L "$consumer" ] || { echo '--consumer must name a nonexistent path' >&2; exit 2; }
    mkdir -p "$(dirname "$consumer")" || exit 2
    mkdir -m 700 "$consumer" || exit 2
else
    temporary_consumer="$(mktemp -d "$temp_root/prdkit-self-host.XXXXXX")" || exit 2
    consumer="$temporary_consumer"
fi
consumer_root="$(CDPATH='' cd "$consumer" && pwd -P)" || exit 2

probe_git -C "$consumer_root" init -q -b main --template= || exit 2
probe_git -C "$consumer_root" config user.name 'Product-Kit self-host probe' || exit 2
probe_git -C "$consumer_root" config user.email 'product-kit-self-host@localhost' || exit 2
# Clone explicitly so no templates are copied. Submodule add registers this checkout.
probe_git clone -q --no-checkout --no-hardlinks --template= -- "$implementation" "$consumer_root/.product-kit" || exit 2
probe_git -C "$consumer_root/.product-kit" checkout -q --detach "$implementation_head" || exit 2
{
    probe_git -C "$consumer_root" submodule add -q -- "$implementation" .product-kit &&
        probe_git -C "$consumer_root" submodule absorbgitdirs -- .product-kit
} > "$run_scratch/submodule.log" 2>&1 || {
    cat "$run_scratch/submodule.log" >&2; exit 2;
}
probe_git -C "$consumer_root" commit -qm "Pin Product-Kit candidate $implementation_head" || exit 2

(
    CDPATH='' cd "$consumer_root/.product-kit" &&
        "${probe_env[@]}" /bin/bash --noprofile --norc scripts/init.sh \
            --target "$consumer_root" --host "$host" --harness "$harness" --copy
) > "$run_scratch/candidate-install.out" 2> "$run_scratch/candidate-install.err" || {
    echo 'Candidate init.sh failed' >&2
    cat "$run_scratch/candidate-install.err" >&2
    exit 1
}
[ -d "$consumer_root/.prdkit" ] && [ -f "$consumer_root/.prdkit/.manifest" ] || {
    echo 'Candidate installer produced no complete consumer layout' >&2; exit 1;
}
probe_git -C "$consumer_root" add -A || exit 2
probe_git -C "$consumer_root" commit -qm "Install Product-Kit candidate" || exit 2
consumer_head="$(probe_git -C "$consumer_root" rev-parse --verify 'HEAD^{commit}')" || {
    echo 'Cannot read final consumer commit' >&2; exit 2;
}
final_gitlink="$(probe_git -C "$consumer_root" ls-tree "$consumer_head" -- .product-kit)" || {
    echo 'Cannot read .product-kit from the final consumer commit' >&2; exit 2;
}
[ "$final_gitlink" = "160000 commit $implementation_head"$'\t.product-kit' ] || {
    echo "Final consumer commit must pin .product-kit as a gitlink to $implementation_head" >&2; exit 1;
}

adoption="$run_scratch/adoption.json"
verifier="$PK_ROOT/scripts/check-adoption.sh"
if ! "${probe_env[@]}" /bin/bash --noprofile --norc "$verifier" \
    --repo "$consumer_root" --head "$consumer_head" --require-source --json > "$adoption"; then
    echo 'Trusted P rejected the candidate installation evidence.' >&2
    [ ! -s "$adoption" ] || cat "$adoption" >&2
    exit 1
fi
jq -e -s 'length == 1 and .[0].result == "pass" and .[0].source_verification == "verified"
    and (.[0].source_revision == $h) and (.[0].consumer_revision == $c)' \
    --arg h "$implementation_head" --arg c "$consumer_head" "$adoption" >/dev/null || {
    echo 'Trusted adoption result is incomplete or bound to the wrong revisions' >&2; exit 1;
}
jq -e --arg host "$host" --argjson harnesses "$requested_harnesses" \
    '.host == $host and (.harnesses | sort) == $harnesses and .mode == "copy"' "$adoption" >/dev/null || {
    echo "Trusted adoption profile mismatch: expected host $host, harnesses $requested_harnesses, mode copy" >&2
    jq -c '{host, harnesses, mode}' "$adoption" >&2
    exit 1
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
