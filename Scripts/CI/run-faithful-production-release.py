#!/usr/bin/env python3
"""Full native corpus -> same-container Release upgrade -> genuine UI tests.

Run after the Debug/visual gates, using this exact checkout. No app database is
copied or fabricated. Only a simulator created by this script is removed.
"""
import json
import os
import hashlib
import plistlib
import runpy
from pathlib import Path
import re
import subprocess
import sys
import time
import uuid

from runtime27_hosted_inputs import V40_RELEASE

root = Path.cwd()
artifacts = root / "build/artifacts"
artifacts.mkdir(parents=True, exist_ok=True)
report = {"appSHA": subprocess.check_output(["git", "rev-parse", "HEAD"], text=True).strip(),
          "configuration": "Release", "dataProfile": "production", "status": "NOT_RUN"}
release_manifest = None
if os.environ.get("FAITHFUL_RUNTIME27_RELEASE_MANIFEST"):
    release_manifest = runpy.run_path("Scripts/CI/runtime27-release.py")["load_manifest"](root)
(artifacts / "production-release-acceptance.json").write_text(json.dumps(report, indent=2))
matrix = json.loads((artifacts / "faithful-ipad-matrix.json").read_text())
devices = {value["size"]: value for value in matrix.get("devices", [])}
if (matrix.get("appSHA") != report["appSHA"] or matrix.get("baseline")
        or matrix.get("fullMatrixAcceptance") is not True
        or set(devices) != {"11", "13", "phone"}
        or any(value.get("status") != "EXECUTED_PASS" for value in devices.values())
        or devices["13"].get("largeText", {}).get("status") != "EXECUTED_PASS"
        or (release_manifest and matrix.get("releaseManifestSHA256") !=
            hashlib.sha256((root / "Scripts/CI/runtime27-release-manifest.json").read_bytes()).hexdigest())):
    raise SystemExit("Release requires the successful full native matrix on this exact app SHA; diagnostics cannot satisfy it")
def run(command, **kwargs):
    if command and Path(command[0]).name == "xcodebuild":
        boundary = runpy.run_path(str(root / "Scripts/CI/hq-stage2-focused-apple.py"))["xcodebuild_environment"]
        kwargs["env"] = boundary(command, kwargs.get("env"))
    return subprocess.run(command, check=True, **kwargs)
def sim_json(*args):
    return json.loads(subprocess.check_output(["xcrun", "simctl", *args, "-j"], text=True))

sdk_routes = runpy.run_path(str(root / "Scripts/CI/original_editor_sdk_routes.py"))
sdk_route_path = os.environ.get("OTZARIA_ORIGINAL_EDITOR_ROUTES", "build/hq-stage2/original-editor-routes.json")
sdk_route_sha256 = os.environ.get("OTZARIA_ORIGINAL_EDITOR_ROUTES_SHA256")
sdk_routes["require"](bool(os.environ.get("OTZARIA_ORIGINAL_EDITOR_ROUTES")) == bool(sdk_route_sha256),
                      "Release route path and captured preparation digest must be supplied together")
if sdk_route_sha256 is None:
    prepared_routes = json.loads((root / "build/hq-stage2/result.json").read_bytes())["original_editor_routes"]
    sdk_routes["require"](prepared_routes["path"] == sdk_route_path, "Original preparation route path differs")
    sdk_route_sha256 = prepared_routes["sha256"]
# Before building, require the current project preparation to select the
# separately qualified Release Simulator SDK from the committed common source.
sdk_routes["admitted_route"](root, sdk_route_path, sdk_route_sha256, "Release", "iphonesimulator")

# Build an actual Release binary/test runner. Reuse verified dependencies and
# production Metro resources from the already-built Debug validation checkout.
# Preserve the Simulator app destination and let SwiftPM macro tools use the host SDK.
report["sdk_selection"] = "PER_TARGET_FROM_ORIGINAL_SIMULATOR_DESTINATION"
react_projection = runpy.run_path(str(root / "Scripts/CI/react_header_projection.py"))
projection_output = artifacts / "production-release-react-header-projection"
projection_arguments, report["react_header_projection"] = react_projection["simulator_arguments"](
    root, root / "build/ReleaseDerivedData", projection_output, configuration="Release")
