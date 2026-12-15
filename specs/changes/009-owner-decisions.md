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
| L0 | Q-01 | Lead with the decision and link details | Owner, 2026-12-15: “we don't want to have bloat text anywhere but for those it is especially important.” |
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

No implementation tasks remaining.

## Checks

Linux, 7e809fc: the one-off goes to a brief, the recurring choice to the
booking trial, and verified approvals to live review or protection. The owner
summaries use 165 and 200 words before procedure detail, excluding link targets.
The timing example assumes simultaneous starts; no throughput claim.

All 175 local links including 65 fragments in ten entry/reference files
resolved. Spec audit passed 183 links and 50 fragments. Strict doctor passed
after tightening the product summary. README 437 → 178 lines; doc links 193,
catalog 41 and workflow contracts 158 assertions passed.

Parsed the YAML and ran its commands locally on 3.13.0 copy consumer 6fd7736
without a submodule checkout. Both booking tests, adoption and doctor passed
with scaffold advisories. Separate controls caught a lost booking, edited
workflow, missing pin and duplicate requirement ID. Duplicate tier declarations
belong to review, not this feedback check. No hosted example or uptake claim.

## Acceptance

| Item | Proves | Check | Attempts | Result |
|------|--------|-------|----------|--------|
| A1 | R-13, P4.B-05 | Owner scenarios and links above | 0 | PASS |
| A2 | R-10, R-11 | Choices, effort and evidence boundaries above | 0 | PASS |
| A3 | R-04, R-12 | Example success and refusal cases above | 0 | PASS |
| A4 | Q-01, R-13 | README, summary budgets and catalog above | 1 | PASS |

## State

**Step**: review
**Waiting on**: independent review
**Next**: Check the closing tree and validate before the draft PR.
**Authority**: Owner request 2026-12-15 and standing delivery policy. Documentation only.
