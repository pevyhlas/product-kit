"""Replay sanitized REST responses and exercise both installed host modes without network."""

from copy import deepcopy
import hashlib
import json
import os
from pathlib import Path
import shutil
import subprocess
import sys
import tempfile
import unittest
from unittest.mock import Mock, patch


ROOT, BASH = Path(__file__).resolve().parents[1], "/bin/bash"
FIXTURES = Path(__file__).parent / "fixtures" / "review-onboarding"
PLAN_OUTCOMES = json.loads((FIXTURES / "plan-expectations.json").read_bytes())
API_OUTCOMES = json.loads((FIXTURES / "expectations.json").read_bytes())
BASE = json.loads((FIXTURES / "snapshot.json").read_bytes())
REPO = "/repos/example/project"
BRANCH = f"{REPO}/branches/release%2Fmain"
PROTECTION = f"{BRANCH}/protection"
RULES = f"{REPO}/rules/branches/release%2Fmain"
INDEX = f"{REPO}/rulesets"
POLICY = ".prdkit/memory/review-onboarding.json"
CONFIG = ".prdkit/memory/config.md"
MAP = ".prdkit/memory/review-checks.json"
MANIFEST = ".prdkit/.manifest"
OBSERVED_AT = "2026-12-13T10:00:00+00:00"
DECLARATION = {"version": 1, "required_checks": {"CI / test": "app:12345"}}
APP_MAP = {"version": 2, "checks": DECLARATION["required_checks"], "paths": {"src/**": ["CI / test"]}}
OVERLAP = {"paths": [{"glob": "docs/**", "min_tier": "T1", "require": ["code"]},
                     {"glob": "**", "min_tier": "T3"}], "tiers": {"T3": ["design", "code"]}}
DISJOINT = {"paths": [{"glob": "src/**", "min_tier": "T3", "require": ["design"]},
                      {"glob": "docs/**", "min_tier": "T1", "require": ["code"]}]}


def compact(value):
    return json.dumps(value, ensure_ascii=True, sort_keys=True, separators=(",", ":"))


def paged(path, page, prefix=""):
    return f"{path}?{prefix}per_page=100&page={page}"


def response(path, value, *, status=200, process=None, link=None):
    raw = value if isinstance(value, bytes) else json.dumps(value).encode()
    headers = b"Content-Type: application/json; charset=utf-8\r\n"
    if link:
        headers += f"Link: {link}\r\n".encode()
    return ("GET", path, (int(status >= 400) if process is None else process,
                          f"HTTP/2.0 {status} Fixture\n".encode() + headers + b"\r\n" + raw))


class FixtureTransport:
    def __init__(self, case, responses):
        self.case = case
        self.responses = responses
        self.calls = []

    def __call__(self, method, path):
        position = len(self.calls)
        self.calls.append((method, path))
        self.case.assertLess(position, len(self.responses), f"unexpected call: {(method, path)}")
        expected_method, expected_path, reply = self.responses[position]
        self.case.assertEqual((method, path), (expected_method, expected_path))
        return reply


def applied(ruleset):
    return [dict(row, ruleset_id=ruleset["id"], ruleset_source_type=ruleset["source_type"],
                 ruleset_source=ruleset["source"]) for row in ruleset["rules"]]


def summary(ruleset):
    return {key: value for key, value in ruleset.items()
            if key not in ("rules", "bypass_actors", "current_user_can_bypass")}


def setup(snapshot, classic=True):
    classic_response = response(PROTECTION, snapshot["classic"] if classic else snapshot["classic_absent"],
                                status=200 if classic else 404)
    return [response(REPO, snapshot["repository"]), response(BRANCH, snapshot["branch"]), classic_response]


def tail(rulesets, *, inactive=(), org_detail=None, branch_pages=None):
    rows = [row for ruleset in rulesets for row in applied(ruleset)]
    pages = [rows] if branch_pages is None else branch_pages
    reads = [response(paged(RULES, page), body) for page, body in enumerate(pages, 1)]
    reads.append(response(paged(INDEX, 1, "includes_parents=true&"),
                          [summary(rule) for rule in (*rulesets, *inactive)]))
    for rule in sorted(rulesets, key=lambda rule: rule["id"]):
        reads.append(response(f"{INDEX}/{rule['id']}?includes_parents=true", rule))
        if org_detail is not None and rule["id"] == org_detail["id"]:
            reads.append(response(f"/orgs/example/rulesets/{rule['id']}", org_detail))
    return reads


def v2_tail(rulesets, *, details=None):
    rows = [row for ruleset in rulesets for row in applied(ruleset)]
    reads = [response(paged(RULES, 1), rows)]
    for rule in sorted(rulesets, key=lambda rule: rule["id"]):
        root = f"/orgs/{rule['source']}/rulesets" if rule["source_type"] == "Organization" else INDEX
        document = (details or {}).get(rule["id"], rule)
        reads.append(response(f"{root}/{rule['id']}", document))
    return reads


def v2_rules(declaration, repo_id):
    github = declaration["github"]
    refs = {"include": [github["target"]], "exclude": ["refs/heads/old", "refs/heads/backup"]}
    branch = deepcopy(BASE["ruleset"])
    branch.update(id=github["rulesets"]["branch"], source_type="Repository", source="example/project",
                  bypass_actors=github["expected_bypass_actors"], conditions={"ref_name": refs})
    branch["rules"][0]["parameters"]["strict_required_status_checks_policy"] = False
    branch["rules"][1]["parameters"]["required_approving_review_count"] = 0
    review = dict(BASE["ruleset"], id=github["rulesets"]["recorded_review"],
                  conditions={"ref_name": refs, "repository_id": {"repository_ids": [github["repository_id"], 42]}},
                  bypass_actors=github["expected_bypass_actors"], rules=[
                      dict(type="workflows", parameters={"workflows": [
                          dict(repository_id=repo_id, path=github["recorded_review"]["path"],
                               sha=github["recorded_review"]["sha"])]})])
    return branch, review


def pin_reads(repository_endpoint, path, pin):
    root = f"{repository_endpoint}/git"
    ids = [str(i) + "f" * 39 for i in range(1, 5)]
    reads = [response(f"{root}/commits/{pin}", {"sha": pin, "tree": {"sha": ids[0]}})]
    for i, part in enumerate(path.split("/")):
        kind, mode = ("blob", "100644") if i == 2 else ("tree", "040000")
        reads.append(response(f"{root}/trees/{ids[i]}", {
            "sha": ids[i], "truncated": False,
            "tree": [dict(path=part, type=kind, mode=mode, sha=ids[i + 1])],
        }))
    return reads


def traces():
    """Mutate response evidence only; expectations are maintained separately."""
    snapshot = deepcopy(BASE)
    rule = snapshot["ruleset"]
    both = setup(snapshot) + tail([rule])
    classic = setup(snapshot) + tail([])
    ruleset = setup(snapshot, classic=False) + tail([rule])
    yield "classic-and-inherited", both * 2
    yield "classic-only", classic * 2
    yield "ruleset-only", ruleset * 2
    inactive = [dict(rule, id=rid, enforcement=status) for rid, status in
                [(101, "disabled"), (102, "evaluate"), (103, "active")]]
    yield "inactive-and-nonapplicable", (setup(snapshot) + tail([], inactive=inactive)) * 2
    linear = dict(rule, rules=[{"type": "required_linear_history"}])
    yield "active-without-checks", (setup(snapshot) + tail([linear])) * 2

    changed = deepcopy(snapshot)
    changed["classic"]["enforce_admins"]["enabled"] = False
    yield "admin-bypass", (setup(changed) + tail([])) * 2
    changed = deepcopy(snapshot)
    allowances = changed["classic"]["required_pull_request_reviews"]["bypass_pull_request_allowances"]
    allowances.update(users=[{"id": 11}], teams=[{"id": 22}], apps=[{"id": 33}])
    yield "classic-actors", (setup(changed) + tail([])) * 2
    actors = [
        {"actor_type": "Integration", "actor_id": 12345, "bypass_mode": "pull_request"},
        {"actor_type": "Team", "actor_id": 22, "bypass_mode": "exempt"},
        {"actor_type": "RepositoryRole", "actor_id": 5, "bypass_mode": "always"},
        {"actor_type": "DeployKey", "actor_id": None, "bypass_mode": "exempt"},
        {"actor_type": "OrganizationAdmin", "bypass_mode": "always"},
        {"actor_type": "User", "actor_id": 33, "bypass_mode": "always"},
    ]
    yield "inherited-actors", (setup(snapshot) + tail([dict(rule, bypass_actors=actors)])) * 2
    yield "changed-bypass", both + setup(snapshot) + tail([dict(rule, bypass_actors=actors)])
    reordered = deepcopy(rule)
    reordered["rules"].reverse()
    yield "same-evidence-reordered", both + setup(snapshot) + tail([reordered])

    hidden = dict(rule)
    del hidden["bypass_actors"]
    yield "organization-detail-fallback", (setup(snapshot) + tail([hidden], org_detail=rule)) * 2
    own_rule = dict(rule, source_type="Repository", source="example/project")
    missing = dict(own_rule)
    del missing["bypass_actors"]
    yield "missing-bypass", setup(snapshot) + tail([missing])
    yield "null-bypass", setup(snapshot) + tail([dict(rule, bypass_actors=None)])
    unknown_parent = setup(snapshot) + tail([hidden], org_detail=rule)
    yield "parent-forbidden", unknown_parent[:-1] + [response("/orgs/example/rulesets/314", {}, status=403)]

    path = f"{PROTECTION}/required_pull_request_reviews"
    changed = deepcopy(snapshot)
    del changed["classic"]["required_pull_request_reviews"]["bypass_pull_request_allowances"]["apps"]
    full_review = snapshot["classic"]["required_pull_request_reviews"]
    yield "classic-allowance-subresource", (setup(changed) + [response(path, full_review)] + tail([])) * 2
    disagree = deepcopy(full_review)
    disagree["bypass_pull_request_allowances"]["users"] = [{"id": 11}]
    yield "classic-allowance-disagreement", setup(changed) + [response(path, disagree)]
    unavailable = dict(full_review)
    del unavailable["bypass_pull_request_allowances"]
    changed["classic"]["required_pull_request_reviews"] = unavailable
    yield "classic-hidden-org-allowances", setup(changed) + [response(path, unavailable)]
    changed["repository"]["owner"]["type"] = "User"
    yield "classic-personal-allowance-omitted", (setup(changed) + [response(path, unavailable)] + tail([])) * 2
    for name, protection_summary, omitted in (
        ("classic-summary-checks-hidden", {"required_status_checks": {"enforcement_level": "everyone"}},
         "required_status_checks"),
        ("classic-summary-admin-disagreement", {"enforce_admins": {"enabled": False}}, None),
        ("classic-summary-pr-hidden", {"required_pull_request_reviews": full_review}, "required_pull_request_reviews"),
        ("classic-summary-bypass-disagreement",
         {"required_pull_request_reviews": dict(full_review, bypass_pull_request_allowances={"apps": [{"id": 33}]})},
         None),
        ("unknown-classic-summary-field", {"unrecognized_branch_setting": True}, None),
    ):
        changed = deepcopy(snapshot)
        changed["branch"]["protection"] = protection_summary
        if omitted:
            del changed["classic"][omitted]
        yield name, setup(changed)[:2] if name == "unknown-classic-summary-field" else setup(changed)
    yield "unknown-ruleset-detail-field", both[:-1] + [
        response(f"{INDEX}/314?includes_parents=true", dict(rule, unrecognized_ruleset_setting=True))]
    for name, value, status, process in (
        ("forbidden-classic", {"message": "Forbidden"}, 403, 1),
        ("generic-classic-404", {"message": "Not Found"}, 404, 1),
        ("malformed-body", b'{"value":', 200, 0),
        ("successful-http-failed-process", snapshot["classic"], 200, 1),
    ):
        yield name, classic[:2] + [response(PROTECTION, value, status=status, process=process)]
    yield "contradictory-protected", setup(snapshot, classic=False) + tail([])
    changed = deepcopy(snapshot)
    changed["branch"]["protection"]["enabled"] = True
    yield "contradictory-classic-indication", setup(changed, classic=False)
    yield "unknown-rule", setup(snapshot) + [
        response(paged(RULES, 1), applied(dict(rule, rules=[{"type": "future_rule"}])))]
    yield "inconsistent-detail", both[:-1] + [response(f"{INDEX}/314?includes_parents=true", linear)]

    patterns = [dict(type="commit_message_pattern", parameters={"operator": "contains", "pattern": str(i)})
                for i in range(1000)]
    many = dict(rule, rules=patterns[:100])
    extra_rule = deepcopy(rule)
    extra_rule["id"] = 315
    extra_rule["rules"][0]["parameters"]["required_status_checks"] = [{"context": "Extra", "integration_id": 7}]
    full_page, extra_page = applied(many), applied(extra_rule)
    page_one = response(paged(RULES, 1), full_page)
    page_two = response(paged(RULES, 2), extra_page)
    yield "extra-on-page-two", (setup(snapshot) + tail([many, extra_rule], branch_pages=[full_page, extra_page])) * 2
    yield "full-page-then-empty", (setup(snapshot) + tail([many], branch_pages=[full_page, []])) * 2
    yield "repeated-index-id", setup(snapshot) + [response(paged(RULES, 1), []), response(
        paged(INDEX, 1, "includes_parents=true&"), [summary(rule), dict(summary(rule), name="Different name")])]
    yield "lost-final-page", setup(snapshot) + [page_one, ("GET", paged(RULES, 2), (1, b""))]
    yield "repeated-page", setup(snapshot) + [page_one, response(paged(RULES, 2), full_page)]
    yield "contradictory-pagination", setup(snapshot) + [response(
        paged(RULES, 1), extra_page, link=f'<https://api.github.com{paged(RULES, 2)}>; rel="next"')]
    yield "page-cap", setup(snapshot) + [
        response(paged(RULES, i + 1), applied(dict(rule, rules=patterns[100 * i:100 * (i + 1)])))
        for i in range(10)]
    yield "moved-between-snapshots", both + setup(snapshot) + tail([own_rule])

    for name, rows in (
        ("missing-check", [("different", 7)]),
        ("extra-check", [("CI / test", 12345), ("Extra", 1)]),
        ("wrong-app", [("CI / test", 9)]),
        ("two-apps", [("CI / test", 12345), ("CI / test", 9)]),
        ("casefold-collision", [("CI / test", 12345), ("ci / TEST", 12345)]),
        ("duplicate-declaration", [("CI / test", 12345)] * 2),
        ("classic-null-app", [("CI / test", None)]),
        ("classic-any-app", [("CI / test", -1)]),
    ):
        changed = deepcopy(snapshot)
        checks = changed["classic"]["required_status_checks"]
        checks["contexts"] = list(dict.fromkeys(context for context, _ in rows))
        checks["checks"] = [{"context": context, "app_id": app} for context, app in rows]
        if name == "missing-check":
            del changed["classic"]["required_status_checks"]
        yield name, (setup(changed) + tail([])) * 2
    changed = deepcopy(snapshot)
    del changed["classic"]["required_status_checks"]["checks"]
    yield "classic-context-only", (setup(changed) + tail([])) * 2
    yield "bound-and-unbound", (setup(changed) + tail([rule])) * 2
    for name, row in (
        ("ruleset-any-app", {"context": "CI / test", "integration_id": -1}),
        ("ruleset-absent-app", {"context": "CI / test"}),
    ):
        changed = deepcopy(rule)
        changed["rules"][0]["parameters"]["required_status_checks"] = [row]
        yield name, (setup(snapshot, classic=False) + tail([changed])) * 2
    for name, row in (
        ("missing-classic-app", {"context": "CI / test"}),
        ("invalid-app-id", {"context": "CI / test", "app_id": True}),
    ):
        changed = deepcopy(snapshot)
        changed["classic"]["required_status_checks"]["checks"] = [row]
        yield name, setup(changed)
    changed = deepcopy(snapshot)
    del changed["classic"]["required_pull_request_reviews"]
    yield "no-pr-route", (setup(changed) + tail([])) * 2
    with_workflow = dict(rule, rules=[*rule["rules"], snapshot["workflow"]])
    yield "workflow-evidence", (setup(snapshot) + tail([with_workflow])) * 2
    bad_workflow = dict(rule, rules=[dict(type="workflows", parameters={"workflows": [{"path": "review.yml"}]})])
    yield "incomplete-workflow", setup(snapshot) + [response(paged(RULES, 1), applied(bad_workflow))]

    for name, change in (
        ("changed-repo-name", {"full_name": "Example/Renamed"}),
        ("changed-default", {"default_branch": "new-default"}),
    ):
        yield name, [response(REPO, dict(snapshot["repository"], **change))]
    changed = deepcopy(snapshot)
    changed["repository"]["id"] = 200
    yield "changed-repo-id", both + [response(REPO, changed["repository"])]
    yield "changed-tip", both + [response(REPO, snapshot["repository"]), response(
        BRANCH, dict(snapshot["branch"], commit={"sha": "b" * 40}))]
    changed = deepcopy(snapshot)
    changed["branch"]["protected"] = False
    yield "unprotected", (setup(changed, classic=False) + tail([])) * 2


