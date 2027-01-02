#!/usr/bin/env bash
# Exercise the same physical lines through each installed consumer.
record_reader_cases() (
    set -eu
    cd "$1"
    bin=.prdkit/scripts/bash
    source "$bin/spec-lib.sh"
    source "$bin/spec-focused-lib.sh"
    mkdir -p specs/changes
    file=specs/changes/002-replace.md
    cat > "$file" <<'MD'
# Change: Replacement
**Parts**: P1 · **Parent**: `001-plan`
## Bounds
Keep the original.
## Tasks
- [ ] (P1) T003 Reserve a replacement
## Stays owner
- Fees
## State
### Outcome checkpoint
**Outcome**: No double booking
**Progress limit**: 3
## Acceptance
| Item | Proves | Check | Attempts | Result |
MD
    facts() {
        spec_record_facts "$1" "$(wc -l < "$2")" "$(wc -c < "$2")" < "$2"
    }
    check() {
        [ "$1" = "$2" ] || { printf 'Expected [%s], got [%s]\n' "$1" "$2"; exit 1; }
    }
    for alignment in ':---' '---' '---:' ':---:'; do
        head -n 14 "$file" > base
        printf '| %s | ---- | ---- | ------- | ----- |\n' "$alignment" >> base
        cp base "$file"
        summary="$(spec_changes .)"
        check '0 0 0' "$(awk -F "$SPEC_SEP" '{print $8,$9,$10}' <<< "$summary")"
        selected="$(bash "$bin/read-spec.sh" --section ' acceptance ' "$file")" || exit 1
        check "$(sed -n '13,15p' "$file")" "$(tail -n 3 <<< "$selected" | cut -c 5-)"
        report="$(bash "$bin/status.sh" --local-only --json)" || exit 1
        check 0 "$(jq '.changes[0].acceptance.total' <<< "$report")"
        snapshot="$(facts change "$file")" || exit 1
        check 0 "$(awk -F "$SPEC_SEP" '$1=="acceptance"{n++} END{print n+0}' <<< "$snapshot")"
        check '13 15' "$(awk -F "$SPEC_SEP" '$1=="span" && $2==13{print $2,$3}' <<< "$snapshot")"
    done
    cat >> "$file" <<'MD'
| A1 | R-01 | try a \| b | 2 | FAIL |
| A2 | R-01 | manual | 3 | BLOCKED |
| A3 | R-01 | test | 1 | PASS |
```
## acceptance
| Example | R-01 | test | 9 | PASS |
```
<!--
| Example | R-01 | test | 9 | PASS |
-->
MD
    snapshot="$(facts change "$file")" || exit 1
    summary="$(spec_changes .)"
    check '3 1 2 3 A2' "$(awk -F "$SPEC_SEP" '{print $8,$9,$10,$11,$12}' <<< "$summary")"
    report="$(bash "$bin/status.sh" --local-only --json)" || exit 1
    check '3 1 2 3 A2' "$(jq -r '.changes[0].acceptance | [.total,.passed,.failed_or_blocked,.max_attempts,.stalled] | join(" ")' <<< "$report")"
    check $'16 A1 2 FAIL\n17 A2 3 BLOCKED\n18 A3 1 PASS' \
        "$(awk -F "$SPEC_SEP" '$1=="acceptance"{print $2,$3,$4,$5}' <<< "$snapshot")"
    check "$(spec_change_metadata "$file" carrier | grep '^task')" "$(grep '^task' <<< "$snapshot")"
    check "$(spec_change_metadata "$file" decision | grep -E '^(owner|decision-task)')" \
        "$(grep -E '^(owner|decision-task)' <<< "$snapshot")"
    check '6 T003' "$(awk -F "$SPEC_SEP" '$1=="decision-task" && $2=="T003"{print $3,$2}' <<< "$snapshot")"
    check '8 Stays owner' "$(awk -F "$SPEC_SEP" '$1=="owner"{print $3,$2}' <<< "$snapshot")"
    check '2 001-plan' "$(awk -F "$SPEC_SEP" '$1=="parent"{print $5,$3}' <<< "$snapshot")"
    check "11 $(spec_change_progress "$file" | cut -d "$SPEC_SEP" -f1)" \
        "$(awk -F "$SPEC_SEP" '$1=="checkpoint" && $4=="Outcome"{print $2,$5}' <<< "$snapshot")"
    check "12 $(spec_change_progress "$file" | cut -d "$SPEC_SEP" -f8)" \
        "$(awk -F "$SPEC_SEP" '$1=="checkpoint" && $4=="Progress limit"{print $2,$5}' <<< "$snapshot")"
    check '19 20 21 22 23 24 25' "$(awk -F "$SPEC_SEP" '$1=="literal"{print $2}' <<< "$snapshot" | paste -sd ' ' -)"
    printf '### ACCEPTANCE\n## stays \t OWNER\n' >> "$file"
    snapshot="$(facts change "$file")" || exit 1
    for selector in acceptance 'stays owner'; do
        check 2 "$(awk -F "$SPEC_SEP" -v key="$selector" '$1=="heading" && $5==key{n++} END{print n+0}' <<< "$snapshot")"
        code=0
        spec_focused "$file" section "$selector" "$(wc -l < "$file")" "$(wc -c < "$file")" >/dev/null || code=$?
        check 10 "$code"
    done
    printf '## acceptance\n| A4 | R-02 | test | 1 | FAIL |\n' >> "$file"
    summary="$(spec_changes .)"
    check '4 1 3' "$(awk -F "$SPEC_SEP" '{print $8,$9,$10}' <<< "$summary")"
    printf '~~~\nHOLD sample\n~~~\nHOLD H-1 owner=team scope=all since=2026-01-01 until=decision\n' > specs/records.md
    check '4 HOLD' "$(spec_records . | awk -F "$SPEC_SEP" '{print $1,$2}')"
    check '4 HOLD' "$(facts records specs/records.md | awk -F "$SPEC_SEP" '$1=="record"{print $2,$3}')"
    cat > specs/records.md <<'MD'
# Records

Hlod H-1 owner=team scope=all since=2026-01-01 until=decision
HOLD H-2 owner=team scope=all since=2026-01-01 until=decision
HOLD H-3
<!-- Hlod example -->
~~~
Hlod example
~~~
WAIVER W-1 owner=team check=manual scope=all expires=2026-10-10 — Pending
MD
    records="$(spec_records .)" || exit 1
    snapshot="$(facts records specs/records.md)" || exit 1
    check $'3 INVALID\n4 HOLD\n5 INVALID\n10 WAIVER' \
        "$(awk -F "$SPEC_SEP" '$1=="record"{print $2,$3}' <<< "$snapshot")"
    check "$(awk -F "$SPEC_SEP" '$2=="INVALID"{print $1,$11}' <<< "$records")" \
        "$(awk -F "$SPEC_SEP" '$1=="record" && $4!=""{print $2,$4}' <<< "$snapshot")"
    code=0
    report="$(bash "$bin/status.sh" --local-only --json 2>&1)" || code=$?
    check 1 "$code"
    check 1 "$(grep -c 'Malformed record at specs/records.md:3:' <<< "$report")"
    printf '# Records\n' > specs/records.md
    cat > "$file" <<'MD'
# Change: Replacement
## Acceptance <!-- Local checks -->
| Item | Proves | Check | Attempts | Result |
| :--- | :----: | :---- | -------: | -----: |
| A1 | R-01 | manual | 3 | BLOCKED |
## State
MD
    report="$(bash "$bin/status.sh" --local-only --json)" || exit 1
    check '1 1 3 A1' "$(jq -r '.changes[0].acceptance | [.total,.failed_or_blocked,.max_attempts,.stalled] | join(" ")' <<< "$report")"
    snapshot="$(facts change "$file")" || exit 1
    check '2 acceptance' "$(awk -F "$SPEC_SEP" '$1=="heading" && $2==2{print $2,$5}' <<< "$snapshot")"
    check '2 edited' "$(awk -F "$SPEC_SEP" '$1=="line" && $2==2{print $2,$3}' <<< "$snapshot")"
    check '5 A1 3 BLOCKED' "$(awk -F "$SPEC_SEP" '$1=="acceptance"{print $2,$3,$4,$5}' <<< "$snapshot")"
    for selector in Acceptance 'Acceptance <!-- Local checks -->'; do
        selected="$(bash "$bin/read-spec.sh" --section "$selector" "$file")" || exit 1
        check "$(awk 'NR>=2 && NR<=5{print NR ": " $0}' "$file")" "$(tail -n +2 <<< "$selected")"
    done
    cat >> "$file" <<'MD'
## Accep<!-- note -->tance ## <!-- audience -->
## Example `<!-- code -->`
## Example \<!-- escaped -->
##<!-- marker --> Acceptance
MD
    code=0
    selected="$(bash "$bin/read-spec.sh" --section acceptance "$file" 2>&1)" || code=$?
    check 2 "$code"
    check 2 "$(grep -c '^[[:space:]]*[27]: ' <<< "$selected")"
    snapshot="$(facts change "$file")" || exit 1
    check '10 heading' "$(awk -F "$SPEC_SEP" '$1=="ambiguous"{print $2,$3}' <<< "$snapshot")"
    check '7 acceptance' "$(awk -F "$SPEC_SEP" '$1=="heading" && $2==7{print $2,$5}' <<< "$snapshot")"
    code=0
    selected="$(bash "$bin/read-spec.sh" --section Example "$file" 2>&1)" || code=$?
    check 2 "$code"
    check 1 "$(grep -c 'No match for section selector' <<< "$selected")"
    cat > "$file" <<'MD'
**Parts**: P1
## Tasks
- [ ] (P2) T003 Out of scope
- [ ] (P1.) T003 Malformed
### Notes
- [ ] T004 Example
    ### Tasks
> ## State
- # Example
~~~
    ~~~
<!--
  ## State
-->
MD
    snapshot="$(facts change "$file")" || exit 1
    check "$(spec_change_metadata "$file" carrier | grep '^task')" "$(grep '^task' <<< "$snapshot")"
    check "$(spec_change_metadata "$file" decision | grep '^decision-task')" "$(grep '^decision-task' <<< "$snapshot")"
    check $'3 outside\n4 malformed' "$(awk -F "$SPEC_SEP" '$1=="task" && $5!=""{print $4,$5}' <<< "$snapshot")"
    check $'7 heading\n8 heading\n9 heading\n11 fence' "$(awk -F "$SPEC_SEP" '$1=="ambiguous"{print $2,$3}' <<< "$snapshot")"
    for input in '```' '<!--'; do
        if printf '%s\n' "$input" | spec_record_facts change 1 "$((${#input}+1))" >/dev/null; then exit 1; fi
    done
    if spec_record_facts change 1 1 < "$file" >/dev/null; then exit 1; fi
    exit 0
)
