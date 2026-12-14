#!/usr/bin/env python3
"""Produce and verify an ordinary Product-Kit installation as a Git bundle."""

import argparse
import json
import os
from pathlib import Path
import re
import resource
import signal
import stat
import struct
import subprocess
import sys
import tempfile
import time
import zlib


ROOT = Path(__file__).resolve().parents[2]
REF = "refs/heads/consumer"
PRIVATE_REF = "refs/probe/consumer"
MODULES = b'[submodule ".product-kit"]\n\tpath = .product-kit\n\turl = https://example.invalid/product-kit\n'
SHA = rb"[0-9a-f]{40}"
DEFAULT_HARNESSES = "claude,opencode,agents"
HARNESSES = {"claude", "opencode", "agents", "codex"}
MAX_BUNDLE = 16 * 1024 * 1024
MAX_OBJECTS = 4096
MAX_EXPANDED = 64 * 1024 * 1024
MAX_OUTPUT = 8 * 1024 * 1024


class Refusal(Exception):
    def __init__(self, message, status=1):
        super().__init__(message)
        self.status = status


def verifier_limits(error_fd):
    # The pack preflight bounds the evidence itself; also bound Git and its
    # descendants (including fsck, local source fetch and the adoption checker).
    limits = {"RLIMIT_FSIZE": 2 * MAX_EXPANDED, "RLIMIT_CPU": 120}
    # Darwin's DATA and AS limits can reject the cap against the inherited
    # Python VM map before exec, even when the new program would fit.
    if sys.platform != "darwin":
        limits["RLIMIT_AS"] = 1024 * 1024 * 1024
    for name, ceiling in limits.items():
        limit = getattr(resource, name)
        try:
            _, hard = resource.getrlimit(limit)
            ceiling = min(ceiling, hard) if hard != resource.RLIM_INFINITY else ceiling
            resource.setrlimit(limit, (ceiling, ceiling))
        except (OSError, ValueError) as exc:
            # Popen reports only a generic preexec_fn error to the parent.
            detail = f"{name}: {type(exc).__name__}: {exc}"
            os.write(error_fd, detail.encode(errors="replace")[:1024])
            raise


class Probe:
    def __init__(self, work, verifying=False):
        self.work = work
        self.verifying = verifying
        self.deadline = time.monotonic() + (120 if verifying else 180)
        home, tmp = work / "home", work / "tmp"
        home.mkdir()
        tmp.mkdir()
        self.env = {
            "PATH": "/usr/bin:/bin:/usr/sbin:/sbin",
            "HOME": str(home), "TMPDIR": str(tmp),
            "LC_ALL": "C", "LANG": "C",
            "GIT_CONFIG_NOSYSTEM": "1", "GIT_CONFIG_GLOBAL": "/dev/null",
            "GIT_TERMINAL_PROMPT": "0", "GIT_NO_REPLACE_OBJECTS": "1",
            "GIT_NO_LAZY_FETCH": "1", "GIT_ALLOW_PROTOCOL": "file",
        }
        config = {
            "core.hooksPath": "/dev/null", "core.fsmonitor": "false",
            "credential.helper": "",
            "submodule.recurse": "false",
            "protocol.ext.allow": "never",
        }
        self.env["GIT_CONFIG_COUNT"] = str(len(config))
        for index, (key, value) in enumerate(config.items()):
            self.env[f"GIT_CONFIG_KEY_{index}"] = key
            self.env[f"GIT_CONFIG_VALUE_{index}"] = value

    def remaining(self):
        remaining = self.deadline - time.monotonic()
        if remaining <= 0:
            raise Refusal("Source probe timed out")
        return remaining

    def run(self, *command, error, status=1, cwd=None, stdin=None, stdout=None, diagnostic=None):
        with tempfile.TemporaryFile(dir=self.work) as output, tempfile.TemporaryFile(dir=self.work) as errors:
            error_fd = errors.fileno()
            try:
                child = subprocess.Popen(
                    command, cwd=cwd or self.work, env=self.env,
                    stdin=stdin if stdin is not None else subprocess.DEVNULL,
                    stdout=stdout if stdout is not None else output,
                    stderr=errors if diagnostic == "stderr" else subprocess.DEVNULL,
                    start_new_session=True,
                    preexec_fn=(lambda: verifier_limits(error_fd)) if self.verifying else None,
                )
            except subprocess.SubprocessError:
                errors.seek(0)
                detail = errors.read(1024).decode(errors="replace")
                if detail:
                    raise Refusal(f"Source probe could not set verifier limit {detail}") from None
                raise
            with child:
                try:
                    child.wait(timeout=self.remaining())
                except (Refusal, subprocess.TimeoutExpired, KeyboardInterrupt):
                    try:
                        os.killpg(child.pid, signal.SIGKILL)
                    except ProcessLookupError:
                        pass
                    raise Refusal("Source probe interrupted or timed out") from None
                if child.returncode != 0:
                    if diagnostic:
                        stream = output if diagnostic == "stdout" else errors
                        stream.seek(0)
                        excerpt = stream.read(8192).decode(errors="replace")
                        if excerpt:
                            print(excerpt.removesuffix("\n"), file=sys.stderr)
                    raise Refusal(error, status)
            output.seek(0)
            result = output.read(MAX_OUTPUT + 1)
            if len(result) > MAX_OUTPUT:
                raise Refusal("Source probe output exceeds its limit")
            return result

    def git(self, repo, *command, error="Git could not process source probe evidence", **kwargs):
        return self.run("git", "-C", repo, *command, error=error, **kwargs)

    def init(self, repo):
        self.git(repo, "init", "-q", "-b", "main", "--template=", "--object-format=sha1")


