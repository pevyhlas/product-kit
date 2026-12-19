"""Model policy with symbolic fixture facts, then drive the installed gate on real Git trees."""

from dataclasses import dataclass, replace
from itertools import product
import json
import os
from pathlib import Path
import shutil
import subprocess
import sys


ROOT, SCRATCH = map(Path, sys.argv[1:])
KIT = ROOT / ".prdkit/scripts/bash"
CONFIG = ".prdkit/memory/config.md"
PARENT = "specs/changes/001-decision.md"
CHILD = "specs/changes/002-delivery.md"
LOG = ".prdkit/history/log/002-delivery.md"
LINK = f"**Implements**: {PARENT}#Tasks T001"
STEP = "**Step**: specified\n"
COMMENTED_STEP = "**Step**<!-- note -->: specified\n"
SEED = "decision-delivery-v1"


@dataclass(frozen=True)
class Case:
    setting: str = "unset"
    candidate_setting: str = ""
    layer: str = "L2"
    link: str = "valid"
    declared: int = 1
    open_keys: tuple = (1, 2)
    state: str = "pending"
    parent_fault: str = ""
    edit: str = "exact"
    history: str = ""
    pattern: str = "src/**"
    path: str = "src/item.txt"
    sibling: bool = False
    closed: bool = False
    runtime: bool = True
    path_floor: int = 0


def git(*args):
    return subprocess.check_output(["git", "-C", ROOT, *args], stderr=subprocess.PIPE).decode().strip()


def write(path, text):
    file = ROOT / path
    file.parent.mkdir(parents=True, exist_ok=True)
    file.write_bytes(text.encode() if isinstance(text, str) else text)


def commit(message):
    git("add", "-A")
    git("commit", "-qm", message, "--allow-empty")
    return git("rev-parse", "HEAD")


def pattern_covers(pattern, path):
    """Tiny independent recursive matcher for the fixture alphabet."""
    def component(pattern, name):
        if not pattern:
            return not name
        if pattern[0] == "*":
            return component(pattern[1:], name) or bool(name and component(pattern, name[1:]))
        return bool(name and (pattern[0] in {"?", name[0]}) and component(pattern[1:], name[1:]))

    def parts(pattern, name):
        if not pattern:
            return not name
        if pattern[0] == "**":
            return parts(pattern[1:], name) or bool(name and parts(pattern, name[1:]))
        return bool(name and component(pattern[0], name[0]) and parts(pattern[1:], name[1:]))

    return parts(pattern.split("/"), path.split("/"))


PATHS = {
    "L0": "specs/product/requirements.md",
    "L1": "specs/architecture/design.md",
    "L2": "specs/parts/p1-name.md",
    "mixed": "specs/SPEC.md",
    "policy": ".github/workflows/local.yml",
}


# The gate's config-key grammar: the key, optional emphasis or spaces ([ *_]*), then a boundary.
# Every routed spelling except the exact "- key: off|on" row is a malformed setting; a key that
# continues past the decoration with any other character is a distinct key the gate ignores.
LAYER_KEY = "review-layer-floors"
DECORATIONS = {"plain": ("", ""), "bold": ("**", "**"), "underline-bold": ("__", "__"), "star": ("", "*"),
               "underscore": ("", "_"), "double-underscore": ("", "__"), "space": ("", " ")}
BOUNDARIES = {"colon": ": on", "equals": "= on", "space": " on", "tab": "\ton", "end": ""}
CONTINUATIONS = {"word": "notes: project notes", "dot": ".notes: project notes",
                 "hyphen": "-notes: project notes"}
LAYER_ROWS = {
    "unset": "", "off": f"- {LAYER_KEY}: off\n", "on": f"- {LAYER_KEY}: on\n",
    "invalid-value": f"- {LAYER_KEY}: invalid\n", "invalid-blank": f"- {LAYER_KEY}:\n",
    "invalid-duplicate": f"- {LAYER_KEY}: off\n- {LAYER_KEY}: on\n",
}
for (decoration, (before, after)), (boundary, tail) in product(DECORATIONS.items(), BOUNDARIES.items()):
    row = f"- {before}{LAYER_KEY}{after}{tail}\n"
    if row != LAYER_ROWS["on"]:
        LAYER_ROWS[f"invalid-key-{decoration}-{boundary}"] = row
