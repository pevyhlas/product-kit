"""Fixture coverage for the trusted shadow adapter; no GitHub calls."""

import base64
import copy
import hashlib
import io
import json
import os
from pathlib import Path
import runpy
import shutil
import subprocess
import sys
import tempfile
import unittest
from unittest.mock import Mock, patch

gate = runpy.run_path(sys.argv[1])
import source_review
NoEvidence = gate["NoEvidence"]
MAIN = gate["MAIN"]
H, P = "a" * 40, "b" * 40
REPO = {"id": gate["REPOSITORY_ID"], "full_name": gate["REPOSITORY"]}
FORK = {"id": 12345, "full_name": "example/fork"}
RUN_ROUTE = "actions/runs/909/attempts/2"
PR_ROUTE = "pulls/7"
MAIN_ROUTE = "git/ref/heads/main"
READ_ENV = {"SHADOW_READ_TOKEN": "fixture-read"}


class BindTests(unittest.TestCase):
    def setUp(self):
        association = {
            "number": 7, "id": 123,
            "base": {"ref": "main", "sha": "c" * 40, "repo": REPO.copy()},
            "head": {"ref": "topic", "sha": H, "repo": FORK.copy()},
        }
        run = {
            "id": 909, "run_attempt": 2, "repository": REPO.copy(),
            "workflow_id": gate["CI_WORKFLOW_ID"], "path": gate["CI_WORKFLOW_PATH"],
            "event": "pull_request", "status": "completed", "conclusion": "cancelled",
            "head_sha": H, "head_branch": "topic", "head_repository": FORK.copy(),
            "pull_requests": [association],
        }
        self.event = {"action": "completed", "repository": REPO.copy(), "workflow_run": run}
        self.host = {
            RUN_ROUTE: copy.deepcopy(run),
            PR_ROUTE: {**copy.deepcopy(association), "state": "open", "draft": True,
                       "body": "Summary\r\nChange: 007-demo\r\n"},
            MAIN_ROUTE: {"ref": MAIN, "object": {"type": "commit", "sha": P}},
        }
        self.api = Mock(side_effect=self.host.__getitem__)
        self.expected = {"pr": 7, "pr_id": 123, "base_repo": REPO["id"], "base_ref": "main",
                         "head_repo": FORK["id"], "head_ref": "topic", "p": P, "h": H,
                         "claim": "declared", "change": "007-demo"}

    def bind(self, ref=MAIN):
        return gate["bind_subject"](self.event, "workflow_run", ref, self.api)

    def reject_wake(self, field, value, reason):
        self.assertEqual(self.bind(), self.expected)
        self.event["workflow_run"][field] = value
        with self.assertRaisesRegex(NoEvidence, f"^{reason}$"):
            self.bind()

    def test_wake_from_failed_or_cancelled_ci_on_a_fork(self):
        for conclusion in ("failure", "cancelled", "success", "timed_out"):
            with self.subTest(conclusion=conclusion):
                self.event["workflow_run"]["conclusion"] = conclusion
                self.assertEqual(self.bind(), self.expected)
        self.assertEqual(self.api.call_args_list[-3:], [unittest.mock.call(path) for path in self.host])

    def test_reject_wrong_event_repository(self):
        self.assertEqual(self.bind(), self.expected)
        self.event["repository"] = FORK
        with self.assertRaisesRegex(NoEvidence, "^event-repository$"):
            self.bind()

    def test_reject_wrong_upstream_repository(self):
        self.reject_wake("repository", FORK, "wake-repository")

    def test_reject_wrong_workflow_id(self):
        self.reject_wake("workflow_id", 9, "wake-workflow")

    def test_reject_wrong_workflow_path(self):
        self.reject_wake("path", ".github/workflows/other.yml", "wake-workflow")

    def test_reject_non_pr_ci(self):
        self.reject_wake("event", "push", "wake-event")

    def test_reject_no_association(self):
        self.reject_wake("pull_requests", [], "wake-pr-association")

    def test_reject_multiple_associations(self):
        association = self.event["workflow_run"]["pull_requests"][0]
        self.reject_wake("pull_requests", [association, {**association, "number": 8}], "wake-pr-association")

    def test_reject_non_main_base(self):
        self.assertEqual(self.bind(), self.expected)
        self.host[PR_ROUTE]["base"]["ref"] = "release"
        with self.assertRaisesRegex(NoEvidence, "^base-repository-or-branch$"):
            self.bind()

    def test_reject_moved_head(self):
        self.assertEqual(self.bind(), self.expected)
        self.host[PR_ROUTE]["head"]["sha"] = "d" * 40
        with self.assertRaisesRegex(NoEvidence, "^pr-moved$"):
            self.bind()

    def test_reject_changed_wake_attempt(self):
        self.assertEqual(self.bind(), self.expected)
        self.host[RUN_ROUTE]["run_attempt"] += 1
        with self.assertRaisesRegex(NoEvidence, "^wake-identity$"):
            self.bind()

    def test_reject_closed_pr(self):
        self.assertEqual(self.bind(), self.expected)
        self.host[PR_ROUTE]["state"] = "closed"
        with self.assertRaisesRegex(NoEvidence, "^live-pr$"):
            self.bind()

    def test_dispatch_is_only_a_hint(self):
        dispatch = {"repository": REPO, "inputs": {"pr": "7", "head": "d" * 40}}
        bind = gate["bind_subject"]
        self.assertEqual(bind(dispatch, "workflow_dispatch", MAIN, self.api), self.expected)
        self.assertEqual([call.args[0] for call in self.api.call_args_list], [PR_ROUTE, MAIN_ROUTE])
        with self.assertRaisesRegex(NoEvidence, "^entry-ref$"):
            bind(dispatch, "workflow_dispatch", "refs/heads/topic", self.api)
        dispatch["inputs"]["pr"] = "7\n8"
        with self.assertRaisesRegex(NoEvidence, "^invalid-number$"):
            bind(dispatch, "workflow_dispatch", MAIN, self.api)

    def test_only_one_exact_local_declaration_and_no_body_in_output(self):
        for body, state, change in (
            (None, "missing", ""), ("summary", "missing", ""),
            ("Change: 007-demo\n Change: 007-demo", "ambiguous", ""),
            ("Change: 007-demo\nChange: 008-demo", "ambiguous", ""),
            ("Change: owner/project:7", "invalid", ""), ("Change: 007", "invalid", ""),
            ("Change: x-only", "invalid", ""), (" Change: 007-demo", "invalid", ""),
            ("Change: 007-demo `content`", "invalid", ""),
            ("private text\nChange: export-k4m", "declared", "export-k4m"),
        ):
            with self.subTest(body=body):
                self.host[PR_ROUTE]["body"] = body
                self.assertEqual(self.bind(), {**self.expected, "claim": state, "change": change})
        del self.host[PR_ROUTE]["body"]
        self.assertEqual(self.bind()["claim"], "unavailable")

    def test_final_reads_authenticate_both_routes_without_anonymous_fallback(self):
        requests = []

        def respond(request, *, timeout):
            requests.append((request.full_url, request.get_header("Authorization")))
            path = (PR_ROUTE, MAIN_ROUTE)[len(requests) - 1]
            return io.BytesIO(json.dumps(self.host[path]).encode())

        with patch("urllib.request.build_opener") as opener:
            opener.return_value.open.side_effect = respond
            for env in ({}, {"SHADOW_READ_TOKEN": ""}):
                with self.assertRaisesRegex(NoEvidence, "^missing-read-token$"):
                    gate["recheck"](self.expected, env)
            self.assertEqual(requests, [])
            gate["recheck"](self.expected, READ_ENV, receiving=True)
        self.assertEqual(requests, [(f"https://api.github.com/repos/{gate['REPOSITORY']}/{path}",
                                     "Bearer fixture-read") for path in (PR_ROUTE, MAIN_ROUTE)])

    def test_final_read_failures_are_distinct(self):
        recheck = gate["recheck"]
        for route, reason in ((PR_ROUTE, "pr-github-read"), (MAIN_ROUTE, "main-github-read")):
            def unavailable(path, token):
                self.assertEqual(token, READ_ENV["SHADOW_READ_TOKEN"])
                if path == route:
                    raise NoEvidence("github-read")
                return self.host[path]
            with patch.dict(recheck.__globals__, {"github": unavailable}):
                with self.assertRaisesRegex(NoEvidence, f"^{reason}$"):
                    recheck(self.expected, READ_ENV, receiving=True)

    def test_incomplete_live_inputs_identify_the_read(self):
        for route, reason in ((PR_ROUTE, "pr-github-incomplete"), (MAIN_ROUTE, "main-github-incomplete")):
            with patch.dict(self.host, {route: {}}), self.assertRaisesRegex(NoEvidence, f"^{reason}$"):
                self.bind()

    def test_invalid_final_revisions_identify_the_read(self):
        recheck = gate["recheck"]
        with patch.dict(recheck.__globals__, {"github": lambda path, token: self.api(path)}):
            for target, revision in (("pr", self.host[PR_ROUTE]["head"]),
                                     ("main", self.host[MAIN_ROUTE]["object"])):
                with self.subTest(target=target), patch.dict(revision, sha=None):
                    with self.assertRaisesRegex(NoEvidence, f"^{target}-github-invalid-revision$"):
                        recheck(self.expected, READ_ENV, receiving=True)


