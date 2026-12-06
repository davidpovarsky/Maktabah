#!/usr/bin/env python3
"""Require exact, recent, complete real UI artifacts before TestFlight signing."""
import argparse
from datetime import datetime, timezone
import hashlib
import json
import os
from pathlib import Path, PurePosixPath
import re
import runpy
import stat
import subprocess
import sys
import tempfile
import zipfile
import copy
import shutil

ROOT = Path(__file__).resolve().parents[2]
GUARD = runpy.run_path(str(ROOT / "tools/verify_xcresult_zero_skips.py"))
FINAL_PUSH = runpy.run_path(str(ROOT / "Scripts/CI/runtime27_final_push.py"))
HANLIN_SOURCE = runpy.run_path(str(ROOT / "Scripts/CI/runtime27_hanlin_source.py"))


def require(value, reason):
    if not value:
        raise ValueError(reason)


def read(root, relative):
    part = PurePosixPath(relative)
    require(not part.is_absolute() and ".." not in part.parts, "Unsafe evidence path")
    path = (root / relative).resolve()
    require(path.is_relative_to(root.resolve()) and path.is_file(), "Required evidence missing: " + relative)
    return path


def verify_final_push_receipts(run, root, tested_sha, manifest_sha, application_trees):
    """Admit the original exact push route using its real final-stage receipts.

    The existing producer source auditor is reused against the candidate's
    actual checkout. An arbitrary push or locally asserted run cannot qualify.
    """
    prefix = "artifacts/runtime27/final-push-production."
    before = json.loads(read(root, prefix + "before.json").read_text(encoding="utf-8"))
    after = json.loads(read(root, prefix + "after.json").read_text(encoding="utf-8"))
    require(before.get("status") == "FINAL_PUSH_SOURCE_BOUND"
            and after.get("status") == "FINAL_PUSH_SOURCE_UNCHANGED"
            and all(receipt.get("mode") == "release" and receipt.get("stage") == "production"
                    for receipt in [before, after])
            and before.get("phase") == "before" and after.get("phase") == "after",
            "Missing successful final push production source receipts")
    source = before.get("source")
    require(isinstance(source, dict) and source == after.get("source"),
            "Final push source changed during production acceptance")
    authority = FINAL_PUSH["authority"]("release")
    require(source.get("authority") == authority and source.get("checkout_sha") == tested_sha,
            "Final push receipt has a different authority or checkout")
    FINAL_PUSH["validate_release_run"](run, {
        "workflow": authority["workflow"], "push_authority": authority,
        "checkout_sha": tested_sha, "run_id": source.get("run_id"),
        "run_attempt": source.get("run_attempt"),
    })
    # Documentation-only descendants can retain this proof only while the
    # exact original application, tests, source pins and runtime closure match.
    head = FINAL_PUSH["git"](ROOT, "rev-parse", "HEAD")
    observed = FINAL_PUSH["reviewed_source"](ROOT, head)
    recorded = {key: value for key, value in source.items()
                if key not in {"authority", "checkout_sha", "run_id", "run_attempt"}}
    require(observed == recorded, "Final push reviewed candidate inputs differ")
    require({key: observed["application_trees"][key] for key in application_trees} == application_trees,
            "Final push application trees differ from the candidate")
    pins = {row["path"]: row["sha256"] for row in observed["source_pins"]}
    require(pins.get("Scripts/CI/runtime27-release-manifest.json") == manifest_sha,
            "Final push full Release manifest differs")
    return authority


def verify(run, root, expected_sha, manifest, manifest_sha, application_trees, now=None, reuse_proof=None, *,
           required_inputs, private_system_evidence_root=None):
    require(manifest.get("full_release_acceptance_required") is True and manifest.get("configurations"), "Missing full release requirements")
    require(re.fullmatch(r"[a-f0-9]{40}", expected_sha) is not None, "Missing exact candidate SHA")
    require(run.get("status") == "completed" and run.get("conclusion") == "success", "UI acceptance run did not complete successfully")
    tested_sha = run.get("head_sha")
    if tested_sha != expected_sha:
        require(reuse_proof and reuse_proof.get("kind") == "DOCUMENTATION_ONLY_DESCENDANT"
                and reuse_proof.get("tested_sha") == tested_sha and reuse_proof.get("candidate_sha") == expected_sha
                and all(path.startswith("docs/hq-integration/") for path in reuse_proof.get("changed_paths", [])),
                "Stale/different acceptance checkout without bounded input-equivalence proof")
    if run.get("event") == "push":
        verify_final_push_receipts(run, root, tested_sha, manifest_sha, application_trees)
    else:
        require(run.get("event") == "workflow_dispatch", "Unexpected acceptance trigger")
        require(run.get("path", "").split("@")[0] == ".github/workflows/sefaria-embedded-validation.yml", "Unexpected acceptance workflow")
    completed = datetime.fromisoformat(run["updated_at"].replace("Z", "+00:00"))
    age = ((now or datetime.now(timezone.utc)) - completed).total_seconds()
    require(0 <= age <= manifest["max_age_hours"] * 3600, "Stale/future acceptance result")
    checked = verify_artifact_evidence(root, tested_sha, manifest, manifest_sha, application_trees,
                                       required_inputs=required_inputs,
                                       private_system_evidence_root=private_system_evidence_root)
    return {"status": "RELEASE_UI_GATE_PASS", "checkout_sha": expected_sha, "tested_checkout_sha": tested_sha,
            "bounded_reuse_proof": reuse_proof, **checked,
            "database_effect_claim": "NONE; actual data report and real UI assertions checked separately"}


