"""Bounded native RTC/RPC acceptance using an explicitly supplied existing server.

This helper never downloads a server, builds Swift, enables hardware AV, or
changes canonical account policy. Its fixtures and WS transport are loopback only.
"""
import argparse
import base64
import datetime
import hashlib
import hmac
import json
import os
import pathlib
import re
import secrets
import shutil
import signal
import socket
import subprocess
import time
import uuid

TEST_FILTER = "StudySharingTransportTests/testOriginalNativeRoomV2PersistenceFollowAndCapabilityRPC"
TEST_METHOD = TEST_FILTER.split("/", 1)[1]
PORTS = ((18490, socket.SOCK_STREAM), (18491, socket.SOCK_STREAM), (18492, socket.SOCK_DGRAM))

parser = argparse.ArgumentParser(description=__doc__)
parser.add_argument("--package-root", required=True)
parser.add_argument("--scratch", required=True)
parser.add_argument("--cache", required=True)
parser.add_argument("--server-binary", required=True, help="Absolute path to the existing authorized LiveKit binary")
parser.add_argument("--expected-server-version", required=True, help="Exact semantic version, for example 1.13.11")
args = parser.parse_args()

os.umask(0o077)
root = pathlib.Path(args.package_root).resolve(strict=True)
state = root / ".native-rtc-acceptance"
state.mkdir(exist_ok=True, mode=0o700)
state.chmod(0o700)
attempt = state / ("attempt-" + datetime.datetime.now(datetime.timezone.utc).strftime("%Y%m%dT%H%M%SZ") + "-" + uuid.uuid4().hex[:8])
attempt.mkdir(mode=0o700)
report = {
    "startedAt": datetime.datetime.now(datetime.timezone.utc).isoformat(),
    "scope": "two real Swift LiveKit clients with controlled canonical service and reader adapters",
    "physicalDevice": False,
    "publicNetwork": False,
    "cameraMicrophoneCapture": False,
    "testFilter": TEST_FILTER,
    "skipBuild": True,
    "testDeadlineSeconds": 150,
    "serverDownloadPerformed": False,
    "attemptDirectory": str(attempt),
}
server = None
test = None
secret = None
key = None
tokens = []
test_output = ""
cfg = attempt / "livekit.yaml"
source_receipt = None

def sanitized(text):
    for value in [secret, key, *tokens]:
        if value:
            text = text.replace(value, "[redacted]")
    return re.sub(r"\beyJ[A-Za-z0-9_-]+\.[A-Za-z0-9_-]+\.[A-Za-z0-9_-]+\b", "[redacted-jwt]", text)

def sha(data):
    return hashlib.sha256(data).hexdigest()

def verify_source_receipt():
    receipt_path = root / "source-receipt.json"
    raw = receipt_path.read_bytes()
    entries = json.loads(raw)
    for entry in entries:
        relative = pathlib.Path(entry["name"])
        if relative.is_absolute() or ".." in relative.parts:
            raise RuntimeError("Source receipt has an invalid relative path")
        data = (root / relative).read_bytes()
        if len(data) != entry["bytes"] or sha(data) != entry["sha256"]:
            raise RuntimeError("Source differs from compiled receipt: " + entry["name"])
    return sha(raw)

def ports_free(*, allow_tcp_time_wait=False):
    for port, kind in PORTS:
        with socket.socket(socket.AF_INET, kind) as probe:
            # A closed TCP connection may remain in TIME_WAIT after the owned
            # process exits. SO_REUSEADDR permits that state, but does not permit
            # binding over an active listener at this exact loopback address.
            # UDP remains exclusive, and admission before start remains strict.
            if allow_tcp_time_wait and kind == socket.SOCK_STREAM:
                probe.setsockopt(socket.SOL_SOCKET, socket.SO_REUSEADDR, 1)
            probe.bind(("127.0.0.1", port))

def stop_owned(process, label):
    if process is None:
        return
    if process.poll() is None:
        try:
            os.killpg(process.pid, signal.SIGTERM)
        except ProcessLookupError:
            pass
        try:
            process.wait(timeout=10)
        except subprocess.TimeoutExpired:
            report[label + "ForcedTermination"] = True
            try:
                os.killpg(process.pid, signal.SIGKILL)
            except ProcessLookupError:
                pass
            try:
                process.wait(timeout=5)
            except subprocess.TimeoutExpired:
                report[label + "Stopped"] = False
                return
    report[label + "Stopped"] = process.poll() is not None

def interrupted(signum, frame):
    raise RuntimeError("Bounded test runner interrupted by signal " + str(signum))

