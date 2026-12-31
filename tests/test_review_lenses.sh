#!/usr/bin/env bash
# Exercise the installed gate with committed policy and real native-review fixtures.
# shellcheck disable=SC2016 # Backticks in Markdown fixture text are literal.
source "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
project="$(make_inited_project)"; track_tmp "$project"; cd "$project" || exit 1
registry=.prdkit/memory/agents.md
config=.prdkit/memory/config.md
record=specs/changes/001-reviewed.md
ref=refs/remotes/origin/main
cat >> "$registry" <<'EOF'

## Review registry
| Identity | Role |
|---|---|
| code | reviewer |
| design | reviewer |
| code-reader | reviewer |
| design-reader | reviewer |
| 1000 | reviewer |
| 9007199254740992 | reviewer |
| implementation | maker |
| duplicate | reviewer |
| duplicate | reviewer |
| dual | reviewer |
| dual | maker |
| unclear | undecided |
<!--
| hidden | reviewer |
-->
```
| fenced | reviewer |
```
EOF
git add .; git commit -qm baseline
base="$(git rev-parse HEAD)"
git update-ref "$ref" "$base"; git symbolic-ref refs/remotes/origin/HEAD "$ref"
use_gh_stub
policy() {
    { printf '%s\n' '## Configuration' '- review-host: github' '- review-owner: user:1003' "$@"; } |
        trusted_edit "$ref" "$config"
}
tier() {
    git checkout -q --detach "$base"
    mkdir -p specs/changes
    printf '**Tier**: %s\n' "$1" > "$record"
    git add .; git commit -qm "$1 record"
    head="$(git rev-parse HEAD)"; fx_pr 7 "$head"
    printf '[]\n' > "$GH_STUB_DIR/reviews/7.json"
}
gate() { run bash .prdkit/scripts/bash/check-review.sh --json --pr https://github.com/owner/repo/pull/7 001-reviewed; }
unresolved_policy() {
    assert_eq '["unknown",null]' "$(jq -c '.approval_obligations|[.coverage,.items]' <<< "$OUTPUT")" "$OUTPUT"
    assert_eq true "$(jq '.review_tier=={tier:null,required_lenses:null,owner_approval_required:null} and
        .owner_decision=={advisory:true,status:"unproven",reason:"unresolved-review-tier"}' <<< "$OUTPUT")" "$OUTPUT"
}
review() { fx_review 7 'Review.' "{\"state\":\"$1\",\"author\":{\"databaseId\":$2}}"; }
separate='- review-lenses: code=bot:1001, design=user:1004|user:1006'
it 'skipped decision checks cannot rule out design and owner approval on an L2 edit'
policy "$separate" '- review-layer-floors: on'
for executable in none "$record" .prdkit/history/log.md .prdkit/history/log/001-reviewed.md; do
    tier T1
    mkdir -p specs/parts .prdkit/history/log
    printf 'Changed part\n' > specs/parts/p1-sample.md
    if [ "$executable" != none ]; then
        if [ "$executable" != "$record" ]; then
            printf '%s\n' '- 2026-01-02 001-reviewed: Sample' > "$executable"
        fi
        chmod +x "$executable" && git add -f "$executable" || exit 1
    fi
    git add specs/parts && git commit -qm "L2 edit; executable: $executable" || exit 1
    head="$(git rev-parse HEAD)"; fx_pr 7 "$head"
    gate
    assert_eq 1 "$STATUS" "$OUTPUT"
    if [ "$executable" = none ]; then
        assert_eq true "$(jq '.decision_delivery.reason=="link-required" and
            .review_tier=={tier:"T3",required_lenses:["design"],owner_approval_required:true}' <<< "$OUTPUT")" "$OUTPUT"
    else
        assert_contains "$OUTPUT" "$executable must stay a regular, non-executable file"
        assert_eq '["T1",false]' "$(jq -c '[.tier,has("decision_delivery")]' <<< "$OUTPUT")" "$OUTPUT"
        unresolved_policy
    fi
done

# Product-Kit covers: P3.B-04, P5.I-01
it 'T0 needs no area approval; T1 needs any mapped non-author publisher'
policy "$separate"
tier T0; gate; assert_eq 0 "$STATUS" "$OUTPUT"
assert_eq '["complete",[]]' "$(jq -c '.approval_obligations|[.coverage,.items]' <<< "$OUTPUT")"
tier T1; review APPROVED 1009; gate; assert_eq 1 "$STATUS" 'unmapped account cannot approve'
assert_eq '[["publisher",["code","design"],null,"missing","no-qualifying-review",null]]' \
    "$(jq -c '[.approval_obligations.items[]|[.role,.any_of,.lens,.status,.reason,.evidence]]' <<< "$OUTPUT")"
review APPROVED 1004; gate; assert_eq 0 "$STATUS" "$OUTPUT"
assert_eq true "$(jq '. as $gate | .approval_obligations.items | length==1 and
    .[0].status=="satisfied" and .[0].evidence.review==$gate.areas[1].review and
    .[0].evidence.given_on==$gate.pr_head and .[0].evidence.reviewer==1004' <<< "$OUTPUT")"

it 'one bundled approval covers each mapped concern using the same review ID'
tier T2
policy '- review-lenses: code=bot:1001, design=bot:1001'
review APPROVED 1001; gate
assert_eq 0 "$STATUS" "$OUTPUT"
rid="$(jq -r 'last.fullDatabaseId' "$GH_STUB_DIR/reviews/7.json")"
assert_eq "code:1001:$rid design:1001:$rid" "$(jq -r '[.areas[]|"\(.area):\(.reviewer):\(.review)"]|join(" ")' <<< "$OUTPUT")"

it 'T2 retains the 2.x minimum but never credits a different area'
policy "$separate" '- review-publishers: user:1006, user:1004, bot:1001'
gate; assert_eq 0 "$STATUS" "$OUTPUT"
assert_eq '[{"area":"design","reviewer":null,"review":null}]' "$(jq -c '[.areas[]|select(.area=="design")]' <<< "$OUTPUT")"
assert_eq '[[["code","design"],"satisfied",1001]]' "$(jq -c \
    '[.approval_obligations.items[]|[.any_of,.status,.evidence.reviewer]]' <<< "$OUTPUT")"
review APPROVED 1006; gate
assert_eq 0 "$STATUS" "$OUTPUT"
assert_eq '1001,1006' "$(jq -r '[.areas[].reviewer|tostring]|join(",")' <<< "$OUTPUT")"

it 'invalid legacy issuers and mappings do not imply an exemption at T2'
for invalid in '- review-publishers: bot:0' '- review-lenses: code=bot:0' '- review-lenses: unknown=bot:1001'; do
    policy "$invalid"; gate
    assert_eq 1 "$STATUS" "$invalid"
    assert_eq '["T2","unavailable","preview"]' "$(jq -c '[.tier,.authority,.result]' <<< "$OUTPUT")"
    unresolved_policy
done
policy "$separate" '- review-owner: user:1004'
run bash .prdkit/scripts/bash/check-review.sh --json 001-reviewed
assert_eq 1 "$STATUS" "$OUTPUT"
assert_contains "$OUTPUT" 'numeric review-owner'
unresolved_policy

it 'design and a distinct owner must approve T3, and an unrelated area can block'
tier T3
policy "$separate"
review APPROVED 1001; review APPROVED 1003; gate
assert_eq 1 "$STATUS"; assert_contains "$OUTPUT" 'approval for the design area'
assert_eq '[["publisher","design","missing"],["owner",null,"satisfied"]]' \
    "$(jq -c '[.approval_obligations.items[]|[.role,.lens,.status]]' <<< "$OUTPUT")"
policy '- review-lenses: design=user:1003'
gate; assert_eq 1 "$STATUS" 'owner-only mapping does not satisfy design'
policy '- review-lenses: code=bot:1001'
gate; assert_eq 1 "$STATUS"; assert_contains "$OUTPUT" 'requires a review-lenses mapping for design'
unresolved_policy
policy "$separate"
printf '[]\n' > "$GH_STUB_DIR/reviews/7.json"
review APPROVED 1004; gate
assert_eq 1 "$STATUS"; assert_contains "$OUTPUT" 'also requires a review-owner'
assert_eq '["owner"]' "$(jq -c '[.approval_obligations.items[]|select(.status=="missing").role]' <<< "$OUTPUT")"
assert_eq '["T3",["design"],true,"reserved"]' "$(jq -c '[.review_tier.tier,.review_tier.required_lenses,
    .review_tier.owner_approval_required,.owner_decision.status]' <<< "$OUTPUT")"
