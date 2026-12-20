"""Qualify the original Hanlin host adapter through its existing component harness.
Legacy mode preserves the frozen contracts/dispatcher cohort. --shared-torah uses
FULL original HanlinSDK products, original ActionCore and one exact Kit dependency;
only the three new shared-domain methods run. --current-reader uses the complete
original nested SDK packages and the two current reader methods. No app, model,
unified-root product ABI or device claim.
"""
from pathlib import Path
import argparse, subprocess, hashlib, json, shutil, sys, re, os, signal, importlib.util
p = argparse.ArgumentParser()
p.add_argument("--hanlin-repo", type=Path, required=True)
p.add_argument("--hanlin-sha", help="Exact SDK checkout revision; shared mode defaults to the audited full root")
mode = p.add_mutually_exclusive_group()
mode.add_argument("--shared-torah", action="store_true", help="Use full original SDK products and run only the three new shared-Torah host tests")
mode.add_argument("--current-reader", action="store_true", help="Qualify the two current reader methods with complete original SDK73ff nested packages, Kitfc4 and ActionCore40")
mode.add_argument("--continuous-host", action="store_true", help="Exercise one authorized session beyond 256 calls on the pinned app SDK and ActionCore")
p.add_argument("--scratch-path", type=Path, help="SwiftPM build directory; shared mode defaults to artifacts/swiftpm-shared-torah")
p.add_argument("--timeout-seconds", type=int, help="Whole SwiftPM command deadline; 1200 shared / 240 legacy")
p.add_argument("--artifacts-dir", type=Path, required=True)
p.add_argument("--test-prefix", help="Execute only declarations with this exact method prefix; default retains the full suite")
a = p.parse_args()
shared_sdk_sha = "f74bf45fc848674b0c647d832364959ed4bff66f"
kit_sha = "968893c1eb902b7a78e227cb6df9aa26980f96f2"
reader_sdk_sha = "73ff7415a09fa4884ac7dc7447e9a76a6b5c8548"
reader_kit_sha = "fc4b0aca347e6ad9f9172231b3f06d0fba184fea"
reader_core_tree = "eb902fc55fc7e5b7529716dda81897a4c7b9e7ec"
reader_packages = ["Packages/HanlinAgentSDK", "Packages/HanlinPlatform", "Packages/HanlinTorahTools"]
reader_tests = sorted([
    "testCurrentWorkReaderExecutesAllSixOriginalCorePorts",
    "testCurrentWorkReaderGrantPreservesRiskAndExactOriginalScope",
])
shared_tests = sorted([
    "testSharedTorahUsesOriginalDispatcherCoreAndSingleReader",
    "testSharedTorahDoesNotInferBookConsentOrAcceptForeignReference",
    "testSharedTorahRetirementJoinsOriginalLateReaderAndKeepsAdapterHistory",
])
if a.continuous_host:
    # Reuse the existing complete nested products and strict checkout/XCTest
    # verification while keeping the historical reader cohort pinned separately.
    reader_sdk_sha = "284b54803ab9708526cb19afcd5b89f36b72b141"
    reader_core_tree = "9a92e8b74ceff95d82c060bc9e433bed2ddaff35"
    reader_tests = sorted([
        "testContinuousAuthorizedHostReadsKeepReplayProtection",
        "testExternalReadAliasesPreserveEntireGrantWithoutAddingWrites",
        "testContinuousDispatcherRetainsOriginalProviderReplay",
        "testSharedTorahRetirementJoinsOriginalLateReaderAndKeepsAdapterHistory",
        "testAPI12QueuedReceiptNeverIssuesSuccessorOrRepeats",
        "testAPI12CancellationAfterEntryRetainsReceiptWithoutClaimingRollback",
        "testCapabilityCompositionCancellationRetainsOriginalUncertainReceipt",
        "testContextRevocationDuringReadSuppressesResult",
        "testExplicitCancellationReachesOriginalCoreTask",
        "testMutationGuaranteeIsRejectedBeforeDispatch",
        "testReplayDoesNotExecuteAgain",
    ])
nested = a.current_reader or a.continuous_host
a.hanlin_sha = a.hanlin_sha or (reader_sdk_sha if nested else shared_sdk_sha if a.shared_torah else "e00498e33f106cc43be0476ffa2e09329c8ca300")
complete_packages = a.shared_torah or nested
if nested:
    assert a.hanlin_sha == reader_sdk_sha, "The current reader cohort requires its exact original SDK revision"
    assert a.test_prefix is None, "The current reader cohort runs only the exact reviewed methods"
    assert not os.environ.get("TORAH_INSPECTOR_KIT_PATH"), "The current reader cohort uses the original pinned remote Kit dependency"
    kit_sha = reader_kit_sha
