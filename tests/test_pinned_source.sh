#!/usr/bin/env bash
# Exact-object installation proof, using local synthetic Git repositories only.
source "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
source "$PK_ROOT/scripts/install-lib.sh"

PROJ="$(make_project)"; track_tmp "$PROJ"
PROJ="$(CDPATH='' cd "$PROJ" && pwd -P)"
cd "$PROJ" || exit 1
git rm -rq --cached .product-kit || exit 1
git -C .product-kit init -q
git -C .product-kit config user.name test
git -C .product-kit config user.email t@example.com
# Distinct fixture versions exercise an ordinary upgrade with the same format.
printf '10.0.0\n' > .product-kit/VERSION
git -C .product-kit add -A
git -C .product-kit commit -qm 'synthetic source before upgrade' || exit 1
OLD_PIN="$(git -C .product-kit rev-parse HEAD)"
git update-index --add --cacheinfo "160000,$OLD_PIN,.product-kit"
printf '[submodule ".product-kit"]\n\tpath = .product-kit\n\turl = https://example.invalid/kit.git\n' > .gitmodules
printf 'Consumer prefix.\n' > AGENTS.md
bash .product-kit/scripts/init.sh --copy --harness all --with agent-tiers >/dev/null || exit 1
printf '\nConsumer suffix without final newline.' >> AGENTS.md
printf '# Policy\n- **Rigor**: full\n' > .prdkit/memory/constitution.md
printf '# Local configuration\n## Configuration\n' > .prdkit/memory/config.md
printf '\nCustomized template.\n' >> .prdkit/templates/spec-template.md
policy="$(install_hash_stream < .prdkit/memory/constitution.md)"
template="$(install_hash_stream < .prdkit/templates/spec-template.md)"
git add -A
git commit -qm 'prepared policy and initial installation' || exit 1
git remote add origin https://example.invalid/consumer.git
git update-ref refs/remotes/origin/main HEAD
git symbolic-ref refs/remotes/origin/HEAD refs/remotes/origin/main
SCRIPT="$PROJ/.prdkit/scripts/bash/check-adoption.sh"

check_source() { run bash "$SCRIPT" --require-source --json "$@"; }
reject_source() {
    check_source "$@"
    assert_eq 1 "$STATUS" 'strict proof refuses invalid installation'
    assert_contains "$OUTPUT" '"source_verification":"failed"' 'no source-verified success'
}
save_manifest() { cp .prdkit/.manifest .git/manifest.saved; }
restore_manifest() { cp .git/manifest.saved .prdkit/.manifest; }

it 'prepared upgrade needs one installer command and no copied hashes'
printf '10.1.0\n' > .product-kit/VERSION
printf '\nNew shipped command content.\n' >> .product-kit/commands/prdkit.md
git -C .product-kit add -A
git -C .product-kit commit -qm 'synthetic prepared upgrade' || exit 1
PIN="$(git -C .product-kit rev-parse HEAD)"
git add .product-kit
git commit -qm 'prepared committed source pointer' || exit 1
use_gh_stub || exit 1
run bash .product-kit/scripts/init.sh --upgrade --without agent-tiers --spec-root owner/root
assert_eq 0 "$STATUS" "one-command prepared upgrade: $OUTPUT"
check_source
assert_eq 0 "$STATUS" "strict source proof: $OUTPUT"
assert_contains "$OUTPUT" '"source_verification":"verified"' 'source proof is explicit'
assert_contains "$(cat .prdkit/.manifest)" 'spec-root: owner/root' 'source proof accepts the topology header'
assert_contains "$OUTPUT" "\"source_revision\":\"$PIN\"" 'revision derives from committed gitlink'
assert_eq "$policy" "$(install_hash_stream < .prdkit/memory/constitution.md)" 'custom policy preserved'
assert_eq "$template" "$(install_hash_stream < .prdkit/templates/spec-template.md)" 'custom template preserved'
assert_contains "$(cat AGENTS.md)" 'Consumer prefix.' 'unmanaged prefix preserved'
assert_eq '.' "$(tail -c 1 AGENTS.md)" 'unmanaged suffix keeps absent final newline'
assert_eq absent "$([ -e .prdkit/scripts/bash/render-agents.sh ] && echo present || echo absent)" 'deselected optional helper is absent'
git add -A
git commit -qm 'installed prepared upgrade' || exit 1
HEAD_SHA="$(git rev-parse HEAD)"
check_source --head "$HEAD_SHA"
assert_eq 0 "$STATUS" "committed proof: $OUTPUT"
assert_eq false "$(test -s "$GH_STUB_DIR/requests" && echo true || echo false)" 'installer and source proof made no host calls'

