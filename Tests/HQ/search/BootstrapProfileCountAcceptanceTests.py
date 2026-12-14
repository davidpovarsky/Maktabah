#!/usr/bin/env python3
"""Exact original bootstrap profile/count acceptance with explicit boundary doubles.

Compiles the whole unchanged production Report, populateSearchState method,
install/restore report.passed assignments, and original manifest DTO. No native
engine, installed database, real locking, download, or application acceptance.
"""
from pathlib import Path
import argparse, hashlib, json, os, re, subprocess, sys, time

def sha(data):
    return hashlib.sha256(data).hexdigest()

def run(command, output, name, cwd, environment):
    started = time.monotonic()
    result = subprocess.run(command, cwd=cwd, env=environment, capture_output=True)
    (output / (name + ".stdout")).write_bytes(result.stdout)
    (output / (name + ".stderr")).write_bytes(result.stderr)
    return result, dict(command=command, exit=result.returncode,
                        seconds=time.monotonic() - started,
                        stdoutSHA256=sha(result.stdout), stderrSHA256=sha(result.stderr))

def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--repo", required=True, type=Path)
    parser.add_argument("--output", required=True, type=Path)
    parser.add_argument("--source-ref", help="Exact 40-hex original product commit for a RED baseline; all test inputs unchanged")
    options = parser.parse_args()
    repo = options.repo.resolve()
    out = options.output.resolve()
    out.mkdir(parents=True, exist_ok=False)
    environment = os.environ.copy()
    environment["DEVELOPER_DIR"] = "/Applications/Xcode.app/Contents/Developer"
    environment["CLANG_MODULE_CACHE_PATH"] = str(out / "module-cache")
    inputs = {}
    if options.source_ref is not None:
        assert re.fullmatch(r"[0-9a-f]{40}", options.source_ref), "exact product commit required"
    def read(relative):
        path = repo / relative
        if options.source_ref is not None and relative == "Source/Otzaria/Bootstrap/OtzariaNativeBootstrapAcceptanceRunner.swift":
            result = subprocess.run(["git", "show", options.source_ref + ":" + relative], cwd=repo,
                                    capture_output=True, check=True)
            data = result.stdout
            origin = "exact-product-commit:" + options.source_ref
        elif path.is_file():
            data = path.read_bytes()
            origin = "working-tree"
        else:
            result = subprocess.run(["git", "show", "HEAD:" + relative], cwd=repo,
                                    capture_output=True, check=True)
            data = result.stdout
            origin = "exact-HEAD-blob"
        inputs[relative] = dict(bytes=len(data), sha256=sha(data), origin=origin)
        return data.decode("utf-8-sig")

    source_path = "Source/Otzaria/Bootstrap/OtzariaNativeBootstrapAcceptanceRunner.swift"
    source = read(source_path)
    (out / "OriginalBootstrapRunner.swift").write_text(source)
    report_start = source.index("    private struct Report: Codable {")
    report_end = source.index("\n    private struct DictionaryReport:", report_start)
    report_raw = source[report_start:report_end]
    report = report_raw.replace("    private struct Report: Codable {",
                                "struct Report: Codable {", 1)
    method_start = source.index("    @MainActor\n    private static func populateSearchState(")
    method_end = source.index("\n    private static func runDictionaryChecks()", method_start)
    method = source[method_start:method_end]

    def acceptance(function):
        start = source.index("    static func " + function + "(")
        start = source.index("            report.passed = ", start)
        end = source.index("\n        } catch {", start)
        statement = source[start:end]
        assert statement.strip().endswith("))"), function
        assert statement.count("report.passed =") == 1
        return statement

    install = acceptance("runInstallPhase")
    restore = acceptance("runRestorePhase")
    manifest_source = read("Source/Otzaria/Search/Distribution/OtzariaSearchArtifactManifest.swift")
    manifest_start = manifest_source.index("struct OtzariaSearchArtifactManifest:")
    manifest_end = manifest_source.index("\nstruct OtzariaResolvedSearchArtifact:", manifest_start)
    manifest = manifest_source[manifest_start:manifest_end]

    fixture_path = "Tests/HQ/search/BootstrapSearchAcceptanceFixtures.swift"
    fixture = read(fixture_path)
    fixture_start = fixture.index("struct Report {")
    fixture_end = fixture.index("enum FixtureFailure:", fixture_start)
    fixture = fixture[:fixture_start] + report + "\n" + fixture[fixture_end:]
    assert fixture.count("@main struct BootstrapSearchAcceptanceFixtures {") == 1
    fixture = fixture.replace("@main struct BootstrapSearchAcceptanceFixtures {",
                              "struct LegacyBootstrapSearchAcceptanceFixtures {")
    # Supply the same explicit healthy DB observations to the complete production
    # Report, whose normal defaults are empty. The existing 49 assertions remain literal.
    assert fixture.count("            var report = Report()") == 1
    fixture = fixture.replace("            var report = Report()",
                              "            var report = bootstrapHealthyReport()")
    (out / "FixtureBoundaries.swift").write_text(fixture)
    (out / "OriginalArtifactManifest.swift").write_text("import Foundation\n" + manifest + "\n")
    wrapper = ("import Foundation\n@MainActor enum BootstrapSearchFixtureRunner {\n" + method +
               '\nstatic func run(_ report: inout Report) async throws { try await populateSearchState(&report, databaseURL: URL(fileURLWithPath: "/explicit-fixture-db"), lexicalURL: URL(fileURLWithPath: "/explicit-fixture-lexical")) }\n' +
               "static func installAccepted(_ report: inout Report, requireResume: Bool = true) -> Bool {\n" +
               install + "\nreturn report.passed\n}\n" +
               "static func restoreAccepted(_ report: inout Report, restored: Bool) -> Bool {\n" +
               restore + "\nreturn report.passed\n}\n}\n")
    (out / "OriginalBootstrapMethods.swift").write_text(wrapper)
    models = read("Vendor/ZayitSearchPort/Swift/ZayitSearchModels.swift")
    (out / "OriginalZayitSearchModels.swift").write_text(models)
    mini_relative = "Tests/HQ/search/Fixtures/otzaria-miniTest10-v6-manifest.json"
    production_relative = "Tests/HQ/search/Fixtures/otzaria-v40-manifest.json"
    mini = read(mini_relative)
    production = read(production_relative)
    assert inputs[production_relative]["sha256"] == "c10824ac3cc38514b64cb59e0c588c8b56d5d86ac3213bcd56bd75048cfb2b8b"
    (out / "miniTest10-v6.json").write_text(mini)
    (out / "v40.json").write_text(production)
    (out / "ProfileCountCases.swift").write_text(SWIFT_HARNESS)
    closure = {
        "inputs": inputs,
        "extractions": {
            "Report": {"sha256": sha(report_raw.encode()), "adaptation": "remove only enclosing private access modifier"},
            "populateSearchState": {"sha256": sha(method.encode()), "adaptation": "none"},
            "installAcceptance": {"sha256": sha(install.encode()), "adaptation": "none"},
            "restoreAcceptance": {"sha256": sha(restore.encode()), "adaptation": "none"},
            "OtzariaSearchArtifactManifest": {"sha256": sha(manifest.encode()), "adaptation": "none"}
        },
        "driverSHA256": sha(Path(__file__).read_bytes()),
        "testCaseSHA256": sha(SWIFT_HARNESS.encode()),
        "scope": "source-bound acceptance predicates and original decoding, explicit engine/DB/source-admission/lock boundaries; no native installer/application validity"
    }
    (out / "SOURCE-CLOSURE.json").write_text(json.dumps(closure, indent=2) + "\n")
    commands = []
    version, command = run(["xcrun", "swiftc", "--version"], out, "swift-version", repo, environment)
    commands.append(command)
    assert version.returncode == 0
    executable = out / "bootstrap-profile-counts"
    args = ["xcrun", "swiftc", "-swift-version", "6", "-strict-concurrency=complete",
            "-warnings-as-errors", "-parse-as-library",
            "-module-cache-path", str(out / "module-cache"),
            str(out / "OriginalZayitSearchModels.swift"),
            str(out / "OriginalArtifactManifest.swift"),
            str(out / "OriginalBootstrapMethods.swift"),
            str(out / "FixtureBoundaries.swift"),
            str(out / "ProfileCountCases.swift"), "-o", str(executable)]
    compiled, command = run(args, out, "compile", repo, environment)
    commands.append(command)
    result = dict(status="COMPILE_FAILED", compileExit=compiled.returncode)
    exit_code = compiled.returncode
    if compiled.returncode == 0:
        ran, command = run([str(executable), str(out / "miniTest10-v6.json"), str(out / "v40.json")],
                           out, "run", repo, environment)
        commands.append(command)
        exit_code = ran.returncode
        markers = [line[len(b"STATUS_JSON:"):] for line in ran.stdout.splitlines()
                   if line.startswith(b"STATUS_JSON:")]
        if len(markers) == 1:
            result = json.loads(markers[0])
        else:
            result = dict(status="RUN_FAILED_WITHOUT_COMPLETE_RESULT", exit=ran.returncode)
        result.update(compileExit=compiled.returncode, runExit=ran.returncode)
        print(ran.stdout.decode(errors="replace"), end="")
        if ran.stderr:
            print(ran.stderr.decode(errors="replace"), file=sys.stderr, end="")
    else:
        print(compiled.stderr.decode(errors="replace"), file=sys.stderr, end="")
    (out / "COMMANDS.json").write_text(json.dumps(commands, indent=2) + "\n")
    (out / "RESULT.json").write_text(json.dumps(result, ensure_ascii=False, indent=2) + "\n")
    return exit_code

