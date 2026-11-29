#!/usr/bin/env python3
"""Run the unchanged original Apple speech fixture on exactly iOS 27.0.

This diagnoses a different installed toolchain/runtime from the failed 27.2
fixture. It grants no application, SDK, Release114 or TestFlight acceptance.
"""
from __future__ import annotations

import hashlib
import json
import os
from pathlib import Path
import re
import subprocess
import sys
import time


ROOT = Path(__file__).resolve().parents[2]
OUT = ROOT / "artifacts/voiceover-runtime270"
CONTRACT = ROOT / "Scripts/CI/voiceover-runtime270.inputs.json"
EXPECTED_CONTRACT = "bdb7c726761d9020aeed9502acb43ba0cdd7f904e1fa57a1aad343290126dd83"
FIXTURE = ROOT / "Tests/Diagnostics/NativeSpeechToolchain"


def check(condition, reason):
    if not condition:
        raise RuntimeError(reason)


def verify_inputs(contract):
    found = {}
    for row in contract["original_fixture_files"]:
        path = ROOT / row["path"]
        check(path.is_file() and not path.is_symlink(), "Missing original fixture file")
        raw = path.read_bytes()
        digest = hashlib.sha256(raw).hexdigest()
        blob = hashlib.sha1(("blob " + str(len(raw)) + "\0").encode() + raw).hexdigest()
        check(len(raw) == row["bytes"] and digest == row["sha256"] and blob == row["git_blob"],
              "Original diagnostic source changed: " + row["path"])
        found[row["path"]] = digest
    return found


