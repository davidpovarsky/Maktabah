"""Reviewed Sentinel transport adapter; originals and all SDK gates stay unchanged.

Only the pinned Windows launcher's finite ssh function body is replaced in memory.
Validation is local source/contract inspection. This module never publishes,
registers runners, changes a route, changes trust, or calls a Sentinel API.
Actual authenticated Sentinel operations belong to the root coordinator.
"""
import argparse
import ast
import base64
import copy
import datetime
import hashlib
import json
import os
from pathlib import Path
import re
import shlex
import sys
import time

BASE = Path(r"C:\Users\DAVID\Code\Maktabah-system-integration-evidence-20261130\sdk-scaleway-fallback-20261201")
SOURCE_ROOT = BASE / "sdk-sentinel-transport-v1"
ORIGINAL = BASE / "listener-launch-v1/launch_debug_windows.py"
MAC_HOST = "host_4b47bdb65d00e49d"
MAC_LINK = "link_6b05f2866b80819186b74f8c85154eac"
MAC_STAGE = "/Users/m1/builds/otzaria-system-integration-20261130/verification/sdk-sentinel-transport-v1"
MAC_OWNER = "/Users/m1/builds/otzaria-system-integration-20261130/verification/sdk-role-listener-code-be910-20261201/listener_owner.py"
MAC_PYTHON = "/opt/homebrew/Cellar/python@3.12/3.12.16/Frameworks/Python.framework/Versions/3.12/bin/python3.12"
SDK_SOURCE = "be91054a401c4d70d1d31a81730c8dfbd281ab0d"
FILES = ("PLAN.json", "QUEUED_RUN.json", "QUEUED_JOBS.json", "DESCRIPTOR.json", "RUNNERS.json")
PACKET_LIMIT = 262144
OUTPUT_LIMIT = 1048576
BOUNDS = {"launch": 210, "post-launch-observation": 60}
SOURCE_PINS = {
    "publication-source-v1/publish_dedicated.py": "bf241c59925f22a5500c56d04264b11dcbb7470f61aa0e0d32bd0ff4c14b70c7",
    "listener-launch-v1/PLAN.md": "c2164f2c361b3416b90b9581babd6aaf4ae4286bd053d0827a299abf0bfe8eba",
    "listener-launch-v1/launch_debug_windows.py": "e1fbcc1d2d573136ad52393ef6e25a87cf7bfcf3011d7758ea7f138a1fdd20d1",
    "listener-launch-v1/listener_bootstrap.py": "d4d314ee8f50b220954b73a2781ec468f01ea02f3ca85ebfe94686eff53f8781",
    "listener-owner-v2/listener_owner.py": "31d2a01c91d55974e27c354a11d8509a1985036743552e004df810ceeb7ff05b",
}


class TransportUnknown(RuntimeError):
    pass


def need(value, reason):
    if not value:
        raise ValueError(reason)


def sha(raw):
    return hashlib.sha256(raw).hexdigest()


def now():
    return datetime.datetime.now(datetime.timezone.utc).isoformat()


def encoded(value):
    return (json.dumps(value, sort_keys=True, indent=2) + "\n").encode()


def unique_object(pairs):
    result = {}
    for key, value in pairs:
        need(key not in result, "Duplicate JSON key")
        result[key] = value
    return result


def document(raw):
    return json.loads(raw, object_pairs_hook=unique_object)


def read(path, maximum=1048576):
    path = Path(path)
    need(path.is_file() and not path.is_symlink(), "A physical regular input is required")
    raw = path.read_bytes()
    need(len(raw) <= maximum, "Input exceeds its bound")
    return raw


def save_new(path, raw):
    path = Path(path)
    pending = path.with_name(path.name + ".pending")
    with pending.open("xb") as stream:
        stream.write(raw)
        stream.flush()
        os.fsync(stream.fileno())
    # Publish complete bytes atomically without replacing another attempt.
    # A failed publication deliberately retains its pending bytes for custody.
    os.link(pending, path)
    pending.unlink()
    need(path.read_bytes() == raw, "Retained bytes differ")


def decode_packet(payload, expected_hashes=None):
    need(isinstance(payload, bytes) and 0 < len(payload) <= PACKET_LIMIT, "Five-file packet exceeds bound")
    packet = document(payload)
    need(isinstance(packet, dict) and set(packet) == set(FILES), "Exactly the five original public files are required")
    files = {}
    for name in FILES:
        need(isinstance(packet[name], str), "Packet file must be base64 text")
        raw = base64.b64decode(packet[name], validate=True)
        need(0 < len(raw) <= PACKET_LIMIT, "Empty or unbounded public file")
        files[name] = raw
    hashes = {name: sha(raw) for name, raw in files.items()}
    if expected_hashes is not None:
        need(hashes == expected_hashes, "Public file hashes differ")
    return files, hashes


