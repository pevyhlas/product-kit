#!/usr/bin/env bash
# Installed lifecycle, host selection and retirement, with only synthetic transports.
source "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
TOOLS="$(mktemp -d)"; track_tmp "$TOOLS"
mkdir "$TOOLS/core" "$TOOLS/guard"
REAL_GIT="$(command -v git)"
HOST_CALLS="$TOOLS/transport"
export REAL_GIT HOST_CALLS
for util in awk basename bash cat chmod cmp comm cp cut date dirname env find getconf grep head ln ls mkdir mktemp mv od paste readlink rm rmdir sed sh sort stat tail tee touch tr uname uniq wc xargs; do
    ln -s "$(command -v "$util")" "$TOOLS/core/$util" || exit 1
done
for util in sha256sum shasum; do
    if path="$(command -v "$util")"; then ln -s "$path" "$TOOLS/core/$util"; fi
done
printf '#!/bin/sh\nREAL_GIT="%s"\nHOST_CALLS="%s"\n' "$REAL_GIT" "$HOST_CALLS" > "$TOOLS/core/git"
cat >> "$TOOLS/core/git" <<'EOF'
for arg do
    case "$arg" in
        fetch|pull|push|ls-remote|clone|remote-*)
            printf 'git %s\n' "$arg" >> "$HOST_CALLS"; exit 91 ;;
    esac
done
if [ -n "${MOVE_HEAD_TO:-}" ] && [ ! -e "$MOVE_MARKER" ]; then
    for arg do
        if [ "$arg" = "$MOVE_AT" ]; then
            : > "$MOVE_MARKER"
            "$REAL_GIT" update-ref HEAD "$MOVE_HEAD_TO" || exit 92
            break
        fi
    done
fi
exec "$REAL_GIT" "$@"
EOF
cat > "$TOOLS/guard/gh" <<'EOF'
#!/bin/sh
printf 'gh %s\n' "$*" >> "$HOST_CALLS"
exit 91
EOF
ln -s gh "$TOOLS/guard/git-remote-guard"
chmod +x "$TOOLS/core/git" "$TOOLS/guard/gh"
ln -s "$(command -v python3)" "$TOOLS/guard/python3"
offline() { PATH="$TOOLS/core" bash "$@"; }
guarded() { PATH="$TOOLS/guard:$TOOLS/core" bash "$@"; }
: > "$HOST_CALLS"

it 'a fresh direct installation needs no queue worker and diagnoses invalid governance'
direct="$(make_project)"; track_tmp "$direct"
cd "$direct" || exit 1
mkdir -p .prdkit/memory
printf '## Configuration\n- merge-mode: automatic\n' > .prdkit/memory/config.md
run offline .product-kit/scripts/init.sh --copy
assert_eq 1 "$STATUS" "$OUTPUT"
assert_contains "$OUTPUT" 'Invalid merge-mode'
printf '## Configuration\n- merge-mode: direct\n' > .prdkit/memory/config.md
run offline .product-kit/scripts/init.sh --copy
assert_eq 0 "$STATUS" "$OUTPUT" || finish
assert_file .prdkit/scripts/bash/review_merge_equivalence.py
assert_eq absent "$([ -e .prdkit/scripts/bash/merge_queue.py ] && echo present || echo absent)"
printf '{"version":2,"policy_paths":["**"]}\n' > .prdkit/memory/review-merge.json
run guarded .prdkit/scripts/bash/doctor.sh --checkout-only --strict
assert_contains "$OUTPUT" 'Invalid review-merge.json'
printf '{"version":2,"policy_paths":["review policy"]}\n' > .prdkit/memory/review-merge.json
run guarded .prdkit/scripts/bash/doctor.sh --checkout-only --strict
assert_not_contains "$OUTPUT" 'Invalid review-merge.json'
cd "$PK_ROOT" || exit 1

it 'a local install and T0 close use no host, jq, or Python'
repo="$(make_project)"; track_tmp "$repo"
repo="$(cd "$repo" && pwd -P)" || exit 1
cd "$repo" || exit 1
git branch -M main
installer=.product-kit/scripts/init.sh
bin=.prdkit/scripts/bash
run offline "$installer" --host none --copy
assert_eq 0 "$STATUS" "$OUTPUT" || finish
assert_contains "$(cat .prdkit/.manifest)" 'host: none'
for file in github-reviews-lib.sh review_checks.py pr-facts.py pr-state.sh ci-wait.sh check-pr-review.sh merge_queue.py review_producers.py \
    review_merge.py review_merge_equivalence.py \
    review_dispatch.py review_dispatch_host.py review_provenance.py review_handoff.py review-delivery.sh review_delivery.py; do
    if [ -e "$bin/$file" ]; then _no "unexpected local adapter file: $file"; else _ok "$file is absent"; fi
