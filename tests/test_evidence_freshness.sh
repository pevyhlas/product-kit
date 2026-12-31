#!/usr/bin/env bash
# Product-Kit covers: P6.B-05 R-04 R-11
source "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
project=$(make_inited_project --host none) || exit 1
track_tmp "$project"
cd "$project" || exit 1
helper=.prdkit/scripts/bash/evidence-freshness.sh
record=specs/changes/001-book.md
mkdir -p specs/changes
cat > "$record" <<'EOF'
# Change: Booking

## Acceptance

| Item | Proves | Check | Attempts | Result |
|------|--------|-------|----------|--------|
| A1 | R-01 | Preserve booking | 1 | PASS |
| A2 | R-02 | Read time unaided | 0 | NOT_RUN |
EOF
for f in requirement code 'a fixture' prose guide; do echo original > "$f"; done
git add "$record" requirement code 'a fixture' prose guide
git commit -qm scenario || exit 1
original=$(git rev-parse HEAD)
head=$original
check() {
    run bash "$helper" 001-book "$head" "$@"
}
it 'legacy records expose open questions even without a run index'
check
assert_eq 0 "$STATUS" "$OUTPUT"
assert_contains "$OUTPUT" '"authority":"none"'
if [ ! -f "$helper" ]; then finish; exit 1; fi
assert_eq '[["A1","PASS"],["A2","NOT_RUN"]]' "$(jq -c '[.acceptance[]|[.item,.result]]' <<< "$OUTPUT")"
assert_eq '["A1","A2"]' "$(jq -c .unmapped <<< "$OUTPUT")"

jq -n --arg head "$head" '
 {paths:["requirement","code","a fixture"],tool:"runner/1",config:"pilot",
  environment:"local",selection:"switch",seed:"12",complete:true} as $inputs |
 {head:$head,inputs:$inputs,result:"pass",executed:1,skipped:0,
  observed:"2026-03-04T15:00:00Z",source:"$(touch sentinel)"} as $run |
 {version:1,change:"001-book",head:$head,checks:[
   {id:"switch",item:"A1",kind:"automation",inputs:$inputs,runs:[$run]},
   {id:"time",item:"A1",kind:"inspection",inputs:($inputs|.paths=["code"]),
    runs:[($run|.inputs.paths=["code"]|.result="fail")]},
   {id:"trial",item:"A2",kind:"human",inputs:null,runs:[]}]}' > example
it 'one passing outcome never erases a failure or a missing trial'
check example
assert_eq 0 "$STATUS" "$OUTPUT"
assert_eq '["inspect","investigate","collect"]' "$(jq -c '[.checks[]|.runs[0].action // .action]' <<< "$OUTPUT")"
assert_eq '["current","fail","human"]' "$(jq -c '[.checks[0].runs[0].freshness,.checks[1].runs[0].result,.checks[2].kind]' <<< "$OUTPUT")"
before=$OUTPUT
check example
assert_eq "$before" "$OUTPUT"
assert_eq no "$([ -e sentinel ] && echo yes || echo no)"

it 'only local Git object reads, with no report on cancellation'
mkdir bin
cat > bin/git <<'EOF'
#!/usr/bin/env bash
if [ "$1" != -C ] || [ "$2" != . ] || [ "${GIT_ALLOW_PROTOCOL-unset}" != '' ] ||
    [ "$GIT_NO_LAZY_FETCH" != 1 ] || [ "$GIT_NO_REPLACE_OBJECTS" != 1 ]; then exit 1; fi
case "$3" in cat-file|ls-tree) ;; *) exit 1 ;; esac
if [ "$CANCEL" = yes ]; then kill -TERM "$PPID"; exit 1; fi
exec "$REAL_GIT" "$@"
EOF
chmod +x bin/git
real=$(command -v git)
REAL_GIT="$real" PATH="$project/bin:$PATH" check example
assert_eq "$before" "$OUTPUT"
CANCEL=yes REAL_GIT="$real" PATH="$project/bin:$PATH" check example
assert_eq 143 "$STATUS" "$OUTPUT"
assert_eq '' "$OUTPUT"

it 'preserve empty, skipped, interrupted, partial and uncertain results'
jq '.checks[0].runs[0] as $r | .checks[0].runs += [
 ($r|.executed=0),($r|.executed=0|.skipped=5),($r|.result="interrupted"),
 ($r|.inputs.complete=false),($r|.inputs=null),($r|.skipped=1),($r|.result="unknown")]' example > index
check index
assert_eq 0 "$STATUS" "$OUTPUT"
assert_eq '["inspect","repeat","repeat","repeat","resolve","resolve","repeat","repeat"]' \
    "$(jq -c '[.checks[0].runs[].action]' <<< "$OUTPUT")"
assert_eq '["empty","all-skipped","interrupted","pass","pass","partial","unknown"]' \
    "$(jq -c '[.checks[0].runs[1:][]|.outcome]' <<< "$OUTPUT")"