def source_shape(probe, repo, head, status):
    # A closed source change adds ordinary history, never an installation.
    # Check Git types as well as paths, including empty trees and gitlinks.
    metadata = probe.git(repo, "ls-tree", "-rzt", head, "--", ".prdkit", status=status)
    for row in metadata.split(b"\0"):
        if not row:
            continue
        entry, _, path = row.partition(b"\t")
        if entry.startswith(b"040000 tree ") and path in (
                b".prdkit", b".prdkit/history", b".prdkit/history/log"):
            continue
        if entry.startswith(b"100644 blob ") and re.fullmatch(
                rb"\.prdkit/history/(?:log|archive|log/[a-z0-9]+(?:-[a-z0-9]+)+)\.md", path):
            continue
        raise Refusal("Implementation is not a Product-Kit source-only checkout: H contains .prdkit installation or non-history data", status)
    entry = probe.git(repo, "ls-tree", head, "--", "scripts/init.sh", status=status)
    if not re.fullmatch(rb"100(?:644|755) blob " + SHA + rb"\tscripts/init\.sh\n", entry):
        raise Refusal("H must commit scripts/init.sh as a regular file", status)
    for name in ("commands", "workflows", "templates", "scripts", "tests"):
        if not probe.git(repo, "ls-tree", "-d", head, "--", name, status=status).startswith(b"040000 tree "):
            raise Refusal(f"Implementation lacks source directory {name}", status)