done
# shellcheck disable=SC2016 # check tool availability inside the controlled shell.
run env PATH="$TOOLS/core" bash -c 'for tool in gh jq python3; do if command -v "$tool"; then exit 1; fi; done'
# An if with no matching command leaves the shell-only loop successful.
assert_eq 0 "$STATUS" 'core fixture has no host tools or Python'
fill_seeded_policy "$repo" || exit 1
cat > .prdkit/memory/config.md <<'EOF'
## Configuration
- review-t0-paths: docs/
EOF
mkdir -p .prdkit/history
printf '# History\n\n- 2025-01-01 001-previous: Initial work — #1\n' > .prdkit/history/log.md
git add -A && git commit -qm installation || exit 1
base="$(git rev-parse HEAD)"
run offline "$bin/new-change.sh" --json --short-name local-docs 'Document behavior'
assert_eq 0 "$STATUS" "$OUTPUT"
cd .worktrees/002-local-docs || exit 1
id=002-local-docs
record="specs/changes/$id.md"
mkdir docs
printf 'Guide\n' > docs/guide.md
printf '# Documentation\n\n**Tier**: T0\n\n## State\n- **Waiting on**: none\n- **Next**: close\n' > "$record"
git add -A && git commit -qm 'document behavior' || exit 1
printf 'Outside configured paths\n' > unexpected
git add unexpected && git commit -qm 'outside T0 policy' || exit 1
run offline "$bin/check-review.sh" "$id"
assert_eq 1 "$STATUS" "$OUTPUT"
assert_contains "$OUTPUT" 'T0 is docs only'
git revert --no-edit HEAD >/dev/null || exit 1
mkdir -p .prdkit/history/log
printf 'not a close row\n' > ".prdkit/history/log/$id.md"
git add ".prdkit/history/log/$id.md" && git commit -qm 'malformed history entry' || exit 1
run offline "$bin/check-review.sh" --json "$id"
assert_eq 1 "$STATUS" "$OUTPUT"
assert_contains "$OUTPUT" "must hold one line"
git revert --no-edit HEAD >/dev/null || exit 1
printf 'unterminated' >> .prdkit/history/log.md
git add .prdkit/history/log.md && git commit -qm 'unterminated folded history' || exit 1
run offline "$bin/check-review.sh" --json "$id"
assert_eq 1 "$STATUS" "$OUTPUT"
assert_contains "$OUTPUT" '.prdkit/history/log.md'
assert_contains "$OUTPUT" 'must be non-empty LF-terminated Markdown'
git revert --no-edit HEAD >/dev/null || exit 1
reviewed="$(git rev-parse HEAD)"
run offline "$bin/check-review.sh" --json --diagnostics "$id"
assert_eq 0 "$STATUS" "$OUTPUT"
assert_eq structural "$(jq -r .authority <<< "$OUTPUT")"
assert_eq "$base" "$(jq -r .diagnostics.policy_at <<< "$OUTPUT")"
assert_eq refs/heads/main "$(jq -r .diagnostics.base_ref <<< "$OUTPUT")"
assert_eq false "$(jq -r .base_trusted <<< "$OUTPUT")"
assert_eq '[]' "$(jq -c .warnings <<< "$OUTPUT")"
run offline "$bin/close-change.sh" "$id" 'Document behavior — R-01 — complete'
assert_eq 0 "$STATUS" "$OUTPUT"
assert_contains "$OUTPUT" "Approval is the project's responsibility and was not host-verified."
assert_eq "$reviewed" "$(git rev-parse HEAD^)"
assert_contains "$(cat ".prdkit/history/log/$id.md")" "— commit $reviewed"
assert_eq "$(printf '%s\n' ".prdkit/history/log/$id.md" "$record")" "$(git diff-tree --no-commit-id --name-only -r HEAD)"
run offline "$bin/check-review.sh" "$id"
assert_eq 0 "$STATUS" 'structural gate checks the closing head as well'
cd "$repo" || exit 1
git merge -q --ff-only "$id" || exit 1
run offline "$bin/cleanup-change.sh" --closed --json
assert_eq 0 "$STATUS" "$OUTPUT"
assert_eq 1 "$(printf '%s\n' "$OUTPUT" | tail -n 1 | jq '.paths | length')" "$OUTPUT"
cat ".prdkit/history/log/$id.md" >> .prdkit/history/log.md
git add .prdkit/history/log.md && git rm -q ".prdkit/history/log/$id.md" &&
    git commit -qm 'fold the local close row' || exit 1
