#!/usr/bin/env bash
#
# Behavioral tests for scripts/build-review-package.sh:
#   - round numbering: first call creates round-1, second call round-2
#   - the package covers the FULL multi-commit BASE..HEAD range (the HEAD~1
#     failure mode — only the last commit's diff — must not reappear)
#   - JSON output shape: {"ROUND":N,"BASE_SHA":"...","HEAD_SHA":"...","PACKAGE_DIR":"...","REPORT_PATH":"..."}
#   - raw packages go to the gitignored .prdkit/cache/evidence/, never specs/
#   - revision and usage errors exit non-zero
#   - --since needs BASE to be the change's current merge base with a trusted integration branch,
#     accepts an earlier head a squash or rebase left out of HEAD's history, and the JSON carries

set -euo pipefail
source "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
source "$TESTS_DIR/review-package-fixtures.sh" || exit 1

SCRIPT="$PK_ROOT/scripts/build-review-package.sh"
STATUS=0; OUTPUT="" # assigned by run() in lib.sh

# A fixture repo: an initial commit (the BASE), then two commits touching different files.
setup_fixture_repo() {
    local d
    d="$(mktemp -d)"
    d="$(cd "$d" && pwd -P)"
    git -C "$d" init -q
    git -C "$d" config user.email t@example.com
    git -C "$d" config user.name test
    echo "seed" > "$d/seed.txt"
    printf '.prdkit/cache/\n' > "$d/.gitignore"
    git -C "$d" add -A
    git -C "$d" commit -q -m "init"
    echo "$d"
}

it "First call creates round-1, second call creates round-2"
dir="$(setup_fixture_repo)"; track_tmp "$dir"
BASE="$(git -C "$dir" rev-parse HEAD)"
echo "first change" > "$dir/alpha.txt"
git -C "$dir" add -A && git -C "$dir" commit -q -m "change: add alpha"
echo "second change" > "$dir/beta.txt"
git -C "$dir" add -A && git -C "$dir" commit -q -m "change: add beta"

PKG="$dir/.prdkit/cache/evidence/001-demo/reviews"
out1="$(cd "$dir" && bash "$SCRIPT" 001-demo "$BASE")"
assert_file "$PKG/round-1/commits.txt" "round-1 commits.txt written"
assert_file "$PKG/round-1/diffstat.txt" "round-1 diffstat.txt written"
assert_file "$PKG/round-1/diff.patch" "round-1 diff.patch written"
assert_eq "absent" "$([ -e "$dir/specs" ] && echo present || echo absent)" "nothing written under specs/"
assert_eq "" "$(git -C "$dir" status --porcelain --untracked-files=all -- .prdkit)" "package is gitignored"
assert_not_contains "$(cat "$PKG/round-1/context-gaps.txt")" "specs/design.md" "no missing context for an absent design summary"

FIX_BASE="$(git -C "$dir" rev-parse HEAD)"
echo "fix" >> "$dir/alpha.txt"
git -C "$dir" add -A && git -C "$dir" commit -q -m "change: fix alpha"
out2="$(cd "$dir" && bash "$SCRIPT" 001-demo "$FIX_BASE")"
assert_file "$PKG/round-2/diff.patch" "round-2 diff.patch written"
assert_eq "absent" "$([ -d "$PKG/round-3" ] && echo present || echo absent)" "no round-3 after two calls"

it "Output JSON reports ROUND, PACKAGE_DIR and REPORT_PATH"
assert_contains "$out1" '"ROUND":1' "first call reports ROUND 1"
assert_contains "$out1" "\"PACKAGE_DIR\":\"$PKG/round-1\"" "first call reports the absolute round-1 package dir"
assert_contains "$out1" "\"REPORT_PATH\":\"$PKG/round-1/report.md\"" "report lands next to its package"
assert_contains "$out2" '"ROUND":2' "second call reports ROUND 2"
assert_contains "$out2" "\"BASE_SHA\":\"$FIX_BASE\",\"HEAD_SHA\":\"$(git -C "$dir" rev-parse HEAD)\"" "both ends resolved to the hashes a Review line records"

it "diff.patch and commits.txt cover the full multi-commit range"
patch="$(cat "$PKG/round-1/diff.patch")"
assert_contains "$patch" "first change" "diff.patch contains the FIRST commit's change"
assert_contains "$patch" "second change" "diff.patch contains the SECOND commit's change"
commits="$(cat "$PKG/round-1/commits.txt")"
assert_contains "$commits" "change: add alpha" "commits.txt lists the first commit"
assert_contains "$commits" "change: add beta" "commits.txt lists the second commit"
diffstat="$(cat "$PKG/round-1/diffstat.txt")"
assert_contains "$diffstat" "alpha.txt" "diffstat.txt covers alpha.txt"
assert_contains "$diffstat" "beta.txt" "diffstat.txt covers beta.txt"

it "Round numbering is independent per change and works from a subdirectory"
mkdir -p "$dir/sub"
out3="$(cd "$dir/sub" && bash "$SCRIPT" 002-other "$BASE")"
assert_contains "$out3" '"ROUND":1' "a different change starts at round 1"
assert_file "$dir/.prdkit/cache/evidence/002-other/reviews/round-1/diff.patch" "002-other round-1 package written at the repo root"

it "An unignored cache is reported"
rm "$dir/.gitignore"
warn="$(cd "$dir" && bash "$SCRIPT" 003-warn "$BASE" 2>&1 >/dev/null)"
assert_contains "$warn" "not gitignored" "missing ignore entry warned"

it "Bad revision is an error"
output="$(cd "$dir" && bash "$SCRIPT" 001-demo deadbeef1234 2>&1)" && status=$? || status=$?
assert_eq "1" "$status" "unresolvable BASE_SHA exits 1"
assert_contains "$output" "does not resolve" "error names the bad revision"

it "Missing arguments and a non-change id are errors"
(cd "$dir" && bash "$SCRIPT" 001-demo 2>/dev/null) && status=$? || status=$?
assert_eq "1" "$status" "missing BASE_SHA exits 1"
(cd "$dir" && bash "$SCRIPT" "specs/features/001-demo" "$BASE" 2>/dev/null) && status=$? || status=$?
assert_eq "1" "$status" "a feature directory path is not a change id"

# The trusted integration branch is origin/HEAD, which a clone sets up; a fixture sets it up by hand.
trust() { # repo, branch: make origin/HEAD point at origin/<branch>, which tracks <branch>'s tip
    git -C "$1" update-ref "refs/remotes/origin/$2" "$2"
    git -C "$1" symbolic-ref refs/remotes/origin/HEAD "refs/remotes/origin/$2"
}
trust_at() { # repo, branch, rev: the same, with the remote branch at an explicit commit
    git -C "$1" update-ref "refs/remotes/origin/$2" "$3"
    git -C "$1" symbolic-ref refs/remotes/origin/HEAD "refs/remotes/origin/$2"
}

