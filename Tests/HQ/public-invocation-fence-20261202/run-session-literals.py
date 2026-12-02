#!/usr/bin/env python3
"""Run only new downstream invocation-boundary controls against original modules.

No original test case is selected. Generated source contains exact extracted
production fence declarations and exact original synthetic fixtures, each
hashed below. The generated package depends on the three unmodified original
local packages; it does not replace their engines or native implementation.
"""
import argparse
import hashlib
import json
import os
import pathlib
import re
import subprocess
import sys
import time

BASE = "4e7262920401d3cc8766b116f854404f45bf0f63"
PRODUCT = "Source/ChavrusaText/UIRoutingHost/Integration/MaktabahNativeRoutingComposition.swift"
BEFORE_SHA = "592481d6c389769ee18728a33d8b7394a1692677ccca270b1223a405f038dcb7"
ORIGINAL_FIXTURES = {
    "Source/ChavrusaText/UIRoutingHost/Tests/ChavrusaUIRoutingHostTests/NativeSceneNavigationOrchestratorTests.swift": "2f2d862102fd432ccae10dd02e8e9b443b3657d41711c90764b790a54b9bfe20",
    "Source/ChavrusaText/UIRoutingHost/Tests/ChavrusaUIRoutingHostTests/NativePublicPreparedCommitTests.swift": "b05ceea5ca49128318c6b7805edaa63b9ad151f71a34f9fc1b7744881bbcb80a",
}
SWIFT_ROOT = pathlib.Path("/mnt/development/tools/swift-6.4.3-RELEASE-ubuntu24.04/usr/bin")


def sha(value):
    return hashlib.sha256(value).hexdigest()


def write_json(path, value):
    path.write_text(json.dumps(value, ensure_ascii=False, indent=2) + "\n")


def segment(text, start, end=None):
    assert text.count(start) == 1, start
    begin = text.index(start)
    finish = len(text) if end is None else text.index(end, begin)
    return text[begin:finish]