def verify_artifact_evidence(root, tested_sha, manifest, manifest_sha, application_trees, *,
                             required_inputs, result=None, private_system_evidence_root=None):
    """Validate real files independently of the later GitHub completion check.

    The producer may check an in-memory candidate payload before publishing it.
    It never fabricates a completed workflow record to call the release gate.
    """
    require(manifest.get("full_release_acceptance_required") is True and manifest.get("configurations"),
            "Missing full release requirements")
    if result is None:
        result = json.loads(read(root, "artifacts/runtime27/result.json").read_text())
    require(result.get("status") == "EXECUTED_PASS" and result.get("full_release_acceptance") is True,
            "Missing full real UI acceptance; focused subsets/build/probe do not satisfy release")
    require(result.get("checkout_sha") == tested_sha, "Acceptance artifact checkout mismatch")
    require(result.get("release_manifest_sha256") == manifest_sha, "Missing/stale full acceptance manifest")
    require(result.get("scope") == manifest["scope"] == "full-release-ui", "Partial/non-release UI scope")
    build = json.loads(read(root, "hq-stage2/result.json").read_text())
    require(build.get("status") == "SIMULATOR_BUILD_FOR_REAL_UI_PASS" and build.get("checkout_sha") == tested_sha, "Missing actual matching app/test build")
    require(build.get("application_trees") == application_trees, "Application/dependency project fingerprints changed")
    expected_pins = required_inputs["package_pins"]
    require(expected_pins and build.get("package_pins") == expected_pins,
            "Package revisions do not match the candidate's committed lock")
    require(build.get("package_resolved_sha256") == required_inputs["package_resolved_sha256"],
            "Package lock bytes do not match the accepted candidate")
    require(build.get("actual_source_inputs_verified", 0) > 0
            and set(build.get("actual_package_checkouts", {})) == set(expected_pins),
            "Missing or unexpected actual app/package inputs")
    for package, revision in expected_pins.items():
        require(build["actual_package_checkouts"][package] == {"head": revision, "status": "CLEAN"},
                "Actual pinned package source mismatch")
    expected_sdk = required_inputs["hanlin_sdk_source"]
    require(build.get("hanlin_gitlink") == HANLIN_SOURCE["proof_pin"](required_inputs)
            and build.get("hanlin_sdk_source") == expected_sdk,
            "Original Hanlin source does not match the candidate")
    for name in ["hanlin-sdk-inputs.json", "hanlin-sdk-inputs-after.json"]:
        require(json.loads(read(root, "hq-stage2/" + name).read_text()) == expected_sdk,
                "Missing or changed original SDK source proof: " + name)
    required_configs = {row["id"]: row for row in manifest["configurations"]}
    configs = result.get("configurations", [])
    require(len(configs) == len(required_configs) and {row.get("id") for row in configs} == required_configs.keys(),
            "Missing/duplicate/partial device configurations")
    passed = 0
    oracle_executed = 0
    for actual in configs:
        required = required_configs[actual["id"]]
        require(actual.get("status") == "EXECUTED_PASS" and actual.get("device_size") == required["device_size"], "Device acceptance incomplete")
        require(str(actual.get("os_version", "")).split(".")[0] == str(manifest["required_os_major"])
                and actual.get("os_build") and actual.get("device_udid"), "Missing/wrong actual OS/device fingerprint")
        require(actual.get("data_profile") == required["data_profile"], "Wrong/missing data profile")
        for field in ["content_size", "configuration"]:
            if field in required:
                require(actual.get(field) == required[field], "Wrong/missing actual " + field)
        require(actual.get("locale") and actual.get("orientations") and actual.get("app_binary_sha256")
                and actual.get("test_binary_sha256"), "Missing locale/orientation/binary fingerprints")
        summary = json.loads(read(root, actual["summary_path"]).read_text())
        tree = json.loads(read(root, actual["tests_path"]).read_text())
        devices = tree.get("devices", [])
        require(len(devices) == 1 and devices[0].get("deviceId") == actual["device_udid"]
                and devices[0].get("osVersion") == actual["os_version"], "xcresult actual device/OS does not match configuration")
        log = read(root, actual["log_path"]).read_text()
        oracles = required.get("required_oracle_cases", [])
        checked = GUARD["verify"](summary, tree, log, required["required_ui_cases"], len(required["required_ui_cases"]),
                                  min_total_tests=len(required["required_ui_cases"]) + len(oracles), required_executed_cases=oracles)
        passed += checked["required_ui_passed"]
        oracle_executed += len(oracles)
        data = json.loads(read(root, actual["data_evidence_path"]).read_text())
        require(data.get("passed") is True and data.get("profileID") == required["data_profile"]
                and data.get("shaMatched") is True and data.get("expectedSHA256")
                and data.get("expectedSHA256") == data.get("actualSHA256")
                and data.get("quickCheck", "").lower() == "ok" and data.get("bookCount", 0) > 0,
                "Missing positive real native data installation evidence")
        if required["data_profile"] == "production":
            require(data.get("bookCount", 0) >= 7000 and data.get("extractedBytes", 0) >= 1_500_000_000,
                    "Production UI gate lacks full real corpus evidence")
    system_surfaces = None
    if (ROOT / "Source/ChavrusaText/SystemIntegration/Targets/targets.json").is_file():
        system_policy = runpy.run_path(str(ROOT / "Tests/HQ/system-integration/runtime/runtime_policy.py"))
        hosted_guard = runpy.run_path(str(ROOT / "Scripts/CI/verify-hosted-native-xctest.py"))["verify"]
        system_surfaces = system_policy["verify_result"](
            private_system_evidence_root if private_system_evidence_root is not None else root,
            ROOT, tested_sha, GUARD["verify"], hosted_guard)
    return {"required_ui_passed": passed, "separate_oracle_executed": oracle_executed,
            "configurations": sorted(required_configs), "release_manifest_sha256": manifest_sha,
            **({"system_surfaces": system_surfaces} if system_surfaces is not None else {})}



