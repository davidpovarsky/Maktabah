#!/usr/bin/env python3
"""Receive one retained, hash-pinned v40 archive into the private task directory."""
import datetime
import hashlib
import json
import os
from pathlib import Path
import signal
import socket
import sys
import time

ROOT = Path("/mnt/development/projects/otz-pro02-20261201/library/build/production-v40")
EXPECTED_BYTES = 2129902636
EXPECTED_SHA = "39a2b52129323ea53ac3629835c4721e25acff010a8fc971bf076a666a3b9587"
DATABASE_BYTES = 4355063808
MARGIN_BYTES = 2147483648
CHUNK = 1024 * 1024

def now():
    return datetime.datetime.now(datetime.timezone.utc).isoformat()

def save(name, value):
    target = ROOT / name
    temporary = ROOT / (name + ".writing")
    temporary.write_text(json.dumps(value, indent=2, sort_keys=True) + "\n")
    temporary.replace(target)

def identity(path):
    s = path.stat()
    return {"bytes": s.st_size, "device": s.st_dev, "inode": str(s.st_ino),
            "mtime_ns": str(s.st_mtime_ns), "ctime_ns": str(s.st_ctime_ns)}

def available():
    s = os.statvfs(ROOT)
    return s.f_bavail * s.f_frsize

def main():
    final = ROOT / "seforim-schema7.db.zst"
    partial = ROOT / "seforim-schema7.db.zst.partial"
    result = ROOT / "RECEIVE_RESULT.json"
    if final.exists() or partial.exists() or result.exists():
        raise RuntimeError("Existing transfer state: inspect it before any retry")
    record = {"schema": "otz-pro02.retained-v40-receive/1",
              "status": "STARTED_NOT_ACCEPTED", "started_at": now(),
              "host": socket.gethostname(), "pid": os.getpid(),
              "expected_bytes": EXPECTED_BYTES, "expected_sha256": EXPECTED_SHA,
              "source": "Windows retained original compressed release",
              "public_downloads": 0, "destination": str(final)}
    started = time.monotonic()
    count = 0
    save("RECEIVE_PROGRESS.json", record)
    signal.alarm(1500)
    try:
        record["available_before_bytes"] = available()
        if available() < EXPECTED_BYTES + DATABASE_BYTES + MARGIN_BYTES:
            raise RuntimeError("Insufficient live capacity for archive, database and OS margin")
        with partial.open("xb") as output:
            while count < EXPECTED_BYTES:
                chunk = sys.stdin.buffer.read(min(CHUNK, EXPECTED_BYTES - count))
                if not chunk:
                    raise RuntimeError("Transfer ended before complete original archive")
                output.write(chunk)
                count += len(chunk)
                if count % (32 * CHUNK) == 0:
                    if available() < (EXPECTED_BYTES - count) + DATABASE_BYTES + MARGIN_BYTES:
                        raise RuntimeError("Capacity changed during transfer")
                    save("RECEIVE_PROGRESS.json", {**record, "received_bytes": count,
                         "elapsed_seconds": time.monotonic() - started})
            if sys.stdin.buffer.read(1):
                raise RuntimeError("Transfer exceeds the pinned original archive size")
            output.flush()
            os.fsync(output.fileno())
        record["received_bytes"] = count
        record["received_before_hash"] = identity(partial)
        with partial.open("rb") as source:
            digest = hashlib.file_digest(source, "sha256").hexdigest()
        record["sha256"] = digest
        record["received_after_hash"] = identity(partial)
        if record["received_before_hash"] != record["received_after_hash"]:
            raise RuntimeError("Received file changed during verification")
        if count != EXPECTED_BYTES or digest != EXPECTED_SHA:
            raise RuntimeError("Received original archive identity mismatch")
        os.link(partial, final)
        partial.unlink()
        record["final_identity"] = identity(final)
        record["status"] = "PASS_RECEIVED_ORIGINAL_ARCHIVE_READBACK"
        returncode = 0
    except Exception as error:
        record["status"] = "FAIL_NOT_ACCEPTED"
        record["error"] = type(error).__name__ + ": " + str(error)
        record["received_bytes"] = count
        returncode = 1
    finally:
        signal.alarm(0)
        record["elapsed_seconds"] = time.monotonic() - started
        record["finished_at"] = now()
        record["available_after_bytes"] = available()
        save("RECEIVE_RESULT.json", record)
        print(json.dumps(record), flush=True)
    return returncode

if __name__ == "__main__":
    sys.exit(main())
