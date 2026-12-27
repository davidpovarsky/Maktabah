"""Internal review of the pinned Sefaria topic_links slice, isolated from distribution."""
from collections import defaultdict
import hashlib
import json
import re

INVENTORY = "564560f78d004cc3bac023a4661a48ee79c5e8a0f39944b0716976216e6732d4"
RESOURCES = "24e0f28d296982d0a6addd081588d63eece412b37af0c73b05c5d8bc19ec298e"
DDL = """
CREATE TABLE topic(id TEXT PRIMARY KEY, titles TEXT, sourceSHA TEXT);
CREATE VIRTUAL TABLE topic_title USING fts5(id UNINDEXED, title);
CREATE TABLE topic_edge(src TEXT REFERENCES topic, dst TEXT REFERENCES topic,
                        kind TEXT, evidence TEXT, PRIMARY KEY(src,dst,kind,evidence));
CREATE INDEX topic_inbound ON topic_edge(dst,src);
CREATE TABLE about(topic TEXT REFERENCES topic,work TEXT,ref TEXT,evidence TEXT,
                   PRIMARY KEY(topic,work,ref,evidence));
CREATE INDEX about_reverse ON about(work,ref,topic);
CREATE TABLE requested_span(topic TEXT REFERENCES topic, work TEXT, ref TEXT, evidence TEXT);
CREATE TABLE rejected_span(evidence TEXT,edition TEXT REFERENCES editions,ref TEXT);
CREATE TABLE span_point(topic TEXT REFERENCES topic,ref TEXT,evidence TEXT,position INTEGER,
                        point INTEGER REFERENCES endpoint, PRIMARY KEY(topic,ref,evidence,point));
CREATE INDEX span_reverse ON span_point(point);
CREATE TABLE held(evidence TEXT, ref TEXT, reason TEXT);
"""


def rows(folder):
    raw = (folder / "inventory.json").read_bytes()
    data = (folder / "resources.jsonl").read_bytes()
    inventory = json.loads(raw)
    if (hashlib.sha256(raw).hexdigest() != INVENTORY
            or hashlib.sha256(data).hexdigest() != RESOURCES
            or inventory["resources_sha256"] != RESOURCES):
        raise ValueError("unreviewed generation")
    for line in data.splitlines():
        row = json.loads(line)
        if row["kind"] not in ("topic", "relation"):
            continue
        p = row["provenance"]
        if (p["verification"] != "verified" or p["scope"] != "internal-review-only"
                or p["source_url"] != inventory["source_url"]):
            raise ValueError("topic provenance")
        yield row


def import_topics(db, folder, catalog, wanted):
    titles = defaultdict(set)
    for book in catalog["books"].values():
        titles[book["title"]].add(book["workId"])
    topics, relations = set(), []
    for r in (sidecar_rows(folder) if folder.is_file() else rows(folder)):
        evidence = r["provenance"]["sha256"]
        if r["kind"] == "topic":
            topics.add(r["id"])
            db.execute("INSERT INTO topic VALUES(?,?,?)",
                       (r["id"], json.dumps(r["titles"], ensure_ascii=False), evidence))
            db.executemany("INSERT INTO topic_title VALUES(?,?)",
                           [(r["id"], title) for title in r["titles"].values()])
        else:
            relations.append((evidence, r["links"], r["refs"]))
    for evidence, links, refs in relations:
        def hold(reason, ref=None):
            db.execute("INSERT INTO held VALUES(?,?,?)", (evidence, ref, reason))

        if any(link["target"] not in topics for link in links):
            hold("missing_topic")
        elif len(links) == 2 and links[0]["type"] == "source" and not refs:
            db.execute("INSERT INTO topic_edge VALUES(?,?,?,?)",
                       (links[0]["target"], links[1]["target"], links[1]["type"], evidence))
        elif len(links) == 1 and links[0]["type"] == "about" and refs:
            for ref in refs:
                title, _, address = ref.rpartition(" ")
                if "-" in address:
                    members = local_span(ref)
                    if not members or len(titles[title]) != 1:
                        hold("unsupported_range", ref)
                        continue
                    work, = titles[title]
                    wanted.setdefault(work, set()).update(members)
                    db.execute("INSERT INTO requested_span VALUES(?,?,?,?)",
                               (links[0]["target"], work, ref, evidence))
                elif not re.fullmatch(r"[1-9][0-9]*[ab]?(?::[1-9][0-9]*)+", address):
                    hold("section_or_unsupported", ref)
                elif len(titles[title]) != 1:
                    hold("ambiguous_work" if titles[title] else "unknown_work", ref)
                else:
                    work, = titles[title]
                    wanted.setdefault(work, set()).add(ref)
                    db.execute("INSERT INTO about VALUES(?,?,?,?)",
                               (links[0]["target"], work, ref, evidence))
        else:
            hold("unsupported_relation")


def topics(db, edition, ref):
    return db.execute("""SELECT DISTINCT topic FROM resolution JOIN about USING(work,ref)
        WHERE edition=? AND ref=? AND status='exact' ORDER BY topic""", (edition, ref)).fetchall()


def references(db, topic, edition):
    return db.execute("""SELECT DISTINCT ref FROM about JOIN resolution USING(work,ref)
        WHERE topic=? AND edition=? AND status='exact' ORDER BY ref""", (topic, edition)).fetchall()


