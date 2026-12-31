# P6 CI and compliance

**What it is**: Local checks, optional CI gates and workflow recipes · **Maturity**: hypothesis
**Code**: `scripts/doctor.sh`, `scripts/check-review.sh`, `scripts/evidence-scope.sh`, `scripts/review_workflow.py`, `examples/`

## Why it exists

Teams need an answer to *which project rules does this change satisfy, and what
is still unproved?* A well-formed spec can describe the wrong product. A passing
build can omit an important case. Compliance here concerns the project’s own
promises and policies. Product-Kit does not certify external standards.

## Components

### Local checks

- **P6.B-01 Explain drift**: [doctor](../../workflows/doctor.md) checks installation,
  IDs, links, traceability, reading budgets, change history and project settings.
  Its optional inventory reports nested change documents separately from
  top-level records and their budget baseline.
  Missing, unpinned or drifted binding policies fail even without strict mode.
  A project can inspect a single checkout, compare inventory and configuration,
  or use a [reading budget baseline](../../docs/ci-gates.md#reading-budget-baseline)
  to block new excess without first fixing every old overage. Strict mode makes
  advisories fail; information stays informational. Test: `tests/test_doctor.sh`
  and `tests/test_diagnostics_inventory.sh`.
- **P6.B-02 Select proportionate checks**: [changed-record checks](../../docs/ci-gates.md#check-changed-records)
  can flag stale task or review detail in the change under review. The
  [adoption gate](../../docs/ci-gates.md#adoption-gate--check-adoptionsh) checks
  the installation. Neither substitutes for the project’s own tests.
  Test: `tests/test_record_signals.sh` and `tests/test_adoption_gate.sh`.
- **P6.B-04 Find shared proof**: the optional [scope comparison](../../docs/evidence-scope.md)
  groups obligations by control. Unknown scope, a different revision or policy,
  and missing or stale references stay visible. A match invites inspection;
  it cannot prove the obligation. Test: `tests/test_evidence_scope.sh`.
- **P6.B-05 Identify checks to repeat**: [acceptance evidence](../../docs/evidence-scope.md#which-checks-need-repeating)
  distinguishes observations on the candidate from older results with changed,
  unchanged or unknown inputs. Failed inspections, inconclusive runs and missing
  human trials remain visible even when automation passes.
  Test: `tests/test_evidence_freshness.sh`.
- **P6.I-01 Report the actual authority**: a local structural result checks the
  record and applicable policy. A GitHub preview lacks live approval. Only a
  successful live evaluation can report host-verified review. Enforced by:
  `tests/test_check_review.sh` and `tests/test_host_modes.sh`.

### Consumer CI

- **P6.B-03 Identify required results**: branch rules can require checks on every
  PR. The review gate also evaluates trusted [path-based checks](../../docs/ci-gates.md#path-conditional-check-runs)
  for the actual diff. A changed route can require a booking test; it cannot prove
  the test exercised the right failure. Test: `tests/test_review_gate.sh`.
- **P6.I-02 Verify who produced a result**: an App and check name alone do not
  identify a workflow. Where [producer verification](../../docs/ci-gates.md#verify-the-producer-for-a-reviewed-head-or-group)
  applies, match the declared source, job, event and attempt to the PR or group.
  Ambiguous or missing evidence cannot pass. Enforced by: `tests/test_pr_review.sh`
  and `tests/test_pr_review_queue.sh` for launcher behaviour; protected pilot for host binding.

The [review recipe](../../examples/prdkit-review.yml) runs separately from
application CI. The project must register and verify a protected, pinned workflow.
Installing the adapter alone does not enforce anything on GitHub.
After a review changes, refresh the required review verdict on the same head.
The optional [signal](../../examples/prdkit-review-signal.yml) and
[refresh worker](../../examples/prdkit-review-refresh.yml) need a protected pilot.
The owner still verifies a fresh successful attempt immediately before landing
under the [required-workflow procedure](../../docs/ci-gates.md#refresh-the-required-verdict).

### Product-Kit’s own workflows

These are source-repository responsibilities, not installed consumer jobs.

| Workflow | Question answered |
|----------|-------------------|
| [Linux CI](../../.github/workflows/ci.yml) | Did the latest run, including any PR edit, report `test` from both shards, lint and compatibility checks? |
| [macOS CI](../../.github/workflows/ci-macos.yml) | Do portable helpers work natively? A qualifying Markdown-only PR can pass by classification without native execution. |
| [Regression replay](../../.github/workflows/replay.yml) | How do changed suites behave on the base and head? No changed suites means no regression experiment. |
| [Shadow source gate](../../.github/workflows/source-gate-shadow.yml) | What review applies, and does the candidate install? Each advisory result needs its own [live recheck](../../docs/self-hosting.md#freshness-and-recovery). |
| [Release](../../.github/workflows/release.yml) | Is this exact main revision eligible for publication after CI and release planning? |

## Interfaces

[P7](p7-settings.md) identifies checks and policy. [P5](p5-github.md) obtains host
evidence. The project runs its builds, tests, deployments and product-specific
checks. [P3](p3-review.md) compares their actual coverage with the promises.
Owner holds remain in force until explicitly lifted; a waiver applies only to its
named check, scope and term. See [authority](../../workflows/protocol.md#authority).

## Failure

An uncollected result is unknown. A failed required check blocks delivery.
Report a broken promise even when CI is green. See the
[missing-slot case](../product/journeys/j-06-compliance.md).

## Left open

Choose which optional advisories to enforce and where project-specific tests run,
within the adopted policy. Existing required checks remain binding.