if a.shared_torah:
    assert a.test_prefix in (None, "testSharedTorah"), "Shared mode qualifies only its three new methods"
    a.test_prefix = "testSharedTorah"
if a.timeout_seconds is None:
    a.timeout_seconds = 1200 if complete_packages else 240
assert a.timeout_seconds > 0, "A positive command deadline is required"
if a.test_prefix is not None:
    assert re.fullmatch(r"test[A-Za-z0-9_]+", a.test_prefix), "Invalid focused method prefix"
repo = Path(__file__).resolve().parents[1]
out = a.artifacts_dir.resolve(); out.mkdir(parents=True, exist_ok=True)
build = out / ("package-current-reader" if nested else "package-shared-torah" if a.shared_torah else "package"); build.mkdir(exist_ok=True)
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

def original_blob_inventory(root, revision, scopes):
    raw = subprocess.check_output(["git", "-C", str(root), "ls-tree", "-r", "-z", revision, "--", *scopes])
    entries = {}
    for record in raw.split(b"\0"):
        if not record:
            continue
        metadata, name = record.decode("utf-8").split("\t", 1)
        mode, kind, oid = metadata.split()
        assert kind == "blob" and mode in ("100644", "100755"), "Current reader requires original regular source files: " + name
        entries[name] = oid
    assert entries, "Original source inventory is empty"
    return entries

def require_original_blob(path, expected):
    assert not path.is_symlink(), "Current reader source cannot replace an original file with a symlink: " + str(path)
    raw = path.read_bytes()
    actual = hashlib.sha1(b"blob " + str(len(raw)).encode("ascii") + b"\0" + raw).hexdigest()
    assert actual == expected, "Actual source bytes differ from the original Git blob: " + str(path)
    return actual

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

def validate_current_reader_checkout():
    assert sdk_git("rev-parse", "HEAD") == reader_sdk_sha, "Current reader SDK checkout must match its immutable revision"
    assert not sdk_git("status", "--porcelain", "--untracked-files=no", "--", *reader_packages), "Original nested SDK packages have tracked changes"
    for package in reader_packages:
        name = package + "/Package.swift"
        original = subprocess.check_output(["git", "-C", str(sdk_repo), "show", reader_sdk_sha + ":" + name])
        assert (sdk_repo / name).read_bytes() == original, "Use the complete original nested manifest: " + name
    core_path = "Source/Otzaria/Actions"
    original_core = subprocess.check_output(["git", "-C", str(repo), "rev-parse", "HEAD:" + core_path + "/Sources/OtzariaActionCore"], text=True).strip()
    assert original_core == reader_core_tree, "The nested cohort requires its exact ActionCore tree"
    assert not subprocess.check_output(["git", "-C", str(repo), "status", "--porcelain", "--untracked-files=no", "--", core_path], text=True).strip(), "Original ActionCore package has tracked changes"

