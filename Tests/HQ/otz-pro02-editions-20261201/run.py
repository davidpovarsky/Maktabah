#!/usr/bin/env python3
"""Exact original edition forwarding/lifetime component proof; not installed UI acceptance."""
import argparse, hashlib, json, pathlib, subprocess, sys, shutil
BASE = "2b12e74c0886ec939f812652ec38699ed3a73004"
HERE = pathlib.Path(__file__).resolve().parent
READER = "Source/Features/Reader/ViewModel/Extensions/Reader+Content.swift"
OWNER = "Source/Features/Reader/ViewModel/ReaderViewModel.swift"
SEARCH = "Source/ZayitSearch/UnifiedSearchSessionController.swift"
NAV = "Source/UI/iOS/Managers/iOSNavigationManager.swift"
GROUP = "Source/ChavrusaText/StudyWorkspace/StudyWorkspaceNavigationAdapter.swift"
ADAPTER = "Source/LibraryBackend/MaktabahBackendAdapter.swift"

def digest(data): return hashlib.sha256(data).hexdigest()
def between(raw, start, end):
    assert raw.count(start) == 1, start
    assert raw.count(end) == 1, end
    a, b = raw.index(start), raw.index(end)
    assert b > a, (start, end)
    return raw[a:b]
def decl(raw, start):
    assert raw.count(start) == 1, start
    a = raw.index(start)
    i = raw.index("{", a)
    depth = 0
    for k in range(i, len(raw)):
        if raw[k] == "{": depth += 1
        elif raw[k] == "}":
            depth -= 1
            if depth == 0: return raw[a:k+1] + "\n"
    raise AssertionError(start)
