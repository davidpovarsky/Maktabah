#!/usr/bin/env python3
"""Restore exact original v40 bytes, resuming the proven private-transfer prefix."""
import datetime
import hashlib
import json
import os
from pathlib import Path
import re
import signal
import socket
import subprocess
import sys
import time
import urllib.error
import urllib.request

ROOT = Path("/mnt/development/projects/otz-pro02-20261201/library/build/production-v40")
OUT = ROOT / "public-recovery"
REPOSITORY = "Otzaria/SeforimLibrary"
RELEASE_ID = 455390662
TAG = "v40-20261123094345"
COMPRESSED_BYTES = 2129902636
COMPRESSED_SHA = "39a2b52129323ea53ac3629835c4721e25acff010a8fc971bf076a666a3b9587"
DATABASE_BYTES = 4355063808
DATABASE_SHA = "8389709c1702753af6f0719ef1c98c09854450e48ebb05fe1f95486b26348b01"
MANIFEST_SHA = "ab51577bad2f457e24ab5f28082ba830597951ab5738a39652dec821e1dff2e3"
PART_IDS = [782942221, 782993890]
MARGIN = 2147483648
CHUNK = 1024 * 1024
record = {}
started = 0.0

def now():
    return datetime.datetime.now(datetime.timezone.utc).isoformat()

def save(name, value):
    target = OUT / name
    temporary = OUT / (name + ".writing")
    temporary.write_text(json.dumps(value, indent=2, sort_keys=True) + "\n")
    temporary.replace(target)

def identity(path):
    s = path.stat()
    return {"bytes": s.st_size, "device": s.st_dev, "inode": str(s.st_ino),
            "mtime_ns": str(s.st_mtime_ns), "ctime_ns": str(s.st_ctime_ns)}

def free():
    s = os.statvfs(ROOT)
    return s.f_bavail * s.f_frsize

def file_sha(path):
    with path.open("rb") as f:
        return hashlib.file_digest(f, "sha256").hexdigest()

def request(url, headers=None):
    values = {"User-Agent": "OTZ-PRO-02-retained-v40-recovery", "Accept-Encoding": "identity"}
    values.update(headers or {})
    return urllib.request.urlopen(urllib.request.Request(url, headers=values), timeout=60)

def small_bytes(url, maximum=1048576, accept="application/json"):
    with request(url, {"Accept": accept}) as response:
        if response.status != 200:
            raise RuntimeError("Metadata response was not HTTP 200")
        data = response.read(maximum + 1)
        if len(data) > maximum:
            raise RuntimeError("Metadata exceeds bounded size")
        return data

def progress(phase, **fields):
    save("PROGRESS.json", {**record, "phase": phase,
         "elapsed_seconds": time.monotonic() - started, **fields})

def pin_current_release(manifest):
    raw = small_bytes(f"https://api.github.com/repos/{REPOSITORY}/releases/{RELEASE_ID}")
    value = json.loads(raw)
    assert value["id"] == RELEASE_ID and value["tag_name"] == TAG
    assets = {a["id"]: a for a in value["assets"]}
    manifest_asset = assets[782942035]
    assert manifest_asset["name"] == "seforim-schema7.db.zst.manifest.json"
    assert manifest_asset["size"] == 589
    assert manifest_asset["digest"] == "sha256:" + MANIFEST_SHA
    current_manifest = small_bytes(manifest_asset["browser_download_url"])
    assert len(current_manifest) == 589
    assert hashlib.sha256(current_manifest).hexdigest() == MANIFEST_SHA
    assert json.loads(current_manifest) == manifest
    (OUT / "official-v40-release.current.json").write_bytes(raw)
    (OUT / "official-v40-manifest.current.json").write_bytes(current_manifest)
    result = []
    for asset_id, part in zip(PART_IDS, manifest["parts"]):
        asset = assets[asset_id]
        expected_url = f"https://github.com/{REPOSITORY}/releases/download/{TAG}/{part['name']}"
        assert asset["name"] == part["name"] and asset["size"] == part["size"]
        assert asset["digest"] == "sha256:" + part["sha256"]
        assert asset["browser_download_url"] == expected_url
        result.append({**part, "asset_id": asset_id, "url": expected_url})
    record["current_release_metadata_sha256"] = hashlib.sha256(raw).hexdigest()
    record["current_manifest_sha256"] = hashlib.sha256(current_manifest).hexdigest()
    return result