signal.signal(signal.SIGTERM, interrupted)
signal.signal(signal.SIGINT, interrupted)

try:
    previous = root / "native-rtc-result.json"
    if previous.exists():
        raw = previous.read_bytes()
        preserved = state / ("previous-" + sha(raw)[:16])
        preserved.mkdir(exist_ok=True, mode=0o700)
        for name in ("native-rtc-result.json", "native-rtc-test.log"):
            p = root / name
            if p.exists():
                dest = preserved / name
                if not dest.exists():
                    dest.write_bytes(p.read_bytes())
                if dest.read_bytes() != p.read_bytes():
                    raise RuntimeError("Preserved receipt differs from previous evidence")
        report["preservedPreviousResult"] = {"path": str(preserved / previous.name), "sha256": sha(raw)}
    free = shutil.disk_usage("/System/Volumes/Data").free
    report["freeBeforeBytes"] = free
    if free < 512 * 1024**2:
        raise RuntimeError("Insufficient measured capacity for this bounded no-build RTC phase")
    source_receipt = verify_source_receipt()
    prior_build = json.loads((root / "resource-test-result.json").read_text())
    if prior_build.get("exitCode") != 0 or prior_build.get("sourceReceiptSHA256") != source_receipt:
        raise RuntimeError("Current source lacks a matching successful prebuilt test receipt")
    report["sourceReceiptSHA256"] = source_receipt
    binary_arg = pathlib.Path(args.server_binary)
    if not binary_arg.is_absolute():
        raise RuntimeError("Server binary path must be absolute")
    binary = binary_arg.resolve(strict=True)
    if not binary.is_file() or not os.access(binary, os.X_OK):
        raise RuntimeError("Existing server binary is not executable")
    if re.fullmatch(r"\d+\.\d+\.\d+", args.expected_server_version) is None:
        raise RuntimeError("Expected server version must be an exact stable semantic version")
    binary_data = binary.read_bytes()
    version = subprocess.run([str(binary), "--version"], capture_output=True, text=True, timeout=20)
    actual_version = re.search(r"(?m)^livekit-server version (\d+\.\d+\.\d+)\s*$", version.stdout)
    if version.returncode != 0 or actual_version is None or actual_version.group(1) != args.expected_server_version:
        raise RuntimeError("Existing server binary does not match the explicitly expected version")
    report["server"] = {
        "version": actual_version.group(1),
        "versionOutput": version.stdout.strip(),
        "binaryPath": str(binary),
        "binarySHA256": sha(binary_data),
        "binaryBytes": len(binary_data),
        "mode": "normal",
    }
    ports_free()
    report["loopbackPortsFreeBeforeStart"] = [port for port, _ in PORTS]
    key = "test_" + secrets.token_hex(10)
    secret = secrets.token_urlsafe(36)
    config = ("port: 18490\nbind_addresses:\n  - 127.0.0.1\nrtc:\n"
              "  tcp_port: 18491\n  udp_port: 18492\n  use_external_ip: false\n"
              "  node_ip: 127.0.0.1\n  enable_loopback_candidate: true\nkeys:\n  "
              + key + ": " + secret + "\nlogging:\n  level: error\n")
    cfg.write_text(config)
    cfg.chmod(0o600)
    with (attempt / "server.private.log").open("w") as log:
        server = subprocess.Popen([str(binary), "--config", str(cfg)], stdout=log,
                                  stderr=subprocess.STDOUT, start_new_session=True)
    report["ownedServerPID"] = server.pid
    deadline = time.monotonic() + 20
    while True:
        if server.poll() is not None:
            raise RuntimeError("Owned loopback LiveKit server exited before readiness")
        try:
            with socket.create_connection(("127.0.0.1", 18490), timeout=.3):
                break
        except OSError:
            if time.monotonic() > deadline:
                raise RuntimeError("Owned loopback LiveKit readiness deadline")
            time.sleep(.1)
    room = "itc-acceptance-" + uuid.uuid4().hex

    def b64(raw):
        return base64.urlsafe_b64encode(raw).rstrip(b"=").decode()

    def token():
        now = int(time.time())
        header = b64(json.dumps({"alg": "HS256", "typ": "JWT"}, separators=(",", ":")).encode())
        body = b64(json.dumps({
            "iss": key, "sub": uuid.uuid4().hex, "nbf": now - 2, "iat": now, "exp": now + 600,
            "video": {"room": room, "roomJoin": True, "canPublish": False,
                      "canPublishData": True, "canSubscribe": True, "canUpdateOwnMetadata": False},
        }, separators=(",", ":")).encode())
        value = header + "." + body
        return value + "." + b64(hmac.new(secret.encode(), value.encode(), hashlib.sha256).digest())

    tokens = [token(), token()]
    report["clientGrants"] = {
        "clients": 2, "roomJoin": True, "canPublish": False, "canPublishData": True,
        "canSubscribe": True, "canUpdateOwnMetadata": False, "tokenLifetimeSeconds": 600,
    }
    env = os.environ.copy()
    env.update({"ITC_TEST_URL": "ws://127.0.0.1:18490",
                "ITC_TEST_TOKEN_A": tokens[0], "ITC_TEST_TOKEN_B": tokens[1]})
    cmd = ["/usr/bin/swift", "test", "--package-path", str(root),
           "--scratch-path", args.scratch, "--cache-path", args.cache,
           "--skip-build", "--filter", TEST_FILTER]
    report["command"] = cmd
    started = time.monotonic()
    test = subprocess.Popen(cmd, cwd=root, env=env, stdout=subprocess.PIPE,
                            stderr=subprocess.STDOUT, text=True, start_new_session=True)
    try:
        test_output, _ = test.communicate(timeout=150)
        code = test.returncode
    except subprocess.TimeoutExpired:
        report["testTimedOut"] = True
        stop_owned(test, "ownedTest")
        test_output, _ = test.communicate(timeout=5)
        code = 124
    clean = sanitized(test_output)
    lines = clean.splitlines()
    passed = [line for line in lines if line.startswith("Test Case ") and TEST_METHOD in line and "' passed (" in line]
    executed = [line for line in lines if line.startswith("Test Case ") and "' started." in line]
    skipped = [line for line in lines if line.startswith("Test Case ") and "' skipped (" in line]
    actual_single_test_pass = len(passed) == 1 and len(executed) == 1 and not skipped
    report.update({
        "testExitCode": code, "testDurationSeconds": round(time.monotonic() - started, 3),
        "testCasesStarted": len(executed), "targetTestCasesPassed": len(passed),
        "testCasesSkipped": len(skipped),
        "status": "PASS" if code == 0 and actual_single_test_pass else "FAIL",
    })
    if code == 0 and not actual_single_test_pass:
        report["error"] = "The exact target must execute once and pass without a skip"