it "Selected context is frozen at HEAD; evidence is copied and indexed; focused delta keeps full context"
printf 'dirty working copy\n' > "$dir/alpha.txt"
mkdir -p "$dir/results"
printf 'command: test; revision: %s; exit: 0; PASS\n' "$(git -C "$dir" rev-parse HEAD)" > "$dir/results/check.txt"
trust_at "$dir" "$(git -C "$dir" symbolic-ref --short HEAD)" "$BASE"
out="$(cd "$dir" && bash "$SCRIPT" 004-prepared "$BASE" --since "$FIX_BASE" --context alpha.txt --evidence results/check.txt)"
prepared="$dir/.prdkit/cache/evidence/004-prepared/reviews/round-1"
assert_contains "$out" "\"SINCE_SHA\":\"$FIX_BASE\"" "focused range resolved"
assert_contains "$(cat "$prepared/diff.patch")" 'second change' "full diff retained"
assert_not_contains "$(cat "$prepared/delta.patch")" 'second change' "delta excludes earlier unaffected source"
assert_contains "$(cat "$prepared/delta.patch")" '+fix' "delta contains fix"
assert_eq "$(git -C "$dir" show HEAD:alpha.txt)" "$(cat "$prepared/context/alpha.txt")" "context ignores dirty worktree"
printf 'overwritten\n' > "$dir/results/check.txt"
assert_contains "$(cat "$prepared/evidence/check.txt")" 'exit: 0; PASS' "evidence remains the packaged copy"
assert_contains "$(cat "$prepared/manifest.tsv")" "$(git -C "$dir" hash-object --no-filters "$prepared/evidence/check.txt")" "inventory binds exact copied bytes"
assert_contains "$(cat "$prepared/index.md")" 'not proof of completion' "preflight does not claim semantic readiness"

it "Colliding 255-byte evidence basenames retain distinct names, bytes and provenance"
# Keep the long inputs and round paths out of the other fixture.
collision_dir="$(setup_fixture_repo)"; track_tmp "$collision_dir"
collision_base="$(git -C "$collision_dir" rev-parse HEAD)"
printf 'evidence fixture\n' > "$collision_dir/seed.txt"
git -C "$collision_dir" commit -qam 'change for evidence'
base_package="$PKG"
package_collision_case "$collision_dir" "$SCRIPT" 010-evidence-limit "$collision_base"
PKG="$base_package"

it "optional design context is read from the reviewed commit, not the worktree"
mkdir -p "$dir/specs"
design=specs/design.md
printf '# UI design\n\n## Direction\n\nCommitted direction.\n' > "$dir/$design"
git -C "$dir" add "$design"; git -C "$dir" commit -qm design
design_head="$(git -C "$dir" rev-parse HEAD)"
printf '\nUncommitted direction.\n' >> "$dir/$design"
out="$(cd "$dir" && bash "$SCRIPT" 009-design "$BASE")"
design_pkg="$(jq -r .PACKAGE_DIR <<< "$out")"
design_artifact="$(awk -F '\t' '$3 == "specs/design.md" && $7 == "reference-proposed" { print $1 }' "$design_pkg/context-manifest.tsv")"
assert_file "$design_pkg/$design_artifact" "design packaged as canon"
assert_eq "$(git -C "$dir" show "$design_head:$design")" "$(cat "$design_pkg/$design_artifact")" "design is bound to reviewed bytes"
assert_contains "$(cat "$design_pkg/context-manifest.tsv")" "$design_head"$'\t'"$design"$'\t'"$(git -C "$dir" rev-parse "$design_head:$design")" "context binds the design path, commit and blob"
git -C "$dir" restore -- "$design"

it "Bad context, path traversal, directories and symlinks fail before a round is allocated"
ln -s results "$dir/linked"
for path in ../outside /outside results linked/check.txt results/missing; do
    run bash -c 'cd "$1" && bash "$2" 005-invalid "$3" --evidence "$4"' _ "$dir" "$SCRIPT" "$BASE" "$path"
    assert_eq 1 "$STATUS" "rejects evidence $path"
done
run bash -c 'cd "$1" && bash "$2" 005-invalid "$3" --context results/check.txt' _ "$dir" "$SCRIPT" "$BASE"
assert_eq 1 "$STATUS" 'untracked context cannot masquerade as HEAD content'
assert_eq absent "$([ -e "$dir/.prdkit/cache/evidence/005-invalid" ] && echo present || echo absent)" 'invalid input leaves no round'

it "A focused range starts in HEAD's history, before HEAD"
run bash -c 'cd "$1" && bash "$2" 006-invalid "$3" --since HEAD' _ "$dir" "$SCRIPT" "$BASE"
assert_eq 1 "$STATUS" 'unchanged head cannot request a focused round'
run bash -c 'cd "$1" && bash "$2" 006-invalid HEAD "$3"' _ "$dir" "$SCRIPT" "$BASE"
assert_eq 1 "$STATUS" 'backwards full range rejected'

# A change reviewed at PREV, then the base merged in: the new BASE (the merge base) is newer than PREV.
mr="$(setup_fixture_repo)"; track_tmp "$mr"
g() { git -C "$mr" "$@"; }
pkg_of() { printf '%s' "$1" | sed -n 's/.*"PACKAGE_DIR":"\([^"]*\)".*/\1/p'; }
printf '1\n2\n3\n4\n5\n' > "$mr/shared.txt"; g add -A; g commit -q -m shared
MAIN="$(g symbolic-ref --short HEAD)"; START="$(g rev-parse HEAD)"
g checkout -q -b 007-merged
echo v1 > "$mr/feature.txt"; printf '1\n2\nbranch\n4\n5\n' > "$mr/shared.txt"; g add -A; g commit -q -m 'feature v1'
PREV="$(g rev-parse HEAD)"
g checkout -q "$MAIN"
echo 'from the base' > "$mr/base.txt"; printf '1\n2\n3\n4\nbase five\n' > "$mr/shared.txt"; g add -A; g commit -q -m 'base work'
g checkout -q 007-merged; g merge -q --no-edit "$MAIN" >/dev/null
echo v2 > "$mr/feature.txt"; g commit -q -am 'feature v2'
trust "$mr" "$MAIN"
MERGED_BASE="$(g merge-base "$MAIN" HEAD)"

