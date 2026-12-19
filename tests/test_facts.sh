#!/usr/bin/env bash
# Installed black-box collection, attachment and advisory verification.
source "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
PROJ="$(make_inited_project)" || exit 1
track_tmp "$PROJ"
cd "$PROJ" || exit 1
use_gh_stub
export PRDKIT_TODAY=2026-01-02
BIN=.prdkit/scripts/bash
ID=001-facts
CACHE=".prdkit/cache/evidence/$ID/facts"
INDEX="$CACHE/index.json"
SUMMARY="$CACHE/summary.md"
MAP=.prdkit/memory/review-checks.json
mkdir -p specs/changes specs/product src/nested
printf '# Example product\n' > specs/product.md
printf '# Example architecture\n' > specs/architecture.md
printf 'old\n' > src/deleted.txt
snapshot_upgrade_fixture "$PROJ" || exit 1
BASE="$(git rev-parse HEAD)"
git checkout -qb "$ID" || exit 1
cat > "specs/changes/$ID.md" <<'EOF'
# Change: example facts

**Opened**: 2026-01-02 · **Tier**: T1

## State

**Step**: review
**Waiting on**: none
**Next**: review
EOF
printf '# Constraints\n\n- **C-01 Example limit**: Scope: all.\n' > specs/product/constraints.md
printf 'up\n' > src/top.txt
printf 'down\n' > src/nested/deep.txt
cp src/top.txt src/duplicate.txt
git rm -q src/deleted.txt
git add -A && git commit -qm 'create change' || exit 1
HEAD_SHA="$(git rev-parse HEAD)"

it 'installed help names both evidence files and verification'
run bash "$BIN/facts.sh" --help
assert_eq 0 "$STATUS"
assert_contains "$OUTPUT" '--verify'
assert_contains "$OUTPUT" "build-review-package.sh \"\$id\" \"\$base\" \"\$head\" --facts"
assert_contains "$OUTPUT" 'evidence/facts/{summary.md,index.json}'
run bash "$BIN/build-review-package.sh" --help
assert_eq 0 "$STATUS"
assert_contains "$OUTPUT" 'evidence/facts/{summary.md,index.json}'

it 'verify reports an absent pack as drift without creating it'
run bash "$BIN/facts.sh" --verify "$ID"
assert_eq 1 "$STATUS" "$OUTPUT"
assert_contains "$OUTPUT" 'facts drift'
assert_eq absent "$([ ! -e "$CACHE" ] && echo absent)"

it 'one deterministic pack answers the collector questions and limits their scope'
run bash "$BIN/facts.sh" "$ID"
assert_eq 0 "$STATUS" "$OUTPUT"
assert_file "$SUMMARY"
assert_file "$INDEX"
assert_contains "$(cat "$SUMMARY")" "Authoritative evidence for base \`$BASE\` and head \`$HEAD_SHA\` only"
assert_contains "$(cat "$SUMMARY")" 'do not rerun the collectors or reread the spec'
assert_contains "$(cat "$SUMMARY")" 'Does not answer design fit, correctness, or spec fit'
assert_contains "$(cat "$SUMMARY")" 'not a gate decision'
assert_contains "$(cat "$SUMMARY")" '[index.json](index.json)'
assert_eq true "$(jq --arg base "$BASE" --arg head "$HEAD_SHA" '
    .key == {base:$base, head:$head, version:5}
    and (.facts.doctor.details.advisories | type == "array")
    and .facts.doctor.command[-1] == "--json"
    and .facts.adoption.details.source_verification == "not-requested"
    and .facts.bounds.exit_status == 0 and (.facts.bounds.details | contains("C-01 Example limit"))
    and .facts.bounds.state == "collected" and .facts.bounds.scope_revision == $head
    and .facts.bounds.helper_pin.matches
    and .facts.bounds.helper_pin.sha256 == .inputs.installed_bounds_tools_sha256
    and (.inputs.installed_bounds_tools_sha256["review-bounds-lib.sh"] | length == 64)
    and .facts.diff_check.exit_status == 0 and .facts.diff_check.result == "clean"
    and .inputs.config == {kind:"absent"} and .facts.path_checks.rules == null
    and .facts.path_checks.paths["src/deleted.txt"] == []
    and .facts.ci.result == "not collected: no --pr supplied" and .facts.ci.exit_status == null
    and ([.facts[] | select(has("command"))] | length == 6 and all(.audience == "maintainer-rerun-only"))
' "$INDEX")"
assert_eq '' "$(cat "$GH_STUB_DIR/requests")" 'no host call without --pr'

saved="$(mktemp -d)"; track_tmp "$saved"
cp "$INDEX" "$SUMMARY" "$saved/"
run bash "$BIN/facts.sh" "$ID" --base "$BASE" --head "$HEAD_SHA"
assert_eq 0 "$STATUS" "$OUTPUT"
if cmp -s "$INDEX" "$saved/index.json" && cmp -s "$SUMMARY" "$saved/summary.md"; then
    _ok 'byte-identical recompute'
else
    _no 'byte-identical recompute'
fi
run bash "$BIN/facts.sh" --verify "$ID"
assert_eq 0 "$STATUS" "$OUTPUT"

it 'the installed change-ID reader is part of the collector fingerprint'
mv "$BIN/record_signals.py" "$saved/record_signals.py" || exit 1
cat "$saved/record_signals.py" > "$BIN/record_signals.py" || exit 1
printf '\n# changed reader\n' >> "$BIN/record_signals.py"
run bash "$BIN/facts.sh" --verify "$ID"
mv "$saved/record_signals.py" "$BIN/record_signals.py" || exit 1
assert_eq 1 "$STATUS" "$OUTPUT"
assert_contains "$OUTPUT" 'inputs changed'

it 'The snapshot budget counts expanded bytes per HEAD path and allows an exact fit'
head_bytes="$(git ls-tree -r --object-only HEAD |
    git cat-file --batch-check='%(objectsize)' |
    awk '{ bytes += $1 } END { print bytes }')"
assert_eq "$(git rev-parse HEAD:src/top.txt)" "$(git rev-parse HEAD:src/duplicate.txt)" \
    'two paths share one blob'
run env PRDKIT_FACTS_SNAPSHOT_MAX_BYTES="$head_bytes" bash "$BIN/facts.sh" "$ID"
assert_eq 0 "$STATUS" "$OUTPUT"
for file in "$INDEX" "$SUMMARY"; do
    run cmp "$file" "$saved/${file##*/}"
    assert_eq 0 "$STATUS" "exact-fit facts are byte-identical: $file"
done

it 'An over-budget HEAD refuses before creating snapshot scratch or writing facts'
mkdir "$saved/budget-tmp" "$saved/budget-bin"
{
    printf '#!/usr/bin/env bash\nreal=%q\ntrace=%q\n' "$(command -v git)" "$saved/snapshot-attempt"
    cat <<'EOF'
case "$PWD" in
    */prdkit-facts-*/head) printf '%s\n' "$1" >> "$trace" ;;
esac
exec "$real" "$@"
EOF
} > "$saved/budget-bin/git"
chmod +x "$saved/budget-bin/git"
over_budget=$((head_bytes - 1))
run env TMPDIR="$saved/budget-tmp" PATH="$saved/budget-bin:$PATH" \
    PRDKIT_FACTS_SNAPSHOT_MAX_BYTES="$over_budget" bash "$BIN/facts.sh" 002-over-budget --pr 7
assert_eq 2 "$STATUS" "$OUTPUT"
assert_contains "$OUTPUT" 'not collected: snapshot over budget'
assert_eq absent "$([ ! -e "$saved/snapshot-attempt" ] && echo absent)" 'no snapshot Git commands ran'
assert_eq '' "$(ls -A "$saved/budget-tmp")" 'no snapshot scratch remains'
assert_eq absent "$([ ! -e .prdkit/cache/evidence/002-over-budget ] && echo absent)" 'no facts cache created'
assert_eq '' "$(cat "$GH_STUB_DIR/requests")" 'no host read on refusal'
run env PRDKIT_FACTS_SNAPSHOT_MAX_BYTES="$over_budget" bash "$BIN/facts.sh" "$ID" --verify
assert_eq 2 "$STATUS" "$OUTPUT"
assert_contains "$OUTPUT" 'not collected: snapshot over budget'
for file in "$INDEX" "$SUMMARY"; do
    run cmp "$file" "$saved/${file##*/}"
    assert_eq 0 "$STATUS" "budget refusal preserves existing facts: $file"
done