# Product-Kit covers: R-04
# Product-Kit covers: R-06
class ReceivingTests(unittest.TestCase):
    change = "007-demo"
    record = f"specs/changes/{change}.md"
    log = f".prdkit/history/log/{change}.md"

    def git(self, *args):
        return subprocess.check_output(("git", "-C", self.policy, *args),
                                       env=self.work.env, text=True).strip()

    def commit(self, files):
        for name, value in files.items():
            path = self.policy / name
            if value is None:
                path.unlink()
            else:
                path.parent.mkdir(parents=True, exist_ok=True)
                path.write_bytes(value.encode())
        self.git("add", "-A")
        self.git("-c", "user.name=Fixture", "-c", "user.email=fixture@example.invalid",
                 "commit", "-qm", "fixture")
        return self.git("rev-parse", "HEAD")

    def setUp(self):
        scratch = tempfile.TemporaryDirectory()
        self.addCleanup(scratch.cleanup)
        self.work = gate["Probe"](Path(scratch.name), verifying=True)
        self.policy = gate["initialized"](self.work, "policy")
        root = gate["ROOT"]
        for name in ("scripts", "templates", "workflows"):
            shutil.copytree(root / name, self.policy / name)
        self.start = self.commit({"memory/constitution.md": "- **Rigor**: light\n",
                                  "commands/demo": "fixture\n", "tests/demo": "fixture\n"})
        self.p = self.commit({"memory/constitution.md": "- **Rigor**: full\n",
                              "memory/config.md": "## Configuration\n- review-layer-floors: on\n"
                                                  "- review-t0-paths: docs/\n"})
        self.git("checkout", "-q", "--detach", self.start)
        self.summary = self.work.work / "summary"

    def close(self, parent, **extra):
        return self.commit({self.record: None, self.log: f"- 2026-12-14 {self.change}: Done — commit {parent}\n",
                            **extra})

    def observe(self, change=None, live_updates=None, **changes):
        # Materialize only P on the evaluator side, and use a fresh bare store for H.
        head = self.git("rev-parse", "HEAD")
        self.git("checkout", "-q", "--detach", self.p)
        repo = gate["initialized"](self.work, "source.git", bare=True)
        self.work.git(repo, "fetch", "-q", "--no-tags", self.policy.as_uri(), self.p, head)
        live = dict(pr=7, p=self.p, h=head, claim="declared", change=change or self.change)
        env = dict(SUBJECT=json.dumps({**live, "run": 12, "attempt": 1, "s": self.start, **changes}),
                   GITHUB_RUN_ID="12", GITHUB_RUN_ATTEMPT="1", GITHUB_STEP_SUMMARY=str(self.summary))
        review = gate["review"]
        fetch = Mock(return_value=repo)
        final = Mock(return_value={**live, **(live_updates or {})})
        with patch.object(source_review, "ROOT", self.policy), \
                patch.dict(review.__globals__, dict(ROOT=self.policy, fetch_bound=fetch, live_subject=final)):
            review(self.work, {**env, **READ_ENV})
        self.assertTrue(fetch.call_args.kwargs["history"])
        final.assert_called_once()
        return self.summary.read_text()

    def test_post_close_fix_uses_final_paths_and_integration_policy(self):
        parent = self.commit({self.record: "**Tier**: T1\n", "docs/demo": "new\n"})
        blob = self.git("rev-parse", f"{parent}:{self.record}")
        close = self.close(parent)
        head = self.commit({"specs/architecture.md": "new\n",
                            "scripts/maintainer/dev.sh": "exit 91\n",
                            "scripts/check-review.sh": "exit 92\n",
                            "memory/config.md": "## Configuration\n- review-layer-floors: off\n"})
        with self.assertRaisesRegex(NoEvidence, "^tier-too-low$"):
            self.observe()
        text = self.summary.read_text()
        for value in (parent, blob, close, head, self.p, self.start, "Rigor: full",
                      "Declared: T1", "floor source: layer", "T3", "plus the owner"):
            self.assertIn(value, text)
        self.assertNotIn("PASS", text)

    def test_open_coded_change_honors_trusted_documentation_paths(self):
        self.change = "export-k4m"
        head = self.commit({"specs/changes/export-k4m.md": "**Tier**: T0\n", "docs/new": "docs\n"})
        text = self.observe()
        self.assertIn(f"Record at `{head}`", text)
        self.assertIn("open at H", text)
        self.assertIn("Minimum on H: **T0**", text)

    def test_t0_allows_comma_separated_literal_paths_with_spaces(self):
        self.p = self.commit({"memory/config.md": "## Configuration\n"
                                                  "- review-t0-paths: docs/Integration tests/, User guide.md\n"})
        self.git("checkout", "-q", "--detach", self.start)
        self.commit({self.record: "**Tier**: T0\n", "docs/Integration tests/example.md": "docs\n",
                     "User guide.md": "guide\n"})
        self.assertIn("Minimum on H: **T0**", self.observe())

    def test_t0_directory_with_spaces_cannot_exempt_post_close_tests(self):
        self.p = self.commit({"memory/config.md": "## Configuration\n- review-t0-paths: docs/Integration tests/\n"})
        self.git("checkout", "-q", "--detach", self.start)
        self.close(self.commit({self.record: "**Tier**: T0\n"}))
        self.commit({"tests/demo": "changed after close\n"})
        with self.assertRaisesRegex(gate["Refusal"], "^docs-only-violation$"):
            self.observe()
        self.assertNotIn("Minimum on H", self.summary.read_text())

    def test_closed_record_and_final_correction(self):
        parent = self.commit({self.record: "**Tier**: T2\n"})
        self.close(parent)
        head = self.commit({"scripts/example": "fix\n"})
        text = self.observe()
        self.assertIn(f"Final head H: `{head}`", text)
        self.assertIn(f"Record at `{parent}`", text)
        self.assertIn("one independent reviewer per applicable concern", text)

    def test_earlier_record_floor_is_not_lost(self):
        self.commit({self.record: "**Tier**: T3\n"})
        self.commit({self.record: "**Tier**: T1\n"})
        with self.assertRaisesRegex(NoEvidence, "^tier-too-low$"):
            self.observe()
        self.assertIn("Minimum on H: **T3**", self.summary.read_text())

    def test_no_t0_after_post_close_code_change(self):
        parent = self.commit({self.record: "**Tier**: T0\n"})
        self.close(parent)
        self.commit({"scripts/example": "not docs\n"})
        with self.assertRaisesRegex(gate["Refusal"], "^docs-only-violation$"):
            self.observe()
        self.assertNotIn("Minimum on H", self.summary.read_text())

    def test_wrong_declaration(self):
        self.commit({self.record: "**Tier**: T1\n"})
        with self.assertRaisesRegex(gate["Refusal"], "^change-conflict$"):
            self.observe("008-other")

    def test_competing_records(self):
        self.commit({self.record: "**Tier**: T1\n", "specs/changes/008-other.md": "**Tier**: T3\n"})
        with self.assertRaisesRegex(gate["Refusal"], "^change-conflict$"):
            self.observe()

    def test_number_reserved_at_advanced_main(self):
        self.p = self.commit({".prdkit/history/log/007-other.md": "- 2026-12-10 007-other: Done\n"})
        self.git("checkout", "-q", "--detach", self.start)
        self.commit({self.record: "**Tier**: T1\n"})
        with self.assertRaisesRegex(gate["Refusal"], "^change-already-used$"):
            self.observe()

    def test_ambiguous_tier(self):
        self.commit({self.record: "**Tier**: T1\n**Tier**: T3\n"})
        with self.assertRaisesRegex(gate["Refusal"], "^record-tier$"):
            self.observe()

    def test_invalid_prior_record_framing(self):
        self.commit({self.record: "**Tier**: T1\r\n"})
        self.commit({self.record: "**Tier**: T2\n"})
        with self.assertRaisesRegex(gate["Refusal"], "^record-history$"):
            self.observe()

    def test_no_record_in_range(self):
        self.commit({"docs/demo": "new\n"})
        with self.assertRaisesRegex(gate["Refusal"], "^record-missing$"):
            self.observe()

    def test_repeated_close(self):
        self.close(self.commit({self.record: "**Tier**: T2\n"}))
        self.close(self.commit({self.record: "**Tier**: T1\n", self.log: None}))
        with self.assertRaisesRegex(gate["Refusal"], "^record-ambiguous$"):
            self.observe()

    def test_wrong_log_parent(self):
        self.commit({self.record: "**Tier**: T2\n"})
        self.close(self.start)
        with self.assertRaisesRegex(gate["Refusal"], "^close-locator$"):
            self.observe()

    def test_non_linear_range(self):
        self.commit({self.record: "**Tier**: T2\n"})
        self.git("-c", "user.name=Fixture", "-c", "user.email=fixture@example.invalid",
                 "merge", "--no-ff", "-qm", "merge fixture", self.p)
        self.start = self.p
        with self.assertRaisesRegex(gate["Refusal"], "^history-nonlinear$"):
            self.observe()

    def test_close_cannot_hide_extra_delta(self):
        self.close(self.commit({self.record: "**Tier**: T2\n"}), extra="change\n")
        with self.assertRaisesRegex(gate["Refusal"], "^close-delta$"):
            self.observe()

    def test_rewritten_log(self):
        self.close(self.commit({self.record: "**Tier**: T2\n"}))
        self.commit({self.log: "new text\n"})
        with self.assertRaisesRegex(gate["Refusal"], "^close-log$"):
            self.observe()

    def test_policy_cannot_be_repaired_by_head(self):
        self.p = self.commit({"memory/config.md": "## Configuration\n- review-layer-floors: maybe\n"})
        self.git("checkout", "-q", "--detach", self.start)
        self.commit({self.record: "**Tier**: T2\n", "memory/config.md": "## Configuration\n"})
        with self.assertRaisesRegex(gate["Refusal"], "^config-unsupported$"):
            self.observe()

    def test_ambiguous_rigor_in_policy(self):
        self.p = self.commit({"memory/constitution.md": "- **Rigor**: full\n- **Rigor**: light\n"})
        self.git("checkout", "-q", "--detach", self.start)
        self.commit({self.record: "**Tier**: T1\n"})
        with self.assertRaisesRegex(gate["Refusal"], "^constitution-invalid$"):
            self.observe()

    def test_missing_policy_constitution(self):
        self.p = self.commit({"memory/constitution.md": None})
        self.git("checkout", "-q", "--detach", self.start)
        self.commit({self.record: "**Tier**: T1\n"})
        with self.assertRaisesRegex(gate["Refusal"], "^constitution-missing$"):
            self.observe()

    def test_changed_declaration_suppresses_result(self):
        self.commit({self.record: "**Tier**: T1\n"})
        with self.assertRaisesRegex(NoEvidence, "^change-moved$"):
            self.observe(live_updates={"change": "008-other"})
        self.assertNotIn("Minimum on H", self.summary.read_text())

    def test_stale_range(self):
        self.commit({self.record: "**Tier**: T1\n"})
        with self.assertRaisesRegex(gate["Refusal"], "^range-mismatch$"):
            self.observe(s=self.p)

    def test_moved_head_suppresses_result(self):
        self.commit({self.record: "**Tier**: T1\n"})
        with self.assertRaisesRegex(NoEvidence, "^pr-moved$"):
            self.observe(live_updates={"h": H})
        self.assertNotIn("Minimum on H", self.summary.read_text())

    def test_missing_claim_does_not_fall_back_to_the_record(self):
        self.commit({self.record: "**Tier**: T1\n"})
        with self.assertRaisesRegex(NoEvidence, "^change-missing$"):
            self.observe(claim="missing")


