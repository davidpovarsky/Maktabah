#!/usr/bin/env python3
"""Finite, owned loopback HTTP acceptance of an already assembled candidate.

Only home HTML, packaged static/public assets and the fixed PDF worker are fetched.
No browser, invitation, room, media, credential or broker request is involved.
"""
from __future__ import annotations

import argparse
from collections import deque
import datetime
import hashlib
from html.parser import HTMLParser
import json
import os
from pathlib import Path, PurePosixPath
import re
import signal
import socket
import subprocess
import sys
import time
import urllib.error
import urllib.parse
import urllib.request


class AcceptanceError(Exception):
    pass


def require(condition: bool, code: str) -> None:
    if not condition:
        raise AcceptanceError(code)


def sha(raw: bytes) -> str:
    return hashlib.sha256(raw).hexdigest()


def stamp() -> str:
    return datetime.datetime.now(datetime.timezone.utc).isoformat()


def port_free(port: int) -> bool:
    probe = socket.socket(socket.AF_INET, socket.SOCK_STREAM)
    try:
        probe.bind(("127.0.0.1", port))
        return True
    except OSError:
        return False
    finally:
        probe.close()


def process_ticks(pid: int) -> str | None:
    try:
        text = Path(f"/proc/{pid}/stat").read_text()
        return text.rsplit(")", 1)[1].split()[19]
    except (FileNotFoundError, ProcessLookupError, IndexError):
        return None


def owns_listener(pid: int, port: int) -> bool:
    expected = f"0100007F:{port:04X}"
    inodes = {fields[9] for line in Path("/proc/net/tcp").read_text().splitlines()[1:]
              if len(fields := line.split()) > 9 and fields[1] == expected and fields[3] == "0A"}
    if not inodes:
        return False
    try:
        for descriptor in Path(f"/proc/{pid}/fd").iterdir():
            try:
                link = os.readlink(descriptor)
            except FileNotFoundError:
                continue
            if any(link == f"socket:[{inode}]" for inode in inodes):
                return True
    except (FileNotFoundError, ProcessLookupError):
        return False
    return False


class NoRedirect(urllib.request.HTTPRedirectHandler):
    def redirect_request(self, request, response, code, message, headers, new_url):
        raise AcceptanceError("unexpected_http_redirect")


class AssetHTML(HTMLParser):
    def __init__(self) -> None:
        super().__init__()
        self.assets: list[tuple[str, str]] = []
        self.in_title = False
        self.title: list[str] = []

    def handle_starttag(self, tag, attributes):
        values = dict(attributes)
        if tag == "title":
            self.in_title = True
        if tag == "script" and values.get("src"):
            self.assets.append((values["src"], "html-script"))
        if tag == "link" and values.get("href") and set(values.get("rel", "").split()) & {
                "stylesheet", "preload", "modulepreload", "icon", "apple-touch-icon", "manifest"}:
            self.assets.append((values["href"], "html-link:" + values.get("rel", "")))
        if tag == "img" and values.get("src"):
            self.assets.append((values["src"], "html-image"))
        if tag == "img" and values.get("srcset") and not values["srcset"].lstrip().startswith("data:"):
            for option in values["srcset"].split(","):
                fields = option.strip().split()
                if fields:
                    self.assets.append((fields[0], "html-image-srcset"))

    def handle_endtag(self, tag):
        if tag == "title":
            self.in_title = False

    def handle_data(self, text):
        if self.in_title:
            self.title.append(text)