class AInstalled(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.seeds = Path(cls.enterClassContext(tempfile.TemporaryDirectory())).resolve()
        cls.installed = {}

    def cmd(self, root, *args, check=True, **kwargs):
        return subprocess.run(args, cwd=root, env=self.env, stdout=subprocess.PIPE,
                              stderr=subprocess.PIPE, check=check, **kwargs)

    def git(self, root, *args, **kwargs):
        return self.cmd(root, "git", *args, **kwargs).stdout.decode().strip()

    def commit(self, root, title):
        self.git(root, "add", "-A")
        self.git(root, "commit", "-qm", title)
        return self.git(root, "rev-parse", "HEAD")

    def write(self, name, value):
        target = self.project / name
        target.write_bytes(value if isinstance(value, bytes) else (compact(value) + "\n").encode())

    def policy(self, paths, *, owner="user:42"):
        routing = f"- review-path-policy: {compact(paths)}\n" if paths else ""
        github = (f"- review-host: github\n- review-owner: {owner}\n"
                  "- review-publishers: user:12,bot:34\n") if not self.local else ""
        return ("## Configuration\n" + github + "- review-lenses: code=bot:34, design=user:12\n"
                "- owner-approval: exact-head-opt-in\n- publisher-approval: diff-carry\n" + routing).encode()

    def pin(self):
        sha = self.commit(self.project, "Update trusted fixture")
        if not self.local:
            self.git(self.project, "update-ref", "refs/remotes/origin/main", sha)
        return sha

    def evaluate(self, expectation, *args, default=True, text=False):
        argv = ("--policy-ref", "main")
        if default and not self.local:
            argv += ("--repo", "EXAMPLE/Project")
        result = self.cmd(self.project, BASH, ".prdkit/scripts/bash/review-onboarding.sh",
                          *argv, *args, *(("--json",) if not text else ()), check=False)
        state, status, codes = PLAN_OUTCOMES[expectation]
        self.assertEqual(result.returncode, status, result.stdout + result.stderr)
        self.assertEqual(result.stderr, b"")
        self.assertFalse(self.transport_calls.exists(), "plan/trapped read called gh")
        if text:
            self.assertTrue(result.stdout.endswith(state.replace("-", " ").upper().encode() + b"\n"))
            return result.stdout.decode()
        report = json.loads(result.stdout)
        self.assertEqual(report["version"], 1)
        self.assertEqual(report["readback"]["state"], state)
        self.assertEqual([row["code"] for row in report["readback"]["findings"]], codes)
        self.assertIsNone(report["readback"]["observed"])
        if report["plan"] is not None:
            self.assertEqual(report["plan_sha256"], hashlib.sha256(compact(report["plan"]).encode()).hexdigest())
        else:
            self.assertIsNone(report["plan_sha256"])
        return report

    def install(self, host):
        if host not in self.installed:
            seed = Path(tempfile.mkdtemp(dir=self.seeds))
            self.use_project(seed, host)
            self.create_installed_project(host)
            self.installed[host] = seed / "project"
        work = Path(self.enterContext(tempfile.TemporaryDirectory())).resolve()
        self.use_project(work, host)
        shutil.copytree(self.installed[host], self.project, symlinks=True)

    def use_project(self, work, host):
        self.local = host == "none"
        self.project = work / "project"
        tools = work / "tools"
        tools.mkdir()
        self.transport_calls = work / "transport-called"
        gh = tools / "gh"
        gh.write_text(f'#!/bin/sh\n: > "{self.transport_calls}"\nexit 91\n')
        gh.chmod(0o755)
        env = {key: value for key, value in os.environ.items() if not key.startswith("GIT_")}
        self.env = dict(env, PATH=f"{tools}:{os.environ['PATH']}", GIT_ALLOW_PROTOCOL="",
                         GIT_CONFIG_NOSYSTEM="1", GIT_CONFIG_GLOBAL=os.devnull)

    def create_installed_project(self, host):
        self.project.mkdir()
        work = self.project.parent
        kit = self.project / ".product-kit"
        kit.mkdir()
        for path in ("scripts", "commands", "workflows", "templates"):
            shutil.copytree(ROOT / path, kit / path)
        new_files = ("review-onboarding.sh", "review_onboarding.py", "review_onboarding_github.py",
                     "review_onboarding_owner.py")
        for name in new_files:
            if (kit / "scripts" / name).is_file():
                (kit / "scripts" / name).rename(work / name)
        for repo in (kit, self.project):
            self.git(repo, "init", "-q", "-b", "main")
            self.git(repo, "config", "user.email", "test@example.com")
            self.git(repo, "config", "user.name", "Test")
        (kit / "VERSION").write_text("10.0.0\n")
        self.commit(kit, "Source before onboarding")
        (self.project / ".gitmodules").write_text(
            '[submodule ".product-kit"]\n\tpath = .product-kit\n\turl = https://example.invalid/kit.git\n')
        self.commit(self.project, "Install from old pin")
        installer = ".product-kit/scripts/init.sh"
        self.cmd(self.project, BASH, installer, "--host", host, "--copy")
        bin_dir = self.project / ".prdkit/scripts/bash"
        self.assertFalse((bin_dir / new_files[0]).exists())
        self.write(".prdkit/memory/constitution.md", b"# Policy\n- **Rigor**: light\n")
        self.write(".prdkit/memory/agents.md", b"# Agents\n\n## Review registry\n"
                   b"| Identity | Role |\n|---|---|\n| code | reviewer |\n| design | reviewer |\n")
        self.git(self.project, "remote", "add", "origin", "git@github.com:Example/Project.git")
        self.git(self.project, "symbolic-ref", "refs/remotes/origin/HEAD", "refs/remotes/origin/main")
        self.pin()
        for name in new_files:
            if (work / name).is_file():
                (work / name).rename(kit / "scripts" / name)
        (kit / "VERSION").write_text("10.1.0\n")
        pin = self.commit(kit, "Source with onboarding")
        self.pin()
        upgraded = self.cmd(self.project, BASH, installer, "--upgrade", check=False)
        self.assertEqual(upgraded.returncode, 0, upgraded.stdout + upgraded.stderr)
        self.evaluate("opt-out")
        self.assertTrue((bin_dir / new_files[0]).is_file())
        self.assertTrue(os.access(bin_dir / new_files[0], os.X_OK))
        self.assertTrue((bin_dir / new_files[1]).is_file())
        self.assertEqual((bin_dir / new_files[2]).exists(), not self.local)
        self.assertEqual((bin_dir / new_files[3]).exists(), not self.local)
        self.assertFalse((self.project / POLICY).exists())
        sha = self.pin()
        result = self.cmd(self.project, BASH, ".prdkit/scripts/bash/check-adoption.sh",
                          "--require-source", "--head", sha, "--json", check=False)
        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
        status = json.loads(result.stdout)
        self.assertEqual((status["source_verification"], status["source_revision"]), ("verified", pin))

    def test_installed_v1_readback_uses_absolute_github_endpoint(self):
        self.install("github")
        self.write(CONFIG, self.policy(OVERLAP))
        self.write(POLICY, DECLARATION)
        sha = self.pin()
        plan = self.evaluate("committed-only")
        snapshot = deepcopy(BASE)
        snapshot["repository"].update(default_branch="main")
        snapshot["branch"].update(name="main", commit={"sha": sha})
        self.installed_readback(plan, setup(snapshot) + tail([]))

    def installed_readback(self, plan, reads):
        fixture = self.transport_calls.parent / "host"
        repo_routes = fixture / "repos/example/project/routes"
        repo_routes.mkdir(parents=True)
        org_routes = fixture / "routes"
        org_routes.mkdir()
        self.env.update(GH_STUB_DIR=str(fixture), GH_STUB_OFFLINE="false")
        shutil.copyfile(Path(__file__).parent / "gh-stub.sh", self.transport_calls.parent / "tools/gh")
        endpoints = []
        for _, endpoint, (_, raw) in reads:
            endpoint = endpoint.replace("release%2Fmain", "main")
            route = endpoint.removeprefix("/").removeprefix("repos/example/project/")
            routes = org_routes if endpoint.startswith("/orgs/") else repo_routes
            (routes / (route.translate(str.maketrans("/?&=:", "_____")) + ".http")).write_bytes(raw)
            endpoints.append(endpoint)
        result = self.cmd(self.project, BASH, ".prdkit/scripts/bash/review-onboarding.sh",
                          "--policy-ref", "main", "--repo", "EXAMPLE/Project",
                          "--json", "--readback", plan["plan_sha256"], check=False)
        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
        readback = json.loads(result.stdout)["readback"]
        self.assertEqual(readback["state"], "match")
        self.assertEqual((fixture / "requests").read_text().splitlines(), [
            "api --hostname github.com --method GET --include -H Accept: application/vnd.github+json "
            "-H X-GitHub-Api-Version: 2022-11-28 https://api.github.com" + endpoint
            for endpoint in endpoints * 2
        ])
        return readback

    def test_installed_v2_routes_readback_and_owner_cli(self):
        self.install("github")
        self.write(CONFIG, self.policy(OVERLAP))
        raw = (FIXTURES / "declaration-v2.json").read_bytes()
        declaration = json.loads(raw)
        self.write(POLICY, raw)
        self.write(MAP, APP_MAP)
        sha = self.pin()
        plan = self.evaluate("committed-only", "--require-v2")
        self.evaluate("wrong-digest", "--readback", "a" * 64)
        snapshot = deepcopy(BASE)
        repo_id = declaration["github"]["repository_id"]
        snapshot["repository"].update(default_branch="main", id=repo_id)
        snapshot["branch"].update(name="main", commit={"sha": sha})
        pin = declaration["github"]["recorded_review"]
        reads = (setup(snapshot, classic=False) + v2_tail(v2_rules(declaration, repo_id)) +
                 pin_reads(REPO, pin["path"], pin["sha"]))
        observed = self.installed_readback(plan, reads)["observed"]
        self.assertEqual(observed["workflow_blob"], "4" + "f" * 39)
        self.assertEqual(observed["workflow_source_id"], repo_id)
        self.assertEqual(observed["producers"]["CI / test"]["checks"][0]["app_id"], 12345)
        result = self.cmd(self.project, BASH, ".prdkit/scripts/bash/review-onboarding.sh", "owner", "--help")
        self.assertIn(b"verify-receipt", result.stdout)

    def test_github_plan_uses_only_committed_regular_policy(self):
        self.install("github")
        self.write(CONFIG, b"this policy is intentionally invalid\r\n")
        self.pin()
        self.evaluate("opt-out", "--readback", "a" * 64)
        self.write(CONFIG, self.policy(OVERLAP))
        self.write(POLICY, DECLARATION)
        self.write(MAP, {"version": 2, "checks": {"CI / test": "app:12345"}, "paths": {"src/**": ["CI / test"]}})
        manifest = self.project / MANIFEST
        original = manifest.read_bytes()
        manifest.write_bytes(b"".join(row for row in original.splitlines(keepends=True) if not row.startswith(b"host: ")))
        sha = self.pin()
        before = self.evaluate("legacy-header")
        plan = before["plan"]
        self.assertEqual((plan["policy_ref"], plan["policy_sha"]), ("refs/remotes/origin/main", sha))
        self.assertEqual(plan["required_checks"], {"CI / test": 12345})
        self.assertEqual(plan["conditional_checks"]["kind"], "app-bound")
        review = plan["review_policy"]
        self.assertEqual(review["paths"], [OVERLAP["paths"][1], OVERLAP["paths"][0]])
        self.assertEqual(review["tier_lenses"]["T3"], ["code", "design"])
        self.assertEqual(review["owners"], ["user:42"])
        self.assertEqual(review["publishers"], ["bot:34", "user:12"])
        self.assertEqual(review["lens_publishers"], {"code": ["bot:34"], "design": ["user:12"]})
        self.assertEqual((review["owner_approval"], review["publisher_approval"]), ("exact-head-opt-in", "diff-carry"))
        self.assertEqual(plan["expected_bypass_actors"], [])
        text = self.evaluate("legacy-header", text=True)
        self.assertIn("an overlapping lower floor is not an exemption", text)
        self.assertIn("An uncovered path fails", text)
        self.assertIn("All applicable path and effective-tier lenses", text)
        self.git(self.project, "checkout", "-qb", "candidate")
        self.write(POLICY, b"invalid candidate policy")
        self.commit(self.project, "Candidate declaration")
        self.write(CONFIG, b"invalid dirty config")
        self.git(self.project, "add", CONFIG)
        self.write(MANIFEST, b"host: none\n")
        self.assertEqual(self.evaluate("committed-only"), before)
        invalid = self.evaluate("wrong-digest", "--readback", "a" * 64)
        self.assertEqual(invalid["plan"], plan)
        for expected, args in (
            ("missing-repo", ()),
            ("wrong-repo", ("--repo", "Other/Project")),
            ("bad-branch", ("--policy-ref", "main")),
        ):
            self.evaluate(expected, *args, default=False)
        self.git(self.project, "remote", "set-url", "origin", "https://example.invalid/example/project")
        self.evaluate("invalid-origin")
        self.git(self.project, "remote", "set-url", "origin", "https://github.com/example/project.git")
        self.git(self.project, "remote", "set-url", "--add", "origin", "https://github.com/example/other.git")
        self.evaluate("ambiguous-origin")
        self.git(self.project, "config", "--unset-all", "remote.origin.url")
        self.git(self.project, "config", "remote.origin.url", "ssh://git@github.com/example/project.git")
        self.git(self.project, "update-ref", "-d", "refs/remotes/origin/main")
        self.evaluate("missing-ref")
        self.git(self.project, "symbolic-ref", "refs/remotes/origin/main", "refs/heads/main")
        self.evaluate("symbolic-ref")
        self.git(self.project, "symbolic-ref", "--delete", "refs/remotes/origin/main")
        self.write(CONFIG, self.policy(DISJOINT))
        self.write(MANIFEST, original)
        self.write(POLICY, DECLARATION)
        self.pin()
        disjoint = self.evaluate("disjoint-floors")["plan"]
        self.assertEqual(disjoint["review_policy"]["paths"], list(reversed(DISJOINT["paths"])))
        self.write(MAP, {"docs/**": ["CI / legacy"]})
        self.pin()
        self.assertEqual(self.evaluate("legacy-map")["plan"]["conditional_checks"]["kind"], "evidence-only")

    def test_local_requires_regular_readable_opt_in_from_git_objects(self):
        self.install("none")
        self.evaluate("opt-out")
        self.write(CONFIG, self.policy(OVERLAP))
        self.write(POLICY, b'{"version":1,"version":1,"required_checks":{"CI / test":"app:12345"}}\n')
        self.pin()
        # A valid worktree declaration cannot hide the malformed committed blob.
        self.write(POLICY, DECLARATION)
        invalid = self.evaluate("invalid-declaration")
        self.assertIsNone(invalid["plan"])
        self.assertEqual(invalid["readback"]["findings"][0]["source"], POLICY)
        self.pin()
        plan = self.evaluate("local")
        self.assertEqual(plan["plan"]["policy_ref"], "refs/heads/main")
        self.assertEqual(plan["plan"]["review_policy"]["approval_authority"], "project")
        self.evaluate("local-readback", "--readback", plan["plan_sha256"])
        self.evaluate("wrong-digest", "--readback", "a" * 64)
        self.write(MAP, b"!")
        self.pin()
        self.evaluate("invalid-check-map")
        for name, app in [("CI / test", "app:5"), ("ci / TEST", "app:12345")]:
            self.write(MAP, {"version": 2, "checks": {name: app}, "paths": {"docs/**": [name]}})
            self.pin()
            self.evaluate("conflicting-check-binding")
        (self.project / MAP).unlink()
        self.write(CONFIG, self.policy({"paths": [{"glob": "**", "min_tier": "T2", "require": ["missing"]}]}))
        self.pin()
        self.evaluate("unmapped-lens")
        self.write(CONFIG, self.policy(OVERLAP).replace(b"- review-path-policy:", b"- Review-path-policy:"))
        self.pin()
        self.evaluate("invalid-policy")
        self.write(CONFIG, self.policy(OVERLAP))
        (self.project / POLICY).unlink()
        (self.project / POLICY).symlink_to("config.md")
        self.pin()
        self.evaluate("symlink-opt-in")
        (self.project / POLICY).unlink()
        self.write(POLICY, DECLARATION)
        self.pin()
        blob = self.git(self.project, "rev-parse", f"HEAD:{POLICY}")
        (self.project / ".git/objects" / blob[:2] / blob[2:]).unlink()
        self.evaluate("unreadable-opt-in")

    def test_installed_v2_projection_matches_writer_and_v1_output(self):
        self.install("github")
        self.write(CONFIG, self.policy(OVERLAP).replace(b"- publisher-approval: diff-carry\n", b""))
        raw = (FIXTURES / "declaration-v2.json").read_bytes()
        declaration = json.loads(raw)
        # The documented writer and installed reader use the same literal byte oracle.
        rendered = self.cmd(self.project, sys.executable, "-m", "json.tool", "--sort-keys", "--compact",
                            input=json.dumps(declaration, indent=2, ensure_ascii=False).encode()).stdout
        self.assertEqual(rendered, raw)
        self.write(MAP, APP_MAP)

        self.evaluate("invalid-declaration", "--require-v2")
        self.write(POLICY, DECLARATION)
        self.pin()
        legacy = self.evaluate("committed-only")["plan"]
        self.evaluate("invalid-declaration", "--require-v2")
        self.write(POLICY, raw)
        self.pin()
        report = self.evaluate("committed-only", "--require-v2")
        plan = report["plan"]
        github = plan["github"]
        self.assertEqual(github, {
            "repository": "example/project", "repository_id": 5000000000, "target": "refs/heads/main",
            "rulesets": {"branch": 314, "recorded_review": 315}, "queue": None,
            "recorded_review": dict(declaration["github"]["recorded_review"], source_repository="example/project"),
        })
        self.assertEqual(plan["producers"], {
            "CI / test": {"job": "unit café", "source": "reviewed-delta", "subjects": ["group", "head"],
                          "workflow": ".github/workflows/verify.yaml"},
        })
        self.assertEqual(plan["expected_bypass_actors"], [
            {"actor_id": 12345, "actor_type": "Integration", "bypass_mode": "pull_request"},
            {"actor_id": 22, "actor_type": "Team", "bypass_mode": "exempt"},
            {"actor_id": None, "actor_type": "OrganizationAdmin", "bypass_mode": "always"},
        ])
        self.assertEqual(legacy["review_policy"]["publisher_approval"], "exact-head")
        self.assertEqual(dict(plan, policy_sha=legacy["policy_sha"]), legacy | {
            "github": github, "producers": plan["producers"], "expected_bypass_actors": plan["expected_bypass_actors"],
        })
        self.assertIn("GitHub protection policy:", self.evaluate("committed-only", text=True))
        self.evaluate("wrong-digest", "--readback", "a" * 64)

    def test_local_does_not_require_hosted_projection(self):
        self.install("none")
        self.evaluate("opt-out", "--require-v2")
        self.write(CONFIG, self.policy(None))
        self.write(POLICY, DECLARATION)
        self.pin()
        self.evaluate("local", "--require-v2")
        self.write(POLICY, dict(DECLARATION, version=2))
        self.pin()
        plan = self.evaluate("local", "--require-v2")["plan"]
        self.assertNotIn("github", plan)
        self.assertNotIn("producers", plan)

    def test_github_reads_committed_issuer_registry_and_host(self):
        self.install("github")
        self.write(POLICY, DECLARATION)
        self.write(CONFIG, self.policy(None))
        self.pin()
        self.evaluate("invalid-policy")
        self.write(CONFIG, self.policy(OVERLAP, owner="user:<numeric owner id>"))
        self.pin()
        self.evaluate("invalid-issuers")
        self.write(CONFIG, self.policy(OVERLAP))
        self.write(".prdkit/memory/agents.md", b"## Review registry\n| Identity | Role |\n|---|---|\n"
                   b"| code | maker |\n| design | reviewer |\n")
        self.pin()
        self.evaluate("ineligible-lens")
        self.write(MANIFEST, b"host: other\n")
        self.pin()
        report = self.evaluate("unsupported-host")
        self.assertIn("Unsupported Product-Kit host", report["readback"]["findings"][0]["message"])


class OnboardingDeclaration(unittest.TestCase):
    def setUp(self):
        sys.path.insert(0, str(ROOT / "scripts"))
        self.addCleanup(sys.path.pop, 0)

    def plan(self, raw, *, check_map=APP_MAP, require_v2=True):
        from review_onboarding import CommittedPolicy, build_plan, options

        tip = "1a" * 20
        blobs = {POLICY: raw, MAP: (compact(check_map) + "\n").encode()}

        def blob(sha, path):
            self.assertEqual(sha, tip)
            return blobs[path]

        reader = Mock(spec=CommittedPolicy)
        reader.select.return_value = ("github", "refs/remotes/origin/main", tip)
        reader.blob.side_effect = blob
        reader.host.return_value = "github"
        reader.repo.return_value = "example/project"
        args = options(["--repo", "example/project", "--policy-ref", "main",
                        *(["--require-v2"] if require_v2 else [])])
        # Installed tests exercise the shell's reviewer-policy extraction.
        with patch("review_onboarding.review_policy", return_value={}):
            return build_plan(reader, args)

    def test_malformed_v1_declarations(self):
        from review_onboarding import Invalid, onboarding_declaration

        bad_declarations = [
            b'{"version":1,"version":1,"required_checks":{"CI":"app:1"}}',
            b'{"version":1,"required_checks":{"CI":"app:1","CI":"app:1"}}',
            b'{"version":1,"required_checks":{"CI":"app:1","ci":"app:1"}}',
            b'{"version":1,"required_checks":{"CI":"app:1"},"bypass_actors":[]}',
            b'{"version":NaN,"required_checks":{"CI":"app:1"}}',
            b'{"version":true,"required_checks":{"CI":"app:1"}}',
            b'{"version":1.0,"required_checks":{"CI":"app:1"}}',
            b'{"version":1,"required_checks":{"\xff":"app:1"}}',
            b'{"version":1,"required_checks":{}}',
        ] + [(compact(dict(version=1, required_checks={"CI": app})) + "\n").encode() for app in
             ("app:0", "app:-1", "app:2147483648", "app:01", "123", True)]
        for raw in bad_declarations:
            with self.subTest(declaration=raw):
                with self.assertRaises(Invalid) as rejected:
                    onboarding_declaration(raw, hosted=False, require_v2=False)
                self.assertEqual(rejected.exception.finding["code"], "invalid-declaration")

    def test_v2_projection_refuses_invalid_or_noncanonical_declarations(self):
        from review_onboarding import Invalid

        raw = (FIXTURES / "declaration-v2.json").read_bytes()
        declaration = json.loads(raw)

        def encoded(value):
            return (compact(value) + "\n").encode()

        def rejected(data, *messages, **kwargs):
            with self.assertRaises(Invalid) as refusal:
                self.plan(data, **kwargs)
            finding = refusal.exception.finding
            self.assertEqual((finding["code"], finding["source"]), ("invalid-declaration", POLICY))
            for message in messages:
                self.assertIn(message, finding["message"])

        rejected(None, "No committed version", "github", "producers")
        rejected(encoded(DECLARATION), "Version 1", "github", "producers")
        queued = deepcopy(declaration)
        queue = {"method": "SQUASH", "strategy": "ALLGREEN", "max_members": 1}
        queued["github"].update(queue=queue, expected_bypass_actors=[])
        queued["github"]["recorded_review"]["source_repository"] = "Example/Workflow-Source"
        projected = self.plan(encoded(queued))
        self.assertEqual(projected["github"]["queue"], queue)
        self.assertEqual(projected["github"]["recorded_review"]["source_repository"], "example/workflow-source")
        self.assertEqual(projected["expected_bypass_actors"], [])
        for path, replacement in (
            (("version",), 3), (("version",), True), (("github",), None),
            (("github", "repository"), "other/project"), (("github", "target"), "refs/heads/other"),
            (("github", "repository_id"), "5000000000"), (("github", "rulesets", "branch"), True),
            (("github", "recorded_review", "source_repository"), "other/.."),
            (("github", "recorded_review", "path"), ".github/workflows/../verify.yml"),
            *((("github", "recorded_review", "sha"), pin) for pin in
              ("0" * 40, "f" * 40, "01" * 19, "AB12" * 10, "gh12" * 10, None)),
            (("github", "expected_bypass_actors"), [{"actor_type": "Team", "actor_id": True, "bypass_mode": "always"}]),
            (("github", "expected_bypass_actors"), [{"actor_type": "Team", "actor_id": 22, "bypass_mode": "unknown"}]),
            (("github", "expected_bypass_actors"), declaration["github"]["expected_bypass_actors"] * 2),
            (("github", "queue"), None), (("github", "queue", "method"), "squash"),
            (("github", "queue", "strategy"), "unknown"), (("github", "queue", "max_members"), 0),
            (("producers",), {"ci / TEST": declaration["producers"]["CI / test"]}),
            (("producers", "CI / test"), declaration["producers"]["CI / test"] | {"app": 12345}),
            (("producers", "CI / test", "subjects"), ["head", "head"]),
            (("producers", "CI / test", "subjects"), ["candidate"]),
            (("producers", "CI / test", "source"), "unknown"),
        ):
            with self.subTest(field=path, replacement=replacement):
                invalid = deepcopy(queued)
                field = invalid
                for part in path[:-1]:
                    field = field[part]
                field[path[-1]] = replacement
                if path == ("version",):
                    rejected(encoded(invalid), f"Version {replacement!r}", "github", "producers")
                else:
                    rejected(encoded(invalid), "Version 2")
        rejected(encoded({"version": 2, "required_checks": DECLARATION["required_checks"]}),
                 "Version 2 is missing required fields: github, producers")
        reordered = {"version": 2} | declaration
        noncanonical = (raw[:-1], raw[:-1] + b"\r\n", raw.replace(b"\\u00e9", "é".encode()),
                        (json.dumps(declaration, indent=2) + "\n").encode(),
                        (json.dumps(reordered, separators=(",", ":")) + "\n").encode())
        for spelling in noncanonical:
            with self.subTest(spelling=spelling):
                rejected(spelling, "canonical JSON", require_v2=False)
        rejected(b'{"version":2,' + raw[1:], "duplicate JSON key", require_v2=False)
        rejected(raw, "review-checks.json version 2", check_map={"src/**": ["CI / test"]})


class GitHubReadback(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        sys.path.insert(0, str(ROOT / "scripts"))
        cls.addClassCleanup(sys.path.pop, 0)
        cls.enterClassContext(patch("review_onboarding_github.observed_at", return_value=OBSERVED_AT))

    def test_v2_parity_with_native_readers(self):
        from review_checks import names_for_path, parse_map
        from review_onboarding import onboarding_declaration
        from review_onboarding_github import project_protection, ruleset_bypass

        raw = (FIXTURES / "declaration-v2.json").read_bytes()
        declaration, required = onboarding_declaration(raw, hosted=True, require_v2=True)
        rules, apps = parse_map(compact(APP_MAP).encode())
        projected = project_protection(declaration, "example/project", "main", apps)
        self.assertEqual(list(projected["producers"]), names_for_path(rules, "src/main"))
        self.assertEqual(required, apps)
        self.assertEqual(projected["expected_bypass_actors"], ruleset_bypass(
            declaration["github"]["expected_bypass_actors"], "fixture", "Organization"))

    def test_v2_registration_replays(self):
        from review_onboarding import onboarding_declaration
        from review_onboarding_github import project_protection, readback

        declaration, checks = onboarding_declaration((FIXTURES / "declaration-v2.json").read_bytes(),
                                                     hosted=True, require_v2=True)
        github = declaration["github"]
        github["target"] = "refs/heads/release/main"
        repo_id = github["repository_id"]
        pin = github["recorded_review"]
        plan = dict(repo="example/project", branch="release/main", policy_sha="a" * 40,
                    required_checks=checks, conditional_checks={"checks": dict(checks)})
        plan.update(project_protection(declaration, plan["repo"], plan["branch"], checks))
        snapshot = deepcopy(BASE)
        snapshot["repository"]["id"] = repo_id
        branch, review = v2_rules(declaration, repo_id)
        prefix = setup(snapshot, classic=False)
        pin_gets = pin_reads(REPO, pin["path"], pin["sha"])
        baseline = prefix + v2_tail([branch, review]) + pin_gets

        def replay(name, reads, state, codes, *, twice=True, desired=plan, message=None):
            with self.subTest(case=name):
                requests = reads * 2 if twice else reads
                transport = FixtureTransport(self, requests)
                actual, findings, observed = readback(desired, transport)
                self.assertEqual((actual, sorted(row["code"] for row in findings)), (state, sorted(codes)), findings)
                self.assertEqual(len(transport.calls), len(requests))
                if message is not None:
                    self.assertIn(message, findings[0]["message"])
                if state == "cannot-verify":
                    self.assertTrue(any(row["observed_at"].endswith("+00:00") for row in findings
                                        if "observed_at" in row))
                return observed

        observed = replay("self source", baseline, "match", [])
        self.assertRegex(observed["snapshot_sha256"], r"^[0-9a-f]{64}$")
        reordered = deepcopy(branch)
        reordered["rules"].reverse()
        reordered["bypass_actors"].reverse()
        repeated = replay("applied rules and bypass actors reordered",
                          baseline + prefix + v2_tail([review, reordered]) + pin_gets,
                          "match", [], twice=False)
        self.assertEqual(repeated["snapshot_sha256"], observed["snapshot_sha256"])
        for conditions in ({"ref_name": {"include": ["~ALL"]}},
                           {"ref_name": {"include": [github["target"]]}},
                           {"ref_name": {"include": [github["target"]], "exclude": []}}, None):
            details = {branch["id"]: dict(branch, conditions=conditions)}
            repeated = replay(("detail conditions do not affect the verdict or digest", conditions),
                              baseline + prefix + v2_tail([branch, review], details=details) + pin_gets,
                              "match", [], twice=False)
            self.assertEqual(repeated["snapshot_sha256"], observed["snapshot_sha256"])
        details = {review["id"]: dict(review, rules=[{"type": "required_signatures"}])}
        repeated = replay("detail rule inventory does not replace applied rules",
                          baseline + prefix + v2_tail([branch, review], details=details) + pin_gets,
                          "match", [], twice=False)
        self.assertEqual(repeated["snapshot_sha256"], observed["snapshot_sha256"])
        replay("wrong protected repo", [response(REPO, dict(snapshot["repository"], id=100))],
               "cannot-verify", ["live-binding"], twice=False)

        for update in ({"ref": "refs/heads/main"}, {"ref": pin["sha"]},
                       {"sha": "0" * 40}, {"sha": "1a" * 20}, {"repository_id": 42}, {"path": ".github/workflows/other.yml"}):
            changed = deepcopy(review)
            row = changed["rules"][0]["parameters"]["workflows"][0]
            if "ref" in update:
                # A ref-only registration cannot establish an immutable commit.
                if update["ref"] == pin["sha"]:
                    row.pop("sha")
            row.update(update)
            replay(update, prefix + v2_tail([branch, changed]), "mismatch", ["workflow-source"])
        replay("declared workflow for another repository is absent from applied rules",
               prefix + v2_tail([branch]), "mismatch", ["missing-ruleset"])
        replay("declared branch ruleset excluding the ref is absent from applied rules",
               prefix + v2_tail([review]) + pin_gets, "mismatch",
               ["missing-ruleset", "missing-check", "missing-pr-requirement"])
        replay("no effective rules despite the branch summary's protected flag",
               prefix + v2_tail([]), "mismatch",
               ["missing-ruleset", "missing-ruleset", "missing-check", "missing-pr-requirement"])
        repo_workflow = dict(review, source="example/project", source_type="Repository")
        replay("wrong workflow scope", prefix + v2_tail([branch, repo_workflow]), "mismatch", ["workflow-scope"])
        replay("status and PR rules in wrong ruleset", prefix + v2_tail([
            dict(branch, rules=[{"type": "non_fast_forward"}]), dict(review, rules=review["rules"] + branch["rules"])
        ]) + pin_gets, "mismatch", ["rule-scope", "rule-scope"])

        external = "/repos/example/workflow"
        external_plan = deepcopy(plan)
        external_plan["github"]["recorded_review"]["source_repository"] = "example/workflow"
        external_review = v2_rules(declaration, 42)[1]
        external_reads = prefix + v2_tail([branch, external_review])
        external_identity = response(external, {"full_name": "Example/Workflow", "id": 42})
        replay("separate workflow repository", external_reads + [external_identity] +
               pin_reads(external, pin["path"], pin["sha"]), "match", [], desired=external_plan)
        replay("workflow source inaccessible", external_reads + [response(external, {}, status=403)],
               "cannot-verify", ["http-status"], twice=False, desired=external_plan)
        replay("pinned commit inaccessible", baseline[:-4] + [response(pin_gets[0][1], {}, status=404)],
               "cannot-verify", ["http-status"], twice=False)
        for change in ({"truncated": True}, {"tree": [
            {"path": pin["path"].split("/")[-1], "type": "blob", "mode": "120000", "sha": "4" + "f" * 39}
        ]}):
            endpoint = pin_gets[-1][1]
            replay(change, baseline[:-1] + [response(endpoint, {"sha": "3" + "f" * 39,
                                                               "truncated": False, "tree": [], **change})],
                   "cannot-verify", ["incomplete-evidence"], twice=False)

        changed = deepcopy(branch)
        changed["rules"][0]["parameters"]["required_status_checks"][0]["integration_id"] = 42
        replay("wrong App", prefix + v2_tail([changed, review]) + pin_gets, "mismatch", ["wrong-app"])
        changed["rules"][0]["parameters"]["required_status_checks"] = [{"context": "Extra", "integration_id": 42}]
        replay("missing and extra check", prefix + v2_tail([changed, review]) + pin_gets,
               "mismatch", ["extra-check", "missing-check"])
        inherited = deepcopy(BASE["ruleset"])
        inherited.update(id=316, rules=inherited["rules"] + [{"type": "required_linear_history"}])
        replay("stricter inherited rules", prefix + v2_tail([branch, review, inherited]) + pin_gets,
                "mismatch", ["rule-scope", "approval-strictness", "check-strictness"])
        replay("inherited rules absent from the applied inventory require no reads", baseline, "match", [])

        with_reviewers = deepcopy(branch)
        pr_params = with_reviewers["rules"][1]["parameters"]
        pr_params["required_reviewers"] = []
        empty = replay("empty native reviewer requirements", prefix + v2_tail([with_reviewers, review]) + pin_gets,
                       "match", [])
        self.assertEqual(empty["snapshot_sha256"], observed["snapshot_sha256"])
        pr_params["required_reviewers"] = [
            {"reviewer": {"type": "Team", "id": 22}, "file_patterns": ["src/**"], "minimum_approvals": 1}
        ]
        replay("additional native reviewer requirements", prefix + v2_tail([with_reviewers, review]) + pin_gets,
               "mismatch", ["approval-strictness"])
        pr_params["required_reviewers"][0]["reviewer"]["type"] = "Unknown"
        replay("unrecognized native reviewer requirements", prefix + v2_tail([with_reviewers, review])[:1],
               "cannot-verify", ["incomplete-evidence"], twice=False)

        replay("stricter classic protection", setup(snapshot) + v2_tail([branch, review]) + pin_gets,
               "mismatch", ["unexpected-classic"])
        restricted = deepcopy(snapshot)
        restrictions = {"users": [{"id": 11}, {"id": 22}]}
        restricted["classic"]["required_pull_request_reviews"]["dismissal_restrictions"] = restrictions
        classic_tail = v2_tail([branch, review]) + pin_gets
        original_restrictions = setup(restricted) + classic_tail
        original = replay("classic dismissal restrictions", original_restrictions, "mismatch", ["unexpected-classic"])
        restrictions["users"].reverse()
        reordered = replay("classic dismissal actors reordered", original_restrictions + setup(restricted) + classic_tail,
                           "mismatch", ["unexpected-classic"], twice=False)
        self.assertEqual(reordered["snapshot_sha256"], original["snapshot_sha256"])
        restrictions["users"][0]["id"] = 33
        changed_restrictions = setup(restricted) + classic_tail
        updated = replay("classic dismissal actor changes", changed_restrictions, "mismatch", ["unexpected-classic"])
        self.assertNotEqual(updated["snapshot_sha256"], original["snapshot_sha256"])
        replay("classic dismissal actor changes between reads", original_restrictions + changed_restrictions,
               "cannot-verify", ["snapshot-changed"], twice=False)
        minimal_details = {rule["id"]: {key: rule[key] for key in ("id", "enforcement", "bypass_actors")}
                           for rule in (branch, review)}
        minimal = replay("source details only need identity and bypass actors",
                         prefix + v2_tail([branch, review], details=minimal_details) + pin_gets, "match", [])
        self.assertEqual(minimal["snapshot_sha256"], observed["snapshot_sha256"])
        for offset, rule in enumerate(sorted((branch, review), key=lambda rule: rule["id"]), len(prefix) + 1):
            source = rule["source_type"]
            endpoint = baseline[offset][1]
            for status in (403, 404):
                replay((source, status), baseline[:offset] + [response(endpoint, {}, status=status)],
                       "cannot-verify", ["http-status"], twice=False, message=f"HTTP {status}")
            detail = minimal_details[rule["id"]]
            for changed, reason in (
                ({"id": rule["id"], "enforcement": "active"}, "bypass actors are not visible"),
                (dict(detail, id=999), "ID does not match"),
                (dict(detail, enforcement="evaluate"), "detail is not active"),
            ):
                replay((source, reason), baseline[:offset] + [response(endpoint, changed)],
                       "cannot-verify", ["incomplete-evidence"], twice=False, message=reason)
        extra_team = {"actor_type": "Team", "actor_id": 41, "bypass_mode": "always"}
        actors = review["bypass_actors"] + [extra_team]
        details = {review["id"]: dict(review, bypass_actors=actors)}
        changed_actors = prefix + v2_tail([branch, review], details=details) + pin_gets
        updated = replay("organization source detail adds an extra bypass team", changed_actors,
                         "mismatch", ["bypass-drift"])
        self.assertNotEqual(updated["snapshot_sha256"], observed["snapshot_sha256"])
        replay("ruleset bypass actors change between reads", baseline + changed_actors,
               "cannot-verify", ["snapshot-changed"], twice=False)
        empty_declaration = deepcopy(declaration)
        empty_declaration["github"]["expected_bypass_actors"] = []
        empty_plan = dict(plan)
        empty_plan.update(project_protection(empty_declaration, plan["repo"], plan["branch"], checks))
        empty_branch, empty_review = (dict(rule, bypass_actors=[]) for rule in (branch, review))
        empty_baseline = prefix + v2_tail([empty_branch, empty_review]) + pin_gets
        empty_observed = replay("empty bypass plan", empty_baseline, "match", [], desired=empty_plan)
        detail_at = [read[1] for read in empty_baseline].index(f"/orgs/example/rulesets/{empty_review['id']}")
        for mode in ("never", "exempt", "pull_requests_only", "always"):
            marked = {empty_review["id"]: dict(empty_review, current_user_can_bypass=mode)}
            marked_reads = prefix + v2_tail([empty_branch, empty_review], details=marked) + pin_gets
            if mode == "never":
                both = replay(("caller bypass mode in both scans", mode), marked_reads, "match", [],
                              desired=empty_plan)
                second = replay(("caller bypass mode only in the second scan", mode),
                                empty_baseline + marked_reads, "match", [], desired=empty_plan, twice=False)
                self.assertEqual(both["snapshot_sha256"], empty_observed["snapshot_sha256"])
                self.assertEqual(second["snapshot_sha256"], empty_observed["snapshot_sha256"])
                continue
            for name, reads in (("both scans", marked_reads[:detail_at + 1]),
                                ("only the second scan", empty_baseline + marked_reads[:detail_at + 1])):
                replay(("caller bypass mode in " + name, mode), reads, "cannot-verify", ["incomplete-evidence"],
                       desired=empty_plan, twice=False, message="contradicts the empty ruleset bypass")
        replay("unrecognized caller bypass mode", prefix + v2_tail([empty_branch, empty_review], details={
            empty_review["id"]: dict(empty_review, current_user_can_bypass="sometimes")}), "cannot-verify",
            ["incomplete-evidence"], twice=False, desired=empty_plan, message="Unrecognized caller")
        listed = {review["id"]: dict(review, current_user_can_bypass="always")}
        replay("caller bypass with listed actors", prefix + v2_tail([branch, review], details=listed) + pin_gets,
               "match", [])

        tools = [dict(tool="CodeQL", alerts_threshold="errors", security_alerts_threshold="high_or_higher"),
                 dict(tool="Scanner", alerts_threshold="all", security_alerts_threshold="all")]
        lists = {"required_deployments": ("required_deployment_environments", ["staging", "production", "preview"]),
                 "code_scanning": ("code_scanning_tools", tools)}
        for kind, (key, members) in lists.items():
            def inherited(items):
                rule = deepcopy(BASE["ruleset"])
                rule.update(id=316, rules=[dict(type=kind, parameters={key: list(items)})])
                return rule

            def drift(items, **options):
                return prefix + v2_tail([branch, review, inherited(items)]) + pin_gets

            first = replay((kind, "undeclared inherited rule"), drift(members), "mismatch", ["rule-scope"])
            reordered = replay((kind, "reversed within both scans"), drift(members[::-1]), "mismatch", ["rule-scope"])
            self.assertEqual(reordered["snapshot_sha256"], first["snapshot_sha256"])
            between = replay((kind, "reversed between scans"), drift(members) + drift(members[::-1]),
                             "mismatch", ["rule-scope"], twice=False)
            self.assertEqual(between["snapshot_sha256"], first["snapshot_sha256"])
            shrunk = replay((kind, "membership removed"), drift(members[:-1]), "mismatch", ["rule-scope"])
            self.assertNotEqual(shrunk["snapshot_sha256"], first["snapshot_sha256"])
            replay((kind, "membership changes between scans"), drift(members) + drift(members[:-1]),
                   "cannot-verify", ["snapshot-changed"], twice=False)
        replay("unknown active capability", prefix + [response(paged(RULES, 1),
               applied(dict(review, rules=[{"type": "future_rule"}])))], "cannot-verify", ["incomplete-evidence"],
               twice=False)
        conditional = deepcopy(plan)
        conditional["producers"]["Extra"] = conditional["producers"]["CI / test"]
        conditional["conditional_checks"]["checks"]["Extra"] = 42
        replay("conditional producer without a host binding", baseline, "cannot-verify",
               ["producer-binding-unobservable"], desired=conditional)

        queue = dict(method="SQUASH", strategy="ALLGREEN", max_members=1)
        queued_plan = dict(plan, github=dict(plan["github"], queue=queue))
        params = dict(merge_method="SQUASH", grouping_strategy="ALLGREEN", max_entries_to_merge=1,
                      check_response_timeout_minutes=60, max_entries_to_build=1, min_entries_to_merge=1,
                      min_entries_to_merge_wait_minutes=0)
        queued_branch = dict(branch, rules=branch["rules"] + [dict(type="merge_queue", parameters=params)])
        queued = prefix + v2_tail([queued_branch, review]) + pin_gets
        replay("declared queue", queued, "match", [], desired=queued_plan)
        replay("queue in direct mode", queued, "mismatch", ["rule-scope"])
        replay("declared queue absent", baseline, "mismatch", ["rule-scope"], desired=queued_plan)
        params["max_entries_to_merge"] = 2
        replay("queue cap differs", prefix + v2_tail([queued_branch, review]) + pin_gets,
               "mismatch", ["queue-drift"], desired=queued_plan)

    def check_replay(self, name, responses, expected, calls):
        from review_onboarding import EXITS
        from review_onboarding_github import readback

        with self.subTest(fixture=name):
            plan = dict(repo="example/project", branch="release/main", policy_sha="a" * 40,
                        required_checks={"CI / test": 12345})
            transport = FixtureTransport(self, responses * 2)
            state, findings, observed = readback(plan, transport)
            self.assertEqual([state, EXITS[state], sorted(row["code"] for row in findings)],
                             expected, findings)
            self.assertEqual(len(transport.calls), calls)
            if state == "cannot-verify":
                self.assertIsNone(observed)

    def test_optional_evidence(self):
        match = ["match", 0, []]
        refusal = ["cannot-verify", 3, ["incomplete-evidence"]]
        shot = deepcopy(BASE)
        rule = shot["ruleset"]
        rule["rules"][1]["parameters"]["required_reviewers"] = []
        self.check_replay("empty native reviewer list remains unsupported in v1",
                          setup(shot) + tail([rule])[:1], refusal, 4)
        # These optional REST fields may be absent. Only the published nullable fields accept null.
        for section, trail, fields, reject_at in (
            ("classic", (), ("required_status_checks", "required_pull_request_reviews", "restrictions",
                             "required_signatures", "required_linear_history", "required_conversation_resolution",
                             "allow_force_pushes", "allow_deletions", "allow_fork_syncing", "block_creations",
                             "lock_branch", "enabled", "url", "name", "protection_url"), 3),
            ("classic", ("required_status_checks",), ("strict", "url", "contexts_url", "enforcement_level"), 3),
            ("classic", ("required_pull_request_reviews",), ("require_last_push_approval", "url",
                                                            "dismissal_restrictions"), 3),
            ("branch", (), ("required_approving_review_count",), 2),
            ("branch", ("protection",), ("required_status_checks", "required_pull_request_reviews",
                                         "enforce_admins", "restrictions", "required_signatures"), 2),
            ("ruleset", (), ("current_user_can_bypass", "node_id", "_links", "created_at", "updated_at"), 6),
        ):
            for key in fields:
                for present in (False, True):
                    shot = deepcopy(BASE)
                    obj = shot[section]
                    for part in trail:
                        obj = obj[part]
                    obj.pop(key, None)
                    if present:
                        obj[key] = None
                    reads = setup(shot) + tail([shot["ruleset"]])
                    if section == "ruleset":
                        reads[4] = response(paged(INDEX, 1, "includes_parents=true&"), [summary(BASE["ruleset"])])
                    self.check_replay((section, trail, key, present), reads,
                                      refusal if present else match, reject_at if present else 2 * len(reads))
        shot = deepcopy(BASE)
        shot["ruleset"].update(conditions=None, _links={"html": None})
        reads = setup(shot) + tail([shot["ruleset"]])
        self.check_replay("documented-nullable-ruleset-metadata", reads, match, 2 * len(reads))

    def test_evidence_reconciliation(self):
        match = ["match", 0, []]
        refusal = ["cannot-verify", 3, ["incomplete-evidence"]]
        changed = ["cannot-verify", 3, ["snapshot-changed"]]
        snapshot = deepcopy(BASE)
        rule = snapshot["ruleset"]
        both = setup(snapshot) + tail([rule])
        for classic, count, agrees in ((False, 1, False), (False, 0, True), (True, 2, False), (True, 1, True)):
            shot = deepcopy(snapshot)
            shot["branch"]["required_approving_review_count"] = count
            reads = setup(shot, classic=classic) + tail([rule])
            self.check_replay(("branch-side-approval-count", classic, count), reads,
                              match if agrees else refusal, 2 * len(reads) if agrees else 3)
        for mode in ("always", "pull_requests_only", "exempt", "never", "unknown", 1, [], None):
            reads = setup(snapshot) + tail([dict(rule, current_user_can_bypass=mode)])
            self.check_replay(("caller-bypass-with-empty-actors", mode), reads,
                              match if mode == "never" else refusal, 2 * len(reads) if mode == "never" else 6)
        index_path = paged(INDEX, 1, "includes_parents=true&")
        index_row = dict(summary(rule), current_user_can_bypass="always")
        reads = both[:4] + [response(index_path, [index_row])] + both[5:]
        self.check_replay("index-caller-bypass-contradiction", reads, refusal, 6)
        reads = both + setup(snapshot) + tail([dict(rule, current_user_can_bypass="never")])
        self.check_replay("changed-caller-bypass-visibility", reads, changed, len(reads))
        hidden = {key: value for key, value in rule.items() if key != "bypass_actors"}
        fallback = setup(snapshot) + tail([hidden], org_detail=rule)
        self.check_replay("changed-ruleset-visibility", both + fallback, changed, len(both + fallback))
        self.check_replay("fallback-caller-bypass-contradiction",
                          setup(snapshot) + tail([dict(hidden, current_user_can_bypass="exempt")], org_detail=rule),
                          refusal, 7)
        actor = {"actor_type": "Team", "actor_id": 22, "bypass_mode": "exempt"}
        self.check_replay("fallback-caller-bypass-mode-disagreement",
                          setup(snapshot) + tail([dict(hidden, current_user_can_bypass="never")],
                                                 org_detail=dict(rule, bypass_actors=[actor],
                                                                 current_user_can_bypass="exempt")),
                          refusal, 7)
        self.check_replay("nonempty-actors-include-caller-bypass",
                          setup(snapshot) + tail([dict(rule, current_user_can_bypass="exempt", bypass_actors=[actor])]),
                          ["mismatch", 1, ["unexpected-bypass"]], 12)
        for key in ("users", "teams", "apps"):
            shot = deepcopy(snapshot)
            review = shot["classic"]["required_pull_request_reviews"]
            del review["bypass_pull_request_allowances"][key]
            subresource = response(f"{PROTECTION}/required_pull_request_reviews",
                                   snapshot["classic"]["required_pull_request_reviews"])
            reads = both + setup(shot) + [subresource] + tail([rule])
            self.check_replay(("changed-classic-visibility", key), reads, changed, len(reads))
        shot = deepcopy(snapshot)
        shot["branch"]["required_approving_review_count"] = 1
        reads = both + setup(shot) + tail([rule])
        self.check_replay("changed-branch-summary-visibility", reads, changed, len(reads))

    def test_advertised_pages(self):
        snapshot = deepcopy(BASE)
        rule = snapshot["ruleset"]
        many = dict(rule, rules=[dict(type="commit_message_pattern",
                                      parameters={"operator": "contains", "pattern": str(i)}) for i in range(100)])
        # A full page without a promise of further data may end at an empty sentinel.
        # An advertised next or last page must carry data.
        for endpoint, prefix, full in (
            (RULES, "", applied(many)),
            (INDEX, "includes_parents=true&", [summary(dict(rule, id=i)) for i in range(1, 101)]),
        ):
            normal = setup(snapshot) + tail([many] if endpoint == RULES else [])
            before, after = (normal[:3], normal[4:]) if endpoint == RULES else (normal[:4], normal[5:])
            first = paged(endpoint, 1, prefix)
            second = paged(endpoint, 2, prefix)
            for relations in ((), ("next",), ("last",), ("next", "last")):
                link = ", ".join(f'<https://api.github.com{second}>; rel="{rel}"' for rel in relations)
                reads = before + [response(first, full, link=link), response(second, [])] + after
                expected = ["cannot-verify", 3, ["incomplete-evidence"]] if relations else ["match", 0, []]
                calls = len(before) + 2 if relations else len(reads) * 2
                self.check_replay((endpoint, relations), reads, expected, calls)
            terminal = f'<https://api.github.com{first}>; rel="last"'
            next_link = f'<https://api.github.com{second}>; rel="next"'
            refusal = ["cannot-verify", 3, ["incomplete-evidence"]]
            for name, link in (("contradictory-links", f"{terminal}, {next_link}"),
                               ("repeated-next", f"{next_link}, {next_link}")):
                reads = before + [response(first, full, link=link)]
                self.check_replay((endpoint, name), reads, refusal, len(reads))
            reads = before + [response(first, full, link=next_link), response(second, {}, status=404)]
            self.check_replay((endpoint, "missing-advertised-page"), reads,
                              ["cannot-verify", 3, ["http-status"]], len(reads))
            reads = before + [response(first, full, link=terminal), response(second, [])] + after
            self.check_replay((endpoint, "terminal-then-sentinel"), reads, ["match", 0, []], len(reads) * 2)

    def test_paged_snapshots(self):
        snapshot = deepcopy(BASE)
        rule = snapshot["ruleset"]
        match = ["match", 0, []]
        changed = ["cannot-verify", 3, ["snapshot-changed"]]

        def pages(endpoint, prefix, rows):
            first = paged(endpoint, 1, prefix)
            second = paged(endpoint, 2, prefix)
            return [response(first, rows[:100], link=f'<https://api.github.com{second}>; rel="next", '
                                                     f'<https://api.github.com{second}>; rel="last"'),
                    response(second, rows[100:], link=f'<https://api.github.com{first}>; rel="prev", '
                                                      f'<https://api.github.com{first}>; rel="first"')]

        def swapped(rows):
            return rows[:99] + [rows[100], rows[99]]

        unrelated = [{"type": kind} for kind in ("creation", "deletion", "non_fast_forward",
                                                "required_linear_history", "required_signatures", "update")]
        rulesets = [dict(rule, id=i, rules=unrelated if i < 17 else unrelated[:-1]) for i in range(1, 18)]
        applied_rows = [row for item in rulesets for row in applied(item)]

        def applied_scan(rows, details):
            return setup(snapshot) + pages(RULES, "", rows) + tail(details, branch_pages=[[]])[1:]

        first = applied_scan(applied_rows, rulesets)
        reads = first + applied_scan(swapped(applied_rows), rulesets)
        self.check_replay("applied-rules-reordered-across-pages", reads, match, len(reads))
        revised = dict(rulesets[-1], rules=unrelated[:4] + unrelated[-1:])
        rows = applied_rows[:-5] + applied(revised)
        reads = first + applied_scan(swapped(rows), rulesets[:-1] + [revised])
        self.check_replay("applied-rule-changed-across-pages", reads, changed, len(reads))

        own = dict(rule, source_type="Repository", source="example/project")
        index_rows = [summary(dict(rule if i <= 60 else own, id=i, enforcement="disabled"))
                      for i in range(1, 102)]

        def index_scan(rows):
            return setup(snapshot) + tail([])[:1] + pages(INDEX, "includes_parents=true&", rows)

        first = index_scan(index_rows)
        reads = first + index_scan(swapped(index_rows))
        self.check_replay("inherited-index-reordered-across-pages", reads, match, len(reads))
        for name, changes in (
            ("content", {"enforcement": "evaluate"}),
            ("provenance", {"source_type": rule["source_type"], "source": rule["source"]}),
            ("visibility", {"bypass_actors": []}),
        ):
            rows = index_rows[:-1] + [dict(index_rows[-1], **changes)]
            reads = first + index_scan(swapped(rows))
            self.check_replay(f"inherited-index-changed-{name}-across-pages", reads, changed, len(reads))

    def test_transport_fixtures(self):
        from review_onboarding import EXITS
        from review_onboarding_github import readback

        collected = dict(traces())
        self.assertEqual(set(collected), set(API_OUTCOMES))
        plan = dict(repo="example/project", branch="release/main", policy_sha="a" * 40,
                    required_checks={"CI / test": 12345})
        for name, responses in collected.items():
            with self.subTest(fixture=name):
                transport = FixtureTransport(self, responses)
                state, findings, observed = readback(plan, transport)
                self.assertEqual(len(transport.calls), len(responses))
                self.assertEqual([state, EXITS[state], sorted(row["code"] for row in findings)],
                                 API_OUTCOMES[name], findings)
                if state == "cannot-verify":
                    self.assertIsNone(observed)
                    self.assertTrue(all(row["source"].startswith(("/repos/", "/orgs/")) for row in findings))
                    continue
                self.assertEqual((observed["repo"], observed["branch"], observed["policy_sha"]),
                                 (plan["repo"], plan["branch"], plan["policy_sha"]))
                self.assertIn("observed_at", observed)
                if name == "classic-and-inherited":
                    self.assertEqual(observed["checks"], [
                        dict(context="CI / test", app_id=12345, sources=["classic", "ruleset:Organization:example:314"])])
                    self.assertEqual(observed["bypass_actors"], [])
                    self.assertTrue(observed["require_pull_request"])
                if name in ("classic-only", "inactive-and-nonapplicable", "ruleset-only"):
                    source = "ruleset:Organization:example:314" if name == "ruleset-only" else "classic"
                    self.assertEqual(observed["pull_request_sources"], [source])
                if name == "workflow-evidence":
                    self.assertEqual(len(observed["checks"]), 1)
                    self.assertEqual(observed["workflow_rules"][0]["workflows"][0]["repository_id"], 101)
                if name == "extra-on-page-two":
                    self.assertIn(dict(context="Extra", app_id=7, sources=["ruleset:Organization:example:315"]),
                                  observed["checks"])
                if name == "inherited-actors":
                    self.assertEqual({row["bypass_mode"] for row in observed["bypass_actors"]},
                                     {"always", "pull_request", "exempt"})
                if name == "no-pr-route":
                    self.assertFalse(observed["require_pull_request"])


class OwnerReadback(unittest.TestCase):
    def setUp(self):
        sys.path.insert(0, str(ROOT / "scripts"))
        self.addCleanup(sys.path.pop, 0)
        from review_onboarding_github import project_protection
        from review_onboarding_owner import arguments, artifact, artifact_digest, encoding, run
        from review_checks import ACTIONS_APP

        for module in ("review_onboarding_owner", "review_onboarding_github"):
            self.enterContext(patch(f"{module}.observed_at", return_value=OBSERVED_AT))
        self.arguments, self.artifact, self.sha, self.encoding, self.run_owner = (
            arguments, artifact, artifact_digest, encoding, run)
        self.directory = Path(self.enterContext(tempfile.TemporaryDirectory()))
        self.host = deepcopy(BASE)
        self.declaration = json.loads((FIXTURES / "declaration-v2.json").read_bytes())
        self.github = self.declaration["github"]
        self.github.update(target="refs/heads/release/main", expected_bypass_actors=[])
        self.repo_id = self.github["repository_id"]
        self.old = self.github["recorded_review"]["sha"]
        self.new = "72" * 20
        self.pr_created = "2026-12-13T10:00:29Z"
        self.earlier_run = "2026-12-12T10:00:29Z"
        self.run_started = "2026-12-13T10:00:30+00:00"
        self.host["repository"].update(id=self.repo_id, allow_auto_merge=False)
        producer = self.declaration["producers"]["CI / test"]
        producer["job"] = "CI / test"
        aggregate = dict(producer, job="Aggregate", workflow=".github/workflows/aggregate.yml",
                         paths=[".github/actions/aggregate/action.yml"])
        self.declaration["producers"]["Aggregate"] = aggregate
        # Observed trees for the protected pins and linear pilot histories.
        producer["sha"], aggregate["sha"], self.path_pin, self.tip, self.outside_head, self.head, \
            self.changed_dependency, self.changed_workflow = (f"{index:02x}" * 20 for index in range(0xa1, 0xa9))
        self.path_workflow = ".github/workflows/path-verification.yml"
        sources = {path: ("100644", hashlib.sha1(path.encode()).hexdigest())
                   for row in (producer, aggregate) for path in (row["workflow"], *row.get("paths", []))}
        sources[self.path_workflow] = ("100644", "21" * 20)
        workflow, dependency = aggregate["workflow"], aggregate["paths"][0]
        changed = sources | {dependency: ("100644", "22" * 20)}
        self.trees = {
            producer["sha"]: {producer["workflow"]: sources[producer["workflow"]]},
            aggregate["sha"]: {workflow: sources[workflow], dependency: sources[dependency]},
            self.path_pin: {self.path_workflow: sources[self.path_workflow]},
            self.tip: sources, self.outside_head: sources, self.head: sources,
            self.changed_dependency: changed,
            self.changed_workflow: changed | {workflow: ("100644", "23" * 20)},
        }
        self.deltas = {
            self.outside_head: {"outside.md"}, self.head: {"outside.md", "pilot.md"},
            self.changed_dependency: {"outside.md", "pilot.md", dependency},
            self.changed_workflow: {"outside.md", "pilot.md", dependency, workflow},
        }
        self.host["branch"]["commit"]["sha"] = self.tip
        self.check_ids = {"CI / test": 151022415101, "Aggregate": 151023911758}
        checks = dict.fromkeys(self.check_ids, ACTIONS_APP)
        self.declaration["required_checks"] = dict.fromkeys(self.check_ids, f"app:{ACTIONS_APP}")
        self.policy = dict(repo="example/project", branch="release/main", policy_sha=self.tip,
                           required_checks=checks, conditional_checks={"checks": dict(checks), "paths": {}})
        self.policy.update(project_protection(self.declaration, self.policy["repo"], self.policy["branch"], checks))
        self.branch, self.review = v2_rules(self.declaration, self.repo_id)
        self.branch["rules"][0]["parameters"]["required_status_checks"] = [
            dict(context=name, integration_id=app) for name, app in checks.items()
        ]
        for rule, name in ((self.branch, "Direct branch"), (self.review, "Protected workflow")):
            rule.update(name=name, updated_at="2026-01-01T00:00:00Z")
            rule["conditions"]["ref_name"]["exclude"] = []
        self.review["conditions"]["repository_id"]["repository_ids"] = [self.repo_id]
        self.hold_data = artifact("hold", id="paused-42", repository=self.policy["repo"], branch=self.policy["branch"],
                                  writers_held=True, open_cohort=False)
        self.hold = self.save("hold", self.hold_data)

    def save(self, filename, data):
        path = self.directory / filename
        path.write_bytes(self.encoding(data))
        return str(path)

    def transport(self, branch, review, *, extra=(), open_prs=(), pilot=None, change=None):
        rules = [row for row in (branch, review, *extra) if row is not None]
        routes = setup(self.host, classic=False) + v2_tail([row for row in rules if row["enforcement"] == "active"])
        routes += [response(f"{INDEX}/{row['id']}" if row["source_type"] == "Repository" else
                            f"/orgs/example/rulesets/{row['id']}", row)
                   for row in rules if row["enforcement"] != "active"]
        routes.append(response(paged(INDEX, 1, "includes_parents=false&"),
                               [summary(row) for row in rules if row["source_type"] == "Repository"]))
        routes.append(response(paged(REPO + "/pulls", 1, "state=open&base=release%2Fmain&"),
                               [dict(number=n, state="open", base=dict(ref=self.policy["branch"])) for n in open_prs]))

        def git_tree(pin, blobs):
            root = f"{REPO}/git"
            tree, github, workflow = [hashlib.sha1(f"{pin}:{i}".encode()).hexdigest() for i in range(3)]
            routes.extend([
                response(f"{root}/commits/{pin}", dict(sha=pin, tree=dict(sha=tree))),
                response(f"{root}/trees/{tree}", dict(sha=tree, truncated=False,
                         tree=[dict(path=".github", sha=github, type="tree", mode="040000")])),
                response(f"{root}/trees/{github}", dict(sha=github, truncated=False,
                         tree=[dict(path="workflows", sha=workflow, type="tree", mode="040000")])),
                response(f"{root}/trees/{workflow}", dict(sha=workflow, truncated=False, tree=[
                    dict(path=path.rsplit("/", 1)[-1], sha=blob, type="blob", mode="100644")
                    for path, blob in blobs.items()])),
            ])

        review_path = self.github["recorded_review"]["path"]
        git_tree(self.old, {review_path: "61" * 20})
        git_tree(self.new, {review_path: "62" * 20})
        verified = {}
        for row in self.policy["producers"].values():
            verified[row["workflow"]] = self.trees[row["sha"]][row["workflow"]][1]
            git_tree(row["sha"], {row["workflow"]: verified[row["workflow"]]})
        git_tree(self.tip, verified)
        if pilot is not None:
            attempt = pilot["review"]
            routes.append(response(f"{REPO}/pulls/{pilot['pr']}", dict(
                number=pilot["pr"], state="open", draft=False, auto_merge=None, mergeable=True,
                created_at=self.pr_created,
                mergeable_state="clean" if pilot["outcome"] == "pass" else "blocked",
                base=dict(sha=self.tip, ref=self.policy["branch"], repo=dict(id=self.repo_id)),
                head=dict(sha=pilot["head"], ref="pilot", repo=dict(full_name=self.policy["repo"], id=self.repo_id)))))
            routes.append(response(f"{REPO}/actions/runs/{attempt['run']}", dict(
                id=attempt["run"], run_attempt=attempt["attempt"], event="pull_request", path=review_path,
                head_sha=pilot["head"], status="completed", conclusion="success" if pilot["outcome"] == "pass" else "failure",
                pull_requests=[dict(number=pilot["pr"])],
                created_at=self.pr_created, run_started_at=self.run_started)))
        replies = {path: reply for _, path, reply in routes}
        if change:
            change(replies)

        def get(method, path):
            self.assertEqual(method, "GET")
            self.assertIn(path, replies)
            return replies[path]

        return get

    def producer_collector(self, pilot, change=None, *, shallow=False):
        from review_checks import ACTIONS_APP, RUNS, SUITES, WORKFLOW
        from review_producers import Collector

        def connection(nodes):
            return dict(nodes=nodes, totalCount=len(nodes), pageInfo=dict(hasNextPage=False, endCursor=None))

        collector = Collector(str(self.directory / "unused-git"), self.policy["repo"], pinned_api=True)
        repo = self.policy["repo"]
        head = pilot["head"]
        repository = dict(id=self.repo_id, full_name=repo)
        suites, responses = [], {}
        for index, (name, producer) in enumerate(self.policy["producers"].items(), 1):
            suite, run_id, job_id, workflow_id = f"CS_{index}", 920 + index, 930 + index, 940 + index
            check_id = self.check_ids[name]
            suites.append(dict(id=suite, app=dict(databaseId=ACTIONS_APP)))
            check = dict(id=f"CR_{index}", databaseId=check_id, name=name, status="COMPLETED", conclusion="SUCCESS")
            responses[RUNS, suite] = dict(data=dict(node=dict(
                id=suite, app=dict(databaseId=ACTIONS_APP), commit=dict(oid=head),
                repository=dict(nameWithOwner=repo), checkRuns=connection([check]))))
            responses[WORKFLOW, suite] = dict(data=dict(node=dict(
                id=suite, workflowRun=dict(resourcePath=f"/{repo}/actions/runs/{run_id}"))))
            attempt = dict(id=run_id, run_attempt=2, event="pull_request", head_sha=head, head_branch="pilot",
                           created_at=self.pr_created, run_started_at=self.run_started,
                           repository=repository, head_repository=repository, check_suite_node_id=suite,
                           path=producer["workflow"], workflow_id=workflow_id, status="completed",
                           pull_requests=[dict(number=pilot["pr"], head=dict(ref="pilot", repo=repository),
                                               base=dict(ref=self.policy["branch"], repo=repository))])
            endpoint = f"{REPO}/actions/runs/{run_id}"
            responses[endpoint] = deepcopy(attempt)
            responses[endpoint + "/attempts/2"] = attempt
            responses[endpoint + "/jobs?filter=all&per_page=100"] = [dict(total_count=1, jobs=[dict(
                id=job_id, run_id=run_id, run_attempt=2, head_sha=head, name=producer["job"],
                status="completed", conclusion="success",
                check_run_url=f"https://api.github.com{REPO}/check-runs/{check_id}")])]
        responses[SUITES, head] = dict(data=dict(repository=dict(
            nameWithOwner=repo, object=dict(oid=head, checkSuites=connection(suites)))))
        if change:
            change(responses)

        def history(candidate, target):
            self.assertEqual((candidate, target), (head, self.tip))
            return self.tip, {self.tip: self.tip}

        def changed(start, end):
            self.assertEqual((start, end), (self.tip, head))
            return self.deltas[end]

        def read(command, env=None):
            if command[0] == "git":
                self.assertEqual(command[:3], ("git", "-C", collector.objects))
                args = command[3:]
                if args == ("rev-parse", "--is-shallow-repository"):
                    return b"true\n" if shallow else b"false\n"
                self.assertEqual(args[:2], ("cat-file", "-t"))
                self.assertIn(args[2], (head, self.tip))
                return b"commit\n"
            self.assertEqual(command[:4], ("gh", "api", "--hostname", "github.com"))
            if command[4] == "https://api.github.com/graphql":
                self.assertEqual(command[5:8], ("--method", "POST", "--input"))
                request = json.loads(Path(command[8]).read_bytes())
                variables = request["variables"]
                key = (request["query"], variables.get("suite", variables.get("head")))
            else:
                self.assertTrue(command[-1].startswith("https://api.github.com/"))
                key = command[-1].removeprefix("https://api.github.com")
                self.assertEqual(command[4:-1], ("--paginate", "--slurp") if "/jobs?" in key else ())
            self.assertIn(key, responses)
            return json.dumps(responses[key]).encode("ascii")

        collector.read_command = read
        collector.history = history
        collector.changed = changed
        collector.tree = lambda commit, paths: {path: self.trees[commit].get(path) for path in paths}
        return collector

    def invoke(self, command, *args, transport=None, producer_collector=None):
        options = self.arguments([command, "--repo", self.policy["repo"], "--policy-ref", self.policy["branch"],
                                  "--hold", self.hold, *args])
        return self.run_owner(options, self.policy, transport, producer_collector=producer_collector)

    def plan(self, transport, *args):
        from review_onboarding_github import readback

        state, _, observed = readback(self.policy, transport)
        self.assertIn(state, ("match", "mismatch"))
        approved = self.invoke("plan", "--prestate", observed["snapshot_sha256"], *args, transport=transport)
        self.assertEqual(approved["prestate"], observed["snapshot_sha256"])
        return ("--plan", self.save("plan", approved), "--approved", self.sha(approved))

    def test_create_and_lost_response_tabletop(self):
        from review_onboarding_github import Unverifiable

        self.policy["github"]["rulesets"] = dict(self.policy["github"]["rulesets"], branch=None)
        prior = self.transport(None, self.review)
        approved = self.plan(prior, "--create", self.branch["name"])
        self.assertEqual(self.invoke("check", *approved, "--phase", "before", transport=prior)["hold"], "keep")
        with self.assertRaisesRegex(Unverifiable, "Do not retry"):
            self.invoke("check", *approved, "--phase", "after", transport=prior)
        created = dict(deepcopy(self.branch), id=500)
        created["rules"][0]["parameters"]["do_not_enforce_on_create"] = False
        created["rules"][1]["parameters"]["allowed_merge_methods"] = ["merge", "squash", "rebase"]
        ambiguous = self.transport(created, self.review, extra=[dict(created, id=501, enforcement="disabled")])
        with self.assertRaisesRegex(Unverifiable, "Ambiguous create"):
            self.invoke("check", *approved, "--phase", "after", transport=ambiguous)
        after = self.transport(created, self.review)
        accepted = self.invoke("check", *approved, "--phase", "after", transport=after)
        self.assertEqual(accepted["rule_id"], 500)
        restore = (*approved, "--applied", self.save("applied", accepted), "--post-approved", self.sha(accepted))
        self.assertEqual(self.invoke("check", *restore, "--phase", "restore", transport=after)["state"], "restore")
        drift = self.transport(dict(created, updated_at="2026-01-02T00:00:00Z"), self.review)
        with self.assertRaisesRegex(Unverifiable, "generation is stale"):
            self.invoke("check", *restore, "--phase", "restore", transport=drift)
        different = self.transport(created, dict(self.review, updated_at="2026-01-02T00:00:00Z"))
        with self.assertRaisesRegex(Unverifiable, "accompanied by drift"):
            self.invoke("check", *approved, "--phase", "after", transport=different)
        self.assertEqual(self.invoke("check", *restore, "--phase", "restored", transport=prior)["hold"], "keep")

    def test_staged_activation_requires_hold_and_closed_cohort(self):
        from review_onboarding_github import Unverifiable, readback

        staged = dict(self.branch, enforcement="disabled")
        prior = self.transport(staged, self.review)
        _, _, observed = readback(self.policy, prior)
        args = ("--activate", "branch", "--prestate", observed["snapshot_sha256"])
        self.save("hold", dict(self.hold_data, writers_held=False))
        with self.assertRaisesRegex(Unverifiable, "owner hold"):
            self.invoke("plan", *args, transport=lambda *_: self.fail("read without hold"))
        self.save("hold", self.hold_data)
        with self.assertRaisesRegex(Unverifiable, "open cohort"):
            self.invoke("plan", *args, transport=self.transport(staged, self.review, open_prs=[8]))
        self.host["repository"]["allow_auto_merge"] = True
        with self.assertRaisesRegex(Unverifiable, "auto-merge"):
            self.invoke("plan", *args, transport=self.transport(staged, self.review))
        self.host["repository"]["allow_auto_merge"] = False
        approved = self.plan(prior, "--activate", "branch")
        active = dict(self.branch, updated_at="2026-01-02T00:00:00Z")
        accepted = self.invoke("check", *approved, "--phase", "after", transport=self.transport(active, self.review))
        self.assertEqual(accepted["rule_id"], active["id"])

    def test_repin_requires_effective_workflow_rule(self):
        from review_onboarding_github import GitHub, Unverifiable, readback

        active = self.plan(self.transport(self.branch, self.review), "--repin", self.new)
        document = json.loads(Path(active[1]).read_bytes())
        operation = document["operation"]
        branch_only = response(paged(RULES, 1), applied(self.branch))

        def omit_review(replies):
            replies[branch_only[1]] = branch_only[2]

        for mode in ("disabled", "evaluate", "active"):
            with self.subTest(mode=mode):
                transport = self.transport(self.branch, dict(self.review, enforcement=mode), change=omit_review)
                state, findings, observed = readback(self.policy, transport)
                self.assertEqual(state, "mismatch")
                self.assertEqual([row["code"] for row in findings], ["missing-ruleset"])
                with self.assertRaisesRegex(Unverifiable, "missing-ruleset"):
                    self.invoke("plan", "--repin", self.new, "--prestate", observed["snapshot_sha256"],
                                transport=transport)

                # Reconstruct a plan issued before this fix, with a matching approved prestate.
                prior = GitHub(self.policy, transport).owner_snapshot(operation)["owner"]
                legacy = dict(document, prior=prior, prestate=prior["preview_sha256"],
                              intended=dict(document["intended"], enforcement=mode))
                with self.assertRaisesRegex(Unverifiable, "missing-ruleset"):
                    self.invoke("check", "--plan", self.save("plan", legacy), "--approved", self.sha(legacy),
                                "--phase", "before", transport=transport)

        unknown = self.transport(self.branch, dict(self.review, enforcement=None))
        _, _, observed = readback(self.policy, unknown)
        with self.assertRaisesRegex(Unverifiable, "Ruleset evidence is incomplete"):
            self.invoke("plan", "--repin", self.new, "--prestate", observed["snapshot_sha256"], transport=unknown)
        self.save("plan", document)
        with self.assertRaisesRegex(Unverifiable, "Ruleset evidence is incomplete"):
            self.invoke("check", *active, "--phase", "before", transport=unknown)

    def test_repin_and_consumed_pilot_attempts(self):
        from review_onboarding import Invalid
        from review_onboarding_github import Unverifiable
        from review_onboarding_owner import read_artifact
        from review_checks import RUNS, SUITES

        prior = self.transport(self.branch, self.review)
        approved = self.plan(prior, "--repin", self.new)
        self.assertEqual(self.invoke("check", *approved, "--phase", "before", transport=prior)["hold"], "keep")
        new_review = deepcopy(self.review)
        new_review["rules"][0]["parameters"]["workflows"][0]["sha"] = self.new
        new_review["updated_at"] = "2026-01-02T00:00:00Z"
        accepted = self.invoke("check", *approved, "--phase", "after", transport=self.transport(self.branch, new_review))
        checkpoint = ("--applied", self.save("applied", accepted), "--post-approved", self.sha(accepted))

        def collect(pilot, change=None, producer_change=None, *, shallow=False):
            return self.invoke("receipt", *approved, *checkpoint, "--pilot", self.save("pilot", pilot),
                               transport=self.transport(self.branch, new_review, open_prs=[pilot["pr"]],
                                                         pilot=pilot, change=change),
                               producer_collector=self.producer_collector(pilot, producer_change, shallow=shallow))

        review = dict(self.github["recorded_review"], sha=self.new, run=850, attempt=2)
        review["repository"] = self.policy["repo"]
        del review["source_repository"]
        passed = self.artifact("pilot", pr=25, head=self.head, outcome="pass", review=review,
                                checks=self.check_ids)
        blocked = self.artifact("pilot", pr=26, head=self.head, outcome="blocked",
                                 review=dict(review, run=851, attempt=1), checks=self.check_ids)
        for pilot in (passed, blocked):
            receipt = collect(pilot)
            self.assertEqual(receipt["consumed"], {key: pilot["review"][key] for key in ("run", "attempt")})
            self.assertEqual(receipt["subject"]["outcome"], pilot["outcome"])
            self.assertEqual(receipt["source"]["review"]["sha"], self.new)
            self.assertEqual(receipt["subject"]["policy_sha"], self.tip)
            self.assertEqual(receipt["host"]["pilot"]["conclusion"], "success" if pilot is passed else "failure")
            self.assertEqual(receipt["host"]["pilot"]["pr_created_at"], self.pr_created)
            self.assertEqual(receipt["host"]["pilot"]["run_created_at"], self.pr_created)
            proofs = receipt["source"]["producers"]
            self.assertEqual({name: row["check"] for name, row in proofs.items()}, self.check_ids)
            aggregate = proofs["Aggregate"]
            expected = self.policy["producers"]["Aggregate"]
            self.assertEqual((aggregate["sha"], aggregate["workflow"], aggregate["job_name"],
                              aggregate["job"], aggregate["run"], aggregate["attempt"]),
                             (expected["sha"], expected["workflow"], expected["job"], 932, 922, 2))
            self.assertEqual(aggregate["sources"], {
                 path: self.trees[self.tip][path]
                for path in (expected["workflow"], *expected["paths"])
            })
            path = Path(self.save("receipt", receipt))
            self.assertEqual(self.encoding(read_artifact(path, "receipt", self.sha(receipt))), path.read_bytes())
            for old_or_incomplete in (dict(receipt, version=1),
                                      dict(receipt, source=dict(receipt["source"], producers={}))):
                self.save("receipt", old_or_incomplete)
                with self.assertRaises(Invalid):
                    read_artifact(path, "receipt", self.sha(old_or_incomplete))
            self.save("receipt", receipt)
            path.write_bytes(path.read_bytes().replace(b"\n", b"\r\n"))
            with self.assertRaises(Invalid):
                read_artifact(path, "receipt", self.sha(receipt))

        def reply(path, **facts):
            def change(replies):
                doc = json.loads(replies[path][1].split(b"\r\n\r\n")[1])
                replies[path] = response(path, dict(doc, **facts))[2]
            return change

        with self.assertRaisesRegex(Unverifiable, "latest review attempt"):
            collect(passed, reply(f"{REPO}/actions/runs/850", run_attempt=3))
        with self.assertRaisesRegex(Unverifiable, "created before this PR opened"):
            collect(passed, reply(f"{REPO}/actions/runs/850", created_at=self.earlier_run))
        with self.assertRaisesRegex(Unverifiable, "invalid PR or workflow run created_at"):
            collect(passed, reply(f"{REPO}/actions/runs/850", created_at="2026-01-01"))
        with self.assertRaisesRegex(Unverifiable, "invalid PR or workflow run created_at"):
            collect(passed, reply(f"{REPO}/pulls/25", created_at=None))
        with self.assertRaisesRegex(Unverifiable, "reported pilot outcome"):
            collect(blocked, reply(f"{REPO}/pulls/26", mergeable_state="clean"))
        with self.assertRaisesRegex(Unverifiable, "consumed attempt and outcome"):
            collect(blocked, reply(f"{REPO}/actions/runs/851", conclusion="success"))
        with self.assertRaisesRegex(Invalid, "distinct check-run ID"):
            collect(dict(passed, checks=dict(self.check_ids, Aggregate=self.check_ids["CI / test"])))
        with self.assertRaisesRegex(Unverifiable, "checks applicable to the pilot"):
            collect(dict(passed, checks=dict(self.check_ids, Aggregate=self.check_ids["Aggregate"] - 1)))

        def wrong_publisher(host):
            host[SUITES, self.head]["data"]["repository"]["object"]["checkSuites"]["nodes"][1]["app"] = (
                dict(databaseId=42))
            host[RUNS, "CS_2"]["data"]["node"]["app"] = dict(databaseId=42)

        with self.assertRaisesRegex(Unverifiable, "Missing required Actions check: Aggregate"):
            collect(passed, producer_change=wrong_publisher)
        endpoint = f"{REPO}/actions/runs/922"

        def reattributed_aggregate(host):
            for path in (endpoint, endpoint + "/attempts/2"):
                host[path]["created_at"] = self.earlier_run

        with self.assertRaisesRegex(Unverifiable, "created before this PR opened"):
            collect(passed, producer_change=reattributed_aggregate)
        with self.assertRaisesRegex(Unverifiable, "workflow source or attempt"):
            collect(passed, producer_change=lambda host: host[endpoint + "/attempts/2"].update(
                path=self.policy["producers"]["CI / test"]["workflow"]))
        with self.assertRaisesRegex(Unverifiable, "did not report a PR association"):
            collect(passed, producer_change=lambda host: host[endpoint + "/attempts/2"].update(pull_requests=[]))
        jobs = endpoint + "/jobs?filter=all&per_page=100"
        with self.assertRaisesRegex(Unverifiable, "current check run"):
            collect(passed, producer_change=lambda host: host[jobs][0]["jobs"][0].update(run_attempt=1))
        with self.assertRaisesRegex(Unverifiable, "unsuccessful required job"):
            collect(blocked, producer_change=lambda host: host[jobs][0]["jobs"][0].update(conclusion="failure"))
        with self.assertRaisesRegex(Unverifiable, "differs from its aggregate pin"):
            collect(dict(passed, head=self.changed_workflow))
        with self.assertRaisesRegex(Unverifiable, "differ from the approved policy commit"):
            collect(dict(blocked, head=self.changed_dependency))

        # A shallow local snapshot cannot establish possible target bases.
        with self.assertRaisesRegex(Unverifiable, "non-shallow local Git repository"):
            collect(passed, shallow=True)

        bad_pin = f"{REPO}/git/commits/{self.new}"
        with self.assertRaisesRegex(Unverifiable, "Cannot bind"):
            self.invoke("check", *approved, "--phase", "before",
                        transport=self.transport(self.branch, self.review, change=reply(bad_pin, sha="f" * 40)))
        aggregate_pin = self.policy["producers"]["Aggregate"]["sha"]
        missing_commit = f"{REPO}/git/commits/{aggregate_pin}"
        for phase, rule in (("before", self.review), ("after", new_review)):
            with self.assertRaisesRegex(Unverifiable, "Cannot bind"):
                self.invoke("check", *approved, "--phase", phase,
                            transport=self.transport(self.branch, rule, change=reply(missing_commit, sha=self.old)))

    def test_unprovable_producers_refuse_new_writes_but_preserve_recovery(self):
        from review_checks import ACTIONS_APP
        from review_onboarding import Invalid, digest
        from review_onboarding_github import GitHub
        from review_onboarding_owner import active_rule

        valid_policy, valid_branch = deepcopy(self.policy), deepcopy(self.branch)
        for case, message in (("external", "GitHub Actions.*Aggregate"),
                              ("undeclared", "Missing producer declaration.*Path verification")):
            with self.subTest(case=case):
                self.policy, self.branch = deepcopy(valid_policy), deepcopy(valid_branch)
                if case == "external":
                    self.policy["required_checks"]["Aggregate"] = 13337
                    self.policy["conditional_checks"]["checks"]["Aggregate"] = 13337
                    self.branch["rules"][0]["parameters"]["required_status_checks"][1]["integration_id"] = 13337
                else:
                    conditional = self.policy["conditional_checks"]
                    conditional["checks"]["Path verification"] = ACTIONS_APP
                    conditional["paths"]["elsewhere/**"] = ["Path verification"]
                staged = dict(self.branch, enforcement="disabled")
                prior = self.transport(staged, self.review)
                operation = dict(change="activate", role="branch")
                snapshot = GitHub(self.policy, prior).owner_snapshot(operation)
                state = snapshot["owner"]
                # The previous owner flow could issue this exact plan.
                legacy = self.artifact("plan", policy=digest(self.policy), hold=self.hold_data["id"],
                                       operation=operation, prestate=state["preview_sha256"], prior=state,
                                       intended=active_rule(self.policy, operation, snapshot), instructions={})
                approved = ("--plan", self.save("plan", legacy), "--approved", self.sha(legacy))
                with self.assertRaisesRegex(Invalid, message):
                    self.invoke("plan", "--activate", "branch", "--prestate", legacy["prestate"], transport=prior)
                with self.assertRaisesRegex(Invalid, message):
                    self.invoke("check", *approved, "--phase", "before", transport=prior)

                active = dict(self.branch, updated_at="2026-01-02T00:00:00Z")
                after = self.transport(active, self.review)
                applied = self.invoke("check", *approved, "--phase", "after", transport=after)
                saved = (*approved, "--applied", self.save("applied", applied), "--post-approved", self.sha(applied))
                self.assertEqual(self.invoke("check", *saved, "--phase", "restore", transport=after)["state"], "restore")
                self.assertEqual(self.invoke("check", *saved, "--phase", "restored", transport=prior)["state"], "restored")
                with self.assertRaisesRegex(Invalid, message):
                    self.invoke("receipt", *saved, "--pilot", str(self.directory / "no-pilot"),
                                transport=lambda *_: self.fail("read for unprovable pilot"))

    def test_path_only_actions_bind_the_applicable_pilot_checks(self):
        from review_checks import ACTIONS_APP
        from review_onboarding import Invalid
        from review_onboarding_github import Unverifiable, readback

        name = "Path verification"
        conditional = self.policy["conditional_checks"]
        conditional["checks"][name] = ACTIONS_APP
        conditional["paths"]["pilot.md"] = [name]
        producer = dict(workflow=self.path_workflow, job=name, sha=self.path_pin,
                        source="reviewed-delta", subjects=["head"])
        self.policy["producers"][name] = producer
        staged = dict(self.branch, enforcement="disabled")
        prior = self.transport(staged, self.review)
        _, _, observed = readback(self.policy, prior)
        for invalid in (dict(producer, subjects=["group"]), {key: value for key, value in producer.items() if key != "sha"}):
            self.policy["producers"][name] = invalid
            with self.assertRaisesRegex(Invalid, "Path verification.*head producer pin"):
                self.invoke("plan", "--activate", "branch", "--prestate", observed["snapshot_sha256"],
                            transport=lambda *_: self.fail("read for invalid producer declaration"))
        self.policy["producers"][name] = producer

        planned = self.invoke("plan", "--activate", "branch", "--prestate", observed["snapshot_sha256"], transport=prior)
        approved = ("--plan", self.save("plan", planned), "--approved", self.sha(planned))
        self.assertEqual(self.invoke("check", *approved, "--phase", "before", transport=prior)["state"], "before")
        active = dict(self.branch, updated_at="2026-01-02T00:00:00Z")
        after = self.transport(active, self.review)
        state, findings, _ = readback(self.policy, after)
        self.assertEqual((state, [row["code"] for row in findings]),
                         ("cannot-verify", ["producer-binding-unobservable"]))
        applied = self.invoke("check", *approved, "--phase", "after", transport=after)
        checkpoint = ("--applied", self.save("applied", applied), "--post-approved", self.sha(applied))
        review = dict(self.policy["github"]["recorded_review"], run=850, attempt=2)
        review["repository"] = review.pop("source_repository")
        unconditional = dict(self.check_ids)
        self.check_ids[name] = 151023911759
        passed = self.artifact("pilot", pr=25, head=self.head, outcome="pass", review=review, checks=self.check_ids)
        outside = dict(passed, head=self.outside_head, checks=unconditional)

        def collect(pilot, producer_change=None):
            return self.invoke("receipt", *approved, *checkpoint, "--pilot", self.save("pilot", pilot),
                               transport=self.transport(active, self.review, open_prs=[pilot["pr"]], pilot=pilot),
                               producer_collector=self.producer_collector(pilot, producer_change))

        self.assertEqual(collect(passed)["source"]["producers"][name]["check"], self.check_ids[name])
        self.assertEqual(collect(outside)["source"]["producers"].keys(), unconditional.keys())
        for pilot in (dict(passed, checks=unconditional), dict(outside, checks=self.check_ids)):
            with self.assertRaisesRegex(Unverifiable, "checks applicable to the pilot"):
                collect(pilot)
        jobs = f"{REPO}/actions/runs/923/jobs?filter=all&per_page=100"
        with self.assertRaisesRegex(Unverifiable, "unsuccessful required job for Path verification"):
            collect(passed, lambda host: host[jobs][0]["jobs"][0].update(conclusion="failure"))


if __name__ == "__main__":
    ROOT, BASH = Path(sys.argv.pop(1)).resolve(), sys.argv.pop(1)
    unittest.main(verbosity=2)
