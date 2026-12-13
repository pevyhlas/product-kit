"""Replay native producer evidence for a bound PR head or merge group."""

import json
import os
from pathlib import Path
import re
import sys
import time


if __name__ == "__main__":
    # Private launcher directory: the enumerated dependencies come from protected policy.
    sys.path.insert(0, str(Path(sys.argv[1]) / "trusted"))

from review_check_map import names_for_path, positive_id, require, unique_object
from review_onboarding import conditional_checks, onboarding_declaration
from review_path_policy import invalid_constant


OID = re.compile(r"[a-f0-9]{40}")
REGULAR = {"100644", "100755"}
HISTORY_LIMIT = 256
UPDATE = "A declared producer path changed on the target; update the branch and re-run."


def sources(row):
    return (row["workflow"], *row.get("paths", ()))


def all_sources(policy):
    return sorted({path for row in policy["producers"].values() for path in sources(row)})


def needed_checks(policy, subject, evidence):
    from review_checks import ACTIONS_APP

    paths = evidence["changed_paths"]
    declared = policy["producers"]
    conditional = {name for path in paths for name in names_for_path(policy["paths"], path)}
    app_bound = {name for name, app in (policy["apps"] | policy["required_checks"]).items()
                 if app == ACTIONS_APP}
    required = (conditional | policy["required_checks"].keys()) & (declared.keys() | app_bound)
    required |= {name for name, row in declared.items() if set(sources(row)) & paths}
    coverage = evidence.get("coverage")
    if coverage is not None:
        # Only a trusted collector may supply this observation. The stock launcher
        # never reads adapter output from Git, artifacts, check outputs or the candidate.
        require(policy.get("coverage_adapter") is not None
                and coverage["adapter"] == policy["coverage_adapter"]
                and coverage["subject"] == subject and isinstance(coverage["checks"], list)
                and set(coverage["checks"]) <= declared.keys(), "Unverified input coverage adapter.")
        # An adapter can add input-dependent checks. It cannot waive an old-policy
        # required check, a path-map obligation or a producer edited by the candidate.
        required.update(coverage["checks"])
    return sorted(required)


def verify_check(subject, name, producer, app, host):
    from review_checks import ACTIONS_APP

    head, repo = subject["head"], subject["repo"]
    matches = [(suite, check) for suite, publisher, check in host["checks"]
               if publisher == app and check["name"] == name]
    require(app == ACTIONS_APP and matches, f"Missing required Actions check: {name}.")
    suites = {suite for suite, _ in matches}
    require(len(suites) == 1, f"Ambiguous check suites for {name}.")
    run_id, latest, attempt, jobs, last = host["runs"][next(iter(suites))]
    number = attempt["run_attempt"]
    event = "pull_request" if subject["kind"] == "head" else "merge_group"
    workflow_id = attempt["workflow_id"]
    require(positive_id(number) and positive_id(workflow_id)
            and all(record["id"] == run_id and record["head_sha"] == head
                    and record["repository"]["id"] == subject["repo_id"]
                    and record["repository"]["full_name"].lower() == repo.lower()
                    and record["event"] == event and record["head_branch"] == subject["head_branch"]
                    and record["check_suite_node_id"] in suites and record["run_attempt"] == number
                    and record["path"] == producer["workflow"] and record["workflow_id"] == workflow_id
                    for record in (latest, attempt, last))
            and attempt["status"] == "completed", f"Unproven workflow source or attempt for {name}.")
    if event == "pull_request":
        member = subject["members"][0]
        # GitHub's nested association head/base SHAs are mutable. The attempt's
        # recorded head above is the only revision used from the run record.
        require(any(association["number"] == member["pr"]
                    and association["head"]["repo"]["id"] == member["head_repo"]
                    and association["head"]["ref"] == subject["head_branch"]
                    and association["base"]["repo"]["id"] == subject["repo_id"]
                    and f"refs/heads/{association['base']['ref']}" == subject["target_ref"]
                    for association in attempt["pull_requests"]),
                f"The recorded attempt for {name} is not associated with this PR.")

    current = [check for _, check in matches if jobs[check["databaseId"]]["run_attempt"] == number]
    require(len(current) == 1, f"Missing or ambiguous current check run for {name}.")
    check = current[0]
    job = jobs[check["databaseId"]]
    same_job = [peer["id"] for peer in jobs.values()
                if peer["run_attempt"] == number and peer["name"] == producer["job"]]
    require(same_job == [job["id"]] and job["head_sha"] == head and job["run_id"] == run_id
            and job["status"] == "completed" and job["conclusion"] == "success"
            and check["status"] == "COMPLETED" and check["conclusion"] == "SUCCESS",
            f"Missing, substituted or unsuccessful required job for {name}.")
    return dict(name=name, app=app, workflow=producer["workflow"], workflow_id=workflow_id,
                job=job["id"], job_name=job["name"],
                suite=next(iter(suites)), run=run_id, attempt=number, event=event, check=check["databaseId"])