def stage_path(run_id):
    need(type(run_id) is int and 0 < run_id < (1 << 63), "Use the genuine positive authenticated run ID")
    return MAC_STAGE + "/" + str(run_id) + "/debug"


def validate_target(path, run_id):
    need(path == stage_path(run_id), "Only the fixed authorized Mac staging target is allowed")


def transform_launcher(raw):
    need(sha(raw) == SOURCE_PINS["listener-launch-v1/launch_debug_windows.py"], "Original launcher source changed")
    original = ast.parse(raw, filename=str(ORIGINAL))
    changed = copy.deepcopy(original)
    indices = [index for index, node in enumerate(original.body)
               if isinstance(node, ast.FunctionDef) and node.name == "ssh"]
    need(len(indices) == 1, "The original finite transport seam is not unique")
    index = indices[0]
    replacement = ast.parse("return _sentinel_transport(name, remote, payload, timeout, globals())").body
    changed.body[index].body = replacement
    ast.fix_missing_locations(changed)
    for position, (before, after) in enumerate(zip(original.body, changed.body)):
        if position != index:
            need(ast.dump(before, include_attributes=False) == ast.dump(after, include_attributes=False),
                 "A non-transport original statement changed")
    before, after = copy.deepcopy(original.body[index]), copy.deepcopy(changed.body[index])
    before.body = after.body = []
    need(ast.dump(before, include_attributes=False) == ast.dump(after, include_attributes=False),
         "Original transport name/signature/decorators changed")
    return compile(changed, str(ORIGINAL), "exec"), len(original.body)


def validate_sources(base=BASE):
    """Local reads and AST compilation only: no process, network or actual-run directory."""
    retained = {}
    for relative, expected in SOURCE_PINS.items():
        raw = read(base / relative, 65536)
        need(sha(raw) == expected, "Original source pin changed: " + relative)
        if relative.endswith(".py"):
            ast.parse(raw, filename=str(base / relative))
        retained[relative] = {"bytes": len(raw), "sha256": expected}
    _, statements = transform_launcher(read(base / "listener-launch-v1/launch_debug_windows.py", 65536))
    return {"status": "SOURCE_ONLY_TRANSPORT_SEAM_VERIFIED", "originals": retained,
            "unchanged_top_level_statement_count": statements - 1,
            "changed_function_body_only": "ssh",
            "listenerStarted": False, "publicationAttempted": False, "sdkAcceptance": False}


def launch_command(run_id, hashes, bootstrap):
    """Reconstruct the exact original stdin packet; execute unchanged pinned bootstrap."""
    stage = stage_path(run_id)
    need(set(hashes) == set(FILES) and all(isinstance(value, str) and re.fullmatch(r"[0-9a-f]{64}", value)
         for value in hashes.values()), "Wrong staging inventory or exact hashes")
    need(sha(bootstrap) == SOURCE_PINS["listener-launch-v1/listener_bootstrap.py"], "Bootstrap source changed")
    # No environment, trust, permission, owner, timeout or bootstrap predicate is patched.
    code = (
        "import base64,hashlib,io,json,pathlib,sys\n"
        "stage=pathlib.Path(" + repr(stage) + ")\n"
        "expected=" + repr(hashes) + "\n"
        "assert stage.resolve(strict=True)==stage and stage.is_dir()\n"
        "files={}\n"
        "for name,digest in expected.items():\n"
        " p=stage/name\n"
        " assert p.is_file() and not p.is_symlink() and p.stat().st_size<=" + str(PACKET_LIMIT) + "\n"
        " raw=p.read_bytes()\n"
        " assert hashlib.sha256(raw).hexdigest()==digest\n"
        " files[name]=base64.b64encode(raw).decode()\n"
        "raw=(json.dumps(files,sort_keys=True)+'\\n').encode()\n"
        "assert len(raw)<=" + str(PACKET_LIMIT) + "\n"
        "sys.stdin=io.TextIOWrapper(io.BytesIO(raw))\n"
        "bootstrap=base64.b64decode(" + repr(base64.b64encode(bootstrap).decode()) + ",validate=True)\n"
        "assert hashlib.sha256(bootstrap).hexdigest()==" + repr(SOURCE_PINS["listener-launch-v1/listener_bootstrap.py"]) + "\n"
        "exec(compile(bootstrap,'<unchanged-original-listener-bootstrap>','exec'))\n"
    )
    return shlex.quote(MAC_PYTHON) + " -B -c " + shlex.quote(code)


