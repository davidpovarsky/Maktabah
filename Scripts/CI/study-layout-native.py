#!/usr/bin/env python3
"""Additive, original-provider Study16 execution; never replaces Release114.

build-observer runs only after the existing successful original app builder.
run consumes its unchanged complete original product handoff. package-inputs is
an explicit packaging operation over existing original source observations; it
cannot generate the missing third provider. seal binds the real raw upload.
"""
import argparse
from datetime import datetime, timezone
import json
import os
from pathlib import Path
import plistlib
import re
import runpy
import shutil
import subprocess
import sys
import uuid
import zipfile

import study_layout_gate as gate

ROOT = Path(__file__).resolve().parents[2]
BASE = ROOT / "build/artifacts/study-layout"
CORE = BASE / "evidence"
RAW = BASE / "raw"
BUNDLE = "com.davidpovarsky.chavrusatext"
OBSERVER_BUILD = "build/hq-stage2/study-observer-build.json"


def now():
    return datetime.now(timezone.utc).isoformat()


def write(path, value):
    path = Path(path)
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(json.dumps(value, indent=2, sort_keys=True) + "\n", encoding="utf-8")


def module(name):
    return runpy.run_path(str(ROOT / "Scripts/CI" / name))


def capture(command):
    return subprocess.check_output(command, cwd=ROOT, text=True, timeout=120).strip()


def run(command, log, *, environment=None, timeout=3600):
    # Use the one reviewed boundary, including its exact real-child controls.
    # Original gh/fixture helpers retain their authenticated parent environment.
    helper = module("hq-stage2-focused-apple.py")["xcodebuild_environment"]
    environment = helper(command, environment)
    Path(log).parent.mkdir(parents=True, exist_ok=True)
    with Path(log).open("xb") as output:
        result = subprocess.run(command, cwd=ROOT, env=environment, stdout=output,
                                stderr=subprocess.STDOUT, timeout=timeout)
    return result.returncode


def native_required():
    gate.require(sys.platform == "darwin", "Actual Apple execution is required; no portable/native substitution")
    gate.require(os.environ.get("GITHUB_REPOSITORY") == gate.REPOSITORY
                 and os.environ.get("GITHUB_EVENT_NAME") == "workflow_dispatch"
                 and os.environ.get("GITHUB_WORKFLOW_REF", "").startswith(gate.REPOSITORY + "/" + gate.WORKFLOW + "@"),
                 "Use the original validation producer")
    source = gate.source_identity(ROOT)
    gate.require(source["checkout_sha"] == os.environ.get("GITHUB_SHA") == os.environ.get("EXPECTED_CHECKOUT_SHA"),
                 "Actual producer checkout changed")
    return source


def original_test_runs(products):
    result = {}
    for target in ("Maktabah-iOS", "Maktabah-iOSNativeTests"):
        paths = list(products.glob(target + "_iphonesimulator*-arm64.xctestrun"))
        gate.require(len(paths) == 1, "Missing/ambiguous original " + target + " test-run file")
        raw = paths[0].read_bytes()
        document = plistlib.loads(raw)
        expected = "Maktabah-iOSUITests" if target == "Maktabah-iOS" else target
        gate.require(document.get("__xctestrun_metadata__", {}).get("FormatVersion") == 1
                     and set(document) == {expected, "__xctestrun_metadata__"}, "Unexpected original native test-run format/target")
        entry = document[expected]
        gate.require(not entry.get("SkipTestIdentifiers") and not entry.get("OnlyTestIdentifiers"), "Filtered original test-run file")
        gate.require((entry.get("IsUITestBundle") is True) == (expected == "Maktabah-iOSUITests"), "Wrong native/UI target kind")
        result["ui" if expected == "Maktabah-iOSUITests" else "observer"] = paths[0]
    return result