review APPROVED 1003; gate; assert_eq 0 "$STATUS" "$OUTPUT"
review CHANGES_REQUESTED 1001; gate
assert_eq 1 "$STATUS"; assert_eq '1001' "$(jq -r '.blocking[].reviewer' <<< "$OUTPUT")"
assert_eq true "$(jq '(.blocking|length)==1 and .result=="fail" and
    ([.approval_obligations.items[].status]==["satisfied","satisfied"])' <<< "$OUTPUT")"

it 'only a possible design approval leaves T3 design carry unresolved'
policy "$separate" '- publisher-approval: diff-carry'
for reviewer in 1001 1004; do
    tier T3
    fx_pr 7 "$head" "{\"pushes\":[{\"before\":\"0000000000000000000000000000000000000000\",
        \"after\":\"$head\",\"timestamp\":\"2026-01-02T00:00:00Z\"}]}"
    review APPROVED "$reviewer"
    fx_owner_review 7 APPROVED "$head" '{"submittedAt":"2026-01-03T00:00:00Z"}'
    gate
    assert_eq 1 "$STATUS" "$OUTPUT"
    assert_contains "$OUTPUT" 'approval for the design area'
    expected='["complete","missing","no-qualifying-review","satisfied"]'
    if [ "$reviewer" = 1004 ]; then expected='["partial","unknown","carry-unavailable","satisfied"]'; fi
    assert_eq "$expected" "$(jq -c '.approval_obligations |
        [.coverage,.items[0].status,.items[0].reason,.items[1].status]' <<< "$OUTPUT")" "$OUTPUT"
