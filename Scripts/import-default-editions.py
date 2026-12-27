#!/usr/bin/env python3
"""Build the app table from default-editions.json and its two audit sidecars."""
import argparse
import csv
import hashlib
import json
from pathlib import Path
from urllib.parse import urlsplit
import zipfile

ROOT = Path(__file__).resolve().parents[1] / "Source/LibraryBackend"
ALLOWED = {"Public Domain", "CC0", "CC BY", "CC BY-SA", "CC-BY", "CC-BY-SA"}
ROLES = {"source": ("he", "hebrew"), "translation": ("en", "english")}


def edition(row):
    key, role = row["workKey"], row["role"]
    title, url, label = row["versionTitle"], row["sourceURL"], row["license"]
    language, family = row["language"], row["languageFamilyName"]
    # Title equality includes the trailing space of Onkelos Genesis.
    if (not all(isinstance(v, str) and v.strip() and v.isprintable()
                for v in (key, role, title, language, family, label, url))
            or key.strip() != key or "|" in title or urlsplit(url).scheme not in ("http", "https")
            or not urlsplit(url).hostname or ROLES.get(role) != (language, family)):
        raise ValueError(f"Invalid identity for {key} / {role}")
    if label not in ALLOWED:
        raise ValueError(f"Unapproved licence for {key} / {role}: {label!r}")
    return dict(role=role, selection=dict(title=title, language=language),
                languageFamilyName=family, license=label, sourceURL=url)


def sections(row, audit):
    key = row["workKey"]
    known = {part[0] for part in audit["sections"]}
    enabled = known - set(audit["ineligible"])
    limits = set(row) & {"includeSections", "excludeSections"}
    if row["verdict"] == "REPLACE_WHERE_PRESENT" and len(limits) == 1:
        field = limits.pop()
        refs = row[field]
        if (not isinstance(refs, list) or not refs or not all(
                isinstance(ref, str) and ref.startswith((key + " ", key + ", ")) for ref in refs)):
            raise ValueError(f"Invalid section boundary for {key}")
        requested = set(refs) if field == "includeSections" else known - set(refs)
    elif row["verdict"] == "REPLACE" and not limits:
        requested = known
    else:
        raise ValueError(f"Unapproved or ambiguous scope for {key}")
    if len(known) != len(audit["sections"]) or not enabled or enabled != requested:
        raise ValueError(f"Section verdict disagrees with audit for {key}")
    result = {}
    for ref, original, candidate, overlap, *_ in audit["sections"]:
        if ref in enabled:
            if not (type(original) is int and 0 < original == candidate == overlap
                    and (ref == key or ref.startswith((key + " ", key + ", ")))):
                raise ValueError(f"Missing or extra positions in {ref}")
            result[ref[len(key):]] = original
    return result


def build(path):
    rows = json.loads(path.read_bytes())
    if not isinstance(rows, list) or not rows:
        raise ValueError("Expected a nonempty catalogue")
    with zipfile.ZipFile(ROOT / "Mishnah.bundledata") as archive:
        data = archive.read("books.json")
        if hashlib.sha256(data).hexdigest() != archive.read("books.sha256").decode():
            raise ValueError("Bad Mishnah checksum")
    books = json.loads(data)
    with path.with_name("section-audit.jsonl").open() as stream:
        audits = {x["id"]: x for x in map(json.loads, stream)}
    selected = {}
    with path.with_name("candidates.csv").open(encoding="utf-8-sig", newline="") as stream:
        for item in csv.DictReader(stream):
            if item["selected"] != "True":
                continue
            work, role = item["work"], item["role"]
            audit = audits[int(item["id"])]
            if ((work, role) in selected or (audit["work"], audit["role"], audit["edition"])
                    != (work, role, item["versionTitle"])):
                raise ValueError(f"Ambiguous audit for {work}")
            selected[work, role] = item, audit
            # The app JSON deliberately omits the Mishnah, including English.
            if work in books:
                row = dict(workKey=work, role=role, versionTitle=item["versionTitle"], language=item["language"],
                           languageFamilyName=item["languageFamilyName"], license=item["licence"],
                           sourceURL=item["sourceURL"], verdict=item["verdict"])
                if item["verdict"] == "REPLACE_WHERE_PRESENT":
                    row["excludeSections"] = audit["ineligible"]
                rows.append(row)

    editions, works, seen = [], {}, set()
    for row in sorted(rows, key=lambda x: (x["workKey"], x["role"])):
        entry = edition(row)
        key, role = row["workKey"], row["role"]
        item, audit = selected[key, role]
        if ((key, role) in seen or any(row[k] != item[k] for k in
                ("versionTitle", "language", "languageFamilyName", "verdict")) or row["license"] != item["licence"]):
            raise ValueError(f"Duplicate or unaudited switch for {key} / {role}")
        seen.add((key, role))
        allowed = sections(row, audit)
        if key in books and role == "source":
            book = books[key]
            if (entry["selection"]["title"] != book["title"] or entry["license"] != book["license"]
                    or any(not 1 <= int(ref) <= len(book["chapters"])
                           or len(book["chapters"][int(ref) - 1]) != n for ref, n in allowed.items())):
                raise ValueError(f"Bundle disagrees with audit for {key}")
        if entry not in editions:
            editions.append(entry)
        works.setdefault(key, []).append(dict(edition=editions.index(entry), sections=allowed))
    if len(books) != 63 or seen != set(selected) or not all((key, "source") in seen for key in books):
        raise ValueError("Incomplete import")
    return dict(editions=editions, works=works)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("catalogue", type=Path)
    parser.add_argument("--output", type=Path, default=ROOT / "DefaultEditions.bundledata")
    args = parser.parse_args()
    table = build(args.catalogue)
    data = json.dumps(table, ensure_ascii=False, sort_keys=True, separators=(",", ":")).encode()
    with zipfile.ZipFile(args.output, "w") as archive:
        archive.writestr(zipfile.ZipInfo("DefaultEditions.json"), data, zipfile.ZIP_DEFLATED, compresslevel=9)
    print(sum(map(len, table["works"].values())), "roles,", len(table["works"]), "works,",
          sum(len(r["sections"]) for rules in table["works"].values() for r in rules),
          "sections by role,", args.output.stat().st_size, "bytes")


if __name__ == "__main__":
    main()
