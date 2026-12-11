"""Fixture coverage for the trusted shadow adapter; no GitHub calls."""

import copy
import hashlib
import json
import os
from pathlib import Path
import runpy
import subprocess
import sys
import tempfile
import unittest
from unittest.mock import Mock, patch

gate = runpy.run_path(sys.argv[1])
NoEvidence = gate["NoEvidence"]
MAIN = gate["MAIN"]
H, P = "a" * 40, "b" * 40
REPO = {"id": gate["REPOSITORY_ID"], "full_name": gate["REPOSITORY"]}
FORK = {"id": 12345, "full_name": "example/fork"}
RUN_ROUTE = "actions/runs/909/attempts/2"
PR_ROUTE = "pulls/7"
MAIN_ROUTE = "git/ref/heads/main"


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
            PR_ROUTE: {**copy.deepcopy(association), "state": "open", "draft": True},
            MAIN_ROUTE: {"ref": MAIN, "object": {"type": "commit", "sha": P}},
        }
        self.api = Mock(side_effect=self.host.__getitem__)
        self.expected = {"pr": 7, "pr_id": 123, "base_repo": REPO["id"], "base_ref": "main",
                         "head_repo": FORK["id"], "head_ref": "topic", "p": P, "h": H}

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


class HandoffTests(unittest.TestCase):
    def test_receipt_requires_own_run_and_attempt_and_one_id(self):
        with tempfile.TemporaryDirectory() as scratch:
            path = Path(scratch) / "output"
            work = Mock()
            work.git.return_value = f"{P}\n".encode()
            env = {"SUBJECT": json.dumps({"pr": 7, "p": P, "h": H, "s": P, "run": 100, "attempt": 2}),
                   "GITHUB_RUN_ID": "100", "GITHUB_RUN_ATTEMPT": "2", "GITHUB_OUTPUT": str(path),
                   "ARTIFACT_ID": "456", "ARTIFACT_DIGEST": "a" * 64, "ARTIFACT_ATTEMPT": "2"}
            gate["receipt"](work, env)
            self.assertEqual(path.read_text(), "artifact_id=456\nartifact_digest=" + "a" * 64 + "\n")
            for key, value, reason in (
                ("GITHUB_RUN_ID", "101", "stale-attempt"),
                ("GITHUB_RUN_ATTEMPT", "3", "stale-attempt"),
                ("ARTIFACT_ATTEMPT", "1", "stale-artifact-attempt"),
                ("ARTIFACT_ID", "456,789", "invalid-number"),
                ("ARTIFACT_DIGEST", "d" * 63, "invalid-digest"),
            ):
                with self.subTest(key=key):
                    path.unlink(missing_ok=True)
                    with self.assertRaisesRegex(NoEvidence, f"^{reason}$"):
                        gate["receipt"](work, {**env, key: value})
                    self.assertFalse(path.exists())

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
    [ -z "${GITHUB_TOKEN-}${ACTIONS_RUNTIME_TOKEN-}${GITHUB_ENV-}${GITHUB_OUTPUT-}${GITHUB_PATH-}${GITHUB_STEP_SUMMARY-}" ] ||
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
        with patch.dict(os.environ, {"GITHUB_ENV": "/fake/commands", "ACTIONS_RUNTIME_TOKEN": "fixture"}):
            data = gate["isolated_install"](work, source, h)

        summary = work.work / "summary"
        download = work.work / "shadow-download"
        download.mkdir()
        (download / "consumer-1.bundle").write_bytes(data)
        live = {"pr": 7, "p": p, "h": h}
        env = {"RUNNER_TEMP": scratch, "GITHUB_STEP_SUMMARY": str(summary),
               "GITHUB_RUN_ID": "456", "GITHUB_RUN_ATTEMPT": "1", "INSTALL_RESULT": "success",
               "DOWNLOAD_RESULT": "success", "ARTIFACT_DIGEST": hashlib.sha256(data).hexdigest(),
               "SUBJECT": json.dumps({**live, "run": 456, "attempt": 1, "s": p})}
        verify = gate["verify"]
        independent = acquire("verify.git")
        with patch.dict(verify.__globals__, {"fetch_bound": Mock(return_value=independent),
                                            "live_subject": Mock(return_value=live)}):
            verify(work, env)
            assert "Shadow source gate: PASS" in summary.read_text()
            for changes, reason in (
                ({"ARTIFACT_DIGEST": "0" * 64}, "artifact-digest-mismatch"),
                ({"DOWNLOAD_RESULT": "failure"}, "artifact-unavailable"),
            ):
                with unittest.TestCase().assertRaisesRegex(NoEvidence, f"^{reason}$"):
                    verify(work, {**env, **changes})
        print("Docker smoke: sandbox, independent verification and artifact refusals passed")


if __name__ == "__main__":
    if sys.argv[2:] == ["docker"]:
        docker_smoke()
    else:
        unittest.main(argv=[sys.argv[0]])
