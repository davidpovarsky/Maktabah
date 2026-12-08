#!/usr/bin/env python3
"""Original reader citation formatting against the real four-language catalog.

Seventeen complete original Swift files are compiled, including the complete
Reader+Citation extension, BookTOCViewModel, its models, the display policy and
the original identity/SQLite implementation. The original removingHarakat
member is the only partial utility input. The reader receiver exposes only
the five stored properties used by the complete extension. Unused provider,
book-loader and decompression ports fail shut. No database is activated.

Registry.shared receives an exactly reversible fresh UserDefaults suite
substitution plus an observational drain appendix. Each language has its own
process and disposable suite. The complete unchanged xcstrings catalog is
compiled with xcstringstool into a real Bundle.main. AppleLanguages and
AppleLocale are volatile process arguments, never persisted preferences.

All 64 controls have independent exact labels/digits and preserve the original
TOC ancestry, punctuation, sentinel and text-trimming semantics. No mounted
UI, clipboard, share sheet, App lifecycle, provider or old native suite runs.
"""
from __future__ import annotations

import argparse
import hashlib
import json
import os
from pathlib import Path
import platform
import plistlib
import subprocess
import time
import uuid

SOURCE_PATHS = [
    "Source/Features/Reader/ViewModel/BookTOCViewModel.swift",
    "Source/Features/Reader/Models/TOCNode.swift",
    "Source/Features/Reader/Models/TOC.swift",
    "Source/LibraryBackend/LibraryBackendModels.swift",
    "Source/LibraryBackend/LegacyIdentityRegistry.swift",
    "Source/Sefaria/Domain/SefariaModels.swift",
    "Source/ChavrusaText/Navigation/TOCReadingLocationTracker.swift",
    "Source/Features/Library/Models/BooksData.swift",
    "Source/Core/TextProcessing/StringInterner.swift",
    "Source/Core/TextProcessing/String+Arabic.swift",
    "Source/ChavrusaText/SharedOriginal/TextProcessing/String+ArabicDigits.swift",
    "Source/Core/TextProcessing/String+TextCleaning.swift",
    "Source/Core/Configuration/AppLogger.swift",
    "Source/ChavrusaText/SystemIntegration/Writes/Storage/LegacyIdentitySharedDatabase.swift",
    "Source/Core/Database/SQLiteDatabase.swift",
    "Source/ChavrusaText/SystemIntegration/Writes/Storage/MaktabahUserDataFileLease.swift",
    "Source/Features/Reader/ViewModel/Extensions/Reader+Citation.swift",
    "Source/LibraryBackend/LibraryPresentationPolicy+Display.swift",
]
REFERENCE_PATHS = [
    "Source/UI/iOS/Wrappers/iOSIbarotTextView.swift",
    "Source/Features/Reader/macOS/IbarotTextVC.swift",
    "Source/Features/Reader/iOS/Toolbar/iOSReaderNavigationPopoverView.swift",
]
CATALOG_PATH = "Source/Localizable.xcstrings"
LANGUAGES = [("en", "en_US"), ("he", "he_IL"), ("ar", "ar_IL"), ("id", "id_ID")]
CASE_NAMES = [
    "bundle preferred language", "actual locale and independent decimal witness",
    "existing Page resource", "existing Part resource", "page and part",
    "page only", "part only", "both nil", "minus-one part sentinel",
    "zero page and part", "book and page composition", "citation with original TOC path",
    "trimmed copy reference", "trimmed share reference", "blank-only copy", "blank-only share",
]


def digest(data: bytes) -> str:
    return hashlib.sha256(data).hexdigest()


def member(source: str, signature: str) -> str:
    assert source.count(signature) == 1, signature
    start = source.index(signature)
    opening = source.index("{", start)
    depth = 0
    for index in range(opening, len(source)):
        if source[index] == "{":
            depth += 1
        elif source[index] == "}":
            depth -= 1
            if depth == 0:
                return source[start:index + 1]
    raise AssertionError("Unclosed original member: " + signature)


