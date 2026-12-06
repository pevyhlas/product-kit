#!/usr/bin/env bash
source "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
source "$TESTS_DIR/review-fixtures.sh"

PROJ="$(make_inited_project)"; track_tmp "$PROJ"
PROJ="$(cd "$PROJ" && pwd -P)"
CHECK="$PROJ/.prdkit/scripts/bash/check-review.sh"
cd "$PROJ" || exit 1
printf '\n## Configuration\n- review-integration-branches: origin/develop\n' > .prdkit/memory/config.md
review_policy "$PROJ"
git add -A >/dev/null; git commit -qm installed >/dev/null
DEFAULT="$(git symbolic-ref --short HEAD)"
git update-ref "refs/remotes/origin/$DEFAULT" HEAD
git symbolic-ref refs/remotes/origin/HEAD "refs/remotes/origin/$DEFAULT"
git checkout -q -b 001-greet
mkdir -p src specs/changes; echo 'greet' > src/app.txt
git add -A >/dev/null; git commit -qm code >/dev/null
REVIEWED="$(git rev-parse --short HEAD)"

record() { # tier, then State review lines
    local tier="$1"; shift
    # Each call is a fresh scenario: replace the previous scenario's record commit, so its tier is
    # not part of this branch's history (a branch cannot lower a tier it named; tested below).
    [ "$(git log -1 --format=%s)" != record ] || git reset -q --soft HEAD~1
    mkdir -p specs/changes
    {
        printf '# Change: Warmer greeting\n\n**Opened**: 2026-10-15 · **Parts**: P1 · **Tier**: %s · **Parent**: none\n\n' "$tier"
        printf '## Acceptance\n\n| Item | Proves | Check | Attempts | Result |\n|---|---|---|---|---|\n| A1 | R-01 | test | 1 | PASS |\n\n'
        printf '## State\n\n**Step**: review\n'
        for line in "$@"; do printf '%s\n' "$line"; done
    } > specs/changes/001-greet.md
    git add specs/changes/001-greet.md; git commit -qm "record" >/dev/null
}
TRUSTED_TIP="$(git rev-parse origin/HEAD)"
it "the trusted-ref reader includes locally configured refs on older partial-clone Git"
mkdir "$_SCRATCH_CWD/old-git" || exit 1
REVIEW_REAL_GIT="$(command -v git)"; export REVIEW_REAL_GIT
cat > "$_SCRATCH_CWD/old-git/git" <<'SH'
#!/bin/sh
if [ "$1" = version ]; then echo 'git version 2.39.5'; exit 0; fi
exec "$REVIEW_REAL_GIT" "$@"
SH
chmod +x "$_SCRATCH_CWD/old-git/git" &&
    git config remote.origin.promisor true &&
    git update-ref refs/remotes/origin/develop "$TRUSTED_TIP" || exit 1
read_trusted_refs() (
    source .prdkit/scripts/bash/spec-lib.sh
    PATH="$_SCRATCH_CWD/old-git:$PATH" GIT_ALLOW_PROTOCOL='' GIT_TRACE="$_SCRATCH_CWD/trusted.trace" \
        spec_trusted_refs "$PWD"
)
run read_trusted_refs
assert_eq 0 "$STATUS"
assert_eq "refs/remotes/origin/$DEFAULT"$'\n'refs/remotes/origin/develop "$OUTPUT"
assert_not_contains "$(cat "$_SCRATCH_CWD/trusted.trace")" 'built-in: git fetch '
git config --unset remote.origin.promisor &&
    git update-ref -d refs/remotes/origin/develop || exit 1

it "the trusted constitution must name exactly one well-formed Rigor, even with no findings"
record T1
for rigor_lines in '' '- **Rigor**: light\n- **Rigor**: light\n' '- **Rigor**: light/full\n' '- **Rigor**: light1\n' \
    '- **Rigor**: light\n- **Rigor**:\n' '- **Rigor**: light\n- **Rigor**:   \n'; do
    { git show "$TRUSTED_TIP:.prdkit/memory/constitution.md" | sed '/\*\*Rigor\*\*:/d'; printf '%b' "$rigor_lines"; } |
        trusted_edit "refs/remotes/origin/$DEFAULT" .prdkit/memory/constitution.md
    run bash "$CHECK"
    assert_eq 1 "$STATUS" "Rigor lines [$rigor_lines] fail"
    assert_contains "$OUTPUT" "must name exactly one Rigor, light or full" "says why"
    git update-ref "refs/remotes/origin/$DEFAULT" "$TRUSTED_TIP"
done
{ git show "$TRUSTED_TIP:.prdkit/memory/constitution.md" | sed 's/^- \*\*Rigor\*\*: light/- **Rigor**: light (since the first release)/'; } |
    trusted_edit "refs/remotes/origin/$DEFAULT" .prdkit/memory/constitution.md
run bash "$CHECK"
assert_eq 3 "$STATUS" "a value followed by a note is still one Rigor"
git update-ref "refs/remotes/origin/$DEFAULT" "$TRUSTED_TIP"

it "a malformed tier is different from a missing tier"
for bad in '' T4 'T1/T3' 'T1-T3' 'T1x' 'T1, T3' 'T1; T3' 'T1 T3' '`T1' 'T1 / T3' 'T1 — T3/T2' \
    'T1 because T3 does not apply' 'T1·T3'; do
    record "$bad"
    run bash "$CHECK"
    assert_eq 1 "$STATUS" "**Tier**: $bad fails"
    assert_contains "$OUTPUT" 'malformed **Tier** value: expected **Tier**: T0–T3' "says why"
    assert_not_contains "$OUTPUT" "The record names no review tier"
done
printf '# Change: No tier\n' > specs/changes/001-greet.md
git commit -qam 'record' --amend
run bash "$CHECK"
assert_eq 1 "$STATUS"
assert_contains "$OUTPUT" 'The record names no review tier'
assert_not_contains "$OUTPUT" 'malformed **Tier** value'

it "a single tier can be followed by a separator or reason"
for claim in 'T1' "\`T1\`" 'T1 — a reason' "\`T1\`–a reason" 'T1-a reason' 'T1:a reason' \
    'T1; a reason' 'T1(a reason)' 'T1 · a reason' 'T1·a reason' 'T1 because tier three does not apply' \
    'T1 · **Parent**: T3-notes' 'T1 · a reason · **Parent**: T3-notes'; do
    record "$claim"
    run bash "$CHECK" --json
    assert_eq 3 "$STATUS" "**Tier**: $claim passes preview"
    assert_contains "$OUTPUT" '"tier":"T1"' "only the leading tier counts"
done

