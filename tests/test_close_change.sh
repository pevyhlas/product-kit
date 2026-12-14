#!/usr/bin/env bash
# A PR-scoped change closes in its own PR with one helper commit after its final passing Review
# line; the merge gate notes a record still at the head, and status and doctor flag a reviewed
# record that reached the default branch without closing. Programme parents stay quiet.
source "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
source "$TESTS_DIR/review-fixtures.sh"
source "$TESTS_DIR/lib/states.sh"

PROJ="$(make_inited_project)"; track_tmp "$PROJ"
PROJ="$(cd "$PROJ" && pwd -P)"
B="$PROJ/.prdkit/scripts/bash"
cd "$PROJ" || exit 1
printf '\n## Review registry\n| Identity | Role |\n|---|---|\n| code | reviewer |\n' >> .prdkit/memory/agents.md
review_policy "$PROJ"
use_gh_stub
pr=https://github.com/owner/repo/pull/7
git add -A >/dev/null; git commit -qm installed >/dev/null
DEFAULT="$(git symbolic-ref --short HEAD)"
git update-ref "refs/remotes/origin/$DEFAULT" HEAD
git symbolic-ref refs/remotes/origin/HEAD "refs/remotes/origin/$DEFAULT"
export PRDKIT_TODAY=2026-11-09

record() { # id tier parent, then State lines
    local id="$1" tier="$2" parent="$3"; shift 3
    mkdir -p specs/changes
    {
        printf '# Change: %s\n\n**Opened**: 2026-11-01 · **Parts**: P1 · **Tier**: %s · **Parent**: %s\n\n' "$id" "$tier" "$parent"
        printf '## State\n\n**Step**: review\n**Waiting on**: nothing\n**Next**: merge\n'
        for line in "$@"; do printf '%s\n' "$line"; done
    } > "specs/changes/$id.md"
}
pass_line() { # reviewer from to
    printf 'Review notes: round 1 · %s..%s · %s · PASS · 0 critical, 0 high, 0 medium, 0 low · https://example.invalid/pr/1#c1\n' "$2" "$3" "$1"
}
branch_with_code() { # id
    git checkout -q -b "$1" "$DEFAULT"
    mkdir -p src; printf '%s\n' "$1" > "src/$1.txt"
    record "$1" T1 none
    git add -A >/dev/null; git commit -qm "$1: code" >/dev/null
}

it "a numbered carrier does not hide a second record reusing a closed ID"
target="refs/remotes/origin/$DEFAULT"
branch_with_code 991-carrier
record export-k4 T1 none
git add specs/changes/export-k4.md && git commit -qm 'additional delivery record' || exit 1
review_head
approve_head || exit 1
printf -- '- 2026-11-07 export-k4: earlier work\n' | trusted_edit "$target" .prdkit/history/log.md || exit 1
run bash "$B/check-review.sh" --pr "$pr" 991-carrier
assert_eq 1 "$STATUS" "a collision outside the carrier blocks review"
assert_contains "$OUTPUT" "export-k4 is already in use"
printf -- '- 2026-11-07 other-k4: earlier work\n' | trusted_edit "$target" .prdkit/history/log.md || exit 1
run bash "$B/check-review.sh" --pr "$pr" 991-carrier
assert_eq 0 "$STATUS" "a different slug sharing the code is fine: $OUTPUT"
git update-ref "$target" HEAD || exit 1
printf 'Continued.\n' >> specs/changes/export-k4.md
git commit -qam 'continue inherited open record' || exit 1
review_head
approve_head || exit 1
run bash "$B/check-review.sh" --pr "$pr" 991-carrier
assert_eq 0 "$STATUS" "continuing an inherited record: $OUTPUT"
git update-ref "$target" "$DEFAULT" || exit 1

it "syncing an independently opened record cannot hide a prior close on the branch"
branch_with_code sync-k4
git show HEAD:specs/changes/sync-k4.md | trusted_edit "$target" specs/changes/sync-k4.md || exit 1
git rm -q specs/changes/sync-k4.md || exit 1
mkdir -p .prdkit/history/log
printf -- '- 2026-11-07 sync-k4: first delivery\n' > .prdkit/history/log/sync-k4.md
git add .prdkit/history/log/sync-k4.md && git commit -qm 'close before sync' || exit 1
git merge -q --no-edit "$target" || exit 1
approve_head || exit 1
run bash "$B/check-review.sh" --pr "$pr" sync-k4
assert_eq 1 "$STATUS" "target sync must not reopen an independent close"
assert_contains "$OUTPUT" "sync-k4 is already in use"
git update-ref "$target" "$DEFAULT" || exit 1

it "identical independent additions are not inherited even when a sync hides the net diff"
branch_with_code 992-carrier
record duplicate-k4 T1 none
git add specs/changes/duplicate-k4.md && git commit -qm 'additional topic' || exit 1
git show HEAD:specs/changes/duplicate-k4.md | trusted_edit "$target" specs/changes/duplicate-k4.md || exit 1
git merge -q --no-edit "$target" || exit 1
approve_head || exit 1
run bash "$B/check-review.sh" --pr "$pr" 992-carrier
assert_eq 1 "$STATUS" "the other record has two origins"
assert_contains "$OUTPUT" "duplicate-k4 is already in use"

it "a record imported only from the target can be continued after a sync"
branch_with_code 993-carrier
git merge -q --no-edit "$target" || exit 1
printf 'Continued.\n' >> specs/changes/duplicate-k4.md
git commit -qam 'continue imported record' || exit 1
approve_head || exit 1
run bash "$B/check-review.sh" --pr "$pr" 993-carrier
assert_eq 0 "$STATUS" "a real continuation is allowed: $OUTPUT"
mkdir -p .prdkit/history
printf -- '- 2026-11-07 duplicate-k4: already delivered\n' > .prdkit/history/log.md
git add .prdkit/history/log.md && git commit -qm 'conflicting folded close' || exit 1
approve_head || exit 1
run bash "$B/check-review.sh" --pr "$pr" 993-carrier
assert_eq 1 "$STATUS" "an open record cannot also be closed on the candidate"
assert_contains "$OUTPUT" "duplicate-k4 is both open and closed"
git update-ref "$target" "$DEFAULT" || exit 1

it "review and close bind a coded ID even when its first segment is numeric"
branch_with_code 1-k4m
review_head
run bash "$B/close-change.sh" --pr "$pr" 1-k4m "preview added — R-01 — #7"
assert_eq 1 "$STATUS" "approval is still required"
assert_contains "$OUTPUT" "T1 requires an independent review-publishers APPROVED review"
approve_head || exit 1
target="refs/remotes/origin/$DEFAULT"
for collision in specs/changes/1-k4m.md .prdkit/history/log/1-k4m.md .prdkit/history/log.md; do
    if [ "$collision" = specs/changes/1-k4m.md ]; then
        # Stage an identical blob in a separate commit on the fixture target.
        git show "HEAD:$collision" | trusted_edit "$target" "$collision" || exit 1
    else
        printf -- '- 2026-11-07 1-k4m: independent change\n' | trusted_edit "$target" "$collision" || exit 1
    fi
    run bash "$B/check-review.sh" --pr "$pr" 1-k4m
    assert_eq 1 "$STATUS" "independent allocation at $collision"
    assert_contains "$OUTPUT" "1-k4m is already in use" "exact collision requires reconciliation"
    git update-ref "$target" "$DEFAULT" || exit 1
done
printf -- '- 2026-11-07 other-k4m: distinct change\n' | trusted_edit "$target" .prdkit/history/log.md || exit 1
run bash "$B/check-review.sh" --pr "$pr" 1-k4m
assert_eq 0 "$STATUS" "same code, another topic is independent: $OUTPUT"
git update-ref "$target" "$DEFAULT" || exit 1
run bash "$B/close-change.sh" --pr "$pr" 1-k4m "preview added — R-01 — #7"
assert_eq 0 "$STATUS" "approved close: $OUTPUT"
assert_eq '- 2026-11-09 1-k4m: preview added — R-01 — #7' "$(cat .prdkit/history/log/1-k4m.md)"
assert_eq '' "$(git ls-files specs/changes/1-k4m.md)" "record removed"
git checkout -q "$DEFAULT" || exit 1
git worktree add -q .worktrees/1-k4m 1-k4m || exit 1
git worktree add -qb other-k4m .worktrees/other-k4m || exit 1
git update-ref "refs/remotes/origin/$DEFAULT" 1-k4m || exit 1
run bash "$B/cleanup-change.sh" --closed
assert_eq 0 "$STATUS" "cleanup from trusted close: $OUTPUT"
run test ! -d .worktrees/1-k4m
assert_eq 0 "$STATUS" "closed worktree retired"
run test -d .worktrees/other-k4m
assert_eq 0 "$STATUS" "open worktree sharing the code retained"
git worktree remove .worktrees/other-k4m || exit 1
git update-ref "refs/remotes/origin/$DEFAULT" "$DEFAULT" || exit 1