BOUNDARIES = r'''
import Foundation

// Stored-property receiver only. Every citation implementation and the TOC
// model it calls are the complete original files, not copied test methods.
@MainActor final class ReaderViewModel {
    var currentBook: BooksData?
    var currentPage: Int?
    var currentPart: Int?
    var currentContentId: Int = 100
    let tocViewModel = BookTOCViewModel(connFactory: {
        fatalError("Unqualified original book connection was requested")
    })
}

// The full TOC and SQLite files refer to these unrelated endpoints. No control
// loads a book, calls transport, or decompresses data. Every operation fails.
struct BookConnection: Sendable {}
actor TOCLoaderRefCount {
    init(connFactory: @escaping @Sendable () -> BookConnection) {}
    func acquire(book: BooksData) -> Task<[TOCNode], Error> {
        fatalError("Unqualified original book loading was called")
    }
    func release(bookId: Int) { fatalError("Unqualified loader release was called") }
}
@MainActor final class BackendCoordinator {
    static let shared = BackendCoordinator()
    func navigationStructures(for work: LibraryWork) async throws -> [LibraryNavigationStructure] {
        fatalError("Unqualified backend transport was called")
    }
    func tableOfContents(for work: LibraryWork) async throws -> [LibraryTOCNode] {
        fatalError("Unqualified backend transport was called")
    }
}
enum ZstdDecompressor {
    static func decompressData(from value: UnsafeRawBufferPointer?) -> String {
        fatalError("Unqualified compressed-column decompression was called")
    }
}
'''

REGISTRY_INSPECTION = r'''
// Test-only observation behind all previously scheduled original queue work.
// This does not cancel, flush, replace, or implement registry persistence.
struct RegistryFixtureState: Codable {
    let scheduled: Bool
    let mutation: UInt64
    let persisted: UInt64
    let sharedStorageActive: Bool
    var isQuiescent: Bool { !scheduled && mutation == persisted }
}
extension LegacyIdentityRegistry {
    func fixtureDrainAndObservePersistence() -> RegistryFixtureState {
        let gate = DispatchSemaphore(value: 0)
        persistenceQueue.asyncAfter(deadline: .now() + persistenceDelay) { gate.signal() }
        gate.wait()
        persistenceQueue.sync {}
        return lock.synchronized {
            RegistryFixtureState(scheduled: persistenceScheduled,
                mutation: mutationGeneration, persisted: persistedGeneration,
                sharedStorageActive: sharedDatabase != nil)
        }
    }
}
'''

