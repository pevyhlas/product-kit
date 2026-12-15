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
finish