assert_contains "$(cat .prdkit/history/log.md)" '001-previous: Initial work — #1'
assert_contains "$(cat .prdkit/history/log.md)" "— commit $reviewed"

it 'guarded local T1 can review, collect facts, package and close, even with a configured remote'
git remote add origin guard::never-contact || exit 1
run guarded "$bin/new-change.sh" --json --short-name local-work 'Implement behavior'
assert_eq 0 "$STATUS" "$OUTPUT"
cd .worktrees/003-local-work || exit 1
id=003-local-work
record="specs/changes/$id.md"
printf '# Implementation\n\n**Tier**: T1 · **Tags**: topic\n\n## State\n- **Waiting on**: none\n- **Next**: close\n' > "$record"
printf 'Behavior\n' > implementation
git add -A && git commit -qm 'implement behavior' || exit 1
reviewed="$(git rev-parse HEAD)"
pr=https://github.com/owner/repo/pull/7
run guarded "$bin/check-review.sh" --pr "$pr" --json "$id"
assert_eq 0 "$STATUS" "$OUTPUT"
assert_eq '["T1 review minimum was not host-verified."]' "$(jq -c .warnings <<< "$OUTPUT")"
assert_eq '["",false,[],[]]' "$(jq -c '[.pr_head,.head_is_pr_head,.reviews,.blocking]' <<< "$OUTPUT")"
run guarded "$bin/facts.sh" "$id" --pr 7
assert_eq 0 "$STATUS" "$OUTPUT"
facts_dir=".prdkit/cache/evidence/$id/facts"
assert_eq 'not collected: host is none' "$(jq -r .facts.ci.result "$facts_dir/index.json")"
assert_eq null "$(jq -r .facts.ci.exit_status "$facts_dir/index.json")"
run guarded "$bin/facts.sh" "$id" --pr 7 --verify
assert_eq 0 "$STATUS" "$OUTPUT"
range_base="$(git merge-base main HEAD)"
run guarded "$bin/build-review-package.sh" "$id" "$range_base" "$reviewed" --facts
assert_eq 0 "$STATUS" "$OUTPUT"
pkg="$(jq -r .PACKAGE_DIR <<< "$OUTPUT")"
if cmp -s "$facts_dir/index.json" "$pkg/evidence/facts/index.json"; then
    _ok 'facts index is attached byte-for-byte'
else _no 'facts index is not attached byte-for-byte'; fi
run guarded "$bin/check-delivery.sh" --json
assert_eq 0 "$STATUS" "$OUTPUT"
assert_eq LOCAL_ONLY "$(jq -r .transport <<< "$OUTPUT")"

it 'local provenance selects only a named local branch and fails closed on bad inputs'
git branch custom "$range_base"
git tag base-tag "$range_base"
git update-ref refs/remotes/origin/other "$range_base"
for ref in custom refs/heads/custom base-tag refs/remotes/origin/other HEAD "$range_base" "$id"; do
    run guarded "$bin/check-review.sh" --base "$ref" --json "$id"
    case "$ref" in custom|refs/heads/custom)
        assert_eq 0 "$STATUS" "$OUTPUT"
        assert_eq refs/heads/custom "$(jq -r .base <<< "$OUTPUT")" ;;
    *) assert_eq 2 "$STATUS" "refuse non-integration base $ref: $OUTPUT" ;; esac