it "After the base is merged in, --since takes the earlier head; the delta leaves out what the base brought"
out="$(cd "$mr" && bash "$SCRIPT" 007-merged "$MERGED_BASE" --since "$PREV")"
pkg="$(pkg_of "$out")"
assert_contains "$out" "\"SINCE_SHA\":\"$PREV\"" "an earlier head older than BASE is accepted"
assert_contains "$(cat "$pkg/delta.patch")" '+v2' "delta shows the commit since PREV"
assert_not_contains "$(cat "$pkg/delta.patch")" 'from the base' "delta leaves out a file the base brought"
assert_not_contains "$(cat "$pkg/delta.patch")" 'base five' "delta leaves out the base's edit to a shared file"
assert_contains "$(cat "$pkg/diff.patch")" '+branch' "full diff still covers the whole change"
assert_contains "$(cat "$pkg/index.md")" "without what the base brought: HEAD against" "index says what the delta covers"
assert_contains "$(cat "$pkg/manifest.tsv")" "automatic merge of $MERGED_BASE into $PREV" "inventory names the delta's source"
run bash -c 'cd "$1" && bash "$2" 007-merged "$3" --since "$4"' _ "$mr" "$SCRIPT" "$START" "$PREV"
assert_eq 1 "$STATUS" "the round-1 base is no longer the merge base: refused"
assert_contains "$OUTPUT" "BASE must be the change's current merge base" "refusal says what BASE must be"
assert_contains "$OUTPUT" "origin/$MAIN=$MERGED_BASE" "refusal names the merge base to pass"

it "Conflict resolutions after a base merge show in the delta, even one that keeps the reviewed side"
PREV2="$(g rev-parse HEAD)"
g checkout -q "$MAIN"
echo 'more from the base' > "$mr/base2.txt"; printf '1\n2\nbase three\n4\nbase five\n' > "$mr/shared.txt"; g add -A; g commit -q -m 'base conflict'
trust "$mr" "$MAIN"
g checkout -q 007-merged
g merge -q --no-edit "$MAIN" >/dev/null 2>&1 || true
printf '1\n2\nbranch\n4\nbase five\n' > "$mr/shared.txt"; g add -A; g commit -q --no-edit
MERGED_BASE2="$(g merge-base "$MAIN" HEAD)"
out="$(cd "$mr" && bash "$SCRIPT" 007-merged "$MERGED_BASE2" --since "$PREV2")"
pkg="$(pkg_of "$out")"
assert_contains "$(cat "$pkg/delta.patch")" '-base three' "the resolution that kept the reviewed line shows"
assert_not_contains "$(cat "$pkg/delta.patch")" 'more from the base' "the base's clean additions stay out"
assert_contains "$(cat "$pkg/index.md")" "That merge conflicts on shared.txt" "index names the conflicted path"

it "A commit in the base's history as --since gives the whole change"
# Independent structural variant: an identical completed round for 007-merged is now refused.
out="$(cd "$mr" && bash "$SCRIPT" 008-full-since "$MERGED_BASE2" --since "$START")"
pkg="$(pkg_of "$out")"
assert_eq "$(cat "$pkg/diff.patch")" "$(cat "$pkg/delta.patch")" "delta equals the full diff"
assert_contains "$(cat "$pkg/index.md")" "is in the base's history" "index says why"

it "Without merge-tree --write-tree, the delta is the change's own commits and names the merges to check"
FAKE="$(mktemp -d)"; track_tmp "$FAKE"
# shellcheck disable=SC2016  # the stub's own $a and $@, expanded when it runs
printf '#!/bin/sh\nfor a in "$@"; do [ "$a" = merge-tree ] && { echo "usage: git merge-tree <base-tree> <branch1> <branch2>" >&2; exit 129; }; done\nexec "%s" "$@"\n' "$(command -v git)" > "$FAKE/git"
chmod +x "$FAKE/git"
MERGE1="$(g rev-parse "$PREV2^")"
trust "$mr" "$MAIN"
out="$(cd "$mr" && PATH="$FAKE:$PATH" bash "$SCRIPT" 007-merged "$MERGED_BASE" "$PREV2" --since "$PREV")"
pkg="$(pkg_of "$out")"
assert_contains "$(cat "$pkg/delta.patch")" '+v2' "fallback delta shows the commit since PREV"
assert_not_contains "$(cat "$pkg/delta.patch")" 'from the base' "fallback delta leaves out what the base brought"
# A combined (--cc) or first-parent (-m) diff of the clean merge would carry this base line.
assert_not_contains "$(cat "$pkg/delta.patch")" 'base five' "no merge diff carries base lines into the fallback delta"
assert_not_contains "$(cat "$pkg/delta.patch")" "commit $MERGE1" "the fallback delta leaves the merge commit out"
assert_contains "$(cat "$pkg/index.md")" "the automatic merge was unavailable (merge-tree --write-tree needs Git 2.38+ and full history)" "index says the fallback is in use"
assert_contains "$(cat "$pkg/index.md")" "check merge $MERGE1 in the full diff" "index names the merge to check"
MERGE2="$(g rev-parse HEAD)"
echo v3 > "$mr/feature.txt"; g commit -q -am 'feature v3'
out="$(cd "$mr" && PATH="$FAKE:$PATH" bash "$SCRIPT" 007-merged "$MERGED_BASE2" --since "$PREV2")"
pkg="$(pkg_of "$out")"
assert_contains "$(cat "$pkg/delta.patch")" '+v3' "after a conflicted merge, the fallback delta shows the later commit"
# A plain PREV2..HEAD diff, or a first-parent diff of the merge, would carry this base file.
assert_not_contains "$(cat "$pkg/delta.patch")" 'more from the base' "and nothing the base brought"
assert_not_contains "$(cat "$pkg/delta.patch")" "commit $MERGE2" "the resolving merge stays out of the delta"
assert_contains "$(cat "$pkg/index.md")" "check merge $MERGE2 in the full diff" "index names the resolving merge"