run(["xcodebuild", "build-for-testing", "-workspace", "Maktabah.xcworkspace", "-scheme", "Maktabah-iOS",
     "-configuration", "Release", "-destination", "generic/platform=iOS Simulator",
     "-derivedDataPath", "build/ReleaseDerivedData", "-clonedSourcePackagesDirPath", "build/SourcePackages",
     "-disableAutomaticPackageResolution", "-onlyUsePackageVersionsFromResolvedFile", "-jobs", "8", "CODE_SIGN_IDENTITY=-", "CODE_SIGNING_REQUIRED=YES",
     "CODE_SIGNING_ALLOWED=YES", "COMPILER_INDEX_STORE_ENABLE=NO", "ONLY_ACTIVE_ARCH=YES", "ARCHS=arm64",
     "ENABLE_USER_SCRIPT_SANDBOXING=NO", "RCT_NO_LAUNCH_PACKAGER=1", "SKIP_BUNDLING=1", "FAIL_ON_MISSING_BUNDLE=1",
     "OTZARIA_DEFAULT_DATA_PROFILE=production"] + projection_arguments)
react_projection["simulator_arguments"](
    root, root / "build/ReleaseDerivedData", projection_output, configuration="Release",
    accepted=report["react_header_projection"])
products = root / "build/ReleaseDerivedData/Build/Products/Release-iphonesimulator"
release_app = products / "Maktabah.app"
run(["bash", "Scripts/copy-sefaria-bundle-resources.sh", str(release_app)])
run(["codesign", "--force", "--sign", "-", str(release_app)])
run(["codesign", "--force", "--deep", "--sign", "-", str(products / "Maktabah-iOSUITests-Runner.app")])
report["original_sdk_before_ui"] = sdk_routes["verify"](
    root, sdk_route_path, "Release", "iphonesimulator", release_app, route_sha256=sdk_route_sha256)
report["built_binary_sha256"] = {}
for bundle in [release_app, products / "Maktabah-iOSUITests-Runner.app",
               products / "Maktabah-iOSUITests-Runner.app/PlugIns/Maktabah-iOSUITests.xctest"]:
    info = plistlib.loads((bundle / "Info.plist").read_bytes())
    with (bundle / info["CFBundleExecutable"]).open("rb") as source:
        report["built_binary_sha256"][str(bundle.relative_to(root))] = hashlib.file_digest(source, "sha256").hexdigest()

runtimes = [value for value in sim_json("list", "runtimes", "available")["runtimes"]
            if value.get("isAvailable") and value["version"].split(".")[0] == "27"
            and ".iOS-" in value["identifier"]]
sdk_version = subprocess.check_output(["xcrun", "--sdk", "iphonesimulator", "--show-sdk-version"], text=True, timeout=60).strip()
selected_runtime = os.environ.get("FAITHFUL_RUNTIME27_IDENTIFIER")
if selected_runtime:
    runtimes = [value for value in runtimes if value["identifier"] == selected_runtime
                and value["version"].split(".")[:2] == sdk_version.split(".")[:2]]
    if not runtimes:
        raise SystemExit("Production Release requires the same explicitly SDK-matched runtime")
runtimes.sort(key=lambda value: (value["version"].split(".")[:2] == sdk_version.split(".")[:2],
                               tuple(map(int, value["version"].split(".")))), reverse=True)
report["simulatorSDKVersion"] = sdk_version
types = [value for value in sim_json("list", "devicetypes")["devicetypes"] if "iPad Pro" in value["name"] and "13-inch" in value["name"]]
types.sort(key=lambda value: ("16GB" in value["identifier"], value["identifier"]))
udid = None
r6_targets = root / "Source/ChavrusaText/SystemIntegration/Targets/targets.json"
r6_declared = r6_targets.is_file() and json.loads(r6_targets.read_bytes()).get("releasePhase") == "R6"
r6_owner_receipt = artifacts / "r6-fresh-simulator.json" if r6_declared else None
r6_driver_sha = hashlib.sha256(Path(__file__).read_bytes()).hexdigest() if r6_declared else None
if r6_owner_receipt is not None and r6_owner_receipt.exists():
    raise SystemExit("Preserve earlier R6 creation evidence; use a fresh original attempt")
