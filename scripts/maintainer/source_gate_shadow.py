#!/usr/bin/env python3
# Invariants:
# Only validated GitHub subjects and bounded consumer bytes cross job boundaries.
# No candidate process runs on the host or in the verification job.
#
# Threat model:
# A PR controls its source tree, installer and the entire contents of its bundle.
# GitHub's identity and artifact services, the runner and pinned image are trusted.

"""Trusted GitHub entry and isolated bundle handoff for the shadow source gate."""

import base64
import hashlib
import http.client
import json
import os
from pathlib import Path
import re
import signal
import stat
import subprocess
import sys
import tempfile
import urllib.error
import urllib.parse
import urllib.request
import uuid

# Use isolated Python and resolve this dependency beside the trusted entry point.
sys.path.insert(0, str(Path(__file__).resolve().parent))
from source_probe import DEFAULT_HARNESSES, MAX_BUNDLE, ROOT, Probe, Refusal, interrupted

REPOSITORY = "pevyhlas/product-kit"
REPOSITORY_ID = 1428456687
CI_WORKFLOW_ID = 391770795
CI_WORKFLOW_PATH = ".github/workflows/ci.yml"
ORIGIN = f"https://github.com/{REPOSITORY}.git"
MAIN = "refs/heads/main"
IMAGE = "docker.io/library/python@sha256:f481e1001ca552255d1ce3c39ecda716b6fd2e4787e2f31ff01253a445dbbf3f"
SLOT = Path("/consumer.bundle")
PROFILE = f"github / copy / {DEFAULT_HARNESSES}"
MAX_JSON = 1024 * 1024
ARTIFACT_SERVICE = "/twirp/github.actions.results.api.v1.ArtifactService/"


class NoEvidence(Exception):
    """Carries a fixed, public reason category, never an upstream diagnostic."""


def require(condition, reason):
    if not condition:
        raise NoEvidence(reason)


def number(value):
    # GitHub event inputs may be strings, but API IDs and counts are integers.
    if type(value) is str and re.fullmatch(r"[1-9][0-9]{0,15}", value):
        value = int(value)
    require(type(value) is int and 0 < value < 2**53, "invalid-number")
    return value


def oid(value, reason="invalid-revision"):
    require(isinstance(value, str) and re.fullmatch(r"[0-9a-f]{40}", value), reason)
    return value


def digest(value):
    require(isinstance(value, str) and re.fullmatch(r"[0-9a-f]{64}", value), "invalid-digest")
    return value


class NoRedirect(urllib.request.HTTPRedirectHandler):
    def redirect_request(self, *args, **kwargs):
        return None


def github(path, token):
    require(bool(token), "missing-read-token")
    headers = {"Accept": "application/vnd.github+json", "User-Agent": "product-kit-source-shadow",
               "X-GitHub-Api-Version": "2022-11-28", "Authorization": f"Bearer {token}"}
    request = urllib.request.Request(f"https://api.github.com/repos/{REPOSITORY}/{path}", headers=headers)
    try:
        with urllib.request.build_opener(NoRedirect()).open(request, timeout=15) as response:
            data = response.read(MAX_JSON + 1)
        require(len(data) <= MAX_JSON, "github-response-size")
        return json.loads(data)
    except urllib.error.HTTPError as exc:
        reason = {403: "forbidden", 404: "not-found", 429: "rate-limited"}.get(exc.code, "http")
        raise NoEvidence(f"github-{reason}") from None
    except (OSError, ValueError, http.client.HTTPException):
        raise NoEvidence("github-read") from None