it "a tier reason can repeat its own tier but cannot name a different one"
record_floor() {
    source .prdkit/scripts/bash/spec-lib.sh
    source .prdkit/scripts/bash/review-policy-lib.sh
    record_tiers --floor < specs/changes/001-greet.md
}
while IFS='|' read -r claim expected_status expected_tier expected_floor; do
    record "$claim"
    run bash "$CHECK" --json
    assert_eq "$expected_status" "$STATUS" "**Tier**: $claim preview status"
    if [ "$expected_status" = 3 ]; then
        assert_contains "$OUTPUT" "\"tier\":\"$expected_tier\"" "only the leading tier counts"
    else
        assert_contains "$OUTPUT" 'malformed **Tier** value: expected **Tier**: T0–T3'
        assert_contains "$OUTPUT" "the reason names a different tier ($expected_tier)" "**Tier**: $claim names the conflict"
    fi
    run record_floor
    assert_eq 0 "$STATUS" "**Tier**: $claim history parse succeeds"
    assert_eq "$(printf '%b' "$expected_floor")" "$OUTPUT" "**Tier**: $claim retains every tier for the floor"
done <<'CASES'
T3 · the change sets the floor at T3 for any L0 edit|3|T3|T3\nT3
T3 — the constitution sets the floor at T3 for any L0 edit|3|T3|T3\nT3
T3 · L0 edit|3|T3|T3
`T2` · T2 and `T2`|3|T2|T2\nT2\nT2
T1 · T3|1|T3|T1\nT3
T3 · reason mentions T1 downgrade|1|T1|T3\nT1
T3 · T3 and T1|1|T1|T3\nT3\nT1
CASES

it "a label inside a Tags value cannot supply a tier claim or floor"
record T1
awk 'NR == 2 { print "**Tags**: sample **Tier**: T3" } { print }' \
    specs/changes/001-greet.md > specs/changes/001.tmp
mv specs/changes/001.tmp specs/changes/001-greet.md
git commit -qa --amend --no-edit >/dev/null
run bash "$CHECK" --json
assert_eq 3 "$STATUS"
assert_not_contains "$OUTPUT" 'more than one review tier'

it "an L0 edit is T3 whatever the first claim"
record T1
mkdir -p specs/product; echo '# Requirements' > specs/product/requirements.md
git add specs/product; git commit -qm "L0 edit" >/dev/null
record T1
run bash "$CHECK"
assert_eq 1 "$STATUS" "a T1 record with an L0 edit fails"
assert_contains "$OUTPUT" "its floor is T3, from its L0 edit (specs/product/requirements.md)" "names the L0 path"
git reset -q --hard "$REVIEWED"

it "the record's tier where the change left the base is a floor, even after the base closed it"
git checkout -q -b 004-floor "$DEFAULT"
mkdir -p specs/changes; printf '# Change: Floor\n\n**Tier**: T3\n\n## State\n' > specs/changes/004-floor.md
git add specs/changes; git commit -qm "T3 record on the base" >/dev/null
git update-ref "refs/remotes/origin/$DEFAULT" HEAD; FORK="$(git rev-parse HEAD)"
git rm -q specs/changes/004-floor.md; git commit -qm "the base closes it" >/dev/null
git update-ref "refs/remotes/origin/$DEFAULT" HEAD
git checkout -q -b 004-floor-branch "$FORK"
mkdir -p src; echo 'code' > src/floor.txt; git add src/floor.txt; git commit -qm code >/dev/null
printf '# Change: Floor\n\n**Tier**: T1\n\n## State\n\n' > specs/changes/004-floor.md
git commit -qam "lower to T1" >/dev/null
run bash "$CHECK" 004-floor
assert_eq 1 "$STATUS" "the start's T3 still binds"
assert_contains "$OUTPUT" "its floor is T3, from the change's start" "names the start"
git checkout -q 001-greet; git branch -q -D 004-floor 004-floor-branch
git update-ref "refs/remotes/origin/$DEFAULT" "$TRUSTED_TIP"

it "an approved repair of a malformed trusted tier can pass at T3"
REPAIR_PATH=specs/changes/001-greet.md
printf '# Change: Greeting\n\n**Tier**: T3 (includes the T2 lane)\n' |
    trusted_edit "refs/remotes/origin/$DEFAULT" "$REPAIR_PATH" || exit 1
git reset -q --hard origin/HEAD || exit 1
use_gh_stub || exit 1
REPAIR_PR=https://github.com/owner/repo/pull/7
REPAIR_WARNING="The record at the trusted base (origin/$DEFAULT) names no readable tier ($REPAIR_PATH); floor raised to T3"
for claim in T3 T2; do
    record "$claim"
    approve_head && fx_owner_review 7 APPROVED "$(git rev-parse HEAD)" || exit 1
    expected=1; [ "$claim" != T3 ] || expected=0
    run bash "$CHECK" --pr "$REPAIR_PR"
    assert_eq "$expected" "$STATUS" "a $claim repair PR"
    assert_contains "$OUTPUT" "Warning: $REPAIR_WARNING"
    if [ "$expected" = 0 ]; then
        assert_contains "$OUTPUT" 'PASS 001-greet: T3 review minimum met'
    else
        assert_contains "$OUTPUT" "The record claims $claim, but its floor is T3"
    fi
    run bash "$CHECK" --pr "$REPAIR_PR" --json
    assert_eq "$expected" "$STATUS" "a $claim repair PR (JSON)"
    assert_eq "$REPAIR_WARNING" "$(jq -r '.warnings[]?' <<< "$OUTPUT")"
    assert_eq "$expected" "$(jq '.problems | length' <<< "$OUTPUT")"
done
git reset -q --hard "$REVIEWED"
git update-ref "refs/remotes/origin/$DEFAULT" "$TRUSTED_TIP"

it "a readable tier is still the floor at the trusted base"
record T1
git show HEAD:specs/changes/001-greet.md | sed 's/\*\*Tier\*\*: T1/**Tier**: T3 — a reason for T3/' |
    trusted_edit "refs/remotes/origin/$DEFAULT" specs/changes/001-greet.md
run bash "$CHECK"
assert_eq 1 "$STATUS"
assert_contains "$OUTPUT" "its floor is T3, from the trusted base (origin/$DEFAULT)"
git update-ref "refs/remotes/origin/$DEFAULT" "$TRUSTED_TIP"

