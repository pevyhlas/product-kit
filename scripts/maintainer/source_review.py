#!/usr/bin/env python3
# Invariants:
# Only P's source driver and committed integration policy determine obligations.
# The PR range proves record provenance. A close never shortens the reviewed diff.
# No checkout of H, execution of candidate code, approvals or host credentials.
#
# Threat model:
# The declaration, paths, trees, history and log locators are untrusted. The
# caller supplies a trusted P checkout and fresh, independently fetched objects.

"""Advisory source review over a bound Git range, independent of the host."""

import json
import re
import sys

from source_probe import ROOT, Refusal

sys.path.insert(0, str(ROOT / "scripts"))
from record_signals import CHANGE_ID


def require(condition, reason):
    if not condition:
        raise Refusal(reason)


def declaration(body):
    """Reserve Change: lines even in examples. Never carry arbitrary body text."""
    if body is None:
        return "missing", ""
    if not isinstance(body, str):
        return "unavailable", ""
    lines = [line for line in body.replace("\r\n", "\n").split("\n") if line.lstrip().startswith("Change:")]
    if not lines:
        return "missing", ""
    if len(lines) != 1:
        return "ambiguous", ""
    change = lines[0].removeprefix("Change: ")
    if len(change) > 252 or not CHANGE_ID.fullmatch(change):
        return "invalid", ""
    return "declared", change


def check_identity(work, repo, change, policy, start):
    # Reuse the allocator's live and compacted reservations, including a main
    # advance after the branch point. A numeric key reserves the whole number.
    claims = work.run("bash", "-ec", r'''
        set -o pipefail
        source scripts/common.sh
        source scripts/spec-lib.sh
        is_change_id "$2"
        for at in "$3" "$4"; do
            spec_number_claims_at "$1" "$at"
            index=$(spec_archive_log_details_at "$1" "$at")
            if spec_archive_log_covers "${index%%"$SPEC_SEP"*}" "$2"; then
                printf 'committed archive %s\n' "$2"
            fi
        done
    ''', "source-review", repo, change, policy, start, cwd=ROOT, error="identity-unavailable")

    def key(name):
        number = name.partition(b"-")[0]
        return int(number) if number.isdigit() and len(number) >= 3 else name

    for row in claims.splitlines():
        _, _, name = row.split()
        require(key(name) != key(change.encode()), "change-already-used")


def record_origin(work, repo, policy, start, head, change):
    """One new source record, optionally closed by a two-path commit."""
    def git(*args):
        return work.git(repo, *args, error="history-unavailable")

    require(git("rev-parse", "--is-shallow-repository") == b"false\n", "history-shallow")
    require(git("merge-base", "--all", policy, head) == f"{start}\n".encode(), "range-mismatch")
    require(start != head, "range-empty")
    check_identity(work, repo, change, policy, start)
    record = f"specs/changes/{change}.md"
    log = f".prdkit/history/log/{change}.md"
    switches = ("--no-renames", "--no-ext-diff", "--no-textconv", "--ignore-submodules=none")
    history = git("rev-list", "--max-count=501", "--reverse", "--parents",
                  f"{start}..{head}").decode().splitlines()
    require(0 < len(history) <= 500, "history-size")
    previous = start
    opened, deletions, log_changes = [], [], []
    for row in history:
        commit, *parents = row.split()
        # Refuse non-linear provenance rather than guessing which parent closed.
        require(parents == [previous], "history-nonlinear")
        raw = git("diff-tree", "-r", "--no-commit-id", "--name-status", "-z", *switches,
                  previous, commit, "--", "specs/changes", ".prdkit/history")
        fields = raw.removesuffix(b"\0").split(b"\0") if raw else []
        for status, path in zip(fields[::2], fields[1::2], strict=True):
            require(path in (record.encode(), log.encode()), "change-conflict")
            if path == log.encode():
                log_changes.append((commit, status))
            elif status == b"D":
                deletions.append((commit, previous))
            elif status == b"A":
                opened.append(commit)
            else:
                require(status == b"M", "record-mode")
        previous = commit
    require(previous == head, "history-unavailable")
    require(len(deletions) <= 1 and len(opened) <= 1, "record-ambiguous")
    require(opened, "record-missing")
    close, at = deletions[0] if deletions else (None, head)
    require(log_changes == ([(close, b"A")] if close else []), "close-log")
    if close:
        paths = git("diff", "--name-only", "-z", *switches, at, close, "--")
        require(paths.split(b"\0") == [log.encode(), record.encode(), b""], "close-delta")
        entry = git("ls-tree", close, "--", log)
        require(entry.startswith(b"100644 blob ") and entry == git("ls-tree", head, "--", log),
                "close-log")
        row = git("cat-file", "blob", f"{close}:{log}").decode()
        require(len(row) <= 201 and row.count(" — commit ") == 1 and re.fullmatch(
            rf"- [0-9]{{4}}-[0-9]{{2}}-[0-9]{{2}} {change}: \S[^\r\n\0]* — commit {at}"
            r"(?: · \*\*Tags\*\*: [^\r\n\0]+)?\n", row), "close-locator")
    entry = git("ls-tree", at, "--", record)
    require(entry.startswith(b"100644 blob "), "record-mode")
    blob = entry.split()[2].decode()
    require(re.fullmatch(r"[a-f0-9]{40}", blob), "record-unavailable")
    return dict(at=at, blob=blob, close=close)


