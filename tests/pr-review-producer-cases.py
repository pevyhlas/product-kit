"""Offline Git and GitHub observations for both producer subjects."""

from copy import deepcopy
import json
import os
from pathlib import Path
import subprocess
import sys
import tempfile
import unittest


WORKFLOW = ".github/workflows/verify.yml"
DEPENDENCY = ".github/actions/verify/action.yml"
CHECK = "Verification"
CHECK_ID = 151022415101
REPO = "owner/repo"
TARGET_REF = "refs/heads/main"
HEAD_BRANCH = "feat/producer"
SUITE = "CS_producer"
PR_CREATED = "2026-01-01T00:00:00Z"
EARLIER_RUN = "2025-12-31T23:59:59Z"


def records(head, kind, branch, head_repo=42, substitution="valid"):
    event = "pull_request" if kind == "head" else "merge_group"
    repository = dict(id=42, full_name=REPO)
    check = dict(id="CR_verification", databaseId=CHECK_ID, name=CHECK,
                 status="COMPLETED", conclusion="SUCCESS")
    attempt = dict(id=101, repository=repository, head_repository=dict(id=head_repo), check_suite_node_id=SUITE,
                   event=event, path=WORKFLOW, head_branch=branch, head_sha=head,
                   workflow_id=102, run_attempt=3, status="completed",
                   pull_requests=[dict(number=7, head=dict(ref=branch, repo=dict(id=head_repo)),
                                        base=dict(ref="main", repo=repository, sha="mutable-not-used"))])
    if kind == "head":
        attempt.update(created_at=PR_CREATED, run_started_at="2026-01-01T01:00:00Z")
    job = dict(id=421987654321, run_id=101, run_attempt=3, head_sha=head, name=CHECK, status="completed",
               conclusion="success", check_run_url=f"https://api.github.com/repos/{REPO}/check-runs/{CHECK_ID}")
    if substitution == "substituted":
        attempt["path"] = ".github/workflows/impostor.yml"
    if substitution == "wrong-pr":
        attempt["pull_requests"][0]["number"] = 9
    if substitution == "missing-association":
        attempt["pull_requests"] = []
    if substitution == "earlier-run":
        attempt["created_at"] = EARLIER_RUN
    return check, attempt, job


def stub(root, head, kind, branch, substitution):
    check, attempt, job = records(head, kind, branch, substitution=substitution)
    directory = Path(root)
    (directory / "check-suites").mkdir(exist_ok=True)
    (directory / "check-suites" / f"{head}.json").write_text(json.dumps({
        SUITE: dict(app=dict(databaseId=15368), workflowRun=dict(resourcePath=f"/{REPO}/actions/runs/101"),
                    runs=[check]),
    }))
    for route, data in {
        "actions_runs_101": attempt,
        "actions_runs_101_attempts_3": attempt,
        "actions_runs_101_jobs_filter_all_per_page_100": [dict(jobs=[job], total_count=1)],
    }.items():
        (directory / "routes" / f"{route}.json").write_text(json.dumps(data))


def declaration():
    return dict(version=2, github=dict(repository=REPO, repository_id=42, target=TARGET_REF,
                                       recorded_review=dict(path=".github/workflows/recorded.yml",
                                                            sha="1a" * 20, source_repository="self"),
                                       rulesets=dict(branch=8, recorded_review=9), expected_bypass_actors=[]),
                required_checks={CHECK: "app:15368"},
                producers={CHECK: dict(workflow=WORKFLOW, job=CHECK, paths=[DEPENDENCY],
                                       subjects=["head", "group"], source="reviewed-delta")})


def protected_policy():
    return dict(declaration(), apps={CHECK: 15368}, paths={}, required_checks={CHECK: 15368})


def subject_for(kind, start, head, target, recorded_head, head_repo=42):
    branch = HEAD_BRANCH if kind == "head" else "gh-readonly-queue/main/pr-7-a"
    member = dict(start=start, head=recorded_head, reviewed=True, change="007-producer",
                  step=head, pr=7, head_repo=head_repo)
    if kind == "head":
        member["created_at"] = PR_CREATED
    return dict(kind=kind, repo=REPO, repo_id=42, target_ref=TARGET_REF, target=target,
                head=head, head_branch=branch, policy=target, members=[member])


def host_for(subject, head_repo=42, substitution="valid"):
    check, attempt, job = records(subject["head"], subject["kind"], subject["head_branch"], head_repo, substitution)
    return dict(checks=[(SUITE, 15368, check)],
                runs={SUITE: (101, deepcopy(attempt), attempt, {CHECK_ID: job}, deepcopy(attempt))})