it 'An invalid snapshot budget refuses'
for invalid in '' 0 -1 +1 ' 1' 1.5 16MiB 1000000000000000000; do
    run env PRDKIT_FACTS_SNAPSHOT_MAX_BYTES="$invalid" bash "$BIN/facts.sh" 003-invalid-budget
    assert_eq 2 "$STATUS" "invalid budget '$invalid': $OUTPUT"
    assert_contains "$OUTPUT" 'PRDKIT_FACTS_SNAPSHOT_MAX_BYTES expects a positive byte count'
done
assert_eq absent "$([ ! -e .prdkit/cache/evidence/003-invalid-budget ] && echo absent)"

it 'a one-byte helper edit cannot collect or verify pinned bounds'
printf '\n' >> "$BIN/review-bounds-lib.sh"
run bash "$BIN/facts.sh" --verify "$ID"
assert_eq 1 "$STATUS"
assert_contains "$OUTPUT" 'helper differs from pin'
run bash "$BIN/facts.sh" "$ID"
assert_eq 0 "$STATUS" "$OUTPUT"
assert_eq true "$(jq '.facts.bounds | .state == "unavailable" and .exit_status == null
    and (.result | contains("helper differs from pin"))' "$INDEX")"
git restore -- "$BIN/review-bounds-lib.sh" || exit 1
cp "$saved/index.json" "$saved/summary.md" "$CACHE/" || exit 1

it 'an otherwise identical checkout at another path verifies the restored pack'
relocated="$(mktemp -d)"; track_tmp "$relocated"
cp -R "$PROJ/." "$relocated/" || exit 1
run bash "$relocated/$BIN/facts.sh" --verify "$ID"
assert_eq 0 "$STATUS" "$OUTPUT"

it 'the round attaches the bound facts pair at shallow, relative paths'
run bash "$BIN/build-review-package.sh" "$ID" "$BASE" "$HEAD_SHA" --facts
assert_eq 0 "$STATUS" "$OUTPUT"
pkg="$(jq -r '.PACKAGE_DIR' <<< "$OUTPUT")"; paired="$pkg/evidence/facts"
it 'the coordinator can check the collected and packaged pair without collecting again'
# Product-Kit covers: R-04
pair() { run env PRDKIT_FACTS_SNAPSHOT_MAX_BYTES=1 bash "$BIN/facts.sh" "$ID" --base "$BASE" --head "$HEAD_SHA" --check-pair "$@"; }
pair "$CACHE"
assert_eq 0 "$STATUS" "$OUTPUT"
stamp="$OUTPUT"
assert_eq "$(python3 -IB -c 'import hashlib,sys; print(hashlib.sha256(sys.stdin.buffer.read()).hexdigest())' < "$INDEX")" \
    "$stamp" "the stamp is the SHA-256 of the entire original index"
assert_contains "$(cat "$SUMMARY")" "$stamp"
pair "$paired" --expect-index "$stamp"
assert_eq 0 "$STATUS" "$OUTPUT"
assert_eq "$stamp" "$OUTPUT" "same observations on both sides of attachment"
# Product-Kit covers: P3.B-02
it 'compact locators come only from the checked pair, without collection or host reads'
pair "$paired" --expect-index "$stamp" --locators
assert_eq 0 "$STATUS" "$OUTPUT"
assert_eq true "$(jq --arg id "$ID" --arg base "$BASE" --arg head "$HEAD_SHA" --arg stamp "$stamp" '
    .change_id == $id and .base == $base and .head == $head and .index_sha256 == $stamp
    and .role == "collector" and .authority == "none" and (.entries | length == 6)
    and any(.entries[]; .source == "index.json#/facts/diff_check" and .result == "clean")
    and any(.entries[]; .id == "ci" and .result == "not collected")
    and all(.entries[]; (keys == ["id","result","source"]))' <<< "$OUTPUT")"
run bash "$BIN/facts.sh" "$ID" --locators --pr 7
assert_eq 2 "$STATUS"
assert_eq '' "$(cat "$GH_STUB_DIR/requests")"
for args in "002-other $BASE $HEAD_SHA" "$ID $HEAD_SHA $BASE" "$ID $BASE HEAD"; do
    read -r candidate from to <<< "$args"
    run bash "$BIN/facts.sh" "$candidate" --base "$from" --head "$to" --check-pair "$paired"
    assert_eq 2 "$STATUS" "wrong binding: $args"
done
pair "$paired" --verify
assert_eq 2 "$STATUS" "recompute is a separate operation"
bad_pair="$(mktemp -d)"; track_tmp "$bad_pair"
cp "$INDEX" "$SUMMARY" "$bad_pair/"
printf 'Extra claim\n' >> "$bad_pair/summary.md"
pair "$bad_pair" --locators
assert_eq 2 "$STATUS"
assert_not_contains "$OUTPUT" index_sha256
pair "$bad_pair"
assert_eq 2 "$STATUS" "a retained digest cannot excuse altered claims"
cp "$SUMMARY" "$bad_pair/"
sed 's/clean/dirty/g' "$INDEX" > "$bad_pair/index.json"
pair "$bad_pair"
assert_eq 2 "$STATUS" 'mixed pair'
printf '{' > "$bad_pair/index.json"
pair "$bad_pair"
assert_eq 2 "$STATUS" "unreadable index"
rm "$bad_pair/index.json"
ln -s "$PROJ/$INDEX" "$bad_pair/index.json"
pair "$bad_pair"
assert_eq 2 "$STATUS" 'no linked index'
it 'attachment preserves both files'
for file in "$SUMMARY" "$INDEX"; do
    run cmp "$file" "$paired/${file##*/}"
    assert_eq 0 "$STATUS" "attached $file: $OUTPUT"
    assert_eq absent "$([ -e "$pkg/evidence/$file" ] || echo absent)" "no nested duplicate for $file"
done
if [ -f "$paired/index.json" ] && [ -f "$paired/summary.md" ]; then
    assert_eq true "$(jq --arg id "$ID" --arg base "$BASE" --arg head "$HEAD_SHA" '
        .change_id == $id and .key.base == $base and .key.head == $head
    ' "$paired/index.json")" "copied pair binds the exact change and range"
    copied_hash="$(python3 -I -B -c 'import hashlib,sys; print(hashlib.sha256(open(sys.argv[1],"rb").read()).hexdigest())' "$paired/index.json")"
    assert_contains "$(cat "$paired/summary.md")" "SHA-256 \`$copied_hash\`" "summary binds raw copied index bytes"
fi

it 'invalid IDs and refs refuse; live worktree and index edits do not affect facts'
run bash "$BIN/facts.sh" '../001-facts'
assert_eq 2 "$STATUS"
for ref in --base --head; do
    run bash "$BIN/facts.sh" --verify "$ID" "$ref" does-not-exist
    assert_eq 2 "$STATUS"
done
run bash "$BIN/facts.sh" "$ID" --verify --head "$BASE"
assert_eq 2 "$STATUS"
assert_contains "$OUTPUT" 'does not match --head'
printf 'untracked\n' > outside.txt
git add outside.txt
git update-index --assume-unchanged src/top.txt
printf 'dirty\n' >> src/top.txt
run bash "$BIN/facts.sh" --verify "$ID"
assert_eq 0 "$STATUS" "$OUTPUT"
git rm -fq outside.txt
git update-index --no-assume-unchanged src/top.txt
git checkout -- src/top.txt
run bash "$BIN/facts.sh" "$ID" --verify --pr '0'
assert_eq 2 "$STATUS"
run cmp "$INDEX" "$saved/index.json"
assert_eq 0 "$STATUS" 'refusals leave prior index intact'

it 'the head and config inputs change their stamps; overlong bounds spill into the index'
cat > "$MAP" <<'EOF'
{
  "src/*.txt": ["Build", "Surface"],
  "src/**/*.txt": ["Verify", "Queue"],
  "src/nested/d?ep.[t]xt": ["Verify", "Optional"]
}
EOF
awk 'BEGIN { for (n = 2; n <= 85; n++) printf "- **C-%02d Test limit %d**: Scope: all.\n", n, n }' \
    >> specs/product/constraints.md