it "help documents the ambient Git identity and the agent overrides"
run bash "$B/close-change.sh" --pr "$pr" --help
assert_eq 0 "$STATUS" "help succeeds without PR arguments"
assert_contains "$OUTPUT" "The closing commit uses the checkout's ambient Git identity."
assert_contains "$OUTPUT" "GIT_AUTHOR_NAME, GIT_AUTHOR_EMAIL, GIT_COMMITTER_NAME and GIT_COMMITTER_EMAIL"

it "one command closes a reviewed change: log entry, record deleted, one commit, gate passes"
branch_with_code 001-greet
START="$(git merge-base HEAD "$DEFAULT")"; REVIEWED="$(git rev-parse HEAD)"; review_head
run bash "$B/close-change.sh" --pr "$pr" 001-greet "warmer greeting — R-01 — #1"
assert_eq 1 "$STATUS" "refuses before a passing Review line is recorded"
assert_contains "$OUTPUT" "T1 requires an independent review-publishers APPROVED review on the exact PR head $REVIEWED" "shows the gate's actionable refusal"
assert_contains "$OUTPUT" "meet the tier's approval minimum" "says what is missing"
assert_eq "$REVIEWED" "$(git rev-parse HEAD)" "nothing committed on refusal"
assert_eq '' "$(git status --porcelain)" "nothing staged or written on refusal"
pass_line code "$START" "$REVIEWED" >> specs/changes/001-greet.md
run bash "$B/close-change.sh" --pr "$pr" 001-greet "warmer greeting — R-01 — #1"
assert_eq 1 "$STATUS" "refuses an uncommitted Review line"
assert_contains "$OUTPUT" "commit the record edits first" "the check reads committed state"
git commit -qam "001-greet: review PASS" >/dev/null
VERDICT="$(git rev-parse HEAD)"
it "generated close states preserve local history and unrelated work"
if approve_head; then
    generated_states close "$PROJ"
else
    _no "could not prepare reviewed change for generated close states"
fi
it "one command closes a reviewed change"
run bash "$B/check-review.sh" --pr "$pr" 001-greet
assert_eq 0 "$STATUS" "the gate passes with the record still present"
assert_contains "$OUTPUT" "Note: specs/changes/001-greet.md is still at this head" "the gate notes the open record"
run bash "$B/check-review.sh" --pr "$pr" --json 001-greet
assert_contains "$OUTPUT" '"record_open":true' "JSON names the open record"

it "a trusted non-default base without a checkout cannot retain legacy history at close"
primary="refs/remotes/origin/$DEFAULT"
secondary=refs/remotes/origin/develop
saved_primary="$(git rev-parse "$primary")"
git update-ref "$secondary" "$saved_primary" || exit 1
git show "$saved_primary:.prdkit/memory/config.md" |
    awk '{ print } /^## Configuration$/ { print "- review-integration-branches: origin/develop" }' |
    trusted_edit "$primary" .prdkit/memory/config.md || exit 1
printf -- '- 2026-10-17 021-done: closed\n' | trusted_edit "$secondary" specs/log.md || exit 1
fx_pr 7 "$VERDICT" '{"base":{"ref":"develop"}}'
run bash "$B/check-review.sh" --pr "$pr" --base origin/develop 001-greet
assert_eq 0 "$STATUS" 'the native gate accepts this configured base'
run env PRDKIT_CLOSE_CHECK_HISTORY=1 bash "$B/check-review.sh" \
    --pr https://github.com/owner/repo/pull/7 --base origin/develop 001-greet
assert_eq 1 "$STATUS" 'the close gate checks the resolved base commit'
assert_contains "$OUTPUT" 'git mv specs/log.md .prdkit/history/log.md'
run bash "$B/close-change.sh" --pr "$pr" --base origin/develop 001-greet "warmer greeting — R-01 — complete — #1"
assert_eq 1 "$STATUS"
assert_contains "$OUTPUT" 'git mv specs/log.md .prdkit/history/log.md'
assert_eq "$VERDICT" "$(git rev-parse HEAD)"
assert_eq '' "$(git status --porcelain)"
git update-ref "$primary" "$saved_primary" && git update-ref -d "$secondary" || exit 1
review_head

it "close leaves the record and index untouched when any old path remains"
for legacy in specs/log.md specs/log specs/archive.md; do
    if [ "$legacy" = specs/log ]; then mkdir "$legacy"; else : > "$legacy"; fi
    before="$(git status --porcelain)"
    run bash "$B/close-change.sh" --pr "$pr" 001-greet "warmer greeting — R-01 — complete — #1"
    assert_eq 1 "$STATUS"
    assert_contains "$OUTPUT" 'git mv specs/log.md .prdkit/history/log.md'
    assert_contains "$OUTPUT" 'git mv specs/log .prdkit/history/log'
    assert_contains "$OUTPUT" 'git mv specs/archive.md .prdkit/history/archive.md'
    assert_eq "$VERDICT" "$(git rev-parse HEAD)"
    assert_eq "$before" "$(git status --porcelain)"
    if [ "$legacy" = specs/log ]; then rmdir "$legacy"; else rm "$legacy"; fi
done
it "close refuses an ignored history directory before writing"
mkdir -p .git/info
printf '\n.prdkit/history/\n' >> .git/info/exclude
run bash "$B/close-change.sh" --pr "$pr" 001-greet "warmer greeting — R-01 — complete — #1"
assert_eq 1 "$STATUS"
assert_contains "$OUTPUT" 'is ignored by Git; track .prdkit/history/'
assert_eq "$VERDICT" "$(git rev-parse HEAD)"
assert_eq '' "$(git status --porcelain)"
sed -i.bak '/^\.prdkit\/history\/$/d' .git/info/exclude
rm .git/info/exclude.bak

it "close keeps its record and log writes isolated"
echo stray > src/stray.txt; git add src/stray.txt
run bash "$B/close-change.sh" --pr "$pr" 001-greet "warmer greeting — R-01 — #1"
assert_eq 1 "$STATUS" "refuses with other staged changes"
git rm -q --cached src/stray.txt; rm -f src/stray.txt
outside="$(mktemp -d)"; track_tmp "$outside"
mkdir -p .prdkit/history
ln -s "$outside" .prdkit/history/log
run bash "$B/close-change.sh" --pr "$pr" 001-greet "reviewed"
assert_eq 1 "$STATUS"; assert_contains "$OUTPUT" 'symlinked close path: .prdkit/history/log'
assert_eq '' "$(ls -A "$outside")" 'log destination untouched'
assert_eq "$VERDICT" "$(git rev-parse HEAD)"
assert_file specs/changes/001-greet.md
rm .prdkit/history/log
mkdir -p "$outside/.prdkit/history/log"
# Observe the real successful write: each operation must use its open parent,
# including mkdir. A string-prefix containment check after mkdir is too late.
mkdir "$outside/bin"
cat > "$outside/bin/python3" <<'SH'
#!/usr/bin/env bash
exit 127
SH
export REAL_MKDIR; REAL_MKDIR="$(command -v mkdir)"
cat > "$outside/bin/mkdir" <<'SH'
#!/usr/bin/env bash
if [ "$*" = ./log ] && [ "$(pwd -P)" = "$CLOSE_SPECS" ]; then echo 'anchored mkdir' >&2; fi
exec "$REAL_MKDIR" "$@"
SH
export CLOSE_SPECS="$PROJ/.prdkit/history"
REAL_LN="$(command -v ln)"; export REAL_LN
cat > "$outside/bin/ln" <<'SH'
#!/usr/bin/env bash
# Publication must use the pinned log as its destination.
if [ "$(pwd -P)" != "$CLOSE_SPECS/log" ] || [ "${2:-}" != . ]; then exit 1; fi
exec "$REAL_LN" "$@"
SH
chmod +x "$outside/bin/python3" "$outside/bin/mkdir" "$outside/bin/ln"
mkdir "$outside/no-links"
cat > "$outside/no-links/ln" <<'SH'
#!/bin/sh
echo 'ln: hard links not supported' >&2
exit 1
SH
chmod +x "$outside/no-links/ln"
run env PATH="$outside/no-links:$PATH" bash "$B/close-change.sh" --pr "$pr" 001-greet "warmer greeting — R-01 — #1"
assert_eq 1 "$STATUS" 'close refuses without hard links'
assert_contains "$OUTPUT" 'ln: hard links not supported' 'preserves the filesystem diagnostic'
assert_contains "$OUTPUT" 'could not create the hard link for .prdkit/history/log/001-greet.md; nothing was deleted or committed'
assert_not_contains "$OUTPUT" 'already has an entry'
assert_eq "$VERDICT" "$(git rev-parse HEAD)" 'unsupported hard links leave HEAD unchanged'
run git diff --cached --quiet; assert_eq 0 "$STATUS" 'index unchanged'
run git diff --quiet HEAD -- specs/changes/001-greet.md; assert_eq 0 "$STATUS" 'open record unchanged'
run test ! -e .prdkit/history/log; assert_eq 0 "$STATUS" 'no log directory or staging files left after refusal'
# Retry the same close with a working ln, without repairing the checkout.
CDPATH="$outside" PATH="$outside/bin:$PATH" run env \
    GIT_AUTHOR_NAME='Close Author' GIT_AUTHOR_EMAIL=close-author@example.com \
    GIT_COMMITTER_NAME='Close Committer' GIT_COMMITTER_EMAIL=close-committer@example.com \
    bash "$B/close-change.sh" --pr "$pr" 001-greet "warmer greeting — R-01 — #1"
