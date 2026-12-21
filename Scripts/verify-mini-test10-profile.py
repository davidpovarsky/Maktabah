#!/usr/bin/env python3
"""Verify miniTest10 database, profile, and both engine manifests as one identity."""

from __future__ import annotations

import argparse
import hashlib
import json
from pathlib import Path
import re
import sqlite3


EXPECTED_BOOKS = [1, 28, 40, 103, 382, 3152, 3163, 3276, 3764, 3891]


def verify_zayit_schema(manifest: dict) -> None:
    # Release reuse and cache hits skip the packager. Match the app at this checkout.
    source = Path(__file__).resolve().parents[1] / "Source/ZayitSearch/ZayitSearchDistribution.swift"
    swift = source.read_text(encoding="utf-8")
    for name, actual in (
        ("currentSchemaVersion", manifest["manifestSchemaVersion"]),
        ("currentIndexSchemaVersion", manifest["engine"]["indexSchemaVersion"]),
    ):
        versions = re.findall(rf"^\s*static\s+let\s+{name}\s*=\s*([0-9]+)\s*$", swift, re.MULTILINE)
        if len(versions) != 1:
            raise ValueError(f"Cannot determine Zayit {name} from {source}")
        expected = int(versions[0])
        if type(actual) is not int or actual != expected:
            raise ValueError(f"miniTest10 Zayit {name}: app requires {expected}, artifact has {actual!r}")


def sha256(path: Path) -> str:
    value = hashlib.sha256()
    with path.open("rb") as handle:
        while chunk := handle.read(8 * 1024 * 1024):
            value.update(chunk)
    return value.hexdigest()


def main() -> None:
    parser = argparse.ArgumentParser()
    parser.add_argument("--profile", required=True, type=Path)
    parser.add_argument("--database", required=True, type=Path)
    parser.add_argument("--archive", required=True, type=Path)
    parser.add_argument("--otzaria-manifest", type=Path)
    parser.add_argument("--zayit-manifest", type=Path)
    args = parser.parse_args()
    profile = json.loads(args.profile.read_text(encoding="utf-8"))
    db_hash = sha256(args.database)
    archive_hash = sha256(args.archive)
    assert profile["profileID"] == "miniTest10" and profile["profileVersion"] == 6
    assert profile["sharedLexicalDatabase"] == {
        "bytes": 57122816,
        "releaseTag": "v0.3.0",
        "sha256": "b42e36626802629fed178068e8cf11f0f034d6f24ae3b72ac9999b9311bf299f",
    }
    assert profile["bookIDs"] == EXPECTED_BOOKS
    assert profile["sourceDatabase"]["databaseBytes"] == args.database.stat().st_size
    assert profile["sourceDatabase"]["databaseSHA256"] == db_hash
    assert profile["databaseCompressedBytes"] == args.archive.stat().st_size
    assert profile["databaseCompressedSHA256"] == archive_hash

    with sqlite3.connect(args.database) as database:
        books = [row[0] for row in database.execute("SELECT id FROM book ORDER BY id")]
        lines = database.execute("SELECT COUNT(*) FROM line").fetchone()[0]
        line_content = database.execute("SELECT COUNT(*) FROM line_content").fetchone()[0]
        links = database.execute("SELECT COUNT(*) FROM link").fetchone()[0]
        link_coverage = database.execute("SELECT COUNT(*) FROM link_coverage").fetchone()[0]
        suppressed_sides = database.execute("SELECT COUNT(*) FROM link_suppressed_side").fetchone()[0]
        dictionaries = database.execute("SELECT COUNT(*) FROM zstd_dict").fetchone()[0]
        schema_meta = dict(database.execute("SELECT key, value FROM schema_meta"))
        foreign_keys = database.execute("PRAGMA foreign_key_check").fetchall()
        integrity = database.execute("PRAGMA integrity_check").fetchone()[0]
    assert books == EXPECTED_BOOKS
    assert lines == 18879 and line_content == lines and links == 4851
    assert link_coverage == 1608 and suppressed_sides == 526 and dictionaries == 1
    assert schema_meta.get("db_schema_version") == "6" and schema_meta.get("db_version") == "32"
    assert not foreign_keys and integrity == "ok"

    if args.otzaria_manifest:
        manifest = json.loads(args.otzaria_manifest.read_text())
        assert manifest["profileID"] == "miniTest10" and manifest["profileVersion"] == 6
        assert manifest["sourceDatabase"]["databaseSHA256"] == db_hash
        assert manifest["sourceDatabase"]["databaseBytes"] == args.database.stat().st_size
        assert manifest["sourceDatabase"]["bookCount"] == 10
        assert manifest["sourceDatabase"]["repository"] == profile["sourceDatabase"]["repository"]
        assert manifest["sourceDatabase"]["releaseID"] == profile["sourceDatabase"]["releaseID"]
        assert manifest["sourceDatabase"]["releaseTag"] == profile["sourceDatabase"]["releaseTag"]
        assert manifest["sourceDatabase"]["assetID"] == profile["profileVersion"]
        assert manifest["sourceDatabase"]["assetName"] == "miniTest10-seforim.db.zst"
        assert manifest["sourceDatabase"]["sourceAssetDigest"] == f"sha256:{archive_hash}"
        lexical = manifest["resources"]["Application Support/Otzaria/lexical.db"]
        assert lexical["version"] == profile["sharedLexicalDatabase"]["releaseTag"]
        assert lexical["bytes"] == profile["sharedLexicalDatabase"]["bytes"]
        assert lexical["sha256"] == profile["sharedLexicalDatabase"]["sha256"]
    if args.zayit_manifest:
        manifest = json.loads(args.zayit_manifest.read_text())
        verify_zayit_schema(manifest)
        assert manifest["profileID"] == "miniTest10" and manifest["profileVersion"] == 6
        assert manifest["requiredDatabase"]["canonicalSHA256"] == db_hash
        assert manifest["requiredDatabase"]["compressedAssetSHA256"] == archive_hash
        assert manifest["requiredDatabase"]["bytes"] == args.database.stat().st_size
        assert manifest["requiredDatabase"]["releaseTag"] == profile["sourceDatabase"]["releaseTag"]
        assert manifest["counts"]["books"] == 10
        lexical = manifest["sharedLexicalDatabase"]
        assert lexical["version"] == profile["sharedLexicalDatabase"]["releaseTag"]
        assert lexical["bytes"] == profile["sharedLexicalDatabase"]["bytes"]
        assert lexical["sha256"] == profile["sharedLexicalDatabase"]["sha256"]

    print(json.dumps({
        "databaseBytes": args.database.stat().st_size,
        "databaseSHA256": db_hash,
        "compressedBytes": args.archive.stat().st_size,
        "compressedSHA256": archive_hash,
        "bookIDs": EXPECTED_BOOKS,
        "lines": lines,
        "lineContent": line_content,
        "links": links,
        "linkCoverage": link_coverage,
        "suppressedSides": suppressed_sides,
        "zstdDictionaries": dictionaries,
        "integrity": integrity,
    }, sort_keys=True))


if __name__ == "__main__":
    main()
