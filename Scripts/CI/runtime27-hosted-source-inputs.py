#!/usr/bin/env python3
"""Run the real app-hosted menu cases and original Embedded source capture.

This fills the existing R27 input dependency before its exact-products handoff.
The original UI cohorts retain every case and both separate UI oracles;
the two new saved-position UI cases are additionally required by the manifest.
"""
import argparse
import json
import os
import plistlib
import re
from pathlib import Path
import runpy
import shutil
import subprocess
import sys
import uuid

from runtime27_hosted_inputs import (
    BUNDLE, TARGET, MENU_CASES, MENU_COMMENTARY_CASE, ORACLE_CASE, V40_RELEASE, V40_DATABASE_SHA256,
    digest, immutable_app_inputs, original_menu_commentary_input, projected_test_run, require,
)
import runtime27_hosted_communication_products as communication_products
import runtime27_interruption
import runtime27_release_handoff as handoff
from study_layout_source_contract import evidence, original_pack, provider_objects

ROOT = Path(__file__).resolve().parents[2]
OUT = ROOT / "build/artifacts/runtime27-hosted"
PRODUCTS = ROOT / "build/DerivedData/Build/Products"
APP = PRODUCTS / "Debug-iphonesimulator/Maktabah.app"
PARTIAL = ROOT / "Tests/HQ/study-layout/original-provider-pack-46ff/source-inputs/partial-original-provider-cases-extended-native.json"


def module(name):
    return runpy.run_path(str(ROOT / "Scripts/CI" / name))


CORE_BRIDGE_CASES = (
    "SystemIntegrationRuntimeInputTests/testCoreAdmittedOriginalBridgeReadAndPublicationFence",
    "SystemIntegrationRuntimeInputTests/testCoreAdmittedOriginalBridgeErrorDrainsBorrowedHandle",
    "SystemIntegrationRuntimeInputTests/testCoreAdmittedOriginalBridgeCancellationDrainsBorrowedHandle",
    "SystemIntegrationRuntimeInputTests/testCoreAdmittedOriginalBridgeResetDrainsBorrowedHandle",
    "SystemIntegrationRuntimeInputTests/testCoreAdmittedOriginalBridgeDrainsEarlierLegacyBorrow",
    "SystemIntegrationRuntimeInputTests/testCoreAdmittedOriginalBridgeCoreFailureReleasesReservation",
    "SystemIntegrationRuntimeInputTests/testCoreAdmittedOriginalEarlyRejectionRetiresBeforeLeaseRelease",
    "SystemIntegrationRuntimeInputTests/testCoreScopedOriginalZayitProviderBetweenVisiblePages",
    "SystemIntegrationRuntimeInputTests/testCoreAdmittedOriginalPreparedGlobalSearchRetiresEngine",
)
CORE_BRIDGE_SOURCE = "Maktabah-iOSNativeTests/SystemIntegrationRuntimeInputTests.swift"
CORE_BRIDGE_SOURCE_SHA256 = "cdd5d41a41b8f6016685f5af2d6529cff2afe4b65b3eb8a9ebf7ca87ab8d45e3"
CORE_GROUP = "group.com.davidpovarsky.itorah"


def core_bridge_selection(root):
    root = Path(root)
    require(digest(root / CORE_BRIDGE_SOURCE) == CORE_BRIDGE_SOURCE_SHA256,
            "Core bridge reuse requires the reviewed nine-method source, not an older hosted bundle")
    declarations = module("verify-faithful-xctest.py")["validate_selections"](
        list(CORE_BRIDGE_CASES), root / TARGET)
    require(declarations["status"] == "DECLARATIONS_MATCH",
            "The nine exact original App-host methods are absent: " + json.dumps(declarations, sort_keys=True))
    return list(CORE_BRIDGE_CASES)


def prepared_file_observation(path, *, metadata):
    # Reuse G7's observed installation; never rehash the multi-GB corpus or
    # implement Core validation here. The actual tests still acquire Core.
    path = Path(path)
    require(path.is_file() and not path.is_symlink() and path.resolve(strict=True) == path,
            "Prepared native input is absent or redirected")
    info = path.stat()
    require(info.st_uid == os.getuid() and info.st_size > 0, "Prepared input has a different owner or is empty")
    result = {"device": info.st_dev, "inode": info.st_ino, "bytes": info.st_size,
              "mtime_ns": info.st_mtime_ns, "ctime_ns": info.st_ctime_ns}
    if metadata:
        require(info.st_size <= 4_000_000, "Original index/installation metadata is oversized")
        result["sha256"] = digest(path)
        after = path.stat()
        require((after.st_dev, after.st_ino, after.st_size, after.st_mtime_ns, after.st_ctime_ns)
                == (info.st_dev, info.st_ino, info.st_size, info.st_mtime_ns, info.st_ctime_ns),
                "Prepared metadata changed during observation")
    return result


def original_host_image(app):
    # Same complete installed-image comparison as the original System runner;
    # only the OS container metadata is outside the built application.
    app = Path(app)
    result = {}
    for path in sorted(app.rglob("*")):
        relative = path.relative_to(app).as_posix()
        if relative == ".com.apple.mobile_container_manager.metadata.plist":
            continue
        if path.is_symlink():
            result[relative] = {"link": str(path.readlink())}
        elif path.is_file():
            result[relative] = {"bytes": path.stat().st_size, "sha256": digest(path)}
    require(result and "Info.plist" in result, "Missing actual original host image")
    return result


SHARED_SETTINGS_CASES = (
    "OtzariaHanlinSharedAccountConnectionTests/testSharedModeNeverSelectsTheSettingsDefaultOrInvokesHostAutomatically",
    "OtzariaHanlinSharedAccountConnectionTests/testOnlyTheExplicitAccountEndpointModelAndKeyReachTheExistingHostCallback",
    "OtzariaHanlinSharedAccountConnectionTests/testChangingProviderAndRefreshingRequireAnotherExplicitAccountChoice",
    "OtzariaHanlinSharedAccountConnectionTests/testDeletedSelectedAccountNeverDispatchesOrFallsBackToDefault",
    "OtzariaHanlinSharedAccountConnectionTests/testChangedApprovedOriginNeverDispatchesTheOldPickerSelection",
    "OtzariaHanlinSharedAccountConnectionTests/testNativeGeminiEndpointIsNotSilentlyRewrittenForCompatibleTransport",
    "OtzariaHanlinSharedAccountConnectionTests/testSameOriginEndpointChangeRequiresANewChoiceBeforeHostDispatch",
    "OtzariaHanlinSharedAccountConnectionTests/testLegacyUnboundAccountIsNotSelectedOrMigrated",
)