def api(path):
    return json.loads(subprocess.check_output(["gh", "api", path], text=True))


def documentation_reuse(tested_sha, candidate_sha):
    require(re.fullmatch(r"[a-f0-9]{40}", tested_sha or "") is not None, "Missing tested SHA")
    if tested_sha == candidate_sha:
        return None
    subprocess.run(["git", "merge-base", "--is-ancestor", tested_sha, candidate_sha], check=True)
    delta = subprocess.check_output(["git", "diff", "--name-only", tested_sha, candidate_sha], text=True).splitlines()
    require(all(path.startswith("docs/hq-integration/") for path in delta),
            "Changed app/test/data/dependency/tool/configuration inputs require affected-case validation")
    diff = subprocess.check_output(["git", "diff", "--binary", tested_sha, candidate_sha])
    return {"kind": "DOCUMENTATION_ONLY_DESCENDANT", "tested_sha": tested_sha, "candidate_sha": candidate_sha,
            "changed_paths": delta, "diff_sha256": hashlib.sha256(diff).hexdigest(),
            "impact": "All application, test, data-profile, dependency, tool and execution configuration bytes unchanged"}


def sha256(path):
    with path.open("rb") as source:
        return hashlib.file_digest(source, "sha256").hexdigest()


def candidate_dependency_requirements(prepared_report=None):
    # Read the committed lock, not a mutable/cache-generated replacement.
    path = "Maktabah.xcodeproj/project.xcworkspace/xcshareddata/swiftpm/Package.resolved"
    raw = subprocess.check_output(["git", "show", "HEAD:" + path], cwd=ROOT)
    rows = json.loads(raw)["pins"]
    package_pins = {row["identity"]: row["state"]["revision"] for row in rows}
    require(bool(package_pins) and len(package_pins) == len(rows)
            and all(re.fullmatch(r"[a-f0-9]{40}", revision) for revision in package_pins.values()),
            "Invalid or duplicate candidate package revisions")
    sdk_pin = subprocess.check_output(["git", "rev-parse", "HEAD:Vendor/HanlinSDK"], cwd=ROOT, text=True).strip()
    config = HANLIN_SOURCE["read_config"](ROOT)
    mode = HANLIN_SOURCE["source_mode"](config)
    result = {"package_pins": package_pins, "package_resolved_sha256": hashlib.sha256(raw).hexdigest()}
    if mode == "packages-v1":
        # Preserve the original default verifier and its complete legacy proof.
        original = runpy.run_path(str(ROOT / "Scripts/CI/prepare-hanlin-sdk.py"))
        result["hanlin_sdk_source"] = original["verify"](sdk_pin)
    else:
        require(config.get("hanlin_gitlink") == sdk_pin,
                "Application preparation pin differs from the committed SDK Gitlink")
        result.update(HANLIN_SOURCE["verify_application_source"](ROOT, config,
            **({"prepared_report": prepared_report} if prepared_report is not None else {})))
        require(HANLIN_SOURCE["proof_pin"](result) == sdk_pin,
                "Original application proof differs from the candidate Gitlink")
    return result


def verify_prepared_inputs(approved_path):
    approved = json.loads(approved_path.read_text())
    build = copy.deepcopy(approved["tested_build_report"])
    native = build["native_context"]
    expected_dependencies = candidate_dependency_requirements(
        **({"prepared_report": build} if "prepared_native_host_source" in build else {}))
    require(build.get("package_pins") == expected_dependencies["package_pins"] and build.get("hanlin_sdk_source") == expected_dependencies["hanlin_sdk_source"],
            "Prepared original package sources differ from accepted UI inputs")
    require(subprocess.check_output(["git", "rev-parse", "HEAD"], text=True).strip() == approved["candidate_sha"], "Candidate moved after UI gate")
    for path, expected in [("Podfile", native["podfile_sha256"]), ("Podfile.lock", native["pod_lock_sha256"]),
                           ("Vendor/SefariaMobile/Upstream/package-lock.json", native["npm_lock_sha256"]),
                           ("Maktabah.xcodeproj/project.xcworkspace/xcshareddata/swiftpm/Package.resolved", build["package_resolved_sha256"])]:
        require(sha256(ROOT / path) == expected, "Prepared input differs from real UI acceptance: " + path)
    require(subprocess.check_output(["git", "-C", "Vendor/SefariaMobile/Upstream", "rev-parse", "HEAD"], text=True).strip() == native["gitlink"], "Sefaria source pin changed")
    for command, expected in [(["xcodebuild", "-version"], build["xcode"]), (["node", "--version"], native["node"]),
                              (["pod", "--version"], native["cocoapods"])]:
        require(subprocess.check_output(command, text=True).strip() == expected.strip(), "Prepared toolchain differs from real UI acceptance")
    for provider in native["generated_expo_providers"]:
        require(sha256(ROOT / provider["path"]) == provider["sha256"], "Generated Expo source differs from UI acceptance")
    for generated in build.get("generated_configuration", []):
        require(sha256(ROOT / generated["path"]) == generated["compiled_sha256"], "Generated source context differs from UI acceptance")
    # Reuse the existing actual-files/package auditor. No duplicate source guard
    # or blanket dirty-source exception is introduced for the signing workflow.
    helper = runpy.run_path(str(ROOT / "Scripts/CI/hq-stage2-focused-apple.py"))
    evidence = approved_path.parent / "runtime27-prepared-inputs"
    evidence.mkdir(parents=True, exist_ok=True)
    helper["verify_actual_sources"].__globals__["OUT"] = evidence
    helper["verify_actual_sources"](build)
    return {"status": "RELEASE_UI_INPUTS_PASS", "checkout_sha": approved["candidate_sha"],
            "tested_checkout_sha": approved["tested_sha"], "actual_source_inputs_verified": build["actual_source_inputs_verified"],
            "actual_package_checkouts": build["actual_package_checkouts"],
            "hanlin_sdk_sha": HANLIN_SOURCE["proof_pin"](expected_dependencies)}