it "a self-declared T0 on code fails: T0 is checked against the trusted review-t0-paths"
record T0
run bash "$CHECK"
assert_eq 1 "$STATUS" "T0 with code and no T0 paths configured fails"
assert_contains "$OUTPUT" "lists no review-t0-paths, so T0 covers only the record and its validated closing metadata; this change also touches: src/app.txt" "says why"
assert_not_contains "$OUTPUT" "PASS 001-greet" "never the old claim-based pass"
TRUSTED_TIP="$(git rev-parse "refs/remotes/origin/$DEFAULT")"
{ git show "$TRUSTED_TIP:.prdkit/memory/config.md"; printf -- '- review-t0-paths: docs/, README.md\n'; } |
    trusted_edit "refs/remotes/origin/$DEFAULT" .prdkit/memory/config.md
run bash "$CHECK"
assert_eq 1 "$STATUS" "code outside the T0 paths still fails"
assert_contains "$OUTPUT" "not regular files under the trusted base's review-t0-paths" "says why"
assert_contains "$OUTPUT" "src/app.txt" "names the code path"
git update-ref "refs/remotes/origin/$DEFAULT" "$TRUSTED_TIP"

it "a branch cannot widen its own T0 paths; only docs under the trusted paths are T0"
git checkout -q -b 003-docs "$DEFAULT"
mkdir -p docs specs/changes; echo 'how to' > docs/guide.md; echo 'readme' > README.md
printf '# Change: Docs\n\n**Tier**: T0\n\n## State\n\n**Step**: review\n' > specs/changes/003-docs.md
git add -A >/dev/null; git commit -qm docs >/dev/null
run bash "$CHECK" 003-docs
assert_eq 1 "$STATUS" "no trusted T0 paths: docs are not T0 by name"
assert_contains "$OUTPUT" "this change also touches: README.md docs/guide.md" "names the docs"
printf '\n## Configuration\n- review-integration-branches: origin/develop\n- review-t0-paths: docs/, README.md, src/\n' > .prdkit/memory/config.md
git commit -qam "the branch lists its own T0 paths" >/dev/null
run bash "$CHECK" 003-docs
assert_eq 1 "$STATUS" "the branch's own config is not trusted"
assert_contains "$OUTPUT" ".prdkit/memory/config.md" "and editing the policy is never docs only"
git reset -q --hard HEAD~1
{ git show "$TRUSTED_TIP:.prdkit/memory/config.md"; printf -- '- review-t0-paths: docs/, README.md\n'; } |
    trusted_edit "refs/remotes/origin/$DEFAULT" .prdkit/memory/config.md
run bash "$CHECK" 003-docs
assert_eq 3 "$STATUS" "docs under the trusted T0 paths pass"
assert_contains "$OUTPUT" "PREVIEW" "says why"
NO_JQ="$(mktemp -d)"; track_tmp "$NO_JQ"; printf '#!/bin/sh\nexit 127\n' > "$NO_JQ/jq"; chmod +x "$NO_JQ/jq"
PATH="$NO_JQ:$PATH" run bash "$CHECK" 003-docs
assert_eq 3 "$STATUS" "a text preview needs no jq"
mkdir -p .prdkit/history/log; printf -- '- 2026-10-20 003-docs: docs — #3\n' > .prdkit/history/log/003-docs.md
git add .prdkit/history/log/003-docs.md; git commit -qm "the change's log entry" >/dev/null
run bash "$CHECK" 003-docs
assert_eq 3 "$STATUS" "the change's own log entry file is outside T0's paths, like the log"
chmod +x .prdkit/history/log/003-docs.md; git add .prdkit/history/log/003-docs.md; git commit -qm "executable entry" >/dev/null
run bash "$CHECK" 003-docs
assert_eq 1 "$STATUS" "an executable log entry fails"
assert_contains "$OUTPUT" ".prdkit/history/log/003-docs.md must stay a regular, non-executable file" "says why"
git reset -q --hard HEAD~2
chmod +x docs/guide.md; git commit -qam "executable doc" >/dev/null
run bash "$CHECK" 003-docs
assert_eq 1 "$STATUS" "an executable file is not docs only"
assert_contains "$OUTPUT" "docs/guide.md" "names it"
git reset -q --hard HEAD~1
ln -s ../src/app.txt docs/link.md; git add docs/link.md; git commit -qm "symlink doc" >/dev/null
run bash "$CHECK" 003-docs
assert_eq 1 "$STATUS" "a symlink is not docs only"
assert_contains "$OUTPUT" "docs/link.md" "names it"
git reset -q --hard HEAD~1
mkdir -p docs/sub; echo x > docs/sub/a.md; echo y > docsx.md; git add -A >/dev/null; git commit -qm "prefix edge" >/dev/null
run bash "$CHECK" 003-docs
assert_eq 1 "$STATUS" "a directory entry matches only paths inside it"
assert_contains "$OUTPUT" "docsx.md" "names the near miss"
assert_not_contains "$OUTPUT" "docs/sub/a.md" "nested docs are inside the entry"
git reset -q --hard HEAD~1
echo '# Product' > specs/product.md; git add specs/product.md; git commit -qm "L0" >/dev/null
run bash "$CHECK" 003-docs
assert_eq 1 "$STATUS" "an L0 spec edit is never T0"
git reset -q --hard HEAD~1
it "the optional L1 design summary is excluded from T0 even under a trusted prefix"
{ git show "$TRUSTED_TIP:.prdkit/memory/config.md"; printf -- '- review-t0-paths: docs/, README.md, specs/\n'; } |
    trusted_edit "refs/remotes/origin/$DEFAULT" .prdkit/memory/config.md
run bash "$CHECK" 003-docs
assert_eq 3 "$STATUS" "the docs-only branch passes native-gate structure checks"
printf '# UI design\n' > specs/design.md
git add specs/design.md; git commit -qm "L1 UI design"
run bash "$CHECK" 003-docs
assert_eq 1 "$STATUS" "the UI spec is L1 even under a trusted T0 prefix"
assert_contains "$OUTPUT" "or the L0/L1 spec): specs/design.md. Claim T1 or higher" "only the L1 path is rejected"
git reset -q --hard HEAD~1
mkdir -p specs/changes/003-docs
printf '# Supporting notes\n' > specs/changes/003-docs/notes.md
git add specs/changes/003-docs/notes.md; git commit -qm "add supporting docs under a trusted prefix"
run bash "$CHECK" 003-docs
assert_eq 3 "$STATUS" "supporting Markdown can qualify as T0 under review-t0-paths"
git reset -q --hard HEAD~1
git update-ref "refs/remotes/origin/$DEFAULT" "$TRUSTED_TIP"
git checkout -q 001-greet; git branch -q -D 003-docs