def build_observer(args):
    source = native_required()
    gate.require(not (ROOT / OBSERVER_BUILD).exists(), "Retain the existing observer build attempt")
    derived = ROOT / gate.relative(args.derived_data)
    gate.require(derived.relative_to(ROOT).as_posix().startswith("build/")
                 and derived.resolve() == derived, "DerivedData must be the original owned build path")
    build = gate.read(ROOT, "build/hq-stage2/result.json")
    gate.require(build.get("status") == "SIMULATOR_BUILD_FOR_REAL_UI_PASS"
                 and build.get("checkout_sha") == source["checkout_sha"], "Original full app build did not pass")
    products = derived / "Build/Products"
    app = products / "Debug-iphonesimulator/Maktabah.app"
    info = plistlib.loads((app / "Info.plist").read_bytes())
    gate.require(info.get("OtzariaDefaultDataProfile") == "miniTest10", "Original miniTest10 app is required")
    ui_runs = list(products.glob("Maktabah-iOS_iphonesimulator*-arm64.xctestrun"))
    gate.require(len(ui_runs) == 1, "Original UI test-run file is absent/ambiguous")
    transfer = module("runtime27_release_handoff.py")
    paths = [app, products / "Debug-iphonesimulator/Maktabah-iOSUITests-Runner.app", ui_runs[0]]
    before = transfer["inventory"](ROOT, paths)
    routes = build.get("original_editor_routes", {})
    gate.require(routes.get("path") == "build/hq-stage2/original-editor-routes.json"
                 and routes.get("sha256") == gate.digest(ROOT / routes["path"]), "Missing exact original SDK route receipt")
    projection = "build/study-observer-hosted-import"
    result = {"status": "FAIL", "source": source, "started_at": now(),
              "original_app_and_ui_before": before, "original_project_restored": False}
    prepared = False
    try:
        command = [sys.executable, "Scripts/CI/original-editor-hosted-tests.py", "prepare", "--routes", routes["path"],
                   "--routes-sha256", routes["sha256"], "--evidence", projection]
        gate.require(run(command, ROOT / "build/hq-stage2/study-observer-prepare.log") == 0, "Original hosted import projection failed")
        prepared = True
        command = ["xcodebuild", "build-for-testing", "-workspace", "Maktabah.xcworkspace", "-scheme", "Maktabah-iOSNativeTests",
                   "-clonedSourcePackagesDirPath", "build/SourcePackages", "-configuration", "Debug",
                   "-destination", "generic/platform=iOS Simulator", "-derivedDataPath", str(derived),
                   "-disableAutomaticPackageResolution", "-jobs", "2", "-showBuildTimingSummary",
                   "CODE_SIGNING_ALLOWED=YES", "CODE_SIGNING_REQUIRED=YES", "CODE_SIGN_IDENTITY=-",
                   "ARCHS=arm64", "ONLY_ACTIVE_ARCH=YES", "ENABLE_USER_SCRIPT_SANDBOXING=NO",
                   "RCT_NO_LAUNCH_PACKAGER=1", "SKIP_BUNDLING=1", "FAIL_ON_MISSING_BUNDLE=1",
                   "OTZARIA_DEFAULT_DATA_PROFILE=miniTest10"]
        result["command"] = command
        result["exit_code"] = run(command, ROOT / "build/hq-stage2/study-observer-build.log")
        gate.require(result["exit_code"] == 0, "Original hosted observer build failed")
        result["original_app_and_ui_after"] = transfer["inventory"](ROOT, paths)
        gate.require(result["original_app_and_ui_after"] == before,
                     "Observer build changed actual original app/UI products; diagnose, do not silently rebind")
        runs = original_test_runs(products)
        result["test_runs"] = {key: gate.record(ROOT, path.relative_to(ROOT).as_posix()) for key, path in runs.items()}
        result["sdk_routes"] = routes
    finally:
        if prepared:
            command = [sys.executable, "Scripts/CI/original-editor-hosted-tests.py", "restore", "--evidence", projection]
            restored = run(command, ROOT / "build/hq-stage2/study-observer-restore.log")
            result["original_project_restored"] = restored == 0
            write(ROOT / OBSERVER_BUILD, result)
            gate.require(restored == 0, "Original app project restore failed")
        else:
            write(ROOT / OBSERVER_BUILD, result)
    result.update(status="ORIGINAL_HOSTED_OBSERVER_BUILD_PASS", completed_at=now())
    write(ROOT / OBSERVER_BUILD, result)
    return 0


