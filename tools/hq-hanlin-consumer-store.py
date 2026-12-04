#!/usr/bin/env python3
"""Execute the complete app-owned conversation store with original SDK value contracts.
This is an actual filesystem/CAS proof, not app, provider, native UI or physical protection acceptance.
"""
from pathlib import Path
import argparse, datetime, hashlib, importlib.util, json, os, re, shutil, signal, subprocess, sys

ROOT = Path(__file__).resolve().parents[1]
parser = argparse.ArgumentParser()
parser.add_argument("--artifacts-dir", type=Path, required=True)
parser.add_argument("--sdk-sha", required=True)
parser.add_argument("--sdk-repo", type=Path, help="Existing checkout with exact original SDK commit")
parser.add_argument("--only-testing", action="append", help="Exact suite/method; default retains every declared test")
mode = parser.add_mutually_exclusive_group()
mode.add_argument("--catalog-binding", action="store_true",
                    help="Only the actual current-host binding and text-only projection lifecycle controls")
mode.add_argument("--turn-stop", action="store_true",
                  help="Only the production reusable Stop boundary against complete original SDK packages and original fixtures")
parser.add_argument("--legacy-consumer-stop", action="store_true",
                    help="Causal RED control: execute the prior consumer.cancel action, not a whole-app baseline")
parser.add_argument("--scratch-path", type=Path, help="Owned SwiftPM scratch directory")
parser.add_argument("--timeout-seconds", type=int, help="Whole SwiftPM timeout; 1200 for Stop, 300 for existing modes")
args = parser.parse_args()
if args.legacy_consumer_stop and not args.turn_stop:
    raise SystemExit("The legacy cancellation control requires --turn-stop")
if args.timeout_seconds is None:
    args.timeout_seconds = 1200 if args.turn_stop else 300
if args.timeout_seconds <= 0:
    raise SystemExit("A positive timeout is required")
if not re.fullmatch(r"[a-f0-9]{40}", args.sdk_sha):
    raise SystemExit("Exact SDK source SHA required")
sdk = args.sdk_repo or ROOT / "Vendor/HanlinSDK"
out = args.artifacts_dir.resolve()
out.mkdir(parents=True, exist_ok=True)
if any(out.iterdir()):
    raise SystemExit("Retain prior evidence; use an empty artifacts directory")
package = out / "package"
package.mkdir()
inputs = {}
def original(name, target):
    raw = subprocess.check_output(["git", "-C", str(sdk), "show", args.sdk_sha + ":" + name])
    target = package / target
    target.parent.mkdir(parents=True, exist_ok=True)
    target.write_bytes(raw)
    inputs[name] = {"source_commit": args.sdk_sha, "sha256": hashlib.sha256(raw).hexdigest(), "bytes": len(raw)}