done

it 'T3 per-PR owner approval does not carry forward an independent design approval'
tier T3
policy "$separate" '- owner-approval: per-pr'
review APPROVED 1004; review APPROVED 1003
git commit -q --allow-empty -m 'new PR head'
head="$(git rev-parse HEAD)"; fx_pr 7 "$head"
gate; assert_eq 1 "$STATUS"
assert_contains "$OUTPUT" 'requires an independent approval for the design area'
review APPROVED 1004; gate; assert_eq 0 "$STATUS" "$OUTPUT"
assert_contains "$OUTPUT" '"owner_approval":'

it 'formatting cannot turn a T3 lenses policy into a legacy approval'
tier T3; review APPROVED 1001; review APPROVED 1003
publishers='- review-publishers: bot:1001,user:1004,user:1006'
mapping="${separate#*: }"
for key in '-  review-lenses:' '- REVIEW-LENSES:' $'-\treview-lenses:' \
    '- review-lenses   :' '- review-lenses =' '-review-lenses:' \
    $'- review-lenses\302\240:' $'- review-lenses\342\200\207:' $'- review-lenses\342\200\257:' \
    '- `review-lenses`:' '- review-lenses' '* review-lenses:' '+ review-lenses:' \
    '1. Review-`Lenses` maps these areas'; do
    policy "$publishers" "$key $mapping"; gate
    assert_eq 1 "$STATUS" "reject '$key'"; assert_contains "$OUTPUT" 'Invalid review-lenses key'
    assert_contains "$OUTPUT" 'config.md line 5'
done
policy "$publishers" "$separate   "; gate
assert_eq 1 "$STATUS"; assert_contains "$OUTPUT" 'approval for the design area'

it 'only assignments affect policy; prose leaves a valid legacy gate alone'
policy "$publishers" '- review-lenses are optional.'; gate
assert_eq 0 "$STATUS" "$OUTPUT"; assert_not_contains "$OUTPUT" '"areas":'
it 'raw lens policy rejects comment and fence markers, even when they look like prose'
for marker in 'A literal `<!--` starts a comment.' '    ~~~' '```text' '-->' $'\342\200\257~~~'; do
    policy "$publishers" "$marker" "$separate"; gate
    assert_eq 1 "$STATUS" "reject '$marker' before mapping"
    assert_contains "$OUTPUT" 'comments and fenced blocks are not allowed'
done
policy "$publishers" '<!--' "$separate" '-->'; gate
assert_eq 1 "$STATUS"; assert_contains "$OUTPUT" 'comments and fenced blocks are not allowed'
policy "$publishers" 'The `Review-Lenses` setting is optional.' '<!-- note -->'; gate
assert_eq 1 "$STATUS"; assert_contains "$OUTPUT" 'comments and fenced blocks are not allowed'

it 'publisher-only policy also rejects comment and fence markers'
policy "$publishers" '<!--' '- review-publishers: bot:42' '-->' \
    '```text' '- review-owner: user:42' '```' 'A literal `<!--` is harmless.'; gate
assert_eq 1 "$STATUS"; assert_contains "$OUTPUT" 'config.md line 5'
policy 'A literal `<!--` is harmless.' "$publishers"; gate
assert_eq 1 "$STATUS"; assert_contains "$OUTPUT" 'config.md line 4'

