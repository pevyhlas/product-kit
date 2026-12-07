#!/usr/bin/env bash
source "$(dirname "${BASH_SOURCE[0]}")/lib.sh"

PROJ="$(make_inited_project --host none)"; track_tmp "$PROJ"
[ -f "$PROJ/.prdkit/.manifest" ] || exit 1
fill_seeded_policy "$PROJ" || exit 1
it "generated decision delivery, layer floors and progress agree with the fixture model"
run python3 -B "$TESTS_DIR/decision-delivery-oracle.py" "$PROJ" "$_SCRATCH_CWD"
if [ "$STATUS" -eq 0 ]; then
    _ok "$_CURRENT ($OUTPUT)"
else
    _no "$_CURRENT" "$OUTPUT"
fi
finish
