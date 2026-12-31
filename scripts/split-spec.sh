#!/usr/bin/env bash
# Preview a single-file specification move; apply only the reviewed plan.
# Invariants:
# Preview is read-only. Never replace a split destination. Check coverage and
# links before removing the source. Never stage, commit or grant approval.
# Threat model:
# A trusted local installation and an exclusive worktree. Expect stale previews,
# custom Markdown, symlinks, competing files and interrupted writes. Git is the
# recovery point after a crash. Do not execute project text or follow links out.
set -euo pipefail
command -v python3 >/dev/null || { echo 'split-spec needs Python 3.11+' >&2; exit 2; }
export GIT_NO_LAZY_FETCH=1 GIT_ALLOW_PROTOCOL="" GIT_OPTIONAL_LOCKS=0 GIT_NO_REPLACE_OBJECTS=1
exec python3 -IB -X utf8 - "$(dirname "${BASH_SOURCE[0]}")" "$@" <<'PY'
import argparse
from collections import Counter
import hashlib
import os
from pathlib import Path
import re
import signal
import subprocess
import sys
import tempfile
from urllib.parse import unquote, unquote_to_bytes

if sys.version_info < (3, 11):
    sys.exit("split-spec needs Python 3.11+")

lib = Path(sys.argv[1]).absolute() / "spec-lib.sh"
parser = argparse.ArgumentParser(prog="split-spec.sh")
mode = parser.add_mutually_exclusive_group()
mode.add_argument("--preview", action="store_true", help="show the plan (default)")
mode.add_argument("--apply", metavar="PLAN", help="apply the exact preview to checkpointed files")
args = parser.parse_args(sys.argv[2:])
source = Path("specs/SPEC.md")
product = Path("specs/product.md")
architecture = Path("specs/architecture.md")
templates = Path(".prdkit/templates")

def require(condition, message):
    if not condition:
        raise ValueError(message)

def run(*command, data=None):
    return subprocess.check_output(command, input=data).decode()

def read(path):
    require(not any(p.is_symlink() for p in (path, *path.parents)) and path.is_file(),
            f"expected a regular file, no symlinks: {path}")
    text = path.read_bytes().decode()
    require(text.endswith("\n") and not re.search(r"[\0\r\x1f]", text), f"expected LF text: {path}")
    return text

def rows(command, root, files, data=None):
    try:
        result = run("bash", "-euc", 'source "$1"; shift; ' + command, "split", lib, root, *files, data=data)
    except subprocess.CalledProcessError as error:
        raise ValueError(error.output.decode().strip() or "project reader failed; check the installation and inputs") from error
    return [line.split("\x1f") for line in result.split("\n") if line]

def items(root, files):
    result = {}
    for key, *fields, where in rows('spec_items "$@"', root, files):
        require(key not in result, f"ambiguous ID {key} at {where}")
        result[key] = (fields, int(where.rsplit(":", 1)[1]))
    return result

def links(root, files, data=None):
    return rows('root=$1; shift; spec_links "$root" --with-destinations "$@"', root, files, data)

def headings(root, path, text=None):
    command = '''awk "$SPEC_SKIP_AWK $SPEC_HEADING_AWK"'
        { raw = $0 }
        !spec_skip($0) {
            depth = spec_heading($0)
            if (depth)
                print NR "\\037" depth "\\037" (raw == $0 ? heading_title : "")
            else if ($0 ~ /^([ \\t]|>|([-+*]|[0-9]+[.)])[ \\t]+)+#+([ \\t]|$)/)
                print NR "\\037" 0 "\\037"
        }' "$2"'''
    filename, data = (Path(root) / path, None) if text is None else ("-", text.encode())
    result = {}
    for n, depth, title in rows(command, root, [filename], data):
        # A renderer can decode entities, drop markup or hide a link destination.
        # Only derive anchors from plain text, including generated page titles.
        require(anchor(title) and all(c.isalpha() or c.isdecimal() or c in " -—–.,:;!?()/’'" for c in title),
                f"{path}:{n}: use a plain heading at column one or map the split by hand")
        result[int(n)] = (int(depth), title)
    return result

def anchor(title):
    return re.sub(r"[^\w -]", "", title).lower().replace(" ", "-")

def detail(key, title):
    slug = re.sub("[^a-z0-9]+", "-", title.lower()).strip("-")[:48] or "detail"
    folder = "product/journeys" if key.startswith("J-") else "parts"
    return Path(f"specs/{folder}/{key.lower()}-{slug}.md")

combined = {"Requirements and qualities": ("R-", "Q-"), "Constraints and non-goals": ("C-", "N-")}

