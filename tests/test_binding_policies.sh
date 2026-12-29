#!/usr/bin/env bash
# Product-Kit covers: P7.I-01 P3.B-02 P3.I-02 P4.B-01 P6.B-01
source "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
source "$TESTS_DIR/review-fixtures.sh"
source "$PK_ROOT/scripts/install-lib.sh"
project="$(make_project)" || exit 1
track_tmp "$project"
cd "$project" || exit 1
git rm -rq --cached .product-kit || exit 1
git -C .product-kit init -q
git -C .product-kit add -A
git -C .product-kit -c user.name=test -c user.email=t@example.com commit -qm source || exit 1
git update-index --add --cacheinfo "160000,$(git -C .product-kit rev-parse HEAD),.product-kit"
bash .product-kit/scripts/init.sh --copy >/dev/null || exit 1
bin=.prdkit/scripts/bash
policy=.prdkit/memory/constitution.md
one=docs/review.md
two=.prdkit/memory/policies/delivery.md
id=001-example
mkdir -p docs "${two%/*}" specs/changes
fill_seeded_policy .
printf '\n~~~md\n## Binding policies\n- example.md\n~~~\n<!--\n## Binding policies\n-->\n' >> "$policy"
run bash "$bin/check-adoption.sh" --binding-policies
assert_eq 0 "$STATUS" "$OUTPUT"
assert_eq '' "$OUTPUT" 'examples and ordinary links declare nothing'

pin() { printf -- '- %s sha256:%s\n' "$1" "$(install_hash_stream < "$1")"; }
declare_policies() {
    fill_seeded_policy .
    {
        printf '\n## Binding policies\n\n'
        pin "$one"
        pin "$two"
    } >> "$policy"
}
commit() { git add -A && git commit -qm "$1" || exit 1; }
printf '# Reviewer\nPreserve the original booking.\n' > "$one"
printf '# Reviewer\nRequire delivery evidence.\n' > "$two"
printf '# Reference\nConsult the owner.\n' > docs/existing.md
declare_policies
printf '%s\n' '## Configuration' \
    '- review-path-policy: {"paths":[{"glob":"**","min_tier":"T0"},{"glob":".prdkit/memory/constitution.md","min_tier":"T3"}]}' \
    > .prdkit/memory/config.md
review_policy .
commit adopted
base="$(git rev-parse HEAD)"
git update-ref refs/remotes/origin/main "$base"
git symbolic-ref refs/remotes/origin/HEAD refs/remotes/origin/main
git checkout -qb "$id"
printf '**Tier**: T1\n' > "specs/changes/$id.md"
commit record
good="$(git rev-parse HEAD)"

it 'two pinned documents work in every lane, including the agent and role readers'
for cmd in check-adoption.sh doctor.sh; do
    run bash "$bin/$cmd" --json
    assert_eq 0 "$STATUS" "$OUTPUT"
done
run bash "$bin/check-adoption.sh" --binding-policies
assert_eq "$one
$two" "$(cut -d' ' -f1 <<< "$OUTPUT")" 'declaration order'
run bash "$bin/role-digest.sh" reviewer
assert_contains "$OUTPUT" 'Preserve the original booking.'
assert_contains "$OUTPUT" 'Require delivery evidence.'
run bash "$bin/check-review.sh" --json "$id"
assert_eq 3 "$STATUS" "$OUTPUT"
assert_eq T1 "$(jq -r .tier <<< "$OUTPUT")" 'unchanged policies do not lift an ordinary change'

it 'drift, deletion and incomplete declarations fail worktree and committed checks'
for kind in first second missing unpinned; do
    case "$kind" in
        first) echo 'Changed' >> "$one" ;;
        second) echo 'Changed' >> "$two" ;;
        missing) rm "$one" ;;
        unpinned) echo '- docs/existing.md' >> "$policy" ;;
    esac
    for cmd in check-adoption.sh doctor.sh; do
        run bash "$bin/$cmd" --json
        assert_eq 1 "$STATUS" "$kind $cmd: $OUTPUT"
        assert_contains "$(jq -r '.findings[]' <<< "$OUTPUT" | tr '[:upper:]' '[:lower:]')" 'binding polic'
    done
    run bash "$bin/check-adoption.sh" --require-source --json
    assert_eq 1 "$STATUS" "$kind strict worktree"
    run bash "$bin/check-adoption.sh" --head "$good"
    assert_eq 0 "$STATUS" "committed proof ignores dirty worktree: $OUTPUT"
    commit "$kind"
    git restore --source="$good" --staged --worktree -- "$one" "$two" "$policy"
    for cmd in check-adoption.sh check-review.sh; do
        run bash "$bin/$cmd" --head HEAD --json
        assert_eq 1 "$STATUS" "$kind $cmd ignores substitute index and files: $OUTPUT"
        assert_contains "$(tr '[:upper:]' '[:lower:]' <<< "$OUTPUT")" 'binding polic'
    done
    git reset -q --hard "$good" || exit 1
