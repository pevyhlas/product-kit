#!/usr/bin/env bash
# Literal jq variables and inert command text in fixture expressions.
# shellcheck disable=SC2016
# Product-Kit covers: P6.B-06 P6.I-01 R-04 R-11
source "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
project="$(make_inited_project --host none)" || exit 1
track_tmp "$project"
cd "$project" || exit 1
helper=.prdkit/scripts/bash/dependency-evidence.sh
assert_file "$helper" 'installed offline comparison'
[ -f "$helper" ] || finish
printf '%s\n' '{"scope":"preview","checks":{"export":["icons"],"integration":["icons","font"],"image":["icons"],"simulation":[]}}' > dependencies
sha() { python3 -IB -c 'import hashlib,sys; print(hashlib.sha256(sys.stdin.buffer.read()).hexdigest())'; }
digest="$(sha < dependencies)"
bytes="$(printf 'exported bytes' | sha)"
other="$(printf 'transformed bytes' | sha)"
jq -n --arg digest "$digest" --arg bytes "$bytes" --arg package "$other" --arg rev "$(git rev-parse HEAD)" '
  {producer:"example",revision:$rev,package_sha256:$package,recipe:"recipe@7",tool:"builder@3",
   platform:"linux-x64",output:"export.svg",output_sha256:$bytes,installed:"icons/ok.svg",
   installed_sha256:$bytes,transform:"copy"} as $row |
  {scope:"preview",dependencies_sha256:$digest,artifacts:{icons:$row,font:($row |
    .output="text.ttf" | .installed="font.ttf")}}' > observed || exit 1
compare() {
    jq --arg other "$other" --arg bytes "$bytes" "$1" observed > candidate || exit 1
    run bash "$helper" dependencies observed candidate
    assert_eq "$2" "$STATUS" "$1: $OUTPUT"
}
check() {
    if jq -e "$1" >/dev/null <<< "$OUTPUT"; then _ok "$2"; else _no "$2" "$OUTPUT"; fi
}
it 'only declared dependencies matter, including different names for identical bytes'
compare . 0
check '.authority=="none" and .checks.export.state=="unchanged" and .checks.simulation.state=="independent"' 'equality has no authority'
check '.artifacts.icons.candidate.installed=="icons/ok.svg" and .artifacts.icons.observed.output=="export.svg"' 'both identities retained'
original="$OUTPUT"
compare . 0
assert_eq "$original" "$OUTPUT" 'deterministic'
compare '.artifacts.icons.installed="new-name.svg"' 1
check '.artifacts.icons.changed==["installed"] and .checks.image.state=="refresh"' 'a new installation name matters'
for edit in 'tool="builder@4"' 'recipe="recipe@8"' 'producer="other"' 'package_sha256=$bytes' \
    'revision=("a"*40)' 'platform="macos-arm64"' 'output="other.svg"'; do
    compare ".artifacts.icons.$edit" 1
    check ".artifacts.icons.changed==[\"${edit%%=*}\"] and .checks.integration.affected==[\"icons\"] and
        .checks.export.state==\"refresh\" and .checks.image.state==\"refresh\" and .checks.simulation.state==\"independent\"" 'scoped impact'
done
compare '.artifacts.font.tool="builder@4"' 1
check '.checks.integration.affected==["font"] and .checks.image.state=="unchanged"' 'no propagation to unrelated consumers'

it 'a transformation must connect the observed bytes'
compare '.artifacts.icons.installed_sha256=$other' 1
check '.artifacts.icons.gaps==["candidate:copy-mismatch"] and .checks.export.state=="refresh"' 'divergent installation'
cp candidate divergent
run bash "$helper" dependencies divergent divergent
assert_eq 1 "$STATUS" 'identical invalid claims do not establish correspondence'
compare '.artifacts.icons |= (.installed_sha256=$other | .transform={recipe:"scale@1",input_sha256:$bytes,output_sha256:$other})' 1
check '.artifacts.icons.gaps==[] and (.artifacts.icons.changed|index("transform")!=null)' 'explicit transform'
cp candidate transformed
run bash "$helper" dependencies transformed transformed
assert_eq 0 "$STATUS" 'same transformation and bytes'
check '.checks.integration.state=="unchanged" and .authority=="none"' 'recorded mapping only'
jq '.artifacts.icons.transform.input_sha256=.artifacts.icons.installed_sha256' transformed > broken
run bash "$helper" dependencies broken broken
assert_eq 1 "$STATUS"
check '.artifacts.icons.gaps==["observed:transform-input-mismatch","candidate:transform-input-mismatch"]' 'transform bound on each side'
compare '.artifacts.icons.transform={recipe:"convert",input_sha256:$bytes,output_sha256:$other}' 1
check '.artifacts.icons.gaps==["candidate:transform-output-mismatch"]' 'transform output must match installation'

it 'unknowns survive changes elsewhere'
for edit in 'del(.artifacts.icons.platform)' '.artifacts.icons.installed_sha256=null' \
    'del(.artifacts.icons)' '.artifacts.icons.transform=null' '.artifacts.icons.platform="unknown"'; do
    compare "$edit" 1
    check '.checks.image.state=="unknown" and .checks.simulation.state=="independent" and (.artifacts.icons.gaps|length>0)' 'incomplete identity'
done
compare 'del(.artifacts.font) | .artifacts.icons.tool="new"' 1
check '.checks.integration.affected==["icons"] and .checks.integration.unresolved==["font"]' 'both changed and unknown'
compare '.scope="other"' 1
check '.gaps==["candidate:scope"] and .checks.simulation.state=="unknown"' 'different scope'
compare 'del(.dependencies_sha256)' 1
check '.gaps==["candidate:dependencies_sha256"] and .checks.export.state=="unknown"' 'no pin'
cp observed candidate
jq '.checks.image=null' dependencies > uncertain
run bash "$helper" uncertain observed candidate
assert_eq 1 "$STATUS"
check '.checks.simulation.state=="unknown"' 'new list cannot silently shrink an old observation'
jq --arg pin "$(sha < uncertain)" '.dependencies_sha256=$pin' observed > pinned
run bash "$helper" uncertain pinned pinned
assert_eq 1 "$STATUS"
check '.checks.image.state=="unknown" and .checks.integration.state=="unchanged"' 'unknown mapping differs from explicit independence'

it 'invalid input fails without advice; labels are never commands or files'
for edit in '.artifacts.icons.tool=[]' '.artifacts.icons.package_sha256="short"' \
    '.artifacts.icons.revision="main"' '.extra=true' '.artifacts.icons.transform={cmd:"x"}'; do
    compare "$edit" 2
    assert_not_contains "$OUTPUT" '"authority"' 'no partial report'
done
printf '{"scope":"preview","scope":"preview"}\n' > bad
run bash "$helper" dependencies observed bad
assert_eq 2 "$STATUS" 'duplicate keys'
printf '{}' > bad
run bash "$helper" dependencies observed bad
assert_eq 2 "$STATUS" 'unterminated text'
compare '.artifacts.icons.installed="$(touch surprise)"' 1
if [ -e surprise ]; then _no 'executed metadata'; else _ok 'inert metadata'; fi
before="$(git status --porcelain)"
run bash "$helper" dependencies observed observed
assert_eq "$before" "$(git status --porcelain)" 'unchanged checkout'
assert_eq "$digest" "$(sha < dependencies)" 'unchanged policy'
finish
