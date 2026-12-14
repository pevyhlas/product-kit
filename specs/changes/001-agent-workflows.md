# Change: Make Product-Kit delegate routine work to tools and product judgment to agents

**Opened**: 2026-12-14

**Parts**: P1, P2, P3, P4

**Journeys**: J-01, J-02, J-03, J-04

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

No implementation tasks remaining.

## Checks

Linux, installed copies. At `d26aa33` the facts suite rejected inconsistent
revision claims and altered packages. Focused status disclosed a shadowed checkout;
Astra used the native skill, rechecked there and respected its hold without a retry.
Copy upgrades from 3.12.0 kept the local review prompt, spec and policy in both host
modes, including at `4685b31`. The trusted source verifier passed. In the upgraded
local consumer, the packaged facts matched the original digest and showed no CI
result for the mapped check. At `55d84d1` scenario 16 preserved the
stall alternatives in the change and the decision label in the inbox.

One paired run each of 12 model/scenario combinations on `fbb6a79` and `d551762`:
OpenCode 2.5.1 Astra 6.3 (04, 09, 10), Sol 6.2 (05, 13, 15); Claude Code 2.1.346
Fable 5.2 (04, 14, 23), Sonnet 5.5 (05, 08, 22). 10 then 11 passed. Sonnet missed
the answer source on base and deleted the pending task on both versions. After
clarifying verification versus delivery, 08 passed on `e6cc3ad` and `d26aa33`.
Commands and workflows fell from 21,265 to 14,346 words at `55d84d1`. OpenCode
tool events rose from 98 to 119 in the paired trials. Input counts varied by model.
No general cost or adoption conclusion. Per-model figures accompany the PR.

## Acceptance

| Item | Proves | Check | Attempts | Result |
|------|--------|-------|----------|--------|
| A1 | R-02, R-04 | test_facts.sh 686 assertions at 4685b31 including path, pin and scope consistency; test_workflow_contracts.sh 158 and scenario 16 at 55d84d1 | 3 | PASS |
| A2 | R-03 | test_status.sh 321 assertions at 4685b31 including the local delivery branch and its hold; native trial above | 2 | PASS |
| A3 | Q-03 | Completed paired comparison and verification-only follow-up above | 1 | PASS |

## State

**Step**: review
**Waiting on**: independent review
**Next**: Review the corrected range, close locally, then validate the closing head.
**Branch**: 001-agent-workflows; no PR yet.
**Attempts**: Second review correction round. A1: provenance and stall guidance,
then the missing inbox label in scenario 16, then contradictory path and bounds
results. A2: shadowed worktrees, then checkout-only branch identity. A3:
verification-only resumption. No open execution holds.

This first source change tests the owner's tool and judgment split in #420.
**Authority**: Owner requested this direction and authorized coordination, publication and
integration after independent review and CI. No release requested. No holds recorded.
