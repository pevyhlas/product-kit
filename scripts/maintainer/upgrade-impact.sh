#!/usr/bin/env bash
# Read the trusted checkout's release guide, never code from the project being inspected.
set -euo pipefail
export GIT_ALLOW_PROTOCOL='' GIT_NO_LAZY_FETCH=1 GIT_OPTIONAL_LOCKS=0
kit="$(CDPATH='' cd -P "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
source "$kit/scripts/common.sh"
source "$kit/scripts/spec-lib.sh"
source "$kit/scripts/install-lib.sh"
source "$kit/scripts/install-source-lib.sh"
source "$kit/scripts/review-policy-lib.sh"

stop() { echo "Stop: $*" >&2; exit 1; }
usage='Usage: bash scripts/maintainer/upgrade-impact.sh (--from VERSION | --target PROJECT) --to VERSION'
if [[ $# == 1 && $1 == --help ]]; then echo "$usage"; exit; fi
if [[ $# != 4 || $3 != --to || -z $2 || -z $4 ]]; then echo "$usage" >&2; exit 2; fi
to="${4#v}"
project=''
case "$1" in
    --from) from="${2#v}"; profile='release notes only' ;;
    --target)
        project="$(CDPATH='' cd -P -- "$2" && pwd)" || stop 'Cannot read project.'
        manifest="$project/.prdkit/.manifest"
        for marker in .install-lock .install-state; do
            if [[ -e "$project/.prdkit/$marker" || -L "$project/.prdkit/$marker" ]]; then
                stop "$marker present. Check for active writers; recover with the same source before changing pins (docs/customization.md)."
            fi
        done
        if [[ ! -f $manifest || -L $manifest ]] || ! install_manifest_format "$manifest"; then
            stop 'Missing or invalid .prdkit/.manifest; establish the installed version first.'
        fi
        from="$(install_manifest_value "$manifest" version)"
        host="$(install_manifest_host "$manifest")"
        profile="manifest, host: $host"
        ;;
    *) echo "$usage" >&2; exit 2 ;;
esac
version='^[0-9]+\.[0-9]+\.[0-9]+$'
[[ $from =~ $version && $to =~ $version ]] || stop 'Use explicit X.Y.Z releases.'
echo "Product-Kit $from → $to ($profile; read-only)"
if [[ $from == "$to" ]]; then
    echo 'Stay pinned. No release changes.'
    exit 0
fi
case "$from:$to" in
    0.*:3.*|1.*:3.*) stop 'Legacy cutover: complete 1.x first, then use v2.0.0 review migration. Follow CHANGELOG.md before considering 3.x.' ;;
    2.*:3.*) stop 'Settle receipt failures under the old gate first. Follow the 2.2.0 format and 3.0.0 native review cutovers in CHANGELOG.md.' ;;
esac

# The changelog, not a numeric sequence or the rows we happened to find, defines
# the intervening releases. Read newest first and present the steps oldest first.
notes="$kit/CHANGELOG.md"
guide="$kit/docs/upgrade.md"
if ! verify_lf_file "$notes" || ! verify_lf_file "$guide"; then stop 'Cannot read complete release guidance.'; fi
summary="$(LC_ALL=C awk -F ' *[|] *' -v start="$from" -v end="$to" '
    FILENAME == ARGV[1] {
        if (match($0, /^## \[[0-9]+\.[0-9]+\.[0-9]+\]/)) {
            v=substr($0, 5, RLENGTH-5)
            if (v in pos) exit 1
            releases[++n]=v; pos[v]=n
            if (v=="3.8.0") baseline=n
        }
        next
    }
    /^\| [0-9]/ {
        count++
        if (NF!=5 || $3=="" || $4=="" || $2!=releases[baseline-count]) exit 1
        row[$2]=$3 " " $4
    }
    sub(/^\*\*Tested jumps:\*\* /, "") { tested=$0 }
    END {
        if (!baseline || !tested || !(start in pos) || !(end in pos) || pos[start]>baseline || pos[start]<=pos[end]) exit 1
        for (i=pos[start]-1; i>=pos[end]; i--) {
            v=releases[i]
            if (!(v in row)) exit 1
            print v ": " row[v]
        }
        print "Tested jumps: " tested
    }
' "$notes" "$guide")" || stop 'Unknown, reverse or incomplete range. Start at 3.8.0 or later; review intervening CHANGELOG.md sections manually.'
printf '%s\n' "$summary"
if [[ -n $project ]]; then
    config="$project/.prdkit/memory/config.md"
    if [[ -e $config || -L $config ]]; then
        if [[ ! -f $config ]] || ! verify_lf_file "$config"; then
            stop 'Invalid adoption configuration: restore .prdkit/memory/config.md as non-empty LF-terminated text, then preview again.'
        fi
        for key in adoption-pin adoption-manifest-sha256; do
            value="$(install_config_value "$config" "$key")" || stop "Cannot read $key."
            if [[ -n $value ]]; then echo "Local restriction: review $key with the upgrade."; fi
        done
    fi
    findings="$(verify_lines install_findings "$project")" || stop 'Incomplete installation inventory.'
    [[ -z $findings ]] || stop "$findings
Reconcile installed drift against the current pin first."
    if [[ $'\n'$summary == *$'\n3.13.0: '* ]]; then
        if ! rows="$(binding_documents "$project" '' .prdkit/memory/constitution.md --legacy-link)" || [[ -n $rows ]]; then
            stop 'Check the old constitution. Rename a reserved heading to ## Project rules, preserving rules, and merge on the trusted branch under the old kit first. Then preview again.'
        fi
    fi
fi
echo 'No intermediate pin listed. Verify prerequisites on the trusted branch.'
echo "Before applying: inspect v$to scripts/init.sh --check and local overrides. No automatic rollback."
echo 'See docs/upgrade.md for verification and recovery. This is not compatibility proof.'
