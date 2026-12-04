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


def admit_shared_settings_bundle(root, context, app_inputs, native_run):
    root = Path(root)
    previous = root / "build/artifacts/runtime27-hosted"
    result_path = previous / "RESULT.json"
    result = handoff.read_json(result_path)
    require(result.get("context") == context and result.get("owned_cleanup") == "PASS",
            "Reuse requires the completed original hosted owner's exact context and cleanup")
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


class Producer:
    def __init__(self, *, debug_admission=None, shared_settings=False):
        require(sys.platform == "darwin", "Execute only against actual Apple native products")
        require(not OUT.exists(), "Keep the previous hosted attempt and its raw results")
        self.shared_settings_cases = shared_settings_selection(ROOT) if shared_settings else []
        OUT.mkdir(parents=True)
        self.controller = runtime27_interruption.InterruptController().install()
        self.report = {"status": "FAIL", "native_ui_acceptance": False, "full_release_acceptance": False}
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
        projection = projected_test_run(original, destination, PRODUCTS, APP, str(uuid.uuid4()),
                                        commentary_locator_json=commentary["locator_json"] if commentary else None)
        handoff.write_json(OUT / (label + "-test-inputs.json"), projection)
        (OUT / destination.name).write_bytes(destination.read_bytes())
        result = OUT / (label + ".xcresult")
        command = ["xcodebuild", "test-without-building", "-xctestrun", str(destination),
            "-destination", "platform=iOS Simulator,id=" + self.udid,
            "-parallel-testing-enabled", "NO", "-maximum-concurrent-test-simulator-destinations", "1",
            "-resultBundlePath", str(result), *["-only-testing:" + TARGET + "/" + case for case in cases]]
        self.run(command, label + "-test", 1800 if label == "menus" else 600)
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

    def execute(self):
        debug = module("runtime27-debug-consumer.py") if self.debug_admission is not None else None
        context = (debug["debug_context"](ROOT, self.debug_admission) if debug is not None else handoff.context(ROOT))
        self.report["context"] = context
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
        executable = APP / plistlib.loads((APP / "Info.plist").read_bytes())["CFBundleExecutable"]
        self.report["original_signed_app_executable_sha256"] = digest(executable)
        original_ui = list(PRODUCTS.glob("Maktabah-iOS_iphonesimulator*-arm64.xctestrun"))
        require(len(original_ui) == 1, "Require the unchanged original native UI test-run file")
        ui_bytes = original_ui[0].read_bytes()
        if self.shared_settings_cases:
            self.execute_shared_settings(context, debug, before, original_ui[0], ui_bytes)
            return
        self.before_project_sha256 = digest(ROOT / "Maktabah.xcodeproj/project.pbxproj")
        self.projected = True
        self.run([sys.executable, "Scripts/CI/original-editor-hosted-tests.py", "prepare", "--evidence",
                  str((OUT / "project-projection").relative_to(ROOT)), *projection_arguments],
                 "prepare-original-hosted-imports", 900 if debug is not None else 180)
        self.run(["xcodebuild", "build-for-testing", "-workspace", "Maktabah.xcworkspace", "-scheme", TARGET,
            "-clonedSourcePackagesDirPath", "build/SourcePackages", "-configuration", "Debug",
            "-destination", "generic/platform=iOS Simulator", "-derivedDataPath", "build/DerivedData",
            "-disableAutomaticPackageResolution", "-onlyUsePackageVersionsFromResolvedFile", "-jobs", "2",
            "CODE_SIGNING_ALLOWED=YES", "CODE_SIGNING_REQUIRED=YES", "CODE_SIGN_IDENTITY=-",
            "ARCHS=arm64", "ONLY_ACTIVE_ARCH=YES", "ENABLE_USER_SCRIPT_SANDBOXING=NO",
            "RCT_NO_LAUNCH_PACKAGER=1", "SKIP_BUNDLING=1", "FAIL_ON_MISSING_BUNDLE=1"], "build-real-hosted-tests", 2400)
        require(immutable_app_inputs(APP) == before and original_ui[0].read_bytes() == ui_bytes,
                "Hosted compilation changed original app executable/resources or the UI test-run file")
        self.run(["codesign", "--verify", "--deep", "--strict", str(APP)], "verify-hosted-app-signature", 120)
        require(self.app_entitlements("hosted-app-entitlements") == before_entitlements,
                "Hosted compilation changed original app entitlements")
        self.report["hosted_signed_app_executable_sha256"] = digest(executable)
        self.restore_project()
        candidates = list(PRODUCTS.glob(TARGET + "_iphonesimulator*-arm64.xctestrun"))
        require(len(candidates) == 1, "Require the actual Xcode-generated native-test scheme product")
        build_receipt = {"status": "ORIGINAL_HOSTED_TEST_BUILD_PASS", "source_sha": context["checkout_sha"],
            "original_app_inputs": before, "original_ui_xctestrun_unchanged": True,
            "native_xctestrun": evidence(candidates[0]), "native_ui_acceptance": False,
            "native_bundle_inputs": handoff.inventory(ROOT, [APP / "PlugIns" / (TARGET + ".xctest")]),
            "main_jsbundle_sha256": digest(APP / "main.jsbundle")}
        handoff.write_json(OUT / "hosted-build-receipt.json", build_receipt)
        self.report["hosted_build_receipt"] = evidence(OUT / "hosted-build-receipt.json")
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
            if self.udid:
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
    args = parser.parse_args(argv)
    require(not args.shared_settings or args.debug_admission,
            "SharedSettings8 reuse requires explicit original Debug admission")
    return args


def main():
    global OUT
    args = arguments()
    if args.shared_settings:
        OUT = ROOT / "build/artifacts/runtime27-shared-settings"
    producer = Producer(debug_admission=args.debug_admission, shared_settings=args.shared_settings)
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
    return 0 if producer.report["status"] == expected else 1


if __name__ == "__main__":
    raise SystemExit(main())
