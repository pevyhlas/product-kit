#!/usr/bin/env bash
# Product-Kit covers: P6.B-04 R-11
source "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
project="$(make_inited_project --host none)" || exit 1
track_tmp "$project"
cd "$project" || exit 1
helper=.prdkit/scripts/bash/evidence-scope.sh
head=$(git rev-parse HEAD)
printf '%s\n' '{"pilot":{"switch":["old-time","confirmation"],"retry":["once"]},"live":{"switch":["old-time"]}}' > policy
digest=$(python3 -IB -c 'import hashlib;print(hashlib.sha256(open("policy","rb").read()).hexdigest())')
jq -n --arg head "$head" --arg digest "$digest" '
  {observed:"2026-04-01",expires:"2026-05-01",result:"pass",source:"run/2"} as $row |
  {head:$head,scope:"pilot",policy_sha256:$digest,controls:{switch:$row,retry:$row}}' > original
compare() {
    run bash "$helper" policy index --head "$head" --scope "${1:-pilot}" --as-of "${2:-2026-04-01}"
}
it 'one source serves multiple obligations but never approves or crosses context'
cp original index
compare
assert_eq 0 "$STATUS" "$OUTPUT"
assert_eq '["none",2,["old-time","confirmation"],"inspect-source"]' \
    "$(jq -c '[.authority,(.controls|length),.controls[0].obligations,.controls[0].state]' <<<"$OUTPUT")"
for scope in live unlisted; do
    compare "$scope"
    assert_eq 1 "$STATUS" "$scope"
    assert_eq '[]' "$(jq -c .controls <<<"$OUTPUT")"
done
jq '.scope="unlisted"' original > index
compare unlisted
assert_eq 1 "$STATUS" 'matching index cannot define applicability'
assert_eq '[["unknown-scope"],[]]' "$(jq -c '[.gaps,.controls]' <<<"$OUTPUT")"
cp original index
compare pilot 2026-05-01
assert_eq 1 "$STATUS" 'expiry is exclusive'
assert_contains "$OUTPUT" expired
compare pilot 2026-03-31
assert_eq 1 "$STATUS"
assert_contains "$OUTPUT" future
for change in 'del(.controls.retry)' '.controls.retry.result="fail"' '.controls.switch.result="unknown"' \
    '.head="aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa"' '.policy_sha256=("b"*64)'; do
    jq "$change" original > index
    compare
    assert_eq 1 "$STATUS" "$change"
done
it 'malformed or ambiguous proof never yields a partial report'
for change in '.controls.retry.observed="2026-02-29"' '.controls.switch.expires=null' '.scope=["pilot"]' \
    '.controls.switch.result=true' '.controls.retry.source=""'; do
    jq "$change" original > index
    compare
    assert_eq 2 "$STATUS" "$change"
done
cp original index
run bash "$helper" policy index --head "$head" --scope live --scope pilot --as-of 2026-04-03
assert_eq 2 "$STATUS" 'conflicting scopes cannot select a match'
for end in '' $'\r\n'; do
    printf '%s%s' "$(cat original)" "$end" > index
    compare
    assert_eq 2 "$STATUS" 'reject unterminated and CRLF input'
done
cp original index
printf '%s\n' '{"pilot":{"switch":["a"],"switch":["b"]}}' > policy
compare
assert_eq 2 "$STATUS" 'duplicate control'
assert_contains "$OUTPUT" 'duplicate JSON key'
finish
