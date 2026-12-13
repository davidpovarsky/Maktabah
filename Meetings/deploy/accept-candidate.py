#!/usr/bin/env python3
"""Finite loopback asset acceptance in a separate private execution copy.

The sealed candidate is verified before copying and after every run, including
failure. --asset-mode fresh verifies the new build's complete static inventory,
HTML/CSS-linked assets and PDF worker. The default reuse mode requires exact
equality of the complete web payload with the retained prior scoped acceptance.
The previous overall failure is never rewritten. Each mode permits only seven
exact, precomputed home-cache additions in the separate execution copy.
No browser, invitation, room, media, credential or broker request is involved.
"""
from __future__ import annotations

import argparse
from collections import deque
import datetime
import errno
import hashlib
from html.parser import HTMLParser
import json
import os
from pathlib import Path, PurePosixPath
import re
import shutil
import signal
import socket
import stat
import struct
import subprocess
import sys
import time
import types
import urllib.parse
import urllib.request


class AcceptanceError(Exception):
    pass


def require(condition: bool, code: str) -> None:
    if not condition:
        raise AcceptanceError(code)


def sha(raw: bytes) -> str:
    return hashlib.sha256(raw).hexdigest()


def canonical(value: object) -> bytes:
    return (json.dumps(value, ensure_ascii=False, sort_keys=True,
                       separators=(",", ":")) + "\n").encode("utf-8")


def stamp() -> str:
    return datetime.datetime.now(datetime.timezone.utc).isoformat()


def write_json(path: Path, data: object) -> None:
    with path.open("x", encoding="utf-8") as handle:
        handle.write(json.dumps(data, ensure_ascii=False, indent=2) + "\n")


def json_file(path: Path, expected: str | None = None) -> tuple[dict, bytes]:
    require(path.is_file() and not path.is_symlink(), "evidence_file_invalid")
    raw = path.read_bytes()
    require(len(raw) <= 16 * 1024 * 1024, "evidence_file_too_large")
    if expected is not None:
        require(sha(raw) == expected, "evidence_hash_mismatch")
    data = json.loads(raw)
    require(isinstance(data, dict), "evidence_object_required")
    return data, raw


def process_ticks(pid: int) -> str | None:
    try:
        text = Path(f"/proc/{pid}/stat").read_text()
        return text.rsplit(")", 1)[1].split()[19]
    except (FileNotFoundError, ProcessLookupError, IndexError):
        return None


def tcp_rows(port: int) -> list[dict]:
    rows = []
    names = {"01": "ESTABLISHED", "04": "FIN_WAIT1", "05": "FIN_WAIT2",
             "06": "TIME_WAIT", "08": "CLOSE_WAIT", "09": "LAST_ACK", "0A": "LISTEN"}
    for table in ("tcp", "tcp6"):
        path = Path("/proc/net") / table
        if not path.exists():
            continue
        for line in path.read_text().splitlines()[1:]:
            fields = line.split()
            if len(fields) > 9 and int(fields[1].rsplit(":", 1)[1], 16) == port:
                rows.append({"table": table, "localAddress": fields[1], "stateCode": fields[3],
                             "state": names.get(fields[3], fields[3]), "inode": fields[9]})
    return rows


def bind_probe(port: int, *, reuse: bool) -> dict:
    probe = socket.socket(socket.AF_INET, socket.SOCK_STREAM)
    try:
        if reuse:
            probe.setsockopt(socket.SOL_SOCKET, socket.SO_REUSEADDR, 1)
        probe.bind(("127.0.0.1", port))
        return {"succeeded": True, "reuseAddress": reuse}
    except OSError as error:
        return {"succeeded": False, "reuseAddress": reuse, "errno": error.errno}
    finally:
        probe.close()


def port_observation(port: int) -> dict:
    # Capture real TCP states before diagnostic binds. A bind failure alone is
    # never labeled TIME_WAIT. The probes do not listen or keep a socket open.
    rows = tcp_rows(port)
    return {"observedAtUTC": stamp(), "tcpEntries": rows,
            "listenerPresent": any(row["stateCode"] == "0A" for row in rows),
            "normalBind": bind_probe(port, reuse=False),
            "reuseAddressBind": bind_probe(port, reuse=True)}


def owns_listener(pid: int, port: int) -> bool:
    expected = f"0100007F:{port:04X}"
    inodes = {row["inode"] for row in tcp_rows(port)
              if row["table"] == "tcp" and row["localAddress"] == expected and row["stateCode"] == "0A"}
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


def web_entries(manifest: dict) -> list[dict]:
    return [row for row in manifest["payload"] if row["path"] == "web" or row["path"].startswith("web/")]