it "A --since outside HEAD's history is accepted: a squash or rebase leaves the reviewed head behind"
sq="$(setup_fixture_repo)"; track_tmp "$sq"
q() { git -C "$sq" "$@"; }
SQMAIN="$(q symbolic-ref --short HEAD)"
printf '1\n2\n3\n4\n5\n6\n7\n8\n9\n' > "$sq/shared.txt"; q add -A; q commit -q -m shared; SQSTART="$(q rev-parse HEAD)"
q checkout -q -b 009-squash
echo one > "$sq/a.txt"; q add -A; q commit -q -m one
echo two > "$sq/b.txt"; q add -A; q commit -q -m two; REVIEWED_HEAD="$(q rev-parse HEAD)"
q reset -q --soft "$SQSTART"; q commit -q -m squashed
echo fix >> "$sq/b.txt"; q commit -q -am fix
trust "$sq" "$SQMAIN"
out="$(cd "$sq" && bash "$SCRIPT" 009-squash "$SQSTART" --since "$REVIEWED_HEAD")"
pkg="$(pkg_of "$out")"
assert_contains "$out" "\"SINCE_SHA\":\"$REVIEWED_HEAD\"" "the pre-squash head is accepted"
assert_contains "$(cat "$pkg/delta.patch")" '+fix' "squash: the delta holds the fix"
assert_not_contains "$(cat "$pkg/delta.patch")" '+one' "squash: and nothing reviewed before"
q checkout -q "$SQMAIN"; printf '1\n2\n3\n4\n5\n6\n7\n8\nbase nine\n' > "$sq/shared.txt"; q commit -q -am 'base moves'
trust "$sq" "$SQMAIN"
q checkout -q 009-squash; SQUASHED="$(q rev-parse HEAD)"
q rebase -q "$SQMAIN" >/dev/null 2>&1
echo again >> "$sq/a.txt"; q commit -q -am 'fix after rebase'
out="$(cd "$sq" && bash "$SCRIPT" 009-squash "$(q merge-base "$SQMAIN" HEAD)" --since "$SQUASHED")"
pkg="$(pkg_of "$out")"
assert_contains "$(cat "$pkg/delta.patch")" '+again' "rebase: the delta holds the fix"
assert_not_contains "$(cat "$pkg/delta.patch")" '+fix' "rebase: and not what was reviewed before it"
assert_not_contains "$(cat "$pkg/delta.patch")" 'base nine' "rebase: nor what the new base brought"
assert_contains "$(cat "$pkg/index.md")" "the automatic merge of" "rebase: the delta is against the automatic merge"
run bash -c 'cd "$1" && bash "$2" 009-squash HEAD~1 --since HEAD' _ "$sq" "$SCRIPT"
assert_eq 1 "$STATUS" 'HEAD itself is no earlier head'
assert_contains "$OUTPUT" "--since must be an earlier reviewed head, not HEAD" 'refusal explained'

# The scenario behind the --since BASE check: R is reviewed, X is not, then the base is merged in.
#   main0 --- M ---------+
#     \                   \
#      R --- X --- ------ Mb --- H     (branch 001-x; M is the true merge base with main)
bm="$(setup_fixture_repo)"; track_tmp "$bm"
b() { git -C "$bm" "$@"; }
BMAIN="$(b symbolic-ref --short HEAD)"
b checkout -q -b 001-x
echo reviewed > "$bm/r.txt"; b add -A; b commit -q -m R; R="$(b rev-parse HEAD)"
echo evil > "$bm/evil.txt"; b add -A; b commit -q -m X; X="$(b rev-parse HEAD)"
b checkout -q "$BMAIN"
echo base > "$bm/m.txt"; b add -A; b commit -q -m M; M="$(b rev-parse HEAD)"
b checkout -q 001-x; b merge -q --no-edit "$BMAIN" >/dev/null; Mb="$(b rev-parse HEAD)"
echo fix > "$bm/fix.txt"; b add -A; b commit -q -m fix; H="$(b rev-parse HEAD)"
trust "$bm" "$BMAIN"
cd_run() { run bash -c 'cd "$1" && shift && bash "$@"' _ "$bm" "$SCRIPT" "$@"; }

it "--since refuses a BASE that is the branch's own merge commit"
cd_run 001-x "$Mb" "$H" --since "$R"
assert_eq 1 "$STATUS" "the branch's merge commit is not the merge base"
assert_contains "$OUTPUT" "BASE must be the change's current merge base" "refusal names the rule"
assert_not_contains "$OUTPUT" "whole change" "no package is described as complete"
assert_eq absent "$([ -e "$bm/.prdkit/cache/evidence/001-x" ] && echo present || echo absent)" "no round is allocated"

it "--since refuses a BASE that is a plain branch commit"
cd_run 001-x "$X" "$H" --since "$R"
assert_eq 1 "$STATUS" "an unreviewed branch commit is not the merge base"
assert_contains "$OUTPUT" "BASE must be the change's current merge base" "refusal names the rule"
cd_run 001-x "$R" "$H" --since "$R"
assert_eq 1 "$STATUS" "the reviewed head itself is not the merge base either"
assert_eq absent "$([ -e "$bm/.prdkit/cache/evidence/001-x" ] && echo present || echo absent)" "no round is allocated"

it "--since with the true merge base still works after a base merge, and shows the unreviewed commit"
out="$(cd "$bm" && bash "$SCRIPT" 001-x "$M" "$H" --since "$R")"
pkg="$(pkg_of "$out")"
assert_contains "$(cat "$pkg/delta.patch")" 'evil' "the unreviewed commit is in the delta"
assert_contains "$(cat "$pkg/delta.patch")" '+fix' "so is the fix"
assert_not_contains "$(cat "$pkg/delta.patch")" '+base' "the base's own change is not"
assert_contains "$(cat "$pkg/diff.patch")" 'evil' "the full diff carries it too"
assert_not_contains "$(cat "$pkg/index.md")" "whole change" "the index never claims a complete change"

it "--since with no trusted integration branch is refused; a full package still builds"
b symbolic-ref --delete refs/remotes/origin/HEAD
cd_run 001-x "$M" "$H" --since "$R"
assert_eq 1 "$STATUS" "no origin/HEAD, nothing to check BASE against"
assert_contains "$OUTPUT" "needs a trusted integration branch" "refusal says why"
b symbolic-ref refs/remotes/origin/HEAD refs/remotes/origin/missing
cd_run 001-x "$M" "$H" --since "$R"
assert_eq 1 "$STATUS" "an origin/HEAD that resolves to no commit trusts nothing"
out="$(cd "$bm" && bash "$SCRIPT" 001-x "$M" "$H")"
assert_contains "$out" "\"BASE_SHA\":\"$M\"" "without --since the package still builds"
assert_contains "$(cat "$(pkg_of "$out")/diff.patch")" 'evil' "and carries the whole range"

