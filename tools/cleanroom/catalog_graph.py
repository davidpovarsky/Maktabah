"""Internal Catalog14 overlay. Never modifies the admitted ZIPs or graph v2."""
import hashlib
import io
import json
import sqlite3
import zipfile
from contextlib import closing
from pathlib import Path
from tempfile import TemporaryDirectory

CATALOG = "54289733f04044e121a74add5a7ef03bdf4b7dbd8d864e880cf85b60409799c1"
RECEIPT = "443fef450f5e8e9dcf9add1350c8faadf29c4e61241f2740ee918839da07c96f"
BASE = "accc9263f0afdf5c69b50b6093bc684678c399f5a28936925740af30fbaede6c"
SCHEMA = """
CREATE TABLE meta(key TEXT PRIMARY KEY,value TEXT NOT NULL);
CREATE TABLE editions(work TEXT, edition TEXT PRIMARY KEY, segments TEXT, license TEXT,
                      attribution TEXT, revision TEXT);
CREATE TABLE endpoint(id INTEGER PRIMARY KEY, edition TEXT REFERENCES editions,
                      ref TEXT, ordinal INTEGER, textSHA TEXT, UNIQUE(edition,ordinal));
CREATE INDEX exact_ref ON endpoint(edition,ref);
CREATE TABLE edges(a TEXT, ra TEXT, b TEXT, rb TEXT, kind TEXT, provenance TEXT UNIQUE,
                   PRIMARY KEY(a,ra,b,rb,kind));
CREATE INDEX edges_b ON edges(b,rb);
CREATE TABLE resolution(work TEXT,ref TEXT,edition TEXT REFERENCES editions,
                        status TEXT, point INTEGER REFERENCES endpoint,
                        PRIMARY KEY(work,ref,edition));
CREATE INDEX by_edition ON resolution(edition,ref);
CREATE UNIQUE INDEX reverse_point ON resolution(point);
CREATE VIRTUAL TABLE refs USING fts5(ref);
"""


def check(condition, reason):
    if not condition:
        raise ValueError(reason)


def sha(data):
    return hashlib.sha256(data).hexdigest()


def pinned(path, digest):
    raw = path.read_bytes()
    check(sha(raw) == digest, "input checksum")
    return json.loads(raw)


def generation(root):
    catalog = pinned(root / "catalog.json", CATALOG)
    check(catalog["scope"] == "INTERNAL_ONLY", "catalog scope")
    graph = root / "relationships.sqlite"
    with graph.open("rb") as stream:
        check(hashlib.file_digest(stream, "sha256").hexdigest() == BASE, "graph generation")
    with closing(readonly(graph)) as db:
        meta = dict(db.execute("SELECT key,value FROM meta"))
        check(meta["catalogSHA256"] == CATALOG and meta["scope"] == catalog["scope"]
              and meta["schema"] == "internal-edition-graph-sqlite-v2", "base binding")
    return catalog, meta


def readonly(path):
    return sqlite3.connect(path.resolve().as_uri() + "?mode=ro&immutable=1", uri=True)


def index_book(db, path, book, wanted):
    raw = path.read_bytes()
    check(sha(raw) == book["sha256"], "ZIP checksum")
    with zipfile.ZipFile(io.BytesIO(raw)) as archive:
        info = json.loads(archive.read(path.stem + "_index.json"))
        members = [key for key in archive.namelist() if key.endswith(".segments.json")]
        check(len(members) == 1, "segments member")
        data = archive.read(members[0])
    work, edition = book["workId"], book["editionId"]
    rights = info["provenance"]
    check(rights["approved"] is True and rights["license"] and rights["attribution"]
          and info["editionId"] == rights["edition_id"] == edition
          and info["workId"] == rights["work_id"] == work, "edition approval")
    check(sha(data) == book["segmentsSHA256"], "segments checksum")
    db.execute("INSERT INTO editions VALUES(?,?,?,?,?,?)",
               (work, edition, sha(data), rights["license"], rights["attribution"], rights["revision"]))
    for ordinal, segment in enumerate(json.loads(data)):
        ref = segment["ref"]
        if ref in wanted:
            db.execute("INSERT INTO endpoint(edition,ref,ordinal,textSHA) VALUES(?,?,?,?)",
                       (edition, ref, ordinal, sha(segment["text"].encode())))
    for ref in sorted(wanted):
        resolve(db, work, edition, ref)


