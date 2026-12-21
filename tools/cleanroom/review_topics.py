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
    for r in rows(folder):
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
                    hold("range", ref)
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
