#!/usr/bin/env python3
"""Verify the independently bound spec for a Product-Kit topology."""

import importlib.util
import json
import os
import re
import shutil
import sys
from pathlib import Path

# Isolated Python deliberately excludes the script directory from sys.path.
HERE = Path(__file__).resolve().parent
spec = importlib.util.spec_from_file_location("multi_repo_github", HERE / "multi_repo_github.py")
transport = importlib.util.module_from_spec(spec)
spec.loader.exec_module(transport)

Github = transport.GitHub
Unavailable = transport.Unavailable
bounded = transport.bounded
text = transport.text
safe_path = transport.safe_path
SEP = "\x1f"
MANIFEST = ".prdkit/.manifest"
SUMMARIES = ("specs/product.md", "specs/architecture.md")
L01 = (*SUMMARIES, "specs/product", "specs/architecture", "specs/decisions", "specs/design.md", "specs/SPEC.md")
PARTS = "specs/parts"
LOCATOR = re.compile(r"`(specs/parts/[A-Za-z0-9][A-Za-z0-9._-]*\.md)`")
COMPONENT = re.compile(rf"{PARTS}/[^/]+/[^/]+\.md")
DIVIDER = re.compile(r":?-{1,}:?")
SLUG = re.compile(r"[A-Za-z0-9](?:[A-Za-z0-9-]{0,37}[A-Za-z0-9])?/[A-Za-z0-9._-]{1,100}")


def slug(value):
    return bool(SLUG.fullmatch(value)) and value.split("/")[1].lower() not in {".", ".."} and not value.lower().endswith(".git")


def beneath(path, prefixes, *, fold=False):
    if fold:
        path, prefixes = path.lower(), [prefix.lower() for prefix in prefixes]
    return any(path == prefix or path.startswith(prefix + "/") for prefix in prefixes)


def nul_records(raw):
    if raw and not raw.endswith(b"\0"):
        raise Unavailable("Incomplete local Git inventory.")
    return raw.decode("utf-8").split("\0")[:-1]


def portable(code, *args, cap=transport.SPEC_BYTES):
    env = transport.local_env()
    env.pop("BASH_ENV", None)
    env.pop("ENV", None)
    return bounded(
        ["bash", "--noprofile", "--norc", "-euc", code, "_", str(HERE), *map(str, args)],
        env=env, cap=cap,
    )


def canon_paths(work, inventory):
    payload = "".join(path + "\n" for path in sorted(inventory) if beneath(path, L01))
    path_list = write_file(work, "canon-paths", payload.encode("utf-8"))
    raw = portable(
        'source "$1/spec-lib.sh"; while IFS= read -r path; do '
        'if [ "$path" = specs/design.md ] || spec_file_path "$path"; then printf "%s\\n" "$path"; fi; done < "$2"',
        path_list,
    )
    return raw.decode("utf-8").split("\n")[:-1]


def write_file(root, path, data):
    destination = root / path
    destination.parent.mkdir(mode=0o700, parents=True, exist_ok=True)
    destination.write_bytes(data)
    return destination


class Local:
    def __init__(self, repo, budget):
        self.repo = repo
        self.trees = {}
        self.blobs = {}
        self.budget = budget

    def git(self, *args, cap=transport.SPEC_BYTES):
        env = transport.local_env()
        env.update(GIT_NO_REPLACE_OBJECTS="1", GIT_NO_LAZY_FETCH="1", GIT_ALLOW_PROTOCOL="")
        return bounded(["git", "-C", self.repo, *args], env=env, cap=cap)

    def tree(self, rev):
        if rev not in self.trees:
            paths = {}
            for entry in nul_records(self.git("ls-tree", "-r", "-t", "-z", rev, "--", "specs")):
                meta, path = entry.split("\t", 1)
                mode, kind, oid = meta.split(" ")
                if not safe_path(path) or path in paths:
                    raise Unavailable("Unsafe or duplicate path in local spec inventory.")
                paths[path] = (mode, kind, oid)
            for path in ("specs", PARTS):
                if path in paths and paths[path][:2] != ("040000", "tree"):
                    raise Unavailable(f"Unsafe spec directory: {path}.")
            self.trees[rev] = paths
        return self.trees[rev]

    def blob(self, rev, path):
        entry = self.tree(rev).get(path)
        if not entry or entry[0] not in transport.REGULAR or entry[1] != "blob":
            raise Unavailable(f"Missing or unsafe required local file: {path}.")
        key = entry[2]
        if key not in self.blobs:
            data = self.git("cat-file", "blob", key, cap=self.budget.remaining)
            text(data)
            self.budget.charge(len(data))
            self.blobs[key] = data
        return self.blobs[key]

    def changed(self, start, head):
        return nul_records(self.git("diff", "--name-only", "--no-renames", "--no-ext-diff",
                                    "--no-textconv", "--ignore-submodules=none", "-z", start, head, "--"))

    def repository(self):
        try:
            url = self.git("config", "--local", "--get", "remote.origin.url").decode("utf-8").rstrip("\n")
        except Unavailable:
            return ""
        match = re.fullmatch(r"(?:https://github\.com/|git@github\.com:|ssh://git@github\.com/)([^/]+/[^/]+)", url)
        name = match[1].removesuffix(".git") if match else ""
        return name if slug(name) else ""


