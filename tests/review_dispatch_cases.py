"""Use the installed GitHub adapter with the real gate, Git inventory and package builder."""

from contextlib import chdir, redirect_stderr
import hashlib
import io
import json
from pathlib import Path
import subprocess
import sys
import tempfile
import unittest
from unittest.mock import patch

sys.path.insert(0, str(Path.cwd() / ".prdkit/scripts/bash"))
import review_dispatch as dispatch
import review_handoff as handoff


def git(*args):
    return subprocess.check_output(["git", *args], text=True).strip()


class DispatchCases(unittest.TestCase):
    def setUp(self):
        scratch = tempfile.TemporaryDirectory()
        self.addCleanup(scratch.cleanup)
        self.directory = Path(scratch.name)
        self.change = "001-reviewed"
        self.head = git("rev-parse", "HEAD")
        target = git("rev-parse", "origin/main")
        self.live = dict(repo="owner/repo", number=7, pr_id="PR_11", author_id=77, head=self.head, base_ref="main",
                         branch="feat/work", target=target, policy=target, title="[T1] Example", labels=["T1"],
                         fetched_at="2026-01-01T10:00:00Z", required_checks=[
                             dict(name="Docs", status="NOT_STARTED", conclusion=None),
                             dict(name="Tests", status="IN_PROGRESS", conclusion=None),
                             dict(name="Build", status="COMPLETED", conclusion="FAILURE")])
        self.plan = dict(change=self.change, repo="owner/repo", number=7, pr_id="PR_11", head=self.head,
                         lenses={lens: dict(worker=lens + "-reader", publisher=publisher, runner="reviewer",
                                            valid_until="2099-12-30T00:00:00Z")
                                 for lens, publisher in [("code", "bot:1001"), ("design", "user:1004")]})
        self.records = [dict(change=self.change, kind="maker", worker="builder", sha=self.head,
                             name=git("show", "-s", "--format=%an"), email=git("show", "-s", "--format=%ae")),
                        dict(change=self.change, kind="input-author", worker="advisor")]
        self.output = Path(".prdkit/cache/evidence") / self.change / "reviews"
        self.observe = self.enterContext(patch.object(dispatch, "snapshot", return_value=self.live))
        self.confirm = self.enterContext(patch.object(dispatch, "confirm"))

    def prepare(self, **options):
        (self.directory / "assignments.json").write_text(json.dumps(self.plan))
        self.ledger = self.directory / f"{self.change}.jsonl"
        self.ledger.write_text("".join(json.dumps(row) + "\n" for row in self.records))
        return dispatch.dispatch(self.change, "owner/repo", 7, self.directory, **options)

    def test_focus_briefs_bind_every_assigned_view(self):
        result = self.prepare(focus=True)
        folder = Path(result["directory"])
        self.assertEqual(set(result["sha256"]), set(self.plan["lenses"]))
        for lens in result["sha256"]:
            brief = (folder / f"{lens}.txt").read_text()
            self.assertIn(f"focus/lens-{lens}.md", brief)
            self.assertIn("full review takes precedence", brief)
            self.assertIn("Reason:", (folder.parent / f"focus/lens-{lens}.md").read_text())
            self.assertIn("Full review of the entire change.", brief)
            self.assertIn(self.head, (folder.parent / f"focus/lens-{lens}.md").read_text())
        (folder.parent / "focus/lens-design.md").write_text("different")
        with self.assertRaisesRegex(ValueError, "package changed"):
            handoff.verify(folder / "code.txt", result["sha256"]["code"], "code-reader", self.directory)

    def test_shadow_never_shortens_legacy_review(self):
        result = self.prepare(focus=True, policy_shadow="unknown")
        folder = Path(result["directory"])
        view = json.loads((folder.parent / "focus/policy.json").read_bytes())
        self.assertEqual(view["policy_at"], self.live["policy"])
        self.assertEqual(view["lenses"], sorted(self.plan["lenses"]))
        self.assertEqual(view["fallback"], "no trusted reading map")
        self.assertEqual(view["preview_bytes"], view["full_bytes"])
        for lens in self.plan["lenses"]:
            self.assertIn("ALL mandatory reads", (folder / f"{lens}.txt").read_text())

    def test_one_round_two_lenses_and_unchanged_head_after_target_advance(self):
        self.assertNotEqual(git("merge-base", "origin/main", "HEAD"), self.live["target"])
        result = self.prepare()
        self.confirm.assert_called_once_with(self.live)
        folder = Path(result["directory"])
        self.assertEqual(set(result["sha256"]), {"code", "design"})
        for lens in result["sha256"]:
            brief = folder / f"{lens}.txt"
            body = brief.read_text()
            for value in (self.head, "declared T1, effective T3", "EXCLUDED: advisor", "EXCLUDED: builder",
                          "NOT_STARTED", "IN_PROGRESS", "FAILURE", "path " if lens == "code" else "requires design"):
                self.assertIn(value, body)
            self.assertEqual(brief.stat().st_mode & 0o222, 0)
            digest = hashlib.sha256(brief.read_bytes()).hexdigest()
            self.assertEqual(digest, result["sha256"][lens])
            self.assertEqual(brief.with_suffix(".txt.sha256").read_text(), f"{digest}  {brief.name}\n")
        self.assertIn("**Tier**", (folder.parent / "diff.patch").read_text())

    def test_assignment_rigor_is_an_assertion_against_trusted_policy(self):
        route = self.plan["lenses"]["code"]
        before = set(self.output.glob("round-*"))
        for value in ("light", "unknown", "FULL", None, True, ["full"]):
            route["expected_rigor"] = value
            with self.assertRaisesRegex(ValueError, "code.*trusted.*full"):
                self.prepare()
        self.assertEqual(set(self.output.glob("round-*")), before)
        route["expected_rigor"] = "full"
        result = self.prepare()
        for lens in self.plan["lenses"]:
            brief = (Path(result["directory"]) / f"{lens}.txt").read_text()
            self.assertIn("Block PASS: Critical, High, Medium", brief)
            self.assertIn("--rigor full", brief)
            self.assertIn("Trusted policy: " + self.live["policy"], brief)
        self.assertIn("Block PASS: Critical, High.", dispatch.severity_note("light"))
        with self.assertRaisesRegex(ValueError, "trusted"):
            dispatch.severity_note("unknown")

    def test_race_after_build_never_exposes_a_brief(self):
        before = set(self.output.glob("round-*/dispatch"))
        self.confirm.side_effect = ValueError("head moved")
        with self.assertRaisesRegex(ValueError, "head moved"):
            self.prepare()
        self.confirm.side_effect = lambda _: self.ledger.write_text("")
        with self.assertRaisesRegex(ValueError, "records or assignments changed"):
            self.prepare()
        self.assertEqual(set(self.output.glob("round-*/dispatch")), before)

    def test_change_during_private_staging(self):
        before = set(self.output.glob("round-*/dispatch"))
        original = Path.chmod

        def append(path, mode, **kwargs):
            original(path, mode, **kwargs)
            if path.name == "code.txt":
                with self.ledger.open("a") as out:
                    print(json.dumps(dict(change=self.change, worker="design-reader", kind="patch-only")), file=out)

        with patch.object(Path, "chmod", append), self.assertRaisesRegex(ValueError, "records or assignments changed"):
            self.prepare()
        with patch.object(dispatch, "fresh", side_effect=[None, ValueError("Renew design")]), \
                self.assertRaisesRegex(ValueError, "Renew design"):
            self.prepare()
        self.assertEqual(set(self.output.glob("round-*/dispatch")), before)

    def test_registered_reviewer_and_distinct_runtime_worker(self):
        route = self.plan["lenses"]["code"]
        for identity in ("implementation", "duplicate", "absent", "1e3", "9007199254740993"):
            route["worker"] = identity
            with self.assertRaisesRegex(ValueError, "registered reviewer"):
                self.prepare()
        route.update(reviewer="9007199254740993", worker="run-22")
        with self.assertRaisesRegex(ValueError, "registered reviewer"):
            self.prepare()
        route.update(reviewer="code-reader", worker="implementation")
        with self.assertRaisesRegex(ValueError, "conflicts"):
            self.prepare()
        route["worker"] = "run-22"
        self.prepare()
        self.records.append(dict(kind="patch-only", change=self.change, worker="run-22"))
        with redirect_stderr(io.StringIO()), self.assertRaisesRegex(ValueError, "attribution"):
            self.prepare()

    def test_numeric_publisher_identity_and_path_checks(self):
        self.live["author_id"] = 1001
        with self.assertRaisesRegex(ValueError, "PR author"):
            self.prepare()
        self.live["author_id"] = 77
        real_policy = dispatch.review_policy

        def owner_alias(*args):
            return dict(real_policy(*args), owners=["user:1001"])

        with patch.object(dispatch, "review_policy", side_effect=owner_alias):
            with self.assertRaisesRegex(ValueError, "mapped non-owner"):
                self.prepare()
        self.live["required_checks"] = []
        rows = [dict(name="PathCI", app=99, state="failed", paths=["specs/changes/001-reviewed.md"])]
        with patch.object(dispatch, "path_checks", return_value=rows) as observe:
            result = self.prepare()
        observe.assert_called_once_with(self.live, git("merge-base", "origin/main", "HEAD"))
        self.assertIn(dispatch.canonical(rows), (Path(result["directory"]) / "code.txt").read_text())

    def test_gate_selects_the_carrier_not_the_input_plan(self):
        # Add a second record on a disposable commit without moving the checkout.
        index = self.directory / "index"
        with patch.dict("os.environ", GIT_INDEX_FILE=str(index)):
            git("read-tree", self.head)
            blob = git("rev-parse", self.head + ":specs/changes/001-reviewed.md")
            git("update-index", "--add", "--cacheinfo", f"100644,{blob},specs/changes/002-second.md")
            extra = git("commit-tree", git("write-tree"), "-p", self.head, "-m", "Two new records")
        self.live["head"] = self.plan["head"] = extra
        self.records.append(dict(self.records[0], sha=extra))
        with self.assertRaisesRegex(ValueError, "unique change record"):
            self.prepare()
        self.live["branch"] = "002-second"
        with self.assertRaisesRegex(ValueError, "selected by the PR gate"):
            self.prepare()
        self.confirm.assert_not_called()

    def test_ambiguity_is_reported_even_with_other_failures(self):
        self.live["labels"] = []
        self.plan["lenses"]["code"]["publisher"] = "user:1003"
        self.records.append(dict(self.records[0], worker="other"))
        for state in ("Ambiguous", "Missing"):
            with redirect_stderr(io.StringIO()) as errors, self.assertRaisesRegex(ValueError, "attribution"):
                self.prepare()
            self.assertIn(f"{state} maker", errors.getvalue())
            self.assertIn(f"UNATTRIBUTED: {self.head[:8]} T1 record", errors.getvalue())
            self.assertIn("EXCLUDED: advisor", errors.getvalue())
            self.records = [row for row in self.records if row["kind"] != "maker"]

    def test_excluded_worker_and_unattributed_commit_reported_together(self):
        self.records.pop(0)
        self.plan["lenses"]["code"]["worker"] = "advisor"
        with redirect_stderr(io.StringIO()) as errors, self.assertRaisesRegex(ValueError, "attribution"):
            self.prepare()
        self.assertIn("Reviewer advisor is excluded", errors.getvalue())
        self.assertIn(f"UNATTRIBUTED: {self.head[:8]} T1 record", errors.getvalue())
        self.confirm.assert_not_called()

    def test_tier_mismatch_wrong_publisher_and_expired_route(self):
        self.live["labels"] = ["T1", "tier:T3"]
        with self.assertRaisesRegex(ValueError, "title marker"):
            self.prepare()
        self.live["labels"] = ["T1"]
        route = self.plan["lenses"]["design"]
        route["publisher"] = "user:1003"
        with self.assertRaisesRegex(ValueError, "mapped non-owner"):
            self.prepare()
        route.update(publisher="user:1004", valid_until="2000-01-01T00:00:00Z")
        with self.assertRaisesRegex(ValueError, "Renew design"):
            self.prepare()
        self.confirm.assert_not_called()

    def test_coauthor_assignment_and_recycled_pr(self):
        self.records[0]["coauthors"] = {"Contributor <other@example.org>": "design-reader"}
        with redirect_stderr(io.StringIO()) as errors, self.assertRaisesRegex(ValueError, "attribution"):
            self.prepare()
        self.assertIn("Reviewer design-reader is excluded", errors.getvalue())
        self.live["pr_id"] = "PR_other"
        with self.assertRaisesRegex(ValueError, "PR ID"):
            self.prepare()

    def issue(self):
        result = self.prepare()
        brief = Path(result["directory"]) / "code.txt"
        self.enterContext(patch.object(handoff, "confirm", self.confirm))
        self.own = self.directory / "own.json"
        self.own.write_text(json.dumps(dict(worker="code-reader", commits=[])))
        flags = [str(brief), "--sha256", result["sha256"]["code"], "--worker", "code-reader",
                 "--inputs", str(self.directory), "--out", str(self.directory / "result"), "--own", str(self.own)]
        return brief, flags

    def exclude_on_confirm(self):
        def append(_):
            with self.ledger.open("a") as out:
                print(json.dumps(dict(change=self.change, worker="code-reader", kind="patch-only")), file=out)

        calls = iter((lambda _: None, append))
        self.confirm.side_effect = lambda live: next(calls)(live)

    def test_scoped_maker_instructions_and_stale_target(self):
        source = self.directory / "job.json"
        plan = dict(self.plan, kind="base-update", runner="implementation", worker="builder",
                    target=self.live["target"], policy=self.live["policy"], task="Verify the strict-base rule",
                    valid_until="2099-12-30T00:00:00Z")
        del plan["lenses"]
        self.enterContext(patch.object(handoff, "snapshot", self.observe))
        self.enterContext(patch.object(handoff, "confirm", self.confirm))
        for kind, instruction in [("base-update", "Preserve an eligible head"), ("implementation", "maker row")]:
            plan["kind"] = kind
            source.write_text(json.dumps(plan))
            result = handoff.main(["maker-brief", str(source), "--out", str(self.directory / kind)])
            path = Path(result["brief"])
            self.assertIn(instruction, path.read_text())
            self.assertIn("Effective tier: T3", path.read_text())
            self.assertEqual(dispatch.sha256(path.read_bytes()), result["sha256"])
            self.assertEqual(path.stat().st_mode & 0o222, 0)
        destination = self.directory / "stale"
        self.live["target"] = "b" * 40
        with self.assertRaisesRegex(ValueError, "binding changed"):
            handoff.main(["maker-brief", str(source), "--out", str(destination)])
        self.assertFalse(destination.exists())

    def test_setup_exact_head_and_maker_record(self):
        maker = self.directory / "maker.json"
        maker.write_text(json.dumps(dict(change=self.change, worker="builder", sha=self.head)))
        row = handoff.main(["maker-row", str(maker)])
        self.assertEqual(row["worker"], "builder")
        self.assertTrue(dispatch.oid(row["patch_id"]))
        self.records[0] = row
        _, flags = self.issue()
        command = ["review-setup", *flags]
        actual = handoff.run_git

        def transport(*args, **kwargs):
            if args[0] == "fetch":
                self.assertEqual(args[-2:], ("origin", self.head))
                args = (*args[:-2], str(Path.cwd()), self.head)
            return actual(*args, **kwargs)

        with patch.object(handoff, "run_git", side_effect=transport):
            self.own.write_text(json.dumps(dict(worker="code-reader", commits=[self.head])))
            with self.assertRaisesRegex(ValueError, "commit overlap"):
                handoff.main(command)
            self.own.write_text(json.dumps(dict(worker="code-reader", commits=[])))
            result = handoff.main(command)
        worktree = Path(result["directory"])
        try:
            self.assertEqual(git("-C", worktree, "rev-parse", "HEAD"), self.head)
            self.assertEqual(git("-C", worktree, "branch", "--show-current"), "")
            self.assertEqual((worktree / f"specs/changes/{self.change}.md").stat().st_mode & 0o222, 0)
            check = ["review-check", *flags]
            check[check.index("--out")] = "--worktree"
            for _ in range(2):
                receipt = handoff.main(check)
                self.assertEqual(receipt["head"], self.head)
                self.assertEqual(receipt["worker"], "code-reader")
                self.assertEqual(receipt["lens"], "code")
                self.assertEqual(receipt["policy"], self.live["policy"])
                self.assertEqual(receipt["brief_sha256"], flags[flags.index("--sha256") + 1])
            with self.assertRaisesRegex(ValueError, "worktree"):
                handoff.main([str(Path.cwd()) if arg == str(worktree) else arg for arg in check])
            with self.assertRaisesRegex(ValueError, "worktree"):
                handoff.main([str(worktree / "specs") if arg == str(worktree) else arg for arg in check])
            with self.assertRaisesRegex(ValueError, "assigned worker"):
                handoff.main(["other" if arg == "code-reader" else arg for arg in check])
            self.confirm.side_effect = [None, ValueError("head moved")]
            with self.assertRaisesRegex(ValueError, "head moved"):
                handoff.main(check)
            self.confirm.side_effect = None
            record = f"specs/changes/{self.change}.md"
            git("-C", worktree, "update-index", "--assume-unchanged", record)
            with self.assertRaisesRegex(ValueError, "sparse"):
                handoff.main(check)
            git("-C", worktree, "update-index", "--no-assume-unchanged", record)
            worktree.chmod(0o700)
            with self.assertRaisesRegex(ValueError, "writable"):
                handoff.main(check)
            (worktree / "unexpected").touch()
            with self.assertRaisesRegex(ValueError, "content"):
                handoff.main(check)
            (worktree / "unexpected").unlink()
        finally:
            worktree.chmod(0o700)
            for path in worktree.rglob("*"):
                if path.is_dir() and not path.is_symlink():
                    path.chmod(0o700)
            git("worktree", "remove", worktree)

    def test_restart_requires_empty_submodules_even_when_ignored(self):
        project = self.directory / "project"
        view = self.directory / "view"
        git("init", "-q", project)
        with chdir(project):
            git("config", "user.name", "Fixture")
            git("config", "user.email", "fixture@example.org")
            git("commit", "-qm", "Initial", "--allow-empty")
            pin = git("rev-parse", "HEAD")
            Path(".gitmodules").write_text('[submodule "kit"]\n\tpath = kit files\n\turl = ./kit\n\tignore = all\n')
            git("add", ".gitmodules")
            git("update-index", "--add", "--cacheinfo", f"160000,{pin},kit files")
            git("commit", "-qm", "Pin kit")
            head = git("rev-parse", "HEAD")
            git("worktree", "add", "-q", "--detach", view, head)
            binding = dict(live=dict(head=head, policy=head), change=self.change, lens="code",
                           assignment=dict(worker="code-reader"), base=pin, since=None)
            kit = view / "kit files"
            try:
                for item in [*view.rglob("*"), view]:
                    item.chmod(item.stat().st_mode & 0o555)
                self.assertEqual(handoff.check_launch(binding, view, "digest")["head"], head)
                kit.chmod(0o700)
                git("clone", "-q", "--local", project, kit)
                git("-C", kit, "checkout", "-q", "--detach", pin)
                (kit / "local.txt").write_text("Local notes\n")
                for item in [*kit.rglob("*"), kit]:
                    item.chmod(item.stat().st_mode & 0o555)
                self.assertEqual(git("-C", view, "status", "--porcelain", "--ignored"), "")
                with self.assertRaisesRegex(ValueError, "submodule"):
                    handoff.check_launch(binding, view, "digest")
            finally:
                for item in [view, *view.rglob("*")]:
                    if item.is_dir():
                        item.chmod(0o700)

    def test_setup_refuses_skipped_paths_and_final_ledger_append(self):
        _, flags = self.issue()
        destination = self.directory / "result"
        actual = handoff.run_git
        record = f"specs/changes/{self.change}.md"

        def transport(*args, **kwargs):
            if args[0] == "fetch":
                args = (*args[:-2], str(Path.cwd()), self.head)
            result = actual(*args, **kwargs)
            if args[0] == "worktree" and sparse:
                git("-C", destination, "update-index", "--skip-worktree", record)
                (destination / record).unlink()
            return result

        for sparse, refusal in [(True, "sparse"), (False, "records or assignments changed")]:
            if not sparse:
                self.exclude_on_confirm()
            try:
                with patch.object(handoff, "run_git", side_effect=transport), self.assertRaisesRegex(ValueError, refusal):
                    handoff.main(["review-setup", *flags])
                self.assertEqual(git("ls-files", "-t", record), "H " + record)
            finally:
                destination.chmod(0o700)
                for path in destination.rglob("*"):
                    if path.is_dir() and not path.is_symlink():
                        path.chmod(0o700)
                git("worktree", "remove", destination)

    def test_delivery_lints_before_sealing_and_requires_a_fresh_binding(self):
        _, flags = self.issue()
        original = self.directory / "original"
        report = self.directory / "returned"
        header = (f"# Review report\n\nReviewer: code-reader\nBase: {git('merge-base', 'HEAD', 'origin/main')}\n"
                  f"Head: {self.head}\nSince: initial\nScope: code\nModel: reviewer\n\n")
        original.write_text(header + "## Findings\n")
        valid = header + "Lens: code\n\n## Findings\nVerdict: PASS\nCounts: 0 critical, 0 high, 0 medium, 0 low\n"
        command = ["review-deliver", str(report), *flags, "--scaffold", str(original)]
        for invalid in [valid.replace("0 high", "1 high"), valid.replace("Lens: code", "Lens: design"),
                        valid.replace(self.head, "b" * 40)]:
            report.write_text(invalid)
            with self.assertRaises(ValueError):
                handoff.main(command)
        report.write_bytes(valid.encode().replace(b"## Findings", b"\xff\n## Findings"))
        with self.assertRaises(UnicodeDecodeError):
            handoff.main(command)
        report.write_text(valid)
        previous = git("commit-tree", "HEAD^{tree}", "-p", "HEAD^", "-m", "Earlier work")
        self.own.write_text(json.dumps(dict(worker="code-reader", commits=[previous])))
        with self.assertRaisesRegex(ValueError, "patch overlap"):
            handoff.main(command)
        self.own.write_text(json.dumps(dict(worker="code-reader", commits=[])))
        ledger = self.ledger.read_bytes()
        self.exclude_on_confirm()
        with self.assertRaisesRegex(ValueError, "records or assignments changed"):
            handoff.main(command)
        self.ledger.write_bytes(ledger)
        self.confirm.side_effect = [None, ValueError("head moved")]
        with self.assertRaisesRegex(ValueError, "head moved"):
            handoff.main(command)
        self.assertFalse((self.directory / "result").exists())
        self.confirm.side_effect = None
        receipt = handoff.main(command)
        self.assertEqual(receipt["commit_id"], self.head)
        self.assertEqual(receipt["publisher"], "bot:1001")
        self.assertEqual(receipt["sha256"], hashlib.sha256(valid.encode()).hexdigest())
        self.assertEqual(Path(receipt["report"]).stat().st_mode & 0o222, 0)

    def test_package_and_brief_tampering(self):
        brief, flags = self.issue()
        command = ["review-setup", *flags]
        (brief.parent.parent / "diff.patch").write_text("replaced\n")
        with self.assertRaisesRegex(ValueError, "package changed"):
            handoff.main(command)
        brief.chmod(0o644)
        brief.write_bytes(b"replaced")
        brief.chmod(0o444)
        sidecar = brief.with_suffix(".txt.sha256")
        sidecar.chmod(0o644)
        sidecar.write_text(f"{hashlib.sha256(brief.read_bytes()).hexdigest()}  code.txt\n")
        with self.assertRaisesRegex(ValueError, "brief changed"):
            handoff.main(command)


if __name__ == "__main__":
    unittest.main()
