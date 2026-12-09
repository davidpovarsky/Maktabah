#!/usr/bin/env python3
"""Source/window retirement at the unmounted original Notebook review boundary.

Compiles the complete host source, original StudyWorkspaceMappingOwnership,
original AnyNativeManagedWorkspace/AnyUIPresentationLifetime and Notebook value
protocols. Existing transport, ledger, Notebook UI/projection and navigation data
dependencies are explicit in-memory ports. No app, shared authority, native
storage, mounted UI, SDK artifact or first-release acceptance is claimed.
"""
from __future__ import annotations
import argparse
import datetime
import hashlib
import importlib.util
import json
from pathlib import Path
import shutil
import subprocess
import time

BASE = "ade5cd5b69dd2b074725a6c83d0a83f5b27b996d"
PRODUCT = "Source/ChavrusaText/Annotations/UnifiedDocuments/OtzariaNotebookUnifiedDocuments.swift"
MAPPING = "Source/ChavrusaText/StudyWorkspace/StudyWorkspaceMappingOwnership.swift"
ORIGINAL_RUNNER = "Tests/HQ/annotations/NotebookScopedBorrowControls.py"
BASE_SOURCE_SHA = "fdae4e86f12df8e87eedbee507a6e18d88aa676b0d02b8e225a921b981d4da31"
EXPECTED_BASELINE_FAILURES = {
    "mapping invalidation clears published review before replacement",
    "window owner retirement clears published review synchronously",
    "mapping invalidation cancels its pending original borrow",
    "store-only mapping cannot authorize original review presentation",
    "foreign host profile cannot mount ledger document",
    "original owner refusal clears previously published review",
    "source invalidation retires every review in its original window",
}
MAPPING_PORTS = "\nimport Foundation\n// Data-only dependencies of unselected mapping policies. No navigation or\n// profile store is executed by this component; the original source/observer\n// publication and subscription implementation is compiled in full.\nenum BackendID: String, Hashable { case otzaria, zayit }\nenum StudyWorkspaceError: Error { case invalidMembership }\nstruct FixtureMappingLocator { let workKey: String? }\nstruct FixtureMappingSession {\n    let backendLocator: FixtureMappingLocator?\n    let locator: FixtureMappingLocator?\n    let bookId: Int\n}\nstruct FixtureMappingDocument { let id: UUID; let backend: BackendID; let session: FixtureMappingSession }\nstruct FixtureMappingGroup { let id: UUID; let profileID: UUID; let tabs: [FixtureMappingDocument]; let activeTabID: UUID? }\nstruct FixtureMappingSelection { let profileID: UUID; let groupID: UUID; let activeTabIDsByGroup: [UUID: UUID]? }\nstruct StudyWorkspaceSnapshot {\n    let scenes: [String: FixtureMappingSelection]\n    let groups: [FixtureMappingGroup]\n    func validate() throws { fatalError(\"unselected persistent workspace policy\") }\n}\n"
EXTRA_TESTS = "\n        await run(\"mapping invalidation clears published review before replacement\") {\n            let f = try Fixture(); let review = try await f.open(); let session = try unwrap(review.session)\n            defer { review.retire() }\n            f.mapping.beginChange([.selection])\n            let revokedBeforeReady = review.session == nil && !review.isCurrent\n            f.mapping.finishChange(available: true)\n            try Checks.require(revokedBeforeReady, \"old source concealed synchronously before replacement publication\")\n            try Checks.require(review.session == nil && !review.isCurrent, \"new epoch never revives old review\")\n            try await Checks.refuses({ try await session.open(documentID: f.documentID) }, \"raw session is retired\")\n            try Checks.require(f.workspace.isCurrent, \"shared native workspace remains available\")\n            await review.retireAndWait()\n        }\n        await run(\"window owner retirement clears published review synchronously\") {\n            let f = try Fixture(); let review = try await f.open()\n            defer { review.retire() }\n            f.mapping.retire(reason: .ownerLifetime)\n            try Checks.require(review.session == nil && !review.isCurrent, \"closed original window clears review\")\n            try Checks.require(f.workspace.isCurrent, \"one window does not revoke native account\")\n            await review.retireAndWait()\n        }\n        await run(\"mapping invalidation cancels its pending original borrow\") {\n            let f = try Fixture(); let review = try await f.open(); let session = try unwrap(review.session)\n            defer { review.retire() }\n            await f.probe.configure(hold: true, revision: \"native:2\")\n            let reload = Task { try await session.open(documentID: f.documentID) }\n            try await Checks.until({ await f.probe.reads == 2 }, \"reload entered original borrower\")\n            f.mapping.beginChange([.targetIdentity])\n            let revokedSynchronously = review.session == nil\n            await f.probe.release()\n            try await Checks.refuses({ try await reload.value }, \"old source reload cannot publish\")\n            let receivedCancellation = await f.probe.cancelledReads == 1\n            try Checks.require(revokedSynchronously && receivedCancellation, \"review cancellation reaches original outstanding read\")\n            try Checks.require(session.document?.revision == \"native:1\", \"pending result never overwrites old value\")\n            await review.retireAndWait(); try await f.released()\n        }\n        await run(\"old source epoch cannot cross native workspace suspension\") {\n            let f = try Fixture()\n            f.presentation.beforeReturn = {\n                f.mapping.beginChange([.selection])\n                f.mapping.finishChange(available: true)\n            }\n            try await Checks.refuses({ _ = try await f.open() }, \"same scene with new epoch is different owner\")\n            try Checks.require(await f.probe.borrows == 0, \"no stale original borrow\")\n        }\n        await run(\"store-only mapping cannot authorize original review presentation\") {\n            let f = try Fixture(); let owner = f.originalMapping!\n            f.suppliedMapping = .init(source: owner.source, owner: owner.owner, scene: owner.scene,\n                epoch: owner.epoch, coverage: .workspaceStoreOnly, projection: owner.projection)\n            try await Checks.refuses({ let review = try await f.open(); await review.retireAndWait() }, \"native mapping coverage required\")\n            try Checks.require(f.presentation.requests.isEmpty, \"rejected before original native selection\")\n        }\n        await run(\"foreign host profile cannot mount ledger document\") {\n            let f = try Fixture(); let owner = f.originalMapping!, original = owner.projection\n            let foreign = StudyWorkspaceMappingProjection(profileID: UUID(), groupID: original.groupID,\n                profileIDs: original.profileIDs, groupIDs: original.groupIDs,\n                activeTabID: original.activeTabID, targets: original.targets)\n            f.suppliedMapping = .init(source: owner.source, owner: owner.owner, scene: owner.scene,\n                epoch: owner.epoch, coverage: owner.coverage, projection: foreign)\n            try await Checks.refuses({ let review = try await f.open(); await review.retireAndWait() }, \"exact host profile required\")\n            try Checks.require(f.presentation.requests.isEmpty, \"no native selection for wrong host profile\")\n        }\n        await run(\"already unavailable window fails before native request\") {\n            let f = try Fixture(); f.mapping.retire()\n            try await Checks.refuses({ _ = try await f.open() }, \"retired source cannot admit\")\n            try Checks.require(f.presentation.requests.isEmpty, \"closed source performs no native request\")\n        }\n        await run(\"explicit review close preserves original window source\") {\n            let f = try Fixture(); let first = try await f.open()\n            await first.retireAndWait()\n            try Checks.require(f.mapping.event.phase == .available && f.mapping.event.epoch == f.originalMapping?.epoch,\n                \"review owns only its subscription\")\n            let second = try await f.open()\n            try Checks.require(second.isCurrent, \"another review may use unchanged original window\")\n            await second.retireAndWait(); try await f.released()\n        }\n        await run(\"mapping subscription does not retain released review\") {\n            let f = try Fixture()\n            var review: OtzariaNotebookUnifiedDocuments.ReviewPresentation? = try await f.open()\n            weak var observed = review\n            review = nil\n            try await Checks.until({ observed == nil }, \"no source/listener strong retain cycle\")\n            f.mapping.beginChange([.ownerLifetime]); f.mapping.finishChange(available: true)\n            try Checks.require(f.workspace.isCurrent, \"released review cannot close another native owner\")\n            try await f.released()\n        }\n        await run(\"unrelated window mapping cannot revoke original review\") {\n            let f = try Fixture(); let review = try await f.open()\n            defer { review.retire() }\n            let other = StudyWorkspaceMappingSource(available: true)\n            other.beginChange([.selection]); other.retire()\n            try Checks.require(review.isCurrent && review.session != nil, \"only captured original source is observed\")\n            await review.retireAndWait()\n        }\n        await run(\"original owner refusal clears previously published review\") {\n            let f = try Fixture(); let review = try await f.open(); let session = try unwrap(review.session)\n            defer { review.retire() }\n            f.owner.value = false\n            try await Checks.refuses({ try await session.open(documentID: f.documentID) }, \"original annotation owner refused\")\n            try Checks.require(review.session == nil && !review.isCurrent, \"source refusal removes published session\")\n            try Checks.require(await f.probe.borrows == 1, \"no new borrow after source refusal\")\n            await review.retireAndWait()\n        }\n        await run(\"source invalidation retires every review in its original window\") {\n            let f = try Fixture(); let first = try await f.open(); let second = try await f.open()\n            defer { first.retire(); second.retire() }\n            f.mapping.beginChange([.profileMembership])\n            try Checks.require(first.session == nil && second.session == nil, \"same original mapping retires both presentations\")\n            try Checks.require(f.workspace.isCurrent, \"shared native workspace remains owned by its original lifetime\")\n            await first.retireAndWait(); await second.retireAndWait()\n        }\n"

