#!/usr/bin/env python3
"""Explicit, bounded Debug consumers of the original successful SDK job.

This composes original producers and guards. It cannot certify Native116,
Study22, Release, a device/archive, or a TestFlight product. No GitHub identity
is invented for a coordinated local execution.
"""
import argparse
import contextlib
from datetime import datetime, timezone
import hashlib
import json
import os
from pathlib import Path
import plistlib
import re
import runpy
import shutil
import subprocess
import sys
import tempfile
import time

ROOT = Path(__file__).resolve().parents[2]
CI = ROOT / "Scripts/CI"
if str(CI) not in sys.path:
    sys.path.insert(0, str(CI))
import original_editor_debug_job_admission as debug_job
import runtime27_interruption
import runtime27_release_handoff as handoff
from runtime27_hosted_inputs import immutable_app_inputs

SCHEMA = "otzaria.explicit-debug-consumer/1"
SELECTION_SCHEMA = "otzaria.explicit-debug-selection/1"
PRODUCTS = "build/DerivedData/Build/Products"
APP = PRODUCTS + "/Debug-iphonesimulator/Maktabah.app"
SDK_EVIDENCE = "build/hq-stage2/original-editor"
BUILD_RESULT = "build/hq-stage2/result.json"
INPUT_CAPTURE_SCHEMA = "otzaria.original-debug-input-capture/1"
INPUT_CAPTURE_PATH = "build/artifacts/runtime27-debug-consumer/build/original-debug-inputs.json"
FORBIDDEN_ENV = ("FAITHFUL_RUNTIME27_RELEASE_MANIFEST", "FAITHFUL_RELEASE_XCTESTRUN",
                 "FAITHFUL_DIAGNOSTIC_CASES", "FAITHFUL_RUNTIME27_MANIFEST")
NO_CREDIT = {"full_native116_acceptance": False, "study22_acceptance": False,
             "full_release_acceptance": False, "release_device_accepted": False,
             "archive_accepted": False, "testflight_upload": False}


def require(value, reason):
    if not value:
        raise RuntimeError(reason)


def module(root, name):
    return runpy.run_path(str(Path(root) / "Scripts/CI" / name))


def digest(path):
    with Path(path).open("rb") as stream:
        return hashlib.file_digest(stream, "sha256").hexdigest()


def read(path):
    return json.loads(Path(path).read_bytes())


def capture(root, *command):
    return subprocess.check_output(command, cwd=root, text=True, timeout=120).strip()


def owned(root, name, prefix):
    require(isinstance(name, str) and name.startswith(prefix) and "\\" not in name
            and not Path(name).is_absolute() and ".." not in Path(name).parts
            and Path(name).as_posix() == name, "Unsafe owned input/output path")
    path = Path(root) / name
    require(path.resolve() == path, "Aliased owned input/output path")
    return path


def committed_json(root, name, prefix="Scripts/CI/"):
    path = owned(root, name, prefix)
    require(path.is_file(), "Missing exact committed input: " + name)
    raw = path.read_bytes()
    require(raw == subprocess.check_output(["git", "show", "HEAD:" + name], cwd=root, timeout=90),
            "Input differs from committed bytes: " + name)
    return json.loads(raw)


def debug_environment(environment):
    require(not any(environment.get(key) for key in FORBIDDEN_ENV),
            "Explicit Debug cannot borrow Release, transferred or preselected matrix inputs")
    require(environment.get("VALIDATING_BASELINE") in (None, "", "false"), "Baseline is not Debug acceptance")
    require(environment.get("CONFIGURATION") in (None, "", "Debug")
            and environment.get("PLATFORM_NAME") in (None, "", "iphonesimulator"),
            "Only Debug iphonesimulator is admitted")


@contextlib.contextmanager
def environment(values):
    before = {key: os.environ.get(key) for key in values}
    os.environ.update(values)
    try:
        yield
    finally:
        for key, value in before.items():
            if value is None:
                os.environ.pop(key, None)
            else:
                os.environ[key] = value


def selected_debug(root, admission):
    debug_environment(os.environ)
    require(os.environ.get("ORIGINAL_EDITOR_HOSTED_ADMISSION") in (None, "", admission),
            "Explicit Debug SDK conflicts with inherited admission")
    api = module(root, "hq-original-editor-distribution.py")
    hosted = module(root, "original_editor_hosted_admission.py")
    path = hosted["select_admission"](root, admission, api)
    config = read(path)
    require(debug_job.FIELD in config and debug_job.workflow_conclusion(config) == "failure",
            "Explicit Debug requires the original validated successful_debug_job_scope")
    return config


def source_context(root, admission, *, current_build=False):
    selected_debug(root, admission)
    # The original current_app_source invokes the complete, committed original
    # source gate. The existing native driver also checks generated projection,
    # current product trees, original history and every execution input byte.
    with environment({"ORIGINAL_EDITOR_HOSTED_ADMISSION": admission}):
        original = module(root, "runtime27-original-editor-native.py")
        source = original["source_context"](require_current_build=current_build)
    source["reviewed_driver_inputs"] = handoff.reviewed_driver_inputs(root)
    return source


def authenticated_hosted(root, admission, evidence, label):
    """Fresh authenticated run/jobs; no environment-only or saved identity claim."""
    require(sys.platform == "darwin" and bool(os.environ.get("GH_TOKEN")),
            "Hosted Debug requires actual Apple execution and existing GitHub authentication")
    require(label in {"before", "after"}, "Unknown hosted identity observation")
    retainer = module(root, "retain-runtime27-release-evidence.py")
    require(admission == retainer["DEBUG_ADMISSION"], "Hosted Debug requires its exact original admission path")
    event_path = Path(os.environ.get("GITHUB_EVENT_PATH", ""))
    require(event_path.is_absolute() and event_path.is_file() and not event_path.is_symlink()
            and event_path.resolve() == event_path, "Missing canonical actual GitHub dispatch event")
    event = read(event_path)
    transport = retainer["load_transport"](root)
    run, jobs = retainer["observe"](transport.GitHub(), os.environ)
    proof = {"status": "OBSERVED_IDENTITY_UNVERIFIED", "observed_run": run, "observed_jobs": jobs,
             "observed_at": datetime.now(timezone.utc).isoformat(),
             "dispatch_event_sha256": digest(event_path), "native_acceptance_inferred": False}
    target = evidence / ("hosted-identity-" + label + ".json")
    try:
        identity = retainer["debug_identity"](root, os.environ, run, jobs, event)
        proof.update(status="AUTHENTICATED_CURRENT_JOB_IDENTITY", context=identity)
        return identity
    except BaseException as error:
        proof["error"] = {"type": type(error).__name__, "message": str(error)}
        raise
    finally:
        with target.open("x", encoding="utf-8") as stream:
            json.dump(proof, stream, sort_keys=True, indent=2)
            stream.write("\n")


