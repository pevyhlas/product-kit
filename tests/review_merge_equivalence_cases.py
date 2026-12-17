"""Exercise the local merge proof against disposable Git object graphs."""

from contextlib import chdir
import json
import os
from pathlib import Path
import subprocess
import sys
from tempfile import TemporaryDirectory
import unittest
from unittest.mock import patch

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "scripts"))
import review_merge as operator
from review_merge_equivalence import HISTORY_LIMIT, prove


POLICY = ".prdkit/memory/config.md"
PROTECTED = (".prdkit", ".github/workflows")
NOTE = ("notes", b"unrelated\n")


class GitGraph(unittest.TestCase):
    def setUp(self):
        temp = TemporaryDirectory()
        self.addCleanup(temp.cleanup)
        self.root = Path(temp.name)
        self.env = dict(PATH=os.environ["PATH"], HOME=temp.name, LC_ALL="C", GIT_CONFIG_NOSYSTEM="1",
                        GIT_ALLOW_PROTOCOL="", GIT_AUTHOR_NAME="Fixture", GIT_COMMITTER_NAME="Fixture",
                        GIT_AUTHOR_EMAIL="test@example.org", GIT_COMMITTER_EMAIL="test@example.org")
        self.git("init", "--quiet", "--template=", "--initial-branch=main")
        self.base = self.commit(None, ("topic", b"original\n"), (POLICY, b"protected\n"), ("old", b"old\n"))
        self.head = self.commit(self.base, ("topic", b"reviewed\n"))
        self.target = self.commit(self.base, NOTE)

    def git(self, *args, data=b""):
        return subprocess.check_output(["git", *args], input=data, cwd=self.root, env=self.env)

    def node(self, tree, *parents):
        args = [arg for parent in parents for arg in ("-p", parent)]
        return self.git("commit-tree", tree, *args, "-m", "fixture").decode().strip()

    def commit(self, parent, *edits, second=None):
        self.git("read-tree", parent or "--empty")
        for path, content in edits:
            if content is None:
                self.git("update-index", "--force-remove", "--", path)
            else:
                blob = self.git("hash-object", "-w", "--stdin", data=content).strip()
                self.git("update-index", "--add", "--cacheinfo", "100644", blob, path)
        return self.node(self.git("write-tree").strip(), *(p for p in (parent, second) if p))

    def merge(self, target, head=None):
        head = head or self.head
        tree = self.git("merge-tree", "--write-tree", head, target).strip()
        return self.node(tree, head, target)