for (decoration, (before, after)), (continuation, tail) in product(DECORATIONS.items(), CONTINUATIONS.items()):
    if not after.isspace():
        LAYER_ROWS[f"distinct-{decoration}-{continuation}"] = f"- {before}{LAYER_KEY}{after}{tail}\n"


def expected(case):
    floor = 3 if case.layer == "L0" or case.sibling else 0
    if case.setting == "on" and case.layer == "L1":
        floor = 3
    needs_proof = case.declared < 3 and (
        case.link not in {"absent", "hidden"} or case.setting == "on" and case.layer in {"L2", "mixed"})
    reason = None
    proof = False
    if needs_proof:
        if case.link in {"absent", "hidden"}:
            reason = "link-required"
        elif case.link != "valid":
            reason = "invalid-link"
        elif case.declared == 0:
            reason = "unsupported-tier"
        elif case.history == "shallow":
            reason = "unbound-range"
        elif not case.runtime or case.history == "diff-failed":
            reason = "proof-unavailable"
        elif case.parent_fault:
            reason = case.parent_fault.split(":")[0]
        elif 1 not in case.open_keys:
            reason = "task-not-open"
        elif case.edit != "exact" or case.history in {"third", "mode", "absent", "merge-resolution"}:
            reason = "parent-edit"
        elif case.layer in {"L0", "L1", "mixed", "policy"} or case.closed and case.history in {"log-change", "log-early"}:
            reason = "protected-path"
        elif case.layer == "none":
            reason = "no-delivery-path"
        elif case.history == "rename-out" or case.layer == "code" and not pattern_covers(case.pattern, case.path):
            reason = "outside-bounds"
        proof = not reason
        if not proof:
            floor = 3
    if case.edit != "no-parent" and not proof:
        floor = 3
    refused = case.declared < floor or case.setting.startswith("invalid-")
    return int(refused), max(case.declared, floor, case.path_floor), needs_proof, reason


def parent_text(case):
    bounds = json.dumps([case.pattern, "specs/**", ".github/workflows/**", ".prdkit/**"])
    tasks = [f"- [ ] T{key:03} Deliver outcome {key}.\n" for key in case.open_keys]
    lines = [
        "# Change: Decision\n", "\n**Tier**: T3\n\n",
        "## Bounds\n", f"- Delivery paths: {bounds}\n", "- Keep existing behavior.\n\n",
        "## Stays owner\n", "- Owner retains approval of changes to the promise.\n\n",
        "## Escalate if\n", "- The promise needs to change.\n\n",
        "## Tasks\n", *tasks, "\n",
        "## State\n", STEP, f"**Feature status**: {case.state}\n",
        "**Waiting on**: nothing\n", "**Next**: deliver the approved tasks\n",
    ]
    return "".join(lines)


def malformed(case, original):
    change = case.parent_fault.partition(":")[2]
    substitutions = {
        "tier": ("**Tier**: T3", "**Tier**: T2"),
        "step-duplicate": (STEP, STEP * 2),
        "step-fenced": (STEP, f"~~~example\n{STEP}~~~\n{COMMENTED_STEP}"),
        "step-commented": (STEP, f"<!--\n{STEP}-->\n{COMMENTED_STEP}"),
        "step-raw-duplicate": (STEP, f"<!--\n{STEP}-->\n{STEP}"),
        "step-visible-duplicate": (STEP, STEP + COMMENTED_STEP),
        "step-outside": ("## State\n" + STEP, STEP + "## State\n"),
        "step-outside-hidden": ("## State\n" + STEP, f"<!--\n{STEP}-->\n## State\n{COMMENTED_STEP}"),
        "owner": ("- Owner retains approval of changes to the promise.\n", "<!-- - Owner retains approval. -->\n"),
        "section": ("## State", "## State\n\n## State"),
        "subsection": ("**Feature status**: pending", "### Notes\n**Feature status**: pending"),
        "terminal": ("**Feature status**: pending", "**Feature status**: dropped"),
        "link": ("\n**Tier**: T3\n", "\n**Tier**: T3\n" + LINK + "\n"),
        "duplicate": ("## Tasks\n", "## Tasks\n- [ ] T001 Duplicate.\n"),
        "checked": ("- [ ] T001", "- [x] T001"),
        "hidden": ("- [ ] T001 Deliver outcome 1.", "<!--\n- [ ] T001 Deliver outcome 1.\n-->"),
        "outside": ("## Tasks\n", "- [ ] T006 Outside Tasks.\n## Tasks\n"),
        "nested": ("- [ ] T001", "  - [ ] T001"),
        "continuation": ("Deliver outcome 1.", "Deliver outcome 1.\n  more detail"),
        "delivered": ("Deliver outcome 1.", "Delivered in PR #7."),
        "invalid-glob": ('"src/**"', '"src/***/x"'),
        "repeated-glob": ('"src/**"', '"src/**", "src/**"'),
        "json": ('"src/**"', "1"),
        "missing-bounds": ("- Delivery paths:", "- Legacy paths:"),
        "repeated-bounds": ("- Keep existing behavior.", '- Delivery paths: ["src/**"]'),
        "nested-bounds": ("- Delivery paths:", "### Notes\n- Delivery paths:"),
    }
    if change in substitutions:
        before, after = substitutions[change]
        return original.replace(before, after)
    if change == "encoding":
        return original.encode() + b"\xff\n"
    if change == "framing":
        return original.replace("\n", "\r\n").encode()
    return original