def hosted_capacity(root, evidence, identity):
    """Actual free space, with the reviewed forecast unchanged at the compiler."""
    own, margin = 20 * 1024**3, 10 * 1024**3
    free = shutil.disk_usage(root).free
    observed = {"status": "CAPACITY_PASS" if free >= own + margin else "REFUSED_INSUFFICIENT_CAPACITY",
                "observed_at": datetime.now(timezone.utc).isoformat(),
                "checkout_sha": identity["source_sha"], "free_bytes": free,
                "required_bytes": own + margin, "compiler_remaining_bytes": own, "margin_bytes": margin,
                "nominal_runner_storage_used_as_measurement": False,
                "compiler_forecast_is_measured_peak": False,
                "private_retention_capacity_checked_separately": True}
    with (evidence / "hosted-initial-capacity.json").open("x", encoding="utf-8") as stream:
        json.dump(observed, stream, sort_keys=True, indent=2)
        stream.write("\n")
    require(free >= own + margin, "Measured hosted Debug preparation/compiler capacity does not fit")
    directory = evidence / "compiler-capacity"
    directory.mkdir()
    plan = {"schema": "otzaria.compiler-capacity-plan/1", "checkout_sha": identity["source_sha"],
            "revision": 1, "phase_authorized": True, "compiler_remaining_bytes": own,
            "margin_bytes": margin, "other_phases": [],
            "reason": "Explicit authenticated standard hosted Debug job on its isolated runner; "
                      "recheck actual free bytes after original preparation using the unchanged compiler guard"}
    with (directory / "0001.json").open("x", encoding="utf-8") as stream:
        json.dump(plan, stream, sort_keys=True, indent=2)
        stream.write("\n")
    return directory.relative_to(root).as_posix()


def debug_context(root, admission, *, current_build=True):
    require(sys.platform == "darwin", "Actual Apple tools and native products are required")
    source = source_context(root, admission, current_build=current_build)
    runtime_id = os.environ.get("FAITHFUL_RUNTIME27_IDENTIFIER")
    require(runtime_id, "Explicit original SDK-matched runtime is required")
    runtimes = json.loads(capture(root, "xcrun", "simctl", "list", "runtimes", "-j"))["runtimes"]
    matches = [row for row in runtimes if row.get("isAvailable") and row.get("identifier") == runtime_id]
    require(len(matches) == 1, "The exact selected native runtime is unavailable")
    runtime = matches[0]
    sdk = capture(root, "xcrun", "--sdk", "iphonesimulator", "--show-sdk-version")
    require(sdk.split(".")[0] == "27" and runtime["version"].split(".")[:2] == sdk.split(".")[:2]
            and (runtime.get("buildversion") or runtime.get("buildVersion")),
            "Debug requires the actual SDK-matched OS27 runtime and build")
    return {"schema": SCHEMA, "execution_origin": "EXPLICIT_COORDINATED_LOCAL_DEBUG",
            "checkout_sha": source["checkout_sha"], "source": source,
            "configuration": "Debug", "platform": "iphonesimulator",
            "xcode": capture(root, "xcodebuild", "-version"),
            "swift": capture(root, "xcrun", "swiftc", "--version"), "sdk": sdk,
            "runtime": {"identifier": runtime_id, "version": runtime["version"],
                        "build": runtime.get("buildversion") or runtime.get("buildVersion")}, **NO_CREDIT}


def validate_build_binding(build, context, config, admission, admission_sha, raw, raw_sha, plan):
    """Cross-bind actual original receipts; caller assertions grant no admission."""
    require(build.get("status") == "SIMULATOR_BUILD_FOR_REAL_UI_PASS"
            and build.get("checkout_sha") == context["checkout_sha"]
            and build.get("application_source_sha") == context["source"]["application_source_sha"]
            and all(build.get("application_trees", {}).get(key) == context["source"]["application_trees"][key]
                    for key in ("Source", "Vendor", "Maktabah.xcodeproj")),
            "Require the genuine matching original app/UI build")
    require("original_editor_routes" not in build, "Single Debug cannot consume or fabricate full-three routes")
    admitted = build.get("original_editor_distribution", {})
    require(raw.get("schema") == 3 and all(admitted.get(key) == value for key, value in raw.items())
            and admitted.get("admission_path") == admission
            and admitted.get("admission_sha256") == admission_sha
            and admitted.get("source_sha") == config["source_sha"]
            and admitted.get("hosted_producer", {}).get(debug_job.FIELD) == config[debug_job.FIELD],
            "Build is not bound to the exact original single-admission receipt")
    require(plan.get("receipt_sha256") == raw_sha and plan.get("configuration") == "Debug"
            and plan.get("platform") == "iphonesimulator" and plan.get("source_sha") == config["source_sha"],
            "Original app target plan does not bind this Debug admission")
    require(build.get("xcode") == context["xcode"] and build.get("swift") == context["swift"]
            and build.get("sdk_version") == context["sdk"], "Actual app and current Apple toolchain differ")
    require(build.get("simulator_embedded_data_profile") == "miniTest10",
            "Original cold native journeys require the build-time miniTest10 profile")
    return admitted


def validate_package_policy(root, build, raw, fresh, api):
    """Recompute the original policy from committed Host and fresh SDK pins."""
    lock_name = "Maktabah.xcodeproj/project.xcworkspace/xcshareddata/swiftpm/Package.resolved"
    lock = committed_json(root, lock_name, "Maktabah.xcodeproj/")
    pins = {pin["identity"]: pin["state"]["revision"] for pin in lock["pins"]}
    require(len(pins) == len(lock["pins"]) and build.get("package_pins") == pins,
            "Build package pins differ from the actual committed Host lock")
    expected = api["shared_package_policy"](pins, fresh["shared_package_revisions"])
    policy = raw.get("shared_package_policy", {})
    if expected["swift_syntax_requires_actual_runtime_absence"]:
        require(digest(Path(root) / "build/SourcePackages/checkouts/swift-syntax/Package.swift")
                == api["SYNTAX_MANIFESTS"][api["SYNTAX_APP"]]["sha256"],
                "Actual SwiftSyntax build-tool manifest differs from the original reviewed pair")
        macro = build.get("compiler_macro_authorization", {})
        require(macro.get("entry") == {"fingerprint": pins.get("equatable"),
                    "packageIdentity": "equatable", "targetName": "EquatableMacros"}
                and macro.get("mode") == "EXACT_PACKAGE_TARGET_REVISION_FINGERPRINT"
                and all(macro.get(key) is True for key in ("normal_xcode_fingerprint_validation",
                        "source_verified_clean", "existing_entries_preserved"))
                and macro.get("global_validation_disabled") is False,
                "Original pinned macro authorization is incomplete")
        expected.update(reviewed_manifests=api["SYNTAX_MANIFESTS"],
                        original_sdk_lock_sha256=fresh["original_package_lock_sha256"],
                        maktabah_lock_sha256=digest(Path(root) / lock_name),
                        original_macro_authorization=macro,
                        producer_runtime_absence=policy.get("producer_runtime_absence"),
                        consumer_runtime_absence_required=True)
        require(isinstance(expected["producer_runtime_absence"], dict)
                and expected["producer_runtime_absence"], "Missing original SDK runtime-absence proof")
    require(policy == expected, "Enriched SDK package policy differs from the original source-derived policy")
    # verify_built_app below must now enter the original SDK/App absence checks
    # for the actual differing pair. Its full symbol logs remain at their exact
    # original paths and are validated by verify_absence_receipt, not trusted here.
    return expected