def parse_default_acl_bytes(raw: bytes) -> dict:
    """Read Linux POSIX ACL xattr v2; unsupported or malformed ACLs fail closed.

    acl(5): group permission bits are MASK, or GROUP_OBJ when no mask exists.
    Named entries require a mask. Qualifiers are defined only for named entries.
    The Linux xattr representation is a little-endian version then 8-byte rows.
    """
    require(isinstance(raw, bytes) and 28 <= len(raw) <= 65536 and (len(raw) - 4) % 8 == 0,
            "default_acl_length_invalid")
    require(struct.unpack_from("<I", raw)[0] == 2, "default_acl_version_unsupported")
    entries = [struct.unpack_from("<HHI", raw, offset) for offset in range(4, len(raw), 8)]
    order = {1: 0, 2: 1, 4: 2, 8: 3, 16: 4, 32: 5}
    counts = {tag: sum(entry[0] == tag for entry in entries) for tag in order}
    require(all(tag in order and 0 <= permissions <= 7 for tag, permissions, _ in entries),
            "default_acl_tag_or_permission_invalid")
    require(all(counts[tag] == 1 for tag in (1, 4, 32)) and counts[16] <= 1,
            "default_acl_singleton_invalid")
    require(not (counts[2] or counts[8]) or counts[16] == 1, "default_acl_named_entries_require_mask")
    require(all((qualifier != 0xFFFFFFFF) if tag in (2, 8) else (qualifier == 0xFFFFFFFF)
                for tag, _, qualifier in entries), "default_acl_qualifier_invalid")
    named = [(tag, qualifier) for tag, _, qualifier in entries if tag in (2, 8)]
    require(len(named) == len(set(named)), "default_acl_named_qualifier_duplicate")
    require(entries == sorted(entries, key=lambda row: (order[row[0]], row[2])),
            "default_acl_entry_order_invalid")
    permissions = {tag: value for tag, value, _ in entries if tag in (1, 4, 16, 32)}
    return {"format": "linux-posix-acl-xattr-v2", "bytes": len(raw), "sha256": sha(raw),
            "owner": permissions[1], "groupClass": permissions.get(16, permissions[4]),
            "groupClassSource": "MASK" if 16 in permissions else "GROUP_OBJ", "other": permissions[32],
            "entries": [{"tag": tag, "permissions": value,
                         "qualifier": qualifier if tag in (2, 8) else None}
                        for tag, value, qualifier in entries]}


def read_default_acl(path: Path) -> tuple[bytes | None, dict | None]:
    require(stat.S_ISDIR(path.lstat().st_mode), "default_acl_parent_must_be_real_directory")
    try:
        raw = os.getxattr(path, "system.posix_acl_default", follow_symlinks=False)
    except OSError as error:
        if error.errno == errno.ENODATA:
            return None, None
        raise AcceptanceError("default_acl_read_failed_or_unsupported") from None
    return raw, parse_default_acl_bytes(raw)


def projected_creation_mode(requested: int, umask: int, acl: dict | None,
                            parent_mode: int, *, directory: bool) -> int:
    require(requested == (0o777 if directory else 0o666) and 0 <= umask <= 0o777,
            "creation_mode_outside_reviewed_scope")
    if acl is None:
        permissions = requested & ~umask
    else:
        # With a default ACL, requested mode restricts the inherited entries;
        # umask does not replace the ACL. Named entries remain bounded by MASK.
        permissions = requested & ((acl["owner"] << 6) | (acl["groupClass"] << 3) | acl["other"])
    # Parent setgid is inherited only by the newly created directories here.
    return permissions | ((parent_mode & stat.S_ISGID) if directory else 0)