def produce(probe, args, bundle, temporary_parent=None):
    implementation = args.implementation.resolve()
    if not implementation.is_dir():
        raise Refusal("--implementation is not an accessible directory", 2)
    root = probe.git(implementation, "rev-parse", "--show-toplevel",
                     error="--implementation is not a Git checkout", status=2).rstrip(b"\n")
    if root != os.fsencode(implementation):
        raise Refusal("--implementation must name the source checkout root, not a nested directory", 2)
    actual = probe.git(implementation, "rev-parse", "--verify", "HEAD^{commit}",
                       error="Cannot read implementation HEAD", status=2).decode().strip()
    if actual != args.head:
        raise Refusal(f"Implementation HEAD is {actual}, expected {args.head}", 2)
    if probe.git(implementation, "status", "--porcelain=v1", "--untracked-files=all",
                 error="Cannot read implementation checkout status", status=2):
        raise Refusal("Implementation checkout must be clean, including untracked files", 2)
    source_shape(probe, implementation, args.head, 2)

    if args.consumer is None:
        consumer_name = tempfile.mkdtemp(prefix="prdkit-self-host.", dir=temporary_parent)
    else:
        consumer_name = args.consumer
        try:
            Path(consumer_name).mkdir(mode=0o700, parents=True)
        except FileExistsError:
            raise Refusal("--consumer must name a nonexistent path", 2) from None
    consumer = Path(consumer_name).resolve()
    source = consumer / ".product-kit"
    probe.init(consumer)
    probe.git(consumer, "config", "user.name", "Product-Kit self-host probe")
    probe.git(consumer, "config", "user.email", "product-kit-self-host@localhost")
    probe.git(consumer, "clone", "-q", "--no-checkout", "--no-hardlinks", "--template=",
              "--", implementation, source)
    probe.git(source, "checkout", "-q", "--detach", args.head)
    (consumer / ".gitmodules").write_bytes(MODULES)
    probe.git(consumer, "add", "--", ".gitmodules")
    probe.git(consumer, "update-index", "--add", "--cacheinfo", f"160000,{args.head},.product-kit")
    probe.git(consumer, "submodule", "absorbgitdirs", "--", ".product-kit")
    probe.git(consumer, "commit", "-qm", f"Pin Product-Kit candidate {args.head}")

    probe.run("/bin/bash", "--noprofile", "--norc", "scripts/init.sh",
              "--target", consumer, "--copy", "--host", args.host, "--harness", args.harness,
              cwd=source, error="Candidate init.sh failed", diagnostic="stderr")
    if not (consumer / ".prdkit" / ".manifest").is_file():
        raise Refusal("Candidate installer produced no complete consumer layout")
    probe.git(consumer, "add", "-A")
    probe.git(consumer, "commit", "-qm", "Install Product-Kit candidate")
    probe.git(consumer, "update-ref", REF, "HEAD", "0" * 40)
    try:
        with tempfile.NamedTemporaryFile(dir=bundle.parent) as file:
            probe.git(consumer, "bundle", "create", "--version=2", "-", REF, stdout=file)
            os.link(file.name, bundle)
    finally:
        probe.git(consumer, "update-ref", "-d", REF)
    return consumer_name


def pack_check(probe, pack):
    """Budget streamed zlib data and delta result sizes before Git indexes the pack."""
    if len(pack) < 32 or pack[:8] != b"PACK\x00\x00\x00\x02":
        raise Refusal("Invalid bundle pack header")
    count = struct.unpack_from(">I", pack, 8)[0]
    if not 0 < count <= MAX_OBJECTS:
        raise Refusal("Bundle object count exceeds its limit")
    position, end, expanded = 12, len(pack) - 20, 0

    def byte():
        nonlocal position
        if position >= end:
            raise Refusal("Truncated bundle pack")
        value = pack[position]
        position += 1
        return value

    for _ in range(count):
        first = value = byte()
        kind = (first >> 4) & 7
        size = first & 15
        shift = 4
        while value & 128:
            if shift > 32:
                raise Refusal("Invalid bundle object size")
            value = byte()
            size |= (value & 127) << shift
            shift += 7
        expanded += size
        if expanded > MAX_EXPANDED:
            raise Refusal("Bundle expanded data exceeds its limit")
        if kind == 6:
            for _ in range(5):  # OFS_DELTA base distance within the size-bounded pack
                if byte() < 128:
                    break
            else:
                raise Refusal("Invalid bundle delta offset")
        elif kind == 7:
            position += 20  # REF_DELTA base SHA-1
        elif kind not in (1, 2, 3, 4):
            raise Refusal("Invalid bundle object type")

        inflater = zlib.decompressobj()
        decoded, prefix = 0, b""
        while not inflater.eof:
            probe.remaining()
            chunk = pack[position:min(position + 65536, end)]
            if not chunk:
                raise Refusal("Truncated bundle pack")
            data = inflater.decompress(chunk, 65536)
            tail = inflater.unused_data if inflater.eof else inflater.unconsumed_tail
            position += len(chunk) - len(tail)
            decoded += len(data)
            if decoded > size:
                raise Refusal("Bundle object exceeds its declared size")
            if kind in (6, 7) and len(prefix) < 10:
                prefix += data[:10 - len(prefix)]
        if decoded != size:
            raise Refusal("Bundle object size does not match its header")
        if kind in (6, 7):
            # Delta instructions start with two little-endian varints: base and
            # result sizes. Git validates the instructions and the base itself.
            sizes = re.match(rb"[\x80-\xff]{0,4}[\x00-\x7f]([\x80-\xff]{0,4}[\x00-\x7f])", prefix)
            if not sizes:
                raise Refusal("Invalid bundle delta size")
            expanded += sum((digit & 127) << (7 * i) for i, digit in enumerate(sizes[1]))
            if expanded > MAX_EXPANDED:
                raise Refusal("Bundle expanded data exceeds its limit")

    if position != end:
        raise Refusal("Bundle pack has trailing or uncounted data")
    return count