assert_contains "$OUTPUT" 'anchored mkdir'
assert_eq 0 "$STATUS" "closes: $OUTPUT"
assert_contains "$OUTPUT" "rerun check-review.sh before merging" "requests the live gate on the closing head"
assert_not_contains "$OUTPUT" "Note:" "no open-record note once closed"
assert_eq "$VERDICT" "$(git rev-parse HEAD~1)" "one commit on top of the verdict commit"
assert_eq 'Close Author' "$(git log -1 --format=%an HEAD)" "closing commit author name"
assert_eq 'close-author@example.com' "$(git log -1 --format=%ae HEAD)" "closing commit author email"
assert_eq 'Close Committer' "$(git log -1 --format=%cn HEAD)" "closing commit committer name"
assert_eq 'close-committer@example.com' "$(git log -1 --format=%ce HEAD)" "closing commit committer email"
assert_eq "$(printf '.prdkit/history/log/001-greet.md\nspecs/changes/001-greet.md')" "$(git diff --name-only HEAD~1 HEAD)" "the commit holds only the record and its log entry"
assert_eq '- 2026-11-09 001-greet: warmer greeting — R-01 — #1' "$(cat .prdkit/history/log/001-greet.md)" "the log entry"
assert_eq '' "$(git ls-files .prdkit/history/log.md)" "no .prdkit/history/log.md is created"
assert_eq '' "$(git ls-files specs/log specs/log.md specs/archive.md)" "a first close writes no legacy history"
assert_eq "$(git rev-parse HEAD)" "$(git log --diff-filter=A --format=%H -- .prdkit/history/log/001-greet.md)" \
    "the Git locator finds the closing commit"
run bash "$B/close-change.sh" --pr "$pr" 001-greet "again — #1"
assert_eq 1 "$STATUS" "a closed change cannot close twice"
printf -- '- 2026-11-09 099-other: not reviewed\n' > .prdkit/history/log/099-other.md
git add .prdkit/history/log; git commit -qm "another entry after review" >/dev/null
run bash "$B/check-review.sh" --pr "$pr" 001-greet
assert_eq 1 "$STATUS" "only the change's own entry is exempt from review coverage: $OUTPUT"
git reset -q --hard HEAD~1
git rm -q .prdkit/history/log/001-greet.md; mkdir -p .prdkit/history/log/001-greet.md
printf 'echo unreviewed\n' > .prdkit/history/log/001-greet.md/unreviewed.sh
printf 'x\n' > ".prdkit/history/log/001-greet.md/- 2026-11-09 001-greet: a name, not a line"
git add -A .prdkit/history/log; git commit -qm "a directory where the entry goes" >/dev/null
run bash "$B/check-review.sh" --pr "$pr" 001-greet
assert_eq 1 "$STATUS" "a directory at the entry's path cannot carry unreviewed files past the gate: $OUTPUT"
assert_contains "$OUTPUT" ".prdkit/history/log/001-greet.md at $(git rev-parse HEAD) is not a regular file" "names the path"
assert_contains "$OUTPUT" "has no '- <date> 001-greet: <what changed>' entry" "a file name is not a log line"
git reset -q --hard HEAD~1
rm .prdkit/history/log/001-greet.md; ln -s ../../src/001-greet.txt .prdkit/history/log/001-greet.md
git add -A .prdkit/history/log; git commit -qm "a symlink where the entry goes" >/dev/null
run bash "$B/check-review.sh" --pr "$pr" 001-greet
assert_eq 1 "$STATUS" "a symlink is no entry"
assert_contains "$OUTPUT" "is not a regular file" "says why"
git reset -q --hard HEAD~1
printf -- '- 2026-11-09 001-greet: warmer greeting — R-01 — #1\nand a second line\n' > .prdkit/history/log/001-greet.md
git commit -qam "a second line in the entry" >/dev/null
run bash "$B/check-review.sh" --pr "$pr" 001-greet
assert_eq 1 "$STATUS" "the entry is one line"
assert_contains "$OUTPUT" ".prdkit/history/log/001-greet.md at $(git rev-parse HEAD) must hold one line" "says why"
git reset -q --hard HEAD~1
printf -- '- 2026-11-09 001-greet: warmer greeting — R-01 — #1\n\n\n' > .prdkit/history/log/001-greet.md
git commit -qam "trailing blank lines in the entry" >/dev/null
run bash "$B/check-review.sh" --pr "$pr" 001-greet
assert_eq 1 "$STATUS" "trailing blank lines are lines too"
assert_contains "$OUTPUT" "must hold one line" "says why"
git reset -q --hard HEAD~1
# A Git without GIT_NO_LAZY_FETCH would fetch a missing object in a partial clone: the log stays unread.
FAKE="$(mktemp -d)"; track_tmp "$FAKE"
# shellcheck disable=SC2016  # the stub's own $1 and $@, expanded when it runs
printf '#!/bin/sh\nif [ "$1" = version ]; then echo "git version 2.39.3"; exit 0; fi\nexec "%s" "$@"\n' "$(command -v git)" > "$FAKE/git"
chmod +x "$FAKE/git"; git config remote.origin.promisor true
run env PATH="$FAKE:$PATH" bash "$B/check-review.sh" --pr "$pr" 001-greet
git config --unset remote.origin.promisor
assert_eq 1 "$STATUS" "an older Git in a partial clone fails closed"
assert_contains "$OUTPUT" "cannot be read without fetching from the promisor remote" "says why"
run bash "$B/check-review.sh" --pr "$pr" 001-greet
assert_eq 1 "$STATUS" "pre-close approval cannot certify the closed head"
approve_head
run bash "$B/check-review.sh" --pr "$pr" 001-greet
assert_eq 0 "$STATUS" "fresh approval passes: $OUTPUT"
# The same Git with the record still open: an entry it cannot read is never exempt unread.
git checkout -q -b 001-unread HEAD~1
mkdir -p .prdkit/history/log; printf 'not a log entry\necho unreviewed\n' > .prdkit/history/log/001-greet.md
git add .prdkit/history/log; git commit -qm "an entry beside the open record" >/dev/null
git config remote.origin.promisor true
run env PATH="$FAKE:$PATH" bash "$B/check-review.sh" --pr "$pr" 001-greet
git config --unset remote.origin.promisor
assert_eq 1 "$STATUS" "an entry that cannot be checked fails closed"
assert_contains "$OUTPUT" ".prdkit/history/log/001-greet.md at $(git rev-parse HEAD) cannot be checked without fetching" "says why"
run bash "$B/check-review.sh" --pr "$pr" 001-greet
assert_eq 1 "$STATUS" "with every object at hand it fails on the content"
assert_contains "$OUTPUT" "must hold one line" "says why"
git checkout -q 001-greet; git branch -q -D 001-unread

it "a newest-first log is left as it is; the entry is its own file"
git checkout -q "$DEFAULT"; mkdir -p .prdkit/history
printf '# Closed changes\n\n- 2026-11-02 000-b: later — #2\n- 2026-11-01 000-a: earlier — #1\n' > .prdkit/history/log.md
git add .prdkit/history/log.md; git commit -qm log >/dev/null
git update-ref "refs/remotes/origin/$DEFAULT" HEAD
branch_with_code 002-greet
pass_line code "$(git merge-base HEAD "$DEFAULT")" "$(git rev-parse HEAD)" >> specs/changes/002-greet.md
git commit -qam "002-greet: review PASS" >/dev/null; approve_head
run bash "$B/close-change.sh" --pr "$pr" --date 2026-11-03 -m "002-greet: close" 002-greet "warmer — R-01 — #3"
assert_eq 0 "$STATUS" "closes"
assert_eq '' "$(git diff HEAD~1 HEAD -- .prdkit/history/log.md)" ".prdkit/history/log.md is untouched"
assert_eq '- 2026-11-03 002-greet: warmer — R-01 — #3' "$(cat .prdkit/history/log/002-greet.md)" "the entry"
assert_eq '002-greet: close' "$(git log -1 --format=%s)" "custom message"