def digest(body: bytes) -> str:
    return hashlib.sha256(body).hexdigest()

def replace_once(body: str, original: str, replacement: str) -> str:
    if body.count(original) != 1:
        raise RuntimeError("Fixture boundary is not unique: " + original[:100])
    return body.replace(original, replacement)

def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("--repo", type=Path, required=True)
    parser.add_argument("--output", type=Path, required=True)
    parser.add_argument("--mode", choices=["baseline", "candidate"], required=True)
    args = parser.parse_args()
    repo, out = args.repo.resolve(), args.output.resolve()
    if out.exists():
        raise RuntimeError("Preserve every attempt: output must not exist")
    if shutil.disk_usage(repo).free < 6 * 1024**3:
        raise RuntimeError("Below original component's 6 GiB preflight floor")
    out.mkdir(parents=True)
    def original(path: str) -> bytes:
        return subprocess.run(["git", "-C", str(repo), "show", BASE + ":" + path],
            capture_output=True, check=True).stdout
    baseline = original(PRODUCT)
    assert digest(baseline) == BASE_SOURCE_SHA
    runner_path = repo / ORIGINAL_RUNNER
    assert runner_path.read_bytes() == original(ORIGINAL_RUNNER)
    spec = importlib.util.spec_from_file_location("original_scoped_borrow_controls", runner_path)
    original_runner = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(original_runner)
    inputs = repo / "docs/hq-integration/20261209-notebook-scoped-borrow/inputs"
    manifest = json.loads((inputs / "SOURCE-INPUTS.json").read_text())
    for name, entry in manifest.items():
        if name == "origins": continue
        body = (inputs / name).read_bytes()
        assert len(body) == entry["bytes"] and digest(body) == entry["sha256"]

    tests = original_runner.TESTS
    tests = replace_once(tests, "    let logicalID = UUID()\n", """    let logicalID = UUID()
    let profileID = UUID()
    let mappingIdentity = NSObject()
    let mapping = StudyWorkspaceMappingSource(available: true)
    var originalMapping: StudyWorkspaceMappingObservation?
    var suppliedMapping: StudyWorkspaceMappingObservation?
""")
    tests = replace_once(tests, "ledger = .init(scope: .init(annotationUUID: logicalID, documents: scope),",
        "ledger = .init(scope: .init(profileID: profileID, annotationUUID: logicalID, documents: scope),")
    tests = replace_once(tests, "        owner.value = true\n", """        owner.value = true
        let groupID = UUID()
        originalMapping = .init(source: mapping, owner: ObjectIdentifier(mappingIdentity),
            scene: "fixture-original-window", epoch: mapping.event.epoch!, coverage: .liveNativeSetters,
            projection: .init(profileID: profileID, groupID: groupID, profileIDs: [profileID],
                groupIDs: [groupID], activeTabID: nil, targets: [:]))
        suppliedMapping = originalMapping
""")
    tests = replace_once(tests, """        try await OtzariaNotebookUnifiedDocuments.makeUnselectedReview(ledger: ledger,
            operationID: operationID, presentation: presentation, requireCurrentOriginalOwner: { [owner] in
                guard owner.value else { throw AnnotationExchangeUnifiedDocumentsError.wrongOwner }
            })""", """        let original = originalMapping!
        return try await OtzariaNotebookUnifiedDocuments.makeUnselectedReview(ledger: ledger,
            operationID: operationID, presentation: presentation,
""" + ("            sourceOwner: suppliedMapping!,\n" if args.mode == "candidate" else "") + """            requireCurrentOriginalOwner: { [owner, mapping] in
                guard owner.value, mapping.event.phase == .available,
                      mapping.event.epoch == original.epoch else {
                    throw AnnotationExchangeUnifiedDocumentsError.wrongOwner
                }
            })""")
    tests = replace_once(tests, "        let failed = results.filter", EXTRA_TESTS + "\n        let failed = results.filter")
    ledger = replace_once(original_runner.LEDGER,
        "    let annotationUUID: UUID; let documents: UnifiedDocumentScope",
        "    let profileID: UUID; let annotationUUID: UUID; let documents: UnifiedDocumentScope")
    src = out / "fixture-ports"; src.mkdir()
    files = {"Engine": original_runner.ENGINE, "Host": original_runner.HOST,
        "Native": original_runner.NATIVE_PORTS, "Unified": original_runner.UNIFIED,
        "Notebook": original_runner.NOTEBOOK, "NotebookUnified": original_runner.NOTEBOOK_UNIFIED,
        "Ledger": ledger, "MappingDependencies": MAPPING_PORTS, "Controls": tests}
    for name, body in files.items():
        (src / (name + ".swift")).write_text(body)
    captured = out / "original-source"; captured.mkdir()
    product = captured / "OtzariaNotebookUnifiedDocuments.swift"
    product.write_bytes(baseline if args.mode == "baseline" else (repo / PRODUCT).read_bytes())
    mapping = captured / "StudyWorkspaceMappingOwnership.swift"
    mapping.write_bytes(original(MAPPING))
    originals = [inputs / x for x in ["AnyNativeManagedWorkspace.swift", "AnyUIPresentationLifetime.swift", "NotebookEditorStorage.swift"]]
    tracked = [repo / PRODUCT, runner_path, Path(__file__).resolve(), inputs / "SOURCE-INPUTS.json",
        product, mapping, *originals, *sorted(src.glob("*.swift"))]
    hashes = {str(p): digest(p.read_bytes()) for p in tracked}
    (out / "INPUTS.json").write_text(json.dumps(hashes, indent=2, sort_keys=True) + "\n")
    commands = []
    modules = out / "modules"; modules.mkdir()
    module_cache = out / "module-cache"
    result = {"status": "RUNNING", "mode": args.mode, "baseline_ref": BASE,
        "scope": "UNMOUNTED_SOURCE_WINDOW_COMPONENT_WITH_EXPLICIT_BOUNDARY_PORTS",
        "started_at": datetime.datetime.now(datetime.timezone.utc).isoformat(),
        "commands": commands, "product_sha256": digest(product.read_bytes()),
        "original_mapping_sha256": digest(mapping.read_bytes()),
        "native_app_acceptance": "NOT_RUN", "sdk_artifact_acceptance": "NOT_RUN",
        "shared_authority_acceptance": "NOT_RUN", "mounted_ui_acceptance": "NOT_RUN"}

    def run(name: str, argv: list[str], timeout: int = 120, allow_nonzero: bool = False):
        started = time.monotonic()
        try:
            p = subprocess.run(argv, cwd=repo, capture_output=True, text=True, timeout=timeout)
        except subprocess.TimeoutExpired as error:
            def text(value): return value.decode(errors="replace") if isinstance(value, bytes) else (value or "")
            (out / (name + ".stdout.log")).write_text(text(error.stdout))
            (out / (name + ".stderr.log")).write_text(text(error.stderr))
            commands.append({"name": name, "argv": argv, "returncode": None, "timeout": timeout,
                             "duration_seconds": time.monotonic() - started})
            raise
        (out / (name + ".stdout.log")).write_text(p.stdout)
        (out / (name + ".stderr.log")).write_text(p.stderr)
        commands.append({"name": name, "argv": argv, "returncode": p.returncode,
                         "duration_seconds": time.monotonic() - started})
        if p.returncode and not allow_nonzero:
            raise RuntimeError(name + " exited " + str(p.returncode))
        return p

    def module(name: str, sources: list[Path], dependencies: list[str]):
        argv = ["xcrun", "swiftc", "-swift-version", "6", "-parse-as-library",
            "-module-cache-path", str(module_cache), "-emit-library", "-emit-module", "-module-name", name,
            "-emit-module-path", str(modules / (name + ".swiftmodule")),
            "-I", str(modules), "-L", str(modules), "-Xlinker", "-rpath", "-Xlinker", str(modules),
            "-o", str(modules / ("lib" + name + ".dylib"))]
        run(name, argv + ["-l" + d for d in dependencies] + [str(p) for p in sources])
    try:
        run("toolchain", ["xcrun", "swiftc", "--version"])
        module("PinkhaAnyEngine", [src / "Engine.swift"], [])
        module("PinkhaAnyHost", [src / "Host.swift"], ["PinkhaAnyEngine"])
        module("PinkhaAnyUI", [inputs / "AnyUIPresentationLifetime.swift"], ["PinkhaAnyHost"])
        module("PinkhaAnyNative", [inputs / "AnyNativeManagedWorkspace.swift", src / "Native.swift"],
               ["PinkhaAnyEngine", "PinkhaAnyHost", "PinkhaAnyUI"])
        module("UnifiedDocumentsSDK", [src / "Unified.swift"], ["PinkhaAnyHost"])
        module("NotebookKit", [inputs / "NotebookEditorStorage.swift", src / "Notebook.swift"], [])
        module("NotebookUnifiedDocuments", [src / "NotebookUnified.swift"],
               ["NotebookKit", "UnifiedDocumentsSDK", "PinkhaAnyHost"])
        dependencies = ["PinkhaAnyEngine", "PinkhaAnyHost", "PinkhaAnyUI", "PinkhaAnyNative",
                        "UnifiedDocumentsSDK", "NotebookKit", "NotebookUnifiedDocuments"]
        exe = out / "controls"
        run("compile-controls", ["xcrun", "swiftc", "-swift-version", "6", "-parse-as-library",
            "-module-cache-path", str(module_cache), "-I", str(modules), "-L", str(modules),
            "-Xlinker", "-rpath", "-Xlinker", str(modules), *["-l" + d for d in dependencies],
            str(product), str(mapping), str(src / "MappingDependencies.swift"),
            str(src / "Ledger.swift"), str(src / "Controls.swift"), "-o", str(exe)])
        observed = run("run-controls", [str(exe)], timeout=60, allow_nonzero=True)
        cases = json.loads(observed.stdout)
        failed = {case["name"] for case in cases["cases"] if case["status"] != "PASS"}
        assert len(cases["cases"]) == 35 and all(c["status"] == "PASS" for c in cases["cases"][:23])
        result["observations"] = cases
        if args.mode == "baseline":
            assert observed.returncode == 1 and failed == EXPECTED_BASELINE_FAILURES, sorted(failed)
            result["status"] = "BASELINE_REPRODUCED"
        else:
            assert observed.returncode == 0 and not failed, sorted(failed)
            result["status"] = "SOURCE_COMPONENT_PASS"
    except Exception as error:
        result.update(status="FAIL_RETAINED", error=str(error))
    finally:
        result["inputs_unchanged"] = {str(p): digest(p.read_bytes()) for p in tracked} == hashes
        if not result["inputs_unchanged"]: result["status"] = "FAIL_RETAINED"
        result["finished_at"] = datetime.datetime.now(datetime.timezone.utc).isoformat()
        (out / "RESULT.json").write_text(json.dumps(result, sort_keys=True, indent=2) + "\n")
    print(json.dumps({"status": result["status"], "mode": args.mode, "output": str(out),
        "error": result.get("error"), "pass": result.get("observations", {}).get("pass"),
        "fail": result.get("observations", {}).get("fail")}))
    return 1 if result["status"] == "FAIL_RETAINED" else 0

if __name__ == "__main__":
    raise SystemExit(main())
