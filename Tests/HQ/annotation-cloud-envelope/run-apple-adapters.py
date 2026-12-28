#!/usr/bin/env python3
"""Actual Apple object/compiler checks plus exact replay/owned-cloud controls.

No Anytype session, original renderer, live CloudKit account/service or original
application is executed. Cloud48 declarations and validators are reused whole.
"""
from pathlib import Path
import argparse
import datetime
import hashlib
import importlib.util
import json
import os
import platform
import posixpath
import re
import shutil
import signal
import subprocess
import sys
import time

BASE = "Source/ChavrusaText/Annotations/LocalEditor/"
HERE = "Tests/HQ/annotation-cloud-envelope/"
PARSE = [BASE + name for name in (
    "AnnotationCloudEnvelope.swift", "AnnotationCloudEnvelopeStore.swift",
    "AnnotationCloudEnvelopeCloudKit.swift", "AnnotationOriginalEditorReplayInventory.swift",
    "AnnotationOriginalEditorReplay.swift", "AnnotationOriginalEditorReplayUI.swift",
    "AnnotationOriginalEditorReceive.swift", "AnnotationOriginalEditorMount.swift",
    "AnnotationOriginalEditorLifecycleUI.swift", "AnnotationOriginalEditorProductionUI.swift",
    "AnnotationCloudConflictReviewUI.swift", "AnnotationLocalEditorPersistence.swift",
    "AnnotationLocalEditorCloudOwnership.swift", "AnnotationLocalEditorCloudKit.swift")]
PARSE += [
    "Source/ChavrusaText/Annotations/Exchange/AnnotationExchangeIdentity.swift",
    "Source/ChavrusaText/Annotations/Exchange/AnnotationExchangeLedger.swift",
    "Source/ChavrusaText/NotesSync/AnnotationSyncQueue.swift",
    "Source/Features/Annotations/Database/AnnotationRepository.swift",
    "Source/Features/Annotations/Database/AnnotationStore.swift",
    "Source/Core/Database/CloudKitSyncManager.swift",
    "Source/Core/CloudKit/CloudKitCoreManager.swift",
    "Source/Core/Configuration/NetworkMonitor.swift", "Source/UI/iOS/MaayanotApp.swift",
    "Source/ChavrusaText/UIRoutingHost/Integration/MaayanotNativeRoutingHost.swift",
]


def sha(path):
    return hashlib.sha256(path.read_bytes()).hexdigest()


def load(path, name):
    spec = importlib.util.spec_from_file_location(name, path)
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