def package_inputs(args):
    """Seal existing original source bytes, without deriving expected study output."""
    source = gate.source_identity(ROOT)
    oracle_path, embedded = Path(args.oracle).resolve(strict=True), Path(args.embedded).resolve(strict=True)
    original = gate.verify_observation(embedded)
    expected_observer_files = {"RESULT.json"} | {label + "-" + role + ".json"
        for label in gate.RPCS for role in ("request", "response", "result")}
    gate.require({row["path"] for row in gate.inventory(embedded, exclude=())} == expected_observer_files,
                 "Original embedded directory contains missing/unreviewed observation files")
    oracle = json.loads(gate.file_bytes(oracle_path.parent, oracle_path.name))
    gate.require(oracle.get("kind") == "ACTUAL_PROVIDER_SOURCE_NOT_UI" and oracle.get("schemaVersion") == 1
                 and len(oracle.get("cases", [])) == 3
                 and {c.get("backend") for c in oracle["cases"]} == {"otzaria", "sefaria", "sefariaEmbedded"},
                 "Package requires an independently completed three-provider oracle; no synthesis/defaults")
    destination = Path(args.output).resolve()
    gate.require(not destination.exists(), "Refusing to overwrite source package")
    destination.mkdir(parents=True)
    for case in oracle["cases"]:
        for evidence in case["evidence"]:
            name = gate.relative(evidence["relativePath"], flat=True)
            raw = gate.file_bytes(oracle_path.parent, name)
            gate.require(len(raw) == evidence["bytes"] and gate.sha(raw) == evidence["sha256"], "Original provider evidence changed")
            target = destination / name
            gate.require(not target.exists() or target.read_bytes() == raw, "Conflicting original provider evidence basename")
            target.write_bytes(raw)
    embedded_case = next(c for c in oracle["cases"] if c["backend"] == "sefariaEmbedded")
    for name in ["RESULT.json"] + [label + "-" + role + ".json" for label in gate.RPCS for role in ("request", "response", "result")]:
        retained = "embedded-original-" + name
        data = gate.file_bytes(embedded, name)
        target = destination / retained
        gate.require(not target.exists() or target.read_bytes() == data, "Conflicting embedded original bytes")
        target.write_bytes(data)
        witness = {"relativePath": retained, "bytes": len(data), "sha256": gate.sha(data)}
        matches = [e for e in embedded_case["evidence"] if e["relativePath"] == retained]
        gate.require(not matches or matches == [witness], "Conflicting embedded original witness")
        if not matches:
            embedded_case["evidence"].append(witness)
    write(destination / "study-layout-oracle.json", oracle)
    package = {"schema": gate.INPUT_SCHEMA, "kind": "ACTUAL_PROVIDER_SOURCE_NOT_UI",
               "source_trees": {p: source["trees"][p] for p in ("Source", "Maktabah-iOSUITests", "Maktabah-iOSNativeTests")},
               "oracle": gate.record(destination, "study-layout-oracle.json"), "embedded_payloads": original["payloads"],
               "files": gate.inventory(destination, exclude=("STUDY_INPUTS.json",))}
    write(destination / "STUDY_INPUTS.json", package)
    gate.verify_input_package(destination, source)
    archive = destination.with_suffix(".zip")
    gate.require(not archive.exists(), "Retain the existing sealed source archive")
    with zipfile.ZipFile(archive, "x", compression=zipfile.ZIP_DEFLATED) as zipped:
        for path in sorted(destination.iterdir()):
            zipped.write(path, path.name)
    print(json.dumps({"status": "ORIGINAL_THREE_PROVIDER_SOURCE_PACKAGE_SEALED_NOT_UI_ACCEPTANCE",
                      "path": str(archive), "bytes": archive.stat().st_size, "sha256": gate.digest(archive)}))
    return 0