def validate_host_enrichment(root, build, raw, fresh, api, evidence):
    validate_package_policy(root, build, raw, fresh, api)
    shared = module(root, "original_editor_shared_runtime.py")
    source = shared["verify_host_sources"](root, fresh, build)
    clang = shared["project_clang_context"](root, Path(root) / fresh["distribution_root"],
                                             fresh["clang_import_context"])
    require(raw.get("shared_host_sources") == source and raw.get("host_clang_context") == clang,
            "Original Host source or Clang enrichment differs from actual installed inputs")
    route = raw.get("shared_pod_link_route", {})
    require(route.get("path") == shared["POD_XCCONFIG"], "Unexpected generated Debug Pod route")
    path = owned(root, route["path"], "Pods/")
    require(path.is_file() and digest(path) == route.get("after_sha256"),
            "Actual projected Debug Pod configuration differs")
    projected = path.read_text()
    before, after = route.get("before_line"), route.get("after_line")
    require(isinstance(before, str) and isinstance(after, str) and before and after
            and projected.count(after) == 1, "Missing unambiguous original Pod projection inverse")
    original = projected.replace(after, before, 1)
    require(hashlib.sha256(original.encode()).hexdigest() == route.get("before_sha256"),
            "Original Pod projection preimage differs")
    # Re-enter the unchanged planner on its exact preimage in an owned tiny
    # scratch directory. Never restore or write the installed Pods configuration.
    with tempfile.TemporaryDirectory(prefix="pod-preimage-", dir=evidence) as directory:
        preimage = Path(directory) / shared["POD_XCCONFIG"]
        preimage.parent.mkdir(parents=True)
        preimage.write_text(original)
        expected_route = shared["plan_pod_link_route"](Path(directory), source, configuration="Debug")
    require(route == expected_route, "Original shared Pod route differs from its actual exact inverse")
    require(raw.get("shared_hanlin_source_verified") == {
        "files": source["hanlin_files"], "maktabah_revision": build["hanlin_sdk_source"]["sha"],
        "framework_revision": fresh["hanlin_source"]["revision"],
        "comparison": "EXACT_COMPLETE_PACKAGE_SOURCES_RESOURCES_MANIFESTS_AND_OPERATIVE_LOCKS"},
        "Original Hanlin source enrichment differs")


def validate_target_plan(root, build, raw, raw_sha, plan, api):
    native = build.get("native_context", {})
    expected = {"target": api["TARGET"], "bundle": api["BUNDLE"],
        "distribution_root": raw["distribution_root"], "dynamic_frameworks": raw["dynamic_frameworks"],
        "source_sha": raw["source_sha"], "evidence": SDK_EVIDENCE,
        "before_project_sha256": native.get("pre_original_editor_project_sha256"),
        "receipt_sha256": raw_sha, "python": sys.executable,
        "configuration": "Debug", "platform": "iphonesimulator", "admission_schema": 3,
        "clang_import_context": raw["clang_import_context"], "host_clang_context": raw["host_clang_context"],
        "shared_runtime": {key: raw["shared_runtime"][key] for key in ("host_products", "producer_identity")},
        "shared_pod_link_route": raw["shared_pod_link_route"]}
    require(plan == expected and re.fullmatch(r"[a-f0-9]{64}", expected["before_project_sha256"] or ""),
            "Original complete Debug target plan differs from the validated admission/build")
    configured = read(Path(root) / SDK_EVIDENCE / "app-target-configuration.json")
    require(configured.get("status") == "APP_TARGET_ONLY_CONFIGURED"
            and configured.get("target") == api["TARGET"] and configured.get("configuration") == "Debug"
            and configured.get("before_project_sha256") == plan["before_project_sha256"]
            and configured.get("after_project_sha256") == native.get("generated_project_sha256")
                == digest(Path(root) / "Maktabah.xcodeproj/project.pbxproj")
            and all(configured.get(key) is True for key in ("all_other_objects_unchanged",
                        "whole_project_inverse_exact", "shared_implementation_route")),
            "Actual original target configuration is not bound to this complete Debug plan")
    route = raw["shared_pod_link_route"]
    require(configured.get("generated_debug_pod_configuration") == {
        **{key: route[key] for key in ("path", "before_sha256", "after_sha256")},
        "only_verified_shared_library_link_inputs_changed": True},
        "Original generated Pod configuration receipt differs from the validated route")


def proof_file(root, path):
    path = owned(root, Path(path).relative_to(root).as_posix(), "build/")
    raw = path.read_bytes()
    require(raw, "Empty original verification proof")
    return {"path": path.relative_to(root).as_posix(), "bytes": len(raw),
            "sha256": hashlib.sha256(raw).hexdigest()}


def proof_names(admitted, *, after_ui=False):
    prefix = "after-ui-" if after_ui else ""
    names = ["app-embedding.json", prefix + "built-app-distribution-verification.json",
             prefix + "shared-app-ownership.json"]
    if admitted["shared_package_policy"]["swift_syntax_requires_actual_runtime_absence"]:
        names.append(prefix + "swift-syntax-runtime-absence.json")
    return names


def retain_pre_ui_proofs(root, before, evidence, binding, context, admitted):
    """Carry only the direct pre-UI result's byte-bound original proof files."""
    require(isinstance(before, dict) and before.get("schema") == SCHEMA
            and before.get("status") == "ORIGINAL_SINGLE_DEBUG_SDK_AND_APP_VERIFIED"
            and before.get("after_ui") is False and before.get("binding") == binding
            and before.get("context") == context,
            "Require this operation's directly retained source/build-bound pre-UI verification")
    source = owned(root, before["verification_evidence"], "build/")
    require(source != evidence and read(source / "RESULT.json") == before,
            "Retained pre-UI verification result changed")
    names = proof_names(admitted)
    files = before.get("proof_files", {})
    require(set(files) == set(names), "Missing original pre-UI proof inventory")
    custody = {"result": proof_file(root, source / "RESULT.json"), "files": {}}
    for name in names:
        original = source / name
        require(proof_file(root, original) == files[name], "Original pre-UI proof bytes changed: " + name)
        raw = original.read_bytes()
        require(len(raw) == files[name]["bytes"] and hashlib.sha256(raw).hexdigest() == files[name]["sha256"],
                "Original pre-UI proof changed during its read: " + name)
        if name == "app-embedding.json":
            require(raw == (evidence / name).read_bytes(),
                    "Current original embedding differs from the verified pre-UI receipt")
        elif name != "built-app-distribution-verification.json":
            with (evidence / name).open("xb") as stream:
                stream.write(raw)
            require((evidence / name).read_bytes() == raw, "Pre-UI proof copy changed")
        custody["files"][name] = files[name]
    # Let the unchanged original verifier read the exact retained absence
    # sidecar itself, rather than choosing a different proof from the build.
    admitted.pop("consumer_runtime_absence", None)
    return custody


