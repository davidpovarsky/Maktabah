#!/usr/bin/env python3
"""Rebuild the bundled public-domain source. Only validated editions may reach disk."""
import argparse
import concurrent.futures
import hashlib
import json
import re
import threading
import urllib.parse
import urllib.request
import zipfile
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
OUTPUT = ROOT / "Source/LibraryBackend/Mishnah.bundledata"
POLICY = (ROOT / "Source/LibraryBackend/LibraryBackendProtocols.swift").read_text()
EDITION = re.search(r'static let edition = LibraryTextVersionSelection\(title: "([^"]+)", language: "he"\)', POLICY)[1]
STOP = threading.Event()


def encoded(obj):
    return json.dumps(obj, sort_keys=True, ensure_ascii=False, separators=(",", ":")).encode()


def get(path):
    request = urllib.request.Request("https://www.sefaria.org/api/" + path,
                                     headers={"User-Agent": "text-version-check/1.0"})
    if STOP.is_set():
        raise RuntimeError("Stopped after request failure")
    try:
        with urllib.request.urlopen(request, timeout=25) as stream:
            return json.load(stream)
    except Exception:
        STOP.set()
        raise


def download(work):
    key = work["title"]
    last = len(work["chapters"])
    ref = f"{key} 1-{last}"
    query = urllib.parse.urlencode({"version": "hebrew|" + EDITION,
                                    "fill_in_missing_segments": 0, "return_format": "strip_only_footnotes"})
    response = get("v3/texts/" + urllib.parse.quote(ref.replace(" ", "_")) + "?" + query)
    version, = response["versions"]
    if (response["indexTitle"] != key or response["ref"] != ref or response.get("warnings")
            or version["language"] != "he" or version["versionTitle"] != EDITION
            or version["license"] != "Public Domain" or not version["isSource"]):
        raise ValueError(f"Unverified response for {key}")
    return dict(title=version["versionTitle"], heTitle=version["versionTitleInHebrew"],
                sourceURL=version["versionSource"], language=version["language"],
                license=version["license"], heWork=response["heIndexTitle"], chapters=version["text"])


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--cache", type=Path, help="optional directory for verified public-domain downloads")
    args = parser.parse_args()
    works = get("shape/Mishnah")
    if len({w["title"] for w in works}) != 63:
        raise ValueError("Unexpected Mishnah catalogue")

    def load(work):
        path = args.cache and args.cache / (work["title"] + ".json")
        if path and path.exists():
            return json.loads(path.read_bytes())
        result = download(work)
        if path:
            path.parent.mkdir(exist_ok=True, parents=True)
            path.write_bytes(encoded(result))
        return result

    books = {}
    with concurrent.futures.ThreadPoolExecutor(max_workers=3) as workers:
        for work, book in zip(works, workers.map(load, works)):
            key = work["title"]
            if (book["title"] != EDITION or book["license"] != "Public Domain"
                    or book["heWork"] != work["heTitle"] or book["language"] != "he"):
                raise ValueError(key)
            counts = work["chapters"]
            # Sefaria also indexes an appendix absent from this edition.
            if key == "Mishnah Bikkurim" and len(book["chapters"]) == 3:
                counts = counts[:3]
            if (list(map(len, book["chapters"])) != counts or not book["sourceURL"]
                    or not all(t.strip() for chapter in book["chapters"] for t in chapter)):
                raise ValueError(f"Unexpected gap in {key}")
            books[key] = book
    if any(json.dumps(key) not in POLICY for key in books):
        raise ValueError("Catalogue changed, verify canonical keys before rebuilding")
    payload = encoded(books)
    digest = hashlib.sha256(payload).hexdigest()
    with zipfile.ZipFile(OUTPUT, "w") as archive:
        for name, data in (("books.json", payload), ("books.sha256", digest.encode())):
            archive.writestr(zipfile.ZipInfo(name), data, zipfile.ZIP_DEFLATED, compresslevel=9)
    print(len(books), sum(len(b["chapters"]) for b in books.values()), digest, OUTPUT.stat().st_size)


if __name__ == "__main__":
    main()