def branch(case, base):
    git("checkout", "-q", "--detach", base)
    config = "## Configuration\n"
    config += LAYER_ROWS[case.setting]
    if case.path_floor:
        policy = json.dumps({"paths": [{"glob": "**", "min_tier": f"T{case.path_floor}"}]})
        config += f"- review-path-policy: {policy}\n"
    write(CONFIG, config)
    original = parent_text(case)
    fault = case.parent_fault.partition(":")[2]
    if fault != "missing":
        if fault == "symlink":
            (ROOT / PARENT).parent.mkdir(parents=True, exist_ok=True)
            (ROOT / PARENT).symlink_to("another.md")
        else:
            write(PARENT, malformed(case, original))
        if fault == "mode":
            (ROOT / PARENT).chmod(0o755)
    if case.history == "rename-out":
        write("old.txt", "a file moved into bounds\n")
    target = commit("trusted target")
    git("update-ref", "refs/heads/main", target)
    if case.history == "stale":
        write(PARENT, original + "\nTarget amended the decision.\n")
        git("update-ref", "refs/heads/main", commit("amend on target"))
        git("checkout", "-q", "--detach", target)
    carrier = f"# Change: Delivery\n\n**Tier**: T{case.declared}\n"
    links = {
        "valid": LINK, "absent": "", "hidden": f"Text <!--\n{LINK}\n-->\n~~~note\n{LINK}\n~~~",
        "duplicate": f"{LINK}\n{LINK}", "unknown": LINK.replace("#Tasks", "#tasks"),
        "self": LINK.replace(PARENT, CHILD), "malformed": LINK.replace(": ", ":  "),
        "misplaced": f"## Notes\n{LINK}",
    }
    write(CHILD, f"{carrier}{links[case.link]}\n## State\n**Step**: review\n")
    if case.history == "rename-out":
        (ROOT / case.path).parent.mkdir(parents=True, exist_ok=True)
        git("mv", "old.txt", case.path)
    elif case.layer != "none":
        write(PATHS.get(case.layer, case.path), "delivery\n")
    if case.history == "third":
        write(PARENT, original + "An intermediate decision change.\n")
    elif case.history == "mode":
        (ROOT / PARENT).chmod(0o755)
    elif case.history == "absent":
        (ROOT / PARENT).unlink()
    if case.history in {"third", "mode", "absent", "two-state", "sync"}:
        commit("intermediate history")
    if case.history == "sync":
        branch_tip = git("rev-parse", "HEAD")
        git("checkout", "-q", "--detach", target)
        write("notes/sync.txt", "target import\n")
        git("update-ref", "refs/heads/main", commit("advance target"))
        git("checkout", "-q", "--detach", branch_tip)
        git("merge", "-q", "--no-edit", "main")
    remaining = [key for key in case.open_keys if key != 1]
    # Keep malformed Step text in both blobs so the only parent delta is progress.
    final = malformed(case, original) if fault.startswith("step-") else original
    if case.edit != "status-only":
        final = final.replace("- [ ] T001 Deliver outcome 1.\n", "")
    final = final.replace(f"**Feature status**: {case.state}", "**Feature status**: " +
                          ("in-progress" if remaining and case.edit not in {"wrong-status", "status-only"}
                           else "complete"))
    if case.history == "two-state":
        write(PARENT, final)
        commit("expected state")
        write(PARENT, original)
        commit("restore original state")
    if case.history == "merge-resolution":
        write(PARENT, final)
        branch_tip = commit("expected state on one side")
        git("checkout", "-q", "--detach", target)
        write("notes/side.txt", "a candidate-side change\n")
        side = commit("candidate-only side")
        git("checkout", "-q", "--detach", branch_tip)
        git("merge", "-q", "--no-ff", "--no-commit", side)
        write(PARENT, final + "A third version in the merge resolution.\n")
        commit("record merge resolution")
    if case.sibling:
        write("specs/changes/003-sibling.md", original)
        commit("introduce sibling with identical bytes")
        (ROOT / "specs/changes/003-sibling.md").unlink()
    if case.edit != "no-parent":
        if (ROOT / PARENT).is_symlink():
            (ROOT / PARENT).unlink()
        write(PARENT, final + ("Additional edit.\n" if case.edit == "extra" else ""))
        (ROOT / PARENT).chmod(0o644)
    if case.closed:
        if case.history == "log-early":
            write(LOG, "- 2026-01-02 002-delivery: Claimed before closing\n")
        commit("deliver")
        (ROOT / CHILD).unlink()
        write(LOG, "- 2026-01-02 002-delivery: Deliver outcome\n")
        commit("close carrier")
        if case.history == "log-change":
            write(LOG, "- 2026-01-02 002-delivery: Edit closing evidence later\n")
    if case.candidate_setting:
        write(CONFIG, "## Configuration\n" + LAYER_ROWS[case.candidate_setting])
    return git("rev-parse", "main"), commit("delivery head")


