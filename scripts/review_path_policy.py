"""Trusted path floors and review lens obligations, independent of the code host."""

import json
from pathlib import Path
import re
import sys


if __name__ == "__main__":
    # The installed entry point runs with Python's isolated module search path.
    sys.path.insert(0, str(Path(__file__).resolve().parent))
from review_check_map import changed_paths, glob_matches, unique_object
if __name__ == "__main__":
    sys.path.pop(0)


TIERS = ("T0", "T1", "T2", "T3")
KEY = "review-path-policy"
CONFIG = ".prdkit/memory/config.md"
LENS = re.compile(r"[a-z0-9][a-z0-9_.-]*")


class PolicyError(ValueError):
    def __init__(self, entry, reason):
        super().__init__(reason)
        self.entry = entry


def require(condition, entry, reason):
    if not condition:
        raise PolicyError(entry, reason)


def validate_glob(pattern, entry="glob"):
    require(isinstance(pattern, str) and pattern.isprintable() and pattern
            and not pattern.startswith("!") and not any(c in pattern for c in "\\[]"),
            entry, f"invalid repository-relative glob {pattern!r}")
    parts = pattern.split("/")
    require(all(p not in {"", ".", ".."} and ("**" not in p or p == "**") for p in parts)
            and ("**", "**") not in zip(parts, parts[1:]),
            entry, f"invalid repository-relative glob {pattern!r}")
    return pattern


class ObjectPairs(list):
    """Keep member locations until duplicate keys have been checked."""


def json_members(value, entry):
    if isinstance(value, ObjectPairs):
        result = {}
        for key, child in value:
            require(key not in result, entry, f"duplicate JSON key {key!r}")
            child_entry = f"{entry}.{key}" if entry else key
            result[key] = json_members(child, child_entry)
        return result
    if isinstance(value, list):
        return [json_members(child, f"{entry}[{i}]") for i, child in enumerate(value)]
    return value


def names(value, entry):
    require(isinstance(value, list) and value, entry, "expected a nonempty array of lens names")
    seen = set()
    for i, lens in enumerate(value):
        require(isinstance(lens, str) and LENS.fullmatch(lens), f"{entry}[{i}]", f"invalid lens {lens!r}")
        require(lens not in seen, f"{entry}[{i}]", f"repeated lens {lens!r}")
        seen.add(lens)
    return value


def invalid_constant(value):
    raise PolicyError("", f"invalid JSON constant {value}")


def parse_policy(raw):
    """Return validated path rules in configuration order and optional tier requirements."""
    require(b"\r" not in raw and b"\n" not in raw, "", "expected one line of JSON")
    try:
        policy = json_members(json.loads(raw.decode("utf-8"), object_pairs_hook=ObjectPairs,
                                         parse_constant=invalid_constant), "")
    except PolicyError:
        raise
    except (ValueError, RecursionError) as exc:
        raise PolicyError("", f"expected a one-line UTF-8 JSON object: {exc}") from exc
    require(isinstance(policy, dict), "", "expected a JSON object")
    unknown = policy.keys() - {"paths", "tiers"}
    require(not unknown, "", f"unknown member {min(unknown, default='')!r}")
    paths = policy.get("paths")
    require(isinstance(paths, list) and paths, "paths", "expected a nonempty array")
    seen = set()
    for i, row in enumerate(paths):
        entry = f"paths[{i}]"
        require(isinstance(row, dict), entry, "expected an object")
        unknown = row.keys() - {"glob", "min_tier", "require"}
        require(not unknown, entry, f"unknown member {min(unknown, default='')!r}")
        glob = validate_glob(row.get("glob"), f"{entry}.glob")
        require(glob not in seen, f"{entry}.glob", f"duplicate glob {glob!r}")
        seen.add(glob)
        require("min_tier" in row or "require" in row, entry, "expected min_tier or require")
        if "min_tier" in row:
            require(row["min_tier"] in TIERS, f"{entry}.min_tier", f"invalid tier {row['min_tier']!r}")
        if "require" in row:
            names(row["require"], f"{entry}.require")
    require(any("min_tier" in row for row in paths), "paths", "expected at least one floor-bearing row")
    tiers = policy.get("tiers", {})
    if "tiers" in policy:
        require(isinstance(tiers, dict) and tiers, "tiers", "expected a nonempty object")
    for tier, value in tiers.items():
        require(tier in TIERS, "tiers", f"invalid tier {tier!r}")
        names(value, f"tiers.{tier}")
    return paths, tiers


def visible(text):
    return "".join(char if char.isprintable() else ascii(char)[1:-1] for char in text)


def path_evidence(raw, path):
    if any("\udc80" <= char <= "\udcff" for char in path):
        return dict(path=visible(path), path_bytes_hex=raw.hex())
    return dict(path=path)


