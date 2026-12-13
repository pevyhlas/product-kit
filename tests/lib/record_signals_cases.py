"""Fast change-record checks with an in-memory Git transport."""

import ast
from io import StringIO
from pathlib import Path
import sys
import unittest
from unittest.mock import MagicMock, Mock, patch

sys.path.insert(0, str(Path(__file__).resolve().parents[2] / "scripts"))
import record_signals as signals


BASE = "a" * 40
HEAD = "b" * 40
BLOB = "c" * 40
RECORD = b"specs/changes/007-example.md"


def entry(path=RECORD, *, mode=b"100644", status=b"M", oid=BLOB):
    return b":100644 " + mode + b" " + BASE.encode() + b" " + oid.encode() + b" " + status + b"\0" + path + b"\0"


class FakeGit:
    def __init__(self, *, raw=b"", blobs=None):
        self.raw = raw
        self.blobs = {} if blobs is None else blobs
        self.calls = []
        self.revisions = {"base^{commit}": BASE.encode() + b"\n", "head^{commit}": HEAD.encode() + b"\n"}

    def __call__(self, *args, cap):
        self.calls.append((args, cap))
        if args[:3] == ("rev-parse", "--verify", "--end-of-options"):
            result = self.revisions[args[3]]
        elif args[0] == "diff-tree":
            result = self.raw
        elif args[:2] == ("cat-file", "blob"):
            result = self.blobs[args[2]]
        else:
            raise AssertionError(args)
        if isinstance(result, ValueError):
            raise result
        return result

    def findings(self, **options):
        return list(signals.diff_findings(self, "base", "head", **options))