it 'the shipped template keeps examples outside the raw policy section'
awk -v pub="$publishers" -v lenses="$separate" '
    { print } /^## Configuration$/ {
        print "- review-host: github\n- review-owner: user:1003"; print pub; print lenses
    }' "$PK_ROOT/templates/config-template.md" | trusted_edit "$ref" "$config"
gate; assert_eq 1 "$STATUS"; assert_contains "$OUTPUT" 'approval for the design area'
review APPROVED 1004; gate; assert_eq 0 "$STATUS" "$OUTPUT"

it 'a hidden heading cannot supply required host and owner policy'
for mapping_line in '' "$separate"; do
    printf '%s\n' '```text' '## Configuration' '- review-host: github' \
        '- review-owner: user:1003' "$publishers" "$mapping_line" | trusted_edit "$ref" "$config"
    gate; assert_eq 1 "$STATUS"; assert_contains "$OUTPUT" 'config.md line 1'
done
# Previous visible credentials must not compensate for an ambiguous later heading.
for fence in '```text' '~~~text'; do
    policy "$publishers" '## Meaning' "$fence" '## Configuration' "$separate"; gate
    assert_eq 1 "$STATUS"; assert_contains "$OUTPUT" 'config.md lines 1 and 7'
done
printf '%s\n' '## Configuration' "$separate" '## Meaning' '- review-host: github' \
    '- review-owner: user:1003' | trusted_edit "$ref" "$config"
gate; assert_eq 1 "$STATUS"; assert_contains "$OUTPUT" 'review-host: github'

it 'a shorter backtick marker cannot expose policy inside a longer fence'
heading_fixture() {
    local lens_line="$1"; shift
    printf '%s\n' "$@" '## Configuration' '- review-host: github' '- review-owner: user:1003' \
        "$publishers" "$lens_line" | trusted_edit "$ref" "$config"
}
for mapping_line in "$separate" ''; do
    for opener in '````text' '~~~~text'; do
        heading_fixture "$mapping_line" "$opener" "${opener:0:3}"
        gate; assert_eq 1 "$STATUS" 'example credentials must not authorize T3'
        assert_contains "$OUTPUT" 'config.md line 1'
    done
    for closer in '````' '~~~'; do
        heading_fixture "$mapping_line" '```text' "$closer"
        gate; assert_eq 1 "$STATUS"; assert_contains "$OUTPUT" 'config.md line 1'
    done
done

it 'fence indentation and pairing cannot confer authority on later fields'
for closer in '```' '   ```' '    ```'; do
    heading_fixture "$separate" '```text' '~~~' "$closer"
    gate; assert_eq 1 "$STATUS"; assert_contains "$OUTPUT" 'config.md line 1'
done

it 'the fence check includes the selected policy section but ends before later documentation'
policy "$publishers" '```' '~~~~'; gate
assert_eq 1 "$STATUS"; assert_contains "$OUTPUT" 'config.md line 5'
policy "$publishers" "$separate" '## Meaning' '````text' '```'; gate
assert_eq 0 "$STATUS" "$OUTPUT"

it 'a heading inside a policy example cannot hide a subsequent design requirement'
tier T3; review APPROVED 1001; review APPROVED 1003
for marker in '```text' '<!--'; do
    if [ "$marker" = '<!--' ]; then closer='-->'; else closer='```'; fi
    policy "$publishers" "$marker" '## Example' "$closer" "$separate"; gate
    assert_eq 1 "$STATUS"; assert_contains "$OUTPUT" 'config.md line 5'
done

it 'a second Configuration heading anywhere reports both locations'
for heading in '## Configuration' '   #### CONFIGURATION ##'; do
    policy "$publishers" '## Meaning' '```' "$heading" '```'; gate
    assert_eq 1 "$STATUS"; assert_contains "$OUTPUT" 'config.md lines 1 and 7'
done

it 'level-two heading spelling and section boundaries use raw lines'
review APPROVED 1004
for heading in ' ## Configuration' '  ## configuration ###' $'   ##\tCONFIGURATION'; do
    for boundary in '# Notes' '  ## Notes'; do
        printf '%s\n' "$heading" '- review-host: github' '### Roles' '- review-owner: user:1003' \
            "$separate" "$boundary" '<!-- examples -->' '```' '- review-owner: user:42' '```' |
            trusted_edit "$ref" "$config"
        gate; assert_eq 0 "$STATUS" "$heading / $boundary: $OUTPUT"
    done