def fresh_home_cache_plan(candidate: Path, execution: Path, manifest: dict,
                          node: Path, environment: dict) -> tuple[list[dict], bytes, dict]:
    """Derive exactly the pinned Next home-seed promotion, before server launch.

    Next 15.5.29 route-cache-key.js derives the namespace from sourceRoute.
    file-system-cache.js copies HTML/RSC and serializes the seed metadata after
    adding stat(seedHtml).mtime.getTime(). Use the approved Node's actual Date
    conversion and JSON.stringify rather than guessing rounding in Python.
    Changed Next implementation, fallback/PPR/segment seeds or extra paths fail.
    """
    files = {row["path"]: row for row in web_entries(manifest) if row["type"] == "file"}
    implementation = {
        "dist/server/lib/route-cache-key.js": "9887ca766b6bf1a85567c963a76e8cc7f682f66347079f1c00893d9c623d9dc8",
        "dist/server/lib/incremental-cache/file-system-cache.js": "f7be72e07d20ba3e347196e4fed7d4c7de5a0d338dfee598112241186092eac1",
    }
    source_proof = []
    for relative, expected_sha in implementation.items():
        path = (candidate / "web/node_modules/next" / relative).resolve(strict=True)
        require(path.is_relative_to(candidate / "web"), "next_cache_source_outside_sealed_web")
        row = files.get(path.relative_to(candidate).as_posix())
        require(row is not None and row["sha256"] == expected_sha and
                sha(path.read_bytes()) == expected_sha, "next_cache_implementation_requires_new_review")
        source_proof.append({"path": row["path"], "sha256": expected_sha})

    prefix = "web/apps/meetings/.next/server"
    seed = {}
    for suffix, bound in (("html", 4 * 1024 * 1024), ("meta", 64 * 1024), ("rsc", 4 * 1024 * 1024)):
        path = prefix + "/app/index." + suffix
        row = files.get(path)
        require(row is not None and 0 <= row["bytes"] <= bound, "home_seed_missing_or_out_of_bound")
        raw = (candidate / path).read_bytes()
        require(len(raw) == row["bytes"] and sha(raw) == row["sha256"] and
                (execution / path).read_bytes() == raw, "home_seed_copy_or_inventory_mismatch")
        seed[suffix] = (row, raw)
    metadata = json.loads(seed["meta"][1])
    require(isinstance(metadata, dict) and set(metadata) == {"headers", "routeCache"} and
            isinstance(metadata["headers"], dict) and
            all(isinstance(k, str) and isinstance(v, str) for k, v in metadata["headers"].items()),
            "home_seed_metadata_outside_reviewed_shape")
    route = metadata["routeCache"]
    source_route = "/page"
    key = "/route-cache/APP_PAGE/" + sha(source_route.encode("utf-8")) + "/$/index"
    require(isinstance(route, dict) and set(route) == {"key", "owner", "isFallback"} and
            route["key"] == key and route["owner"] == {"kind": "APP_PAGE", "sourceRoute": source_route} and
            route["isFallback"] is False, "home_seed_route_identity_outside_reviewed_scope")
    html_path = seed["html"][0]["path"]
    seed_mtime_ns = (candidate / html_path).stat().st_mtime_ns
    require((execution / html_path).stat().st_mtime_ns == seed_mtime_ns,
            "copied_home_seed_timestamp_changed")
    # Fixed read-only program: no application import, network, server or writes.
    node_program = """const fs = require('node:fs');
const meta = JSON.parse(fs.readFileSync(0, 'utf8'));
const filename = process.argv[1];
const lastModified = fs.statSync(filename).mtime.getTime();
if (!Number.isSafeInteger(lastModified)) throw new Error('invalid_seed_mtime');
meta.routeCacheLastModified = lastModified;
process.stdout.write(JSON.stringify({nodeVersion:process.version,
  seedMtimeNs:fs.statSync(filename,{bigint:true}).mtimeNs.toString(),
  lastModified, metadata:JSON.stringify(meta)}));"""
    derived = subprocess.run([str(node), "-e", node_program, str(execution / html_path)],
        input=seed["meta"][1], stdout=subprocess.PIPE, stderr=subprocess.PIPE,
        env=environment, timeout=5, check=False)
    require(derived.returncode == 0 and not derived.stderr and len(derived.stdout) <= 256 * 1024,
            "bounded_node_seed_derivation_failed")
    evidence = json.loads(derived.stdout)
    require(isinstance(evidence, dict) and evidence.get("seedMtimeNs") == str(seed_mtime_ns) and
            isinstance(evidence.get("lastModified"), int) and not isinstance(evidence["lastModified"], bool) and
            isinstance(evidence.get("metadata"), str), "node_seed_derivation_receipt_invalid")
    promoted_meta = evidence["metadata"].encode("utf-8")
    require(len(promoted_meta) <= 128 * 1024 and
            json.loads(promoted_meta) == {**metadata, "routeCacheLastModified": evidence["lastModified"]},
            "promoted_metadata_changes_more_than_seed_timestamp")
    umask_match = re.search(r"^Umask:\s*([0-7]{4})$", Path("/proc/self/status").read_text(), re.MULTILINE)
    require(umask_match is not None, "execution_umask_unavailable")
    umask = int(umask_match.group(1), 8)
    parent_mode = stat.S_IMODE((execution / prefix).stat().st_mode)
    candidate_acl_raw, candidate_acl = read_default_acl(candidate / prefix)
    execution_acl_raw, execution_acl = read_default_acl(execution / prefix)
    require(candidate_acl_raw == execution_acl_raw and candidate_acl == execution_acl,
            "candidate_and_execution_default_acl_differ")
    require(parent_mode == stat.S_IMODE((candidate / prefix).stat().st_mode),
            "candidate_and_execution_server_mode_differ")
    directory_mode = projected_creation_mode(0o777, umask, candidate_acl, parent_mode, directory=True)
    file_mode = projected_creation_mode(0o666, umask, candidate_acl, parent_mode, directory=False)
    root = prefix + "/route-cache"
    namespace = root + "/APP_PAGE/" + sha(source_route.encode("utf-8"))
    leaf = namespace + "/$"
    expected = [{"path": p, "type": "directory", "mode": directory_mode}
                for p in (root, root + "/APP_PAGE", namespace, leaf)]
    for suffix, raw in (("html", seed["html"][1]), ("meta", promoted_meta), ("rsc", seed["rsc"][1])):
        expected.append({"path": leaf + "/index." + suffix, "type": "file", "mode": file_mode,
                         "bytes": len(raw), "sha256": sha(raw)})
    expected.sort(key=lambda row: row["path"])
    require(not any(row["path"] in {entry["path"] for entry in web_entries(manifest)} for row in expected),
            "home_cache_already_in_sealed_payload")
    proof = {"status": "DERIVED_BEFORE_LAUNCH", "implementation": source_proof,
             "seedFiles": [seed[suffix][0] for suffix in ("html", "meta", "rsc")],
             "seedHTMLMtimeNs": str(seed_mtime_ns), "approvedNodeVersion": evidence["nodeVersion"],
             "routeCacheLastModified": evidence["lastModified"], "sourceRoute": source_route,
             "routeCacheKey": key, "inheritedUmask": oct(umask), "serverDirectoryMode": parent_mode,
             "candidateAndCopyDefaultACLBytesEqual": True, "inheritedDefaultACL": candidate_acl,
             "modeDerivation": "Default ACL owner/MASK-or-GROUP_OBJ/other intersect requested mode; umask only if ACL absent; parent setgid only on directories.",
             "timestampAndSerialization": "Approved Node fs.stat(seed).mtime.getTime() and JSON.stringify; no Python rounding assumption.",
             "expectedAdded": expected}
    return expected, seed["html"][1], proof


