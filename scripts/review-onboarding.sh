#!/usr/bin/env bash
# Read-only onboarding from committed policy; Python owns the plan and readback.

onboarding_policy_io() {
    local dir="$1" action="$2" root="$3"
    shift 3
    source "$dir/common.sh" &&
        source "$dir/spec-lib.sh" &&
        source "$dir/review-policy-lib.sh" &&
        source "$dir/manifest-host-lib.sh" || return 1
    case "$action" in
        objects) spec_objects_local "$root" ;;
        local-ref) spec_local_integration "$root" "$1" ;;
        blob)
            local blob
            blob="$(_spec_regular_blob_at "$root" "$1" "$2")" || return 1
            [ -n "$blob" ] || return 5
            _spec_history_git "$root" cat-file blob "$blob" ;;
        host) install_manifest_host "$1" ;;
        section)
            review_path_config "$root" "$1" "$2" &&
                verify_lf_file "$2/path-config" allow-empty ;;
        fields)
            local at="$1" work="$2" mode="$3"
            : > "$work/path-issuers" || return 1
            review_read_fields "$mode" "$root" "$at" "$work" < "$work/path-section" ||
                { printf '%s\n' "$RC_ERROR" >&2; return 1; }
            printf '%s\n' "$REVIEW_ACCOUNT_FIELDS" ;;
        *) return 1 ;;
    esac
}

if [ "${BASH_SOURCE[0]}" = "$0" ]; then
    dir="$(CDPATH='' cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)" || exit 2
    if [ -f "$dir/review_onboarding.py" ] &&
        python3 -I -B -c 'import sys; sys.exit(sys.version_info < (3, 11))' 2>/dev/null; then
        exec python3 -I -B -X utf8 "$dir/review_onboarding.py" "$BASH" "$@"
    fi
    for option in "$@"; do
        if [ "$option" = --json ]; then
            printf '%s\n' '{"version":1,"plan":null,"plan_sha256":null,"readback":{"state":"invalid","findings":[{"code":"missing-runtime","message":"Install or upgrade Product-Kit and use Python 3.11 or newer."}],"observed":null}}'
            exit 2
        fi
    done
    printf 'INVALID: Install or upgrade Product-Kit and use Python 3.11 or newer.\n'
    exit 2
fi
