#!/usr/bin/env python3
"""Pre-shell constructor embedded by the required-workflow recipe."""

import os
from pathlib import Path
import re
import shutil
import subprocess
import sys
import tempfile
import textwrap


WORKFLOW = ".github/workflows/prdkit-review.yml"
LAUNCHER = "scripts/check-pr-review.sh"
PRODUCER_HELPER = "scripts/review_producers.py"


def hold(reason):
    raise SystemExit(f"HOLD: required review ({reason})")


def object_id(value):
    return re.fullmatch(r"[0-9a-f]{40}", value) and value != "0" * 40


def trusted_launcher(root, env, source, commit, blob, helpers):
    store = root / "source.git"

    def git(*args):
        return subprocess.check_output(
            ["/usr/bin/git", "-C", store, *args], env=env,
            stderr=subprocess.DEVNULL, timeout=90,
        )

    store.mkdir()
    git("init", "--bare", "--quiet", "--template=")
    git(
        "-c", "protocol.allow=never", "-c", "protocol.https.allow=always",
        "-c", "http.followRedirects=false", "-c", "fetch.fsckObjects=true",
        "fetch", "--quiet", "--depth=1", "--no-tags", "--no-recurse-submodules",
        "--no-auto-maintenance", "--", f"https://github.com/{source}.git", commit,
    )
    if git("rev-parse", "--verify", "FETCH_HEAD^{commit}").strip().decode("ascii") != commit:
        hold("workflow-commit-mismatch")
    workflow = git("ls-tree", "-z", commit, "--", WORKFLOW)
    if not re.fullmatch(rb"100(644|755) blob [0-9a-f]{40}\t" + re.escape(WORKFLOW.encode()) + rb"\0", workflow):
        hold("workflow-blob-mismatch")
    entry = git("ls-tree", "-z", commit, "--", LAUNCHER)
    expected = f" blob {blob}\t{LAUNCHER}\0".encode("ascii")
    if entry not in (b"100644" + expected, b"100755" + expected):
        hold("launcher-blob-mismatch")
    path = root / "check-pr-review.sh"
    path.write_bytes(git("cat-file", "blob", blob))
    for source_path, error in helpers:
        # Helpers come from the same immutable commit and sit beside the launcher.
        helper = re.fullmatch(
            rb"100(?:644|755) blob ([0-9a-f]{40})\t" + re.escape(source_path.encode()) + rb"\0",
            git("ls-tree", "-z", commit, "--", source_path),
        )
        if not helper:
            hold(error)
        (root / Path(source_path).name).write_bytes(git("cat-file", "blob", helper[1].decode("ascii")))
    return path