it 'direct installs retire only the queue worker; strict proof follows the selected revision'
printf '%s\n' '- merge-mode: direct' >> .prdkit/memory/config.md
git commit -qm 'choose direct integration' -- .prdkit/memory/config.md
run bash .product-kit/scripts/init.sh --check
assert_contains "$OUTPUT" 'merge_queue.py' 'preview names the retiring helper'
run bash .product-kit/scripts/init.sh --upgrade
assert_eq 0 "$STATUS" "$OUTPUT" || finish
assert_not_contains "$(cat .prdkit/.manifest)" 'merge_queue.py'
assert_eq absent "$(test -e .prdkit/scripts/bash/merge_queue.py && echo present || echo absent)"
run python3 -IB - "$PROJ/.prdkit/scripts/bash" <<'PY'
import sys
sys.path.insert(0, sys.argv[1])
import review_handoff, review_dispatch, review_merge, review_producers
assert 'merge_queue' not in sys.modules
PY
assert_eq 0 "$STATUS" "direct dependencies: $OUTPUT"
git add -A && git commit -qm 'install direct' || exit 1
direct="$(git rev-parse HEAD)"
run bash .product-kit/scripts/init.sh --force
assert_eq 1 "$STATUS" "$OUTPUT"
assert_contains "$OUTPUT" 'reset merge-mode: direct'
git sparse-checkout set --no-cone '/*' '!/.prdkit/memory/config.md' || exit 1
run bash .product-kit/scripts/init.sh --upgrade
assert_eq 1 "$STATUS" "$OUTPUT"
assert_contains "$OUTPUT" 'sparse checkout'
assert_eq '' "$(git status --porcelain)" 'no reset or worker installation'
git sparse-checkout disable || exit 1
assert_contains "$(cat .prdkit/memory/config.md)" 'merge-mode: direct'

it 'an unavailable sparse tree is not evidence that the project has no settings'
borrow="$(mktemp -d)"; track_tmp "$borrow"
git clone -q --bare "$PROJ" "$borrow/cache" || exit 1
git -C "$borrow/cache" config uploadpack.allowFilter true
git clone -q --filter=blob:none --reference "$borrow/cache" "file://$borrow/cache" "$borrow/clone" || exit 1
git -C "$borrow/clone" sparse-checkout set --cone --sparse-index keep || exit 1
assert_contains "$(git -C "$borrow/clone" ls-files --sparse -t)" 'S .prdkit/'
mv "$borrow/cache" "$borrow/offline" || exit 1
run bash .product-kit/scripts/init.sh --target "$borrow/clone" --copy
assert_eq 1 "$STATUS" 'missing objects must stop installation'
assert_eq absent "$([ -e "$borrow/clone/.prdkit" ] && echo present || echo absent)" 'nothing seeded'
mv "$borrow/offline" "$borrow/cache" || exit 1
assert_eq '' "$(git -C "$borrow/clone" status --porcelain)" 'restored profile is unchanged'

it 'committed proof ignores dirty settings and queue support can be restored'
printf '%s\n' '- merge-mode: queue' >> .prdkit/memory/config.md
reject_source
assert_contains "$OUTPUT" 'Invalid merge-mode'
check_source --head "$direct"
assert_eq 0 "$STATUS" "committed direct proof ignores checkout changes: $OUTPUT"
printf '# Local configuration\n## Configuration\n- merge-mode: queue\n' > .prdkit/memory/config.md
git commit -qm 'restore queue support' -- .prdkit/memory/config.md
run bash .product-kit/scripts/init.sh --upgrade
assert_eq 0 "$STATUS" "$OUTPUT"
assert_file .prdkit/scripts/bash/merge_queue.py
check_source
assert_eq 0 "$STATUS" "restored queue proof: $OUTPUT"
git reset -q --hard "$HEAD_SHA" || exit 1