done

source .prdkit/scripts/bash/spec-lib.sh
cd "$_SCRATCH_CWD" || exit 1
it 'a visible underline anywhere refuses the whole config, without interpreting its title'
refuse_underline() {
    local line="$1" rc=0; shift
    printf '%s\r\n' "$@" | spec_review_config_section > section.out 2> section.err || rc=$?
    assert_eq 1 "$rc" "refuse underline at line $line"
    assert_eq '' "$(cat section.out)" 'no partial policy'
    assert_contains "$(cat section.err)" "config.md line $line: underlined headings are unsupported; use #/## headings"
}
refuse_underline 2 'Configuration' $'------------- \t' "$publishers"
refuse_underline 2 'Example' '=' '## Configuration' "$publishers"
refuse_underline 2 '    Configuration' '-------------' "$publishers"
refuse_underline 4 '## Configuration' "$publishers" '    Notes' '-----' 'later setting'
for container in '> Quote' '- Item'; do
    refuse_underline 3 "$container" 'Configuration' '-------------' "$publishers"
    refuse_underline 5 '## Configuration' "$publishers" "$container" 'Notes' '-----' 'later setting'
done
refuse_underline 5 '## Configuration' "$publishers" '## Notes' 'Example' '   ==='
refuse_underline 3 '## Configuration' 'Reference examples' '---'

it 'thematic breaks, table delimiters and literal examples are not underlined headings'
result="$(printf '%s\r\n' '---' '## Configuration' ' ' '---' '| field |' '|---|' "$publishers" \
    '## Notes' '````md' '```' 'Example' '---' '````' '~~~' 'Title' '=' '~~~' \
    'Text <!-- comment' 'Example' '===' '-->' | spec_review_config_section)"
assert_contains "$result" "$publishers"
assert_not_contains "$result" 'Example'
refuse_underline 9 '## Configuration' "$publishers" '## Notes' '<!--' 'Example' '===' '-->' 'Visible' '-'
for literal in 'Use `<!--` for a comment.' '\<!--' '    <!--'; do
    refuse_underline 6 '## Configuration' "$publishers" '## Notes' "$literal" 'Visible' '-'
done
run spec_review_config_section <<< $'## Configuration\n```text\n----\n- review-publishers: bot:42\n```'
assert_eq 1 "$STATUS" 'a setext underline cannot turn a fence into a section boundary'
assert_contains "$OUTPUT" 'config.md line 2'

it 'Unicode title padding preserves unique fields and cannot hide a duplicate'
for pad in $'\302\240' $'\342\200\257' $'\343\200\200'; do
    printf '%s\n' "## ${pad}Configuration${pad}##${pad}" "$separate" > heading.fixture
    result="$(spec_review_config_section < heading.fixture)"
    assert_contains "$result" "$separate"
    printf '%s\n' '## Meaning' '## Configuration' "$publishers" >> heading.fixture
    last_heading=$(($(wc -l < heading.fixture)-1))
    reader_exit=0; spec_review_config_section < heading.fixture > section.out 2> section.err || reader_exit=$?
    assert_eq 1 "$reader_exit"
    assert_eq '' "$(cat section.out)" 'no fields emitted from either section'
    assert_contains "$(cat section.err)" "config.md lines 1 and $last_heading"
    result="$(printf '%s\n' "##${pad}Configuration" "$publishers" "${pad}## Configuration" "$separate" | spec_review_config_section)"
    assert_eq '' "$result" 'Unicode whitespace is neither ATX indentation nor a marker separator'
done
cd "$project" || exit 1

it 'a noncanonical publisher assignment cannot silently evade the union check'
review APPROVED 1004
for key in '-  review-publishers:' '- REVIEW-PUBLISHERS:' $'-\treview-publishers:' '- review-publishers =' \
    $'- review-publishers\302\240:' '- `review-publishers`:' '- review-publishers'; do
    policy "$separate" "$key bot:1001"; gate
    assert_eq 1 "$STATUS" "reject '$key'"; assert_contains "$OUTPUT" 'Invalid review-publishers key'
    assert_contains "$OUTPUT" 'config.md line 5'
done

it 'invalid, conflicting or unregistered mappings fail before host approval'
for invalid in '' 'code=bot:0' 'code=bot:1|' 'code=bot:1,' 'code=1' 'code=bot:1,code=user:2' \
    'code=bot:1,design=user:1' 'unknown=user:1004' 'implementation=user:1004'; do
    policy "- review-lenses: $invalid"; gate
    assert_eq 1 "$STATUS" "refuse '$invalid'"; assert_contains "$OUTPUT" 'review-lenses'
    unresolved_policy