def reason_text(reason):
    kind = reason["kind"]
    if kind == "path":
        return f'path {json.dumps(visible(reason["path"]), ensure_ascii=False)} matched {json.dumps(reason["glob"], ensure_ascii=False)}'
    if kind == "tier":
        return f'effective tier {reason["tier"]}'
    if kind == "builtin-tier":
        return f'{reason["tier"]} requires design when review-lenses is in use'
    return visible(reason["detail"])


def add_error(report, code, entry, message, **evidence):
    report["errors"].append(dict(code=code, entry=entry, message=visible(message), **evidence))


def binding_errors(paths, tiers, mapping, line, report):
    requirements = [(f"paths[{i}].require", row.get("require", [])) for i, row in enumerate(paths)]
    requirements += [(f"tiers.{tier}", lenses) for tier, lenses in tiers.items()]
    for entry, lenses in requirements:
        for i, lens in enumerate(lenses):
            if lens not in mapping:
                loc = f"{entry}[{i}]"
                add_error(report, "unmapped-lens", loc,
                          f"{CONFIG} line {line}: {loc}: lens {lens!r} has no eligible review-lenses mapping")


def evaluate(paths, tiers, inventory, declared, legacy_floor, legacy_source, mapping, line, report):
    floor = legacy_floor or "T0"
    sources = [legacy_source] if legacy_floor else []
    reasons = {}
    rules = sorted(paths, key=lambda rule: rule["glob"])
    for raw in inventory:
        path = raw.decode("utf-8", "surrogateescape")
        evidence = path_evidence(raw, path)
        covered = False
        for row in rules:
            if not glob_matches(row["glob"], path):
                continue
            reason = dict(kind="path", glob=row["glob"], **evidence)
            if "min_tier" in row:
                covered = True
                tier = row["min_tier"]
                if tier > floor:
                    floor, sources = tier, []
                if tier == floor:
                    sources.append(reason)
            for lens in row.get("require", []):
                reasons.setdefault(lens, []).append((row["glob"], raw, reason))
        if not covered:
            shown = json.dumps(visible(evidence["path"]), ensure_ascii=False)
            add_error(report, "uncovered-path", "paths",
                      f"{CONFIG} line {line}: paths: {shown} must match a floor-bearing row", **evidence)
    if report["errors"]:
        report["status"] = "invalid"
        return
    effective = max(declared, floor)
    report.update(status="evaluated", floor=dict(tier=floor, sources=sources), effective_tier=effective)
    required = {lens: [reason for _, _, reason in sorted(rows)] for lens, rows in reasons.items()}
    for lens in tiers.get(effective, []):
        required.setdefault(lens, []).append(dict(kind="tier", tier=effective))
    if effective == "T3" and mapping:
        required.setdefault("design", []).insert(0, dict(kind="builtin-tier", tier="T3"))
        if "design" not in mapping:
            report["status"] = "invalid"
            add_error(report, "unmapped-lens", "review-lenses",
                      f"{CONFIG} line {line}: T3 requires a review-lenses mapping for design")
    report["required_lenses"] = [
        dict(lens=lens, reasons=rows, state="not-checked", approval=None)
        for lens, rows in sorted(required.items())
    ]


def issuer_policy(host, work, state):
    if host == "none":
        return dict(state="not-applicable", entries=[])
    if state != "read":
        return dict(state="not-checked", entries=[])
    entries = [dict(zip(("key", "state"), line.split("\t"), strict=True))
               for line in (work / "path-issuers").read_text().splitlines()]
    if any(row["state"] in {"invalid", "duplicate"} for row in entries):
        state = "invalid"
    else:
        state = "missing" if entries else "configured"
    return dict(state=state, entries=entries)


