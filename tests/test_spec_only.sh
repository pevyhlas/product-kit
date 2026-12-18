#!/usr/bin/env bash
# Product-Kit covers: P4.B-06, R-05, R-13
set -euo pipefail
source "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
export GIT_ALLOW_PROTOCOL=file
use_gh_stub
fixture="$(make_project)"; track_tmp "$fixture"
kit="$fixture/.product-kit"
git -C "$kit" init -q
git -C "$kit" add -A
git -C "$kit" -c user.name=test -c user.email=t@example.com commit -qm source
start="$kit/scripts/start/spec-only.sh"
mkdir project
cd project
git init -q -b main
git config user.name test
git config user.email t@example.com
git commit --allow-empty -qm initial

it 'only the project spec is seeded and an unfilled draft fails'
run bash "$start" init
assert_eq 0 "$STATUS" "$OUTPUT"
assert_eq '?? specs/SPEC.md' "$(git status --porcelain --untracked-files=all)"
cmp "$kit/templates/spec-template.md" specs/SPEC.md
run bash "$start" check
assert_eq 1 "$STATUS" "$OUTPUT"
assert_contains "$OUTPUT" 'Check template: specs/SPEC.md'

it 'one decision survives repeated entry and read-only checks'
cat > specs/SPEC.md <<'EOF'
# Appointments

- **J-01 Reschedule** (hypothesis): Compare times while booked.
- **R-01 Keep the booking** (hypothesis): On conflict keep the original (J-01).

## D-01 Confirm before releasing

The scheduler keeps the original until confirmation. Cancelling first risks R-01.
EOF
git add specs/SPEC.md
git commit -qm 'keep the original booking'
spec="$(git rev-parse HEAD:specs/SPEC.md)"
run bash "$start" init
assert_eq 1 "$STATUS"
run bash "$start" check
assert_eq 0 "$STATUS" "$OUTPUT"
assert_eq '' "$(git status --porcelain)"
assert_eq "$spec" "$(git hash-object specs/SPEC.md)"
for issue in 'R-09' '- **J-01 Again** (hypothesis)' $'## Lifecycle\n**Now**: MVP\n**Next**: Demo'; do
    printf '\n%s\n' "$issue" >> specs/SPEC.md
    run bash "$start" check
    assert_eq 1 "$STATUS" "$issue: $OUTPUT"
    git restore specs/SPEC.md
done
awk 'BEGIN { for (i=0;i<300;i++) print "More" }' >> specs/SPEC.md
run bash "$start" check
assert_eq 1 "$STATUS"
assert_contains "$OUTPUT" '300 reading lines'
git restore specs/SPEC.md
printf '# Appointments\n' > specs/SPEC.md
run bash "$start" check
assert_eq 1 "$STATUS"
assert_contains "$OUTPUT" 'Define a current journey'
git restore specs/SPEC.md

it 'without the kit a checkout retains the decision and its history'
git clone -q . ../without-kit
assert_eq "$spec" "$(git -C ../without-kit rev-parse HEAD:specs/SPEC.md)"
assert_contains "$(cat ../without-kit/specs/SPEC.md)" 'Cancelling first risks R-01.'
assert_eq 'specs/SPEC.md' "$(git -C ../without-kit ls-files)"

it 'a first install adds tracking with the original spec and ordinary pin proof'
git submodule add -q "$kit" .product-kit
bash .product-kit/scripts/init.sh --host none --copy > /dev/null
fill_seeded_policy "$PWD"
git add -A
git commit -qm 'add local tracking'
run bash "$kit/scripts/check-adoption.sh" --repo "$PWD" --head HEAD --json
assert_eq 0 "$STATUS" "$OUTPUT"
assert_contains "$OUTPUT" '"source_verification":"verified"'
assert_contains "$OUTPUT" "\"source_revision\":\"$(git -C "$kit" rev-parse HEAD)\""
assert_eq "$spec" "$(git rev-parse HEAD:specs/SPEC.md)"
run bash "$start" check
assert_eq 1 "$STATUS" 'installed projects use doctor'
run bash .prdkit/scripts/bash/new-change.sh --short-name confirm 'Confirm a new appointment'
assert_eq 0 "$STATUS" "$OUTPUT"
assert_file .worktrees/001-confirm/specs/changes/001-confirm.md
assert_eq "$spec" "$(git hash-object .worktrees/001-confirm/specs/SPEC.md)"
printf '# drift\n' >> .prdkit/scripts/bash/status.sh
run bash "$kit/scripts/check-adoption.sh" --repo "$PWD" --require-source --json
assert_eq 1 "$STATUS" "$OUTPUT"
assert_contains "$OUTPUT" 'Installed content differs from pinned source'
assert_eq '' "$(cat "$GH_STUB_DIR/requests")"

it 'existing work and links cannot become fresh scaffolds'
cd ../without-kit
git config user.name test
git config user.email t@example.com
mkdir specs/changes
echo 'Open obligation' > specs/changes/001-existing.md
run bash "$start" check
assert_eq 1 "$STATUS"
git add specs/changes
git commit -qm work
git rm -rq specs
run bash "$start" init
assert_eq 1 "$STATUS" 'removed work remains visible in HEAD'
assert_eq 'Open obligation' "$(git show HEAD:specs/changes/001-existing.md)"
git commit -qm 'fixture without spec'
mkdir .prdkit
printf 'host: github\n' > .prdkit/.manifest
run bash "$start" init
assert_eq 1 "$STATUS" 'an existing installation cannot switch to spec only'
assert_eq 'host: github' "$(cat .prdkit/.manifest)"
rm .prdkit/.manifest
rmdir .prdkit
mkdir ../empty
ln -s ../empty specs
run bash "$start" init
assert_eq 1 "$STATUS"
assert_eq '' "$(ls -A ../empty)"
finish