def gate(head, runtime=True, history=""):
    env = dict(os.environ)
    if not runtime:
        env["PATH"] = str(SCRATCH / "unavailable") + os.pathsep + env["PATH"]
    if history == "diff-failed":
        env["PATH"] = str(SCRATCH / "failed-diff") + os.pathsep + env["PATH"]
    try:
        result = subprocess.run(["bash", KIT / "check-review.sh", "--json", "--head", head, "002-delivery"],
                                cwd=ROOT, capture_output=True, env=env, encoding="utf-8")
    except UnicodeDecodeError as exc:
        raise AssertionError(f"Gate output must be valid UTF-8: {exc.object!r}") from exc
    return result.returncode, json.loads(result.stdout)


def compare(case, base):
    target, head = branch(case, base)
    start = git("merge-base", target, head)
    shallow = ROOT / ".git/shallow"
    try:
        if case.history == "shallow":
            shallow.write_text(head + "\n")
        code, result = gate(head, case.runtime, case.history)
        required = expected(case)
        proof = result.get("decision_delivery")
        found = (code, int(result["tier"][1]), bool(proof), proof and proof["reason"])
        assert found == required, (required, found, result)
        assert result["authority"] == "structural", result
        layer_findings = [problem for problem in result["problems"] if "review-layer-floors" in problem]
        assert len(layer_findings) == int(case.setting.startswith("invalid-")), result
        if case.setting.startswith("invalid-"):
            assert result["review_tier"] == dict(tier=None, required_lenses=None, owner_approval_required=None), result
            assert result["owner_decision"] == dict(advisory=True, status="unproven", reason="unresolved-review-tier"), result
        elif case.link == "absent" and case.layer in {"L1", "L2"}:
            assert result["review_tier"] == dict(tier=f"T{required[1]}", required_lenses=[],
                                                 owner_approval_required=required[1] == 3), result
        if case.parent_fault.startswith("parent-ineligible:step-"):
            assert any("but its floor is T3" in problem and PARENT in problem
                       for problem in result["problems"]), result
        if proof and proof["status"] == "verified":
            assert proof == dict(status="verified", reason=None, parent=PARENT, task="T001",
                                 target=target, head=head, parent_blob=git("rev-parse", f"{target}:{PARENT}")), proof
    except (AssertionError, KeyError, ValueError) as exc:
        raise AssertionError(f"{SEED} {case!r}: P=T={target} S={start} H={head}\n{exc}") from exc
    finally:
        shallow.unlink(missing_ok=True)