def evaluate(policy, subject, evidence):
    """Return one deterministic verdict over trusted collector observations (no host access)."""
    try:
        kind, head, target = (subject[key] for key in ("kind", "head", "target"))
        members, trees = subject["members"], evidence["trees"]
        require(evidence["version"] == 1 and members
                and policy["github"]["repository_id"] == subject["repo_id"]
                and policy["github"]["target"] == subject["target_ref"]
                and all(member["reviewed"] is True for member in members),
                "Missing protected policy or old-policy approval evidence.")
        paths = all_sources(policy)
        if kind == "head":
            require(len(members) == 1 and members[0]["head"] == head and OID.fullmatch(evidence["base"]),
                    "Cannot bind the recorded head to this PR and a unique target merge base.")
            base = trees[evidence["base"]]
            require(trees[target] == base and all(trees[commit] == base for commit in evidence["history"]),
                    UPDATE)
            expected = trees[head]
        else:
            require(kind == "group" and members[-1]["step"] == head, "Unbound merge group.")
            require(len(evidence["deltas"]) == len(members)
                    and all(own and own == applied for own, applied in evidence["deltas"]),
                    "A reviewed delta differs from the delta applied to the merge group.")
            governs = bool(set(paths) & evidence["changed_paths"]) or any(
                path.startswith((".prdkit/memory/", ".product-kit/", ".github/workflows/"))
                for path in evidence["changed_paths"])
            require(len(members) == 1 or not governs, "Land a producer or policy edit in its own merge group.")
            expected = dict(trees[target])
            for member in members:
                before, after = trees[member["start"]], trees[member["head"]]
                for path in paths:
                    if before[path] != after[path]:
                        require(expected[path] == before[path], "A group producer has an unreviewed preimage.")
                        expected[path] = after[path]
                require(trees[member["step"]] == expected, "The group producer differs from the reviewed delta.")

        checks = []
        for name in needed_checks(policy, subject, evidence):
            require(name in policy["producers"], f"Missing producer declaration for required Actions check {name}.")
            producer = policy["producers"][name]
            require(kind in producer["subjects"], f"Missing {kind} producer for required check {name}.")
            require(all(expected[path] and expected[path][0] in REGULAR for path in sources(producer)),
                    f"Missing or nonregular producer source for {name}.")
            check = verify_check(subject, name, producer, policy["apps"][name], evidence["host"])
            checks.append(dict(check, sources={path: expected[path] for path in sources(producer)}))
        return dict(version=1, result="pass", subject=head, policy=subject["policy"], target=target, checks=checks)
    except ValueError as exc:
        return dict(version=1, result="hold", reason=str(exc))
    except (KeyError, TypeError, AttributeError):
        return dict(version=1, result="hold", reason="Incomplete producer binding evidence.")