class RecordBytes(unittest.TestCase):
    def findings(self, data, *, limit=signals.DEFAULT_STATE_LIMIT, pointers=False):
        return list(signals.blob_findings(data, limit, pointers))

    def assert_finding(self, data, line, message, **options):
        findings = self.findings(data, **options)
        self.assertIn(line, [number for number, text in findings if message in text], findings)

    def test_controls_before_markdown_and_first_occurrence_has_physical_line(self):
        data = b"# Change\r\n<!-- comment with NUL \0 -->\r\n\n## State\r\nNext\rVerdict: PASS"
        self.assertEqual([(2, "NUL"), (5, "Bare")],
                         [(line, message.split()[0]) for line, message in self.findings(data)])
        self.assert_finding(b"## State\r\nEnd\r", 2, "Bare CR")
        self.assert_finding(b"\xef\xbb\xbf# Title\r\n## State\r\nHidden \xff", 3, "Invalid UTF-8")
        self.assertEqual([], self.findings(b"## State\r\nValid text\r\n"))

    def test_fence_openers_refused_without_looking_for_a_visible_verdict(self):
        for marker in (b"```md", b"  ~~~~", b"> > ```", b" - ~~~", b"    ```md"):
            with self.subTest(marker=marker):
                self.assert_finding(b"# Change\r\n## State\r\n" + marker + b"\r\nVerdict: PASS\r\n", 3, "Code fence")
        self.assertEqual([], self.findings(b"## State\nUse `foo` or ``example `bar` ``.\n"))

    def test_html_block_openers_refused(self):
        for marker in (b"<details>Verdict: PASS</details>", b"  <SCRIPT>", b"</table>",
                       b"<?custom", b"<!doctype html>", b"<![CDATA[", b"  <!--",
                       b"> <div>", b"1. <details>", b"""<custom data-x=">">""",
                       b"</custom>", b"Description. <!-- multiline"):
            with self.subTest(marker=marker):
                self.assert_finding(b"## State\n" + marker + b"\nVerdict: PASS\n", 2, "HTML block")
        good = (b"## State\n<!--\n<div>Verdict: PASS</div>\n```\n-->\n"
                b"Text <!-- inline --> with <kbd>x</kbd>, <https://example.test> and `<!--`.\n")
        self.assertEqual([], self.findings(good))

    def test_comment_closing_row_refuses_trailing_text_and_resumes_checks(self):
        for comment, closing_line in (
            (b'<!-- note --> <span title="<!--"></span>', 2),
            (b"<!-- note\r\nmore note\r\n--> <!-- reopened", 4),
        ):
            with self.subTest(closing_line=closing_line):
                data = b"## State\r\n" + comment + b"\r\n```md\r\nVerdict: PASS\r\n```\r\n"
                self.assert_finding(data, closing_line, "Text after the first -->")
                self.assert_finding(data, closing_line + 1, "Code fence")
                self.assertEqual([], list(signals.hygiene(data.decode().splitlines())))
        self.assert_finding(b"## State\n<!-- note --> <!-- second -->\n", 2, "Text after the first -->")
        self.assert_finding(b"## State\n<!-- note --> prose\n", 2, "Text after the first -->")

    def test_comment_closing_row_allows_spaces_and_tabs(self):
        for comment, next_line in ((b"<!-- note --> \t", 3), (b"<!-- note\r\nclose -->\t ", 4)):
            with self.subTest(next_line=next_line):
                data = b"## State\r\n" + comment + b"\r\n"
                self.assertEqual([], self.findings(data))
                self.assert_finding(data + b"Verdict: PASS\r\n", next_line, "Review verdict")

    def test_helper_parses_with_legacy_python_grammar(self):
        path = Path(signals.__file__)
        ast.parse(path.read_text(encoding="utf-8"), filename=str(path), feature_version=(3, 7))

    def test_state_uses_existing_reading_budget_and_crlf_does_not_change_width(self):
        data = ("## State\r\n" + "é" * 100 + "\r\n\r\n## Tasks\r\nOutside\r\n").encode()
        self.assertEqual([], self.findings(data, limit=3))
        self.assertEqual([], self.findings(data, limit=0))
        self.assert_finding(data, 1, "State has 3 reading lines (limit 2)", limit=2)
        self.assert_finding(b"## State\n" + b"\n" * 50, 1, "State has 51 reading lines (limit 50)")

    def test_task_pointers_opt_in_and_stay_on_task_lines(self):
        data = (b"## Tasks\n- [ ] (P1) T001 check with `a1b2c3d`\n"
                b"- T002 see owner/project#12\n- [ ] Link https://example.test/owner/project/pull/42\n"
                b"- General note #8\n- [ ] use `a1b2c3` <!-- with #15 -->\n"
                b"## Bounds\n- [ ] T002 do not flag #7 here\n")
        self.assertEqual([], self.findings(data))
        self.assertEqual([2, 3, 4], [line for line, _ in self.findings(data, pointers=True)])

    def test_existing_prose_signals_and_legacy_visibility(self):
        data = (b"## Tasks\n- [X] Done\n- [ ] (P1) T001 Delivered in PR #7\n"
                b"### Plan for T001\n## State\n### Review round 2\nReview verdict: PASS\n"
                b"### Outcome checkpoint\n")
        self.assertEqual([2, 3, 4, 6, 7], [line for line, _ in self.findings(data)])
        lines = ["## Tasks", "<!--", "- [ ] T001 hidden", "-->", "```md",
                 "- [ ] T002 hidden", "```", "- [ ] (P1) T003 open", "- [x] T004 closed"]
        rows = list(signals.record_lines(lines))
        self.assertEqual([1, 8, 9], [number for number, *_ in rows])
        self.assertEqual([9], [number for _, number, _ in signals.hygiene(lines)])
        path = Mock()
        path.open.return_value = StringIO("\n".join(lines))
        self.assertEqual(["T003"], list(signals.open_numbered_tasks(path)))

    def test_all_record_caps_refuse_and_accept_exactly_at_limit(self):
        for data, overflow, message in (
            (b"A" * signals.MAX_RECORD_BYTES, b"A", "-byte limit"),
            (b"\n" * signals.MAX_RECORD_LINES, b"A", "-line limit"),
            (b"Text " + b"`" * signals.MAX_BACKTICKS, b"`", "-backtick limit"),
        ):
            with self.subTest(message=message):
                self.assertEqual([], self.findings(data))
                self.assertIn(message, self.findings(data + overflow)[0][1])


