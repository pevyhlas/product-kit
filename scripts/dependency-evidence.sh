#!/usr/bin/env bash
# Invariants:
# Read only the three supplied metadata files. Never execute a recipe, follow a
# locator or grant approval. Missing scope cannot establish unchanged inputs.
#
# Threat model:
# The consumer selects a trusted dependency list and local files. Their contents
# are data. The caller verifies the measurements, their origin and completeness.
set -eu
exec python3 -IB -X utf8 - "$@" <<'PY'
import argparse
import hashlib
import json
from pathlib import Path
import re
import sys

FIELDS = ("producer", "revision", "package_sha256", "recipe", "tool", "platform",
          "output", "output_sha256", "installed", "installed_sha256", "transform")
TRANSFORM = ("recipe", "input_sha256", "output_sha256")


def require(condition, message):
    if not condition:
        raise ValueError(message)


def unique(pairs):
    result = {}
    for key, value in pairs:
        require(key not in result, "duplicate JSON key")
        result[key] = value
    return result


def read(path):
    require(path.is_file() and not path.is_symlink(), "expected a regular file")
    with path.open("rb") as stream:
        raw = stream.read(1024 * 1024 + 1)
    require(len(raw) <= 1024 * 1024 and raw.endswith(b"\n") and b"\r" not in raw,
            "expected LF-terminated JSON up to 1 MiB")
    return json.loads(raw.decode("utf-8"), object_pairs_hook=unique), hashlib.sha256(raw).hexdigest()


def identifier(value):
    require(isinstance(value, str) and re.fullmatch(r"[a-zA-Z0-9][a-zA-Z0-9_.:-]{0,127}", value)
            and value.lower() != "unknown", "invalid identifier")
    return value


def policy(data):
    require(type(data) is dict and data.keys() == {"scope", "checks"}, "invalid dependency list")
    identifier(data["scope"])
    checks = data["checks"]
    require(type(checks) is dict and checks, "expected a nonempty check inventory")
    for name, ids in checks.items():
        identifier(name)
        if ids is not None:
            require(type(ids) is list and len({identifier(key) for key in ids}) == len(ids),
                    "expected unique artifact IDs or null")
    return checks


def identity(row, fields):
    require(type(row) is dict and row.keys() <= set(fields), "invalid artifact or transformation")
    result = {}
    for key in fields:
        value = row.get(key)
        if value is None or (isinstance(value, str) and value.lower() == "unknown"):
            result[key] = None
            continue
        if key == "transform" and value != "copy":
            result[key] = identity(value, TRANSFORM)
            continue
        require(isinstance(value, str) and 0 < len(value) <= 512 and value.isprintable()
                and value.strip() == value, "invalid " + key)
        if key.endswith("_sha256"):
            require(re.fullmatch(r"[0-9a-f]{64}", value), "invalid " + key)
        if key == "revision":
            require(re.fullmatch(r"[0-9a-f]{40}(?:[0-9a-f]{24})?", value), "expected a full revision")
        result[key] = value
    return result


def snapshot(data, expected, side, gaps):
    require(type(data) is dict and data.keys() <= {"scope", "dependencies_sha256", "artifacts"},
            "invalid snapshot")
    for key, value in expected.items():
        if data.get(key) != value:
            gaps.append(side + ":" + key)
    rows = data.get("artifacts", {})
    require(type(rows) is dict, "expected an artifact map")
    return {identifier(name): identity(row, FIELDS) if row is not None else None
            for name, row in rows.items()}


def inspect(row):
    if row is None:
        return ["absent"]
    gaps = [key for key, value in row.items() if value is None]
    transform = row["transform"]
    source, installed = row["output_sha256"], row["installed_sha256"]
    if transform == "copy":
        if source and installed and source != installed:
            gaps.append("copy-mismatch")
    elif transform:
        gaps.extend("transform." + k for k, v in transform.items() if v is None)
        for stage, digest in (("input", source), ("output", installed)):
            claim = transform[stage + "_sha256"]
            if digest and claim and digest != claim:
                gaps.append("transform-" + stage + "-mismatch")
    return gaps


def compare(observed, candidate):
    gaps = [side + ":" + reason for side, row in (("observed", observed), ("candidate", candidate))
            for reason in inspect(row)]
    changed = []
    if observed and candidate:
        for key in FIELDS:
            a, b = observed[key], candidate[key]
            if isinstance(a, dict) and isinstance(b, dict):
                if any(a[k] and b[k] and a[k] != b[k] for k in TRANSFORM):
                    changed.append(key)
            elif a and b and a != b:
                changed.append(key)
    return dict(observed=observed, candidate=candidate, changed=changed, gaps=gaps)


def main():
    parser = argparse.ArgumentParser(description="Compare declared artifact evidence offline.")
    for key in ("dependencies", "observed", "candidate"):
        parser.add_argument(key, type=Path)
    args = parser.parse_args()
    require(sys.version_info >= (3, 11), "requires Python 3.11+")
    data, pin = read(args.dependencies)
    checks = policy(data)
    expected = dict(scope=data["scope"], dependencies_sha256=pin)
    gaps = []
    old = snapshot(read(args.observed)[0], expected, "observed", gaps)
    new = snapshot(read(args.candidate)[0], expected, "candidate", gaps)
    needed = {key for ids in checks.values() for key in ids or []}
    artifacts = {key: compare(old.get(key), new.get(key)) for key in sorted(needed)}
    decisions = {}
    for name, ids in checks.items():
        affected = sorted(key for key in ids or [] if artifacts[key]["changed"])
        unresolved = sorted(key for key in ids or [] if artifacts[key]["gaps"])
        if gaps or ids is None:
            state = "unknown"
        elif affected:
            state = "refresh"
        elif unresolved:
            state = "unknown"
        else:
            state = "unchanged" if ids else "independent"
        decisions[name] = dict(state=state, dependencies=ids, affected=affected, unresolved=unresolved)
    print(json.dumps(dict(authority="none", **expected, gaps=gaps, artifacts=artifacts, checks=decisions),
                     sort_keys=True, separators=(",", ":")))
    return int(any(row["state"] in {"unknown", "refresh"} for row in decisions.values()))


try:
    sys.exit(main())
except (OSError, ValueError, RecursionError) as error:
    print(f"dependency-evidence: {error}", file=sys.stderr)
    sys.exit(2)
PY
