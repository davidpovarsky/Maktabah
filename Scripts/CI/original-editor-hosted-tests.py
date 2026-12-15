#!/usr/bin/env python3
"""Configure a genuine hosted XCTest to import the already admitted app SDK.

The generated projection builds the hosted test bundle against the admitted app.
It keeps the original test host and imports and removes only redundant build and
link dependencies on that app. Restore the generated project before other routes.
"""
import argparse
import hashlib
import json
import os
from pathlib import Path
import re
import runpy
import subprocess
import sys

import original_editor_sdk_routes as routes
from runtime27_hosted_inputs import publish_projection

ROOT = Path(__file__).resolve().parents[2]
APP_TARGET = "F30576DD2FA46222005732C6"
TEST_TARGET = "9A7A8DF8CEC43F196DDCD80A"
TEST_CONFIG = "F47AEF17D4EACBE870FB9727"
TEST_NAME = "Maktabah-iOSNativeTests"
BUNDLE = "com.davidpovarsky.chavrusatext"
TEST_HOST = "$(BUILT_PRODUCTS_DIR)/Maktabah.app/$(BUNDLE_EXECUTABLE_FOLDER_PATH)/Maktabah"
KEYS = ("FRAMEWORK_SEARCH_PATHS", "SWIFT_INCLUDE_PATHS",
        "LIBRARY_SEARCH_PATHS", "HEADER_SEARCH_PATHS", "OTHER_SWIFT_FLAGS",
        "SWIFT_OBJC_INTEROP_MODE", "CLANG_CXX_LANGUAGE_STANDARD")


def require(value, message):
    if not value:
        raise ValueError(message)


def sha(raw):
    return hashlib.sha256(raw).hexdigest()


def write_json(path, value):
    path.write_text(json.dumps(value, sort_keys=True, indent=2) + "\n")


def parsed(path):
    return json.loads(subprocess.check_output(
        ["plutil", "-convert", "json", "-o", "-", str(path)], timeout=20))


def atom(value):
    if isinstance(value, str):
        return json.dumps(value, ensure_ascii=True)
    if isinstance(value, list) and all(isinstance(x, str) for x in value):
        return "(\n" + "".join("\t\t\t\t\t" + atom(x) + ",\n" for x in value) + "\t\t\t\t)"
    raise ValueError("Unexpected generated setting value")


def project_path():
    path = ROOT / "Maktabah.xcodeproj/project.pbxproj"
    require(path.is_file() and not path.is_symlink(), "Expected the original generated project")
    return path


def project_host_package_links(project, expected):
    """Use the host's already-linked account and settings implementations."""
    objects = expected["objects"]
    test = objects[TEST_TARGET]
    app = objects[APP_TARGET]
    phases = [key for key in test["buildPhases"] if objects[key]["isa"] == "PBXFrameworksBuildPhase"]
    require(len(phases) == 1 and phases[0] not in app["buildPhases"],
            "The hosted target must have its own frameworks phase")
    framework_phase = objects[phases[0]]
    host_products = {objects[key].get("productName") for key in app["packageProductDependencies"]}
    links = {
        "SharedSettingsKit": ("AACFCDB826CEAB222CBC703E", "70AE743D70C12B798B68F8A9"),
        "ITorahSharedAccountAdapter": ("70E03AA5B29537496DDFB2C4", "5FE622D5A3957B9B0FA303C8"),
    }
    host_dependencies = [key for key in test["dependencies"] if objects[key].get("target") == APP_TARGET]
    require(len(host_dependencies) == 1, "Expected one original direct build dependency on the host")
    test["dependencies"].remove(host_dependencies[0])
    # The test Podfile target inherits search paths only. Its empty aggregate
    # archive would otherwise schedule a build dependency outside this bundle.
    pod_links = [
        link for link in framework_phase["files"]
        if objects.get(objects[link].get("fileRef"), {}).get("path")
        == "libPods-Maktabah-iOSNativeTests.a"
    ]
    require(len(pod_links) == 1 and re.search(
                r"target 'Maktabah-iOSNativeTests' do\s+inherit! :search_paths\s+end",
                (ROOT / "Podfile").read_text()),
            "Unexpected CocoaPods ownership for the hosted test")
    framework_phase["files"].remove(pod_links[0])
    projected_references = [host_dependencies[0], pod_links[0]]
    for name, (link, product) in links.items():
        require(name in host_products and objects[product]["productName"] == name
                and objects[link]["productRef"] == product
                and link in framework_phase["files"] and product in test["packageProductDependencies"],
                "Unexpected original host and hosted-test package linkage: " + name)
        framework_phase["files"].remove(link)
        test["packageProductDependencies"].remove(product)
        projected_references.extend((link, product))
    removed = []
    for identity in projected_references:
        pattern = re.compile(r"^\t\t\t\t" + identity + r" /\* [^\n]* \*/,\n", re.M)
        matches = list(pattern.finditer(project))
        require(len(matches) == 1, "Ambiguous generated hosted dependency reference: " + identity)
        row = matches[0]
        removed.append((row.start(), row.group()))
        project = project[:row.start()] + project[row.end():]
    return project, removed, phases[0]


