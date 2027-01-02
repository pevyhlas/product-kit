"""Exercise the installed reader in repositories with no remote."""

import hashlib
import json
from pathlib import Path
import subprocess
import sys
import tempfile
import unittest


READER = Path(sys.argv.pop()).resolve()
TASK = "- [ ] (P1) T003 Keep the booking until confirmed; after T002; replacement trial"
RECORD = f"""# Change: Replace a booking
**Parts**: P1
**Parent**: `001-plan`
## Intent
Avoid losing a reservation.
## Bounds
- Retain the original on failure.
## Tasks
<!-- - [ ] T003 not an assignment -->
- [ ] T002 Confirm availability
{TASK}
## Acceptance
| Item | Proves | Check | Attempts | Result |
|------|--------|-------|----------|--------|
| A1 | R-01 | replacement trial | 2 | FAIL |
## State
**Step**: build
**Waiting on**: owner
**Next**: Stop until the owner lifts H-1.
"""
HOLD = "HOLD H-1 owner=owner scope=P1 since=2025-01-01 until=2025-02-01 — Pause replacements"


class Brief(unittest.TestCase):
    def setUp(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.root = Path(tmp.name)
        self.repo = self.root / "source"
        self.record = self.repo / "specs/changes/002-replace.md"
        self.record.parent.mkdir(parents=True)
        self.git("init", "-q")
        self.record.write_text(RECORD)
        self.parent = self.record.with_name("001-plan.md")
        self.parent.write_text("# Change: Plan\n## State\n### Outcome checkpoint\n**Outcome**: No double booking\n")
        self.stops = self.repo / "specs/records.md"
        self.stops.write_text("# Records\n<!--\nHOLD example\n-->\n" + HOLD + "\n")
        self.head = self.commit()

    def git(self, *args):
        return subprocess.check_output(["git", *args], cwd=self.repo, text=True).strip()

    def commit(self):
        self.git("add", ".")
        self.git("-c", "user.name=Test", "-c", "user.email=test@example.org", "commit", "-qm", "snapshot")
        return self.git("rev-parse", "HEAD")

    def reference(self, function, path, *args):
        return subprocess.check_output(
            ["bash", "-c", 'source "$1" && shift && "$@"', "_", READER.with_name("spec-lib.sh"),
             function, path, *args], cwd=self.repo, text=True).splitlines()

    def focused(self, path, title, *, refusal=None):
        # Use the same scanner and physical source lines as read-spec.sh --section.
        data = path.read_bytes()
        result = subprocess.run(
            ["bash", "-c", 'source "$1" && source "$2" && shift 2 && spec_focused "$@"', "_",
             READER.with_name("spec-lib.sh"), READER.with_name("spec-focused-lib.sh"),
             path, "section", title, str(data.count(b"\n")), str(len(data))],
            cwd=self.repo, text=True, stdout=subprocess.PIPE)
        if refusal:
            self.assertEqual(result.returncode, 10)
            self.assertIn(refusal, result.stdout)
            return
        result.check_returncode()
        numbered = [row.split(": ", 1) for row in result.stdout.splitlines()]
        start = int(numbered[0][0])
        self.assertEqual([int(n) for n, _ in numbered], list(range(start, start + len(numbered))))
        return {"line": start, "text": "\n".join(text for _, text in numbered)}

    def acceptance_counts(self):
        rows = self.reference("spec_changes", self.repo)
        change, = [row for row in rows if row.startswith("002-replace\x1f")]
        return tuple(map(int, change.split("\x1f")[7:10]))

    def test_acceptance_counts(self):
        before, table = RECORD.split("## Acceptance\n")
        header, delimiter, failed = table.split("## State")[0].splitlines()
        shell = header + "\n" + delimiter + "\n"
        passed = failed.replace("A1", "A2").replace("FAIL", "PASS")
        for body, counts in (
            (shell, (0, 0, 0)), (header + "\n", (0, 0, 0)),
            (shell + "|   | R-01 | pending | 0 | PASS |\n", (0, 0, 0)),
            ("No checks yet.\n", (0, 0, 0)), (shell + "```\n" + failed + "\n```\n", (0, 0, 0)),
            (shell + "<!--\n" + failed + "\n-->\n", (0, 0, 0)),
            (shell + failed + "\n", (1, 0, 1)), (shell + passed + "\n", (1, 1, 0)),
            (shell + failed + "\n" + passed + "\n", (2, 1, 1)),
            (shell + failed.replace("FAIL", "BLOCKED") + "\n", (1, 0, 1)),
        ):
            with self.subTest(body=body):
                self.record.write_text(before + "## Acceptance\n" + body + "## State\n" + passed + "\n")
                self.assertEqual(self.acceptance_counts(), counts)
                expected = self.focused(self.record, "Acceptance")
                brief = json.loads(self.run_brief(self.commit()))["brief"]
                self.assertEqual(brief["acceptance"], expected)
                self.assertIn("acceptance_evidence", brief["unknowns"])
                self.assertEqual("acceptance" in brief["unknowns"], counts[0] == 0)

    def test_duplicate_selectors(self):
        for path in (self.record, self.parent):
            original = path.read_text()
            base = RECORD.replace("FAIL", "PASS").replace("## State\n", "## State\n### Outcome checkpoint\n")
            base += "**Outcome**: Original\n## Stays owner\n- Fees.\n## Escalate if\n- Late.\n"
            if path == self.parent:
                base = base.replace("**Parent**: `001-plan`", "**Parent**: none")
            path.write_text(base)
            self.run_brief(self.commit())
            for title in ("Intent", "Bounds", "Tasks", "Acceptance", "State",
                          "Stays owner", "Escalate if", "Outcome checkpoint"):
                for marker in ("## " + title.lower(), "# " + title, "### " + title.upper() + " ###",
                               "###### " + title.replace(" ", "  \t")):
                    with self.subTest(record=path.name, marker=marker):
                        # The appendix title alone can also duplicate a selector.
                        conflict = "" if marker.startswith("# ") else "| A3 | R-01 | conflict | 1 | FAIL |\n"
                        path.write_text(base + marker + "\n" + conflict)
                        self.focused(path, title, refusal="Ambiguous section selector")
                        self.run_brief(self.commit(), reject=True)
            path.write_text(original)

    def test_noncanonical_selectors(self):
        for path in (self.record, self.parent):
            original = path.read_text()
            for name, variant in (("State", "state"), ("Stays owner", "Stays \towner"),
                                  ("Escalate if", "ESCALATE IF")):
                with self.subTest(path=path.name, name=name):
                    base = original.split("## State")[0]
                    path.write_text(base + "## " + variant + "\n- Check before charging.\n")
                    self.assertIn(variant, self.focused(path, name)["text"])
                    self.run_brief(self.commit(), reject=True)
            path.write_text(original)

    def test_literal_selectors(self):
        for path in (self.record, self.parent):
            path.write_text(path.read_text() + "```\n## state\n## acceptance\n```\n"
                            "<!--\n### OUTCOME  CHECKPOINT\n## STATE\n-->\n")
        brief = json.loads(self.run_brief(self.commit()))["brief"]
        self.assertEqual(brief["acceptance"], self.focused(self.record, "Acceptance"))
        for path, context in ((self.record, brief), (self.parent, brief["parent"])):
            self.assertEqual(context["state"], self.focused(path, "State"))

    def test_quoted_section_spans(self):
        sample = RECORD.split("## Acceptance\n")[1].split("## State")[0].replace("FAIL", "PASS")
        for path, prefix in ((self.record, ""), (self.parent, "parent_")):
            original = path.read_text()
            base = "# Change: Plan\n" if prefix else RECORD.split("## Intent")[0] + "## Tasks\n" + TASK + "\n"
            for title in ("Intent", "Bounds", "State", "Stays owner", "Escalate if", "Acceptance"):
                if prefix and title == "Acceptance":
                    continue
                field = title.lower().replace(" ", "_")
                body = "- Real limit.\n"
                if prefix and title == "State":
                    body = "### Outcome checkpoint\n**Outcome**: Real\n"
                for content in ("", body):
                    for sibling in ("## Examples", "##"):
                        with self.subTest(path=path.name, title=title, content=content, sibling=sibling):
                            section = "## " + title + "\n" + content
                            path.write_text(base + section + sibling + "\n" + sample + "- Sample limit.\n")
                            expected = self.focused(path, title)
                            self.assertEqual(expected["text"], section.rstrip("\n"))
                            # A bare sibling ends the quote but not the legacy carrier/progress scan.
                            output = self.run_brief(self.commit(), reject=sibling == "##")
                            if not output:
                                continue
                            brief = json.loads(output)["brief"]
                            context = brief["parent"] if prefix else brief
                            self.assertEqual(context[field], expected)
                            if prefix and title == "State":
                                self.assertEqual("parent_outcome" in brief["unknowns"], not content)
                                self.assertEqual(context["outcome"] is None, not content)
                            elif title == "Acceptance":
                                # A prose bullet remains quoted but supplies no status item.
                                self.assertEqual(self.acceptance_counts(), (0, 0, 0))
                                self.assertIn("acceptance", brief["unknowns"])
                            elif not prefix or title in ("Stays owner", "Escalate if"):
                                self.assertEqual(prefix + field in brief["unknowns"], not content)
            path.write_text(original)

    def test_checkpoint_section_spans(self):
        state = "## State\n### Outcome checkpoint\n"
        for heading in ("###", "### Example", "##", "## Example"):
            with self.subTest(heading=heading):
                self.parent.write_text(state + heading + "\n**Outcome**: Sample\n")
                self.assertEqual(self.focused(self.parent, "Outcome checkpoint")["text"], "### Outcome checkpoint")
                observed = self.reference("spec_change_progress", self.parent)[0].split("\x1f")[0]
                self.assertEqual(observed, "Sample" if " " not in heading else "")
                output = self.run_brief(self.commit(), reject=bool(observed))
                if output:
                    brief = json.loads(output)["brief"]
                    self.assertIsNone(brief["parent"]["outcome"])
                    self.assertIn("parent_outcome", brief["unknowns"])

    def test_disputed_fence_closers(self):
        state = "## State\n### Outcome checkpoint\n"
        for path in (self.parent, self.record):
            original = path.read_text()
            base = original.split("## State")[0]
            for fence, indent in (("```", "    "), ("~~~", "\t"), ("````", "  \t")):
                marker = indent + fence
                for sample in ("## Bounds\n- Sample", "**Outcome**: Sample", "## Stays owner\n- Sample"):
                    with self.subTest(path=path.name, marker=marker, sample=sample):
                        block = "\n".join((fence, marker, sample, marker, fence))
                        path.write_text(base + state + block + "\n")
                        # The focused reader keeps the entire example inside State.
                        self.assertEqual(self.focused(path, "State")["text"], state + block)
                        if sample.startswith("**"):
                            progress, = self.reference("spec_change_progress", path)
                            self.assertEqual(progress.split("\x1f")[0], "Sample")
                        if sample.startswith("## Stays"):
                            rows = self.reference("spec_change_metadata", path, "decision")
                            self.assertTrue(any(r.startswith("owner\x1fStays owner\x1f") for r in rows))
                        self.run_brief(self.commit(), reject=True)
            path.write_text(original)

    def test_literal_quotes_and_gaps(self):
        sample = "**Outcome**: Sample\n## Stays owner\n- Sample\n## Tasks\n" + TASK
        for opener, closer in (("```example", "   ````"), ("~~~~", "~~~~"),
                               ("<!--", "\t-->"), ("   <!--", "    -->")):
            with self.subTest(opener=opener):
                block = "\n".join((opener, sample, closer))
                self.record.write_text(RECORD.split("## Acceptance")[0] + "## Acceptance\n" + block + "\n")
                self.parent.write_text("## State\n### Outcome checkpoint\n" + block + "\n")
                for path in (self.record, self.parent):
                    rows = self.reference("spec_change_metadata", path, "decision")
                    self.assertFalse(any(row.startswith("owner\x1f") for row in rows))
                for mode in ("decision", "carrier"):
                    self.assertEqual(self.task_positions(mode), [RECORD.splitlines().index(TASK) + 1])
                progress, = self.reference("spec_change_progress", self.parent)
                self.assertEqual(progress.split("\x1f")[0], "")
                brief = json.loads(self.run_brief(self.commit()))["brief"]
                self.assertEqual(brief["acceptance"], self.focused(self.record, "Acceptance"))
                self.assertEqual(brief["parent"]["state"], self.focused(self.parent, "State"))
                self.assertNotIn("stays_owner", brief)
                self.assertNotIn("stays_owner", brief["parent"])
                self.assertIsNone(brief["parent"]["outcome"])
                self.assertIn("parent_outcome", brief["unknowns"])
                self.assertIn("acceptance", brief["unknowns"])

    def test_disputed_comments(self):
        for path in (self.record, self.parent):
            original = path.read_text()
            base = original.split("## State")[0] + "## State\n"
            for opener in ("    <!--", "\t<!--", "<!-->", "<!--->"):
                with self.subTest(path=path.name, opener=opener):
                    path.write_text(base + opener + "\n## Stays owner\n- Sample\n-->\n")
                    # Indented code or a short, already closed comment for read-spec.
                    self.assertEqual(self.focused(path, "State")["text"], "## State\n" + opener)
                    rows = self.reference("spec_change_metadata", path, "decision")
                    self.assertFalse(any(row.startswith("owner\x1f") for row in rows))
                    self.run_brief(self.commit(), reject=True)
            path.write_text(original)

    def test_unclear_literal_markers(self):
        for path in (self.record, self.parent):
            original = path.read_text()
            for block in (" ```\n## Bounds\n```", "   ~~~\n## Bounds\n~~~", "    ```\n    ```",
                          "```inline```\n", "<!--\n<!-->\n-->", "<!--\n--> <!--\n-->",
                          "**Out<!-- example -->come**: Sample", "> ~~~", "- <!-- example -->"):
                with self.subTest(path=path.name, block=block):
                    path.write_text(original + block + "\n")
                    self.run_brief(self.commit(), reject=True)
            path.write_text(original)

    def test_unclear_section_titles(self):
        for path in (self.record, self.parent):
            original = path.read_text()
            for heading in ("##\tExample", "## ", "## State ##", "##  State", "## State <!-- example -->",
                            "  ##", "  ## Example"):
                with self.subTest(path=path.name, heading=heading):
                    path.write_text(original + heading + "\n**Waiting on**: nobody\n")
                    self.run_brief(self.commit(), reject=True)
            path.write_text(original)

    def test_indented_headings(self):
        sample = RECORD.split("## Acceptance\n")[1].split("## State")[0].replace("FAIL", "PASS")
        for path, base, title, body in (
            (self.parent, "# Change: Plan\n## State\n### Outcome checkpoint\n", "State", "**Outcome**: Sample\n"),
            (self.record, RECORD.split("## Acceptance")[0] + "## Acceptance\n", "Acceptance", sample),
        ):
            original = path.read_text()
            for depth in range(1, 7):
                for prefix in (" ", "  ", "\t", "- Notes\n   ", "1. Notes\n \t"):
                    with self.subTest(path=path.name, depth=depth, prefix=prefix):
                        path.write_text(base + prefix + "#" * depth + " Example\n" + body)
                        line = base.count("\n") + prefix.count("\n") + 1
                        self.focused(path, title, refusal=f"{line}: Indented ATX heading is ambiguous.")
                        if path == self.parent:
                            progress, = self.reference("spec_change_progress", path)
                            self.assertEqual(progress.split("\x1f")[0], "Sample")
                        self.run_brief(self.commit(), reject=True)
            path.write_text(original)

    def test_nested_headings(self):
        for path in (self.parent, self.record):
            original = path.read_text()
            for heading in ("  ###", " \t#\tNotes", "    #### Example", "- ### Example",
                            "1. + ## Example", "> ### Example", "- Notes\n    ###### Example"):
                with self.subTest(path=path.name, heading=heading):
                    path.write_text(original + heading + "\n")
                    if heading.startswith(">"):
                        self.focused(path, "State", refusal="Block quotes are not supported.")
                    self.run_brief(self.commit(), reject=True)
            path.write_text(original)

    def test_fenced_heading_gaps(self):
        for opener, closer in (("```", "```"), ("<!--", "-->")):
            with self.subTest(opener=opener):
                example = opener + "\n- Notes\n  ### Example\n\t## Tasks\n> # Title\n"
                self.parent.write_text("## State\n### Outcome checkpoint\n" + example +
                                       "**Outcome**: Sample\n" + closer + "\n")
                self.record.write_text(RECORD.split("## Acceptance")[0] + "## Acceptance\n" + example +
                                       "| A1 | R-01 | Sample | 1 | PASS |\n" + closer + "\n")
                brief = json.loads(self.run_brief(self.commit()))["brief"]
                self.assertEqual(brief["acceptance"], self.focused(self.record, "Acceptance"))
                self.assertEqual(brief["parent"]["state"], self.focused(self.parent, "State"))
                self.assertIsNone(brief["parent"]["outcome"])
                self.assertIn("parent_outcome", brief["unknowns"])
                self.assertIn("acceptance", brief["unknowns"])

    def test_recorded_section_boundaries(self):
        example = "\n  ## Tasks\n  - [ ] T003 Sample assignment\n"
        bounds = RECORD.split("## Tasks")[0] + example
        self.record.write_text(bounds + "## State\nStop\n")
        rows = self.reference("spec_change_metadata", self.record, "carrier")
        self.assertFalse(any(row.startswith("task\x1f") for row in rows))
        self.run_brief(self.commit(), reject=True)

        self.record.write_text(bounds + "## Tasks\n" + TASK + "\n")
        self.assertEqual(self.task_positions("carrier"), [len(bounds.splitlines()) + 2])
        self.focused(self.record, "Bounds", refusal="Indented ATX heading is ambiguous.")
        self.run_brief(self.commit(), reject=True)

        bounds = RECORD.split("## Tasks")[0] + "```" + example + "```\n"
        self.record.write_text(bounds + "## Tasks\n" + TASK + "\n")
        rows = self.reference("spec_change_metadata", self.record, "carrier")
        task, = [row.split("\x1f") for row in rows if row.startswith("task\x1f")]
        brief = json.loads(self.run_brief(self.commit()))["brief"]
        self.assertEqual(brief["task"]["line"], int(task[3]))
        self.assertEqual(brief["task"]["text"], TASK)
        self.assertEqual(brief["bounds"]["text"], "## Bounds" + bounds.split("## Bounds")[1].rstrip())

    def task_positions(self, mode):
        rows = [row.split("\x1f") for row in self.reference("spec_change_metadata", self.record, mode)]
        if mode == "carrier":
            return [int(r[3]) for r in rows if r[0] == "task" and r[5].startswith("T003 ")]
        return [int(r[2]) for r in rows if r[:2] == ["decision-task", "T003"]]

    def test_assignment_boundaries(self):
        for heading, carrier, decision in (
            ("# Examples", True, False), ("#\tExamples #", True, False), ("#", True, False),
            ("  # Examples", True, False), ("  ## Examples", True, False), ("##", True, False),
            ("## Examples", False, False), ("## Examples ##", False, False),
            ("### Examples", True, True), ("#### Examples", True, True),
            ("##### Examples", True, True), ("###### Examples", True, True),
            ("Examples\n========", True, True), ("Examples\n---", True, True),
            ("# Appendix\n## Tasks ##", False, True),
        ):
            with self.subTest(heading=heading):
                record = RECORD.replace(TASK, heading + "\n" + TASK)
                self.record.write_text(record)
                line = record.splitlines().index(TASK) + 1
                self.assertEqual(self.task_positions("carrier"), [line] if carrier else [])
                self.assertEqual(self.task_positions("decision"), [line] if decision else [])
                self.run_brief(self.commit(), reject=True)

    def test_competing_sections(self):
        other = "- [ ] T003 Cancel the booking"
        for heading in ("## Examples\n  ## Tasks", "## Tasks ##", "## Examples\n## Tasks ###"):
            with self.subTest(heading=heading):
                record = RECORD.replace(TASK, TASK + "\n" + heading + "\n" + other)
                self.record.write_text(record)
                lines = record.splitlines()
                first = lines.index(TASK) + 1
                self.assertEqual(self.task_positions("carrier"), [first])
                self.assertEqual(self.task_positions("decision"), [first, lines.index(other) + 1])
                self.run_brief(self.commit(), reject=True)
        record = RECORD.replace("## Tasks", "# Appendix\n## Tasks")
        self.record.write_text(record)
        for mode in ("carrier", "decision"):
            self.assertEqual(self.task_positions(mode), [record.splitlines().index(TASK) + 1])
        self.run_brief(self.commit(), reject=True)

    def test_assignment_examples(self):
        for example in ("```\n# Examples\n" + TASK + "\n```", "<!--\n## Examples\n" + TASK + "\n-->",
                        "See `# Examples`.", "#123 is the issue.", "####### Seven hashes"):
            with self.subTest(example=example):
                record = RECORD.replace(TASK, example + "\n" + TASK + "\n### Notes\nKeep the original.")
                self.record.write_text(record)
                line = len(record.split("### Notes")[0].splitlines())
                for mode in ("carrier", "decision"):
                    self.assertEqual(self.task_positions(mode), [line])
                brief = json.loads(self.run_brief(self.commit()))["brief"]
                self.assertEqual(brief["task"], {"key": "T003", "line": line, "text": TASK})

    def test_appendix_tasks(self):
        for heading in ("# Examples", "  # Examples", "Examples\n========", "Examples\n  ---"):
            with self.subTest(heading=heading):
                record = RECORD.split("## Tasks")[0] + heading + "\n## Tasks\n" + TASK + "\n"
                self.record.write_text(record)
                for mode in ("carrier", "decision"):
                    self.assertEqual(self.task_positions(mode), [record.splitlines().index(TASK) + 1])
                self.run_brief(self.commit(), reject=True)

    def test_appendix_context(self):
        sample = RECORD.split("## Acceptance")[1].split("## State")[0].replace("FAIL", "PASS")
        for heading in ("# Examples", " #\tExamples #", "Examples\n========", "Examples\n---"):
            for section in ("## Acceptance" + sample, "## State\n**Step**: done\n",
                            "## Stays owner\n- Sample decision\n", "## Escalate if\n- Sample trigger\n"):
                with self.subTest(heading=heading, section=section):
                    record = RECORD.split("## Acceptance")[0] + heading + "\n" + section
                    self.record.write_text(record)
                    for mode in ("carrier", "decision"):
                        self.assertEqual(self.task_positions(mode), [record.splitlines().index(TASK) + 1])
                    self.run_brief(self.commit(), reject=True)

    def test_parent_appendix(self):
        checkpoint = "## State\n### Outcome checkpoint\n**Outcome**: Sample\n**Progress limit**: 9\n"
        for heading in ("# Examples", "Examples\n========", "Examples\n---"):
            with self.subTest(heading=heading):
                self.parent.write_text("# Change: Plan\n## Intent\nKeep the original.\n" + heading + "\n" + checkpoint)
                self.assertEqual(self.reference("spec_change_progress", self.parent)[0].split("\x1f")[0], "Sample")
                self.run_brief(self.commit(), reject=True)

    def test_appendix_stops(self):
        for path in (self.parent, self.record):
            original = path.read_text()
            for marker in ("**Waiting on**: owner", "**Progress limit**: 9", "**Feature status**: pending",
                           "- [ ] T003 Sample", "```text", "<!--"):
                with self.subTest(path=path.name, marker=marker):
                    path.write_text(original + "# Examples\n" + marker + "\n")
                    self.run_brief(self.commit(), reject=True)
            path.write_text(original)

    def test_record_spans(self):
        # A plain appendix cannot fill an empty section or extend its source span.
        self.record.write_text(RECORD.split("## Acceptance")[0] + "## Acceptance\n# Examples\nSample PASS\n")
        self.parent.write_text("# Change: Plan\n## State\n# Notes\nSample plan\n")
        brief = json.loads(self.run_brief(self.commit()))["brief"]
        self.assertEqual(brief["acceptance"]["text"], "## Acceptance")
        self.assertIn("acceptance", brief["unknowns"])
        self.assertIn("parent_outcome", brief["unknowns"])
        self.assertEqual(brief["parent"]["state"]["text"], "## State")
        for block in ("```\n# Examples\nTitle\n===\n## Tasks\n```", "<!--\n# Examples\nTitle\n---\n-->"):
            with self.subTest(block=block):
                self.record.write_text(RECORD.replace("## Tasks", block + "\n## Tasks"))
                self.parent.write_text("# Change: Plan\n" + block + "\n## State\n### Outcome checkpoint\n**Outcome**: Real\n")
                brief = json.loads(self.run_brief(self.commit()))["brief"]
                self.assertEqual(brief["task"]["text"], TASK)
                self.assertIn("FAIL", brief["acceptance"]["text"])
                self.assertEqual(brief["parent"]["outcome"]["text"], "**Outcome**: Real")

    def test_owner_restrictions(self):
        for path, target in ((self.record, "task"), (self.parent, "parent")):
            with self.subTest(target=target):
                original = path.read_text()
                limits = {"Stays owner": "## Stays owner\n- Cancellation fees.\n+ Changing the refund period.",
                          "Escalate if": "## Escalate if\n* Replacement requires a fee.\n  Stop before charging."}
                boundary = "## Tasks" if target == "task" else "## State"
                source = original.replace(boundary, "\n".join(limits.values()) + "\n" + boundary)
                if target == "task":
                    source = source.replace("## Bounds", '## Bounds\n- Delivery paths: ["src/**"]')
                    source = source.replace("**Step**: build", "**Step**: specified\n**Feature status**: pending")
                path.write_text(source)
                rows = [r.split("\x1f") for r in self.reference("spec_change_metadata", path, "decision")]
                owners = [int(row[2]) for row in rows if row[0] == "owner"]
                self.assertEqual(len(owners), 3)
                pin = self.commit()
                path.write_text(original)
                brief = json.loads(self.run_brief(pin))["brief"]
                context = brief if target == "task" else brief["parent"]
                self.assertEqual(brief["authority"], "none")
                blob = self.git("rev-parse", pin + ":" + str(path.relative_to(self.repo)))
                self.assertEqual(context["record"]["blob"], blob)
                for label, expected in limits.items():
                    start, = [int(r[2]) for r in rows if r[:2] == ["section", label]]
                    key = label.lower().replace(" ", "_")
                    self.assertIn(key, context)
                    quote = context[key]
                    self.assertEqual(quote["line"], start)
                    self.assertEqual(quote["text"], expected)
                    for row in rows:
                        if row[:2] == ["owner", label]:
                            line = int(row[2])
                            self.assertEqual(quote["text"].splitlines()[line - start], source.splitlines()[line - 1])
                    self.assertNotIn(("" if target == "task" else "parent_") + key, brief["unknowns"])

    def test_missing_restrictions(self):
        self.record.write_text(RECORD.replace("## Bounds", '## Bounds\n- Delivery paths: ["src/**"]')
                               .replace("**Step**: build", "**Step**: specified\n**Feature status**: pending"))
        self.parent.write_text("## Stays owner\n- None.\n## Escalate if\n<!-- - Hidden -->\n- [ ] Example\n")
        brief = json.loads(self.run_brief(self.commit()))["brief"]
        for field in ("stays_owner", "escalate_if", "parent_escalate_if"):
            self.assertIn(field, brief["unknowns"])
        self.assertNotIn("parent_stays_owner", brief["unknowns"])
        self.assertEqual(brief["parent"]["stays_owner"], {"line": 1, "text": "## Stays owner\n- None."})
        self.assertIsNone(brief["stays_owner"])

        example = RECORD.replace("## Tasks", "## Escalate if\n- <!-- hidden -->\n"
                                 "### Example\n- Not a direct bullet.\n## Tasks")
        self.record.write_text(example)
        self.parent.write_text("## Bounds\n- Delivery paths\n")
        self.run_brief(self.commit(), reject=True)

        self.record.write_text(example.replace("- <!-- hidden -->", "<!-- hidden -->"))
        brief = json.loads(self.run_brief(self.commit()))["brief"]
        for field in ("stays_owner", "escalate_if", "parent_stays_owner", "parent_escalate_if"):
            self.assertIn(field, brief["unknowns"])

    def test_decision_fields_and_examples(self):
        for path, prefix in ((self.record, ""), (self.parent, "parent_")):
            original = path.read_text()
            status = "**Feature status**: pending"
            for line, field in (
                ("Example: `" + status + "`", False),
                ("`**Step**: specified`", False),
                ("**Note**: use " + status, False),
                ("- Check `" + status + "`", False),
                (status, True),
                ("**Feature status** pending", True),
                ("   **Tags**: sample · " + status, True),
                ("> " + status, True),
                ("- " + status, True),
            ):
                with self.subTest(path=path.name, line=line):
                    path.write_text(original.replace("## State", "## Intent\n" + line + "\n## State")
                                    if prefix else original.replace("## Intent", "## Intent\n" + line))
                    rows = self.reference("spec_change_metadata", path, "decision")
                    self.assertEqual(any(row.startswith("field\x1fFeature status\x1f") for row in rows), field)
                    self.assertEqual(any(row.startswith("feature-status\x1f") for row in rows), field)
                    brief = json.loads(self.run_brief(self.commit()))["brief"]
                    for key in ("stays_owner", "escalate_if"):
                        self.assertEqual(key in (brief["parent"] if prefix else brief), field)
                        self.assertEqual(prefix + key in brief["unknowns"], field)
            path.write_text(original)

    def test_ambiguous_restrictions(self):
        for path in (self.record, self.parent):
            original = path.read_text()
            for title in ("Stays owner", "Escalate if"):
                for marker in ("  ## " + title, "## " + title + " ##", "## " + title + "\n- One.\n## " + title):
                    with self.subTest(record=path.name, marker=marker):
                        path.write_text(original + marker + "\n- Check before charging.\n")
                        rows = self.reference("spec_change_metadata", path, "decision")
                        self.assertTrue(any(r.startswith("owner\x1f" + title + "\x1f") for r in rows))
                        self.run_brief(self.commit(), reject=True)
            path.write_text(original)

    def test_task_scope(self):
        for header, prefix, issue in (
            ("**Parts**: P1", "(P2) ", "outside"),
            ("**Parts**: P1", "(P1.1) ", "outside"),
            ("**Parts**: P10, P1.2", "(P1) ", "outside"),
            ("", "(P1) ", "outside"),
            ("**Parts**: P1 · **Parts**: P1", "(P1) ", "outside"),
            ("**Parts**: P2\n**Parts**: P1", "(P1) ", "outside"),
            ("<!-- **Parts**: P1 -->", "(P1) ", "outside"),
            ("**Parts**: P2", "(P2) ", ""),
            ("   **Tags**: batch·**Parts**: P2,\tP1.2.3 · **Tier**: T1", "(P1.2.3) ", ""),
            ("**Parts**: P1 P2", "(P2)\t", ""),
            ("**Parts**: P2", "", ""),
            ("", "", ""),
        ):
            with self.subTest(header=header, prefix=prefix):
                task = TASK.replace("(P1) ", prefix)
                record = RECORD.replace("**Parts**: P1", header).replace(TASK, task)
                self.record.write_text(record)
                line = str(record.splitlines().index(task) + 1)
                for mode, kind, column, expected in (
                    ("carrier", "task", 3, issue),
                    ("decision", "decision-task", 2, issue + " task part" if issue else ""),
                ):
                    rows = self.reference("spec_change_metadata", self.record, mode)
                    fields = (row.split("\x1f") for row in rows)
                    row, = [r for r in fields if r[0] == kind and r[column] == line]
                    self.assertEqual(row[column + 1], expected)
                output = self.run_brief(self.commit(), reject=bool(issue))
                if not issue:
                    self.assertEqual(json.loads(output)["brief"]["task"]["text"], task)

    def test_competing_task_prefix(self):
        for prefix in ("(P1.) ", "(p1) ", "(P1 ", "(P1)", "(P1.2.3.4)\t", "(P 1) "):
            with self.subTest(prefix=prefix):
                other = "- [ ] " + prefix + "T003 Cancel the booking"
                record = RECORD.replace(TASK, TASK + "\n" + other)
                self.record.write_text(record)
                number = str(record.splitlines().index(other) + 1)
                for mode, kind, column, issue in (
                    ("carrier", "task", 3, "malformed"),
                    ("decision", "decision-task", 2, "malformed task part"),
                ):
                    rows = self.reference("spec_change_metadata", self.record, mode)
                    fields = (row.split("\x1f") for row in rows)
                    row, = [r for r in fields if r[0] == kind and r[column] == number]
                    self.assertEqual(row[column + 1], issue)
                self.run_brief(self.commit(), reject=True)

        for other in ("(optional) Check T003", "(P1.) T0030 Longer", "(P1.) T004 After T003",
                      "(P1) T004 After T003"):
            with self.subTest(other=other):
                self.record.write_text(RECORD.replace(TASK, "- [ ] " + other + "\n" + TASK))
                self.assertEqual(json.loads(self.run_brief(self.commit()))["brief"]["task"]["text"], TASK)

    def test_unclear_scope(self):
        for header in ("  ## Example\n**Parts**: P1", "# Another title\n**Parts**: P1",
                       "**Parts**: P1\n- **Parts**: P2", "**Parts**: P1\n> **Parts**: P2"):
            with self.subTest(header=header):
                self.record.write_text(RECORD.replace("**Parts**: P1", header))
                self.assertTrue(any(row.endswith("\x1foutside task part") for row in
                                    self.reference("spec_change_metadata", self.record, "decision")))
                self.run_brief(self.commit(), reject=True)

    def test_checkpoint_syntax(self):
        for separator in ("", " ", "\t"):
            field = "**Outcome**:" + separator + "No double booking"
            self.parent.write_text("## State\n### Outcome checkpoint\n" + field + "\n")
            value = self.reference("spec_change_progress", self.parent)[0].split("\x1f")[0]
            self.assertEqual(value, "No double booking")
            brief = json.loads(self.run_brief(self.commit()))["brief"]
            self.assertEqual(brief["parent"]["outcome"], {"line": 3, "text": field})
            self.assertNotIn("parent_outcome", brief["unknowns"])
        for header in ("  ### Outcome checkpoint", "### Outcome checkpoint ###"):
            self.parent.write_text("## State\n" + header + "\n" + field + "\n")
            self.assertEqual(self.reference("spec_change_progress", self.parent), [])
            if header.startswith(" "):
                self.focused(self.parent, "State", refusal="Indented ATX heading is ambiguous.")
                self.run_brief(self.commit(), reject=True)
                continue
            brief = json.loads(self.run_brief(self.commit()))["brief"]
            self.assertIsNone(brief["parent"]["outcome"])
        for extra in ("**Outcome**:", "**Outcome**: Conflict", "### Outcome checkpoint"):
            self.parent.write_text("## State\n### Outcome checkpoint\n" + field + "\n" + extra + "\n")
            self.assertEqual(self.reference("spec_change_progress", self.parent)[0].split("\x1f")[-1], "invalid")
            self.run_brief(self.commit(), reject=True)

    def test_parent_checkpoint_stops(self):
        original = self.parent.read_text()
        count = "**No-progress changes**: 3\n"
        limit = "**Progress limit**: 3\n"
        for rows, signal in (
            (count, "reassess"),
            (count + limit, "reassess"),
            (count + "**Progress limit**:\t6\n", "below-limit"),
            ("**No-progress changes**: unknown\n", "unknown"),
            (count + limit + "**Progress limit**: 6\n", "invalid"),
            (count + "**No-progress changes**: 0\n", "invalid"),
            (count + "**Progress limit**: 0\n", "invalid"),
            ("**No-progress changes**: -1\n", "invalid"),
            (count + "**Progress limit**: 03\n", "invalid"),
            (count + "**Milestone**: A\n**Milestone**: B\n", "invalid"),
        ):
            with self.subTest(rows=rows):
                self.parent.write_text(original + rows)
                self.assertEqual(self.reference("spec_change_progress", self.parent)[0].split("\x1f")[-1], signal)
                output = self.run_brief(self.commit(), reject=signal == "invalid")
                if output:
                    parent = json.loads(output)["brief"]["parent"]
                    self.assertTrue(parent["state"]["text"].endswith(rows.rstrip()))
                    self.assertEqual(parent["outcome"]["line"], 4)

    def test_misplaced_parent_stops(self):
        state, checkpoint = self.parent.read_text().split("### Outcome checkpoint")
        checkpoint = "### Outcome checkpoint" + checkpoint + "**No-progress changes**: 3\n**Progress limit**: 3\n"
        for field in ("**Progress limit**: 6\n", "**No-progress changes**: 0\n"):
            for body in (field + checkpoint, checkpoint + "### Example\n" + field):
                with self.subTest(body=body):
                    self.parent.write_text(state + body)
                    signal, = self.reference("spec_change_progress", self.parent)
                    self.assertEqual(signal.split("\x1f")[-3:], ["3", "3", "reassess"])
                    warning, = self.reference("spec_change_progress", self.parent, "false", "advisories")
                    self.assertIn("unscoped keys are ignored", warning)
                    self.run_brief(self.commit(), reject=True)

        example = "```\n**Progress limit**: 6\n```\n"
        self.parent.write_text(state + example + checkpoint)
        self.assertEqual(self.reference("spec_change_progress", self.parent, "false", "advisories"), [])
        self.assertEqual(json.loads(self.run_brief(self.commit()))["brief"]["parent"]["outcome"]["line"], 7)

    def test_ambiguous_assignment(self):
        for heading in ("## Tasks ##", "## Tasks <!-- example -->", "  ## Tasks", "```inline```\n## Tasks"):
            with self.subTest(heading=heading):
                self.record.write_text(RECORD.replace("## Tasks", heading))
                rows = self.reference("spec_change_metadata", self.record, "carrier")
                self.assertFalse(any(row.startswith("task\x1f") for row in rows))
                self.run_brief(self.commit(), reject=True)
        for task in ("  " + TASK, "- [ ] **T003** Example", "- [ ] T0<!-- -->03 Example",
                     TASK + "\n\n    - [x] T003 Duplicate"):
            self.record.write_text(RECORD.replace(TASK, task))
            self.run_brief(self.commit(), reject=True)

    def run_brief(self, pin, key="T003", change="002-replace", *, reject=False, repo=None):
        proc = subprocess.run([sys.executable, "-IB", READER, "task-brief", change, pin, key],
                              cwd=repo or self.repo, capture_output=True)
        if reject:
            self.assertNotEqual(proc.returncode, 0)
            self.assertEqual(proc.stdout, b"")
            self.assertIn(b"Cannot prepare task brief", proc.stderr)
            return
        self.assertEqual(proc.returncode, 0, proc.stderr)
        result = json.loads(proc.stdout)
        data = json.dumps(result["brief"], sort_keys=True, separators=(",", ":"), ensure_ascii=True).encode()
        self.assertEqual(result["sha256"], hashlib.sha256(data).hexdigest())
        return proc.stdout

    def test_assignment(self):
        brief = json.loads(self.run_brief(self.head))["brief"]
        self.assertEqual((brief["version"], brief["commit"], brief["change"]), (1, self.head, "002-replace"))
        self.assertEqual(brief["authority"], "none")
        self.assertEqual(brief["task"]["text"], TASK)
        self.assertEqual(brief["task"]["key"], "T003")
        self.assertEqual(brief["task"]["line"], RECORD.splitlines().index(TASK) + 1)
        self.assertEqual(brief["record"]["path"], "specs/changes/002-replace.md")
        self.assertEqual(brief["record"]["blob"], self.git("rev-parse", "HEAD:specs/changes/002-replace.md"))
        self.assertIn("original on failure", brief["bounds"]["text"])
        self.assertIn("2 | FAIL", brief["acceptance"]["text"])
        self.assertIn("Stop until", brief["state"]["text"])
        self.assertIn("No double booking", brief["parent"]["state"]["text"])
        self.assertEqual(brief["parent"]["outcome"]["line"], 4)
        self.assertEqual(brief["parent"]["id"], "001-plan")
        self.assertEqual(brief["holds"], [{"line": 5, "text": HOLD}])
        self.assertIn("current_authority", brief["unknowns"])
        self.assertIn("hold_applicability", brief["unknowns"])

    def test_parent_header(self):
        expected = json.loads(self.run_brief(self.head))["brief"]["parent"]
        for header in (
            "**Opened**: 2026-10-16 · **Parent**: 001-plan · **Tier**: T1",
            "**Parent**: 001-plan · **Tier**: T1",
            "   **Tags**: batch·**Parent**:`001-plan`·**Tier**: T1",
            "**Parent**: [001-plan](001-plan.md)",
            "**Parent**: [001-plan](./001-plan.md)",
            "**Tags**: prose **Parent**: none\n**Parent**: 001-plan",
        ):
            with self.subTest(header=header):
                self.record.write_text(RECORD.replace("**Parent**: `001-plan`", header))
                brief = json.loads(self.run_brief(self.commit()))["brief"]
                self.assertEqual(brief["parent"], expected)
                self.assertNotIn("parent_outcome", brief["unknowns"])
        combined = "P1 · **Parent**: [001-plan](./001-plan.md)"
        self.record.write_text(RECORD.replace("P1\n**Parent**: `001-plan`", combined))
        self.assertEqual(json.loads(self.run_brief(self.commit()))["brief"]["parent"], expected)
        for header in ("**Parent**: none · **Parent**: 001-plan",
                       "**Tags**: batch·**Parent**: 001-plan\n**Parent**: none",
                       "**Tags**: batch · **Parent**: 001-plan extra",
                       "**Parent**: [001-plan](other.md)", "**Parent**: [001-plan](../001-plan.md)"):
            with self.subTest(header=header):
                self.record.write_text(RECORD.replace("**Parent**: `001-plan`", header))
                self.run_brief(self.commit(), reject=True)
        for header in ("**Parent**: N/A", "**Tier**: T1·**Parent**: —", "**Parent**: None"):
            self.record.write_text(RECORD.replace("**Parent**: `001-plan`", header))
            self.assertIsNone(json.loads(self.run_brief(self.commit()))["brief"]["parent"])
        self.record.write_text(RECORD.replace("**Parent**: `001-plan`", "**Tags**: text **Parent**: none")
                               + "\n# Example\n**Parent**: 001-plan\n")
        incomplete = json.loads(self.run_brief(self.commit()))["brief"]
        self.assertEqual(incomplete["parent"], {"id": None})
        self.assertIn("parent_outcome", incomplete["unknowns"])

    def test_incomplete_blocks(self):
        for path in (self.stops, self.record, self.parent):
            original = path.read_text()
            for block in ("<!-- example", "```text", "~~~~\n~~~", "```\n~~~", "> ```text"):
                with self.subTest(path=path.name, block=block):
                    path.write_text(original.split(HOLD)[0] + block + "\n" + HOLD + "\n")
                    self.run_brief(self.commit(), reject=True)
            path.write_text(original)
        for example in ("<!--\n```text\n-->", "```text\n<!--\n````", "~~~\nHOLD example\n~~~"):
            self.stops.write_text("# Records\n" + example + "\n" + HOLD + "\n")
            brief = json.loads(self.run_brief(self.commit()))["brief"]
            self.assertEqual(brief["holds"], [{"line": 5, "text": HOLD}])

    def test_literal_fences_do_not_hide_holds(self):
        for prefix, indent, marker in (("# Records\n\n", "    ", "```"), ("# Records\n", "\t", "~~~"),
                                       ("| Example |\n| --- |\n", "    ", "````")):
            with self.subTest(prefix=prefix, indent=indent, marker=marker):
                text = prefix + indent + marker + "text\n\n" + HOLD + "\n\n" + indent + marker + "\n"
                self.stops.write_text(text)
                brief = json.loads(self.run_brief(self.commit()))["brief"]
                self.assertEqual(brief["holds"], [{"line": text.splitlines().index(HOLD) + 1, "text": HOLD}])

    def test_backticks_in_info_are_not_an_opener(self):
        for path, anchor in ((self.record, "## Acceptance"), (self.parent, "## State"), (self.stops, HOLD)):
            with self.subTest(file=path.name):
                original = path.read_text()
                path.write_text(original.replace(anchor, "```inline```\n" + anchor) + "```\n")
                self.run_brief(self.commit(), reject=True)
                path.write_text(original)

    def test_fence_context(self):
        for prefix in ("Paragraph\n", "- List\n\n"):
            self.stops.write_text(prefix + "    ```text\nHOLD example\n    ```\n" + HOLD + "\n")
            brief = json.loads(self.run_brief(self.commit()))["brief"]
            self.assertEqual([row["text"] for row in brief["holds"]], [HOLD])
        self.stops.write_text("```literal```\n" + HOLD + "\n~~~`example`\nHOLD example\n~~~\n")
        brief = json.loads(self.run_brief(self.commit()))["brief"]
        self.assertEqual(brief["holds"], [{"line": 2, "text": HOLD}])
        self.stops.write_text("<!-->\n" + HOLD + "\n")
        self.run_brief(self.commit(), reject=True)

    def test_repeatability(self):
        first = self.run_brief(self.head)
        clone = self.root / "other checkout"
        self.git("clone", "-q", "--no-local", ".", str(clone))
        self.assertEqual(first, self.run_brief(self.head, repo=clone))
        self.stops.unlink()
        self.record.write_text(RECORD.replace("until confirmed", "until requested"))
        self.git("add", ".")
        self.parent.unlink()
        status = self.git("status", "--porcelain")
        self.assertEqual(first, self.run_brief(self.head))
        self.assertEqual(status, self.git("status", "--porcelain"))
        newer = self.commit()
        self.assertEqual(first, self.run_brief(self.head))
        current = json.loads(self.run_brief(newer))["brief"]
        self.assertIn("until requested", current["task"]["text"])
        self.assertIn("parent_outcome", current["unknowns"])
        self.assertIn("recorded_holds", current["unknowns"])
        self.assertIsNone(current["holds"])
        self.record.write_text(RECORD.replace("`001-plan`", "none"))
        self.assertIsNone(json.loads(self.run_brief(self.commit()))["brief"]["parent"])

    def test_partial_context(self):
        self.record.write_text("**Parent**: 001-plan\n## Tasks\n" + TASK.replace("(P1) ", "") + "\n")
        self.parent.write_text("## State\n### Outcome checkpoint\n**Progress**: unknown\n")
        self.stops.write_text("")
        brief = json.loads(self.run_brief(self.commit()))["brief"]
        self.assertEqual(brief["holds"], [])
        for field in ("bounds", "state", "acceptance", "parent_outcome"):
            self.assertIn(field, brief["unknowns"])
        self.assertIsNone(brief["parent"]["outcome"])
        self.assertIsNone(brief["bounds"])

    def test_reject(self):
        for pin in ["HEAD", self.head[:12], "f" * 40, self.git("rev-parse", "HEAD^{tree}")]:
            self.run_brief(pin, reject=True)
        self.run_brief(self.head, "T004", reject=True)
        self.run_brief(self.head, "T003", "003-missing", reject=True)
        self.run_brief(self.head, "T003", "../002-replace", reject=True)
        for replacement in [TASK + "\n- [ ] T003 Another", TASK + "\n- [x] T003 Done",
                            "- [x] T003 Done", "- [ ] T003 — delivered in PR #1",
                            "```\n" + TASK + "\n```", "- [ ] T0030 Longer", TASK + "\n## Tasks",
                            TASK + "\n## Bounds\nAnother", "- [ ] T003"]:
            with self.subTest(replacement=replacement):
                self.record.write_text(RECORD.replace(TASK, replacement))
                self.run_brief(self.commit(), reject=True)
        self.record.unlink()
        self.record.symlink_to(self.parent.name)
        self.run_brief(self.commit(), reject=True)


if __name__ == "__main__":
    unittest.main()