def root_manifest(work, data):
    path = write_file(work, "remote-manifest", data)
    result = portable(
        'source "$1/common.sh"; source "$1/manifest-host-lib.sh"; '
        'host="$(install_manifest_host "$2")"; [ "$host" = github ]; install_manifest_spec_root "$2" "$host"',
        path,
    )
    if result != b"self\n":
        raise Unavailable("The configured root must commit spec-root: self and select GitHub.")


def table(material, receiving, root):
    raw = portable('source "$1/spec-lib.sh"; spec_parts_projection "$2"', material / SUMMARIES[1])
    header = None
    have_divider = False
    sections = 0
    parts = {}
    locators = set()
    projection = []
    for row in raw.decode("utf-8").split("\n")[:-1]:
        kind, line, *data = row.split(SEP)
        where = f"specs/architecture.md:{line}"
        if kind == "section":
            sections += 1
            continue
        if len(data) < 4 or data[2] or data[-1]:
            raise Unavailable(f"{where}: malformed parts-table row.")
        candidate, part, _, *cells, _end = data
        if kind == "header":
            folded = [cell.lower() for cell in cells]
            if header is not None or any(folded.count(name) != 1 for name in ("repository", "spec")):
                raise Unavailable(f"{where}: expected one Repository and one Spec column in one parts table.")
            if "" in folded or len(set(folded)) != len(folded):
                raise Unavailable(f"{where}: missing or duplicate column name.")
            header = folded
            owner_column, file_column = (header.index(name) for name in ("repository", "spec"))
            continue
        if kind != "row" or header is None or len(cells) != len(header):
            raise Unavailable(f"{where}: ambiguous parts table or wrong cell count.")
        if not have_divider:
            if not all(DIVIDER.fullmatch(cell) for cell in cells):
                raise Unavailable(f"{where}: missing parts-table divider.")
            have_divider = True
            continue
        if not part or part in parts:
            raise Unavailable(f"{where}: malformed, over-depth or duplicate part ID {candidate}.")
        owner = cells[owner_column]
        locator = LOCATOR.fullmatch(cells[file_column])
        if not slug(owner) or not locator:
            raise Unavailable(f"{where}: expected a bare Repository and a backtick-delimited Spec locator.")
        path = locator[1]
        key = (owner.lower(), path.lower())
        if key in locators:
            raise Unavailable(f"{where}: duplicate part ownership locator.")
        locators.add(key)
        parts[part] = (owner, path)
        values = (cell for idx, cell in enumerate(cells) if idx not in {owner_column, file_column})
        projection.append(part + SEP + " | ".join(values) + "\n")
    if sections != 1 or not have_divider:
        raise Unavailable("Expected exactly one parts table under ## Parts.")
    if receiving and receiving.lower() != root.lower() and not any(owner.lower() == receiving.lower() for owner, _ in parts.values()):
        raise Unavailable(f"{receiving}: repository is not registered in the root parts table.")
    write_file(material, "checked-parts", "".join(projection).encode("utf-8"))
    return parts