def source_descriptor(descriptor):
    return gate.source_descriptor(json.loads(descriptor))


def source_asset(descriptor, source):
    value = source_descriptor(descriptor)
    base = "repos/" + value["repository"]
    release = json.loads(capture(["gh", "api", base + "/releases/" + str(value["release_id"])]))
    assets = json.loads(capture(["gh", "api", base + "/releases/" + str(value["release_id"]) + "/assets?per_page=100", "--paginate", "--slurp"]))
    assets = [a for page in assets for a in page]
    gate.verify_source_asset_metadata(value, release, assets)
    BASE.mkdir(parents=True, exist_ok=True)
    archive = BASE / "original-source-package.zip"
    with archive.open("xb") as output:
        subprocess.run(["gh", "api", base + "/releases/assets/" + str(value["asset_id"]),
                        "-H", "Accept: application/octet-stream"], cwd=ROOT, stdout=output, check=True, timeout=300)
    gate.require(archive.stat().st_size == value["bytes"] and gate.digest(archive) == value["sha256"], "Downloaded source archive changed")
    gate.extract_archive(archive, CORE / "source", flat=True)
    package = gate.verify_input_package(CORE / "source", source)
    write(CORE / "source-asset.json", {"descriptor": value, "release": release,
                                     "asset": next(a for a in assets if a["id"] == value["asset_id"])})
    return package


def create_device(family, runtime):
    types = json.loads(capture(["xcrun", "simctl", "list", "devicetypes", "-j"]))["devicetypes"]
    choices = [x for x in types if x.get("name", "").startswith(family + " ")]
    if family == "iPad":
        choices = [x for x in choices if "13-inch" in x["name"]]
    gate.require(choices, "No actual supported " + family + " device type")
    # Use only the explicitly admitted runtime. A create failure is retained;
    # neither older OS fallback nor retrying failed native tests is allowed.
    dtype = choices[-1]
    udid = capture(["xcrun", "simctl", "create", "StudyLayout-" + uuid.uuid4().hex,
                    dtype["identifier"], runtime["identifier"]])
    uuid.UUID(udid)
    actual = json.loads(capture(["xcrun", "simctl", "list", "devices", "-j"]))["devices"]
    rows = [r for r in actual.get(runtime["identifier"], []) if r.get("udid") == udid]
    gate.require(len(rows) == 1, "Owned CoreSimulator device was not observed")
    return {"family": family, "udid": udid, "runtime": runtime, "device": rows[0], "device_type": dtype}


def container(udid):
    return module("miniapps-simulator-containers.py")["resolve_container"](udid, BUNDLE, "data", timeout=45)


def provision(device, app, label):
    udid = device["udid"]
    subprocess.run(["xcrun", "simctl", "boot", udid], check=True, timeout=90)
    subprocess.run(["xcrun", "simctl", "bootstatus", udid, "-b"], check=True, timeout=900)
    subprocess.run(["xcrun", "simctl", "install", udid, str(app)], check=True, timeout=600)
    (ROOT / "sim_udid.txt").write_text(udid)
    role = "ipad" if label == "13" else "iphone"
    gate.require(run([sys.executable, "Scripts/CI/prepare-faithful-ipad-fixtures.py", "--artifact-label", label],
                     RAW / (role + "-fixture.log"), timeout=720) == 0, "Original native fixture installation failed")
    target = CORE / role / "fixture.json"
    target.parent.mkdir(parents=True, exist_ok=True)
    shutil.copyfile(ROOT / ("build/artifacts/miniTest10-native-fixture-install-" + label + ".json"), target)
    return container(udid)


