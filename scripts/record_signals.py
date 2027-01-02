"""Evaluate change record hygiene, task escalations and merged PR attribution."""

import argparse
from collections import Counter
from datetime import date
import hashlib
import json
import os
from pathlib import Path
import re
import selectors
import subprocess
import sys
import time


SEP = "\x1f"
CHANGE_ID = re.compile(
    r"[0-9]{3,}-[a-z0-9]+(?:-[a-z0-9]+)*|"
    r"[a-z0-9]+(?:-[a-z0-9]+)*-(?=[a-z0-9]*[0-9])(?=[a-z0-9]*[a-z])[0-9a-hjkmnp-tv-z]{2,6}"
)
HEADING = re.compile(r"^ {0,3}(#{1,6})(?=[ \t]|$)(.*)$")
BULLET = re.compile(r"^[ \t]*[-+*][ \t]+")
CHECKBOX = re.compile(r"^\[([ xX])\][ \t]+(\S.*)$")
PART = re.compile(r"^\((P[0-9]+(?:\.[0-9]+){0,2})\)[ \t]+")
SLUG = re.compile(r"[A-Za-z0-9](?:[A-Za-z0-9-]{0,37}[A-Za-z0-9])?/[A-Za-z0-9._-]{1,100}")
# Carrier metadata already strips the part prefix. The PR ends the task; a
# decision's usual trailing check name would make this locator unreadable.
CARRIER_TASK = re.compile(r"(T[0-9]{3})[ \t]+\S.* — PR: https://github\.com/([^/\s]+/[^/\s]+)/pull/([1-9][0-9]*)")
# Any line that starts with a fence delimiter, at any indentation and with any annotation,
# opens an example, so nested and annotated examples stay protected.
FENCE = re.compile(r"[ \t]*(`{3,}|~{3,})(.*)")
CODE_INDENT = re.compile(r"^(?: {4}| {0,3}\t)")
INLINE_TOKEN = re.compile(r"\\[\\`<]|(?<!`)`+(?!`)|<!--")
BACKTICKS = re.compile(r"`+")
TASK_ID = r"T-?[0-9]+"
NUMBERED_TASK = re.compile(rf"^({TASK_ID})\b")
DELIVERED = re.compile(
    r"^(?:delivered:|\[delivered\]|\(delivered\))"
    rf"|(?:^{TASK_ID}:?[ \t]+|[ \t][—–-][ \t]+|\s[\[(])"
    r"delivered(?:$|[)\]:.;,#]|\s+(?:in|via|by|PR)\b|\s+[#\[])", re.I
)
TASK_IN_HEADING = re.compile(rf"\b(?:{TASK_ID}|task[ \t]+[0-9]+)\b", re.I)
TASK_DETAIL = re.compile(r"\b(?:plan|execution|round)\b", re.I)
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

DEFAULT_STATE_LIMIT = 50
STATE_LIMIT = re.compile(r"0|[1-9][0-9]{0,8}")
TASK_POINTER = re.compile(r"\b[0-9a-f]{7,64}\b|#[0-9]+\b|/(?:pull|pulls|merge_requests)/[0-9]+\b", re.I)
MAX_DIFF_BYTES = 512 * 1024
MAX_RECORDS = 128
MAX_RECORD_BYTES = 128 * 1024
MAX_RECORD_LINES = 2000
MAX_BACKTICKS = 256
GIT_SECONDS = 10
OID = rb"(?:[0-9a-f]{40}|[0-9a-f]{64})"
RAW_ENTRY = re.compile(rb":[0-7]{6} ([0-7]{6}) " + OID + rb" (" + OID + rb") [AMT]")
RECORD_PATH = re.compile(rb"specs/changes/[^/]*\.md")

# Refusal patterns only. No HTML/container state is needed: the opener itself fails.
CONTAINER = re.compile(r"(?:>|(?:[-+*]|[0-9]{1,9}[.)])(?=[ \t]))[ \t]*")
HTML_BLOCK = re.compile(
    r"<!--|<\?|<![A-Z]|<!\[CDATA\["
    r"|<(?:pre|script|style|textarea)(?=[ \t>]|$)"
    r"|</?(?:address|article|aside|base|basefont|blockquote|body|caption|center|col|colgroup|dd|"
    r"details|dialog|dir|div|dl|dt|fieldset|figcaption|figure|footer|form|frame|frameset|h[1-6]|"
    r"head|header|hr|html|iframe|legend|li|link|main|menu|menuitem|nav|noframes|ol|optgroup|"
    r"option|p|param|search|section|summary|table|tbody|td|tfoot|th|thead|title|tr|track|ul)"
    r"(?=[ \t]|/?>|$)",
    re.I,
)
HTML_TAG_LINE = re.compile(
    r"</[a-z][a-z0-9-]*[ \t]*>[ \t]*"
    r"|<[a-z][a-z0-9-]*(?:[ \t]+[a-z_:][a-z0-9_.:-]*"
    r"""(?:[ \t]*=[ \t]*(?:"[^"]*"|'[^']*'|[^ \t"'=<>`]+))?)*[ \t]*/?>[ \t]*""",
    re.I,
)
FENCE_ADVISORY = "Code fence; move fenced examples or evidence out of the change record"
HTML_ADVISORY = "HTML block or multiline comment; use plain record text or a column-0 comment"