def pr_identity(pr):
    require(pr["base"]["repo"]["id"] == REPOSITORY_ID and pr["base"]["ref"] == "main",
            "base-repository-or-branch")
    head = pr["head"]
    ref = head["ref"]
    # This GitHub-provided name is recorded, never used for acquisition or in a shell.
    require(isinstance(ref, str) and 0 < len(ref) <= 1024 and ref.isprintable(), "invalid-head-ref")
    return {"pr": number(pr["number"]), "pr_id": number(pr["id"]), "base_repo": REPOSITORY_ID,
            "base_ref": "main", "head_repo": number(head["repo"]["id"]), "head_ref": ref,
            "h": oid(head["sha"], "pr-github-invalid-revision")}


def live_subject(api, pr):
    from source_review import declaration

    def read(target, path):
        try:
            return api(path)
        except NoEvidence as exc:
            raise NoEvidence(f"{target}-{category(exc)}") from None

    try:
        pull = read("pr", f"pulls/{pr}")
        identity = pr_identity(pull)
        require(pull["state"] == "open" and identity["pr"] == pr
                and pull["base"]["repo"]["full_name"] == REPOSITORY, "live-pr")
    except (KeyError, TypeError):
        raise NoEvidence("pr-github-incomplete") from None
    try:
        main = read("main", "git/ref/heads/main")
        require(main["ref"] == MAIN and main["object"]["type"] == "commit", "live-main")
        policy = oid(main["object"]["sha"], "main-github-invalid-revision")
    except (KeyError, TypeError):
        raise NoEvidence("main-github-incomplete") from None
    state, change = declaration(pull.get("body", False))
    return {**identity, "p": policy, "claim": state, "change": change}


def recheck(subject, env, *, receiving=False):
    token = env.get("SHADOW_READ_TOKEN")
    require(bool(token), "missing-read-token")
    live = live_subject(lambda path: github(path, token), subject["pr"])
    for key, value in live.items():
        if key in ("claim", "change"):
            if receiving:
                require(subject[key] == value, "change-moved")
        else:
            require(subject[key] == value, "main-moved" if key == "p" else "pr-moved")


def wake_identity(run):
    require(run["repository"]["id"] == REPOSITORY_ID, "wake-repository")
    require(run["workflow_id"] == CI_WORKFLOW_ID and run["path"] == CI_WORKFLOW_PATH, "wake-workflow")
    require(run["event"] == "pull_request" and run["status"] == "completed", "wake-event")
    associations = run["pull_requests"]
    require(isinstance(associations, list) and len(associations) == 1, "wake-pr-association")
    identity = pr_identity(associations[0])
    require(run["head_sha"] == identity["h"] and run["head_branch"] == identity["head_ref"]
            and run["head_repository"]["id"] == identity["head_repo"], "wake-head")
    return identity


def bind_subject(event, event_name, ref, api):
    require(event["repository"]["id"] == REPOSITORY_ID
            and event["repository"]["full_name"] == REPOSITORY, "event-repository")
    require(ref == MAIN, "entry-ref")
    if event_name == "workflow_dispatch":
        return live_subject(api, number(event["inputs"]["pr"]))

    require(event_name == "workflow_run" and event["action"] == "completed", "entry-event")
    run = event["workflow_run"]
    associated = wake_identity(run)
    run_id, attempt = number(run["id"]), number(run["run_attempt"])
    upstream = api(f"actions/runs/{run_id}/attempts/{attempt}")
    require(upstream["id"] == run_id and upstream["run_attempt"] == attempt
            and wake_identity(upstream) == associated, "wake-identity")
    live = live_subject(api, associated["pr"])
    require(all(live[key] == value for key, value in associated.items()), "pr-moved")
    return live


def initialized(work, name, *, bare=False):
    repo = work.work / name
    repo.mkdir()
    options = ["--bare"] if bare else ["-b", "main"]
    work.git(repo, "init", "-q", "--template=", "--object-format=sha1", *options)
    return repo


