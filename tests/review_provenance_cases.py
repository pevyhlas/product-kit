"""Worker independence and disposable local Git inventory cases."""

from pathlib import Path
import sys
import unittest

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "scripts"))
sys.path.insert(0, str(Path(__file__).resolve().parent))
from review_merge import POLICY
from review_merge_equivalence_cases import GitGraph
from review_provenance import Commit, check_overlap, check_provenance, inventory, maker_row


FIRST = Commit("a" * 40, "First change", False)
MERGE = Commit("b" * 40, "Merge updates", True)
TIP = Commit("c" * 40, "Final change", False)
COMMITS = (FIRST, MERGE, TIP)
MAKERS = ((FIRST.sha, "one"), (MERGE.sha, "two"), (TIP.sha, "one"))


class ProvenanceCases(unittest.TestCase):
    def test_one_worker_can_make_every_commit(self):
        makers = [(commit.sha, "one") for commit in COMMITS]
        result = check_provenance(COMMITS, makers, (), "reader")
        self.assertTrue(result.eligible)
        self.assertEqual(result.excluded, {"one"})
        self.assertFalse(any(line.startswith("Multiple makers:") for line in result.diagnostics))

    def test_multiple_makers_and_repeat_worker(self):
        result = check_provenance(COMMITS, MAKERS, (), "reader")
        self.assertTrue(result.eligible)
        self.assertEqual(result.excluded, {"one", "two"})
        self.assertIn("Multiple makers: one, two", result.diagnostics)
        self.assertIn("EXCLUDED: two (maker bbbbbbbb)", result.diagnostics)
        self.assertIn("WARNING: No reviewer exclusions declared", result.diagnostics)

    def test_all_change_makers_stay_excluded_across_revisions(self):
        makers = MAKERS + (("d" * 40, "earlier"),)
        for worker in ("one", "two", "earlier"):
            with self.subTest(worker=worker):
                result = check_provenance(COMMITS, makers, (), worker)
                self.assertFalse(result.eligible)
                self.assertIn(f"Reviewer {worker} is excluded", result.refusals)

    def test_non_committers_keep_every_exclusion_regardless_of_lens(self):
        rows = (("prep", "read-only-prep"), ("writer", "patch-only"), ("prep", "input-author"))
        for worker in ("prep", "writer"):
            result = check_provenance(COMMITS, MAKERS, rows, worker)
            self.assertFalse(result.eligible)
            self.assertEqual(result.excluded, {"one", "two", "prep", "writer"})
            for name, kind in rows:
                self.assertIn(f"EXCLUDED: {name} ({kind})", result.diagnostics)
        reader = check_provenance(COMMITS, MAKERS, rows, "reader")
        self.assertTrue(reader.eligible)
        self.assertFalse(any(line.startswith("WARNING:") for line in reader.diagnostics))

    def test_refusal_still_discloses_every_gap_and_escapes_subjects(self):
        first = Commit(FIRST.sha, "Maker: one\r\nEXCLUDED: fake\t\x1b\u202e\\n", False)
        result = check_provenance((first, MERGE, TIP), ((TIP.sha, "one"),), (), "one")
        self.assertFalse(result.eligible)
        self.assertIn("Reviewer one is excluded", result.refusals)
        self.assertIn("Missing maker for merge commit bbbbbbbb", result.refusals)
        self.assertIn(r"UNATTRIBUTED: aaaaaaaa Maker: one\r\nEXCLUDED: fake\t\x1b\u202e\\n",
                      result.diagnostics)
        self.assertIn("UNATTRIBUTED: bbbbbbbb Merge updates", result.diagnostics)
        self.assertIn("WARNING: No reviewer exclusions declared", result.diagnostics)

    def test_earlier_commit_and_merge_each_required_for_an_independent_worker(self):
        for missing in COMMITS:
            with self.subTest(missing=missing):
                makers = [row for row in MAKERS if row[0] != missing.sha]
                result = check_provenance(COMMITS, makers, (), "reader")
                self.assertFalse(result.eligible)
                self.assertIn(f"UNATTRIBUTED: {missing.sha[:8]} {missing.subject}", result.diagnostics)

    def test_conflicting_rows_never_pick_a_winner(self):
        makers = MAKERS + ((FIRST.sha, "other"),)
        for rows in (makers, reversed(makers)):
            result = check_provenance(COMMITS, rows, (), "reader")
            self.assertFalse(result.eligible)
            self.assertEqual(result.excluded, {"one", "two", "other"})
            self.assertIn("Ambiguous maker for commit aaaaaaaa", result.refusals)
            self.assertIn("UNATTRIBUTED: aaaaaaaa First change", result.diagnostics)
        earlier = check_provenance((TIP,), makers, (), "reader")
        self.assertFalse(earlier.eligible)
        self.assertIn("Ambiguous maker for earlier commit aaaaaaaa", earlier.refusals)

    def test_short_ids_are_only_for_display(self):
        other = FIRST.sha[:8] + "d" * 32
        result = check_provenance((FIRST,), ((other, "one"),), (), "reader")
        self.assertFalse(result.eligible)
        self.assertIn("UNATTRIBUTED: aaaaaaaa First change", result.diagnostics)

    def test_unresolved_identities_and_unknown_kind_cannot_pass(self):
        for worker in (None, "", " ", "name\n"):
            with self.subTest(worker=worker):
                result = check_provenance(COMMITS, MAKERS + ((TIP.sha, worker),), (), "reader")
                self.assertFalse(result.eligible)
                self.assertIn("UNATTRIBUTED: cccccccc Final change", result.diagnostics)
                self.assertFalse(check_provenance(COMMITS, MAKERS, (), worker).eligible)
                rows = ((worker, "input-author"),)
                self.assertFalse(check_provenance(COMMITS, MAKERS, rows, "reader").eligible)
        result = check_provenance(COMMITS, MAKERS, (("prep", "remove"),), "reader")
        self.assertFalse(result.eligible)
        self.assertIn("prep", result.excluded)

    def test_empty_inventory_cannot_establish_independence(self):
        self.assertFalse(check_provenance((), (), (), "reader").eligible)