def execute(role, device, test_run, selectors, source_oracle=None):
    folder = CORE / role
    folder.mkdir(parents=True, exist_ok=True)
    bundle = RAW / (role + ".xcresult")
    environment = os.environ.copy()
    environment["TEST_RUNNER_FAITHFUL_VIEWPORT_DIRECTORY"] = str(container(device["udid"]) / "Documents")
    if source_oracle:
        environment["TEST_RUNNER_STUDY_LAYOUT_ORACLE_PATH"] = str(CORE / "source" / source_oracle["path"])
        environment["TEST_RUNNER_STUDY_LAYOUT_ORACLE_SHA256"] = source_oracle["sha256"]
    target = "Maktabah-iOSNativeTests" if role == "observer" else "Maktabah-iOSUITests"
    command = ["xcodebuild", "test-without-building", "-xctestrun", str(test_run),
               "-parallel-testing-enabled", "NO", "-destination", "platform=iOS Simulator,id=" + device["udid"],
               "-resultBundlePath", str(bundle), "-test-timeouts-enabled", "YES",
               "-default-test-execution-time-allowance", "600", "-maximum-test-execution-time-allowance", "600"]
    command += ["-only-testing:" + target + "/" + case for case in selectors]
    code = run(command, folder / "execution.log", environment=environment, timeout=10800)
    result = {"selectors": list(selectors), "device": device, "command": command,
              "xctestrun_sha256": gate.digest(test_run), "exit_code": code}
    # Always export genuine results even if a test failed; failure is retained.
    if bundle.is_dir():
        for name in ("summary", "tests"):
            data = subprocess.check_output(["xcrun", "xcresulttool", "get", "test-results", name, "--path", str(bundle)], timeout=120)
            (folder / (name + ".json")).write_bytes(data)
        captures = RAW / (role + "-attachments")
        subprocess.run(["xcrun", "xcresulttool", "export", "attachments", "--path", str(bundle), "--output-path", str(captures)],
                       check=True, timeout=300)
        if source_oracle:
            result["oracle_attachments"] = retain_attachments(captures, folder / "oracle-attachments", selectors,
                "study-layout-actual-source-oracle", device["udid"], target)
    write(folder / "execution.json", result)
    gate.require(code == 0, "Actual " + role + " execution failed")
    return result


def retain_attachments(captures, destination, selectors, prefix, device, target):
    guard = runpy.run_path(str(ROOT / "tools/verify_xcresult_zero_skips.py"))
    observed = gate.attachment_bindings(captures, selectors, prefix, device, target, guard)
    destination.mkdir(parents=True, exist_ok=True)
    shutil.copyfile(captures / "manifest.json", destination / "manifest.json")
    for item in observed.values():
        shutil.copyfile(captures / item["path"], destination / item["path"])
    return observed


def collect_observer(device):
    attachments = retain_attachments(RAW / "observer-attachments", CORE / "observer/result-attachments", (gate.OBSERVER,),
                                    "embedded-original-oracle-result", device["udid"], "Maktabah-iOSNativeTests")
    attachment = RAW / "observer-attachments" / attachments[gate.OBSERVER]["path"]
    result = json.loads(attachment.read_bytes())
    base = container(device["udid"]) / "Documents/StudyLayoutEmbeddedOracle"
    raw = Path(result["directory"])
    gate.require(raw.resolve(strict=True) == raw and raw.parent == base and not raw.is_symlink(),
                 "Original observer result belongs to another app/container")
    uuid.UUID(raw.name)
    gate.require((raw / "RESULT.json").read_bytes() == attachment.read_bytes(), "Native attachment/UUID directory mismatch")
    names = ["RESULT.json"] + [label + "-" + kind + ".json" for label in gate.RPCS for kind in ("request", "response", "result")]
    gate.require({row["path"] for row in gate.inventory(raw, exclude=())} == set(names),
                 "Current original observer directory contains missing/unreviewed files")
    for name in names:
        (CORE / "observer" / name).write_bytes(gate.file_bytes(raw, name))
    return gate.verify_observation(CORE / "observer")