def verify_debug_sdk(root, admission, evidence, *, after_ui=False, context=None, before_verification=None):
    """Re-enter original admission, signatures, source/ABI and embedding checks."""
    root, evidence = Path(root), Path(evidence)
    require(evidence.resolve() == evidence and evidence.is_relative_to(root / "build")
            and not evidence.exists(), "Retain the previous SDK verification attempt")
    context = context or debug_context(root, admission)
    config = selected_debug(root, admission)
    raw_path = root / SDK_EVIDENCE / "distribution-admission.json"
    raw = read(raw_path)
    build = read(root / BUILD_RESULT)
    retained_inputs = {name: digest(root / name) for name in (
        admission, BUILD_RESULT, SDK_EVIDENCE + "/distribution-admission.json",
        SDK_EVIDENCE + "/app-target-plan.json")}
    plan = read(root / SDK_EVIDENCE / "app-target-plan.json")
    admitted = validate_build_binding(build, context, config, admission, digest(root / admission),
                                     raw, digest(raw_path), plan)
    info = root / APP / "Info.plist"
    require(digest(info) == build.get("built_app_info_sha256")
            and plistlib.loads(info.read_bytes()).get("OtzariaDefaultDataProfile") == "miniTest10",
            "Actual built app lost its original embedded native profile")
    evidence.mkdir(parents=True)
    api = module(root, "hq-original-editor-distribution.py")
    # A fabricated local JSON receipt is insufficient: repeat the original
    # authenticated provenance, exact exported inventory and binary signatures.
    fresh = api["admit"](root, admission, evidence, swift=context["swift"], sdk=context["sdk"])
    require(fresh.get("schema") == 3 and fresh.get("admission_path") == admission
            and all(raw.get(key) == value for key, value in fresh.items()),
            "Original build admission differs from freshly verified original SDK provenance")
    validate_host_enrichment(root, build, raw, fresh, api, evidence)
    validate_target_plan(root, build, raw, digest(raw_path), plan, api)
    api["require_unchanged"](root, admitted)
    embedding = root / SDK_EVIDENCE / "app-embedding.json"
    embedding_bytes = embedding.read_bytes()
    (evidence / "app-embedding.json").write_bytes(embedding_bytes)
    row = {"path": raw_path.relative_to(root).as_posix(), "sha256": digest(raw_path),
           "evidence": SDK_EVIDENCE, "admission_path": admission,
           "admission_sha256": digest(root / admission), "scope": SCHEMA,
           "build_receipt_sha256": digest(root / BUILD_RESULT), **NO_CREDIT}
    custody = retain_pre_ui_proofs(root, before_verification, evidence, row, context, admitted) if after_ui else None
    require(after_ui or before_verification is None, "Pre-UI verification cannot import another proof")
    api["verify_built_app"](root, admitted, root / APP, evidence, after_ui=after_ui)
    require(embedding.read_bytes() == embedding_bytes, "Original embedding receipt changed during verification")
    require(all(digest(root / name) == value for name, value in retained_inputs.items()),
            "Original admission/build/plan inputs changed during verification")
    verification = read(evidence / (("after-ui-" if after_ui else "") + "built-app-distribution-verification.json"))
    require(verification.get("status") == "EXACT_ORIGINAL_DISTRIBUTION_EMBEDDED",
            "Original built-app verification did not produce its actual successful receipt")
    result = {"schema": SCHEMA, "status": "ORIGINAL_SINGLE_DEBUG_SDK_AND_APP_VERIFIED",
              "binding": row, "verification": verification, "context": context, "after_ui": after_ui,
              "verification_evidence": evidence.relative_to(root).as_posix(), "pre_ui_custody": custody,
              "proof_files": {name: proof_file(root, evidence / name) for name in proof_names(admitted, after_ui=after_ui)},
              **NO_CREDIT}
    handoff.write_json(evidence / "RESULT.json", result)
    return row, admitted, result


def product_fingerprint(root):
    root = Path(root)
    products = root / PRODUCTS
    runs = list(products.glob("Maktabah-iOS_iphonesimulator*-arm64.xctestrun"))
    require(len(runs) == 1, "Missing/ambiguous original UI xctestrun")
    paths = [root / APP, products / "Debug-iphonesimulator/Maktabah-iOSUITests-Runner.app", runs[0]]
    inventory = handoff.inventory(root, paths)
    handoff.original_xctestrun(root, {"products": inventory})
    return inventory


def hosted_product_fingerprint(root):
    """Use the original hosted build's exact plug-in/signature-storage rule."""
    root = Path(root)
    products = root / PRODUCTS
    runs = list(products.glob("Maktabah-iOS_iphonesimulator*-arm64.xctestrun"))
    require(len(runs) == 1, "Missing/ambiguous original UI xctestrun")
    return {"app": immutable_app_inputs(root / APP),
            "ui": handoff.inventory(root, [products / "Debug-iphonesimulator/Maktabah-iOSUITests-Runner.app", runs[0]])}


def original_input_path_specs(root, transport, names):
    """Select finite original paths and their relative aliases before reading bodies."""
    root = Path(root).resolve(strict=True)
    selected = set()

    def relative(path):
        name = path.relative_to(root).as_posix()
        require(name != "." and ".." not in Path(name).parts and "\\" not in name
                and not transport.credential_name(Path(name))
                and not any(part in {".xcode.env", ".xcode.env.local"} for part in Path(name).parts),
                "Unsafe or credential-bearing original Debug input")
        return name

    def select(path, links=()):
        name = relative(path)
        current = root
        parts = Path(name).parts
        for index, part in enumerate(parts):
            current = current / part
            current_name = relative(current)
            if current.is_symlink():
                require(current_name not in links, "Cyclic original Debug input link")
                target = os.readlink(current)
                require(target and not Path(target).is_absolute() and "\\" not in target,
                        "Original Debug input has an absolute or invalid link")
                destination = Path(os.path.normpath(str(current.parent / target)))
                relative(destination)  # Refuse escapes/credentials before traversing the target.
                selected.add(current_name)
                select(destination, (*links, current_name))
                if index + 1 < len(parts):
                    select(destination.joinpath(*parts[index + 1:]), (*links, current_name))
                return
            require(current.exists(), "Missing original Debug input: " + current_name)
            if index + 1 < len(parts):
                require(current.is_dir(), "Original input parent is not a directory")
        require(current.is_file() or current.is_dir(), "Special original Debug input")
        selected.add(name)

    for name in names:
        require(isinstance(name, str) and not Path(name).is_absolute()
                and Path(name).as_posix() == name and ".." not in Path(name).parts,
                "Original Debug input name is not canonical")
        select(root / name)
    return [(root / name, root, False) for name in sorted(selected)]