def markup_issue(line):
    start = len(line) - len(line.lstrip(" \t"))
    while True:
        container = CONTAINER.match(line, start)
        if not container:
            break
        start = container.end()
    if FENCE.fullmatch(line, start):
        return FENCE_ADVISORY
    if not line.startswith("<!--") and (HTML_BLOCK.match(line, start) or HTML_TAG_LINE.fullmatch(line, start)):
        return HTML_ADVISORY
    return None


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


def comment_continues(line, number, markup_findings):
    if markup_findings is None:
        # Legacy visibility lets another opener on the closing line continue the comment.
        return "-->" not in line or line.rfind("<!--") > line.rfind("-->")
    _, closing, trailing = line.partition("-->")
    if closing and trailing.strip(" \t"):
        markup_findings.append(("record", number, "Text after the first --> on a comment closing line; "
                                                  "move it to a separate line"))
    return not closing


def visible_lines(lines, markup_findings=None):
    fence = ""
    comment = paragraph = indented = False
    blanks = []
    for number, row in enumerate(lines, 1):
        line = row.rstrip("\n")
        if comment:
            comment = comment_continues(line, number, markup_findings)
            continue
        marker = FENCE.fullmatch(line)
        if fence:
            if marker and marker[1].startswith(fence) and not marker[2].strip(" \t"):
                fence = ""
            continue
        issue = markup_issue(line) if markup_findings is not None else None
        if issue:
            markup_findings.append(("record", number, issue))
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
            comment = comment_continues(line, number, markup_findings)
            paragraph = False
            continue
        if "<!--" in line:
            line, comment = without_comments(line)
            if comment and markup_findings is not None and not issue:
                markup_findings.append(("record", number, HTML_ADVISORY))
        paragraph = bool(line.strip(" \t")) and not HEADING.fullmatch(line)
        yield number, line
    yield from blanks


def record_lines(lines, markup_findings=None):
    section = ""
    for number, raw in visible_lines(lines, markup_findings):
        heading = HEADING.fullmatch(raw.rstrip())
        level = len(heading[1]) if heading else 0
        title = re.sub(r"(?<![ \t])[ \t]+#+$", "", heading[2]).strip(" \t") if heading else ""
        if level in (1, 2):
            section = title if level == 2 else ""
        yield number, raw, section, level, title


def repository_slug(value):
    return bool(SLUG.fullmatch(value)) and value.split("/")[1] not in {".", ".."} and not value.lower().endswith(".git")


def receiving_pr(body):
    match = CARRIER_TASK.fullmatch(body)
    return match if match and repository_slug(match[2]) else None


def task_line(line):
    bullet = BULLET.match(line)
    body = line[bullet.end():] if bullet else line
    task = CHECKBOX.fullmatch(body) if bullet else None
    text = body.replace("**", "")
    task_text = PART.sub("", task[2]).replace("**", "") if task else text
    return bullet, text, task, task_text


def task_advisory(text, task, task_text):
    if task and task[1] != " ":
        return "Checked task; remove the delivered task line"
    if (task or re.match(rf"^{TASK_ID}\b|^delivered:", text, re.I)) and DELIVERED.search(task_text):
        return "Delivered task; remove the delivered task line"
    return None