def run_feature(args):
    source = native_required()
    gate.require(not CORE.exists() and not RAW.exists(), "Retain existing native evidence; no overwrite/retry-to-pass")
    CORE.mkdir(parents=True)
    RAW.mkdir(parents=True)
    transfer = module("runtime27_release_handoff.py")
    handoff = gate.read(ROOT, "build/runtime27-handoff/imported-build.json")
    context = transfer["context"](ROOT)
    transfer["validate_receipt"](handoff, context, "build")
    before = transfer["verify_products"](ROOT, handoff)
    # verify_products returns its diagnostic receipt; retain the full actual
    # inventory as well so the consumer can compare every admitted product.
    actual_products = transfer["product_inventory"](ROOT)
    gate.require(actual_products == handoff["products"], "Imported products differ")
    result = {"schema": gate.SCHEMA, "status": "FAIL", "source": source, "started_at": now(),
              "producer": {"repository": gate.REPOSITORY, "workflow": gate.WORKFLOW, "run_id": context["run_id"],
                           "run_attempt": context["run_attempt"], "checkout_sha": source["checkout_sha"]},
              "products_before": actual_products, "original_product_verification": before, "executions": {}}
    owned = []
    try:
        for target, origin in (("original-build.json", "build/hq-stage2/result.json"),
                               ("original-handoff.json", "build/runtime27-handoff/imported-build.json"),
                               ("handoff-import.json", "build/artifacts/runtime27/handoff-build-import-native.json"),
                               ("observer-build.json", OBSERVER_BUILD)):
            path = CORE / "build" / target
            path.parent.mkdir(parents=True, exist_ok=True)
            shutil.copyfile(ROOT / origin, path)
        import_proof = gate.read(CORE, "build/handoff-import.json")
        if import_proof.get("status") == "AUTHENTICATED_PRIVATE_SAME_RUN_HANDOFF":
            folder = ROOT / "build/runtime27-handoff/downloads" / ("private-build-" + str(import_proof["release"]["id"])
                + "-" + str(import_proof["index_asset"]["id"]))
            shutil.copyfile(folder / "build.private-index.json", CORE / "build/private-index.json")
        package = source_asset(args.source_asset, source)
        result["oracle"] = package["oracle"]
        products = ROOT / "build/DerivedData/Build/Products"
        runs = original_test_runs(products)
        original_ui = transfer["original_xctestrun"](ROOT, handoff)
        gate.require(original_ui == runs["ui"], "Study substituted another UI test-run file")
        for key, path in runs.items():
            shutil.copyfile(path, CORE / "build" / (key + ".xctestrun"))
        app = products / "Debug-iphonesimulator/Maktabah.app"
        sdk = module("original_editor_sdk_routes.py")
        sdk["restore"](ROOT, sdk["load"](ROOT), BASE / "sdk-transport")
        build = gate.read(ROOT, "build/hq-stage2/result.json")
        sdk["verify"](ROOT, "build/hq-stage2/original-editor-routes.json", "Debug", "iphonesimulator", app,
                      route_sha256=build["original_editor_routes"]["sha256"], after_ui=True)
        ipad = create_device("iPad", context["runtime"])
        owned.append(ipad)
        provision(ipad, app, "13")
        result["executions"]["observer"] = execute("observer", ipad, runs["observer"], (gate.OBSERVER,))
        current = collect_observer(ipad)
        gate.require(current["payloads"] == package["embedded_payloads"],
                     "Actual original payload mismatch; retain and diagnose exact original fields before changing source inputs")
        result["executions"]["ipad"] = execute("ipad", ipad, runs["ui"], gate.PAD, package["oracle"])
        subprocess.run(["xcrun", "simctl", "shutdown", ipad["udid"]], check=True, timeout=180)
        phone = create_device("iPhone", context["runtime"])
        owned.append(phone)
        provision(phone, app, "phone")
        result["executions"]["iphone"] = execute("iphone", phone, runs["ui"], gate.PHONE, package["oracle"])
        transfer["verify_products"](ROOT, handoff)
        result["products_after"] = transfer["product_inventory"](ROOT)
        result.update(status="NATIVE_EXECUTION_PASS_PENDING_ARTIFACT", completed_at=now())
        result["files"] = gate.inventory(CORE)
        write(CORE / "RESULT.json", result)
        # In-process verification uses the actual started/completed producer
        # interval. It never manufactures a completed GitHub workflow result.
        ongoing = {"id": context["run_id"], "run_attempt": context["run_attempt"],
                   "head_sha": source["checkout_sha"], "created_at": result["started_at"], "updated_at": result["completed_at"],
                   "event": import_proof["workflow"]["event"], "path": import_proof["workflow"]["path"]}
        gate.verify_evidence(CORE, source, ongoing, native_pending=True)
    except BaseException as error:
        result.update(status="FAIL", completed_at=now(), error={"type": type(error).__name__, "message": str(error)})
        try:
            result["files"] = gate.inventory(CORE)
        except (ValueError, OSError) as inventory_error:
            # Empty/partial native logs remain raw failure evidence. They can
            # never form a passing inventory and must not mask the first error.
            result["files"] = []
            result["failed_inventory_error"] = str(inventory_error)
        write(CORE / "RESULT.json", result)
        raise
    finally:
        for device in owned:
            # Never operate on another lane's simulator or discard raw evidence.
            try:
                subprocess.run(["xcrun", "simctl", "shutdown", device["udid"]], capture_output=True, timeout=180)
            except (OSError, subprocess.SubprocessError) as cleanup_error:
                write(RAW / ("shutdown-" + device["udid"] + ".json"),
                      {"device": device["udid"], "error": type(cleanup_error).__name__ + ": " + str(cleanup_error)})
    return 0


