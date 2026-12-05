"""Evaluate open change record hygiene and count explicit merged PR attribution."""

from collections import Counter
from datetime import date
import json
import os
import re
import subprocess
import sys


SEP = "\x1f"
HEADING = re.compile(r"^(#{1,6})[ \t]+(.+?)\s*#*\s*$")
BULLET = re.compile(r"^[ \t]*[-+*][ \t]+")
TASK_ID = r"T-?[0-9]+"
DELIVERED = re.compile(
    r"^(?:delivered:|\[delivered\]|\(delivered\))"
    rf"|(?:^{TASK_ID}:?[ \t]+|[ \t]+[—–-][ \t]+|\s+[\[(])"
    r"delivered(?:$|[)\]:.;,#]|\s+(?:in|via|by|PR)\b|\s+[#\[])", re.I
)
TASK_HEADING = re.compile(
    rf"\b(?:{TASK_ID}|task[ \t]+[0-9]+)\b.*\b(?:plan|execution|round)\b"
    rf"|\b(?:plan|execution|round)\b.*\b(?:{TASK_ID}|task[ \t]+[0-9]+)\b", re.I
)
ROUND = r"(?:review[ -]+)?round[ \t]+[0-9]+\b"
REVIEW_HEADING = re.compile(
    rf"^(?:reviews?$|review verdict\b|(?:PR[ \t]+#[0-9]+[ \t:—–-]+)?{ROUND})", re.I
)
REVIEW_SECTIONS = {"Approach", "Tasks", "State", "Review", "Reviews"}
REVIEW_NARRATIVE = re.compile(
    rf"^(?:{ROUND}|(?:review[ \t]+)?verdict[ \t]*:|"
    rf"reviews?[ \t]*:.*(?:\bPR\b|/pull/|\b(?:round|PASS|FAIL|APPROVED|CHANGES_REQUESTED)\b)|"
    rf"PR[ \t]+#[0-9]+[ \t]+review\b)", re.I
)
REVIEW_ADVISORY = "Review verdict or round narrative; keep review details with the review evidence"


