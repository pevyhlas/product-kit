#!/usr/bin/env bash
# Doctor and status share attribution; local markers and record advisories stand on their own.
source "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
export PRDKIT_TODAY=2026-10-17
project="$(make_inited_project)"; track_tmp "$project"
fill_seeded_policy "$project" || exit 1
cd "$project" || exit 1
bin=.prdkit/scripts/bash
use_gh_stub || exit 1
git remote add origin https://github.com/owner/repo.git || exit 1
response="$GH_STUB_DIR/routes/graphql_PrdkitMergedChangePRs.json"

it 'a template-generated record has no hygiene advisories and doctor does not query the host'
run bash "$bin/new-change.sh" --json --no-branch --number 1 --short-name clean 'Keep the record concise'
assert_eq 0 "$STATUS" "$OUTPUT"
# Fill or remove the scaffold slots before asking existing strict checks for a clean record.
sed -e 's/<P-ids>//' -e 's/<J-ids>//' -e 's/<T0–T3>/T1/' \
    -e 's/<Why now, for whom?>/Keep the next step visible./' -e '/<C-01>/d' \
    -e '/^| A1 |/d' -e 's/<next action>/Deliver the next step/' specs/changes/001-clean.md > "$GH_STUB_DIR/clean.md" ||
    exit 1
cp "$GH_STUB_DIR/clean.md" specs/changes/001-clean.md || exit 1
run bash "$bin/doctor.sh" --strict --json
assert_eq 0 "$STATUS" "$OUTPUT"
assert_eq '[0,0]' "$(jq -c '[.trace.record,.trace["record-state"]]' <<< "$OUTPUT")"
assert_eq '' "$(cat "$GH_STUB_DIR/requests")"

it 'doctor attributes each clear shape to its section and physical source line'
python3 - "$GH_STUB_DIR" <<'PY' || exit 1
from pathlib import Path
import sys

records = Path("specs/changes")
expected = []
base = ["# Change: Examples", "**Opened**: 2026-10-17", "## State",
        "**Step**: intent", "**Waiting on**: nothing", "**Next**: do work"]
shapes = [
    ("- [x] Finished", {"Tasks"}),
    ("  * [X] Finished", {"Tasks"}),
    ("- [ ] T002 Work — delivered in PR #13", {"Tasks"}),
    ("- T003 Work (delivered)", {"Tasks"}),
    ("- **Delivered**: T004", {"Tasks"}),
    ("- T005: delivered", {"Tasks"}),
    ("- [ ] Show the delivered total", set()),
    ("- [ ] Account for two groups — delivered goods and pending orders", set()),
    ("**Review verdict**: PASS", {"State", "Approach", "Tasks"}),
    ("- **Review round 3** — FAIL", {"State", "Approach", "Tasks"}),
    ("### T003 — Execution", {"State", "Approach", "Tasks", "Intent"}),
    ("### Plan for task 4", {"State", "Approach", "Tasks", "Intent"}),
    ("### Execution plan", {"Tasks"}),
    ("### Round 4 (PR #13): findings", {"State", "Approach", "Tasks", "Intent"}),
    ("### Verdict", {"State", "Approach", "Tasks"}),
    ("- Review the next step", set()),
    ("### Checkpoint", set()),
]
for number, section in enumerate(("Tasks", "Approach", "State", "Intent"), 2):
    rows = base.copy()
    if section != "State":
        rows.append(f"## {section}")
    path = records / f"{number:03d}-shapes.md"
    expected.extend(f"{path}:{len(rows) + index}" for index, (_, sections) in enumerate(shapes, 1)
                    if section in sections)
    rows.extend(text for text, _ in shapes)
    path.write_text("\n".join(rows) + "\n")

for number, width in enumerate((99, 100, 101, 200, 201), 30):
    # Real checkpoints can have under 20 physical lines and cross 50 reading lines.
    # This checkpoint contributes 48 reading lines before the two variable-width rows.
    state = base + ["### Outcome checkpoint"]
    for label in ("Outcome", "Milestone", "Critical path", "Allocation", "Selection"):
        state.append((f"**{label}**: " + "observable result " * 50)[:800])
    state += ["**No-progress changes**: unknown", "**Progress limit**: 3", ""]
    state += ["é" * width, "a" * width]
    path = records / f"{number:03d}-state.md"
    path.write_text("\n".join(state + ["## Next section", "outside"]) + "\n", encoding="utf-8")
    reading = 48 + 2 * len(range(0, width, 100))
    if reading > 50:
        expected.append(f"{path}:3: State has {reading} reading lines (limit 50)")

