#!/usr/bin/env python3
"""New public/private identity source controls; no Apple, real DB or provider run."""
import argparse
import hashlib
import json
from pathlib import Path
import subprocess
import time

ROOT = Path(__file__).resolve().parents[4]
SWIFTC = Path("/mnt/development/tools/swift-6.4.3-RELEASE-ubuntu24.04/usr/bin/swiftc")
CORE = Path("/mnt/development/projects/otzaria-portable-source-stage-20261201/handoff/OTZ-PRO01-ActionIdentity-20261201/verified-core-dependency")
CORE_RECEIPT = "6a2451006c30ffe256c3ff945f6114b55d6d6e397dbafa8891e61afbc6da3503"
BASE = "c908ff2c24f0b78e2317949f293da373f472e2cd"
FACADE = "Source/Otzaria/Actions/Integration/ActionBackendCoordinatorFacade.swift"
LIVE = "Source/Otzaria/Actions/Integration/ActionLiveBackendBridge.swift"
MODELS = "Source/LibraryBackend/LibraryBackendModels.swift"
PROJECTION = "Source/Otzaria/Actions/Integration/ActionAppIdentityBridge.swift"
WINDOW = "Source/LibraryBackend/LibraryTextSectionWindow.swift"
MAPPER = "Source/Otzaria/Reading/OtzariaInspectorRelationshipsProvider.swift"
NORMALIZER = "Source/Otzaria/Compatibility/OtzariaGenericBackendAdapter.swift"
UNIT = "Source/Otzaria/Reading/OtzariaReadingUnit.swift"
ANCHOR = "Source/Otzaria/Reading/OtzariaLineAnchor.swift"
DESCRIPTOR = "Source/Otzaria/Reading/OtzariaReadingUnitDescriptor.swift"
DESTINATION = "Source/ChavrusaText/Navigation/ReaderDestinationResolver.swift"
CLASSIFIER = "Source/Otzaria/Reading/OtzariaRelationshipClassifier.swift"
CODEC = "Source/Otzaria/UIRouting/Sources/OtzariaUIRouting/Codec/UIRouteCodec.swift"
ROUTE = "Source/Otzaria/UIRouting/Sources/OtzariaUIRouting/Contracts/RouteSpec.swift"
DB_OWNER = "Source/Otzaria/App/OtzariaAppContainer.swift"
DOMAIN = "Source/Otzaria/Domain/OtzariaModels.swift"
FIXTURE = "Tests/HQ/system-integration/otzaria-public-identity/ActionOtzariaPublicIdentityFixtures.swift"

def digest(data):
    return hashlib.sha256(data).hexdigest()

def git(*args):
    return subprocess.check_output(["git", "-C", str(ROOT), *args])

def declaration(source, marker):
    assert source.count(marker) == 1, marker
    start = source.index(marker)
    brace = source.index("{", start)
    depth = 0
    for end in range(brace, len(source)):
        if source[end] == "{": depth += 1
        elif source[end] == "}":
            depth -= 1
            if depth == 0: return source[start:end + 1]
    raise AssertionError("Unclosed source declaration: " + marker)