printf 'trailing \n' >> src/top.txt
git add -A && git commit -qm 'add path map and bounds' || exit 1
NEXT_SHA="$(git rev-parse HEAD)"
run bash "$BIN/facts.sh" --verify "$ID" --base "$BASE"
assert_eq 1 "$STATUS"
assert_contains "$OUTPUT" '- key:'
assert_contains "$OUTPUT" '+ key:'
assert_contains "$OUTPUT" 'diff_check:'
run bash "$BIN/facts.sh" "$ID" --head "$NEXT_SHA"
assert_eq 0 "$STATUS" "$OUTPUT"
map_hash="$(python3 -I -B -c 'import hashlib,sys; print(hashlib.sha256(open(sys.argv[1],"rb").read()).hexdigest())' "$MAP")"
assert_eq true "$(jq --arg head "$NEXT_SHA" --arg hash "$map_hash" '
    .key.head == $head and .inputs.config.sha256 == $hash
    and .facts.diff_check.exit_status != 0 and (.facts.diff_check.details | contains("trailing whitespace"))
    and (.facts.bounds.details | contains("C-85 Test limit 85"))
    and (.facts.path_checks.paths["src/deleted.txt"] | map(.name)) == ["Build","Queue","Surface","Verify"]
    and (.facts.path_checks.paths["src/top.txt"] | map(.name)) == ["Build","Queue","Surface","Verify"]
    and (.facts.path_checks.paths["src/nested/deep.txt"] | map(.name)) == ["Optional","Queue","Verify"]
    and (.facts.path_checks.paths["src/top.txt"] | all(.state == "not collected" and .status == null))
' "$INDEX")"
assert_eq 60 "$(awk 'END {print NR}' "$SUMMARY")"
assert_contains "$(cat "$SUMMARY")" 'more detail line(s): see [index.json](index.json).'
assert_not_contains "$(cat "$SUMMARY")" 'C-85 Test limit 85'

it 'a version 2 path map produces the same path evidence as its legacy paths'
legacy_paths="$(jq -c '.facts.path_checks | {rules,paths}' "$INDEX")"
jq '{version:2,checks:{Build:"app:12",Surface:"app:12",Verify:"app:13",Queue:"app:13",Optional:"app:14"},paths:.}' \
    "$MAP" > "$MAP.v2"
mv "$MAP.v2" "$MAP"
git add "$MAP" && git commit -qm 'versioned path rules' || exit 1
run bash "$BIN/facts.sh" "$ID"
assert_eq 0 "$STATUS" "$OUTPUT"
assert_eq "$legacy_paths" "$(jq -c '.facts.path_checks | {rules,paths}' "$INDEX")"
git revert --no-edit HEAD >/dev/null || exit 1
NEXT_SHA="$(git rev-parse HEAD)"
run bash "$BIN/facts.sh" "$ID"
assert_eq 0 "$STATUS" "$OUTPUT"

it 'an ignored root .gitattributes cannot hide committed trailing whitespace'
printf '\n/.gitattributes\n' >> .git/info/exclude
printf 'src/*.txt whitespace=-blank-at-eol\n' > .gitattributes
run git diff --check "$BASE..$NEXT_SHA" --
assert_eq 0 "$STATUS" 'the live attribute rule suppresses the finding'
run bash "$BIN/facts.sh" --verify "$ID"
assert_eq 0 "$STATUS" "$OUTPUT"
rm .gitattributes
printf 'src/*.txt whitespace=-blank-at-eol\n' > .git/info/attributes
run bash "$BIN/facts.sh" --verify "$ID"
assert_eq 0 "$STATUS" "$OUTPUT"
rm .git/info/attributes

it 'a committed root .gitattributes does control the whitespace check'
printf 'src/*.txt whitespace=-blank-at-eol\n' > .gitattributes
git add -f .gitattributes && git commit -qm 'commit whitespace rule' || exit 1
run bash "$BIN/facts.sh" "$ID"
assert_eq 0 "$STATUS" "$OUTPUT"
assert_eq clean "$(jq -r '.facts.diff_check.result' "$INDEX")"
git revert --no-edit HEAD >/dev/null || exit 1

it 'the committed snapshot leaves ignored installation and generated files out'
printf '\n/.product-kit/local-source/\n/.generated/\n' >> .git/info/exclude
mkdir -p .product-kit/local-source
printf 'one\n' > .product-kit/local-source/VERSION
# Put the setting in the config section, not an example or later section.
sed '/^## Configuration/a\
- adoption-source: .product-kit/local-source
' .prdkit/memory/config.md > "$saved/config"
cp "$saved/config" .prdkit/memory/config.md
mkdir -p .generated tests
printf '#!/usr/bin/env bash\n' > .generated/example.sh
ln -s ../.generated/example.sh tests/test-example.sh
printf '\n[Generated](../.generated/example.html)\n' >> specs/product.md
git add .prdkit/memory/config.md specs/product.md tests/test-example.sh &&
    git commit -qm 'add links to generated artifacts' || exit 1
NEXT_SHA="$(git rev-parse HEAD)"
worktrees="$(git worktree list --porcelain)"
run bash "$BIN/facts.sh" "$ID"
assert_eq 0 "$STATUS" "$OUTPUT"
assert_eq "$worktrees" "$(git worktree list --porcelain)"
assert_eq 0 "$(jq -r '.facts.adoption.exit_status' "$INDEX")" 'ignored kit source is absent from the snapshot'
assert_contains "$(jq -r '.facts.doctor.details.advisories[]' "$INDEX")" '.generated/example.html, which does not exist'
assert_contains "$(jq -r '.facts.doctor.details.advisories[]' "$INDEX")" 'test symlink target is absent; citations not checked'

it 'editing the ignored target of a tracked test symlink cannot supply doctor citations'
printf '# Verifies R-99\n' >> .generated/example.sh
run bash "$BIN/doctor.sh" --json
assert_contains "$OUTPUT" 'ID R-99 is cited at tests/test-example.sh'
run bash "$BIN/facts.sh" --verify "$ID"
assert_eq 0 "$STATUS" "$OUTPUT"

it 'an ignored generated link target cannot suppress a committed missing-link advisory'
printf 'generated\n' > .generated/example.html
run bash "$BIN/doctor.sh" --json
assert_not_contains "$OUTPUT" '.generated/example.html, which does not exist'
run bash "$BIN/facts.sh" --verify "$ID"
assert_eq 0 "$STATUS" "$OUTPUT"

it 'doctor date changes are still explicit inputs; ignored adoption source edits are not'
printf 'two\n' > .product-kit/local-source/VERSION
run bash "$BIN/facts.sh" --verify "$ID"
assert_eq 0 "$STATUS" "$OUTPUT"
run env PRDKIT_TODAY=2026-01-03 bash "$BIN/facts.sh" --verify "$ID"
assert_eq 1 "$STATUS"
assert_contains "$OUTPUT" 'inputs changed'

it 'no gh records no CI; local collectors do not invoke jq'
local_bin="$saved/no-gh"
mkdir "$local_bin"
while IFS= read -r prog; do
    case "$prog" in gh|jq) continue ;; esac
    path="$(type -P "$prog")" && { [ -e "$local_bin/$prog" ] || ln -s "$path" "$local_bin/$prog"; }
done <<'EOF'
awk
basename
bash
cat
cksum
cmp
cut
date
dirname
find
git
grep
head
mkdir
mktemp
od
python3
readlink
rm
sed
sha256sum
shasum
sort
stat
tail
tr
uniq
wc
EOF
run env PATH="$local_bin" bash "$BIN/facts.sh" "$ID" --pr 7
assert_eq 0 "$STATUS" "$OUTPUT"
assert_eq 'not collected: gh not available on PATH' "$(jq -r '.facts.ci.result' "$INDEX")"
assert_eq true "$(jq '.facts.bounds.exit_status == 0 and (.facts.doctor.details | type == "object")
    and (.facts.adoption.details | type == "object")' "$INDEX")" \
    "$(jq -c '.facts | [.bounds,.doctor,.adoption] | map({result,stderr})' "$INDEX")"

it 'R3 is the source of exact-head CI states, including failures, pending and missing checks'
fx_pr 7 "$NEXT_SHA"
routes="$GH_STUB_DIR/routes"
metadata() {
    jq -n --arg head "$1" --arg base "$BASE" '{data:{repository:{nameWithOwner:"owner/repo",
      pullRequest:{number:7,state:"OPEN",isDraft:true,headRefOid:$head,baseRefOid:$base,
                   baseRefName:"main",mergeable:"UNKNOWN",mergeStateStatus:"BLOCKED",
                   baseRef:{name:"main",branchProtectionRule:null}}}}}'
}
metadata "$NEXT_SHA" > "$routes/graphql_PrdkitPRFacts.json"
cat > "$routes/rules_branches_main_per_page_100_page_1.json" <<'EOF'
[{"type":"required_status_checks","parameters":{"required_status_checks":[
 {"context":"Queue"},{"context":"Verify"},{"context":"Unseen"},{"context":"Green"}
]}}]
EOF
jq -n --arg head "$NEXT_SHA" '
    def check($name;$status;$conclusion): {__typename:"CheckRun",id:$name,name:$name,status:$status,
      conclusion:$conclusion,detailsUrl:null,permalink:null,checkSuite:{app:null},isRequired:true};
    {data:{repository:{nameWithOwner:"owner/repo",pullRequest:{number:7,headRefOid:$head,
      baseRefName:"main",commits:{nodes:[{commit:{oid:$head,statusCheckRollup:{contexts:{
        totalCount:3,nodes:[check("Queue";"QUEUED";null),check("Verify";"COMPLETED";"FAILURE"),
                            check("Green";"COMPLETED";"SUCCESS")],
        pageInfo:{hasNextPage:false,endCursor:null}
      }}}}]}}}}}
