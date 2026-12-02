"""Qualify the original Hanlin host adapter through its existing component harness.
Legacy mode preserves the frozen contracts/dispatcher cohort. --shared-torah uses
FULL original HanlinSDK products, original ActionCore and one exact Kit dependency;
only the three new shared-domain methods run. No app, model or device claim.
"""
from pathlib import Path
import argparse, subprocess, hashlib, json, shutil, sys, re, os, signal
p = argparse.ArgumentParser()
p.add_argument("--hanlin-repo", type=Path, required=True)
p.add_argument("--hanlin-sha", help="Exact SDK checkout revision; shared mode defaults to the audited full root")
p.add_argument("--shared-torah", action="store_true", help="Use full original SDK products and run only the three new shared-Torah host tests")
p.add_argument("--scratch-path", type=Path, help="SwiftPM build directory; shared mode defaults to artifacts/swiftpm-shared-torah")
p.add_argument("--timeout-seconds", type=int, help="Whole SwiftPM command deadline; 1200 shared / 240 legacy")
p.add_argument("--artifacts-dir", type=Path, required=True)
p.add_argument("--test-prefix", help="Execute only declarations with this exact method prefix; default retains the full suite")
a = p.parse_args()
shared_sdk_sha = "f74bf45fc848674b0c647d832364959ed4bff66f"
kit_sha = "968893c1eb902b7a78e227cb6df9aa26980f96f2"
shared_tests = sorted([
    "testSharedTorahUsesOriginalDispatcherCoreAndSingleReader",
    "testSharedTorahDoesNotInferBookConsentOrAcceptForeignReference",
    "testSharedTorahRetirementJoinsOriginalLateReaderAndKeepsAdapterHistory",
])
a.hanlin_sha = a.hanlin_sha or (shared_sdk_sha if a.shared_torah else "e00498e33f106cc43be0476ffa2e09329c8ca300")
if a.shared_torah:
    assert a.test_prefix in (None, "testSharedTorah"), "Shared mode qualifies only its three new methods"
    a.test_prefix = "testSharedTorah"
if a.timeout_seconds is None:
    a.timeout_seconds = 1200 if a.shared_torah else 240
assert a.timeout_seconds > 0, "A positive command deadline is required"
if a.test_prefix is not None:
    assert re.fullmatch(r"test[A-Za-z0-9_]+", a.test_prefix), "Invalid focused method prefix"
repo = Path(__file__).resolve().parents[1]
out = a.artifacts_dir.resolve(); out.mkdir(parents=True, exist_ok=True)
build = out / ("package-shared-torah" if a.shared_torah else "package"); build.mkdir(exist_ok=True)
inputs = {}
watched = {}
source_links = {}
sdk_repo = a.hanlin_repo.resolve()
def put(relative, raw, provenance):
    path = build / relative; path.parent.mkdir(parents=True, exist_ok=True)
    if not path.exists() or path.read_bytes() != raw: path.write_bytes(raw)
    inputs[relative] = dict(sha256=hashlib.sha256(raw).hexdigest(), bytes=len(raw), source=provenance)
def watch(path, key, provenance):
    raw = path.read_bytes()
    inputs[key] = dict(sha256=hashlib.sha256(raw).hexdigest(), bytes=len(raw), source=provenance)
    watched[key] = path

def source_link(relative, source):
    path = build / relative
    path.parent.mkdir(parents=True, exist_ok=True)
    source = source.resolve(strict=True)
    if path.exists() or path.is_symlink():
        assert path.is_symlink() and path.resolve() == source, "Refuse to replace another harness input: " + str(path)
    else:
        path.symlink_to(source)
    source_links[relative] = source
    watch(path, relative, str(source.relative_to(repo)))

def sdk_git(*args):
    return subprocess.check_output(["git", "-C", str(sdk_repo), *args], text=True).strip()

def file_inventory(root, scopes):
    names = set()
    for relative in scopes:
        path = root / relative
        candidates = [path] if path.is_file() or path.is_symlink() else path.rglob("*")
        for candidate in candidates:
            # Include ignored and untracked inputs too: SwiftPM discovers
            # target sources/resources independently of Git's ignore rules.
            if candidate.is_file() or candidate.is_symlink():
                names.add(candidate.relative_to(root).as_posix())
    return sorted(names)

def validate_sdk_checkout():
    assert sdk_git("rev-parse", "HEAD") == a.hanlin_sha, "Full SDK checkout must match the declared immutable revision"
    assert not sdk_git("status", "--porcelain", "--untracked-files=no"), "Full SDK checkout has tracked changes"
    original_manifest = subprocess.check_output(["git", "-C", str(sdk_repo), "show", a.hanlin_sha + ":Package.swift"])
    assert (sdk_repo / "Package.swift").read_bytes() == original_manifest, "Use the original root manifest without reshaping its graph"

