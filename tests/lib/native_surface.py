"""Fixture-only observations of audited native helpers, never a suite-runner wrapper."""

import os
from pathlib import Path
import re
import shlex
import subprocess
import sys
import tempfile


ROOT = Path(__file__).resolve().parents[2]
TESTS = Path(__file__).resolve().parents[1]
SYSTEM_PATH = "/usr/bin:/bin"
SUITE = re.compile(r"test_[a-zA-Z0-9_.-]+[.]sh")

# Each capsule sources exactly one reviewed file and calls a specific helper. The
# templates match entire argv shapes: None consumes an opaque value/operand, even
# if it looks exactly like a reviewed option. Only literal template names are emitted.
PROBES = (
    ("install-lib.sh", "head", (("-c", None, None),),
     'test "$(install_head_bytes 1 input)" = A && install_head_bytes 0 input && ! install_head_bytes 0 absent'),
    ("spec-lib.sh", "awk", (("-v", None, "-v", None, None),),
     'test "$(spec_days_between 2024-02-28 2024-03-01)" = 2'),
    ("spec-lib.sh", "sed", (("-n", "-e", None),),
     """entries=$'- 2026-01-01 001-sample: done\\n- 2026-01-02 sample-k4: done'
        expected=$'001-sample\\nsample-k4'
        claims=$(spec_log_claim_ids <<< "$entries")
        closed=$(_spec_closed_ids <<< "$entries")
        test "$claims" = "$expected" && test "$closed" = "$expected" """),
    ("review-bounds-lib.sh", "stat", (("-c", None, None), ("-f", None, None)),
     '[[ "$(review_entry_identity input)" =~ ^[0-9]+:[0-9]+$ ]]'),
)
LAYOUTS = {(source, tool): layouts for source, tool, layouts, _ in PROBES}


class Refusal(ValueError):
    """A fixed diagnostic or one constructed from reviewed repository names."""


def roster(path, columns):
    if path.is_symlink():
        raise Refusal(f"Roster must be a regular file: {path.name}")
    entries = {}
    for line in path.read_bytes().decode("utf-8").split("\n"):
        if not line or line.startswith("#"):
            continue
        fields = [line] if columns == 1 else [part.strip() for part in line.split("|")]
        name = fields[0]
        if len(fields) != columns or not all(fields) or not SUITE.fullmatch(name):
            raise Refusal(f"Malformed entry in {path.name}")
        if name in entries:
            raise Refusal(f"Duplicate suite in {path.name}: {name}")
        entries[name] = fields[1:]
    return entries


def classify(root, tests=None, mode="linux"):
    if tests is None:
        tests = root / "tests"
    native = roster(tests / "native-suites.txt", 1)
    linux = roster(tests / "linux-only-suites.txt", 2)
    depth = roster(tests / "native-pr-depth.txt", 3)
    required = roster(tests / "native-required.txt", 3)
    paths = list(tests.glob("test_*.sh"))
    if any(path.is_symlink() or not path.is_file() for path in paths):
        raise Refusal("Non-regular entry matches the suite discovery pattern")
    suites = {path.name for path in paths}
    for names, message in (
        (native.keys() & linux.keys(), "Classified twice"),
        (suites - (native.keys() | linux.keys()), "Unclassified suite"),
        ((native.keys() | linux.keys()) - suites, "Missing suite"),
        (depth.keys() - native.keys(), "Depth suite missing from full native plan"),
        (required.keys() - (native.keys() - depth.keys()), "Required native suite is absent from PR plan"),
    ):
        if names:
            approved = sorted(name for name in names if SUITE.fullmatch(name))
            raise Refusal(f"{message}: {', '.join(approved) or '(invalid suite name)'}")
    if not native or not required:
        raise Refusal("Native suite or required coverage roster is empty")
    retained = native.keys() - depth.keys()
    for name, (anchors, _) in depth.items():
        if set(anchors.split()) - retained:
            raise Refusal(f"Depth suite has an anchor outside the PR plan: {name}")
    for name, (sources, _) in required.items():
        for source in sources.split():
            path = root / source
            if (not re.fullmatch(r"(scripts|tests)/([a-zA-Z0-9_-]+/)*[a-zA-Z0-9_-]+[.](sh|py)", source)
                    or not path.is_file() or path.resolve() != path):
                raise Refusal(f"Invalid source anchor for {name}")
    if mode == "linux":
        return sorted(suites)
    return [name for name in native if mode == "native" or name in retained]


def row(source, tool, layout):
    options = " ".join(sorted({option for option in layout if option is not None}))
    return f"{source}\t{tool}\t{options}"


def observed_row(source, tool, argv):
    for layout in LAYOUTS.get((source, tool), ()):
        if len(layout) == len(argv) and all(
            expected is None or expected == actual for expected, actual in zip(layout, argv)
        ):
            return row(source, tool, layout)
    raise Refusal("Unexpected invocation shape in native surface probe")


