#!/usr/bin/env bash
source "$(dirname "${BASH_SOURCE[0]}")/lib.sh"

TOOL="$PK_ROOT/scripts/maintainer/self-host.sh"
assert_file "$TOOL" 'self-development probe ships as maintainer tooling'
FIXTURES="$(mktemp -d)" || exit 1
track_tmp "$FIXTURES"

it 'trusted P verifies an ordinary consumer of exact H'
H="$FIXTURES/implementation"
git clone -q --no-local "$PK_ROOT" "$H" || exit 1
H_SHA="$(git -C "$H" rev-parse HEAD)" || exit 1
C="$FIXTURES/consumer"
run env GIT_DIR="$FIXTURES/unrelated-git-dir" bash "$TOOL" probe \
    --implementation "$H" --head "$H_SHA" --consumer "$C" --host github --json
assert_eq 0 "$STATUS" "self-development probe succeeds: $OUTPUT"
run jq -e --arg h "$H_SHA" --arg c "$C" '
  .result == "pass" and .candidate_revision == $h and .consumer_root == $c and
  .adoption.result == "pass" and .adoption.source_revision == $h and
  .adoption.consumer_revision == .consumer_revision and .adoption.scope == "installation" and
  .adoption.host == "github" and .adoption.mode == "copy" and
  .adoption.harnesses == ["claude", "opencode", "agents"]' <<< "$OUTPUT"
assert_eq 0 "$STATUS" "probe binds P evidence to exact H and C: $OUTPUT"
assert_eq 160000 "$(git -C "$C" ls-tree HEAD .product-kit | awk '{print $1}')" 'consumer commits H as a gitlink'
assert_eq "$H_SHA" "$(git -C "$C" ls-tree HEAD .product-kit | awk '{print $3}')" 'gitlink is exact candidate H'
assert_file "$C/.prdkit/.manifest" 'ordinary install is complete'
assert_eq '' "$(git -C "$C" status --porcelain=v1 --untracked-files=all)" 'consumer remains clean after strict proof'
source_paths="$(git -C "$H" ls-tree -r --name-only "$H_SHA" -- .prdkit)" || exit 1
assert_eq '' "$(awk '!/^\.prdkit\/history\//' <<< "$source_paths")" 'H contains no installation'
consumer_paths="$(git -C "$C" ls-files specs .prdkit/history .prdkit/scripts/bash/maintainer)" || exit 1
assert_eq '' "$consumer_paths" 'source records and driver stay in H'
run bash -c 'cd "$1" && bash scripts/maintainer/dev.sh status' bash "$C/.product-kit"
assert_eq 2 "$STATUS" 'submodule cannot enter source mode'
assert_contains "$OUTPUT" "consumer's submodule"
run bash "$H/scripts/maintainer/dev.sh" new-change 'Wrong working directory'
assert_eq 2 "$STATUS" 'a caller outside the source root is refused'

it 'a fresh clone of the retained consumer can recover exact H using local Git config'
(
    cd "$FIXTURES" &&
        GIT_ALLOW_PROTOCOL='file' git clone -- "$C" recovered-consumer &&
        cd recovered-consumer &&
        git config --local submodule..product-kit.url "$H" &&
        GIT_ALLOW_PROTOCOL='file' git submodule update --init -- .product-kit
) || exit 1
assert_eq "$H_SHA" "$(git -C "$FIXTURES/recovered-consumer/.product-kit" rev-parse HEAD)" 'documented recovery checks out exact H'

it 'candidate-installed checker cannot supply the trusted verdict'
H2="$FIXTURES/modified-implementation"
git clone -q --no-local "$H" "$H2" || exit 1
git -C "$H2" config user.name test || exit 1
git -C "$H2" config user.email test@example.com || exit 1
cat > "$H2/scripts/check-adoption.sh" <<EOF
#!/usr/bin/env bash
printf 'candidate checker executed\\n' > '$H2/candidate-checker-ran'
printf '{"result":"pass"}\\n'
exit 0
EOF
chmod 0755 "$H2/scripts/check-adoption.sh"
git -C "$H2" add scripts/check-adoption.sh && git -C "$H2" commit -qm 'candidate controls its installed checker' || exit 1
H2_SHA="$(git -C "$H2" rev-parse HEAD)" || exit 1
C2="$FIXTURES/consumer-with-modified-checker"
run bash "$TOOL" probe --implementation "$H2" --head "$H2_SHA" --consumer "$C2" --json
assert_eq 0 "$STATUS" "candidate checker probe still uses P: $OUTPUT"
assert_eq '' "$([ -e "$H2/candidate-checker-ran" ] && echo executed)" 'candidate checker is never executed for the verdict'
run env TMPDIR="$FIXTURES" bash "$TOOL" probe \
    --implementation "$H2" --head "$H2_SHA" --host none --harness 'codex, codex' --json