it 'a recomputed malicious manifest never substitutes for source bytes'
save_manifest
cp .prdkit/scripts/bash/status.sh .git/status.saved
printf '\n# Unreviewed installed change.\n' >> .prdkit/scripts/bash/status.sh
bad="$(install_hash_stream < .prdkit/scripts/bash/status.sh)"
awk -v h="$bad" '$2 == ".prdkit/scripts/bash/status.sh" { print h "  " $2; next } { print }' .git/manifest.saved > .prdkit/.manifest
reject_source
assert_contains "$OUTPUT" 'Installed content differs from pinned source: .prdkit/scripts/bash/status.sh' 'exact content comparison fails'
assert_contains "$OUTPUT" 'Manifest differs from pinned source' 'rewritten digest also fails'
cp .git/status.saved .prdkit/scripts/bash/status.sh
restore_manifest

it 'missing and extra paths cannot disappear into rewritten manifests'
for target in .prdkit/scripts/bash/status.sh .prdkit/scripts/bash/merge_queue.py .prdkit/workflows/review.md .claude/commands/prdkit.md; do
    mv "$target" .git/path.saved
    awk -v p="$target" '$2 != p' .git/manifest.saved > .prdkit/.manifest
    reject_source
    assert_contains "$OUTPUT" "Manifest must record exactly one installed path: $target" 'omitted mapping is found'
    mv .git/path.saved "$target"
    restore_manifest
done
for target in .prdkit/scripts/bash/extra.sh .prdkit/workflows/extra.md .opencode/commands/prdkit-extra.md; do
    printf 'extra\n' > "$target"
    reject_source
    assert_contains "$OUTPUT" "Unexpected kit-owned installed path: $target" 'unrecorded disk path found'
    printf '%s  %s\n' "$(install_hash_stream < "$target")" "$target" >> .prdkit/.manifest
    reject_source
    assert_contains "$OUTPUT" "Unexpected installed manifest path: $target" 'self-recorded extra also fails'
    rm "$target"; restore_manifest
done
mv .prdkit/templates/spec-template.md .git/template.saved
reject_source
assert_contains "$OUTPUT" 'Missing project-owned installed path' 'missing conffile is not a customization'
mv .git/template.saved .prdkit/templates/spec-template.md

it 'Git executable modes and copy types are enforced'
chmod -x .prdkit/scripts/bash/status.sh
reject_source
assert_contains "$OUTPUT" 'Installed Git mode mismatch' 'missing executable bit fails'
# Git records only the owner execute bit; group/other execute does not count.
chmod go+x .prdkit/scripts/bash/status.sh
reject_source
assert_contains "$OUTPUT" 'Installed Git mode mismatch' 'group/other execute without owner execute fails'
chmod go-x .prdkit/scripts/bash/status.sh
chmod +x .prdkit/scripts/bash/status.sh
chmod +x .prdkit/workflows/review.md
reject_source
chmod -x .prdkit/workflows/review.md
mv .prdkit/scripts/bash/status.sh .git/path.saved
ln -s ../../../.git/path.saved .prdkit/scripts/bash/status.sh
reject_source
rm .prdkit/scripts/bash/status.sh
mv .git/path.saved .prdkit/scripts/bash/status.sh

it 'managed content is compared to a source object, not its mutable manifest digest'
cp AGENTS.md .git/agents.saved
sed 's/## Product-Kit workflow/## Altered workflow/' AGENTS.md > .git/agents.next
cp .git/agents.next AGENTS.md
section="$(managed_agents_section AGENTS.md | install_hash_stream)"
sed "s/^agents-section: .*/agents-section: $section/" .git/manifest.saved > .prdkit/.manifest
reject_source
assert_contains "$OUTPUT" 'managed section differs from pinned source' 'source section remains authoritative'
cp .git/agents.saved AGENTS.md; restore_manifest