class Collector:
    def __init__(self, objects, repo):
        from multi_repo_github import local_env

        self.git_env = dict(local_env(), GIT_NO_REPLACE_OBJECTS="1", GIT_NO_LAZY_FETCH="1", GIT_ALLOW_PROTOCOL="")
        self.objects, self.repo = objects, repo
        self.deadline = time.monotonic() + 150
        self.requests = 0

    def read_command(self, command, env=None):
        from multi_repo_github import Unavailable, bounded

        remaining = self.deadline - time.monotonic()
        require(remaining > 0, "Producer proof deadline exceeded.")
        try:
            return bounded(command, env=env, deadline=min(15, remaining))
        except Unavailable as exc:
            raise ValueError(str(exc)) from exc

    def git(self, *args):
        return self.read_command(("git", "-C", self.objects, *args), self.git_env)

    def api(self, *args):
        self.requests += 1
        require(self.requests <= 80, "Producer proof GitHub call limit exceeded.")
        raw = self.read_command(("gh", "api", "--hostname", "github.com", *args))
        return json.loads(raw, object_pairs_hook=unique_object, parse_constant=invalid_constant)

    def tree(self, commit, paths):
        require(isinstance(commit, str) and OID.fullmatch(commit), "Invalid producer proof commit.")
        entries = dict.fromkeys(paths)
        if paths:
            raw = self.git("--literal-pathspecs", "ls-tree", "-z", "--full-tree", commit, "--", *paths)
            for record in raw.split(b"\0")[:-1]:
                meta, path = record.decode("utf-8").split("\t", 1)
                mode, _, blob = meta.split(" ")
                require(path in entries and OID.fullmatch(blob), "Invalid producer tree entry.")
                entries[path] = (mode, blob)
        return entries

    def blob(self, commit, path):
        entry = self.tree(commit, [path])[path]
        if entry is None:
            return None
        mode, blob = entry
        require(mode in REGULAR, "Expected a regular protected policy blob.")
        return self.git("cat-file", "blob", blob)

    def policy(self, declaration, required, commit, branch):
        from review_onboarding_github import project_protection

        conditional = conditional_checks(self, commit, required)
        apps = conditional["checks"] if conditional else None
        policy = project_protection(declaration, self.repo.lower(), branch, apps)
        return dict(policy, required_checks=required, paths=conditional["paths"], apps=apps)

    def history(self, head, target):
        try:
            bases = self.git("merge-base", "--all", head, target).decode("ascii").splitlines()
        except ValueError as exc:
            raise ValueError("Cannot compute a unique target merge base.") from exc
        require(len(bases) == 1 and OID.fullmatch(bases[0]), "Cannot compute a unique target merge base.")
        base = bases[0]
        rows = self.git("rev-list", "--parents", f"--max-count={HISTORY_LIMIT + 1}",
                        target, f"^{base}").decode("ascii").splitlines()
        require(len(rows) <= HISTORY_LIMIT, "Producer target history exceeds the proof limit; update the branch and re-run.")
        # Boundary parents are ancestors of B. A prior target can diverge from H
        # before B and later merge B: every possible earlier merge base is a
        # boundary parent, so compare those entries too. Ancestors of B used as
        # actual target tips merge trivially into H.
        commits = {commit for row in rows for commit in row.split()}
        return base, sorted(commits)

    def diff(self, start, end, output):
        require(all(isinstance(commit, str) and OID.fullmatch(commit) for commit in (start, end)),
                "Invalid producer delta range.")
        return self.git("diff-tree", "-r", "--no-commit-id", output, "--no-abbrev", "--no-renames",
                        "--no-ext-diff", "--no-textconv", "--ignore-submodules=none", "-z", start, end, "--")

    def git_evidence(self, policy, subject):
        members = subject["members"]
        paths = all_sources(policy)
        head, target = subject["head"], subject["target"]
        commits = {head, target}
        changed = set()
        evidence = dict(version=1, deltas=[], changed_paths=changed, trees={})
        if subject["kind"] == "head":
            base, history = self.history(head, target)
            evidence.update(base=base, history=history)
            commits.update((*history, base))
        previous = target
        for member in members:
            start = evidence["base"] if subject["kind"] == "head" else member["start"]
            member_head = member["head"]
            commits.update((start, member_head))
            changed.update(os.fsdecode(path) for path in self.diff(start, member_head, "--name-only").split(b"\0")[:-1])
            if subject["kind"] == "group":
                step = member["step"]
                commits.add(step)
                evidence["deltas"].append((self.diff(start, member_head, "--raw"), self.diff(previous, step, "--raw")))
                previous = step
        evidence["trees"] = {commit: self.tree(commit, paths) for commit in sorted(commits)}
        return evidence

    def host_evidence(self, subject, policy, evidence):
        from review_checks import ACTIONS_APP, check_runs, workflow_jobs, workflow_run_id

        needed = set(needed_checks(policy, subject, evidence))
        needed &= policy["producers"].keys()
        checks = []
        runs = {}
        if needed:
            checks = [(suite, app, check) for suite, app, check in check_runs(self.repo, subject["head"], self.api)
                      if check["name"] in needed and app == policy["apps"][check["name"]]]
        for suite in sorted({suite for suite, app, _ in checks if app == ACTIONS_APP}):
            run = workflow_run_id(self.repo, suite, self.api)
            endpoint = f"repos/{self.repo}/actions/runs/{run}"
            latest = self.api(endpoint)
            number = latest["run_attempt"]
            require(positive_id(number), "Invalid current workflow attempt.")
            attempt = self.api(f"{endpoint}/attempts/{number}")
            jobs = workflow_jobs(self.repo, run, self.api)
            runs[suite] = (run, latest, attempt, jobs, self.api(endpoint))
        return dict(checks=checks, runs=runs)


