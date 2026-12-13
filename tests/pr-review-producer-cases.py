"""Offline Git and GitHub observations for both producer subjects."""

from copy import deepcopy
import json
import os
from pathlib import Path
import subprocess
import sys
import tempfile


WORKFLOW = ".github/workflows/verify.yml"
DEPENDENCY = ".github/actions/verify/action.yml"
CHECK = "Verification"
JOB = "Verify result"
REPO = "owner/repo"
TARGET_REF = "refs/heads/main"
HEAD_BRANCH = "feat/producer"
SUITE = "CS_producer"


def records(head, kind, branch):
    event = "pull_request" if kind == "head" else "merge_group"
    repository = dict(id=42, full_name=REPO)
    check = dict(id="CR_verification", databaseId=103, name=CHECK,
                 status="COMPLETED", conclusion="SUCCESS")
    attempt = dict(id=101, repository=repository, check_suite_node_id=SUITE,
                   event=event, path=WORKFLOW, head_branch=branch, head_sha=head,
                   workflow_id=102, run_attempt=3, status="completed",
                   pull_requests=[dict(number=7, head=dict(ref=branch, repo=dict(id=42)),
                                       base=dict(ref="main", repo=repository, sha="mutable-not-used"))])
    job = dict(id=103, run_id=101, run_attempt=3, head_sha=head, name=JOB, status="completed",
               conclusion="success", check_run_url=f"https://api.github.com/repos/{REPO}/check-runs/103")
    return check, attempt, job


def stub(root, head, kind, branch, substitution):
    check, attempt, job = records(head, kind, branch)
    if substitution == "substituted":
        attempt["path"] = ".github/workflows/impostor.yml"
    if substitution == "wrong-pr":
        attempt["pull_requests"][0]["number"] = 9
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
                producers={CHECK: dict(workflow=WORKFLOW, job=JOB, paths=[DEPENDENCY],
                                       subjects=["head", "group"], source="reviewed-delta")})


def evidence_cases(scripts):
    sys.path.insert(0, scripts)
    from review_producers import Collector, UPDATE, evaluate

    with tempfile.TemporaryDirectory() as work:
        root = Path(work)
        env = dict(os.environ, GIT_AUTHOR_NAME="Fixture", GIT_COMMITTER_NAME="Fixture",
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
        pending = declaration()
        policy = dict(pending, apps={CHECK: 15368}, paths={}, required_checks={CHECK: 15368})

        def case(kind, subject_head, target, recorded_head=head, old_policy=policy):
            branch = HEAD_BRANCH if kind == "head" else "gh-readonly-queue/main/pr-7-a"
            subject = dict(kind=kind, repo=REPO, repo_id=42, target_ref=TARGET_REF, target=target,
                           head=subject_head, head_branch=branch, policy=target,
                           members=[dict(start=start, head=recorded_head, reviewed=True,
                                         step=subject_head, pr=7, head_repo=42)])
            evidence = collector.git_evidence(old_policy, subject)
            check, attempt, job = records(subject_head, kind, branch)
            evidence["host"] = dict(checks=[(SUITE, 15368, check)],
                                    runs={SUITE: (101, deepcopy(attempt), attempt, {103: job}, deepcopy(attempt))})
            return subject, evidence

        def holds(subject, evidence, reason, old_policy=policy):
            result = evaluate(old_policy, subject, evidence)
            assert result["result"] == "hold" and reason in result["reason"], result

        for kind, sha in (("head", head), ("group", group)):
            subject, evidence = case(kind, sha, protected)
            result = evaluate(policy, subject, evidence)
            assert result["result"] == "pass", result
            assert result["checks"][0]["run"] == 101 and result["checks"][0]["attempt"] == 3, result
            assert set(result["checks"][0]["sources"]) == {WORKFLOW, DEPENDENCY}, result
            fingerprint = collector.tree(sha, [WORKFLOW])[WORKFLOW]
            assert result["checks"][0]["sources"][WORKFLOW] == fingerprint, result
            changed = deepcopy(evidence)
            changed["host"]["runs"][SUITE][3][103]["name"] = "Unrelated job"
            holds(subject, changed, "required job")
            changed = deepcopy(evidence)
            changed["host"]["runs"][SUITE][2]["path"] = ".github/workflows/substitute.yml"
            holds(subject, changed, "workflow source")
            changed = deepcopy(evidence)
            changed["host"]["runs"][SUITE][4]["run_attempt"] = 4
            holds(subject, changed, "attempt")
            changed = deepcopy(evidence)
            changed["coverage"] = dict(adapter=dict(version=1, sha256="12" * 32), subject=subject, checks=[])
            holds(subject, changed, "Unverified input coverage adapter")
            pinned = dict(policy, coverage_adapter=dict(version=1, sha256="ab" * 32))
            holds(subject, changed, "Unverified input coverage adapter", pinned)
            changed["coverage"]["adapter"] = pinned["coverage_adapter"]
            assert evaluate(pinned, subject, changed)["result"] == "pass"
            changed["host"]["checks"] = []
            holds(subject, changed, "Missing required Actions check", pinned)
            unreviewed = deepcopy(subject)
            unreviewed["members"][0]["reviewed"] = False
            holds(unreviewed, evidence, "old-policy approval")

        subject, evidence = case("head", head, protected)
        evidence["host"]["runs"][SUITE][2]["pull_requests"][0]["number"] = 999
        holds(subject, evidence, "not associated with this PR")
        subject, evidence = case("head", head, protected, recorded_head=start)
        holds(subject, evidence, "recorded head")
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
        subject["members"].append(dict(start=protected, head=other, step=combined, reviewed=True))
        holds(subject, collector.git_evidence(policy, subject), "own merge group")
        for tip in (target_edit, target_delete, target_revert):
            subject, evidence = case("head", head, tip)
            holds(subject, evidence, UPDATE)
        changed = deepcopy(policy)
        changed["producers"][CHECK]["paths"].append(extra_source)
        subject, evidence = case("head", head, target_add, old_policy=changed)
        holds(subject, evidence, UPDATE, changed)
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


if __name__ == "__main__":
    mode, *args = sys.argv[1:]
    if mode == "policy":
        print(json.dumps(declaration(), sort_keys=True, separators=(",", ":"), ensure_ascii=True))
    elif mode == "stub":
        stub(*args)
    else:
        evidence_cases(*args)
