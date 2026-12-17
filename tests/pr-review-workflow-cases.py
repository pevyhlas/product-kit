"""Replay the rendered workflow against the launcher's existing offline host fixture."""

import json
import os
from pathlib import Path
import shlex
import shutil
import subprocess
import sys
import textwrap


# pr <head> <target> <policy> replays a pull request; queue <group> <group-ref> a merge group.
kit, fixture = map(Path, sys.argv[1:3])
mode = sys.argv[3]
if mode == "pr":
    head, target, policy = sys.argv[4:]
else:
    group_sha, group_ref = sys.argv[4:]
source = fixture / f"workflow-source-{mode}"
launcher = "scripts/check-pr-review.sh"
workflow = ".github/workflows/prdkit-review.yml"
env_log = fixture / "workflow-env"
arg_log = fixture / "workflow-args"
sentinel = fixture / "workflow-sentinel"


def git(*args):
    return subprocess.check_output(["git", "-C", source, *args], text=True).strip()


def commit(message):
    git("add", "-A")
    git("-c", "user.name=Fixture", "-c", "user.email=fixture@example.invalid",
        "-c", "commit.gpgsign=false", "commit", "-qm", message)
    return git("rev-parse", "HEAD")


def invoke(**overrides):
    assert not sentinel.exists()
    env_log.unlink(missing_ok=True)
    arg_log.unlink(missing_ok=True)
    result = subprocess.run(
        [sys.executable, "-ISB", recipe], cwd=candidate, env=host | overrides,
        capture_output=True, text=True, timeout=120,
    )
    assert not sentinel.exists(), "candidate or startup bytes ran"
    return result


def refuses(reason, *, started=False, **overrides):
    result = invoke(**overrides)
    assert result.returncode == 1 and f"HOLD: required review ({reason})" in result.stderr, result
    assert env_log.exists() == started, result
    return result


rendered = subprocess.check_output(
    [sys.executable, "-ISB", kit / "scripts/review_workflow.py", "--render"],
)
header, _, body = rendered.decode("utf-8").partition("        run: |\n")
assert "\non:\n  pull_request:\n  merge_group:\n    types: [checks_requested]\n" in header, header
if mode == "pr":
    check_map = json.loads(subprocess.check_output(
        ["git", "show", f"{policy}:.prdkit/memory/review-checks.json"],
    ))
    assert check_map["version"] == 2, check_map
    path_check_scopes = ["checks"]
    if "app:15368" in check_map["checks"].values():
        path_check_scopes.append("actions")
    for scope in path_check_scopes:
        assert f"\n      {scope}: read\n" in header, f"v2 path checks require {scope}: read"

# Refresh only after reviewing the workflow changes: python3 scripts/review_workflow.py --render
golden = kit / "tests/fixtures/prdkit-review-rendered.yml"
assert rendered == golden.read_bytes(), f"rendered workflow differs from {golden}"

source.mkdir()
git("init", "--quiet")
(source / workflow).parent.mkdir(parents=True)
(source / workflow).write_bytes(rendered)
(source / launcher).parent.mkdir()
(source / launcher).write_text(
    f"umask > {shlex.quote(str(arg_log))}\n"
    f'printf "%s\\n" "$@" >> {shlex.quote(str(arg_log))}\n'
    f"/usr/bin/env > {shlex.quote(str(env_log))}\n"
    + (fixture / "launcher").read_text(), encoding="utf-8",
)
helper = "scripts/merge_queue.py"
shutil.copyfile(kit / helper, source / helper)
delta = "scripts/review_merge_equivalence.py"
shutil.copyfile(kit / delta, source / delta)
producer = "scripts/review_producers.py"
shutil.copyfile(kit / producer, source / producer)
w_sha = commit("reviewed workflow and launcher")
l_blob = git("rev-parse", f"{w_sha}:{launcher}")

# The same launcher blob without its group helper.
(source / helper).unlink()
(source / delta).unlink()
nohelper_sha = commit("helper removed")
if mode == "pr":
    direct = subprocess.check_output(
        [sys.executable, "-ISB", kit / "scripts/review_workflow.py", "--render", "--merge-mode", "direct"])
    assert b"merge_group" not in direct and b"queue" not in direct and delta.encode() not in direct
    assert b"--render --merge-mode direct" in direct.splitlines()[0]
    (source / workflow).write_bytes(direct)
    direct_sha = commit("PR-only recipe")
(source / producer).unlink()
noproducer_sha = commit("producer helper removed")