class HandoffTests(unittest.TestCase):
    def setUp(self):
        scratch = tempfile.TemporaryDirectory()
        self.addCleanup(scratch.cleanup)
        path = Path(scratch.name)
        self.work = Mock(work=path, deadline=0)
        self.work.git.return_value = f"{P}\n".encode()
        self.work.run.return_value = json.dumps({"consumer_revision": H})
        self.data = b"bundle bytes"
        self.digest = hashlib.sha256(self.data).hexdigest()
        self.live = {"pr": 7, "p": P, "h": H}
        claims = base64.urlsafe_b64encode(b'{"scp":"Actions.ExampleScope Actions.Results:run:verify-job"}')
        self.token = f"header.{claims.decode().rstrip('=')}.signature"
        self.env = {"SUBJECT": json.dumps({**self.live, "s": P, "run": 100, "attempt": 2}),
                    "GITHUB_RUN_ID": "100", "GITHUB_RUN_ATTEMPT": "2",
                    "GITHUB_STEP_SUMMARY": str(path / "summary"), "INSTALL_RESULT": "success",
                    "ARTIFACT_ID": "456", "ARTIFACT_DIGEST": self.digest, "ARTIFACT_ATTEMPT": "2",
                    "ACTIONS_RUNTIME_TOKEN": self.token, "ACTIONS_RESULTS_URL": "https://results.example/"}
        self.artifact = {"workflow_run_backend_id": "run", "workflow_job_run_backend_id": "install-job",
                         "database_id": "456", "name": "consumer-2.bundle", "size": str(len(self.data)),
                         "digest": f"sha256:{self.digest}"}
        self.url = "https://blob.example/bundle?signature=fixture"
        self.opener = Mock()
        self.opener.open.side_effect = self.response

    def response(self, request, *, timeout):
        self.assertEqual(timeout, 15)
        if request == self.url:
            response = io.BytesIO(self.data)
            response.status = 200
            response.read1 = Mock(wraps=response.read1)
            self.read_chunk = response.read1
            return response
        self.assertEqual(request.get_header("Authorization"), f"Bearer {self.token}")
        endpoint = "https://results.example/twirp/github.actions.results.api.v1.ArtifactService/"
        if request.full_url == endpoint + "ListArtifacts":
            self.assertEqual(json.loads(request.data),
                             {"workflow_run_backend_id": "run", "workflow_job_run_backend_id": "verify-job",
                              "id_filter": "456"})
            return io.BytesIO(json.dumps({"artifacts": [self.artifact]}).encode())
        self.assertEqual(request.full_url, endpoint + "GetSignedArtifactURL")
        self.assertEqual(json.loads(request.data),
                         {"workflow_run_backend_id": "run", "workflow_job_run_backend_id": "install-job",
                          "name": "consumer-2.bundle"})
        return io.BytesIO(json.dumps({"signed_url": self.url}).encode())

    def verify(self, **changes):
        verify = gate["verify"]
        with patch("urllib.request.build_opener", return_value=self.opener), \
                patch.dict(verify.__globals__, {"fetch_bound": Mock(),
                                                "live_subject": Mock(return_value=self.live)}):
            verify(self.work, {**self.env, **READ_ENV, **changes})

    def test_no_read_token_means_no_compatibility_verdict(self):
        with self.assertRaisesRegex(NoEvidence, "^missing-read-token$"):
            self.verify(SHADOW_READ_TOKEN="")
        text = Path(self.env["GITHUB_STEP_SUMMARY"]).read_text()
        self.assertIn("REFUSED", text)
        self.assertNotIn("PASS", text)

    def test_valid_download_reaches_verifier(self):
        self.verify()
        self.assertEqual((self.work.work / "consumer.bundle").read_bytes(), self.data)
        self.assertIn("Shadow source gate: PASS", Path(self.env["GITHUB_STEP_SUMMARY"]).read_text())

    def test_successful_consumer_probe_is_not_final_evidence_after_main_moves(self):
        self.live["p"] = "e" * 40
        with self.assertRaisesRegex(NoEvidence, "^main-moved$"):
            self.verify()
        self.work.run.assert_called_once()
        text = Path(self.env["GITHUB_STEP_SUMMARY"]).read_text()
        self.assertIn("main-moved", text)
        self.assertNotIn("PASS", text)

    def test_refuse_oversized_report_before_requesting_signed_url(self):
        self.artifact["size"] = str(gate["MAX_BUNDLE"] + 1)
        with self.assertRaisesRegex(NoEvidence, "^artifact-reported-size$"):
            self.verify()
        self.assertEqual(self.opener.open.call_count, 1)
        self.work.run.assert_not_called()
        self.assertFalse((self.work.work / "consumer.bundle").exists())

    def test_refuse_oversized_stream_despite_small_report(self):
        self.data = b"x" * (gate["MAX_BUNDLE"] + 65536)
        with self.assertRaisesRegex(NoEvidence, "^artifact-stream-size$"):
            self.verify()
        self.assertEqual(sum(log.args[0] for log in self.read_chunk.call_args_list), gate["MAX_BUNDLE"] + 1)
        self.work.run.assert_not_called()
        self.assertFalse((self.work.work / "consumer.bundle").exists())

    def test_receipt_requires_own_run_and_attempt_and_one_id(self):
        for key, value, reason in (
            ("GITHUB_RUN_ID", "101", "stale-attempt"),
            ("GITHUB_RUN_ATTEMPT", "3", "stale-attempt"),
            ("ARTIFACT_ATTEMPT", "1", "stale-artifact-attempt"),
            ("ARTIFACT_ID", "456,789", "invalid-number"),
            ("ARTIFACT_DIGEST", "d" * 63, "invalid-digest"),
        ):
            with self.subTest(key=key):
                with self.assertRaisesRegex(NoEvidence, f"^{reason}$"):
                    self.verify(**{key: value})
                self.opener.open.assert_not_called()

    def test_metadata_must_match_exact_run_id_and_attempt_name(self):
        for key, value in (("workflow_run_backend_id", "other-run"),
                           ("database_id", "789"), ("name", "consumer-1.bundle")):
            with self.subTest(key=key), patch.dict(self.artifact, {key: value}):
                self.opener.reset_mock()
                with self.assertRaisesRegex(NoEvidence, "^artifact-identity$"):
                    self.verify()
                self.assertEqual(self.opener.open.call_count, 1)

    def test_output_must_be_a_bounded_regular_file(self):
        with tempfile.TemporaryDirectory() as scratch:
            path, link = Path(scratch) / "file", Path(scratch) / "link"
            read = gate["bundle_bytes"]
            path.write_bytes(b"bundle bytes")
            self.assertEqual(read(path), b"bundle bytes")
            link.symlink_to(path)
            with self.assertRaisesRegex(NoEvidence, "^bundle-type$"):
                read(link)
            with path.open("wb") as file:
                file.truncate(gate["MAX_BUNDLE"] + 1)
            with self.assertRaisesRegex(NoEvidence, "^bundle-size$"):
                read(path)