LOCAL_CONTEXT_PATH = "build/artifacts/runtime27/local-release-context.json"
LOCAL_PROVENANCE_PATH = "build/artifacts/runtime27/local-release-provenance.json"
LOCAL_CONTEXT_SCHEMA = "otzaria.runtime27-local-context/1"
LOCAL_RELEASE_SCHEMA = "otzaria.runtime27-local-complete-release/1"
LOCAL_EVIDENCE_ROOTS = ("build/artifacts", "build/hq-stage2", "build/study-layout-source-oracle")
LOCAL_PRODUCT_ROOTS = (
    "build/DerivedData/Build/Products/Debug-iphonesimulator/Maktabah.app",
    "build/DerivedData/Build/Products/Debug-iphonesimulator/Maktabah-iOSUITests-Runner.app",
    "build/ReleaseDerivedData/Build/Products/Release-iphonesimulator/Maktabah.app",
    "build/ReleaseDerivedData/Build/Products/Release-iphonesimulator/Maktabah-iOSUITests-Runner.app",
    "build/SafariPrototypeReference/DerivedData/Build/Products/Debug-iphonesimulator/SafariPrototypeReference.app",
)
LOCAL_CONTEXT_ENV = "OTZARIA_LOCAL_RELEASE_CONTEXT"
LOCAL_CONTEXT_DIGEST_ENV = "OTZARIA_LOCAL_RELEASE_CONTEXT_SHA256"


def local_module(root, name):
    return runpy.run_path(str(Path(root) / "Scripts/CI" / name))


def local_file(root, relative):
    """Only an exact regular owned file; no parent alias or external evidence."""
    root = Path(root).resolve()
    value = PurePosixPath(relative)
    require(isinstance(relative, str) and value.as_posix() == relative and relative
            and not value.is_absolute() and ".." not in value.parts
            and "." not in relative.split("/") and "\\" not in relative, "Unsafe local Release path")
    path = root / value
    require(path.resolve() == path and path.is_file() and not path.is_symlink(),
            "Missing or aliased local Release input: " + relative)
    return path


def local_record(root, relative):
    path = local_file(root, relative)
    return {"path": relative, "bytes": path.stat().st_size, "sha256": sha256(path)}


def local_identity(root, expected_sha, runtime_id):
    """Observe the execution Mac/source/toolchain; never manufacture CI identity."""
    import plistlib
    root = Path(root).resolve()
    require(sys.platform == "darwin", "Local Release requires the actual execution Mac")
    require(Path.cwd().resolve() == root, "Execute the original local Release from its exact checkout")
    require(not os.environ.get("GITHUB_RUN_ID") and not os.environ.get("GITHUB_RUN_ATTEMPT")
            and os.environ.get("GITHUB_ACTIONS") != "true",
            "Local Release cannot replace or impersonate a GitHub Actions run")
    require(re.fullmatch(r"[a-f0-9]{40}", expected_sha or ""), "Missing exact local Release SHA")
    def capture(*command):
        return subprocess.check_output(command, cwd=root, text=True, timeout=120).strip()
    require(capture("git", "rev-parse", "HEAD") == expected_sha, "Local Release checkout moved")
    require(runtime_id, "Local Release requires an explicitly selected runtime")
    selected = [row for row in json.loads(capture("xcrun", "simctl", "list", "runtimes", "-j"))["runtimes"]
                if row.get("identifier") == runtime_id and row.get("isAvailable")]
    require(len(selected) == 1, "The actual local Release runtime is unavailable")
    runtime = selected[0]
    sdk = capture("xcrun", "--sdk", "iphonesimulator", "--show-sdk-version")
    require(sdk.split(".")[0] == "27" and runtime["version"].split(".")[:2] == sdk.split(".")[:2]
            and (runtime.get("buildversion") or runtime.get("buildVersion")),
            "Local Release requires the original SDK-matched OS27 runtime")
    platform = plistlib.loads(subprocess.check_output(
        ["ioreg", "-a", "-r", "-d", "1", "-c", "IOPlatformExpertDevice"], cwd=root, timeout=120))
    machine = platform[0].get("IOPlatformUUID") if platform else None
    require(isinstance(machine, str) and machine, "Missing actual execution Mac identity")
    handoff = local_module(root, "runtime27_release_handoff.py")
    return {
        "kind": "LOCAL_MAC_EXECUTION", "repository": "davidpovarsky/Maktabah",
        "checkout_sha": expected_sha, "checkout_path": str(root),
        "machine_sha256": hashlib.sha256(machine.encode()).hexdigest(), "uid": os.getuid(),
        "macos_build": capture("sw_vers", "-buildVersion"),
        "trees": {path: capture("git", "rev-parse", "HEAD:" + path)
                  for path in ["Source", "Vendor", "Maktabah.xcodeproj", "Maktabah-iOSUITests"]},
        "release_manifest_sha256": sha256(local_file(root, "Scripts/CI/runtime27-release-manifest.json")),
        "inputs_sha256": sha256(local_file(root, "Scripts/CI/hq-stage2-focused-apple.inputs.json")),
        "reviewed_driver_inputs": handoff["reviewed_driver_inputs"](root),
        "xcode": capture("xcodebuild", "-version"),
        "swift_compiler": capture("xcrun", "swiftc", "--version").splitlines()[0],
        "sdk": sdk, "runtime": {"identifier": runtime_id, "version": runtime["version"],
                              "build": runtime.get("buildversion") or runtime.get("buildVersion")},
    }