def bounds(material, record, change):
    resolved = material / "resolved"
    if record:
        with open(record, "rb") as source:
            data = source.read(transport.SPEC_BYTES + 1)
        if len(data) > transport.SPEC_BYTES:
            raise Unavailable("Change record byte budget exceeded.")
        text(data)
    output = portable(
        'source "$1/bounds.sh"; bounds_for_root "$2" "$3" false "" "$4" "$2/checked-parts" "$2/resolved"',
        material, change, record,
    )
    lines = text(resolved.read_bytes()).split("\n")
    if len(lines) != 4:
        raise Unavailable("Incomplete checked scope from bounds reader.")
    unknown = set(lines[1].split())
    journeys = {item for item in lines[2].split() if item.startswith("J-")}
    if journeys:
        rows = portable('source "$1/spec-lib.sh"; spec_items "$2"', material).decode("utf-8").splitlines()
        unknown.update(journeys - {row.split(SEP)[0] for row in rows})
    return lines[0].split(), unknown, output


def headers(directory, path, data):
    write_file(directory, path, data)
    raw = portable('source "$1/spec-lib.sh"; spec_part_headings "$2"', directory)
    rows = [row.split(SEP) for row in text(raw).split("\n")[:-1]]
    for file, part, parent, line, problem in rows:
        if file != path:
            continue
        if problem or not part:
            raise Unavailable(f"{path}:{line}: {problem or 'missing part heading'}.")
        return part, parent, SEP.join([file, part, parent, line, problem])
    raise Unavailable(f"{path}: missing checked part header.")


def local_part_paths(tree):
    return [
        path for path in tree
        if beneath(path, [PARTS]) and not any(piece.startswith(".") for piece in path.split("/"))
        and (path.count("/") == 2 and path.endswith(".md") or COMPONENT.fullmatch(path))
    ]


def graph(work, parts, needed, receiving, local, revision, api):
    seen = set()
    read_headers = []
    pending = sorted(needed, reverse=True)
    while pending:
        part = pending.pop()
        if part in seen:
            continue
        if part not in parts:
            raise Unavailable(f"Unknown part or parent {part}.")
        seen.add(part)
        owner, path = parts[part]
        if owner.lower() == receiving.lower():
            data = local.blob(revision, path)
        else:
            binding = api.bind(owner)
            owner = binding["repository"]
            data = api.blob(binding, path)
        directory = work / f"part-{len(seen)}"
        actual, parent, row = headers(directory, path, data)
        if actual != part:
            raise Unavailable(f"{owner}:{path}: heading {actual} does not match part {part}.")
        read_headers.append(row)
        if parent:
            pending.append(parent)
    # Only resolved parts are active inputs to the existing graph reader.
    # A declaration for a not-yet-created file has no Parent edge.
    if read_headers:
        result = portable(
            'source "$1/spec-lib.sh"; spec_part_graph "" "$(cat "$2")"',
            write_file(work, "checked-headers", ("\n".join(read_headers) + "\n").encode("utf-8")),
        )
        for line in text(result).split("\n"):
            if line.startswith("error" + SEP):
                raise Unavailable(line.split(SEP, 1)[1])


def canon_material(material, inventory, blob):
    paths = canon_paths(material, inventory)
    for path in ("specs/product", "specs/architecture", "specs/decisions"):
        if path in inventory and inventory[path] != "tree":
            raise Unavailable(f"Unsafe canonical spec directory: {path}.")
    if any(path not in paths for path in SUMMARIES) or "specs/SPEC.md" in paths:
        raise Unavailable("The spec root needs readable split product and architecture summaries.")
    for path in paths:
        write_file(material, path, blob(path))
    # Local Markdown links in canon may refer to another piece of canon. The
    # root's part locators are resolved by repository separately.
    links = portable('source "$1/spec-lib.sh"; root=$2; shift 2; spec_links "$root" "$@"', material, *paths)
    targets = {line.split(SEP)[-1] for line in links.decode("utf-8").splitlines()}
    needed = canon_paths(material, targets)
    if missing := set(needed) - set(paths):
        raise Unavailable("Missing referenced canonical file: " + ", ".join(sorted(missing)) + ".")


