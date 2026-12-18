#!/usr/bin/env bash
# Trusted config/range refusals and path evidence through the installed entry point.
# shellcheck disable=SC2016 # JSON, Markdown and generated wrapper text are literal.
source "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
project="$(make_inited_project)"; track_tmp "$project"; cd "$project" || exit 1
bin=.prdkit/scripts/bash
config=.prdkit/memory/config.md
registry=.prdkit/memory/agents.md
ref=refs/remotes/origin/main
id=001-policy
record="specs/changes/$id.md"
base_lenses='- review-lenses: code=bot:1001, design=user:1004'
default='{"paths":[{"glob":"**","min_tier":"T0"}]}'
policy() {
    printf '%s\n' '## Configuration' '- review-host: github' '- review-owner: user:1003' \
        "$base_lenses" "$@" | trusted_edit "$ref" "$config"
}
gate() { run bash "$bin/check-review.sh" --json "$@" "$id"; }
problem() {
    assert_eq 1 "$STATUS" "$OUTPUT"
    assert_eq "$1" "$(jq -r '.review_path_policy.status' <<< "$OUTPUT")"
    assert_contains "$OUTPUT" "$2"
}
printf '\n## Review registry\n| Identity | Role |\n|---|---|\n| code | reviewer |\n| design | reviewer |\n' >> "$registry"
git add -A && git commit -qm base || exit 1
base="$(git rev-parse HEAD)"
git update-ref "$ref" "$base"; git symbolic-ref refs/remotes/origin/HEAD "$ref"
git checkout -qb "$id"
mkdir -p specs/changes docs
printf '**Tier**: T1\n' > "$record"
printf 'docs\n' > docs/note
git add -A && git commit -qm change || exit 1
head="$(git rev-parse HEAD)"
use_gh_stub

it 'trusted opt-in raises a T1 declaration to T3 and exposes post-lift obligations in a preview'
policy '- review-path-policy: {"paths":[{"glob":"**","min_tier":"T0"},{"glob":"docs/**","min_tier":"T3","require":["code"]}],"tiers":{"T3":["code"]}}'
gate
assert_eq 3 "$STATUS" "$OUTPUT"
assert_eq '["preview","none","T3","T1","T3","T3"]' \
    "$(jq -c '[.result,.authority,.tier,.review_path_policy| if type=="object" then .declared_tier,.effective_tier,.floor.tier else . end]' <<< "$OUTPUT")"
assert_eq '[{"kind":"path","glob":"docs/**","path":"docs/note"},{"kind":"tier","tier":"T3"}]' \
    "$(jq -c '.review_path_policy.required_lenses[]|select(.lens=="code")|.reasons' <<< "$OUTPUT")"
assert_eq 'code:not-checked design:not-checked' \
    "$(jq -r '[.review_path_policy.required_lenses[]|"\(.lens):\(.state)"]|join(" ")' <<< "$OUTPUT")"
assert_eq '' "$(cat "$GH_STUB_DIR/requests")"

it 'an unresolved floor or missing record cannot advertise a lower tier or waive the owner'
policy '- review-path-policy: {"paths":[{"glob":"**","min_tier":"T3","require":["unknown"]}]}'
gate; problem invalid 'unknown'
assert_eq '[null,null,null,null,"unproven"]' "$(jq -c '[.review_path_policy.effective_tier,
    .review_tier.tier,.review_tier.required_lenses,.review_tier.owner_approval_required,.owner_decision.status]' <<< "$OUTPUT")"
policy
run bash "$bin/check-review.sh" --json 022-missing
assert_eq 1 "$STATUS" "$OUTPUT"
assert_eq '[null,null,null,"unproven"]' "$(jq -c '[.review_tier.tier,.review_tier.required_lenses,
    .review_tier.owner_approval_required,.owner_decision.status]' <<< "$OUTPUT")"

it 'matching paths and a tied legacy record floor are all reported'
policy '- review-path-policy: {"paths":[{"glob":"**","min_tier":"T0"},{"glob":"docs/**","min_tier":"T1"},{"glob":"docs/note","min_tier":"T1"}]}'
gate; assert_eq 3 "$STATUS" "$OUTPUT"
assert_eq '["T1",["record","path","path"],["docs/**","docs/note"]]' "$(jq -c \
    '.review_path_policy.floor|[.tier,[.sources[].kind],[.sources[]|select(.kind=="path")|.glob]]' <<< "$OUTPUT")"

it 'an unreadable trusted tier takes precedence over a lower path floor and keeps its warning'
trusted_before="$(git rev-parse "$ref")"
printf '**Tier**: unknown\n' | trusted_edit "$ref" "$record"
policy '- review-path-policy: {"paths":[{"glob":"**","min_tier":"T0"},{"glob":"docs/**","min_tier":"T2"}]}'
gate
assert_eq "[1,\"T3\",[\"The record at the trusted base (origin/main) names no readable tier ($record); floor raised to T3\"],\"T3\",{\"tier\":\"T3\",\"sources\":[{\"kind\":\"record\",\"detail\":\"the trusted base (origin/main) ($record)\"}]}]" \
    "$(jq -c --argjson exit "$STATUS" '[$exit,.tier,.warnings,.review_path_policy.effective_tier,.review_path_policy.floor]' <<< "$OUTPUT")"
