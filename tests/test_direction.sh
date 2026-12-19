#!/usr/bin/env bash
# Product-Kit covers: R-08 P2.B-06 Q-01 Q-02
source "$(dirname "${BASH_SOURCE[0]}")/lib.sh"

project="$(make_inited_project --copy --host none)" || exit 1
track_tmp "$project"
cd "$project" || exit 1
fill_seeded_policy "$project" || exit 1
cp -R "$PK_ROOT/examples/request-service/specs" . || exit 1
export PRDKIT_TODAY=2026-12-18
status() { bash .prdkit/scripts/bash/status.sh --local-only --checkout-only "$@"; }
doctor() { bash .prdkit/scripts/bash/doctor.sh "$@"; }
snapshot() {
    run status --json "$@"
    assert_eq 0 "$STATUS" "status succeeds: $OUTPUT"
    direction="$(jq -c '.direction' <<< "$OUTPUT")"
}
edit() { sed "$1" "$2" > .git/edit && mv .git/edit "$2" || exit 1; }
save() { git add -A && git commit -qm "$1" || exit 1; }

it 'the installed example leads with a choice and proof but claims no uncommitted basis'
run doctor --strict
assert_eq 0 "$STATUS" "request service passes strict checks: $OUTPUT"
snapshot
assert_eq unknown "$(jq -r .freshness <<< "$direction")"
save 'confirm request service direction'
base="$(git rev-parse HEAD)"
snapshot
assert_eq "$base" "$(jq -r .basis_commit <<< "$direction")"
assert_eq unchanged "$(jq -r .freshness <<< "$direction")"
assert_eq 'Routing rules. Revisit when operators ask for them.' "$(jq -r .later <<< "$direction")"
assert_contains "$direction" 'checking progress'
run status
case "$OUTPUT" in
    *'Direction (specs/product.md#direction)'*'Next proof:'*'Outcome progress'*) _ok 'choice before counts' ;;
    *) _no 'choice before counts' "$OUTPUT" ;;
esac
assert_eq '' "$(git status --porcelain)" 'overview is read-only'

it 'the same spec projects the same choice from a standalone source checkout'
src="$(mktemp -d)" || exit 1
track_tmp "$src"
cp -R "$PK_ROOT"/{commands,memory,scripts,templates,workflows} specs "$src/" || exit 1
mkdir "$src/tests" || exit 1
source_view() (
    cd "$src" && git init -q && git config user.name test && git config user.email t@example.com || exit 1
    save 'source fixture'
    bash scripts/maintainer/dev.sh status --checkout-only --json
)
run source_view
assert_eq 0 "$STATUS" "source snapshot: $OUTPUT"
assert_eq "$(jq -cS 'del(.basis_commit)' <<< "$direction")" \
    "$(jq -cS '.direction | del(.basis_commit)' <<< "$OUTPUT")" 'only the commit differs'

it 'the routing deferral follows the operator trigger in N-01 independently of D-01'
non_goals=specs/product/non-goals.md
assert_contains "$(cat "$non_goals")" 'Revisit when: operators ask for them.'
assert_contains "$(cat specs/architecture/decisions.md)" 'Revisit when**: more than one team handles requests.'
edit 's/operators ask for them/the owner requests a trial/' "$non_goals"
snapshot
assert_eq '["changed: specs/product/non-goals.md#routing-and-analytics"]' "$(jq -c .signals <<< "$direction")"
git restore "$non_goals" || exit 1

it 'focus links to the choice and keeps restrictions visible'
mkdir -p specs/changes
printf '# Change: Try status\n## State\n**Step**: build\n' > specs/changes/001-try.md
printf 'HOLD stop owner=owner scope=shipping since=2026-11-02 until=decision — Wait\n' > specs/records.md
snapshot --focus 001-try
assert_eq '{"source":"specs/product.md#direction"}' "$direction"
assert_eq stop "$(jq -r '.holds[0].id' <<< "$OUTPUT")"
rm specs/changes/001-try.md specs/records.md

it 'unrelated sections in the summary and linked file do not reset or dirty the basis'
choice=specs/architecture/decisions.md
printf '\n## Unrelated\nOther work.\n' >> specs/product.md
printf '\n## Other\nNothing to do with requests.\n' >> "$choice"
save 'unrelated work'
snapshot
assert_eq "$base" "$(jq -r .basis_commit <<< "$direction")"
assert_eq unchanged "$(jq -r .freshness <<< "$direction")"