def fake_case(kind="head", *, head_repo=42):
    start, head, target, group, workflow, dependency, reviewed = (f"{i:02x}" * 20 for i in range(10, 17))
    before = {WORKFLOW: ("100644", workflow), DEPENDENCY: ("100644", dependency)}
    after = before | {WORKFLOW: ("100644", reviewed)}
    subject = subject_for(kind, start, head if kind == "head" else group, target, head, head_repo)
    delta = {WORKFLOW.encode(): (b"100644", b"100644", workflow.encode(), reviewed.encode())}
    evidence = dict(version=1, base=start, history=[start, target], rename_overlap=None,
                    trees={start: before.copy(), head: after.copy(), target: before.copy(), group: after.copy()},
                    changed_paths={WORKFLOW}, deltas=[(delta, delta.copy())], host=host_for(subject, head_repo))
    return subject, evidence


class ProducerReplay(unittest.TestCase):
    def assert_hold(self, subject, evidence, reason, policy=None):
        from review_producers import evaluate

        result = evaluate(protected_policy() if policy is None else policy, subject, evidence)
        self.assertEqual(result["result"], "hold", result)
        self.assertIn(reason, result["reason"])

    def test_exact_head_and_group_run_attempt_job_and_source(self):
        from review_producers import evaluate

        policy = protected_policy()
        for kind, event in (("head", "pull_request"), ("group", "merge_group")):
            with self.subTest(kind=kind):
                subject, evidence = fake_case(kind)
                result = evaluate(policy, subject, evidence)
                self.assertEqual(result["result"], "pass", result)
                proof, = result["checks"]
                self.assertEqual((proof["event"], proof["run"], proof["attempt"], proof["check"]),
                                 (event, 101, 3, CHECK_ID))
                self.assertEqual(proof["sources"], evidence["trees"][subject["head"]])

            subject, evidence = fake_case(kind)
            evidence["host"] = host_for(subject, substitution="substituted")
            self.assert_hold(subject, evidence, "workflow source")
            for record, changes, reason in [
                (2, {"path": ".github/workflows/substitute.yml"}, "workflow source"),
                (4, {"run_attempt": 4}, "attempt"),
            ]:
                with self.subTest(kind=kind, changes=changes):
                    subject, evidence = fake_case(kind)
                    evidence["host"]["runs"][SUITE][record].update(changes)
                    self.assert_hold(subject, evidence, reason)
            subject, evidence = fake_case(kind)
            evidence["host"]["runs"][SUITE][3][CHECK_ID]["name"] = "Unrelated job"
            self.assert_hold(subject, evidence, "required job")
            subject, evidence = fake_case(kind)
            evidence["host"]["checks"][0][2]["databaseId"] %= 2**32
            self.assert_hold(subject, evidence, "Cannot match the check run to an Actions job")
            subject, evidence = fake_case(kind)
            subject["members"][0]["reviewed"] = False
            self.assert_hold(subject, evidence, "old-policy approval")

    def test_coverage_adapter_cannot_waive_required_checks(self):
        from review_producers import evaluate

        for kind in ("head", "group"):
            with self.subTest(kind=kind):
                subject, evidence = fake_case(kind)
                evidence["coverage"] = dict(adapter=dict(version=1, sha256="12" * 32), subject=subject, checks=[])
                self.assert_hold(subject, evidence, "Unverified input coverage adapter")
                pinned = dict(protected_policy(), coverage_adapter=dict(version=1, sha256="ab" * 32))
                self.assert_hold(subject, evidence, "Unverified input coverage adapter", pinned)
                evidence["coverage"]["adapter"] = pinned["coverage_adapter"]
                self.assertEqual(evaluate(pinned, subject, evidence)["result"], "pass")
                evidence["host"]["checks"] = []
                self.assert_hold(subject, evidence, "Missing required Actions check", pinned)
        conditional = dict(protected_policy(), paths={WORKFLOW: ["Path verification"]},
                           apps={CHECK: 15368, "Path verification": 15368})
        subject, evidence = fake_case()
        self.assert_hold(subject, evidence,
                         "Missing producer declaration for required Actions check Path verification", conditional)

    def test_pr_association_requires_exact_pr_repository_and_target(self):
        from review_producers import evaluate

        subject, evidence = fake_case(head_repo=12345)
        self.assertEqual(evaluate(protected_policy(), subject, evidence)["result"], "pass")
        for control, reason in (("wrong-pr", "not associated with this PR"),
                                ("missing-association", "GitHub did not report a PR association")):
            subject, evidence = fake_case()
            evidence["host"] = host_for(subject, substitution=control)
            self.assert_hold(subject, evidence, reason)
        for change, reason in [
            (lambda attempt: attempt["pull_requests"][0].update(number=999), "not associated with this PR"),
            (lambda attempt: attempt.update(pull_requests=[]), "GitHub did not report a PR association"),
            (lambda attempt: attempt.pop("pull_requests"), "GitHub did not report a PR association"),
            (lambda attempt: attempt["pull_requests"][0]["base"].update(ref="release"), "not associated with this PR"),
            (lambda attempt: attempt["pull_requests"][0]["head"]["repo"].update(id=54321), "not associated with this PR"),
            (lambda attempt: attempt["pull_requests"].append(dict(number=999)), "ambiguous PR association"),
        ]:
            with self.subTest(refusal=reason):
                subject, evidence = fake_case(head_repo=12345)
                change(evidence["host"]["runs"][SUITE][2])
                self.assert_hold(subject, evidence, reason)
        evidence["host"] = dict(error="Producer proof GitHub call limit exceeded.")
        self.assert_hold(subject, evidence, "GitHub call limit")
        subject, evidence = fake_case()
        subject["members"][0]["head"] = evidence["base"]
        self.assert_hold(subject, evidence, "recorded head")

    def test_pr_lifetime_uses_original_run_not_later_attempt(self):
        from review_producers import evaluate

        subject, evidence = fake_case()
        evidence["host"] = host_for(subject, substitution="earlier-run")
        # A later attempt can have its own created_at even on a reassociated run.
        run = evidence["host"]["runs"][SUITE]
        run[2]["created_at"] = "2026-01-01T01:00:01Z"
        self.assert_hold(subject, evidence, "created before this PR opened")
        for timestamp in (None, "2026-01-01T00:00:00", "2026-02-31T00:00:00Z"):
            for record in (run[1], run[4]):
                record["created_at"] = timestamp
            self.assert_hold(subject, evidence, "invalid PR or workflow run created_at")
        run[4]["created_at"] = "2026-01-01T00:00:01Z"
        self.assert_hold(subject, evidence, "run creation time changed")
        run[1]["created_at"] = run[4]["created_at"]
        self.assertEqual(evaluate(protected_policy(), subject, evidence)["result"], "pass")
        del subject["members"][0]["created_at"]
        self.assert_hold(subject, evidence, "invalid PR or workflow run created_at")

    def test_target_or_prior_tip_producer_drift_holds_before_host_proof(self):
        from review_producers import UPDATE

        for location in ("current target", "past target tip"):
            for entry in (None, ("100644", "ab" * 20)):
                with self.subTest(location=location, entry=entry):
                    subject, evidence = fake_case()
                    tip = subject["target"]
                    if location == "past target tip":
                        tip = "bc" * 20
                        evidence["trees"][tip] = evidence["trees"][subject["target"]].copy()
                        evidence["history"].append(tip)
                    evidence["trees"][tip][DEPENDENCY] = entry
                    evidence["host"] = dict(error="fixture host unavailable")
                    self.assert_hold(subject, evidence, UPDATE)

    def test_group_rejects_replaced_deltas_and_combined_producer_edits(self):
        subject, evidence = fake_case("group")
        own, applied = evidence["deltas"][0]
        evidence["deltas"][0] = (own, applied | {b"extra.txt": next(iter(applied.values()))})
        self.assert_hold(subject, evidence, "differs from the delta applied")

        subject, evidence = fake_case("group")
        first = subject["members"][0]
        next_group = "bc" * 20
        subject["members"].append(dict(first, start=first["step"], head=next_group, step=next_group,
                                       change="008-other"))
        subject["head"] = next_group
        own, applied = evidence["deltas"][0]
        unrelated = {b"ordinary.txt": next(iter(applied.values()))}
        evidence["deltas"].append((unrelated, unrelated.copy()))
        self.assert_hold(subject, evidence, "own merge group")


