#!/usr/bin/env python3
"""Run the original TorahTools package and admit its actual Swift Testing XML.

This only binds source, invokes the original package and records native outcomes.
It contains no replacement package, test, tool implementation or result simulation.
"""
from pathlib import Path
import argparse
import datetime
import hashlib
import json
import os
import platform
import re
import shutil
import signal
import subprocess
import sys
import time
import xml.etree.ElementTree as ET

SDK_SHA = "73ff7415a09fa4884ac7dc7447e9a76a6b5c8548"
KIT_SHA = "fc4b0aca347e6ad9f9172231b3f06d0fba184fea"
AISDK_SHA = "abf0921c6e89e6521cc2b510ff11016b45a0ef08"
GATE_PATH = "docs/hq-integration/otz-final05-original-torahtools13-source-gate-20261203.json"
GATE_BLOB = "254b4b5e13fbe82b506cc46aaaf753bbe4653a2c"
SDK_PREFIXES = ["Packages/HanlinTorahTools", "Packages/HanlinAgentSDK", "Packages/HanlinPlatform"]
ROOT = Path(__file__).resolve().parents[2]


def write_json(path, value):
    path.write_text(json.dumps(value, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")


def fingerprint(raw):
    return {"bytes": len(raw), "sha256": hashlib.sha256(raw).hexdigest(),
            "git_blob": hashlib.sha1(b"blob " + str(len(raw)).encode() + b"\0" + raw).hexdigest()}


def git(repo, *arguments):
    return subprocess.check_output(["git", "-C", str(repo), *arguments], timeout=30)


def snapshot(repo, revision, prefixes):
    assert git(repo, "rev-parse", "HEAD").decode().strip() == revision
    assert not git(repo, "status", "--porcelain", "--untracked-files=no").strip()
    records = {}
    for entry in git(repo, "ls-tree", "-rz", revision, "--", *prefixes).split(b"\0"):
        if not entry:
            continue
        metadata, relative = entry.decode().split("\t", 1)
        mode, kind, blob = metadata.split()
        assert kind == "blob", "Original package needs an independently materialized submodule: " + relative
        path = repo / relative
        raw = os.readlink(path).encode() if mode == "120000" else path.read_bytes()
        record = fingerprint(raw)
        assert record["git_blob"] == blob, "Working source differs from original Git object: " + relative
        records[relative] = dict(record, mode=mode)
    assert records
    return records


def bounded_command(argv, log, timeout, commands, env=None, separate_stderr=False):
    started = time.monotonic()
    timed_out = False
    stderr_path = log.with_suffix(log.suffix + ".stderr") if separate_stderr else None
    errors = stderr_path.open("wb") if stderr_path else None
    try:
        with log.open("wb") as stream:
            process = subprocess.Popen(argv, cwd=ROOT, env=env, stdin=subprocess.DEVNULL,
                                       stdout=stream, stderr=errors or subprocess.STDOUT, start_new_session=True)
            try:
                code = process.wait(timeout=timeout)
            except subprocess.TimeoutExpired:
                timed_out = True
                # Only this invocation's own process group is signalled.
                os.killpg(process.pid, signal.SIGTERM)
                try:
                    process.wait(timeout=5)
                except subprocess.TimeoutExpired:
                    os.killpg(process.pid, signal.SIGKILL)
                    process.wait(timeout=5)
                code = 124
    finally:
        if errors is not None:
            errors.close()
    record = {"argv": argv, "exit_code": code, "timed_out": timed_out,
              "elapsed_seconds": time.monotonic() - started,
              "log": log.name, "log_sha256": hashlib.sha256(log.read_bytes()).hexdigest()}
    if stderr_path:
        record.update(stderr_log=stderr_path.name, stderr_sha256=hashlib.sha256(stderr_path.read_bytes()).hexdigest())
    commands.append(record)
    return code


def locks(sdk, output, suffix):
    values = {}
    for prefix in SDK_PREFIXES:
        path = sdk / prefix / "Package.resolved"
        if path.is_file():
            raw = path.read_bytes()
            values[prefix + "/Package.resolved"] = fingerprint(raw)
            (output / (Path(prefix).name + "-" + suffix + ".resolved.json")).write_bytes(raw)
    return values


def graph_nodes(node):
    yield node
    for child in node.get("dependencies", []):
        yield from graph_nodes(child)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--sdk-repo", type=Path, required=True)
    parser.add_argument("--kit-repo", type=Path, required=True)
    parser.add_argument("--artifacts-dir", type=Path, required=True)
    args = parser.parse_args()
    sdk, kit, output = args.sdk_repo.resolve(), args.kit_repo.resolve(), args.artifacts_dir.resolve()
    assert not output.exists(), "Preserve earlier acceptance output"
    output.mkdir(parents=True)
    scratch = ROOT / "build/hanlin-torah13-spm"
    assert not scratch.exists(), "Do not share an unqualified mutable compiler cache"
    started = time.monotonic()
    commands, before, after, cases = [], {}, {}, []
    result = {"schema": "otz-final05-original-torah13-apple/1", "status": "FAILED",
              "observed_at": datetime.datetime.now(datetime.timezone.utc).isoformat(),
              "sdk_revision": SDK_SHA, "kit_revision": KIT_SHA, "commands": commands,
              "cases": cases, "tests_executed": 0, "native_ui_executed": 0,
              "full_app_qualified": False, "native_artifact_abi_qualified": False}
    try:
        head = git(ROOT, "rev-parse", "HEAD").decode().strip()
        assert head == os.environ["EXPECTED_CHECKOUT_SHA"]
        gate_raw = (ROOT / GATE_PATH).read_bytes()
        assert fingerprint(gate_raw)["git_blob"] == GATE_BLOB
        gate = json.loads(gate_raw)
        expected = sorted(gate["command"]["expected_method_names"])
        assert len(expected) == len(set(expected)) == 13
        result["expected_methods"] = expected
        before = {"checkout_sha": head, "route": fingerprint(Path(__file__).read_bytes()),
                  "original_gate": fingerprint(gate_raw), "sdk_revision": SDK_SHA, "kit_revision": KIT_SHA,
                  "sdk_files": snapshot(sdk, SDK_SHA, SDK_PREFIXES),
                  "kit_files": snapshot(kit, KIT_SHA, ["Package.swift", "Sources", "Tests"])}
        for path, identity in gate["original_hanlin_required_inputs"].items():
            assert all(before["sdk_files"][path][key] == value for key, value in identity.items()), path
        assert before["kit_files"]["Package.swift"]["git_blob"] == gate["kit_package_manifest_git_blob"]
        core = {path: item for path, item in before["kit_files"].items() if path.startswith("Sources/TorahInspectorCore/")}
        assert set(core) == {item["path"] for item in gate["kit_core_members"]}
        for item in gate["kit_core_members"]:
            assert core[item["path"]]["git_blob"] == item["git_blob"]
            assert core[item["path"]]["bytes"] == item["bytes"]
        tests = sdk / "Packages/HanlinTorahTools/Tests/HanlinTorahToolsTests/HanlinTorahToolsTests.swift"
        assert sorted(re.findall(r"@Test func (\w+)\(", tests.read_text())) == expected
        assert platform.system() == "Darwin"
        disk = shutil.disk_usage(ROOT)
        source_bytes = sum(item["bytes"] for group in (before["sdk_files"], before["kit_files"]) for item in group.values())
        capacity = {"disk_free_bytes": disk.free, "disk_total_bytes": disk.total, "source_bytes": source_bytes,
                    "load_average": os.getloadavg(), "logical_cpus": os.cpu_count(),
                    "estimated_incremental_disk_bytes": 3 * 1024**3 + 3 * source_bytes,
                    "working_margin_bytes": 256 * 1024**2,
                    "estimate_basis": "Original three-package source plus fresh external SwiftPM downloads and compiler intermediates; no App archive or binary SDK production."}
        before["capacity"] = capacity
        assert disk.free > capacity["estimated_incremental_disk_bytes"] + capacity["working_margin_bytes"]
        for executable, arguments in [("vm_stat", []), ("memory_pressure", ["-Q"])]:
            selected = shutil.which(executable)
            if selected is None:
                assert executable != "vm_stat", "Actual memory observation unavailable"
                continue
            assert bounded_command([selected, *arguments], output / (executable + ".log"), 5, commands) == 0
        before["developer_directory"] = os.environ["DEVELOPER_DIR"]
        assert bounded_command(["xcodebuild", "-version"], output / "xcode-version.log", 30, commands) == 0
        assert "Xcode 27.2" in (output / "xcode-version.log").read_text()
        assert "Build version 27B52" in (output / "xcode-version.log").read_text()
        assert bounded_command(["xcrun", "swift", "--version"], output / "swift-version.log", 30, commands) == 0
        before["platform"] = {"os": platform.platform(), "architecture": platform.machine()}
        write_json(output / "source-before.json", before)

        env = dict(os.environ, TORAH_INSPECTOR_KIT_PATH=str(kit))
        package = sdk / "Packages/HanlinTorahTools"
        common = ["--package-path", str(package), "--scratch-path", str(scratch)]
        assert bounded_command(["xcrun", "swift", "package", *common, "show-dependencies", "--format", "json"],
                               output / "package-graph.json", 300, commands, env, separate_stderr=True) == 0
        graph = json.loads((output / "package-graph.json").read_text())
        nodes = list(graph_nodes(graph))
        matching_kit = [node for node in nodes if node.get("identity", "").lower() == "torahinspectorkit"]
        assert matching_kit and all(Path(node["path"]).resolve() == kit for node in matching_kit)
        before["resolved_files"] = locks(sdk, output, "before")
        resolved = json.loads((package / "Package.resolved").read_text())
        pins = {pin["identity"]: pin["state"]["revision"] for pin in resolved["pins"]}
        assert pins["swift-ai-sdk"] == AISDK_SHA
        before["resolved_revisions"] = pins
        observed_checkouts = {}
        for node in nodes:
            identity, path = node.get("identity"), node.get("path")
            if identity in pins and identity not in observed_checkouts:
                assert path
                observed_checkouts[identity] = git(Path(path), "rev-parse", "HEAD").decode().strip()
                assert observed_checkouts[identity] == pins[identity], identity
        assert set(observed_checkouts) == set(pins)
        before["resolved_checkout_revisions"] = observed_checkouts
        assert snapshot(sdk, SDK_SHA, SDK_PREFIXES) == before["sdk_files"]
        assert snapshot(kit, KIT_SHA, ["Package.swift", "Sources", "Tests"]) == before["kit_files"]
        write_json(output / "source-before.json", before)

        command = ["xcrun", "swift", "test", *common, "--jobs", "1", "--filter", "HanlinTorahToolsTests",
                   "--xunit-output", str(output / "tests.xml")]
        code = bounded_command(command, output / "swift-test.log", 1200, commands, env)
        result["swift_process_exit_code"] = code
        # Follow the original e09 run_navigation_transition.py XML boundary:
        # SwiftPM places Swift Testing results in a separate sibling XML file.
        xml = output / "tests-swift-testing.xml"
        if not xml.exists():
            xml = output / "tests.xml"
        result["raw_xml"] = xml.name
        for item in ET.parse(xml).getroot().iter("testcase"):
            cases.append({"name": item.attrib["name"], "class": item.attrib.get("classname"),
                          "status": "FAILED" if item.find("failure") is not None or item.find("error") is not None
                          else "SKIPPED" if item.find("skipped") is not None else "EXECUTED_PASS"})
        result["tests_executed"] = sum(case["status"] != "SKIPPED" for case in cases)
        actual = sorted(case["name"].split("(", 1)[0] for case in cases)
        assert code == 0 and actual == expected and all(case["status"] == "EXECUTED_PASS" for case in cases)
        result["status"] = "ACTUAL_ORIGINAL_TORAH13_PASS"
    except Exception as error:
        result["error"] = {"type": type(error).__name__, "message": str(error)}
    finally:
        # A failed compiler/test run still gets an honest source-after attempt.
        try:
            after["checkout_sha"] = git(ROOT, "rev-parse", "HEAD").decode().strip()
            after["route"] = fingerprint(Path(__file__).read_bytes())
            after["original_gate"] = fingerprint((ROOT / GATE_PATH).read_bytes())
            after["sdk_files"] = snapshot(sdk, SDK_SHA, SDK_PREFIXES)
            after["kit_files"] = snapshot(kit, KIT_SHA, ["Package.swift", "Sources", "Tests"])
            after["resolved_files"] = locks(sdk, output, "after")
            for key, value in after.items():
                if key in before:
                    assert value == before[key], key
                else:
                    assert result["status"] != "ACTUAL_ORIGINAL_TORAH13_PASS", key
            assert not git(ROOT, "status", "--porcelain", "--untracked-files=no").strip()
        except Exception as error:
            result["status"] = "FAILED"
            result["source_after_error"] = {"type": type(error).__name__, "message": str(error)}
        write_json(output / "source-before.json", before)
        write_json(output / "source-after.json", after)
        result["elapsed_seconds"] = time.monotonic() - started
        write_json(output / "RESULT.json", result)
        write_json(output / "ci-performance-report.json", {"measured_seconds": result["elapsed_seconds"],
            "commands": commands, "estimated_savings_seconds": None, "tests_executed": result["tests_executed"]})
        print(json.dumps(result, ensure_ascii=False))
    return 0 if result["status"] == "ACTUAL_ORIGINAL_TORAH13_PASS" else 1


if __name__ == "__main__":
    raise SystemExit(main())