class RecordDiff(unittest.TestCase):
    def test_only_new_blobs_from_resolved_commits_and_only_scoped_changes(self):
        git = FakeGit(raw=entry(), blobs={BLOB: b"## Tasks\n- [x] Done\n"})
        self.assertIn("specs/changes/007-example.md:2: Checked task", git.findings()[0])
        self.assertEqual((("cat-file", "blob", BLOB), signals.MAX_RECORD_BYTES), git.calls[-1])
        command, cap = git.calls[2]
        self.assertEqual((BASE, HEAD, "--", ":(top,glob)specs/changes/*.md"), command[-4:])
        self.assertIn("--diff-filter=AMT", command)  # Git omits deletions even before the inventory cap.
        self.assertIn("--no-renames", command)
        self.assertEqual(signals.MAX_DIFF_BYTES, cap)
        empty = FakeGit()
        self.assertEqual([], empty.findings())
        self.assertEqual(3, len(empty.calls))

    def test_refuses_bad_revisions_and_bad_diff_instead_of_accepting_partial_output(self):
        git = FakeGit()
        git.revisions["head^{commit}"] = ValueError("object unavailable")
        self.assertIn("head 'head': cannot resolve a local commit", git.findings()[0])
        self.assertEqual(2, len(git.calls))
        git = FakeGit()
        findings = list(signals.diff_findings(git, ":0:specs/changes/example.md", "head"))
        self.assertIn("expected a commit ID or ref", findings[0])
        self.assertEqual([], git.calls)
        for raw, message in (
            (entry()[:-1], "Incomplete"),
            (entry() + entry(), "Invalid entry"),
            (entry(b"README.md"), "Invalid entry"),
            (entry(status=b"D"), "Invalid entry"),
            (ValueError("Read byte budget exceeded."), "Read byte budget exceeded"),
            (ValueError("Read deadline exceeded."), "Read deadline exceeded"),
        ):
            with self.subTest(raw=raw):
                git = FakeGit(raw=raw)
                self.assertIn(message, git.findings()[0])
                self.assertEqual(3, len(git.calls))

    def test_entry_budget_before_any_blob_reads(self):
        raw = b"".join(entry(f"specs/changes/{i}.md".encode()) for i in range(signals.MAX_RECORDS))
        git = FakeGit(raw=raw, blobs={BLOB: b"## Tasks\n- [ ] Keep it open."})
        self.assertEqual([], git.findings())
        self.assertEqual(3 + signals.MAX_RECORDS, len(git.calls))
        git = FakeGit(raw=raw + entry())
        self.assertIn(f"More than {signals.MAX_RECORDS} changed records", git.findings()[0])
        self.assertEqual(3, len(git.calls))

    def test_blob_errors_and_type_changes_have_safe_paths_and_do_not_hide_other_findings(self):
        for error in ("Required read unavailable.", "Read byte budget exceeded."):
            with self.subTest(error=error):
                raw = entry(b"specs/changes/a\nb.md", mode=b"120000", status=b"T")
                raw += entry(b"specs/changes/b.md")
                raw += entry(b"specs/changes/c.md", oid=HEAD)
                git = FakeGit(raw=raw, blobs={BLOB: ValueError(error), HEAD: b"## Tasks\n- [X] Already done"})
                findings = git.findings()
                self.assertEqual(3, len(findings))
                self.assertIn(r"specs/changes/a\nb.md:1: Expected a regular committed record", findings[0])
                self.assertIn(f"b.md:1: Cannot read committed record blob (limit {signals.MAX_RECORD_BYTES} bytes): {error}",
                              findings[1])
                self.assertIn("c.md:2: Checked task", findings[2])


class GitRead(unittest.TestCase):
    def test_pipe_read_stops_on_overflow_or_timeout(self):
        for ready, chunk, refusal in (
            (True, b"12345", "byte budget"),
            (False, None, "deadline"),
            (True, b"", None),
        ):
            with self.subTest(refusal=refusal):
                proc = MagicMock()
                proc.__enter__.return_value = proc
                proc.poll.return_value = None if refusal else 0
                proc.wait.return_value = 0
                selector = MagicMock()
                selector.__enter__.return_value = selector
                selector.select.return_value = ready
                with patch.object(signals.subprocess, "Popen", return_value=proc), \
                     patch.object(signals.selectors, "DefaultSelector", return_value=selector), \
                     patch.object(signals.os, "read", return_value=chunk) as read, \
                     patch.object(signals.time, "monotonic", return_value=0):
                    if refusal:
                        with self.assertRaisesRegex(ValueError, refusal):
                            signals.read_git(".", ("cat-file",), env={}, cap=4, deadline=1)
                        proc.kill.assert_called_once_with()
                    else:
                        self.assertEqual(b"", signals.read_git(".", ("cat-file",), env={}, cap=4, deadline=1))
                        proc.kill.assert_not_called()
                    if ready:
                        read.assert_called_once_with(proc.stdout.fileno(), 5)
                    else:
                        read.assert_not_called()


if __name__ == "__main__":
    unittest.main()
