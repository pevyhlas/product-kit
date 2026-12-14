"""Replay Git, gh and pr-state transports without a checkout, network or credentials."""

from copy import deepcopy
import json
import os
from pathlib import Path
import subprocess
import sys
import unittest
from unittest.mock import patch

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "scripts"))
import review_dispatch_host as host


REPO = "example/project"
HEAD, TARGET, POLICY, NEXT = (pair * 20 for pair in ("1a", "2b", "3c", "4d"))
BASE = "5e" * 20
WHEN = "2026-12-13T10:00:02Z"
CHECKS = [dict(name="build", status="NOT_STARTED", conclusion=None, link=None),
          dict(name="test", status="IN_PROGRESS", conclusion=None, link=None),
          dict(name="lint", status="COMPLETED", conclusion="FAILURE", link="https://example.org/run")]


class DispatchHost(unittest.TestCase):
    def setUp(self):
        project = dict(id="R_123", nameWithOwner="Example/Project")
        self.labels = dict(totalCount=2, nodes=[dict(name="tier:T2"), dict(name="docs")],
                           pageInfo=dict(hasNextPage=False))
        self.pr = dict(id="PR_321", number=7, author=dict(databaseId=1002), state="OPEN",
                       title="Example title", labels=self.labels,
                       isCrossRepository=False, headRepository=project.copy(), headRefName="feature/topic",
                       headRefOid=HEAD, baseRefName="release", baseRefOid=TARGET)
        self.default = dict(name="main", target=dict(oid=POLICY))
        self.project = dict(project, defaultBranchRef=self.default, pullRequest=self.pr)
        self.reply = dict(data=dict(repository=self.project))
        self.state = dict(repo=REPO, number=7, state="OPEN", head_sha=HEAD, base_ref="release",
                          base_sha=TARGET, required_checks=CHECKS, fetched_at=WHEN, reviews=[])
        self.raw = self.url = b"git@github.com:Example/Project.git"
        self.local = {"main": POLICY, "release": TARGET, "feature/topic": HEAD}
        self.remote = self.local.copy()
        self.shallow = b"false\n"
        self.extra = ""
        self.enterContext(patch.dict(os.environ, {}, clear=True))
        self.enterContext(patch("subprocess.Popen", side_effect=AssertionError("unexpected process")))
        self.enterContext(patch("subprocess.run", side_effect=self.command))
        self.enterContext(patch.object(host.review_merge, "run_git", side_effect=self.git))
        self.checks = self.enterContext(patch.object(host, "bounded", side_effect=self.pr_state))

    def command(self, argv, **kwargs):
        tool, *args = argv
        if tool == "gh":
            self.assertEqual(args[:4], ["api", "--hostname", "github.com", "graphql"])
            self.assertIn("author { ... on User { databaseId } ... on Bot { databaseId } }", args[5])
            self.assertEqual(args[-6:], ["-f", "owner=example", "-f", "name=project", "-F", "number=7"])
            reply = deepcopy(self.reply)
            pr = reply["data"]["repository"]["pullRequest"]
            for key in ("headRef", "baseRef"):
                pr.setdefault(key, dict(name=pr[key + "Name"], target=dict(oid=pr[key + "Oid"])))
            output = json.dumps(reply).encode()
        elif tool == "bash":
            self.assertEqual(args[-2], "objects")
            output = b""
        else:
            self.assertEqual(tool, "git")
            if args[0] == "-C":
                args = args[2:]
            if args[0] == "symbolic-ref" and args[-1] != "refs/remotes/origin/HEAD":
                return subprocess.CompletedProcess(argv, 1, b"")
            output = self.git(*args)
        return subprocess.CompletedProcess(argv, 0, output)

    def git(self, command, *args):
        if command == "rev-parse":
            return self.shallow if args == ("--is-shallow-repository",) else b"/trusted\n"
        if command == "config":
            return self.raw + b"\0"
        if command == "remote":
            return self.url + b"\n"
        if command == "symbolic-ref":
            return b"refs/remotes/origin/main\n"
        if command == "cat-file":
            return b"commit\n"
        if command == "check-ref-format":
            return b""
        if command == "show-ref":
            name = args[-1].removeprefix("refs/remotes/origin/")
            if name not in self.local:
                raise ValueError("Missing tracking ref")
            return (self.local[name] + "\n").encode()
        if command == "ls-remote":
            rows = "".join(f"{sha}\trefs/heads/{name}\n" for name, sha in self.remote.items())
            return ("ref: refs/heads/main\tHEAD\n" + rows + self.extra).encode()
        self.fail(f"unexpected Git operation: {command}")

    def pr_state(self, command, **kwargs):
        self.assertEqual(command, ["bash", str(host.SCRIPTS / "pr-state.sh"), "--repo", REPO, "7"])
        return json.dumps(self.state).encode()

    def test_snapshot_and_cheap_confirmation(self):
        result = host.snapshot(REPO, 7)
        self.assertEqual(result, dict(repo=REPO, number=7, pr_id="PR_321", author_id=1002, branch="feature/topic",
                                      head=HEAD, base_ref="release", target=TARGET, policy=POLICY,
                                      title="Example title", labels=["docs", "tier:T2"],
                                      required_checks=CHECKS, fetched_at=WHEN))
        self.labels["nodes"].reverse()
        host.confirm(result)
        self.checks.assert_called_once()

    def test_require_one_unambiguous_gate_author_id(self):
        del self.pr["author"]
        with self.assertRaisesRegex(ValueError, "author"):
            host.snapshot(REPO, 7)
        for author in (None, {}, [dict(databaseId=1002)], dict(databaseId=1002, botId=1003),
                       *(dict(databaseId=value) for value in (None, True, 0, -1, "1002", 1.5, 2**53))):
            with self.subTest(author=author), patch.dict(self.pr, author=author), self.assertRaisesRegex(
                    ValueError, "author"):
                host.snapshot(REPO, 7)
        self.checks.assert_not_called()

    def test_unrelated_default_target_advance_needs_new_observation_only(self):
        self.pr.update(baseRefName="main", baseRefOid=POLICY)
        self.state.update(base_ref="main", base_sha=POLICY)
        old = host.snapshot(REPO, 7)
        self.local["main"] = self.remote["main"] = self.default["target"]["oid"] = NEXT
        self.pr["baseRefOid"] = self.state["base_sha"] = NEXT
        with self.assertRaisesRegex(ValueError, "target"):
            host.confirm(old)
        new = host.snapshot(REPO, 7)
        self.assertEqual((new["head"], new["target"], new["policy"]), (HEAD, NEXT, NEXT))

    def test_explicit_repository_and_number(self):
        for repo, number in [(None, 7), ("a/..", 7), ("a/b/c", 7), (REPO, True), (REPO, 0), (REPO, "7")]:
            with self.subTest(repo=repo, number=number), self.assertRaises(ValueError):
                host.snapshot(repo, number)
        subprocess.run.assert_not_called()

    def test_wrong_ambiguous_or_rewritten_origin(self):
        other = b"https://github.com/other/project.git"
        for raw, url in [(other, other), (other, self.url), (self.raw, other),
                         (self.raw + b"\0" + other, self.url), (self.raw, self.url + b"\n" + other)]:
            self.raw, self.url = raw, url
            with self.subTest(raw=raw, url=url), self.assertRaisesRegex(ValueError, "origin"):
                host.snapshot(REPO, 7)
        self.checks.assert_not_called()

    def test_stale_missing_or_ambiguous_tracking(self):
        for name in self.local:
            for value in (NEXT, None):
                with patch.dict(self.remote), self.subTest(name=name, value=value):
                    if value:
                        self.remote[name] = value
                    else:
                        del self.remote[name]
                    with self.assertRaisesRegex(ValueError, "fetch origin"):
                        host.snapshot(REPO, 7)
        self.extra = f"{HEAD}\trefs/heads/feature/topic\n"
        with self.assertRaisesRegex(ValueError, "origin/feature/topic"):
            host.snapshot(REPO, 7)
        self.extra = ""
        del self.local["release"]
        with self.assertRaisesRegex(ValueError, "Missing origin/release"):
            host.snapshot(REPO, 7)
        self.shallow = b"true\n"
        with self.assertRaisesRegex(ValueError, "complete history"):
            host.snapshot(REPO, 7)
        self.checks.assert_not_called()

    def test_reject_incomplete_or_conflicting_github_evidence(self):
        for obj, change in [
            (self.reply, dict(errors=[{"message": "partial"}])), (self.project, dict(nameWithOwner="other/repo")),
            (self.project, dict(defaultBranchRef=None)), (self.default, dict(name="release")),
            (self.default, dict(target=dict(oid=NEXT))), (self.pr, dict(id="")), (self.pr, dict(number=8)),
            (self.pr, dict(state="CLOSED")), (self.pr, dict(headRepository=None)),
            (self.pr, dict(isCrossRepository=True)), (self.pr["headRepository"], dict(id="R_456")),
            (self.pr, dict(headRef=None)), (self.pr, dict(baseRef=dict(name="release", target=dict(oid=NEXT)))),
            (self.pr, dict(headRefOid=NEXT)), (self.pr, dict(baseRefOid=NEXT)), (self.pr, dict(title=None)),
            (self.pr, dict(headRefName="main")), (self.pr, dict(baseRefName=None)),
            (self.labels, dict(nodes=[dict(name="docs"), dict(name="DOCS")])),
            (self.labels, dict(totalCount=3)), (self.labels, dict(pageInfo=dict(hasNextPage=True))),
        ]:
            with self.subTest(change=change), patch.dict(obj, change), self.assertRaises(ValueError):
                host.snapshot(REPO, 7)
        self.checks.assert_not_called()

    def test_pr_state_must_bind_the_same_open_pr_and_both_tips(self):
        for key, value in dict(repo="other/project", number=8, state="CLOSED", head_sha=NEXT,
                               base_ref="other", base_sha=NEXT, required_checks=None, fetched_at=None).items():
            with self.subTest(key=key), patch.dict(self.state, {key: value}), self.assertRaisesRegex(
                    ValueError, "pr-state.sh"):
                host.snapshot(REPO, 7)
        for result in (host.Unavailable("timed out"), b'{"repo":"x","repo":"y"}', b'{'):
            self.checks.side_effect = [result]
            with self.assertRaisesRegex(ValueError, "pr-state.sh"):
                host.snapshot(REPO, 7)

    def test_confirm_refuses_recycled_identity_metadata_and_ref_races(self):
        old = host.snapshot(REPO, 7)
        for field, change in [
            ("pr_id", dict(id="PR_222")), ("title", dict(title="Edited")),
            ("author_id", dict(author=dict(databaseId=1003))),
            ("labels", dict(labels=dict(self.labels, nodes=[], totalCount=0))),
            ("head", dict(headRefOid=NEXT)), ("target", dict(baseRefOid=NEXT)),
            ("branch", dict(headRefName="another")), ("base_ref", dict(baseRefName="another")),
            ("policy", {}),
        ]:
            with self.subTest(field=field), patch.dict(self.pr, change), patch.dict(self.local):
                self.local[self.pr["headRefName"]] = self.pr["headRefOid"]
                self.local[self.pr["baseRefName"]] = self.pr["baseRefOid"]
                if field == "policy":
                    self.local["main"] = self.default["target"]["oid"] = NEXT
                self.remote = self.local.copy()
                with self.assertRaisesRegex(ValueError, field):
                    host.confirm(old)
        self.checks.assert_called_once()


