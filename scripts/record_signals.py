"""Evaluate open change record hygiene, task escalations and merged PR attribution."""

from collections import Counter
from datetime import date
import json
import os
from pathlib import Path
import re
import subprocess
import sys


SEP = "\x1f"
HEADING = re.compile(r"^ {0,3}(#{1,6})(?=[ \t]|$)(.*)$")
BULLET = re.compile(r"^[ \t]*[-+*][ \t]+")
CHECKBOX = re.compile(r"^\[([ xX])\][ \t]+(\S.*)$")
PART = re.compile(r"^\(P[0-9]+(?:\.[0-9]+){0,2}\)[ \t]+")
# Any line that starts with a fence delimiter, at any indentation and with any annotation,
# opens an example, so nested and annotated examples stay protected.
FENCE = re.compile(r"^[ \t]*(`{3,}|~{3,})(.*)$")
CODE_INDENT = re.compile(r"^(?: {4}| {0,3}\t)")
INLINE_TOKEN = re.compile(r"\\[\\`<]|(?<!`)`+(?!`)|<!--")
BACKTICKS = re.compile(r"`+")
TASK_ID = r"T-?[0-9]+"
NUMBERED_TASK = re.compile(rf"^({TASK_ID})\b")
OWNER_WAIT = re.compile(rf"owner: +({TASK_ID}(?:, *{TASK_ID})*)")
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


def without_comments(line):
    """Keep prose outside inline comments and report an unclosed comment."""
    start = pos = 0
    visible = []
    while True:
        token = INLINE_TOKEN.search(line, pos)
        if not token:
            return "".join(visible) + line[start:], False
        pos = token.end()
        if token[0].startswith("`"):
            for end in BACKTICKS.finditer(line, pos):
                if end[0] == token[0]:
                    pos = end.end()
                    break
        elif token[0] == "<!--":
            visible.append(line[start:token.start()])
            end = line.find("-->", pos)
            if end == -1:
                return "".join(visible), True
            start = pos = end + 3


def still_open(line):
    """A line inside or opening a comment hides it all; the last opener decides what follows."""
    return line.rfind("<!--") > line.rfind("-->")


def visible_lines(lines):
    fence = ""
    comment = paragraph = indented = False
    blanks = []
    for number, row in enumerate(lines, 1):
        line = row.rstrip("\n")
        if comment:
            comment = "-->" not in line or still_open(line)
            continue
        marker = FENCE.fullmatch(line)
        if fence:
            if marker and marker[1].startswith(fence) and not marker[2].strip(" \t"):
                fence = ""
            continue
        if indented and not line.strip(" \t"):
            blanks.append((number, line))
            continue
        if marker:
            fence = marker[1]
            paragraph = indented = False
            blanks.clear()
            continue
        if not paragraph and CODE_INDENT.match(line) and line.strip(" \t"):
            indented = True
            blanks.clear()
            continue
        yield from blanks
        blanks.clear()
        indented = False
        if line.lstrip(" \t").startswith("<!--"):
            comment = still_open(line)
            paragraph = False
            continue
        if "<!--" in line:
            line, comment = without_comments(line)
        paragraph = bool(line.strip(" \t")) and not HEADING.fullmatch(line)
        yield number, line
    yield from blanks


def record_lines(lines):
    section = ""
    for number, raw in visible_lines(lines):
        heading = HEADING.fullmatch(raw.rstrip())
        level = len(heading[1]) if heading else 0
        title = re.sub(r"[ \t]+#+$", "", heading[2]).strip(" \t") if heading else ""
        if level in (1, 2):
            section = title if level == 2 else ""
        yield number, raw, section, level, title


def task_line(line):
    bullet = BULLET.match(line)
    body = line[bullet.end():] if bullet else line
    task = CHECKBOX.fullmatch(body) if bullet else None
    text = body.replace("**", "")
    task_text = PART.sub("", task[2]).replace("**", "") if task else text
    return bullet, text, task, task_text