it 'compare only the promised inputs and preserve revision identity'
echo unrelated > prose
git commit -qam unrelated || exit 1
head=$(git rev-parse HEAD)
jq --arg head "$head" '.head=$head' example > index
echo dirty > code
git status --porcelain > status-before
check index
assert_eq 0 "$STATUS" "$OUTPUT"
assert_eq '["unchanged","inspect-prior"]' "$(jq -c '.checks[0].runs[0]|[.freshness,.action]' <<< "$OUTPUT")"
assert_eq "$(grep -v 'status-before' status-before)" "$(git status --porcelain | grep -v 'status-before')"
check example
assert_eq 2 "$STATUS" 'metadata must name the candidate'
echo edited > requirement
echo edited > 'a fixture'
git commit -qm inputs -- requirement 'a fixture' || exit 1
head=$(git rev-parse HEAD)
jq --arg head "$head" '.head=$head|.checks[0].inputs += {seed:"13",tool:"runner/2",config:"live",environment:"CI",selection:"all"}' example > index
check index
assert_eq 0 "$STATUS" "$OUTPUT"
assert_eq '["changed","unchanged"]' "$(jq -c '[.checks[:2][].runs[0].freshness]' <<< "$OUTPUT")"
assert_eq '["config","environment","path:a fixture","path:requirement","seed","selection","tool"]' \
    "$(jq -c '.checks[0].runs[0].reasons|sort' <<< "$OUTPUT")"
sed 's/Preserve booking/Cancel booking/' "$record" > edited
mv edited "$record"
git commit -qam code || exit 1
head=$(git rev-parse HEAD)
jq --arg head "$head" '.head=$head' example > index
check index
assert_eq '["acceptance","path:code"]' "$(jq -c '.checks[1].runs[0].reasons|sort' <<< "$OUTPUT")"
assert_eq 'repeat' "$(jq -r '.checks[0].runs[0].action' <<< "$OUTPUT")"
assert_eq 'investigate' "$(jq -r '.checks[1].runs[0].action' <<< "$OUTPUT")"

it 'missing history, uncertain inputs or ambiguous promises require recovery'
for edit in '.runs[0].head=("a"*40)' '.inputs.paths=["absent"]' '.inputs=null' \
    '.inputs.complete=false' '.item="A3"'; do
    jq ".checks[0] |= ($edit)" index > gap
    check gap
    assert_eq 0 "$STATUS" "$OUTPUT"
    assert_eq '["unknown","resolve",true]' "$(jq -c '.checks[0].runs[0]|[.freshness,.action,(.reasons|length>0)]' <<< "$OUTPUT")" "$edit"
done
echo '| A1 | R-03 | Conflict | 0 | NOT_RUN |' >> "$record"
git commit -qam ambiguous || exit 1
head=$(git rev-parse HEAD)
check
assert_eq 0 "$STATUS" "$OUTPUT"
assert_eq null "$(jq -c .acceptance <<< "$OUTPUT")"
head=aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa
check
assert_contains "$OUTPUT" 'restore'

it 'a historical human result outside the table cannot establish a match at either commit'
git show "$original:$record" > clean-record || exit 1
for gap in history blank comment separator; do
    awk -v gap="$gap" '
        gap == "separator" && /^\|-/ {print ""}
        /^\| A2 / {
            if (gap == "history") print "\nPrevious table row for reference:"
            if (gap == "blank") print ""
            if (gap == "comment") print "<!-- previous result -->"
            sub(/0 \| NOT_RUN/, "1 | PASS")
        }
        {print}
    ' clean-record > "$record"
    git commit -qm "$gap" -- "$record" || exit 1
    head=$(git rev-parse HEAD)
    jq --arg head "$head" '.head=$head | .checks=[(.checks[0] | .item="A2" | .kind="human"
        | .inputs.paths=["guide"] | .runs[0].inputs.paths=["guide"])]' example > detached
    check detached
    assert_eq 0 "$STATUS" "$OUTPUT"
    assert_eq '[null,true,"unknown","resolve"]' "$(jq -c \
        '[.acceptance,(.problems|length>0),.checks[0].runs[0].freshness,.checks[0].runs[0].action]' <<< "$OUTPUT")" "$gap"
done
cp clean-record "$record"
printf '\nSee the previous trial for details.\n' >> "$record"
git commit -qm 'evidence below a complete table' -- "$record" || exit 1
head=$(git rev-parse HEAD)
jq --arg head "$head" --arg old "$(git rev-parse HEAD^)" \
    '.checks[0].runs += [(.checks[0].runs[0] | .head=$old)] | .head=$head' detached > comparison
check comparison
assert_eq 0 "$STATUS" "$OUTPUT"
assert_eq '["NOT_RUN","unchanged","unknown"]' "$(jq -c \
    '[.acceptance[1].result,.checks[0].runs[].freshness]' <<< "$OUTPUT")"

head=$original
it 'reject malformed observations without a partial result'
for edit in '.version=true' '.change="002-book"' '.checks+=.checks' '.checks[0].inputs.paths=["../other"]' \
    '.checks[0].runs[0].executed=true' '.checks[0].runs[0].observed="2026-02-29T00:00:00Z"' \
    '.checks[0].runs[0].head="HEAD"' '.checks[0].inputs.complete="yes"' '.checks[0].runs[0].source=""'; do
    jq "$edit" example > malformed
    check malformed
    assert_eq 2 "$STATUS" "$edit"
    assert_not_contains "$OUTPUT" '"authority"'
done
echo '{"version":1,"version":1}' > malformed
check malformed
assert_contains "$OUTPUT" 'duplicate'
for end in '' $'\r\n'; do
    printf '%s%s' "$(cat example)" "$end" > malformed
    check malformed
    assert_eq 2 "$STATUS"
done
finish