r6_creation = None
for runtime in runtimes:
    supported = {value["identifier"] for value in runtime.get("supportedDeviceTypes", [])}
    for device_type in types:
        if device_type["identifier"] not in supported:
            continue
        creation_command = ["xcrun", "simctl", "create", "Faithful Release " + uuid.uuid4().hex[:8],
                            device_type["identifier"], runtime["identifier"]]
        creation_started = time.time() if r6_declared else None
        result = subprocess.run(creation_command, capture_output=True, text=True)
        if result.returncode == 0:
            udid = result.stdout.strip()
            report.update(runtime=runtime, deviceType=device_type, udid=udid)
            if r6_declared:
                r6_creation = {"command": creation_command, "exitCode": result.returncode,
                    "stdout": result.stdout, "startedAt": creation_started, "finishedAt": time.time()}
            break
    if udid:
        break
if not udid:
    raise SystemExit("No compatible 13-inch iPadOS 27 Simulator; Release acceptance did not execute")
try:
    if r6_declared:
        # Receipt publication is within the original device cleanup boundary.
        # A disk/write failure therefore cannot leak this newly created worker.
        owner = {"schema": "otzaria.r6-fresh-simulator/1",
            "status": "CREATED_BY_ORIGINAL_PRODUCTION_DRIVER", "sourceRevision": report["appSHA"],
            "driver": "Scripts/CI/run-faithful-production-release.py", "driverSHA256": r6_driver_sha,
            "driverPID": os.getpid(), "invocationID": str(uuid.uuid4()), "simulatorUDID": udid,
            "runtimeIdentifier": runtime["identifier"], "deviceTypeIdentifier": device_type["identifier"],
            "creation": r6_creation}
        temporary_owner = r6_owner_receipt.with_suffix(".json.tmp")
        with temporary_owner.open("x", encoding="utf-8") as stream:
            stream.write(json.dumps(owner, ensure_ascii=False, indent=2) + "\n")
        temporary_owner.replace(r6_owner_receipt)
    run(["xcrun", "simctl", "boot", udid], timeout=90)
    run(["xcrun", "simctl", "bootstatus", udid, "-b"], timeout=900)
    debug_app = root / "build/DerivedData/Build/Products/Debug-iphonesimulator/Maktabah.app"
    run(["xcrun", "simctl", "install", udid, str(debug_app)], timeout=600)
    (root / "sim_udid.txt").write_text(udid)
    # The existing native installer validates digest/schema/quick_check and
    # installs into the ordinary managed app container. Its DEBUG entry point
    # is used only to provision data, then the Release app replaces the binary.
    run([sys.executable, "Scripts/CI/prepare-faithful-ipad-fixtures.py", "--profile", "production",
         "--release-id", str(V40_RELEASE)], timeout=3900)
    install = json.loads((artifacts / "production-native-fixture-install.json").read_text())
    report["nativeInstallation"] = {key: install.get(key) for key in ["passed", "profileID", "shaMatched", "bookCount", "lineCount", "extractedBytes", "searchArtifactsRequested"]}
    if install.get("extractedBytes", 0) < 1_500_000_000:
        raise SystemExit("The full production corpus was not provisioned")
    # Additional shipping system capabilities use these SAME genuine Debug
    # products and this SAME native production installation. Their passive
    # selection witness is DEBUG-only; the original Release upgrade/gates follow.
    system_targets = root / "Source/ChavrusaText/SystemIntegration/Targets/targets.json"
    if system_targets.is_file():
        system_budget = runpy.run_path(str(root / "Tests/HQ/system-integration/runtime/runtime_policy.py"))["orchestration_budget"](root)
        report["systemSurfaceOrchestrationBudget"] = system_budget
        system_command = [sys.executable, "Tests/HQ/system-integration/runtime/run_phase.py",
                          "--repo", str(root), "--simulator", udid, "--installation-report",
                          str(artifacts / "production-native-fixture-install.json")]
        if system_budget["phase"] == "R6":
            if r6_owner_receipt is None:
                raise SystemExit("R6 requires the actual original simulator creation result")
            system_command += ["--fresh-simulator-owner", str(r6_owner_receipt)]
        run(system_command, timeout=system_budget["additionalSeconds"])
        system_result = artifacts / "system-surfaces/RESULT.json"
        report["systemSurfaceAcceptance"] = {
            "path": str(system_result.relative_to(root / "build")),
            "sha256": hashlib.sha256(system_result.read_bytes()).hexdigest()
        }
    run(["xcrun", "simctl", "install", udid, str(release_app)], timeout=600)
    container = subprocess.check_output(["xcrun", "simctl", "get_app_container", udid, "com.davidpovarsky.chavrusatext", "data"], text=True).strip()
    environment = os.environ.copy()
    if release_manifest:
        environment["TEST_RUNNER_RUNTIME27_RECORD_CONFIGURATION"] = "1"
    # Read-only test observation of the ordinary production sidecar. This is
    # runner environment, not an app feature override or a testing namespace.
    environment["TEST_RUNNER_FAITHFUL_PRODUCTION_WORKSPACE_FILE"] = str(Path(container) / "Library/Application Support/ChavrusaText/StudyWorkspace/workspace-v1.json")
    result_path = artifacts / "production-release.xcresult"
    command = ["xcodebuild", "test-without-building", "-workspace", "Maktabah.xcworkspace", "-scheme", "Maktabah-iOS",
               "-parallel-testing-enabled", "NO",
               "-configuration", "Release", "-derivedDataPath", "build/ReleaseDerivedData", "-destination", f"platform=iOS Simulator,id={udid}",
               "-resultBundlePath", str(result_path)]
    selection = (next(row for row in release_manifest["configurations"] if row["id"] == "ipad13-production-release")["required_ui_cases"]
                 if release_manifest else ["FaithfulProductionReleaseTests"])
    command.extend("-only-testing:Maktabah-iOSUITests/" + case for case in selection)
    with (artifacts / "production-release-tests.log").open("w") as log:
        process = subprocess.Popen(command, env=environment, stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True, bufsize=1)
        for line in process.stdout:
            log.write(line)
            print(line, end="", flush=True)
        code = process.wait()
    text = (artifacts / "production-release-tests.log").read_text()
    verification = subprocess.run([sys.executable, "Scripts/CI/verify-faithful-xctest.py",
                                   "--log", str(artifacts / "production-release-tests.log"),
                                   "--out", str(artifacts / "test-case-execution-production-release.json"), *selection])
    strict_passed = True
    if release_manifest:
        strict = [sys.executable, "tools/verify_xcresult_zero_skips.py", "--xcresult", str(result_path),
                  "--log", str(artifacts / "production-release-tests.log"), "--scope", "focused-ui",
                  "--expected-device", udid, "--expected-os-major", "27", "--min-tests", str(len(selection)),
                  "--out", str(artifacts / "runtime27/verified-production-release.json")]
        for identity in selection:
            strict.extend(["--required-case", identity])
        strict_passed = subprocess.run(strict).returncode == 0
    report["executedXCTestCount"] = max([int(value) for value in re.findall(r"Executed\s+([1-9][0-9]*)\s+tests?", text)], default=0)
    if result_path.is_dir():
        run(["xcrun", "xcresulttool", "export", "attachments", "--path", str(result_path), "--output-path", str(artifacts / "visual-production-release")])
    suite_passed = re.search(r"Test Suite '(?:[^']*\.)?FaithfulProductionReleaseTests' passed", text) is not None
    if code or report["executedXCTestCount"] == 0 or not suite_passed or verification.returncode or not strict_passed:
        raise SystemExit("The actual full-corpus Release UI acceptance failed or did not execute")
    report["original_sdk_after_ui"] = sdk_routes["verify"](
        root, sdk_route_path, "Release", "iphonesimulator", release_app, route_sha256=sdk_route_sha256, after_ui=True)
    report["status"] = "EXECUTED_PASS"
except BaseException as error:
    report["status"] = "FAIL"
    report["error"] = f"{type(error).__name__}: {error}"
    try:
        subprocess.run([sys.executable, "Scripts/CI/collect-faithful-simulator-failure.py", udid, "production"], check=False, timeout=150)
    except subprocess.TimeoutExpired:
        report["diagnostics"] = "TIMEOUT"
    raise
finally:
    if r6_declared:
        # The disposable CA belongs only to this fresh worker. Preserve errors,
        # but do not let receipt I/O prevent its original bounded retirement.
        try:
            (artifacts / "production-release-acceptance.json").write_text(json.dumps(report, indent=2))
        finally:
            try:
                subprocess.run([sys.executable, "Scripts/CI/shutdown-faithful-simulator.py", udid], check=True, timeout=240)
            finally:
                subprocess.run(["xcrun", "simctl", "delete", udid], check=True, capture_output=True, timeout=120)
    else:
        (artifacts / "production-release-acceptance.json").write_text(json.dumps(report, indent=2))
        subprocess.run([sys.executable, "Scripts/CI/shutdown-faithful-simulator.py", udid], check=True, timeout=240)
        subprocess.run(["xcrun", "simctl", "delete", udid], check=True, capture_output=True, timeout=120)
