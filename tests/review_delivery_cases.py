"""Replay the refresh and direct landing operations without GitHub or wall-clock waits."""

from copy import deepcopy
from contextlib import redirect_stderr, redirect_stdout
from io import StringIO
import json
import os
from pathlib import Path
import subprocess
import sys
import tempfile
import unittest
from unittest.mock import Mock, patch

sys.path.insert(0, str(Path(__file__).absolute().parent))
import review_onboarding_cases as fixtures

if __name__ == "__main__":
    fixtures.ROOT, fixtures.BASH = Path(sys.argv.pop(1)).resolve(), sys.argv.pop(1)

sys.path.insert(0, str(fixtures.ROOT / "scripts"))
import review_delivery
from review_delivery import Delivery, WRITE_BUDGET, refresh, land
from review_onboarding import onboarding_declaration
from review_onboarding_github import GhTransport, Unverifiable, project_protection


ROOT, BASH = fixtures.ROOT, fixtures.BASH
REPO, BRANCH, RULES = fixtures.REPO, fixtures.BRANCH, fixtures.RULES
PULL = f"{REPO}/pulls/7"
RUNS = f"{REPO}/actions/runs"
MERGE = PULL + "/merge"
RERUN = RUNS + "/45/rerun"
HEAD, TIP, NEXT, SQUASH = ("1a" * 20, "2b" * 20, "3c" * 20, "4d" * 20)
PAST = "2026-12-13T09:59:59Z"
OPENED = "2026-12-13T10:00:00Z"
WHEN = "2026-12-13T10:00:02Z"
OLDER = "2026-12-13T10:00:01Z"
LATER = "2026-12-13T10:00:03Z"