def original_debug_input_selection(root, build, raw, products_before):
    """Use the original privacy, Clang and product contracts; no new admission."""
    root = Path(root).resolve(strict=True)
    retained = module(root, "retain-runtime27-release-evidence.py")
    transport = retained["load_transport"](root)
    shared = module(root, "original_editor_shared_runtime.py")
    clang = module(root, "original_editor_host_clang_context.py")
    projection = module(root, "original_editor_mac_projection.py")
    names = {
        "Maktabah.xcodeproj/project.pbxproj", "Source/PrivacyInfo.xcprivacy",
        "Podfile.lock", "Pods/Manifest.lock", shared["POD_XCCONFIG"],
        "Maktabah.xcworkspace/contents.xcworkspacedata",
        "Maktabah.xcodeproj/project.xcworkspace/xcshareddata/swiftpm/Package.resolved",
        "Maktabah.xcworkspace/xcshareddata/swiftpm/Package.resolved",
    }
    original_input_path_specs(root, transport, names)
    require((root / "Podfile.lock").read_bytes() == (root / "Pods/Manifest.lock").read_bytes(),
            "Installed original Pod lock changed")
    require(digest(root / "Podfile.lock") == build["native_context"]["pod_lock_sha256"]
            and digest(root / "Maktabah.xcworkspace/contents.xcworkspacedata")
                == build["native_context"]["workspace_sha256"],
            "Original Pod/workspace capture differs from the successful build")
    require((root / "Maktabah.xcodeproj/project.xcworkspace/xcshareddata/swiftpm/Package.resolved").read_bytes()
            == (root / "Maktabah.xcworkspace/xcshareddata/swiftpm/Package.resolved").read_bytes(),
            "Operative original workspace lock changed")
    route = raw["shared_pod_link_route"]
    require(route["path"] == shared["POD_XCCONFIG"]
            and digest(root / route["path"]) == route["after_sha256"],
            "Actual original projected Pod configuration changed")
    projected = (root / route["path"]).read_text()
    before, after = route["before_line"], route["after_line"]
    require(isinstance(before, str) and isinstance(after, str) and before and after
            and projected.count(after) == 1, "Original Pod projection has no exact inverse")
    preimage = projected.replace(after, before, 1)
    require(hashlib.sha256(preimage.encode()).hexdigest() == route["before_sha256"],
            "Original Pod projection preimage changed")
    with tempfile.TemporaryDirectory(prefix="original-debug-pod-preimage-") as directory:
        path = Path(directory) / route["path"]
        path.parent.mkdir(parents=True)
        path.write_text(preimage)
        require(shared["plan_pod_link_route"](Path(directory), raw["shared_host_sources"], configuration="Debug")
                == route, "Original Pod planner differs from the retained actual projection")
    for name in ("generated-Maktabah-project.pbxproj", "resolved-Podfile.lock", "generated-pods-project.diff"):
        path = root / "build/hq-stage2" / name
        require(path.is_file() and not path.is_symlink(), "Original preparation copy is absent")
        names.add(path.relative_to(root).as_posix())
    require((root / "build/hq-stage2/resolved-Podfile.lock").read_bytes() == (root / "Podfile.lock").read_bytes(),
            "Retained original Pod lock is not its actual preimage")
    require(digest(root / "build/hq-stage2/generated-Maktabah-project.pbxproj")
            == build["native_context"]["pre_original_editor_project_sha256"],
            "Original CocoaPods project preimage changed")
    names.add(SDK_EVIDENCE + "/generated-Maktabah-project.pbxproj")
    require((root / SDK_EVIDENCE / "generated-Maktabah-project.pbxproj").read_bytes()
            == (root / "Maktabah.xcodeproj/project.pbxproj").read_bytes(),
            "Retained final SDK project differs from the actual compiled projection")
    for row in build.get("generated_configuration", []):
        require(row.get("path") == "Source/PrivacyInfo.xcprivacy", "Unreviewed generated source input")
        for name in ("privacy-original.xcprivacy", "privacy-generated.xcprivacy", "generated-privacy.diff"):
            retained_name = "build/hq-stage2/" + name
            owned(root, retained_name, "build/hq-stage2/")
            names.add(retained_name)
        require(digest(root / "build/hq-stage2/privacy-generated.xcprivacy") == row["compiled_sha256"]
                and digest(root / "build/hq-stage2/privacy-original.xcprivacy") == row["original_sha256"],
                "Retained privacy bodies differ from the actual original proof")
        for reason in row["added_reasons"]:
            for item in reason["dependency_inputs"]:
                name, retained_name = item["path"], "build/hq-stage2/" + item["artifact_path"]
                # The original producer also observes Podfile.lock EXTERNAL
                # SOURCES within the repository (including node_modules).
                # Only its exact contributing privacy file is selected.
                require(isinstance(name, str) and name.endswith(".xcprivacy")
                        and retained_name.startswith("build/hq-stage2/privacy-dependency-inputs/")
                        and retained_name.endswith(".xcprivacy"),
                        "Privacy witness escaped its original input role")
                for relative in (name, retained_name):
                    names.add(relative)
                    for path, _, _ in original_input_path_specs(root, transport, [relative]):
                        if path.is_file() and not path.is_symlink():
                            require(digest(path) == item["sha256"], "Original privacy dependency body changed")
    # The original validator requires its exact receipt even for zero added reasons.
    # Validate safe witness names before that original code reads their bodies.
    privacy = projection["verify_privacy"](root, build)
    public = root / "Pods/Headers/Public"
    names.update(path.relative_to(root).as_posix() for path in public.rglob("*.modulemap"))
    for pod, _ in shared["CLANG_PODS"].values():
        directory = public / pod
        require(directory.is_dir(), "Original shared header root is absent")
        names.update(path.relative_to(root).as_posix() for path in directory.rglob("*")
                     if path.is_file() and path.suffix in {".h", ".hh", ".hpp", ".hxx", ".inc", ".def"})
    names.add("Pods/Headers/Private/PromisesObjC/FBLPromisePrivate.h")
    original_input_path_specs(root, transport, names)
    maps = clang["host_module_inventory"](root)
    distribution = owned(root, raw["distribution_root"], "build/")
    composed = shared["project_clang_context"](root, distribution, raw["clang_import_context"])
    require(composed == raw["host_clang_context"], "Actual original Clang view changed before capture")
    membership = build["native_context"]["expo_provider_membership"]
    membership_path = Path(membership["path"])
    if membership_path.is_absolute():
        membership_path = membership_path.relative_to(root)
    path = owned(root, membership_path.as_posix(), "build/hq-stage2/")
    require(digest(path) == membership["sha256"], "Original Expo membership receipt changed")
    names.add(membership_path.as_posix())
    expo = read(path)
    require(expo.get("status") == "EXACT_ORIGINAL_EXPO_PROVIDER_TARGET_MEMBERSHIP"
            and expo.get("project_sha256") == build["native_context"]["pre_original_editor_project_sha256"],
            "Original Expo witness belongs to a different project preimage")
    providers = build["native_context"]["generated_expo_providers"]
    targets = expo.get("targets", [])
    require(providers and len(providers) == len(targets)
            == len({row["path"] for row in providers}) == len({row["target"] for row in targets})
            and {row["path"]: row["sha256"] for row in providers}
                == {row["path"]: row["sha256"] for row in targets},
            "Original generated Expo provider inventory differs from its membership")
    for provider in providers:
        require(provider["path"].startswith("Pods/") and provider["path"].endswith("/ExpoModulesProvider.swift"),
                "Expo provider escaped its original generated role")
        for path, _, _ in original_input_path_specs(root, transport, [provider["path"]]):
            if path.is_file() and not path.is_symlink():
                require(digest(path) == provider["sha256"], "Original Expo provider body changed")
        names.add(provider["path"])
    for target in targets:
        require(re.fullmatch(r"[A-Za-z][A-Za-z0-9_-]*", target["target"]), "Unsafe original Expo target")
        retained_name = "build/hq-stage2/" + ("ExpoModulesProvider.swift" if target["target"] == "Maktabah-iOS"
                        else "ExpoModulesProvider-" + target["target"] + ".swift")
        require(target["retained_path"] == retained_name, "Original Expo retained path changed")
        retained_path = owned(root, retained_name, "build/hq-stage2/")
        require(digest(retained_path) == target["sha256"], "Original retained Expo witness changed")
        names.add(retained_name)
    specs = original_input_path_specs(root, transport, names)
    products = root / PRODUCTS
    test_run = handoff.original_xctestrun(root, {"products": products_before})
    mini = module(root, "otzaria-miniapps-native.py")
    closure = mini["original_product_reference_closure"](products,
        [root / APP, products / "Debug-iphonesimulator/Maktabah-iOSUITests-Runner.app"], [test_run])
    specs += [(path, products, path.is_dir() and not path.is_symlink()) for path in closure["roots"]]
    members = retained["inventory_members"](root, transport, specs)
    return {"members": members, "privacy": privacy, "original_host_module_inventory": maps,
            "input_paths": sorted(names), "product_roots": [path.relative_to(root).as_posix() for path in closure["roots"]],
            "original_test_product_references": closure["referenced_products"],
            "xcode_platform_provided_references": closure["platform_references"]}


