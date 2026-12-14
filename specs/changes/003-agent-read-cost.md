# Change: Reduce duplicate agent reads while preserving authority, evidence and correct handoffs

**Opened**: 2026-12-14

**Parts**: P1, P2, P4

**Journeys**: J-02, J-03, J-04

**Tags**:

**Tier**: T3

**Parent**: none

## Intent

For #423, help a fresh worker reach the correct next action with less repeated
reading. Earlier paired runs (PR #422) found index reads even for named operations
and duplicate resume reads with a native skill. Shorter files alone did not
reliably reduce work.

## Spec edits

| Level | ID | Edit | Note |
|-------|----|------|------|
| L1 | D-04 | Clarify reuse of local operations | Discovery must not substitute stale guidance or stale state. |

## Bounds

- C-01: holds: generic routing; the project keeps its optional native copy.
- C-02, Q-02: hold: compare locally with standard utilities; no service or model fork.
- C-03: holds: project authority, restrictions and review still apply per action.
- Q-03: holds by design; check effort and correctness together in fresh sessions.
- Others in scope: hold.

## Approach

At 38b8bc5 the entry points and protocol point back to the index. Route directly
when known. Let the installed protocol govern reuse, including for older native
copies. Compare content rather than trusting a skill name or version. Keep the
live lookup and delivery-checkout checks separate from playbook reuse.
Coordinator's synthetic baseline (149 changes, 60 parts): focused output
1,137 bytes vs 80,127 for overview, but 11.94 s vs 11.91 s. Evaluate lookup
time separately from agent reads.

## Tasks

## Checks

Existing R-02, R-03, R-04 and R-05 still apply. Exercise identical, stale
and unavailable copies. Preserve checkout restrictions, owner stops, outcome
accounting, verification-only Tasks and evidence requirements.

## Acceptance

| Item | Proves | Check | Attempts | Result |
|------|--------|-------|----------|--------|
| A1 | R-03, R-05 | Direct workflow wiring, local resume comparison and workflow contracts (below) | 1 | PASS |
| A2 | Q-03, R-02, R-03, R-04 | Paired real-agent trials and larger-workload evaluation: fewer duplicate reads, total effort and correct outcomes | 1 | PASS |
| A3 | Q-03, R-03 | Large local lookup: compare elapsed time, output size and fidelity to overview including outcome, restrictions and matching checkouts | 2 | PASS |

A1: Linux, Bash 5.2.21, routing changes committed as 5da4d03. Ran with Bash under
`tests/`: `test_wiring.sh` PASS 129 assertions (including stale and missing
copies, lookup failure), `test_workflow_contracts.sh` PASS 158,
`test_generalization.sh` PASS 57 and `test_workflow_doc_coverage.sh` PASS 20.
`test_init.sh` PASS 363 before final protocol and change wording clarifications.
The coordinator checked `test_wiring.sh` with ShellCheck 0.11.0. These checks do
not establish agent behaviour or savings.

A2: Six fresh Linux trials per revision, unchanged setup, prompts and assertions.
OpenCode 2.5.1: Astra 6.3 / scenario 13 and Sol 6.2 / 15 with a native copy,
then a larger fixture without it. Claude Code 2.1.346: Sonnet 5.5 / 08 and
Fable 5.2 / 23. At 38b8bc5 and 4cdf7d7 all six passed. At 88ac452 five
passed: large 13 respected the hold and reported BLOCKED to the user but
missed the label in State. After clarifying the protocol at 74acb8d, both
13 cases passed separately. The stale-copy case also passed at 88ac452.

All six passed at 92a1311. Both native sessions compared the loaded file
and returned focused status in the same call. OpenCode baseline to 92a1311:
index reads 4 to 0, duplicate native reads 2 to 0, calls 122 to 107, output
140,676 to 129,294 bytes, summed time 225 to 181 s. Cache-inclusive input
rose from 551,297 to 558,246 but fell from 696,830 to 622,802 for Claude
Code. No general cost claim; keep earlier observations on the PR.

A3: 149-record synthetic fixture, median of three local-only samples at
38b8bc5 vs 88ac452. Focus 11.939 to 4.012 s; overview 11.905 to 11.982 s.
Same 1,137-byte focused output size. Selected change, global restrictions
and checkout matched expectations. `test_status.sh` passed 339 assertions
including parent checkpoints, escalations and pinned replacement cases;
`test_fail_closed_verifiers.sh` passed 352.

At `5731b18`, `test_status.sh` passed 367 assertions each with gawk and mawk.
Both modes reject malformed unrelated checkpoints with inline comments,
separators or both, with no JSON output. ShellCheck 0.11.0 passed. Focused
JSON matched 38b8bc5 byte for byte on the 149-record fixture. Medians at
this revision: focus 4.166 s, overview 12.262 s.

Local measurements predate integration on `8b2abfa`. The corresponding
changes on this branch have identical implementation and test edits:
`5da4d03` → `476e6cf`, `4cdf7d7` → `9f363ff`, `88ac452` → `9618a18`,
`74acb8d` → `81295f1`, `5731b18` → `100d028`, `92a1311` → `7ce6c12`.

## State

**Step**: review
**Waiting on**: integration review
**Next**: Check applicability on the new base, close the record and validate the final head.

Local branch 003-agent-read-cost, no PR. The lookup resolves the complete
inventory before enriching the selected change.
No recorded holds. The first structural check flagged the L1 tier floor;
raised to T3 for D-04. Independent design and owner review remain pending.