if a.shared_torah:
    validate_sdk_checkout()
    # Use the real root products. Record their complete in-repository source and
    # resource closure; third-party packages remain SwiftPM dependencies and are
    # recorded in the actual resulting Package.resolved, never copied here.
    sdk_scope = [
        "Package.swift", "docs/agent-sdk/unified-package-manifest.json",
        "Packages/HanlinTorahTools/Sources/HanlinTorahTools",
        "Packages/HanlinAgentSDK/Sources/HanlinHostContracts",
        "Packages/HanlinAgentSDK/Sources/HanlinAgentCore",
        "Packages/HanlinAgentSDK/Vendor/Swift-JSON/Sources",
        "Packages/HanlinPlatform/Sources/HanlinPlatformContracts",
        "Packages/HanlinPlatform/Sources/HanlinChatCore",
    ]
    sdk_names = sdk_git("ls-tree", "-r", "--name-only", a.hanlin_sha, "--", *sdk_scope).splitlines()
    assert sdk_names, "Original SDK product sources are absent"
    sdk_inventory = file_inventory(sdk_repo, sdk_scope)
    assert sdk_inventory == sorted(sdk_names), "SDK source/resource inventory differs from the original revision"
    for name in sdk_names:
        path = sdk_repo / name
        assert path.is_file(), "Materialize the actual original SDK input: " + name
        watch(path, "HanlinSDK/" + name, a.hanlin_sha + ":" + name)
    core = repo / "Source/Otzaria/Actions"
    core_inventory = file_inventory(core, ["Sources"])
    watch(core / "Package.swift", "OtzariaActionCore/Package.swift", "Source/Otzaria/Actions/Package.swift")
    for path in sorted((core / "Sources").rglob("*")):
        assert not (path.is_symlink() and path.is_dir()), "Core source directory symlink requires explicit provenance"
        if path.is_file():
            watch(path, "OtzariaActionCore/" + path.relative_to(core).as_posix(), str(path.relative_to(repo)))
    for name in ("OtzariaHanlinHostAdapter.swift", "OtzariaHanlinTorahInstallation.swift"):
        source_link("Sources/OtzariaHanlinHostAdapter/" + name,
                    repo / "Source/ChavrusaText/HanlinHostAdapter" / name)
    source_link("Tests/OtzariaHanlinHostAdapterTests/AdapterTests.swift",
                repo / "Tests/HQ/hanlin-host/OtzariaHanlinHostAdapterTests.swift")
    # JSON's quoted Unicode strings are valid Swift literals for these filesystem
    # paths. Reject controls rather than emitting unsupported escape spellings.
    def swift_path(path):
        value = str(path)
        assert all(ord(c) >= 32 for c in value), "Control characters in dependency path"
        return json.dumps(value, ensure_ascii=False)
    manifest = """// swift-tools-version: 6.2
import PackageDescription
let package = Package(
    name: "HanlinHostCheck",
    platforms: [.iOS("27.0"), .macOS(.v26)],
    dependencies: [
        .package(name: "HanlinSDK", path: SDK_PATH),
        .package(name: "OtzariaActionCore", path: CORE_PATH),
        .package(url: "https://github.com/davidpovarsky/TorahInspectorKit.git", revision: "KIT_SHA")
    ],
    targets: [
        .target(name: "OtzariaHanlinHostAdapter", dependencies: [
            .product(name: "HanlinHostContracts", package: "HanlinSDK"),
            .product(name: "HanlinPlatformContracts", package: "HanlinSDK"),
            .product(name: "HanlinTorahTools", package: "HanlinSDK"),
            .product(name: "TorahInspectorCore", package: "TorahInspectorKit"),
            .product(name: "OtzariaActionCore", package: "OtzariaActionCore")
        ], sources: ["OtzariaHanlinHostAdapter.swift", "OtzariaHanlinTorahInstallation.swift"]),
        .testTarget(name: "OtzariaHanlinHostAdapterTests", dependencies: [
            "OtzariaHanlinHostAdapter",
            .product(name: "HanlinAgentCore", package: "HanlinSDK"),
            .product(name: "HanlinHostContracts", package: "HanlinSDK"),
            .product(name: "HanlinPlatformContracts", package: "HanlinSDK"),
            .product(name: "TorahInspectorCore", package: "TorahInspectorKit"),
            .product(name: "OtzariaActionCore", package: "OtzariaActionCore")
        ], sources: ["AdapterTests.swift"])
    ],
    swiftLanguageModes: [.v6]
)
""".replace("SDK_PATH", swift_path(sdk_repo)).replace("CORE_PATH", swift_path(core)).replace("KIT_SHA", kit_sha)
else:
    for module, source in [
        ("HanlinPlatformContracts", "Packages/HanlinPlatform/Sources/HanlinPlatformContracts"),
        ("HanlinHostContracts", "Packages/HanlinAgentSDK/Sources/HanlinHostContracts")]:
        names = subprocess.check_output(["git", "-C", str(a.hanlin_repo), "ls-tree", "-r", "--name-only", a.hanlin_sha, "--", source], text=True).splitlines()
        assert names, source
        for name in names:
            raw = subprocess.check_output(["git", "-C", str(a.hanlin_repo), "show", a.hanlin_sha + ":" + name])
            put("Sources/" + module + "/" + name[len(source)+1:], raw, a.hanlin_sha + ":" + name)
    dispatcher_source = "Packages/HanlinAgentSDK/Sources/HanlinAgentCore/HanlinHostDispatcher.swift"
    put("Sources/HanlinAgentCore/HanlinHostDispatcher.swift",
        subprocess.check_output(["git", "-C", str(a.hanlin_repo), "show", a.hanlin_sha + ":" + dispatcher_source]),
        a.hanlin_sha + ":" + dispatcher_source)
    for module, source in [
        ("OtzariaActionCore", repo / "Source/Otzaria/Actions/Sources/OtzariaActionCore"),
        ("OtzariaHanlinHostAdapter", repo / "Source/ChavrusaText/HanlinHostAdapter")]:
        for path in sorted(source.rglob("*")):
            # This component target is the actual thin transport. The sibling
            # original ChatUI/store consumers have their own dependency graph/tests.
            if module == "OtzariaHanlinHostAdapter" and path.name != "OtzariaHanlinHostAdapter.swift":
                continue
            if path.is_file() and (path.suffix in [".swift", ".json"]):
                put("Sources/" + module + "/" + path.relative_to(source).as_posix(), path.read_bytes(), str(path.relative_to(repo)))
    test = repo / "Tests/HQ/hanlin-host/OtzariaHanlinHostAdapterTests.swift"
    put("Tests/OtzariaHanlinHostAdapterTests/AdapterTests.swift", test.read_bytes(), str(test.relative_to(repo)))
    manifest = """// swift-tools-version: 6.2
import PackageDescription
let package = Package(name: "HanlinHostCheck", platforms: [.iOS("27.0"), .macOS(.v26)], targets: [
    .target(name: "HanlinPlatformContracts", resources: [.process("Resources")]),
    .target(name: "HanlinHostContracts", dependencies: ["HanlinPlatformContracts"]),
    .target(name: "HanlinAgentCore", dependencies: ["HanlinHostContracts", "HanlinPlatformContracts"]),
    .target(name: "OtzariaActionCore", resources: [.process("Resources")]),
    .target(name: "OtzariaHanlinHostAdapter", dependencies: ["HanlinHostContracts", "HanlinPlatformContracts", "OtzariaActionCore"]),
    .testTarget(name: "OtzariaHanlinHostAdapterTests", dependencies: ["HanlinAgentCore", "OtzariaHanlinHostAdapter", "HanlinHostContracts", "HanlinPlatformContracts", "OtzariaActionCore"])
], swiftLanguageModes: [.v6])
"""
if not (build / "Package.swift").exists() or (build / "Package.swift").read_bytes() != manifest.encode():
    (build / "Package.swift").write_bytes(manifest.encode())
