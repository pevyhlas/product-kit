#!/usr/bin/env bash
# Invariants:
# Rank navigation only. Keep both revisions, required sources and the full patch.
# Write only in the builder's new round. Events go to stdout, outside sealed evidence.
# Threat model:
# Repository text and earlier reports are data. Trust the builder's staged objects
# and private scratch, never the candidate checkout or a report as proof of approval.

if [[ "${BASH_SOURCE[0]}" == "$0" ]]; then
    exec python3 -IB -X utf8 - "$@" <<'PY'
import datetime, json, re, sys
from pathlib import Path

if len(sys.argv) not in (4, 5):
    sys.exit("Usage: review-focus.sh PACKAGE LENS {start|written|posted|request 'path#section'}")
folder, lens, phase, *section = sys.argv[1:]
if (phase not in ("start", "written", "posted", "request") or
        (phase == "request") != bool(section) or
        (section and not re.fullmatch(r"[^#\r\n]+#[^\r\n]+", section[0]))):
    sys.exit("Expected start, written, posted or request 'path#section'")
pkg = Path(folder)
meta = json.loads((pkg / "focus/round.json").read_bytes())
if lens not in meta.pop("lenses") or not (pkg / "completed.tsv").is_file():
    sys.exit("Expected a packaged lens in a completed round")
print(json.dumps(dict(meta, lens=lens, phase=phase, section=section[0] if section else None,
                      at=datetime.datetime.now(datetime.timezone.utc).isoformat())))
PY
fi