git update-ref "$ref" "$trusted_before"

it 'only the target supplies the merge base; candidate and working config do not select policy'
git branch integration "$base"
git checkout -q integration
printf 'target\n' > target-only
git add target-only && git commit -qm import || exit 1
git update-ref refs/remotes/origin/integration HEAD
git checkout -q "$id" && git merge -q --no-edit integration || exit 1
printf '%s\n' '## Configuration' "- review-path-policy: $default" > "$config"
git add "$config" && git commit -qm 'candidate config uses a lower floor' || exit 1
printf 'working branch fixture\n' > "$config"
policy '- review-integration-branches: origin/integration' \
    '- review-path-policy: {"paths":[{"glob":"**","min_tier":"T0"},{"glob":"target-only","min_tier":"T3"},{"glob":"docs/**","min_tier":"T2"}]}'
gate --base origin/integration
assert_eq 3 "$STATUS" "$OUTPUT"
assert_eq '["T2",[{"kind":"path","glob":"docs/**","path":"docs/note"}]]' \
    "$(jq -c '[.tier,.review_path_policy.floor.sources]' <<< "$OUTPUT")"
git show "HEAD:$config" > "$config"
git checkout -q --detach "$head"

it 'coverage names every uncovered path, even when a require-only row matches it'
policy "- review-path-policy: {\"paths\":[{\"glob\":\"$record\",\"min_tier\":\"T0\"},{\"glob\":\"docs/**\",\"require\":[\"code\"]}]}"
gate; problem invalid 'docs/note'
assert_eq '["uncovered-path","docs/note",null,null]' "$(jq -c \
    '.review_path_policy | [.errors[0].code,.errors[0].path,.floor,.effective_tier]' <<< "$OUTPUT")"
assert_contains "$OUTPUT" 'must match a floor-bearing row'

it 'path evidence is byte-ordered and text is line-safe'
blob="$(git rev-parse HEAD:docs/note)"
printf '100644 %s\t%s\000' "$blob" $'docs/z\nline' "$blob" $'docs/z\377line' |
    git update-index -z --index-info || exit 1
git commit -qm 'unusual byte paths'
policy '- review-path-policy: {"paths":[{"glob":"**","min_tier":"T0"},{"glob":"docs/z?line","min_tier":"T2"}]}'
gate; assert_eq 3 "$STATUS" "$OUTPUT"
assert_eq '[{"kind":"path","glob":"docs/z?line","path":"docs/z\nline"},{"kind":"path","glob":"docs/z?line","path":"docs/z\\udcffline","path_bytes_hex":"646f63732f7aff6c696e65"}]' \
    "$(jq -c '.review_path_policy.floor.sources' <<< "$OUTPUT")"
run bash "$bin/check-review.sh" "$id"
assert_eq 3 "$STATUS"
assert_eq 1 "$(grep -c 'Review path policy: floor T2;' <<< "$OUTPUT")"
assert_not_contains "$OUTPUT" $'docs/z\nline'
git checkout -q --detach "$head"

it 'both ends of a rename from the target can require different lenses'
git checkout -q --detach "$base"
mkdir -p docs
printf 'original\n' > docs/old
git add docs/old && git commit -qm 'target contains old path' || exit 1
git update-ref "$ref" HEAD
policy '- review-path-policy: {"paths":[{"glob":"**","min_tier":"T0"},{"glob":"docs/old","min_tier":"T2","require":["code"]},{"glob":"docs/new","require":["design"]}]}'
git mv docs/old docs/new
mkdir -p specs/changes
printf '**Tier**: T1\n' > "$record"
git add "$record" && git commit -qm 'rename into a second policy path' || exit 1
gate
assert_eq 3 "$STATUS" "$OUTPUT"
assert_eq '["none","T2",[["code","docs/old","not-checked"],["design","docs/new","not-checked"]]]' "$(jq -c \
    '[.authority,.tier,[.review_path_policy.required_lenses[]|[.lens,.reasons[0].path,.state]]]' <<< "$OUTPUT")"
git checkout -q --detach "$head"
git update-ref "$ref" "$base"

it 'attempted keys cannot hide behind Markdown, bad framing or malformed sections'
for key in '-review-path-policy:' '-  REVIEW-PATH-POLICY:' $'-\treview-path-policy:' \
    $'- review-path-policy\302\240:' $'- review-path-policy\342\200\257:' \
    '- `review-path-policy`:' '* **review-path-policy** =' '+ _review-path-policy_=' '1. review-path-policy' \
    '- review-path-policy'; do
    case "$key" in *:|*=) policy "$key $default" ;; *) policy "$key" ;; esac
    gate; problem invalid 'expected - review-path-policy:'
    assert_contains "$OUTPUT" 'config.md line 5'