it 'a reversal calls for review, even with a newer pending question'
edit 's/one service, P1/a different service/' "$choice"
edit '/^- \*\*Later/i\
- **Question**: [Which service owns progress?](inbox.md)
' specs/product.md
save 'reverse the decision before resolving the owner question'
snapshot
assert_eq changed "$(jq -r .freshness <<< "$direction")"
assert_eq "$base" "$(jq -r .basis_commit <<< "$direction")"
assert_contains "$direction" 'Which service'
assert_contains "$direction" "changed: $choice#d-01"
assert_contains "$direction" 'without chasing'
edit 's/Agree how/Confirm where/' specs/product.md
snapshot
assert_eq unknown "$(jq -r .freshness <<< "$direction")" 'draft wording cannot confirm the decision'
save 'fold the decision into direction'
snapshot
assert_eq unchanged "$(jq -r .freshness <<< "$direction")"
assert_eq "$(git rev-parse HEAD)" "$(jq -r .basis_commit <<< "$direction")"

it 'doctor compares both structured stage fields and ignores lookalike anchors in examples'
edit 's/Idea · next: MVP/Demo · next: GA/' specs/product.md
edit 's/^## D-01/## Moved D-01/' "$choice"
cat >> "$choice" <<'MD'
```
## D-01 One request service, not a help desk
```
MD
run doctor --strict
assert_eq 1 "$STATUS"
assert_contains "$OUTPUT" 'conflicts with Lifecycle Now: Idea'
assert_contains "$OUTPUT" 'conflicts with Lifecycle Next: MVP'
assert_contains "$OUTPUT" "invalid basis: $choice#d-01"
snapshot
assert_eq unknown "$(jq -r .freshness <<< "$direction")"
git restore specs/product.md "$choice" || exit 1

check_stage_notes() {
    run doctor --strict
    assert_eq 0 "$STATUS" "$1 accepts a since note and sentence punctuation: $OUTPUT"
    snapshot
    assert_eq unchanged "$(jq -r .freshness <<< "$direction")" 'stage notes leave the choice intact'
    edit 's/Idea since/Demo since/; s/next: MVP\./next: GA./' "$1"
    run doctor --strict
    assert_eq 1 "$STATUS" "$1 still detects conflicting stages"
    assert_contains "$OUTPUT" 'Stage Demo conflicts with Lifecycle Now: Idea'
    assert_contains "$OUTPUT" 'next GA conflicts with Lifecycle Next: MVP'
    git restore "$1" || exit 1
}
it 'the split summary accepts annotated stages'
edit 's/^\*\*Stage\*\*:.*/**Stage**: Idea since 2026-12-01 · next: MVP./' specs/product.md
check_stage_notes specs/product.md