def main(root, repo, repo_id, branch, policy_commit, target_ref, target, head, kind, input_path):
    try:
        work = Path(root)
        declaration, required = onboarding_declaration((work / "onboarding").read_bytes(),
                                                       hosted=True, require_v2=False)
        if declaration["version"] == 1:
            return 0
        collector = Collector(str(work / "objects"), repo)
        policy = collector.policy(declaration, required, policy_commit, branch)
        data = json.loads(Path(input_path).read_bytes(), object_pairs_hook=unique_object)
        if kind == "head":
            require(data["head"]["sha"] == head, "The recorded head is not on this PR.")
            head_branch = data["head"]["ref"]
            members = [dict(head=head, pr=data["number"], head_repo=data["head"]["repo"]["id"], reviewed=True)]
        else:
            require(kind == "group", "Invalid producer subject.")
            head_branch, members = data["head_branch"], data["members"]
        subject = dict(kind=kind, repo=repo, repo_id=int(repo_id), head=head, head_branch=head_branch,
                       members=members, policy=policy_commit, target_ref=target_ref, target=target)
        evidence = collector.git_evidence(policy, subject)
        try:
            evidence["host"] = collector.host_evidence(subject, policy, evidence)
        except (ValueError, OSError, KeyError, TypeError, AttributeError, RecursionError, ImportError):
            # Replay still returns any decisive Git refusal (such as target movement).
            evidence["host"] = {}
        verdict = evaluate(policy, subject, evidence)
    except ValueError as exc:
        verdict = dict(version=1, result="hold", reason=str(exc))
    except (OSError, KeyError, TypeError, AttributeError, RecursionError, ImportError):
        verdict = dict(version=1, result="hold", reason="Cannot collect protected Git or GitHub producer evidence.")
    print(json.dumps(verdict, ensure_ascii=True, separators=(",", ":")))
    return int(verdict["result"] != "pass")


if __name__ == "__main__":
    sys.exit(main(*sys.argv[1:]))
