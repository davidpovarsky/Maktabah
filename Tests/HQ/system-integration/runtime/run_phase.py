#!/usr/bin/env python3
"""Run additional real system surfaces on the original production worker's iPad.

Called after the original full-v40 installer, before its Release upgrade. Uses
the original app/hosted/UI products and original strict XCTest verifiers. No
build, simulator creation, database replacement or direct Intent.perform call.
"""
import argparse
import base64
import copy
import importlib.util
import json
import os
from pathlib import Path
import plistlib
import runpy
import shutil
import subprocess
import sys
import threading
import time
import uuid

from runtime_policy import (BACKENDS, BUNDLE, MANIFEST, NATIVE_CASE, OUTPUT, V40_SHA,
    HOSTED_INPUT_SECONDS, HOSTED_VERIFICATION_SECONDS, RUNTIME_SOURCES, digest,
    localized_value, orchestration_budget, plan, record, require, required_catalogs,
    runtime_sources, source_bindings, validate_read_action_inputs, verify_share_surface_admission, verify_result)


def write(path, value):
    path = Path(path); path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(json.dumps(value, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")


def load(path, name):
    spec = importlib.util.spec_from_file_location(name, path)
    module = importlib.util.module_from_spec(spec); sys.modules[name] = module
    spec.loader.exec_module(module)
    return module


def image_manifest(bundle):
    """Actual complete original bundle bytes, excluding only OS container metadata."""
    bundle = Path(bundle)
    rows = {}
    for path in sorted(bundle.rglob("*")):
        relative = path.relative_to(bundle).as_posix()
        if relative == ".com.apple.mobile_container_manager.metadata.plist":
            continue
        if path.is_symlink():
            rows[relative] = {"link": str(path.readlink())}
        elif path.is_file():
            rows[relative] = {"bytes": path.stat().st_size, "sha256": digest(path)}
    require(rows and "Info.plist" in rows, "Missing actual native bundle")
    return rows


class ProcessObservation:
    """Bounded real host process observations, never a simulated process result.

    ps uses executable paths only, not arguments/environment. Samples supplement
    real XCUIApplication state and the actual OS dispatch; they are not claimed
    as a proof that an arbitrarily short process could never have existed.
    """
    def __init__(self, app, output):
        self.app, self.output = str(app), Path(output)
        self.device_data = self.app.split("/data/", 1)[0] + "/data/"
        self.bundle_directory = Path(app).name
        self.stop = threading.Event(); self.samples = []; self.error = None
        self.thread = threading.Thread(target=self.observe, daemon=True)

    def observe(self):
        try:
            while not self.stop.is_set():
                output = subprocess.run(["/bin/ps", "-axo", "pid=,ppid=,comm="],
                    check=True, capture_output=True, text=True, timeout=5).stdout
                # XCTest may reinstall the same admitted bundle into a new UUID
                # container. Keep observations across that normal OS operation.
                rows = [line.strip() for line in output.splitlines()
                        if self.device_data in line and "/" + self.bundle_directory + "/" in line]
                self.samples.append({"monotonicSeconds": time.monotonic(), "processes": rows})
                self.stop.wait(0.1)
        except BaseException as error:
            self.error = str(error)

    def __enter__(self):
        self.thread.start(); return self

    def __exit__(self, *_):
        self.stop.set(); self.thread.join(timeout=6)
        write(self.output, {"version": 1, "actualApplicationPath": self.app,
            "deviceDataPath": self.device_data, "bundleDirectoryName": self.bundle_directory,
            "intervalMilliseconds": 100, "samples": self.samples, "error": self.error,
            "scope": "Actual OS process path samples; combine with XCTest dispatch/state and native logs. No continuous-lifetime claim."})
        require(not self.thread.is_alive() and self.error is None and self.samples,
                "Could not retain actual OS process observation")


class Producer:
    def __init__(self, args):
        self.repo = args.repo.resolve(strict=True); self.build = self.repo / "build"
        self.output = self.build / OUTPUT
        require(not self.output.exists(), "Retain earlier native evidence; use a fresh original production attempt")
        self.output.mkdir(parents=True)
        self.udid = str(uuid.UUID(args.simulator)).upper()
        self.installation = args.installation_report.resolve(strict=True)
        sys.path.insert(0, str(self.repo / "Scripts/CI"))
        self.original = load(self.repo / "Scripts/CI/production-study-v40-ui.py", "system_original_study_runner")
        _, self.core = self.original.load_core()
        self.transfer = load(self.repo / "Scripts/CI/runtime27_release_handoff.py", "system_original_handoff")
        self.hosted = load(self.repo / "Scripts/CI/runtime27_hosted_inputs.py", "system_original_hosted_inputs")
        self.phase = plan(self.repo)
        require(self.phase is not None, "Main-only release does not invoke system surface production")
        self.revision = self.capture(["git", "rev-parse", "HEAD"], "source-revision").strip()
        require(self.revision == os.environ.get("EXPECTED_CHECKOUT_SHA"), "Require immutable original release checkout")
        self.report = {"version": 2, "status": "FAIL", "sourceRevision": self.revision,
            "plan": self.phase, "simulatorUDID": self.udid, "nativeUIAcceptance": False,
            "fullReleaseAcceptance": False, "originalInputs": [], "cases": [],
            "orchestrationBudget": orchestration_budget(self.repo)}
        self.products = self.build / "DerivedData/Build/Products"
        self.app = self.products / "Debug-iphonesimulator/Maktabah.app"
        self.temporary_tests = {}; self.host = None; self.host_log = None; self.language_before = None
        self.hanlin = None; self.fresh_simulator_owner = args.fresh_simulator_owner

    def run(self, command, label, timeout, environment=None):
        attempt = {"command": command, "status": "RUNNING", "startedAt": time.time(), "timeoutSeconds": timeout}
        receipt = self.output / (label + "-attempt.json")
        write(receipt, attempt)
        try:
            code = self.core.bounded(command, self.output / (label + ".log"), timeout,
                                     environment or os.environ.copy())
            attempt.update(status="FINISHED", exitCode=code)
            require(code == 0, "Original command failed: " + label)
            return code
        except BaseException as error:
            attempt.update(status="FAILED", error=type(error).__name__ + ": " + str(error))
            raise
        finally:
            attempt["finishedAt"] = time.time(); write(receipt, attempt)

    def capture(self, command, label, timeout=90):
        result = subprocess.run(command, cwd=self.repo, check=True, capture_output=True,
                                text=True, timeout=timeout)
        (self.output / (label + ".txt")).write_text(result.stdout, encoding="utf-8")
        return result.stdout

    def container(self, kind="data"):
        path = Path(self.capture(["xcrun", "simctl", "get_app_container", self.udid, BUNDLE, kind],
                                 "container-" + kind)).resolve(strict=True)
        require("/CoreSimulator/Devices/" + self.udid + "/data/" in str(path), "Wrong original simulator owner")
        return path

    def current_application(self):
        path = self.container("app")
        if path != self.installed_app:
            require(image_manifest(path) == self.built_image,
                    "XCTest reinstalled a different application or extension image")
            self.installed_app = path
        return path

    def admission(self):
        for index, relative in enumerate(runtime_sources(self.repo)):
            expected = self.capture(["git", "rev-parse", "HEAD:" + relative], "source-blob-" + str(index)).strip()
            actual = self.capture(["git", "hash-object", "--no-filters", "--", relative], "source-working-" + str(index)).strip()
            require(actual == expected, "Actual native runtime source differs from its frozen checkout: " + relative)
        self.runtime_sources = source_bindings(self.repo)
        self.handoff = json.loads((self.build / "runtime27-handoff/imported-build.json").read_bytes())
        self.transfer.verify_products(self.repo, self.handoff)
        self.ui_test_run = self.transfer.original_xctestrun(self.repo, self.handoff)
        actual = json.loads((self.build / "hq-stage2/result.json").read_bytes())
        require(actual.get("status") == "SIMULATOR_BUILD_FOR_REAL_UI_PASS"
                and actual.get("checkout_sha") == self.revision, "No genuine original matching UI build")
        original = runpy.run_path(str(self.repo / "Scripts/CI/hq-stage2-focused-apple.py"))
        original["verify_actual_sources"](actual)
        self.core.verify_qualified_sdk(actual)
        hosted_build = json.loads((self.build / "artifacts/runtime27-hosted/hosted-build-receipt.json").read_bytes())
        require(hosted_build.get("status") == "ORIGINAL_HOSTED_TEST_BUILD_PASS"
                and hosted_build.get("source_sha") == self.revision, "No genuine original hosted-test product")
        native = list(self.products.glob("Maktabah-iOSNativeTests_iphonesimulator*-arm64.xctestrun"))
        require(len(native) == 1 and digest(native[0]) == hosted_build["native_xctestrun"]["sha256"],
                "Hosted input must use the already-built original native test-run file")
        self.native_test_run = native[0]
        self.installed_app = self.container("app"); self.data_container = self.container()
        built, installed = image_manifest(self.app), image_manifest(self.installed_app)
        require(built == installed, "Actual installed app/extension/resource bytes differ from original products")
        self.built_image = built
        info = plistlib.loads((self.installed_app / "Info.plist").read_bytes())
        require(info.get("CFBundleIdentifier") == BUNDLE, "Wrong containing application")
        manifest = json.loads((self.repo / MANIFEST).read_bytes())
        self.extensions = {}
        for target in manifest["targets"]:
            matches = [p for parent in ["PlugIns", "Extensions"] for p in (self.installed_app / parent).glob("*.appex")
                       if plistlib.loads((p / "Info.plist").read_bytes()).get("CFBundleIdentifier") == target["bundleIdentifier"]]
            require(len(matches) == 1, "Missing or duplicate actual shipping extension: " + target["name"])
            self.extensions[target["name"]] = matches[0]
        share = self.phase.get("shareSurface")
        share_evidence = None
        if share is not None:
            path = self.extensions["MaktabahShare"] / "Info.plist"
            require(path.is_file() and not path.is_symlink()
                    and path.resolve().is_relative_to(self.installed_app.resolve())
                    and 0 < path.stat().st_size <= 1_048_576, "Missing bounded owned Share metadata")
            raw = path.read_bytes()
            # Retain exact compiled bytes inline in the already retained admission
            # record, preserving the original private evidence packet closure.
            share_evidence = {"source": share, "imagePath": path.relative_to(self.installed_app).as_posix(),
                "infoBase64": base64.b64encode(raw).decode("ascii"), "bytes": len(raw), "sha256": digest(path)}
        install = json.loads(self.installation.read_bytes())
        require(install.get("passed") is True and install.get("profileID") == "production"
                and install.get("shaMatched") is True and install.get("quickCheck", "").lower() == "ok"
                and install.get("bookCount") == 8259, "Require the actual original full-v40 native installation")
        self.database = Path(install["finalPath"]).resolve(strict=True)
        require("/CoreSimulator/Devices/" + self.udid + "/data/" in str(self.database), "Wrong corpus owner")
        require(self.database.stat().st_size == 4_355_063_808 and digest(self.database) == V40_SHA,
                "Actual installed v40 corpus bytes differ")
        self.database_stat = self.database.stat()
        devices = json.loads(self.capture(["xcrun", "simctl", "list", "devices", "-j"], "actual-device"))["devices"]
        device = [row for rows in devices.values() for row in rows if row.get("udid") == self.udid]
        require(len(device) == 1 and device[0].get("state") == "Booted", "Original owned simulator is not booted")
        runtime_id = next(key for key, rows in devices.items() if any(row.get("udid") == self.udid for row in rows))
        runtimes = json.loads(self.capture(["xcrun", "simctl", "list", "runtimes", "-j"], "actual-runtime"))["runtimes"]
        runtime = next(row for row in runtimes if row["identifier"] == runtime_id)
        self.admitted_runtime = runtime
        sdk = self.capture(["xcrun", "--sdk", "iphonesimulator", "--show-sdk-version"], "actual-sdk").strip()
        require(runtime["version"].split(".")[:2] == sdk.split(".")[:2] and sdk.split(".")[0] == "27",
                "Original runtime must match the actual SDK")
        self.report["osVersion"] = runtime["version"]
        value = {"sourceRevision": self.revision, "simulatorUDID": self.udid,
            "originalBuildStatus": actual["status"], "profile": "production",
            "runtimeSources": self.runtime_sources, "shareSurface": share_evidence,
            "builtProducts": built, "installedProducts": installed,
            "extensionTargets": sorted(self.extensions), "actualDevice": device[0], "actualRuntime": runtime,
            "nativeInstallation": install, "corpus": {"databaseSHA256": V40_SHA,
                "bytes": self.database.stat().st_size, "bookCount": 8259, "path": str(self.database)},
            "buildReceipt": record(self.build / "hq-stage2/result.json", self.build),
            "hostedBuildReceipt": record(self.build / "artifacts/runtime27-hosted/hosted-build-receipt.json", self.build)}
        verify_share_surface_admission(value, self.phase)
        write(self.output / "admission.json", value)
        self.report["admission"] = record(self.output / "admission.json", self.build)

    def language(self):
        # Standard simulator preferences, on the already-owned disposable device.
        # The original main app launch language alone does not reach cold extensions.
        raw = self.capture(["xcrun", "simctl", "spawn", self.udid, "defaults", "export", "NSGlobalDomain", "-"],
                           "original-global-preferences")
        self.language_before = plistlib.loads(raw.encode())
        for key, values in [("AppleLanguages", ["-array", "he", "en"]), ("AppleLocale", ["-string", "he_IL"])]:
            self.run(["xcrun", "simctl", "spawn", self.udid, "defaults", "write", "NSGlobalDomain", key, *values],
                     "set-" + key, 30)
        self.run(["xcrun", "simctl", "shutdown", self.udid], "language-shutdown", 120)
        self.run(["xcrun", "simctl", "boot", self.udid], "language-boot", 120)
        self.run(["xcrun", "simctl", "bootstatus", self.udid, "-b"], "language-ready", 900)
        actual = plistlib.loads(self.capture(["xcrun", "simctl", "spawn", self.udid, "defaults", "export", "NSGlobalDomain", "-"],
                                           "actual-global-preferences").encode())
        require(actual.get("AppleLanguages", [None])[0] == "he" and actual.get("AppleLocale") == "he_IL",
                "Actual owned simulator Hebrew preferences did not take effect")
        labels = {}
        def label(name, bundle, catalog, table, key):
            labels[name], _ = localized_value(self.repo, bundle, catalog, table, key)
        for name, key in {"annotationsTab": "Annotations", "editAnnotation": "Edit Annotation",
                          "tagPlaceholder": "tag1, tag2...", "historyTab": "History",
                          "historyTitle": "History & Favorites"}.items():
            label(name, self.installed_app, "Source/Localizable.xcstrings", "Localizable", key)
        if self.phase["phase"] == "R6":
            for name, key in {"hanlinAsk": "Ask about a passage", "hanlinQuestion": "Question",
                              "hanlinPassage": "Passage", "hanlinConnection": "Saved model connection"}.items():
                label(name, self.installed_app,
                    "Source/ChavrusaText/SystemIntegration/Common/SystemIntegration.xcstrings", "SystemIntegration", key)
        for target in ["MaktabahAction", "MaktabahShare"]:
            if target not in self.extensions:
                continue
            bundle = self.extensions[target]
            if target == "MaktabahAction":
                name, catalog = "actionTitle", "Source/ChavrusaText/SystemIntegration/Share/Resources/Action/InfoPlist.xcstrings"
            else:
                surface = self.phase["shareSurface"]
                name, catalog = surface["label"], surface["catalog"]
            label(name, bundle, catalog, "InfoPlist", "CFBundleDisplayName")
            for key in ["query", "search", "cancel", "title", "contents", "related", "useSelection", "clearSelection"]:
                label(key, bundle, "Source/ChavrusaText/SystemIntegration/Common/SystemIntegration.xcstrings",
                      "SystemIntegration", "share." + key)
        self.host_log = (self.output / "foreign-host.log").open("w")
        self.host = subprocess.Popen([sys.executable, str(Path(__file__).with_name("foreign_host.py")),
            "--language", "he", "--receipt", str(self.output / "foreign-host.json")],
            stdout=self.host_log, stderr=subprocess.STDOUT)
        deadline = time.monotonic() + 10
        while not (self.output / "foreign-host.json").exists():
            require(self.host.poll() is None and time.monotonic() < deadline, "Real Safari loopback input host did not start")
            time.sleep(0.05)
        self.host_receipt = json.loads((self.output / "foreign-host.json").read_bytes())
        labels["foreignSelect"] = self.host_receipt["labels"]["select"]
        labels["foreignReturned"] = self.host_receipt["labels"]["returned"]
        compiled, retained = [], {}
        bundles = {BUNDLE: self.installed_app}
        bundles.update({plistlib.loads((path / "Info.plist").read_bytes())["CFBundleIdentifier"]: path
                        for path in self.extensions.values()})
        for number, (identifier, contract) in enumerate(required_catalogs(self.repo).items()):
            bundle = bundles[contract["bundleIdentifier"]]
            path = bundle / "he.lproj" / (contract["table"] + ".strings")
            actual_catalog = plistlib.loads(path.read_bytes())
            require(all(actual_catalog.get(key) == value for key, value in contract["values"].items()),
                    "Actual shipping Hebrew catalog differs: " + identifier)
            destination = self.output / "compiled-he" / (str(number) + "-" + path.name)
            destination.parent.mkdir(parents=True, exist_ok=True); shutil.copyfile(path, destination)
            compiled.append({"path": str(destination), "sha256": digest(destination)})
            retained[identifier] = {"source": contract, "compiled": record(destination, self.build)}
        self.language_value = {"identifier": "he", "locale": "he_IL", "direction": "rightToLeft",
            "labels": labels, "systemLabels": {"share": "שתף", "more": "עוד", "back": "חזרה"},
            "compiledCatalogs": compiled, "resourceEvidence": retained,
            "actualGlobalLanguages": actual["AppleLanguages"],
            "systemLabelContract": "Hebrew iOS27 native controls; actual exact visible controls required, no English fallback"}
        if self.phase["phase"] == "R6":
            from hanlin_runtime_evidence import retain_system_ui_labels
            system_labels, system_evidence = retain_system_ui_labels(self)
            self.language_value["systemLabels"].update(system_labels)
            self.language_value["r6SystemUI"] = system_evidence
        write(self.output / "language.json", self.language_value)
        self.report["language"] = record(self.output / "language.json", self.build)

    def original_input(self, backend):
        run_id = str(uuid.uuid4())
        destination = self.products / ("SystemSurface-" + run_id + ".xctestrun")
        projected = self.hosted.projected_test_run(self.native_test_run, destination, self.products, self.app, str(uuid.uuid4()))
        self.temporary_tests[destination] = digest(destination)
        document = plistlib.loads(destination.read_bytes()); target = self.hosted.native_target(document)
        target["EnvironmentVariables"].update(SYSTEM_SURFACE_INPUT_RUN_ID=run_id,
            SYSTEM_SURFACE_INPUT_BACKEND=backend, SYSTEM_SURFACE_SOURCE_REVISION=self.revision,
            SYSTEM_SURFACE_PHASE=self.phase["phase"])
        target["CommandLineArguments"] += ["-libraryReaderTextMode.v1", "source"]
        destination.write_bytes(plistlib.dumps(document, sort_keys=True))
        self.temporary_tests[destination] = digest(destination)
        local = self.output / ("original-" + backend); local.mkdir()
        shutil.copyfile(destination, local / "actual.xctestrun")
        write(local / "projection.json", {**projected, "actualSHA256": digest(destination),
            "extraEnvironmentKeys": ["SYSTEM_SURFACE_INPUT_RUN_ID", "SYSTEM_SURFACE_INPUT_BACKEND",
                                     "SYSTEM_SURFACE_SOURCE_REVISION", "SYSTEM_SURFACE_PHASE"],
            "originalReaderMode": "source"})
        result = local / "original.xcresult"
        label = "input-" + backend
        command = ["xcodebuild", "test-without-building", "-xctestrun", str(destination),
            "-destination", "platform=iOS Simulator,id=" + self.udid, "-parallel-testing-enabled", "NO",
            "-maximum-concurrent-test-simulator-destinations", "1", "-resultBundlePath", str(result),
            "-only-testing:Maktabah-iOSNativeTests/" + NATIVE_CASE]
        self.run(command, label, HOSTED_INPUT_SECONDS)
        self.current_application()
        verification = local / "hosted-verification.json"
        self.run([sys.executable, "Scripts/CI/verify-hosted-native-xctest.py", "--xcresult", str(result),
            "--log", str(self.output / (label + ".log")), "--required-case", NATIVE_CASE,
            "--expected-device", self.udid, "--out", str(verification)], label + "-verify", HOSTED_VERIFICATION_SECONDS)
        container = self.container()
        path = container / "Documents/SystemSurfaceRuntimeInputs" / run_id / "RESULT.json"
        require(path.is_file() and not path.is_symlink() and path.stat().st_size <= 16_777_216,
                "Missing original owner export from the actual application")
        copied = local / "original-input.json"; shutil.copyfile(path, copied)
        source = json.loads(copied.read_bytes())
        require(source.get("status") == "ORIGINAL_OWNER_INPUT_EXPORTED" and source.get("backend") == backend
                and source.get("sourceRevision") == self.revision and source.get("runID") == run_id,
                "Original backend input is unavailable or belongs to another invocation")
        validate_read_action_inputs(source, require_compact=self.phase.get("shareSurface") is not None)
        raw = {"summary": record(verification.with_name(verification.stem + ".summary.json"), self.build),
               "tests": record(verification.with_name(verification.stem + ".tests.json"), self.build),
               "log": record(self.output / (label + ".log"), self.build)}
        self.report["originalInputs"].append({"backend": backend, "input": record(copied, self.build),
            "hostedVerification": record(verification, self.build), "hostedRaw": raw})
        return source, copied

    def execute_case(self, case, original, original_path, index):
        root = Path(original["sharedUserDataRoot"]).resolve(strict=True)
        require("/CoreSimulator/Devices/" + self.udid + "/data/" in str(root)
                and str(root).endswith("/SystemUserData/v1"), "Original app group owner differs")
        value = {"version": 2, "phase": self.phase["phase"], "sourceRevision": self.revision,
            "simulatorUDID": self.udid, "hostURL": self.host_receipt["hostURL"],
            "sharedUserDataRoot": str(root), "source": original["source"], "spotlight": original.get("spotlight"),
            "readActions": original["readActions"], "language": self.language_value,
            "installationReport": {"path": str(self.installation), "sha256": digest(self.installation)},
            "provenance": {"path": str(original_path), "sha256": digest(original_path)}}
        if case["phase"] == "R6":
            require(self.hanlin is not None and self.hanlin.peer is not None, "No admitted real HTTPS peer")
            value["hanlin"] = self.hanlin.peer.add_case(case, original)
        parent = self.output / ("case-" + str(index).zfill(2)); parent.mkdir()
        incoming = parent / "runtime-input.json"; write(incoming, value)
        env = os.environ.copy(); env["TEST_RUNNER_SYSTEM_INTEGRATION_RUNTIME_INPUT"] = str(incoming)
        env["TEST_RUNNER_RUNTIME27_RECORD_CONFIGURATION"] = "1"
        result_dir = parent / "native"
        with ProcessObservation(self.installed_app, parent / "os-process-observation.json"):
            result = self.original.run_original_case(self.core, self.ui_test_run, self.udid,
                case["selector"], case["allowanceSeconds"], result_dir, env)
        self.current_application()
        require(result.get("passed") is True, "Actual native system case failed: " + case["id"])
        captures = [p for p in sorted((result_dir / "captures").rglob("*")) if p.is_file()]
        # The original workflow retains MP4 in its separate captures artifact.
        # The final gate downloads the main evidence artifact only. Mandatory
        # screenshots, hierarchy, input and selection witnesses stay there;
        # optional recordings never substitute for those retained witnesses.
        attachments = [record(p, self.build) for p in captures if p.suffix.lower() != ".mp4"]
        recordings = [record(p, self.build) for p in captures if p.suffix.lower() == ".mp4"]
        require(attachments, "Actual native case exported no hierarchy/screenshot/input captures")
        self.report["cases"].append({"id": case["id"], "status": "EXECUTED_PASS",
            "xcodebuildExit": result["xcodebuild_exit"], "runtimeInput": record(incoming, self.build),
            "summary": record(result_dir / "zero-skip.summary.json", self.build),
            "tests": record(result_dir / "zero-skip.tests.json", self.build),
            "log": record(result_dir / "original-ui.log", self.build), "attachments": attachments,
            "optionalRecordings": {"artifact": "runtime27-release-production-captures", "files": recordings,
                "scope": "Supplementary visual custody; not required or credited by the main evidence gate"},
            "processObservation": record(parent / "os-process-observation.json", self.build)})
        if case["phase"] == "R6":
            observed = self.hanlin.peer.output / value["hanlin"]["token"] / "observation.json"
            require(self.hanlin.peer.snapshot(value["hanlin"]["token"])["activeRequests"] == 0,
                    "The original HTTPS request remains active after its native case")
            self.report["cases"][-1]["hanlinObservation"] = record(observed, self.build)
        write(self.output / "RESULT.json", self.report)

    def finish(self):
        errors = []
        if self.hanlin is not None:
            try:
                self.hanlin.close()
                self.report["hanlinFixtureCleaned"] = True
            except Exception as error:
                errors.append("R6 HTTPS fixture: " + str(error))
        try:
            if self.host is not None:
                self.host.terminate()
                try: self.host.wait(timeout=5)
                except subprocess.TimeoutExpired:
                    self.host.kill(); self.host.wait(timeout=5)
        except Exception as error:
            errors.append("foreign host: " + str(error))
        finally:
            if self.host_log is not None:
                self.host_log.close()
        for path, expected in self.temporary_tests.items():
            try:
                require(path.is_file() and digest(path) == expected, "Owned generated test-run changed; preserved it")
                path.unlink()
            except Exception as error:
                errors.append("owned test-run: " + str(error))
        if self.language_before is not None:
            try:
                for key in ("AppleLanguages", "AppleLocale"):
                    value = self.language_before.get(key)
                    if value is None:
                        subprocess.run(["xcrun", "simctl", "spawn", self.udid, "defaults", "delete", "NSGlobalDomain", key],
                                       check=False, capture_output=True, timeout=30)
                    else:
                        values = ["-array", *value] if isinstance(value, list) else ["-string", value]
                        self.run(["xcrun", "simctl", "spawn", self.udid, "defaults", "write", "NSGlobalDomain", key, *values],
                                 "restore-" + key, 30)
                actual = plistlib.loads(self.capture(["xcrun", "simctl", "spawn", self.udid, "defaults", "export", "NSGlobalDomain", "-"],
                                                   "restored-global-preferences").encode())
                require(all(actual.get(k) == self.language_before.get(k) for k in ("AppleLanguages", "AppleLocale")),
                        "Original simulator language preferences were not restored")
                self.report["originalLanguagePreferencesRestored"] = True
            except Exception as error:
                errors.append("original language preferences: " + str(error))
        if hasattr(self, "handoff"):
            try: self.transfer.verify_products(self.repo, self.handoff)
            except Exception as error: errors.append("original build custody: " + str(error))
        require(not errors, "; ".join(errors))

    def execute(self):
        try:
            self.admission(); self.language()
            if self.phase["phase"] == "R6":
                from hanlin_runtime_evidence import RuntimeTransport
                self.hanlin = RuntimeTransport(self, self.fresh_simulator_owner)
            originals = {}
            for backend in BACKENDS:
                try: originals[backend] = self.original_input(backend)
                except Exception as error:
                    self.report.setdefault("unavailableOriginalInputs", []).append(
                        {"backend": backend, "status": "FAIL", "error": type(error).__name__ + ": " + str(error)})
                    write(self.output / "RESULT.json", self.report)
            for index, case in enumerate(self.phase["cases"]):
                if case["backend"] not in originals:
                    self.report.setdefault("unexecutedCases", []).append(
                        {"id": case["id"], "status": "BLOCKED", "reason": "Original backend input is unavailable"})
                    continue
                try: self.execute_case(case, *originals[case["backend"]], index)
                except Exception as error:
                    self.report.setdefault("failedCases", []).append(
                        {"id": case["id"], "status": "FAIL", "error": type(error).__name__ + ": " + str(error)})
                    write(self.output / "RESULT.json", self.report)
            require(not self.report.get("unavailableOriginalInputs") and not self.report.get("unexecutedCases")
                    and not self.report.get("failedCases"), "One or more required original backend/system cases did not pass")
            require(image_manifest(self.current_application()) == image_manifest(self.app),
                    "Installed original images/resources changed during system acceptance")
            require(self.database.stat().st_size == self.database_stat.st_size
                    and self.database.stat().st_mtime_ns == self.database_stat.st_mtime_ns,
                    "Actual original corpus changed during acceptance")
            require(source_bindings(self.repo) == self.runtime_sources, "Native runtime sources changed during execution")
            self.report.update(status="SYSTEM_SURFACES_EXECUTED_PASS", nativeUIAcceptance=True)
        except BaseException as error:
            self.report.update(status="FAIL", error=type(error).__name__ + ": " + str(error))
            raise
        finally:
            try: self.finish()
            except BaseException as error:
                self.report.update(status="FAIL", cleanupError=str(error)); raise
            finally: write(self.output / "RESULT.json", self.report)
        ui = runpy.run_path(str(self.repo / "tools/verify_xcresult_zero_skips.py"))["verify"]
        hosted = runpy.run_path(str(self.repo / "Scripts/CI/verify-hosted-native-xctest.py"))["verify"]
        try:
            checked = verify_result(self.build, self.repo, self.revision, ui, hosted)
        except BaseException as error:
            self.report.update(status="FAIL", nativeUIAcceptance=False,
                               verificationError=type(error).__name__ + ": " + str(error))
            write(self.output / "RESULT.json", self.report)
            raise
        write(self.output / "verified.json", checked)
        return checked


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--repo", type=Path, required=True)
    parser.add_argument("--simulator", required=True)
    parser.add_argument("--installation-report", type=Path, required=True)
    parser.add_argument("--fresh-simulator-owner", type=Path)
    args = parser.parse_args()
    require(sys.platform == "darwin", "Native system execution requires the original Apple worker")
    result = Producer(args).execute()
    print(json.dumps(result))


if __name__ == "__main__":
    main()