it "a branch may raise its tier but never lower it, even by a record-only commit after review"
record 'T3 — an earlier decision'
sed -i.bak 's/\*\*Tier\*\*: T3/**Tier**: T1/' specs/changes/001-greet.md && rm -f specs/changes/001-greet.md.bak
git commit -qam "lower the tier after review" >/dev/null
run bash "$CHECK" --json
assert_eq 1 "$STATUS" "a record-only T3-to-T1 commit does not drop the tier floor"
assert_contains "$OUTPUT" "The record claims T1, but its floor is T3, from commit" "names the lowering"
assert_contains "$OUTPUT" '"tier":"T3"' "the effective tier is the floor"
git reset -q --hard "$REVIEWED"
for competing in 'T1/T3' 'T1 / T3' 'T1 — T3/T2' 'T1 because T3 does not apply' 'T1 · T3'; do
    record "$competing"
    printf '# Repaired record\n\n**Tier**: T1\n' > specs/changes/001-greet.md
    git commit -qam "repair a malformed tier"
    run bash "$CHECK"
    assert_eq 1 "$STATUS" "a historical $competing cannot drop the floor"
    assert_contains "$OUTPUT" "The record claims T1, but its floor is T3, from commit"
    git reset -q --hard "$REVIEWED"
done
record T3
sed -i.bak 's/\*\*Tier\*\*: T3/**Tier**: T1 <!-- **Tier**: T0 -->/' specs/changes/001-greet.md && rm -f specs/changes/001-greet.md.bak
git commit -qam "a decoy tier" >/dev/null
run bash "$CHECK"
assert_eq 1 "$STATUS" "a second tier field, even in a comment, fails"
assert_contains "$OUTPUT" "The record names more than one review tier" "says why"
git reset -q --hard HEAD~1
record T1
sed -i.bak 's/\*\*Tier\*\*: T1/**Tier**: T2/' specs/changes/001-greet.md && rm -f specs/changes/001-greet.md.bak
git commit -qam "raise the tier" >/dev/null
run bash "$CHECK"
assert_contains "$OUTPUT" "PREVIEW" "checked at the raised tier"
git reset -q --hard HEAD~1
# The trusted base's copy of the record is a floor too, for a change merged with its record open.
git show HEAD:specs/changes/001-greet.md | sed 's/\*\*Tier\*\*: T1/**Tier**: T2/' |
    trusted_edit "refs/remotes/origin/$DEFAULT" specs/changes/001-greet.md
run bash "$CHECK"
assert_eq 1 "$STATUS" "a tier below the trusted base's record fails"
assert_contains "$OUTPUT" "The record claims T1, but its floor is T2, from the trusted base (origin/$DEFAULT)" "names the trusted floor"
git update-ref "refs/remotes/origin/$DEFAULT" "$TRUSTED_TIP"

it "untouched records do not affect the carrier's tier"
git checkout -q -b multiple-records "$DEFAULT"
OTHER=specs/changes/002-other.md
RENAMED=specs/changes/004-renamed.md
mkdir -p specs/changes
printf '# Change: Other\n\n**Tier**: T3\n' > "$OTHER"
printf '# Change: Low\n\n**Tier**: T1\n' > specs/changes/003-low.md
git add specs/changes; git commit -qm "open records on the base"
MULTI_BASE="$(git rev-parse HEAD)"
git update-ref "refs/remotes/origin/$DEFAULT" "$MULTI_BASE"
record T1
CARRIER_HEAD="$(git rev-parse HEAD)"
run bash "$CHECK" --json 001-greet
assert_eq 3 "$STATUS"
assert_contains "$OUTPUT" '"tier":"T1"'

it "a target sync does not attribute a record imported unchanged from the target"
SYNC=specs/changes/005-target-only.md
printf '# Change: Target maintenance\n\n**Tier**: T3\n' |
    trusted_edit "refs/remotes/origin/$DEFAULT" "$SYNC" || exit 1
git merge -qm "sync the target" origin/HEAD || exit 1
run bash "$CHECK" --json 001-greet
assert_eq 3 "$STATUS"
assert_contains "$OUTPUT" '"tier":"T1"'
assert_not_contains "$OUTPUT" "$SYNC"
git reset -q --hard "$CARRIER_HEAD"

it "a target sync does not scan the format of a record it imports unchanged"
SYNC_TARGET="$(git rev-parse origin/HEAD)"
printf '# Change: Target maintenance\n\n**Tier**: T3\n\n## State\n**Review**: old\n' |
    trusted_edit "refs/remotes/origin/$DEFAULT" "$SYNC" || exit 1
git merge -qm "sync a record with obsolete format" origin/HEAD || exit 1
run bash "$CHECK" --json 001-greet
assert_eq 3 "$STATUS"
assert_contains "$OUTPUT" '"tier":"T1"'
assert_not_contains "$OUTPUT" 'Unsupported **Review** field in change record history'
git reset -q --hard "$CARRIER_HEAD"
git update-ref "refs/remotes/origin/$DEFAULT" "$SYNC_TARGET"

it "a target-sync resolution counts even if a later commit restores the target entry"
git merge -q --no-commit origin/HEAD >/dev/null 2>&1 || exit 1
printf '\nMerge-only edit.\n' >> "$SYNC"
git add "$SYNC"; git commit -qm "resolve the target sync with a record edit"
git checkout origin/HEAD -- "$SYNC" && git commit -qm "restore the target entry" || exit 1
assert_eq '' "$(git diff --name-only origin/HEAD HEAD -- "$SYNC")" "no resolution survives in the head tree"
run bash "$CHECK" --json 001-greet
assert_eq 1 "$STATUS"
assert_contains "$OUTPUT" '"tier":"T3"'
assert_contains "$OUTPUT" "its floor is T3, from the trusted base (origin/$DEFAULT) ($SYNC)"
git reset -q --hard "$CARRIER_HEAD"
git update-ref "refs/remotes/origin/$DEFAULT" "$MULTI_BASE"

it "supporting Markdown under a change directory is not a change record"
SUPPORT=specs/changes/001-greet/notes.md
printf '# Supporting notes\n\n**Tier**: T3\n\n## State\n**Review**: notes, not a record field\n' |
    trusted_edit "refs/remotes/origin/$DEFAULT" "$SUPPORT" || exit 1
git merge -qm "sync supporting notes" origin/HEAD || exit 1
printf '\nMore notes.\n' >> "$SUPPORT"
git commit -qam "revise supporting notes"
run bash "$CHECK" --json 001-greet
assert_eq 3 "$STATUS"
assert_not_contains "$OUTPUT" 'change record history'
assert_not_contains "$OUTPUT" 'names no readable tier'
git reset -q --hard "$CARRIER_HEAD"
git update-ref "refs/remotes/origin/$DEFAULT" "$MULTI_BASE"