done
for extra in "$separate" '- review-publishers: user:1004' '- review-publishers: bot:1001,user:1004,user:1006,bot:1007' \
    '- review-publishers: user:1001,user:1004,user:1006'; do
    policy "$separate" "$extra"; gate
    assert_eq 1 "$STATUS" "refuse '$extra'"; assert_contains "$OUTPUT" 'review-lenses'
done
it 'ambiguous, invalid and hidden registrations cannot qualify an approving account'
tier T1; review APPROVED 1001
policy '- review-lenses: code=bot:1001'; gate
assert_eq 0 "$STATUS" 'same account qualifies with one visible reviewer registration'
for identity in duplicate dual unclear hidden fenced 1e3 9007199254740993; do
    policy "- review-lenses: $identity=bot:1001"; gate
    assert_eq 1 "$STATUS" "$identity cannot qualify the approval"
    assert_contains "$OUTPUT" "area '$identity' must name one eligible reviewer"
done
it 'candidate registry or mapping cannot authorize design'
policy "$separate"
git show "$base:$registry" | sed '/^| design | reviewer |/d' | trusted_edit "$ref" "$registry"
gate; assert_eq 1 "$STATUS"; assert_contains "$OUTPUT" "area 'design' must name one eligible reviewer"

it 'a capabilities table does not register a reviewer'
{ git show "$base:$registry" | sed '/^| design | reviewer |/d'
  printf '\n## Capabilities\n| Role | Available agent or human |\n|---|---|\n| review | design |\n'
} | trusted_edit "$ref" "$registry"
gate; assert_eq 1 "$STATUS"; assert_contains "$OUTPUT" "area 'design' must name one eligible reviewer"

it 'documentation cannot supply a T0 path or an additional trusted base'
tier T0
mkdir -p docs; echo note > docs/note; git add docs/note; git commit -qm 'document change'
fx_pr 7 "$(git rev-parse HEAD)"
git update-ref refs/remotes/origin/integration "$base"
policy "$publishers" '# Meaning' '- review-t0-paths: docs/' '- review-integration-branches: origin/integration'
gate; assert_eq 1 "$STATUS"; assert_contains "$OUTPUT" 'lists no review-t0-paths'
run bash .prdkit/scripts/bash/check-review.sh --json --base origin/integration 001-reviewed
assert_eq 1 "$STATUS"; assert_contains "$OUTPUT" 'not a trusted integration branch'
policy "$publishers" '- review-t0-paths: docs/' '- review-integration-branches: origin/integration' '# Meaning'
gate; assert_eq 0 "$STATUS" "$OUTPUT"
run bash .prdkit/scripts/bash/check-review.sh --json --base origin/integration 001-reviewed
assert_eq 3 "$STATUS" 'configured base qualifies for structural preview'

it 'trusted path policy lifts T1 evidence to T3 and checks each exact-head lens'
git show "$base:$registry" | trusted_edit "$ref" "$registry"
tier T1
policy "$separate" '- review-path-policy: {"paths":[{"glob":"**","min_tier":"T1","require":["code"]}]}'
review APPROVED 1004; gate
assert_eq 1 "$STATUS" "$OUTPUT"
assert_eq '[[["code","design"],null,"satisfied"],[[],"code","missing"]]' \
    "$(jq -c '[.approval_obligations.items[]|[.any_of,.lens,.status]]' <<< "$OUTPUT")"
printf '[]\n' > "$GH_STUB_DIR/reviews/7.json"
mkdir -p docs; printf 'note\n' > docs/note
git add docs/note && git commit -qm protected || exit 1
head="$(git rev-parse HEAD)"; fx_pr 7 "$head"
lift='- review-path-policy: {"paths":[{"glob":"**","min_tier":"T0"},{"glob":"docs/**","min_tier":"T3","require":["code"]}],"tiers":{"T3":["code","design"]}}'
policy "$separate" "$lift"
review APPROVED 1001; gate
assert_eq 1 "$STATUS" 'the pinned base passes on ordinary T1 evidence'
assert_eq '["host","T3","T1","satisfied","missing"]' "$(jq -c \
    '[.authority,.tier,.review_path_policy.declared_tier,.review_path_policy.required_lenses[].state]' <<< "$OUTPUT")"