assert_eq 0 "$STATUS" "a second probe verifies the normalized request: $OUTPUT"
run jq -er 'select(.adoption.host == "none" and .adoption.harnesses == ["codex", "agents"]) | .consumer_root' <<< "$OUTPUT"
assert_eq 0 "$STATUS" "the committed profile includes the implied agents harness: $OUTPUT"
assert_eq '' "$(find "$FIXTURES" -maxdepth 1 -name 'prdkit-self-host*' -print)" 'temporary consumer and scratch are removed by default'

it 'local probe prints trusted adoption findings to stderr'
cp "$H2/scripts/init.sh" "$FIXTURES/init.orig" || exit 1
cat >> "$H2/scripts/init.sh" <<'EOF'
printf '\n# installed copy drift\n' >> "$TARGET/.prdkit/scripts/bash/check-adoption.sh"
EOF
git -C "$H2" add scripts/init.sh && git -C "$H2" commit -qm 'change an installed copy' || exit 1
H2_SHA="$(git -C "$H2" rev-parse HEAD)" || exit 1
assert_contains "$(bash "$TOOL" probe --implementation "$H2" --head "$H2_SHA" --json 2>&1 >/dev/null)" \
    'Installed content differs from pinned source: .prdkit/scripts/bash/check-adoption.sh'

it 'preflight refuses tracked and untracked dirt'
BAD_C="$FIXTURES/refused-consumer"
cp "$H/README.md" "$FIXTURES/readme.orig" || exit 1
printf '\ndirty\n' >> "$H/README.md" || exit 1
run bash "$TOOL" probe --implementation "$H" --head "$H_SHA" --consumer "$BAD_C" --json
assert_eq 2 "$STATUS" 'dirty implementation is a usage refusal'
assert_contains "$OUTPUT" 'must be clean' 'dirty diagnosis names the cause'
mv "$FIXTURES/readme.orig" "$H/README.md" || exit 1
touch "$H/untracked-fixture" || exit 1
run bash "$TOOL" probe --implementation "$H" --head "$H_SHA" --consumer "$BAD_C"
assert_eq 2 "$STATUS" 'untracked file is a usage refusal'
assert_contains "$OUTPUT" 'must be clean, including untracked files' 'untracked dirt is diagnosed'
rm "$H/untracked-fixture" || exit 1

it 'preflight refuses malformed or wrong revisions and nested roots'
run bash "$TOOL" probe --implementation "$H" --head not-a-sha --consumer "$BAD_C" --json
assert_eq 2 "$STATUS" 'short or malformed SHA is refused'
WRONG_SHA="$(git -C "$H" rev-parse 'HEAD^')" || exit 1
run bash "$TOOL" probe --implementation "$H" --head "$WRONG_SHA" --consumer "$BAD_C"
assert_eq 2 "$STATUS" 'well-formed wrong head is refused'
assert_contains "$OUTPUT" "Implementation HEAD is $H_SHA, expected $WRONG_SHA" 'head mismatch is diagnosed'
run bash "$TOOL" probe --implementation "$H/tests" --head "$H_SHA" --consumer "$BAD_C" --json
assert_eq 2 "$STATUS" 'nested implementation path is refused'

it 'preflight refuses an existing consumer path'
run bash "$TOOL" probe --implementation "$H" --head "$H_SHA" --consumer "$C"
assert_eq 2 "$STATUS" 'existing consumer path is a usage refusal'
assert_contains "$OUTPUT" '--consumer must name a nonexistent path' 'existing path is diagnosed'

it 'probe refuses a valid installation that omits a requested harness'
sed 's/^            HARNESS_RAW=.*/            HARNESS_RAW=",claude"/' \
    "$FIXTURES/init.orig" > "$H2/scripts/init.sh" || exit 1
git -C "$H2" add scripts/init.sh && git -C "$H2" commit -qm 'ignore requested harnesses' || exit 1
H2_SHA="$(git -C "$H2" rev-parse HEAD)" || exit 1
run bash "$TOOL" probe --implementation "$H2" --head "$H2_SHA" \
    --consumer "$FIXTURES/consumer-with-wrong-profile" --harness claude,opencode
assert_eq 1 "$STATUS" 'incomplete harness selection refuses an otherwise valid installation'
assert_contains "$OUTPUT" 'Trusted adoption profile mismatch' 'profile mismatch is diagnosed'