def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--output", type=Path, required=True)
    parser.add_argument("--only", action="append")
    args = parser.parse_args()
    out = args.output.resolve()
    out.mkdir(parents=True, exist_ok=False)
    inputs = []
    commands = []
    report = {
        "scope": "New full actual facade + live owner proof + original mapper + real original Core resolver source controls",
        "base": BASE, "sourceHEAD": git("rev-parse", "HEAD").decode().strip(),
        "requestedControlNames": args.only,
        "nativeExecuted": False, "originalDatabaseExecuted": False,
        "originalProviderRuntimeExecuted": False, "old15Executed": False,
        "inputs": inputs, "commands": commands,
        "boundaries": [
            "Synthetic BooksData rows and DB method return/mutation callbacks; no corpus witness",
            "Coordinator provider return/mutation callbacks and resource publication double",
            "Explicit ready capability evidence; no actual network/runtime readiness claim",
            "Unused alternate HTML/Sefaria destination declarations trap if executed",
            "Full facade source is compiled byte-exact, with one appended private inspection hook",
            "Original Core dependency reused by exact source/output hashes; no old suite",
            "Original public codec reference guard executes; no full UI route dispatch claimed",
        ],
    }
    def read(path):
        source = ROOT / path
        if source.is_file() and not source.is_symlink():
            data = source.read_bytes(); origin = "actual-worktree"
        else:
            assert git("ls-files", "-t", "--", path).decode().startswith("S "), "Missing non-sparse input: " + path
            data = git("show", "HEAD:" + path); origin = "HEAD-sparse-original"
        retained = out / "inputs" / path
        retained.parent.mkdir(parents=True, exist_ok=True); retained.write_bytes(data)
        inputs.append({"path": path, "sha256": digest(data), "bytes": len(data), "origin": origin})
        return data.decode()
    def run(label, argv, timeout):
        started = time.time()
        result = subprocess.run(list(map(str, argv)), cwd=ROOT, capture_output=True, text=True, timeout=timeout)
        (out / (label + ".stdout.log")).write_text(result.stdout)
        (out / (label + ".stderr.log")).write_text(result.stderr)
        commands.append({"label": label, "argv": list(map(str, argv)), "exitCode": result.returncode, "seconds": time.time() - started})
        return result
    try:
        source = {p: read(p) for p in [FACADE, LIVE, MODELS, PROJECTION, WINDOW, MAPPER, NORMALIZER,
                                       UNIT, ANCHOR, DESCRIPTOR, DESTINATION, CLASSIFIER, CODEC, ROUTE, DB_OWNER, DOMAIN, FIXTURE]}
        read(str(Path(__file__).relative_to(ROOT)))
        receipt_data = (CORE / "receipt.json").read_bytes()
        assert digest(receipt_data) == CORE_RECEIPT, "Original Core receipt changed"
        receipt = json.loads(receipt_data)
        for row in receipt["signature"]["inputs"]:
            assert digest(read(row["path"]).encode()) == row["sha256"], "Original Core input changed: " + row["path"]
        for row in receipt["outputs"]:
            assert digest((CORE / row["path"]).read_bytes()) == row["sha256"], "Original Core binary changed"
        (out / "OriginalCoreReceipt.json").write_bytes(receipt_data)
        report["originalCore"] = {"reused": True, "receiptSHA256": CORE_RECEIPT,
                                  "inputs": len(receipt["signature"]["inputs"])}
        assert source[LIVE].count("otzariaCatalogLookup: ActionLiveOtzariaWorkIdentity.catalog") == 1
        assert source[LIVE].count("otzariaWorkLookup: ActionLiveOtzariaWorkIdentity.resolve") == 1
        generated = "import Foundation\nimport OtzariaActionCore\n"
        generated += declaration(source[LIVE], "private enum ActionLiveOtzariaWorkIdentity") + "\n"
        generated += "final class OriginalOtzariaNormalizer: Sendable {\n" + declaration(source[NORMALIZER], "func normalizedLocator(") + "\n}\n"
        generated += declaration(source[MAPPER], "enum OtzariaInspectorDocumentMapper") + "\n"
        generated += declaration(source[DOMAIN], "struct OtzariaLinkedSource:") + "\n"
        generated += declaration(source[ROUTE], "public struct UIRouteError") + "\n"
        generated += "enum OriginalPublicRouteGuard {\n" + declaration(source[CODEC], "static func validatePublicReferences(") + "\n}\n"
        generated += """
@MainActor func makeFixtureFacade(_ coordinator: BackendCoordinator,
    catalogLookup: ActionBackendCoordinatorFacade.OtzariaCatalogLookup? = nil) -> ActionBackendCoordinatorFacade {
    ActionBackendCoordinatorFacade(coordinator: coordinator,
        currentEpoch: { coordinator.activeBackendID == .sefariaEmbedded ? 1 : nil },
        resourceWitness: {
            let state = FixtureSource.shared.state
            return .init(databaseGeneration: state.0, searchRevision: 0, profileID: state.2,
                databasePath: state.3, searchFingerprint: nil, databaseSelectionRevision: state.1)
        },
        readiness: { snapshot in
            .init(snapshot: snapshot, catalog: .ready, references: .ready, search: .ready,
                network: .ready, host: .ready, embeddedCatalog: .ready, embeddedSearch: .ready,
                embeddedPackages: .ready, embeddedResponseFidelity: .ready)
        },
        embeddedReferenceProof: { _, _ in },
        embeddedCatalog: { _ in try await coordinator.catalog(for: coordinator.activeBackendID) },
        otzariaWorkLookup: ActionLiveOtzariaWorkIdentity.resolve,
        otzariaCatalogLookup: catalogLookup ?? ActionLiveOtzariaWorkIdentity.catalog)
}
"""
        (out / "OriginalFunctions.swift").write_text(generated)
        facade = source[FACADE] + """
// Test-only same-file hook; original production bytes above are unchanged.
extension ActionBackendCoordinatorFacade {
    func originalSectionForControls(_ native: TextLocator, invocation: ActionPortInvocation) async throws -> LibraryTextSection {
        try await provenSection(at: native, invocation: invocation)
    }
}
"""
        (out / "FullActualFacade.swift").write_text(facade)
        report["generated"] = {"OriginalFunctions.swift": digest(generated.encode()), "FullActualFacade.swift": digest(facade.encode())}
        compiled = [out / "FullActualFacade.swift", out / "OriginalFunctions.swift"] + [
            out / "inputs" / p for p in [MODELS, PROJECTION, WINDOW, UNIT, ANCHOR, DESCRIPTOR, DESTINATION, CLASSIFIER, FIXTURE]]
        result = run("compile", [SWIFTC, "-swift-version", "6", "-parse-as-library",
            "-I", CORE, "-L", CORE, "-lOtzariaActionCore", "-Xlinker", "-rpath", "-Xlinker", CORE,
            *compiled, "-o", out / "controls"], 240)
        if result.returncode: raise RuntimeError("Focused actual-source compilation failed")
        argv = [out / "controls"]
        for name in args.only or []: argv.extend(["--only", name])
        result = run("controls", argv, 120)
        report["controls"] = json.loads(result.stdout)
        assert report["controls"]["count"] > 0
        rows = report["controls"]["cases"]
        assert report["controls"]["count"] == len(rows)
        assert len({row["name"] for row in rows}) == len(rows)
        assert report["controls"]["passed"] + report["controls"]["failed"] == len(rows)
        if args.only:
            assert len(args.only) == len(set(args.only))
            assert {row["name"] for row in rows} == set(args.only), "Executed control selection differs"
        report["status"] = "PASS" if result.returncode == 0 else "FAIL"
        for row in inputs:
            assert digest(read_actual(ROOT, row["path"])) == row["sha256"], "Input changed during controls"
        for row in receipt["outputs"]:
            assert digest((CORE / row["path"]).read_bytes()) == row["sha256"], "Original dependency changed during controls"
        report["inputsUnchanged"] = True
        return result.returncode
    except Exception as error:
        report["status"] = "HARNESS_OR_COMPILER_FAILURE"
        report["error"] = str(error)
        return 2
    finally:
        data = (json.dumps(report, indent=2, sort_keys=True, ensure_ascii=False) + "\n").encode()
        (out / "RESULT.json").write_bytes(data)
        print(json.dumps({"status": report["status"], "output": str(out), "resultSHA256": digest(data),
                          "controls": report.get("controls"), "error": report.get("error")}, ensure_ascii=False))

def read_actual(root, path):
    p = root / path
    if p.is_file() and not p.is_symlink(): return p.read_bytes()
    assert git("ls-files", "-t", "--", path).decode().startswith("S ")
    return git("show", "HEAD:" + path)

if __name__ == "__main__":
    raise SystemExit(main())