it 'a combined spec can reuse a heading and show completion or expiry without inventing a successor'
rm -r specs
mkdir specs
cat > specs/SPEC.md <<'MD'
# Booking
**Stage**: Idea since 2026-12-01 · next: MVP.
## Lifecycle
**Now**: Idea · **Next**: MVP
## Current priority
- **Now**: Compare times while booked.
- **Why**: Calling is the only safe way.
- **Next proof**: Conflict preserves the original.
- **Later**: More filters.
- **Basis**: [Proof](#conflict)
## Conflict
Two customers choose one slot.
**Proof expires**: 2026-12-18
<!--
**Proof status**: complete
-->
## Other
**Proof status**: complete
MD
save 'single file decision'
check_stage_notes specs/SPEC.md
PRDKIT_TODAY=2026-12-17 snapshot
assert_eq '[]' "$(jq -c .signals <<< "$direction")"
assert_eq specs/SPEC.md#current-priority "$(jq -r .source <<< "$direction")"
edit 's/^Two customers/Two competing customers/' specs/SPEC.md
edit '/^## Other/i\
**Proof status**: complete
' specs/SPEC.md
snapshot
assert_contains "$direction" 'proof complete: specs/SPEC.md#conflict'
assert_contains "$direction" 'proof expired 2026-12-18'
assert_eq changed "$(jq -r .freshness <<< "$direction")"
assert_eq 'Conflict preserves the original.' "$(jq -r .next_proof <<< "$direction")"
run status
assert_contains "$OUTPUT" 'Reconsider: proof complete'

it 'missing history is unknown, even when the visible inputs agree'
save 'record observation'
git rev-parse HEAD > .git/shallow
snapshot
assert_eq unknown "$(jq -r .freshness <<< "$direction")"
rm .git/shallow

it 'legacy Direction prose and literal examples leave status and diagnostics alone'
cat > specs/SPEC.md <<'MD'
# Product
## Direction
- **Aim**: Save time.
- **Basis**: Customer interviews.
- **Horizon**: One year.
```
## Direction
- **Next proof**: example
```
MD
snapshot
assert_eq null "$direction"
run status
assert_not_contains "$OUTPUT" 'Direction ('
run doctor --strict
assert_eq 0 "$STATUS" "legacy spec: $OUTPUT"

it 'split summaries reserve actual wrapped reading lines, never a flat allowance'
mv specs/SPEC.md .git/legacy
mkdir -p specs/product
summary=specs/product.md
block() { # six physical lines; the first field wraps to the requested reading length
    printf '## Direction\n- **Now**: %0*d\n' "$((100 * $1 - 11))" 1
    printf '%s\n' '- **Why**: Delays.' '- **Next proof**: A shorter wait.' \
        '- **Later**: Other work.' '- **Basis**: [Proof](#choice)'
}
other() { awk -v n="$1" 'BEGIN { print "## Choice"; for (i=1;i<n;i++) print "Explanation." }'; }
excess() {
    run doctor --json
    assert_eq 0 "$STATUS" "budget check completes: $OUTPUT"
    assert_eq "$1" "$(jq .budget_excess_reading_lines <<< "$OUTPUT")" "$2"
}
{ cat .git/legacy; other 71; } > "$summary"
run doctor --strict
assert_eq 0 "$STATUS" "80 lines with legacy prose: $OUTPUT"
snapshot
assert_eq null "$direction"
printf 'Excess\n' >> "$summary"
excess 1 'a legacy Basis bullet earns no reading allowance'
{ block 2; other 80; } > "$summary"
excess 0 'seven direction reading lines over 80 are allowed'
doctor --budget-snapshot > .git/baseline || exit 1
printf 'Excess\n' >> "$summary"
excess 1 'unused allowance cannot hide unrelated text'
run doctor --budget-baseline .git/baseline
assert_eq 1 "$STATUS"
assert_contains "$OUTPUT" 'Reading budget grew: specs/product.md: +1 reading line'
{ block 15; other 80; } > "$summary"
excess 0 'exactly 100 reading lines fit with 20 for direction'
{ block 16; other 80; } > "$summary"
excess 1 'twenty-one direction reading lines bring the total to 101'
run doctor --budget-snapshot
assert_eq $'prdkit-reading-excess-v1\n1\tspecs/product.md' "$OUTPUT"

it 'linked stage labels match the custom lifecycle at the full split summary limit'
cat > specs/product/lifecycle.md <<'MD'
# Lifecycle
**Stages**: Idea > Demo > Pilot 0 > MVP
**Now**: Demo · **Next**: Pilot 0
## Demo
## Pilot 0
MD
printf '# Owner inbox\n\n## Waiting for you\n\n## To incorporate\n' > specs/inbox.md
for stage in Demo '[Demo](product/lifecycle.md#demo)'; do
    # The linked current stage pushes the 98-character header onto a second reading line.
    remaining=79
    [ "$stage" = Demo ] || remaining=78
    {
        printf '**Stage**: %s · next: [Pilot 0](product/lifecycle.md#pilot-0) · [waiting on the owner](inbox.md)\n' "$stage"
        block 15
        other "$remaining"
    } > "$summary"
    run doctor --strict --json
    assert_eq 0 "$STATUS" "80 + 20 lines with current stage $stage: $OUTPUT"
    assert_eq 0 "$(jq .budget_excess_reading_lines <<< "$OUTPUT")" 'linked labels preserve the allowance'
done
save 'return to split layout with linked custom stages'
snapshot
assert_eq unchanged "$(jq -r .freshness <<< "$direction")" 'reintroduced summary starts a new basis'
assert_eq "$(git rev-parse HEAD)" "$(jq -r .basis_commit <<< "$direction")"
edit 's/\[Demo\]/[Idea]/; s/\[Pilot 0\]/[MVP]/' "$summary"
run doctor --strict
assert_eq 1 "$STATUS" 'matching destinations cannot mask incorrect visible labels'
assert_contains "$OUTPUT" 'Stage Idea conflicts with Lifecycle Now: Demo'
assert_contains "$OUTPUT" 'next MVP conflicts with Lifecycle Next: Pilot 0'
assert_contains "$OUTPUT" 'Reading lines over budget (total): 0' 'stage mismatch does not consume Direction space'

it 'a durable direction fits above 80 lines and survives a new stage proof'
durable() {
    cat <<'MD'
## Product choices
- **Aim**: Let customers move a booking themselves.
- **Optimize for**: Certainty over speed.
- **Core bets**: Comparing times prevents calls.
- **Hard boundaries**: Never release the original without confirmation.
- **Basis**: [Promise](#choice)
MD
}
{
    printf '**Stage**: Demo · next: [Pilot 0](product/lifecycle.md#pilot-0)\n'
    durable
    other 79
} > "$summary"
edit '/^## Demo$/a\
Next proof: compare two times.
' specs/product/lifecycle.md
save 'choose a direction across stages'
decision="$(git rev-parse HEAD)"
run doctor --strict --json
assert_eq 0 "$STATUS" "durable summary passes: $OUTPUT"
assert_eq 0 "$(jq .budget_excess_reading_lines <<< "$OUTPUT")" 'six durable lines credited'
assert_contains "$(jq -r '.information[]?' <<< "$OUTPUT")" 'stage proof not checked'
edit 's/compare two times/resolve a conflict/' specs/product/lifecycle.md
save 'advance the proof without editing the product summary'
snapshot
assert_eq "$decision" "$(jq -r .basis_commit <<< "$direction")"
assert_eq unchanged "$(jq -r .freshness <<< "$direction")"
assert_eq 'Certainty over speed.' "$(jq -r .optimize_for <<< "$direction")"
assert_eq 'Comparing times prevents calls.' "$(jq -r .core_bets <<< "$direction")"
assert_eq 'Never release the original without confirmation.' "$(jq -r .hard_boundaries <<< "$direction")"
assert_eq 'Let customers move a booking themselves.' "$(jq -r .aim <<< "$direction")"
assert_eq false "$(jq 'has("next_proof")' <<< "$direction")"
run status
assert_contains "$OUTPUT" 'Aim: Let customers move a booking themselves.'
assert_contains "$OUTPUT" 'Hard boundaries: Never release the original without confirmation.'
assert_not_contains "$OUTPUT" 'Next proof:'
mkdir -p specs/changes
printf '# Change: Resolve a conflict\n## State\n**Step**: build\n**Next**: Try a conflict.\n' > specs/changes/001-try.md
snapshot --focus 001-try
assert_eq '{"source":"specs/product.md#product-choices"}' "$direction"
edit 's/Try a conflict./Check the confirmation./' specs/changes/001-try.md
run status --json
assert_eq 'Check the confirmation.' "$(jq -r '.changes[0].next' <<< "$OUTPUT")"
assert_eq "$decision" "$(jq -r .direction.basis_commit <<< "$OUTPUT")"
assert_eq '' "$(git diff HEAD -- specs/product.md specs/product/lifecycle.md)" 'progress stays in the change'
rm specs/changes/001-try.md
printf 'Changed promise.\n' >> "$summary"
snapshot
assert_contains "$direction" 'changed: specs/product.md#choice'
excess 1 'direction does not subsidize unrelated work'
git restore "$summary" || exit 1
edit 's/Stage\*\*: Demo/Stage**: Idea/' "$summary"
run doctor --strict
assert_contains "$OUTPUT" 'Stage Idea conflicts with Lifecycle Now: Demo'
git restore "$summary" || exit 1
edit 's/#choice/#missing/' "$summary"
excess 6 'a broken basis loses all credit'
assert_contains "$OUTPUT" 'invalid basis: specs/product.md#missing'
snapshot
assert_eq unknown "$(jq -r .freshness <<< "$direction")"

it 'mixed, partial and duplicate Direction fields earn no allowance'
{ durable; printf '%s\n' '- **Why**: Delays.'; other 80; } > "$summary"
excess 7 'one stage label in an otherwise durable block'
assert_contains "$OUTPUT" 'mixed stage and durable direction fields'
{ block 1; printf '%s\n' '- **Aim**: Save time.'; other 80; } > "$summary"
excess 7 'one durable label in an otherwise stage block'
{ durable | sed '/Core bets/d'; other 80; } > "$summary"
excess 5 'incomplete durable set'
assert_contains "$OUTPUT" 'expected one Core bets field'
{ durable; printf '%s\n' '- **Aim**: Again.'; other 80; } > "$summary"
excess 7 'duplicate durable field'
{ durable; block 1; other 80; } > "$summary"
excess 12 'two different forms in separate sections'

it 'repairing a mixed block cannot silently reuse the invalid revision as its basis'
{ durable; printf '%s\n' '- **Now**: Schedule calls.'; other 2; } > "$summary"
save 'mistaken mix'
edit '/^- \*\*Now/d' "$summary"
save 'keep just the durable choice'
snapshot
assert_eq "$(git rev-parse HEAD)" "$(jq -r .basis_commit <<< "$direction")"

rm specs/product/lifecycle.md specs/inbox.md

it 'only a validated navigation footer is excluded from the last linked section'
block 1 | sed 's/#choice/#trial/' > "$summary"
cat >> "$summary" <<'MD'
## Unrelated
Tracking: [R-01][nav-r-01]
## Trial
Compare waits.

<!-- prdkit:navigation:v1 begin -->
[nav-r-01]: https://example.org/items/1
<!-- prdkit:navigation:v1 end -->
MD
save 'link the final trial, with navigation for unrelated tracking'
edit 's@items/1@items/2@' "$summary"
snapshot
assert_eq unchanged "$(jq -r .freshness <<< "$direction")" 'unrelated URL changed'
assert_eq '[]' "$(jq -c .signals <<< "$direction")"
edit 's/Compare waits/Compare longer waits/' "$summary"
snapshot
assert_contains "$direction" 'changed: specs/product.md#trial'
edit 's/Compare longer waits/Compare waits/; s@https://example.org/items/2@relative-target@' "$summary"
snapshot
assert_contains "$direction" 'changed: specs/product.md#trial' 'malformed footer retained'

it 'literal, duplicate, empty and misplaced headings grant no allowance'
{ printf '<!--\n'; block 1; printf '%s\n' '-->'; other 80; } > "$summary"
excess 8 'commented block'
{ printf '~~~\n'; block 1; printf '~~~\n'; other 80; } > "$summary"
excess 8 'fenced block'
{ block 1; block 1; other 80; } > "$summary"
excess 12 'duplicate blocks'
{ block 1; printf '## Direction\n'; other 80; } > "$summary"
excess 7 'a duplicate empty heading makes the real anchor ambiguous'
{ printf '## Direction\n'; other 80; } > "$summary"
excess 1 'empty direction'
{ block 1; other 80; } > "$summary"
edit 's/^## Direction/### Direction/' "$summary"
excess 6 'subheading'

it 'unsplit and combined budgets stay 150 and 300'
rmdir specs/product
{ block 1; other 145; } > "$summary"
excess 1 'legacy 1.0'
mv "$summary" specs/SPEC.md
other 150 >> specs/SPEC.md
excess 1 'combined'

it 'combined specs support durable choices with an open question and no extra budget'
{
    durable
    printf '%s\n' '- **Question**: Is there a cancellation fee?'
    other 294
} > specs/SPEC.md
excess 1 'durable form in combined spec'
snapshot
assert_eq 'Is there a cancellation fee?' "$(jq -r .question <<< "$direction")"
assert_eq 'specs/SPEC.md#product-choices' "$(jq -r .source <<< "$direction")"

it 'strict doctor catches both sets of unfilled prompts in either layout'
for page in specs/SPEC.md specs/product.md; do
    for template in product spec; do
        {
            sed -n '/^## Direction$/,/^- \*\*Basis\*\*:/p' ".prdkit/templates/$template-template.md" | sed '$d'
            printf '%s\n' '- **Basis**: [Promise](#choice)' '## Choice' 'Keep the original.'
        } > "$page"
        run doctor --strict --json
        assert_eq 1 "$STATUS" "$page rejects prompts from $template"
        assert_eq 4 "$(jq '.trace["template-placeholder"]' <<< "$OUTPUT")" "$page checks all four $template fields"
    done
    rm "$page"
done

finish