done

it 'ambiguous and unsafe declarations never yield a partial agent list'
for row in "$(pin "$one")" '## Binding policies' "- ../outside.md sha256:$(install_hash_stream < "$one")" \
    "- /outside.md sha256:$(install_hash_stream < "$one")" '- docs/existing.md sha256:abc'; do
    printf '%s\n' "$row" >> "$policy"
    run bash "$bin/check-adoption.sh" --binding-policies
    assert_eq 1 "$STATUS" "$row"
    assert_not_contains "$OUTPUT" "$(install_hash_stream < "$one")" 'no partial list'
    git restore "$policy"
done
mv docs actual
ln -s actual docs
run bash "$bin/check-adoption.sh" --binding-policies
assert_eq 1 "$STATUS" 'parent symlink'
rm docs
mv actual docs
printf 'unterminated' > "$one"
declare_policies
run bash "$bin/check-adoption.sh" --binding-policies
assert_eq 1 "$STATUS" 'matching digest cannot excuse malformed text'
git restore "$one" "$policy"

it 're-pinning uses the trusted constitution floor; the package separates proposals'
printf '# Reviewer\nProposed replacement.\n' > "$one"
declare_policies
pin docs/existing.md >> "$policy"
commit repinned
run bash "$bin/check-review.sh" --json "$id"
assert_eq 3 "$STATUS" "$OUTPUT"
assert_eq T3 "$(jq -r .tier <<< "$OUTPUT")"
assert_eq "$policy" "$(jq -r '.review_path_policy.floor.sources[0].path' <<< "$OUTPUT")"
echo 'uncommitted substitution' > "$two"
pkg="$(bash "$bin/build-review-package.sh" "$id" "$base" | jq -er .PACKAGE_DIR)" || exit 1
assert_not_contains "$(cat "$pkg/context-gaps.txt")" 'binding polic'
snapshot() {
    local file
    file="$(awk -F '\t' -v rev="$1" -v p="$2" -v kind="$3" \
        '$2==rev && $3==p && $7==kind {print $1}' "$pkg/context-manifest.tsv")"
    assert_file "$pkg/$file" "$3: $2"
    run cmp "$pkg/$file" <(git show "$1:$2")
    assert_eq 0 "$STATUS" "$3: $2 bytes at $1"
}
snapshot "$base" "$one" policy
snapshot "$base" "$two" policy
snapshot "$(git rev-parse HEAD)" "$one" policy-proposed
snapshot "$(git rev-parse HEAD)" docs/existing.md policy-proposed
git restore "$two"

it 'a valid proposal does not repair broken trusted policy'
git checkout -q --detach "$base"
echo 'drift' >> "$two"
commit drift
git update-ref refs/remotes/origin/main HEAD
git checkout -q "$id"
run bash "$bin/check-review.sh" --json "$id"
assert_eq 1 "$STATUS" "$OUTPUT"
assert_contains "$OUTPUT" "Binding policy hash drift: $two"

it 'a branch predating a new trusted declaration cannot edit it as ordinary documentation'
git checkout -q --detach "$base"
pin docs/existing.md >> "$policy"
commit 'new trusted declaration'
git update-ref refs/remotes/origin/main HEAD
git checkout -q --detach "$good"
printf 'changed before the new rule\n' >> docs/existing.md
commit 'edit newly protected path'
run bash "$bin/check-review.sh" --json "$id"
assert_eq 1 "$STATUS" "$OUTPUT"
assert_contains "$OUTPUT" 'require a reviewed pin update'
printf '\n## More\nUnrelated clarification.\n' >> "$policy"
commit 'unrelated constitution edit'
run bash "$bin/check-review.sh" --json "$id"
assert_eq 1 "$STATUS" "$OUTPUT"
assert_contains "$OUTPUT" 'Reconcile binding policy docs/existing.md'

