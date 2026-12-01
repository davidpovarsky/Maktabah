#!/usr/bin/env python3
"""Execute original Action join functions with explicit synthetic owner boundaries.
No Apple SDK, corpus, provider, listener, network or native acceptance is performed.
"""
import argparse
import hashlib
import json
import os
from pathlib import Path
import subprocess
import time

ROOT = Path(__file__).resolve().parents[4]
SWIFTC = Path("/mnt/development/tools/swift-6.4.3-RELEASE-ubuntu24.04/usr/bin/swiftc")
FACADE = "Source/Otzaria/Actions/Integration/ActionBackendCoordinatorFacade.swift"
LIVE = "Source/Otzaria/Actions/Integration/ActionLiveBackendBridge.swift"
MODELS = "Source/LibraryBackend/LibraryBackendModels.swift"
PROJECTION = "Source/Otzaria/Actions/Integration/ActionAppIdentityBridge.swift"
NORMALIZER = "Source/Otzaria/Compatibility/OtzariaGenericBackendAdapter.swift"
FIXTURES = "Tests/HQ/system-integration/otzaria-identity/ActionOtzariaIdentityFixtures.swift"

def digest(data):
    return hashlib.sha256(data).hexdigest()

def git(*args):
    return subprocess.check_output(["git", "-C", str(ROOT), *args])

def write(path, value):
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(json.dumps(value, ensure_ascii=False, sort_keys=True, indent=2) + "\n")

def declaration(source, marker):
    assert source.count(marker) == 1, marker
    start = source.index(marker)
    brace = source.index("{", start)
    depth = 0
    for index in range(brace, len(source)):
        if source[index] == "{": depth += 1
        elif source[index] == "}":
            depth -= 1
            if depth == 0: return source[start:index + 1]
    raise AssertionError("Unclosed original declaration " + marker)