assert_contains "$OUTPUT" 'T3 also requires a review-owner'
assert_contains "$OUTPUT" 'Missing required lens design'
assert_eq '[["code","satisfied","exact-head"],["design","missing",null],[null,"missing",null]]' \
    "$(jq -c '[.approval_obligations.items[]|[.lens,.status,.evidence.kind]]' <<< "$OUTPUT")"
review APPROVED 1003; review APPROVED 1006; review APPROVED 1004; gate
assert_eq 0 "$STATUS" "$OUTPUT"
assert_eq 'code:1001:exact-head design:1004:exact-head' "$(jq -r \
    '[.review_path_policy.required_lenses[]|"\(.lens):\(.approval.reviewer):\(.approval.kind)"]|join(" ")' <<< "$OUTPUT")"
fx_review 7 'Dismissed.' '{"state":"DISMISSED","author":{"databaseId":1004},"submittedAt":"2026-01-03T00:00:00Z"}'
gate; assert_eq 0 "$STATUS" 'the remaining mapped reviewer can qualify'
assert_eq 1006 "$(jq '.review_path_policy.required_lenses[1].approval.reviewer' <<< "$OUTPUT")"

it 'author, owner and unrelated approvals do not satisfy an explicitly required lens'
policy '- review-lenses: code=bot:1001|user:1003|user:1002, design=user:1004' "$lift"
printf '[]\n' > "$GH_STUB_DIR/reviews/7.json"
review APPROVED 1003; review APPROVED 1002; review APPROVED 1004; review APPROVED 1009; gate
assert_eq 1 "$STATUS"; assert_contains "$OUTPUT" 'Missing required lens code:'
assert_eq '["missing",null,true]' "$(jq -c \
    '[.review_path_policy.required_lenses[0]|.state,.approval,(.reasons|length==2)]' <<< "$OUTPUT")"
policy '- review-lenses: code=bot:1001, design=bot:1001|user:1004' "$lift"
review APPROVED 1001; gate
assert_eq 0 "$STATUS" "$OUTPUT"
assert_eq 1 "$(jq '[.review_path_policy.required_lenses[].approval.review] | unique | length' <<< "$OUTPUT")"
review CHANGES_REQUESTED 1004; gate
assert_eq 1 "$STATUS"; assert_contains "$OUTPUT" 'Outstanding CHANGES_REQUESTED'
assert_eq '["satisfied","satisfied"]' "$(jq -c '[.review_path_policy.required_lenses[].state]' <<< "$OUTPUT")"

it 'missing, malformed and seeded issuers prevent loading evidence without hiding obligations'
for issuer in '- review-publishers: bot:<numeric account id>' '- review-owner: user:<numeric owner id>' \
    '* review-host = github' '- review-publishers: user:1004'; do
    {
        printf '%s\n' '## Configuration' "$separate" "$lift" "$issuer"
        [[ "$issuer" == *review-host* ]] || printf '%s\n' '- review-host: github'
        [[ "$issuer" == *review-owner* ]] || printf '%s\n' '- review-owner: user:1003'
    } | trusted_edit "$ref" "$config"
    : > "$GH_STUB_DIR/requests"
    gate; assert_eq 1 "$STATUS" "$OUTPUT"
    assert_eq '["evaluated","T3","not-checked","not-checked"]' "$(jq -c \
        '[.review_path_policy|.status,.effective_tier,.required_lenses[].state]' <<< "$OUTPUT")"
    assert_contains "$OUTPUT" 'issuer policy:'
    unresolved_policy
    assert_not_contains "$OUTPUT" 'Missing required lens'
    assert_eq '' "$(cat "$GH_STUB_DIR/requests")"
done
printf '%s\n' '## Configuration' '- review-host: github' '- review-publishers: bot:<numeric account id>' \
    '- review-owner: user:<numeric owner id>' '- review-path-policy: {"paths":[{"glob":"**","min_tier":"T0"}]}' |
    trusted_edit "$ref" "$config"
gate; assert_eq 1 "$STATUS"
assert_eq '["missing",["review-owner:placeholder","review-publishers:placeholder"]]' "$(jq -c \
    '.review_path_policy.issuer_policy|[.state,[.entries[]|"\(.key):\(.state)"]]' <<< "$OUTPUT")"
