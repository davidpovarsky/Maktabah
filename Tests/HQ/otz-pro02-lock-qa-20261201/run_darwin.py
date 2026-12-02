#!/usr/bin/env python3
"""Execute the pinned original Darwin lock experiment. Exit 10 means observed RED."""
import argparse
import datetime
import errno
import hashlib
import json
import os
import pathlib
import platform
import pwd
import re
import secrets
import select
import subprocess
import sys
import time

BASE = pathlib.Path("/Users/m1/builds/Maktabah-otz-pro02-20261201")
MARKER = ".otzpro02-lock-qa-token"
SOURCE_SHA = "27fae35b4c7416f1669219486ffb0de20221e04e8036f51b527e469239a37390"
LOCK_SHA = "1b67ecc46ad9097813cad0ec08b35d20b099cc829eb7efb7b9cbb04eafab02eb"
SOURCE = "Source/Otzaria/Storage/ITorahSharedContainer.swift"


def now():
    return datetime.datetime.now(datetime.timezone.utc).isoformat()


def digest(path):
    data = path.read_bytes()
    return {"bytes": len(data), "sha256": hashlib.sha256(data).hexdigest()}


def write_json(path, value):
    with path.open("x", encoding="utf-8") as stream:
        json.dump(value, stream, ensure_ascii=False, indent=2, sort_keys=True)
        stream.write("\n")


def require(condition, message):
    if not condition:
        raise RuntimeError(message)


def verify_capsule(capsule):
    manifest = json.loads((capsule / "CAPSULE-MANIFEST.json").read_text())
    for relative, expected in manifest["files"].items():
        pure = pathlib.PurePosixPath(relative)
        require(not pure.is_absolute() and ".." not in pure.parts, "Unsafe manifest path")
        path = capsule / relative
        require(path.resolve() == path and path.is_file(), "Missing or symlink capsule input: " + relative)
        require(digest(path) == expected, "Capsule hash mismatch: " + relative)
    inputs = json.loads((capsule / "INPUTS.json").read_text())
    require(inputs["source_commit"] == "c155e91ebc164a2fa1cc962bbef483f7d1a19999", "Wrong source revision")
    require(inputs["lock_enum"]["sha256"] == LOCK_SHA, "Wrong lock enum pin")
    for entry in inputs["files"]:
        require(digest(capsule / "inputs" / entry["path"]) ==
                {"bytes": entry["bytes"], "sha256": entry["sha256"]}, "Wrong original source input")
    source = (capsule / "inputs" / SOURCE).read_bytes()
    require(hashlib.sha256(source).hexdigest() == SOURCE_SHA, "Wrong complete storage source")
    lock = source[source.index(b"enum ITorahStorageLock {"):]
    require(len(lock) == 2693 and hashlib.sha256(lock).hexdigest() == LOCK_SHA, "Lock enum changed")
    require(len(inputs["files"]) == 5, "The exact original five-file closure is required")
    return inputs, digest(capsule / "CAPSULE-MANIFEST.json")


def owned_output(raw):
    require(platform.system() == "Darwin", "Darwin is required; Linux cannot execute this acceptance")
    require(platform.machine() == "arm64", "This capsule targets the authorized arm64 Mac")
    require(os.getuid() == os.geteuid() != 0 and pwd.getpwuid(os.getuid()).pw_name == "m1",
            "Run as the ordinary m1 user, never root")
    candidate = pathlib.Path(raw)
    require(candidate.is_absolute() and candidate.parent == BASE, "Output must be a direct child of the authorized build root")
    require(re.fullmatch(r"lock-qa-[A-Za-z0-9_-]{1,100}", candidate.name) is not None, "Output must have a unique lock-qa- name")
    require(BASE.is_dir() and BASE.resolve() == BASE, "Build root is absent or a symlink")
    require(not candidate.exists() and not candidate.is_symlink(), "Output must not already exist; no reuse or cleanup")
    candidate.mkdir(mode=0o700)
    require(candidate.resolve() == candidate, "Output resolved outside the private path")
    return candidate