def shared_settings_selection(root):
    declarations = module("verify-faithful-xctest.py")["validate_selections"](
        list(SHARED_SETTINGS_CASES), Path(root) / TARGET)
    require(declarations["status"] == "DECLARATIONS_MATCH",
            "The exact original SharedSettings8 methods are absent: " + json.dumps(declarations, sort_keys=True))
    return list(SHARED_SETTINGS_CASES)


def admit_shared_settings_bundle(root, context, app_inputs, native_run, *, origin="runtime27-hosted"):
    root = Path(root)
    require(origin in {"runtime27-hosted", "runtime27-hosted-build-only"}, "Unknown original hosted build origin")
    previous = root / "build/artifacts" / origin
    result_path = previous / "RESULT.json"
    result = handoff.read_json(result_path)
    require(result.get("context") == context and result.get("owned_cleanup") == "PASS",
            "Reuse requires the completed original hosted owner's exact context and cleanup")
    if origin == "runtime27-hosted-build-only":
        require(result.get("status") == "ORIGINAL_HOSTED_TEST_BUILD_ONLY_PASS"
                and result.get("build_hosted_only") is True
                and result.get("native_cases_executed") == 0
                and result.get("test_execution_status") == "NOT_RUN",
                "The new build-only owner did not complete its genuine build and postchecks")
    builds = [row for row in result.get("commands", []) if row.get("label") == "build-real-hosted-tests"]
    require(len(builds) == 1 and builds[0].get("status") == "PASS" and builds[0].get("returncode") == 0,
            "The original owner has not completed the actual hosted test build")
    receipt_path = previous / "hosted-build-receipt.json"
    require(result.get("hosted_build_receipt") == evidence(receipt_path),
            "Original hosted build receipt custody changed")
    receipt = handoff.read_json(receipt_path)
    app = root / "build/DerivedData/Build/Products/Debug-iphonesimulator/Maktabah.app"
    require(receipt.get("status") == "ORIGINAL_HOSTED_TEST_BUILD_PASS"
            and receipt.get("source_sha") == context["checkout_sha"]
            and receipt.get("original_app_inputs") == app_inputs
            and receipt.get("original_ui_xctestrun_unchanged") is True
            and receipt.get("native_xctestrun") == evidence(native_run)
            and receipt.get("main_jsbundle_sha256") == digest(app / "main.jsbundle")
            and receipt.get("native_ui_acceptance") is False,
            "The actual existing hosted bundle belongs to different app/build inputs")
    bundle = app / "PlugIns" / (TARGET + ".xctest")
    require(bundle.is_dir() and receipt.get("native_bundle_inputs") == handoff.inventory(root, [bundle]),
            "The original compiled native test bundle changed or lacks its build-time inventory")
    return {"original_hosted_result": evidence(result_path), "original_hosted_build": evidence(receipt_path),
            "native_xctestrun": evidence(native_run), "native_tests_repeated": 0}


def local_shared_settings_binding(root, context, build_receipt, native_run):
    """Bind this supplement to the original current local hosted build."""
    root = Path(root).resolve()
    products = root / "build/DerivedData/Build/Products"
    originals = list(products.glob(TARGET + "_iphonesimulator*-arm64.xctestrun"))
    native_run = Path(native_run)
    require(context.get("kind") == "LOCAL_MAC_EXECUTION"
            and context.get("checkout_path") == str(root)
            and re.fullmatch("[a-f0-9]{40}", context.get("checkout_sha", "")),
            "SharedSettings supplement requires the actual complete local Release context")
    require(len(originals) == 1 and native_run == originals[0]
            and native_run.resolve() == native_run and native_run.is_file(),
            "SharedSettings supplement requires the one original same-build native xctestrun")
    app = products / "Debug-iphonesimulator/Maktabah.app"
    bundle = app / "PlugIns" / (TARGET + ".xctest")
    receipt_path = root / "build/artifacts/runtime27-hosted/hosted-build-receipt.json"
    require(handoff.read_json(receipt_path) == build_receipt
            and build_receipt.get("status") == "ORIGINAL_HOSTED_TEST_BUILD_PASS"
            and build_receipt.get("source_sha") == context["checkout_sha"]
            and build_receipt.get("native_ui_acceptance") is False
            and build_receipt.get("original_ui_xctestrun_unchanged") is True
            and build_receipt.get("native_xctestrun") == evidence(native_run)
            and build_receipt.get("main_jsbundle_sha256") == digest(app / "main.jsbundle")
            and build_receipt.get("original_app_inputs") == immutable_app_inputs(app)
            and bundle.is_dir() and not bundle.is_symlink()
            and build_receipt.get("native_bundle_inputs") == handoff.inventory(root, [bundle]),
            "SharedSettings supplement source/app/native bundle differs from the original hosted build")
    return {"source_sha": context["checkout_sha"], "hosted_build_receipt": evidence(receipt_path),
            "native_xctestrun": evidence(native_run)}


def verify_local_release_shared_settings(root, context):
    """Recheck retained original raw XCTest evidence; never grant UI/keychain credit."""
    root = Path(root).resolve()
    output = root / "build/artifacts/runtime27-hosted"
    result = handoff.read_json(output / "RESULT.json")
    require(result.get("status") == "ORIGINAL_HOSTED_MENUS_AND_SOURCE_INPUTS_PASS"
            and result.get("context") == context and result.get("owned_cleanup") == "PASS",
            "SharedSettings supplement requires the completed same-context hosted owner")
    cases = shared_settings_selection(root)
    products = root / "build/DerivedData/Build/Products"
    originals = list(products.glob(TARGET + "_iphonesimulator*-arm64.xctestrun"))
    require(len(originals) == 1, "Missing/ambiguous original SharedSettings native xctestrun")
    build_receipt = handoff.read_json(output / "hosted-build-receipt.json")
    binding = local_shared_settings_binding(root, context, build_receipt, originals[0])
    app = products / "Debug-iphonesimulator/Maktabah.app"
    reuse = admit_shared_settings_bundle(root, context, immutable_app_inputs(app), originals[0])
    device = result.get("device", {}).get("udid")
    require(isinstance(device, str) and bool(re.fullmatch(
        "[A-F0-9]{8}-[A-F0-9]{4}-[A-F0-9]{4}-[A-F0-9]{4}-[A-F0-9]{12}", device)),
        "Missing actual original hosted device")
    expected = {"status": "ORIGINAL_HOSTED_SHARED_SETTINGS8_PASS", "binding": binding,
                "device_udid": device, "executed_total": len(SHARED_SETTINGS_CASES)}
    require(result.get("local_release_shared_settings") == expected
            and result.get("shared_settings_cases") == cases,
            "The complete local Release omitted or substituted its SharedSettings8 supplement")
    verify = module("verify-hosted-native-xctest.py")["verify_receipt"]
    for label, required, key in (
        ("menus", MENU_CASES, "menu_verification"),
        ("embedded-oracle", [ORACLE_CASE], "oracle_verification"),
        ("shared-settings", cases, "shared_settings_verification"),
    ):
        receipt_path = output / (label + "-verification.json")
        require(result.get(key) == evidence(receipt_path), "Original hosted receipt custody changed: " + label)
        observed = verify(receipt_path)
        require(observed["expected_device"] == device
                and observed["executed_total"] == len(required)
                and set(observed["cases"]) == set(required)
                and observed["required_hosted_cases"] == sorted(required),
                "Original hosted supplement changed device or exact cases: " + label)
    return {"executed_total": len(cases), "device_udid": device,
            "source_sha": context["checkout_sha"], "original_bundle_reuse": reuse,
            "verification": evidence(output / "shared-settings-verification.json"),
            "native_ui_acceptance": False, "signed_keychain_acceptance": False}