def obligations(root, target, start, head, declared, floor, floor_kind, floor_detail, host, work,
                line, mapping_state, issuer_state, legacy_known):
    report = dict(status="unavailable", declared_tier=declared or None, effective_tier=None, floor=None,
                  required_lenses=[], issuer_policy=issuer_policy(host, work, issuer_state),
                  warnings=[], errors=[])
    mapping = {}
    try:
        paths, tiers = parse_policy((work / "path-value").read_bytes())
    except PolicyError as exc:
        report["status"] = "invalid"
        entry = visible(exc.entry or KEY)
        add_error(report, "invalid-policy", entry, f"{CONFIG} line {line}: {entry}: {exc}")
        return report, mapping
    if mapping_state != "valid":
        report["status"] = mapping_state
        detail = visible((work / "path-mapping-error").read_bytes().decode("utf-8", "surrogateescape").rstrip("\n"))
        add_error(report, "lens-mapping", "review-lenses", f"{CONFIG} line {line}: {detail}")
        return report, mapping
    lenses = (work / "path-mapping").read_text().strip()
    for entry in lenses.split(",") if lenses else []:
        lens, ids = entry.split("=")
        mapping[lens] = ids.split("|")
    binding_errors(paths, tiers, mapping, line, report)
    if report["errors"]:
        report["status"] = "invalid"
        return report, mapping
    try:
        inventory = changed_paths(root, start if target else "", head, context="review-path-policy")
    except (ValueError, OSError) as exc:
        add_error(report, "unavailable-range", "paths", f"{CONFIG} line {line}: {exc}")
        return report, mapping
    if legacy_known != "true" or declared not in TIERS:
        add_error(report, "unavailable-tier", "tier",
                  f"{CONFIG} line {line}: cannot determine the declared tier and legacy floor")
        return report, mapping
    floor_detail = floor_detail.encode("utf-8", "surrogateescape").decode("utf-8", "backslashreplace")
    evaluate(paths, tiers, inventory, declared, floor, dict(kind=floor_kind, detail=floor_detail),
             mapping, line, report)
    return report, mapping


def load_json(path):
    return json.loads(path.read_text(encoding="utf-8"), object_pairs_hook=unique_object)


def write_json(path, value):
    path.write_text(json.dumps(value, separators=(",", ":"), ensure_ascii=True) + "\n", encoding="ascii")


def write_lines(path, lines):
    path.write_text("".join(line + "\n" for line in lines), encoding="utf-8")


def render(report, mapping, replay, host, head, legacy_warning, work):
    problems = [error["message"] for error in report["errors"]]
    issuer = report["issuer_policy"]
    if issuer["entries"]:
        entries = ", ".join(f"{row['key']} ({row['state']})" for row in issuer["entries"])
        problems.append(f"{issuer['state'].capitalize()} issuer policy: {entries} in trusted {CONFIG}")
    text = []
    if report["floor"] is not None:
        floor = report["floor"]
        details = "; ".join(reason_text(reason) for reason in floor["sources"])
        trail = f" — {details}" if details else ""
        effective = report["effective_tier"]
        text.append(f"Review path policy: floor {floor['tier']}; effective tier {effective}{trail}")
        if (host == "none" and effective > report["declared_tier"]
                and all(reason["kind"] == "path" for reason in floor["sources"])):
            report["warnings"].append(f"Review path policy raises {report['declared_tier']} to {effective}{trail}.")
    for row in report["required_lenses"]:
        lens = row["lens"]
        exact = any(reason["kind"] != "builtin-tier" for reason in row["reasons"])
        why = "; ".join(map(reason_text, row["reasons"]))
        if replay is not None and report["status"] == "evaluated":
            matches = [approval for approval in replay if str(approval["reviewer"]) in mapping[lens] and
                       (not exact or (approval["kind"] == "exact-head" and approval["given_on"] == head))]
            if matches:
                row.update(state="satisfied", approval=min(matches, key=lambda approval: approval["reviewer"]))
            else:
                row["state"] = "missing"
                on = f"on {head}" if exact else f"counting at {head}"
                problems.append(f"Missing required lens {lens}: {why}; needs a mapped independent APPROVED review {on}")
        if host == "none":
            report["warnings"].append(f"Required lens {lens} was not host-verified: {why}.")
        elif row["state"] != "missing":
            text.append(f"Required lens {lens}: {row['state']} — {why}")
    write_json(work / "path-policy.json", report)
    write_json(work / "path-policy-warnings.json", ([legacy_warning] if legacy_warning else []) + report["warnings"])
    write_lines(work / "path-policy-problems", problems)
    write_lines(work / "path-policy-text", text)
    write_lines(work / "path-policy-warnings", report["warnings"])


def main(action, directory, *args):
    work = Path(directory)
    if action == "evaluate":
        report, mapping = obligations(*args[:9], work, *args[9:])
        write_json(work / "path-obligations", [report, mapping])
        write_lines(work / "path-tier", [f'{report["effective_tier"] or "unknown"} {report["status"]}'])
    elif action == "render":
        host, head, authority, warning = args
        report, mapping = load_json(work / "path-obligations")
        replay = load_json(work / "path-replay") if authority == "host" else None
        render(report, mapping, replay, host, head, warning, work)
    else:
        raise ValueError(f"Unknown action {action!r}")


if __name__ == "__main__":
    if sys.version_info < (3, 11):
        sys.exit("Review path policy requires Python 3.11 or newer")
    try:
        main(*sys.argv[1:])
    except (OSError, ValueError, RecursionError) as exc:
        sys.exit(visible(str(exc)))