def local_write_new(path, value):
    path = Path(path).absolute()
    require(path.parent.resolve() == path.parent, "Local receipt output may not use an aliased parent")
    require(not path.is_symlink() and not path.exists(), "Preserve the previous local Release receipt")
    path.parent.mkdir(parents=True, exist_ok=True)
    with path.open("x", encoding="utf-8") as output:
        output.write(json.dumps(value, sort_keys=True, indent=2) + "\n")
        output.flush()
        os.fsync(output.fileno())


def begin_local_release(root):
    import uuid
    root = Path(root).resolve()
    require(os.environ.get("RUNTIME27_MODE") == "release" and not os.environ.get("RUNTIME27_RELEASE_STAGE"),
            "Local provenance requires the complete original Release, never a partial build")
    require(not os.environ.get(LOCAL_CONTEXT_ENV) and not os.environ.get(LOCAL_CONTEXT_DIGEST_ENV),
            "A local Release execution must create its own fresh context")
    for relative in (LOCAL_CONTEXT_PATH, LOCAL_PROVENANCE_PATH, "build/artifacts/runtime27/result.json"):
        require(not (root / relative).exists() and not (root / relative).is_symlink(),
                "Preserve previous Release results before starting a new local execution")
    identity = local_identity(root, os.environ.get("EXPECTED_CHECKOUT_SHA"),
                              os.environ.get("FAITHFUL_RUNTIME27_IDENTIFIER"))
    value = {"schema": LOCAL_CONTEXT_SCHEMA, "status": "LOCAL_MAC_RELEASE_STARTED",
             "execution_id": str(uuid.uuid4()), "producer_pid": os.getpid(),
             "started_at": datetime.now(timezone.utc).isoformat(), "identity": identity}
    local_write_new(root / LOCAL_CONTEXT_PATH, value)
    record = local_record(root, LOCAL_CONTEXT_PATH)
    os.environ[LOCAL_CONTEXT_ENV] = str(root / LOCAL_CONTEXT_PATH)
    os.environ[LOCAL_CONTEXT_DIGEST_ENV] = record["sha256"]
    return record


def read_local_release_context(root, *, expected_record=None):
    root = Path(root).resolve()
    record = local_record(root, LOCAL_CONTEXT_PATH)
    if expected_record is None:
        require(os.environ.get(LOCAL_CONTEXT_ENV) == str(root / LOCAL_CONTEXT_PATH)
                and os.environ.get(LOCAL_CONTEXT_DIGEST_ENV) == record["sha256"],
                "Explicit local Release context path/digest is missing or changed")
    else:
        require(record == expected_record, "Local execution context was substituted")
    value = json.loads(local_file(root, LOCAL_CONTEXT_PATH).read_text())
    require(value.get("schema") == LOCAL_CONTEXT_SCHEMA and value.get("status") == "LOCAL_MAC_RELEASE_STARTED"
            and re.fullmatch(r"[a-f0-9-]{36}", value.get("execution_id", ""))
            and type(value.get("producer_pid")) is int and value["producer_pid"] > 0,
            "Invalid original local execution context")
    identity = value["identity"]
    require(identity == local_identity(root, identity["checkout_sha"], identity["runtime"]["identifier"]),
            "Local source, driver, Mac or toolchain changed")
    return value


def local_handoff_context(root):
    """Hosted producer only: no staged artifact import and no GitHub run fields."""
    context = read_local_release_context(root)
    return {**context["identity"], "local_execution_id": context["execution_id"],
            "local_context": local_record(Path(root), LOCAL_CONTEXT_PATH)}


def local_inventory(root, *, products=False):
    """Bind every actual artifact/product byte; reuse the original member verifier."""
    root = Path(root).resolve()
    handoff = local_module(root, "runtime27_release_handoff.py")
    bases = LOCAL_PRODUCT_ROOTS if products else LOCAL_EVIDENCE_ROOTS
    paths = [root / name for name in bases]
    if products:
        for name in ("build/DerivedData/Build/Products", "build/ReleaseDerivedData/Build/Products"):
            candidates = sorted((root / name).glob("*.xctestrun"))
            require(candidates, "Missing actual Xcode-generated test-run products")
            paths.extend(candidates)
    allowed = tuple(bases) + tuple(path.relative_to(root).as_posix() for path in paths)
    def validate(name):
        value = PurePosixPath(name)
        require(value.as_posix() == name and not value.is_absolute() and ".." not in value.parts
                and "." not in name.split("/") and "\\" not in name
                and any(name == base or name.startswith(base + "/") for base in allowed),
                "Local inventory member leaves its exact evidence/product root")
        return value
    found = {}
    for path in paths:
        require(path.exists() and not path.is_symlink() and path.resolve() == path,
                "Missing or aliased local evidence/product root: " + str(path))
        for entry in [path] + (sorted(path.rglob("*")) if path.is_dir() else []):
            name = entry.relative_to(root).as_posix()
            if not products and name == LOCAL_PROVENANCE_PATH:
                continue  # The externally pinned envelope cannot hash itself.
            require(products or not entry.is_symlink(), "Local raw evidence may not use aliases")
            row = handoff["member_record"](root, entry, path_validator=validate)
            if row["kind"] == "file" and not products:
                row["mtime_ns"] = entry.stat().st_mtime_ns
            found[name] = row
    for name, row in found.items():
        if row["kind"] == "symlink":
            resolved = handoff["resolve_carried_link"](name, found)
            base = next(base for base in bases if name.startswith(base + "/"))
            require(resolved.startswith(base + "/"), "Product alias leaves its immutable bundle")
    return [found[name] for name in sorted(found)]