def git_cases():
    from review_producers import Collector, UPDATE, evaluate

    with tempfile.TemporaryDirectory() as work:
        root = Path(work)
        clean_env = {key: value for key, value in os.environ.items() if not key.startswith("GIT_")}
        env = dict(clean_env, GIT_CONFIG_GLOBAL=os.devnull, GIT_CONFIG_NOSYSTEM="1", GIT_ALLOW_PROTOCOL="",
                   GIT_AUTHOR_NAME="Fixture", GIT_COMMITTER_NAME="Fixture",
                   GIT_AUTHOR_EMAIL="fixture@example.invalid", GIT_COMMITTER_EMAIL="fixture@example.invalid")

        def git(*args):
            return subprocess.check_output(("git", "-C", root, *args), env=env, text=True).strip()

        def write(path, content):
            file = root / path
            file.parent.mkdir(parents=True, exist_ok=True)
            file.write_text(content)

        def commit(message):
            git("add", "-A")
            git("commit", "-qm", message)
            return git("rev-parse", "HEAD")

        def tree_commit(tree, *parents):
            args = [arg for parent in parents for arg in ("-p", parent)]
            return git("commit-tree", f"{tree}^{{tree}}", *args, "-m", "fixture tree")

        git("init", "-q")
        write(WORKFLOW, "original workflow")
        write(DEPENDENCY, "original dependency")
        start = commit("review baseline")
        write(WORKFLOW, "reviewed workflow")
        head = commit("reviewed CI delta")
        git("checkout", "-q", "--detach", start)
        write("README.md", "updated target")
        protected = commit("non-producer target update")
        git("merge", "-q", "--no-edit", "--no-ff", head)
        group = git("rev-parse", "HEAD")
        write("extra.txt", "unreviewed group edit")
        extra_group = tree_commit(commit("extra edit"), protected, head)

        git("checkout", "-q", "--detach", protected)
        write(DEPENDENCY, "target changed dependency")
        target_edit = commit("changed local action on target")
        (root / DEPENDENCY).unlink()
        target_delete = commit("deleted local action on target")
        write(DEPENDENCY, "original dependency")
        target_revert = commit("restored original dependency")
        extra_source = ".github/workflows/shared.yml"
        write(extra_source, "target added a previously absent source")
        target_add = commit("added a source on target")
        unrelated = tree_commit(protected)
        collector = Collector(str(root), REPO)
        policy = protected_policy()

        def case(kind, subject_head, target, recorded_head=head, old_policy=policy):
            subject = subject_for(kind, start, subject_head, target, recorded_head)
            evidence = collector.git_evidence(old_policy, subject)
            evidence["host"] = host_for(subject)
            return subject, evidence

        def holds(subject, evidence, reason, old_policy=policy):
            result = evaluate(old_policy, subject, evidence)
            assert result["result"] == "hold" and reason in result["reason"], result

        # A real merge carries the target edit through a file rename.
        git("checkout", "-q", "--detach", start)
        (root / DEPENDENCY).unlink()
        write("ordinary.txt", "local action before its move\n" * 10)
        write("readme.old", "ordinary content\n")
        rename_base = commit("ordinary file before it becomes a producer")
        (root / DEPENDENCY).parent.mkdir(parents=True, exist_ok=True)
        git("mv", "ordinary.txt", DEPENDENCY)
        rename_head = commit("move ordinary file to the declared local action")
        git("checkout", "-q", "--detach", rename_base)
        write("ordinary.txt", "local action before its move\n" * 10 + "target edit\n")
        rename_target = commit("edit the original file on target")
        merged = git("merge-tree", "--write-tree", "--no-messages", rename_target, rename_head)
        assert git("show", f"{merged}:{DEPENDENCY}").endswith("target edit")
        subject, evidence = case("head", rename_head, rename_target, recorded_head=rename_head)
        holds(subject, evidence, f"rename may affect {DEPENDENCY}")

        # A target rename with no overlap must not prevent the reviewed rename.
        git("checkout", "-q", "--detach", rename_base)
        git("mv", "readme.old", "readme.new")
        unrelated_move = commit("rename an unrelated file on target")
        subject, evidence = case("head", rename_head, unrelated_move, recorded_head=rename_head)
        assert evaluate(policy, subject, evidence)["result"] == "pass"

        # Moving a directory on the target can relocate a new producer path.
        git("checkout", "-q", "--detach", rename_base)
        sibling = str(Path(DEPENDENCY).with_name("README.md"))
        write(sibling, "action docs\n")
        directory_base = commit("existing producer directory")
        write(DEPENDENCY, "new local action\n")
        directory_head = commit("add local action in the existing directory")
        git("checkout", "-q", "--detach", directory_base)
        git("mv", str(Path(DEPENDENCY).parent), "action-docs")
        directory_target = commit("move the action directory on target")
        subject, evidence = case("head", directory_head, directory_target, recorded_head=directory_head)
        holds(subject, evidence, f"rename may affect {DEPENDENCY}")

        # Compare the group's applied delta to the advanced target, excluding its README edit.
        subject, evidence = case("group", group, protected)
        result = evaluate(policy, subject, evidence)
        assert result["result"] == "pass", result
        proof, = result["checks"]
        assert (proof["event"], proof["run"], proof["attempt"], proof["check"]) == (
            "merge_group", 101, 3, CHECK_ID), proof
        assert proof["sources"] == {
            path: ("100644", git("rev-parse", f"{group}:{path}")) for path in (WORKFLOW, DEPENDENCY)
        }, proof

        # Real raw deltas distinguish extra group edits from reviewed member edits.
        subject, evidence = case("group", extra_group, protected)
        holds(subject, evidence, "differs from the delta applied")
        git("checkout", "-q", "--detach", protected)
        write("other.txt", "unrelated reviewed member")
        other = commit("another member")
        git("checkout", "-q", "--detach", group)
        git("merge", "-q", "--no-edit", "--no-ff", other)
        combined = git("rev-parse", "HEAD")
        subject, _ = case("group", combined, protected)
        subject["members"][0]["step"] = group
        subject["members"].append(dict(start=protected, head=other, step=combined, reviewed=True, change="008-other"))
        holds(subject, collector.git_evidence(policy, subject), "own merge group")

        # Raw Git modes distinguish a kit gitlink and installed helper from a review record.
        for path in (".prdkit/scripts/bash/check-review.sh", ".product-kit", ".prdkit/history/log/003-closed.md"):
            git("checkout", "-q", "--detach", protected)
            if path == ".product-kit":
                git("update-index", "--add", "--cacheinfo", f"160000,{start},{path}")
                git("commit", "-qm", "change the kit gitlink")
                last = git("rev-parse", "HEAD")
            else:
                write(path, "reviewed edit\n")
                last = commit("edit a kit path")
            git("checkout", "-q", "--detach", other)
            git("merge", "-q", "--no-edit", "--no-ff", last)
            combined = git("rev-parse", "HEAD")
            subject, evidence = case("group", combined, protected, recorded_head=other)
            subject["members"][0].update(start=protected, step=other)
            subject["members"].append(dict(start=protected, head=last, step=combined, reviewed=True,
                                           change="008-other"))
            evidence.update(collector.git_evidence(policy, subject))
            if path.startswith(".prdkit/history/log/"):
                assert evaluate(policy, subject, evidence)["result"] == "pass"
            else:
                holds(subject, evidence, "own merge group")

        # Tree reads detect changed, missing, added and restored source blobs across target history.
        for tip in (target_edit, target_delete, target_revert):
            subject, evidence = case("head", head, tip)
            evidence["host"] = dict(error="Producer proof GitHub call limit exceeded.")
            holds(subject, evidence, UPDATE)
        changed = deepcopy(policy)
        changed["producers"][CHECK]["paths"].append(extra_source)
        subject, evidence = case("head", head, target_add, old_policy=changed)
        holds(subject, evidence, UPDATE, changed)
        # A non-shallow clone and an explicit shallow boundary yield different Git observations.
        assert collector.git("rev-parse", "--is-shallow-repository") == b"false\n"
        shallow = root / ".git" / "shallow"
        shallow.write_text(start + "\n")
        try:
            assert collector.git("rev-parse", "--is-shallow-repository") == b"true\n"
        finally:
            shallow.unlink()
        # Disconnected real histories cannot yield a unique merge base.
        try:
            collector.history(head, unrelated)
        except ValueError as exc:
            assert "merge base" in str(exc), exc
        else:
            raise AssertionError("unrelated histories did not hold")

        # A possible earlier target has the same source as today's merge base,
        # but diverged before it: ignoring the graph boundary would falsely pass.
        today_base = target_edit
        new_head = tree_commit(protected, today_base)
        old_tip = tree_commit(today_base, protected)
        current = tree_commit(today_base, old_tip, today_base)
        assert git("merge-base", new_head, current) == today_base
        assert git("merge-base", new_head, old_tip) == protected
        subject, evidence = case("head", new_head, current, recorded_head=new_head)
        holds(subject, evidence, UPDATE)

        # A redundant parent already in today's merge base is not another
        # divergent target tip; merging it into the head is a no-op.
        stable_target = tree_commit(today_base, today_base, protected)
        subject, evidence = case("head", new_head, stable_target, recorded_head=new_head)
        assert evaluate(policy, subject, evidence)["result"] == "pass"


if __name__ == "__main__":
    mode, *args = sys.argv[1:]
    if mode == "policy":
        print(json.dumps(declaration(), sort_keys=True, separators=(",", ":"), ensure_ascii=True))
    elif mode == "stub":
        stub(*args)
    elif mode == "replay":
        scripts, = args
        sys.path.insert(0, scripts)
        suite = unittest.defaultTestLoader.loadTestsFromTestCase(ProducerReplay)
        if not unittest.TextTestRunner().run(suite).wasSuccessful():
            sys.exit(1)
        git_cases()
    else:
        raise SystemExit(f"Unknown producer fixture mode: {mode}")