def maker(sha, **changes):
    return dict(sha=sha, worker="one", name="Fixture", email="test@example.org") | changes


class MakerCases(GitGraph):
    def row(self, sha, **coauthors):
        return maker_row(self.root, "001-example", sha, "one", coauthors)

    def test_exact_coauthors_and_git_author_in_maker_row(self):
        other = "Other <other@example.org>"
        third = "Third <third@example.org>"
        message = f"Not a worker\n\nCo-Authored-By: {other}\nCo-authored-by: {third}"
        self.env.update(GIT_COMMITTER_NAME="Publisher", GIT_COMMITTER_EMAIL="app@example.org")
        sha = self.git("commit-tree", self.head + "^{tree}", "-p", self.base, "-m", message).decode().strip()
        mapping = {third: "three", other: "two"}
        patch = self.git("diff", "--binary", "--full-index", self.base, sha)
        expected = self.git("patch-id", "--stable", data=patch).decode().split()[0]
        self.assertEqual(self.row(sha, **mapping),
                         maker(sha, change="001-example", kind="maker", coauthors=mapping, patch_id=expected))
        for wrong in ({other: "two"}, {other.lower(): "two", third: "three"}, dict(mapping, extra="four"),
                      {other: None, third: "three"}):
            with self.assertRaisesRegex(ValueError, "Co-authored-by"):
                self.row(sha, **wrong)

    def test_root_and_first_parent_merge_patch(self):
        root = self.commit(None, ("notes", b"unrelated\n"))
        merge = self.merge(self.target)
        expected = self.row(self.target)["patch_id"]
        self.assertIsNotNone(expected)
        self.assertEqual(self.row(root)["patch_id"], expected)
        self.assertEqual(self.row(merge)["patch_id"], expected)
        with self.assertRaisesRegex(ValueError, "patch overlap"):
            check_overlap(self.root, [Commit(merge, "", True)], [root])

    def test_disconnected_normalized_worker_patch_behind_topic_merge(self):
        side = self.commit(self.target, ("more", b"second change\n"))
        merge = self.merge(side)
        commits, _, problems = inventory(self.root, self.base, merge, self.base, self.base, [])
        self.assertFalse(problems)
        earlier = self.commit(None, ("notes", b"un related \n"))
        check_overlap(self.root, [c for c in commits if c.sha != self.target], [earlier])
        with self.assertRaisesRegex(ValueError, f"patch overlap: {earlier[:8]}.*{self.target[:8]}"):
            check_overlap(self.root, commits, [earlier, earlier])

    def test_empty_patches_are_distinct_unless_same_commit(self):
        empty = self.commit(self.head)
        commits = [Commit(empty, "", False)]
        self.assertIsNone(self.row(empty)["patch_id"])
        check_overlap(self.root, commits, [self.commit(self.target)])
        check_overlap(self.root, commits, [])
        with self.assertRaisesRegex(ValueError, "commit overlap"):
            check_overlap(self.root, commits, [empty])

    def test_binary_payload_is_part_of_patch_identity(self):
        binary = ("asset", b"\x00\x01\xff")
        head = self.commit(self.head, binary)
        commits = [Commit(head, "", False)]
        self.assertIsNotNone(self.row(head)["patch_id"])
        check_overlap(self.root, commits, [self.commit(None, ("asset", b"\x00\x02\xff"))])
        with self.assertRaisesRegex(ValueError, "patch overlap"):
            check_overlap(self.root, commits, [self.commit(None, binary)])

    def test_missing_tree_cannot_be_reported_as_empty_patch(self):
        empty = self.commit(self.head)
        tree = self.git("rev-parse", empty + "^{tree}").decode().strip()
        (self.root / ".git/objects" / tree[:2] / tree[2:]).unlink()
        with self.assertRaises(ValueError):
            self.row(empty)

    def test_invalid_missing_and_non_commit_objects_refuse(self):
        blob = self.git("rev-parse", self.head + ":topic").decode().strip()
        for invalid in ("HEAD", self.head[:8], "d" * 40, blob, None):
            with self.subTest(invalid=invalid):
                with self.assertRaises(ValueError):
                    check_overlap(self.root, [Commit(self.head, "", False)], [invalid])
                with self.assertRaises(ValueError):
                    check_overlap(self.root, [Commit(invalid, "", False)], [self.base])
                with self.assertRaises(ValueError):
                    self.row(invalid)
        (self.root / ".git/objects" / blob[:2] / blob[2:]).unlink()
        with self.assertRaises(ValueError):
            check_overlap(self.root, [Commit(self.head, "", False)], [self.base])


