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

- [ ] T001 Route explicit work directly and reuse only current guidance; A1.
- [ ] T002 Compare correct handoffs and total effort on representative and larger work; depends on T001; A2.
- [ ] T003 Reduce focused lookup time without losing relevant context or restrictions; A3.

## Checks

Existing R-02, R-03, R-04 and R-05 still apply. Exercise identical, stale
and unavailable copies. Preserve checkout restrictions, owner stops, outcome
accounting, verification-only Tasks and evidence requirements.

## Acceptance

| Item | Proves | Check | Attempts | Result |
|------|--------|-------|----------|--------|
| A1 | R-03, R-05 | Direct workflow wiring, local resume comparison and workflow contracts (below) | 1 | PASS |
| A2 | Q-03, R-02, R-03, R-04 | Paired real-agent trials and larger-workload evaluation: fewer duplicate reads, total effort and correct outcomes | 0 | NOT_RUN |
| A3 | Q-03, R-03 | Large local lookup: compare elapsed time, output size and fidelity to overview including outcome, restrictions and matching checkouts | 0 | NOT_RUN |

A1: Linux, Bash 5.2.21, routing changes committed as 5da4d03. Ran with Bash under
`tests/`: `test_wiring.sh` PASS 129 assertions (including stale and missing
copies, lookup failure), `test_workflow_contracts.sh` PASS 158,
`test_generalization.sh` PASS 57 and `test_workflow_doc_coverage.sh` PASS 20.
`test_init.sh` PASS 363 before final protocol and change wording clarifications.
ShellCheck unavailable. These checks do not establish agent behaviour or savings.

## State

**Step**: building
**Waiting on**: coordinator trials and focused lookup work
**Next**: Reconcile lookup changes, then compare baseline and candidate for A2 and A3.

LOCAL_ONLY on 003-agent-read-cost, no PR. The maker assignment permits local edits,
targeted checks and commits here only. No network, publication, close or other
checkouts. Coordinator runs A2 and reconciles the separate lookup work for A3.
No recorded holds. The first structural check flagged the L1 tier floor;
raised to T3 for D-04. Independent design and owner review remain pending.