done
policy "- review-path-policy: $default" "- review-path-policy: $default"
gate; problem invalid 'config.md lines 5 and 6'
policy '## Meaning' '## Configuration' "- review-path-policy: $default"
gate; problem invalid 'Duplicate Configuration headings'
policy '```text' '## Example' '```' "- review-path-policy: $default"
gate; problem invalid 'comments and fenced blocks'
printf '%s\n' 'Configuration' '-------------' "- review-path-policy: $default" | trusted_edit "$ref" "$config"
gate; problem invalid 'underlined headings'
for ending in crlf nul no-lf; do
    {
        printf '%s\n' '## Configuration'
        case "$ending" in
            crlf) printf '%s\r\n' "- review-path-policy: $default" ;;
            nul) printf '%s\000%s\n' '- review-path-' "policy: $default" ;;
            no-lf) printf '%s' "- review-path-policy: $default" ;;
        esac
    } | trusted_edit "$ref" "$config"
    gate; problem invalid 'NUL-free, CR-free, LF-terminated'
done
policy "- review-path-policy:"; gate; problem invalid 'expected - review-path-policy:'
policy '- review-path-policy: {' ' "paths": []}'; gate; problem invalid 'one-line UTF-8 JSON object'
policy 'The review-path-policy: label is optional.' '- review-path-policy is optional.' \
    '## Meaning' "- review-path-policy: $default"
gate; assert_eq 3 "$STATUS" "$OUTPUT"; assert_not_contains "$OUTPUT" '"review_path_policy"'
policy '- review-path-policy: {"paths":[{"glob":"**","min_tier":"T0"},{"glob":"review-lenses: x","min_tier":"T3"}]}'
gate; assert_eq 3 "$STATUS" 'JSON value is not a legacy Markdown key'

it 'unused rules and missing inputs still refuse before checking approvals'
policy '- review-path-policy: {"paths":[{"glob":"**","min_tier":"T0"}],"tiers":{"T3":["unmapped"]}}'
gate; problem invalid 'tiers.T3[0]'
policy "- review-path-policy: $default"
mv "$bin/review_path_policy.py" "$bin/review_path_policy.hidden"
gate; problem unavailable 'use Python 3.11 or newer'
mv "$bin/review_path_policy.hidden" "$bin/review_path_policy.py"
runtime="$(mktemp -d)"; track_tmp "$runtime"
printf '#!/bin/sh\nexit 1\n' > "$runtime/python3"; chmod +x "$runtime/python3"
PATH="$runtime:$PATH" gate; problem unavailable 'use Python 3.11 or newer'
registry_blob="$(git rev-parse "$ref:$registry")"
object="$(git rev-parse --git-path "objects/${registry_blob:0:2}/${registry_blob:2}")"
mv "$object" "$runtime/registry" || exit 1
gate; problem unavailable 'Cannot read trusted review-lenses registry'
mv "$runtime/registry" "$object" || exit 1
config_blob="$(git rev-parse "$ref:$config")"
object="$(git rev-parse --git-path "objects/${config_blob:0:2}/${config_blob:2}")"
mv "$object" "$runtime/config" || exit 1
gate; assert_eq 1 "$STATUS"; assert_contains "$OUTPUT" 'Cannot read trusted review policy'
mv "$runtime/config" "$object" || exit 1
tip="$(git rev-parse "$ref")"
git checkout -q --detach "$tip"
rm "$registry"; ln -s config.md "$registry"
git add "$registry" && git commit -qm 'nonregular trusted registry' || exit 1
git update-ref "$ref" HEAD
git checkout -q --detach "$head"
gate; problem unavailable 'Cannot read trusted review-lenses registry'
git update-ref "$ref" "$tip"

it 'incomplete, untrusted or ambiguous range yields no partial path evidence'
shallow="$(git rev-parse --git-path shallow)"
printf '%s\n' "$head" > "$shallow"
gate; problem unavailable 'single trusted merge base'
rm "$shallow"
gate --base "$base"; problem unavailable 'not a trusted integration branch'
policy '- review-integration-branches: origin/integration' "- review-path-policy: $default"
tree="$(git rev-parse "$base^{tree}")"
head_tree="$(git rev-parse "$head^{tree}")"
a="$(git commit-tree "$tree" -p "$base" -m side-a)"
b="$(git commit-tree "$tree" -p "$base" -m side-b)"
h="$(git commit-tree "$head_tree" -p "$a" -p "$b" -m head-merge)"
t="$(git commit-tree "$tree" -p "$b" -p "$a" -m target-merge)"
git update-ref refs/remotes/origin/integration "$t"
gate --base origin/integration --head "$h"; problem unavailable 'multiple merge bases'
assert_eq '[null,null,[]]' "$(jq -c '.review_path_policy|[.floor,.effective_tier,.required_lenses]' <<< "$OUTPUT")"

it 'the glob oracle and path inventory use independent fixtures'
run python3 -I -B -X utf8 "$TESTS_DIR/review-path-policy-fixtures.py" "$project/$bin"
assert_eq 0 "$STATUS" "$OUTPUT"
finish