# Advance the source branch to a symlink; only the selected SHA still has the regular blob.
(source / launcher).unlink()
(source / launcher).symlink_to("../" + workflow)
later_sha = commit("source moved")
later_blob = git("rev-parse", f"{later_sha}:{launcher}")

candidate = fixture / f"workflow-candidate-{mode}"
(candidate / launcher).parent.mkdir(parents=True)
startup = f"touch {shlex.quote(str(sentinel))}\n"
(candidate / launcher).write_text(startup, encoding="utf-8")
startup_file = candidate / "startup"
startup_file.write_text(startup, encoding="utf-8")

# Change only the source transport, so init, fetch, tree checks and blob extraction are real.
recipe = fixture / "rendered-recipe.py"
recipe.write_text(
    textwrap.dedent(body)
    .replace("protocol.https.allow=always", "protocol.file.allow=always", 1)
    .replace('f"https://github.com/{source}.git"', repr(source.as_uri()), 1),
    encoding="utf-8",
)
host = {
    "WORKFLOW_SOURCE": "owner/workflows",
    "GITHUB_WORKFLOW_REF": f"owner/workflows/{workflow}@{w_sha}",
    "GITHUB_WORKFLOW_SHA": w_sha,
    "LAUNCHER_BLOB": l_blob,
    "REVIEW_REPOSITORY": "owner/repo",
    "POLICY_BRANCH": "policy/review" if mode == "pr" else "main",
    "READ_TOKEN": "synthetic-read-token",
    "GITHUB_EVENT_NAME": "pull_request" if mode == "pr" else "merge_group",
    "GITHUB_REPOSITORY": "owner/repo",
    "GITHUB_REPOSITORY_ID": "42",
    "GITHUB_EVENT_PATH": str(fixture / "event"),
    "GITHUB_SHA": head if mode == "pr" else group_sha,
    "PATH": str(candidate),
    "HOME": str(candidate),
    "BASH_ENV": str(startup_file),
    "ENV": str(startup_file),
    "BASH_FUNC_git%%": f"() {{ {startup.strip()}; }}",
    "GIT_DIR": str(candidate),
    "HTTPS_PROXY": "http://127.0.0.1:1",
    "DYLD_LIBRARY_PATH": str(candidate),
    "GH_TOKEN": "wrong-token",
    "PYTHONPATH": str(candidate),
}
if mode == "queue":
    host["GITHUB_REF"] = group_ref
other = head if mode == "pr" else group_sha

if mode == "pr":
    request_log = Path(os.environ["GH_STUB_DIR"]) / "requests"
    request_offset = request_log.stat().st_size
    result = invoke()
    assert result.returncode == 0, result
    assert f"@{w_sha}; launcher blob: {l_blob}" in result.stdout, result
    native = json.loads(result.stdout.splitlines()[1])["native"]
    assert native["authority"] == "host", native
    assert native["diagnostics"]["head"] == head, native
    assert native["diagnostics"]["base_at"] == target, native
    assert native["diagnostics"]["policy_at"] == policy, native
    assert native["path_checks"] == [
        {"name": "Recipe guide", "app": 15368, "state": "success", "paths": ["docs/guide.md"]},
    ], native
    with request_log.open("rb") as stream:
        stream.seek(request_offset)
        requests = stream.read().decode("utf-8").splitlines()
    assert [entry.rsplit(" ", 1)[-1] for entry in requests if "/activity?ref=" in entry] == [
        "repos/fork/contribution/activity?ref=refs%2Fheads%2Ffeat%2Fcarrier&per_page=100",
    ], requests
    assert any(entry.endswith("repos/owner/repo/actions/runs/12345/jobs?filter=all&per_page=100")
               for entry in requests), requests
    policy_arg = "policy/review"
else:
    result = invoke()
    assert result.returncode == 0, result
    assert f"@{w_sha}; launcher blob: {l_blob}" in result.stdout, result
    group = json.loads(result.stdout.splitlines()[1])
    assert group["launcher"] == "complete" and group["error"] is None, group
    assert group["group"]["head"] == group_sha and group["group"]["head_ref"] == group_ref, group
    assert [m["native"]["result"] for m in group["group"]["members"]] == ["pass"], group
    policy_arg = "main"