def import_bundle(probe, bundle, consumer):
    # Refuse non-regular slots before opening them, and protect the open against
    # replacement. Git sees only a snapshot in the private directory.
    if not stat.S_ISREG(bundle.lstat().st_mode):
        raise Refusal("Bundle must be a regular file")
    with os.fdopen(os.open(bundle, os.O_RDONLY | os.O_NONBLOCK | os.O_NOFOLLOW), "rb") as file:
        info = os.fstat(file.fileno())
        if not stat.S_ISREG(info.st_mode):
            raise Refusal("Bundle must be a regular file")
        if info.st_size > MAX_BUNDLE:
            raise Refusal("Bundle compressed size exceeds its limit")
        data = file.read(MAX_BUNDLE + 1)
    if len(data) > MAX_BUNDLE:
        raise Refusal("Bundle compressed size exceeds its limit")
    header = re.match(rb"# v2 git bundle\n(" + SHA + rb") " + REF.encode() + rb"\n\n", data)
    if not header:
        raise Refusal(f"Expected a v2 bundle with only {REF} and no prerequisites")
    count = pack_check(probe, data[header.end():])

    snapshot = probe.work / "consumer.bundle"
    snapshot.write_bytes(data)
    probe.init(consumer)
    probe.git(consumer, "bundle", "verify", snapshot, error="Git rejected the bundle header")
    c = header[1].decode()
    if probe.git(consumer, "bundle", "list-heads", snapshot) != f"{c} {REF}\n".encode():
        raise Refusal("Git did not advertise exactly the consumer ref")
    with snapshot.open("rb") as file:
        file.seek(header.end())
        probe.git(consumer, "index-pack", "--stdin", "--strict", "--threads=1",
                  f"--max-input-size={MAX_BUNDLE}", stdin=file, error="Git rejected the bundle pack")
    probe.git(consumer, "update-ref", PRIVATE_REF, c, "0" * 40)
    if probe.git(consumer, "fsck", "--strict", "--no-reflogs", "--unreachable", PRIVATE_REF):
        raise Refusal("Bundle contains unreachable objects")
    reachable = probe.git(consumer, "rev-list", "--objects", "--no-object-names", PRIVATE_REF)
    if len(reachable.splitlines()) != count:
        raise Refusal("Bundle object count does not match reachable objects")
    return c


def tree(probe, repo, head):
    raw = probe.git(repo, "ls-tree", "-r", "-t", "-z", head)
    entries = {}
    seen = set()
    if not raw.endswith(b"\0"):
        raise Refusal("Empty or incomplete consumer tree")
    for record in raw[:-1].split(b"\0"):
        metadata, path = record.split(b"\t", 1)
        mode, _, oid = metadata.split()
        if any(not re.fullmatch(rb"[A-Za-z0-9_.-]+", part) or part.lower() in (b".", b"..", b".git")
               for part in path.split(b"/")) or path.lower() in seen:
            raise Refusal("Consumer tree has an unsafe or duplicate path")
        entries[path] = (mode, oid)
        seen.add(path.lower())
    return entries