it "--since refuses two best merge bases before allocating a review round"
# Mb merged X and M. The target independently merges the same parents in reverse.
cross_target="$(b commit-tree "$Mb^{tree}" -p "$M" -p "$X" -m 'parallel merge')"
trust_at "$bm" "$BMAIN" "$cross_target"
assert_eq 2 "$(b merge-base --all "$cross_target" "$H" | wc -l | tr -d ' ')" 'criss-cross fixture'
# Pass the very base a single-result lookup would choose.
cd_run 010-cross "$(b merge-base "$cross_target" "$H")" "$H" --since "$R"
assert_eq 1 "$STATUS" "ambiguous focused package refused" || :
assert_contains "$OUTPUT" "multiple merge bases" "refusal explains the ambiguous start" || :
assert_eq absent "$([ -e "$bm/.prdkit/cache/evidence/010-cross" ] && echo present || echo absent)" "no round allocated" || :

it "--since can use a unique integration base despite an ambiguous default"
b checkout -q --detach "$cross_target"
mkdir -p "$bm/.prdkit/memory"
printf '## Configuration\n- review-integration-branches: origin/integration\n' > "$bm/.prdkit/memory/config.md"
b add .prdkit/memory/config.md; b commit -qm 'configure integration on default'
trust_at "$bm" main "$(b rev-parse HEAD)"
# R precedes X, so neither of the default ref's two best bases (X and M) is R.
b update-ref refs/remotes/origin/integration "$R"
b checkout -q 001-x
cd_run 010-integration "$R" "$H" --since "$X"
assert_eq 0 "$STATUS" "unique configured ref builds: $OUTPUT" || :
if [ "$STATUS" = 0 ]; then
    assert_eq refs/remotes/origin/integration "$(cut -f4 "$(pkg_of "$OUTPUT")/completed.tsv")" 'round records the matching ref'
fi

it "--since accepts the merge base with a configured integration branch"
b checkout -q "$BMAIN"
mkdir -p "$bm/.prdkit/memory"
printf '# Config\n\n## Configuration\n\n- review-integration-branches: origin/release\n' > "$bm/.prdkit/memory/config.md"
b add -A; b commit -q -m 'config'; CONFIG="$(b rev-parse HEAD)"
b update-ref refs/remotes/origin/release "$M"
trust_at "$bm" "$BMAIN" "$CONFIG"
b checkout -q 001-x
out="$(cd "$bm" && bash "$SCRIPT" 011-configured "$M" "$H" --since "$R")"
assert_contains "$(cat "$(pkg_of "$out")/delta.patch")" 'evil' "origin/release, named in origin/HEAD's committed config, is trusted"
cd_run 001-x "$X" "$H" --since "$R"
assert_eq 1 "$STATUS" "and a branch commit is still refused"

it "a changed submodule pin appears in both patches and the diffstat despite ignore=all"
pins="$(setup_fixture_repo)"; track_tmp "$pins"
pg() { git -C "$pins" "$@"; }
old="$(pg rev-parse HEAD)"
pg config -f .gitmodules submodule.dep.path vendor/dep
pg add .gitmodules
pg update-index --add --cacheinfo "160000,$old,vendor/dep"
pg commit -qm baseline
pinbase="$(pg rev-parse HEAD)"
trust_at "$pins" main "$pinbase"
pg config submodule.dep.ignore all
echo 'other work' >> "$pins/seed.txt"
pg add seed.txt
pg commit -qm reviewed
reviewed="$(pg rev-parse HEAD)"
pg update-index --cacheinfo "160000,$reviewed,vendor/dep"
pg commit -qm 'update pin'
out="$(cd "$pins" && bash "$SCRIPT" 012-pins "$pinbase" --since "$reviewed")"
pkg="$(pkg_of "$out")"
for patch in diff.patch delta.patch; do
    assert_contains "$(cat "$pkg/$patch")" "+Subproject commit $reviewed" "$patch shows updated pin"
done
assert_contains "$(cat "$pkg/diffstat.txt")" 'vendor/dep' "diffstat names submodule"

it "dispatch packages carry the installed prompt and level rules for spec-only and code changes"
dispatch="$(make_inited_project)"; track_tmp "$dispatch"
dg() { git -C "$dispatch" "$@"; }
prompt_path=.prdkit/templates/review-prompt-template.md
levels_path=.prdkit/workflows/spec.md
mkdir -p "$dispatch/specs/changes" "$dispatch/src"
printf '# Spec\n\n- **R-01 Export** — A copy is available.\n' > "$dispatch/specs/SPEC.md"
printf 'no export yet\n' > "$dispatch/src/example.txt"
printf '# Export\n\n## Acceptance\n\nR-01: A copy is available.\n' > "$dispatch/specs/changes/015-export.md"
dg add -A; dg commit -qm baseline
dispatch_base="$(dg rev-parse HEAD)"
dg checkout -qb 015-spec
printf '# Spec\n\n- **R-01 Export** — An empty result can be downloaded.\n' > "$dispatch/specs/SPEC.md"
dg commit -qam 'set export direction'
spec_head="$(dg rev-parse HEAD)"
dg checkout -qb 016-code "$dispatch_base"
printf 'example implementation\n' > "$dispatch/src/example.txt"
dg commit -qam 'change code only'

# As prescribed at dispatch, snapshot the tracked installed files. The structural builder
# does not render the prompt or select a separate prompt based on changed paths.
package_dispatch() {
    (cd "$dispatch" && bash .prdkit/scripts/bash/build-review-package.sh 015-export "$dispatch_base" "$1" \
        --context "$prompt_path" --context "$levels_path")
}
out="$(package_dispatch "$spec_head")"; spec_pkg="$(pkg_of "$out")"
out="$(package_dispatch HEAD)"; code_pkg="$(pkg_of "$out")"
assert_contains "$(cat "$spec_pkg/diff.patch")" '+++ b/specs/SPEC.md' "spec edit is in the reviewed diff"
assert_not_contains "$(cat "$spec_pkg/diff.patch")" 'src/example.txt' "spec package has no code change"
assert_contains "$(cat "$code_pkg/diff.patch")" '+++ b/src/example.txt' "control reviews code"
spec_prompt="$(cat "$spec_pkg/context/$prompt_path")"
assert_contains "$spec_prompt" 'judge each line at its edited level' "spec-only package carries the level rule"
assert_contains "$spec_prompt" "\`defer: implementing PR\`" "spec-only package carries the advisory tag"
assert_contains "$spec_prompt" 'unobservable acceptance' "spec-only package distinguishes real defects"
assert_contains "$spec_prompt" '../workflows/spec.md#what-earns-a-line' "prompt points at the packaged rules"
assert_contains "$(cat "$spec_pkg/context/$levels_path")" '## What earns a line' "rules are readable beside the prompt"
run cmp -s "$spec_pkg/context/$prompt_path" "$code_pkg/context/$prompt_path"
assert_eq 0 "$STATUS" "code review gets only the same shared prompt"
assert_contains "$(cat "$code_pkg/context/$prompt_path")" 'Verdict: PASS' "code review retains its verdict format"