def main():
    OUT.mkdir(parents=True, exist_ok=False)
    env = dict(os.environ)
    device = None
    receipt = {"schema": "otzaria.original-voiceover-runtime-diagnostic/1",
               "scope": "UNCHANGED_INDEPENDENT_APPLE_FIXTURE_ONLY",
               "application_native_qualified": False, "sdk_qualified": False,
               "release114_qualified": False, "testflight_uploaded": False,
               "status": "NOT_RUN", "started_at_epoch": time.time(), "commands": []}

    def run(args, *, timeout=30, log=None, allow_failure=False):
        receipt["commands"].append(args)
        if log:
            with (OUT / log).open("xb") as output:
                result = subprocess.run(args, cwd=ROOT, env=env, stdout=output,
                                        stderr=subprocess.STDOUT, timeout=timeout)
            check(allow_failure or result.returncode == 0, "Command failed: " + args[0])
            return result.returncode
        result = subprocess.run(args, cwd=ROOT, env=env, capture_output=True, text=True, timeout=timeout)
        check(allow_failure or result.returncode == 0, result.stderr.strip() or "Command failed: " + args[0])
        return result.stdout

    try:
        raw = CONTRACT.read_bytes()
        check(hashlib.sha256(raw).hexdigest() == EXPECTED_CONTRACT, "Unpinned fixture contract")
        contract = json.loads(raw)
        receipt["original_source"] = contract["original_source"]
        receipt["checkout_source"] = run(["git", "rev-parse", "HEAD"]).strip()
        receipt["source_before"] = verify_inputs(contract)
        selected = None
        for path in sorted(Path("/Applications").glob("Xcode*.app/Contents/Developer")):
            env["DEVELOPER_DIR"] = str(path)
            version = run(["/usr/bin/xcodebuild", "-version"], allow_failure=True)
            if version.splitlines()[:1] == ["Xcode 27.0"]:
                selected = {"developer_dir": str(path), "xcode": version}
                break
        check(selected is not None, "Exact Xcode 27.0 is unavailable; no fallback to the failed 27.2 configuration")
        selected["sdk"] = run(["/usr/bin/xcrun", "--sdk", "iphonesimulator", "--show-sdk-version"]).strip()
        check(selected["sdk"].split(".")[:2] == ["27", "0"], "Unexpected simulator SDK")
        selected["swift"] = run(["/usr/bin/xcrun", "swift", "--version"])
        runtimes = json.loads(run(["/usr/bin/xcrun", "simctl", "list", "runtimes", "-j"]))["runtimes"]
        matches = [r for r in runtimes if r.get("isAvailable") and r.get("version") == "27.0"
                   and r.get("buildversion") == contract["requested_runtime_build"]
                   and r.get("identifier") == "com.apple.CoreSimulator.SimRuntime.iOS-27-0"]
        check(len(matches) == 1, "Exact installed iOS 27.0 runtime is unavailable")
        runtime = matches[0]
        types = json.loads(run(["/usr/bin/xcrun", "simctl", "list", "devicetypes", "-j"]))["devicetypes"]
        matches = [d for d in types if d.get("name") == "iPad Pro 11-inch (M5)"]
        check(len(matches) == 1, "Original iPad Pro 11-inch (M5) type is unavailable")
        model = matches[0]
        receipt["toolchain"], receipt["runtime"], receipt["model"] = selected, runtime, model
        (OUT / "toolchain.json").write_text(json.dumps(selected, indent=2) + "\n")
        device = run(["/usr/bin/xcrun", "simctl", "create", "Otzaria Original Speech 27.0 "
                      + receipt["checkout_source"][:12], model["identifier"], runtime["identifier"]]).strip()
        check(re.fullmatch(r"[0-9A-Fa-f-]{36}", device) is not None, "Invalid owned simulator ID")
        receipt["created_device"] = device
        run(["/usr/bin/xcrun", "simctl", "boot", device])
        run(["/usr/bin/xcrun", "simctl", "bootstatus", device, "-b"], timeout=150, log="boot.log")
        result_path = OUT / "voiceover.xcresult"
        command = ["/usr/bin/xcodebuild", "test", "-project", str(FIXTURE / "VoiceOverHostProbe.xcodeproj"),
                   "-scheme", "VoiceOverHostProbe", "-destination", "platform=iOS Simulator,id=" + device,
                   "-parallel-testing-enabled", "NO",
                   "-only-testing:VoiceOverHostProbeUITests/VoiceOverHostProbeUITests/testAppleVoiceOverEnablesAndProducesSpeech",
                   "-derivedDataPath", str(ROOT / "build/voiceover-runtime270-derived"),
                   "-resultBundlePath", str(result_path)]
        rc = run(command, timeout=600, log="xcodebuild.log", allow_failure=True)
        receipt["xcodebuild_exit_code"] = rc
        raw_summary = run(["/usr/bin/xcrun", "xcresulttool", "get", "test-results", "summary",
                           "--path", str(result_path)])
        (OUT / "apple-summary.json").write_text(raw_summary)
        summary = json.loads(raw_summary)
        receipt["actual_test_counts"] = {k: summary.get(k) for k in
            ("passedTests", "failedTests", "skippedTests", "expectedFailures", "totalTestCount")}
        receipt["source_after"] = verify_inputs(contract)
        check(receipt["source_before"] == receipt["source_after"], "Original source changed while testing")
        check(rc == 0 and summary.get("result") == "Passed" and summary.get("passedTests") == 1
              and summary.get("totalTestCount") == 1 and summary.get("failedTests") == 0
              and summary.get("skippedTests") == 0 and summary.get("expectedFailures") == 0,
              "The original Apple speech assertion did not pass on iOS 27.0")
        receipt["status"] = "PASS_INDEPENDENT_APPLE_SPEECH_ONLY"
    except Exception as error:
        receipt["status"] = "FAIL_INDEPENDENT_APPLE_DIAGNOSTIC"
        receipt["error"] = str(error)
    finally:
        if device and re.fullmatch(r"[0-9A-Fa-f-]{36}", device):
            for operation in ("shutdown", "delete"):
                try:
                    run(["/usr/bin/xcrun", "simctl", operation, device], timeout=30, allow_failure=True)
                except Exception as error:
                    receipt.setdefault("cleanup_errors", []).append(str(error))
        receipt["finished_at_epoch"] = time.time()
        (OUT / "RESULT.json").write_text(json.dumps(receipt, indent=2, sort_keys=True) + "\n")
        print(json.dumps({k: v for k, v in receipt.items() if k not in ("commands", "runtime", "model")}))
    return 0 if receipt["status"] == "PASS_INDEPENDENT_APPLE_SPEECH_ONLY" else 1


if __name__ == "__main__":
    raise SystemExit(main())