def verify_fresh_assets(origin: str, candidate: Path, manifest: dict, parser: AssetHTML,
                        fetch, allowed_routes: set[str], result: dict) -> None:
    """Bounded original asset walk, against the new sealed inventory only."""
    payload = {row["path"]: row for row in web_entries(manifest) if row["type"] == "file"}
    queue: deque[tuple[str, str, dict]] = deque()
    seen: set[str] = set()

    def enqueue(reference: str, source: str, base_url: str = origin + "/") -> None:
        if reference.startswith("data:"):
            result["embeddedDataReferencesSkipped"] += 1
            return
        if reference.startswith("#"):
            return
        absolute = urllib.parse.urljoin(base_url, reference)
        parsed = urllib.parse.urlsplit(absolute)
        require(parsed.scheme == "http" and parsed.netloc == urllib.parse.urlsplit(origin).netloc and
                not parsed.username and not parsed.password, "external_asset_reference_refused")
        path = urllib.parse.unquote(parsed.path)
        require("\\" not in path and "\x00" not in path and
                ".." not in PurePosixPath(path).parts, "unsafe_asset_path")
        if path.startswith("/_next/static/"):
            relative = "web/apps/meetings/.next/static/" + path[len("/_next/static/"):]
        else:
            require(not path.startswith(("/api/", "/meetings", "/rooms", "/pdf-worker")),
                    "non_asset_route_refused")
            relative = "web/apps/meetings/public/" + path.lstrip("/")
        expected = payload.get(relative)
        require(expected is not None, "asset_missing_from_candidate_inventory")
        actual = candidate / relative
        require(actual.is_file() and actual.resolve(strict=True).is_relative_to(candidate / "web"),
                "asset_resolves_outside_sealed_web")
        route = urllib.parse.urlunsplit(("", "", parsed.path, parsed.query, ""))
        if route not in seen:
            seen.add(route)
            # A request is authorized only after its exact inventory mapping.
            allowed_routes.add(route)
            queue.append((route, source, expected))

    for url, source in parser.assets:
        enqueue(url, source)
    prefix = "web/apps/meetings/.next/static/"
    static_paths = sorted(path for path in payload if path.startswith(prefix))
    require(static_paths, "candidate_static_inventory_empty")
    for path in static_paths:
        enqueue("/_next/static/" + urllib.parse.quote(path[len(prefix):], safe="/"), "packaged-static-inventory")
    result["packagedStaticFilesExpected"] = len(static_paths)
    while queue:
        require(len(result["requests"]) < 512, "asset_request_bound_exceeded")
        route, source, expected = queue.popleft()
        raw, record = fetch(route, expected["bytes"])
        require(len(raw) == expected["bytes"] and record["sha256"] == expected["sha256"],
                "served_asset_bytes_differ_from_candidate")
        suffix = PurePosixPath(expected["path"]).suffix.lower()
        if suffix in {".js", ".mjs"}:
            require("javascript" in record["contentType"], "javascript_mime_incorrect")
        if suffix == ".css":
            require(record["contentType"].startswith("text/css"), "stylesheet_mime_incorrect")
        if suffix in {".woff", ".woff2"}:
            require("font" in record["contentType"] or "woff" in record["contentType"], "font_mime_incorrect")
        record.update({"source": source, "candidatePath": expected["path"], "hashMatches": True})
        result["requests"].append(record)
        if suffix == ".css":
            css = raw.decode("utf-8")
            for match in re.finditer(r"url\(\s*(['\"]?)(.*?)\1\s*\)", css):
                enqueue(match.group(2).strip(), "stylesheet-url", origin + route)
            for match in re.finditer(r"@import\s+(['\"])(.*?)\1", css):
                enqueue(match.group(2), "stylesheet-import", origin + route)
    served = {row.get("candidatePath") for row in result["requests"] if row.get("hashMatches") is True}
    require(set(static_paths) <= served, "not_all_packaged_static_assets_served")
    result["freshStaticInventoryCoverage"] = {"expected": len(static_paths),
        "verified": len(set(static_paths) & served), "status": "PASS"}