(Path(sys.argv[1]) / "expected-records").write_text("\n".join(sorted(expected)) + "\n")
PY
run bash "$bin/doctor.sh" --json
assert_eq 0 "$STATUS" "$OUTPUT"
locations='[.[] | select(test(":( Checked task| Delivered task| Review verdict or round| Task-level| State has)")) |
    if contains(": State has") then split(";")[0] else split(": ")[0] end] | sort | .[]'
assert_eq "$(cat "$GH_STUB_DIR/expected-records")" "$(jq -r ".advisories | $locations" <<< "$OUTPUT")"
shape_count="$(grep -vc ': State has' "$GH_STUB_DIR/expected-records")"
state_count="$(grep -c ': State has' "$GH_STUB_DIR/expected-records")"
assert_eq "[$shape_count,$state_count]" "$(jq -c '[.trace.record,.trace["record-state"]]' <<< "$OUTPUT")"
run bash "$bin/doctor.sh" --strict --json
assert_eq 1 "$STATUS"
assert_eq '[]' "$(jq -c .advisories <<< "$OUTPUT")"
assert_eq "$(cat "$GH_STUB_DIR/expected-records")" "$(jq -r ".findings | $locations" <<< "$OUTPUT")"
rm specs/changes/*-{shapes,state}.md

it 'only visible Markdown contributes to doctor record signals'
matrix_project="$(make_inited_project)"; track_tmp "$matrix_project"
fill_seeded_policy "$matrix_project" || exit 1
cd "$matrix_project" || exit 1
git remote add origin https://github.com/owner/repo.git || exit 1
python3 - "$GH_STUB_DIR" <<'PY' || exit 1
from itertools import product
from pathlib import Path
import json
import sys

records = Path("specs/changes")
records.mkdir(parents=True, exist_ok=True)
Path("specs/architecture.md").write_text(
    "# Architecture\n\n"
    "| Part | Purpose | Maturity | Owns data | Serves | Spec |\n"
    "|------|---------|----------|-----------|--------|------|\n"
    "| P1 Example | shows a result | hypothesis | none | R-01 | parts/p1-example.md |\n"
)
Path("specs/parts").mkdir(exist_ok=True)
Path("specs/parts/p1-example.md").write_text("# P1 Example\n")
spec = ["# Product", "", "- **R-01 Example** (hypothesis): the result is visible.", ""]
forms = {
    "visible": ([], "", []),
    "backtick": (["   ````md", "```", "~~~~", "```` not a close"], "", ["   `````"]),
    "tilde": (["   ~~~~md", "~~~", "~~~~ not a close"], "", ["   ~~~~~"]),
    "spaces": ([], "    ", []),
    "tab": ([], "\t", []),
    "comment": (["<!--"], "", ["-->"]),
    "inline": (["Introductory text. <!--"], "", ["-->"]),
    "list-backtick": (["- Example list item", "    ```md"], "    ", ["    ```"]),
    "list-tilde": (["- Example list item", "    ~~~"], "    ", ["    ~~~"]),
    "nested-fence": (["- Example list item", "  - Nested item", "      ````"], "      ", ["      ````"]),
    "fence-after-blank": (["- Example list item", "", "    ```md"], "  ", ["  ```"]),
    "comment-reopen": (["<!--", "--> Follow-up text. <!-- Second example"], "", ["-->"]),
    "comment-chain": (["<!-- first --> <!-- second"], "", ["-->"]),
    "annotated-fence": (["```md example for `task`"], "", ["```"]),
}
signals = {
    "checked": ("Tasks", ["- [x] This task is finished"]),
    "part-task": ("Tasks", ["- [ ] (P1) T001: delivered"]),
    "review": ("State", ["Review round 2: Example only.", "**Review verdict**: PASS"]),
    "budget": ("State", ["Reading line. " * 11] * 25),
    "checkpoint": ("State", ["### Outcome checkpoint", "**Outcome**: Observable result"]),
}
expected = {signal: [] for signal in signals}
for number, (form, signal) in enumerate(product(forms, signals), 100):
    ident = f"{number}-{form}-{signal}"
    section, content = signals[signal]
    opener, indent, closer = forms[form]
    visible = form == "visible"
    base = [f"# Change: {ident}", "**Tier**: T1"]
    if signal == "part-task":
        base.append("**Parts**: P1")
    opened = "2026-10-09" if signal == "checkpoint" else "2026-10-17"
    base += [f"**Opened**: {opened}", "", "## Intent", "Keep the next step visible.", "",
             "## State", "**Step**: intent", "**Waiting on**: nothing", "**Next**: do work", ""]
    state_line = base.index("## State") + 1
    if section != "State":
        base += [f"## {section}", ""]
    block = opener + [indent + line.format(id=ident) for line in content] + closer
    source = f"specs/changes/{ident}.md"
    if signal == "checkpoint":
        if not visible:
            expected[signal].append(f"{source}:1")
    elif visible:
        lines = [state_line] if signal == "budget" else range(len(base) + 1, len(base) + 1 + len(content))
        expected[signal].extend(f"{source}:{line}" for line in lines)
    base += block
    (records / f"{ident}.md").write_text("\n".join(base) + "\n")

control = (records / "100-visible-checked.md").read_text().split("## Tasks")[0]
control = control.replace("2026-10-17", "2026-10-09")
(records / "099-no-checkpoint.md").write_text(control)
expected["checkpoint"].append("specs/changes/099-no-checkpoint.md:1")
Path("specs/product.md").write_text("\n".join(spec) + "\n")
(Path(sys.argv[1]) / "markdown-expected.json").write_text(json.dumps(expected))
PY
printf '## Configuration\n\n- record-max-age-days: 7\n' > .prdkit/memory/config.md
printf '%s\n' '[{"data":{"repository":{"nameWithOwner":"owner/repo","pullRequests":{"totalCount":0,"nodes":[],"pageInfo":{"hasNextPage":false,"endCursor":null}}}}}]' > "$response"
run bash "$bin/doctor.sh" --json
assert_eq 0 "$STATUS" "$OUTPUT"
expected="$GH_STUB_DIR/markdown-expected.json"
for pair in 'checked:Checked task' 'part-task:Delivered task' 'review:Review verdict or round' \
    'budget:State has' 'checkpoint:Change has been open'; do
    signal="${pair%%:*}"; message="${pair#*:}"
    assert_eq "$(jq -c --arg signal "$signal" '.[$signal] | sort' "$expected")" \
        "$(jq -c --arg message ": $message" '[.advisories[] | select(contains($message)) | split(": ")[0]] | sort' <<< "$OUTPUT")" \
        "Markdown protection: $signal"
done
cd "$project" || exit 1

it 'merged PRs require the complete host inventory and exact head branches; planned markers are local'
cp specs/changes/001-clean.md specs/changes/002-zero.md || exit 1
cat > specs/product.md <<'MD'
# Product

- **R-01 Capture** (hypothesis): planned: `001-clean`; planned: 001.
- **R-02 Copy** (hypothesis): planned: `001-unrelated`; planned: `002-zero`.
<!-- planned: 001-clean -->
```
planned: 001-clean
```
MD
jq -n '
    def page($nodes; $more; $cursor):
         {data:{repository:{nameWithOwner:"owner/repo",pullRequests:{
             totalCount:4, nodes:$nodes, pageInfo:{hasNextPage:$more,endCursor:$cursor}}}}};
    def pr($n; $branch): {number:$n,headRefName:$branch};
    [page([pr(1;"001-clean"),pr(2;"fix/001-clean")];true;"a"),
     page([pr(3;"001-clean"),pr(4;"001-clean-more")];false;"b")]' > "$response"
projection='[.changes[] | [.id,.merged_prs,.planned_markers]]'
run bash "$bin/status.sh" --json
assert_eq 0 "$STATUS" "$OUTPUT"
assert_eq '[["001-clean",2,2],["002-zero",0,1]]' "$(jq -c "$projection" <<< "$OUTPUT")"
assert_contains "$(cat "$GH_STUB_DIR/requests")" 'pullRequests(states:MERGED'
run bash "$bin/status.sh"
assert_contains "$OUTPUT" 'merged PRs: 2; planned markers: 2'
assert_contains "$OUTPUT" 'merged PRs: 0; planned markers: 1'
cp "$response" "$response.complete"
printf '%s\n' '[{"data":{"repository":{"nameWithOwner":"owner/repo","pullRequests":{"totalCount":0,"nodes":[],"pageInfo":{"hasNextPage":false,"endCursor":null}}}}}]' > "$response"
run bash "$bin/status.sh" --json
assert_eq '[["001-clean",0,2],["002-zero",0,1]]' "$(jq -c "$projection" <<< "$OUTPUT")" 'an empty complete inventory is zero'
unknown='[["001-clean","unknown",2],["002-zero","unknown",1]]'
for filter in '.[0:1]' '.[1].data.repository.pullRequests.nodes[0].number = 1' \
    '.[1].data.repository.nameWithOwner = "other/repo"' '.[1].errors = [{"message":"unavailable"}]'; do
    jq "$filter" "$response.complete" > "$response"
    run bash "$bin/status.sh" --json
    assert_eq 0 "$STATUS"
    assert_eq "$unknown" "$(jq -c "$projection" <<< "$OUTPUT")" "$filter"
done
cp "$response.complete" "$response"
GH_STUB_OFFLINE=true run bash "$bin/status.sh" --json
assert_eq "$unknown" "$(jq -c "$projection" <<< "$OUTPUT")"

it 'age and merged PR thresholds are opt-in and protect checkpoints and parents with children'
for id in 001-clean 002-zero 003-parent 004-checkpoint 005-child 006-boundary; do
    {
        printf '# Change: %s\n' "$id"
        case "$id" in
            005-child) printf '%s\n' "**Parent**: \`003-parent\`" ;;
        esac
        case "$id" in
            005-child|006-boundary) printf '**Opened**: 2026-10-10\n' ;;
            *) printf '**Opened**: 2026-10-09\n' ;;
        esac
        printf '\n## State\n**Step**: intent\n**Waiting on**: nothing\n**Next**: do work\n'
        if [ "$id" = 004-checkpoint ]; then
            printf '\n### Outcome checkpoint\n**Outcome**: Observable result\n'
        fi
    } > "specs/changes/$id.md"
done
jq -n '
    ["001-clean","001-clean","003-parent","003-parent","004-checkpoint","004-checkpoint","006-boundary"]
    | to_entries | map({number:(.key+1),headRefName:.value}) as $nodes
    | [{data:{repository:{nameWithOwner:"owner/repo",pullRequests:{
         totalCount:($nodes|length),nodes:$nodes,pageInfo:{hasNextPage:false,endCursor:"page"}}}}}]' > "$response"
: > "$GH_STUB_DIR/requests"
run bash "$bin/doctor.sh" --json
assert_eq 0 "$STATUS"
assert_eq 0 "$(jq -r .trace.record <<< "$OUTPUT")"
assert_eq '' "$(cat "$GH_STUB_DIR/requests")"
printf '## Configuration\n\n- record-max-age-days: 7\n- record-max-merged-prs: 1\n' > .prdkit/memory/config.md
run bash "$bin/doctor.sh" --json
assert_eq 0 "$STATUS" "$OUTPUT"
assert_eq 3 "$(jq -r .trace.record <<< "$OUTPUT")"
assert_contains "$OUTPUT" '001-clean.md:1: Change has been open 8 days (limit 7)'
assert_contains "$OUTPUT" '001-clean.md:1: Change has 2 explicitly attributed merged PRs (limit 1)'
assert_contains "$OUTPUT" '002-zero.md:1: Change has been open 8 days (limit 7)'
GH_STUB_OFFLINE=true run bash "$bin/doctor.sh" --json
assert_eq 0 "$(jq -r .trace.record <<< "$OUTPUT")" "both thresholds are skipped on unknown host counts"

it 'host none never queries GitHub even with a GitHub origin and thresholds'
local_project="$(make_inited_project --host none)"; track_tmp "$local_project"
fill_seeded_policy "$local_project" || exit 1
mkdir -p "$local_project/specs/changes"
cp specs/changes/{001-clean,002-zero}.md "$local_project/specs/changes/" || exit 1
cp specs/product.md "$local_project/specs/" || exit 1
cp .prdkit/memory/config.md "$local_project/.prdkit/memory/" || exit 1
cd "$local_project" || exit 1
git remote add origin git@github.com:owner/repo.git || exit 1
: > "$GH_STUB_DIR/requests"
run bash "$bin/status.sh" --json
assert_eq 0 "$STATUS" "$OUTPUT"
assert_eq "$unknown" "$(jq -c "$projection" <<< "$OUTPUT")"
run bash "$bin/doctor.sh" --json
assert_eq 0 "$STATUS" "$OUTPUT"
assert_eq 0 "$(jq -r .trace.record <<< "$OUTPUT")"
assert_eq '' "$(cat "$GH_STUB_DIR/requests")"

it 'installed diff check reads raw committed record blobs, even with a conflicting index and checkout'
diff_repo="$(mktemp -d)"; track_tmp "$diff_repo"
git -C "$diff_repo" init -q || exit 1
git -C "$diff_repo" config user.email t@example.com || exit 1
git -C "$diff_repo" config user.name test || exit 1
git -C "$diff_repo" config core.autocrlf false || exit 1
mkdir -p "$diff_repo/specs/changes/nested" || exit 1
printf '## Tasks\n- [x] Unchanged legacy task\n' > "$diff_repo/specs/changes/001-legacy.md"
git -C "$diff_repo" add . && git -C "$diff_repo" commit -qm base || exit 1
record_base="$(git -C "$diff_repo" rev-parse HEAD)" || exit 1
printf '## State\r\nNext: wait\0\r\n' > "$diff_repo/specs/changes/002-binary.md"
printf '## Tasks\r\n\r\n- [X] Delivered\r\n' > "$diff_repo/specs/changes/003-crlf.md"
printf '## Tasks\n- [x] Not a record\n' > "$diff_repo/specs/changes/nested/readme.md"
git -C "$diff_repo" add . && git -C "$diff_repo" commit -qm changed || exit 1
record_head="$(git -C "$diff_repo" rev-parse HEAD)" || exit 1
git -C "$diff_repo" rm -q specs/changes/{001-legacy,002-binary,003-crlf}.md || exit 1
git -C "$diff_repo" commit -qm removed || exit 1
printf '## State\nClean worktree replacement\n' > "$diff_repo/specs/changes/002-binary.md"
git -C "$diff_repo" add specs/changes/002-binary.md || exit 1
GIT_LITERAL_PATHSPECS=1 GIT_DIR="$project/.git" \
    run python3 -I -B -X utf8 "$bin/record_signals.py" diff --repo "$diff_repo/specs/changes" "$record_base" "$record_head"
assert_eq 1 "$STATUS" "$OUTPUT"
assert_contains "$OUTPUT" 'specs/changes/002-binary.md:2: NUL byte'
assert_contains "$OUTPUT" 'specs/changes/003-crlf.md:3: Checked task'
assert_not_contains "$OUTPUT" '001-legacy.md'
assert_not_contains "$OUTPUT" 'nested/'
run python3 -I -B -X utf8 "$bin/record_signals.py" diff --repo "$diff_repo" "$record_head" HEAD
assert_eq 0 "$STATUS" "$OUTPUT"
assert_eq '' "$OUTPUT" 'a delete-only range needs no postimage blobs'

# Product-Kit covers: P2.B-07, R-03
it 'offline task briefs bind the assignment and limits to one local commit'
run python3 -IB -X utf8 "$PK_ROOT/tests/lib/task_brief_cases.py" "$bin/record_signals.py"
assert_eq 0 "$STATUS" "$OUTPUT"

it 'record findings and bounded reads handle malformed bytes, markup and incomplete Git evidence'
run python3 -IB "$PK_ROOT/tests/lib/record_signals_cases.py"
assert_eq 0 "$STATUS" "$OUTPUT"

finish