watched_original = {}
watched_consumer = {}
source_members = {}
legacy_control = None
if args.turn_stop:
    for relative in ["Source/ChavrusaText/HanlinHostAdapter/OtzariaHanlinChatSession.swift",
                     "Tests/HQ/hanlin-consumer/OtzariaHanlinTurnStopTests.swift",
                     "tools/hq-hanlin-consumer-store.py", "Scripts/CI/verify-faithful-xctest.py"]:
        path = ROOT / relative
        watched_consumer[relative] = {"path": path, "sha256": hashlib.sha256(path.read_bytes()).hexdigest()}
    # Full original packages and their unchanged manifests own the dependency
    # graph. Only the downstream consumer declaration is extracted from iOS UI.
    scopes = ["Packages/HanlinAgentSDK", "Packages/HanlinPlatform"]
    assert subprocess.check_output(["git", "-C", str(sdk), "rev-parse", "HEAD"], text=True).strip() == args.sdk_sha
    assert not subprocess.check_output(["git", "-C", str(sdk), "status", "--porcelain", "--untracked-files=no", "--", *scopes], text=True).strip()
    records = subprocess.check_output(["git", "-C", str(sdk), "ls-tree", "-r", "-z", args.sdk_sha, "--", *scopes])
    for record in records.split(b"\0"):
        if not record:
            continue
        meta, name = record.decode().split("\t", 1)
        mode_bits, kind, oid = meta.split()
        assert kind == "blob" and mode_bits in ("100644", "100755"), name
        path = sdk / name
        assert path.is_file() and not path.is_symlink(), name
        raw = path.read_bytes()
        assert hashlib.sha1(b"blob " + str(len(raw)).encode() + b"\0" + raw).hexdigest() == oid, name
        source_members[name] = oid
        watched_original[name] = path
        inputs["HanlinSDK/" + name] = {"source_commit": args.sdk_sha, "git_blob": oid,
            "sha256": hashlib.sha256(raw).hexdigest(), "bytes": len(raw)}
    actual_members = sorted(path.relative_to(sdk).as_posix() for scope in scopes
        for path in (sdk / scope).rglob("*") if path.is_file() or path.is_symlink())
    assert actual_members == sorted(source_members), "Complete original package membership required"
    source = "Source/ChavrusaText/HanlinHostAdapter/OtzariaHanlinChatSession.swift"
    raw = (ROOT / source).read_bytes()
    start = raw.index(b"@MainActor\nfinal class OtzariaHanlinTurnStop {")
    end = raw.index(b"/// A bounded acceptance journal of original control flow.", start)
    declaration = raw[start:end]
    destination = package / "Sources/OtzariaHanlinConsumerStore/OtzariaHanlinTurnStop.swift"
    destination.parent.mkdir(parents=True, exist_ok=True)
    destination.write_bytes(b"import Foundation\nimport HanlinAgentCore\nimport HanlinHostContracts\n\n" + declaration)
    inputs[source] = {"sha256": hashlib.sha256(raw).hexdigest(), "bytes": len(raw),
        "compiled_declaration_start_byte": start, "compiled_declaration_end_byte": end,
        "compiled_declaration_sha256": hashlib.sha256(declaration).hexdigest(),
        "compiled_file_sha256": hashlib.sha256(destination.read_bytes()).hexdigest()}
    fixture = "Packages/HanlinAgentSDK/Tests/HanlinAgentCoreTests/AgentSessionTests.swift"
    original_fixture = (sdk / fixture).read_bytes()
    source = "Tests/HQ/hanlin-consumer/OtzariaHanlinTurnStopTests.swift"
    addition = (ROOT / source).read_bytes()
    inputs[source] = {"sha256": hashlib.sha256(addition).hexdigest(), "bytes": len(addition)}
    test_destination = package / "Tests/OtzariaHanlinConversationStoreTests/OtzariaHanlinTurnStopTests.swift"
    test_destination.parent.mkdir(parents=True, exist_ok=True)
    original_import = b"import HanlinSDKTestFixtures\n"
    fixture_import = b"import OtzariaOriginalHanlinTestFixtures\n"
    if original_fixture.count(original_import) != 1:
        raise RuntimeError("Expected exactly one original test-fixture import")
    adapted_fixture = original_fixture.replace(original_import, fixture_import)
    if adapted_fixture.replace(fixture_import, original_import) != original_fixture:
        raise RuntimeError("Test fixture import adaptation changed the original body")
    test_destination.write_bytes(adapted_fixture + b"\n\n" + addition)
    inputs["CompiledStopTests"] = {"original_fixture": fixture,
        "original_fixture_sha256": hashlib.sha256(original_fixture).hexdigest(),
        "fixture_import_adaptation": {"original": original_import.decode().strip(),
            "consumer": fixture_import.decode().strip(), "original_body_unchanged": True},
        "adapted_fixture_sha256": hashlib.sha256(adapted_fixture).hexdigest(),
        "compiled_file_sha256": hashlib.sha256(test_destination.read_bytes()).hexdigest()}
    # This is the original SDK's complete TEST fixture target, not a replacement
    # engine or SDK interface. Its production dependencies are genuine products.
    (package / "OriginalSDKFixtures").symlink_to((sdk / "Packages/HanlinAgentSDK/Tests/Fixtures").resolve(), target_is_directory=True)
    def swift_path(path):
        value = str(path.resolve())
        assert all(ord(c) >= 32 for c in value)
        return json.dumps(value, ensure_ascii=False)
    manifest = """// swift-tools-version: 6.2
import PackageDescription
let package = Package(name: "OtzariaHanlinStoreProof",
    platforms: [.macOS(.v26), .iOS("27.0")],
    dependencies: [
        .package(path: AGENT_PATH),
        .package(path: PLATFORM_PATH),
        .package(url: "https://github.com/davidpovarsky/swift-ai-sdk.git", revision: "abf0921c6e89e6521cc2b510ff11016b45a0ef08")
    ], targets: [
        .target(name: "OtzariaHanlinConsumerStore", dependencies: [
            .product(name: "HanlinAgentCore", package: "HanlinAgentSDK"),
            .product(name: "HanlinHostContracts", package: "HanlinAgentSDK")]),
        .target(name: "OtzariaOriginalHanlinTestFixtures", dependencies: [
            .product(name: "HanlinHostContracts", package: "HanlinAgentSDK")], path: "OriginalSDKFixtures"),
        .testTarget(name: "OtzariaHanlinConversationStoreTests", dependencies: [
            "OtzariaHanlinConsumerStore", "OtzariaOriginalHanlinTestFixtures",
            .product(name: "HanlinAgentCore", package: "HanlinAgentSDK"),
            .product(name: "HanlinHostContracts", package: "HanlinAgentSDK"),
            .product(name: "HanlinPersistenceAdapters", package: "HanlinAgentSDK"),
            .product(name: "HanlinPlatformContracts", package: "HanlinPlatform"),
            .product(name: "HanlinChatCore", package: "HanlinPlatform"),
            .product(name: "AISDKProvider", package: "swift-ai-sdk")])
    ], swiftLanguageModes: [.v6])
""".replace("AGENT_PATH", swift_path(sdk / "Packages/HanlinAgentSDK")).replace("PLATFORM_PATH", swift_path(sdk / "Packages/HanlinPlatform"))
    original_lock = (sdk / "Packages/HanlinAgentSDK/Package.resolved").read_bytes()
    (package / "Package.resolved").write_bytes(original_lock)
    inputs["OriginalAgentSDKLock"] = {"sha256": hashlib.sha256(original_lock).hexdigest(),
        "bytes": len(original_lock), "pins": json.loads(original_lock)["pins"]}
    if args.legacy_consumer_stop:
        preimage = subprocess.check_output(["git", "show",
            "82cd0544d2dfea5cb26fb9ee3fd29effe6e7b9e8:Source/ChavrusaText/HanlinHostAdapter/OtzariaHanlinChatSession.swift"], cwd=ROOT)
        start = preimage.index(b"    func stop() {\n")
        end = preimage.index(b"\n    }", start) + len(b"\n    }")
        old_stop = preimage[start:end]
        assert old_stop == b"    func stop() {\n        operation?.cancel()\n        sourceNavigation?.cancel()\n        assistantHost?.finishRequest()\n        assistantConsent.revoke()\n    }"
        (out / "legacy-stop-source.swift").write_bytes(old_stop + b"\n")
        legacy_control = {"source_commit": "82cd0544d2dfea5cb26fb9ee3fd29effe6e7b9e8",
            "source_sha256": hashlib.sha256(preimage).hexdigest(),
            "method_sha256": hashlib.sha256(old_stop).hexdigest(),
            "executed_action": "consumer.cancel()", "whole_consumer_compiled": False}