# shellcheck disable=SC2154 # Bound by build-review-package.sh.
review_focus_build() {
    local delta=full
    if [ -n "$SINCE" ] && [ -n "${delta_from:-}" ] &&
        git -C "$REPO_ROOT" merge-base --is-ancestor "$SINCE" "$HEAD_SHA"; then
        if git -C "$REPO_ROOT" merge-base --is-ancestor "$SINCE" "$BASE_SHA"; then :
        elif [ "$?" -eq 1 ]; then delta="$delta_from"; fi
    fi
    SPEC_SKIP_AWK="$SPEC_SKIP_AWK" python3 -IB -X utf8 - "$PACKAGE_DIR" "$PACKAGE_SCRATCH" \
        "$REPO_ROOT" "$CHANGE_ID" "$BASE_SHA" "$HEAD_SHA" "$SINCE" "$delta" "$obligation_status" "$@" <<'PY'
import datetime, json, os, re, subprocess, sys
from pathlib import Path

folder, scratch, root, change, base, head, since, delta, status, *names = sys.argv[1:]
pkg, tmp = Path(folder), Path(scratch)
ctx, out = tmp / "context", pkg / "focus"
out.mkdir()
lenses = sorted(set(names))
CAP = 8192
if not all(re.fullmatch(r"[a-z0-9][a-z0-9_.-]{0,63}", name) for name in lenses):
    sys.exit("Invalid lens name")

def rows(path):
    return [s.split("\t") for s in path.read_text().split("\n") if s]

def write(name, text):
    (out / name).write_bytes(text.encode())

def size(text):
    return len(text.encode())

def git(*args):
    return subprocess.check_output(["git", "-C", root, *args])

# A --since comparison can narrow the first read, never transfer approval.
full = (tmp / "full-paths").read_text().splitlines()
old_base = git("merge-base", "--all", base, since).decode().strip() if delta != "full" else ""
prior = {}
for file, length, _, _ in rows(pkg / "manifest.tsv")[1:]:
    if not since or not file.startswith("evidence/") or int(length) > 1024 * 1024:
        continue
    text = (pkg / file).read_bytes()
    stamp = re.match(rb"# Review report\n\nReviewer: [^\n]+\nBase: ([0-9a-f]{40})\nHead: ([0-9a-f]{40})\n"
                     rb"Since: [^\n]+\nScope: [^\n]+\nModel: [^\n]+\n\nLens: ([a-z0-9_.-]+)\n", text)
    verdict = re.search(rb"\nVerdict: (PASS|FAIL)\nCounts: \d+ critical, \d+ high, \d+ medium, \d+ low\n\Z", text)
    if (stamp and verdict and stamp[1].decode() == old_base and stamp[2].decode() == since
            and b"\n## Findings\n" in text):
        prior.setdefault(stamp[3].decode(), []).append((file, verdict[1].decode()))

# Only general overviews and whole-part discovery are demoted. Explicit citations,
# bounds, policy, child, parent and historical obligations stay required even when
# they point at the same artifact as an overview.
required, records, sources = {}, [], {}
for file, rev, path, blob, first, last, kind, reason in rows(pkg / "context-manifest.tsv")[1:]:
    if file == "-":
        continue
    broad = kind.startswith("reference-") and reason.startswith(("Canon (", "Part and cross-interface obligations ("))
    if broad or kind == "changed-spec":
        sources[rev, path] = file
    if (broad and kind == "reference-shared") or kind in ("bound-context", "changed-spec", "explicit-snapshot"):
        continue
    required.setdefault(file, f"{kind} {path}:{first}-{last}")
    if kind.startswith("child-"):
        records.append((pkg / file).read_text(errors="replace"))

gaps = (pkg / "context-gaps.txt").read_text(errors="replace")
fallback = (status not in ("0", "2") or not records or
            any(not line.startswith(("verification ", "worktree ")) for line in gaps.splitlines()))
core = (f"# {change} · {base}..{head}\n\n"
        "Open focus/lens-NAME.md for your assignment. Read diff.patch in full unless "
        "authorized to confirm. Check verified facts if supplied, context-gaps.txt, "
        "bounds*.txt and all required sources below. Paths are package-relative. "
        "Use context-manifest.tsv for provenance. BASE binds; proposals and historical "
        "scope cannot override it. Expand for interfaces, missing proof or uncertainty. "
        "Missing required context leaves review pending.\n\n")
# Keep the scope inline and consolidate small mandatory spans into one read.
# A large source (often the constitution) is a direct read, never a clipped rule.
links, inline, shared = "", "", ""
for file, label in required.items():
    item = f"{file} · {label}"
    data = (pkg / file).read_bytes()
    if re.search(rb"[\x00-\x08\x0b-\x1f\x7f]", data):
        fallback = True
        break
    if len(data) <= CAP:
        try:
            excerpt = f"\n### {item}\n\n" + data.decode() + "\n"
        except UnicodeError:
            fallback = True
            break
        if "specs/changes/" in label and size(inline + excerpt) <= CAP // 2:
            inline += excerpt
            continue
        if not label.startswith("policy") and size(shared + excerpt) <= CAP:
            shared += excerpt
            continue
    links += f"- {item}\n"
if shared:
    links += "- focus/required.md · collected mandatory excerpts\n"
if size(core + links + inline) > CAP:
    fallback = True
if fallback:
    core += "**Full review required:** use index.md and its context instructions; resolve all gaps.\n"
else:
    core += links + inline
    if shared:
        write("required.md", shared)
write("core.md", core)

if fallback or not prior:
    delta = "full"
paths = (tmp / "expected").read_text().splitlines() if delta != "full" else full

def touches(path):
    diff = git("diff", "--no-ext-diff", "--no-textconv", "--no-color", "--no-renames",
               "--unified=0", base if delta == "full" else delta, head, "--", ":(literal)" + path)
    for a, b, c, d in re.findall(rb"^@@ -(\d+)(?:,(\d+))? \+(\d+)(?:,(\d+))? @@", diff, re.M):
        for rev, line, count in ((base if delta == "full" else delta, a, b), (head, c, d)):
            if count != b"0":
                yield rev, int(line), int(line) + int(count or b"1") - 1

def sections(data):
    # Use the same literal-block exclusions as the spec reader.
    program = os.environ["SPEC_SKIP_AWK"] + '\n!spec_skip($0) && /^#+[ \\t]+/ {print NR}'
    starts = subprocess.check_output(["awk", program], input=data, env=dict(os.environ, LC_ALL="C"))
    lines = data.split(b"\n")
    if not lines[-1]:
        lines.pop()
    edges = sorted({1, *map(int, starts.split()), len(lines) + 1})
    for a, end in zip(edges, edges[1:]):
        yield a, end - 1, b"\n".join(lines[a-1:end-1]).decode()

def code_paths(text):
    for row in re.findall(r"\*\*Code\*\*:[ \t]*([^\n]+)", text):
        for token in re.findall(r"`([^`]+)`", row) or row.split(","):
            yield token.strip().removesuffix("**").rstrip("/")

declared = set(re.findall(r"\bP\d+(?:\.\d+)*\b", "\n".join(records))) if delta == "full" else set()
owners, matched, missing, candidates = set(), set(), set(), {}
citations = set()
changes = {}
for (rev, path), file in sources.items():
    data = (pkg / file).read_bytes()
    try:
        text = data.decode()
    except UnicodeError:
        missing.add(path)
        continue
    part = re.match(r"specs/parts/p(\d+(?:\.\d+)*)\b", path)
    hits = {p for prefix in code_paths(text) if prefix for p in paths
            if p == prefix or p.startswith(prefix + "/")} if part else set()
    matched.update(hits)
    owner = bool(part and (hits or path in paths or "P" + part[1] in declared))
    if owner:
        owners.add(path)
        citations.update(re.findall(r"\b[DC]-\d+\b", text))
    if not owner and path not in paths:
        continue
    if path in paths and path not in changes:
        changes[path] = list(touches(path))
    spans = changes.get(path, [])
    for a, b, body in sections(data):
        touched = any(side == rev and lo <= b and hi >= a for side, lo, hi in spans)
        if owner or touched:
            candidates[rev, path, a, b] = ("edited" if touched else "owner", body)

# Resolve one hop from the affected parts using the builder's checked ID inventories.
for rev, material, items in ((base, ctx / "base", ctx / "base-items"), (head, ctx / "material", ctx / "items")):
    if not items.exists():
        items = ctx / "items"
    ids = {}
    for row in items.read_text(errors="replace").split("\n"):
        fields = row.split("\x1f")
        if len(fields) == 7 and fields[0] in citations:
            ids.setdefault(fields[0], []).append(fields[-1])
    for key in sorted(citations):
        if len(ids.get(key, [])) != 1:
            missing.add(f"{rev[:8]}:{key}")
            continue
        path, _, line = ids[key][0].rpartition(":")
        if not path.startswith("specs/") or ".." in Path(path).parts or not line.isdigit():
            missing.add(key)
            continue
        try:
            for a, b, body in sections((material / path).read_bytes()):
                if a <= int(line) <= b:
                    candidates.setdefault((rev, path, a, b), (key, body))
                    break
            else:
                missing.add(key)
        except (FileNotFoundError, UnicodeError):
            missing.add(key)

unmapped = [p for p in paths if p not in matched and not p.startswith("specs/")]
index = ["revision\tpath\tfirst\tlast\treason\tsection"]
unique = {}
for (rev, path, a, b), (why, body) in candidates.items():
    if (path, a, b, body) in unique:
        continue
    unique[path, a, b, body] = (rev, why)
    title = body.partition("\n")[0].replace("\t", " ") if body.startswith("#") else ""
    index.append(f"{rev}\t{path}\t{a}\t{b}\t{why}\t{title}")
index.extend(f"-\t{p}\t-\t-\tunmapped\t-" for p in unmapped)
index.extend(f"-\t{p}\t-\t-\tunresolved\t-" for p in sorted(missing))
write("sections.tsv", "\n".join(index) + "\n")

keywords = {"security": r"auth|storage|secur|privac|trust|access|encrypt|secret|permission",
            "test": r"test|verification|acceptance|check|failure",
            "architecture": r"interface|component|dependenc|invariant|decision",
            "design": r"design|journey|experience|decision|interface"}
for lens in lenses:
    reports = prior.get(lens, [])
    title = f"# {lens} · {head}\n\n"
    if len(reports) == 1:
        file, verdict = reports[0]
        title += f"Prior {old_base}..{since}: {verdict} ({file}); verify provenance and resolve every finding. No approval carry.\n"
    if delta != "full" and len(reports) == 1 and not fallback:
        title += ("Start at delta.patch including resolutions. Check index.md → Package bindings. "
                  "Only confirm with verified prior coverage and permission; otherwise read diff.patch in full.\n")
    else:
        title += "Full review: diff.patch. No verified shortcut; check all earlier findings.\n"
    if delta != "full":
        title += "Section hints cover the delta only; use the full sources for wider review.\n"
    title += ("Read focus/core.md. Request extra path#section by revision. "
              "Use focus/sections.tsv for omitted spans and gaps.\n")
    entries = []
    for path in sorted(owners):
        entries.append((1, "Owner: " + path))
    for path in paths:
        if lens == "test" and re.search(r"test|spec[./]|fixture", path, re.I):
            entries.append((0, "Test change: " + path))
    for (path, a, b, body), (rev, why) in unique.items():
        relevant = lens in keywords and re.search(keywords[lens], path + "\n" + body, re.I)
        rank = 0 if why == "edited" else 2 if relevant else 3 if why.startswith(("D-", "C-")) else 4
        if lens in ("test", "security") and rank == 4 and a != 1:
            continue
        entries.append((rank, f"{why} · {rev}:{path}:{a}-{b}\n{body}"))
    text = ""
    shown = 0
    for _, entry in sorted(entries):
        if size(title) + size(text) + size(entry) + 200 <= CAP:
            text += "\n" + entry + "\n"
            shown += 1
    summary = (f"Showing {shown}/{len(entries)} ranked entries; {len(unmapped)} unmapped paths, "
               f"{len(missing)} unresolved sources. Check missing coverage before judging.\n")
    view = title + summary + text
    if size(view) > CAP:
        sys.exit("Focused view over budget")
    write(f"lens-{lens}.md", view)
write("round.json", json.dumps(dict(change=change, base=base, head=head, since=since or None,
      round=pkg.name, lenses=lenses, built=datetime.datetime.now(datetime.timezone.utc).isoformat())) + "\n")
PY
}