def fetch_bound(work, subject, *, history=False):
    work.env["GIT_ALLOW_PROTOCOL"] = "https"
    repo = initialized(work, "source.git", bare=True)
    refs = {f"refs/pull/{subject['pr']}/head": "h"}
    if history:
        refs[MAIN] = "p"
    depth = [] if history else ["--depth=1"]
    work.git(repo, "-c", "http.followRedirects=false", "fetch", "-q", *depth, "--no-tags",
             "--no-recurse-submodules", "--no-write-fetch-head", "--", ORIGIN,
             *(f"{ref}:refs/shadow/{key}" for ref, key in refs.items()), error="source-fetch")
    for key in refs.values():
        actual = work.git(repo, "rev-parse", "--verify", f"refs/shadow/{key}").decode().strip()
        require(actual == subject[key] and work.git(repo, "cat-file", "-t", actual) == b"commit\n",
                "source-ref-moved")
    return repo


def bind(work, env):
    token = env["SHADOW_READ_TOKEN"]
    require(bool(token), "missing-read-token")
    with Path(env["GITHUB_EVENT_PATH"]).open("rb") as file:
        data = file.read(MAX_JSON + 1)
    require(len(data) <= MAX_JSON, "event-size")
    subject = bind_subject(json.loads(data), env["GITHUB_EVENT_NAME"], env["GITHUB_REF"],
                           lambda path: github(path, token))
    repo = fetch_bound(work, subject, history=True)
    base = work.git(repo, "merge-base", "--all", subject["p"], subject["h"], error="merge-base-unavailable")
    bases = base.decode().splitlines()
    require(len(bases) == 1, "merge-base-ambiguous")
    subject.update(s=oid(bases[0]), run=number(env["GITHUB_RUN_ID"]), attempt=number(env["GITHUB_RUN_ATTEMPT"]))
    output(env, subject=json.dumps(subject, separators=(",", ":")), policy=subject["p"])


def output(env, **values):
    with Path(env["GITHUB_OUTPUT"]).open("a", encoding="utf-8") as file:
        file.writelines(f"{key}={value}\n" for key, value in values.items())


def read_subject(env):
    subject = json.loads(env["SUBJECT"])
    for key in ("pr", "run", "attempt"):
        subject[key] = number(subject[key])
    oid(subject["p"])
    oid(subject["h"])
    oid(subject["s"])
    return subject


def check_generation(work, subject, env):
    require(subject["run"] == number(env["GITHUB_RUN_ID"])
            and subject["attempt"] == number(env["GITHUB_RUN_ATTEMPT"]), "stale-attempt")
    require(work.git(ROOT, "rev-parse", "--verify", "HEAD").decode().strip() == subject["p"],
            "policy-revision")


def bundle_bytes(path):
    require(stat.S_ISREG(path.lstat().st_mode), "bundle-type")
    with os.fdopen(os.open(path, os.O_RDONLY | os.O_NOFOLLOW | os.O_NONBLOCK), "rb") as file:
        require(stat.S_ISREG(os.fstat(file.fileno()).st_mode), "bundle-type")
        data = file.read(MAX_BUNDLE + 1)
    require(0 < len(data) <= MAX_BUNDLE, "bundle-size")
    return data


def sandbox(head):
    """Container entry: materialize H and call the existing producer in scratch."""
    oid(head)
    with tempfile.TemporaryDirectory(dir="/scratch") as scratch:
        work = Probe(Path(scratch))
        # The input is a bare Git database created on the host, never H's .git.
        git_config = work.work / "source.gitconfig"
        git_config.write_text("[safe]\n\tdirectory = /source\n", encoding="ascii")
        work.env["GIT_CONFIG_GLOBAL"] = str(git_config)
        checkout = initialized(work, "implementation")
        work.git(checkout, "fetch", "-q", "--depth=1", "--no-tags", "--no-recurse-submodules",
                 "--", "file:///source", head)
        work.git(checkout, "checkout", "-q", "--detach", head)
        bundle = work.work / "consumer.bundle"
        work.run(sys.executable, "-IB", Path(__file__).with_name("source_probe.py"), "produce",
                 "--implementation", checkout, "--head", head, "--consumer", work.work / "consumer",
                 "--bundle", bundle, error="candidate-install")
        SLOT.write_bytes(bundle_bytes(bundle))