def check_history(probe, consumer, h, c):
    history = probe.git(consumer, "rev-list", "--parents", "--max-count=3", PRIVATE_REF).splitlines()
    if len(history) != 2 or history[0].split() != [c.encode(), history[1]]:
        raise Refusal("Expected exactly an initial pin commit and one install child")
    pin = (b"160000", h.encode())
    with tempfile.TemporaryFile(dir=probe.work) as modules:
        modules.write(MODULES)
        modules.seek(0)
        blob = probe.git(consumer, "hash-object", "--stdin", stdin=modules).strip()
    gitmodules = (b"100644", blob)
    if tree(probe, consumer, history[1].decode()) != {b".gitmodules": gitmodules, b".product-kit": pin}:
        raise Refusal("Initial consumer tree does not match the known pin fixture")
    installed = tree(probe, consumer, c)
    if installed.get(b".product-kit") != pin:
        raise Refusal(f"Final consumer commit must pin .product-kit as a gitlink to {h}")
    if installed.get(b".gitmodules") != gitmodules:
        raise Refusal("Final consumer commit changed .gitmodules")
    if any(mode not in (b"100644", b"100755", b"040000") for path, (mode, _) in installed.items()
           if path != b".product-kit"):
        raise Refusal("Consumer tree contains a symlink, extra gitlink or invalid mode")
    return installed


def check_inventory(probe, consumer, c, installed, source, args, harnesses):
    # The trusted install mapping supplies the managed paths. Only the fresh
    # fixture's own scaffold is declared here. No candidate file is sourced.
    mapping = probe.run("/bin/bash", "--noprofile", "--norc", "-euo", "pipefail", "-c", r'''
        source "$1/common.sh"
        source "$1/install-lib.sh"
        source "$1/install-source-lib.sh"
        git -C "$2" cat-file blob "$3:.prdkit/.manifest" > manifest
        git -C "$2" cat-file blob "$3:.prdkit/memory/config.md" > config
        [ "$(install_manifest_value manifest options)" = none ]
        spec_root="$(install_manifest_spec_root manifest "$7")"
        [ -z "$spec_root" ]
        adoption_source="$(install_config_value config adoption-source)"
        [ "${adoption_source:-.product-kit}" = .product-kit ]
        git -C "$4" ls-tree -r "$5" > source-tree
        install_source_mapping source-tree "$6" none "$7" mapping >&2
        cat mapping
    ''', "source-probe", ROOT / "scripts", consumer, c, source, args.head, " ".join(harnesses), args.host,
        error="Cannot derive the fresh install inventory or invalid options, spec-root or adoption-source")
    expected = {b".gitmodules", b".product-kit", b".gitignore", b".prdkit/.manifest"}
    if "agents" in harnesses:
        expected.add(b"AGENTS.md")
    expected.update(row.split(b"\t")[2] for row in mapping.splitlines())
    for path in tuple(expected):
        while b"/" in path:
            path = path.rsplit(b"/", 1)[0]
            expected.add(path)
    if installed.keys() != expected or installed[b".gitignore"][0] != b"100644":
        raise Refusal("Consumer tree does not match the fresh install path inventory")