it "an incomplete patch cannot complete a review round"
shim="$(mktemp -d)"; track_tmp "$shim"
# Simulate a generator returning success after writing no patch.
cat > "$shim/git" <<'SH'
#!/bin/sh
case " $* " in *" diff "*" --binary "*) exit 0 ;; esac
exec "$REAL_GIT" "$@"
SH
chmod +x "$shim/git"
cd "$pins"
run env PATH="$shim:$PATH" REAL_GIT="$(command -v git)" bash "$SCRIPT" 013-incomplete "$pinbase"
assert_eq 1 "$STATUS" "incomplete patch refused"
assert_contains "$OUTPUT" 'path inventory differs'
run test ! -e "$pins/.prdkit/cache/evidence/013-incomplete/reviews/round-1/completed.tsv"
assert_eq 0 "$STATUS" "no completed binding"

it "a valid full patch cannot mask an incomplete focused patch"
cat > "$shim/git" <<'SH'
#!/bin/sh
case " $* " in *" diff "*" --binary $FOCUSED_FROM "*) exit 0 ;; esac
exec "$REAL_GIT" "$@"
SH
run env PATH="$shim:$PATH" REAL_GIT="$(command -v git)" FOCUSED_FROM="$reviewed" \
    bash "$SCRIPT" 014-incomplete-focus "$pinbase" --since "$reviewed"
assert_eq 1 "$STATUS" "focused patch independently refused"
assert_contains "$OUTPUT" 'path inventory differs'
round="$pins/.prdkit/cache/evidence/014-incomplete-focus/reviews/round-1"
assert_contains "$(cat "$round/diff.patch")" "+Subproject commit $reviewed" "full patch was complete"
run test ! -e "$round/completed.tsv"; assert_eq 0 "$STATUS" "no completed binding"

it "focused views retain the starting promise without preloading unrelated parts"
focus="$(setup_fixture_repo)"; track_tmp "$focus"
cd "$focus" || exit 1
package_context_fixture 021-focus
mkdir -p specs/parts/p1-labels specs/architecture specs/decisions specs/product/journeys src tests
cat >> specs/architecture.md <<'MD'

| Part | Purpose | Journeys |
|---|---|---|
| P1 Labels | Store labels | J-01 |
| P4 Viewer | Display old labels | J-01 |
| P10 Export | Separate component | J-10 |

| Risk | Comparison |
|---|---|
| P10 timeout | Contrast with the fallback in J-01 |
MD
printf '# J-01 Read a label\n\n## Success\n\nPrevious labels remain readable.\n' > specs/product/journeys/j-01-read.md
printf '# J-10 Export\n\nExports are sorted.\n' > specs/product/journeys/j-10-export.md
printf '# P4 Viewer\n\n## Interfaces\n\nUse the historical label.\n' > specs/parts/p4-viewer.md
printf '# P10 Export\n\n## Interfaces\n\nExport sorted labels.\n' > specs/parts/p10-export.md
printf 'before\n' > src/label
printf 'before\n' > tests/label
printf '## Acceptance\n\nRetain the original label.\n' >> specs/changes/021-focus.md
printf '# Constraints\n\n- **C-01 Keep labels**: Never erase the old label.\n' > specs/product/constraints.md
printf '# Decisions\n\n## D-01 Preserve names\n\nA historical label is immutable.\n' > specs/architecture/decisions.md
printf '# D-02 Archive\n\n## Decision\n\nRetain the archived key.\n\n## Revisit\n\nOnly with owner consent.\n' > specs/decisions/D-02.md
printf '# P1 Labels — archive\n\n## Security\n\nProtect the archived key (D-02).\n' > specs/parts/p1-labels/archive.md
cat > specs/parts/p1-labels.md <<'MD'
# P1 Labels

**Code**: `src/label`

## Security
Storage must protect previous labels (D-01, C-01).

## Verification
Check a duplicate label twice.

## Interfaces
Label clients require a stable key.
MD
cat > specs/parts/p2-other.md <<'MD'
# P2 Elsewhere

**Code**: src/other

```
**Code**: `src/label`
```
MD
printf '# P3 Clients\n\n**Code**: tests/label\n\n## Verification\n\nCheck the client fixture.\n' > specs/parts/p3-clients.md
awk 'BEGIN {for (i=0;i<1200;i++) print "Unrelated canon remains available."}' >> specs/parts/p2-other.md
git add -A
git commit -qm 'existing label promises'
main="$(git symbolic-ref --short HEAD)"
start="$(git rev-parse HEAD)"
trust "$focus" "$main"
git checkout -qb 021-focus
printf 'after\n' > src/label
printf 'after\n' > tests/label
printf '# Prior only\n\n## Old guarantee\n\nKeep the original key.\n' > specs/architecture/temporary.md
git add specs/architecture/temporary.md
git commit -qam 'change label'
first="$(git rev-parse HEAD)"
out="$(bash "$SCRIPT" 021-focus "$start" --lens security --lens test --lens design)"
pack="$(pkg_of "$out")"
assert_contains "$(cat "$pack/index.md")" 'Required full context' 'ordinary route still preserves its fallback'
assert_not_contains "$(cat "$pack/focus/core.md")" 'Full review required' 'large unrelated canon alone need not trigger fallback'
assert_contains "$(cat "$pack/focus/core.md")" 'Retain the original label.'
assert_contains "$(cat "$pack/focus/core.md")" 'policy .prdkit/memory/constitution.md'
assert_contains "$(cat "$pack/focus/lens-security.md")" 'Storage must protect'
assert_contains "$(cat "$pack/focus/lens-security.md")" 'A historical label is immutable.'
assert_contains "$(cat "$pack/focus/lens-security.md")" 'Retain the archived key.'
assert_contains "$(cat "$pack/focus/lens-security.md")" 'Only with owner consent.'
assert_not_contains "$(cat "$pack/focus/lens-security.md")" 'Check a duplicate label twice'
assert_contains "$(cat "$pack/focus/lens-test.md")" 'Test change: tests/label'
assert_contains "$(cat "$pack/focus/lens-test.md")" 'Reason: initial review'
assert_contains "$(cat "$pack/focus/lens-test.md")" 'Check a duplicate label twice'
assert_contains "$(cat "$pack/focus/lens-design.md")" 'Label clients require'
assert_contains "$(cat "$pack/focus/lens-design.md")" 'P1 → J-01'
assert_contains "$(cat "$pack/focus/lens-design.md")" 'Previous labels remain readable.'
assert_contains "$(cat "$pack/focus/lens-design.md")" 'J-01 → P4'
assert_not_contains "$(cat "$pack/focus/lens-design.md")" 'J-01 → P10' 'risk comparisons are not part mappings'
assert_not_contains "$(cat "$pack/focus/sections.tsv")" 'p10-export.md'
assert_contains "$(cat "$pack/focus/sections.tsv")" 'specs/parts/p4-viewer.md'
assert_contains "$(cat "$pack/focus/sections.tsv")" 'specs/product/journeys/j-01-read.md'
assert_not_contains "$(cat "$pack/focus/sections.tsv")" 'j-10-export'
assert_not_contains "$(cat "$pack"/focus/*.md)" 'Unrelated canon'
assert_contains "$(cat "$pack/context-manifest.tsv")" 'p2-other.md' 'full source available'
assert_contains "$(cat "$pack/manifest.tsv")" 'focus/lens-security.md'
run bash "$SCRIPT" 021-focus "$start" --lens ../outside
assert_eq 1 "$STATUS" 'invalid name refused'

