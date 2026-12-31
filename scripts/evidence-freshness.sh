#!/usr/bin/env bash
# Offline advice only. Read committed files and explicit metadata, never a locator.
#
# Invariants:
# Keep the recorded result, run outcome and input comparison independent. No
# observation cancels another. Only exact, available inputs can compare equal.
#
# Threat model:
# Trust local Git, repository configuration and this installation. Treat all
# metadata and committed text as data. The project must verify run claims,
# including the completeness of the selected inputs and the evidence itself.
set -eu
scripts="$(CDPATH='' cd -P "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
exec python3 -IB -X utf8 - "$scripts" "$@" <<'PY'
import argparse
from datetime import datetime
from functools import cache
import json
import os
import re
import signal
import sys
import time

sys.path.insert(0, sys.argv.pop(1))
import record_signals as records

CONTEXT = ("tool", "config", "environment", "selection", "seed")
LIMIT = 256 * 1024


def require(condition, message):
    if not condition:
        raise ValueError(message)


def unique(pairs):
    result = {}
    for key, value in pairs:
        require(key not in result, "duplicate JSON key")
        result[key] = value
    return result


def fields(obj, keys):
    require(type(obj) is dict and obj.keys() == set(keys), "unexpected or missing fields")


def text(value):
    require(isinstance(value, str) and 0 < len(value) <= 512 and value.strip()
            and value.isprintable(), "expected short nonempty text")
    return value


def revision(value):
    require(re.fullmatch(records.OID, text(value).encode()) and value.strip("0"),
            "expected a full nonzero commit ID")


def inputs(obj):
    if obj is None:
        return
    fields(obj, (*CONTEXT, "paths", "complete"))
    require(type(obj["complete"]) is bool, "expected boolean complete")
    for key in CONTEXT:
        if obj[key] is not None:
            text(obj[key])
    paths = obj["paths"]
    require(type(paths) is list and len(paths) <= 64, "expected up to 64 paths")
    for path in paths:
        require(not {"", ".", ".."}.intersection(text(path).split("/")),
                "expected a repository-relative file")
    require(len(paths) == len(set(paths)), "duplicate path")


def metadata(path, change, head):
    if path is None:
        return []
    with open(path, "rb") as stream:
        raw = stream.read(LIMIT + 1)
    require(len(raw) <= LIMIT, "metadata exceeds 256 KiB")
    require(raw.endswith(b"\n") and b"\r" not in raw, "expected LF-terminated metadata")
    obj = json.loads(raw.decode("utf-8"), object_pairs_hook=unique)
    fields(obj, ("version", "change", "head", "checks"))
    require(type(obj["version"]) is int and obj["version"] == 1
            and (obj["change"], obj["head"]) == (change, head), "wrong version, change or candidate")
    checks = obj["checks"]
    require(type(checks) is list and len(checks) <= 128, "expected up to 128 checks")
    seen = set()
    comparisons = 0
    for check in checks:
        fields(check, ("id", "item", "kind", "inputs", "runs"))
        require(text(check["id"]) not in seen, "duplicate check")
        seen.add(check["id"])
        require(re.fullmatch(r"A[1-9][0-9]*", text(check["item"])), "invalid acceptance item")
        text(check["kind"])
        inputs(check["inputs"])
        require(type(check["runs"]) is list, "expected runs")
        for run in check["runs"]:
            fields(run, ("head", "inputs", "result", "executed", "skipped", "observed", "source"))
            revision(run["head"])
            inputs(run["inputs"])
            comparisons += sum(len(x["paths"]) for x in (run["inputs"], check["inputs"]) if x)
            require(comparisons <= 1024, "too many declared paths across comparisons")
            require(run["result"] in ("pass", "fail", "interrupted", "unknown"), "invalid result")
            for key in ("executed", "skipped"):
                require(type(run[key]) is int and run[key] >= 0, "invalid count")
            stamp = text(run["observed"])
            require(re.fullmatch(r"[0-9]{4}-[0-9]{2}-[0-9]{2}T[0-9]{2}:[0-9]{2}:[0-9]{2}Z", stamp),
                    "expected UTC observation time")
            datetime.fromisoformat(stamp)
            text(run["source"])
    return checks


def git(*args, cap=128):
    return records.read_git(".", args, env=env, cap=cap, deadline=deadline)


@cache
def entry(head, path):
    """Compare object IDs and modes. A missing blob, link or directory is unknown."""
    try:
        raw = git("ls-tree", "--full-tree", "-z", head, "--", path, cap=4096)
        info, sep, name = raw.partition(b"\t")
        if sep and name == path.encode() + b"\0" and re.fullmatch(rb"100(?:644|755) blob " + records.OID, info):
            oid = info.split()[-1].decode()
            if git("cat-file", "-t", oid) == b"blob\n":
                return info
    except ValueError:
        pass
    return None


