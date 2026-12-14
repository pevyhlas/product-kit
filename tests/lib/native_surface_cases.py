"""Focused tests; no real suite, hosted workflow or Git host is invoked."""

from pathlib import Path
import re
import shutil
import subprocess
import sys
import tempfile
import unittest

sys.path.insert(0, str(Path(__file__).resolve().parent))
import native_surface as surface


class Fixture(unittest.TestCase):
    def setUp(self):
        temp = tempfile.TemporaryDirectory(prefix="pk-surface-test-")
        self.addCleanup(temp.cleanup)
        self.root = Path(temp.name).resolve()

    def write(self, name, text):
        path = self.root / name
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_text(text, encoding="utf-8")
        return path


class Classification(Fixture):
    def setUp(self):
        super().setUp()
        self.write("tests/test_native.sh", "")
        self.write("tests/test_linux.sh", "")
        self.native = self.write("tests/native-suites.txt", "test_native.sh\n")
        self.linux = self.write("tests/linux-only-suites.txt", "test_linux.sh | fixture only\n")
        self.depth = self.write("tests/native-pr-depth.txt", "")
        self.required = self.write("tests/native-required.txt", "test_native.sh | scripts/a.sh | reason\n")
        self.source = self.write("scripts/a.sh", "")

    def test_real_and_fake_inventory(self):
        surface.classify(surface.ROOT)
        surface.classify(self.root)

    def test_drift_refusals(self):
        original_native = self.native.read_text()
        original_linux = self.linux.read_text()
        for file, edit, expected in (
            (self.native, original_native * 2, "Duplicate suite"),
            (self.native, "test_native.sh \n", "Malformed entry"),
            (self.native, original_native + "test_linux.sh\n", "Classified twice"),
            (self.native, original_native + "test_missing.sh\n", "Missing suite"),
            (self.linux, "test_linux.sh |\n", "Malformed entry"),
            (self.linux, "", "Unclassified suite"),
            (self.required, "test_linux.sh | scripts/a.sh | reason\n", "Required native suite"),
            (self.required, "test_native.sh | scripts/../outside.sh | reason\n", "Invalid source anchor"),
            (self.depth, "test_native.sh | test_native.sh | reason\n", "Required native suite"),
            (self.depth, "test_linux.sh | test_native.sh | reason\n", "Depth suite missing"),
        ):
            with self.subTest(expected=expected):
                original = file.read_text()
                file.write_text(edit)
                with self.assertRaisesRegex(surface.Refusal, expected):
                    surface.classify(self.root)
                file.write_text(original)
        self.source.unlink()
        with self.assertRaisesRegex(surface.Refusal, "Invalid source anchor"):
            surface.classify(self.root)
        self.source.symlink_to(self.linux)
        with self.assertRaisesRegex(surface.Refusal, "Invalid source anchor"):
            surface.classify(self.root)

    def test_new_suite_requires_an_explicit_classification(self):
        self.write("tests/test_new.sh", "")
        with self.assertRaisesRegex(surface.Refusal, "Unclassified suite: test_new[.]sh"):
            surface.classify(self.root)

    def test_bad_discovery_path_refuses(self):
        invalid = self.root / "tests" / "test_invalid.sh"
        invalid.mkdir()
        with self.assertRaisesRegex(surface.Refusal, "Non-regular entry"):
            surface.classify(self.root)
        invalid.rmdir()
        invalid.symlink_to(self.source)
        with self.assertRaisesRegex(surface.Refusal, "Non-regular entry"):
            surface.classify(self.root)

    def test_depth_keeps_full_and_linux_coverage_and_needs_a_pr_anchor(self):
        self.write("tests/test_depth.sh", "")
        self.native.write_text("test_native.sh\ntest_depth.sh\n")
        self.depth.write_text("test_depth.sh | test_native.sh | fixture depth\n")
        self.assertIn("test_depth.sh", surface.classify(self.root, mode="linux"))
        self.assertIn("test_depth.sh", surface.classify(self.root, mode="native"))
        self.assertEqual(["test_native.sh"], surface.classify(self.root, mode="native-pr"))
        self.depth.write_text("test_depth.sh | test_linux.sh | fixture depth\n")
        with self.assertRaisesRegex(surface.Refusal, "anchor outside the PR plan"):
            surface.classify(self.root, mode="native-pr")


