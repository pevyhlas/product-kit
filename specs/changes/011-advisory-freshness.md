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

- [ ] T001 Bind both reads to the job identity; test refusal and isolation.
- [ ] T002 Explain the authority, residual failure modes and recovery.

## Checks

## Acceptance

| Item | Proves | Check | Attempts | Result |
|------|--------|-------|----------|--------|
| A1 | P6.I-01 | API, movement, token and workflow fixtures | 0 | NOT_RUN |
| A2 | P6.I-01 | Source scope and recovery guide | 0 | NOT_RUN |

## State

**Step**: delivery
**Waiting on**: none
**Next**: Verify the final reads and installer boundary.
**Authority**: Standing issue delivery; advisory only.