def command_record(argv, output, label, timeout=30):
    with (output / (label + ".stdout.log")).open("xb") as out, (output / (label + ".stderr.log")).open("xb") as err:
        process = subprocess.Popen(argv, stdout=out, stderr=err, cwd=output)
        timed_out = False
        try:
            code = process.wait(timeout=timeout)
        except subprocess.TimeoutExpired:
            timed_out = True
            process.kill()  # Only this exact owned compiler/tool child.
            code = process.wait(timeout=5)
    record = {"argv": [str(x) for x in argv], "pid": process.pid, "exit": code, "timed_out": timed_out}
    diagnostics = (output / (label + ".stderr.log")).read_text(errors="replace")
    record["diagnostic_counts"] = {
        level: len(re.findall(r"(?m)(?:^|: )" + level + r":", diagnostics))
        for level in ["warning", "error", "note"]
    }
    record["diagnostic_count_method"] = "stderr diagnostic heads; full logs remain authoritative"
    write_json(output / (label + ".EXECUTION.json"), record)
    require(not timed_out and code == 0,
            label + " failed (exit=" + str(code) + ", timeout=" + str(timed_out) + "); original logs preserved")
    return record


class Child:
    def __init__(self, executable, mode, fixture, token, output, registry):
        self.mode = mode
        self.stdout_log = (output / (mode + ".stdout.jsonl")).open("xb")
        self.stderr_log = (output / (mode + ".stderr.log")).open("xb")
        self.buffer = b""
        self.events = []
        self.commands = []
        self.signals = []
        self.process = subprocess.Popen(
            [str(executable), mode, str(fixture), token],
            stdin=subprocess.PIPE, stdout=subprocess.PIPE, stderr=self.stderr_log,
            cwd=output, bufsize=0
        )
        registry.append(self)
        self.max_alive_at_spawn = sum(child.process.poll() is None for child in registry)

    def send(self, command):
        require(self.process.poll() is None, self.mode + " exited before its command")
        self.process.stdin.write((command + "\n").encode())
        self.process.stdin.flush()
        self.commands.append({"at": now(), "command": command})

    def read(self, expected=None, timeout=8):
        deadline = time.monotonic() + timeout
        while b"\n" not in self.buffer:
            remaining = deadline - time.monotonic()
            require(remaining > 0, self.mode + " IPC response deadline exceeded")
            ready, _, _ = select.select([self.process.stdout], [], [], remaining)
            require(bool(ready), self.mode + " IPC response deadline exceeded")
            chunk = os.read(self.process.stdout.fileno(), 65536)
            require(bool(chunk), self.mode + " exited before its complete response")
            self.stdout_log.write(chunk)
            self.stdout_log.flush()
            self.buffer += chunk
        line, self.buffer = self.buffer.split(b"\n", 1)
        event = json.loads(line)
        require(event.get("pid") == self.process.pid, "Child PID receipt mismatch")
        self.events.append(event)
        if expected is not None:
            require(event.get("record") == expected, self.mode + " returned " + event.get("record", "no record"))
        return event

    def finish(self, timeout=8):
        code = self.process.wait(timeout=timeout)
        require(code == 0, self.mode + " failed with exit " + str(code))
        tail = self.process.stdout.read()
        if tail:
            self.stdout_log.write(tail)
            self.stdout_log.flush()
        require(not self.buffer and not tail, self.mode + " emitted unexpected trailing data")
        return code

    def stop_owned(self):
        if self.process.poll() is None:
            self.signals.append("terminate")
            self.process.terminate()
            try:
                self.process.wait(timeout=2)
            except subprocess.TimeoutExpired:
                self.signals.append("kill")
                self.process.kill()
                self.process.wait(timeout=5)
        tail = self.process.stdout.read()
        if tail:
            self.stdout_log.write(tail)
            self.stdout_log.flush()
        for stream in [self.process.stdin, self.process.stdout, self.stdout_log, self.stderr_log]:
            if stream is not None:
                stream.close()

    def receipt(self):
        return {
            "mode": self.mode, "pid": self.process.pid, "exit": self.process.returncode,
            "commands": self.commands, "events": self.events, "signals": self.signals,
            "max_probe_children_alive_at_spawn": self.max_alive_at_spawn
        }


def fixture(output, label, token):
    path = output / "fixtures" / label
    path.mkdir(parents=True, mode=0o700)
    (path / MARKER).write_text(token + "\n")
    os.chmod(path / MARKER, 0o600)
    return path


def successful_body(event, expected_value):
    return (event.get("error") is None and event.get("returnValue") == expected_value and
            event.get("bodyCount") == 1 and event.get("bodyMarkerExists") is True)


def refused_body(event):
    return (event.get("error") is None and event.get("returnValue") is None and
            event.get("bodyCount") == 0 and event.get("bodyMarkerExists") is False)