it 'committed-head proof is independent of unrelated index and worktree substitutions'
printf '\nDirty installed bytes.\n' >> .prdkit/scripts/bash/status.sh
printf 'bad\n' > .prdkit/.manifest
git update-index --cacheinfo "160000,$OLD_PIN,.product-kit"
git add .prdkit/scripts/bash/status.sh .prdkit/.manifest
check_source --head "$HEAD_SHA"
assert_eq 0 "$STATUS" "committed objects ignore substitutions: $OUTPUT"
# Fixture-only index restoration, without touching any real checkout.
git read-tree "$HEAD_SHA"
cp .git/status.saved .prdkit/scripts/bash/status.sh
restore_manifest
check_source
assert_eq 0 "$STATUS" 'worktree proof also ignores a separate index gitlink'
git update-index --cacheinfo "160000,$OLD_PIN,.product-kit"
check_source
assert_eq 0 "$STATUS" 'worktree proof uses committed gitlink, never substituted index'
git read-tree "$HEAD_SHA"

it 'wrong committed revisions fail even when the index supplies the correct pin'
git update-index --cacheinfo "160000,$OLD_PIN,.product-kit"
tree="$(git write-tree)"
wrong_head="$(printf 'wrong synthetic gitlink\n' | git commit-tree "$tree" -p "$HEAD_SHA")"
git read-tree "$HEAD_SHA"
reject_source --head "$wrong_head"
assert_contains "$OUTPUT" 'Manifest version does not match pinned source' 'committed pointer, not index, determines source'

it 'source-worktree substitutions never redefine pinned source objects'
printf '999.0.0\n' > .product-kit/VERSION
printf '\nDirty source bytes.\n' >> .product-kit/scripts/status.sh
check_source --head "$HEAD_SHA"
assert_eq 0 "$STATUS" "source objects, not source worktree: $OUTPUT"
printf '10.1.0\n' > .product-kit/VERSION
git -C .product-kit show HEAD:scripts/status.sh > .product-kit/scripts/status.sh

it 'replacement refs cannot substitute consumer or source history'
git replace "$HEAD_SHA" "$wrong_head"
git -C .product-kit replace "$PIN" "$OLD_PIN"
check_source --head "$HEAD_SHA"
assert_eq 0 "$STATUS" "raw objects ignore replacement refs: $OUTPUT"
git replace -d "$HEAD_SHA" >/dev/null
git -C .product-kit replace -d "$PIN" >/dev/null

it 'explicit pin and manifest-hash restrictions remain binding'
cp .prdkit/memory/config.md .git/config.saved
sed 's/^## Configuration$/## Configuration — local restrictions/' .git/config.saved > .prdkit/memory/config.md
printf -- '- adoption-pin: %s\n- adoption-manifest-sha256: %s\n' "$PIN" "$(install_hash_stream < .prdkit/.manifest)" >> .prdkit/memory/config.md
check_source
assert_eq 0 "$STATUS" "matching explicit restrictions: $OUTPUT"
sed 's/^## Configuration$/## Configuration — local restrictions/' .git/config.saved > .prdkit/memory/config.md
printf -- '- adoption-pin: %s\n' "$OLD_PIN" >> .prdkit/memory/config.md
reject_source
assert_contains "$OUTPUT" 'Kit pin drift' 'explicit pin never ignored'
sed 's/^## Configuration$/## Configuration — local restrictions/' .git/config.saved > .prdkit/memory/config.md
printf -- '- adoption-manifest-sha256: %064d\n' 0 >> .prdkit/memory/config.md
reject_source
assert_contains "$OUTPUT" 'Manifest hash drift' 'explicit hash never ignored'
cp .git/config.saved .prdkit/memory/config.md

it 'missing source objects fail without fetching, installing or editing records'
object="$(git -C .product-kit rev-parse "$PIN:scripts/status.sh")"
object_file=".product-kit/.git/objects/${object:0:2}/${object:2}"
mv "$object_file" .git/object.saved
before="$(git status --porcelain --untracked-files=all --ignore-submodules=all)"
reject_source --head "$HEAD_SHA"
assert_contains "$OUTPUT" 'Missing pinned source object: scripts/status.sh' 'missing blob is explicit'
assert_eq "$before" "$(git status --porcelain --untracked-files=all --ignore-submodules=all)" 'verification writes no project state'
mv .git/object.saved "$object_file"
for object in "$PIN" "$(git -C .product-kit rev-parse "$PIN^{tree}")"; do
    object_file=".product-kit/.git/objects/${object:0:2}/${object:2}"
    mv "$object_file" .git/object.saved
    reject_source --head "$HEAD_SHA"
    assert_contains "$OUTPUT" 'Source proof unavailable: missing source' 'missing commit/tree also fail'
    mv .git/object.saved "$object_file"