def evaluate(work, repo, policy, start, head, change):
    require(len(change) <= 252 and CHANGE_ID.fullmatch(change), "change-invalid")
    work.env["GIT_ALLOW_PROTOCOL"] = ""
    require(work.git(repo, "ls-tree", policy, "--", "memory/constitution.md",
                     error="policy-unavailable"), "constitution-missing")
    origin = record_origin(work, repo, policy, start, head, change)
    # The fresh object store, not P's shallow checkout, supplies both histories.
    # Its sole local branch pins main. H is only a --head argument; the working
    # directory, scripts and all Python imports remain in the trusted checkout.
    work.git(repo, "update-ref", "refs/heads/main", policy, "0" * 40, error="policy-ref")
    raw = work.run("env", f"GIT_DIR={repo}", f"GIT_WORK_TREE={ROOT}", "bash", "-c", r'''
        status=0
        bash scripts/maintainer/dev.sh check-review --json --diagnostics --head "$1" "$2" || status=$?
        printf '%s\n' "$status"
    ''', "source-review", head, change, cwd=ROOT, error="review-unavailable")
    lines = raw.splitlines()
    require(len(lines) == 2, "review-unavailable")
    report, status = lines
    result = json.loads(report)
    require((status, result["result"]) in ((b"0", "pass"), (b"1", "fail")), "review-unavailable")
    details = result["source_review"]
    require(result["authority"] == "structural" and result["base"] == "refs/heads/main"
            and result["policy_at"] == policy and result["head"] == head
            and result["change"] == change and details["start"] == start, "review-binding")
    require(result["record_at"] == (origin["close"] + "^" if origin["close"] else head),
            "record-binding")
    require(result["rigor"] in ("light", "full"), "constitution-invalid")
    require(details["config"] in ("configured", "defaults"), "config-unsupported")
    require(details["history_clean"], "record-history")
    require(details["declared"] in ("T0", "T1", "T2", "T3"), "record-tier")
    require(not details["t0_violation"], "docs-only-violation")
    # An under-declaration still has a useful computed minimum. Never interpret
    # any other structural failure as a complete set of obligations.
    raised = details["floor"] > details["declared"]
    require(status == (b"1" if raised else b"0") and len(result["problems"]) == int(raised)
            and result["tier"] == max(details["floor"], details["declared"]), "structure-refused")
    return dict(**origin, tier=result["tier"], rigor=result["rigor"], raised=raised,
                declared=details["declared"], rule=details["rule"], layers=details["layers"],
                config=details["config"])