class Producer:
    def __init__(self, *, debug_admission=None, shared_settings=False, build_hosted_only=False,
                 include_shared_settings=False,
                 core_bridge_preparation=None, core_bridge_preparation_sha256=None):
        require(sys.platform == "darwin", "Execute only against actual Apple native products")
        require(not OUT.exists(), "Keep the previous hosted attempt and its raw results")
        self.include_shared_settings = include_shared_settings
        self.shared_settings_cases = shared_settings_selection(ROOT) if shared_settings or include_shared_settings else []
        self.core_bridge_cases = core_bridge_selection(ROOT) if core_bridge_preparation else []
        self.core_bridge_preparation = core_bridge_preparation
        self.core_bridge_preparation_sha256 = core_bridge_preparation_sha256
        # Establish non-ownership before signal registration or attachment.
        # No interruption may turn the supplied G7 UDID into our cleanup target.
        self.owns_simulator = not bool(core_bridge_preparation)
        self.build_hosted_only = build_hosted_only
        require(sum((bool(core_bridge_preparation), shared_settings, build_hosted_only, include_shared_settings)) <= 1,
                "Select one original hosted scope")
        require(not build_hosted_only or debug_admission, "Build-only requires explicit original Debug admission")
        require(not include_shared_settings or debug_admission is None,
                "The local Release supplement cannot borrow a Debug admission")
        OUT.mkdir(parents=True)
        self.controller = runtime27_interruption.InterruptController().install()
        self.report = {"status": "FAIL", "native_ui_acceptance": False, "full_release_acceptance": False}
        if self.core_bridge_cases:
            self.report["core_bridge_postchecks"] = "NOT_VERIFIED"
        if build_hosted_only:
            self.report.update(build_hosted_only=True, native_cases_executed=0, test_execution_status="NOT_RUN")
        self.debug_admission = debug_admission
        if debug_admission is not None:
            self.report["debug_consumer_scope"] = module("runtime27-debug-consumer.py")["SCHEMA"]
        self.udid = None
        self.projected = False
        self.before_project_sha256 = None
        self.container = None
        self.capture_before = set()

    def write(self):
        self.controller.apply_metadata(self.report)
        handoff.write_json(OUT / "RESULT.json", self.report)

    def run(self, command, label, timeout, *, cleanup=False):
        if self.controller.interrupted and not cleanup:
            raise KeyboardInterrupt("Original hosted producer was interrupted")
        path = OUT / (label + ".log")
        require(not path.exists(), "A native command log cannot replace an earlier attempt")
        record = {"label": label, "command": command, "status": "RUNNING",
                  "returncode": None, "timeout_seconds": timeout,
                  "log": path.relative_to(ROOT).as_posix()}
        self.report.setdefault("commands", []).append(record)
        self.write()
        process = None
        try:
            environment = module("hq-stage2-focused-apple.py")["xcodebuild_environment"](command, None)
            with path.open("xb") as log:
                process = subprocess.Popen(command, cwd=ROOT, env=environment, stdout=log,
                                           stderr=subprocess.STDOUT, start_new_session=True)
                code = process.wait(timeout=timeout)
        except BaseException as error:
            record.update(status="FAIL", error={"type": type(error).__name__, "message": str(error)})
            if process is not None:
                with self.controller.cleanup_scope():
                    stopped = runtime27_interruption.stop_owned_process_group(process)
                    handoff.write_json(OUT / (label + ".interruption.json"), stopped)
                record["returncode"] = process.returncode
            self.write()
            raise
        record.update(status="PASS" if code == 0 else "FAIL", returncode=code)
        self.write()
        require(code == 0, "Original native command failed: " + label)
        return path.read_text(encoding="utf-8")

    def create_simulator(self, context):
        runtimes = json.loads(self.run(["xcrun", "simctl", "list", "runtimes", "-j"], "runtimes", 60))["runtimes"]
        matches = [row for row in runtimes if row.get("isAvailable")
                   and row["identifier"] == context["runtime"]["identifier"]]
        require(len(matches) == 1, "The exact admitted SDK-matched runtime must be available")
        runtime = matches[0]
        supported = {row["identifier"] for row in runtime.get("supportedDeviceTypes", [])}
        types = json.loads(self.run(["xcrun", "simctl", "list", "devicetypes", "-j"], "device-types", 60))["devicetypes"]
        candidates = sorted((row for row in types if row["identifier"] in supported
            and "iPad Pro" in row["name"] and "13-inch" in row["name"]),
            key=lambda row: ("16GB" in row["identifier"], row["identifier"]))
        require(candidates, "No supported original 13-inch iPad profile")
        selected = candidates[0]
        raw = self.run(["xcrun", "simctl", "create", "R27 original hosted " + uuid.uuid4().hex[:8],
                       selected["identifier"], runtime["identifier"]], "create-owned-device", 90).strip()
        self.udid = str(uuid.UUID(raw)).upper()
        self.report["device"] = {"udid": self.udid, "type": selected, "runtime": runtime, "owned": True}
        self.write()
        self.run(["xcrun", "simctl", "boot", self.udid], "boot-owned-device", 90)
        self.run(["xcrun", "simctl", "bootstatus", self.udid, "-b"], "bootstatus-owned-device", 900)
        self.run(["xcrun", "simctl", "install", self.udid, str(APP)], "install-original-app", 600)

    def actual_container(self, label):
        value = self.run(["xcrun", "simctl", "get_app_container", self.udid, BUNDLE, "data"], label, 60).strip()
        path = Path(value).resolve(strict=True)
        require("/Devices/" + self.udid + "/data/" in str(path), "App container is outside the fresh owned device")
        self.container = path
        return path

    def install_production(self):
        marker = ROOT / "sim_udid.txt"
        previous = marker.read_bytes() if marker.exists() else None
        marker.write_text(self.udid)
        try:
            self.run([sys.executable, "Scripts/CI/prepare-faithful-ipad-fixtures.py", "--profile", "production",
                      "--release-id", str(V40_RELEASE)], "original-full-v40-install", 3900)
        finally:
            if previous is None:
                marker.unlink(missing_ok=True)
            else:
                marker.write_bytes(previous)
        source = ROOT / "build/artifacts/production-native-fixture-install.json"
        raw = source.read_bytes()
        (OUT / "original-v40-install.json").write_bytes(raw)
        result = json.loads(raw)
        require(result.get("passed") is True and result.get("profileID") == "production"
                and result.get("shaMatched") is True and result.get("bookCount") == 8259,
                "Require the original full v40 native installation, not a mini corpus")
        database = Path(result["finalPath"]).resolve(strict=True)
        require("/Devices/" + self.udid + "/data/" in str(database)
                and database.name == "seforim.db" and database.parent.name == "Otzaria",
                "Installed data must belong to this original owned app")
        require(database.stat().st_size == 4_355_063_808 and digest(database) == V40_DATABASE_SHA256,
                "The full original installed v40 bytes differ")
        self.report["installed_corpus"] = {"release_id": V40_RELEASE, "bytes": database.stat().st_size,
            "sha256": V40_DATABASE_SHA256, "book_count": 8259, "native_installation": evidence(OUT / "original-v40-install.json")}

    def test(self, original, label, cases):
        destination = PRODUCTS / ("R27-original-hosted-" + label + ".xctestrun")
        commentary = None
        if MENU_COMMENTARY_CASE in cases:
            commentary = original_menu_commentary_input(ROOT, self.report.get("installed_corpus", {}))
            handoff.write_json(OUT / (label + "-commentary-source-input.json"), commentary)
        core_input = {}
        if self.core_bridge_cases:
            require(label == "core-bridge" and list(cases) == list(CORE_BRIDGE_CASES),
                    "Core bridge mode cannot execute another cohort")
            core_input = {"core_bridge_run_id": self.report["core_bridge_run_id"],
                          "core_bridge_source_sha": self.report["context"]["checkout_sha"]}
        projection = projected_test_run(original, destination, PRODUCTS, APP, str(uuid.uuid4()),
                                        commentary_locator_json=commentary["locator_json"] if commentary else None,
                                        **core_input)
        handoff.write_json(OUT / (label + "-test-inputs.json"), projection)
        (OUT / destination.name).write_bytes(destination.read_bytes())
        result = OUT / (label + ".xcresult")
        command = ["xcodebuild", "test-without-building", "-xctestrun", str(destination),
            "-destination", "platform=iOS Simulator,id=" + self.udid,
            "-parallel-testing-enabled", "NO", "-maximum-concurrent-test-simulator-destinations", "1",
            "-resultBundlePath", str(result), *["-only-testing:" + TARGET + "/" + case for case in cases]]
        self.run(command, label + "-test", 1800 if label in {"menus", "core-bridge"} else 600)
        receipt = OUT / (label + "-verification.json")
        verify = [sys.executable, "Scripts/CI/verify-hosted-native-xctest.py", "--xcresult", str(result),
                  "--log", str(OUT / (label + "-test.log")), "--expected-device", self.udid, "--out", str(receipt)]
        for case in cases:
            verify += ["--required-case", case]
        self.run(verify, label + "-verify", 300)
        return receipt

    def retain_capture(self):
        if self.container is None:
            return []
        base = self.container / "Documents/StudyLayoutEmbeddedOracle"
        found = []
        for path in sorted(base.iterdir()) if base.is_dir() else []:
            if path.name in self.capture_before:
                continue
            require(path.is_dir() and not path.is_symlink(), "Unexpected original capture entry")
            uuid.UUID(path.name)
            destination = OUT / "original-embedded-captures" / path.name
            if not destination.exists():
                shutil.copytree(path, destination, symlinks=True)
            for source in path.iterdir():
                require(source.is_file() and not source.is_symlink() and source.stat().st_size <= 20_000_000
                        and digest(source) == digest(destination / source.name), "Original capture custody failed")
            found.append(destination)
        return found

    def test_shared_settings(self, original):
        if not self.shared_settings_cases:
            return
        receipt = self.test(original, "shared-settings", self.shared_settings_cases)
        observed = module("verify-hosted-native-xctest.py")["verify_receipt"](receipt)
        require(observed["executed_total"] == len(SHARED_SETTINGS_CASES)
                and set(observed["cases"]) == set(SHARED_SETTINGS_CASES)
                and observed["required_hosted_cases"] == sorted(SHARED_SETTINGS_CASES),
                "SharedSettings must execute exactly the eight original methods without substitution")
        self.report.update(shared_settings_cases=list(SHARED_SETTINGS_CASES),
                           shared_settings_verification=evidence(receipt))

    def test_local_shared_settings(self, original, context, build_receipt):
        require(self.include_shared_settings and self.debug_admission is None,
                "Select the explicit local Release SharedSettings supplement")
        require(handoff.context(ROOT) == context and self.report.get("context") == context
                and self.report.get("device", {}).get("udid") == self.udid,
                "Local source/context/device changed before SharedSettings8")
        before = local_shared_settings_binding(ROOT, context, build_receipt, original)
        self.test_shared_settings(original)
        observed = handoff.read_json(OUT / "shared-settings-verification.json")
        require(observed.get("expected_device") == self.udid
                and handoff.context(ROOT) == context
                and local_shared_settings_binding(ROOT, context, build_receipt, original) == before,
                "Local source/context/device/bundle changed during SharedSettings8")
        self.report["local_release_shared_settings"] = {
            "status": "ORIGINAL_HOSTED_SHARED_SETTINGS8_PASS", "binding": before,
            "device_udid": self.udid, "executed_total": len(SHARED_SETTINGS_CASES)}

    def execute_shared_settings(self, context, debug, before, original_ui, ui_bytes):
        require(debug is not None, "SharedSettings8 reuse requires explicit original Debug admission")
        candidates = list(PRODUCTS.glob(TARGET + "_iphonesimulator*-arm64.xctestrun"))
        require(len(candidates) == 1, "Require the existing actual Xcode-generated native test run")
        self.report["original_bundle_reuse"] = admit_shared_settings_bundle(ROOT, context, before, candidates[0])
        products_before = debug["product_fingerprint"](ROOT)
        self.create_simulator(context)
        self.install_production()
        self.test_shared_settings(candidates[0])
        self.report["sdk_after"] = debug["verify_debug_sdk"](
            ROOT, self.debug_admission, OUT / "debug-sdk-after", after_ui=True,
            before_verification=self.report["sdk_before"])[2]
        require(debug["debug_context"](ROOT, self.debug_admission) == context,
                "Actual Debug source/toolchain/runtime context changed during SharedSettings8")
        require(immutable_app_inputs(APP) == before and original_ui.read_bytes() == ui_bytes
                and debug["product_fingerprint"](ROOT) == products_before,
                "Original app/UI/native test products changed during SharedSettings8")
        self.report.update(status="ORIGINAL_HOSTED_SHARED_SETTINGS8_PASS", native_cases_executed=8)

    def core_bridge_preparation_document(self, context):
        # The exact handoff digest is an explicit Root/G7 operator input, not
        # a self-asserted device selector. G7 records its fresh original device
        # and preparation observations; this lane never creates or prepares it.
        proof = module("runtime27-debug-consumer.py")["owned"](
            ROOT, self.core_bridge_preparation, "build/artifacts/runtime27-core-bridge-preparation/")
        require(proof.is_file() and not proof.is_symlink()
                and proof.stat().st_uid == os.getuid() and proof.stat().st_size <= 1_000_000
                and digest(proof) == self.core_bridge_preparation_sha256,
                "Require the exact operator-pinned G7 preparation handoff")
        prepared = handoff.read_json(proof)
        require(set(prepared) == {"schema", "execution_owner", "owner_run_id", "source_sha", "runtime",
                "simulator_udid", "hosted_build_origin", "hosted_build", "test_source", "profile", "app_group",
                "inputs", "original_observations"}
                and prepared["schema"] == "otzaria.core-bridge9.prepared-device/1"
                and prepared["execution_owner"] == "MAIN_SESSION/G7"
                and prepared["source_sha"] == context["checkout_sha"]
                and prepared["runtime"] == context["runtime"] and prepared["profile"] == "production"
                and prepared["hosted_build_origin"] in {"runtime27-hosted", "runtime27-hosted-build-only"}
                and prepared["hosted_build"] == evidence(
                    ROOT / "build/artifacts" / prepared["hosted_build_origin"] / "hosted-build-receipt.json")
                and prepared["test_source"] == evidence(ROOT / CORE_BRIDGE_SOURCE),
                "G7 preparation is not for the exact admitted source, native bundle and runtime")
        require(str(uuid.UUID(prepared["owner_run_id"])) == prepared["owner_run_id"],
                "G7 observation requires its exact owner run")
        udid = prepared["simulator_udid"]
        require(str(uuid.UUID(udid)).upper() == udid, "Noncanonical prepared device UUID")
        # Both G7 authority and actual current ownership are necessary; an
        # arbitrary UDID or a historic installer PASS grants neither.
        observations = prepared["original_observations"]
        require(set(observations) == {"device", "core", "tantivy"},
                "Require G7's real ownership and both original prepared-input observations")
        for record in observations.values():
            require(set(record) == {"path", "relativePath", "bytes", "sha256"}, "Malformed original G7 observation identity")
            path = module("runtime27-debug-consumer.py")["owned"](ROOT, record["path"], "build/artifacts/")
            require(path != proof and path.is_file() and not path.is_symlink()
                    and path.stat().st_uid == os.getuid() and path.stat().st_size <= 16_000_000
                    and record == {"path": record["path"], **evidence(path)},
                    "Original G7 observation is missing, changed, aliased or belongs to another workspace")
        return proof, prepared

    def admit_prepared_core_bridge_device(self, context, *, after=False):
        proof, prepared = self.core_bridge_preparation_document(context)
        udid = prepared["simulator_udid"]
        require(self.owns_simulator is False, "Borrowed device must never acquire cleanup ownership")
        label = "after" if after else "before"
        devices = json.loads(self.run(["xcrun", "simctl", "list", "devices", "-j"],
                                     "prepared-devices-" + label, 60))["devices"]
        matches = [(runtime, row) for runtime, rows in devices.items() for row in rows if row.get("udid") == udid]
        require(len(matches) == 1 and matches[0][0] == context["runtime"]["identifier"]
                and matches[0][1].get("state") == "Booted" and matches[0][1].get("isAvailable") is True,
                "The exact G7-owned SDK-matched prepared device is not uniquely booted")
        data = Path(matches[0][1]["dataPath"])
        require(data == Path.home() / "Library/Developer/CoreSimulator/Devices" / udid / "data"
                and data.resolve(strict=True) == data and data.stat().st_uid == os.getuid(),
                "Prepared simulator belongs to a different OS user or data root")
        resolved = {}
        for kind in ("app", CORE_GROUP):
            path = Path(self.run(["xcrun", "simctl", "get_app_container", udid, BUNDLE, kind],
                                "prepared-container-" + kind + "-" + label, 60).strip())
            require(path.is_dir() and path.resolve(strict=True) == path and path.is_relative_to(data)
                    and path.stat().st_uid == os.getuid(), "Prepared native container is foreign or redirected")
            resolved[kind] = path
        require(str(resolved[CORE_GROUP]) == prepared["app_group"]
                and original_host_image(resolved["app"]) == original_host_image(APP),
                "Actual installed host/native-bundle image or Core App Group differs")
        canonical = {
            "database": "Otzaria/seforim.db",
            "database_manifest": "Otzaria/seforim-installation.json",
            "lexical": "Otzaria/SearchResources/lexical.db",
            "zayit_manifest": "Otzaria/Zayit/zayit-installation.json",
            "zayit_metadata": "Otzaria/Zayit/zayit-search-index/zayit-index-metadata.json",
            "zayit_meta": "Otzaria/Zayit/zayit-search-index/meta.json",
        }
        tantivy = {"tantivy_meta": "meta.json", "tantivy_identity": "otzaria_search_identity.json",
                   "tantivy_manifest": "otzaria_prebuilt_installation.json"}
        require(set(prepared["inputs"]) == set(canonical) | set(tantivy),
                "Missing real Core/lexical/Zayit/Tantivy preparation inputs")
        parents = set()
        for role, row in prepared["inputs"].items():
            require(set(row) == {"path", "observation"}, "Unknown prepared-input fields")
            path = Path(row["path"])
            require(path.is_relative_to(data), "Prepared input is outside the actual G7 device")
            if role in canonical:
                require(path == resolved[CORE_GROUP] / canonical[role], "Noncanonical Core input")
            else:
                require(path.name == tantivy[role] and path.parent.name == "managed-library",
                        "Require the original managed Tantivy input observation")
                parents.add(path.parent)
            require(row["observation"] == prepared_file_observation(path, metadata=role not in {"database", "lexical"}),
                    "G7 preparation observation is stale: " + role)
        require(len(parents) == 1, "Tantivy inputs do not belong to the same original managed index")
        self.udid = udid
        self.report["device"] = {"udid": udid, "owned": False, "execution_owner": "MAIN_SESSION/G7",
                                "runtime": context["runtime"], "cleanup": "RETAIN_FOR_ORIGINAL_OWNER"}
        self.report["core_bridge_preparation_" + label] = evidence(proof)

    def execute_core_bridge(self, context, debug, before, original_ui, ui_bytes):
        require(debug is not None, "Core bridge reuse requires explicit original Debug admission")
        candidates = list(PRODUCTS.glob(TARGET + "_iphonesimulator*-arm64.xctestrun"))
        require(len(candidates) == 1, "Require the original Xcode-generated hosted test run")
        _, prepared = self.core_bridge_preparation_document(context)
        self.report["original_bundle_reuse"] = admit_shared_settings_bundle(
            ROOT, context, before, candidates[0], origin=prepared["hosted_build_origin"])
        products_before = debug["product_fingerprint"](ROOT)
        self.admit_prepared_core_bridge_device(context)
        self.report["core_bridge_run_id"] = str(uuid.uuid4())
        receipt = self.test(candidates[0], "core-bridge", self.core_bridge_cases)
        observed = module("verify-hosted-native-xctest.py")["verify_receipt"](receipt)
        require(observed["executed_total"] == len(CORE_BRIDGE_CASES)
                and set(observed["cases"]) == set(CORE_BRIDGE_CASES)
                and observed["required_hosted_cases"] == sorted(CORE_BRIDGE_CASES),
                "Execute exactly the nine original App-host cases with the unchanged zero-skip verifier")
        self.admit_prepared_core_bridge_device(context, after=True)
        self.report["sdk_after"] = debug["verify_debug_sdk"](
            ROOT, self.debug_admission, OUT / "debug-sdk-after", after_ui=True,
            before_verification=self.report["sdk_before"])[2]
        require(debug["debug_context"](ROOT, self.debug_admission) == context
                and immutable_app_inputs(APP) == before and original_ui.read_bytes() == ui_bytes
                and debug["product_fingerprint"](ROOT) == products_before,
                "Original source/toolchain/SDK/app/UI/native products changed during Core bridge acceptance")
        self.report.update(status="ORIGINAL_HOSTED_CORE_BRIDGE9_PASS", native_cases_executed=9,
                           core_bridge_postchecks="PASS",
                           core_bridge_cases=list(CORE_BRIDGE_CASES), core_bridge_verification=evidence(receipt))

    def execute(self):
        debug = module("runtime27-debug-consumer.py") if self.debug_admission is not None else None
        context = (debug["debug_context"](ROOT, self.debug_admission) if debug is not None else handoff.context(ROOT))
        self.report["context"] = context
        require(not self.include_shared_settings or context.get("kind") == "LOCAL_MAC_EXECUTION",
                "The SharedSettings supplement requires genuine local Release provenance")
        build = handoff.read_json(ROOT / "build/hq-stage2/result.json")
        require(build.get("status") == "SIMULATOR_BUILD_FOR_REAL_UI_PASS"
                and build.get("checkout_sha") == context["checkout_sha"], "Require the original successful same-source UI build")
        original_pack(PARTIAL, ROOT)
        if debug is not None:
            self.report["sdk_before"] = debug["verify_debug_sdk"](
                ROOT, self.debug_admission, OUT / "debug-sdk-before", context=context)[2]
            projection_arguments = ["--debug-admission", self.debug_admission]
        else:
            route = build["original_editor_routes"]
            sdk = module("original_editor_sdk_routes.py")
            self.report["sdk_before"] = sdk["verify"](ROOT, route["path"], "Debug", "iphonesimulator", APP,
                                                      route_sha256=route["sha256"])
            projection_arguments = ["--routes", route["path"], "--routes-sha256", route["sha256"]]
        self.run(["codesign", "--verify", "--deep", "--strict", str(APP)], "verify-original-app-signature", 120)
        before_entitlements = self.app_entitlements("original-app-entitlements")
        before = immutable_app_inputs(APP)
        if self.build_hosted_only:
            self.report["hosted_immutable_before"] = debug["hosted_product_fingerprint"](ROOT)
        executable = APP / plistlib.loads((APP / "Info.plist").read_bytes())["CFBundleExecutable"]
        self.report["original_signed_app_executable_sha256"] = digest(executable)
        original_launcher = OUT / "original-host-launcher.macho"
        original_ui = list(PRODUCTS.glob("Maktabah-iOS_iphonesimulator*-arm64.xctestrun"))
        require(len(original_ui) == 1, "Require the unchanged original native UI test-run file")
        ui_bytes = original_ui[0].read_bytes()
        if self.core_bridge_cases:
            self.execute_core_bridge(context, debug, before, original_ui[0], ui_bytes)
            return
        if self.shared_settings_cases and not self.include_shared_settings:
            self.execute_shared_settings(context, debug, before, original_ui[0], ui_bytes)
            return
        communication_out = OUT / "communication-runtime-products"
        communication_receipt = communication_products.retain_original_products(
            ROOT, communication_out, build, context["checkout_sha"])
        if communication_receipt is not None:
            self.report["communication_runtime_retained"] = evidence(communication_out / "retained.json")
        if debug is None:
            with executable.open("rb") as original, original_launcher.open("xb") as retained:
                shutil.copyfileobj(original, retained)
            require(digest(original_launcher) == self.report["original_signed_app_executable_sha256"],
                    "Retained simulator launcher does not match the original signature observation")
        self.before_project_sha256 = digest(ROOT / "Maktabah.xcodeproj/project.pbxproj")
        self.projected = True
        self.run([sys.executable, "Scripts/CI/original-editor-hosted-tests.py", "prepare", "--evidence",
                  str((OUT / "project-projection").relative_to(ROOT)), *projection_arguments],
                 "prepare-original-hosted-imports", 900 if debug is not None else 180)
        react_arguments = []
        if "react_header_projection" in build:
            react_arguments, self.report["react_header_projection"] = module(
                "react_header_projection.py")["simulator_arguments"](
                    ROOT, ROOT / "build/DerivedData", ROOT / "build/hq-stage2/react-header-projection",
                    accepted=build["react_header_projection"])
        self.run(["xcodebuild", "build-for-testing", "-workspace", "Maktabah.xcworkspace", "-scheme", TARGET,
            "-clonedSourcePackagesDirPath", "build/SourcePackages", "-configuration", "Debug",
            "-destination", "generic/platform=iOS Simulator", "-derivedDataPath", "build/DerivedData",
            "-disableAutomaticPackageResolution", "-onlyUsePackageVersionsFromResolvedFile", "-jobs", "2",
            "CODE_SIGNING_ALLOWED=YES", "CODE_SIGNING_REQUIRED=YES", "CODE_SIGN_IDENTITY=-",
            "ARCHS=arm64", "ONLY_ACTIVE_ARCH=YES", "ENABLE_USER_SCRIPT_SANDBOXING=NO",
            "RCT_NO_LAUNCH_PACKAGER=1", "SKIP_BUNDLING=1", "FAIL_ON_MISSING_BUNDLE=1",
            *react_arguments], "build-real-hosted-tests", 2400)
        require(immutable_app_inputs(APP) == before and original_ui[0].read_bytes() == ui_bytes,
                "Hosted compilation changed original app executable/resources or the UI test-run file")
        if communication_receipt is not None:
            self.report["communication_runtime_restored"] = communication_products.restore_original_products(
                ROOT, communication_out, communication_receipt)
            self.report["communication_embedded_loads"] = communication_products.verify_embedded_loads(
                ROOT, APP)
        if debug is None:
            plugin = APP / "PlugIns" / (TARGET + ".xctest")
            self.run(["codesign", "--verify", "--strict", str(plugin)], "verify-hosted-test-signature", 120)
            # The isolated XCTest target adds the plug-in after Xcode signed the host.
            # Seal the outer Simulator app only; nested code retains its original signature.
            self.run(["codesign", "--force", "--sign", "-", "--timestamp=none",
                      "--preserve-metadata=identifier,entitlements,flags,requirements", str(APP)],
                     "reseal-hosted-simulator-app", 120)
            require(immutable_app_inputs(APP) == before and original_ui[0].read_bytes() == ui_bytes,
                    "Hosted simulator reseal changed original app code, resources or UI test-run bytes")
        self.run(["codesign", "--verify", "--deep", "--strict", str(APP)], "verify-hosted-app-signature", 120)
        require(self.app_entitlements("hosted-app-entitlements") == before_entitlements,
                "Hosted compilation changed original app entitlements")
        self.report["hosted_signed_app_executable_sha256"] = digest(executable)
        self.restore_project()
        candidates = list(PRODUCTS.glob(TARGET + "_iphonesimulator*-arm64.xctestrun"))
        require(len(candidates) == 1, "Require the actual Xcode-generated native-test scheme product")
        if self.build_hosted_only:
            require(debug is not None, "Build-only requires the original Debug source/SDK route")
            self.report["sdk_after"] = debug["verify_debug_sdk"](
                ROOT, self.debug_admission, OUT / "debug-sdk-after", after_ui=True,
                before_verification=self.report["sdk_before"])[2]
            require(debug["debug_context"](ROOT, self.debug_admission) == context
                    and immutable_app_inputs(APP) == before and original_ui[0].read_bytes() == ui_bytes,
                    "Original source/toolchain/SDK/app/UI inputs changed during the native build")
            self.report["hosted_immutable_after"] = debug["hosted_product_fingerprint"](ROOT)
            require(self.report["hosted_immutable_after"] == self.report["hosted_immutable_before"],
                    "Original hosted build changed the App/UI Runner products before receipt publication")
        # The explicit build-only stage publishes success only after all of its
        # real build/postchecks; the default producer keeps its original order.
        build_receipt = {"status": "ORIGINAL_HOSTED_TEST_BUILD_PASS", "source_sha": context["checkout_sha"],
            "original_app_inputs": before, "original_ui_xctestrun_unchanged": True,
            "native_xctestrun": evidence(candidates[0]), "native_ui_acceptance": False,
            "native_bundle_inputs": handoff.inventory(ROOT, [APP / "PlugIns" / (TARGET + ".xctest")]),
            "main_jsbundle_sha256": digest(APP / "main.jsbundle")}
        handoff.write_json(OUT / "hosted-build-receipt.json", build_receipt)
        self.report["hosted_build_receipt"] = evidence(OUT / "hosted-build-receipt.json")
        if debug is None:
            sdk["record_hosted_runtime"](ROOT, route["path"], route["sha256"], APP, original_launcher)
        if self.build_hosted_only:
            self.report.update(status="ORIGINAL_HOSTED_TEST_BUILD_ONLY_PASS",
                               native_cases_executed=0, test_execution_status="NOT_RUN")
            return
        self.create_simulator(context)
        self.install_production()
        menu_receipt = self.test(candidates[0], "menus", MENU_CASES)
        self.actual_container("container-before-original-oracle")
        base = self.container / "Documents/StudyLayoutEmbeddedOracle"
        self.capture_before = {path.name for path in base.iterdir()} if base.is_dir() else set()
        oracle_receipt = self.test(candidates[0], "embedded-oracle", [ORACLE_CASE])
        self.actual_container("container-after-original-oracle")
        captures = self.retain_capture()
        require(len(captures) == 1, "Require one new independently executed original RPC capture")
        captured_context = {"kind": "ORIGINAL_HOSTED_EMBEDDED_SOURCE_OBSERVATION",
            "provider_objects": provider_objects(ROOT), "test_case": ORACLE_CASE, "bundle_id": BUNDLE,
            "source_sha": context["checkout_sha"], "main_jsbundle_sha256": build_receipt["main_jsbundle_sha256"],
            "native_ui_acceptance": False, "native_zero_skip_verification": evidence(oracle_receipt),
            "hosted_build_receipt": evidence(OUT / "hosted-build-receipt.json")}
        context_path = OUT / "embedded-capture-context.json"
        handoff.write_json(context_path, captured_context)
        if self.include_shared_settings:
            self.test_local_shared_settings(candidates[0], context, build_receipt)
        self.report["oracle"] = module("study-layout-source-oracle.py")["seal"](
            PARTIAL, captures[0], context_path, ROOT / "build/study-layout-source-oracle", ROOT)
        if debug is not None:
            self.report["sdk_after"] = debug["verify_debug_sdk"](
                ROOT, self.debug_admission, OUT / "debug-sdk-after", after_ui=True,
                before_verification=self.report["sdk_before"])[2]
            require(debug["debug_context"](ROOT, self.debug_admission) == context,
                    "Actual Debug source/toolchain/runtime context changed during hosted execution")
        else:
            self.report["sdk_after"] = sdk["verify"](ROOT, route["path"], "Debug", "iphonesimulator", APP,
                                                     route_sha256=route["sha256"], after_ui=True)
        require(immutable_app_inputs(APP) == before and original_ui[0].read_bytes() == ui_bytes,
                "Original app/UI products changed during actual native execution")
        self.report.update(status="ORIGINAL_HOSTED_MENUS_AND_SOURCE_INPUTS_PASS", menu_cases=list(MENU_CASES),
                           menu_verification=evidence(menu_receipt), oracle_verification=evidence(oracle_receipt))

    def app_entitlements(self, label):
        text = self.run(["codesign", "--display", "--entitlements", ":-", str(APP)], label, 90)
        xml = re.search(r"<\?xml.*?</plist>", text, re.S)
        require(xml is not None, "The actual app must expose its original entitlement plist")
        return plistlib.loads(xml[0].encode())

    def restore_project(self):
        if self.projected:
            pending = OUT / "project-projection/projection.pending.json"
            if digest(ROOT / "Maktabah.xcodeproj/project.pbxproj") == self.before_project_sha256 \
                    and not pending.exists():
                self.report["project_restoration"] = "ORIGINAL_BYTES_ALREADY_PRESENT"
                self.projected = False
                return
            self.run([sys.executable, "Scripts/CI/original-editor-hosted-tests.py", "restore", "--evidence",
                      str((OUT / "project-projection").relative_to(ROOT))], "restore-original-project", 180, cleanup=True)
            self.projected = False

    def finish(self):
        errors = {}
        with self.controller.cleanup_scope():
            runtime27_interruption.run_isolated_cleanup_step("retain_original_capture", self.retain_capture, errors)
            runtime27_interruption.run_isolated_cleanup_step("restore_original_project", self.restore_project, errors)
            if self.udid and self.owns_simulator:
                runtime27_interruption.run_isolated_cleanup_step("shutdown_owned_simulator", lambda: self.run(
                    [sys.executable, "Scripts/CI/shutdown-faithful-simulator.py", self.udid],
                    "shutdown-owned-simulator", 300, cleanup=True), errors)
                if not errors:
                    runtime27_interruption.run_isolated_cleanup_step("delete_owned_simulator", lambda: self.run(
                        ["xcrun", "simctl", "delete", self.udid], "delete-owned-simulator", 120, cleanup=True), errors)
        self.report["owned_cleanup"] = "PASS" if not errors else errors
        if errors or self.controller.interrupted:
            self.report["status"] = "FAIL"
        self.write()
        self.controller.restore()