it "a full close row over 200 characters is refused; 200 close"
git checkout -q "$DEFAULT"
printf '# Closed changes\n\n- 2026-11-01 000-a: earlier — #1\n- 2026-11-02 000-b: later — #2\n' > .prdkit/history/log.md
git add .prdkit/history/log.md; git commit -qm 'oldest-first log' >/dev/null
git update-ref "refs/remotes/origin/$DEFAULT" HEAD
branch_with_code 014-order
pass_line code "$(git merge-base HEAD "$DEFAULT")" "$(git rev-parse HEAD)" >> specs/changes/014-order.md
git commit -qam "014-order: review PASS" >/dev/null; approve_head
ORDERED="$(git rev-parse HEAD)"
suffix=' — R-01, P1 — complete — #9'
prefix='- 2026-11-03 014-order: ordered '
i="$(printf '%s' "$prefix$suffix" | LC_ALL=C tr -d '\200-\277' | wc -c)"
TEXT="ordered "; while [ "$i" -lt 200 ]; do TEXT="${TEXT}é"; i=$((i + 1)); done
TEXT="$TEXT$suffix"
run bash "$B/close-change.sh" --pr "$pr" --date 2026-11-03 014-order "${TEXT}x"
assert_eq 1 "$STATUS" "201 characters are refused"
assert_contains "$OUTPUT" "the log row is 201 characters, over 200" "says the length and the cap"
assert_contains "$OUTPUT" "details stay in the PR" "says where the rest goes"
assert_eq "$ORDERED" "$(git rev-parse HEAD)" "nothing committed"
assert_eq '' "$(git status --porcelain)" "nothing written"
run bash "$B/close-change.sh" --pr "$pr" --date 2026-11-03 014-order "$TEXT"
assert_eq 0 "$STATUS" "200 characters close, counted as characters, not bytes: $OUTPUT"
assert_eq "- 2026-11-03 014-order: $TEXT" "$(cat .prdkit/history/log/014-order.md)" "the entry"
assert_eq '- 2026-11-01 000-a: earlier — #1' "$(sed -n 3p .prdkit/history/log.md)" ".prdkit/history/log.md keeps its entries"

it "an entry that cannot be written stops the close before anything changes"
git checkout -q "$DEFAULT"
printf '# Closed changes\n\n- 2026-11-01 000-d: same day\n- 2026-11-01 000-c: same day\n' > .prdkit/history/log.md
git add .prdkit/history/log.md; git commit -qm 'shared log' >/dev/null
git update-ref "refs/remotes/origin/$DEFAULT" HEAD
branch_with_code 013-guard
pass_line code "$(git merge-base HEAD "$DEFAULT")" "$(git rev-parse HEAD)" >> specs/changes/013-guard.md
git commit -qam "013-guard: review PASS" >/dev/null; approve_head
GUARDED="$(git rev-parse HEAD)"
chmod a-w .prdkit/history
if ( : > .prdkit/history/.probe ) 2>/dev/null; then
    rm -f .prdkit/history/.probe; chmod u+w .prdkit/history; _ok "skipped: directory permissions are not enforced for this user"
else
    run bash "$B/close-change.sh" --pr "$pr" 013-guard "guarded — R-01 — #6"
    chmod u+w .prdkit/history
    assert_eq 1 "$STATUS" "a log that cannot be written is refused"
    assert_contains "$OUTPUT" "could not write .prdkit/history/log/013-guard.md; nothing was deleted or committed" "says nothing changed"
    assert_eq "$GUARDED" "$(git rev-parse HEAD)" "nothing committed"
    assert_eq '' "$(git status --porcelain)" "record and log untouched"
fi

it "moving the staging directory during publication cannot redirect the entry"
mkdir -p .prdkit/history/log
mkdir "$outside/collision"
cat > "$outside/collision/ln" <<'SH'
#!/usr/bin/env bash
case "$COLLISION" in
    move)
        for stage in "$CLOSE_SPECS"/log/.close-*; do mv "$stage" "$MOVE_TO/stage" || exit 1; done ;;
    file) echo 'another writer' > "$CLOSE_SPECS/log/013-guard.md" ;;
    fifo) mkfifo "$CLOSE_SPECS/log/013-guard.md" ;;
esac
exec "$REAL_LN" "$@"
SH
chmod +x "$outside/collision/ln"
mkdir "$outside/moved"
run env PATH="$outside/collision:$PATH" COLLISION=move MOVE_TO="$outside/moved" bash "$B/close-change.sh" --pr "$pr" 013-guard "guarded — R-01 — #6"
assert_eq 1 "$STATUS" 'publication refuses a moved stage'
assert_eq 'stage' "$(ls -A "$outside/moved")" 'no entry published in the new parent'
assert_eq '' "$(ls -A "$outside/moved/stage")" 'staged bytes cleaned from the original private directory'
assert_eq '' "$(ls -A .prdkit/history/log)" 'nothing published in the log'
assert_eq "$GUARDED" "$(git rev-parse HEAD)" 'HEAD unchanged'
run git diff --cached --quiet; assert_eq 0 "$STATUS" 'index unchanged'
run git diff --quiet HEAD -- specs/changes/013-guard.md; assert_eq 0 "$STATUS" 'open record unchanged'

it "publication preserves another writer's entry, including a FIFO"
for kind in file fifo; do
    run env PATH="$outside/collision:$PATH" COLLISION="$kind" bash "$B/close-change.sh" --pr "$pr" 013-guard "guarded — R-01 — #6"
    assert_eq 1 "$STATUS" "refuses a concurrent $kind"
    assert_contains "$OUTPUT" 'the log already has an entry for 013-guard'
    assert_not_contains "$OUTPUT" 'Closing requires hard-link support'
    if [ "$kind" = fifo ]; then
        run test -p .prdkit/history/log/013-guard.md; assert_eq 0 "$STATUS" 'FIFO is still there'
    else
        assert_eq 'another writer' "$(cat .prdkit/history/log/013-guard.md)" 'preserves the winning entry'
    fi
    rm -f .prdkit/history/log/013-guard.md
done

it "a failed entry write leaves the change open for an ordinary retry"
printf -- '- 2026-11-01 099-other: elsewhere\n' > .prdkit/history/log/099-other.md
other_blob="$(git hash-object .prdkit/history/log/099-other.md)"
cat > "$outside/limit-write" <<'SH'
cat() {
    if [[ $PWD = "$CLOSE_SPECS"/log/.close-* ]]; then
        (trap '' XFSZ; ulimit -f 0 || exit 1; exec cat "$@") ||
            { echo 'limited entry write failed' >&2; return 1; }
    else
        command cat "$@"
    fi
}
SH
run env BASH_ENV="$outside/limit-write" bash "$B/close-change.sh" --pr "$pr" --date 2026-11-01 013-guard "guarded — R-01 — #6"
assert_eq 1 "$STATUS" 'the limited write refuses close'
assert_contains "$OUTPUT" 'limited entry write failed'
assert_contains "$OUTPUT" 'could not write .prdkit/history/log/013-guard.md'
assert_eq "$GUARDED" "$(git rev-parse HEAD)" 'HEAD unchanged'
run git diff --cached --quiet; assert_eq 0 "$STATUS" 'index unchanged'
run git diff --quiet HEAD -- specs/changes/013-guard.md; assert_eq 0 "$STATUS" 'open record unchanged'
assert_eq '099-other.md' "$(ls -A .prdkit/history/log)" 'no failed entry or staging file blocks retry'
assert_eq "$other_blob" "$(git hash-object .prdkit/history/log/099-other.md)" 'unrelated entry unchanged'

run bash "$B/close-change.sh" --pr "$pr" --date 2026-11-01 013-guard "guarded — R-01 — #6"
assert_eq 0 "$STATUS" "closes: $OUTPUT"
assert_eq "$GUARDED" "$(git rev-parse HEAD~1)" 'retry creates one close commit'
assert_eq '- 2026-11-01 013-guard: guarded — R-01 — #6' "$(git show HEAD:.prdkit/history/log/013-guard.md)" 'retry commits the expected entry'
assert_eq "$other_blob" "$(git hash-object .prdkit/history/log/099-other.md)" 'retry preserves unrelated entry'
rm .prdkit/history/log/099-other.md
assert_eq '' "$(git diff HEAD~1 HEAD -- .prdkit/history/log.md)" "the shared log is untouched"
git checkout -q -b 013-again HEAD~1
mkdir -p .prdkit/history/log; printf -- '- 2026-11-01 013-guard: elsewhere\n' > .prdkit/history/log/013-guard.md
run bash "$B/close-change.sh" --pr "$pr" 013-guard "again — R-01 — #6"
assert_eq 1 "$STATUS" "an entry file already there is refused"
assert_contains "$OUTPUT" "the log already has an entry for 013-guard" "names the change"
rm -rf .prdkit/history/log; git checkout -q 013-guard; git branch -q -D 013-again
git checkout -q -b 013-logged HEAD~1
printf -- '- 2026-11-01 013-guard: by hand\n' >> .prdkit/history/log.md; git commit -qam 'hand-written line' >/dev/null
run bash "$B/close-change.sh" --pr "$pr" 013-guard "again — R-01 — #6"
assert_eq 1 "$STATUS" "a line already in .prdkit/history/log.md is refused"
assert_contains "$OUTPUT" "the log already has an entry for 013-guard" "names the change"
git checkout -q 013-guard; git branch -q -D 013-logged