def hygiene(lines, state_limit=DEFAULT_STATE_LIMIT, task_pointers=False, markup_findings=None):
    state_line = reading = 0
    for number, raw, section, level, title in record_lines(lines, markup_findings):
        if level in (1, 2):
            if state_line and state_limit and reading > state_limit:
                yield "record-state", state_line, state_message(reading, state_limit)
            state_line = number if section == "State" else 0
            reading = 0
        if state_line:
            reading += max(1, (len(raw) + 99) // 100)
        if not section:
            continue

        if level:
            if section == "State" and level == 3 and title == "Outcome checkpoint":
                yield "checkpoint", number, ""
            elif (TASK_IN_HEADING.search(title) and TASK_DETAIL.search(title)) or (
                section == "Tasks" and level > 2 and
                title.lower() in {"plan", "execution", "execution plan"}
            ):
                yield ("record", number, "Task-level plan, execution or round heading; "
                       "keep the task outcome in Tasks and details with its evidence")
            elif REVIEW_HEADING.match(title) or (section in REVIEW_SECTIONS and title.lower() == "verdict"):
                yield "record", number, REVIEW_ADVISORY
            continue

        bullet, text, task, task_text = task_line(raw.rstrip())
        issue = task_advisory(text, task, task_text) if section == "Tasks" and bullet else None
        if issue:
            yield "record", number, issue
        elif section in REVIEW_SECTIONS and REVIEW_NARRATIVE.match(text):
            yield "record", number, REVIEW_ADVISORY
        if (task_pointers and section == "Tasks" and bullet
                and (task or NUMBERED_TASK.match(text)) and TASK_POINTER.search(task_text)):
            yield ("record", number, "Commit or review pointer on task line; "
                   "keep the outcome, move evidence off the task line")
    if state_line and state_limit and reading > state_limit:
        yield "record-state", state_line, state_message(reading, state_limit)


def state_message(reading, limit):
    return (f"State has {reading} reading lines (limit {limit}); shorten superseded narrative, preserve "
            "attempts, authority and outcome checkpoints, and keep live obligations in an active home")


def blob_findings(data, state_limit, task_pointers):
    """Check original bytes before handing LF-separated prose to the shared grammar."""
    if len(data) > MAX_RECORD_BYTES:
        yield 1, f"Record exceeds the {MAX_RECORD_BYTES}-byte limit; shorten it"
        return
    data = data.replace(b"\r\n", b"\n")
    invalid = False
    for delimiter, message in (
        (b"\0", "NUL byte; save the change record as UTF-8 text"),
        (b"\r", "Bare CR; use LF or CRLF line endings"),
    ):
        offset = data.find(delimiter)
        if offset != -1:
            invalid = True
            yield data.count(b"\n", 0, offset) + 1, message
    if invalid:
        return
    count = data.count(b"\n") + bool(data and not data.endswith(b"\n"))
    if count > MAX_RECORD_LINES:
        yield MAX_RECORD_LINES + 1, f"Record exceeds the {MAX_RECORD_LINES}-line limit; shorten it"
        return
    if data.count(b"`") > MAX_BACKTICKS:
        yield 1, f"Record exceeds the {MAX_BACKTICKS}-backtick limit; shorten inline examples"
        return
    try:
        text = data.decode("utf-8").removeprefix("\ufeff")
    except UnicodeDecodeError as exc:
        yield data.count(b"\n", 0, exc.start) + 1, "Invalid UTF-8; save the change record as UTF-8 text"
        return
    lines = text.split("\n")
    if not lines[-1]:
        # A final LF terminates the physical row rather than adding an empty one.
        lines.pop()
    markup = []
    prose = list(hygiene(lines, state_limit, task_pointers, markup))
    for code, number, message in sorted(prose + markup, key=lambda finding: finding[1]):
        if code != "checkpoint":
            yield number, message


def changed_records(raw):
    """Decode bounded NUL-delimited raw diff rows: metadata, then path."""
    fields = raw.split(b"\0")
    if fields.pop() or len(fields) % 2:
        raise ValueError("Incomplete committed record diff")
    if len(fields) // 2 > MAX_RECORDS:
        raise ValueError(f"More than {MAX_RECORDS} changed records; check a smaller diff")
    seen = set()
    records = []
    for header, path in zip(fields[::2], fields[1::2]):
        match = RAW_ENTRY.fullmatch(header)
        if not match or not RECORD_PATH.fullmatch(path) or path in seen:
            raise ValueError("Invalid entry in committed record diff")
        seen.add(path)
        name = json.dumps(os.fsdecode(path), ensure_ascii=True)[1:-1]
        records.append((name, match[1], match[2].decode("ascii")))
    return records


def diff_findings(git, base, head, state_limit=DEFAULT_STATE_LIMIT, task_pointers=False):
    commits = []
    for label, rev in (("base", base), ("head", head)):
        if not rev or ":" in rev:
            yield f"{label} {ascii(rev)}: expected a commit ID or ref, not an index or path selector"
            return
        try:
            raw = git("rev-parse", "--verify", "--end-of-options", rev + "^{commit}", cap=65)
            if not re.fullmatch(OID + b"\n", raw):
                raise ValueError("Expected one commit object ID")
        except ValueError as exc:
            yield f"{label} {ascii(rev)}: cannot resolve a local commit: {exc}"
            return
        commits.append(raw[:-1].decode("ascii"))
    try:
        raw = git("diff-tree", "-r", "--raw", "--no-commit-id", "--no-abbrev", "--no-renames",
                  "--no-ext-diff", "--no-textconv", "--no-relative", "--no-color",
                  "--ignore-submodules=none", "-O" + os.devnull, "--diff-filter=AMT",
                  "-z", *commits, "--", ":(top,glob)specs/changes/*.md",
                  cap=MAX_DIFF_BYTES)
        records = changed_records(raw)
    except ValueError as exc:
        yield f"Committed record diff (inventory limit {MAX_DIFF_BYTES} bytes): {exc}"
        return
    for path, mode, oid in records:
        if mode not in (b"100644", b"100755"):
            yield f"{path}:1: Expected a regular committed record; replace the symlink or gitlink with text"
            continue
        try:
            data = git("cat-file", "blob", oid, cap=MAX_RECORD_BYTES)
        except ValueError as exc:
            yield f"{path}:1: Cannot read committed record blob (limit {MAX_RECORD_BYTES} bytes): {exc}"
            continue
        for line, message in blob_findings(data, state_limit, task_pointers):
            yield f"{path}:{line}: {message}"


def read_git(repo, args, *, env, cap, deadline):
    """Bound the pipe while Git is running, including when it stops producing output."""
    data = bytearray()
    timeout_message = f"Git read deadline exceeded ({GIT_SECONDS} seconds)"
    if time.monotonic() >= deadline:
        raise ValueError(timeout_message)
    try:
        with subprocess.Popen(["git", "-C", repo, *args], env=env, stdin=subprocess.DEVNULL,
                              stdout=subprocess.PIPE, stderr=subprocess.DEVNULL) as proc:
            try:
                with selectors.DefaultSelector() as selector:
                    selector.register(proc.stdout, selectors.EVENT_READ)
                    while True:
                        remaining = deadline - time.monotonic()
                        if remaining <= 0 or not selector.select(remaining):
                            raise ValueError(timeout_message)
                        chunk = os.read(proc.stdout.fileno(), min(65536, cap - len(data) + 1))
                        if not chunk:
                            break
                        data.extend(chunk)
                        if len(data) > cap:
                            raise ValueError("Git read byte budget exceeded")
                if proc.wait(timeout=max(0, deadline - time.monotonic())) != 0:
                    raise ValueError(f"Git {args[0]} failed; verify the repository and its local objects")
                return bytes(data)
            finally:
                if proc.poll() is None:
                    proc.kill()
    except subprocess.TimeoutExpired as exc:
        raise ValueError(timeout_message) from exc
    except OSError as exc:
        raise ValueError(str(exc)) from exc


def brief_source(git, commit, path):
    """Distinguish a path absent at the pin from unreadable evidence."""
    entry = git("ls-tree", "--full-tree", "-z", commit, "--", path)
    if not entry:
        return {"path": path, "blob": None}, []
    match = re.fullmatch(rb"100(?:644|755) blob (" + OID + rb")\t" + re.escape(path.encode()) + b"\0", entry)
    if not match:
        raise ValueError(f"Expected a regular committed file: {path}")
    blob = match[1].decode("ascii")
    data = git("cat-file", "blob", blob)
    if not data and path == "specs/records.md":
        return {"path": path, "blob": blob}, []
    if not data.endswith(b"\n") or b"\r" in data or b"\0" in data:
        raise ValueError(f"Expected LF-terminated text: {path}")
    if data.count(b"\n") > MAX_RECORD_LINES or data.count(b"`") > MAX_BACKTICKS:
        raise ValueError(f"Record exceeds the line or markup budget: {path}")
    if data.startswith(b"\xef\xbb\xbf") or b"\v" in data or b"\f" in data:
        raise ValueError(f"Ambiguous record whitespace: {path}")
    lines = data.decode("utf-8")[:-1].split("\n")
    return {"path": path, "blob": blob}, lines


def nested_heading(line):
    """Recognize ATX headings behind indentation, list or quote prefixes."""
    start = len(line) - len(line.lstrip(" \t"))
    while True:
        container = CONTAINER.match(line, start)
        if not container:
            break
        start = container.end()
    return start > 0 and HEADING.fullmatch(line[start:]) is not None


def brief_lines(lines, *, holds=False):
    """Follow spec-lib.sh's SPEC_SKIP_AWK, refusing ambiguous or unfinished blocks."""
    fence = ""
    comment = paragraph = in_list = blank = table = False
    for number, line in enumerate(lines, 1):
        if SEP in line:
            raise ValueError(f"Unexpected record separator at line {number}")
        marker = FENCE.fullmatch(line)
        # Both records need the intersection of focused, metadata and
        # progress visibility. Only the HOLD log uses spec_skip alone.
        if not holds and not comment and marker:
            # The focused reader treats an indented opener as possibly
            # literal. A tab or four spaces can hide a closer from it and
            # the carrier, while progress and decision readers close it.
            if CODE_INDENT.match(line) or (not fence and (
                    line.startswith(" ") or (marker[1][0] == "`" and "`" in marker[2]))):
                raise ValueError(f"Ambiguous record fence at line {number}")
        if fence:
            if marker and marker[1].startswith(fence) and not marker[2].strip(" \t"):
                fence = ""
            continue
        if not comment:
            if not line.strip(" \t"):
                paragraph = table = False
                blank = True
                continue
            # The focused reader checks every heading depth before
            # treating indentation (including a tab) as literal code.
            if not holds and nested_heading(line):
                raise ValueError(f"Ambiguous nested heading at line {number}; start at column zero or fence examples")
            if re.match(r"^ {0,3}(?:[-+*]|[0-9]+[.)])(?:[ \t]|$)", line):
                in_list = True
            elif line[0] not in " \t" and (blank or re.match(r"^(?:#+(?:[ \t]|$)|```|~~~|<!--)", line)):
                in_list = False
            blank = False
            # Metadata can start a comment even inside indented code.
            if not holds and CODE_INDENT.match(line) and line.lstrip(" \t").startswith("<!--"):
                raise ValueError(f"Ambiguous indented comment at line {number}")
            if not in_list and not paragraph and CODE_INDENT.match(line):
                if not holds and BULLET.match(line):
                    raise ValueError(f"Ambiguous indented example at line {number}")
                table = False
                continue
            if marker and (marker[1][0] == "~" or "`" not in marker[2]):
                fence = marker[1]
                paragraph = table = False
                continue
            if line.lstrip(" \t").startswith("<!--"):
                if not holds and line.lstrip(" \t").startswith(("<!-->", "<!--->")):
                    raise ValueError(f"Ambiguous comment at line {number}")
                comment = True
                line = line.lstrip(" \t")[4:]
            elif not marker and markup_issue(line):
                raise ValueError(f"Unclear markup at line {number}")
        if comment:
            if not holds and "<!--" in line:
                raise ValueError(f"Nested comment at line {number}")
            _, end, trailing = line.partition("-->")
            if trailing.strip(" \t"):
                raise ValueError(f"Text after a comment at line {number}")
            comment = not end
            paragraph = table = False
            continue
        if "<!--" in line:
            visible, unfinished = without_comments(line)
            if unfinished:
                raise ValueError(f"Unclosed inline comment at line {number}")
            if not holds and visible != line:
                raise ValueError(f"Ambiguous inline comment at line {number}")
            line = visible
        table = line.lstrip(" \t").startswith("|") or (table and "|" in line)
        paragraph = not table and not re.match(r"^ {0,3}#+(?:[ \t]|$)", line)
        yield number, line
    if comment or fence:
        raise ValueError("Unclosed comment or code fence at end of input")


BRIEF_LIMITS = {"Stays owner": "stays_owner", "Escalate if": "escalate_if"}
BRIEF_SECTIONS = ("Intent", "Bounds", "Tasks", "Acceptance", "State", *BRIEF_LIMITS)
BRIEF_SELECTORS = {name.lower(): name for name in (*BRIEF_SECTIONS, "Outcome checkpoint")}
CHECKPOINT_FIELD = re.compile(r"^\*\*(Outcome|Milestone|Critical path|Allocation|Progress|Selection|"
                              r"No-progress changes|Progress limit)\*\*:")


def brief_record(lines):
    """Bound every projection to one record while validating the entire input."""
    visible = []
    seen = set()
    end = len(lines)
    for n, raw in brief_lines(lines):
        # Neither metadata reader can distinguish a Setext heading from
        # prose. A later section must never reopen a possible appendix.
        if re.fullmatch(r" {0,3}(?:=+|-+)[ \t]*", raw):
            raise ValueError(f"Possible heading underline at line {n}")
        heading = HEADING.fullmatch(raw)
        # read-spec ends a section at a bare sibling. The carrier and
        # progress readers require a separator, and disagree about tabs.
        # Do not let a disputed boundary change any quote or gap.
        level = len(heading[1]) if heading and raw.startswith("#") else 0
        if level:
            title = heading[2].strip(" \t")
            if (not title.strip("#") or raw != heading[1] + " " + title
                    or (level == 2 and re.search(r"[ \t]#+$", title))):
                raise ValueError(f"Ambiguous record heading at line {n}")
            # Focused selection compares titles at every depth, including
            # before the first section and at the start of an appendix.
            label = re.sub(r"[ \t]#+$", "", title).rstrip(" \t")
            key = re.sub(r"[ \t]+", " ", label).lower() if label.isascii() else ""
            name = BRIEF_SELECTORS.get(key)
            if name:
                depth = 3 if name == "Outcome checkpoint" else 2
                if name in seen or level != depth or label != name:
                    raise ValueError(f"Ambiguous {name} heading at line {n}")
                seen.add(name)
        if n > end:
            # A second set of sections, assignments or stops may still be
            # live to another reader. Don't silently discard those either.
            if (heading or BULLET.match(raw) or decision_marker(raw) or CHECKPOINT_FIELD.match(raw)
                    or re.match(r"^\*\*(?:Step|Waiting on|Next)\*\*:", raw)):
                raise ValueError(f"Ambiguous record after top-level heading at line {n}")
            continue
        if visible and heading and heading[1] == "#":
            end = n - 1
            continue
        visible.append((n, raw, level))
    return lines[:end], visible


def brief_sections(lines):
    """Use column-zero record headings, preserving nested examples in each span."""
    lines, visible = brief_record(lines)
    rows = []
    headings = []
    section = ""
    for n, raw, level in visible:
        if level == 2:
            section = raw[3:]
            headings.append((n, section))
        rows.append((n, raw, section, level))
    sections = {}
    for (start, name), (end, _) in zip(headings, headings[1:] + [(len(lines) + 1, "")]):
        if name not in BRIEF_SECTIONS:
            continue
        sections[name] = dict(line=start, text="\n".join(lines[start - 1:end - 1]))
    return lines, rows, sections


def task_section_lines(lines):
    """Cross-check the carrier's column-zero sections against the decision heading grammar."""
    direct = False
    for number, raw, section, level, _ in record_lines(lines):
        if level:
            direct = level == 2 and raw.startswith("##")
        elif section == "Tasks" and raw.startswith(("-", "+", "*")):
            yield number, direct


def select_task(lines, rows, key):
    positions = dict(task_section_lines(lines))
    matches = []
    for number, line, section, level in rows:
        # A competing key in either reading matters. Only a direct task
        # recognized in both can be handed to the recipient.
        if level or (section != "Tasks" and number not in positions):
            continue
        _, text, checkbox, task = task_line(line.rstrip())
        # task_line strips one valid part. A remaining ID-like prefix
        # (change_task_fields in spec-lib.sh) can hide a second assignment.
        # Only the first task ID can name it; later IDs can be dependencies.
        if checkbox and re.match(r"^\((?:P[^A-Za-z]|p[0-9])", task):
            body = re.sub(r"^\([^)]*\)[ \t]*", "", task)
            hidden = NUMBERED_TASK.match(body) or re.search(r"\bT[0-9]+\b", task)
            if hidden and hidden[0] == key:
                raise ValueError(f"Ambiguous task part for {key} at line {number}")
        token = NUMBERED_TASK.match(task)
        if token and token[1] == key:
            if section != "Tasks" or not positions.get(number):
                raise ValueError(f"Ambiguous Tasks section for {key} at line {number}")
            if (not checkbox or line[0] in " \t" or task_advisory(text, checkbox, task)
                    or not re.match(key + r"[ \t]+\S", PART.sub("", checkbox[2]))):
                raise ValueError(f"Expected an open task with an outcome at line {number}")
            prefix = PART.match(checkbox[2])
            if prefix:
                check_task_part(rows, prefix[1])
            matches.append(dict(key=key, line=number, text=line))
    if len(matches) != 1:
        raise ValueError(f"Expected one open task {key}; found {len(matches)}")
    return matches[0]


def header_fields(rows):
    """Match spec-lib.sh metadata_header: only a complete field can start a row."""
    for _, line, _, level in rows:
        if level >= 2:
            break
        if not re.match(r"^ {0,3}\*\*[^*]+\*\*:", line):
            continue
        fields = re.split(r"(?:^ {0,3}|·[ \t]*)\*\*([^*]+)\*\*:", line)
        for label, value in zip(fields[1::2], fields[2::2]):
            yield label, value.strip(" \t") if label == "Parts" else value.strip()


def check_task_part(rows, part):
    """Require the same explicit header scope in the carrier and decision readers."""
    # The decision reader also recognizes indented headings, a second
    # title and fields in lists or quotes. Refuse conflicting header spans.
    title = False
    labels = 0
    for _, line, _, level in rows:
        if level >= 2:
            break
        heading = HEADING.fullmatch(line)
        if heading:
            if title or heading[1] != "#":
                raise ValueError("Ambiguous header before task scope")
            title = True
        labels += line.count("**Parts**:")
    values = [value for label, value in header_fields(rows) if label == "Parts"]
    if labels != 1 or len(values) != 1 or part not in re.split(r"[, \t]+", values[0]):
        raise ValueError(f"Expected task part {part} in one explicit Parts field")


def decision_marker(raw):
    """Recognize decision fields at row and combined-field boundaries, not in prose."""
    if re.match(r"^[ \t]*(?:[-+*][ \t]+)?(?:\*\*)?Delivery paths(?:\*\*)?[ \t]*(?:[:=]|$)", raw):
        return True
    # decision_scan strips up to three spaces, then a list or quote prefix.
    # metadata_header also projects a malformed Feature status without a colon.
    row = re.sub(r"^ {0,3}", "", raw)
    row = re.sub(r"^[ \t]*(?:[-+*][ \t]+|>[ \t]*)", "", row)
    row = re.sub(r"^ {0,3}", "", row)
    if row.startswith("**Feature status**"):
        return True
    if not re.match(r"^\*\*[^*]+\*\*:", row):
        return False
    for field in re.split(r"·[ \t]*(?=\*\*[^*]+\*\*:|\*\*Feature status\*\*)", row):
        if field.startswith("**Feature status**") or re.fullmatch(r"\*\*Step\*\*:[ \t]*specified[ \t]*", field):
            return True
    return False


def brief_restrictions(lines, sections, unknowns, prefix=""):
    """Keep delegated delivery limits separate from holds and from permission."""
    # Decision delivery uses record_signals visibility and exact headings.
    # Compare with the brief's own scan before quoting either source span.
    headings = set()
    bullets = set()
    delegated = False
    active = None
    end = 0
    for n, raw, _, level, title in record_lines(lines):
        if level:
            if active and level <= 2 and n != end + 1:
                raise ValueError(f"Ambiguous {active} section boundary at line {n}")
            active = None
            if level == 2 and title in BRIEF_LIMITS:
                if (lines[n - 1] != "## " + title or title in headings
                        or sections.get(title, {}).get("line") != n):
                    raise ValueError(f"Ambiguous {title} section at line {n}")
                headings.add(title)
                active = title
                end = n + sections[active]["text"].count("\n")
        elif active:
            if n > end:
                raise ValueError(f"Ambiguous {active} section boundary at line {n}")
            if re.match(r"^[-+*][ \t]+[^ \t]", raw) and not re.match(r"^[-+*][ \t]+\[[ xX]\]", raw):
                bullets.add(active)
        if decision_marker(raw):
            delegated = True
    if headings != BRIEF_LIMITS.keys() & sections.keys():
        raise ValueError("Ambiguous owner restriction headings")
    if not headings and not delegated:
        return {}
    result = {}
    for title, field in BRIEF_LIMITS.items():
        result[field] = sections.get(title)
        if title not in bullets:
            unknowns.append(prefix + field)
    return result


def parent_outcome(rows):
    """Follow spec_change_progress. Quote the checkpoint without deciding whether work can resume."""
    checkpoint = active = False
    fields = {}
    for n, raw, name, level in rows:
        if level in (2, 3):
            active = name == "State" and raw == "### Outcome checkpoint"
            if active and checkpoint:
                raise ValueError(f"Duplicate parent checkpoint at line {n}")
            checkpoint = checkpoint or active
            continue
        if name != "State":
            continue
        field = CHECKPOINT_FIELD.match(raw)
        if not field:
            continue
        key = field[1]
        if not active:
            if key in ("No-progress changes", "Progress limit"):
                raise ValueError(f"Parent {key} outside the Outcome checkpoint at line {n}")
            continue
        value = raw[field.end():].strip(" \t")
        if (key in fields
                or (key == "Progress limit" and not re.fullmatch(r"[1-9][0-9]*", value))
                or (key == "No-progress changes" and not re.fullmatch(r"unknown|0|[1-9][0-9]*", value))):
            raise ValueError(f"Ambiguous parent {key} at line {n}")
        fields[key] = dict(line=n, text=raw) if value else None
    return fields.get("Outcome")


def brief_parent(git, commit, change, rows, unknowns):
    values = [value for label, value in header_fields(rows) if label == "Parent"]
    if not values:
        unknowns.append("parent_outcome")
        return {"id": None}
    if len(values) != 1:
        raise ValueError("Ambiguous parent")
    parent = values[0]
    if parent.lower() in ("none", "n/a", "—") or parent == "`none`":
        return None
    if parent.startswith("`") and parent.endswith("`"):
        parent = parent[1:-1]
    else:
        link = re.fullmatch(r"\[([a-z0-9-]+)\]\((?:\./)?\1\.md\)", parent)
        if link:
            parent = link[1]
    if not CHANGE_ID.fullmatch(parent) or parent == change:
        raise ValueError("Expected a distinct full parent ID or none")
    source, lines = brief_source(git, commit, f"specs/changes/{parent}.md")
    lines, rows, sections = brief_sections(lines)
    outcome = parent_outcome(rows)
    if not outcome:
        unknowns.append("parent_outcome")
    return dict(id=parent, record=source, outcome=outcome, intent=sections.get("Intent"),
                bounds=sections.get("Bounds"), state=sections.get("State"),
                **brief_restrictions(lines, sections, unknowns, "parent_"))


def acceptance_item(raw):
    """Match spec_changes' total, independently of any recorded result."""
    if not raw.startswith("|"):
        return False
    item = raw.split("|", 2)[1].strip(" \t")
    return item not in ("", "Item") and not re.fullmatch(r"-+", item)


def task_brief(change, commit, key):
    if not CHANGE_ID.fullmatch(change) or not re.fullmatch(r"T[0-9]{3}", key):
        raise ValueError("Expected a full change ID and a T### task key")
    env = dict(PATH=os.environ.get("PATH", os.defpath), LC_ALL="C", GIT_NO_REPLACE_OBJECTS="1",
               GIT_GRAFT_FILE=os.devnull, GIT_NO_LAZY_FETCH="1", GIT_ALLOW_PROTOCOL="",
               GIT_OPTIONAL_LOCKS="0", GIT_CONFIG_GLOBAL=os.devnull, GIT_CONFIG_NOSYSTEM="1")
    deadline = time.monotonic() + GIT_SECONDS

    def git(*args):
        return read_git(".", args, env=env, cap=MAX_RECORD_BYTES, deadline=deadline)

    if (not re.fullmatch(OID, commit.encode()) or git("cat-file", "-t", commit) != b"commit\n"
            or git("rev-parse", "--verify", commit + "^{commit}") != (commit + "\n").encode()):
        raise ValueError("Expected a full local commit ID")
    source, lines = brief_source(git, commit, f"specs/changes/{change}.md")
    if not lines:
        raise ValueError("Change record absent at this commit")
    lines, rows, sections = brief_sections(lines)
    task = select_task(lines, rows, key)
    unknowns = ["current_authority", "working_copy", "hold_applicability", "owner_inbox", "acceptance_evidence"]
    parent = brief_parent(git, commit, change, rows, unknowns)
    records, log = brief_source(git, commit, "specs/records.md")
    holds = None
    if records["blob"]:
        holds = [dict(line=n, text=log[n - 1]) for n, line in brief_lines(log, holds=True)
                 if re.match(r"^HOLD(?:\s|$)", line)]
    else:
        unknowns.append("recorded_holds")
    brief = dict(version=1, commit=commit, change=change, record=source, task=task, parent=parent,
                 records=records, holds=holds, authority="none", unknowns=unknowns,
                 stop="Check current owner instructions, holds, dependencies and attempt limits before acting. "
                      "Only the issuer can lift a hold; a date does not lift it. "
                      "Stop on a changed pin, unresolved restriction or missing authority. "
                      "Quoted claims do not establish eligibility, completion or a passing check.")
    for name in ("Intent", "Bounds", "Acceptance", "State"):
        brief[name.lower()] = sections.get(name)
        content = acceptance_item if name == "Acceptance" else str.strip
        if not any(content(raw) for _, raw, section, level in rows if section == name and not level):
            unknowns.append(name.lower())
    brief.update(brief_restrictions(lines, sections, unknowns))
    encoded = json.dumps(brief, sort_keys=True, separators=(",", ":"), ensure_ascii=True).encode()
    return dict(brief=brief, sha256=hashlib.sha256(encoded).hexdigest())


def diff_main(args):
    parser = argparse.ArgumentParser(prog="record_signals.py diff",
                                     description="Check changed change records from two local commits.")
    parser.add_argument("--repo", default=".", help="Git repository (default: current directory)")
    parser.add_argument("--state-limit", default=str(DEFAULT_STATE_LIMIT), metavar="N",
                        help="State reading-line budget (default: %(default)s; 0 disables)")
    parser.add_argument("--task-pointers", action="store_true", help="refuse commit and review pointers on task lines")
    parser.add_argument("base", metavar="BASE")
    parser.add_argument("head", metavar="HEAD")
    options = parser.parse_args(args)
    if not STATE_LIMIT.fullmatch(options.state_limit):
        parser.error("--state-limit must be 0 or a positive integer of at most nine digits without leading zeros")

    env = dict(os.environ, LC_ALL="C", GIT_NO_REPLACE_OBJECTS="1", GIT_NO_LAZY_FETCH="1",
               GIT_ALLOW_PROTOCOL="", GIT_GRAFT_FILE=os.devnull, GIT_TERMINAL_PROMPT="0")
    # Use the selected repository and the explicit pathspec, even when called from a Git hook.
    for key in ("GIT_DIR", "GIT_WORK_TREE", "GIT_COMMON_DIR", "GIT_INDEX_FILE", "GIT_OBJECT_DIRECTORY",
                "GIT_ALTERNATE_OBJECT_DIRECTORIES", "GIT_NAMESPACE", "GIT_PREFIX", "GIT_SHALLOW_FILE",
                "GIT_LITERAL_PATHSPECS", "GIT_GLOB_PATHSPECS", "GIT_NOGLOB_PATHSPECS", "GIT_ICASE_PATHSPECS"):
        env.pop(key, None)
    deadline = time.monotonic() + GIT_SECONDS

    def git(*argv, cap):
        return read_git(options.repo, argv, env=env, cap=cap, deadline=deadline)

    status = 0
    for finding in diff_findings(git, options.base, options.head, int(options.state_limit), options.task_pointers):
        print(finding)
        status = 1
    return status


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
    active, marked, changes = raw.split("\n\n", 2)
    waiting = dict(row.split(SEP, 1) for row in marked.split("\n") if row)
    targets = {}
    for row in active.split("\n"):
        if not row:
            continue
        line, title, blocks = row.split(SEP)
        if blocks:
            change, task = blocks.split()
            targets.setdefault(change, {}).setdefault(task, []).append((line, title))
    for row in changes.split("\n"):
        if not row:
            continue
        fields = row.split(SEP)
        change, location = fields[0], fields[-1]
        linked = targets.pop(change, {})
        marked = waiting.get(change, "")
        if not linked and not marked:
            continue
        path = Path(location) / "specs" / "changes" / f"{change}.md"
        tasks = set(open_numbered_tasks(Path(root) / path))
        blocked = [task for task in linked if task in tasks]
        if not doctor:
            if blocked:
                yield f"{change}{SEP}{' '.join(blocked)}"
            continue
        for task in blocked:
            yield (f"Owner inbox: unanswered escalation blocks {change} {task}; "
                   "resolve the owner question with /prdkit-inbox")
        for task in dict.fromkeys(marked.split()):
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


def resolve_change(handle, changes):
    """Resolve a human handle against one status snapshot, never inside a gate."""
    if not re.fullmatch(r"[a-z0-9]+(?:-[a-z0-9]+)*", handle) or not isinstance(changes, list):
        raise ValueError("expected a change handle and status.sh --json on stdin")
    matches = [[] for _ in range(5)]
    for row in changes:
        name = row["id"]
        if not CHANGE_ID.fullmatch(name):
            raise ValueError(f"invalid open change ID: {ascii(name)}")
        first, _, rest = name.partition("-")
        if first.isdigit() and len(first) >= 3:
            topic, code = rest, ""
        else:
            topic, _, code = name.rpartition("-")
        for rank, match in enumerate((name == handle, code == handle,
                                      len(handle) >= 3 and code.startswith(handle),
                                      topic == handle, topic.startswith(handle))):
            if match:
                matches[rank].append(row)
                break
    for group in matches:
        if len(group) == 1:
            return group[0]["id"]
        if group:
            details = [f"{row['id']} (step {ascii(row['step'])}, opened {ascii(row['opened'])})" for row in group]
            raise ValueError("ambiguous change; use a full ID:\n  " + "\n  ".join(details))
    raise ValueError(f"no open change matches {handle}")


def focused_status(change_id, snapshot):
    """Keep global restrictions intact: a handle says nothing about their scope."""
    change = next(row for row in snapshot["changes"] if row["id"] == change_id)
    related = {change_id, change["parent"]}
    result = {key: snapshot[key] for key in ("date", "stage", "holds", "inbox", "readiness")}
    if "direction" in snapshot:
        result["direction"] = {"source": snapshot["direction"]["source"]}
    result["change"] = change
    result["checkout_scope"] = snapshot["checkout_scope"]
    result["matching_checkouts"] = [
        {"location": row["location"], "branch": row["branch"],
         "has_record": change_id in row["records"]}
        for row in snapshot["checkouts"]
        if row["branch"] == change_id or change_id in row["records"]
    ]
    result["outcome_progress"] = [
        row for row in snapshot["outcome_progress"] if row["id"] in related
    ]
    for key in ("multi_repo", "delivery"):
        if key in snapshot:
            result[key] = snapshot[key]
    return result


def main():
    if len(sys.argv) < 2 or sys.argv[1] in {"-h", "--help"}:
        print("Usage: record_signals.py diff [--repo DIR] [--state-limit N] [--task-pointers] BASE HEAD")
        print("       record_signals.py task-brief CHANGE COMMIT T###")
        print("       status.sh --json | record_signals.py resolve HANDLE")
        print("       status.sh --focus HANDLE")
        return 0 if len(sys.argv) > 1 else 2
    mode, *args = sys.argv[1:]
    if mode == "task-brief":
        try:
            change, commit, key = args
            print(json.dumps(task_brief(change, commit, key), sort_keys=True, separators=(",", ":")))
        except (ValueError, OSError) as exc:
            print(f"Cannot prepare task brief: {exc}", file=sys.stderr)
            return 1
        return 0
    if mode in {"resolve", "focus", "select"}:
        try:
            handle, = args
            if mode == "select":
                # The checked, ordered inventory before status enriches each row.
                changes = []
                for line in sys.stdin:
                    name, opened, step = line.removesuffix("\n").split(SEP)
                    changes.append({"id": name, "opened": opened, "step": step})
            else:
                snapshot = json.load(sys.stdin)
                changes = snapshot["changes"]
            change_id = resolve_change(handle, changes)
            if mode == "focus":
                print(json.dumps(focused_status(change_id, snapshot), ensure_ascii=False))
            else:
                print(change_id)
        except (ValueError, KeyError, TypeError) as exc:
            print(f"Cannot resolve open change: {exc}", file=sys.stderr)
            return 1
        return 0
    if mode == "diff":
        return diff_main(args)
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

    if mode != "merged":
        print(f"record_signals.py: unknown mode {ascii(mode)}; use --help", file=sys.stderr)
        return 2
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
