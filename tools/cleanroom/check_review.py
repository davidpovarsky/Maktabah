"""Usage: python3 check_review.py ARCHIVE RECEIPT CASES VALIDATED_DIR NEW_DB"""
from contextlib import closing
from pathlib import Path
import sys

from catalog_graph import build, check, readonly
from check_graph import verify
from review_topics import topics, references, related


def audit(db):
    check(dict(db.execute("SELECT * FROM meta"))["scope"] == "internal-review-only", "scope")
    check(db.execute("SELECT count(*) FROM topic").fetchone()[0] == 24000, "topics")
    check(db.execute("SELECT id FROM topic_title WHERE topic_title MATCH 'Fasting' AND id='topic:fasting'").fetchone(), "titles")
    check(("out", "is-a", "topic:days") in related(db, "topic:fasting"), "topic direction")
    check(("in", "is-a", "topic:fasting") in related(db, "topic:days"), "inverse direction")
    check(not topics(db, "invalid", "Sotah 30b:16"), "edition refusal")
    hits = db.execute("""SELECT DISTINCT topic,edition,ref FROM about JOIN resolution USING(work,ref)
                         WHERE status='exact' ORDER BY topic,edition,ref""").fetchall()
    check(hits, "empty projection")
    for topic, edition, ref in hits:
        check((topic,) in topics(db, edition, ref) and (ref,) in references(db, topic, edition), "roundtrip")
    print("exact topic roundtrips", len(hits))
    print("held", db.execute("SELECT reason,count(*) FROM held GROUP BY reason").fetchall())
    for table in ["topic_edge", "about", "editions", "endpoint"]:
        print(table, db.execute("SELECT count(*) FROM " + table).fetchone()[0])


if __name__ == "__main__":
    root, receipt, cases, review, output = map(Path, sys.argv[1:])
    build(root, receipt, output, review)
    with closing(readonly(output)) as conn:
        verify(conn, cases)
        audit(conn)