def accept(args: argparse.Namespace) -> int:
    project = Path(__file__).resolve().parents[1]
    candidate = Path(args.candidate)
    require(candidate.is_absolute() and candidate.resolve(strict=True) == candidate and
            candidate.is_dir() and not candidate.is_symlink(), "candidate_path_invalid")
    require(1024 <= args.port <= 65535 and args.port not in {4317, 4318, 18496, 18497, 18498, 18499},
            "port_outside_isolated_review_scope")
    manifest_raw = (candidate / "candidate-manifest.json").read_bytes()
    require(sha(manifest_raw) == args.manifest_sha256, "unexpected_candidate_manifest")
    manifest = json.loads(manifest_raw)
    ready = json.loads((candidate / "CANDIDATE_READY.json").read_text())
    require(ready["manifestSHA256"] == args.manifest_sha256 and
            ready["buildID"] == manifest["buildID"] and manifest["publicDeploymentApproved"] is False,
            "candidate_ready_binding_invalid")
    require(not (candidate / "CANDIDATE_FAILURE.json").exists(), "candidate_failure_marker_present")
    payload = {row["path"]: row for row in manifest["payload"] if row["type"] == "file"}
    out = Path(args.receipt_directory)
    require(out.is_absolute() and out.resolve() == out and not out.exists(), "receipt_directory_must_be_new")
    require(out.parent.is_dir(), "receipt_parent_missing")
    out.mkdir(mode=0o700)
    origin = f"http://127.0.0.1:{args.port}"
    opener = urllib.request.build_opener(urllib.request.ProxyHandler({}), NoRedirect())
    process = None
    start_ticks = None
    failure = None
    cleanup = {}
    seen: set[str] = set()
    queue: deque[tuple[str, str]] = deque()
    result = {"schemaVersion": 1, "startedAtUTC": stamp(), "buildID": manifest["buildID"],
              "candidatePath": str(candidate), "manifestSHA256": args.manifest_sha256,
              "payloadInventorySHA256": manifest["payloadInventorySHA256"],
              "driverSHA256": sha(Path(__file__).read_bytes()), "origin": origin,
              "scope": "Finite loopback HTTP home, linked assets, all packaged static files, CSS assets and PDF worker; no credentials, broker, room or media requests.",
              "requests": [], "embeddedDataReferencesSkipped": 0, "publicDeploymentApproved": False}
    overall_deadline = time.monotonic() + 75

    def fetch(url: str, limit: int) -> tuple[bytes, dict]:
        parsed = urllib.parse.urlsplit(url)
        require(parsed.scheme == "http" and parsed.netloc == f"127.0.0.1:{args.port}" and
                not parsed.username and not parsed.password, "non_loopback_fetch_refused")
        request = urllib.request.Request(url, headers={"Accept-Encoding": "identity", "User-Agent": "iTorah-candidate-asset-acceptance"})
        remaining = overall_deadline - time.monotonic()
        require(remaining > 0, "finite_acceptance_deadline_exceeded")
        with opener.open(request, timeout=min(8, remaining)) as response:
            require(response.status == 200, "http_status_not_200")
            require(response.headers.get("Content-Encoding", "identity") == "identity", "unexpected_response_content_encoding")
            raw = response.read(limit + 1)
            require(len(raw) <= limit, "response_exceeds_packaged_bound")
            return raw, {"path": parsed.path + ("?" + parsed.query if parsed.query else ""),
                         "status": response.status, "bytes": len(raw), "sha256": sha(raw),
                         "contentType": response.headers.get("Content-Type", ""),
                         "cacheControl": response.headers.get("Cache-Control", "")}

    def enqueue(reference: str, source: str, base_url: str = origin + "/") -> None:
        if reference.startswith("data:"):
            result["embeddedDataReferencesSkipped"] += 1
            return
        if reference.startswith("#"):
            return
        absolute = urllib.parse.urljoin(base_url, reference)
        parsed = urllib.parse.urlsplit(absolute)
        require(parsed.scheme == "http" and parsed.netloc == f"127.0.0.1:{args.port}" and
                not parsed.username and not parsed.password, "external_asset_reference_refused")
        normalized = urllib.parse.urlunsplit((parsed.scheme, parsed.netloc, parsed.path, parsed.query, ""))
        if normalized not in seen:
            seen.add(normalized)
            queue.append((normalized, source))

    def asset_file(url: str) -> tuple[Path, dict]:
        path = urllib.parse.unquote(urllib.parse.urlsplit(url).path)
        require("\\" not in path and "\x00" not in path and
                ".." not in PurePosixPath(path).parts, "unsafe_asset_path")
        if path.startswith("/_next/static/"):
            relative = "web/apps/meetings/.next/static/" + path[len("/_next/static/"):]
        else:
            require(not path.startswith(("/api/", "/meetings", "/rooms", "/pdf-worker")),
                    "non_asset_route_refused")
            relative = "web/apps/meetings/public/" + path.lstrip("/")
        require(relative in payload, "asset_missing_from_candidate_inventory")
        actual = candidate / relative
        require(actual.is_file() and actual.resolve(strict=True).is_relative_to(candidate), "asset_resolves_outside_candidate")
        return actual, payload[relative]

    server_log = (out / "standalone.log").open("xb")
    try:
        require(port_free(args.port), "review_port_not_free_before_launch")
        node = Path(args.node)
        require(node.is_absolute() and node.is_file() and os.access(node, os.X_OK), "approved_node_executable_unavailable")
        environment = {"PATH": "/usr/local/bin:/usr/bin:/bin", "LANG": "C.UTF-8", "NODE_ENV": "production",
                       "HOSTNAME": "127.0.0.1", "PORT": str(args.port), "MEETINGS_WEB_ORIGIN": origin,
                       "MEETINGS_BROKER_ORIGIN": "http://127.0.0.1:4318"}
        process = subprocess.Popen([str(node), "apps/meetings/server.js"], cwd=candidate / "web",
                                   env=environment, stdin=subprocess.DEVNULL, stdout=server_log,
                                   stderr=subprocess.STDOUT, start_new_session=True)
        start_ticks = process_ticks(process.pid)
        require(start_ticks is not None, "owned_process_identity_unavailable")
        result["ownedProcess"] = {"pid": process.pid, "startTicks": start_ticks,
                                  "nodeExecutable": str(node.resolve()), "candidateServer": "web/apps/meetings/server.js"}
        deadline = time.monotonic() + 25
        while time.monotonic() < deadline:
            require(process.poll() is None, "standalone_exited_before_readiness")
            if owns_listener(process.pid, args.port):
                break
            time.sleep(0.15)
        require(owns_listener(process.pid, args.port), "owned_loopback_listener_not_ready")
        home, home_record = fetch(origin + "/", 4 * 1024 * 1024)
        require(home_record["contentType"].startswith("text/html"), "home_not_html")
        parser = AssetHTML()
        parser.feed(home.decode("utf-8"))
        title = "".join(parser.title).strip()
        require("iTorah" in title and parser.assets, "home_identity_or_asset_links_missing")
        home_record.update({"source": "home", "title": title})
        result["requests"].append(home_record)
        (out / "home.html").write_bytes(home)
        for url, source in parser.assets:
            enqueue(url, source)
        # Cover emitted async chunks/manifests as well as HTML-linked assets.
        prefix = "web/apps/meetings/.next/static/"
        static_paths = sorted(path for path in payload if path.startswith(prefix))
        require(static_paths, "candidate_static_inventory_empty")
        for path in static_paths:
            enqueue("/_next/static/" + urllib.parse.quote(path[len(prefix):], safe="/"), "packaged-static-inventory")
        result["packagedStaticFilesExpected"] = len(static_paths)
        while queue:
            require(len(result["requests"]) < 512, "asset_request_bound_exceeded")
            url, source = queue.popleft()
            actual, expected = asset_file(url)
            raw, record = fetch(url, expected["bytes"])
            require(len(raw) == expected["bytes"] and record["sha256"] == expected["sha256"],
                    "served_asset_bytes_differ_from_candidate")
            suffix = actual.suffix.lower()
            if suffix in {".js", ".mjs"}:
                require("javascript" in record["contentType"], "javascript_mime_incorrect")
            if suffix == ".css":
                require(record["contentType"].startswith("text/css"), "stylesheet_mime_incorrect")
            if suffix in {".woff", ".woff2"}:
                require("font" in record["contentType"] or "woff" in record["contentType"], "font_mime_incorrect")
            record.update({"source": source, "candidatePath": actual.relative_to(candidate).as_posix(), "hashMatches": True})
            result["requests"].append(record)
            if suffix == ".css":
                css = raw.decode("utf-8")
                for match in re.finditer(r"url\(\s*(['\"]?)(.*?)\1\s*\)", css):
                    enqueue(match.group(2).strip(), "stylesheet-url", url)
                for match in re.finditer(r"@import\s+(['\"])(.*?)\1", css):
                    enqueue(match.group(2), "stylesheet-import", url)
        served_static = {record.get("candidatePath") for record in result["requests"]}
        require(all(path in served_static for path in static_paths), "not_all_packaged_static_assets_served")
        worker = manifest["pdfWorker"]
        worker_body, worker_record = fetch(origin + "/pdf-worker", worker["bytes"])
        require(worker_record["sha256"] == worker["sha256"] and len(worker_body) == worker["bytes"] and
                "javascript" in worker_record["contentType"], "served_pdf_worker_mismatch")
        worker_record.update({"source": "fixed-pdf-worker-route", "candidatePath": worker["path"], "hashMatches": True})
        result["requests"].append(worker_record)
        result["assetAcceptance"] = "PASS"
    except Exception as error:
        failure = str(error) if isinstance(error, AcceptanceError) else type(error).__name__
        result["assetAcceptance"] = "FAIL"
        result["safeFailure"] = failure
    finally:
        if process is not None:
            owned = process_ticks(process.pid) == start_ticks
            if process.poll() is None and owned:
                process.send_signal(signal.SIGTERM)
                try:
                    process.wait(timeout=8)
                except subprocess.TimeoutExpired:
                    if process_ticks(process.pid) == start_ticks:
                        process.kill()
                        process.wait(timeout=5)
            cleanup = {"pid": process.pid, "identityMatchedBeforeStop": owned,
                       "exitCode": process.poll(), "ownedProcessStopped": process.poll() is not None,
                       "portFreeAfterStop": port_free(args.port)}
        else:
            cleanup = {"processStarted": False, "portFreeAfterAttempt": port_free(args.port)}
        server_log.close()
        result["ownedCleanup"] = cleanup
        if process is not None and not (cleanup.get("ownedProcessStopped") and cleanup.get("portFreeAfterStop")):
            failure = failure or "owned_process_cleanup_not_confirmed"
        # Runtime checks do not rewrite the candidate. Preserve any mutation failure.
        try:
            verification = subprocess.run([sys.executable, str(project / "deploy/package-candidate.py"), "verify", "--candidate", str(candidate)],
                                          capture_output=True, text=True, timeout=40)
            integrity_exit = verification.returncode
            result["postRuntimeIntegrity"] = {"exitCode": integrity_exit, "stdout": verification.stdout, "stderr": verification.stderr}
        except subprocess.TimeoutExpired:
            integrity_exit = None
            result["postRuntimeIntegrity"] = {"exitCode": None, "safeFailure": "verification_timeout"}
        if integrity_exit != 0:
            failure = failure or "post_runtime_candidate_integrity_failed"
        result["finishedAtUTC"] = stamp()
        result["status"] = "PASS" if failure is None else "FAIL"
        result["summary"] = {"httpRequests": len(result["requests"]),
                             "assetsHashVerified": sum(record.get("hashMatches") is True for record in result["requests"]),
                             "fontResponses": sum("font" in record.get("contentType", "") or "woff" in record.get("contentType", "") for record in result["requests"]),
                             "brokerRequests": 0, "roomRequests": 0, "mediaRequests": 0,
                             "sourceNote": "HTTP download/hash acceptance; no browser rendering, physical-device or public-network claim."}
        receipt = out / "result.json"
        receipt.write_text(json.dumps(result, ensure_ascii=False, indent=2) + "\n")
        print(json.dumps({"status": result["status"], "receipt": str(receipt), "receiptSHA256": sha(receipt.read_bytes()),
                          "summary": result["summary"], "cleanup": cleanup, "postRuntimeIntegrityExit": integrity_exit}, ensure_ascii=False))
    return 0 if result["status"] == "PASS" else 1


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--candidate", required=True)
    parser.add_argument("--manifest-sha256", required=True)
    parser.add_argument("--port", required=True, type=int)
    parser.add_argument("--receipt-directory", required=True)
    parser.add_argument("--node", default="/usr/local/bin/node")
    return accept(parser.parse_args())


if __name__ == "__main__":
    raise SystemExit(main())