' > "$routes/graphql_PrdkitCheckFacts.json"
run bash "$BIN/facts.sh" "$ID" --pr 7
assert_eq 0 "$STATUS" "$OUTPUT"
assert_eq true "$(jq --arg head "$NEXT_SHA" '
    .facts.ci.exit_status == 0 and .facts.ci.details.head_sha == $head
    and .facts.ci.result == "1/4 required check(s) green"
    and (.facts.ci.details | has("fetched_at") | not)
    and (.facts.ci.details.required_checks[] | select(.name=="Unseen") | .status) == "NOT_STARTED"
    and .facts.path_checks.paths["src/nested/deep.txt"] == [
       {name:"Optional",state:"not reported as required",status:null,conclusion:null},
       {name:"Queue",state:"reported",status:"QUEUED",conclusion:null},
       {name:"Verify",state:"reported",status:"COMPLETED",conclusion:"FAILURE"}]
' "$INDEX")"
assert_contains "$(cat "$SUMMARY")" '1/4 required check(s) green'
check_online() { run bash "$BIN/facts.sh" "$ID" --base "$BASE" --head "$NEXT_SHA" --check-pair "$@"; }
check_online "$CACHE"
assert_eq 0 "$STATUS" "$OUTPUT"
check_online "$CACHE" --locators --expect-index "$OUTPUT"
assert_eq 0 "$STATUS" "$OUTPUT"
assert_eq 'whitespace or conflict-marker findings' \
    "$(jq -r '.entries[] | select(.id=="diff_check") | .result' <<< "$OUTPUT")"
check_online "$CACHE" --expect-index "$stamp"
assert_eq 2 "$STATUS" 'a different valid collection cannot substitute for the original'
assert_contains "$OUTPUT" 'previously checked pair'
it 'self-consistent rendering cannot rescue contradictory CI or absent provenance'
rm "$bad_pair/index.json"
for defect in revision provenance diff diff-claim diff-error diff-null doctor path-result missing-ci bounds-exit bounds-pin bounds-scope; do
    python3 -IB - "$BIN" "$INDEX" "$bad_pair" "$defect" > "$saved/bad-stamp" <<'PY' || exit 1
import json, sys
from pathlib import Path
sys.path.insert(0, sys.argv[1])
import facts
pack = json.loads(Path(sys.argv[2]).read_bytes())
target = Path(sys.argv[3])
if sys.argv[4] == "revision":
    pack["facts"]["ci"]["details"]["head_sha"] = pack["key"]["base"]
    pack["inputs"]["ci_sha256"] = facts.digest(facts.json_bytes(pack["facts"]["ci"]))
elif sys.argv[4] == "diff":
    pack["facts"]["diff_check"].update(result="clean", exit_status=2)
elif sys.argv[4] == "diff-claim":
    pack["facts"]["diff_check"].update(result="pass: src/example.txt", exit_status=2)
elif sys.argv[4] == "diff-error":
    pack["facts"]["diff_check"].update(result="diff check failed (exit 1)", exit_status=128)
elif sys.argv[4] == "diff-null":
    pack["facts"]["diff_check"].update(result="whitespace or conflict-marker findings", exit_status=None, details=None)
elif sys.argv[4] == "doctor":
    pack["facts"]["doctor"]["details"] = None
    pack["facts"]["doctor"]["result"] = "pass: 0 finding(s), 0 advisory item(s)"
elif sys.argv[4] == "path-result":
    rows = pack["facts"]["path_checks"]["paths"]["src/nested/deep.txt"]
    next(row for row in rows if row["name"] == "Verify")["conclusion"] = "SUCCESS"
elif sys.argv[4] == "missing-ci":
    ci = pack["facts"]["ci"]
    ci.update(command=None, exit_status=None, details=None, result="not collected: host is none")
    pack["inputs"]["ci_sha256"] = facts.digest(facts.json_bytes(ci))
elif sys.argv[4] == "bounds-exit":
    pack["facts"]["bounds"]["exit_status"] = 1
elif sys.argv[4] == "bounds-pin":
    pack["facts"]["bounds"]["helper_pin"]["matches"] = False
elif sys.argv[4] == "bounds-scope":
    del pack["facts"]["bounds"]["scope_revision"]
else:
    del pack["inputs"]
index = facts.json_bytes(pack)
(target / "index.json").write_bytes(index)
(target / "summary.md").write_bytes(facts.summary(pack, index))
print(facts.digest(index))
PY
    check_online "$bad_pair"
    assert_eq 2 "$STATUS" "$defect"
    if [[ "$defect" == diff* ]]; then
        check_online "$bad_pair" --locators --expect-index "$(cat "$saved/bad-stamp")"
        assert_eq 2 "$STATUS" "$defect: a matching digest cannot rescue a contradictory result"
        assert_contains "$OUTPUT" 'inconsistent diff check'
        assert_not_contains "$OUTPUT" 'src/example.txt'
    fi
done
it 'v5 launch diagnostics remain readable but stay out of locator exports'
python3 -IB - "$BIN" "$INDEX" "$bad_pair" <<'PY' || exit 1
import json, sys
from pathlib import Path
sys.path.insert(0, sys.argv[1])
import facts
pack = json.loads(Path(sys.argv[2]).read_bytes())
diff = pack["facts"]["diff_check"]
diff.pop("stderr")
diff.update(exit_status=None, details=None, result="diff check failed (could not start: Permission denied)")
index = facts.json_bytes(pack)
(Path(sys.argv[3]) / "index.json").write_bytes(index)
(Path(sys.argv[3]) / "summary.md").write_bytes(facts.summary(pack, index))
PY
check_online "$bad_pair" --locators
assert_eq 0 "$STATUS" "$OUTPUT"
assert_eq 'diff check failed (could not start)' \
    "$(jq -r '.entries[] | select(.id=="diff_check") | .result' <<< "$OUTPUT")"
run bash "$BIN/build-review-package.sh" "$ID" "$BASE" "$NEXT_SHA" --facts
assert_eq 0 "$STATUS" "$OUTPUT"
pkg="$(jq -r .PACKAGE_DIR <<<"$OUTPUT")"
assert_contains "$(cat "$pkg/index.md")" 'Exact-head CI: see the facts summary'
assert_not_contains "$(cat "$pkg/index.md")" 'not collected'
assert_not_contains "$(cat "$pkg/context-gaps.txt")" 'CI'
assert_contains "$(cat "$pkg/evidence/facts/summary.md")" '1/4 required check(s) green'
assert_contains "$(cat "$pkg/evidence/facts/summary.md")" 'Verify: FAILURE'
cp "$INDEX" "$saved/online.json"
sleep 1
run bash "$BIN/facts.sh" --verify "$ID" --pr 7
assert_eq 0 "$STATUS" "$OUTPUT"

it 'only a byte-exact check name matches the path map and the CI link stays verbatim'
check_name="$(pwd -P)/Build"
check_link="https://ci.example.invalid$(pwd -P)/Build"
rules="$routes/rules_branches_main_per_page_100_page_1.json"
checks="$routes/graphql_PrdkitCheckFacts.json"
cp "$rules" "$saved/rules.json"
cp "$checks" "$saved/pr-checks.json"
jq --arg name "$check_name" '.[0].parameters.required_status_checks = [{context:$name}]' \
    "$saved/rules.json" > "$rules"
jq --arg name "$check_name" --arg link "$check_link" '
    .data.repository.pullRequest.commits.nodes[0].commit.statusCheckRollup.contexts |=
      (.totalCount = 1 | .nodes = [.nodes[2] | .name = $name | .detailsUrl = $link])
' "$saved/pr-checks.json" > "$checks"
run bash "$BIN/facts.sh" "$ID" --pr 7
assert_eq 0 "$STATUS" "$OUTPUT"
assert_eq true "$(jq --arg name "$check_name" --arg link "$check_link" '
    .facts.ci.details.required_checks == [{name:$name,status:"COMPLETED",conclusion:"SUCCESS",link:$link}]
    and (.facts.path_checks.paths["src/top.txt"][] | select(.name=="Build")) ==
      {name:"Build",state:"not reported as required",status:null,conclusion:null}
