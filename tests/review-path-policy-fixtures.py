"""Independent glob and Git inventory expectations for review-path-policy."""

import itertools
import json
import os
from pathlib import Path
import re
import subprocess
import sys
import tempfile
import unittest
from unittest.mock import patch


sys.path.insert(0, str(Path(sys.argv.pop(1))))
from review_path_policy import glob_matches, parse_policy, validate_glob
from review_check_map import changed_paths


class PathPolicyTests(unittest.TestCase):
    def test_globs_against_independent_regexes(self):
        examples = [
            ("**", r"[^/]+(?:/[^/]+)*"),
            ("*.md", r"[^/]*\.md"),
            ("**/*.md", r"(?:[^/]+/)*[^/]*\.md"),
            ("src/**", r"src(?:/[^/]+)*"),
            ("src/**/*", r"src/(?:[^/]+/)*[^/]+"),
            ("src/**/x?.txt", r"src/(?:[^/]+/)*x[^/]\.txt"),
            ("a/**/b/**/c", r"a/(?:[^/]+/)*b/(?:[^/]+/)*c"),
            ("a/*/b", r"a/[^/]+/b"),
            ("a/*b", r"a/[^/]*b"),
            ("a/[literal", None),
            ("a/+{x}! (v1).txt", r"a/\+\{x\}! \(v1\)\.txt"),
            ("é/**/?.txt", r"é/(?:[^/]+/)*[^/]\.txt"),
            ("a/**/x?.md", r"a/(?:[^/]+/)*x[^/]\.md"),
        ]
        parts = ("a", "b", "c", "src", "SRC", ".md", "README.md", "README.MD", "xé.txt", "xe\u0301.txt",
                 "x\n.txt", "x\t.txt", "x\udcff.txt", "é", "e\u0301", "x .md", ".dot", "+{x}! (v1).txt")
        paths = {"/".join(names) for depth in (1, 2, 3) for names in itertools.product(parts, repeat=depth)}
        paths.update({"a/one/two/b/three/four/c", "a/not-b/one/c", "src/one/two/x\x01.txt", "é/x/\udcfe.txt"})
        for glob, oracle in examples:
            if oracle is None:
                with self.assertRaises(ValueError):
                    validate_glob(glob)
                continue
            validate_glob(glob)
            for path in sorted(paths):
                expected = re.fullmatch(oracle, path) is not None
                self.assertEqual(expected, glob_matches(glob, path), (glob, path))

    def test_invalid_globs(self):
        for glob in ("", "/x", "x/", "x//y", "./x", "x/../y", "x/**y", "**/**", "a/**/**/b",
                     "[x]", "x]", "!x", "x\\y", "\n", "a/\x7f", "a/\u200b", "a/\udcff", 1, None):
            with self.subTest(glob=glob), self.assertRaisesRegex(ValueError, "invalid repository-relative glob"):
                validate_glob(glob)

    def test_policy_schema(self):
        default = {"glob": "**", "min_tier": "T0"}
        invalid = [
            (b"", "one-line UTF-8 JSON object"),
            (b"\xff", "one-line UTF-8 JSON object"),
            (b'{\n"paths":[]}', "one line of JSON"),
            (b'{"paths":NaN}', "invalid JSON constant"),
            (b'{"paths":[],"pa\\u0074hs":[]}', "duplicate JSON key 'paths'"),
            (b'{"paths":[{"glob":"**","glob":"x"}]}', "duplicate JSON key 'glob'"),
            (b'{"paths":[],"tiers":{"T1":[],"T1":[]}}', "duplicate JSON key 'T1'"),
            ([], "expected a JSON object"),
            ({}, "expected a nonempty array"),
            ({"paths": [default], "extra": True}, "unknown member 'extra'"),
            ({"paths": [None]}, "expected an object"),
            ({"paths": [{"glob": "a"}]}, "expected min_tier or require"),
            ({"paths": [{"glob": "a", "require": ["design"]}]}, "floor-bearing row"),
            ({"paths": [default, {**default, "min_tier": "T3"}]}, "duplicate glob"),
            ({"paths": [default, {"glob": "**", "require": ["design"]}]}, "duplicate glob"),
            ({"paths": [{**default, "min_tier": ["T2"]}]}, "invalid tier"),
            ({"paths": [{**default, "extra": 0}]}, "unknown member 'extra'"),
            ({"paths": [{**default, "require": []}]}, "nonempty array"),
            ({"paths": [{**default, "require": ["design", "design"]}]}, "repeated lens"),
            ({"paths": [default], "tiers": {}}, "nonempty object"),
            ({"paths": [default], "tiers": {"t2": ["design"]}}, "invalid tier"),
            ({"paths": [default], "tiers": {"T2": [False]}}, "invalid lens"),
            ({"paths": [default], "tiers": {"T2": ["Design"]}}, "invalid lens"),
        ]
        for raw, message in invalid:
            with self.subTest(raw=raw), self.assertRaisesRegex(ValueError, message):
                parse_policy(raw if isinstance(raw, bytes) else json.dumps(raw).encode())
        with self.assertRaises(ValueError) as duplicate:
            parse_policy(b'{"paths":[{"glob":"**","glob":"x"}]}')
        self.assertEqual(duplicate.exception.entry, "paths[0]")
        raw = br'{"paths":[{"glob":"**","min_tier":"T0"},{"glob":"some/\u003c!--","require":["design"]}],"tiers":{"T0":["design"]}}'
        self.assertEqual(parse_policy(raw), ([default, {"glob": "some/<!--", "require": ["design"]}], {"T0": ["design"]}))

    def test_git_net_paths(self):
        with tempfile.TemporaryDirectory() as repo:
            def git(*args):
                return subprocess.check_output(["git", "-C", repo, *args])

            def put(path, content):
                with open(os.fsencode(repo) + b"/" + path, "wb") as file:
                    file.write(content)

            git("init", "-q")
            git("config", "user.name", "Fixture")
            git("config", "user.email", "fixture@example.invalid")
            for name in (b"in-old", b"protected-out", b"old-lens", b"delete", b"copy-source",
                         b"type", b"mode", b"revert"):
                put(name, name)
            git("add", ".")
            git("commit", "-qm", "root")
            first = git("rev-parse", "HEAD").strip()
            git("update-index", "--add", "--cacheinfo", b"160000," + first + b",link")
            git("commit", "-qm", "gitlink")
            (Path(repo) / "link").mkdir()
            fork = git("rev-parse", "HEAD").decode().strip()
            git("checkout", "-qb", "target")
            put(b"target-only", b"import")
            git("add", "target-only")
            git("commit", "-qm", "target import")
            target = git("rev-parse", "HEAD").decode().strip()
            git("checkout", "-qb", "change", fork)
            git("mv", "in-old", "protected-in")
            git("mv", "protected-out", "out-new")
            git("mv", "old-lens", "new-lens")
            git("rm", "-q", "delete", "type")
            os.symlink("mode", Path(repo) / "type")
            put(b"copy-destination", b"copy-source")
            put(b"revert", b"temporary change")
            git("add", "-A")
            git("update-index", "--chmod=+x", "mode")
            git("update-index", "--add", "--cacheinfo", f"160000,{fork},link")
            git("commit", "-qm", "path changes")
            put(b"revert", b"revert")
            git("add", "revert")
            git("commit", "-qm", "restore original")
            git("merge", "-q", "--no-edit", "target")
            # Use raw index paths: the fixture must not depend on filesystem normalization.
            blob = git("rev-parse", "HEAD:mode").strip()
            raw_paths = (b"bad-\xff", b"line\nbreak", b"caf\xc3\xa9", b"cafe\xcc\x81")
            subprocess.run(["git", "-C", repo, "update-index", "-z", "--index-info"],
                           input=b"".join(b"100644 " + blob + b"\t" + path + b"\0" for path in raw_paths),
                           check=True)
            git("commit", "-qm", "unusual raw paths")
            put(b"dirty", b"untracked")
            put(b"staged", b"staged only")
            git("add", "staged")
            head = git("rev-parse", "HEAD").decode().strip()
            start = git("merge-base", "--all", target, head).decode().strip()
            self.assertEqual(start, target)
            expected = [b"bad-\xff", b"cafe\xcc\x81", b"caf\xc3\xa9", b"copy-destination",
                        b"delete", b"in-old", b"line\nbreak", b"link", b"mode", b"new-lens",
                        b"old-lens", b"out-new", b"protected-in", b"protected-out", b"type"]
            self.assertEqual(changed_paths(repo, start, head, context="fixture"), expected)
            self.assertEqual(changed_paths(repo, head, head, context="fixture"), [])

    def test_diff_read_is_all_or_nothing(self):
        for rc, data in ((1, b"M\0ok\0"), (0, b"M\0cut"), (0, b"M\0"), (0, b"M\0\0"),
                         (0, b"R100\0before\0A\0after\0")):
            with self.subTest(rc=rc, data=data), patch("review_check_map.subprocess.run") as git:
                git.return_value = subprocess.CompletedProcess("git", rc, stdout=data)
                with self.assertRaisesRegex(ValueError, "diff for fixture"):
                    changed_paths(".", "start", "head", context="fixture")


if __name__ == "__main__":
    unittest.main()
