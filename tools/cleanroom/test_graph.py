import sqlite3
import unittest
from contextlib import closing
from pathlib import Path
from tempfile import TemporaryDirectory

import catalog_graph as graph
import review_topics as review


class Controls(unittest.TestCase):
    def test_ambiguous_and_missing(self):
        with closing(sqlite3.connect(":memory:")) as db:
            db.executescript(graph.SCHEMA)
            for ordinal in (1, 2):
                db.execute("INSERT INTO endpoint VALUES(?, 'e', 'Book 1:1', ?, 'hash')", (ordinal, ordinal))
            graph.resolve(db, "w", "e", "Book 1:1")
            graph.resolve(db, "w", "e", "Book 1")
            self.assertEqual(db.execute("SELECT status,point FROM resolution ORDER BY status").fetchall(),
                             [("ambiguous", None), ("unresolved", None)])
            self.assertFalse(db.execute("SELECT * FROM refs").fetchall())

    def test_no_range_guesses(self):
        for value in ["Book 1-3", "Book 1:2-1", "Book 1:2-2:3", "Book 1:02-4", "Book 1:2-999999"]:
            self.assertFalse(review.local_span(value))

    def test_span_requires_consecutive_ordered_points(self):
        with closing(sqlite3.connect(":memory:")) as db:
            db.executescript(graph.SCHEMA + review.DDL)
            db.execute("INSERT INTO requested_span VALUES('topic','w','Book 1:1-2','proof')")
            for edition, ordinals in [("valid", [3, 4]), ("gap", [3, 5]), ("reversed", [4, 3])]:
                db.execute("INSERT INTO editions(work,edition) VALUES('w',?)", (edition,))
                for i, ordinal in enumerate(ordinals, 1):
                    ref = f"Book 1:{i}"
                    db.execute("INSERT INTO endpoint(edition,ref,ordinal) VALUES(?,?,?)", (edition, ref, ordinal))
                    graph.resolve(db, "w", edition, ref)
            review.resolve_spans(db)
            self.assertEqual([row[1] for row in review.span(db, "topic", "valid", "Book 1:1-2")],
                             ["Book 1:1", "Book 1:2"])
            self.assertEqual(db.execute("SELECT edition FROM rejected_span ORDER BY edition").fetchall(),
                             [("gap",), ("reversed",)])

    def test_tamper(self):
        with TemporaryDirectory() as tmp:
            path = Path(tmp)
            (path / "catalog.json").write_text("{}")
            with self.assertRaises(ValueError):
                graph.generation(path)
            with self.assertRaises(ValueError):
                graph.pinned(path / "catalog.json", graph.RECEIPT)
            (path / "resource-test").mkdir()
            (path / "resource-test/search.db").write_bytes(b"stale")
            with self.assertRaises(ValueError):
                review.verified_search(path)
            with self.assertRaisesRegex(ValueError, "sidecar pin"):
                list(review.sidecar_rows(path / "resource-test/search.db"))
            (path / "inventory.json").write_text("{}")
            (path / "resources.jsonl").write_text("")
            with self.assertRaises(ValueError):
                list(review.rows(path))