def stage_owned(work, material, local, rev, parts, receiving, touched):
    paths = local.tree(rev)
    main = {path: part for part, (owner, path) in parts.items() if owner.lower() == receiving.lower()}
    needed = set()
    candidates = set(local_part_paths(paths))
    for path in sorted(candidates):
        if path not in main and not COMPONENT.fullmatch(path):
            raise Unavailable(f"{receiving}:{path}: main part file is not allocated to this repository.")
        if COMPONENT.fullmatch(path):
            main_path = path.rsplit("/", 1)[0] + ".md"
            if main_path not in main or main_path not in paths:
                raise Unavailable(f"{receiving}:{path}: component does not belong to an owned part file.")
            expected = main[main_path]
        else:
            expected = main[path]
        data = local.blob(rev, path)
        write_file(material, path, data)
        if path in touched:
            actual, _, _ = headers(work / "changed" / path, path, data)
            if actual != expected:
                raise Unavailable(f"{receiving}:{path}: heading {actual} does not match part {expected}.")
            needed.add(actual)
    for path in touched:
        if beneath(path, [PARTS], fold=True) and path in paths and path not in candidates:
            # Directories appear in the inventory; only files are diff entries.
            if paths[path][1] != "tree":
                raise Unavailable(f"{receiving}:{path}: unsupported part file path.")
    return needed


def snapshots(work, repo, selector, receiving, policy_ref, policy, start, head, record, change):
    api = Github(work)
    local = Local(repo, api.budget)
    if not receiving:
        receiving = local.repository()
    if not slug(receiving):
        raise Unavailable("Cannot establish the receiving GitHub repository identity.")
    root = receiving if selector == "self" else selector
    if selector != "self" and root.lower() == receiving.lower():
        raise Unavailable("A linked repository cannot name itself as the spec root.")
    old_material = work / "trusted-canon"
    new_material = work / "candidate-canon"
    changed = set(local.changed(start, head))
    head_tree = local.tree(head)
    old_tree = local.tree(policy)
    if selector == "self":
        root_snapshot = {"repository": receiving, "ref": policy_ref, "sha": policy}
        canon_material(old_material, {path: entry[1] for path, entry in old_tree.items()},
                       lambda path: local.blob(policy, path))
        overlay = {path: policy for path in old_tree}
        for path in (path for path in changed if beneath(path, L01)):
            if path in head_tree:
                overlay[path] = head
            else:
                overlay.pop(path, None)
            for ancestor in Path(path).parents:
                ancestor = ancestor.as_posix()
                if ancestor in head_tree:
                    overlay[ancestor] = head
        canon_material(new_material, {path: local.tree(rev)[path][1] for path, rev in overlay.items()},
                       lambda path: local.blob(overlay[path], path))
    else:
        if any(beneath(path, L01, fold=True) for path in changed | set(head_tree)):
            raise Unavailable("Linked repositories cannot supply or edit root L0/L1 files.")
        root_snapshot = api.bind(root)
        root = root_snapshot["repository"]
        root_manifest(work, api.blob(root_snapshot, MANIFEST))
        canon_material(old_material, {path: entry.get("type") for path, entry in api.tree(root_snapshot).items()},
                       lambda path: api.blob(root_snapshot, path))
        shutil.copytree(old_material, new_material)
    old_parts = table(old_material, receiving, root)
    if selector == "self":
        new_parts = table(new_material, receiving, root)
    else:
        new_parts = old_parts
        shutil.copyfile(old_material / "checked-parts", new_material / "checked-parts")
    prior = stage_owned(work / "prior", old_material, local, start, old_parts, receiving, changed)
    current = stage_owned(work / "current", new_material, local, head, new_parts, receiving, changed)
    old_scope, old_unknown, old_bounds = bounds(old_material, record, change)
    new_scope, new_unknown, new_bounds = bounds(new_material, record, change)
    if unknown := old_unknown & new_unknown:
        raise Unavailable("Unknown spec scope: " + ", ".join(sorted(unknown)) + ".")
    # Use the S side of deletions, and the H side of additions and edits.
    for label, parts, wanted, scope, revision in (
        ("prior", old_parts, prior, old_scope, start),
        ("current", new_parts, current, new_scope, head),
    ):
        scoped = set(scope) & parts.keys()
        if label == "prior":
            scoped = {part for part in scoped if part in prior or part not in new_parts}
        if label == "current":
            scoped -= {part for part in prior - current if part in parts and parts[part][1] not in head_tree}
        graph(work / label, parts, wanted | scoped, receiving, local, revision, api)
    evidence = {
        "status": "verified",
        "mode": "root" if selector == "self" else "linked",
        "root": root_snapshot,
        "local": {"repository": receiving, "start": start, "head": head},
        "bounds": {"baseline": text(old_bounds), "candidate": text(new_bounds)},
        "scope": sorted(set(old_scope) | set(new_scope) | prior | current),
        "owned_scope": sorted(
            part for part in set(old_scope) | set(new_scope) | prior | current
            if any(part in parts and parts[part][0].lower() == receiving.lower() for parts in (new_parts, old_parts))
        ),
    }
    return evidence, api