def arguments(argv=None):
    parser = argparse.ArgumentParser(__doc__)
    parser.add_argument("--debug-admission")
    parser.add_argument("--shared-settings", action="store_true",
                        help="Reuse the original hosted test bundle and execute only SharedSettings8")
    parser.add_argument("--include-shared-settings", action="store_true",
                        help="Complete local Release only: append SharedSettings8 to this same hosted bundle/device")
    parser.add_argument("--build-hosted-only", action="store_true",
                        help="G7-owned original native-bundle build only; no device, corpus or test execution")
    parser.add_argument("--core-bridge", action="store_true", help="Only the reviewed nine App-host methods; no preparation")
    parser.add_argument("--core-bridge-preparation")
    parser.add_argument("--core-bridge-preparation-sha256")
    args = parser.parse_args(argv)
    require(bool(args.core_bridge_preparation) == bool(args.core_bridge_preparation_sha256) == args.core_bridge
            and sum((args.core_bridge, args.shared_settings, args.build_hosted_only, args.include_shared_settings)) <= 1,
            "Core bridge requires only its explicit closed cohort and exact G7 preparation pair")
    require(not args.core_bridge or (args.debug_admission
            and re.fullmatch("[a-f0-9]{64}", args.core_bridge_preparation_sha256)),
            "Core bridge reuse requires original Debug admission and the pinned G7 handoff")
    require(not args.build_hosted_only or args.debug_admission,
            "Build-only requires explicit original Debug admission")
    require(not args.shared_settings or args.debug_admission,
            "SharedSettings8 reuse requires explicit original Debug admission")
    require(not args.include_shared_settings or (
        args.debug_admission is None and os.environ.get("RUNTIME27_MODE") == "release"
        and not os.environ.get("RUNTIME27_RELEASE_STAGE")
        and os.environ.get("OTZARIA_LOCAL_RELEASE_CONTEXT")
        and re.fullmatch("[a-f0-9]{64}", os.environ.get("OTZARIA_LOCAL_RELEASE_CONTEXT_SHA256", ""))),
        "The SharedSettings supplement requires the original complete local Release context")
    return args


