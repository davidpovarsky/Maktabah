#!/usr/bin/env python3
"""Supervise the unchanged original SDK Release controller on its qualified Mac.

This wrapper controls ownership, real capacity and receipt retention only. The
original controller remains responsible for every source, ABI, compiler, API,
ownership, resource, consumer, platform and archive acceptance requirement.
"""
from __future__ import annotations
import argparse
import fcntl
import hashlib
import json
import os
from pathlib import Path
import platform
import re
import signal
import subprocess
import sys
import time

BASE = Path("/Users/m1/builds/otz-integration-sdk-82e3b3e5")
PRODUCER = BASE / "original-editor-producer"
CONTROL = BASE / "original-editor-package-cache-control"
SOURCE_SHA = "f34d0ffecf613c1219ac5bab00ae2bde2ca03507"
CONTROL_SHA = "a4a52fb9d335420b429ec29b6046d10bbaab32e3"
CONTROL_TREE = "9e5bd7cf5b6d1c341c8719a6c6996b3062c28efb"
PYTHON = "/opt/homebrew/opt/python@3.12/libexec/bin/python3"
ORIGINAL_WRAPPER_SHA = "74d75ef3ffcb0637f4f5c6889fdc732c1a025cd88e14d6e3b79feebea36aae88"
LOCATOR_NAMES = (
    "OTZARIA_APPLICATION_REVIEW_BASELINE",
    "OTZARIA_REVIEWED_SDK_BASELINE",
    "OTZARIA_APPLICATION_SDK_VALIDATOR",
    "OTZARIA_APPLICATION_SDK_PROOF",
    "OTZARIA_APPLICATION_SDK_SOURCE",
)
RECEIPTS = {
    "abi-execution": ("build/application50b-postbuild03-evidence/local-execution.json",
        "a3c6c4a744b680a2705b59bc0157632ac3ad01e0b1e5ce360ac01f6983bce4c2"),
    "abi-source-before": ("build/application50b-postbuild03-evidence/source-before.json",
        "cf0e241d0721cf5c8ff1820729277834411dbb841f22c6a48302c802e5b94863"),
    "abi-receipt": ("build/application50b-postbuild03-evidence/original-native-adoption.json",
        "8cbdf461729df36bfb63b3d39dbfdec9155d966499d5380dbe61d12f065168b1"),
    "simulator-qualification": ("build/application50b-debug02-work/distribution/QUALIFICATION.json",
        "dd0a210540d3056170c30f07aa524012e5e906cad64ed98f1bc580ef9fd4198c"),
}
ARCHIVED = {
    "archived-component": ("abi_archived_component.json",
        "61bbbba15e2645a261066a21633e9ecd2bd6539d9eae4559798ee87734d3d8f3"),
    "archived-verification": ("abi_archived_verification.json",
        "196ffc4f635e9b2d750f85833916ce2834bb441408c288ef830b534b41f05356"),
}
ACCEPTED = {
    "iphonesimulator": "ACTUAL_ORIGINAL_FRAMEWORK_EXTERNAL_IMPORT_LINK_RESOURCES_PASS",
    "iphoneos": "ACTUAL_ORIGINAL_RELEASE_DEVICE_BUILD_LINK_API_PLATFORM_PASS",
}


def require(value, message):
    if not value:
        raise RuntimeError(message)


def digest(path):
    with Path(path).open("rb") as stream:
        return hashlib.file_digest(stream, "sha256").hexdigest()


def physical(path):
    path = Path(path)
    require(path.is_absolute() and path.exists() and not path.is_symlink()
            and path.resolve(strict=True) == path, "Missing or aliased input: " + str(path))
    return path


def git(root, *args):
    return subprocess.check_output(["git", "-C", str(root), *args],
                                   text=True, timeout=90).strip()


