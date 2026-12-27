"""Build an unsigned internal address overlay from the pinned Sefaria CSV shards.

Run with ARCHIVE PUBLISHER_RECEIPT SHARD_ROOT NEW_DB. No text, edition pairs
or ordinals are stored. Re-open using the same verified inputs for targets().
"""
from collections import Counter, defaultdict
from contextlib import closing
import csv
import io
import json
from pathlib import Path
import sqlite3
import sys
from tempfile import TemporaryDirectory
import zipfile

import catalog_graph as graph
from review_topics import local_span

# Keep in sync with RelationshipIndex.validateSpans. Empty is a provider value.
KINDS = {"", "allusion", "commentary", "ein mishpat", "mesorat hashas", "midrash",
         "mishnah in talmud", "quotation", "reference", "related", "sifrei mitzvot"}
SCHEMA = """
CREATE TABLE meta(key TEXT PRIMARY KEY, value TEXT NOT NULL);
CREATE TABLE candidate(src TEXT, origin TEXT, dst TEXT, dest TEXT, rawKind TEXT,
                       shard TEXT, physicalLine INTEGER,
                       PRIMARY KEY(src,origin,dst,dest,rawKind)) WITHOUT ROWID;
"""


def members(ref):
    # The publisher uses both abbreviated and repeated parent addresses.
    start, dash, end = ref.rpartition("-")
    if dash and ":" in end:
        parent, _, last = end.rpartition(":")
        if start.rpartition(":")[0].rpartition(" ")[2] != parent:
            return ()
        ref = start + "-" + last
    return local_span(ref)


class Addresses:
    def __init__(self):
        self.by_title = {}
        self.books = defaultdict(dict)

    def add(self, work, title, edition, refs):
        positions = {r: i for i, r in enumerate(refs)}
        graph.check(len(positions) == len(refs) and edition not in self.books[work], "duplicate address")
        graph.check(self.by_title.setdefault(title, work) == work, "ambiguous publisher title")
        self.books[work][edition] = positions

    def resolve(self, work, ref):
        editions = self.books.get(work, {})
        exact = tuple(key for key, index in editions.items() if ref in index)
        if exact:
            return exact
        span = members(ref)
        if not span:
            return ()
        return tuple(key for key, index in editions.items() if span[0] in index and
                     all(index.get(r) == index[span[0]] + i for i, r in enumerate(span)))


def load(root, catalog):
    result = Addresses()
    for name, book in catalog["books"].items():
        work = book["workId"]
        if not work.startswith("sefaria:"):
            continue
        raw = (root / "Library" / name).read_bytes()
        graph.check(graph.sha(raw) == book["sha256"], "ZIP checksum")
        with zipfile.ZipFile(io.BytesIO(raw)) as z:
            info = json.loads(z.read(name[:-4] + "_index.json"))
            data = z.read(name[:-4] + ".segments.json")
        p = info["provenance"]
        graph.check(p["approved"] is True and p["work_id"] == work == info["workId"]
                    and p["title"] == book["title"] == info["title"]
                    and p["edition_id"] == book["editionId"] == info["editionId"]
                    and p["sha256"] == book["segmentsSHA256"] == graph.sha(data), "edition binding")
        result.add(work, book["title"], book["editionId"], [r["ref"] for r in json.loads(data)])
    return result


def insert(db, row):
    graph.check(row[4] in KINDS and row[:2] != row[2:4], "invalid edge")
    return db.execute("INSERT OR IGNORE INTO candidate VALUES(?,?,?,?,?,?,?)", row).rowcount


def targets(db, index, work, ref, source_edition, target_edition):
    """Lookup by original citation (including its range), never by an interior line."""
    if source_edition not in index.resolve(work, ref):
        return []
    rows = db.execute("""SELECT dst,dest,rawKind,shard,physicalLine FROM candidate
                         WHERE src=? AND origin=? ORDER BY dst,dest,rawKind""", (work, ref))
    return [row for row in rows if row[2] in KINDS and target_edition in index.resolve(*row[:2])]


def existing(root):
    with closing(graph.readonly(root / "relationships.sqlite")) as db:
        return set(db.execute("""SELECT a.work,ra,raEnd,b.work,rb,rbEnd,rawKind
                                 FROM edges JOIN books a ON a.id=edges.a JOIN books b ON b.id=edges.b"""))


def address(work, ref, choices, books):
    if ref in books[work][choices[0]]:
        return work, ref, None
    span = members(ref)
    return work, span[0], span[-1]


def recover(db, index, base, shards, folder):
    counts, held, added = Counter(), Counter(), Counter()
    for shard in sorted(shards, key=lambda s: s["name"]):
        name = shard["name"]
        raw = (folder / name).read_bytes()
        graph.check(graph.sha(raw) == shard["sha256"], "publisher shard")
        rows = csv.reader(io.StringIO(raw.decode("utf-8-sig"), newline=""), strict=True)
        graph.check(next(rows)[:5] == ["Citation 1", "Citation 2", "Conection Type", "Text 1", "Text 2"],
                    "publisher header")
        for ra, rb, kind, ta, tb, ca, cb in rows:
            if kind not in KINDS:
                held[kind] += 1
                continue
            a, b = index.by_title.get(ta), index.by_title.get(tb)
            if not a or not b:
                counts["missing_work"] += 1
                continue
            left, right = index.resolve(a, ra), index.resolve(b, rb)
            if not left or not right:
                counts["unresolved"] += 1
                continue
            x, y = address(a, ra, left, index.books), address(b, rb, right, index.books)
            if x == y:
                counts["self"] += 1
            elif (*x, *y, kind) in base:
                counts["already_present"] += 1
            elif insert(db, (a, ra, b, rb, kind, name, rows.line_num)):
                added[kind] += 1
                label = "span" if x[2] or y[2] else "point"
                counts[label + ("_multiple" if len(left) > 1 or len(right) > 1 else "_single")] += 1
            else:
                counts["duplicate"] += 1
        graph.check(rows.line_num == shard["lastPhysicalLine"], "publisher length")
    return dict(classified=counts, outside_contract=held, candidates=added,
                rows=counts.total() + held.total())


def build(root, receipt, folder, output):
    catalog, meta = graph.generation(root)
    proof = graph.pinned(receipt, graph.RECEIPT)
    graph.check(proof["catalogSHA256"] == graph.CATALOG and proof["scope"] == meta["scope"]
                and proof["publisherManifestSHA256"] == meta["sourceSHA256"], "receipt binding")
    index = load(root, catalog)
    with TemporaryDirectory(dir=output.parent) as tmp:
        stage = Path(tmp) / "overlay.sqlite"
        with closing(sqlite3.connect(stage)) as db, db:
            db.executescript(SCHEMA)
            pins = dict(scope="internal-review-only", schema="work-candidates-v1",
                        catalogSHA256=graph.CATALOG, baseSHA256=graph.BASE, receiptSHA256=graph.RECEIPT,
                        attribution=meta["attribution"], sourceSHA256=meta["sourceSHA256"])
            db.executemany("INSERT INTO meta VALUES(?,?)", pins.items())
            stats = recover(db, index, existing(root), proof["verifiedPublisherShards"], folder)
            graph.check(db.execute("PRAGMA integrity_check").fetchall() == [("ok",)], "integrity")
        output.hardlink_to(stage)
    return stats


if __name__ == "__main__":
    print(json.dumps(build(*map(Path, sys.argv[1:])), sort_keys=True))
