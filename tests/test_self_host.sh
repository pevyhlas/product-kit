#!/usr/bin/env bash
source "$(dirname "${BASH_SOURCE[0]}")/lib.sh"

TOOL="$PK_ROOT/scripts/maintainer/self-host.sh"
assert_file "$TOOL" 'self-development probe ships as maintainer tooling'

it 'trusted P verifies an ordinary consumer of exact H'
H="$(mktemp -d)" || exit 1
git clone -q --no-local "$PK_ROOT" "$H" || exit 1
git -C "$H" config user.name test || exit 1
git -C "$H" config user.email test@example.com || exit 1
H_SHA="$(git -C "$H" rev-parse HEAD)" || exit 1
C="$(mktemp -d)"; rmdir "$C" || exit 1
run bash "$TOOL" probe --implementation "$H" --head "$H_SHA" --consumer "$C" --host github --json
assert_eq 0 "$STATUS" "self-development probe succeeds: $OUTPUT"
run jq -e --arg h "$H_SHA" --arg c "$C" '
  .result == "pass" and .candidate_revision == $h and .consumer_root == $c and
  .adoption.result == "pass" and .adoption.source_revision == $h and
  .adoption.consumer_revision != "" and .adoption.scope == "installation"' <<< "$OUTPUT"
assert_eq 0 "$STATUS" 'probe binds P evidence to exact H and C'
assert_eq 160000 "$(git -C "$C" ls-tree HEAD .product-kit | awk '{print $1}')" 'consumer commits H as a gitlink'
assert_eq "$H_SHA" "$(git -C "$C" ls-tree HEAD .product-kit | awk '{print $3}')" 'gitlink is exact candidate H'
assert_file "$C/.prdkit/.manifest" 'ordinary install is complete'
assert_eq '' "$(git -C "$C" status --porcelain=v1 --untracked-files=all)" 'consumer remains clean after strict proof'
assert_eq '' "$(git -C "$H" ls-tree "$H_SHA" -- .prdkit)" 'candidate H stays source-only'

it 'candidate-installed checker cannot supply the trusted verdict'
H2="$(mktemp -d)" || exit 1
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
C2="$(mktemp -d)"; rmdir "$C2" || exit 1
run bash "$TOOL" probe --implementation "$H2" --head "$H2_SHA" --consumer "$C2" --json
assert_eq 0 "$STATUS" "candidate checker probe still uses P: $OUTPUT"
assert_eq '' "$([ -e "$H2/candidate-checker-ran" ] && echo executed)" 'candidate checker is never executed for the verdict'
C3="$(mktemp -d)"; rmdir "$C3" || exit 1
run bash "$TOOL" probe --implementation "$H2" --head "$H2_SHA" --consumer "$C3" --json
assert_eq 0 "$STATUS" 'a second clean probe is independent of candidate checker state'

it 'preflight refuses dirty, malformed and aliased candidate roots'
printf '\ndirty\n' >> "$H/README.md"
BAD_C="$(mktemp -d)"; rmdir "$BAD_C" || exit 1
run bash "$TOOL" probe --implementation "$H" --head "$H_SHA" --consumer "$BAD_C" --json
assert_eq 2 "$STATUS" 'dirty implementation is a usage refusal'
assert_contains "$OUTPUT" 'must be clean' 'dirty diagnosis names the cause'
BAD_SHA=not-a-sha
run bash "$TOOL" probe --implementation "$H" --head "$BAD_SHA" --consumer "$BAD_C" --json
assert_eq 2 "$STATUS" 'short or malformed SHA is refused'
NESTED="$H/tests"
run bash "$TOOL" probe --implementation "$NESTED" --head "$H_SHA" --consumer "$BAD_C" --json
assert_eq 2 "$STATUS" 'nested implementation path is refused'

it 'trusted checker accepts an explicit consumer root only at its physical root'
run bash "$PK_ROOT/scripts/check-adoption.sh" --repo "$C" --head "$(git -C "$C" rev-parse HEAD)" --json --require-source
assert_eq 0 "$STATUS" "explicit consumer root works: $OUTPUT"
run bash "$PK_ROOT/scripts/check-adoption.sh" --repo "$C/.prdkit" --head "$(git -C "$C" rev-parse HEAD)" --json --require-source
assert_eq 2 "$STATUS" 'nested consumer root is refused'

it 'ordinary init still refuses the Product-Kit source root'
run bash "$H/scripts/init.sh" --target "$H"
assert_eq 1 "$STATUS" 'normal installer keeps the source-root refusal'
assert_contains "$OUTPUT" 'target is the Product-Kit repo itself' 'refusal remains explicit'

finish