def docker_smoke():
    root = gate["ROOT"]

    def git(repo, *args):
        return subprocess.check_output(("git", "-C", repo, *args), text=True).strip()

    with tempfile.TemporaryDirectory(prefix="shadow-smoke.") as scratch:
        work = gate["Probe"](Path(scratch), verifying=True)
        # Two independent object stores exercise the real production and verification path.
        clone = work.work / "candidate"
        git(root, "clone", "-q", "--no-local", root, clone)
        installer = clone / "scripts/init.sh"
        first, rest = installer.read_text().split("\n", 1)
        installer.write_text(first + r'''
[ "$(id -u)" = 65532 ] && [ "$(ls /sys/class/net)" = lo ] &&
    [ ! -S /var/run/docker.sock ] && [ ! -w /source ] &&
    [ ! -w /gate/scripts/maintainer/source_probe.py ] &&
    [ -z "${SHADOW_READ_TOKEN-}${GITHUB_TOKEN-}${ACTIONS_RUNTIME_TOKEN-}${GITHUB_ENV-}${GITHUB_OUTPUT-}${GITHUB_PATH-}${GITHUB_STEP_SUMMARY-}" ] ||
    exit 97
printf 'candidate-output-marker\n' >&2
''' + rest)
        git(clone, "add", "scripts/init.sh")
        git(clone, "-c", "user.name=Fixture", "-c", "user.email=fixture@example.invalid",
            "commit", "-qm", "Check the candidate's container boundaries")
        h, p = git(clone, "rev-parse", "HEAD"), git(root, "rev-parse", "HEAD")

        def acquire(name):
            repo = gate["initialized"](work, name, bare=True)
            work.git(repo, "fetch", "-q", "--depth=1", clone.as_uri(), f"{h}:refs/shadow/h")
            return repo

        source = acquire("install.git")
        with patch.dict(os.environ, {**READ_ENV, "GITHUB_ENV": "/fake/commands", "ACTIONS_RUNTIME_TOKEN": "fixture"}):
            data = gate["isolated_install"](work, source, h)

        summary = work.work / "summary"
        live = {"pr": 7, "p": p, "h": h}
        env = {**READ_ENV, "RUNNER_TEMP": scratch, "GITHUB_STEP_SUMMARY": str(summary),
               "GITHUB_RUN_ID": "456", "GITHUB_RUN_ATTEMPT": "1", "INSTALL_RESULT": "success",
               "ARTIFACT_DIGEST": hashlib.sha256(data).hexdigest(),
               "SUBJECT": json.dumps({**live, "run": 456, "attempt": 1, "s": p})}
        verify = gate["verify"]
        independent = acquire("verify.git")
        with patch.dict(verify.__globals__, {"download_bundle": Mock(return_value=data),
                                             "fetch_bound": Mock(return_value=independent),
                                             "live_subject": Mock(return_value=live)}):
            verify(work, env)
            assert "Shadow source gate: PASS" in summary.read_text()
            for changes, reason in (
                ({"ARTIFACT_DIGEST": "0" * 64}, "artifact-digest-mismatch"),
                ({"INSTALL_RESULT": "failure"}, "install-unavailable"),
            ):
                with unittest.TestCase().assertRaisesRegex(NoEvidence, f"^{reason}$"):
                    verify(work, {**env, **changes})
        print("Docker smoke: sandbox, independent verification and artifact refusals passed")


if __name__ == "__main__":
    if sys.argv[2:] == ["docker"]:
        docker_smoke()
    else:
        unittest.main(argv=[sys.argv[0]])