def hosted_communication_imports(root, app, objects):
    products = [objects[key] for key in app["packageProductDependencies"]
                if objects[key].get("productName") == "iTorahCommunicationKit"]
    if not products:
        return [], []
    require(len(products) == 1
            and objects[products[0]["package"]]["relativePath"] == "Vendor/iTorahCommunicationKit",
            "Unexpected original communication package ownership")

    # These are the app compiler's original SwiftPM Clang declarations. The
    # isolated XCTest build does not schedule those dependency targets.
    maps = "build/DerivedData/Build/Intermediates.noindex/GeneratedModuleMaps-iphonesimulator"
    source = "build/SourcePackages/checkouts/client-sdk-swift/Sources"
    clang_flags = []
    for module, umbrella_header in (("CLiveKitProto", None), ("LKObjCHelpers", "LKObjCHelpers.h")):
        module_map = routes.owned(root, f"{maps}/{module}.modulemap", "build/")
        include = f"{source}/{module}/include"
        umbrella = routes.owned(root, f"{include}/{umbrella_header}" if umbrella_header else include, "build/")
        require((umbrella.is_file() if umbrella_header else umbrella.is_dir()) and module_map.is_file(),
                "Missing original application Clang declarations: " + module)
        declaration = module_map.read_text()
        require(f"module {module} {{" in declaration and f'"{umbrella}"' in declaration,
                "Unexpected original application Clang module map: " + module)
        clang_flags.extend((
            "-Xcc", "-fmodule-map-file=$(OBJROOT)/GeneratedModuleMaps-$(PLATFORM_NAME)/" + module + ".modulemap",
            "-Xcc", "-I$(SRCROOT)/" + include,
        ))

    # The hosted-only build prunes framework copies from BUILT_PRODUCTS_DIR.
    # Search the exact iOS Simulator slices already materialized by SwiftPM.
    framework_paths = []
    for package, name in (("webrtc-xcframework", "LiveKitWebRTC"),
                          ("livekit-ffi-xcframework", "RustLiveKitFFI")):
        directory = (f"build/SourcePackages/artifacts/{package}/{name}/{name}.xcframework/"
                     "ios-arm64_x86_64-simulator")
        module_map = routes.owned(root, f"{directory}/{name}.framework/Modules/module.modulemap", "build/")
        require(module_map.is_file() and f"framework module {name} {{" in module_map.read_text(),
                "Missing original Simulator framework declarations: " + name)
        framework_paths.append("$(SRCROOT)/" + directory)
    return clang_flags, framework_paths