def cases():
    yield Case()
    for setting, layer in product(("unset", "off", "on"), PATHS):
        if layer != "policy":
            for link in ("absent", "valid"):
                yield Case(setting=setting, layer=layer, link=link, edit="no-parent" if link == "absent" else "exact",
                           candidate_setting="on" if setting != "on" and link == "absent" else "")
    for setting in (key for key in LAYER_ROWS if key.startswith(("invalid-", "distinct-"))):
        yield Case(setting=setting, layer="code", path="docs/item.md", link="absent", declared=2, edit="no-parent")
    for setting, layer in product(("invalid-value", "invalid-duplicate"), ("L1", "L2")):
        yield Case(setting=setting, layer=layer, link="absent", declared=2, edit="no-parent")
    yield Case(setting="on", candidate_setting="off", link="absent", declared=2, edit="no-parent")
    for link in ("duplicate", "unknown", "self", "malformed", "misplaced", "hidden"):
        yield Case(link=link, edit="no-parent" if link == "hidden" else "exact",
                   candidate_setting="on" if link == "hidden" else "")
    yield Case(declared=0)
    yield Case(declared=3, link="misplaced", edit="extra", runtime=False)
    yield Case(runtime=False)
    yield Case(runtime=False, link="absent", edit="no-parent", candidate_setting="on")
    yield Case(layer="policy")
    yield Case(layer="none")
    yield Case(layer="code", path_floor=2)
    yield Case(setting="on", declared=2)
    for fault in (
        "parent-missing:missing", "parent-unreadable:mode", "parent-unreadable:encoding",
        "parent-unreadable:symlink", "parent-unreadable:framing",
        *("parent-ineligible:" + item for item in ("tier", "owner", "section", "subsection", "terminal", "link")),
        *("parent-ineligible:step-" + item for item in ("duplicate", "fenced", "commented", "raw-duplicate",
                                                       "visible-duplicate", "outside", "outside-hidden")),
        *("task-not-open:" + item for item in ("duplicate", "checked", "hidden", "outside", "nested", "continuation", "delivered")),
        *("invalid-bounds:" + item for item in ("invalid-glob", "repeated-glob", "json", "missing-bounds", "repeated-bounds", "nested-bounds")),
    ):
        yield Case(parent_fault=fault)
    for history in ("third", "mode", "absent", "two-state", "sync", "merge-resolution", "shallow", "diff-failed"):
        yield Case(history=history, open_keys=(1,))
    yield Case(parent_fault="parent-baseline:stale", history="stale")
    yield Case(open_keys=(2,))
    yield Case(state="in-progress", open_keys=(1, 5))
    yield Case(sibling=True)
    yield Case(closed=True)
    yield Case(closed=True, history="log-change")
    yield Case(closed=True, history="log-early")
    yield Case(edit="extra")
    yield Case(edit="wrong-status")
    yield Case(edit="status-only")
    for pattern, path in product(("src/*/a?.txt", "src/**/a?.txt"),
                                 ("src/ax.txt", "src/x/ax.txt", "src/x/y/ax.txt", "src/x/abx.txt")):
        yield Case(layer="code", pattern=pattern, path=path)
    yield Case(layer="code", path="src/odd\npath/space %0A.txt")
    yield Case(layer="code", history="rename-out")


def main():
    base = commit("installed")
    unavailable = SCRATCH / "unavailable"
    unavailable.mkdir()
    for name in ("python3", "gh", "jq"):
        stub = unavailable / name
        stub.write_text("#!/bin/sh\nexit 127\n")
        stub.chmod(0o755)
    failed_diff = SCRATCH / "failed-diff"
    failed_diff.mkdir()
    stub = failed_diff / "git"
    stub.write_text("""#!/bin/sh
for arg do
    if [ "$arg" = --name-status ]; then printf 'M\\000src/item.txt'; exit 0; fi
done
exec "$REAL_FIXTURE_GIT" "$@"
""")
    stub.chmod(0o755)
    os.environ["REAL_FIXTURE_GIT"] = shutil.which("git")
    failed = total = 0
    for case in cases():
        total += 1
        try:
            compare(case, base)
        except AssertionError as exc:
            print(exc)
            failed += 1
    print(f"{total - failed}/{total} generated Git cases passed")
    if failed:
        sys.exit(1)


if __name__ == "__main__":
    main()
