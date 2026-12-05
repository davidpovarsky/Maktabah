#!/usr/bin/env python3
"""Exercise the unmodified Swift bridge/repository against an original native Zayit library.

The caller supplies the native library and builder from the repository's locked
Rust sources. This tool never downloads or rebuilds a production index. Without
--paths-json it creates an isolated 127-row SQLite/Tantivy fixture. With that
option it opens the explicitly supplied existing corpus/index pair read-only.
"""
import argparse
import hashlib
import json
import pathlib
import sqlite3
import subprocess
import sys
import time

ROOT = pathlib.Path(__file__).resolve().parents[1]
SOURCES = [
    "Vendor/ZayitSearchPort/Swift/ZayitSearchModels.swift",
    "Vendor/ZayitSearchPort/Swift/ZayitSearchEngineBridge.swift",
    "Vendor/ZayitSearchPort/Swift/ZayitSearchRepository.swift",
    "Tests/HQ/search/ZayitRepositoryNativeTests.swift",
]


def make_fixture(root, builder):
    root.mkdir(parents=True, exist_ok=False)
    database = root / "seforim.db"
    lexical = root / "lexical.db"
    index = root / "zayit-search-index"
    with sqlite3.connect(database) as db:
        db.executescript("""
        CREATE TABLE category(id INTEGER PRIMARY KEY, parentId INTEGER);
        CREATE TABLE book(id INTEGER PRIMARY KEY, categoryId INTEGER NOT NULL,
                          title TEXT NOT NULL, orderIndex INTEGER, isBaseBook INTEGER, filePath TEXT);
        CREATE TABLE line(id INTEGER PRIMARY KEY, bookId INTEGER NOT NULL,
                          lineIndex INTEGER NOT NULL, content TEXT NOT NULL);
        INSERT INTO category VALUES (1,NULL),(2,1),(3,1);
        INSERT INTO book VALUES (10,2,'ספר יסוד',100,1,'demo/sefer-yesod'),
                                (20,3,'ספר אחר',100,0,'demo/sefer-acher');
        INSERT INTO line VALUES (101,10,0,'<p>שָׁלוֹם בַּיִת מיוחד ואור גדול</p>'),
                                (201,20,0,'שלום בית ואור גדול');
        """)
        db.executemany("INSERT INTO line VALUES (?,10,?,?)",
                       [(1000 + i, i, f"מבחןעימוד רשומה {i}") for i in range(1, 126)])
        # The original decoder reads reference from the optional source heRef column.
        # The native metadata assertions require that fixture column to be populated.
        db.execute("ALTER TABLE line ADD COLUMN heRef TEXT")
        db.execute("UPDATE line SET heRef=(SELECT title FROM book WHERE book.id=line.bookId)||' '||(lineIndex+1)")
    with sqlite3.connect(lexical) as db:
        db.executescript("""
        CREATE TABLE base(id INTEGER PRIMARY KEY,value TEXT NOT NULL);
        CREATE TABLE surface(id INTEGER PRIMARY KEY,base_id INTEGER NOT NULL,value TEXT NOT NULL);
        CREATE TABLE variant(id INTEGER PRIMARY KEY,value TEXT NOT NULL);
        CREATE TABLE surface_variant(surface_id INTEGER NOT NULL,variant_id INTEGER NOT NULL);
        INSERT INTO base VALUES (1,'שלום');
        INSERT INTO surface VALUES (1,1,'שלום');
        INSERT INTO variant VALUES (1,'שלוה');
        INSERT INTO surface_variant VALUES (1,1);
        """)
    result = subprocess.run([str(builder), str(database), str(index)], capture_output=True, text=True)
    (root / "builder.log").write_text(result.stdout + result.stderr)
    result.check_returncode()
    return {"seforim_db": str(database), "lexical_db": str(lexical), "index_dir": str(index)}


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--native-library", type=pathlib.Path, required=True)
    parser.add_argument("--index-builder", type=pathlib.Path)
    parser.add_argument("--swiftc", default="swiftc")
    parser.add_argument("--output", type=pathlib.Path, required=True)
    parser.add_argument("--paths-json", type=pathlib.Path)
    args = parser.parse_args()
    output = args.output.resolve()
    output.mkdir(parents=True, exist_ok=True)
    if (output / "summary.json").exists():
        parser.error("use a fresh output directory to preserve prior evidence")
    if args.paths_json:
        paths = json.loads(args.paths_json.read_text())
        mode = "corpus"
    elif args.index_builder:
        paths = make_fixture(output / "fixture", args.index_builder.resolve())
        mode = "fixture"
    else:
        parser.error("--index-builder is required for the isolated fixture")
    executable = output / "zayit-service-native"
    cmd = [args.swiftc, "-parse-as-library", *[str(ROOT / p) for p in SOURCES],
           str(args.native_library.resolve()), "-o", str(executable)]
    compiled = subprocess.run(cmd, capture_output=True, text=True)
    (output / "compile.log").write_text(compiled.stdout + compiled.stderr)
    compiled.check_returncode()
    report_path = output / "service.json"
    started = time.monotonic()
    result = subprocess.run([str(executable), paths["seforim_db"], paths["lexical_db"],
                             paths["index_dir"], mode, str(report_path)],
                            capture_output=True, text=True)
    (output / "runtime.log").write_text(result.stdout + result.stderr)
    report = json.loads(report_path.read_text()) if report_path.exists() else {"passed": False}
    identity_checks = 0
    if report.get("pages"):
        with sqlite3.connect(pathlib.Path(paths["seforim_db"]).resolve().as_uri() + "?mode=ro",
                             uri=True) as db:
            columns = {r[1] for r in db.execute("PRAGMA table_info(book)")}
            line_columns = {r[1] for r in db.execute("PRAGMA table_info(line)")}
            reference_projection = "COALESCE(l.heRef,'')" if "heRef" in line_columns else "''"
            projection = "COALESCE(NULLIF(b.filePath,''),'book:'||b.id)" if "filePath" in columns else "'book:'||b.id"
            for page in report["pages"]:
                for hit in page["page"]["hits"]:
                    row = db.execute("SELECT l.bookId,l.lineIndex," + projection + "," + reference_projection +
                                     " FROM line l JOIN book b ON b.id=l.bookId WHERE l.id=?",
                                     (hit["line_id"],)).fetchone()
                    if row != (hit["book_id"], hit["line_index"], hit["stable_book_key"], hit["reference"]):
                        raise AssertionError(f"native locator differs from source SQLite row {hit['line_id']}")
                    identity_checks += 1
    summary = {
        "passed": result.returncode == 0 and report.get("passed") is True and identity_checks > 100,
        "mode": mode, "runtimeExitCode": result.returncode,
        "runtimeSeconds": round(time.monotonic() - started, 3),
        "sourceSQLiteIdentitiesVerified": identity_checks,
        "sourceSQLiteReferencesVerified": identity_checks,
        "sources": {p: hashlib.sha256((ROOT / p).read_bytes()).hexdigest() for p in SOURCES},
        "nativeLibrarySHA256": hashlib.sha256(args.native_library.read_bytes()).hexdigest(),
        "paths": paths, "serviceReport": str(report_path),
        "checks": report.get("checks", {}),
    }
    (output / "summary.json").write_text(json.dumps(summary, indent=2, ensure_ascii=False) + "\n")
    print(json.dumps(summary, ensure_ascii=False))
    return 0 if summary["passed"] else 1


if __name__ == "__main__":
    sys.exit(main())