def hygiene(lines):
    state_line = reading = 0
    for number, raw, section, level, title in record_lines(lines):
        if level in (1, 2):
            if state_line and reading > 50:
                yield "record-state", state_line, state_message(reading)
            state_line = number if section == "State" else 0
            reading = 0
        if state_line:
            reading += max(1, (len(raw) + 99) // 100)
        if not section:
            continue

        if level:
            if section == "State" and level == 3 and title == "Outcome checkpoint":
                yield "checkpoint", number, ""
            elif TASK_HEADING.search(title) or (
                section == "Tasks" and level > 2 and
                title.lower() in {"plan", "execution", "execution plan"}
            ):
                yield ("record", number, "Task-level plan, execution or round heading; "
                       "keep the task outcome in Tasks and details with its evidence")
            elif REVIEW_HEADING.match(title) or (section in REVIEW_SECTIONS and title.lower() == "verdict"):
                yield "record", number, REVIEW_ADVISORY
            continue

        bullet, text, task, task_text = task_line(raw.rstrip())
        if section == "Tasks" and task and task[1] != " ":
            yield "record", number, "Checked task; remove the delivered task line"
        elif section == "Tasks" and bullet and (
            task or re.match(rf"^{TASK_ID}\b|^delivered:", text, re.I)
        ) and DELIVERED.search(task_text):
            yield "record", number, "Delivered task; remove the delivered task line"
        elif section in REVIEW_SECTIONS and REVIEW_NARRATIVE.match(text):
            yield "record", number, REVIEW_ADVISORY
    if state_line and reading > 50:
        yield "record-state", state_line, state_message(reading)


def state_message(reading):
    return (f"State has {reading} reading lines (limit 50); shorten superseded narrative, preserve "
            "attempts, authority and outcome checkpoints, and keep live obligations in an active home")


def open_numbered_tasks(path):
    with path.open(encoding="utf-8", newline="\n") as record:
        for _, raw, section, level, _ in record_lines(record):
            if section != "Tasks" or level:
                continue
            _, _, task, text = task_line(raw.rstrip())
            match = NUMBERED_TASK.match(text)
            if task and task[1] == " " and match and not DELIVERED.search(text):
                yield match[1]


def inbox_escalations(raw, root, doctor):
    inbox, changes = raw.split("\n\n", 1)
    targets = {}
    for row in inbox.split("\n"):
        if not row:
            continue
        fields = row.split(SEP)
        if fields[3] == "open" and fields[11]:
            change, task = fields[11].split()
            targets.setdefault(change, {}).setdefault(task, []).append((fields[0], fields[4]))
    for row in changes.split("\n"):
        if not row:
            continue
        fields = row.split(SEP)
        change, waiting, location = fields[0], fields[4], fields[-1]
        linked = targets.pop(change, {})
        marked = OWNER_WAIT.fullmatch(waiting) if doctor else None
        if not linked and not marked:
            continue
        path = Path(location) / "specs" / "changes" / f"{change}.md"
        tasks = set(open_numbered_tasks(Path(root) / path))
        if not doctor:
            blocked = " ".join(task for task in linked if task in tasks)
            if blocked:
                yield f"{change}{SEP}{blocked}"
            continue
        for task in dict.fromkeys(marked[1].replace(",", " ").split() if marked else []):
            if task in tasks and task not in linked:
                yield (f"{path}: {task} is waiting on the owner with no open escalation; "
                       "add the owner question or update Waiting on")
        targets[change] = {task: items for task, items in linked.items() if task not in tasks}
    if doctor:
        for change, linked in targets.items():
            for task, items in linked.items():
                for line, title in items:
                    yield (f"Owner inbox specs/inbox.md:{line}: {title} blocks {change} {task}, "
                           "which is not an open task; update Blocks or reconcile the escalation")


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
    if mode == "escalations":
        root, report = args
        for row in inbox_escalations(sys.stdin.read(), root, report == "doctor"):
            print(row)
        return 0
    if mode in {"doctor", "thresholds"}:
        path, *values = args
        advisories = hygiene(sys.stdin) if mode == "doctor" else threshold_advisories(*values)
        for code, line, message in advisories:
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