else:
    for module, prefix in [
        ("HanlinPlatformContracts", "Packages/HanlinPlatform/Sources/HanlinPlatformContracts"),
        ("HanlinHostContracts", "Packages/HanlinAgentSDK/Sources/HanlinHostContracts"),
        ("HanlinPresentationKit", "Packages/HanlinPresentationSDK/Sources/HanlinPresentationKit"),
    ]:
        paths = subprocess.check_output(["git", "-C", str(sdk), "ls-tree", "-r", "--name-only",
            args.sdk_sha, "--", prefix], text=True).splitlines()
        assert paths, prefix
        for name in paths:
            original(name, "Sources/" + module + "/" + name[len(prefix) + 1:])
    # The complete unchanged original message DTO is the only ChatCore type used by
    # this pure persistence owner. No provider/engine API is synthesized or executed.
    # Actual SDK product linkage is separately checked by the original iOS app build.
    original("Packages/HanlinPlatform/Sources/HanlinChatCore/HanlinChatMessage.swift",
             "Sources/HanlinChatCore/HanlinChatMessage.swift")
    for source, target in [
        ("Source/ChavrusaText/HanlinHostAdapter/OtzariaHanlinConversationStore.swift",
         "Sources/OtzariaHanlinConsumerStore/OtzariaHanlinConversationStore.swift"),
        ("Tests/HQ/hanlin-consumer/OtzariaHanlinConversationStoreTests.swift",
         "Tests/OtzariaHanlinConversationStoreTests/OtzariaHanlinConversationStoreTests.swift"),
    ]:
        raw = (ROOT / source).read_bytes()
        destination = package / target
        destination.parent.mkdir(parents=True, exist_ok=True)
        destination.write_bytes(raw)
        inputs[source] = {"sha256": hashlib.sha256(raw).hexdigest(), "bytes": len(raw)}
    if args.catalog_binding:
        # Compile the complete production declarations byte-for-byte. Only their three
        # original imports are repeated; no SDK interfaces or engine bodies are
        # fabricated. The surrounding iOS UI/engine remains a separate app gate.
        source = "Source/ChavrusaText/HanlinHostAdapter/OtzariaHanlinChatSession.swift"
        raw = (ROOT / source).read_bytes()
        start = raw.index(b"@MainActor\nfinal class OtzariaHanlinCatalogHostBinding {")
        end = raw.index(b"/// One immutable request from explicit native input.", start)
        declaration = raw[start:end]
        destination = package / "Sources/OtzariaHanlinConsumerStore/OtzariaHanlinCatalogHostBinding.swift"
        destination.write_bytes(b"import Foundation\nimport HanlinHostContracts\nimport HanlinPlatformContracts\n\n" + declaration)
        inputs[source] = {"sha256": hashlib.sha256(raw).hexdigest(), "bytes": len(raw),
            "compiled_declaration_start_byte": start, "compiled_declaration_end_byte": end,
            "compiled_declaration_sha256": hashlib.sha256(declaration).hexdigest(),
            "compiled_file_sha256": hashlib.sha256(destination.read_bytes()).hexdigest()}
        source = "Tests/HQ/hanlin-consumer/OtzariaHanlinCatalogHostBindingTests.swift"
        raw = (ROOT / source).read_bytes()
        (package / "Tests/OtzariaHanlinConversationStoreTests/OtzariaHanlinCatalogHostBindingTests.swift").write_bytes(raw)
        inputs[source] = {"sha256": hashlib.sha256(raw).hexdigest(), "bytes": len(raw)}
    manifest = """// swift-tools-version: 6.2
    import PackageDescription
    let package = Package(name: "OtzariaHanlinStoreProof",
        platforms: [.macOS(.v26), .iOS("27.0")], targets: [
            .target(name: "HanlinPlatformContracts", resources: [.process("Resources")]),
            .target(name: "HanlinHostContracts", dependencies: ["HanlinPlatformContracts"]),
            .target(name: "HanlinPresentationKit", dependencies: ["HanlinPlatformContracts"]),
            .target(name: "HanlinChatCore"),
            .target(name: "OtzariaHanlinConsumerStore", dependencies:
                ["HanlinHostContracts", "HanlinPlatformContracts", "HanlinPresentationKit", "HanlinChatCore"]),
            .testTarget(name: "OtzariaHanlinConversationStoreTests", dependencies:
                ["OtzariaHanlinConsumerStore", "HanlinHostContracts", "HanlinPlatformContracts", "HanlinPresentationKit", "HanlinChatCore"])
        ], swiftLanguageModes: [.v6])
    """
