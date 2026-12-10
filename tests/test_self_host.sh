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
assert_eq '' "$(git -C "$H" ls-tree "$H_SHA" -- .prdkit)" 'candidate H stays source-only'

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
    mkdir "$H2/.prdkit" && touch "$H2/.prdkit/committed-fixture" &&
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

it 'preflight refuses a failed Git status query'
printf 'invalid index\n' > "$H/.git/index" || exit 1
run bash "$TOOL" probe --implementation "$H" --head "$H_SHA" --consumer "$BAD_C"
assert_eq 2 "$STATUS" 'a Git query failure is a usage refusal'
assert_contains "$OUTPUT" 'Cannot read implementation checkout status' 'failed Git status is distinguished from a clean checkout'

finish