def original_debug_input_snapshot(root, admission, context, report):
    root = Path(root).resolve(strict=True)
    require(context.get("schema") == SCHEMA and context.get("configuration") == "Debug"
            and context.get("platform") == "iphonesimulator"
            and context.get("execution_origin") == "AUTHENTICATED_GITHUB_ACTIONS_DEBUG_BUILD"
            and report.get("operation") == "build" and report.get("native_cases_executed") == 0
            and context == report.get("context_after")
            and context.get("github_actions") == report.get("context_before", {}).get("github_actions"),
            "Input capture requires this original authenticated hosted Debug build")
    require(source_context(root, admission, current_build=True) == context["source"],
            "Original successful source changed before input capture")
    trees = {name: capture(root, "git", "rev-parse", "HEAD:" + name) for name in
             ("Source", "Vendor", "Maktabah.xcodeproj", "Maktabah-iOSUITests", "Maktabah-iOSNativeTests")}
    require(capture(root, "git", "rev-parse", "HEAD") == context["checkout_sha"]
            and all(trees[name] == value for name, value in context["source"]["application_trees"].items()),
            "Original checkout/product/test identity changed")
    build, raw = read(root / BUILD_RESULT), read(root / SDK_EVIDENCE / "distribution-admission.json")
    plan = read(root / SDK_EVIDENCE / "app-target-plan.json")
    config = selected_debug(root, admission)
    raw_sha = digest(root / SDK_EVIDENCE / "distribution-admission.json")
    validate_build_binding(build, context, config, admission, digest(root / admission), raw, raw_sha, plan)
    api = module(root, "hq-original-editor-distribution.py")
    validate_target_plan(root, build, raw, raw_sha, plan, api)
    verified = report.get("sdk_after", {})
    require(verified.get("status") == "ORIGINAL_SINGLE_DEBUG_SDK_AND_APP_VERIFIED"
            and verified.get("context") == context and verified.get("after_ui") is False,
            "Input capture cannot substitute for the original SDK/App verification")
    require(verified.get("binding") == {
        "path": SDK_EVIDENCE + "/distribution-admission.json", "sha256": raw_sha,
        "evidence": SDK_EVIDENCE, "admission_path": admission,
        "admission_sha256": digest(root / admission), "scope": SCHEMA,
        "build_receipt_sha256": digest(root / BUILD_RESULT), **NO_CREDIT},
        "Original SDK verification binding differs from current build/admission bytes")
    verified_path = owned(root, verified["verification_evidence"] + "/RESULT.json", "build/")
    require(read(verified_path) == verified, "Original SDK verification receipt changed")
    names = [BUILD_RESULT, "build/hq-stage2/actual-source-inputs.json",
             SDK_EVIDENCE + "/distribution-admission.json", SDK_EVIDENCE + "/app-target-plan.json",
             SDK_EVIDENCE + "/app-target-configuration.json", verified_path.relative_to(root).as_posix()]
    proofs = {name: proof_file(root, root / name) for name in names}
    executable = Path(sys.executable).resolve(strict=True)
    require(plan["python"] == sys.executable, "Actual capture Python differs from the original target plan")
    python = {"invocation": sys.executable, "resolved_path": str(executable), "version": sys.version,
              "bytes": executable.stat().st_size, "sha256": digest(executable)}
    selection = original_debug_input_selection(root, build, raw, report["products_after"])
    require(product_fingerprint(root) == report["products_after"], "Original products changed during capture")
    return {"producer_root": str(root), "context": context, "application_test_trees": trees,
            "proof_files": proofs, "python": python,
            "effective_preparation": {"source": proofs[BUILD_RESULT],
                "native_context_sha256": hashlib.sha256(json.dumps(build["native_context"],
                    sort_keys=True, separators=(",", ":")).encode()).hexdigest(),
                "provenance": "UNCHANGED_ORIGINAL_HQ_EFFECTIVE_PREPARATION_RECEIPT"},
            "compiler_macro_authorization": build.get("compiler_macro_authorization"),
            "external_artifact_inputs": build["artifact_inputs"],
            "original_sdk_config": {"path": admission, "sha256": digest(root / admission),
                                    "configuration": config},
            "products": report["products_after"], **selection}


def capture_original_debug_inputs(root, admission, context, report):
    output = owned(root, INPUT_CAPTURE_PATH, "build/artifacts/runtime27-debug-consumer/build/")
    require(not output.exists(), "Retain the previous original Debug input capture")
    snapshot = original_debug_input_snapshot(root, admission, context, report)
    require(original_debug_input_snapshot(root, admission, context, report) == snapshot,
            "Original input/source/toolchain identity changed during capture")
    value = {"schema": INPUT_CAPTURE_SCHEMA, "status": "EXACT_ORIGINAL_DEBUG_INPUTS_CAPTURED_NOT_ADMITTED",
             "captured_at": datetime.now(timezone.utc).isoformat(), "snapshot": snapshot,
             "native_acceptance": False, "import_admission": False, **NO_CREDIT}
    with output.open("x", encoding="utf-8") as stream:
        json.dump(value, stream, indent=2, sort_keys=True)
        stream.write("\n")
    return proof_file(root, output)


def validate_original_debug_input_capture(root, hosted, report):
    """Re-select actual original inputs; a manifest cannot authorize another path."""
    require(report.get("status") == "ORIGINAL_DEBUG_APP_AND_UI_BUILD_ONLY_PASS"
            and report.get("context_after", {}).get("github_actions") == hosted,
            "Only this actual successful hosted result can bind input bodies")
    expected = report.get("original_debug_input_capture")
    output = owned(root, INPUT_CAPTURE_PATH, "build/artifacts/runtime27-debug-consumer/build/")
    require(expected == proof_file(root, output), "Original input capture bytes differ from the build")
    value = read(output)
    require(set(value) == {"schema", "status", "captured_at", "snapshot", "native_acceptance", "import_admission", *NO_CREDIT}
            and value.get("schema") == INPUT_CAPTURE_SCHEMA
            and value.get("status") == "EXACT_ORIGINAL_DEBUG_INPUTS_CAPTURED_NOT_ADMITTED"
            and all(value.get(key) is False for key in ("native_acceptance", "import_admission", *NO_CREDIT)),
            "Input capture schema or no-acceptance boundary differs")
    admission = report["sdk_after"]["binding"]["admission_path"]
    require(admission in hosted["execution_inputs"]
            and digest(owned(root, admission, "Scripts/CI/"))
                == hosted["execution_inputs"][admission]["sha256"],
            "Input capture differs from the authenticated original admission input")
    snapshot = original_debug_input_snapshot(root, admission, report["context_after"], report)
    require(snapshot == value["snapshot"], "Captured original bodies or source/plan identity changed")
    return value


def selection_contract(root, name):
    selected = committed_json(root, name)
    require(set(selected) == {"schema", "device", "case_ids"} and selected["schema"] == SELECTION_SCHEMA,
            "Use a reviewed bounded Debug selection, not a Release/Native acceptance manifest")
    device = selected["device"]
    sizes = {"ipad11": "11", "ipad13": "13", "iphone": "phone"}
    require(device in sizes, "Unsupported native device scope")
    requested = selected["case_ids"]
    require(isinstance(requested, list) and requested and len(set(requested)) == len(requested)
            and all(isinstance(case, str) and re.fullmatch(r"\w+/test\w+", case) for case in requested),
            "Select exact unique original test methods")
    require(not any(case.startswith(("MiniAppsAnnotationAcceptanceTests/", "HanlinLiveProviderAcceptanceTests/",
                                     "OriginalEditorAnnotationAcceptanceTests/")) for case in requested),
            "This selection requires its separate original live/producer/receipt driver")
    original = committed_json(root, "docs/hq-integration/runtime27/R27_CASES.json", "docs/hq-integration/runtime27/")
    release = committed_json(root, "Scripts/CI/runtime27-release-manifest.json")
    cohorts = [row for row in release["configurations"] if row["device_size"] == sizes[device]
               and row["data_profile"] == "miniTest10" and "content_size" not in row]
    require(len(cohorts) == 1, "Missing original device/oracle contract")
    cohort = cohorts[0]
    rows = {row["case_id"]: row for row in original["cases"] + original.get("supplemental_cases", [])
            if row["device"] == device}
    allowed = set(rows) | set(cohort["required_ui_cases"])
    require(set(requested) <= allowed, "Selection is absent from the current original native source contract")
    oracles = list(cohort.get("required_oracle_cases", []))
    cases = requested + [case for case in oracles if case not in requested]
    native = module(root, "runtime27.py")
    original_groups = native["execution_groups"](original)
    matched = [group for group in original_groups if set(requested) & set(group["case_ids"])]
    require(len(matched) <= 1, "Keep one original native cohort per bounded attempt; do not collapse its interaction services")
    group = matched[0] if matched else {"label": sizes[device], "size": sizes[device], "hid_comparison": False}
    require(group["size"] == sizes[device], "Original native cohort belongs to another device")
    needs_hid = bool(original.get("hid_comparison") and group.get("hid_comparison", True))
    # The original release interaction predicate also covers Study additions
    # that were not members of the historical Native116 catalog.
    needs_hid = needs_hid or module(root, "runtime27-release.py")["requires_native_hid"](cases)
    declarations = module(root, "verify-faithful-xctest.py")["validate_selections"](
        cases, Path(root) / "Maktabah-iOSUITests")
    require(declarations["status"] == "DECLARATIONS_MATCH",
            "Selected methods are absent from this exact checkout: " + json.dumps(declarations, sort_keys=True))
    catalog = [{"case_id": case, "device": device, "status": "NOT_RUN",
                "oracle": rows.get(case, {}).get("oracle", "Unchanged original method assertions and device oracle")}
               for case in cases]
    contract = {"schema_version": 1, "cases": catalog, "execution_case_ids": cases,
                "execution_groups": [{"label": group["label"], "size": sizes[device], "case_ids": cases,
                                      "hid_comparison": needs_hid}], "hid_comparison": needs_hid,
                "diagnostic_only": True, "required_nonzero_cases": len(cases),
                "scope": "EXPLICIT_FOCUSED_DEBUG_UI_ONLY", "selection_input_sha256": digest(Path(root) / name),
                "required_original_oracle_cases": oracles, **NO_CREDIT}
    native["execution_groups"](contract)
    return contract