' "$INDEX")"
check_online "$CACHE" --locators
assert_eq 0 "$STATUS" "$OUTPUT"
assert_eq '1/1 required check(s) green' "$(jq -r '.entries[] | select(.id=="ci") | .result' <<< "$OUTPUT")"
assert_not_contains "$OUTPUT" "$check_link" 'the export keeps the index pointer, not private run details'
cp "$saved/rules.json" "$rules"
cp "$saved/pr-checks.json" "$checks"
run bash "$BIN/facts.sh" "$ID" --pr 7
assert_eq 0 "$STATUS" "$OUTPUT"

it 'a PR for another head and a failed pr-state read never report green'
fx_pr 7 "$HEAD_SHA"
metadata "$HEAD_SHA" > "$routes/graphql_PrdkitPRFacts.json"
sed "s/$NEXT_SHA/$HEAD_SHA/g" "$routes/graphql_PrdkitCheckFacts.json" > "$saved/checks.json"
cp "$saved/checks.json" "$routes/graphql_PrdkitCheckFacts.json"
run bash "$BIN/facts.sh" "$ID" --pr 7 --verify
assert_eq 1 "$STATUS"
assert_contains "$OUTPUT" '+ ci: not collected:'
assert_contains "$OUTPUT" 'does not match the checkout head'
run cmp "$INDEX" "$saved/online.json"
assert_eq 0 "$STATUS" 'verify did not replace facts'
run env GH_STUB_OFFLINE=true bash "$BIN/facts.sh" "$ID" --pr 7
assert_eq 0 "$STATUS" "$OUTPUT"
assert_eq true "$(jq '.facts.ci.exit_status == 2 and .facts.ci.details == null
    and (.facts.ci.result | startswith("not collected: "))' "$INDEX")"
assert_eq 1 "$(grep -Fc 'not collected' "$SUMMARY")" 'missing CI is stated once, not repeated per path or diagnostic'
assert_not_contains "$(cat "$SUMMARY")" 'check(s) green'

it 'hydrating an unreachable archive proof cannot change facts without changing HEAD history'
proof_repo="$(mktemp -d)"; track_tmp "$proof_repo"
git clone -q --local "$PROJ" "$proof_repo" && git -C "$proof_repo" checkout -q --detach "$BASE" || exit 1
mkdir -p "$proof_repo/.prdkit/history" .prdkit/history
printf '%s\n' '- 2026-01-01 005-closed: Completed.' > "$proof_repo/.prdkit/history/log.md"
git -C "$proof_repo" add .prdkit/history/log.md &&
    git -C "$proof_repo" -c user.name=Fixture -c user.email=fixture@example.invalid commit -qm proof || exit 1
proof="$(git -C "$proof_repo" rev-parse HEAD)"
# shellcheck disable=SC2016 # Markdown code span
printf '**Log condensed through**: none; also 005; those entries: `git show %s:.prdkit/history/log.md`.\nAllocated through: 005\n' \
    "$proof" > .prdkit/history/archive.md
git add .prdkit/history/archive.md && git commit -qm 'declare a sparse archive proof' || exit 1
run git cat-file -t "$proof"
assert_eq 128 "$STATUS" 'proof starts absent'
run bash "$BIN/facts.sh" "$ID"
assert_eq 0 "$STATUS" "$OUTPUT"
assert_contains "$(jq -r '.facts.doctor.details.findings[]' "$INDEX")" "cannot resolve sparse snapshot $proof"
cp "$INDEX" "$saved/proof-missing.json"
refs="$(git show-ref)"
local_head="$(git rev-parse HEAD)"
git fetch -q --no-tags --no-write-fetch-head --no-auto-gc "$proof_repo" "$proof" || exit 1
assert_eq "$refs" "$(git show-ref)" 'hydration did not update any refs'
assert_eq "$local_head" "$(git rev-parse HEAD)"
assert_eq commit "$(git cat-file -t "$proof")"
run bash "$BIN/doctor.sh" --json
assert_eq 0 "$STATUS" 'standalone doctor can use the hydrated proof'
run bash "$BIN/facts.sh" --verify "$ID"
assert_eq 0 "$STATUS" "$OUTPUT"
run bash "$BIN/facts.sh" "$ID"
assert_eq 0 "$STATUS" "$OUTPUT"
run cmp "$INDEX" "$saved/proof-missing.json"
assert_eq 0 "$STATUS" 'hydration left facts and stamps unchanged'

it 'an archive proof reachable from HEAD is usable by the facts snapshot'
git merge -q --no-edit --no-ff -s ours "$proof" || exit 1
run bash "$BIN/facts.sh" "$ID"
assert_eq 0 "$STATUS" "$OUTPUT"
assert_eq pass "$(jq -r '.facts.doctor.details.result' "$INDEX")"

it 'the sealed pack uses deltas without importing any unrelated objects from the source pack'
run python3 -I -B - "$BIN/facts.py" <<'PY'
import importlib.util
from pathlib import Path
from random import Random
import shutil
import subprocess
import sys
from tempfile import TemporaryDirectory


def pack_bytes(objects):
    return sum(path.stat().st_size for path in (objects / "pack").glob("*.pack"))


with TemporaryDirectory(prefix="facts-pack-") as scratch:
    work = Path(scratch)
    repo = work / "repo"
    scripts = repo / ".prdkit/scripts/bash"
    scripts.mkdir(parents=True)
    script = scripts / "facts.py"
    installed = Path(sys.argv[1])
    shutil.copyfile(installed, script)
    for name in ("review_checks.py", "review_check_map.py", "record_signals.py"):
        helper = installed.with_name(name)
        if helper.is_file():
            shutil.copyfile(helper, scripts / helper.name)

    def git(*args, **kwargs):
        return subprocess.check_output(["git", "-C", str(repo), *args], **kwargs)

    git("init", "--quiet")
    git("config", "user.name", "Fixture")
    git("config", "user.email", "fixture@example.invalid")
    asset = repo / "asset.bin"
    asset.write_bytes(Random(5).randbytes(1024 * 1024))
    git("add", ".")
    git("commit", "--quiet", "-m", "add binary")
    base = git("rev-parse", "HEAD").decode().strip()
    for n in range(1, 16):
        with asset.open("r+b") as stream:
            stream.seek(n)
            changed_byte = stream.read(1)[0] ^ 1
            stream.seek(n)
            stream.write(bytes([changed_byte]))
        git("commit", "--quiet", "-am", f"revise binary {n}")
    head = git("rev-parse", "HEAD").decode().strip()
    unrelated = git("hash-object", "-w", "--stdin", input=b"reachable only through an unrelated tag\n").strip()
    git("tag", "unrelated", unrelated.decode())
    git("repack", "-ad", "--quiet")
    source_objects = repo / ".git/objects"
    assert not (source_objects / unrelated[:2].decode() / unrelated[2:].decode()).exists()
    assert git("cat-file", "-t", unrelated.decode()).strip() == b"blob"

    spec = importlib.util.spec_from_file_location("facts", script)
    facts = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(facts)
    directory = work / "snapshot"
    directory.mkdir()
    snapshot = facts.Snapshot(facts.Collector(), directory, base, head)
    objects = snapshot.root / ".git/objects"
    assert not (objects / "info/alternates").exists(), "snapshot still has a live alternate"
    expected = set(git("rev-list", "--objects", "--no-object-names", head).splitlines())
    actual = set(snapshot.git("cat-file", "--batch-all-objects", "--batch-check=%(objectname)").splitlines())
    assert actual == expected and unrelated not in actual, (actual - expected, expected - actual)

    source_size, sealed_size = pack_bytes(source_objects), pack_bytes(objects)
    print(f"Source pack: {source_size} bytes; sealed pack: {sealed_size} bytes; {len(actual)} exact objects")
    assert 0 < sealed_size <= 3 * source_size, "sealed history lost binary delta compression"
PY
assert_eq 0 "$STATUS" "$OUTPUT"
assert_contains "$OUTPUT" 'exact objects'