def baseline_assets(args: argparse.Namespace, project: Path, manifest: dict) -> tuple[dict, list[dict], bytes]:
    receipt_path, diff_path = Path(args.reuse_assets_receipt), Path(args.cache_diff_receipt)
    allowed = (project / "docs/evidence/packaging").resolve(strict=True)
    for path in (receipt_path, diff_path):
        require(path.is_absolute() and path.resolve(strict=True).is_relative_to(allowed), "reuse_evidence_outside_packaging_scope")
    receipt, _ = json_file(receipt_path, args.reuse_assets_sha256)
    diff, _ = json_file(diff_path, args.cache_diff_sha256)
    require(receipt.get("status") == "FAIL" and receipt.get("assetAcceptance") == "PASS" and
            receipt.get("buildID") == manifest["buildID"] and
            receipt.get("publicDeploymentApproved") is False, "prior_scoped_http_acceptance_not_applicable")
    old_candidate = Path(receipt["candidatePath"])
    require(old_candidate.is_absolute() and old_candidate.resolve(strict=True) == old_candidate and
            not old_candidate.is_symlink(), "prior_candidate_path_invalid")
    old_manifest, _ = json_file(old_candidate / "candidate-manifest.json", receipt["manifestSHA256"])
    require(old_manifest["buildID"] == manifest["buildID"] and
            old_manifest["payloadInventorySHA256"] == receipt["payloadInventorySHA256"] and
            sha(canonical(old_manifest["payload"])) == receipt["payloadInventorySHA256"],
            "prior_manifest_receipt_binding_changed")
    current_web = web_entries(manifest)
    require(current_web and current_web == web_entries(old_manifest) and
            manifest["pdfWorker"] == old_manifest["pdfWorker"], "complete_web_payload_not_identical_for_reuse")
    files = {row["path"]: row for row in current_web if row["type"] == "file"}
    requests = receipt["requests"]
    legacy_shape = receipt.get("schemaVersion") == 1 and receipt.get("assetMode") is None and len(requests) == 42
    fresh_shape = receipt.get("schemaVersion") == 3 and receipt.get("assetMode") == "fresh" and len(requests) == 43
    require(legacy_shape or fresh_shape, "prior_receipt_shape_not_legacy42_or_fresh43")
    home_sources = ["home"] if legacy_shape else ["home-first-request", "home-repeat-request"]
    home_rows = [row for row in requests if row.get("source") in home_sources]
    require(len(home_rows) == len(home_sources) and [row.get("source") for row in home_rows] == home_sources and
            requests[:len(home_sources)] == home_rows and
            all(row["path"] == "/" and row["status"] == 200 and
                row.get("contentType", "").startswith("text/html") and row.get("hashMatches") is not True
                for row in home_rows), "prior_home_receipt_missing_or_out_of_shape")
    home = (receipt_path.parent / "home.html").read_bytes()
    require(all(sha(home) == row["sha256"] and len(home) == row["bytes"] for row in home_rows),
            "prior_home_evidence_changed")
    if fresh_shape:
        require(home_rows[0].get("matchesSealedHomeSeed") is True and
                home_rows[0].get("assetReferencesMatchSealedSeed") is True and
                home_rows[1].get("matchesFirstHome") is True and
                receipt.get("freshStaticInventoryCoverage") == {"expected": 40, "verified": 40, "status": "PASS"},
                "fresh43_home_or_static_coverage_not_verified")
    verified = [row for row in requests if row.get("hashMatches") is True]
    require(len(verified) == 41 and len(verified) == len(requests) - len(home_sources),
            "prior_http_receipt_has_unverified_asset")
    require(len({row["candidatePath"] for row in verified}) == len(verified), "prior_http_asset_duplicate")
    for row in verified:
        expected = files.get(row["candidatePath"])
        require(expected is not None and row["status"] == 200 and row["bytes"] == expected["bytes"] and
                row["sha256"] == expected["sha256"], "prior_asset_hash_no_longer_matches_payload")
    static = {path for path in files if path.startswith("web/apps/meetings/.next/static/")}
    served = {row["candidatePath"] for row in verified}
    require(static and static <= served and manifest["pdfWorker"]["path"] in served,
            "prior_asset_receipt_does_not_cover_all_static_and_worker")
    require(len(requests) == (42 if legacy_shape else 43) and len(verified) == 41 and len(static) == 40 and
            sum("font" in row.get("contentType", "") or "woff" in row.get("contentType", "") for row in requests) == 16,
            "prior_accepted_asset_scope_changed")
    require(diff.get("changed") == [] and diff.get("removed") == [] and len(diff.get("added", [])) == 7,
            "prior_cache_delta_is_not_the_reviewed_seven_entries")
    cache = diff["added"]
    prefix = "web/apps/meetings/.next/server/route-cache"
    roots = [row for row in cache if row["type"] == "directory"]
    bodies = [row for row in cache if row["type"] == "file"]
    leaves = [row["path"] for row in roots if re.fullmatch(re.escape(prefix) + r"/APP_PAGE/[a-f0-9]{64}/\$", row["path"])]
    require(len(roots) == 4 and len(bodies) == 3 and len(leaves) == 1, "prior_cache_delta_shape_invalid")
    leaf = leaves[0]
    require({row["path"] for row in roots} == {prefix, prefix + "/APP_PAGE", leaf.rsplit("/", 1)[0], leaf} and
            {row["path"] for row in bodies} == {leaf + "/index.html", leaf + "/index.meta", leaf + "/index.rsc"},
            "prior_cache_delta_paths_outside_reviewed_home_seed")
    require(not any(row["path"] in {entry["path"] for entry in current_web} for row in cache), "cache_entries_already_in_sealed_payload")
    return {"status": "REUSED_SCOPED_PASS", "originalOverallStatus": "FAIL-preserved",
            "recognizedReceiptShape": "legacy42" if legacy_shape else "fresh43",
            "receiptPath": str(receipt_path), "receiptSHA256": args.reuse_assets_sha256,
            "cacheDiffPath": str(diff_path), "cacheDiffSHA256": args.cache_diff_sha256,
            "originalCandidateManifestSHA256": receipt["manifestSHA256"],
            "completeWebPayloadEqual": True, "webPayloadInventorySHA256": sha(canonical(current_web)),
            "webPayloadEntries": len(current_web), "httpResponsesReused": 42 if legacy_shape else 43,
            "assetHashesReused": 41, "fontResponsesReused": 16,
            "scopeNote": "Prior actual HTTP/hash results; none is counted as a new request. Prior overall failure and original receipts remain preserved. No prior candidate or failed execution is modified."}, cache, home