if a.shared_torah:
    watch(build / "Package.swift", "Harness/Package.swift", "Generated product-only harness manifest")
    (out / "input-inventories.json").write_text(json.dumps({
        "HanlinSDK": sdk_inventory, "OtzariaActionCore/Sources": core_inventory
    }, indent=2) + "\n", encoding="utf-8")
expected_tests = sorted(set(re.findall(r"func (test[A-Za-z0-9_]+)\(", (build / "Tests/OtzariaHanlinHostAdapterTests/AdapterTests.swift").read_text(encoding="utf-8"))))
if a.test_prefix:
    expected_tests = [name for name in expected_tests if name.startswith(a.test_prefix)]
if a.shared_torah:
    assert expected_tests == shared_tests, "The shared cohort must remain exactly the three reviewed declarations"
(out / "inputs.json").write_text(json.dumps(inputs, indent=2) + "\n", encoding="utf-8")
scratch = (a.scratch_path or (out / "swiftpm-shared-torah" if a.shared_torah else repo / "build/hh")).resolve()
command = ["swift", "test", "--scratch-path", str(scratch), "-j", "1", "-Xswiftc", "-strict-concurrency=complete"]
if a.test_prefix:
    command.extend(["--filter", "OtzariaHanlinHostAdapterTests/" + a.test_prefix])
