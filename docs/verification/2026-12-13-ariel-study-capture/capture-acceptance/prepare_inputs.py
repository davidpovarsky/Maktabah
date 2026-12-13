#!/usr/bin/env python3
"""Exact source fragments for a bounded publication-lifetime component fixture.

The original iOS capture body is copied byte-for-byte after removing only its
outer platform guard for this macOS component. App/platform typecheck and actual
corpus/scene acceptance are separate, unclaimed gates.
"""
from pathlib import Path
import hashlib
import json

HERE = Path(__file__).resolve().parent
ROOT = HERE.parent
WORK = ROOT.parent
ORIGINAL = WORK / "shahar-reader-capture/original"
DEST = HERE / "original"
GENERATED = HERE / "generated"
DEST.mkdir(exist_ok=True)
GENERATED.mkdir(exist_ok=True)

def digest(raw):
    return hashlib.sha256(raw).hexdigest()

def copy_source(relative, expected):
    raw = (ORIGINAL / relative).read_bytes()
    assert digest(raw) == expected, relative
    target = DEST / Path(relative).name
    target.write_bytes(raw)
    return raw.decode()

models = copy_source("Source/LibraryBackend/LibraryBackendModels.swift", "d2e5aef2cc193706a70512b0bd5dcb046ea5b33bee62f3ff54b3e702773ee0e5")
reader = copy_source("Source/Features/Reader/ViewModel/ReaderViewModel.swift", "3827ddd2457cfbc768dedc53977f9cc58fb4f042f15138e4deac39cb8baf2e12")
adapter = copy_source("Source/LibraryBackend/MaktabahBackendAdapter.swift", "daf836211e166d1aa9584eade9a7ff60fe2ef7b3b9a75256b6acf2e9b9f22b5a")
copy_source("Source/ChavrusaText/Navigation/ReaderContentLoadCoordinator.swift", "1ce79e9b4fe86a35c1a3d786cffb4b3878097965a6c9e473287bcd3e79700108")
copy_source("Source/ChavrusaText/Navigation/ReaderInitialContentRequest.swift", "b1a8fb7778da58078bd051c0f04bc75fccacffbc0b675c8c7db6efb9ac628a1a")
units = copy_source("Source/Otzaria/Reading/OtzariaReadingUnit.swift", "74c910a3ca6592d40cc2cdb0246efec295a8369a8d0c6e44bc5dfe1d4485f07a")
paging_raw = (ORIGINAL / "Source/ChavrusaText/Navigation/ReaderBackendPagingCoordinator.swift").read_bytes()
assert hashlib.sha1(b"blob " + str(len(paging_raw)).encode() + b"\0" + paging_raw).hexdigest() == "b3e1ccb2254b3904218354b221affd207b5e5c6d"
(DEST / "ReaderBackendPagingCoordinator.swift").write_bytes(paging_raw)
paging = paging_raw.decode()
books_raw = (WORK / "avner_work/qualified_favorites_fix/acceptance/original/Source/Features/Library/Models/BooksData.swift").read_bytes()
assert digest(books_raw) == "633d14df658cf63db9f85cf672f541237247b9599d365d0a6c3efea85148b8ea"
(DEST / "BooksData.swift").write_bytes(books_raw)

def span(text, start, end):
    first = text.index(start)
    return text[first:text.index(end, first)]

def member(text, start):
    first = text.index(start)
    last = text.index("\n    }", first) + len("\n    }")
    return text[first:last]

additional_models = [
    span(models, "struct LibraryReaderDestination:", "/// A navigable unit"),
    span(models, "struct TextVersionMetadata:", "enum LibraryReaderTextMode:"),
    span(models, "enum LibraryTextDirection:", "struct LibraryRelatedSource:"),
    span(models, "struct LibraryTextSection:", "struct LibrarySearchRequest:"),
    span(units, "public enum OtzariaUnitMode:", "#if os(iOS)"),
    span(paging, "enum ReaderScrollTarget:", "enum ReaderBackendPagingCoordinator:")
]
(GENERATED / "OriginalRenderModels.swift").write_text("import Foundation\n\n" + "\n".join(additional_models))

predicate_members = "\n\n".join(member(reader, start) for start in [
    "    private func canRetainBackendContent(",
    "    private var matchingBackendBookContent:",
    "    var hasCurrentBackendContent:"
])
scaffold = (HERE / "ReaderPort.template").read_text()
assert scaffold.count("// ORIGINAL_PUBLICATION_PREDICATES") == 1
(GENERATED / "ReaderPort.swift").write_text(scaffold.replace("// ORIGINAL_PUBLICATION_PREDICATES", predicate_members))
original_prepare = member(adapter, "    static func preparedRenderModel(")
(GENERATED / "OriginalRenderPreparation.swift").write_text("import Foundation\n\n@MainActor enum OriginalRenderPreparation {\n" + original_prepare + "\n}\n")

capture = ROOT / "Source/Otzaria/Reading/OtzariaReaderStudyCapture.swift"
raw = capture.read_bytes()
assert digest(raw) == "670e481e798ec70a1973ae93e9019bfc2b26d937d0ce537050c13b0e79f649d0"
opening = b"#if os(iOS) && !MAKTABAH_EXTENSION\n"
closing = b"#endif\n"
assert raw.startswith(opening) and raw.endswith(closing)
body = raw[len(opening):-len(closing)]
(GENERATED / "OriginalCaptureBody.swift").write_bytes(body)
assert opening + body + closing == raw
manifest = {
    "reference": "ab9cd74cd4d4fc37e4333110427c751adf93c022",
    "scope": "production capture control flow; real Observation/original load coordinator/render models; explicit managed-corpus/backend/Reader-shell ports",
    "app_typecheck": "NOT_RUN", "managed_corpus": "NOT_RUN", "native": "NOT_RUN",
    "capture_sha256": digest(raw), "guard_only_extraction": True,
    "original_files": {p.name: digest(p.read_bytes()) for p in sorted(DEST.glob("*.swift"))},
    "generated_files": {p.name: digest(p.read_bytes()) for p in sorted(GENERATED.glob("*.swift"))}
}
(HERE / "SOURCE-MANIFEST.json").write_text(json.dumps(manifest, indent=2) + "\n")
print(json.dumps({"original_files": len(manifest["original_files"]), "generated_files": len(manifest["generated_files"]), "capture_sha256": digest(raw), "swift_execution": "NOT_RUN"}))
