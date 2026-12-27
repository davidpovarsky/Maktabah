import sqlite3
import unittest

import recover_links as links


class AddressTests(unittest.TestCase):
    def setUp(self):
        self.index = links.Addresses()
        self.index.add("a", "Book", "one", ["Book 2a:1", "Book 2a:2", "Book 2a:3"])
        self.index.add("a", "Book", "two", ["Book 2a:1", "Book 2a:3"])
        self.index.add("b", "Other", "three", ["Other 1:1"])

    def test_range_needs_every_member_in_one_edition(self):
        self.assertEqual(self.index.resolve("a", "Book 2a:1-3"), ("one",))
        self.assertEqual(self.index.resolve("a", "Book 2a:1-2a:3"), ("one",))
        for ref in ("Book 2a", "Book 2a:1-2b:3", "Book 2a:3-1", "Book 2a:1-999999", "Other 1:1"):
            self.assertFalse(self.index.resolve("a", ref))
        self.index.add("a", "Book", "reordered", ["Book 2a:2", "Book 2a:1"])
        self.assertEqual(self.index.resolve("a", "Book 2a:1-2"), ("one",))

    def test_work_identity_and_duplicates(self):
        with self.assertRaises(ValueError):
            self.index.add("a", "Book", "duplicate", ["Book 2a:1"] * 2)
        with self.assertRaises(ValueError):
            self.index.add("different", "Book", "copy", ["Book 2a:1"])

    def test_selection_is_explicit_and_directed(self):
        db = sqlite3.connect(":memory:")
        self.addCleanup(db.close)
        db.executescript(links.SCHEMA)
        row = ("a", "Book 2a:1", "b", "Other 1:1", "commentary", "part", 3)
        for _ in range(2):
            links.insert(db, row)
        self.assertEqual(links.targets(db, self.index, "a", "Book 2a:1", "two", "three"),
                         [("b", "Other 1:1", "commentary", "part", 3)])
        for src, ref, first, last in [("b", "Other 1:1", "three", "one"),
                                      ("a", "Book 2a:1", "three", "two"),
                                      ("a", "Book 2a:1", "one", None),
                                      ("a", "Book 2a:1", "one", "one")]:
            self.assertFalse(links.targets(db, self.index, src, ref, first, last))
        with self.assertRaises(ValueError):
            links.insert(db, (*row[:4], "unsupported", "part", 4))