it "custom assignments can share a reading order without inheriting filters or identity"
for mapping in 'qa' 'qa=' '=test' 'qa=other' 'qa=test=design' 'other=test' '../qa=test'; do
    run bash "$SCRIPT" 021-focus "$start" --lens qa --rank-as "$mapping"
    assert_eq 1 "$STATUS" "invalid mapping $mapping refused"
done
run bash "$SCRIPT" 021-focus "$start" --rank-as qa=test
assert_eq 1 "$STATUS" 'mapping requires an assignment'
run bash "$SCRIPT" 021-focus "$start" --rank-as qa=test --lens qa --rank-as qa=security
assert_eq 1 "$STATUS" 'duplicate assignment refused'
out="$(bash "$SCRIPT" 021-focus "$start" --rank-as qa=test --lens qa --lens qa.second \
    --rank-as qa.second=test --lens independent --lens audit --rank-as audit=security)"
assert_eq 2 "$(jq -r .ROUND <<< "$out")" 'bad options allocate no rounds'
pack="$(pkg_of "$out")"
for assignment in qa qa.second; do
    view="$(cat "$pack/focus/lens-$assignment.md")"
    assert_contains "$view" "# $assignment · $first"
    assert_contains "$view" 'Reading order: test'
    assert_contains "$view" 'Test change: tests/label'
    assert_contains "$view" 'Storage must protect previous labels'
    assert_contains "$(cat "$pack/manifest.tsv")" "focus/lens-$assignment.md"
done
assert_contains "$(cat "$pack/focus/lens-audit.md")" 'Check a duplicate label twice'
assert_not_contains "$(cat "$pack/focus/lens-independent.md")" 'Test change: tests/label'
assert_eq 'audit independent qa qa.second' "$(jq -r '.lenses|join(" ")' "$pack/focus/round.json")"
assert_contains "$(cat "$pack/focus/core.md")" 'Retain the original label.'
assert_contains "$(cat "$pack/diff.patch")" 'tests/label'
assert_contains "$(cat "$pack/focus/sections.tsv")" 'specs/parts/p1-labels.md'

it "only the right report and lens can direct the reader to a follow-up delta"
printf 'follow-up\n' > src/label
rm specs/architecture/temporary.md
git commit -qam 'fix label'
mkdir -p .prdkit/cache
prior=.prdkit/cache/previous.md
cat > "$prior" <<EOF
# Review report

Reviewer: reader
Base: $start
Head: $first
Since: initial
Scope: label change
Model: test

Lens: design

## Findings

Verdict: PASS
Counts: 0 critical, 0 high, 0 medium, 0 low
EOF
sed 's/^Lens: design$/Lens: qa/' "$prior" > .prdkit/cache/qa.md
out="$(bash "$SCRIPT" 021-focus "$start" --lens qa --rank-as qa=test --lens qa.second \
    --rank-as qa.second=test --lens test --since "$first" --evidence .prdkit/cache/qa.md)"
pack="$(pkg_of "$out")"
assert_contains "$(cat "$pack/focus/lens-qa.md")" 'Start at delta.patch'
assert_contains "$(cat "$pack/focus/lens-qa.second.md")" 'Full review: diff.patch'
assert_contains "$(cat "$pack/focus/lens-test.md")" 'Full review: diff.patch'
assert_contains "$(cat "$pack/diff.patch")" 'tests/label'
assert_not_contains "$(cat "$pack/delta.patch")" 'tests/label'
out="$(bash "$SCRIPT" 021-focus "$start" --lens test --lens design --since "$first" --evidence "$prior")"
pack="$(pkg_of "$out")"
assert_contains "$(cat "$pack/focus/lens-design.md")" "Prior $start..$first: PASS"
assert_contains "$(cat "$pack/focus/lens-design.md")" "Start at delta.patch"
assert_contains "$(cat "$pack/focus/lens-design.md")" 'Reason: one matching report'
assert_contains "$(cat "$pack/focus/lens-test.md")" 'Reason: no matching report'
assert_contains "$(cat "$pack/focus/lens-test.md")" 'Full review: diff.patch'
assert_contains "$(cat "$pack/focus/lens-test.md")" 'Test change: tests/label'
assert_contains "$(cat "$pack/focus/lens-test.md")" 'Check the client fixture.'
assert_contains "$(cat "$pack/focus/lens-design.md")" 'Protect the archived key'
assert_contains "$(cat "$pack/focus/lens-design.md")" 'Retain the archived key.'
assert_contains "$(cat "$pack/focus/lens-design.md")" 'Keep the original key.'
assert_contains "$(cat "$pack/focus/delta-sections.tsv")" "$first"$'\tspecs/architecture/temporary.md\t3\t5\tedited'
assert_not_contains "$(cat "$pack/focus/delta-sections.tsv")" 'p3-clients'
assert_contains "$(cat "$pack/focus/lens-design.md")" 'P1 → J-01'
assert_contains "$(cat "$pack/focus/delta-sections.tsv")" 'specs/parts/p4-viewer.md'
assert_not_contains "$(cat "$pack/focus/lens-design.md")" 'J-01 → P10'
assert_not_contains "$(cat "$pack/focus/delta-sections.tsv")" 'p10-export.md'
assert_not_contains "$(cat "$pack/delta.patch")" 'tests/label'
assert_contains "$(cat "$pack/diff.patch")" 'tests/label'
assert_not_contains "$(cat "$pack/focus/lens-design.md")" 'Test change: tests/label'
event="$PK_ROOT/scripts/review-focus.sh"
for phase in start written posted; do
    result="$(bash "$event" "$pack" design "$phase")"
    assert_eq "$phase $(git rev-parse HEAD)" "$(jq -r 'select(.at>=.built) | .phase+" "+.head' <<< "$result")"
