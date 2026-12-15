#!/usr/bin/env python3
"""Compile actual Foundation preference/session sources, without Apple UI stubs."""
import argparse
import hashlib
import json
import pathlib
import subprocess
import tempfile

parser = argparse.ArgumentParser()
parser.add_argument("--swiftc", default="swiftc")
args = parser.parse_args()
root = pathlib.Path(__file__).resolve().parents[3]
models = root / "Source/LibraryBackend/LibraryBackendModels.swift"
original = models.read_text(encoding="utf-8")
# These are the actual unmodified BackendID/TextPosition/TextLocator declarations.
# Later declarations pull in app-specific version and rendering dependencies that
# this Foundation-only persistence check does not exercise.
identity = original[: original.index("/// A canonical reader destination:")]
# Compile the real persisted DTOs required by current tab sessions. Exclude
# only the anchor's crypto helpers on hosts without Apple's CryptoKit.
def declaration(source, name):
    start = source.index("struct " + name + ":")
    return source[start:source.index("\n}", start) + 2] + "\n"


protocols = (models.parent / "LibraryBackendProtocols.swift").read_text(encoding="utf-8")
anchors = (root / "Source/Otzaria/Reading/OtzariaReaderSourceAnchor.swift").read_text(encoding="utf-8")
identity += declaration(original, "ReaderTOCStructureSelection")
identity += declaration(protocols, "LibraryTextVersionSelection")
anchor = declaration(anchors, "OtzariaReaderSourceAnchor")
identity += "#if canImport(CryptoKit)\nimport CryptoKit\n" + anchor + "#else\n"
identity += anchor[:anchor.index("    static func fingerprint(")] + "}\n#endif\n"
sources = [
    root / "Source/LibraryBackend/StudyLayout/LibraryStudyLayoutPreferences.swift",
    root / "Source/ChavrusaText/Navigation/BackendSessionIntegrityRepair.swift",
    root / "Source/ChavrusaText/StudyWorkspace/StudyWorkspaceModels.swift",
    root / "Tests/HQ/study-layout/StudyLayoutPreferencesChecks.swift",
]
with tempfile.TemporaryDirectory(prefix="study-layout-preferences-") as directory:
    folder = pathlib.Path(directory)
    identity_path = folder / "CanonicalIdentity.swift"
    identity_path.write_text(identity, encoding="utf-8")
    executable = folder / "checks.exe"
    command = [args.swiftc, "-parse-as-library", str(identity_path), *map(str, sources), "-o", str(executable)]
    subprocess.run(command, check=True)
    subprocess.run([str(executable)], check=True)
    print(json.dumps({
        "identity_sha256": hashlib.sha256(identity.encode()).hexdigest(),
        "sources": {str(path.relative_to(root)): hashlib.sha256(path.read_bytes()).hexdigest() for path in sources},
    }, sort_keys=True))
