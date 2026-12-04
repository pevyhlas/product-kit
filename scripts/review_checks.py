"""Shared path-to-check rules and the native review gate's exact-head check read."""

from fnmatch import fnmatchcase
import json
import os
from pathlib import Path
import re
import subprocess
import sys


CONFIG = ".prdkit/memory/review-checks.json"
ACTIONS_APP = 15368
STATUS = {"REQUESTED", "QUEUED", "IN_PROGRESS", "COMPLETED", "WAITING", "PENDING"}
SHA = re.compile(r"[0-9a-f]{40}")
PAGES_ERROR = "Incomplete or inconsistent GitHub check pages"
SUITES = """query PrdkitPathCheckSuites($owner:String!, $name:String!, $head:GitObjectID!, $endCursor:String) {
  repository(owner:$owner,name:$name) { nameWithOwner object(oid:$head) { ... on Commit {
    oid checkSuites(first:100,after:$endCursor) { totalCount nodes { id app { databaseId } }
      pageInfo { hasNextPage endCursor } }
  } } }
}"""
RUNS = """query PrdkitPathCheckRuns($suite:ID!, $endCursor:String) {
  node(id:$suite) { ... on CheckSuite {
    id app { databaseId } commit { oid } repository { nameWithOwner }
    checkRuns(first:100,after:$endCursor,filterBy:{checkType:ALL}) {
      totalCount nodes { id databaseId name status conclusion } pageInfo { hasNextPage endCursor }
    }
  } }
}"""
WORKFLOW = """query PrdkitPathCheckWorkflow($suite:ID!) {
  node(id:$suite) { ... on CheckSuite { id workflowRun { resourcePath } } }
}"""


def require(condition, reason):
    if not condition:
        raise ValueError(reason)


def unique_object(pairs):
    obj = {}
    for key, value in pairs:
        require(key not in obj, f"duplicate JSON key: {key!r}")
        obj[key] = value
    return obj


def valid_name(name):
    return isinstance(name, str) and name.isprintable() and bool(name.strip())


def positive_id(value):
    return type(value) is int and value > 0


def valid_app_id(value):
    # App.databaseId is a GraphQL Int (32-bit); check-run IDs are parsed at full width elsewhere.
    return positive_id(value) and value <= 2_147_483_647


def parse_map(raw):
    """Return rules and App bindings (None for the original, evidence-only map)."""
    try:
        rules = json.loads(raw.decode("utf-8"), object_pairs_hook=unique_object)
        require(isinstance(rules, dict), "expected a JSON object")
        apps = None
        # All-list objects remain legacy maps, even if a literal glob is named "version".
        if {"version", "checks", "paths"} & rules.keys() and not all(
            isinstance(value, list) for value in rules.values()
        ):
            require(set(rules) == {"version", "checks", "paths"}, "expected only version, checks and paths")
            require(type(rules["version"]) is int and rules["version"] == 2, "expected version 2")
            bindings, rules = rules["checks"], rules["paths"]
            require(isinstance(bindings, dict) and isinstance(rules, dict), "checks and paths must be objects")
            apps = {}
            folded = set()
            for name, publisher in bindings.items():
                require(valid_name(name), f"invalid check name {name!r}")
                require(name.casefold() not in folded, f"ambiguous check name {name!r} (case variant)")
                require(isinstance(publisher, str) and re.fullmatch(r"app:[1-9][0-9]*", publisher),
                        f"{name!r}: expected a positive GitHub App id (app:<id>)")
                app = int(publisher[4:])
                require(valid_app_id(app), f"{name!r}: GitHub App id is out of range")
                apps[name] = app
                folded.add(name.casefold())

        for pattern, checks in rules.items():
            require(pattern.isprintable() and "\\" not in pattern and all(
                part not in {"", ".", ".."} and ("**" not in part or part == "**")
                for part in pattern.split("/")), f"invalid repository-relative glob {pattern!r}")
            require(isinstance(checks, list) and checks and all(map(valid_name, checks))
                    and len(set(checks)) == len(checks), f"{pattern!r}: expected distinct nonempty check names")
            for name in checks:
                require(apps is None or name in apps, f"{pattern!r}: unbound check name {name!r}")
        return {key: sorted(rules[key]) for key in sorted(rules)}, apps
    except (ValueError, RecursionError) as exc:
        raise ValueError(f"{CONFIG}: {exc}") from exc


def glob_matches(pattern, path):
    # Match slash-separated components. Only an entire ** component crosses directories.
    names = path.split("/")
    positions = {0}
    for part in pattern.split("/"):
        if not positions:
            return False
        if part == "**":
            positions = set(range(min(positions), len(names) + 1))
        else:
            positions = {i + 1 for i in positions if i < len(names) and fnmatchcase(names[i], part)}
    return len(names) in positions


def names_for_path(rules, path):
    return sorted({name for pattern, checks in rules.items() if glob_matches(pattern, path) for name in checks})