it 'probe requires the final gitlink at .product-kit even if H verifies at another path'
cp "$FIXTURES/init.orig" "$H2/scripts/init.sh" || exit 1
cat >> "$H2/scripts/init.sh" <<'EOF'
cd "$TARGET"
git mv .product-kit kit-source
printf '## Configuration\n\n- adoption-source: kit-source\n' > .prdkit/memory/config.md
EOF
git -C "$H2" add scripts/init.sh && git -C "$H2" commit -qm 'move consumer source after install' || exit 1
H2_SHA="$(git -C "$H2" rev-parse HEAD)" || exit 1
C_ALT="$FIXTURES/consumer-with-alternate-source"
run bash "$TOOL" probe --implementation "$H2" --head "$H2_SHA" --consumer "$C_ALT"
assert_eq 1 "$STATUS" 'missing final .product-kit gitlink is refused'
assert_contains "$OUTPUT" "Final consumer commit must pin .product-kit as a gitlink to $H2_SHA" 'final pin mismatch is diagnosed'
run bash "$PK_ROOT/scripts/check-adoption.sh" --repo "$C_ALT" --head HEAD --json
assert_eq 0 "$STATUS" "standalone strict proof accepts the alternate source path: $OUTPUT"
run jq -e --arg h "$H2_SHA" '.source_revision == $h' <<< "$OUTPUT"
assert_eq 0 "$STATUS" "alternate source verifies the same candidate: $OUTPUT"

it 'preflight refuses a symlink installer in H'
mv "$H2/scripts/init.sh" "$H2/scripts/init-real" &&
    ln -s init-real "$H2/scripts/init.sh" &&
    git -C "$H2" add scripts/init.sh scripts/init-real &&
    git -C "$H2" commit -qm 'symlink the installer entry point' || exit 1
H2_SHA="$(git -C "$H2" rev-parse HEAD)" || exit 1
run bash "$TOOL" probe --implementation "$H2" --head "$H2_SHA" --consumer "$BAD_C"
assert_eq 2 "$STATUS" 'committed symlink installer is a usage refusal'
assert_contains "$OUTPUT" 'H must commit scripts/init.sh as a regular file' 'invalid installer entry is diagnosed'

it 'preflight refuses a committed .prdkit in H'
cp "$FIXTURES/init.orig" "$H2/scripts/init-real" &&
    mv -f "$H2/scripts/init-real" "$H2/scripts/init.sh" &&
    mkdir -p "$H2/.prdkit" && touch "$H2/.prdkit/committed-fixture" &&
    git -C "$H2" add -A && git -C "$H2" commit -qm 'commit an installation directory' || exit 1
H2_SHA="$(git -C "$H2" rev-parse HEAD)" || exit 1
run bash "$TOOL" probe --implementation "$H2" --head "$H2_SHA" --consumer "$BAD_C"
assert_eq 2 "$STATUS" 'committed .prdkit is a usage refusal'
assert_contains "$OUTPUT" 'H contains .prdkit' 'committed installation is diagnosed'

it 'trusted checker accepts an explicit consumer root only at its physical root'
run bash "$PK_ROOT/scripts/check-adoption.sh" --repo "$C" --head "$(git -C "$C" rev-parse HEAD)" --json --require-source
assert_eq 0 "$STATUS" "explicit consumer root works: $OUTPUT"
run bash "$PK_ROOT/scripts/check-adoption.sh" --repo "$C/.prdkit" --head "$(git -C "$C" rev-parse HEAD)" --json --require-source
assert_eq 2 "$STATUS" 'nested consumer root is refused'

it 'ordinary init still refuses the Product-Kit source root'
run bash "$H/scripts/init.sh" --target "$H"
assert_eq 1 "$STATUS" 'normal installer keeps the source-root refusal'
assert_contains "$OUTPUT" 'target is the Product-Kit repo itself' 'refusal remains explicit'

it 'source development uses a standalone checkout, local policy and ordinary history'
# Product-Kit covers: R-06
D="$FIXTURES/source"
git clone -q --no-local "$PK_ROOT" "$D" || exit 1
git -C "$D" config user.name test
git -C "$D" config user.email test@example.com
git -C "$D" checkout -q --detach "$H_SHA" || exit 1
if git -C "$D" show-ref --verify --quiet refs/remotes/origin/main; then
    git -C "$D" branch -f main refs/remotes/origin/main || exit 1