it 'malformed committed maps and nonregular cached artifacts refuse'
printf '{"src/*":["Verify"],"src/*":["Queue"]}\n' > "$MAP"
git add "$MAP" && git commit -qm 'invalid map' || exit 1
run bash "$BIN/facts.sh" "$ID" --verify
assert_eq 2 "$STATUS"
assert_contains "$OUTPUT" 'duplicate JSON key'
git revert --no-edit HEAD >/dev/null || exit 1
mv "$SUMMARY" "$saved/final-summary.md"
ln -s "$saved/final-summary.md" "$SUMMARY"
run bash "$BIN/facts.sh" "$ID"
assert_eq 2 "$STATUS"
assert_contains "$OUTPUT" 'unsafe facts file: summary.md'
assert_symlink "$SUMMARY"
it 'A record-only specs tree has no spec bounds in either the snapshot or the package'
P="$(make_inited_project)" || exit 1
track_tmp "$P"; cd "$P" || exit 1
ID=001-record-only
CACHE=".prdkit/cache/evidence/$ID/facts"
mkdir -p specs/changes
printf '# Change\n\n**Tier**: T1\n' > "specs/changes/$ID.md"
printf 'before\n' > label.txt
snapshot_upgrade_fixture "$P" || exit 1
BASE="$(git rev-parse HEAD)"
printf 'after\n' > label.txt
git commit -qam 'edit label without spec inputs' || exit 1
run bash "$BIN/facts.sh" "$ID" --base "$BASE"
assert_eq 0 "$STATUS" "$OUTPUT"
empty_bounds='No spec bounds apply at this revision.'
assert_eq true "$(jq --arg notice "$empty_bounds" '
    .facts.bounds | .state == "absent" and .exit_status == 0 and .result == $notice and .details == $notice
' "$CACHE/index.json")"
run bash "$BIN/build-review-package.sh" "$ID" "$BASE" --facts
assert_eq 0 "$STATUS" "$OUTPUT"
pkg="$(jq -r .PACKAGE_DIR <<<"$OUTPUT")"
assert_eq "$empty_bounds" "$(cat "$pkg/bounds.txt")"
assert_eq 1 "$(grep -Fc "$empty_bounds" "$pkg/evidence/facts/summary.md")"
assert_not_contains "$(cat "$pkg/evidence/facts/summary.md")" 'bounds not collected'
assert_not_contains "$(cat "$pkg/context-gaps.txt")" 'bounds unavailable'

compare_bounds() { # expected state, package gap or expected output fragment, optional env command/prefix
    local expected="$1" marker="$2" pkg details facts_state
    shift 2
    run "$@" bash "$BIN/facts.sh" "$ID" --base "$BASE"
    assert_eq 0 "$STATUS" "$OUTPUT" || return
    run "$@" bash "$BIN/build-review-package.sh" "$ID" "$BASE" --facts
    assert_eq 0 "$STATUS" "$OUTPUT" || return
    pkg="$(jq -er .PACKAGE_DIR <<< "$OUTPUT")"
    run bash "$BIN/facts.sh" "$ID" --base "$BASE" --head "$(git rev-parse HEAD)" --check-pair "$pkg/evidence/facts"
    assert_eq 0 "$STATUS" "valid $expected bounds: $OUTPUT"
    facts_state="$(jq -r '.facts.bounds.state' "$pkg/evidence/facts/index.json")"
    details="$(jq -r '.facts.bounds.details // ""' "$pkg/evidence/facts/index.json")"
    assert_eq "$expected" "$facts_state" 'expected facts state'
    assert_eq "$facts_state" "$(cat "$pkg/bounds-status.txt")" 'HEAD state agrees'
    assert_eq "$details" "$(cat "$pkg/bounds.txt")" 'HEAD bounds bytes agree (ignoring final LF)'
    if [ "$expected" = unavailable ]; then
        assert_eq '' "$details"
        assert_contains "$(cat "$pkg/context-gaps.txt")" "$marker"
        assert_contains "$(cat "$pkg/context-gaps.txt")" 'bounds bounds unavailable'
        assert_not_contains "$(cat "$pkg/evidence/facts/summary.md")" "$empty_bounds"
        assert_not_contains "$(cat "$pkg/index.md")" 'No spec files at BASE or HEAD; no spec bounds apply.'
    else
        assert_contains "$details" "$marker"
        assert_not_contains "$(cat "$pkg/context-gaps.txt")" 'bounds bounds unavailable'
        assert_eq "$(awk -F '\t' '$1 ~ /^specs\/changes\// {print $2}' "$pkg/bounds-inputs.tsv")" \
            "$(jq -r '.facts.bounds.scope_revision' "$pkg/evidence/facts/index.json")" 'scope is bound to the same revision'
    fi
    parity_pkg="$pkg"
}

it 'A malformed scope still fails collection even without spec inputs for bounds'
printf '# Change\n\n**Tier**: T1 · **Parts**: P1 · **Parts**: P2\n' > "specs/changes/$ID.md"
git commit -qam 'make record scope ambiguous' || exit 1
run bash "$BIN/facts.sh" "$ID" --base "$BASE"
assert_eq 0 "$STATUS" "$OUTPUT"
assert_contains "$(cat "$CACHE/summary.md")" 'bounds not collected (exit 1)'
assert_not_contains "$(cat "$CACHE/summary.md")" "$empty_bounds"
compare_bounds unavailable 'bounds bounds unavailable'

it 'An unsafe canon entry cannot be mistaken for absent spec bounds'
git show "$BASE:specs/changes/$ID.md" > "specs/changes/$ID.md"
ln -s missing.md specs/product.md
git add specs && git commit -qm 'add an unresolved spec link' || exit 1
run bash "$BIN/facts.sh" "$ID" --base "$BASE"
assert_eq 0 "$STATUS" "$OUTPUT"
assert_contains "$(cat "$CACHE/summary.md")" 'bounds not collected (exit 2)'
assert_not_contains "$(cat "$CACHE/summary.md")" "$empty_bounds"
compare_bounds unavailable 'unsafe spec input specs/product.md'

record="specs/changes/$ID.md"
for fixture in symlink-canon binary-canon binary-design control-path noncanonical-control-path \
    plain-record empty-record binary-record unterminated-record executable-record duplicate-tier review-field \
    collected modified-bound removed-last-bound partial-canon partial-base undefined-reference \
    recovered-record recovered-with-bound; do
    it "Reviewed bounds fixture: $fixture"
    git checkout -q --detach "$BASE" || exit 1
    expected=unavailable; marker='bounds bounds unavailable'
    case "$fixture" in
        symlink-canon)
            ln -s ../label.txt specs/product.md; marker='unsafe spec input specs/product.md' ;;
        binary-canon|binary-design)
            spec=product; [ "$fixture" != binary-design ] || spec=design
            printf 'bad\000bytes\n' > "specs/$spec.md"; marker="unreadable/non-text input specs/$spec.md" ;;
        partial-canon|partial-base)
            printf '# Product\n\n- **C-01 Known**: Scope: all.\n' > specs/product.md
            printf 'bad\000bytes\n' > specs/design.md; marker='unreadable/non-text input specs/design.md' ;;
        control-path|noncanonical-control-path)
            dir=specs
            if [ "$fixture" = control-path ]; then dir=specs/product; mkdir -p "$dir"; fi
            printf '# Odd name\n' > "$dir/"$'odd\tname.md'; marker='unsafe spec input' ;;
        plain-record) printf 'Plain text without a tier.\n' > "$record" ;;
        empty-record) : > "$record" ;;
        binary-record) printf '# Change\n\n**Tier**: T1\n\nbad\000bytes\n' > "$record"; marker='unreadable child record' ;;
        unterminated-record) printf '**Tier**: T1' > "$record" ;;
        executable-record) chmod +x "$record"; marker='actual child record is unsafe/unreadable' ;;
        duplicate-tier) printf '\n<!-- **Tier**: T2 -->\n' >> "$record" ;;
        review-field) printf '\n## State\n\n**Review**: obsolete\n' >> "$record" ;;
        collected|modified-bound|removed-last-bound)
            printf '# Product\n\n- **C-01 Original**: Scope: all.\n' > specs/product.md
            expected=collected; marker='C-01 Original' ;;
        undefined-reference)
            printf '\n## Acceptance\n\nSee [window][missing].\n' >> "$record"
            expected=absent; marker="$empty_bounds" ;;
        recovered-record) git rm -q "$record"; expected=absent; marker="$empty_bounds" ;;
        recovered-with-bound)
            printf '# Product\n\n- **C-01 Survives**: Scope: all.\n' > specs/product.md
            git rm -q "$record"; expected=collected; marker='C-01 Survives' ;;
    esac
    git add -A && git commit -qm "$fixture" || exit 1
    parity_base="$BASE"
    case "$fixture" in
        modified-bound|removed-last-bound)
            BASE="$(git rev-parse HEAD)"
            if [ "$fixture" = removed-last-bound ]; then
                git rm -q specs/product.md || exit 1
                expected=absent; marker="$empty_bounds"
            else
                printf '# Product\n\n- **C-01 Revised**: Scope: all.\n' > specs/product.md
                marker='C-01 Revised'
            fi
            git commit -qam "$fixture transition" || exit 1 ;;
        partial-base)
            BASE="$(git rev-parse HEAD)"
            git rm -q specs/design.md specs/product.md && git commit -qm 'remove the BASE spec inputs' || exit 1
            expected=absent; marker="$empty_bounds" ;;
    esac
    compare_bounds "$expected" "$marker"
    case "$fixture" in
        removed-last-bound)
            assert_contains "$(cat "$parity_pkg/bounds-base.txt")" 'C-01 Original'
            assert_contains "$(cat "$parity_pkg/context-manifest.tsv")" $'\tbound-removed\tC-01' ;;
        partial-base)
            assert_eq '' "$(cat "$parity_pkg/bounds-base.txt")" 'incomplete BASE inventory is not a bounds result'
            assert_contains "$(cat "$parity_pkg/context-gaps.txt")" 'unresolved BASE obligation: BASE bounds unavailable'
            assert_contains "$(cat "$parity_pkg/context-manifest.tsv")" $'\tbound-removed\tC-01' ;;
        undefined-reference) assert_contains "$(cat "$parity_pkg/context-gaps.txt")" 'undefined reference' ;;
        recovered-*)
            assert_eq "$parity_base" "$(jq -r '.facts.bounds.scope_revision' "$parity_pkg/evidence/facts/index.json")" ;;
    esac
    BASE="$parity_base"