if complete_packages:
    if nested:
        validate_current_reader_checkout()
    else:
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
    if nested:
        # Include every tracked file and actual directory member of the three
        # unchanged original packages; their manifests own the module graph.
        sdk_scope = reader_packages
    if nested:
        sdk_original_blobs = original_blob_inventory(sdk_repo, a.hanlin_sha, sdk_scope)
        sdk_names = list(sdk_original_blobs)
    else:
        sdk_names = sdk_git("ls-tree", "-r", "--name-only", a.hanlin_sha, "--", *sdk_scope).splitlines()
    assert sdk_names, "Original SDK product sources are absent"
    sdk_inventory = file_inventory(sdk_repo, sdk_scope)
    assert sdk_inventory == sorted(sdk_names), "SDK source/resource inventory differs from the original revision"
    for name in sdk_names:
        path = sdk_repo / name
        assert path.is_file(), "Materialize the actual original SDK input: " + name
        watch(path, "HanlinSDK/" + name, a.hanlin_sha + ":" + name)
        if nested:
            inputs["HanlinSDK/" + name]["git_blob"] = require_original_blob(path, sdk_original_blobs[name])
    core = repo / "Source/Otzaria/Actions"
    core_inventory = file_inventory(core, ["Sources"])
    if nested:
        core_prefix = "Source/Otzaria/Actions/"
        core_original_blobs = {name[len(core_prefix):]: oid for name, oid in original_blob_inventory(
            repo, "HEAD", [core_prefix + "Package.swift", core_prefix + "Sources"]).items()}
        expected_core_inventory = sorted(name for name in core_original_blobs if name.startswith("Sources/"))
        assert core_inventory == expected_core_inventory, "Actual Core source inventory differs from the original Git tree"
    watch(core / "Package.swift", "OtzariaActionCore/Package.swift", "Source/Otzaria/Actions/Package.swift")
    if nested:
        inputs["OtzariaActionCore/Package.swift"]["git_blob"] = require_original_blob(core / "Package.swift", core_original_blobs["Package.swift"])
    for path in sorted((core / "Sources").rglob("*")):
        assert not (path.is_symlink() and path.is_dir()), "Core source directory symlink requires explicit provenance"
        if path.is_file():
            watch(path, "OtzariaActionCore/" + path.relative_to(core).as_posix(), str(path.relative_to(repo)))
            if nested:
                relative = path.relative_to(core).as_posix()
                inputs["OtzariaActionCore/" + relative]["git_blob"] = require_original_blob(path, core_original_blobs[relative])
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
    if nested:
        original_dependency = '.package(name: "HanlinSDK", path: ' + swift_path(sdk_repo) + ')'
        nested_dependencies = ",\n        ".join(
            '.package(name: "' + Path(package).name + '", path: ' + swift_path(sdk_repo / package) + ')'
            for package in reader_packages)
        assert manifest.count(original_dependency) == 1
        manifest = manifest.replace(original_dependency, nested_dependencies)
        for product, owner in [("HanlinHostContracts", "HanlinAgentSDK"), ("HanlinAgentCore", "HanlinAgentSDK"),
                               ("HanlinPlatformContracts", "HanlinPlatform"), ("HanlinTorahTools", "HanlinTorahTools")]:
            original_product = '.product(name: "' + product + '", package: "HanlinSDK")'
            assert original_product in manifest
            manifest = manifest.replace(original_product, '.product(name: "' + product + '", package: "' + owner + '")')
        assert 'package: "HanlinSDK"' not in manifest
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
if complete_packages:
    watch(build / "Package.swift", "Harness/Package.swift", "Generated product-only harness manifest")
    (out / "input-inventories.json").write_text(json.dumps({
        "HanlinSDK": sdk_inventory, "OtzariaActionCore/Sources": core_inventory
    }, indent=2) + "\n", encoding="utf-8")
expected_tests = sorted(set(re.findall(r"func (test[A-Za-z0-9_]+)\(", (build / "Tests/OtzariaHanlinHostAdapterTests/AdapterTests.swift").read_text(encoding="utf-8"))))
if a.test_prefix:
    expected_tests = [name for name in expected_tests if name.startswith(a.test_prefix)]
if a.shared_torah:
    assert expected_tests == shared_tests, "The shared cohort must remain exactly the three reviewed declarations"
if nested:
    assert set(reader_tests).issubset(expected_tests), "The current reader cohort requires all selected test declarations"
    expected_tests = reader_tests
    watch(Path(__file__), "Harness/driver.py", "tools/hq-hanlin-host-contracts.py")
    watch(repo / "Scripts/CI/verify-faithful-xctest.py", "Harness/verify-faithful-xctest.py", "Original strict XCTest verifier")
(out / "inputs.json").write_text(json.dumps(inputs, indent=2) + "\n", encoding="utf-8")
scratch = (a.scratch_path or (out / "swiftpm-current-reader" if nested else out / "swiftpm-shared-torah" if a.shared_torah else repo / "build/hh")).resolve()
command = ["swift", "test", "--scratch-path", str(scratch), "-j", "1", "-Xswiftc", "-strict-concurrency=complete"]
if a.test_prefix:
    command.extend(["--filter", "OtzariaHanlinHostAdapterTests/" + a.test_prefix])
if nested:
    command.extend(["--filter", "OtzariaHanlinHostAdapterTests/(" + "|".join(reader_tests) + ")$",
                    "--cache-path", str(out / "cache"), "--config-path", str(out / "configuration"),
                    "--security-path", str(out / "security")])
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
resolved_checkouts = []
verification = None
if nested:
    verifier_path = repo / "Scripts/CI/verify-faithful-xctest.py"
    spec = importlib.util.spec_from_file_location("hanlin_current_reader_xctest_verifier", verifier_path)
    verifier = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(verifier)
    verification = verifier.verify(log_text, ["OtzariaHanlinHostAdapterTests/" + name for name in reader_tests],
                                   source_directory=repo / "Tests/HQ/hanlin-host")
    if verification["status"] != "EXECUTED_PASS":
        qualification_errors.append("CurrentReader/strict-XCTest-verification")
