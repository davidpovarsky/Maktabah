#!/usr/bin/env python3
"""Transfer the already verified original v40 archive over the existing pinned SSH route."""
import datetime
import hashlib
import json
from pathlib import Path
import subprocess
import sys
import time

TASK = Path(r"C:\Users\DAVID\Code\Maktabah-unified-study-full-v40-20261129\otz-pro02-library-20261201")
SOURCE = TASK.parent / "seforim-schema7.db.zst"
SSH = r"C:\WINDOWS\System32\OpenSSH\ssh.exe"
REMOTE = "/mnt/development/projects/otz-pro02-20261201/library/Tests/HQ/otz-pro02-library-20261201/production/receive-retained.py"
EXPECTED = "39a2b52129323ea53ac3629835c4721e25acff010a8fc971bf076a666a3b9587"
EXPECTED_BYTES = 2129902636

def now():
    return datetime.datetime.now(datetime.timezone.utc).isoformat()

def stat(path):
    s = path.stat()
    return {"bytes": s.st_size, "mtime_ns": str(s.st_mtime_ns), "ctime_ns": str(s.st_ctime_ns)}

def save(name, value):
    target = TASK / name
    temp = TASK / (name + ".writing")
    temp.write_text(json.dumps(value, indent=2, sort_keys=True) + "\n", encoding="utf-8")
    temp.replace(target)

def main():
    if (TASK / "TRANSFER_RESULT.json").exists() or (TASK / "TRANSFER_STATE.json").exists():
        raise RuntimeError("Existing transfer evidence: inspect receiver before any retry")
    source_receipt = TASK / "SOURCE_HASH_RESULT.json"
    proven = json.loads(source_receipt.read_text(encoding="utf-8"))
    assert proven["status"] == "PASS_RETAINED_COMPRESSED_ORIGINAL"
    assert proven["sha256"] == EXPECTED and proven["expected_bytes"] == EXPECTED_BYTES
    expected_mtime = (int(proven["after"]["last_write_ticks"]) - 621355968000000000) * 100
    record = {"schema": "otz-pro02.retained-v40-transfer/1", "status": "STARTED_NOT_ACCEPTED",
              "started_at": now(), "source": str(SOURCE), "source_sha256": EXPECTED,
              "source_receipt_sha256": hashlib.sha256(source_receipt.read_bytes()).hexdigest(),
              "sender_sha256": hashlib.sha256(Path(__file__).read_bytes()).hexdigest(),
              "public_downloads": 0, "source_hash_repeated": False,
              "scope": "Retained original archive transfer only; not application installation"}
    save("TRANSFER_STATE.json", record)
    started = time.monotonic()
    try:
        record["source_before"] = stat(SOURCE)
        assert record["source_before"]["bytes"] == EXPECTED_BYTES
        assert int(record["source_before"]["mtime_ns"]) == expected_mtime
        config = subprocess.run([SSH, "-G", "development-server"], capture_output=True,
                                text=True, timeout=15, check=True)
        selected = {}
        for line in config.stdout.splitlines():
            words = line.split(maxsplit=1)
            if len(words) == 2 and words[0].lower() in {
                "hostname", "user", "port", "controlmaster", "controlpersist",
                "controlpath", "batchmode", "stricthostkeychecking"}:
                selected[words[0].lower()] = words[1]
        record["existing_ssh_route"] = selected
        argv = [SSH, "-T", "-S", "none", "-o", "BatchMode=yes",
                "-o", "StrictHostKeyChecking=yes", "-o", "ControlMaster=no",
                "-o", "ControlPersist=no", "-o", "ConnectTimeout=15",
                "-o", "ServerAliveInterval=15", "-o", "ServerAliveCountMax=3",
                "development-server", "sudo -n -u ubuntu -H python3 " + REMOTE]
        record["command"] = argv
        save("TRANSFER_STATE.json", {**record, "phase": "RECEIVER_TRANSFER_STARTED"})
        with SOURCE.open("rb") as input_file, (TASK / "transfer.stdout.log").open("xb") as stdout, (TASK / "transfer.stderr.log").open("xb") as stderr:
            process = subprocess.run(argv, stdin=input_file, stdout=stdout, stderr=stderr,
                                     timeout=1200, check=False)
        record["ssh_exit"] = process.returncode
        record["source_after"] = stat(SOURCE)
        if record["source_after"] != record["source_before"]:
            raise RuntimeError("Windows original changed during transfer")
        if process.returncode:
            raise RuntimeError("SSH returned nonzero; inspect private receiver before retry")
        lines = (TASK / "transfer.stdout.log").read_text(encoding="utf-8").splitlines()
        replies = [json.loads(line) for line in lines if line.lstrip().startswith("{")]
        if len(replies) != 1:
            raise RuntimeError("Missing receiver receipt; inspect remote result")
        record["receiver"] = replies[0]
        if replies[0].get("status") != "PASS_RECEIVED_ORIGINAL_ARCHIVE_READBACK" or replies[0].get("sha256") != EXPECTED:
            raise RuntimeError("Receiver did not verify original archive")
        record["status"] = "PASS_RETAINED_ORIGINAL_ARCHIVE_TRANSFER"
        result = 0
    except Exception as error:
        record["status"] = "NOT_ACCEPTED_INSPECT_REMOTE_BEFORE_RETRY"
        record["error"] = type(error).__name__ + ": " + str(error)
        result = 1
    finally:
        record["elapsed_seconds"] = time.monotonic() - started
        record["finished_at"] = now()
        save("TRANSFER_RESULT.json", record)
        print(json.dumps(record), flush=True)
    return result

if __name__ == "__main__":
    sys.exit(main())