def prepare(route_path, route_sha, evidence, *, debug_admission=None):
    require(sys.platform == "darwin", "This projection must inspect Apple's real generated project")
    require(not evidence.exists(), "Retain the existing attempt; do not overwrite evidence")
    if debug_admission is not None:
        require(not route_path and not route_sha, "Single Debug cannot use full-three routes")
        debug = runpy.run_path(str(ROOT / "Scripts/CI/runtime27-debug-consumer.py"))
        row, admitted, debug_proof = debug["verify_debug_sdk"](
            ROOT, debug_admission, evidence.with_name(evidence.name + "-debug-sdk"))
    else:
        row, admitted = routes.admitted_route(
            ROOT, route_path, route_sha, "Debug", "iphonesimulator")
    project = project_path()
    raw = project.read_bytes()
    before = parsed(project)
    objects = before["objects"]
    app = objects[APP_TARGET]
    test = objects[TEST_TARGET]
    require(app["name"] == "Maktabah-iOS"
            and app["productType"] == "com.apple.product-type.application",
            "The host must be the actual application target")
    require(test["name"] == TEST_NAME
            and test["productType"] == "com.apple.product-type.bundle.unit-test",
            "Expected the dedicated genuine hosted unit target")
    require(any(objects[x].get("target") == APP_TARGET for x in test["dependencies"]),
            "The hosted XCTest must depend on the actual app")
    app_configs = [objects[x] for x in objects[app["buildConfigurationList"]]["buildConfigurations"]
                   if objects[x]["name"] == "Debug"]
    require(len(app_configs) == 1, "Ambiguous actual app Debug configuration")
    app_settings = app_configs[0]["buildSettings"]
    require(app_settings["PRODUCT_BUNDLE_IDENTIFIER"] == BUNDLE,
            "The application's original bundle identity changed")
    original = objects[TEST_CONFIG]
    settings = original["buildSettings"]
    require(original["name"] == "Debug" and TEST_CONFIG in
            objects[test["buildConfigurationList"]]["buildConfigurations"],
            "Wrong hosted test configuration")
    require(settings["TEST_HOST"] == TEST_HOST
            and settings["BUNDLE_LOADER"] == "$(TEST_HOST)"
            and settings["TEST_TARGET_NAME"] == "Maktabah-iOS"
            and settings["PRODUCT_BUNDLE_IDENTIFIER"] == BUNDLE + "." + TEST_NAME,
            "Hosted test identity or loader changed")
    require("baseConfigurationReference" in original,
            "Run the original Pod installation: hosted test needs inherit! search_paths")
    proof_path = routes.owned(ROOT, row["evidence"] + "/app-target-configuration.json", "build/")
    proof_raw = proof_path.read_bytes()
    proof = json.loads(proof_raw)
    require(proof["after_project_sha256"] == sha(raw)
            and proof["all_other_objects_unchanged"] is True
            and proof["whole_project_inverse_exact"] is True,
            "The original app SDK project projection is not the exact current one")
    require(any(objects[x].get("name") == "[Otzaria] Embed admitted original editor"
                for x in app["buildPhases"]), "Missing the actual app SDK embed phase")
    distribution = routes.owned(ROOT, admitted["distribution_root"], "build/")
    require((distribution / "Frameworks/AnytypeOriginalEditor.framework").is_dir()
            and (distribution / "Modules").is_dir(),
            "The exact admitted SDK inputs are absent")
    adjusted = dict(settings)
    for key in KEYS:
        require(key in app_settings, "Actual SDK import setting is absent: " + key)
        require(isinstance(app_settings[key], (str, list)), "Unexpected app import shape")
        adjusted[key] = app_settings[key]
    # Select the existing prebuilt framework headers before similarly named
    # wrappers in the application products directory. These are Clang import
    # paths, and do not add a framework to the XCTest link or to the app.
    prebuilt_headers = ("React-Core-prebuilt", "ExpoModulesWorklets", "ExpoModulesCore")
    header_flags = [flag for framework in prebuilt_headers
                    for flag in ("-Xcc", "-F$(BUILT_PRODUCTS_DIR)/XCFrameworkIntermediates/" + framework)]
    communication_flags, communication_frameworks = hosted_communication_imports(ROOT, app, objects)
    header_flags.extend(communication_flags)
    if communication_frameworks:
        framework_paths = adjusted["FRAMEWORK_SEARCH_PATHS"]
        adjusted["FRAMEWORK_SEARCH_PATHS"] = (
            " ".join([*communication_frameworks, framework_paths]) if isinstance(framework_paths, str)
            else [*communication_frameworks, *framework_paths]
        )
    swift_flags = adjusted["OTHER_SWIFT_FLAGS"]
    if isinstance(swift_flags, str):
        adjusted["OTHER_SWIFT_FLAGS"] = " ".join([*header_flags, swift_flags])
    else:
        adjusted["OTHER_SWIFT_FLAGS"] = [*header_flags, *swift_flags]
    # The test-only scheme does not schedule the host target, so identify the
    # exact existing dylib and embedded Notebook framework it normally supplies.
    require(settings["OTHER_LDFLAGS"] == ["$(inherited)", "-framework", "AnytypeOriginalEditor"],
            "Unreviewed hosted test linker inputs")
    host_products = (
        "Maktabah.app/Maktabah.debug.dylib",
        "Maktabah.app/Frameworks/NotebookKit.framework/NotebookKit",
    )
    products = ROOT / "build/DerivedData/Build/Products/Debug-iphonesimulator"
    for name in host_products:
        binary = routes.owned(ROOT, (products / name).relative_to(ROOT).as_posix(), "build/")
        require(binary.is_file(), "Missing admitted application linker input: " + name)
    adjusted["OTHER_LDFLAGS"] = [
        *settings["OTHER_LDFLAGS"], *["$(BUILT_PRODUCTS_DIR)/" + name for name in host_products],
    ]
    source = raw.decode()
    pattern = re.compile(r"(\t\t" + TEST_CONFIG +
                         r" /\* [^\n]+ \*/ = \{\n"
                         r"(?:\t\t\t(?!buildSettings = )[^\n]*\n)*"
                         r"\t\t\tbuildSettings = \{)(.*?)(\n\t\t\t\};)", re.S)
    matches = list(pattern.finditer(source))
    require(len(matches) == 1, "Ambiguous generated hosted test settings block")
    match = matches[0]
    body = "".join("\n\t\t\t\t" + key + " = " + atom(value) + ";"
                   for key, value in sorted(adjusted.items()))
    configured = source[:match.start(2)] + body + source[match.end(2):]
    expected = json.loads(json.dumps(before))
    expected["objects"][TEST_CONFIG]["buildSettings"] = adjusted
    projected, removed_links, test_frameworks = project_host_package_links(configured, expected)
    altered = projected.encode()
    require(altered != raw, "Hosted SDK projection is already present")
    evidence.mkdir(parents=True)
    backup = evidence / "project.before.pbxproj"
    candidate = evidence / "project.projected.pbxproj"
    backup.write_bytes(raw)
    candidate.write_bytes(altered)
    after = parsed(candidate)
    require(after == expected, "Projection changed another object or test setting")
    inverse_links = projected
    for offset, exact in reversed(removed_links):
        inverse_links = inverse_links[:offset] + exact + inverse_links[offset:]
    inverse = (inverse_links[:match.start(2)] + match.group(2) +
               inverse_links[match.start(2) + len(body):]).encode()
    require(inverse == raw, "Hosted project inverse is not byte exact")
    receipt = {
        "schema": "otzaria.original-editor.hosted-test-import-projection/2",
        "status": "EXACT_HOSTED_TEST_IMPORTS_AND_HOST_LINKAGE",
        "sdk_source_sha": admitted["source_sha"],
        "route_path": route_path, "route_sha256": route_sha,
        "app_admission_receipt_path": row["path"],
        "app_admission_receipt_sha256": row["sha256"],
        "app_project_receipt_sha256": sha(proof_raw),
        "before_project_sha256": sha(raw), "after_project_sha256": sha(altered),
        "only_changed_objects": [TEST_CONFIG, TEST_TARGET, test_frameworks],
        "only_changed_keys": [*KEYS, "OTHER_LDFLAGS"],
        "host_linked_products": list(host_products),
        "removed_duplicate_package_products": ["SharedSettingsKit", "ITorahSharedAccountAdapter"],
        "all_app_objects_unchanged": True, "whole_project_inverse_exact": True,
        "app_identity": BUNDLE, "hosted_target": TEST_NAME,
        "sdk_implementation_copies_added": 0,
        "tests_executed": 0, "ordinary_ui_credit": False,
        "backup": str(backup.relative_to(ROOT)),
    }
    if debug_admission is not None:
        receipt.update(debug_consumer_scope=debug["SCHEMA"],
                       debug_admission_path=debug_admission,
                       debug_admission_sha256=debug_proof["binding"]["admission_sha256"],
                       full_three_route_accepted=False, full_release_acceptance=False)
    publish_projection(project, raw, altered, evidence / "projection.json", receipt)
    return receipt