it "an archived number cannot close again, even from a branch missing the archive"
git checkout -q -b 013-archived HEAD~1
# shellcheck disable=SC2016 # Markdown code span
printf '**Log condensed through**: 002; also 010-013; those entries: `git show abc1234:.prdkit/history/log.md`.\nAllocated through: 013\n' > .prdkit/history/archive.md
run bash "$B/close-change.sh" --pr "$pr" 013-guard "again — R-01 — #6"
assert_eq 1 "$STATUS" "the working archive refuses a second close"
assert_contains "$OUTPUT" "013-guard is already closed"
run bash "$B/bounds.sh" 013-guard
assert_eq 2 "$STATUS" "bounds refuses to scope an archived change as open"
assert_contains "$OUTPUT" "013-guard is closed"
git add .prdkit/history/archive.md; git commit -qm archive
archived_head="$(git rev-parse HEAD)"
rm .prdkit/history/archive.md
run bash "$B/close-change.sh" --pr "$pr" 013-guard "again — R-01 — #6"
assert_eq 1 "$STATUS" "stripping the working copy does not hide HEAD's archive"
assert_contains "$OUTPUT" "013-guard is already closed"
assert_eq "$archived_head" "$(git rev-parse HEAD)" "no closing commit"
assert_eq absent "$([ -e .prdkit/history/log/013-guard.md ] && echo present || echo absent)" "no duplicate entry"
git restore .prdkit/history/archive.md
git checkout -q 013-guard
git checkout -q -b 013-stale HEAD~1
archive_ref=refs/remotes/origin/"$DEFAULT"
saved_integration="$(git rev-parse "$archive_ref")"
git update-ref "$archive_ref" "$archived_head"
run bash "$B/close-change.sh" --pr "$pr" 013-guard "again — R-01 — #6"
assert_eq 1 "$STATUS" "a stale branch sees the default branch's archive"
assert_contains "$OUTPUT" "013-guard is already closed"
git update-ref "$archive_ref" "$saved_integration"
git symbolic-ref --delete refs/remotes/origin/HEAD
fetched_ref=refs/remotes/origin/master
[ "$fetched_ref" != "$archive_ref" ] || fetched_ref=refs/remotes/origin/main
git update-ref "$fetched_ref" "$archived_head"
run bash "$B/close-change.sh" --pr "$pr" 013-guard "again — R-01 — #6"
assert_eq 1 "$STATUS" "a fetched integration archive without origin/HEAD still refuses a close"
assert_contains "$OUTPUT" "013-guard is already closed"
git update-ref -d "$fetched_ref"
git symbolic-ref refs/remotes/origin/HEAD "$archive_ref"
git checkout -q 013-guard; git branch -q -D 013-stale 013-archived

it "two branches that each close a change merge without a log conflict"
git checkout -q "$DEFAULT"
BASE_LOG="$(git rev-parse "$DEFAULT:.prdkit/history/log.md")"
closed_branch() { # id
    branch_with_code "$1"
    pass_line code "$(git merge-base HEAD "$DEFAULT")" "$(git rev-parse HEAD)" >> "specs/changes/$1.md"
    git commit -qam "$1: review PASS" >/dev/null; approve_head
    run bash "$B/close-change.sh" --pr "$pr" --date 2026-11-04 "$1" "$1 — R-01 — #$2"
    assert_eq 0 "$STATUS" "$1 closes on its own branch: $OUTPUT"
}
closed_branch 015-left 10
closed_branch 016-right 11
git checkout -q -b merge-both "$DEFAULT"
run git merge --no-ff -m "015-left (#10)" 015-left
assert_eq 0 "$STATUS" "the first merges: $OUTPUT"
run git merge --no-ff -m "016-right (#11)" 016-right
assert_eq 0 "$STATUS" "the second merges without a conflict: $OUTPUT"
assert_eq '- 2026-11-04 015-left: 015-left — R-01 — #10' "$(cat .prdkit/history/log/015-left.md)" "the first entry"
assert_eq '- 2026-11-04 016-right: 016-right — R-01 — #11' "$(cat .prdkit/history/log/016-right.md)" "the second entry"
assert_eq "$BASE_LOG" "$(git rev-parse HEAD:.prdkit/history/log.md)" ".prdkit/history/log.md is the base's"
git checkout -q -b squash-both "$DEFAULT"
for id in 016-right 015-left; do
    run git merge --squash "$id"
    assert_eq 0 "$STATUS" "a squash of $id applies cleanly, in the other order too: $OUTPUT"
    git commit -qm "$id" >/dev/null
done
assert_eq "$(git rev-parse 'merge-both^{tree}')" "$(git rev-parse 'squash-both^{tree}')" "both styles give the same tree"
# Where the host requires an up-to-date branch: the first lands, the second merges the base.
git checkout -q "$DEFAULT"; git merge -q --squash 015-left >/dev/null; git commit -qm "015-left (#10)" >/dev/null
git update-ref "refs/remotes/origin/$DEFAULT" HEAD
git checkout -q 016-right
run git merge --no-edit "$DEFAULT"
assert_eq 0 "$STATUS" "the second branch takes the base without a conflict: $OUTPUT"
approve_head
run bash "$B/check-review.sh" --pr "$pr" 016-right
assert_eq 0 "$STATUS" "and its gate still passes: $OUTPUT"
git checkout -q "$DEFAULT"; run git merge --squash 016-right
assert_eq 0 "$STATUS" "then lands cleanly: $OUTPUT"
git commit -qm "016-right (#11)" >/dev/null; git update-ref "refs/remotes/origin/$DEFAULT" HEAD
run bash "$B/doctor.sh"
assert_not_contains "$OUTPUT" "Closed without" "doctor reads both entries"
assert_not_contains "$OUTPUT" "Malformed log entry" "both entries are well formed"
run bash "$B/status.sh" --json
assert_contains "$OUTPUT" '"closed_since_last":4' "status counts the two entry files with the two lines of .prdkit/history/log.md toward compaction"
# The same two closes written as lines on top of one log conflict: the entry files are what avoid it.
for id in 017-a 018-b; do
    git checkout -q -b "$id" "$DEFAULT"
    awk -v line="- 2026-11-05 $id: on top — #1" '!done && /^- / { print line; done = 1 } { print }' .prdkit/history/log.md > .prdkit/history/log.tmp
    mv .prdkit/history/log.tmp .prdkit/history/log.md; git commit -qam "$id" >/dev/null
done
git checkout -q -b merge-lines 017-a
run git merge --no-edit 018-b
assert_eq 1 "$STATUS" "two lines on top of .prdkit/history/log.md conflict"
git merge --abort; git checkout -q "$DEFAULT"; git branch -q -D merge-both squash-both merge-lines 017-a 018-b

it "close rejects caller-supplied tags and writes only escaped header tags"
branch_with_code 019-tagged
sed -i.bak 's/ · \*\*Tier\*\*/ · **Tags**: cleanup, small batch, _literal_, www.example.test · **Tier**/' specs/changes/019-tagged.md
rm specs/changes/019-tagged.md.bak
printf '\n## Notes\n**Tags**: not header metadata\n' >> specs/changes/019-tagged.md
git commit -qam '019-tagged: header and body tags'
approve_head
tag_head="$(git rev-parse HEAD)"
run bash "$B/close-change.sh" --pr "$pr" 019-tagged "tagged — R-01 — #19 · **Tags**: caller text"
assert_eq 1 "$STATUS"
assert_contains "$OUTPUT" "omit **Tags** from the description"
assert_eq "$tag_head" "$(git rev-parse HEAD)" "caller text cannot close the change"
run bash "$B/close-change.sh" --pr "$pr" 019-tagged "tagged — R-01 — #19"
assert_eq 0 "$STATUS" "the reviewed change closes: $OUTPUT"
assert_eq '- 2026-11-09 019-tagged: tagged — R-01 — #19 · **Tags**: cleanup, small batch, \_literal\_, www\.example.test' \
    "$(git show HEAD:.prdkit/history/log/019-tagged.md)" "only escaped header tags are committed"

it "malformed header tags leave the approved head, record and log untouched"
branch_with_code 020-markup
awk 'NR == 2 { print "**Tags**: [runbook](https://example.test/docs), <br>, <!-- note -->" } { print }' \
    specs/changes/020-markup.md > specs/changes/020.tmp
mv specs/changes/020.tmp specs/changes/020-markup.md
git commit -qam '020-markup: invalid tags'
approve_head
tag_head="$(git rev-parse HEAD)"
run bash "$B/close-change.sh" --pr "$pr" 020-markup "markup — R-01 — #20"
assert_eq 1 "$STATUS"
assert_contains "$OUTPUT" "Malformed Tags"
assert_eq "$tag_head" "$(git rev-parse HEAD)" "refusal leaves HEAD unchanged"
assert_file specs/changes/020-markup.md
run test ! -e .prdkit/history/log/020-markup.md
assert_eq 0 "$STATUS" "no log entry written"