it "downgrading another open record requires its trusted tier"
printf '# Change: Other\n\n**Tier**: T1\n' > "$OTHER"
git commit -qam "lower the other record"
run bash "$CHECK" --json 001-greet
assert_eq 1 "$STATUS"
assert_contains "$OUTPUT" '"tier":"T3"'
assert_contains "$OUTPUT" "its floor is T3, from the trusted base (origin/$DEFAULT) ($OTHER)"
use_gh_stub; approve_head
run bash "$CHECK" --json --pr https://github.com/owner/repo/pull/7 001-greet
assert_eq 1 "$STATUS" "a publisher's exact-head approval is not sufficient"
assert_contains "$OUTPUT" '"authority":"host"'
assert_contains "$OUTPUT" "T3 also requires a review-owner APPROVED review"
git reset -q --hard "$CARRIER_HEAD"

it "a deleted-and-recreated record counts even with no net diff for it"
git rm -q "$OTHER"; git commit -qm "delete the other record"
git show "$MULTI_BASE:$OTHER" > "$OTHER"
git add "$OTHER"; git commit -qm "recreate the other record"
run bash "$CHECK" --json 001-greet
assert_eq 1 "$STATUS"
assert_contains "$OUTPUT" '"tier":"T3"'
assert_contains "$OUTPUT" "its floor is T3, from the trusted base (origin/$DEFAULT) ($OTHER)"
git reset -q --hard "$CARRIER_HEAD"

it "a non-carrier change discarded by a merge still counts"
git checkout -q -b side-record-edit
git rm -q "$OTHER"; git commit -qm "remove the other record on the side branch"
git checkout -q multiple-records
git commit --allow-empty -qm "advance the carrier branch"
git merge -qs ours side-record-edit
run bash "$CHECK" --json 001-greet
assert_eq 1 "$STATUS"
assert_contains "$OUTPUT" "its floor is T3, from the trusted base (origin/$DEFAULT) ($OTHER)"
git reset -q --hard "$CARRIER_HEAD"
git branch -q -D side-record-edit

it "a candidate merge without a common base refuses, but a target-boundary import still scans its root"
# The imported root has no parent; its child and the merge both keep the same tree.
IMPORT_TREE="$(git rev-parse 'HEAD^{tree}')" || exit 1
IMPORT_ROOT="$(git commit-tree "$IMPORT_TREE" -m "initial imported snapshot")" || exit 1
IMPORT_TIP="$(git commit-tree "$IMPORT_TREE" -p "$IMPORT_ROOT" -m "unchanged imported snapshot")" || exit 1
git merge -qs ours --allow-unrelated-histories "$IMPORT_TIP" || exit 1
run bash "$CHECK" --json 001-greet
assert_eq 1 "$STATUS"
assert_contains "$OUTPUT" "fetch the complete local history, trees and record blobs"
git reset -q --hard "$CARRIER_HEAD" || exit 1
IMPORT_TARGET="$(git commit-tree "$MULTI_BASE^{tree}" -p "$MULTI_BASE" -m 'advance target')" || exit 1
git update-ref "refs/remotes/origin/$DEFAULT" "$IMPORT_TARGET" &&
    git merge -qs ours --allow-unrelated-histories "$IMPORT_TIP" "$IMPORT_TARGET" || exit 1
assert_eq '' "$(git diff --name-only "$MULTI_BASE" HEAD -- "$OTHER")" "the record is absent from the net diff"
run bash "$CHECK" --json 001-greet
assert_eq 1 "$STATUS"
assert_contains "$OUTPUT" '"tier":"T3"'
assert_contains "$OUTPUT" "its floor is T3, from the trusted base (origin/$DEFAULT) ($OTHER)"
git reset -q --hard "$CARRIER_HEAD" &&
    git update-ref "refs/remotes/origin/$DEFAULT" "$MULTI_BASE" || exit 1

it "both sides of a non-carrier rename count"
git mv "$OTHER" "$RENAMED"; git commit -qm "rename the other record"
run bash "$CHECK" --json 001-greet
assert_eq 1 "$STATUS"
assert_contains "$OUTPUT" '"tier":"T3"'
assert_contains "$OUTPUT" "its floor is T3, from the trusted base (origin/$DEFAULT) ($OTHER)"
git reset -q --hard "$CARRIER_HEAD"
git show "$MULTI_BASE:$OTHER" | trusted_edit "refs/remotes/origin/$DEFAULT" "$RENAMED"
git mv specs/changes/003-low.md "$RENAMED"; git commit -qm "move to a path with a trusted record"
run bash "$CHECK" --json 001-greet
assert_eq 1 "$STATUS"
assert_contains "$OUTPUT" '"tier":"T3"'
assert_contains "$OUTPUT" "its floor is T3, from the trusted base (origin/$DEFAULT) ($RENAMED)"
git reset -q --hard "$CARRIER_HEAD"
git update-ref "refs/remotes/origin/$DEFAULT" "$MULTI_BASE"

it "a non-carrier supplies a floor from a candidate-only tier"
printf '# Change: New\n\n**Tier**: T3\n' > "$RENAMED"
git add "$RENAMED"; git commit -qm "add a non-carrier record"
RAISED="$(git rev-parse --short=12 HEAD)"
run bash "$CHECK" --json 001-greet
assert_eq 1 "$STATUS"
assert_contains "$OUTPUT" '"tier":"T3"'
assert_contains "$OUTPUT" "its floor is T3, from commit $RAISED ($RENAMED)"
git reset -q --hard "$CARRIER_HEAD"

it "the highest branch sibling tier survives lowering and deletion"
SIBLING=specs/changes/005-transient.md
use_gh_stub || exit 1
highest=T1
for tier in T1 T2 T3 T1 deleted; do
    if [ "$tier" = deleted ]; then
        git rm -q -- "$SIBLING" || exit 1
    else
        printf '# Change: Transient sibling\n\n**Tier**: %s\n' "$tier" > "$SIBLING"
        git add -- "$SIBLING" || exit 1
    fi
    git commit -qm "sibling: $tier" && approve_head || exit 1
    if [[ "$tier" = T[0-3] && "$tier" > "$highest" ]]; then
        highest="$tier"
        raised="$(git rev-parse --short=12 HEAD)"
        blob="$(git rev-parse "HEAD:$SIBLING")"
    fi
    run bash "$CHECK" --json --pr https://github.com/owner/repo/pull/7 001-greet
    assert_contains "$OUTPUT" '"authority":"host"'
    assert_contains "$OUTPUT" "\"tier\":\"$highest\"" "effective tier after $tier"
    if [ "$highest" = T1 ]; then
        assert_eq 0 "$STATUS" "publisher approval suffices at T1"
    else
        assert_eq 1 "$STATUS" "T1 under-declares after $tier"
        assert_contains "$OUTPUT" "its floor is $highest, from commit $raised ($SIBLING)"
    fi
    if [ "$highest" = T3 ]; then
        assert_contains "$OUTPUT" "T3 also requires a review-owner APPROVED review"
    fi
