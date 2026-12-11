"""Replay the rendered workflow against the launcher's existing offline host fixture."""

import json
import os
from pathlib import Path
import shlex
import subprocess
import sys
import textwrap


kit, fixture = map(Path, sys.argv[1:3])
head, target, policy = sys.argv[3:]
source = fixture / "workflow-source"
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
    [sys.executable, "-ISB", kit / "scripts/review_workflow.py", "--render"], text=True,
)
header, _, body = rendered.partition("        run: |\n")
assert "on: pull_request\npermissions: {}\n" in header
assert "          READ_TOKEN: ${{ github.token }}\n        shell: /usr/bin/python3 -ISB {0}\n" in header
assert "uses:" not in header and "if:" not in header

source.mkdir()
git("init", "--quiet")
(source / workflow).parent.mkdir(parents=True)
(source / workflow).write_text(rendered, encoding="utf-8")
(source / launcher).parent.mkdir()
(source / launcher).write_text(
    f"umask > {shlex.quote(str(arg_log))}\n"
    f'printf "%s\\n" "$@" >> {shlex.quote(str(arg_log))}\n'
    f"/usr/bin/env > {shlex.quote(str(env_log))}\n"
    + (fixture / "launcher").read_text(), encoding="utf-8",
)
w_sha = commit("reviewed workflow and launcher")
l_blob = git("rev-parse", f"{w_sha}:{launcher}")

# Advance the source branch to a symlink; only the selected SHA still has the regular blob.
(source / launcher).unlink()
(source / launcher).symlink_to("../" + workflow)
later_sha = commit("source moved")
later_blob = git("rev-parse", f"{later_sha}:{launcher}")

candidate = fixture / "workflow-candidate"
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
    "POLICY_BRANCH": "policy/review",
    "READ_TOKEN": "synthetic-read-token",
    "GITHUB_EVENT_NAME": "pull_request",
    "GITHUB_REPOSITORY": "owner/repo",
    "GITHUB_REPOSITORY_ID": "42",
    "GITHUB_EVENT_PATH": str(fixture / "event"),
    "GITHUB_SHA": head,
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

result = invoke()
assert result.returncode == 0, result
assert f"@{w_sha}; launcher blob: {l_blob}" in result.stdout, result
native = json.loads(result.stdout.splitlines()[1])["native"]
assert native["authority"] == "host", native
assert native["diagnostics"]["head"] == head, native
assert native["diagnostics"]["base_at"] == target, native
assert native["diagnostics"]["policy_at"] == policy, native

mask, *args = arg_log.read_text().splitlines()
child = dict(line.split("=", 1) for line in env_log.read_text().splitlines())
private = Path(args[3]).parent
assert mask == "0077" and args == [
    "--repository", "owner/repo", "--event", str(private / "event.json"), "--policy-ref", "policy/review",
], (mask, args)
expected = {
    "PATH": "/usr/bin:/bin:/usr/sbin:/sbin:/usr/local/bin", "LANG": "C", "LC_ALL": "C",
    "GH_TOKEN": host["READ_TOKEN"], "GITHUB_EVENT_NAME": "pull_request",
    "GITHUB_REPOSITORY": "owner/repo", "GITHUB_REPOSITORY_ID": "42",
}
for key in ("HOME", "GH_CONFIG_DIR", "XDG_CONFIG_HOME", "TMPDIR"):
    expected[key] = str(private / key.lower())
assert {key: value for key, value in child.items() if key not in {"PWD", "SHLVL", "_"}} == expected, child
assert child["PWD"] == str(private) and not private.exists(), child

refuses("workflow-source-pin", GITHUB_WORKFLOW_REF=f"owner/workflows/{workflow}@refs/heads/main")
refuses("workflow-source-pin", GITHUB_WORKFLOW_REF=f"fork/workflows/{workflow}@{w_sha}")
refuses("workflow-source-pin", GITHUB_WORKFLOW_SHA=head)
refuses("workflow-source-unavailable", GITHUB_WORKFLOW_SHA=head,
        GITHUB_WORKFLOW_REF=f"owner/workflows/{workflow}@{head}")
refuses("launcher-blob-pin", LAUNCHER_BLOB="refs/heads/main")
refuses("launcher-blob-mismatch", LAUNCHER_BLOB=later_blob)
refuses("launcher-blob-mismatch", LAUNCHER_BLOB=later_blob, GITHUB_WORKFLOW_SHA=later_sha,
        GITHUB_WORKFLOW_REF=f"owner/workflows/{workflow}@{later_sha}")
refuses("event-binding", GITHUB_REPOSITORY="fork/repo")
refuses("missing-read-token-or-policy-branch", READ_TOKEN="")
refuses("missing-read-token-or-policy-branch", POLICY_BRANCH="")
result = refuses("launcher-refused", started=True, POLICY_BRANCH="integration")
assert "policy-ref-mismatch" in result.stderr, result

event = Path(host["GITHUB_EVENT_PATH"])
payload = json.loads(event.read_text())
payload["pull_request"]["head"]["repo"]["id"] = 78
wrong_fork = fixture / "wrong-fork.json"
wrong_fork.write_text(json.dumps(payload), encoding="utf-8")
result = refuses("launcher-refused", started=True, GITHUB_EVENT_PATH=str(wrong_fork))
assert "event-mismatch" in result.stderr, result