def isolated_install(work, source, head):
    # Private host directory. The sole writable host mount is this pre-created
    # inode, so candidate processes cannot replace it or add sibling files.
    slot = work.work / "slot"
    slot.touch(mode=0o600, exist_ok=False)
    slot.chmod(0o666)
    name = f"prdkit-shadow-{uuid.uuid4().hex}"
    uid = "65532"
    entry = Path(__file__).resolve()
    gate = "/gate/scripts/maintainer"

    def docker(*args, timeout, reason, capture=False):
        # Docker's Go client needs a different VM budget from Git. Never attach
        # to guest stdout/stderr, even during failure or timeout diagnostics.
        try:
            result = subprocess.run(("docker", *args), env=work.env, timeout=timeout, check=True,
                                    stdin=subprocess.DEVNULL, stderr=subprocess.DEVNULL,
                                    stdout=subprocess.PIPE if capture else subprocess.DEVNULL)
        except (OSError, subprocess.SubprocessError):
            raise NoEvidence(reason) from None
        return result.stdout

    docker("image", "pull", "--platform", "linux/amd64", IMAGE, timeout=90, reason="sandbox-image")
    docker(
        "create", "--name", name, "--platform", "linux/amd64", "--pull=never",
        "--network=none", "--read-only", "--cap-drop=ALL", "--security-opt=no-new-privileges",
        "--user", f"{uid}:{uid}", "--pids-limit=128", "--memory=768m", "--memory-swap=768m",
        "--cpus=2", "--ipc=none", "--log-driver=none", "--no-healthcheck",
        "--ulimit", f"fsize={MAX_BUNDLE}:{MAX_BUNDLE}", "--ulimit", "core=0:0",
        "--tmpfs", f"/scratch:rw,exec,nosuid,nodev,size=512m,nr_inodes=32768,uid={uid},gid={uid},mode=0700",
        "--mount", f"type=bind,src={source},dst=/source,readonly",
        "--mount", f"type=bind,src={entry},dst={gate}/{entry.name},readonly",
        "--mount", f"type=bind,src={entry.with_name('source_probe.py')},dst={gate}/source_probe.py,readonly",
        "--mount", f"type=bind,src={slot},dst={SLOT}",
        "--workdir", "/scratch", "--env", "HOME=/scratch", "--env", "TMPDIR=/scratch",
        "--entrypoint", "/usr/local/bin/python3", IMAGE, "-IB", f"{gate}/{entry.name}", "sandbox", head,
        timeout=30, reason="sandbox-create",
    )
    try:
        docker("start", name, timeout=30, reason="sandbox-start")
        status = docker("wait", name, timeout=205, reason="sandbox-wait", capture=True)
        require(status == b"0\n", "sandbox-install")
    finally:
        # Separate deadline: a timed-out client must not leave the container
        # running. Do not read the exported bytes until removal has succeeded.
        docker("rm", "-f", name, timeout=30, reason="sandbox-cleanup")
    return bundle_bytes(slot)


def install(work, env):
    subject = read_subject(env)
    check_generation(work, subject, env)
    source = fetch_bound(work, subject)
    data = isolated_install(work, source, subject["h"])
    target = Path(env["RUNNER_TEMP"]) / "shadow-upload" / f"consumer-{subject['attempt']}.bundle"
    target.parent.mkdir()
    with target.open("xb") as file:
        file.write(data)
    output(env, bundle_path=target, attempt=subject["attempt"])