def execute(command, output, cwd, environment, timeout=240):
    start = time.time()
    with output.open("wb") as stream:
        try:
            result = subprocess.run(command, cwd=cwd, env=environment,
                                    stdout=stream, stderr=subprocess.STDOUT,
                                    timeout=timeout)
            code, timed_out = result.returncode, False
        except subprocess.TimeoutExpired:
            code, timed_out = 124, True
    raw = output.read_bytes()
    return {"argv": command, "exit": code, "timed_out": timed_out,
            "seconds": time.time() - start, "bytes": len(raw), "sha256": sha(raw)}


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--attempt", required=True)
    parser.add_argument("--baseline", action="store_true")
    parser.add_argument("--filter", default="OriginalSessionLiteralTests")
    args = parser.parse_args()
    assert re.fullmatch(r"attempt-[0-9]{2}-[a-z0-9-]+", args.attempt)
    own = pathlib.Path(__file__).resolve().parent
    root = own.parents[2]
    evidence = root / "build/artifacts/public-invocation-fence-20261202"
    attempt = evidence / args.attempt
    attempt.mkdir(parents=True, exist_ok=False)
    git = lambda *words: subprocess.check_output(["git", "-C", str(root), *words])
    assert git("rev-parse", "HEAD").decode().strip() == BASE
    original = git("show", f"{BASE}:{PRODUCT}")
    assert sha(original) == BEFORE_SHA
    source = (root / PRODUCT).read_bytes()
    text = source.decode()
    packet_path = evidence / "source-candidate-06/SOURCE.json"
    packet_bytes = packet_path.read_bytes()
    assert sha(packet_bytes) == "bc7530589a62e3c302f659c591f30a2a335d25e1bcd5aeb9a02129e03da10570"
    packet = json.loads(packet_bytes)
    expected_source = {item["path"]: item for item in packet["files"]}
    changed = git("diff", "--name-only", "--", "Source").decode().splitlines()
    assert sorted(changed) == sorted(expected_source), changed
    for path, item in expected_source.items():
        assert sha((root / path).read_bytes()) == item["sha256"], path
    assert git("diff", "--check") == b""

    manifest = {"base": BASE, "product": {"path": PRODUCT,
        "before_sha256": sha(original), "bytes": len(source), "sha256": sha(source)},
        "modules": [], "extractions": [], "fixtures": [],
        "scope": "original Core/P/Host commands plus verbatim original Session/SceneBindings methods; synthetic native State/manager/attachment collaborators; no App, UIKit, native/provider/device acceptance"}
    module_prefixes = ["Source/Otzaria/Actions", "Source/Otzaria/UIRouting", "Source/ChavrusaText/UIRoutingHost"]
    names = git("ls-files", *module_prefixes).decode().splitlines()
    for path in names:
        if "/Sources/" not in path and not path.endswith("/Package.swift"):
            continue
        actual, reference = (root / path).read_bytes(), git("show", f"{BASE}:{path}")
        component_path = "Source/ChavrusaText/UIRoutingHost/Sources/ChavrusaUIRoutingHost/NativeComponentRevealOwner.swift"
        if path == component_path:
            assert sha(reference) == "eacf05d1d8d2ec6599bc2f2b1f88c5478059a7cdc37befbfb6c7a7f32b0f4345"
            assert sha(actual) == expected_source[path]["sha256"]
        else:
            assert actual == reference, path
        manifest["modules"].append({"path": path, "bytes": len(actual), "sha256": sha(actual), "original_sha256": sha(reference), "changed": actual != reference,
                                    "git_blob": git("rev-parse", f"{BASE}:{path}").decode().strip()})
    fixtures = []
    for path, expected in ORIGINAL_FIXTURES.items():
        actual = (root / path).read_bytes()
        assert sha(actual) == expected and actual == git("show", f"{BASE}:{path}")
        fixtures.append(actual.decode())
        manifest["fixtures"].append({"path": path, "bytes": len(actual), "sha256": expected})
    chunks = {
        "actual_product_fence": segment(text, "// BEGIN ORIGINAL PUBLIC INVOCATION FENCE", "// END ORIGINAL PUBLIC INVOCATION FENCE"),
        "original_backend_fixture": segment(fixtures[0], "@MainActor final class NavigationTestBackend", "private final class CompletionTestClock"),
        "original_ports_driver_sink_fixtures": segment(fixtures[0], "struct NavigationTestPorts", "// Append unchanged"),
        "original_public_fixture_and_binding_host": segment(fixtures[1], "@MainActor final class PublicConsumerFixture"),
    }
    # Optional hook is generated only from the actual narrowly bound production
    # receiver; its source is retained in this attempt, never inferred from a
    # passing fixture. Candidate01 deliberately has no such hook and must expose
    # its real Core-reader deadline incompatibility.
    if "func bindCoreReader(_ reader: ActionOpenReaderCommand)" in text:
        receiver = segment(text, "    private func receiveReader(_ reader: ActionOpenReaderCommand)", "    func open(url: URL")
        assert "try scenes[pending.sceneID]?.driver.bindCoreReader(reader)" in receiver
        hook = "try wrapper.bindCoreReader(reader)"
        chunks["actual_receiver_source"] = receiver
    else:
        hook = "// Candidate01 has no original Core-delivered binding."
    generated = "import Foundation\nimport XCTest\nimport OtzariaActionCore\nimport OtzariaUIRouting\nimport ChavrusaUIRoutingHost\n\n"
    generated += "\n\n".join(value for key, value in chunks.items() if key != "actual_receiver_source")
    generated += "\n@MainActor private func bindOriginalDeliveredReader(_ wrapper: MaktabahNativePublicInvocationDriver, _ reader: ActionOpenReaderCommand) throws {\n    " + hook + "\n}\n"
    controls = (own / "SessionLiteralControls.swift.in").read_bytes()
    template = controls.decode()
    def exact_method(value, marker):
        assert value.count(marker) == 1, (marker, value.count(marker))
        begin = value.index(marker)
        finish = value.index("\n    }\n", begin) + len("\n    }\n")
        return value[begin:finish]
    integration = "Source/ChavrusaText/UIRoutingHost/Integration/"
    session_text = (root / (integration + "MaktabahNativeSceneSession.swift")).read_text()
    binding_text = (root / (integration + "MaktabahNativeSceneBindings.swift")).read_text()
    surface_text = (root / (integration + "MaktabahNativeSefariaSurfaceBinding.swift")).read_text()
    semantic_path = "Source/SefariaEmbedded/UI/SefariaEmbeddedSemanticNavigation.swift"
    semantic_bytes = (root / semantic_path).read_bytes()
    assert semantic_bytes == git("show", f"{BASE}:{semantic_path}")
    assert sha(semantic_bytes) == "cd342245b2d7983bff2e05ea6500d097543531e64a4a73d369ba696537f3bb83"
    inspector = segment(binding_text, "@MainActor final class MaktabahNativeInspectorBinding", "// END NATIVE INSPECTOR OWNER BINDING")
    exact = {
        "SEMANTIC_TARGET_ENUM": segment(semantic_bytes.decode(), "enum SefariaEmbeddedSemanticTarget", "/// Private native-to-JS handoff identity"),
        "SEMANTIC_TARGET_METHOD": exact_method(surface_text, "    static func semanticTarget(for destination: UIDestinationID)"),
        "ROOT_DESTINATION_ENUM": segment(binding_text, "@MainActor enum MaktabahNativeRootDestination", "/// Thin access to existing scene bindings."),
        "SESSION_SLOT": exact_method(session_text, "    private struct OriginalPublicEffect {"),
        "SESSION_RETAIN": exact_method(session_text, "    func retainOriginalPublicEffect(_ value: UISceneCommand,"),
        "SESSION_RELEASE": exact_method(session_text, "    func releaseOriginalPublicEffect(requestID: UUID) {"),
        "SESSION_BOUNDARY": exact_method(session_text, "    private func originalPublicEffectBoundary(for value: UISceneCommand,"),
        "PHONE_LITERAL_DEFAULT": exact_method(binding_text, "    func presentOriginalPhoneTOCReader(_ tab: iOSNavigationManager.ReaderTab,\n        tocQueryParent: MaktabahNativeTOCQueryParentPublication? = nil) throws {"),
        "PHONE_LITERAL_BOUNDARY": exact_method(binding_text, "    func presentOriginalPhoneTOCReader(_ tab: iOSNavigationManager.ReaderTab,\n        tocQueryParent: MaktabahNativeTOCQueryParentPublication? = nil,\n"),
        "SEARCH_LITERAL_DEFAULT": exact_method(binding_text, "    func presentOriginalSearchEntry(_ expected: MaktabahNativeSearchEntryParentTransition) throws {"),
        "SEARCH_LITERAL_BOUNDARY": exact_method(binding_text, "    func presentOriginalSearchEntry(_ expected: MaktabahNativeSearchEntryParentTransition,\n"),
        "BINDING_APPLY_DEFAULT": exact_method(binding_text, "    func apply(_ command: UISceneCommand, reservedTab: iOSNavigationManager.ReaderTab? = nil,\n               tocQueryParent: MaktabahNativeTOCQueryParentPublication? = nil) throws {"),
        "BINDING_APPLY_BOUNDARY": exact_method(binding_text, "    func apply(_ command: UISceneCommand, reservedTab: iOSNavigationManager.ReaderTab? = nil,\n               tocQueryParent: MaktabahNativeTOCQueryParentPublication? = nil,\n"),
        "INSPECTOR_DEFAULT": exact_method(inspector, "    func apply() throws {"),
        "INSPECTOR_BOUNDARY": exact_method(inspector, "    func apply(beforeOriginalEffect: (@MainActor () throws -> Void)?) throws {"),
    }
    for key, value in exact.items():
        assert template.count("@@" + key + "@@") == 1
        template = template.replace("@@" + key + "@@", value)
        chunks[key] = value
    assert not re.search(r"@@[A-Z_]+@@", template)
    generated += template
    manifest["semantic_source"] = {"path": semantic_path, "sha256": sha(semantic_bytes)}
    effect_api = "func bindOriginalEffects(_ command: UISceneCommand)" in text
    for name, value in chunks.items():
        data = value.encode()
        manifest["extractions"].append({"name": name, "bytes": len(data), "sha256": sha(data)})
    manifest["controls"] = {"bytes": len(controls), "sha256": sha(controls)}
    manifest["runner"] = {"bytes": pathlib.Path(__file__).stat().st_size, "sha256": sha(pathlib.Path(__file__).read_bytes())}

    # Independent integration structure checks; no synthetic App API declarations.
    old_open = segment(original.decode(), "    func open(public intent: PublicNavigationSpecV2, manager: iOSNavigationManager,\n", "    /// Stage 12")
    # The new overload may be inserted between the old method and its old next
    # documentation marker. Assert the original implementation itself verbatim.
    old_open_method = old_open[:old_open.index("\n    }\n") + len("\n    }\n")]
    assert text.count(old_open_method) == 1
    old_receiver = segment(original.decode(), "    private func receiveReader(_ reader: ActionOpenReaderCommand)", "    func open(url: URL")
    new_receiver = segment(text, "    private func receiveReader(_ reader: ActionOpenReaderCommand)", "    func open(url: URL")
    assert new_receiver.replace("        try scenes[pending.sceneID]?.driver.bindCoreReader(reader)\n", "") == old_receiver
    assert "private weak var original: (any NativeParentSelectionSceneDriver)?" in chunks["actual_product_fence"]
    assert "private weak var retained: MaktabahNativePublicInvocation?" in chunks["actual_product_fence"]
    assert "try orchestrator.register(driver)" in text
    assert "orchestrator.unregister(entry.driver); entry.driver.retire()" in text
    assert "publicInvocation: MaktabahNativePublicInvocation? = nil" in text
    assert "expectedSnapshot: invocation.snapshot" in text
    assert "until: invocation.deadlineUptimeNanoseconds, requestID: invocation.requestId" in text
    original_session = "Source/ChavrusaText/UIRoutingHost/Integration/MaktabahNativeSceneSession.swift"
    session = (root / original_session).read_bytes()
    assert sha(session) == expected_source[original_session]["sha256"]
    apply = segment(session.decode(), "    func apply(_ command: UISceneCommand) throws {", "    func waitUntilVisible(_ command: UISceneCommand)")
    assert "await " not in apply
    manifest["source_packet_sha256"] = sha(packet_bytes)
    manifest["source_packet_files"] = packet["files"]
    manifest["original_session"] = {"path": original_session, "sha256": sha(session), "apply_sha256": sha(apply.encode()), "apply_has_await": False}
    manifest["static_checks"] = "PASS: old public API exact, original receiver unchanged outside optional hook, weak driver/request, exact registration cleanup, original absolute caller budget, synchronous original apply"
    (attempt / "composition.swift").write_bytes(source)
    (attempt / "extracted-controls.swift").write_text(generated)
    (attempt / "source.diff").write_bytes(git("diff", "--", PRODUCT))
    write_json(attempt / "INPUTS.json", manifest)

    package = evidence / "control-workspace"
    test_dir = package / "Tests/PublicInvocationBoundaryControlsTests"
    test_dir.mkdir(parents=True, exist_ok=True)
    (test_dir / "Controls.swift").write_text(generated)
    package_source = '''// swift-tools-version: 6.0
import PackageDescription
let package = Package(name: "PublicInvocationBoundaryControls", dependencies: [
    .package(path: "ACTIONS"), .package(path: "ROUTING"), .package(path: "HOST")
], targets: [.testTarget(name: "PublicInvocationBoundaryControlsTests", dependencies: [
    .product(name: "OtzariaActionCore", package: "Actions"),
    .product(name: "OtzariaUIRouting", package: "UIRouting"),
    .product(name: "ChavrusaUIRoutingHost", package: "UIRoutingHost")
])], swiftLanguageModes: [.v6])
'''.replace("ACTIONS", str(root / module_prefixes[0])).replace("ROUTING", str(root / module_prefixes[1])).replace("HOST", str(root / module_prefixes[2]))
    (package / "Package.swift").write_text(package_source)
    (attempt / "Package.swift").write_text(package_source)
    env = dict(os.environ, PATH=str(SWIFT_ROOT) + ":" + os.environ.get("PATH", ""))
    if args.baseline:
        env["PUBLIC_INVOCATION_BASELINE"] = "1"
        assert args.filter == "PublicInvocationFenceTests.testSourceOrBackendPublishedInsideTerminalCoreReadCannotApply"
    else:
        env.pop("PUBLIC_INVOCATION_BASELINE", None)
    toolchain = subprocess.check_output([str(SWIFT_ROOT / "swift"), "--version"], env=env).decode()
    assert "6.4.3" in toolchain and "x86_64" in toolchain
    (attempt / "toolchain.txt").write_text(toolchain)
    command = [str(SWIFT_ROOT / "swift"), "test", "--package-path", str(package),
        "--scratch-path", str(evidence / "swift-build"), "--jobs", "2", "--filter", args.filter]
    if effect_api:
        command += ["-Xswiftc", "-DORIGINAL_PUBLIC_EFFECT_BOUNDARY", "-Xswiftc", "-DORIGINAL_COMPONENT_SOURCE_OBSERVATIONS"]
    started = {"started_utc": time.strftime("%Y-%m-%dT%H:%M:%SZ", time.gmtime()),
        "pid": os.getpid(), "baseline": args.baseline, "command": command,
        "inputs_sha256": sha((attempt / "INPUTS.json").read_bytes())}
    write_json(attempt / "STARTED.json", started)
    compilation = execute(command, attempt / "swift-test.log", package, env)
    raw = (attempt / "swift-test.log").read_text(errors="replace")
    cases = re.findall(r"Test Case '([^']+)' (passed|failed)", raw)
    result = {**started, "ended_utc": time.strftime("%Y-%m-%dT%H:%M:%SZ", time.gmtime()),
        "compilation_and_controls": compilation,
        "cases": [{"name": name, "status": status} for name, status in cases],
        "passed": sum(status == "passed" for _, status in cases), "failed": sum(status == "failed" for _, status in cases),
        "scope": manifest["scope"], "native": "NOT_RUN", "provider": "NOT_RUN", "App": "NOT_BUILT"}
    if args.baseline and compilation["exit"] != 0 and cases and "PRE_MUTATION_FENCE" in raw:
        result["status"] = "EXPECTED_RED"
    elif compilation["exit"] == 0 and cases:
        result["status"] = "PASS"
    else:
        result["status"] = "FAIL_RETAINED"
    write_json(attempt / "RESULT.json", result)
    print(json.dumps(result), flush=True)
    return 0 if result["status"] in ("EXPECTED_RED", "PASS") else 1


if __name__ == "__main__":
    sys.exit(main())