(package / "Package.swift").write_text(manifest, encoding="utf-8", newline="\n")
(out / "inputs.json").write_text(json.dumps(inputs, indent=2) + "\n", encoding="utf-8", newline="\n")
suite = "OtzariaHanlinTurnStopTests" if args.turn_stop else "OtzariaHanlinCatalogHostBindingTests" if args.catalog_binding else "OtzariaHanlinConversationStoreTests"
selections = args.only_testing or [suite]
if args.legacy_consumer_stop and selections != [suite + "/testStopPreservesUUIDAndRejectsLateOldStream"]:
    raise SystemExit("The legacy RED control runs only its one causal method")
if args.only_testing and any(not re.fullmatch(re.escape(suite) + r"/test[A-Za-z0-9_]+", x) for x in selections):
    raise SystemExit("Exact declared component test methods required")
command = [shutil.which("swift"), "test", "--scratch-path", str(args.scratch_path or ROOT / "build/hcs"),
           "-j", "1", "-Xswiftc", "-strict-concurrency=complete"]
if args.turn_stop:
    command += ["--disable-automatic-resolution"]
if args.only_testing:
    command += ["--filter", suite + "/(" + "|".join(
        selection.split("/", 1)[1] for selection in selections) + ")"]
elif args.catalog_binding or args.turn_stop:
    command += ["--filter", suite]