def diagnostic(work, repo, selector, live, change="", change_record=""):
    api = Github(work)
    local = Local(repo, api.budget)
    receiving = local.repository()
    root = receiving if selector == "self" else selector
    result = {"mode": "root" if selector == "self" else "linked",
              "configured_root": selector, "repository": receiving or None, "status": "unresolved", "parts": []}
    material = work / "diagnostic-spec"
    parts = {}
    if selector == "self" and not live:
        original = Path(repo) / SUMMARIES[1]
        if original.is_file() and not any(path.is_symlink() for path in (original, original.parent)):
            with original.open("rb") as source:
                data = source.read(api.budget.remaining + 1)
            api.budget.charge(len(data))
            text(data)
            write_file(material, SUMMARIES[1], data)
            parts = table(material, "", "")
    elif live:
        if not receiving:
            raise Unavailable("Cannot establish the receiving GitHub repository from origin.")
        if selector != "self" and receiving.lower() == root.lower():
            raise Unavailable("A linked repository cannot name itself as the spec root.")
        binding = api.bind(root)
        root = binding["repository"]
        root_manifest(work, api.blob(binding, MANIFEST))
        canon_material(material, {path: entry.get("type") for path, entry in api.tree(binding).items()},
                       lambda path: api.blob(binding, path))
        parts = table(material, receiving, root)
        result["root"] = binding
        result["status"] = "verified"
    observed = {}
    if live:
        head = local.git("rev-parse", "--verify", "HEAD^{commit}").decode("ascii").strip()
        tree = local.tree(head)
        if selector != "self" and any(beneath(path, L01, fold=True) for path in tree):
            raise Unavailable("Linked repositories cannot supply root L0/L1 files.")
        for path in local_part_paths(tree):
            if COMPONENT.fullmatch(path):
                continue
            part, _, _ = headers(work / f"local-{len(observed)}", path, local.blob(head, path))
            observed[path] = part
    else:
        raw = portable('source "$1/spec-lib.sh"; spec_part_headings "$2"', repo)
        for row in raw.decode("utf-8").split("\n")[:-1]:
            path, part, _, line, problem = row.split(SEP)
            if problem:
                raise Unavailable(f"{path}:{line}: {problem}.")
            if part and not COMPONENT.fullmatch(path):
                observed[path] = part
    verified = set()
    for part, (owner, path) in parts.items():
        state = "declared"
        if receiving and owner.lower() == receiving.lower() and path in observed:
            if observed[path] != part:
                raise Unavailable(f"{path}: heading {observed[path]} does not match part {part}.")
            state = "local"
            verified.add(part)
        if live and not change and owner.lower() != receiving.lower():
            snap = api.bind(owner)
            owner = snap["repository"]
            # A newly allocated remote path without a file is still a declaration.
            if path in api.tree(snap):
                actual, _, _ = headers(work / f"remote-{len(result['parts'])}", path, api.blob(snap, path))
                if actual != part:
                    raise Unavailable(f"{owner}:{path}: heading {actual} does not match part {part}.")
                state = "remote"
                verified.add(part)
        result["parts"].append({"id": part, "repository": owner, "path": path, "state": state})
    for path, part in observed.items():
        if part not in parts or parts[part][1] != path or parts[part][0].lower() != receiving.lower():
            if live:
                raise Unavailable(f"{receiving}:{path}: main part file is not allocated to this repository.")
            result["parts"].append({"id": part, "repository": receiving or None, "path": path, "state": "locally observed"})
    if change:
        local_needed = stage_owned(work, material, local, head, parts, receiving, set())
        scope, unknown, output = bounds(material, change_record, change)
        if unknown:
            raise Unavailable("Unknown spec scope: " + ", ".join(sorted(unknown)) + ".")
        graph(work / "bound-parts", parts, local_needed | (set(scope) & parts.keys()), receiving, local, head, api)
        write_file(work, "topology-bounds", output)
    if live and not change:
        graph(work / "verified-parts", parts, verified, receiving, local, head, api)
    if live:
        api.rebind(api.snapshots.values())
    write_file(work, "topology-repository", (receiving + "\n").encode("ascii"))
    write_file(work, "topology-allocated-ids", (" ".join(parts) + "\n").encode("ascii"))
    write_file(work, "topology-local-parts", "".join(
        p["path"] + "\n" for p in result["parts"]
        if p["repository"] and p["repository"].lower() == receiving.lower() and p["state"] != "locally observed"
    ).encode("utf-8"))
    write_file(work, "topology-parts", "".join(
        f"  {p['id']}: {p['repository'] + ':' if p['repository'] else ''}{p['path']} ({p['state']})\n"
        for p in result["parts"]
    ).encode("utf-8"))
    return result