def check_groups(lines, heads, definitions, journeys):
    # Only these sections can divide one heading's contents between several pages.
    starts = [n for n, (depth, _) in heads.items() if depth <= 2]
    for start, end in zip(starts, starts[1:] + [len(lines) + 1]):
        if start == 1:
            continue
        section = heads[start][1]
        multiple = section == "Journeys" and len(journeys) > 1
        if not multiple and section not in combined:
            continue
        body = range(start + 1, end)
        if multiple and any(n in heads for n in body):
            # Every audience must identify its journey before any governing prose.
            groups = [n for n in body if heads.get(n, (0,))[0] == 3]
            require(groups and not any(lines[n-1].strip() for n in range(start + 1, groups[0])),
                    f"{source}:{start}: start grouped Journeys with ### J-01 Name and its bullet")
            for first, stop in zip(groups, groups[1:] + [end]):
                match = re.match(r"(J-\d+) ", heads[first][1])
                require(match, f"{source}:{first}: use ### J-01 Name for grouped Journeys")
                keys = [definitions[n] for n in range(first + 1, stop) if n in definitions]
                require(keys == [match[1]] and match[1] in journeys,
                        f"{source}:{first}: journey heading does not match a single defining bullet")
            continue
        prefixes = ("J-",) if multiple else combined[section]
        have_item = False
        for n in body:
            line = lines[n-1]
            if not line.strip():
                continue
            require(n not in heads, f"{source}:{n}: map grouped {section} by hand or separate the sections first")
            if definitions.get(n, "").startswith(prefixes):
                require(line.startswith(("- ", "* ", "+ ")), f"{source}:{n}: use a top-level bullet")
                have_item = True
            else:
                require(n not in definitions and have_item and line.startswith(("  ", "\t")),
                        f"{source}:{n}: map shared text in {section} by hand or indent it under its item")

def layout(lines, inventory):
    heads = headings(".", source)
    require(heads.get(1, (0,))[0] == 1, "start SPEC.md with a product heading")
    title = heads[1][1].removesuffix(" — spec")
    definitions = {n: key for key, (_, n) in inventory.items()}
    routes = {
        product: ("Direction", "Problem and users", "Problem", "Users", "Journeys", "The bet"),
        architecture: ("Shape and parts", "Shape", "Parts", "Architecture", "Left open", "Risks"),
        Path("specs/architecture/decisions.md"): ("Decisions and why it works", "Decisions"),
        Path("specs/product/requirements.md"): ("Requirements and qualities", "Requirements"),
        Path("specs/product/constraints.md"): ("Constraints and non-goals", "Constraints"),
        Path("specs/product/qualities.md"): ("Qualities",),
        Path("specs/product/non-goals.md"): ("Non-goals",),
        Path("specs/product/lifecycle.md"): ("Lifecycle",),
    }
    by_name = {name: path for path, names in routes.items() for name in names}
    home = {}
    anchors = {}
    section = ""
    destination = product
    journeys = [k for k in inventory if k.startswith("J-")]
    check_groups(lines, heads, definitions, journeys)
    index_rows = {}
    related = {}
    for n in range(1, len(lines) + 1):
        key = definitions.get(n, "")
        depth, name = heads.get(n, (0, ""))
        if n > 1 and depth in (1, 2):
            section = name
            section_row = n
            if depth == 2 and name in by_name:
                destination = by_name[name]
                if name == "Journeys" and len(journeys) == 1:
                    j = journeys[0]
                    destination = detail(j, inventory[j][0][0])
                elif name == "Journeys":
                    index_rows[product] = n
                elif name == "Left open":
                    index_rows[architecture] = n
            elif key.startswith("D-"):
                destination = by_name["Decisions"]
            elif key.startswith("J-"):
                destination = detail(key, inventory[key][0][0])
            elif re.match(r"P\d+(?:\.\d+)* ", name):
                part, label = name.split(" ", 1)
                require(part in inventory, f"missing Parts row for {part}")
                destination = detail(part, label)
            else:
                raise ValueError(f"{source}:{n}: decide where custom section '{name}' belongs")
        if depth > 2 and re.match(r"P\d+(?:\.\d+)* ", name):
            raise ValueError(f"{source}:{n}: use ## {name} for a part page")
        if depth == 3 and section == "Journeys" and re.match(r"J-\d+ ", name):
            journey = name.split(" ", 1)[0]
            require(journey in journeys, f"{source}:{n}: missing journey bullet for {journey}")
            destination = detail(journey, inventory[journey][0][0])
        if key.startswith("J-"):
            require(section == "Journeys" or depth == 1, f"{source}:{n}: group {key} under Journeys")
            destination = detail(key, inventory[key][0][0])
        if section in combined:
            for prefix, target in (("R-", "Requirements"), ("Q-", "Qualities"),
                                   ("C-", "Constraints"), ("N-", "Non-goals")):
                if key.startswith(prefix):
                    destination = by_name[target]
                    # Preserve the old section as a landing point for both kinds
                    # of promise. A link label cannot tell us which was intended.
                    if destination != by_name[section]:
                        related[section_row] = (anchor(section), target, destination)
        if key.startswith("P") and "-" in key:
            owner = key.rsplit(".", 1)[0]
            require(destination.parent == Path("specs/parts") and destination.stem.startswith(owner.lower() + "-"),
                    f"{source}:{n}: {key} belongs under ## {owner} Name")
        home[n] = destination
        if depth:
            slug = anchor(name)
            require(slug and slug not in anchors, f"{source}:{n}: ambiguous heading '{name}'")
            anchors[slug] = destination
            print(f"{n}: {name} -> {destination}")
        if key:
            print(f"{n}: {key} -> {destination}")
    require(architecture in home.values(), "identify Shape and parts or another architecture section")
    return title, home, anchors, index_rows, related