class PathChecks(unittest.TestCase):
    """Run the gate's map reader, diff parser and exact-head evaluator over fake transports."""

    def setUp(self):
        self.live = dict(repo=REPO, policy=POLICY, target=TARGET, head=HEAD, required_checks=[])
        names = ["PathCI", "Missing", "Running", "Repeated", "OtherApp"]
        checks = {name: "app:99" for name in names}
        checks["OtherApp"] = "app:100"
        self.blob = json.dumps(dict(version=2, checks=checks, paths={"src/**": names})).encode()
        self.blob_status = 0
        self.diff = b"M\0src/z\0D\0docs/old\0A\0src/a\0"
        self.suite = dict(id="S1", app=dict(databaseId=99))
        runs = [("PathCI", "FAILURE"), ("Running", None), ("Repeated", "SUCCESS"),
                ("Repeated", "SUCCESS"), ("OtherApp", "SUCCESS")]
        self.runs = [dict(id=f"R{i}", databaseId=i, name=name, conclusion=conclusion,
                          status="COMPLETED" if conclusion else "IN_PROGRESS")
                     for i, (name, conclusion) in enumerate(runs, 1)]
        self.observed = HEAD
        self.enterContext(patch.dict(os.environ, {}, clear=True))
        self.enterContext(patch("subprocess.Popen", side_effect=AssertionError("unexpected process")))
        self.enterContext(patch("subprocess.run", side_effect=self.command))

    def command(self, argv, **kwargs):
        tool, *args = argv
        if tool == "bash" and args[-2] == "objects":
            output = b""
        elif tool == "bash":
            self.assertEqual(args[-4:], ["blob", "/trusted", POLICY, ".prdkit/memory/review-checks.json"])
            return subprocess.CompletedProcess(argv, self.blob_status, self.blob, b"")
        elif argv == ["git", "rev-parse", "--show-toplevel"]:
            output = b"/trusted\n"
        elif tool == "git":
            self.assertEqual(args[:3], ["-C", "/trusted", "diff"])
            self.assertEqual(args[-3:], [BASE, HEAD, "--"])
            output = self.diff
        else:
            self.assertEqual(argv[:5], ["gh", "api", "--hostname", "github.com", "graphql"])
            info = dict(hasNextPage=False, endCursor=None)
            if "PrdkitPathCheckSuites" in args[5]:
                self.assertEqual(args[-6:], ["-f", "owner=example", "-f", "name=project", "-f", f"head={HEAD}"])
                suites = dict(totalCount=1, nodes=[self.suite], pageInfo=info)
                data = dict(repository=dict(nameWithOwner=REPO, object=dict(oid=HEAD, checkSuites=suites)))
            else:
                self.assertIn("PrdkitPathCheckRuns", args[5])
                self.assertEqual(args[-2:], ["-f", "suite=S1"])
                runs = dict(totalCount=5, nodes=self.runs, pageInfo=info)
                data = dict(node=dict(self.suite, commit=dict(oid=self.observed),
                                      repository=dict(nameWithOwner=REPO), checkRuns=runs))
            output = json.dumps(dict(data=data)).encode()
        return subprocess.CompletedProcess(argv, 0, output)

    def test_observe_required_paths_even_without_branch_checks(self):
        states = {"Missing": "not started", "OtherApp": "wrong publisher", "PathCI": "failed",
                  "Repeated": "ambiguous binding", "Running": "not finished"}
        self.assertEqual(host.path_checks(self.live, BASE),
                         [dict(name=name, app=100 if name == "OtherApp" else 99,
                               paths=["src/a", "src/z"], state=state) for name, state in states.items()])

    def test_absent_and_legacy_maps_skip_host_and_diff(self):
        for self.blob_status, self.blob in [(5, b""), (0, b'{"**":["PathCI"]}')]:
            subprocess.run.reset_mock()
            self.assertEqual(host.path_checks(self.live, BASE), [])
            self.assertEqual(subprocess.run.call_count, 3)  # root, local objects, pinned blob

    def test_unavailable_policy_or_diff_is_not_empty_evidence(self):
        with self.assertRaises(ValueError):
            host.path_checks(self.live, "")
        self.blob_status = 1
        with self.assertRaisesRegex(ValueError, "trusted policy"):
            host.path_checks(self.live, BASE)
        self.blob_status = 0
        self.diff = b"M\0truncated"
        with self.assertRaisesRegex(ValueError, "net diff"):
            host.path_checks(self.live, BASE)
        self.blob = b""
        with self.assertRaisesRegex(ValueError, "review-checks.json"):
            host.path_checks(self.live, BASE)

    def test_stale_or_truncated_host_read_is_not_empty_evidence(self):
        self.observed = NEXT
        with self.assertRaisesRegex(ValueError, "stale head"):
            host.path_checks(self.live, BASE)
        self.observed = HEAD
        self.runs.pop()
        with self.assertRaisesRegex(ValueError, "truncated"):
            host.path_checks(self.live, BASE)


if __name__ == "__main__":
    unittest.main()