def local_binary_fingerprints(root, result):
    """The six original Debug/Release binaries must still be physically present."""
    import plistlib
    root = Path(root).resolve()
    production = json.loads(local_file(root, "build/artifacts/production-release-acceptance.json").read_text())
    found = {}
    require(all(row.get("configuration") == ("Release" if row.get("data_profile") == "production" else "Debug")
                for row in result["configurations"]), "Native configuration cannot relabel its actual binary kind")
    for configuration, report in (("Debug", result), ("Release", production)):
        data = "DerivedData" if configuration == "Debug" else "ReleaseDerivedData"
        base = f"build/{data}/Build/Products/{configuration}-iphonesimulator/"
        names = [base + "Maktabah.app", base + "Maktabah-iOSUITests-Runner.app",
                 base + "Maktabah-iOSUITests-Runner.app/PlugIns/Maktabah-iOSUITests.xctest"]
        actual = {}
        for name in names:
            info = plistlib.loads(local_file(root, name + "/Info.plist").read_bytes())
            executable = info.get("CFBundleExecutable", "")
            require(isinstance(executable, str) and executable and "/" not in executable and executable not in {".", ".."},
                    "Invalid actual product executable")
            actual[name] = sha256(local_file(root, name + "/" + executable))
        require(report.get("built_binary_sha256") == actual,
                "Actual Debug/Release binaries differ from those used by the original UI producer")
        for name in names[:2]:
            subprocess.run(["codesign", "--verify", "--deep", "--strict", str(root / name)],
                           cwd=root, check=True, capture_output=True, timeout=180)
        for configuration_result in result["configurations"]:
            if configuration_result["configuration"] == configuration:
                require(configuration_result["app_binary_sha256"] == actual[names[0]]
                        and configuration_result["test_binary_sha256"] == actual[names[2]],
                        "A native configuration used different actual app/test binaries")
        found.update(actual)
    return found


def local_release_freshness(root, context, completed, result):
    started = datetime.fromisoformat(context["started_at"])
    require(started.tzinfo is not None and completed.tzinfo is not None and started <= completed,
            "Invalid local execution time interval")
    paths = {"build/artifacts/runtime27/result.json", "build/hq-stage2/result.json",
             "build/artifacts/runtime27-hosted/RESULT.json"}
    for config in result["configurations"]:
        paths.update("build/" + config[key] for key in ("summary_path", "tests_path", "log_path", "data_evidence_path"))
    if (Path(root) / "Source/ChavrusaText/SystemIntegration/Targets/targets.json").is_file():
        paths.add("build/artifacts/system-surfaces/RESULT.json")
    for name in paths:
        modified = local_file(root, name).stat().st_mtime
        require(started.timestamp() - 1 <= modified <= completed.timestamp() + 1,
                "A local execution cannot reuse pre-existing or future native results: " + name)


def local_checked_inputs(root, context):
    result = json.loads(local_file(root, "build/artifacts/runtime27/result.json").read_text())
    require(not result.get("error") and not result.get("interrupted")
            and result.get("local_execution_context") == local_record(root, LOCAL_CONTEXT_PATH),
            "Local complete Release did not finish with its own context")
    identity = context["identity"]
    hosted = json.loads(local_file(root, "build/artifacts/runtime27-hosted/RESULT.json").read_text())
    require(hosted.get("status") == "ORIGINAL_HOSTED_MENUS_AND_SOURCE_INPUTS_PASS"
            and hosted.get("context") == {**identity, "local_execution_id": context["execution_id"],
                                          "local_context": local_record(root, LOCAL_CONTEXT_PATH)}
            and hosted.get("native_ui_acceptance") is False and hosted.get("full_release_acceptance") is False,
            "The original hosted predecessor did not complete in this exact local execution")
    shared_settings = local_module(root, "runtime27-hosted-source-inputs.py")["verify_local_release_shared_settings"](
        root, hosted["context"])
    require(shared_settings.get("executed_total") == 8
            and shared_settings.get("source_sha") == identity["checkout_sha"]
            and shared_settings.get("native_ui_acceptance") is False
            and shared_settings.get("signed_keychain_acceptance") is False,
            "The local Release must execute its separate original SharedSettings8")
    manifest_path = local_file(root, "Scripts/CI/runtime27-release-manifest.json")
    manifest = json.loads(manifest_path.read_text())
    prepared = local_module(root, "prepared_native_host_source.py")["successful_build_report"](root)
    dependencies = candidate_dependency_requirements(prepared)
    trees = {name: identity["trees"][name] for name in ("Source", "Vendor", "Maktabah.xcodeproj")}
    checked = verify_artifact_evidence(Path(root) / "build", identity["checkout_sha"], manifest,
                                      sha256(manifest_path), trees, required_inputs=dependencies)
    require(checked["required_ui_passed"] == sum(len(row["required_ui_cases"]) for row in manifest["configurations"])
            and checked["separate_oracle_executed"] == sum(len(row.get("required_oracle_cases", []))
                                                         for row in manifest["configurations"]),
            "Local Release must execute every original UI case and separate oracle")
    return result, manifest, dependencies, {**checked, "shared_settings": shared_settings}


def local_actual_source_check(root, context):
    """Reuse the original pre-signing source/toolchain auditor without CI identity."""
    with tempfile.TemporaryDirectory(prefix="runtime27-local-source-", dir=Path(root) / "build") as directory:
        approved = Path(directory) / "approved-inputs.json"
        local_write_new(approved, {"candidate_sha": context["identity"]["checkout_sha"],
            "tested_sha": context["identity"]["checkout_sha"],
            "tested_build_report": json.loads(local_file(root, "build/hq-stage2/result.json").read_text())})
        return verify_prepared_inputs(approved)