DRIVER = r'''
import Foundation

@main @MainActor struct ReaderCitationLocalizationControls {
    struct Check: Codable {
        let group: String
        let name: String
        let passed: Bool
        let actual: String
        let expected: String
    }
    struct Evidence: Codable {
        let checks: [Check]
        let setupErrors: [String]
        let language: String
        let requestedLocale: String
        let actualLocale: String
        let preferredLanguages: [String]
        let bundlePath: String
        let expectedLabels: [String: String]
        let independentDecimalWitness: [String: String]
        let registryBeforeCleanup: RegistryFixtureState
        let registryAfterCleanup: RegistryFixtureState
        let suiteKeysBeforeCleanup: [String]
        let suiteKeysAfterCleanup: [String]
        let originalTOCPath: [String]
        let qualification: String
    }
    static func main() throws {
        let env = ProcessInfo.processInfo.environment
        guard let language = env["OTZ_CITATION_LANGUAGE"],
              let region = env["OTZ_CITATION_REGION"],
              let suite = env["OTZ_CITATION_SUITE"],
              suite.hasPrefix("org.otzaria.component.citation."),
              let output = env["OTZ_CITATION_OUTPUT"],
              let defaults = UserDefaults(suiteName: suite) else { exit(2) }
        let labels: [String: (String, String)] = [
            "en": ("Page", "Part"), "he": ("עמוד", "חלק"),
            "ar": ("الصفحة", "الجزء"), "id": ("Halaman", "Juz"),
        ]
        guard let (pageLabel, partLabel) = labels[language] else { exit(2) }
        let digits = language == "ar" ? ["123": "١٢٣", "7": "٧", "0": "٠"] :
            ["123": "123", "7": "7", "0": "0"]
        var checks: [Check] = []
        var setupErrors: [String] = []
        func check(_ name: String, _ actual: String, _ expected: String) {
            checks.append(Check(group: language, name: name,
                passed: actual.utf8.elementsEqual(expected.utf8), actual: actual, expected: expected))
        }
        if !(defaults.persistentDomain(forName: suite) ?? [:]).isEmpty {
            throw NSError(domain: "CitationFixture", code: 1,
                userInfo: [NSLocalizedDescriptionKey: "Disposable suite was not empty"])
        }
        let formatter = NumberFormatter()
        formatter.locale = Locale.current
        formatter.numberStyle = .decimal
        formatter.usesGroupingSeparator = false
        var witnessedDigits: [String: String] = [:]
        for value in [123, 7, 0] {
            witnessedDigits[String(value)] = formatter.string(from: NSNumber(value: value)) ?? "<nil>"
        }
        check("bundle preferred language", Bundle.main.preferredLocalizations.joined(separator: ","), language)
        check("actual locale and independent decimal witness",
            "\(Locale.current.identifier)|\(witnessedDigits["123"]!)|\(witnessedDigits["7"]!)|\(witnessedDigits["0"]!)",
            "\(region)|\(digits["123"]!)|\(digits["7"]!)|\(digits["0"]!)")
        check("existing Page resource", String(localized: "Page"), pageLabel)
        check("existing Part resource", String(localized: "Part"), partLabel)

        let reader = ReaderViewModel()
        let root = TOCNode(backendTitle: "שער א", level: 0, sub: 1, id: 1)
        let child = TOCNode(backendTitle: "פרק א", level: 1, sub: 0, id: 100, parentId: 1)
        root.children = [child]
        reader.tocViewModel.setTOCData(nodes: [root])
        let actualPath = reader.tocViewModel.deepestPath(forContentId: 100)?.map(\.bab) ?? []
        if actualPath != ["שער א", "פרק א"] { setupErrors.append("Original TOC fixture did not resolve the expected ancestry") }
        reader.currentBook = BooksData(id: 45, book: "ספר לדוגמה", archive: 0, muallif: 0)
        func pageInfo(_ page: Int?, _ part: Int?) -> String {
            reader.currentPage = page
            reader.currentPart = part
            return reader.getCopyPageInfo()
        }
        let page = pageLabel + " " + digits["123"]!
        let part = partLabel + " " + digits["7"]!
        let both = page + " - " + part
        check("page and part", pageInfo(123, 7), both)
        check("page only", pageInfo(123, nil), page)
        check("part only", pageInfo(nil, 7), part)
        check("both nil", pageInfo(nil, nil), "")
        check("minus-one part sentinel", pageInfo(123, -1), page)
        check("zero page and part", pageInfo(0, 0), pageLabel + " " + digits["0"]! + " - " + partLabel + " " + digits["0"]!)
        reader.currentPage = 123
        reader.currentPart = 7
        check("book and page composition", reader.getCopyBookAndPage(), "ספר לדוגמה - " + both)
        let expectedCitation = "— ספר לדוגמה (" + both + ") ، שער א -- פרק א"
        check("citation with original TOC path", reader.getCopyCitation(), expectedCitation)
        check("trimmed copy reference", reader.getCopyReference(for: " \nפסוק לדוגמה\t "), "פסוק לדוגמה\n\n" + expectedCitation)
        check("trimmed share reference", reader.getShareReference(for: " \nפסוק לדוגמה\t "), "פסוק לדוגמה\n\n" + expectedCitation)
        check("blank-only copy", reader.getCopyReference(for: " \n\t "), "")
        check("blank-only share", reader.getShareReference(for: " \n\t "), "")

        let before = LegacyIdentityRegistry.shared.fixtureDrainAndObservePersistence()
        let beforeKeys = (defaults.persistentDomain(forName: suite) ?? [:]).keys.sorted()
        if !before.isQuiescent || before.mutation != 0 || before.persisted != 0 || before.sharedStorageActive || !beforeKeys.isEmpty {
            setupErrors.append("Citation fixture unexpectedly mutated identity state or activated storage")
        }
        defaults.removePersistentDomain(forName: suite)
        let after = LegacyIdentityRegistry.shared.fixtureDrainAndObservePersistence()
        let afterKeys = (defaults.persistentDomain(forName: suite) ?? [:]).keys.sorted()
        if !after.isQuiescent || after.mutation != 0 || after.persisted != 0 || after.sharedStorageActive || !afterKeys.isEmpty {
            setupErrors.append("Disposable registry suite was not quiescent and empty after cleanup")
        }
        let evidence = Evidence(checks: checks, setupErrors: setupErrors, language: language,
            requestedLocale: region, actualLocale: Locale.current.identifier,
            preferredLanguages: Bundle.main.preferredLocalizations, bundlePath: Bundle.main.bundlePath,
            expectedLabels: ["Page": pageLabel, "Part": partLabel], independentDecimalWitness: witnessedDigits,
            registryBeforeCleanup: before, registryAfterCleanup: after,
            suiteKeysBeforeCleanup: beforeKeys, suiteKeysAfterCleanup: afterKeys,
            originalTOCPath: actualPath,
            qualification: "Complete original citation/TOC/policy and real catalog. Explicit stored-property receiver and unused fail-fast ports; isolated registry only. No mounted UI, pasteboard, App or database execution.")
        let encoder = JSONEncoder(); encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        try encoder.encode(evidence).write(to: URL(fileURLWithPath: output))
        let failed = checks.filter { !$0.passed }
        print("\(checks.count - failed.count) PASS / \(failed.count) FAIL; \(setupErrors.count) setup errors")
        for item in failed { print("FAIL \(item.group): \(item.name): \(item.actual.debugDescription) != \(item.expected.debugDescription)") }
        for error in setupErrors { print("SETUP \(error)") }
        exit(checks.count == 16 && failed.isEmpty && setupErrors.isEmpty ? 0 : 1)
    }
}
'''


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--repo", type=Path, required=True)
    parser.add_argument("--out", type=Path, required=True)
    parser.add_argument("--swiftc", default="/Applications/Xcode.app/Contents/Developer/Toolchains/XcodeDefault.xctoolchain/usr/bin/swiftc")
    args = parser.parse_args()
    if platform.system() != "Darwin":
        parser.error("This proof requires actual Apple Foundation and xcstringstool")
    repo, out = args.repo.resolve(), args.out.resolve()
    out.mkdir(parents=True, exist_ok=False)
    generated = out / "generated"
    generated.mkdir()
    sources = {p: (repo / p).read_bytes() for p in SOURCE_PATHS}
    references = {p: (repo / p).read_bytes() for p in REFERENCE_PATHS}
    catalog = (repo / CATALOG_PATH).read_bytes()
    all_inputs = {**sources, **references, CATALOG_PATH: catalog}
    for path, raw in all_inputs.items():
        target = out / "inputs" / path
        target.parent.mkdir(parents=True, exist_ok=True)
        target.write_bytes(raw)
    before = "static let shared = LegacyIdentityRegistry()"
    after = 'static let shared = LegacyIdentityRegistry(defaults: UserDefaults(suiteName: ProcessInfo.processInfo.environment["OTZ_CITATION_SUITE"]!)!)'
    compiled, compiled_hashes, scopes = [], {}, {}
    for index, (path, raw) in enumerate(sources.items()):
        source = raw.decode()
        scopes[path] = "complete original source"
        if path.endswith("/LegacyIdentityRegistry.swift"):
            assert source.count(before) == 1
            source = source.replace(before, after) + REGISTRY_INSPECTION
            assert source.removesuffix(REGISTRY_INSPECTION).replace(after, before).encode() == raw
            scopes[path] = "complete original source, reversible suite substitution and observational queue drain appendix"
        if path.endswith("/String+TextCleaning.swift"):
            source = "import Foundation\nextension String {\n" + member(source, "    func removingHarakat()") + "\n}\n"
            scopes[path] = "verbatim original removingHarakat member; unrelated UI/font helpers excluded"
        target = generated / f"{index:02d}-{Path(path).name}"
        target.write_text(source)
        compiled.append(str(target))
        compiled_hashes[path] = digest(target.read_bytes())
    for name, source in [("Boundaries.swift", BOUNDARIES), ("Controls.swift", DRIVER)]:
        target = generated / name
        target.write_text(source)
        compiled.append(str(target))
    bundle = out / "CitationProbe.app"
    resources = bundle / "Contents" / "Resources"
    executables = bundle / "Contents" / "MacOS"
    resources.mkdir(parents=True)
    executables.mkdir()
    executable = executables / "CitationProbe"
    plist = {"CFBundleIdentifier": "org.otzaria.component.citation", "CFBundleName": "CitationProbe",
        "CFBundleExecutable": "CitationProbe", "CFBundlePackageType": "APPL", "CFBundleDevelopmentRegion": "en"}
    (bundle / "Contents" / "Info.plist").write_bytes(plistlib.dumps(plist))
    compiler = Path(args.swiftc).absolute()
    commands = []

    def run(name: str, command: list[str], timeout: int, env: dict | None = None):
        started = time.time()
        result = subprocess.run(command, capture_output=True, text=True, timeout=timeout, env=env)
        (out / (name + ".stdout")).write_text(result.stdout)
        (out / (name + ".stderr")).write_text(result.stderr)
        commands.append({"name": name, "command": command, "exit": result.returncode,
            "started_at": started, "finished_at": time.time()})
        return result

    result = {"resource_exit": None, "compile_exit": None, "runtime_exit": None, "languages": {},
        "checks": [], "setup_errors": [], "passed": 0, "failed": 0, "commands": commands}
    started = time.monotonic()
    try:
        version = run("swift-version", [str(compiler), "--version"], 15)
        sdk = run("sdk-path", ["xcrun", "--sdk", "macosx", "--show-sdk-path"], 15)
        catalog_tool = run("catalog-tool-path", ["xcrun", "--find", "xcstringstool"], 15)
        if version.returncode or sdk.returncode or catalog_tool.returncode:
            raise RuntimeError("Compiler/SDK/catalog tool qualification failed")
        resource = run("resources", [catalog_tool.stdout.strip(), "compile", str(out / "inputs" / CATALOG_PATH),
            "--output-directory", str(resources)], 60)
        result["resource_exit"] = resource.returncode
        resource_manifest = [{"path": str(p.relative_to(resources)), "bytes": p.stat().st_size,
            "sha256": digest(p.read_bytes())} for p in sorted(resources.rglob("*")) if p.is_file()]
        (out / "RESOURCES.json").write_text(json.dumps(resource_manifest, indent=2) + "\n")
        command = [str(compiler), "-j", "1", "-swift-version", "6", "-strict-concurrency=complete",
            "-warnings-as-errors", "-sdk", sdk.stdout.strip(), "-target", "arm64-apple-macos15.0",
            "-module-cache-path", str(out / "module-cache"), "-parse-as-library", *compiled, "-o", str(executable)]
        manifest = {"at": time.time(), "platform": platform.platform(), "runner_sha256": digest(Path(__file__).read_bytes()),
            "original_sources": {p: digest(b) for p, b in sources.items()},
            "reference_sources": {p: digest(b) for p, b in references.items()}, "catalog_sha256": digest(catalog),
            "compiled_original_sources": compiled_hashes, "compiled_source_scopes": scopes,
            "compiler_path": str(compiler), "compiler_binary_path": str(compiler.resolve()),
            "compiler_sha256": digest(compiler.read_bytes()), "compiler_version": version.stdout,
            "compiler_version_stderr": version.stderr, "compile_command": command,
            "sdk_path": sdk.stdout.strip(), "catalog_tool_path": catalog_tool.stdout.strip(),
            "catalog_tool_sha256": digest(Path(catalog_tool.stdout.strip()).read_bytes()),
            "resources_manifest_sha256": digest((out / "RESOURCES.json").read_bytes()),
            "boundaries_sha256": digest(BOUNDARIES.encode()), "driver_sha256": digest(DRIVER.encode()),
            "registry_substitution": {"before": before, "after": after, "exact_reverse_verified": True},
            "registry_inspection_sha256": digest(REGISTRY_INSPECTION.encode()), "qualification": __doc__}
        (out / "INPUTS.json").write_text(json.dumps(manifest, indent=2) + "\n")
        result["input_manifest_sha256"] = digest((out / "INPUTS.json").read_bytes())
        if resource.returncode:
            raise RuntimeError("Original catalog compilation failed")
        compilation = run("compile", command, 150)
        result["compile_exit"] = compilation.returncode
        if compilation.returncode == 0:
            result["binary_sha256"] = digest(executable.read_bytes())
            for language, region in LANGUAGES:
                environment = os.environ.copy()
                environment["OTZ_CITATION_SUITE"] = "org.otzaria.component.citation." + uuid.uuid4().hex
                environment["OTZ_CITATION_LANGUAGE"] = language
                environment["OTZ_CITATION_REGION"] = region
                environment["OTZ_CITATION_OUTPUT"] = str(out / ("CASES-" + language + ".json"))
                runtime = run("runtime-" + language,
                    [str(executable), "-AppleLanguages", "(" + language + ")", "-AppleLocale", region], 30, environment)
                record = {"exit": runtime.returncode, "suite": environment["OTZ_CITATION_SUITE"], "region": region}
                cases_path = out / ("CASES-" + language + ".json")
                if not cases_path.is_file():
                    result["setup_errors"].append(language + ": child did not retain required cases")
                else:
                    cases = json.loads(cases_path.read_text())
                    checks = cases["checks"]
                    if [row["name"] for row in checks] != CASE_NAMES or any(row["group"] != language for row in checks):
                        result["setup_errors"].append(language + ": actual case identity differs from the frozen 16 controls")
                    result["checks"].extend(checks)
                    result["setup_errors"].extend(language + ": " + e for e in cases["setupErrors"])
                    record.update({"passed": sum(row["passed"] is True for row in checks),
                        "failed": sum(row["passed"] is not True for row in checks), "cases_sha256": digest(cases_path.read_bytes())})
                result["languages"][language] = record
            result["runtime_exit"] = 0 if len(result["languages"]) == 4 and all(r["exit"] == 0 for r in result["languages"].values()) else 1
    except Exception as error:
        result["setup_errors"].append(repr(error))
    result["passed"] = sum(c["passed"] is True for c in result["checks"])
    result["failed"] = sum(c["passed"] is not True for c in result["checks"])
    result["source_inputs_unchanged_after"] = all((repo / p).read_bytes() == b and (out / "inputs" / p).read_bytes() == b for p, b in all_inputs.items())
    result["elapsed_seconds"] = time.monotonic() - started
    result["runner_exit"] = 0 if (result["resource_exit"] == 0 and result["compile_exit"] == 0
        and result["runtime_exit"] == 0 and len(result["checks"]) == 64 and result["failed"] == 0
        and not result["setup_errors"] and result["source_inputs_unchanged_after"]
        and all(c["exit"] == 0 for c in commands)) else 1
    (out / "RESULT.json").write_text(json.dumps(result, indent=2, ensure_ascii=False) + "\n")
    print(json.dumps({k: v for k, v in result.items() if k not in ("checks", "commands")}, indent=2))
    return result["runner_exit"]


if __name__ == "__main__":
    raise SystemExit(main())