def verified_search(audit):
    """Reuse only the reviewed 175-document search generation; no re-embedding."""
    import sqlite3
    from contextlib import closing

    path = audit / "resource-test/search.db"

    def verify(path, expected):
        with path.open("rb") as file:
            if hashlib.file_digest(file, "sha256").hexdigest() != expected:
                raise ValueError("search generation mismatch: " + path.name)

    digest = "26541e7eca84041d3e34c63841efa00bfc739851a5d9d2c7cb7d57f59754c9a4"
    verify(path, digest)
    with closing(sqlite3.connect(path.as_uri() + "?mode=ro&immutable=1", uri=True)) as db:
        source, recipe, scope = db.execute("SELECT source,recipe,scope FROM meta").fetchone()
        model = json.loads(recipe)
        verify(path.with_name("selection.jsonl"), source)
        verify(path.with_name("resources.sqlite"), "d56934cc8f33f4af8afd7213eb47bae760aacb39cf6ba99403a03dfc99ed4636")
        for name, expected in model["assets"].items():
            verify(audit / "vector/model" / name, expected)
        if (scope != "internal-review-only" or model["dimensions"] != 384
                or db.execute("SELECT count(*) FROM docs WHERE length(vector)=384").fetchone()[0] != 175
                or not db.execute("SELECT id FROM lex WHERE lex MATCH 'marriage'").fetchone()):
            raise ValueError("search schema")
    return dict(reviewSearchSHA256=digest, reviewSelectionSHA256=source, reviewRecipe=recipe)


def related(db, topic):
    return db.execute("""SELECT 'out',kind,dst FROM topic_edge WHERE src=?
        UNION SELECT 'in',kind,src FROM topic_edge WHERE dst=? ORDER BY 1,2,3""",
                      (topic, topic)).fetchall()


def local_span(ref):
    """Only explicit same-parent numeric final components are supported."""
    start, _, end = ref.rpartition("-")
    prefix, colon, first = start.rpartition(":")
    if not colon or not re.fullmatch(r".+ [1-9][0-9]*[ab]?(?::[1-9][0-9]*)*", prefix):
        return ()
    if not re.fullmatch(r"[1-9][0-9]*", first) or not re.fullmatch(r"[1-9][0-9]*", end):
        return ()
    if not 0 < int(end) - int(first) < 512:
        return ()
    return tuple(f"{prefix}:{n}" for n in range(int(first), int(end) + 1))


def resolve_spans(db):
    for topic, work, ref, evidence in db.execute("SELECT * FROM requested_span"):
        members = local_span(ref)
        for edition, in db.execute("SELECT edition FROM editions WHERE work=?", (work,)):
            points = db.execute("""SELECT p.id,p.ordinal,p.ref FROM resolution r
                JOIN endpoint p ON p.id=r.point WHERE r.edition=? AND r.work=?
                AND r.status='exact' AND r.ref IN (SELECT value FROM json_each(?))
                ORDER BY p.ordinal""", (edition, work, json.dumps(members))).fetchall()
            if (tuple(p[2] for p in points) != members
                    or points[-1][1] - points[0][1] != len(members) - 1):
                db.execute("INSERT INTO rejected_span VALUES(?,?,?)", (evidence, edition, ref))
                continue
            db.executemany("INSERT INTO span_point VALUES(?,?,?,?,?)",
                           [(topic, ref, evidence, pos, p[0]) for pos, p in enumerate(points)])


def span(db, topic, edition, ref):
    return db.execute("""SELECT DISTINCT position,p.ref,p.textSHA FROM span_point s
        JOIN endpoint p ON p.id=s.point WHERE s.topic=? AND p.edition=? AND s.ref=?
        ORDER BY position""", (topic, edition, ref)).fetchall()


def covering(db, edition, ref):
    return db.execute("""SELECT DISTINCT topic,s.ref FROM endpoint p
        JOIN span_point s ON s.point=p.id WHERE p.edition=? AND p.ref=?
        ORDER BY topic,s.ref""", (edition, ref)).fetchall()


# This earlier sidecar contains a subset of citations and no E5 receipt.
# Keep its review identity distinct from the original JSONL + search overlay.
SIDECAR = "1a234f338cca33454103ba28a079e7fab129fe080fd6d13e7acc18aa8a146f3a"


def sidecar_rows(path):
    from contextlib import closing
    from catalog_graph import check, readonly

    with path.open("rb") as file:
        check(hashlib.file_digest(file, "sha256").hexdigest() == SIDECAR, "sidecar pin")
    with closing(readonly(path)) as db:
        meta = dict(db.execute("SELECT * FROM meta"))
        check(meta["scope"] == "internal-review-only" and meta["resources"] == RESOURCES, "sidecar scope")
        for key, titles, proof in db.execute("SELECT id,titles,provenance FROM resource WHERE kind='topic' ORDER BY id"):
            yield dict(kind="topic", id=key, titles=json.loads(titles), provenance=json.loads(proof))
        for src, dst, kind, proof in db.execute("""
            SELECT source,target,type,provenance FROM edge JOIN resource ON evidence=id
            WHERE kind='relation' ORDER BY evidence"""):
            yield dict(kind="relation", provenance=json.loads(proof), refs=[],
                       links=[dict(target=src, type="source"), dict(target=dst, type=kind)])
        # Only provider references survive. Discard past resolutions and look up
        # both ends afresh in Catalog14, without reading any other backend.
        for topic, ref, proof in db.execute("""
            SELECT resource_id,ref,provenance FROM anchor JOIN resource ON evidence=id
            WHERE backend='cleanroom' AND kind='relation' ORDER BY evidence,ref"""):
            yield dict(kind="relation", provenance=json.loads(proof), refs=[ref],
                       links=[dict(target=topic, type="about")])