class Observation(Fixture):
    def setUp(self):
        super().setUp()
        self.tools = self.root / "private tools"
        self.log = self.root / "private surface"
        # Do not let the fake tool call itself by name. Check PATH in the actual
        # tool and have one tool read the probe's piped stdin.
        self.tool("head", 'test "$*" = "-c 1 input" && printf A')
        self.tool("awk", 'test "$#" = 5 && printf "2\\n"')
        self.tool("sed", 'IFS= read -r first && IFS= read -r second && [ -n "$first" ] && '
                  '[ -n "$second" ] && printf "001-sample\\nsample-k4\\n"')
        self.tool("stat", 'test "$#" = 3 && test "$1" = -f && printf "1:2\\n"')

    def tool(self, name, body):
        self.write(f"private tools/{name}",
                   f'#!/bin/sh\n[ "$PATH" = "{surface.SYSTEM_PATH}" ] || exit 99\n{body}\n').chmod(0o700)

    def test_capsule_uses_real_argv_streams_and_native_fallback(self):
        artifact = surface.collect(surface.ROOT, self.tools)
        self.assertEqual(artifact.splitlines(), sorted(surface.REVIEWED_ROWS))
        self.assertNotIn(str(self.root), artifact)

    def test_failed_behavior_refuses_even_if_options_match(self):
        self.tool("head", "printf 'private value' >&2; exit 97")
        with self.assertRaisesRegex(surface.Refusal, r"shape changed: install-lib[.]sh head$"):
            surface.collect(surface.ROOT, self.tools)

    def test_unrelated_source_edit_is_allowed_but_reassigned_caller_refuses(self):
        dest_dir = self.root / "scripts"
        shutil.copytree(surface.ROOT / "scripts", dest_dir)
        path = dest_dir / "install-lib.sh"
        original = path.read_text()
        path.write_text(original + "\n# Unrelated source edit\n")
        artifact = surface.collect(self.root, self.tools)
        self.assertEqual(set(artifact.splitlines()), surface.REVIEWED_ROWS)
        self.write("scripts/other.sh", "other_head() { head -c \"$1\" \"$2\"; }\n")
        path.write_text(original.replace('head -c "$1" "$2"', 'other_head "$1" "$2"')
                        + '\nsource "$(dirname "${BASH_SOURCE[0]}")/other.sh"\n')
        with self.assertRaisesRegex(surface.Refusal, "shape changed: install-lib[.]sh head"):
            surface.collect(self.root, self.tools)

    def test_compare_fails_when_native_run_drops_a_real_observation(self):
        # A functioning stat can still lose the BSD fallback row; assert on the
        # artifact from execution, not a row generated by the option allowlist.
        self.tool("stat", 'test "$#" = 3 && printf "1:2\\n"')
        candidate = self.write("candidate.tsv", surface.collect(surface.ROOT, self.tools))
        with self.assertRaisesRegex(surface.Refusal, "stat\t-f"):
            surface.compare(surface.TESTS / "native-surface.tsv", candidate)

    def test_real_system_tools(self):
        reference = surface.TESTS / "native-surface.tsv"
        candidate = self.write("actual.tsv", surface.collect(surface.ROOT, Path("/usr/bin")))
        expected = surface.rows(reference)
        if sys.platform != "darwin":
            expected.remove("review-bounds-lib.sh\tstat\t-f")
        self.assertEqual(surface.rows(candidate), expected)

    def test_redaction_does_not_read_values_as_options(self):
        cmd = [sys.executable, "-IB", surface.__file__, "_observe", str(self.log)]
        result = subprocess.run(
            [*cmd, "spec-lib.sh", "awk", "-v", "-f", "-v", "secret=/private/name\n--bad", "-v"],
            capture_output=True, check=True,
        )
        self.assertEqual(self.log.read_text(), "spec-lib.sh\tawk\t-v\n")
        self.assertEqual(result.stdout + result.stderr, b"")
        result = subprocess.run(
            [*cmd, "spec-lib.sh", "awk", "-v", "private", "--token=PRIVATE", "fixture", "program"],
            capture_output=True,
        )
        self.assertNotEqual(result.returncode, 0)
        self.assertNotIn(b"PRIVATE", result.stdout + result.stderr)
        self.assertEqual(self.log.read_text(), "spec-lib.sh\tawk\t-v\n")


class Comparison(Fixture):
    def test_lost_rows_and_invalid_artifacts_refuse(self):
        lines = sorted(surface.REVIEWED_ROWS)
        text = "\n".join(lines) + "\n"
        reference = self.write("reference", text)
        candidate = self.write("candidate", text)
        surface.compare(reference, candidate)
        candidate.write_text("\n".join(lines[1:]) + "\n")
        with self.assertRaisesRegex(surface.Refusal, re.escape(lines[0])):
            surface.compare(reference, candidate)
        surface.compare(candidate, reference)
        for damaged in ("", text + lines[0] + "\n", text.rstrip("\n"), text.replace("\n", "\r\n"),
                        text + "private-tool\t--secret=PRIVATE\n"):
            candidate.write_text(damaged)
            with self.assertRaisesRegex(surface.Refusal, r"unreviewed rows$"):
                surface.compare(reference, candidate)


if __name__ == "__main__":
    unittest.main()