def download_part(part, prefix=None):
    destination = OUT / part["name"]
    partial = OUT / (part["name"] + ".partial")
    attempts = []
    current_etag = None
    reused = 0
    if prefix:
        proof = json.loads((ROOT / "PRIVATE_PREFIX_RESULT.json").read_text())
        original = json.loads((ROOT / "WINDOWS_SOURCE_PREFIX_RESULT.original.json").read_text())
        assert original["status"] == "PASS_EXACT_ORIGINAL_FIRST_PART_PREFIX"
        assert original["original_full_sha256"] == COMPRESSED_SHA
        assert proof["sha256"] == original["sha256"]
        assert proof["bytes"] == original["bytes"] and 0 < proof["bytes"] < part["size"]
        observed = identity(prefix)
        assert all(observed[k] == proof[k] for k in observed)
        copied_hash = hashlib.sha256()
        with prefix.open("rb") as source, partial.open("xb") as target:
            while block := source.read(CHUNK):
                target.write(block)
                copied_hash.update(block)
            target.flush()
            os.fsync(target.fileno())
        assert identity(prefix) == observed
        assert copied_hash.hexdigest() == proof["sha256"]
        assert partial.stat().st_size == proof["bytes"]
        reused = proof["bytes"]
        record["retained_prefix"] = {**proof, "windows_range_proof": original,
                                      "preserved_original_prefix": True}
    for attempt in range(1, 4):
        offset = partial.stat().st_size if partial.exists() else 0
        if offset == part["size"]:
            break
        if free() < (part["size"] - offset) + DATABASE_BYTES + MARGIN:
            raise RuntimeError("Live capacity no longer covers restore")
        headers = {"Range": f"bytes={offset}-{part['size'] - 1}"}
        if current_etag and not current_etag.startswith("W/"):
            headers["If-Range"] = current_etag
        event = {"attempt": attempt, "requested_offset": offset, "started_at": now(),
                 "requested_range": headers["Range"], "asset_id": part["asset_id"]}
        attempts.append(event)
        try:
            with request(part["url"], headers) as response:
                event["http_status"] = response.status
                event["content_range"] = response.headers.get("Content-Range")
                event["etag"] = response.headers.get("ETag")
                event["last_modified"] = response.headers.get("Last-Modified")
                event["content_length"] = response.headers.get("Content-Length")
                if response.status == 200 and offset > 0:
                    event["outcome"] = "RANGE_NOT_HONORED_PREFIX_PRESERVED"
                    partial.rename(OUT / (part["name"] + f".unresumed-prefix-{attempt}"))
                    reused = 0
                    current_etag = None
                    continue
                if response.status == 206:
                    expected = f"bytes {offset}-{part['size'] - 1}/{part['size']}"
                    if response.headers.get("Content-Range") != expected:
                        raise RuntimeError("Content-Range does not identify exact original part")
                elif response.status != 200 or offset != 0:
                    raise RuntimeError("Unexpected range response")
                length = response.headers.get("Content-Length")
                if length is not None and int(length) != part["size"] - offset:
                    raise RuntimeError("HTTP response length differs from pinned original part")
                if current_etag and response.headers.get("ETag") != current_etag:
                    raise RuntimeError("HTTP entity changed during resume")
                current_etag = response.headers.get("ETag")
                save(part["name"] + ".http.json", attempts)
                count = offset
                with partial.open("ab" if offset else "xb") as target:
                    while block := response.read(CHUNK):
                        if count + len(block) > part["size"]:
                            raise RuntimeError("Public response exceeds pinned part size")
                        target.write(block)
                        count += len(block)
                        record["new_public_payload_bytes"] += len(block)
                        if count // (32 * CHUNK) != (count - len(block)) // (32 * CHUNK):
                            progress("DOWNLOADING_ORIGINAL_PART", part=part["name"],
                                     part_bytes=count, part_expected_bytes=part["size"])
                    target.flush()
                    os.fsync(target.fileno())
                if count != part["size"]:
                    raise OSError("Response ended before complete original part")
                event["outcome"] = "COMPLETE_HTTP_PAYLOAD"
                event["finished_at"] = now()
                break
        except urllib.error.HTTPError as error:
            event["error"] = f"HTTP {error.code}"
            if error.code not in {408, 500, 502, 503, 504} or attempt == 3:
                raise
            time.sleep(1)
        except (urllib.error.URLError, TimeoutError, OSError) as error:
            event["error"] = type(error).__name__ + ": " + str(error)
            if attempt == 3:
                raise
            time.sleep(1)
        finally:
            save(part["name"] + ".http.json", attempts)
    if not partial.exists() or partial.stat().st_size != part["size"]:
        raise RuntimeError("Bounded attempts did not complete original part")
    before = identity(partial)
    digest = file_sha(partial)
    assert identity(partial) == before and digest == part["sha256"]
    os.link(partial, destination)
    partial.unlink()
    receipt = {**part, "path": str(destination), "sha256": digest,
               "reused_original_prefix_bytes": reused, "identity": identity(destination)}
    record["parts"].append(receipt)
    save(part["name"] + ".verified.json", receipt)
    return destination

