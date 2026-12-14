# Change: Clarify the consumer product, its parts, customer problems and direction (#428)

**Opened**: 2026-12-14

**Parts**: P1, P1.1, P2, P3, P4, P5, P6, P7

**Journeys**: J-01, J-02, J-03, J-04, J-05, J-06

**Tags**:

**Tier**: T3

**Parent**: none

## Intent

Help a software team explain the product it is building and decide what belongs next.
At `82ee710` the kit's own spec describes collaboration and delivery in more detail
than the product understanding those workflows should preserve.

## Spec edits

| Level | ID | Edit | Note |
|-------|----|------|------|
| L0 | J-01, J-02, J-03, R-01, R-07, R-08 | Center the customer's problem, the solution and its direction | Explain existing supported use; keep hypotheses |
| L1 | P1, P2, P3, P4 | Link responsibilities to journeys and show interactions | Clarify existing responsibilities |
| L2 | P1, P2, P3, P4 | Describe part guarantees and failure meanings | Cite existing contracts and checks |
| L0 | J-04, J-05, J-06, R-09, R-10, R-11, R-12 | Explain design, customization, compliance and hosted integration | Existing capabilities only |
| L1 | P1.1, P5, P6, P7 | Map design, GitHub, CI, settings and supporting workflows | Include local and linked projects |
| L2 | P1.1, P5, P6, P7 | Describe inputs, guarantees and limits | Link to detailed setup and proof |
| Test | R-06 | Check actual part IDs including children separately from owned behaviours and invariants | Keep source verification meaningful |

Source: owner, 2026-12-14, product direction clarification for #428:
“Core feature is that it helps to clarify and keep spec about what consumer product is, what parts it has, how it solves customer issues and what are intentions behind it. Which direction is consumer project supposed to go with.”

Owner scope extension, 2026-12-14, same conversation:
“I think we are also missing github adapter intergration, workflows and CI and compliance parts, settings coverage, design part - we want to fully cover product-kit capabilities in the spec otherwise we are missing what it is good for”

## Bounds

- C-01: holds: use a fictional example and keep kit-specific intent in source.
- C-02, C-03: hold: keep optional hosting and independent authority explicit.
- N-01, N-02, N-03: hold: explain durable promises, not code internals, a second
  work ledger or an automatic decision about product value.
- Q-01, Q-03: hold: short summaries link to details and illustrate a decision.
- Others in scope: hold.

## Approach

Trace a booking decision across the levels in `workflows/spec.md`. Map existing
workflows, settings and project checks without changing the consumer format.
Distinguish local review, hosted enforcement and Product-Kit's CI.

## Tasks

- [ ] T001 State the product purpose and demonstrate a decision; owner direction; A1
- [ ] T002 Trace the supporting parts and their limits; T001; A2
- [ ] T003 Map all supported operations and settings to decisions and guarantees; T002; A3
- [ ] T004 Explain review, compliance and delivery across operating modes; T003; A4
- [ ] T005 Correct code references and distinguish part maturity from owned obligations; T002; A5

## Checks

Read both directions from problem to solution; distinguish purpose from operating
policy. Check linked details against existing workflows, strict doctor and bounds.

## Acceptance

| Item | Proves | Check | Attempts | Result |
|------|--------|-------|----------|--------|
| A1 | R-01, R-07, R-08 | Walk from a customer's problem to a promise, its parts and a choice between alternatives; identify what could change the choice | 1 | PASS |
| A2 | Q-01, R-03, R-04, R-05, R-06 | Trace the kit's own parts back to journeys, check interfaces and limits against source; strict doctor and bounds | 1 | PASS |
| A3 | R-07, R-09, R-10 | Reconcile commands, playbooks, templates, configuration and design with the linked spec; recheck A1/A2 on the expanded scope | 2 | PASS |
| A4 | R-04, R-11, R-12 | Trace a compliant and a conflicting change across local, hosted and linked delivery; check adapter, CI and workflow coverage against source | 2 | PASS |
| A5 | R-06, Q-01 | Verify code paths and maturity in a standalone clone and check each live part obligation has an owner | 1 | PASS |

Local Linux, `62debd47d29e73933a36058a316ec2205d12098e`, spec walkthrough:

- A1: a calendar offer alone cannot secure a replacement. Preserve the booking
  until confirmation; continued customer calls would shift attention to clarity.
- A2: `dev read-spec --section` resolved R-07 and P1.B-02. Checked P1 planning,
  P2 closure, P3 base comparison and P4 ownership against playbooks and tests.
  Strict doctor passed (75/80 and 96/100). Bounds: 4 journeys, 4 parts, 9 limits.

Pre-fix Linux `be67fda731e4dc0105ccc1d444ba9cd2d81f9202`: 75/76 suites passed.
A5 failed standalone doctor (11 file-relative paths masked in the worktree)
and maturity (12 obligations treated as parts; see `workflows/spec.md`).
Linux `4905e321047a55285739c08bb0e33c17b2de2554`: `bash tests/test_self_host.sh`
passed 91 assertions including standalone doctor, child part maturity and ownership.
Initial A4 inventory caught a wrong dispatch citation; see `tests/test_review_lenses.sh`.

Expanded review inputs: Linux `d56c1f1821d082b446093b00f9ffd80f307037e3`.

- A3: compared the map with 9 commands and 14 playbooks, grouped 28 templates
  and checked 19 optional configuration keys against P7. The booking walkthrough
  still rules out cancel-first. J-05 and P1.1 distinguish confirmed from offered
  in the design; P1 connects observed confusion back to direction. Verified 168
  local links (46 anchors) and 29 distinct suite paths in the current spec.
  Strict doctor passed; product and architecture summaries use 78/80 and 98/100
  reading lines. Bounds include 8 parts, 6 journeys and all 9 global bounds.
- A4: mapped 19 GitHub-only helpers, 3 consumer recipes and 5 source workflows.
  J-06: losing the old booking breaks intent despite a green build. Local structure
  cannot prove approval. Missing hosted results block the claim; external records
  cannot replace receiving review. Walkthrough only, not a live pilot.

Independent review of `2d7c553` identified an A3 gap: the configuration template
inventory missed a separate policy for protected paths and lead identity. A4 also
needed a qualification about eligible objections.

Linux `b6da50434de7067ab09742130133b47017e91ddf`, corrective round 1:

- A3: checked P7 against `scripts/review_merge.py`, its policy cases and the
  three JSON policies referenced by the installer’s helpers. Verification can use
  built-in paths alone. Creating a merge requires explicit identity. Inventory
  passed again with 170 local links including 48 anchors; strict doctor and
  bounds passed with the same scope.
- A4: P5 now distinguishes eligible objections. Compared `tests/test_review_gate.sh`
  with the account filter in `scripts/github-reviews-lib.sh`: author and unlisted
  objections do not block T0, but an eligible reviewer’s unresolved one does.

## State

**Step**: review
**Waiting on**: independent review of expanded scope
**Next**: Close after review, check the final range and publish a draft for #428.
**Branch**: 005-product-direction; no PR yet. Owner direction for the spec;
standing coordination for validation and draft publication. Maintainer integration only.
No holds. All five items passed. First corrective review round pending.
