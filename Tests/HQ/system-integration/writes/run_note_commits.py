#!/usr/bin/env python3
"""Compile the actual original SQLite/repository/identity owners and run commits.

Requires the authorized Mac and an already built exact ActionCore package.
The build is provided explicitly to reuse its evidence and avoid duplicate jobs.
"""
import argparse
from pathlib import Path
import platform
import subprocess
import tempfile

parser = argparse.ArgumentParser()
parser.add_argument("--core-build", type=Path, required=True)
args = parser.parse_args()
if platform.system() != "Darwin":
    raise SystemExit("Run on the authorized Mac with its installed Foundation/SQLite3 SDK.")
root = Path(__file__).resolve().parents[4]
module = next(path for path in args.core_build.rglob("OtzariaActionCore.swiftmodule")
              if "Products" in path.parts or path.parent.name == "Modules")
objects = list(args.core_build.glob("**/OtzariaActionCore-t.build/Objects-normal/*/*.o"))
if not objects:
    objects = list(args.core_build.glob("**/debug/OtzariaActionCore.build/*.o"))
if not objects:
    raise SystemExit("Missing original ActionCore object files; do not substitute its contracts.")
paths = [
    "Source/Core/Database/SQLiteDatabase.swift",
    "Source/ChavrusaText/SharedOriginal/Collections/Array+Chunked.swift",
    "Source/Core/CloudKit/SyncPendingStore.swift",
    "Source/LibraryBackend/LibraryBackendModels.swift",
    "Source/LibraryBackend/LegacyIdentityRegistry.swift",
    "Source/LibraryBackend/QualifiedLocatorStore.swift",
    "Source/Features/Annotations/Models/Annotation.swift",
    "Source/ChavrusaText/NotesSync/AnnotationSyncQueue.swift",
    "Source/Features/Annotations/Database/AnnotationRepository.swift",
    "Source/ChavrusaText/Annotations/AnnotationCloudImportIdentity.swift",
    "Source/ChavrusaText/Annotations/Exchange/TorahAnnotationEnvelope.swift",
    "Source/ChavrusaText/Annotations/Exchange/AnnotationExchangeLedger.swift",
    "Source/ChavrusaText/Annotations/Exchange/AnnotationExchangeIdentity.swift",
    "Source/ChavrusaText/Annotations/LocalEditor/AnnotationLocalEditorModels.swift",
    "Source/ChavrusaText/Annotations/LocalEditor/AnnotationLocalEditorStoragePolicy.swift",
    "Source/ChavrusaText/Annotations/LocalEditor/AnnotationOriginalTagBodyProjection.swift",
    *["Source/ChavrusaText/SystemIntegration/Writes/Storage/" + name for name in (
        "MaayanotUserDataFileLease.swift", "MaayanotUserDataStorage.swift",
        "LegacyIdentitySharedDatabase.swift")],
    "Source/ChavrusaText/SystemIntegration/Writes/Integration/MaayanotUserDataWriteError.swift",
    "Source/ChavrusaText/SystemIntegration/Writes/Integration/MaayanotOriginalNoteCommit.swift",
    "Tests/HQ/system-integration/writes/StorageBoundary.swift",
    "Tests/HQ/system-integration/writes/NativeNoteCommitBoundary.swift",
    "Tests/HQ/system-integration/writes/NativeNoteCommitAcceptance.swift",
]
with tempfile.TemporaryDirectory(prefix="maktabah-note-commit-tests-") as temporary:
    executable = Path(temporary) / "note-commit-tests"
    subprocess.run(["xcrun", "swiftc", "-swift-version", "6", "-parse-as-library",
                    "-D", "MAKTABAH_EXTENSION",
                    "-target", "arm64-apple-macos15.0", "-I", str(module.parent),
                    *[str(root / path) for path in paths], *map(str, objects),
                    "-o", str(executable)], check=True, cwd=root, timeout=60)
    subprocess.run([str(executable)], check=True, cwd=root, timeout=60)