done
git branch -m main saved-main
run guarded "$bin/check-review.sh" "$id"
assert_eq 2 "$STATUS" 'no main/master does not use a remote or a custom branch implicitly'
run guarded "$bin/check-review.sh" --base custom "$id"
assert_eq 0 "$STATUS" "$OUTPUT"
git branch master "$range_base"
run guarded "$bin/check-review.sh" --json "$id"
assert_eq 0 "$STATUS" "$OUTPUT"
assert_eq refs/heads/master "$(jq -r .base <<< "$OUTPUT")"
git branch main/topic "$range_base" || exit 1
run guarded "$bin/check-review.sh" --json "$id"
assert_eq 0 "$STATUS" "main/topic is not an integration branch: $OUTPUT"
assert_eq refs/heads/master "$(jq -r .base <<< "$OUTPUT" 2>/dev/null)"
git branch -D main/topic >/dev/null || exit 1
main_ref="$(git rev-parse --git-path refs/heads/main)"
printf 'broken\n' > "$main_ref"
run guarded "$bin/check-review.sh" "$id"
assert_eq 2 "$STATUS" 'a broken main does not fall back to master'
rm -f -- "$main_ref"
git branch -m saved-main main

bad_blob="$(git rev-parse "$reviewed:$record")"
object="$(git rev-parse --git-path "objects/${bad_blob:0:2}/${bad_blob:2}")"
mv "$object" "$TOOLS/missing-blob" || exit 1
run guarded "$bin/check-review.sh" --json "$id"
assert_eq 1 "$STATUS" 'missing required record object cannot pass'
mv "$TOOLS/missing-blob" "$object" || exit 1

prev="$(git rev-parse HEAD)"
sed 's/Tier\*\*: T1/Tier**: T0/' "$record" > .replacement
mv .replacement "$record"
git add -- "$record" && git commit -qm 'invalid tier' || exit 1
run guarded "$bin/close-change.sh" "$id" 'Implement behavior — R-01 — complete'
assert_eq 1 "$STATUS" 'failed structure cannot close'
assert_contains "$OUTPUT" 'its floor is T1'
assert_eq '' "$(git status --porcelain)"
assert_eq absent "$([ -e ".prdkit/history/log/$id.md" ] && echo present || echo absent)"
git revert --no-edit HEAD >/dev/null || exit 1
reviewed="$(git rev-parse HEAD)"
assert_eq "$prev" "$(git rev-parse HEAD^^)"

it 'close refuses a HEAD move before publication or at commit time'
later="$(git commit-tree "$(git rev-parse 'HEAD^{tree}')" -p "$reviewed" -m 'concurrent commit')" || exit 1
MOVE_HEAD_TO="$later" MOVE_AT=merge-base MOVE_MARKER="$TOOLS/moved" \
    run guarded "$bin/close-change.sh" "$id" 'Implement behavior — R-01 — complete'
assert_eq 1 "$STATUS" "$OUTPUT"
assert_contains "$OUTPUT" 'HEAD moved after the review check'
assert_eq "$later" "$(git rev-parse HEAD)"
assert_eq absent "$([ -e ".prdkit/history/log/$id.md" ] && echo present || echo absent)"
git update-ref HEAD "$reviewed" "$later" || exit 1

late_checkout="$TOOLS/late-close"
git worktree add -q --detach "$late_checkout" "$reviewed" || exit 1
(
    cd "$late_checkout" || exit 1
    MOVE_HEAD_TO="$later" MOVE_AT=commit MOVE_MARKER="$TOOLS/late-moved" \
        guarded "$bin/close-change.sh" "$id" 'Implement behavior — R-01 — complete'
) > "$TOOLS/late-output" 2>&1
assert_eq 1 "$?" 'close refuses after a HEAD move at commit time'
closing="$(git -C "$late_checkout" rev-parse HEAD)" || exit 1
assert_eq "$later" "$(git -C "$late_checkout" rev-parse HEAD^)"
assert_eq "close-change.sh: the closing commit $closing is not based on the reviewed commit $reviewed" \
    "$(cat "$TOOLS/late-output")" 'late refusal prints only the diagnostic'
git worktree remove "$late_checkout" || exit 1