def validate_launch_reply(reply):
    need(isinstance(reply, dict) and reply.get("ok") is True
         and reply.get("host") == MAC_HOST and reply.get("tool") == "exec"
         and reply.get("status") == "running"
         and re.fullmatch(r"job_[A-Za-z0-9]+", reply.get("job_id", "")), "Missing actual bound Sentinel launch job")


def classify_terminal(launch_reply, notification):
    """Only a genuinely terminal, matching advertised Sentinel exec job can return."""
    validate_launch_reply(launch_reply)
    need(isinstance(notification, dict) and notification.get("ok") is True, "Sentinel outcome is unknown")
    job = notification.get("job", {})
    need(job.get("id") == launch_reply["job_id"] and job.get("host") == MAC_HOST
         and job.get("tool") == "exec" and job.get("type") == "job_result",
         "Terminal job does not belong to this authenticated Mac exec")
    need(job.get("status") in ("succeeded", "failed") and type(job.get("exit_code")) is int
         and job.get("finished_at") and job.get("output_truncated") is False,
         "Bootstrap is not demonstrably terminal; no observation or replay")
    need((job["status"] == "succeeded") == (job["exit_code"] == 0), "Terminal status and exit code disagree")
    started = datetime.datetime.fromisoformat(job.get("started_at", ""))
    finished = datetime.datetime.fromisoformat(job["finished_at"])
    need(started.tzinfo is not None and finished.tzinfo is not None and finished >= started,
         "Missing actual ordered terminal job timestamps")
    output = job.get("output")
    need(isinstance(output, str) and len(output.encode()) <= OUTPUT_LIMIT, "Missing or oversized real terminal output")
    return job["exit_code"], output.encode()