def ios(raw): return raw.replace("#if os(iOS)", "#if EDITION_IOS_BOUNDARY")
def stage(repo, out, variant):
    repo, out = pathlib.Path(repo).resolve(), pathlib.Path(out).resolve()
    out.mkdir(parents=True, exist_ok=False)
    destination = out / variant
    destination.mkdir()
    manifest = {"base": BASE, "variant": variant,
        "scope": "Exact original Search/Reader/navigation/manual-copy/Study methods and models. Controlled catalog/provider/UI/storage boundaries; actual original Foundation render model/cache/coordinator. iOS-only Foundation logic is enabled by a documented compilation condition, not an Apple SDK substitute.",
        "inputs": []}
    def raw(path):
        return (subprocess.check_output(["git", "show", BASE + ":" + path], cwd=repo).decode()
            if variant == "baseline" else (repo / path).read_text())
    def add(path, name, transform=None, note=None):
        original = raw(path)
        text = transform(original) if transform else original
        data = text.encode()
        (destination / name).write_bytes(data)
        manifest["inputs"].append({"source": path, "staged": variant+"/"+name,
            "full_source_sha256": digest(original.encode()), "sha256": digest(data),
            "bytes": len(data), "extraction": note})
    add(READER, "OriginalReaderMethods.swift",
        lambda s: "import Foundation\nimport Observation\n\n" + between(s,"extension ReaderViewModel {","    func loadTOC(book:") + "}\n",
        "Exact full initial/typed/internal load methods; imports and extension closure only.")
    add(SEARCH, "OriginalSearchMethods.swift",
        lambda s: "import Foundation\n@MainActor\nextension UnifiedSearchSessionController {\n"
            + between(s,"    func openResult(_ item:","    func clearResults()")+"}\n",
        "Exact original openResult/resolveBook methods.")
    members = (HERE/"ReaderBoundaryMembers.txt").read_text()
    def owner(s):
        start = "    var currentBook: BooksData?"
        line = s[s.index(start):].splitlines()[0]
        book = decl(s,start) if "{" in line else line+"\n"
        edition = (between(s,"    // MARK: - Selected text edition","    enum PendingReaderScrollTarget:")
            if "    // MARK: - Selected text edition" in s else "")
        computed = between(s,"    var diacriticsText:","    // MARK: - Dependencies")
        core = decl(s,"    func updateContentState(with content:")
        navigate = decl(s,"    func navigateToNavigationItem(at index:")
        return "import Foundation\nimport Observation\n@MainActor @Observable\nfinal class ReaderViewModel {\n"+ios(book+edition+members+computed+core+navigate)+"}\n"
    add(OWNER,"OriginalReaderOwner.swift",owner,
        "Exact currentBook declaration, complete new edition ownership block when present, diacritics/currentBookContent, updateContentState and navigation method. Other fields/callbacks are explicit ReaderBoundaryMembers; original iOS Foundation branch enabled as EDITION_IOS_BOUNDARY.")
    data=members.encode()
    (destination/"ReaderBoundaryMembers.txt").write_bytes(data)
    manifest["inputs"].append({"source":"Tests/HQ/otz-pro02-editions-20261201/ReaderBoundaryMembers.txt",
        "staged":variant+"/ReaderBoundaryMembers.txt","sha256":digest(data),"bytes":len(data),"test_boundary":True})
    def nav(s):
        result = between(s,"    func openBook(_ book: BooksData, options:","    func closeTab(id:")
        result += decl(s,"    private func presentReader(_ book: BooksData, options:")
        result += decl(s,"    private func createTabSessions(from tabs:")
        result += decl(s,"    private func restoreSessionFromData(_ session:")
        result += """
    func regressionPresent(_ book: BooksData, options: OpenBookOptions) { presentReader(book, options: options) }
    func regressionCapture() -> [iOSReaderTabSession] { createTabSessions(from: openTabs) }
    func regressionRestore(_ session: iOSReaderSession) { restoreSessionFromData(session) }
"""
        return "import Foundation\n@MainActor\nextension iOSNavigationManager {\n"+result+"}\n"
    add(NAV,"OriginalNavigationMethods.swift",nav,
        "Exact original openBook overloads, presentReader, createTabSessions, restoreSessionFromData; same-file wrappers only expose private methods to the harness.")
    def staged(s):
        copy = decl(s,"PreparedBackendTransition.StagedTabSession(") if False else between(s,"                    staged.append(PreparedBackendTransition.StagedTabSession(","                }\n                return staged")
        # Exact source block has no independent functions: preserve it inside an explicit extraction wrapper.
        loop = between(s,"            for staged in activeTransition.stagedTabs {","            // ATOMICITY:")
        return """import Foundation
@MainActor
enum OriginalStagedForwarding {
    static func stage(_ tabSession: iOSReaderTabSession, resolvedBook: BooksData) -> PreparedBackendTransition.StagedTabSession {
        var staged: [PreparedBackendTransition.StagedTabSession] = []
"""+copy+"""        return staged[0]
    }
    static func publish(_ activeTransition: PreparedBackendTransition) -> [iOSNavigationManager.ReaderTab] {
        typealias ReaderTab = iOSNavigationManager.ReaderTab
        var restoredTabs: [ReaderTab] = []
        var allSucceeded = true
"""+loop+"""        return allSucceeded ? restoredTabs : []
    }
}
"""
    add(NAV,"OriginalStagedForwarding.swift",staged,
        "Exact staged.append initializer block and complete original for-staged restoration loop; explicit wrappers hold catalog resolution/transaction commit outside the component boundary.")
    def group(s):
        capture=decl(s,"    private func capture(_ tabs:")
        hydrate=decl(s,"    private func hydrate(_ document:")
        start = s.index("            if let locator = document.session.locator {")
        deferred = s[start:s.index("            if let reservation = owner {", start)]
        return "import Foundation\n@MainActor\nextension StudyWorkspaceNavigationAdapter {\n"+capture+hydrate+"""
    func regressionLoad(_ document: ReaderDocumentTab, tab: iOSNavigationManager.ReaderTab) {
        let initialRequest: ReaderInitialContentRequest? = nil
"""+deferred+"""    }
""" + """

    func regressionCapture(_ tabs: [iOSNavigationManager.ReaderTab], backend: BackendID) -> [ReaderDocumentTab] { capture(tabs, backend: backend) }
    func regressionHydrate(_ document: ReaderDocumentTab) throws -> iOSNavigationManager.ReaderTab { try hydrate(document) }
}
"""
    add(GROUP,"OriginalGroupForwarding.swift",group,"Exact capture/hydrate methods; wrappers expose private methods.")
    add("Source/UI/iOS/Managers/iOSReaderSessionManager.swift","OriginalLegacyMigration.swift",
        lambda s: "import Foundation\n@MainActor\nextension iOSReaderSessionManager {\n"+decl(s,"    private func loadLegacyViewerState()")+"""
    func regressionMigrate() -> iOSReaderSession? { loadLegacyViewerState() }
}
""", "Exact legacy migration method; only file URLs and save coordinator are boundary-owned.")
    add("Source/Features/Reader/ViewModel/Extensions/Reader+iOS.swift","OriginalReaderIOS.swift",
        lambda s: "import Foundation\nextension ReaderViewModel {\n"+decl(s,"    func saveCurrentState()")
            +decl(s,"    func didSelectSearch(result:")+"}\n",
        "Exact original saveCurrentState and complete result-based in-reader search selection.")
    add("Source/Features/Reader/ViewModel/Extensions/Reader+macOS.swift","OriginalReaderStateCompatibility.swift",
        lambda s: "import Foundation\nextension ReaderViewModel {\n"+decl(s,"    func updateState(_ state:")
            +"    @discardableResult\n"+decl(s,"    func restore(from state:")+"}\n",
        "Exact existing legacy state update/restore compatibility methods. No AppKit/controller execution.")
    add("Source/Features/Reader/ViewModel/Extensions/Reader+Navigation.swift","OriginalFetchByID.swift",
        lambda s: "import Foundation\nextension ReaderViewModel {\n"+decl(s,"    func fetchContentById(")+"}\n",
        "Exact original registered-destination navigation method, unchanged product source.")
    add(ADAPTER,"OriginalModePublisher.swift",
        lambda s:"import Foundation\n@MainActor\nextension MaktabahBackendAdapter {\n"
            +decl(s,"    static func setReaderTextMode(")+decl(s,"    static func content(from section:")+"}\n",
        "Exact original text-mode publisher and raw-content adapter. Async render gate is explicit boundary; actual original LibraryReaderRenderModel constructs the payload.")
    for path in [
        "Source/ChavrusaText/Navigation/ReaderDestinationResolver.swift",
        "Source/ChavrusaText/Navigation/ReaderInitialContentRequest.swift",
        "Source/ChavrusaText/Navigation/ReaderContentLoadCoordinator.swift",
        "Source/ChavrusaText/Navigation/ReaderSessionRestoreCoordinator.swift",
        "Source/LibraryBackend/LibraryBackendModels.swift",
        "Source/LibraryBackend/LibraryBackendProtocols.swift",
        "Source/Features/Search/Models/SearchResultItem.swift",
        "Source/Core/SearchEngine/SearchMode.swift",
        "Source/Features/Reader/Models/OpenBookOptions.swift",
        "Source/Features/Reader/Models/ReaderState.swift",
        "Source/Features/Reader/Models/BookContent.swift",
        "Source/ChavrusaText/Navigation/BackendSessionIntegrityRepair.swift",
        "Source/ChavrusaText/StudyWorkspace/StudyWorkspaceModels.swift",
        "Source/LibraryBackend/StudyLayout/LibraryStudyModels.swift",
        "Source/LibraryBackend/StudyLayout/LibraryStudyRepository.swift"]:
        add(path,path.rsplit("/",1)[1])
    add("Source/LibraryBackend/StudyLayout/LibraryStudyLayoutPreferences.swift","LibraryStudyLayoutPreferences.swift",
        lambda s:s[:s.index("/// A small bounded preference store")],
        "Exact original preference model; global UserDefaults store is outside this proof.")
    add("Source/LibraryBackend/StudyLayout/LibraryStudyLayoutController.swift","LibraryStudyLayoutController.swift",
        lambda s:ios(s), "Whole original controller with iOS-only Foundation condition enabled; no UIKit/SwiftUI code is substituted.")
    add("Source/LibraryBackend/BackendCoordinator.swift","OriginalStagedModel.swift",
        lambda s:"import Foundation\n"+decl(s,"struct PreparedBackendTransition:"),
        "Complete original PreparedBackendTransition and StagedTabSession declarations.")
    add("Source/ChavrusaText/Navigation/ReaderBackendPagingCoordinator.swift","ReaderScrollTarget.swift",
        lambda s:between(s,"enum ReaderScrollTarget:","enum ReaderBackendPagingCoordinator:"),
        "Exact original scroll target enum.")
    add("Source/Sefaria/Domain/SefariaModels.swift","SefariaRef.swift",
        lambda s:"import Foundation\n"+s[s.index("enum SefariaRef {"):],
        "Exact original SefariaRef declaration.")
    def registry(s):
        s=s[:s.index("/// Canonical book IDs shared by backend-specific locators.")]
        old="static let shared = LegacyIdentityRegistry()"
        assert s.count(old)==1
        return s.replace(old,"static let shared = LegacyIdentityRegistry(defaults: UserDefaults(suiteName: RegressionStorage.suite)!, persistenceDelay: 3600)")
    add("Source/LibraryBackend/LegacyIdentityRegistry.swift","LegacyIdentityRegistry.swift",registry,
        "Exact original registry methods; only shared initializer injects isolated test defaults suite.")
    add("Source/Features/Reader/Cache/BookPageCache.swift","BookPageCache.swift",
        lambda s:s.replace("import OSLog\n",""),
        "Complete original raw/processed cache. Linux logger boundary replaces unavailable OSLog import; no cache behavior edits.")
    for name in ["Boundaries.swift","RegressionMain.swift"]:
        data=(HERE/name).read_bytes()
        (destination/name).write_bytes(data)
        manifest["inputs"].append({"source":"Tests/HQ/otz-pro02-editions-20261201/"+name,
            "staged":variant+"/"+name,"sha256":digest(data),"bytes":len(data),"test_boundary":name=="Boundaries.swift"})
    shutil.copyfile(__file__,out/"run.py")
    (out/"INPUTS.json").write_text(json.dumps(manifest,indent=2)+"\n")
    print(json.dumps({"variant":variant,"path":str(out),"manifest_sha256":digest((out/"INPUTS.json").read_bytes())}))
