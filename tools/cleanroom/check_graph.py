"""Usage: python3 check_graph.py ARCHIVE PUBLISHER_RECEIPT CR5_CASES NEW_DB"""
import sys
from contextlib import closing
from pathlib import Path

from catalog_graph import build, check, links, pinned, readonly

CASES = "c25571b138eb0ada6b9abd1e9059443688d9ae59d064c5cc257d5e7781947451"


def verify(db, cases):
    tests = [c for c in pinned(cases, CASES) if "CR5-Q071" <= c["id"] <= "CR5-Q090"]
    check(len(tests) == 20, "cohort")
    for c in tests:
        _, a, ra = c["target"]
        _, b, rb, digest = c["graph"]
        for src, origin, dest, ref, text, direction in [
            (a, ra, b, rb, digest, "forward"), (b, rb, a, ra, c["textSHA"], "reverse")
        ]:
            rows = links(db, src, origin, dest)
            check(sum(r[0] == direction and r[2] == ref and r[4] == text for r in rows) == 1, c["id"])
            check(not links(db, src, origin, "unknown"), "edition isolation")
    check(not links(db, a, ra.rsplit(":", 1)[0], b), "chapter")
    check(not links(db, a, ra + "-2", b), "range")
    check(db.execute("PRAGMA integrity_check").fetchall() == [("ok",)], "integrity")
    check(not db.execute("PRAGMA foreign_key_check").fetchall(), "foreign keys")
    check(db.execute("SELECT count(*) FROM refs WHERE refs MATCH 'Genesis'").fetchone()[0], "FTS5")
    print("Q071-Q090 both directions and text hashes PASS", db.execute(
        "SELECT status,count(*) FROM resolution GROUP BY status").fetchall())


if __name__ == "__main__":
    root, receipt, cases, output = map(Path, sys.argv[1:])
    build(root, receipt, output)
    with closing(readonly(output)) as conn:
        verify(conn, cases)