if complete_packages:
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
        if nested:
            validate_current_reader_checkout()
        else:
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
    if nested:
        # These are the real SwiftPM checkouts from this run, not just lock-file
        # declarations. An unrecognized checkout layout fails this cohort closed.
        checkout_root = scratch / "checkouts"
        for pin in resolved_pins:
            identity = pin.get("identity", "").lower()
            candidates = [path for path in checkout_root.iterdir() if path.name.lower() == identity] if checkout_root.is_dir() else []
            row = {"identity": identity, "pinned_revision": pin.get("state", {}).get("revision")}
            try:
                assert len(candidates) == 1, "Expected one actual checkout"
                checkout = candidates[0]
                row["path"] = str(checkout)
                row["actual_revision"] = subprocess.check_output(["git", "-C", str(checkout), "rev-parse", "HEAD"], text=True, timeout=10).strip()
                row["status"] = subprocess.check_output(["git", "-C", str(checkout), "status", "--porcelain", "--untracked-files=all"], text=True, timeout=10).strip()
                assert row["actual_revision"] == row["pinned_revision"] and not row["status"], "Checkout differs from its original resolved revision"
            except (AssertionError, OSError, subprocess.SubprocessError) as error:
                row["error"] = str(error)
                qualification_errors.append("SwiftPM/actual-checkout:" + identity)
            resolved_checkouts.append(row)
if r.returncode == 0 and (not expected_tests or passed_tests != expected_tests or changed_inputs or qualification_errors):
    r = subprocess.CompletedProcess(command, 1)
report = dict(mode="current-reader-original-nested" if nested else "shared-torah-full-root" if a.shared_torah else "legacy-contracts", test_prefix=a.test_prefix, expected_tests=expected_tests, passed_tests=passed_tests, warnings=log_text.count("warning:"),
status="PASS" if r.returncode == 0 else "FAIL", exit_code=r.returncode,
    hanlin_sha=a.hanlin_sha, adapter_sha256=inputs["Sources/OtzariaHanlinHostAdapter/OtzariaHanlinHostAdapter.swift"]["sha256"],
    inputs=len(inputs), changed_inputs=changed_inputs, qualification_errors=qualification_errors,
    resolved_pins=resolved_pins, resolved_sha256=resolved_sha256,
    timeout_seconds=a.timeout_seconds, inputs_unchanged=not changed_inputs if complete_packages else None,
    inputs_scope="Complete unchanged original nested AgentSDK, Platform and TorahTools packages, original ActionCore40 package, actual host/test symlinks and generated product-only harness" if nested else "Actual SDK product source/resources, original Core package, actual host/test symlinks and generated harness" if a.shared_torah else "Legacy copied source",
    command=command, boundary=("Complete original nested SDK73ff packages + original ActionCore40 + exact Kitfc4 + actual host/installation; only the original six-reader-ports and exact-risk/scope methods with explicit backend/authority fixtures. No original unified-root product ABI, model call, app, installed corpus, native UI or device acceptance." if nested else "Full original root HanlinSDK products + unchanged original ActionCore package + actual host/installation; original dispatcher and explicit backend/authority/native-receipt fixtures. Only three new shared-domain methods. No model call, app, installed corpus, native UI or device acceptance." if a.shared_torah else "Actual frozen SDK Contracts + complete original HostDispatcher + actual ActionCore + actual adapter; explicit backend/authority/native-receipt doubles. No AgentSession, app, provider, native UI or device acceptance."))
if nested:
    report.update(test_verification=verification, action_core_tree=reader_core_tree, kit_sha=kit_sha,
                  swift_process_exit_code=exit_code, resolved_checkouts=resolved_checkouts)
if a.continuous_host:
    report.update(mode="continuous-host-original-nested",
                  inputs_scope="Pinned HanlinAgentSDK, HanlinPlatform, HanlinTorahTools, ActionCore, adapter and tests",
                  boundary="Original adapter and ActionCore with fixture authority and backend. No external MCP or app runtime proof.")
(out / "result.json").write_text(json.dumps(report, indent=2) + "\n", encoding="utf-8")
print(json.dumps(report)); print((out / "swift-test.log").read_text(encoding="utf-8", errors="replace")[-14000:])
raise SystemExit(r.returncode)