it "status and doctor flag merged-open records including T0 and unreviewed ones; parents stay quiet"
branch_with_code 004-left; pass_line code "$(git merge-base HEAD "$DEFAULT")" "$(git rev-parse HEAD)" >> specs/changes/004-left.md
git commit -qam "004-left: review PASS" >/dev/null
git checkout -q "$DEFAULT"; git merge -q --squash 004-left >/dev/null; git commit -qm "004-left (#5)" >/dev/null
record 005-programme T2 none "$(pass_line code "$START" "$REVIEWED")" '### Outcome checkpoint' '**Outcome**: owner goal' '**Progress limit**: 3'
record 006-parent T2 none "$(pass_line code "$START" "$REVIEWED")"
record 007-child T1 006-parent
record 008-planned T1 none
record 010-tzero T0 none
record 012-prog T2 none "$(pass_line code "$START" "$REVIEWED")"
record 011-child T1 "\`012-prog\`"
record 013-specified T1 none '## Tasks' '- [ ] Deliver separately'
sed -i.bak 's/\*\*Step\*\*: review/**Step**: specified/' specs/changes/013-specified.md
rm specs/changes/013-specified.md.bak
awk '{ print } /^## Configuration$/ { print "- review-t0-paths: docs/" }' \
    .prdkit/memory/config.md > .prdkit/memory/config.new
mv .prdkit/memory/config.new .prdkit/memory/config.md
git add -A >/dev/null; git commit -qm "records on the default branch" >/dev/null
git update-ref "refs/remotes/origin/$DEFAULT" HEAD
run bash "$B/status.sh"
assert_contains "$OUTPUT" "merged without closing: record on origin/$DEFAULT" "status flags the left record"
assert_eq 5 "$(printf '%s\n' "$OUTPUT" | grep -c 'merged without closing')" "all leaf records, including T0 and unreviewed ones; parents and checkpoints are quiet"
run bash "$B/status.sh" --json
assert_contains "$OUTPUT" '"id":"004-left","title":"004-left"' "JSON row"
assert_contains "$OUTPUT" '"merged_unclosed":true' "JSON flag"
run bash "$B/doctor.sh"
assert_contains "$OUTPUT" "advisory: Merged without closing: 004-left, 007-child, 008-planned, 010-tzero, 011-child records" "doctor advises for all leaf records"
assert_contains "$OUTPUT" "info: Held open only by an outcome checkpoint: 005-programme" "doctor reports a checkpoint without a child separately"
assert_not_contains "$OUTPUT" "006-parent" "a parent named by a child is quiet"
git checkout -q -b 009-next
run bash "$B/close-change.sh" --pr "$pr" 004-left "left open — R-01 — #5"
assert_eq 1 "$STATUS" "the helper refuses a record already merged"
assert_contains "$OUTPUT" "closes inside the next relevant PR" "and names the remedy"
run bash "$B/close-change.sh" --pr "$pr" 010-tzero "unreviewed — #7"
assert_eq 1 "$STATUS" "a merged T0 record is refused too, before check-review could pass it"
assert_contains "$OUTPUT" "is already on origin/$DEFAULT" "the default-branch refusal comes first"

it "ride-along refuses a missing carrier, a specified record, or a record absent from the trusted default"
carried_text='left open — R-01 — #5; closed in #7'
refuse_carrier_close() {
    local id="$1" expected="$2" before index_before
    before="$(git rev-parse HEAD)"
    index_before="$(git hash-object "$(git rev-parse --git-path index)")"
    run bash "$B/close-change.sh" --ride-along --pr "$pr" "$id" "$carried_text"
    assert_eq 1 "$STATUS" "$id must be refused"
    assert_contains "$OUTPUT" "$expected"
    assert_eq "$before" "$(git rev-parse HEAD)" "no close commit"
    assert_eq "$index_before" "$(git hash-object "$(git rev-parse --git-path index)")" "index bytes unchanged"
    assert_file "specs/changes/$id.md"
    assert_eq '' "$(git status --porcelain --untracked-files=all)" "no checkout changes"
    assert_eq absent "$([ -e ".prdkit/history/log/$id.md" ] && echo present || echo absent)" "no published log entry"
}
refuse_carrier_close 004-left 'no open carrier record for 009-next at HEAD'
record 009-next T1 none
git add specs/changes && git commit -qm 'Add carrier record' && approve_head || exit 1
refuse_carrier_close 013-specified 'is specified; close it through its own change'
refuse_carrier_close 004-left 'needs a PR with its own change apart from records and history'
carrier_start="$(git rev-parse HEAD)"
git checkout -qb 014-branch-only || exit 1
record 014-branch-only T1 none
record 016-unmerged T1 none
git add specs/changes && git commit -qm 'Add a record only on this branch' || exit 1
refuse_carrier_close 016-unmerged 'must be on origin/'

it "ride-along refuses committed edits to the merged record, even if reverted"
git checkout -qb 015-modified "$carrier_start" || exit 1
record 015-modified T1 none
printf '\nBranch-only edit.\n' >> specs/changes/004-left.md
git add specs/changes && git commit -qm 'Edit the merged record' || exit 1
refuse_carrier_close 004-left 'unchanged on this branch to ride along'
git show "$carrier_start:specs/changes/004-left.md" > specs/changes/004-left.md
git commit -qam 'Restore the trusted record bytes' || exit 1
refuse_carrier_close 004-left 'must have no edits on the carrier branch'

it "an approved T0 carrier cannot write a close for a trusted T1 record"
git checkout -qb 022-docs "$DEFAULT" || exit 1
record 022-docs T0 none
mkdir -p docs
printf 'Document the follow-up.\n' > docs/follow-up.md
git add docs specs/changes && git commit -qm 'Document the follow-up' && approve_head || exit 1
run bash "$B/check-review.sh" --pr "$pr" 022-docs
assert_eq 0 "$STATUS" "the T0 carrier meets its own review minimum: $OUTPUT"
refuse_carrier_close 004-left 'the trusted record requires T1, but carrier 022-docs claims T0'

it "ride-along closes the unchanged non-specified record under a reviewed carrier"
git checkout -q 009-next || exit 1
printf 'next\n' > src/carrier.txt
git add src/carrier.txt && git commit -qm 'Deliver the next relevant change' || exit 1
review_head
refuse_carrier_close 004-left 'meet the tier'
approve_head || exit 1
carrier_before="$(git rev-parse HEAD)"
run bash "$B/close-change.sh" --ride-along --pr "$pr" 004-left "$carried_text"
assert_eq 0 "$STATUS" "close passes: $OUTPUT"
assert_contains "$OUTPUT" 'carried by 009-next'
assert_eq "$carrier_before" "$(git rev-parse HEAD^)"
assert_eq "$(printf 'A\t.prdkit/history/log/004-left.md\nD\tspecs/changes/004-left.md')" \
    "$(git diff --name-status HEAD^ HEAD)"
assert_eq "- 2026-11-09 004-left: $carried_text" "$(cat .prdkit/history/log/004-left.md)"
carried_commit="$(git rev-parse HEAD)"
run bash "$B/check-review.sh" --pr "$pr" 009-next
assert_eq 1 "$STATUS" "the pre-close approval does not cover the new head"
approve_head || exit 1
run bash "$B/check-review.sh" --pr "$pr" 008-planned
assert_eq 1 "$STATUS" "another record cannot verify the close"
assert_contains "$OUTPUT" 'does not bind to the selected record 008-planned'
run bash "$B/check-review.sh" --pr "$pr" 004-left
assert_eq 1 "$STATUS" "the carried record cannot use its own ordinary close proof"
assert_contains "$OUTPUT" 'was closed under a carrier binding; run the gate for its carrier'
run bash "$B/check-review.sh" --pr "$pr" 009-next
assert_eq 0 "$STATUS" "the review gate verifies the carried close: $OUTPUT"
assert_contains "$OUTPUT" 'Carrier close 004-left: verified against 009-next.'
run bash "$B/doctor.sh"
assert_not_contains "$OUTPUT" "004-left" "doctor reads the checkout, not only the default branch"
assert_not_contains "$OUTPUT" 'Closed without a log entry'
assert_contains "$OUTPUT" 'Merged without closing: 007-child, 008-planned, 010-tzero, 011-child records' 'other open leaves remain'
run bash "$B/status.sh"
assert_eq 4 "$(printf '%s\n' "$OUTPUT" | grep -c 'merged without closing')" "status agrees that only one record closed"

it "a default-branch sync preserving both close paths passes at its reviewed head"
git checkout -q "$DEFAULT" || exit 1
mkdir -p docs
printf 'Unrelated default change.\n' > docs/default-sync.md
git add docs && git commit -qm 'Unrelated default change' &&
    git update-ref "refs/remotes/origin/$DEFAULT" HEAD || exit 1
git checkout -q 009-next &&
    git merge -q --no-ff -m 'Sync the default branch' "origin/$DEFAULT" && approve_head || exit 1