def run(inputs, output, compiler):
    inputs, output = pathlib.Path(inputs).resolve(), pathlib.Path(output).resolve()
    output.mkdir(parents=True, exist_ok=False)
    manifest = json.loads((inputs / "INPUTS.json").read_text())
    variant = manifest["variant"]
    for entry in manifest["inputs"]:
        data = (inputs / entry["staged"]).read_bytes()
        assert len(data) == entry["bytes"] and digest(data) == entry["sha256"], entry
    result = {"base": BASE, "variant": variant, "scope": manifest["scope"],
              "manifest_sha256": digest((inputs / "INPUTS.json").read_bytes()),
              "runner_sha256": digest(pathlib.Path(__file__).read_bytes())}
    def write_result():
        (output / "RESULT.json").write_text(json.dumps(result, indent=2) + "\n")
    def invoke(argv, timeout):
        try:
            p = subprocess.run(argv, capture_output=True, text=True, timeout=timeout)
            return p.returncode, p.stdout, p.stderr, "completed"
        except subprocess.TimeoutExpired as e:
            decode = lambda x: x.decode(errors="replace") if isinstance(x, bytes) else (x or "")
            return None, decode(e.stdout), decode(e.stderr) + "\nTimeout after " + str(timeout) + " seconds\n", "timeout"
        except OSError as e:
            return None, "", str(e) + "\n", "not_started"
    code, stdout, stderr, status = invoke([compiler, "--version"], 30)
    (output / "toolchain.txt").write_text(stdout + stderr)
    result.update({"toolchain": stdout.strip(), "toolchain_exit": code, "toolchain_status": status})
    write_result()
    if code != 0:
        print(json.dumps({"variant": variant, "toolchain_exit": code, "toolchain_status": status}))
        return 1
    argv = [compiler, "-j", "1", "-swift-version", "6", "-strict-concurrency=complete",
            "-warnings-as-errors", "-parse-as-library", "-module-cache-path", str(output / "ModuleCache")]
    argv += ["-D", "EDITION_IOS_BOUNDARY"]
    if variant == "candidate": argv += ["-D", "EDITION_CANDIDATE"]
    argv += [str(p) for p in sorted((inputs / variant).glob("*.swift"))]
    argv += ["-o", str(output / "regression")]
    code, stdout, stderr, status = invoke(argv, 180)
    (output / "compile.stdout").write_text(stdout)
    (output / "compile.stderr").write_text(stderr)
    result.update({"compile_argv": argv, "compile_exit": code, "compile_status": status})
    write_result()
    if code != 0:
        print(json.dumps({"variant": variant, "compile_exit": code, "compile_status": status}))
        return 1
    code, stdout, stderr, status = invoke([str(output / "regression")], 45)
    (output / "run.stdout").write_text(stdout)
    (output / "run.stderr").write_text(stderr)
    result.update({"run_exit": code, "run_status": status, "binary_sha256": digest((output / "regression").read_bytes())})
    if "\nSUMMARY " in stdout:
        checks = json.loads(stdout.split("\nSUMMARY ", 1)[0])
        result.update({"checks": checks, "passed": sum(c["passed"] for c in checks)})
        result["failed"] = len(checks) - result["passed"]
    write_result()
    print(json.dumps({k: result.get(k) for k in ("variant", "compile_exit", "run_exit", "passed", "failed")}))
    expected = 1 if variant == "baseline" else 0
    return 0 if code == expected and (variant != "baseline" or result.get("failed", 0) > 0) else 1

parser = argparse.ArgumentParser()
commands = parser.add_subparsers(dest="command", required=True)
s = commands.add_parser("stage")
s.add_argument("--repo", required=True)
s.add_argument("--out", required=True)
s.add_argument("--variant", choices=("baseline", "candidate"), required=True)
r = commands.add_parser("run")
r.add_argument("--inputs", required=True)
r.add_argument("--output", required=True)
r.add_argument("--swiftc", required=True)
args = parser.parse_args()
if args.command == "stage":
    stage(args.repo, args.out, args.variant)
else:
    sys.exit(run(args.inputs, args.output, args.swiftc))