it 'close refuses control characters and a 201-character row; records a 200-character row'
run guarded "$bin/close-change.sh" --pr $'not\none line' "$id" 'Implement behavior'
assert_eq 1 "$STATUS" "$OUTPUT"
# Length oracle: the fixed date/id, appended commit and PR, and tags all count.
fixed="$(printf '%s' "- 2026-01-01 $id:  — commit $reviewed — PR #7 · **Tags**: topic" | LC_ALL=C tr -d '\200-\277' | wc -c)"
run guarded "$bin/close-change.sh" --date 2026-01-01 --pr '#7' "$id" "$(printf '%0*d' "$((201 - fixed))" 1)"
assert_eq 1 "$STATUS" "$OUTPUT"
assert_contains "$OUTPUT" '201 characters, over 200'
run guarded "$bin/close-change.sh" --date 2026-01-01 --pr '#7' "$id" "$(printf '%0*d' "$((200 - fixed))" 1)"
assert_eq 0 "$STATUS" "$OUTPUT"
assert_contains "$OUTPUT" 'T1 review minimum was not host-verified.'
assert_contains "$(cat ".prdkit/history/log/$id.md")" "— commit $reviewed — PR #7 · **Tags**: topic"
assert_eq "$reviewed" "$(git rev-parse HEAD^)"
cd "$repo" || exit 1
git merge -q --ff-only "$id" || exit 1
run guarded "$bin/doctor.sh" --json
assert_eq pass "$(jq -r .result <<< "$OUTPUT")" "$OUTPUT"
assert_eq none "$(jq -r .adoption.host <<< "$OUTPUT")"
run guarded "$bin/status.sh" --json
assert_eq 0 "$STATUS" "$OUTPUT"
assert_eq refs/heads/main "$(jq -r .adoption.local_integration_ref <<< "$OUTPUT")"
run guarded "$bin/cleanup-change.sh" --closed
assert_eq 0 "$STATUS" "$OUTPUT"
run guarded "$bin/new-change.sh" --json --short-name next-work 'Review next work'
assert_eq 0 "$STATUS" "$OUTPUT"
assert_contains "$OUTPUT" '"CHANGE_ID":"004-next-work"'
assert_eq '' "$(cat "$HOST_CALLS")" 'no hosted or Git network invocation'

it 'local path policy reports advisory lifts and lenses and permits offline close'
local_policy="$(make_inited_project --host none)"; track_tmp "$local_policy"
cd "$local_policy" || exit 1
git branch -M main
fill_seeded_policy "$local_policy" || exit 1
printf '\n## Review registry\n| Identity | Role |\n|---|---|\n| code | reviewer |\n| design | reviewer |\n' >> .prdkit/memory/agents.md
cat > .prdkit/memory/config.md <<'EOF'
## Configuration
- review-t0-paths: docs/
- review-lenses: code=bot:1001, design=user:1004
- review-path-policy: {"paths":[{"glob":"**","min_tier":"T0"},{"glob":"docs/**","require":["code"]},{"glob":"implementation","min_tier":"T3"},{"glob":".prdkit/history/log/**","require":["design"]}]}
EOF
git add -A && git commit -qm 'local trusted path policy' || exit 1
git remote add origin guard::never-contact || exit 1
git checkout -qb 001-local-policy
mkdir -p specs/changes docs
record=specs/changes/001-local-policy.md
printf '**Tier**: T0\n' > "$record"
printf 'docs\n' > docs/note
git add -A && git commit -qm docs || exit 1
run guarded "$bin/check-review.sh" --json 001-local-policy
assert_eq 0 "$STATUS" "$OUTPUT"
assert_eq '["structural","T0","not-applicable","not-checked",null,1]' "$(jq -c \
    '[.authority,.tier,.review_path_policy.issuer_policy.state,.review_path_policy.required_lenses[0].state,
      .review_path_policy.required_lenses[0].approval,(.warnings|length)]' <<< "$OUTPUT")"
printf '**Tier**: T1\n' > "$record"
printf 'code\n' > implementation
git add -A && git commit -qm 'implementation' || exit 1
run guarded "$bin/check-review.sh" --json 001-local-policy
assert_eq 0 "$STATUS" "$OUTPUT"
assert_contains "$OUTPUT" 'T3 review minimum was not host-verified.'
assert_contains "$OUTPUT" 'Review path policy raises T1 to T3'
assert_contains "$OUTPUT" 'Required lens design was not host-verified'
run guarded "$bin/close-change.sh" 001-local-policy 'Reviewed locally'
assert_eq 0 "$STATUS" "$OUTPUT"
run guarded "$bin/check-review.sh" --json 001-local-policy
assert_eq 0 "$STATUS" "$OUTPUT"
assert_eq '["T3",["builtin-tier","path"]]' "$(jq -c \
    '[.tier,[.review_path_policy.required_lenses[]|select(.lens=="design")|.reasons[].kind]]' <<< "$OUTPUT")"
