#!/usr/bin/env python3
"""Derive one real Otzaria passage oracle for the existing native UI workflow.

Uses the original admitted full-v40 file identity and original zstd decoder.
Builds only a small Foundation oracle from unchanged original Swift sources.
Does not build/install/launch the app, write its data, or report runtime PASS.
"""
import argparse
import hashlib
import json
from pathlib import Path
import runpy
import sqlite3
import subprocess
import uuid
from urllib.parse import urlsplit


def require(condition, message):
    if not condition:
        raise RuntimeError(message)


def sha(data):
    return hashlib.sha256(data).hexdigest()


def run(arguments, **kwargs):
    try:
        return subprocess.run(arguments, check=True, capture_output=True, **kwargs)
    except subprocess.CalledProcessError as error:
        diagnostic = error.stderr
        if isinstance(diagnostic, bytes):
            diagnostic = diagnostic.decode(errors="replace")
        raise RuntimeError(f"Original-source preparation command failed: {diagnostic[-8000:]}") from error


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--repo", type=Path, required=True)
    parser.add_argument("--source-revision", required=True)
    parser.add_argument("--database", type=Path, required=True)
    parser.add_argument("--database-identity", type=Path, required=True)
    parser.add_argument("--installation-report", type=Path, required=True)
    parser.add_argument("--simulator", required=True)
    parser.add_argument("--shared-user-data-root", type=Path, required=True)
    parser.add_argument("--host-receipt", type=Path, required=True)
    parser.add_argument("--original-owner-input", type=Path, required=True,
                        help="Genuine original hosted exporter receipt; supplies canonical book identity")
    parser.add_argument("--book-id", type=int, required=True)
    parser.add_argument("--line-index", type=int, required=True)
    parser.add_argument("--search-query", required=True)
    parser.add_argument("--selection-x", type=float)
    parser.add_argument("--selection-y", type=float)
    parser.add_argument("--spotlight-oracle", type=Path)
    parser.add_argument("--language-contract", type=Path, required=True,
                        help="Actual compiled Hebrew catalog/owned-simulator receipt from run_phase.py")
    parser.add_argument("--phase", choices=["R2", "R3", "R4", "R5"], required=True)
    parser.add_argument("--output-directory", type=Path, required=True)
    args = parser.parse_args()
    repo = args.repo.resolve(strict=True)
    output = args.output_directory.resolve()
    require(not output.exists(), "Use a new owned output directory; preserve prior evidence.")
    require(run(["git", "-C", str(repo), "rev-parse", "HEAD"], text=True).stdout.strip()
            == args.source_revision, "Runtime input must bind the actual frozen source revision.")
    require(len(args.source_revision) == 40, "Use a full exact source commit.")
    uuid.UUID(args.simulator)
    require(args.book_id > 0 and args.line_index > 0, "Select an actual bounded original passage.")
    require(0 < len(args.search_query) <= 512, "Supply a bounded original-source search phrase.")
    owner_bytes = args.original_owner_input.read_bytes()
    owner = json.loads(owner_bytes)
    require(owner.get("status") == "ORIGINAL_OWNER_INPUT_EXPORTED"
            and owner.get("sourceRevision") == args.source_revision
            and owner.get("backend") == "otzaria" and owner.get("profile") == "production",
            "Require the genuine original owner export for this source and backend.")
    owner_source = owner["source"]
    require(owner_source.get("bookID") == args.book_id and owner_source.get("lineIndex") == args.line_index
            and owner_source.get("workKey") and owner_source.get("locator")
            and owner_source.get("searchQuery") == args.search_query,
            "The original owner must identify this exact actual book, line and real search phrase.")
    root = args.shared_user_data_root.resolve(strict=True)
    require(f"/CoreSimulator/Devices/{args.simulator}/data/" in str(root)
            and str(root).endswith("/SystemUserData/v1"), "Require the exact owned simulator user-data owner.")
    host = json.loads(args.host_receipt.read_bytes())
    require(host["version"] == 1 and urlsplit(host["hostURL"]).hostname == "127.0.0.1",
            "Use the actual loopback foreign-host receipt.")
    language = json.loads(args.language_contract.read_bytes())
    require(language.get("identifier") == host.get("language") == "he" and language.get("locale") == "he_IL"
            and language.get("direction") == "rightToLeft", "Require the actual Hebrew language contract.")
    for compiled in language["compiledCatalogs"]:
        require(sha(Path(compiled["path"]).read_bytes()) == compiled["sha256"], "Compiled Hebrew resource changed.")

    original_oracle = repo / "Scripts/CI/prepare-production-inspector-oracle.py"
    original = runpy.run_path(str(original_oracle))
    database = args.database.resolve(strict=True)
    identity_bytes = args.database_identity.read_bytes()
    identity = json.loads(identity_bytes)
    before = original["stat"](database)
    require(identity["status"] == "EXACT_V40_READ_ONLY_HASH_ADMITTED"
            and identity["database_sha256"] == original["V40_SHA"]
            and identity["database_path"] == str(database)
            and identity["stat_after"] == before,
            "Reuse a matching retained original whole-file hash admission; never infer it from a filename.")
    install_bytes = args.installation_report.read_bytes()
    install = json.loads(install_bytes)
    require(install.get("passed") is True and install.get("profileID") == "production"
            and install.get("shaMatched") is True and install.get("bookCount", 0) >= 7000,
            "Require the actual original native production installer report.")
    require(Path(install["finalPath"]).resolve(strict=True) == database,
            "Bind the oracle to the installed database itself, not a different cached corpus.")
    require(f"/CoreSimulator/Devices/{args.simulator}/data/" in str(database),
            "The native installation must belong to this exact simulator.")

    connection = sqlite3.connect(database.as_uri() + "?mode=ro&immutable=1", uri=True)
    connection.execute("PRAGMA query_only=ON")
    try:
        books = connection.execute("SELECT title FROM book WHERE id=?", (args.book_id,)).fetchall()
        require(len(books) == 1 and books[0][0], "Require one real original book identity.")
        rows = connection.execute("""
            SELECT l.id,l.heRef,c.content FROM line l JOIN line_content c ON c.id=l.id
            WHERE l.bookId=? AND l.lineIndex=?
            """, (args.book_id, args.line_index)).fetchall()
        require(len(rows) == 1, "Require one exact original source line.")
        raw = original["Decoder"](connection).decode(rows[0][2])
    finally:
        connection.close()
    require(original["stat"](database) == before, "Original corpus changed during bounded read-only query.")

    source_paths = [
        "Source/LibraryBackend/LibraryBackendModels.swift",
        "Source/LibraryBackend/StudyLayout/Actions/LibraryStudyTextContext.swift",
        "Source/Otzaria/Core/String+OtzariaText.swift",
        "Tests/HQ/system-integration/runtime/RuntimeSourceOracle.swift",
        "Scripts/CI/prepare-production-inspector-oracle.py",
    ]
    sources = {}
    for relative in source_paths:
        path = repo / relative
        expected = run(["git", "-C", str(repo), "rev-parse", f"{args.source_revision}:{relative}"], text=True).stdout.strip()
        actual = run(["git", "-C", str(repo), "hash-object", "--", relative], text=True).stdout.strip()
        require(actual == expected, f"Uncommitted original/helper source: {relative}")
        sources[relative] = dict(git_blob=actual, sha256=sha(path.read_bytes()))
    output.mkdir(parents=True)
    executable = output / "RuntimeSourceOracle"
    command = ["xcrun", "swiftc", "-swift-version", "6", "-parse-as-library", "-o", str(executable)]
    command += [str(repo / path) for path in source_paths[:4]]
    run(command)
    converted = json.loads(run([str(executable)], input=json.dumps(dict(
        backend="otzaria", rawSource=raw, translation=None, mode="source"), ensure_ascii=False).encode()).stdout)
    # The original catalog normally uses its stable file path. Numeric book:<id>
    # is only an accepted alias, so a SQL id must never manufacture a work key.
    for key, value in converted.items():
        if key == "rawSourceSHA256":
            continue  # The original provider already applied otsariaPlainText.
        require(owner_source.get(key) == value, "Independent SQL/original-owner text mismatch: " + key)
    source = dict(owner_source)
    require((args.selection_x is None) == (args.selection_y is None), "Provide both observed selection coordinates.")
    if args.selection_x is not None:
        require(0 <= args.selection_x <= 1 and 0 <= args.selection_y <= 1, "Use normalized real UI coordinates.")
        source["selectionPoint"] = dict(x=args.selection_x, y=args.selection_y)
    spotlight = json.loads(args.spotlight_oracle.read_bytes()) if args.spotlight_oracle else None
    provenance = dict(version=1, scope="Independent original SQLite/source oracle; no native UI result",
        sourceRevision=args.source_revision, simulatorUDID=args.simulator, originalSources=sources,
        nativeInstallation=dict(path=str(args.installation_report.resolve()), sha256=sha(install_bytes)),
        databaseIdentity=dict(path=str(args.database_identity.resolve()), sha256=sha(identity_bytes)),
        originalOwner=dict(path=str(args.original_owner_input.resolve()), sha256=sha(owner_bytes)),
        databaseSHA256=identity["database_sha256"], databaseStat=before,
        exactSQL=dict(bookID=args.book_id, lineIndex=args.line_index, lineRowID=rows[0][0]),
        rawSourceSHA256=sha(raw.encode()), oracleExecutableSHA256=sha(executable.read_bytes()),
        xcode=run(["xcodebuild", "-version"], text=True).stdout.strip())
    if args.spotlight_oracle:
        provenance["spotlightOracle"] = dict(path=str(args.spotlight_oracle.resolve()),
                                             sha256=sha(args.spotlight_oracle.read_bytes()))
    provenance_path = output / "provenance.json"
    provenance_path.write_text(json.dumps(provenance, ensure_ascii=False, indent=2) + "\n")
    value = dict(version=2, phase=args.phase, language=language,
        sourceRevision=args.source_revision, simulatorUDID=args.simulator,
        hostURL=host["hostURL"], sharedUserDataRoot=str(root), source=source, spotlight=spotlight,
        installationReport=dict(path=str(args.installation_report.resolve()), sha256=sha(install_bytes)),
        provenance=dict(path=str(provenance_path), sha256=sha(provenance_path.read_bytes())))
    destination = output / "runtime-input.json"
    destination.write_text(json.dumps(value, ensure_ascii=False, indent=2) + "\n")
    print(json.dumps(dict(status="PREPARED_ORIGINAL_SOURCE_INPUT_ONLY", path=str(destination),
                          sha256=sha(destination.read_bytes()), locator=source["locator"])))


if __name__ == "__main__":
    main()