run_env = dict(os.environ)
if args.legacy_consumer_stop:
    run_env["OTZARIA_HANLIN_LEGACY_STOP"] = "1"
else:
    run_env.pop("OTZARIA_HANLIN_LEGACY_STOP", None)
with (out / "swift-test.log").open("w", encoding="utf-8") as log:
    process = subprocess.Popen(command, cwd=package, stdin=subprocess.DEVNULL, stdout=log, stderr=subprocess.STDOUT, env=run_env,
        start_new_session=args.turn_stop and os.name != "nt")
    try:
        code = process.wait(timeout=args.timeout_seconds)
    except subprocess.TimeoutExpired:
        if os.name == "nt":
            subprocess.run(["taskkill", "/PID", str(process.pid), "/T", "/F"], capture_output=True)
        elif args.turn_stop:
            os.killpg(process.pid, signal.SIGTERM)
            try: process.wait(timeout=5)
            except subprocess.TimeoutExpired: os.killpg(process.pid, signal.SIGKILL)
        else:
            process.kill()
        process.wait()
        code = 124
log = (out / "swift-test.log").read_text(encoding="utf-8", errors="replace")
fixture = ROOT / "Tests/HQ/hanlin-consumer/OtzariaHanlinConversationStoreTests.swift"
# Reuse the original strict XCTest verifier: actual Swift declarations plus
# Objective-C Apple and dotted portable XCTest names, with no failed/missing case.
verifier_path = ROOT / "Scripts/CI/verify-faithful-xctest.py"
spec = importlib.util.spec_from_file_location("hanlin_store_xctest_verifier", verifier_path)
verifier = importlib.util.module_from_spec(spec)
spec.loader.exec_module(verifier)
verification = verifier.verify(log, selections, source_directory=fixture.parent)
expected = sorted({name for row in verification["suites"] for name in row.get("expected", [])})
passed = sorted({name for row in verification["suites"] for name in row.get("passed", [])})
original_source_unchanged = True
if args.turn_stop:
    after_members = sorted(path.relative_to(sdk).as_posix() for scope in scopes
        for path in (sdk / scope).rglob("*") if path.is_file() or path.is_symlink())
    original_source_unchanged = after_members == sorted(source_members) and all(
        hashlib.sha256(path.read_bytes()).hexdigest() == inputs["HanlinSDK/" + name]["sha256"]
        for name, path in watched_original.items())
    consumer_source_unchanged = all(hashlib.sha256(row["path"].read_bytes()).hexdigest() == row["sha256"]
        for row in watched_consumer.values())
    resolved_path = package / "Package.resolved"
    original_pins_preserved = resolved_path.is_file() and json.loads(resolved_path.read_bytes())["pins"] == inputs["OriginalAgentSDKLock"]["pins"]
    original_source_unchanged = original_source_unchanged and consumer_source_unchanged and original_pins_preserved
    (out / "source-after.json").write_text(json.dumps({"membership_unchanged": after_members == sorted(source_members),
        "all_source_bytes_unchanged": original_source_unchanged, "original_file_count": len(source_members),
        "consumer_source_unchanged": consumer_source_unchanged,
        "original_pins_preserved": original_pins_preserved,
        "consumer_inputs": {name: row["sha256"] for name, row in watched_consumer.items()}}, indent=2) + "\n")
    for name in ["Package.resolved", ".swiftpm/configuration/mirrors.json"]:
        if (package / name).is_file():
            shutil.copyfile(package / name, out / ("actual-" + Path(name).name))