run offline "$bin/check-review.sh" --json 001-local-policy
assert_eq 1 "$STATUS"; assert_contains "$OUTPUT" 'Python 3.11 or newer'
printf '## Configuration\n- review-path-policy: {}\n' | trusted_edit refs/heads/main .prdkit/memory/config.md
run guarded "$bin/check-review.sh" --json 001-local-policy
assert_eq 1 "$STATUS"; assert_eq invalid "$(jq -r .review_path_policy.status <<< "$OUTPUT")"
assert_eq '' "$(cat "$HOST_CALLS")" 'opted-in local gate used no hosted or network tools'

it 'GitHub is the default and the same gate really invokes the host adapter'
hosted="$(make_inited_project)"; track_tmp "$hosted"
cd "$hosted" || exit 1
assert_contains "$(cat .prdkit/.manifest)" 'host: github'
fill_seeded_policy "$hosted" || exit 1
cat > .prdkit/memory/config.md <<'EOF'
## Configuration
- review-host: github
- review-publishers: bot:1001
- review-owner: user:1003
EOF
git add -A && git commit -qm policy || exit 1
git update-ref refs/remotes/origin/main HEAD
git symbolic-ref refs/remotes/origin/HEAD refs/remotes/origin/main
git checkout -qb 001-hosted
mkdir -p specs/changes
printf '# Hosted\n\n**Tier**: T0\n' > specs/changes/001-hosted.md
git add -A && git commit -qm hosted || exit 1
run env PATH="$TOOLS/guard:$PATH" bash "$bin/check-review.sh" --pr "$pr" 001-hosted
assert_eq 1 "$STATUS" 'fatal gh shim rejects a hosted gate'
assert_contains "$(cat "$HOST_CALLS")" 'gh api'
use_gh_stub
fx_pr 7 "$(git rev-parse HEAD)"
run bash "$bin/check-review.sh" --pr "$pr" --json 001-hosted
assert_eq 0 "$STATUS" "$OUTPUT"
explicit="$OUTPUT"
sed '/^host: /d' .prdkit/.manifest > .git/legacy-manifest
cp .git/legacy-manifest .prdkit/.manifest
run bash "$bin/check-review.sh" --pr "$pr" --json 001-hosted
assert_eq 0 "$STATUS" "$OUTPUT"
assert_eq "$explicit" "$OUTPUT" 'legacy and explicit GitHub verdict bytes match'

it 'invalid manifest selections never silently become GitHub'
for value in 'host: ' 'host:none' ' host: none' 'host: other' $'host: github\nhost: none' $'host: none\r'; do
    { cat .git/legacy-manifest; printf '%s\n' "$value"; } > .prdkit/.manifest
    for action in review status installer; do
        case "$action" in
            review) run bash "$bin/check-review.sh" --json 001-hosted ;;
            status) run bash "$bin/status.sh" --json ;;
            installer) run bash "$installer" --check ;;
        esac
        if [ "$STATUS" -ne 0 ]; then _ok "$action refuses an invalid header"; else _no "$action accepted $value"; fi
        assert_contains "$OUTPUT" 'Supported values: none, github'
        assert_contains "$OUTPUT" 'https://github.com/pevyhlas/product-kit/issues'
    done
done

it 'switch preview is read-only and an interrupted upgrade keeps its intended host'
FAULT_TOOLS="$TOOLS/fault"
mkdir "$FAULT_TOOLS"
REAL_MV="$(command -v mv)"
REAL_RM="$(command -v rm)"
export REAL_MV REAL_RM
cat > "$FAULT_TOOLS/retirement" <<'EOF'
#!/bin/bash
tool="${0##*/}"; path="${!#}"
case "$tool:$INSTALL_FAULT:$path" in
    rm:retired:*/.prdkit/scripts/bash/github-reviews-lib.sh) "$REAL_RM" "$@" && exit 79 ;;
    mv:manifest:*/.prdkit/.manifest) exit 76 ;;
    mv:published:*/.prdkit/.manifest) "$REAL_MV" "$@" && exit 76 ;;