def seal_local_release(root):
    """Called only by the full original runtime producer after its final result."""
    root = Path(root).resolve()
    context = read_local_release_context(root)
    result, manifest, dependencies, checked = local_checked_inputs(root, context)
    binaries = local_binary_fingerprints(root, result)
    products = local_inventory(root, products=True)
    evidence = local_inventory(root)
    completed = datetime.now(timezone.utc)
    local_release_freshness(root, context, completed, result)
    receipt = {"schema": LOCAL_RELEASE_SCHEMA, "status": "LOCAL_COMPLETE_RELEASE_EXECUTED_PASS",
               "producer": "Scripts/CI/runtime27.py", "stage": "complete_release",
               "context": local_record(root, LOCAL_CONTEXT_PATH), "execution_id": context["execution_id"],
               "checkout_sha": context["identity"]["checkout_sha"], "completed_at": completed.isoformat(),
               "required_inputs": dependencies, "verified": checked,
               "built_binary_sha256": binaries, "products": products, "evidence": evidence,
               "distribution_started": False, "distribution_authorization": "NOT_GRANTED_BY_UI_PROVENANCE"}
    # A producer/consumer race or source edit cannot be hidden during hashing.
    require(read_local_release_context(root) == context, "Local context changed while sealing")
    receipt["prepared_source_verification"] = local_actual_source_check(root, context)
    local_write_new(root / LOCAL_PROVENANCE_PATH, receipt)
    return local_record(root, LOCAL_PROVENANCE_PATH)