def verify(probe, bundle, source_repo, args, harnesses):
    consumer = probe.work / "consumer"
    consumer.mkdir()
    c = import_bundle(probe, bundle, consumer)
    installed = check_history(probe, consumer, args.head, c)
    (consumer / ".prdkit").mkdir()
    source = consumer / ".product-kit"
    source.mkdir()
    probe.init(source)
    # H comes from a separately prepared repository, never a bundle object,
    # submodule URL, worktree checkout or .git directory supplied by C.
    # The local uploader inherits the verifier's address-space cap. Set the
    # packer limit on that side: file transport strips caller Git config.
    probe.git(source, "fetch", "-q", "--depth=1", "--no-tags", "--no-recurse-submodules",
              "--upload-pack=git -c pack.threads=1 upload-pack",
              "--no-write-fetch-head", "--", source_repo.resolve().as_uri(), f"{args.head}:refs/probe/source",
              error="Independent source repository does not supply exact H")
    if probe.git(source, "cat-file", "-t", args.head) != b"commit\n":
        raise Refusal("Independent source H is not a commit")
    source_shape(probe, source, args.head, 1)
    result = probe.run("/bin/bash", "--noprofile", "--norc", ROOT / "scripts" / "check-adoption.sh",
                       "--repo", consumer, "--head", c, "--require-source", "--json",
                       error="Trusted P rejected the candidate installation evidence",
                       diagnostic="stdout" if args.phase == "probe" else None)
    adoption = json.loads(result)
    expected = {
        "result": "pass", "scope": "installation", "source_verification": "verified",
        "source_revision": args.head, "consumer_revision": c, "findings": [],
    }
    if not isinstance(adoption, dict) or any(adoption.get(key) != value for key, value in expected.items()):
        raise Refusal("Trusted adoption result is incomplete or bound to the wrong revisions")
    recorded = adoption.get("harnesses")
    if (adoption.get("host") != args.host or adoption.get("mode") != "copy"
            or not isinstance(recorded, list) or not all(isinstance(item, str) for item in recorded)
            or sorted(recorded) != sorted(harnesses)):
        raise Refusal("Trusted adoption profile mismatch: expected requested host, harnesses and mode copy")
    check_inventory(probe, consumer, c, installed, source, args, harnesses)
    return adoption


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    phases = parser.add_subparsers(dest="phase", required=True)
    for phase in ("probe", "produce", "verify"):
        command = phases.add_parser(phase)
        command.add_argument("--head", required=True)
        command.add_argument("--host", choices=("github", "none"), default="github")
        command.add_argument("--harness", default=DEFAULT_HARNESSES)
        if phase != "probe":
            command.add_argument("--bundle", type=Path, required=True)
        if phase != "verify":
            command.add_argument("--implementation", required=True)
            command.add_argument("--consumer", required=phase == "produce")
        else:
            command.add_argument("--source-repo", type=Path, required=True)
        if phase == "probe":
            command.add_argument("--keep", action="store_true")
            command.add_argument("--json", action="store_true")
            command.description = ("Compatibility probe for a candidate under review. "
                                   "Runs its installer as the maintainer; not a sandbox.")
    args = parser.parse_args()
    if args.phase != "verify":
        if not args.implementation or args.consumer == "":
            parser.error("--implementation and --consumer paths must be nonempty")
        args.implementation = Path(args.implementation).expanduser()
    if not re.fullmatch(SHA.decode(), args.head):
        parser.error("--head must be 40 lowercase hexadecimal characters")
    harnesses = set(re.split(r"[, \t\n]+", args.harness)) - {""}
    if not harnesses or harnesses - (HARNESSES | {"all"}):
        parser.error("--harness must name one or more of claude, opencode, codex, agents, all")
    if "all" in harnesses:
        harnesses = HARNESSES.copy()
    elif "codex" in harnesses:
        harnesses.add("agents")

    with tempfile.TemporaryDirectory(prefix="prdkit-self-host-run.") as scratch:
        work = Path(scratch).resolve()
        if args.phase == "verify":
            print(json.dumps(verify(Probe(work, verifying=True), args.bundle, args.source_repo, args, harnesses)))
            return
        if args.phase == "produce":
            produce(Probe(work), args, args.bundle)
            return
        production, verification = work / "produce", work / "verify"
        production.mkdir()
        verification.mkdir()
        bundle = work / "consumer.bundle"
        consumer = produce(Probe(production), args, bundle, None if args.keep else work)
        adoption = verify(Probe(verification, verifying=True), bundle, args.implementation, args, harnesses)
        c = adoption["consumer_revision"]
        if args.json:
            print(json.dumps({"result": "pass", "trusted_root": str(ROOT), "candidate_revision": args.head,
                              "consumer_root": consumer, "consumer_revision": c, "host": args.host,
                              "harness": args.harness, "adoption": adoption}))
        else:
            print(f"Self-development probe PASS\nTrusted P: {ROOT}\nCandidate H: {args.head}\n"
                  f"Consumer C: {consumer} at {c}\nHost: {args.host}; harnesses: {args.harness}")
            print(json.dumps(adoption))


def interrupted(_signal, _frame):
    raise KeyboardInterrupt


if __name__ == "__main__":
    if sys.version_info < (3, 11):
        sys.exit("source_probe.py needs Python 3.11 or newer")
    signal.signal(signal.SIGTERM, interrupted)
    signal.signal(signal.SIGHUP, interrupted)
    try:
        main()
    except KeyboardInterrupt:
        sys.exit("Source probe interrupted")
    except Refusal as exc:
        print(exc, file=sys.stderr)
        sys.exit(exc.status)
    except (OSError, ValueError, zlib.error, subprocess.SubprocessError) as exc:
        sys.exit(f"Source probe could not process its inputs: {exc}")