def changed_paths(root, start, head):
    reason = "Cannot read the net diff for path checks from a single trusted merge base"
    require(bool(start), reason)
    git_env = dict(os.environ, GIT_NO_REPLACE_OBJECTS="1", GIT_NO_LAZY_FETCH="1", GIT_ALLOW_PROTOCOL="")
    diff = subprocess.run(
        ["git", "-C", root, "diff", "--name-status", "-z", "--no-renames", "--no-ext-diff",
         "--no-textconv", "--no-relative", "--ignore-submodules=none", start, head, "--"],
        env=git_env, stdin=subprocess.DEVNULL, capture_output=True, check=False,
    )
    require(diff.returncode == 0 and (not diff.stdout or diff.stdout.endswith(b"\0")), reason)
    fields = diff.stdout.split(b"\0")[:-1]
    require(len(fields) % 2 == 0 and all(fields[1::2]), reason)
    require(all(status in {b"A", b"D", b"M", b"T"} for status in fields[::2]),
            "Unknown Git path status in the net diff for path checks")
    return sorted(map(os.fsdecode, set(fields[1::2])))


def github_api(*args):
    command = ["gh", "api", "--hostname", "github.com", *args]
    page = subprocess.run(command, stdin=subprocess.DEVNULL, capture_output=True, check=False, timeout=30)
    require(page.returncode == 0, "GitHub API request failed")
    return json.loads(page.stdout.decode("utf-8"), object_pairs_hook=unique_object)


def graphql(query, fields):
    args = ["graphql", "-f", f"query={query}"]
    for name, value in fields.items():
        args.extend(("-f", f"{name}={value}"))
    response = github_api(*args)
    require(isinstance(response, dict) and response.get("errors", []) == [], "GitHub API returned errors")
    return response["data"]


def check_head(oid, head):
    require(isinstance(oid, str) and SHA.fullmatch(oid), "missing commit identity")
    require(oid == head, "stale head in GitHub check evidence")


def pages(get_page):
    """Read one connection, rejecting count changes, repeated nodes and non-advancing cursors."""
    cursor = None
    total = None
    seen_cursors = set()
    seen_nodes = set()
    while True:
        page = get_page({"endCursor": cursor} if cursor is not None else {})
        count, nodes, info = page["totalCount"], page["nodes"], page["pageInfo"]
        more, cursor = info["hasNextPage"], info["endCursor"]
        require(type(count) is int and count >= 0 and (total is None or total == count), "bad page count")
        total = count
        require(isinstance(nodes, list) and len(nodes) <= 100 and type(more) is bool, "malformed page")
        require(cursor is None or (valid_name(cursor) and cursor not in seen_cursors), "bad page cursor")
        if cursor is not None:
            seen_cursors.add(cursor)
        for node in nodes:
            identity = node["id"]
            require(valid_name(identity) and identity not in seen_nodes, "missing or repeated node")
            seen_nodes.add(identity)
            yield node
        if not more:
            require(len(seen_nodes) == total, "truncated connection")
            return
        require(nodes and cursor is not None and len(seen_nodes) < total, "non-advancing page")


def check_runs(repo, head):
    owner, name = repo.split("/")

    def suites_page(cursor):
        repository = graphql(SUITES, dict(owner=owner, name=name, head=head, **cursor))["repository"]
        require(repository["nameWithOwner"].lower() == repo.lower(), "repository changed")
        commit = repository["object"]
        check_head(commit["oid"], head)
        return commit["checkSuites"]

    def runs_page(suite, app, cursor):
        node = graphql(RUNS, dict(suite=suite, **cursor))["node"]
        check_head(node["commit"]["oid"], head)
        require(node["id"] == suite and node["repository"]["nameWithOwner"].lower() == repo.lower()
                and valid_app_id(node["app"]["databaseId"]) and node["app"]["databaseId"] == app,
                "check suite identity or publisher changed")
        return node["checkRuns"]

    node_ids = set()
    run_ids = set()
    try:
        for suite in pages(suites_page):
            app = suite["app"]["databaseId"]
            require(valid_app_id(app), "missing or invalid check suite publisher")
            for run in pages(lambda cursor: runs_page(suite["id"], app, cursor)):
                node_id, run_id = run["id"], run["databaseId"]
                require(positive_id(run_id) and run_id not in run_ids and node_id not in node_ids,
                        "missing or repeated check run identity")
                require(valid_name(run["name"]) and run["status"] in STATUS and
                        (run["conclusion"] is None or valid_name(run["conclusion"])), "malformed check run")
                run_ids.add(run_id)
                node_ids.add(node_id)
                yield suite["id"], app, run
    except (KeyError, TypeError, AttributeError, OSError, RecursionError, subprocess.TimeoutExpired) as exc:
        raise ValueError(PAGES_ERROR) from exc
    except ValueError as exc:
        raise ValueError(f"{PAGES_ERROR}: {exc}") from exc