def resolve(db, work, edition, ref):
    ids = db.execute("SELECT id FROM endpoint WHERE edition=? AND ref=?", (edition, ref)).fetchall()
    status = "exact" if len(ids) == 1 else "ambiguous" if ids else "unresolved"
    point = ids[0][0] if status == "exact" else None
    db.execute("INSERT INTO resolution VALUES(?,?,?,?,?)", (work, ref, edition, status, point))
    if point is not None:
        db.execute("INSERT INTO refs(rowid,ref) VALUES(?,?)", (point, ref))


def build(root, receipt, output, review=None):
    catalog, base = generation(root)
    proof = pinned(receipt, RECEIPT)
    check(proof["scope"] == base["scope"] and proof["catalogSHA256"] == CATALOG
          and proof["publisherManifestSHA256"] == base["sourceSHA256"], "receipt binding")
    with TemporaryDirectory(dir=output.parent) as tmp:
        stage = Path(tmp) / "index.sqlite"
        with closing(sqlite3.connect(stage)) as db, db:
            db.executescript("PRAGMA foreign_keys=ON;" + SCHEMA)
            if review is not None:
                import review_topics
                db.executescript(review_topics.DDL)
            metadata = dict(schema="internal-ref-overlay-v1", scope=base["scope"],
                            catalogSHA256=CATALOG, baseSHA256=BASE, receiptSHA256=RECEIPT,
                            attribution=base["attribution"], sourceSHA256=base["sourceSHA256"])
            if review is not None:
                if review.is_file():
                    metadata.update(sidecarSHA256=review_topics.SIDECAR)
                else:
                    metadata.update(review_topics.verified_search(review.resolve().parents[1]))
                metadata.update(scope="internal-review-only", schema=(
                    "internal-topic-sidecar-v1" if review.is_file() else "internal-topic-review-v1"),
                                resourcesSHA256=review_topics.RESOURCES,
                                topicRights="Sefaria, license unverified, no redistribution")
            db.executemany("INSERT INTO meta VALUES(?,?)", metadata.items())
            wanted = {}
            for row in proof["cases"]:
                check(row["direction"] == "forward", "direction")
                for side in ("source", "target"):
                    wanted.setdefault(row[side + "Work"], set()).add(row[side + "Ref"])
                db.execute("INSERT INTO edges VALUES(?,?,?,?,?,?)",
                           tuple(row[k] for k in ("sourceWork", "sourceRef", "targetWork",
                                                  "targetRef", "kind", "providerRowSHA256")))
            if review is not None:
                review_topics.import_topics(db, review, catalog, wanted)
            for name, book in catalog["books"].items():
                if book["workId"] in wanted:
                    index_book(db, root / "Library" / name, book, wanted[book["workId"]])
            if review is not None:
                review_topics.resolve_spans(db)
            check(set(wanted) == {r[0] for r in db.execute("SELECT work FROM editions")}, "missing work")
        output.hardlink_to(stage)


def links(db, source_edition, ref, target_edition):
    """Both editions are explicit. Never infer the other edition from a line number."""
    return db.execute("""
        WITH directed AS (
          SELECT a AS src,ra AS origin,b AS dst,rb AS dest,kind,provenance,'forward' AS direction
            FROM edges WHERE ra=?
          UNION ALL
          SELECT b,rb,a,ra,kind,provenance,'reverse' FROM edges WHERE rb=?
        )
        SELECT direction,kind,dest,p.ordinal,p.textSHA,provenance
          FROM directed
          JOIN resolution s ON s.work=src AND s.ref=origin AND s.edition=? AND s.status='exact'
          JOIN resolution t ON t.work=dst AND t.ref=dest AND t.edition=? AND t.status='exact'
          JOIN endpoint p ON p.id=t.point ORDER BY dest,kind,provenance
    """, (ref, ref, source_edition, target_edition)).fetchall()