except Exception as error:
    report.update({"status": "FAIL", "errorType": type(error).__name__,
                   "error": sanitized(str(error))[:800]})
finally:
    # Only process groups created above belong to this helper.
    signal.signal(signal.SIGTERM, signal.SIG_IGN)
    signal.signal(signal.SIGINT, signal.SIG_IGN)
    stop_owned(test, "ownedTest")
    stop_owned(server, "ownedServer")
    if test is not None and test.stdout is not None and not test_output:
        try:
            test_output, _ = test.communicate(timeout=5)
        except subprocess.TimeoutExpired:
            report["testLogDrainFailed"] = True
    if test_output:
        clean = sanitized(test_output)
        (attempt / "native-rtc-test.log").write_text(clean)
        (root / "native-rtc-test.log").write_text(clean)
        report["testLogSHA256"] = sha(clean.encode())
    private_server_log = attempt / "server.private.log"
    if private_server_log.exists():
        clean_server = sanitized(private_server_log.read_text())
        (attempt / "server.log").write_text(clean_server)
        report["serverLogSHA256"] = sha(clean_server.encode())
        private_server_log.unlink()
    cfg.unlink(missing_ok=True)
    try:
        after = verify_source_receipt()
        report["sourceUnchanged"] = source_receipt is not None and after == source_receipt
    except Exception as error:
        report["sourceUnchanged"] = False
        report["sourceAfterError"] = sanitized(str(error))[:500]
    try:
        ports_free(allow_tcp_time_wait=True)
        report["loopbackPortsReleased"] = True
    except OSError:
        report["loopbackPortsReleased"] = False
    if not (report.get("ownedServerStopped") and report.get("ownedTestStopped")
            and report.get("sourceUnchanged") and report.get("loopbackPortsReleased")):
        report["status"] = "FAIL"
    report["finishedAt"] = datetime.datetime.now(datetime.timezone.utc).isoformat()
    report["freeAfterBytes"] = shutil.disk_usage("/System/Volumes/Data").free
    raw = json.dumps(report, indent=2) + "\n"
    (attempt / "native-rtc-result.json").write_text(raw)
    (root / "native-rtc-result.json").write_text(raw)
    print(json.dumps(report))
    if test_output:
        print(sanitized(test_output)[-6000:])
raise SystemExit(0 if report.get("status") == "PASS" else 1)