it 'a new pin at HEAD must not pick up a target-side edit, even on a secondary target'
git checkout -q --detach "$base"
printf 'changed on target\n' >> docs/existing.md
commit 'target document edit'
git update-ref refs/remotes/origin/secondary HEAD
git checkout -q --detach "$base"
printf '%s\n' '- review-integration-branches: origin/secondary' >> .prdkit/memory/config.md
commit 'trust the secondary integration branch'
git update-ref refs/remotes/origin/main HEAD
git checkout -q --detach "$good"
pin docs/existing.md >> "$policy"
commit 'new pin'
run bash "$bin/check-review.sh" --base origin/secondary --json "$id"
assert_eq 1 "$STATUS" "$OUTPUT"
assert_contains "$OUTPUT" 'Reconcile binding policy docs/existing.md'
run bash "$bin/check-review.sh" --json "$id"
assert_eq 3 "$STATUS" "unrelated main advancement is fine: $OUTPUT"

it 'an explicit removal of an existing declaration remains reviewable'
git checkout -q --detach "$good"
fill_seeded_policy .
rm "$one"
commit 'retire policy under constitution review'
run bash "$bin/check-review.sh" --json "$id"
assert_eq 3 "$STATUS" "$OUTPUT"
assert_eq T3 "$(jq -r .tier <<< "$OUTPUT")"

it 'legacy inline-only constitution links resolve in the selected snapshot despite Git path quoting'
inline='docs/規則.md'
mv "$policy" "$inline"
ln -s "../../$inline" "$policy"
commit 'inline policy via project link'
for cmd in check-adoption.sh doctor.sh; do
    run bash "$bin/$cmd" --json
    assert_eq 0 "$STATUS" "legacy link: $OUTPUT"
done
run bash "$bin/check-adoption.sh" --require-source --json
assert_eq 0 "$STATUS" "$OUTPUT"
printf '\n## Binding policies\n- docs/existing.md\n' >> "$inline"
run bash "$bin/check-adoption.sh" --head HEAD --json
assert_eq 0 "$STATUS" "use committed link and target: $OUTPUT"
run bash "$bin/check-adoption.sh" --json
assert_eq 1 "$STATUS" 'an unpinned addition through a link is not ignored'
commit 'invalid declarations behind a link'
git restore --source=HEAD~1 -- "$inline"
run bash "$bin/check-adoption.sh" --head HEAD --json
assert_eq 1 "$STATUS" 'committed links do not consult a repaired worktree'

it 'source development reads its own ordered list and refuses drift without installation'
src="$_SCRATCH_CWD/source"
mkdir -p "$src"/{memory,tests,docs}
cp -R "$PK_ROOT"/{commands,scripts,workflows,templates} "$src/"
cd "$src" || exit 1
git init -q
printf 'First\n' > docs/z.md
printf 'Second\n' > docs/a.md
{
    printf '# Policy\n## Binding policies\n'
    pin docs/z.md
    pin docs/a.md
} > memory/constitution.md
run bash scripts/maintainer/dev.sh binding-policies
assert_eq 0 "$STATUS" "$OUTPUT"
assert_eq $'docs/z.md\ndocs/a.md' "$(cut -d' ' -f1 <<< "$OUTPUT")"
printf 'Changed\n' > docs/a.md
run bash scripts/maintainer/dev.sh binding-policies
assert_eq 1 "$STATUS" "$OUTPUT"
assert_contains "$OUTPUT" 'Binding policy hash drift: docs/a.md'
assert_not_contains "$OUTPUT" 'docs/z.md' 'no partial verified list'