def decode(parts):
    combined = hashlib.sha256()
    total = 0
    for path in parts:
        with path.open("rb") as source:
            while block := source.read(CHUNK):
                total += len(block)
                combined.update(block)
    assert total == COMPRESSED_BYTES and combined.hexdigest() == COMPRESSED_SHA
    record["compressed"] = {"bytes": total, "sha256": combined.hexdigest(),
                             "verification": "Read back ordered verified parts before decompression",
                             "assembled_duplicate_created": False}
    save("COMPRESSED_VERIFIED.json", record["compressed"])
    if free() < DATABASE_BYTES + MARGIN:
        raise RuntimeError("Insufficient live capacity for decoded original database")
    corpus = ROOT / "corpus"
    corpus.mkdir(exist_ok=False)
    partial = corpus / "seforim.db.restoring"
    destination = corpus / "seforim.db"
    command = ["/usr/bin/zstd", "-d", "-q", "-M128MB", "-c"]
    record["decoder_command"] = command
    record["decoder_version"] = subprocess.check_output(
        ["/usr/bin/zstd", "--version"], text=True, timeout=15).strip()
    count = 0
    producer = None
    decoder = None
    try:
        with (OUT / "source-parts.stderr.log").open("xb") as producer_error, (OUT / "zstd.stderr.log").open("xb") as decoder_error:
            producer = subprocess.Popen(["/usr/bin/cat", *map(str, parts)],
                                        stdout=subprocess.PIPE, stderr=producer_error)
            decoder = subprocess.Popen(command, stdin=producer.stdout,
                                       stdout=subprocess.PIPE, stderr=decoder_error)
            producer.stdout.close()
            fd = os.open(partial, os.O_WRONLY | os.O_CREAT | os.O_EXCL, 0o444)
            with os.fdopen(fd, "wb") as output:
                while block := decoder.stdout.read(CHUNK):
                    if count + len(block) > DATABASE_BYTES:
                        raise RuntimeError("Decoded output exceeds pinned original database size")
                    output.write(block)
                    count += len(block)
                    if count % (128 * CHUNK) == 0:
                        if free() < DATABASE_BYTES - count + MARGIN:
                            raise RuntimeError("Capacity changed during database decoding")
                        progress("DECODING_ORIGINAL_DATABASE", decoded_bytes=count)
                output.flush()
                os.fsync(output.fileno())
            decoder.stdout.close()
            record["decoder_exit"] = decoder.wait(timeout=30)
            record["source_parts_exit"] = producer.wait(timeout=30)
        assert record["decoder_exit"] == 0 and record["source_parts_exit"] == 0
        assert count == DATABASE_BYTES and partial.stat().st_size == DATABASE_BYTES
        before = identity(partial)
        digest = file_sha(partial)
        assert identity(partial) == before and digest == DATABASE_SHA
        os.link(partial, destination)
        partial.unlink()
        return {"path": str(destination), "bytes": count, "sha256": digest,
                "identity": identity(destination),
                "original_installation_sidecar_present": False}
    finally:
        for process in [decoder, producer]:
            if process is not None and process.poll() is None:
                process.terminate()
                try:
                    process.wait(timeout=5)
                except subprocess.TimeoutExpired:
                    process.kill()
                    process.wait(timeout=5)

def main():
    global started, record
    assert not Path("/proc/1173748").exists(), "Original private receiver is not quiescent"
    assert not (ROOT / "seforim-schema7.db.zst").exists(), "Complete private copy exists; do not duplicate"
    assert json.loads((ROOT / "RECEIVE_RESULT.json").read_text())["status"] == "FAIL_NOT_ACCEPTED"
    OUT.mkdir(exist_ok=False)
    started = time.monotonic()
    record = {"schema": "otz-pro02.original-v40-range-recovery/1",
              "status": "STARTED_NOT_ACCEPTED", "started_at": now(),
              "host": socket.gethostname(), "pid": os.getpid(),
              "parts": [], "new_public_payload_bytes": 0,
              "available_before_bytes": free(), "app_installation": False,
              "original_installation_sidecar_present": False,
              "native_ui": False, "index_rebuild": False}
    def timeout(_signal, _frame):
        raise RuntimeError("Original source recovery exceeded 1800 seconds")
    signal.signal(signal.SIGALRM, timeout)
    signal.alarm(1800)
    result = 1
    try:
        raw = (ROOT / "seforim-schema7.db.zst.manifest.json").read_bytes()
        assert hashlib.sha256(raw).hexdigest() == MANIFEST_SHA
        manifest = json.loads(raw)
        assert manifest["size"] == COMPRESSED_BYTES and manifest["sha256"] == COMPRESSED_SHA
        assert len(manifest["parts"]) == 2
        required = COMPRESSED_BYTES + DATABASE_BYTES + MARGIN + 268435456
        assert free() >= required, "Live capacity is below explicit restore budget"
        record["required_available_bytes"] = required
        assets = pin_current_release(manifest)
        progress("ORIGINAL_RELEASE_IDENTITY_PINNED")
        paths = [download_part(assets[0], ROOT / "seforim-schema7.db.zst.partial"),
                 download_part(assets[1])]
        record["database"] = decode(paths)
        record["available_after_bytes"] = free()
        record["status"] = "PASS_ORIGINAL_FULL_V40_RESTORED_HASH_VERIFIED"
        result = 0
    except Exception as error:
        record["status"] = "FAIL_NOT_ACCEPTED"
        record["error"] = type(error).__name__ + ": " + str(error)
    finally:
        signal.alarm(0)
        record["elapsed_seconds"] = time.monotonic() - started
        record["finished_at"] = now()
        save("RESULT.json", record)
        print(json.dumps({key: record.get(key) for key in
              ["status", "error", "new_public_payload_bytes", "elapsed_seconds", "database"]}),
              flush=True)
    return result

if __name__ == "__main__":
    sys.exit(main())
