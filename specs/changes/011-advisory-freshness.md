# Change: Authenticate the advisory gate’s final reads (#356)

**Opened**: 2026-12-17
**Parts**: P6
**Journeys**: J-06
**Tier**: T3
**Parent**: none

## Intent

Review and verification have independently lost evidence to HTTP 403 on
anonymous final reads. Use the runner’s read-only identity for those reads.
The cause of earlier refusals is unknown.

## Spec edits

| Level | ID | Edit | Note |
|-------|----|------|------|
| L2 | P6 | Advisory freshness | #356 |

## Bounds

- C-01, C-02: hold: source-only; local checks stay offline.
- C-03: holds: trusted policy evaluates; the candidate installer stays isolated.
- N-01, N-02, N-03: hold: report observations, never publish approval.
- Q-01, Q-02, Q-03: hold: reuse the existing GitHub reader and reason codes.

## Approach

Limit reads to the live PR and main in trusted evaluators. A missing token,
failed read or moving subject leaves no verdict. Activation remains separate.

## Tasks

## Checks

T001 and T002 delivered. Linux fixtures use synthetic HTTP responses; hosted
effects can only be observed after main starts running the changed workflow.
Optional Docker smoke first refused missing fixture access. Supplied a synthetic
verifier identity and confirmed the candidate cannot see it.

## Acceptance

| Item | Proves | Check | Attempts | Result |
|------|--------|-------|----------|--------|
| A1 | P6.I-01 | test_source_gate_shadow.sh: 58 assertions including Docker, 51 Python cases | 2 | PASS |
| A2 | P6.I-01 | Strict source doctor and test_doc_links.sh (193 assertions) | 1 | PASS |

## State

**Step**: review
**Waiting on**: none
**Next**: Independent review and exact-head checks.
**Authority**: Standing issue delivery; advisory only.