process_exit_code = code
if not original_source_unchanged:
    code = code or 1
if not expected or verification["status"] != "EXECUTED_PASS":
    code = code or 1
report = {
    "observed_at": datetime.datetime.now(datetime.timezone.utc).isoformat(),
    "status": (("PASS_ACTUAL_ORIGINAL_TURN_STOP" if args.turn_stop else "PASS_ACTUAL_CATALOG_HOST_BINDING_CONTROLS" if args.catalog_binding
                else "PASS_ACTUAL_SCOPED_FILESYSTEM_STORE") if code == 0 else "FAIL"),
    "exit_code": code, "source_sha": subprocess.check_output(["git", "rev-parse", "HEAD"], cwd=ROOT, text=True).strip(),
    "working_source_hashes": inputs, "sdk_sha": args.sdk_sha, "command": command,
    "passed": passed, "expected": expected, "selections": selections, "warnings": log.count("warning:"),
    "swift_process_exit_code": process_exit_code, "test_verification": verification,
    "xctest_verifier_sha256": hashlib.sha256(verifier_path.read_bytes()).hexdigest(),
    "swift_log_sha256": hashlib.sha256((out / "swift-test.log").read_bytes()).hexdigest(),
    "native_ui_executed": 0, "physical_protection_verified": False,
    "provider_executed": args.turn_stop and any(suite.get("passed") or suite.get("failed")
        for suite in verification.get("suites", [])),
    "provider_scope": "Original SDK test provider fixtures only; no network/model service" if args.turn_stop else "None",
    "original_source_unchanged": original_source_unchanged, "legacy_stop_control": legacy_control,
    "boundary": ("Complete downstream reusable Stop declaration with full unchanged original AgentSDK/Platform packages and original provider/host/store fixtures. Actual cancellation, native-worker test barrier and canonical receipt behavior only. Legacy RED executes the exact prior consumer cancellation action, not the whole iOS owner. No UIKit, UI navigation, remote provider, unified SDK ABI or full-app typecheck proof."
                 if args.turn_stop else "Complete production current-host callback binding and text-only host projection with original HanlinHostSession/namespace DTOs and actual cancellation/revocation/handoff controls. No original model/provider engine, Keychain, SwiftData catalog, UIKit or whole-app typecheck proof."
                 if args.catalog_binding else "Complete app store with actual Foundation files, independent host/SDK CAS, scoped lease rejection and platform filesystem write failure. Complete original SDK contract/presentation modules and unchanged message DTO; no engine/provider, UIKit scene, native navigation or physical protection proof.")
}
(out / "RESULT.json").write_text(json.dumps(report, indent=2) + "\n", encoding="utf-8", newline="\n")
print(json.dumps({k: v for k, v in report.items() if k != "working_source_hashes"}))
if code:
    print(log[-16000:])
raise SystemExit(code)