def references():
    names = run("git", "ls-files", "-z", "--cached", "--others", "--exclude-standard",
                "--", "*.md").split("\0")
    for name in sorted(set(names) - {"", str(source)}):
        path = Path(name)
        if path.parts[0] in (".product-kit", ".prdkit") and name != ".prdkit/history/archive.md":
            continue
        if path.is_symlink() or any(p.is_symlink() for p in path.parents):
            require(path.parts[0] != "specs", f"symlink in specs: {path}")
            continue
        # A sparse checkout can hide a tracked document that still points to SPEC.md.
        require(path.is_file(), f"missing Markdown file: {path}; use a complete checkout")
        if b"SPEC.md" in unquote_to_bytes(path.read_bytes()):
            require(not re.search(r"[\x00-\x1f]|^-|^\w+=", name), f"unsupported Markdown path: {name!r}")
            yield path

def repair(original, home, anchors):
    result = {}
    expected = Counter()
    for path, text in original.items():
        # A linked image contains a second destination hidden by the outer link.
        require("![" not in text or (path != source and not re.search(r"!\[[^\n]*SPEC\.md", unquote(text))),
                f"{path}: review image destinations by hand before splitting")
        lines = [line + "\n" for line in text.split("\n")[:-1]]
        page_links = Counter()
        for _, row, target, status, raw in links(".", [path]):
            n = int(row)
            dest = home[n] if path == source else path
            local = raw.partition("#")[0].partition("?")[0]
            if target and "SPEC.md" in unquote(local):
                require(unquote(local) == local.replace("%20", " "),
                        f"{path}:{n}: use a plain link instead of an encoded path: {raw}")
            if path != source and target != str(source):
                page_links[path, raw] += 1
                continue
            require(status == "resolved", f"{path}:{n}: resolve reference '{raw}'")
            if re.match(r"^(?:[a-zA-Z][\w+.-]*:|//)", raw):
                page_links[dest, raw] += 1
                continue
            require(target and "?" not in raw, f"{path}:{n}: check destination '{raw}'")
            _, mark, fragment = raw.partition("#")
            if target == str(source):
                require(not mark or fragment in anchors, f"{path}:{n}: unknown heading #{fragment}")
                to = anchors.get(fragment, product)
            else:
                to = Path(target)
                require(to.exists(), f"{path}:{n}: missing link {to}")
            new = "" if mark and dest == to else os.path.relpath(to, dest.parent)
            new = new.replace(" ", "%20") + mark + fragment
            page_links[dest, new] += 1
            if new == raw:
                continue
            old = f"]({raw})"
            require(lines[n-1].count(old) == 1, f"{path}:{n}: use an unambiguous inline link to {raw}")
            lines[n-1] = lines[n-1].replace(old, f"]({new})")
            print(f"{path}:{n}: {raw} -> {new}")
        if path == source or "".join(lines) != text:
            result[path] = lines
            expected.update(page_links)
    return result, expected