def require_fresh_matrix(root, groups):
    artifacts = Path(root) / "build/artifacts"
    require(not (artifacts / "faithful-ipad-matrix.json").exists(), "Retain the previous native matrix before another attempt")
    for group in groups:
        label = group["label"]
        for folder, pattern in [(artifacts, "result-" + label + ".xcresult"),
                                (artifacts, "test-simulator-" + label + ".log"),
                                (artifacts / "runtime27", "verified-" + label + "*")]:
            require(not list(folder.glob(pattern)), "Native evidence from a previous attempt must not be overwritten")


def validate_matrix_result(report, contract, matrix, context):
    groups = contract["execution_groups"]
    devices = matrix.get("devices", [])
    require(matrix.get("appSHA") == context["checkout_sha"] and matrix.get("configuration") == "Debug"
            and matrix.get("selectedRuntimeIdentifier") == context["runtime"]["identifier"]
            and matrix.get("fullMatrixAcceptance") is False
            and matrix.get("diagnosticCases") == contract["execution_case_ids"],
            "Original matrix identity or bounded selection changed")
    require(len(devices) == len(groups) and {d["label"] for d in devices} == {g["label"] for g in groups}
            and all(d.get("status") == "EXECUTED_PASS" and d.get("ownedSimulatorCleanup") == "PASS"
                    and d.get("runtime", {}).get("identifier") == context["runtime"]["identifier"]
                    and d.get("runtime", {}).get("version") == context["runtime"]["version"]
                    and (d.get("runtime", {}).get("buildversion") or d.get("runtime", {}).get("buildVersion"))
                        == context["runtime"]["build"] for d in devices),
            "Actual native device/runtime/cleanup acceptance is incomplete")
    require(report.get("executed_ui_pass") == len(contract["execution_case_ids"])
            and all(report.get(key) == 0 for key in ("executed_ui_fail", "executed_ui_skip", "ui_not_run")),
            "Every selected method and original oracle must pass with zero skips")