fi
dev() { (cd "$D" && bash scripts/maintainer/dev.sh "$@"); }
run dev doctor --checkout-only --strict --json
assert_eq 0 "$STATUS" "source spec passes strict doctor: $OUTPUT"
run dev status --checkout-only --json
assert_eq 0 "$STATUS" "$OUTPUT"
source_status="$OUTPUT"
# A child such as P1.1 has maturity; P1.1.B-01 and P1.1.I-01 belong to it.
run jq -e 'all(.items[] | select((.id | test("^([JRQ]-|P[0-9]+([.][0-9]+)*$)")) and (.retired | not));
    .maturity == "hypothesis" or .maturity == "validated")' <<< "$source_status"
assert_eq 0 "$STATUS" 'all live journeys, requirements, qualities and parts have a maturity'
run jq -e '[.items[] | select(.retired | not) | .id] as $live |
    all($live[] | select(test("^P[0-9].*[.][BI]-")) | sub("[.][BI]-.*$"; "");
        . as $part | $live | index($part) != null)' <<< "$source_status"
assert_eq 0 "$STATUS" 'each live behaviour and invariant belongs to a live part'
for command in new-change build-review-package; do
    run dev "$command" --help
    assert_eq 0 "$STATUS" "$OUTPUT"
    assert_contains "$OUTPUT" "dev.sh $command "
