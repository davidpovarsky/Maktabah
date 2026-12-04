#!/usr/bin/env python3
"""Verify original downloader read-error retention using disposable POSIX files and HTTP."""
import argparse
import hashlib
import http.server
import json
import os
from pathlib import Path
import re
import signal
import subprocess
import threading
import time
from urllib.parse import urlsplit

SOURCE_FILES = [
    "Source/Otzaria/Search/Distribution/OtzariaSearchArtifactDownloader.swift",
    "Source/Otzaria/Search/Distribution/OtzariaSearchArtifactManifest.swift",
    "Source/Otzaria/Bootstrap/OtzariaDatabaseDownloadModels.swift",
    "Source/Otzaria/DataProfiles/OtzariaDataProfile.swift",
    "Source/Otzaria/DataProfiles/OtzariaDataProfileRegistry.swift",
    "Tests/HQ/search/ArtifactDownloaderReadFailureTests.swift",
]
SCENARIOS = {
    "unreadable-all": [], "unreadable-part": [], "readable-valid": [],
    "readable-corrupt": [(None, 200, 32768)],
    "partial-resume": [("bytes=12345-", 206, 20423)],
    "oversized": [(None, 200, 32768)], "cancelled": [],
}
PAYLOAD = b"A" * 32768


def execute(command, timeout):
    started = time.monotonic()
    process = subprocess.Popen(command, stdout=subprocess.PIPE, stderr=subprocess.PIPE,
                               text=True, start_new_session=True)
    expired = False
    try:
        stdout, stderr = process.communicate(timeout=timeout)
    except subprocess.TimeoutExpired:
        expired = True
        os.killpg(process.pid, signal.SIGTERM)
        try:
            stdout, stderr = process.communicate(timeout=3)
        except subprocess.TimeoutExpired:
            os.killpg(process.pid, signal.SIGKILL)
            stdout, stderr = process.communicate(timeout=3)
    return {"command": command, "pid": process.pid, "exit": process.returncode,
            "timed_out": expired, "seconds": round(time.monotonic() - started, 3),
            "stdout": stdout, "stderr": stderr}


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--source-root", type=Path, required=True)
    parser.add_argument("--output", type=Path, required=True,
                        help="New owned directory; existing directories are rejected")
    args = parser.parse_args()
    if os.geteuid() == 0:
        parser.error("Use a non-root macOS user so POSIX read denial is real")
    source_root, output = args.source_root.resolve(), args.output.resolve()
    inputs = [source_root / name for name in SOURCE_FILES]
    fingerprints = [
        {"path": name, "bytes": path.stat().st_size,
         "sha256": hashlib.sha256(path.read_bytes()).hexdigest()}
        for name, path in zip(SOURCE_FILES, inputs)
    ]
    output.mkdir(parents=True, exist_ok=False)
    binary = output / "ArtifactDownloaderReadFailureChecks"
    command = ["xcrun", "swiftc", "-swift-version", "6",
               "-strict-concurrency=complete", "-warnings-as-errors",
               "-module-cache-path", str(output / "module-cache")]
    command += [str(path) for path in inputs] + ["-o", str(binary)]
    receipt = {
        "utc": time.strftime("%Y-%m-%dT%H:%M:%SZ", time.gmtime()),
        "uid": os.geteuid(), "source_inputs": fingerprints,
        "scope": "Five complete original product files; real disposable POSIX/HTTP; no app/corpus",
        "compile": execute(command, 35),
    }
    requests = []
    if receipt["compile"]["exit"] == 0:
        receipt["binary_sha256"] = hashlib.sha256(binary.read_bytes()).hexdigest()

        class Handler(http.server.BaseHTTPRequestHandler):
            def log_message(self, *_args):
                pass

            def do_GET(self):
                pieces = urlsplit(self.path).path.strip("/").split("/")
                if len(pieces) != 2 or pieces[0] not in SCENARIOS or pieces[1] != "a.part":
                    requests.append({"invalid_path": self.path})
                    self.send_error(404)
                    return
                scenario = pieces[0]
                range_header = self.headers.get("Range")
                start = 0
                if range_header is not None:
                    match = re.fullmatch(r"bytes=(\d+)-", range_header)
                    if not match or not 0 <= int(match.group(1)) < len(PAYLOAD):
                        requests.append({"scenario": scenario, "invalid_range": range_header})
                        self.send_error(416)
                        return
                    start = int(match.group(1))
                status = 206 if range_header is not None else 200
                body = PAYLOAD[start:]
                self.send_response(status)
                self.send_header("Content-Type", "application/octet-stream")
                self.send_header("Content-Length", str(len(body)))
                if range_header is not None:
                    self.send_header("Content-Range", f"bytes {start}-{len(PAYLOAD)-1}/{len(PAYLOAD)}")
                self.send_header("Connection", "close")
                self.end_headers()
                self.wfile.write(body)
                self.wfile.flush()
                requests.append({"scenario": scenario, "range": range_header,
                                 "status": status, "sent_bytes": len(body)})

        server = http.server.HTTPServer(("127.0.0.1", 0), Handler)
        thread = threading.Thread(target=server.serve_forever, kwargs={"poll_interval": 0.01})
        thread.start()
        try:
            receipt["run"] = execute([
                str(binary), str(output / "fixture-files"),
                f"http://127.0.0.1:{server.server_port}",
            ], 15)
        finally:
            server.shutdown()
            thread.join(timeout=3)
            server.server_close()
        receipt["http_requests"] = requests
        receipt["http_fixture_checks"] = {
            name: [(row.get("range"), row.get("status"), row.get("sent_bytes"))
                   for row in requests if row.get("scenario") == name] == expected
            for name, expected in SCENARIOS.items()
        }
        receipt["no_unexpected_requests"] = all(
            set(row) == {"scenario", "range", "status", "sent_bytes"} for row in requests)
        receipt["fixture_server_stopped"] = not thread.is_alive()
        receipt["fixture_files_removed"] = not (output / "fixture-files").exists()
    receipt["input_hashes_unchanged"] = all(
        hashlib.sha256(path.read_bytes()).hexdigest() == witness["sha256"]
        for path, witness in zip(inputs, fingerprints))
    receipt_path = output / "RESULT.json"
    receipt_path.write_text(json.dumps(receipt, indent=2) + "\n")
    success = (
        receipt["compile"]["exit"] == 0 and receipt.get("run", {}).get("exit") == 0
        and all(receipt.get("http_fixture_checks", {"missing": False}).values())
        and receipt.get("no_unexpected_requests", False)
        and receipt.get("fixture_server_stopped", False)
        and receipt.get("fixture_files_removed", False) and receipt["input_hashes_unchanged"])
    print(json.dumps({"receipt": str(receipt_path), "success": success,
        "compile_exit": receipt["compile"]["exit"], "run_exit": receipt.get("run", {}).get("exit"),
        "http_fixture_checks": receipt.get("http_fixture_checks"),
        "test_output": receipt.get("run", {}).get("stdout")}))
    return 0 if success else 1


if __name__ == "__main__":
    raise SystemExit(main())
