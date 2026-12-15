# Change: Help owners choose whether to adopt Product-Kit and how much review and CI to add (#436)

**Opened**: 2026-12-15

**Parts**: P4, P3, P5, P6, P7

**Journeys**: J-04, J-06

**Tier**: T3

**Parent**: none

## Intent

An owner can decide whether to adopt, decline or try the kit, then choose
the smallest useful review and CI setup without reading the operator manual.

## Spec edits

| Level | ID | Edit | Note |
|-------|----|------|------|
| L0 | J-04, R-13 | Include the decision before setup | Owner, 2026-12-15: “this should be also part of spec to understand the project and when to and when not to adopt and what it provides” |
| L1 | P4 | Connect the decision to adoption and the capability map | Keep settings and procedures in their own references |
| L2 | P4.B-05 | Explain fit, costs and alternatives | No new install mode |

## Bounds

- C-01, C-02: hold: public examples only, local work stays a complete option.
- C-03: holds: separate proposed feedback from protected checks and owner authority.
- N-01, N-02, N-03: hold: link details, keep application CI, measure value separately.
- Q-01, Q-02, Q-03: hold: short summaries with direct routes, explicit example assumptions.

## Approach

Start with an owner decision in the adoption journey. Link a separate operating
choice to the current reference and show an illustrative consumer workflow.

## Tasks

- [ ] T001 Explain outcomes, commitment, alternatives and a reversible trial; owner walkthrough.
- [ ] T002 Compare review and CI options with costs, setup and limits; depends on T001; scenario and link checks.
- [ ] T003 Demonstrate separate application and project checks; depends on T002; local example exercise.
- [ ] T004 Shorten the introduction and consolidate the command list; depends on T001; navigation and catalog checks.

## Checks

Trace a one-off, a recurring cross-part choice and a hosted team to their
decisions. Verify links, anchors, budgets and example commands in a disposable
consumer. Compare timing arithmetic without predicting uptake or speed.

## Acceptance

| Item | Proves | Check | Attempts | Result |
|------|--------|-------|----------|--------|
| A1 | R-13, P4.B-05 | Owner scenarios and links | 0 | NOT_RUN |
| A2 | R-10, R-11 | Profiles, effort and evidence boundaries | 0 | NOT_RUN |
| A3 | R-04, R-12 | Example success and refusal cases | 0 | NOT_RUN |
| A4 | Q-01, R-13 | README length, routes and command catalog | 0 | NOT_RUN |

## State

**Step**: delivery
**Waiting on**: none
**Next**: Write the decision paths and exercise them.
**Authority**: Owner request 2026-12-15 and standing delivery policy. Documentation only.