done

it "an unreadable historical sibling blob fails even after deletion"
object="$(git rev-parse --git-path "objects/${blob:0:2}/${blob:2}")"
mv -- "$object" "$_SCRATCH_CWD/missing-sibling-blob" || exit 1
run bash "$CHECK" 001-greet
mv -- "$_SCRATCH_CWD/missing-sibling-blob" "$object" || exit 1
assert_eq 1 "$STATUS"
assert_contains "$OUTPUT" "Cannot validate the change record format: fetch the complete local history, trees and record blobs"
assert_not_contains "$OUTPUT" "Invalid change record text in history"
git reset -q --hard "$CARRIER_HEAD"

it "renaming and lowering a high-tier sibling keeps the old revision's tier"
printf '# Change: Sibling before the move\n\n**Tier**: T3\n' > "$SIBLING"
git add -- "$SIBLING"; git commit -qm "add a high-tier sibling"
raised="$(git rev-parse --short=12 HEAD)"
git mv "$SIBLING" "$RENAMED"
printf '# Change: Sibling before the move\n\n**Tier**: T1\n' > "$RENAMED"
git commit -qam "rename and lower the sibling"
run bash "$CHECK" 001-greet
assert_eq 1 "$STATUS"
assert_contains "$OUTPUT" "its floor is T3, from commit $raised ($SIBLING)"
git reset -q --hard "$CARRIER_HEAD"

it "a branch-only merge resolution raises the floor even after it is discarded"
git checkout -qb sibling-resolution
git commit --allow-empty -qm "advance the resolution branch"
git checkout -q multiple-records
git commit --allow-empty -qm "advance the carrier branch"
git merge -q --no-ff --no-commit sibling-resolution >/dev/null 2>&1 || exit 1
printf '# Change: Merge resolution\n\n**Tier**: T3\n' > "$SIBLING"
git add -- "$SIBLING"; git commit -qm "merge with a high-tier sibling"
raised="$(git rev-parse --short=12 HEAD)"
git rm -q -- "$SIBLING"; git commit -qm "remove the merge edit"
run bash "$CHECK" 001-greet
assert_eq 1 "$STATUS"
assert_contains "$OUTPUT" "its floor is T3, from commit $raised ($SIBLING)"
git reset -q --hard "$CARRIER_HEAD"
git branch -q -D sibling-resolution

it "an older target revision contributes only if the branch touched the sibling there"
printf '# Change: Target record before removal\n\n**Tier**: T3\n' |
    trusted_edit "refs/remotes/origin/$DEFAULT" "$SIBLING" || exit 1
old_target="$(git rev-parse origin/HEAD)"
target_tree="$(git rev-parse "$MULTI_BASE^{tree}")"
new_target="$(git commit-tree "$target_tree" -p "$old_target" -m 'target removes sibling')" || exit 1
git update-ref "refs/remotes/origin/$DEFAULT" "$new_target" || exit 1
for touch in unchanged deleted; do
    tree="$old_target^{tree}"
    [ "$touch" != deleted ] || tree="$target_tree"
    side="$(git commit-tree "$tree" -p "$old_target" -m "sibling $touch on branch")" || exit 1
    merged="$(git commit-tree "$CARRIER_HEAD^{tree}" -p "$side" -p "$new_target" -m 'sync target and keep carrier')" || exit 1
    run bash "$CHECK" --json --head "$merged" 001-greet
    if [ "$touch" = unchanged ]; then
        assert_eq 3 "$STATUS" "a clean sync does not count the older target's tier"
        assert_contains "$OUTPUT" '"tier":"T1"'
    else
        assert_eq 1 "$STATUS" "the pre-deletion blob counts even though no trusted snapshot contains it"
        assert_contains "$OUTPUT" "its floor is T3, from commit ${old_target:0:12} ($SIBLING)"
    fi
done
git update-ref "refs/remotes/origin/$DEFAULT" "$MULTI_BASE"

automatic_record_state() { # base left right
    if [ "$2" = "$3" ] || [ "$3" = "$1" ]; then printf '%s\n' "$2"
    elif [ "$2" = "$1" ]; then printf '%s\n' "$3"
    else printf '%s\n' conflict; fi
}

merge_record_floor() { # base left right result
    if [ "$(automatic_record_state "$1" "$2" "$3")" != "$4" ] && [[ "$2 $3 $4" = *T3* ]]; then
        printf '%s\n' T3
    else
        printf '%s\n' T1
    fi
}

set_sibling_state() {
    if [ "$1" = absent ]; then
        git rm -q -f --ignore-unmatch -- "$SIBLING"
    else
        printf '# Change: Merge sibling\n\n**Tier**: %s\n' "$1" > "$SIBLING" &&
            git add -- "$SIBLING"
    fi
}

assert_merge_record_floor() { # expected tier, case label; read gate output/status
    local expected_status=3
    [ "$1" != T3 ] || expected_status=1
    assert_eq "$expected_status" "$STATUS" "$2: gate status"
    assert_contains "$OUTPUT" "\"tier\":\"$1\"" "$2: tier floor"
}

it "a sibling pre-image counts when only a candidate merge deletes it"
printf '# Change: Sibling inherited from the older target\n\n**Tier**: T3\n' |
    trusted_edit "refs/remotes/origin/$DEFAULT" "$SIBLING" || exit 1
old_target="$(git rev-parse origin/HEAD)"
target_tree="$(git rev-parse "$MULTI_BASE^{tree}")"
new_target="$(git commit-tree "$target_tree" -p "$old_target" -m 'target independently removes sibling')" || exit 1
side="$(git commit-tree "$old_target^{tree}" -p "$old_target" -m 'advance candidate on older target')" || exit 1
git update-ref "refs/remotes/origin/$DEFAULT" "$new_target" || exit 1
use_gh_stub || exit 1
for touch in unchanged deleted; do
    git checkout -q --detach "$side" &&
        git merge -q --no-ff --no-commit "$CARRIER_HEAD" >/dev/null 2>&1 || exit 1
    assert_file "$SIBLING" "the automatic merge keeps the inherited sibling"
    result=T3
    if [ "$touch" = deleted ]; then git rm -q -- "$SIBLING" || exit 1; result=absent; fi
    git commit -qm "merge candidates with sibling $touch" &&
        git merge -qm "sync the current target" "$new_target" &&
        approve_head || exit 1
    assert_eq '' "$(git diff --name-only "$new_target" HEAD -- "$SIBLING")" "no sibling change in the net diff"
    run bash "$CHECK" --json --pr https://github.com/owner/repo/pull/7 001-greet
    expected_tier="$(merge_record_floor absent T3 absent "$result")"
    assert_contains "$OUTPUT" "\"tier\":\"$expected_tier\"" "round 1 ($touch): tier floor"
    if [ "$expected_tier" = T1 ]; then
        assert_eq 0 "$STATUS" "a clean merge and target sync exclude the inherited tier"
    else
        assert_eq 1 "$STATUS" "merge-only deletion preserves the sibling's tier"
        assert_contains "$OUTPUT" "its floor is T3, from commit ${side:0:12} ($SIBLING)"
    fi