class Host:
    def __init__(self):
        declaration, checks = onboarding_declaration((fixtures.FIXTURES / "declaration-v2.json").read_bytes(),
                                                     hosted=True, require_v2=True)
        desired = declaration["github"]
        desired.update(target="refs/heads/release/main", expected_bypass_actors=[])
        repo_id = desired["repository_id"]
        self.plan = dict(repo="example/project", branch="release/main", policy_sha=TIP,
                         required_checks=checks, conditional_checks={"checks": dict(checks)})
        self.plan.update(project_protection(declaration, self.plan["repo"], self.plan["branch"], checks))
        pin = desired["recorded_review"]
        self.path = pin["path"]
        self.file_url = f"https://github.com/Example/Project/blob/{pin['sha']}/{self.path}"
        self.snapshot = deepcopy(fixtures.BASE)
        self.snapshot["repository"]["id"] = repo_id
        self.snapshot["branch"]["commit"]["sha"] = TIP
        self.rules = fixtures.v2_rules(declaration, repo_id)
        self.pin_reads = {path: reply for _, path, reply in fixtures.pin_reads(REPO, pin["path"], pin["sha"])}
        repo = {"id": repo_id, "full_name": "Example/Project"}
        self.pull = dict(id=79, number=7, state="open", merged=False, merged_at=None, draft=False,
                         created_at=OPENED,
                         head=dict(sha=HEAD, ref="feature", repo=repo),
                         base=dict(sha=TIP, ref="release/main", repo=repo),
                         title="Review title", body="First line\n\n`body`")
        # The recorded target tip is intentionally older than the live tip after an advance.
        association = {key: deepcopy(self.pull[key]) for key in ("id", "number", "head", "base")}
        run = dict(event="pull_request", repository=repo, head_repository=repo, head_sha=HEAD,
                   head_branch="feature", pull_requests=[association], status="completed", conclusion="success",
                   id=45, node_id="WFR_45", workflow_id=88, run_attempt=1, run_number=3,
                   created_at=OLDER, run_started_at=OLDER)
        build = dict(run, id=44, node_id="WFR_44", workflow_id=87)
        self.runs = [run, build]
        self.signal = dict(run, id=46, node_id="WFR_46", workflow_id=89, event="pull_request_review",
                           created_at=WHEN, path=".github/workflows/prdkit-review-signal.yml")
        self.graph_pr = dict(number=7, headRefOid=HEAD, baseRefName="release/main", createdAt=OPENED,
                             timelineItems=dict(nodes=[], pageInfo=dict(hasNextPage=False, hasPreviousPage=False)))
        self.calls = []
        self.read_hook = lambda method, path: None
        self.rerun_reply_lost = False
        self.rerun_recorded = False
        self.rerun_response = 201
        self.rerun_message = ""
        self.job_attempt = None
        self.merge_response = 200
        self.merge_recorded = True
        self.parents = [TIP]
        self.merge_message = "A required check is pending"

    def load(self, moved=False):
        assert not moved, "use the worker fixture to exercise a protected ref refresh"
        return Delivery(deepcopy(self.plan), self)

    def advance(self):
        self.snapshot["branch"]["commit"]["sha"] = NEXT
        self.plan["policy_sha"] = NEXT

    def __call__(self, method, path, payload=None):
        data = json.loads(payload) if payload is not None else None
        self.calls.append((method, path, data))
        self.read_hook(method, path)
        status = 200
        document = None
        if path == PULL:
            document = self.pull
        elif path == f"{RUNS}/46":
            document = self.signal
        elif path == f"{RUNS}?event=pull_request&head_sha={HEAD}&per_page=30":
            document = dict(total_count=len(self.runs), workflow_runs=self.runs)
        elif method == "POST" and path == "/graphql":
            assert data["query"].startswith("query RunFiles")
            assert "id resourcePath createdAt runAttempt" in data["query"]
            assert "number headRefOid baseRefName createdAt" in data["query"]
            assert "timelineItems(itemTypes: [BASE_REF_CHANGED_EVENT], first: 1)" in data["query"]
            assert "totalCount" not in data["query"]
            assert dict(data["variables"], ids=[]) == dict(ids=[], owner="example", name="project", number=7)
            rows = {row["node_id"]: row for row in self.runs}
            nodes = [
                dict(id=node_id, runAttempt=rows[node_id]["run_attempt"],
                     createdAt=rows[node_id].get("graph_created_at", rows[node_id].get("created_at")),
                     resourcePath=f"/Example/Project/actions/runs/{rows[node_id]['id']}",
                     file=dict(path=self.path if node_id != "WFR_44" else ".github/workflows/ci.yml",
                               repositoryFileUrl=rows[node_id].get("file_url", self.file_url)))
                for node_id in data["variables"]["ids"]]
            document = {"data": dict(nodes=nodes, repository=dict(nameWithOwner="Example/Project",
                                                                 pullRequest=self.graph_pr))}
        elif path.endswith("/jobs?per_page=2"):
            attempt = int(path.split("/")[-2])
            document = dict(total_count=1, jobs=[dict(run_id=45, run_attempt=self.job_attempt or attempt, name="review",
                                                     started_at=LATER, status="completed",
                                                     conclusion=self.runs[0]["conclusion"])])
        elif method == "POST" and path == RERUN:
            if self.rerun_recorded:
                self.runs[0].update(run_attempt=self.runs[0]["run_attempt"] + 1, run_started_at=LATER)
            if self.rerun_reply_lost:
                raise Unverifiable(path, "reply lost")
            status, document = self.rerun_response, {"message": self.rerun_message}
        elif method == "PUT" and path == MERGE:
            if self.merge_recorded:
                self.pull.update(state="closed", merged=True, merged_at=LATER, merge_commit_sha=SQUASH)
            if self.merge_response is None:
                raise Unverifiable(path, "reply lost")
            status, document = self.merge_response, {"sha": SQUASH, "message": self.merge_message}
        elif path == f"{REPO}/git/commits/{SQUASH}":
            document = dict(sha=SQUASH, parents=[{"sha": parent} for parent in self.parents])
        elif path in self.pin_reads:
            return self.pin_reads[path]
        else:
            snapshot = {p: result for _, p, result in fixtures.setup(self.snapshot, classic=False) +
                        fixtures.v2_tail(self.rules)}
            if path in snapshot:
                return snapshot[path]
            raise AssertionError(f"unrecognized request: {method} {path}")
        return fixtures.response(path, document, status=status)[-1]

    def wake(self):
        return deepcopy(self.signal)