def download_bundle(env, attempt, artifact_digest):
    require(number(env["ARTIFACT_ATTEMPT"]) == attempt, "stale-artifact-attempt")
    artifact_id = number(env["ARTIFACT_ID"])
    token = env["ACTIONS_RUNTIME_TOKEN"]
    _, payload, _ = token.split(".")
    claims = json.loads(base64.urlsafe_b64decode(payload + "=" * (-len(payload) % 4)))
    # Use the runner token's backend IDs for routing; the service authenticates the token.
    scope = re.search(r"(?:^| )Actions\.Results:([^ :]+):([^ :]+)(?: |$)", claims["scp"])
    require(scope is not None, "artifact-scope")
    run_backend, job_backend = scope.groups()
    base = env["ACTIONS_RESULTS_URL"]
    require(base.startswith("https://"), "artifact-url")
    opener = urllib.request.build_opener(NoRedirect())

    def api(method, **fields):
        url = urllib.parse.urljoin(base, ARTIFACT_SERVICE + method)
        request = urllib.request.Request(url, json.dumps(fields).encode(),
                                         {"Content-Type": "application/json",
                                          "Authorization": f"Bearer {token}"})
        with opener.open(request, timeout=15) as response:
            data = response.read(MAX_JSON + 1)
        require(len(data) <= MAX_JSON, "artifact-response-size")
        return json.loads(data)

    try:
        artifacts = api("ListArtifacts", workflow_run_backend_id=run_backend,
                        workflow_job_run_backend_id=job_backend, id_filter=str(artifact_id))["artifacts"]
        require(isinstance(artifacts, list) and len(artifacts) == 1, "artifact-unavailable")
        artifact = artifacts[0]
        name = f"consumer-{attempt}.bundle"
        require(number(artifact["database_id"]) == artifact_id
                and artifact["workflow_run_backend_id"] == run_backend
                and artifact["name"] == name, "artifact-identity")
        require(number(artifact["size"]) <= MAX_BUNDLE, "artifact-reported-size")
        if artifact.get("digest"):
            require(artifact["digest"] == f"sha256:{artifact_digest}", "artifact-digest-mismatch")

        url = api("GetSignedArtifactURL", workflow_run_backend_id=run_backend,
                  workflow_job_run_backend_id=artifact["workflow_job_run_backend_id"],
                  name=name)["signed_url"]
        require(isinstance(url, str) and url.startswith("https://"), "artifact-url")
        data = bytearray()
        # The signed URL needs no token. Read at most one byte past the cap,
        # independently of the reported size.
        with opener.open(url, timeout=15) as response:
            require(response.status == 200, "artifact-unavailable")
            while chunk := response.read1(min(65536, MAX_BUNDLE - len(data) + 1)):
                require(len(data) + len(chunk) <= MAX_BUNDLE, "artifact-stream-size")
                data.extend(chunk)
        require(data, "bundle-size")
        return data
    except (OSError, http.client.HTTPException):
        raise NoEvidence("artifact-unavailable") from None


def summary(env, verdict, reason, subject=None, c=None, artifact_digest=None):
    scope = "consumer compatibility" if subject else "binding"
    lines = [f"### Shadow source gate: {verdict} ({scope})", "", f"- Reason: {reason}"]
    if subject:
        lines += [f"- PR: #{subject['pr']} (attempt {subject['attempt']})",
                  f"- P: `{subject['p']}`", f"- H: `{subject['h']}`"]
    lines += [f"- C: `{c or 'unavailable'}`", f"- Profile: `{PROFILE}`",
              f"- Artifact SHA-256: `{artifact_digest or 'unavailable'}`"]
    with Path(env["GITHUB_STEP_SUMMARY"]).open("a", encoding="utf-8") as file:
        file.write("\n".join(lines) + "\n")


