# Change: Make Product-Kit delegate routine work to tools and product judgment to agents

**Opened**: 2026-12-14

**Parts**: P1, P2, P3, P4

**Journeys**: J-01, J-02, J-03, J-04

**Tags**:

**Tier**: T3

**Parent**: none

## Intent

For #420, let a capable agent decide how to reach a bounded outcome without making
it reconstruct facts or follow a script for every conversation. Owner direction,
2026-12-14: “if it is deterministic step it should be offloaded to skill”.

## Spec edits

| Level | ID | Edit | Note |
|-------|----|------|------|
| L1 | D-04 | Separate computation from judgment | Prefer local tools and optional skills |

## Bounds

- C-01: holds: generic guidance, project-owned policy and prompts.
- C-02: holds: local status and playbooks work without a service.
- C-03: holds: observations and suggestions confer no authority.
- N-01, N-02, N-03: hold: keep execution details in tests and review; deeper value is for the owner.
- Q-01, Q-02, Q-03: hold: reduce routine context, use portable tools and check handoff behaviour.

## Approach

Start from #421 at `fbb6a79` and D-04. Use one contract across harnesses, focused
status to support resumption and mechanical verification of review evidence pairs.
Compare the same requests against both versions and identify missing observations.

## Tasks

- [ ] T001 Shorter instructions retain owner, evidence and recovery boundaries; workflow contracts
- [ ] T002 A fresh agent can locate a change and see outstanding restrictions; status scenarios
- [ ] T003 Characterize agent behaviour and context cost; paired trials

## Checks

Compare installed outputs, refusal paths and applicable context. Keep observations
from real models separate from scripted checks and from claims about user outcomes.

## Acceptance

<!-- Result: NOT_RUN, PASS, FAIL, BLOCKED or NOT_APPLICABLE; evidence in Check or below. -->

| Item | Proves | Check | Attempts | Result |
|------|--------|-------|----------|--------|
| A1 | R-02, R-04 | Workflow, prompt and facts contracts | 0 | NOT_RUN |
| A2 | R-03 | Focused status, ambiguity, sibling and parent checks | 0 | NOT_RUN |
| A3 | Q-03 | Paired agent trials and context comparison | 0 | NOT_RUN |

## State

**Step**: building
**Waiting on**: nothing
**Next**: Exercise the resume skill against installed fixtures and compare agent responses.

This first source change tests the owner's tool and judgment split in #420.
**Authority**: Owner requested this direction and authorized coordination, publication and
integration after independent review and CI. No release requested. No holds recorded.
<!-- Set Step to specified for a spec-only PR that leaves delivery tasks open (workflows/change.md). -->
<!-- For a T3 spec record newly delegating delivery: **Feature status**: pending -->
<!-- Outcome checkpoint format: .prdkit/scripts/bash/outcome-checkpoint.md -->
<!-- Verdicts live in publisher-authored PR reviews, never in this record (workflows/review.md). -->