def hygiene(lines):
    section = ""
    state_line = reading = 0
    for row in lines:
        if row == "\n":
            continue
        number, kind, raw = row.rstrip("\n").split(SEP, 2)
        line = raw.split("<!--", 1)[0].rstrip()
        heading = HEADING.fullmatch(line) if kind != "example" else None
        if heading and len(heading[1]) <= 2:
            if state_line and reading > 50:
                yield "record-state", state_line, state_message(reading)
            section = heading[2] if len(heading[1]) == 2 else ""
            state_line = number if section == "State" else 0
            reading = 0
        if state_line:
            reading += max(1, (len(raw) + 99) // 100)
        if kind == "example" or not section:
            continue

        text = BULLET.sub("", line).replace("**", "")
        if heading:
            title = heading[2]
            if TASK_HEADING.search(title) or (
                section == "Tasks" and len(heading[1]) > 2 and
                title.lower() in {"plan", "execution", "execution plan"}
            ):
                yield ("record", number, "Task-level plan, execution or round heading; "
                       "keep the task outcome in Tasks and details with its evidence")
            elif REVIEW_HEADING.match(title) or (section in REVIEW_SECTIONS and title.lower() == "verdict"):
                yield "record", number, REVIEW_ADVISORY
        elif section == "Tasks" and kind == "task" and text.startswith(("[x]", "[X]")):
            yield "record", number, "Checked task; remove the delivered task line"
        elif section == "Tasks" and BULLET.match(line) and (
            kind == "task" or re.match(rf"^{TASK_ID}\b|^delivered:", text, re.I)
        ) and DELIVERED.search(re.sub(r"^\[ \][ \t]+", "", text)):
            yield "record", number, "Delivered task; remove the delivered task line"
        elif section in REVIEW_SECTIONS and REVIEW_NARRATIVE.match(text):
            yield "record", number, REVIEW_ADVISORY
    if state_line and reading > 50:
        yield "record-state", state_line, state_message(reading)


def state_message(reading):
    return (f"State has {reading} reading lines (limit 50); shorten superseded narrative, preserve "
            "attempts, authority and outcome checkpoints, and keep live obligations in an active home")


def threshold(value):
    if re.fullmatch(r"0|[1-9][0-9]*", value):
        return value
    return None


def above(value, limit):
    number = str(value)
    return limit is not None and value >= 0 and (len(number), number) > (len(limit), limit)


def threshold_advisories(opened, today, merged, max_age, max_prs):
    if merged == "unknown":
        return
    max_age, max_prs = threshold(max_age), threshold(max_prs)
    if max_age is not None and re.fullmatch(r"[0-9]{4}-[0-9]{2}-[0-9]{2}", opened):
        try:
            age = (date.fromisoformat(today) - date.fromisoformat(opened)).days
        except ValueError:
            pass
        else:
            if above(age, max_age):
                yield ("record", 1, f"Change has been open {age} days (limit {max_age}); "
                       "close it or split remaining work into children")
    if above(int(merged), max_prs):
        yield ("record", 1, f"Change has {merged} explicitly attributed merged PRs (limit {max_prs}); "
               "close it or split remaining work into children")


def merged_counts(raw, open_ids):
    repo, payload = raw.split("\n", 1)
    pages = json.loads(payload)
    if not isinstance(pages, list) or not pages:
        raise ValueError("missing pages")
    numbers, cursors = set(), set()
    counts = Counter()
    total = None
    for index, page in enumerate(pages):
        if page.get("errors"):
            raise ValueError("GraphQL errors")
        repository = page["data"]["repository"]
        connection = repository["pullRequests"]
        nodes, info = connection["nodes"], connection["pageInfo"]
        more = index < len(pages) - 1
        cursor = info["endCursor"]
        proposed = connection["totalCount"]
        if (repository["nameWithOwner"].lower() != repo.lower() or type(proposed) is not int
                or proposed < 0 or (total is not None and proposed != total)
                or not isinstance(nodes, list) or len(nodes) > 100 or info["hasNextPage"] is not more
                or (nodes and (not isinstance(cursor, str) or not cursor or cursor in cursors))
                or (not nodes and (more or index > 0 or cursor is not None))):
            raise ValueError("incomplete merged PR inventory")
        total = proposed
        cursors.add(cursor)
        for node in nodes:
            number, branch = node["number"], node["headRefName"]
            if type(number) is not int or number <= 0 or number in numbers or not isinstance(branch, str) or not branch:
                raise ValueError("invalid merged PR identity")
            numbers.add(number)
            if branch in open_ids:
                counts[branch] += 1
    if len(numbers) != total:
        raise ValueError("partial merged PR inventory")
    return counts


def main():
    mode, *args = sys.argv[1:]
    if mode == "doctor":
        path, *threshold_args = args
        for code, line, message in hygiene(sys.stdin):
            print(f"{code}{SEP}{path}:{line}: {message}")
        for code, line, message in threshold_advisories(*threshold_args):
            print(f"{code}{SEP}{path}:{line}: {message}")
        return 0

    bash, adapter, root = args
    try:
        output = subprocess.run(
            [bash, "-c", 'source "$1" && github_merged_pull_requests "$2"', "_", adapter, root],
            check=True, stdout=subprocess.PIPE, stderr=subprocess.DEVNULL,
            stdin=subprocess.DEVNULL, env=dict(os.environ, BASH_ENV="", GIT_NO_LAZY_FETCH="1"), timeout=20,
        ).stdout.decode("utf-8")
        open_ids = {row.partition(SEP)[0] for row in sys.stdin}
        counts = merged_counts(output, open_ids)
    except (OSError, subprocess.SubprocessError, ValueError, AttributeError, KeyError, TypeError):
        return 1
    print("known")
    for branch, count in sorted(counts.items()):
        print(f"{branch}{SEP}{count}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
