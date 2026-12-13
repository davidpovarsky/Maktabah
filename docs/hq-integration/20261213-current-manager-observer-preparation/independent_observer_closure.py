#!/usr/bin/env python3
"""Read-only process/lock return for one actual Observer result; never signals.

Run once after the actual controller exits, within the same admitted whole
window. This is process custody evidence, not a physical-device acceptance.
"""
import datetime
import fcntl
import hashlib
import json
import os
from pathlib import Path
import signal
import subprocess
import sys
import time


def utc():
    return datetime.datetime.now(datetime.timezone.utc).isoformat()


def main():
    if len(sys.argv) != 3:
        raise ValueError("exact new root and actual OUTER-RESULT SHA are required")
    root = Path(sys.argv[1]).resolve(strict=True)
    if (sys.platform != "darwin" or os.getuid() != 501 or root.parent != Path("/Users/m1/builds")
            or root.name != "otz-shahar-current-manager-32d247ef-20261213-attempt01"):
        raise ValueError("wrong actual Observer root/host")
    result_path = root / "OUTER-RESULT.json"
    with result_path.open("rb") as stream:
        raw = stream.read(8 * 1024 ** 2 + 1)
    if len(raw) > 8 * 1024 ** 2 or hashlib.sha256(raw).hexdigest() != sys.argv[2]:
        raise ValueError("outer result differs from actual completed receipt")
    result = json.loads(raw)
    if (result["owner"] != "agent-ade3b7aacce14f4e92ed832ec572302e"
            or result["run"] != "chat-32d247efd87847a5aa7d332560450cfb"
            or result["conversation"] != "conv-1e6cdadff974452ebeaf152dab0f0728"):
        raise ValueError("foreign result")
    allowance = min(10, result["deadline_epoch"] - time.time())
    if allowance <= 0:
        raise TimeoutError("original whole window expired; no automatic successor")
    deadline = time.monotonic() + allowance

    def expire(signum, frame):
        raise TimeoutError("finite independent closure deadline")

    signal.signal(signal.SIGALRM, expire)
    signal.setitimer(signal.ITIMER_REAL, allowance)
    expected = {(row["pid"], row["birth"]) for row in result["seen_identities"]}
    if not any(pid == result["controller_pid"] for pid, _ in expected):
        raise ValueError("original controller birth identity is missing")
    groups = set(result["known_process_groups"])
    locks = [root / "OUTER-LOCK"]
    plan_path = root / "ORIGINAL-STORAGE-PLAN.json"
    if plan_path.exists():
        with plan_path.open("rb") as stream:
            plan_raw = stream.read(65537)
        if len(plan_raw) > 65536:
            raise ValueError("original plan exceeds bound")
        plan = json.loads(plan_raw)
        if plan["workspace"] != str(root / "source"):
            raise ValueError("foreign original storage plan")
        key = hashlib.sha256(plan["workspace"].encode()).hexdigest()[:24] + ".workspace.lock"
        if plan["workspace_lock_key"] != key:
            raise ValueError("original lock key differs")
        inner_lock = Path("/Users/m1/.local/state/mac-storage/locks") / key
        if inner_lock.exists():
            locks.append(inner_lock)
    observations = []
    for _ in range(2):
        remaining = deadline - time.monotonic()
        if remaining <= 0:
            raise TimeoutError("independent closure timed out")
        probe = subprocess.Popen(["/bin/ps", "-axo", "pid=,ppid=,pgid=,rss=,lstart=,comm="],
                                 stdout=subprocess.PIPE, stderr=subprocess.PIPE, text=True)
        try:
            stdout, stderr = probe.communicate(timeout=min(2, remaining))
        except BaseException:
            probe.kill()
            probe.communicate(timeout=min(1, max(.01, deadline - time.monotonic())))
            raise
        if probe.returncode:
            raise RuntimeError("independent ps failed: " + stderr[:300])
        rows = []
        for line in stdout.splitlines():
            fields = line.split(None, 9)
            if len(fields) != 10:
                raise ValueError("unparseable independent process row")
            rows.append({"pid": int(fields[0]), "pgid": int(fields[2]),
                         "birth": " ".join(fields[4:9]), "comm": fields[9]})
        remaining_owned = [row for row in rows if (row["pid"], row["birth"]) in expected]
        # Any reused/unknown group is kept visible as ambiguity, never killed or
        # silently treated as the former owner's returned reservation.
        remaining_groups = [row for row in rows if row["pgid"] in groups]
        lock_results = []
        for path in locks:
            with path.open("rb") as lock:
                try:
                    fcntl.flock(lock, fcntl.LOCK_EX | fcntl.LOCK_NB)
                    available = True
                    fcntl.flock(lock, fcntl.LOCK_UN)
                except BlockingIOError:
                    available = False
                lock_results.append({"path": str(path), "available": available})
        observations.append({"utc": utc(), "remaining_owned_identities": remaining_owned,
                             "remaining_or_reused_groups": remaining_groups, "locks": lock_results})
    closed = all(not row["remaining_owned_identities"] and not row["remaining_or_reused_groups"]
                 and all(lock["available"] for lock in row["locks"]) for row in observations)
    receipt = {"owner": result["owner"], "run": result["run"], "conversation": result["conversation"],
               "operator_agent_id": result["operator_agent_id"], "operator_run_id": result["operator_run_id"],
               "operator_conversation_id": result["operator_conversation_id"],
               "checked_outer_result_sha256": sys.argv[2], "checked_controller_pid": result["controller_pid"],
               "utc": utc(), "status": "OWNED_PROCESS_CLOSURE" if closed else "CLOSURE_UNCONFIRMED",
               "observations": observations, "original_lease_mutated": False, "signals_sent": False,
               "native": "NOT_RUN", "physical_device": "NOT_RUN", "testflight": "NOT_RUN"}
    raw_receipt = (json.dumps(receipt, ensure_ascii=False, indent=2) + "\n").encode()
    if len(raw_receipt) > 2 * 1024 ** 2:
        raise ValueError("independent receipt exceeds reserved two MiB")
    allocated, inodes = 0, set()
    paths = [root, *locks]
    for directory, subdirs, files in os.walk(root, followlinks=False):
        if time.monotonic() >= deadline:
            raise TimeoutError("independent allocation read deadline")
        paths.extend(Path(directory) / name for name in subdirs + files)
    for path in result.get("counted_external_original_paths", []):
        paths.append(Path(path))
    for path in paths:
        try:
            info = path.lstat()
        except FileNotFoundError:
            continue
        key = (info.st_dev, info.st_ino)
        if key not in inodes:
            inodes.add(key)
            allocated += info.st_blocks * 512
    if allocated + ((len(raw_receipt) + 4095) // 4096) * 4096 + 4096 > 512 * 1024 ** 2:
        raise ValueError("closure receipt would cross unchanged total NEW budget")
    destination = root / "INDEPENDENT-CLOSURE.json"
    with destination.open("xb") as stream:
        stream.write(raw_receipt)
    print(json.dumps({"status": receipt["status"], "sha256": hashlib.sha256(raw_receipt).hexdigest(),
                      "path": str(destination), "utc": receipt["utc"]}), flush=True)
    signal.setitimer(signal.ITIMER_REAL, 0)
    return 0 if closed else 1


if __name__ == "__main__":
    sys.exit(main())