def run(host):
    source = host.get("WORKFLOW_SOURCE", "")
    commit = host.get("GITHUB_WORKFLOW_SHA", "")
    blob = host.get("LAUNCHER_BLOB", "")
    if not re.fullmatch(r"[A-Za-z0-9][A-Za-z0-9-]*/[A-Za-z0-9_.-]+", source):
        hold("workflow-source")
    if source.split("/")[1] in (".", "..") or source.lower().endswith(".git"):
        hold("workflow-source")
    if not object_id(commit) or host.get("GITHUB_WORKFLOW_REF") != f"{source}/{WORKFLOW}@{commit}":
        hold("workflow-source-pin")
    if not object_id(blob):
        hold("launcher-blob-pin")

    repository = host.get("REVIEW_REPOSITORY", "")
    repo_id = host.get("GITHUB_REPOSITORY_ID", "")
    policy = host.get("POLICY_BRANCH", "")
    event = Path(host.get("GITHUB_EVENT_PATH", ""))
    token = host.get("READ_TOKEN", "")
    event_name = host.get("GITHUB_EVENT_NAME")
    helpers = [(PRODUCER_HELPER, "producer-helper-mismatch")]
    events = {"pull_request"}
    event_env = {}
    # queue-only
    events.add("merge_group")
    if event_name == "merge_group":
        if not (object_id(host.get("GITHUB_SHA", "")) and host.get("GITHUB_REF", "").startswith("refs/heads/")):
            hold("event-binding")
        helpers.append(("scripts/merge_queue.py", "queue-helper-mismatch"))
        helpers.append(("scripts/review_merge_equivalence.py", "delta-helper-mismatch"))
        event_env.update(GITHUB_SHA=host["GITHUB_SHA"], GITHUB_REF=host["GITHUB_REF"])
    # end-queue
    if (
        event_name not in events or not repository
        or host.get("GITHUB_REPOSITORY") != repository or not re.fullmatch(r"[1-9][0-9]*", repo_id)
        or not event.is_absolute() or event.is_symlink() or not event.is_file()
    ):
        hold("event-binding")
    if not token or not policy:
        hold("missing-read-token-or-policy-branch")

    os.umask(0o077)
    with tempfile.TemporaryDirectory(prefix="prdkit-workflow.", dir="/tmp") as directory:
        root = Path(directory).resolve()
        env = {"PATH": "/usr/bin:/bin:/usr/sbin:/sbin:/usr/local/bin", "LANG": "C", "LC_ALL": "C"}
        for key in ("HOME", "GH_CONFIG_DIR", "XDG_CONFIG_HOME", "TMPDIR"):
            path = root / key.lower()
            path.mkdir()
            env[key] = str(path)

        # Source is fetched anonymously. The PR read token never reaches source acquisition.
        git_env = dict(env, GIT_CONFIG_NOSYSTEM="1", GIT_CONFIG_GLOBAL="/dev/null", GIT_TERMINAL_PROMPT="0")
        try:
            launcher = trusted_launcher(root, git_env, source, commit, blob, helpers)
        except (OSError, UnicodeError, subprocess.SubprocessError):
            hold("workflow-source-unavailable")
        private_event = root / "event.json"
        shutil.copyfile(event, private_event)
        env.update(
            GH_TOKEN=token, GITHUB_EVENT_NAME=event_name,
            GITHUB_REPOSITORY=repository, GITHUB_REPOSITORY_ID=repo_id,
        )
        env.update(event_env)
        print(f"Workflow source: {source}/{WORKFLOW}@{commit}; launcher blob: {blob}", flush=True)
        status = subprocess.run(
            ["/bin/bash", "--noprofile", "--norc", str(launcher), "--repository", repository,
             "--event", str(private_event), "--policy-ref", policy],
            cwd=root, env=env, check=False,
        ).returncode
        if status:
            hold("launcher-refused")


def render():
    import argparse
    parser = argparse.ArgumentParser()
    parser.add_argument("--render", action="store_true", required=True)
    parser.add_argument("--merge-mode", choices=("direct", "queue"), default="queue")
    args = parser.parse_args()
    template = Path(__file__).resolve().parents[1] / "examples/prdkit-review.yml"
    header, marker, _ = template.read_text(encoding="utf-8").partition("        run: |\n")
    source = Path(__file__).read_text(encoding="utf-8")
    body, sep, tail = source.partition("\n\ndef render():")
    _, main, entry = tail.partition('\nif __name__ == "__main__":')
    if not marker or not sep or not main:
        hold("invalid-recipe-template")
    body += main + entry
    if args.merge_mode == "direct":
        header = header.replace("  merge_group:\n    types: [checks_requested]\n", "").replace(" or merge group", "")
        header = header.replace("--render;", "--render --merge-mode direct;")
        body, count = re.subn(r"^ +# queue-only\n.*?^ +# end-queue\n", "", body, flags=re.M | re.S)
        if count != 1 or "merge_group" in header + body or "queue" in body:
            hold("invalid-direct-template")
    sys.stdout.write(header + marker + textwrap.indent(body, " " * 10))


if __name__ == "__main__" and sys.argv[1:]:
    render()
    sys.exit(0)

if __name__ == "__main__":
    try:
        run(os.environ)
    except OSError:
        hold("constructor-io")