def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--output", type=Path, required=True)
    parser.add_argument("--source-ref")
    args = parser.parse_args()
    out = args.output.resolve()
    out.mkdir(parents=True, exist_ok=False)
    inputs = []
    def read(path, *, controls=False):
        p = ROOT / path
        if args.source_ref and not controls:
            data = git("show", args.source_ref + ":" + path)
            origin = "exact-git-source:" + args.source_ref
        elif p.is_file() and not p.is_symlink():
            data = p.read_bytes(); origin = "actual-worktree"
        else:
            entry = git("ls-files", "-t", "--", path).decode()
            assert entry.startswith("S "), "Missing non-sparse original input: " + path
            data = git("show", "HEAD:" + path); origin = "HEAD-sparse-original"
        retained = out / "inputs" / path
        retained.parent.mkdir(parents=True, exist_ok=True); retained.write_bytes(data)
        inputs.append({"path": path, "bytes": len(data), "sha256": digest(data), "origin": origin})
        return data.decode()
    facade = read(FACADE); live = read(LIVE); normalizer = read(NORMALIZER)
    models = read(MODELS); projection = read(PROJECTION); fixtures = read(FIXTURES, controls=True)
    controls_source = read(str(Path(__file__).relative_to(ROOT)), controls=True)
    has_lookup = "typealias OtzariaWorkLookup" in facade
    if has_lookup:
        assert live.count("otzariaWorkLookup: ActionLiveOtzariaWorkIdentity.resolve") == 1
        identity = declaration(facade, "struct ActionOtzariaWorkIdentity")
        live_identity = declaration(live, "private enum ActionLiveOtzariaWorkIdentity")
    else:
        identity = "struct ActionOtzariaWorkIdentity: Sendable { let bookID: Int; let canonicalRoot: TextLocator }"
        live_identity = ""
    methods = [
        "private func catalogWorks(", "func relatedSources(", "func commentaryLinks(",
        "func referenceCandidates(", "func validate(", "private func requireSourceWork(",
        "private func provenSection(", "private func safe("
    ]
    if has_lookup:
        methods += ["private func otzariaIdentity(", "private func canonicalOtzariaLocator(",
                    "private func originalRelationshipLocator("]
    generated = """import Foundation
import OtzariaActionCore
""" + identity + "\n" + live_identity + """
final class OriginalOtzariaNormalizer: Sendable {
""" + declaration(normalizer, "func normalizedLocator(") + """
}
@MainActor final class ActionBackendCoordinatorFacade {
    typealias OtzariaWorkLookup = @Sendable (String, ActionPortInvocation) async throws -> ActionOtzariaWorkIdentity
    private let coordinator: BackendCoordinator
    private let otzariaWorkLookup: OtzariaWorkLookup?
    private let embeddedCatalog: (@Sendable (ActionPortInvocation) async throws -> [LibraryCatalogNode])? = nil
    private let embeddedReferenceProof: (@Sendable (ActionTextRef, ActionPortInvocation) async throws -> Void)? = nil
    init(_ coordinator: BackendCoordinator) {
        self.coordinator = coordinator
        self.otzariaWorkLookup = """ + ("ActionLiveOtzariaWorkIdentity.resolve" if has_lookup else "nil") + """
    }
    func snapshot() async throws -> ActionBackendSnapshot {
        .init(backend: ActionAppIdentityBridge.actionBackend(coordinator.backend),
              generation: coordinator.generation, rpcEpoch: nil)
    }
    private func require(_ action: String, backend: ActionBackendID, invocation: ActionPortInvocation) async throws {
        try ActionBackendInvocationGuard.check(invocation, current: await snapshot(), target: backend)
    }
""" + "\n\n".join(declaration(facade, marker) for marker in methods) + "\n}\n"
    (out / "OriginalFunctions.swift").write_text(generated)
    core_paths = git("ls-tree", "-r", "--name-only", "HEAD", "--",
        "Source/Otzaria/Actions/Sources/OtzariaActionCore").decode().splitlines()
    core = []
    for path in core_paths:
        if path.endswith(".swift"):
            read(path)
            core.append(out / "inputs" / path)
    shared = out.parent / "verified-core-dependency"
    shared.mkdir(exist_ok=True)
    signature = {"swiftc": str(SWIFTC), "inputs": [
        {"path": row["path"], "sha256": row["sha256"]} for row in inputs
        if row["path"] in core_paths]}
    receipt = shared / "receipt.json"
    commands = []
    def run(label, command, timeout):
        started = time.time()
        result = subprocess.run(list(map(str, command)), cwd=ROOT, capture_output=True,
                                text=True, timeout=timeout)
        (out / (label + ".stdout.log")).write_text(result.stdout)
        (out / (label + ".stderr.log")).write_text(result.stderr)
        commands.append({"label": label, "argv": list(map(str, command)),
                         "exitCode": result.returncode, "seconds": time.time() - started})
        return result
    report = {"scope": "actual original Action function source controls with explicit synthetic owner boundaries",
        "sourceRevision": git("rev-parse", args.source_ref or "HEAD").decode().strip(),
        "candidateLookupPresent": has_lookup, "nativeExecuted": False, "originalDatabaseExecuted": False,
        "originalProviderRuntimeExecuted": False, "inputs": inputs, "commands": commands,
        "declarationBoundaries": ["original provider values/database resolver return and mutation callbacks",
            "coordinator catalog/section/links source callbacks and readiness boundary",
            "ReaderDestinationResolver and relationship classification",
            "generated host only; actual function bodies are retained unchanged"],
        "originalFunctionsSHA256": digest(generated.encode())}
    try:
        if receipt.exists():
            cached = json.loads(receipt.read_bytes())
            assert cached["signature"] == signature, "Original Core dependency changed"
            for row in cached["outputs"]:
                assert digest((shared / row["path"]).read_bytes()) == row["sha256"], "Changed Core dependency"
            report["coreDependency"] = {"reused": True, "receiptSHA256": digest(receipt.read_bytes())}
        else:
            bundle = shared / "CoreBundleBoundary.swift"
            bundle.write_text("import Foundation\nextension Bundle { static var module: Bundle { .main } }\n")
            r = run("core-compile", [SWIFTC, "-swift-version", "6", "-parse-as-library",
                "-emit-library", "-emit-module", "-module-name", "OtzariaActionCore",
                "-emit-module-path", shared / "OtzariaActionCore.swiftmodule",
                "-o", shared / "libOtzariaActionCore.so", *core, bundle], 240)
            if r.returncode: raise RuntimeError("Original Core dependency compilation failed")
            outputs = [{"path": p.name, "sha256": digest(p.read_bytes())}
                for p in sorted(shared.iterdir()) if p.is_file()]
            write(receipt, {"signature": signature, "outputs": outputs})
            report["coreDependency"] = {"reused": False, "receiptSHA256": digest(receipt.read_bytes())}
        r = run("controls-compile", [SWIFTC, "-swift-version", "6", "-parse-as-library",
            "-I", shared, "-L", shared, "-lOtzariaActionCore", "-Xlinker", "-rpath",
            "-Xlinker", shared, out / "OriginalFunctions.swift",
            out / "inputs" / MODELS, out / "inputs" / PROJECTION, out / "inputs" / FIXTURES,
            "-o", out / "controls"], 180)
        if r.returncode: raise RuntimeError("Focused control compilation failed")
        r = run("controls-run", [out / "controls"], 60)
        report["controlResult"] = json.loads(r.stdout)
        report["status"] = "PASS" if r.returncode == 0 else "FAIL"
        report["resultSHA256"] = digest(r.stdout.encode())
        return r.returncode
    except Exception as error:
        report["status"] = "HARNESS_OR_COMPILER_FAILURE"; report["error"] = str(error)
        return 2
    finally:
        write(out / "RESULT.json", report)
        print(json.dumps({"status": report["status"], "output": str(out),
            "resultSHA256": digest((out / "RESULT.json").read_bytes()),
            "controlResult": report.get("controlResult"), "error": report.get("error")}, ensure_ascii=False))

if __name__ == "__main__":
    raise SystemExit(main())