REVIEWED_ROWS = {row(source, tool, layout)
                 for (source, tool), layouts in LAYOUTS.items() for layout in layouts}


def rows(path):
    text = path.read_bytes().decode("ascii")
    lines = text.splitlines()
    if (not lines or lines != sorted(set(lines)) or set(lines) - REVIEWED_ROWS
            or text != "\n".join(lines) + "\n"):
        raise Refusal("Surface artifact is empty, noncanonical or has unreviewed rows")
    return set(lines)


def compare(reference, candidate):
    baseline = rows(reference)
    missing = baseline - rows(candidate)
    if missing:
        raise Refusal("Missing reviewed surface rows:\n" + "\n".join(sorted(missing)))


def collect(root, tool_dir):
    found = set()
    with tempfile.TemporaryDirectory(prefix="pk-native-surface-") as directory:
        scratch = Path(directory).resolve()
        shim = scratch / "bin"
        shim.mkdir()
        (scratch / "input").write_text("AB\n", encoding="ascii")
        for source, tool, layouts, check in PROBES:
            source_path = root / "scripts" / source
            if not source_path.is_file() or source_path.resolve() != source_path:
                raise Refusal(f"Missing regular probe source: {source}")
            real = tool_dir / tool
            if not real.is_file() or not os.access(real, os.X_OK):
                raise Refusal(f"Missing native probe utility: {tool}")
            log = scratch / "observed"
            error = scratch / "observer-failed"
            wrapper = shim / tool
            observer = shlex.join([sys.executable, "-I", str(Path(__file__).resolve()),
                                   "_observe", str(log), source, tool])
            # Only the probe sees the shim. The real tool inherits the original PATH
            # and streams, including stdin; the observer cannot feed or consume them.
            wrapper.write_text(
                '#!/bin/sh\n'
                f'{{ [ "${{PK_SURFACE_SOURCE:-}}" = {shlex.quote(str(source_path))} ] && '
                f'{observer} "$@" </dev/null >/dev/null 2>&1; }} || '
                f'{{ : > {shlex.quote(str(error))}; }} 2>/dev/null\n'
                f'unset PK_SURFACE_SOURCE\nPATH={shlex.quote(SYSTEM_PATH)}\n'
                f'export PATH\nexec {shlex.quote(str(real))} "$@"\n',
                encoding="utf-8",
            )
            wrapper.chmod(0o700)
            result = subprocess.run(
                ["/bin/bash", "--noprofile", "--norc", "-eo", "pipefail", "-c",
                 # Track BASH_SOURCE only, never BASH_COMMAND or arguments. Inherit
                 # the trap into functions, command substitutions and pipelines.
                 'source "$1"\nexport PATH="$2:$PATH"\nset -T\n'
                 """trap 'export PK_SURFACE_SOURCE="${BASH_SOURCE[0]:-}"' DEBUG\n""" + check,
                 "surface-probe", str(source_path), str(shim)],
                cwd=scratch, stdin=subprocess.DEVNULL, stdout=subprocess.DEVNULL,
                stderr=subprocess.DEVNULL,
                env={"PATH": SYSTEM_PATH, "HOME": directory, "TMPDIR": directory},
                timeout=15,
            )
            wrapper.unlink()
            expected = {row(source, tool, layout) for layout in layouts}
            if result.returncode or error.exists() or not log.is_file():
                raise Refusal(f"Native probe failed or its invocation shape changed: {source} {tool}")
            observed = set(log.read_text(encoding="ascii").splitlines())
            if not observed or observed - expected:
                raise Refusal(f"Invalid native tool observation: {source} {tool}")
            found.update(observed)
            log.unlink()
    return "\n".join(sorted(found)) + "\n"


def main(argv):
    match argv:
        case ["classify"]:
            classify(ROOT)
        case ["plan", ("linux" | "native" | "native-pr") as mode]:
            print(*classify(ROOT, TESTS, mode), sep="\n")
        case ["collect"]:
            if sys.platform != "darwin":
                raise Refusal("Native surface collection requires macOS")
            print(collect(ROOT, Path("/usr/bin")), end="")
        case ["compare", reference, candidate]:
            compare(Path(reference), Path(candidate))
        case ["_observe", log, source, tool, *args]:
            observed = observed_row(source, tool, args)
            with Path(log).open("a", encoding="ascii") as output:
                output.write(observed + "\n")
        case _:
            raise Refusal("Usage: native_surface.py classify | collect | compare REFERENCE CANDIDATE")


if __name__ == "__main__":
    try:
        main(sys.argv[1:])
    except Refusal as error:
        sys.exit(str(error))
    except (OSError, UnicodeError, subprocess.TimeoutExpired):
        sys.exit("Native surface input, output or probe unavailable")