def classify_single(events):
    rows = {(e.get("scenario"), e.get("api")): e for e in events if e.get("record") == "lock-result"}
    probes = {e.get("scenario"): e for e in events if e.get("record") == "os-error-probe"}
    controls = []
    invariants = []
    for scenario, api, value in [
        ("healthy-before", "withLock", 71),
        ("healthy-before", "tryWithLock", 73),
        ("healthy-after", "tryWithLock", 73)
    ]:
        controls.append({"name": scenario + "/" + api, "passed": successful_body(rows[(scenario, api)], value)})
    for scenario, expected_errno in [
        ("lock-directory-is-file", errno.ENOTDIR), ("lock-file-is-directory", errno.EISDIR)
    ]:
        probe = probes[scenario]
        mkdir_matches = (probe["mkdirError"] is not None) if scenario == "lock-directory-is-file" else (probe["mkdirError"] is None)
        controls.append({
            "name": scenario + "/actual-os-error",
            "passed": probe["openResult"] < 0 and probe["openErrno"] == expected_errno and mkdir_matches,
            "actual_errno": probe["openErrno"], "expected_errno": expected_errno,
            "mkdir_error": probe["mkdirError"]
        })
        attempt = rows[(scenario, "tryWithLock")]
        controls.append({
            "name": scenario + "/original-try-fails-closed",
            "passed": attempt["bodyCount"] == 0 and attempt["bodyMarkerExists"] is False and
                      attempt["returnValue"] is None and attempt["error"] is not None,
            "error": attempt["error"]
        })
        original = rows[(scenario, "withLock")]
        observed_red = successful_body(original, 71)
        invariants.append({
            "name": scenario + "/withLock-never-runs-without-file-lock",
            "status": "FAIL" if observed_red else "UNEXPECTED_BASELINE_OUTCOME",
            "body_count": original["bodyCount"], "body_marker_exists": original["bodyMarkerExists"],
            "original_error": original["error"]
        })
    return controls, invariants


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--output", required=True, help="New direct lock-qa-* child under the authorized Mac build root")
    args = parser.parse_args()
    if platform.system() != "Darwin":
        print(json.dumps({"status": "UNSUPPORTED_PLATFORM", "darwin_runtime_executed": False, "exit": 77}))
        return 77
    capsule = pathlib.Path(__file__).resolve().parent
    inputs, package_manifest = verify_capsule(capsule)
    output = owned_output(args.output)
    started = now()
    registry = []
    result = {
        "schema": 1, "started": started, "source": inputs, "capsule_manifest": package_manifest,
        "scope": "Original Darwin lock primitive faults and migration/database name topology",
        "product_acceptance": False, "production_corpus_used": False,
        "production_migration_or_installer_executed": False, "flock_syscall_failure_injected": False,
        "host": {"system": platform.system(), "release": platform.release(), "machine": platform.machine(),
                 "node": platform.node(), "uid": os.getuid(), "user": pwd.getpwuid(os.getuid()).pw_name},
        "commands": [], "controls": [], "invariants": [],
        "compiler_policy": "Swift 6 complete concurrency; all warnings retained. Unlike the prior SDK typecheck, this diagnostic runtime build does not use -warnings-as-errors. Whole original27fa emits a code-generation unreachable-code diagnostic on Linux Swift6.4.3; no source or warning suppression is applied.",
        "darwin_probe_process_started": False,
        "status": "INCOMPLETE", "darwin_runtime_executed": False
    }
    code = 2
    try:
        for label, command in [
            ("swift-path", ["xcrun", "--find", "swiftc"]),
            ("sdk-path", ["xcrun", "--sdk", "macosx", "--show-sdk-path"])
        ]:
            result["commands"].append(command_record(command, output, label))
        swiftc = (output / "swift-path.stdout.log").read_text().strip()
        sdk = (output / "sdk-path.stdout.log").read_text().strip()
        require(pathlib.Path(swiftc).is_file() and pathlib.Path(sdk).is_dir(), "Actual Xcode paths missing")
        result["commands"].append(command_record([swiftc, "--version"], output, "swift-version"))
        executable = output / "LockProbe"
        command = [
            swiftc, "-j", "1", "-swift-version", "6", "-strict-concurrency=complete",
            "-parse-as-library", "-sdk", sdk,
            "-target", "arm64-apple-macos26.0", "-module-cache-path", str(output / "ModuleCache"),
            "-o", str(executable)
        ] + [str(capsule / "inputs" / entry["path"]) for entry in inputs["files"]] + [
            str(capsule / "LockProbe.swift"), "-lsqlite3"
        ]
        write_json(output / "COMPILE-COMMAND.json", command)
        result["commands"].append(command_record(command, output, "compile", timeout=180))
        result["executable"] = digest(executable)
        token = secrets.token_hex(32)
        single_fixture = fixture(output, "single", token)
        single = Child(executable, "single", single_fixture, token, output, registry)
        result["darwin_probe_process_started"] = True
        single_events = []
        for _ in range(10):
            event = single.read()
            single_events.append(event)
            if event["record"] in ["lock-result", "os-error-probe", "single-complete"]:
                result["darwin_runtime_executed"] = True
            if event["record"] == "single-complete":
                break
        require(single_events[-1]["record"] == "single-complete", "Single suite did not complete")
        single.finish()
        result["darwin_runtime_executed"] = True
        controls, invariants = classify_single(single_events)
        result["controls"].extend(controls)
        result["invariants"].extend(invariants)

        shared_fixture = fixture(output, "ownership", token)
        holder = Child(executable, "holder", shared_fixture, token, output, registry)
        entered = holder.read("holder-entered")
        challenger = Child(executable, "challenger", shared_fixture, token, output, registry)
        ready = challenger.read("challenger-ready")
        require(entered["sharedRoot"] == ready["sharedRoot"], "The two children do not share the same fixture")
        require(holder.process.pid != challenger.process.pid, "Two distinct owned processes are required")

        challenger.send("TRY migration-production")
        same = challenger.read("challenger-attempt")
        same_holder_alive = holder.process.poll() is None
        result["controls"].append({
            "name": "same-name-refuses-while-holder-is-in-body",
            "passed": refused_body(same) and same_holder_alive,
            "holder_pid": holder.process.pid, "challenger_pid": challenger.process.pid,
            "holder_alive": same_holder_alive
        })

        challenger.send("TRY database-mutation-production")
        different = challenger.read("challenger-attempt")
        different_holder_alive = holder.process.poll() is None
        different_red = successful_body(different, 73) and different_holder_alive
        result["invariants"].append({
            "name": "migration-name-excludes-database-mutation-name",
            "status": "FAIL" if different_red else "UNEXPECTED_BASELINE_OUTCOME",
            "scope": "Lock-name topology only; no production migration or database installer was invoked",
            "holder_alive": different_holder_alive, "body_count": different["bodyCount"],
            "body_marker_exists": different["bodyMarkerExists"]
        })

        holder.send("RELEASE")
        holder.read("holder-leaving-body")
        holder.read("holder-released")
        holder.finish()
        challenger.send("TRY migration-production")
        released = challenger.read("challenger-attempt")
        result["controls"].append({
            "name": "same-name-acquires-after-owned-holder-release",
            "passed": successful_body(released, 73),
            "holder_exit": holder.process.returncode
        })
        challenger.send("QUIT")
        challenger.read("challenger-complete")
        challenger.finish()

        verify_capsule(capsule)
        valid_controls = all(control["passed"] for control in result["controls"])
        original_red = all(row["status"] == "FAIL" for row in result["invariants"])
        result["experiment_valid"] = valid_controls and original_red
        result["status"] = "OBSERVED_ORIGINAL_RED" if result["experiment_valid"] else "CONTROL_OR_BASELINE_MISMATCH"
        code = 10 if result["experiment_valid"] else 2
    except Exception as error:
        result["status"] = "HARNESS_OR_CONTROL_FAILURE"
        result["error"] = {"type": type(error).__name__, "description": str(error)}
        result["experiment_valid"] = False
    finally:
        for child in registry:
            child.stop_owned()
        result["owned_probe_processes"] = [child.receipt() for child in registry]
        result["max_simultaneous_probe_children"] = max((child.max_alive_at_spawn for child in registry), default=0)
        result["fixture_files"] = {}
        fixtures = output / "fixtures"
        if fixtures.exists():
            for path in sorted(fixtures.rglob("*")):
                require(not path.is_symlink(), "Unexpected symlink in owned fixture")
                if path.is_file() and path.name != MARKER:
                    result["fixture_files"][str(path.relative_to(output))] = digest(path)
        result["finished"] = now()
        result["exit"] = code
        write_json(output / "RESULT.json", result)
        evidence = {}
        for path in sorted(output.rglob("*")):
            if path.is_file() and "ModuleCache" not in path.parts and path.name != MARKER:
                evidence[str(path.relative_to(output))] = digest(path)
        write_json(output / "EVIDENCE-MANIFEST.json", evidence)
    print(json.dumps({
        "status": result["status"], "exit": code, "result": str(output / "RESULT.json"),
        "result_sha256": digest(output / "RESULT.json")["sha256"],
        "product_acceptance": False, "darwin_runtime_executed": result["darwin_runtime_executed"]
    }))
    return code


if __name__ == "__main__":
    try:
        raise SystemExit(main())
    except Exception as error:
        print(json.dumps({"status": "PRECONDITION_FAILURE", "error": str(error), "exit": 2}), file=sys.stderr)
        raise SystemExit(2)