class TransportSession:
    def __init__(self):
        self.started = time.monotonic()
        self.bootstrap_terminal = False
        self.seen = set()
        self.operation_root = None

    def call(self, name, remote, payload, timeout, original):
        need(name in BOUNDS and timeout == BOUNDS[name] and name not in self.seen, "One exact finite operation only")
        if name == "post-launch-observation":
            need(self.bootstrap_terminal and self.seen == {"launch"}, "Uncertain bootstrap forbids observation")
        else:
            need(not self.seen, "A bootstrap cannot be replayed")
        self.seen.add(name)
        run_id = original["result"]["runID"]
        target = stage_path(run_id)
        native_evidence = original["result"]["nativeEvidence"]
        need(native_evidence == "/Users/m1/builds/otzaria-system-integration-20261130/verification/sdk-role-listeners-20261201/"
             + str(run_id) + "/debug", "Original private owner scope changed")
        if name == "launch":
            expected_remote = shlex.quote(MAC_PYTHON) + " -B -c " + shlex.quote(
                "import base64;exec(base64.b64decode(" + repr(base64.b64encode(original["NATIVE"]).decode()) + "))")
            need(remote == expected_remote, "Original bootstrap invocation changed")
            files, hashes = decode_packet(payload)
            for filename, raw in files.items():
                need(read(original["OUT"] / filename, PACKET_LIMIT) == raw, "Original retained input differs from stdin")
            command = launch_command(run_id, hashes, original["NATIVE"])
        else:
            need(payload is None, "Observation may not carry a new launch payload")
            command = (shlex.quote(MAC_PYTHON) + " -B " + shlex.quote(MAC_OWNER)
                + " --plan " + shlex.quote(native_evidence + "/PLAN.json")
                + " --plan-sha256 " + original["result"]["nativePlanSHA256"] + " --observe")
            need(remote == command, "Original read-only observation changed")
            files, hashes = {}, {}
        if self.operation_root is None:
            self.operation_root = SOURCE_ROOT / "actual-transport" / str(run_id) / "debug"
            need(not self.operation_root.exists(), "Existing transport intent forbids a new session")
            self.operation_root.mkdir(parents=True)
        request_root = self.operation_root / name
        request_root.mkdir()
        request = {"schema": "otzaria.original-sdk-sentinel-transport-request/1", "createdAt": now(),
            "operation": name, "runID": run_id, "jobID": original["result"]["jobID"],
            "source": SDK_SOURCE, "planSHA256": original["result"]["nativePlanSHA256"],
            "hostID": MAC_HOST, "linkID": MAC_LINK, "macStaging": target,
            "originalLauncherSHA256": SOURCE_PINS["listener-launch-v1/launch_debug_windows.py"],
            "ownerSourceSHA256": SOURCE_PINS["listener-owner-v2/listener_owner.py"],
            "bootstrapSHA256": SOURCE_PINS["listener-launch-v1/listener_bootstrap.py"],
            "timeoutSeconds": timeout, "command": command, "commandSHA256": sha(command.encode()),
            "files": {filename: {"source": str(original["OUT"] / filename), "target": target + "/" + filename,
                                "bytes": len(raw), "sha256": hashes[filename]}
                      for filename, raw in files.items()},
            "noReplay": True, "sdkAcceptance": False}
        request_raw = encoded(request)
        save_new(request_root / "REQUEST.json", request_raw)
        original["result"].setdefault("sentinelTransport", []).append({
            "operation": name, "request": str(request_root / "REQUEST.json"), "requestSHA256": sha(request_raw),
            "transport": "NEW_REVIEWED_SENTINEL_ADAPTER", "timeoutSeconds": timeout})
        print(json.dumps({"transportRequest": str(request_root / "REQUEST.json"),
                          "requestSHA256": sha(request_raw), "operation": name}), flush=True)
        deadline = min(time.monotonic() + timeout, self.started + 700)
        while time.monotonic() < deadline:
            if (request_root / "UNKNOWN.json").exists():
                raise TransportUnknown("Authenticated transport outcome remains unknown; no observation/replay")
            if (request_root / "TERMINAL.json").exists():
                result = document(read(request_root / "TERMINAL.json", 2 * OUTPUT_LIMIT))
                need(result["requestSHA256"] == sha(request_raw), "Response belongs to another transport request")
                rc, output = classify_terminal(result["launchReply"], result["notification"])
                save_new(request_root / "CONSUMED.json", encoded({
                    "requestSHA256": sha(request_raw), "sentinelJobID": result["launchReply"]["job_id"],
                    "terminalExitCode": rc, "outputSHA256": sha(output), "consumedAt": now(),
                    "originalOwnerStillRequiresSeparateObservation": name == "launch"}))
                if name == "launch":
                    self.bootstrap_terminal = True
                return rc, output
            time.sleep(0.1)
        save_new(request_root / "UNKNOWN.json", encoded({
            "requestSHA256": sha(request_raw), "state": "TRANSPORT_DEADLINE_NO_REPLAY",
            "observedAt": now(), "mayObserve": False, "mayReplay": False}))
        raise TransportUnknown("Finite Sentinel transport deadline; retained outcome forbids observation/replay")


def request_record(path):
    path = Path(path)
    need(path.name == "REQUEST.json" and path.resolve().is_relative_to((SOURCE_ROOT / "actual-transport").resolve()),
         "Record only an owned actual transport request")
    raw = read(path, 65536)
    value = document(raw)
    need(value["source"] == SDK_SOURCE and value["hostID"] == MAC_HOST and value["linkID"] == MAC_LINK,
         "Wrong source or authenticated target")
    validate_target(value["macStaging"], value["runID"])
    operation = value["operation"]
    need(operation in BOUNDS and value["timeoutSeconds"] == BOUNDS[operation], "Wrong finite command bound")
    need(path == SOURCE_ROOT / "actual-transport" / str(value["runID"]) / "debug" / operation / "REQUEST.json",
         "Request identity differs from its owned directory")
    need(re.fullmatch(r"[0-9a-f]{64}", value["planSHA256"]), "Missing exact original plan SHA")
    need(value["originalLauncherSHA256"] == SOURCE_PINS["listener-launch-v1/launch_debug_windows.py"]
         and value["ownerSourceSHA256"] == SOURCE_PINS["listener-owner-v2/listener_owner.py"]
         and value["bootstrapSHA256"] == SOURCE_PINS["listener-launch-v1/listener_bootstrap.py"],
         "Original transport source bindings changed")
    original_out = BASE / "listener-debug-launch-actual-01"
    plan_raw = read(original_out / "PLAN.json", 65536)
    plan = document(plan_raw)
    need(sha(plan_raw) == value["planSHA256"] and plan["source"] == SDK_SOURCE
         and plan["runID"] == value["runID"] and plan["jobID"] == value["jobID"] and plan["role"] == "debug",
         "Transport request differs from the real original retained plan")
    if operation == "launch":
        need(set(value["files"]) == set(FILES), "Exactly five upload targets are required")
        hashes = {}
        for filename in FILES:
            row = value["files"][filename]
            need(row["source"] == str(original_out / filename)
                 and row["target"] == value["macStaging"] + "/" + filename,
                 "Upload source or fixed target changed")
            data = read(original_out / filename, PACKET_LIMIT)
            need(len(data) == row["bytes"] and sha(data) == row["sha256"], "Upload bytes changed")
            hashes[filename] = row["sha256"]
        expected_command = launch_command(value["runID"], hashes,
            read(BASE / "listener-launch-v1/listener_bootstrap.py", 65536))
    else:
        need(value["files"] == {}, "Observation cannot stage new launch inputs")
        evidence = "/Users/m1/builds/otzaria-system-integration-20261130/verification/sdk-role-listeners-20261201/" + str(value["runID"]) + "/debug"
        expected_command = (shlex.quote(MAC_PYTHON) + " -B " + shlex.quote(MAC_OWNER)
            + " --plan " + shlex.quote(evidence + "/PLAN.json")
            + " --plan-sha256 " + value["planSHA256"] + " --observe")
    need(value["command"] == expected_command and sha(expected_command.encode()) == value["commandSHA256"],
         "Reviewed exact Mac command bytes differ")
    return path, raw, value


