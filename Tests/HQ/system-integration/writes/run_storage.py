#!/usr/bin/env python3
"""Run real original SQLite/identity/favorites storage acceptance on the Mac."""
import json
from pathlib import Path
import platform
import subprocess
import tempfile

if platform.system() != "Darwin":
    raise SystemExit("Run on the authorized Mac with the real Foundation/SQLite3 SDK.")
root = Path(__file__).resolve().parents[4]
module = root / "Source/ChavrusaText/SystemIntegration/Writes/Storage"
sources = [root / "Source/Core/Database/SQLiteDatabase.swift",
           root / "Source/LibraryBackend/LibraryBackendModels.swift",
           root / "Source/LibraryBackend/LegacyIdentityRegistry.swift",
           root / "Source/LibraryBackend/QualifiedLocatorStore.swift",
           *[module / name for name in ("MaktabahUserDataFileLease.swift", "MaktabahUserDataStorage.swift",
                                       "LegacyIdentitySharedDatabase.swift")],
           Path(__file__).with_name("StorageBoundary.swift"),
           Path(__file__).with_name("UserDataStorageAcceptance.swift")]
with tempfile.TemporaryDirectory(prefix="maktabah-user-data-tests-") as temporary:
    executable = Path(temporary) / "user-data-tests"
    subprocess.run(["xcrun", "swiftc", "-swift-version", "6", "-parse-as-library", "-target", "arm64-apple-macos15.0",
                    *map(str, sources), "-o", str(executable)], check=True, cwd=root, timeout=60)
    subprocess.run([str(executable)], check=True, cwd=root, timeout=60)