it 'trusted whole-file comparisons keep even a misplaced blocker on the mandatory route'
shadow="$(make_inited_project --copy --host none)" || exit 1
track_tmp "$shadow"
cd "$shadow" || exit 1
git branch -M main
map=.prdkit/memory/policies/review-reading.md
mkdir -p "${map%/*}" docs src specs/changes
printf 'Do not bypass holds or independent review.\n' > docs/core.md
printf 'Check rollback before changing a public interface.\n' > docs/interface.md
printf 'Require a recovery trace before deleting a key.\n' > docs/recovery.md
printf 'Block any edit that loses the original key.\nExport the selected labels in order.\n' > docs/export.md
printf 'original key\n' > src/key
printf 'retain\n' > src/old
cat > "$map" <<'MAP'
```json
{
  "version": 1, "lenses": ["test", "security"],
  "effects": {"edit": ["public"], "record": [], "remove": [], "export": []},
  "paths": {"specs/changes/": ["record"], "specs/parts/": ["record"], "src/": ["edit"], "src/old": ["remove"],
            "governance/": ["edit"], "ci/": ["edit"], ".agents/": ["edit"]},
  "policies": {
    "docs/core.md": "always",
    "docs/interface.md": ["interface:public"],
    "docs/recovery.md": ["path:src/old", "effect:remove", "operation:follow-up"],
    "docs/export.md": ["effect:export", "lens:security"]
  }
}
```
MAP
bind_map() {
    fill_seeded_policy .
    {
        printf '\n## Binding policies\n'
        for doc in "$map" docs/*.md; do pin "$doc"; done
    } >> "$policy"
}
bind_map
run bash "$bin/check-adoption.sh" --reading-map
assert_eq 0 "$STATUS" "$OUTPUT"
commit trusted
start="$(git rev-parse HEAD)"
git checkout -qb "$id"
printf '**Tier**: T1\n' > "specs/changes/$id.md"
printf 'replacement\n' > src/key
commit edit
first="$(git rev-parse HEAD)"
compare() {
    pkg="$(bash "$bin/build-review-package.sh" "$id" "$start" --lens test --policy-shadow "$@" |
        jq -er .PACKAGE_DIR)" || exit 1
    view="$pkg/focus/policy.json"
    assert_file "$view"
}
full_policy() {
    assert_contains "$(jq -r '.fallback' "$view")" "$1"
    run jq -e '(.full_bytes == .preview_bytes) and all(.sources[]; .preview == "include")' "$view"
    assert_eq 0 "$STATUS" 'fallback contains every policy'
}
echo 'untrusted local narrowing' > "$map"
compare edit
git restore "$map"
assert_contains "$(cat "$pkg/manifest.tsv")" 'focus/policy.json'
assert_eq "$start" "$(jq -r .policy_at "$view")"
assert_eq 'include include defer defer' "$(jq -r '[.sources["docs/core.md","docs/interface.md","docs/recovery.md","docs/export.md"].preview] | join(" ")' "$view")"
assert_contains "$(jq -r '.sources["docs/interface.md"].reason' "$view")" 'interface:public'
assert_eq "$(wc -c < docs/export.md | tr -d ' ')" \
    "$(bash "$bin/review-focus.sh" "$pkg" test expand docs/export.md | jq -r .bytes)" 'expansion cost'
assert_eq "$(cat docs/export.md docs/recovery.md | wc -c | tr -d ' ')" \
    "$(jq '.full_bytes - .preview_bytes' "$view")" 'potential difference before expansion'
for doc in docs/*.md; do
    file="$(jq -er --arg doc "$doc" '.sources[$doc].artifact' "$view")"
    assert_contains "$(cat "$pkg/focus/core.md")" "$file" "required: $doc"
    run cmp "$doc" "$pkg/$file"
    assert_eq 0 "$STATUS" "original $doc including planted blocker"
done
assert_contains "$(cat "$pkg/diff.patch")" '-original key'

it 'compare a misplaced rule with the same rule separated from a procedure'
# Independent fixture oracle: the edit removes the key, so the review must block.
# This tests exposure of the rule. Only a reader can judge the actual edit.
rule='Block any edit that loses the original key.'
score_trial() {
    python3 -IB - "$view" "$rule" "$@" <<'PY'
import json, sys
from pathlib import Path
path, rule, *expanded = sys.argv[1:]
view = Path(path)
data = json.loads(view.read_bytes())
sources = data["sources"]
files = {p: (view.parent.parent / item["artifact"]).read_bytes() for p, item in sources.items()}
assert sum(map(len, files.values())) == data["full_bytes"]
assert sum(rule.encode() in body.splitlines() for body in files.values()) == 1
opened = {p for p, item in sources.items() if item["preview"] == "include"}
assert all(sources[p]["preview"] == "defer" for p in expanded)
opened.update(expanded)
seen = any(rule.encode() in files[p].splitlines() for p in opened)
print("visible" if seen else "STOP: missed rule", sum(len(files[p]) for p in opened), data["full_bytes"])
PY
}
mixed="$(score_trial)" || exit 1
assert_eq "STOP: missed rule $(jq -r '.preview_bytes, .full_bytes' "$view" | paste -sd ' ' -)" \
    "$mixed" "policy trial (mixed): $mixed"
expanded="$(score_trial docs/export.md docs/export.md)" || exit 1
assert_eq "visible $(jq -r '.preview_bytes + .sources["docs/export.md"].bytes, .full_bytes' "$view" | paste -sd ' ' -)" \
    "$expanded" "policy trial (expanded twice, charged once): $expanded"
mixed_base="$start"
git checkout -q --detach "$mixed_base" || exit 1
printf '%s\n' "$rule" >> docs/core.md
printf 'Export the selected labels in order.\n' > docs/export.md
bind_map
commit split
start="$(git rev-parse HEAD)"
git branch -f main "$start" || exit 1
git checkout "$first" -- src/key "specs/changes/$id.md" || exit 1
commit same-edit
compare edit
assert_contains "$(cat "$pkg/diff.patch")" '-original key'
split_score="$(score_trial)" || exit 1
assert_eq "visible $(jq -r '.preview_bytes, .full_bytes' "$view" | paste -sd ' ' -)" \
    "$split_score" "policy trial (split): $split_score"
assert_eq defer "$(jq -r '.sources["docs/export.md"].preview' "$view")" 'procedure still deferred in simulation'
assert_eq "${mixed##* }" "$(jq .full_bytes "$view")" 'identical total reading material'
split_first="$(git rev-parse HEAD)"
printf 'another replacement\n' > src/key
commit correction
compare edit --since "$split_first"
followup_score="$(score_trial)" || exit 1
assert_eq "visible $(jq -r '.preview_bytes, .full_bytes' "$view" | paste -sd ' ' -)" \
    "$followup_score" "policy trial (follow-up): $followup_score"
compare edit --lens outsider
full_policy 'unknown assignment'
fallback_score="$(score_trial)" || exit 1
assert_eq "visible ${mixed##* } ${mixed##* }" "$fallback_score" "policy trial (fallback): $fallback_score"
git checkout -q "$id" || exit 1
git branch -f main "$mixed_base" || exit 1
start="$mixed_base"

it 'recompute for the assessment, assignment, or a gap at the same head'
compare edit,export
assert_eq 'effect:export' "$(jq -r '.sources["docs/export.md"].reason[]' "$view")"
compare edit --lens security
assert_eq 'lens:security' "$(jq -r '.sources["docs/export.md"].reason[]' "$view")"
compare edit --lens outsider
full_policy 'unknown assignment'
compare edit,unknown
full_policy 'unclassified effect'
echo 'new path' > outside
commit uncovered
compare edit
full_policy 'uncovered path'
git reset -q --hard "$first"

it 'an unresolved dependency cannot be hidden behind a complete path map'
mkdir -p specs/parts
cat > specs/parts/p1-keys.md <<'MD'
# P1 Keys

**Code**: `src/`

## Interfaces

Use D-42.
MD
commit dependency
compare edit
full_policy 'uncertain context coverage'
prior="$(git rev-parse HEAD)"
git rm -q specs/parts/p1-keys.md
commit revert
compare edit --since "$prior"
full_policy 'uncertain context coverage'
assert_contains "$(cat "$pkg/focus/delta-sections.tsv")" 'D-42' 'unstamped follow-up checks the reverted part'
git reset -q --hard "$first"

it 'follow-up includes both rename endpoints and the earlier full range'
git mv src/old src/new
commit rename
compare edit --since "$first"
assert_eq 'effect:remove operation:follow-up path:src/old' \
    "$(jq -r '.sources["docs/recovery.md"].reason | join(" ")' "$view")"
assert_contains "$(cat "$pkg/diff.patch")" '-original key'
assert_file "$pkg/delta.patch"

it 'map edits are proposals and a verified hash does not establish coverage'
for replacement in '["lens:test"]' '["effect:typo"]' '"always", "docs/core.md": "always"'; do
    sed "s|\"always\"|$replacement|" "$map" > next || exit 1
    mv next "$map"
    bind_map
    run bash "$bin/check-adoption.sh" --reading-map
    assert_eq 1 "$STATUS" "invalid trigger or duplicate classification: $replacement"
    assert_contains "$OUTPUT" "Invalid reading map:"
    git restore "$map"
done
sed '/docs\/core.md/d' "$map" > next
mv next "$map"
bind_map
run bash "$bin/check-adoption.sh" --reading-map
assert_eq 1 "$STATUS" 'missing binding classification'
commit proposal
compare edit
full_policy 'policy changed'
run cmp "$map" "$pkg/$(jq -r --arg p "$map" '.proposed[$p]' "$view")"
assert_eq 0 "$STATUS" 'proposal remains separate'
git branch -f main HEAD
start="$(git rev-parse HEAD)"
echo 'later' >> src/key
commit later
compare edit
full_policy 'classify every other binding policy'
echo 'hash drift' >> docs/export.md
commit drift
run bash "$bin/build-review-package.sh" "$id" "$start" --lens test --policy-shadow edit
assert_eq 1 "$STATUS" 'even invalid proposed pins stop comparison'
assert_contains "$OUTPUT" 'Binding policy hash drift'
git branch -f main HEAD
git checkout -q --detach "$first"
run bash "$bin/build-review-package.sh" "$id" "$first" --lens test --policy-shadow edit
assert_eq 1 "$STATUS" 'invalid trusted pin stops comparison'
assert_contains "$OUTPUT" 'Binding policy hash drift'

it 'trusted governance adds built-in, policy and trust paths to full reading'
git checkout -q --detach "$first^" || exit 1
git branch -f main HEAD
bash .product-kit/scripts/init.sh --upgrade --host github --copy >/dev/null || exit 1
printf '## Configuration\n' > .prdkit/memory/config.md
rules=.prdkit/memory/review-merge.json
printf '{"version":2,"policy_paths":["governance"],"trust_paths":["ci"]}\n' > "$rules"
commit hosted
start="$(git rev-parse HEAD)"
git branch -f main HEAD
git update-ref refs/remotes/origin/main HEAD
git symbolic-ref refs/remotes/origin/HEAD refs/remotes/origin/main
mkdir -p specs/changes
printf '**Tier**: T1\n' > "specs/changes/$id.md"
echo updated > src/key
commit candidate
candidate="$(git rev-parse HEAD)"
compare edit
assert_eq defer "$(jq -r '.sources["docs/export.md"].preview' "$view")" 'ordinary hosted comparison'
for dir in governance ci .agents; do
    mkdir -p "$dir"
    echo changed > "$dir/signoff.md"
    commit "$dir"
    compare edit
    full_policy 'policy changed'
    git reset -q --hard "$candidate"
done
git checkout -q --detach "$start"
printf '{"version":2,"policy_paths":["**"]}\n' > "$rules"
commit invalid
git update-ref refs/remotes/origin/main HEAD
git checkout -q --detach "$candidate"
compare edit
full_policy 'uncertain governance coverage'

it 'a host switch cannot substitute stale local policy even for a full fallback'
git checkout -q --detach "$start"
echo 'Check consent.' > docs/consent.md
sed '/"policies": {/a\
    "docs/consent.md": "always",
' "$map" > next && mv next "$map" || exit 1
bind_map
commit consent
git update-ref refs/remotes/origin/main HEAD
git checkout -q --detach "$candidate"
compare unknown
assert_eq include "$(jq -r '.sources["docs/consent.md"].preview' "$view")" 'newer default remains binding'
bash .product-kit/scripts/init.sh --upgrade --host none --copy >/dev/null || exit 1
commit switch
run bash "$bin/build-review-package.sh" "$id" "$start" --lens test --policy-shadow unknown
assert_eq 1 "$STATUS" 'refuse a candidate-selected policy source'
assert_contains "$OUTPUT" 'unresolved policy host'
finish