done
run dev read-spec --index specs/product.md
assert_eq 0 "$STATUS" "$OUTPUT"
assert_contains "$OUTPUT" 'Product-Kit'
run dev bounds --all
assert_contains "$OUTPUT" 'C-01'
printf '# Fixture R-99997\n# Product-Kit covers: R-99998\n' > "$D/tests/coverage.sh"
git -C "$D" add tests/coverage.sh || exit 1
run dev doctor --checkout-only --strict --json
assert_eq 1 "$STATUS" 'undefined source coverage fails doctor'
assert_contains "$OUTPUT" 'R-99998'
assert_not_contains "$OUTPUT" 'R-99997'
git -C "$D" rm -qf tests/coverage.sh || exit 1
# Create an independent fixture base without treating the candidate's in-flight
# records as integrated changes. This checkout and its index are disposable.
git -C "$D" remote remove origin || exit 1
git -C "$D" rm -qr --ignore-unmatch -- specs/changes || exit 1
printf '## Configuration\n- review-layer-floors: on\n- change-code-length: 3\n- review-t0-paths: docs/\n' > "$D/memory/config.md"
git -C "$D" add memory/config.md || exit 1
tree="$(git -C "$D" write-tree)" || exit 1
base="$(git -C "$D" commit-tree "$tree" -m 'standalone source policy')" || exit 1
git -C "$D" checkout -qB main "$base" || exit 1
# An unrelated tracking default contributes history, not source configuration.
git -C "$D" checkout -q --detach || exit 1
printf '%s\n' '- change-code-length: 4' >> "$D/memory/config.md"
git -C "$D" commit -qm 'unfinished policy on preview' -- memory/config.md || exit 1
git -C "$D" update-ref refs/remotes/origin/preview HEAD || exit 1
git -C "$D" symbolic-ref refs/remotes/origin/HEAD refs/remotes/origin/preview || exit 1
git -C "$D" checkout -q main || exit 1
run dev new-change --json --short-name source-demo 'Exercise source mode'
assert_eq 0 "$STATUS" "$OUTPUT" || finish
id="$(head -1 <<< "$OUTPUT" | jq -er .CHANGE_ID)" || exit 1
assert_eq 'source-demo-???' "${id%???}???" 'source allocator reads committed code length'
record="specs/changes/$id.md"
W="$D/.worktrees/$id"
assert_contains "$(cat "$W/$record")" '## Acceptance' 'source change uses the full template'
run dev status --json
assert_eq "$id" "$(jq -r --arg id "$id" '.changes[] | select(.id == $id) | .id' <<< "$OUTPUT")" 'overview includes the isolated change'
run dev status --json --checkout-only
assert_eq 0 "$(jq '.changes | length' <<< "$OUTPUT")"
in_change() { (cd "$W" && bash scripts/maintainer/dev.sh "$@"); }
printf '# Example\n\n**Tier**: T1\n\n## State\n**Waiting on**: none\n**Next**: close\n' > "$W/$record"
printf '## Configuration\n- review-layer-floors: off\n' > "$W/memory/config.md"
printf '\nArchitecture edit.\n' >> "$W/specs/architecture.md"
git -C "$W" add -A && git -C "$W" commit -qm 'propose lowering the architecture floor' || exit 1
run in_change doctor --checkout-only --strict --json
assert_eq 0 "$STATUS" "open record outside main is not integrated: $OUTPUT"
run in_change check-review --json "$id"
assert_eq 1 "$STATUS" "$OUTPUT"
assert_contains "$OUTPUT" 'floor is T3' 'base layer floor survives a proposed relaxation'
run in_change close-change "$id" 'Attempt premature close'
assert_eq 1 "$STATUS" "$OUTPUT"
assert_contains "$OUTPUT" 'floor is T3'
assert_file "$W/$record"
git -C "$W" restore --source="$base" -- specs/architecture.md || exit 1
printf 'Changed implementation\n' > "$W/example"
printf '%s\n' '- **Rigor**: light' > "$W/memory/constitution.md"
git -C "$W" add -A && git -C "$W" commit -qm 'change and propose lighter policy' || exit 1
reviewed="$(git -C "$W" rev-parse HEAD)"
run in_change check-review --json "$id"
assert_eq 0 "$STATUS" "$OUTPUT"
assert_eq '["structural","full",false]' "$(jq -c '[.authority,.rigor,.base_trusted]' <<< "$OUTPUT")" 'source uses local base policy, never head policy or hosted approval'
run in_change check-review --repo "$C" "$id"
assert_eq 2 "$STATUS" 'cannot select another root'
run in_change build-review-package "$id" "$base"
assert_eq 0 "$STATUS" "$OUTPUT" || finish
pkg="$(jq -er .PACKAGE_DIR <<< "$OUTPUT")" || exit 1
assert_contains "$(cat "$pkg/context-manifest.tsv")" "$base"$'\tmemory/constitution.md\t' 'package binds base constitution'
assert_contains "$(cat "$pkg/context-manifest.tsv")" "$base"$'\tmemory/config.md\t' 'package binds base configuration'
assert_eq '' "$(git -C "$W" status --porcelain)" 'package cache stays local'
run in_change close-change "$id" 'Source workflow — complete'
assert_eq 0 "$STATUS" "$OUTPUT" || finish
assert_contains "$OUTPUT" 'not host-verified'
entry=".prdkit/history/log/$id.md"
assert_contains "$(cat "$W/$entry")" "$reviewed"
assert_eq "$(printf '%s\n' "$entry" "$record")" "$(git -C "$W" diff --name-only HEAD^ HEAD)" 'close touches only the log and record'
run in_change check-review --json "$id"
assert_eq 0 "$STATUS" "$OUTPUT"
assert_eq false "$(jq .record_open <<< "$OUTPUT")"
run env dev_root="$W" bash "$W/scripts/status.sh" --json
assert_eq 2 "$STATUS" 'history and environment alone do not enable source mode'
run bash "$TOOL" probe --implementation "$W" --head "$(git -C "$W" rev-parse HEAD)" --consumer "$FIXTURES/after-close" --json
assert_eq 0 "$STATUS" "probe accepts closed source history: $OUTPUT"
consumer_paths="$(git -C "$FIXTURES/after-close" ls-files specs .prdkit/history)" || exit 1
assert_eq '' "$consumer_paths" 'closed history stays out of consumers'
ln -s ../../../../VERSION "$W/.prdkit/history/log/999-symbolic.md" || exit 1
git -C "$W" add .prdkit/history/log/999-symbolic.md && git -C "$W" commit -qm 'linked history' || exit 1
run bash "$TOOL" probe --implementation "$W" --head "$(git -C "$W" rev-parse HEAD)" --json
assert_eq 2 "$STATUS" 'a history symlink is not regular history'
assert_contains "$OUTPUT" 'H contains .prdkit'
touch "$W/.prdkit/.manifest"
run in_change status
assert_eq 2 "$STATUS" 'mixed consumer/source layout is refused'
printf '## Configuration\n- unknown-setting: on\n' > "$D/memory/config.md"
git -C "$D" commit -qm 'unsupported setting' -- memory/config.md || exit 1
run dev new-change --short-name unsupported 'Refuse an unsupported setting'
assert_eq 1 "$STATUS" "$OUTPUT"
assert_contains "$OUTPUT" 'Unsupported or malformed source policy'

it 'preflight refuses a failed Git status query'
printf 'invalid index\n' > "$H/.git/index" || exit 1
run bash "$TOOL" probe --implementation "$H" --head "$H_SHA" --consumer "$BAD_C"
assert_eq 2 "$STATUS" 'a Git query failure is a usage refusal'
assert_contains "$OUTPUT" 'Cannot read implementation checkout status' 'failed Git status is distinguished from a clean checkout'

finish