with (out / "swift-test.log").open("w", encoding="utf-8") as log:
    process = subprocess.Popen(command, cwd=build, stdin=subprocess.DEVNULL, stdout=log, stderr=subprocess.STDOUT, start_new_session=(os.name == "posix"))
    try:
        exit_code = process.wait(timeout=a.timeout_seconds)
    except subprocess.TimeoutExpired:
        if sys.platform == "win32":
            subprocess.run(["taskkill", "/PID", str(process.pid), "/T", "/F"], capture_output=True)
        elif os.name == "posix":
            try:
                os.killpg(process.pid, signal.SIGKILL)
            except ProcessLookupError:
                pass
        else:
            process.kill()
        process.wait()
        exit_code = 124
r = subprocess.CompletedProcess(command, exit_code)
log_text = (out / "swift-test.log").read_text(encoding="utf-8", errors="replace")
passed_tests = sorted(set(re.findall(
    r"Test Case '.*OtzariaHanlinHostAdapterTests[ .](test[A-Za-z0-9_]+)[\]'].*passed", log_text)))
changed_inputs = []
qualification_errors = []
resolved_pins = []
resolved_sha256 = None
if a.shared_torah:
    if file_inventory(sdk_repo, sdk_scope) != sdk_inventory:
        changed_inputs.append("HanlinSDK/source-resource-inventory")
    if file_inventory(core, ["Sources"]) != core_inventory:
        changed_inputs.append("OtzariaActionCore/source-resource-inventory")
    for key, path in watched.items():
        try:
            actual = hashlib.sha256(path.read_bytes()).hexdigest()
        except OSError:
            actual = None
        if actual != inputs[key]["sha256"]:
            changed_inputs.append(key)
    for relative, source in source_links.items():
        path = build / relative
        if not path.is_symlink() or path.resolve() != source:
            changed_inputs.append("source-link:" + relative)
    try:
        validate_sdk_checkout()
    except (AssertionError, subprocess.CalledProcessError) as error:
        qualification_errors.append("HanlinSDK/checkout: " + str(error))
    resolved = build / "Package.resolved"
    if resolved.is_file():
        raw = resolved.read_bytes()
        resolved_sha256 = hashlib.sha256(raw).hexdigest()
        (out / "Package.resolved").write_bytes(raw)
        resolved_pins = json.loads(raw).get("pins", [])
    kit_pins = [pin for pin in resolved_pins if pin.get("identity", "").lower() == "torahinspectorkit"]
    if len(kit_pins) != 1 or kit_pins[0].get("state", {}).get("revision") != kit_sha:
        qualification_errors.append("TorahInspectorKit/exact-resolved-revision")
if r.returncode == 0 and (not expected_tests or passed_tests != expected_tests or changed_inputs or qualification_errors):
    r = subprocess.CompletedProcess(command, 1)
report = dict(mode="shared-torah-full-root" if a.shared_torah else "legacy-contracts", test_prefix=a.test_prefix, expected_tests=expected_tests, passed_tests=passed_tests, warnings=log_text.count("warning:"),
status="PASS" if r.returncode == 0 else "FAIL", exit_code=r.returncode,
    hanlin_sha=a.hanlin_sha, adapter_sha256=inputs["Sources/OtzariaHanlinHostAdapter/OtzariaHanlinHostAdapter.swift"]["sha256"],
    inputs=len(inputs), changed_inputs=changed_inputs, qualification_errors=qualification_errors,
    resolved_pins=resolved_pins, resolved_sha256=resolved_sha256,
    timeout_seconds=a.timeout_seconds, inputs_unchanged=not changed_inputs if a.shared_torah else None,
    inputs_scope="Actual SDK product source/resources, original Core package, actual host/test symlinks and generated harness" if a.shared_torah else "Legacy copied source",
    command=command, boundary=("Full original root HanlinSDK products + unchanged original ActionCore package + actual host/installation; original dispatcher and explicit backend/authority/native-receipt fixtures. Only three new shared-domain methods. No model call, app, installed corpus, native UI or device acceptance." if a.shared_torah else "Actual frozen SDK Contracts + complete original HostDispatcher + actual ActionCore + actual adapter; explicit backend/authority/native-receipt doubles. No AgentSession, app, provider, native UI or device acceptance."))
(out / "result.json").write_text(json.dumps(report, indent=2) + "\n", encoding="utf-8")
print(json.dumps(report)); print((out / "swift-test.log").read_text(encoding="utf-8", errors="replace")[-14000:])
raise SystemExit(r.returncode)