SWIFT_HARNESS = "import Foundation\n\n@MainActor\nfunc bootstrapHealthyReport(_ manifest: FixtureOtzariaManifest? = nil) -> Report {\n    let value = manifest ?? BootstrapProfileFixtureState.manifest ?? .mini\n    var report = Report()\n    report.passed = true\n    report.profileID = value.effectiveProfileID\n    report.profileVersion = value.effectiveProfileVersion\n    ZayitSearchArtifactValidation.databaseDigest = value.sourceDatabase.databaseSHA256\n    report.expectedSHA256 = value.effectiveProfileID == \"miniTest10\" ? \"e9e6dedd2ceaadbe46234612c359e5bd8add00c348be8eaeba85cf029fa5c4d3\" : String(repeating: \"a\", count: 64)\n    report.actualSHA256 = report.expectedSHA256\n    report.installedDatabaseSHA256 = value.sourceDatabase.databaseSHA256\n    report.shaMatched = true\n    report.quickCheck = \"ok\"\n    report.requiredTables = [\"book\", \"line\", \"category\"]\n    report.bookCount = value.sourceDatabase.bookCount\n    report.lineCount = Int(value.sourceDatabase.documentCount)\n    report.source = \"managedInternal\"\n    report.partCleanedAfterSuccess = true\n    report.sidecarCleanedAfterSuccess = true\n    report.finalExists = true\n    report.stagingAbsentAfterSuccess = true\n    report.previousAbsentAfterSuccess = true\n    report.installationManifestExists = true\n    report.backupExcluded = true\n    report.managedWithoutSecurityScope = true\n    report.dictionaryConfigured = true\n    report.searchArtifactsRequested = true\n    report.lexicalReady = true\n    return report\n}\n\n@main struct BootstrapProfileCountFixtures {\n    @MainActor static func main() async throws {\n        let arguments = CommandLine.arguments\n        precondition(arguments.count == 3)\n        // Decode both genuine input files with the unchanged production DTO.\n        func read(_ path: String) throws -> FixtureOtzariaManifest {\n            let original = try JSONDecoder().decode(\n                OtzariaSearchArtifactManifest.self, from: Data(contentsOf: URL(fileURLWithPath: path)))\n            return FixtureOtzariaManifest(\n                effectiveProfileID: original.effectiveProfileID,\n                effectiveProfileVersion: original.effectiveProfileVersion,\n                artifactIdentity: original.artifactIdentity,\n                sourceDatabase: .init(\n                    databaseSHA256: original.sourceDatabase.databaseSHA256,\n                    bookCount: original.sourceDatabase.bookCount,\n                    documentCount: original.sourceDatabase.documentCount),\n                lexicalArtifact: .init(documentCount: original.lexicalArtifact.documentCount))\n        }\n        let mini = try read(arguments[1])\n        let production = try read(arguments[2])\n        precondition(mini.effectiveProfileID == \"miniTest10\" && mini.effectiveProfileVersion == 6)\n        precondition(mini.sourceDatabase.bookCount == 10 && mini.lexicalArtifact.documentCount == 18_879)\n        precondition(production.effectiveProfileID == \"production\" && production.effectiveProfileVersion == 1)\n        precondition(production.sourceDatabase.bookCount == 8_259 && production.lexicalArtifact.documentCount == 7_925_185)\n\n        func reset(_ manifest: FixtureOtzariaManifest) {\n            FixtureState.reset(.healthy)\n            BootstrapProfileFixtureState.manifest = manifest\n            BootstrapProfileFixtureState.rejectsSource = false\n            BootstrapProfileFixtureState.actualDocumentCount = manifest.lexicalArtifact.documentCount\n            BootstrapProfileFixtureState.activeProfileID = manifest.effectiveProfileID\n            BootstrapProfileFixtureState.activeProfileVersion = manifest.effectiveProfileVersion\n            BootstrapProfileFixtureState.sourceChecks = 0\n            BootstrapProfileFixtureState.lockNames = []\n        }\n        var checks: [[String: Any]] = []\n        func check(_ name: String, _ value: Bool, _ evidence: [String: Any] = [:]) {\n            checks.append([\"case\": name, \"passed\": value, \"evidence\": evidence])\n            print(\"\\(value ? \"PASS\" : \"FAIL\"): \\(name)\")\n        }\n        func encoded(_ report: Report) throws -> [String: Any] {\n            try JSONSerialization.jsonObject(with: JSONEncoder().encode(report)) as! [String: Any]\n        }\n        reset(mini)\n        try await LegacyBootstrapSearchAcceptanceFixtures.main()\n        check(\"original-49-search-assertions\", true)\n\n        for input in [mini, production] {\n            reset(input)\n            var installed = bootstrapHealthyReport(input)\n            try await BootstrapSearchFixtureRunner.run(&installed)\n            let installedOK = BootstrapSearchFixtureRunner.installAccepted(&installed)\n            check(\"\\(input.effectiveProfileID)-original-install-predicate\", installedOK,\n                  [\"actualDocuments\": installed.otzariaIndexDocuments,\n                   \"canonicalDocuments\": input.lexicalArtifact.documentCount])\n            let observation = try encoded(installed)\n            check(\"\\(input.effectiveProfileID)-records-original-artifact-witness\",\n                  (observation[\"expectedOtzariaIndexDocuments\"] as? NSNumber)?.uint64Value == input.lexicalArtifact.documentCount &&\n                  observation[\"otzariaArtifactIdentity\"] as? String == input.artifactIdentity)\n            // A prior accepted receipt is independent of the current install predicate.\n            // This directly exercises the unchanged restore predicate, including its prior-PASS fence.\n            reset(input)\n            var restored = bootstrapHealthyReport(input)\n            restored.phase = \"restore\"\n            try await BootstrapSearchFixtureRunner.run(&restored)\n            check(\"\\(input.effectiveProfileID)-original-restore-predicate\",\n                  BootstrapSearchFixtureRunner.restoreAccepted(&restored, restored: true))\n        }\n\n        let rejections: [(String, (inout Report) -> Void)] = [\n            (\"missing-original-manifest\", { _ in BootstrapProfileFixtureState.manifest = nil }),\n            (\"original-source-admission-failure\", { _ in BootstrapProfileFixtureState.rejectsSource = true }),\n            (\"active-profile-changed\", { _ in BootstrapProfileFixtureState.activeProfileID = \"production\" }),\n            (\"active-profile-version-changed\", { _ in BootstrapProfileFixtureState.activeProfileVersion = 7 }),\n            (\"manifest-profile-mismatch\", { _ in BootstrapProfileFixtureState.manifest?.effectiveProfileID = \"production\" }),\n            (\"manifest-version-mismatch\", { _ in BootstrapProfileFixtureState.manifest?.effectiveProfileVersion = 7 }),\n            (\"database-digest-mismatch\", { _ in BootstrapProfileFixtureState.manifest?.sourceDatabase.databaseSHA256 = String(repeating: \"0\", count: 64) }),\n            (\"database-book-count-mismatch\", { _ in BootstrapProfileFixtureState.manifest?.sourceDatabase.bookCount = 11 }),\n            (\"source-document-count-mismatch\", { _ in BootstrapProfileFixtureState.manifest?.sourceDatabase.documentCount = 18_880 }),\n            (\"lexical-document-count-mismatch\", { _ in BootstrapProfileFixtureState.manifest?.lexicalArtifact.documentCount = 18_880 }),\n            (\"missing-artifact-identity\", { _ in BootstrapProfileFixtureState.manifest?.artifactIdentity = \"\" }),\n            (\"missing-observed-database-digest\", { _ in ZayitSearchArtifactValidation.databaseDigest = \"\" }),\n            (\"missing-archive-digest\", { $0.actualSHA256 = nil }),\n            (\"archive-digest-mismatch\", { $0.actualSHA256 = String(repeating: \"0\", count: 64) }),\n            (\"archive-used-as-database\", { ZayitSearchArtifactValidation.databaseDigest = $0.actualSHA256! }),\n            (\"restore-database-drift\", { $0.phase = \"restore\"; $0.installedDatabaseSHA256 = String(repeating: \"f\", count: 64) }),\n            (\"zero-observed-books\", { $0.bookCount = 0 }),\n            (\"zero-observed-lines\", { $0.lineCount = 0 }),\n            (\"negative-observed-lines\", { $0.lineCount = -1 }),\n            (\"engine-document-count-mismatch\", { _ in BootstrapProfileFixtureState.actualDocumentCount = 18_880 }),\n            (\"empty-engine-index\", { _ in BootstrapProfileFixtureState.actualDocumentCount = 0 }),\n            (\"mini-v6-contract-cannot-be-relaxed\", { report in\n                report.lineCount = 18_880\n                BootstrapProfileFixtureState.manifest?.sourceDatabase.documentCount = 18_880\n                BootstrapProfileFixtureState.manifest?.lexicalArtifact.documentCount = 18_880\n                BootstrapProfileFixtureState.actualDocumentCount = 18_880\n            })\n        ]\n        for (name, mutate) in rejections {\n            reset(mini)\n            var report = bootstrapHealthyReport(mini)\n            mutate(&report)\n            var rejected = false\n            do { try await BootstrapSearchFixtureRunner.run(&report) } catch { rejected = true }\n            let lateCountRejection = name == \"engine-document-count-mismatch\" || name == \"empty-engine-index\"\n            let expectedCountCalls = lateCountRejection ? 1 : 0\n            check(name, rejected && FixtureState.requests.isEmpty &&\n                  FixtureState.otzariaCountCalls == expectedCountCalls &&\n                  FixtureState.otzariaSearchCalls == 0 &&\n                  FixtureState.otzariaCloses == expectedCountCalls &&\n                  report.zayitSearchResults == 0,\n                  [\"rejected\": rejected, \"countCalls\": FixtureState.otzariaCountCalls,\n                   \"searchCalls\": FixtureState.otzariaSearchCalls, \"closes\": FixtureState.otzariaCloses,\n                   \"zayitRequests\": FixtureState.requests.count])\n        }\n\n        reset(production)\n        var scoped = bootstrapHealthyReport(production)\n        try await BootstrapSearchFixtureRunner.run(&scoped)\n        check(\"uses-original-storage-read-lock-order-and-source-admission\",\n              BootstrapProfileFixtureState.sourceChecks == 1 &&\n              BootstrapProfileFixtureState.lockNames == [\n                \"migration-production\", \"database-mutation-production\", \"otzaria-search-mutation-production\"])\n\n        // Existing report JSON has no new optional witness fields. It must decode,\n        // and fresh original source admission must repopulate those fields on restore.\n        reset(mini)\n        var previous = bootstrapHealthyReport(mini)\n        try await BootstrapSearchFixtureRunner.run(&previous)\n        var previousJSON = try encoded(previous)\n        previousJSON.removeValue(forKey: \"expectedOtzariaIndexDocuments\")\n        previousJSON.removeValue(forKey: \"otzariaArtifactIdentity\")\n        previousJSON.removeValue(forKey: \"installedDatabaseSHA256\")\n        let previousData = try JSONSerialization.data(withJSONObject: previousJSON, options: [.sortedKeys])\n        var decoded = try JSONDecoder().decode(Report.self, from: previousData)\n        reset(mini)\n        decoded.phase = \"restore\"\n        try await BootstrapSearchFixtureRunner.run(&decoded)\n        check(\"restore-recomputed-database-digest\", decoded.installedDatabaseSHA256 == mini.sourceDatabase.databaseSHA256)\n        check(\"old-report-decodes-and-restores-through-fresh-admission\",\n              BootstrapSearchFixtureRunner.restoreAccepted(&decoded, restored: true))\n\n        reset(mini)\n        var unpopulated = bootstrapHealthyReport(mini)\n        unpopulated.otzariaIndexDocuments = mini.lexicalArtifact.documentCount\n        unpopulated.otzariaSearchResults = 88\n        unpopulated.zayitArtifactIdentity = \"explicit-old-receipt\"\n        unpopulated.zayitSearchResults = 100\n        check(\"install-cannot-pass-without-current-artifact-count-witness\",\n              !BootstrapSearchFixtureRunner.installAccepted(&unpopulated))\n        unpopulated.passed = true\n        check(\"restore-cannot-pass-without-current-artifact-count-witness\",\n              !BootstrapSearchFixtureRunner.restoreAccepted(&unpopulated, restored: true))\n\n        reset(production)\n        var noSearch = bootstrapHealthyReport(production)\n        noSearch.searchArtifactsRequested = false\n        check(\"production-database-only-install-keeps-original-path\",\n              BootstrapSearchFixtureRunner.installAccepted(&noSearch))\n        noSearch.passed = true\n        check(\"production-database-only-restore-keeps-original-path\",\n              BootstrapSearchFixtureRunner.restoreAccepted(&noSearch, restored: true))\n\n        reset(mini)\n        var guardReport = bootstrapHealthyReport(mini)\n        try await BootstrapSearchFixtureRunner.run(&guardReport)\n        guardReport.shaMatched = false\n        check(\"existing-install-digest-fence-remains-required\",\n              !BootstrapSearchFixtureRunner.installAccepted(&guardReport))\n        guardReport.shaMatched = true\n        guardReport.dictionaryConfigured = false\n        check(\"existing-dictionary-fence-remains-required\",\n              !BootstrapSearchFixtureRunner.installAccepted(&guardReport))\n        guardReport.dictionaryConfigured = true\n        guardReport.passed = false\n        check(\"existing-prior-failure-remains-failed-on-restore\",\n              !BootstrapSearchFixtureRunner.restoreAccepted(&guardReport, restored: true))\n        guardReport.passed = true\n        check(\"existing-unsuccessful-restore-remains-failed\",\n              !BootstrapSearchFixtureRunner.restoreAccepted(&guardReport, restored: false))\n\n        let failed = checks.filter { $0[\"passed\"] as? Bool != true }.count\n        let result: [String: Any] = [\n            \"schema\": \"otzaria.bootstrap-profile-count-fixture/1\",\n            \"status\": failed == 0 ? \"PASS\" : \"FAIL\", \"passed\": checks.count - failed,\n            \"total\": checks.count, \"legacyAssertions\": 49, \"checks\": checks,\n            \"scope\": \"unchanged production method/report/install+restore predicates and manifest DTO with explicit engine, database, installed-source and lock boundaries; not native installer or application acceptance\"\n        ]\n        let json = try JSONSerialization.data(withJSONObject: result, options: [.sortedKeys])\n        print(\"STATUS_JSON:\" + String(decoding: json, as: UTF8.self))\n        if failed != 0 { exit(1) }\n    }\n}\n"

if __name__ == "__main__":
    raise SystemExit(main())