policy "$separate" "$lift"
partial_page="$GH_STUB_DIR/routes/graphql_PrdkitReviews-7.json"
printf '{"errors":[{"message":"partial review page"}]}\n' > "$partial_page"
gate
rm "$partial_page"
assert_eq 1 "$STATUS"; assert_eq unavailable "$(jq -r .authority <<< "$OUTPUT")"
assert_eq '["not-checked","not-checked"]' "$(jq -c '[.review_path_policy.required_lenses[].state]' <<< "$OUTPUT")"
assert_eq '["unknown",["code","design",null],["unknown","unknown","unknown"]]' \
    "$(jq -c '.approval_obligations|[.coverage,[.items[].lens],[.items[].status]]' <<< "$OUTPUT")"
assert_not_contains "$OUTPUT" 'Missing required lens'
for identity in unknown implementation duplicate; do
    policy "- review-lenses: $identity=bot:1001, design=user:1004" "$lift"
    gate; assert_eq 1 "$STATUS"; assert_contains "$OUTPUT" "area '$identity' must name one eligible reviewer"
done

it 'a valid T0 change can require a lens, but a lift does not bypass the structural T0 check'
tier T0
policy "$separate" '- review-t0-paths: docs/' \
    '- review-path-policy: {"paths":[{"glob":"**","min_tier":"T0","require":["code"]}]}'
gate; assert_eq 1 "$STATUS"; assert_contains "$OUTPUT" 'Missing required lens code'
assert_eq '[["publisher","code","missing"]]' "$(jq -c '[.approval_obligations.items[]|[.role,.lens,.status]]' <<< "$OUTPUT")"
review APPROVED 1001; gate; assert_eq 0 "$STATUS" "$OUTPUT"
printf 'implementation\n' > outside-docs
git add outside-docs && git commit -qm outside-docs || exit 1
fx_pr 7 "$(git rev-parse HEAD)"
policy "$separate" '- review-t0-paths: docs/' \
    '- review-path-policy: {"paths":[{"glob":"**","min_tier":"T0"},{"glob":"outside-docs","min_tier":"T2"}]}'
review APPROVED 1001; gate
assert_eq 1 "$STATUS"; assert_contains "$OUTPUT" 'T0 is docs only'
assert_eq T2 "$(jq -r .tier <<< "$OUTPUT")"

it 'a required spec-fit lens depends on host review state, independent of report fields and verdict'
{ git show "$base:$registry"; printf '| spec-fit | reviewer |\n'; } | trusted_edit "$ref" "$registry"
policy '- review-lenses: spec-fit=bot:1001' '- review-t0-paths: docs/' \
    '- review-path-policy: {"paths":[{"glob":"**","min_tier":"T0","require":["spec-fit"]}]}'
tier T0
fit_pass=$'Lens: spec-fit\nMapped share: 100%\nAcceptance evidence: 1/1\nDeviations: 0\nUnmapped change: none\nUnsupported claim: none\n\n## Findings\n\nVerdict: PASS\nCounts: 0 critical, 0 high, 0 medium, 0 low'
fit_fail=$'Lens: spec-fit\nMapped share: 0%\nAcceptance evidence: 0/1\nDeviations: 2\nUnmapped change: diff.patch:8\nUnsupported claim: specs/changes/001-reviewed.md:4\n\n## Findings\n\nVerdict: FAIL\nCounts: 0 critical, 0 high, 0 medium, 0 low'
for state in APPROVED COMMENTED CHANGES_REQUESTED; do
    printf '[]\n' > "$GH_STUB_DIR/reviews/7.json"
    review "$state" 1001; gate
    expected=1
    [ "$state" != APPROVED ] || expected=0
    assert_eq "$expected" "$STATUS" "$state determines the result"
    expected_output="$OUTPUT"
    for body in "$fit_pass" "$fit_fail" 'Lens: spec-fit'; do
        receipts="$GH_STUB_DIR/reviews/7.json"
        jq --arg body "$body" '.[0].body = $body' "$receipts" > "$receipts.next" &&
            mv "$receipts.next" "$receipts" || exit 1
        gate
        assert_eq "$expected" "$STATUS" "$state with body: $body"
        assert_eq "$expected_output" "$OUTPUT" "$state JSON independent of review body"
    done
done

it 'dispatch uses the installed gate and package builder on a diverged target'
printf '%s\n' '- Rigor: full' | trusted_edit "$ref" .prdkit/memory/constitution.md || exit 1
policy "$separate" '- review-path-policy: {"paths":[{"glob":"**","min_tier":"T3","require":["code"]}]}'
tier T1
for suite in review_provenance_cases review_dispatch_host_cases review_dispatch_cases; do
    run python3 -IB -X utf8 "$TESTS_DIR/$suite.py"
    assert_eq 0 "$STATUS" "$suite: $OUTPUT"
done
finish
