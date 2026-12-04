#!/usr/bin/env bash
# Shared installation selector. Source common.sh first.

install_manifest_value() { # file key [optional]
    LC_ALL=C awk -v key="$2" -v optional="${3:-}" '
        BEGIN { prefix = key ": "; spelling = "^[[:space:]]*" key "([[:space:]]|:|=|$)" }
        index($0, prefix) == 1 { count++; value = substr($0, length(prefix)+1); next }
        optional && $0 ~ spelling { bad = 1 }
        END {
            if (optional && !bad && !count) exit 0
            if (bad || count != 1 || value == "") exit 1
            print value
        }' "$1"
}

install_host_validate() {
    case "$1" in github|none) return 0 ;; esac
    printf 'Unsupported Product-Kit host %q. Supported values: none, github. To request another adapter: https://github.com/pevyhlas/product-kit/issues\n' "$1" >&2
    return 1
}

install_manifest_host() { # manifest path; missing is the legacy GitHub install
    local host
    if [ ! -e "$1" ] && [ ! -L "$1" ]; then
        printf 'github\n'
        return 0
    fi
    if ! [ -f "$1" ] || ! review_file_without_nul "$1" ||
        ! host="$(install_manifest_value "$1" host optional)"; then
        install_host_validate 'invalid host header'
        return 1
    fi
    if [ -n "$host" ] && ! verify_lf_file "$1"; then
        install_host_validate 'invalid host header'
        return 1
    fi
    install_host_validate "${host:-github}" && printf '%s\n' "${host:-github}"
}