run bash "$B/check-review.sh" --pr "$pr" 009-next
assert_eq 0 "$STATUS" "the close survives the sync: $OUTPUT"
assert_contains "$OUTPUT" 'Carrier close 004-left: verified against 009-next.'
run bash "$B/close-change.sh" --pr "$pr" 009-next 'next change — R-01 — complete — #7'
assert_eq 0 "$STATUS" "the carrier can then close normally"
approve_head || exit 1
run bash "$B/check-review.sh" --pr "$pr" 009-next
assert_eq 0 "$STATUS" "the final gate verifies both closes: $OUTPUT"
assert_contains "$OUTPUT" 'Carrier close 004-left: verified against 009-next.'

it "changing or restoring either close path after the close invalidates it"
both_closes="$(git rev-parse HEAD)"
printf '\nExtra line.\n' >> .prdkit/history/log/004-left.md
git commit -qam 'Edit the carried log entry' && approve_head || exit 1
run bash "$B/check-review.sh" --pr "$pr" 009-next
assert_eq 1 "$STATUS" "a later edit invalidates the close"
assert_contains "$OUTPUT" 'no other branch edit to either path'
git revert --no-edit HEAD >/dev/null && approve_head || exit 1
run bash "$B/check-review.sh" --pr "$pr" 009-next
assert_eq 1 "$STATUS" "restoring the exact log bytes does not hide the edit"
assert_contains "$OUTPUT" 'no other branch edit to either path'
git checkout -qb 023-restore-record "$both_closes" || exit 1
git show "$carried_commit^:specs/changes/004-left.md" > specs/changes/004-left.md
git add specs/changes && git commit -qm 'Restore the closed record' && approve_head || exit 1
run bash "$B/check-review.sh" --pr "$pr" 009-next
assert_eq 1 "$STATUS" "restoring the record invalidates the close even with no net record deletion"
assert_contains "$OUTPUT" 'no other branch edit to either path'
git revert --no-edit HEAD >/dev/null && approve_head || exit 1
run bash "$B/check-review.sh" --pr "$pr" 009-next
assert_eq 1 "$STATUS" "removing the restored record again does not hide the edit"
assert_contains "$OUTPUT" 'no other branch edit to either path'

it "a merge that edits the closed log is refused even when the head has the exact bytes again"
git checkout -qb 024-sync-edit "$carried_commit" &&
    git merge --no-ff --no-commit "origin/$DEFAULT" || exit 1
printf -- '- 2026-11-09 004-left: changed during sync\n' > .prdkit/history/log/004-left.md
git commit -qam 'Sync with a changed close entry' && git checkout -qb sync-side || exit 1
printf 'Unrelated follow-up.\n' > docs/sync-side.md
git add docs/sync-side.md && git commit -qm 'Unrelated follow-up' &&
    git checkout -q 024-sync-edit && git merge --no-ff --no-commit sync-side || exit 1
git show "$carried_commit:.prdkit/history/log/004-left.md" > .prdkit/history/log/004-left.md
git commit -qam 'Restore the close entry during a merge' && approve_head || exit 1
run bash "$B/check-review.sh" --pr "$pr" 009-next
assert_eq 1 "$STATUS" "merge-only edits and reverts invalidate the close"
assert_contains "$OUTPUT" 'changes specs/changes/004-left.md or .prdkit/history/log/004-left.md'

it "a non-specified distributed record cannot use the same-repo ride-along route"
git checkout -q "$DEFAULT" || exit 1
record 017-distributed T1 none
sed -i.bak 's/\*\*Parent\*\*: none/**Parent**: none · **Delivery**: cross-repo/' specs/changes/017-distributed.md
rm specs/changes/017-distributed.md.bak
git add specs/changes && git commit -qm 'Merge distributed record' || exit 1
git update-ref "refs/remotes/origin/$DEFAULT" HEAD || exit 1
branch_with_code 018-carrier
approve_head || exit 1
refuse_carrier_close 017-distributed 'needs a committed spec-root'

it "a spec-only PR can merge open, then two implementing PRs can finish and close it"
PROJ="$(make_inited_project)" || exit 1
track_tmp "$PROJ"
cd "$PROJ" || exit 1
B="$PWD/.prdkit/scripts/bash"
fill_seeded_policy "$PROJ" || exit 1
review_policy "$PROJ" || exit 1
git add -A && git commit -qm installed || exit 1
DEFAULT="$(git symbolic-ref --short HEAD)"
integration="refs/remotes/origin/$DEFAULT"
git update-ref "$integration" HEAD
git symbolic-ref refs/remotes/origin/HEAD "$integration"
land_piece() {
    local piece
    piece="$(git symbolic-ref --short HEAD)" &&
        git checkout -q "$DEFAULT" &&
        git merge -q --no-ff -m "Merge $piece" "$piece" &&
        git update-ref "$integration" HEAD
}
approve_export_head() {
    approve_head && fx_owner_review 7 APPROVED "$(git rev-parse HEAD)"
}
git checkout -qb plan
id=021-plan
path="specs/changes/$id.md"
entry=".prdkit/history/log/$id.md"
mkdir -p specs/changes
cat > "$path" <<'MD'
# Change: Export
**Opened**: 2026-11-01 · **Tier**: T3 · **Parent**: none

## State
**Step**: specified
**Waiting on**: nothing
**Next**: deliver

## Tasks
- [ ] First piece
- [ ] Second piece
- [ ] Third piece
MD
printf '# Product\n\n- **R-01 Export** (hypothesis, planned: 021-plan): users export.\n' > specs/product.md
git add specs && git commit -qm 'Specify export' && approve_export_head || exit 1
run bash "$B/check-review.sh" --pr "$pr" "$id"
assert_eq 0 "$STATUS" "the spec-only PR passes review without a close commit: $OUTPUT"
assert_not_contains "$OUTPUT" "is still at this head" "the spec-only PR is meant to leave its record open"
land_piece || exit 1
assert_file "$path"
run test ! -e "$entry"; assert_eq 0 "$STATUS" "the spec PR makes no log entry"
run bash "$B/doctor.sh" --json
assert_eq 0 "$STATUS" "the spec-only merge is valid"
assert_eq '[0,0]' "$(jq -c '[.trace["planned-closed"],.trace["planned-unknown"]]' <<< "$OUTPUT")"
assert_not_contains "$OUTPUT" 'Merged without closing'
assert_not_contains "$OUTPUT" 'Specified with no open tasks'
run bash "$B/status.sh" --json
assert_eq '[3,8,false]' "$(jq -c '.changes[] | select(.id == "021-plan") | [.open_tasks,.age_days,.merged_unclosed]' <<< "$OUTPUT")"

git checkout -qb deliver-first
sed -i.bak '/^- \[ \] First piece$/d' "$path"; rm "$path.bak"
mkdir -p src; printf 'first\n' > src/export.txt
git add specs src && git commit -qm 'Deliver the first piece' && approve_export_head || exit 1
before="$(git rev-parse HEAD)"
run bash "$B/close-change.sh" --pr "$pr" "$id" 'export — R-01 — complete — #7'
assert_eq 1 "$STATUS" 'open tasks prevent closing even with approval'
assert_contains "$OUTPUT" 'finish or delete its tasks, or change Step for an owner disposition, first'
assert_eq "$before" "$(git rev-parse HEAD)"
assert_eq '' "$(git status --porcelain)" 'refusal leaves no writes'
land_piece || exit 1
assert_file "$path"
run bash "$B/doctor.sh" --json
assert_eq 0 "$STATUS"
assert_not_contains "$OUTPUT" 'Merged without closing'
assert_not_contains "$OUTPUT" 'Specified with no open tasks'
run bash "$B/status.sh" --json
assert_eq '[2,false]' "$(jq -c '.changes[] | select(.id == "021-plan") | [.open_tasks,.merged_unclosed]' <<< "$OUTPUT")"

it "an indented comment example does not hide visible tasks from status or close"
git checkout -qb indented-example || exit 1
sed -i.bak '/^- \[ \] /d' "$path"; rm "$path.bak"
cat >> "$path" <<'MD'

    <!-- displayed as indented code

- [ ] Finish delivery
MD
git commit -qam 'Add an indented example before an open task' && approve_export_head || exit 1
before="$(git rev-parse HEAD)"
run bash "$B/status.sh" --json
assert_eq '[1]' "$(jq -c '[.changes[] | select(.id == "021-plan") | .open_tasks]' <<< "$OUTPUT")"
run bash "$B/close-change.sh" --pr "$pr" "$id" 'export — R-01 — complete — #7'
assert_eq 1 "$STATUS" 'the visible task prevents closing'
assert_contains "$OUTPUT" 'is specified and still has open tasks'
assert_eq "$before" "$(git rev-parse HEAD)" 'the task prevents a closing commit'