def render(title, lines, home, inventory, expected, index_rows, related):
    pages = {product: [], architecture: []}
    insert_at = {}
    journey_links = []
    for n, line in enumerate(lines, 1):
        path = home[n]
        body = pages.setdefault(path, [])
        if index_rows.get(path) == n:
            # Journey links go after their heading; architecture links before Left open.
            insert_at[path] = len(body) + (1 if path == product else 0)
        body.append(line)
        if n in related:
            slug, label, other = related[n]
            target = str(other.relative_to(path.parent))
            body.append(f"\nSee also [{label}]({target}).\n\n")
            expected[path, target] += 1
            print(f"{path}#{slug} -> {target}")
    for path, body in pages.items():
        if path == product or body[0].startswith("# "):
            header = ""
        elif path.parent.name == "journeys":
            # Keep the original defining bullet; a second J-ID heading would redefine it.
            key = path.stem.split("-", 2)[1]
            header = "# " + inventory["J-" + key][0][0] + "\n\n"
        elif path.parent.name == "parts" or path.stem == "lifecycle":
            # Lifecycle fields must come before the first second-level heading.
            header = ""
            body[0] = body[0][1:]
        elif path.stem == "decisions":
            header = f"# {title} — decisions\n\n"
        else:
            template = templates / (path.stem + "-template.md")
            first = read(template).split("\n", 1)[0]
            require(first.startswith("# ") and "<Product>" in first, f"check custom heading: {template}")
            header = first.replace("<Product>", title) + "\n\n"
        if header:
            body.insert(0, header)
            if path in insert_at:
                insert_at[path] += 1
    indexes = {product: [], architecture: []}
    for path in pages:
        if path in (product, architecture):
            continue
        parent = product if path.parts[1] == "product" else architecture
        label = path.stem.replace("-", " ").capitalize()
        if path.parent.name in ("journeys", "parts"):
            label = pages[path][0].split("\n", 1)[0].removeprefix("# ")
            label = re.sub(r"[\[\]]", "", label)
        target = str(path.relative_to("specs"))
        link = f"- [{label}]({target})\n"
        if product in insert_at and path.parent.name == "journeys":
            journey_links.append(link)
        else:
            indexes[parent].append(link)
        expected[parent, target] += 1
    if journey_links:
        pages[product].insert(insert_at[product], "\n" + "".join(journey_links) + "\n")
    for parent, links_to_pages in indexes.items():
        if links_to_pages:
            block = "## Linked pages\n\n" + "".join(links_to_pages)
            if parent == architecture and parent in insert_at:
                pages[parent].insert(insert_at[parent], "\n" + block + "\n")
            else:
                pages[parent].append("\n" + block)
    return {path: "".join(body).rstrip("\n") + "\n" for path, body in pages.items()}

def check_anchors(pages, anchors, root=None):
    # Use the same heading reader on the proposed text and the staged copy.
    actual = set()
    for path, text in pages.items():
        titles = headings("." if root is None else root, path, text if root is None else None)
        for _, title in titles.values():
            slug = anchor(title)
            require((slug, path) not in actual, f"ambiguous {path}#{slug}; rename the conflicting heading")
            actual.add((slug, path))
    for slug, path in anchors.items():
        require((slug, path) in actual, f"missing or ambiguous {path}#{slug}")

def check_references(output, expected):
    # Feed each rendered document separately to the installed Markdown reader.
    # stdin has no project path, so compare raw destinations here. Apply also
    # checks resolved paths in a complete temporary layout before publishing.
    found = Counter()
    for path, text in output.items():
        for _, row, _, state, raw in links(".", ["-"], text.encode()):
            require(state == "resolved", f"{path}:{row}: link coverage changed; convert [{raw}] to an inline link")
            found[path, raw] += 1
    require(found == expected, "link coverage changed; convert shared references to inline links")

def verify(output, inventory, pages, anchors, expected):
    with tempfile.TemporaryDirectory() as scratch:
        for path, text in output.items():
            copy = Path(scratch) / path
            copy.parent.mkdir(parents=True, exist_ok=True)
            copy.write_text(text)
        after = items(scratch, [])
        require({k: v[0] for k, v in inventory.items()} == {k: v[0] for k, v in after.items()},
                "ID, title, maturity or obligation changed; review the mapping")
        if Path("specs/product/lifecycle.md") in output:
            before = rows('spec_lifecycle "$1"', ".", [])
            require(before == rows('spec_lifecycle "$1"', scratch, []) and
                    all(key != "error" for key, _ in before), "check lifecycle order and stages")
        check_anchors(pages, anchors, scratch)
        found = Counter()
        for path, row, target, state, raw in links(scratch, output):
            found[Path(path), raw] += 1
            require(state == "resolved" and target != str(source) and
                    (not target or Path(target) in output or Path(target).exists()),
                    f"{path}:{row}: unresolved link {raw}")
        require(found == expected, "link coverage changed; convert shared references to inline links")

def checkpoint(path):
    blob = run("git", "hash-object", "--no-filters", "--", path).strip()
    for rev in ("HEAD:", ":"):
        require(run("git", "rev-parse", "--verify", rev + str(path)).strip() == blob,
                f"commit {path} before applying the split")