def workflow_attempts(repo, suite):
    """Map check-run IDs to attempts using the complete jobs listing, or return no evidence."""
    try:
        node = graphql(WORKFLOW, {"suite": suite})["node"]
        require(node["id"] == suite, "check suite identity changed")
        # WorkflowRun.databaseId is a GraphQL Int; current workflow run IDs exceed its range.
        repo_path = re.escape(repo.lower())
        workflow = re.fullmatch(rf"/{repo_path}/actions/runs/([1-9][0-9]*)",
                                node["workflowRun"]["resourcePath"].lower())
        require(workflow is not None, "invalid workflow run path")
        run_id = int(workflow[1])
        endpoint = f"repos/{repo}/actions/runs/{run_id}/jobs?filter=all&per_page=100"
        job_pages = github_api("--paginate", "--slurp", endpoint)
        require(isinstance(job_pages, list) and job_pages, "missing jobs pages")
        total = job_pages[0]["total_count"]
        require(type(total) is int and total >= 0, "invalid jobs count")
        check_url = re.compile(rf"https://api\.github\.com/repos/{repo_path}/check-runs/([1-9][0-9]*)")
        job_ids = set()
        attempts = {}
        for page in job_pages:
            require(type(page["total_count"]) is int and page["total_count"] == total
                    and isinstance(page["jobs"], list), "inconsistent jobs page")
            for job in page["jobs"]:
                job_id, attempt = job["id"], job["run_attempt"]
                require(positive_id(job["run_id"]) and job["run_id"] == run_id
                        and positive_id(job_id) and job_id not in job_ids
                        and positive_id(attempt), "inconsistent job identity or attempt")
                check = check_url.fullmatch(job["check_run_url"].lower())
                require(check is not None and int(check[1]) not in attempts, "invalid or repeated check run URL")
                job_ids.add(job_id)
                attempts[int(check[1])] = attempt
        require(len(attempts) == total, "incomplete jobs listing")
        return attempts
    except (ValueError, KeyError, TypeError, AttributeError, OSError, RecursionError, subprocess.TimeoutExpired):
        return {}


def evaluate(rules, apps, paths, repo, head):
    needed = {}
    for path in paths:
        for name in names_for_path(rules, path):
            # Keep JSON valid even for Git paths whose bytes are not UTF-8.
            shown = path.encode("utf-8", "backslashreplace").decode("utf-8")
            needed.setdefault(name, []).append(shown)

    seen = set()
    latest = {}
    required_runs = {name: {} for name in needed}
    if repo and apps:
        for suite, app, run in check_runs(repo, head):
            name = run["name"]
            if name not in apps:
                continue
            seen.add(name)
            if app == apps[name]:
                if name in required_runs:
                    required_runs[name].setdefault(suite, []).append(run)
                # GitHub assigns each created run its own increasing database ID.
                if name not in latest or run["databaseId"] > latest[name]["databaseId"]:
                    latest[name] = run
    attempts_by_suite = {}
    for name in sorted(needed.keys() | latest.keys()):
        run = latest.get(name)
        suites = required_runs.get(name, {})
        ambiguous = len(suites) > 1
        if len(suites) == 1:
            suite, matches = next(iter(suites.items()))
            if len(matches) > 1:
                ambiguous = True
                if apps[name] == ACTIONS_APP:
                    if suite not in attempts_by_suite:
                        attempts_by_suite[suite] = workflow_attempts(repo, suite)
                    attempts = attempts_by_suite[suite]
                    by_attempt = {attempts.get(match["databaseId"]): match for match in matches}
                    if None not in by_attempt and len(by_attempt) == len(matches):
                        run = by_attempt[max(by_attempt)]
                        ambiguous = False
        detail = ""
        if not repo:
            state = "not checked"
        elif ambiguous:
            state = "ambiguous binding"
            count = sum(map(len, suites.values()))
            scope = "in one check suite" if len(suites) == 1 else f"across {len(suites)} check suites"
            detail = f" ({count} check runs {scope})"
        elif run is None:
            state = "wrong publisher" if name in seen else "not started"
        elif run["status"] != "COMPLETED":
            state = "not finished"
        else:
            state = "success" if run["conclusion"] == "SUCCESS" else "failed"
        yield dict(name=name, app=apps[name], state=state, paths=needed.get(name, [])), detail


def gate(root, start, head, repo, work):
    rules, apps = parse_map((work / "path-check-config").read_bytes())
    if apps is None:
        return
    rows = []
    lines = []
    problems = []
    for row, detail in evaluate(rules, apps, changed_paths(root, start, head), repo, head):
        rows.append(row)
        label = "Path check {name} (app:{app}): {state}".format(**row) + detail
        lines.append(f"{label} — paths: {json.dumps(row['paths'])}")
        if row["state"] not in {"success", "not checked"}:
            problems.append(f"{label} on {head}")
    (work / "path-checks.json").write_text(json.dumps(rows, separators=(",", ":")) + "\n", encoding="ascii")
    (work / "path-checks-text").write_text("".join(f"{line}\n" for line in lines), encoding="utf-8")
    (work / "path-checks-problems").write_text("".join(f"{line}\n" for line in problems), encoding="utf-8")


if __name__ == "__main__":
    if sys.version_info < (3, 11):
        sys.exit("Path checks require Python 3.11 or newer")
    root, start, head, repo, directory = sys.argv[1:]
    try:
        gate(root, start, head, repo, Path(directory))
    except (ValueError, OSError) as exc:
        sys.exit(str(exc))