def main():
    global OUT
    args = arguments()
    if args.shared_settings:
        OUT = ROOT / "build/artifacts/runtime27-shared-settings"
    if args.core_bridge:
        OUT = ROOT / "build/artifacts/runtime27-core-bridge"
    if args.build_hosted_only:
        OUT = ROOT / "build/artifacts/runtime27-hosted-build-only"
    producer = Producer(debug_admission=args.debug_admission, shared_settings=args.shared_settings,
                        build_hosted_only=args.build_hosted_only, include_shared_settings=args.include_shared_settings,
                        core_bridge_preparation=args.core_bridge_preparation,
                        core_bridge_preparation_sha256=args.core_bridge_preparation_sha256)
    try:
        producer.execute()
    except BaseException as error:
        producer.report["error"] = {"type": type(error).__name__, "message": str(error)}
        producer.report["status"] = "FAIL"
    finally:
        producer.finish()
    print(json.dumps({key: producer.report[key] for key in
        ["status", "native_ui_acceptance", "full_release_acceptance", "owned_cleanup"]}, indent=2))
    expected = "ORIGINAL_HOSTED_SHARED_SETTINGS8_PASS" if args.shared_settings else "ORIGINAL_HOSTED_MENUS_AND_SOURCE_INPUTS_PASS"
    if args.core_bridge:
        expected = "ORIGINAL_HOSTED_CORE_BRIDGE9_PASS"
    if args.build_hosted_only:
        expected = "ORIGINAL_HOSTED_TEST_BUILD_ONLY_PASS"
    return 0 if producer.report["status"] == expected else 1


if __name__ == "__main__":
    raise SystemExit(main())