def publish(original, output):
    created, folders, replaced = [], [], []
    # Defer cancellation to a point where every filesystem change is journaled.
    cancelled = False
    def cancel(signum, frame):
        nonlocal cancelled
        cancelled = True
    signals = (signal.SIGINT, signal.SIGTERM, signal.SIGHUP)
    with tempfile.TemporaryDirectory(dir="specs", prefix=".split-spec-") as tmp:
        saved = {sig: signal.signal(sig, cancel) for sig in signals}
        checkpoint_copy = Path(tmp) / source.name
        try:
            os.link(source, checkpoint_copy)
            for path, text in output.items():
                require(not cancelled, "split cancelled")
                for parent in reversed(path.parents):
                    if not parent.exists():
                        parent.mkdir()
                        folders.append(parent)
                if path in original:
                    require(read(path) == original[path], f"{path} changed; preview again")
                    backup = Path(tmp) / str(len(replaced))
                    os.link(path, backup)
                    staged = Path(tmp) / "next"
                    staged.write_text(text)
                    staged.chmod(path.stat().st_mode & 0o777)
                    staged.replace(path)
                    replaced.append((backup, path))
                else:
                    with path.open("x") as new:
                        created.append(path)
                        new.write(text)
            require(all(read(p) == text for p, text in output.items()), "written pages changed")
            require(read(source) == original[source], "source changed; preview again")
            require(not cancelled, "split cancelled")
            source.unlink()
            require(not cancelled, "split cancelled")
        except BaseException:
            if not source.exists():
                checkpoint_copy.replace(source)
            for backup, path in reversed(replaced):
                backup.replace(path)
            for path in reversed(created):
                path.unlink()
            for folder in reversed(folders):
                folder.rmdir()
            raise
        finally:
            for sig, handler in saved.items():
                signal.signal(sig, handler)

def main():
    require(run("git", "rev-parse", "--show-toplevel").strip() == str(Path.cwd()),
            "run from the project root")
    require(lib == Path.cwd() / ".prdkit/scripts/bash/spec-lib.sh", "run the installed helper")
    require(not source.parent.is_symlink(), "symlinked specs directory")
    if not source.exists() and not source.is_symlink() and product.is_file() and architecture.is_file():
        print("Already split; nothing to do.")
        return
    rows('spec_objects_local "$1" || { echo "Cannot guarantee offline Git reads"; exit 1; }', ".", [])
    for name in ("product.md", "architecture.md", "product", "architecture", "parts", "decisions"):
        path = source.parent / name
        require(not path.is_symlink() and not path.exists() and
                not run("git", "ls-files", "--with-tree=HEAD", "--", path),
                f"existing destination: {path}")
    original = {source: read(source)}
    count = original[source].count("\n")
    # Refuse ambiguous Markdown (e.g. Setext headings) using read-spec's grammar.
    rows('source "$2"; spec_focused "$1" index "" "$3" "$4"', source,
         [lib.with_name("spec-focused-lib.sh"), str(count), str(len(original[source].encode()))])
    inventory = items(".", [source])
    title, home, anchors, index_rows, related = layout(original[source].split("\n")[:-1], inventory)
    original.update((p, read(p)) for p in references())
    fixed, expected = repair(original, home, anchors)
    pages = render(title, fixed.pop(source), home, inventory, expected, index_rows, related)
    check_anchors(pages, anchors)
    ignored = subprocess.run(["git", "check-ignore", "--no-index", "--", *pages],
                             stdout=subprocess.PIPE, text=True)
    require(ignored.returncode == 1, f"check ignored destinations: {ignored.stdout.strip()}")
    output = pages | {p: "".join(lines) for p, lines in fixed.items()}
    check_references(output, expected)
    digest = hashlib.sha256()
    for files in (original, output):
        for path, text in files.items():
            digest.update(f"{path}\0{text}\0".encode())
    plan = digest.hexdigest()
    for path in output:
        print("Update" if path in original else "Create", path)
    print("Retire", source)
    if args.apply is None:
        print("Preview only. After review and a Git checkpoint, use --apply", plan)
        return
    require(args.apply == plan, "plan changed; preview again")
    for path in [source, *fixed]:
        checkpoint(path)
    verify(output, inventory, pages, anchors, expected)
    publish(original, output)
    print("Split complete. Review new and changed files together; run Doctor --strict.")

try:
    main()
except (ValueError, OSError, subprocess.CalledProcessError) as error:
    sys.exit(f"split-spec: {error}")
PY