def verify_pbx(path):
    value = json.loads(path.read_text())
    objects = value["objects"]
    main = objects[value["rootObject"]]["mainGroup"]
    parents = {}
    for key, obj in objects.items():
        for child in obj.get("children", []):
            parents.setdefault(child, []).append(key)

    def resolve(key, seen=frozenset()):
        if key in seen:
            raise ValueError("PBX group cycle")
        obj = objects[key]
        part = obj.get("path", "")
        if obj.get("sourceTree") == "SOURCE_ROOT" or key == main:
            return posixpath.normpath(part)
        if obj.get("sourceTree") != "<group>" or len(parents.get(key, [])) != 1:
            raise ValueError("Ambiguous/noncanonical PBX parent")
        return posixpath.normpath(posixpath.join(resolve(parents[key][0], seen | {key}), part))

    def memberships(path):
        refs = [key for key, obj in objects.items() if obj.get("isa") == "PBXFileReference"
                and obj.get("path", "").endswith("/" + Path(path).name)]
        refs = [key for key in refs if resolve(key) == path]
        if len(refs) != 1:
            raise ValueError("Exact-one canonical file reference required: " + path)
        ref = refs[0]
        builds = {key for key, obj in objects.items() if obj.get("isa") == "PBXBuildFile" and obj.get("fileRef") == ref}
        found = []
        used = set()
        for key, target in objects.items():
            if target.get("isa") != "PBXNativeTarget":
                continue
            count = 0
            for phase in target.get("buildPhases", []):
                if objects[phase].get("isa") != "PBXSourcesBuildPhase":
                    continue
                for entry in objects[phase].get("files", []):
                    if entry in builds:
                        count += 1; used.add(entry)
            if count:
                if count != 1:
                    raise ValueError("Duplicate source target membership: " + path)
                found.append(key)
        if not found or used != builds or len(builds) != len(found):
            raise ValueError("Missing/orphan source membership: " + path)
        return {"file_ref": ref, "targets": sorted(found)}

    shared = memberships(BASE + "AnnotationLocalEditorCloudKit.swift")["targets"]
    ios = memberships(BASE + "AnnotationOriginalEditorProductionUI.swift")["targets"]
    if len(shared) != 3 or len(ios) != 1:
        raise ValueError("Original shared/iOS membership reference changed")
    result = {}
    for name in ("AnnotationCloudEnvelope.swift", "AnnotationCloudEnvelopeStore.swift",
                 "AnnotationCloudEnvelopeCloudKit.swift", "AnnotationOriginalEditorReplayInventory.swift",
                 "AnnotationOriginalEditorReplay.swift", "AnnotationOriginalEditorReplayUI.swift",
                 "AnnotationCloudConflictReviewUI.swift"):
        path = BASE + name
        result[path] = memberships(path)
        expected = ios if name in ("AnnotationOriginalEditorReplay.swift", "AnnotationOriginalEditorReplayUI.swift",
                                  "AnnotationCloudConflictReviewUI.swift") else shared
        if result[path]["targets"] != expected:
            raise ValueError("New source differs from its exact original target set: " + path)
    return result


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--source-root", type=Path, required=True)
    parser.add_argument("--evidence", type=Path, required=True)
    parser.add_argument("--reuse-adapters-one", action="store_true",
                        help="Reuse only exact independently passed inputs from retained run 46270616041")
    args = parser.parse_args()
    root, out = args.source_root.resolve(), args.evidence.resolve()
    out.mkdir(parents=True, exist_ok=False)
    report = {"status": "FAILED", "scope": "APPLE_CLOUDKIT_OBJECTS_AND_EXACT_REPLAY_CLOUD_OWNERSHIP_COMPONENTS",
        "started": datetime.datetime.now(datetime.timezone.utc).isoformat(), "host": platform.platform(),
        "native_execution": False, "provider_session_execution": False, "cloudkit_service_execution": False,
        "app_relaunch_execution": False, "commands": [], "stages": {}, "errors": [], "cases": {}}
    inputs = {}
    environment = dict(os.environ)
    environment["CLANG_MODULE_CACHE_PATH"] = str(out / "module-cache")
    environment["SWIFTPM_MODULECACHE_OVERRIDE"] = str(out / "module-cache")

    def owned_bytes():
        return sum(p.stat().st_blocks * 512 for p in out.rglob("*") if p.is_file())

    def run(command, name, timeout=120):
        item = {"name": name, "command": command}
        report["commands"].append(item)
        start = time.monotonic()
        if shutil.disk_usage(out).free < 2 * 1024**3:
            raise RuntimeError("Measured 2 GiB reserve unavailable before " + name)
        with (out / (name + ".stdout.log")).open("w") as stdout, (out / (name + ".stderr.log")).open("w") as stderr:
            process = subprocess.Popen(command, cwd=root, env=environment, stdout=stdout, stderr=stderr, start_new_session=True)
            while process.poll() is None:
                if time.monotonic() - start > timeout or shutil.disk_usage(out).free < 2 * 1024**3 or owned_bytes() > 700 * 1024**2:
                    os.killpg(process.pid, signal.SIGTERM)
                    try:
                        process.wait(timeout=10)
                    except subprocess.TimeoutExpired:
                        os.killpg(process.pid, signal.SIGKILL); process.wait()
                    item["stopped_by_owned_capacity_or_timeout_guard"] = True
                    raise RuntimeError(name + " stopped before exceeding the owned budget")
                time.sleep(1)
        item["exit"] = process.returncode; item["seconds"] = time.monotonic() - start
        if process.returncode:
            raise RuntimeError(name + " exit " + str(process.returncode))

    try:
        if sys.platform != "darwin":
            raise RuntimeError("Existing actual Apple SDK required")
        cloud = load(root / "tools/hq-local-annotation-cloud-acceptance.py", "original_cloud48_driver")
        core_driver = load(root / (HERE + "run.py"), "whole_core_envelope_driver")
        generator = load(root / (HERE + "replay-coordinator/generate.py"), "exact_replay_generator")
        paths = set(cloud.source_provenance(root)) | set(PARSE) | set(core_driver.SOURCES)
        paths.update([HERE + "run-apple-adapters.py", HERE + "CloudKitObjectAcceptance.swift",
            HERE + "CloudKitTransportAcceptance.swift", HERE + "run.py",
            HERE + "replay-coordinator/generate.py", HERE + "replay-coordinator/Boundary.swift.in",
            HERE + "replay-coordinator/Acceptance.swift", BASE + "AnnotationOriginalEditorRevision.swift",
            BASE + "OriginalAnnotationEditor.xcstrings"])
        if args.reuse_adapters_one:
            paths.update([HERE + "receipts/adapters-1-result.json", HERE + "receipts/adapters-1-methods.json"])
        inputs = {p: {"sha256": sha(root / p), "bytes": (root / p).stat().st_size} for p in sorted(paths)}
        report["inputs"] = inputs
        (out / "SOURCE_INPUTS.json").write_text(json.dumps(inputs, indent=2) + "\n")
        sdk = subprocess.check_output(["xcrun", "--sdk", "iphonesimulator", "--show-sdk-path"], text=True).strip()
        version = subprocess.check_output(["xcrun", "--sdk", "iphonesimulator", "--show-sdk-version"], text=True).strip()
        if not version.startswith("27."):
            raise RuntimeError("Original runtime27 Apple SDK required")
        swiftc = Path(subprocess.check_output(["xcrun", "--find", "swiftc"], text=True).strip()).resolve()
        report["toolchain"] = {"swift": subprocess.check_output(["xcrun", "swiftc", "--version"], text=True),
            "swiftc": str(swiftc), "swiftc_sha256": sha(swiftc),
            "xcode": subprocess.check_output(["xcodebuild", "-version"], text=True), "ios_sdk": sdk, "ios_sdk_version": version}
        prior = None
        same_toolchain = False
        if args.reuse_adapters_one:
            receipt = root / (HERE + "receipts/adapters-1-result.json")
            methods = root / (HERE + "receipts/adapters-1-methods.json")
            if (sha(receipt) != "b694497348201bdf0aacfa3174a7c3f7850a152cd92fc6a09e2953e81265ef84"
                    or sha(methods) != "6b62e13c871d6d44a52d226c6bf85fb2068c34e77b47c4748d8563cc9ce0e250"):
                raise ValueError("Retained actual Apple evidence bytes differ")
            prior = json.loads(receipt.read_text())
            if prior["source_unchanged"] is not True or any(prior[key] is not False for key in (
                    "native_execution", "provider_session_execution", "cloudkit_service_execution", "app_relaunch_execution")):
                raise ValueError("Prior receipt source or scope boundary differs")
            same_toolchain = all(prior["toolchain"][key] == report["toolchain"][key]
                                 for key in ("swift", "swiftc_sha256", "xcode", "ios_sdk_version"))
            report["reused_evidence"] = {"run_id": 46270616041,
                "source": "56e21b0d006bffd1e75e1e624f4356823e80d2d9",
                "result_sha256": sha(receipt), "methods_sha256": sha(methods),
                "artifact_id": 15314186345,
                "artifact_zip_sha256": "3fcccb807539aeaadf53686d0a77746f4b95342e6f5467b22c9fc97c87286beb",
                "same_actual_apple_toolchain": same_toolchain, "stage_bindings": {}}
            shutil.copyfile(receipt, out / "REUSED_RESULT.json")
            shutil.copyfile(methods, out / "REUSED_SOURCE_METHODS.json")

        def reuse(stage, source_paths):
            if not (prior and same_toolchain and prior["stages"].get(stage) == "PASS"
                    and all(inputs[path] == prior["inputs"].get(path) for path in source_paths)):
                return False
            report["stages"][stage] = "REUSED_PASS"
            report["reused_evidence"]["stage_bindings"][stage] = {path: inputs[path] for path in source_paths}
            return True
        try:
            run(["xcrun", "swiftc", "-frontend", "-parse", "-swift-version", "6", "-target", "arm64-apple-ios27.0-simulator",
                 "-sdk", sdk, *[str(root / p) for p in PARSE]], "composed-ios-syntax")
            report["stages"]["composed_ios_syntax"] = {"status": "PASS", "files": len(PARSE), "typecheck": False}
        except Exception as error:
            report["stages"]["composed_ios_syntax"] = "FAILED"
            report["errors"].append({"stage": "composed_ios_syntax", "error": repr(error)})
        try:
            if reuse("original_target_membership", ["Maktabah.xcodeproj/project.pbxproj"]):
                report["pbx_membership"] = prior["pbx_membership"]
            else:
                run(["plutil", "-convert", "json", "-o", str(out / "project.pbx.json"),
                     str(root / "Maktabah.xcodeproj/project.pbxproj")], "pbx-json", 30)
                report["pbx_membership"] = verify_pbx(out / "project.pbx.json")
                report["stages"]["original_target_membership"] = "PASS"
        except Exception as error:
            report["stages"]["original_target_membership"] = "FAILED"
            report["errors"].append({"stage": "original_target_membership", "error": repr(error)})
        try:
            if not reuse("actual_localization_compiler", [BASE + "OriginalAnnotationEditor.xcstrings"]):
                localized = out / "localizations"; localized.mkdir()
                run(["xcrun", "xcstringstool", "compile", "--output-directory", str(localized),
                     str(root / (BASE + "OriginalAnnotationEditor.xcstrings"))], "localization")
                report["stages"]["actual_localization_compiler"] = "PASS"
        except Exception as error:
            report["stages"]["actual_localization_compiler"] = "FAILED"
            report["errors"].append({"stage": "actual_localization_compiler", "error": repr(error)})
        try:
            if not reuse("actual_ios_conflict_ui_typecheck", [BASE + "AnnotationCloudConflictReviewUI.swift"]):
                run(["xcrun", "swiftc", "-typecheck", "-parse-as-library", "-swift-version", "6",
                     "-strict-concurrency=complete", "-target", "arm64-apple-ios27.0-simulator", "-sdk", sdk,
                     "-module-cache-path", str(out / "module-cache"),
                     str(root / (BASE + "AnnotationCloudConflictReviewUI.swift"))], "actual-ios-conflict-ui-typecheck", 180)
                report["stages"]["actual_ios_conflict_ui_typecheck"] = "PASS"
        except Exception as error:
            report["stages"]["actual_ios_conflict_ui_typecheck"] = "FAILED"
            report["errors"].append({"stage": "actual_ios_conflict_ui_typecheck", "error": repr(error)})

        package = out / "package"
        targets = {
            "CloudOwnership": cloud.CLOUD_SOURCES,
            "CloudKitObjects": cloud.SOURCES[:-1] + [HERE + "CloudKitObjectAcceptance.swift"],
            "CloudKitTransport": cloud.SOURCES[:-1] + [HERE + "CloudKitTransportAcceptance.swift"],
            "CoreEnvelope": core_driver.SOURCES,
        }
        copies = {}
        for name, sources in targets.items():
            target = package / "Sources" / name; target.mkdir(parents=True)
            if len({Path(p).name for p in sources}) != len(sources):
                raise ValueError("Whole-source target filename collision")
            for path in sources:
                shutil.copyfile(root / path, target / Path(path).name)
                if sha(target / Path(path).name) != sha(root / path):
                    raise ValueError("Compiled source copy differs")
            if name != "CoreEnvelope":
                prefix = cloud.fixture_prefix(root)
                (target / "OriginalLocalFixture.swift").write_bytes(prefix)
            copies[name] = {p.name: sha(p) for p in sorted(target.iterdir())}
        replay = package / "Sources/ReplayCoordinator"
        report["extraction"] = generator.generate(root, replay)
        shutil.move(replay / "SOURCE_METHODS.json", out / "SOURCE_METHODS.json")
        copies["ReplayCoordinator"] = {p.name: sha(p) for p in sorted(replay.iterdir())}
        replay_reused = bool(prior and same_toolchain and prior["stages"].get("ReplayCoordinator") == "PASS"
            and prior["compiled_copies"].get("ReplayCoordinator") == copies["ReplayCoordinator"]
            and prior["extraction"]["methods"] == report["extraction"]["methods"])
        if replay_reused:
            declared = re.findall(r'\brun\("([a-z0-9_]+)"', (root / (HERE + "replay-coordinator/Acceptance.swift")).read_text())
            rows = prior["cases"]["ReplayCoordinator"]
            if (len(declared) != 16 or len(set(declared)) != 16 or len(rows) != 16
                    or set(declared) != {row["name"] for row in rows}
                    or any(row["status"] != "PASS" or row.get("error") is not None for row in rows)):
                raise ValueError("Prior actual replay controls differ")
            report["stages"]["ReplayCoordinator"] = "REUSED_PASS"
            report["cases"]["ReplayCoordinator"] = rows
            report["reused_evidence"]["stage_bindings"]["ReplayCoordinator"] = {
                "exact_whole_compiled_files": copies["ReplayCoordinator"],
                "exact_production_methods": report["extraction"]["methods"],
                "original_inventory_execution": False}
        report["compiled_copies"] = copies
        core = root / "Source/Otzaria/Actions"
        definitions = []
        for name in [*targets, *([] if replay_reused else ["ReplayCoordinator"])]:
            dependencies = [] if name == "ReplayCoordinator" else ['.product(name: "OtzariaActionCore", package: "actions")']
            definitions.append('.executableTarget(name: ' + json.dumps(name) + ', dependencies: [' + ','.join(dependencies)
                + '], swiftSettings: [.unsafeFlags(["-strict-concurrency=complete"])], linkerSettings: [.linkedLibrary("sqlite3")])')
        manifest = '// swift-tools-version: 6.0\nimport PackageDescription\nlet package = Package(name: "AnnotationReplayAndCloudAdapters", platforms: [.macOS(.v15)], dependencies: [.package(path: '
        manifest += json.dumps(str(core)) + ')], targets: [' + ','.join(definitions) + '], swiftLanguageModes: [.v6])\n'
        (package / "Package.swift").write_text(manifest)
        command = ["xcrun", "swift", "build", "--package-path", str(package), "--scratch-path", str(out / "build"),
                   "--jobs", "2", "-Xswiftc", "-gnone", "-Xswiftc", "-module-cache-path", "-Xswiftc", str(out / "module-cache")]
        try:
            run(command, "apple-component-compile", 600)
            report["stages"]["actual_apple_cloudkit_adapter_compile"] = "PASS"
        except Exception as error:
            report["stages"]["actual_apple_cloudkit_adapter_compile"] = "FAILED"
            report["errors"].append({"stage": "actual_apple_cloudkit_adapter_compile", "error": repr(error)})
        binary = Path(subprocess.check_output(command + ["--show-bin-path"], text=True, env=environment).strip())
        counts = (("CloudOwnership", 48), ("CloudKitObjects", 10), ("CloudKitTransport", 14),
                  ("ReplayCoordinator", 16), ("CoreEnvelope", 39))
        for name, expected in counts:
            if name == "ReplayCoordinator" and replay_reused:
                continue
            fixtures = out / (name + "-fixtures"); fixtures.mkdir()
            error = None
            try:
                if not (binary / name).is_file():
                    raise RuntimeError("Actual target executable was not produced")
                report.setdefault("executables", {})[name] = {"sha256": sha(binary / name), "bytes": (binary / name).stat().st_size}
                run([str(binary / name), *(["cases"] if name == "CoreEnvelope" else []), str(fixtures)], name + "-cases", 180)
                rows = json.loads((fixtures / "CASES.json").read_text())
                if name == "CloudOwnership":
                    cloud.verify_cloud_cases(rows, cloud.cloud_declaration_names((root / cloud.CLOUD_DECLARATIONS).read_text()))
                else:
                    declaration = HERE + {"CloudKitObjects": "CloudKitObjectAcceptance.swift",
                        "CloudKitTransport": "CloudKitTransportAcceptance.swift", "CoreEnvelope": "Acceptance.swift",
                        "ReplayCoordinator": "replay-coordinator/Acceptance.swift"}[name]
                    declared = re.findall(r'\brun\("([a-z0-9_]+)"', (root / declaration).read_text())
                    if (len(declared) != expected or len(rows) != expected or len({r["name"] for r in rows}) != expected
                            or set(declared) != {r["name"] for r in rows}
                            or any(r["status"] != "PASS" or r.get("error") is not None for r in rows)):
                        raise ValueError("Missing, failed, skipped or duplicate actual cases")
            except Exception as failure:
                error = repr(failure); report["errors"].append({"stage": name, "error": error})
            path = fixtures / "CASES.json"
            if path.exists():
                report["cases"][name] = json.loads(path.read_text())
            report["stages"][name] = "PASS" if error is None else "FAILED"
        if report["stages"].get("CoreEnvelope") == "PASS":
            try:
                fixtures = out / "CoreEnvelope-cold"; fixtures.mkdir()
                for mode in ("cold-write", "cold-read"):
                    run([str(binary / "CoreEnvelope"), mode, str(fixtures)], mode, 60)
                first = json.loads((fixtures / "cold-write.json").read_text())
                second = json.loads((fixtures / "cold-read.json").read_text())
                if (first["pid"] == second["pid"] or first["rows"] != second["rows"] or first["pending"] != second["pending"]
                        or first["pending"] != 1 or len(first["rows"]) != 1
                        or any(row["status"] != "PASS_DURABLE_SQLITE_PROCESS_REOPEN"
                            or row["native_session_reconstructed"] is not False for row in (first, second))):
                    raise ValueError("Distinct-process original queue proof mismatch")
                report["cold_processes"] = [first, second]
                report["stages"]["original_sqlite_cold2"] = "PASS"
            except Exception as error:
                report["stages"]["original_sqlite_cold2"] = "FAILED"
                report["errors"].append({"stage": "original_sqlite_cold2", "error": repr(error)})
        else:
            report["stages"]["original_sqlite_cold2"] = "NOT_RUN"
        for name, observed in copies.items():
            actual = {p.name: sha(p) for p in sorted((package / "Sources" / name).iterdir())}
            if actual != observed:
                raise ValueError("Exact compiled source changed during controls")
        if report["errors"]:
            raise RuntimeError("Individual component failures retained")
        report["status"] = "PASS_APPLE_ADAPTERS_CORE39_COLD2_CLOUD48_REPLAY16_OBJECT10_TRANSPORT14"
    except Exception as error:
        report["error"] = repr(error)
    finally:
        if inputs:
            report["source_unchanged"] = inputs == {p: {"sha256": sha(root / p), "bytes": (root / p).stat().st_size} for p in inputs}
            if not report["source_unchanged"]:
                report["status"] = "FAILED"
        report["owned_bytes"] = owned_bytes()
        report["finished"] = datetime.datetime.now(datetime.timezone.utc).isoformat()
        (out / "RESULT.json").write_text(json.dumps(report, indent=2) + "\n")
        print(json.dumps({k: report.get(k) for k in ("status", "error", "stages", "owned_bytes")}))
    return 0 if report["status"].startswith("PASS_") else 1


if __name__ == "__main__":
    raise SystemExit(main())