mask, *args = arg_log.read_text().splitlines()
child = dict(line.split("=", 1) for line in env_log.read_text().splitlines())
private = Path(args[3]).parent
assert mask == "0077" and args == [
    "--repository", "owner/repo", "--event", str(private / "event.json"), "--policy-ref", policy_arg,
], (mask, args)
expected = {
    "PATH": "/usr/bin:/bin:/usr/sbin:/sbin:/usr/local/bin", "LANG": "C", "LC_ALL": "C",
    "GH_TOKEN": host["READ_TOKEN"], "GITHUB_EVENT_NAME": host["GITHUB_EVENT_NAME"],
    "GITHUB_REPOSITORY": "owner/repo", "GITHUB_REPOSITORY_ID": "42",
}
if mode == "queue":
    expected.update(GITHUB_SHA=group_sha, GITHUB_REF=group_ref)
for key in ("HOME", "GH_CONFIG_DIR", "XDG_CONFIG_HOME", "TMPDIR"):
    expected[key] = str(private / key.lower())
assert {key: value for key, value in child.items() if key not in {"PWD", "SHLVL", "_"}} == expected, child
assert child["PWD"] == str(private) and not private.exists(), child

if mode == "pr":
    original = recipe.read_text()
    direct_body = direct.decode().split("        run: |\n", 1)[1]
    recipe.write_text(textwrap.dedent(direct_body)
                      .replace("protocol.https.allow=always", "protocol.file.allow=always", 1)
                      .replace('f"https://github.com/{source}.git"', repr(source.as_uri()), 1))
    pins = dict(GITHUB_WORKFLOW_SHA=direct_sha, GITHUB_WORKFLOW_REF=f"owner/workflows/{workflow}@{direct_sha}")
    result = invoke(**pins)
    assert result.returncode == 0 and json.loads(result.stdout.splitlines()[1])["native"] == native, result
    refuses("event-binding", GITHUB_EVENT_NAME="merge_group", **pins)
    recipe.write_text(original)

refuses("workflow-source-pin", GITHUB_WORKFLOW_REF=f"owner/workflows/{workflow}@refs/heads/main")
refuses("workflow-source-pin", GITHUB_WORKFLOW_REF=f"fork/workflows/{workflow}@{w_sha}")
refuses("workflow-source-pin", GITHUB_WORKFLOW_SHA=other)
refuses("workflow-source-unavailable", GITHUB_WORKFLOW_SHA=other,
        GITHUB_WORKFLOW_REF=f"owner/workflows/{workflow}@{other}")
refuses("launcher-blob-pin", LAUNCHER_BLOB="refs/heads/main")
refuses("launcher-blob-mismatch", LAUNCHER_BLOB=later_blob)
refuses("launcher-blob-mismatch", LAUNCHER_BLOB=later_blob, GITHUB_WORKFLOW_SHA=later_sha,
        GITHUB_WORKFLOW_REF=f"owner/workflows/{workflow}@{later_sha}")
refuses("event-binding", GITHUB_REPOSITORY="fork/repo")
refuses("producer-helper-mismatch", GITHUB_WORKFLOW_SHA=noproducer_sha,
        GITHUB_WORKFLOW_REF=f"owner/workflows/{workflow}@{noproducer_sha}")
refuses("missing-read-token-or-policy-branch", READ_TOKEN="")
refuses("missing-read-token-or-policy-branch", POLICY_BRANCH="")
result = refuses("launcher-refused", started=True, POLICY_BRANCH="integration")
assert "policy-ref-mismatch" in result.stderr, result
for unsupported in ("push", "pull_request_target", "pull_request_review", "workflow_dispatch"):
    refuses("event-binding", GITHUB_EVENT_NAME=unsupported)

if mode == "pr":
    event = Path(host["GITHUB_EVENT_PATH"])
    payload = json.loads(event.read_text())
    payload["pull_request"]["head"]["repo"]["id"] = 78
    wrong_fork = fixture / "wrong-fork.json"
    wrong_fork.write_text(json.dumps(payload), encoding="utf-8")
    result = refuses("launcher-refused", started=True, GITHUB_EVENT_PATH=str(wrong_fork))
    assert "event-mismatch" in result.stderr, result
else:
    # The host's group ref must match the event's queue binding; the constructor still starts.
    other_ref = group_ref.rsplit("-", 1)[0] + "-ffff"
    result = refuses("launcher-refused", started=True, GITHUB_REF=other_ref)
    assert "queue-event" in result.stderr, result
    refuses("event-binding", GITHUB_REF="")
    refuses("event-binding", GITHUB_SHA="")
    refuses("queue-helper-mismatch", GITHUB_WORKFLOW_SHA=nohelper_sha,
            GITHUB_WORKFLOW_REF=f"owner/workflows/{workflow}@{nohelper_sha}")