it "the final implementing PR closes the specified record"
git checkout -qb deliver-rest "$DEFAULT" || exit 1
sed -i.bak '/^- \[ \] /d' "$path"; rm "$path.bak"
sed -i.bak 's/, planned: 021-plan//' specs/product.md; rm specs/product.md.bak
printf 'second\nthird\n' >> src/export.txt
git commit -qam 'Deliver the remaining pieces' || exit 1
run bash "$B/doctor.sh"
assert_contains "$OUTPUT" 'Specified with no open tasks: 021-plan; close it in this PR (close-change.sh) or change Step'
approve_export_head || exit 1
run bash "$B/close-change.sh" --pr "$pr" "$id" 'export — R-01 — complete — #7'
assert_eq 0 "$STATUS" "the default branch has a specified record: $OUTPUT"
if [ "$STATUS" -eq 0 ]; then
    assert_eq "D"$'\t'"$path" "$(git diff-tree -r --no-commit-id --name-status HEAD -- "$path")"
    assert_eq '- 2026-11-09 021-plan: export — R-01 — complete — #7' "$(git show "HEAD:$entry")"
    approve_export_head || exit 1
    run bash "$B/check-review.sh" --pr "$pr" "$id"
    assert_eq 0 "$STATUS" "the closed head passes: $OUTPUT"
    land_piece || exit 1
    run bash "$B/doctor.sh" --json
    assert_eq 0 "$STATUS"
    assert_eq '[0,0]' "$(jq -c '[.trace["planned-closed"],.trace["planned-unknown"]]' <<< "$OUTPUT")"
    assert_not_contains "$OUTPUT" 'Closed without a log entry'
    assert_not_contains "$OUTPUT" 'Specified with no open tasks'
fi

it "only the default branch can authorize closing an already-merged record"
git checkout -q "$DEFAULT"
id=022-legacy
path="specs/changes/$id.md"
record "$id" T1 none
git add "$path" && git commit -qm 'Merge a non-specified record' && git update-ref "$integration" HEAD || exit 1
git checkout -qb flip-step
legacy_refusal="close-change.sh: $path is already on origin/$DEFAULT: a change merged with its record closes inside the next relevant PR, before that PR's final review (close-change.sh --ride-along; review.md, Closing)"
run bash "$B/close-change.sh" --pr "$pr" "$id" 'legacy — R-01 — complete — #7'
assert_eq 1 "$STATUS"
assert_eq "$legacy_refusal" "$OUTPUT"
sed -i.bak 's/\*\*Step\*\*: review/**Step**: specified/' "$path"; rm "$path.bak"
git commit -qam 'Change Step only on the implementing branch' || exit 1
run bash "$B/close-change.sh" --pr "$pr" "$id" 'legacy — R-01 — complete — #7'
assert_eq 1 "$STATUS"
assert_eq "$legacy_refusal" "$OUTPUT"
run bash "$B/doctor.sh"
assert_contains "$OUTPUT" "Merged without closing: $id records" "doctor also uses the default branch copy"

it "an owner disposition can change Step and close with remaining tasks"
git checkout -q "$DEFAULT"
id=023-rebound
path="specs/changes/$id.md"
record "$id" T1 none '## Tasks' '- [ ] Rebound elsewhere'
sed -i.bak 's/\*\*Step\*\*: review/**Step**: specified/' "$path"; rm "$path.bak"
git add "$path" && git commit -qm 'Merge specified intent' && git update-ref "$integration" HEAD || exit 1
git checkout -qb disposition
sed -i.bak 's/\*\*Step\*\*: specified/**Step**: review/' "$path"; rm "$path.bak"
git commit -qam 'Record the owner disposition' && approve_head || exit 1
run bash "$B/close-change.sh" --pr "$pr" "$id" 'export variant — R-01 — rebound — #7'
assert_eq 0 "$STATUS" "changed Step lets the reviewed owner disposition close: $OUTPUT"
it "close before review: structural pass, then the gate passes at the exact close head and after a fix commit"
git checkout -q "$DEFAULT"
branch_with_code 031-early
EARLY="$(git rev-parse HEAD)"
run bash "$B/close-change.sh" --pr "$pr" 031-early "early — R-01 — #7"
assert_eq 1 "$STATUS" "the current mode still needs approvals first"
assert_contains "$OUTPUT" "meet the tier's approval minimum"
assert_eq "$EARLY" "$(git rev-parse HEAD)" "nothing committed by the current mode"
run bash "$B/close-change.sh" --before-review "$pr" 031-early "early — R-01 — #7"
assert_eq 2 "$STATUS" "--before-review takes no value; the PR comes from --pr"
run bash "$B/close-change.sh" --before-review --pr "$pr" 031-early "early — R-01 — #7"
assert_eq 0 "$STATUS" "closes with no host approval: $OUTPUT"
assert_contains "$OUTPUT" "before review"
assert_eq "$EARLY" "$(git rev-parse HEAD~1)" "one commit on top"
assert_eq "$(printf '.prdkit/history/log/031-early.md\nspecs/changes/031-early.md')" "$(git diff --name-only HEAD~1 HEAD)" "only the record and its entry"
assert_eq '- 2026-11-09 031-early: early — R-01 — #7' "$(cat .prdkit/history/log/031-early.md)" "the same entry as the current mode"
review_head
run bash "$B/check-review.sh" --pr "$pr" 031-early
assert_eq 1 "$STATUS" "the gate still needs the approvals: $OUTPUT"
approve_head
run bash "$B/check-review.sh" --pr "$pr" 031-early
assert_eq 0 "$STATUS" "every role approving the close head passes: $OUTPUT"
printf 'fix\n' > src/031-early.txt
git commit -qam "031-early: review fix" >/dev/null
review_head
run bash "$B/check-review.sh" --pr "$pr" 031-early
assert_eq 1 "$STATUS" "a fix commit needs the approvals again"
approve_head
run bash "$B/check-review.sh" --pr "$pr" 031-early
assert_eq 0 "$STATUS" "a fix commit after the close passes at its exact head: $OUTPUT"
assert_not_contains "$OUTPUT" "is still at this head" "the record stays closed"

it "close before review refuses what the current mode refuses"
git checkout -q "$DEFAULT"
branch_with_code 032-guard
GUARD="$(git rev-parse HEAD)"
echo stray > src/stray.txt; git add src/stray.txt
run bash "$B/close-change.sh" --before-review --pr "$pr" 032-guard "guard — R-01 — #7"
assert_eq 1 "$STATUS" "refuses other staged changes"; assert_contains "$OUTPUT" "other changes are staged"
git rm -q --cached src/stray.txt; rm -f src/stray.txt
echo '' >> specs/changes/032-guard.md
run bash "$B/close-change.sh" --before-review --pr "$pr" 032-guard "guard — R-01 — #7"
assert_eq 1 "$STATUS" "refuses a dirty record"; assert_contains "$OUTPUT" "commit the record edits first"
git checkout -q -- specs/changes/032-guard.md
run bash "$B/close-change.sh" --before-review --pr "$pr" 032-guard "$(printf 'x%.0s' $(seq 1 201))"
assert_eq 1 "$STATUS" "refuses an over-long row"; assert_contains "$OUTPUT" "over 200"
run bash "$B/close-change.sh" --before-review --pr "$pr" 033-other "other — R-01 — #7"
assert_eq 1 "$STATUS" "refuses a change with no record"
run bash "$B/close-change.sh" --before-review --ride-along --pr "$pr" 032-guard "guard — R-01 — #7"
assert_eq 1 "$STATUS" "refuses a ride-along combination"; assert_contains "$OUTPUT" "cannot combine with --ride-along"
run bash "$B/close-change.sh" --before-review 032-guard "guard — R-01 — #7"
assert_eq 2 "$STATUS" "GitHub mode still needs --pr"
for bad in --base '#7' https://github.com/owner/repo/pull/0 https://github.com/owner/repo/issues/7; do
    run bash "$B/close-change.sh" --before-review --pr "$bad" 032-guard "guard — R-01 — #7"
    assert_eq 2 "$STATUS" "reject invalid early-close locator: $bad"
    assert_contains "$OUTPUT" "--pr must be a github.com pull request URL"
done
run bash "$B/close-change.sh" --before-review --pr "$pr" 032-guard "guard — R-01 — #7"
assert_eq 0 "$STATUS" "then closes: $OUTPUT"
assert_eq "$GUARD" "$(git rev-parse HEAD~1)" "refusals left HEAD alone"
run bash "$B/close-change.sh" --before-review --pr "$pr" 032-guard "again — R-01 — #7"
assert_eq 1 "$STATUS" "a closed change cannot close twice"
git checkout -q "$DEFAULT"

it "a failed structural preview leaves the open record intact"
branch_with_code 034-refuse
record 034-refuse T0 none
git commit -qam 'lower the recorded tier' || exit 1
before="$(git rev-parse HEAD)"
run bash "$B/close-change.sh" --before-review --pr "$pr" 034-refuse "refuse — #7"
assert_eq 1 "$STATUS" "failed preview blocks early close"
assert_contains "$OUTPUT" "its floor is T1"
assert_contains "$OUTPUT" "did not pass structurally"
assert_eq "$before" "$(git rev-parse HEAD)"
assert_file specs/changes/034-refuse.md
assert_eq '' "$(git status --porcelain)"
git checkout -q "$DEFAULT"
finish
