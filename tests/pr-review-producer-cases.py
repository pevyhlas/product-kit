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
CHECK_ID = 151022415101
REPO = "owner/repo"
TARGET_REF = "refs/heads/main"
HEAD_BRANCH = "feat/producer"
SUITE = "CS_producer"
PR_CREATED = "2026-01-01T00:00:00Z"
EARLIER_RUN = "2025-12-31T23:59:59Z"


def records(head, kind, branch, head_repo=42):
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
    return check, attempt, job


def stub(root, head, kind, branch, substitution):
    check, attempt, job = records(head, kind, branch)
    if substitution == "substituted":
        attempt["path"] = ".github/workflows/impostor.yml"
    if substitution == "wrong-pr":
        attempt["pull_requests"][0]["number"] = 9
    if substitution == "missing-association":
        attempt["pull_requests"] = []
    if substitution == "earlier-run":
        # The host now reports this PR's association and head, even for the older run.
        attempt["created_at"] = EARLIER_RUN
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

        def case(kind, subject_head, target, recorded_head=head, old_policy=policy, head_repo=42):
            branch = HEAD_BRANCH if kind == "head" else "gh-readonly-queue/main/pr-7-a"
            subject = dict(kind=kind, repo=REPO, repo_id=42, target_ref=TARGET_REF, target=target,
                           head=subject_head, head_branch=branch, policy=target,
                            members=[dict(start=start, head=recorded_head, reviewed=True, change="007-producer",
                                          step=subject_head, pr=7, head_repo=head_repo)])
            if kind == "head":
                subject["members"][0]["created_at"] = PR_CREATED
            evidence = collector.git_evidence(old_policy, subject)
            check, attempt, job = records(subject_head, kind, branch, head_repo)
            evidence["host"] = dict(checks=[(SUITE, 15368, check)],
                                    runs={SUITE: (101, deepcopy(attempt), attempt, {CHECK_ID: job}, deepcopy(attempt))})
            return subject, evidence

        def holds(subject, evidence, reason, old_policy=policy):
            result = evaluate(old_policy, subject, evidence)
            assert result["result"] == "hold" and reason in result["reason"], result

        for kind, sha in (("head", head), ("group", group)):
            subject, evidence = case(kind, sha, protected)
            result = evaluate(policy, subject, evidence)
            assert result["result"] == "pass", result
            assert result["checks"][0]["run"] == 101 and result["checks"][0]["attempt"] == 3, result
            assert result["checks"][0]["check"] == CHECK_ID, result
            assert set(result["checks"][0]["sources"]) == {WORKFLOW, DEPENDENCY}, result
            fingerprint = collector.tree(sha, [WORKFLOW])[WORKFLOW]
            assert result["checks"][0]["sources"][WORKFLOW] == fingerprint, result
            changed = deepcopy(evidence)
            changed["host"]["runs"][SUITE][3][CHECK_ID]["name"] = "Unrelated job"
            holds(subject, changed, "required job")
            changed = deepcopy(evidence)
            changed["host"]["checks"][0][2]["databaseId"] %= 2**32
            holds(subject, changed, "Cannot match the check run to an Actions job")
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
        changed = deepcopy(evidence)
        run = changed["host"]["runs"][SUITE]
        for record in (run[1], run[2], run[4]):
            record["created_at"] = EARLIER_RUN
        holds(subject, changed, "created before this PR opened")

        for timestamp in (None, "2026-01-01T00:00:00", "2026-02-31T00:00:00Z"):
            changed = deepcopy(evidence)
            run = changed["host"]["runs"][SUITE]
            for record in (run[1], run[4]):
                record["created_at"] = timestamp
            holds(subject, changed, "invalid PR or workflow run created_at")
        incomplete = deepcopy(subject)
        del incomplete["members"][0]["created_at"]
        holds(incomplete, evidence, "invalid PR or workflow run created_at")
        changed = deepcopy(evidence)
        changed["host"]["runs"][SUITE][4]["created_at"] = "2026-01-01T00:00:01Z"
        holds(subject, changed, "run creation time changed")
        for record in changed["host"]["runs"][SUITE][1:3]:
            record["created_at"] = "2026-01-01T00:00:01Z"
        assert evaluate(policy, subject, changed)["result"] == "pass"

        conditional = dict(policy, paths={WORKFLOW: ["Path verification"]},
                           apps={CHECK: 15368, "Path verification": 15368})
        subject, evidence = case("head", head, protected, old_policy=conditional)
        holds(subject, evidence, "Missing producer declaration for required Actions check Path verification", conditional)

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

        git("checkout", "-q", "--detach", rename_base)
        git("mv", "readme.old", "readme.new")
        unrelated_move = commit("rename an unrelated file on target")
        subject, evidence = case("head", rename_head, unrelated_move, recorded_head=rename_head)
        assert evaluate(policy, subject, evidence)["result"] == "pass"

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

        subject, evidence = case("head", head, protected)
        evidence["host"]["runs"][SUITE][2]["pull_requests"][0]["number"] = 999
        holds(subject, evidence, "not associated with this PR")
        subject, evidence = case("head", head, protected, head_repo=12345)
        assert evaluate(policy, subject, evidence)["result"] == "pass"
        changed = deepcopy(evidence)
        changed["host"]["runs"][SUITE][2]["pull_requests"] = []
        holds(subject, changed, "GitHub did not report a PR association")
        del changed["host"]["runs"][SUITE][2]["pull_requests"]
        holds(subject, changed, "GitHub did not report a PR association")
        changed = deepcopy(evidence)
        changed["host"]["runs"][SUITE][2]["pull_requests"][0]["base"]["ref"] = "release"
        holds(subject, changed, "not associated with this PR")
        changed = deepcopy(evidence)
        changed["host"]["runs"][SUITE][2]["pull_requests"][0]["head"]["repo"]["id"] = 54321
        holds(subject, changed, "not associated with this PR")
        changed = deepcopy(evidence)
        changed["host"]["runs"][SUITE][2]["pull_requests"].append(dict(number=999))
        holds(subject, changed, "ambiguous PR association")
        evidence["host"] = dict(error="Producer proof GitHub call limit exceeded.")
        holds(subject, evidence, "GitHub call limit")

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
        subject["members"].append(dict(start=protected, head=other, step=combined, reviewed=True, change="008-other"))
        holds(subject, collector.git_evidence(policy, subject), "own merge group")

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

        for tip in (target_edit, target_delete, target_revert):
            subject, evidence = case("head", head, tip)
            evidence["host"] = dict(error="Producer proof GitHub call limit exceeded.")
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
    else:
        evidence_cases(*args)