def verify_local_release(root, provenance, provenance_sha256, expected_sha, *, now=None):
    root = Path(root).resolve()
    require(Path(provenance).absolute() == root / LOCAL_PROVENANCE_PATH,
            "Local Release requires its original in-place producer envelope")
    require(re.fullmatch(r"[a-f0-9]{64}", provenance_sha256 or ""), "Pin the actual local provenance digest")
    require(sha256(local_file(root, LOCAL_PROVENANCE_PATH)) == provenance_sha256,
            "Local provenance envelope digest changed")
    receipt = json.loads(local_file(root, LOCAL_PROVENANCE_PATH).read_text())
    require(receipt.get("schema") == LOCAL_RELEASE_SCHEMA
            and receipt.get("status") == "LOCAL_COMPLETE_RELEASE_EXECUTED_PASS"
            and receipt.get("producer") == "Scripts/CI/runtime27.py" and receipt.get("stage") == "complete_release"
            and receipt.get("distribution_started") is False
            and receipt.get("distribution_authorization") == "NOT_GRANTED_BY_UI_PROVENANCE",
            "Only original complete local Release execution can qualify")
    require(receipt.get("checkout_sha") == expected_sha, "Local Release requires exactly the tested candidate SHA")
    context = read_local_release_context(root, expected_record=receipt["context"])
    require(context["identity"]["checkout_sha"] == expected_sha
            and context["execution_id"] == receipt["execution_id"], "Local execution identity mismatch")
    completed = datetime.fromisoformat(receipt["completed_at"])
    require(completed.tzinfo is not None, "Missing actual local completion timezone")
    manifest = json.loads(local_file(root, "Scripts/CI/runtime27-release-manifest.json").read_text())
    age = ((now or datetime.now(timezone.utc)) - completed).total_seconds()
    require(0 <= age <= manifest["max_age_hours"] * 3600, "Stale/future local acceptance result")
    require(local_inventory(root) == receipt["evidence"], "Local raw acceptance artifact changed or disappeared")
    require(local_inventory(root, products=True) == receipt["products"], "Actual local product byte inventory changed")
    result, manifest, dependencies, checked = local_checked_inputs(root, context)
    require(dependencies == receipt["required_inputs"] and checked == receipt["verified"],
            "Local source/dependency or full original acceptance requirements changed")
    require(local_binary_fingerprints(root, result) == receipt["built_binary_sha256"],
            "Local actual tested binaries changed")
    local_release_freshness(root, context, completed, result)
    require(local_actual_source_check(root, context) == receipt["prepared_source_verification"],
            "Actual source/toolchain no longer matches the complete local Release")
    return {"status": "RELEASE_UI_GATE_PASS", "provenance_kind": "LOCAL_MAC_COMPLETE_RELEASE",
            "checkout_sha": expected_sha, "tested_checkout_sha": expected_sha, **checked,
            "local_provenance_sha256": provenance_sha256, "execution_id": context["execution_id"],
            "local_evidence_files": sum(row["kind"] == "file" for row in receipt["evidence"]),
            "local_product_files": sum(row["kind"] == "file" for row in receipt["products"]),
            "distribution_authorization": "NOT_GRANTED_BY_UI_PROVENANCE"}


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--run")
    parser.add_argument("--local-provenance", type=Path)
    parser.add_argument("--local-provenance-sha256")
    parser.add_argument("--expected-sha")
    parser.add_argument("--check-prepared-inputs", type=Path)
    parser.add_argument("--out", type=Path, required=True)
    args = parser.parse_args()
    if args.local_provenance and any(args.out.resolve().is_relative_to((ROOT / base).resolve())
                                     for base in LOCAL_EVIDENCE_ROOTS + LOCAL_PRODUCT_ROOTS):
        parser.error("Keep gate outputs outside the sealed acceptance evidence/products")
    report = {"status": "FAIL", "distribution_started": False}
    try:
        require(not (args.run and args.local_provenance), "Choose one explicit GitHub or local Release provenance")
        require(bool(args.local_provenance) == bool(args.local_provenance_sha256),
                "Local provenance path and digest must be supplied together")
        require(not (args.check_prepared_inputs and args.local_provenance),
                "Prepared-input inspection cannot grant local full Release acceptance")
        if args.local_provenance:
            verified = verify_local_release(ROOT, args.local_provenance, args.local_provenance_sha256,
                                            args.expected_sha)
            build = json.loads(local_file(ROOT, "build/hq-stage2/result.json").read_text())
            lock = local_file(ROOT, "build/hq-stage2/resolved-Podfile.lock")
            require(sha256(lock) == build["native_context"]["pod_lock_sha256"],
                    "Local UI Podfile.lock bytes missing/mismatched")
            candidate_lock = ROOT / "Podfile.lock"
            require(not candidate_lock.is_symlink()
                    and (not candidate_lock.exists() or sha256(candidate_lock) == sha256(lock)),
                    "Current native lock differs from actual local UI")
            shutil.copyfile(lock, candidate_lock)
            local_write_new(args.out.parent / "runtime27-approved-inputs.json", {
                "candidate_sha": args.expected_sha, "tested_sha": args.expected_sha,
                "tested_build_report": build, "provenance_kind": "LOCAL_MAC_COMPLETE_RELEASE",
                "local_provenance_sha256": args.local_provenance_sha256})
            report.update(verified)
            return 0
        if args.check_prepared_inputs:
            report.update(verify_prepared_inputs(args.check_prepared_inputs))
            return 0
        require(re.fullmatch(r"[1-9][0-9]*", args.run or "") is not None, "A successful full UI acceptance run ID is mandatory")
        require(subprocess.check_output(["git", "rev-parse", "HEAD"], text=True).strip() == args.expected_sha, "Candidate SHA must match the actual checkout")
        repository = os.environ.get("GITHUB_REPOSITORY")
        require(repository == "davidpovarsky/Maktabah", "Unexpected repository")
        run = api(f"repos/{repository}/actions/runs/{args.run}")
        # Reject stale/failure before downloading potentially large artifacts.
        require(run.get("conclusion") == "success", "UI run failed")
        reuse = documentation_reuse(run.get("head_sha"), args.expected_sha)
        artifacts = api(f"repos/{repository}/actions/runs/{args.run}/artifacts?per_page=100")["artifacts"]
        selected = [v for v in artifacts if v["name"] == "runtime27-evidence" and not v["expired"]]
        require(len(selected) == 1, "Exactly one live runtime27-evidence artifact is mandatory")
        artifact = selected[0]
        with tempfile.TemporaryDirectory(prefix="runtime27-release-gate-") as folder:
            folder = Path(folder)
            archive = folder / "evidence.zip"
            with archive.open("wb") as output:
                subprocess.run(["gh", "api", f"repos/{repository}/actions/artifacts/{artifact['id']}/zip"], stdout=output, check=True)
            with archive.open("rb") as source:
                digest = hashlib.file_digest(source, "sha256").hexdigest()
            require(artifact.get("digest") == "sha256:" + digest, "Artifact ZIP digest missing/mismatched")
            destination = folder / "extracted"
            with zipfile.ZipFile(archive) as value:
                require(sum(member.file_size for member in value.infolist()) < 8 * 1024**3, "Oversized UI evidence")
                for member in value.infolist():
                    part = PurePosixPath(member.filename.replace("\\", "/"))
                    require(not part.is_absolute() and ".." not in part.parts and not re.match(r"^[A-Za-z]:", member.filename)
                            and not stat.S_ISLNK(member.external_attr >> 16), "Unsafe artifact member")
                value.extractall(destination)
            manifest_path = ROOT / "Scripts/CI/runtime27-release-manifest.json"
            manifest = json.loads(manifest_path.read_text())
            manifest_sha = hashlib.sha256(manifest_path.read_bytes()).hexdigest()
            trees = {path: subprocess.check_output(["git", "rev-parse", "HEAD:" + path], text=True).strip()
                     for path in ["Source", "Vendor", "Maktabah.xcodeproj"]}
            private_system_root = None
            if (ROOT / "Source/ChavrusaText/SystemIntegration/Targets/targets.json").is_file():
                phase = runpy.run_path(str(ROOT / "Scripts/CI/system_phase_private_evidence.py"))
                private_system_root = phase["restore_for_gate"](ROOT, destination, run)
            verified = verify(run, destination, args.expected_sha, manifest, manifest_sha, trees, reuse_proof=reuse,
                              required_inputs=candidate_dependency_requirements(),
                              private_system_evidence_root=private_system_root)
            build = json.loads(read(destination, "hq-stage2/result.json").read_text())
            lock = read(destination, "hq-stage2/resolved-Podfile.lock")
            require(sha256(lock) == build["native_context"]["pod_lock_sha256"], "UI Podfile.lock bytes missing/mismatched")
            candidate_lock = ROOT / "Podfile.lock"
            require(not candidate_lock.is_symlink(), "Occupied native lock path is a symlink")
            require(not candidate_lock.exists() or sha256(candidate_lock) == sha256(lock), "Committed/current native lock differs from tested UI")
            shutil.copyfile(lock, candidate_lock)
            args.out.parent.mkdir(parents=True, exist_ok=True)
            (args.out.parent / "runtime27-approved-inputs.json").write_text(json.dumps({"candidate_sha": args.expected_sha,
                "tested_sha": run["head_sha"], "tested_build_report": build}, indent=2) + "\n")
            report.update(verified, acceptance_run=args.run, artifact_id=artifact["id"], artifact_zip_sha256=digest)
    except (ValueError, KeyError, OSError, RuntimeError, subprocess.SubprocessError) as error:
        report.update(status="FAIL", error=str(error))
        print("::error::" + str(error), file=sys.stderr)
    finally:
        args.out.parent.mkdir(parents=True, exist_ok=True)
        args.out.write_text(json.dumps(report, indent=2) + "\n")
        print(json.dumps(report, indent=2))
    return 0 if report["status"] == "RELEASE_UI_GATE_PASS" else 1


if __name__ == "__main__":
    raise SystemExit(main())