esac
case "$tool" in rm) exec "$REAL_RM" "$@" ;; mv) exec "$REAL_MV" "$@" ;; esac
EOF
chmod +x "$FAULT_TOOLS/retirement"
ln -s retirement "$FAULT_TOOLS/mv"
ln -s retirement "$FAULT_TOOLS/rm"
for fault in retired manifest published; do
    repo="$(make_inited_project --copy)"; track_tmp "$repo"
    cd "$repo" || exit 1
    git add -A && git commit -qm installed || exit 1
    run bash "$installer" --check --host none
    assert_contains "$OUTPUT" 'RETIRED'
    assert_contains "$OUTPUT" "Run 'bash $installer --upgrade --host none'"
    assert_file "$bin/check-pr-review.sh"
    assert_eq '' "$(git status --porcelain)"
    run bash "$installer" --host none
    assert_contains "$OUTPUT" 'requires --upgrade'
    run env PATH="$FAULT_TOOLS:$PATH" INSTALL_FAULT="$fault" bash "$installer" --upgrade --host none
    if [ "$STATUS" -ne 0 ]; then _ok "$fault interrupts host switch"; else _no "$fault did not interrupt host switch"; fi
    assert_contains "$(cat .prdkit/.install-state)" 'host: none'
    run bash "$installer" --upgrade --host github
    assert_eq 1 "$STATUS" "$OUTPUT"
    assert_contains "$OUTPUT" 'Interrupted installation selected host none'
    run bash "$installer" --upgrade
    assert_eq 0 "$STATUS" "$OUTPUT"
    assert_contains "$(cat .prdkit/.manifest)" 'host: none'
    assert_eq absent "$([ -e "$bin/github-reviews-lib.sh" ] && echo present || echo absent)"
    assert_eq absent "$([ -e .prdkit/.install-state ] && echo present || echo absent)"
done
git add -A && git commit -qm local || exit 1
run bash "$installer" --upgrade --host github
assert_eq 0 "$STATUS" "$OUTPUT"
assert_file "$bin/github-reviews-lib.sh"
assert_contains "$(cat .prdkit/.manifest)" 'host: github'

it 'edited retired files stay unowned; current wrappers refuse local mode before Python'
printf '\n# Consumer customization.\n' >> "$bin/pr-state.sh"
printf '\n# Consumer customization.\n' >> "$bin/github-reviews-lib.sh"
git add -A && git commit -qm 'customized installed helpers' || exit 1
run bash "$installer" --upgrade --host none
assert_eq 0 "$STATUS" "$OUTPUT"
assert_contains "$OUTPUT" 'Kept retired files'
assert_not_contains "$(cat .prdkit/.manifest)" 'scripts/bash/github-reviews-lib.sh'
assert_file "$bin/github-reviews-lib.sh"
run offline "$bin/pr-state.sh" 7
assert_eq 2 "$STATUS" "$OUTPUT"
assert_contains "$OUTPUT" 'unavailable when Product-Kit host is none'

it 'a symlink installation and its upgrade prove the selected inventory from pinned source'
repo="$(make_project)"; track_tmp "$repo"
cd "$repo" || exit 1
git rm -rq --cached .product-kit || exit 1
git -C .product-kit init -q
git -C .product-kit -c user.name=Fixture -c user.email=fixture@example.invalid add -A
git -C .product-kit -c user.name=Fixture -c user.email=fixture@example.invalid commit -qm 'pinned source' || exit 1
pin="$(git -C .product-kit rev-parse HEAD)"
git update-index --add --cacheinfo "160000,$pin,.product-kit"
printf '[submodule ".product-kit"]\n\tpath = .product-kit\n\turl = https://example.invalid/kit.git\n' > .gitmodules
run bash "$installer" --symlink --host none
assert_eq 0 "$STATUS" "$OUTPUT"
assert_symlink .claude/commands/prdkit.md
assert_file "$bin/review_path_policy.py"
assert_contains "$(cat .prdkit/.manifest)" 'scripts/bash/review_path_policy.py'
git add -A && git commit -qm 'pinned local install' || exit 1
run bash "$bin/check-adoption.sh" --require-source --head HEAD --json
assert_eq 0 "$STATUS" "$OUTPUT"
assert_eq verified "$(jq -r .source_verification <<< "$OUTPUT")"
run bash "$installer" --upgrade --host github
assert_eq 0 "$STATUS" "$OUTPUT"
assert_symlink .claude/commands/prdkit.md
assert_file "$bin/review_path_policy.py"
assert_contains "$(cat .prdkit/.manifest)" 'scripts/bash/review_path_policy.py'
git add -A && git commit -qm 'pinned hosted install' || exit 1
run bash "$bin/check-adoption.sh" --require-source --head HEAD --json
assert_eq 0 "$STATUS" "$OUTPUT"
assert_eq verified "$(jq -r .source_verification <<< "$OUTPUT")"
finish