done

it 'An unknown change does not fall back to --all with or without HEAD specs'
ID=111-absent
compare_bounds unavailable 'actual child record missing or unrecoverable'
git checkout -q --detach "$BASE" || exit 1
printf 'after\n' > label.txt
git commit -qam 'unknown change with no spec inputs' || exit 1
compare_bounds unavailable 'actual child record missing or unrecoverable'
ID=001-record-only

it 'A failing, truncated, or malformed HEAD inventory is unavailable and does not erase BASE bounds'
git checkout -q --detach "$BASE" || exit 1
printf '# Product\n\n- **C-01 Base promise**: Scope: all.\n' > specs/product.md
git add specs/product.md && git commit -qm 'record a BASE bound' || exit 1
record_only_base="$BASE"
BASE="$(git rev-parse HEAD)"
printf 'after\n' > label.txt
git commit -qam 'enumeration failure control' || exit 1
fault_bin="$(mktemp -d)"; track_tmp "$fault_bin"
real_git="$(command -v git)"
fault_head="$(git rev-parse HEAD)"
for fault in fail truncated malformed; do
    {
        printf '#!/usr/bin/env bash\nreal=%q\nhead=%q\nfault=%q\n' "$real_git" "$fault_head" "$fault"
        cat <<'EOF'
case " $* " in
    *" ls-tree -r -t -z $head ")
        case "$fault" in
            fail) exit 65 ;;
            truncated) printf '040000 tree 0123456789abcdef\tspecs'; exit 0 ;;
            malformed) printf 'bad record\000'; exit 0 ;;
        esac ;;
esac
exec "$real" "$@"
EOF
    } > "$fault_bin/git"
    chmod +x "$fault_bin/git"
    compare_bounds unavailable 'cannot completely enumerate spec entries' env PATH="$fault_bin:$PATH"
    assert_contains "$(cat "$parity_pkg/bounds-base.txt")" 'C-01 Base promise'
    assert_not_contains "$(cat "$parity_pkg/context-gaps.txt")" 'unresolved BASE obligation: cannot completely enumerate'
done

it 'Unavailable scope history is not confirmed absence'
git rm -q "$record" && git commit -qm 'remove the record before testing a history read failure' || exit 1
{
    printf '#!/usr/bin/env bash\nreal=%q\n' "$real_git"
    cat <<'EOF'
case " $* " in
    *" log -1 --format=%H "*) exit 65 ;;
esac
exec "$real" "$@"
EOF
} > "$fault_bin/git"
compare_bounds unavailable 'actual child record missing or unrecoverable' env PATH="$fault_bin:$PATH"

it 'Spec preflight rejects a case-folded root, even when its leaf exists only under Specs'
git checkout -q --detach "$BASE" || exit 1
regular="$(printf '# Other\n' | git hash-object -w --stdin)" || exit 1
git update-index --add --cacheinfo "100644,$regular,Specs/other.md" &&
    git commit -qm 'add a differently cased spec root' || exit 1
compare_bounds unavailable 'ASCII case-fold collision in spec input specs'
assert_eq null "$(jq -r '.facts.doctor.exit_status' "$CACHE/index.json")"

it 'An ASCII collision only at BASE blocks otherwise collected HEAD bounds'
git checkout -q --detach "$BASE" || exit 1
git update-index --add --cacheinfo "100644,$regular,specs/Product.md" &&
    git commit -qm 'add a case alias of the existing BASE canon' || exit 1
alias_base="$(git rev-parse HEAD)"
git update-index --force-remove specs/Product.md &&
    git commit -qm 'remove just the alias' || exit 1
old_base="$BASE"
BASE="$alias_base"
compare_bounds unavailable 'unresolved BASE obligation: ASCII case-fold collision'
assert_contains "$(jq -r '.facts.bounds.stderr' "$CACHE/index.json")" 'ASCII case-fold collision'
BASE="$old_base"
compare_bounds collected 'C-01 Base promise'

it 'A non-ASCII spec path is unavailable even without a second spelling'
git checkout -q --detach "$BASE" || exit 1
git update-index --add --cacheinfo "100644,$regular,specs/product/é.md" &&
    git commit -qm 'add one non-ASCII spec path' || exit 1
compare_bounds unavailable 'non-ASCII or control byte'

for target in architecture.md "$fault_bin/outside.md"; do
    it "Facts writes a pack without materializing a rejected spec symlink: $target"
    git checkout -q --detach "$record_only_base" || exit 1
    printf 'outside scratch sentinel\n' > "$fault_bin/outside.md"
    git update-index --add --cacheinfo "100644,$regular,specs/architecture.md" || exit 1
    link="$(printf '%s' "$target" | git hash-object -w --stdin)" || exit 1
    git update-index --add --cacheinfo "120000,$link,specs/product.md" &&
        git commit -qm 'add an unsafe spec link' || exit 1
    {
        printf '#!/usr/bin/env bash\nreal=%q\ntrace=%q\n' "$real_git" "$fault_bin/snapshot-attempt"
        cat <<'EOF'
case "$PWD:$*" in
    */prdkit-facts-*/head:"cat-file --batch") printf 'opened Python snapshot\n' >> "$trace" ;;
esac
exec "$real" "$@"
EOF
    } > "$fault_bin/git"
    BASE="$record_only_base"
    compare_bounds unavailable 'unsafe spec input specs/product.md' env PATH="$fault_bin:$PATH"
    assert_eq true "$(jq '.facts | .doctor.exit_status == null and .adoption.exit_status == null' "$CACHE/index.json")"
    assert_eq '' "$([ ! -e "$fault_bin/snapshot-attempt" ] || cat "$fault_bin/snapshot-attempt")"
    assert_eq 'outside scratch sentinel' "$(cat "$fault_bin/outside.md")"
    BASE="$old_base"
done

it 'Exclusive capture remains a backstop for filesystem aliases, preserving verified BASE'
git checkout -q --detach "$BASE" || exit 1
upper=specs/product/first.md
lower=specs/product/second.md
upper_blob="$(printf '# Upper\n\n- **C-11 Upper**: Scope: all.\n  Keep the original upper body.\n' | git hash-object -w --stdin)" || exit 1
git update-index --add --cacheinfo "100644,$upper_blob,$upper" &&
    git commit -qm 'add binding upper path' || exit 1
BASE="$(git rev-parse HEAD)"
# Both paths have identical bytes so the hard-link check below depends on identity, not hash.
git update-index --add --cacheinfo "100644,$upper_blob,$lower" &&
    git commit -qm 'add a second spec path' || exit 1
rm -f "$fault_bin/git"
{
    printf '#!/usr/bin/env bash\nreal=%q\n' "$(command -v mkdir)"
    cat <<'EOF'
"$real" "$@" || exit
case "$1" in
    */material/specs/product) ln -s first.md "$1/second.md" ;;