class MergeCases(GitGraph):
    def refuse(self, message, merge, target=None, head=None):
        with self.assertRaisesRegex(ValueError, message):
            prove(self.root, head or self.head, merge, target or self.target, PROTECTED)

    def test_clean_merge_behind_verified_tip_is_read_only(self):
        target = self.commit(self.target, ("old", None), (b"new\n\xff", b"old\n"), ("data", b"\0binary"))
        merge = self.merge(target)
        tip = self.commit(target, ("later", b"later"))
        patch = self.git("diff", "--binary", "--no-renames", self.base, target)
        patch_id = self.git("patch-id", "--stable", data=patch).split()[0].decode()
        tree = self.git("rev-parse", merge + "^{tree}").decode().strip()
        (self.root / "topic").write_bytes(b"unstaged")
        self.git("update-ref", "refs/heads/main", tip)
        self.git("replace", merge, self.head)

        def snapshot():
            return {p: (p.stat().st_mtime_ns, p.read_bytes()) for p in self.root.rglob("*") if p.is_file()}

        before = snapshot()
        result = prove(self.root, self.head, merge, tip, PROTECTED)
        self.assertEqual(before, snapshot())
        self.assertEqual(result, dict(reviewed=self.head, merge=merge, target=tip, second_parent=target,
                                      merge_base=self.base, tree=tree, patch_id=patch_id, imported_commits=2))

    def test_parent_order_count_and_target_chain(self):
        merge = self.merge(self.target)
        tree = merge + "^{tree}"
        for wrong in (self.node(tree, self.target, self.head), self.node(tree, self.head, self.target, self.base),
                      self.commit(merge)):
            self.refuse("exactly two merge parents", wrong)
        self.refuse("divergent merge parents", self.merge(self.base), self.base)
        other = self.commit(self.base, ("other", b"x"))
        self.refuse("off the verified target first-parent", merge, self.merge(self.target, other))

    def test_multiple_or_absent_merge_bases(self):
        left, right = self.merge(self.target), self.merge(self.head, self.target)
        self.refuse("Ambiguous merge base", self.node(left + "^{tree}", left, right), right, left)
        unrelated = self.commit(None, NOTE)
        self.refuse("unique merge base", self.node(left + "^{tree}", self.head, unrelated), unrelated)

    def test_missing_objects_shallow_and_untrusted_inputs(self):
        merge = self.merge(self.target)
        self.refuse("merge parents", "f" * 40)
        self.refuse("verified target", merge, "f" * 40)
        self.refuse("full reviewed", merge, "HEAD")
        for paths in ([], "../policy", ["../policy"], [""]):
            with self.assertRaisesRegex(ValueError, "trusted literal"):
                prove(self.root, self.head, merge, self.target, paths)
        shallow = self.root / ".git/shallow"
        shallow.write_text(self.base + "\n")
        self.refuse("non-shallow", merge)
        shallow.unlink()
        blob = self.git("rev-parse", self.head + ":" + POLICY).decode().strip()
        (self.root / ".git/objects" / blob[:2] / blob[2:]).unlink()
        self.refuse("snapshot objects", merge)

    def test_tampered_result_and_empty_incoming_patch(self):
        extra = self.commit(self.head, NOTE, ("extra", b"added"), second=self.target)
        self.refuse("Nonempty remerge diff", extra)
        empty = self.commit(self.base)
        self.refuse("incoming patch", self.merge(empty), empty)

    def test_exact_tree_even_when_git_shows_no_file_diff(self):
        merge = self.merge(self.target)
        empty = self.git("mktree").strip()
        entries = self.git("ls-tree", "-z", merge) + b"040000 tree " + empty + b"\tempty\0"
        wrong = self.node(self.git("mktree", "-z", data=entries).strip(), self.head, self.target)
        self.assertEqual(self.git("show", "--format=", "--remerge-diff", wrong), b"")
        self.refuse("differs from clean merge-tree", wrong)

    def test_overlap_includes_deleted_and_both_rename_paths(self):
        renamed = self.commit(self.base, ("topic", None), ("dest", b"original\n"))
        for edits in [(("topic", None),), (("dest", b"original\n"),), (("topic", b"target\n"),)]:
            target = self.commit(self.base, *edits)
            self.refuse("paths overlap", self.node(renamed + "^{tree}", renamed, target), target, renamed)

    def test_overlap_names_a_path_without_emitting_control_characters(self):
        path = b"notes\n\t\x1b\xff"
        head = self.commit(self.head, (path, b"both"))
        target = self.commit(self.target, (path, b"both"))
        with self.assertRaises(ValueError) as error:
            prove(self.root, head, self.merge(target, head), target, PROTECTED)
        self.assertIn(r"paths overlap: 'notes\n\t\x1b\udcff'", str(error.exception))
        self.assertTrue(str(error.exception).isprintable())

    def test_policy_must_match_second_parent_and_not_drift(self):
        own = self.commit(self.head, (POLICY, b"new"))
        self.refuse("Merged protected paths", self.merge(self.target, own), head=own)
        drift = self.commit(self.target, (POLICY, None))
        self.refuse("Imported policy drift", self.merge(drift), drift)
        blocked = self.commit(self.target, (".github", b"file"))
        self.refuse("Imported policy drift", self.merge(blocked), blocked)

    def test_exact_protected_directories_and_shared_unprotected_directory(self):
        head = self.commit(self.head, (".github/a", b"a"))
        target = self.commit(self.target, (".github/b", b"b"))
        merge = self.merge(target, head)
        self.assertEqual(prove(self.root, head, merge, target, PROTECTED)["second_parent"], target)
        # A tree entry can change even when no file is listed under it.
        empty = self.git("mktree").strip()
        entries = self.git("ls-tree", "-z", merge) + b"040000 tree " + empty + b"\tpolicy\0"
        wrong = self.node(self.git("mktree", "-z", data=entries).strip(), head, target)
        with self.assertRaisesRegex(ValueError, "Merged protected paths"):
            prove(self.root, head, wrong, target, ["policy"])

    def test_transient_edit_and_rename_back(self):
        for move in (False, True):
            edits = [("topic", None), ("away", b"original\n")] if move else [("topic", b"different")]
            changed = self.commit(self.base, *edits)
            restored = self.commit(changed, ("topic", b"original\n"), ("away", None), NOTE)
            self.assertEqual(self.git("diff", self.target, restored), b"")
            self.refuse("Imported path overlap", self.merge(restored), restored)

    def test_terminal_trees_are_paths_on_both_sides_and_in_history(self):
        def add_empty(parent):
            entries = self.git("ls-tree", "-z", parent)
            entries += b"040000 tree " + self.git("mktree").strip() + b"\tnew\0"
            return self.node(self.git("mktree", "-z", data=entries).strip(), parent)

        head = add_empty(self.head)
        target = self.commit(self.target, ("new", b"file"))
        self.refuse("Reviewed and target paths overlap", self.merge(target, head), target, head)
        head = self.commit(self.head, ("new", b"file"))
        target = self.node(self.target + "^{tree}", add_empty(self.base))
        self.refuse("Imported path overlap", self.merge(target, head), target, head)

    def test_side_history_and_non_first_parent_edge(self):
        for path, reason in [(POLICY, "policy drift"), ("topic", "path overlap"), ("unrelated", None)]:
            changed = self.commit(self.base, (path, b"temporary"))
            restored = self.node(self.base + "^{tree}", changed)
            joined = self.commit(self.target, second=restored)
            merge = self.merge(joined)
            if reason:
                self.refuse("Imported " + reason, merge, joined)
            else:
                self.assertEqual(prove(self.root, self.head, merge, joined, PROTECTED)["imported_commits"], 4)
        # This second parent is already in H. Only the merge's edge to it exposes the overlap.
        base = self.commit(self.base, ("topic", b"new base"))
        head = self.commit(base, ("topic", b"new head"))
        target = self.commit(base, NOTE, second=self.base)
        self.refuse("Imported path overlap", self.merge(target, head), target, head)

    def test_walk_budgets_are_not_truncation(self):
        tip = self.target
        for _ in range(HISTORY_LIMIT):
            tip = self.node(self.target + "^{tree}", tip)
        self.refuse("first-parent walk exceeds", self.merge(self.target), tip)
        self.refuse("Imported history exceeds", self.merge(tip), tip)