done
result="$(bash "$event" "$pack" design request 'specs/parts/p1-labels.md#Interfaces')"
assert_eq 'specs/parts/p1-labels.md#Interfaces' "$(jq -r .section <<< "$result")"
run bash "$event" "$pack" absent start
assert_eq 1 "$STATUS" 'unknown lens refused'
sed "s/^Head: .*/Head: $start/" "$prior" > .prdkit/cache/stale.md
out="$(bash "$SCRIPT" 021-focus "$start" --lens design --since "$first" --evidence .prdkit/cache/stale.md)"
assert_contains "$(cat "$(pkg_of "$out")/focus/lens-design.md")" 'Full review: diff.patch'
assert_contains "$(cat "$(pkg_of "$out")/focus/lens-design.md")" 'Reason: prior range mismatch'
sed 's/^Counts: 0/Counts: 1/' "$prior" > .prdkit/cache/malformed.md
out="$(bash "$SCRIPT" 021-focus "$start" --lens design --since "$first" --evidence .prdkit/cache/malformed.md)"
assert_contains "$(cat "$(pkg_of "$out")/focus/lens-design.md")" 'Full review: diff.patch'
assert_contains "$(cat "$(pkg_of "$out")/focus/lens-design.md")" 'Reason: invalid report'

it "explain conflicting evidence and keep failure resolution with its own assignment"
cp "$prior" .prdkit/cache/copy.md
out="$(bash "$SCRIPT" 021-focus "$start" --lens design --since "$first" --evidence "$prior" --evidence .prdkit/cache/copy.md)"
view="$(cat "$(pkg_of "$out")/focus/lens-design.md")"
assert_contains "$view" 'Full review: diff.patch'
assert_contains "$view" 'Reason: multiple matching reports'
printf 'Local result: PASS\n' > .prdkit/cache/foreign.md
out="$(bash "$SCRIPT" 021-focus "$start" --lens design --since "$first" --evidence .prdkit/cache/foreign.md)"
assert_contains "$(cat "$(pkg_of "$out")/focus/lens-design.md")" 'Reason: no matching report'
sed '/^Verdict:/,$d' "$prior" > .prdkit/cache/failed.md
cat >> .prdkit/cache/failed.md <<'EOF'
- High: src/label:1
  Scenario: The original label is lost.
  Evidence: The label is overwritten.

Verdict: FAIL
Counts: 0 critical, 1 high, 0 medium, 0 low
EOF
out="$(bash "$SCRIPT" 021-focus "$start" --lens design --since "$first" --evidence .prdkit/cache/failed.md)"
view="$(cat "$(pkg_of "$out")/focus/lens-design.md")"
assert_contains "$view" "Prior $start..$first: FAIL"
assert_contains "$view" 'Reason: one matching report'
assert_contains "$view" 'resolve every finding'
assert_contains "$view" 'Start at delta.patch'
assert_contains "$(cat "$(pkg_of "$out")/diff.patch")" 'tests/label'
out="$(bash "$SCRIPT" 022-absent "$start" --lens design --since "$first" --evidence "$prior")"
view="$(cat "$(pkg_of "$out")/focus/lens-design.md")"
assert_contains "$view" 'Reason: required context needs full review'
assert_contains "$view" 'Full review: diff.patch'
assert_not_contains "$view" 'Start at delta.patch'

it "deleted and oversized sections remain discoverable rather than being clipped"
printf '# Architecture\n' > specs/architecture.md
printf '\nJourney: J-99\n' >> specs/parts/p1-labels.md
git mv specs/product/journeys/j-01-read.md specs/product/journeys/j-01-lookup.md
rm specs/product/constraints.md
printf '\n**Code**: src/label\n' >> specs/parts/p3-clients.md
printf '\n## Extra\n' >> specs/parts/p1-labels.md
awk 'BEGIN {for(i=0;i<500;i++) print "Oversized example in a single section."}' >> specs/parts/p1-labels.md
git commit -qam 'propose dropping a constraint'
out="$(bash "$SCRIPT" 021-focus "$start" --lens design)"
pack="$(pkg_of "$out")"
assert_contains "$(cat "$pack"/focus/*.md)" 'bound-removed'
assert_contains "$(cat "$pack/focus/sections.tsv")" 'edited'
assert_contains "$(cat "$pack/focus/sections.tsv")" $'src/label\t-\t-\tambiguous'
assert_contains "$(cat "$pack/focus/sections.tsv")" 'j-01-read.md'
assert_contains "$(cat "$pack/focus/sections.tsv")" 'j-01-lookup.md'
assert_contains "$(cat "$pack/focus/sections.tsv")" ':J-99'
assert_not_contains "$(cat "$pack/focus/lens-design.md")" 'Oversized example'
for page in "$pack"/focus/*.md; do
    run test "$(wc -c < "$page")" -le 8192
    assert_eq 0 "$STATUS" 'bounded view'
done
it "a focused confirm includes merge resolution hunks and excludes clean imports"
git checkout -q "$main"
printf 'base side\n' > src/label
echo imported > other-file
git add -A
git commit -qm 'advance main'
trust "$focus" "$main"
git checkout -q 021-focus
git merge --no-edit "$main" >/dev/null 2>&1 || true
printf 'resolution\n' > src/label
git add src/label
git commit -qm resolve
out="$(bash "$SCRIPT" 021-focus "$main" --lens design --since "$first" --evidence "$prior")"
pack="$(pkg_of "$out")"
assert_contains "$(cat "$pack/delta.patch")" '+resolution'
assert_not_contains "$(cat "$pack/delta.patch")" 'other-file'
assert_contains "$(cat "$pack/index.md")" 'conflicts on src/label'
assert_contains "$(cat "$pack/focus/lens-design.md")" 'Start at delta.patch'
assert_contains "$(cat "$pack/focus/delta-sections.tsv")" $'specs/architecture/temporary.md\t3\t5\tedited'
out="$(PATH="$FAKE:$PATH" bash "$SCRIPT" 021-focus "$main" --lens design --since "$first" --evidence "$prior")"
pack="$(pkg_of "$out")"
assert_contains "$(cat "$pack/focus/lens-design.md")" 'Full review: diff.patch' 'non-merge fallback cannot support confirm'
assert_contains "$(cat "$pack/focus/lens-design.md")" 'Reason: no eligible delta'
finish