done
mv .product-kit .product-kit-away
reject_source --head "$HEAD_SHA"
assert_contains "$OUTPUT" 'local source object repository absent' 'uninitialized source is not proof'
run bash "$SCRIPT" --json
assert_eq 0 "$STATUS" 'source-less copy integrity remains available'
assert_contains "$OUTPUT" '"source_verification":"not-requested"' 'copy integrity cannot be mistaken for source proof'
mv .product-kit-away .product-kit
git -C .product-kit config remote.origin.promisor true
run env GIT_TRACE="$PROJ/.git/proof-trace" bash "$SCRIPT" --head "$HEAD_SHA" --json
assert_not_contains "$(cat .git/proof-trace)" ' fetch ' 'proof performs no lazy or explicit fetch'
# Older Git rejects the partial-clone evidence lane even when all objects happen to exist.
if [ "$STATUS" -eq 0 ]; then
    assert_contains "$OUTPUT" '"source_verification":"verified"' 'local-only capable Git verifies'
else
    assert_eq 1 "$STATUS" 'unsupported local-only Git fails closed'
    assert_contains "$OUTPUT" 'cannot guarantee local-only object reads' 'partial-clone restriction is explicit'
fi
git -C .product-kit config --unset remote.origin.promisor

it 'legitimate managed aliases work in both evidence lanes'
mv AGENTS.md CLAUDE.md
ln -s CLAUDE.md AGENTS.md
check_source
assert_eq 0 "$STATUS" "in-repo alias: $OUTPUT"
git add AGENTS.md CLAUDE.md
git commit -qm 'synthetic managed alias' || exit 1
check_source --head HEAD
assert_eq 0 "$STATUS" "committed alias: $OUTPUT"

it 'a mutable option selection cannot conceal a subsystem still in use'
mkdir -p .prdkit/agents
printf '# Local definition\n' > .prdkit/agents/reviewer.md
reject_source
assert_contains "$OUTPUT" 'Agent tiers are in use' 'option usage remains effective'
rm .prdkit/agents/reviewer.md

it 'selected optional components and canonical command links are source verified'
run bash .product-kit/scripts/init.sh --upgrade --symlink --with agent-tiers
assert_eq 0 "$STATUS" "prepared optional install: $OUTPUT"
check_source
assert_eq 0 "$STATUS" "optional symlink installation: $OUTPUT"
git add -A; git commit -qm 'synthetic optional symlink install' || exit 1
check_source --head HEAD
assert_eq 0 "$STATUS" "committed command links: $OUTPUT"
link_head="$(git rev-parse HEAD)"
mv .claude/commands .claude/commands.saved
ln -s commands.saved .claude/commands
reject_source
assert_contains "$OUTPUT" 'Symlinked installation directory: .claude/commands' 'link parents cannot masquerade as an installer layout'
rm .claude/commands
mv .claude/commands.saved .claude/commands
rm .claude/commands/prdkit.md
ln -s $'../../.product-kit/commands/prdkit.md\n' .claude/commands/prdkit.md
git add .claude/commands/prdkit.md
tree="$(git write-tree)"
newline_head="$(printf 'synthetic newline link\n' | git commit-tree "$tree" -p "$link_head")"
reject_source --head "$newline_head"
assert_contains "$OUTPUT" 'Wrong command link target' 'raw committed link text retains trailing newline'
git read-tree "$link_head"
rm .claude/commands/prdkit.md
ln -s ../../.product-kit/commands/prdkit-status.md .claude/commands/prdkit.md
reject_source
assert_contains "$OUTPUT" 'Wrong command link target' 'same-source wrong command link rejected'
rm .claude/commands/prdkit.md
ln -s ../../.product-kit/commands/prdkit.md .claude/commands/prdkit.md
printf '\nModified linked command.\n' >> .product-kit/commands/prdkit.md
reject_source
assert_contains "$OUTPUT" 'Command link content differs from pinned source' 'resolving dirty link also rejected'

finish