def table(data):
    require(data.endswith(b"\n") and b"\0" not in data and b"\r" not in data
            and data.count(b"`") <= records.MAX_BACKTICKS,
            "unsupported record")
    lines = data.decode("utf-8-sig").split("\n")
    findings = []
    rows = {}
    headings = 0
    previous_row = None
    separator = False
    for number, line, section, level, title in records.record_lines(lines, findings):
        if section != "Acceptance":
            continue
        if level == 2:
            headings += 1
            continue
        if not line.strip().startswith("|"):
            require(not re.match(r"\s*A[0-9]+\s*\|", line), "ambiguous acceptance")
            continue
        # Use physical lines: the record reader skips comments and code blocks.
        # A detached row could be a historical example below the live table.
        require(previous_row is None or number == previous_row + 1, "disconnected acceptance row")
        cells = [cell.strip() for cell in line.strip()[1:-1].split("|")]
        require(line.rstrip().endswith("|") and len(cells) == 5, "invalid acceptance row")
        if previous_row is None:
            require(cells == ["Item", "Proves", "Check", "Attempts", "Result"], "unsupported table")
        elif not separator:
            require(all(re.fullmatch(":?-+:?", x) for x in cells), "invalid table separator")
            separator = True
        else:
            item, proves, check, attempts, result = cells
            require(re.fullmatch(r"A[1-9][0-9]*", item) and item not in rows and proves and check
                    and re.fullmatch("[0-9]+", attempts)
                    and result in ("NOT_RUN", "PASS", "FAIL", "BLOCKED", "NOT_APPLICABLE"),
                    "ambiguous acceptance")
            rows[item] = dict(line=number, item=item, proves=proves, check=check, attempts=attempts, result=result)
        previous_row = number
    require(not findings and headings == 1 and rows, "missing or ambiguous acceptance")
    return rows


@cache
def acceptance(head):
    try:
        require(git("cat-file", "-t", head) == b"commit\n", "missing commit")
        info = entry(head, record)
        require(info, "missing file")
        return table(git("cat-file", "blob", info.split()[-1].decode(), cap=records.MAX_RECORD_BYTES))
    except ValueError:
        return None


def compare(check, run, head):
    old = run["head"]
    item = check["item"]
    gaps, changes = [], []
    before, after = [(acceptance(rev) or {}).get(item) for rev in (old, head)]
    if not before or not after:
        gaps.append("restore both commits and check the acceptance item")
    elif any(before[k] != after[k] for k in ("proves", "check")):
        changes.append("acceptance")
    a, b = run["inputs"], check["inputs"]
    if not a or not b or not all(x["complete"] and x["paths"] for x in (a, b)):
        gaps.append("declare complete inputs and selection")
    if a and b:
        for key in CONTEXT:
            if None in (a[key], b[key]):
                gaps.append("supply " + key)
            elif a[key] != b[key]:
                changes.append(key)
        for path in sorted(set(a["paths"]) | set(b["paths"])):
            previous = entry(old, path) if path in a["paths"] else None
            current = entry(head, path) if path in b["paths"] else None
            if (path in a["paths"] and not previous) or (path in b["paths"] and not current):
                gaps.append("restore file:" + path)
            elif previous != current:
                changes.append("path:" + path)
    freshness = "unknown" if gaps else "changed" if changes else "current" if old == head else "unchanged"
    outcome = run["result"]
    if outcome == "pass":
        if not run["executed"]:
            outcome = "all-skipped" if run["skipped"] else "empty"
        elif run["skipped"]:
            outcome = "partial"
    if outcome == "fail":
        action = "investigate"
    elif gaps:
        action = "resolve"
    elif outcome != "pass" or changes:
        action = "repeat"
    else:
        action = "inspect" if old == head else "inspect-prior"
    return dict(run, freshness=freshness, reasons=gaps + changes, outcome=outcome, action=action)


def cancelled(signum, frame):
    raise SystemExit(128 + signum)


signal.signal(signal.SIGTERM, cancelled)
signal.signal(signal.SIGINT, cancelled)
parser = argparse.ArgumentParser(description="Compare declared acceptance inputs offline; grants no authority.")
parser.add_argument("change")
parser.add_argument("head")
parser.add_argument("metadata", nargs="?")
args = parser.parse_args()
env = {k: v for k, v in os.environ.items() if not k.startswith("GIT_")}
env.update(LC_ALL="C", GIT_NO_REPLACE_OBJECTS="1", GIT_NO_LAZY_FETCH="1", GIT_ALLOW_PROTOCOL="",
           GIT_GRAFT_FILE=os.devnull, GIT_TERMINAL_PROMPT="0", GIT_LITERAL_PATHSPECS="1")
try:
    require(records.CHANGE_ID.fullmatch(args.change), "invalid change ID")
    revision(args.head)
    checks = metadata(args.metadata, args.change, args.head)
    record = f"specs/changes/{args.change}.md"
    deadline = time.monotonic() + records.GIT_SECONDS
    rows = acceptance(args.head)
    for check in checks:
        if not check["runs"]:
            check["action"] = "collect"
        check["runs"] = [compare(check, run, args.head) for run in check["runs"]]
    mapped = {check["item"] for check in checks}
    report = dict(version=1, authority="none", change=args.change, head=args.head, record=record,
                  acceptance=list(rows.values()) if rows else None, checks=checks,
                  unmapped=[item for item in rows if item not in mapped] if rows else None,
                  problems=[] if rows else ["restore candidate history and check the acceptance table"])
    print(json.dumps(report, sort_keys=True, separators=(",", ":")))
except (ValueError, OSError, RecursionError) as exc:
    parser.error(str(exc))
PY