def restore(evidence):
    require(sys.platform == "darwin", "Restore on the original Mac")
    receipt_path = evidence / "projection.json"
    pending = not receipt_path.exists()
    if pending:
        receipt_path = evidence / "projection.pending.json"
    require(receipt_path.is_file() and not receipt_path.is_symlink(),
            "Missing the retained hosted projection transaction")
    receipt = json.loads(receipt_path.read_bytes())
    schema = receipt["schema"]
    require((schema == "otzaria.original-editor.hosted-test-import-projection/1"
             and receipt.get("only_changed_object") == TEST_CONFIG)
            or (schema == "otzaria.original-editor.hosted-test-import-projection/2"
                and receipt.get("only_changed_objects", [])[:2] == [TEST_CONFIG, TEST_TARGET]
                and len(receipt["only_changed_objects"]) == 3),
            "Wrong hosted projection receipt")
    backup = routes.owned(ROOT, receipt["backup"], "build/")
    require(backup.parent == evidence, "Backup belongs to another evidence directory")
    raw = backup.read_bytes()
    require(sha(raw) == receipt["before_project_sha256"], "Original project backup changed")
    project = project_path()
    if pending:
        projected = evidence / "project.projected.pbxproj"
        rollback = project.with_name(".otzaria-hosted-tests-rollback-pbx.tmp")
        candidate = project.with_name(".otzaria-hosted-tests-pbx.tmp")
        require(projected.is_file() and not projected.is_symlink()
                and sha(projected.read_bytes()) == receipt["after_project_sha256"],
                "Pending projected project bytes changed")
        altered = projected.read_bytes()
        current = project.read_bytes()
        require(current in (raw, altered), "Refusing to overwrite another actor's project changes")
        if current != raw or rollback.exists() or rollback.is_symlink():
            require(rollback.is_file() and not rollback.is_symlink() and rollback.read_bytes() == raw,
                    "Pending transaction lacks its exact preallocated rollback")
        if candidate.exists() or candidate.is_symlink():
            require(candidate.is_file() and not candidate.is_symlink() and candidate.read_bytes() == altered,
                    "Refusing another actor's pending project candidate")
        require(project.read_bytes() == current, "Project changed during pending transaction recovery")
        if rollback.exists():
            os.replace(rollback, project)
        if candidate.exists():
            candidate.unlink()
        require(project.read_bytes() == raw, "Pending transaction did not restore the original bytes")
        result = {"status": "EXACT_ORIGINAL_APP_PROJECT_RESTORED_FROM_PENDING_TRANSACTION",
                  "sha256": sha(raw), "tests_executed": 0, "prepared_projection_accepted": False}
        write_json(evidence / "restore.json", result)
        return result
    require(sha(project.read_bytes()) == receipt["after_project_sha256"],
            "Refusing to overwrite another actor's project changes")
    temporary = project.with_name(".otzaria-hosted-tests-pbx.tmp")
    require(not temporary.exists(), "A previous project write is still present")
    temporary.write_bytes(raw)
    os.replace(temporary, project)
    require(project.read_bytes() == raw, "Project restore did not retain the original bytes")
    result = {"status": "EXACT_ORIGINAL_APP_PROJECT_RESTORED",
              "sha256": sha(raw), "tests_executed": 0}
    write_json(evidence / "restore.json", result)
    return result


if __name__ == "__main__":
    parser = argparse.ArgumentParser(__doc__)
    parser.add_argument("command", choices=["prepare", "restore"])
    parser.add_argument("--evidence", required=True)
    parser.add_argument("--routes")
    parser.add_argument("--routes-sha256")
    parser.add_argument("--debug-admission")
    args = parser.parse_args()
    evidence = routes.owned(ROOT, args.evidence, "build/")
    if args.command == "prepare":
        if args.debug_admission is not None:
            require(not args.routes and not args.routes_sha256, "Select one explicit SDK admission mechanism")
        else:
            require(args.routes and args.routes_sha256, "Exact admitted routes are required")
        result = prepare(args.routes, args.routes_sha256, evidence, debug_admission=args.debug_admission)
    else:
        require(not args.routes and not args.routes_sha256 and args.debug_admission is None,
                "Restore uses its retained exact receipt")
        result = restore(evidence)
    print(json.dumps(result, sort_keys=True, indent=2))