done

it "a clean candidate merge can apply a sibling deletion from the target"
git checkout -q --detach "$old_target" &&
    git checkout "$CARRIER_HEAD" -- specs/changes/001-greet.md &&
    git commit -qm 'carry the T1 record on the older target' || exit 1
older_candidate="$(git rev-parse HEAD)" || exit 1
git checkout -q --detach "$new_target" &&
    printf 'unrelated\n' > side.md && git add side.md && git commit -qm 'advance on the current target' || exit 1
newer_candidate="$(git rev-parse HEAD)" || exit 1
git checkout -q --detach "$older_candidate" &&
    git merge -qm 'merge the candidate based on the current target' "$newer_candidate" || exit 1
assert_eq '' "$(git diff --name-only "$new_target" HEAD -- "$SIBLING")" "the automatic deletion has no net diff"
run bash "$CHECK" --json 001-greet
assert_merge_record_floor "$(merge_record_floor T3 T3 absent absent)" "round 2 (automatic target deletion)"

it "the automatic merge comparison refuses unreadable record objects"
blob="$(git rev-parse "$old_target:$SIBLING")" || exit 1
object="$(git rev-parse --git-path "objects/${blob:0:2}/${blob:2}")" || exit 1
mv -- "$object" "$_SCRATCH_CWD/missing-merge-blob" || exit 1
run bash "$CHECK" --json 001-greet
mv -- "$_SCRATCH_CWD/missing-merge-blob" "$object" || exit 1
assert_eq 1 "$STATUS"
assert_contains "$OUTPUT" "fetch the complete local history, trees and record blobs"

it "candidate merge record floors agree with the three-way oracle"
# Each candidate inherits its own target snapshot; neither edits the sibling.
# The final target sync has no sibling diff against the target, so only the
# candidate merge can contribute a sibling floor.
for base_state in absent T1 T3; do
    git checkout -q --detach "$MULTI_BASE" &&
        set_sibling_state "$base_state" &&
        git commit -qm "common snapshot: $base_state" --allow-empty || exit 1
    merge_base="$(git rev-parse HEAD)" || exit 1
    for left_state in absent T1 T3; do
        git checkout -q --detach "$merge_base" &&
            set_sibling_state "$left_state" &&
            git commit -qm "left snapshot: $left_state" --allow-empty || exit 1
        left_target="$(git rev-parse HEAD)" || exit 1
        git checkout "$CARRIER_HEAD" -- specs/changes/001-greet.md &&
            git commit -qm 'carry the T1 record on the left' || exit 1
        left="$(git rev-parse HEAD)" || exit 1
        for right_state in absent T1 T3; do
            git checkout -q --detach "$merge_base" &&
                set_sibling_state "$right_state" &&
                git commit -qm "right snapshot: $right_state" --allow-empty || exit 1
            right_target="$(git rev-parse HEAD)" || exit 1
            git commit -qm 'advance the right candidate' --allow-empty || exit 1
            right="$(git rev-parse HEAD)" || exit 1
            git checkout -q --detach "$left_target" &&
                git merge -qs ours --no-ff --no-commit "$right_target" >/dev/null 2>&1 &&
                set_sibling_state absent && git commit -qm 'integrate the target snapshots' &&
                git update-ref "refs/remotes/origin/$DEFAULT" HEAD || exit 1
            automatic="$(automatic_record_state "$base_state" "$left_state" "$right_state")"
            for result in absent T1 T3; do
                label="base=$base_state left=$left_state right=$right_state result=$result"
                git checkout -q --detach "$left" || exit 1
                run git merge -q --no-ff --no-commit "$right"
                git rev-parse -q --verify MERGE_HEAD >/dev/null || { printf '%s\n' "$OUTPUT"; exit 1; }
                if [ "$automatic" = conflict ]; then
                    assert_eq 1 "$STATUS" "$label: Git reports a conflict"
                    assert_contains "$(git ls-files -u -- "$SIBLING")" "$SIBLING" "$label: the sibling is unmerged"
                else
                    assert_eq 0 "$STATUS" "$label: Git merges cleanly"
                    merged_snapshot="$right_target"
                    [ "$automatic" != "$left_state" ] || merged_snapshot="$left_target"
                    run git diff --cached --quiet "$merged_snapshot" -- "$SIBLING"
                    assert_eq 0 "$STATUS" "$label: Git produces the automatic record state"
                fi
                set_sibling_state "$result" && git commit -qm "merge candidates: $result" &&
                    git merge -qs ours --no-ff --no-commit origin/HEAD >/dev/null 2>&1 &&
                    set_sibling_state absent && git commit -qm 'sync the current target' || exit 1
                run bash "$CHECK" --json 001-greet
                assert_merge_record_floor "$(merge_record_floor "$base_state" "$left_state" "$right_state" "$result")" "$label"
            done
        done
    done
done
git checkout -q multiple-records &&
    git update-ref "refs/remotes/origin/$DEFAULT" "$MULTI_BASE" || exit 1

it "editing another record without changing its tier still raises the floor"
printf '\n## Notes\n\nA clarification.\n' >> "$OTHER"
git commit -qam "clarify the other record"
run bash "$CHECK" --json 001-greet
assert_eq 1 "$STATUS"
assert_contains "$OUTPUT" '"tier":"T3"'
assert_contains "$OUTPUT" "its floor is T3, from the trusted base (origin/$DEFAULT) ($OTHER)"
OTHER_EDIT="$(git rev-parse HEAD)"