def accept(args: argparse.Namespace) -> int:
    project = Path(__file__).resolve().parents[1]
    candidate, execution, out = Path(args.candidate), Path(args.execution_copy), Path(args.receipt_directory)
    require(candidate.is_absolute() and candidate.resolve(strict=True) == candidate and
            candidate.is_dir() and not candidate.is_symlink(), "candidate_path_invalid")
    require(1024 <= args.port <= 65535 and args.port not in {4317, 4318, 18496, 18497, 18498, 18499},
            "port_outside_isolated_review_scope")
    for path in (execution, out):
        require(path.is_absolute() and path.resolve() == path and not path.exists() and not path.is_symlink() and
                path.parent.is_dir() and not path.parent.is_symlink(), "new_execution_or_receipt_path_invalid")
        require(not path.is_relative_to(candidate) and not candidate.is_relative_to(path), "runtime_path_overlaps_candidate")
    require(not execution.is_relative_to(out) and not out.is_relative_to(execution), "runtime_and_evidence_paths_overlap")
    require(stat.S_IMODE(execution.parent.lstat().st_mode) & 0o077 == 0 and
            not execution.parent.lstat().st_mode & stat.S_ISUID, "execution_parent_not_private")
    manifest, manifest_raw = json_file(candidate / "candidate-manifest.json", args.manifest_sha256)
    ready, ready_raw = json_file(candidate / "CANDIDATE_READY.json")
    require(ready["manifestSHA256"] == args.manifest_sha256 and ready["buildID"] == manifest["buildID"] and
            manifest["publicDeploymentApproved"] is False, "candidate_ready_binding_invalid")
    packager_path = project / "deploy/package-candidate.py"
    packager_raw = packager_path.read_bytes()
    require(packager_raw == (candidate / "provenance/tools/package-candidate.py").read_bytes(), "packager_version_differs_from_sealed_candidate")
    packager = types.ModuleType("candidate_integrity")
    packager.__file__ = str(packager_path)
    exec(compile(packager_raw, str(packager_path), "exec"), packager.__dict__)
    out.mkdir(mode=0o700)
    origin = f"http://127.0.0.1:{args.port}"
    opener = urllib.request.build_opener(urllib.request.ProxyHandler({}), NoRedirect())
    result = {"schemaVersion": 3, "startedAtUTC": stamp(), "buildID": manifest["buildID"],
              "candidatePath": str(candidate), "executionCopyPath": str(execution),
              "manifestSHA256": args.manifest_sha256, "payloadInventorySHA256": manifest["payloadInventorySHA256"],
              "driverSHA256": sha(Path(__file__).read_bytes()), "packagerSHA256": sha(packager_raw), "origin": origin,
               "assetMode": args.asset_mode,
               "scope": ("New HTTP requests: home twice, all packaged static files, HTML/CSS-linked assets and fixed PDF worker; no reused HTTP results. Separate private execution copy; strict sealed-candidate verification unchanged."
                         if args.asset_mode == "fresh" else
                         "New HTTP requests: home twice and fixed PDF worker only; verified reuse of prior static asset HTTP results. Separate private execution copy; strict sealed-candidate verification unchanged."),
               "requests": [], "embeddedDataReferencesSkipped": 0, "publicDeploymentApproved": False}
    process = None
    start_ticks = None
    server_log = None
    failure = None
    expected_web = web_entries(manifest)
    expected_cache = None
    expected_home = None
    allowed_asset_routes: set[str] = set()
    overall_deadline = time.monotonic() + 100

    def fetch(path: str, limit: int) -> tuple[bytes, dict]:
        require(path in {"/", "/pdf-worker"} or
                (args.asset_mode == "fresh" and path in allowed_asset_routes), "non_targeted_http_route_refused")
        require(len(result["requests"]) < 512, "asset_request_bound_exceeded")
        request = urllib.request.Request(origin + path, headers={"Accept-Encoding": "identity", "User-Agent": "iTorah-candidate-execution-copy-acceptance"})
        remaining = overall_deadline - time.monotonic()
        require(remaining > 0, "finite_acceptance_deadline_exceeded")
        with opener.open(request, timeout=min(8, remaining)) as response:
            require(response.status == 200, "http_status_not_200")
            require(response.headers.get("Content-Encoding", "identity") == "identity", "unexpected_response_content_encoding")
            raw = response.read(limit + 1)
            require(len(raw) <= limit, "response_exceeds_packaged_bound")
            return raw, {"path": path, "status": response.status, "bytes": len(raw), "sha256": sha(raw),
                         "contentType": response.headers.get("Content-Type", ""), "cacheControl": response.headers.get("Cache-Control", "")}

    try:
        result["sealedIntegrityBeforeCopy"] = packager.verify_candidate(candidate)
        if args.asset_mode == "reuse":
            reuse, expected_cache, expected_home = baseline_assets(args, project, manifest)
            result["reusedAssetAcceptance"] = reuse
        # This extra scan confines every preserved link to web itself, before
        # making a web-only copy; copying never follows an external symlink.
        packager.scan_tree(candidate / "web")
        execution.mkdir(mode=0o700)
        require(stat.S_IMODE(execution.lstat().st_mode) & 0o077 == 0, "execution_root_not_private")
        shutil.copytree(candidate / "web", execution / "web", symlinks=True, copy_function=shutil.copy2)
        copied = packager.scan_tree(execution)
        require(copied == expected_web, "execution_copy_differs_from_sealed_web_payload")
        for row in copied:
            if row["type"] == "file":
                original, duplicate = (candidate / row["path"]).stat(), (execution / row["path"]).stat()
                require((original.st_dev, original.st_ino) != (duplicate.st_dev, duplicate.st_ino), "execution_copy_shares_source_inode")
        result["executionCopyBeforeLaunch"] = {"status": "PASS", "webPayloadEntries": len(copied),
            "inventorySHA256": sha(canonical(copied)), "allOriginalBytesModesLinksEqual": True,
            "regularFilesHaveDistinctInodes": True, "privateRootMode": stat.S_IMODE(execution.lstat().st_mode)}
        result["sealedIntegrityAfterCopy"] = packager.verify_candidate(candidate)
        require((candidate / "candidate-manifest.json").read_bytes() == manifest_raw and
                (candidate / "CANDIDATE_READY.json").read_bytes() == ready_raw, "sealed_controls_changed_during_copy")
        before_port = port_observation(args.port)
        result["portBeforeLaunch"] = before_port
        require(not before_port["listenerPresent"] and before_port["normalBind"]["succeeded"], "review_port_not_free_before_launch")
        node = Path(args.node)
        require(node.is_absolute() and node.is_file() and os.access(node, os.X_OK), "approved_node_executable_unavailable")
        environment = {"PATH": "/usr/local/bin:/usr/bin:/bin", "LANG": "C.UTF-8", "NODE_ENV": "production",
                       "HOSTNAME": "127.0.0.1", "PORT": str(args.port), "MEETINGS_WEB_ORIGIN": origin,
                       "MEETINGS_BROKER_ORIGIN": "http://127.0.0.1:4318"}
        # Both modes recompute the exact current seed/ACL plan before launch.
        # Reuse cannot turn historical observed modes into an unverified allowlist.
        derived_cache, derived_home, cache_proof = fresh_home_cache_plan(
            candidate, execution, manifest, node, environment)
        if args.asset_mode == "reuse":
            require(expected_cache == derived_cache and expected_home == derived_home,
                    "reused_home_or_cache_differs_from_current_seed_acl_plan")
            cache_proof["matchesPriorExactCacheAndHome"] = True
        else:
            expected_cache, expected_home = derived_cache, derived_home
        cache_plan_path = out / (args.asset_mode + "-home-cache-plan.json")
        write_json(cache_plan_path, cache_proof)
        result[args.asset_mode + "HomeCachePlan"] = {"path": str(cache_plan_path),
            "sha256": sha(cache_plan_path.read_bytes()), "status": "DERIVED_BEFORE_LAUNCH"}
        server_log = (out / "standalone.log").open("xb")
        process = subprocess.Popen([str(node), "apps/meetings/server.js"], cwd=execution / "web", env=environment,
                                   stdin=subprocess.DEVNULL, stdout=server_log, stderr=subprocess.STDOUT, start_new_session=True)
        start_ticks = process_ticks(process.pid)
        require(start_ticks is not None, "owned_process_identity_unavailable")
        result["ownedProcess"] = {"pid": process.pid, "startTicks": start_ticks, "nodeExecutable": str(node.resolve()),
                                  "executionServer": "web/apps/meetings/server.js", "launchFromSealedCandidate": False}
        deadline = time.monotonic() + 25
        while time.monotonic() < deadline:
            require(process.poll() is None, "standalone_exited_before_readiness")
            if owns_listener(process.pid, args.port):
                break
            time.sleep(0.15)
        require(owns_listener(process.pid, args.port), "owned_loopback_listener_not_ready")
        home, home_record = fetch("/", 4 * 1024 * 1024)
        require(home_record["contentType"].startswith("text/html"), "home_not_html")
        parser, seed_parser = AssetHTML(), AssetHTML()
        parser.feed(home.decode("utf-8"))
        require(expected_home is not None, "expected_home_not_derived_before_launch")
        seed_parser.feed(expected_home.decode("utf-8"))
        title = "".join(parser.title).strip()
        require("iTorah" in title and parser.assets and parser.assets == seed_parser.assets,
                "home_identity_or_expected_asset_links_changed")
        require(home == expected_home, "same_build_home_seed_bytes_changed")
        home_record.update({"source": "home-first-request", "title": title})
        if args.asset_mode == "reuse":
            home_record.update({"matchesPriorHomeSeed": True, "assetReferencesMatchReusedAcceptance": True})
        else:
            home_record.update({"matchesSealedHomeSeed": True, "assetReferencesMatchSealedSeed": True})
        result["requests"].append(home_record)
        (out / "home.html").write_bytes(home)
        second_home, second_record = fetch("/", len(home))
        require(second_home == home and second_record["contentType"].startswith("text/html"), "home_cache_repeat_changed")
        second_record.update({"source": "home-repeat-request", "matchesFirstHome": True})
        result["requests"].append(second_record)
        if args.asset_mode == "fresh":
            verify_fresh_assets(origin, candidate, manifest, parser, fetch, allowed_asset_routes, result)
        worker = manifest["pdfWorker"]
        worker_body, worker_record = fetch("/pdf-worker", worker["bytes"])
        require(worker_record["sha256"] == worker["sha256"] and len(worker_body) == worker["bytes"] and
                "javascript" in worker_record["contentType"], "served_pdf_worker_mismatch")
        worker_record.update({"source": "fixed-pdf-worker-route", "candidatePath": worker["path"], "hashMatches": True})
        result["requests"].append(worker_record)
        result["assetAcceptance" if args.asset_mode == "fresh" else "targetedHTTPAcceptance"] = "PASS"
    except Exception as error:
        failure = str(error) if isinstance(error, AcceptanceError) else getattr(error, "code", type(error).__name__)
        result["safeFailure"] = failure
        result.setdefault("assetAcceptance" if args.asset_mode == "fresh" else "targetedHTTPAcceptance", "FAIL")
    finally:
        cleanup = {"processStarted": process is not None}
        if process is not None:
            cleanup["pid"] = process.pid
            try:
                owned = start_ticks is not None and process_ticks(process.pid) == start_ticks
                cleanup["identityMatchedBeforeStop"] = owned
                if process.poll() is None and owned:
                    process.send_signal(signal.SIGTERM)
                    try:
                        process.wait(timeout=8)
                    except subprocess.TimeoutExpired:
                        if process_ticks(process.pid) == start_ticks:
                            process.kill()
                            process.wait(timeout=5)
                cleanup.update({"exitCode": process.poll(), "ownedProcessStopped": process.poll() is not None,
                                "recordedProcessIdentityAbsent": process_ticks(process.pid) != start_ticks})
            except (OSError, subprocess.TimeoutExpired) as error:
                cleanup["safeFailure"] = type(error).__name__
                failure = failure or "owned_process_stop_failed"
        if server_log is not None:
            try:
                server_log.close()
            except OSError as error:
                cleanup["logCloseFailure"] = type(error).__name__
                failure = failure or "owned_log_close_failed"
        observation = None
        try:
            observation = port_observation(args.port)
            cleanup["portAfterStop"] = observation
        except (OSError, ValueError) as error:
            cleanup["portAfterStop"] = {"status": "UNKNOWN", "safeFailure": type(error).__name__}
            cleanup["status"] = "FAIL"
            failure = failure or "owned_port_diagnostics_failed"
        if process is not None:
            cleanup["status"] = "PASS" if cleanup.get("ownedProcessStopped") and cleanup.get("recordedProcessIdentityAbsent") and observation is not None and not observation["listenerPresent"] and observation["reuseAddressBind"]["succeeded"] else "FAIL"
            cleanup["interpretation"] = "PASS requires the owned identity absent, no observed listener and a successful reusable bind. Both bind probes and actual TCP states are recorded separately; missing diagnostics cannot pass. TIME_WAIT is reported only if observed."
            if cleanup["status"] != "PASS":
                failure = failure or "owned_process_cleanup_not_confirmed"
        result["ownedCleanup"] = cleanup
        # Execution-view cache is a separate derived artifact. Every original
        # file, directory mode and symlink must still match, and no extra path
        # is accepted beyond the seven exact home-cache entries precomputed
        # from the reviewed prior receipt or this new build's sealed seed.
        if execution.exists():
            try:
                observed = packager.scan_tree(execution)
                before = {row["path"]: row for row in expected_web}
                after = {row["path"]: row for row in observed}
                delta = {"added": [after[path] for path in sorted(after.keys() - before.keys())],
                         "removed": [before[path] for path in sorted(before.keys() - after.keys())],
                         "changed": [{"before": before[path], "after": after[path]} for path in sorted(before.keys() & after.keys()) if before[path] != after[path]]}
                delta_path = out / "execution-post-runtime-diff.json"
                write_json(delta_path, delta)
                original_unchanged = not delta["removed"] and not delta["changed"]
                cache_matches = expected_cache is not None and delta["added"] == expected_cache
                result["executionIntegrityAfterRuntime"] = {"allOriginalEntriesUnchanged": original_unchanged,
                    "exactReviewedSevenCacheEntriesOnly": cache_matches, "diffPath": str(delta_path),
                     "cacheExpectationSource": "new-sealed-home-seed" if args.asset_mode == "fresh" else "reviewed-prior-cache-diff",
                    "diffSHA256": sha(delta_path.read_bytes()), "fullExecutionInventorySHA256": sha(canonical(observed)),
                    "status": "PASS" if original_unchanged and cache_matches else "FAIL"}
                if not original_unchanged or not cache_matches:
                    failure = failure or "execution_original_or_derived_cache_integrity_failed"
            except Exception as error:
                result["executionIntegrityAfterRuntime"] = {"status": "FAIL", "safeCode": getattr(error, "code", type(error).__name__)}
                failure = failure or "execution_post_runtime_scan_failed"
        # This strict original verifier is deliberately unchanged. Even on any
        # earlier failure, added cache in the sealed candidate is never ignored.
        try:
            result["sealedIntegrityAfterRuntime"] = packager.verify_candidate(candidate)
            require((candidate / "candidate-manifest.json").read_bytes() == manifest_raw and
                    (candidate / "CANDIDATE_READY.json").read_bytes() == ready_raw, "sealed_control_bytes_changed_after_runtime")
        except Exception as error:
            result["sealedIntegrityAfterRuntime"] = {"status": "FAIL", "safeCode": getattr(error, "code", type(error).__name__)}
            failure = failure or "sealed_candidate_post_runtime_integrity_failed"
        result["finishedAtUTC"] = stamp()
        result["status"] = "PASS" if failure is None else "FAIL"
        if failure is not None:
            result["safeFailure"] = failure
        result["summary"] = {"newHTTPRequests": len(result["requests"]),
            "newPDFWorkerHashVerifications": sum(row.get("hashMatches") is True and row.get("source") == "fixed-pdf-worker-route" for row in result["requests"]),
            "newAssetHashVerifications": sum(row.get("hashMatches") is True for row in result["requests"]),
            "newFontResponses": sum("font" in row.get("contentType", "") or "woff" in row.get("contentType", "") for row in result["requests"]),
            "reusedHTTPResponses": result.get("reusedAssetAcceptance", {}).get("httpResponsesReused", 0),
            "reusedAssetHashVerifications": result.get("reusedAssetAcceptance", {}).get("assetHashesReused", 0),
            "reusedFontResponses": result.get("reusedAssetAcceptance", {}).get("fontResponsesReused", 0),
            "brokerRequests": 0, "roomRequests": 0, "mediaRequests": 0,
            "sourceNote": ("New local HTTP/static-asset/cache/integrity acceptance only; no reused HTTP result or browser/UI/device/public-network test claim."
                           if args.asset_mode == "fresh" else
                           "Local HTTP/cache/integrity acceptance only; no new static-asset/browser/UI/device/public-network test claim.")}
        receipt = out / "result.json"
        write_json(receipt, result)
        print(json.dumps({"status": result["status"], "receipt": str(receipt), "receiptSHA256": sha(receipt.read_bytes()),
                          "summary": result["summary"], "cleanup": cleanup,
                          "executionIntegrity": result.get("executionIntegrityAfterRuntime"),
                          "sealedIntegrity": result.get("sealedIntegrityAfterRuntime")}, ensure_ascii=False))
    return 0 if result["status"] == "PASS" else 1


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--candidate", required=True)
    parser.add_argument("--manifest-sha256", required=True)
    parser.add_argument("--execution-copy", required=True)
    parser.add_argument("--port", required=True, type=int)
    parser.add_argument("--receipt-directory", required=True)
    parser.add_argument("--asset-mode", choices=("reuse", "fresh"), default="reuse")
    parser.add_argument("--reuse-assets-receipt")
    parser.add_argument("--reuse-assets-sha256")
    parser.add_argument("--cache-diff-receipt")
    parser.add_argument("--cache-diff-sha256")
    parser.add_argument("--node", default="/usr/local/bin/node")
    args = parser.parse_args()
    reuse_arguments = (args.reuse_assets_receipt, args.reuse_assets_sha256,
                       args.cache_diff_receipt, args.cache_diff_sha256)
    if args.asset_mode == "reuse" and not all(reuse_arguments):
        parser.error("reuse mode requires all four prior asset/cache receipt arguments")
    if args.asset_mode == "fresh" and any(reuse_arguments):
        parser.error("fresh mode refuses prior asset/cache receipt arguments")
    return accept(args)


if __name__ == "__main__":
    raise SystemExit(main())