def record_launch(request_path, launch_reply):
    """Retain the actual initial MCP job response immediately, before waiting."""
    path, _, _ = request_record(request_path)
    validate_launch_reply(launch_reply)
    need(not (path.parent / "UNKNOWN.json").exists(), "Unknown outcome forbids another dispatch")
    save_new(path.parent / "ACTUAL_EXEC_LAUNCH_REPLY.json", encoded(launch_reply))
    return {"request": str(path), "sentinelJobID": launch_reply["job_id"]}


def record_terminal(request_path, notification):
    """Coordinator supplies actual MCP outputs; no IDs or receipts are invented."""
    path, raw, _ = request_record(request_path)
    launch_reply = document(read(path.parent / "ACTUAL_EXEC_LAUNCH_REPLY.json", 65536))
    save_new(path.parent / "ACTUAL_JOB_NOTIFICATION.json", encoded(notification))
    try:
        classify_terminal(launch_reply, notification)
    except (ValueError, TypeError, KeyError) as error:
        record_unknown(request_path, {"errorType": type(error).__name__, "error": str(error),
                                    "notificationSHA256": sha(encoded(notification))})
        raise
    need(not (path.parent / "UNKNOWN.json").exists(), "An unknown/expired outcome cannot be revived")
    save_new(path.parent / "TERMINAL.json", encoded({"requestSHA256": sha(raw),
        "recordedAt": now(), "launchReply": launch_reply, "notification": notification}))
    return {"request": str(path), "sentinelJobID": launch_reply["job_id"], "terminalRecorded": True}


def record_unknown(request_path, actual_tool_error):
    path, raw, _ = request_record(request_path)
    need(not (path.parent / "TERMINAL.json").exists(), "A terminal response already exists")
    save_new(path.parent / "UNKNOWN.json", encoded({"requestSHA256": sha(raw),
        "observedAt": now(), "state": "ACTUAL_TOOL_OUTCOME_UNKNOWN_NO_REPLAY",
        "actualToolError": actual_tool_error, "mayObserve": False, "mayReplay": False}))


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--validate-source", action="store_true")
    parser.add_argument("--execute", action="store_true")
    parser.add_argument("--publication-sha256")
    args = parser.parse_args()
    need(args.validate_source != args.execute, "Choose source validation or explicit coordinator execution")
    validation = validate_sources()
    if args.validate_source:
        need(args.publication_sha256 is None, "Source validation does not consume a publication/run")
        print(json.dumps(validation, sort_keys=True))
        return
    need(re.fullmatch(r"[0-9a-f]{64}", args.publication_sha256 or ""), "The real future publication SHA is required")
    code, _ = transform_launcher(read(ORIGINAL, 65536))
    session = TransportSession()
    sys.argv = [str(ORIGINAL), "--publication-sha256", args.publication_sha256]
    namespace = {"__name__": "__main__", "__file__": str(ORIGINAL), "_sentinel_transport": session.call}
    exec(code, namespace)


if __name__ == "__main__":
    main()