class OperatorCases(GitGraph):
    def setUp(self):
        super().setUp()
        self.env["GIT_ALLOW_PROTOCOL"] = "file"
        self.remote = self.root / "upstream.git"
        self.git("init", "--bare", "--template=", "-q", "--initial-branch=main", self.remote)
        self.git("remote", "add", "origin", self.remote)
        self.config = dict(version=1, protected_paths=["rules"],
                           agent=dict(name="Lead Operator", email="lead@example.org"))
        self.base = self.commit(self.base, (operator.POLICY, json.dumps(self.config).encode()))
        self.head = self.commit(self.base, ("topic", b"reviewed"))
        self.target = self.commit(self.base, NOTE)
        self.git("push", "-q", "origin", self.target + ":refs/heads/main", self.head + ":refs/heads/feat/topic")
        self.git("remote", "set-head", "origin", "main")
        self.lead = ("lead-merge-main", "001-change", "feat/topic", self.head, "--reason", "strict-base")

    def invoke(self, *args, status=0):
        result = subprocess.run([sys.executable, "-IB", "-X", "utf8", operator.__file__, *args],
                                cwd=self.root, env=self.env, capture_output=True, text=True)
        self.assertEqual(result.returncode, status, result.stderr + result.stdout)
        self.assertEqual(result.stdout if status else result.stderr, "")
        return result.stderr if status else result.stdout

    def tip(self, name="feat/topic"):
        return self.git("--git-dir", self.remote, "rev-parse", "refs/heads/" + name).decode().strip()

    def test_explicit_update_and_read_only_recheck(self):
        dirty = self.root / operator.POLICY
        dirty.parent.mkdir(parents=True)
        dirty.write_text("invalid worktree config")
        index = (self.root / ".git/index").read_bytes()
        line = self.invoke(*self.lead)
        merged = self.tip()
        self.assertIn(f"merge={merged} second_parent={self.target}", line)
        self.assertIn(f"scope=merge-history target={self.target} policy={self.target}", line)
        self.assertIn("reason=strict-base pushed=true", line)
        self.assertEqual(self.tip("main"), self.target)
        message = self.git("cat-file", "commit", merged).decode()
        self.assertIn(f"parent {self.head}\nparent {self.target}\n", message)
        for role in ("author", "committer"):
            self.assertIn(f"{role} Lead Operator <lead@example.org> ", message)
        self.assertEqual(message.split("\n\n", 1)[1], f"001-change: Merge main {self.target[:8]} into feat/topic\n")
        check = self.invoke("merge-main-equivalence", self.head, merged, "--pr-branch", "feat/topic")
        self.assertEqual(check, line.split(" reason=")[0] + "\n")
        self.assertIn("PR head changed", self.invoke(*self.lead, status=1))
        self.assertEqual(self.tip(), merged)
        self.assertEqual(dirty.read_text(), "invalid worktree config")
        self.assertEqual((self.root / ".git/index").read_bytes(), index)

    def test_stale_target_and_existing_hook(self):
        for name in ("pre-push", "reference-transaction"):
            hook = self.root / ".git/hooks" / name
            hook.parent.mkdir(exist_ok=True)
            hook.write_text("#!/bin/sh\nexit 1\n")
            hook.chmod(0o700)
            self.assertIn(f"Existing {name} hook", self.invoke(*self.lead, status=1))
            self.assertEqual(self.tip(), self.head)
            self.assertEqual(self.git("rev-parse", "origin/feat/topic").decode().strip(), self.head)
            hook.unlink()
        self.git("update-ref", "refs/remotes/origin/main", self.base)
        self.assertIn("Stale", self.invoke(*self.lead, status=1))
        self.assertEqual(self.tip(), self.head)

    def test_empty_base_or_missing_tracking_ref_never_pushes(self):
        self.assertIn("short branch", self.invoke(*self.lead[:4], "", *self.lead[4:], status=1))
        self.git("update-ref", "-d", "refs/remotes/origin/main")
        self.assertIn("origin/main", self.invoke(*self.lead, status=1))
        self.assertEqual(self.tip(), self.head)

    def test_policy_and_history_refusals(self):
        git = operator.local_reader(self.root)
        self.assertEqual(operator.governance(git, self.target), ((*operator.PROTECTED, "rules"), (), self.config["agent"]))
        for bad in (b'{"version":true}', b'{"version":1,"version":1}', b'{"version":1,"agent":null}',
                    b'{"version":1,"protected_paths":["../file"]}', b'{"version":1,"protected_paths":["*"]}'):
            policy = self.commit(self.base, (operator.POLICY, bad))
            with self.assertRaises(ValueError):
                operator.governance(git, policy)
        target = self.commit(self.target, ("rules/item", b"new"))
        merge = self.merge(target)
        for candidate, reason in [(merge, "policy drift"), (self.commit(merge), "direct base merge")]:
            with self.assertRaisesRegex(ValueError, reason):
                operator.check_carry(self.root, self.target, target, self.head, candidate)
        self.git("push", "-q", "origin", target + ":refs/heads/main")
        self.assertIn("policy drift", self.invoke(*self.lead, status=1))
        self.assertEqual(self.tip(), self.head)

    def test_trusted_governance_distinguishes_staleness_from_carry(self):
        config = dict(version=2, trust_paths=["gate"], policy_paths=["team rules"])
        policy = self.commit(self.base, (operator.POLICY, json.dumps(config).encode()))
        command = ("governance", ".", policy)
        roots = json.loads(self.invoke(*command))
        self.assertIn("gate", roots["trust_paths"])
        self.assertIn("team rules", roots["policy_paths"])
        head = self.commit(policy, ("topic", b"work"))
        for path in ("team rules/a", ".claude/skills/a", ".github/workflows/test.yml",
                     ".prdkit/memory/agents.md", "gate-notes"):
            target = self.commit(policy, (path, b"text"))
            evidence = json.loads(self.invoke(*command, target, head))
            self.assertEqual(evidence, dict(roots, head=head, target=target, merge_base=policy, result="disjoint"))
            overlapping = self.commit(policy, (path, b"other"))
            self.assertIn("path overlap", self.invoke(*command, target, overlapping, status=1))
        for path in ("gate/code", POLICY, operator.POLICY, ".prdkit/.manifest", ".github/workflows/prdkit-review.yml"):
            target = self.commit(policy, (path, b"changed"))
            self.assertIn("trust drift", self.invoke(*command, target, head, status=1))
        reverted = self.node(policy + "^{tree}", target)
        self.assertIn("trust drift", self.invoke(*command, reverted, head, status=1))
        target = self.commit(policy, ("team rules/a", b"policy only"))
        operator.check_carry(self.root, policy, target, head, self.merge(target, head))
        edited = self.commit(head, ("team rules/b", b"PR policy"))
        with self.assertRaisesRegex(ValueError, "Merged protected paths"):
            operator.check_carry(self.root, policy, target, edited, self.merge(target, edited))
        for invalid in (dict(trust_paths=["../x"]), dict(policy_paths=["rules/*"]),
                        dict(policy_paths=["gate"]), dict(protected_paths=["legacy"]), dict(trust_paths="gate")):
            bad = self.commit(policy, (operator.POLICY, json.dumps(dict(config, **invalid)).encode()))
            self.assertIn(operator.POLICY, self.invoke("governance", ".", bad, status=1))

    def test_trust_follows_the_committed_kit_pin(self):
        config = b"## Configuration\n- adoption-source: vendor/kit\n"
        base = self.commit(self.base, (POLICY, config), (operator.POLICY, b'{"version":2}'))

        def pin(parent, revision):
            self.git("read-tree", parent)
            self.git("update-index", "--add", "--cacheinfo", "160000", revision, "vendor/kit")
            return self.node(self.git("write-tree").strip(), parent)

        start = pin(base, self.base)
        target = pin(start, self.target)
        for edit in (NOTE, (POLICY, config.replace(b"vendor/kit", b"elsewhere"))):
            head = self.commit(start, edit)
            self.assertIn("trust drift", self.invoke("governance", ".", target, target, head, status=1))
        head = self.commit(start, NOTE)
        with self.assertRaisesRegex(ValueError, "policy drift"):
            operator.check_carry(self.root, target, target, head, self.merge(target, head))

    def race(self, outcome, expected):
        candidate = self.merge(self.target)
        real = operator.run_git

        def transport(*args, **kw):
            if "push" in args:
                if outcome == "ancestor":
                    self.git("--git-dir", self.remote, "update-ref", "refs/heads/feat/topic", self.base)
                elif outcome == "competing":
                    self.git("push", "-q", self.remote, candidate + ":refs/heads/feat/topic")
                elif outcome == "lost":
                    real(*args, **kw)
                    raise ValueError("lost response")
            return real(*args, **kw)

        with chdir(self.root), patch.dict(os.environ, self.env, clear=True), \
                patch.object(operator, "run_git", side_effect=transport) as run:
            with self.assertRaisesRegex(ValueError, expected):
                operator.publish("feat/topic", self.head, candidate)
            self.assertEqual(self.tip(), self.base if outcome == "ancestor" else candidate)
            self.assertEqual(sum("push" in call.args for call in run.call_args_list), 1)
            self.assertEqual(run.call_args.args[0], "ls-remote")

    def test_remote_moves_to_other_ancestor_during_push(self):
        self.race("ancestor", "Cannot confirm")

    def test_concurrent_same_commit_does_not_prove_our_push(self):
        self.race("competing", "attribution unknown")

    def test_lost_response_after_acceptance(self):
        self.race("lost", "attribution unknown")


if __name__ == "__main__":
    unittest.main()