class InventoryCases(GitGraph):
    def message(self, tree, parents, message):
        args = [arg for parent in parents for arg in ("-p", parent)]
        return self.git("commit-tree", tree + "^{tree}", *args, "-m", message).decode().strip()

    def test_exact_author_per_row_ignores_unrelated_history_and_mailmap(self):
        (self.root / ".mailmap").write_text("Alias <alias@example.org> <test@example.org>\n")
        rows = [maker(self.head), maker("d" * 40, name="Earlier"), maker(self.target, name="Other")]
        commits, proven, problems = inventory(self.root, self.base, self.head, self.target, self.base, rows)
        self.assertEqual(commits, [Commit(self.head, "fixture", False)])
        self.assertEqual((proven, problems), ({}, []))
        for wrong in (maker(self.head, name="fixture"), maker(self.head, email="Test@example.org")):
            result = inventory(self.root, self.base, self.head, self.target, self.base, rows + [wrong])
            self.assertEqual(result[2], [f"Author name or email mismatch for PR commit {self.head[:8]}"])

    def test_coauthors_are_checked_but_never_supply_worker_identity(self):
        pair = ["Other <other@example.org>", "Third <third@example.org>"]
        message = f"Co-authored-by: not a trailer\n\nCo-Authored-By: {pair[0]}\nCo-authored-by: {pair[1]}"
        head = self.message(self.head, [self.base], message)
        rows = [maker(head, coauthors=pair)]
        commits, _, problems = inventory(self.root, self.base, head, self.target, self.base, rows)
        self.assertEqual(problems, [])
        decision = check_provenance(commits, [(head, "one")], [("two", "input-author")], "two")
        self.assertFalse(decision.eligible)
        rows = [maker(head, coauthors=pair[:1])]
        _, _, problems = inventory(self.root, self.base, head, self.target, self.base, rows)
        self.assertEqual(len(problems), 1)
        self.assertIn(pair[1], problems[0])
        commits, _, problems = inventory(self.root, self.base, head, self.target, self.base, [])
        self.assertEqual(len(problems), 2)
        decision = check_provenance(commits, (), (), "reader")
        self.assertIn(f"UNATTRIBUTED: {head[:8]} Co-authored-by: not a trailer", decision.diagnostics)

    def test_topic_merge_includes_both_sides_and_escapes_trailer(self):
        side = self.message(self.target, [self.base], "Side\n\nCo-authored-by: Bad\x1b\u202e <a@b>")
        merge = self.merge(side)
        commits, proven, problems = inventory(self.root, self.base, merge, self.base, self.base, [])
        self.assertEqual({c.sha for c in commits}, {self.head, side, merge})
        self.assertEqual(proven, {})
        self.assertEqual(len(problems), 1)
        self.assertIn(r"Bad\x1b\u202e", problems[0])
        self.assertTrue(problems[0].isprintable())
        decision = check_provenance(commits, (), (), "reader")
        self.assertEqual(sum(line.startswith("UNATTRIBUTED:") for line in decision.diagnostics), 3)

    def test_proven_import_only_checks_email_and_keeps_merge_in_scope(self):
        imported = self.message(self.target, [self.base], "Imported\n\nCo-authored-by: Other <a@b>")
        target = self.commit(imported, ("second", b"also imported"))
        tip = self.commit(target, ("later", b"unrelated"))
        merge = self.merge(target)
        head = self.commit(merge, ("another", b"change"))
        rows = [maker(self.head), maker(head), maker(imported, name="Different")]
        commits, proven, problems = inventory(self.root, target, head, tip, self.base, rows)
        self.assertEqual(problems, [])
        self.assertEqual([c.sha for c in commits], [self.head, merge, head])
        self.assertEqual(proven[merge]["second_parent"], target)
        self.assertEqual(proven[merge]["imported_commits"], 2)
        self.assertEqual(proven[merge]["target"], tip)
        workers = [(r["sha"], r["worker"]) for r in rows]
        decision = check_provenance(commits, workers, (), "reader")
        self.assertIn(f"Missing maker for merge commit {merge[:8]}", decision.refusals)
        self.assertIn(f"UNATTRIBUTED: {merge[:8]} fixture", decision.diagnostics)
        rows.append(maker(imported, email="wrong@example.org"))
        _, _, problems = inventory(self.root, target, head, tip, self.base, rows)
        self.assertEqual(problems, [f"Author email mismatch for imported commit {imported[:8]}"])

    def test_proven_merge_itself_requires_exact_author_and_trailers(self):
        merge = self.message(self.merge(self.target), [self.head, self.target],
                             "Merge\n\nCo-authored-by: Other <a@b>")
        rows = [maker(self.head), maker(merge, name="Different")]
        _, proven, problems = inventory(self.root, self.target, merge, self.target, self.base, rows)
        self.assertIn(merge, proven)
        self.assertEqual(len(problems), 2)
        self.assertIn("Author name", problems[0])
        self.assertIn("Co-authored-by", problems[1])

    def test_failed_proof_requires_full_review_and_respects_trusted_policy(self):
        policy = self.commit(self.base, (POLICY, b'{"version":1,"protected_paths":["notes"]}'))
        extra = self.commit(self.head, ("notes", b"unrelated\n"), ("extra", b"x"), second=self.target)
        for merge, trusted in ((extra, self.base), (self.merge(self.target), policy)):
            commits, proven, problems = inventory(self.root, self.target, merge, self.target, trusted,
                                                   [maker(self.head), maker(merge)])
            self.assertEqual((proven, problems), ({}, []))
            self.assertEqual(commits[-1], Commit(merge, "fixture", True))

    def test_bad_ids_and_unavailable_history_refuse_safely(self):
        for head in ("HEAD", "d" * 40):
            commits, proven, problems = inventory(self.root, self.base, head, self.target, self.base, [])
            self.assertEqual((commits, proven), ([], {}))
            self.assertTrue(problems)


if __name__ == "__main__":
    unittest.main()