def seal(args):
    source = native_required()
    result = gate.read(CORE, "RESULT.json")
    gate.require(result.get("status") == "NATIVE_EXECUTION_PASS_PENDING_ARTIFACT", "No genuine completed Study execution to seal")
    gate.require(args.raw_artifact_id > 0 and re.fullmatch(r"[a-f0-9]{64}", args.raw_artifact_sha256), "Missing actual raw upload outputs")
    result["raw_artifact"] = {"name": gate.RAW_ARTIFACT, "id": args.raw_artifact_id, "digest": "sha256:" + args.raw_artifact_sha256}
    result["status"] = "STUDY_LAYOUT_ACCEPTANCE_PASS"
    write(CORE / "RESULT.json", result)
    # The final consumer authenticates real workflow completion and artifact
    # metadata. This upload binding does not assert future workflow success.
    gate.require(result["source"] == source, "Source changed before artifact sealing")
    return 0


def main():
    parser = argparse.ArgumentParser(__doc__)
    sub = parser.add_subparsers(dest="command", required=True)
    build = sub.add_parser("build-observer")
    build.add_argument("--derived-data", default="build/DerivedData")
    package = sub.add_parser("package-inputs")
    package.add_argument("--oracle", required=True)
    package.add_argument("--embedded", required=True)
    package.add_argument("--output", required=True)
    native = sub.add_parser("run")
    native.add_argument("--source-asset", required=True)
    preflight = sub.add_parser("check-source-descriptor")
    preflight.add_argument("--source-asset", required=True)
    binding = sub.add_parser("seal")
    binding.add_argument("--raw-artifact-id", required=True, type=int)
    binding.add_argument("--raw-artifact-sha256", required=True)
    args = parser.parse_args()
    if args.command == "check-source-descriptor":
        source_descriptor(args.source_asset)
        print("EXPLICIT_ORIGINAL_SOURCE_DESCRIPTOR_VALID; SOURCE_AND_NATIVE_ACCEPTANCE_NOT_RUN")
        return 0
    return {"build-observer": build_observer, "package-inputs": package_inputs, "run": run_feature, "seal": seal}[args.command](args)


if __name__ == "__main__":
    raise SystemExit(main())
