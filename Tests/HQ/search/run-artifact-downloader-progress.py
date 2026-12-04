#!/usr/bin/env python3
"""Run the original Swift downloader against an owned loopback HTTP fixture."""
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
    "Tests/HQ/search/ArtifactDownloaderProgressTests.swift",
]
PAYLOADS = {"a.part": b"A" * 32768, "b.part": b"B" * 65536}


def execute(command, timeout):
    started = time.monotonic()
    process = subprocess.Popen(
        command, stdout=subprocess.PIPE, stderr=subprocess.PIPE,
        text=True, start_new_session=True,
    )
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
    return {
        "command": command, "pid": process.pid, "exit": process.returncode,
        "timed_out": expired, "seconds": round(time.monotonic() - started, 3),
        "stdout": stdout, "stderr": stderr,
    }


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--source-root", type=Path, required=True)
    parser.add_argument("--output", type=Path, required=True,
                        help="New owned directory; existing directories are rejected")
    parser.add_argument("--swiftc", type=Path)
    args = parser.parse_args()
    source_root = args.source_root.resolve()
    output = args.output.resolve()
    inputs = [source_root / name for name in SOURCE_FILES]
    fingerprints = [
        {"path": name, "sha256": hashlib.sha256(path.read_bytes()).hexdigest(),
         "bytes": path.stat().st_size}
        for name, path in zip(SOURCE_FILES, inputs)
    ]
    output.mkdir(parents=True, exist_ok=False)
    cache = output / "module-cache"
    cache.mkdir()
    binary = output / "downloader-progress-tests"
    compiler = [str(args.swiftc)] if args.swiftc else ["xcrun", "swiftc"]
    command = compiler + [
        "-swift-version", "6", "-strict-concurrency=complete",
        "-module-cache-path", str(cache),
    ] + [str(path) for path in inputs] + ["-o", str(binary)]
    receipt = {
        "utc": time.strftime("%Y-%m-%dT%H:%M:%SZ", time.gmtime()),
        "source_inputs": fingerprints,
        "scope": "Five whole original product sources; real loopback HTTP; no app/corpus/engine",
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
                if len(pieces) != 2 or pieces[1] not in PAYLOADS:
                    self.send_error(404)
                    return
                scenario, asset = pieces
                payload = PAYLOADS[asset]
                range_header = self.headers.get("Range")
                start = 0
                if range_header is not None:
                    match = re.fullmatch(r"bytes=(\d+)-", range_header)
                    if not match or not 0 <= int(match.group(1)) < len(payload):
                        self.send_error(416)
                        return
                    start = int(match.group(1))
                status = 206 if range_header is not None else 200
                body = payload[start:]
                self.send_response(status)
                self.send_header("Content-Type", "application/octet-stream")
                self.send_header("Content-Length", str(len(body)))
                if range_header is not None:
                    self.send_header("Content-Range",
                                     f"bytes {start}-{len(payload) - 1}/{len(payload)}")
                self.send_header("Connection", "close")
                self.end_headers()
                self.wfile.write(body)
                self.wfile.flush()
                requests.append({
                    "scenario": scenario, "asset": asset, "range": range_header,
                    "status": status, "sent_bytes": len(body),
                })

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
        expected = {
            "bad-full-cache": [("a.part", None, 200, 32768)],
            "mixed-caches": [("b.part", None, 200, 65536)],
            "partial-resume": [("a.part", "bytes=12345-", 206, 20423)],
            "fresh-download": [("a.part", None, 200, 32768), ("b.part", None, 200, 65536)],
            "all-cached": [],
            "oversized-cache": [("a.part", None, 200, 32768)],
        }
        receipt["http_requests"] = requests
        receipt["http_fixture_checks"] = {
            name: [
                (row["asset"], row["range"], row["status"], row["sent_bytes"])
                for row in requests if row["scenario"] == name
            ] == transfers
            for name, transfers in expected.items()
        }
        receipt["fixture_server_stopped"] = not thread.is_alive()
        receipt["fixture_files_removed"] = not (output / "fixture-files").exists()
    receipt_path = output / "RESULT.json"
    receipt_path.write_text(json.dumps(receipt, indent=2) + "\n")
    success = (
        receipt["compile"]["exit"] == 0
        and receipt.get("run", {}).get("exit") == 0
        and all(receipt.get("http_fixture_checks", {"missing": False}).values())
        and receipt.get("fixture_server_stopped", False)
        and receipt.get("fixture_files_removed", False)
    )
    print(json.dumps({
        "receipt": str(receipt_path), "success": success,
        "compile_exit": receipt["compile"]["exit"],
        "run_exit": receipt.get("run", {}).get("exit"),
        "http_fixture_checks": receipt.get("http_fixture_checks"),
        "test_output": receipt.get("run", {}).get("stdout"),
    }))
    return 0 if success else 1


if __name__ == "__main__":
    raise SystemExit(main())