class ReviewDelivery(unittest.TestCase):
    def setUp(self):
        self.enterContext(patch("review_onboarding_github.observed_at", return_value=fixtures.OBSERVED_AT))

    def assert_writes(self, host, review=0, merge=0):
        writes = [(method, path) for method, path, _ in host.calls if method != "GET" and path != "/graphql"]
        self.assertEqual(writes, [("POST", RERUN)] * review + [("PUT", MERGE)] * merge)

    def run_worker(self, host, wake, fetch_ok=True):
        stdout, stderr, fetches = StringIO(), StringIO(), []
        with tempfile.TemporaryDirectory() as work:
            event = Path(work) / "event.json"
            event.write_text(json.dumps(wake))
            env = dict(GITHUB_EVENT_NAME="workflow_run", GITHUB_REPOSITORY="Example/Project",
                       GITHUB_REF="refs/heads/release/main", GITHUB_EVENT_PATH=str(event), GH_TOKEN="fixture-token")
            reader = Mock(root=work, work=Path(work))
            tracking = "refs/remotes/origin/release/main"
            reader.select.side_effect = lambda _: ("github", tracking, host.plan["policy_sha"])
            reader.repo.return_value = "example/project"

            def fetch(argv, **kwargs):
                self.assertEqual(host.plan["policy_sha"], TIP)
                self.assertEqual(argv[argv.index("fetch") + 1:], [
                    "--quiet", "--depth=1", "--no-tags", "--no-recurse-submodules", "--no-auto-maintenance",
                    "--no-write-fetch-head", "--refmap=", "--", "https://github.com/example/project.git",
                    f"+refs/heads/release/main:{tracking}",
                ])
                self.assertIn("http.followRedirects=false", argv)
                self.assertIn(f"core.hooksPath={os.devnull}", argv)
                self.assertIn("credential.helper=", argv)
                self.assertNotIn("fixture-token", " ".join(argv))
                self.assertEqual(kwargs["timeout"], 15)
                self.assertEqual(kwargs["env"]["GIT_ALLOW_PROTOCOL"], "https")
                self.assertEqual(kwargs["env"]["GIT_CONFIG_KEY_0"], "http.https://github.com/.extraheader")
                self.assertIn("Authorization: Basic ", kwargs["env"]["GIT_CONFIG_VALUE_0"])
                self.assertEqual(kwargs["stderr"], subprocess.DEVNULL)
                fetches.append(argv)
                if not fetch_ok:
                    raise subprocess.TimeoutExpired(argv, 15)
                host.plan["policy_sha"] = host.snapshot["branch"]["commit"]["sha"]

            with (patch.dict(os.environ, env, clear=True), patch.object(review_delivery.shutil, "which", return_value="gh"),
                  patch.object(review_delivery, "GhTransport", return_value=host),
                  patch.object(review_delivery, "CommittedPolicy", return_value=reader),
                  patch.object(review_delivery, "build_plan", side_effect=lambda *_: deepcopy(host.plan)),
                  patch.object(review_delivery.subprocess, "run", side_effect=fetch),
                  redirect_stdout(stdout), redirect_stderr(stderr)):
                status = review_delivery.main(BASH, ["--repo", "example/project", "--policy-ref", "release/main", "refresh"])
        return status, stdout.getvalue(), stderr.getvalue(), fetches

    def test_unrelated_target_advance_and_duplicate_have_no_extra_writes(self):
        host = Host()
        host.runs[0]["run_started_at"] = LATER
        self.assertTrue(refresh(host.load, host.wake()).startswith("COVERED"))
        host.advance()
        self.assertTrue(refresh(host.load, host.wake()).startswith("COVERED"))
        self.assert_writes(host)
        self.assertEqual(len([path for _, path, _ in host.calls if path == "/graphql"]), 4)
        self.assertEqual(len([path for _, path, _ in host.calls if path.endswith("/jobs?per_page=2")]), 2)

    def test_reused_head_cannot_inherit_an_older_signal_or_review_run(self):
        for created, start in ((PAST, OLDER), (PAST, LATER), (OPENED, LATER)):
            with self.subTest(run_created_at=created, run_started_at=start):
                host = Host()
                # The association already points to PR #7, including the same ref and SHA.
                host.runs[0].update(created_at=created, run_started_at=start)
                with self.assertRaisesRegex(Unverifiable, "No registered review run created after PR #7"):
                    refresh(host.load, host.wake())
                self.assert_writes(host)
                self.assertFalse(any(path.endswith("/jobs?per_page=2") for _, path, _ in host.calls))

        for created in (PAST, OPENED):
            with self.subTest(signal_created_at=created):
                host = Host()
                host.signal.update(created_at=created, run_started_at=LATER)
                with self.assertRaisesRegex(Unverifiable, "not created after PR #7"):
                    refresh(host.load, host.wake())
                self.assert_writes(host)
                self.assertNotIn("/graphql", [path for _, path, _ in host.calls])

    def test_later_current_review_run_survives_earlier_reassociated_history(self):
        host = Host()
        host.runs[0]["run_started_at"] = LATER
        # Older pin and rewritten association need not bind to this PR.
        host.runs.insert(0, dict(host.runs[0], id=47, node_id="WFR_47", run_number=2,
                                 created_at=PAST, file_url=host.file_url.replace(
                                     host.plan["github"]["recorded_review"]["sha"], "f1" * 20)))
        self.assertIn("/runs/45/attempts/1", refresh(host.load, host.wake()))
        self.assertEqual(sum(path == "/graphql" for _, path, _ in host.calls), 2)
        self.assert_writes(host)

    def test_unavailable_or_inconsistent_creation_times_hold(self):
        for source, field, value, reason in [
            ("signal", "created_at", None, "signal creation timestamp"),
            ("wake", "created_at", OLDER, "signal creation timestamps disagree"),
            ("pull", "created_at", None, "PR creation timestamp"),
            ("graph_pr", "createdAt", PAST, "PR creation timestamps disagree"),
            ("run", "created_at", "invalid", "run creation timestamp"),
            ("run", "graph_created_at", WHEN, "run creation timestamps disagree"),
        ]:
            with self.subTest(source=source, field=field):
                host = Host()
                wake = host.wake()
                row = {"signal": host.signal, "wake": wake, "pull": host.pull,
                       "graph_pr": host.graph_pr, "run": host.runs[0]}[source]
                row[field] = value
                with self.assertRaisesRegex(Unverifiable, reason):
                    refresh(host.load, wake)
                self.assert_writes(host)

    def test_changed_creation_times_during_read_hold(self):
        for source, path, reason in [
            ("pull", PULL, "PR creation timestamp changed"),
            ("run", f"{RUNS}?event=pull_request&head_sha={HEAD}&per_page=30", "run creation timestamp changed"),
        ]:
            with self.subTest(source=source):
                host = Host()
                row = host.pull if source == "pull" else host.runs[0]

                def change(_, endpoint):
                    if endpoint == path and sum(p == path for _, p, _ in host.calls) == 2:
                        row["created_at"] = PAST if source == "pull" else WHEN

                host.read_hook = change
                with self.assertRaisesRegex(Unverifiable, reason):
                    refresh(host.load, host.wake())
                self.assert_writes(host)

    def test_changed_pr_creation_after_rerun_is_ambiguous(self):
        host = Host()
        host.rerun_recorded = True

        def change(_, path):
            if path == RERUN:
                host.pull["created_at"] = host.graph_pr["createdAt"] = PAST

        host.read_hook = change
        with self.assertRaisesRegex(Unverifiable, "Refresh outcome unknown"):
            refresh(host.load, host.wake())
        self.assert_writes(host, review=1)

    def test_worker_target_race_with_frozen_local_view(self):
        for fetch_ok in (True, False):
            with self.subTest(fetch_ok=fetch_ok):
                host = Host()
                host.runs[0]["run_started_at"] = LATER
                def move(method, path):
                    if path == "/graphql":
                        host.snapshot["branch"]["commit"]["sha"] = NEXT
                        host.read_hook = lambda method, path: None
                host.read_hook = move
                status, out, err, fetches = self.run_worker(
                    host, dict(action="completed", workflow_run=host.wake()), fetch_ok)
                self.assertEqual(len(fetches), 1)
                if fetch_ok:
                    self.assertEqual(status, 0)
                    self.assertIn("COVERED", out)
                    self.assertEqual(len([p for _, p, _ in host.calls if p.startswith(RULES + "?")]), 3)
                else:
                    self.assertEqual(status, 2)
                    self.assertIn("Cannot read the protected policy ref", err)
                self.assert_writes(host)

    def test_worker_checks_wake_against_host_signal(self):
        host = Host()
        wake = host.wake()
        wake["pull_requests"][0]["number"] = 8
        status, _, err, fetches = self.run_worker(host, dict(action="completed", workflow_run=wake))
        self.assertEqual(status, 2)
        self.assertIn("Review wake and live signal differ", err)
        self.assertEqual([(method, path) for method, path, _ in host.calls], [("GET", f"{RUNS}/46")])
        self.assertEqual(fetches, [])

    def test_worker_only_fetches_for_a_bound_tip_move(self):
        for bound in (False, True):
            with self.subTest(bound=bound):
                host = Host()
                host.runs[0]["run_started_at"] = LATER
                if not bound:
                    host.snapshot["repository"]["default_branch"] = "elsewhere"
                status, out, err, fetches = self.run_worker(
                    host, dict(action="completed", workflow_run=host.wake()))
                self.assertEqual(fetches, [])
                if bound:
                    self.assertEqual(status, 0)
                    self.assertIn("COVERED", out)
                else:
                    self.assertEqual(status, 2)
                    self.assertIn("repository or default branch does not bind", err)
                self.assert_writes(host)

    def test_new_signal_requests_one_full_review_rerun_with_lost_reply_and_duplicate(self):
        # The same host event family carries submissions, edits and dismissals. The
        # edited/dismissed state is read by W, never accepted as a claim by the worker.
        for conclusion in ("success", "failure"):
            with self.subTest(conclusion=conclusion):
                host = Host()
                host.rerun_reply_lost = host.rerun_recorded = True
                wake = host.wake()
                self.assertIn("/attempts/2", refresh(host.load, wake))
                host.runs[0]["conclusion"] = conclusion
                if conclusion == "failure":
                    with self.assertRaisesRegex(Unverifiable, "no verified pass"):
                        refresh(host.load, wake)
                else:
                    self.assertIn("COVERED", refresh(host.load, wake))
                self.assert_writes(host, review=1)

    def test_prior_attempt_job_does_not_cover_signal(self):
        host = Host()
        host.runs[0].update(run_attempt=2, run_started_at=LATER)
        host.job_attempt = 1
        with self.assertRaisesRegex(Unverifiable, "no verified pass"):
            refresh(host.load, host.wake())
        self.assert_writes(host)

    def test_unbound_or_unavailable_refresh_writes_nothing(self):
        for kind, reason in [
            ("retarget", "different branch"), ("head", "current head"), ("fork", "Fork"),
            ("draft", "mark it ready"), ("pin", "immutable source"), ("missing-pr", "no unique PR"),
            ("pending", "still active"), ("invalidated", "no verified pass"),
        ]:
            with self.subTest(kind=kind):
                host = Host()
                if kind == "retarget":
                    host.pull["base"]["ref"] = "elsewhere"
                elif kind == "head":
                    host.pull["head"]["sha"] = NEXT
                elif kind == "fork":
                    host.pull["head"]["repo"] = {"id": 91, "full_name": "example/fork"}
                elif kind == "draft":
                    host.pull["draft"] = True
                elif kind == "pin":
                    host.file_url = host.file_url.replace(host.plan["github"]["recorded_review"]["sha"], "main")
                elif kind == "missing-pr":
                    host.runs[0]["pull_requests"] = []
                elif kind == "pending":
                    host.runs[0]["status"] = "in_progress"
                else:
                    host.runs[0].update(run_started_at=LATER, conclusion="failure")
                with self.assertRaisesRegex(Unverifiable, reason):
                    refresh(host.load, host.wake())
                self.assert_writes(host)

    def test_rewritten_head_associations_do_not_bind_old_runs(self):
        for kind in ("signal", "required review"):
            with self.subTest(kind=kind):
                host = Host()
                if kind == "signal":
                    # The old run's own head differs even though the association matches the live PR.
                    host.signal["head_sha"] = "5e" * 20
                else:
                    # The exact-head inventory still includes the old run, but its association moved.
                    run = host.runs[0]
                    run["pull_requests"] = deepcopy(run["pull_requests"])
                    run["pull_requests"][0]["head"]["sha"] = NEXT
                with self.assertRaisesRegex(Unverifiable, "no exact PR/head/branch binding"):
                    refresh(host.load, host.wake())
                self.assertEqual(len([path for _, path, _ in host.calls if path == "/graphql"]),
                                 0 if kind == "signal" else 1)
                self.assert_writes(host)

    def test_retarget_then_back_holds_even_when_associations_match_live(self):
        host = Host()
        def retarget(method, path):
            if path == "/graphql" and sum(p == path for _, p, _ in host.calls) == 2:
                # The current base ref never looks different in either read.
                host.graph_pr["timelineItems"]["nodes"] = [{"__typename": "BaseRefChangedEvent"}]
        host.read_hook = retarget
        with self.assertRaisesRegex(Unverifiable, "retargeted; use the manual review procedure"):
            refresh(host.load, host.wake())
        self.assertEqual(len([path for _, path, _ in host.calls if path == "/graphql"]), 2)
        self.assert_writes(host)

    def test_unavailable_graphql_binding_or_history_holds(self):
        for key, value, reason in [
            ("headRefOid", NEXT, "does not bind"),
            ("baseRefName", "elsewhere", "does not bind"),
            ("timelineItems", None, "history is unavailable"),
            ("timelineItems", dict(nodes=[], pageInfo=dict(hasNextPage=True, hasPreviousPage=False)),
             "history is unavailable"),
            ("timelineItems", dict(nodes=[], pageInfo=dict(hasNextPage=False)), "history is unavailable"),
        ]:
            with self.subTest(key=key, value=value):
                host = Host()
                host.graph_pr[key] = value
                with self.assertRaisesRegex(Unverifiable, reason):
                    refresh(host.load, host.wake())
                self.assertEqual(len([path for _, path, _ in host.calls if path == "/graphql"]), 1)
                self.assert_writes(host)

    def test_superseded_attempt_is_reread(self):
        host = Host()
        def supersede(method, path):
            if path == "/graphql":
                host.runs[0].update(run_attempt=2, run_started_at=LATER)
                host.read_hook = lambda method, path: None
        host.read_hook = supersede
        self.assertIn("/attempts/2", refresh(host.load, host.wake()))
        self.assertEqual(len([p for _, p, _ in host.calls if p == "/graphql"]), 3)
        self.assert_writes(host)

    def test_lost_rerun_not_visible_does_not_retry(self):
        host = Host()
        host.rerun_reply_lost = True
        with self.assertRaisesRegex(Unverifiable, "outcome unknown"):
            refresh(host.load, host.wake())
        self.assert_writes(host, review=1)

    def test_rerun_distinguishes_refusal_from_conflicting_readback(self):
        for concurrent in (False, True):
            with self.subTest(concurrent=concurrent):
                host = Host()
                host.rerun_response = 403
                host.rerun_message = "This workflow run is too old to be re-run"
                host.rerun_recorded = concurrent
                expected = "Refresh outcome unknown" if concurrent else "Look for a newer registered review run"
                with self.assertRaisesRegex(Unverifiable, expected) as hold:
                    refresh(host.load, host.wake())
                self.assertIn(host.rerun_message, str(hold.exception))
                self.assertEqual(len([p for _, p, _ in host.calls if p == "/graphql"]), 3)
                self.assert_writes(host, review=1)

    def test_latest_run_number_is_used_within_the_same_workflow(self):
        host = Host()
        newest = dict(host.runs[0], id=47, node_id="WFR_47", run_number=4, status="queued")
        host.runs.insert(1, newest)
        with self.assertRaisesRegex(Unverifiable, "still active") as hold:
            refresh(host.load, host.wake())
        self.assertIn("/runs/47/attempts/1", hold.exception.finding["source"])
        self.assert_writes(host)

    def test_target_advance_with_expected_head_lands_once(self):
        for advance_during_read in (False, True):
            with self.subTest(raced=advance_during_read):
                host = Host()
                if advance_during_read:
                    def move(method, path):
                        if path == PULL:
                            host.advance()
                            host.read_hook = lambda method, path: None
                    host.read_hook = move
                else:
                    host.advance()
                host.parents = [NEXT]
                result = land(host.load, 7, HEAD)
                self.assertEqual(result, f"LANDED: PR #7 at {SQUASH}; parent {NEXT}.")
                self.assert_writes(host, merge=1)
                self.assertEqual([data for _, p, data in host.calls if p == MERGE],
                                 [dict(sha=HEAD, merge_method="squash", commit_title=host.pull["title"],
                                       commit_message=host.pull["body"])])
                self.assertEqual(len([p for _, p, _ in host.calls if p == PULL]), 3 if advance_during_read else 2)
                self.assertFalse(any(path == "/graphql" for _, path, _ in host.calls))

    def test_landing_reads_back_on_lost_response_or_refusal(self):
        for reply, merged, reason in [(None, True, None), (None, False, "ambiguous"),
                                      (405, False, "required check is pending"),
                                      (405, False, f"owner approval required on {HEAD}"),
                                      (405, False, "producer workflow .github/workflows/verify.yaml changed")]:
            with self.subTest(reply=reply, merged=merged, reason=reason):
                host = Host()
                host.merge_response, host.merge_recorded = reply, merged
                if reason and reply:
                    host.merge_message = reason
                if reason:
                    with self.assertRaisesRegex(Unverifiable, reason):
                        land(host.load, 7, HEAD)
                else:
                    self.assertIn("LANDED", land(host.load, 7, HEAD))
                self.assert_writes(host, merge=1)
                self.assertEqual(len([p for _, p, _ in host.calls if p == PULL]), 2)

    def test_landing_refusal_names_conflicts_access_and_validation(self):
        for code, message, action in [
            (405, "Pull Request is not mergeable", "Resolve the merge conflicts"),
            (403, "Resource not accessible by integration", "Verify GitHub access for direct squash"),
            (422, "Validation Failed", "Inspect GitHub's validation message for direct squash"),
        ]:
            with self.subTest(code=code):
                host = Host()
                host.merge_response, host.merge_message, host.merge_recorded = code, message, False
                if code == 405:
                    host.pull.update(mergeable=False, mergeable_state="dirty")
                with self.assertRaisesRegex(Unverifiable, action) as hold:
                    land(host.load, 7, HEAD)
                self.assertIn(message, str(hold.exception))
                self.assertEqual(len([p for _, p, _ in host.calls if p == PULL]), 2)
                self.assert_writes(host, merge=1)

    def test_stale_local_landing_view_names_fetch_and_same_head(self):
        host = Host()
        host.snapshot["branch"]["commit"]["sha"] = NEXT
        with self.assertRaisesRegex(Unverifiable, f"fetch the trusted policy ref.*same PR head {HEAD}"):
            land(host.load, 7, HEAD)
        self.assert_writes(host)

    def test_settings_churn_on_a_stable_tip_does_not_require_a_fetch(self):
        host = Host()
        rule = host.rules[0]["rules"][1]["parameters"]

        def change_settings(method, path):
            if path == REPO:
                rule["required_approving_review_count"] = 1 - rule["required_approving_review_count"]

        host.read_hook = change_settings
        with self.assertRaisesRegex(Unverifiable, f"settings.*same PR head {HEAD}") as hold:
            land(host.load, 7, HEAD)
        self.assertNotIn("fetch", str(hold.exception))
        self.assert_writes(host)

    def test_write_timeout_leaves_independent_time_for_readback(self):
        for is_landing in (False, True):
            for unavailable in (False, True):
                with self.subTest(landing=is_landing, readback_unavailable=unavailable):
                    host = Host()
                    host.rerun_recorded = True
                    now, write_at = 0, None
                    readbacks = []
                    def exchange(argv, env, stdin, deadline, path):
                        nonlocal now, write_at
                        method = argv[argv.index("--method") + 1]
                        self.assertGreater(deadline, now)
                        if path == BRANCH and write_at is None:
                            now = 119
                        if path in (MERGE, RERUN):
                            host(method, path, stdin.read() if "--input" in argv else None)
                            self.assertEqual((now, deadline), (119, 134))
                            now = deadline
                            write_at = now
                            raise subprocess.TimeoutExpired(argv, 15)
                        if write_at is not None:
                            readbacks.append(path)
                            if unavailable:
                                raise subprocess.TimeoutExpired(argv, 15)
                        return host(method, path, stdin.read() if "--input" in argv else None)

                    with (patch("review_onboarding_github.time", Mock(monotonic=lambda: now)),
                          patch.object(GhTransport, "exchange", side_effect=exchange)):
                        observe = GhTransport("fake-gh")
                        def load(moved=False):
                            self.assertFalse(moved)
                            return Delivery(deepcopy(host.plan), observe, lambda: GhTransport("fake-gh", WRITE_BUDGET))
                        operation = (lambda: land(load, 7, HEAD)) if is_landing else (lambda: refresh(load, host.wake()))
                        if unavailable:
                            with self.assertRaisesRegex(Unverifiable, "outcome ambiguous|outcome unknown"):
                                operation()
                        else:
                            self.assertIn("LANDED" if is_landing else "REFRESH OBSERVED", operation())
                    self.assertTrue(readbacks)
                    if is_landing and not unavailable:
                        self.assertEqual(readbacks, [PULL, f"{REPO}/git/commits/{SQUASH}"])
                    self.assert_writes(host, merge=int(is_landing), review=int(not is_landing))

    def test_landing_holds_wrong_merge_shape_and_unverified_gates(self):
        host = Host()
        host.parents = [HEAD, TIP]
        with self.assertRaisesRegex(Unverifiable, "one verified parent"):
            land(host.load, 7, HEAD)
        self.assert_writes(host, merge=1)

        host = Host()
        host.rules[0]["rules"][0]["parameters"]["strict_required_status_checks_policy"] = True
        with self.assertRaisesRegex(Unverifiable, "up-to-date branch"):
            land(host.load, 7, HEAD)
        self.assert_writes(host)

        host = Host()
        del host.plan["required_checks"]["CI / test"]
        with self.assertRaisesRegex(Unverifiable, "path-conditional-only producer binding") as hold:
            land(host.load, 7, HEAD)
        self.assertIn("manual pre-merge procedure", str(hold.exception))
        self.assert_writes(host)

    def test_landing_does_not_submit_raced_head_or_target(self):
        for field, key, value in [("head", "sha", NEXT), ("base", "ref", "other")]:
            with self.subTest(field=field):
                host = Host()
                host.pull[field][key] = value
                with self.assertRaisesRegex(Unverifiable, "current head|different branch"):
                    land(host.load, 7, HEAD)
                self.assert_writes(host)