class Consumer:
    def __init__(self, args):
        self.args = args
        self.output = ROOT / "build/artifacts/runtime27-debug-consumer" / args.operation
        require(not self.output.exists(), "Retain the previous bounded Debug attempt")
        self.output.mkdir(parents=True)
        self.original = module(ROOT, "runtime27.py")
        self.original["OUT"].mkdir(parents=True, exist_ok=True)
        self.controller = runtime27_interruption.InterruptController().install()
        self.report = {"schema": SCHEMA, "status": "FAIL", "operation": args.operation,
                       "native_cases_executed": 0, "configuration": "Debug", **NO_CREDIT}

    def run(self, command, label, timeout):
        name = "explicit-debug-" + self.args.operation + "-" + label + ".log"
        require(not (self.original["OUT"] / name).exists(), "Previous command evidence must be retained")
        record = {"command": command, "timeout_seconds": timeout, "log": str((self.original["OUT"] / name).relative_to(ROOT))}
        self.report.setdefault("commands", []).append(record)
        self.write()
        start = time.monotonic()
        code = self.original["run_logged"](command, name, timeout, interrupt_controller=self.controller)
        record.update(exit_code=code, elapsed_seconds=time.monotonic() - start,
                      log_sha256=digest(self.original["OUT"] / name))
        self.write()
        require(code == 0, "Original producer failed: " + label)

    def write(self):
        self.controller.apply_metadata(self.report)
        handoff.write_json(self.output / "RESULT.json", self.report)

    def execute(self):
        args = self.args
        hosted = None
        capacity_plans = args.compiler_capacity_plans
        if args.github_hosted_build:
            hosted = authenticated_hosted(ROOT, args.debug_admission, self.output, "before")
            self.report["authenticated_hosted_before"] = hosted
            capacity_plans = hosted_capacity(ROOT, self.output, hosted)
            self.report["compiler_capacity_plans"] = capacity_plans
            self.write()
        context = debug_context(ROOT, args.debug_admission, current_build=args.operation != "build")
        if hosted:
            context.update(execution_origin=hosted["execution_origin"], github_actions=hosted)
        self.report["context_before"] = context
        if args.operation == "build":
            require(not (ROOT / BUILD_RESULT).exists(), "Retain the original app build attempt before rebuilding")
            if hosted:
                # Direct fresh current_mirror GH GETs are selected by the
                # authenticated identity guard, which refuses any Sentinel
                # selector presence. The original restorer/validators remain.
                self.run([sys.executable, "Scripts/CI/restore-original-editor-hosted-distribution.py",
                          "--admission", args.debug_admission], "original-sdk-restore", 1800)
            command = [sys.executable, "Scripts/CI/hq-stage2-focused-apple.py", "--build-for-testing",
                       "--derived-data", "build/DerivedData", "--simulator-data-profile", "miniTest10",
                       "--original-editor-admission", args.debug_admission]
            for name in ("prepared_inputs_manifest", "prepared_inputs_sha256"):
                if getattr(args, name):
                    command += ["--" + name.replace("_", "-"), getattr(args, name)]
            if capacity_plans:
                command += ["--compiler-capacity-plans", capacity_plans]
            self.run(command, "original-app-build", 7200)
            if hosted:
                after = debug_context(ROOT, args.debug_admission)
                current = authenticated_hosted(ROOT, args.debug_admission, self.output, "after")
                require(current == hosted, "Authenticated hosted execution identity changed during the build")
                after.update(execution_origin=current["execution_origin"], github_actions=current)
                self.report["context_after"] = after
                self.report["sdk_after"] = verify_debug_sdk(ROOT, args.debug_admission,
                    self.output / "sdk-after", context=after)[2]
            else:
                self.report["sdk_after"] = verify_debug_sdk(ROOT, args.debug_admission, self.output / "sdk-after")[2]
            self.report["products_after"] = product_fingerprint(ROOT)
            if hosted:
                self.report["original_debug_input_capture"] = capture_original_debug_inputs(
                    ROOT, args.debug_admission, self.report["context_after"], self.report)
            self.report["status"] = "ORIGINAL_DEBUG_APP_AND_UI_BUILD_ONLY_PASS"
            return
        self.report["sdk_before"] = verify_debug_sdk(ROOT, args.debug_admission, self.output / "sdk-before", context=context)[2]
        before = product_fingerprint(ROOT)
        self.report["products_before"] = before
        if args.operation == "hosted":
            self.report["hosted_immutable_before"] = hosted_product_fingerprint(ROOT)
            self.run([sys.executable, "Scripts/CI/runtime27-hosted-source-inputs.py", "--debug-admission", args.debug_admission],
                     "original-hosted-menus-and-study-inputs", 7200)
            hosted = read(ROOT / "build/artifacts/runtime27-hosted/RESULT.json")
            require(hosted.get("status") == "ORIGINAL_HOSTED_MENUS_AND_SOURCE_INPUTS_PASS"
                    and hosted.get("debug_consumer_scope") == SCHEMA and hosted.get("owned_cleanup") == "PASS",
                    "Original hosted menu/Embedded source capture is incomplete")
            self.report["original_hosted_result_sha256"] = digest(ROOT / "build/artifacts/runtime27-hosted/RESULT.json")
        elif args.operation == "matrix":
            contract = selection_contract(ROOT, args.selection)
            require_fresh_matrix(ROOT, contract["execution_groups"])
            selected = self.output / "selection.json"
            handoff.write_json(selected, contract)
            self.report["selection"] = contract
            # The original matrix always stages Study source-oracle inputs;
            # those original helpers refuse missing or changed provider receipts.
            if contract["required_original_oracle_cases"]:
                prototype = ROOT / handoff.PRODUCT_ROOTS[1]
                require(prototype.is_dir(), "Build the unchanged original Safari prototype oracle before this cohort")
                self.report["prototype_before"] = handoff.inventory(ROOT, [prototype])
            if contract["hid_comparison"]:
                require(not (self.original["OUT"] / "hid-tools.json").exists(), "Retain the previous original HID preparation")
                self.run([sys.executable, "Scripts/CI/runtime27-hid.py", "prepare", "--out",
                          str(self.original["OUT"] / "hid-tools.json")], "original-hid-prepare", 360)
            with environment({"VALIDATING_BASELINE": "false", "FAITHFUL_RUNTIME27_MANIFEST": str(selected)}):
                try:
                    self.run([sys.executable, "Scripts/CI/run-faithful-ipad-matrix.py"], "original-matrix", 16200)
                finally:
                    self.original["collect_cases"](self.report, contract)
            matrix = read(ROOT / "build/artifacts/faithful-ipad-matrix.json")
            validate_matrix_result(self.report, contract, matrix, context)
            self.report["native_cases_executed"] = len(contract["execution_case_ids"])
            self.report["original_matrix_sha256"] = digest(ROOT / "build/artifacts/faithful-ipad-matrix.json")
            if contract["required_original_oracle_cases"]:
                require(handoff.inventory(ROOT, [prototype]) == self.report["prototype_before"], "Original prototype changed during UI")
        elif args.operation in {"miniapps", "miniapps-recovery"}:
            recovery = args.operation == "miniapps-recovery"
            committed_json(ROOT, args.miniapps_inputs)
            with environment({"ORIGINAL_EDITOR_HOSTED_ADMISSION": args.debug_admission,
                              "OTZARIA_MINIAPPS_PRODUCER_INPUTS": args.miniapps_inputs}):
                driver = module(ROOT, "otzaria-miniapps-native.py")
                require(not driver["OUT"].exists(), "Retain the original MiniApps attempt")
                selectors, groups = driver["native_scope"](recovery)
                require_fresh_matrix(ROOT, groups)
                original = module(ROOT, "run-current-miniapps-native.py")
                source = driver["source_context"]()
                original["preserve_original_build_audits"](ROOT, self.output)
                code, result = original["run_original_functions"](driver, current_source=source, recovery=recovery)
                self.report["original_miniapps"] = result
                outcome_path = driver["OUT"] / ("recovery-result.json" if recovery else "result.json")
                outcome = read(outcome_path)
                expected = "ACTUAL_MINIAPPS_WRONG_LIBRARY_RECOVERY_UI_PASS" if recovery else "ACTUAL_TWO_APP_CONSUMER_UI_EXECUTED_PASS"
                require(code == 0 and outcome.get("status") == expected,
                        "Original MiniApps selected producer/wire/SQLite/image-origin acceptance failed")
                self.report["native_cases_executed"] = len(selectors)
                self.report["original_miniapps_result_sha256"] = digest(outcome_path)
                self.report["original_miniapps_three_case_acceptance"] = not recovery
                self.report["miniapps_recovery_acceptance"] = recovery
        self.report["products_after"] = product_fingerprint(ROOT)
        if args.operation == "hosted":
            self.report["hosted_immutable_after"] = hosted_product_fingerprint(ROOT)
            require(self.report["hosted_immutable_after"] == self.report["hosted_immutable_before"],
                    "Hosted build changed original app code/resources/UI products outside the original plug-in/signature rule")
        else:
            require(self.report["products_after"] == before, "Actual original app/UI/xctestrun products changed")
        after = debug_context(ROOT, args.debug_admission)
        require(after == context, "Actual source/toolchain/runtime context changed")
        self.report["context_after"] = after
        self.report["sdk_after"] = verify_debug_sdk(ROOT, args.debug_admission, self.output / "sdk-after",
            after_ui=True, context=after, before_verification=self.report["sdk_before"])[2]
        self.report["status"] = "EXPLICIT_BOUNDED_DEBUG_CONSUMER_PASS"


def arguments(argv=None):
    parser = argparse.ArgumentParser(__doc__)
    parser.add_argument("operation", choices=["build", "hosted", "matrix", "miniapps", "miniapps-recovery"])
    parser.add_argument("--debug-admission", required=True)
    parser.add_argument("--selection")
    parser.add_argument("--miniapps-inputs")
    parser.add_argument("--prepared-inputs-manifest")
    parser.add_argument("--prepared-inputs-sha256")
    parser.add_argument("--compiler-capacity-plans")
    parser.add_argument("--github-hosted-build", action="store_true",
                        help="Explicit standard hosted Debug build only; authentic current run/job identity required")
    args = parser.parse_args(argv)
    require(bool(args.selection) == (args.operation == "matrix"), "Only matrix requires an exact committed selection")
    require(bool(args.miniapps_inputs) == (args.operation in {"miniapps", "miniapps-recovery"}),
            "Only MiniApps requires its original committed producer inputs")
    require(bool(args.prepared_inputs_manifest) == bool(args.prepared_inputs_sha256), "Prepared reuse needs its exact capture and digest")
    require(args.operation == "build" or not (args.prepared_inputs_manifest or args.compiler_capacity_plans),
            "Build preparation inputs cannot change native consumer selection")
    require(not args.github_hosted_build or (args.operation == "build" and not
            (args.prepared_inputs_manifest or args.prepared_inputs_sha256 or args.compiler_capacity_plans)),
            "Hosted Debug owns its fresh build preparation and capacity plan; no native or borrowed-input route")
    return args


def main(argv=None):
    args = arguments(argv)
    debug_environment(os.environ)
    consumer = Consumer(args)
    try:
        consumer.execute()
    except BaseException as error:
        consumer.report.update(status="FAIL", error={"type": type(error).__name__, "message": str(error)})
    finally:
        consumer.write()
        consumer.controller.restore()
    print(json.dumps({key: consumer.report[key] for key in ("status", "operation", "native_cases_executed", *NO_CREDIT)}, indent=2))
    return 0 if consumer.report["status"] in {"EXPLICIT_BOUNDED_DEBUG_CONSUMER_PASS", "ORIGINAL_DEBUG_APP_AND_UI_BUILD_ONLY_PASS"} else 1


if __name__ == "__main__":
    os.chdir(ROOT)
    raise SystemExit(main())