def verify(work, env):
    subject, artifact_digest = None, None
    try:
        subject = read_subject(env)
        check_generation(work, subject, env)
        require(env["INSTALL_RESULT"] == "success", "install-unavailable")
        artifact_digest = digest(env["ARTIFACT_DIGEST"])
        data = download_bundle(env, subject["attempt"], artifact_digest)
        require(hashlib.sha256(data).hexdigest() == artifact_digest, "artifact-digest-mismatch")
        bundle = work.work / "consumer.bundle"
        bundle.write_bytes(data)
        source = fetch_bound(work, subject)
        # P independently imports and interprets the bundle. Neither it nor H
        # is checked out on this runner. Never surface candidate diagnostics.
        work.deadline += 120
        result = work.run(sys.executable, "-IB", Path(__file__).with_name("source_probe.py"), "verify",
                          "--source-repo", source, "--head", subject["h"], "--bundle", bundle,
                          error="adoption-evidence")
        c = oid(json.loads(result)["consumer_revision"])
        recheck(subject, env)
    except ERRORS as exc:
        summary(env, "REFUSED", category(exc), subject, artifact_digest=artifact_digest)
        raise
    summary(env, "PASS", "installation-verified", subject, c, artifact_digest)


def review(work, env):
    from source_review import evaluate

    lines = ["### Receiving review (advisory only)", "",
             "Approvals, acceptance and CI have not been verified."]
    try:
        subject = read_subject(env)
        check_generation(work, subject, env)
        lines += [f"- PR: #{subject['pr']} (attempt {subject['attempt']})",
                  f"- Policy P: `{subject['p']}`", f"- Merge base S: `{subject['s']}`",
                  f"- Final head H: `{subject['h']}`"]
        require(subject["claim"] == "declared", f"change-{subject['claim']}")
        source = fetch_bound(work, subject, history=True)
        result = evaluate(work, source, subject["p"], subject["s"], subject["h"], subject["change"])
        recheck(subject, env, receiving=True)
        minimum = {
            "T0": "no independent review minimum for eligible documentation",
            "T1": "one independent reviewer",
            "T2": "one independent reviewer per applicable concern",
            "T3": "independent design review plus the owner",
        }[result["tier"]]
        lines += [f"- Change: `{subject['change']}`",
                  f"- Record at `{result['at']}` (blob `{result['blob']}`)",
                  f"- Close: `{result['close'] or 'open at H'}`",
                  f"- Rigor: {result['rigor']}; source policy: {result['config']}; layer floors: {result['layers']}",
                  f"- Declared: {result['declared']}; floor source: {result['rule']}",
                  f"- Minimum on H: **{result['tier']}** — {minimum}"]
        if result["raised"]:
            lines.append("- Structural refusal: raise the declaration to the computed minimum.")
            raise NoEvidence("tier-too-low")
    except ERRORS as exc:
        lines.append(f"- REFUSED: {category(exc)}")
        raise
    finally:
        with Path(env["GITHUB_STEP_SUMMARY"]).open("a", encoding="utf-8") as file:
            file.write("\n".join(lines) + "\n")


ERRORS = (NoEvidence, Refusal, OSError, ValueError, KeyError, TypeError, subprocess.SubprocessError)


def category(exc):
    if isinstance(exc, (NoEvidence, Refusal)) and re.fullmatch(r"[a-z]+(?:-[a-z]+)*", str(exc)):
        return str(exc)
    return "incomplete-evidence"


def main():
    phase = sys.argv[1]
    env = os.environ
    if phase == "sandbox":
        sandbox(sys.argv[2])
        return
    with tempfile.TemporaryDirectory(prefix="prdkit-shadow.", dir=env["RUNNER_TEMP"]) as scratch:
        work = Probe(Path(scratch), verifying=True)
        {"bind": bind, "install": install, "verify": verify, "review": review}[phase](work, env)


if __name__ == "__main__":
    signal.signal(signal.SIGTERM, interrupted)
    signal.signal(signal.SIGHUP, interrupted)
    try:
        main()
    except ERRORS as exc:
        if sys.argv[1] == "bind":
            summary(os.environ, "REFUSED", f"no evidence ({category(exc)})")
        # No diagnostic from Git, GitHub or the candidate may enter runner logs.
        sys.exit(f"Shadow source gate refused: {category(exc)}")