def publish(work, payload):
    evidence = payload["evidence"]
    tmp = write_file(work, "topology-result.tmp", (json.dumps(payload, ensure_ascii=True) + "\n").encode("ascii"))
    tmp.replace(work / "topology-result")
    write_file(work, "topology-evidence", (json.dumps(evidence, ensure_ascii=True) + "\n").encode("ascii"))
    if evidence["status"] == "verified" and "owned_scope" in evidence:
        root = evidence["root"]
        owned = ", ".join(evidence["owned_scope"]) or ("all bounds" if not evidence["scope"] else "no owned parts")
        summary = f"Spec root: {root['repository']} {root['ref']} at {root['sha']}; owned scope: {owned}."
    elif "message" in evidence:
        summary = evidence["message"]
    else:
        root = evidence.get("root")
        summary = f"Spec topology: {evidence['mode']} ({evidence['configured_root']}); "
        summary += f"{root['repository']} {root['ref']} at {root['sha']}." if root else "remote content unresolved."
    write_file(work, "topology-summary", (summary + "\n").encode("utf-8"))
    write_file(work, "topology-status", (evidence["status"] + "\n").encode("ascii"))


def main(argv):
    op, work, *args = argv
    work = Path(work)
    os.umask(0o077)
    try:
        if op == "evaluate":
            evidence, api = snapshots(work, *args)
            publish(work, {"evidence": evidence, "requests": api.requests, "bindings": list(api.snapshots.values())})
        elif op == "finish":
            prepared = json.loads((work / "topology-result").read_text(encoding="ascii"))
            Github(work, prepared["requests"]).rebind(prepared["bindings"])
            publish(work, {"evidence": prepared["evidence"]})
        elif op == "diagnostic":
            repo, selector, live, *record = args
            publish(work, {"evidence": diagnostic(work, repo, selector, live == "true", *record)})
        elif op == "projection":
            material = work / "projection"
            original = Path(args[0]) / SUMMARIES[1]
            if original.is_symlink() or original.parent.is_symlink():
                raise Unavailable("The root architecture summary must be a regular file.")
            with original.open("rb") as source:
                data = source.read(transport.SPEC_BYTES + 1)
            if len(data) > transport.SPEC_BYTES:
                raise Unavailable("Aggregate spec byte budget exceeded.")
            text(data)
            write_file(material, SUMMARIES[1], data)
            table(material, "", "")
            return 0
        else:
            return 2
    except (Unavailable, OSError, ValueError, UnicodeError) as exc:
        message = str(exc) if isinstance(exc, Unavailable) else "Cannot read complete spec topology evidence."
        evidence = {"status": "unavailable", "message": message}
        if op == "diagnostic":
            evidence.update(mode="root" if selector == "self" else "linked", configured_root=selector)
            for name in ("topology-repository", "topology-allocated-ids", "topology-local-parts", "topology-parts"):
                write_file(work, name, b"\n")
        publish(work, {"evidence": evidence})
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