esac
EOF
} > "$fault_bin/mkdir"
chmod +x "$fault_bin/mkdir"
compare_bounds unavailable 'spec materialization collision' env PATH="$fault_bin:$PATH"
assert_contains "$(jq -r '.facts.bounds.stderr' "$CACHE/index.json")" 'spec materialization collision'
assert_eq null "$(jq -r '.facts.doctor.exit_status' "$CACHE/index.json")"
assert_not_contains "$(cat "$parity_pkg/bounds-inputs.tsv")" "$upper"
assert_not_contains "$(cat "$parity_pkg/bounds-inputs.tsv")" "$lower"
assert_contains "$(cat "$parity_pkg/bounds-base.txt")" 'C-11 Upper'
assert_contains "$(cat "$parity_pkg/bounds-base-inputs.tsv")" "$upper"
assert_contains "$(cat "$parity_pkg"/context-sections/*.txt)" 'Keep the original upper body.'
run env PATH="$fault_bin:$PATH" bash "$BIN/build-review-package.sh" "$ID" "$BASE" --context "$upper" --context "$lower"
assert_eq 0 "$STATUS" "$OUTPUT"
pkg="$(jq -er .PACKAGE_DIR <<< "$OUTPUT")"
assert_eq unavailable "$(cat "$pkg/bounds-status.txt")"
assert_eq '' "$([ ! -e "$pkg/context/specs" ] || printf present)" 'explicit context must not materialize either alias'
rm -f "$fault_bin/mkdir"

for damage in hardlink bytes; do
    it "Post-write verification rejects $damage damage"
    {
        printf '#!/usr/bin/env bash\nreal=%q\ndamage=%q\n' "$(command -v stat)" "$damage"
        cat <<'EOF'
case "${3:-}" in
    */material/specs/product/second.md)
        if [ "$damage" = hardlink ]; then
            # Same bytes, so only the identity check detects the collision.
            rm "$3" && ln "${3%/*}/first.md" "$3" || exit 1
        else
            printf 'wrong blob bytes\n' > "$3" || exit 1
        fi ;;
esac
exec "$real" "$@"
EOF
    } > "$fault_bin/stat"
    chmod +x "$fault_bin/stat"
    compare_bounds unavailable 'spec materialization collision or verification mismatch' env PATH="$fault_bin:$PATH"
    assert_contains "$(cat "$parity_pkg/bounds-base.txt")" 'C-11 Upper'
done
rm -f "$fault_bin/stat"

it 'Facts publish unavailable when a Python snapshot collision hits a spec path'
{
    printf '#!/usr/bin/env bash\nreal=%q\n' "$real_git"
    cat <<'EOF'
case "$PWD:$*" in
    */prdkit-facts-*/head:"cat-file --batch")
        ln -s first.md specs/product/second.md || exit 1 ;;
esac
exec "$real" "$@"
EOF
} > "$fault_bin/git"
chmod +x "$fault_bin/git"
run env PATH="$fault_bin:$PATH" bash "$BIN/facts.sh" "$ID" --base "$BASE"
assert_eq 0 "$STATUS" "$OUTPUT"
assert_eq unavailable "$(jq -r '.facts.bounds.state' "$CACHE/index.json")"
assert_contains "$(jq -r '.facts.bounds.stderr' "$CACHE/index.json")" 'snapshot materialization collision'
assert_eq null "$(jq -r '.facts.adoption.exit_status' "$CACHE/index.json")"
rm -f "$fault_bin/git"

it 'A whole-tree snapshot collision outside specs does not change checked bounds'
guide="$(printf 'Guide\n' | git hash-object -w --stdin)" || exit 1
git update-index --add --cacheinfo "100644,$guide,docs/Snapshot-Guide.md" &&
    git update-index --add --cacheinfo "100644,$guide,docs/snapshot-guide.md" &&
    git commit -qm 'add case aliases outside specs' || exit 1
{
    printf '#!/usr/bin/env bash\nreal=%q\n' "$real_git"
    cat <<'EOF'
case "$PWD:$*" in
    */prdkit-facts-*/head:"cat-file --batch")
        # Reproduce the occupied name without depending on case-folding storage.
        ln -s Snapshot-Guide.md docs/snapshot-guide.md || exit 1 ;;
esac
exec "$real" "$@"
EOF
} > "$fault_bin/git"
chmod +x "$fault_bin/git"
compare_bounds collected 'C-11 Upper' env PATH="$fault_bin:$PATH"
for fact in adoption doctor; do
    assert_eq null "$(jq -r --arg fact "$fact" '.facts[$fact].exit_status' "$CACHE/index.json")"
    assert_contains "$(jq -r --arg fact "$fact" '.facts[$fact].result' "$CACHE/index.json")" \
        'not collected: snapshot materialization collision:'
done
assert_not_contains "$(jq -r '.facts.bounds.stderr' "$CACHE/index.json")" 'snapshot materialization collision'
rm -f "$fault_bin/git"

it 'A Markdown-named directory outside the spec file globs is an ordinary asset'
git checkout -q --detach "$BASE" || exit 1
mkdir -p specs/assets/archive.md
printf 'Attachment, not a spec.\n' > specs/assets/archive.md/nested.txt
git add -- specs/assets && git commit -qm 'add a directory outside the spec globs' || exit 1
compare_bounds collected 'C-11 Upper'
assert_not_contains "$(cat "$parity_pkg/bounds-inputs.tsv")" 'specs/assets/archive.md'
assert_eq number "$(jq -r '.facts.doctor.exit_status | type' "$CACHE/index.json")" 'doctor still runs'

it 'A directory inside a spec file glob still obstructs bounds'
mkdir -p specs/product/limits.md
printf 'Not a regular spec file.\n' > specs/product/limits.md/nested.txt
git add -- specs/product/limits.md && git commit -qm 'obstruct a spec file glob' || exit 1
compare_bounds unavailable 'unsafe spec input specs/product/limits.md'

it 'Bounds byte preflight counts every staged path, sharing a blob or not, and writes no material'
(
    failed_before="$_FAIL"
    git checkout -q --detach "$BASE" || exit 1
    mkdir -p specs/product specs/assets
    dd if=/dev/zero bs=1048576 count=8 2>/dev/null | tr '\000' '\n' > specs/product/one.md || exit 1
    head -c 4194304 specs/product/one.md > specs/assets/ignored.bin || exit 1
    git add specs && git commit -qm 'one bounds input and a context asset' || exit 1
    capture="$(mktemp -d)" || exit 1
    trap 'rm -rf "$capture"' EXIT
    source "$BIN/bounds.sh"
    source "$BIN/review-policy-lib.sh"
    source "$BIN/review-bounds-lib.sh"
    # shellcheck disable=SC2034 # consumed by the sourced bounds library
    REPO_ROOT="$PWD"
    review_bounds_list HEAD "$capture/paths" review_bounds_note || exit 1
    run review_bounds_stage HEAD "$capture/material" "$capture/paths" review_bounds_note
    assert_eq 0 "$STATUS" "$OUTPUT"
    assert_eq present "$([ -f "$capture/material/specs/assets/ignored.bin" ] && echo present)" 'non-Markdown spec files stay available as context'
    cp specs/assets/ignored.bin specs/assets/again.bin || exit 1
    git add specs && git commit -qm 'repeat the same asset past the budget' || exit 1
    assert_eq "$(git rev-parse HEAD:specs/assets/ignored.bin)" "$(git rev-parse HEAD:specs/assets/again.bin)" 'the paths share one blob'
    review_bounds_list HEAD "$capture/over" review_bounds_note || exit 1
    run review_bounds_stage HEAD "$capture/over-material" "$capture/over" review_bounds_note
    assert_eq 1 "$STATUS"
    assert_contains "$OUTPUT" 'bounds staging byte budget exceeded'
    assert_eq absent "$([ ! -e "$capture/over-material" ] && echo absent)" 'budget refusal happens before material creation'
    [ "$_FAIL" -eq "$failed_before" ]
) || _no 'bounds staging preflights bytes'
git checkout -q --detach "$BASE" || exit 1

for path in specs/product/group specs/parts/group vendor/group; do
    it "An opaque gitlink is a bounds gap only under the spec root: $path"
    git checkout -q --detach "$record_only_base" || exit 1
    # A gitlink to an unavailable object, with no submodule worktree to read.
    git update-index --add --cacheinfo "160000,$(printf '%0*d' "${#record_only_base}" 1),$path" &&
        git commit -qm "add gitlink at $path" || exit 1
    BASE="$(git rev-parse HEAD)"
    printf 'gitlink control\n' > label.txt
    git add label.txt && git commit -qm 'keep gitlink unchanged' || exit 1
    if [ "$path" = vendor/group ]; then
        compare_bounds absent "$empty_bounds"
        assert_not_contains "$(cat "$parity_pkg/context-gaps.txt")" 'unsafe spec input'
    else
        compare_bounds unavailable "unsafe spec input $path"
        assert_contains "$(jq -r '.facts.bounds.stderr' "$CACHE/index.json")" "unsafe spec input $path"
        assert_contains "$(cat "$parity_pkg/context-gaps.txt")" "unresolved BASE obligation: unsafe spec input $path"
    fi
done

finish