def main():
    parser = argparse.ArgumentParser(__doc__)
    parser.add_argument("--platform", choices=tuple(ACCEPTED), required=True)
    parser.add_argument("--attempt", required=True)
    parser.add_argument("--signing-team-id")
    parser.add_argument("--admission-only", action="store_true")
    args = parser.parse_args()
    require(re.fullmatch(r"[a-z0-9][a-z0-9-]{3,70}", args.attempt), "Unsafe attempt identifier")
    require(sys.version_info >= (3, 12), "Use the installed original Python 3.12")
    require(platform.system() == "Darwin" and platform.machine() == "arm64", "Actual Mac required")
    require(not any(os.environ.get(k) for k in ("GITHUB_SHA", "GITHUB_RUN_ID", "GITHUB_RUN_ATTEMPT")),
            "Do not borrow a hosted execution identity")
    for root in (BASE, PRODUCER, CONTROL):
        physical(root)
    require(git(PRODUCER, "rev-parse", "HEAD") == SOURCE_SHA
            and git(CONTROL, "rev-parse", "HEAD") == CONTROL_SHA
            and git(CONTROL, "rev-parse", "HEAD^{tree}") == CONTROL_TREE,
            "Exact original source/controller changed")
    require(not git(PRODUCER, "diff", "--name-only", "HEAD")
            and not git(CONTROL, "status", "--porcelain", "--untracked-files=all"),
            "Original source/controller has unreviewed changes")
    paths = {}
    for role, (relative, expected) in RECEIPTS.items():
        path = physical(PRODUCER / relative)
        require(digest(path) == expected, "Original receipt changed: " + role)
        paths[role] = path
    original_identity = json.loads(paths["abi-execution"].read_bytes())
    require(original_identity["host"] == {"system": platform.system(),
            "architecture": platform.machine(), "hostname": platform.node()},
            "Preserve actual qualified Mac identity; no cross-host substitution")
    for role, (name, expected) in ARCHIVED.items():
        path = physical(BASE / "original-editor-packet-host/build/original-editor-application50b-debug03" / name)
        require(digest(path) == expected, "Original archived native receipt changed: " + role)
        paths[role] = path

    environment_input = physical(BASE / "original-editor-cohort-review/native-debug02-preparation-resume01/environment.json")
    require(digest(environment_input) == "050997fd8bf5962e3cfcc3043f52640c8a052fef2f66f9756348bffc98b27945",
            "Original public input locator source changed")
    original_environment = json.loads(environment_input.read_bytes())
    env = dict(os.environ)
    for key in LOCATOR_NAMES:
        env[key] = str(physical(Path(original_environment[key])))
    env["DEVELOPER_DIR"] = "/Applications/Xcode_27.2.app/Contents/Developer"
    env["PYTHONDONTWRITEBYTECODE"] = "1"
    wrapper = physical(BASE / "original-editor-cohort-review/native-debug02/bin/xcodebuild")
    require(digest(wrapper) == ORIGINAL_WRAPPER_SHA, "Original jobs2 resource wrapper changed")
    env["PATH"] = str(wrapper.parent) + os.pathsep + env["PATH"]
    env["PYTHONPATH"] = os.pathsep.join(str(p) for p in (
        CONTROL / "Tools/OriginalEditor/ApplicationRelease",
        PRODUCER / "Tools/OriginalEditor",
        PRODUCER / "Tools/OriginalEditor/SharedRuntime",
        PRODUCER / "Tools/Hanlin",
        PRODUCER / "Tools/OriginalEditor/DeviceRelease",
    ))
    os.environ.update({k: env[k] for k in ("PATH", "DEVELOPER_DIR", "PYTHONDONTWRITEBYTECODE")})
    label = "application50b-release-" + args.platform + "-" + args.attempt
    evidence = PRODUCER / "build" / (label + "-evidence")
    work = PRODUCER / "build" / (label + "-work")
    supervision = BASE / "original-editor-cohort-review" / (label + "-supervision")
    require(all(not p.exists() and not p.is_symlink() for p in (evidence, work, supervision)),
            "Every attempt must retain fresh disjoint evidence and work")
    if args.platform == "iphoneos":
        require(re.fullmatch(r"[A-Z0-9]{10}", args.signing_team_id or ""),
                "Pass the current reviewed public host signing team")
    supervision.mkdir()
    env["OTZARIA_XCODE_RESOURCE_COMMANDS"] = str(supervision / "original-effective-xcode-commands.jsonl")
    os.environ["OTZARIA_XCODE_RESOURCE_COMMANDS"] = env["OTZARIA_XCODE_RESOURCE_COMMANDS"]
    argv = [PYTHON, "-B", str(CONTROL / "Tools/OriginalEditor/ApplicationRelease/run_release.py"),
            "--root", str(PRODUCER), "--control-root", str(CONTROL),
            "--evidence", str(evidence), "--work", str(work),
            "--platform", args.platform, "--sdk-source", SOURCE_SHA]
    for role, path in paths.items():
        argv += ["--" + role, str(path)]
    argv += ["--abi-execution-sha256", RECEIPTS["abi-execution"][1],
             "--abi-sha256", RECEIPTS["abi-receipt"][1],
             "--simulator-qualification-sha256", RECEIPTS["simulator-qualification"][1]]
    if args.platform == "iphoneos":
        argv += ["--signing-team-id", args.signing_team_id]
    # Both original donors are absent. The unchanged controller supports cold
    # original resolution when the optional --package-cache-seed is omitted.
    # No app cache or new donor is relabelled as the qualified Debug cache.
    sys.path.insert(0, "/Users/m1/.local/share/mac-storage")
    import mac_storage as storage
    storage.init()
    plan = storage.plan(argparse.Namespace(workspace=str(PRODUCER), project="anytype-swift",
        profile="original-release-" + args.platform + "-" + args.attempt,
        dependency_file=[str(PRODUCER / "Tools/Hanlin/application-sdk50b.lock.json")]))
    storage.atomic(supervision / "original-plan.json", plan)
    lock = (storage.STATE / "locks" / plan["workspace_lock_key"]).open("a")
    fcntl.flock(lock, fcntl.LOCK_EX | fcntl.LOCK_NB)
    require(storage.pinned(PRODUCER), "Original source and live build need retained owner protection")
    foreign = [r for r in storage.leases() if r.get("workspace") != str(PRODUCER)]
    foreign_growth = sum(int(r.get("estimate_incremental_bytes", 0)) for r in foreign)
    growth = 24 * 1024**3
    margin = 4 * 1024**3
    free = storage.free()
    result = {"schema": "otzaria.original-sdk-release-supervision/1",
        "status": "HOLD", "phase": "CAPACITY_ADMISSION", "started": storage.utc(),
        "source_sha": SOURCE_SHA, "control_sha": CONTROL_SHA, "host": platform.node(),
        "platform": args.platform, "command": argv, "evidence": str(evidence), "work": str(work),
        "original_debug_owner_preserved": original_identity["execution_id"],
        "package_route": "ORIGINAL_COLD_RESOLUTION_NO_SUBSTITUTED_SEED",
        "previous_79_pin_47_artifact_measurement": "RETAINED_NOT_NATIVE_RELEASE_ACCEPTANCE",
        "incremental_budget_bytes": growth, "system_margin_bytes": margin,
        "foreign_growth_bytes": foreign_growth, "free_before_bytes": free,
        "required_bytes": growth + margin + foreign_growth,
        "foreign_leases": [{k: r.get(k) for k in ("job_key", "workspace", "pid", "child_pid", "estimate_incremental_bytes")} for r in foreign],
        "new_native_acceptance": False}
    storage.atomic(supervision / "RESULT.json", result)
    if free < result["required_bytes"]:
        lock.close()
        print(json.dumps({"status": "HOLD", "result": str(supervision / "RESULT.json"),
                          "free": free, "required": result["required_bytes"]}), flush=True)
        return 73
    if args.admission_only:
        result.update(status="CAPACITY_READY", phase="ADMISSION_ONLY_NO_NATIVE_EXECUTION")
        storage.atomic(supervision / "RESULT.json", result)
        lock.close()
        print(json.dumps({"status": result["status"], "result": str(supervision / "RESULT.json"),
                          "free": free, "required": result["required_bytes"]}), flush=True)
        return 0
    lease = storage.STATE / "leases" / (plan["job_key"] + ".json")
    record = {**plan, "state": "running", "pid": os.getpid(), "started": storage.utc(),
        "owner": "/root", "conversation_id": "conv-e4c21e0a8b8f441a9f5fa58bd29d4ce3",
        "estimate_incremental_bytes": growth, "before_bytes": free, "ephemeral": False,
        "operation": "UNCHANGED_ORIGINAL_SDK_RELEASE_CONTROLLER",
        "manual_original_plan_reason": "Original Python Release orchestration; all original native/API/resource/ownership gates remain."}
    storage.atomic(lease, record)
    result.update(status="RUNNING", phase="ORIGINAL_RELEASE", lease=str(lease))
    storage.atomic(supervision / "RESULT.json", result)
    child = None
    rc = 125
    started = time.monotonic()
    try:
        with (supervision / "stdout.log").open("wb") as out, (supervision / "stderr.log").open("wb") as err:
            child = subprocess.Popen(argv, cwd=PRODUCER, env=env, stdout=out, stderr=err,
                                     start_new_session=True)
            record["child_pid"] = child.pid
            storage.atomic(lease, record)
            result["child_pid"] = child.pid
            storage.atomic(supervision / "RESULT.json", result)
            def forward(signum, frame):
                if child.poll() is None:
                    child.send_signal(signum)
            signal.signal(signal.SIGTERM, forward)
            signal.signal(signal.SIGINT, forward)
            try:
                rc = child.wait(timeout=16800)
            except subprocess.TimeoutExpired:
                result["supervisor_timeout"] = True
                child.send_signal(signal.SIGTERM)
                rc = child.wait(timeout=180)
    finally:
        if child is not None and child.poll() is None:
            child.send_signal(signal.SIGTERM)
            try:
                child.wait(timeout=180)
            except subprocess.TimeoutExpired:
                # Only the exact isolated child group created by this supervisor.
                os.killpg(child.pid, signal.SIGKILL)
                child.wait(timeout=30)
        original = evidence / "execution.json"
        original_result = json.loads(original.read_bytes()) if original.is_file() else {}
        accepted = rc == 0 and original_result.get("status") == ACCEPTED[args.platform]
        current = json.loads(lease.read_bytes())
        record.update(estimate_incremental_bytes=current.get("estimate_incremental_bytes", growth),
            state="finished", finished=storage.utc(), exit_code=rc, after_bytes=storage.free())
        storage.atomic(lease, record)
        result.update(status="PASS" if accepted else "FAIL", phase="TERMINAL",
            finished=storage.utc(), returncode=rc, elapsed_seconds=time.monotonic() - started,
            free_after_bytes=storage.free(), new_native_acceptance=accepted,
            original_status=original_result.get("status"), original_phase=original_result.get("phase"),
            original_error=original_result.get("error"), original_receipt_sha256=digest(original) if original.is_file() else None)
        storage.atomic(supervision / "RESULT.json", result)
        storage.log({"action": "original-sdk-release-terminal", **record})
        lock.close()
    print(json.dumps({"status": result["status"], "result": str(supervision / "RESULT.json"),
                      "original_status": result.get("original_status")}), flush=True)
    return 0 if result["status"] == "PASS" else 1


if __name__ == "__main__":
    raise SystemExit(main())