class DeliveryIntegration(unittest.TestCase):
    def test_bash_entry_point_routes_to_delivery_cli(self):
        result = subprocess.run([BASH, ROOT / "scripts/review-delivery.sh", "--help"],
                                check=True, capture_output=True, text=True)
        self.assertIn("explicitly submit one direct squash", result.stdout)
        signal = (ROOT / "examples/prdkit-review-signal.yml").read_text()
        self.assertIn("types: [submitted, edited, dismissed]", signal)

    def test_gh_subprocess_receives_literal_json_on_stdin(self):
        with tempfile.TemporaryDirectory() as work:
            fake = Path(work) / "gh"
            fake.write_text(
                f"#!{sys.executable}\n"
                "import json, sys\n"
                "assert sys.argv[sys.argv.index('--method') + 1] == 'PUT'\n"
                "assert sys.argv[-2:] == ['--input', '-']\n"
                "assert json.load(sys.stdin)['commit_message'] == 'first\\nsecond'\n"
                "sys.stdout.write('HTTP/2.0 200 Fixture\\nContent-Type: application/json\\n\\n{}')\n"
            )
            fake.chmod(0o700)
            host = Host()
            client = Delivery(host.plan, GhTransport(str(fake)))
            self.assertEqual(client.request("PUT", MERGE, {"commit_message": "first\nsecond"}), (200, {}))


if __name__ == "__main__":
    unittest.main()
