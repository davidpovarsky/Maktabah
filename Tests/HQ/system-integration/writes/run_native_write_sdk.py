#!/usr/bin/env python3
"""Compile-only iOS SDK gate for new writes and the actual original note sheet.

Original source services, preferences and generated resources are declaration
boundaries, never executed. Full extension/provider/runtime acceptance belongs
to the integrated app target. No AppConfig replacement or editor view is used.
"""
import argparse
import hashlib
import json
from pathlib import Path
import subprocess

parser = argparse.ArgumentParser()
parser.add_argument("--app-source-root", type=Path, required=True)
parser.add_argument("--core-build", type=Path, required=True)
args = parser.parse_args()
root = Path(__file__).resolve().parents[4]
sdk = subprocess.check_output(["xcrun", "--sdk", "iphonesimulator", "--show-sdk-path"], text=True).strip()
modules = root / "ios-write-modules"
modules.mkdir(exist_ok=True)
common = ["xcrun", "swiftc", "-swift-version", "6", "-parse-as-library", "-application-extension",
          "-sdk", sdk, "-target", "arm64-apple-ios27.0-simulator",
          "-module-cache-path", str(root / "ios-cache")]
core = list((root / "Source/Otzaria/Actions/Sources/OtzariaActionCore").rglob("*.swift"))
core.append(next(args.core_build.rglob("resource_bundle_accessor.swift")))
subprocess.run([*common, "-emit-module", "-module-name", "OtzariaActionCore", "-emit-module-path",
                str(modules / "OtzariaActionCore.swiftmodule"), *map(str, core)], check=True, timeout=60)
background = list((args.app_source_root / "Source/ChavrusaText/SystemIntegration/Background/Core").glob("*.swift"))
subprocess.run([*common, "-I", str(modules), "-emit-module", "-module-name", "MaktabahBackgroundCore",
                "-emit-module-path", str(modules / "MaktabahBackgroundCore.swiftmodule"),
                *map(str, background)], check=True, timeout=60)
own = [
    "Source/Core/Database/SQLiteDatabase.swift", "Source/Core/CloudKit/SyncPendingStore.swift",
    "Source/LibraryBackend/LibraryBackendModels.swift", "Source/LibraryBackend/LegacyIdentityRegistry.swift",
    "Source/LibraryBackend/LibraryPresentationPolicy+Display.swift",
    "Source/LibraryBackend/QualifiedLocatorStore.swift", "Source/Features/Annotations/Models/Annotation.swift",
    "Source/Features/Annotations/Models/AnnotationValueModels.swift",
    "Source/Features/Annotations/Database/AnnotationRepository.swift",
    "Source/Features/Reader/iOS/iOSAnnotationEditorSheet.swift",
    "Source/ChavrusaText/Annotations/AnnotationCloudImportIdentity.swift",
    "Source/ChavrusaText/Annotations/Exchange/TorahAnnotationEnvelope.swift",
    "Source/ChavrusaText/Annotations/Exchange/AnnotationExchangeLedger.swift",
    "Source/ChavrusaText/Annotations/Exchange/AnnotationExchangeIdentity.swift",
    "Source/ChavrusaText/Annotations/LocalEditor/AnnotationLocalEditorModels.swift",
    "Source/ChavrusaText/Annotations/LocalEditor/AnnotationLocalEditorStoragePolicy.swift",
    "Source/ChavrusaText/Annotations/LocalEditor/AnnotationOriginalTagBodyProjection.swift",
    "Source/Extensions/Array+Chunked.swift",
    "Source/ChavrusaText/SystemIntegration/Spotlight/SpotlightLibraryIdentity.swift",
    "Source/ChavrusaText/SystemIntegration/Spotlight/SpotlightCatalogProjection.swift",
    "Source/ChavrusaText/SystemIntegration/Spotlight/SpotlightProjectionStore.swift",
    "Source/ChavrusaText/SystemIntegration/Spotlight/SpotlightCatalogIndexer.swift",
    "Source/ChavrusaText/SystemIntegration/Spotlight/CoreSpotlightLibrarySink.swift",
    "Tests/HQ/system-integration/writes/StorageBoundary.swift",
    "Tests/HQ/system-integration/writes/NativeWriteSDKBoundary.swift",
]
sources = [root / path for path in own]
sources += [path for path in (root / "Source/ChavrusaText/SystemIntegration/Writes").rglob("*.swift")
            if path.name not in {"MaktabahUserDataBootstrap.swift", "MaktabahSharedUserDataObserver.swift"}]
original = [
    "Source/Otzaria/Actions/Integration/ActionAppIdentityBridge.swift",
    "Source/LibraryBackend/StudyLayout/Actions/LibraryStudyTextContext.swift",
    "Source/ChavrusaText/SystemIntegration/Background/Intents/MaktabahBackgroundEntities.swift",
    "Source/Extensions/PlatformColor+Hex.swift", "Source/Core/TextProcessing/StringExt.swift",
    "Source/UI/iOS/Theme/ThemeComponents.swift", "Source/UI/iOS/MaktabahAppTheme.swift",
]
sources += [args.app_source_root / path for path in original]
hashes = {str(path): hashlib.sha256(path.read_bytes()).hexdigest() for path in [*core, *background, *sources]}
subprocess.run([*common, "-typecheck", "-D", "MAKTABAH_EXTENSION", "-D", "DEBUG", "-I", str(modules),
                *map(str, sources)], check=True, timeout=60)
assert all(hashlib.sha256(Path(path).read_bytes()).hexdigest() == value for path, value in hashes.items())
print(json.dumps({"status": "PASS_COMPILE_ONLY", "sdk": sdk, "files": len(sources),
                  "source_sha256": hashes, "limits": "No hosted UI/provider/resource/extension acceptance"}, indent=2))