it "each unparseable tier in a touched LF-valid trusted record contributes a T3 floor"
for trusted_text in '# No tier\n' '**Tier**: T4\n' '**Tier**: T1 — includes T2\n' \
    '**Tier**: T3\n**Tier**: T1\n'; do
    printf '%b' "$trusted_text" | trusted_edit "refs/remotes/origin/$DEFAULT" "$OTHER" || exit 1
    run bash "$CHECK" --json 001-greet
    assert_eq 1 "$STATUS" "the carrier declares T1 with trusted input [$trusted_text]"
    assert_eq "The record at the trusted base (origin/$DEFAULT) names no readable tier ($OTHER); floor raised to T3" \
        "$(jq -r '.warnings[]?' <<< "$OUTPUT")"
    assert_eq 1 "$(jq '.problems | length' <<< "$OUTPUT")" "the low declaration is the only problem"
    assert_contains "$OUTPUT" "its floor is T3, from the trusted base (origin/$DEFAULT) ($OTHER)"
    git update-ref "refs/remotes/origin/$DEFAULT" "$MULTI_BASE"
done

it "invalid LF text and non-regular trusted entries block even a T3 carrier"
record T3
for trusted_input in missing-lf crlf symlink gitlink tree; do
    git checkout -q --detach "$MULTI_BASE" && git rm -q "$OTHER" || exit 1
    case "$trusted_input" in
        missing-lf) printf '**Tier**: T3' > "$OTHER" && git add "$OTHER" || exit 1 ;;
        crlf) printf '**Tier**: T3\r\n' > "$OTHER" && git add "$OTHER" || exit 1 ;;
        symlink) ln -s 001-greet.md "$OTHER" && git add "$OTHER" || exit 1 ;;
        gitlink) git update-index --add --cacheinfo "160000,$MULTI_BASE,$OTHER" || exit 1 ;;
        tree)
            mkdir "$OTHER" && printf '# Notes\n' > "$OTHER/notes.md" &&
                git add "$OTHER/notes.md" || exit 1 ;;
    esac
    git commit -qm "trusted record: $trusted_input" &&
        git update-ref "refs/remotes/origin/$DEFAULT" HEAD &&
        git checkout -q multiple-records || exit 1
    run bash "$CHECK" --json 001-greet
    assert_eq 1 "$STATUS" "$trusted_input blocks a carrier declaring T3"
    assert_eq "The record at the trusted base (origin/$DEFAULT) names no readable tier ($OTHER), so the trusted minimum is unknown; fix it there first" \
        "$(jq -r '.problems[]?' <<< "$OUTPUT")" "$trusted_input remains a trusted record problem"
    assert_eq '' "$(jq -r '.warnings[]?' <<< "$OUTPUT")" "$trusted_input is not a tier warning"
done
git reset -q --hard "$OTHER_EDIT"
git update-ref "refs/remotes/origin/$DEFAULT" "$MULTI_BASE"

it "unusual names stay intact and unavailable trusted objects say to fetch, not repair"
git reset -q --hard "$CARRIER_HEAD"
ODD=$'specs/changes/006-odd%0A\tname\n.md'
QUOTED='"specs/changes/006-odd%0A\tname\n.md"'
printf '# Change: Candidate copy\n\n**Tier**: T1\n' > "$ODD"
git add -- "$ODD"; git commit -qm "touch a record with an unusual name"
printf '# Change: Trusted copy\n\n**Tier**: T3\n' |
    trusted_edit "refs/remotes/origin/$DEFAULT" "$ODD" || exit 1
run bash "$CHECK" 001-greet
assert_eq 1 "$STATUS"
assert_contains "$OUTPUT" "its floor is T3, from the trusted base (origin/$DEFAULT) ($QUOTED)"
record T3
blob="$(git rev-parse "origin/HEAD:$ODD")"
object="$(git rev-parse --git-path "objects/${blob:0:2}/${blob:2}")"
mv -- "$object" "$_SCRATCH_CWD/missing-tier-blob" || exit 1
run bash "$CHECK" --json 001-greet
mv -- "$_SCRATCH_CWD/missing-tier-blob" "$object" || exit 1
assert_eq 1 "$STATUS" "an unreadable object blocks even a T3 declaration"
assert_contains "$(jq -r '.problems[]' <<< "$OUTPUT")" "Cannot read $QUOTED at the trusted base (origin/$DEFAULT): fetch"
assert_eq '' "$(jq -r '.warnings[]?' <<< "$OUTPUT")"
git reset -q --hard "$OTHER_EDIT"
git update-ref "refs/remotes/origin/$DEFAULT" "$MULTI_BASE"

it "the import base and the change's start also supply non-carrier floors"
git update-ref "refs/remotes/origin/$DEFAULT" "$TRUSTED_TIP"
git update-ref refs/remotes/origin/develop "$MULTI_BASE"
run bash "$CHECK" --json --base origin/develop 001-greet
assert_eq 1 "$STATUS"
assert_contains "$OUTPUT" "its floor is T3, from the base (origin/develop) ($OTHER)"
git checkout -q --detach "$MULTI_BASE"
git rm -q "$OTHER"; git commit -qm "the integration branch closes the other record"
git update-ref refs/remotes/origin/develop HEAD
run bash "$CHECK" --json --head "$OTHER_EDIT" --base origin/develop 001-greet
assert_eq 1 "$STATUS"
assert_contains "$OUTPUT" "its floor is T3, from the change's start ${MULTI_BASE:0:12} ($OTHER)"
git update-ref -d refs/remotes/origin/develop
git checkout -q 001-greet; git branch -q -D multiple-records

it "the closing commit deletes the record and appends the log; the last record still decides"
record T1
git rm -q specs/changes/001-greet.md; mkdir -p .prdkit/history/log; printf -- '- 2026-10-18 001-greet: warmer greeting — R-01 — #1\n' > .prdkit/history/log/001-greet.md
git add .prdkit/history/log; git commit -qm close >/dev/null
run bash "$CHECK" --json
assert_eq 3 "$STATUS" "passes after the record is deleted"
assert_contains "$OUTPUT" '"result":"preview","change":"001-greet"' "JSON result"
assert_contains "$OUTPUT" '"record_only":false' "the merge carries code"
git reset -q --hard HEAD^
git rm -q specs/changes/001-greet.md
mkdir -p .prdkit/history
printf -- '- 2026-10-18 001-greet: direct folded close\n' > .prdkit/history/log.md
git add .prdkit/history/log.md; git commit -qm 'unsupported direct close'
run bash "$CHECK"
assert_eq 1 "$STATUS"
assert_contains "$OUTPUT" 'use the current per-change entry format'
git reset -q --hard HEAD^
it "the head and change id can be given, as CI does for a pull request"
git checkout -q "$DEFAULT"
run bash "$CHECK" --head 001-greet --base "origin/$DEFAULT" 001-greet
assert_eq 3 "$STATUS" "explicit head, base and id"
run bash "$CHECK"
assert_eq 2 "$STATUS" "the default branch is not a change id"
run bash "$CHECK" --head 001-greet 002-other
assert_contains "$OUTPUT" "No change record specs/changes/002-other.md" "an unknown change fails"

finish
